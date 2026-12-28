#!/usr/bin/env python3
"""Turns radio/songs.json into the game's song list and the credits. Run it after changing the songs."""
import json
import zlib
from pathlib import Path

HERE = Path(__file__).resolve().parent
GAME = HERE.parent / "godot" / "scripts" / "radio"
STATIONS = ["rust", "block", "neon", "dust", "lantern", "club", "kelp", "attic", "chapel", "deadair"]
SHARED = ["rust", "block", "neon", "dust", "lantern", "club", "kelp", "attic"]
SHARE = 5  # Songs that Free Valley Radio borrows from each of these.
LINKS = {
    "CC BY 4.0": "https://creativecommons.org/licenses/by/4.0/",
    "CC BY 3.0": "https://creativecommons.org/licenses/by/3.0/",
    "CC BY 2.5": "https://creativecommons.org/licenses/by/2.5/",
}


def quoted(text):
    return json.dumps(text, ensure_ascii=False)


def main():
    songs = json.loads((HERE / "songs.json").read_text(encoding="utf-8"))
    lists = {station: [s["song"] for s in songs if s["station"] == station] for station in STATIONS}
    # The same picks every time, so a new song elsewhere does not change the whole mix.
    lists["valley"] = [k for s in SHARED for k in sorted(lists[s], key=lambda k: zlib.crc32(k.encode()))[:SHARE]]
    out = [
        "extends RefCounted",
        "## Every song on the radio. Written by radio/build.py from radio/songs.json: change it there.",
        "",
        "## Key -> [title, who made it, seconds].",
        "const ALL := {",
    ]
    out += [f"\t{quoted(s['song'])}: [{quoted(s['title'])}, {quoted(s['artist'])}, {s['seconds']:.3f}]," for s in songs]
    out += ["}", "", "const STATIONS := {"]
    for station, keys in lists.items():
        out.append(f"\t{quoted(station)}: [")
        out += [f"\t\t{quoted(k)}," for k in keys]
        out.append("\t],")
    out += ["}", ""]
    GAME.mkdir(parents=True, exist_ok=True)
    (GAME / "radio_songs.gd").write_text("\n".join(out), encoding="utf-8")

    text = [
        "# Music on the radio",
        "",
        f"All {len(songs)} songs on the in-game radio, with who made them, where they come from and their licence.",
        "Every one of them was trimmed at the start and end, brought to the same loudness and turned into Ogg Vorbis;",
        "nothing else was changed. The authors do not endorse the game. Hosts, news and jingles are our own: the",
        "voices were made with the Kokoro text to speech model (Apache 2.0). Short pieces of some songs play under the hosts.",
        "",
    ]
    names = {"cc": "ccMixter", "km": "Kevin MacLeod (incompetech.com)", "nj": "Library of Congress, National Jukebox"}
    for start, name in names.items():
        rows = sorted((s for s in songs if s["song"].startswith(start)), key=lambda s: s["title"].lower())
        text += [f"## {name}", ""]
        for s in rows:
            link = LINKS.get(s["license"])
            terms = f"[{s['license']}]({link})" if link else s["license"]
            title = s["title"].replace("[", "(").replace("]", ")").replace("*", "").replace("_", "\\_")
            text.append(f"- [{title}]({s['page']}), {s['artist'].replace('_', chr(92) + '_')}. {terms}")
        text.append("")
    (HERE / "CREDITS.md").write_text("\n".join(text), encoding="utf-8")
    print(len(songs), "songs,", {k: len(v) for k, v in lists.items()})


if __name__ == "__main__":
    main()
