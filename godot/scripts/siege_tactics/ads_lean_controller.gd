extends Node
## Leaning out of cover while aiming: Q to the left and E to the right. On a controller, a click
## of the left stick leans to the side of the shoulder the camera is on, and another one ends it.
##
## The eye really moves, and shots start where it is, so what can be seen past a corner can be
## hit. A wall stops it short. Once begun, a lean lasts for as long as the key is held, also when
## the sights come down. It ends at once in a sprint.
##
## While aiming, the two keys do not swap shoulders or use things. Reviving somebody still works.

const ROLL := deg_to_rad(9.0)
const REACH := 0.35
const DIP := 0.03
const CLEARANCE := 0.14  # The eye keeps this far off a wall.
const RATE := 13.0
const GUN_TILT := deg_to_rad(5.0)
const BODY_TILT := deg_to_rad(11.0)
const KEY_LEFT_LEAN := KEY_Q
const KEY_RIGHT_LEAN := KEY_E
const PAD_LEAN := JOY_BUTTON_LEFT_STICK
## open_world.gd leaves the interact key alone while anyone is in here.
const HOLDS_KEY := &"holds_interact"
const YIELDS: Array[StringName] = [&"swap_camera_shoulder", &"interact"]

## -1 is all the way to the left and 1 to the right, before walls have their say.
var amount := 0.0
## Where it is going.
var side := 0
## The metres to the side that the last look at the walls allowed.
var room := REACH

var player: CharacterBody3D
var _key_side := 0
var _pad_side := 0
var _probe := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _gun_seen := INF


func setup(who: CharacterBody3D) -> void:
	name = "AdsLeanController"
	player = who
	process_priority = 60  # After the camera has posed the gun.
	_probe.radius = CLEARANCE
	_query.shape = _probe
	_query.collision_mask = 1


func _exit_tree() -> void:
	_rest()


func can_lean() -> bool:
	return player.weapon != "" and not player.dying and player.traversal == null and not is_instance_valid(player.ride_vehicle) \
			and not player.net_sprinting and not player.chat_controls_locked and not player.overlay_locked \
			and not player.match_controls_locked and not player.fortify_lock and not Boot.map_open


func leaning() -> bool:
	return absf(amount) > 0.01


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.physical_keycode in [KEY_LEFT_LEAN, KEY_RIGHT_LEAN]:
		var way := -1 if event.physical_keycode == KEY_LEFT_LEAN else 1
		if not event.pressed:
			if _key_side == way:
				# The other key may still be down.
				_key_side = -way if _is_down(-way) and side != 0 else 0
			return
		if _taken(event) or not can_lean() or not (player.is_aiming() or side != 0):
			return
		if not event.echo:
			_key_side = way
			_pad_side = 0
			if way == 1:
				add_to_group(HOLDS_KEY)
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.button_index == PAD_LEAN and event.pressed and can_lean() and player.is_aiming():
		_pad_side = 0 if _pad_side != 0 else (-1 if Boot.camera_left_shoulder else 1)
		get_viewport().set_input_as_handled()


static func _is_down(way: int) -> bool:
	return Input.is_physical_key_pressed(KEY_LEFT_LEAN if way < 0 else KEY_RIGHT_LEAN)


# Someone who has put another of their controls on Q or E keeps it.
func _taken(event: InputEvent) -> bool:
	for action in InputMap.get_actions():
		if not String(action).begins_with("ui_") and action not in YIELDS and event.is_action(action):
			return true
	return false


func _physics_process(delta: float) -> void:
	if player == null or not is_instance_valid(player.camera_rig):
		return
	if not can_lean():
		_key_side = 0
		_pad_side = 0
	if _key_side != 0 and not _is_down(_key_side):
		_key_side = 0  # Let go of while another window had the keyboard.
	if _pad_side != 0 and not player.is_aiming():
		_pad_side = 0
	side = _key_side if _key_side != 0 else _pad_side
	var hold_e: bool = can_lean() and (bool(player.is_aiming()) or _key_side == 1)
	if hold_e and not is_in_group(HOLDS_KEY):
		add_to_group(HOLDS_KEY)
	elif not hold_e and is_in_group(HOLDS_KEY):
		remove_from_group(HOLDS_KEY)
	amount = lerpf(amount, side, 1.0 - exp(-RATE * delta))
	if side == 0 and absf(amount) < 0.004:
		amount = 0.0
	_apply()


func _apply() -> void:
	var rig: Node3D = player.camera_rig
	if amount == 0.0:
		rig.lean_offset = Vector3.ZERO
		rig.lean_roll = 0.0
		player.humanoid.rotation.z = 0.0
		player.net_lean = 0.0
		return
	var up := player.up_direction
	var across: Vector3 = player.cam_forward.cross(up).normalized() * signf(amount)
	room = clear_reach(rig._eye_point() - rig.lean_offset, across)
	var out := minf(absf(amount) * REACH, room)
	rig.lean_offset = across * out - up * DIP * out / REACH
	# Against a wall there is less of a lean to see as well.
	var shown := amount * lerpf(0.5, 1.0, room / REACH)
	rig.lean_roll = -ROLL * shown
	player.humanoid.rotation.z = -BODY_TILT * shown
	player.net_lean = shown


## How far the eye may go this way before a wall is too close.
func clear_reach(eye: Vector3, across: Vector3) -> float:
	var space := player.get_world_3d().direct_space_state
	var skip: Array[RID] = [player.get_rid()]
	_query.transform = Transform3D(Basis.IDENTITY, eye)
	_query.motion = across * REACH
	_query.exclude = skip
	var parts := space.cast_motion(_query)
	var free := REACH * (parts[0] if not parts.is_empty() else 1.0)
	# The sweep overlooks a wall that it touches to begin with. A ray does not.
	var ray := PhysicsRayQueryParameters3D.create(eye, eye + across * (REACH + CLEARANCE), 1, skip)
	var wall := space.intersect_ray(ray)
	if not wall.is_empty():
		free = minf(free, eye.distance_to(wall["position"]) - CLEARANCE)
	return clampf(free, 0.0, REACH)


## The gun cants a little further than the view does. It turns about the line of sight, so the
## sights stay on what they were on.
func _process(_delta: float) -> void:
	if player == null or not is_instance_valid(player.camera_rig) or amount == 0.0:
		_gun_seen = INF
		return
	var gun: Variant = player.camera_rig._view_preview
	if not is_instance_valid(gun) or not player.camera_rig.in_eye_view():
		return
	# The camera poses it afresh every frame. If it did not, it is canted already.
	if not is_equal_approx(gun.rotation.z, _gun_seen):
		gun.rotation.z += gun_tilt()
		_gun_seen = gun.rotation.z


func gun_tilt() -> float:
	return -GUN_TILT * amount


func _rest() -> void:
	if is_instance_valid(player) and is_instance_valid(player.camera_rig):
		player.camera_rig.lean_offset = Vector3.ZERO
		player.camera_rig.lean_roll = 0.0
		player.net_lean = 0.0
