extends Node3D

# Third-person orbit camera. Stays upright relative to the planet surface.

const DISTANCE := 1.52
const AIM_DISTANCE := 2.32
const HEIGHT := 1.56
const SHOULDER := 0.66
const AIM_SHOULDER := 1.58
const AIM_PIVOT_DROP := 0.27
const LAG := 18.0
const AIM_LAG := 10.0
const MOUSE_SENSITIVITY := 0.0025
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

var target: CharacterBody3D
var yaw := 0.0
var pitch := REST_PITCH
var _follow := Vector3.ZERO
var _up := Vector3.UP
var _heading := Vector3.FORWARD
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _recoil_recover := 7.0
var _aim_blend := 0.0
var _stance_drop := 0.0
var _distance := DISTANCE
var _shoulder := SHOULDER
var _camera_reach := 1.0
var _collision_probe := SphereShape3D.new()
var _collision_query := PhysicsShapeQueryParameters3D.new()

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_collision_probe.radius = CAMERA_CLEARANCE_RADIUS
	_collision_query.shape = _collision_probe
	_collision_query.collision_mask = WORLD_COLLISION_MASK
	if target:
		_follow = target.global_position
		_up = Boot.surface_up(_follow)
		_heading = _default_heading(_up)
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	if Boot.map_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: Vector2 = event.screen_relative
		yaw = wrapf(yaw - motion.x * MOUSE_SENSITIVITY, -PI, PI)
		pitch = clampf(pitch - motion.y * MOUSE_SENSITIVITY, -LOOK_LIMIT, LOOK_LIMIT)
		if target:
			target.look_yaw = yaw
			_apply_look((Basis(_up, yaw) * _heading).normalized())
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func add_recoil(pitch_kick: float, yaw_kick: float, recover: float) -> void:
	_recoil_pitch += pitch_kick
	_recoil_yaw += yaw_kick
	_recoil_recover = recover


func _physics_process(delta: float) -> void:
	if target == null:
		return
	var recover := 1.0 - exp(-_recoil_recover * delta)
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, recover)
	_recoil_yaw = lerpf(_recoil_yaw, 0.0, recover)
	var want := target.global_position
	_follow = _follow.lerp(want, 1.0 - exp(-LAG * delta))
	var want_aim := 1.0 if String(target.get("weapon")) != "" else 0.0
	_aim_blend = lerpf(_aim_blend, want_aim, 1.0 - exp(-AIM_LAG * delta))
	var drop := 0.30 if target.get("net_crouching") == true else 0.0
	_stance_drop = lerpf(_stance_drop, drop, 1.0 - exp(-14.0 * delta))
	_distance = lerpf(DISTANCE, AIM_DISTANCE, _aim_blend)
	_shoulder = lerpf(SHOULDER, AIM_SHOULDER, _aim_blend)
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
	var pivot := _follow + _up * (HEIGHT - _stance_drop - AIM_PIVOT_DROP * _aim_blend)
	var heading := (Basis(_up, yaw) * _heading).normalized()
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
		var anchor := target.global_position + _up * (HEIGHT - _stance_drop - AIM_PIVOT_DROP * _aim_blend)
		_collision_query.transform = Transform3D(Basis.IDENTITY, anchor)
		_collision_query.motion = desired - anchor
		_collision_query.exclude = [target.get_rid()]
		var fractions := get_world_3d().direct_space_state.cast_motion(_collision_query)
		var safe_reach := fractions[0] if not fractions.is_empty() else 1.0
		# Pull in immediately; only the unobstructed return is damped.
		_camera_reach = minf(safe_reach, lerpf(_camera_reach, safe_reach, 1.0 - exp(-CAMERA_RETURN_SPEED * delta)))
		desired = anchor.lerp(desired, _camera_reach)
	camera.global_position = desired
	_apply_look(heading)


func _apply_look(heading: Vector3) -> void:
	# Preserve shoulder framing without aiming at a fixed point.
	var facing := Basis(_up, atan2(_shoulder - 0.12, 6.5 + _distance) + _recoil_yaw) * heading
	var view_pitch := clampf(pitch + _recoil_pitch, -LOOK_LIMIT, LOOK_LIMIT)
	var direction := Basis(facing.cross(_up).normalized(), view_pitch) * facing
	camera.look_at(camera.global_position + direction, _up)
	if target:
		target.cam_forward = heading
