"""Who is who: children, their teams, and who made each throw.

The children are registered once, before the match, with each team standing in
its own zone. After that the set is closed: a detection is one of the known
children or it is ignored (a parent walking past). Nobody is ever "new", so a
child who disappears behind a friend comes back as the same child.
"""

from __future__ import annotations

from collections import deque
from dataclasses import dataclass, field

import numpy as np
from scipy.optimize import linear_sum_assignment


@dataclass(frozen=True)
class PersonSeen:
    x: float  # floor position, metres
    z: float
    hands: tuple  # visible wrists, as (u, v) pixels
    look: np.ndarray  # unit appearance vector
    visible: float = 1.0  # share of the body not hidden by someone else


@dataclass(frozen=True)
class RosterConfig:
    accel: float = 6.0  # m/s^2, how sharply children change direction
    position_sigma: float = 0.12
    max_speed: float = 5.0
    look_weight: float = 30.0
    look_slack: float = 0.3  # how far below their registered likeness a child may drop
    clean: float = 0.8  # visibility needed to trust appearance fully
    gate: float = 26.0
    memory: int = 5  # looks kept for each child
    swap_frames: int = 6
    swap_margin: float = 0.12
    doubt_range: float = 0.6  # metres to a rival within which a half-hidden child is unsure
    px_per_metre: float = 560.0  # image scale where the children stand, from calibration
    hand_sigma: float = 0.10  # metres between a tracked wrist and the ball it lets go
    side_weight: float = 0.65  # trust in "teams throw at their own half"
    sure: float = 0.8


@dataclass
class Child:
    id: int
    team: int
    looks: deque
    look_floor: float = -1.0  # a clear view less alike than this is someone else
    x: float = 0.0
    z: float = 0.0
    vx: float = 0.0
    vz: float = 0.0
    seen_at: float = 0.0
    clean_frames: int = 0
    evidence: np.ndarray | None = None
    in_doubt: bool = False  # half hidden beside another team since the last clear view
    past: deque = field(default_factory=lambda: deque(maxlen=90))  # (time, hands, in_doubt)

    def likeness(self, look) -> float:
        return max(float(np.dot(look, g)) for g in self.looks)


@dataclass(frozen=True)
class Throw:
    team: int | None  # None when nobody can be named with confidence
    child: int | None
    confidence: float


class Roster:
    def __init__(self, config: RosterConfig = RosterConfig()):
        self.cfg = config
        self.children: list[Child] = []

    def register(self, team: int, time: float, samples: list[PersonSeen]) -> int:
        """Add a child from a few clear views taken while standing in the zone."""
        if not samples:
            raise ValueError("a child needs at least one clear view")
        cfg = self.cfg
        picks = np.linspace(0, len(samples) - 1, min(cfg.memory, len(samples))).astype(int)
        child = Child(
            id=len(self.children),
            team=team,
            looks=deque((samples[i].look for i in picks), maxlen=cfg.memory),
            look_floor=self._self_likeness(samples) - cfg.look_slack,
            x=samples[-1].x,
            z=samples[-1].z,
            seen_at=time,
        )
        self.children.append(child)
        for c in self.children:
            c.evidence, c.clean_frames = None, 0
        return child.id

    @staticmethod
    def _self_likeness(samples: list[PersonSeen]) -> float:
        if len(samples) < 2:
            return 1.0
        L = np.stack([s.look for s in samples])
        n = len(L)
        return float(((L @ L.T).sum() - n) / (n * (n - 1)))

    # -- tracking ---------------------------------------------------------

    def update(self, time: float, people: list[PersonSeen]) -> dict[int, int]:
        """Match one frame. Returns {child id: index in people}."""
        if not self.children or not people:
            return {}
        cfg = self.cfg
        cost = np.empty((len(self.children), len(people)))
        for i, c in enumerate(self.children):
            dt = max(time - c.seen_at, 1e-3)
            # Momentum fades: a hidden child may well have stopped.
            s = min(dt, 0.35)
            px, pz = c.x + c.vx * s, c.z + c.vz * s
            spread = cfg.position_sigma + min(0.5 * cfg.accel * dt * dt, 0.6 * cfg.max_speed * dt)
            for j, p in enumerate(people):
                d = np.hypot(p.x - px, p.z - pz)
                trust = float(np.clip(p.visible / cfg.clean, 0, 1)) ** 2
                like = c.likeness(p.look)
                if p.visible >= cfg.clean and like < c.look_floor:
                    cost[i, j] = 1e3
                    continue
                cost[i, j] = min((d / spread) ** 2, 18.0) + 2 * np.log(spread) + (
                    cfg.look_weight * trust * (1 - like)
                )
        matched = {}
        for i, j in zip(*linear_sum_assignment(cost)):
            if cost[i, j] <= cfg.gate:
                self._accept(self.children[i], people[j], time)
                matched[i] = int(j)
        return self._repair_swaps(matched)

    def _accept(self, c: Child, p: PersonSeen, time: float) -> None:
        dt = max(time - c.seen_at, 1e-3)
        if dt < 0.3:
            k = min(1.0, 8 * dt)
            c.vx += k * ((p.x - c.x) / dt - c.vx)
            c.vz += k * ((p.z - c.z) / dt - c.vz)
            speed = np.hypot(c.vx, c.vz)
            if speed > self.cfg.max_speed:
                c.vx, c.vz = (v * self.cfg.max_speed / speed for v in (c.vx, c.vz))
        else:
            c.vx = c.vz = 0.0
        c.x, c.z, c.seen_at = p.x, p.z, time
        if p.visible >= self.cfg.clean:
            c.in_doubt = False
        elif any(
            o.team != c.team and np.hypot(o.x - c.x, o.z - c.z) < self.cfg.doubt_range
            for o in self.children
        ):
            c.in_doubt = True
        c.past.append((time, tuple(p.hands), c.in_doubt))
        if p.visible >= self.cfg.clean:
            now = np.array([o.likeness(p.look) for o in self.children])
            c.evidence = now if c.evidence is None else 0.75 * c.evidence + 0.25 * now
            c.clean_frames += 1

    def _repair_swaps(self, matched: dict[int, int]) -> dict[int, int]:
        """Undo a mix-up once clear views show two children traded names."""
        cfg = self.cfg
        for a in self.children:
            for b in self.children[a.id + 1 :]:
                if min(a.clean_frames, b.clean_frames) < cfg.swap_frames:
                    continue
                gain = a.evidence[b.id] + b.evidence[a.id] - a.evidence[a.id] - b.evidence[b.id]
                if gain < cfg.swap_margin:
                    continue
                for name in ("x", "z", "vx", "vz", "seen_at", "past", "in_doubt"):
                    va, vb = getattr(a, name), getattr(b, name)
                    setattr(a, name, vb)
                    setattr(b, name, va)
                for c in (a, b):
                    c.evidence, c.clean_frames = None, 0
                ja, jb = matched.pop(a.id, None), matched.pop(b.id, None)
                if jb is not None:
                    matched[a.id] = jb
                if ja is not None:
                    matched[b.id] = ja
        return matched

    # -- throws -----------------------------------------------------------

    def who_threw(self, time: float, uv, side_team: int | None = None) -> Throw:
        """Name the thrower from the hands nearest to the release point.

        side_team is the team that owns the part of the wall that was hit. It
        only tips the balance when the hands leave doubt.
        """
        cfg, uv = self.cfg, np.asarray(uv, float)
        weight = np.zeros(len(self.children))
        doubtful = 0.0  # weight that could belong to either team
        for c in self.children:
            near = [(abs(t - time), hands, q) for t, hands, q in c.past if abs(t - time) < 0.25 and hands]
            if not near:
                continue
            closest, _, in_doubt = min(near, key=lambda n: n[0])
            d = min(
                np.linalg.norm(np.asarray(h, float) - uv)
                for gap, hands, _ in near
                if gap <= closest + 0.07
                for h in hands
            )
            weight[c.id] = np.exp(-0.5 * (d / (cfg.hand_sigma * cfg.px_per_metre)) ** 2)
            if side_team is not None:
                weight[c.id] *= cfg.side_weight if c.team == side_team else 1 - cfg.side_weight
            if in_doubt:
                doubtful += 0.5 * weight[c.id]
                weight[c.id] *= 0.5
        # Room for "someone we could not see", so weak evidence stays unsure.
        total = weight.sum() + doubtful + 0.02
        teams = {c.team for c in self.children}
        share = {t: sum(weight[c.id] for c in self.children if c.team == t) / total for t in teams}
        if not share:
            return Throw(None, None, 0.0)
        team = max(share, key=share.get)
        if share[team] < cfg.sure:
            return Throw(None, None, float(share[team]))
        members = [c.id for c in self.children if c.team == team]
        child = max(members, key=lambda i: weight[i])
        named = child if weight[child] / total >= cfg.sure else None
        return Throw(team, named, float(share[team]))
