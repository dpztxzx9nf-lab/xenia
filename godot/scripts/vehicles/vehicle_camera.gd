extends Node3D
## What the player on this computer sees and presses while on board: the view from the seat, a
## chase view, and the driving and dashboard controls. drivable_buggy.gd makes one when needed.

const RadioDial := preload("res://scripts/radio/radio_wheel.gd")
const Hands := preload("res://scripts/vehicles/vehicle_hands.gd")
const OWN_BODY := preload("res://scripts/orbit_camera.gd").LOCAL_AVATAR_OCCLUDED_LAYER
const REST_PITCH := -0.13
const MOUSE_SENSITIVITY := 0.0025  # As in orbit_camera.gd.
const PAD_SPEED := 220.0 * PI / 180.0
const YAW_LIMIT := 2.5
const PITCH_LOW := -1.15
const PITCH_HIGH := 1.0
const RECENTRE_AFTER := 1.6
const STICK_CURVE := 1.5
const SPEED_FOV_NEW := 14.0
const BOOST_FOV := 7.0
const KICK_FOV := 4.0  # On top of that, for the moment the boost cuts in.
const CATCH_FOV := 2.6
const ESCAPE_FOV := 5.0  # Extra view while a gunner is up and the vehicle is running.
const ESCAPE_BACK := 0.14  # Share further back in the chase, so the gunner and the road behind both read.
## The chase view
const TURN_WITH := 6.5  # How quickly it swings round behind the vehicle.
const TURN_ADRIFT := 3.4  # And while the tail is out.
const STEP_OUT := 0.075  # Metres to the side for each metre a second of slide.
const STEP_MOST := 0.7
const SPEED_BACK := 0.16  # How much further back it is flat out, as a share.
const SPEED_LOW := 0.30  # And how much lower, in metres.
const PULL_BACK := 0.045  # Metres it falls behind, or comes closer, for each m/s2 of speeding up or braking.
const LOOK_IN := 0.10  # Radians it looks into a bend for each radian a second of turning.
const RUSH := 0.0028  # Radians. The shiver of the air and the road, flat out.
const HEAD_SHOVE := 0.0032  # Metres the head is thrown for each m/s2.
const SOAK := 7.0  # How quickly it catches up with a bump. Lower is softer.
const SOAK_MOST := 0.45
const BOOST_KICK := 0.022  # Radians, upwards.
const BIKE_LEVEL := 0.68  # Share of a bike's lean that the first-person view takes back out.
const BIKE_LEAN := 0.13  # Share of a bike's lean that the chase view leans with it.
const GLIDE := 0.34  # Seconds from where the view was on foot into the seat.
const GLIDE_FAR := 9.0  # Metres. From further off it is a cut.
const GLIDE_IN := 0.62  # Of the way: from there the view is inside, and the hands take over from the body.
const BEHIND_GUN := Vector3(0.62, 0.38, 1.9)  # From the gunner's eye, over the shoulder.
const LOOKING_AT_DASH := 0.30  # Radians from the middle of the dashboard.

var buggy: Node3D
var camera := Camera3D.new()
var player: Node3D
var seat := 0
var driving := true
var at_gun := false  # The view is the gunner's, and turns the gun.
var _nose := Vector3.ZERO  # Which way the vehicle pointed a frame ago.
var _bump := 0.0  # The gun shaking the view.
var first_person := true
var _hands: Hands
var _yaw := 0.0
var _pitch := REST_PITCH
var _untouched := 0.0
var _jolt := 0.0
var _jolt_way := Vector2.ONE
var _kick := 0.0
var _catch := 0.0  # What is left of the last body off the bumper.
var _fov := 0.0
var _chase := Vector3.FORWARD
var _chase_reach := 1.0
var _pad_armed := false
var _clock := 0.0
var _lean := Vector2.ZERO
var _slide := 0.0  # The drift, eased.
var _aside := 0.0
var _climb := 0.0  # The steady part of the way up or down, which is a hill and not a bump.
var _heave := 0.0  # How far the view is behind the vehicle's own bobbing.
var _dip := 0.0
var _dip_rate := 0.0
var _glide := 1.0  # How far along that is.
var _glide_from := Transform3D.IDENTITY  # Seen from the vehicle.
var _glide_fov := 75.0
var _glide_body := false  # The body shows until the view gets there.
var _shove := Vector3.ZERO  # How hard everyone on board is thrown about, eased.
var _bend := 0.0  # The turning, eased.
var _ball := SphereShape3D.new()
var _sweep := PhysicsShapeQueryParameters3D.new()
var _pedals: Array = [0.0, 0.0, 0.0, false, false, false]


func _ready() -> void:
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.near = 0.045
	add_child(camera)
	_hands = Hands.new()
	_hands.model = buggy.model
	buggy.model.hub.add_child(_hands)
	_ball.radius = 0.25
	_sweep.shape = _ball
	_sweep.collision_mask = 1
	_sweep.exclude = [buggy.get_rid()]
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
	_calm()
	var before := get_viewport().get_camera_3d()
	if before and before != camera:
		camera.cull_mask = before.cull_mask
		# On foot in first person the own body is on a layer of its own. Here it is shown or not.
		camera.set_cull_mask_value(OWN_BODY, true)
		camera.far = before.far
		camera.environment = before.environment
		camera.attributes = before.attributes
	_glide = 1.0
	if before and before != camera and before.global_position.distance_to(buggy.global_position) < GLIDE_FAR:
		_glide = 0.0
		_glide_from = buggy.model.global_transform.orthonormalized().affine_inverse() * before.global_transform.orthonormalized()
		_glide_fov = before.fov
	var rig: Variant = who.get("camera_rig")
	_glide_body = _glide < 1.0 and is_instance_valid(rig) and rig.get("first_person") == false
	if is_instance_valid(rig):
		# The walking camera rests, but keeps its own Escape key.
		rig.set_process(false)
		rig.set_physics_process(false)
		rig.visible = false
	camera.make_current()
	set_process_input(true)
	_show_body()
	finish_frame()


## Up to the gun, or down from it. The view goes there as it goes into a seat.
func stand(on: bool) -> void:
	_glide = 0.0
	_glide_from = buggy.model.global_transform.orthonormalized().affine_inverse() * camera.global_transform.orthonormalized()
	_glide_fov = camera.fov
	_glide_body = false
	at_gun = on
	_nose = Vector3.ZERO
	_yaw = buggy.model.mount.yaw if on else 0.0
	_pitch = -0.06 if on else _rest_pitch()
	_untouched = 0.0
	_calm()
	buggy.model.let_go()
	_show_body()


## The gunner keeps their aim while the vehicle turns under them.
func _hold_aim() -> void:
	var up: Vector3 = buggy.up_way()
	var nose: Vector3 = (-buggy.model.global_basis.z).slide(up).normalized()
	if _nose != Vector3.ZERO:
		_yaw = wrapf(_yaw - _nose.signed_angle_to(nose, up), -PI, PI)
	_nose = nose
	var mount: Node3D = buggy.model.mount
	_pitch = clampf(_pitch, mount.lowest(_yaw), float(mount.gun["high"]))
	mount.point(_yaw, _pitch)


func bump(amount: float) -> void:
	_bump = minf(_bump + amount, 0.03)
	_jolt_way = Vector2([-1.0, 1.0].pick_random(), 1.0)


func end() -> void:
	at_gun = false
	set_process_input(false)
	_hands.hide()
	buggy.model.let_go()
	camera.current = false
	player = null


func _calm() -> void:
	_slide = 0.0
	_aside = 0.0
	_climb = 0.0
	_heave = 0.0
	_dip = 0.0
	_dip_rate = 0.0
	_shove = Vector3.ZERO
	_bend = 0.0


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
		rig.reset_physics_interpolation()
		rig.camera.reset_physics_interpolation()


## No map, chat or menu is in the way.
func controls_free() -> bool:
	if player == null or Boot.map_open or player.get("chat_controls_locked") == true:
		return false
	return DisplayServer.get_name() == "headless" or Input.mouse_mode == Boot.gameplay_mouse_mode()


## [throttle, brake, steer, handbrake, boost, whether a stick steers]. The brake also reverses.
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
	_pedals[0] = gas if gas > 0.05 else 0.0
	_pedals[1] = stop if stop > 0.05 else 0.0
	_pedals[2] = Input.get_axis("move_left", "move_right")
	_pedals[5] = false
	var pushed := _stick_across()
	if absf(pushed) > 0.0:
		_pedals[2] = pushed
		_pedals[5] = true
	elif absf(_pedals[2]) < 1.0:
		_pedals[2] = 0.0  # A key is all or nothing, so this is the stick resting inside its dead zone.
	_pedals[3] = Input.is_action_pressed("jump")
	_pedals[4] = boost
	return _pedals


## How far the stick that steers is pushed, to the right. The middle of it does nothing, and around that
## it is fine: half way over is about a third of the steering, and the edge is all of it.
func _stick_across() -> float:
	var most := 0.0
	for pad in Input.get_connected_joypads():
		var across := Input.get_joy_axis(pad, JOY_AXIS_LEFT_X)
		if absf(across) > absf(most):
			most = across
	return shaped(most, float(Settings.get_value("pad_deadzone_min")), float(Settings.get_value("pad_deadzone_max")))


static func shaped(across: float, inner: float, outer: float) -> float:
	var share := clampf((absf(across) - inner) / maxf(outer - inner, 0.05), 0.0, 1.0)
	return signf(across) * pow(share, STICK_CURVE)


func jolt(speed: float) -> void:
	_jolt = clampf(_jolt + speed * 0.006, 0.0, 0.09)
	_jolt_way = Vector2([-1.0, 1.0].pick_random(), [-1.0, 1.0].pick_random())


## A body off the bumper. The view gives a little and catches itself: for an instant it hangs
## back, which reads as the weight of it. The shake setting turns it down.
func thump(speed: float) -> void:
	var weight := clampf(speed / 18.0, 0.15, 1.0)
	_jolt = clampf(_jolt + 0.024 * weight, 0.0, 0.06)
	_jolt_way = Vector2([-1.0, 1.0].pick_random(), 1.0)
	_catch = maxf(_catch, weight)
	_dip_rate -= 0.55 * weight * float(Settings.get_value("shake"))


## The push in the back when the boost cuts in.
func kick() -> void:
	_kick = 1.0


## Down on its wheels again, at this speed. The view dips and comes back.
func land(speed: float) -> void:
	_dip_rate -= minf(speed, 11.0) * 0.20 * float(Settings.get_value("shake"))


func looking_at_dash() -> bool:
	if not first_person or player == null or at_gun:
		return false
	var to_dash: Vector3 = dash_point() - camera.global_position
	return (-camera.global_basis.z).angle_to(to_dash) < LOOKING_AT_DASH


func dash_point() -> Vector3:
	return buggy.model.global_transform * buggy.model.hub.transform * buggy.model.dash_point()


## A rider looks further down than a driver to have the dials in view.
func _rest_pitch() -> float:
	return float(buggy.profile.get("gaze", REST_PITCH)) if first_person else REST_PITCH


func toggle_view() -> void:
	_glide = 1.0
	_glide_body = false
	first_person = not first_person
	if not at_gun:
		_yaw = 0.0
		_pitch = _rest_pitch()
	_chase = -buggy.global_basis.z
	_chase_reach = 0.0
	_fov = 0.0
	_calm()
	_show_body()


func _show_body() -> void:
	var body: Variant = player.get("humanoid")
	if is_instance_valid(body):
		body.visible = not first_person or _glide_body
	if not first_person:
		buggy.model.let_go()


func _input(event: InputEvent) -> void:
	if RadioDial.is_open or not controls_free():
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
	if key == KEY_F or pad == JOY_BUTTON_X or (mouse == MOUSE_BUTTON_LEFT and looking_at_dash() and driving):
		menu.open()
		return true
	if _seat_keys(event, key, pad):
		return true
	# Passengers fire, aim and change guns. Drivers keep those keys for the road.
	if not driving:
		return false
	return mouse != 0


func _seat_keys(event: InputEvent, key: int, pad: int) -> bool:
	if key in [KEY_1, KEY_KP_1]:
		_want_seat(0)
	elif key in [KEY_2, KEY_KP_2]:
		_want_seat(1)
	elif key in [KEY_3, KEY_KP_3] and buggy.model.mount:
		_want_seat(2)
	elif pad == JOY_BUTTON_Y:
		# Round and round: the wheel, the other seat, the gun.
		var free: bool = buggy.seat_free(0)
		_want_seat((1 if seat == 0 else (2 if not at_gun and buggy.model.mount else (0 if free else 1))))
	elif key == KEY_C and buggy.velocity.length() <= 4.0:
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
	elif pad == JOY_BUTTON_DPAD_DOWN:
		get_tree().call_group(&"radio_set", &"hold_with_pad", event.device)
	elif key == KEY_H or pad == JOY_BUTTON_DPAD_LEFT:
		if driving:
			buggy.honk()
	else:
		return false
	return true


func _want_seat(wanted: int) -> void:
	if wanted == 2:
		if not at_gun and not buggy.man_gun(player):
			buggy.hud.note("SEAT 2 IS TAKEN")
	elif at_gun and wanted == 1:
		buggy.leave_gun(player)
	elif wanted >= buggy.seat_count():
		buggy.hud.note("ONE SEAT ONLY")
	elif wanted != seat and not buggy.swap_seat(player):
		buggy.hud.note("SEAT %d IS TAKEN" % (wanted + 1))


func _look(yaw: float, pitch: float) -> void:
	var yaw_limit := 2.85 if not driving else YAW_LIMIT
	_yaw = clampf(_yaw + yaw, -yaw_limit, yaw_limit) if first_person and not at_gun else wrapf(_yaw + yaw, -PI, PI)
	_pitch = clampf(_pitch + pitch, PITCH_LOW, PITCH_HIGH)
	_untouched = 0.0


func _look_with_pad(delta: float) -> void:
	var stick := Vector2(
		Input.get_action_raw_strength("pad_look_right") - Input.get_action_raw_strength("pad_look_left"),
		Input.get_action_raw_strength("pad_look_down") - Input.get_action_raw_strength("pad_look_up"))
	var inner := clampf(float(Settings.get_value("pad_deadzone_min")), 0.0, 0.95)
	var outer := clampf(float(Settings.get_value("pad_deadzone_max")), inner + 0.01, 1.0)
	if not _pad_armed or RadioDial.is_open or not controls_free():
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
	if _untouched > RECENTRE_AFTER and not at_gun and pace > 0.12 and not buggy.hud.is_open:
		var ease_back := 1.0 - exp(-delta * 1.8)
		_yaw = lerpf(_yaw, 0.0, ease_back)
		_pitch = lerpf(_pitch, _rest_pitch(), ease_back)
	_jolt = lerpf(_jolt, 0.0, 1.0 - exp(-delta * 8.0))
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-delta * 5.0))
	_catch = lerpf(_catch, 0.0, 1.0 - exp(-delta * 11.0))
	var wide := float(Settings.get_value("fov_first" if first_person else "fov_third"))
	var aiming: bool = not driving and player != null and player.has_method("is_aiming") and (Input.is_action_pressed("weapon_aim") and controls_free() if at_gun else player.is_aiming())
	var fleeing := buggy.gunner() != null and pace > 0.35
	var want := clampf(wide + SPEED_FOV_NEW * smoothstep(0.22, 1.0, pace) + (BOOST_FOV if buggy.boosting else 0.0) + KICK_FOV * _kick + (ESCAPE_FOV * smoothstep(0.35, 1.0, pace) if fleeing else 0.0), 5.0, 130.0)
	if aiming:
		want *= 0.72
	_fov = want if _fov == 0.0 else lerpf(_fov, want, 1.0 - exp(-delta * (8.0 if want > _fov or aiming else 3.0)))
	camera.fov = _fov - CATCH_FOV * _catch * float(Settings.get_value("shake"))
	_soak_bumps(minf(delta, 0.05))
	_shove = _shove.lerp(buggy.shove(), 1.0 - exp(-delta * 7.0))
	_bend = lerpf(_bend, buggy.yaw_rate if buggy.speed > 3.0 else 0.0, 1.0 - exp(-delta * 5.0))
	if _glide < 1.0:
		_glide = minf(_glide + delta / GLIDE, 1.0)
		if _glide_body and _glide >= GLIDE_IN:
			_glide_body = false
			_show_body()
	_hands.visible = first_person and driving and (_glide >= GLIDE_IN)
	_bump *= exp(-delta * 14.0)
	if at_gun:
		_hold_aim()
		buggy.model.mount.show_hands(first_person and _glide >= GLIDE_IN)
	if at_gun:
		_sight()
	elif first_person:
		_sit()
	else:
		_follow(delta)
	if _glide < 1.0:
		var w := smoothstep(0.0, 1.0, _glide)
		var from: Transform3D = buggy.model.global_transform.orthonormalized() * _glide_from
		camera.global_transform = from.interpolate_with(camera.global_transform, w)
		camera.fov = lerpf(_glide_fov, camera.fov, w)
		if first_person and not at_gun:
			# The cabin is drawn from the eye, so it has to know where that is on the way.
			buggy.model.hold(buggy.model.global_transform.affine_inverse() * camera.global_transform)


## Works out how much of the bumping to take out. Speeds are used and not places, so the floating
## origin can move without the view jumping.
func _soak_bumps(delta: float) -> void:
	var rising: float = buggy.velocity.dot(buggy.up_way())
	_climb = lerpf(_climb, rising, 1.0 - exp(-delta * 2.5))
	_heave = clampf((_heave - (rising - _climb) * delta) * exp(-delta * SOAK), -SOAK_MOST, SOAK_MOST)
	_dip_rate += (-_dip * 170.0 - _dip_rate * 18.0) * delta
	_dip = clampf(_dip + _dip_rate * delta, -0.35, 0.10)


## Behind the gun, looking along it.
func _sight() -> void:
	var shake := float(Settings.get_value("shake"))
	var place: Transform3D = buggy.model.mount.eye()
	place.basis = place.basis * Basis(Vector3.RIGHT, _bump * shake * 0.55) * Basis(Vector3.UP, _bump * shake * 0.20 * _jolt_way.x)
	place.origin.y += _dip * 0.18 * float(Settings.get_value("bob"))
	place = buggy.model.global_transform * buggy.model.hub.transform * place
	if not first_person:
		# From behind it is over their right shoulder, and closer where a wall is in the way.
		var pivot := place.origin + place.basis.y * BEHIND_GUN.y
		_sweep.transform = Transform3D(Basis.IDENTITY, pivot)
		_sweep.motion = place.basis * Vector3(BEHIND_GUN.x, 0.0, BEHIND_GUN.z)
		var reach := get_world_3d().direct_space_state.cast_motion(_sweep)[0]
		_chase_reach = minf(reach, lerpf(_chase_reach, reach, 1.0 - exp(-get_process_delta_time() * 10.0)))
		place.origin = pivot + _sweep.motion * _chase_reach
	camera.global_transform = place


func _sit() -> void:
	var bob := float(Settings.get_value("bob"))
	var shake := float(Settings.get_value("shake"))
	# The body leans on its springs. The head rides with it, but steadier.
	var lean: Vector2 = buggy.lean
	_lean = _lean.lerp(lean, 1.0 - exp(-get_process_delta_time() * 14.0))
	var steady := 0.65 - 0.25 * bob
	if buggy.body.two_wheeled:
		steady = BIKE_LEVEL  # A bike leans much further than a car, and the rider keeps their eyes level.
	var neck := Basis(Vector3.BACK, _lean.y * steady) * Basis(Vector3.RIGHT, -_lean.x * steady)
	var eye: Vector3 = buggy.model.hub.transform * buggy.model.eye(seat)
	# The neck takes the edge off a bump, but the head stays in the cabin.
	eye += Vector3(_lean.y * 0.10, clampf(_heave * 0.12, -0.03, 0.03) + _dip * 0.18, _lean.x * 0.12) * bob
	if not buggy.body.two_wheeled:
		eye -= Vector3(_shove.x, 0.0, _shove.z * 0.8).limit_length(18.0) * HEAD_SHOVE * bob
	var pace: float = buggy.top_speed_share()
	var buzz := shake * (_jolt * absf(sin(_clock * 47.0)) + 0.0017 * smoothstep(0.45, 1.0, pace) * sin(_clock * 61.0))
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
	_slide = lerpf(_slide, buggy.drift_amount() if buggy.grounded() else 0.0, 1.0 - exp(-delta * 6.0))
	# In a slide it looks part of the way along the road, and lets the tail swing across the view.
	var aim := nose
	var going: Vector3 = buggy.velocity.slide(up)
	if _slide > 0.02 and buggy.speed > 3.0 and going.length() > 4.0:
		aim = nose.lerp(going.normalized(), 0.5 * _slide).normalized()
	_chase = _chase.slide(up).normalized()
	_chase = _chase.lerp(aim, 1.0 - exp(-delta * lerpf(TURN_WITH, TURN_ADRIFT, _slide))).normalized() if _chase.dot(aim) > -0.98 else aim
	var fast := smoothstep(0.25, 1.0, float(buggy.top_speed_share()))
	var car := 1.0 if not buggy.body.two_wheeled else 0.0
	# It looks where the road goes, but not when the tail already swings the view.
	var glance := clampf(-_bend * LOOK_IN, -0.14, 0.14) * car * (1.0 - _slide)
	var way := _chase.rotated(up, _yaw + glance)
	var right := way.cross(up).normalized()
	var facing := way.rotated(right, _pitch)
	var away: Vector2 = buggy.profile["chase"]
	var goal_aside := clampf(-float(buggy.slip) * STEP_OUT, -STEP_MOST, STEP_MOST) * _slide
	_aside = lerpf(_aside, goal_aside, 1.0 - exp(-delta * 4.0))
	var fleeing := buggy.gunner() != null and fast > 0.2
	var back: float = away.x * (1.0 + SPEED_BACK * fast + 0.05 * _kick + (ESCAPE_BACK * fast if fleeing else 0.0)) + clampf(-_shove.z * PULL_BACK, -0.45, 0.65) * car
	var pivot := here + up * (away.y - SPEED_LOW * fast * car)
	var goal: Vector3 = pivot - facing * back + up * (0.25 + _heave + _dip) + nose.cross(up) * _aside
	_sweep.transform = Transform3D(Basis.IDENTITY, pivot)
	_sweep.motion = goal - pivot
	var reach := get_world_3d().direct_space_state.cast_motion(_sweep)[0]
	_chase_reach = minf(reach, lerpf(_chase_reach, reach, 1.0 - exp(-delta * 10.0)))
	camera.global_position = pivot.lerp(goal, _chase_reach)
	var buzz := float(Settings.get_value("shake")) * (_jolt * sin(_clock * 47.0) + _kick * BOOST_KICK + RUSH * fast * fast * (sin(_clock * 53.0) + sin(_clock * 37.0)) * 0.5)
	var top := up
	if buggy.body.two_wheeled:
		_lean = _lean.lerp(buggy.lean, 1.0 - exp(-delta * 7.0))
		top = up.rotated(way, _lean.y * BIKE_LEAN)
	camera.look_at(camera.global_position + facing.rotated(right, buzz), top)
