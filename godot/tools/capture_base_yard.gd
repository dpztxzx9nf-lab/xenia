extends Node
## Stills of a compound with yard defenses, paint, a moved gate, and a filled trophy wall.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_base_yard.tscn -- --no-signin --out=<folder>

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

const SHOTS := {
	"yard_defenses": [Vector3(-5.5, 2.4, 22.5), Vector3(-6.0, 0.8, 16.2), 13.0],
	"yard_night": [Vector3(22.2, 3.0, -6.0), Vector3(16.5, 2.4, -6.0), 23.2],
	"yard_over": [Vector3(20, 18, 22), Vector3(0, 0, 0), 13.0],
	"trophy_wall": [Vector3(-10.4, 1.7, -8.6), Vector3(-10.4, 1.35, -12.2), 13.0],
	"gate_side": [Vector3(22.5, 2.8, 0.4), Vector3(14.0, 1.4, 0.0), 13.0],
	"furniture": [Vector3(0.4, 1.8, 0.2), Vector3(2.6, 0.5, 2.6), 13.0],
}

var p: Node3D


func _ready() -> void:
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Save.path = "user://capture_base_yard.json"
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
	var spot := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	for i in 20:
		await get_tree().physics_frame
	if p.trading:
		p.trading.add_hardware(4000, "QA")
		p.trading.add_scrap(800, "QA")
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error)
	bases._yaw = 0.0
	bases.walls_tier = 2
	bases.place_or_upgrade("generator", bases.snap_bay_for("generator"))
	bases.place_or_upgrade("home", bases.snap_bay_for("home"))
	bases.gate_locked = false
	bases.gate_side = 1
	bases.wall_shape = 2
	bases.paint_i = 2
	bases.yard_flag = true
	bases.sign_text = "HOME"
	bases.banner = true
	bases.clan_tag = "WOLF"
	for pair: Array in [["spikes", 1], ["wire", 2], ["propane", 8], ["flood", 10], ["wall", 14], ["turret", 16], ["lamp", 26], ["bench", 25], ["crate", 32], ["table", 33], ["sign", 4], ["flag", 20]]:
		bases.place_yard(String(pair[0]), int(pair[1]), "HOME")
	bases.note_pelt("bear_pelt")
	bases.note_pelt("grizzly_pelt")
	bases.note_find("Trophy Pike")
	bases.note_tier("Walls tier 2")
	bases.trophies = bases.Trophy.add(bases.trophies, "kill", "Ash the Howler")
	bases.trophies = bases.Trophy.add(bases.trophies, "kill", "Red the Brute")
	bases._raise()
	print("LOOK gate_side=", bases.gate_side, " gate_at=", bases.gate_at(), " shape=", bases.wall_shape, " yard=", bases.yard.size(), " trophies=", bases.trophies.size(), " home=", Catalog.home_of(bases._bays))
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.fov = 68.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	for shot: String in SHOTS:
		var row: Array = SHOTS[shot]
		p.zone.atmosphere.set_time_of_day(row[2])
		p.zone.atmosphere.snap()
		for i in 24:
			p.player.health = 100.0
			await get_tree().physics_frame
		var at: Vector3 = bases.core_at()
		var from: Vector3 = at + row[0]
		from.y = maxf(from.y, Places.height_at(from.x, from.z) + 1.2)
		camera.global_position = p.zone.to_global(from)
		camera.look_at(p.zone.to_global(at + row[1]))
		camera.make_current()
		for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
			layer.offset.x = 9999.0
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(out.path_join(shot + ".jpg"), 0.9)
		print("WROTE ", shot)
		RenderingServer.render_loop_enabled = false
	Save.wipe()
	get_tree().quit()
