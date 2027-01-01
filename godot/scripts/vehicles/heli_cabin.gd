extends Node
## Passenger seats, look-out cameras and seat swaps for the light utility helicopter.
## Seat 0 is the pilot. Seats 1–3 ride, shoot, rappel and drop cargo.

const Combat := preload("res://scripts/vehicles/passenger_combat.gd")
const View := preload("res://scripts/vehicles/vehicle_camera.gd")
const HeliMesh := preload("res://scripts/aircraft/helicopter_mesh.gd")

const SEATS: Array[Vector3] = [
	HeliMesh.SEAT,
	Vector3(-0.37, 0.56, -1.02),
	Vector3(-0.32, 0.62, 0.42),
	Vector3(0.32, 0.62, 0.42),
]
const EYES: Array[Vector3] = [
	Vector3(0.37, 1.28, -1.02),
	Vector3(-0.42, 1.28, -1.02),
	Vector3(-0.38, 1.32, 0.42),
	Vector3(0.38, 1.32, 0.42),
]
const CLIPS: Array[String] = ["Driving_Loop", "Sitting_Idle_Loop"]  # The pilot's, and everybody else's.
const KEPT: Array[String] = ["layer", "mask", "was_locked", "interp"]
const LOOK_YAW := 2.4
const PITCH_LOW := -1.2
const PITCH_HIGH := 0.85
const MOUSE := 0.0025

var craft: Node3D
var seats: Array[Dictionary] = [{}, {}, {}, {}]
var camera := Camera3D.new()
var local_seat := -1

var _yaw := 0.0
var _pitch := -0.08
var _shots := 0
var _fov := 0.0


func setup(heli: Node3D) -> void:
	craft = heli
	name = "HeliCabin"
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.near = 0.045
	add_child(camera)
	set_process(false)
	set_process_input(false)
	set_physics_process(true)


func occupant(seat: int) -> Node3D:
	if seat == 0 and craft and craft.pilot:
		return craft.pilot
	if seat < 0 or seat >= seats.size():
		return null
	var who: Variant = seats[seat].get("player")
	return who if is_instance_valid(who) else null


func seat_of(player: Node3D) -> int:
	if player == null:
		return -1
	if craft and craft.pilot == player:
		return 0
	# Asked many times in a frame, so it looks at the seats itself.
	for i in seats.size():
		var who: Variant = seats[i].get("player")
		if is_instance_valid(who) and who == player:
			return i
	return -1


func seat_free(seat: int) -> bool:
	return seat >= 0 and seat < seats.size() and occupant(seat) == null


func any_free() -> bool:
	for i in seats.size():
		if seat_free(i):
			return true
	return false


func aboard(player: Node3D) -> bool:
	return seat_of(player) >= 0


func anyone() -> bool:
	if craft and craft.pilot != null:
		return true
	for i in seats.size():
		if occupant(i) != null:
			return true
	return false


func preferred_seat(player: Node3D) -> int:
	if player == null or craft == null:
		return -1
	for i in seats.size():
		if seat_free(i):
			return i  # Whoever is first flies.
	return -1


## The seat of the local player, or -1.
func local_place() -> int:
	return 0 if craft.pilot != null else local_seat


# Friends, as the server says

## Sits this friend down here, or with null lets go of whoever had it.
func seat_friend(seat: int, body: Node3D) -> void:
	var had: Variant = seats[seat].get("player")
	if is_instance_valid(had) and had == body or not seats[seat].get("far", false) and not seats[seat].is_empty():
		return  # The local player's own place is settled in heli_sync.gd.
	if not seats[seat].is_empty():
		_let_friend_go(seat)
	if body == null or seat == local_place():
		return
	for i in seats.size():
		if seats[i].get("far", false) and is_same(seats[i].get("player"), body):
			_let_friend_go(i)
	seats[seat] = {"player": body, "far": true, "interp": body.physics_interpolation_mode}
	body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	body.reset_physics_interpolation()
	body.set_process(false)
	body.ride_vehicle = craft if seat > 0 else null
	for stale: String in ["net_speed", "net_sprinting", "net_tactical", "net_crouching", "net_raising"]:
		if body.get(stale) != null:
			body.set(stale, 0.0 if stale == "net_speed" else false)
	if seat == 0:
		Combat.holster(body)
	_pose(body, seat)
	if is_instance_valid(body.humanoid):
		body.humanoid.force_clip(CLIPS[mini(seat, 1)], 0.0)


func _let_friend_go(seat: int) -> void:
	var record := seats[seat]
	seats[seat] = {}
	if not is_instance_valid(record.get("player")):
		return
	var body: Node3D = record["player"]
	body.physics_interpolation_mode = record["interp"]
	body.ride_vehicle = null
	body.set_process(true)
	if is_instance_valid(body.humanoid):
		body.humanoid.transform = Transform3D.IDENTITY
		body.humanoid.pose_clip = ""
		body.humanoid.force_clip("Idle_Loop", 0.0)


func part_from_friends() -> void:
	for i in seats.size():
		if seats[i].get("far", false):
			_let_friend_go(i)


## The local player sits somewhere else than they thought, or with -1 nowhere in here.
func put_in(seat: int) -> void:
	var from := local_place()
	var who := occupant(from)
	if who == null or seat == from:
		return
	if seat >= 0:
		if seats[seat].get("far", false):
			_let_friend_go(seat)
		swap_seat(who, seat)
	elif from == 0:
		craft._release(craft._way_out())
	else:
		leave_seat(who)


func sit(player: Node3D, seat: int) -> bool:
	if player == null or not seat_free(seat) or seat_of(player) >= 0:
		return false
	if player.get("dying") == true:
		return false
	if seat == 0:
		return craft.board_pilot(player)
	var record := {
		"player": player,
		"layer": player.collision_layer if player is CollisionObject3D else 0,
		"mask": player.collision_mask if player is CollisionObject3D else 0,
		"weapon": String(player.get("weapon")) if player.get("weapon") != null else "",
		"was_locked": player.match_controls_locked if player.get("match_controls_locked") != null else false,
		"interp": player.physics_interpolation_mode,
	}
	player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.reset_physics_interpolation()
	if player is CollisionObject3D:
		player.collision_layer = 0
		player.collision_mask = 0
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO
	Combat.hold_weapon(player, record["weapon"])
	Combat.arm(player, craft)
	seats[seat] = record
	_pose(player, seat)
	var human: Variant = player.get("humanoid")
	if is_instance_valid(human):
		human.pose_clip = "Sitting_Idle_Loop"
		human.force_clip("Sitting_Idle_Loop", 0.0)
	if _is_local(player):
		_open_view(player, seat)
	craft.boarded.emit(player)
	return true


func leave_seat(player: Node3D, keep_airborne := false) -> bool:
	var seat := seat_of(player)
	if seat < 0:
		return false
	if seat == 0:
		if keep_airborne:
			return _drop_pilot_to_rope()
		return craft.leave()
	var record := seats[seat]
	seats[seat] = {}
	if _is_local(player):
		_close_view()
	if not keep_airborne:
		_restore(player, record, craft._way_out() if craft.has_method("_way_out") else player.global_position)
	else:
		Combat.disarm(player)
		player.physics_interpolation_mode = int(record.get("interp", Node.PHYSICS_INTERPOLATION_MODE_INHERIT))
		player.reset_physics_interpolation()
		var human: Variant = player.get("humanoid")
		if is_instance_valid(human):
			human.pose_clip = ""
	craft.left.emit(player)
	return true


func swap_seat(player: Node3D, wanted: int) -> bool:
	var from := seat_of(player)
	if from < 0 or wanted == from or not seat_free(wanted):
		return false
	if from == 0:
		var kept := String(player.get("weapon")) if player.get("weapon") != null else String(craft._record.get("weapon", ""))
		if kept == "" and craft._record.get("weapon", "") != "":
			kept = String(craft._record["weapon"])
		var before: Dictionary = craft._record.duplicate()
		if not _drop_pilot_to_rope():
			return false
		Combat.hold_weapon(player, kept)
		if not sit(player, wanted):
			return false
		# Getting out gives back what they had on foot, and not what a pilot has.
		for what: String in KEPT:
			seats[wanted][what] = before[what]
		return true
	var record := seats[from]
	seats[from] = {}
	if wanted == 0:
		if _is_local(player):
			_close_view()
		Combat.disarm(player)
		var held := Combat.holster(player)
		if not craft.board_pilot(player):
			return false
		for what: String in KEPT:
			craft._record[what] = record[what]
		craft._record["weapon"] = held if held != "" else record["weapon"]
		return true
	seats[wanted] = record
	_pose(player, wanted)
	if _is_local(player):
		local_seat = wanted
		_yaw = 0.0
	craft.left.emit(player)
	craft.boarded.emit(player)
	return true


func cycle_seat(player: Node3D) -> bool:
	var from := seat_of(player)
	if from < 0:
		return false
	for step in range(1, seats.size() + 1):
		var wanted := (from + step) % seats.size()
		if seat_free(wanted) and swap_seat(player, wanted):
			return true
	return false


func pose_riders() -> void:
	if craft == null:
		return
	# The local pilot is seated in helicopter.gd.
	for i in range(int(craft.pilot != null), seats.size()):
		var who := occupant(i)
		if who:
			_pose(who, i)
			if seats[i].get("far", false):
				who.tick_seated()
			if who.get("hurt_flash") != null:
				who.hurt_flash = maxf(0.0, who.hurt_flash - get_physics_process_delta_time())


func _physics_process(_delta: float) -> void:
	if craft == null:
		return
	for i in range(1, seats.size()):
		var who := occupant(i)
		if who and not seats[i].get("far", false) and who.get("dying") == true:
			leave_seat(who)


func finish_frame(delta: float) -> void:
	if local_seat < 1:
		return
	var who := occupant(local_seat)
	if who == null:
		return
	_look_with_pad(who, delta)
	_follow_camera(who, delta)
	if int(who.get("shots_fired")) > _shots:
		Combat.kick_camera(camera, 1.0)
		_shots = int(who.get("shots_fired"))


func _input(event: InputEvent) -> void:
	if local_seat < 1 or craft == null or Boot.map_open:
		return
	var who := occupant(local_seat)
	if who == null:
		return
	if event is InputEventMouseMotion:
		var motion: Vector2 = event.screen_relative
		var turn := MOUSE * float(Settings.get_value("look_sens"))
		_turn(Vector2(motion.x, motion.y * (-1.0 if bool(Settings.get_value("invert_y")) else 1.0)) * turn)
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo():
		return
	var key: int = event.physical_keycode if event is InputEventKey else KEY_NONE
	if event is InputEventJoypadButton:
		# X, Y and the shoulders are still for the gun in hand.
		key = {JOY_BUTTON_DPAD_LEFT: KEY_G, JOY_BUTTON_DPAD_DOWN: KEY_F, JOY_BUTTON_DPAD_RIGHT: KEY_C}.get(event.button_index, KEY_NONE)
	if key in [KEY_1, KEY_KP_1]:
		swap_seat(who, 0)
	elif key in [KEY_2, KEY_KP_2]:
		swap_seat(who, 1)
	elif key in [KEY_3, KEY_KP_3]:
		swap_seat(who, 2)
	elif key in [KEY_4, KEY_KP_4]:
		swap_seat(who, 3)
	elif key == KEY_C and Combat.swap_safe(craft.velocity.length()):
		cycle_seat(who)
	elif event.is_action_pressed("interact"):
		if craft.can_leave():
			leave_seat(who)
		elif craft.rope and craft.rope.deployed:
			craft.rope.rappel(who)
		elif craft.hud:
			craft.hud.note("FLY LOW AND SLOW TO GET OUT")
	elif key == KEY_G:
		if craft.rope:
			craft.rope.toggle()
	elif key == KEY_F:
		if craft.rope:
			if not craft.rope.deployed:
				craft.rope.deploy()
			craft.rope.rappel(who)
	elif key == KEY_B:
		if craft.cargo:
			craft.cargo.drop()
	else:
		return
	get_viewport().set_input_as_handled()


func _turn(by: Vector2) -> void:
	_yaw = clampf(_yaw - by.x, -LOOK_YAW, LOOK_YAW)
	_pitch = clampf(_pitch - by.y, PITCH_LOW, PITCH_HIGH)


func _look_with_pad(who: Node3D, delta: float) -> void:
	if Boot.map_open or who.get("chat_controls_locked") == true or who.get("overlay_locked") == true:
		return
	var stick := Vector2(
		Input.get_action_raw_strength("pad_look_right") - Input.get_action_raw_strength("pad_look_left"),
		Input.get_action_raw_strength("pad_look_down") - Input.get_action_raw_strength("pad_look_up"))
	var inner := clampf(float(Settings.get_value("pad_deadzone_min")), 0.0, 0.95)
	if stick.length() <= inner:
		return
	stick = stick.normalized() * minf((stick.length() - inner) / (1.0 - inner), 1.0) * View.PAD_SPEED * 0.7 * delta
	_turn(Vector2(stick.x * float(Settings.get_value("pad_horizontal")), stick.y * float(Settings.get_value("pad_vertical")) * (-1.0 if bool(Settings.get_value("pad_invert_y")) else 1.0)))


func _open_view(player: Node3D, seat: int) -> void:
	local_seat = seat
	_yaw = 0.0
	_pitch = -0.08
	_shots = int(player.get("shots_fired")) if player.get("shots_fired") != null else 0
	var before := get_viewport().get_camera_3d()
	if before and before != camera:
		camera.cull_mask = before.cull_mask
		camera.far = before.far
		camera.environment = before.environment
		camera.attributes = before.attributes
	var rig: Variant = player.get("camera_rig")
	if is_instance_valid(rig):
		rig.set_process(false)
		rig.set_physics_process(false)
		rig.visible = false
	camera.make_current()
	set_process_input(true)
	if craft.hud:
		craft.hud.begin(craft)
	_follow_camera(player, 0.0)


func _close_view() -> void:
	set_process_input(false)
	camera.current = false
	local_seat = -1
	if craft.hud and craft.pilot == null:
		craft.hud.end()


func _follow_camera(player: Node3D, delta: float) -> void:
	var eye: Vector3 = craft.model.global_transform * craft.model.hub.transform * EYES[local_seat]
	var basis := craft.global_basis.orthonormalized()
	var look := basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	camera.global_transform = Transform3D(look, eye)
	var aiming: bool = player.has_method("is_aiming") and player.is_aiming()
	var wide := float(Settings.get_value("fov_first"))
	var want := Combat.ads_fov(wide, aiming)
	_fov = want if _fov == 0.0 else lerpf(_fov, want, 1.0 - exp(-delta * 8.0))
	camera.fov = _fov
	var human: Variant = player.get("humanoid")
	if is_instance_valid(human):
		human.visible = false


func _pose(player: Node3D, seat: int) -> void:
	var at: Transform3D = craft.model.global_transform * craft.model.hub.transform * Transform3D(Basis.IDENTITY, SEATS[seat])
	player.global_transform = at
	player.force_update_transform()
	var human: Variant = player.get("humanoid")
	if is_instance_valid(human):
		human.transform = Transform3D.IDENTITY
		human.pose_clip = CLIPS[mini(seat, 1)]


func _restore(player: Node3D, record: Dictionary, spot: Vector3) -> void:
	Combat.disarm(player)
	player.physics_interpolation_mode = int(record.get("interp", Node.PHYSICS_INTERPOLATION_MODE_INHERIT))
	player.set_physics_process(true)
	player.set_process(true)
	if player.get("match_controls_locked") != null:
		player.match_controls_locked = record.get("was_locked", false)
	if spot.is_finite() and player.is_inside_tree():
		player.global_position = spot
		if player is CharacterBody3D:
			player.velocity = Vector3.ZERO
		player.force_update_transform()
		player.reset_physics_interpolation()
	if player is CollisionObject3D:
		player.collision_layer = int(record.get("layer", 1))
		player.collision_mask = int(record.get("mask", 1))
	var human: Variant = player.get("humanoid")
	if is_instance_valid(human):
		human.visible = true
		human.transform = Transform3D.IDENTITY
		human.pose_clip = ""
		human.force_clip("Idle_Loop", 0.0)
	Combat.hold_weapon(player, String(record.get("weapon", "")))
	if _is_local(player):
		View.hand_back(player, -craft.global_basis.z)


func _drop_pilot_to_rope() -> bool:
	var player: Node3D = craft.pilot
	if player == null:
		return false
	# Park the flight controls, keep the machine in the air, free the stick.
	craft.pilot = null
	craft.autopilot = []
	craft.set_process_input(false)
	if craft.hud:
		craft.hud.end()
	craft._camera.current = false
	Combat.disarm(player)
	player.physics_interpolation_mode = int(craft._record.get("interp", Node.PHYSICS_INTERPOLATION_MODE_INHERIT))
	player.reset_physics_interpolation()
	var human: Variant = player.get("humanoid")
	if is_instance_valid(human):
		human.pose_clip = ""
	return true


func _is_local(player: Node3D) -> bool:
	return player != null and (player.is_in_group("local_player") or player.get("camera_rig") != null)
