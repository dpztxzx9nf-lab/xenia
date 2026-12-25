extends Node3D
## Solo movement time trial. Existing Xenia player, local profile only.
const PLAYER := preload("res://scenes/player.tscn")
const CAMERA := preload("res://scripts/orbit_camera.gd")
const COURSE_HUD := preload("res://scripts/challenge_hud.gd")
const RECORDS := preload("res://scripts/challenge_records.gd")
const GATE := preload("res://scripts/challenge_gate.gd")
const MENU := preload("res://scripts/range_select.gd")
const CANYON := preload("res://scripts/parkour_canyon.gd")
const FLOOR := Boot.PLANET_RADIUS
const COURSE := "parkour_rush"
const RESTART_COUNT := 1.2
const FALL_PENALTY := 3.0
const ROUTE: Array[Vector3] = [
	Vector3(0, 0, 3), Vector3(-1.3, 0.15, -4.2),
	Vector3(1.1, 0.31, -9.2), Vector3(0, 0.55, -14.3),
	Vector3(-0.85, 0.32, -19.2), Vector3(-1.95, 0.58, -24.7),
	Vector3(1.15, 0.80, -29.4), Vector3(0.15, 0.79, -35.2),
]
const SIZES: Array[Vector2] = [
	Vector2(8, 7.9), Vector2(5.0, 4.3), Vector2(5.3, 4.2),
	Vector2(3.65, 3.7), Vector2(5.2, 4.3), Vector2(4.5, 3.75),
	Vector2(4.65, 3.65), Vector2(6.8, 5.6),
]

var runner: CharacterBody3D
var moving_deck: AnimatableBody3D
var _rig: Node3D
var _time := 0.0
var _clock := 0.0
var _count_in := 3.0
var _count_length := 3.0
var _falls := 0
var _checkpoint := 0
var _done := false
var _splits := PackedInt32Array()
var _record_splits := PackedInt32Array()
var _record_time := 0
var _hud: COURSE_HUD
var _gates: Dictionary = {}
var _previous_map := false


func _ready() -> void:
	_previous_map = Boot.map_open
	Boot.map_open = true
	_build_course()
	var rig := Node3D.new()
	rig.set_script(CAMERA)
	rig.pitch = -0.18
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	runner = PLAYER.instantiate()
	runner.name = "Runner"
	runner.flat_ground = true
	runner.safe_margin = 0.012
	runner.practice_movement_only = true
	runner.position = _world(ROUTE[0] + Vector3.UP * 0.05)
	runner.platform_floor_layers = 1
	runner.platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	add_child(runner)
	rig.target = runner
	runner.camera_rig = rig
	_rig = rig
	add_child(rig)
	_build_hud()
	_load_record()
	_refresh_markers()
	_update_hud()


func _exit_tree() -> void:
	Boot.map_open = _previous_map
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if _done:
		return
	if _count_in > 0.0:
		_count_in = maxf(0.0, _count_in - delta)
		var lit := mini(3, 1 + int((_count_length - _count_in) / _count_length * 3.0))
		_gates[0].light(3 if _count_in <= 0.0 else lit, GATE.GO if _count_in <= 0.0 else GATE.CORAL)
		if _count_in > 0.0:
			_hud.count(lit)
		else:
			_hud.go()
			Boot.map_open = false
		return
	_clock += delta
	_time += delta
	moving_deck.position.x = sin(_clock * 1.3) * 2.15
	var foot := runner.global_position - Vector3.UP * FLOOR
	if foot.y < -4.2 or absf(foot.x) > 24.0 or foot.z < -49.0 or foot.z > 16.0:
		_reset_fall()
	elif runner.is_on_floor() or absf(runner.velocity.y) <= 0.32:
		if _checkpoint == 0 and _inside(2, foot):
			_checkpoint = 2
			_reach_checkpoint()
		elif _checkpoint == 2 and _inside(4, foot):
			_checkpoint = 4
			_reach_checkpoint()
		elif _checkpoint == 4 and _inside(7, foot):
			_finish()
			return
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		get_viewport().set_input_as_handled()
		_back()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("reload"):
		get_viewport().set_input_as_handled()
		_retry()
	elif _done and COURSE_HUD.is_next(event):
		get_viewport().set_input_as_handled()
		_next_course()
	elif _done:
		Controller.consume_gameplay_button(event)


func _inside(index: int, foot: Vector3) -> bool:
	var diff := foot - ROUTE[index]
	var h := SIZES[index] * 0.48
	return absf(diff.x) < h.x and absf(diff.z) < h.y and diff.y >= -0.05 and diff.y < 0.08


func _reach_checkpoint() -> void:
	_splits.append(_score())
	_refresh_markers()
	_hud.notice("CHECKPOINT %d / 2" % _splits.size(), 1.1)


func _score() -> int:
	return roundi(_time * 1000.0)


func _reset_fall() -> void:
	_time += FALL_PENALTY
	_falls += 1
	runner.spawn_point = _world(ROUTE[_checkpoint] + Vector3.UP * 0.07)
	runner.respawn()
	runner.reset_physics_interpolation()
	_rig.set("_follow", runner.global_position)
	_hud.notice("FALL  +3 s", 1.15)


func _finish() -> void:
	if _done:
		return
	_done = true
	Boot.map_open = true
	var time := _score()
	_splits.append(time)
	_refresh_markers()
	_update_hud()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	FriendsRecords.record(FriendsRecords.board(COURSE), time)
	var fastest := RECORDS.save(COURSE, time, _splits)
	_gates[7].light(3, COURSE_HUD.medal_tint(RECORDS.medal(COURSE, time)))
	_hud.finish(true, time, _record_time, fastest, [["FALLS", str(_falls)], ["FALL PENALTY", "+%d s" % roundi(_falls * FALL_PENALTY)]],
		"CLEAN RUN   NO FALLS" if _falls == 0 else "")


func _load_record() -> void:
	_record_time = RECORDS.best(COURSE)
	_record_splits = RECORDS.splits(COURSE)
	_hud.set_best(_record_time)


func _world(local_at: Vector3) -> Vector3:
	return local_at + Vector3.UP * FLOOR


func _build_course() -> void:
	# canyon draws the course; the decks here are what the runner stands on.
	var canyon := CANYON.new()
	canyon.route = ROUTE
	canyon.sizes = SIZES
	add_child(canyon)
	for index in ROUTE.size():
		var size := SIZES[index]
		var platform: PhysicsBody3D
		if index == 3:
			moving_deck = AnimatableBody3D.new()
			moving_deck.sync_to_physics = true
			platform = moving_deck
		else:
			platform = StaticBody3D.new()
		platform.name = "Deck%02d" % index
		platform.collision_layer = 1
		platform.collision_mask = 0
		platform.position = _world(ROUTE[index])
		var hit := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, 0.48, size.y)
		hit.shape = box
		hit.position.y = -0.24
		platform.add_child(hit)
		add_child(platform)
		if index in [0, 2, 4, 7]:
			_gate(platform, index, size.x)
		if index == 3:
			CANYON.dress_basket(platform, size)


func _gate(platform: Node3D, index: int, width: float) -> void:
	var gate := GATE.new()
	gate.name = "Gate"
	gate.kind = "start" if index == 0 else ("finish" if index == 7 else "gate")
	gate.title = "START" if index == 0 else ("FINISH" if index == 7 else str(index / 2))
	gate.half = minf(2.38, width * 0.43)
	if index in [2, 4]:
		gate.turn = int(signf(ROUTE[index + 1].x - ROUTE[index].x))
	gate.position.z = -0.4 if index > 0 else -2.0
	platform.add_child(gate)
	_gates[index] = gate


func _refresh_markers() -> void:
	var next := 7 if _checkpoint == 4 else _checkpoint + 2
	for index: int in [2, 4]:
		_gates[index].set_state(GATE.ACTIVE if index == next else (GATE.CLEARED if index < next else GATE.WAITING))
	_gates[7].light(3 if next == 7 else 0, GATE.STATE_TINTS[GATE.ACTIVE])


func _build_hud() -> void:
	_hud = COURSE_HUD.new()
	_hud.course = COURSE
	add_child(_hud)
	_hud.retry.connect(_retry)
	_hud.next.connect(_next_course)
	_hud.leave.connect(_back)


func _update_hud() -> void:
	var now := _score()
	_hud.show_time(now, "FALLS  +%d s" % roundi(_falls * FALL_PENALTY) if _falls > 0 else "")
	_hud.show_pace(RECORDS.pace(now, _splits, _record_splits, _record_time))
	_hud.show_remaining(3 - _splits.size(), 3, "GATES", "JUMP TO " + ("FINISH" if _checkpoint == 4 else "CHECKPOINT %d" % (_splits.size() + 1)))


## Starts over on the spot, with nothing reloaded.
func _retry() -> void:
	_hud.start_over()
	Boot.map_open = true
	_done = false
	_count_length = RESTART_COUNT
	_count_in = RESTART_COUNT
	_clock = 0.0
	_time = 0.0
	_falls = 0
	_checkpoint = 0
	_splits.clear()
	moving_deck.position.x = ROUTE[3].x
	runner.spawn_point = _world(ROUTE[0] + Vector3.UP * 0.05)
	runner.respawn()
	Boot.face_direction(runner, Vector3.UP, Vector3.FORWARD)
	runner.reset_physics_interpolation()
	_rig.set("yaw", 0.0)
	_rig.set("pitch", -0.18)
	_rig.set("_heading", Vector3.FORWARD)
	_rig.set("_follow", runner.global_position)
	_load_record()
	_refresh_markers()
	_update_hud()
	Input.mouse_mode = Boot.gameplay_mouse_mode()


func _next_course() -> void:
	_previous_map = false
	MENU.open_course(get_tree(), RECORDS.COURSES[COURSE]["next"])


func _back() -> void:
	_previous_map = false
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")

