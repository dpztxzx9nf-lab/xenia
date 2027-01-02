extends Node
## Stills of a player's base at each tier, from inside and outside, by day and at night.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_bases.tscn -- --no-signin --out=<folder>
## Add --only=<part of a name> for some of them.

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

## name -> [tier, where the camera is, what it looks at, hour], from the core.
const SHOTS := {
	"yard1": [1, Vector3(1.0, 2.6, 13.0), Vector3(0, 1.4, -4), 13.0],
	"yard2": [2, Vector3(1.0, 2.6, 13.0), Vector3(0, 1.4, -4), 13.0],
	"yard3": [3, Vector3(1.0, 2.6, 13.0), Vector3(0, 1.4, -4), 13.0],
	"over3": [3, Vector3(18, 20, 27), Vector3(0, 0, 0), 13.0],
	"out3": [3, Vector3(9, 2.2, 30), Vector3(-2, 3, 0), 13.0],
	"home1": [1, Vector3(-6.0, 1.9, -2.4), Vector3(-10.9, 1.6, -9), 13.0],
	"home2": [2, Vector3(-6.0, 1.9, -1.9), Vector3(-10.9, 1.8, -9), 13.0],
	"home3": [3, Vector3(-6.0, 1.9, -1.4), Vector3(-10.4, 2.0, -9), 13.0],
	"inside3": [3, Vector3(-8.5, 1.9, -8.5), Vector3(-11.6, 0.9, -12), 13.0],
	"inside3b": [3, Vector3(-12.3, 1.9, -8.6), Vector3(-8.6, 0.8, -12), 13.0],
	"pantry1": [1, Vector3(-11.6, 1.75, -8.9), Vector3(-8.6, 1.0, -8.3), 13.0],
	"pantry3": [3, Vector3(-11.0, 1.7, -8.6), Vector3(-8.6, 0.9, -8.6), 13.0],
	"fridge2": [2, Vector3(-11.2, 1.75, -9.4), Vector3(-8.7, 0.95, -11.3), 13.0],
	"fridgeopen3": [3, Vector3(-11.0, 1.7, -9.9), Vector3(-8.6, 0.95, -11.3), 13.0],
	"plansheet3": [3, Vector3(-11.0, 1.7, -9.9), Vector3(-8.6, 0.95, -11.3), 13.0],
	"planpack3": [3, Vector3(-11.0, 1.7, -9.9), Vector3(-8.6, 0.95, -11.3), 13.0],
	"shop3": [3, Vector3(3.5, 1.9, -3.5), Vector3(-3.5, 1.5, -11), 13.0],
	"bench3": [3, Vector3(5.0, 1.9, 0.0), Vector3(11, 1.4, 0), 13.0],
	"tower3": [3, Vector3(2.5, 2.0, 2.5), Vector3(10.4, 4.2, 10.4), 13.0],
	"night3": [3, Vector3(1.0, 2.6, 13.0), Vector3(0, 1.4, -4), 23.5],
	"nightout3": [3, Vector3(16, 6, 27), Vector3(0, 2, 0), 23.5],
	"beams3": [3, Vector3(14, 26, 56), Vector3(8, 0, 20), 23.5],
	"plan3": [2, Vector3(1.0, 2.6, 13.0), Vector3(0, 1.4, -4), 13.0],
	"farm1": [1, Vector3(1.0, 2.4, 11.5), Vector3(-2.0, 0.6, 2.5), 13.0],
	"farm3": [3, Vector3(0.6, 3.4, 12.5), Vector3(0, 0.6, 0), 10.0],
	"farmbeds3": [3, Vector3(2.8, 1.9, 8.6), Vector3(5.8, 0.5, 5.4), 10.0],
	"farmglass3": [3, Vector3(-2.2, 1.9, 9.2), Vector3(-5.8, 1.0, 5.4), 10.0],
	"farminside3": [3, Vector3(-5.6, 1.7, 4.6), Vector3(-5.6, 0.6, 7.0), 10.0],
	"farmwater3": [3, Vector3(-2.4, 1.9, -2.6), Vector3(-5.8, 0.7, -5.8), 10.0],
	"farmwater1": [1, Vector3(-2.4, 1.9, -2.6), Vector3(-5.8, 0.7, -5.8), 10.0],
	"farmnight3": [3, Vector3(0.6, 3.4, 12.5), Vector3(0, 0.6, 0), 23.0],
	"farmopen3": [3, Vector3(2.8, 1.9, 8.6), Vector3(5.8, 0.5, 5.4), 10.0],  # Frost got at these. With -- --year=3.4
	"farmcloth3": [3, Vector3(2.8, 1.9, 8.6), Vector3(5.8, 0.5, 5.4), 10.0],
	"lots2": [2, Vector3(1.0, 2.6, 13.0), Vector3(-3, 1.0, -4), 13.0],
}
const LAYOUT := ["turret", "armory", "gunsmith", "turret", "garage", "vault", "generator", "turret", "home", "tower", "tower", "tower", "garden", "greenhouse", "garden", "water"]

var p: Node3D


func _ready() -> void:
	var out := "user://"
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
	Save.path = "user://capture_bases.json"
	Save.wipe()
	# Nothing is drawn until a still is due. This needs --fixed-fps 60, or physics falls behind.
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	var bases: Node3D = p.player_bases
	var spot := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70), Vector3(120, 0, -40)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	for i in 20:
		await get_tree().physics_frame
	p.player.look_yaw = 0.0
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	bases.banner = true
	bases.clan_tag = "WOLF"
	bases.gate_locked = false
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.fov = 68.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	for shot: String in SHOTS:
		if only != "" and not shot.contains(only):
			continue
		var row: Array = SHOTS[shot]
		var tier: int = row[0]
		bases.walls_tier = tier
		for i in Catalog.BAYS:
			bases._bays[str(i)] = {"kind": LAYOUT[i], "tier": tier}
		bases._farm = {
			"12": _bed(bases, [[1, 1.0], [2, 1.0], [0, 0.7], [3, 1.0]]), "13": _bed(bases, [[2, 1.0], [4, 1.0], [2, 0.6], [1, 0.4]]), "14": _bed(bases, [[1, 0.6], [0, 0.2], [4, 0.6], [2, 0.3]]),
			"15": {"at": Time.get_unix_time_from_system(), "water": 9.0, "food": 120.0, "drink": 150.0}}
		for key: String in ["12", "14"]:
			bases._farm[key]["nip"] = [1.0, 0.3, 1.0, 1.0] if shot.contains("open") else [0.0, 0.0, 0.0, 0.0]
			bases._farm[key]["cover"] = int(Time.get_unix_time_from_system()) if shot.contains("cloth") else 0
		bases._stood_at = Vector3.INF
		bases.larder = {"potato": 60, "canned_food": 25, "corn": 40, "raw_meat": 40, "vegetable_soup": 30, "meat_potatoes": 40} if tier == 3 else {"potato": 30, "canned_food": 8, "raw_meat": 20, "vegetable_soup": 6}
		bases.fridge_open = shot.contains("open")
		bases._raise()
		p.zone.atmosphere.set_time_of_day(row[3])
		p.zone.atmosphere.snap()
		for i in 30:
			p.player.health = 100.0
			await get_tree().physics_frame
		var at: Vector3 = bases.core_at()
		var from: Vector3 = at + row[1]
		from.y = maxf(from.y, Places.height_at(from.x, from.z) + 1.2)
		camera.global_position = p.zone.to_global(from)
		camera.look_at(p.zone.to_global(at + row[2]))
		camera.make_current()
		for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
			layer.offset.x = 0.0 if shot.begins_with("plan") else 9999.0
		if shot.begins_with("lots"):
			bases.builder.close()
			for i in [1, 2, 8, 9]:
				bases._bays.erase(str(i))
			bases._raise()
			await get_tree().physics_frame
		if shot == "plansheet3":
			p.survival.satchel.clear()
			p.survival.satchel.add("vegetable_soup", 4)
			p.survival.satchel.add("potato", 9)
			p.get_node(^"Wildlife").raw_meat = 6
			bases.larder_ui.open(bases, "fridge")
			await get_tree().process_frame
		elif shot == "planpack3":
			bases.larder_ui.close()
			p.survival.satchel.add("canned_food", 14)
			p.survival.lining = 3
			p.find_child("Backpack", true, false).get_parent()._open_pack()
			for i in 30:
				await get_tree().process_frame
		elif shot.begins_with("plan"):
			bases._bays.erase("8")
			bases._bays.erase("1")
			bases._raise()
			bases.builder.show_builder(bases)
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(out.path_join(shot + ".jpg"), 0.9)
		print("WROTE ", shot, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		RenderingServer.render_loop_enabled = false
	Save.wipe()
	get_tree().quit()


func _bed(bases: Node3D, crops: Array) -> Dictionary:
	return {"at": bases.Farm.now(), "beds": crops.map(func(each: Array) -> Array: return [each[0], each[1], 600.0])}
