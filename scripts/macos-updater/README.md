# macOS launcher

The public Mac download contains `Xenia.app`, the stable auto-updating launcher. The launcher installs verified Godot game payloads into `~/Library/Application Support/Xenia/releases/` and starts the newest complete version. It checks for updates before launching and can play the last verified version if the update service is unavailable. No administrator access is required.

`latest.macos.manifest` is a bounded envelope containing a manifest and RSA-SHA256 signature, using the same release signing key as the Windows launcher. The Windows manifest, Windows ZIP names, and Windows launcher are unchanged. The publisher uploads immutable versioned macOS game archives before making the signed macOS manifest available. The launcher derives the official HTTPS path from validated version fields, verifies signature, size, archive SHA-256 and game-binary SHA-256, and rejects older sequences.

## Signed and notarized releases

`.github/workflows/publish-macos.yml` runs for every push to main, and by hand from the Actions tab. It checks and exports the game on Linux, where importing it is much faster. The rest runs on a Mac: it signs the game with the hardened runtime, has Apple notarize it, and staples the ticket. It then does the same for the launcher that carries the game, and for the disk image, `Xenia-macOS-<version>-<build>.dmg`. The launcher downloads later game updates from the same signed and stapled app.

It needs these repository secrets, and skips with a notice while any of them is missing:

| Secret | What it holds |
| --- | --- |
| `APPLE_CERT_P12_BASE64` | Developer ID Application certificate with its private key, as a `.p12` in base64 |
| `APPLE_CERT_PASSWORD` | The password of that `.p12` |
| `APPLE_TEAM_ID` | The 10-character team ID |
| `APPLE_API_KEY_P8_BASE64` | App Store Connect team API key (`.p8`) in base64, Developer role |
| `APPLE_API_KEY_ID` | That key's ID |
| `APPLE_API_ISSUER_ID` | The issuer ID shown above the list of team keys |

Until the first notarized release is live, the Windows workflow keeps publishing the ad-hoc signed ZIP. After that it leaves the Mac download alone, so a notarized build is never replaced by an unsigned one. Notarized releases count their update sequence from 1000000000 for the same reason.

A Developer ID certificate names its owner, and anyone can read that name from the signed app. On an individual Apple membership it is the person's legal name. Add the secrets only once that is settled, and update the Mac steps in `README.md` when the first notarized release is live: they describe the ZIP.

`game.entitlements` is empty on purpose. The game is pure GDScript with no plug-ins, microphone or camera, so it needs no exception from the hardened runtime. A GDExtension would need library validation turned off and its own signature; a microphone would need the audio input entitlement and a usage description in both apps.

## Build and test

Build the universal launcher and run local tests:

```bash
./scripts/macos-updater/build.sh <temporary-output-directory> --run-tests
```

On a Mac, build the whole disk image without an Apple account and open the app from it:

```bash
GODOT=<Godot 4.8> python3 scripts/test_macos_app.py --export <new-directory>
python3 scripts/test_macos_app.py <that-directory>/game.zip <new-output-directory>
```
