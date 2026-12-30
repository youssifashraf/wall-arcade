"""Camera geometry in wall coordinates.

World frame, in metres: x right along the wall, y up, z out of the wall towards
the children. The projected picture lies on the plane z = 0.
"""

from __future__ import annotations

from dataclasses import dataclass

import cv2
import numpy as np


@dataclass(frozen=True)
class WallCamera:
    K: np.ndarray  # 3x3 intrinsics
    dist: np.ndarray  # OpenCV distortion coefficients
    R: np.ndarray  # world to camera rotation
    t: np.ndarray  # world to camera translation

    @classmethod
    def from_wall_points(cls, wall_xy, pixels, K, dist=None) -> "WallCamera":
        """Solve the camera pose from points whose place on the wall is known."""
        wall_xy = np.asarray(wall_xy, float).reshape(-1, 2)
        pixels = np.asarray(pixels, float).reshape(-1, 2)
        if len(wall_xy) != len(pixels) or len(wall_xy) < 4:
            raise ValueError("need at least 4 matching wall points and pixels")
        dist = np.zeros(5) if dist is None else np.asarray(dist, float)
        obj = np.column_stack([wall_xy, np.zeros(len(wall_xy))])

        # A flat target has two mirror solutions: keep the one in front of the
        # wall that reprojects best.
        n, rvecs, tvecs, _ = cv2.solvePnPGeneric(
            obj, pixels, np.asarray(K, float), dist, flags=cv2.SOLVEPNP_IPPE
        )
        best = None
        for rvec, tvec in zip(rvecs[:n], tvecs[:n]):
            rvec, tvec = cv2.solvePnPRefineLM(obj, pixels, K, dist, rvec, tvec)
            R = cv2.Rodrigues(rvec)[0]
            if (-R.T @ tvec)[2, 0] <= 0:
                continue
            cam = cls(np.asarray(K, float), dist, R, tvec.reshape(3))
            err = float(np.sqrt(np.mean((cam.project(obj) - pixels) ** 2)))
            if best is None or err < best[0]:
                best = (err, cam)
        if best is None:
            raise ValueError("no camera pose in front of the wall fits these points")
        return best[1]

    @property
    def centre(self) -> np.ndarray:
        return -self.R.T @ self.t

    def project(self, points) -> np.ndarray:
        points = np.asarray(points, float).reshape(-1, 3)
        return cv2.projectPoints(
            points, cv2.Rodrigues(self.R)[0], self.t, self.K, self.dist
        )[0].reshape(-1, 2)

    def ray(self, uv) -> np.ndarray:
        """Unit viewing direction of a pixel, in the world frame."""
        n = cv2.undistortPoints(np.asarray(uv, float).reshape(1, 1, 2), self.K, self.dist)
        d = np.array([n[0, 0, 0], n[0, 0, 1], 1.0])
        return self.R.T @ (d / np.linalg.norm(d))

    def on_plane(self, uv, z: float = 0.0) -> np.ndarray | None:
        """Where a pixel's ray meets the plane at distance z from the wall."""
        d, c = self.ray(uv), self.centre
        if abs(d[2]) < 1e-9:
            return None
        s = (z - c[2]) / d[2]
        return c + s * d if s > 0 else None

    def ball_radius_px(self, centre, radius: float) -> float:
        """Apparent radius of a ball, from its angular size."""
        p = self.R @ np.asarray(centre, float) + self.t
        dist = max(float(np.linalg.norm(p)), radius * 1.01)
        cos = max(p[2] / dist, 0.2)
        f = 0.5 * (self.K[0, 0] + self.K[1, 1])
        # Geometric mean of the ellipse axes: 1/cos across, 1/cos^2 along.
        return f * np.tan(np.arcsin(radius / dist)) / cos**1.5

    def ball_position(self, uv, radius_px: float, radius: float) -> np.ndarray:
        """3D centre of a ball of known size, from its image circle."""
        d = self.ray(uv)
        cos = max((self.R @ d)[2], 0.2)
        f = 0.5 * (self.K[0, 0] + self.K[1, 1])
        angle = np.arctan(max(radius_px, 0.5) * cos**1.5 / f)
        return self.centre + d * (radius / np.sin(angle))
