"""Watches the wall and tells the game where balls land.

The game starts this program itself, with what is set in its menu. By hand:

.venv/bin/python -E serve.py --camera http://PHONE:8080/video --width 3.0 --ball 16

--camera  a number (webcam), a video file, or a stream address from the phone
--width   width of the projected picture on the wall, in metres
--ball    ball diameter, in centimetres
--colours the red team's ball colour, then the blue team's
"""

from __future__ import annotations

import argparse
import asyncio
import concurrent.futures
import importlib.util
import json
import os
import pathlib
import sys
import threading
import time
from collections import deque

import cv2
import numpy as np
from websockets.asyncio.server import broadcast, serve

from wallvision.balls import BallFinder, CutFinder, OnnxNetwork
from wallvision.calibrate import HEIGHT, WIDTH, CalibrationError, locate
from wallvision.clock import FrameClock
from wallvision.colourful import ColourfulBalls, NeonBalls, merge
from wallvision.colours import HUES, BallTeams
from wallvision.flight import FlightConfig
from wallvision.movers import MoverFinder
from wallvision.shadows import Fusion
from wallvision.touch import TouchFinder

PORT = 8777
PROJECTOR = pathlib.Path(__file__).parent / "recordings" / "projector.json"  # where it stood last time
TOO_SLOW = 0.07  # seconds for one picture, after which the network is left out of the games
CUT = pathlib.Path(__file__).parent / "models" / "balls_cut.onnx"  # the same network for a part of the picture
CUT_SHARE = 0.5  # side of that part, compared with the picture's height
PATIENCE = 6.0  # seconds the markers may cover the game when it starts
SETUP_PATIENCE = 12.0  # and during the setup


class LatestFrame:
    """Reads the camera on its own thread and keeps the newest frames."""

    def __init__(self, source: str):
        self.source = int(source) if source.isdigit() else source
        self.is_file = pathlib.Path(source).is_file()
        self._lock = threading.Condition()
        self._frames: deque = deque(maxlen=6)  # (frame, time, count)
        self._count = 0
        self.error: str | None = None
        self.clock = FrameClock()
        self._tape, self._tape_times, self._tape_left = None, None, 0
        self.view = None  # where the camera is, kept with recordings
        self._stop = False
        threading.Thread(target=self._run, daemon=True).start()

    def _run(self) -> None:
        while not self._stop:
            # The camera list on Windows comes from DirectShow, so its numbers count.
            direct = sys.platform == "win32" and isinstance(self.source, int)
            cap = cv2.VideoCapture(self.source, cv2.CAP_DSHOW) if direct else cv2.VideoCapture(self.source)
            cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
            if isinstance(self.source, int):
                # Compressed pictures: plain ones are too slow at this size.
                cap.set(cv2.CAP_PROP_FOURCC, cv2.VideoWriter_fourcc(*"MJPG"))
                cap.set(cv2.CAP_PROP_FPS, 60)
                cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1920)
                cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 1080)
            # A recording is played once, at the speed it was filmed.
            step = 1 / (cap.get(cv2.CAP_PROP_FPS) or 30) if self.is_file else 0.0
            due = time.monotonic()
            while not self._stop:
                ok, frame = cap.read()
                if step:
                    due += step
                    time.sleep(max(0.0, due - time.monotonic()))
                if not ok and self.is_file:
                    self.error = "the recording has ended"
                    self._stop = True
                    break
                if not ok:
                    self.error = self._trouble()
                    break
                arrived = time.monotonic()
                filmed = self.clock.tick(arrived)
                self._to_tape(frame, filmed, arrived)
                with self._lock:
                    self._count += 1
                    self._frames.append((frame, filmed, self._count))
                    self.error = None
                    self._lock.notify_all()
            cap.release()
            if not self._stop:
                time.sleep(1.0)

    def record(self, path: pathlib.Path, seconds: float) -> None:
        """Keep the next seconds as a video, with the time of every frame."""
        if self._tape_left <= 0:
            path.parent.mkdir(parents=True, exist_ok=True)
            self._tape, self._tape_times, self._tape_arrived = path, [], []
            self._tape_left = int(min(seconds, 180) * 30)

    def _to_tape(self, frame, filmed: float, arrived: float) -> None:
        if self._tape_left <= 0:
            return
        if not self._tape_times:
            self._writer = cv2.VideoWriter(str(self._tape), cv2.VideoWriter_fourcc(*"MJPG"), 30, (frame.shape[1], frame.shape[0]))
        self._writer.write(frame)
        self._tape_times.append(filmed)
        self._tape_arrived.append(arrived)
        self._tape_left -= 1
        if self._tape_left == 0:
            self._writer.release()
            self._tape.with_suffix(".json").write_text(json.dumps(self._tape_times))
            if self.view is not None:
                np.savez(self._tape.with_suffix(".npz"), K=self.view.K, dist=self.view.dist, R=self.view.R, t=self.view.t, arrived=self._tape_arrived)
            print(f"recorded {self._tape}")

    def _trouble(self) -> str:
        if isinstance(self.source, int) and sys.platform == "win32":
            return "no picture: is Iriun open on the laptop and the phone? Is another program using the camera?"
        if isinstance(self.source, int):
            name = pathlib.Path(f"/sys/class/video4linux/video{self.source}/name")
            if not name.exists():
                return "no picture: this camera is not connected"
            if "iriun" in name.read_text().lower():
                return "no picture: open Iriun on the laptop and on the phone"
            return "no picture: is another program using this camera?"
        return "no picture: is the phone on and its address right?"

    def after(self, count: int, timeout: float = 1.0, newest: bool = True):
        """The newest frame that is later than count, or the next one: (frame, time, count)."""
        with self._lock:
            if not self._lock.wait_for(lambda: self._count > count, timeout):
                return None
            return self._frames[-1] if newest else next(f for f in self._frames if f[2] > count)

    def waiting(self, count: int) -> int:
        """How many frames came after this one."""
        return self._count - count

    def close(self) -> None:
        self._stop = True

    @property
    def ended(self) -> bool:
        return self._stop


class Teams:
    """Learns the teams at each countdown, then names the thrower of each ball."""

    def __init__(self, finder: PeopleFinder, width: float):
        from wallvision.people import SignUp

        self.SignUp, self.finder, self.width = SignUp, finder, width
        self.stage, self.turn = "", 0
        self.signup: SignUp | None = None
        self.roster = None

    def watch(self, stage: str, at: float, rgb) -> None:
        if stage != self.stage:
            if stage == "countdown":
                self.signup, self.roster = self.SignUp(self.width / 2), None
            elif stage == "play" and self.signup is not None:
                self.roster = self.signup.finish(at, self._scale())
                self.signup = None
                count = [sum(c.team == t for c in self.roster.children) for t in (0, 1)]
                print(f"teams learned: {count[0]} red, {count[1]} blue")
            elif stage == "wake":
                self.signup = self.roster = None
            self.stage = stage
        # Every second frame is enough for people, and leaves time for the ball.
        self.turn += 1
        if self.turn % 2 or (self.signup is None and self.roster is None):
            return
        people = self.finder.find(rgb)
        if self.signup is not None:
            self.signup.add(people)
        else:
            self.roster.update(at, people)

    def _scale(self) -> float:
        """Pixels per metre where the children stand."""
        depth = [self.finder.camera.centre[2] - p.z for t in self.signup.tracks for p in t]
        return self.finder.camera.K[0, 0] / max(float(np.median(depth)), 0.5) if depth else 500.0

    def of(self, hit) -> int | None:
        if self.roster is None or not self.roster.children:
            return None
        hand = self.finder.camera.project(hit.release_point)[0]
        return self.roster.who_threw(hit.release_time, hand, int(hit.x > self.width / 2)).team


class Service:
    def __init__(self, args):
        self.args = args
        self.clients = set()
        self.loop: asyncio.AbstractEventLoop | None = None
        self.stop = threading.Event()
        self.stage = ""
        self.said = ""
        self.step = ""  # the part of the setup that is open in the game
        self.redo = threading.Event()
        self.pictured = 0.0
        self.gave_up = False  # the wall was not found; wait for the setup
        self.camera: LatestFrame | None = None
        self.new_ball = False
        self.grey = False  # the game picture has no colours now
        self.colours = BallTeams(*args.colours)

    def send(self, **message) -> None:
        text = json.dumps(message)
        self.loop.call_soon_threadsafe(lambda: broadcast(self.clients, text))

    def tell(self, text: str) -> None:
        """One line about what is going on, for the menu."""
        self.said = text
        print(text)
        self.send(type="status", text=text)

    async def client(self, socket) -> None:
        self.clients.add(socket)
        await socket.send(json.dumps({"type": "status", "text": self.said}))
        print("game connected")
        try:
            async for text in socket:
                message = json.loads(text)
                if message.get("type") == "stage":
                    self.stage = str(message.get("name"))
                elif message.get("type") == "setup":
                    self.step = str(message.get("step"))
                    if self.step == "wall":
                        self.redo.set()
                elif message.get("type") == "grey":
                    self.grey = message.get("on") is True
                elif message.get("type") == "ball":
                    self.args.ball = min(max(float(message["cm"]), 4.0), 40.0)
                    self.new_ball = True
                elif message.get("type") == "record" and self.camera is not None:
                    name = time.strftime("%m%d_%H%M%S.avi")
                    self.camera.record(pathlib.Path(__file__).parent / "recordings" / name, float(message["seconds"]))
        finally:
            self.clients.discard(socket)
            print("game disconnected")

    def calibrate(self, camera: LatestFrame):
        """Show the markers until several views agree, but not for ever."""
        self.tell("Looking for the wall: keep it clear of people")
        found, count, said, note, until = [], 0, "", "", None
        while not self.stop.is_set():
            if self.step == "aim":
                self.send(type="markers", show=False)
                return None
            if until is not None and time.monotonic() > until:
                self.gave_up = True
                self.send(type="markers", show=False)
                self.send(type="wall", problem=note)
                self.tell(f"The wall was not found ({note}). Open Settings and press Start setup")
                return None
            got = camera.after(count)
            if got is None and camera.ended:
                print("the recording ended before the wall was found")
                return None
            if got is None:
                note = camera.error or "waiting for the camera"
                self.send(type="markers", show=False)
            else:
                if until is None:
                    until = time.monotonic() + (SETUP_PATIENCE if self.step else PATIENCE)
                self.send(type="markers", show=True)
                frame, _, count = got
                try:
                    cam, err = locate(cv2.cvtColor(frame, cv2.COLOR_BGR2RGB), self.args.width, self.args.focal)
                    found = [f for f in found if np.linalg.norm(f.centre - cam.centre) < 0.10] + [cam]
                    note = "wall found, keep the camera still"
                    # A real lens bends the picture by a few pixels: 0.5% is about 1 cm.
                    if err < 0.005 * frame.shape[1] and len(found) >= 8:
                        c = cam.centre
                        print(f"camera is {c[2]:.1f} m from the wall and {c[1]:+.1f} m above the picture's lower edge")
                        self.send(type="markers", show=False)
                        self.send(type="wall", fit=f"wall fits to {err:.1f} px, camera {c[2]:.1f} m away" + self.framing(cam))
                        return cam
                except CalibrationError as e:
                    note = str(e)
            if note != said:
                self.tell(note)
                said = note
        return None

    def aim(self, camera: LatestFrame) -> None:
        """While the camera is being aimed: its live picture, from the first moment."""
        count, told = 0, 0.0
        while not self.stop.is_set():
            if self.step != "aim":
                time.sleep(0.05)
                continue
            got = camera.after(count)
            if got is None:
                note = camera.error or "waiting for the camera's first picture"
            else:
                frame, _, count = got
                note = f"{frame.shape[1]} x {frame.shape[0]}, {camera.clock.fps:.0f} pictures per second"
                self.show(frame)
            if note != self.said and time.monotonic() - told > 1:
                self.tell(note)
                told = time.monotonic()

    def show(self, frame, view=None, balls=()) -> None:
        """A small camera picture for the setup, with what was found in it."""
        if time.monotonic() - self.pictured < 0.1 or not self.clients:
            return
        self.pictured = time.monotonic()
        scale = 640 / frame.shape[1]
        small = cv2.resize(frame, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
        if view is not None:
            w, h = self.args.width, self.args.width * HEIGHT / WIDTH
            corners = view.project([(0, 0, 0), (w, 0, 0), (w, h, 0), (0, h, 0)]) * scale
            cv2.polylines(small, [corners.astype(np.int32)], True, (0, 220, 255), 2, cv2.LINE_AA)
        for b in balls:
            cv2.circle(small, (int(b.u * scale), int(b.v * scale)), int(b.radius_px * scale) + 4, (255, 0, 255), 2, cv2.LINE_AA)
        ok, jpg = cv2.imencode(".jpg", small, [cv2.IMWRITE_JPEG_QUALITY, 75])
        if ok:
            self.loop.call_soon_threadsafe(broadcast, self.clients, jpg.tobytes())

    def places(self, view, balls) -> list[dict]:
        """Where each ball is on the wall and how wide it is, if it touches it."""
        w, r = self.args.width, self.args.ball / 200
        out = []
        for b in balls:
            at = view.on_plane((b.u, b.v), r)
            if at is not None:
                cm = self.args.ball * b.radius_px / view.ball_radius_px(np.array([at[0], at[1], r]), r)
                team = self.colours.of(b.colour) if self.args.teams == "colour" else None
                out.append({"x": float(at[0] / w), "y": float(1 - at[1] / (w * HEIGHT / WIDTH)), "r": r / w, "cm": float(cm), "team": team})
        return out

    def projector(self) -> np.ndarray | None:
        """Where the projector was, if the picture is still as wide as then."""
        try:
            kept = json.loads(PROJECTOR.read_text())
            return np.array(kept["place"], float) if abs(kept["width"] - self.args.width) < 0.01 else None
        except (OSError, ValueError, KeyError):
            return None

    def keep_projector(self, place: np.ndarray) -> None:
        print(f"projector found from the shadows: x={place[0]:.2f} y={place[1]:.2f} z={place[2]:.2f} m")
        PROJECTOR.parent.mkdir(parents=True, exist_ok=True)
        PROJECTOR.write_text(json.dumps({"place": place.tolist(), "width": self.args.width}))

    def team(self, hit) -> int:
        """Any ball colours: the red team throws from the left half, blue from the right."""
        if self.args.teams == "colour":
            return self.colours.of(hit.colour)
        return int(hit.release_point[0] > self.args.width / 2)

    def framing(self, view) -> str:
        """Small balls need a camera that is close enough."""
        w, h = self.args.width, self.args.width * HEIGHT / WIDTH
        u = view.project([(0, 0, 0), (w, 0, 0), (w, h, 0), (0, h, 0)])[:, 0]
        share = float(u.max() - u.min()) / (2 * view.K[0, 2])
        return f", the game fills {100 * share:.0f}% of the camera picture" + (" (move the camera closer)" if share < 0.6 else "")

    def watch(self) -> None:
        args = self.args
        camera = self.camera = LatestFrame(args.camera)
        threading.Thread(target=self.aim, args=(camera,), daemon=True).start()
        finder = BallFinder(args.weights)
        models = None
        if args.watch_children:  # needs PyTorch
            from wallvision.people import Looks, PeopleFinder, PoseFinder

            models = (PoseFinder(), Looks())
        while not self.clients and not self.stop.is_set():
            time.sleep(0.2)
        # The world's zero is the picture's lower edge, so the floor is below it.
        config = FlightConfig(ball_radius=args.ball / 200, floor=-args.bottom)
        height = args.width * HEIGHT / WIDTH
        view = tracker = movers = teams = writer = None
        colourful = None
        count, shown, looked, since = 0, 0, 0, time.monotonic()
        beside, aside = concurrent.futures.ThreadPoolExecutor(1), concurrent.futures.ThreadPoolExecutor(1)
        glance = None  # a slow network at work beside the setup: (its answer, the picture)
        cut = False  # the network looks only at a part of the picture
        network: deque = deque(maxlen=15)  # seconds it took, lately
        while not self.stop.is_set():
            step = self.step  # the game may change it at any moment
            if step == "aim":
                self.gave_up = False
                time.sleep(0.05)
                continue
            if self.redo.is_set() or (view is None and not self.gave_up):
                self.redo.clear()
                view = self.calibrate(camera)
                if view is None:
                    if camera.ended:
                        self.tell("the recording ended before the wall was found")
                        return
                    continue
                tracker, touches = Fusion(view, config, args.width, self.projector()), TouchFinder(view, config.ball_radius)
                self.camera.view, colourful, movers = view, None, None
                if models is not None:
                    teams = Teams(PeopleFinder(view, *models), args.width)
                self.tell("Camera ready: balls count now")
            if view is None:
                time.sleep(0.05)
                continue
            if self.new_ball:
                self.new_ball = False
                config = FlightConfig(ball_radius=args.ball / 200, floor=-args.bottom)
                tracker, touches = Fusion(view, config, args.width, tracker.projector.place), TouchFinder(view, config.ball_radius)
                colourful = movers = None
                print(f"ball diameter is now {args.ball:.1f} cm")
            # Every picture counts for the movers; the slow network leaves some out when it must.
            got = camera.after(count, newest=camera.waiting(count) > 5)
            if got is None:
                if camera.ended:
                    self.tell(camera.error)
                    break
                if camera.error and camera.error != self.said:
                    self.tell(camera.error)
                continue
            frame, at, count = got
            if self.said != "Camera ready: balls count now":
                self.tell("Camera ready: balls count now")
            rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
            if movers is None:
                movers = MoverFinder(view, args.width, config.ball_radius, rgb.shape[:2])
            moving = beside.submit(movers.find, rgb)
            slow = len(network) == network.maxlen and float(np.median(network)) > TOO_SLOW
            if slow and not cut and CUT.exists():
                finder, cut, slow = CutFinder(OnnxNetwork(str(CUT), 0.25), CUT_SHARE), True, False
                network.clear()
                print("the network looks only at a part of the picture now")
            look = not slow and camera.waiting(count) < 2
            hints = (moving.result(), at) if cut else ()
            began = time.monotonic()
            balls = finder.find(rgb, *hints) if look else []
            if look and len(network) < network.maxlen:
                network.append(time.monotonic() - began)
                if len(network) == network.maxlen:
                    much = float(np.median(network))
                    print(f"the network takes {1000 * much:.0f} ms for a picture" + (": too slow for the games, so they use movement and shadows alone" if much > TOO_SLOW else ""))
            looked += look
            if look and (args.neon or self.grey):
                if colourful is None:
                    kind = NeonBalls if args.neon else ColourfulBalls
                    colourful = kind(view, args.width, args.ball / 200, rgb.shape[:2])
                balls = colourful.both(balls, rgb) if args.neon else merge(balls, colourful.find(rgb))
            if step and look:
                self.send(type="seen", balls=self.places(view, balls))
                self.show(frame, view, balls)
            if step and slow:
                # The setup still shows what the network sees, but the hits do not wait for it.
                if glance is not None and glance[0].done():
                    seen, pictured = glance[0].result(), glance[1]
                    self.send(type="seen", balls=self.places(view, seen))
                    self.show(pictured, view, seen)
                    glance = None
                    looked += 1
                if glance is None:
                    glance = aside.submit(finder.find, rgb, *hints), frame
            if teams is not None:
                teams.watch(self.stage, at, rgb)
            place = tracker.projector.place
            tracker.balls.network = not slow
            hits = tracker.update(at, balls, moving.result(), movers.pictures)
            if tracker.projector.place is not place:
                self.keep_projector(tracker.projector.place)
            for hit in hits:
                x, y = hit.x / args.width, 1 - hit.y / height
                age = time.monotonic() - hit.time + args.delay
                inside = 0 <= x <= 1 and 0 <= y <= 1
                team = self.team(hit) if teams is None else teams.of(hit)
                print(f"hit x={x:.2f} y={y:.2f} team={team} from x={hit.release_point[0] / args.width:.2f} z={hit.release_point[2]:.1f} m, {hit.speed:.1f} m/s, {1000 * age:.0f} ms ago" + ("" if inside else " (outside the picture)"))
                touches.landed(at, hit.x, hit.y)
                if inside:
                    self.send(type="hit", x=x, y=y, team=team, age=age)
            for touch in touches.update(at, balls):
                x, y = touch.x / args.width, 1 - touch.y / height
                if 0 <= x <= 1 and 0 <= y <= 1:
                    team = int(touch.from_x > args.width / 2)
                    if args.teams == "colour":
                        place = view.project([(touch.x, touch.y, config.ball_radius)])[0]
                        ball = min(balls, key=lambda b: np.hypot(b.u - place[0], b.v - place[1]))
                        team = self.colours.of(ball.colour)
                    print(f"touch x={x:.2f} y={y:.2f} team={team}")
                    # The ball is there now, so there is no flight to look back to.
                    self.send(type="hit", x=x, y=y, team=team, age=0.0)
            if args.record:
                if writer is None:
                    h, w = frame.shape[:2]
                    writer = cv2.VideoWriter(args.record, cv2.VideoWriter_fourcc(*"mp4v"), 30, (w, h))
                writer.write(frame)
            shown += 1
            if time.monotonic() - since > 10:
                print(f"  {shown / (time.monotonic() - since):.0f} frames per second, {looked / (time.monotonic() - since):.0f} of them through the network")
                shown, looked, since = 0, 0, time.monotonic()
        if writer is not None:
            writer.release()
        camera.close()

    async def run(self) -> None:
        self.loop = asyncio.get_running_loop()
        async with serve(self.client, "127.0.0.1", PORT, origins=[None]):  # no web pages: this sends camera pictures
            print(f"waiting for the game on port {PORT}")
            try:
                await asyncio.to_thread(self.watch)
            finally:
                self.stop.set()


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--camera", required=True)
    ap.add_argument("--width", type=float, required=True, help="picture width on the wall, metres")
    ap.add_argument("--ball", type=float, default=16.0, help="ball diameter, centimetres")
    ap.add_argument("--colours", nargs=2, choices=sorted(HUES), default=["orange", "green"], metavar=("RED_TEAM", "BLUE_TEAM"), help="ball colours of the two teams")
    ap.add_argument("--teams", choices=["side", "colour"], default="side", help="tell the teams apart by where the thrower stands, or by ball colour")
    ap.add_argument("--neon", action="store_true", help="only orange and yellow balls count; the game shows no such colours")
    ap.add_argument("--bottom", type=float, default=0.5, help="height of the picture's lower edge, metres")
    ap.add_argument("--delay", type=float, default=0.10, help="camera and network delay, seconds")
    ap.add_argument("--focal", type=float, help="focal length as a share of the image width")
    ap.add_argument("--watch-children", action="store_true", help="also work out which child threw (not needed by the games)")
    ap.add_argument("--weights", default=default_weights(), help="trained ball model")
    ap.add_argument("--record", help="also save the camera video to this file")
    ap.add_argument("--log", help="write messages to this file")
    ap.add_argument("--with-parent", action="store_true", help="stop when the program that started this one is gone")
    args = ap.parse_args()
    if args.log:
        sys.stdout = sys.stderr = open(args.log, "w", buffering=1)
    if args.with_parent:
        threading.Thread(target=leave_with, args=(os.getppid(),), daemon=True).start()
    try:
        asyncio.run(Service(args).run())
    except KeyboardInterrupt:
        pass


def leave_with(parent: int) -> None:
    if sys.platform == "win32":  # there the parent's number stays the same when it is gone
        import ctypes

        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel.OpenProcess.restype = ctypes.c_void_p
        kernel.WaitForSingleObject.argtypes = (ctypes.c_void_p, ctypes.c_uint32)
        handle = kernel.OpenProcess(0x00100000, False, parent)  # only to wait for its end
        if handle:
            kernel.WaitForSingleObject(handle, 0xFFFFFFFF)
        os._exit(0)
    while os.getppid() == parent:
        time.sleep(1.0)
    os._exit(0)


def default_weights() -> str | None:
    """PyTorch's weights where it is installed, or the same network for ONNX Runtime."""
    kinds = ["balls.pth", "balls.onnx"] if importlib.util.find_spec("torch") else ["balls.onnx"]
    paths = [pathlib.Path(__file__).parent / "models" / kind for kind in kinds]
    return next((str(p) for p in paths if p.exists()), None)


if __name__ == "__main__":
    main()
