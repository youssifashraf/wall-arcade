"""The marker picture must give back the camera's true place in any room light."""

import cv2
import numpy as np
import pytest

from wallvision.calibrate import CalibrationError, locate, picture
from wallvision.synth import BOTTOM, LIGHTS, PICTURE, SIZE, Stage, random_room


@pytest.mark.parametrize("light", list(LIGHTS))
def test_camera_is_found_in_every_light(light):
    rng = np.random.default_rng(4)
    for _ in range(4):
        room = random_room(rng, light)
        page = cv2.cvtColor(picture(), cv2.COLOR_GRAY2RGB)
        frame, _ = Stage(room, page, rng).render()
        cam, err = locate(frame, PICTURE[0], room.camera.K[0, 0] / SIZE[0])
        truth = room.camera.centre - [0, BOTTOM, 0]
        assert err < 2.0
        assert np.linalg.norm(cam.centre - truth) < 0.08


def test_wrong_focal_length_keeps_the_wall_right():
    """We only guess the phone's lens, so wall positions must not depend on it."""
    rng = np.random.default_rng(5)
    room = random_room(rng, "normal")
    page = cv2.cvtColor(picture(), cv2.COLOR_GRAY2RGB)
    frame, _ = Stage(room, page, rng).render()
    cam, _ = locate(frame, PICTURE[0], 0.85 * room.camera.K[0, 0] / SIZE[0])
    for x, y in [(0.4, 0.3), (1.6, 0.9), (2.9, 1.5)]:
        px = room.camera.project([(x, y + BOTTOM, 0)])[0]
        assert np.linalg.norm(cam.on_plane(px)[:2] - (x, y)) < 0.05


def test_a_wall_without_markers_is_reported():
    with pytest.raises(CalibrationError):
        locate(np.full((1080, 1920, 3), 90, np.uint8), 3.0)


def test_zoomed_phone_still_places_the_wall():
    """The lens is unknown and may be zoomed; wall positions must stay right."""
    rng = np.random.default_rng(8)
    page = cv2.cvtColor(picture(), cv2.COLOR_GRAY2RGB)
    for light in list(LIGHTS) * 2:
        room = random_room(rng, light, fill=rng.uniform(0.75, 0.95))
        frame, _ = Stage(room, page, rng).render()
        cam, err = locate(frame, PICTURE[0])
        assert err < 1.5
        for x, y in [(0.3, 0.2), (1.6, 0.9), (2.9, 1.6)]:
            px = room.camera.project([(x, y + BOTTOM, 0)])[0]
            assert np.linalg.norm(cam.on_plane(px)[:2] - (x, y)) < 0.02
