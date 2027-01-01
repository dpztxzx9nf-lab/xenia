extends CharacterBody3D
## One light utility helicopter. world_aircraft.gd parks it, says when someone may get in and
## tells it about the ground; this flies it, seats the pilot and looks after their view.
##
## The rotor pushes along its own mast, so leaning the machine is what moves it. The pilot asks
## for a climb, a lean or a turn, and a small autopilot works the controls to get there: with the
## keys released it levels off, slows to a hover and holds its height.

signal boarded(player: Node3D)
signal left(player: Node3D)
signal crashed(speed: float)

const Aim := preload("res://scripts/aim_use.gd")
const HeliMesh := preload("res://scripts/aircraft/helicopter_mesh.gd")
const Sound := preload("res://scripts/aircraft/helicopter_audio.gd")
const View := preload("res://scripts/vehicles/vehicle_camera.gd")  # For giving the view back.
const Dust := preload("res://scripts/vehicles/vehicle_dust.gd")  # For its puffs and tints.
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Trunk := preload("res://scripts/vehicles/vehicle_trunk.gd")
const DamageFx := preload("res://scripts/vehicles/vehicle_damage_fx.gd")
const Sync := preload("res://scripts/aircraft/heli_sync.gd")

const GRAVITY := 9.81
const LIFT_MOST := 1.75 * GRAVITY  # What the rotor can do at full speed and full collective.
const LIFT_RPM := 0.76  # Below this it cannot leave the ground.
const SPOOL_UP := 0.305  # Share of full speed gained in a second: about 2.5 s to lift off.
const SPOOL_DOWN := 0.16
const CLIMB := 8.0
const SINK := 7.0
const PITCH_FORWARD := 0.42
const PITCH_BACK := 0.30
const BANK_MOST := 0.62
const BANK_BY_HAND := 0.24
const TURN_SLOW := 1.25  # Radians a second in the hover, and at speed.
const TURN_FAST := 0.60
const TOP_SPEED := 56.0
const BACKWARDS := 12.0
const DRAG := 0.018
const DRAG_FAST := 0.0011
const KEEL := 0.9  # How firmly the air stops it sliding sideways.
const CUSHION := 0.22  # Extra lift right at the ground, from the air caught underneath.
const CUSHION_DEEP := 2.6
const WASH_BELOW := 12.0
const LOOK_DOWN := 60.0
const FEEL_NEAR := 120.0  # One that a friend flies blows up dust for whoever is nearer than this.
const OUT_BELOW := 3.0
const OUT_SPEED := 4.0
const DEEP_WATER := 1.1
## The ends of the skids, where it stands.
const FEET: Array[Vector3] = [Vector3(-1.08, 0, -1.72), Vector3(1.08, 0, -1.72), Vector3(-1.08, 0, 1.36), Vector3(1.08, 0, 1.36)]
const HULL := [
	[Vector3(1.56, 1.45, 3.5), Vector3(0, 1.30, -0.55)], [Vector3(0.8, 0.55, 3.0), Vector3(0, 2.2, 0.6)],
	[Vector3(0.36, 0.42, 4.6), Vector3(0, 1.74, 3.9)], [Vector3(2.1, 0.8, 0.6), Vector3(0, 1.78, 4.8)],
	[Vector3(0.5, 2.0, 1.4), Vector3(-0.1, 2.05, 6.4)],
	[Vector3(0.14, 0.30, 3.0), Vector3(-1.0, 0.30, -0.2)], [Vector3(0.14, 0.30, 3.0), Vector3(1.0, 0.30, -0.2)],
]
const CHASE_BACK := 9.6
const CHASE_UP := 2.9
const REST_PITCH := -0.16
const RECENTRE_AFTER := 1.8

## What it runs on and carries, as in vehicle_profiles.gd. A full tank is about ten minutes of flying.
const PLAN := {"title": "HELICOPTER", "tank": 160.0, "burn": [0.05, 0.27, 0.0], "trunk": 10, "engine_at": Vector3(0, 2.62, 1.0)}
const HARD_WORK := 0.8  # The collective at which it burns the most.
## With a dead engine the air rushing up through the rotor keeps it turning, and it glides down.
const GLIDE_RPM := 0.88
const GLIDE_SINK := 5.0
const GLIDE_FLARE := 2.6  # Pulling the lever up slows the fall to this.
const GLIDE_SPEED := 24.0
const DENT_FROM := 4.0  # Metres a second into something solid.
const DENT := 2.4  # Percent for each metre a second above that.
const SHOT_DENT := 0.8
## The cargo doors, behind the cabin on both sides: from the middle outwards, and along it.
const CARGO := Rect2(0.5, 0.35, 2.2, 2.2)

## Setup, before adding it.
var id := ""
var livery := "desert_rescue"
## Called with a place in the scene. height_of returns the ground there when no ray can find it,
## water_of the top of the water or -INF, tint_of what the ground's dust looks like.
var height_of: Callable
var water_of: Callable
var tint_of: Callable
var speed_limit := TOP_SPEED
var hud: CanvasLayer

var sync := Sync.new()  # Who flies it in an online world.
var pilot: Node3D  # In this game. A friend at the stick is in the cabin's first seat.
var ride: Node
var cabin: Node
var rope: Node
var cargo: Node
var fuel := 100.0  # Percent.
var fuel_max := 100.0
var health := 100.0  # Of the engine.
var health_max := 100.0
var damage_scale := 1.0
var ram_power := 1.0
var condition := Condition.new()
var trunk := Trunk.new(PLAN["trunk"])
## Set where someone answers the key at the cargo doors.
var rear_is_cargo := false
var rpm := 0.0
var engine_on := false
var collective := 0.0
var altitude := 0.0  # Metres from the skids to whatever is below them.
var grounded := true
var on_water := false
var searchlight_on := false
var model: HeliMesh
## For tests: used instead of the keyboard. [lift, pitch, yaw, bank], each -1 to 1. Up, nose down,
## left and right are positive.
var autopilot: Array = []

var _sound := Sound.new()
var _damage := DamageFx.new()
var _dust: CPUParticles3D
var _dust_fine: CPUParticles3D
var _camera := Camera3D.new()
var _disc_shape: CollisionShape3D
var _want := [0.0, 0.0, 0.0, 0.0]
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _pitch_rate := 0.0
var _roll_rate := 0.0
var _yaw_rate := 0.0
var _slope := Vector3.UP
var _record: Dictionary = {}
var _before := Transform3D.IDENTITY
var _now := Transform3D.IDENTITY
var _ray := PhysicsRayQueryParameters3D.new()
var _clock := 0.0
var _squat := 0.0
var _squat_rate := 0.0
var _crash_wait := 0.0
## The pilot's view.
var _look_yaw := 0.0
var _look_pitch := REST_PITCH
var _untouched := 0.0
var _chase := Vector3.FORWARD
var _chase_reach := 1.0
var _lag := Vector3.ZERO
var _fov := 0.0
var _jolt := 0.0
var _pad_armed := false
var _sweep := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	add_to_group("aircraft")
	sync.craft = self
	motion_mode = MOTION_MODE_FLOATING
	safe_margin = 0.015
	wall_min_slide_angle = 0.0
	collision_layer = 1
	collision_mask = 1
	for part: Array in HULL:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[0]
		shape.shape = box
		shape.position = part[1]
		add_child(shape)
	# The blades keep their distance from walls, but only in flight: nobody bumps a parked rotor.
	_disc_shape = CollisionShape3D.new()
	var disc := CylinderShape3D.new()
	disc.radius = HeliMesh.ROTOR_RADIUS
	disc.height = 0.3
	_disc_shape.shape = disc
	_disc_shape.position = HeliMesh.MAST
	_disc_shape.disabled = true
	add_child(_disc_shape)
	_ray.collision_mask = 1
	_ray.exclude = [get_rid()]
	model = HeliMesh.new(livery)
	model.top_level = true
	add_child(model)
	_sound.position = Vector3(0, 2.4, 0.4)
	model.add_child(_sound)
	_damage.position = PLAN["engine_at"]
	model.hub.add_child(_damage)
	_build_dust()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.top_level = true
	add_child(_camera)
	var ball := SphereShape3D.new()
	ball.radius = 0.3
	_sweep.shape = ball
	_sweep.collision_mask = 1
	_sweep.exclude = [get_rid()]
	var late := Late.new()
	late.craft = self
	add_child(late)
	set_process_input(false)
	settle()


func _exit_tree() -> void:
	if pilot:
		_release(Vector3.INF)


## Starts again from where it was put: standing still, flat on whatever is under the skids.
func settle() -> void:
	velocity = Vector3.ZERO
	_yaw = global_basis.get_euler().y
	_pitch = 0.0
	_roll = 0.0
	_pitch_rate = 0.0
	_roll_rate = 0.0
	_yaw_rate = 0.0
	collective = 0.0
	# Twice: once to find the slope, and once to stand on it.
	for i in 3:
		_feel_ground()
		_lie_on(_slope, 1.0)
		global_position.y -= _feel_ground()
	altitude = 0.0
	grounded = true
	force_update_transform()
	_now = global_transform.orthonormalized()
	_before = _now
	model.global_transform = _now


## Stopped, with nobody in it: it needs no thinking about.
func parked() -> bool:
	return not anyone_aboard() and grounded and rpm <= 0.0 and not engine_on


func anyone_aboard() -> bool:
	if pilot != null:
		return true
	return cabin != null and cabin.anyone()


## The floating origin moved. The same flight goes on somewhere else.
func shift_world(by: Vector3) -> void:
	global_position += by
	_before.origin += by
	_now.origin += by
	model.global_position += by
	force_update_transform()
	if pilot:
		_seat_pilot(model.global_transform * model.hub.transform)
	if cabin:
		cabin.pose_riders()


## Somebody else, such as the server, decided the pilot is elsewhere. The helicopter goes too.
func move_to(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	force_update_transform()
	_now = global_transform.orthonormalized()
	_before = _now


# Getting in and out

func in_reach(player: Node3D) -> bool:
	return seat_aimed(player) >= 0 and Aim.is_for(self, Aim.at_craft(self, player))


## 0 if this player aims at it and could get in, whoever has the key, or -1.
func seat_aimed(player: Node3D) -> int:
	if not is_instance_valid(player) or cabin != null and not cabin.any_free() or cabin == null and pilot != null:
		return -1
	return -1 if Aim.at_craft(self, player) == null or rear_is_cargo and aims_cargo(player) or care_first(player) else 0


func board(player: Node3D) -> bool:
	if player == null or player.get("dying") == true:
		return false
	if cabin != null:
		var seat: int = cabin.preferred_seat(player)
		if seat < 0:
			return false
		if seat == 0:
			return board_pilot(player)
		return cabin.sit(player, seat)
	return board_pilot(player)


func enter_seat(player: Node3D, seat: int) -> bool:
	if cabin != null:
		return cabin.sit(player, seat) if seat > 0 else board_pilot(player)
	return board_pilot(player) if seat == 0 else false


func board_pilot(player: Node3D) -> bool:
	if pilot != null or player == null or player.get("dying") == true:
		return false
	pilot = player
	if player.get("ride_vehicle") != null:
		player.ride_vehicle = null
	_record = {"layer": player.collision_layer, "mask": player.collision_mask, "weapon": String(player.weapon), "was_locked": player.match_controls_locked, "interp": player.physics_interpolation_mode}
	player.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.reset_physics_interpolation()
	player.collision_layer = 0
	player.collision_mask = 0
	player.velocity = Vector3.ZERO
	player._set_weapon("")
	if player.humanoid:
		player.humanoid.put_away()
	player.match_controls_locked = true
	for stale: String in ["net_speed", "net_sprinting", "net_tactical", "net_crouching", "net_raising"]:
		player.set(stale, 0.0 if stale == "net_speed" else false)
	player.set_physics_process(false)
	engine_on = fuel > 0.0
	_seat_pilot(model.global_transform * model.hub.transform)
	if is_instance_valid(player.humanoid):
		player.humanoid.pose_clip = "Driving_Loop"
		player.humanoid.force_clip("Driving_Loop", 0.0)
		player.humanoid.visible = true
	_open_view()
	if hud:
		hud.begin(self)
	boarded.emit(player)
	return true


## Low and slow enough to step out, with something to stand on.
func can_leave() -> bool:
	if grounded and (not on_water or fuel <= 0.0):
		return true  # Out of fuel on the water there is nothing else left to do.
	return altitude < OUT_BELOW and velocity.length() < OUT_SPEED and not _over_deep_water()


func leave() -> bool:
	if pilot != null:
		_release(_way_out())
		return true
	if cabin != null:
		for i in range(1, 4):
			var who: Node3D = cabin.occupant(i)
			if who != null and cabin._is_local(who):
				return cabin.leave_seat(who)
	return false


func leave_seat(player: Node3D, keep_airborne := false) -> bool:
	if cabin != null:
		return cabin.leave_seat(player, keep_airborne)
	if player == pilot:
		return leave()
	return false


func _over_deep_water() -> bool:
	return water_of.is_valid() and float(water_of.call(global_position)) - _bed_under(global_position) > DEEP_WATER


func _bed_under(at: Vector3) -> float:
	return float(height_of.call(at)) if height_of.is_valid() else at.y


func _release(spot: Vector3) -> void:
	var player := pilot
	pilot = null
	autopilot = []
	set_process_input(false)
	if hud:
		hud.end()
	_camera.current = false
	if not is_instance_valid(player):
		return
	player.physics_interpolation_mode = int(_record.get("interp", Node.PHYSICS_INTERPOLATION_MODE_INHERIT))
	player.set_physics_process(true)
	if player.get("ride_vehicle") != null:
		player.ride_vehicle = null
	player.match_controls_locked = _record["was_locked"]
	if spot.is_finite() and player.is_inside_tree():
		player.global_position = spot
		player.velocity = Vector3.ZERO
		Boot.face_direction(player, Vector3.UP, _nose())
		player.force_update_transform()
		player.reset_physics_interpolation()
	player.collision_layer = _record["layer"]
	player.collision_mask = _record["mask"]
	if is_instance_valid(player.humanoid):
		player.humanoid.visible = true
		player.humanoid.transform = Transform3D.IDENTITY
		player.humanoid.pose_clip = ""
		player.humanoid.force_clip("Idle_Loop", 0.0)
	if String(_record["weapon"]) != "":
		player._set_weapon(_record["weapon"])
	View.hand_back(player, _nose())
	left.emit(player)


## Beside the skids, on the pilot's side first, wherever there is room to stand.
func _way_out() -> Vector3:
	var person := CapsuleShape3D.new()
	person.radius = 0.32
	person.height = 1.7
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = person
	room.collision_mask = 1
	room.exclude = [get_rid()] + _riders()
	var space := get_world_3d().direct_space_state
	var flat := Transform3D(Basis(Vector3.UP, _yaw), global_position)
	for spot: Vector3 in [
		Vector3(1.75, 0, -0.7), Vector3(-1.75, 0, -0.7), Vector3(1.75, 0, 0.5), Vector3(-1.75, 0, 0.5),
		Vector3(2.4, 0, -0.7), Vector3(-2.4, 0, -0.7), Vector3(0, 0, -3.6), Vector3(3.2, 0, 0), Vector3(-3.2, 0, 0),
	]:
		var at := flat * spot
		var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * (OUT_BELOW + 3.0), 1, room.exclude)
		var hit := space.intersect_ray(down)
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.6:
			continue
		at = hit["position"] + Vector3.UP * 0.06
		room.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95)
		var way := PhysicsRayQueryParameters3D.create(global_position + global_basis.y * 1.3, at + Vector3.UP, 1, room.exclude)
		if space.intersect_shape(room, 1).is_empty() and space.intersect_ray(way).is_empty():
			return at
	var here := flat * Vector3(1.75, 0, -0.7)
	return Vector3(here.x, maxf(_bed_under(here) + 0.1, here.y), here.z)


# Fuel, wear and the cargo bay

func class_title() -> String:
	return PLAN["title"]


func get_fuel_pct() -> float:
	return fuel


## Pours in some percent of a tank. Returns how much went in. A pilot's engine then starts again.
func add_fuel(amount: float) -> float:
	var had := fuel
	fuel = clampf(fuel + maxf(0.0, amount), 0.0, fuel_max)
	if pilot and fuel > 0.0:
		engine_on = true
	return fuel - had


func refuel(percent: float) -> void:
	add_fuel(percent)


func is_fuel_full() -> bool:
	return fuel >= fuel_max - (100.0 - Condition.FULL)


func is_fuel_empty() -> bool:
	return fuel <= 0.0


func is_fuel_low() -> bool:
	return fuel < Condition.LOW * fuel_max / 100.0


func get_engine_health_pct() -> float:
	return health


func apply_vehicle_damage(amount: float) -> void:
	if sync.following:
		sync.struck(amount)  # Whoever flies it, or the server, takes it off.
		return
	health = Condition.worn(health, amount * damage_scale)


func repair_vehicle(amount: float) -> float:
	var had := health
	health = clampf(health + maxf(0.0, amount), 0.0, health_max)
	return health - had


func shot_hit(amount: float, _at: Vector3 = Vector3.INF) -> void:
	apply_vehicle_damage(amount * SHOT_DENT)


func needs_care() -> bool:
	return health < Condition.FULL


func care_first(player: Node3D) -> bool:
	var look := Aim.at_craft(self, player) if needs_care() else null
	return look != null and look.spot_in(global_transform).z < -1.2


## The hold behind the doors is what this player aims at.
func aims_cargo(player: Node3D) -> bool:
	if pilot != null or not grounded:
		return false
	var look := Aim.at_craft(self, player)
	if look == null:
		return false
	var spot: Vector3 = look.spot_in(global_transform)
	return spot.z > CARGO.position.y and spot.z < CARGO.end.y


func field_repair_step(delta: float) -> float:
	if not needs_care():
		return 0.0
	health = minf(health_max, health + delta * 28.0)
	return 1.0 if health >= health_max else health / health_max


func stop_field_repair() -> void:
	pass


func status_label() -> String:
	return condition.status(fuel, health)


## The engine is dead and it is on its way down.
func gliding() -> bool:
	return fuel <= 0.0 and not grounded


## 0 for its pilot, 1–3 for passengers, and -1 for everyone else.
func seat_of(player: Node3D) -> int:
	if cabin != null:
		return cabin.seat_of(player)
	return 0 if player != null and player == pilot else -1


func up_way() -> Vector3:
	return Vector3.UP


## How far someone stands from the cabin, on the level.
func hull_gap(player: Node3D) -> float:
	var spot := global_transform.affine_inverse() * player.global_position
	if absf(spot.y) > 1.8:
		return INF
	return Vector2(absf(spot.x) - 1.0, maxf(spot.z - 2.4, -spot.z - 2.6)).max(Vector2.ZERO).length()


func filler_place() -> Transform3D:
	return global_transform * Transform3D(Basis.IDENTITY, Vector3(-1.02, 1.5, 0.95))


## Burns what the flying costs. Nothing is used with nobody aboard.
func _tick_fuel(delta: float) -> void:
	if not anyone_aboard() or not engine_on:
		condition.rest()
		return
	fuel = maxf(0.0, fuel - Condition.burn(PLAN, 0.0 if grounded else collective / HARD_WORK) * delta)
	if condition.tick(delta, fuel):
		_damage.cough()
	if fuel <= 0.0:
		engine_on = false
		condition.rest()
		_damage.cough()
		if hud:
			hud.note("OUT OF FUEL" if grounded else "ENGINE OUT  ·  GLIDE DOWN AND FLARE")


# Controls

## No map, chat or menu is in the way.
func controls_free() -> bool:
	if pilot == null or Boot.map_open or pilot.get("chat_controls_locked") == true:
		return false
	return DisplayServer.get_name() == "headless" or Input.mouse_mode == Boot.gameplay_mouse_mode()


func _read_controls() -> void:
	_want.fill(0.0)
	if pilot == null:
		# Passengers keep a hover. An empty machine left in the air comes down by itself.
		if anyone_aboard() and not grounded:
			return
		if engine_on:
			_want[0] = -0.45
		return
	if not autopilot.is_empty():
		for i in 4:
			_want[i] = clampf(float(autopilot[i]), -1.0, 1.0)
		return
	if not controls_free():
		return
	var up := Input.get_action_strength("jump")
	var down := maxf(Input.get_action_strength("crouch"), float(Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C)))
	var bank := float(Input.is_physical_key_pressed(KEY_Z)) - float(Input.is_physical_key_pressed(KEY_Q))
	for pad in Input.get_connected_joypads():
		up = maxf(up, _trigger(pad, JOY_AXIS_TRIGGER_RIGHT))
		down = maxf(down, _trigger(pad, JOY_AXIS_TRIGGER_LEFT))
		bank += float(Input.is_joy_button_pressed(pad, JOY_BUTTON_RIGHT_SHOULDER)) - float(Input.is_joy_button_pressed(pad, JOY_BUTTON_LEFT_SHOULDER))
	_want[0] = up - down
	_want[1] = Input.get_axis("move_back", "move_forward")
	_want[2] = Input.get_axis("move_right", "move_left")
	_want[3] = clampf(bank, -1.0, 1.0)
	# Looking a little aside while flying on brings the nose round after the eyes.
	if _want[2] == 0.0 and _want[1] > 0.0 and absf(_look_yaw) < 1.2 and _untouched < RECENTRE_AFTER:
		_want[2] = clampf(_look_yaw * 0.6, -0.4, 0.4)


static func _trigger(pad: int, axis: JoyAxis) -> float:
	var pull := Input.get_joy_axis(pad, axis)
	return pull if pull > 0.08 else 0.0


func _input(event: InputEvent) -> void:
	if not controls_free():
		return
	if event is InputEventMouseMotion:
		var motion: Vector2 = event.screen_relative
		var rig: Variant = pilot.get("camera_rig")
		if Input.mouse_mode == Input.MOUSE_MODE_CONFINED_HIDDEN and is_instance_valid(rig):
			motion = rig._remote_pointer_motion(event)
		var turn := View.MOUSE_SENSITIVITY * float(Settings.get_value("look_sens"))
		_look(-motion.x * turn, -motion.y * turn * (-1.0 if bool(Settings.get_value("invert_y")) else 1.0))
	elif not event.is_pressed() or event.is_echo():
		return
	elif event.is_action_pressed("interact"):
		if can_leave():
			leave()
		elif hud:
			hud.note("LAND ON SOLID GROUND TO GET OUT" if altitude < OUT_BELOW and _over_deep_water() else "FLY LOW AND SLOW TO GET OUT")
	elif (event is InputEventKey and event.physical_keycode == KEY_L) or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_DPAD_RIGHT):
		toggle_searchlight()
	elif event is not InputEventMouseButton:
		return  # Everything else, F included, is still for whoever wants it.
	get_viewport().set_input_as_handled()


func toggle_searchlight() -> void:
	show_light(not searchlight_on)
	WorldSfx.play_2d("ui_click", -12.0)


func show_light(on: bool) -> void:
	searchlight_on = on
	model.show_searchlight(on)


# Flown in another game, see heli_sync.gd

## It was following and is flown here from now on, just as it is.
func take_over() -> void:
	var lies := global_basis.get_euler()
	_pitch = lies.x
	_yaw = lies.y
	_roll = lies.z
	_pitch_rate = 0.0
	_roll_rate = 0.0
	_yaw_rate = 0.0
	if pilot != null:
		engine_on = fuel > 0.0


func fly_along(at: Transform3D, speed: Vector3, turning: float, pull: float, stands: bool) -> void:
	var far := at.origin.distance_to(global_position) > Sync.JUMP
	_yaw = at.basis.get_euler().y
	_roll = at.basis.get_euler().z
	global_transform = at
	velocity = speed
	rpm = turning
	collective = pull
	grounded = stands
	_disc_shape.disabled = true
	if far:
		_now = at
		_before = at
	var seen := get_viewport().get_camera_3d()
	if stands:
		altitude = 0.0
	elif seen and seen.global_position.distance_squared_to(at.origin) < FEEL_NEAR * FEEL_NEAR:
		altitude = maxf(_feel_ground(), 0.0)
	else:
		altitude = INF


func stand_at(at: Transform3D) -> void:
	velocity = Vector3.ZERO
	rpm = 0.0
	collective = 0.0
	engine_on = false
	grounded = true
	altitude = 0.0
	if at.origin.distance_to(global_position) < 0.02 and at.basis.is_equal_approx(global_basis):
		return
	global_transform = at
	settle()


## It ran into something over there. It is heard when it is seen here.
func knocked_about(after: float) -> void:
	get_tree().create_timer(after, false).timeout.connect(func() -> void:
		_jolt = 0.05
		WorldSfx.play_3d("impact_steel", global_position, -2.0, 70.0, 8.0))


func _riders() -> Array[RID]:
	var found: Array[RID] = []
	for seat in 4:
		var who: Node3D = cabin.occupant(seat) if cabin != null else pilot if seat == 0 else null
		if who is CollisionObject3D:
			found.append((who as CollisionObject3D).get_rid())
	return found


# Flying

func _nose() -> Vector3:
	return -Basis(Vector3.UP, _yaw).z


func _physics_process(delta: float) -> void:
	_clock += delta
	_crash_wait = maxf(0.0, _crash_wait - delta)
	_before = _now
	if pilot != null:
		if not is_instance_valid(pilot):
			pilot = null
		elif pilot.get("dying") == true:
			leave()
		else:
			# Their own walking step normally fades these.
			pilot.hurt_flash = maxf(0.0, pilot.hurt_flash - delta)
			pilot.hit_marker = maxf(0.0, float(pilot.hit_marker) - delta)
	if sync.step(delta):
		_now = global_transform.orthonormalized()
		return
	if parked():
		return
	_read_controls()
	if not anyone_aboard() and grounded:
		engine_on = false
	_tick_fuel(delta)
	var turning := 1.0 if engine_on else 0.0
	if gliding() and rpm > 0.4:
		turning = GLIDE_RPM
	rpm = move_toward(rpm, turning, delta * (SPOOL_UP if turning > rpm else SPOOL_DOWN))
	_disc_shape.disabled = not anyone_aboard() or grounded
	_fly(delta)
	_now = global_transform.orthonormalized()


func _fly(delta: float) -> void:
	var nose := _nose()
	var right := nose.cross(Vector3.UP)
	var ahead := velocity.dot(nose)
	var aside := velocity.dot(right)
	var cushion := 1.0 + CUSHION * exp(-altitude / CUSHION_DEEP)
	_work_collective(cushion, delta)
	var thrust := LIFT_MOST * collective * rpm * rpm * cushion * lerpf(0.72, 1.0, float(condition.missing <= 0.0))
	_lean(ahead, aside, delta)
	var wind := velocity.length()
	var push := global_basis.y * thrust + Vector3.DOWN * GRAVITY
	push -= velocity * (DRAG + DRAG_FAST * wind)
	push -= right * aside * KEEL * smoothstep(3.0, 18.0, absf(ahead))
	push.y -= velocity.y * 0.12
	if grounded:
		if push.y <= 0.0 and velocity.y <= 0.0:
			push.y = 0.0
			velocity.y = 0.0
		# The skids grip.
		var along := Vector3(velocity.x, 0, velocity.z).move_toward(Vector3.ZERO, delta * 7.0)
		velocity = Vector3(along.x, velocity.y, along.z)
		push = Vector3(0, push.y, 0)
	velocity += push * delta
	var falling := -velocity.y
	_move()
	_touch(falling, delta)


## Works the collective to climb or sink as asked, or to hold this height.
func _work_collective(cushion: float, delta: float) -> void:
	var ask: float = _want[0]
	if grounded and (ask <= 0.0 or fuel <= 0.0):
		collective = move_toward(collective, 0.0, delta * 2.5)
		return
	var goal := CLIMB * ask if ask > 0.0 else SINK * ask
	if gliding():
		goal = lerpf(-GLIDE_SINK, -GLIDE_FLARE, ask) if ask > 0.0 else lerpf(-GLIDE_SINK, -SINK, -ask)
	if goal < 0.0:
		# The last metres go gently, however hard the lever is pushed down.
		goal = maxf(goal, -(0.7 + altitude * 0.75))
	# With the engine dead, the rotor turns a little slower and has to bite harder.
	var need := GRAVITY + clampf((goal - velocity.y) * 2.4, -6.0, 6.0) + velocity.y * 0.12
	need /= maxf(global_basis.y.y, 0.6)
	if goal <= 0.0:
		need /= cushion
	if gliding():
		need /= maxf(rpm * rpm, 0.5)
	collective = lerpf(collective, clampf(need / LIFT_MOST, 0.0, 1.0), 1.0 - exp(-delta * 10.0))


## Leans and turns the machine. Leaning is what moves it: the lift leans too.
func _lean(ahead: float, aside: float, delta: float) -> void:
	if grounded:
		_yaw_rate = move_toward(_yaw_rate, 0.0, delta * 5.0)
		_yaw += _yaw_rate * delta
		_pitch_rate = 0.0
		_roll_rate = 0.0
		_lie_on(_slope, 1.0 - exp(-delta * 9.0))
		return
	# It has to be off the ground before it can do much.
	var free := smoothstep(0.05, 1.2, altitude) * smoothstep(0.4, 0.8, rpm)
	var turning: float = float(_want[2]) * lerpf(TURN_SLOW, TURN_FAST, smoothstep(4.0, 42.0, absf(ahead))) * free
	_yaw_rate = lerpf(_yaw_rate, turning, 1.0 - exp(-delta * 3.8))
	_yaw = wrapf(_yaw + _yaw_rate * delta, -PI, PI)
	var nose_up := 0.0
	var ask: float = _want[1]
	var limit := minf(speed_limit, GLIDE_SPEED) if gliding() else speed_limit
	if ask > 0.0:
		nose_up = -PITCH_FORWARD * ask * clampf((limit - ahead) / 6.0, 0.0, 1.0)
	elif ask < 0.0:
		nose_up = -PITCH_BACK * ask * clampf((BACKWARDS + ahead) / 4.0, 0.0, 1.0)
	else:
		nose_up = clampf(ahead * 0.038, -0.17, 0.17)
	# In a turn it banks just enough that nobody aboard slides sideways.
	var bank := atan(maxf(ahead, 0.0) * _yaw_rate / GRAVITY) + _yaw_rate * 0.05
	if _want[3] != 0.0:
		bank -= float(_want[3]) * BANK_BY_HAND * clampf((BACKWARDS - aside * signf(_want[3])) / 4.0, 0.0, 1.0)
	else:
		bank += clampf(aside * 0.05, -0.16, 0.16)
	bank = clampf(bank, -BANK_MOST, BANK_MOST)
	const QUICK := 4.6
	_pitch_rate += ((nose_up * free - _pitch) * QUICK * QUICK - 2.0 * QUICK * _pitch_rate) * delta
	_roll_rate += ((bank * free - _roll) * QUICK * QUICK - 2.0 * QUICK * _roll_rate) * delta
	_pitch += _pitch_rate * delta
	_roll += _roll_rate * delta
	_set_lean()


func _set_lean() -> void:
	global_basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch) * Basis(Vector3.BACK, _roll)


## Lies the skids along a slope, by a share of the way there.
func _lie_on(slope: Vector3, share: float) -> void:
	var local := Basis(Vector3.UP, -_yaw) * slope
	_pitch = lerpf(_pitch, atan2(local.z, local.y), share)
	_roll = lerpf(_roll, -asin(clampf(local.x, -0.5, 0.5)), share)
	_set_lean()


func _move() -> void:
	var intent := velocity
	move_and_slide()
	velocity = intent
	var worst := 0.0
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var closing := -velocity.dot(hit.get_normal())
		if closing > 0.0:
			worst = maxf(worst, closing)
			# Off the wall with a little to spare, so it never sticks.
			velocity += hit.get_normal() * (closing + minf(closing * 0.25, 2.5) + 0.2)
	if worst > 0.0:
		velocity *= 1.0 - clampf(worst / 50.0, 0.0, 0.5)
	if worst > 2.5 and _crash_wait <= 0.0:
		_crash_wait = 0.5
		_jolt = clampf(worst * 0.006, 0.0, 0.09)
		apply_vehicle_damage(maxf(0.0, worst - DENT_FROM) * DENT)
		WorldSfx.play_3d("impact_steel", global_position, -2.0, 70.0, 8.0)
		crashed.emit(worst)


## Nothing solid may be above the skids. Meeting the ground is where landing happens.
func _touch(falling: float, delta: float) -> void:
	var clear := _feel_ground()
	var was := grounded
	if clear <= 0.0:
		global_position.y -= clear
		if velocity.y <= 0.0:
			velocity.y = 0.0
			grounded = true
	elif was and velocity.y <= 0.0 and clear < 0.35:
		global_position.y -= clear  # The slope fell away under it.
	elif clear > 0.03:
		grounded = false
	altitude = 0.0 if grounded else maxf(clear, 0.0)
	if grounded and not was:
		_squat_rate -= clampf(falling, 0.0, 6.0) * 0.32
		_pitch_rate = 0.0
		_roll_rate = 0.0
		if falling > 1.2:
			WorldSfx.play_3d("land_dirt", global_position, -6.0, 40.0, 5.0)
	force_update_transform()
	_squat_rate += (-_squat * 190.0 - _squat_rate * 17.0) * delta
	_squat = clampf(_squat + _squat_rate * delta, -0.09, 0.03)


## Feels for the ground under each end of the skids. Returns the smallest gap, below zero where
## a skid is in the ground, and notes the slope.
func _feel_ground() -> float:
	var space := get_world_3d().direct_space_state
	var spots: Array[Vector3] = []
	var least := INF
	on_water = false
	for foot in FEET:
		var at := global_transform * foot
		_ray.from = at + Vector3.UP * 1.1
		_ray.to = at + Vector3.DOWN * LOOK_DOWN
		var hit := space.intersect_ray(_ray)
		var ground := _bed_under(at)
		if not hit.is_empty():
			ground = hit["position"].y
		if water_of.is_valid():
			var water: float = water_of.call(at)
			if water > ground:
				ground = water
				on_water = true
		spots.append(Vector3(at.x, ground, at.z))
		least = minf(least, at.y - ground)
	var slope := (spots[3] - spots[0]).cross(spots[2] - spots[1])
	slope = (slope if slope.y > 0.0 else -slope).normalized()
	# One foot over a step is not a slope.
	_slope = slope if slope.y > 0.88 else Vector3.UP
	return least


# Looks

func _build_dust() -> void:
	if DisplayServer.get_name() == "headless":
		return
	if Dust._puff == null:
		Dust._make_meshes()
	_dust = _ring(46, 1.25, 3.4)
	_dust_fine = _ring(26, 0.9, 2.2)


## Made once and only switched on and steered.
func _ring(amount: int, lifetime: float, radius: float) -> CPUParticles3D:
	var ring := CPUParticles3D.new()
	ring.top_level = true
	ring.emitting = false
	ring.mesh = Dust._puff
	ring.amount = amount
	ring.lifetime = lifetime
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	ring.emission_ring_axis = Vector3.UP
	ring.emission_ring_radius = radius
	ring.emission_ring_inner_radius = radius * 0.7
	ring.emission_ring_height = 0.15
	ring.direction = Vector3.UP
	ring.spread = 30.0
	ring.gravity = Vector3(0, -0.4, 0)
	var swell := Curve.new()
	swell.max_value = 3.0
	swell.add_point(Vector2(0.0, 0.5))
	swell.add_point(Vector2(1.0, 2.7))
	ring.scale_amount_curve = swell
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	fade.add_point(0.18, Color(1, 1, 1, 0.34))
	ring.color_ramp = fade
	add_child(ring)
	return ring


func _blow_dust() -> void:
	if _dust == null:
		return
	var near := altitude < WASH_BELOW and rpm > 0.45
	var force := (1.0 - altitude / WASH_BELOW) * smoothstep(0.45, 0.95, rpm)
	for ring: CPUParticles3D in [_dust, _dust_fine]:
		if ring.emitting != near:
			ring.emitting = near
		if not near:
			continue
		ring.global_position = Vector3(model.global_position.x, model.global_position.y - altitude + 0.12, model.global_position.z)
		ring.radial_accel_min = 5.0 + 7.0 * force
		ring.radial_accel_max = 9.0 + 13.0 * force
		ring.initial_velocity_min = 0.3
		ring.initial_velocity_max = 0.8 + 1.4 * force
		ring.scale_amount_min = 0.5 + 0.7 * force
		ring.scale_amount_max = 1.1 + 1.5 * force
		if on_water:
			ring.color = Color("DDEBEF")
		elif tint_of.is_valid():
			ring.color = tint_of.call(global_position)


func _process(delta: float) -> void:
	if parked() and not model.visible:
		return
	_damage.follow(health, Vector3.UP, delta)
	var shown := _before.interpolate_with(_now, Engine.get_physics_interpolation_fraction())
	if not parked():
		model.global_transform = shown
		var shiver := 0.004 * rpm * (1.0 - 0.6 * rpm) * sin(_clock * 57.0)
		model.hub.position.y = _squat + shiver
		model.spin(rpm, delta)
	elif model.rotor_blur() > 0.0 or _sound._rpm > 0.0:
		model.spin(0.0, delta)
	model.show_strobe(fmod(_clock, 1.3) < 0.09 or (fmod(_clock, 1.3) > 0.2 and fmod(_clock, 1.3) < 0.27))
	_sound.follow(rpm, collective * LIFT_MOST / GRAVITY - 0.45, velocity.length(), delta)
	_blow_dust()
	if pilot:
		_seat_pilot(model.global_transform * model.hub.transform)
	if cabin:
		cabin.pose_riders()


func _seat_pilot(at := Transform3D()) -> void:
	if at == Transform3D():
		at = global_transform
	pilot.global_transform = at * model.seat_place()
	pilot.force_update_transform()
	if is_instance_valid(pilot.humanoid):
		pilot.humanoid.transform = Transform3D.IDENTITY


## After the bodies have been animated: hands on the controls, and then the view.
func _finish_frame(delta: float) -> void:
	if cabin != null:
		cabin.finish_frame(delta)
	var flies: Node3D = cabin.occupant(0) if cabin != null else pilot
	if flies == null:
		return
	var human: Variant = flies.get("humanoid")
	if is_instance_valid(human) and human.has_method("_reach_arm"):
		var hub := model.global_transform * model.hub.transform
		for limb: Array in model.pilot_limbs():
			human._reach_arm(limb[0], limb[1], limb[2], hub * (limb[3] as Vector3), hub * (limb[4] as Vector3))
	if pilot != null:
		_follow(delta)


# The view

func _open_view() -> void:
	_look_yaw = 0.0
	_look_pitch = REST_PITCH
	_untouched = 0.0
	_chase = _nose()
	_chase_reach = 0.35
	_lag = Vector3.ZERO
	_fov = 0.0
	_jolt = 0.0
	_pad_armed = false
	var before := get_viewport().get_camera_3d()
	if before and before != _camera:
		_camera.cull_mask = before.cull_mask
		_camera.near = before.near
		_camera.far = before.far
		_camera.environment = before.environment
		_camera.attributes = before.attributes
	var rig: Variant = pilot.get("camera_rig")
	if is_instance_valid(rig):
		rig.set_process(false)
		rig.set_physics_process(false)
		rig.visible = false
		# It hides a body that it is too close to. This view never is.
		rig._update_avatar_occlusion(false, "")
	_camera.make_current()
	set_process_input(true)
	_follow(0.0)


func _look(yaw: float, pitch: float) -> void:
	_look_yaw = wrapf(_look_yaw + yaw, -PI, PI)
	_look_pitch = clampf(_look_pitch + pitch, -1.2, 0.6)
	_untouched = 0.0


func _look_with_pad(delta: float) -> void:
	var stick := Vector2(
		Input.get_action_raw_strength("pad_look_right") - Input.get_action_raw_strength("pad_look_left"),
		Input.get_action_raw_strength("pad_look_down") - Input.get_action_raw_strength("pad_look_up"))
	var inner := clampf(float(Settings.get_value("pad_deadzone_min")), 0.0, 0.95)
	if not _pad_armed or not controls_free():
		# A stick already held while climbing in must not swing the view.
		_pad_armed = stick.length() <= inner
		return
	if stick.length() <= inner:
		return
	stick = stick.normalized() * minf((stick.length() - inner) / (1.0 - inner), 1.0) * View.PAD_SPEED * 0.7 * delta
	_look(-stick.x * float(Settings.get_value("pad_horizontal")),
		-stick.y * float(Settings.get_value("pad_vertical")) * (-1.0 if bool(Settings.get_value("pad_invert_y")) else 1.0))


## Swings round behind the tail, falls back a little under power and leans into the turns.
func _follow(delta: float) -> void:
	_look_with_pad(delta)
	_untouched += delta
	var pace := clampf(velocity.length() / TOP_SPEED, 0.0, 1.0)
	if _untouched > RECENTRE_AFTER and pace > 0.08:
		var ease_back := 1.0 - exp(-delta * 1.6)
		_look_yaw = lerpf(_look_yaw, 0.0, ease_back)
		_look_pitch = lerpf(_look_pitch, REST_PITCH, ease_back)
	_jolt = lerpf(_jolt, 0.0, 1.0 - exp(-delta * 7.0))
	var wide := clampf(float(Settings.get_value("fov_third")) + 9.0 * smoothstep(0.2, 1.0, pace), 5.0, 130.0)
	_fov = wide if _fov == 0.0 else lerpf(_fov, wide, 1.0 - exp(-delta * 3.0))
	_camera.fov = _fov
	var nose := _nose()
	_chase = _chase.slide(Vector3.UP).normalized()
	_chase = nose if _chase.dot(nose) < -0.98 else _chase.lerp(nose, 1.0 - exp(-delta * 3.6)).normalized()
	# Kept as an offset and not a place, so the floating origin can move without a jump.
	_lag = _lag.lerp((-velocity * 0.05).limit_length(2.4), 1.0 - exp(-delta * 3.0))
	var way := _chase.rotated(Vector3.UP, _look_yaw)
	var right := way.cross(Vector3.UP).normalized()
	var facing := way.rotated(right, _look_pitch)
	var pivot := model.global_position + Vector3.UP * CHASE_UP
	var goal := pivot - facing * CHASE_BACK + _lag
	_sweep.exclude = [get_rid(), pilot.get_rid()]
	_sweep.transform = Transform3D(Basis.IDENTITY, pivot)
	_sweep.motion = goal - pivot
	var reach: float = get_world_3d().direct_space_state.cast_motion(_sweep)[0]
	_chase_reach = minf(reach, lerpf(_chase_reach, reach, 1.0 - exp(-delta * 3.5)))
	_camera.global_position = pivot.lerp(goal, _chase_reach)
	var buzz := float(Settings.get_value("shake")) * _jolt * sin(_clock * 47.0)
	_camera.look_at(_camera.global_position + facing.rotated(right, buzz), Vector3.UP.rotated(way, _roll * -0.16))


## Runs once a frame after mockup_human.gd (priority 80) has posed everyone.
class Late extends Node:
	var craft: Node3D

	func _init() -> void:
		process_priority = 90

	func _process(delta: float) -> void:
		craft._finish_frame(delta)
