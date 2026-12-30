"""How often is the ball found, for each room light and ball colour?

python -E tools/bench_balls.py PICTURES_FOLDER [weights.pth] [--sheet out.jpg]
"""

import argparse
import pathlib
import sys
import time

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from wallvision.synth import BALLS, LIGHTS, Ball, Stage, random_room, throw_path  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pictures")
    ap.add_argument("weights", nargs="?")
    ap.add_argument("--n", type=int, default=12)
    ap.add_argument("--sheet")
    args = ap.parse_args()
    from wallvision.balls import BallFinder

    finder = BallFinder(args.weights)
    pics = [cv2.cvtColor(cv2.imread(str(p)), cv2.COLOR_BGR2RGB) for p in sorted(pathlib.Path(args.pictures).glob("*.png"))]
    rng = np.random.default_rng(99)
    tiles, took, false = [], [], 0
    found = {}
    for light in LIGHTS:
        for name, albedo in BALLS.items():
            hits = 0
            for k in range(args.n):
                room = random_room(rng, light)
                stage = Stage(room, pics[rng.integers(len(pics))], rng)
                truth = None
                while truth is None:  # skip balls outside the camera's view
                    ball = Ball(throw_path(rng, room), np.array(albedo) * rng.uniform(0.75, 1.15))
                    img, (truth,) = stage.render([ball])
                t = time.perf_counter()
                balls = finder.find(img)
                took.append(time.perf_counter() - t)
                good = [b for b in balls if np.hypot(b.u - truth[0], b.v - truth[1]) < 0.7 * truth[2]]
                hits += bool(good)
                false += len(balls) - len(good)
                if k == 0:
                    u, v = int(np.clip(truth[0], 200, 1720)), int(np.clip(truth[1], 130, 950))
                    crop = img[v - 130 : v + 130, u - 200 : u + 200].copy()
                    cv2.rectangle(crop, (0, 0), (399, 259), (40, 220, 40) if good else (230, 30, 30), 6)
                    tiles.append(crop)
            found[light, name] = hits / args.n
    print(f"{'':8}" + "".join(f"{b:>8}" for b in BALLS) + "     all")
    for light in LIGHTS:
        row = [found[light, b] for b in BALLS]
        print(f"{light:8}" + "".join(f"{100 * x:7.0f}%" for x in row) + f"{100 * np.mean(row):7.0f}%")
    total = len(took)
    print(f"false balls per frame {false / total:.2f}, median time {1000 * np.median(took):.1f} ms")
    if args.sheet:
        rows = [np.hstack(tiles[i : i + len(BALLS)]) for i in range(0, len(tiles), len(BALLS))]
        cv2.imwrite(args.sheet, cv2.cvtColor(np.vstack(rows), cv2.COLOR_RGB2BGR))


if __name__ == "__main__":
    main()
