#!/usr/bin/env python3
"""Export the universal macOS build (Apple Silicon + Intel) and publish it beside the Windows download.

Runs after the Windows publisher on every push to main. The macOS preset is written here at
export time because export_presets.cfg is not tracked. Godot's built-in ad-hoc signing runs on
Linux, so the exported Xenia.app carries an ad-hoc signature for both architectures.
"""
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

ROOT = publisher.ROOT
GODOT = publisher.GODOT
DOWNLOAD_BASE = publisher.DOWNLOAD_BASE
MARKER = "xenia/godot/published-macos.txt"
PRESET_NAME = "macOS"
APP_BINARY = "Xenia.app/Contents/MacOS/Xenia"
APP_PACK = "Xenia.app/Contents/Resources/Xenia.pck"
APP_SIGNATURE = "Xenia.app/Contents/_CodeSignature/CodeResources"
MAC_ZIP = re.compile(r"Xenia-macOS-([a-f0-9]{8})-([a-f0-9]{8})(?:-[A-Za-z0-9]+)?\.zip")
MAC_NOTE = ("First launch on Mac: right-click Xenia.app &rarr; Open "
            "(or System Settings &rarr; Privacy &amp; Security &rarr; Open Anyway).")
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


def mac_block(filename):
    version = MAC_ZIP.fullmatch(filename)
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
        f'    <p class="mac-note">{MAC_NOTE}</p>\n'
        '    </div>'
    )


MAC_CHOICE = re.compile(r'<div class="mac-choice">.*?</div>', re.DOTALL)


def render_macos_download(text, filename):
    """Add or refresh the Mac button beside the Windows button; leave the Windows button alone."""
    block = mac_block(filename)
    if MAC_CHOICE.search(text):
        updated, count = MAC_CHOICE.subn(lambda _: block, text)
        if count != 1:
            raise ValueError("macOS download block ambiguous")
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
    mac_step = ('<li class="mac-step">On a Mac, click <span class="key">Download for Mac (Apple Silicon &amp; Intel)</span>, '
                'open the zip, and move <span class="key">Xenia.app</span> to Applications. '
                + MAC_NOTE + '</li>')
    if 'class="mac-step"' not in updated and '</ol>' in updated:
        updated = updated.replace('</ol>', '  ' + mac_step + chr(10) + '    </ol>', 1)
    updated = updated.replace("<title>Download Xenia for Windows</title>",
                              "<title>Download Xenia for Windows and Mac</title>", 1)
    updated = updated.replace('<h1 class="sr">Xenia: download for Windows</h1>',
                              '<h1 class="sr">Xenia: download for Windows and Mac</h1>', 1)
    return updated


def point_pages(filename):
    updates = []
    for key in publisher.PAGE_KEYS:
        status, body = publisher.s3("GET", key)
        if status != 200:
            raise SystemExit(f"download page missing: {key}")
        text = body.decode()
        updated = render_macos_download(text, filename)
        if updated != text:
            updates.append((key, updated.encode()))
    for key, body in updates:
        publisher.s3("PUT", key, body, "text/html; charset=utf-8", "no-cache, max-age=0, must-revalidate")
        print("updated page", key)
    if not updates:
        print("macOS download button already current")


def release_ids():
    tree = publisher.godot_tree()
    status, body = publisher.s3("GET", LATEST_KEY)
    latest = verify_manifest(body) if status == 200 else None
    if latest and latest["tree"] == tree[:8]:
        return latest["version"], tree
    commit = subprocess.check_output(["git", "rev-parse", "--short=8", "HEAD"], cwd=ROOT, text=True).strip()
    return commit, tree


def main():
    version, tree = release_ids()
    status, marker = publisher.s3("GET", MARKER)
    published = marker.decode().split() if status == 200 else []
    if len(published) == 2 and published[0] == tree and MAC_ZIP.fullmatch(published[1]):
        point_pages(published[1])
        print("macOS download already matches this game")
        return

    publisher.stamp_release_version(version)
    out = Path("/tmp/xenia-publish-macos")
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir(parents=True)
    write_preset()
    publisher.run([GODOT, "--headless", "--path", str(ROOT / "godot"), "--import"])
    archive = out / f"Xenia-macOS-{version}-{tree[:8]}.zip"
    publisher.run([GODOT, "--headless", "--path", str(ROOT / "godot"), "--export-release", PRESET_NAME, str(archive)])
    if not archive.exists():
        raise SystemExit("export did not write the macOS zip")
    scan(archive)
    filename = archive.name
    try:
        publisher.put_immutable(archive)
    except SystemExit as err:
        if "immutable release filename" not in str(err):
            raise
        # A rebuilt export can differ byte for byte; publish it under a fresh name instead.
        filename = f"Xenia-macOS-{version}-{tree[:8]}-{os.environ.get('GITHUB_RUN_ID', 'rebuild')}.zip"
        archive = archive.rename(archive.with_name(filename))
        publisher.put_immutable(archive)
    point_pages(filename)
    publisher.s3("PUT", MARKER, f"{tree}\n{filename}\n".encode(), "text/plain")
    print("published", filename, digest(archive))


if __name__ == "__main__":
    main()
