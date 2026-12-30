"""Finds balls in one camera frame."""

from __future__ import annotations

import cv2
import numpy as np

from .colours import ball_colour
from .flight import BallSeen

COCO_BALL = 37


class TorchNetwork:
    """RF-DETR in PyTorch: the fastest on an NVIDIA card, but a package of several gigabytes."""

    def __init__(self, weights: str | None, threshold: float):
        import torch
        from rfdetr import RFDETRSmall

        self.torch, self.threshold = torch, threshold
        torch.set_num_threads(1)  # more only wait for the graphics card, and take five processor cores from the games
        model = RFDETRSmall() if weights is None else RFDETRSmall(pretrain_weights=weights)
        if torch.cuda.is_available():
            # TorchScript tracing is gone from recent PyTorch, so ask for torch.compile.
            self.model = model.inference(batch_size=2, dtype=torch.float16, compile_backend="inductor")
        else:
            print("warning: no graphics card available, ball detection will be too slow to play")
            self.model = model.inference(compile=False)

    def __call__(self, tiles: list[np.ndarray]) -> list[tuple]:
        with self.torch.inference_mode():
            out = self.model.predict(tiles, threshold=self.threshold)
        return [(d.xyxy, d.confidence, d.class_id) for d in (out if isinstance(out, list) else [out])]


class OnnxNetwork:
    """The same network for ONNX Runtime: small, and on Windows it runs on any maker's graphics card."""

    MEAN, SPREAD = np.array([0.485, 0.456, 0.406], np.float32), np.array([0.229, 0.224, 0.225], np.float32)

    def __init__(self, weights: str, threshold: float):
        import onnxruntime as ort

        self.threshold = threshold
        # DirectML: a laptop often has two graphics cards, and the first is the weak one.
        ways = [("CUDAExecutionProvider", {}), ("DmlExecutionProvider", {"performance_preference": "high_performance"}),
                ("DmlExecutionProvider", {}), ("CPUExecutionProvider", {})]
        for way in ways:
            if way[0] not in ort.get_available_providers():
                continue
            options = ort.SessionOptions()
            if way[0] == "DmlExecutionProvider":  # it asks for both of these
                options.enable_mem_pattern = False
                options.execution_mode = ort.ExecutionMode.ORT_SEQUENTIAL
            try:
                self.session = ort.InferenceSession(weights, options, providers=[way])
                entry = self.session.get_inputs()[0]
                self.session.run(None, {entry.name: np.zeros(entry.shape, np.float32)})
            except Exception as problem:  # a card or driver that cannot do it: try the next way
                print(f"ball network does not run on {way[0]}: {str(problem)[:200]}")
                if way[0] == "CPUExecutionProvider":
                    raise
                continue
            break
        self.runs_on = self.session.get_providers()[0]
        print(f"ball network runs on {self.runs_on}")
        self.entry, self.side = entry.name, entry.shape[2]
        names = [o.name for o in self.session.get_outputs()]
        self.boxes, self.labels = names.index("dets"), names.index("labels")

    def __call__(self, tiles: list[np.ndarray]) -> list[tuple]:
        small = np.stack([cv2.resize(t, (self.side, self.side), interpolation=cv2.INTER_LINEAR) for t in tiles])
        batch = ((small.astype(np.float32) / 255.0 - self.MEAN) / self.SPREAD).transpose(0, 3, 1, 2)
        out = self.session.run(None, {self.entry: np.ascontiguousarray(batch)})
        found = []
        for tile, boxes, logits in zip(tiles, out[self.boxes], out[self.labels]):
            scores = 1 / (1 + np.exp(-logits.astype(np.float32)))
            which, kind = np.nonzero(scores > self.threshold)
            x, y, w, h = boxes[which].astype(np.float32).T
            size = np.array([tile.shape[1], tile.shape[0]] * 2, np.float32)
            corners = np.column_stack([x - w / 2, y - h / 2, x + w / 2, y + h / 2]).clip(0, 1) * size
            found.append((corners, scores[which, kind], kind))
        return found


class BallFinder:
    """The network on overlapping halves of the frame, so small balls stay big enough."""

    def __init__(self, weights: str | None = None, threshold: float = 0.25):
        self.ball_class = COCO_BALL if weights is None else None
        onnx = weights is not None and str(weights).endswith(".onnx")
        self.network = (OnnxNetwork if onnx else TorchNetwork)(weights, threshold)

    def find(self, rgb: np.ndarray) -> list[BallSeen]:
        h, w = rgb.shape[:2]
        side = min(h, w)
        lefts = np.linspace(0, w - side, 2).astype(int)
        tiles = [np.ascontiguousarray(rgb[:, x : x + side]) for x in lefts]
        boxes = []
        for x, (corners, scores, kinds) in zip(lefts, self.network(tiles)):
            for box, score, kind in zip(corners, scores, kinds):
                if self.ball_class is None or kind == self.ball_class:
                    boxes.append((box + [x, 0, x, 0], float(score)))
        return surest(boxes, rgb)  # the halves overlap


def surest(boxes: list[tuple], rgb: np.ndarray) -> list[BallSeen]:
    """Keeps the surest of any boxes that share a centre."""
    balls: list[BallSeen] = []
    for box, score in sorted(boxes, key=lambda b: -b[1]):
        u, v = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2
        # Blur stretches the box along the path; the short side is the ball.
        r = float(min(box[2] - box[0], box[3] - box[1])) / 2
        if all(np.hypot(u - b.u, v - b.v) > max(r, b.radius_px) for b in balls):
            balls.append(BallSeen(float(u), float(v), r, score, ball_colour(rgb, u, v, r)))
    return balls


class CutFinder:
    """The network on one square part of the frame, for graphics cards that are too slow for all of it.

    It follows a ball that it has found. Otherwise it looks where something
    moves, at one place after the other, and where nothing moves, all around."""

    follow = 0.2  # seconds after which a ball that was not seen again is given up

    def __init__(self, network, share: float):
        self.network, self.share = network, share  # share: the part's side, compared with the frame's height
        self.last: tuple | None = None  # (time, place, pixels per second) of the ball that is followed
        self.turn = 0

    def find(self, rgb: np.ndarray, movers: list, at: float) -> list[BallSeen]:
        """movers: what moves in this frame; at: its time."""
        h, w = rgb.shape[:2]
        side = int(self.share * h)
        middle, expected = self._where(movers, at, side, w, h)
        x, y = np.clip(middle - side / 2, 0, (w - side, h - side)).astype(int)
        corners, scores, _ = self.network([np.ascontiguousarray(rgb[y : y + side, x : x + side])])[0]
        balls = surest([(box + [x, y, x, y], float(score)) for box, score in zip(corners, scores)], rgb)
        self._remember(balls, expected, at)
        return balls

    def _where(self, movers, at, side, w, h):
        if self.last is not None and at - self.last[0] < self.follow:
            expected = self.last[1] + self.last[2] * (at - self.last[0])
            return expected, expected
        self.last = None
        self.turn += 1
        places = np.array([(m.u, m.v) for m in movers], float).reshape(-1, 2)
        groups = []
        while len(places):
            near = np.abs(places[:, None] - places[None]).max(2) < 0.4 * side
            most = near[int(near.sum(1).argmax())]
            groups.append(places[most].mean(0))
            places = places[~most]
        if groups:
            return groups[self.turn % len(groups)], None
        across, down = (int(np.ceil((n - side) / (0.8 * side))) + 1 for n in (w, h))
        k = self.turn % (across * down)
        return np.array([side / 2 + (w - side) * (k % across) / max(across - 1, 1), side / 2 + (h - side) * (k // across) / max(down - 1, 1)]), None

    def _remember(self, balls, expected, at) -> None:
        if not balls:
            return
        place = np.array([(b.u, b.v) for b in balls])
        if expected is None:
            self.last = at, place[0], np.zeros(2)  # the surest one
            return
        best = place[int(np.hypot(*(place - expected).T).argmin())]
        self.last = at, best, (best - self.last[1]) / max(at - self.last[0], 1e-3)
