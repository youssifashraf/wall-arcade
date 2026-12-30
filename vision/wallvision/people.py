"""Finds the children in a frame: where they stand, their hands, how they look."""

from __future__ import annotations

from dataclasses import dataclass

import cv2
import numpy as np
import torch

from .camera import WallCamera
from .roster import PersonSeen, Roster

SHOULDERS, WRISTS, HIPS = (5, 6), (9, 10), (11, 12)
TORSO = 0.38  # metres from shoulders to hips; a wrong guess only shifts a child's depth
SURE = 0.35  # confidence needed to use a body point


@dataclass(frozen=True)
class Body:
    points: np.ndarray  # 17 x 2 pixels, COCO order
    sure: np.ndarray  # 17 confidences

    def middle(self, pair):
        good = [i for i in pair if self.sure[i] >= SURE]
        return self.points[good].mean(0) if good else None

    def torso(self) -> tuple[np.ndarray, float] | None:
        """Shoulder centre and torso length in pixels."""
        top, low = self.middle(SHOULDERS), self.middle(HIPS)
        if top is None:
            return None
        if low is not None and np.linalg.norm(low - top) > 8:
            return top, float(np.linalg.norm(low - top))
        if all(self.sure[i] >= SURE for i in SHOULDERS):
            # Hips out of view: a child's shoulders are about 0.8 torso wide.
            width = float(np.linalg.norm(self.points[5] - self.points[6]))
            if width > 8:
                return top, width / 0.8
        return None

    def box(self) -> np.ndarray | None:
        """Head, back and hips: the part that shows clothes and hair."""
        t = self.torso()
        if t is None:
            return None
        (x, y), size = t
        return np.array([x - 0.62 * size, y - 0.85 * size, x + 0.62 * size, y + 1.25 * size])


class PoseFinder:
    def __init__(self, threshold: float = 0.4):
        from rfdetr import RFDETRKeypointPreview

        self.threshold = threshold
        model = RFDETRKeypointPreview()
        if torch.cuda.is_available():
            self.model = model.inference(batch_size=1, dtype=torch.float16, compile_backend="inductor")
        else:
            self.model = model.inference(compile=False)

    def find(self, rgb: np.ndarray) -> list[Body]:
        with torch.inference_mode():
            out = self.model.predict(np.ascontiguousarray(rgb), threshold=self.threshold)
        if out.xy is None or len(out.xy) == 0:
            return []
        return [Body(np.asarray(p, float), np.asarray(c, float)) for p, c in zip(out.xy, out.keypoint_confidence)]


class Looks:
    """Appearance vectors: a general image network plus clothing colour."""

    def __init__(self, colour_share: float = 0.5):
        from transformers import AutoModel

        self.device = "cuda" if torch.cuda.is_available() else "cpu"
        self.net = AutoModel.from_pretrained("facebook/dinov2-small").eval().to(self.device)
        self.colour_share = colour_share

    def describe(self, rgb: np.ndarray, boxes: list[np.ndarray]) -> list[np.ndarray]:
        if not boxes:
            return []
        crops = []
        h, w = rgb.shape[:2]
        for x0, y0, x1, y1 in boxes:
            x0, y0 = int(np.clip(x0, 0, w - 2)), int(np.clip(y0, 0, h - 2))
            x1, y1 = int(np.clip(x1, x0 + 2, w)), int(np.clip(y1, y0 + 2, h))
            crops.append(cv2.resize(rgb[y0:y1, x0:x1], (112, 168), interpolation=cv2.INTER_AREA))
        x = torch.from_numpy(np.stack(crops)).to(self.device).permute(0, 3, 1, 2).float() / 255
        mean = torch.tensor([0.485, 0.456, 0.406], device=self.device).view(1, 3, 1, 1)
        std = torch.tensor([0.229, 0.224, 0.225], device=self.device).view(1, 3, 1, 1)
        with torch.inference_mode():
            net = self.net((x - mean) / std).last_hidden_state[:, 1:].mean(1).cpu().numpy()
        out = []
        for crop, v in zip(crops, net):
            v = v / np.linalg.norm(v) * np.sqrt(1 - self.colour_share)
            c = self._colour(crop) * np.sqrt(self.colour_share)
            out.append(np.concatenate([v, c]).astype(np.float32))
        return out

    @staticmethod
    def _colour(crop: np.ndarray) -> np.ndarray:
        """Hue and saturation of the middle strip, top to bottom in three bands."""
        lab = cv2.cvtColor(crop, cv2.COLOR_RGB2LAB)[:, 24:-24].astype(np.float32)
        parts = []
        for band in np.array_split(lab, 3):
            light, a, b = band[..., 0].ravel(), band[..., 1].ravel(), band[..., 2].ravel()
            tone, _, _ = np.histogram2d(a, b, bins=10, range=[[78, 178], [78, 178]])
            shade, _ = np.histogram(light, bins=6, range=(0, 255))
            parts += [cv2.GaussianBlur(tone.astype(np.float32), (3, 3), 0).ravel(), 0.6 * shade]
        v = np.sqrt(np.concatenate(parts).astype(np.float32))
        return v / max(float(np.linalg.norm(v)), 1e-6)


def _covered(boxes: list[np.ndarray], sizes: list[float]) -> list[float]:
    """Share of each box hidden by people nearer to the camera (larger in view)."""
    out = []
    for i, a in enumerate(boxes):
        hidden = 0.0
        for j, b in enumerate(boxes):
            if j != i and sizes[j] > sizes[i]:
                w = min(a[2], b[2]) - max(a[0], b[0])
                h = min(a[3], b[3]) - max(a[1], b[1])
                if w > 0 and h > 0:
                    hidden = max(hidden, w * h / ((a[2] - a[0]) * (a[3] - a[1])))
        out.append(hidden)
    return out


class PeopleFinder:
    def __init__(self, camera: WallCamera, pose: PoseFinder, looks: Looks):
        self.camera, self.pose, self.looks = camera, pose, looks

    def find(self, rgb: np.ndarray) -> list[PersonSeen]:
        bodies = [(b, b.torso()) for b in self.pose.find(rgb)]
        bodies = [(b, t) for b, t in bodies if t is not None]
        boxes = [b.box() for b, _ in bodies]
        hidden = _covered(boxes, [t[1] for _, t in bodies])
        f = self.camera.K[0, 0]
        seen = []
        for (body, (top, size)), look, cover in zip(bodies, self.looks.describe(rgb, boxes), hidden):
            ray = self.camera.ray(top)
            spot = self.camera.centre + ray * (f * TORSO / size)
            hands = tuple(tuple(body.points[i]) for i in WRISTS if body.sure[i] >= SURE)
            seen.append(PersonSeen(float(spot[0]), float(spot[2]), hands, look, 1.0 - cover))
        return seen


class SignUp:
    """Learns the teams while the children stand on their own sides."""

    def __init__(self, middle: float, needed: int = 12):
        self.middle, self.needed = middle, needed
        self.tracks: list[list[PersonSeen]] = []
        self.frames = 0

    def add(self, people: list[PersonSeen]) -> None:
        self.frames += 1
        free = list(people)
        for track in self.tracks:
            last = track[-1]
            near = min(free, key=lambda p: np.hypot(p.x - last.x, p.z - last.z), default=None)
            if near is not None and np.hypot(near.x - last.x, near.z - last.z) < 0.45:
                track.append(near)
                free = [p for p in free if p is not near]
        self.tracks += [[p] for p in free]

    def finish(self, time: float, px_per_metre: float) -> Roster:
        from .roster import RosterConfig

        roster = Roster(RosterConfig(px_per_metre=px_per_metre))
        for track in self.tracks:
            clear = [p for p in track if p.visible >= roster.cfg.clean]
            if len(track) < 0.5 * self.frames or len(clear) < self.needed:
                continue
            side = float(np.median([p.x for p in track]))
            roster.register(0 if side < self.middle else 1, time, clear)
        return roster
