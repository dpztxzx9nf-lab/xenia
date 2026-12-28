"""The short jingles between songs, made from scratch: three for each station."""
import numpy as np

RATE = 24000


def _note(key):
    return 440.0 * 2 ** ((key - 69) / 12)


def pluck(key, seconds, soft=0.5, seed=1):
    """A plucked string: noise going round a short loop."""
    size = int(RATE / _note(key))
    dice = np.random.default_rng(seed)
    ring = dice.uniform(-1, 1, size)
    count = int(seconds * RATE)
    out = np.empty(count)
    for start in range(0, count, size):
        out[start:start + size] = ring[: min(size, count - start)]
        ring = 0.996 * ((1 - soft * 0.5) * ring + soft * 0.5 * np.roll(ring, 1))
    return out


def tone(key, seconds, parts, decay, attack=0.004, wobble=0.0):
    t = np.arange(int(seconds * RATE)) / RATE
    out = np.zeros_like(t)
    for times, level, fade in parts:
        if _note(key) * times < RATE * 0.45:
            out += level * np.sin(2 * np.pi * _note(key) * times * t + wobble * np.sin(2 * np.pi * 5 * t)) * np.exp(-t * decay * fade)
    return out * np.minimum(1, t / attack)


def saw(key, seconds, decay, detune=0.006):
    t = np.arange(int(seconds * RATE)) / RATE
    out = np.zeros_like(t)
    for shift in (1 - detune, 1, 1 + detune):
        for k in range(1, 14):
            if _note(key) * k < RATE * 0.4:
                out += np.sin(2 * np.pi * _note(key) * shift * k * t) / k * np.exp(-t * decay * (1 + k * 0.12))
    return out * np.minimum(1, t / 0.006) / 3


def kick(seconds=0.4):
    t = np.arange(int(seconds * RATE)) / RATE
    return np.sin(2 * np.pi * (48 * t + 9 * (1 - np.exp(-t * 28)))) * np.exp(-t * 7)


def clap(seed=3, seconds=0.25):
    t = np.arange(int(seconds * RATE)) / RATE
    noise = np.random.default_rng(seed).normal(0, 0.4, t.size)
    noise = np.diff(noise, prepend=0)
    return noise * (np.exp(-t * 24) + 0.6 * np.exp(-np.abs(t - 0.02) * 200))


def lay(seconds, *things):
    out = np.zeros(int(seconds * RATE))
    for at, level, sound in things:
        start = int(at * RATE)
        part = sound[: max(0, out.size - start)]
        out[start:start + part.size] += level * part
    return out


def room(dry, seconds=0.9, wet=0.25, seed=5):
    t = np.arange(int(seconds * RATE)) / RATE
    tail = np.random.default_rng(seed).normal(0, 1, t.size) * np.exp(-t * 6 / seconds)
    tail /= np.sqrt((tail**2).sum())
    size = dry.size + t.size
    return np.concatenate([dry, np.zeros(t.size)]) + wet * np.fft.irfft(np.fft.rfft(dry, size) * np.fft.rfft(tail, size), size)


BELL = [(1, 1, 1), (2.0, 0.5, 1.4), (2.76, 0.35, 2.2), (5.4, 0.18, 4)]
KEYS = [(1, 1, 1), (2, 0.35, 1.6), (4, 0.12, 3), (14, 0.05, 9)]
VIBES = [(1, 1, 1), (4, 0.3, 2.5), (10, 0.07, 6)]
PAN = [(1, 1, 1), (2, 0.7, 1.3), (3.01, 0.35, 1.8), (4.2, 0.12, 3)]


def _rust(i):
    roots = [[40, 43, 45], [45, 43, 40], [40, 46, 45]][i]
    parts = []
    for n, root in enumerate(roots):
        chord = sum(pluck(root + k, 1.6 if n == 2 else 0.34, 0.35, n * 7 + k) for k in (0, 7, 12))
        parts.append((n * 0.3, 1.0, np.tanh(chord * 5)))
    return room(lay(2.2, *parts), 0.5, 0.15)


def _block(i):
    line = [[36, 36, 39], [36, 41, 39], [43, 39, 36]][i]
    parts = [(n * 0.28, 0.8, tone(k, 0.5, KEYS, 4)) for n, k in enumerate(line)]
    parts += [(0, 1, kick()), (0.56, 1, kick()), (0.28, 0.8, clap()), (0.84, 0.9, clap()), (0.84, 0.35, sum(tone(k, 1.0, KEYS, 3) for k in (63, 67, 70, 74)))]
    return room(lay(1.8, *parts), 0.5, 0.12)


def _neon(i):
    line = [[57, 64, 69, 72, 76, 81], [81, 76, 72, 69, 76, 81], [57, 69, 60, 72, 64, 76]][i]
    return room(lay(1.6, *[(n * 0.09, 0.6, saw(k, 1.0 if n == 5 else 0.2, 3 if n == 5 else 10)) for n, k in enumerate(line)]), 1.0, 0.3)


def _dust(i):
    line = [[43, 50, 55, 59, 62, 67], [55, 57, 59, 62, 64, 67], [67, 64, 62, 59, 57, 55]][i]
    return room(lay(2.2, *[(n * 0.13, 0.9, pluck(k, 1.6, 0.55, n + 3)) for n, k in enumerate(line)]), 0.5, 0.18)


def _lantern(i):
    chord = [[53, 60, 64, 69, 72], [50, 57, 60, 65, 72], [48, 55, 62, 64, 71]][i]
    return room(lay(2.6, *[(n * 0.07, 0.5, tone(k, 2.4, KEYS, 1.6, 0.01)) for n, k in enumerate(chord)]), 1.2, 0.3)


def _club(i):
    line = [[65, 69, 72, 76, 79], [79, 77, 72, 69, 64], [60, 64, 70, 74, 81]][i]
    return room(lay(2.4, *[(n * 0.11, 0.6, tone(k, 1.8, VIBES, 2.2, 0.002, 0.15)) for n, k in enumerate(line)], (0.55, 0.7, pluck(41, 1.2, 0.8))), 0.9, 0.25)


def _kelp(i):
    line = [[72, 76, 79, 84], [79, 76, 79, 72], [84, 79, 81, 76]][i]
    return room(lay(1.9, *[(at, 0.7, tone(k, 0.8, PAN, 4, 0.002)) for at, k in zip((0, 0.18, 0.45, 0.63), line)]), 0.6, 0.2)


def _attic(i):
    line = [[84, 88, 91, 96], [91, 88, 86, 84], [88, 91, 88, 84]][i]
    return room(lay(2.0, *[(n * 0.2, 0.6, tone(k, 1.2, BELL, 5, 0.001)) for n, k in enumerate(line)]), 0.4, 0.15)


def _chapel(i):
    chord = [[60, 67], [55, 62], [57, 64]][i]
    return room(lay(3.0, *[(n * 0.5, 0.7, tone(k, 2.6, BELL, 1.3, 0.003)) for n, k in enumerate(chord)]), 1.6, 0.35)


def _deadair(i):
    beeps = [[74, 74, 73], [81, 74], [69, 69, 69, 68]][i]
    parts = [(n * 0.45, 0.35, tone(k, 0.3, [(1, 1, 0)], 0, 0.01) * 1.0) for n, k in enumerate(beeps)]
    parts.append((0, 0.6, tone(28, 3.0, [(1, 1, 0.1), (1.013, 1, 0.1), (3.02, 0.2, 0.1)], 1, 0.8)))
    return room(lay(3.0, *parts), 2.0, 0.6)


def _valley(i):
    chord = [[55, 62, 67, 71], [57, 64, 69, 73], [53, 60, 65, 69]][i]
    parts = [(n * 0.16, 0.5, tone(79, 0.09, [(1, 1, 0)], 0, 0.003)) for n in range(3)]
    parts += [(0.5, 0.35, saw(k, 1.3, 2.2)) for k in chord]
    return room(lay(2.0, *parts), 0.6, 0.2)


def make(station, i):
    sound = globals()["_" + station](i)
    count = sound.size
    fade = int(0.15 * RATE)
    sound[count - fade:] *= np.linspace(1, 0, fade)
    return sound / np.abs(sound).max() * 0.6
