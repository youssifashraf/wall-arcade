"""Synthesises every sound in the games, so nothing needs a licence.

Run: tools/art-venv/bin/python tools/audio/make_sounds.py game/assets/sounds
"""

import os
import sys
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(3)


def t_(s):
    return np.arange(int(s * SR)) / SR


def env(t, attack, decay):
    return np.minimum(t / attack, 1) * np.exp(-np.maximum(t - attack, 0) / decay)


def sweep(t, f0, f1, curve=1.0):
    f = f0 + (f1 - f0) * (t / t[-1]) ** curve
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def band(x, lo, hi):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(X, len(x))


def noise(t):
    return rng.normal(size=len(t))


def bell(f, s, decay=0.5):
    t = t_(s)
    return sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t / (decay / k)) for k, (m, a) in enumerate([(1, 1), (2.76, 0.4), (5.4, 0.2)], 1)) * np.minimum(t / 0.002, 1)


def pluck(f, s, soft=0.5, damp=0.996):
    """Karplus-Strong string."""
    n = int(SR / f)
    buf = band(rng.uniform(-1, 1, n), 20, 2500 + 5000 * (1 - soft))
    out = np.empty(int(s * SR))
    for start in range(0, len(out), n):
        m = min(n, len(out) - start)
        out[start : start + m] = buf[:m]
        buf = damp * 0.5 * (buf + np.roll(buf, 1))
    return out


def mix(length, parts):
    out = np.zeros(int(length * SR))
    for at, x, gain in parts:
        i = int(at * SR)
        x = x[: max(0, len(out) - i)]
        out[i : i + len(x)] += gain * x
    return out


def save(folder, name, x, peak=0.85, loop=False):
    if not loop:
        fade = min(len(x), int(0.01 * SR))
        x = x.copy()
        x[-fade:] *= np.linspace(1, 0, fade)
    x = np.tanh(1.1 * x / np.max(np.abs(x))) / np.tanh(1.1) * peak
    with wave.open(os.path.join(folder, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def chomp(pitch):
    def bite(p):
        t = t_(0.13)
        crunch = band(noise(t), 500, 5200) * env(t, 0.002, 0.028)
        return 0.8 * crunch + sweep(t, 210 * p, 70 * p, 0.5) * env(t, 0.003, 0.05)

    t = t_(0.22)
    gulp = sweep(t, 130 * pitch, 330 * pitch, 2.0) * np.sin(np.pi * t / t[-1]) ** 2
    return mix(0.75, [(0, bite(pitch), 1), (0.13, bite(pitch * 1.12), 0.8), (0.25, bite(pitch * 0.95), 0.65), (0.42, gulp, 0.7)])


def boing():
    t = t_(0.55)
    f = 170 + 130 * np.exp(-t * 5) * np.sin(2 * np.pi * 13 * t) + 90 * t
    x = np.sin(2 * np.pi * np.cumsum(f) / SR)
    return (x + 0.35 * np.sign(x) * np.abs(x) ** 0.3) * env(t, 0.004, 0.17)


def growl(s, f0, f1, wobble, breath):
    """A voice: buzzing cords through vowel-like resonances."""
    t = t_(s)
    f = np.linspace(f0, f1, len(t)) * (1 + 0.05 * np.sin(2 * np.pi * wobble * t) + 0.03 * band(noise(t), 1, 30))
    ph = np.cumsum(f) / SR % 1
    buzz = (1 - 2 * ph) + breath * noise(t)
    return sum(band(buzz, a, b) * k for a, b, k in ((80, 420, 1.2), (480, 900, 0.8), (1900, 2700, 0.25)))


def crowd(s, happy):
    parts = []
    for _ in range(34):
        f = rng.uniform(260, 620)
        d = rng.uniform(0.5, 1.0) * s * 0.8
        v = growl(d, f, f * (1.35 if happy else 0.62), rng.uniform(4, 7), 0.4)
        tt = np.linspace(0, 1, len(v))
        parts.append((rng.uniform(0, s * 0.18), v * np.sin(np.pi * tt**0.6) ** 1.2, rng.uniform(0.3, 1)))
    if happy:
        for _ in range(160):
            t = t_(0.03)
            parts.append((rng.uniform(0.1, s - 0.1), band(noise(t), 900, 4500) * np.exp(-t / 0.006), rng.uniform(0.3, 1.1)))
    return mix(s, parts)


def note(name):
    """A note such as C4 or, one half step higher, C#4."""
    return 440 * 2 ** ((("C D EF G A B".index(name[0])) + ("#" in name) + 12 * (int(name[-1]) - 4) - 9) / 12)


def splat(p):
    t = t_(0.45)
    smack = band(noise(t), 200, 2600 * p) * env(t, 0.001, 0.035)
    wet = sweep(t, 420 * p, 90 * p, 0.4) * (0.6 + 0.4 * np.sin(2 * np.pi * 31 * t)) * env(t, 0.006, 0.09)
    drops = [(rng.uniform(0.08, 0.36), sweep(t_(0.05), 700 * p, 1500 * p) * np.hanning(int(0.05 * SR)), rng.uniform(0.1, 0.3)) for _ in range(6)]
    return mix(0.45, [(0, smack, 1.3), (0, wet, 0.9), *drops])


def thud(p, s=0.5):
    t = t_(s)
    return sweep(t, 150 * p, 45 * p, 0.4) * env(t, 0.002, 0.09) + 0.8 * band(noise(t), 250, 1800 * p) * env(t, 0.001, 0.03)


def crumble(s=1.6, count=46):
    return mix(s, [(rng.uniform(0, 1) ** 1.8 * (s - 0.3), thud(rng.uniform(0.8, 2.6), 0.25), rng.uniform(0.15, 0.8)) for _ in range(count)])


def synth(f, s, cut=2600, decay=0.25):
    """Two slightly detuned saw waves, softened: a neon sort of sound."""
    t = t_(s)
    saw = sum(2 * ((f * d * t) % 1) - 1 for d in (0.996, 1.004, 0.5))
    return band(saw, 60, cut) * env(t, 0.006, decay)


def bubbles(s, count):
    out = []
    for _ in range(count):
        d, f = rng.uniform(0.04, 0.10), rng.uniform(350, 1100)
        out.append((rng.uniform(0, s - 0.12), sweep(t_(d), f, f * 1.9) * np.hanning(int(d * SR)), rng.uniform(0.2, 0.8)))
    return mix(s, out)


def splash():
    t = t_(0.9)
    return mix(1.3, [(0, band(noise(t), 400, 5000) * env(t, 0.02, 0.16), 1.0), (0.12, bubbles(1.1, 26), 0.7)])


TUNES = {
    "music_splat": dict(
        bpm=116,
        chords=[("F2", "F4", "A4", "C5"), ("D3", "F4", "A4", "D5"), ("G2", "D4", "G4", "B4"), ("C3", "E4", "G4", "C5")],
        tune=["A4 C5 . F5 . E5 C5 .", "A4 D5 . F5 . E5 D5 .", "B4 D5 . G5 . F5 D5 B4", "C5 . E5 G5 . E5 C5 .",
              "F5 . C5 . A4 . C5 F5", "F5 . D5 . A4 . D5 F5", "G5 F5 D5 . B4 . D5 .", "E5 . G5 . C5 . . ."],
        lead=lambda f: pluck(f, 0.7, 0.2, 0.994)),
    "music_castle": dict(
        bpm=132,
        chords=[("A2", "E4", "A4", "C5"), ("F2", "F4", "A4", "C5"), ("C3", "E4", "G4", "C5"), ("G2", "D4", "G4", "B4")],
        tune=["A4 . A4 B4 C5 . E5 .", "F5 . E5 D5 C5 . A4 .", "G4 . C5 D5 E5 . G5 .", "D5 . B4 . G4 . B4 .",
              "A5 . . G5 E5 . C5 .", "A5 . F5 . C5 . F5 .", "G5 . E5 . C5 D5 E5 .", "D5 . E5 D5 B4 . G4 ."],
        lead=lambda f: band(np.sign(np.sin(2 * np.pi * f * t_(0.4))), 150, 2400) * env(t_(0.4), 0.012, 0.16)),
    "music_neon": dict(
        bpm=120,
        chords=[("E2", "E4", "G4", "B4"), ("C3", "E4", "G4", "C5"), ("G2", "D4", "G4", "B4"), ("D3", "D4", "F#4", "A4")],
        tune=["B4 . E5 . G5 . F#5 E5", "C5 . E5 . G5 . . .", "B4 . D5 . G5 . A5 B5", "A5 . F#5 . D5 . . .",
              "E5 G5 B5 G5 E5 G5 B5 .", "C5 E5 G5 E5 C5 E5 G5 .", "D5 G5 B5 G5 D5 G5 B5 .", "A5 F#5 D5 F#5 A5 . B5 ."],
        lead=lambda f: synth(f, 0.45)),
    "music_sea": dict(
        bpm=104,
        chords=[("C3", "E4", "G4", "B4"), ("F2", "F4", "A4", "C5"), ("D3", "F4", "A4", "C5"), ("G2", "D4", "F4", "B4")],
        tune=["G5 . E5 . C5 . E5 G5", "A5 . . G5 F5 . C5 .", "F5 . D5 . A4 . D5 F5", "G5 . . F5 D5 . B4 .",
              "C5 E5 . G5 . E5 . C5", "F5 . A5 . G5 F5 . .", "D5 F5 . A5 . F5 . D5", "B4 . D5 . G5 . . ."],
        lead=lambda f: bell(f, 0.9, 0.35) + 0.4 * bell(2 * f, 0.9, 0.15)),
}


def music(bpm=126, chords=None, tune=None, lead=lambda f: bell(f, 0.6, 0.22)):
    beat = 60 / bpm
    chords = chords or [("C3", "E4", "G4", "C5"), ("G2", "D4", "G4", "B4"), ("A2", "E4", "A4", "C5"), ("F2", "F4", "A4", "C5")]
    tune = tune or [
        "E5 . G5 . A5 G5 E5 .", "D5 . G5 . B4 . D5 .", "C5 . E5 . A5 . G5 E5", "F5 . E5 . D5 . C5 .",
        "E5 . G5 . A5 G5 E5 G5", "D5 . B4 . G4 . B4 D5", "C5 . C5 E5 G5 . A5 .", "A5 . G5 . F5 . D5 .",
    ]
    parts = []
    bars = len(tune)
    length = bars * 4 * beat
    for bar in range(bars):
        at = bar * 4 * beat
        root, *top = chords[bar % 4]
        for b, g in ((0, 1.0), (1.5, 0.6), (2, 0.9), (3.5, 0.55)):
            t = t_(0.32)
            low = note(root) * (1.5 if b == 2 else 1)
            parts.append((at + b * beat, (np.sin(2 * np.pi * low * t) + 0.3 * np.sin(4 * np.pi * low * t)) * env(t, 0.006, 0.13), 0.75 * g))
        for b in (1, 1.5, 2.5, 3, 3.5):
            for k, n in enumerate(top):
                parts.append((at + b * beat + 0.011 * k, pluck(note(n), 0.5, 0.4, 0.985), 0.24))
        for i, n in enumerate(tune[bar].split()):
            if n != ".":
                parts.append((at + i * beat / 2, lead(note(n)), 0.30))
        for b in range(4):
            t = t_(0.16)
            parts.append((at + b * beat, sweep(t, 135, 45, 0.4) * env(t, 0.002, 0.06), 0.75))
            if b % 2:
                t = t_(0.14)
                parts.append((at + b * beat, band(noise(t), 1200, 6000) * env(t, 0.001, 0.035), 0.35))
        for b in range(8):
            t = t_(0.05)
            parts.append((at + b * beat / 2, band(noise(t), 6000, 14000) * env(t, 0.004, 0.012), 0.16 if b % 2 else 0.09))
    # Ring past the end, then fold the tail onto the start for a clean loop.
    x = mix(length + 1.0, parts)
    n = int(length * SR)
    out = x[:n].copy()
    out[: len(x) - n] += x[n:]
    return out


def main(folder):
    os.makedirs(folder, exist_ok=True)
    for i, p in enumerate((0.85, 1.0, 1.2), 1):
        save(folder, f"chomp_{i}", chomp(p))
    save(folder, "boing", boing())
    t = t_(0.16)
    save(folder, "miss", band(noise(t), 300, 2600) * env(t, 0.002, 0.04) + 0.6 * sweep(t, 420, 160) * env(t, 0.002, 0.05), 0.55)
    save(folder, "burp", growl(0.75, 105, 72, 11, 0.5) * np.sin(np.pi * np.linspace(0, 1, int(0.75 * SR)) ** 0.7))
    save(folder, "tick", bell(660, 0.4, 0.16), 0.7)
    save(folder, "go", mix(1.0, [(0, bell(note(n), 1.0, 0.5), 1) for n in ("C5", "E5", "G5", "C6")]))
    save(folder, "golden", mix(1.6, [(0.06 * i, bell(note(n), 1.0, 0.4), 0.8) for i, n in enumerate(("C5", "E5", "G5", "C6", "E6", "G6", "C7"))]))
    fan = [(0, "G4"), (0.15, "G4"), (0.3, "G4"), (0.45, "C5"), (0.75, "G4"), (0.95, "C5"), (0.95, "E5"), (0.95, "G5"), (0.95, "C6")]
    save(folder, "win", mix(3.0, [(a, band(np.sign(np.sin(2 * np.pi * note(n) * t_(d))) + 0.4 * noise(t_(d)) * 0, 150, 3200) * env(t_(d), 0.015, 0.5), 0.6) for a, n in fan for d in (1.6 if a >= 0.95 else 0.28,)]))
    save(folder, "cheer", crowd(3.2, True), 0.7)
    save(folder, "aww", crowd(1.8, False), 0.5)
    save(folder, "music", music(), 0.6, loop=True)
    for i, p in enumerate((0.85, 1.0, 1.2), 1):
        save(folder, f"splat_{i}", splat(p))
        save(folder, f"stone_{i}", thud(p) + 0.3 * mix(0.5, [(0.03, band(noise(t_(0.2)), 1500, 6000) * env(t_(0.2), 0.001, 0.02), 1)]))
    save(folder, "crumble", crumble())
    save(folder, "collapse", crumble(2.8, 150))
    t = t_(1.3)
    blast = band(noise(t), 40, 1100) * env(t, 0.003, 0.16) + 0.9 * sweep(t, 130, 34, 0.5) * env(t, 0.003, 0.22)
    crackle = [(rng.uniform(0.15, 1.2), band(noise(t_(0.02)), 1500, 7000) * env(t_(0.02), 0.0005, 0.004), rng.uniform(0.1, 0.35)) for _ in range(26)]
    save(folder, "boom", mix(1.3, [(0, blast, 1.0), *crackle]))
    t = t_(0.35)
    save(folder, "whoosh", band(noise(t), 300, 2200) * np.sin(np.pi * t / t[-1]) ** 2, 0.5)
    save(folder, "zap_x", mix(0.7, [(0.05 * i, synth(note(n), 0.35, 4200, 0.12), 1) for i, n in enumerate(("E4", "B4", "E5"))]))
    save(folder, "zap_o", mix(0.8, [(0.06 * i, synth(note(n), 0.4, 3000, 0.16), 1) for i, n in enumerate(("G4", "D5", "G5"))]))
    save(folder, "no", mix(0.6, [(0, synth(note("E3"), 0.3, 900, 0.1), 1), (0.16, synth(note("C3"), 0.4, 800, 0.14), 1)]))
    save(folder, "line", mix(1.8, [(0.08 * i, synth(note(n), 1.0, 5200, 0.4), 0.8) for i, n in enumerate(("E4", "G4", "B4", "E5", "G5", "B5"))]))
    save(folder, "splash", splash())
    save(folder, "bubbles", bubbles(1.4, 18), 0.5)
    t = t_(0.3)
    save(folder, "slap", band(noise(t), 500, 3800) * env(t, 0.001, 0.022) + 0.8 * sweep(t, 300, 110, 0.5) * env(t, 0.002, 0.06))
    save(folder, "goal", mix(1.6, [(0.07 * i, bell(note(n), 1.1, 0.45), 0.8) for i, n in enumerate(("C5", "E5", "G5", "E5", "G5", "C6"))]))
    for name, parts in TUNES.items():
        save(folder, name, music(**parts), 0.6, loop=True)


if __name__ == "__main__":
    main(sys.argv[1])
