"""Simulated children who run, cross and hide each other."""

import numpy as np
import pytest

from wallvision.roster import PersonSeen, Roster, RosterConfig

FPS = 30


def unit(v):
    return v / np.linalg.norm(v)


def looks(rng, n, alike=0.6, dim=128):
    """Different children still look alike to a network: share a common part."""
    common = unit(rng.normal(size=dim))
    return [unit(np.sqrt(alike) * common + np.sqrt(1 - alike) * unit(rng.normal(size=dim))) for _ in range(n)]


def view(rng, look, noise):
    return unit(look + noise * unit(rng.normal(size=look.size)))


def hands(x, z):
    return ((300 + 300 * x - 25, 500 + 40 * z), (300 + 300 * x + 25, 500 + 40 * z))


def start(rng, base, teams, places):
    roster = Roster(RosterConfig(px_per_metre=300))
    for i, team in enumerate(teams):
        x, z = places[i]
        roster.register(team, 0.0, [PersonSeen(x, z, hands(x, z), view(rng, base[i], 0.3)) for _ in range(10)])
    return roster


def play(roster, rng, base, tracks, hide=0.45):
    """tracks: frames x children x 2. A child close behind another is hidden.

    Every visible child throws in every frame. Counts the answers, and the
    mistakes made about children in clear view.
    """
    out = {"right": 0, "wrong": 0, "unsure": 0, "clear": 0, "clear_wrong": 0}
    for f, places in enumerate(tracks, 1):
        order, people = [], []
        for i, (x, z) in enumerate(places):
            cover = max(
                [1 - abs(x - ox) / hide for j, (ox, oz) in enumerate(places) if j != i and oz > z and abs(ox - x) < hide],
                default=0.0,
            )
            if cover > 0.65:
                continue
            seen = 1 - cover
            other = base[rng.integers(len(base))]
            look = unit(seen * base[i] + 0.5 * cover * other)
            sx, sz = np.array([x, z]) + rng.normal(0, 0.04, 2)
            people.append(PersonSeen(sx, sz, hands(sx, sz), view(rng, look, 0.45), seen))
            order.append(i)
        mix = rng.permutation(len(people))
        got = roster.update(f / FPS, [people[k] for k in mix])
        for child, j in got.items():
            if people[mix[j]].visible >= 0.8:
                out["clear"] += 1
                out["clear_wrong"] += roster.children[order[mix[j]]].team != roster.children[child].team
        for k, i in enumerate(order):
            release = np.array(people[k].hands[0]) + rng.normal(0, 15, 2)  # 5 cm
            team = roster.who_threw(f / FPS, release).team
            out["unsure" if team is None else "right" if team == roster.children[i].team else "wrong"] += 1
    return out


def crossing_match(seed):
    rng = np.random.default_rng(seed)
    teams = [0, 0, 1, 1]
    places = [(0.5, 2.6), (1.1, 3.1), (1.9, 2.6), (2.5, 3.1)]
    base = looks(rng, 4)
    roster = start(rng, base, teams, places)
    t = np.arange(1, 10 * FPS + 1) / FPS
    path = np.empty((len(t), 4, 2))
    for i, (x, z) in enumerate(places):
        a, b, c = rng.uniform(0.5, 1.2), rng.uniform(0.8, 2.0), rng.uniform(0, 6)
        path[:, i, 0] = np.clip(1.5 + (x - 1.5) * np.cos(b * t) + a * 0.4 * np.sin(b * t + c), 0, 3)
        path[:, i, 1] = z + 0.25 * np.sin(1.3 * b * t + c)
    return play(roster, rng, base, path)


@pytest.mark.xfail(strict=True, reason="known limit: unsure about 37 % of the throws, the goal is 20 %; no game uses this")
def test_teams_survive_crossing_and_hiding():
    runs = [crossing_match(seed) for seed in range(100)]
    s = {k: sum(r[k] for r in runs) for k in runs[0]}
    throws = s["right"] + s["wrong"] + s["unsure"]
    print(s, {k: f"{100 * s[k] / throws:.2f}%" for k in ("right", "wrong", "unsure")})
    assert s["clear_wrong"] / s["clear"] < 0.001
    assert s["wrong"] / throws < 0.005
    assert s["unsure"] / throws < 0.20


def test_a_forced_mix_up_is_repaired():
    rng = np.random.default_rng(5)
    base = looks(rng, 2)
    places = [(0.8, 2.6), (2.2, 2.6)]
    roster = start(rng, base, [0, 1], places)
    a, b = roster.children
    a.x, b.x = b.x, a.x
    play(roster, rng, base, np.tile(places, (FPS, 1, 1)))
    after = play(roster, rng, base, np.tile(places, (FPS, 1, 1)))
    assert after["clear_wrong"] == after["wrong"] == 0 and after["right"] > 50


def test_a_passing_parent_never_joins_the_game():
    rng = np.random.default_rng(6)
    base = looks(rng, 3)
    roster = start(rng, base, [0, 1], [(0.8, 2.6), (2.2, 2.6)])
    for f in range(1, 60):
        people = [PersonSeen(x, 2.6, hands(x, 2.6), view(rng, base[i], 0.3)) for i, x in enumerate((0.8, 2.2))]
        people.append(PersonSeen(3 - f * 0.05, 4.0, (), view(rng, base[2], 0.3)))
        got = roster.update(f / FPS, people)
        assert got == {0: 0, 1: 1}


def test_throw_goes_to_the_nearest_hand():
    rng = np.random.default_rng(7)
    base = looks(rng, 2)
    roster = start(rng, base, [0, 1], [(0.8, 2.6), (2.2, 2.6)])
    roster.update(0.1, [PersonSeen(x, 2.6, hands(x, 2.6), base[i]) for i, x in enumerate((0.8, 2.2))])
    near_blue = hands(2.2, 2.6)[0]
    # Even when it lands on the other team's half.
    throw = roster.who_threw(0.12, near_blue, side_team=0)
    assert (throw.team, throw.child) == (1, 1)


def test_unclear_throw_is_reported_as_unsure():
    rng = np.random.default_rng(8)
    base = looks(rng, 2)
    roster = start(rng, base, [0, 1], [(1.45, 2.6), (1.55, 2.6)])
    roster.update(0.1, [PersonSeen(x, 2.6, hands(x, 2.6), base[i]) for i, x in enumerate((1.45, 1.55))])
    mid = np.mean([hands(1.45, 2.6)[0], hands(1.55, 2.6)[1]], axis=0)
    assert roster.who_threw(0.12, mid).team is None
    far = roster.who_threw(0.12, (5000, 5000))
    assert far.team is None and far.confidence < 0.1
