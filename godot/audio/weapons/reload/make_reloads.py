"""Every weapon's own reload sounds, made from nothing. python3 make_reloads.py plans.json [weapon ...]

Each gun is described by its parts: what they are made of, how big they are and how long they ring.
A contact is those parts struck together, so an AK rattles, a Glock clicks and the .50 clangs.
plans.json comes from tools/dump_reloads.gd. It gives how long each stroke takes, and the stop at
the end of a stroke lands exactly there. Magazines, shells and rounds go home 85 ms into their clip
(_hit in reload_plans.gd). Each clip has its own seed, so changing one leaves the rest as they were.
"""
import json
import os
import sys
import zlib

import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, sosfilt

SR = 44100
HOME = os.path.dirname(os.path.abspath(__file__))
LEAD = 0.085
BAR = (1.0, 2.757, 5.404, 8.933, 13.34)  # A free bar: bolts, slides, handles.
PLATE = (1.0, 1.52, 1.94, 2.71, 3.34, 4.17, 5.06, 6.48, 8.0)  # Receivers and covers.
BOX = (1.0, 1.36, 1.83, 2.44, 3.12, 3.87, 5.15, 6.7)  # Magazines and shells: thin walls.

# Pitch in Hz and ring in seconds of the receiver, the moving action and the magazine, then how heavy
# it all is from 0 to 1, how loose, and what the magazine is made of.
GUNS = {
    "glock": dict(frame=(1250, .010), bolt=(2150, .030), mag=(1560, .010), heft=.18, loose=.15, made="poly"),
    "deagle": dict(frame=(980, .040), bolt=(1240, .052), mag=(1180, .030), heft=.45, loose=.12, made="steel"),
    "revolver": dict(frame=(1420, .055), bolt=(1880, .060), mag=(2300, .030), heft=.35, loose=.10, made="steel"),
    "m4": dict(frame=(940, .024), bolt=(1540, .028), mag=(980, .012), heft=.32, loose=.35, made="poly", spring=1.0),
    "rattler": dict(frame=(1120, .020), bolt=(1720, .024), mag=(1190, .010), heft=.26, loose=.22, made="poly"),
    "mpx": dict(frame=(1210, .018), bolt=(1960, .020), mag=(1520, .009), heft=.20, loose=.18, made="poly"),
    "mp5": dict(frame=(1040, .030), bolt=(1660, .036), mag=(1450, .030), heft=.26, loose=.16, made="steel"),
    "aug": dict(frame=(700, .014), bolt=(1610, .026), mag=(900, .010), heft=.34, loose=.10, made="poly"),
    "tavor": dict(frame=(760, .016), bolt=(1560, .028), mag=(930, .011), heft=.33, loose=.12, made="poly"),
    "mp7": dict(frame=(1330, .016), bolt=(2120, .020), mag=(1640, .009), heft=.19, loose=.24, made="poly"),
    "m18": dict(frame=(1160, .014), bolt=(2010, .034), mag=(1480, .018), heft=.20, loose=.12, made="poly"),
    "m1911": dict(frame=(1290, .050), bolt=(1620, .062), mag=(1750, .038), heft=.34, loose=.14, made="steel"),
    "ruger22": dict(frame=(1380, .030), bolt=(2320, .026), mag=(1820, .008), heft=.16, loose=.20, made="poly"),
    "mini14": dict(frame=(820, .044), bolt=(1180, .050), mag=(860, .040), heft=.42, loose=.45, made="steel"),
    "lever3030": dict(frame=(980, .046), bolt=(1320, .052), mag=(2050, .018), heft=.40, loose=.35, made="steel"),
    "honeybadger": dict(frame=(900, .022), bolt=(1500, .026), mag=(1020, .011), heft=.30, loose=.22, made="poly", spring=.8),
    "galil": dict(frame=(780, .036), bolt=(1120, .042), mag=(900, .011), heft=.44, loose=.34, made="poly"),
    "mp9": dict(frame=(1260, .015), bolt=(2040, .019), mag=(1600, .009), heft=.18, loose=.20, made="poly"),
    "staccato": dict(frame=(1240, .038), bolt=(1820, .050), mag=(1640, .030), heft=.28, loose=.08, made="steel"),
    "mcx_spear": dict(frame=(760, .030), bolt=(1060, .038), mag=(880, .012), heft=.46, loose=.24, made="poly"),
    "vss": dict(frame=(880, .030), bolt=(1280, .036), mag=(1120, .026), heft=.34, loose=.28, made="steel"),
    "ksg": dict(frame=(700, .024), bolt=(860, .034), mag=(620, .008), heft=.50, loose=.45, made="poly"),
    "spas12": dict(frame=(690, .040), bolt=(980, .046), mag=(640, .008), heft=.60, loose=.45, made="steel"),
    "uzi": dict(frame=(830, .045), bolt=(690, .034), mag=(1370, .034), heft=.42, loose=.50, made="steel", spring=.5),
    "scar": dict(frame=(800, .028), bolt=(1090, .036), mag=(850, .028), heft=.45, loose=.25, made="steel"),
    "ak": dict(frame=(640, .055), bolt=(960, .058), mag=(740, .046), heft=.50, loose=.85, made="steel"),
    "svch": dict(frame=(730, .034), bolt=(1150, .044), mag=(1010, .032), heft=.48, loose=.40, made="steel"),
    "cal50": dict(frame=(350, .070), bolt=(505, .075), mag=(465, .042), heft=1.0, loose=.30, made="steel", spring=.8),
    "bolt": dict(frame=(1080, .038), bolt=(1430, .062), mag=(1900, .030), heft=.40, loose=.10, made="steel"),
    "lmg_tan": dict(frame=(470, .052), bolt=(880, .050), mag=(410, .013), heft=.80, loose=.70, made="poly"),
    "mossberg": dict(frame=(760, .030), bolt=(900, .038), mag=(620, .008), heft=.52, loose=.65, made="poly"),
    "mac1014": dict(frame=(860, .028), bolt=(1210, .036), mag=(660, .008), heft=.44, loose=.20, made="poly"),
    "pipe_shotgun": dict(frame=(690, .034), bolt=(1120, .052), mag=(640, .008), heft=.46, loose=.95, made="steel"),
    "sawed_off": dict(frame=(610, .042), bolt=(770, .046), mag=(590, .008), heft=.58, loose=.80, made="poly"),
    "crossbow": dict(frame=(520, .014), bolt=(1300, .026), mag=(1700, .012), heft=.30, loose=.20, made="poly"),
    "bow": dict(frame=(640, .012), bolt=(1500, .022), mag=(2100, .010), heft=.14, loose=.15, made="poly"),
    "rpg": dict(frame=(235, .085), bolt=(560, .050), mag=(330, .040), heft=.85, loose=.30, made="steel"),
    "m79": dict(frame=(560, .050), bolt=(840, .050), mag=(390, .024), heft=.55, loose=.18, made="steel"),
    "mgl": dict(frame=(430, .036), bolt=(980, .040), mag=(370, .022), heft=.70, loose=.30, made="steel"),
    "chainsaw": dict(frame=(420, .012), bolt=(700, .020), mag=(500, .010), heft=.70, loose=.60, made="poly"),
}


def when(seconds):
    return np.arange(int(seconds * SR)) / SR


def band(x, low, high):
    high = min(high, 19000.0)
    return sosfilt(butter(2, [low, high], "band", fs=SR, output="sos"), x)


def put(on, piece, at, gain=1.0):
    i = max(0, int(at * SR))
    n = min(len(piece), len(on) - i)
    if n > 0:
        on[i:i + n] += piece[:n] * gain


def struck(rng, pitch, ring, shape=PLATE, contact=0.00025, grit=.35):
    """One part hit once. A harder, shorter contact wakes more of its high notes."""
    t = when(min(.5, ring * 7 + .03))
    x = np.zeros(len(t))
    for i, ratio in enumerate(shape):
        f = pitch * ratio * rng.uniform(.965, 1.035)
        if f > 16000:
            break
        level = rng.uniform(.55, 1.0) / (1.0 + (f * contact * 2.2) ** 2) / (1 + .18 * i)
        x += level * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.3)) * np.exp(-t / (ring / (1 + (f / 5200.0) ** .9)))
    x *= 1 - np.exp(-t / max(contact, .00006))
    snap = band(rng.standard_normal(len(t)), 1200, .55 / contact + 3000) * np.exp(-t / (contact * 5 + .0012))
    return x / np.abs(x).max() * (1 - grit) + snap / np.abs(snap).max() * grit


def thump(rng, heft):
    """The weight behind it, felt more than heard."""
    t = when(.09)
    f = 210 - 110 * heft
    return np.sin(2 * np.pi * f * t * (1 + .5 * np.exp(-t * 60))) * np.exp(-t * (62 - 26 * heft)) * (1 - np.exp(-t * 900))


def slide(rng, seconds, low, high, rough=0.0, rise=.5):
    """Something running along something else, loudest when it is quickest."""
    t = when(seconds)
    u = t / max(seconds, .001)
    speed = np.sin(np.pi * np.clip(u, 0, 1) ** (.75 if rise < .5 else 1.15)) ** .8
    x = band(rng.standard_normal(len(t)), low, high)
    x /= np.abs(x).max() + 1e-9
    if rough:
        grain = np.interp(t, np.linspace(0, seconds, max(3, int(seconds * 420))), rng.uniform(0, 1, max(3, int(seconds * 420))))
        x *= 1 - rough + rough * grain * 1.6
    return x * speed


def rattle(rng, seconds, pitch, ring, count, shape=BOX):
    """Rounds or loose parts knocking about: many small hits, fewer as it settles."""
    x = np.zeros(int((seconds + .12) * SR))
    for i in range(count):
        put(x, struck(rng, pitch * rng.uniform(.8, 1.5), ring, shape, .00012, .3), rng.beta(1.1, 2.0) * seconds, rng.uniform(.15, 1.0))
    return x


def twang(rng, seconds, pitch):
    """A long spring let go inside its tube."""
    t = when(seconds)
    x = np.zeros(len(t))
    for i in range(1, 15):
        f = pitch * i * (1 + .004 * i * i)
        x += np.sin(2 * np.pi * f * t + rng.uniform(0, 6.3)) * np.exp(-t * (13 + 3.5 * i)) / i ** .6
    return x / np.abs(x).max() * (1 + .5 * np.sin(2 * np.pi * 27 * t)) / 1.5


def tilt(x, heft):
    """Big parts stay in contact longer and take the edge off their own sound."""
    dark = sosfilt(butter(1, 5200 - 3900 * heft, "low", fs=SR, output="sos"), x)
    return dark + (.42 - .30 * heft) * (x - dark)


def cloth(rng, seconds, low=260, high=2600):
    return slide(rng, seconds, low, high, .75)


def make(kind, cue, stroke, seed):
    g = GUNS[kind]
    rng = np.random.default_rng(seed)
    frame, bolt, mag, heft, loose = g["frame"], g["bolt"], g["mag"], g["heft"], g["loose"]
    poly = g["made"] == "poly"
    soft = .00042 if poly else .00016  # How long plastic and steel stay in contact.
    x = np.zeros(int(1.3 * SR))
    hit = lambda part, at, gain=1.0, shape=PLATE, contact=.0002, grit=.32: put(x, struck(rng, part[0], part[1], shape, contact, grit), at, gain)

    if cue == "lift":  # The gun comes up: cloth, a sling and whatever is loose on it.
        put(x, cloth(rng, .17 + .10 * heft), 0, .55)
        for i in range(1 + int(loose * 4)):
            hit(frame, rng.uniform(.02, .16), rng.uniform(.10, .30), contact=.0004)
        return x, -17 + 4 * heft
    if cue == "hold":  # A palm closes on the fore-end.
        put(x, cloth(rng, .06, 300, 1800), 0, .5)
        put(x, thump(rng, heft), .018, .8)
        hit(frame, .020, .40, contact=.0009, grit=.5)
        for i in range(int(loose * 4)):
            hit(frame, .03 + rng.uniform(0, .05), rng.uniform(.06, .2), contact=.0003)
        return x, -14 + 4 * heft
    if cue == "dry":  # The hammer or striker falls on nothing.
        hit((bolt[0] * 1.6, bolt[1] * .6), 0, 1.0, BAR, .00009)
        hit(frame, .0008, .55, contact=.0002)
        hit(bolt, .004, .25, BAR, .0002)
        put(x, thump(rng, heft), 0, .25)
        return x, -11 + 2 * heft
    if cue == "grab":  # Out of the pouch, with what is in it.
        put(x, cloth(rng, .15, 350, 3400), 0, .8)
        full = {"revolver": 5, "bolt": 3, "crossbow": 1, "rpg": 1, "m79": 1, "pipe_shotgun": 1, "mgl": 2}.get(kind, 2 if kind in ("mossberg", "mac1014", "spas12", "sawed_off") else 6)
        put(x, rattle(rng, .09, mag[0] * 1.7, mag[1] * .6, full), .05, .45)
        return x, -15 + 3 * heft
    if cue.startswith("mag_out"):
        # The catch, the walls let go, then the slide out of the well.
        hit(bolt, 0, .55, BAR, .00012)
        hit(mag, .014, .75, BOX, soft)
        put(x, slide(rng, .13 + .06 * heft, 500 if not poly else 380, 5200 if not poly else 3000, .4, .2), .016, .42)
        put(x, rattle(rng, .10, mag[0] * 1.9, mag[1] * .5, 4 + int(5 * loose)), .03, .30)
        put(x, thump(rng, heft), .010, .35)
        return x, -11 + 3 * heft
    if cue == "mag_hook":  # The toe finds its notch.
        hit(mag, 0, .8, BOX, soft)
        hit(frame, .004, .35, contact=.0003)
        return x, -13 + 3 * heft
    if cue.startswith("mag_in"):
        # Up the well, home against the stop, and the catch snaps over a moment later.
        put(x, slide(rng, LEAD, 480 if not poly else 360, 5600 if not poly else 3200, .5), 0, .40)
        hit(mag, .012, .20, BOX, soft)
        hit(mag, LEAD, 1.0, BOX, soft, .38)
        hit(frame, LEAD + .0015, .70, contact=soft * 1.2)
        put(x, thump(rng, heft), LEAD, .55 + .55 * heft)
        hit(bolt, LEAD + .011 + .006 * heft, .62, BAR, .00011)
        put(x, rattle(rng, .07, mag[0] * 2.0, mag[1] * .5, 3 + int(6 * loose)), LEAD + .012, .28)
        return x, -5 + 4 * heft
    if cue == "mag_pat":
        put(x, thump(rng, heft), 0, .9)
        hit(mag, 0, .7, BOX, .0008, .5)
        hit(frame, .003, .35, contact=.0005)
        put(x, rattle(rng, .04, mag[0] * 1.8, mag[1] * .5, 2 + int(4 * loose)), .006, .25)
        return x, -10 + 3 * heft
    if cue == "mag_land":  # It strikes the ground, tips over and lies still.
        at, gain = 0.0, 1.0
        for i in range(4):
            hit((mag[0] * rng.uniform(.9, 1.2), mag[1] * 1.5), at, gain, BOX, soft * 1.4, .3)
            put(x, rattle(rng, .03, mag[0] * 2.1, mag[1] * .5, 3), at, gain * .35)
            put(x, thump(rng, heft * .6), at, gain * .5)
            at += (.115 + .05 * heft) * (.62 ** i) * rng.uniform(.9, 1.1)
            gain *= .52
        return x, -12 + 4 * heft
    if cue.startswith(("charge_back", "bolt_open", "pump_back")):
        lead = 0.0
        if cue == "bolt_open":  # The handle is lifted off its lug first.
            lead = stroke[0]
            hit(bolt, 0, .5, BAR, .0002)
            put(x, slide(rng, lead, 900, 5200, .3), 0, .28)
            hit(bolt, lead, .55, BAR, .00012)
        run = stroke[-1] - lead
        if run < .02:  # Already back: it only gives a little under the hand.
            hit(bolt, 0, .4, BAR, .0004)
            put(x, slide(rng, .07, 900, 5200, .4), .005, .5)
            return x, -16 + 3 * heft
        heavy = 380 + 700 * (1 - heft)
        hit(bolt, lead, .30, BAR, .0005)
        put(x, slide(rng, run, heavy, 6200, .35 + .4 * loose), lead, .50)
        if g.get("spring"):
            put(x, twang(rng, run + .08, 95 + 60 * (1 - heft)), lead, .16 * g["spring"])
        end = lead + run
        hit(bolt, end, .85, BAR, .00016)
        hit(frame, end + .001, .75, contact=.00022)
        put(x, thump(rng, heft), end, .3 + .5 * heft)
        put(x, rattle(rng, .05, frame[0] * 1.6, frame[1] * .7, 1 + int(5 * loose), PLATE), end + .008, .30)
        if cue == "pump_back":  # The old shell is thrown clear.
            hit((mag[0], .010), end + .012, .30, BOX, .0004)
        return x, -7 + 4 * heft
    if cue.startswith(("charge_forward", "bolt_close", "pump_forward")):
        run = max(stroke[0], .012)
        push = cue != "charge_forward" and not cue.startswith("charge_forward")
        put(x, slide(rng, run + .01, 420 + 700 * (1 - heft), 6800, .35 + .3 * loose), 0, .55 if push else .45)
        # A round is stripped off and chambered on the way.
        hit((mag[0] * 1.5, .012), run * .45, .32, BOX, .0002)
        hit(bolt, run, 1.0, BAR, .00013, .36)
        hit(frame, run + .0008, .95, contact=.00018)
        put(x, thump(rng, heft), run, .45 + .6 * heft)
        hit(bolt, run + .006, .40, BAR, .0001)
        if g.get("spring"):
            put(x, twang(rng, .34, 88 + 70 * (1 - heft)), run + .004, .20 * g["spring"])
        put(x, rattle(rng, .06, frame[0] * 1.7, frame[1] * .7, 1 + int(6 * loose), PLATE), run + .008, .30)
        if len(stroke) > 1:  # Bolt action: then the handle is turned down into its lug.
            down = stroke[-1]
            put(x, slide(rng, .08, 1000, 5400, .3), down - .08, .25)
            hit(bolt, down, .75, BAR, .00014)
            hit(frame, down + .001, .4, contact=.0004)
        return x, -4 + 4 * heft
    if cue in ("shell_in", "port_in"):  # Brass and plastic past the gate, and the stop springs behind it.
        port = cue == "port_in"
        put(x, slide(rng, LEAD, 420, 3600, .55), 0, .40)
        hit((mag[0], .008), LEAD * .25, .35, BOX, .0005)
        hit((mag[0] * 2.6, .016), LEAD, .85 if port else .55, BOX, .00016)
        hit(frame, LEAD + .001, .75 if port else .45, contact=.0003)
        if not port:
            hit(bolt, LEAD + .016, .85, BAR, .00013)
            hit(frame, LEAD + .018, .40, contact=.0002)
        put(x, thump(rng, heft), LEAD, .45)
        return x, -9 + 2 * heft
    if cue == "round_in":  # Pressed down past the lips, brass on steel.
        put(x, slide(rng, LEAD, 1400, 8000, .4), 0, .32)
        hit((3100, .034), LEAD * .3, .30, BOX, .00012)
        hit((2700, .038), LEAD, .80, BOX, .00012)
        hit(frame, LEAD + .002, .60, contact=.0002)
        hit(bolt, LEAD + .013, .40, BAR, .00015)
        return x, -9
    if cue == "belt":  # Links laid across the tray.
        put(x, rattle(rng, .34, 2500, .014, 16), 0, .9)
        put(x, rattle(rng, .30, 1100, .012, 6), .03, .5)
        hit(frame, .27, .6, contact=.0003)
        return x, -10
    if cue == "cover_open":
        end = stroke[-1]
        hit(bolt, 0, .7, BAR, .00012)
        hit(frame, .010, .55, contact=.0002)
        put(x, slide(rng, end - .02, 420, 2600, .7), .02, .28)
        hit(frame, end, .85, contact=.0004)
        put(x, rattle(rng, .08, frame[0] * 1.5, frame[1] * .8, 5, PLATE), end + .01, .35)
        return x, -7
    if cue == "cover_close":
        hit((frame[0] * .9, frame[1] * 1.2), 0, 1.0, contact=.00022)
        put(x, thump(rng, heft), 0, 1.1)
        hit(bolt, .009, .75, BAR, .0001)
        put(x, rattle(rng, .10, frame[0] * 1.6, frame[1] * .8, 6, PLATE), .014, .35)
        return x, -1
    if cue == "cylinder_open":
        end = stroke[-1]
        hit(bolt, 0, .7, BAR, .0001)
        for i in range(4):  # The ratchet ticks as it rolls out.
            hit((bolt[0] * 1.7, .010), .03 + (end - .04) * i / 4.0, .25, BAR, .0001)
        hit(frame, end, .85, contact=.00016)
        return x, -10
    if cue == "cylinder_eject":
        end = stroke[-1]
        put(x, slide(rng, end, 900, 6000, .4), 0, .4)
        hit(frame, end, .7, contact=.0003)
        put(x, rattle(rng, .11, 3300, .030, 9), end, .75)
        return x, -8
    if cue == "cases_land":  # Six brass cases on the ground.
        put(x, rattle(rng, .42, 3600, .042, 15), 0, 1.0)
        return x, -16
    if cue == "cylinder_load":  # Six at once, then the loader lets go.
        put(x, rattle(rng, .035, 2900, .022, 6), .03, .6)
        put(x, slide(rng, .08, 1200, 6000, .3), 0, .3)
        hit(frame, .085, .8, contact=.0003)
        hit((1500, .008), .15, .6, BOX, .0004)
        return x, -9
    if cue == "cylinder_close":
        run = max(stroke[0], .02)
        put(x, slide(rng, run, 800, 5200, .2), 0, .2)
        hit(frame, run, 1.0, contact=.00014)
        hit(bolt, run + .003, .8, BAR, .0001)
        put(x, thump(rng, heft), run, .7)
        return x, -5
    if cue == "crossbow_draw":  # Limbs and string take the strain: creaks that come slower and lower.
        end = stroke[-1]
        t = when(end)
        put(x, slide(rng, end, 180, 1500, .8, .2), 0, .22)
        at = .02
        while at < end:
            u = at / end
            hit((620 - 210 * u + rng.uniform(-40, 40), .013), at, .20 + .5 * u, BOX, .0007, .25)
            at += rng.uniform(.018, .034) * (1 + 1.2 * u)
        put(x, np.sin(2 * np.pi * np.cumsum(70 + 60 * (t / end) ** 2) / SR) * (t / end) ** 2 * np.minimum(1, (end - t) / .01), 0, .22)
        return x, -11
    if cue == "bow_draw":  # Cams roll and the limbs load, nearly without a sound.
        end = stroke[0]
        put(x, slide(rng, end, 260, 2300, .5, .3), 0, .30)
        for at in np.arange(.05, end, .085):
            hit((760 - 260 * at / end + rng.uniform(-30, 30), .010), at, .10 + .25 * at / end, BOX, .0008, .3)
        hit(frame, end, .30, contact=.0009)
        return x, -19
    if cue == "bow_shot":  # The string slaps home, the limbs thump, and the arrow hisses away.
        put(x, slide(rng, .030, 900, 5200, .2), 0, .55)
        hit((410, .020), .016, 1.0, BOX, .0007)
        put(x, twang(rng, .16, 92), .016, .34)
        put(x, thump(rng, .30), .016, .8)
        put(x, slide(rng, .16, 2600, 7600, .2, .1), .022, .16)
        return x, -8
    if cue == "crossbow_latch":
        hit(bolt, 0, 1.0, BAR, .00012)
        hit(frame, .002, .7, BOX, .0005)
        put(x, twang(rng, .22, 118), .004, .30)
        return x, -5
    if cue == "crossbow_seat":
        put(x, slide(rng, .07, 700, 4200, .3), 0, .5)
        hit((1500, .012), .06, .9, BOX, .0004)
        hit(bolt, .066, .35, BAR, .0002)
        return x, -11
    if cue == "rocket_slide":  # A fat round down a steel tube, which rings with it.
        end = .78
        put(x, slide(rng, end, 160, 1900, .6), 0, .8)
        for i in range(9):
            hit(frame, rng.uniform(.02, end - .05), rng.uniform(.08, .25), contact=.0010, grit=.2)
        hit(frame, end, .8, contact=.0006)
        put(x, thump(rng, 1.0), end, .9)
        return x, -7
    if cue == "rocket_lock":
        put(x, slide(rng, .09, 300, 2600, .5), 0, .5)
        hit(frame, .09, .9, contact=.0004)
        hit(bolt, .094, .8, BAR, .00016)
        put(x, thump(rng, 1.0), .09, .9)
        return x, -5
    if cue == "rocket_cock":  # The hammer's two clicks.
        hit((1900, .022), 0, .5, BAR, .00012)
        hit(bolt, .055, .9, BAR, .00012)
        return x, -10
    raise SystemExit("No sound for %s on the %s" % (cue, kind))


def strokes(plan, cue, at):
    """Seconds from a cue until the part it belongs to stops, from the plan's own tracks."""
    long = plan["seconds"]
    ends = {"back": 1.0, "open": 1.0, "eject": 1.0, "draw": 1.0}
    goal = next((v for word, v in ends.items() if word in cue), 0.0)
    names = {"cylinder_eject": ["eject"], "crossbow_draw": ["draw"], "cover_open": ["cover"], "cover_close": ["cover"], "bolt_open": ["lift", "action"], "bolt_close": ["action", "lift"],
             "cylinder_open": ["swing"], "cylinder_close": ["swing"]}.get(cue, ["pump", "handle", "action"])
    found = []
    for name in names:
        track = plan[name]
        if not track:
            continue
        for i in range(1, len(track)):
            if track[i][1] == goal != track[i - 1][1] and track[i][0] > at - .001:
                found.append((track[i][0] - at) * long)
                break
        if name in ("pump", "handle") and found:
            break
    return found or [0.0]


def main():
    plans = json.load(open(sys.argv[1]))
    only = sys.argv[2:]
    for kind in GUNS:
        if only and kind not in only:
            continue
        folder = os.path.join(HOME, kind)
        os.makedirs(folder, exist_ok=True)
        made = {"dry": [0.0]}
        if kind == "bow":
            made.update({"bow_draw": [.66], "bow_shot": [0.0]})
        for dry in "10":
            plan = plans["%s_%s" % (kind, dry)]
            for at, cue in plan["cues"]:
                if cue not in made and cue not in ("cord_pull", "saw_start"):  # Those two are whole engines, made with the saw's loops.
                    made[cue] = strokes(plan, cue, at)
        for cue, stroke in made.items():
            # What is heard several times in one reload is never the same twice.
            takes = 3 if cue in ("shell_in", "round_in") or cue == "grab" and kind in ("mossberg", "mac1014", "spas12", "sawed_off", "bolt", "mgl") else 1
            for take in range(takes):
                name = cue + ("_%d" % (take + 1) if take else "")
                x, level = make(kind, cue, stroke, zlib.crc32(("%s/%s" % (kind, name)).encode()))
                x = tilt(x, GUNS[kind]["heft"])
                heard = np.nonzero(np.abs(x) > np.abs(x).max() * .002)[0]
                x = x[:min(len(x), heard[-1] + 200)]
                x[-180:] *= np.linspace(1, 0, 180)
                # Levels are of the loudest 30 ms, so a dull clunk and a bright click of one weight match.
                power = np.convolve(band(x, 150, 9000) ** 2, np.ones(1323) / 1323, "same").max() ** .5
                x *= 10 ** ((level - 13) / 20) / power
                peak = np.abs(x).max()
                if peak > .97:
                    x = np.tanh(x / peak * 1.6) / np.tanh(1.6) * .97
                wavfile.write(os.path.join(folder, name + ".wav"), SR, (x * 32767).astype(np.int16))


main()
