extends Node
## What a frame costs at the busiest places, and what each part of it costs. Offline, uncapped, clear morning.
## Needs a real graphics card, a window in front and a scratch copy of the game with its own saves:
##   godot --path godot --resolution 1920x1080 res://tools/qa_busy_spots.tscn -- --no-signin --play-host=127.0.0.1 --play-port=7799
## --only=cove street,city avenue   just those spots ("base night" is a fully built base after dark).
## --levers                         also switch one part off at a time, over and over in turns, so a graphics clock that
##                                  moves during the run counts for all of them alike.
## --profile                        list the costliest script functions instead, see profile_host.gd.
const Fps := preload("res://tools/qa_places_fps.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const LAYOUT := ["turret", "armory", "gunsmith", "turret", "garage", "vault", "generator", "turret", "home", "tower", "tower", "tower", "garden", "greenhouse", "garden", "water"]
## "still" stops every script and all physics, so what is left is drawing.
const LEVERS := ["none", "no hud", "no infected", "no player", "no sun shadow", "no lamps", "no glow", "no msaa", "half size", "no 3d", "still", "still no infected", "still no sun shadow", "still no hud", "still no 3d"]
const ROUNDS := 5
const BLOCK := 50
const SETTLE := 5
var p: Node
var _undo: Array[Callable] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var only := PackedStringArray()
	var levers := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		levers = levers or arg == "--levers"
	Save.path = "user://qa_busy_spots.json"
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(p)
	await _wait(90)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.values["dev_weather"] = "Clear"
	_hour(10.0)
	var v := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(v, true)
	print("COST GPU %s  size %s  %s build" % [RenderingServer.get_video_adapter_name(), get_viewport().size, "debug" if OS.is_debug_build() else "release"])
	for spot: Array in Fps.SPOTS:
		if only.is_empty() or spot[0] in only:
			var at := Fps.Places.stand([spot[1], spot[2].x, spot[2].y])
			var to := Fps.Places.stand([spot[1], spot[3].x, spot[3].y])
			await _stand(p._open_ground(at), Vector2(to.x - at.x, to.z - at.z))
			await _measure(spot[0], levers)
	if only.is_empty() or "base night" in only:
		await _base(levers)
	Save.wipe()
	get_tree().quit()


func _hour(hour: float) -> void:
	p.zone.atmosphere.paused = true
	p.zone.atmosphere.set_time_of_day(hour)
	p.zone.atmosphere.snap()


func _stand(at: Vector3, ahead: Vector2) -> void:
	p.player.max_health = 1e9
	p.player.health = 1e9
	p.player.global_position = at
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	await _wait(30)
	p.player.camera_rig.yaw = atan2(-ahead.x, -ahead.y)
	p.player.camera_rig.pitch = 0.0
	p.player.look_yaw = p.player.camera_rig.yaw
	await get_tree().create_timer(9.0).timeout


func _base(levers: bool) -> void:
	var spot := Vector3.INF
	for guess: Vector3 in [Fps.Places.stand([&"main_street", 70.0, 55.0]), Fps.Places.stand([&"camp", 48.0, 36.0]), Vector3(90, 0, 70)]:
		if p.player_bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	await _stand(p._open_ground(spot + Vector3(0, 0.2, 3.4)), Vector2(0, -1))
	if not p.player_bases.plant_core(spot):
		print("COST no base: ", p.player_bases.last_error)
		return
	p.player_bases._yaw = 0.0
	p.player_bases.walls_tier = 3
	for i in Catalog.BAYS:
		p.player_bases._bays[str(i)] = {"kind": LAYOUT[i], "tier": 3}
	p.player_bases._raise()
	_hour(23.5)
	var at := spot + Vector3(0.5, 0, 12)
	at.y = Fps.Places.height_at(at.x, at.z) + 0.3
	await _stand(p.zone.to_global(at), Vector2(-0.5, -20))
	await _measure("base night", levers)


func _measure(spot: String, levers: bool) -> void:
	if "--profile" in OS.get_cmdline_user_args():
		print("PROF-ON ", spot)
		await get_tree().create_timer(6.0).timeout
		print("PROF-OFF")
		await get_tree().create_timer(0.5).timeout
		return
	var names := LEVERS if levers else ["none"]
	var sums := {}
	for i in ROUNDS if levers else 12:
		for lever: String in names:
			_pull(lever)
			await _wait(SETTLE)
			var row: Array = sums.get_or_add(lever, [[], 0.0, 0.0, 0.0, 0.0])
			var before := Time.get_ticks_usec()
			for f in BLOCK:
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				row[0].append((now - before) / 1000.0)
				before = now
				row[1] += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
				row[2] += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid())
			row[3] = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			row[4] = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			while not _undo.is_empty():
				_undo.pop_back().call()
	for lever: String in names:
		var row: Array = sums[lever]
		var gaps: Array = row[0]
		var sum: float = gaps.reduce(func(a: float, b: float) -> float: return a + b)
		gaps.sort()
		print("COST %-20s %-20s fps %.0f  mean %.2f  middle %.2f  p99 %.2f  gpu %.2f  cpu %.2f  draws %d  triangles %d  infected %d" % [spot, lever, gaps.size() * 1000.0 / sum, sum / gaps.size(),
			gaps[gaps.size() / 2], gaps[int(gaps.size() * 0.99)], row[1] / gaps.size(), row[2] / gaps.size(), row[3], row[4], get_tree().get_nodes_in_group(&"zombies").size()])


func _pull(lever: String) -> void:
	if lever.begins_with("still"):
		get_tree().paused = true
		_undo.append(func() -> void: get_tree().paused = false)
	var root := get_tree().root
	match lever.trim_prefix("still "):
		"no hud":
			for layer in root.find_children("*", "CanvasLayer", true, false):
				if layer.visible:
					_flip(layer, &"visible", false)
		"no infected":
			for body in get_tree().get_nodes_in_group(&"zombies"):
				_flip(body, &"visible", false)
		"no player":
			_flip(p.player, &"visible", false)
		"no sun shadow":
			_flip(p.zone.atmosphere.key_light, &"shadow_enabled", false)
		"no lamps":
			var lamps := root.find_children("*", "Light3D", true, false).filter(func(lamp: Node) -> bool: return not lamp is DirectionalLight3D)
			for lamp in lamps:
				if lamp.visible:
					_flip(lamp, &"visible", false)
			# The game lights them again as it goes, so they are put out once more before each frame is drawn.
			var put_out := func() -> void:
				for lamp: Variant in lamps:
					if is_instance_valid(lamp) and lamp.visible:
						lamp.visible = false
			RenderingServer.frame_pre_draw.connect(put_out)
			_undo.append(func() -> void: RenderingServer.frame_pre_draw.disconnect(put_out))
		"no glow":
			for env in root.find_children("*", "WorldEnvironment", true, false):
				if env.environment:
					_flip(env.environment, &"glow_enabled", false)
		"no msaa":
			_flip(root, &"msaa_3d", Viewport.MSAA_DISABLED)
		"half size":
			_flip(root, &"scaling_3d_scale", 0.5)
		"no 3d":
			_flip(root, &"disable_3d", true)


func _flip(what: Object, key: StringName, to: Variant) -> void:
	var was: Variant = what.get(key)
	what.set(key, to)
	_undo.append(func() -> void:
		if is_instance_valid(what):
			what.set(key, was))


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
