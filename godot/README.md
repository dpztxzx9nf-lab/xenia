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
- Hold right click: aim the held gun
- R: reload the held gun
- 1: unarmed
- 2: hold the AK-47 preview
- 3: hold the M4 preview
- Tab: open or close the full globe map
- On the full map: drag so the globe surface follows the pointer, wheel to zoom, click to mark, right click or click a mark to remove it
- Esc: close the full map, or open the pause menu (Resume, Settings, Return to Lobby) in the open world, or quit from the lobby
- F2: Career

## What runs

- Lobby with XENIA, PLAY, PRIVATE MATCH, GUN RANGE, Customize, SETTINGS, QUIT on the left, and INVITE on the right
- GUN RANGE opens a picker for Standard, Close, and Long Range practice. All three keep the current character and full weapon roster. Tab opens loadout and resupply. Flick Switch and Moving Targets are 30-second challenges with hits, accuracy, and a retry button. Escape returns to the range picker, then to the lobby. Both playable characters use the refined casual outfits in the range; colors picked in Customize still apply.
- PLAY loads a spherical planet of radius 18000, still walkable all the way around
- A restart-warning file next to project.godot starts a centered countdown, then quits
- A corner minimap shows the area around the player, nearby zombies, and nearby marks
- Tab opens a full globe map in space that can be panned, zoomed, and marked. It shows the player and location marks, not zombies
- Gravity pulls toward the planet center, and the camera stays upright relative to the surface
- Dry ground, hills and rocks, late-afternoon sky
- Zombies wander near their pack, notice the player when close, and chase
- Left click swings a short melee hit, or fires the held gun. Each gun has its own fire mode, rate, damage, magazine, recoil, and sound. R reloads. A few hits kill a zombie
- Shots stop at walls. Headshots do double damage, and leg damage can drop a zombie to a crawl
- Zombies that reach the player deal damage on a short cooldown
- Health bar, zombie count, and kill count. Death returns the player to camp

## Placeholder

- PRIVATE MATCH, SETTINGS, and INVITE open a short notice. They are not wired to matchmaking, options, or friends.
- The player is the Quaternius Superhero Male or Female body, chosen in the lobby.

To regenerate the range character meshes after an art change, run the Godot executable with "--headless --path godot res://tools/bake_range_characters.tscn" from the repository root.

The fit of the gallery outfits (shoulders, waist, sleeves, collars and trouser taper) comes from `godot --headless --path godot -s res://tools/tailor_people.gd`. It changes only the shape, so UVs, weights, colors and layers stay as authored. Run it once on a newly baked person; a fitted mesh is marked and refused the second time.

## Open world

PLAY starts at a survivor camp on the planet's north pole, beside a crossroads. Main Street runs east from it, and a 1.8 km loop of two-lane highway joins the gas station, the barn and the country houses. North of that loop the road climbs into Rocky Mountain Pass, with a gorge bridge, a fire lookout and a timber lodge. `scripts/open_world.gd` runs it. Regions stream through `scripts/world_regions.gd` and `scripts/region_streamer.gd`.

The place is built in layers, each script extending the one before: `zone_builder.gd` (shared shapes and batching), `zone_land.gd` (roads, ground and woods), `zone_props.gd` (cars, walls and other pieces), `zone_landmarks.gd` (gas station, barn, houses and roadside) and `zone_map.gd` (camp, town and where zombies stand). Roads are lines and bends in `zone_land.gd`; the paving, markings, guard rails and power lines follow from them. Every road is one flat surface at the same height, for vehicles later.

- Everyone in the online world sees the same zombies. One player's game runs them, and another takes over when it leaves or stops answering.
- A player who goes down can be revived by someone nearby. Alone, they return to camp.
- Zombies gather around the gas station, the barn, the houses and the town.
- Supply runs: a crate lands more than 100 m from camp, marked by a column of light, a waypoint and the corner map. Use picks it up, holding Use sets it down, and it falls if its carrier goes down. Bringing it through the camp gate refills ammo and health for everyone who helped. The next crate lands 45 seconds later. The rules are in `scripts/supply_run.gd` and run wherever the zombies do: the dedicated server, one player's game on the relay, or alone
- Zombies leave people in camp alone. The supply table there refills health and ammo.

The game and the dedicated server each build the map from the same seed, so both must run the same version. `SHARED_WORLD` in `scripts/net.gd` names it: change that name whenever something solid moves, and older games are sent to the relay instead.

After changing anything solid, bake the walking area again: `godot --headless --path godot res://tools/bake_zone_nav.tscn`. To check the open world alone: `godot --headless --path godot res://tools/qa_open_world.tscn -- --no-signin`, and the same with `qa_supply_run.tscn` for supply runs and `qa_highway.tscn` for the roads, buildings and zombie positions.

## Zombie rounds

Local Games opens Zombie Rounds, solo offline or with an online room code. The host runs the round and guests send their hits.

- Start with a pistol and 500 points. Hits, kills, headshots, melee kills, revives, and cleared rounds earn points
- Use (E, or D-pad up) at the supply counter buys guns, ammo, health, and upgrades. It also opens the loading bay and the upper deck, and holding it revives a downed friend
- Round 1 sends walkers and the freshly turned. Flankers and lurkers join in round 2, howlers and crawlers in round 3, armored and heavier zombies in round 4, and the Foreman every fifth round. A howl speeds up the zombies near the howler for a few seconds. Zombies follow a navigation mesh that is rebuilt when a door opens
- Weapon racks on the walls sell one gun each, swap to it once you own it, and refill its ammo for less. An ammo crate refills every gun. The armor stand sells plates, which take hits before health, and refills them. Plates also refill at the start of a round
- `scripts/zombie_rounds.gd` is the mode, on top of the `private_match.gd` that Last Stand and Extraction share. Waves are in `zombie_rounds_waves.gd`, and the place of every station on each map in `zombie_rounds_stations.gd`
- To check the mode alone: `godot --headless --path godot res://tools/qa_zombie_rounds.tscn -- --no-signin --map=depot`, and the same with `substation` and `drydock`
- Red drums explode when shot, hurt anyone close, and come back each round
- Best round, kills, and unlocked jackets are saved on this PC in `user://zombie_progress.cfg`
- Everyone in a room needs the same game version. A mismatch ends the match with a message
