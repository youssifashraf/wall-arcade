"""Recovers when frames were filmed from when they arrived.

A camera films at a steady pace, but frames reach the program unevenly, above
all over Wi-Fi. A ball moves about 20 cm between two frames, so using the
arrival times directly would bend its path.
"""

from __future__ import annotations

from collections import deque

import numpy as np

LOOK_BACK = 1.5  # seconds
FOLLOW = 0.05  # share of the error taken back with every frame
MOST = 0.0003  # seconds, the most that is taken back at once: a throw must stay smooth
MOST_STANDARD = 0.0001  # the same, when the pace is known exactly
STANDARD = np.array([1 / 24, 1 / 25, 1 / 30, 1 / 50, 1 / 60])  # what cameras film at


class FrameClock:
    """The pace comes only from the arrivals, never from earlier corrections:
    a wrong correction must not lead to the next one."""

    def __init__(self, window: int = 480):
        self.arrived: deque[float] = deque(maxlen=window)
        self.steady: deque[float] = deque(maxlen=120)
        self.last = -np.inf
        self._step = 0.0

    def tick(self, now: float) -> float:
        """Call once for every frame that arrives. Returns its steady time."""
        if self.arrived and now - self.arrived[-1] > 1.0:
            self.arrived.clear()  # the stream broke off and started again
            self.steady.clear()
        self.arrived.append(now)
        if len(self.arrived) < 16:
            self.last = max(now, self.last + 1e-4)
            self.steady.append(self.last)
            return self.last
        t = np.array(self.arrived)
        # Frames can only be late, never early: the line that lies just below
        # all arrivals shows the true pace.
        step = _pace_below(np.arange(len(t), dtype=float), t)
        usual = STANDARD[np.argmin(np.abs(STANDARD / step - 1))]
        most = MOST
        if abs(usual / step - 1) < 0.025:
            step, most = float(usual), MOST_STANDARD
        self._step = step
        self.steady.append(self.last + step)
        recent = min(int(np.clip(LOOK_BACK / step, 30, 120)), len(self.steady))
        # How late the most punctual frame of the last while was.
        late = float((t[-recent:] - np.array(self.steady)[-recent:]).min())
        if abs(late) > 0.7 * step:
            # Frames were lost on the way: move everything at once.
            self.steady = deque((s + late for s in self.steady), maxlen=self.steady.maxlen)
        else:
            self.steady[-1] += float(np.clip(FOLLOW * late, -most, most))
        self.last = max(self.steady[-1], self.last + 1e-4)
        self.steady[-1] = self.last
        return self.last

    @property
    def fps(self) -> float:
        return 1.0 / self._step if self._step > 0 else 0.0


def _pace_below(n: np.ndarray, t: np.ndarray) -> float:
    """Slope of the lower convex hull of the arrivals, at the middle frame."""
    middle = (n[0] + n[-1]) / 2
    hull: list[tuple[float, float]] = []
    for p in zip(n.tolist(), t.tolist()):
        while len(hull) > 1 and (hull[-1][1] - hull[-2][1]) * (p[0] - hull[-2][0]) >= (p[1] - hull[-2][1]) * (hull[-1][0] - hull[-2][0]):
            hull.pop()
        hull.append(p)
    for a, b in zip(hull, hull[1:]):
        if b[0] >= middle:
            break
    return max((b[1] - a[1]) / (b[0] - a[0]), 1e-4)
