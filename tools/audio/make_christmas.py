"""make_christmas.py OUT.wav: the chorus of Jingle Bells (1857, free of rights), played on bells. Needs numpy."""
import sys
import wave

import numpy as np

SR, BEAT = 44100, 60 / 190
NOTES = {"G3": -14, "C": -9, "D": -7, "E": -5, "F": -4, "G": -2, "A": 0}
FIRST = "E1 E1 E2 E1 E1 E2 E1 G1 C1.5 D.5 E4 F1 F1 F1.5 F.5 F1 E1 E1 E.5 E.5 "
TUNE = (FIRST + "E1 D1 D1 E1 D2 G2 " + FIRST + "G1 G1 F1 D1 C4").split()
CHORDS = "C C C C F C D G C C C C F C G C".split()
STEPS = {"C": (-21, -9, -5, -2), "F": (-16, -12, -9, -4), "G": (-14, -10, -7, -2), "D": (-19, -12, -7, -3)}

length = int(SR * BEAT * 64)
out = np.zeros(length + SR * 3)


def add(at, sound, loud):
    i = int(at * SR)
    out[i : i + len(sound)] += loud * sound


def bell(step, seconds):
    t = np.arange(int(SR * seconds)) / SR
    f = 440 * 2 ** (step / 12) * 2
    return sum(a * np.sin(2 * np.pi * f * k * t) * np.exp(-t * d) for k, a, d in ((1, 1, 3.5), (2.0, 0.45, 5), (3.01, 0.22, 8), (4.2, 0.12, 12))) * np.minimum(1, t / 0.003)


def pluck(step, seconds):
    t = np.arange(int(SR * seconds)) / SR
    f = 440 * 2 ** (step / 12)
    return sum(np.sin(2 * np.pi * f * k * t) / k**1.6 * np.exp(-t * (3 + k)) for k in range(1, 7)) * np.minimum(1, t / 0.004)


at = 0.0
for note in TUNE:
    name, beats = note[0], float(note[1:])
    add(at * BEAT, bell(NOTES[name], 1.6), 0.30)
    at += beats
assert at == 64, at
for bar, chord in enumerate(CHORDS):
    low, *rest = STEPS[chord]
    for half in (0, 2):
        add((4 * bar + half) * BEAT, pluck(low, 0.8), 0.34)
        for s in rest:
            add((4 * bar + half + 1) * BEAT, pluck(s, 0.35), 0.11)
random = np.random.default_rng(1)
t = np.arange(int(SR * 0.16)) / SR
for k in range(128):  # sleigh bells
    ring = sum(np.sin(2 * np.pi * f * t + random.uniform(0, 6)) for f in (5230, 6110, 7340, 8890)) * np.exp(-t * 32)
    add(k * BEAT / 2, ring, 0.045 if k % 2 == 0 else 0.022)
out[: len(out) - length] += out[length:]  # what still rings goes on at the start of the next round
out = out[:length] / np.abs(out[:length]).max() * 0.8
with wave.open(sys.argv[1], "wb") as f:
    f.setparams((1, 2, SR, 0, "NONE", ""))
    f.writeframes((out * 32767).astype("<i2").tobytes())
print(f"{length / SR:.1f} s")
