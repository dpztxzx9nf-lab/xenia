# Xenia: agent handoff (read this first)

Updated December 20, 2026, 11:50 AM MT, for any builder continuing Xenia, including ChatGPT Codex as a fallback builder. Older notes that say not to use Codex no longer apply to this fallback.

## Keep this repo safe to make public
Any model or agent that edits this repo must keep it safe to make public.
- Do not commit secrets, keys, passwords, tokens, or `.env` files.
- Do not commit personal names, emails, local usernames, home or laptop paths, player data, or raw server addresses.
- Do not commit Cloudflare account hosts, account ids, or deploy credentials.
- The public online address may stay: `wss://xenia-relay.thinkcore.io/ws`.
- Before every push, run `python3 scripts/check-public-safe.py`. If it fails, fix the files and do not push.
- Do not change repository visibility. Do not make this repo public.
- Do not force-push, and do not rewrite history.
- Open a pull request by default. Xenia may merge and publish an approved Windows game build, and may merge other PRs only when explicitly authorized. Workers open PRs only. Do not deploy unrelated services or change repository visibility as part of a Windows release.

## Approved Windows releases

Merging a GitHub PR does not update the public Windows download. After merging an approved change that belongs in the Windows game:

1. Export the Windows build from the approved merged game commit.
2. Before uploading, scan the build and ZIP contents for keys, passwords, tokens, nonpublic server addresses, and personal or player data. Stop and fix any findings before uploading.
3. Upload the ZIP under a new, unique filename for this build. Never overwrite an older release ZIP to ship a new build.
4. Point the Windows download button on the live download page, the README button, and the download link in SECURITY.md at the same new ZIP. Keep the invite link as [Download Xenia for Windows](https://dl.thinkcore.io/xenia/).
5. Download through the regular live page button, with no query string. Compare the downloaded ZIP's SHA-256 to the scanned ZIP and confirm the live page, README, and SECURITY.md all point at that build before calling the release complete.

Docs-only merges, including download-link updates, do not trigger another export or upload.


## Engine and where the game lives
- **The live game is Godot 4.8, GDScript, GL Compatibility renderer, in `godot/`** (`godot/project.godot`, scenes in `godot/scenes`, scripts in `godot/scripts`). The owner is already on Godot. Do not ask him to pick an engine, and do not port back to Unreal or Three.js.
- This repo holds only the Godot game. The old Unreal project is not here.
- `main` is the Godot game: it combines the online PLAY work (old PR #167, `grok/godot-online`) with the approved range character meshes (old PR #168, `codex/range-characters`).

## Run it
Linux box:
```
/tmp/godot48/Godot_v4.8-stable_linux.x86_64 --path godot
/tmp/godot48/Godot_v4.8-stable_linux.x86_64 --headless --path godot --import
/tmp/godot48/Godot_v4.8-stable_linux.x86_64 --headless --path godot --quit-after 2
```
The owner's Windows play copy is a local folder started by `Play-Xenia-Godot.bat`, which runs Godot against that folder. Do not write the real local path into this repo.
```
Godot_v4.8-stable_win64.exe --path <local play folder>
```
That folder is a plain file copy, not a git checkout. Laptop installs are file copies, not GitHub releases. The old Unreal updater rules (`C:\Projects\Xenia`, R2 publish) do not apply to it.

Controls on the pushed branch: WASD move, Left Shift sprint, Ctrl/C crouch, Space jump, mouse orbit camera, left click melee or fire, R reload, number keys pick a weapon (1 unarmed, 9 Glock), mouse wheel cycles weapons, Tab full globe map, Esc back/quit. More in `godot/README.md`.

## In progress right now: pistol holds
- **The latest pistol work is on this branch, `docs/codex-handoff`.** It is a snapshot, copied at 11:51 AM MT, of the uncommitted edits in `godot/scripts/mockup_human.gd`, `godot/scripts/player.gd`, and `godot/scripts/orbit_camera.gd`. `cursor/character-mockups-5f85` on GitHub does not have these edits. Continue the pistol holds from this branch. Do not restart them from `cursor/character-mockups-5f85`.
- Goal: pistol holds first, judged against Call of Duty.
- Method the owner approved (11:35 AM MT): let the pistol animation clips drive the arms, attach the gun to the right hand (a child of a right-hand `BoneAttachment3D`) so it cannot float, use Godot `TwoBoneIK3D` only to keep the left hand on the grip, and pose the fingers around the grip. The right hand on the grip is the orientation anchor.
- Tactical sprint: one-handed in the dominant (right) hand, raised up and off to the side, like COD, from the owner's two reference images. The left hand leaves the grip.
- Normal sprint: COD-style, on Left Shift. Tactical sprint: double-tap Shift.
- Left mouse fires. F is not for firing.
- Not done yet as of about 11:50 AM MT: the Glock is attached to the right hand. Tactical sprint, checked with `tac=true`, holds the pistol upright beside the head in the right hand, but the left arm stays up in front instead of swinging back, and the body still leans about 20 degrees. The left support hand sits low, under the grip, and the fingers do not wrap over the right hand. M18 and Desert Eagle were not started. `orbit_camera.gd` still has local camera hotkeys, and `mockup_human.gd` still has debug prints. Remove both before any release.

## Next, in order
1. Finish the pistol holds (idle, aim, normal sprint, tactical sprint, reload).
2. Sniper, then the other guns one at a time, including the regular-sprint stock angle beside the shoulder and real collision between weapon and character.
3. Tighten combat feel.
4. One small map of endless zombie rounds.
Skip gun game and free-for-all until that fight is fun.

## Decisions the owner already made
- Godot is the engine. Do not reopen the engine choice.
- PC only. The phone version was dropped.
- Characters: the Godot build's playable characters are the **Quaternius Superhero male and female** bodies (`godot/mockup_assets/`). In the earlier Unreal work the owner chose Unreal's default Manny and Quinn as the character standard. The Godot files were not changed to Manny and Quinn; do not swap the bodies without the owner's pick.
- Art: bold, clean shapes and flat saturated color, no outlines of any kind. Shape and feel before texture detail. Matte, not glossy.
- Mockups before any major or easy-to-see visual change or new art asset; wait for the owner's pick.
- Guns are held and animated the way they are used, including sprints. Show in-game screenshots before calling a hold done.
- For ordinary development changes, keep tests lightweight (headless import and quit-after). The pre-push scan and Windows release verification above still apply.
- If the owner is playing, an update may restart the game only after the in-game countdown "Restarting in 5, 4, 3, 2, 1" (the Godot build shows it when a `restart-warning` file appears next to `project.godot`).
- Follow the approval boundaries and Windows release procedure above. Never force-push.
- Keep replies to the owner short, lead with the result, one step at a time.

## Do not redo
- Do not rebuild the skeleton, lobby, globe, camera, or character Customize from scratch.
- Do not bring back old Unreal systems, the Unreal test suites, snapshot labs, or the Three.js fallback.
- Do not restart the pistol work from `cursor/character-mockups-5f85`. The newer pistol edits are on `docs/codex-handoff`.
- Do not add phone/mobile work, or gun game and free-for-all modes yet.

## Old docs (history only, not instructions)
The old Unreal docs (`README.md`, `NOTES.md`, `DESIGN.md`, `PLAN-gemini.md`, `docs/`) are not in this repo. This file wins.
