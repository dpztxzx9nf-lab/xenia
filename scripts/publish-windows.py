#!/usr/bin/env python3
"""Export the current game and publish it to the public Windows download."""
import datetime
import hashlib
import hmac
import os
import re
import struct
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path
from private_terms import contains_private_term, private_patterns
from release_package import create_release_packages, verify_manifest, digest, LATEST_KEY

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
MARKER = "xenia/godot/published-tree.txt"
PAGE_KEYS = ("xenia/", "xenia")


def run(args, **kw):
    print("+", " ".join(args), flush=True)
    subprocess.run(args, check=True, **kw)


def godot_tree():
    return subprocess.check_output(["git", "rev-parse", "HEAD:godot"], cwd=ROOT, text=True).strip()


def s3(method, key, body=b"", content_type=None, cache_control=None):
    status, data, _ = s3_versioned(method, key, body, content_type, cache_control)
    return status, data


def s3_versioned(method, key, body=b"", content_type=None, cache_control=None, if_match=None):
    """Like s3(), plus the object's ETag. With if_match, a PUT returns 412 if the object changed."""
    access = os.environ["R2_ACCESS_KEY_ID"]
    secret = os.environ["R2_SECRET_ACCESS_KEY"]
    account = os.environ["R2_ACCOUNT_ID"]
    bucket = os.environ["R2_BUCKET"]
    host = f"{account}.r2.cloudflarestorage.com"
    now = datetime.datetime.now(datetime.timezone.utc)
    amz = now.strftime("%Y%m%dT%H%M%SZ")
    day = now.strftime("%Y%m%d")
    payload_hash = hashlib.sha256(body).hexdigest()
    canonical_uri = "/" + bucket + "/" + urllib.parse.quote(key, safe="/")
    headers = {
        "host": host,
        "x-amz-content-sha256": payload_hash,
        "x-amz-date": amz,
    }
    if content_type:
        headers["content-type"] = content_type
    if cache_control:
        headers["cache-control"] = cache_control
    if if_match:
        headers["if-match"] = if_match
    signed = ";".join(sorted(headers))
    canonical_headers = "".join(f"{k}:{headers[k]}\n" for k in sorted(headers))
    canonical = "\n".join([method, canonical_uri, "", canonical_headers, signed, payload_hash])
    scope = f"{day}/auto/s3/aws4_request"
    to_sign = "\n".join(["AWS4-HMAC-SHA256", amz, scope, hashlib.sha256(canonical.encode()).hexdigest()])

    def sign(k, msg):
        return hmac.new(k, msg.encode(), hashlib.sha256).digest()

    k = sign(("AWS4" + secret).encode(), day)
    k = sign(k, "auto")
    k = sign(k, "s3")
    k = sign(k, "aws4_request")
    sig = hmac.new(k, to_sign.encode(), hashlib.sha256).hexdigest()
    headers["Authorization"] = (
        f"AWS4-HMAC-SHA256 Credential={access}/{scope}, SignedHeaders={signed}, Signature={sig}"
    )
    req = urllib.request.Request(
        f"https://{host}{canonical_uri}",
        data=body if method not in {"GET", "HEAD"} else None,
        method=method,
        headers=headers,
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            return resp.status, resp.read(), resp.headers.get("ETag")
    except urllib.error.HTTPError as err:
        if method in {"GET", "HEAD"} and err.code == 404:
            return 404, b"", None
        if if_match and err.code == 412:
            return 412, b"", None
        raise


def stamp_release_version(commit):
    if not re.fullmatch(r"[a-f0-9]{8}", commit):
        raise ValueError("invalid release version")
    target = ROOT / "godot" / "scripts" / "release_version.gd"
    target.write_text(
        'extends RefCounted\n## Generated during export.\nconst ID := "' + commit.upper() + '"\n',
        encoding="utf-8",
    )


def write_preset():
    preset = ROOT / "godot" / "export_presets.cfg"
    preset.write_text(
        """[preset.0]

name="Windows Desktop"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter="restart-warning"
export_path=""
encrypt_pck=false
encrypt_directory=false
script_export_mode=2

[preset.0.options]

binary_format/embed_pck=true
binary_format/architecture="x86_64"
texture_format/s3tc_bptc=true
texture_format/etc2_astc=false
codesign/enable=false
application/modify_resources=true
application/product_name="Xenia"
application/file_description="Xenia"
"""
    )


def scan(exe: Path):
    b = exe.read_bytes()
    size, magic = struct.unpack_from("<QI", b, len(b) - 12)
    if magic != 0x43504447:
        raise SystemExit("Embedded package footer missing")
    pack = b[-12 - size : -12]
    if pack[:4] != b"GDPC":
        raise SystemExit("Unexpected embedded project format")
    scan_pack(pack)


def scan_pack(pack: bytes):
    private = [
        rb"-----BEGIN (?:[A-Z ]+ )?PRIVATE KEY-----",
        rb"(?i)\b(?:gh[pousr]_[a-z0-9]{30,}|github_pat_[a-z0-9_]{40,}|AKIA[A-Z0-9]{16})\b",
        rb"(?i)\b(?:password|api[_-]?key|secret[_-]?key|access[_-]?token)\s*[:=]\s*[\"'][^\"'\r\n]{8,}[\"']",
        rb"(?i)(?:[a-z]:[/\\]+users[/\\]|/home/[a-z0-9_-]+/)",
        rb"(?i)\b[a-z0-9._%+-]+@[a-z0-9.-]+\.(?:com|net|org|io)\b",
        rb"(?i)(?:[\x00/])(?:\.env(?:\.[a-z0-9_-]+)?|\.dev\.vars|session\.cfg|account\.cfg)(?:\x00|/)",
    ]
    hits = []
    if contains_private_term(pack, private_patterns()):
        hits.append("private-term")
    for i, pat in enumerate(private):
        matches = re.findall(pat, pack)
        if i == 4:
            matches = [m for m in matches if m.lower() not in {b"info@quaternius.com", b"quaternius@gmail.com"}]
        if matches:
            hits.append(i)
    approved = {b"dl.thinkcore.io", b"xenia-api.thinkcore.io", b"xenia-relay.thinkcore.io"}
    for host in set(m.lower() for m in re.findall(rb"(?:https?|wss?)://([a-zA-Z0-9._-]+)", pack)):
        if host in approved or host in {
            b"www.w3.org",
            b"creativecommons.org",
            b"www.khronos.org",
            b"khronos.org",
            b"quaternius.com",
            b"www.quaternius.com",
            b"github.com",
            b"godotengine.org",
        }:
            continue
        if re.fullmatch(rb"[0-9.]+", host) or host.endswith((b".local", b".internal", b".workers.dev")) or b"thinkcore" in host:
            hits.append("nonpublic-host")
    if hits:
        raise SystemExit("Build blocked by scan")
    print("scan passed")


DOWNLOAD_BASE = "https://dl.thinkcore.io/xenia/godot/"
VERSIONED_ZIP = re.compile(r"Xenia-Windows-([a-f0-9]{8})-([a-f0-9]{8})\.zip")
DOWNLOAD_BUTTON = re.compile(
    r'(<a\b[^>]*\bhref=")(https://dl\.thinkcore\.io/xenia/godot/Xenia-Windows-[a-f0-9]{8}-[a-f0-9]{8}\.zip)("[^>]*>)(.*?)(</a>)',
    re.DOTALL,
)
DOWNLOAD_LABEL = re.compile(
    r'<span>Download for Windows(?:<small class="download-version"[^>]*>[^<]*</small>)?</span>'
)


def render_download_page(text, filename=None, published_tree=None, auto_updates=False):
    """Keep the visible version and the actual download href inseparable."""
    def update(button):
        current = button.group(2).removeprefix(DOWNLOAD_BASE)
        target = filename if filename is not None else current
        version = VERSIONED_ZIP.fullmatch(target)
        if version is None:
            raise ValueError("download archive lacks a valid version")
        if published_tree is not None and version.group(2) != published_tree[:8]:
            raise ValueError("download archive does not match the published game tree")
        label = (
            '<span>Download for Windows'
            '<small class="download-version" style="display:block;font-size:.55em;'
            'font-weight:650;letter-spacing:.08em;margin-top:.35em">'
            f'Version {version.group(1).upper()}</small></span>'
        )
        content, count = DOWNLOAD_LABEL.subn(label, button.group(4))
        if count != 1:
            raise ValueError("download button label missing or ambiguous")
        return button.group(1) + DOWNLOAD_BASE + target + button.group(3) + content + button.group(5)

    updated, count = DOWNLOAD_BUTTON.subn(update, text)
    if count != 1:
        raise ValueError("versioned download button missing or ambiguous")
    if auto_updates:
        updated, count = re.subn(
            r'<div class="meta">[^<]*</div>',
            '<div class="meta">Free &middot; Windows 10/11, 64-bit &middot; automatic updates</div>',
            updated,
        )
        if count != 1:
            raise ValueError("download metadata missing or ambiguous")
    return updated


def update_pages(render):
    """Apply render(text) to every public alias of the download page.

    The Windows and Mac publishers run at the same time and share this page, so each write
    only succeeds against the copy it was made from, and is redone if the other got in first.
    """
    def draft(key):
        status, body, etag = s3_versioned("GET", key)
        if status != 200:
            raise SystemExit(f"download page missing: {key}")
        text = body.decode()
        return text, render(text), etag

    # Validate every public alias before replacing either page.
    drafts = [(key, *draft(key)) for key in PAGE_KEYS]
    changed = False
    for key, text, updated, etag in drafts:
        for _ in range(5):
            if updated == text:
                break
            status, _, _ = s3_versioned("PUT", key, updated.encode(), "text/html; charset=utf-8",
                                        "no-cache, max-age=0, must-revalidate", if_match=etag)
            if status != 412:
                print("updated page", key)
                changed = True
                break
            text, updated, etag = draft(key)
        else:
            raise SystemExit(f"download page kept changing: {key}")
    return changed


def point_pages(filename=None, published_tree=None, auto_updates=False):
    if not update_pages(lambda text: render_download_page(text, filename, published_tree, auto_updates)):
        print("download button version already current")


def put_immutable(path, content_type="application/zip"):
    key = f"xenia/godot/{path.name}"
    status, _ = s3("HEAD", key)
    if status == 200:
        _, existing = s3("GET", key)
        if hashlib.sha256(existing).hexdigest() != digest(path):
            raise SystemExit("immutable release filename already exists with different bytes")
        return
    s3("PUT", key, path.read_bytes(), content_type, "public, max-age=31536000, immutable")


def main():
    tree = godot_tree()
    status, marker = s3("GET", MARKER)
    published = marker.decode().strip() if status == 200 else ""
    manifest_status, manifest_body = s3("GET", LATEST_KEY)
    latest = verify_manifest(manifest_body) if manifest_status == 200 else None
    if latest and latest["tree"] == tree[:8]:
        # Both archives preceded the signed manifest; repair a partial page/marker publish safely.
        filename = f'Xenia-Windows-{latest["version"]}-{latest["tree"]}.zip'
        point_pages(filename, published_tree=tree, auto_updates=True)
        if published != tree:
            s3("PUT", MARKER, (tree + "\n").encode(), "text/plain")
        print("download already matches this game")
        return

    sequence = int(os.environ["GITHUB_RUN_NUMBER"])
    if latest and sequence <= latest["sequence"]:
        raise SystemExit("stale release workflow refused")
    private_patterns()
    signing_key = os.environ["XENIA_UPDATE_SIGNING_KEY"].encode("utf-8")
    launcher = Path(os.environ["XENIA_LAUNCHER"])
    if contains_private_term(launcher.read_bytes(), private_patterns()):
        raise SystemExit("launcher blocked by privacy scan")
    commit = subprocess.check_output(["git", "rev-parse", "--short=8", "HEAD"], cwd=ROOT, text=True).strip()
    stamp_release_version(commit)
    out = Path("/tmp/xenia-publish")
    out.mkdir(parents=True, exist_ok=True)
    write_preset()
    run([GODOT, "--headless", "--path", str(ROOT / "godot"), "--import"])
    exe = out / "Xenia.exe"
    run([GODOT, "--headless", "--path", str(ROOT / "godot"), "--export-release", "Windows Desktop", str(exe)])
    if not exe.exists():
        raise SystemExit("export did not write Xenia.exe")
    scan(exe)
    game_zip, bundle, envelope = create_release_packages(exe, launcher, out, commit, tree[:8], sequence, signing_key)
    put_immutable(game_zip)
    put_immutable(bundle)
    s3("PUT", LATEST_KEY, envelope, "application/octet-stream", "no-cache, max-age=0, must-revalidate")
    point_pages(bundle.name, published_tree=tree, auto_updates=True)
    s3("PUT", MARKER, (tree + "\n").encode(), "text/plain")
    print("published", bundle.name, digest(bundle))
    print("signed game update", game_zip.name, digest(game_zip))


if __name__ == "__main__":
    main()
