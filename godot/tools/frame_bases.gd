extends Node
## Frame rate in and around a fully built base, uncapped and offline, against the bare ground.
## For a real graphics card, in a scratch copy of the game:
##   godot --path godot --resolution 1920x1080 res://tools/frame_bases.tscn -- --no-signin
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const LAYOUT := ["turret", "armory", "gunsmith", "turret", "garage", "vault", "generator", "turret", "home", "tower", "tower", "tower", "garden", "greenhouse", "garden", "water"]
## Name, where the player stands and looks, from the core, and the hour.
const VIEWS := [["yard day", Vector2(0.5, 12), Vector2(0, -8), 11.0], ["home day", Vector2(-4, -3), Vector2(-10, -10), 11.0], ["outside day", Vector2(16, 26), Vector2(0, 0), 11.0],
	["yard night", Vector2(0.5, 12), Vector2(0, -8), 23.5], ["outside night", Vector2(16, 26), Vector2(0, 0), 23.5]]
var p: Node
var _sums := {}  # View -> all milliseconds and frames


func _ready() -> void:
	Save.path = "user://frame_bases.json"
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(90)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.values["dev_weather"] = "Clear"
	_send_away()
	p.player.max_health = 1e9
	p.player.health = 1e9
	var bases: Node3D = p.player_bases
	var spot := Vector3.INF
	for guess: Vector3 in [Places.stand([&"main_street", 70.0, 55.0]), Places.stand([&"camp", 48.0, 36.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	print("COST GPU %s size %s at %s" % [RenderingServer.get_video_adapter_name(), get_viewport().size, spot])
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	await _wait(30)
	if not bases.plant_core(spot):
		print("COST no base: ", bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	bases._yaw = 0.0
	# In turns, because a laptop slows down as it gets warm.
	for turn in 3:
		for tier in [0, 1, 3]:
			bases._planted = tier > 0
			bases.walls_tier = tier
			bases._bays = {}
			for i in Catalog.BAYS if tier > 0 else 0:
				bases._bays[str(i)] = {"kind": LAYOUT[i], "tier": tier}
			bases._raise()
			await _views("bare" if tier == 0 else "tier %d" % tier, spot)
	for what: String in _sums:
		var row: Array = _sums[what]
		print("COST MEAN %-24s %.2f ms  fps %.0f" % [what, row[0] / row[1], 1000.0 * row[1] / row[0]])
	Save.wipe()
	get_tree().quit()


func _views(what: String, spot: Vector3) -> void:
	var port := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(port, true)
	for view: Array in VIEWS:
		_send_away()
		for n in get_tree().root.find_children("*", "", true, false):
			if n is WorldAtmosphere:
				n.paused = true
				n.set_time_of_day(view[3])
				n.snap()
		var at := spot + Vector3(view[1].x, 0, view[1].y)
		at.y = Places.height_at(at.x, at.z) + 0.3
		var to := Vector2(view[2].x - view[1].x, view[2].y - view[1].y)
		p.player.global_position = p.zone.to_global(at)
		p.player.velocity = Vector3.ZERO
		p._snap_footing()
		await _wait(20)
		p.player.camera_rig.yaw = atan2(-to.x, -to.y)
		p.player.camera_rig.pitch = 0.0
		p.player.look_yaw = p.player.camera_rig.yaw
		var since := Time.get_ticks_msec()
		while Time.get_ticks_msec() - since < 2500:
			await get_tree().process_frame
		var gap: Array[float] = []
		var spent := [0.0, 0.0, 0.0, 0.0]
		var before := Time.get_ticks_usec()
		for i in _frames():
			await get_tree().process_frame
			spent[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			spent[1] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
			spent[2] += RenderingServer.viewport_get_measured_render_time_cpu(port)
			spent[3] += RenderingServer.viewport_get_measured_render_time_gpu(port)
			gap.append((Time.get_ticks_usec() - before) / 1000.0)
			before = Time.get_ticks_usec()
		var sum: float = gap.reduce(func(a: float, b: float) -> float: return a + b)
		var key := "%s, %s" % [what, view[0]]
		var row: Array = _sums.get_or_add(key, [0.0, 0])
		row[0] += sum
		row[1] += gap.size()
		gap.sort()
		print("COST %-8s %-14s fps %.0f  p99 %.2f ms  draws %d  triangles %d" % [what, view[0], gap.size() * 1000.0 / sum, gap[int(gap.size() * 0.99)],
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]
			+ "  process %.2f  physics %.2f  draw %.2f  card %.2f ms" % spent.map(func(ms: float) -> float: return ms / gap.size())
			+ "  zombies %d" % p._zombies.size())


## Nobody in reach, and no pack for a base to draw them from.
func _send_away() -> void:
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
		p._packs[i]["count"] = 0


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


## Fewer with `--short`, where only the shares matter.
func _frames() -> int:
	return 40 if "--short" in OS.get_cmdline_user_args() else 600
