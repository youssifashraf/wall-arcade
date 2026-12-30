"""Turns any recording into a clean WAV for the games: silence trimmed, volume evened.

tools/art-venv/bin/python tools/audio/add_voice.py RECORDING game/assets/sounds/voice_go.wav
"""

import sys
import wave

import bpy  # noqa: F401  (makes Blender's audio module available)
import aud
import numpy as np

RATE = 44100


def main(source, target):
    sound = aud.Sound(source).resample(RATE, 2).rechannel(1)
    x = np.asarray(sound.data(), np.float32)
    x = x.mean(1) if x.ndim > 1 else x
    print(f"{len(x) / RATE:.2f} s recorded, loudest {np.abs(x).max():.2f}")
    block = RATE // 100
    level = np.sqrt((x[: len(x) // block * block].reshape(-1, block) ** 2).mean(1))
    loud = np.flatnonzero(level > 0.06 * level.max())
    # A little air is kept so no first or last sound is cut off.
    x = x[max(loud[0] - 4, 0) * block : (loud[-1] + 16) * block].copy()
    ramp = np.linspace(0, 1, block)
    x[:block] *= ramp
    x[-block:] *= ramp[::-1]
    x = np.tanh(x * 0.20 / np.sqrt((x**2).mean()))  # even loudness, soft peaks
    x *= 0.95 / np.abs(x).max()
    with wave.open(target, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((x * 32767).astype("<i2").tobytes())
    print(f"{target}: {len(x) / RATE:.2f} s")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
