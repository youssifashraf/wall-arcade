import cv2
import numpy as np
import pytest

from wallvision.colourful import ColourfulBalls, merge
from wallvision.flight import BallSeen
from wallvision.synth import look_at

CAMERA = look_at((1.5, 0.9, 1.9), (1.5, 0.85, 0), 1050)


def scene(paint=None, at=(900, 500), r=33):
    rng = np.random.default_rng(0)
    grey = cv2.resize(rng.uniform(0.05, 0.95, (20, 34)).astype(np.float32), (1920, 1080), interpolation=cv2.INTER_CUBIC).clip(0, 1)
    img = grey[..., None] * np.array([235, 230, 205]) + np.array([14, 11, 4])  # warm room light
    if paint is not None:
        yy, xx = np.mgrid[:1080, :1920]
        ball = np.hypot((xx - at[0]) / 1.4, yy - at[1]) < r  # a little blurred along its path
        img[ball] = np.array(paint) * (0.45 + 0.55 * grey[ball])[:, None]
    return (img + rng.normal(0, 4, img.shape)).clip(0, 255).astype(np.uint8)


FINDER = ColourfulBalls(CAMERA, 3.0, 0.05, (1080, 1920))


@pytest.mark.parametrize("paint", [(220, 30, 30), (30, 170, 60), (30, 70, 210), (240, 200, 30), (240, 110, 20), (230, 60, 150), (120, 50, 170)])
def test_any_colour(paint):
    got = FINDER.find(scene(paint))
    assert len(got) == 1
    assert abs(got[0].u - 900) < 6 and abs(got[0].v - 500) < 6 and 24 < got[0].radius_px < 42


def test_grey_picture_has_no_balls():
    assert FINDER.find(scene()) == []


def test_merge_keeps_one_of_each():
    a, b = BallSeen(100, 100, 30, 0.9), BallSeen(110, 100, 34, 0.8)
    assert merge([a], [b]) == [a] and merge([], [b]) == [b]
