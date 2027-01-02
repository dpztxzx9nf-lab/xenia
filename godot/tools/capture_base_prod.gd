extends Node
## Stills of location perks, a stalled generator, and the base status panel.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_base_prod.tscn -- --no-signin --out=<folder>

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Perks := preload("res://scripts/player_bases/base_perks.gd")
const Prod := preload("res://scripts/player_bases/base_production.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D


func _ready() -> void:
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Save.path = "user://capture_base_prod.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	var bases: Node3D = p.player_bases
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.fov = 68.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	await _shot_at(bases, camera, out, "water", _water_spot(), "Dock", true)
	await _shot_at(bases, camera, out, "desert", _desert_spot(), "Solar", true)
	await _shot_at(bases, camera, out, "forest", _forest_spot(), "Woodpile", true)
	await _shot_at(bases, camera, out, "gas", _gas_spot(), "FuelDrum", true)
	await _shot_status(bases, camera, out)
	await _shot_stalled(bases, camera, out)
	Save.wipe()
	get_tree().quit()


func _shot_at(bases: Node3D, camera: Camera3D, out: String, name: String, spot: Vector3, piece: String, kit: bool) -> void:
	bases.wipe()
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	for i in 16:
		await get_tree().physics_frame
	if not bases.plant_core(spot):
		print("no place for ", name, ": ", bases.last_error, " at ", spot)
		return
	bases._yaw = 0.0
	bases.walls_tier = 1
	if kit:
		bases._set_station("generator", 6, 1)
		bases._set_station("greenhouse", 13, 1)
		bases._set_station("water", 15, 1)
		bases._set_station("gunsmith", 2, 1)
	bases._raise()
	p.zone.atmosphere.set_time_of_day(13.0)
	p.zone.atmosphere.snap()
	for i in 24:
		p.player.health = 100.0
		await get_tree().physics_frame
	_frame(bases, camera, piece)
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		layer.offset.x = 9999.0
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	if name != "stalled_setup":
		get_viewport().get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
		print("WROTE ", name, " perks ", Perks.line(bases.perks()), " piece ", piece)
	RenderingServer.render_loop_enabled = false


func _frame(bases: Node3D, camera: Camera3D, piece: String) -> void:
	var node: Node3D = bases._root.get_node_or_null(piece) if bases._root else null
	var look: Vector3 = node.global_position + Vector3.UP * 0.7 if node else p.zone.to_global(bases.core_at() + Vector3.UP)
	var away := Vector3(3.4, 2.1, 4.2)
	if piece == "Dock" and node:
		away = node.global_transform.basis * Vector3(4.6, 2.4, -3.2)
	camera.global_position = look + away
	camera.look_at(look)
	camera.make_current()


func _shot_status(bases: Node3D, camera: Camera3D, out: String) -> void:
	bases.prod["fuel"] = 1.2
	bases.prod["scrap"] = 0.0
	bases.status_ui.open(bases)
	await get_tree().process_frame
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		layer.offset.x = 0.0 if layer == bases.status_ui else 9999.0
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join("status.jpg"), 0.9)
	print("WROTE status")
	bases.status_ui.close()
	RenderingServer.render_loop_enabled = false


func _shot_stalled(bases: Node3D, camera: Camera3D, out: String) -> void:
	await _shot_at(bases, camera, out, "stalled_setup", _dry_spot(), "", true)
	bases.prod = Prod.fresh()
	bases.prod["fuel"] = 0.0
	bases.prod["wood"] = 0.0
	bases.shut_down = false
	bases._raise()
	bases._mark_bays()
	bases._glow()
	p.zone.atmosphere.set_time_of_day(22.0)
	p.zone.atmosphere.snap()
	for i in 16:
		await get_tree().physics_frame
	_frame(bases, camera, "")
	var gen: Vector3 = p.zone.to_global(bases.bay_spot(6) + Vector3.UP * 2.2)
	camera.global_position = gen + Vector3(2.8, 0.6, 3.2)
	camera.look_at(gen)
	camera.make_current()
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		layer.offset.x = 9999.0
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join("stalled.jpg"), 0.9)
	var signs := PackedStringArray()
	for each in bases._signs:
		if each is Label3D:
			signs.append((each as Label3D).text)
	print("WROTE stalled powered=", bases.powered(), " perks ", Perks.line(bases.perks()), " signs ", signs)
	RenderingServer.render_loop_enabled = false


func _dry_spot() -> Vector3:
	var field := Places.field()
	for x in range(-200, 400, 20):
		for z in range(-200, 400, 20):
			var spot := Vector3(float(x), field.height_at(float(x), float(z)), float(z))
			var row := Perks.survey(spot)
			if bool(p.player_bases.valid_surface(spot)["ok"]) and String(row["station"]) == "" and row["desert"] != true:
				return spot
	return Places.stand([&"camp", 48.0, 36.0])


func _water_spot() -> Vector3:
	var field := Places.field()
	for z in range(-400, 1200, 20):
		for side: float in [-1.0, 1.0]:
			var x: float = field.river_x(float(z)) + side * 36.0
			var spot := Vector3(x, field.height_at(x, float(z)), float(z))
			if bool(p.player_bases.valid_surface(spot)["ok"]) and Perks.survey(spot)["water"] == true:
				return spot
	return Places.stand([&"camp", 48.0, 36.0])


func _desert_spot() -> Vector3:
	var field := Places.field()
	for x in range(3600, 5000, 40):
		for z in range(-400, 400, 40):
			var spot := Vector3(float(x), field.height_at(float(x), float(z)), float(z))
			if bool(p.player_bases.valid_surface(spot)["ok"]) and Perks.survey(spot)["desert"] == true:
				return spot
	return Vector3(4200.0, Places.height_at(4200.0, -200.0), -200.0)


func _forest_spot() -> Vector3:
	var field := Places.field()
	for x in range(-500, 200, 30):
		for z in range(-1200, -200, 30):
			var spot := Vector3(float(x), field.height_at(float(x), float(z)), float(z))
			if bool(p.player_bases.valid_surface(spot)["ok"]) and Perks.survey(spot)["forest"] == true:
				return spot
	return Places.stand([&"timber_lodge", 40.0, 30.0])


func _gas_spot() -> Vector3:
	var gas := Places.stand([&"main_street", -20.0, 43.0])
	for dx in range(-80, 90, 10):
		for dz in range(-80, 90, 10):
			var spot := gas + Vector3(float(dx), 0.0, float(dz))
			spot.y = Places.height_at(spot.x, spot.z)
			if bool(p.player_bases.valid_surface(spot)["ok"]) and String(Perks.survey(spot)["station"]) != "":
				return spot
	return Places.stand([&"camp", 48.0, 36.0])
