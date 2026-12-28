"""Create an authenticated macOS updater payload and launcher app bundle."""
import os
import re
import shutil
import stat
import subprocess
import zipfile
from pathlib import Path

from release_package import digest, openssl
import tempfile
import base64

PUBLIC = Path(__file__).with_name("macos-updater") / "update-public-key.txt"
WINDOWS_PUBLIC = Path(__file__).with_name("windows-updater") / "update-public-key.txt"
LATEST_KEY = "xenia/godot/latest.macos.manifest"
FIELDS = re.compile(
    rb"XENIA-MACOS-UPDATE-1\nsequence=([1-9][0-9]{0,17})\nversion=([a-f0-9]{8})\ntree=([a-f0-9]{8})\n"
    rb"zip_size=([1-9][0-9]{0,9})\nzip_sha256=([a-f0-9]{64})\nbin_size=([1-9][0-9]{0,9})\nbin_sha256=([a-f0-9]{64})\n"
)
APP_BINARY = "Xenia.app/Contents/MacOS/Xenia"
LAUNCHER_BINARY = "Xenia.app/Contents/MacOS/Xenia"
LAUNCHER_PLIST = "Xenia.app/Contents/Info.plist"
LAUNCHER_ICON = "Xenia.app/Contents/Resources/Xenia.icns"
BOOTSTRAP_ZIP = "Xenia.app/Contents/Resources/bootstrap.zip"
BOOTSTRAP_MANIFEST = "Xenia.app/Contents/Resources/bootstrap.manifest"


def verify_macos_manifest(envelope, public_key=PUBLIC):
    if PUBLIC.read_bytes() != WINDOWS_PUBLIC.read_bytes():
        raise ValueError("macOS launcher trust key differs from the Windows release verification key")
    if len(envelope) > 16384:
        raise ValueError("update envelope too large")
    parts = envelope.split(b"\n")
    if len(parts) != 3 or parts[2] != b"":
        raise ValueError("bad update envelope")
    payload, signature = (base64.b64decode(p, validate=True) for p in parts[:2])
    with tempfile.TemporaryDirectory() as d:
        data = Path(d) / "manifest"
        sig = Path(d) / "signature"
        data.write_bytes(payload)
        sig.write_bytes(signature)
        openssl(["dgst", "-sha256", "-verify", public_key, "-signature", sig, data])
    match = FIELDS.fullmatch(payload)
    if not match:
        raise ValueError("invalid signed release fields")
    seq, version, tree, zip_size, zip_hash, bin_size, bin_hash = (v.decode("ascii") for v in match.groups())
    if int(zip_size) > 2147483648 or int(bin_size) > 2147483648:
        raise ValueError("update exceeds size cap")
    return {
        "sequence": int(seq),
        "version": version,
        "tree": tree,
        "zip_size": int(zip_size),
        "zip_sha256": zip_hash,
        "bin_size": int(bin_size),
        "bin_sha256": bin_hash,
    }


def sign_macos_manifest(payload, private_key, public_key=PUBLIC):
    if not FIELDS.fullmatch(payload):
        raise ValueError("invalid release payload")
    # Reuse the Windows envelope encoder only after the macOS payload is validated.
    # sign_windows_manifest checks XENIA-UPDATE-1, so sign locally with the same OpenSSL flow.
    with tempfile.TemporaryDirectory() as d:
        key = Path(d) / "signing.pem"
        fd = os.open(key, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(private_key)
        data = Path(d) / "manifest"
        data.write_bytes(payload)
        signature = openssl(["dgst", "-sha256", "-sign", key, data]).stdout
    envelope = base64.b64encode(payload) + b"\n" + base64.b64encode(signature) + b"\n"
    verify_macos_manifest(envelope, public_key)
    return envelope


def zip_unix(path, arcname, executable=False):
    info = zipfile.ZipInfo(arcname)
    info.compress_type = zipfile.ZIP_DEFLATED
    mode = 0o755 if executable or path.is_dir() else 0o644
    if path.is_dir():
        info.external_attr = (stat.S_IFDIR | mode) << 16
        info.filename = arcname.rstrip("/") + "/"
        return info, b""
    info.external_attr = (stat.S_IFREG | mode) << 16
    return info, path.read_bytes()


def add_tree(archive, root, prefix):
    for path in sorted(root.rglob("*")):
        rel = path.relative_to(root).as_posix()
        arcname = f"{prefix}/{rel}" if prefix else rel
        executable = path.is_file() and (path.name == "Xenia" or os.access(path, os.X_OK))
        info, data = zip_unix(path, arcname, executable=executable and path.is_file())
        archive.writestr(info, data)


def write_game_archive(app_dir, dest):
    with zipfile.ZipFile(dest, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        add_tree(z, app_dir, "Xenia.app")
    with zipfile.ZipFile(dest) as z:
        if APP_BINARY not in z.namelist() or z.testzip() is not None:
            raise ValueError("macOS game archive check failed")
    return dest


def write_launcher_app(app_dir, launcher, icon, bootstrap_zip, envelope, plist):
    macos = app_dir / "Contents" / "MacOS"
    resources = app_dir / "Contents" / "Resources"
    macos.mkdir(parents=True)
    resources.mkdir(parents=True)
    binary = macos / "Xenia"
    binary.write_bytes(Path(launcher).read_bytes())
    binary.chmod(0o755)
    (app_dir / "Contents" / "Info.plist").write_bytes(Path(plist).read_bytes())
    (app_dir / "Contents" / "PkgInfo").write_bytes(b"APPL????")
    (resources / "Xenia.icns").write_bytes(Path(icon).read_bytes())
    (resources / "bootstrap.zip").write_bytes(Path(bootstrap_zip).read_bytes())
    (resources / "bootstrap.manifest").write_bytes(envelope)
    return app_dir


def create_launcher_app(game_app, launcher, icon, plist, out, version, tree, sequence, private_key, public_key=PUBLIC):
    """Write the game update archive, its signed manifest, and the unsigned launcher app that carries both."""
    if not re.fullmatch(r"[a-f0-9]{8}", version) or not re.fullmatch(r"[a-f0-9]{8}", tree) or not 0 < sequence < 10**18:
        raise ValueError("invalid version or release sequence")
    game_bin = Path(game_app) / "Contents" / "MacOS" / "Xenia"
    if not game_bin.is_file():
        raise ValueError("macOS game binary missing")
    raw = Path(out) / f"Xenia-Game-macOS-{version}-{tree}.zip"
    write_game_archive(Path(game_app), raw)
    payload = (
        "XENIA-MACOS-UPDATE-1\n"
        f"sequence={sequence}\nversion={version}\ntree={tree}\n"
        f"zip_size={raw.stat().st_size}\nzip_sha256={digest(raw)}\n"
        f"bin_size={game_bin.stat().st_size}\nbin_sha256={digest(game_bin)}\n"
    ).encode("ascii")
    envelope = sign_macos_manifest(payload, private_key, public_key)
    launcher_app = Path(out) / "launcher" / "Xenia.app"
    if launcher_app.exists():
        raise ValueError("launcher staging directory already exists")
    write_launcher_app(launcher_app, launcher, icon, raw, envelope, plist)
    return raw, launcher_app, envelope


def create_macos_packages(game_app, launcher, icon, plist, out, version, tree, sequence, private_key, public_key=PUBLIC):
    raw, launcher_app, envelope = create_launcher_app(
        game_app, launcher, icon, plist, out, version, tree, sequence, private_key, public_key
    )
    bundle = Path(out) / f"Xenia-macOS-{version}-{tree}.zip"
    codesign = shutil.which("codesign")
    if codesign:
        subprocess.run([codesign, "--force", "--deep", "--sign", "-", str(launcher_app)], check=True)
    with zipfile.ZipFile(bundle, "w") as z:
        add_tree(z, launcher_app, "Xenia.app")
    with zipfile.ZipFile(bundle) as z:
        names = set(z.namelist())
        required = {LAUNCHER_BINARY, LAUNCHER_PLIST, LAUNCHER_ICON, BOOTSTRAP_ZIP, BOOTSTRAP_MANIFEST}
        if not required <= names or z.testzip() is not None or z.read(BOOTSTRAP_MANIFEST) != envelope:
            raise ValueError("macOS launcher bundle check failed")
        mode = z.getinfo(LAUNCHER_BINARY).external_attr >> 16
        if not mode & stat.S_IXUSR:
            raise ValueError("macOS launcher lost its executable permission")
    return raw, bundle, envelope
