extends Node3D
## Headless Grounded Movement 2.0 flow: slide cancel, dive recovery, grapple handoff, stamina.
##   HOME=$(mktemp -d) godot --headless --path godot res://tools/qa_move_tech_flow.tscn -- --no-signin

const Winch := preload("res://scripts/grapple_winch.gd")
const Bar := preload("res://scripts/stamina_bar.gd")

var player: CharacterBody3D
var camera: Camera3D
var bar: Control
var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _block(at: Vector3, size: Vector3, title := "Block") -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = title
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	body.position = at
	add_child(body)
	return body


func _tech() -> Node:
	return player.movement_tech


func _winch() -> Winch:
	return player.grapple


func _speed() -> float:
	return player.velocity.slide(Vector3.UP).length()


func _release() -> void:
	for action in ["move_forward", "sprint", "crouch", "jump", "dive"]:
		Input.action_release(action)


func _place(at: Vector3, facing := Vector3.FORWARD) -> void:
	_release()
	_winch().stow()
	_tech().reset()
	if player.stealth:
		player.stealth.force(-1)
		player.stealth.try_stand()
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.cam_forward = facing
	player.brawl.stamina = player.brawl.MAX_STAMINA
	_winch().wait = 0.0
	await ticks(8)


func _look_at(spot: Vector3) -> void:
	camera.global_position = player.global_position + Vector3.UP * 1.62
	camera.look_at(spot, Vector3.UP if absf((spot - camera.global_position).normalized().y) < 0.99 else Vector3.BACK)


func _ready() -> void:
	_block(Vector3(0.0, -0.5, 0.0), Vector3(160.0, 1.0, 160.0), "ConcreteFloor")
	_block(Vector3(40.0, 5.0, -20.0), Vector3(8.0, 10.0, 8.0), "Building")
	camera = Camera3D.new()
	add_child(camera)
	camera.current = true
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.manual_respawn = true
	player.position = Vector3(0.0, 0.05, 8.0)
	player.cam_forward = Vector3.FORWARD
	add_child(player)
	bar = Bar.new(player)
	add_child(bar)
	await ticks(16)
	player.enable_field_moves()
	await _check_slide_flow()
	await _check_dive_recover()
	await _check_grapple_handoff()
	await _check_stamina()
	print("QA move tech flow: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(int(fails > 0))


func _check_slide_flow() -> void:
	await _place(Vector3(0.0, 0.05, 8.0))
	player.velocity = Vector3.FORWARD * 7.8
	_tech().debug_start_slide()
	await ticks(4)
	ok("slide starts from a sprint", _tech().state_name() == "slide", _tech().state_name())
	ok("slide dips the camera", _tech().camera_drop > 0.35, _tech().camera_drop)
	ok("slide dips the field of view", _tech().fov_dip > 1.0, _tech().fov_dip)
	ok("slide dust reads the floor", String(_tech().slide_surface) in ["concrete", "dirt", "metal", "wood", "grass"], _tech().slide_surface)
	var slide_speed := _speed()
	Input.action_press("sprint")
	Input.action_press("move_forward")
	Input.action_press("crouch")
	await ticks(2)
	Input.action_release("crouch")
	await ticks(3)
	ok("crouch cancel leaves the slide", _tech().state_name() == "none", _tech().state_name())
	ok("crouch cancel stands the capsule", _tech().capsule_height() > 1.55, _tech().capsule_height())
	ok("slide-to-sprint keeps grounded speed", _speed() > 4.2 and _speed() <= maxf(slide_speed, player.SPRINT_SPEED) + 0.2, [_speed(), slide_speed])
	ok("camera recovers without a snap to a stuck dip", _tech().camera_drop < 0.95, _tech().camera_drop)
	await ticks(10)
	ok("sprint is free after the cancel", not _tech().blocks_sprint(), _tech().blocks_sprint())
	_release()
	await _place(Vector3(0.0, 0.05, 8.0))
	player.velocity = Vector3.FORWARD * 7.8
	_tech().debug_start_slide()
	await ticks(6)
	Input.action_press("jump")
	await ticks(2)
	Input.action_release("jump")
	await ticks(2)
	ok("jump cancel leaves the slide", _tech().state_name() == "none", _tech().state_name())
	ok("jump cancel is not stuck crouched", _tech().capsule_height() > 1.45, _tech().capsule_height())
	ok("jump cancel leaves the floor or keeps jump rise", player.velocity.y > 1.0 or not player.is_on_floor(), player.velocity)
	_release()
	_tech().reset()
	await ticks(8)


func _check_dive_recover() -> void:
	await _place(Vector3(0.0, 0.05, 8.0))
	player.velocity = Vector3.FORWARD * 7.8
	_tech().debug_start_dive()
	await ticks(2)
	ok("dive leaves the stride", _tech().state_name() in ["dive_air", "dive_skid"], _tech().state_name())
	ok("dive keeps the dive pose", String(_tech().pose_kind) in ["dive", "prone"], _tech().pose_kind)
	for i in 40:
		await ticks(1)
		if _tech().state_name() in ["dive_skid", "dive_recover", "none"] and player.is_on_floor():
			break
	ok("dive lands without clipping", player.global_position.y >= -0.05, player.global_position.y)
	for i in 40:
		await ticks(1)
		if player.stealth.is_prone() and _tech().state_name() == "none":
			break
	ok("dive settles into prone", player.stealth.is_prone(), [player.stealth.stance, _tech().state_name()])
	ok("dive stays grounded in prone", player.global_position.y >= -0.05 and player.is_on_floor(), player.global_position.y)
	ok("dive never swaps in a slide pose", String(_tech().pose_kind) != "slide", _tech().pose_kind)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	var recovered_in := 0
	for i in 36:
		await ticks(1)
		recovered_in += 1
		if not player.stealth.is_prone() and _tech().state_name() == "none":
			break
	ok("sprint stands the player out of prone", not player.stealth.is_prone() and _tech().state_name() == "none", [player.stealth.stance, recovered_in])
	await ticks(8)
	ok("sprint is available after dive recovery", not _tech().blocks_sprint() or player.net_sprinting, [player.net_sprinting, _speed()])
	_release()
	_tech().reset()
	await ticks(6)
	await _place(Vector3(0.0, 0.05, 8.0))
	player.velocity = Vector3.FORWARD * 7.8
	_tech().debug_start_dive()
	for i in 40:
		await ticks(1)
		if _tech().state_name() in ["dive_skid", "dive_recover"]:
			break
	for i in 40:
		await ticks(1)
		if player.stealth.is_prone() or _tech().state_name() == "none":
			break
	await ticks(8)
	ok("dive stays prone until a stand input", player.stealth.is_prone() or player.net_prone, [player.stealth.stance, _tech().state_name()])
	Input.action_press("crouch")
	await ticks(8)
	ok("crouch from prone rises to a crouch", player.stealth.is_crouch() or player.net_crouching, [player.stealth.stance, player.net_crouching])
	Input.action_release("crouch")
	_release()
	_tech().reset()
	await ticks(8)


func _check_grapple_handoff() -> void:
	await _place(Vector3(40.0, 0.05, 4.0), Vector3.FORWARD)
	_look_at(Vector3(40.0, 5.0, -16.0))
	ok("the wall face is a hold", not _winch().find_target().is_empty(), _winch().refused)
	ok("the hook fires", _winch().fire())
	for i in 180:
		await ticks(1)
		if not _winch().active():
			break
	ok("a mid-wall pull ends as a drop", _winch().last_end == "drop", _winch().last_end)
	var idle_speed := _speed()
	ok("an idle drop stays a settle", idle_speed < 4.2, idle_speed)
	for i in 90:
		await ticks(1)
		if player.is_on_floor() and not _tech().climbing():
			break
	await _place(Vector3(40.0, 0.05, 4.0), Vector3.FORWARD)
	_look_at(Vector3(40.0, 5.0, -16.0))
	ok("the wall can be hooked again after recharge wait", not _winch().find_target().is_empty(), _winch().refused)
	_winch().wait = 0.0
	player.brawl.stamina = player.brawl.MAX_STAMINA
	ok("the second hook fires", _winch().fire())
	for i in 180:
		await ticks(1)
		if _winch().phase == Winch.Phase.PULLING and player.global_position.distance_to(_winch().anchor()) < 3.2:
			Input.action_press("move_forward")
			Input.action_press("sprint")
		if not _winch().active():
			break
	var carry := _speed()
	ok("sprint at the end of a drop carries more than an idle settle", _winch().last_end == "drop" and carry > idle_speed + 0.6, [carry, idle_speed, _winch().last_end])
	ok("the carry never beats a sprint", carry <= player.SPRINT_SPEED + 0.15, carry)
	_release()
	_winch().stow()
	await ticks(10)
	await _place(Vector3(40.0, 0.05, 4.0), Vector3.FORWARD)
	_look_at(Vector3(40.0, 9.0, -16.0))
	ok("the roof edge is a hold", not _winch().find_target().is_empty(), _winch().refused)
	_winch().wait = 0.0
	player.brawl.stamina = player.brawl.MAX_STAMINA
	ok("a roof hook fires", _winch().fire())
	for i in 220:
		await ticks(1)
		if not _winch().active():
			break
	ok("a roof edge still hands into a mantle", _winch().last_end == "mantle" and _tech().climbing(), [_winch().last_end, _tech().state_name()])
	for i in 80:
		await ticks(1)
		if not _tech().climbing():
			break
	ok("the mantle still lands on the roof", player.global_position.y > 9.4, player.global_position)
	_release()
	_tech().reset()
	await ticks(8)


func _check_stamina() -> void:
	await _place(Vector3(0.0, 0.05, 8.0))
	player.brawl.stamina = player.brawl.MAX_STAMINA
	bar._process(0.016)
	ok("a full pool keeps the bar quiet", not bar.visible or bar._shown < 0.2, [bar.visible, bar._shown])
	player.brawl.spend(80.0)
	await ticks(4)
	bar._process(0.05)
	ok("a drain shows the bar", bar.visible, bar._shown)
	ok("low stamina starts the pulse", bar.low_pulse, player.brawl.stamina)
	var waited := 0.0
	while waited < 1.1:
		await ticks(1)
		waited += get_physics_process_delta_time()
		bar._process(get_physics_process_delta_time())
		if bar.regen_ready:
			break
	ok("regen-ready cue follows the delay", bar.regen_ready, [waited, player.brawl.stamina, bar.regen_ready])
	var before: float = player.brawl.stamina
	await ticks(12)
	ok("stamina comes back after the delay", player.brawl.stamina > before + 0.4, [before, player.brawl.stamina])
	player.brawl.stamina = player.brawl.MAX_STAMINA
	await ticks(20)
	bar._process(0.2)
	ok("a filled pool hides the pulse", not bar.low_pulse, player.brawl.stamina)
