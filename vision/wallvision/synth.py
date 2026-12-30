"""Simulated camera footage of a ball thrown at the projected game.

Used to measure and to train the ball finder, because it knows the true answer
and can cover lighting and ball colours that would take days to film. It models
what makes real footage hard: projector light colouring the ball, the ball's
shadow on the picture, motion blur, sensor noise and video compression.
"""

from __future__ import annotations

from dataclasses import dataclass, replace

import cv2
import numpy as np

from .camera import WallCamera

PICTURE = (3.2, 1.8)  # metres
BOTTOM = 0.45  # height of the picture's lower edge
SIZE = (1920, 1080)

# Linear-light reflectance.
BALLS = {
    "red": (0.62, 0.03, 0.03),
    "blue": (0.03, 0.10, 0.55),
    "green": (0.05, 0.40, 0.08),
    "yellow": (0.80, 0.62, 0.03),
    "orange": (0.80, 0.22, 0.02),
    "pink": (0.80, 0.22, 0.42),
    "white": (0.85, 0.85, 0.82),
    "black": (0.03, 0.03, 0.03),
}
# Light given off by fluorescent paint under a UV lamp, at full strength.
GLOWS = {
    "orange": (1.00, 0.25, 0.02),
    "pink": (1.00, 0.08, 0.35),
    "yellow": (0.80, 0.95, 0.05),
    "green": (0.10, 1.00, 0.12),
    "blue": (0.05, 0.25, 1.00),
}
# Room light and shutter time. The projector adds about 1.0 on the wall.
LIGHTS = {
    "dark": (0.02, 1 / 30),
    "dim": (0.10, 1 / 40),
    "normal": (0.45, 1 / 80),
    "bright": (1.40, 1 / 160),
}


@dataclass(frozen=True)
class Ball:
    path: object  # centre as a function of shutter time, 0..1
    albedo: tuple
    radius: float = 0.08
    glow: tuple = (0.0, 0.0, 0.0)


@dataclass(frozen=True)
class Person:
    """A cut-out standing on the floor."""

    rgba: np.ndarray
    x: float
    z: float
    height: float


@dataclass(frozen=True)
class Room:
    camera: WallCamera
    projector: np.ndarray  # position, metres
    ambient: float
    shutter: float
    warmth: np.ndarray  # colour of the room light
    wall: np.ndarray  # reflectance of the wall paint


def look_at(centre, target, f) -> WallCamera:
    centre = np.asarray(centre, float)
    forward = np.asarray(target, float) - centre
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, [0, 1, 0])
    right /= np.linalg.norm(right)
    R = np.stack([right, np.cross(forward, right), forward])
    K = np.array([[f, 0, SIZE[0] / 2], [0, f, SIZE[1] / 2], [0, 0, 1]], float)
    return WallCamera(K, np.zeros(5), R, -R @ centre)


def random_room(rng, light: str, fill: float | None = None) -> Room:
    """fill is the share of the camera frame taken by the game, for a phone
    aimed at the picture; None gives a loose view of the whole wall."""
    ambient, shutter = LIGHTS[light]
    cam = look_at(
        (rng.uniform(0.6, 2.6), rng.uniform(1.5, 2.3), rng.uniform(4.0, 5.2)),
        (1.6 + rng.uniform(-0.15, 0.15), 1.25 + rng.uniform(-0.1, 0.1), 0),
        rng.uniform(1250, 1500),
    )
    if fill is not None:
        # Either close to the wall, or far away and zoomed in.
        place = np.array([rng.uniform(0.7, 2.5), rng.uniform(1.4, 2.4), rng.uniform(2.7, 5.2)])
        aim = np.array([PICTURE[0] / 2 + rng.uniform(-0.05, 0.05), BOTTOM + PICTURE[1] / 2 + rng.uniform(-0.04, 0.04), 0])
        cam = look_at(place, aim, fill * SIZE[0] * np.linalg.norm(place - aim) / PICTURE[0])
    return Room(
        camera=cam,
        projector=np.array([rng.uniform(1.0, 2.2), rng.uniform(2.3, 3.0), rng.uniform(3.6, 5.0)]),
        ambient=ambient * rng.uniform(0.7, 1.4),
        shutter=shutter * rng.uniform(0.8, 1.2),
        warmth=np.array([1.0, rng.uniform(0.85, 1.0), rng.uniform(0.65, 1.0)]),
        wall=np.array([0.80, 0.79, 0.76]) * rng.uniform(0.8, 1.0),
    )


def with_uv_lamp(rng, room: Room) -> Room:
    """The lamp itself adds a little violet light to the whole room."""
    violet = np.array([0.45, 0.12, 1.0]) * rng.uniform(0.01, 0.08)
    total = room.ambient * room.warmth + violet
    return replace(room, ambient=float(total.max()), warmth=total / total.max())


def linear(img) -> np.ndarray:
    return (np.asarray(img, np.float32) / 255.0) ** 2.2


class Stage:
    """One room with one game picture, ready to render balls into."""

    def __init__(self, room: Room, picture_rgb: np.ndarray, rng):
        self.room, self.rng = room, rng
        self.pic = cv2.GaussianBlur(linear(picture_rgb), (0, 0), 1.2)
        h, w = self.pic.shape[:2]
        x0, y0 = 0.0, BOTTOM
        x1, y1 = PICTURE[0], BOTTOM + PICTURE[1]
        corners = room.camera.project([(x0, y1, 0), (x1, y1, 0), (x1, y0, 0), (x0, y0, 0)])
        H = cv2.getPerspectiveTransform(np.float32([[0, 0], [w, 0], [w, h], [0, h]]), np.float32(corners))
        beam = cv2.warpPerspective(self.pic, H, SIZE, flags=cv2.INTER_AREA)
        lamp = room.ambient * room.warmth
        light = np.empty((SIZE[1], SIZE[0], 3), np.float32)
        light[:] = lamp
        base = light * room.wall
        # Floor: below the line where it meets the wall.
        a, b = room.camera.project([(-6, 0, 0), (9, 0, 0)])
        xs = np.arange(SIZE[0])
        line = a[1] + (b[1] - a[1]) * (xs - a[0]) / (b[0] - a[0])
        floor = np.arange(SIZE[1])[:, None] > line[None]
        base[floor] = lamp * np.array([0.32, 0.22, 0.14]) + 0.02
        self.beam = np.where(floor[..., None], 0, beam * room.wall).astype(np.float32)
        self.base = base.astype(np.float32)
        lit = self.base + self.beam
        self.exposure = 0.30 / max(float(lit.mean()), 0.03) ** 0.75

    def _beam_at(self, p) -> np.ndarray:
        """Projector light reaching a point in the room: a blurred picture colour."""
        s = self.room.projector
        q = s + (np.asarray(p) - s) * s[2] / max(s[2] - p[2], 1e-3)
        u, v = q[0] / PICTURE[0], 1 - (q[1] - BOTTOM) / PICTURE[1]
        if not (0 <= u < 1 and 0 <= v < 1):
            return np.zeros(3)
        h, w = self.pic.shape[:2]
        y, x = int(v * h), int(u * w)
        r = max(4, w // 40)
        closer = (s[2] / max(s[2] - p[2], 0.8)) ** 2
        return self.pic[max(0, y - r) : y + r, max(0, x - r) : x + r].reshape(-1, 3).mean(0) * closer

    # -- drawing ----------------------------------------------------------

    def _to_wall(self, p):
        """Where the projector throws the shadow of a point, and its size there."""
        s = self.room.projector
        g = s[2] / max(s[2] - p[2], 1e-3)
        return s + (np.asarray(p) - s) * g, g

    def _ball_shadow(self, ball: Ball, steps: int) -> np.ndarray:
        cam = self.room.camera
        total = np.zeros((SIZE[1], SIZE[0]), np.float32)
        for k in range(steps):
            q, g = self._to_wall(ball.path((k + 0.5) / steps))
            if not (-3 < q[0] < 7 and -1 < q[1] < 5):
                continue
            u, v = cam.project([(q[0], q[1], 0)])[0]
            rad = cam.ball_radius_px((q[0], q[1], 0), ball.radius) * g
            one = np.zeros_like(total)
            cv2.circle(one, (int(u * 8), int(v * 8)), int(rad * 8), 1.0, -1, cv2.LINE_AA, 3)
            total += one / steps
        return total

    def _person_corners(self, who: Person) -> np.ndarray:
        h, w = who.rgba.shape[:2]
        half = who.height * w / h / 2
        return np.array([(who.x - half, who.height, who.z), (who.x + half, who.height, who.z), (who.x + half, 0, who.z), (who.x - half, 0, who.z)])

    def _warp(self, img, corners_px):
        h, w = img.shape[:2]
        H = cv2.getPerspectiveTransform(np.float32([[0, 0], [w, 0], [w, h], [0, h]]), np.float32(corners_px))
        return cv2.warpPerspective(img, H, SIZE, flags=cv2.INTER_AREA)

    def _draw_person(self, frame, who: Person) -> np.ndarray:
        room = self.room
        px = room.camera.project(self._person_corners(who))
        alpha = self._warp(who.rgba[..., 3].astype(np.float32) / 255, px)
        paint = self._warp(linear(who.rgba[..., :3]), px)
        light = room.ambient * room.warmth + 0.10 * self.beam.mean((0, 1)) + 0.5 * self._beam_at((who.x, who.height * 0.8, who.z))
        frame *= 1 - alpha[..., None]
        frame += paint * light.astype(np.float32) * alpha[..., None]
        return alpha

    def _draw_ball(self, frame, ball: Ball, steps: int):
        """Paints a ball; returns (u, v, radius) at mid-exposure, or None if out of view."""
        room, cam = self.room, self.room.camera
        mid = ball.path(0.5)
        if (cam.R @ mid + cam.t)[2] < 0.5:
            return None
        uv = cam.project(mid)[0]
        r_px = cam.ball_radius_px(mid, ball.radius)
        if not (0 <= uv[0] < SIZE[0] and 0 <= uv[1] < SIZE[1]):
            return None
        ends = np.array([cam.project(ball.path(s))[0] for s in (0.0, 1.0)])
        lo = np.maximum(np.floor(np.minimum(ends.min(0), uv) - r_px - 3).astype(int), 0)
        hi = np.minimum(np.ceil(np.maximum(ends.max(0), uv) + r_px + 3).astype(int), SIZE)
        X, Y = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
        to_beam = cam.R @ (room.projector - mid)
        to_beam /= np.linalg.norm(to_beam)
        up = cam.R @ np.array([0.0, 1.0, 0.0])
        lamp = room.ambient * room.warmth
        glow = self._beam_at(mid)
        spill = 0.10 * self.beam.mean((0, 1))
        acc = np.zeros((*X.shape, 3), np.float32)
        alpha = np.zeros(X.shape, np.float32)
        for k in range(steps):
            c = cam.project(ball.path((k + 0.5) / steps))[0]
            nx, ny = (X - c[0]) / r_px, (Y - c[1]) / r_px
            rr = nx**2 + ny**2
            a = np.clip((1 - np.sqrt(rr)) * r_px + 0.5, 0, 1)
            n = np.stack([nx, ny, -np.sqrt(np.clip(1 - rr, 0, 1))], -1)
            sky = 0.55 + 0.45 * (n @ up)
            lam = np.clip(n @ to_beam, 0, 1)
            shine = np.asarray(ball.glow) * (0.7 - 0.3 * n[..., 2:])  # brightest facing us
            acc += (np.asarray(ball.albedo) * (lamp * sky[..., None] + spill + glow * lam[..., None]) + shine) * a[..., None]
            alpha += a
        part = frame[lo[1] : hi[1], lo[0] : hi[0]]
        part *= 1 - (alpha / steps)[..., None]
        part += acc / steps
        return float(uv[0]), float(uv[1]), float(r_px)

    def render(self, balls=(), people=(), quality=None):
        """One RGB frame, and for each ball (u, v, radius, visible share) or None."""
        rng, steps = self.rng, 9
        shade = np.zeros((SIZE[1], SIZE[0]), np.float32)
        for ball in balls:
            shade = np.maximum(shade, self._ball_shadow(ball, steps))
        for who in people:
            spots = [self._to_wall(c)[0] for c in self._person_corners(who)]
            px = self.room.camera.project([(q[0], q[1], 0) for q in spots])
            shade = np.maximum(shade, self._warp(who.rgba[..., 3].astype(np.float32) / 255, px))
        frame = self.base + self.beam * (1 - np.clip(shade, 0, 1))[..., None]

        # Far to near, so nearer things cover farther ones.
        order = [(b.path(0.5)[2], 0, i) for i, b in enumerate(balls)] + [(p.z, 1, i) for i, p in enumerate(people)]
        truth = [None] * len(balls)
        for _, kind, i in sorted(order):
            if kind == 0:
                t = self._draw_ball(frame, balls[i], steps)
                truth[i] = None if t is None else [*t, 1.0]
            else:
                alpha = self._draw_person(frame, people[i])
                for t in truth:
                    if t is not None:
                        u, v, rad = t[:3]
                        x0, y0 = int(max(u - rad, 0)), int(max(v - rad, 0))
                        area = alpha[y0 : int(v + rad) + 1, x0 : int(u + rad) + 1]
                        t[3] *= 1 - float(area.mean()) if area.size else 1.0

        img = frame * self.exposure
        gain = 0.0006 * self.exposure**1.2 + 0.0002
        noise = rng.normal(size=img.shape).astype(np.float32)
        img = img + noise * np.sqrt(gain * np.clip(img, 0, None) + 1.2e-5 * self.exposure**2)
        img = np.clip(img, 0, 1) ** (1 / 2.2)
        img = cv2.GaussianBlur((img * 255).astype(np.uint8), (0, 0), 0.7)
        q = int(rng.integers(45, 88)) if quality is None else quality
        img = cv2.imdecode(cv2.imencode(".jpg", img, [cv2.IMWRITE_JPEG_QUALITY, q])[1], cv2.IMREAD_COLOR)
        return img, truth


def throw_path(rng, room: Room, when: float | None = None):
    """A ball somewhere along a random throw at the picture."""
    target = np.array([rng.uniform(0.15, 3.05), BOTTOM + rng.uniform(0.1, 1.7), 0.08])
    start = np.array([target[0] + rng.uniform(-0.8, 0.8), rng.uniform(0.9, 1.6), rng.uniform(2.2, 3.0)])
    T = rng.uniform(0.3, 0.6)
    g = np.array([0.0, -9.81, 0.0])
    v = (target - start - 0.5 * g * T * T) / T
    t0 = (rng.uniform(0.02, 0.98) if when is None else when) * T
    return lambda s: start + v * (t0 + (s - 0.5) * room.shutter) + 0.5 * g * (t0 + (s - 0.5) * room.shutter) ** 2
