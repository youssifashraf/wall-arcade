"""A simulated phone recording of children using the whole program.

It shows the markers, then painted balls that choose XO Race, choose the easy
level, make both teams ready and play two rounds. game/tests/camera_check.tscn
plays it through the real camera program into the real game. With --setup it
shows balls held on the setup's five targets and a few throws instead.

python -E tools/make_phone_video.py PICTURE.png OUT.mp4 --light dim
"""

import argparse
import multiprocessing as mp
import pathlib
import sys

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from bench_throws import RADIUS, G  # noqa: E402
from wallvision.calibrate import picture  # noqa: E402
from wallvision.synth import BOTTOM, GLOWS, PICTURE, Ball, Stage, random_room, with_uv_lamp  # noqa: E402

FPS = 30
MARKERS = 7.0  # seconds
RED, BLUE = "orange", "green"


def tile(i):
    return (960 + (i % 3 - 1) * 273.8) / 1920, (540 + 78.8 + (i // 3 - 1) * 273.8) / 1080


# When each ball meets the wall, its paint, and where in the picture.
THROWS = [
    (8.0, RED, (0.19, 0.74)),  # the XO Race card
    (10.0, BLUE, (0.20, 0.57)),  # easy
    (13.0, RED, (0.15, 0.55)),
    (13.7, BLUE, (0.85, 0.55)),
    (20.0, RED, tile(0)),
    (20.8, BLUE, tile(1)),
    (21.6, RED, tile(4)),
    (22.2, BLUE, tile(8)),
    (23.2, RED, tile(8)),  # stolen, and three in a row
    (28.5, BLUE, tile(3)),
    (29.1, RED, tile(0)),
    (29.8, BLUE, tile(4)),
    (30.8, BLUE, tile(5)),  # three in a row
]
END = 35.0
SETUP_THROWS = [(20.0, RED, (0.30, 0.45)), (21.0, BLUE, (0.70, 0.60)), (22.0, RED, (0.55, 0.75)), (23.0, BLUE, (0.20, 0.50))]
TARGETS = [(0.15, 0.36), (0.85, 0.36), (0.5, 0.56), (0.15, 0.82), (0.85, 0.82)]  # as in game/menu/setup.gd
HOLDS = [(8.0 + 2.0 * i, 9.5 + 2.0 * i, RED if i % 2 else BLUE, at) for i, at in enumerate(TARGETS)]
SETUP_END = 26.0


def setup(light, image, for_setup):
    global room, marks, game, paths, holds
    cv2.setNumThreads(1)
    rng = np.random.default_rng(77)
    room = with_uv_lamp(rng, random_room(rng, light, 0.88))
    marks = Stage(room, cv2.cvtColor(picture(), cv2.COLOR_GRAY2RGB), rng)
    game = Stage(room, cv2.cvtColor(cv2.imread(image), cv2.COLOR_BGR2RGB), rng)
    paths, holds = [], HOLDS if for_setup else []
    for when, paint, (x, y) in SETUP_THROWS if for_setup else THROWS:
        target = np.array([x * PICTURE[0], BOTTOM + (1 - y) * PICTURE[1], RADIUS])
        start = np.array([np.clip(target[0] + rng.uniform(-0.7, 0.7), 0.2, 3.0), rng.uniform(0.9, 1.4), rng.uniform(2.3, 2.8)])
        T = rng.uniform(0.38, 0.58)
        v = (target - start - 0.5 * G * T * T) / T
        paths.append((when - T, T, start, v, target, np.array(GLOWS[paint])))


def frame(k):
    now = k / FPS
    if now < MARKERS:
        return marks.render()[0]
    shutter = min(room.shutter, 0.95 / FPS)
    balls = []
    for t0, T, start, v, target, paint in paths:

        def at(s, t0=t0, T=T, start=start, v=v, target=target):
            t = max(now + (s - 0.5) * shutter - t0, 0.0)
            if t <= T:
                return start + v * t + 0.5 * G * t * t
            t -= T
            return target + (v + G * T) * [0.8, 0.8, -0.55] * t + 0.5 * G * t * t

        if 0 <= now - t0 < T + 0.4:
            balls.append(Ball(at, 0.7 * paint, RADIUS, paint * 0.4))
    for a, b, paint, (x, y) in holds:
        if a <= now < b:
            place = np.array([x * PICTURE[0] + 0.003 * np.sin(9 * now), BOTTOM + (1 - y) * PICTURE[1], RADIUS])
            colour = np.array(GLOWS[paint])
            balls.append(Ball(lambda s, place=place: place, 0.7 * colour, RADIUS, colour * 0.4))
    return game.render(balls)[0]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image")
    ap.add_argument("out")
    ap.add_argument("--light", default="dim")
    ap.add_argument("--setup", action="store_true")
    a = ap.parse_args()
    out = cv2.VideoWriter(a.out, cv2.VideoWriter_fourcc(*"mp4v"), FPS, (1920, 1080))
    with mp.get_context("spawn").Pool(8, setup, (a.light, a.image, a.setup)) as pool:
        for img in pool.imap(frame, range(int((SETUP_END if a.setup else END) * FPS)), chunksize=4):
            out.write(cv2.cvtColor(img, cv2.COLOR_RGB2BGR))
    out.release()
    print("written", a.out)


if __name__ == "__main__":
    main()
