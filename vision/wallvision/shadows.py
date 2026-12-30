"""The projector as a second camera.

A ball's shadow on the wall is the ball as seen from the projector. So once the
projector's place is known, shadows can be followed with the same code that
follows balls, and a ball that has no contrast in the camera picture (a red one
in front of a red monster) still shows where and when it lands.

The projector's place is learned from balls that are seen together with their
shadows: ball, shadow and projector lie on one line.
"""

from __future__ import annotations

from collections import deque
from dataclasses import replace

import numpy as np

from .camera import WallCamera
from .colours import paint
from .flight import BallSeen, FlightConfig, Hit
from .landing import LandingTracker
from .movers import SCALE, Mover
from .scenery import Scenery

FOCAL = 1000.0  # of the pretended camera; any value will do


def projector_view(place: np.ndarray) -> WallCamera:
    """A camera at the projector's place that looks straight at the wall."""
    R = np.diag([1.0, -1.0, -1.0])  # right stays right, pixels count downwards
    K = np.array([[FOCAL, 0, 0], [0, FOCAL, 0], [0, 0, 1.0]])
    return WallCamera(K, np.zeros(5), R, -R @ np.asarray(place, float))


class ProjectorFinder:
    """Collects pairs of ball and shadow, and finds the projector from them.

    The camera, a ball, its shadow and the projector lie in one plane. So all
    pairs together show the direction from the camera to the projector, whichever
    of the two was the ball. The ball is the one that is nearer to that direction.
    How far away the projector is, only the balls' sizes tell, and only roughly.
    """

    enough = 10  # pairs that agree
    share = 0.35  # of all pairs, that must agree
    most = 300
    close = 9.0  # pixels

    def __init__(self, camera: WallCamera, radius: float, width: float):
        self.camera, self.radius, self.width = camera, radius, width
        self.f = 0.5 * (camera.K[0, 0] + camera.K[1, 1])
        self.pairs: list[tuple] = []  # (ray, ray, radius, radius, misfit as a shadow, the same)
        self.place: np.ndarray | None = None
        self.good = np.zeros(0, bool)
        self._tried = 0

    def add(self, one, two) -> None:
        """Both are (u, v, radius, misfit as a shadow) in camera pixels."""
        self.pairs = (self.pairs + [(*self.camera.ray(one[:2]), *self.camera.ray(two[:2]), one[2], two[2], one[3], two[3])])[-self.most :]
        self._new = getattr(self, "_new", 0) + 1

    def _off(self, e, A, B) -> np.ndarray:
        """Pixels by which the first of each pair misses the plane of the second and e (many e at once)."""
        n = np.cross(B[None], e[:, None])
        return self.f * np.abs((n * A[None]).sum(2)) / np.maximum(np.linalg.norm(n, axis=2), 1e-6)

    def solve(self) -> np.ndarray | None:
        """The projector's place. Works again only when there is clearly more to learn from."""
        n = len(self.pairs)
        if n < self.enough or getattr(self, "_new", 0) < max(3, 0.25 * self._tried):
            return self.place
        self._tried, self._new = n, 0
        P = np.array(self.pairs)
        A, B = P[:, :3], P[:, 3:6]
        N = np.cross(A, B)
        N /= np.maximum(np.linalg.norm(N, axis=1), 1e-9)[:, None]
        i, j = np.triu_indices(min(n, 70), 1)
        E = np.cross(N[-70:][i], N[-70:][j])
        size = np.linalg.norm(E, axis=1)
        E = E[size > 0.03] / size[size > 0.03, None]
        if not len(E):
            return self.place
        off = np.maximum(self._off(E, A, B), self._off(E, B, A))
        e = E[int(np.argmax(np.maximum(0, 1 - (off / self.close) ** 2).sum(1)))]
        for _ in range(3):
            good = np.maximum(self._off(e[None], A, B), self._off(e[None], B, A))[0] < self.close
            if good.sum() < 3:
                return self.place
            e = np.linalg.svd(N[good])[2][2]
        # Along the line both ways: the darker one of each pair must be the farther one.
        dark = np.where(P[:, 8] < P[:, 9], 1, -1) * np.minimum(np.abs(P[:, 8] - P[:, 9]), 0.3)
        nearer = np.sign((B @ e) - (A @ e))  # +1: the second is nearer to e
        vote = float((dark * nearer)[good].sum())
        e = e if vote >= 0 else -e
        self.good = good
        if good.sum() < self.enough or good.sum() < self.share * n:
            return self.place
        self.place = self._far(e, A[good], B[good], P[good, 6], P[good, 7])
        return self.place

    def _far(self, e, A, B, ra, rb) -> np.ndarray:
        swap = (B @ e) > (A @ e)  # then the second is the ball
        ball, shade = np.where(swap[:, None], B, A), np.where(swap[:, None], A, B)
        r = np.where(swap, rb, ra)
        eye = self.camera.centre
        S = eye - shade * (eye[2] / shade[:, 2])[:, None]
        usual = np.array([0.5 * self.width, 0.5 * self.width, 1.1 * self.width])
        spread = np.array([0.5, 0.35, 0.40]) * self.width
        best = None
        for far in np.geomspace(0.15, 2.5, 40) * self.width:
            place = eye + far * e
            if place[2] < 0.4 * self.width:
                continue
            at = meet(S, place, eye, ball)
            size = np.log([self.camera.ball_radius_px(p, self.radius) for p in at]) - np.log(r)
            scale = np.median(size)  # the balls' true size is not known exactly
            cost = np.log1p(((size - scale) / 0.12) ** 2).sum() + (scale / 0.12) ** 2 + (((place - usual) / spread) ** 2).sum()
            if best is None or cost < best[0]:
                best = (cost, place)
        return self.place if best is None else best[1]


def meet(shadows, projector, eye, rays) -> np.ndarray:
    """The balls' places: on the lines from shadow to projector, nearest to the camera's rays."""
    line = projector - shadows
    line = line / np.linalg.norm(line, axis=-1, keepdims=True)
    w = shadows - eye
    c = (line * rays).sum(-1)
    a = (c * (rays * w).sum(-1) - (line * w).sum(-1)) / np.maximum(1 - c * c, 1e-6)
    return shadows + np.maximum(a, 0)[..., None] * line


class Fusion:
    """Puts together what the network, the moving things and the shadows say.

    Two trackers look for bounces: one follows balls as the camera sees them, the
    other follows shadows as the projector sees the balls. What either of them
    confirms is a hit; what both confirm is still one hit.
    """

    dark = 0.12  # misfit below which a mover looks like a shadow
    maybe = 0.50  # and below which it may be one, when its ball is seen too
    ball_sizes = (0.62, 1.7)  # radius, compared with a ball at the wall
    same = (0.30, 0.8)  # seconds and metres within which two hits are one

    def __init__(self, camera: WallCamera, config: FlightConfig, width: float, projector: np.ndarray | None = None):
        self.camera, self.config, self.width = camera, config, width
        size = (width, width * 9 / 16)
        self.balls, self.scenery = LandingTracker(camera, config, size), Scenery()
        # Eyes that blink and lamps that flash come back to the same place.
        self.still = Scenery(window=20.0, often=4)
        self.projector = ProjectorFinder(camera, config.ball_radius, width)
        self.shadows: LandingTracker | None = None
        self.view: WallCamera | None = None
        middle = np.array([width / 2, width * 9 / 32, config.ball_radius])
        self.usual = camera.ball_radius_px(middle, config.ball_radius)
        self.recent: deque[Hit] = deque(maxlen=12)
        self.coloured: deque = deque(maxlen=120)  # (time, x, y, colour) of all balls, on the wall behind them
        if projector is not None:  # known from an earlier time
            self._use(np.asarray(projector, float))

    def update(self, now: float, network: list[BallSeen], movers: list[Mover], pictures: tuple[np.ndarray, np.ndarray] | None = None) -> list[Hit]:
        """Add one picture, and what was found in it. Returns the hits it makes certain.

        pictures are those of the MoverFinder; without them the balls have no colour."""
        def fits(m):
            if not self.ball_sizes[0] * self.usual <= m.radius_px <= self.ball_sizes[1] * self.usual:
                return False
            # What the picture's edge cuts off seems to be in the wrong place.
            at = self.camera.on_plane((m.u, m.v), 0.0)
            r = self.config.ball_radius
            return at is not None and r < at[0] < self.width - r and r < at[1] < self.width * 9 / 16 - r

        movers = [m for m in movers if fits(m)]
        going = self.still.moving(now, [BallSeen(m.u, m.v, m.radius_px) for m in movers])
        places = {(b.u, b.v) for b in going}
        movers = [m for m in movers if (m.u, m.v) in places]
        self._learn(network, movers)
        dark = {id(m) for m in movers if self._is_shadow(m, network, movers)}
        # The network sometimes takes a shadow for a ball.
        network = [b for b in network if not any(id(m) in dark and np.hypot(m.u - b.u, m.v - b.v) < 0.7 * b.radius_px for m in movers)]
        shadows = [m for m in movers if id(m) in dark or (m.shadow < self.dark and not self._near(m, network))]

        extra = []
        for m in movers:
            if self._near(m, network) or id(m) in dark:
                continue
            # A dark one may be the shadow of a ball that is out of sight.
            alone = m.shadow < self.dark and self.view is not None
            extra.append(BallSeen(m.u, m.v, m.radius_px, LandingTracker.dim if alone else 0.30))
        balls = [self._painted(b, pictures) for b in self.scenery.moving(now, network) + extra]
        for b in balls:
            at = self.camera.on_plane((b.u, b.v), self.config.ball_radius)
            if at is not None and np.hypot(*b.colour) > 0.02:
                self.coloured.append((now, at[0], at[1], b.colour))
        for m in shadows:
            at = self.camera.on_plane((m.u, m.v), 0.0)
            if at is not None:
                self.balls.shade.append((now, at[0], at[1]))
        hits = self.balls.update(now, balls)

        if self.shadows is not None:
            seen = []
            for m in shadows:
                at = self.camera.on_plane((m.u, m.v), 0.0)
                if at is None:
                    continue
                # Its size as the projector would see it.
                scale = m.radius_px / self.camera.ball_radius_px(at, self.config.ball_radius)
                u, v = self.view.project(at)[0]
                seen.append(BallSeen(float(u), float(v), float(scale * FOCAL * self.config.ball_radius / self.view.centre[2]), 0.5))
            for h in self.shadows.update(now, seen):
                # Where the ball itself is followed too, that says it better.
                if not self._followed(h):
                    hits.append(replace(h, colour=(0.0, 0.0)))  # a shadow has none
        out = []
        for h in hits:
            if not any(abs(h.time - q.time) < self.same[0] and np.hypot(h.x - q.x, h.y - q.y) < self.same[1] for q in self.recent):
                self.recent.append(h)
                out.append(replace(h, colour=self._colour(h)))
        return out

    @staticmethod
    def _painted(b: BallSeen, pictures) -> BallSeen:
        if pictures is None:
            return replace(b, colour=(0.0, 0.0))
        colour = paint(*pictures, b.u * SCALE - 0.5, b.v * SCALE - 0.5, b.radius_px * SCALE)
        return replace(b, colour=(b.score * colour[0], b.score * colour[1]))

    def _followed(self, h: Hit) -> bool:
        for p in self.balls.tracks:
            if len(p.log) >= 4 and p.score > 1.0 and p.log[0][0] - 0.1 < h.time < p.log[-1][0] + 0.1:
                at = self.camera.on_plane(p.log[-1][1][:2], self.config.ball_radius)
                if at is not None and np.hypot(at[0] - h.x, at[1] - h.y) < 1.0:
                    return True
        return False

    @staticmethod
    def _near(m, others) -> bool:
        return any(np.hypot(m.u - b.u, m.v - b.v) < max(m.radius_px, b.radius_px) for b in others if b is not m)

    def _is_shadow(self, m: Mover, network, movers) -> bool:
        """Is there a ball where the ball of this shadow must be?"""
        if m.shadow >= self.maybe or self.view is None:
            return False
        at = self.camera.on_plane((m.u, m.v), 0.0)
        if at is None:
            return False
        line = at + np.linspace(0.04, 0.80, 36)[:, None] * (self.view.centre - at)
        path = self.camera.project(line)
        for b in [*network, *movers]:
            if b is m or np.hypot(b.u - m.u, b.v - m.v) < 0.8 * m.radius_px or not 0.6 < b.radius_px / m.radius_px < 1.7:
                continue
            if np.min(np.hypot(path[:, 0] - b.u, path[:, 1] - b.v)) < 0.45 * b.radius_px:
                return True
        return False

    def _learn(self, network, movers) -> None:
        """Pairs of things that fly side by side, one of them dark like a shadow."""
        seen = [(m.u, m.v, m.radius_px, m.shadow) for m in movers]
        seen += [(b.u, b.v, b.radius_px, 1.0) for b in network if not self._near(b, movers)]
        for i, a in enumerate(seen):
            mates = [b for b in seen if b is not a and np.hypot(b[0] - a[0], b[1] - a[1]) < 9 * self.usual]
            if len(mates) != 1:
                continue
            b = mates[0]
            apart = np.hypot(b[0] - a[0], b[1] - a[1])
            if any(q is a for q in seen[: seen.index(b)]) and min(a[3], b[3]) < self.dark and 0.65 < a[2] / b[2] < 1.55 and apart > 1.3 * max(a[2], b[2]):
                self.projector.add(a, b)
        before = self.projector.place
        place = self.projector.solve()
        # A place that is known already is given up only for a well founded one.
        if place is None or (self.view is not None and self.projector.good.sum() < 25):
            self.projector.place = before
        elif before is None or np.linalg.norm(place - before) > 0.05:
            self._use(place)

    def _use(self, place: np.ndarray) -> None:
        self.projector.place = place
        self.view = projector_view(place)
        self.shadows = LandingTracker(self.view, self.config, (self.width, self.width * 9 / 16))
        self.shadows.network = False  # it follows only shadows
        self.balls.landings.projector = place

    def _colour(self, h: Hit) -> tuple[float, float]:
        """That of its path, and of all that flew near: the path may be the shadow's."""
        total = np.array(h.colour)
        for t, x, y, c in self.coloured:
            dt, far = abs(t - h.time), np.hypot(x - h.x, y - h.y)
            if dt < 0.4 and far < 1.0:
                total = total + np.array(c) / (1 + (dt / 0.15) ** 2) / (1 + (far / 0.35) ** 2)
        return float(total[0]), float(total[1])
