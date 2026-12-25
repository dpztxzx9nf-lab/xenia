extends "res://scripts/gun_range.gd"
## Steel Clear, Shoot & Sprint and Checkpoint Sprint. The range supplies the room, shooting and scoring rules;
## this adds the course dressing, split timing, medals and restarting on the spot.

const RECORDS := preload("res://scripts/challenge_records.gd")
const COURSE_HUD := preload("res://scripts/challenge_hud.gd")
const PROPS := preload("res://scripts/challenge_props.gd")
const GATE := preload("res://scripts/challenge_gate.gd")
const PLATE := preload("res://scripts/challenge_target.gd")
const MENU := preload("res://scripts/range_select.gd")
const START := Vector3(0.0, FLOOR_Y + 0.05, 1.0)
const RESTART_COUNT := 1.2

var _course_hud: COURSE_HUD
var _start_gate: GATE
var _finish_gate: GATE
var _count_length := 3.0
var _splits := PackedInt32Array()
var _record_splits := PackedInt32Array()
var _record_time := 0
var _bullseyes := 0
var _made := 0
var _ping: AudioStreamWAV


func _ready() -> void:
	if Boot.range_mode not in ["steel", "runshot", "sprint"]:
		Boot.range_mode = "steel"
	super()
	_load_record()
	_show_progress()


func _process(_delta: float) -> void:
	_crosshair.hit_tint = player.hit_marker > 0.0 and not HUD_PREFS.reduced_flashes()
	_crosshair.modulate.a = 0.0 if _crosshair.ads_hidden() else 1.0


func _physics_process(delta: float) -> void:
	if _results.visible:
		return
	if not _round_active:
		_count_in = maxf(0.0, _count_in - delta)
		var lit := mini(3, 1 + int((_count_length - _count_in) / _count_length * 3.0))
		if _count_in > 0.0:
			_start_gate.light(lit, GATE.CORAL)
			_course_hud.count(lit)
			return
		_round_active = true
		Boot.map_open = false
		_crosshair.visible = _mode != "sprint"
		_start_gate.light(3, GATE.GO)
		_course_hud.go()
		return
	_elapsed = minf(COURSE_LIMIT, _elapsed + delta)
	if _elapsed >= COURSE_LIMIT:
		_finish_round(false)
	elif _mode != "steel" and _tick_route():
		_finish_round()
	else:
		_show_progress()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("reload"):
		# The challenge rifle never reloads, so the reload binding restarts the run.
		get_viewport().set_input_as_handled()
		_retry_round()
		return
	if _results.visible and COURSE_HUD.is_next(event):
		get_viewport().set_input_as_handled()
		_next_course()
		return
	super(event)


# --- Course ---------------------------------------------------------------------------

func _build_range() -> void:
	super()
	var props := PROPS.new()
	props.course = _mode
	add_child(props)
	_start_gate = GATE.new()
	_start_gate.name = "StartArch"
	_start_gate.kind = "start"
	_start_gate.title = "START"
	_start_gate.half = 3.3
	_start_gate.clear_height = 3.4
	_start_gate.position = Vector3(0, FLOOR_Y, -1.6)
	add_child(_start_gate)
	if _mode == "steel":
		_finish_gate = GATE.new()
		_finish_gate.name = "FinishArch"
		_finish_gate.kind = "finish"
		_finish_gate.title = "FINISH"
		_finish_gate.half = 7.3
		_finish_gate.clear_height = 3.6
		_finish_gate.lamp_count = STEEL_SPOTS.size()
		_finish_gate.position = Vector3(0, FLOOR_Y, -17.2)
		add_child(_finish_gate)
	elif _mode == "runshot":
		# The stands stay up, so the next shot can be planned before its plate appears.
		for i in RUN_PLATES.size():
			var stand := Node3D.new()
			stand.name = "Stand%02d" % (i + 1)
			stand.position = RUN_PLATES[i] + Vector3.UP * FLOOR_Y
			add_child(stand)
			PLATE.build_stand(stand, RUN_PLATES[i].y, i + 1)


func _add_target(at: Vector3, ping: AudioStreamWAV, _stand: bool = true) -> TARGET:
	var target := PLATE.new()
	_made += 1
	target.name = "Plate%02d" % _made
	target.position = at + Vector3.UP * FLOOR_Y
	target.ping = ping
	# Steel Clear can be shot in any order, so only the run's plates are numbered, on their own stands.
	target.show_stand = _mode == "steel"
	target.damaged.connect(_count_bullseye)
	target.struck.connect(_record_hit)
	add_child(target)
	return target


func _make_plate_ping() -> AudioStreamWAV:
	if _ping == null:
		_ping = super()
	return _ping


## Fresh plates for another run. Replacing them also drops any fall or flash still playing.
func _reset_targets() -> void:
	for mark in _marks:
		mark.queue_free()
	_marks.clear()
	for target: TARGET in get_tree().get_nodes_in_group("range_targets"):
		target.remove_from_group("range_targets")
		target.collision_layer = 0
		target.hide()
		target.queue_free()
	_steel_remaining.clear()
	_run_plates.clear()
	_made = 0
	if _mode == "steel":
		for at in STEEL_SPOTS:
			var target := _add_target(at, _make_plate_ping())
			_steel_remaining[target] = true
			target.struck.connect(_clear_steel_plate.bind(target))
	elif _mode == "runshot":
		for i in RUN_PLATES.size():
			var plate := _add_target(RUN_PLATES[i], _make_plate_ping())
			plate.hide()
			plate.collision_layer = 0
			plate.struck.connect(_clear_run_plate.bind(i))
			_run_plates.append(plate)


func _count_bullseye(_amount: float, zone: String) -> void:
	if _round_active and zone == "BULLSEYE":
		_bullseyes += 1


# --- Run ------------------------------------------------------------------------------

func _misses() -> int:
	return maxi(0, _shots - _hits) if _mode != "sprint" else 0


## The time that counts: the clock plus a second for every miss.
func _score() -> int:
	return roundi(_elapsed * 1000.0) + 1000 * _misses()


func _progress() -> int:
	return _hits + (_route.reached if _route else 0)


func _load_record() -> void:
	_record_time = RECORDS.best(_mode)
	_record_splits = RECORDS.splits(_mode)
	_course_hud.set_best(_record_time)


func _show_progress() -> void:
	var now := _score()
	while _splits.size() < _progress():
		_splits.append(now)
	_course_hud.show_time(now, "MISSES  +%d s" % _misses() if _misses() > 0 else "")
	_course_hud.show_pace(RECORDS.pace(now, _splits, _record_splits, _record_time))
	match _mode:
		"steel":
			_course_hud.show_remaining(STEEL_SPOTS.size() - _hits, STEEL_SPOTS.size(), "PLATES", "ANY ORDER")
			_finish_gate.light(_hits, GATE.GO)
		"sprint":
			_course_hud.show_remaining(SPRINT.TOTAL - _route.reached, SPRINT.TOTAL, "GATES", _gate_cue())
		"runshot":
			var cue := "SHOOT PLATE %d" % (_armed_plate + 1) if _armed_plate >= 0 else _gate_cue()
			_course_hud.show_remaining(RUN_PLATES.size() - _hits, RUN_PLATES.size(), "PLATES", cue)


func _gate_cue() -> String:
	return "RUN TO FINISH" if _route.reached >= SPRINT.TOTAL - 1 else "RUN TO GATE %d" % (_route.reached + 1)


func _finish_round(completed: bool = true) -> void:
	_round_active = false
	Boot.map_open = true
	_crosshair.hide()
	_show_progress()
	var time := _score()
	var fastest := false
	if completed:
		if _mode != "sprint":
			FriendsRecords.record(FriendsRecords.board(_mode), time)
		fastest = RECORDS.save(_mode, time, _splits)
		if _mode != "steel":
			_route.gates[-1].light(3, COURSE_HUD.medal_tint(RECORDS.medal(_mode, time)))
	var stats: Array = []
	var bonus := ""
	if _mode != "sprint":
		var plates := STEEL_SPOTS.size() if _mode == "steel" else RUN_PLATES.size()
		stats = [["ACCURACY", "%d%%" % _accuracy()], ["BULLSEYES", "%d / %d" % [_bullseyes, plates]], ["MISS PENALTY", "+%d s" % _misses()]]
		if completed and _misses() == 0:
			bonus = "SHARPSHOOTER   ALL BULLSEYES, NO MISSES" if _bullseyes == plates else "CLEAN RUN   NO MISSES"
	else:
		stats = [["GATES", "%d / %d" % [_route.reached, SPRINT.TOTAL]]]
	_course_hud.finish(completed, time, _record_time, fastest, stats, bonus)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Starts over on the spot, with nothing reloaded.
func _retry_round() -> void:
	_course_hud.start_over()
	_round_active = false
	Boot.map_open = true
	_crosshair.hide()
	_count_length = RESTART_COUNT
	_count_in = RESTART_COUNT
	_elapsed = 0.0
	_hits = 0
	_shots = 0
	_bullseyes = 0
	_armed_plate = -1
	_shot_total = 0.0
	_shot_head = false
	_splits.clear()
	_reset_targets()
	if _route:
		_route.restart()
	player.spawn_point = START
	player.respawn()
	Boot.face_direction(player, Vector3.UP, Vector3.FORWARD)
	player.reset_physics_interpolation()
	var rig: Node3D = player.camera_rig
	rig.set("yaw", 0.0)
	rig.set("pitch", -0.035)
	rig.set("_heading", Vector3.FORWARD)
	rig.set("_follow", player.global_position)
	rig.set("_recoil_pitch", 0.0)
	rig.set("_recoil_yaw", 0.0)
	_load_record()
	_show_progress()
	Input.mouse_mode = Boot.gameplay_mouse_mode()


func _next_course() -> void:
	var next: String = RECORDS.COURSES[_mode]["next"]
	MENU.open_course(get_tree(), next)


# --- HUD ------------------------------------------------------------------------------

func _build_ui() -> void:
	super()
	# The course HUD replaces the range's text; its results screen stands in for the range's own.
	_top_hud.hide()
	_bottom_hud.hide()
	_start_prompt.hide()
	_results.queue_free()
	_course_hud = COURSE_HUD.new()
	_course_hud.course = _mode
	add_child(_course_hud)
	_results = _course_hud.results
	_retry = _course_hud.retry_button
	_course_hud.retry.connect(_retry_round)
	_course_hud.next.connect(_next_course)
	_course_hud.leave.connect(_go_back)
