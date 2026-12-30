# Xenia development guide

**Godot 4.8, GDScript, Windows, GL Compatibility.** The game lives in `godot/`. Work from the current checkout and task; historical branch handoffs and old control lists are not current instructions.

## Development
- The owner plays the public Xenia download. The old Xenia Playtest copy is retired: never recreate it, or create or pin another playable copy. Use isolated scratch copies only for QA.
- Motion and feel are tuned in the motion gym, a room inside the game (`godot/scripts/gym`, MOTION GYM in the lobby for the owner, `-- --gym` in a debug build). It runs the real player, guns and zombies. When the owner pastes a text that starts with `XENIA FEEL`, put it into the source with `python3 scripts/apply-feel.py`. To add a slider, make its number a `static var` where it lives and list it in `feel_values.gd`; only the gym writes it.
- Inspect `git status` and current files first. Preserve concurrent changes, the shared skeleton, player saves, and existing gameplay.
- Never interrupt a running game. An authorized restart uses the in-game restart countdown; otherwise the next normal launch loads updates.
- Prioritize readable art, believable human proportions, visible animated-body hit registration, responsive controls, audio, and stable frame times. Preserve both perspectives and keyboard/mouse and controller support. Keep the shared online world, local modes, practice, and email sign-in distinct. Change balance, rules, roster, or features only when requested.
- Before opening a pull request that changes `godot/`, run `GODOT=<Godot 4.8> python3 scripts/check-game.py`. Pull requests and the publish step run it too, because an export can succeed with a broken script. For a quick smoke test, run `godot --headless --path godot --editor --import --quit` and `godot --headless --path godot --quit-after 2` with Godot 4.8. Use isolated saves; test relevant gameplay on Windows and report actual results and limits. Prefer current settings and code over historical `godot/README.md` details.
- Before committing a new GLB, run `GODOT=<Godot 4.8> python3 scripts/optimize-glb.py --write <file>`. It shrinks the file with gltfpack only if Godot still imports the same nodes, materials, skins, animations and collision. Never use gltfpack's compression or quantization: Godot 4.8 cannot load them.

## Privacy and release
- Local first. Open PRs when requested; merge or publish only with explicit owner approval. Never force-push, rewrite history, change visibility, deploy unrelated services, or reconnect Cloudflare for the download.
- Never commit secrets, credentials, personal names/emails, local usernames/paths, player data, or nonpublic server addresses. Before every push run `python3 scripts/check-public-safe.py` and fix any failure. Supply private-term configuration securely outside the checkout; CI uses the encrypted setting.
- A push to main starts the Windows publishing workflow. It also starts the macOS workflow, which signs and notarizes the Mac download once the Apple secrets are set. An already-published Godot tree skips export and upload. For an approved game release, verify the completed build scan, unique ZIP name, regular download button, README/SECURITY links, and downloaded hash. Keep non-game PRs outside the Godot tree to avoid triggering a new game export.
