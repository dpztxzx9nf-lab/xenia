"""Create an authenticated Windows updater payload and offline launcher bundle."""
import base64
import hashlib
import os
from pathlib import Path
import re
import subprocess
import tempfile
import zipfile

OPENSSL = os.environ.get("XENIA_OPENSSL", "openssl")
PUBLIC = Path(__file__).with_name("windows-updater") / "update-public-key.txt"
TRUST = PUBLIC.with_name("UpdateTrust.cs")
LATEST_KEY = "xenia/godot/latest.windows.manifest"
FIELDS = re.compile(rb"XENIA-UPDATE-1\nsequence=([1-9][0-9]{0,17})\nversion=([a-f0-9]{8})\ntree=([a-f0-9]{8})\nzip_size=([1-9][0-9]{0,9})\nzip_sha256=([a-f0-9]{64})\nexe_size=([1-9][0-9]{0,9})\nexe_sha256=([a-f0-9]{64})\n")


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def openssl(args, **kwargs):
    return subprocess.run([OPENSSL, *map(str, args)], check=True, capture_output=True, **kwargs)


def verify_manifest(envelope, public_key=PUBLIC):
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
    seq, version, tree, zip_size, zip_hash, exe_size, exe_hash = (v.decode("ascii") for v in match.groups())
    if int(zip_size) > 2147483648 or int(exe_size) > 2147483648:
        raise ValueError("update exceeds size cap")
    return {"sequence": int(seq), "version": version, "tree": tree, "zip_size": int(zip_size), "zip_sha256": zip_hash, "exe_size": int(exe_size), "exe_sha256": exe_hash}


def sign_manifest(payload, private_key, public_key=PUBLIC):
    if not FIELDS.fullmatch(payload):
        raise ValueError("invalid release payload")
    with tempfile.TemporaryDirectory() as d:
        key = Path(d) / "signing.pem"
        fd = os.open(key, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "wb") as f:
            f.write(private_key)
        data = Path(d) / "manifest"
        data.write_bytes(payload)
        signature = openssl(["dgst", "-sha256", "-sign", key, data]).stdout
    envelope = base64.b64encode(payload) + b"\n" + base64.b64encode(signature) + b"\n"
    verify_manifest(envelope, public_key)
    return envelope


def check_launcher(launcher, public_key=PUBLIC, trust_source=TRUST):
    source = trust_source.read_text(encoding="utf-8-sig")
    xml = re.search(r'<RSAKeyValue>.*?</RSAKeyValue>', source).group(0)
    modulus = re.search(r'<Modulus>(.*?)</Modulus>', xml).group(1)
    public_modulus = openssl(["rsa", "-pubin", "-in", public_key, "-noout", "-modulus"]).stdout.strip().split(b"=", 1)[1]
    if base64.b64decode(modulus) != bytes.fromhex(public_modulus.decode()) or '<Exponent>AQAB</Exponent>' not in xml:
        raise ValueError("launcher trust key differs from the release verification key")
    data = launcher.read_bytes()
    if not data.startswith(b"MZ") or xml.encode("utf-16-le") not in data:
        raise ValueError("launcher artifact is not the expected pinned-key executable")


def create_release_packages(exe, launcher, out, version, tree, sequence, private_key, public_key=PUBLIC, trust_source=TRUST):
    if not re.fullmatch(r"[a-f0-9]{8}", version) or not re.fullmatch(r"[a-f0-9]{8}", tree) or not 0 < sequence < 10**18:
        raise ValueError("invalid version or release sequence")
    check_launcher(launcher, public_key, trust_source)
    raw = out / f"Xenia-Game-{version}-{tree}.zip"
    bundle = out / f"Xenia-Windows-{version}-{tree}.zip"
    with zipfile.ZipFile(raw, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        z.write(exe, "Xenia.exe")
    with zipfile.ZipFile(raw) as z:
        if z.namelist() != ["Xenia.exe"] or z.testzip() is not None:
            raise ValueError("game archive check failed")
    payload = ("XENIA-UPDATE-1\n" f"sequence={sequence}\nversion={version}\ntree={tree}\n" f"zip_size={raw.stat().st_size}\nzip_sha256={digest(raw)}\n" f"exe_size={exe.stat().st_size}\nexe_sha256={digest(exe)}\n").encode("ascii")
    envelope = sign_manifest(payload, private_key, public_key)
    with zipfile.ZipFile(bundle, "w", compression=zipfile.ZIP_STORED) as z:
        z.write(launcher, "Xenia.exe")
        z.write(raw, "bootstrap.zip")
        z.writestr("bootstrap.manifest", envelope)
    with zipfile.ZipFile(bundle) as z:
        if z.namelist() != ["Xenia.exe", "bootstrap.zip", "bootstrap.manifest"] or z.testzip() is not None or z.read("bootstrap.manifest") != envelope:
            raise ValueError("launcher bundle check failed")
    return raw, bundle, envelope
