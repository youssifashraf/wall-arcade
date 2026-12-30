"""Simulated throws with known answers, seen by a noisy camera behind the children."""

import cv2
import numpy as np
import pytest

from wallvision.camera import WallCamera
from wallvision.flight import GRAVITY, BallSeen, FlightConfig, FlightTracker

BALL = 0.08


def make_camera(x=1.5, y=1.7, z=5.0, look=(1.5, 1.2, 0.0), f=1400):
    centre = np.array([x, y, z], float)
    forward = np.array(look, float) - centre
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, [0, 1, 0])
    right /= np.linalg.norm(right)
    R = np.stack([right, np.cross(forward, right), forward])
    K = np.array([[f, 0, 960], [0, f, 540], [0, 0, 1]], float)
    return WallCamera(K, np.zeros(5), R, -R @ centre)


def throw(cam, target, start, flight=0.45, fps=30, noise=1.0, drop=0.0, seed=0, after=0.4):
    """Frames of a throw that lands on target, then bounces off the wall."""
    rng = np.random.default_rng(seed)
    start = np.array(start, float)
    end = np.array([target[0], target[1], BALL])
    v = (end - start - 0.5 * GRAVITY * flight**2) / flight
    phase = rng.uniform(0, 1 / fps)
    frames = []
    for t in np.arange(phase, flight + after, 1 / fps):
        if t <= flight:
            p = start + v * t + 0.5 * GRAVITY * t * t
        else:
            s, w = t - flight, v + GRAVITY * flight
            p = end + np.array([0.6 * w[0], 0.4 * w[1], -0.45 * w[2]]) * s + 0.5 * GRAVITY * s * s
        seen = []
        if rng.uniform() >= drop:
            u, vv = cam.project(p)[0] + rng.normal(0, noise, 2)
            r = cam.ball_radius_px(p, BALL) * (1 + rng.normal(0, 0.05 * noise))
            seen = [BallSeen(u, vv, r)]
        frames.append((float(t), seen))
    return frames


def run(cam, frames):
    tracker = FlightTracker(cam, FlightConfig(ball_radius=BALL))
    return [h for t, seen in frames for h in tracker.update(t, seen)]


def test_pose_is_recovered_from_wall_markers():
    cam = make_camera(x=0.6, y=2.1, z=4.4)
    wall = [(0, 0.4), (3, 0.4), (3, 2.2), (0, 2.2), (1.5, 1.3)]
    px = cam.project([(x, y, 0) for x, y in wall])
    got = WallCamera.from_wall_points(wall, px, cam.K)
    assert np.allclose(got.centre, cam.centre, atol=0.01)


def test_ball_position_round_trip():
    cam = make_camera()
    for p in [(1.5, 1.2, 2.0), (0.2, 0.6, 0.5), (2.8, 2.0, 1.0)]:
        got = cam.ball_position(cam.project(p)[0], cam.ball_radius_px(p, BALL), BALL)
        assert np.linalg.norm(got - p) < 0.05


@pytest.mark.parametrize("seed", range(40))
def test_noisy_throw_gives_one_accurate_hit(seed):
    rng = np.random.default_rng(1000 + seed)
    cam = make_camera()
    target = (rng.uniform(0.2, 2.8), rng.uniform(0.5, 2.1))
    start = (target[0] + rng.uniform(-0.6, 0.6), rng.uniform(0.9, 1.5), 2.5)
    hits = run(cam, throw(cam, target, start, rng.uniform(0.3, 0.6), seed=seed, drop=0.1))
    assert len(hits) == 1
    assert np.hypot(hits[0].x - target[0], hits[0].y - target[1]) < 0.15


def test_projected_ball_graphics_are_ignored():
    """A picture of a ball flying across the wall must not score."""
    cam = make_camera()
    frames = []
    for i in range(40):
        p = (0.3 + 0.06 * i, 0.8 + 0.9 * np.sin(i / 12), 0.0)
        frames.append((i / 30, [BallSeen(*cam.project(p)[0], cam.ball_radius_px(p, BALL))]))
    assert run(cam, frames) == []


def test_growing_or_shrinking_graphics_are_ignored():
    cam = make_camera()
    for grow in (0.985, 1.02):
        r0 = cam.ball_radius_px((1.5, 1.2, 0), BALL)
        frames = [(i / 30, [BallSeen(960, 540 + 2 * i, r0 * grow**i)]) for i in range(30)]
        assert run(cam, frames) == []


def test_ball_carried_by_a_walking_child_is_ignored():
    cam = make_camera()
    frames = []
    for i in range(60):
        p = (1.0 + 0.01 * i, 1.0 + 0.05 * np.sin(i / 3), 3.0 - 0.03 * i)
        frames.append((i / 30, [BallSeen(*cam.project(p)[0], cam.ball_radius_px(p, BALL))]))
    assert run(cam, frames) == []


def test_two_teams_throw_at_the_same_moment():
    cam = make_camera()
    a = throw(cam, (0.7, 1.4), (0.8, 1.2, 2.5), seed=1)
    b = throw(cam, (2.3, 1.1), (2.2, 1.2, 2.5), seed=2)
    frames = [(ta, sa + sb) for (ta, sa), (_, sb) in zip(a, b)]
    hits = sorted(run(cam, frames), key=lambda h: h.x)
    assert len(hits) == 2
    assert abs(hits[0].x - 0.7) < 0.15 and abs(hits[1].x - 2.3) < 0.15


def test_opencv_has_aruco():
    assert hasattr(cv2, "aruco")
