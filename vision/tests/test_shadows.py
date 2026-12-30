"""Balls and their shadows in front of a projected picture, with known answers."""

import cv2
import numpy as np
import pytest
from test_flight import make_camera, throw

from wallvision.flight import BallSeen, FlightConfig
from wallvision.landing import LandingTracker
from wallvision.movers import Mover, MoverFinder
from wallvision.shadows import Fusion, ProjectorFinder

BALL = 0.08
PROJECTOR = np.array([1.2, 2.3, 3.4])
WIDTH = 3.0


def camera():
    """Like the real one: near the wall and to one side, so shadows stand apart from their balls."""
    return make_camera(x=2.2, y=0.8, z=3.0, look=(1.5, 0.85, 0.0), f=1500)


def shadow_of(ball):
    """Where the projector throws a ball's shadow on the wall."""
    return PROJECTOR + (ball - PROJECTOR) * PROJECTOR[2] / (PROJECTOR[2] - ball[2])


def scene(cam, target, seed=0, start=None, after=0.4):
    """Pictures of one throw: (time, ball, shadow), each (u, v, radius)."""
    rng = np.random.default_rng(seed)
    out = []
    for t, seen in throw(cam, target, start or (rng.uniform(0.5, 2.5), 1.3, 2.4), seed=seed, noise=0.0, after=after):
        b = seen[0]
        place = cam.ball_position((b.u, b.v), b.radius_px, BALL)
        s = shadow_of(place)
        us, vs = cam.project(s)[0]
        jitter = rng.normal(0, 1.5, 4)
        ball = (b.u + jitter[0], b.v + jitter[1], b.radius_px * rng.uniform(0.85, 1.15))
        shade = (us + jitter[2], vs + jitter[3], cam.ball_radius_px(s, BALL) * rng.uniform(0.95, 1.1))
        out.append((t, ball, shade))
    return out


def movers(ball, shade, ball_looks=0.6):
    """What the mover finder says: one thing instead of two where they overlap."""
    if np.hypot(ball[0] - shade[0], ball[1] - shade[1]) < 1.2 * ball[2]:
        return [Mover((ball[0] + shade[0]) / 2, (ball[1] + shade[1]) / 2, ball[2], 1.0, 0.2, 1.4)]
    return [Mover(*ball, 1.0, ball_looks, 1.0), Mover(*shade, 1.0, 0.03, 1.0)]


def play(cam, pictures, projector=PROJECTOR, network=True, clutter=lambda i: []):
    fusion, hits = Fusion(cam, FlightConfig(ball_radius=BALL, floor=-0.5), WIDTH, projector), []
    for i, (t, ball, shade) in enumerate(pictures):
        balls = [BallSeen(*ball, 0.8, (0.8, 0.0))] if network and i % 2 else []
        hits += fusion.update(t, balls, movers(ball, shade) + clutter(i))
    end = pictures[-1][0]
    for k in range(1, 5):
        hits += fusion.update(end + k / 30, [], clutter(len(pictures) + k))
    return hits


TARGETS = [(x, y) for x in (0.6, 1.5, 2.3) for y in (0.6, 1.1)]


@pytest.mark.parametrize("target", TARGETS)
@pytest.mark.parametrize("seed", range(4))
def test_one_hit_at_the_right_place(target, seed):
    hits = play(camera(), scene(camera(), target, seed))
    assert len(hits) == 1
    assert np.hypot(hits[0].x - target[0], hits[0].y - target[1]) < 0.20
    assert abs(hits[0].time - 0.45) < 0.05


def test_most_balls_count_even_when_the_network_sees_none():
    cam = camera()
    good = 0
    for seed in range(20):
        target = TARGETS[seed % len(TARGETS)]
        hits = play(cam, scene(cam, target, 50 + seed), network=False)
        good += len(hits) == 1 and np.hypot(hits[0].x - target[0], hits[0].y - target[1]) < 0.25
    assert good >= 17


def test_blinking_eyes_are_no_balls():
    cam = camera()
    eyes = [cam.project([(x, 1.0, 0)])[0] for x in (0.8, 1.05, 2.0, 2.25)]

    def blink(i):
        return [Mover(u, v, 40.0, 1.0, 0.5, 1.1) for u, v in eyes if i % 5 < 3]

    fusion = Fusion(cam, FlightConfig(ball_radius=BALL), WIDTH, PROJECTOR)
    assert [h for i in range(300) for h in fusion.update(i / 30, [], blink(i))] == []


def test_a_ball_that_flies_past_blinking_eyes_counts_once():
    cam = camera()
    eyes = [cam.project([(x, 1.0, 0)])[0] for x in (1.2, 1.7)]
    hits = play(cam, scene(cam, (1.5, 0.9), 3), clutter=lambda i: [Mover(u, v, 40.0, 1.0, 0.5, 1.1) for u, v in eyes if i % 4 < 2])
    assert len(hits) == 1


def test_a_ball_without_a_known_projector_counts():
    hits = play(camera(), scene(camera(), (1.5, 1.0), 1), projector=None)
    assert len(hits) == 1


def test_two_throws_after_each_other_are_two_hits():
    cam = camera()
    first = scene(cam, (0.7, 1.0), 1)
    second = [(t + first[-1][0] + 0.2, b, s) for t, b, s in scene(cam, (2.2, 1.0), 2)]
    assert len(play(cam, first + second)) == 2


def test_the_projector_is_found_from_shadows():
    cam = camera()
    finder = ProjectorFinder(cam, BALL, WIDTH)
    rng = np.random.default_rng(5)
    for seed in range(8):
        for _, ball, shade in scene(cam, TARGETS[seed % len(TARGETS)], seed):
            one, two = (*ball, 0.5), (*shade, 0.05)
            finder.add(*((one, two) if rng.uniform() < 0.5 else (two, one)))
            if rng.uniform() < 0.3:  # something in the picture that only looks like a pair
                u, v = rng.uniform((300, 300), (1600, 800))
                finder.add((u, v, 40, 0.5), (u + rng.uniform(-200, 200), v + rng.uniform(-200, 200), 40, 0.1))
    place = finder.solve()
    assert place is not None
    way, true = place - cam.centre, PROJECTOR - cam.centre
    angle = np.degrees(np.arccos(way @ true / np.linalg.norm(way) / np.linalg.norm(true)))
    assert angle < 3.0


def test_a_landing_is_not_told_twice_while_the_ball_falls():
    cam = camera()
    pictures = scene(cam, (1.5, 1.2), 7, after=0.6)
    gone = [p for p in pictures if not 0.55 < p[0] < 0.70]  # out of sight, then seen again lower down
    assert len(play(cam, gone)) == 1


def test_landing_tracker_works_from_the_network_alone():
    cam = make_camera()
    tracker = LandingTracker(cam, FlightConfig(ball_radius=BALL))
    frames = throw(cam, (1.5, 1.3), (1.5, 1.2, 3.0), seed=4)
    hits = [h for t, seen in [*frames, *((frames[-1][0] + k / 30, []) for k in range(1, 5))] for h in tracker.update(t, seen)]
    assert len(hits) == 1
    assert np.hypot(hits[0].x - 1.5, hits[0].y - 1.3) < 0.25


def paint(cam, ball=None, shade=None):
    """A camera picture of a colourful wall, with a ball and a shadow drawn into it."""
    picture = np.full((1080, 1920, 3), 12, np.uint8)
    corners = cam.project([(0, 0, 0), (WIDTH, 0, 0), (WIDTH, 1.6875, 0), (0, 1.6875, 0)]).astype(np.int32)
    cv2.fillConvexPoly(picture, corners, (60, 170, 80))
    if shade is not None:
        cv2.circle(picture, (int(shade[0]), int(shade[1])), int(shade[2]), (14, 22, 15), -1)
    if ball is not None:
        cv2.circle(picture, (int(ball[0]), int(ball[1])), int(ball[2]), (190, 40, 40), -1)
    return picture


def test_ball_and_shadow_are_found_and_told_apart():
    cam = camera()
    finder = MoverFinder(cam, WIDTH, BALL, (1080, 1920))
    for _ in range(6):
        assert finder.find(paint(cam)) == []
    ball, shade = (900, 500, 42), (1080, 540, 42)
    found = sorted(finder.find(paint(cam, ball, shade)), key=lambda m: m.u)
    assert len(found) == 2
    assert abs(found[0].u - 900) < 8 and abs(found[1].u - 1080) < 8
    assert found[1].shadow < 0.12 < found[0].shadow
