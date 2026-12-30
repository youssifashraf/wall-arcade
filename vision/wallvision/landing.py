"""Where and when a ball landed, given that it did.

The camera sees nothing but the wall, so a ball that flies through its picture
hits the wall. It need not be proved then that a ball bounced; only the most
likely moment and place are looked for. That also counts throws of which just a
few sightings are left, or whose bounce is too soft to be seen.

For a given moment of contact the whole path (falling in, one radius from the
wall at the contact, falling away) depends on its unknowns linearly. So every
possible moment is simply tried, all at once.

A ball meets its shadow exactly when it touches the wall. Where shadows are seen
too, they say how far from the wall the ball was, much better than its size does.
"""

from __future__ import annotations

from collections import deque
from dataclasses import dataclass

import cv2
import numpy as np

from .camera import WallCamera
from .flight import BallSeen, FlightConfig, Hit

DOWN = np.array([0.0, -1.0, 0.0])
G = 9.81
# Unknowns: x, y, speed in (3), speed out (3). What is usual for them:
ARRIVES = np.array([0.0, 0.0, -4.5])
ARRIVES_SIGMA = np.array([3.5, 3.5, 2.5])
KEEPS = np.array([0.7, 0.7, -0.35])
KEEPS_SIGMA = np.array([1.0, 1.0, 0.9])


@dataclass(frozen=True)
class Landing:
    time: float
    x: float
    y: float
    speed: float
    misfit: float  # RMS, in sigmas
    before: int  # sightings before the contact
    after: int  # and after it
    sure: float  # how much worse it is that the ball has not landed yet
    start: np.ndarray  # place of the first sighting


class LandingFinder:
    early, late, step = 0.10, 0.07, 1 / 120  # seconds before the first and after the last sighting
    size_sigma = 0.20
    shadow_sigma = 0.015  # metres on the wall
    shadow_doubt = 5.0
    unseen = 5.0  # cost of each sighting on the way in that is missing; two are usual
    outside = 12.0  # cost of a contact outside the picture

    def __init__(self, camera: WallCamera, radius: float, size: tuple[float, float] | None = None):
        self.camera, self.radius, self.size = camera, radius, size
        self.projector: np.ndarray | None = None

    def find(self, times, uvr, shadows=()) -> Landing | None:
        """shadows: (time, x, y) on the wall, of this ball."""
        cam = self.camera
        times, uvr = np.asarray(times, float), np.asarray(uvr, float)
        n, t0 = len(times), times[0]
        s = times - t0
        flat = cv2.undistortPoints(uvr[:, None, :2], cam.K, cam.dist)[:, 0]
        f = 0.5 * (cam.K[0, 0] + cam.K[1, 1])
        rough = np.array([cam.ball_position(q[:2], q[2], self.radius) for q in uvr])
        deep = rough @ cam.R[2] + cam.t[2]
        # Three rows for each sighting: what, times a place in the world, must be how much.
        rows = np.stack([cam.R[0] - flat[:, :1] * cam.R[2], cam.R[1] - flat[:, 1:] * cam.R[2], np.repeat(cam.R[2:], n, 0)], 1)
        must = np.stack([flat[:, 0] * cam.t[2] - cam.t[0], flat[:, 1] * cam.t[2] - cam.t[1], deep - cam.t[2]], 1)
        pixels = 1.5 + 0.05 * uvr[:, 2]
        trust = np.stack([f / deep / pixels, f / deep / pixels, 1 / (self.size_sigma * deep)], 1)

        if len(shadows) and self.projector is not None:
            S, P = np.asarray(shadows, float), self.projector
            m = len(S)
            r2 = np.zeros((m, 3, 3))
            r2[:, 0, 0] = r2[:, 1, 1] = P[2]
            r2[:, 0, 2], r2[:, 1, 2] = S[:, 1] - P[0], S[:, 2] - P[1]
            z = np.interp(S[:, 0], times, np.clip(rough[:, 2], 0, 0.8 * P[2]))
            sigma = self.shadow_sigma + 0.10 * z  # metres; the projector's place is not known exactly
            t2 = np.zeros((m, 3))
            t2[:, :2] = (1 / (P[2] - z) / sigma)[:, None]
            rows, trust = np.concatenate([rows, r2]), np.concatenate([trust, t2])
            must = np.concatenate([must, np.column_stack([S[:, 1:] * P[2], np.zeros(m)])])
            s = np.concatenate([s, S[:, 0] - t0])
        known = len(s)
        # Sightings may be quite wrong; a shadow that was matched to its ball hardly.
        doubt = np.where(np.arange(known) < n, 2.0, self.shadow_doubt)[None, :, None]

        tb = np.arange(-self.early, times[-1] - t0 + self.late, self.step)
        d = s[None] - tb[:, None]  # moments x sightings
        T = len(tb)
        before = d < 0
        # place = A q + fixed
        A = np.zeros((T, known, 3, 8))
        A[:, :, 0, 0] = A[:, :, 1, 1] = 1
        for k in range(3):
            A[:, :, k, 2 + k] = np.where(before, d, 0)
            A[:, :, k, 5 + k] = np.where(before, 0, d)
        fixed = np.array([0, 0, self.radius]) + 0.5 * G * (d**2)[:, :, None] * DOWN
        M = np.einsum("nri,tnij->tnrj", rows, A)
        b = must[None] - np.einsum("nri,tni->tnr", rows, fixed)
        usual = np.zeros((6, 8))
        usual[:3, 2:5] = np.diag(1 / ARRIVES_SIGMA)
        usual[3:, 5:8] = np.diag(1 / KEEPS_SIGMA)
        usual[3:, 2:5] = -np.diag(KEEPS / KEEPS_SIGMA)
        wish = np.concatenate([ARRIVES / ARRIVES_SIGMA, np.zeros(3)])
        w = np.repeat(trust[None], T, 0)
        for _ in range(3):
            Mw, bw = M * w[..., None], b * w
            N = np.einsum("tnri,tnrj->tij", Mw, Mw) + usual.T @ usual + 1e-9 * np.eye(8)
            q = np.linalg.solve(N, (np.einsum("tnri,tnr->ti", Mw, bw) + usual.T @ wish)[..., None])[..., 0]
            miss = (np.einsum("tnri,ti->tnr", M, q) - b) * trust
            # A few wrong sightings must not pull the path away.
            w = trust / np.sqrt(1 + (miss / doubt) ** 2)
        cost = (np.log1p((miss / doubt) ** 2) * doubt**2).sum((1, 2)) + ((q @ usual.T - wish) ** 2).sum(1)
        good = (q[:, 4] < -0.3) & (q[:, 7] > -0.3)
        if not good.any():
            return None
        cost = np.where(good, cost, np.inf)
        coming_in = (d[:, :n] <= 0).sum(1)
        fair = cost + self.unseen * np.maximum(0, 2 - coming_in)
        if self.size is not None:
            off = np.maximum(np.maximum(-q[:, :2], q[:, :2] - self.size), 0).max(1)
            fair = fair + self.outside * (off > 0.05)
        i = int(np.argmin(fair))
        coming = cost[tb >= times[-1] - t0].min()
        place = np.einsum("nij,j->ni", A[i], q[i]) + fixed[i]
        return Landing(
            time=float(t0 + tb[i]), x=float(q[i, 0]), y=float(q[i, 1]), speed=float(np.linalg.norm(q[i, 2:5])),
            misfit=float(np.sqrt(cost[i] / (3 * n + 2 * (known - n)))), before=int(coming_in[i]), after=int((d[i, :n] > 0).sum()), sure=float(min(coming - cost[i], 1e3)), start=place[0],
        )


@dataclass
class _Path:
    id: int
    log: list  # (time, (u, v, radius), BallSeen)
    score: float = 0.0
    judged: float | None = None
    guess: tuple | None = None  # (time, x, y) of the landing, one picture ago
    hit_done: bool = False

    @property
    def step(self) -> np.ndarray:
        """Pixels per second, lately."""
        (t0, a, _), (t1, b, _) = self.log[-2:]
        return (np.array(b[:2]) - a[:2]) / (t1 - t0)


class LandingTracker:
    """Joins sightings to paths and counts each ball that flew by as one hit.

    Games are full of things that blink and open near a ball's path. So a path
    may go on in more than one way, a sighting may belong to more than one path,
    and what does not keep moving is dropped at once.
    """

    least = 4  # sightings
    longest = 14
    max_misfit = 1.3
    max_misfit_long = 2.6  # for a long path in which something flew without doubt
    moves = 1.1  # radii per picture (1/30 s), usually; eyes and mouths do far less
    travel = 3.0  # radii that a ball must have moved through the picture
    sure = 25.0
    wait, enough = 4, 7  # sightings after the contact: at least, and when that is all one can ask for
    pairs = 2  # ball and shadow seen together, to tell a landing before the bounce is seen
    ahead = 0.0  # seconds
    clean, very_clean = 1.3, 0.8  # misfits with which that is believed after two pictures, and at once
    agree = (0.035, 0.20)  # seconds and metres between the results of two pictures
    lost = 0.09  # seconds without a sighting after which the flight is over
    falls = 0.6  # seconds in which a ball that bounced may be picked up as a new one
    slowest, fastest = 2.0, 14.0  # metres per second at the wall
    reach = 8.0  # radii per picture (1/30 s) that a ball can move at most
    keep = 60  # paths
    dim = 0.20  # score of a sighting that may be only a shadow
    look = 6  # paths that are examined in one picture, the best ones
    network = True  # False where the network is left out: then movement alone has to do

    def __init__(self, camera: WallCamera, config: FlightConfig = FlightConfig(), size: tuple[float, float] | None = None):
        self.camera, self.cfg = camera, config
        self.landings = LandingFinder(camera, config.ball_radius, size)
        self.tracks: list[_Path] = []
        self.recent: deque[Hit] = deque(maxlen=12)
        self.shade: deque = deque(maxlen=120)  # (time, x, y) of everything that may be a shadow
        self._next = 1

    def update(self, now: float, balls: list[BallSeen]) -> list[Hit]:
        """Add one picture. Returns the hits it makes certain."""
        # A ball cut off by the edge of the camera's view looks smaller than it is.
        wide, high = 2 * self.camera.K[0, 2], 2 * self.camera.K[1, 2]
        balls = [b for b in balls if 0.8 * b.radius_px < b.u < wide - 0.8 * b.radius_px and 0.8 * b.radius_px < b.v < high - 0.8 * b.radius_px]
        self._go_on(now, balls)
        ready = [p for p in self.tracks if len(p.log) >= self.least and p.judged != p.log[-1][0]]
        ready.sort(key=lambda p: -p.score)
        found = []
        for p in ready[: self.look]:
            hit = self._check(p, now)
            if hit is not None:
                found.append((hit[0], hit[1], p))
        hits = []
        for _, hit, p in sorted(found, key=lambda x: x[0]):
            if p.hit_done:
                continue
            used = {(t, q) for t, q, _ in p.log}
            for o in self.tracks:
                if len(used & {(t, q) for t, q, _ in o.log}) >= 2:
                    o.hit_done = True
            if self._falling(hit) or any(abs(h.time - hit.time) < 0.25 and np.hypot(h.x - hit.x, h.y - hit.y) < 0.5 for h in self.recent):
                continue
            self.recent.append(hit)
            hits.append(hit)
        return hits

    def _go_on(self, now: float, balls: list[BallSeen]) -> None:
        out = []
        for p in self.tracks:
            t, q, _ = p.log[-1]
            dt = now - t
            if dt > 0.12:
                # Over; but when pictures were missing it was perhaps not judged yet.
                if dt < 0.5 and len(p.log) >= self.least and p.judged != t and not p.hit_done:
                    out.append(p)
                continue
            here, ways = np.array(q[:2]), []
            for b in balls:
                if not 0.55 < b.radius_px / q[2] < 1.8 or dt <= 0:
                    continue
                move = np.array([b.u, b.v]) - here
                pictures = max(1.0, dt * 30)
                if len(p.log) == 1:
                    far = float(np.linalg.norm(move))
                    if 0.35 * q[2] < far < self.reach * q[2] * pictures:
                        ways.append((0.0, b))
                    continue
                # On at the same speed, or slower after the bounce, and a little pulled down.
                go = p.step * dt
                along = float(np.clip(move @ go / max(go @ go, 1e-6), 0.25, 1.15))
                off = float(np.linalg.norm(move - along * go))
                gate = 0.45 * q[2] + 0.35 * float(np.linalg.norm(go))
                if off < gate:
                    ways.append((1.0 - (off / gate) ** 2, b))
            ways.sort(key=lambda w: -w[0])
            for k, (gain, b) in enumerate(ways if len(p.log) == 1 else ways[:2]):
                log = (p.log + [(now, (b.u, b.v, b.radius_px), b)])[-self.longest :]
                out.append(_Path(p.id if k == 0 else self._new(), log, p.score + gain, None, p.guess, p.hit_done))
            if len(p.log) > 1 and not (ways and ways[0][0] > 0.8):
                # Perhaps none of these was it.
                out.append(_Path(p.id if not ways else self._new(), p.log, p.score - 0.3 * bool(ways), p.judged, p.guess, p.hit_done))
            elif len(p.log) == 1 and dt < 0.05:
                out.append(p)
        out += [_Path(self._new(), [(now, (b.u, b.v, b.radius_px), b)]) for b in balls]
        # Of paths that end alike only the best goes on.
        out.sort(key=lambda p: -p.score)
        seen, self.tracks = set(), []
        for p in out:
            end = tuple((t, q) for t, q, _ in p.log[-3:])
            if end not in seen and len(self.tracks) < self.keep or len(p.log) == 1:
                seen.add(end)
                self.tracks.append(p)

    def _new(self) -> int:
        self._next += 1
        return self._next

    def _shadows_of(self, log) -> list:
        """The shadows that belong to these sightings: on the line from the projector through the ball."""
        P = self.landings.projector
        if P is None or not self.shade:
            return []
        out = []
        for t, q, _ in log:
            here = [s for s in self.shade if s[0] == t]
            if not here:
                continue
            eye, ray = self.camera.centre, self.camera.ray(q[:2])
            own = self.camera.on_plane(q[:2], 0.0)  # what covers this place is the ball itself
            best = None
            for s in here:
                at = np.array([s[1], s[2], 0.0])
                if own is None or np.linalg.norm(at - own) < 0.6 * self.cfg.ball_radius:
                    continue
                line = (P - at) / np.linalg.norm(P - at)
                # Nearest points of the two lines.
                c, w = line @ ray, at - eye
                a = (c * (ray @ w) - line @ w) / max(1 - c * c, 1e-6)
                far = np.linalg.norm(at + a * line - eye - ((at + a * line - eye) @ ray) * ray)
                height = a * line[2]
                if far < 0.10 and -0.05 < height < 0.8 * P[2] and (best is None or far < best[0]):
                    best = (far, s)
            if best is not None:
                out.append(best[1])
        return out

    def _check(self, p: _Path, now: float) -> tuple[float, Hit] | None:
        """How badly it fits, and the hit, once it is certain enough."""
        gone = now - p.log[-1][0]
        if p.hit_done or 0 < gone < self.lost:
            return None
        if gone > 0:
            p.judged = p.log[-1][0]  # nothing new to learn after this
        uvr = np.array([q for _, q, _ in p.log])
        r = float(np.median(uvr[:, 2]))
        if np.ptp(uvr[:, :2], axis=0).max() < self.travel * r:
            return None
        times = np.array([t for t, _, _ in p.log])
        steps = np.linalg.norm(np.diff(uvr[:, :2], axis=0), axis=1) / np.diff(times) / 30 / r
        if np.median(steps) < self.moves or np.mean(steps < 0.4) > 0.25:
            return None
        if np.mean([b.score <= self.dim for _, _, b in p.log]) > 0.6:
            return None  # a shadow, and followed as one elsewhere
        shadows = self._shadows_of(p.log)
        # Four sightings can be four blinking lights. A ball has a shadow, or it is
        # known by its looks, or it was followed for long.
        known = np.mean([b.score > 0.31 for _, _, b in p.log])
        if len(shadows) < 2 and not (known >= 0.5 and len(p.log) >= 5) and len(p.log) < 7:
            return None
        if self.network and known < 0.2 and not shadows:
            return None  # only something in the game that moved
        at = self.landings.find(times, uvr, shadows)
        flew = len(p.log) >= 7 and p.score > 0.5 * len(p.log) - 0.5
        if at is None or at.misfit > (self.max_misfit_long if flew else self.max_misfit) or not self.slowest <= at.speed <= self.fastest:
            return None
        before, p.guess = p.guess, (at.time, at.x, at.y)
        if gone == 0 and at.after < self.enough:
            # It may still be on its way, or this path took a wrong turn just now.
            agrees = before is not None and abs(before[0] - at.time) < self.agree[0] and np.hypot(before[1] - at.x, before[2] - at.y) < self.agree[1]
            seen = at.before >= 2 and at.after >= self.wait and at.sure >= self.sure
            # The shadow shows how the ball comes nearer, so the landing is known when it happens.
            told = len(shadows) >= self.pairs and at.before >= self.pairs and at.misfit < self.clean and at.time < now + self.ahead
            if not (seen and agrees or told and (agrees or at.misfit < self.very_clean)):
                return None
        colour = tuple(np.sum([b.colour for _, _, b in p.log], axis=0).tolist())
        return at.misfit - 0.05 * len(p.log), Hit(p.id, at.time, at.x, at.y, at.speed, float(p.log[0][0]), at.start, colour)

    def _falling(self, hit: Hit) -> bool:
        """Is this the same ball again, on its way down from its last hit?"""
        for h in self.recent:
            dt = hit.release_time - h.time
            if 0 <= dt < self.falls and abs(hit.release_point[0] - h.x) < 0.25 + 2.0 * dt and hit.release_point[1] < h.y + 0.25:
                return True
        return False
