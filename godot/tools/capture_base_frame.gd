extends Node
## Stills of snap-grid rooms, with the player standing in them.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_base_frame.tscn -- --no-signin --out=<folder>

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D


func _ready() -> void:
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Save.path = "user://capture_base_frame.json"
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
	p.player.global_position = p._open_ground(spot + Vector3(1.6, 0.2, 4.2))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	for i in 20:
		await get_tree().physics_frame
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error)
	bases._yaw = 0.0
	if p.trading:
		p.trading.add_hardware(4000, "QA")
		p.trading.add_scrap(800, "QA")
	bases.rank = Tiers.COMPOUND
	bases.walls_tier = Tiers.walls_of(Tiers.COMPOUND)
	_hall(bases)
	bases.place_frame({"kind": "bed", "x": -1, "z": -1, "y": 0, "turn": 0, "mat": "wood"})
	bases.place_frame({"kind": "bench", "x": 0, "z": -1, "y": 0, "turn": 0, "mat": "wood"})
	bases.place_frame({"kind": "store", "x": 1, "z": -1, "y": 0, "turn": 0, "mat": "wood"})
	bases.place_frame({"kind": "lamp", "x": 0, "z": 0, "y": 0, "turn": 0, "mat": "wood"})
	bases._raise()
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.fov = 68.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	p.zone.atmosphere.set_time_of_day(13.0)
	p.zone.atmosphere.snap()
	var shots := {
		"rooms": [Vector3(9.5, 5.2, 11.5), Vector3(0.0, 1.8, 0.0)],
		"inside": [Vector3(0.2, 1.8, 5.6), Vector3(0.0, 1.3, -0.4)],
		"upper": [Vector3(7.2, 6.4, 8.4), Vector3(0.0, 3.2, -0.2)],
	}
	for name: String in shots:
		var stand: Vector3 = bases.core_at() + Vector3(1.4, 0.15, 2.2)
		stand.y = Places.height_at(stand.x, stand.z) + 0.15
		p.player.global_position = p._open_ground(stand)
		p.player.look_yaw = PI
		for i in 20:
			p.player.health = 100.0
			await get_tree().physics_frame
		var at: Vector3 = bases.core_at()
		var from: Vector3 = at + shots[name][0]
		from.y = maxf(from.y, Places.height_at(from.x, from.z) + 1.2)
		camera.global_position = p.zone.to_global(from)
		camera.look_at(p.zone.to_global(at + shots[name][1]))
		camera.make_current()
		for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
			layer.offset.x = 9999.0
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
		print("WROTE ", name)
		RenderingServer.render_loop_enabled = false
	get_tree().quit()


## A wood room on the ground, a sheet-metal wing, and a concrete story above.
func _hall(bases: Node3D) -> void:
	for x in range(-1, 2):
		for z in range(-1, 1):
			bases.place_frame({"kind": "floor", "x": x, "z": z, "y": 0, "turn": 0, "mat": "wood"})
	for x in range(-1, 2):
		bases.place_frame({"kind": "wall", "x": x, "z": -1, "y": 0, "turn": 2, "mat": "wood"})
		if x != 0:
			bases.place_frame({"kind": "wall", "x": x, "z": 0, "y": 0, "turn": 0, "mat": "wood"})
	bases.place_frame({"kind": "door", "x": 0, "z": 0, "y": 0, "turn": 0, "mat": "wood"})
	bases.place_frame({"kind": "window", "x": -1, "z": -1, "y": 0, "turn": 3, "mat": "wood"})
	bases.place_frame({"kind": "window", "x": 1, "z": -1, "y": 0, "turn": 1, "mat": "wood"})
	bases.place_frame({"kind": "wall", "x": -1, "z": 0, "y": 0, "turn": 3, "mat": "wood"})
	bases.place_frame({"kind": "port", "x": 1, "z": 0, "y": 0, "turn": 1, "mat": "wood"})
	bases.place_frame({"kind": "gate", "x": 2, "z": 0, "y": 0, "turn": 1, "mat": "sheet"})
	bases.place_frame({"kind": "floor", "x": 2, "z": 0, "y": 0, "turn": 0, "mat": "sheet"})
	bases.place_frame({"kind": "wall", "x": 2, "z": 0, "y": 0, "turn": 0, "mat": "sheet"})
	bases.place_frame({"kind": "wall", "x": 2, "z": 0, "y": 0, "turn": 2, "mat": "sheet"})
	bases.place_frame({"kind": "stair", "x": -1, "z": 0, "y": 0, "turn": 0, "mat": "wood"})
	for x in range(-1, 2):
		bases.place_frame({"kind": "floor", "x": x, "z": -1, "y": 1, "turn": 0, "mat": "concrete"})
		bases.place_frame({"kind": "wall", "x": x, "z": -1, "y": 1, "turn": 2, "mat": "concrete"})
		bases.place_frame({"kind": "roof", "x": x, "z": -1, "y": 1, "turn": 0, "mat": "concrete"})
	bases.place_frame({"kind": "window", "x": 1, "z": -1, "y": 1, "turn": 1, "mat": "concrete"})
	bases.place_frame({"kind": "wall", "x": -1, "z": -1, "y": 1, "turn": 3, "mat": "concrete"})
