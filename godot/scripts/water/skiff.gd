extends AnimatableBody3D
## An open boat with an outboard, one seat at the helm and one on the bow bench. coastal_waters.gd
## moors it, says when somebody may get in, and steps it; this floats it, drives it, seats people and
## looks after their view.
##
## It moves itself: four points of the hull follow the swell on springs, the propeller pushes, the
## water drags and the keel resists going sideways. A sweep of the hull finds docks and wrecks, and
## the depth under the keel finds beaches. Position and rotation are in world metres, because the
## node above lies over the zone.

signal boarded(player: Node3D, seat: int)
signal left(player: Node3D, seat: int)

const Sea := preload("res://scripts/water/sea.gd")
const Meshes := preload("res://scripts/water/marine_meshes.gd")
const Audio := preload("res://scripts/water/water_audio.gd")
const View := preload("res://scripts/water/skiff_view.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Passenger := preload("res://scripts/vehicles/passenger_combat.gd")

const HELM := 0
const BENCH := 1
## Where the feet of whoever sits there go, and where their eyes are.
const SEATS: Array[Vector3] = [Vector3(0, 0.22, 0.68), Vector3(0, 0.16, -1.02)]
const EYES: Array[Vector3] = [Vector3(0, 1.64, 0.88), Vector3(0, 1.42, -1.10)]
const THRUST := 7.0  # Metres a second, each second, flat out.
const REVERSE := 3.0
const DRAG := 0.12
const DRAG_FAST := 0.0265
const KEEL := 2.5
const TURN := 1.05
const LEAST_WATER := 0.52  # Any shallower and the keel is on the sand.
const STEP_OUT_SPEED := 3.5
const REACH := Vector2(2.5, 3.7)  # How near, beside it and along it, somebody can get in from.
const PLAN := {"tank": 60.0, "burn": [0.03, 0.26, 0.0]}
const NOISE_EVERY := 0.35
const HULL := Vector3(1.86, 0.62, 5.0)
const TRAIL := 34
const TRAIL_EVERY := 0.07
const TRAIL_LASTS := 2.2

var id := ""
var fuel := 100.0
var fuel_max := 100.0
var engine_on := false
var lights_on := false
var throttle := 0.0  # -1 to 1.
var rudder := 0.0  # -1 left to 1 right.
var velocity := Vector3.ZERO
var speed := 0.0  # Along the nose; negative going astern.
var yaw := 0.0
var yaw_rate := 0.0
var pitch := 0.0  # Bow up.
var roll := 0.0  # Leaning to the left.
var prop_turn := 0.0
var prop_speed := 0.0
var aground := false
var condition := Condition.new()
## Who sits where: a player's network id, or 0. Somebody alone on their own computer has the id -1.
var seat_ids: Array[int] = [0, 0]
## Another game drives, and this one follows what it says.
var following := false
## For checks: used instead of the keyboard. [throttle, rudder].
var autopilot: Array = []
var model := Node3D.new()

var _zone: Node3D
var _me: CharacterBody3D
var _seat := -1  # Where the player on this computer sits.
var _record: Dictionary = {}
var _posed_at := Vector3.INF
var _clock := 0.0
var _heave := 0.0
var _heave_rate := 0.0
var _pitch_rate := 0.0
var _roll_rate := 0.0
var _push := 0.0
var _before := Transform3D.IDENTITY
var _now := Transform3D.IDENTITY
var _drawn := Transform3D(Basis.IDENTITY, Vector3.INF)  # Where the last frame showed it, once it lay still.
var _drawn_rudder := INF
var _told: Dictionary = {}
var _noise_wait := 0.0
var _outboard: Node3D
var _prop: Node3D
var _wheel: Node3D
var _lamps: Array[Array] = []
var _bow_lamp: OmniLight3D
var _wash: CPUParticles3D
var _bow_spray: Array[CPUParticles3D] = []
var _trail_mesh := ImmediateMesh.new()
var _trail_node := MeshInstance3D.new()
var _trail: Array[Array] = []  # [place, way across, half width, seconds old]
var _trail_wait := 0.0
var _engine_voice: AudioStreamPlayer3D
var _rush_voice: AudioStreamPlayer3D
var _view: View


func setup(title: String, at: Vector2, facing: float, tint: Color, zone: Node3D, player: CharacterBody3D) -> void:
	name = "Skiff_" + title
	id = title
	_zone = zone
	_me = player
	yaw = facing
	transform = Transform3D(Basis(Vector3.UP, facing), Vector3(at.x, Sea.LEVEL, at.y))
	_before = transform
	_now = transform
	sync_to_physics = false
	collision_layer = 1
	collision_mask = 0
	_build(tint)


func _build(tint: Color) -> void:
	add_to_group("boats")
	add_to_group(&"step_wood")
	for part: Array in [[Vector3(1.55, 0.30, 4.5), Vector3(0, 0.07, 0.25)], [Vector3(0.14, 0.62, 3.9), Vector3(-0.90, 0.25, 0.6)],
			[Vector3(0.14, 0.62, 3.9), Vector3(0.90, 0.25, 0.6)], [Vector3(1.7, 0.62, 0.14), Vector3(0, 0.25, 2.53)],
			[Vector3(0.74, 0.90, 0.40), Vector3(0, 0.62, -0.06)], [Vector3(0.9, 0.80, 0.9), Vector3(0, 0.34, -2.05)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[0]
		shape.shape = box
		shape.position = part[1]
		add_child(shape)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	model.name = "Model"
	add_child(model)
	Meshes.piece(model, Meshes.skiff(tint), "Hull", 520.0)
	_wheel = _part(model, "Wheel", Vector3(0, 1.18, 0.50), Meshes.steering_wheel())
	_wheel.rotation.x = -0.45
	_outboard = _part(model, "Outboard", Vector3(0, 0.30, 2.66), Meshes.outboard())
	_prop = _part(_outboard, "Propeller", Vector3(0, -0.47, 0.38), Meshes.propeller())
	for row: Array in [[Vector3(-0.07, 0.86, -2.43), Meshes.PORT_LAMP], [Vector3(0.07, 0.86, -2.43), Meshes.STARBOARD_LAMP], [Vector3(0.62, 1.46, 2.42), Meshes.STERN_LAMP]]:
		var bulb := SphereMesh.new()
		bulb.radius = 0.055
		bulb.height = 0.11
		bulb.radial_segments = 12
		bulb.rings = 6
		var glow := Meshes.lamp(row[1])
		var shown := Meshes.piece(model, bulb, "NavLight", 700.0, glow)
		shown.position = row[0]
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lamps.append([glow, row[1]])
	_bow_lamp = OmniLight3D.new()
	_bow_lamp.position = Vector3(0, 1.7, -1.7)
	_bow_lamp.light_color = Meshes.STERN_LAMP
	_bow_lamp.omni_range = 9.0
	_bow_lamp.light_energy = 1.3
	_bow_lamp.visible = false
	model.add_child(_bow_lamp)
	set_lights(false)
	_wash = Meshes.spray(46, 0.75)
	_wash.position = Vector3(0, 0.05, 3.0)
	model.add_child(_wash)
	for way: float in [-1.0, 1.0]:
		var spray := Meshes.spray(26, 0.6)
		spray.position = Vector3(way * 0.78, 0.10, -1.35)
		spray.direction = Vector3(way, 0.8, 0.5)
		model.add_child(spray)
		_bow_spray.append(spray)
	if not WorldSfx.silent:
		_engine_voice = Audio.voice(model, "outboard", 9.0, 190.0)
		_engine_voice.position = Vector3(0, 0.6, 2.7)
		_rush_voice = Audio.voice(model, "rush", 7.0, 70.0)


static func _part(into: Node3D, title: String, at: Vector3, mesh: Mesh) -> Node3D:
	var made := Meshes.piece(into, mesh, title, 160.0)
	made.position = at
	return made


func _ready() -> void:
	# The trail stays where it was laid, beside the boat and not under it.
	_trail_node.name = "Wake_" + id
	_trail_node.mesh = _trail_mesh
	_trail_node.material_override = Meshes.wake_paint()
	_trail_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_trail_node.extra_cull_margin = 40.0
	get_parent().add_child.call_deferred(_trail_node)
	_view = View.new()
	_view.boat = self
	add_child(_view)


func _exit_tree() -> void:
	if _seat >= 0:
		release(Vector3.INF)


# Seats

func seat_free(seat: int) -> bool:
	return seat_ids[seat] == 0


func occupied() -> bool:
	return seat_ids[HELM] != 0 or seat_ids[BENCH] != 0


## The helm first, and the bench when somebody is already at it. -1 when both are taken.
func next_seat() -> int:
	return HELM if seat_free(HELM) else (BENCH if seat_free(BENCH) else -1)


func my_seat() -> int:
	return _seat


func in_reach(at: Vector3) -> bool:
	var spot := transform.affine_inverse() * at
	return Vector2(spot.x / REACH.x, spot.z / REACH.y).length() < 1.0 and spot.y > -2.4 and spot.y < 1.6


func gap_to(at: Vector3) -> float:
	return Vector2(at.x - position.x, at.z - position.z).length()


func board(who: int, wanted := -1) -> bool:
	var seat := next_seat() if wanted < 0 else wanted
	if _seat >= 0 or seat < 0 or not seat_free(seat) or _me.dying:
		return false
	_record = {"layer": _me.collision_layer, "mask": _me.collision_mask, "weapon": String(_me.weapon), "was_locked": _me.match_controls_locked, "interp": _me.physics_interpolation_mode}
	_me.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_me.reset_physics_interpolation()
	_me.collision_layer = 0
	_me.collision_mask = 0
	_me.velocity = Vector3.ZERO
	for stale: String in ["net_speed", "net_sprinting", "net_tactical", "net_crouching", "net_raising"]:
		_me.set(stale, 0.0 if stale == "net_speed" else false)
	seat_ids[seat] = who
	_seat = seat
	_take_role()
	_view.begin(_me)
	boarded.emit(_me, seat)
	return true


## At the helm both hands are busy. On the bench the gun stays out, as in the buggies.
func _take_role() -> void:
	if _seat == HELM:
		Passenger.holster(_me)
		Passenger.lock_driver(_me)
		following = false
		engine_on = fuel > 0.0
	else:
		Passenger.hold_weapon(_me, _record["weapon"])
		Passenger.arm(_me, self)
	_posed_at = Vector3.INF
	_me.humanoid.transform = Transform3D.IDENTITY
	_me.humanoid.pose_clip = _clip_for(_seat)
	_me.humanoid.force_clip(_clip_for(_seat), 0.0)
	_pose_me()


static func _clip_for(seat: int) -> String:
	return "Driving_Loop" if seat == HELM else "Sitting_Idle_Loop"


## From the bench to the helm or back, when it is empty.
func swap() -> bool:
	if _seat < 0 or not seat_free(1 - _seat):
		return false
	seat_ids[1 - _seat] = seat_ids[_seat]
	seat_ids[_seat] = 0
	_seat = 1 - _seat
	if _seat == BENCH:
		_let_go_of_helm()
	_take_role()
	return true


func may_leave() -> bool:
	return velocity.length() <= STEP_OUT_SPEED


## Onto a deck or the shore beside the boat if there is one, or else into the water.
func leave() -> bool:
	if _seat < 0 or not may_leave():
		return false
	release(way_out())
	return true


func release(spot: Vector3) -> void:
	if _seat < 0:
		return
	var seat := _seat
	_seat = -1
	seat_ids[seat] = 0
	if seat == HELM:
		_let_go_of_helm()
	_view.end()
	if not is_instance_valid(_me):
		return
	Passenger.disarm(_me)
	_me.physics_interpolation_mode = int(_record.get("interp", Node.PHYSICS_INTERPOLATION_MODE_INHERIT))
	_me.set_physics_process(true)
	_me.match_controls_locked = _record["was_locked"]
	_me.collision_layer = _record["layer"]
	_me.collision_mask = _record["mask"]
	if _me.is_inside_tree():
		if spot.is_finite():
			_me.global_position = _zone.to_global(spot)
			Boot.face_direction(_me, Vector3.UP, nose())
			_me.force_update_transform()
			_me.reset_physics_interpolation()
		_me.velocity = Vector3.ZERO
		_me.humanoid.visible = true
		_me.humanoid.transform = Transform3D.IDENTITY
		_me.humanoid.pose_clip = ""
		_me.humanoid.force_clip("Idle_Loop", 0.0)
		View.hand_back(_me, nose())
	if _me.weapon == "" and _record["weapon"] != "":
		_me._set_weapon(_record["weapon"])
	left.emit(_me, seat)


func _let_go_of_helm() -> void:
	engine_on = false
	condition.rest()
	WorldStimuli.silence(self)


## A free place beside the hull, in world metres: planks and beaches first, water after that.
func way_out() -> Vector3:
	var skip: Array[RID] = [get_rid(), _me.get_rid()]
	var flat := Transform3D(Basis(Vector3.UP, yaw), Vector3(position.x, Sea.LEVEL, position.z))
	var beside: Array[Vector3] = []
	for z: float in [SEATS[maxi(_seat, 0)].z, 0.0, 1.4, -1.4]:
		for x: float in [-1.55, 1.55, -2.1, 2.1]:
			beside.append(Vector3(x, 0, z))
	beside.append(Vector3(0, 0, -3.3))
	var water := Vector3.INF
	for off in beside:
		var at := flat * off
		var hit := Sea.ray(_zone, at + Vector3.UP * 1.9, at + Vector3.DOWN * 1.1, skip)
		if hit.is_empty():
			if not water.is_finite() and _room_at(at + Vector3.DOWN * 1.2, skip):
				water = at + Vector3.DOWN * 1.2
			continue
		if (hit["normal"] as Vector3).y > 0.65 and hit["collider"] is StaticBody3D:
			var top := _zone.to_local(hit["position"]) + Vector3.UP * 0.05
			if _room_at(top, skip):
				return top
	return water if water.is_finite() else position + Vector3.UP * 0.3


func _room_at(feet: Vector3, skip: Array[RID]) -> bool:
	var person := CapsuleShape3D.new()
	person.radius = 0.3
	person.height = 1.65
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = person
	room.collision_mask = 1
	room.exclude = skip
	room.transform = Transform3D(Basis.IDENTITY, _zone.to_global(feet + Vector3.UP * 0.95))
	return get_world_3d().direct_space_state.intersect_shape(room, 1).is_empty()


# Fuel

func add_fuel(amount: float) -> float:
	var had := fuel
	fuel = clampf(fuel + maxf(amount, 0.0), 0.0, fuel_max)
	if _seat == HELM and fuel > 0.0:
		engine_on = true
	return fuel - had


func is_fuel_full() -> bool:
	return fuel >= Condition.FULL


func set_lights(on: bool) -> void:
	lights_on = on
	for row in _lamps:
		Meshes.shut_off(row[0], row[1], 1.0 if on else 0.0)
	_bow_lamp.visible = on


func lamps_glowing() -> bool:
	var first: Color = (_lamps[0][0] as StandardMaterial3D).albedo_color
	return first.r > WorldGrade.GLOW_FROM


# Every physics step

func nose() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func top_speed_share() -> float:
	return clampf(absf(speed) / 14.0, 0.0, 1.0)


func step(delta: float, clock: float) -> void:
	_clock = clock
	_before = _now
	if following:
		_follow(delta)
	else:
		_read_controls(delta)
		_burn(delta)
		_drive(delta)
	_float(delta)
	transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, roll), position)
	force_update_transform()
	_now = transform
	_make_noise(delta)
	_turn_prop(delta)


func _read_controls(delta: float) -> void:
	var want := [0.0, 0.0]
	if not autopilot.is_empty():
		want = autopilot
	elif _seat == HELM and _view.controls_free():
		want = _view.read_helm()
	throttle = move_toward(throttle, want[0] if engine_on else 0.0, delta * 1.9)
	rudder = move_toward(rudder, want[1], delta * 3.2)


func _burn(delta: float) -> void:
	if not engine_on:
		condition.rest()
		return
	fuel = maxf(0.0, fuel - Condition.burn(PLAN, absf(throttle)) * delta)
	condition.tick(delta, fuel)
	if fuel <= 0.0:
		engine_on = false
		condition.rest()


func _drive(delta: float) -> void:
	var ahead := nose()
	var side := ahead.cross(Vector3.UP)
	var surge := velocity.dot(ahead)
	var sway := velocity.dot(side)
	_push = throttle * (THRUST if throttle > 0.0 else REVERSE) * condition.power() if engine_on else 0.0
	surge += (_push - surge * DRAG - surge * absf(surge) * DRAG_FAST) * delta
	if throttle == 0.0:
		surge *= exp(-0.35 * delta)
	sway *= exp(-KEEL * delta)
	# The motor only steers while its wash or the boat's own way passes over it.
	var bite := clampf(surge / 5.0, -1.0, 1.0) * 0.8 + 0.35 * throttle
	var want := -rudder * TURN * clampf(bite, -0.8, 1.0)
	yaw_rate = lerpf(yaw_rate, want, 1.0 - exp(-2.6 * delta))
	velocity = ahead * surge + side * sway
	_move(delta)
	speed = velocity.dot(nose())


func _move(delta: float) -> void:
	var skip: Array[RID] = [get_rid(), _me.get_rid()]
	var turned := yaw + yaw_rate * delta
	if absf(yaw_rate) > 0.001:
		if _blocked(position, turned, skip) and not _blocked(position, yaw, skip):
			yaw_rate *= -0.2
		else:
			yaw = turned
	aground = false
	if velocity.length() < 0.004:
		velocity = Vector3.ZERO
		return
	var way := velocity * delta
	var sweep := _hull_at(position, yaw, skip)
	sweep.motion = way
	var space := get_world_3d().direct_space_state
	if space.cast_motion(sweep)[1] < 1.0:
		var probe := _hull_at(position + way.normalized() * (way.length() + 0.06), yaw, skip)
		var rest := space.get_rest_info(probe)
		var wall := (rest.get("normal", -way.normalized()) as Vector3).slide(Vector3.UP).normalized()
		if wall.dot(way) < 0.0:
			velocity -= wall * velocity.dot(wall) * 1.25
			velocity *= 0.94
			way = velocity * delta
			sweep.motion = way
			way *= space.cast_motion(sweep)[0]
	var there := position + way
	var under := _least_water(there)
	if under < LEAST_WATER and under < _least_water(position) - 0.0001:
		# On the sand. Off it again is always allowed.
		aground = true
		velocity *= exp(-14.0 * delta)
		if under < LEAST_WATER - 0.14:
			velocity = Vector3.ZERO
			return
		there = position + way * 0.25
	position.x = there.x
	position.z = there.z


func _hull_at(at: Vector3, facing: float, skip: Array[RID]) -> PhysicsShapeQueryParameters3D:
	var box := BoxShape3D.new()
	box.size = HULL
	var made := PhysicsShapeQueryParameters3D.new()
	made.shape = box
	made.collision_mask = 1
	made.exclude = skip
	made.transform = Transform3D(Basis(Vector3.UP, facing), _zone.to_global(Vector3(at.x, Sea.LEVEL + 0.36, at.z)))
	return made


func _blocked(at: Vector3, facing: float, skip: Array[RID]) -> bool:
	return not get_world_3d().direct_space_state.intersect_shape(_hull_at(at, facing, skip), 1).is_empty()


func _least_water(at: Vector3) -> float:
	var ahead := nose()
	var least := INF
	for along: float in [-2.1, 0.0, 2.2]:
		least = minf(least, Sea.depth(_zone, at.x + ahead.x * along, at.z + ahead.z * along))
	return least


## The water pushes up on four points of the hull. Speed lifts the bow, and a turn leans her in.
func _float(delta: float) -> void:
	var ahead := nose()
	var side := ahead.cross(Vector3.UP)
	var at := position
	var bow := at + ahead * 1.9
	var stern := at - ahead * 1.9
	var right := at + side * 0.75
	var left_side := at - side * 0.75
	var b := Sea.top(bow.x, bow.z, _clock)
	var s := Sea.top(stern.x, stern.z, _clock)
	var r := Sea.top(right.x, right.z, _clock)
	var l := Sea.top(left_side.x, left_side.z, _clock)
	var pace := clampf(speed / 14.0, -1.0, 1.0)
	var trim := clampf(_push / THRUST, -0.5, 1.0) * 0.085 * (1.0 - 0.55 * absf(pace)) + maxf(pace, 0.0) * 0.045
	var chop := sin(_clock * 7.3) * 0.012 * absf(pace)
	var goal := (b + s + r + l) * 0.25 + absf(pace) * 0.07
	_heave_rate += ((goal - position.y) * 30.0 - _heave_rate * 5.5) * delta
	position.y += _heave_rate * delta
	_pitch_rate += (((b - s) / 3.8 + trim + chop - pitch) * 26.0 - _pitch_rate * 6.0) * delta
	pitch += _pitch_rate * delta
	# A left turn has a positive yaw rate, and a positive roll puts the left side down.
	var lean := clampf(yaw_rate * speed * 0.030, -0.30, 0.30)
	var weight := 0.0 if _seat < 0 else 0.008
	_roll_rate += (((r - l) / 1.5 + lean + weight - roll) * 24.0 - _roll_rate * 5.0) * delta
	roll += _roll_rate * delta


func _make_noise(delta: float) -> void:
	_noise_wait -= delta
	if engine_on and seat_ids[HELM] != 0 and _noise_wait <= 0.0:
		_noise_wait = NOISE_EVERY
		WorldStimuli.engine(global_position, absf(throttle), self)


func _turn_prop(delta: float) -> void:
	var want := (9.0 + 95.0 * absf(throttle)) * (-1.0 if throttle < -0.02 else 1.0) * condition.power() if engine_on else 0.0
	prop_speed = lerpf(prop_speed, want, 1.0 - exp(-5.0 * delta))
	prop_turn = wrapf(prop_turn + prop_speed * delta, 0.0, TAU)


# Sharing

func pack_state() -> Dictionary:
	return {"b": id, "p": [snappedf(position.x, 0.01), snappedf(position.z, 0.01)], "y": snappedf(yaw, 0.001), "l": [snappedf(velocity.x, 0.01), snappedf(velocity.z, 0.01)],
		"r": snappedf(yaw_rate, 0.001), "th": snappedf(throttle, 0.01), "st": snappedf(rudder, 0.01), "e": int(engine_on), "f": snappedf(fuel, 0.1), "lit": int(lights_on)}


## Another game says where it is. Anything malformed is refused and changes nothing.
func accept(state: Dictionary) -> bool:
	for key: String in ["y", "r", "th", "st", "e", "f", "lit"]:
		if not _is_number(state.get(key)):
			return false
	for key: String in ["p", "l"]:
		var row: Variant = state.get(key)
		if row is not Array or row.size() != 2 or not _is_number(row[0]) or not _is_number(row[1]):
			return false
	_told = {"at": Vector3(state["p"][0], Sea.LEVEL, state["p"][1]), "going": Vector3(state["l"][0], 0, state["l"][1]).limit_length(20.0), "yaw": float(state["y"])}
	yaw_rate = clampf(state["r"], -2.0, 2.0)
	throttle = clampf(state["th"], -1.0, 1.0)
	rudder = clampf(state["st"], -1.0, 1.0)
	engine_on = int(state["e"]) == 1
	fuel = clampf(state["f"], 0.0, fuel_max)
	if lights_on != (int(state["lit"]) == 1):
		set_lights(not lights_on)
	following = true
	return true


static func _is_number(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value) and absf(value) < 1e6


func _follow(delta: float) -> void:
	if _told.is_empty():
		return
	_told["at"] += (_told["going"] as Vector3) * delta
	_told["yaw"] += yaw_rate * delta
	var at: Vector3 = _told["at"]
	var ease := 1.0 - exp(-8.0 * delta)
	if Vector2(at.x - position.x, at.z - position.z).length() > 12.0:
		ease = 1.0
	velocity = _told["going"]
	position.x = lerpf(position.x, at.x, ease)
	position.z = lerpf(position.z, at.z, ease)
	yaw = lerp_angle(yaw, _told["yaw"], ease)
	speed = velocity.dot(nose())
	_push = throttle * THRUST


## Nobody has the helm any more, and the last word on where it lies is already here.
func come_to_rest() -> void:
	if following and seat_ids[HELM] == 0:
		following = false
		engine_on = false
		throttle = 0.0


# Looks

## Every frame, after the bodies have been posed.
func show_frame(delta: float) -> void:
	# A boat that lies still with its engine off already looks as it should.
	if _seat < 0 and not engine_on and _trail.is_empty() and _before == _now and _drawn == _now and _drawn_rudder == rudder:
		return
	_drawn = _now if _before == _now else Transform3D(Basis.IDENTITY, Vector3.INF)
	_drawn_rudder = rudder
	# Between two physics steps, show the place in between.
	var shown := _before.interpolate_with(_now, Engine.get_physics_interpolation_fraction())
	model.transform = transform.affine_inverse() * shown
	_outboard.rotation.y = rudder * 0.5
	_prop.rotation.z = prop_turn
	_wheel.rotation.z = -rudder * 1.9
	var pace := absf(speed)
	_wash.emitting = engine_on and absf(throttle) > 0.12 and _near_eye()
	if _wash.emitting:
		_wash.direction = Vector3(-rudder * 0.5, 0.7, 1.0 if throttle > 0.0 else -0.6)
		_wash.initial_velocity_max = 1.5 + 3.4 * absf(throttle)
		_wash.initial_velocity_min = _wash.initial_velocity_max * 0.4
	for spray in _bow_spray:
		spray.emitting = speed > 4.5 and _near_eye()
		spray.initial_velocity_min = pace * 0.10
		spray.initial_velocity_max = pace * 0.26
	_lay_trail(delta)
	if _engine_voice:
		_loudness(_engine_voice, (0.28 + 0.55 * absf(throttle)) * condition.power() if engine_on else 0.0, 0.62 + 0.85 * absf(throttle))
		_loudness(_rush_voice, 0.55 * top_speed_share(), 0.75 + 0.5 * top_speed_share())
	if _seat >= 0:
		_pose_me()
		if _seat == HELM and _me.humanoid.visible:
			hold_wheel(_me.humanoid)
		_view.finish_frame(delta)


## Both hands of whoever steers, here or in another game.
func hold_wheel(human: Node3D) -> void:
	var hub := _wheel.global_transform
	for limb: Array in [["l", -0.165], ["r", 0.165]]:
		human._reach_arm("upperarm_" + limb[0], "lowerarm_" + limb[0], "hand_" + limb[0], hub * Vector3(limb[1], 0.03, 0.04), model.global_transform * Vector3(limb[1] * 3.2, 0.72, 0.75))


func _near_eye() -> bool:
	var eye := get_viewport().get_camera_3d()
	return eye != null and eye.global_position.distance_squared_to(global_position) < 140.0 * 140.0


static func _loudness(voice: AudioStreamPlayer3D, loud: float, tone: float) -> void:
	voice.volume_db = linear_to_db(maxf(loud, 0.001))
	voice.pitch_scale = tone
	if loud > 0.005 and not voice.playing:
		voice.play()
	elif loud <= 0.005 and voice.playing:
		voice.stop()


func seat_place(seat: int) -> Transform3D:
	return model.global_transform * Transform3D(Basis.IDENTITY, SEATS[seat])


func _pose_me() -> void:
	_me.global_transform = seat_place(_seat)
	_me.force_update_transform()
	_posed_at = _zone.to_local(_me.global_position)


## A fast travel or a server put the player somewhere else since the last frame.
func lost_my_rider() -> bool:
	return _seat >= 0 and _posed_at.is_finite() and _zone.to_local(_me.global_position).distance_to(_posed_at) > 8.0


## Two bands of foam that spread and fade behind the stern.
func _lay_trail(delta: float) -> void:
	for mark in _trail:
		mark[3] += delta
	while not _trail.is_empty() and _trail[0][3] > TRAIL_LASTS:
		_trail.pop_front()
	_trail_wait -= delta
	if _trail_wait <= 0.0 and absf(speed) > 1.6 and _near_eye():
		_trail_wait = TRAIL_EVERY
		var astern := nose() * (-2.6 if speed > 0.0 else 2.4)
		_trail.append([Vector3(position.x + astern.x, Sea.LEVEL + 0.035, position.z + astern.z), nose().cross(Vector3.UP), clampf(absf(speed) / 11.0, 0.25, 1.0), 0.0])
		if _trail.size() > TRAIL:
			_trail.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail.size() < 2 or not _trail_node.is_inside_tree():
		return
	# Beside the boat, so the numbers in the mesh stay small.
	_trail_node.position = Vector3(position.x, 0, position.z)
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in _trail.size() - 1:
		for band: Array in [[-1.0, -0.42], [0.42, 1.0], [-0.30, 0.30]]:
			var a := _trail_edge(_trail[i], band)
			var b := _trail_edge(_trail[i + 1], band)
			for corner: Array in [[a[0], a[2]], [a[1], a[2]], [b[1], b[2]], [a[0], a[2]], [b[1], b[2]], [b[0], b[2]]]:
				_trail_mesh.surface_set_color(Color(0.93, 0.99, 1.0, corner[1]))
				_trail_mesh.surface_add_vertex(corner[0])
	_trail_mesh.surface_end()


func _trail_edge(mark: Array, band: Array) -> Array:
	var age: float = mark[3] / TRAIL_LASTS
	var inner := absf(float(band[0])) < 0.4
	var wide: float = (0.62 + age * 2.3) * float(mark[2]) if not inner else 0.95 * (1.0 - age)
	var at: Vector3 = mark[0] - _trail_node.position
	var fade: float = pow(1.0 - age, 1.4) * (0.80 if inner else 0.62) * float(mark[2])
	return [at + (mark[1] as Vector3) * (float(band[0]) * wide), at + (mark[1] as Vector3) * (float(band[1]) * wide), fade]


func trail_length() -> int:
	return _trail.size()
