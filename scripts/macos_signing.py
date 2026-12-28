"""Developer ID signing, notarization and disk images for the macOS release. Runs only on a Mac."""
import base64
import json
import os
import re
import secrets
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

from release_package import OPENSSL

ENVIRONMENT = (
    "APPLE_CERT_P12_BASE64",
    "APPLE_CERT_PASSWORD",
    "APPLE_TEAM_ID",
    "APPLE_API_KEY_P8_BASE64",
    "APPLE_API_KEY_ID",
    "APPLE_API_ISSUER_ID",
)
# Apple's public intermediate. A .p12 made outside Keychain Access often lacks it.
INTERMEDIATE = "https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer"
NOTARY_TIMEOUT = "45m"


def run(args, quiet=False, **kw):
    """Run a command. Arguments are never printed when quiet, because they hold a password."""
    if not quiet:
        print("+", " ".join(map(str, args)), flush=True)
    result = subprocess.run(list(map(str, args)), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, **kw)
    if result.returncode:
        raise SystemExit(f"{args[0]} {args[1]} failed" + ("" if quiet else f":\n{result.stdout}"))
    return result.stdout


def decode_secret(name):
    try:
        return base64.b64decode("".join(os.environ[name].split()), validate=True)
    except ValueError:
        raise SystemExit(f"{name} is not valid base64") from None


def pick_identity(listing, team):
    """The hash of the team's Developer ID Application identity in `security find-identity` output."""
    found = re.findall(r'\b([0-9A-F]{40}) "Developer ID Application: [^"]*\(([A-Z0-9]{10})\)"', listing)
    hashes = {digest for digest, owner in found if owner == team}
    if not hashes:
        raise SystemExit("APPLE_CERT_P12_BASE64 holds no valid Developer ID Application certificate "
                         "with its private key for APPLE_TEAM_ID")
    return sorted(hashes)[0]


class Signer:
    """Signs with one identity. Without notary credentials (tests), notarizing does nothing."""

    def __init__(self, identity="-", keychain=None, notary=None):
        self.identity = identity
        self.keychain = keychain
        self.notary = notary
        self.cleanup = None

    @classmethod
    def developer_id(cls):
        missing = [name for name in ENVIRONMENT if not os.environ.get(name)]
        if missing:
            raise SystemExit("Apple signing secrets missing: " + ", ".join(missing))
        work = Path(tempfile.mkdtemp(prefix="xenia-signing-"))
        signer = cls()
        keychain = work / "signing.keychain-db"
        before = re.findall(r'"([^"]+)"', run(["security", "list-keychains", "-d", "user"]))

        def cleanup():
            subprocess.run(["security", "list-keychains", "-d", "user", "-s", *before], check=False)
            subprocess.run(["security", "delete-keychain", str(keychain)], check=False, capture_output=True)
            shutil.rmtree(work, ignore_errors=True)

        signer.cleanup = cleanup
        try:
            signer._import(work, keychain, before)
        except BaseException:
            cleanup()
            raise
        return signer

    def _import(self, work, keychain, before):
        password = secrets.token_hex(24)
        p12, p8 = work / "certificate.p12", work / "notary.p8"
        p12.write_bytes(decode_secret("APPLE_CERT_P12_BASE64"))
        p8.write_bytes(decode_secret("APPLE_API_KEY_P8_BASE64"))
        if b"PRIVATE KEY" not in p8.read_bytes():
            raise SystemExit("APPLE_API_KEY_P8_BASE64 is not an App Store Connect .p8 key")
        run(["security", "create-keychain", "-p", password, keychain], quiet=True)
        run(["security", "set-keychain-settings", "-lut", "21600", keychain])
        run(["security", "unlock-keychain", "-p", password, keychain], quiet=True)
        run(["security", "list-keychains", "-d", "user", "-s", keychain, *before])
        self._import_certificate(p12, keychain)
        run(["security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:", "-s",
             "-k", password, keychain], quiet=True)
        intermediate = work / "intermediate.cer"
        run(["curl", "-fsSL", "--retry", "3", "-o", intermediate, INTERMEDIATE])
        # Importing a certificate the keychain already holds is reported as an error; the check below decides.
        subprocess.run(["security", "import", str(intermediate), "-k", str(keychain)], check=False, capture_output=True)
        # The listing holds the certificate owner's name, so it stays out of the public log.
        listing = run(["security", "find-identity", "-v", "-p", "codesigning", keychain], quiet=True)
        self.identity = pick_identity(listing, os.environ["APPLE_TEAM_ID"].strip())
        self.keychain = keychain
        self.notary = ["--key", p8, "--key-id", os.environ["APPLE_API_KEY_ID"].strip(),
                       "--issuer", os.environ["APPLE_API_ISSUER_ID"].strip()]

    @staticmethod
    def _import_certificate(p12, keychain):
        def load(path):
            return subprocess.run(
                ["security", "import", str(path), "-k", str(keychain), "-f", "pkcs12",
                 "-P", os.environ["APPLE_CERT_PASSWORD"], "-T", "/usr/bin/codesign"],
                check=False, capture_output=True).returncode == 0

        if load(p12):
            return
        # macOS cannot read the encryption that OpenSSL 3 uses by default, so rewrite the file in the older form.
        pem, older = p12.with_name("certificate.pem"), p12.with_name("older.p12")
        for args in (
            ["pkcs12", "-in", p12, "-nodes", "-passin", "env:APPLE_CERT_PASSWORD", "-out", pem],
            ["pkcs12", "-export", "-in", pem, "-passout", "env:APPLE_CERT_PASSWORD", "-out", older,
             "-keypbe", "PBE-SHA1-3DES", "-certpbe", "PBE-SHA1-3DES", "-macalg", "sha1"],
        ):
            if subprocess.run([OPENSSL, *map(str, args)], check=False, capture_output=True).returncode:
                raise SystemExit("APPLE_CERT_P12_BASE64 is not a .p12 file that APPLE_CERT_PASSWORD opens")
        if not load(older):
            raise SystemExit("the certificate in APPLE_CERT_P12_BASE64 could not be imported")

    def __enter__(self):
        return self

    def __exit__(self, *_):
        if self.cleanup:
            self.cleanup()

    def _codesign(self, path, *options):
        args = ["codesign", "--force", "--sign", self.identity, *options]
        if self.notary:
            args += ["--timestamp", "--keychain", self.keychain]
        run([*args, path])

    def sign_app(self, app, entitlements=None):
        """Sign an app with one executable under the hardened runtime."""
        nested = [p for p in app.rglob("*") if p.suffix in {".dylib", ".framework", ".so", ".bundle"}]
        if nested:
            # Sign these inside out before the app; --deep is not a substitute.
            raise SystemExit(f"unsigned nested code in the macOS app: {nested[0].name}")
        options = ["--options", "runtime"]
        if entitlements:
            options += ["--entitlements", entitlements]
        self._codesign(app, *options)
        run(["codesign", "--verify", "--deep", "--strict", "--verbose=2", app])

    def sign_image(self, image):
        self._codesign(image)
        run(["codesign", "--verify", "--strict", "--verbose=2", image])

    def notarize_app(self, app):
        if not self.notary:
            return
        with tempfile.TemporaryDirectory() as d:
            archive = Path(d) / "upload.zip"
            run(["ditto", "-c", "-k", "--keepParent", app, archive])
            self._submit(archive)
        self._staple(app)
        self._check_ticket(app)
        run(["spctl", "--assess", "--type", "execute", app])

    def notarize_image(self, image):
        if not self.notary:
            return
        self._submit(image)
        self._staple(image)
        self._check_ticket(image)
        run(["spctl", "--assess", "--type", "open", "--context", "context:primary-signature", image])

    @staticmethod
    def _check_ticket(path):
        # Unlike spctl, this still means something on a machine where Gatekeeper is turned off.
        run(["codesign", "--verify", "--strict", "--check-notarization", "-R=notarized", path])

    def _submit(self, path):
        print("notarizing", path.name, flush=True)
        result = subprocess.run(
            list(map(str, ["xcrun", "notarytool", "submit", path, *self.notary, "--wait",
                           "--timeout", NOTARY_TIMEOUT, "--output-format", "json"])),
            capture_output=True, text=True)
        try:
            answer = json.loads(result.stdout)
        except ValueError:
            answer = {}
        if result.returncode == 0 and answer.get("status") == "Accepted":
            print("notarized", path.name, flush=True)
            return
        print("notary answer:", answer.get("status") or answer.get("message") or result.stderr.strip()[-2000:])
        if answer.get("id"):
            log = subprocess.run(list(map(str, ["xcrun", "notarytool", "log", answer["id"], *self.notary])),
                                 capture_output=True, text=True)
            try:
                for issue in json.loads(log.stdout).get("issues") or []:
                    print(f'  {issue.get("severity")}: {issue.get("path")}: {issue.get("message")}')
            except ValueError:
                print("  the notary log could not be read")
        raise SystemExit("Apple did not notarize the macOS build")

    def _staple(self, path):
        # The ticket can take a moment to reach Apple's servers after the build is accepted.
        for wait in (10, 30, 60, 0):
            if subprocess.run(["xcrun", "stapler", "staple", str(path)], check=False).returncode == 0:
                break
            time.sleep(wait)
        run(["xcrun", "stapler", "validate", path])


def make_disk_image(app, dest):
    """A compressed disk image with the app beside a shortcut to Applications."""
    with tempfile.TemporaryDirectory() as d:
        stage = Path(d) / "Xenia"
        stage.mkdir()
        run(["ditto", app, stage / app.name])
        (stage / "Applications").symlink_to("/Applications")
        for attempt in range(4):
            result = subprocess.run(
                ["hdiutil", "create", "-volname", "Xenia", "-srcfolder", str(stage), "-fs", "HFS+",
                 "-format", "UDZO", "-ov", str(dest)], capture_output=True, text=True)
            if result.returncode == 0:
                break
            # hdiutil fails now and then with "Resource busy" on shared runners.
            print(result.stderr.strip(), flush=True)
            time.sleep(5 * (attempt + 1))
        else:
            raise SystemExit("could not create the macOS disk image")
    run(["hdiutil", "verify", dest])
    return dest
