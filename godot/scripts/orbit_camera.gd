extends Node3D

# Shared gameplay camera. Both views stay upright relative to the planet surface.

const GadgetWheel := preload("res://scripts/hud/gadget_wheel.gd")
static var DISTANCE := 2.05
static var AIM_DISTANCE := 1.98
static var HEIGHT := 1.63
static var SHOULDER := 0.75
static var AIM_SHOULDER := 0.97
const AIM_PIVOT_DROP := 0.02
const TILT_MOST := 0.030  # radians
static var FOLLOW_FLAT := 80.0
static var FOLLOW_UP := 15.0
const FOLLOW_SNAP := 2.6
static var AIM_LAG := 10.0
const FRAMING_RESPONSE := 24.0
const ZOOM_RESPONSE := Vector2(22.0, 42.0)  # slowest and quickest
const ZOOM_PER_RAISE := 5.5  # the zoom has settled about when the sights are up
static var CROUCH_DROP := 0.30
const DOWNED_DROP := 0.78
static var LANDING_SETTLE := 0.36
const TECH_RESPONSE := 30.0
const NORMAL_FOV := 80.0
const AIM_FOV := 66.0
const SCOPE_RAISE_ZOOM := 1.25  # how much a scoped weapon magnifies before the eye is behind the glass
static var SPRINT_FOV := 82.5
static var TAC_SPRINT_FOV := 86.0
const MOUSE_SENSITIVITY := 0.0025
const REMOTE_EDGE_MARGIN := 24.0
const REMOTE_EDGE_LANDING := 48.0
const REMOTE_WARP_TOLERANCE := 2.0
const REMOTE_WARP_SOURCE_BAND := 48.0
const REMOTE_WARP_TIMEOUT_MS := 250
const PAD_LOOK_RADIANS_PER_SECOND := 220.0 * PI / 180.0
const PAD_STANDARD_POWER := 1.65
const LOOK_LIMIT := 85.0 * PI / 180.0
const REST_PITCH := -0.035
const REST_ORBIT := -0.04
# Limit the camera's position around the player, not the view direction.
const MIN_ORBIT := -0.42
const MAX_ORBIT := 0.72
const MIN_CAMERA_CLEARANCE := 0.32
const CAMERA_ONLY_LAYER := 1 << 7  # what shots pass, but the view must not end up inside of
const WORLD_COLLISION_MASK := 1 | CAMERA_ONLY_LAYER
const PLAYER_ONLY_LAYER := 1 << 5  # keeps players off a ledge; shots pass, so aim does too
const CAMERA_CLEARANCE_RADIUS := 0.30
const CAMERA_RETURN_SPEED := 12.0
static var CAMERA_AHEAD := 0.24  # Seconds of travel in which the view already makes room for what is coming.
const CAMERA_PULL_SPEED := 24.0
const AVATAR_HIDE_DISTANCE := 1.02
const AVATAR_SHOW_DISTANCE := 1.20
const AVATAR_HIDE_REACH := 0.54
const AVATAR_SHOW_REACH := 0.63
const AVATAR_FRAME_CHECK_REACH := 0.94
const AVATAR_FRAME_HIDE := 0.70
const AVATAR_FRAME_SHOW := 0.62
const AVATAR_STANDING_HEIGHT := 1.80
const AVATAR_POSE_PADDING := 0.10
# Camera-only concealment must not remove the visible-skin hit surfaces.
const LOCAL_AVATAR_OCCLUDED_LAYER := 20
const EYE_HEIGHT := 1.65
const FirstPersonPreview = preload("res://scripts/first_person_preview.gd")
const GunFeel := preload("res://scripts/gun_feel.gd")
const ViewPunch := preload("res://scripts/view_punch.gd")
const FIRST_PERSON_SPRINT_FOV_OFFSET := 2.0
const FIRST_PERSON_TAC_FOV_OFFSET := 6.0
# How far the eye dips with each step of a sprint and a tactical sprint, in metres.
const SPRINT_BOB := Vector2(0.011, 0.021)
const BOB_STRIDE := 2.34  # radians of bob for each metre run: twice round for a pair of steps

var target: CharacterBody3D
var first_person := false
## What Escape or Start does here when nothing nearer wanted it, and whether it used the press.
## Without one it leaves for the lobby.
var on_escape := Callable()
var _default_near := 0.05
var _is_crouching := false
var _is_aiming := false
var _is_tactical := false
var _view_preview: Node3D
# In third person the camera comes in to the eye to look down the sights.
var _to_eye := 0.0
var _at_eye := false
var _eye_wanted := false
var _turn := Vector2.ZERO  # yaw and pitch still to make so the aim stays on the same spot
var _turn_whole := Vector2.ZERO  # the full turn for the trip that was started
var _turn_made := Vector2.ZERO  # how much of it has been made
var _trip_out := false  # that trip was towards the eye
var _turn_from := 0.0
var _turn_done := 0.0
var yaw := 0.0
var pitch := REST_PITCH
var _follow := Vector3.ZERO
var _up := Vector3.UP
var _heading := Vector3.FORWARD
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _recoil_recover := 7.0
var _recoil_age := 0.0
var _recoil_due := Vector2.ZERO  # pitch and yaw of the last shots not yet taken up
var _recoil_attack := 100.0
var _recoil_tail := 1.65
var _recoil_cycle := 0.1  # seconds between shots of the gun that kicked last
var _tilt := 0.0  # roll of the view from firing. It turns about the aim, so it never moves it.
var _tilt_speed := 0.0
var _tilt_spring := Vector2(TAU * 6.0, 0.58)  # radians per second, and damping
var _punch := ViewPunch.new()
var _shake_pitch := 0.0
var _shake_yaw := 0.0
var _shake_recover := 7.0
var _shoulder_side := 1.0
## A small room that the third-person view has to stay in, such as a pod: `room_box` is its inside
## in the space of `room`. It takes hold as `room_share` goes from 0 to 1.
var room: Node3D
var room_box := AABB()
var room_share := 0.0
## The up of a floor that leans, such as a pod's in a bend, or zero for the land's. See turn_with().
var floor_up := Vector3.ZERO
var ride_sway := Vector3.ZERO  # Metres in the scene that the view gives way, as whatever carries it speeds up.
var _aim_blend := 0.0
var _framing := Vector2(0.0, NORMAL_FOV)
var _framing_goal := Vector2(0.0, NORMAL_FOV)
var _framing_velocity := Vector2.ZERO
var _in_glass := false  # the eye was behind a scope when the framing was last worked out
# The zoom at the last two physics steps. Frames in between are drawn part of the way.
var _zoom_from := NORMAL_FOV
var _zoom_to := NORMAL_FOV
var _landing_age := LANDING_SETTLE
var _landing_amplitude := 0.0
var _landing_drop := 0.0
var _tech_drop := 0.0
var _tech_roll := 0.0
var _tech_drop_goal := 0.0
var _tech_roll_goal := 0.0
var _tech_fov := 0.0
var _tech_fov_goal := 0.0
## Leaning out of cover, set by ads_lean_controller.gd: metres in the scene, and radians.
var lean_offset := Vector3.ZERO
var lean_roll := 0.0
var _bob_phase := 0.0
var _bob_depth := 0.0
var _bob := 0.0
## Open-world aim sway. Matches leave this at 0. Survival sets 1, tea lowers it, chill raises it.
var aim_sway := 0.0
var _aim_sway_age := 0.0
var _camera_reach := 1.0
var _reach_speed := 0.0
var _tech_velocity := Vector3.ZERO
var _avatar_occluded := false
var _occluded_mesh_layers: Dictionary = {}
var _occluded_cloaked := false  # Whether the gut poncho was on when they were gathered.
var _occluded_weapon := ""
var _collision_probe := SphereShape3D.new()
var _collision_query := PhysicsShapeQueryParameters3D.new()
var _collision_ray := PhysicsRayQueryParameters3D.new()
var _pad_armed := false
var _pad_window_focused := true
var _remote_warp_from := Vector2.ZERO
var _remote_warp_delta := Vector2.ZERO
var _remote_warp_deadline := 0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	Input.mouse_mode = Boot.gameplay_mouse_mode()
	_pad_window_focused = get_window().has_focus()
	get_window().focus_entered.connect(_on_pad_focus_entered)
	get_window().focus_exited.connect(_on_pad_focus_exited)
	if Boot.gameplay_mouse_mode() == Input.MOUSE_MODE_CONFINED_HIDDEN:
		get_viewport().size_changed.connect(_reset_remote_warp)
	Input.joy_connection_changed.connect(_on_pad_connection_changed)
	Settings.changed.connect(_reframe)
	camera.set_cull_mask_value(LOCAL_AVATAR_OCCLUDED_LAYER, false)
	_default_near = camera.near
	first_person = Boot.camera_first_person
	_update_player_visibility()
	var starting_fov := float(Settings.get_value("fov_first" if first_person else "fov_third"))
	_framing.y = starting_fov
	_cut_zoom()
	_framing_goal.y = starting_fov
	_shoulder_side = -1.0 if Boot.camera_left_shoulder else 1.0
	_collision_probe.radius = CAMERA_CLEARANCE_RADIUS
	_collision_query.shape = _collision_probe
	_collision_query.collision_mask = WORLD_COLLISION_MASK
	_collision_ray.collision_mask = WORLD_COLLISION_MASK
	if target:
		_follow = target.global_position
		_up = Boot.surface_up(_follow)
		_heading = _default_heading(_up)
		_apply()
		reset_physics_interpolation()
		camera.reset_physics_interpolation()


func _unhandled_input(event: InputEvent) -> void:
	if Boot.map_open or (target and target.get("chat_controls_locked")):
		return
	if target and target.get("brawl") and target.brawl.wants_kick(event):
		return  # The same key or button changes the view when there is nothing to kick with.
	if target and not event.is_echo() \
			and (event.is_action_pressed("toggle_camera_view") or event.is_action_pressed("swap_camera_shoulder")):
		if _gameplay_pointer_captured() and not target.get("match_controls_locked"):
			if event.is_action_pressed("toggle_camera_view"):
				set_first_person(not first_person)
			else:
				Boot.toggle_camera_shoulder()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and _gameplay_pointer_captured():
		var motion: Vector2 = event.screen_relative
		if Boot.gameplay_mouse_mode() == Input.MOUSE_MODE_CONFINED_HIDDEN:
			if not _pad_window_focused or (target and target.get("match_controls_locked")):
				_reset_remote_warp()
				return
			motion = _remote_pointer_motion(event)
		var sensitivity := MOUSE_SENSITIVITY * float(Settings.get_value("look_sens"))
		if target and target.has_method("is_aiming") and target.is_aiming():
			sensitivity *= float(Settings.get_value("aim_sens")) * _zoom_look_scale()
		var vertical := -1.0 if bool(Settings.get_value("invert_y")) else 1.0
		_turn_look(-motion.x * sensitivity, -motion.y * sensitivity * vertical)
		if target:
			target.look_yaw = yaw
			_apply_look((Basis(_up, yaw) * _heading).normalized())
	elif event.is_action_pressed("ui_cancel"):
		if on_escape.is_valid():
			if on_escape.call():
				get_viewport().set_input_as_handled()
			return
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _gameplay_pointer_captured() -> bool:
	return _read_gameplay_mouse_mode() == Boot.gameplay_mouse_mode()


func _read_gameplay_mouse_mode() -> Input.MouseMode:
	return Input.mouse_mode


func _reset_remote_warp() -> void:
	_remote_warp_delta = Vector2.ZERO
	_remote_warp_deadline = 0


func _remote_pointer_motion(event: InputEventMouseMotion) -> Vector2:
	var viewport := get_viewport()
	var rect := viewport.get_visible_rect()
	var native_motion := event.screen_relative
	var local_motion := event.relative
	var now := Time.get_ticks_msec()
	if now >= _remote_warp_deadline:
		_reset_remote_warp()
	# A warp can arrive after another-axis event, or be coalesced with actual
	# motion. Keep each axis pending until its own jump is observed or ruled out.
	var previous := event.position - local_motion
	for axis in 2:
		var jump := _remote_warp_delta[axis]
		if is_zero_approx(jump) or is_zero_approx(local_motion[axis]):
			continue
		var source := _remote_warp_from[axis]
		var landing_offset := event.position[axis] - (source + jump)
		var source_band := minf(REMOTE_WARP_SOURCE_BAND, absf(jump) * 0.20)
		if absf(previous[axis] - source) <= source_band \
				and absf(landing_offset) < absf(jump) * 0.4:
			# Measure from the requested landing point, not the engine's
			# possibly stale pre-warp position. Keep motion after landing.
			var remaining := 0.0 if absf(landing_offset) < REMOTE_WARP_TOLERANCE else landing_offset
			native_motion[axis] *= remaining / local_motion[axis]
			local_motion[axis] = remaining
			_remote_warp_delta[axis] = 0.0
		elif absf(event.position[axis] - source) > source_band:
			# The OS may have absorbed the synthetic event. A genuine
			# destination-side delta still passes through unchanged.
			_remote_warp_delta[axis] = 0.0
	var destination := event.position
	for axis in 2:
		if not is_zero_approx(_remote_warp_delta[axis]) or rect.size[axis] <= REMOTE_EDGE_LANDING * 2.0:
			continue
		if local_motion[axis] < 0.0 and event.position[axis] <= rect.position[axis] + REMOTE_EDGE_MARGIN:
			destination[axis] = rect.end[axis] - REMOTE_EDGE_LANDING
		elif local_motion[axis] > 0.0 and event.position[axis] >= rect.end[axis] - REMOTE_EDGE_MARGIN:
			destination[axis] = rect.position[axis] + REMOTE_EDGE_LANDING
		if destination[axis] != event.position[axis]:
			_remote_warp_from[axis] = event.position[axis]
			_remote_warp_delta[axis] = destination[axis] - event.position[axis]
	if destination != event.position:
		_remote_warp_deadline = now + REMOTE_WARP_TIMEOUT_MS
		_warp_remote_pointer(destination)
	return native_motion


func _warp_remote_pointer(destination: Vector2) -> void:
	get_viewport().warp_mouse(destination)


func _on_pad_focus_entered() -> void:
	_reset_remote_warp()
	_pad_window_focused = true
	_pad_armed = false


func _on_pad_focus_exited() -> void:
	_reset_remote_warp()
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
	if not _pad_window_focused or Boot.map_open or not _gameplay_pointer_captured() \
			or target.get("chat_controls_locked") or target.get("match_controls_locked") or GadgetWheel.is_open \
			or target.get("picking") and not Input.is_action_pressed("weapon_aim"):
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
		speed *= float(Settings.get_value("pad_aim")) * _zoom_look_scale()
	var horizontal := float(Settings.get_value("pad_horizontal"))
	var vertical := float(Settings.get_value("pad_vertical"))
	if bool(Settings.get_value("pad_invert_y")):
		vertical = -vertical
	_turn_look(-direction.x * speed * horizontal, -direction.y * speed * vertical)
	target.look_yaw = yaw
	_apply_look((Basis(_up, yaw) * _heading).normalized())


## Look slower as things get larger, so a scope feels as steady as iron sights.
func _zoom_look_scale() -> float:
	var hip := tan(deg_to_rad(float(Settings.get_value("fov_first" if in_eye_view() else "fov_third"))) * 0.5)
	# Without the punch of a shot, which must not change how fast the view turns.
	return clampf(tan(deg_to_rad(_framing.y) * 0.5) / hip * 1.3, 0.05, 1.0)


## `own` is the weapon's entry in WeaponHandling.FEEL. The view takes the kick up over a few
## hundredths of a second instead of jumping, and every bit of it still arrives, so the climb
## of a burst is what the weapon's numbers say.
func add_recoil(pitch_kick: float, yaw_kick: float, recover: float, own: Dictionary = {}) -> void:
	_recoil_due += Vector2(pitch_kick, yaw_kick)
	_recoil_recover = recover
	_recoil_cycle = Weapons.cycle_time(String(target.get("weapon"))) if target else 0.1
	_recoil_age = 0.0
	if own.is_empty():
		return
	_recoil_attack = float(own["attack"])
	_recoil_tail = float(own["tail"])
	var damp := float(own["tilt_damp"])
	_tilt_spring = Vector2(TAU * float(own["tilt_rate"]), damp)
	# Steadier behind the sights, and nearly still through a scope.
	var held := lerpf(1.0, 0.25 if WeaponSights.scoped(String(target.get("weapon"))) else 0.45, sight_steadiness())
	var lean := pitch_kick * float(own["tilt"]) * held * (-1.0 if yaw_kick < 0.0 else 1.0)
	# The push that makes the spring swing out exactly that far.
	_tilt_speed += lean * _tilt_spring.x * exp(damp * acos(damp) / sqrt(1.0 - damp * damp))
	_punch.strike(pitch_kick, held)


## The player turns the view. Pulling against the kick uses it up, so that much of it does not come
## back by itself afterwards and leave the aim below where it was held.
func _turn_look(across: float, up: float) -> void:
	var taken := Vector2(_used_up(_recoil_pitch, up), _used_up(_recoil_yaw, across)) * GunFeel.CONTROL
	_recoil_pitch += taken.x
	_recoil_yaw += taken.y
	up -= taken.x
	across -= taken.y
	yaw = wrapf(yaw + across, -PI, PI)
	pitch = clampf(pitch + up, -LOOK_LIMIT, LOOK_LIMIT)


## The part of a turn that goes against this much kick.
func _used_up(kick: float, turn: float) -> float:
	return clampf(turn, -absf(kick), absf(kick)) if kick * turn < 0.0 else 0.0


func clear_recoil() -> void:
	_recoil_pitch = 0.0
	_recoil_yaw = 0.0
	_recoil_due = Vector2.ZERO
	_tilt = 0.0
	_tilt_speed = 0.0
	_punch.clear()


func _advance_recoil(delta: float) -> void:
	# Keep the burst cadence, and clear the tail faster after release.
	_recoil_age += delta
	var taken := _recoil_due * (1.0 - exp(-_recoil_attack * delta))
	_recoil_due -= taken
	_recoil_pitch += taken.x
	_recoil_yaw += taken.y
	var settle := GunFeel.comes_back(_recoil_age, _recoil_cycle, _recoil_tail)
	var recover := 1.0 - exp(-_recoil_recover * settle * delta)
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, recover)
	_recoil_yaw = lerpf(_recoil_yaw, 0.0, recover)
	# Small steps, so it settles the same at any tick rate.
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, 1.0 / 240.0)
		_tilt_speed -= (_tilt * _tilt_spring.x + _tilt_speed * 2.0 * _tilt_spring.y) * _tilt_spring.x * step
		_tilt += _tilt_speed * step
		left -= step
	_punch.advance(delta)


## The zoom with a slide's narrowing and the kick of a shot, less or none of the kick as the shake
## setting says. Always worked out whole: this runs more often than the physics step, so anything
## taken off the last value would pile up.
func _punched_fov() -> float:
	return _framing.y - _tech_fov + _punch.fov(_framing.y) * float(Settings.get_value("shake"))


## Show the zoom at once instead of drawing the way to it, for when the whole picture changes.
func _cut_zoom() -> void:
	_zoom_to = _punched_fov()
	_zoom_from = _zoom_to
	camera.fov = _zoom_to


func add_shake(pitch_amount: float, yaw_amount: float, recover: float) -> void:
	_shake_pitch += pitch_amount
	_shake_yaw += yaw_amount
	_shake_recover = recover


## Where a point on the gun appears in first person. Otherwise gives back the fallback.
func view_gun_point(point: Vector3, fallback: Vector3) -> Vector3:
	if not in_eye_view() or not is_instance_valid(_view_preview):
		return fallback
	return _view_preview.gun_point(point)


func is_first_person_sight_active() -> bool:
	return in_eye_view() and is_instance_valid(_view_preview) and _view_preview.is_sight_picture_active()


## The view is from the character's eyes, by choice or while looking down the sights.
func in_eye_view() -> bool:
	return first_person or _at_eye


## How well lined up the weapon is, from 0 at the hip to 1. Over the shoulder is in between.
func sight_steadiness() -> float:
	if in_eye_view() and is_instance_valid(_view_preview):
		return _view_preview.sight_amount()
	return 0.5 if _is_aiming else 0.0


func set_first_person(enabled: bool) -> void:
	if first_person == enabled:
		return
	first_person = enabled
	Boot.camera_first_person = enabled
	_to_eye = 0.0
	_at_eye = false
	_eye_wanted = false
	_turn = Vector2.ZERO
	_update_player_visibility()
	set_framing(_is_crouching, _is_aiming, _is_tactical)
	_framing = _framing_goal
	_framing_velocity = Vector2.ZERO
	_cut_zoom()
	# Preserve look input and use the next physics frame's obstruction sweep
	# before restoring third-person distance.
	_camera_reach = 0.0
	_reach_speed = 0.0
	_apply()
	reset_physics_interpolation()
	camera.reset_physics_interpolation()


func _update_player_visibility() -> void:
	var eyes := in_eye_view()
	if not eyes:
		camera.near = _default_near
	if (eyes or _to_eye > 0.0) and not _view_preview:
		_view_preview = FirstPersonPreview.new()
		camera.add_child(_view_preview)
	if _view_preview:
		_view_preview.visible = eyes
	if target:
		var avatar := target.get("humanoid") as Node3D
		if avatar:
			# Step out of the way as the camera passes through the head.
			avatar.visible = not eyes and _to_eye < 0.55
	_sync_muzzle_flash_layer()


## Field of view changes show at once, even while the player is held by a menu.
func _reframe() -> void:
	set_framing(_is_crouching, _is_aiming, _is_tactical)


## How far a slide, dive or climb lowers and tips the view, and how many degrees it narrows it.
func set_move_tech(drop: float, roll: float, narrowed := 0.0) -> void:
	_tech_drop_goal = maxf(drop, 0.0)
	_tech_roll_goal = roll
	_tech_fov_goal = maxf(narrowed, 0.0)


func set_framing(crouching: bool, aiming: bool, tactical_sprint: bool) -> void:
	_is_crouching = crouching
	_is_aiming = aiming
	_is_tactical = tactical_sprint
	var eyes := in_eye_view()
	# On the way in to the eye the zoom already heads for what the sights will show.
	var sights := eyes or _wants_eye()
	var fov := float(Settings.get_value("fov_first" if sights else "fov_third"))
	var kind := String(target.get("weapon")) if target else ""
	var inside: bool = eyes and is_instance_valid(_view_preview) and _view_preview.in_scope()
	var left_glass := _in_glass and not inside
	var cut := _in_glass != inside
	_in_glass = inside
	if sights:
		if (aiming or inside) and WeaponSights.has(kind):
			# A scope only magnifies while the eye is behind it, and does so until the eye leaves it.
			fov = WeaponSights.zoomed(fov, WeaponSights.zoom(kind) if inside or not WeaponSights.scoped(kind) else SCOPE_RAISE_ZOOM)
			if inside and _framing.y > fov * 1.6:
				_framing.y = fov * 1.12
				_framing_velocity.y = 0.0
		elif tactical_sprint:
			fov += FIRST_PERSON_TAC_FOV_OFFSET
		elif target and target.get("net_sprinting") == true:
			fov += FIRST_PERSON_SPRINT_FOV_OFFSET
		if left_glass:
			# Coming out of a scope: the wide view is back at once. Only then. A strong sight without
			# a scope is just as narrow, and must be left to settle.
			_framing.y = maxf(_framing.y, WeaponSights.zoomed(float(Settings.get_value("fov_first")), SCOPE_RAISE_ZOOM))
			_framing_velocity.y = 0.0
	else:
		if aiming:
			fov += AIM_FOV - NORMAL_FOV
		elif tactical_sprint:
			fov += TAC_SPRINT_FOV - NORMAL_FOV
		elif target and target.get("net_sprinting") == true:
			fov += SPRINT_FOV - NORMAL_FOV
	fov = clampf(fov, 5.0, 130.0)
	if eyes:
		# The weapon is held right up to the eye, so draw closer things until it is well away again.
		var close: bool = aiming or (is_instance_valid(_view_preview) and _view_preview.sight_amount() > 0.02)
		camera.near = 0.018 if close and WeaponSights.has(kind) and not WeaponSights.scoped(kind) else 0.045
	_framing_goal = Vector2(CROUCH_DROP if crouching else 0.0, fov)
	if cut:
		_cut_zoom()


## The eye rises and falls with the steps of a sprint, less with the motion setting turned down.
func _advance_bob(delta: float) -> void:
	var depth := 0.0
	var speed := 0.0
	if target and in_eye_view() and not _is_aiming and target.get("net_sprinting") == true and target.get("net_raising") != true:
		speed = float(target.get("net_speed"))
		if (target as CharacterBody3D).is_on_floor() and speed > 1.0:
			depth = (SPRINT_BOB.y if _is_tactical else SPRINT_BOB.x) * float(Settings.get_value("bob"))
	_bob_depth = lerpf(_bob_depth, depth, 1.0 - exp(-(9.0 if depth > _bob_depth else 20.0) * delta))
	_bob_phase = fposmod(_bob_phase + delta * speed * BOB_STRIDE, TAU)
	_bob = sin(_bob_phase) * _bob_depth


func land(weight: float, aiming: bool) -> void:
	_landing_age = 0.0
	_landing_amplitude = lerpf(0.032, 0.115, clampf(weight, 0.0, 1.0)) * (0.45 if aiming else 1.0)


func clear_landing() -> void:
	_landing_age = LANDING_SETTLE
	_landing_drop = 0.0


func _advance_framing(delta: float) -> void:
	# Critically damped framing. Drop stale zoom velocity on a quick reversal.
	# Aim direction is deliberately not filtered by this transition.
	var offset := _framing - _framing_goal
	# The zoom keeps pace with the gun: a light one snaps in, a heavy one takes its time.
	var response := Vector2(FRAMING_RESPONSE, clampf(ZOOM_PER_RAISE / WeaponSights.raise_time(String(target.get("weapon"))), ZOOM_RESPONSE.x, ZOOM_RESPONSE.y))
	if offset.y * _framing_velocity.y > 0.0:
		_framing_velocity.y = 0.0
	var step := (_framing_velocity + response * offset) * delta
	var decay := Vector2(exp(-response.x * delta), exp(-response.y * delta))
	_framing = _framing_goal + (offset + step) * decay
	_framing_velocity = (_framing_velocity - response * step) * decay
	_zoom_from = _zoom_to
	_zoom_to = _punched_fov()
	_landing_age = minf(_landing_age + delta, LANDING_SETTLE)
	_landing_drop = float(Settings.get_value("bob")) * _landing_amplitude * smoothstep(0.0, 0.048, _landing_age) * (1.0 - smoothstep(0.070, LANDING_SETTLE, _landing_age))


func _process(delta: float) -> void:
	if not _remote_warp_delta.is_zero_approx() and (not _gameplay_pointer_captured() or Boot.map_open
			or (target and (target.get("chat_controls_locked") or target.get("match_controls_locked")))):
		_reset_remote_warp()
	if target:
		_pad_look_step(delta)
		if _view_preview and (in_eye_view() or _to_eye > 0.0):
			_view_preview.present(target, _is_aiming, _is_tactical, delta)
			if (in_eye_view() and _view_preview.in_scope()) != _in_glass:
				# Magnify in the same frame that the scope appears or goes.
				set_framing(_is_crouching, _is_aiming, _is_tactical)
	# The view moves smoothly between physics steps, so the zoom has to as well.
	camera.fov = lerpf(_zoom_from, _zoom_to, Engine.get_physics_interpolation_fraction())


func _physics_process(delta: float) -> void:
	if target == null:
		return
	_advance_recoil(delta)
	var settle_shake := 1.0 - exp(-_shake_recover * delta)
	_shake_pitch = lerpf(_shake_pitch, 0.0, settle_shake)
	_shake_yaw = lerpf(_shake_yaw, 0.0, settle_shake)
	var want := target.global_position
	_follow_target(want, delta)
	# Critically damped, so that a slide or a climb starts and ends without a tug.
	# A sight sets its own zoom, so nothing narrows it further.
	var tech_goal := Vector3(_tech_drop_goal, _tech_roll_goal, 0.0 if _is_aiming else _tech_fov_goal)
	var tech_off := Vector3(_tech_drop, _tech_roll, _tech_fov) - tech_goal
	var tech_step := (_tech_velocity + tech_off * TECH_RESPONSE) * delta
	var tech_left := exp(-TECH_RESPONSE * delta)
	_tech_velocity = (_tech_velocity - tech_step * TECH_RESPONSE) * tech_left
	tech_off = tech_goal + (tech_off + tech_step) * tech_left
	_tech_drop = tech_off.x
	_tech_roll = tech_off.y
	_tech_fov = tech_off.z
	var want_aim := 1.0 if _is_aiming and String(target.get("weapon")) != "" else 0.0
	_aim_blend = lerpf(_aim_blend, want_aim, 1.0 - exp(-AIM_LAG * delta))
	_advance_framing(delta)
	_advance_bob(delta)
	_aim_sway_age += delta
	var side := -1.0 if Boot.camera_left_shoulder else 1.0
	_shoulder_side = lerpf(_shoulder_side, side, 1.0 - exp(-FRAMING_RESPONSE * delta))
	_transport_up(_upright(_follow))
	_advance_to_eye(delta)
	_apply(delta)


## From third person, aiming brings the camera in to the eye and letting go sends it back.
func _advance_to_eye(delta: float) -> void:
	if first_person:
		return
	var kind := String(target.get("weapon"))
	var wanted := _wants_eye()
	if wanted != _eye_wanted:
		if _to_eye <= 0.0 or _to_eye >= 1.0:
			_turn_whole = _turn_towards(_aimed_spot(), wanted)
			_turn_made = Vector2.ZERO
			_trip_out = wanted
		# Turning back part of the way retraces the same path, so quick taps never pull the aim.
		_turn = (_turn_whole if wanted == _trip_out else Vector2.ZERO) - _turn_made
		_eye_wanted = wanted
		_turn_from = _to_eye
		_turn_done = 0.0
		if not wanted and _at_eye:
			_leave_eye()
	if is_equal_approx(_to_eye, 1.0 if wanted else 0.0) and _turn_done >= 1.0:
		return
	_to_eye = move_toward(_to_eye, 1.0 if wanted else 0.0, delta / (WeaponSights.raise_time(kind) * 0.62))
	var span := absf((1.0 if wanted else 0.0) - _turn_from)
	var done := 1.0 if span < 0.001 else smoothstep(0.0, 1.0, absf(_to_eye - _turn_from) / span)
	var step := _turn * (done - _turn_done)
	_turn_made += step
	yaw = wrapf(yaw + step.x, -PI, PI)
	pitch = clampf(pitch + step.y, -LOOK_LIMIT, LOOK_LIMIT)
	_turn_done = done
	target.look_yaw = yaw
	if wanted and not _at_eye and _to_eye >= 1.0:
		_at_eye = true
	_update_player_visibility()


## Aiming from third person is about to look, or looks, down the sights.
func _wants_eye() -> bool:
	return _is_aiming and not first_person and target != null and WeaponSights.has(String(target.get("weapon"))) \
			and bool(Settings.get_value("aim_down_sights")) and (not target.get("dying") or target.get("last_stand") == true)


func _leave_eye() -> void:
	_at_eye = false
	if _in_glass:
		_in_glass = false
		_framing.y = clampf(_framing.y, 50.0, 130.0)
		_framing_velocity = Vector2.ZERO
		_cut_zoom()
	# The next frame sweeps for walls before the camera backs away.
	_camera_reach = 0.0
	_reach_speed = 0.0


## What the middle of the screen is resting on.
func _aimed_spot() -> Vector3:
	var from := camera.global_position
	# Kick and shake settle by themselves, so they are left out.
	var heading := (Basis(_up, yaw + (0.0 if in_eye_view() else _shoulder_yaw() * (1.0 - smoothstep(0.0, 1.0, _to_eye)))) * _heading).normalized()
	var ahead := Basis(heading.cross(_up).normalized(), pitch) * heading
	# Start level with the character, so nothing between the camera and them counts.
	var skip := maxf(0.0, (target.global_position - from).dot(ahead)) + 0.4
	var query := PhysicsRayQueryParameters3D.create(from + ahead * skip, from + ahead * 200.0, 0xFFFFFFFF & ~(PLAYER_ONLY_LAYER | CAMERA_ONLY_LAYER | 1 << 12))
	query.exclude = [target.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] if not hit.is_empty() else from + ahead * 60.0


## The change of yaw and pitch that keeps the aim on a spot after the camera has moved.
func _turn_towards(spot: Vector3, eyes: bool) -> Vector2:
	var look := Vector2(yaw, pitch)
	# Going back, allow for the hip framing the camera settles into, or each aim would nudge the view.
	var blend := 1.0 if _is_aiming else 0.0
	for i in 8:
		var heading := (Basis(_up, look.x) * _heading).normalized()
		var from := _eye_point() if eyes else _shoulder_point(heading, look.y, blend)
		var way := (spot - from).normalized()
		var level := way.slide(_up)
		if level.length_squared() < 0.0001:
			return Vector2.ZERO
		look.x += heading.signed_angle_to(level.normalized(), _up) - (0.0 if eyes else _shoulder_yaw())
		look.y = asin(clampf(way.dot(_up), -1.0, 1.0))
	return Vector2(wrapf(look.x - yaw, -PI, PI), clampf(look.y, -LOOK_LIMIT, LOOK_LIMIT) - pitch)


func _eye_point() -> Vector3:
	var lean: Vector3 = target.cam_forward * target.brawl.lunge() if target.get("brawl") else Vector3.ZERO
	return target.global_position + lean + lean_offset + ride_sway + _upright(target.global_position) * (EYE_HEIGHT - _framing.x - _tech_drop - _landing_drop * 0.6 + _bob - _downed_drop())


func _downed_drop() -> float:
	if target and target.get("dying") == true and target.get("downed_crawl") == true:
		return DOWNED_DROP
	return 0.0


func _shoulder_yaw() -> float:
	return deg_to_rad(4.5) * _shoulder_side


## Where the third-person camera sits when nothing is in its way.
func _shoulder_point(heading: Vector3, look_pitch: float, blend: float) -> Vector3:
	var pivot := _follow + _up * (HEIGHT - _framing.x - _tech_drop - AIM_PIVOT_DROP * blend - _landing_drop - _downed_drop())
	var right := heading.cross(_up).normalized()
	var orbit := clampf(REST_ORBIT + (look_pitch - REST_PITCH), MIN_ORBIT, MAX_ORBIT)
	var spot := pivot + right * lerpf(SHOULDER, AIM_SHOULDER, blend) * _shoulder_side + Basis(right, orbit) * -heading * lerpf(DISTANCE, AIM_DISTANCE, blend) + _up * 0.10 + lean_offset + ride_sway
	# Do not let the armed/crouched orbit put the lens under the player's floor.
	var clearance := (spot - (target.global_position if target else _follow)).dot(_up)
	return spot + _up * maxf(0.0, MIN_CAMERA_CLEARANCE - clearance)


func _follow_target(want: Vector3, delta: float) -> void:
	# Planar follow stays tight so strafing never trails. Vertical follow eases stairs and slopes.
	if delta <= 0.0 or _follow.distance_squared_to(want) > FOLLOW_SNAP * FOLLOW_SNAP:
		_follow = want
		return
	var offset := want - _follow
	var rise := _up * offset.dot(_up)
	var flat := offset - rise
	_follow += flat * (1.0 - exp(-FOLLOW_FLAT * delta))
	_follow += rise * (1.0 - exp(-FOLLOW_UP * delta))


func _upright(at: Vector3) -> Vector3:
	return floor_up if floor_up != Vector3.ZERO else Boot.surface_up(at)


## Whatever carries the player has turned by `turn` and its floor now faces `up`. The view turns with
## it, as it does with a room, and still looks at the same thing in there.
func turn_with(turn: Basis, up: Vector3) -> void:
	var ahead := turn * (Basis(_up, yaw) * _heading)
	_up = up
	floor_up = up
	_heading = _default_heading(up)
	ahead = ahead.slide(up)
	if ahead.length_squared() > 0.0001:
		yaw = _heading.signed_angle_to(ahead.normalized(), up)
	if target:
		target.look_yaw = yaw
		target.cam_forward = (Basis(_up, yaw) * _heading).normalized()


## Back on the land.
func stand_free() -> void:
	if floor_up == Vector3.ZERO:
		return
	var up := Boot.surface_up(target.global_position if target else _follow)
	turn_with(Basis(Quaternion(floor_up, up)), up)
	floor_up = Vector3.ZERO
	ride_sway = Vector3.ZERO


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
	var pivot_offset := _up * (HEIGHT - _framing.x - _tech_drop - AIM_PIVOT_DROP * _aim_blend - _landing_drop - _downed_drop())
	var pivot := _follow + pivot_offset
	var heading := (Basis(_up, yaw) * _heading).normalized()
	if in_eye_view() and target:
		global_position = _eye_point()
		camera.position = Vector3.ZERO
		_apply_look(heading)
		return
	global_position = pivot
	var desired := _shoulder_point(heading, pitch, _aim_blend)
	if target and delta > 0.0:
		var anchor := target.global_position + pivot_offset
		_collision_query.transform = Transform3D(Basis.IDENTITY, anchor)
		_collision_query.motion = desired - anchor
		_collision_query.exclude = [target.get_rid()]
		var space := get_world_3d().direct_space_state
		var fractions := space.cast_motion(_collision_query)
		var safe_reach := fractions[0] if not fractions.is_empty() else 1.0
		# A sweep ignores walls the sphere already touches at its start.
		# The center ray still catches the wall when the pivot is just outside it.
		if safe_reach >= 0.999 and _collision_query.motion.length_squared() > 0.0001:
			_collision_ray.from = anchor
			_collision_ray.to = desired
			_collision_ray.exclude = _collision_query.exclude
			var wall := space.intersect_ray(_collision_ray)
			if not wall.is_empty():
				var wall_position: Vector3 = wall["position"]
				safe_reach = maxf(0.0, (anchor.distance_to(wall_position) - CAMERA_CLEARANCE_RADIUS) / _collision_query.motion.length())
		# Never behind a wall, but on the way there before it has to be, so it needn't jump.
		var goal := minf(safe_reach, _reach_ahead(space, anchor, desired - anchor))
		var pace := CAMERA_PULL_SPEED if goal < _camera_reach else CAMERA_RETURN_SPEED
		var off := _camera_reach - goal
		var step := (_reach_speed + pace * off) * delta
		_reach_speed = (_reach_speed - pace * step) * exp(-pace * delta)
		_camera_reach = clampf(goal + (off + step) * exp(-pace * delta), 0.0, 1.0)
		if _camera_reach > safe_reach:
			_camera_reach = safe_reach
			_reach_speed = minf(_reach_speed, 0.0)
		desired = anchor.lerp(desired, _camera_reach)
	elif target and _camera_reach < 1.0:
		desired = pivot.lerp(desired, _camera_reach)
	if room_share > 0.0 and is_instance_valid(room):
		var inside := room.global_transform.affine_inverse() * desired
		inside = inside.clamp(room_box.position, room_box.end)
		desired = desired.lerp(room.global_transform * inside, smoothstep(0.0, 1.0, room_share))
	if target and _to_eye > 0.0:
		desired = desired.lerp(_eye_point(), smoothstep(0.0, 1.0, _to_eye))
	camera.global_position = desired
	_apply_look(heading)
	if _camera_reach >= 0.99:
		# Straight back along the line of sight, and never into a wall that is already close.
		camera.global_position += camera.global_basis.z * _punch.back() * float(Settings.get_value("shake"))


## How far back the camera will fit a moment from now, if the player keeps going.
func _reach_ahead(space: PhysicsDirectSpaceState3D, anchor: Vector3, back: Vector3) -> float:
	var way: Vector3 = ((target as CharacterBody3D).velocity * CAMERA_AHEAD).slide(_up)
	if way.length_squared() < 0.04:
		return 1.0
	_collision_query.motion = way
	var free := space.cast_motion(_collision_query)
	var spot := anchor + way * (free[0] if not free.is_empty() else 1.0)
	_collision_query.transform = Transform3D(Basis.IDENTITY, spot)
	_collision_query.motion = back
	var fits := space.cast_motion(_collision_query)
	return fits[0] if not fits.is_empty() else 1.0


func _refresh_avatar_framing() -> void:
	var feet := target.global_position
	var pivot_offset := _up * (HEIGHT - _framing.x - _tech_drop - AIM_PIVOT_DROP * _aim_blend - _landing_drop - _downed_drop())
	var body_clearance := camera.global_position.distance_to(feet + pivot_offset)
	var distance_threshold := AVATAR_SHOW_DISTANCE if _avatar_occluded else AVATAR_HIDE_DISTANCE
	var reach_threshold := AVATAR_SHOW_REACH if _avatar_occluded else AVATAR_HIDE_REACH
	var occluded := body_clearance < distance_threshold or _camera_reach < reach_threshold
	if not occluded and _camera_reach < AVATAR_FRAME_CHECK_REACH:
		# The same physical clearance can produce a much bigger silhouette
		# off-axis. Check the active projection on every look update, even
		# when a mouse turn happens before the next physics sweep.
		# Pad the root-axis estimate for the animated silhouette: the foot
		# nearest the lens, lean and hair can project past the static points.
		var head := feet + _up * (AVATAR_STANDING_HEIGHT - _framing.x + AVATAR_POSE_PADDING)
		feet -= _up * AVATAR_POSE_PADDING
		var head_behind := camera.is_position_behind(head)
		var feet_behind := camera.is_position_behind(feet)
		if head_behind != feet_behind:
			occluded = true
		elif not head_behind:
			var height := absf(camera.unproject_position(head).y - camera.unproject_position(feet).y)
			var limit := AVATAR_FRAME_SHOW if _avatar_occluded else AVATAR_FRAME_HIDE
			occluded = height > get_viewport().get_visible_rect().size.y * limit
	var weapon := String(target.get("weapon"))
	var avatar := target.get("humanoid") as Node3D
	var cloaked := is_instance_valid(avatar) and avatar.has_meta(&"gut_poncho")
	if occluded != _avatar_occluded or (occluded and (weapon != _occluded_weapon or cloaked != _occluded_cloaked)):
		_occluded_cloaked = cloaked
		_update_avatar_occlusion(occluded, weapon)


func _update_avatar_occlusion(occluded: bool, weapon: String) -> void:
	for mesh in _occluded_mesh_layers:
		if is_instance_valid(mesh):
			mesh.layers = _occluded_mesh_layers[mesh]
	_occluded_mesh_layers.clear()
	_avatar_occluded = occluded
	_occluded_weapon = weapon
	_sync_muzzle_flash_layer()
	var avatar := target.get("humanoid") as Node3D
	if not occluded or not is_instance_valid(avatar):
		return
	for child in avatar.find_children("*", "GeometryInstance3D", true, false):
		var mesh := child as GeometryInstance3D
		_occluded_mesh_layers[mesh] = mesh.layers
		mesh.layers = 1 << (LOCAL_AVATAR_OCCLUDED_LAYER - 1)


func _sync_muzzle_flash_layer() -> void:
	# A clipped third-person weapon must not leave a floating flash by the lens.
	# Tracers and impact feedback are separate and remain visible.
	if target and target.has_method("set_muzzle_flash_view_layer"):
		var layer := 1 << (LOCAL_AVATAR_OCCLUDED_LAYER - 1) if _avatar_occluded and not first_person else 1
		target.set_muzzle_flash_view_layer(layer)


func _apply_look(heading: Vector3) -> void:
	# Preserve shoulder framing without aiming at a fixed point.
	var shake := float(Settings.get_value("shake"))
	var framing_yaw := 0.0 if in_eye_view() else _shoulder_yaw() * (1.0 - smoothstep(0.0, 1.0, _to_eye))
	var sway_yaw := 0.0
	var sway_pitch := 0.0
	if _is_aiming and aim_sway > 0.0:
		sway_yaw = sin(_aim_sway_age * 1.7) * 0.006 * aim_sway
		sway_pitch = cos(_aim_sway_age * 1.3) * 0.004 * aim_sway
	var facing := Basis(_up, framing_yaw + _recoil_yaw + _shake_yaw * shake + sway_yaw) * heading
	var view_pitch := clampf(pitch + _recoil_pitch + _shake_pitch * shake + sway_pitch, -LOOK_LIMIT, LOOK_LIMIT)
	var direction := Basis(facing.cross(_up).normalized(), view_pitch) * facing
	camera.look_at(camera.global_position + direction, _up)
	if in_eye_view():
		camera.rotate_object_local(Vector3.BACK, clampf(_tilt, -TILT_MOST, TILT_MOST) * shake)
		if is_instance_valid(_view_preview):
			camera.rotate_object_local(Vector3.BACK, float(_view_preview.view_roll) * shake)
	if absf(_tech_roll + lean_roll) > 0.0001:
		camera.rotate_object_local(Vector3.BACK, _tech_roll + lean_roll)
	if target:
		target.cam_forward = heading
		if not first_person:
			_refresh_avatar_framing()
