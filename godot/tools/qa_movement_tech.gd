extends Node3D
## Headless Grounded Movement 2.0: slide, cancel, dive, vault and mantle.
##   HOME=$(mktemp -d) godot --headless --path godot res://tools/qa_movement_tech.tscn -- --no-signin

var player: CharacterBody3D
var fails := 0
var _floor_y := 0.0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _block(at: Vector3, size: Vector3, title := "", tilt := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	if title != "":
		body.name = title
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	body.position = at
	body.rotation.x = tilt
	add_child(body)
	return body


func _ready() -> void:
	_block(Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 80.0), "Floor")
	_block(Vector3(18.0, 1.6, -10.0), Vector3(10.0, 0.4, 16.0), "DownRamp", deg_to_rad(18.0))
	_block(Vector3(18.0, 1.6, 10.0), Vector3(10.0, 0.4, 16.0), "UpRamp", deg_to_rad(-18.0))
	_block(Vector3(-8.0, 0.5, -6.4), Vector3(3.2, 1.0, 1.6), "VaultWall")
	_block(Vector3(-8.0, 0.9, -12.5), Vector3(3.2, 1.8, 1.8), "MantleLedge")
	_block(Vector3(-8.0, 1.75, -18.5), Vector3(3.2, 3.5, 1.6), "HighWall")
	_block(Vector3(-8.0, 0.5, -24.4), Vector3(3.2, 1.0, 1.6), "CeilingWall")
	_block(Vector3(-8.0, 2.15, -24.0), Vector3(3.2, 0.25, 2.2), "LowCeiling")
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.position = Vector3(0.0, 0.05, 0.0)
	player.cam_forward = Vector3.FORWARD
	add_child(player)
	await ticks(18)
	await _check_slide()
	await _check_cancel()
	await _check_dive()
	await _check_slopes()
	await _check_climb()
	await _check_jumps()
	print("QA movement tech: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(int(fails > 0))


func _tech() -> Node:
	return player.movement_tech


func _place(at: Vector3, facing: Vector3) -> void:
	_tech().reset()
	if player.stealth:
		player.stealth.force(-1)
		player.stealth.try_stand()
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.cam_forward = facing
	player.rotation = Vector3.ZERO
	Boot.align_to_up(player, Vector3.UP)


func _sprint_along(dir: Vector3, speed := 7.8) -> void:
	player.cam_forward = dir
	player.velocity = dir.normalized() * speed
	Input.action_press("move_forward")
	Input.action_press("sprint")


func _release_move() -> void:
	Input.action_release("move_forward")
	Input.action_release("sprint")
	Input.action_release("crouch")
	Input.action_release("jump")
	Input.action_release("dive")


func _check_slide() -> void:
	_release_move()
	_place(Vector3(0.0, 0.05, 8.0), Vector3.FORWARD)
	await ticks(8)
	_sprint_along(Vector3.FORWARD)
	await ticks(10)
	ok("sprint reaches slide speed", player.velocity.slide(Vector3.UP).length() >= 5.4, player.velocity.length())
	Input.action_press("crouch")
	await ticks(2)
	Input.action_release("crouch")
	await ticks(3)
	ok("sprint tap crouch starts a slide", _tech().state_name() == "slide", _tech().state_name())
	ok("slide lowers the capsule", _tech().capsule_height() < 1.25, _tech().capsule_height())
	ok("slide lowers the camera", _tech().camera_drop > 0.45, _tech().camera_drop)
	var start_speed: float = player.velocity.slide(Vector3.UP).length()
	var start_z := player.global_position.z
	await ticks(28)
	var mid_speed: float = player.velocity.slide(Vector3.UP).length()
	ok("flat slide decelerates", mid_speed < start_speed - 0.6, [start_speed, mid_speed])
	await ticks(40)
	ok("flat slide ends without a stuck state", _tech().state_name() in ["none", "slide"], _tech().state_name())
	ok("flat slide travels a grounded distance", absf(player.global_position.z - start_z) > 1.4, player.global_position.z)
	_release_move()
	_tech().reset()
	await ticks(6)


func _check_cancel() -> void:
	_place(Vector3(0.0, 0.05, 8.0), Vector3.FORWARD)
	await ticks(6)
	player.velocity = Vector3.FORWARD * 7.8
	_tech().debug_start_slide()
	await ticks(8)
	ok("debug slide is active before cancel", _tech().state_name() == "slide", _tech().state_name())
	var slide_speed: float = player.velocity.slide(Vector3.UP).length()
	Input.action_press("crouch")
	await ticks(2)
	Input.action_release("crouch")
	await ticks(3)
	ok("crouch cancel leaves slide", _tech().state_name() == "none", _tech().state_name())
	ok("crouch cancel stands the capsule", _tech().capsule_height() > 1.55, _tech().capsule_height())
	ok("cancel does not boost past sprint", player.velocity.slide(Vector3.UP).length() <= maxf(slide_speed, player.SPRINT_SPEED) + 0.15, player.velocity.length())
	player.velocity = Vector3.FORWARD * 7.8
	_tech().debug_start_slide()
	await ticks(8)
	Input.action_press("jump")
	await ticks(2)
	Input.action_release("jump")
	await ticks(2)
	ok("jump cancel leaves slide", _tech().state_name() == "none", _tech().state_name())
	ok("jump cancel is not stuck crouched", _tech().capsule_height() > 1.45, _tech().capsule_height())
	_release_move()
	_tech().reset()
	await ticks(10)


func _check_dive() -> void:
	_place(Vector3(0.0, 0.05, 8.0), Vector3.FORWARD)
	await ticks(6)
	player.velocity = Vector3.FORWARD * 7.8
	var from := player.global_position
	_tech().debug_start_dive()
	await ticks(2)
	ok("dive leaves the ground", _tech().state_name() == "dive_air" or not player.is_on_floor(), _tech().state_name())
	var peak := player.global_position.y
	for i in 36:
		await ticks(1)
		peak = maxf(peak, player.global_position.y)
		if _tech().state_name() in ["dive_skid", "dive_recover", "none"] and player.is_on_floor():
			break
	ok("dive arcs forward", from.z - player.global_position.z > 0.7, from.z - player.global_position.z)
	ok("dive stays in a believable hop", peak - _floor_y < 1.15, peak)
	await ticks(40)
	ok("dive lands on the floor", player.global_position.y > -0.08 and player.global_position.y < 0.35, player.global_position.y)
	ok("dive recovers out of the air state", _tech().state_name() in ["dive_skid", "dive_recover", "none"], _tech().state_name())
	await ticks(50)
	ok("dive lands into prone and stays there", player.stealth.is_prone() and _tech().state_name() == "none", [_tech().state_name(), player.stealth.stance])
	ok("dive does not clip through terrain", player.global_position.y >= -0.05, player.global_position.y)
	ok("prone can stand on open ground", player.stealth.try_stand() and not player.stealth.is_prone(), player.stealth.stance)
	_tech().reset()
	await ticks(6)


func _tap_jump() -> void:
	Input.action_press("jump")
	await ticks(2)
	Input.action_release("jump")


## A press a moment early or late still jumps, and never twice.
func _check_jumps() -> void:
	_place(Vector3(0.0, 0.05, 20.0), Vector3.FORWARD)
	await ticks(20)
	await _tap_jump()
	var up_for := 0
	var down_for := 0
	while not player.is_on_floor() and up_for + down_for < 120:
		if player.velocity.y > 0.0:
			up_for += 1
		else:
			down_for += 1
		await ticks(1)
	ok("a jump comes down faster than it goes up", down_for > 10 and down_for < up_for, [up_for, down_for])
	await _check_jump_reach()
	for early: Array in [[0.07, true], [0.30, false]]:
		await ticks(20)
		_place(Vector3(0.0, 3.0, 20.0), Vector3.FORWARD)
		player.velocity = Vector3.ZERO
		var land := int(sqrt(2.0 * 3.0 / (player.GRAVITY * player.FALL_PULL)) * Engine.physics_ticks_per_second)
		await ticks(land - int(float(early[0]) * Engine.physics_ticks_per_second))
		var in_air: bool = not player.is_on_floor()
		await _tap_jump()
		var high := 0.0
		for i in 40:
			await ticks(1)
			if i > 4:
				high = maxf(high, player.velocity.y)
		ok("a jump pressed %.2f s before landing %s" % [early[0], "counts" if early[1] else "is forgotten"], in_air and (high > 0.5) == early[1], [in_air, high])
	for late: Array in [[3, true], [16, false]]:
		await ticks(40)
		_block(Vector3(4.0, 1.5, 24.0), Vector3(2.0, 3.0, 2.0), "Perch")
		_place(Vector3(4.0, 3.05, 24.0), Vector3.FORWARD)
		await ticks(20)
		player.global_position += Vector3(0.0, 0.0, -1.6)
		await ticks(int(late[0]))
		var off: bool = not player.is_on_floor()
		await _tap_jump()
		var rose: bool = player.velocity.y > 2.0
		ok("a jump pressed %d ticks after an edge %s" % [late[0], "counts" if late[1] else "does not"], off and rose == late[1], [off, player.velocity.y])
		if rose:
			await ticks(3)
			var before := player.velocity.y
			await _tap_jump()
			ok("and there is no second jump in the air", player.velocity.y < before, [before, player.velocity.y])


## How far over the ground a jump has got when it is back down to `low`, and how long that took.
func _jump_reach(speed: float, low: float) -> Vector2:
	_place(Vector3(-14.0, 6.0, 40.0), Vector3.FORWARD)
	player.velocity = Vector3(0.0, player.JUMP_VELOCITY, -speed)
	Input.action_press("move_forward")
	if speed > 5.0:
		Input.action_press("sprint")
	var from := player.global_position
	var before := from
	var took := 0
	while took < 200:
		before = player.global_position
		await ticks(1)
		took += 1
		if player.velocity.y < 0.0 and player.global_position.y < from.y + low:
			break
	var share := clampf((before.y - from.y - low) / maxf(before.y - player.global_position.y, 0.001), 0.0, 1.0)
	_release_move()
	Input.action_release("sprint")
	return Vector2(from.z - lerpf(before.z, player.global_position.z, share), took)


## Coming down quicker must not cost any distance.
func _check_jump_reach() -> void:
	var pull: float = player.FALL_PULL
	await _jump_reach(0.0, 0.0)  # The first one after another check starts from what that left behind.
	for kind: Array in [["standing", 0.0, 0.0], ["walking", player.WALK_SPEED, 0.0], ["sprinting", player.SPRINT_SPEED, 0.0], ["tactical sprint", player.TAC_SPRINT_SPEED, 0.0], ["sprinting, 3 m down", player.SPRINT_SPEED, -3.0]]:
		player.FALL_PULL = 1.0
		var plain: Vector2 = await _jump_reach(kind[1], kind[2])
		player.FALL_PULL = pull
		var quick: Vector2 = await _jump_reach(kind[1], kind[2])
		ok("a %s jump goes as far as with plain gravity" % kind[0], absf(plain.x - quick.x) < 0.06 and quick.y < plain.y, [plain, quick])


func _drop_onto(at: Vector3) -> void:
	_place(at, Vector3.FORWARD)
	await ticks(16)


func _slide_distance(at: Vector3, facing: Vector3) -> float:
	_place(at, facing)
	await ticks(30)
	ok("stands on the ramp before the slide", player.is_on_floor(), player.global_position)
	player.cam_forward = facing
	player.velocity = facing.normalized() * 7.8
	var start := player.global_position
	_tech().debug_start_slide()
	await ticks(32)
	var travelled := start.distance_to(player.global_position)
	_tech().reset()
	_release_move()
	await ticks(4)
	return travelled


func _check_slopes() -> void:
	# Both ways on the same ramp, which rises away from the middle.
	var down := await _slide_distance(Vector3(18.0, 3.6, -14.0), Vector3(0.0, -0.32, 1.0).normalized())
	var uphill := await _slide_distance(Vector3(18.0, 1.9, -9.0), Vector3(0.0, 0.32, -1.0).normalized())
	ok("downhill slide travels farther than uphill", down > uphill + 0.25, [down, uphill])


func _try_climb(at: Vector3) -> Dictionary:
	_place(at, Vector3.FORWARD)
	await ticks(8)
	player.cam_forward = Vector3.FORWARD
	player.velocity = Vector3.FORWARD * 3.2
	Input.action_press("move_forward")
	Input.action_press("jump")
	await ticks(2)
	Input.action_release("jump")
	var started: String = _tech().state_name()
	var probe: Dictionary = _tech().probe_ledge(Vector3.UP, Vector3.FORWARD)
	for i in 40:
		await ticks(1)
		if _tech().state_name() == "none" and i > 4:
			break
	Input.action_release("move_forward")
	return {"started": started, "probe": probe, "y": player.global_position.y, "z": player.global_position.z}


func _check_climb() -> void:
	var vault := await _try_climb(Vector3(-8.0, 0.05, -5.15))
	ok("1.0 m barrier is a vault or mantle", String(vault["started"]) in ["vault", "mantle"] or not vault["probe"].is_empty(), vault)
	ok("vault clears onto the barrier", float(vault["y"]) > 0.85, vault["y"])
	var mantle := await _try_climb(Vector3(-8.0, 0.05, -11.15))
	ok("1.8 m ledge is climbable", String(mantle["started"]) in ["vault", "mantle"] or String(mantle["probe"].get("kind", "")) == "mantle", mantle)
	ok("mantle clears onto the ledge", float(mantle["y"]) > 1.55, mantle["y"])
	var high := await _try_climb(Vector3(-8.0, 0.05, -17.15))
	await ticks(50)
	ok("3.5 m wall is refused", high["probe"].is_empty() and String(high["started"]) == "none", high)
	ok("3.5 m wall keeps the player off the top", player.global_position.y < 1.0, player.global_position.y)
	var blocked := await _try_climb(Vector3(-8.0, 0.05, -23.15))
	await ticks(16)
	ok("blocked ceiling refuses the climb", blocked["probe"].is_empty() and player.global_position.y < 0.7, [blocked, player.global_position.y])
	_release_move()
