extends Node
## Stills of guns of every rarity on the ground, in the backpack and on the pickup card.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_loot_glow.tscn -- --no-signin --out=<folder> [--only=day,night,first,card,hands,bag]

const Places := preload("res://scripts/world_gen/live_places.gd")
const GUNS: Array[String] = ["glock", "mpx", "ak", "scar", "cal50", "deagle"]
const HOURS := {"day": 13.0, "first": 13.0, "bag": 13.0, "card": 13.0, "night": 23.5, "hands": 13.0}

var p: Node3D
var _tilt := -0.16


func _ready() -> void:
	var out := "user://"
	var only := PackedStringArray(["day", "night", "first", "card", "hands", "bag"])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	var spot: Vector3 = Places.stand([&"main_street", 0.0, 6.0])
	spot.y = p.zone.field.height_at(spot.x, spot.z) + 0.2
	p.player.global_position = p.zone.to_global(spot)
	p.player.velocity = Vector3.ZERO
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await _wait(60, 20)
	var here: Vector3 = p.loot.to_local(p.player.global_position)
	for i in GUNS.size():
		var at := here + Vector3((i - 2.5) * 1.35, 1.0, -3.6)
		var floor_at: Dictionary = p.loot._floor_under(at, 0.5, 5.0)
		p.loot.drop_weapon(p.loot.to_local(floor_at["position"]) if floor_at else at - Vector3.UP, GUNS[i], i)
	for shot in only:
		p.zone.atmosphere.set_time_of_day(HOURS[shot])
		p.zone.atmosphere.snap()
		p.player.camera_rig.set_first_person(shot in ["first", "card"])
		_tilt = -0.3 if shot == "card" else -0.16
		if shot == "card":
			p.player.global_position += Vector3(2.03, 0, -1.9)
		if shot == "hands":  # The corner of the screen, with a gun of each kind to it.
			p.player.take_weapon("m4", 3)
			p.player.take_weapon("deagle", 5)
			p.player.take_weapon("scar", 4)
		if shot == "bag":
			for i in 5:
				p.player.take_weapon(GUNS[i], i)
				p.player.set_loot_rarity(GUNS[i], i)
			for i in [5, 4, 3, 2, 1]:
				_hud().bag.put({"id": "weapon", "weapon": ["", "uzi", "m4", "rattler", "bolt", "revolver"][i], "rarity": i, "n": 1, "mag": 5, "reserve": 5})
			_hud()._open_pack()
		await _wait(60)
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(out.path_join(shot + ".jpg"), 0.92)
		RenderingServer.render_loop_enabled = false
		print("WROTE ", shot, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()


func _hud() -> Node:
	for node in p.find_children("*", "", true, false):
		if node.has_method("_open_pack"):
			return node
	return null


func _wait(frames: int, pause := 0) -> void:
	for i in frames:
		p.player.health = 100.0
		p.player.look_yaw = 0.0
		p.player.camera_rig.yaw = 0.0
		p.player.camera_rig.pitch = _tilt
		await get_tree().physics_frame
		if pause:
			OS.delay_msec(pause)
