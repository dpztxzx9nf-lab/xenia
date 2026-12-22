extends Node3D

# Shared gameplay camera. Both views stay upright relative to the planet surface.

const DISTANCE := 1.52
const AIM_DISTANCE := 2.32
const HEIGHT := 1.56
const SHOULDER := 0.66
const AIM_SHOULDER := 1.58
const AIM_PIVOT_DROP := 0.27
const LAG := 18.0
const AIM_LAG := 10.0
const FRAMING_RESPONSE := 24.0
const CROUCH_DROP := 0.30
const LANDING_SETTLE := 0.27
const NORMAL_FOV := 80.0
const AIM_FOV := 76.0
const TAC_SPRINT_FOV := 86.0
const MOUSE_SENSITIVITY := 0.0025
const PAD_LOOK_RADIANS_PER_SECOND := 220.0 * PI / 180.0
const PAD_STANDARD_POWER := 1.65
const LOOK_LIMIT := 85.0 * PI / 180.0
const REST_PITCH := -0.08
const REST_ORBIT := 0.18
# Limit the camera's position around the player, not the view direction.
const MIN_ORBIT := -0.42
const MAX_ORBIT := 0.72
const MIN_CAMERA_CLEARANCE := 0.32
const WORLD_COLLISION_MASK := 1
const CAMERA_CLEARANCE_RADIUS := 0.18
const CAMERA_RETURN_SPEED := 14.0
const EYE_HEIGHT := 1.65
const FirstPersonPreview = preload("res://scripts/first_person_preview.gd")
const FIRST_PERSON_AIM_FOV_OFFSET := -14.0
const FIRST_PERSON_SPRINT_FOV_OFFSET := 3.0

var target: CharacterBody3D
var first_person := false
var _default_near := 0.05
var _is_crouching := false
var _is_aiming := false
var _is_tactical := false
var _view_preview: Node3D
var yaw := 0.0
var pitch := REST_PITCH
var _follow := Vector3.ZERO
var _up := Vector3.UP
var _heading := Vector3.FORWARD
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _recoil_recover := 7.0
var _shake_pitch := 0.0
var _shake_yaw := 0.0
var _shake_recover := 7.0
var _shoulder_side := 1.0
var _aim_blend := 0.0
var _framing := Vector2(0.0, NORMAL_FOV)
var _framing_goal := Vector2(0.0, NORMAL_FOV)
var _framing_velocity := Vector2.ZERO
var _landing_age := LANDING_SETTLE
var _landing_amplitude := 0.0
var _landing_drop := 0.0
var _distance := DISTANCE
var _shoulder := SHOULDER
var _camera_reach := 1.0
var _collision_probe := SphereShape3D.new()
var _collision_query := PhysicsShapeQueryParameters3D.new()
var _pad_armed := false
var _pad_window_focused := true

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_pad_window_focused = get_window().has_focus()
	get_window().focus_entered.connect(_on_pad_focus_entered)
	get_window().focus_exited.connect(_on_pad_focus_exited)
	Input.joy_connection_changed.connect(_on_pad_connection_changed)
	_default_near = camera.near
	first_person = Boot.camera_first_person
	_update_player_visibility()
	var starting_fov := float(Settings.get_value("fov_first" if first_person else "fov_third"))
	camera.fov = starting_fov
	_framing.y = starting_fov
	_framing_goal.y = starting_fov
	_shoulder_side = -1.0 if Boot.camera_left_shoulder else 1.0
	_shoulder = SHOULDER * _shoulder_side
	_collision_probe.radius = CAMERA_CLEARANCE_RADIUS
	_collision_query.shape = _collision_probe
	_collision_query.collision_mask = WORLD_COLLISION_MASK
	if target:
		_follow = target.global_position
		_up = Boot.surface_up(_follow)
		_heading = _default_heading(_up)
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	if Boot.map_open or (target and target.get("chat_controls_locked")):
		return
	if target and not event.is_echo() \
			and (event.is_action_pressed("toggle_camera_view") or event.is_action_pressed("swap_camera_shoulder")):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not target.get("match_controls_locked"):
			if event.is_action_pressed("toggle_camera_view"):
				set_first_person(not first_person)
			else:
				Boot.toggle_camera_shoulder()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: Vector2 = event.screen_relative
		var sensitivity := MOUSE_SENSITIVITY * float(Settings.get_value("look_sens"))
		if target and target.has_method("is_aiming") and target.is_aiming():
			sensitivity *= float(Settings.get_value("aim_sens"))
		var vertical := -1.0 if bool(Settings.get_value("invert_y")) else 1.0
		yaw = wrapf(yaw - motion.x * sensitivity, -PI, PI)
		pitch = clampf(pitch - motion.y * sensitivity * vertical, -LOOK_LIMIT, LOOK_LIMIT)
		if target:
			target.look_yaw = yaw
			_apply_look((Basis(_up, yaw) * _heading).normalized())
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _on_pad_focus_entered() -> void:
	_pad_window_focused = true
	_pad_armed = false


func _on_pad_focus_exited() -> void:
	_pad_window_focused = false
	_pad_armed = false


func _on_pad_connection_changed(_device: int, _connected: bool) -> void:
	_pad_armed = false


func _read_look_stick() -> Vector2:
	# Use raw action strengths so this radial deadzone is the only one applied.
	return Vector2(
		Input.get_action_raw_strength("pad_look_right") - Input.get_action_raw_strength("pad_look_left"),
		Input.get_action_raw_strength("pad_look_down") - Input.get_action_raw_strength("pad_look_up")
	)


func _adjust_look_stick(raw: Vector2, inner: float, outer: float, standard: bool) -> Vector2:
	var magnitude := raw.length()
	if magnitude <= inner or is_zero_approx(magnitude):
		return Vector2.ZERO
	var scaled := clampf((magnitude - inner) / maxf(0.01, outer - inner), 0.0, 1.0)
	if standard:
		scaled = pow(scaled, PAD_STANDARD_POWER)
	return raw * (scaled / magnitude)


func _pad_look_step(delta: float) -> void:
	if not _pad_window_focused or Boot.map_open or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED \
			or target.get("chat_controls_locked") or target.get("match_controls_locked"):
		_pad_armed = false
		return
	var inner := clampf(float(Settings.get_value("pad_deadzone_min")), 0.0, 0.95)
	var outer := clampf(float(Settings.get_value("pad_deadzone_max")), inner + 0.01, 1.0)
	var raw := _read_look_stick()
	if not _pad_armed:
		# A held stick in a modal or after a device/focus change must not jump the view.
		_pad_armed = raw.length() <= inner
		return
	var direction := _adjust_look_stick(raw, inner, outer, str(Settings.get_value("pad_curve")) == "Standard")
	if direction.is_zero_approx():
		return
	var speed := PAD_LOOK_RADIANS_PER_SECOND * delta
	if target.has_method("is_aiming") and target.is_aiming():
		speed *= float(Settings.get_value("pad_aim"))
	var horizontal := float(Settings.get_value("pad_horizontal"))
	var vertical := float(Settings.get_value("pad_vertical"))
	if bool(Settings.get_value("pad_invert_y")):
		vertical = -vertical
	yaw = wrapf(yaw - direction.x * speed * horizontal, -PI, PI)
	pitch = clampf(pitch - direction.y * speed * vertical, -LOOK_LIMIT, LOOK_LIMIT)
	target.look_yaw = yaw
	_apply_look((Basis(_up, yaw) * _heading).normalized())


func add_recoil(pitch_kick: float, yaw_kick: float, recover: float) -> void:
	_recoil_pitch += pitch_kick
	_recoil_yaw += yaw_kick
	_recoil_recover = recover


func add_shake(pitch_amount: float, yaw_amount: float, recover: float) -> void:
	_shake_pitch += pitch_amount
	_shake_yaw += yaw_amount
	_shake_recover = recover


## Where a point on the gun appears in first person. Otherwise gives back the fallback.
func view_gun_point(point: Vector3, fallback: Vector3) -> Vector3:
	if not first_person or not is_instance_valid(_view_preview):
		return fallback
	return _view_preview.gun_point(point)


func is_first_person_sight_active() -> bool:
	return first_person and is_instance_valid(_view_preview) and _view_preview.is_sight_picture_active()


func set_first_person(enabled: bool) -> void:
	if first_person == enabled:
		return
	first_person = enabled
	Boot.camera_first_person = enabled
	_update_player_visibility()
	set_framing(_is_crouching, _is_aiming, _is_tactical)
	_framing = _framing_goal
	_framing_velocity = Vector2.ZERO
	camera.fov = _framing.y
	# Preserve look input and use the next physics frame's obstruction sweep
	# before restoring third-person distance.
	_camera_reach = 0.0
	_apply()


func _update_player_visibility() -> void:
	camera.near = 0.045 if first_person else _default_near
	if first_person and not _view_preview:
		_view_preview = FirstPersonPreview.new()
		camera.add_child(_view_preview)
	if _view_preview:
		_view_preview.visible = first_person
	if target:
		var avatar := target.get("humanoid") as Node3D
		if avatar:
			avatar.visible = not first_person


func set_framing(crouching: bool, aiming: bool, tactical_sprint: bool) -> void:
	_is_crouching = crouching
	_is_aiming = aiming
	_is_tactical = tactical_sprint
	var offset := (AIM_FOV if aiming else (TAC_SPRINT_FOV if tactical_sprint else NORMAL_FOV)) - NORMAL_FOV
	if first_person:
		offset = FIRST_PERSON_AIM_FOV_OFFSET if aiming else (FIRST_PERSON_SPRINT_FOV_OFFSET if tactical_sprint else 0.0)
	var fov := clampf(float(Settings.get_value("fov_first" if first_person else "fov_third")) + offset, 40.0, 130.0)
	_framing_goal = Vector2(CROUCH_DROP if crouching else 0.0, fov)


func land(weight: float, aiming: bool) -> void:
	_landing_age = 0.0
	_landing_amplitude = lerpf(0.017, 0.050, weight) * (0.44 if aiming else 1.0)


func clear_landing() -> void:
	_landing_age = LANDING_SETTLE
	_landing_drop = 0.0


func _advance_framing(delta: float) -> void:
	# Critically damped framing keeps its velocity through quick reversals.
	# Aim direction is deliberately not filtered by this transition.
	var offset := _framing - _framing_goal
	var step := (_framing_velocity + FRAMING_RESPONSE * offset) * delta
	var decay := exp(-FRAMING_RESPONSE * delta)
	_framing = _framing_goal + (offset + step) * decay
	_framing_velocity = (_framing_velocity - FRAMING_RESPONSE * step) * decay
	camera.fov = _framing.y
	_landing_age = minf(_landing_age + delta, LANDING_SETTLE)
	_landing_drop = float(Settings.get_value("bob")) * _landing_amplitude * smoothstep(0.0, 0.048, _landing_age) * (1.0 - smoothstep(0.048, LANDING_SETTLE, _landing_age))


func _process(delta: float) -> void:
	if target:
		_pad_look_step(delta)
		if _view_preview and first_person:
			_view_preview.present(target, _is_aiming, _is_tactical, delta)


func _physics_process(delta: float) -> void:
	if target == null:
		return
	var recover := 1.0 - exp(-_recoil_recover * delta)
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, recover)
	_recoil_yaw = lerpf(_recoil_yaw, 0.0, recover)
	var settle_shake := 1.0 - exp(-_shake_recover * delta)
	_shake_pitch = lerpf(_shake_pitch, 0.0, settle_shake)
	_shake_yaw = lerpf(_shake_yaw, 0.0, settle_shake)
	var want := target.global_position
	_follow = _follow.lerp(want, 1.0 - exp(-LAG * delta))
	var want_aim := 1.0 if String(target.get("weapon")) != "" else 0.0
	_aim_blend = lerpf(_aim_blend, want_aim, 1.0 - exp(-AIM_LAG * delta))
	_advance_framing(delta)
	_distance = lerpf(DISTANCE, AIM_DISTANCE, _aim_blend)
	var side := -1.0 if Boot.camera_left_shoulder else 1.0
	_shoulder_side = lerpf(_shoulder_side, side, 1.0 - exp(-FRAMING_RESPONSE * delta))
	_shoulder = lerpf(SHOULDER, AIM_SHOULDER, _aim_blend) * _shoulder_side
	_transport_up(Boot.surface_up(_follow))
	_apply(delta)


func _transport_up(new_up: Vector3) -> void:
	var axis := _up.cross(new_up)
	if axis.length() > 0.0001:
		var angle := _up.angle_to(new_up)
		_heading = Basis(axis.normalized(), angle) * _heading
	_up = new_up
	_heading = _heading - _up * _heading.dot(_up)
	if _heading.length() < 0.001:
		_heading = _default_heading(_up)
	else:
		_heading = _heading.normalized()


func _default_heading(up: Vector3) -> Vector3:
	var heading := Vector3.FORWARD - up * Vector3.FORWARD.dot(up)
	if heading.length() < 0.001:
		heading = Vector3.RIGHT - up * Vector3.RIGHT.dot(up)
	return heading.normalized()


func _apply(delta: float = 0.0) -> void:
	# Settle vertically without changing the look direction or existing collision sweep.
	var pivot_offset := _up * (HEIGHT - _framing.x - AIM_PIVOT_DROP * _aim_blend - _landing_drop)
	var pivot := _follow + pivot_offset
	var heading := (Basis(_up, yaw) * _heading).normalized()
	if first_person and target:
		var current_up := Boot.surface_up(target.global_position)
		global_position = target.global_position + current_up * (EYE_HEIGHT - _framing.x - _landing_drop * 0.6)
		camera.position = Vector3.ZERO
		_apply_look(heading)
		return
	var right := heading.cross(_up).normalized()
	var orbit := clampf(REST_ORBIT + (pitch - REST_PITCH), MIN_ORBIT, MAX_ORBIT)
	var back := Basis(right, orbit) * -heading
	var shoulder := _shoulder
	global_position = pivot
	var desired := pivot + right * shoulder + back * _distance + _up * 0.10
	# Do not let the armed/crouched orbit put the lens under the player's floor.
	var clearance := (desired - target.global_position).dot(_up) if target else (desired - _follow).dot(_up)
	desired += _up * maxf(0.0, MIN_CAMERA_CLEARANCE - clearance)
	if target and delta > 0.0:
		var anchor := target.global_position + pivot_offset
		_collision_query.transform = Transform3D(Basis.IDENTITY, anchor)
		_collision_query.motion = desired - anchor
		_collision_query.exclude = [target.get_rid()]
		var fractions := get_world_3d().direct_space_state.cast_motion(_collision_query)
		var safe_reach := fractions[0] if not fractions.is_empty() else 1.0
		# Pull in immediately; only the unobstructed return is damped.
		_camera_reach = minf(safe_reach, lerpf(_camera_reach, safe_reach, 1.0 - exp(-CAMERA_RETURN_SPEED * delta)))
		desired = anchor.lerp(desired, _camera_reach)
	elif target and _camera_reach < 1.0:
		desired = pivot.lerp(desired, _camera_reach)
	camera.global_position = desired
	_apply_look(heading)


func _apply_look(heading: Vector3) -> void:
	# Preserve shoulder framing without aiming at a fixed point.
	var shake := float(Settings.get_value("shake"))
	var framing_yaw := 0.0 if first_person else atan2(_shoulder - 0.12 * _shoulder_side, 6.5 + _distance)
	var facing := Basis(_up, framing_yaw + _recoil_yaw + _shake_yaw * shake) * heading
	var view_pitch := clampf(pitch + _recoil_pitch + _shake_pitch * shake, -LOOK_LIMIT, LOOK_LIMIT)
	var direction := Basis(facing.cross(_up).normalized(), view_pitch) * facing
	camera.look_at(camera.global_position + direction, _up)
	if target:
		target.cam_forward = heading
