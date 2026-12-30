extends Node
## Frame rate of the places PoiLife dresses and of furnished rooms, uncapped. Offline. Needs a real graphics card and a scratch copy:
##   godot --path godot --resolution 1920x1080 res://tools/qa_props_fps.tscn -- --no-signin --play-host=127.0.0.1 --play-port=7799 --shots=<dir>
## Add --only=diner,store to measure just those, and --quick for a trial run on a slow machine.
const CalmSky := preload("res://tools/calm_sky.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Hub := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const DRAINS: Dictionary[StringName, StringName] = {&"drain": &"kc_mid", &"mine": &"cr_stope"}
## Name, player, looks at. Relative to the middle of the plaza.
const SPOTS := [["plaza", &"main_street", Vector2(-9, 10), Vector2(-34, -4)], ["shop row", &"main_street", Vector2(6, -30), Vector2(-19, -45)],
	["homes", &"main_street", Vector2(83.5, -20.5), Vector2(77, -28)], ["whole town", &"main_street", Vector2(60, 30), Vector2(-20, -20)],
	["harbor", &"kelp_bay_port", Vector2(0, 40), Vector2(30, 70)], ["motel", &"desert_rose_motel", Vector2(0, 30), Vector2(0, 0)],
	["camp", &"camp", Vector2(0, 22), Vector2(0, 0)], ["lodge", &"timber_lodge", Vector2(5, -32), Vector2(0, 0)]]
## Inside furnished rooms: name, place, the building's middle, its turn in degrees, then where to stand and look in it.
const ROOMS := [["clinic", &"main_street", Vector2(-128, 36), 90.0, Vector3(4.2, 0.3, 0.9), Vector3(-3.5, 0.3, 3.4)],
	["station", &"main_street", Vector2(46, -118), 180.0, Vector3(4.2, 0.3, 0.9), Vector3(-3.5, 0.3, 3.4)],
	["lodging", &"timber_lodge", Vector2(56, 44), -90.0, Vector3(-4.2, 0.3, 0.9), Vector3(3.5, 0.3, 3.2)],
	["diner", &"main_street", Vector2(30, 28), -90.0, Vector3(6.6, 0.3, 0.7), Vector3(-6, 0.3, -1.4)],
	["food mart", &"main_street", Vector2(-20, 43), 90.0, Vector3(-0.4, 0.3, -7.6), Vector3(5, 0.3, -11.5)],
	["warehouse", &"kelp_bay_port", Vector2(-38, 52), 0.0, Vector3(-12, 1.4, 6.5), Vector3(6, 1.4, -4)],
	["store", &"main_street", Vector2(-24.5, -31), 90.0, Vector3(-5.2, 0.3, 4.6), Vector3(3.4, 0.3, -2)],
	["hotel", &"main_street", Vector2(-24.5, -56.2), 90.0, Vector3(-5.2, 0.3, 4.6), Vector3(4, 0.3, -3)],
	["town hall", &"main_street", Vector2(-37, -2), 90.0, Vector3(-7, 0.3, 5), Vector3(4, 0.3, -4)],
	["lodge hall", &"timber_lodge", Vector2(-36, -6), 90.0, Vector3(3.2, 0.3, -7.6), Vector3(-2, 0.8, 7)],
	["cabin", &"timber_lodge", Vector2(-8, -54), 20.0, Vector3(1.4, 0.3, 3.2), Vector3(-1.4, 0, -3)],
	["home", &"main_street", Vector2(76, -28), 0.0, Vector3(4.4, 0.3, 3.0), Vector3(-3, 0.3, -2)],
	["camp store", &"camp", Vector2(24, -12), -90.0, Vector3(4.5, 0.3, 3.4), Vector3(-3, 0.3, -3)],
	["hangar", &"airfield", Vector2(-68, -58), 0.0, Vector3(-4, 0.3, 14), Vector3(-6, 0.3, -4)],
	["motel front", &"desert_rose_motel", Vector2(-26, -42), 0.0, Vector3(9, 0.3, 11), Vector3(-6, 0.3, 3)],
	["motel room", &"desert_rose_motel", Vector2(-26, -42), 0.0, Vector3(-9.9, 0.3, 2.6), Vector3(-7.6, 0, -1.2)],
	["stall", &"desert_rose_motel", Vector2(22, 18), 180.0, Vector3(1.2, 0.3, 3.6), Vector3(0, 0, 0)],
	["hub", &"hub", Vector2(0, 0), 0.0, Vector3(0.6, 0.3, 9), Vector3(-0.4, 0.3, -30)],
	["cars", &"millbrook", Vector2(-90, -40), 0.0, Vector3(7, 0.3, -48), Vector3(0, 0.3, 10)],
	["caboose", &"millbrook", Vector2(-90, -79), 0.0, Vector3(6, 0.3, 7), Vector3(0, 0.3, 0)],
	["culvert", &"main_street", Vector2(-46, 122), 180.0, Vector3(2.4, 0.3, 7.5), Vector3(0, 0.3, 0)],
	["poles", &"main_street", Vector2(-46, 122), 180.0, Vector3(-20, 0.3, 14), Vector3(-60, 0.3, 60)],
	["drain", &"drain", Vector2(0, 0), 0.0, Vector3(3.6, 0.1, 5.4), Vector3(0, 0.1, -40)],
	["mine", &"mine", Vector2(0, 0), 0.0, Vector3(3.6, 0.1, 3.4), Vector3(0, 0.1, 40)],
	["hub south", &"hub", Vector2(0, 0), 0.0, Vector3(0.3, 0.3, 14), Vector3(0, 0.3, 30)],
	["road front", &"mesa_motel", Vector2(0, 0), 0.0, Vector3(6, 0.3, 11), Vector3(0, 0.3, 0)],
	["road room", &"mesa_motel", Vector2(0, 0), 0.0, Vector3(-1.1, 0.3, -1.2), Vector3(0.7, 0.3, -5)]]


func _ready() -> void:
	var quick := "--quick" in OS.get_cmdline_user_args()
	var shots := ""
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots = arg.trim_prefix("--shots=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var p: Node = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(3 if quick else 120)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	CalmSky.hold(get_tree())
	for n in get_tree().root.find_children("*", "", true, false):
		if n is WorldAtmosphere:
			n.paused = true
			n.set_time_of_day(10.0)
			n.climate.force_state(WorldWeather.State.CLEAR, 0.0)
			n.snap()
	var v := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(v, true)
	print("COST GPU %s  size %s  msaa %d  scale %.2f" % [RenderingServer.get_video_adapter_name(), get_viewport().size, get_viewport().msaa_3d, get_viewport().scaling_3d_scale])
	for spot: Array in ROOMS + SPOTS:
		if not only.is_empty() and spot[0] not in only:
			continue
		p.player.max_health = 1e9
		p.player.health = 1e9
		var inside := spot.size() > 4
		var beside: Array = p.get_node("WorldDensity").stops.stops.filter(func(stop: Dictionary) -> bool: return stop["id"] == spot[1])
		var at: Vector3 = beside[0]["at"] if beside else Hub.HUB if spot[1] == &"hub" else Drains.stand_in(DRAINS[spot[1]]) if DRAINS.has(spot[1]) else Places.stand([spot[1], spot[2].x, spot[2].y])
		var to: Vector3
		if inside:
			var house := Transform3D(Basis(Vector3.UP, deg_to_rad(spot[3])), at)
			if beside:
				house.basis = (beside[0]["frame"] as Transform3D).basis
			at = p.zone.to_global(house * spot[4])
			to = p.zone.to_global(house * spot[5])
		else:
			to = Places.stand([spot[1], spot[3].x, spot[3].y])
		p.player.global_position = at if inside else p._open_ground(at)
		p.player.velocity = Vector3.ZERO
		if not inside:
			p._snap_footing()
		await _wait(3 if quick else 30)
		p.player.camera_rig.yaw = atan2(at.x - to.x, at.z - to.z)
		p.player.camera_rig.pitch = 0.0
		p.player.look_yaw = p.player.camera_rig.yaw
		# Let the ground, plants and shadows around this place finish loading.
		var since := Time.get_ticks_msec()
		while Time.get_ticks_msec() - since < (9000 if quick else 12000):
			await get_tree().process_frame
		var gpu: Array[float] = []
		var cpu: Array[float] = []
		var gap: Array[float] = []
		var before := Time.get_ticks_usec()
		for i in (4 if quick else 1200):
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			gap.append((now - before) / 1000.0)
			before = now
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(v))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(v))
		var row := "%-10s draws %d triangles %d  fps %.0f" % [spot[0], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), gap.size() * 1000.0 / gap.reduce(func(a: float, b: float) -> float: return a + b)]
		for pair: Array in [["gpu", gpu], ["cpu", cpu], ["frame", gap]]:
			pair[1].sort()
			row += "  %s mid %.2f p99 %.2f" % [pair[0], pair[1][pair[1].size() / 2], pair[1][int(pair[1].size() * 0.99)]]
		print("COST ", row)
		if shots != "":
			get_viewport().get_texture().get_image().save_jpg(shots.path_join(String(spot[0]).replace(" ", "_") + ".jpg"))
	get_tree().quit()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
