"""Finds the moment a ball bounces off the wall, from its picture positions.

Before and after the bounce the ball falls freely; at the bounce it is exactly
its own radius from the wall. That fixes the place well, even when the camera
sees only the last few decimetres of the flight and the ball's size or the
picture's width were not measured exactly.

A camera close to the wall sees a ball only once or twice before it lands. Two
facts make up for that: nothing flies through the wall, and a ball that comes
flying from the wall must have hit it.
"""

from __future__ import annotations

from dataclasses import dataclass

import numpy as np
from scipy.optimize import least_squares

from .camera import WallCamera

DOWN = np.array([0.0, -1.0, 0.0])
KEEPS = np.array([0.7, 0.7, -0.35])  # what a ball keeps of its speed, roughly
KEEPS_SIGMA = np.array([1.0, 1.0, 0.9])  # metres per second
ARRIVES, ARRIVES_SIGMA = -4.5, 2.5  # usual speed towards the wall


@dataclass(frozen=True)
class Bounce:
    time: float
    x: float
    y: float
    speed: float  # metres per second, towards the wall and along it
    velocity: np.ndarray  # when it arrived
    gravity: float  # as measured, in the units of the wall
    gain: float  # how much better a bounce explains the path than a free flight
    misfit: float  # RMS residual, in sigmas


class BounceFinder:
    max_misfit = 1.6
    max_misfit_clear = 2.2  # when nothing but a bounce can explain the path
    clear_gain = 60.0
    min_gain = 20.0
    min_speed = 2.0  # children throw softly; towards the wall, metres per second
    size_sigma = 0.08
    scale_sigma = 0.10  # how well the balls' size is known; real ones differ
    near = 0.30  # metres from the wall, measured by size: one sighting must be this close
    near_share = 0.15  # the same as a share of the distance to the camera, which size errors grow with
    leaves = 1.0  # metres per second away from the wall, for a bounce that was not seen
    leaves_gain = 14.0
    fastest = 6.0  # metres per second that a ball can come back with

    def __init__(self, camera: WallCamera, radius: float, gravity: float = 9.81):
        self.camera, self.radius, self.gravity = camera, radius, gravity
        self.f = 0.5 * (camera.K[0, 0] + camera.K[1, 1])
        self.mid = camera.K[:2, 2]

    def _see(self, points: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
        """Pixels and radii of balls at these places. Lens bending is ignored here."""
        p = points @ self.camera.R.T + self.camera.t
        z = np.maximum(p[:, 2], 0.05)
        far = np.linalg.norm(p, axis=1)
        return p[:, :2] / z[:, None] * np.diag(self.camera.K)[:2] + self.mid, self.f * self.radius / far / np.clip(z / far, 0.2, 1) ** 1.5

    def _miss(self, points, uvr, scale) -> np.ndarray:
        uv, r = self._see(points)
        # A blurred ball is harder to place than a sharp one.
        sigma = 1.5 + 0.05 * uvr[:, 2:3]
        return np.concatenate([((uv - uvr[:, :2]) / sigma).ravel(), (np.log(r / uvr[:, 2]) + scale) / self.size_sigma])

    def find(self, times, uvr) -> Bounce | None:
        """Was there a bounce just before the last two or three sightings?"""
        times, uvr = np.asarray(times, float)[-12:], np.asarray(uvr, float)[-12:]
        n = len(times)
        if n < 3:
            return None
        rough = np.array([self.camera.ball_position(q[:2], q[2], self.radius) for q in uvr])
        near = np.maximum(self.near, self.near_share * np.linalg.norm(rough - self.camera.centre, axis=1))
        close = rough[:, 2] <= near
        best = None
        for after in (2, 3):
            k = n - after  # the first sighting after the bounce
            if k < 1 or not (close[k - 1] or close[k]):
                continue
            b = self._between(times, uvr, rough, k)
            if b is not None and (best is None or b.misfit < best.misfit):
                best = b
        if best is None and 3 <= n <= 5 and close[0]:
            best = self._unseen(times, uvr, rough)
        return best

    # -- one free flight ---------------------------------------------------

    def _start(self, s, rough) -> np.ndarray:
        A = np.column_stack([np.ones(len(s)), s])
        return np.linalg.lstsq(A, rough - 0.5 * self.gravity * (s**2)[:, None] * DOWN, rcond=None)[0].ravel()

    def _flight(self, s, uvr, rough, solid: bool, along: bool = False):
        """The best free flight through everything. solid: not through the wall.
        along: only flights that keep their distance from the wall."""

        def miss(q):
            g = self.gravity * np.exp(q[7])
            v = q[3:6] * [1, 1, 0] if along else q[3:6]
            p = q[:3] + np.outer(s, v) + 0.5 * g * (s**2)[:, None] * DOWN
            parts = [self._miss(p, uvr, q[6]), [q[6] / self.scale_sigma, q[7] / 0.30]]
            if solid:
                parts.append(np.maximum(self.radius - p[:, 2], 0) / 0.03)
            return np.concatenate(parts)

        return least_squares(miss, np.concatenate([self._start(s, rough), [0, 0]]), loss="soft_l1", max_nfev=20)

    # -- a bounce between two sightings --------------------------------------

    def _between(self, times, uvr, rough, k: int) -> Bounce | None:
        n = len(times)
        t0 = 0.5 * (times[k - 1] + times[k])
        s = times - t0
        gap = times[k] - times[k - 1]
        free = self._flight(s, uvr, rough, solid=True)
        if 2 * free.cost < self.min_gain:
            return None  # nothing left to explain
        place = self.camera.on_plane(0.5 * (uvr[k - 1, :2] + uvr[k, :2]), self.radius)
        if place is None:
            return None
        flat = np.array([self._flat(q) for q in uvr])
        first = max(0, k - 4)
        vout = np.polyfit(s[k:], flat[k:], 1)[0]
        vin = np.polyfit(s[first:k], flat[first:k], 1)[0] if k - first > 1 else vout / 0.7
        q1 = np.concatenate([[0.0], place[:2], vin, [ARRIVES], vout, [2.0], [0, 0]])

        def miss(q):
            g = self.gravity * np.exp(q[10])
            d = s - q[0]
            v = np.where((d < 0)[:, None], q[3:6], q[6:9])
            p = np.array([q[1], q[2], self.radius]) + d[:, None] * v + 0.5 * g * (d**2)[:, None] * DOWN
            return np.concatenate([
                self._miss(p, uvr, q[9]),
                [q[9] / self.scale_sigma, q[10] / 0.30, (q[5] - ARRIVES) / ARRIVES_SIGMA],
                (q[6:9] - KEEPS * q[3:6]) / KEEPS_SIGMA,
            ])

        low, high = np.full(11, -np.inf), np.full(11, np.inf)
        # Uneven frame times may put the bounce a little outside its gap.
        low[0], high[0] = -0.75 * gap, 0.75 * gap
        low[1:3], high[1:3] = place[:2] - 0.5, place[:2] + 0.5
        both = least_squares(miss, q1, bounds=(low, high), loss="soft_l1", max_nfev=30)
        q = both.x
        misfit = float(np.sqrt(2 * both.cost / max(3 * n + 6 - 11, 1)))
        gain = float(2 * (free.cost - both.cost))
        if misfit > (self.max_misfit_clear if gain > self.clear_gain else self.max_misfit) or gain < self.min_gain:
            return None
        if q[5] > -self.min_speed or q[8] < 0.0:
            return None
        return Bounce(float(t0 + q[0]), float(q[1]), float(q[2]), float(np.linalg.norm(q[3:6])), q[3:6], float(self.gravity * np.exp(q[10])), gain, misfit)

    # -- a bounce that happened just outside the view ------------------------

    def _unseen(self, times, uvr, rough) -> Bounce | None:
        """The ball is seen only on its way back: where did it leave the wall?"""
        s = times - times[0]
        out = self._flight(s, uvr, rough, solid=False)
        q = out.x
        misfit = float(np.sqrt(2 * out.cost / max(3 * len(s) + 2 - 8, 1)))
        if misfit > self.max_misfit or q[5] < self.leaves or np.linalg.norm(q[3:6]) > self.fastest:
            return None
        back = (self.radius - q[2]) / q[5]
        step = float(np.median(np.diff(times)))
        if not -1.6 * step <= back <= 0.5 * step:
            return None  # it does not come from the wall
        gain = float(2 * (self._flight(s, uvr, rough, solid=False, along=True).cost - out.cost))
        if gain < self.leaves_gain:
            return None  # it may as well be falling along the wall
        g = self.gravity * np.exp(q[7])
        at = q[:3] + q[3:6] * back + 0.5 * g * back * back * DOWN
        arrived = (q[3:6] + g * back * DOWN) / KEEPS
        return Bounce(float(times[0] + back), float(at[0]), float(at[1]), float(np.linalg.norm(arrived)), arrived, float(g), gain, misfit)

    def _flat(self, q) -> np.ndarray:
        at = self.camera.on_plane(q[:2], self.radius)
        return np.zeros(2) if at is None else at[:2]
