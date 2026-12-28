#!/usr/bin/env python3
"""Speaks the hosts' lines and packs each station's lines, jingles and background music into one file.

Needs numpy, soundfile, kokoro-onnx, ffmpeg and the Kokoro model (Apache 2.0) in the folder given with
--model as k1.onnx and v1.bin. Clips are kept in --work, so only new or changed lines are spoken.

  python3 radio/voices.py --model DIR --work DIR --songs DIR   # --songs: the published .ogg or raw .mp3 files

Writes godot/audio/radio/*.ogg and godot/scripts/radio/radio_voices.gd.
"""
import argparse
import hashlib
import json
import os
import subprocess
from pathlib import Path

import numpy as np
import soundfile

import stings

HERE = Path(__file__).resolve().parent
GAME = HERE.parent / "godot"
RATE = 24000
SPACE = 0.35  # Silence between clips, so that stopping a little late is never heard.
LOUD = 0.14  # Loudness of speech (RMS of the parts that are not silent), to sit level with the songs.

# Station -> voice, speed, and what the voice goes through.
HOSTS = {
    "rust": ("am_fenrir", 1.06, ""),
    "block": ("am_michael", 0.98, ""),
    "neon": ("af_nova", 1.0, "chorus=0.7:0.8:18|27:0.5|0.4:0.3|0.45:2|1.4,highpass=f=160"),
    "dust": ("af_sarah", 0.93, ""),
    "lantern": ("af_nicole", 0.92, ""),
    "club": ("bm_george", 0.97, ""),
    "kelp": ("am_puck", 0.97, ""),
    "attic": ("bm_fable", 0.95, "highpass=f=260,lowpass=f=4200"),
    "deadair": ("am_echo", 0.82, "asetrate=21400,aresample=24000,aecho=0.8:0.7:70|160:0.35|0.22,highpass=f=170,lowpass=f=3600"),
    "chapel": ("bf_emma", 0.93, "aecho=0.9:0.8:35|60:0.12|0.08"),
    "valley": ("af_heart", 1.03, ""),
}
SECOND = ("am_adam", 1.0)  # Reads some of the news with Cass.
COMMON = "highpass=f=70,acompressor=threshold=0.1:ratio=3:attack=6:release=120"
# Under the host: a song of the station, from this second.
BEDS = json.loads((HERE / "beds.json").read_text()) if (HERE / "beds.json").exists() else {}
BED_LONG = 50.0


def host_lines(station):
    section, count = "", 0
    for line in (HERE / "hosts" / f"{station}.txt").read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if line.startswith("["):
            section, count = line[1:-1], 0
        elif line:
            yield f"{section}_{count}", line
            count += 1


def lines(station, songs):
    voice, speed, _ = HOSTS[station]
    for name, text in host_lines(station):
        section, place = name.rsplit("_", 1)
        second = station == "valley" and section in ("talk", "crash", "blackout") and int(place) % 3 == 1
        yield name, text, *(SECOND if second else (voice, speed))
    for song in songs:
        if song["station"] == station and song.get("say"):
            yield "song_" + song["song"], song["say"], voice, speed


def filtered(sound, chain):
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-", "-af", chain,
         "-ar", str(RATE), "-f", "f32le", "-"],
        input=sound.astype(np.float32).tobytes(), stdout=subprocess.PIPE, check=True,
    ).stdout
    return np.frombuffer(raw, np.float32).copy()


def trimmed(sound):
    loud = np.flatnonzero(np.abs(sound) > 0.004)
    if loud.size == 0:
        raise ValueError("silent clip")
    return sound[max(0, loud[0] - int(0.03 * RATE)): loud[-1] + int(0.12 * RATE)]


def levelled(sound):
    blocks = sound[: sound.size // 480 * 480].reshape(-1, 480)
    power = np.sqrt((blocks**2).mean(1))
    speech = power[power > power.max() * 0.12]
    sound = sound * (LOUD / np.sqrt((speech**2).mean()))
    return np.tanh(sound / 0.85) * 0.85


def bed(station, folder):
    if station not in BEDS:
        return None
    key, start = BEDS[station]
    source = next(p for p in (folder / f"{key}.ogg", folder / f"{key}.mp3") if p.exists())
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-ss", str(start), "-t", str(BED_LONG), "-i", str(source), "-ac", "1", "-ar", str(RATE),
         "-f", "f32le", "-"], stdout=subprocess.PIPE, check=True).stdout
    sound = np.frombuffer(raw, np.float32).copy()
    sound *= 0.16 / np.sqrt((sound**2).mean())
    sound = np.tanh(sound)
    edge = int(0.4 * RATE)
    sound[:edge] *= np.linspace(0, 1, edge)
    sound[-edge:] *= np.linspace(1, 0, edge)
    return sound


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", type=Path, required=True)
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--songs", type=Path, required=True)
    parser.add_argument("--part", default="0/1", help="speak only this share of the lines, and pack nothing, as in 1/3")
    args = parser.parse_args()
    part, parts = map(int, args.part.split("/"))
    songs = json.loads((HERE / "songs.json").read_text(encoding="utf-8"))
    args.work.mkdir(parents=True, exist_ok=True)
    todo = []
    clips = {}
    for station in HOSTS:
        clips[station] = {}
        for name, text, voice, speed in lines(station, songs):
            mark = hashlib.md5(f"{text}|{voice}|{speed}".encode()).hexdigest()[:16]
            path = args.work / f"{mark}.wav"
            clips[station][name] = path
            if not path.exists():
                todo.append((path, text, voice, speed))
    todo = todo[part::parts]
    print(len(todo), "lines to speak")
    if todo:
        from kokoro_onnx import Kokoro

        speaker = Kokoro(str(args.model / "k1.onnx"), str(args.model / "v1.bin"))
        for path, text, voice, speed in todo:
            sound, rate = speaker.create(text, voice=voice, speed=speed, lang="en-gb" if voice[0] == "b" else "en-us")
            assert rate == RATE
            soundfile.write(path.with_suffix(".part.wav"), sound, rate)
            os.replace(path.with_suffix(".part.wav"), path)
    if parts > 1:
        return
    pack(clips, args)


def pack(clips, args):
    target = GAME / "audio" / "radio"
    target.mkdir(parents=True, exist_ok=True)
    (GAME / "scripts" / "radio").mkdir(parents=True, exist_ok=True)
    out = ["extends RefCounted", "## Where each line is in its station's file. Written by radio/voices.py.", "",
           "## Station -> line -> [starts, seconds].", "const CLIPS := {"]
    counts = {}
    for station, rows in clips.items():
        out.append(f'\t"{station}": {{')
        counts[station] = {}
        sounds, clock = [], 0.0
        extra = HOSTS[station][2]
        every = [(name, levelled(trimmed(filtered(soundfile.read(path, dtype="float32")[0], ",".join(filter(None, [COMMON, extra]))))))
                 for name, path in rows.items()]
        every += [(f"sting_{i}", stings.make(station, i).astype(np.float32)) for i in range(3)]
        under = bed(station, args.songs)
        if under is not None:
            every.append(("bed_0", under))
        for name, sound in every:
            out.append(f'\t\t"{name}": [{clock:.3f}, {sound.size / RATE:.3f}],')
            section = name.rsplit("_", 1)[0]
            if not name.startswith("song_"):
                counts[station][section] = counts[station].get(section, 0) + 1
            gap = np.zeros(int(SPACE * RATE), np.float32)
            sounds += [sound, gap]
            clock += (sound.size + gap.size) / RATE
        out.append("\t},")
        whole = np.concatenate(sounds).astype(np.float32)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                        "-map_metadata", "-1", "-fflags", "+bitexact", "-c:a", "libvorbis", "-q:a", "1", str(target / f"{station}.ogg")],
                       input=whole.tobytes(), check=True)
        print(station, len(every), "clips", round(clock / 60, 1), "min", (target / f"{station}.ogg").stat().st_size // 1024, "KB")
    out += ["}", "", "## Station -> kind of line -> how many.", "const COUNTS := {"]
    for station, table in counts.items():
        out.append(f'\t"{station}": {{' + ", ".join(f'"{k}": {v}' for k, v in table.items()) + "},")
    out += ["}", ""]
    (GAME / "scripts" / "radio" / "radio_voices.gd").write_text("\n".join(out), encoding="utf-8")


if __name__ == "__main__":
    main()
