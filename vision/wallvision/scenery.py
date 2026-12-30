"""Sets aside ball-shaped things that belong to the projected picture.

Eyes, mushrooms and paint drops stay where they are; a flying ball never does.
"""

from __future__ import annotations

from collections import deque

from .flight import BallSeen


class Scenery:
    def __init__(self, window: float = 1.0, often: int = 6) -> None:
        self.window = window  # seconds
        self.often = often  # sightings at one place within the window
        self.past: deque = deque()  # (time, u, v, radius)

    def moving(self, now: float, balls: list[BallSeen]) -> list[BallSeen]:
        """Only the balls that were not already sitting at their place."""
        while self.past and now - self.past[0][0] > self.window:
            self.past.popleft()
        out = []
        for b in balls:
            near = sum((b.u - u) ** 2 + (b.v - v) ** 2 < (0.5 * b.radius_px) ** 2 for _, u, v, _ in self.past)
            if near < self.often:
                out.append(b)
        self.past.extend((now, b.u, b.v, b.radius_px) for b in balls)
        return out
