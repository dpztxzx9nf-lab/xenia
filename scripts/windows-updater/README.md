# Windows launcher

The public ZIP contains the stable `Xenia.exe` launcher, `bootstrap.zip`, and its signed `bootstrap.manifest`. Extract the three files together once. The launcher installs verified game payloads into per-user managed version directories and launches the newest complete version. It checks for updates before launching, offers the installed version during a download, and does not stop a running game. The previous valid version is retained for recovery. The official Playtest is not involved.

`latest.windows.manifest` is a bounded envelope containing a manifest and RSA-SHA256 signature. The public verification key is embedded in the launcher; the signing key is supplied only to the publisher using the encrypted `XENIA_UPDATE_SIGNING_KEY` setting. The publisher uploads immutable versioned archives before making the signed manifest available. The launcher derives the fixed official HTTPS path from validated version fields, verifies signature, size, archive SHA-256, exact file list and executable SHA-256, and rejects older sequences. No executable is launched from an incomplete transaction. Release IDs on the website, manifest and Godot lobby match. Do not use an unsigned manifest, arbitrary URL, or overwrite a versioned archive.

Build and run local fixture tests on Windows:

```powershell
./scripts/windows-updater/build.ps1 -OutputDirectory <temporary-output-directory> -RunTests
```

The Windows updater test workflow also checks that Python/OpenSSL signed bootstrap packages are accepted by the compiled Windows verifier. These tests use ephemeral keys, never production credentials. The launcher is not Authenticode-signed; update manifests are independently signed and verified. Protect the signing key and use the official download page for the initial launcher. A compromised signing key requires a trusted launcher migration; never disable verification as a workaround.
