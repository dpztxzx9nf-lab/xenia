extends Node
## Frame rate at a base at night: as it was, with wire and a siren, with all that can be built round it, and with a
## horde at the walls of both.
## In turns, because a laptop slows down as it gets warm. For a real graphics card:
## A frame over 30 ms is told about by itself, with what came into the game just before it.
##   godot --path godot --resolution 1920x1080 res://tools/frame_base_siege.tscn -- --no-signin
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
var _last := 0
var _scripts := 0  # Microseconds since the last look.
var _steps := 0
var _came: Array[String] = []
var _before: Array[String] = []


func _ready() -> void:
	Save.path = "user://frame_base_siege.json"
	Save.wipe()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(90)
	process_priority = -2000000
	_clock()
	Engine.max_fps = 0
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
	bases.rank = 5  # Older checks still fill every bay.
	get_tree().node_added.connect(func(node: Node) -> void:
		_came.append("%s %s" % [node.get_class(), node.get_script().resource_path.get_file() if node.get_script() else node.name]))
	_last = Time.get_ticks_usec()
	_scripts = 0
	_steps = 0
	print("COST GPU %s size %s" % [RenderingServer.get_video_adapter_name(), get_viewport().size])
	bases.walls_tier = 3
	bases.nights_held = 4
	bases.stir = 460.0
	for i in LAYOUT.size():
		bases._bays[str(i)] = {"kind": LAYOUT[i], "tier": 3}
	for turn in TURNS:
		bases.fitted = {}
		bases._raise()
		await _measure("as it was")
		bases.fitted = {"wire": 2, "siren": 1}
		bases._raise()
		await _measure("wire and siren")
		await _horde(turn, "horde")
		# What held nights teach: the walkway, a lit floodlight, a burning side of the trench, two guns.
		bases.fitted = {"wire": 2, "siren": 1, "walk": 1, "floods": 1, "trench": 1, "gun": 2}
		bases.flood = 1
		bases._raise()
		await _burn()
		await _measure("all works")
		await _burn()
		await _horde(turn + 50, "horde, all works")
		bases.flood = -1
		bases._ditch_left = 0.0
	for what: String in _sums:
		print("COST MEAN %-16s %.2f ms  fps %.0f" % [what, _sums[what][0] / _sums[what][1], 1000.0 * _sums[what][1] / _sums[what][0]])
	Save.wipe()
	get_tree().quit()


func _burn() -> void:
	bases.ditch = 1
	bases._ditch_left = 90.0
	bases._show_works()
	await _wait(20)


func _horde(turn: int, what: String) -> void:
	print("COST horde sets out at %.2f s" % (Time.get_ticks_usec() / 1e6))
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
	await _measure(what, 9000)
	siege.call_off(0)
	bases.watch.attacks.stand_down(0, false)
	for each: Node in p._zombies.values():
		each.free()
	p._zombies.clear()
	bases.wear = {}
	await _wait(120)


func _measure(what: String, first := 2000) -> void:
	p.zone.atmosphere.set_time_of_day(23.5)
	p.zone.atmosphere.snap()
	p.player.global_position = p._open_ground(bases._at + Vector3(17, 0.2, 17))
	p.player.velocity = Vector3.ZERO
	p._snap_footing()
	p.player.camera_rig.yaw = PI * 1.25
	p.player.look_yaw = PI * 1.25
	var since := Time.get_ticks_msec()
	while Time.get_ticks_msec() - since < first:
		await get_tree().process_frame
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


func _process(_delta: float) -> void:
	if _last == 0:
		return
	var now := Time.get_ticks_usec()
	if now - _last > 30000:
		print("COST SLOW %.0f ms (scripts %.0f, physics %.0f, drawing and waiting the rest)  at %.2f s  phase %s  zombies %d  new %s" % [(now - _last) / 1000.0, _scripts / 1000.0, _steps / 1000.0, now / 1e6, siege.rows.get(0, {}).get("phase"), p._zombies.size(), (_before + _came).slice(0, 24)])
	_scripts = 0
	_steps = 0
	_last = now
	_before = _came
	_came = []


## Measures how long the scripts of a frame take, from the first that is asked to the last.
func _clock() -> void:
	for last: bool in [false, true]:
		var mark := Mark.new()
		mark.last = last
		mark.tool = self
		mark.process_priority = 1000000 if last else -1000000
		mark.process_physics_priority = mark.process_priority
		add_child(mark)


class Mark extends Node:
	var last := false
	var tool: Node
	func _process(_delta: float) -> void:
		tool._scripts += Time.get_ticks_usec() * (1 if last else -1)
	func _physics_process(_delta: float) -> void:
		tool._steps += Time.get_ticks_usec() * (1 if last else -1)


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
