extends Node3D
## What the player on this computer sees and presses while on board: the view from the seat, a
## chase view, and the driving and dashboard controls. drivable_buggy.gd makes one when needed.

const Hands := preload("res://scripts/vehicles/vehicle_hands.gd")
const REST_PITCH := -0.13
const MOUSE_SENSITIVITY := 0.0025  # As in orbit_camera.gd.
const PAD_SPEED := 220.0 * PI / 180.0
const YAW_LIMIT := 2.5
const PITCH_LOW := -1.15
const PITCH_HIGH := 1.0
const RECENTRE_AFTER := 1.6
const SPEED_FOV := 7.0
const BOOST_FOV := 5.0
const BOOST_KICK := 0.022  # Radians, upwards.
const LOOKING_AT_DASH := 0.30  # Radians from the middle of the dashboard.

var buggy: Node3D
var camera := Camera3D.new()
var player: Node3D
var seat := 0
var driving := true
var first_person := true
var _hands: Hands
var _yaw := 0.0
var _pitch := REST_PITCH
var _untouched := 0.0
var _jolt := 0.0
var _jolt_way := Vector2.ONE
var _kick := 0.0
var _fov := 0.0
var _chase := Vector3.FORWARD
var _chase_reach := 1.0
var _pad_armed := false
var _clock := 0.0
var _lean := Vector2.ZERO


func _ready() -> void:
	camera.top_level = true
	camera.near = 0.045
	add_child(camera)
	_hands = Hands.new()
	_hands.model = buggy.model
	buggy.model.hub.add_child(_hands)
	set_process_input(false)


func begin(who: Node3D, at: int) -> void:
	player = who
	seat = at
	driving = at == 0
	first_person = true
	_yaw = 0.0
	_pitch = _rest_pitch()
	_chase = -buggy.global_basis.z
	_pad_armed = false
	_fov = 0.0
	_kick = 0.0
	var before := get_viewport().get_camera_3d()
	if before and before != camera:
		camera.cull_mask = before.cull_mask
		camera.far = before.far
		camera.environment = before.environment
		camera.attributes = before.attributes
	var rig: Variant = who.get("camera_rig")
	if is_instance_valid(rig):
		# The walking camera rests, but keeps its own Escape key.
		rig.set_process(false)
		rig.set_physics_process(false)
		rig.visible = false
	camera.make_current()
	set_process_input(true)
	_show_body()
	finish_frame()


func end() -> void:
	set_process_input(false)
	_hands.hide()
	buggy.model.let_go()
	camera.current = false
	player = null


## Gives the view back to the walking camera, facing the way the buggy faced.
static func hand_back(who: Node3D, facing: Vector3) -> void:
	var rig: Variant = who.get("camera_rig")
	if not is_instance_valid(rig) or not rig.is_inside_tree():
		return
	rig.visible = true
	rig.set_process(true)
	rig.set_physics_process(true)
	rig.camera.make_current()
	if rig.has_method("_transport_up"):
		rig._follow = who.global_position
		rig._transport_up(Boot.surface_up(who.global_position))
		rig.yaw = rig._heading.signed_angle_to(facing.slide(rig._up).normalized(), rig._up)
		rig.pitch = rig.REST_PITCH
		rig._camera_reach = 0.0  # Sweeps for walls before it backs away.
		who.look_yaw = rig.yaw
		rig._update_player_visibility()
		rig._apply()


## No map, chat or menu is in the way.
func controls_free() -> bool:
	if player == null or Boot.map_open or player.get("chat_controls_locked") == true:
		return false
	return DisplayServer.get_name() == "headless" or Input.mouse_mode == Boot.gameplay_mouse_mode()


## [throttle, brake, steer, handbrake, boost]. The brake also reverses.
func read_pedals() -> Array:
	var gas := 0.0
	var stop := 0.0
	var stick := 0.0
	var boost := Input.is_action_pressed("sprint")
	for pad in Input.get_connected_joypads():
		gas = maxf(gas, Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT))
		stop = maxf(stop, Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_LEFT))
		boost = boost or Input.is_joy_button_pressed(pad, JOY_BUTTON_RIGHT_SHOULDER)
		stick = maxf(stick, absf(Input.get_joy_axis(pad, JOY_AXIS_LEFT_Y)))
	if stick < 0.2:
		# The left stick only steers; pushing it up a little in a turn is not the throttle.
		gas = maxf(gas, Input.get_action_strength("move_forward"))
		stop = maxf(stop, Input.get_action_strength("move_back"))
	return [gas if gas > 0.05 else 0.0, stop if stop > 0.05 else 0.0, Input.get_axis("move_left", "move_right"), Input.is_action_pressed("jump"), boost]


func jolt(speed: float) -> void:
	_jolt = clampf(_jolt + speed * 0.006, 0.0, 0.09)
	_jolt_way = Vector2([-1.0, 1.0].pick_random(), [-1.0, 1.0].pick_random())


## The push in the back when the boost cuts in.
func kick() -> void:
	_kick = 1.0


func looking_at_dash() -> bool:
	if not first_person or player == null:
		return false
	var to_dash: Vector3 = dash_point() - camera.global_position
	return (-camera.global_basis.z).angle_to(to_dash) < LOOKING_AT_DASH


func dash_point() -> Vector3:
	return buggy.model.global_transform * buggy.model.hub.transform * buggy.model.dash_point()


## A rider looks further down than a driver to have the dials in view.
func _rest_pitch() -> float:
	return float(buggy.profile.get("gaze", REST_PITCH)) if first_person else REST_PITCH


func toggle_view() -> void:
	first_person = not first_person
	_yaw = 0.0
	_pitch = _rest_pitch()
	_chase = -buggy.global_basis.z
	_chase_reach = 0.0
	_fov = 0.0
	_show_body()


func _show_body() -> void:
	var body: Variant = player.get("humanoid")
	if is_instance_valid(body):
		body.visible = not first_person
	if not first_person:
		buggy.model.let_go()


func _input(event: InputEvent) -> void:
	if not controls_free():
		return
	if event is InputEventMouseMotion:
		var motion: Vector2 = event.screen_relative
		var rig: Variant = player.get("camera_rig")
		if Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN and is_instance_valid(rig) and rig.has_method("_remote_pointer_motion"):
			motion = rig._remote_pointer_motion(event)
		var turn := MOUSE_SENSITIVITY * float(Settings.get_value("look_sens"))
		_look(-motion.x * turn, -motion.y * turn * (-1.0 if bool(Settings.get_value("invert_y")) else 1.0))
	elif not (_press(event) if _pressed(event) else false):
		return
	get_viewport().set_input_as_handled()


func _pressed(event: InputEvent) -> bool:
	return event.is_pressed() and not event.is_echo()


## Does what a key or button is for. Returns false when it is not one of ours.
func _press(event: InputEvent) -> bool:
	var key: int = event.physical_keycode if event is InputEventKey else KEY_NONE
	var pad: int = event.button_index if event is InputEventJoypadButton else -1
	var mouse: int = event.button_index if event is InputEventMouseButton else 0
	var menu: Node = buggy.hud
	if menu.is_open:
		if key == KEY_UP or mouse == MOUSE_BUTTON_WHEEL_UP or pad == JOY_BUTTON_DPAD_UP:
			menu.step(-1)
		elif key == KEY_DOWN or mouse == MOUSE_BUTTON_WHEEL_DOWN or pad == JOY_BUTTON_DPAD_DOWN:
			menu.step(1)
		elif key in [KEY_ENTER, KEY_KP_ENTER] or mouse == MOUSE_BUTTON_LEFT or pad == JOY_BUTTON_A:
			menu.choose()
		elif key in [KEY_F, KEY_ESCAPE] or pad in [JOY_BUTTON_X, JOY_BUTTON_B] or mouse == MOUSE_BUTTON_RIGHT:
			menu.close()
		elif not _seat_keys(event, key, pad):
			return mouse != 0
		return true
	if key == KEY_F or pad == JOY_BUTTON_X or (mouse == MOUSE_BUTTON_LEFT and looking_at_dash()):
		menu.open()
		return true
	# Firing, aiming and changing weapons wait until the player is on foot.
	return _seat_keys(event, key, pad) or mouse != 0


func _seat_keys(event: InputEvent, key: int, pad: int) -> bool:
	if key in [KEY_1, KEY_KP_1]:
		_want_seat(0)
	elif key in [KEY_2, KEY_KP_2]:
		_want_seat(1)
	elif pad == JOY_BUTTON_Y:
		_want_seat(1 - seat)
	elif event.is_action_pressed("toggle_camera_view"):
		toggle_view()
	elif event.is_action_pressed("interact"):
		if buggy.velocity.length() > buggy.STEP_OUT_SPEED:
			buggy.hud.note("SLOW DOWN TO GET OUT")
		else:
			buggy.exit_vehicle(player)
	elif key == KEY_L or pad == JOY_BUTTON_DPAD_RIGHT:
		buggy.cycle_lights(player)
	elif key == KEY_H or pad == JOY_BUTTON_DPAD_LEFT:
		if driving:
			buggy.honk()
	else:
		return false
	return true


func _want_seat(wanted: int) -> void:
	if wanted >= buggy.seat_count():
		buggy.hud.note("ONE SEAT ONLY")
	elif wanted != seat and not buggy.swap_seat(player):
		buggy.hud.note("SEAT %d IS TAKEN" % (wanted + 1))


func _look(yaw: float, pitch: float) -> void:
	_yaw = clampf(_yaw + yaw, -YAW_LIMIT, YAW_LIMIT) if first_person else wrapf(_yaw + yaw, -PI, PI)
	_pitch = clampf(_pitch + pitch, PITCH_LOW, PITCH_HIGH)
	_untouched = 0.0


func _look_with_pad(delta: float) -> void:
	var stick := Vector2(
		Input.get_action_raw_strength("pad_look_right") - Input.get_action_raw_strength("pad_look_left"),
		Input.get_action_raw_strength("pad_look_down") - Input.get_action_raw_strength("pad_look_up"))
	var inner := clampf(float(Settings.get_value("pad_deadzone_min")), 0.0, 0.95)
	var outer := clampf(float(Settings.get_value("pad_deadzone_max")), inner + 0.01, 1.0)
	if not _pad_armed or not controls_free():
		# A stick already held while climbing in must not swing the view.
		_pad_armed = stick.length() <= inner
		return
	if stick.length() <= inner:
		return
	var share := clampf((stick.length() - inner) / (outer - inner), 0.0, 1.0)
	if str(Settings.get_value("pad_curve")) == "Standard":
		share = pow(share, 1.65)
	stick = stick.normalized() * share * PAD_SPEED * delta
	_look(-stick.x * float(Settings.get_value("pad_horizontal")),
		-stick.y * float(Settings.get_value("pad_vertical")) * (-1.0 if bool(Settings.get_value("pad_invert_y")) else 1.0))


## Places the camera once the buggy and everyone in it are where they will be drawn.
func finish_frame() -> void:
	var delta := get_process_delta_time()
	_clock += delta
	_look_with_pad(delta)
	_untouched += delta
	var pace: float = buggy.top_speed_share()
	if _untouched > RECENTRE_AFTER and pace > 0.12 and not buggy.hud.is_open:
		var ease_back := 1.0 - exp(-delta * 1.8)
		_yaw = lerpf(_yaw, 0.0, ease_back)
		_pitch = lerpf(_pitch, _rest_pitch(), ease_back)
	_jolt = lerpf(_jolt, 0.0, 1.0 - exp(-delta * 8.0))
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-delta * 5.0))
	var wide := float(Settings.get_value("fov_first" if first_person else "fov_third"))
	var want := clampf(wide + SPEED_FOV * smoothstep(0.35, 1.0, pace) + (BOOST_FOV if buggy.boosting else 0.0), 5.0, 130.0)
	_fov = want if _fov == 0.0 else lerpf(_fov, want, 1.0 - exp(-delta * 4.0))
	camera.fov = _fov
	_hands.visible = first_person and driving
	if first_person:
		_sit()
	else:
		_follow(delta)


func _sit() -> void:
	var bob := float(Settings.get_value("bob"))
	var shake := float(Settings.get_value("shake"))
	# The body leans on its springs. The head rides with it, but steadier.
	var lean: Vector2 = buggy.lean
	_lean = _lean.lerp(lean, 1.0 - exp(-get_process_delta_time() * 14.0))
	var steady := 0.65 - 0.25 * bob
	var neck := Basis(Vector3.BACK, _lean.y * steady) * Basis(Vector3.RIGHT, -_lean.x * steady)
	var eye: Vector3 = buggy.model.eye(seat) + buggy.model.hub.transform.origin
	eye += Vector3(_lean.y * 0.10, 0, _lean.x * 0.12) * bob
	var pace: float = buggy.top_speed_share()
	var buzz := shake * (_jolt * absf(sin(_clock * 47.0)) + 0.0011 * smoothstep(0.55, 1.0, pace) * sin(_clock * 61.0))
	# Glance a little into the corner.
	var turn: float = _yaw - (buggy.yaw_rate * 0.055 if absf(_yaw) < 0.6 else 0.0)
	var look := Basis(Vector3.UP, turn + buzz * 0.5 * _jolt_way.x) * Basis(Vector3.RIGHT, _pitch + buzz * _jolt_way.y + _kick * BOOST_KICK * shake)
	var place := Transform3D(neck * look, eye)
	camera.global_transform = buggy.model.global_transform * place
	if driving:
		_hands.follow()
	buggy.model.hold(place)


func _follow(delta: float) -> void:
	var here: Vector3 = buggy.model.global_position
	var up: Vector3 = buggy.up_way()
	var nose: Vector3 = (-buggy.model.global_basis.z).slide(up).normalized()
	_chase = _chase.slide(up).normalized().lerp(nose, 1.0 - exp(-delta * 5.5)).normalized() if _chase.dot(nose) > -0.98 else nose
	var way := _chase.rotated(up, _yaw)
	var right := way.cross(up).normalized()
	var facing := way.rotated(right, _pitch)
	var away: Vector2 = buggy.profile["chase"]
	var pivot := here + up * away.y
	var goal := pivot - facing * away.x + up * 0.25
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	var sweep := PhysicsShapeQueryParameters3D.new()
	sweep.shape = ball
	sweep.collision_mask = 1
	sweep.exclude = [buggy.get_rid()]
	sweep.transform = Transform3D(Basis.IDENTITY, pivot)
	sweep.motion = goal - pivot
	var reach := get_world_3d().direct_space_state.cast_motion(sweep)[0]
	_chase_reach = minf(reach, lerpf(_chase_reach, reach, 1.0 - exp(-delta * 10.0)))
	camera.global_position = pivot.lerp(goal, _chase_reach)
	var buzz := float(Settings.get_value("shake")) * (_jolt * sin(_clock * 47.0) + _kick * BOOST_KICK)
	camera.look_at(camera.global_position + facing.rotated(right, buzz), up)
