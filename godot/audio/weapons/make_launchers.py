"""Makes the shots of the two 40 mm launchers: a hollow thump out of a wide tube, not a crack.
Run it in this folder: python3 make_launchers.py"""
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 44100


def band(x, low, high):
    return sosfilt(butter(2, [low, high], "band", fs=SR, output="sos"), x)


def shot(seed, tube, length, body, clank):
    """tube: the note of the barrel in Hz. body: how long the thump lasts. clank: the metal behind it."""
    rng = np.random.default_rng(seed)
    t = np.arange(int(length * SR)) / SR
    noise = rng.normal(size=len(t))
    # The charge: a soft edged push that drops in pitch as the grenade runs up the tube.
    pitch = tube * (.62 + .75 * np.exp(-t / .022))
    x = 1.0 * np.sin(2 * np.pi * np.cumsum(pitch) / SR) * np.exp(-t / body)
    x += .50 * np.sin(2 * np.pi * np.cumsum(pitch * .5) / SR) * np.exp(-t / (body * 1.5))
    # The open tube rings on after it, in odd steps like any pipe closed at one end.
    for step, loud, last in ((1.0, .34, .085), (3.0, .22, .050), (5.0, .11, .030)):
        x += loud * np.sin(2 * np.pi * tube * 1.32 * step * t + step) * np.exp(-t / last)
    x += .95 * band(noise, 180, 1500) * np.exp(-t / .020)
    x += .28 * band(noise, 1500, 7000) * np.exp(-t / .006)
    for note, loud in clank:
        x += loud * np.sin(2 * np.pi * note * t) * np.exp(-t / .030) * (t > .012)
    # What comes back from the open country: dull and late.
    for late, loud in ((.090, .16), (.170, .10), (.290, .06)):
        i = int(late * SR)
        x[i:] += loud * band(noise, 90, 700)[: len(t) - i] * np.exp(-t[: len(t) - i] / .16)
    x *= np.minimum(1.0, t / .0012) * np.minimum(1.0, (length - t) / .08)
    x = np.tanh(1.5 * x / np.abs(x).max())
    return .93 * x / np.abs(x).max()


for name, made in {
    "m79": shot(79, 172, .95, .075, ((610, .05), (1340, .03))),
    "mgl": shot(6, 148, 1.0, .068, ((870, .09), (1930, .06), (2710, .03))),
}.items():
    with wave.open("shot_%s.wav" % name, "wb") as out:
        out.setparams((1, 2, SR, 0, "NONE", ""))
        out.writeframes((made * 32767).astype("<i2").tobytes())
