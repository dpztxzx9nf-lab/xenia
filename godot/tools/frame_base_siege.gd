extends Node
## Frame rate at a base at night: as it was, with wire and a siren, and with a horde at the walls.
## In turns, because a laptop slows down as it gets warm. For a real graphics card:
##   godot --path godot --resolution 1920x1080 res://tools/frame_base_siege.tscn -- --no-signin
## --levers turns one part of the horde off at a time, to see what it costs.
## --profile lists the costliest script functions instead, see profile_host.gd.
const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Siege := preload("res://scripts/player_bases/base_siege.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const LAYOUT := ["turret", "armory", "gunsmith", "turret", "garage", "vault", "generator", "turret", "home", "tower", "tower", "tower"]
const TURNS := 3
const FRAMES := 700

var p: Node3D
var bases: Node3D
var siege: Siege
var _sums := {}


func _ready() -> void:
	Save.path = "user://frame_base_siege.json"
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(90)
	Engine.max_fps = 0
	OS.low_processor_usage_mode_sleep_usec = 1  # Without a window it would sleep until 6.9 ms are over.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.values["dev_weather"] = "Clear"
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	p.player.max_health = 1e9
	p.player.health = 1e9
	bases = p.player_bases
	siege = bases.watch.attacks.siege
	var spot: Vector3 = Places.stand([&"camp", 160.0, 120.0])
	p.player.global_position = p._open_ground(spot + Vector3(0, 0.2, 3.4))
	await _wait(30)
	if not bases.plant_core(spot):
		print("COST no base: ", bases.last_error)
	print("COST GPU %s size %s" % [RenderingServer.get_video_adapter_name(), get_viewport().size])
	bases.walls_tier = 3
	bases.nights_held = 4
	for i in LAYOUT.size():
		bases._bays[str(i)] = {"kind": LAYOUT[i], "tier": 3}
	for turn in 1 if "--profile" in OS.get_cmdline_user_args() else TURNS:
		bases.fitted = {}
		bases._raise()
		if "--levers" not in OS.get_cmdline_user_args():
			await _measure("as it was")
		bases.fitted = {"wire": 2, "siren": 1}
		bases._raise()
		if "--levers" not in OS.get_cmdline_user_args():
			await _measure("wire and siren")
		await _horde(turn)
	for what: String in _sums:
		print("COST MEAN %-16s %.2f ms  fps %.0f" % [what, _sums[what][0] / _sums[what][1], 1000.0 * _sums[what][1] / _sums[what][0]])
	Save.wipe()
	get_tree().quit()


func _horde(turn: int) -> void:
	siege._begin(0, turn + 100)
	while siege.rows.has(0) and siege.rows[0]["slot"] < 0:
		await get_tree().process_frame
	if not siege.rows.has(0):
		print("COST no horde came")
		return
	var pack: Dictionary = p.hordes.row(siege.rows[0]["slot"])
	var core: Vector3 = bases.core_at()
	var at := core + Vector3(1, 0, 1).normalized() * 88.0
	pack["at"] = Vector3(at.x, Places.height_at(at.x, at.z), at.z)
	var since := Time.get_ticks_msec()
	while siege.rows.has(0) and siege.rows[0]["phase"] != Siege.Phase.HERE and Time.get_ticks_msec() - since < 20000:
		await get_tree().process_frame
	if "--levers" in OS.get_cmdline_user_args():
		await _pull_levers()
	else:
		await _measure("horde", 9000)
	siege.call_off(0)
	bases.watch.attacks.stand_down(0, false)
	for each: Node in p._zombies.values():
		each.free()
	p._zombies.clear()
	bases.wear = {}
	await _wait(120)


const LEVERS := ["none", "no steps", "no poses", "no shadows", "hidden"]


# What the frame costs with that part of the horde off, in turns so that all see the same fight.
func _pull_levers() -> void:
	_stand()
	await _wait(400)
	for i in 14:
		for lever: String in LEVERS:
			_pull(lever, false)
			await _wait(12)
			var before := Time.get_ticks_usec()
			await _wait(50)
			var row: Array = _sums.get_or_add(lever, [0.0, 0])
			row[0] += (Time.get_ticks_usec() - before) / 1000.0
			row[1] += 50
			_pull(lever, true)


func _pull(lever: String, on: bool) -> void:
	for each: Node3D in p._zombies.values():
		match lever:
			"no steps":
				each.set_physics_process(on)
			"no poses":
				each.humanoid.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			"no shadows":
				for mesh: GeometryInstance3D in each.find_children("*", "GeometryInstance3D", true, false):
					if not on:
						mesh.set_meta(&"cast", mesh.cast_shadow)
					mesh.cast_shadow = mesh.get_meta(&"cast", mesh.cast_shadow) if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"hidden":
				each.visible = on


func _stand() -> void:
	p.zone.atmosphere.set_time_of_day(23.5)
	p.zone.atmosphere.snap()
	p.player.global_position = p._open_ground(bases._at + Vector3(17, 0.2, 17))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	p.player.camera_rig.yaw = PI * 1.25
	p.player.look_yaw = PI * 1.25


func _measure(what: String, first := 2000) -> void:
	_stand()
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() - since < first:
		await get_tree().process_frame
	if "--profile" in OS.get_cmdline_user_args():
		print("PROF-ON " + what)
		await _wait(200)
		print("PROF-OFF")
		await _wait(5)
		return
	var gap: Array[float] = []
	var before := Time.get_ticks_usec()
	for i in FRAMES:
		await get_tree().process_frame
		gap.append((Time.get_ticks_usec() - before) / 1000.0)
		before = Time.get_ticks_usec()
	var sum: float = gap.reduce(func(a: float, b: float) -> float: return a + b)
	var row: Array = _sums.get_or_add(what, [0.0, 0])
	row[0] += sum
	row[1] += FRAMES
	gap.sort()
	print("COST %-16s fps %.0f  p99 %.2f ms  worst %.2f ms  draws %d  zombies %d" % [what, FRAMES * 1000.0 / sum, gap[int(FRAMES * 0.99)], gap[-1], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), p._zombies.size()])


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
