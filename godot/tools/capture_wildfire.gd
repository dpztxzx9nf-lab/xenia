extends Node
## A wildfire by day and by night, close by, from far off and after it has passed.
## xvfb-run godot --path godot --fixed-fps 60 --resolution 1280x720 res://tools/capture_wildfire.tscn -- --no-signin --out=<folder> [--only=ahead,near] [--hour=22]

const Places := preload("res://scripts/world_gen/live_places.gd")
## Metres ahead of the front with the wind, metres aside, and which way they look: 1 at the fire, -1 away from it.
const SHOTS := {"near": [22.0, 0.0, 1.0], "ahead": [95.0, 20.0, 1.0], "far": [650.0, 260.0, 1.0], "burnt": [-120.0, 0.0, 1.0], "side": [-60.0, 330.0, 1.0]}
const BURNED := 620.0

var p: Node3D
var _yaw := 0.0


func _ready() -> void:
	var out := "user://"
	var only := PackedStringArray()
	var hour := 14.0
	for arg in OS.get_cmdline_user_args():
		var part := arg.split("=")
		match part[0]:
			"--out": out = part[1]
			"--only": only = part[1].split(",")
			"--hour": hour = float(part[1])
	RenderingServer.render_loop_enabled = false  # This needs --fixed-fps 60, or physics falls behind.
	Career.use_qa_account("capture_wildfire")
	Climate.hold(1.4)
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	if is_instance_valid(p.first_steps):
		p.first_steps.queue_free()
	var at := Wildfire.site(Vector2i(4, 1), 1440.0, Vector4(0, 1, 0, 0))
	print("SITE ", at)
	for shot: String in SHOTS:
		if not only.is_empty() and shot not in only:
			continue
		Wildfire.hold(at, BURNED)
		var head := Wildfire.head(Wildfire.now())
		var row: Array = SHOTS[shot]
		var from: Vector2 = head + Wildfire.WAY * float(row[0]) + Wildfire.WAY.orthogonal() * float(row[1])
		var way: Vector2 = ((head if row[0] > 0.0 else head + Wildfire.WAY * 60.0) - from) * row[2]
		_yaw = atan2(-way.x, -way.y)
		p.player.global_position = p.zone.to_global(Vector3(from.x, Places.height_at(from.x, from.y) + 0.3, from.y))
		p.player.velocity = Vector3.ZERO
		p.zone.terrain.flush()
		p.zone.pois.flush()
		p.zone.atmosphere.paused = true
		p.zone.atmosphere.time_of_day = hour
		p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
		p.zone.atmosphere.snap()
		await _wait(240)
		var fire: Node3D = p.get_node("Wildfire")
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(out.path_join("%s-%d.jpg" % [shot, int(hour)]), 0.9)
		RenderingServer.render_loop_enabled = false
		print("WROTE ", shot, "  flames ", fire.flames.visible_instance_count, "  edge ", fire.edge.visible_instance_count, "  haze ", fire.haze, "  spots ", fire._spots.size(), "  waiting ", fire._wants.size())
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		p.player.health = 100.0
		p.player.look_yaw = _yaw
		p.player.camera_rig.yaw = _yaw
		p.player.camera_rig.pitch = -0.04
		await get_tree().physics_frame
