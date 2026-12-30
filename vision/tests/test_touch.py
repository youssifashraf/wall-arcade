import numpy as np

from wallvision.flight import BallSeen
from wallvision.synth import look_at
from wallvision.touch import TouchFinder

CAMERA = look_at((1.5, 0.9, 2.0), (1.5, 0.85, 0), 1100)
R = 0.0425


def seen(x, y, z=R, score=0.8):
    u, v = CAMERA.project([(x, y, z)])[0]
    return [BallSeen(float(u), float(v), CAMERA.ball_radius_px(np.array([x, y, z]), R), score)]


def play(path, seconds=2.0):
    finder, out = TouchFinder(CAMERA, R), []
    for k in range(int(seconds * 30)):
        out += [(k / 30, t) for t in finder.update(k / 30, path(k / 30))]
    return out


def test_held_ball_counts_once():
    def path(t):  # carried in, then held; sometimes hidden
        return seen(0.8 - 1.5 * max(0.3 - t, 0) + 0.004 * np.sin(20 * t), 1.0) if int(t * 30) % 4 else []

    got = play(path)
    assert len(got) == 1 and got[0][0] < 0.7
    assert abs(got[0][1].x - 0.8) < 0.01 and abs(got[0][1].y - 1.0) < 0.01


def test_second_touch_after_moving_away():
    def path(t):
        away = 0.5 * np.clip(min((t - 0.6) / 0.3, (1.5 - t) / 0.3), 0, 1)
        return seen(0.8 + away, 1.0)

    assert len(play(path, 2.2)) in (2, 3)  # there, perhaps while it rests outside, and back


def test_moving_or_far_ball_does_not_count():
    assert play(lambda t: seen(0.3 + 1.0 * t, 1.0)) == []
    assert play(lambda t: seen(1.0, 1.0, z=0.9)) == []


def test_after_a_throw():
    finder = TouchFinder(CAMERA, R)
    finder.update(0.0, seen(1.0, 1.0))
    finder.landed(0.0, 1.0, 1.0)
    assert not any(finder.update(k / 30, seen(1.0, 1.0)) for k in range(1, 30))


def test_eyes_in_the_picture_do_not_count():
    assert play(lambda t: seen(0.8, 1.0) + seen(0.95, 1.0) if t % 1.0 < 0.4 else []) == []
