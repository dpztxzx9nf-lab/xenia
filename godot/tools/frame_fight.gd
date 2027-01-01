extends Node
## Where the time of a frame goes in a close fight with 30 infected, for a real graphics card.
##   godot --path godot --resolution 1920x1080 res://tools/frame_fight.tscn -- --no-signin [--turns=3]
## Start it with a user folder of its own (APPDATA on Windows, HOME on Linux), as every measurement.
## Each part adds one thing to the one before. Of every frame: the ticks (physics), the scripts of the frame, handing
## it to the driver (draw), the rest (waiting for the card), and what the card itself says it took.
const Places := preload("res://scripts/world_gen/live_places.gd")
const Fps := preload("res://tools/qa_places_fps.gd")
const CalmSky := preload("res://tools/calm_sky.gd")
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Zombie := preload("res://scripts/zombie.gd")
const CROWD := 30
const LASTS := 5.0

var p: Node3D
var _next := 700000
var _sums := {}
var _ticks_from := 0
var _frame_from := 0
var _draw_from := 0
var _row: Array[float] = [0.0, 0.0, 0.0]


func _ready() -> void:
	var turns := 3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--turns="):
			turns = int(arg.trim_prefix("--turns="))
	Career.use_qa_account("frame_fight")  # What is killed in here teaches nobody anything.
	Save.path = "user://frame_fight.json"
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	p.skill_trees.use_qa_account("frame_fight")
	process_priority = -2000000
	get_tree().physics_frame.connect(func() -> void:
		if _ticks_from == 0:
			_ticks_from = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func() -> void:
		_draw_from = Time.get_ticks_usec()
		_row[1] += (_draw_from - _frame_from) / 1000.0)
	RenderingServer.frame_post_draw.connect(func() -> void: _row[2] += (Time.get_ticks_usec() - _draw_from) / 1000.0)
	await _wait(1.5)
	Engine.max_fps = 0
	OS.low_processor_usage_mode_sleep_usec = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	CalmSky.hold(get_tree())
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	for each: Node in get_tree().get_nodes_in_group("raider_manager"):
		each._clear()
		each.set_physics_process(false)
	print("COST GPU %s  size %s  %s build" % [RenderingServer.get_video_adapter_name(), get_viewport().size, "debug" if OS.is_debug_build() else "release"])
	var spot: Array = Fps.SPOTS.filter(func(each: Array) -> bool: return each[0] == "cove street")[0]
	var at := Places.stand([spot[1], spot[2].x, spot[2].y])
	var to := Places.stand([spot[1], spot[3].x, spot[3].y])
	p.player.global_position = p._open_ground(at)
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	p.player.camera_rig.yaw = atan2(at.x - to.x, at.z - to.z)
	p.player.look_yaw = p.player.camera_rig.yaw
	p.zone.terrain.flush()
	p.zone.pois.flush()
	p._packs[0]["at"] = p.zone.to_local(p.player.global_position)
	p._packs[0]["spread"] = 12.0
	p.player.equip_weapon("spas12")
	await _wait(4.0)
	for turn in turns:
		await _time("alone")
		_gather()
		await _wait(0.5)
		_hold(true)
		await _time("30 held still")
		_hide(true)
		await _time("30 held still, not drawn")
		_hide(false)
		_hold(false)
		await _wait(2.0)
		await _time("30 attacking")
		_hide(true)
		await _time("30 attacking, not drawn")
		_hide(false)
		await _time("30 under fire", true)
		for id: int in p._zombies.keys():
			p._on_player_hit(p._zombies[id], 9.0, Zombie.Zone.HEAD)
		await _wait(4.0)
		for id: int in p._zombies.keys():
			p._retire(p._zombies[id])
			p._zombies.erase(id)
		await _time("only the dead")
		await _time("firing at the dead", true)
		for each: Node in p.get_children():
			if each is Zombie:
				each.queue_free()
		await _wait(1.0)
	for what: String in _sums:
		print("COST MEAN %s" % _told(what, _sums[what]))
	print("DONE")
	Save.wipe()
	get_tree().quit()


func _process(_delta: float) -> void:
	_frame_from = Time.get_ticks_usec()
	if _ticks_from > 0:
		_row[0] += (_frame_from - _ticks_from) / 1000.0
	_ticks_from = 0
	if p and p.player:
		p.player.health = p.player.max_health


func _gather() -> void:
	p._packs[0]["awake"] = true
	p._packs[0]["rest"] = 0.0
	for i in CROWD - p._zombies.size():
		_next += 1
		p._packs[0]["left"] += 1
		var way: float = p.player.camera_rig.yaw + PI + randf_range(-0.9, 0.9)
		var spot: Vector3 = p.player.global_position + Vector3(sin(way), 0.0, cos(way)) * randf_range(2.5, 7.0) + Vector3.UP * 0.05
		p._make_zombie(_next, spot, false, 0, false, 0, 0, way + PI)


func _hold(on: bool) -> void:
	for each: Node in p._zombies.values():
		each.set_physics_process(not on)


func _hide(on: bool) -> void:
	for each: Node in p._zombies.values():
		for mesh: Node in each.find_children("*", "VisualInstance3D", true, false):
			mesh.layers = 1 << 19 if on else 1


func _nearest() -> Node3D:
	var best: Node3D = null
	for each: Node3D in p._zombies.values():
		if not each.dead and (best == null or each.global_position.distance_to(p.player.global_position) < best.global_position.distance_to(p.player.global_position)):
			best = each
	return best


func _time(what: String, fire := false) -> void:
	_row = [0.0, 0.0, 0.0]
	var gaps: Array[float] = []
	var card := 0.0
	var cpu := 0.0
	var close := 0
	var steps := Engine.get_physics_frames()
	var before := Time.get_ticks_usec()
	var end := before + int(LASTS * 1e6)
	var port := get_viewport().get_viewport_rid()
	while before < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		gaps.append((now - before) / 1000.0)
		before = now
		card += RenderingServer.viewport_get_measured_render_time_gpu(port)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(port)
		if fire:
			if p._zombies.size() > 0:
				_gather()
				var at := _nearest()
				if at:
					var to: Vector3 = at.global_position - p.player.global_position
					p.player.camera_rig.yaw = atan2(-to.x, -to.z)
			p.player._ensure_ammo("spas12")
			p.player._ammo["spas12"]["mag"] = 8
			if gaps.size() % 2:
				Input.action_press("attack")
			else:
				Input.action_release("attack")
		close += p._zombies.values().filter(func(each: Node3D) -> bool: return each.global_position.distance_to(p.player.global_position) < 3.0).size()
	Input.action_release("attack")
	var n := gaps.size()
	var sum: float = gaps.reduce(func(a: float, b: float) -> float: return a + b)
	gaps.sort()
	var row: Array = [1, sum / n, gaps[int(n * 0.99)], gaps[-1], _row[0] / n, _row[1] / n, _row[2] / n, cpu / n, card / n, float(Engine.get_physics_frames() - steps) / n, float(close) / n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]
	print("COST %s" % _told(what, row))
	var all: Array = _sums.get_or_add(what, range(row.size()).map(func(_i: int) -> float: return 0.0))
	for i in row.size():
		all[i] += row[i]


func _told(what: String, row: Array) -> String:
	var by := float(row[0])
	return "%-26s fps %3.0f  mean %.2f  p99 %.1f  worst %.1f  |  ticks %.2f  scripts %.2f  draw %.2f (views %.2f)  card %.2f ms  |  ticks a frame %.2f  within 3 m %.0f  draws %.0f" % ([what, 1000.0 * by / row[1]] + row.slice(1).map(func(each: float) -> float: return each / by))


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
