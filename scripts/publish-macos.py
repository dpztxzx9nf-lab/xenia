#!/usr/bin/env python3
"""Export the universal macOS build (Apple Silicon + Intel) and publish it beside the Windows download.

  publish-macos.py                    ad-hoc signed zip, made on Linux after the Windows publisher
  publish-macos.py --export <dir>     export the game for a notarized release, on Linux
  publish-macos.py --notarized <dir>  sign, notarize and publish that export as a disk image, on a Mac

The first signed release retires the ad-hoc one for good: from then on the plain mode does
nothing, so a player on a signed build is never moved back to an unsigned one.

The macOS preset is written here at export time because export_presets.cfg is not tracked.
"""
import hashlib
import json
import importlib.util
import os
import re
import shutil
import stat
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPTS))
_spec = importlib.util.spec_from_file_location("publisher", SCRIPTS / "publish-windows.py")
publisher = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(publisher)
from release_package import verify_manifest, digest, LATEST_KEY  # noqa: E402
from macos_release import (  # noqa: E402
    LATEST_KEY as MAC_LATEST_KEY,
    create_launcher_app,
    create_macos_packages,
    verify_macos_manifest,
)
from macos_signing import Signer, make_disk_image  # noqa: E402
from private_terms import contains_private_term, private_patterns  # noqa: E402

ROOT = publisher.ROOT
GODOT = publisher.GODOT
DOWNLOAD_BASE = publisher.DOWNLOAD_BASE
MARKER = "xenia/godot/published-macos.txt"
NOTARIZED_MARKER = "xenia/godot/published-macos-notarized.txt"
# Installed launchers only accept a rising sequence. Notarized releases count from here, far
# above the ad-hoc ones, which follow the Windows workflow's own run number.
NOTARIZED_SEQUENCE = 1_000_000_000
UPDATER = SCRIPTS / "macos-updater"
PRESET_NAME = "macOS"
APP_BINARY = "Xenia.app/Contents/MacOS/Xenia"
APP_PACK = "Xenia.app/Contents/Resources/Xenia.pck"
APP_SIGNATURE = "Xenia.app/Contents/_CodeSignature/CodeResources"
MAC_ZIP = re.compile(r"Xenia-macOS-Launcher-([a-f0-9]{8})-([a-f0-9]{8})(?:-[A-Za-z0-9]+)?\.zip")
MAC_DMG = re.compile(r"Xenia-macOS-([a-f0-9]{8})-([a-f0-9]{8})\.dmg")
DMG_NOTE = ("Signed and notarized by Apple. "
            "Xenia.app checks for and verifies signed updates automatically on launch, "
            "and can play the last verified version offline. No administrator access is required.")
MAC_NOTE = ("First launch on Mac: right-click Xenia.app &rarr; Open "
            "(or System Settings &rarr; Privacy &amp; Security &rarr; Open Anyway). "
            "Xenia.app checks for and verifies signed updates automatically on launch, "
            "and can play the last verified version offline. No administrator access is required.")
DOWNLOAD_ICON = ('<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="2.6" '
                 'stroke-linecap="round" stroke-linejoin="round"><path d="M12 3v12"/><path d="m6 11 6 6 6-6"/>'
                 '<path d="M4 21h16"/></svg>')
MAC_STYLE = """  main:has(.dl-buttons) { max-width:1040px; }
  .dl-buttons { display:flex; flex-wrap:wrap; gap:18px; justify-content:center; align-items:flex-start; }
  .dl-buttons > .btn, .dl-buttons > .mac-choice { flex:0 1 440px; }
  .dl-buttons .btn { width:100%; min-width:0; padding:22px 24px; font-size:clamp(1.15rem, 2.2vw, 1.5rem); }
  .dl-buttons .btn span { text-align:center; }
  .mac-choice { display:flex; flex-direction:column; align-items:center; }
  .mac-note { max-width:420px; margin:10px 8px 0; color:var(--dim); font-size:.92rem; line-height:1.45; }
"""

MAC_PRESET = """
[preset.1]

name="macOS"
platform="macOS"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter="restart-warning"
export_path=""
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.1.options]

export/distribution_type=1
binary_format/architecture="universal"
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
application/bundle_identifier="io.thinkcore.xenia"
application/signature="XENA"
application/app_category="Games"
application/short_version="1.0"
application/version="1.0"
display/high_res=true
codesign/codesign=1
notarization/notarization=0
"""


def write_preset():
    publisher.write_preset()
    preset = ROOT / "godot" / "export_presets.cfg"
    preset.write_text(preset.read_text() + MAC_PRESET)


def _slice_signature(data, offset):
    ncmds = struct.unpack_from("<I", data, offset + 16)[0]
    p = offset + 32
    for _ in range(ncmds):
        cmd, cmdsize = struct.unpack_from("<II", data, p)
        if cmd == 0x1D:  # LC_CODE_SIGNATURE
            sig_off, sig_size = struct.unpack_from("<II", data, p + 8)
            return offset + sig_off, sig_size
        p += cmdsize
    return None


def check_app_zip(path: Path):
    """The zip must hold Xenia.app with a universal, ad-hoc signed executable and its package."""
    with zipfile.ZipFile(path) as z:
        if z.testzip() is not None:
            raise SystemExit("macOS archive failed its integrity check")
        names = set(z.namelist())
        for required in (APP_BINARY, APP_PACK, APP_SIGNATURE, "Xenia.app/Contents/Info.plist"):
            if required not in names:
                raise SystemExit(f"macOS archive is missing {required}")
        mode = z.getinfo(APP_BINARY).external_attr >> 16
        if not mode & stat.S_IXUSR:
            raise SystemExit("macOS executable lost its executable permission in the zip")
        plist = z.read("Xenia.app/Contents/Info.plist")
        if b"<string>io.thinkcore.xenia</string>" not in plist:
            raise SystemExit("macOS bundle identifier missing")
        binary = z.read(APP_BINARY)
        pack = z.read(APP_PACK)
    if binary[:4] != b"\xca\xfe\xba\xbe":
        raise SystemExit("macOS executable is not universal")
    cpus = set()
    count = struct.unpack_from(">I", binary, 4)[0]
    for i in range(count):
        cpu, _, off, size, _ = struct.unpack_from(">IIIII", binary, 8 + 20 * i)
        cpus.add(cpu)
        sig = _slice_signature(binary, off)
        if sig is None or sig[1] < 12:
            raise SystemExit("macOS executable slice is not signed")
    if not {0x0100000C, 0x01000007} <= cpus:
        raise SystemExit("macOS executable lacks the Apple Silicon or Intel slice")
    if pack[:4] != b"GDPC":
        raise SystemExit("Unexpected macOS project package format")
    return pack


def scan(zip_path: Path):
    pack = check_app_zip(zip_path)
    publisher.scan_pack(pack)


def mac_note(filename):
    return DMG_NOTE if MAC_DMG.fullmatch(filename) else MAC_NOTE


def mac_block(filename):
    version = MAC_DMG.fullmatch(filename) or MAC_ZIP.fullmatch(filename)
    if version is None:
        raise ValueError("macOS archive lacks a valid version")
    return (
        '<div class="mac-choice">\n'
        f'    <a class="btn btn-mac" href="{DOWNLOAD_BASE}{filename}" download>\n'
        f'      {DOWNLOAD_ICON}\n'
        '      <span>Download for Mac (Apple Silicon &amp; Intel)'
        '<small class="mac-version" style="display:block;font-size:.55em;font-weight:650;'
        f'letter-spacing:.08em;margin-top:.35em">Version {version.group(1).upper()}</small></span>\n'
        '    </a>\n'
        f'    <p class="mac-note">{mac_note(filename)}</p>\n'
        '    </div>'
    )


MAC_CHOICE = re.compile(r'<div class="mac-choice">.*?</div>', re.DOTALL)


def render_macos_download(text, filename):
    """Add or refresh the Mac button beside the Windows button; leave the Windows button alone."""
    block = mac_block(filename)
    current = MAC_CHOICE.search(text)
    if current and ".dmg" in current.group(0) and not MAC_DMG.fullmatch(filename):
        return text  # An unsigned zip never takes the button back from a notarized image.
    how = ('open it, and drag <span class="key">Xenia.app</span> onto Applications. ' if MAC_DMG.fullmatch(filename)
           else 'open the zip, and move <span class="key">Xenia.app</span> to Applications. ')
    mac_step = ('<li class="mac-step">On a Mac, click <span class="key">Download for Mac (Apple Silicon &amp; Intel)</span>, '
                + how +
                'Keep launching that same app; it checks for and verifies signed updates automatically. '
                + mac_note(filename) + '</li>')
    if MAC_CHOICE.search(text):
        updated, count = MAC_CHOICE.subn(lambda _: block, text)
        if count != 1:
            raise ValueError("macOS download block ambiguous")
        if 'class="mac-step"' in updated:
            updated, step_count = re.subn(r'<li class="mac-step">.*?</li>', mac_step, updated, count=1)
            if step_count != 1:
                raise ValueError("macOS download step ambiguous")
        return updated
    windows = list(publisher.DOWNLOAD_BUTTON.finditer(text))
    if len(windows) != 1:
        raise ValueError("versioned download button missing or ambiguous")
    anchor = windows[0]
    updated = (
        text[:anchor.start()]
        + '<div class="dl-buttons">\n    ' + anchor.group(0) + "\n    " + block + "\n    </div>"
        + text[anchor.end():]
    )
    if ".dl-buttons" not in updated:
        if "</style>" not in updated:
            raise ValueError("download page style missing")
        updated = updated.replace("</style>", MAC_STYLE + "</style>", 1)
    if 'class="mac-step"' not in updated and '</ol>' in updated:
        updated = updated.replace('</ol>', '  ' + mac_step + chr(10) + '    </ol>', 1)
    updated = updated.replace("<title>Download Xenia for Windows</title>",
                              "<title>Download Xenia for Windows and Mac</title>", 1)
    updated = updated.replace('<h1 class="sr">Xenia: download for Windows</h1>',
                              '<h1 class="sr">Xenia: download for Windows and Mac</h1>', 1)
    return updated


def point_pages(filename):
    if not publisher.update_pages(lambda text: render_macos_download(text, filename)):
        print("macOS download button already current")


def release_ids():
    tree = publisher.godot_tree()
    status, body = publisher.s3("GET", LATEST_KEY)
    latest = verify_manifest(body) if status == 200 else None
    if latest and latest["tree"] == tree[:8]:
        return latest["version"], tree
    commit = subprocess.check_output(["git", "rev-parse", "--short=8", "HEAD"], cwd=ROOT, text=True).strip()
    return commit, tree


def extract_game_app(archive: Path, dest: Path):
    dest.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as z:
        z.extractall(dest)
        for info in z.infolist():
            target = dest / info.filename
            mode = info.external_attr >> 16
            if target.exists() and mode:
                target.chmod(mode)
    app = dest / "Xenia.app"
    binary = app / "Contents" / "MacOS" / "Xenia"
    if not binary.is_file():
        raise SystemExit("exported macOS app is missing its game binary")
    binary.chmod(binary.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return app


def launcher_parts():
    launcher = Path(os.environ["XENIA_MACOS_LAUNCHER"])
    icon = Path(os.environ.get("XENIA_MACOS_ICON", launcher.with_name("Xenia.icns")))
    if not launcher.is_file() or not icon.is_file():
        raise SystemExit("universal macOS launcher artifacts missing")
    launcher_bytes = launcher.read_bytes()
    if launcher_bytes[:4] != b"\xca\xfe\xba\xbe":
        raise SystemExit("macOS launcher is not a universal binary")
    if contains_private_term(launcher_bytes, private_patterns()):
        raise SystemExit("macOS launcher blocked by privacy scan")
    return launcher, icon


def export_game(version, tree, out, check):
    """Export the game, pass the zip to check(), and return the zip."""
    publisher.stamp_release_version(version)
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    write_preset()
    publisher.run([GODOT, "--headless", "--path", str(ROOT / "godot"), "--import"])
    exported = out / f"Xenia-macOS-game-{version}-{tree[:8]}.zip"
    publisher.run([GODOT, "--headless", "--path", str(ROOT / "godot"), "--export-release", PRESET_NAME, str(exported)])
    if not exported.exists():
        raise SystemExit("export did not write the macOS zip")
    check(exported)
    return exported


def package_notarized(signer, game_app, launcher, icon, out, version, build, sequence, signing_key, **trust):
    """Sign, notarize and staple the game, the launcher that carries it, and the disk image, in that order.

    Each layer seals the one inside it, so a ticket has to be stapled before the next layer is made.
    """
    signer.sign_app(game_app, UPDATER / "game.entitlements")
    # Prove the game still starts under the hardened runtime before Apple or a player sees it.
    publisher.run([str(game_app / "Contents" / "MacOS" / "Xenia"), "--headless", "--quit-after", "2"])
    signer.notarize_app(game_app)
    raw, app, envelope = create_launcher_app(
        game_app, launcher, icon, UPDATER / "Info.plist", out, version, build, sequence, signing_key, **trust
    )
    signer.sign_app(app)
    signer.notarize_app(app)
    image = make_disk_image(app, out / f"Xenia-macOS-{version}-{build}.dmg")
    signer.sign_image(image)
    signer.notarize_image(image)
    return raw, image, envelope


def export_notarized(dest):
    """Export and scan the game, unless this game is already live as a notarized release."""
    version, tree = release_ids()
    status, marker = publisher.s3("GET", NOTARIZED_MARKER)
    published = marker.decode().split() if status == 200 else []
    latest_mac, _ = live_manifest()
    if (notarized_live(latest_mac) and len(published) == 2 and published[0] == tree
            and MAC_DMG.fullmatch(published[1])):
        point_pages(published[1])
        print("notarized macOS download already matches this game")
        needed = False
    else:
        dest.mkdir(parents=True)
        exported = export_game(version, tree, Path("/tmp/xenia-publish-macos"), scan)
        shutil.move(exported, dest / "game.zip")
        (dest / "release.json").write_text(json.dumps({"version": version, "tree": tree}))
        needed = True
    with open(os.environ["GITHUB_OUTPUT"], "a") as f:
        f.write(f"needed={str(needed).lower()}\n")


def publish_notarized(source):
    release = json.loads((source / "release.json").read_text())
    version, tree = release["version"], release["tree"]
    if tree != publisher.godot_tree():
        raise SystemExit("the exported game does not match this commit")
    run, attempt = int(os.environ["GITHUB_RUN_NUMBER"]), int(os.environ["GITHUB_RUN_ATTEMPT"])
    if attempt > 99:
        raise SystemExit("too many attempts of one workflow run")
    sequence = NOTARIZED_SEQUENCE + run * 100 + attempt
    latest_mac, _ = live_manifest()
    if latest_mac and sequence <= latest_mac["sequence"]:
        raise SystemExit("stale macOS release workflow refused")
    # Signatures carry a timestamp, so a retry never makes the same bytes. Name each try by itself.
    build = hashlib.sha256(f"{tree}:{sequence}".encode()).hexdigest()[:8]
    launcher, icon = launcher_parts()
    out = Path(os.environ.get("RUNNER_TEMP", "/tmp")) / "xenia-publish-macos"
    shutil.rmtree(out, ignore_errors=True)
    check_app_zip(source / "game.zip")
    game_app = extract_game_app(source / "game.zip", out / "game")
    with Signer.developer_id() as signer:
        raw, image, envelope = package_notarized(
            signer, game_app, launcher, icon, out, version, build, sequence,
            os.environ["XENIA_UPDATE_SIGNING_KEY"].encode("utf-8"),
        )
    publisher.put_immutable(raw)
    publisher.put_immutable(image, "application/x-apple-diskimage")
    # The ad-hoc publisher may have put a newer zip live while Apple checked this build.
    for _ in range(5):
        latest_mac, etag = live_manifest()
        if latest_mac and sequence <= latest_mac["sequence"]:
            raise SystemExit("stale macOS release workflow refused")
        if put_manifest(envelope, etag):
            break
    else:
        raise SystemExit("the macOS update manifest kept changing")
    point_pages(image.name)
    publisher.s3("PUT", NOTARIZED_MARKER, f"{tree}\n{image.name}\n".encode(), "text/plain")
    print("published", image.name, digest(image))
    print("signed macOS game update", raw.name, digest(raw))


def notarized_live(manifest):
    return bool(manifest) and manifest["sequence"] > NOTARIZED_SEQUENCE


def live_manifest():
    """The live release and the ETag of its manifest, or (None, None) before the first one."""
    status, body, etag = publisher.s3_versioned("GET", MAC_LATEST_KEY)
    return (verify_macos_manifest(body), etag) if status == 200 else (None, None)


def put_manifest(envelope, replaces):
    """Put a release live only if the manifest it was checked against is still the live one."""
    status, _, _ = publisher.s3_versioned("PUT", MAC_LATEST_KEY, envelope, "application/octet-stream",
                                          "no-cache, max-age=0, must-revalidate", if_match=replaces)
    return status != 412


def main():
    version, tree = release_ids()
    status, marker = publisher.s3("GET", MARKER)
    published = marker.decode().split() if status == 200 else []
    latest_mac, _ = live_manifest()
    if notarized_live(latest_mac):
        print("a notarized macOS release is live; leaving it to the macOS workflow")
        return
    if (
        latest_mac
        and latest_mac["tree"] == tree[:8]
        and len(published) == 2
        and published[0] == tree
        and MAC_ZIP.fullmatch(published[1])
    ):
        point_pages(published[1])
        print("macOS download already matches this game")
        return

    sequence = int(os.environ["GITHUB_RUN_NUMBER"])
    if latest_mac and sequence <= latest_mac["sequence"]:
        raise SystemExit("stale macOS release workflow refused")
    signing_key = os.environ["XENIA_UPDATE_SIGNING_KEY"].encode("utf-8")
    launcher, icon = launcher_parts()
    plist = UPDATER / "Info.plist"
    out = Path("/tmp/xenia-publish-macos")
    game_app = extract_game_app(export_game(version, tree, out, scan), out / "game")
    raw, bundle, envelope = create_macos_packages(
        game_app, launcher, icon, plist, out, version, tree[:8], sequence, signing_key
    )
    bundle = bundle.rename(out / f"Xenia-macOS-Launcher-{version}-{tree[:8]}.zip")
    publisher.put_immutable(raw)
    filename = bundle.name
    try:
        publisher.put_immutable(bundle)
    except SystemExit as err:
        if "immutable release filename" not in str(err):
            raise
        filename = f"Xenia-macOS-Launcher-{version}-{tree[:8]}-{os.environ.get('GITHUB_RUN_ID', 'rebuild')}.zip"
        bundle = bundle.rename(bundle.with_name(filename))
        publisher.put_immutable(bundle)
    latest_mac, etag = live_manifest()
    if notarized_live(latest_mac) or not put_manifest(envelope, etag):
        print("another macOS release went live meanwhile; keeping it")
        return
    point_pages(filename)
    publisher.s3("PUT", MARKER, f"{tree}\n{filename}\n".encode(), "text/plain")
    print("published", filename, digest(bundle))
    print("signed macOS game update", raw.name, digest(raw))


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--export":
        export_notarized(Path(sys.argv[2]))
    elif len(sys.argv) == 3 and sys.argv[1] == "--notarized":
        publish_notarized(Path(sys.argv[2]))
    elif sys.argv[1:]:
        raise SystemExit("usage: publish-macos.py [--export <dir> | --notarized <dir>]")
    else:
        main()
