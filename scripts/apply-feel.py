#!/usr/bin/env python3
"""Put numbers tuned in the motion gym into the game's own scripts.

In the gym, "Copy changes" copies a short text. Save it to a file, or pipe it in:

  python3 scripts/apply-feel.py feel.txt
  python3 scripts/apply-feel.py --dry-run < feel.txt

Each line reads "<file> <name> <old> -> <new>". A line is refused if the script no
longer has the old number, and then nothing at all is written.
"""
import argparse
import re
import sys
from pathlib import Path

TITLE = "XENIA FEEL"
NUMBER = r"-?\d+(?:\.\d+)?"
LINE = re.compile(
    rf"^(?P<file>[a-z_]+\.gd) (?:(?P<gun>[a-z0-9_]+) )?(?P<name>[A-Za-z_]+)(?:\[(?P<place>\d)\])?"
    rf" (?P<old>{NUMBER}) -> (?P<new>{NUMBER})$")
FILES = {
    "player.gd", "player_movement_tech.gd", "orbit_camera.gd", "view_punch.gd",
    "weapon_sights.gd", "mockup_human.gd", "weapons.gd", "weapon_handling.gd",
    "vehicle_physics.gd", "parkour_mantle.gd", "stealth_stance.gd", "gun_feel.gd", "rounds.gd",
    "melee.gd", "lock_cylinder.gd", "lock_work.gd", "zombie.gd", "zombie_balance.gd",
}
FOLDERS = {"vehicle_physics.gd": "vehicles", "stealth_stance.gd": "stealth", "rounds.gd": "ballistics",
           "lock_cylinder.gd": "locks", "lock_work.gd": "locks"}  # The rest are in the scripts folder itself.
CLOSE = 0.00006  # The gym rounds to four places.


def product(text):
    """A number, or numbers multiplied, as in 9.8 * 1.85."""
    total = 1.0
    for part in text.split("*"):
        total *= float(part)
    return total


def find(source, line):
    """The start and end of the number in the source, or None."""
    gun, name, place = line["gun"], line["name"], line["place"]
    if gun is None:
        found = re.search(rf"^static var {name} := ({NUMBER}(?: \* {NUMBER})*)", source, re.M)
        return found.span(1) if found else None
    if place is None:
        block = re.search(rf'^\t"{gun}": \{{\n(?:\t\t.*\n)*', source, re.M)
        found = block and re.search(rf'"{name}": ({NUMBER})', block.group())
        return tuple(block.start() + at for at in found.span(1)) if found else None
    table = re.search(rf"^static var {name} := \{{\n.*?^\}}", source, re.M | re.S)
    row = table and re.search(rf'"{gun}": \[([^\]]*)\]', table.group())
    if not row:
        return None
    numbers = list(re.finditer(NUMBER, row.group(1)))
    if int(place) >= len(numbers):
        return None
    start = table.start() + row.start(1)
    return tuple(start + at for at in numbers[int(place)].span())


def apply(text, folder):
    """The new text of each changed script, and what is wrong with the lines."""
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    if TITLE not in lines:
        return {}, [f'this is not from the gym: there is no "{TITLE}" line']
    changed, wrong = {}, []
    for raw in lines[lines.index(TITLE) + 1:]:
        line = LINE.match(raw)
        if not line or line["file"] not in FILES:
            wrong.append(f"cannot read: {raw}")
            continue
        path = folder / FOLDERS.get(line["file"], "") / line["file"]
        source = changed.get(path) or path.read_bytes().decode()
        span = find(source, line)
        if span is None:
            wrong.append(f"no such number: {raw}")
            continue
        now = source[span[0]:span[1]]
        if abs(product(now) - float(line["old"])) > CLOSE:
            wrong.append(f"it is {now} by now: {raw}")
            continue
        new = line["new"] if "." in line["new"] else line["new"] + ".0"
        changed[path] = source[:span[0]] + new + source[span[1]:]
    return changed, wrong


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("file", nargs="?", help="the copied text (default: standard input)")
    parser.add_argument("--scripts", type=Path, default=Path(__file__).resolve().parents[1] / "godot" / "scripts")
    parser.add_argument("--dry-run", action="store_true", help="only check the lines")
    args = parser.parse_args()
    text = Path(args.file).read_text() if args.file else sys.stdin.read()
    changed, wrong = apply(text, args.scripts)
    if wrong:
        sys.exit("Nothing was changed.\n" + "\n".join(wrong))
    for path, source in changed.items():
        if not args.dry_run:
            path.write_bytes(source.encode())
        print(("would change " if args.dry_run else "changed ") + path.name)


if __name__ == "__main__":
    main()
