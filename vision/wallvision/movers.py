"""Finds what moves in front of the game picture: balls and their shadows.

The last few camera pictures show what the wall looks like without a ball,
because a flying ball leaves every place within a picture or two. What the
present picture shows beyond that is a ball or its shadow. Things that the
game itself moves shift only a little from picture to picture, so a pixel must
differ from everything that was near it before.

A shadow is a place without projector light: every colour there is dimmed by
the same share. A ball has a colour of its own.
"""

from __future__ import annotations

from collections import deque
from dataclasses import dataclass

import cv2
import numpy as np

from .camera import WallCamera

SCALE = 0.25
HEIGHT_SHARE = 9 / 16


def _middle(a, b, c, d, e):
    """The middle one of the five values that each pixel had."""
    low, high = cv2.min, cv2.max
    a, b = low(a, b), high(a, b)
    d, e = low(d, e), high(d, e)
    d, a = high(a, d), None
    b = low(b, e)
    b, c = low(b, c), high(b, c)
    return low(high(b, d), c)


@dataclass(frozen=True)
class Mover:
    u: float  # pixels of the whole camera picture
    v: float
    radius_px: float
    strength: float  # how much it differs, as a logarithm
    shadow: float  # misfit of "only less light here": small for shadows
    long: float  # length compared with width


class MoverFinder:
    past = 5  # pictures that make the empty wall; _middle needs exactly five
    min_change = 0.30  # logarithm of the brightness ratio
    floor = 8.0  # brightness below which the camera shows only noise
    sizes = (0.45, 2.0)  # radius, compared with a ball at the wall

    def __init__(self, camera: WallCamera, width: float, radius: float, shape: tuple[int, int]):
        h, w = int(shape[0] * SCALE), int(shape[1] * SCALE)
        top = width * HEIGHT_SHARE
        corners = camera.project([(0, 0, 0), (width, 0, 0), (width, top, 0), (0, top, 0)]) * SCALE
        middle = corners.mean(0)
        self.area = np.zeros((h, w), np.uint8)
        cv2.fillConvexPoly(self.area, (middle + (corners - middle) * 0.99).astype(np.int32), 1)
        around = np.zeros((h, w), np.uint8)
        cv2.fillConvexPoly(around, (middle + (corners - middle) * 1.04).astype(np.int32), 1)
        self.outside = tuple(i[::7] for i in np.nonzero(around == 0))
        self.logs = np.log(np.arange(256, dtype=np.float32) + self.floor)
        self.radius = camera.ball_radius_px(np.array([width / 2, top / 2, radius]), radius) * SCALE
        self.seen: deque = deque(maxlen=self.past)
        self.pictures: tuple[np.ndarray, np.ndarray] | None = None  # the last one, and the wall without balls; small

    def find(self, rgb: np.ndarray) -> list[Mover]:
        now = cv2.resize(rgb, (self.area.shape[1], self.area.shape[0]), interpolation=cv2.INTER_AREA)
        if len(self.seen) < self.past:
            self.seen.append(now)
            return []
        back = _middle(*self.seen)
        self.seen.append(now)
        self.pictures = now, back
        near = np.ones((3, 3), np.uint8)
        low, high = cv2.erode(back, near), cv2.dilate(back, near)
        f, low, high = (cv2.LUT(p, self.logs) for p in (now, low, high))
        change = cv2.max(cv2.subtract(low, f), cv2.subtract(f, high))  # darker or brighter
        r, g, b = cv2.split(change)
        change = cv2.max(cv2.max(r, g), b)
        mask = cv2.bitwise_and(cv2.threshold(change, self.min_change, 1, cv2.THRESH_BINARY)[1].astype(np.uint8), self.area)
        mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
        mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
        dark = np.median(now[self.outside], axis=0) if len(self.outside[0]) else np.zeros(3)
        out = []
        for shape in cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)[0]:
            if len(shape) < 4:
                continue
            (u, v), sides, _ = cv2.minAreaRect(shape)
            short, long = sorted(s + 1 for s in sides)  # pixels have a width too
            r = short / 2
            if not self.sizes[0] * self.radius <= r <= self.sizes[1] * self.radius or long > 3.0 * short:
                continue
            if cv2.contourArea(shape) < 0.50 * (short - 1) * (long - 1):
                continue
            x, y, w, h = cv2.boundingRect(shape)
            inside = np.zeros((h, w), np.uint8)
            cv2.drawContours(inside, [shape - (x, y)], -1, 1, -1)
            pick = inside > 0
            a, b = now[y : y + h, x : x + w][pick].astype(np.float32), back[y : y + h, x : x + w][pick].astype(np.float32)
            out.append(Mover((u + 0.5) / SCALE, (v + 0.5) / SCALE, r / SCALE, float(change[y : y + h, x : x + w][pick].mean()), self._shadow(a, b, dark), long / short))
        return out

    @staticmethod
    def _shadow(now, back, dark) -> float:
        """How badly 'the same picture with less light' explains these pixels."""
        lin = lambda p: (np.maximum(p, 0) / 255.0) ** 2.2  # noqa: E731
        light, was = lin(now) - lin(dark), np.maximum(lin(back) - lin(dark), 1e-4)
        share = np.clip((light * was).sum(1) / (was * was).sum(1), 0, 1)[:, None]
        return float(np.sqrt(np.mean((light - share * was) ** 2)) / np.sqrt(np.mean(was**2)))
