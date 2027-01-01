"""Makes every sound in this folder: python3 make_world.py [name prefix ...]

What things in the world sound like when they are struck, opened, broken, started or dropped. A
struck thing is the many uneven tones of its own body, set off by a contact, and then what it does
next: it settles, rattles or falls. The tools are those of ../soundscape/make_soundscape.py, and
the recordings it layers are in ../sfx. Needs only numpy. The same script writes the same files.
"""
import sys
import zlib
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "soundscape"))
import make_soundscape as S  # noqa: E402

S.HERE = HERE
RATE = S.RATE
from make_soundscape import (clock, noise, eq, take, put, ring, drop, near, takes, grains,  # noqa: E402
    drips, wander, swell, throat, endless, around)


def dice():
    return S.rng


# How loud each is by ear, in dB under full scale over its loudest moment, so that a volume in the game means
# the same whichever sound it is given to.
LEVELS = {
    "door_open": -21, "door_shut": -19, "door_bash": -17, "door_burst": -14, "glass": -13, "bulb": -16, "splinter": -14, "knock": -20, "locker": -19,
    "toolbox": -18, "dumpster": -17, "flap": -24, "switch": -21, "crate_open": -18, "crate_close": -20, "got_ammo": -20, "got_armor": -20, "got_med": -20,
    "got_weapon": -19, "pickup": -20, "put_down": -20, "cash_drawer": -19, "cash": -21, "deny": -24, "safe": -20, "rummage": -21,
    "hammer": -18, "plank": -16, "steel": -16, "arm": -19, "breach": -10, "boom": -10, "bang": -10, "rope": -21, "zap": -13, "arc": -15, "lever": -19,
    "breaker": -16, "relay_on": -17, "relay_off": -17, "trip": -13, "power_up": -19, "mend": -19, "latch": -19, "pump": -17, "glug": -22, "pour": -23,
    "hiss": -18, "hatch": -19, "bolt": -18, "vault": -15, "klaxon": -15, "fog_horn": -11, "siren": -15, "far_alarm": -16, "crank": -19, "engine_start": -17,
    "engine_stop": -19, "forge_pour": -20, "forge_strike": -16, "gate_slide": -18, "weld": -18, "repair": -19, "wrench": -23,
    "sputter": -20, "trunk": -20, "tire_pop": -15, "rim": -20, "hook": -19, "reel": -24, "grapple_launch": -16, "grapple_bite": -16, "grapple_release": -20, "cable_snap": -14, "car_crunch": -14, "tick": -22, "wind_up": -23,
    "ratchet": -21, "kick_whoosh": -24, "kick_thud": -18, "smash_flesh": -14.5, "smash_wood": -14.5, "smash_metal": -14.5, "clang": -16, "plate_ring": -13, "plate_ding": -13, "gust": -22, "ready": -27,
    "wall_slam": -17, "crunch": -16, "heavy_thud": -17, "limb_off": -15, "limb_lands": -21, "body_fall": -20, "body_fall_hard": -19, "slam": -13,
    "stomp": -19, "takedown": -18, "tear": -17, "build": -18, "unroll": -21, "ignite": -17, "prone": -25, "crawl": -29, "rock": -19, "can": -15.5,
    "clink": -17.5, "pin": -20, "stick": -22, "click": -22, "plant": -20, "snap": -15, "flare_pop": -14, "bite": -20, "drink": -22, "cook": -22,
    "wrap": -21, "pills": -22, "tape": -20, "injector": -20, "heartbeat": -19, "smoke_pop": -16, "wrap_done": -21, "slide": -19, "dive": -22, "dive_land": -18, "grab_ledge": -21, "haul_up": -23, "rung": -20, "canopy": -17,
    "collapse": -20, "release": -19, "hit_metal": -15, "hit_wood": -19, "hit_concrete": -17.5, "hit_asphalt": -17.5, "hit_dirt": -21, "hit_grass": -22,
    "hit_glass": -14, "hit_drywall": -20, "hit_flesh": -20, "ricochet": -15, "brass_hard": -17, "brass_soft": -25, "hull_soft": -26,
    "radio_talk": -17, "shout": -14, "search": -20, "call_in": -22, "call_out": -22, "call_bad": -21, "call_good": -21, "beep": -20, "alarm_beep": -17,
    "wave": -19, "pod_door": -20, "pod_pass": -16, "pod_ride": -22, "grate": -16, "shut_iron": -15,
    "gunsmith_snap": -17, "impact_steel": -16, "melee_swing_light": -18, "melee_swing_heavy": -17, "melee_hit_blade": -16, "melee_hit_wood_bat": -16,
    "melee_hit_metal_crowbar": -16, "melee_hit_axe_chop": -16, "armor_kevlar": -18, "armor_helmet": -16, "armor_break": -17,
    "animal_bark": -13, "animal_growl": -17, "animal_whine": -19, "animal_pant": -22, "animal_howl": -15, "animal_bay": -14, "animal_snarl": -14,
    "animal_snort": -17, "animal_huff": -17, "animal_roar": -11, "animal_grunt": -17, "animal_squeal": -14, "animal_caw": -16, "animal_flap": -21,
    "animal_paws_hard": -27, "animal_paws_soft": -30,
}


def by_ear(sound):
    """The loudest 60 ms as an ear weighs it, in dB."""
    hz = np.maximum(np.fft.rfftfreq(len(sound), 1 / RATE), 1)
    weight = 1.259 * 12194 ** 2 * hz ** 4 / ((hz ** 2 + 20.6 ** 2) * np.sqrt((hz ** 2 + 107.7 ** 2) * (hz ** 2 + 737.9 ** 2)) * (hz ** 2 + 12194 ** 2))
    heard = np.fft.irfft(np.fft.rfft(sound) * weight, len(sound)) ** 2
    size = min(int(RATE * 0.06), len(sound))
    total = np.concatenate([[0], np.cumsum(heard)])
    return 10 * np.log10(max((total[size:] - total[:-size]).max() / size, 1e-12))


def save(name, sound, peak=-3.0, drive=0.0, fade=0.02, body=None, dull=False, level=None):
    """As over there, but without the silence at the end, with half the samples wherever nothing is lost by it, and
    as loud as LEVELS has it."""
    loud = np.abs(sound) > np.abs(sound).max() * 0.0012
    sound = sound[:min(len(sound), len(sound) - int(np.argmax(loud[::-1])) + int(RATE * fade))]
    power = np.abs(np.fft.rfft(sound)) ** 2
    dull = dull or power[np.fft.rfftfreq(len(sound), 1 / RATE) > 9500].sum() < power.sum() * 0.008
    fade = min(fade, len(sound) / RATE * 0.4)
    level = LEVELS.get(name.rstrip("0123456789").rstrip("_"), level)
    if level is not None:
        if body is not None:
            sound = S.rounded(sound, 1.0 if body > 14 else 1.8)
        sound = eq(sound, 28)
        for _ in range(40):
            peak = level - by_ear(sound) + 20 * np.log10(np.abs(sound).max())
            if peak <= -1.0:
                break
            sound = S.rounded(sound, 1.25)
        peak = min(peak, -1.0)
        body = None
    S.save(name, sound, peak, drive, fade, body, dull)


# Tools

def through(sound, body):
    """What is heard of a sound when it shakes a body: the one filtered by the ring of the other."""
    size = len(sound) + len(body)
    return np.fft.irfft(np.fft.rfft(sound, size) * np.fft.rfft(body, size), size)[:len(sound)]


# What a thing is made of: how its tones are spaced, how fast they fade, how fast the high ones fade
# before the low ones, how much of it is bright.
STUFF = {
    #            tones  spacing  fade   high fade  bright
    "sheet":    (34,    0.62,    0.110, 0.55,      0.15),
    "plate":    (22,    1.10,    0.260, 0.45,      0.35),
    "bar":      (9,     2.40,    0.200, 0.35,      0.30),
    "steel":    (14,    1.60,    0.060, 0.40,      0.20),
    "wood":     (14,    0.95,    0.030, 0.70,      0.75),
    "board":    (18,    0.70,    0.045, 0.80,      0.95),
    "glass":    (12,    1.30,    0.070, 0.25,      0.05),
    "plastic":  (12,    0.90,    0.014, 0.60,      0.60),
    "stone":    (10,    0.80,    0.007, 0.50,      0.40),
}


def body(kind, root, seconds, fade=1.0):
    """The ring of a thing of that stuff whose lowest tone is root."""
    many, gap, last, high, tilt = STUFF[kind]
    t = clock(seconds)
    out = np.zeros(len(t))
    for i in range(many):
        hz = root * (1 + i * gap * dice().uniform(0.75, 1.25))
        if hz > 15000:
            break
        level = dice().uniform(0.35, 1.0) * (root / hz) ** tilt
        long = last * fade * (root / hz) ** high * dice().uniform(0.7, 1.3)
        out += level * np.sin(2 * np.pi * hz * t + dice().random() * 6.28) * np.exp(-t / long)
    return out / np.abs(out).max()


def struck(kind, root, seconds, hard=3000, thud=0.0, fade=1.0, tick=0.4):
    """One blow. hard is how sharp the contact is, in Hz; thud what the ground under it gives."""
    t = clock(seconds)
    n = len(t)
    push = noise(n, 60, hard, 1.0) * np.exp(-t / (1.6 / hard)) * np.minimum(1, t / 0.0002)
    out = through(push, body(kind, root, seconds, fade))
    out /= np.abs(out).max()
    out += tick * noise(n, hard * 0.5, min(hard * 4, 15000)) * np.exp(-t / 0.0022) * 0.4
    if thud:
        out += thud * drop(t, near(150, 0.1), near(68, 0.1), 0.012, 0.035)
    return out


def rattle(kind, root, seconds, hits, first=0.0, every=0.05, less=0.72, hard=3500, spread=0.35):
    """The same loose thing knocking several times, each time a little less."""
    out = np.zeros(int(RATE * seconds))
    at, level = first, 1.0
    for _ in range(hits):
        put(out, struck(kind, near(root, 0.05), min(0.5, seconds), near(hard, 0.2)), at, level * near(1, 0.25))
        at += every * near(1, spread)
        every *= 0.86
        level *= less
    return out


def creak(seconds, pitch, root, kind="wood", rough=0.35, bright=2600):
    """Something that sticks and slips: single pulls, faster and slower, heard through what it hangs on."""
    n = int(RATE * seconds)
    curve = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(pitch)), pitch) * (1 + 0.18 * wander(n, 9))
    pulls = np.zeros(n)
    at = 0.0
    while at < n - 1:
        pulls[int(at)] = dice().uniform(1 - rough, 1)
        at += RATE / curve[int(at)] * (1 + dice().uniform(-rough, rough) * 0.35)
    t = clock(0.004)
    pulls = through(pulls, np.pad(np.exp(-t / 0.0006), (0, 64)))
    out = through(pulls, body(kind, root, 0.12))
    return eq(out / np.abs(out).max(), 120, bright) * swell(n, 0.12, 0.25)


def drag(seconds, low, high, texture=70, grit=60):
    """One rough thing drawn over another."""
    n = int(RATE * seconds)
    out = noise(n, low, high, 1.0) * (0.55 + 0.45 * wander(n, texture)) + 0.6 * grains(n, low * 1.5, high * 1.8, grit, seconds * 0.5)
    return out / np.abs(out).max()


def cloth(seconds, folds=3, high=3600):
    """Fabric and straps moving against each other."""
    n = int(RATE * seconds)
    t = clock(seconds)
    out = np.zeros(n)
    for k in range(folds):
        middle = seconds * (k + dice().uniform(0.25, 0.75)) / folds
        wide = near(seconds / folds * 0.32, 0.3)
        out += noise(n, near(420, 0.3), near(high, 0.3), 1.0) * np.exp(-((t - middle) / wide) ** 2) * dice().uniform(0.5, 1.0)
    out *= 0.7 + 0.3 * wander(n, 60)
    return out / np.abs(out).max()


def shards(seconds, many, spread, low=1900, high=6800, first=0.0):
    """Broken glass landing piece by piece."""
    out = np.zeros(int(RATE * seconds))
    for at in first + dice().exponential(spread, many):
        if at < seconds - 0.02:
            hz = dice().uniform(low, high)
            put(out, struck("glass", hz, 0.16, 9000, 0, dice().uniform(0.25, 0.9), 0.5), at, dice().uniform(0.08, 0.6) * np.exp(-at / (spread * 3)))
    return out


def chips(seconds, many, spread, kind="wood", low=300, high=1400, first=0.0):
    out = np.zeros(int(RATE * seconds))
    for at in first + dice().exponential(spread, many):
        if at < seconds - 0.02:
            put(out, struck(kind, dice().uniform(low, high), 0.12, near(2600, 0.4), 0, 0.7), at, dice().uniform(0.1, 0.7) * np.exp(-at / (spread * 4)))
    return out


def click(pitch=1.0, weight=0.3):
    """A small spring and catch."""
    t = clock(0.05)
    out = ring(t, [(near(1450 * pitch, 0.05), 0.4, 0.004), (near(2720 * pitch, 0.05), 0.5, 0.0035), (near(4900 * pitch, 0.05), 0.3, 0.002)])
    out += noise(len(t), 1800, 9000) * np.exp(-t / 0.0016) * 0.5 + weight * drop(t, 380 * pitch, 190 * pitch, 0.006, 0.009)
    return out * np.minimum(1, t / 0.0002)


def layer(name, seconds, speed=1.0, low=60, high=1e6):
    """A recording, evened out."""
    out = eq(take(name, near(speed, 0.05), seconds), low, high)
    return out / np.abs(out).max()


def close_by(sound, late=0.022, level=0.22):
    """The ground and whatever stands near giving a little of it back, as for anything not in a void."""
    out = np.pad(sound, (0, int(RATE * 0.05)))
    dull = eq(sound, 0, 4200)
    for _ in range(5):
        put(out, dull, dice().uniform(0.004, late), level * dice().uniform(0.3, 1.0) * dice().choice([-1, 1]))
    return out


def blast(seconds, deep, weight, bits):
    """An explosion: the front, the chest of it, the roll that follows and what comes down after."""
    t = clock(seconds)
    n = len(t)
    out = 1.2 * noise(n, 900, 11000) * np.exp(-t / 0.006) + 1.1 * noise(n, 160, 2600, 1.0) * np.exp(-t / 0.045)
    out += weight * drop(t, deep * 3.4, deep, 0.03, 0.22) + 0.9 * noise(n, 40, 320, 1.0) * np.exp(-t / 0.30)
    out = np.tanh(out * 1.3)
    roll = noise(n, 45, 700, 1.0) * np.exp(-t / (seconds * 0.26)) * np.minimum(1, t / 0.05) * (0.6 + 0.4 * wander(n, 6))
    for _ in range(6):
        bump = clock(0.4)
        put(roll, noise(len(bump), 60, 800, 1.0) * np.exp(-((bump - 0.12) / 0.06) ** 2), dice().uniform(0.1, seconds * 0.5), dice().uniform(0.1, 0.35))
    out += roll * 0.42
    if bits:
        out += chips(seconds, bits, seconds * 0.22, "stone", 500, 2600, 0.35) * 0.10
        out += grains(n, 1200, 6000, bits * 6, seconds * 0.25) * 0.05
    return out


def engine(seconds, fires, pipe, rough=0.12, clatter=0.25, loop=True):
    """A small piston engine: every firing a push through the exhaust, and the block ticking with it."""
    n = int(RATE * seconds)
    beats = max(1, round(fires * seconds))
    pulse = clock(0.05)
    out = np.zeros(n)
    kick = noise(len(pulse), 60, 900, 1.0) * np.exp(-pulse / 0.007) + 1.6 * drop(pulse, pipe * 1.7, pipe, 0.006, 0.014)
    tick = body("steel", 780, 0.05)
    for k in range(beats):
        first = int((k + dice().uniform(-rough, rough) * 0.12) / beats * n)
        weak = 1.0 if k % 2 else 1 - rough
        spot = (first + np.arange(len(pulse))) % n
        np.add.at(out, spot, kick * weak * near(1, rough))
        np.add.at(out, (spot + int(RATE * 0.004)) % n, tick * clatter * near(1, 0.4))
    out = out / out.std() + 0.22 * noise(n, 300, 2600, 1.0) + 0.3 * noise(n, 50, 220, 1.0)
    return out


def hum(seconds, base, parts, breath=0.12, low=200, high=1800):
    """Mains and windings. Every tone fits the loop a whole number of times."""
    n = int(RATE * seconds)
    t = np.arange(n) / RATE
    out = np.zeros(n)
    for times, level in parts:
        hz = round(base * times * seconds) / seconds
        out += level * np.sin(2 * np.pi * hz * t + dice().random() * 6.28)
    return out / out.std() + breath * noise(n, low, high, 1.0)


def speech(words, pitch, strain, path):
    """Somebody saying something that cannot be made out."""
    out = np.zeros(int(RATE * sum(words) + RATE * 0.05 * len(words)))
    at = 0.0
    for k, long in enumerate(words):
        top = near(pitch, 0.12)
        made = throat(long, [top, top * near(1.12, 0.06), top * 0.86], 0.10, [path[k % len(path)], path[(k + 1) % len(path)]], 0.35, strain)
        edge = noise(len(made), 1800, 5200) * np.exp(-clock(long)[:len(made)] / 0.014) * dice().uniform(0, 0.35)
        put(out, made * swell(len(made), 0.10, 0.30) + edge * 0.35, at)
        at += long + dice().uniform(0.0, 0.05)
    return out


def over_radio(sound):
    """Through a small speaker: no lows, no highs, squashed, with the hiss of an open channel."""
    n = len(sound)
    out = np.tanh(eq(eq(sound, 420, 2700, 2.5) / max(np.abs(sound).max(), 1e-9) * 5, 380, 3000, 2.0))
    out += noise(n, 500, 3200, 1.5) * 0.10 * (0.8 + 0.2 * wander(n, 30))
    return out


def squelch(words):
    said = over_radio(speech(*words))
    out = np.zeros(len(said) + int(RATE * 0.20))
    put(out, click(1.2), 0, 0.5)
    put(out, said, 0.045)
    burst = clock(0.075)
    put(out, noise(len(burst), 600, 4200, 1.2) * np.minimum(1, (burst[-1] - burst) / 0.01) * 0.55, 0.05 + len(said) / RATE)
    put(out, click(0.9), 0.13 + len(said) / RATE, 0.4)
    return out


def sparks(seconds, many, spread, first=0.0):
    """Electricity jumping: hard snaps with a buzz between them."""
    n = int(RATE * seconds)
    out = np.zeros(n)
    for at in first + dice().exponential(spread, many):
        if at < seconds - 0.01:
            t = clock(0.012)
            put(out, noise(len(t), 1500, 14000) * np.exp(-t / dice().uniform(0.0006, 0.003)), at, dice().uniform(0.2, 1.0))
    t = clock(seconds)
    buzz = np.sign(np.sin(2 * np.pi * 120 * t)) * np.exp(-((t * 120 * 2) % 1) * 5)
    return out + eq(buzz, 300, 5200) * 0.22 * (0.4 + 0.6 * np.abs(wander(n, 24)))


def everything(table):
    """Name: how many takes, how high it peaks in dB, how far its whole sits under that, how it is made."""
    for name, (count, peak, under, make) in table.items():
        for title in takes(name, count):
            save(title, close_by(make()), peak, 0, 0.05, under)


def mix(seconds, *parts):
    out = np.zeros(int(RATE * seconds))
    for sound, at, level in parts:
        put(out, sound, at, level / max(np.abs(sound).max(), 1e-9))
    return out


def thump(top=140, low=58, last=0.05, soft=900, grit=0.5):
    """A weight coming down on something that gives a little."""
    t = clock(last * 7)
    return drop(t, near(top, 0.08), near(low, 0.08), 0.014, last) + grit * noise(len(t), 90, soft, 1.0) * np.exp(-t / (last * 0.45))


def wet(seconds, many, spread):
    """Flesh coming apart: soft tearing with small wet clicks in it."""
    n = int(RATE * seconds)
    t = clock(seconds)
    out = noise(n, 260, 1700, 1.0) * np.exp(-t / (seconds * 0.22)) * (0.5 + 0.5 * wander(n, 90)) * 0.7
    return out + eq(drips(n, many, spread), 200, 2600) * 0.8 + grains(n, 600, 3000, many * 3, spread) * 0.4


def whoosh(seconds, low, high, peak=0.45, sharp=0.2):
    n = int(RATE * seconds)
    place = np.linspace(0, 1, n)
    push = np.exp(-((place - peak) / sharp) ** 2)
    return (noise(n, low, high * 0.5, 1.0) * push + noise(n, high * 0.4, high, 1.2) * push ** 2.2 * 0.7) * (0.9 + 0.1 * wander(n, 30))


def flames(seconds, first=0.0):
    """Fuel catching: a soft push of air, then a flutter."""
    n = int(RATE * seconds)
    t = clock(seconds)
    push = np.minimum(1, t / (0.05 + first)) * np.exp(-t / (seconds * 0.4))
    return noise(n, 60, 420, 1.0) * push * (0.7 + 0.5 * wander(n, 11)) + noise(n, 500, 3200, 1.0) * push ** 1.6 * 0.35 * (0.6 + 0.6 * wander(n, 24)) + grains(n, 1500, 7000, int(40 * seconds), seconds * 0.4) * 0.3


def spin(seconds, first, last, blades=1.0, gritty=0.15):
    """A small electric motor changing speed."""
    n = int(RATE * seconds)
    hz = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(first)), first) if last is None else np.linspace(first, last, n)
    turn = 2 * np.pi * np.cumsum(hz * (1 + 0.012 * wander(n, 8))) / RATE
    out = np.sin(turn) + 0.55 * np.sin(turn * 2.003) + 0.34 * np.sin(turn * 5 + 0.6 * np.sin(turn)) + 0.18 * np.sin(turn * 11) * blades
    return out + gritty * 4 * noise(n, 700, 5200, 1.0) * (0.6 + 0.4 * np.sin(turn * 0.5) ** 2)


def coins(seconds, many, spread, first=0.0):
    out = np.zeros(int(RATE * seconds))
    for at in first + dice().exponential(spread, many):
        if at < seconds - 0.03:
            put(out, struck("bar", dice().uniform(2900, 5200), 0.14, 9000, 0, 0.22), at, dice().uniform(0.15, 0.7))
    return out


def notes(seconds, many):
    """Paper money run through the fingers."""
    n = int(RATE * seconds)
    out = np.zeros(n)
    for k in range(many):
        t = clock(0.05)
        put(out, noise(len(t), 1300, 8200, 1.0) * np.exp(-((t - 0.012) / near(0.008, 0.3)) ** 2), seconds * 0.85 * (k + dice().uniform(0, 0.5)) / many, dice().uniform(0.4, 1.0))
    return out


# Doors, furniture and boxes

def household():
    return {
        "door_open": (2, -4, 16, lambda: mix(0.85, (click(0.7, 0.8), 0, 0.7), (struck("steel", 620, 0.12, 2600), 0.045, 0.45), (creak(0.55, [34, 62, 88, 70], near(310, 0.15)), 0.12, 0.42), (whoosh(0.5, 90, 900), 0.10, 0.12))),
        "door_shut": (2, -3, 14, lambda: mix(0.70, (creak(0.16, [70, 46], 320), 0, 0.16), (struck("board", near(92, 0.08), 0.4, 1500, 0.9), 0.17, 1.0), (rattle("steel", 760, 0.25, 3, 0, 0.022), 0.182, 0.45))),
        "door_bash": (3, -2, 13, lambda: mix(0.60, (struck("board", near(84, 0.1), 0.45, 1300, 1.0), 0, 1.0), (rattle("steel", near(540, 0.1), 0.4, 5, 0.01, 0.04), 0, 0.5), (chips(0.4, 7, 0.06), 0.02, 0.22))),
        "door_burst": (2, -1.5, 13, lambda: mix(1.5, (struck("board", 76, 0.5, 1800, 1.0), 0, 1.0), (splinters(0.6), 0, 0.8), (struck("steel", 480, 0.3, 3600), 0.03, 0.5), (struck("board", 62, 0.6, 900, 1.2), 0.52, 0.8), (chips(0.9, 16, 0.16), 0.5, 0.35))),
        "glass": (3, -2.5, 15, lambda: mix(1.3, (noise(int(RATE * 0.05), 1500, 13000) * np.exp(-clock(0.05) / 0.006), 0, 0.9), (struck("glass", near(1250, 0.1), 0.3, 8000), 0, 0.8), (shards(1.2, 46, 0.13, 2100, 8200, 0.02), 0, 0.85), (shards(0.7, 16, 0.10, 1500, 5000), 0.42, 0.4))),
        "bulb": (2, -4, 17, lambda: mix(0.75, (noise(int(RATE * 0.03), 700, 12000) * np.exp(-clock(0.03) / 0.003), 0, 1.0), (drop(clock(0.1), 420, 180, 0.01, 0.014), 0, 0.5), (shards(0.7, 16, 0.12, 3600, 9800, 0.01), 0, 0.5))),
        "splinter": (3, -2.5, 14, lambda: splinters(0.9)),
        "knock": (2, -4, 15, lambda: mix(0.30, (struck("board", near(190, 0.1), 0.25, 2200, 0.4), 0, 1.0))),
        "locker": (2, -4, 16, lambda: mix(1.0, (click(0.8, 0.6), 0, 0.6), (struck("steel", 900, 0.15, 4200), 0.05, 0.6), (creak(0.26, [90, 130, 104], 520, "sheet", 0.3, 4200), 0.10, 0.24), (struck("sheet", near(172, 0.08), 0.6, 2400, 0.3), 0.37, 0.9), (rattle("sheet", 340, 0.4, 3, 0.05, 0.06), 0.37, 0.3))),
        "toolbox": (2, -4, 17, lambda: mix(0.85, (click(1.0), 0, 0.6), (click(1.1), 0.09, 0.55), (struck("sheet", near(310, 0.1), 0.4, 3000), 0.24, 0.75), (rattle("bar", 1150, 0.55, 7, 0.02, 0.06, 0.85), 0.25, 0.42))),
        "dumpster": (2, -3, 14, lambda: mix(1.5, (creak(0.4, [30, 48, 40], 240, "sheet", 0.5, 2400), 0, 0.3), (struck("sheet", near(74, 0.06), 1.0, 1500, 0.9, 1.5), 0.40, 1.0), (rattle("sheet", 118, 0.7, 3, 0.10, 0.12), 0.40, 0.35))),
        "flap": (2, -6, 15, lambda: cloth(0.60, 4, 2600)),
        "switch": (2, -6, 18, lambda: mix(0.12, (click(0.75, 0.5), 0, 0.8), (struck("plastic", 700, 0.08, 3200), 0.012, 0.6))),
        # Crates: two latches thrown, the lid coming up on its hinge and stopping.
        "crate_open": (3, -4, 16, lambda: mix(0.95, (click(0.85, 0.7), 0, 0.7), (struck("steel", near(700, 0.1), 0.16, 3600), 0.01, 0.6), (click(0.95, 0.6), 0.13, 0.65), (struck("steel", near(760, 0.1), 0.16, 3600), 0.14, 0.55), (creak(0.34, [52, 84, 120], near(270, 0.1), "board"), 0.27, 0.36), (struck("board", near(150, 0.1), 0.3, 1300, 0.6), 0.60, 0.7), (rattle("steel", 640, 0.25, 3, 0, 0.04), 0.61, 0.25))),
        "crate_close": (2, -4, 15, lambda: mix(0.6, (struck("board", near(118, 0.08), 0.35, 1500, 0.8), 0.05, 1.0), (rattle("steel", 660, 0.3, 3, 0, 0.035), 0.055, 0.35), (click(0.9, 0.6), 0.27, 0.55))),
        # What is taken goes into a pocket, a pouch or over a shoulder.
        "got_ammo": (3, -6, 17, lambda: mix(0.62, (cloth(0.3, 2), 0, 0.35), (rattle("bar", near(2350, 0.1), 0.5, 9, 0.02, 0.05, 0.9, 7000), 0.03, 0.6), (rattle("bar", near(3300, 0.1), 0.45, 7, 0.02, 0.06, 0.88, 7000), 0.06, 0.4), (thump(170, 84, 0.022, 1500), 0.36, 0.55))),
        "got_armor": (2, -5, 15, lambda: mix(0.85, (cloth(0.7, 4, 3000), 0, 0.7), (struck("plastic", near(210, 0.1), 0.2, 1500, 0.6), 0.16, 0.7), (struck("plastic", near(260, 0.1), 0.2, 1900, 0.4), 0.50, 0.55), (rasp(0.16), 0.60, 0.4))),
        "got_med": (2, -6, 16, lambda: mix(0.62, (crinkle(0.5), 0, 0.8), (struck("plastic", near(560, 0.1), 0.12, 2600, 0.2), 0.05, 0.5), (struck("plastic", near(480, 0.1), 0.12, 2400, 0.4), 0.38, 0.6))),
        "got_weapon": (3, -4, 16, lambda: mix(0.66, (cloth(0.5, 3), 0, 0.35), (struck("steel", near(420, 0.08), 0.2, 2600, 0.5), 0.03, 0.8), (rattle("steel", near(980, 0.1), 0.3, 4, 0, 0.045), 0.06, 0.4), (struck("plastic", near(300, 0.08), 0.2, 2200, 0.6), 0.29, 0.7), (rattle("bar", 1900, 0.25, 3, 0, 0.05), 0.31, 0.25))),
        "pickup": (3, -6, 16, lambda: mix(0.42, (cloth(0.36, 2), 0, 0.7), (struck("plastic", near(340, 0.15), 0.12, 2200, 0.5), near(0.09, 0.2), 0.6), (click(0.8), near(0.19, 0.15), 0.25))),
        "put_down": (2, -4, 15, lambda: mix(0.45, (struck("board", near(120, 0.1), 0.3, 1300, 1.0), 0, 1.0), (rattle("steel", 720, 0.25, 3, 0.01, 0.05), 0, 0.25))),
        "cash_drawer": (2, -5, 16, lambda: mix(1.0, (click(0.8, 0.6), 0, 0.7), (drag(0.22, 500, 3200, 90), 0.03, 0.35), (struck("steel", 380, 0.25, 2600, 0.5), 0.23, 0.9), (coins(0.6, 18, 0.10), 0.22, 0.6))),
        "cash": (3, -8, 16, lambda: mix(0.55, (notes(0.45, 7), 0, 0.8), (coins(0.4, 4, 0.08), 0.14, 0.22))),
        "deny": (2, -9, 16, lambda: mix(0.24, (struck("plastic", 210, 0.14, 1300, 0.5), 0, 0.9), (struck("plastic", 180, 0.14, 1100, 0.5), 0.09, 0.7))),
        "safe": (2, -4, 16, lambda: mix(1.5, (rattle("bar", 2500, 0.4, 7, 0, 0.055, 1.0, 6000, 0.1), 0, 0.3), (struck("plate", 150, 0.5, 1500, 0.8), 0.50, 0.9), (click(0.6, 1.0), 0.49, 0.6), (creak(0.5, [22, 34, 28], 160, "plate", 0.4, 1600), 0.66, 0.35), (struck("plate", 112, 0.35, 900, 0.7), 1.14, 0.5))),
        "rummage": (3, -6, 16, lambda: mix(1.1, (cloth(1.0, 5), 0, 0.5), (chips(0.9, 9, 0.35, "plastic", 300, 1300), 0.05, 0.6), (rattle("steel", near(620, 0.2), 0.6, 5, 0, 0.12, 0.95), 0.18, 0.4), (struck("sheet", near(230, 0.1), 0.35, 1800), near(0.62, 0.15), 0.45))),
    }


def splinters(seconds):
    n = int(RATE * seconds)
    cracks = np.zeros(n)
    at = 0.0
    for k in range(7):
        put(cracks, struck("wood", dice().uniform(260, 900), 0.12, 6000, 0, 1.0, 1.0), at, near(0.9 ** k, 0.2))
        at += dice().uniform(0.012, 0.05)
    return mix(seconds, (cracks, 0, 1.0), (struck("board", near(110, 0.1), 0.3, 1500, 0.8), 0, 0.7), (chips(seconds, 14, 0.14), 0.10, 0.35), (grains(n, 1500, 7000, 120, 0.05), 0, 0.3))


def rasp(seconds):
    """Hook and loop pulled apart."""
    n = int(RATE * seconds)
    return grains(n, 1500, 9000, int(seconds * 2600), seconds * 0.5) * np.linspace(0.5, 1, n)


def crinkle(seconds):
    n = int(RATE * seconds)
    return grains(n, 2200, 9500, 110, seconds * 0.35) + 0.25 * noise(n, 2600, 8000) * np.abs(wander(n, 34)) * swell(n, 0.1, 0.4)


# Tools, machines and power

def machines():
    return {
        "hammer": (3, -3, 15, lambda: mix(0.62, (struck("board", near(230, 0.1), 0.25, 3600, 0.6), 0, 0.9), (struck("bar", near(1500, 0.05), 0.2, 6000), 0, 0.35), (struck("board", near(250, 0.1), 0.25, 3600, 0.6), near(0.27, 0.06), 1.0), (struck("bar", near(1560, 0.05), 0.2, 6000), 0.27, 0.35))),
        "plank": (2, -3, 14, lambda: mix(0.75, (struck("board", near(135, 0.1), 0.4, 2000, 0.8), 0, 1.0), (struck("board", near(165, 0.1), 0.35, 1700, 0.5), near(0.13, 0.15), 0.55), (chips(0.5, 6, 0.10), 0.05, 0.2))),
        "steel": (2, -3, 14, lambda: mix(1.3, (struck("plate", near(120, 0.08), 1.0, 2600, 0.7), 0, 1.0), (struck("plate", near(146, 0.08), 0.8, 2200, 0.5), near(0.19, 0.12), 0.55), (rattle("bar", 860, 0.6, 5, 0, 0.09), 0.10, 0.2))),
        "arm": (2, -6, 18, lambda: mix(0.35, (click(0.9, 0.5), 0, 0.8), (struck("steel", 840, 0.1, 4000), 0.01, 0.4), (click(1.15, 0.3), 0.15, 0.8))),
        "breach": (1, -1, 11, lambda: mix(3.0, (blast(2.8, 34, 1.5, 34), 0, 1.0), (splinters(0.8), 0.02, 0.35))),
        "boom": (3, -1, 10.5, lambda: blast(3.2, near(30, 0.1), 1.7, 26)),
        "bang": (3, -1, 11.5, lambda: blast(2.2, near(44, 0.1), 1.3, 30)),
        "rope": (2, -7, 16, lambda: mix(0.40, (drag(0.32, 600, 3800, 120), 0, 0.7), (cloth(0.3, 2), 0, 0.5), (click(0.9), 0.02, 0.25))),
        "zap": (3, -4, 15, lambda: sparks(0.45, 26, 0.09)),
        "arc": (3, -4, 16, lambda: sparks(0.60, 20, 0.16)),
        "lever": (2, -4, 15, lambda: mix(0.55, (creak(0.10, [60, 90], 340, "steel"), 0, 0.2), (struck("steel", 330, 0.3, 2600, 0.8), 0.09, 1.0), (rattle("steel", 900, 0.25, 3, 0, 0.03), 0.10, 0.35))),
        "breaker": (2, -2, 14, lambda: mix(1.4, (struck("steel", 240, 0.35, 2800, 1.2), 0, 1.0), (sparks(0.12, 7, 0.02), 0.005, 0.4), (hum(1.3, 60, ((2, 1.0), (4, 0.5), (6, 0.3), (10, 0.12))) * swell(int(RATE * 1.3), 0.08, 0.7), 0.05, 0.42))),
        "relay_on": (2, -2, 14, lambda: mix(1.2, (struck("steel", 190, 0.4, 2300, 1.3), 0, 1.0), (struck("steel", 540, 0.2, 4000), 0.028, 0.45), (hum(1.1, 60, ((2, 1.0), (4, 0.6), (6, 0.3))) * swell(int(RATE * 1.1), 0.1, 0.8), 0.06, 0.32))),
        "relay_off": (2, -2, 14, lambda: mix(1.0, (struck("steel", 165, 0.4, 2000, 1.4), 0, 1.0), (struck("steel", 450, 0.2, 3600), 0.03, 0.45), (spin(0.8, 118, 30, 0.2, 0.05) * swell(int(RATE * 0.8), 0.02, 0.9), 0.02, 0.22))),
        "trip": (2, -1.5, 13, lambda: mix(2.2, (sparks(0.25, 24, 0.03), 0, 0.9), (blast(1.6, 52, 1.0, 0), 0, 1.0), (spin(1.7, 124, 18, 0.3, 0.08) * swell(int(RATE * 1.7), 0.02, 0.9), 0.08, 0.4))),
        "power_up": (1, -4, 13, lambda: mix(2.2, (struck("steel", 210, 0.35, 2600, 1.0), 0, 0.9), (spin(2.0, [24, 70, 104, 118, 120], None, 0.3, 0.08) * swell(int(RATE * 2.0), 0.35, 0.35), 0.10, 0.6), (rattle("steel", 640, 0.5, 4, 0, 0.09), 0.12, 0.25))),
        "mend": (2, -5, 16, lambda: mix(0.85, (ratchet(0.36, 9), 0, 0.6), (ratchet(0.28, 7), 0.44, 0.6), (struck("steel", 620, 0.15, 3600, 0.4), 0.74, 0.6))),
        "latch": (2, -4, 16, lambda: mix(0.50, (struck("steel", near(360, 0.08), 0.25, 3000, 0.7), 0.05, 1.0), (click(0.7, 0.9), 0, 0.5), (rattle("steel", 880, 0.25, 3, 0, 0.04), 0.07, 0.3))),
        "pump": (1, -4, 13, lambda: mix(3.0, (struck("steel", 420, 0.2, 3000, 0.6), 0, 0.8), (spin(2.5, [60, 116, 118, 118, 117, 84], None, 0.5, 0.10) * swell(int(RATE * 2.5), 0.08, 0.12), 0.08, 0.42), (pour(2.3, 90) * swell(int(RATE * 2.3), 0.1, 0.12), 0.20, 0.32), (struck("steel", 300, 0.3, 2800, 0.9), 2.52, 0.9), (rattle("steel", 760, 0.3, 3, 0, 0.05), 2.56, 0.35))),
        "glug": (2, -5, 14, lambda: pour(0.6, 26, 150, 520)),
        "pour": (1, -5, 14, lambda: mix(1.7, (pour(1.6, 70, 170, 640), 0, 1.0), (struck("plastic", 230, 0.2, 1500, 0.4), 0, 0.4))),
        "hiss": (1, -6, 13, lambda: noise(int(RATE * 1.4), 1900, 11000, 1.0) * swell(int(RATE * 1.4), 0.05, 0.75) * (0.85 + 0.15 * wander(int(RATE * 1.4), 40))),
        "hatch": (1, -3, 13, lambda: mix(1.7, (spin(1.0, [40, 88, 92, 90, 60], None, 0.5, 0.12) * swell(int(RATE * 1.0), 0.1, 0.1), 0, 0.45), (creak(0.9, [16, 24, 20], 140, "plate", 0.5, 1500), 0.05, 0.3), (struck("plate", 88, 0.8, 1400, 1.0), 0.95, 1.0))),
        "bolt": (2, -3, 14, lambda: mix(1.0, (drag(0.30, 240, 2200, 60), 0, 0.4), (struck("plate", 130, 0.6, 1900, 1.0), 0.30, 1.0), (struck("steel", 460, 0.2, 3000), 0.31, 0.4))),
        "vault": (1, -2, 13, lambda: mix(3.7, (rattle("steel", 300, 0.6, 4, 0, 0.13, 0.95), 0, 0.6), (spin(2.2, [28, 52, 54, 54, 40], None, 0.4, 0.12) * swell(int(RATE * 2.2), 0.12, 0.12), 0.35, 0.42), (creak(2.0, [9, 14, 12, 16], 96, "plate", 0.6, 1100), 0.45, 0.42), (struck("plate", 58, 1.1, 900, 1.6), 2.56, 1.0), (drag(0.3, 90, 700, 30), 2.62, 0.3))),
        # A horn with a driven plate in it, as on the wall of a plant.
        "klaxon": (1, -3, 9, lambda: horn(0.85, 396, 1.0)),
        "siren": (1, -3, 9, lambda: horn(1.45, 0, 1.0)),
        "fog_horn": (1, -2, 7, lambda: fog_horn(3.4)),
        "far_alarm": (1, -3, 9, lambda: np.concatenate([horn(1.15, 0, 0.8), horn(1.25, 0, 0.8)])),
        "crank": (2, -4, 14, lambda: mix(1.0, (ratchet(0.7, 8, 0.6), 0, 0.5), (spin(0.8, [18, 46, 30, 58], None, 0.3, 0.2), 0.02, 0.45), (thump(120, 60, 0.04), 0.10, 0.4), (thump(120, 60, 0.04), 0.46, 0.45))),
        # The cord, two tries at catching, then it runs.
        "engine_start": (1, -3, 13, lambda: mix(2.3, (drag(0.3, 400, 2600, 70), 0, 0.3), (engine(0.35, 9, 80), 0.10, 0.5), (drag(0.3, 400, 2600, 70), 0.62, 0.3), (engine(0.40, 12, 84), 0.72, 0.6), (engine(1.2, 26, 88) * swell(int(RATE * 1.2), 0.1, 0.35), 1.08, 0.9))),
        "engine_stop": (1, -4, 14, lambda: mix(1.3, (click(0.7, 0.8), 0, 0.5), (engine(0.45, 20, 80), 0.02, 0.8), (engine(0.6, 9, 70) * swell(int(RATE * 0.6), 0.02, 0.8), 0.46, 0.55), (rattle("sheet", 210, 0.4, 3, 0, 0.08), 0.92, 0.3))),
        "forge_pour": (1, -5, 14, lambda: mix(1.3, (flames(1.2), 0, 0.7), (pour(1.0, 40, 120, 420), 0.1, 0.35), (hiss_off(1.1), 0.15, 0.4))),
        "forge_strike": (2, -3, 15, lambda: mix(0.9, (struck("plate", near(420, 0.05), 0.7, 5000, 0.8), 0, 1.0), (grains(int(RATE * 0.5), 2500, 9000, 50, 0.08), 0, 0.2))),
        "gate_slide": (1, -4, 13, lambda: mix(1.9, (struck("steel", 260, 0.3, 2400, 0.7), 0, 0.7), (drag(1.35, 120, 1500, 34, 90), 0.08, 0.5), (creak(1.2, [14, 26, 20, 30], 190, "sheet", 0.5, 1900), 0.12, 0.3), (struck("sheet", 82, 0.5, 1500, 1.0), 1.36, 1.0))),
        "weld": (1, -5, 14, lambda: sparks(1.0, 130, 0.42) * swell(int(RATE * 1.0), 0.02, 0.1)),
        "repair": (2, -5, 15, lambda: mix(1.3, (ratchet(0.42, 11), 0, 0.6), (ratchet(0.38, 10), 0.50, 0.6), (struck("steel", 480, 0.25, 3200, 0.5), 1.0, 0.8))),
        "wrench": (3, -6, 17, lambda: mix(0.26, (ratchet(0.2, 5), 0, 0.7), (struck("bar", 1250, 0.12, 5000), near(0.17, 0.1), 0.4))),
        "sputter": (3, -4, 14, lambda: mix(0.55, (engine(0.42, 11, 72, 0.6), 0, 1.0), (thump(110, 52, 0.05), near(0.2, 0.2), 0.7))),
        "trunk": (2, -3, 14, lambda: mix(0.65, (struck("sheet", near(98, 0.08), 0.45, 1500, 1.2, 0.5), 0.02, 1.0), (click(0.7, 0.8), 0.03, 0.4), (rattle("steel", 540, 0.25, 3, 0, 0.03), 0.03, 0.25))),
        "tire_pop": (2, -2, 13, lambda: mix(0.9, (noise(int(RATE * 0.08), 200, 7000, 1.0) * np.exp(-clock(0.08) / 0.010), 0, 1.0), (drop(clock(0.2), 260, 80, 0.012, 0.03), 0, 0.9), (hiss_off(0.8), 0.015, 0.4))),
        "rim": (3, -4, 16, lambda: mix(0.4, (struck("plate", near(340, 0.15), 0.3, 4000, 0.4, 0.3), 0, 0.9), (drag(0.2, 900, 5200, 90), 0.03, 0.35))),
        "hook": (2, -4, 15, lambda: mix(0.45, (struck("bar", near(560, 0.08), 0.35, 3600, 0.7, 0.5), 0, 1.0), (rattle("bar", 1100, 0.35, 4, 0.02, 0.05), 0, 0.4))),
        # A charge of gas, the hook leaving, and line whipping off the drum after it.
        "grapple_launch": (3, -3, 14, lambda: mix(0.60, (thump(170, 70, 0.03, 2400, 0.8), 0, 1.0), (hiss_off(0.30), 0.004, 0.7), (struck("bar", near(620, 0.1), 0.2, 5200, 0.4, 0.3), 0, 0.4), (whoosh(0.5, 500, 5200, 0.25, 0.25), 0.03, 0.35), (ratchet(0.45, 26, 1.3), 0.03, 0.15))),
        "grapple_bite": (3, -3, 14, lambda: mix(0.60, (struck("bar", near(760, 0.12), 0.5, 7000, 0.8, 0.6), 0, 1.0), (struck("stone", near(430, 0.1), 0.12, 5200, 0.6), 0, 0.6), (chips(0.5, 9, 0.09, "stone", 900, 3200), 0.02, 0.2))),
        "grapple_release": (2, -4, 14, lambda: mix(0.35, (click(0.8, 0.6), 0, 0.8), (struck("steel", near(560, 0.1), 0.16, 4200, 0.4), 0.05, 0.7), (rattle("bar", 1000, 0.2, 3, 0.02, 0.05), 0.05, 0.2))),
        "reel": (2, -6, 13, lambda: mix(0.62, (spin(0.6, 96, 104, 0.6, 0.15), 0, 0.6), (ratchet(0.58, 14), 0, 0.3), (drag(0.55, 400, 2600, 80), 0, 0.25))),
        "cable_snap": (2, -2, 14, lambda: mix(0.8, (noise(int(RATE * 0.04), 800, 13000) * np.exp(-clock(0.04) / 0.004), 0, 1.0), (struck("bar", 380, 0.6, 7000, 0.5, 0.8), 0, 0.7), (whoosh(0.4, 500, 5200, 0.3, 0.22), 0.05, 0.4))),
        "car_crunch": (3, -2, 13, lambda: mix(1.0, (struck("sheet", near(92, 0.1), 0.5, 2600, 1.4, 0.5), 0, 1.0), (struck("sheet", near(190, 0.1), 0.4, 4200, 0, 0.4), 0.035, 0.6), (creak(0.3, [120, 60], 260, "sheet", 0.6, 3600), 0.05, 0.3), (chips(0.8, 12, 0.18, "plastic", 500, 2400), 0.10, 0.25))),
        "tick": (2, -6, None, lambda: mix(0.09, (click(1.1, 0.4), 0, 1.0))),
        "wind_up": (2, -7, 16, lambda: ratchet(0.45, 11)),
        "ratchet": (2, -6, 16, lambda: ratchet(0.32, 8)),
    }


def ratchet(seconds, teeth, pitch=1.0):
    out = np.zeros(int(RATE * seconds))
    for k in range(teeth):
        put(out, click(near(pitch, 0.04), 0.5), seconds * 0.9 * (k / teeth) ** 0.92, near(1, 0.25))
    return out


def pour(seconds, many, low=220, high=900):
    """A liquid: bubbles of every size closing one after another over a soft rush."""
    n = int(RATE * seconds)
    out = np.zeros(n)
    for at in dice().uniform(0, seconds * 0.94, many):
        hz = np.exp(dice().uniform(np.log(low), np.log(high)))
        t = clock(min(0.09, 14 / hz))
        put(out, np.sin(2 * np.pi * (hz * t + hz * 2.2 * t * t)) * np.exp(-t * hz / 5) * np.minimum(1, t / 0.002), at, dice().uniform(0.2, 1.0) * (low / hz) ** 0.4)
    return out + noise(n, 500, 3600, 1.0) * 0.16 * (0.7 + 0.3 * wander(n, 14))


def hiss_off(seconds):
    n = int(RATE * seconds)
    return noise(n, 1400, 9000, 1.0) * np.exp(-clock(seconds) / (seconds * 0.35))


def fog_horn(seconds):
    """A brass reed blown with air: one long low note that is felt more than heard, and the grunt it ends on."""
    n = int(RATE * seconds)
    place = np.linspace(0, 1, n)
    hz = np.interp(place, [0, 0.03, 0.80, 0.84, 1.0], [88, 104, 104, 74, 68]) * (1 + 0.004 * wander(n, 7))
    turn = np.cumsum(hz) / RATE
    reed = 2 * (turn % 1) - 1 + 0.8 * np.sin(2 * np.pi * turn) + 0.35 * (2 * (turn * 1.5 % 1) - 1)
    out = np.tanh(eq(reed, 55, 1500) * 1.6) + 0.06 * noise(n, 500, 3200, 0.8)
    out *= np.interp(place, [0, 0.03, 0.79, 0.815, 0.84, 0.95, 1.0], [0, 1, 1, 0.35, 0.95, 0.5, 0])
    # It comes back from the trees and off the water.
    back = np.zeros(n + int(RATE * 1.6))
    put(back, out, 0, 1.0)
    for at, level in ((0.31, 0.2), (0.62, 0.13), (1.05, 0.08)):
        put(back, eq(out, 0, 620), at, level)
    return back


def horn(seconds, base, strain):
    """base 0 is a turning siren, which climbs and falls."""
    n = int(RATE * seconds)
    place = np.linspace(0, 1, n)
    hz = np.full(n, float(base)) if base else 330 + 270 * np.sin(np.pi * place) ** 0.8
    turn = np.cumsum(hz * (1 + 0.006 * wander(n, 9))) / RATE
    saw = 2 * (turn % 1) - 1 + 0.5 * np.tanh(3 * np.sin(2 * np.pi * turn * 1.006))
    cone = sum(level * np.sin(2 * np.pi * f * clock(0.02)) * np.exp(-clock(0.02) * 420) for f, level in ((820, 1.0), (1650, 0.8), (2900, 0.4)))
    out = through(saw, cone)
    out = np.tanh(out / np.abs(out).max() * 2 * strain) * swell(n, 0.03, 0.05)
    back = np.zeros(n)
    for at in (0.06, 0.11, 0.19):
        put(back, eq(out, 0, 1800), at, 0.12)
    return out + back


# Bodies, blows and what the hands do

def bodies():
    return {
        "kick_whoosh": (3, -6, 14, lambda: mix(0.32, (whoosh(0.3, 130, 1900, 0.42, 0.20), 0, 0.8), (cloth(0.28, 2), 0, 0.5))),
        "kick_thud": (3, -2.5, 14, lambda: mix(0.40, (thump(150, 58, 0.045, 1200, 0.7), 0, 1.0), (cloth(0.2, 1), 0, 0.25), (noise(int(RATE * 0.05), 500, 3000) * np.exp(-clock(0.05) / 0.006), 0, 0.45))),
        "smash_flesh": (3, -2, 13, lambda: mix(0.60, (thump(140, 46, 0.055, 1100, 0.8), 0, 1.0), (layer("impact_headshot", 0.4, 0.9, 80), 0, 0.5), (wet(0.45, 12, 0.07), 0.008, 0.45), (bones(0.25, 5), 0.01, 0.45))),
        "smash_wood": (3, -2, 14, lambda: mix(0.75, (struck("board", near(150, 0.1), 0.4, 3000, 0.8), 0, 1.0), (splinters(0.6), 0.005, 0.5))),
        "smash_metal": (3, -3, 14, lambda: mix(0.95, (struck("sheet", near(150, 0.1), 0.8, 3600, 1.0), 0, 1.0), (layer("melee_hit_metal_crowbar", 0.7, 0.8, 200, 9000), 0, 0.35))),
        "clang": (3, -4, 16, lambda: mix(0.75, (struck("plate", near(360, 0.12), 0.6, 5600, 0.5, 0.5), 0, 1.0), (layer("impact_steel", 0.5, 1.1, 300), 0, 0.3))),
        # Hardened range steel, hung up to swing: it rings, and a small one higher.
        "plate_ring": (3, -4, 15, lambda: mix(1.5, (struck("plate", near(610, 0.05), 1.4, 8000, 0.4, 1.3), 0, 1.0), (struck("sheet", 330, 0.3, 6000), 0, 0.35))),
        "plate_ding": (3, -4, 15, lambda: mix(1.6, (struck("plate", near(1180, 0.05), 1.5, 10000, 0.3, 1.5), 0, 1.0), (struck("sheet", 520, 0.2, 7000), 0, 0.25))),
        "gust": (2, -8, 14, lambda: whoosh(0.7, 80, 900, 0.4, 0.22)),
        "ready": (2, -8, 15, lambda: cloth(0.22, 2, 2600)),
        "wall_slam": (2, -2, 13, lambda: mix(0.75, (thump(130, 42, 0.07, 800, 0.9), 0, 1.0), (struck("stone", 230, 0.2, 2200), 0, 0.4), (chips(0.6, 10, 0.12, "stone", 700, 2600), 0.06, 0.2), (cloth(0.3, 1), 0.02, 0.3))),
        "crunch": (3, -3, 14, lambda: mix(0.38, (bones(0.3, 8), 0, 1.0), (thump(170, 64, 0.03, 1400), 0, 0.8), (wet(0.25, 6, 0.05), 0.02, 0.3))),
        "heavy_thud": (3, -2.5, 13, lambda: mix(0.45, (thump(120, 40, 0.06, 1000, 0.8), 0, 1.0), (cloth(0.3, 2), 0.01, 0.3))),
        "limb_off": (3, -2, 13, lambda: mix(0.70, (thump(180, 60, 0.03, 1600, 0.9), 0, 0.9), (bones(0.3, 9), 0.004, 0.8), (wet(0.6, 22, 0.10), 0.01, 0.7), (rip(0.22), 0.03, 0.4))),
        "limb_lands": (3, -4, 14, lambda: mix(0.40, (thump(130, 62, 0.03, 800, 0.9), 0, 1.0), (wet(0.3, 6, 0.05), 0.01, 0.35), (thump(120, 60, 0.02, 700, 0.8), near(0.15, 0.2), 0.35))),
        # Hips, then shoulders, then an arm: a body does not land all at once.
        "body_fall": (4, -3, 14, lambda: mix(0.85, (thump(110, 44, 0.055, 700, 1.0), 0.0, 1.0), (cloth(0.5, 3, 2400), 0, 0.4), (thump(125, 54, 0.04, 800, 1.0), near(0.12, 0.25), 0.7), (thump(150, 74, 0.02, 1000, 1.0), near(0.30, 0.2), 0.4), (grains(int(RATE * 0.6), 700, 4200, 60, 0.12), 0, 0.16))),
        "body_fall_hard": (3, -3, 14, lambda: mix(0.85, (thump(135, 52, 0.04, 1500, 1.0), 0.0, 1.0), (struck("stone", 260, 0.15, 1900), 0, 0.25), (cloth(0.5, 3, 2800), 0, 0.4), (thump(150, 66, 0.03, 1500, 1.0), near(0.11, 0.25), 0.7), (struck("stone", 420, 0.12, 2400), near(0.27, 0.2), 0.35))),
        "slam": (2, -1.5, 11.5, lambda: mix(1.3, (thump(120, 34, 0.12, 600, 0.9), 0, 1.0), (noise(int(RATE * 0.4), 120, 1700, 1.0) * np.exp(-clock(0.4) / 0.06), 0, 0.5), (chips(1.1, 20, 0.22, "stone", 400, 1900), 0.08, 0.3), (grains(int(RATE * 1.0), 800, 5000, 160, 0.2), 0.03, 0.22))),
        "stomp": (3, -3, 13, lambda: mix(0.50, (thump(105, 38, 0.07, 500, 0.9), 0, 1.0), (grains(int(RATE * 0.35), 700, 4000, 50, 0.05), 0.01, 0.2))),
        "takedown": (2, -3, 14, lambda: mix(0.75, (cloth(0.35, 2), 0, 0.5), (thump(130, 54, 0.04, 1000), 0.14, 0.8), (bones(0.2, 5), 0.17, 0.8), (cloth(0.3, 2), 0.28, 0.35), (thump(105, 44, 0.05, 600), 0.42, 0.7))),
        "tear": (3, -4, 14, lambda: mix(0.42, (rip(0.26), 0, 0.8), (wet(0.35, 9, 0.07), 0.01, 0.6), (thump(170, 80, 0.02), 0, 0.5))),
        "build": (2, -4, 16, lambda: mix(0.95, (struck("steel", 560, 0.2, 3600, 0.4), 0, 0.8), (ratchet(0.3, 7), 0.16, 0.5), (rasp(0.16), 0.50, 0.35), (struck("steel", 430, 0.25, 3000, 0.6), 0.72, 0.9))),
        "unroll": (2, -6, 15, lambda: mix(0.65, (cloth(0.6, 4, 3400), 0, 0.8), (rattle("bar", 1700, 0.4, 5, 0.05, 0.07), 0.05, 0.35))),
        "ignite": (3, -4, 12, lambda: mix(1.1, (flames(1.05), 0, 1.0), (thump(110, 50, 0.05, 500), 0.02, 0.4))),
        "prone": (3, -6, 14, lambda: mix(0.50, (cloth(0.42, 3, 2600), 0, 0.7), (thump(115, 58, 0.035, 600, 1.0), 0.17, 0.8), (thump(130, 70, 0.02, 700, 1.0), 0.28, 0.4))),
        "crawl": (4, -9, 14, lambda: mix(0.32, (cloth(0.28, 2, 2200), 0, 0.8), (grains(int(RATE * 0.28), 900, 4200, 26, 0.08), 0, 0.3))),
        "rock": (3, -4, 15, lambda: mix(0.60, (struck("stone", near(620, 0.12), 0.15, 3600, 0.5), 0, 1.0), (struck("stone", near(700, 0.12), 0.12, 3200, 0.3), near(0.15, 0.2), 0.45), (struck("stone", near(760, 0.12), 0.1, 3000, 0.2), near(0.25, 0.2), 0.2))),
        "can": (3, -4, 16, lambda: rattle("sheet", near(640, 0.08), 0.95, 6, 0, 0.17, 0.66, 5200)),
        "clink": (3, -4, 16, lambda: mix(0.60, (struck("steel", near(760, 0.08), 0.2, 4200, 0.7), 0, 1.0), (struck("steel", near(800, 0.08), 0.15, 3600, 0.3), near(0.16, 0.2), 0.45), (struck("steel", near(840, 0.08), 0.12, 3600, 0.2), near(0.26, 0.2), 0.22))),
        "pin": (2, -6, 17, lambda: mix(0.36, (struck("bar", 2900, 0.15, 9000, 0, 0.3), 0, 0.7), (drag(0.06, 2200, 8000, 200), 0.02, 0.4), (click(1.3), 0.09, 0.9), (struck("bar", 2100, 0.2, 8000, 0, 0.4), 0.10, 0.4))),
        "stick": (2, -5, 15, lambda: mix(0.28, (thump(200, 96, 0.02, 1500, 1.0), 0, 1.0), (click(0.8), 0.05, 0.3))),
        "click": (2, -6, 18, lambda: mix(0.18, (click(0.9, 0.4), 0, 0.9), (click(0.75, 0.4), 0.065, 0.75))),
        "plant": (2, -4, 15, lambda: mix(0.60, (thump(190, 86, 0.022, 1500, 1.0), 0, 0.9), (drag(0.18, 500, 3000, 90), 0.05, 0.3), (thump(210, 92, 0.022, 1500, 1.0), 0.24, 1.0), (click(0.9), 0.43, 0.6))),
        "snap": (2, -4, 16, lambda: mix(0.45, (struck("bar", 940, 0.4, 9000, 0.2, 0.5), 0, 1.0), (noise(int(RATE * 0.02), 2000, 13000) * np.exp(-clock(0.02) / 0.002), 0, 0.8))),
        "flare_pop": (2, -2.5, 13, lambda: mix(1.4, (thump(300, 90, 0.03, 2600, 1.0), 0, 1.0), (hiss_off(1.3), 0.02, 0.45), (flames(1.2), 0.05, 0.35))),
        "bite": (3, -6, 15, lambda: mix(0.95, (crinkle(0.22), 0, 0.5), (crisp(0.14), 0.24, 0.8), (crisp(0.12), 0.50, 0.55), (crisp(0.12), 0.72, 0.4))),
        "drink": (2, -6, 14, lambda: mix(1.1, (click(1.0), 0, 0.3), (gulp(), 0.18, 0.9), (gulp(), 0.48, 0.9), (gulp(), 0.78, 0.7))),
        "cook": (1, -7, 13, lambda: grains(int(RATE * 1.6), 1800, 9500, 900, 0.9) + 0.20 * noise(int(RATE * 1.6), 2400, 9000) * swell(int(RATE * 1.6), 0.15, 0.5)),
        "wrap": (3, -7, 14, lambda: mix(0.60, (cloth(0.5, 3, 4200), 0, 0.8), (drag(0.3, 1400, 6000, 120), 0.08, 0.35))),
        # A few tablets shaken out of a plastic bottle.
        "pills": (2, -7, 16, lambda: mix(0.95, (click(1.1), 0, 0.5), (rattle("wood", 2600, 0.5, 9, 0, 0.045, 0.9, 7000), 0.14, 0.5), (rattle("wood", 2900, 0.3, 5, 0, 0.05, 0.85, 7000), 0.55, 0.3), (gulp(), 0.62, 0.35))),
        # Torn off the roll, pressed down and smoothed.
        "tape": (2, -4, 14, lambda: mix(1.5, (rip(0.42), 0, 1.0), (rip(0.10), 0.52, 0.8), (cloth(0.3, 2, 3800), 0.66, 0.35), (rip(0.30), 0.92, 0.8), (thump(210, 110, 0.016, 1400, 1.0), 1.26, 0.5))),
        "injector": (1, -5, 15, lambda: mix(0.85, (click(0.9), 0, 0.5), (struck("bar", 1500, 0.1, 7000, 0.3, 0.3), 0.30, 0.8), (hiss_off(0.35), 0.32, 0.35), (thump(190, 90, 0.018, 1200, 1.0), 0.30, 0.6))),
        "heartbeat": (2, -6, 12, lambda: mix(0.42, (thump(74, 44, 0.045, 190, 0.35), 0, 1.0), (thump(88, 52, 0.032, 210, 0.3), 0.15, 0.62))),
        "smoke_pop": (2, -3, 13, lambda: mix(1.6, (thump(240, 100, 0.03, 2000, 1.0), 0, 0.9), (click(0.8), 0, 0.5), (hiss_off(1.55), 0.02, 0.75))),
        "wrap_done": (2, -6, 15, lambda: mix(0.40, (rip(0.13), 0, 0.7), (thump(190, 100, 0.016, 1600, 1.0), 0.18, 0.6), (thump(200, 100, 0.016, 1600, 1.0), 0.27, 0.5))),
        "slide": (3, -5, 12, lambda: mix(0.95, (cloth(0.3, 1), 0, 0.4), (thump(120, 60, 0.03, 700, 1.0), 0.03, 0.6), (drag(0.85, 260, 3200, 40, 240) * swell(int(RATE * 0.85), 0.06, 0.6), 0.04, 0.8))),
        "dive": (2, -7, 14, lambda: mix(0.42, (whoosh(0.4, 120, 1300, 0.4, 0.25), 0, 0.6), (cloth(0.36, 2), 0, 0.7))),
        "dive_land": (3, -3, 13, lambda: mix(0.80, (thump(118, 46, 0.05, 700, 1.0), 0, 1.0), (cloth(0.4, 2), 0, 0.4), (drag(0.5, 260, 2600, 40, 120) * swell(int(RATE * 0.5), 0.05, 0.6), 0.05, 0.4))),
        "grab_ledge": (3, -5, 15, lambda: mix(0.42, (thump(190, 92, 0.018, 1500, 1.0), 0, 0.9), (cloth(0.35, 2), 0.02, 0.6), (grains(int(RATE * 0.25), 1500, 6000, 24, 0.05), 0.01, 0.25))),
        "haul_up": (3, -7, 13, lambda: mix(0.62, (cloth(0.55, 3, 2800), 0, 0.8), (drag(0.35, 500, 3000, 60), 0.12, 0.4))),
        "rung": (4, -5, 16, lambda: mix(0.50, (struck("bar", near(310, 0.08), 0.42, 2600, 0.5, 0.45), 0, 1.0), (cloth(0.2, 1), 0, 0.2))),
        "canopy": (1, -3, 13, lambda: mix(1.3, (cloth(0.35, 2), 0, 0.5), (whoosh(0.5, 90, 1500, 0.4, 0.2), 0.05, 0.6), (thump(130, 44, 0.09, 900, 1.2), 0.24, 1.0), (cloth(0.8, 5, 1900), 0.35, 0.4))),
        "collapse": (1, -5, 13, lambda: cloth(1.3, 7, 2000)),
        "release": (1, -5, 15, lambda: mix(0.60, (click(0.8, 0.6), 0, 0.8), (click(0.9, 0.6), 0.06, 0.8), (rasp(0.12), 0.08, 0.4), (cloth(0.4, 2), 0.15, 0.6))),
    }


def rip(seconds):
    n = int(RATE * seconds)
    return grains(n, 900, 5200, int(seconds * 1800), seconds * 0.45) + 0.3 * noise(n, 500, 3000, 1.0) * swell(n, 0.1, 0.5)


def bones(seconds, many):
    """Dry cracks close together, dull enough to be under skin."""
    out = np.zeros(int(RATE * seconds))
    at = 0.0
    for k in range(many):
        put(out, struck("wood", dice().uniform(420, 1300), 0.08, 3200, 0.3, 0.5, 0.8), at, near(0.88 ** k, 0.3))
        at += dice().exponential(seconds / many * 0.45)
    return eq(out, 80, 5200)


def crisp(seconds):
    n = int(RATE * seconds)
    return eq(grains(n, 900, 6500, 60, seconds * 0.3), 300, 5000) + 0.15 * drop(clock(seconds), 200, 110, 0.01, 0.02)


def gulp():
    t = clock(0.16)
    return np.sin(2 * np.pi * np.cumsum(np.interp(t, [0, 0.05, 0.16], [330, 150, 240])) / RATE) * np.exp(-((t - 0.05) / 0.035) ** 2) + noise(len(t), 300, 1400) * np.exp(-((t - 0.09) / 0.03) ** 2) * 0.3


# Bullets arriving, and cases leaving

def rounds():
    crack = lambda hard, last=0.003: noise(int(RATE * 0.05), hard * 0.3, hard, 1.0) * np.exp(-clock(0.05) / last)
    return {
        "hit_metal": (4, -3, 16, lambda: mix(0.60, (crack(12000), 0, 0.9), (struck("sheet", near(420, 0.2), 0.6, 9000, 0.6, 1.0), 0, 1.0), (struck("bar", near(1500, 0.2), 0.55, 9000, 0, 0.8), 0, 0.22))),
        "hit_wood": (4, -3, 15, lambda: mix(0.34, (crack(6500), 0, 0.7), (struck("board", near(260, 0.15), 0.2, 4200, 0.6), 0, 1.0), (chips(0.3, 5, 0.05), 0.01, 0.3))),
        "hit_concrete": (4, -3, 15, lambda: mix(0.50, (crack(10000, 0.005), 0, 1.0), (struck("stone", near(420, 0.15), 0.12, 5200, 0.6), 0, 0.8), (chips(0.45, 14, 0.09, "stone", 900, 3600), 0.02, 0.3), (grains(int(RATE * 0.3), 1800, 8000, 70, 0.05), 0.005, 0.25))),
        "hit_asphalt": (3, -3, 15, lambda: mix(0.42, (crack(8000, 0.005), 0, 0.9), (struck("stone", near(300, 0.15), 0.12, 3800, 0.9), 0, 0.9), (grains(int(RATE * 0.35), 1400, 6500, 80, 0.06), 0.005, 0.3))),
        "hit_dirt": (4, -4, 14, lambda: mix(0.45, (thump(190, 74, 0.022, 1900, 1.2), 0, 1.0), (crack(3600, 0.006), 0, 0.5), (grains(int(RATE * 0.4), 900, 5200, 70, 0.08), 0.02, 0.3))),
        "hit_grass": (4, -5, 14, lambda: mix(0.42, (thump(170, 72, 0.020, 1500, 1.2), 0, 1.0), (noise(int(RATE * 0.2), 1800, 8000) * np.exp(-clock(0.2) / 0.03), 0, 0.3), (grains(int(RATE * 0.35), 1500, 7000, 50, 0.07), 0.02, 0.25))),
        "hit_glass": (3, -3, 15, lambda: mix(0.85, (crack(14000, 0.003), 0, 1.0), (struck("glass", near(1500, 0.15), 0.25, 9000), 0, 0.6), (shards(0.8, 22, 0.11, 2400, 8600, 0.01), 0, 0.7))),
        "hit_drywall": (3, -4, 14, lambda: mix(0.32, (thump(210, 110, 0.018, 2200, 1.2), 0, 1.0), (crack(4200, 0.004), 0, 0.5), (grains(int(RATE * 0.25), 1200, 6000, 40, 0.05), 0.01, 0.3))),
        "hit_flesh": (4, -4, 14, lambda: mix(0.30, (thump(190, 78, 0.022, 1700, 1.0), 0, 1.0), (wet(0.2, 5, 0.03), 0.004, 0.4), (crack(3200, 0.004), 0, 0.35))),
        "ricochet": (4, -5, 14, lambda: mix(0.75, (struck("steel", near(1500, 0.2), 0.12, 9000), 0, 0.8), (whine(0.7), 0.008, 0.6))),
        "brass_hard": (4, -6, 17, lambda: mix(0.62, (rattle("bar", near(3300, 0.08), 0.6, 5, 0, near(0.13, 0.2), 0.55, 9000), 0, 1.0))),
        "brass_soft": (3, -9, 16, lambda: mix(0.25, (struck("bar", near(2700, 0.1), 0.12, 5000, 0.2, 0.10), 0, 0.6), (grains(int(RATE * 0.15), 1500, 6000, 16, 0.03), 0, 0.5), (thump(230, 140, 0.010, 1400), 0, 0.5))),
        "hull_soft": (2, -9, 15, lambda: mix(0.22, (struck("plastic", near(520, 0.1), 0.1, 1800, 0.4), 0, 0.8), (grains(int(RATE * 0.15), 1200, 5000, 16, 0.03), 0, 0.4))),
    }


def whine(seconds):
    """A bent bullet turning over in the air as it leaves."""
    n = int(RATE * seconds)
    t = clock(seconds)
    top = near(2500, 0.25)
    hz = top * np.exp(-t / near(0.75, 0.2)) * (1 + 0.04 * np.sin(2 * np.pi * near(34, 0.2) * t))
    turn = 2 * np.pi * np.cumsum(hz) / RATE
    out = (np.sin(turn) + 0.4 * np.sin(2.01 * turn) + 0.7 * through(noise(n, 1200, 5000), body("bar", top * 0.8, 0.06))) * np.exp(-t / 0.20) * np.minimum(1, t / 0.006)
    return out


# People

def people():
    lines = [([0.13, 0.17, 0.12, 0.2], 118, 1.2, ["ah", "er", "oh", "uh"]), ([0.2, 0.12, 0.24], 104, 1.2, ["oh", "ah", "er"]), ([0.10, 0.14, 0.11, 0.13, 0.18], 126, 1.3, ["er", "uh", "ah", "er", "oh"]), ([0.26, 0.18], 98, 1.2, ["uh", "ah"])]
    out = {}
    for k, line in enumerate(lines):
        out["radio_talk_%d" % (k + 1)] = squelch, line
    calls = [([0.30], 205, 2.2, ["ah", "er"]), ([0.16, 0.30], 190, 2.2, ["er", "ah", "oh"]), ([0.14, 0.13, 0.28], 212, 2.3, ["oh", "er", "ah"]), ([0.24, 0.22], 178, 2.1, ["uh", "ah", "er"])]
    for k, line in enumerate(calls):
        out["shout_%d" % (k + 1)] = (lambda words: outdoors(speech(*words))), line
    for title, (make, line) in out.items():
        S.rng = np.random.default_rng(zlib.crc32(title.encode()))
        if not S.ONLY or title.startswith(S.ONLY):
            save(title, eq(close_by(make(line)), 130), -4.0, 0, 0.05, 12.5)
    return {
        "search": (3, -7, 15, lambda: mix(0.95, (cloth(0.9, 4), 0, 0.6), (rattle("steel", 700, 0.5, 4, 0, 0.12), 0.25, 0.3), (thump(160, 80, 0.02, 1200), 0.6, 0.4))),
        # What tells the player something: the hand radio clipped to their vest, and nothing brighter.
        "call_in": (1, -8, 14, lambda: beeps((720, 0.07, 0), (960, 0.10, 0.09))),
        "call_out": (1, -8, 14, lambda: beeps((960, 0.07, 0), (720, 0.12, 0.09))),
        "call_bad": (1, -8, 14, lambda: beeps((520, 0.10, 0), (390, 0.20, 0.13))),
        "call_good": (1, -8, 14, lambda: beeps((720, 0.06, 0), (720, 0.06, 0.10), (960, 0.16, 0.20))),
        "beep": (1, -8, None, lambda: beeps((2350, 0.07, 0))),
        "alarm_beep": (1, -7, None, lambda: beeps((1850, 0.08, 0), (1850, 0.08, 0.13), (1850, 0.08, 0.26))),
        "wave": (1, -4, 12, lambda: mix(2.4, (thump(95, 38, 0.16, 300, 0.5), 0, 0.8), (far_dead(2.2), 0.05, 0.7))),
    }


def outdoors(sound):
    out = np.pad(sound, (0, int(RATE * 0.35)))
    for _ in range(6):
        put(out, eq(sound, 150, 2400), dice().uniform(0.05, 0.28), dice().uniform(0.04, 0.12))
    return out


def beeps(*notes):
    """The tone of a hand radio: a plain oscillator through a speaker the size of a coin, keyed on and off."""
    end = max(at + long for _, long, at in notes) + 0.09
    out = np.zeros(int(RATE * end))
    for hz, long, at in notes:
        t = clock(long)
        put(out, np.tanh(2.2 * np.sin(2 * np.pi * hz * t)) * np.minimum(1, np.minimum(t, long - t) / 0.004), 0.02 + at)
    out = through(out, body("plastic", 900, 0.02)) + 0.9 * eq(out, 500, 3600)
    out = out / np.abs(out).max() + noise(len(out), 700, 3400) * 0.02
    put(out, click(1.3), 0, 0.12)
    put(out, click(1.1), end - 0.06, 0.10)
    return out


def far_dead(seconds):
    """Several of the dead, some way off, all at once."""
    out = np.zeros(int(RATE * seconds))
    for _ in range(7):
        long = dice().uniform(0.9, 1.6)
        low = dice().uniform(80, 150)
        made = throat(long, [low, low * 1.5, low * 1.3, low * 0.8], 0.8, ["uh", "ah", "er"], 0.8, 1.4) * swell(int(RATE * long), 0.2, 0.5)
        put(out, made, dice().uniform(0, seconds - long), dice().uniform(0.3, 1.0))
    far = np.zeros(len(out))
    for _ in range(9):
        put(far, out, dice().uniform(0.03, 0.4), dice().uniform(0.1, 0.35))
    return eq(out * 0.5 + far, 90, 1500)


# What a shot leaves behind it, by where it was fired

def echoes():
    for kind, length, bright, seconds in (("light", 0.40, 1800, 0.09), ("middle", 0.68, 1700, 0.16), ("heavy", 1.05, 1500, 0.26)):
        for title in takes("open_" + kind, 3):
            save(title, land_tail(length, bright, seconds), -4.0, 0, 0.35, 15.0, True)
        for title in takes("room_" + kind, 2):
            save(title, room_tail(0.55, bright * 1.8, 0.09 + seconds * 0.12), -4.0, 0, 0.10, 14.0)
        for title in takes("under_" + kind, 2):
            save(title, tunnel_tail(2.3, bright * 1.1, 0.42 + seconds * 0.4), -4.0, 0, 0.5, 14.0, True)


def land_tail(length, bright, seconds):
    """Rolls away over open ground: the near ground at once, then one slope and tree line after another."""
    length = length * 1.7 + 0.9
    n = int(RATE * length)
    t = clock(length)
    out = noise(n, 80, bright, 1.0) * np.exp(-t / (seconds * 1.1)) * 0.6 + noise(n, 50, 380, 1.0) * np.exp(-t / (seconds * 2.4)) * 0.6
    at = near(0.07, 0.3)
    while at < length * 0.7:
        far = at / length
        size = clock(0.12 + 0.5 * far)
        dull = max(260.0, bright * (1 - far) ** 2.2)
        wide = 0.012 + 0.09 * far
        put(out, noise(len(size), 70, dull, 1.0) * np.exp(-((size - wide * 2) / wide) ** 2), at, near(0.75, 0.35) * (1 - far) ** 2.4)
        at += dice().uniform(0.06, 0.20)
    return out * np.minimum(1, t / 0.014)


def room_tail(length, bright, seconds):
    """Walls within reach: hard slaps too close together to count, gone at once."""
    n = int(RATE * length)
    t = clock(length)
    out = noise(n, 160, min(bright, 9000), 1.0) * np.exp(-t / seconds) * 0.6
    for at in np.sort(dice().uniform(0.004, 0.07, 14)):
        put(out, noise(int(RATE * 0.012), 250, bright * 1.4, 1.0) * np.exp(-clock(0.012) / 0.003), at, np.exp(-at / 0.045))
    ring_out = 0.12 * sum(np.sin(2 * np.pi * near(hz, 0.08) * t) * np.exp(-t / 0.11) for hz in (96, 141, 188))
    return (out + ring_out) * np.minimum(1, t / 0.002)


def tunnel_tail(length, bright, seconds):
    """Concrete all round and far ahead: it booms, flutters and takes its time to leave."""
    n = int(RATE * length)
    t = clock(length)
    flutter = 1 + 0.5 * np.sin(2 * np.pi * near(13, 0.1) * t) * np.exp(-t / 0.5)
    out = noise(n, 70, 900, 1.0) * np.exp(-t / seconds) * flutter + noise(n, 600, max(bright, 1200), 1.0) * np.exp(-t / (seconds * 0.4)) * 0.55
    for hz in (61, 84, 118):
        out += 0.35 * np.sin(2 * np.pi * near(hz, 0.05) * t + dice().random() * 6) * np.exp(-t / (seconds * 0.9))
    return out * np.minimum(1, t / 0.006)


# What runs for as long as it is on. Every loop meets its own start.

def loops():
    def loop(name, loudness, make):
        S.rng = np.random.default_rng(zlib.crc32(name.encode()))
        if not S.ONLY or name.startswith(S.ONLY):
            endless(name, make(), loudness)

    def fire():
        n = RATE * 7
        out = noise(n, 50, 340, 1.0) * around(n, ((3, 1.0), (7, 0.8), (17, 0.7), (29, 0.4)), 0.45) + 0.12 * noise(n, 900, 5200, 1.0) * around(n, ((5, 1.0), (13, 0.8), (31, 0.6)), 0.3)
        for _ in range(95):
            snap = noise(int(RATE * 0.02), 900, 9000) * np.exp(-clock(0.02) / dice().uniform(0.0008, 0.004))
            np.add.at(out, (int(dice().integers(n)) + np.arange(len(snap))) % n, snap * dice().uniform(0.3, 2.6) ** 1.5)
        return out

    def furnace():
        n = RATE * 6
        return noise(n, 45, 260, 1.0) * around(n, ((3, 1.0), (11, 0.7), (23, 0.5)), 0.65) + 0.30 * noise(n, 300, 1700, 1.0) * around(n, ((7, 1.0), (19, 0.6)), 0.5) + 0.35 * hum(6, 47, ((1, 1.0), (2, 0.4)))

    def drip_water():
        n = RATE * 12
        out = 0.10 * noise(n, 700, 4200, 1.0) * around(n, ((2, 1.0), (5, 0.6)), 0.5) + 0.06 * noise(n, 60, 300, 1.0)
        for _ in range(260):
            hz = np.exp(dice().uniform(np.log(420), np.log(1900)))
            t = clock(0.05)
            np.add.at(out, (int(dice().integers(n)) + np.arange(len(t))) % n, np.sin(2 * np.pi * (hz * t + hz * 4 * t * t)) * np.exp(-t / 0.009) * np.minimum(1, t / 0.001) * dice().uniform(0.05, 0.5))
        for _ in range(7):
            # One drop from the roof into standing water, and the length of the tunnel answering it.
            hz = dice().uniform(700, 1300)
            t = clock(0.06)
            drip = np.sin(2 * np.pi * (hz * t + hz * 6 * t * t)) * np.exp(-t / 0.012) * np.minimum(1, t / 0.001)
            first = int(dice().integers(n))
            for k in range(9):
                np.add.at(out, (first + int(RATE * 0.085 * k * near(1, 0.1)) + np.arange(len(t))) % n, eq(drip, 0, 3600 / (1 + 0.4 * k)) * 1.6 * 0.62 ** k)
        return out

    def below():
        n = RATE * 13
        out = noise(n, 38, 130, 1.0) * around(n, ((2, 1.0), (3, 0.6), (7, 0.3)), 0.45) + 0.20 * noise(n, 180, 620, 1.6) * around(n, ((3, 1.0), (4, 0.7)), 0.2) ** 2
        return out

    def rain():
        n = RATE * 9
        out = noise(n, 700, 7800, 0.8) * around(n, ((2, 1.0), (5, 0.5)), 0.85) + 0.35 * noise(n, 120, 700, 1.0)
        for _ in range(1500):
            drop_ = noise(int(RATE * 0.006), 900, 9000) * np.exp(-clock(0.006) / 0.0012)
            np.add.at(out, (int(dice().integers(n)) + np.arange(len(drop_))) % n, drop_ * dice().uniform(0.5, 3.0))
        return out

    def winch():
        # A geared motor under load, its pawl clicking over the teeth.
        n = RATE * 2
        out = hum(2, 59, ((1, 0.5), (2, 1.0), (3, 0.35), (4, 0.3), (8, 0.12), (17, 0.10)), 0.9, 500, 4200)
        for k in range(68):
            tick = struck("steel", near(1500, 0.05), 0.03, 6000, 0.2, 0.3)
            np.add.at(out, (int(k * n / 68) + np.arange(len(tick))) % n, tick * near(0.8, 0.2) * out.std() * 2.2)
        return out

    def trolley():
        # Two small wheels on a steel cable: the cable sings, the wheels hiss, and each strand is a tap.
        n = RATE * 3
        out = noise(n, 900, 6500, 1.0) * around(n, ((81, 1.0), (54, 0.5), (7, 0.4)), 0.35) + 0.6 * noise(n, 180, 700, 1.0) * around(n, ((27, 1.0), (5, 0.6)), 0.4)
        t = np.arange(n) / RATE
        for hz, level in ((412, 0.22), (697, 0.12), (1236, 0.10), (1903, 0.05)):
            out += level * out.std() * np.sin(2 * np.pi * hz * t + 0.8 * np.sin(2 * np.pi * 27 * t)) * (0.7 + 0.3 * np.sin(2 * np.pi * 2 * t))
        return out

    loop("grapple_loop", -18, winch)
    loop("zip_loop", -18, trolley)
    loop("rush_loop", -18, lambda: noise(RATE * 6, 90, 900, 1.0) * around(RATE * 6, ((2, 1.0), (5, 0.7), (11, 0.4)), 0.4) + 0.3 * noise(RATE * 6, 900, 3800, 1.0) * around(RATE * 6, ((3, 1.0), (7, 0.8)), 0.4))
    loop("fire_loop", -21, fire)
    loop("furnace_loop", -19, furnace)
    loop("flare_loop", -20, lambda: noise(RATE * 5, 1300, 9000, 0.9) * around(RATE * 5, ((9, 1.0), (23, 0.8), (57, 0.7)), 0.55) + 0.7 * noise(RATE * 5, 180, 900, 1.0) * around(RATE * 5, ((13, 1.0), (37, 0.8)), 0.4))
    loop("engine_loop", -18, lambda: engine(6, 27, 86))
    loop("engine_big_loop", -18, lambda: engine(6, 17, 60, 0.10, 0.35))
    loop("mains_loop", -20, lambda: hum(4, 60, ((2, 1.0), (4, 0.45), (6, 0.30), (8, 0.10), (12, 0.08)), 0.10, 400, 3000))
    loop("drain_loop", -23, drip_water)
    loop("below_loop", -21, below)
    loop("rain_loop", -18, rain)


def storm():
    def thunder(length, crack):
        n = int(RATE * length)
        t = clock(length)
        out = noise(n, 30, 160, 1.0) * np.exp(-t / (length * 0.28)) * np.minimum(1, t / (0.02 if crack else 0.7)) * (0.55 + 0.45 * wander(n, 3)) * 1.3
        at = 0.0 if crack else 0.3
        while at < length * 0.75:
            size = clock(dice().uniform(0.5, 1.3))
            peal = noise(len(size), 35, max(150.0, 900 * (1 - at / length)) if crack else 260, 1.0) * np.minimum(1, size / 0.06) * np.exp(-size / near(0.28, 0.3))
            put(out, peal, at, dice().uniform(0.3, 1.0) * (1 - at / length))
            at += dice().uniform(0.12, 0.65)
        if crack:
            # The channel is kilometres long, so its near end is heard first, as a ragged tearing.
            for k in range(9):
                size = clock(0.12)
                put(out, noise(len(size), 250, 9500, 0.8) * np.exp(-size / dice().uniform(0.006, 0.03)), dice().uniform(0, 0.28), dice().uniform(0.5, 1.6))
        return out

    for title in takes("thunder_near", 2):
        save(title, thunder(7.0, True), -1.5, 0, 0.9, 11.5)
    for title in takes("thunder_far", 2):
        save(title, eq(thunder(8.0, False), 0, 420), -4.0, 0, 1.2, 12.5, True)


def pods():
    for title in takes("pod_door", 2):
        save(title, close_by(mix(1.1, (hiss_off(0.35), 0, 0.5), (spin(0.7, [70, 150, 150, 90], None, 0.3, 0.08) * swell(int(RATE * 0.7), 0.1, 0.15), 0.06, 0.32), (drag(0.6, 200, 1500, 40), 0.08, 0.22), (struck("plate", 120, 0.4, 1200, 1.0, 0.3), 0.72, 0.9))), -4, 0, 0.05, 14)
    for title in takes("pod_pass", 2):
        # The air it pushes ahead of it through the tube, and the pod itself behind that.
        n = int(RATE * 2.4)
        place = np.linspace(0, 1, n)
        push = np.exp(-((place - 0.32) / 0.16) ** 2)
        out = noise(n, 60, 520, 1.0) * push + noise(n, 400, 3200, 1.0) * push ** 2.5 * 0.5
        out += spin(2.4, [230, 260, 210, 150, 120], None, 0.2, 0.05) * push ** 1.5 * 0.16
        save(title, out, -3, 0, 0.4, 12)
    title = "pod_ride"
    S.rng = np.random.default_rng(zlib.crc32(title.encode()))
    if not S.ONLY or title.startswith(S.ONLY):
        n = int(RATE * 7.4)
        place = np.linspace(0, 1, n)
        speed = np.minimum(1, place / 0.25) * np.minimum(1, (1 - place) / 0.22)
        out = noise(n, 50, 300, 1.0) * (0.25 + 0.75 * speed) * 0.8 + noise(n, 500, 2800, 1.0) * speed ** 2 * 0.30
        out += spin(7.4, [30, 120, 176, 180, 180, 178, 110, 30], None, 0.15, 0.03) * (0.3 + 0.7 * speed) * 0.24
        at = 0.6
        while at < 6.8:
            # A joint in the tube, under both ends of the pod.
            put(out, thump(90, 52, 0.03, 300), at, 0.5)
            put(out, thump(90, 52, 0.03, 300), at + 0.09, 0.35)
            at += 0.55 / max(0.35, speed[int(at / 7.4 * n)])
        save(title, out, -4, 0, 0.35, 13, True)
    for title in takes("grate", 2):
        # Iron lifted off its seat, dragged over stone and dropped flat.
        save(title, close_by(mix(1.7, (struck("plate", 210, 0.5, 2600, 0.5, 0.5), 0, 0.7), (drag(0.62, 180, 2600, 44, 120), 0.10, 0.6), (struck("plate", 132, 0.9, 2000, 1.3, 0.8), 0.78, 1.0), (rattle("plate", 150, 0.6, 3, 0.10, 0.10), 0.78, 0.35))), -3, 0, 0.05, 14)
    for title in takes("shut_iron", 1):
        save(title, close_by(struck("plate", 96, 1.2, 1500, 1.4)), -3, 0, 0.05, 14)


# Animals. The mouths are shorter or longer than a person's, so their resonances sit elsewhere.
S.VOWELS.update({
    "dog": (620, 1500, 2700), "dog wide": (900, 1750, 3100), "dog shut": (380, 1250, 2500), "dog nose": (300, 1900, 3400), "hound": (520, 1050, 2600),
    "bear": (260, 760, 1500), "bear wide": (430, 980, 1900), "pig": (420, 1500, 2600), "pig wide": (850, 2100, 3300), "crow": (1150, 1900, 3400), "crow wide": (1500, 2250, 3900)})


def animals():
    """Calls: how many takes, how long, the pitch along the way, how uneven, the shape of the mouth, how much air, how hard,
    and how loud along the way as [share of its length, 0 to 1]."""
    calls = {
        "bark": (5, 0.21, [330, 560, 470, 250], 0.50, ["dog", "dog wide", "dog shut"], 0.75, 2.4, [(0, 0), (0.04, 1), (0.45, 0.75), (0.75, 0.16), (1, 0)]),
        "bay": (3, 1.15, [300, 520, 560, 540, 400], 0.22, ["dog shut", "hound", "hound", "dog shut"], 0.35, 1.8, [(0, 0), (0.05, 0.9), (0.6, 1), (0.85, 0.5), (1, 0)]),
        "growl": (3, 1.25, [62, 74, 82, 66], 0.55, ["dog shut", "dog", "dog shut"], 1.1, 1.2, [(0, 0), (0.18, 0.6), (0.7, 1), (1, 0)]),
        "snarl": (3, 0.55, [105, 170, 150, 90], 0.75, ["dog", "dog wide", "dog"], 1.3, 2.2, [(0, 0), (0.08, 1), (0.6, 0.7), (1, 0)]),
        "whine": (3, 0.70, [620, 860, 940, 600], 0.06, ["dog nose", "dog shut"], 0.18, 0.7, [(0, 0), (0.15, 0.8), (0.6, 0.9), (1, 0)]),
        "howl": (3, 3.0, [230, 400, 450, 445, 430, 390, 260], 0.08, ["dog shut", "hound", "hound", "dog shut"], 0.22, 1.0, [(0, 0), (0.14, 0.7), (0.6, 1), (0.82, 0.55), (1, 0)]),
        "huff": (3, 0.55, [58, 50, 44], 0.90, ["bear", "bear"], 2.6, 1.1, [(0, 0), (0.05, 1), (0.36, 0.25), (0.48, 0.7), (1, 0)]),
        "roar": (3, 1.55, [78, 128, 118, 96, 58], 0.70, ["bear", "bear wide", "bear wide", "bear"], 1.3, 2.4, [(0, 0), (0.08, 1), (0.6, 0.85), (1, 0)]),
        "grunt": (4, 0.32, [92, 78, 64], 0.65, ["pig", "bear wide"], 1.0, 1.4, [(0, 0), (0.06, 1), (0.40, 0.35), (0.55, 0.7), (1, 0)]),
        "squeal": (3, 0.72, [420, 860, 980, 820, 460], 0.38, ["pig", "pig wide", "pig wide"], 0.8, 2.2, [(0, 0), (0.06, 1), (0.7, 0.8), (1, 0)]),
        "caw": (4, 0.36, [410, 520, 500, 390], 0.62, ["crow", "crow wide", "crow"], 1.1, 2.2, [(0, 0), (0.07, 0.9), (0.7, 0.8), (1, 0)]),
    }
    for name, (count, seconds, pitch, rough, path, breath, strain, loud) in calls.items():
        for title in takes("animal_" + name, count):
            long = near(seconds, 0.12)
            tuned = near(1.0, 0.06)
            made = throat(long, [hz * tuned * near(1, 0.03) for hz in pitch], rough, path, breath, strain)
            made = made * np.interp(np.linspace(0, 1, len(made)), *zip(*loud))
            if name in ("growl", "roar", "snarl"):
                made *= 0.75 + 0.25 * wander(len(made), 26)  # The flesh of the throat flaps too.
            out = np.zeros(len(made) + int(RATE * 0.12))
            put(out, eq(made, max(45, min(pitch) * 0.75), 1e6, 4.0), 0)
            save(title, close_by(out, 0.03, 0.12), -3, 0, 0.05, 14)
    for title in takes("animal_pant", 4):
        n = int(RATE * 0.62)
        t = clock(0.62)[:n]
        out = noise(n, 700, near(2600, 0.1), 1.0) * np.exp(-((t - 0.13) / 0.055) ** 2) + noise(n, 1100, near(3900, 0.1), 1.0) * np.exp(-((t - 0.40) / 0.06) ** 2) * 0.55
        save(title, out, -6, 0, 0.05, 14)
    for title in takes("animal_snort", 3):
        # Air blown out hard through a wet nose that flutters.
        n = int(RATE * 0.45)
        t = clock(0.45)[:n]
        flutter = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(np.linspace(near(46, 0.1), 24, n)) / RATE)
        out = noise(n, 350, near(3600, 0.1), 0.8) * np.minimum(1, t / 0.012) * np.exp(-t / 0.12) * flutter
        save(title, close_by(out), -4, 0, 0.05, 14)
    for title in takes("animal_flap", 3):
        n = int(RATE * 0.75)
        out = np.zeros(n)
        at = 0.0
        for k in range(5):
            put(out, whoosh(0.12, 180, near(1900, 0.15), 0.4, 0.22), at, 1.0 - 0.15 * k)
            at += near(0.125, 0.08)
        save(title, out, -5, 0, 0.06, 14)
    for title in takes("animal_paws_hard", 5):
        # Pads give no knock to speak of. It is the claws that are heard.
        out = mix(0.09, (thump(170, 90, 0.012, 1500, 0.8), 0, 0.5))
        for _ in range(int(dice().integers(2, 4))):
            put(out, click(near(1.9, 0.15), 0.0), dice().uniform(0, 0.022), dice().uniform(0.15, 0.4))
        save(title, out, -6, 0, 0.03, 14)
    for title in takes("animal_paws_soft", 5):
        n = int(RATE * 0.10)
        save(title, mix(0.12, (thump(130, 66, 0.016, 900, 0.8), 0, 0.8), (grains(n, 900, 5200, 22, 0.02), 0.004, 0.35)), -6, 0, 0.03, 14)


# The recordings in ../sfx that the game still plays as they are, with what is under hearing taken out,
# room left above their peaks, and an end that does not click.

def cleaned():
    for name, peak in (("gunsmith_snap", -4), ("impact_steel", -3), ("melee_swing_light", -5), ("melee_swing_heavy", -4), ("melee_hit_blade", -3), ("melee_hit_wood_bat", -3),
            ("melee_hit_metal_crowbar", -3), ("melee_hit_axe_chop", -3), ("armor_kevlar", -3), ("armor_helmet", -3), ("armor_break", -3), ("ui_click", -6), ("ui_hover", -8)):
        if not S.ONLY or name.startswith(S.ONLY):
            S.rng = np.random.default_rng(1)
            sound = eq(take(name), 90 if name.startswith("ui") else 45)
            level = by_ear(take(name))
            if name == "melee_hit_axe_chop":
                sound = eq(sound, 80) + 0.0
                sound = sound / np.abs(sound).max() + mix(len(sound) / RATE, (struck("wood", 210, 0.2, 3600, 0.9), 0, 0.5), (bones(0.2, 3), 0.004, 0.3))
            if name == "melee_hit_wood_bat":
                sound = sound / np.abs(sound).max() + mix(len(sound) / RATE, (struck("bar", 390, 0.25, 2600, 0.6, 0.3), 0, 0.5), (thump(150, 66, 0.035, 1200), 0, 0.8))
            save(name, sound, peak, 0, 0.06, None, False, level)


if __name__ == "__main__":
    for table in (household, machines, bodies, rounds, people):
        everything(table())
    echoes()
    loops()
    storm()
    pods()
    animals()
    cleaned()
