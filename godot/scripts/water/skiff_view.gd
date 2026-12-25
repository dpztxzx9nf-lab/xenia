extends Node3D
## What the player on this computer sees and presses aboard a skiff: a chase view and the view from
## the seat, and the helm. The skiff makes one, starts it and moves it once a frame.

const VehicleView := preload("res://scripts/vehicles/vehicle_camera.gd")  # For the look speeds and giving the view back.
const REST_PITCH := -0.20
const REST_PITCH_SEAT := -0.06
const BACK := 6.4
const UP := 1.9
const RECENTRE_AFTER := 1.8

var boat: Node3D
var first_person := false

var _camera := Camera3D.new()
var _player: Node3D
var _yaw := 0.0
var _pitch := REST_PITCH
var _untouched := 0.0
var _chase := Vector3.FORWARD
var _reach := 0.4
var _fov := 0.0
var _pad_armed := false
var _sweep := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.top_level = true
	add_child(_camera)
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	_sweep.shape = ball
	_sweep.collision_mask = 1
	set_process_input(false)


func begin(player: Node3D) -> void:
	_player = player
	_yaw = 0.0
	_pitch = _rest_pitch()
	_untouched = 0.0
	_chase = boat.nose()
	_reach = 0.4
	_fov = 0.0
	_pad_armed = false
	var before := get_viewport().get_camera_3d()
	if before and before != _camera:
		_camera.cull_mask = before.cull_mask
		_camera.near = 0.05
		_camera.far = before.far
		_camera.environment = before.environment
		_camera.attributes = before.attributes
	var rig: Variant = player.camera_rig
	if is_instance_valid(rig):
		# The walking camera rests, but keeps its own Escape key.
		rig.set_process(false)
		rig.set_physics_process(false)
		rig.visible = false
		rig._update_avatar_occlusion(false, "")
	_camera.make_current()
	_player.humanoid.visible = not first_person
	set_process_input(true)
	finish_frame(0.0)


func end() -> void:
	set_process_input(false)
	_camera.current = false
	_player = null


static func hand_back(player: Node3D, facing: Vector3) -> void:
	VehicleView.hand_back(player, facing)


func is_live() -> bool:
	return _player != null and _camera.current


func _rest_pitch() -> float:
	return REST_PITCH_SEAT if first_person else REST_PITCH


## No map, chat or menu is in the way.
func controls_free() -> bool:
	if _player == null or Boot.map_open or _player.chat_controls_locked:
		return false
	return DisplayServer.get_name() == "headless" or Input.mouse_mode == Boot.gameplay_mouse_mode()


## [throttle, rudder]. Back is astern. On a controller the triggers work as well.
func read_helm() -> Array:
	var gas := Input.get_axis("move_back", "move_forward")
	for pad in Input.get_connected_joypads():
		var pull := Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT)
		if absf(pull) > 0.05:
			gas = pull
	return [clampf(gas, -1.0, 1.0), Input.get_axis("move_left", "move_right")]


func _input(event: InputEvent) -> void:
	if not controls_free():
		return
	if event is InputEventMouseMotion:
		var motion: Vector2 = event.screen_relative
		var rig: Variant = _player.camera_rig
		if Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN and is_instance_valid(rig) and rig.has_method("_remote_pointer_motion"):
			motion = rig._remote_pointer_motion(event)
		var turn := VehicleView.MOUSE_SENSITIVITY * float(Settings.get_value("look_sens"))
		_look(-motion.x * turn, -motion.y * turn * (-1.0 if bool(Settings.get_value("invert_y")) else 1.0))
	elif event.is_echo() or not event.is_pressed():
		return
	elif event.is_action_pressed("toggle_camera_view"):
		first_person = not first_person
		_yaw = 0.0
		_pitch = _rest_pitch()
		_reach = 0.0
		_player.humanoid.visible = not first_person
	elif (event is InputEventKey and event.physical_keycode == KEY_L) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_DPAD_RIGHT):
		if not boat.following:
			boat.set_lights(not boat.lights_on)
	elif event is InputEventKey and event.physical_keycode == KEY_C:
		boat.swap()
	else:
		return
	get_viewport().set_input_as_handled()


func _look(yaw: float, pitch: float) -> void:
	_yaw = wrapf(_yaw + yaw, -PI, PI)
	_pitch = clampf(_pitch + pitch, -1.2, 0.8)
	_untouched = 0.0


func _look_with_pad(delta: float) -> void:
	var stick := Vector2(
		Input.get_action_raw_strength("pad_look_right") - Input.get_action_raw_strength("pad_look_left"),
		Input.get_action_raw_strength("pad_look_down") - Input.get_action_raw_strength("pad_look_up"))
	var inner := clampf(float(Settings.get_value("pad_deadzone_min")), 0.0, 0.95)
	if not _pad_armed or not controls_free():
		_pad_armed = stick.length() <= inner  # Already held while climbing in, it must not swing the view.
		return
	if stick.length() <= inner:
		return
	stick = stick.normalized() * minf((stick.length() - inner) / (1.0 - inner), 1.0) * VehicleView.PAD_SPEED * 0.7 * delta
	_look(-stick.x * float(Settings.get_value("pad_horizontal")),
		-stick.y * float(Settings.get_value("pad_vertical")) * (-1.0 if bool(Settings.get_value("pad_invert_y")) else 1.0))


func finish_frame(delta: float) -> void:
	if _player == null:
		return
	_look_with_pad(delta)
	_untouched += delta
	var pace: float = boat.top_speed_share()
	var riding: bool = boat.my_seat() != 0
	if _untouched > RECENTRE_AFTER and pace > 0.1 and not riding:
		var back := 1.0 - exp(-delta * 1.7)
		_yaw = lerpf(_yaw, 0.0, back)
		_pitch = lerpf(_pitch, _rest_pitch(), back)
	var wide := clampf(float(Settings.get_value("fov_first" if first_person else "fov_third")) + 8.0 * smoothstep(0.3, 1.0, pace), 5.0, 130.0)
	if riding and _player.is_aiming():
		wide *= 0.72
	_fov = wide if _fov == 0.0 else lerpf(_fov, wide, 1.0 - exp(-delta * 6.0))
	_camera.fov = _fov
	if first_person:
		# The head rides with the boat, but steadier than she does.
		var level := Basis(Vector3.UP, boat.yaw) * Basis(Vector3.RIGHT, boat.pitch * 0.4) * Basis(Vector3.BACK, boat.roll * 0.4)
		var eye: Vector3 = boat.model.global_transform * boat.EYES[boat.my_seat()]
		_camera.global_transform = Transform3D(level * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch), eye)
		return
	var ahead: Vector3 = boat.nose()
	_chase = ahead if _chase.dot(ahead) < -0.98 else _chase.lerp(ahead, 1.0 - exp(-delta * 4.2)).normalized()
	var way := _chase.rotated(Vector3.UP, _yaw)
	var side := way.cross(Vector3.UP).normalized()
	var facing := way.rotated(side, _pitch)
	var pivot: Vector3 = boat.model.global_position + Vector3.UP * UP
	var goal := pivot - facing * BACK * (1.0 + 0.08 * pace)
	# Never under the water.
	goal.y = maxf(goal.y, boat.get_parent().global_position.y + 0.45)
	_sweep.exclude = [boat.get_rid(), _player.get_rid()]
	_sweep.transform = Transform3D(Basis.IDENTITY, pivot)
	_sweep.motion = goal - pivot
	var clear: float = get_world_3d().direct_space_state.cast_motion(_sweep)[0]
	_reach = minf(clear, lerpf(_reach, clear, 1.0 - exp(-delta * 5.0)))
	_camera.global_position = pivot.lerp(goal, _reach)
	_camera.look_at(_camera.global_position + facing, Vector3.UP.rotated(way, -boat.roll * 0.12))
