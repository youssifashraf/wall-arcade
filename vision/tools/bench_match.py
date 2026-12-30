"""Whole simulated matches, judged the way the game would judge them.

Everything the real room has: moving game footage, an unknown camera found from
the markers, people in the way, children waving balls, several balls in the air.

python -E tools/bench_match.py GAME_VIDEO COCO_FOLDER [weights.pth] --fps 30
"""

import argparse
import functools
import json
import multiprocessing as mp
import pathlib
import sys

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import make_ball_data as data  # noqa: E402
from bench_throws import RADIUS, throw  # noqa: E402
from wallvision.colours import BallTeams  # noqa: E402
from wallvision.calibrate import locate, picture  # noqa: E402
from wallvision.flight import FlightConfig, FlightTracker  # noqa: E402
from wallvision.synth import BALLS, BOTTOM, GLOWS, LIGHTS, PICTURE, Ball, Person, Stage, random_room, with_uv_lamp  # noqa: E402

SECONDS = 14.0
footage = rows = None


def load(video, coco):
    global footage, rows
    cv2.setNumThreads(1)
    footage = cv2.VideoCapture(video)
    data.coco = pathlib.Path(coco)
    index = json.loads((data.coco / "index.json").read_text())
    rows = [r for r in index["val2017"] if r["people"]]  # people never used in training


@functools.lru_cache(2)
def plan(seed, light, kind, fps):
    """Everything that happens in one match."""
    rng = np.random.default_rng(seed)
    room = random_room(rng, light, rng.uniform(0.78, 0.94))
    if kind == "painted":
        room = with_uv_lamp(rng, room)
    throws, t = [], 0.6
    while t < SECONDS - 1.2:
        if kind == "painted":
            paint = np.array(GLOWS["orange" if rng.random() < 0.5 else "green"])
            look = (0.7 * paint, paint * rng.uniform(0.15, 0.6))
        else:
            look = (np.array(list(BALLS.values())[rng.integers(len(BALLS))]) * rng.uniform(0.75, 1.1), np.zeros(3))
        throws.append((t, *throw(rng), look))
        t += rng.uniform(0.15, 1.4)  # often two in the air
    near = min(2.6, room.camera.centre[2] - 1.1)
    people = [
        (data.cutout(rng, rows), rng.uniform(0.1, 3.1), rng.uniform(1.4, max(near, 1.5)), rng.uniform(1.0, 1.35), rng.uniform(0, 6.28), rng.uniform(0.5, 1.6))
        for _ in range(3)
    ]
    # A ball held and waved about, never thrown.
    waved = (rng.uniform(0.5, 2.7), rng.uniform(1.2, max(near, 1.3)), throws[0][4], rng.uniform(1.5, 3.5))
    return {"seed": seed, "room": room, "throws": throws, "people": people, "waved": waved, "fps": fps, "start": int(rng.integers(0, 900))}


def frame(job):
    # Each worker rebuilds the match from its seed: throws are functions.
    what, k = job
    match = plan(*what)
    rng = np.random.default_rng((match["seed"], k))
    room, now = match["room"], k / match["fps"]
    footage.set(cv2.CAP_PROP_POS_FRAMES, match["start"] + int(now * 30))
    ok, pic = footage.read()
    if not ok:
        footage.set(cv2.CAP_PROP_POS_FRAMES, 200)
        ok, pic = footage.read()
    pic = cv2.resize(cv2.cvtColor(pic, cv2.COLOR_BGR2RGB), (1280, 720), interpolation=cv2.INTER_AREA)
    shutter = min(room.shutter, 0.95 / match["fps"])
    balls = []
    for t0, at, T, _, (albedo, glow) in match["throws"]:
        s = now - t0
        if 0 <= s < T + 0.45:
            balls.append(Ball(lambda q, s=s, at=at: at(max(s + (q - 0.5) * shutter, 0.0)), albedo, RADIUS, glow))
    x, z, (albedo, glow), rate = match["waved"]

    def wave(q):
        a = rate * 6.28 * (now + (q - 0.5) * shutter)
        return np.array([x + 0.30 * np.sin(a), 1.25 + 0.18 * np.sin(2 * a), z + 0.20 * np.cos(a)])

    balls.append(Ball(wave, albedo, RADIUS, glow))
    people = [Person(img, px + 0.35 * np.sin(speed * now + phase), pz, h) for img, px, pz, h, phase, speed in match["people"]]
    img, _ = Stage(room, pic, rng).render(balls, people)
    return img


def judge(match, hits, pairs=None):
    """Pairs hits with throws. Returns errors in metres, misses and false hits."""
    left, errors, delays, missed = list(hits), [], [], []
    for i, (t0, _, T, target, _) in enumerate(match["throws"]):
        close = [h for h in left if abs(h[0].time - (t0 + T)) < 0.12 and np.hypot(h[0].x - target[0], h[0].y + BOTTOM - target[1]) < 0.35]
        if not close:
            missed.append(i)
            continue
        best = min(close, key=lambda h: np.hypot(h[0].x - target[0], h[0].y + BOTTOM - target[1]))
        left.remove(best)
        if pairs is not None:
            pairs.append((i, best[0]))
        errors.append(float(np.hypot(best[0].x - target[0], best[0].y + BOTTOM - target[1])))
        delays.append(best[1] - (t0 + T))
    return errors, delays, missed, left


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("coco")
    ap.add_argument("weights", nargs="?")
    ap.add_argument("--fps", type=float, default=30)
    ap.add_argument("--matches", type=int, default=2, help="for each light and kind of ball")
    ap.add_argument("--seed", type=int, default=5000)
    ap.add_argument("--save", help="folder for a few pictures")
    a = ap.parse_args()
    load(a.video, a.coco)
    from wallvision.balls import BallFinder

    page = cv2.cvtColor(picture(), cv2.COLOR_GRAY2RGB)
    totals = []
    with mp.get_context("spawn").Pool(11, load, (a.video, a.coco)) as pool:
        finder = BallFinder(a.weights)
        teams = BallTeams("orange", "green")
        print(f"{a.fps:.0f} frames per second")
        print(f"{'light':8}{'balls':>9}{'throws':>8}{'found':>8}{'within 15cm':>13}{'false':>7}{'typical error':>15}{'delay':>9}{'team right':>12}")
        for li, light in enumerate(LIGHTS):
            for ki, kind in enumerate(("painted", "ordinary")):
                E, D, n, false = [], [], 0, 0
                named = []
                for m in range(a.matches):
                    what = (a.seed + 100 * li + 10 * ki + m, light, kind, a.fps)
                    match = plan(*what)
                    rng = np.random.default_rng(m)
                    cam, _ = locate(Stage(match["room"], page, rng).render()[0], PICTURE[0])
                    tracker = FlightTracker(cam, FlightConfig(ball_radius=RADIUS, floor=-BOTTOM))
                    hits = []
                    for k, img in enumerate(pool.imap(frame, [(what, k) for k in range(int(SECONDS * a.fps))], chunksize=4)):
                        balls = finder.find(img)
                        hits += [(h, k / a.fps) for h in tracker.update(k / a.fps, balls)]
                        if a.save and m == 0 and k == int(5 * a.fps):
                            for b in balls:
                                cv2.circle(img, (int(b.u), int(b.v)), int(b.radius_px) + 6, (255, 0, 255), 4)
                            cv2.imwrite(f"{a.save}/match_{light}_{kind}.jpg", cv2.cvtColor(img, cv2.COLOR_RGB2BGR))
                    pairs = []
                    errors, delays, _, wrong = judge(match, hits, pairs)
                    if kind == "painted":
                        for i, h in pairs:
                            albedo = match["throws"][i][4][0]
                            named.append((int(albedo[1] > albedo[0]), teams.of(h.colour)))
                    E += errors
                    D += delays
                    n += len(match["throws"])
                    false += len(wrong)
                E, D = np.array(E), np.array(D)
                totals.append((n, len(E), int((E < 0.15).sum()), false))
                print(f"{light:8}{kind:>9}{n:8}{100 * len(E) / n:7.0f}%{100 * (E < 0.15).sum() / n:12.0f}%{false:7}{100 * np.median(E) if len(E) else float('nan'):12.1f} cm{1000 * np.median(D) if len(D) else float('nan'):6.0f} ms" + (f"{sum(t == g for t, g in named):8}/{len(named)} ({sum(g is None for _, g in named)} unsure)" if named else ""), flush=True)
    n, found, good, false = np.sum(totals, 0)
    minutes = len(totals) * a.matches * SECONDS / 60
    print(f"all: {n} throws, {100 * found / n:.1f}% found, {100 * good / n:.1f}% within 15 cm, {false} false hits in {minutes:.1f} minutes")


if __name__ == "__main__":
    main()
