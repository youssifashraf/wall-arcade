"""Which balls, lamp and game picture let the camera find the most throws?

Uses the camera position measured in the real room. The background is either a
real recording or footage of a game shown through that same camera; balls are
drawn into it with projector light, UV glow, blur, shadow, noise and the
phone's automatic brightness.

python -E tools/bench_looks.py ROOM.npz models/balls.pth NAME=VIDEO[:first:last][:real] ... [far] [--save FOLDER]
"""

import argparse
import json
import multiprocessing as mp
import pathlib
import sys

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
from wallvision.camera import WallCamera  # noqa: E402
from wallvision.synth import look_at  # noqa: E402

W, H = 3.0, 3.0 * 9 / 16  # the picture on the wall, as in the game's settings
R = 0.05
FPS, LEAD = 30, 15  # frames shown before each throw
LAMP = np.array([1.0, 0.95, 0.99])  # projector standing behind the camera
PROJECTOR = np.array([1.5, 1.9, 3.4])
WALL = 0.8
EXPOSE = 1.15
AMBIENT = np.array([0.0027, 0.0017, 0.0006], np.float32)  # as dark as around the real picture
G = np.array([0.0, -9.81, 0.0])

PAINT = {  # reflectance in projector light, and the light given off under a UV lamp
    "orange": ((0.95, 0.27, 0.03), (1.00, 0.25, 0.02)),
    "yellow": ((0.85, 0.92, 0.08), (0.80, 0.95, 0.05)),
}
ORDINARY = [(0.62, 0.03, 0.03), (0.03, 0.10, 0.55), (0.05, 0.40, 0.08), (0.80, 0.62, 0.03), (0.80, 0.22, 0.02), (0.80, 0.22, 0.42)]

# name: balls, UV glow (1 = as bright as white from the projector), look, brightness, exposure, finder
CASES = {
    "today: any balls, full colours, no lamp": ("ordinary", 0.0, "full", 1.0, "auto", "net"),
    "any balls, grey, no lamp": ("ordinary", 0.0, "grey", 1.0, "auto", "grey"),
    "neon paint, NO lamp, neon mode": ("patchy", 0.0, "safe", 1.0, "auto", "neon"),
    "neon, weak lamp, setting 'any colours'": ("patchy", 0.1, "full", 1.0, "auto", "net"),
    "neon, weak lamp, neon mode": ("patchy", 0.1, "safe", 1.0, "auto", "neon"),
    "neon, strong lamp, neon mode": ("patchy", 0.3, "safe", 1.0, "auto", "neon"),
    "neon, strong lamp, neon mode, 50% light": ("patchy", 0.3, "safe", 0.5, "auto", "neon"),
    "neon, strong lamp, 50%, exposure locked": ("patchy", 0.3, "safe", 0.5, "locked", "neon"),
    "neon, strong lamp, neon mode and grey": ("patchy", 0.3, "grey", 1.0, "auto", "neon"),
    "perfect paint, strong lamp, neon mode": ("neon", 0.3, "safe", 1.0, "auto", "neon"),
}
room = films = None
FAR = "far"


TO_LINEAR = ((np.arange(256) / 255.0) ** 2.2).astype(np.float32)
TO_SCREEN = ((np.arange(65536) / 65535.0) ** (1 / 2.2) * 255).astype(np.uint8)
GRAIN = np.random.default_rng(1).normal(size=(1300, 2100, 3)).astype(np.float32)


def linear(img):
    return TO_LINEAR[img]


def look(rgb, which):
    """The same as the game's look.gdshader."""
    if which == "full":
        return rgb
    c = rgb.astype(np.float32) / 255
    grey = (c @ np.array([0.58, 0.34, 0.08], np.float32))[..., None]
    if which == "grey":
        return (np.repeat(grey, 3, 2) * 255).astype(np.uint8)
    hsv = cv2.cvtColor(c, cv2.COLOR_RGB2HSV)
    step = lambda a, b: (lambda t: t * t * (3 - 2 * t))(np.clip((hsv[..., 0] - a) / (b - a), 0, 1))[..., None]  # noqa: E731
    top, low = c.max(2), c.min(2)
    leaf = step(62, 74) * (1 - step(110, 122))
    c = c + (np.stack([low, top, low + 0.12 * (top - low)], -1) - c) * leaf
    part = 0.85 * step(6, 14) * (1 - step(62, 74))
    luma = (c @ np.array([0.30, 0.59, 0.11], np.float32))[..., None]
    return ((c + (luma - c) * part) * 255).astype(np.uint8)


def load(npz, sources):
    global room, films
    cv2.setNumThreads(1)
    d = np.load(npz)
    room = WallCamera(d["K"], d["dist"], d["R"], d["t"])
    if FAR in sources:  # the phone's normal lens, twice as far from the wall
        room = look_at((1.65, 0.75, 3.1), (W / 2, H / 2, 0), 1390)
    films = {}
    for text in sources:
        if text == FAR:
            continue
        name, rest = text.split("=")
        parts = rest.split(":")
        film = cv2.VideoCapture(parts[0])
        n = int(film.get(cv2.CAP_PROP_FRAME_COUNT))
        first, last = (int(parts[1]), int(parts[2])) if len(parts) > 2 else (60, n)
        films[name] = (film, first, last, parts[-1] == "real")


def throw(seed):
    """A ball that flies to the wall, bounces and falls."""
    rng = np.random.default_rng(seed)
    spot = np.array([rng.uniform(0.15, W - 0.15), rng.uniform(0.15, H - 0.12), R])
    start = np.array([spot[0] + rng.uniform(-0.9, 0.9), rng.uniform(0.2, 1.1), rng.uniform(2.0, 3.0)])
    T = rng.uniform(0.32, 0.55)
    v = (spot - start - 0.5 * G * T * T) / T
    out = (v + G * T) * np.array([0.7, 0.7, -rng.uniform(0.35, 0.6)])

    def at(s):
        return start + v * s + 0.5 * G * s * s if s < T else spot + out * (s - T) + 0.5 * G * (s - T) ** 2

    return at, T, spot


def dress(seed, kind, glow):
    rng = np.random.default_rng(seed + 9)
    if kind == "ordinary":
        return np.array(ORDINARY[rng.integers(len(ORDINARY))]) * rng.uniform(0.75, 1.1), np.zeros(3), None
    name = ("orange", "yellow")[seed % 2]
    albedo, light = PAINT[name]
    return np.array(albedo), np.array(light) * glow * rng.uniform(0.6, 1.4), name


def paint_on(seed, n, s):
    """How much paint is on each point of a badly painted, spinning ball: 0..1.
    n are directions from the ball's middle."""
    rng = np.random.default_rng(seed + 77)
    axis = rng.normal(size=3)
    axis /= np.linalg.norm(axis)
    a = s * rng.uniform(-14, 14)
    K = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    n = n @ (np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K)
    spots = rng.normal(size=(7, 3))
    spots /= np.linalg.norm(spots, axis=1)[:, None]
    bare = np.zeros(n.shape[:-1])
    for q, size in zip(spots, rng.uniform(0.25, 0.65, 7)):  # radians
        bare = np.maximum(bare, np.clip((n @ q - np.cos(size)) / 0.05, 0, 1))
    thick = 0.72 + 0.28 * np.sin(4 * n @ spots[0] + 5 * n @ spots[1])
    return ((1 - bare) * thick)[..., None]


def frame(job):
    case, name, seed, k = job
    kind, uv, which, dim, exposure, _ = CASES[case]
    rng = np.random.default_rng((seed, k))
    film, first, last, real = films[name]
    begin = first + int(np.random.default_rng(seed).integers(0, max(last - first - 60, 1)))
    film.set(cv2.CAP_PROP_POS_FRAMES, begin + k)
    ok, img = film.read()
    assert ok, (name, begin + k)
    rgb = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)
    corners = room.project([(0, H, 0), (W, H, 0), (W, 0, 0), (0, 0, 0)])
    inside = np.zeros((1080, 1920), np.uint8)
    cv2.fillConvexPoly(inside, corners.astype(np.int32), 1)
    if real:
        full = np.clip(linear(rgb) / EXPOSE - AMBIENT, 0, None)
        beam = np.clip(linear(look(rgb, which)) / EXPOSE - AMBIENT, 0, None)
    else:
        def shown(pic):
            h, w = pic.shape[:2]
            M = cv2.getPerspectiveTransform(np.float32([[0, 0], [w, 0], [w, h], [0, h]]), np.float32(corners))
            return cv2.warpPerspective(linear(pic), M, (1920, 1080), flags=cv2.INTER_AREA) * WALL
        full, beam = shown(rgb), shown(look(rgb, which))
    beam = beam * np.float32(dim)
    gain, shutter = 1.0, 1 / 60
    if exposure == "auto":  # the phone makes a darker picture brighter again
        gain = float(np.clip((full.mean() / max(beam.mean(), 1e-4)) ** 0.75, 1, 4))
        shutter = min(1 / 33, shutter * gain**0.5)
    at, T, _ = throw(seed)
    albedo, glow, _ = dress(seed, kind, uv)
    under = np.array(ORDINARY[seed % len(ORDINARY)])  # the ball's old colour
    s = (k - LEAD) / FPS
    truth = None
    if s >= 0:
        steps, shade = 7, np.zeros((1080, 1920), np.float32)
        places = [at(max(s + ((q + 0.5) / steps - 0.5) * shutter, 0)) for q in range(steps)]
        for p in places:
            g = PROJECTOR[2] / max(PROJECTOR[2] - p[2], 0.3)
            q = PROJECTOR + (p - PROJECTOR) * g
            if g < 4 and abs(q[0] - W / 2) < 3 and abs(q[1] - H / 2) < 2:
                u, v = room.project([(q[0], q[1], 0)])[0]
                one = np.zeros_like(shade)
                cv2.circle(one, (int(u * 8), int(v * 8)), int(room.ball_radius_px((q[0], q[1], 0), R) * g * 8), 1.0, -1, cv2.LINE_AA, 3)
                shade += one / steps
        beam = beam * (1 - shade)[..., None]
        soft = cv2.blur(cv2.resize(beam, (192, 108), interpolation=cv2.INTER_AREA), (7, 7)) / WALL
    lit = beam + AMBIENT
    if s >= 0 and (room.R @ places[3] + room.t)[2] > 0.25:
        uv_px = [room.project(p)[0] for p in places]
        r = room.ball_radius_px(places[3], R)
        c = uv_px[3]
        lo = np.clip(np.floor(np.min(uv_px, 0) - r - 3), 0, (1920, 1080)).astype(int)
        hi = np.clip(np.ceil(np.max(uv_px, 0) + r + 3), 0, (1920, 1080)).astype(int)
        if (hi > lo).all() and r < 150:
            X, Y = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
            to = room.R @ (PROJECTOR - places[3])
            to /= np.linalg.norm(to)
            up = room.R @ np.array([0.0, 1.0, 0.0])
            light = soft[int(np.clip(c[1] / 10, 0, 107)), int(np.clip(c[0] / 10, 0, 191))]
            acc, alpha = np.zeros((*X.shape, 3)), np.zeros(X.shape)
            for q in uv_px:
                nx, ny = (X - q[0]) / r, (Y - q[1]) / r
                rr = nx * nx + ny * ny
                a = np.clip((1 - np.sqrt(rr)) * r + 0.5, 0, 1)
                n = np.stack([nx, ny, -np.sqrt(np.clip(1 - rr, 0, 1))], -1)
                facing = np.clip(n @ to, 0, 1)[..., None]
                # The UV lamp stands below, so the lower side glows most.
                shine = (0.45 + 0.55 * np.clip(0.4 - 0.8 * (n @ up), 0, 1))[..., None]
                cover = paint_on(seed, n @ room.R, s) if kind == "patchy" else 1.0
                acc += ((albedo * cover + under * (1 - cover)) * (AMBIENT + 0.06 * beam.mean((0, 1)) + light * LAMP * facing) + glow * shine * cover) * a[..., None]
                alpha += a
            part = lit[lo[1] : hi[1], lo[0] : hi[0]]
            part *= 1 - (alpha / steps)[..., None]
            part += (acc / steps).astype(np.float32)
            if 0 <= c[0] < 1920 and 0 <= c[1] < 1080:
                truth = (float(c[0]), float(c[1]), float(r))
    img = np.clip(lit, 0, None).astype(np.float32) * np.float32(EXPOSE * gain)
    y, x = rng.integers(0, 200), rng.integers(0, 170)
    img = img + GRAIN[y : y + 1080, x : x + 1920] * np.sqrt(np.float32(0.0008 * gain) * img + np.float32(1.5e-5 * gain**2))
    img = TO_SCREEN[(np.clip(img, 0, 1) * 65535).astype(np.uint16)]
    # Compressed like the phone's video. Stays in the order red, green, blue.
    img = cv2.imdecode(cv2.imencode(".jpg", img[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 80])[1], 1)
    return cv2.cvtColor(img, cv2.COLOR_BGR2RGB), truth


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("room")
    ap.add_argument("weights")
    ap.add_argument("sources", nargs="+")
    ap.add_argument("--throws", type=int, default=6, help="for each background")
    ap.add_argument("--only", help="cases with this text")
    ap.add_argument("--seed", type=int, default=100)
    ap.add_argument("--save")
    a = ap.parse_args()
    load(a.room, a.sources)
    from wallvision.balls import BallFinder
    from wallvision.colourful import ColourfulBalls, NeonBalls, merge
    from wallvision.colours import BallTeams
    from wallvision.flight import FlightConfig, FlightTracker
    from wallvision.scenery import Scenery

    net = BallFinder(a.weights)
    grey, neon = (kind(room, W, R, (1080, 1920)) for kind in (ColourfulBalls, NeonBalls))
    teams = BallTeams("orange", "yellow")
    print(f"{'':46}{'ball seen':>10}{'throws found':>14}{'false hits':>12}{'false balls':>13}{'team right':>12}")
    with mp.get_context("spawn").Pool(10, load, (a.room, a.sources)) as pool:
        for case, (kind, uv, which, dim, _, finder) in CASES.items():
            if a.only and a.only not in case:
                continue
            seen = shown = found = false = extra = right = named = n = 0
            missed, off = [], []
            for name in films:
                for i in range(a.throws):
                    seed = a.seed + i
                    _, T, spot = throw(seed)
                    paint = dress(seed, kind, uv)[2]
                    count = LEAD + int((T + 0.45) * FPS)
                    tracker, scenery, hits = FlightTracker(room, FlightConfig(ball_radius=R, floor=-0.5)), Scenery(), []
                    for k, (rgb, truth) in enumerate(pool.imap(frame, [(case, name, seed, k) for k in range(count)], chunksize=2)):
                        balls = net.find(rgb)
                        if finder == "grey":
                            balls = merge(balls, grey.find(rgb))
                        elif finder == "neon":
                            balls = neon.both(balls, rgb)
                        near = [b for b in balls if truth and np.hypot(b.u - truth[0], b.v - truth[1]) < 0.7 * truth[2]]
                        if truth and truth[2] < 90:
                            shown += 1
                            seen += bool(near)
                            off += [(np.hypot(b.u - truth[0], b.v - truth[1]) / truth[2], b.radius_px / truth[2]) for b in near[:1]]
                        extra += len(balls) - len(near)
                        hits += tracker.update(k / FPS, scenery.moving(k / FPS, balls))
                        if a.save and i == 0 and k == LEAD + int(T * FPS) - 2:
                            img = cv2.cvtColor(rgb, cv2.COLOR_RGB2BGR)
                            for b in balls:
                                cv2.circle(img, (int(b.u), int(b.v)), int(b.radius_px) + 8, (255, 0, 255), 4)
                            file = f"{list(CASES).index(case):02d}_{name}.jpg"
                            cv2.imwrite(str(pathlib.Path(a.save) / file), cv2.resize(img, (960, 540)))
                    n += 1
                    good = [h for h in hits if abs(h.time - (LEAD / FPS + T)) < 0.12 and np.hypot(h.x - spot[0], h.y - spot[1]) < 0.20]
                    found += bool(good)
                    false += len(hits) - len(good[:1])
                    if not good:
                        missed.append(f"{name}{i}")
                    if good and paint:
                        named += 1
                        right += teams.of(good[0].colour) == ("orange", "yellow").index(paint)
            print(f"{case:46}{100 * seen / shown:9.0f}%{found:9}/{n:<4}{false:12}{extra:13}{f'{right}/{named}' if named else '-':>12}   off by {np.median([o[0] for o in off]):.2f} radii, size {" ".join("%.2f" % q for q in np.percentile([o[1] for o in off], [10, 50, 90]))}", flush=True)
            if a.save:
                with open(pathlib.Path(a.save) / "results.jsonl", "a") as f:
                    f.write(json.dumps({"case": case, "far": FAR in a.sources, "seen": seen / shown, "found": found, "throws": n, "false_hits": false, "false_balls": extra, "right": right, "named": named}) + "\n")
            print("      missed:", " ".join(missed), file=sys.stderr, flush=True)


if __name__ == "__main__":
    main()
