extends "res://tools/qa_busy_spots.gd"
## What the weapons of the December 2026 batch cost per frame beside a rifle, in one place and one run, in turns.
## Eight infected stand in front all the while, so fire on them is the only thing that differs.
## Needs a real graphics card, like qa_busy_spots.gd:
##   godot --path godot --resolution 1920x1080 res://tools/frame_new_weapons.tscn -- --no-signin --play-host=127.0.0.1 --play-port=7799
## --rounds=8   how many turns everything gets.
const HELD := ["m4", "mp5", "aug", "m79", "mgl", "sledgehammer", "katana", "spear", "shovel", "riot_shield", "flamethrower", "m4 again"]
const CROWD := 8
var _crowd: Array[CharacterBody3D] = []
var _gaps := {}
var _gpu := {}
var _means := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var rounds := 8
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rounds="):
			rounds = int(arg.trim_prefix("--rounds="))
	Save.path = "user://frame_new_weapons.json"
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(90)
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	CalmSky.hold(get_tree())
	_hour(10.0)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	print("COST GPU %s  size %s  %s build" % [RenderingServer.get_video_adapter_name(), get_viewport().size, "debug" if OS.is_debug_build() else "release"])
	var spot: Array = Fps.SPOTS.filter(func(each: Array) -> bool: return each[0] == "cove street")[0]
	var at := Fps.Places.stand([spot[1], spot[2].x, spot[2].y])
	var to := Fps.Places.stand([spot[1], spot[3].x, spot[3].y])
	var ahead := Vector2(to.x - at.x, to.z - at.z).normalized()
	await _stand(p._open_ground(at), ahead)
	_gather(ahead)
	for i in rounds:
		for name: String in HELD:
			await _hold(name.trim_suffix(" again"))
			await _time(name)
		await _hold("flamethrower")
		Input.action_press("attack")
		await get_tree().create_timer(0.5).timeout
		await _time("jet and burning crowd")
		if i == 0:
			print("COST spraying %s, alight %d, ground cells %d" % [p.player.spraying(), _crowd.filter(BurningInfected.is_alight).size(), p.get_node("FireGrid").fires.active_cells().size()])
		Input.action_release("attack")
		await _hold("m4")
		for each in _crowd:
			BurningInfected.set_alight(each, 4.0)
		await get_tree().create_timer(0.5).timeout
		await _time("burning crowd")
		# Let everything burn out, or the next turn would pay for it.
		var until := Time.get_ticks_msec() + 40000
		while Time.get_ticks_msec() < until and (_crowd.any(BurningInfected.is_alight) or not p.get_node("FireGrid").fires.active_cells().is_empty()):
			await get_tree().process_frame
	for name: String in _gaps:
		var gaps: Array = _gaps[name]
		gaps.sort()
		var sum: float = gaps.reduce(func(a: float, b: float) -> float: return a + b)
		var apart := 0.0
		for i in _means[name].size():
			apart += _means[name][i] - (_means["m4"][i] + _means["m4 again"][i]) * 0.5
		print("COST %-22s fps %.0f  mean %.2f  p99 %.2f  worst %.1f  gpu %.2f  beside a rifle %+.2f ms" % [name, gaps.size() * 1000.0 / sum, sum / gaps.size(), gaps[int(gaps.size() * 0.99)], gaps[-1], _gpu[name] / gaps.size(), apart / _means[name].size()])
	print("DONE crowd left ", _crowd.filter(func(each: Variant) -> bool: return is_instance_valid(each) and not each.dead).size())
	Save.wipe()
	get_tree().quit()


func _gather(ahead: Vector2) -> void:
	p._packs[0].left = CROWD
	var side := Vector2(-ahead.y, ahead.x)
	for i in CROWD:
		var flat := ahead * (4.0 + 0.9 * (i / 4)) + side * (0.9 * (i % 4) - 1.35)
		var body: CharacterBody3D = p._make_zombie(900000 + i, p.player.global_position + Vector3(flat.x, 0.05, flat.y), false, 0, false, 0, 0, atan2(-ahead.x, -ahead.y))
		body.notice_range = 0.0
		_crowd.append(body)


## The crowd stays where it is and nothing kills it.
func _process(_delta: float) -> void:
	for body in _crowd:
		if is_instance_valid(body):
			body._stunned = 2.0
			body._hit_cd = 99.0
			body.health = 1e6


func _hold(name: String) -> void:
	p.player.equip_weapon(name)
	if name == "flamethrower":
		p.player._ensure_ammo(name)
		p.player._ammo[name]["mag"] = 100
	await get_tree().create_timer(0.9).timeout
	if p.player.weapon != name:
		print("COST not held: ", name, ", but ", p.player.weapon)


func _time(name: String) -> void:
	var row: Array = _gaps.get_or_add(name, [])
	var v := get_viewport().get_viewport_rid()
	var sum := 0.0
	var before := Time.get_ticks_usec()
	for f in 100:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		row.append((now - before) / 1000.0)
		sum += (now - before) / 1000.0
		before = now
		_gpu[name] = float(_gpu.get(name, 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(v)
	_means.get_or_add(name, []).append(sum / 100)
