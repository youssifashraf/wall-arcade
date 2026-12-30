"""Finds balls by colour alone, where the game picture leaves that colour to them.

ColourfulBalls: the game is shown in grey, so everything colourful is a ball.
NeonBalls: the game keeps its colours but shows no orange and no yellow, so
everything of these colours is a neon ball glowing under the UV lamp.
Both also work when a ball is blurred or half in shadow.
"""

from __future__ import annotations

from dataclasses import replace

import cv2
import numpy as np

from .camera import WallCamera
from .colours import ball_colour
from .flight import BallSeen

SCALE = 0.5
HEIGHT_SHARE = 9 / 16


class ColourfulBalls:
    min_chroma = 14.0  # Lab units away from the grey picture
    sizes = (0.55, 2.2)  # radius, compared with a ball at the wall

    def __init__(self, camera: WallCamera, width: float, radius: float, shape: tuple[int, int]):
        h, w = int(shape[0] * SCALE), int(shape[1] * SCALE)
        top = width * HEIGHT_SHARE
        corners = camera.project([(0, 0, 0), (width, 0, 0), (width, top, 0), (0, top, 0)]) * SCALE
        middle = corners.mean(0)
        self.area = np.zeros((h, w), np.uint8)
        # The very edge of the picture shows coloured fringes.
        cv2.fillConvexPoly(self.area, (middle + (corners - middle) * 0.985).astype(np.int32), 1)
        self.inside = np.flatnonzero(self.area)[::7]
        self.radius = camera.ball_radius_px(np.array([width / 2, top / 2, radius]), radius) * SCALE

    def find(self, rgb: np.ndarray) -> list[BallSeen]:
        small = cv2.resize(rgb, (self.area.shape[1], self.area.shape[0]), interpolation=cv2.INTER_AREA)
        mask = self._mask(cv2.GaussianBlur(small, (3, 3), 0))
        return [] if mask is None else self._round(mask, rgb)

    def _mask(self, small: np.ndarray) -> np.ndarray | None:
        lab = cv2.cvtColor(small, cv2.COLOR_RGB2LAB)
        bright, tint = lab[..., 0], lab[..., 1:].astype(np.float32)
        # Room light and projector give the greys a tint of their own, which
        # changes with brightness: learn it from the picture itself.
        level, sample = bright.ravel()[self.inside] >> 4, tint.reshape(-1, 2)[self.inside]
        table, known = np.zeros((16, 2), np.float32), []
        for k in range(16):
            pick = sample[level == k]
            if len(pick) > 150:
                table[k] = np.median(pick, axis=0)
                known.append(k)
        if not known:
            return None
        for c in range(2):
            table[:, c] = np.interp(np.arange(16), known, table[known, c])
        smooth = np.stack([np.interp(np.arange(256), np.arange(16) * 16 + 8, table[:, c]) for c in range(2)], 1).astype(np.float32)
        off = tint - smooth[bright]
        chroma = np.hypot(off[..., 0], off[..., 1])
        return (chroma > self.min_chroma).astype(np.uint8) & self.area

    def _round(self, mask: np.ndarray, rgb: np.ndarray) -> list[BallSeen]:
        """The places in the mask that have the size and shape of a ball."""
        mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
        mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
        out = []
        for shape in cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)[0]:
            if len(shape) < 5:
                continue
            (u, v), sides, _ = cv2.minAreaRect(shape)
            short, long = sorted(sides)
            r = short / 2
            if not self.sizes[0] * self.radius <= r <= self.sizes[1] * self.radius or long > 2.6 * short:
                continue
            if cv2.contourArea(cv2.convexHull(shape)) < 0.62 * short * long or cv2.contourArea(shape) < 0.55 * short * long:
                continue
            u, v, r = u / SCALE, v / SCALE, r / SCALE
            out.append(BallSeen(float(u), float(v), float(r), 0.8, ball_colour(rgb, u, v, r)))
        return out


class NeonBalls(ColourfulBalls):
    """Balls are painted by hand, so only a part of each one may glow."""

    hues = (10.0, 82.0)  # degrees: from orange to a greenish yellow
    min_strength = 0.40  # how pure the colour is, 0..1
    min_bright = 60
    min_share = 0.15  # of a ball that must glow
    unsure = 0.30  # score of a ball that does not; less than a touch needs

    def _mask(self, small: np.ndarray) -> np.ndarray:
        hsv = cv2.cvtColor(small, cv2.COLOR_RGB2HSV)
        low = (int(self.hues[0] / 2), int(self.min_strength * 255), self.min_bright)
        # Around the picture it is dark, so there the glow shows as well.
        self.glow = (cv2.inRange(hsv, low, (int(self.hues[1] / 2), 255, 255)) > 0).astype(np.uint8)
        self.small = small
        # Joins the painted patches of one ball.
        k = max(3, int(self.radius * 0.6) | 1)
        return cv2.morphologyEx(self.glow, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k, k)))

    def both(self, network: list[BallSeen], rgb: np.ndarray) -> list[BallSeen]:
        """The network's balls, and the glowing ones it missed.

        One that does not glow may be a badly painted ball or a part of the
        picture. It counts when it flies and bounces, but not when it is held.
        """
        found = self.find(rgb)
        out = []
        for b in merge(network, found):
            share, colour = self._paint(b)
            if share >= self.min_share:
                out.append(replace(b, colour=colour))
            else:
                out.append(replace(b, score=min(b.score, self.unsure)))
        return out

    def _paint(self, b: BallSeen) -> tuple[float, tuple[float, float]]:
        """The share of the ball that glows, and the colour of that part."""
        u, v, r = b.u * SCALE, b.v * SCALE, max(b.radius_px * SCALE, 2.0)
        h, w = self.glow.shape
        x0, x1, y0, y1 = max(int(u - r), 0), min(int(u + r) + 1, w), max(int(v - r), 0), min(int(v + r) + 1, h)
        if x0 >= x1 or y0 >= y1:
            return 0.0, (0.0, 0.0)
        yy, xx = np.mgrid[y0:y1, x0:x1]
        inside = np.hypot(xx - u, yy - v) <= r
        painted = inside & (self.glow[y0:y1, x0:x1] > 0)
        if not painted.any():
            return 0.0, (0.0, 0.0)
        p = self.small[y0:y1, x0:x1][painted].astype(np.float32)
        top = np.maximum(p.max(1), 1.0)
        a, c = (p[:, 0] - 0.5 * (p[:, 1] + p[:, 2])) / top, 0.866 * (p[:, 1] - p[:, 2]) / top
        return float(painted.sum() / max(inside.sum(), 1)), (float(a.mean()), float(c.mean()))


def merge(network: list[BallSeen], colourful: list[BallSeen]) -> list[BallSeen]:
    """The network measures better, so its balls win where both see one."""
    return network + [c for c in colourful if all(np.hypot(c.u - b.u, c.v - b.v) > 1.2 * max(c.radius_px, b.radius_px) for b in network)]
