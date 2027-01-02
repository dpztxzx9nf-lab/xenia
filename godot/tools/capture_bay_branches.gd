extends Node
## Stills of specialized bays at the compound, with the player in a live skin.
## xvfb-run godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_bay_branches.tscn -- --no-signin --out=<folder>

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D
var bases: Node3D
var out := "user://"
var cam := Camera3D.new()


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Save.path = "user://capture_bay_branches.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(12)
	for pack: Dictionary in p._packs:
		pack["rest"] = 1e9
	bases = p.player_bases
	bases.trade.add_hardware(20000, "QA")
	bases.trade.add_scrap(20000, "QA")
	var spot := _spot()
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await ticks(20)
	if p.player.camera_rig:
		p.player.camera_rig.set_first_person(false)
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error, " at ", spot)
		get_tree().quit(1)
		return
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	bases._raise()
	if not _raise_all():
		print("could not raise: ", bases.last_error)
		get_tree().quit(1)
		return
	p.zone.atmosphere.set_time_of_day(11.0)
	p.zone.atmosphere.snap()
	cam.fov = 52.0
	cam.far = 400.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.top_level = true
	add_child(cam)
	await ticks(20)
	await _yard()
	await _shot("solar_array", bases._bay_with("generator"), 4.6)
	await _shot("ammo_press", bases._bay_with("gunsmith"), 4.2)
	await _shot("fuel_depot", bases._bay_with("garage"), 6.4)
	await _shot("trade_post", bases._bay_with("vault"), 4.2)
	await _ui_shot()
	get_tree().quit()


func _spot() -> Vector3:
	var guesses: Array[Vector3] = [
		Places.stand([&"camp", 160.0, 120.0]),
		Places.stand([&"camp", 48.0, 36.0]),
	]
	for spot in guesses:
		if bool(bases.valid_surface(spot)["ok"]):
			return spot
	var flat := Vector3.INF
	var least := INF
	for x in range(-600, 700, 45):
		for z in range(-600, 600, 45):
			var spot := Vector3(x, Places.height_at(x, z), z)
			var low := INF
			var high := -INF
			for k in 8:
				var h := Places.height_at(x + sin(TAU * k / 8.0) * 12.0, z + cos(TAU * k / 8.0) * 12.0)
				low = minf(low, h)
				high = maxf(high, h)
			if spot.y < 1.0 or high - low > 4.0 or high - low >= least or not bool(bases.valid_surface(spot)["ok"]):
				continue
			least = high - low
			flat = spot
	return flat if flat.is_finite() else guesses[0]


func _up(kind: String, bay: int, to: int, branch: String) -> bool:
	if not bases.place_or_upgrade(kind, bay):
		return false
	while int(bases.bay_of(bay).get("tier", 0)) < to:
		var tier := int(bases.bay_of(bay)["tier"])
		if Catalog.has_branch(kind) and branch != "" and tier >= Catalog.BRANCH_FROM and String(bases.bay_of(bay).get("branch", "")) == "":
			if not bases.set_branch(bay, branch):
				return false
		if not bases.place_or_upgrade(kind, bay):
			return false
	if Catalog.has_branch(kind) and branch != "" and String(bases.bay_of(bay).get("branch", "")) == "":
		return bases.set_branch(bay, branch)
	return int(bases.bay_of(bay).get("tier", 0)) == to


func _raise_all() -> bool:
	for i in 5:
		if not bases.place_or_upgrade("walls", -1):
			return false
	if not _up("generator", 0, 5, "solar"):
		return false
	if not _up("gunsmith", 1, 5, "ammo_press"):
		return false
	if not _up("vault", 2, 5, "trade_post"):
		return false
	if not _up("garage", 4, 5, "fuel_depot"):
		return false
	if not _up("turret", 6, 5, ""):
		return false
	bases._raise()
	return true


func _hud(hide: bool) -> void:
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		if layer == bases.upgrade:
			continue
		layer.offset.x = 9999.0 if hide else 0.0


func _front(bay: int) -> Vector3:
	return Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, bases._yaw + Catalog.bay_turn(bay))


func _stand_player(at: Vector3, bay: int) -> void:
	var stand := at + _front(bay) * 1.8 + _front(bay).cross(Vector3.UP) * 1.1
	stand.y = Places.height_at(stand.x, stand.z) + 0.1
	p.player.global_position = p.zone.to_global(stand)
	p.player.velocity = Vector3.ZERO
	p.player.look_yaw = atan2(at.x - stand.x, at.z - stand.z)
	if p.player.camera_rig:
		p.player.camera_rig.yaw = p.player.look_yaw
		p.player.camera_rig.set_first_person(false)


func _yard() -> void:
	_hud(true)
	var core: Vector3 = bases.core_at()
	_stand_player(core + Vector3(0.0, 0.0, 2.0), 0)
	await ticks(8)
	var from := core + Vector3(7.5, 5.2, 9.5)
	from.y = maxf(from.y, Places.height_at(from.x, from.z) + 3.2)
	cam.look_at_from_position(p.zone.to_global(from), p.zone.to_global(core + Vector3.UP * 1.4))
	cam.force_update_transform()
	cam.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 8:
		await get_tree().process_frame
		cam.make_current()
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().get_texture().get_image().save_png(out.path_join("compound_yard.png"))
	print("WROTE compound_yard")
	RenderingServer.render_loop_enabled = false


func _shot(name: String, bay: int, back: float) -> void:
	var at: Vector3 = bases.bay_spot(bay)
	_stand_player(at, bay)
	_hud(true)
	await ticks(8)
	var from := at + _front(bay) * back + _front(bay).cross(Vector3.UP) * 1.6 + Vector3.UP * 2.3
	from.y = maxf(from.y, Places.height_at(from.x, from.z) + 1.6)
	cam.look_at_from_position(p.zone.to_global(from), p.zone.to_global(at + Vector3.UP * 1.25))
	cam.force_update_transform()
	cam.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 8:
		await get_tree().process_frame
		cam.make_current()
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out)
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("WROTE ", name, " bay ", bay, " ", bases.bay_of(bay), " at ", at)
	RenderingServer.render_loop_enabled = false
	p.player.camera_rig.camera.make_current()


func _ui_shot() -> void:
	_hud(false)
	var bay: int = bases._bay_with("gunsmith")
	var at: Vector3 = bases.bay_spot(bay)
	p.player.global_position = p.zone.to_global(at + Vector3(0.0, 0.1, 1.4))
	bases.upgrade.show_bay(bases, bay)
	RenderingServer.render_loop_enabled = true
	await ticks(8)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("upgrade_ui.png"))
	print("WROTE upgrade_ui")
	bases.upgrade.close()
	RenderingServer.render_loop_enabled = false
