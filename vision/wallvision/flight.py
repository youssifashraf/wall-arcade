"""Ball tracking and wall hits.

Colour never decides what is a ball or a hit. A hit is reported only for something that was
seen travelling through the room, under gravity, until its path met the wall.
Ball-shaped graphics in the projected picture never do that.
"""

from __future__ import annotations

from collections import deque
from dataclasses import dataclass, field

import numpy as np
from scipy.optimize import least_squares, linear_sum_assignment

from .bounce import BounceFinder
from .camera import WallCamera

GRAVITY = np.array([0.0, -9.81, 0.0])
BOUNCE = np.array([0.75, 0.75, -0.5])  # what a soft ball keeps of its speed


@dataclass(frozen=True)
class BallSeen:
    """One ball found in one frame."""

    u: float
    v: float
    radius_px: float
    score: float = 1.0
    colour: tuple[float, float] = (0.0, 0.0)  # see colours.ball_colour


@dataclass(frozen=True)
class Hit:
    track_id: int
    time: float
    x: float  # metres on the wall
    y: float
    speed: float  # metres per second at contact
    release_time: float
    release_point: np.ndarray  # where the flight was first seen
    colour: tuple[float, float] = (0.0, 0.0)  # average over the flight


@dataclass(frozen=True)
class FlightConfig:
    ball_radius: float = 0.08
    window: int = 12  # frames used for one flight fit
    min_points: int = 4
    pixel_sigma: float = 1.5
    radius_sigma: float = 0.08  # as a fraction of the radius
    min_approach: float = 1.5  # m/s towards the wall
    min_travel: float = 0.45  # metres of approach needed before a hit counts
    max_misfit: float = 1.5  # RMS residual, in sigmas
    gate_px: float = 140.0
    max_gap: float = 0.25  # seconds a track survives unseen
    contact_slack: float = 0.08  # allowed error in the predicted contact time
    floor: float = 0.0  # height of the floor in world coordinates
    max_wait: int = 3  # frames a ball may fly on after its predicted contact
    min_speed: float = 2.0  # m/s at the wall; pictures and waving hands are slower
    patience: float = 0.17  # seconds to wait for the bounce of a ball that is still in view


@dataclass
class _Track:
    id: int
    times: deque
    seen: deque
    hit_done: bool = False
    path: tuple | None = None  # (t0, position, velocity)
    release: tuple | None = None
    travel_from: float | None = None
    waited: int = 0
    flying_at: float = 0.0  # last time it was seen flying on past the predicted contact
    log: deque = field(default_factory=lambda: deque(maxlen=12))  # (time, (u, v, radius))


def _at(path, t):
    t0, p, v = path
    s = t - t0
    return p + v * s + 0.5 * GRAVITY * s * s


class FlightTracker:
    def __init__(self, camera: WallCamera, config: FlightConfig = FlightConfig()):
        self.camera = camera
        self.cfg = config
        self.tracks: list[_Track] = []
        self._next = 1
        self.bounces = BounceFinder(camera, config.ball_radius)
        self.recent: deque[Hit] = deque(maxlen=8)

    # -- public -----------------------------------------------------------

    def update(self, time: float, balls: list[BallSeen]) -> list[Hit]:
        """Add one frame. Returns the wall hits it confirms."""
        # A ball cut off by the edge of the camera's view looks smaller than it is.
        wide, high = 2 * self.camera.K[0, 2], 2 * self.camera.K[1, 2]
        balls = [b for b in balls if 0.8 * b.radius_px < b.u < wide - 0.8 * b.radius_px and 0.8 * b.radius_px < b.v < high - 0.8 * b.radius_px]
        self._associate(time, balls)
        hits = []
        for tr in self.tracks:
            hit = self._check(tr, time)
            # One ball may be followed as two for a moment; it still hit only once.
            if hit and not any(abs(h.time - hit.time) < 0.25 and np.hypot(h.x - hit.x, h.y - hit.y) < 0.8 for h in self.recent):
                self.recent.append(hit)
                hits.append(hit)
        self.tracks = [t for t in self.tracks if time - t.times[-1] <= self.cfg.max_gap]
        return hits

    # -- association ------------------------------------------------------

    def _predict_px(self, tr: _Track, time: float) -> np.ndarray:
        if tr.path is not None and not tr.hit_done:
            return self.camera.project(_at(tr.path, time))[0]
        last = np.array([tr.seen[-1].u, tr.seen[-1].v])
        if len(tr.seen) < 2 or tr.times[-1] == tr.times[-2]:
            return last
        prev = np.array([tr.seen[-2].u, tr.seen[-2].v])
        rate = (last - prev) / (tr.times[-1] - tr.times[-2])
        return last + rate * min(time - tr.times[-1], 0.1)

    def _associate(self, time: float, balls: list[BallSeen]) -> None:
        free = set(range(len(balls)))
        if self.tracks and balls:
            cost = np.full((len(self.tracks), len(balls)), 1e6)
            for i, tr in enumerate(self.tracks):
                guess = self._predict_px(tr, time)
                last = np.array([tr.seen[-1].u, tr.seen[-1].v])
                for j, b in enumerate(balls):
                    uv = np.array([b.u, b.v])
                    # A bounce breaks the prediction, so the last place also counts.
                    d = min(np.linalg.norm(uv - guess), 1.3 * np.linalg.norm(uv - last))
                    ratio = abs(np.log(b.radius_px / tr.seen[-1].radius_px))
                    if d < self.cfg.gate_px and ratio < 0.6:
                        cost[i, j] = d + 40 * ratio
            for i, j in zip(*linear_sum_assignment(cost)):
                if cost[i, j] < 1e6:
                    self.tracks[i].times.append(time)
                    self.tracks[i].seen.append(balls[j])
                    free.discard(j)
        for tr in self.tracks:
            if tr.times[-1] == time:
                b = tr.seen[-1]
                tr.log.append((time, (b.u, b.v, b.radius_px)))
        for j in free:
            n = self.cfg.window
            self.tracks.append(
                _Track(self._next, deque([time], maxlen=n), deque([balls[j]], maxlen=n))
            )
            self.tracks[-1].log.append((time, (balls[j].u, balls[j].v, balls[j].radius_px)))
            self._next += 1

    # -- flight fit and contact -------------------------------------------

    def _fit(self, times, seen):
        """Least-squares throw through the measurements, with its misfit."""
        cfg, cam = self.cfg, self.camera
        times = np.asarray(times)
        t0 = times[-1]
        s = times - t0
        pos = np.array([cam.ball_position((b.u, b.v), b.radius_px, cfg.ball_radius) for b in seen])
        free = pos - 0.5 * GRAVITY * (s**2)[:, None]
        A = np.column_stack([np.ones_like(s), s])
        start = np.linalg.lstsq(A, free, rcond=None)[0].ravel()
        uv = np.array([[b.u, b.v] for b in seen])
        rad = np.array([b.radius_px for b in seen])

        def residual(q):
            p = q[:3] + np.outer(s, q[3:]) + 0.5 * GRAVITY * (s**2)[:, None]
            r = np.array([cam.ball_radius_px(x, cfg.ball_radius) for x in p])
            return np.concatenate(
                [
                    ((cam.project(p) - uv) / cfg.pixel_sigma).ravel(),
                    np.log(r / rad) / cfg.radius_sigma,
                ]
            )

        out = least_squares(residual, start, loss="soft_l1", max_nfev=25)
        misfit = float(np.sqrt(np.mean(residual(out.x) ** 2)))
        return (t0, out.x[:3], out.x[3:]), misfit

    def _contact_time(self, path) -> float | None:
        t0, p, v = path
        if v[2] > -self.cfg.min_approach:
            return None
        return t0 + (self.cfg.ball_radius - p[2]) / v[2]

    def _flies_on(self, tr: _Track, now: float, contact: float) -> bool:
        """After the predicted contact: did the ball fly on instead of bouncing?

        Depth is the least certain part of a path, so the prediction may be early.
        """
        if tr.times[-1] != now or tr.waited >= self.cfg.max_wait:
            return False
        on = _at(tr.path, now)
        speed = tr.path[2] + GRAVITY * (contact - tr.path[0])
        back = _at(tr.path, contact) + BOUNCE * speed * (now - contact)
        seen = np.array([tr.seen[-1].u, tr.seen[-1].v])
        flown, bounced = np.linalg.norm(self.camera.project([on, back]) - seen, axis=1)
        return flown + 2 * self.cfg.pixel_sigma < 0.6 * bounced

    def _check(self, tr: _Track, now: float) -> Hit | None:
        cfg = self.cfg
        if tr.hit_done:
            return None
        if tr.times[-1] == now:
            b = self.bounces.find([t for t, _ in tr.log], [q for _, q in tr.log])
            if b is not None and b.speed >= cfg.min_speed:
                tr.hit_done = True
                begin = tr.log[0]
                start = tr.release[1] if tr.release else self.camera.ball_position(begin[1][:2], begin[1][2], cfg.ball_radius)
                colour = tuple(np.mean([x.colour for x in tr.seen], axis=0).tolist())
                return Hit(tr.id, b.time, b.x, b.y, b.speed, tr.release[0] if tr.release else begin[0], start, colour)

        due = None if tr.path is None else self._contact_time(tr.path)
        flies = due is not None and due <= now and self._flies_on(tr, now, due)
        if flies:
            tr.waited += 1
            tr.flying_at = now

        if (due is None or due > now or flies) and tr.times[-1] == now and len(tr.times) >= cfg.min_points:
            path, misfit = self._fit(tr.times, tr.seen)
            if misfit <= cfg.max_misfit and path[2][2] <= -cfg.min_approach:
                tr.path = path
                first = _at(path, tr.times[0])
                if tr.release is None:
                    tr.release = (tr.times[0], first)
                    tr.travel_from = first[2]
            elif tr.path is not None and self._contact_time(tr.path) > now + cfg.contact_slack:
                # It stopped following the throw before reaching the wall:
                # carried, caught or knocked away.
                tr.path = tr.release = tr.travel_from = None
            elif tr.path is None and len(tr.times) > cfg.min_points:
                # The window may still hold frames from before the release.
                tr.times.popleft()
                tr.seen.popleft()

        if tr.path is None:
            return None
        contact = self._contact_time(tr.path)
        if contact is None or contact > now or flies:
            return None
        contact = max(contact, tr.flying_at)
        if tr.travel_from - cfg.ball_radius < cfg.min_travel:
            # Seen only close to the wall: a prediction is not enough, it must bounce.
            tr.path = tr.release = tr.travel_from = None
            return None
        if tr.times[-1] == now:
            # Still in view, so the bounce itself will show the place. Without a
            # bounce it was only waved about.
            if now - contact >= cfg.patience:
                tr.path = tr.release = tr.travel_from = None
            return None

        centre = _at(tr.path, contact)
        if centre[1] < cfg.floor:
            tr.hit_done = True  # it reached the floor first
            return None
        # The depth is known at contact, so the image ray fixes the exact spot.
        spot = self.camera.on_plane(self.camera.project(centre)[0], cfg.ball_radius)
        spot = centre if spot is None else spot
        velocity = tr.path[2] + GRAVITY * (contact - tr.path[0])
        tr.hit_done = True
        if np.linalg.norm(velocity) < cfg.min_speed:
            return None
        return Hit(
            track_id=tr.id,
            time=float(contact),
            x=float(spot[0]),
            y=float(spot[1]),
            speed=float(np.linalg.norm(velocity)),
            release_time=float(tr.release[0]),
            release_point=tr.release[1],
            colour=tuple(np.mean([b.colour for b in tr.seen], axis=0).tolist()),
        )
