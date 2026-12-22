import base64
import os
from pathlib import Path
import tempfile
import subprocess
import unittest
import zipfile
from release_package import create_release_packages, verify_manifest, check_launcher, openssl, digest, PUBLIC, TRUST


class ReleasePackageTests(unittest.TestCase):
    def test_round_trip_and_tamper(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            key, public, trust = (root / name for name in ("key.pem", "public.pem", "Trust.cs"))
            openssl(["genpkey", "-algorithm", "RSA", "-pkeyopt", "rsa_keygen_bits:2048", "-out", key])
            openssl(["pkey", "-in", key, "-pubout", "-out", public])
            modulus = openssl(["rsa", "-pubin", "-in", public, "-noout", "-modulus"]).stdout.strip().split(b"=", 1)[1]
            xml = '<RSAKeyValue><Modulus>' + base64.b64encode(bytes.fromhex(modulus.decode())).decode() + '</Modulus><Exponent>AQAB</Exponent></RSAKeyValue>'
            trust.write_text(xml, encoding="utf-8")
            # Actual C# artifact compilation is exercised by build.ps1. This checks its pinned-key requirement and the package format separately.
            launcher = root / "launcher.exe"
            launcher.write_bytes(b"MZ" + xml.encode("utf-16-le"))
            game = root / "game.exe"
            fixture = os.environ.get("XENIA_TEST_FIXTURE")
            game.write_bytes(Path(fixture).read_bytes() if fixture else b"MZ" + b"game fixture" * 100)
            raw, bundle, envelope = create_release_packages(game, launcher, root, "aabbccdd", "11223344", 10, key.read_bytes(), public, trust)
            release = verify_manifest(envelope, public)
            self.assertEqual(release["version"], "aabbccdd")
            self.assertEqual(release["sequence"], 10)
            self.assertEqual(release["zip_sha256"], digest(raw))
            self.assertEqual(release["exe_sha256"], digest(game))
            with zipfile.ZipFile(bundle) as z:
                self.assertEqual(z.namelist(), ["Xenia.exe", "bootstrap.zip", "bootstrap.manifest"])
                self.assertEqual(z.read("bootstrap.zip"), raw.read_bytes())
                self.assertEqual(z.read("bootstrap.manifest"), envelope)
            verifier = os.environ.get("XENIA_TEST_VERIFIER")
            if verifier and fixture:
                record = root / "signed.manifest"
                record.write_bytes(envelope)
                subprocess.run([verifier, str(root / "install"), str(record), str(raw), str(trust), "aabbccdd", "--fixture"], check=True)
            with self.assertRaises(Exception):
                verify_manifest(envelope.replace(envelope[:2], b"XX", 1), public)
            with self.assertRaises(Exception):
                verify_manifest(envelope, PUBLIC)
            launcher.write_bytes(b"MZwrong key")
            with self.assertRaises(ValueError):
                check_launcher(launcher, public, trust)

    def test_compiled_launcher_pins_production_public_key(self):
        launcher = os.environ.get("XENIA_TEST_LAUNCHER")
        if launcher:
            check_launcher(Path(launcher), PUBLIC, TRUST)
        else:
            self.skipTest("compiled launcher path not supplied")


if __name__ == "__main__":
    unittest.main()
