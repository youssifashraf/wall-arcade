# Wall Arcade 🎄

**Turn any wall into a ball game.** A projector shows the game, children throw real balls at it,
and the wall answers. There are no sensors in the wall: a phone films it, and the computer works
out where and when each ball lands.

![The five games in their Christmas theme](docs/pictures/games.jpg)

| Game | Goal | How the teams are told apart |
|---|---|---|
| **Hungry Monsters** | feed your monster while its mouth is open | side of the wall |
| **Splat Battle** | paint your half of the white wall; hit the paint can for a giant splat | side of the wall |
| **Castle Crash** | knock your castle down with fireballs; the mega fireball is stronger | side of the wall |
| **XO Race** | no turns: three in a row, and squares can be stolen | ball colour |
| **Beat the Keeper** | shoot between the arms of the octopus | ball colour |

In every game something silly happens now and then, and always to both teams alike: monsters that
burp and sneeze, paint that wakes up, kings who make fun of the throwers.

## Quick start (Linux)

You need 64-bit Linux, Python 3.12 or newer, and a graphics card that knows Vulkan.

```bash
git clone https://github.com/youssifashraf/wall-arcade.git
cd wall-arcade
./setup.sh
./play.sh
```

`setup.sh` puts everything inside this folder: the [Godot](https://godotengine.org) engine, the
trained ball network, the Python packages and the funny voices. That is about 500 MB to download.

**With an NVIDIA graphics card**, use `./setup.sh --nvidia` instead. It adds PyTorch (several GB)
and finds balls faster: about 14 ms for a picture on an RTX 4060 Laptop. Without it, a slower
computer uses a smaller network by itself.

**No projector yet?** The mouse throws balls too: left button for the red team, right button for
the blue team. Choose a game and a level, then press **Space** to start.

| Key | |
|---|---|
| **1** to **5** | choose a game |
| **Space** | start the countdown; balls thrown before that are a warm-up |
| **Esc** | back to the menu |
| **F11** | full screen on and off |
| **F9** | film one minute of the camera, to improve the ball finding with |

## Setting up the room

![A projector, a phone on a tripod, UV lamps beside the wall and children throwing balls](docs/pictures/room.jpg)

You need a projector, a phone on a tripod, a computer and light balls.

1. Put the picture on the wall. Measure its **width**, and the height of its **lower edge** above the floor.
2. Put the phone behind the children, with the whole picture and a little wall around it in view.
   Use the normal (1x) lens and stand far enough back for it. Film at 1080p and 60 frames per
   second if possible, over the same Wi-Fi as the computer.
3. Make the phone a camera of the computer, for example with [Iriun Webcam](https://iriun.com),
   which has an app for both. An app that streams over Wi-Fi works too.
4. In the menu, open **Settings** and choose the camera, or "Phone over Wi-Fi" and type its address.
5. Enter the sizes, the ball's diameter and the two ball colours, then press **Start setup**.
   Do this again whenever the camera or the projector was moved.

**Start setup** has four steps:

1. **Camera**: move the phone until the whole yellow frame is in view.
2. **Wall**: black and white markers appear for a moment. Keep people out of the way.
3. **Hold**: hold a ball in each of the five circles. Green is good, yellow is usable, red is wrong.
4. **Throw**: a cross in the team's colour must appear where each ball lands.

## Glowing balls and a UV lamp

![A red and a yellow ball glowing under UV light](docs/pictures/uv_balls.jpg)

In a dark room full of moving colours, a plain ball is hard to see. Fluorescent paint and a UV lamp
fix that: the balls glow in one strong colour, and that colour also says which team threw them.

Paint the balls neon orange and neon yellow, and choose **Settings → The balls → "Neon orange and
yellow, with a UV lamp"**. The games then show no orange or yellow, so what glows is a ball.

- The lamp is needed. Without it, this setting finds fewer balls than "Any colours".
- Use a UV-A lamp (395-400 nm) only, and place it where nobody can look into it.
- Use paint that is safe for toys.

## How a hit is found

![A ball in the air and its shadow on the wall](docs/pictures/shadow.jpg)

1. **Where is the camera?** Twelve markers on the wall tell the program where the phone stands.
2. **Where is the ball?** A trained network (RF-DETR) and a fast finder of anything that moves both
   look at every picture.
3. **When does it land?** The projector throws a shadow of each ball on the wall. The closer the
   ball, the closer its shadow, and they meet where and when the ball lands. Where the projector
   stands is worked out from the first throws.
4. **Whose ball is it?** The ball's colour, or the side it was thrown from, gives the team.

The camera program sends each hit to the game over a connection that never leaves the computer.

Good to know:

- Every ball that flies through the picture counts, so don't wave balls in front of it.
- The games contain no round, ball-like things on purpose, because the camera took them for balls.
  Keep it that way when you add graphics.

## Settings worth knowing

- **Christmas theme**: snow, Santa hats, lights and Jingle Bells. Switch it off after the holidays.
- **Greyscale games**: shows the games without colours, so everything colourful in front of the wall is a ball.
- **Brightness of the games**: under a UV lamp a low value (10-30 %) makes the balls stand out. But a
  ball's shadow is only visible where the games light the wall, so don't go lower than you need.
  Lock the exposure in the phone first.
- **Music** in the menu: play your own MP3, OGG or WAV file instead of the games' tunes.

## Your own voices

Put two recordings into `game/assets/sounds/` and run `./setup.sh` again: `voice_go.wav` is played
after the countdown and `voice_win.wav` when a team wins. The games work without them.

## Windows

The Windows setup file is made on Linux. After `./setup.sh`, install Godot's export templates
(open `tools/godot/godot`, then Editor → Manage Export Templates) and [uv](https://docs.astral.sh/uv/), and run:

```bash
python3 windows/build.py
```

Copy `windows/dist/WallArcade-Setup.exe` to the other computer and open it. It needs 64-bit Windows
10 or 11 and a graphics card that knows DirectX 12. Windows warns about an unknown maker because
the file is not signed: "More info", then "Run anyway". The file also holds the installer of Iriun
Webcam, so it is meant for your own computers, not for sharing.

## Privacy

Camera pictures stay on your computer. Nothing is uploaded, and nothing is saved unless you press
F9. Those films go into `vision/recordings/`, which git ignores: they may show children, so keep it that way.

## When something is wrong

| Problem | Try |
|---|---|
| "no picture" in Settings | open the webcam app on the phone and on the computer; close other programs that use the camera |
| The wall is not found | the whole picture must be in view, with nobody in front of it |
| Balls are missed | more light on the balls or a UV lamp, a steady phone, 60 frames per second, and Start setup again |
| No funny voices | run `./setup.sh` again with internet |

The camera program writes its messages to `camera.log`, in
`~/.local/share/godot/app_userdata/Wall Arcade/`.

## For developers

- `game/`: the Godot project. `game/tests/` plays the games by themselves.
- `vision/`: finds the balls. `vision/tools/` makes training pictures and runs simulated matches.
- `windows/`: makes the Windows setup file.
- `tools/`: the scripts that make the 3D models and the sounds.

Run the tests:

```bash
vision/.venv/bin/python -m pip install pytest    # or: uv pip install --python vision/.venv pytest
cd vision && .venv/bin/python -E -m pytest

# let a game play itself: scene, folder for pictures, seconds
tools/godot/godot --path game res://tests/autoplay.tscn -- res://games/xo/xo.tscn /tmp 20
```

One test is marked as a known limit: telling *which child* threw a ball is still too unsure. It is
an experiment (`serve.py --watch-children`) that no game uses.

Train the ball network again, on your own pictures too (needs an NVIDIA card, run inside `vision/`):

```bash
uv pip install --python .venv -r requirements-training.txt
.venv/bin/python -E tools/fetch_coco.py training/coco
.venv/bin/python -E tools/make_ball_data.py training/coco PICTURES_OF_THE_GAMES training/data --train 6000 --valid 500 --real 1500
.venv/bin/python -E tools/train_balls.py training/data training/new --start models/balls.pth --epochs 6
```

Copy the best result to `models/balls.pth`, then run `tools/export_onnx.py` to make the two ONNX files.

## Licences

The code, the 3D models and the synthesised sounds are under the [MIT licence](LICENSE). Not everything
the project uses is:

- **Funny voices**: recordings from [Mixkit](https://mixkit.co/license/), free to use in games but not to
  pass on as files. That is why they are not in this repository; `tools/audio/get_voices.py` fetches them.
- **Baloo 2** font: SIL Open Font License, see `game/assets/fonts/Baloo2-OFL.txt`.
- **Ball network**: trained from [RF-DETR](https://github.com/roboflow/rf-detr) Small (Apache 2.0) on
  simulated throws and photos from [COCO 2017](https://cocodataset.org).
- **Godot** (MIT) and **Iriun Webcam** (its own terms) are downloaded from their makers.

Designed by Youssef Ashraf.
