extends Node3D
## Headless stance, dive-to-prone and army-crawl checks on flat open ground.
##   HOME=$(mktemp -d) godot --headless --path godot res://tools/qa_stance_prone.tscn -- --no-signin

var player: CharacterBody3D
var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _block(at: Vector3, size: Vector3, title := "Floor") -> void:
	var body := StaticBody3D.new()
	body.name = title
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	body.add_child(hit)
	body.position = at
	add_child(body)


func _tech() -> Node:
	return player.movement_tech


func _release() -> void:
	for action in ["move_forward", "move_back", "move_left", "move_right", "sprint", "crouch", "jump", "dive", "weapon_aim"]:
		Input.action_release(action)


func _place(at: Vector3) -> void:
	_release()
	_tech().reset()
	player.stealth.force(-1)
	player.stealth.try_stand()
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.cam_forward = Vector3.FORWARD
	player.rotation = Vector3.ZERO
	Boot.align_to_up(player, Vector3.UP)


func _skel() -> Skeleton3D:
	return player.humanoid.get("_dst")


func _bone(named: String) -> Vector3:
	var sk := _skel()
	return sk.to_global(sk.get_bone_global_pose(sk.find_bone(named)).origin)


func _finite_pose() -> bool:
	for named in ["pelvis", "spine_02", "Head", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r", "hand_l", "hand_r"]:
		var p := _bone(named)
		if not (is_finite(p.x) and is_finite(p.y) and is_finite(p.z)):
			return false
	return true


func _pelvis_up() -> float:
	return _bone("pelvis").y - player.global_position.y


func _backface_floor() -> void:
	var body := StaticBody3D.new()
	body.name = "BackfaceFloor"
	var hit := CollisionShape3D.new()
	var mesh := ConcavePolygonShape3D.new()
	mesh.backface_collision = true
	mesh.set_faces(PackedVector3Array([
		Vector3(-6.0, 0.0, -6.0), Vector3(6.0, 0.0, -6.0), Vector3(6.0, 0.0, 6.0),
		Vector3(-6.0, 0.0, -6.0), Vector3(6.0, 0.0, 6.0), Vector3(-6.0, 0.0, 6.0),
	]))
	hit.shape = mesh
	body.position = Vector3(20.0, 0.0, 0.0)
	body.add_child(hit)
	add_child(body)


func _ready() -> void:
	_block(Vector3(0.0, -0.5, 0.0), Vector3(80.0, 1.0, 80.0))
	_backface_floor()
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.manual_respawn = true
	player.position = Vector3(0.0, 0.05, 0.0)
	player.cam_forward = Vector3.FORWARD
	add_child(player)
	await ticks(20)
	await _check_crouch()
	await _check_slide()
	await _check_dive_prone()
	await _check_backface_stand()
	await _check_crawl()
	print("QA stance prone: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(int(fails > 0))


func _check_crouch() -> void:
	_place(Vector3(0.0, 0.05, 0.0))
	await ticks(8)
	Input.action_press("crouch")
	await ticks(16)
	ok("crouch lowers the body on open ground", player.stealth.is_crouch() and player.net_crouching, player.stealth.stance)
	ok("crouch pose stays finite", _finite_pose() and _pelvis_up() > 0.35, _pelvis_up())
	Input.action_release("crouch")
	await ticks(18)
	ok("releasing crouch stands on open ground", not player.stealth.is_low() and not player.net_crouching, [player.stealth.stance, player.net_crouching])
	ok("stand-up restores a standing pelvis", _pelvis_up() > 0.72, _pelvis_up())
	Input.action_press("crouch")
	await ticks(12)
	ok("still crouched before the jump stand", player.stealth.is_crouch(), player.stealth.stance)
	Input.action_press("jump")
	await ticks(2)
	ok("jump stands the player out of crouch", not player.stealth.is_crouch(), player.stealth.stance)
	Input.action_release("jump")
	Input.action_release("crouch")
	await ticks(36)
	_release()
	Input.action_press("crouch")
	await ticks(12)
	ok("still crouched before the sprint stand", player.stealth.is_crouch(), player.stealth.stance)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(2)
	ok("sprint stands the player out of crouch", not player.stealth.is_crouch(), player.stealth.stance)
	_release()
	await ticks(10)
	ok("crouch cycle never leaves a stuck crouch flag", not player.net_crouching and _tech().pose_weight <= 0.01, [_tech().pose_kind, _tech().pose_weight])


func _check_slide() -> void:
	_place(Vector3(0.0, 0.05, 6.0))
	await ticks(8)
	player.velocity = Vector3.FORWARD * 7.8
	_tech().debug_start_slide()
	await ticks(10)
	ok("slide starts", _tech().state_name() == "slide", _tech().state_name())
	ok("slide keeps a readable pelvis, not a floor-flat clip", _pelvis_up() > 0.22, _pelvis_up())
	ok("slide pose stays finite", _finite_pose(), _pelvis_up())
	for i in 90:
		await ticks(1)
		if _tech().state_name() != "slide":
			break
	await ticks(16)
	ok("slide ends without a stuck slide state", _tech().state_name() == "none", _tech().state_name())
	ok("slide pose weight resets", _tech().pose_weight <= 0.01 and String(player.humanoid.get("_move_tech_kind")) == "", [_tech().pose_kind, _tech().pose_weight, player.humanoid.get("_move_tech_kind")])
	ok("slide stand-up succeeds on open ground", player.stealth.try_stand() and _tech().capsule_height() > 1.55, [_tech().capsule_height(), player.stealth.stance])
	Input.action_press("jump")
	await ticks(2)
	Input.action_release("jump")
	await ticks(40)
	ok("after slide jump the body is not stuck crouched", not player.net_crouching and _pelvis_up() > 0.70, [_pelvis_up(), player.net_crouching])
	_release()


func _check_dive_prone() -> void:
	_place(Vector3(0.0, 0.05, 10.0))
	await ticks(8)
	player.velocity = Vector3.FORWARD * 7.8
	_tech().debug_start_dive()
	await ticks(3)
	ok("dive leaves the ground", _tech().state_name() == "dive_air" or not player.is_on_floor(), _tech().state_name())
	var peak := player.global_position.y
	var air_frames := 0
	for i in 70:
		await ticks(1)
		peak = maxf(peak, player.global_position.y)
		if not player.is_on_floor():
			air_frames += 1
		if player.is_on_floor() and _tech().state_name() != "dive_air" and i > 6:
			break
	ok("dive stays a low grounded hop", peak < 1.05, peak)
	ok("dive hang is slower than a snap", air_frames >= 10, air_frames)
	for i in 50:
		await ticks(1)
		if player.stealth.is_prone():
			break
	ok("dive lands into prone", player.stealth.is_prone(), [player.stealth.stance, _tech().state_name()])
	await ticks(24)
	ok("prone holds until a stand input", player.stealth.is_prone() and player.is_on_floor(), player.stealth.stance)
	ok("prone pose stays finite", _finite_pose() and _pelvis_up() < 0.42, _pelvis_up())
	Input.action_press("weapon_aim")
	await ticks(10)
	ok("prone ADS keeps a finite pose", _finite_pose(), _pelvis_up())
	Input.action_release("weapon_aim")
	Input.action_press("jump")
	await ticks(2)
	Input.action_release("jump")
	await ticks(24)
	ok("jump stands the player out of prone", not player.stealth.is_prone(), player.stealth.stance)
	ok("stand after prone is not a stuck lunge", _pelvis_up() > 0.70 and String(player.humanoid.get("_move_tech_kind")) == "", [_pelvis_up(), player.humanoid.get("_move_tech_kind")])
	_release()


func _check_backface_stand() -> void:
	_place(Vector3(20.0, 0.08, 0.0))
	await ticks(12)
	Input.action_press("crouch")
	await ticks(14)
	ok("crouch on a back-face floor still lowers", player.stealth.is_crouch(), player.stealth.stance)
	Input.action_release("crouch")
	await ticks(16)
	ok("back-face terrain never blocks standing", not player.stealth.is_low() and player.stealth.try_stand(), [player.stealth.stance, player.net_crouching])
	player.stealth.enter_prone()
	await ticks(14)
	ok("prone on a back-face floor stays prone", player.stealth.is_prone(), player.stealth.stance)
	ok("stand from prone succeeds on back-face terrain", player.stealth.try_stand() and not player.stealth.is_low(), player.stealth.stance)
	_release()
	await ticks(10)


func _crawl_case(tag: String, action: String, aim: bool) -> void:
	_place(Vector3(4.0, 0.05, 0.0))
	await ticks(6)
	player.equip_weapon("m4")
	player.stealth.enter_prone()
	await ticks(16)
	ok("%s enters prone" % tag, player.stealth.is_prone(), player.stealth.stance)
	if aim:
		Input.action_press("weapon_aim")
	Input.action_press(action)
	await ticks(28)
	ok("%s crawl stays finite" % tag, _finite_pose(), [_pelvis_up(), player.velocity.length(), player.is_aiming()])
	if aim:
		ok("%s ADS crawl is slower than a free crawl" % tag, player.velocity.length() < 0.72, player.velocity.length())
	ok("%s crawl stays prone and low" % tag, player.stealth.is_prone() and _pelvis_up() < 0.46, _pelvis_up())
	ok("%s crawl has no script pose leak" % tag, String(player.humanoid.get("_move_tech_kind")) == "prone", player.humanoid.get("_move_tech_kind"))
	_release()
	player.stealth.try_stand()
	await ticks(24)
	ok("%s stands after the crawl" % tag, not player.stealth.is_low() and _pelvis_up() > 0.70, [_pelvis_up(), player.stealth.stance])


func _check_crawl() -> void:
	_place(Vector3(4.0, 0.05, 0.0))
	player.stealth.enter_prone()
	await ticks(18)
	ok("prone idle stays finite", _finite_pose() and player.stealth.is_prone(), _pelvis_up())
	player.stealth.try_stand()
	await ticks(14)
	await _crawl_case("forward", "move_forward", false)
	await _crawl_case("back", "move_back", false)
	await _crawl_case("left", "move_left", false)
	await _crawl_case("right", "move_right", false)
	await _crawl_case("ads forward", "move_forward", true)
	await _crawl_case("ads left", "move_left", true)
	await _crawl_case("ads right", "move_right", true)
