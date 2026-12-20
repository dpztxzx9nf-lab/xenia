# Xenia Godot skeleton

Godot 4 project for the approved Xenia skeleton.

This folder is a playable first cut: lobby, a walkable globe, third-person walk / sprint / jump, orbit camera, sunset sky, zombies, melee combat, and a globe minimap.

## Open and run

1. Install [Godot 4](https://godotengine.org/download) (4.4 or newer; this branch was checked with 4.8).
2. Open Godot and import `godot/project.godot`.
3. Press Play. The lobby is the main scene. PLAY loads the globe.

From a terminal:

```
godot --path godot
```

Headless load check:

```
godot --headless --path godot --import
godot --headless --path godot --quit-after 2
```

## Controls

- WASD: walk
- Shift: sprint; double-tap and hold Shift while moving for tactical sprint
- Ctrl or C: crouch
- Space: jump
- Mouse: orbit camera
- Left click: melee swing, or fire the held gun
- Hold right click: aim with the Glock, M18, Desert Eagle, or HTI
- R: reload the held gun
- 1: unarmed
- 2: hold the AK-47 preview
- 3: hold the M4 preview
- Tab: open or close the full globe map
- On the full map: drag so the globe surface follows the pointer, wheel to zoom, click to mark, right click or click a mark to remove it
- Esc: close the full map, or back to the lobby from play, or quit from the lobby

## What runs

- Lobby with XENIA, PLAY, PRIVATE MATCH, GUN RANGE, Customize, SETTINGS, QUIT on the left, and INVITE on the right
- GUN RANGE opens a picker for Standard, Close, and Long Range practice. All three keep the current character and full weapon roster. Tab opens loadout and resupply. Flick Switch and Moving Targets are 30-second challenges with hits, accuracy, and a retry button. Escape returns to the range picker, then to the lobby. Both playable characters use the refined casual outfits in the range; colors picked in Customize still apply.
- PLAY loads a spherical planet of radius 18000, still walkable all the way around
- A restart-warning file next to project.godot starts a centered countdown, then quits
- A corner minimap shows the area around the player, nearby zombies, and nearby marks
- Tab opens a full globe map in space that can be panned, zoomed, and marked. It shows the player and location marks, not zombies
- Gravity pulls toward the planet center, and the camera stays upright relative to the surface
- Orange ground, a few simple hills and rocks, sunset sky
- Primitive zombies wander, notice the player when close, and chase slowly
- Left click swings a short melee hit, or fires the held gun. Each gun has its own fire mode, rate, damage, magazine, recoil, and sound. R reloads. A few hits kill a zombie
- Zombies that reach the player deal damage on a short cooldown
- Health bar, zombie count, and kill count. Death respawns the player on the globe

## Placeholder

- PRIVATE MATCH, SETTINGS, and INVITE open a short notice. They are not wired to matchmaking, options, or friends.
- The player is the Quaternius Superhero Male or Female body, chosen in the lobby. Zombies are still primitive humanoids.
- Sky is a flat sunset gradient with simple cream clouds.

To regenerate the range character meshes after an art change, run the Godot executable with "--headless --path godot res://tools/bake_range_characters.tscn" from the repository root.
