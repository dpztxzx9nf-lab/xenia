"""Makes the vehicle sounds in this folder. Run it from anywhere: python3 make_audio.py"""
import wave
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
RNG = np.random.default_rng(7)


def save(name, sound, rate, peak):
    sound = sound / np.abs(sound).max() * peak
    with wave.open(str(HERE / name), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(rate)
        out.writeframes((sound * 32767).astype("<i2").tobytes())


def loop_noise(count, rate, shape):
    """Noise that joins up with itself. shape(frequency) gives its loudness."""
    freqs = np.fft.rfftfreq(count, 1 / rate)
    return np.fft.irfft(shape(freqs) * np.exp(2j * np.pi * RNG.random(len(freqs))), count)


def band(low, high, soft=2.0):
    return lambda f: 1 / (1 + (low / np.maximum(f, 1)) ** (2 * soft)) / (1 + (f / high) ** (2 * soft))


def engine(rate=22050, seconds=1.0, fire=84):
    t = np.arange(int(rate * seconds)) / rate
    sound = np.zeros_like(t)
    # Two uneven cylinders give it a small-engine putter.
    for k in range(1, 40):
        tone = k * fire / 2
        level = (1.0 if k % 2 == 0 else 0.42) / k**0.85 / (1 + (tone / 900) ** 2)
        sound += level * np.sin(2 * np.pi * tone * t + RNG.random() * 6.28)
    pulse = np.maximum(0, np.sin(2 * np.pi * fire * t)) ** 3
    hiss = loop_noise(len(t), rate, band(500, 3800))
    sound = np.tanh(sound * 1.3) + 0.35 * hiss / hiss.std() * (0.15 + pulse) * 0.5
    save("engine.wav", sound, rate, 0.8)


def skid(rate=22050, seconds=1.5):
    count = int(rate * seconds)
    t = np.arange(count) / rate
    rough = loop_noise(count, rate, band(500, 2600))
    cry = np.zeros(count)
    for tone in (742, 806, 1118, 1490):
        sway = loop_noise(count, rate, band(1, 14, 3))
        cry += np.sin(2 * np.pi * tone * t + 2.2 * sway / sway.std()) / tone * 742
    save("skid.wav", rough / rough.std() * 0.5 + cry * 0.45, rate, 0.7)


def wind(rate=16000, seconds=2.0):
    save("wind.wav", loop_noise(int(rate * seconds), rate, band(120, 700, 1.0)), rate, 0.7)


def starter(rate=22050, seconds=0.75):
    t = np.arange(int(rate * seconds)) / rate
    turn = 11.0
    chug = 0.55 + 0.45 * np.sin(2 * np.pi * turn * t)
    whine = sum(np.sin(2 * np.pi * k * (178 + 26 * chug) * t) / k for k in range(1, 7))
    noise = loop_noise(len(t), rate, band(300, 3000))
    sound = (whine * 0.6 + noise / noise.std() * 0.35) * chug
    catch = np.clip((t - 0.52) / 0.2, 0, 1)
    rumble = np.tanh(3 * np.sin(2 * np.pi * 62 * t) + np.sin(2 * np.pi * 31 * t))
    sound = sound * (1 - catch) + rumble * catch * 0.8
    save("starter.wav", sound * np.minimum(1, t / 0.01) * np.minimum(1, (seconds - t) / 0.08), rate, 0.75)


def radio(rate=16000, tempo=112):
    """Eight bars of an original easy tune, squeezed through a small dashboard speaker."""
    beat = 60 / tempo
    count = int(rate * beat * 32)
    out = np.zeros(count)

    def note(start, length, key, level, decay, bright):
        size = int(rate * length * beat)
        t = np.arange(size) / rate
        tone = 440 * 2 ** ((key - 69) / 12)
        wave_ = sum(np.sin(2 * np.pi * tone * k * t) * bright**k / k for k in range(1, 8) if tone * k < rate / 2)
        wave_ *= np.exp(-t * decay) * np.minimum(1, t / 0.004) * np.minimum(1, (size - np.arange(size)) / 200)
        at = (int(rate * start * beat) + np.arange(size)) % count
        out[at] += wave_ * level

    chords = [(57, 60, 64), (53, 57, 60), (48, 55, 64), (55, 59, 62)] * 2
    tune = [76, None, 74, 72, None, 69, 72, None, 69, None, 72, 74, None, 72, 69, None,
            67, None, 72, 76, None, 79, 76, None, 74, None, 71, 74, None, 71, 67, None,
            76, None, 79, 81, None, 79, 76, None, 77, None, 76, 72, None, 69, 72, None,
            76, None, 72, 67, None, 72, 76, None, 74, None, 79, 74, None, 71, 74, None]
    for bar, chord in enumerate(chords):
        for step in (0, 1.5, 2, 3.5):
            note(bar * 4 + step, 0.9, chord[0] - 24 + (12 if step == 3.5 else 0), 0.6, 4, 0.7)
        for step in (1, 2.5, 3):
            for key in chord:
                note(bar * 4 + step, 0.5, key, 0.17, 7, 0.8)
    for i, key in enumerate(tune):
        if key:
            note(i * 0.5, 0.95, key, 0.30, 3.2, 0.62)
    for i in range(64):
        size = int(rate * (0.09 if i % 4 == 2 else 0.03))
        t = np.arange(size) / rate
        hit = RNG.standard_normal(size) * np.exp(-t * (38 if i % 4 == 2 else 120))
        at = (int(rate * i * 0.5 * beat) + np.arange(size)) % count
        out[at] += hit * (0.28 if i % 4 == 2 else 0.09)
    spectrum = np.fft.rfft(np.tanh(out * 1.1))
    spectrum *= band(260, 3400, 1.5)(np.fft.rfftfreq(count, 1 / rate))
    save("radio.wav", np.fft.irfft(spectrum, count), rate, 0.75)


if __name__ == "__main__":
    engine()
    skid()
    wind()
    starter()
    radio()
