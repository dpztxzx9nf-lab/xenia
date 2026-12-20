extends Node3D

# Third-person orbit camera. Stays upright relative to the planet surface.

const DISTANCE := 1.52
const AIM_DISTANCE := 1.26
const HEIGHT := 1.56
const SHOULDER := 0.66
const AIM_SHOULDER := 0.56
# Frame the armed character lower and farther left so they don't mask the sightline.
const AIM_FRAMING_OFFSET := Vector2(0.38, 0.28)
const LAG := 18.0
const AIM_LAG := 10.0
const MIN_PITCH := -0.55
const MAX_PITCH := 0.72

var target: CharacterBody3D
var yaw := 0.0
var pitch := 0.18
var _follow := Vector3.ZERO
var _up := Vector3.UP
var _heading := Vector3.FORWARD
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _recoil_recover := 7.0
var _aim_blend := 0.0
var _distance := DISTANCE
var _shoulder := SHOULDER

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if target:
		_follow = target.global_position
		_up = Boot.surface_up(_follow)
		_heading = _default_heading(_up)
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	if Boot.map_open:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * 0.0025
		pitch = clamp(pitch - event.relative.y * 0.0025, MIN_PITCH, MAX_PITCH)
		if target:
			target.look_yaw = yaw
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
	_distance = lerpf(DISTANCE, AIM_DISTANCE, _aim_blend)
	_shoulder = lerpf(SHOULDER, AIM_SHOULDER, _aim_blend)
	_transport_up(Boot.surface_up(_follow))
	_apply()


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


func _apply() -> void:
	var pivot := _follow + _up * HEIGHT
	var yaw_basis := Basis(_up, yaw + _recoil_yaw)
	var look_fwd := (yaw_basis * _heading).normalized()
	var right := look_fwd.cross(_up).normalized()
	var pitch_basis := Basis(right, pitch + _recoil_pitch)
	var back := pitch_basis * (-look_fwd)
	var cam_up := pitch_basis * _up
	var framing := AIM_FRAMING_OFFSET * _aim_blend
	global_position = pivot
	camera.global_position = pivot + right * (_shoulder + framing.x) + back * _distance + _up * (0.10 + framing.y)
	camera.look_at(pivot + look_fwd * 6.5 + right * 0.12 + _up * 0.08, cam_up)
	if target:
		target.cam_forward = look_fwd
