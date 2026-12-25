extends Node
## Plays the Timed Challenges headlessly: clear racing lines and shots, split times, medals, saved bests and restarts.
## It writes records, so give it its own HOME (APPDATA on Windows):
##   HOME=$(mktemp -d) godot --headless --path godot res://tools/qa_timed_challenge.tscn -- --no-signin

const RECORDS := preload("res://scripts/challenge_records.gd")
const COURSE := preload("res://scenes/timed_challenge.tscn")
const SPRINT := preload("res://scripts/checkpoint_sprint.gd")
const RANGE := preload("res://scripts/gun_range.gd")
const FLOOR := Vector3.UP * Boot.PLANET_RADIUS

var _failed := 0
var _passed := 0
## Parts that ran to their end. A script error stops a part early without failing any check.
var _done := 0


func _ready() -> void:
	for path: String in [RECORDS.LOCAL_BESTS, RECORDS.PARKOUR_BESTS]:
		if FileAccess.file_exists(path):
			print("QA-CHALLENGE needs a HOME without records")
			get_tree().quit(2)
			return
	_check_records()
	await _check_steel()
	await _check_runshot()
	await _check_parkour()
	_expect(_done == 4, "every part ran to its end")
	print("QA-CHALLENGE passed %d, failed %d" % [_passed, _failed])
	get_tree().quit(int(_failed > 0))


func _expect(ok: bool, what: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("QA-CHALLENGE FAIL: ", what)


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check_records() -> void:
	_expect(RECORDS.clock(8233) == "08.233" and RECORDS.clock(65007) == "1:05.007", "clock text")
	_expect(RECORDS.gap(-420) == "-0.42" and RECORDS.gap(310) == "+0.31", "pace text")
	_expect(RECORDS.medal("steel", 6000) == 0 and RECORDS.medal("steel", 6001) == 1 and RECORDS.medal("steel", 14001) == 3, "medal limits")
	for course: String in RECORDS.COURSES:
		var times: Array = RECORDS.COURSES[course]["medals"]
		_expect(times[0] < times[1] and times[1] < times[2], course + " medals in order")
		_expect(RECORDS.COURSES.has(RECORDS.COURSES[course]["next"]), course + " next course")
	var record := PackedInt32Array([1000, 2000, 3000])
	_expect(not RECORDS.pace(500, PackedInt32Array(), record, 3000)["known"], "no pace before the first split")
	_expect(RECORDS.pace(900, PackedInt32Array([800]), record, 3000)["msec"] == -200, "ahead at a split")
	_expect(RECORDS.pace(2300, PackedInt32Array([800]), record, 3000)["msec"] == 300, "falls behind while the next split is overdue")
	# A best from before splits were kept still counts.
	var old := ConfigFile.new()
	old.set_value("best_centiseconds", "sprint", 1234)
	old.set_value("best_centiseconds", "flick", 77)
	old.save(RECORDS.LOCAL_BESTS)
	_expect(RECORDS.best("sprint") == 12340 and RECORDS.splits("sprint").is_empty(), "older best carries over")
	_expect(not RECORDS.save("sprint", 12341, PackedInt32Array([1, 2, 3, 4, 5, 12341])), "slower run is not a best")
	_expect(RECORDS.save("sprint", 11111, PackedInt32Array([1, 2, 3, 4, 5, 11111])), "faster run is a best")
	_expect(RECORDS.best("sprint") == 11111 and RECORDS.splits("sprint").size() == 6, "best and splits read back")
	old.load(RECORDS.LOCAL_BESTS)
	_expect(old.get_value("best_centiseconds", "flick", 0) == 77, "other bests are left alone")
	_done += 1


func _open(mode: String) -> Node3D:
	Boot.range_mode = mode
	var game: Node3D = COURSE.instantiate()
	add_child(game)
	await _ticks(3)
	return game


func _begin(game: Node3D) -> void:
	game._count_in = 0.001
	await _ticks(2)
	_expect(game._round_active and not Boot.map_open, "run starts after the lights")


func _shoot(game: Node3D, spot: Vector3) -> void:
	var from: Vector3 = game.player.global_position + Vector3.UP * 1.6
	game.player.practice_round_fired.emit()
	game._trace_practice_shot(from, (spot - from).normalized(), 200.0, 10.0)


func _press_restart() -> void:
	var press := InputEventKey.new()
	press.physical_keycode = KEY_R
	press.pressed = true
	get_viewport().push_input(press)


## Nothing may stand between where a shot is taken and any part of the plate.
func _clear_shot(game: Node3D, from: Vector3, plate: Vector3) -> bool:
	var space := game.get_world_3d().direct_space_state
	for offset: Vector3 in [Vector3.ZERO, Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
		var to := plate + offset * 0.58 + Vector3.BACK * 0.08
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from + FLOOR, to + FLOOR, 2))
		if not hit.is_empty() and not hit["collider"].is_in_group("range_targets"):
			return false
	return true


func _check_steel() -> void:
	var game := await _open("steel")
	for plate in RANGE.STEEL_SPOTS:
		# First person and both shoulders.
		for x: float in [-0.95, 0.0, 0.95]:
			_expect(_clear_shot(game, Vector3(x, 1.65, 1.0), plate), "steel shot at %s from x %.2f" % [plate, x])
	await _begin(game)
	_shoot(game, FLOOR + Vector3(0, 4.4, -16))
	await _ticks(2)
	_expect(game._score() >= 1000 and game._hits == 0, "a miss adds a second")
	for plate in RANGE.STEEL_SPOTS:
		_shoot(game, FLOOR + plate)
		await _ticks(3)
	_expect(game._results.visible and game._splits.size() == 8, "steel finishes with eight splits")
	_expect(game._bullseyes == 8 and game._accuracy() == 89, "steel accuracy and bullseyes")
	_expect(RECORDS.best("steel") == game._score() and RECORDS.splits("steel") == game._splits, "steel best saved")
	var first := RECORDS.best("steel")
	game._shots = 0
	var began := Time.get_ticks_usec()
	_press_restart()
	var took := (Time.get_ticks_usec() - began) / 1000.0
	print("QA-CHALLENGE steel restart took %.1f ms" % took)
	_expect(took < 100.0, "restart is immediate")
	await _ticks(2)
	_expect(not game._results.visible and game._hits == 0 and game._steel_remaining.size() == 8 and game._splits.is_empty(), "restart resets the run")
	_expect(get_tree().get_nodes_in_group("range_targets").size() == 8, "restart leaves eight plates")
	await _begin(game)
	_shoot(game, FLOOR + RANGE.STEEL_SPOTS[0])
	_press_restart() # While that plate is still falling.
	await _ticks(20)
	var standing := 0
	for target in get_tree().get_nodes_in_group("range_targets"):
		standing += int(target.visible and target.scale == Vector3.ONE and target.collision_layer == 2)
	_expect(standing == 8, "a mid-run restart stands every plate up")
	await _begin(game)
	for plate in RANGE.STEEL_SPOTS:
		_shoot(game, FLOOR + plate)
	await _ticks(2)
	_expect(RECORDS.best("steel") < first, "a faster steel run replaces the best")
	# Out of time: no record.
	_press_restart()
	await _ticks(2)
	await _begin(game)
	var kept := RECORDS.best("steel")
	game._elapsed = 89.999
	await _ticks(3)
	_expect(game._results.visible and RECORDS.best("steel") == kept, "running out of time saves nothing")
	game.free()
	_done += 1


func _check_runshot() -> void:
	var game := await _open("runshot")
	# Sweep a player-sized capsule along every line between gates, from one edge of each to the other.
	var body := CapsuleShape3D.new()
	body.radius = 0.40
	body.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = 1
	query.exclude = [game.player.get_rid()]
	var spots: Array[Vector3] = [Vector3(0, 0, 1)]
	spots.append_array(SPRINT.SPOTS)
	for i in range(1, spots.size()):
		var way := (spots[i] - spots[i - 1]).normalized()
		var side := Vector3(-way.z, 0, way.x)
		var before := (spots[i - 1] - spots[maxi(i - 2, 0)]).normalized() if i > 1 else Vector3.FORWARD
		var before_side := Vector3(-before.z, 0, before.x)
		for a: float in [-1.4, 0.0, 1.4]:
			for b: float in [-1.4, 0.0, 1.4]:
				var from := spots[i - 1] + before_side * (a if i > 1 else 0.0)
				var to := spots[i] + side * b
				query.transform = Transform3D(Basis.IDENTITY, from + FLOOR + Vector3.UP * 0.95)
				query.motion = to - from
				var free := game.get_world_3d().direct_space_state.cast_motion(query)
				_expect(free[0] >= 1.0, "leg %d is clear from %.1f to %.1f" % [i, a, b])
				if i < spots.size() - 1:
					_expect(_clear_shot(game, to + Vector3.UP * 1.65, RANGE.RUN_PLATES[i - 1]), "plate %d is in view from its gate at %.1f" % [i, b])
	for lap in 2:
		await _begin(game)
		for i in SPRINT.TOTAL:
			game.player.global_position = FLOOR + SPRINT.SPOTS[i] + Vector3.UP * 0.05
			await _ticks(2)
			if i < RANGE.RUN_PLATES.size():
				_expect(game._armed_plate == i, "gate %d arms its plate" % (i + 1))
				_shoot(game, FLOOR + RANGE.RUN_PLATES[i])
				await _ticks(2)
		_expect(game._results.visible and game._splits.size() == 11, "the run finishes with eleven splits")
		_expect(RECORDS.splits("runshot").size() == 11, "run splits saved")
		_press_restart()
		await _ticks(2)
		_expect(game._route.reached == 0 and game.player.global_position.distance_to(game.START) < 0.2, "restart returns to the start")
	game.free()
	_done += 1


func _check_parkour() -> void:
	var game: Node3D = load("res://scenes/parkour_rush.tscn").instantiate()
	add_child(game)
	await _ticks(2)
	for lap in 2:
		game._count_in = 0.001
		await _ticks(2)
		if lap == 1:
			game.runner.global_position = FLOOR + Vector3(0, -10, 0)
			await _ticks(2)
			_expect(game._falls == 1 and game._score() >= 3000, "a fall adds three seconds")
		for index: int in [2, 4, 7]:
			game.runner.global_position = FLOOR + game.ROUTE[index] + Vector3.UP * 0.02
			game.runner.velocity = Vector3.ZERO
			await _ticks(6)
		_expect(game._done and game._splits.size() == 3, "parkour finishes with three splits")
		if lap == 0:
			_expect(RECORDS.best("parkour_rush") == game._score() and RECORDS.splits("parkour_rush").size() == 3, "parkour best saved")
		else:
			_expect(RECORDS.best("parkour_rush") < game._score(), "a slower parkour run keeps the best")
		_press_restart()
		await _ticks(2)
		_expect(not game._done and game._checkpoint == 0 and game._falls == 0, "parkour restarts on the spot")
	game.free()
	_done += 1
