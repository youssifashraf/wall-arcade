"""Plays the simulated phone recording through the ball finder and compares the
hits with the truth, with perfect frame times and with uneven ones, as they
arrive from a real phone.

python -E tools/check_phone_video.py phone.mp4
"""

import pathlib
import sys

import cv2
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from make_phone_video import FPS, MARKERS, THROWS  # noqa: E402
from serve import default_weights  # noqa: E402
from wallvision.balls import BallFinder  # noqa: E402
from wallvision.calibrate import locate  # noqa: E402
from wallvision.clock import FrameClock  # noqa: E402
from wallvision.colours import BallTeams  # noqa: E402
from wallvision.flight import FlightConfig, FlightTracker  # noqa: E402
from wallvision.synth import BOTTOM, PICTURE  # noqa: E402

finder = BallFinder(default_weights())
teams = BallTeams("orange", "green")
video = cv2.VideoCapture(sys.argv[1])
seen, view, k = [], None, 0
while True:
    ok, bgr = video.read()
    if not ok:
        break
    rgb = cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
    if k == 30:
        view, err = locate(rgb, PICTURE[0])
        print(f"calibration error {err:.2f} px, camera at {view.centre.round(2)}")
    seen.append(finder.find(rgb) if k > MARKERS * FPS else [])
    k += 1


def play(name, times):
    tracker = FlightTracker(view, FlightConfig(ball_radius=0.08, floor=-BOTTOM))
    hits = [h for t, balls in zip(times, seen) for h in tracker.update(t, balls)]
    right, errors, team = 0, [], 0
    for when, paint, (x, y) in THROWS:
        near = [h for h in hits if abs(h.time - when) < 0.2]
        if near:
            h = near[0]
            errors.append(100 * np.hypot(h.x - x * PICTURE[0], h.y - (1 - y) * PICTURE[1]))
            team += teams.of(h.colour) == (paint != "orange")
            right += 1
            if name == "perfect times":
                print(f"  {when:5.1f} s {paint:7} dx {100 * (h.x - x * PICTURE[0]):+6.1f} cm, dy {100 * (h.y - (1 - y) * PICTURE[1]):+6.1f} cm, dt {1000 * (h.time - when):+5.0f} ms")
    print(f"{name:38} {right}/{len(THROWS)} found, {len(hits) - right} extra, team right {team}, error median {np.median(errors):.1f} cm, worst {max(errors):.1f} cm")


exact = np.arange(len(seen)) / FPS
play("perfect times", exact)
rng = np.random.default_rng(3)
for ms in (5, 15, 30):
    late = np.maximum.accumulate(exact + rng.exponential(ms / 1000, len(seen)))
    play(f"arriving {ms} ms uneven", late)
    clock = FrameClock()
    play(f"arriving {ms} ms uneven, smoothed", [clock.tick(t) for t in late])
