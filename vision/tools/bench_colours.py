"""Which two paint colours can the camera tell apart? No detector needed.

python -E tools/bench_colours.py PICTURES_FOLDER [--n 25]
"""

import argparse
import itertools
import pathlib
import sys

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from wallvision.synth import GLOWS, LIGHTS, Ball, Stage, random_room, throw_path  # noqa: E402


def tone(img, u, v, r) -> np.ndarray:
    """Average colour of the ball's middle, with brightness removed."""
    k = max(2, int(0.45 * r))
    patch = img[max(int(v) - k, 0) : int(v) + k + 1, max(int(u) - k, 0) : int(u) + k + 1].reshape(-1, 3)
    c = (np.median(patch, 0) / 255) ** 2.2 + 1e-4
    c = np.log(c / c.mean())
    return c - c.mean()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pictures")
    ap.add_argument("--n", type=int, default=25)
    a = ap.parse_args()
    pics = [cv2.cvtColor(cv2.imread(str(p)), cv2.COLOR_BGR2RGB) for p in sorted(pathlib.Path(a.pictures).glob("*.png"))]
    rng = np.random.default_rng(12)
    print("balls whose team would be read correctly, worst of the two colours")
    print(f"{'pair':18}" + "".join(f"{s:>12}" for s in ("no lamp", "weak lamp", "good lamp")))
    results = {}
    for strength in (0.0, 0.15, 0.5):
        got = {g: {light: [] for light in LIGHTS} for g in GLOWS}
        for light in LIGHTS:
            for _ in range(a.n):
                room = random_room(rng, light)
                stage = Stage(room, pics[rng.integers(len(pics))], rng)
                for name, paint in GLOWS.items():
                    truth = None
                    while truth is None:
                        power = strength * rng.uniform(0.6, 1.4)
                        ball = Ball(throw_path(rng, room), np.array(paint) * 0.7, 0.08, np.array(paint) * power)
                        img, (truth,) = stage.render([ball])
                    got[name][light].append(tone(img, *truth[:3]))
        for p, q in itertools.combinations(GLOWS, 2):
            # Learn the two colours on one half of the balls, judge the other half.
            P, Q = (np.concatenate([got[c][light] for light in LIGHTS]) for c in (p, q))
            mp, mq = P[::2].mean(0), Q[::2].mean(0)
            ok = lambda X, own, other: np.mean(np.linalg.norm(X - own, axis=1) < np.linalg.norm(X - other, axis=1))
            results[p, q, strength] = min(ok(P[1::2], mp, mq), ok(Q[1::2], mq, mp))
    pairs = sorted(itertools.combinations(GLOWS, 2), key=lambda k: -sum(results[(*k, s)] for s in (0.0, 0.15, 0.5)))
    for p, q in pairs:
        print(f"{p + ' / ' + q:18}" + "".join(f"{100 * results[p, q, s]:11.0f}%" for s in (0.0, 0.15, 0.5)))


if __name__ == "__main__":
    main()
