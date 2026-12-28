#!/usr/bin/env python3
"""Build the Mac disk image the way a release does, then open the app from it. Runs only on a Mac.

Uses an ad-hoc signature with the hardened runtime and a throwaway update key, so it needs no
Apple account and nothing it makes can be published.

  GODOT=<Godot 4.8> python3 scripts/test_macos_app.py --export <new directory>     (Linux or Mac)
  python3 scripts/test_macos_app.py <that directory>/game.zip <new output directory>
"""
import importlib.util
import plistlib
import shutil
import subprocess
import sys
import time
from pathlib import Path

from macos_signing import Signer
from release_package import openssl

SCRIPTS = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location("macos_publisher", SCRIPTS / "publish-macos.py")
mac = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(mac)
INSTALLED = Path.home() / "Library" / "Application Support" / "Xenia" / "releases"
VERSION, BUILD, SEQUENCE = "aabbccdd", "11223344", 7


def output(*args):
    return subprocess.run(list(map(str, args)), check=True, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, text=True).stdout


def build_launcher(work, public):
    """The real launcher, trusting the throwaway key instead of the release key."""
    for name in ("macos-updater", "windows-updater"):
        shutil.copytree(SCRIPTS / name, work / "source" / name)
    shutil.copy(public, work / "source" / "macos-updater" / "update-public-key.txt")
    subprocess.run([str(work / "source" / "macos-updater" / "build.sh"), str(work / "launcher")], check=True)
    return work / "launcher" / "Xenia", work / "launcher" / "Xenia.icns"


def check_signed(app):
    output("codesign", "--verify", "--deep", "--strict", app)
    for arch in ("arm64", "x86_64"):
        details = output("codesign", "-d", "--verbose=4", "--arch", arch, app)
        if "runtime" not in details.split("flags=", 1)[1].split("\n", 1)[0]:
            raise SystemExit(f"{app.name} lacks the hardened runtime on {arch}")


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    if sys.argv[1] == "--export":
        dest = Path(sys.argv[2]).resolve()
        exported = mac.export_game(VERSION, mac.publisher.godot_tree(), dest, mac.check_app_zip)
        exported.rename(dest / "game.zip")
        return
    archive, out = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
    if INSTALLED.exists():
        raise SystemExit("Xenia is installed for this user; run this on a clean account")
    work = out / "work"
    work.mkdir(parents=True)
    key, public = work / "test-key.pem", work / "test-public.pem"
    openssl(["genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", key])
    openssl(["pkey", "-in", key, "-pubout", "-out", public])
    launcher, icon = build_launcher(work, public)
    mac.check_app_zip(archive)
    game = mac.extract_game_app(archive, work / "export" / "game")
    _, image, _ = mac.package_notarized(
        Signer(), game, launcher, icon, work / "export", VERSION, BUILD, SEQUENCE, key.read_bytes(), public_key=public)
    print("disk image:", image.stat().st_size // 1_000_000, "MB")

    mounted = work / "mounted"
    output("hdiutil", "attach", "-nobrowse", "-readonly", "-mountpoint", mounted, image)
    try:
        if (mounted / "Applications").readlink() != Path("/Applications"):
            raise SystemExit("the disk image lacks the Applications shortcut")
        app = work / "installed" / "Xenia.app"
        output("ditto", mounted / "Xenia.app", app)
    finally:
        output("hdiutil", "detach", "-force", mounted)
    check_signed(app)
    plistlib.loads((app / "Contents" / "Info.plist").read_bytes())

    # Open it like a player does. The launcher installs the game it carries, then starts it.
    output("open", "-n", app)
    installed = INSTALLED / f"{SEQUENCE}-{VERSION}" / "Xenia.app"
    binary = installed / "Contents" / "MacOS" / "Xenia"

    def running():
        return subprocess.run(["pgrep", "-f", str(binary)], capture_output=True).returncode == 0

    deadline = time.monotonic() + 120
    while not running():
        if time.monotonic() > deadline:
            subprocess.run(["screencapture", "-x", str(out / "failed.png")], check=False)
            raise SystemExit("the launcher did not start the game")
        time.sleep(1)
    check_signed(installed)
    for shot in range(3):
        time.sleep(20)
        subprocess.run(["screencapture", "-x", str(out / f"running-{shot + 1}.png")], check=False)
        if not running():
            raise SystemExit("the game closed by itself")
    subprocess.run(["pkill", "-f", str(binary)], check=False)
    print("the Mac app installs, starts and keeps running")


if __name__ == "__main__":
    main()
