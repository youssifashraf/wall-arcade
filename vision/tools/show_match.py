"""Makes a video of one simulated match with everything the camera program sees.

Purple ring: a ball it found. Green cross: a hit it reported. White ring: where
the ball really landed. A red ring means that throw was missed.

python -E tools/show_match.py GAME_VIDEO COCO_FOLDER WEIGHTS LIGHT KIND OUT.mp4
"""

import multiprocessing as mp
import pathlib
import sys

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import bench_match as bench  # noqa: E402
from bench_throws import RADIUS  # noqa: E402

if __name__ == "__main__":
    video, coco, weights, light, kind, out = sys.argv[1:7]
    bench.load(video, coco)
    from wallvision.balls import BallFinder

    seed = 5000 + 100 * list(bench.LIGHTS).index(light) + 10 * ("painted", "ordinary").index(kind)
    what = (seed, light, kind, 30.0)
    match = bench.plan(*what)
    page = cv2.cvtColor(bench.picture(), cv2.COLOR_GRAY2RGB)
    cam, _ = bench.locate(bench.Stage(match["room"], page, np.random.default_rng(0)).render()[0], bench.PICTURE[0])
    tracker = bench.FlightTracker(cam, bench.FlightConfig(ball_radius=RADIUS, floor=-bench.BOTTOM))
    finder = BallFinder(weights)
    frames, hits = [], []
    with mp.get_context("spawn").Pool(11, bench.load, (video, coco)) as pool:
        for k, img in enumerate(pool.imap(bench.frame, [(what, k) for k in range(int(bench.SECONDS * 30))], chunksize=4)):
            balls = finder.find(img)
            hits += [(h, k / 30) for h in tracker.update(k / 30, balls)]
            for b in balls:
                cv2.circle(img, (int(b.u), int(b.v)), int(b.radius_px) + 8, (255, 0, 255), 5, cv2.LINE_AA)
            frames.append(cv2.imencode(".jpg", img, [cv2.IMWRITE_JPEG_QUALITY, 90])[1])
    errors, _, missed, wrong = bench.judge(match, hits)
    writer = cv2.VideoWriter(out, cv2.VideoWriter_fourcc(*"mp4v"), 30, (1920, 1080))
    room = match["room"].camera
    for k, data in enumerate(frames):
        img, now = cv2.imdecode(data, cv2.IMREAD_COLOR), k / 30
        landed = found = 0
        for i, (t0, _, T, target, _) in enumerate(match["throws"]):
            if now >= t0 + T:
                landed += 1
                found += i not in missed
                if now < t0 + T + 0.7:
                    u, v = room.project(target)[0]
                    cv2.circle(img, (int(u), int(v)), 46, (40, 40, 255) if i in missed else (255, 255, 255), 5, cv2.LINE_AA)
        for h, at in hits:
            if at <= now < at + 0.7:
                u, v = cam.project((h.x, h.y, 0.08))[0]
                cv2.drawMarker(img, (int(u), int(v)), (60, 230, 60), cv2.MARKER_CROSS, 60, 9, cv2.LINE_AA)
        text = f"{light} room, {kind} balls   thrown {landed}   found {found}"
        cv2.putText(img, text, (32, 1048), cv2.FONT_HERSHEY_DUPLEX, 1.3, (0, 0, 0), 9, cv2.LINE_AA)
        cv2.putText(img, text, (32, 1048), cv2.FONT_HERSHEY_DUPLEX, 1.3, (255, 255, 255), 2, cv2.LINE_AA)
        writer.write(img)
    writer.release()
    print(f"{len(match['throws'])} throws, {len(errors)} found, {len(wrong)} false; missed throws: {missed}")
