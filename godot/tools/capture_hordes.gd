extends Node
## Stills of a horde on its road: far off, half of it real, and close by.
## godot --path godot --resolution 1920x1080 --fixed-fps 60 res://tools/capture_hordes.tscn -- --no-signin --out=<folder>
## With --crowd it stands there as a crowd of 32.

const SHOTS := {"01_far": [260.0, 14.0], "02_coming": [135.0, 24.0], "03_near": [24.0, 60.0]}

var p: Node3D
var out := "user://"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		if not p._packs[i].get("horde", false):
			p._packs[i]["rest"] = 1e9
	for slot: int in p.hordes.bands.keys():
		p.hordes.end(slot)
	var roads: WorldRoadSplines = preload("res://scripts/world_gen/live_places.gd").field().roads
	var road := roads.line(&"bay_highway")
	var slot: int = p.hordes.start(roads.point(road["first"] + 214), 22, {"road": roads.lines.find(road), "i": road["first"] + 214, "dir": -1})
	if "--crowd" in OS.get_cmdline_user_args():
		p.hordes._stand(slot)
		p.hordes.row(slot)["count"] = 32
	p.player.set_meta(&"exposure", 0.0)
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	for shot: String in SHOTS:
		var at: Vector3 = p.hordes.row(slot)["at"]
		var away: float = SHOTS[shot][0]
		var spot := Vector3(at.x + away * 0.5, 0, at.z - away * 0.86)
		p.player.global_position = p._open_ground(spot)
		p.player.velocity = Vector3.ZERO
		p.zone.terrain.flush()
		p.zone.pois.flush()
		# Needs --fixed-fps 60: nothing is drawn while the horde walks.
		RenderingServer.render_loop_enabled = false
		for i in 190:
			if i == 184:
				RenderingServer.render_loop_enabled = true
			p.player.health = 100.0
			p.player.set_meta(&"exposure", 0.0)
			await get_tree().physics_frame
		at = p.hordes.row(slot)["at"]
		camera.global_position = p.player.global_position + Vector3(0, 3.0, 0)
		camera.fov = SHOTS[shot][1]
		camera.look_at(p.zone.to_global(at) + Vector3.UP)
		camera.make_current()
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join(shot + ".png"))
		print("WROTE ", shot, " up ", p.hordes.row(slot)["left"], " gap ", p.player.global_position.distance_to(p.zone.to_global(at)))
	get_tree().quit()
