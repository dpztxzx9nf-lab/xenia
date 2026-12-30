#!/usr/bin/env python3
"""Speaks the dispatcher's lines, who announces world events, bounties and attacks on bases.

Needs what voices.py needs. Clips are kept in --work, so only new or changed lines are spoken.

  python3 radio/dispatch.py --model DIR --work DIR

Writes godot/audio/radio/dispatch.ogg and godot/scripts/radio/dispatch_voice.gd. To add a line, put it
in LINES (or in PLACED, once for each place) and run this again.
"""
import argparse
import hashlib
import subprocess
from pathlib import Path

import numpy as np
import soundfile

GAME = Path(__file__).resolve().parent.parent / "godot"
RATE = 24000
SPACE = 0.35
LOUD = 0.13
VOICE, SPEED = "af_kore", 1.04
SET = "highpass=f=330,lowpass=f=3300,acompressor=threshold=0.08:ratio=5:attack=4:release=90"

PLACES = {
    "main_street": "Main Town", "camp": "the Trail Camp", "timber_lodge": "the Timber Lodge",
    "fire_lookout": "the Fire Lookout", "desert_rose_motel": "the Desert Rose Motel",
    "airfield": "the Red Mesa Airfield", "kelp_bay_port": "Kelp Bay Harbor", "lighthouse": "the Kelp Bay Lighthouse",
    "kelp_bay_city": "Kelp Bay City", "maple_heights": "Maple Heights", "millbrook": "Millbrook",
    "cinder_ridge": "the Cinder Ridge Mine", "silver_gulch": "Silver Gulch", "gull_cove": "Gull Cove",
}
STALLS = {**{k: PLACES[k] for k in ("desert_rose_motel", "airfield", "kelp_bay_port", "timber_lodge")},
          "station": "the Black Market Station"}
CRASHES = {k: PLACES[k] for k in ("camp", "airfield", "lighthouse")}
# What it is -> (the line, where it can be).
PLACED = {
    "drop": ("All stations. A heavy supply drop is coming in over {}. It lands in two minutes.", PLACES),
    "horde": ("All stations. A horde is on the road to {}. It gets there in two minutes.", PLACES),
    "crash": ("All stations. A cargo plane has gone down near {}. The hold is still full.", CRASHES),
    "sale": ("Word from the Black Market. The stall at {} is selling cheap, and not for long.", STALLS),
}
LINES = {
    "drop_over": "That supply drop has been opened.",
    "horde_over": "That horde is broken. Good work out there.",
    "horde_gone": "The horde has moved on.",
    "bounties": "There is new work on the bounty boards.",
    "target_down": "Target confirmed down. Collect at any board.",
    "raid_horde": "Warning. A horde is heading for your base.",
    "raid_raiders": "Warning. Raiders are heading for your base.",
    "raid_minute": "One minute. Get to your base.",
    "raid_held": "Your base held. Well done.",
    "raid_lost": "Your base was broken into.",
    "raid_relief": "A relief crate is on its way to your base.",
}


def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("--model", type=Path, required=True)
    ask.add_argument("--work", type=Path, required=True)
    args = ask.parse_args()
    args.work.mkdir(parents=True, exist_ok=True)
    from kokoro_onnx import Kokoro
    speaker = Kokoro(str(args.model / "k1.onnx"), str(args.model / "v1.bin"))
    said = {f"{what}_{pad}": line.format(name) for what, (line, where) in PLACED.items() for pad, name in where.items()}
    said.update(LINES)
    parts, table, at = [], [], 0.0
    for name, text in said.items():
        kept = args.work / (hashlib.sha1(f"{VOICE}{SPEED}{SET}{text}".encode()).hexdigest()[:16] + ".wav")
        if not kept.exists():
            sound, rate = speaker.create(text, voice=VOICE, speed=SPEED, lang="en-us")
            assert rate == RATE
            raw = kept.with_suffix(".raw.wav")
            soundfile.write(raw, sound, RATE)
            subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", raw, "-af", SET, "-ar", str(RATE), "-ac", "1", kept], check=True)
            raw.unlink()
        clip, _ = soundfile.read(kept, dtype="float32")
        loud = np.abs(clip) > 0.01
        clip = clip[max(0, loud.argmax() - 600):len(clip) - max(0, loud[::-1].argmax() - 1600)]
        clip = clip * LOUD / np.sqrt(np.mean(clip[np.abs(clip) > 0.02] ** 2))
        clip = np.clip(clip, -0.95, 0.95)
        table.append(f'\t"{name}": [{at:.3f}, {len(clip) / RATE:.3f}],')
        parts += [clip, np.zeros(int(SPACE * RATE), "float32")]
        at += len(clip) / RATE + SPACE
    whole = args.work / "dispatch.wav"
    soundfile.write(whole, np.concatenate(parts), RATE)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", whole, "-c:a", "libvorbis", "-q:a", "2", "-map_metadata", "-1",
                    GAME / "audio/radio/dispatch.ogg"], check=True)
    (GAME / "scripts/radio/dispatch_voice.gd").write_text(
        "extends RefCounted\n## Where each of the dispatcher's lines is in res://audio/radio/dispatch.ogg.\n"
        "## Written by radio/dispatch.py.\n\n## Line -> [starts, seconds].\nconst CLIPS := {\n" + "\n".join(table) + "\n}\n", encoding="utf-8")
    print(len(table), "lines,", round(at), "seconds")


if __name__ == "__main__":
    main()
