"""Makes every sound in this folder: python3 make_soundscape.py [name prefix ...]

Shots, footsteps, blows and voices layer the recordings in ../sfx with synthesis, in several takes
each, so nothing repeats exactly. The rest is synthesis alone. Needs only numpy, and the same
script always writes the same files. Every file ends in silence and peaks below full scale.
"""
import sys
import wave
import zlib
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
SFX = HERE.parent / "sfx"
RATE = 44100
ONLY = tuple(sys.argv[1:])
rng = np.random.default_rng(0)


# Tools

def clock(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def noise(count, low, high, soft=2.0):
    """Noise between two frequencies, at an even loudness of 1."""
    freqs = np.fft.rfftfreq(count, 1 / RATE)
    level = 1 / (1 + (low / np.maximum(freqs, 1)) ** (2 * soft)) / (1 + (freqs / high) ** (2 * soft))
    level[0] = 0
    made = np.fft.irfft(level * np.exp(2j * np.pi * rng.random(len(freqs))), count)
    return made / made.std()


def eq(sound, low=0.0, high=1e6, soft=1.0):
    """Keeps what is between two frequencies."""
    size = len(sound) * 2
    freqs = np.fft.rfftfreq(size, 1 / RATE)
    level = 1 / (1 + (freqs / high) ** (2 * soft))
    if low:
        level = level / (1 + (low / np.maximum(freqs, 1)) ** (2 * soft))
    return np.fft.irfft(np.fft.rfft(sound, size) * level, size)[:len(sound)]


def take(name, speed=1.0, seconds=None):
    """A recording from ../sfx, cut to where it starts to sound, played faster or slower."""
    with wave.open(str(SFX / (name + ".wav"))) as file:
        rate, channels = file.getframerate(), file.getnchannels()
        sound = np.frombuffer(file.readframes(file.getnframes()), "<i2").reshape(-1, channels).mean(1) / 32768
    loud = np.abs(sound)
    first = max(0, int(np.argmax(loud > loud.max() * 0.12)) - int(rate * 0.001))
    sound = sound[first:] - sound.mean()
    at = np.arange(0, len(sound) - 1, speed * rate / RATE)
    sound = np.interp(at, np.arange(len(sound)), sound)
    return sound if seconds is None else fit(sound, seconds)


def fit(sound, seconds):
    count = int(RATE * seconds)
    return np.pad(sound[:count], (0, max(0, count - len(sound))))


def put(onto, sound, at, level=1.0):
    start = int(RATE * at)
    size = min(len(sound), len(onto) - start)
    if size > 0:
        onto[start:start + size] += sound[:size] * level


def ring(t, modes):
    """Struck solid: [frequency, loudness, seconds to fade] for each mode."""
    return sum(level * np.sin(2 * np.pi * hz * t + rng.random() * 0.6) * np.exp(-t / fade) for hz, level, fade in modes)


def drop(t, top, bottom, fall, fade):
    """A thump whose pitch falls as it fades."""
    phase = 2 * np.pi * (bottom * t + (top - bottom) * fall * (1 - np.exp(-t / fall)))
    return np.sin(phase) * np.exp(-t / fade)


def near(value, spread):
    return value * (1 + rng.uniform(-spread, spread))


def rounded(sound, drive):
    """Rounds off the tips, so a loud sound stays full without a hard clip."""
    return np.tanh(sound / np.abs(sound).max() * drive)


def save(name, sound, peak=-3.0, drive=0.0, fade=0.02, body=None, dull=False):
    """body evens out the takes: how far, in dB, the whole should sit under its peak.
    dull is for sounds with nothing above 9 kHz, which keep half the samples."""
    if drive:
        sound = rounded(sound, drive)
    if body is not None:
        low, high = 0.05, 12.0
        for _ in range(24):
            drive = (low * high) ** 0.5
            made = rounded(sound, drive)
            under = 20 * np.log10(np.abs(made).max() / np.sqrt(np.mean(made ** 2)))
            low, high = (drive, high) if under > body else (low, drive)
        sound = rounded(sound, drive)
    sound = eq(sound, 24)
    edge = int(RATE * fade)
    sound = sound.copy()
    sound[-edge:] *= np.linspace(1, 0, edge) ** 2
    sound[:22] *= np.linspace(0, 1, 22)
    if dull:
        sound = eq(sound, 0, 9000, 6)[::2]
    sound *= 10 ** (peak / 20) / np.abs(sound).max()
    with wave.open(str(HERE / (name + ".wav")), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE // 2 if dull else RATE)
        out.writeframes(np.round(sound * 32767).astype("<i2").tobytes())


def takes(name, count):
    """Seeds each take by its own name, so changing one sound leaves the others as they were."""
    global rng
    for i in range(1, count + 1):
        title = f"{name}_{i}"
        if not ONLY or title.startswith(ONLY):
            rng = np.random.default_rng(zlib.crc32(title.encode()))
            yield title


# Weapons

# Seconds each part of the blast lasts, from the bright edge down to the chest.
#   length, crack, bright (8k), bite (3k), mid (1k), low (300), thump [from, to, seconds, loudness],
#   recording [name, speed, loudness, low cut], action [[seconds, pitch, loudness]], drive, tail
GUNS = {
    "pistol": dict(body=14.2, length=0.30, crack=0.9, bands=(0.006, 0.013, 0.026, 0.036), thump=(260, 105, 0.040, 0.75),
        layer=("shot_pistol", 1.06, 0.70, 90), action=((0.034, 1.25, 0.16), (0.066, 1.45, 0.12)), drive=2.2, tail=(0.42, 1900, 0.10)),
    # A .22: a dry, high snap with hardly any chest to it.
    "rimfire": dict(body=17.5, length=0.18, crack=0.55, bands=(0.004, 0.008, 0.013, 0.014), thump=(330, 170, 0.018, 0.30),
        layer=("shot_pistol", 1.45, 0.45, 220), action=((0.024, 1.60, 0.22), (0.046, 1.75, 0.18)), drive=1.5, tail=(0.24, 2300, 0.05)),
    "magnum": dict(body=13.4, length=0.40, crack=1.0, bands=(0.008, 0.018, 0.040, 0.060), thump=(210, 68, 0.075, 1.15),
        layer=("shot_pistol", 0.80, 0.80, 50), action=((0.050, 0.90, 0.17), (0.092, 1.05, 0.13)), drive=2.8, tail=(0.62, 1500, 0.15)),
    "revolver": dict(body=13.2, length=0.42, crack=1.1, bands=(0.009, 0.020, 0.042, 0.056), thump=(230, 76, 0.070, 1.05),
        layer=("shot_revolver", 0.96, 0.85, 50), action=(), drive=2.7, tail=(0.66, 1700, 0.15)),
    "smg": dict(body=15.8, length=0.24, crack=0.75, bands=(0.005, 0.011, 0.020, 0.028), thump=(240, 118, 0.030, 0.65),
        layer=("shot_smg", 1.10, 0.55, 120), action=((0.026, 1.10, 0.20), (0.052, 0.95, 0.20)), drive=2.0, tail=(0.34, 1700, 0.08)),
    "rifle": dict(body=13.2, length=0.32, crack=1.5, bands=(0.008, 0.017, 0.032, 0.042), thump=(220, 84, 0.050, 0.90),
        layer=("shot_rifle_556", 1.0, 0.80, 80), action=((0.036, 1.30, 0.13), (0.064, 1.10, 0.13)), drive=2.7, tail=(0.62, 2100, 0.15)),
    "battle": dict(body=12.4, length=0.36, crack=1.35, bands=(0.008, 0.018, 0.040, 0.058), thump=(190, 66, 0.068, 1.20),
        layer=("shot_rifle_762", 1.0, 0.85, 40), action=((0.042, 0.90, 0.16), (0.078, 0.78, 0.17)), drive=3.0, tail=(0.72, 1700, 0.17)),
    "lmg": dict(body=12.0, length=0.34, crack=1.15, bands=(0.007, 0.016, 0.038, 0.062), thump=(170, 72, 0.060, 1.20),
        layer=("shot_rifle_762", 0.90, 0.75, 45), action=((0.028, 0.70, 0.24), (0.054, 1.70, 0.12), (0.080, 0.62, 0.22)), drive=3.0, tail=(0.66, 1400, 0.16)),
    "shotgun": dict(body=11.6, length=0.46, crack=0.85, bands=(0.010, 0.026, 0.060, 0.090), thump=(165, 50, 0.100, 1.50),
        layer=("shot_shotgun", 0.94, 0.90, 35), action=(), drive=3.2, tail=(0.80, 1250, 0.20)),
    "marksman": dict(body=12.6, length=0.42, crack=1.8, bands=(0.011, 0.022, 0.046, 0.066), thump=(195, 62, 0.080, 1.15),
        layer=("shot_sniper", 1.08, 0.80, 45), action=((0.052, 0.95, 0.13), (0.096, 0.85, 0.13)), drive=3.0, tail=(1.00, 1900, 0.24)),
    "sniper": dict(body=11.8, length=0.50, crack=2.0, bands=(0.012, 0.028, 0.062, 0.095), thump=(170, 44, 0.115, 1.55),
        layer=("shot_sniper", 0.90, 0.90, 35), action=(), drive=3.3, tail=(1.25, 1600, 0.32)),
}
# A can takes the edge off the blast and leaves the gas, the action and, for a rifle round, a small crack.
#   length, hiss [low, high, seconds], thump, crack, action loudness
QUIET = {
    "pistol": (0.24, (500, 3400, 0.020), (190, 95, 0.030, 0.75), 0.00, 1.00),
    "rimfire": (0.16, (700, 4200, 0.011), (230, 140, 0.016, 0.35), 0.00, 1.30),
    "smg": (0.20, (420, 2900, 0.016), (180, 105, 0.024, 0.65), 0.00, 1.15),
    "rifle": (0.28, (380, 4200, 0.026), (180, 80, 0.036, 0.85), 0.22, 0.75),
    "battle": (0.30, (300, 3500, 0.032), (165, 66, 0.045, 1.00), 0.20, 0.80),
    "lmg": (0.30, (300, 3100, 0.030), (155, 70, 0.044, 0.95), 0.16, 1.05),
    "shotgun": (0.36, (200, 2300, 0.050), (150, 54, 0.070, 1.20), 0.00, 0.00),
    "sniper": (0.40, (260, 3800, 0.050), (150, 50, 0.075, 1.10), 0.32, 0.45),
}
QUIET_LIKE = {"magnum": "pistol", "marksman": "sniper"}


def action(pitch):
    """A slide or bolt reaching its stop: a dull knock, a short clatter of steel."""
    t = clock(0.07)
    knock = ring(t, [(near(980 * pitch, 0.04), 0.5, 0.008), (near(1830 * pitch, 0.04), 0.7, 0.007),
        (near(2960 * pitch, 0.04), 0.5, 0.006), (near(4480 * pitch, 0.05), 0.35, 0.004)])
    return knock * np.minimum(1, t / 0.0006) + noise(len(t), 1800 * pitch, 7500) * np.exp(-t / 0.004) * 0.45


def shot(gun):
    t = clock(gun["length"])
    n = len(t)
    out = np.zeros(n)
    # The crack: one push of pressure and its snap back, then a splash of bright noise.
    snap = np.exp(-t / 0.00022) - 0.55 * np.exp(-t / 0.0007)
    out += gun["crack"] * (snap + 0.55 * noise(n, 3200, 14000) * np.exp(-t / 0.0022))
    # The blast: each octave dies sooner than the one below it, like a closing door.
    for (low, high, level), last in zip(((4800, 12000, 0.42), (1700, 5200, 0.60), (550, 1900, 0.62), (140, 620, 0.58)), gun["bands"]):
        rise = np.minimum(1, t / 0.0004)
        out += level * noise(n, low * near(1, 0.07), high * near(1, 0.07)) * np.exp(-t / near(last, 0.10)) * rise
    top, bottom, fade, level = gun["thump"]
    out += level * drop(t, near(top, 0.05), near(bottom, 0.03), 0.014, near(fade, 0.08)) * np.minimum(1, t / 0.0012)
    name, speed, level, cut = gun["layer"]
    layer = eq(take(name, near(speed, 0.025), gun["length"]), cut)
    out += layer / np.abs(layer).max() * level
    # Rounding the blast before the action goes in keeps the steel audible under it.
    out = np.tanh(out / np.abs(out).max() * gun["drive"])
    for at, pitch, level in gun["action"]:
        put(out, action(pitch), near(at, 0.05), near(level, 0.15))
    return out * (1 - np.clip((t / gun["length"] - 0.55) / 0.45, 0, 1) ** 2)


def rolling_tail(length, bright, seconds):
    """The shot coming back off the land: a few broken echoes over a darkening wash."""
    t = clock(length)
    n = len(t)
    out = noise(n, 90, near(bright, 0.12), 1.0) * np.exp(-t / seconds) * 0.55
    out += noise(n, 60, 420, 1.0) * np.exp(-t / (seconds * 1.35)) * 0.75
    at = near(0.045, 0.3)
    level = 1.0
    while at < length * 0.6:
        size = clock(0.09)
        put(out, noise(len(size), 120, bright * level, 1.0) * np.exp(-size / 0.022) * np.minimum(1, size / 0.004), at, level)
        at += rng.uniform(0.05, 0.13)
        level *= 0.66
    return out * np.minimum(1, t / 0.018)


def quiet_shot(spec, pitch):
    length, (low, high, last), (top, bottom, fade, level), crack, steel = spec
    t = clock(length)
    n = len(t)
    out = noise(n, low * near(pitch, 0.08), high * near(pitch, 0.08), 1.3) * np.exp(-t / near(last, 0.1)) * np.minimum(1, t / 0.0016) * 0.75
    out += noise(n, 200, 1100, 1.2) * np.exp(-t / (last * 2.1)) * 0.22
    out += level * 1.2 * drop(t, top * pitch, near(bottom * pitch, 0.03), 0.012, fade) * np.minimum(1, t / 0.0018)
    layer = eq(take("shot_suppressed", near(1.05 * pitch, 0.03), length), 90, 6500)
    out += layer / np.abs(layer).max() * 0.6
    out += crack * noise(n, 3000, 11000) * np.exp(-t / 0.003)
    out = np.tanh(out / np.abs(out).max() * 1.7)
    if steel:
        put(out, action(near(1.1 * pitch, 0.04)), near(0.034, 0.06), 0.20 * steel)
        put(out, action(near(0.9 * pitch, 0.04)), near(0.062, 0.06), 0.17 * steel)
    return out


def weapons():
    for kind, gun in GUNS.items():
        for title in takes("shot_" + kind, 4):
            save(title, shot(gun), -1.5, 0, 0.03, gun["body"])
        for title in takes("tail_" + kind, 3):
            save(title, rolling_tail(*gun["tail"]), -4.0, 0, 0.12, 13.0, True)
        pitch = 0.88 if kind == "magnum" else 1.0
        spec = QUIET.get(QUIET_LIKE.get(kind, kind))
        if spec is None:  # No can fits a revolver.
            continue
        for title in takes("quiet_" + kind, 3):
            save(title, quiet_shot(spec, pitch), -2.0, 0, 0.03, 14.5)
    # Trigger, sear, then the hammer or striker falling on nothing.
    for kind, pitch, weight, wait in (("light", 1.35, 0.35, 0.010), ("rifle", 1.0, 0.7, 0.014), ("heavy", 0.72, 1.0, 0.020)):
        for title in takes("dry_" + kind, 2):
            out = np.zeros(int(RATE * 0.16))
            put(out, action(1.7 * pitch), 0.0, 0.28)
            put(out, action(pitch), near(wait, 0.1), 1.0)
            t = clock(0.08)
            put(out, drop(t, 330 * pitch, 190 * pitch, 0.01, 0.014), wait, 0.55 * weight)
            click = take("dry_fire_click", near(pitch, 0.03), 0.12)
            put(out, click / np.abs(click).max(), wait, 0.6)
            save(title, out, -4.0, 1.3)


# Spent hulls. Brass has a recording of its own in ../sfx.

def hulls():
    for title in takes("shell_hull", 3):
        # Hollow plastic on the ground, and the faint tick of its brass head.
        t = clock(0.16)
        root = near(620, 0.07)
        out = ring(t, [(root, 0.9, 0.011), (root * 1.94, 0.5, 0.007), (root * 3.3, 0.2, 0.004)]) + noise(len(t), 700, 3600) * np.exp(-t / 0.0035) * 0.4
        tick = clock(0.05)
        put(out, ring(tick, [(near(3900, 0.04), 0.16, 0.009), (near(6100, 0.04), 0.09, 0.006)]), near(0.012, 0.3))
        save(title, out, -5.0, 1.1)


# What the player's own shots tell them

def feedback():
    for title in takes("mark_hit", 3):
        t = clock(0.06)
        out = noise(len(t), 2200, 9000) * np.exp(-t / 0.0022) * 0.5
        out += ring(t, [(near(1320, 0.03), 0.55, 0.010), (near(2350, 0.03), 0.25, 0.006), (near(430, 0.03), 0.5, 0.011)])
        save(title, out, -5.0, 1.2, 0.012)
    for title in takes("mark_headshot", 3):
        # A small hard plate: modes off the harmonic series, so it reads as steel and not as a note.
        t = clock(0.24)
        root = near(2420, 0.02)
        out = ring(t, [(root, 0.75, 0.050), (root * 1.483, 0.55, 0.036), (root * 2.137, 0.34, 0.022), (root * 2.91, 0.20, 0.012), (root * 0.387, 0.30, 0.016)])
        out *= np.minimum(1, t / 0.0004)
        out += noise(len(t), 1600, 11000) * np.exp(-t / 0.0028) * 0.55 + drop(t, 420, 210, 0.008, 0.013) * 0.5
        save(title, out, -4.0, 1.3)
    for title in takes("mark_armor", 3):
        t = clock(0.20)
        root = near(690, 0.05)
        out = ring(t, [(root, 0.8, 0.030), (root * 1.71, 0.65, 0.024), (root * 2.63, 0.45, 0.017), (root * 4.09, 0.28, 0.010)])
        out += noise(len(t), 900, 6500) * np.exp(-t / 0.005) * 0.55 + drop(t, 260, 130, 0.01, 0.022) * 0.8
        save(title, out, -4.5, 1.5)
    for title in takes("mark_crack", 3):
        # The plate gives way: a dry snap, then a bright split a moment later and bits falling.
        t = clock(0.30)
        out = noise(len(t), 1800, 12000) * np.exp(-t / 0.0024) * 0.9 + drop(t, 340, 150, 0.008, 0.024) * 0.8
        split = clock(0.22)
        root = near(1760, 0.03)
        glass = ring(split, [(root, 0.7, 0.040), (root * 1.53, 0.6, 0.032), (root * 2.31, 0.45, 0.022), (root * 3.47, 0.28, 0.013)])
        glass += noise(len(split), 3000, 13000) * np.exp(-split / 0.004) * 0.7 + grains(len(split), 3500, 11000, 16, 0.035) * 0.22
        put(out, glass * np.minimum(1, split / 0.0004), near(0.022, 0.1), 0.85)
        save(title, out, -4.0, 1.4)
    for title in takes("mark_kill", 2):
        t = clock(0.42)
        # A short low thump under it, felt more than heard.
        out = drop(t, 132, 58, 0.020, 0.060) * 0.75
        out += drop(t, 240, 118, 0.012, 0.030) * 0.8 + noise(len(t), 900, 5000) * np.exp(-t / 0.004) * 0.3
        for at, hz, level in ((0.028, 587.3, 0.42), (0.092, 880.0, 0.60)):
            tone = clock(0.32)
            put(out, ring(tone, [(hz, 1.0, 0.075), (hz * 2.0, 0.28, 0.040), (hz * 2.76, 0.16, 0.022), (hz * 5.4, 0.05, 0.010)]) * np.minimum(1, tone / 0.0015), at, level)
        save(title, out, -4.0, 1.1, 0.06)


def tone(hz, seconds, bright=0.35, strike=0.002):
    """A soft struck bar, the one voice every course cue is played on."""
    t = clock(seconds)
    fade = seconds * 0.26
    out = np.sin(2 * np.pi * hz * t) * np.exp(-t / fade)
    out += bright * np.sin(2 * np.pi * hz * 2 * t) * np.exp(-t / (fade * 0.6)) + bright * 0.45 * np.sin(2 * np.pi * hz * 3.93 * t) * np.exp(-t / (fade * 0.22))
    out += 0.18 * np.sin(2 * np.pi * hz * 1.003 * t) * np.exp(-t / fade)
    return out * np.minimum(1, t / strike)


def tune(length, notes, floor=0.0):
    """Notes are [seconds, frequency, length, loudness]. floor adds a low knock under the first."""
    out = np.zeros(int(RATE * length))
    for at, hz, seconds, level in notes:
        put(out, tone(hz, seconds), at, level)
    if floor:
        put(out, drop(clock(0.2), 190, 82, 0.02, 0.05), 0, floor)
    return out


def course():
    d4, a4, d5, e5, fs5, g5, a5, b5, d6, e6, fs6, a6 = 293.7, 440.0, 587.3, 659.3, 740.0, 784.0, 880.0, 987.8, 1174.7, 1318.5, 1480.0, 1760.0
    cues = {
        "course_count": tune(0.22, [(0, a4, 0.2, 1)]),
        "course_go": tune(0.50, [(0, a5, 0.45, 1), (0, d5, 0.45, 0.6), (0, d6, 0.3, 0.35)], 0.7),
        "course_gate": tune(0.34, [(0, d5, 0.2, 0.7), (0.055, a5, 0.28, 1)]),
        "course_ahead": tune(0.44, [(0, d5, 0.2, 0.7), (0.055, a5, 0.24, 0.9), (0.115, d6, 0.32, 1)]),
        "course_behind": tune(0.40, [(0, a4, 0.2, 0.9), (0.075, d4 * 1.189, 0.3, 1)]),
        "course_fault": tune(0.44, [(0, d4 * 1.06, 0.2, 0.9), (0.09, d4 * 0.84, 0.32, 1)], 0.9),
        "course_finish": tune(0.90, [(0, d5, 0.4, 0.8), (0.09, fs5, 0.4, 0.8), (0.18, a5, 0.7, 1)], 0.5),
        "course_expired": tune(0.90, [(0, a4, 0.4, 0.9), (0.16, d4 * 1.189, 0.4, 0.9), (0.32, d4, 0.55, 1)], 0.6),
        "medal_bronze": tune(1.10, [(0, d5, 0.4, 0.8), (0.10, g5, 0.45, 0.9), (0.22, b5, 0.85, 1), (0.22, d5, 0.8, 0.5)], 0.6),
        "medal_silver": tune(1.35, [(0, d5, 0.4, 0.8), (0.09, fs5, 0.4, 0.8), (0.18, a5, 0.5, 0.9), (0.30, d6, 1.0, 1), (0.30, fs5, 0.9, 0.5)], 0.7),
        "medal_gold": tune(1.75, [(0, d5, 0.4, 0.8), (0.08, fs5, 0.4, 0.8), (0.16, a5, 0.4, 0.85), (0.24, d6, 0.6, 0.9),
            (0.38, fs6, 1.3, 1), (0.38, a5, 1.2, 0.6), (0.38, d5, 1.2, 0.5), (0.52, a6, 0.8, 0.35)], 0.8),
    }
    for name, sound in cues.items():
        if not ONLY or name.startswith(ONLY):
            save(name, sound, -5.0, 0.9, 0.05)


# Feet

def step(surface, weight=1.0):
    """Heel, then the ball of the foot. weight above 1 is both feet landing."""
    heavy = weight > 1
    length = 0.42 if heavy else 0.30
    out = np.zeros(int(RATE * length))
    roll = near(0.040, 0.3) if not heavy else near(0.022, 0.3)
    for at, level in ((0.0, 1.0), (roll, 0.55 if not heavy else 0.8)):
        t = clock(0.22 if heavy else 0.16)
        n = len(t)
        low = near(1, 0.09) / weight ** 0.5
        if surface == "dirt":
            hit = drop(t, 170 * low, 82 * low, 0.010, 0.020 * weight) + noise(n, 150, 900) * np.exp(-t / 0.018) * 0.36
            hit += grains(n, 1400, 5200, 60, 0.030) * 0.20
        elif surface == "grass":
            hit = drop(t, 140 * low, 76 * low, 0.010, 0.018 * weight) * 0.6
            hit += noise(n, 1500, 7800, 1.2) * np.exp(-t / near(0.036, 0.2)) * np.minimum(1, t / 0.009) * 0.34 + grains(n, 2500, 9000, 40, 0.040) * 0.16
        elif surface == "concrete":
            hit = drop(t, 260 * low, 128 * low, 0.006, 0.012 * weight) * 0.85 + noise(n, 1300, 5200) * np.exp(-t / 0.0045) * 0.55
            hit += noise(n, 320, 1300) * np.exp(-t / 0.013) * 0.40 + grains(n, 3000, 9000, 26, 0.030) * 0.13
        elif surface == "gravel":
            # Small stones rolling over each other: many separate knocks, and little thud.
            hit = drop(t, 180 * low, 92 * low, 0.008, 0.014 * weight) * 0.55
            hit += grains(n, 900, 3400, 46, 0.034) * 0.62 + grains(n, 2600, 8200, 70, 0.042) * 0.34
        elif surface == "sand":
            # It gives way: a soft push with a dry hiss after it, and no edge at all.
            hit = drop(t, 112 * low, 66 * low, 0.014, 0.022 * weight) * 0.62
            hit += noise(n, 500, 3600, 1.0) * np.exp(-((t - 0.030) / near(0.026, 0.2)) ** 2) * 0.36
            hit += noise(n, 2400, 7000, 1.2) * np.exp(-((t - 0.052) / 0.034) ** 2) * 0.10
        elif surface == "snow":
            # The crust breaks, then the snow under it is packed: a creak made of small cracks.
            hit = drop(t, 124 * low, 70 * low, 0.012, 0.020 * weight) * 0.45
            press = np.exp(-((t - 0.048) / near(0.034, 0.15)) ** 2)
            hit += noise(n, 700, 3000, 1.6) * press * (1 + 0.8 * wander(n, 170)) * 0.42 + grains(n, 1300, 4600, 80, 0.045) * 0.30
        elif surface == "water":
            hit = drop(t, 150 * low, 84 * low, 0.012, 0.020 * weight) * 0.40
            hit += noise(n, 420, 4200, 1.0) * np.exp(-((t - 0.028) / near(0.030, 0.2)) ** 2) * 0.55
            hit += drips(n, 9, 0.055) * 0.50
        elif surface == "metal":
            root = near(212, 0.06) / weight ** 0.4
            hit = drop(t, 240 * low, 110 * low, 0.008, 0.016) * 0.6 + noise(n, 1500, 6500) * np.exp(-t / 0.004) * 0.38
            hit += ring(t, [(root, 0.50, 0.055), (root * 2.32, 0.42, 0.045), (root * 3.87, 0.30, 0.032), (root * 6.4, 0.20, 0.020), (root * 10.7, 0.11, 0.011)]) * 0.8
        else:
            root = near(168, 0.07) / weight ** 0.4
            hit = ring(t, [(root, 0.95, 0.026), (root * 2.05, 0.52, 0.018), (root * 3.4, 0.26, 0.011)]) + noise(n, 700, 3000) * np.exp(-t / 0.0055) * 0.38
        put(out, hit * np.minimum(1, t / 0.0012), at, near(level, 0.15))
    if surface not in ("concrete", "gravel", "sand", "snow", "water"):  # These have no recording.
        layer = take("step_" + surface, near(1.0, 0.09) / weight ** 0.35, length)
        put(out, eq(layer, 60) / np.abs(layer).max(), 0, 0.85)
    if heavy:
        thud = take("jump_land", near(1.0, 0.05), length)
        put(out, thud / np.abs(thud).max(), 0, 0.9)
    return out


def grains(count, low, high, many, spread):
    """Grit: many tiny knocks scattered over a moment."""
    gate = np.zeros(count)
    for at in rng.exponential(spread, many):
        start = int(RATE * at)
        if start < count:
            size = min(count - start, int(RATE * 0.004))
            gate[start:start + size] += np.exp(-np.arange(size) / (RATE * 0.0008)) * rng.uniform(0.3, 1.0)
    return noise(count, low, high) * gate


def drips(count, many, spread):
    """Drops landing in water: each a short tone that climbs as its bubble closes."""
    out = np.zeros(count)
    for at in rng.exponential(spread, many):
        size = clock(0.045)
        hz = rng.uniform(620, 1900)
        drip = np.sin(2 * np.pi * (hz * size + hz * 5.5 * size ** 2)) * np.exp(-size / rng.uniform(0.006, 0.013)) * np.minimum(1, size / 0.001)
        put(out, drip, at, rng.uniform(0.2, 0.7))
    return out


def feet():
    for surface in ("dirt", "grass", "concrete", "metal", "wood", "gravel", "sand", "snow", "water"):
        for title in takes("step_" + surface, 5):
            save(title, step(surface), -4.0, 0, 0.05, 15.0)
        for title in takes("land_" + surface, 2):
            save(title, step(surface, 1.9), -3.0, 0, 0.08, 14.5)
    for title in takes("jump", 2):
        # Cloth and a push off the toes.
        t = clock(0.24)
        out = noise(len(t), 350, 2600, 1.2) * np.exp(-((t - 0.07) / 0.045) ** 2) * 0.4 + drop(t, 150, 88, 0.012, 0.022) * 0.7
        out += grains(len(t), 1500, 5000, 26, 0.03) * 0.15
        save(title, out, -5.0, 0, 0.06)


# The dead

VOWELS = {"uh": (560, 1080, 2350), "oh": (430, 820, 2300), "ah": (690, 1180, 2500), "er": (470, 1290, 1720)}


def throat(length, pitch, rough, path, breath, strain=1.0):
    """A ruined voice. pitch is a curve in Hz, rough how unevenly the folds beat, and path the
    vowels the mouth moves through. Slow, uneven beats are the rattle in a real vocal fry."""
    count = int(RATE * length)
    curve = np.interp(np.linspace(0, 1, count), np.linspace(0, 1, len(pitch)), pitch)
    # Smooth wandering on top of the curve, as no throat holds a note.
    curve = curve * (1 + 0.05 * wander(count, 5) + 0.03 * wander(count, 13))
    beats = np.zeros(count)
    at = 0.0
    turn = 0
    while at < count - 1:
        i = int(at)
        turn += 1
        beats[i] = (1.0 if turn % 2 else 1.0 - 0.55 * rough) * (1 + rng.uniform(-0.4, 0.4) * rough)
        at += RATE / curve[i] * (1 + rng.uniform(-0.22, 0.22) * rough)
    # The folds snap shut and open slowly.
    t = clock(0.012)
    beats = np.convolve(beats, np.exp(-t / 0.0016) - np.exp(-t / 0.0005), "full")[:count]
    flutter = np.convolve(np.abs(beats), np.ones(220) / 220, "full")[:count]
    air = noise(count, 400, 5200, 1.0) * (0.35 + flutter / max(flutter.max(), 1e-9)) * breath
    source = beats / beats.std() + air
    out = np.zeros(count)
    stops = np.linspace(0, 1, len(path))
    place = np.linspace(0, 1, count)
    size = clock(0.05)
    for k, vowel in enumerate(path):
        weight = np.interp(place, stops, np.eye(len(path))[k]) if len(path) > 1 else 1.0
        shape = sum(level * np.sin(2 * np.pi * near(hz, 0.03) * size) * np.exp(-size * np.pi * wide)
            for hz, level, wide in zip(VOWELS[vowel], (1.0, 0.6, 0.28), (95, 130, 210)))
        size2 = count + len(size)
        out += np.fft.irfft(np.fft.rfft(source, size2) * np.fft.rfft(shape, size2), size2)[:count] * weight
    chest = np.fft.irfft(np.fft.rfft(beats, count) / (1 + (np.fft.rfftfreq(count, 1 / RATE) / 190) ** 4), count)
    out = out / out.std() + 0.5 * chest / chest.std()
    return np.tanh(out * 0.55 * strain)


def wander(count, hz):
    slow = noise(max(count, RATE), 0.3, hz, 2.0)[:count]
    return slow / max(np.abs(slow).max(), 1e-9)


def swell(count, rise, fall):
    place = np.linspace(0, 1, count)
    return np.minimum(1, place / rise) ** 1.3 * np.minimum(1, (1 - place) / fall) ** 1.5


def voice(title, spec, layer, speed, level, peak=-3.0, rise=0.12, fall=0.45):
    length = spec[0]
    made = throat(*spec) * swell(int(RATE * length), rise, fall)
    body = take(layer, speed, length)
    body = eq(body, 70, 3800) * swell(len(body), 0.04, 0.35)
    # Damp and dull, as from a chest full of fluid; nothing here should sparkle.
    save(title, eq(made / np.abs(made).max() + level * body / np.abs(body).max(), 60, 4200), peak, 1.4, 0.06, None, True)


def dead():
    groans = [([74, 88, 70, 58], ["uh", "oh"], 0.80, 1.7), ([62, 66, 78, 60], ["er", "uh", "oh"], 0.88, 1.5),
        ([92, 84, 72, 64], ["oh", "uh"], 0.74, 1.6), ([58, 72, 64, 52], ["uh", "er"], 0.94, 1.35), ([80, 70, 82, 62], ["oh", "er", "oh"], 0.68, 1.9)]
    for title, (pitch, path, speed, length) in zip(takes("zombie_groan", 5), groans):
        voice(title, (length, pitch, 0.85, path, 0.75), "zombie_groan", speed, 0.75, -3.0, 0.18, 0.5)
    alerts = [([95, 150, 168, 110], ["uh", "ah", "er"], 0.72), ([120, 176, 150, 92], ["er", "ah", "uh"], 0.80), ([88, 132, 142, 96], ["oh", "ah", "oh"], 0.64)]
    for title, (pitch, path, speed) in zip(takes("zombie_aggro", 3), alerts):
        voice(title, (1.15, pitch, 0.7, path, 0.8, 1.5), "zombie_aggro", speed, 0.6, -3.0, 0.07, 0.4)
    ends = [([130, 104, 74, 46], ["ah", "uh", "oh"], 0.78), ([108, 96, 62, 42], ["er", "uh", "uh"], 0.86), ([146, 98, 70, 50], ["ah", "er", "oh"], 0.70)]
    for title, (pitch, path, speed) in zip(takes("zombie_death", 3), ends):
        voice(title, (1.25, pitch, 0.9, path, 0.9, 1.2), "zombie_death", speed, 0.6, -3.0, 0.03, 0.7)
    pains = [([150, 120, 84], ["ah", "uh"]), ([118, 132, 80], ["er", "uh"]), ([170, 118, 90], ["ah", "oh"]), ([104, 96, 70], ["uh", "oh"])]
    for title, (pitch, path) in zip(takes("zombie_hurt", 4), pains):
        made = throat(0.40, pitch, 0.75, path, 0.7, 1.4) * swell(int(RATE * 0.40), 0.05, 0.65)
        save(title, eq(made, 70, 3600), -4.0, 1.2, 0.05, None, True)
    # The howl climbs, holds with a break in it, and sinks. It is long and low enough to be a body's own.
    howls = [([140, 235, 292, 300, 282, 190, 120], 0.70), ([125, 215, 262, 278, 270, 205, 110], 0.62)]
    for title, (pitch, speed) in zip(takes("zombie_howl", 2), howls):
        voice(title, (2.4, pitch, 0.32, ["uh", "oh", "ah", "oh", "uh"], 0.55, 1.5), "zombie_howl", speed, 0.45, -2.5, 0.14, 0.4)
    for title in takes("zombie_shuffle", 5):
        # One foot dragged, then set down.
        t = clock(0.34)
        n = len(t)
        out = noise(n, 300, near(2300, 0.2), 1.0) * np.exp(-((t - 0.09) / near(0.055, 0.2)) ** 2) * 0.26 * (1 + 0.6 * wander(n, 60))
        out += grains(n, 1200, 4800, 60, 0.07) * 0.16
        put(out, drop(clock(0.16), 135, near(74, 0.08), 0.012, 0.024), near(0.13, 0.12), 0.9)
        save(title, out, -5.0, 0, 0.06, 13.5, True)
    for title in takes("zombie_scrape", 5):
        # The same dragged foot on something hard: a sole rasping over grit, then its heel.
        t = clock(0.34)
        n = len(t)
        out = noise(n, 1100, near(5200, 0.15), 1.0) * np.exp(-((t - 0.085) / near(0.050, 0.2)) ** 2) * 0.24 * (1 + 0.7 * wander(n, 110))
        out += grains(n, 2200, 8000, 80, 0.07) * 0.17
        put(out, drop(clock(0.10), 270, near(130, 0.08), 0.006, 0.013) + noise(int(RATE * 0.10), 1200, 5000) * np.exp(-clock(0.10) / 0.005) * 0.4, near(0.14, 0.12), 0.8)
        save(title, out, -5.0, 0, 0.06, 14.5, True)
    # Standing about: air dragged through a wet chest, with the voice only just catching in it.
    breaths = [([66, 60, 54], ["uh", "er"]), ([58, 62, 52], ["er", "uh"]), ([72, 64, 56], ["oh", "uh"]), ([54, 58, 50], ["uh", "oh"])]
    for title, (pitch, path) in zip(takes("zombie_idle", 4), breaths):
        made = throat(1.35, pitch, 1.0, path, 1.7, 0.8) * swell(int(RATE * 1.35), 0.30, 0.55)
        n = len(made)
        made += eq(noise(n, 350, 2200, 1.0) * (0.6 + 0.4 * wander(n, 22)), 0, 3000) * swell(n, 0.35, 0.5) * 0.35
        save(title, eq(made, 70, 3200), -6.0, 1.0, 0.08, None, True)
    for title in takes("zombie_sleep", 3):
        # In through the nose, a stop, and out again. Slow, and nearly all air.
        n = int(RATE * 2.3)
        t = clock(2.3)
        out = noise(n, 420, near(1500, 0.1), 1.2) * np.exp(-((t - 0.50) / 0.26) ** 2) * (0.7 + 0.3 * wander(n, 26))
        out += noise(n, 220, near(900, 0.1), 1.2) * np.exp(-((t - 1.45) / 0.36) ** 2) * 0.9
        rattle = throat(0.8, [46, 50, 42], 1.0, ["uh", "er"], 0.6, 0.7) * swell(int(RATE * 0.8), 0.4, 0.5)
        put(out, rattle, 1.08, 0.55)
        save(title, eq(out, 60, 2400), -7.0, 0.8, 0.12, None, True)
    # Feeding: wet, close to the ground, and nothing like a cartoon's crunch. Cloth and flesh give,
    # it swallows, and a breath goes in through a full mouth.
    for title in takes("zombie_eat", 5):
        length = near(1.15, 0.1)
        n = int(RATE * length)
        out = np.zeros(n)
        at = 0.04
        while at < length - 0.32:
            t = clock(near(0.17, 0.2))
            pull = noise(len(t), 260, near(1500, 0.2), 1.2) * np.maximum(0, np.sin(np.pi * t / t[-1])) ** 1.5 * (0.5 + 0.5 * np.abs(wander(len(t), 75)))
            pull += grains(len(t), 500, 2400, 26, 0.09) * 0.14
            put(out, pull, at, near(0.8, 0.3))
            put(out, drop(clock(0.07), near(240, 0.15), near(110, 0.1), 0.010, 0.016), at + near(0.13, 0.15), near(0.28, 0.3))
            at += near(0.29, 0.25)
        gasp = noise(int(RATE * 0.30), 380, near(1300, 0.15), 1.0) * swell(int(RATE * 0.30), 0.35, 0.5) * 0.35
        put(out, gasp, length - 0.32, 0.8)
        save(title, eq(out, 90, 2900), -7.0, 0.8, 0.06, None, True)
    # The effort of a swing: short, open and hard, so an arm on its way is heard from behind.
    swings = [([150, 205, 120], ["ah", "uh"]), ([128, 182, 108], ["er", "ah"]), ([164, 190, 112], ["ah", "oh"])]
    for title, (pitch, path) in zip(takes("zombie_lunge", 3), swings):
        made = throat(0.52, pitch, 0.6, path, 0.9, 1.7) * swell(int(RATE * 0.52), 0.06, 0.6)
        n = len(made)
        cloth = noise(n, 500, 3200, 1.2) * np.exp(-((clock(0.52)[:n] - 0.20) / 0.07) ** 2) * 0.35
        save(title, eq(made + cloth, 80, 4200), -3.0, 1.3, 0.06, None, True)
    for title in takes("impact_flesh", 4):
        t = clock(0.26)
        n = len(t)
        out = drop(t, near(205, 0.08), near(82, 0.06), 0.012, 0.030) + noise(n, 380, near(2100, 0.15), 1.2) * np.exp(-t / 0.013) * 0.50
        out += noise(n, 900, 3800) * np.exp(-((t - 0.026) / 0.012) ** 2) * 0.13
        layer = take("impact_flesh", near(1.05, 0.10), 0.26)
        put(out, eq(layer, 55) / np.abs(layer).max(), 0, 0.6)
        save(title, out, -3.0, 0, 0.06, 14.5)
    for title in takes("impact_headshot", 3):
        t = clock(0.30)
        n = len(t)
        out = noise(n, 1100, 5800) * np.exp(-t / 0.0045) * 0.60 + drop(t, near(330, 0.06), 120, 0.009, 0.022)
        out += grains(n, 900, 4200, 34, 0.020) * 0.30 + noise(n, 300, 1700) * np.exp(-t / 0.028) * 0.24
        layer = take("impact_headshot", near(1.0, 0.08), 0.30)
        put(out, eq(layer, 55) / np.abs(layer).max(), 0, 0.6)
        save(title, out, -3.0, 0, 0.06, 14.5)


# The country around

def endless(name, sound, loudness):
    """A loop. Noise made whole from its spectrum meets its own start, so nothing here may cut it."""
    if ONLY and not name.startswith(ONLY):
        return
    sound = sound - sound.mean()
    freqs = np.fft.rfftfreq(len(sound), 1 / RATE)
    spectrum = np.fft.rfft(sound) / (1 + (freqs / 9000) ** 12)
    sound = np.fft.irfft(spectrum, len(sound))[::2]
    sound *= 10 ** (loudness / 20) / np.sqrt(np.mean(sound ** 2))
    with wave.open(str(HERE / (name + ".wav")), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE // 2)
        out.writeframes(np.round(np.clip(sound, -0.97, 0.97) * 32767).astype("<i2").tobytes())


def around(count, waves, least=0.0):
    """A slow swell that meets its own start: [times round, share] for each wave."""
    place = np.arange(count) / count * 2 * np.pi
    made = sum(level * np.sin(turns * place + rng.random() * 6.28) for turns, level in waves)
    return least + (1 - least) * (made - made.min()) / (made.max() - made.min())


def country():
    global rng
    rng = np.random.default_rng(zlib.crc32(b"air"))
    n = RATE * 11
    # Wind that rises and sinks: a low body, and a thinner edge that only the strong part has.
    push = around(n, ((2, 1.0), (3, 0.7), (7, 0.35)), 0.25)
    endless("air_wind", noise(n, 70, 420, 1.0) * push + noise(n, 380, 1300, 1.3) * push ** 2.2 * 0.42, -20.0)
    # Field crickets: each its own pitch, its own beat and its own place in the loop.
    night = np.zeros(n)
    for _ in range(9):
        hz = rng.uniform(3900, 4900)
        chirps = int(rng.integers(13, 24))
        far = rng.uniform(0.15, 1.0)
        first = rng.random()
        for k in range(chirps):
            if rng.random() < 0.10:
                continue
            for pulse in range(3):
                size = clock(0.017)
                note = np.sin(2 * np.pi * hz * size) * np.sin(np.pi * size / size[-1]) ** 1.5
                at = int(((first + k) / chirps * 11 + pulse * 0.030 + rng.uniform(0, 0.012)) * RATE)
                night[(at + np.arange(len(note))) % n] += note * far * (0.6, 0.85, 1.0)[pulse]
    endless("air_night", night / night.std() + noise(n, 2600, 6200, 1.5) * around(n, ((2, 1.0), (5, 0.5)), 0.6) * 0.22, -23.0)

    def whistle(notes, length):
        """Birdsong: [start, seconds, from Hz, to Hz, loudness, trill in Hz, how wide]."""
        out = np.zeros(int(RATE * length))
        for at, seconds, a, b, level, trill, wide in notes:
            t = clock(seconds)
            hz = a + (b - a) * (t / seconds) + wide * np.sin(2 * np.pi * trill * t)
            turn = 2 * np.pi * np.cumsum(hz) / RATE
            put(out, (np.sin(turn) + 0.10 * np.sin(2 * turn)) * np.sin(np.pi * np.minimum(t / seconds, 1)) ** 0.7, at, level)
        return out

    def outside(sound, late, level):
        """What comes back off trees and slopes."""
        out = sound.copy()
        for _ in range(7):
            put(out, eq(sound, 0, 3200), rng.uniform(late * 0.3, late), level * rng.uniform(0.3, 1.0))
        return out

    songs = {
        # A clear falling pair, a slow sweet whistle, a trill, a climbing run, and one flat scolding note.
        1: [(0.00, 0.30, 3950, 3850, 1.0, 0, 0), (0.42, 0.42, 3300, 3230, 0.9, 0, 0)],
        2: [(0.00, 0.34, 4300, 4250, 0.8, 0, 0), (0.44, 0.30, 3600, 3620, 1.0, 0, 0), (0.80, 0.13, 3650, 3500, 0.7, 0, 0), (0.97, 0.13, 3650, 3500, 0.6, 0, 0)],
        3: [(0.05 + k * 0.074, 0.058, 4700, 3900, 0.5 + 0.03 * k, 0, 0) for k in range(14)],
        4: [(0.00, 0.12, 2700, 3200, 0.8, 0, 0), (0.17, 0.12, 3000, 3700, 0.9, 0, 0), (0.33, 0.24, 3500, 4600, 1.0, 38, 160), (0.62, 0.16, 4200, 3300, 0.6, 0, 0)],
        5: [(0.00, 0.10, 2500, 2350, 1.0, 95, 420), (0.18, 0.10, 2500, 2350, 0.9, 95, 420), (0.36, 0.13, 2450, 2250, 0.8, 95, 420)],
    }
    for title in takes("bird", 5):
        save(title, outside(whistle(songs[int(title[-1])], 1.5), 0.16, 0.16), -6.0, 0, 0.12, None, True)
    # Great horned owl: low, soft and nearly pure, in its own rhythm.
    for title, hoots in zip(takes("owl", 2), (((0.0, 0.20), (0.36, 0.13), (0.56, 0.40), (1.28, 0.36), (1.90, 0.36)), ((0.0, 0.34), (0.62, 0.34), (1.30, 0.44)))):
        out = np.zeros(int(RATE * 2.9))
        base = near(318, 0.06)
        for at, seconds in hoots:
            t = clock(seconds)
            turn = 2 * np.pi * np.cumsum(base * (1 + 0.05 * np.sin(np.pi * t / seconds))) / RATE
            call = np.sin(turn) + 0.16 * np.sin(2 * turn) + noise(len(t), 250, 700) * 0.05
            put(out, call * np.sin(np.pi * t / seconds) ** 0.8, at, 1.0)
        save(title, outside(out, 0.30, 0.20), -6.0, 0, 0.2, None, True)
    # Coyotes a long way off: one long climbing howl, and the yips of the others under it.
    for title in takes("coyote", 2):
        length = 3.6
        out = np.zeros(int(RATE * length))
        for voice_at in range(3):
            seconds = near(1.5, 0.15) if voice_at else 2.1
            t = clock(seconds)
            place = t / seconds
            top = near(980, 0.12)
            hz = np.interp(place, [0, 0.12, 0.3, 0.75, 1], [top * 0.55, top * 0.92, top, top * 0.95, top * 0.6]) * (1 + 0.012 * np.sin(2 * np.pi * 6.1 * t))
            turn = 2 * np.pi * np.cumsum(hz) / RATE
            call = np.sin(turn) + 0.35 * np.sin(2 * turn) + 0.14 * np.sin(3 * turn)
            put(out, call * np.minimum(1, place / 0.1) * np.minimum(1, (1 - place) / 0.3), voice_at * near(0.55, 0.2), 1.0 / (1 + voice_at))
        for _ in range(9):
            t = clock(near(0.13, 0.2))
            top = rng.uniform(900, 1500)
            turn = 2 * np.pi * np.cumsum(np.linspace(top, top * 0.55, len(t))) / RATE
            put(out, (np.sin(turn) + 0.4 * np.sin(2 * turn)) * np.sin(np.pi * t / t[-1]), rng.uniform(1.4, 3.1), rng.uniform(0.15, 0.4))
        save(title, eq(outside(out, 0.45, 0.30), 200, 2600), -6.0, 0, 0.3, None, True)
    # Gunfire over the hills. Distance leaves the thump and the roll, and takes the crack.
    beats = {1: [0.0], 2: [0.0, 0.62], 3: [0.0, 0.105, 0.21, 0.318], 4: [0.0, 0.10, 0.205, 0.80, 0.905, 1.0], 5: [0.0, 0.48, 0.86, 1.40]}
    for title in takes("far_shots", 5):
        length = 3.4
        out = np.zeros(int(RATE * length))
        for at in beats[int(title[-1])]:
            at *= near(1, 0.03)
            t = clock(0.30)
            put(out, drop(t, near(170, 0.06), 70, 0.018, 0.045) + noise(len(t), 180, 1100, 1.0) * np.exp(-t / 0.026) * 0.8, at, near(1, 0.12))
            roll = clock(1.7)
            wash = noise(len(roll), 90, 620, 1.0) * np.exp(-roll / 0.42) * np.minimum(1, roll / 0.07) * 0.30
            for _ in range(5):
                bump = clock(0.30)
                put(wash, noise(len(bump), 110, 700, 1.0) * np.exp(-((bump - 0.10) / 0.045) ** 2), rng.uniform(0.12, 1.1), rng.uniform(0.05, 0.22))
            put(out, wash, at, 1.0)
        save(title, eq(out, 60, 1500), -3.0, 1.2, 0.4, None, True)


def crowd():
    """Many of the dead a long way off: voices run together, and feet that never quite fall together."""
    global rng
    rng = np.random.default_rng(zlib.crc32(b"horde"))
    n = RATE * 14
    voices = np.zeros(n)
    for _ in range(64):
        low = rng.uniform(56, 98)
        length = rng.uniform(1.4, 2.6)
        path = [["uh", "oh"], ["er", "uh", "oh"], ["oh", "uh"], ["uh", "er"]][int(rng.integers(4))]
        made = throat(length, [low, low * near(1.18, 0.1), low * 0.95, low * 0.8], 0.85, path, 0.7)
        made = made / np.abs(made).max() * swell(len(made), 0.3, 0.5) * rng.uniform(0.25, 1.0)
        np.add.at(voices, (int(rng.integers(n)) + np.arange(len(made))) % n, made)
    feet = np.zeros(n)
    for _ in range(620):
        size = clock(0.16)
        step = noise(len(size), 180, 1100, 1.0) * np.exp(-((size - 0.05) / 0.028) ** 2) * rng.uniform(0.2, 1.0)
        np.add.at(feet, (int(rng.integers(n)) + np.arange(len(size))) % n, step)
    out = voices / voices.std() + 0.45 * feet / feet.std() + 0.18 * noise(n, 90, 500, 1.0)
    # Air takes the top off everything that comes from this far.
    freqs = np.fft.rfftfreq(n, 1 / RATE)
    out = np.fft.irfft(np.fft.rfft(out) / (1 + (freqs / 950) ** 3) / (1 + (70 / np.maximum(freqs, 1)) ** 4), n)
    endless("horde_far", out, -19.0)


if __name__ == "__main__":
    weapons()
    hulls()
    feedback()
    course()
    feet()
    dead()
    country()
    crowd()
