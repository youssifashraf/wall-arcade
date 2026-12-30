"""Fetches the funny recorded voices from mixkit.co and cuts them for the games.

Their licence (mixkit.co/license, "Sound Effects Free License") allows use in
video games, changed or not, without naming them. It does not allow passing the
recordings on by themselves.

Run: python3 tools/audio/get_voices.py game/assets/sounds [FOLDER WITH DOWNLOADS]
Needs numpy. Then let Godot import the new files (--import).
"""

import io
import pathlib
import sys
import urllib.request
import wave

import numpy as np

RATE = 44100

# name in the games: number at Mixkit, from, to (seconds), speed at the start and at the end.
# A voice that slows down also sinks: that makes the long "awwwwt".
CUTS = {
    # hurt
    "ow_1": (2204, 0.08, 0.40, 0.95, 0.45),
    "ow_2": (2205, 0.08, 0.95, 1.20, 0.70),
    "ow_3": (2173, 0.10, 0.60, 1.05, 0.55),
    "ow_4": (2202, 0.10, 0.92, 1.25, 0.65),
    "ow_5": (2201, 0.08, 1.15, 1.25, 0.70),
    "ow_6": (2208, 0.00, 0.70, 1.10, 0.60),
    "ow_7": (2200, 0.09, 0.58, 1.10, 0.55),
    "squeak": (1010, 0.00, 0.80, 1.0, 1.0),
    "gasp": (968, 0.02, 0.62, 1.0, 1.0),
    "nonono": (2257, 0.02, 1.25, 1.0, 1.0),
    "sob": (465, 0.08, 1.70, 1.15, 1.0),
    # laughing
    "laugh_1": (2882, 0.00, 1.55, 1.0, 1.0),
    "laugh_2": (107, 0.00, 1.60, 1.0, 1.0),
    "laugh_3": (430, 0.04, 0.78, 1.0, 1.0),
    "laugh_4": (419, 0.10, 1.42, 1.0, 1.0),
    "laugh_5": (2872, 0.10, 1.05, 1.0, 1.0),
    "laugh_6": (421, 0.10, 1.75, 1.0, 1.0),
    "laugh_7": (343, 0.00, 0.80, 1.0, 1.0),
    "laugh_8": (108, 0.00, 1.90, 1.0, 1.0),
    "laugh_9": (739, 0.08, 2.10, 1.0, 1.0),
    "laugh_big": (414, 0.00, 2.95, 1.0, 1.0),
    "laugh_low": (409, 0.08, 1.85, 1.0, 1.0),
    "laugh_crowd": (424, 0.08, 4.00, 1.0, 1.0),
    # happy and silly
    "yes": (2012, 0.15, 0.75, 1.0, 1.0),
    "yay": (344, 0.00, 0.90, 1.0, 1.0),
    "hiya": (2259, 0.00, 0.65, 1.0, 1.0),
    "gibberish": (2260, 0.00, 1.75, 1.0, 1.0),
    "kid": (2879, 0.00, 1.05, 1.0, 1.0),
    "kiss": (2191, 0.04, 0.68, 1.0, 1.0),
    # bodies
    "sneeze_big": (2209, 0.00, 0.60, 1.0, 1.0),
    "sneeze_1": (2210, 0.02, 0.80, 1.0, 1.0),
    "sneeze_2": (2214, 0.10, 0.70, 1.0, 1.0),
    "yawn": (2268, 0.45, 1.50, 1.0, 1.0),
    "hiccup": (10, 0.05, 0.55, 1.0, 1.0),
    "toot_1": (2891, 0.00, 0.80, 1.0, 1.0),
    "toot_2": (3050, 0.00, 1.25, 1.0, 1.0),
    "toot_3": (3056, 0.02, 0.62, 1.0, 1.0),
    "squelch": (2890, 0.00, 0.32, 1.0, 1.0),
    # falling and flying
    "fall_1": (391, 0.02, 2.30, 1.0, 1.0),
    "fall_2": (392, 0.04, 2.70, 1.0, 1.0),
    "whistle": (395, 0.00, 1.75, 1.0, 1.0),
    "slide": (616, 0.10, 0.90, 1.0, 1.0),
    "donkey": (1770, 0.18, 3.70, 1.15, 1.15),
    # things
    "nose": (528, 0.12, 0.52, 1.0, 1.0),
    "clown": (2886, 0.00, 0.85, 1.0, 1.0),
    "toy": (2813, 0.00, 0.35, 1.0, 1.0),
    "spring": (736, 0.00, 0.95, 1.0, 1.0),
    "dizzy": (746, 0.00, 1.80, 1.0, 1.0),
    "trombone": (744, 0.00, 2.45, 1.0, 1.0),
    "drums": (2893, 0.02, 1.30, 1.0, 1.0),
}


def fetch(number, folder):
    kept = folder / f"{number}.wav" if folder else None
    if kept and kept.exists():
        return kept.read_bytes()
    url = f"https://assets.mixkit.co/active_storage/sfx/{number}/{number}.wav"
    request = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    return urllib.request.urlopen(request, timeout=30).read()


def read(data):
    """One channel from -1 to 1, at RATE."""
    with wave.open(io.BytesIO(data)) as f:
        width, channels, rate = f.getsampwidth(), f.getnchannels(), f.getframerate()
        raw = np.frombuffer(f.readframes(f.getnframes()), np.uint8)
    raw = raw[: len(raw) // width * width].reshape(-1, width)
    if width == 3:
        x = (raw[:, 0].astype(np.int32) | raw[:, 1].astype(np.int32) << 8 | raw[:, 2].astype(np.int8).astype(np.int32) << 16) / 2**23
    else:
        x = raw.copy().view({2: "<i2", 4: "<i4"}[width]).ravel() / 2 ** (8 * width - 1)
    x = x[: len(x) // channels * channels].reshape(-1, channels).mean(1)
    if rate != RATE:
        x = np.interp(np.arange(0, len(x) - 1, rate / RATE), np.arange(len(x)), x)
    return x


def cut(x, start, stop, fast, slow):
    x = x[int(start * RATE) : int(stop * RATE)]
    if fast != 1.0 or slow != 1.0:
        # Played like a tape whose speed runs from fast to slow.
        where, at = [], 0.0
        while at < len(x) - 2:
            block = 64
            speed = fast + (slow - fast) * (at / len(x)) ** 0.8
            where.append(at + speed * np.arange(block))
            at += speed * block
        x = np.interp(np.concatenate(where), np.arange(len(x)), x)
    ramp = min(len(x) // 4, int(0.004 * RATE))
    tail = min(len(x) // 3, int(0.06 * RATE))
    x = x.copy()
    x[:ramp] *= np.linspace(0, 1, ramp)
    x[-tail:] *= np.linspace(1, 0, tail)
    # The same loudness for all of them, judged by their loud parts.
    block = RATE // 50
    level = np.sqrt((x[: len(x) // block * block].reshape(-1, block) ** 2).mean(1))
    x = np.tanh(x * 0.23 / np.sqrt((level[level > 0.25 * level.max()] ** 2).mean()))
    return x * min(0.95 / np.abs(x).max(), 1.0)


def main(target, folder=None):
    for name, (number, *how) in CUTS.items():
        x = cut(read(fetch(number, folder)), *how)
        with wave.open(str(target / f"{name}.wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes((x * 32767).astype("<i2").tobytes())
        print(f"{name:12} {len(x) / RATE:.2f} s, loudest {np.abs(x).max():.2f}")


if __name__ == "__main__":
    main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else None)
