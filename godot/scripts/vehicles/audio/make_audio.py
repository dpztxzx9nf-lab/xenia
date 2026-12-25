"""Makes the vehicle sounds in this folder. Run it from anywhere: python3 make_audio.py"""
import wave
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
RNG = np.random.default_rng(7)


def save(name, sound, rate, peak):
    """peak is the loudest point, or None for a sound that already has its level."""
    if peak:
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


# When each cylinder fires, as a share of the two turns every one of them needs, and how hard it
# is heard. The muscle car's two banks bark in turn, unevenly, which is where the burble comes from.
#   beats, pipe [frequency, loudness, seconds], rasp, ticking of the valves, unevenness at idle,
#   rpm the three loops are made at
ENGINES = {
    "dune_buggy": ([(0, 1.0), (0.25, 0.72), (0.5, 0.92), (0.75, 0.66)],
        [(118, 1.0, 0.018), (265, 0.8, 0.010), (610, 0.45, 0.005), (1320, 0.22, 0.003)], 0.30, 0.20, 0.10, (1100, 3000, 5600)),
    "pickup_truck": ([(k / 8, level) for k, level in enumerate((1.0, 0.58, 0.88, 0.66, 0.97, 0.52, 0.84, 0.70))],
        [(58, 1.0, 0.030), (124, 0.9, 0.018), (260, 0.45, 0.008), (720, 0.16, 0.003)], 0.16, 0.26, 0.07, (850, 2100, 4000)),
    "muscle_car": ([(0, 1.0), (0.13, 0.50), (0.25, 0.92), (0.37, 0.95), (0.5, 0.46), (0.63, 1.0), (0.75, 0.52), (0.88, 0.48)],
        [(72, 1.0, 0.032), (148, 0.95, 0.020), (330, 0.60, 0.009), (840, 0.28, 0.004)], 0.26, 0.08, 0.16, (950, 2900, 5500)),
    "dirt_bike": ([(0, 1.0)],
        [(142, 1.0, 0.012), (345, 0.85, 0.008), (890, 0.55, 0.004), (1900, 0.32, 0.002)], 0.40, 0.16, 0.09, (1700, 4300, 7500)),
}


def engine(kind, rate=22050):
    """Every firing is a push of gas through the pipe. The loops hold whole turns, so they join up."""
    beats, pipe, rasp, ticks, uneven, speeds = ENGINES[kind]
    for step, rpm in enumerate(speeds):
        rng = np.random.default_rng([step, *kind.encode()])
        turn = 120 / rpm
        turns = round(1.8 / turn)
        count = round(turns * turn * rate)
        push = np.zeros(count)
        loose = uneven * (1.0, 0.45, 0.25)[step]
        for i in range(turns):
            for share, level in beats:
                at = (i + share + rng.normal(0, loose * 0.06)) * turn * rate % count
                first = int(at)
                strength = level * (1 + rng.normal(0, loose))
                push[first] += strength * (1 - at + first)
                push[(first + 1) % count] += strength * (at - first)
        t = np.arange(count) / rate
        pipes = sum(level * np.sin(2 * np.pi * hz * t) * np.exp(-t / last) for hz, level, last in pipe)
        joined = lambda sound, shape: np.fft.irfft(np.fft.rfft(sound) * np.fft.rfft(shape), count)
        sound = joined(push, pipes)
        gust = joined(push, np.exp(-t / 0.006) * np.minimum(1, t / 0.0008))
        freqs = np.fft.rfftfreq(count, 1 / rate)
        hiss = np.fft.irfft(band(700, 4200, 1.0)(freqs) * np.exp(2j * np.pi * rng.random(len(freqs))), count)
        valves = joined(np.roll(push, int(turn * rate * 0.06)), np.sin(2 * np.pi * 2900 * t) * np.exp(-t / 0.0012))
        sound = sound / sound.std() + (rasp * (0.6, 0.9, 1.2)[step]) * hiss / hiss.std() * gust / gust.max() * 1.6
        sound += ticks * (1.0, 0.6, 0.35)[step] * valves / valves.std()
        sound = np.tanh((sound - sound.mean()) * (0.50, 0.62, 0.75)[step])
        # The three are equally loud, so that moving between them is only a change of tone.
        save(f"engine_{kind}_{step}.wav", np.clip(sound * 0.22 / sound.std(), -0.98, 0.98), rate, None)


def tyres(rate=22050, seconds=2.5):
    count = int(rate * seconds)
    rng = np.random.default_rng(31)
    level = lambda low, high, soft: (lambda made: made / made.std())(np.fft.irfft(
        band(low, high, soft)(np.fft.rfftfreq(count, 1 / rate)) * np.exp(2j * np.pi * rng.random(count // 2 + 1)), count))
    # Asphalt is an even hum of tread with air over it.
    save("roll_asphalt.wav", level(90, 420, 1.5) + 0.32 * level(700, 1900, 1.0) + 0.12 * level(2200, 6000, 1.0), rate, 0.7)
    # Gravel is a low rumble under thousands of small stones, thrown and crushed.
    stones = np.zeros(count)
    for at, size in zip(rng.integers(0, count, 2600), rng.pareto(2.6, 2600) + 0.25):
        length = int(rate * rng.uniform(0.002, 0.009))
        t = np.arange(length) / rate
        chip = np.sin(2 * np.pi * rng.uniform(900, 4600) * t) * np.exp(-t * 5 / (length / rate)) * min(size, 3.0)
        stones[(at + np.arange(length)) % count] += chip
    save("roll_gravel.wav", np.tanh(0.55 * level(70, 520, 1.2) + 0.40 * level(900, 5200, 1.0) + 0.55 * stones / stones.std()), rate, 0.75)


def brakes(rate=22050, seconds=1.6):
    """Pads on a disc: a dry rub with a faint, wavering note in it."""
    count = int(rate * seconds)
    rng = np.random.default_rng(37)
    t = np.arange(count) / rate
    freqs = np.fft.rfftfreq(count, 1 / rate)
    level = lambda low, high, soft: (lambda made: made / made.std())(np.fft.irfft(band(low, high, soft)(freqs) * np.exp(2j * np.pi * rng.random(len(freqs))), count))
    whole = lambda hz: round(hz * seconds) / seconds
    sing = sum(gain * np.sin(2 * np.pi * whole(hz) * t + 1.6 * level(1, 9, 3)) for hz, gain in ((1870, 0.30), (2790, 0.16)))
    save("brake.wav", level(500, 2400, 1.0) * 0.6 + sing * (1 + 0.5 * np.clip(level(1, 6, 3), -1, 1)), rate, 0.6)


HORNS = {  # Notes, how brassy, and whether it is one thin buzzer.
    "dune_buggy": ((392.0, 494.0), 0.75), "pickup_truck": ((233.1, 293.7), 1.15),
    "muscle_car": ((349.2, 440.0), 1.0), "dirt_bike": ((622.3,), 0.6),
}


def horns(rate=22050, seconds=0.46):
    t = np.arange(int(rate * seconds)) / rate
    for kind, (notes, brass) in HORNS.items():
        sound = sum(np.sin(2 * np.pi * note * k * t) / k ** (1.35 / brass) for note in notes for k in range(1, 12) if note * k < 7000)
        edge = np.minimum(1, t / 0.012) * np.minimum(1, (seconds - t) / 0.07)
        save(f"horn_{kind}.wav", np.tanh(sound * 0.8 * brass) * edge, rate, 0.7)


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
    for name in ENGINES:
        engine(name)
    tyres()
    brakes()
    horns()
    RNG.random(11065)  # What an earlier engine used up, so the sounds below stay the same.
    skid()
    wind()
    starter()
    radio()
