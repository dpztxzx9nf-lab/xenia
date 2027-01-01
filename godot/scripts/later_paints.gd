extends RefCounted
## Paints that nothing wears when the world opens and that turn up in the middle of play, as the first
## flare, the first burning bottle and the first find do. zombie_warmup.gd draws each of them while the
## world loads, because the first time holds the picture, for up to half a second on Windows.
##
## Each row is whether many are drawn at once, and a shader or what kind() in paint_watch.gd tells of a
## plain paint. To find what is missing, play or run any test in a debug build with `-- --late-paints`.

const PAINTS := [
	[true, "res://scripts/world_gen/surfaces/style_prop.gdshader"],  # supply_shelf
	[true, "res://scripts/world_gen/lamp_glow.gdshader"],  # poi_streamer
	[false, "res://scripts/world_gen/storm_drains/drain_water.gdshader"],  # drain_area
	[false, "res://shaders/flare_star.gdshader"],  # horizon_flare
	[false, "res://shaders/pace_ponytail.gdshader"],  # Ponytail
	[true, "res://shaders/signal_smoke.gdshader"],  # signal_smoke
	[false, "res://shaders/door_scratches.gdshader"],  # packed_view
	[true, "res://shaders/smoke_cloud.gdshader"],  # smoke_cloud
	[false, "res://shaders/gut_poncho.gdshader"],  # gut_poncho
	[false, "res://shaders/view_arm.gdshader"],  # first_person_preview
	[false, "res://shaders/view_hand.gdshader"],  # first_person_preview
	[false, [0, 0, 0, 0, 0, 0, 3, false, false, true, false, false, false, false, false, true, false, false, 0, false]],  # impact_fx
	[false, [0, 1, 0, 0, 0, 0, 3, false, false, true, false, false, false, false, false, true, false, false, 0, false]],  # squad_dbno
	[false, [0, 1, 0, 0, 1, 0, 3, false, false, false, false, false, false, false, false, false, false, false, 0, false]],  # open_world
	[false, [0, 1, 0, 0, 1, 0, 3, false, false, false, false, false, false, false, false, false, false, false, 1, false]],  # story_boat
	[false, [0, 1, 0, 0, 1, 0, 3, false, false, false, false, false, false, true, false, true, false, false, 0, false]],  # remote_player
	[true, [0, 1, 0, 0, 1, 0, 3, true, false, false, false, false, false, false, false, true, false, false, 0, false]],  # road_flare
	[false, [0, 1, 0, 2, 0, 0, 3, false, false, false, false, false, false, false, false, false, false, false, 0, false]],  # recon_drone_mesh, loot_beam, loot_pickup
	[false, [0, 1, 0, 2, 0, 0, 3, false, false, true, false, false, false, false, false, true, false, false, 0, false]],  # live_pings
	[false, [0, 1, 0, 2, 2, 0, 3, false, false, false, false, false, false, false, false, false, false, false, 0, false]],  # loot_beam
	[false, [0, 1, 1, 0, 0, 0, 3, false, false, false, false, false, false, false, false, true, false, false, 0, false]],  # road_flare
	[false, [0, 1, 1, 0, 1, 0, 3, false, false, false, false, false, false, false, false, true, false, false, 0, false]],  # road_flare
	[true, [0, 1, 1, 0, 3, 0, 3, true, false, false, false, false, false, false, false, false, false, false, 0, false]],  # road_flare, fire_glow
	[true, [1, 0, 0, 0, 0, 0, 3, false, false, true, false, false, false, false, false, false, false, false, 0, false]],  # fire_cell
	[true, [1, 0, 0, 1, 0, 0, 3, false, false, true, false, false, false, false, false, false, false, false, 0, false]],  # fire_cell
	[true, [1, 1, 0, 0, 0, 0, 3, true, true, false, false, false, false, false, false, false, false, false, 0, false]],  # vehicle_damage_fx
	[false, [1, 1, 0, 0, 0, 2, 3, false, false, false, false, false, false, false, false, false, false, false, 0, false]],  # open_world
	[false, [1, 1, 0, 0, 1, 0, 3, false, false, true, false, false, false, false, false, true, false, false, 0, false]],  # live_zone, frag_grenade
	[false, [1, 1, 0, 2, 2, 0, 3, false, false, true, false, false, false, false, false, true, false, false, 0, false]],  # molotov_cocktail, placeable_campfire
	[true, [1, 1, 0, 2, 2, 0, 3, false, false, true, false, false, false, false, false, true, false, false, 0, false]],  # fire_patch
	[false, [1, 0, 0, 0, 0, 0, 3, true, false, true, false, false, false, false, false, false, false, false, 0, false]],  # story_trail
	[false, [1, 1, 0, 0, 0, 0, 3, true, false, false, false, false, false, false, false, false, false, false, 0, false]],  # story_hydrant
	[false, [0, 0, 0, 2, 0, 0, 3, false, false, false, false, false, false, false, false, false, false, false, 0, false]],  # transit_ride
]
