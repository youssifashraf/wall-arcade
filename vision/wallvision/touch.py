"""Counts a ball that is held against the wall, once for every touch.

A thrown ball is followed by flight.py. Here a ball that is as big as a ball at
the wall must be, that was carried there and keeps still for a moment, counts as
a touch. Round things in the projected picture are not carried anywhere.
The ball must move away before it can count again.
"""

from __future__ import annotations

from collections import deque
from dataclasses import dataclass, field

import numpy as np

from .camera import WallCamera
from .flight import BallSeen


@dataclass(frozen=True)
class Touch:
    x: float  # metres on the wall
    y: float
    from_x: float  # where this ball was first seen


@dataclass
class _Held:
    spots: deque = field(default_factory=lambda: deque(maxlen=60))  # (time, place)
    from_x: float = 0.0
    done_at: np.ndarray | None = None  # the place of the touch that was counted


class TouchFinder:
    still_time = 0.17  # seconds
    still_size = 0.06  # metres it may tremble
    away = 0.22  # metres it must move before it counts again
    step = 0.30  # metres between two sightings of the same ball
    carried = 0.25  # metres it must have been seen moving to its place
    memory = 0.8  # seconds a hidden ball is remembered
    sizes = (0.65, 1.40)  # fingers hide a part of it; a held ball may not quite touch
    min_score = 0.35

    def __init__(self, camera: WallCamera, ball_radius: float):
        self.camera, self.radius = camera, ball_radius
        self.held: list[_Held] = []

    def update(self, now: float, balls: list[BallSeen]) -> list[Touch]:
        self.held = [h for h in self.held if now - h.spots[-1][0] <= self.memory]
        touches, taken = [], set()
        for b in sorted(balls, key=lambda b: -b.score):
            at = self.camera.on_plane((b.u, b.v), self.radius)
            if at is None or b.score < self.min_score:
                continue
            at = np.asarray(at, float)[:2]
            size = b.radius_px / self.camera.ball_radius_px(np.array([*at, self.radius]), self.radius)
            near = [(np.linalg.norm(h.spots[-1][1] - at), i) for i, h in enumerate(self.held) if i not in taken]
            gap, i = min(near, default=(np.inf, -1))
            if gap > self.step:
                self.held.append(_Held(from_x=float(at[0])))
                i = len(self.held) - 1
            taken.add(i)
            h = self.held[i]
            h.spots.append((now, at))
            if h.done_at is not None and np.linalg.norm(at - h.done_at) > self.away:
                h.done_at = None
            if h.done_at is not None or not self.sizes[0] <= size <= self.sizes[1]:
                continue
            recent = [p for t, p in h.spots if now - t <= self.still_time + 0.05]
            first = next(t for t, _ in h.spots if now - t <= self.still_time + 0.05)
            if len(recent) >= 4 and now - first >= self.still_time - 0.01 and np.ptp(recent, axis=0).max() <= self.still_size and self._carried(h, at, now):
                h.done_at = at
                x, y = np.median(recent, axis=0)
                touches.append(Touch(float(x), float(y), h.from_x))
        return touches

    def _carried(self, h: _Held, at: np.ndarray, now: float) -> bool:
        off = [np.linalg.norm(p - at) for t, p in h.spots if now - t < 2.0]
        return max(off) >= self.carried and sum(d > 0.10 for d in off) >= 3

    def landed(self, now: float, x: float, y: float) -> None:
        """A throw was counted here, so the same ball must not count again as a touch."""
        at = np.array([x, y])
        for h in self.held:
            if np.linalg.norm(h.spots[-1][1] - at) < 2 * self.step:
                h.done_at = h.spots[-1][1]
