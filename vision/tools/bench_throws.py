"""Whole simulated throws: does each give exactly one hit, in the right place?

python -E tools/bench_throws.py PICTURES_FOLDER [weights.pth] --n 5 --fps 30
"""

import argparse
import pathlib
import sys

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from wallvision.balls import BallFinder  # noqa: E402
from wallvision.flight import FlightConfig, FlightTracker  # noqa: E402
from wallvision.synth import BALLS, BOTTOM, GLOWS, LIGHTS, Ball, Stage, random_room, with_uv_lamp  # noqa: E402

G = np.array([0.0, -9.81, 0.0])
RADIUS = 0.08


def throw(rng):
    """Returns position(t), the contact time and the contact point."""
    target = np.array([rng.uniform(0.2, 3.0), BOTTOM + rng.uniform(0.15, 1.65), RADIUS])
    start = np.array([np.clip(target[0] + rng.uniform(-0.8, 0.8), 0.2, 3.0), rng.uniform(0.9, 1.5), rng.uniform(2.2, 2.9)])
    T = rng.uniform(0.32, 0.6)
    v = (target - start - 0.5 * G * T * T) / T
    back = (v + G * T) * [0.8, 0.8, -0.55]

    def at(t):
        if t <= T:
            return start + v * t + 0.5 * G * t * t
        t = t - T
        return target + back * t + 0.5 * G * t * t

    return at, T, target


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pictures")
    ap.add_argument("weights", nargs="?")
    ap.add_argument("--n", type=int, default=5)
    ap.add_argument("--fps", type=float, default=30)
    ap.add_argument("--glow", type=float, default=0.0, help="use painted balls under a UV lamp, this bright")
    ap.add_argument("--fill", type=float, help="share of the camera frame filled by the game, such as 0.9")
    args = ap.parse_args()
    kinds = GLOWS if args.glow else BALLS
    finder = BallFinder(args.weights)
    pics = [cv2.cvtColor(cv2.imread(str(p)), cv2.COLOR_BGR2RGB) for p in sorted(pathlib.Path(args.pictures).glob("*.png"))]
    rng = np.random.default_rng(7)
    misses, extra, total, late = [], 0, 0, []
    table = {}
    for light in LIGHTS:
        for name, albedo in kinds.items():
            right = 0
            for _ in range(args.n):
                room = random_room(rng, light, args.fill)
                if args.glow:
                    room = with_uv_lamp(rng, room)
                stage = Stage(room, pics[rng.integers(len(pics))], rng)
                at, T, target = throw(rng)
                tracker = FlightTracker(room.camera, FlightConfig(ball_radius=RADIUS))
                hits = []
                phase = rng.uniform(0, 1 / args.fps)
                for k in range(int((T + 0.25) * args.fps)):
                    t = phase + k / args.fps
                    ball = Ball(lambda s, t=t: at(max(t + (s - 0.5) * room.shutter, 0.0)), np.array(albedo) * (0.7 if args.glow else 0.95), RADIUS, np.array(albedo) * args.glow)
                    img, _ = stage.render([ball])
                    for h in tracker.update(t, finder.find(img)):
                        hits.append(h)
                        late.append(t - T)
                total += 1
                errors = [np.hypot(h.x - target[0], h.y - target[1]) for h in hits]
                good = bool(errors) and min(errors) < 0.15
                extra += len(hits) - good
                if errors:
                    misses.append(min(errors))
                right += good
            table[light, name] = right / args.n
    print(f"share of throws with a hit within 15 cm, {args.fps:.0f} frames per second")
    print(f"{'':8}" + "".join(f"{b:>8}" for b in kinds) + "     all")
    for light in LIGHTS:
        row = [table[light, b] for b in kinds]
        print(f"{light:8}" + "".join(f"{100 * x:7.0f}%" for x in row) + f"{100 * np.mean(row):7.0f}%")
    print(f"{total} throws, {extra} wrong or extra hits")
    if misses:
        print(f"median error {100 * np.median(misses):.1f} cm; reported {1000 * np.median(late):.0f} ms after contact (median)")


if __name__ == "__main__":
    main()
