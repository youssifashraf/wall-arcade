"""Finds the camera's place from a marker picture shown by the projector.

Run as a script to (re)create the picture the game shows:
python -E -m wallvision.calibrate ../game/assets/calibration.png
"""

from __future__ import annotations

import sys

import cv2
import numpy as np
from scipy.optimize import minimize_scalar

from .camera import WallCamera

WIDTH, HEIGHT = 1920, 1080
MARKER = 210  # pixels in the picture
CENTRES = [(x, y) for y in (190, 540, 890) for x in (230, 717, 1203, 1690)]
DICTIONARY = cv2.aruco.getPredefinedDictionary(cv2.aruco.DICT_4X4_50)
# A phone's main camera is about 26 mm (35 mm equivalent); video crops a little.
# This is only a starting guess: seen at an angle, the markers show the real value,
# and seen straight on, an error merely stretches depth.
PHONE_FOCAL = 26 / 36 * 1.10


class CalibrationError(RuntimeError):
    pass


def picture() -> np.ndarray:
    img = np.full((HEIGHT, WIDTH), 255, np.uint8)
    for i, (cx, cy) in enumerate(CENTRES):
        tile = cv2.aruco.generateImageMarker(DICTIONARY, i, MARKER)
        img[cy - MARKER // 2 : cy + MARKER // 2, cx - MARKER // 2 : cx + MARKER // 2] = tile
    return img


def locate(frame: np.ndarray, picture_width: float, focal: float | None = None) -> tuple[WallCamera, float]:
    """Camera pose from one view of the picture, and the fit error in pixels.

    picture_width is the width of the projected image on the wall, in metres.
    World x runs from the picture's left edge; y from its lower edge.
    """
    params = cv2.aruco.DetectorParameters()
    params.cornerRefinementMethod = cv2.aruco.CORNER_REFINE_SUBPIX
    grey = cv2.cvtColor(frame, cv2.COLOR_RGB2GRAY) if frame.ndim == 3 else frame
    corners, ids, _ = cv2.aruco.ArucoDetector(DICTIONARY, params).detectMarkers(grey)
    known = [(int(i), c.reshape(4, 2)) for i, c in zip([] if ids is None else ids.ravel(), corners) if i < len(CENTRES)]
    if len(known) < 6:
        raise CalibrationError(f"only {len(known)} of {len(CENTRES)} markers are visible")
    m = picture_width / WIDTH
    half = MARKER / 2
    wall, pixels = [], []
    for i, quad in known:
        cx, cy = CENTRES[i]
        for (sx, sy), px in zip(((-1, -1), (1, -1), (1, 1), (-1, 1)), quad):
            wall.append(((cx + sx * half) * m, (HEIGHT - cy - sy * half) * m))
            pixels.append(px)
    h, w = grey.shape[:2]
    flat = np.column_stack([wall, np.zeros(len(wall))])

    def solve(share: float) -> tuple[WallCamera, float]:
        f = share * max(w, h)
        K = np.array([[f, 0, w / 2], [0, f, h / 2], [0, 0, 1]], float)
        camera = WallCamera.from_wall_points(wall, pixels, K)
        miss = camera.project(flat) - np.array(pixels)
        return camera, float(np.sqrt((miss**2).sum(1).mean()))

    if focal:
        return solve(focal)

    def cost(log_share: float) -> float:
        # Marker corners are good to about half a pixel; zoom may be up to 2x or so.
        fit = len(wall) * (solve(float(np.exp(log_share)))[1] / 0.5) ** 2
        return fit + ((log_share - np.log(PHONE_FOCAL)) / 0.4) ** 2

    grid = np.linspace(np.log(0.45), np.log(2.6), 15)
    k = int(np.argmin([cost(g) for g in grid]))
    lo, hi = grid[max(k - 1, 0)], grid[min(k + 1, len(grid) - 1)]
    best = minimize_scalar(cost, bounds=(lo, hi), method="bounded", options={"xatol": 0.003})
    return solve(float(np.exp(best.x)))


if __name__ == "__main__":
    cv2.imwrite(sys.argv[1], picture())
