"""Offline tests for signed macOS launcher packaging."""
import importlib.util
import os
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

from macos_release import create_macos_packages, verify_macos_manifest
from macos_signing import pick_identity
from release_package import digest, openssl, verify_manifest

ROOT = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("macos_publisher", ROOT / "publish-macos.py")
publisher = importlib.util.module_from_spec(spec)
spec.loader.exec_module(publisher)


def write_game_app(root: Path):
    app = root / "Xenia.app"
    binary = app / "Contents" / "MacOS" / "Xenia"
    binary.parent.mkdir(parents=True)
    binary.write_bytes(b"\xca\xfe\xba\xbe" + b"game-binary" * 20)
    binary.chmod(0o755)
    (app / "Contents" / "Info.plist").write_text("<plist>io.thinkcore.xenia</plist>")
    (app / "Contents" / "Resources").mkdir()
    (app / "Contents" / "Resources" / "Xenia.pck").write_bytes(b"GDPC" + b"pack")
    return app


class MacReleaseTests(unittest.TestCase):
    def test_signed_launcher_bundle_and_windows_manifest_untouched(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            key, public = root / "key.pem", root / "public.pem"
            openssl(["genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", key])
            openssl(["pkey", "-in", key, "-pubout", "-out", public])
            game = write_game_app(root / "game")
            launcher = root / "Xenia"
            launcher.write_bytes(b"\xca\xfe\xba\xbe" + b"launcher" * 20)
            launcher.chmod(0o755)
            icon = root / "Xenia.icns"
            icon.write_bytes(b"icns" + b"\0" * 12)
            plist = ROOT / "macos-updater" / "Info.plist"
            raw, bundle, envelope = create_macos_packages(
                game, launcher, icon, plist, root, "aabbccdd", "11223344", 11, key.read_bytes(), public
            )
            release = verify_macos_manifest(envelope, public)
            self.assertEqual(release["version"], "aabbccdd")
            self.assertEqual(release["sequence"], 11)
            self.assertEqual(release["zip_sha256"], digest(raw))
            self.assertEqual(raw.name, "Xenia-Game-macOS-aabbccdd-11223344.zip")
            self.assertEqual(bundle.name, "Xenia-macOS-aabbccdd-11223344.zip")
            with zipfile.ZipFile(bundle) as z:
                self.assertIn("Xenia.app/Contents/MacOS/Xenia", z.namelist())
                self.assertIn("Xenia.app/Contents/Resources/bootstrap.zip", z.namelist())
                self.assertEqual(z.read("Xenia.app/Contents/Resources/bootstrap.manifest"), envelope)
                self.assertTrue((z.getinfo("Xenia.app/Contents/MacOS/Xenia").external_attr >> 16) & 0o111)
            with self.assertRaises(Exception):
                verify_macos_manifest(envelope.replace(envelope[:2], b"XX", 1), public)
            windows_payload = (
                b"XENIA-UPDATE-1\nsequence=11\nversion=aabbccdd\ntree=11223344\n"
                b"zip_size=1\nzip_sha256=" + b"a" * 64 + b"\nexe_size=1\nexe_sha256=" + b"b" * 64 + b"\n"
            )
            with self.assertRaises(Exception):
                verify_manifest(envelope, public)
            self.assertTrue(windows_payload.startswith(b"XENIA-UPDATE-1"))

    def test_download_page_keeps_windows_button(self):
        page = (
            '<a class="btn" href="https://dl.thinkcore.io/xenia/godot/Xenia-Windows-aabbccdd-11223344.zip" download>'
            '<span>Download for Windows</span></a>'
            '<div class="mac-choice"><a class="btn btn-mac" href="https://dl.thinkcore.io/xenia/godot/Xenia-macOS-Launcher-00000000-11111111.zip" download>'
            '<span>Download for Mac (Apple Silicon &amp; Intel)<small class="mac-version">Version 00000000</small></span></a>'
            '<p class="mac-note">old</p></div>'
            '<ol><li class="mac-step">old mac step</li></ol>'
        )
        updated = publisher.render_macos_download(page, "Xenia-macOS-Launcher-aabbccdd-11223344.zip")
        self.assertIn("Xenia-Windows-aabbccdd-11223344.zip", updated)
        self.assertIn("Xenia-macOS-Launcher-aabbccdd-11223344.zip", updated)
        self.assertIn("automatic", updated)
        self.assertIn("last verified version offline", updated)
        self.assertNotIn("download the newest Mac zip", updated)

    def test_download_page_moves_to_the_notarized_image(self):
        page = (
            '<style></style><a class="btn" href="https://dl.thinkcore.io/xenia/godot/Xenia-Windows-aabbccdd-11223344.zip" download>'
            '<span>Download for Windows</span></a><ol></ol>'
        )
        zipped = publisher.render_macos_download(page, "Xenia-macOS-Launcher-aabbccdd-11223344.zip")
        self.assertIn("Open Anyway", zipped)
        image = "Xenia-macOS-aabbccdd-55667788.dmg"
        updated = publisher.render_macos_download(zipped, image)
        self.assertIn(f"{publisher.DOWNLOAD_BASE}{image}", updated)
        self.assertIn("Signed and notarized by Apple", updated)
        self.assertNotIn("Open Anyway", updated)
        self.assertNotIn("Launcher-aabbccdd", updated)
        self.assertIn("Xenia-Windows-aabbccdd-11223344.zip", updated)
        self.assertEqual(publisher.render_macos_download(updated, image), updated)
        self.assertEqual(publisher.render_macos_download(updated, "Xenia-macOS-Launcher-eeff0011-11223344.zip"), updated)

    def test_unsigned_build_never_replaces_a_notarized_one(self):
        live = {"sequence": publisher.NOTARIZED_SEQUENCE + 101, "tree": "00000000"}
        with patch.object(publisher, "release_ids", return_value=("aabbccdd", "1" * 40)), \
                patch.object(publisher, "live_manifest", return_value=(live, '"1"')), \
                patch.object(publisher, "export_game") as export, \
                patch.object(publisher.publisher, "s3", return_value=(404, b"")) as request:
            publisher.main()
        export.assert_not_called()
        self.assertTrue(all(call.args[0] == "GET" for call in request.call_args_list))

    def test_manifest_changed_meanwhile_is_kept(self):
        with patch.object(publisher.publisher, "s3_versioned", return_value=(412, b"", None)) as request:
            self.assertFalse(publisher.put_manifest(b"envelope", '"1"'))
        self.assertEqual(request.call_args.kwargs["if_match"], '"1"')

    def test_identity_must_belong_to_the_team(self):
        listing = (
            f'  1) {"A" * 40} "Apple Development: Someone (TEAM000001)"\n'
            f'  2) {"B" * 40} "Developer ID Application: Other (TEAM000002)"\n'
            f'  3) {"C" * 40} "Developer ID Application: Studio (Games) (TEAM000001)"\n'
        )
        self.assertEqual(pick_identity(listing, "TEAM000001"), "C" * 40)
        with self.assertRaises(SystemExit):
            pick_identity(listing, "TEAM000003")


if __name__ == "__main__":
    os.environ.setdefault("XENIA_OPENSSL", "openssl")
    unittest.main()
