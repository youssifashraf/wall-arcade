"""Tells the two teams' balls apart by the colour of their paint."""

from __future__ import annotations

import math

import numpy as np

# Where each paint sits on the colour circle, in degrees, as a camera sees it.
HUES = {"red": 350, "orange": 27, "yellow": 62, "green": 122, "blue": 215, "purple": 275, "pink": 335}


def ball_colour(rgb: np.ndarray, u: float, v: float, radius: float) -> tuple[float, float]:
    """The ball's colour as a point on the colour circle; grey is (0, 0)."""
    r = max(radius * 0.7, 1.5)
    x0, x1 = max(int(u - r), 0), min(int(u + r) + 1, rgb.shape[1])
    y0, y1 = max(int(v - r), 0), min(int(v + r) + 1, rgb.shape[0])
    if x0 >= x1 or y0 >= y1:
        return 0.0, 0.0
    yy, xx = np.mgrid[y0:y1, x0:x1]
    p = rgb[y0:y1, x0:x1][np.hypot(xx - u, yy - v) <= r].astype(np.float32)
    if not len(p):
        return 0.0, 0.0
    top = np.maximum(p.max(1), 1.0)
    a = (p[:, 0] - 0.5 * (p[:, 1] + p[:, 2])) / top
    b = 0.866 * (p[:, 1] - p[:, 2]) / top
    # Glare and dark speckles carry no colour, so strong colours count for more.
    weight = np.hypot(a, b) * top + 1e-3
    return float((a * weight).sum() / weight.sum()), float((b * weight).sum() / weight.sum())


DARK = 45.0  # brightness (of 255) of the brightest shadows; paint is brighter


def paint(now: np.ndarray, back: np.ndarray, u: float, v: float, radius: float) -> tuple[float, float]:
    """The colour of a ball in flight, as ball_colour, but longer the surer it is.

    back is the same picture without the ball. A shadow is black, and black seems
    to have a colour, so what is dark or much darker than the wall says nothing.
    Bright game pictures tint a ball, so it counts most in front of dark ones.
    """
    r = max(radius * 0.8, 1.5)
    x0, x1 = max(int(u - r), 0), min(int(u + r) + 2, now.shape[1])
    y0, y1 = max(int(v - r), 0), min(int(v + r) + 2, now.shape[0])
    if x0 >= x1 or y0 >= y1:
        return 0.0, 0.0
    yy, xx = np.mgrid[y0:y1, x0:x1]
    on = np.hypot(xx - u, yy - v) <= r
    p, w = now[y0:y1, x0:x1][on].astype(np.float32), back[y0:y1, x0:x1][on].astype(np.float32)
    if not len(p):
        return 0.0, 0.0
    level, was, change = p.max(1), w.max(1), np.abs(p - w).max(1)
    trust = ((level > DARK) & (level > 0.45 * was)) * change / (change + 30) / (60 + was)
    a, b = p[:, 0] - 0.5 * (p[:, 1] + p[:, 2]), 0.866 * (p[:, 1] - p[:, 2])
    return float((a * trust).mean()), float((b * trust).mean())


class BallTeams:
    """Team 0 has balls of the first colour, team 1 of the second."""

    def __init__(self, first: str, second: str):
        self.hues = [HUES[first], HUES[second]]
        gap = abs((self.hues[0] - self.hues[1] + 180) % 360 - 180)
        if gap < 30:
            raise ValueError(f"{first} and {second} look too much alike for the camera")

    def of(self, colour: tuple[float, float]) -> int | None:
        """The team, or None when the ball looks grey or between the two."""
        if math.hypot(*colour) < 0.10:
            return None
        hue = math.degrees(math.atan2(colour[1], colour[0]))
        away = [abs((hue - h + 180) % 360 - 180) for h in self.hues]
        if abs(away[0] - away[1]) < 10:
            return None
        return int(away[1] < away[0])
