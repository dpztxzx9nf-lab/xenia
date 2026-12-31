#!/usr/bin/env python3
"""Make a preset of the motion gym the real game's feel, and keep what was live as a legacy preset.

  GODOT=<Godot 4.8> python3 scripts/make-preset-live.py gym_presets.json "My Favorite" --legacy "Legacy until Dec 31, 2026"

The first file is the one that the motion gym saves (user://gym_presets.json). What was live goes
into godot/scripts/gym/legacy_feel.gd, and turns up in the gym's Presets tab under the legacy name.
"""
import argparse
import importlib.util
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LEGACY = ROOT / "godot" / "scripts" / "gym" / "legacy_feel.gd"
LONGEST = 28  # As in gym_presets.gd.
NEAR = 0.00001


def load_apply():
    spec = importlib.util.spec_from_file_location("apply_feel", ROOT / "scripts" / "apply-feel.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def live_feel():
    with tempfile.TemporaryDirectory() as home:
        said = subprocess.run(
            [os.environ.get("GODOT", "godot"), "--headless", "--path", str(ROOT / "godot"), "res://tools/live_feel.tscn", "--", "--no-signin"],
            env={**os.environ, "HOME": home, "APPDATA": home}, capture_output=True, text=True, timeout=300).stdout
    found = re.search(r"^LIVE FEEL (\{.*\})$", said, re.M)
    if not found:
        sys.exit("The game did not say its numbers:\n" + said[-2000:])
    return json.loads(found.group(1))


def short(number):
    return repr(round(float(number), 4))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("presets", type=Path)
    parser.add_argument("name")
    parser.add_argument("--legacy", required=True, help="what the feel that is live now is called from here on")
    args = parser.parse_args()
    saved = json.loads(args.presets.read_text())
    tuned = next((each["tuned"] for each in saved["presets"] if each["name"] == args.name), None)
    if tuned is None:
        sys.exit(f"There is no preset called {args.name}.")
    kept = LEGACY.read_text()
    if not re.fullmatch(r"[A-Za-z0-9 ,.-]+", args.legacy) or len(args.legacy) > LONGEST or f'"name": "{args.legacy}"' in kept:
        sys.exit(f"The legacy name must be new, plain, and at most {LONGEST} letters.")
    if int(saved.get("base", 0)) != kept.count('\t{"name": '):
        sys.exit("That preset was saved before the last change of the live feel. Open the gym once and save it again.")
    live = live_feel()
    unknown = [each for each in tuned if each not in live]
    if unknown:
        sys.exit("The game has no such number: " + ", ".join(unknown))
    lines = [f"{each} {short(live[each])} -> {short(to)}" for each, to in sorted(tuned.items()) if abs(to - live[each]) >= NEAR]
    if not lines:
        sys.exit("That preset is what the game has already.")
    apply = load_apply()
    changed, wrong = apply.apply("\n".join([apply.TITLE] + lines), ROOT / "godot" / "scripts")
    if wrong:
        sys.exit("Nothing was changed.\n" + "\n".join(wrong))
    rows = "".join(f'\t\t"{each}": {float(live[each])!r},\n' for each in sorted(live))
    LEGACY.write_text(kept[:kept.rindex("]")] + f'\t{{"name": "{args.legacy}", "feel": {{\n{rows}\t}}}},\n]\n')
    for path, source in changed.items():
        path.write_bytes(source.encode())
    print("\n".join(lines))


if __name__ == "__main__":
    main()
