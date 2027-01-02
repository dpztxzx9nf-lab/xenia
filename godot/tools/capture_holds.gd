extends Node
## Stills of each hold and of branched bays, with the live playable character in the yard.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_holds.tscn -- --no-signin --out=<folder>

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Hold := preload("res://scripts/player_bases/base_hold.gd")

const HOLDS := {
	"camp": 1, "outpost": 2, "compound": 3, "stronghold": 4, "fortress": 5,
}
const KIT := {
	1: {},
	2: {"0": ["generator", 1], "2": ["gunsmith", 1], "4": ["vault", 1]},
	3: {"0": ["generator", 2], "1": ["turret", 1], "2": ["gunsmith", 2], "4": ["vault", 2], "5": ["garage", 1], "8": ["home", 1]},
	4: {"0": ["generator", 3], "1": ["turret", 2], "2": ["gunsmith", 3], "3": ["armory", 2], "4": ["vault", 3], "5": ["garage", 2], "8": ["home", 2], "9": ["tower", 2], "12": ["greenhouse", 2], "13": ["water", 2]},
	5: {"0": ["generator", 4, "fuel"], "1": ["turret", 3], "2": ["gunsmith", 4, "ammo_press"], "3": ["armory", 3], "4": ["vault", 4, "vault"], "5": ["garage", 4, "vehicle_shop"], "6": ["turret", 3], "8": ["home", 3], "9": ["tower", 3], "10": ["tower", 2], "12": ["greenhouse", 3], "13": ["water", 3], "14": ["garden", 2]},
}
const BRANCHES := {
	"press": ["gunsmith", "ammo_press"], "lab": ["gunsmith", "attachment_lab"],
	"shop": ["garage", "vehicle_shop"], "depot": ["garage", "fuel_depot"],
	"solar": ["generator", "solar"], "fuel": ["generator", "fuel"],
	"safe": ["vault", "vault"], "trade": ["vault", "trade_post"],
}

var p: Node3D


func _ready() -> void:
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Save.path = "user://capture_holds.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = false
	Boot.camera_first_person = false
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
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error)
	bases._yaw = 0.0
	bases.sign_words = "HOLD"
	bases.furniture = ["bench", "table"]
	bases.trophies = [["infected", "Named one"], ["pelt", "Bear pelt"], ["find", "Rare find"]]
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.fov = 62.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	add_child(camera)
	p.zone.atmosphere.set_time_of_day(13.0)
	p.zone.atmosphere.snap()
	for name: String in HOLDS:
		_dress(bases, int(HOLDS[name]))
		await _shot(camera, bases, out, name, Vector3(16.0, 13.5, 22.0), Vector3(0, 1.0, 0), Vector3(1.8, 0.2, 4.6))
	bases.qa_hold(5)
	bases.walls_tier = 0
	for name: String in BRANCHES:
		var kind: String = BRANCHES[name][0]
		var spec: String = BRANCHES[name][1]
		var bay := 2 if kind == "gunsmith" else 5 if kind == "garage" else 0 if kind == "generator" else 4
		bases._bays = {}
		bases._bays[str(bay)] = {"kind": kind, "tier": 4, "branch": spec}
		if kind != "generator":
			bases._bays["0"] = {"kind": "generator", "tier": 3}
		bases._stood_at = Vector3.INF
		bases._raise()
		var look: Vector3 = Catalog.bay_offset(bay)
		var inward := -look.normalized() if look.length() > 0.1 else Vector3.BACK
		await _shot(camera, bases, out, "branch_" + name, look + inward * 6.2 + Vector3(0, 2.8, 0), look + Vector3(0, 1.2, 0), look + inward * 3.2 + Vector3(1.4, 0.2, 0))
	Save.wipe()
	get_tree().quit()


func _dress(bases: Node3D, hold: int) -> void:
	bases.qa_hold(hold)
	bases.walls_tier = Hold.wall_cap(hold)
	bases._bays = {}
	for key: String in KIT[hold]:
		var row: Array = KIT[hold][key]
		var bay := {"kind": row[0], "tier": row[1]}
		if row.size() > 2:
			bay["branch"] = row[2]
		bases._bays[key] = bay
	bases.fuel = 70.0
	bases.traps = {"w1": "spikes", "w3": "wire"} if hold >= 3 else {}
	bases.lamps = {"w2": "lamp", "w5": "flood"} if hold >= 3 else {}
	bases.wall_shape = "straight"
	bases._stood_at = Vector3.INF
	bases._raise()


func _shot(camera: Camera3D, bases: Node3D, out: String, name: String, from: Vector3, look: Vector3, stand: Vector3) -> void:
	var at: Vector3 = bases.core_at()
	p.player.global_position = p._open_ground(at + stand)
	p.player.look_yaw = PI
	p.player.health = 100.0
	for i in 24:
		await get_tree().physics_frame
	var eye: Vector3 = at + from
	eye.y = maxf(eye.y, Places.height_at(eye.x, eye.z) + 1.4)
	camera.global_position = p.zone.to_global(eye)
	camera.look_at(p.zone.to_global(at + look))
	camera.make_current()
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		layer.offset.x = 9999.0
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
	print("WROTE ", name)
	RenderingServer.render_loop_enabled = false
