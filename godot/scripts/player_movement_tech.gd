extends Node
## Grounded tactical movement: slide, slide-cancel, dolphin dive, vault and mantle.
## parkour_mantle.gd finds the ledges and moves the body over them.
## player.gd owns walking, sprinting and jumping; this node takes over only while a
## tech move is active, then hands the same capsule, camera and rig back.

const STAND_HEIGHT := 1.8
const STAND_RADIUS := 0.32
const SLIDE_HEIGHT := 1.02
const DIVE_HEIGHT := 0.72
const EYE_HEIGHT := 1.65
const SLIDE_EYE := 0.55
const DIVE_EYE := 0.38
const SLIDE_ROLL := 2.5 * PI / 180.0
const SLIDE_MIN_SPEED := 5.4
const SLIDE_END_SPEED := 2.15
const SLIDE_TIME_FLAT := 0.86
const SLIDE_TIME_MIN := 0.75
const SLIDE_TIME_MAX := 0.95
const SLIDE_CANCEL_LOCK := 0.05
const SLIDE_FOV_DIP := 3.1
const DIVE_HOLD := 0.18
const DIVE_UP := 2.18
const DIVE_SKID := 0.52
const DIVE_RECOVER := 0.22
const DIVE_RECOVER_MOVE := 0.12
const DIVE_FOV_DIP := 2.2
const DIVE_POSE_IN := 0.24  # Seconds from the stride into the flying pose.
const DIVE_GRAVITY := 0.78  # Of ordinary gravity, so the stretch hangs a little longer.
const Clearance := preload("res://scripts/stance_clearance.gd")
const CLIMB_POSE_IN := 0.07
const CAMERA_DIP_IN := 20.0
const CAMERA_RISE := 11.0
const FOV_IN := 16.0
const FOV_OUT := 9.0
const DUST_LIFE := 0.42
const Parkour := preload("res://scripts/parkour_mantle.gd")
const Surface := preload("res://scripts/surface_kind.gd")
const DUST_TINT := {
	"dirt": Color(0.55, 0.46, 0.32, 0.74),
	"grass": Color(0.42, 0.48, 0.28, 0.70),
	"concrete": Color(0.62, 0.62, 0.60, 0.68),
	"wood": Color(0.50, 0.38, 0.24, 0.72),
	"metal": Color(0.58, 0.60, 0.62, 0.55),
	"flesh": Color(0.55, 0.48, 0.36, 0.60),
}

enum Move { NONE, SLIDE, DIVE_AIR, DIVE_SKID, DIVE_RECOVER, VAULT, MANTLE }

var body: CharacterBody3D
var state := Move.NONE
var camera_drop := 0.0
var camera_roll := 0.0
var fov_dip := 0.0
var pose_kind := ""
var pose_weight := 0.0
var low_stance := false
var slide_surface := "dirt"
var parkour := Parkour.new()
## A sprint goes over low obstacles by itself, without the jump key.
var auto_vault := false

var _shape: CollisionShape3D
var _capsule: CapsuleShape3D
var _crouch_held_s := 0.0
var _crouch_was := false
var _pending_sprint_crouch := false
var _slide_age := 0.0
var _slide_dir := Vector3.FORWARD
var _dive_age := 0.0
var _recover_left := 0.0
var _slide_after_vault := false
var _dust: CPUParticles3D
var _voice: AudioStreamPlayer3D
var _streams: Dictionary = {}
var _want_jump_cancel := false
var _consumed_jump := false
var _force_crouch := false
var _block_sprint := false
var _stand_until_crouch_up := false
var _cancel_hold := 0.0
var _dust_mat: StandardMaterial3D
var _fov_applied := 0.0


func setup(player: CharacterBody3D) -> void:
	body = player
	_shape = _find_shape()
	if _shape and _shape.shape is CapsuleShape3D:
		_capsule = _shape.shape as CapsuleShape3D
	add_child(parkour)
	parkour.setup(player)
	_build_dust()
	_build_audio()
	_ensure_dive_action()
	process_priority = 120


func reset() -> void:
	state = Move.NONE
	parkour.stop()
	_slide_after_vault = false
	_pending_sprint_crouch = false
	_crouch_held_s = 0.0
	_recover_left = 0.0
	_want_jump_cancel = false
	_consumed_jump = false
	_force_crouch = false
	_block_sprint = false
	_stand_until_crouch_up = false
	_cancel_hold = 0.0
	camera_drop = 0.0
	camera_roll = 0.0
	fov_dip = 0.0
	pose_kind = ""
	pose_weight = 0.0
	low_stance = false
	slide_surface = "dirt"
	_set_capsule(STAND_HEIGHT)
	_apply_pose()
	_restore_fov()


func busy() -> bool:
	return state != Move.NONE


func blocks_sprint() -> bool:
	return _block_sprint or state in [Move.SLIDE, Move.DIVE_AIR, Move.DIVE_SKID, Move.DIVE_RECOVER, Move.VAULT, Move.MANTLE]


func wants_crouch() -> bool:
	return _force_crouch or low_stance


func consumed_jump() -> bool:
	return _consumed_jump


func filter_crouch(delta: float, crouch_held: bool, sprinting: bool, locked: bool) -> bool:
	## While sprinting, a tap is a slide and a short hold is a dive. Ordinary crouch
	## stays on the same key when the player is not sprinting.
	if locked or body == null:
		_pending_sprint_crouch = false
		_crouch_was = crouch_held
		return crouch_held
	if _stand_until_crouch_up:
		# A cancel stands the player. Holding crouch after a short beat is ordinary crouch,
		# so the key never sticks them upright.
		if not crouch_held or _cancel_hold <= 0.0:
			_stand_until_crouch_up = false
		else:
			_crouch_was = crouch_held
			return false
	if state == Move.SLIDE:
		if crouch_held and not _crouch_was and _slide_age >= SLIDE_CANCEL_LOCK:
			_cancel_slide(false)
		_crouch_was = crouch_held
		return crouch_held and state != Move.SLIDE
	if state != Move.NONE:
		# Crouch pressed in the middle of a vault is a slide out of it.
		if state == Move.VAULT and parkour.last_over and crouch_held and not _crouch_was:
			_slide_after_vault = true
		_crouch_was = crouch_held
		return crouch_held or wants_crouch()
	var tapped := crouch_held and not _crouch_was
	_crouch_was = crouch_held
	if _pending_sprint_crouch:
		_crouch_held_s += delta
		if crouch_held and _crouch_held_s >= DIVE_HOLD and _can_dive():
			_pending_sprint_crouch = false
			_start_dive()
			return false
		if not crouch_held:
			_pending_sprint_crouch = false
			if _crouch_held_s < DIVE_HOLD and _can_slide():
				_start_slide()
				return false
			return false
		return false
	if tapped and sprinting and body.is_on_floor() and _planar_speed() >= SLIDE_MIN_SPEED:
		_pending_sprint_crouch = true
		_crouch_held_s = 0.0
		return false
	return crouch_held


func before_move(delta: float, up: Vector3, forward: Vector3, wish: Vector3, locked: bool) -> Dictionary:
	_consumed_jump = false
	_want_jump_cancel = false
	if body == null:
		return {}
	if locked:
		if state != Move.NONE:
			reset()
		return {}
	_recover_left = maxf(_recover_left - delta, 0.0)
	_cancel_hold = maxf(_cancel_hold - delta, 0.0)
	_block_sprint = _recover_left > 0.0 or state in [Move.DIVE_AIR, Move.DIVE_SKID, Move.VAULT, Move.MANTLE] \
			or (state == Move.DIVE_RECOVER and not _dive_recover_can_sprint())
	if state == Move.NONE and not locked:
		_try_dive_key(forward)
		_try_climb(up, forward, wish)
	if state == Move.SLIDE and Input.is_action_just_pressed("jump") and not _jump_blocked():
		_cancel_slide(true)
		_want_jump_cancel = true
		_consumed_jump = true
	var handled := {}
	match state:
		Move.SLIDE:
			handled = _tick_slide(delta, up, wish)
		Move.DIVE_AIR:
			handled = _tick_dive_air(delta, up)
		Move.DIVE_SKID:
			handled = _tick_dive_skid(delta, up, wish)
		Move.DIVE_RECOVER:
			handled = _tick_dive_skid(delta, up, wish)
		Move.VAULT, Move.MANTLE:
			handled = _tick_climb(delta)
		_:
			_ease_camera(delta, 0.0, 0.0)
			_ease_fov(delta, 0.0)
			if not _stealth_holds_capsule():
				_set_capsule_toward(STAND_HEIGHT, delta, 16.0 * SkillTrees.modifier("slide_recovery_mult"))
			low_stance = false
			_force_crouch = false
			if _stealth_prone():
				pose_kind = "prone"
				pose_weight = 1.0
			else:
				pose_kind = ""
				pose_weight = move_toward(pose_weight, 0.0, delta / 0.12)
				if pose_weight <= 0.001:
					pose_weight = 0.0
	_apply_pose()
	return handled


func after_move(delta: float, up: Vector3) -> void:
	if body == null:
		return
	if _slide_after_vault and state != Move.VAULT:
		_slide_after_vault = false
		_start_slide()
	if state == Move.DIVE_AIR and body.is_on_floor():
		_land_dive(up)
	elif state == Move.SLIDE:
		if not body.is_on_floor() and _slide_age > 0.12:
			_end_slide(false)
		elif body.is_on_wall() and _planar_speed() < 1.4:
			_end_slide(false)
	_update_dust(delta)
	if body.camera_rig and body.camera_rig.has_method("set_move_tech"):
		body.camera_rig.set_move_tech(camera_drop, camera_roll)


func _process(_delta: float) -> void:
	_apply_fov()


func jump_cancel_wanted() -> bool:
	return _want_jump_cancel


func probe_ledge(up: Vector3, forward: Vector3, reach := Parkour.REACH) -> Dictionary:
	return parkour.probe(up, forward, 0.0, false, reach)


func climbing() -> bool:
	return state in [Move.VAULT, Move.MANTLE]


## Take hold of a ledge that `probe_ledge` found.
func begin_climb(ledge: Dictionary) -> void:
	_start_climb(ledge)


func debug_start_slide() -> void:
	_start_slide()


func debug_start_dive() -> void:
	_start_dive()


func debug_cancel_slide(jumped: bool) -> void:
	_cancel_slide(jumped)


func state_name() -> String:
	match state:
		Move.SLIDE:
			return "slide"
		Move.DIVE_AIR:
			return "dive_air"
		Move.DIVE_SKID:
			return "dive_skid"
		Move.DIVE_RECOVER:
			return "dive_recover"
		Move.VAULT:
			return "vault"
		Move.MANTLE:
			return "mantle"
		_:
			return "none"


func capsule_height() -> float:
	return _capsule.height if _capsule else STAND_HEIGHT


func _find_shape() -> CollisionShape3D:
	if body == null:
		return null
	for child in body.get_children():
		if child is CollisionShape3D:
			return child
	return null


func _ensure_dive_action() -> void:
	if InputMap.has_action("dive"):
		return
	InputMap.add_action("dive")
	var alt := InputEventKey.new()
	alt.physical_keycode = KEY_ALT
	InputMap.action_add_event("dive", alt)


func _jump_blocked() -> bool:
	if body.get("chat_controls_locked") == true:
		return true
	if body.has_method("_fixed_practice_stance") and body._fixed_practice_stance():
		return true
	return body.get("_modal_held_actions") is Array and body._modal_held_actions.has(&"jump")


func _controls_locked() -> bool:
	return body.get("chat_controls_locked") == true or body.get("match_controls_locked") == true \
			or body.get("dying") == true or body.get("overlay_locked") == true


func _planar_speed() -> float:
	var up: Vector3 = body.up_direction
	return body.velocity.slide(up).length()


func _can_slide() -> bool:
	return state == Move.NONE and body.is_on_floor() and _planar_speed() >= SLIDE_MIN_SPEED \
			and _recover_left <= 0.0 and not _controls_locked()


func _can_dive() -> bool:
	return state == Move.NONE and body.is_on_floor() and _planar_speed() >= SLIDE_MIN_SPEED \
			and _recover_left <= 0.0 and not _controls_locked()


func _try_dive_key(forward: Vector3) -> void:
	if not InputMap.has_action("dive"):
		return
	if not Input.is_action_just_pressed("dive"):
		return
	if body.get("net_sprinting") == true or _planar_speed() >= SLIDE_MIN_SPEED:
		if _can_dive() and forward.length_squared() > 0.01:
			_start_dive()


func _try_climb(up: Vector3, forward: Vector3, wish: Vector3) -> void:
	var jump := Input.is_action_just_pressed("jump") and not _jump_blocked()
	var airborne := not body.is_on_floor()
	if not jump and not airborne:
		if auto_vault and body.get("net_sprinting") == true and wish.length() > 0.6 and _planar_speed() >= Parkour.RUNNING:
			var low := parkour.probe(up, wish, _planar_speed(), true)
			if not low.is_empty():
				_start_climb(low)
		return
	if wish.length() < 0.12 and not jump:
		return
	var facing := forward
	if wish.length() > 0.12:
		facing = wish.normalized()
	else:
		facing = (-body.global_basis.z).slide(up)
	if facing.length_squared() < 0.01:
		facing = forward
	var ledge := parkour.probe(up, facing, _planar_speed())
	if ledge.is_empty():
		return
	_start_climb(ledge)
	_consumed_jump = jump


func _start_slide() -> void:
	if body == null or not _can_slide():
		return
	var up: Vector3 = body.up_direction
	var planar: Vector3 = body.velocity.slide(up)
	if planar.length() < SLIDE_MIN_SPEED:
		return
	state = Move.SLIDE
	_slide_age = 0.0
	_slide_dir = planar.normalized()
	low_stance = true
	_force_crouch = false
	_set_capsule(SLIDE_HEIGHT)
	_read_slide_surface()
	_burst_dust(10, 0.55)
	_play("slide")


func _cancel_slide(jumped: bool) -> void:
	if state != Move.SLIDE:
		return
	var up: Vector3 = body.up_direction
	var planar: Vector3 = body.velocity.slide(up)
	var cap: float = float(body.TAC_SPRINT_SPEED) if body.get("tactical") == true else float(body.SPRINT_SPEED)
	if planar.length() > cap:
		planar = planar.limit_length(cap)
	var radial: float = body.velocity.dot(up)
	if jumped and body.is_on_floor() and _can_stand():
		radial = float(body.JUMP_VELOCITY)
		if body.has_method("_clear_landing"):
			pass
		WorldSfx.play_jump(body.global_position)
	body.velocity = planar + up * radial
	state = Move.NONE
	low_stance = false
	_force_crouch = false
	_pending_sprint_crouch = false
	_stand_until_crouch_up = not jumped
	_cancel_hold = 0.10 if not jumped else 0.0
	if _can_stand():
		_set_capsule(STAND_HEIGHT)
	# Leave the dip in place so the camera and FOV rise with the body.
	pose_kind = ""
	pose_weight = 0.0
	_apply_pose()


func _end_slide(keep_crouch: bool) -> void:
	if state != Move.SLIDE:
		return
	state = Move.NONE
	low_stance = keep_crouch
	_force_crouch = keep_crouch
	pose_kind = ""
	pose_weight = 0.0
	if keep_crouch:
		_set_capsule(SLIDE_HEIGHT)
		if body.stealth and body.stealth.has_method("try_crouch"):
			body.stealth.try_crouch()
	elif _can_stand():
		_set_capsule(STAND_HEIGHT)
	else:
		_set_capsule(SLIDE_HEIGHT)
		if body.stealth and body.stealth.has_method("try_crouch"):
			body.stealth.try_crouch()
	_apply_pose()


func _tick_slide(delta: float, up: Vector3, wish: Vector3) -> Dictionary:
	_slide_age += delta
	var planar: Vector3 = body.velocity.slide(up)
	var speed := planar.length()
	if speed > 0.2:
		_slide_dir = planar.normalized()
	var floor_n: Vector3 = body.get_floor_normal() if body.is_on_floor() else up
	var gravity: float = float(body.GRAVITY)
	var slope: Vector3 = (-up * gravity).slide(floor_n)
	planar += slope.slide(up) * delta
	var downhill: float = slope.slide(up).dot(_slide_dir)
	var friction: float = speed / SLIDE_TIME_FLAT
	if downhill > 0.35:
		friction *= 0.42
	elif downhill < -0.35:
		friction *= 1.85
	if wish.length() > 0.15:
		var steer := wish.slide(up)
		if steer.length_squared() > 0.01:
			planar = planar.lerp(steer.normalized() * planar.length(), 1.0 - exp(-3.4 * delta))
	planar = planar.move_toward(Vector3.ZERO, friction * delta)
	var radial: float = body.velocity.dot(up)
	if not body.is_on_floor():
		radial -= gravity * delta
	else:
		radial = minf(radial, 0.0)
	_set_capsule_toward(SLIDE_HEIGHT, delta, 20.0)
	_ease_camera(delta, EYE_HEIGHT * (1.0 - SLIDE_EYE), SLIDE_ROLL)
	_ease_fov(delta, SLIDE_FOV_DIP)
	_read_slide_surface()
	low_stance = true
	pose_kind = "slide"
	pose_weight = move_toward(pose_weight, 1.0, delta / 0.07)
	if _slide_age >= 0.18 and (planar.length() <= SLIDE_END_SPEED or _slide_age >= SLIDE_TIME_MAX + 0.35):
		var held := Input.is_action_pressed("crouch")
		_end_slide(held)
		if held:
			planar = planar.limit_length(float(body.CROUCH_SPEED))
	return {"override": true, "tangent": planar, "radial": radial, "crouching": true, "sprinting": false}


func _start_dive() -> void:
	if body == null or not _can_dive():
		return
	var up: Vector3 = body.up_direction
	var planar: Vector3 = body.velocity.slide(up)
	var dir := planar.normalized() if planar.length() > 0.4 else (-body.global_basis.z).slide(up).normalized()
	var launch: float = maxf(planar.length(), float(body.SPRINT_SPEED) * 0.94)
	body.velocity = dir * launch + up * DIVE_UP
	state = Move.DIVE_AIR
	_dive_age = 0.0
	low_stance = true
	_set_capsule(DIVE_HEIGHT)
	_read_slide_surface()
	_burst_dust(6, 0.35)
	_play("dive")
	pose_kind = "dive"
	pose_weight = 0.0


func _tick_dive_air(delta: float, up: Vector3) -> Dictionary:
	_dive_age += delta
	var planar: Vector3 = body.velocity.slide(up)
	planar = planar.limit_length(float(body.TAC_SPRINT_SPEED))
	var radial: float = body.velocity.dot(up) - float(body.GRAVITY) * DIVE_GRAVITY * delta
	_set_capsule_toward(DIVE_HEIGHT, delta, 11.0)
	_ease_camera(delta, EYE_HEIGHT * (1.0 - DIVE_EYE), 0.0)
	_ease_fov(delta, DIVE_FOV_DIP)
	low_stance = true
	pose_kind = "dive"
	pose_weight = move_toward(pose_weight, 1.0, delta / DIVE_POSE_IN)
	if _dive_age > 1.35:
		_land_dive(up)
	return {"override": true, "tangent": planar, "radial": radial, "crouching": true, "sprinting": false}


func _land_dive(up: Vector3) -> void:
	if state != Move.DIVE_AIR:
		return
	state = Move.DIVE_SKID
	_dive_age = 0.0
	var planar: Vector3 = body.velocity.slide(up)
	body.velocity = planar.limit_length(float(body.SPRINT_SPEED))
	_burst_dust(16, 0.85)
	_play("thud")
	if body.camera_rig and body.camera_rig.has_method("land"):
		body.camera_rig.land(0.85, false)
	if body.camera_rig and body.camera_rig.has_method("add_shake"):
		body.camera_rig.add_shake(0.028, 0.016, 10.0)


func _tick_dive_skid(delta: float, up: Vector3, wish: Vector3) -> Dictionary:
	_dive_age += delta
	var planar: Vector3 = body.velocity.slide(up)
	planar = planar.move_toward(Vector3.ZERO, (float(body.SPRINT_SPEED) / DIVE_SKID) * delta)
	var radial: float = 0.0 if body.is_on_floor() else body.velocity.dot(up) - float(body.GRAVITY) * delta
	_set_capsule_toward(DIVE_HEIGHT, delta, 12.0)
	_ease_camera(delta, EYE_HEIGHT * (1.0 - DIVE_EYE), 0.0)
	_ease_fov(delta, DIVE_FOV_DIP * 0.55)
	low_stance = true
	pose_kind = "prone"
	pose_weight = 1.0
	if _dive_age >= DIVE_SKID:
		_enter_prone_from_dive()
	return {"override": true, "tangent": planar, "radial": radial, "crouching": true, "sprinting": false}


func _enter_prone_from_dive() -> void:
	state = Move.NONE
	_recover_left = 0.0
	_block_sprint = false
	low_stance = false
	_force_crouch = false
	pose_kind = "prone"
	pose_weight = 1.0
	_set_capsule(DIVE_HEIGHT)
	if body and body.stealth and body.stealth.has_method("enter_prone"):
		body.stealth.enter_prone()
	_apply_pose()


func _tick_dive_recover(delta: float, up: Vector3, wish: Vector3) -> Dictionary:
	_dive_age += delta
	var held := Input.is_action_pressed("crouch")
	var moving := wish.length() > 0.18
	var sprinting := moving and not held and Input.is_action_pressed("sprint") and _dive_recover_can_sprint()
	var planar: Vector3 = body.velocity.slide(up)
	var speed: float = body.CROUCH_SPEED if held else (body.SPRINT_SPEED if sprinting else body.WALK_SPEED)
	var target := wish * speed
	planar = planar.move_toward(target, float(body.ACCEL) * delta)
	var radial: float = 0.0 if body.is_on_floor() else body.velocity.dot(up) - float(body.GRAVITY) * delta
	if held:
		_set_capsule_toward(SLIDE_HEIGHT, delta, 14.0)
		_ease_camera(delta, 0.30, 0.0)
		_ease_fov(delta, 0.6)
		low_stance = true
		_force_crouch = true
	else:
		if _can_stand():
			_set_capsule_toward(STAND_HEIGHT, delta, 12.0 * SkillTrees.modifier("slide_recovery_mult"))
		_ease_camera(delta, 0.0, 0.0)
		_ease_fov(delta, 0.0)
		low_stance = false
		_force_crouch = false
	# Up off the belly into a crouch or a stand, never by way of the slide's kicked-out legs.
	pose_kind = "prone"
	var recover_for := DIVE_RECOVER_MOVE if moving or held else DIVE_RECOVER
	pose_weight = move_toward(pose_weight, 0.0, delta / recover_for)
	if _dive_age >= recover_for or (sprinting and _dive_age >= 0.08 and pose_weight < 0.35):
		state = Move.NONE
		_recover_left = 0.0
		_block_sprint = false
		if not held and _can_stand():
			_set_capsule(STAND_HEIGHT)
	return {"override": true, "tangent": planar, "radial": radial, "crouching": held, "sprinting": sprinting}


func _start_climb(ledge: Dictionary) -> void:
	state = Move.VAULT if String(ledge["kind"]) == "vault" else Move.MANTLE
	parkour.begin(ledge, body.up_direction)
	_consumed_jump = true
	_slide_after_vault = false
	pose_kind = "mantle" if state == Move.MANTLE else "vault"
	pose_weight = 0.0
	low_stance = false
	_set_capsule(STAND_HEIGHT)


func _tick_climb(delta: float) -> Dictionary:
	var up: Vector3 = body.up_direction
	var velocity := parkour.advance(delta)
	_ease_camera(delta, parkour.camera_drop, parkour.camera_roll)
	_ease_fov(delta, 0.0)
	pose_kind = "mantle" if state == Move.MANTLE else "vault"
	# In from the stride, and out of it again to stand on the top.
	pose_weight = move_toward(pose_weight, 1.0, delta / CLIMB_POSE_IN)
	if not parkour.last_over:
		pose_weight = minf(pose_weight, 1.0 - smoothstep(0.78, 1.0, parkour.progress()))
	if not parkour.active:
		state = Move.NONE
		_block_sprint = false
		pose_kind = ""
		pose_weight = 0.0
	return {"override": true, "tangent": velocity.slide(up), "radial": velocity.dot(up), "crouching": false, "sprinting": false, "skip_slide": true}


func _stealth_holds_capsule() -> bool:
	if body == null:
		return false
	var pose: Variant = body.get("stealth")
	return pose != null and pose.has_method("holds_capsule") and bool(pose.holds_capsule())


func _can_stand() -> bool:
	return Clearance.can_rise(body, STAND_HEIGHT)


func _stealth_prone() -> bool:
	if body == null:
		return false
	var pose: Variant = body.get("stealth")
	return pose != null and pose.has_method("is_prone") and bool(pose.is_prone())


func _set_capsule(height: float) -> void:
	if _capsule == null or _shape == null:
		return
	height = maxf(height, STAND_RADIUS * 2.0 + 0.02)
	_capsule.height = height
	_shape.position = body.up_direction * (height * 0.5) if body else Vector3(0.0, height * 0.5, 0.0)


func _set_capsule_toward(height: float, delta: float, rate: float) -> void:
	if _capsule == null:
		return
	_set_capsule(lerpf(_capsule.height, height, 1.0 - exp(-rate * delta)))


func _dive_recover_can_sprint() -> bool:
	if state != Move.DIVE_RECOVER or body == null:
		return false
	if Input.is_action_pressed("crouch"):
		return false
	return Input.is_action_pressed("sprint") and Input.get_vector("move_left", "move_right", "move_forward", "move_back").length() > 0.15 \
			and _dive_age >= 0.05


func _ease_camera(delta: float, drop: float, roll: float) -> void:
	if delta <= 0.0:
		camera_drop = drop
		camera_roll = roll
		return
	var drop_rate := CAMERA_DIP_IN if drop > camera_drop else CAMERA_RISE
	camera_drop = lerpf(camera_drop, drop, 1.0 - exp(-drop_rate * delta))
	camera_roll = lerpf(camera_roll, roll, 1.0 - exp(-14.0 * delta))


func _ease_fov(delta: float, dip: float) -> void:
	if delta <= 0.0:
		fov_dip = dip
		return
	var rate := FOV_IN if dip > fov_dip else FOV_OUT
	fov_dip = lerpf(fov_dip, dip, 1.0 - exp(-rate * delta))


func _camera_node() -> Camera3D:
	if body == null or body.camera_rig == null:
		return null
	var cam: Variant = body.camera_rig.get("camera")
	return cam as Camera3D if cam is Camera3D else null


func _apply_fov() -> void:
	var cam := _camera_node()
	if cam == null:
		return
	# The orbit camera writes the framed FOV first. This only dips it for the slide.
	if fov_dip <= 0.02:
		_fov_applied = 0.0
		return
	if body.has_method("is_aiming") and body.is_aiming():
		_fov_applied = 0.0
		return
	_fov_applied = fov_dip
	cam.fov = clampf(cam.fov - fov_dip, 5.0, 130.0)


func _restore_fov() -> void:
	_fov_applied = 0.0


func _read_slide_surface() -> void:
	if body == null:
		return
	var up: Vector3 = body.up_direction
	var space := body.get_world_3d().direct_space_state
	var from := body.global_position + up * 0.35
	var to := body.global_position - up * 0.45
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	query.exclude = [body.get_rid()]
	var hit := space.intersect_ray(query)
	var collider: Object = hit.get("collider") if not hit.is_empty() else null
	var normal: Vector3 = hit.get("normal", up) if not hit.is_empty() else up
	slide_surface = Surface.read(collider, normal, up)
	_tint_dust()


func _tint_dust() -> void:
	if _dust_mat == null:
		return
	_dust_mat.albedo_color = DUST_TINT.get(slide_surface, DUST_TINT["dirt"])


func _apply_pose() -> void:
	if body == null or body.humanoid == null:
		return
	if body.humanoid.has_method("set_move_tech_pose"):
		body.humanoid.set_move_tech_pose(pose_kind, pose_weight)
		if climbing():
			body.humanoid.set_move_tech_phase(parkour.progress())


func _build_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.name = "MoveDust"
	_dust.emitting = false
	_dust.one_shot = true
	_dust.amount = 18
	_dust.lifetime = DUST_LIFE
	_dust.explosiveness = 0.92
	_dust.direction = Vector3(0, 1, 0)
	_dust.spread = 48.0
	_dust.initial_velocity_min = 0.6
	_dust.initial_velocity_max = 1.8
	_dust.gravity = Vector3(0, -2.4, 0)
	_dust.scale_amount_min = 0.05
	_dust.scale_amount_max = 0.12
	var mesh := SphereMesh.new()
	mesh.radius = 0.045
	mesh.height = 0.09
	_dust.mesh = mesh
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.albedo_color = DUST_TINT["dirt"]
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust.material_override = _dust_mat
	add_child(_dust)


func _burst_dust(amount: int, energy: float) -> void:
	if _dust == null or body == null:
		return
	_tint_dust()
	_dust.amount = amount
	_dust.initial_velocity_max = 1.2 + energy
	_dust.spread = 36.0 if slide_surface in ["concrete", "metal"] else 52.0
	_dust.global_position = body.global_position + body.up_direction * 0.08
	_dust.restart()
	_dust.emitting = true


func _update_dust(_delta: float) -> void:
	if _dust and body and state in [Move.SLIDE, Move.DIVE_SKID] and _planar_speed() > 2.4:
		if state == Move.SLIDE:
			_read_slide_surface()
		if not _dust.emitting:
			_burst_dust(8, 0.4)


func _build_audio() -> void:
	_voice = AudioStreamPlayer3D.new()
	_voice.max_distance = 28.0
	_voice.unit_size = 6.0
	add_child(_voice)
	_streams["slide"] = _pcm_scuff(0.28, 0.55)
	_streams["dive"] = _pcm_whoosh(0.16)
	_streams["thud"] = _pcm_thud(0.22)


func _play(kind: String) -> void:
	if _voice == null or not _streams.has(kind):
		return
	_voice.stream = _streams[kind]
	_voice.pitch_scale = randf_range(0.94, 1.06)
	_voice.play()


func _pcm_scuff(seconds: float, grit: float) -> AudioStreamWAV:
	return _pcm(seconds, func(t: float, n: int) -> float:
		var env := (1.0 - t) * (0.35 + 0.65 * sin(t * PI))
		var noise := (randf() * 2.0 - 1.0) * grit
		var scrape := sin(TAU * (180.0 + 90.0 * t) * t) * 0.18
		return (noise + scrape) * env * 0.55
	)


func _pcm_whoosh(seconds: float) -> AudioStreamWAV:
	return _pcm(seconds, func(t: float, _n: int) -> float:
		var env := sin(t * PI)
		return ((randf() * 2.0 - 1.0) * 0.22 + sin(TAU * 140.0 * t) * 0.08) * env
	)


func _pcm_thud(seconds: float) -> AudioStreamWAV:
	return _pcm(seconds, func(t: float, _n: int) -> float:
		var env := exp(-t * 14.0)
		var body_hit := sin(TAU * 62.0 * t) * 0.72
		var slap := (randf() * 2.0 - 1.0) * 0.28 * exp(-t * 28.0)
		return (body_hit + slap) * env
	)


func _pcm(seconds: float, sample: Callable) -> AudioStreamWAV:
	var rate := 22050
	var frames := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		var t := float(i) / float(rate)
		var v := clampf(float(sample.call(t, i)), -1.0, 1.0)
		var s := int(v * 32767.0)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream
