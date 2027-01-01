extends "res://tools/qa_hunting.gd"
## Stills of a hunt: creeping up with the wind, the blood behind a wounded buck, and dressing it.
## godot --path godot --resolution 1920x1080 --fixed-fps 60 res://tools/capture_hunting.tscn -- --no-signin --out=<folder> [--year=3.4]

var out := "user://"
var camera := Camera3D.new()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Career.use_qa_account("qa_capture_hunting")
	Save.path = "user://qa_capture_hunting.json"
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.day_length_seconds = 1.0e9
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	p.zone.atmosphere.set_time_of_day(8.5)
	clear_all()
	w._loose = false
	for one in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if Places.field().slope_at(one["spot"].x, one["spot"].y) < 0.12:
			meadow = on_land(Vector3(one["spot"].x, 0, one["spot"].y))
			break
	camera.far = 20000.0
	camera.top_level = true
	camera.fov = 50.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	var upwind := Hunt.WIND.normalized()
	# Creeping up on a few deer.
	await begin()
	await stand_at(meadow, meadow - upwind * 22.0)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	for i in 4:
		awake(w.add_deer(on_land(meadow - upwind * (22.0 + i * 2.5) + upwind.cross(Vector3.UP) * (i * 4.0 - 6.0)), i == 1, i * 1.7))
	p.player.net_crouching = true
	w.hunt._wind_wait = 1e9
	w.hunt._mind_wind()
	await both(90)
	await take("wind", meadow + upwind * 2.2 + Vector3(0, 1.5, 0), meadow - upwind * 20.0 + Vector3(0, 0.6, 0))
	# The blood behind one.
	p.player.net_crouching = false
	await begin()
	await stand_at(meadow, meadow - upwind * 20.0)
	var buck: Node3D = w.add_deer(on_land(meadow - upwind * 6.0), true, 0.4)
	shoot(buck, on_body(buck, 0.7) + Vector3(40, 0, 0), on_body(buck, 0.7), 1.05)
	var start: Vector3 = buck.position
	live(3.2)
	await both(40)
	var way: Vector3 = (buck.position - start).normalized()
	await take("blood", start - way * 2.5 + Vector3(0, 1.7, 0), start + way * 5.0)
	# And down.
	buck.health = 0.01
	live(3.0)
	await stand_at(buck.position + Vector3(1.4, 0, 0.4), buck.position)
	await turn_to(buck.global_transform * buck.bulk().get_center())
	await both(20)
	Input.action_press("interact")
	await both(70)
	await take("dress", Vector3.INF, Vector3.ZERO)
	get_tree().quit()


func take(title: String, from: Vector3, at: Vector3) -> void:
	w.process_mode = Node.PROCESS_MODE_DISABLED
	if from.is_finite():
		from.y += Places.height_at(from.x, from.z) - meadow.y if absf(from.y - meadow.y) < 4.0 else 0.0
		camera.cull_mask = p.player.camera_rig.camera.cull_mask
		camera.global_position = p.zone.to_global(from)
		camera.look_at(p.zone.to_global(at))
		camera.make_current()
	else:
		w.process_mode = Node.PROCESS_MODE_INHERIT
		p.player.camera_rig.camera.make_current()
	RenderingServer.render_loop_enabled = true
	for i in 12:
		await get_tree().process_frame
		if from.is_finite():
			camera.make_current()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(title + ".png"))
	RenderingServer.render_loop_enabled = false
	w.process_mode = Node.PROCESS_MODE_INHERIT
	p.player.camera_rig.camera.make_current()  # What the crosshair is on goes by the camera in use.
	print("WROTE ", title)
