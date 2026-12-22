#!/usr/bin/env python3
"""Fail if the game has a broken script or scene, or cannot start.

Godot's export can succeed with a syntax error in a script, so a green export
does not mean the game runs. This works on a temporary copy with its own saves.

  GODOT=/path/to/godot python3 scripts/check-game.py
  python3 scripts/check-game.py --self-test   # also prove that a broken script is caught
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
# The game reports a missing model or texture with a plain "ERROR:" line and keeps running.
BAD = re.compile(
    r"SCRIPT ERROR|SHADER ERROR|Parse Error|Compile Error"
    r"|ERROR:.*(?:failed to load|failed loading|could not load|cannot open file|no loader found)", re.I)
DONE = "CHECK-GAME loaded "

LOADER = '''extends Node
## Written by scripts/check-game.py into its temporary copy only.

func _ready() -> void:
	var bad := 0
	var count := 0
	var folders: Array[String] = ["res://scripts", "res://scenes"]
	while not folders.is_empty():
		var folder: String = folders.pop_back()
		for sub in DirAccess.get_directories_at(folder):
			folders.append(folder.path_join(sub))
		for file in DirAccess.get_files_at(folder):
			if file.get_extension() not in ["gd", "tscn"]:
				continue
			var path := folder.path_join(file)
			var res := load(path)
			var ok := res != null
			if res is GDScript:
				ok = res.can_instantiate()
			elif res is PackedScene:
				ok = res.can_instantiate()
			count += 1
			if not ok:
				bad += 1
				print("CHECK-GAME broken: ", path)
	print("''' + DONE + '''", count, " files, ", bad, " broken")
	get_tree().quit(int(bad > 0 or count == 0))
'''


def godot(project, home, *args, timeout=900):
    env = dict(os.environ, HOME=str(home), XDG_DATA_HOME=str(home / "data"),
               XDG_CONFIG_HOME=str(home / "config"), XDG_CACHE_HOME=str(home / "cache"),
               APPDATA=str(home / "data"), LOCALAPPDATA=str(home / "cache"))
    try:
        done = subprocess.run([GODOT, "--headless", "--path", str(project), *args], env=env, timeout=timeout,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    except subprocess.TimeoutExpired:
        return 1, "timed out"
    return done.returncode, done.stdout


def check(break_it=False):
    """Return a list of problems."""
    with tempfile.TemporaryDirectory() as tmp:
        tmp = Path(tmp)
        project, home = tmp / "godot", tmp / "home"
        home.mkdir()
        shutil.copytree(ROOT / "godot", project, ignore=shutil.ignore_patterns(".godot"))
        (project / "check_game.gd").write_text(LOADER)
        (project / "check_game.tscn").write_text(
            '[gd_scene load_steps=2 format=3]\n\n[ext_resource type="Script" path="res://check_game.gd" id="1"]\n\n'
            '[node name="CheckGame" type="Node"]\nscript = ExtResource("1")\n')
        if break_it:
            (project / "scripts" / "check_game_broken.gd").write_text("extends Node\nfunc broken(:\n")
        # The first import can complain about files it has not imported yet, so only its exit code counts.
        code, out = godot(project, home, "--import")
        if code:
            return [f"import failed (exit {code})", *out.splitlines()[-15:]]
        steps = [
            ("loading every script and scene", ["res://check_game.tscn"]),
            ("starting the game", ["--quit-after", "120", "--", "--no-signin"]),
        ]
        problems = []
        for name, args in steps:
            code, out = godot(project, home, *args, timeout=300)
            # Other errors do not fail the check, but show them.
            for line in out.splitlines():
                if "ERROR:" in line and not BAD.search(line):
                    print(f"{name}: {line}")
            found = [line.strip() for line in out.splitlines() if BAD.search(line) or line.startswith("CHECK-GAME broken")]
            if name.startswith("loading") and DONE not in out:
                found.append("the loader did not finish")
            if code or found:
                problems += [f"{name} failed (exit {code})", *(found or out.splitlines()[-15:])]
        return problems


def main():
    problems = check()
    if problems:
        print("The game is broken:")
        print("\n".join(problems[:60]))
        sys.exit(1)
    if "--self-test" in sys.argv[1:] and "check_game_broken" not in "\n".join(check(break_it=True)):
        raise SystemExit("Self-test failed: a broken script was not caught.")
    print("Game check passed.")


if __name__ == "__main__":
    main()
