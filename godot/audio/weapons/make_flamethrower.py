"""Makes the roar of the flamethrower and the sounds of changing its bottle.
Run it in this folder: python3 make_flamethrower.py"""
import os
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100


def band(x, low, high):
    return sosfilt(butter(2, [low, high], "band", fs=SR, output="sos"), x)


def save(name, x, rate=SR, loud=.9):
    x = loud * x / np.abs(x).max()
    with wave.open(name, "wb") as out:
        out.setparams((1, 2, rate, 0, "NONE", ""))
        out.writeframes((x * 32767).astype("<i2").tobytes())


def roar():
    """A loop: everything in it is made of whole turns, so the end meets the start."""
    rate = 22050
    n = int(rate * 2.4)
    rng = np.random.default_rng(4)
    t = np.arange(n) / rate

    def noise(low, high, tilt=0.0):
        f = np.fft.rfftfreq(n, 1 / rate)
        shape = np.maximum(f, 20) ** tilt / (1 + (low / np.maximum(f, 1)) ** 4) / (1 + (f / high) ** 4)
        x = np.fft.irfft(np.fft.rfft(rng.standard_normal(n)) * shape, n)
        return x / np.abs(x).max()

    def sway(rows):
        return sum(a * np.sin(2 * np.pi * round(f * 2.4) / 2.4 * t + p) for f, p, a in rows)

    x = noise(60, 420, -.5) * (1 + .25 * sway(((3.3, 0, .6), (7.5, 1, .5), (12, 2, .4)))) * .95
    x += noise(1500, 6500, -.2) * .20 * (1 + .2 * sway(((5, 0, 1),))) + noise(18, 90) * .5
    save("flamethrower_loop.wav", np.tanh(x * 1.6), rate, .8)


def clock(seconds):
    return np.arange(int(seconds * SR)) / SR


def part(name, x):
    os.makedirs("reload/flamethrower", exist_ok=True)
    fade = np.minimum(1, np.arange(len(x))[::-1] / (.01 * SR))
    save("reload/flamethrower/%s.wav" % name, x * fade, SR, .7)


def twist(seed, turns, seconds):
    """Brass thread on brass: short scrapes, one for each push of the hand."""
    rng = np.random.default_rng(seed)
    t = clock(seconds)
    noise = rng.normal(size=len(t))
    grip = sum(np.exp(-((t - (i + .5) * seconds / turns) / (.16 * seconds / turns)) ** 2) for i in range(turns))
    return grip * (band(noise, 900, 3200) * .5 + band(noise, 3800, 8000) * .35 + .06 * np.sin(2 * np.pi * 1730 * t) * band(noise, 20, 120))


t = clock(.75)
hiss = band(np.random.default_rng(1).normal(size=len(t)), 3000, 11000) * np.exp(-t / .10) * (t > .22)
off = np.zeros(len(t))
half = twist(2, 2, .26)
off[: len(half)] = half
part("bottle_off", off * 1.2 + np.roll(hiss, 0) * .9)

t = clock(.22)
knock = np.random.default_rng(3).normal(size=len(t))
part("bottle_seat", band(knock, 250, 1400) * np.exp(-t / .018) + .25 * np.sin(2 * np.pi * 640 * t) * np.exp(-t / .07) + .15 * np.sin(2 * np.pi * 1490 * t) * np.exp(-t / .05))
part("bottle_on", twist(5, 3, .42))

t = clock(.55)
gas = np.random.default_rng(6).normal(size=len(t))
click = band(gas, 1800, 7000) * np.exp(-t / .004)
whoof = band(gas, 70, 600) * np.exp(-((t - .13) / .07) ** 2) * 1.4
part("pilot", click * 1.2 + whoof + band(gas, 900, 3000) * .05 * (t > .1) * np.exp(-t / .2))
roar()
