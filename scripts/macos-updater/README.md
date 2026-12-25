# macOS launcher

The public Mac ZIP contains `Xenia.app`, the stable auto-updating launcher. The launcher installs verified Godot game payloads into `~/Library/Application Support/Xenia/releases/` and starts the newest complete version. It checks for updates before launching and can play the last verified version if the update service is unavailable. No administrator access is required.

`latest.macos.manifest` is a bounded envelope containing a manifest and RSA-SHA256 signature, using the same release signing key as the Windows launcher. The Windows manifest, Windows ZIP names, and Windows launcher are unchanged. The publisher uploads immutable versioned macOS game archives before making the signed macOS manifest available. The launcher derives the official HTTPS path from validated version fields, verifies signature, size, archive SHA-256 and game-binary SHA-256, and rejects older sequences.

Build the universal launcher and run local tests:

```bash
./scripts/macos-updater/build.sh <temporary-output-directory> --run-tests
```
