extends CharacterBody3D
## A two-seat open-frame buggy. Add it to a map, place it on the ground, and it is ready:
##
##   var buggy := preload("res://scripts/vehicles/drivable_buggy.gd").new()
##   add_child(buggy)
##   buggy.global_position = spot
##   buggy.local_player = player             # Shows the "E DRIVE" prompt nearby. Optional.
##   buggy.sync.go_online("buggy_1", body_of)  # Shares it with other players. Optional.
##
## Players are the game's own player or remote player nodes. While seated they are carried by the
## buggy with walking, shooting and collision off, and everything is put back when they leave.

signal seated(player: Node3D, seat: int)
signal left(player: Node3D, seat: int)
## A person or zombie was knocked aside. The map decides what that does to them.
signal bumped(body: Node3D, speed: float)
signal crashed(speed: float)

const Model := preload("res://scripts/vehicles/buggy_model.gd")
const View := preload("res://scripts/vehicles/vehicle_camera.gd")
const Hud := preload("res://scripts/vehicles/vehicle_hud.gd")
const Sound := preload("res://scripts/vehicles/vehicle_audio.gd")
const Dust := preload("res://scripts/vehicles/vehicle_dust.gd")
const Sync := preload("res://scripts/vehicles/vehicle_sync.gd")

const MPH := 2.23694
const DRIVER := 0
const PASSENGER := 1
enum Engine_ { OFF, HOTWIRING, STARTING, ON }

const GRAVITY := 9.8 * 1.85  # The same fall as player.gd.
const SLOPE_PULL := 9.8
const POWER := 143.0  # Against the drag below this tops out just under 90 mph.
const PULL := 7.2
const DRAG := 0.0022
const ROLLING := 0.25
const DIRT_DRAG := 0.18
const BRAKES := 12.5
const REVERSE_SPEED := 8.0
const UPSHIFT: Array[float] = [8.0, 16.5, 26.5]
const DOWNSHIFT: Array[float] = [6.0, 13.5, 23.0]
const GEAR_TOP: Array[float] = [10.0, 19.0, 29.0, 41.0]
const SHIFT_TIME := 0.16
const LOCK_ANGLE := 0.60  # Radians at the front wheels, when slow.
const RIM_LOCK := 1.25  # Radians at the steering wheel.
const TURN_GRIP := 12.0
const GRIP := 16.0
const DIRT := 0.66  # How much of the grip and brakes is left off the road.
const DRIFT_GRIP := 5.0
const DRIFT_ANGLE := 0.95  # Radians. The tail resists swinging out further than this.
const CATCH := 1.1  # How hard a slide pulls the nose back into line.
const COUNTER := 1.5  # And how much harder when steering into it.

const BOOST_PULL := 5.5
const BOOST_TOP := 43.0  # About 96 mph, inside what the dedicated world allows.
const BOOST_TIME := 1.8  # Seconds from full to empty.
const BOOST_REFILL := 7.0
const BOOST_LEAST := 0.25  # It needs this much to start again.
const HORN_TIME := 0.45

const DROOP := 0.10
const TRAVEL := 0.22
const SPRING := GRAVITY / DROOP
const DAMPING := 13.0
const RAY_TOP := 0.80

const FUEL_IDLE := 0.02  # Percent a second.
const FUEL_FULL := 0.16
const HOTWIRE_TIME := 2.6
const START_TIME := 0.7
const REACH := 2.0
const STEP_OUT_SPEED := 4.0
const REST_AFTER := 0.8

## Setup, before or after adding it to the map.
var local_player: Node3D
var flat_ground := false  # As in player.gd: up is Vector3.UP, not away from the planet.
var has_key := true
## Called with a global position, returns true on a paved road. Without it, ground in the
## group "offroad", or that WorldSfx would call grass or dirt by group, is not paved.
var is_paved: Callable
## Set by a map that picks the variant itself; states from other games then leave it alone.
var variant_fixed := false
## Optional. Called with a global position, returns the variant whose region's ground that is,
## for the dust. Without it the dust suits this buggy's own variant.
var ground_like: Callable
## How far down the seat card sits. Leave room for a minimap above it.
var seat_card_top := 24.0

var engine := Engine_.OFF
var fuel := 100.0
var lights_on := false
var high_beam := false
var boost := 1.0  # What is left, from 0 to 1.
var boosting := false
var locked := false
var radio_on := false
var hotwired := false
var key_holder := 0  # Who may still get in while it is locked.
var gear := "P"
var rpm := 0.0
var speed := 0.0  # Metres a second along the nose; negative in reverse.
var slip := 0.0  # Sideways, for skid noise.
var throttle := 0.0
var brake := 0.0
var handbrake := false
var steer := 0.0  # -1 left to 1 right.
var yaw_rate := 0.0
var wheel_heights: Array[float] = [0.0, 0.0, 0.0, 0.0]
var wheels_down := 4
var paved := true
var sync: Sync
var model := Model.new()
var view: View
var hud: Hud
## Someone else's game is driving; this one only follows.
var following := false
## When set, these controls are used instead of the keyboard: [throttle, brake, steer, handbrake],
## and optionally boost.
var autopilot: Array = []
## Optional. Returns bodies the buggy should strike even when they do not share its collision layer.
var hunt: Callable

var _sound: Sound
var _dust := Dust.new()
var _seats: Array[Dictionary] = [{}, {}]
var _spins: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _squash: Array[float] = [DROOP, DROOP, DROOP, DROOP]
var _fall := 0.0  # Speed along the body's own up.
var _drift := 0.0
var _gear := 1
var _shift_left := 0.0
var _engine_left := 0.0
var _rest := 0.0
var _coast := false
var _lean := Vector2.ZERO  # Pitch and roll of the body on its springs.
var _lean_speed := Vector2.ZERO
var _bob := 0.0
var _last_velocity := Vector3.ZERO
var _before := Transform3D.IDENTITY
var _now := Transform3D.IDENTITY
var _clock := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _spared: Dictionary = {}  # body -> seconds left before it can be hit again
var _tail_state := -1
var _boost_ready := true  # The button has been let go since the last burst.
var _horn_left := 0.0
var _horn_heard := false


func _init() -> void:
	sync = Sync.new()
	sync.name = "VehicleSync"
	sync.buggy = self


func _ready() -> void:
	add_to_group("vehicles")
	motion_mode = MOTION_MODE_FLOATING
	safe_margin = 0.015
	wall_min_slide_angle = 0.0
	collision_layer = 1
	collision_mask = 1
	for part: Array in [[Vector3(1.52, 0.72, 3.16), Vector3(0, 0.80, -0.06)], [Vector3(1.24, 0.82, 1.42), Vector3(0, 1.57, 0.22)]]:
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[0]
		shape.shape = box
		shape.position = part[1]
		add_child(shape)
	# The looks move on their own between physics steps, so driving is smooth at any frame rate.
	model.top_level = true
	add_child(model)
	_sound = Sound.new()
	_sound.position = Vector3(0, 0.8, 0.8)
	model.add_child(_sound)
	model.add_child(_dust)
	add_child(sync)
	var late := Late.new()
	late.buggy = self
	add_child(late)
	_ray.collision_mask = collision_mask
	_ray.exclude = [get_rid()]
	settle()


func _exit_tree() -> void:
	for i in 2:
		_release(i)


## Starts again from where it stands now. This happens by itself when a map moves the buggy.
func settle() -> void:
	_before = global_transform.orthonormalized()
	_now = _before
	_rest = 0.0
	velocity = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	_fall = 0.0
	yaw_rate = 0.0
	model.global_transform = _now


func set_variant(wanted: String) -> void:
	model.dress(wanted)


## Which region's ground is under the wheels.
func ground_kind() -> String:
	return str(ground_like.call(global_position)) if ground_like.is_valid() else model.variant


func drifting() -> bool:
	return _drift > 0.35 and absf(slip) > 1.5 and wheels_down >= 2


# Seats

func occupant(seat: int) -> Node3D:
	var who: Variant = _seats[seat].get("player")
	return who if is_instance_valid(who) else null


func seat_of(player: Node3D) -> int:
	for i in 2:
		if player != null and occupant(i) == player:
			return i
	return -1


## Whoever is playing on this computer, if they are on board.
func local_seat() -> int:
	for i in 2:
		if _seats[i].get("local", false) and occupant(i):
			return i
	return -1


func seat_free(seat: int) -> bool:
	return seat in [DRIVER, PASSENGER] and occupant(seat) == null and int(_seats[seat].get("id", 0)) == 0


func can_enter(player: Node3D, seat: int) -> bool:
	if player == null or not seat_free(seat) or seat_of(player) >= 0:
		return false
	if player.get("dying") == true:
		return false
	return not locked or key_holder == sync.id_of(player)


## Sits a player down. Seat 0 drives and seat 1 rides. Returns false if they cannot.
func enter_seat(player: Node3D, seat_index: int) -> bool:
	if not can_enter(player, seat_index):
		return false
	_take(player, seat_index, sync.id_of(player))
	if _seats[seat_index]["local"]:
		sync.sat_down(seat_index)
	return true


## Lets a player out beside their seat. Returns false if they were not on board.
func exit_vehicle(player: Node3D) -> bool:
	var seat := seat_of(player)
	if seat < 0:
		return false
	var spot := _way_out(player, seat)
	var mine: bool = _seats[seat]["local"]
	_release(seat, spot)
	if mine:
		sync.got_up()
	return true


## Moves a player to the other seat, if it is empty.
func swap_seat(player: Node3D) -> bool:
	var from := seat_of(player)
	if from < 0 or not seat_free(1 - from):
		return false
	var record := _seats[from]
	_seats[from] = {}
	_seats[1 - from] = record
	if from == DRIVER:
		_coast = true
		_stop_working_ignition()
	_wake()
	_pose_player(player, 1 - from)
	if record["local"]:
		view.seat = 1 - from
		view.driving = from != DRIVER
		sync.sat_down(1 - from)
		hud.show_seat(1 - from)
	left.emit(player, from)
	seated.emit(player, 1 - from)
	return true


func _take(player: Node3D, seat: int, id: int) -> void:
	var is_local := sync.is_local(player)
	var record := {"player": player, "id": id, "local": is_local, "layer": 0, "mask": 0, "weapon": "", "was_locked": false}
	if player is CollisionObject3D:
		record["layer"] = player.collision_layer
		record["mask"] = player.collision_mask
		player.collision_layer = 0
		player.collision_mask = 0
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO
	record["weapon"] = String(player.get("weapon")) if player.get("weapon") != null else ""
	if player.has_method("_set_weapon"):
		player._set_weapon("")
	elif not is_local:
		var held: Variant = player.get("humanoid")
		if is_instance_valid(held) and held.has_method("set_weapon"):
			held.set_weapon("")
	if player.get("match_controls_locked") != null:
		record["was_locked"] = player.match_controls_locked
		player.match_controls_locked = true
	for stale: String in ["net_speed", "net_sprinting", "net_tactical", "net_crouching", "net_raising"]:
		if player.get(stale) != null:
			player.set(stale, 0.0 if stale == "net_speed" else false)
	# The local player walks in physics steps; a remote one follows its messages every frame.
	player.set_physics_process(false)
	if not is_local:
		player.set_process(false)
	_seats[seat] = record
	_wake()
	if seat == DRIVER:
		_coast = false
	_pose_player(player, seat)
	if is_local:
		_open_view(player, seat)
	seated.emit(player, seat)


func _release(seat: int, spot := Vector3.INF) -> void:
	var record := _seats[seat]
	_seats[seat] = {}
	if seat == DRIVER:
		_coast = false
		_stop_working_ignition()
	if record.is_empty():
		return
	_wake()
	if record.get("local", false):
		_close_view()
	var who: Variant = record.get("player")
	if not is_instance_valid(who):
		return
	var player: Node3D = who
	player.set_physics_process(true)
	player.set_process(true)
	if player.get("match_controls_locked") != null:
		player.match_controls_locked = record["was_locked"]
	if spot.is_finite() and player.is_inside_tree():
		player.global_position = spot
		if player is CharacterBody3D:
			player.velocity = Vector3.ZERO
		Boot.face_direction(player, up_way(), -global_basis.z)
	if player is CollisionObject3D:
		player.collision_layer = record["layer"]
		player.collision_mask = record["mask"]
		if player is PhysicsBody3D and player.is_inside_tree() and is_inside_tree():
			_spare(player)
	var body: Variant = player.get("humanoid")
	if is_instance_valid(body):
		body.visible = true
		body.transform = Transform3D.IDENTITY
		body.force_clip("Idle_Loop", 0.0)
	if String(record["weapon"]) != "" and player.has_method("_set_weapon"):
		player._set_weapon(record["weapon"])
	if record["local"]:
		View.hand_back(player, -global_basis.z)
	left.emit(player, seat)


## Somewhere beside the buggy with room to stand.
func _way_out(player: Node3D, seat: int) -> Vector3:
	var up := up_way()
	var body := CapsuleShape3D.new()
	body.radius = 0.32
	body.height = 1.7
	var room := PhysicsShapeQueryParameters3D.new()
	room.shape = body
	room.collision_mask = 1
	room.exclude = [get_rid(), player.get_rid()] if player is CollisionObject3D else [get_rid()]
	var space := get_world_3d().direct_space_state
	var side := -1.0 if seat == DRIVER else 1.0
	for spot: Vector3 in [
		Vector3(side * 1.25, 0, 0.1), Vector3(-side * 1.25, 0, 0.1), Vector3(side * 1.25, 0, 1.2),
		Vector3(-side * 1.25, 0, 1.2), Vector3(side * 1.7, 0, -0.8), Vector3(-side * 1.7, 0, -0.8),
		Vector3(0, 0, 2.2), Vector3(0, 0, -2.3), Vector3(side * 2.1, 0, 0.4), Vector3(0, 0, 3.1),
	]:
		var at := global_transform * spot
		var down := PhysicsRayQueryParameters3D.create(at + up * 1.6, at - up * 2.5, 1, room.exclude)
		var ground := space.intersect_ray(down)
		if ground.is_empty():
			continue
		at = ground["position"] + up * 0.06
		room.transform = Transform3D(global_basis, at + up * 0.95)
		# Something solid between the seat and the spot, such as a wall, rules it out.
		var way := PhysicsRayQueryParameters3D.create(global_position + global_basis.y * 1.2, at + up * 1.0, 1, room.exclude)
		if space.intersect_shape(room, 1).is_empty() and space.intersect_ray(way).is_empty():
			return at
	return global_position + up * 2.1


# The dashboard

## What the dashboard menu offers right now. Each row is [action, title, choice, usable].
func dash_options(seat: int) -> Array[Array]:
	var ignition := "Turn On"
	if engine == Engine_.ON:
		ignition = "Turn Off"
	elif engine == Engine_.STARTING:
		ignition = "Starting"
	elif engine == Engine_.HOTWIRING:
		ignition = "Hotwiring"
	elif not has_key and not hotwired:
		ignition = "Hotwire"
	return [
		["ignition", "Ignition", ignition if seat == DRIVER else "Driver only", seat == DRIVER and engine in [Engine_.OFF, Engine_.ON]],
		["lights", "Headlights", "Turn Off" if lights_on else "Turn On", true],
		["lock", "Doors", "Unlock Doors" if locked else "Lock Doors", true],
		["radio", "Radio", "Turn Off" if radio_on else "Turn On", true],
	]


## Works one of the dashboard controls. Returns a short note to show, or "".
func use_dash(action: String, player: Node3D) -> String:
	var seat := seat_of(player)
	if seat < 0:
		return ""
	if following and action != "ignition":
		sync.ask(action)
		return ""
	return work(action, sync.id_of(player))


## The control itself, for whoever runs this buggy.
func work(action: String, who: int) -> String:
	_wake()
	match action:
		"ignition":
			if engine == Engine_.ON:
				engine = Engine_.OFF
				_sound.click()
				return "ENGINE OFF"
			if engine != Engine_.OFF:
				return ""
			if fuel <= 0.0:
				_sound.click()
				return "OUT OF FUEL"
			if has_key or hotwired:
				engine = Engine_.STARTING
				_engine_left = START_TIME
				_sound.crank()
			else:
				engine = Engine_.HOTWIRING
				_engine_left = HOTWIRE_TIME
		"lights":
			lights_on = not lights_on
			high_beam = false
			_sound.click()
		"lock":
			locked = not locked
			# Whoever locks it can get back in.
			key_holder = who if locked else 0
			_sound.latch()
			return "DOORS LOCKED" if locked else "DOORS UNLOCKED"
		"radio":
			radio_on = not radio_on
			_sound.click()
	return ""


## The light key: low beam, high beam, off. A passenger can only turn them on and off.
func cycle_lights(player: Node3D) -> void:
	if following or not lights_on or high_beam:
		use_dash("lights", player)
	elif seat_of(player) >= 0:
		high_beam = true
		_sound.click()


## Sounds the horn, here and in every game that follows this one.
func honk() -> void:
	if following or _horn_left > 0.0:
		return
	_wake()
	_horn_left = HORN_TIME
	_sound.honk()


func hotwire_progress() -> float:
	return 1.0 - _engine_left / HOTWIRE_TIME if engine == Engine_.HOTWIRING else 0.0


func refuel(percent: float) -> void:
	fuel = clampf(fuel + percent, 0.0, 100.0)


func _stop_working_ignition() -> void:
	if engine in [Engine_.HOTWIRING, Engine_.STARTING]:
		engine = Engine_.OFF


func _tick_engine(delta: float) -> void:
	if engine in [Engine_.HOTWIRING, Engine_.STARTING]:
		_engine_left -= delta
		if _engine_left <= 0.0:
			if engine == Engine_.HOTWIRING:
				hotwired = true
				engine = Engine_.STARTING
				_engine_left = START_TIME
				_sound.crank()
			else:
				engine = Engine_.ON
	elif engine == Engine_.ON:
		fuel = maxf(0.0, fuel - lerpf(FUEL_IDLE, FUEL_FULL, throttle) * delta)
		if fuel <= 0.0:
			engine = Engine_.OFF


# Sharing

func get_network_state() -> Dictionary:
	var flags := 0
	var bits: Array[bool] = [lights_on, locked, radio_on, hotwired, has_key, brake > 0.05, handbrake, paved]
	for i in bits.size():
		flags |= int(bits[i]) << i
	var state := {
		"v": Sync.VERSION,
		"p": Sync.pack(global_position, 0.001), "q": Sync.pack_turn(global_basis), "l": Sync.pack(velocity, 0.01),
		"st": snappedf(steer, 0.01), "th": snappedf(throttle, 0.01), "g": gear, "r": roundi(rpm),
		"e": engine, "f": snappedf(fuel, 0.1), "b": flags,
		"k": key_holder, "o": [int(_seats[0].get("id", 0)), int(_seats[1].get("id", 0))],
	}
	var extra := Sync.HORN * int(_horn_left > 0.0) + Sync.BOOST * int(boosting) + Sync.HIGH_BEAM * int(high_beam)
	if extra != 0:
		state["x"] = extra
	if not variant_fixed:
		state["w"] = Sync.VARIANTS.find(model.variant)
	return state


## Follows a state from another game. Anything malformed is refused and changes nothing.
func apply_network_state(state: Dictionary) -> bool:
	var clean := Sync.checked(state)
	if clean.is_empty():
		return false
	# The driver keeps the wheel when the server repeats a state that still seats them.
	following = not (local_seat() == DRIVER and int(clean["o"][0]) == sync.my_id())
	_rest = 0.0
	if clean["e"] != engine and clean["e"] == Engine_.STARTING:
		_sound.crank()
	engine = clean["e"]
	fuel = clean["f"]
	key_holder = clean["k"]
	lights_on = clean["b"][0]
	locked = clean["b"][1]
	radio_on = clean["b"][2]
	hotwired = clean["b"][3]
	has_key = clean["b"][4]
	brake = float(clean["b"][5])
	handbrake = clean["b"][6]
	paved = clean["b"][7]
	gear = clean["g"]
	rpm = clean["r"]
	throttle = clean["th"]
	steer = clean["st"]
	if following:
		_hear_extra(int(clean.get("x", 0)) if clean["o"][0] != 0 else int(clean.get("x", 0)) & Sync.HIGH_BEAM)
	high_beam = high_beam and lights_on
	if not variant_fixed and clean.has("w") and Sync.VARIANTS[clean["w"]] != model.variant:
		set_variant(Sync.VARIANTS[clean["w"]])
	sync.place(clean)
	_match_seats(clean["o"])
	return true


func _hear_extra(bits: int) -> void:
	var horn := bits & Sync.HORN != 0
	if horn and not _horn_heard:
		_sound.honk()
	_horn_heard = horn
	boosting = bits & Sync.BOOST != 0
	high_beam = bits & Sync.HIGH_BEAM != 0


## This game takes the wheel from here on.
func take_over() -> void:
	if following:
		following = false
		boosting = false
		_gear = clampi(int(gear), 1, 4) if gear.is_valid_int() else 1
		_wake()


## Seats remote players as the driving game says. The local player's own seat is settled in
## vehicle_sync.gd, because their own game hears about it last.
func _match_seats(ids: Array) -> void:
	for i in 2:
		var record := _seats[i]
		var has := int(record.get("id", 0))
		if record.get("local", false) or has == ids[i]:
			continue
		if has != 0:
			var who := occupant(i)
			_release(i, _way_out(who, i) if who else Vector3.INF)
		if ids[i] != 0 and ids[i] != sync.my_id():
			var body := sync.body(ids[i])
			if body:
				if seat_of(body) >= 0:
					_release(seat_of(body))
				_take(body, i, ids[i])


# Driving

func up_way() -> Vector3:
	return Vector3.UP if flat_ground else Boot.surface_up(global_position)


func top_speed_share() -> float:
	return clampf(absf(speed) / GEAR_TOP[3], 0.0, 1.0)


func _wake() -> void:
	_rest = 0.0


func _physics_process(delta: float) -> void:
	_clock += delta
	_horn_left = maxf(0.0, _horn_left - delta)
	for i in 2:
		var who: Variant = _seats[i].get("player")
		if _seats[i].is_empty():
			continue
		if not is_instance_valid(who):
			_release(i)
		elif who.get("dying") == true:
			exit_vehicle(who)
		elif who.get("hurt_flash") != null:
			# Their own walking step normally fades this.
			who.hurt_flash = maxf(0.0, who.hurt_flash - delta)
		if is_instance_valid(who) and who.get("hit_marker") != null:
			who.hit_marker = maxf(0.0, float(who.hit_marker) - delta)
	_tick_spared(delta)
	if not following and global_position.distance_squared_to(_now.origin) > 0.01:
		# Stand it up on a round world before it is seen.
		if global_basis.y.dot(up_way()) < 0.9:
			Boot.align_to_up(self, up_way())
		settle()
	_before = _now
	if following:
		_follow(delta)
		return
	_read_controls(delta)
	_tick_engine(delta)
	# A parked buggy costs almost nothing.
	if _rest > REST_AFTER and engine == Engine_.OFF:
		return
	_drive(delta)
	_strike_prey()
	_now = global_transform.orthonormalized()
	_tick_lean(delta)
	var still := velocity.length() < 0.05 and throttle < 0.01 and occupant(DRIVER) == null
	_rest = _rest + delta if still else 0.0


func _read_controls(delta: float) -> void:
	var want := [0.0, 0.0, 0.0, false, false]
	if not autopilot.is_empty():
		want = autopilot
	elif local_seat() == DRIVER and view.controls_free():
		want = view.read_pedals()
	elif occupant(DRIVER) == null and not _coast:
		want[1] = 0.25  # Left alone, it rolls to a stop and parks.
	throttle = move_toward(throttle, want[0], delta * 6.0)
	brake = move_toward(brake, want[1], delta * 8.0)
	handbrake = want[3]
	_tick_boost(want.size() > 4 and want[4], delta)
	# Turn in briskly when slow and calmly when fast; let go and it centres.
	var rate := lerpf(5.0, 2.6, top_speed_share())
	if absf(want[2]) < absf(steer) or want[2] * steer < 0.0:
		rate *= 1.7
	steer = move_toward(steer, want[2], delta * rate)


func _tick_boost(wanted: bool, delta: float) -> void:
	var able := engine == Engine_.ON and throttle > 0.1 and speed > -0.5
	if not wanted:
		_boost_ready = true
	if boosting:
		boosting = wanted and able and boost > 0.0
	elif wanted and able and _boost_ready and boost >= BOOST_LEAST and wheels_down >= 2:
		boosting = true
		_boost_ready = false
		_lean_speed.x += 0.5  # The nose lifts.
		if view:
			view.kick()
	_spend_boost(delta)


func _spend_boost(delta: float) -> void:
	boost = clampf(boost - delta / BOOST_TIME if boosting else boost + delta / BOOST_REFILL, 0.0, 1.0)


func _drive(delta: float) -> void:
	var up := up_way()
	var ground := _feel_ground(up, delta)
	var body_up := global_basis.y.normalized()
	var on_ground := wheels_down >= 2
	# Not slerp: it loses its axis when the two are almost the same, as they are on a planet.
	body_up = body_up.lerp(ground["normal"] if on_ground else up, 1.0 - exp(-delta * (13.0 if on_ground else 0.8))).normalized()
	var nose := (-global_basis.z).slide(body_up).normalized()
	nose = nose.rotated(body_up, -yaw_rate * delta)
	var right := nose.cross(body_up)
	global_basis = Basis(right, body_up, -nose)

	var along := velocity.dot(nose)
	var across := velocity.dot(right)
	_fall = velocity.dot(body_up)
	var hold := DIRT if not paved else 1.0
	if on_ground:
		along += -up.dot(nose) * SLOPE_PULL * delta
		across += -up.dot(right) * SLOPE_PULL * delta
		along = _push(along, hold, delta)
		# The handbrake breaks the back loose. Grip comes back over a second or so.
		var loose := handbrake and absf(along) > 4.0
		_drift = move_toward(_drift, 1.0 if loose else 0.0, delta * (6.0 if loose else (0.8 if absf(across) > 2.5 else 2.2)))
		var bite := lerpf(GRIP, DRIFT_GRIP, _drift) * hold * delta
		var fix := clampf(-across, -bite, bite)
		across += fix
		along += signf(along) * absf(fix) * 0.35 * float(absf(across) > 0.5)
		var reversing := brake > 0.05 and engine == Engine_.ON and not handbrake and (occupant(DRIVER) != null or not autopilot.is_empty())
		if absf(along) < 0.35 and throttle < 0.05 and not reversing:
			along = 0.0
			across = move_toward(across, 0.0, delta * 8.0)
		_turn(along, across, hold, delta)
	else:
		yaw_rate = move_toward(yaw_rate, 0.0, delta * 0.5)
	velocity = nose * along + right * across + body_up * _fall
	# On its wheels the pull down a slope is already in there, so a parked buggy stays put.
	velocity -= (body_up * up.dot(body_up) if on_ground else up) * GRAVITY * delta
	velocity += body_up * float(ground["push"]) * delta
	speed = along
	slip = across if on_ground else 0.0
	_shift(along, delta)
	_move(up)
	for i in 4:
		var turning := 0.0 if handbrake and i >= 2 else speed / model.tyre_radius
		_spins[i] = wrapf(_spins[i] + turning * delta, 0.0, TAU * 20.0)


## Four rays find the ground under the wheels. Returns its slope and how hard the springs push.
func _feel_ground(up: Vector3, delta: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var here := global_transform
	var spots: Array[Vector3] = []
	var push := 0.0
	var deepest := 0.0
	wheels_down = 0
	var grounds: Array[Dictionary] = []
	for i in 4:
		var foot := Vector3(Model.WHEELS[i].x, 0, Model.WHEELS[i].z)
		_ray.from = here * (foot + Vector3(0, RAY_TOP, 0))
		_ray.to = here * (foot - Vector3(0, DROOP, 0))
		var hit := space.intersect_ray(_ray)
		var height := -DROOP
		if not hit.is_empty() and (hit["normal"] as Vector3).dot(up) > 0.55:
			height = (here.affine_inverse() * (hit["position"] as Vector3)).y
			wheels_down += 1
			grounds.append(hit)
		var squash := height + DROOP
		if squash > 0.0:
			# A kerb arrives in one step. Limit how hard it kicks.
			var closing := clampf((squash - _squash[i]) / delta, -2.5, 2.5)
			push += maxf(0.0, SPRING * minf(squash, TRAVEL * 1.5) + DAMPING * closing) * 0.25
		_squash[i] = squash
		deepest = maxf(deepest, squash)
		wheel_heights[i] = lerpf(wheel_heights[i], clampf(height, -DROOP, TRAVEL - DROOP), 1.0 - exp(-delta * 30.0))
		spots.append(here * (foot + Vector3(0, height, 0)))
	if deepest > TRAVEL + 0.06:
		# The springs are fully squashed: lift the body instead.
		global_position += global_basis.y * (deepest - TRAVEL - 0.06)
		var sink := velocity.dot(global_basis.y)
		if sink < 0.0:
			velocity -= global_basis.y * sink
	var ahead := (spots[0] + spots[1] - spots[2] - spots[3])
	var beside := (spots[1] + spots[3] - spots[0] - spots[2])
	var normal := beside.cross(ahead).normalized()
	if normal.dot(up) < 0.6:
		normal = up
	if not grounds.is_empty():
		paved = _on_road(grounds)
	return {"normal": normal, "push": push}


func _on_road(grounds: Array[Dictionary]) -> bool:
	if is_paved.is_valid():
		return bool(is_paved.call(global_position))
	var soft := 0
	for hit in grounds:
		var node := hit["collider"] as Node
		while node:
			if node.is_in_group("offroad") or node.is_in_group("step_grass") or node.is_in_group("step_dirt"):
				soft += 1
				break
			node = node.get_parent()
	return soft * 2 < grounds.size()


## Engine, brakes and drag along the nose.
func _push(along: float, hold: float, delta: float) -> float:
	var running := engine == Engine_.ON
	var pull := 0.0
	var braking := 0.0
	if running and throttle > 0.0 and along > -0.5:
		pull = minf(PULL * hold, POWER / maxf(absf(along), 1.0)) * throttle * (0.25 if _shift_left > 0.0 else 1.0)
	elif throttle > 0.0 and along < 0.0:
		braking = BRAKES * throttle
	if boosting and along > -0.5:
		pull += BOOST_PULL * hold * clampf((BOOST_TOP - along) / 8.0, 0.0, 1.0)
	if brake > 0.0:
		if along > 0.6 or not running or occupant(DRIVER) == null and autopilot.is_empty():
			braking = BRAKES * brake
		elif along > -REVERSE_SPEED:
			pull = -4.5 * brake
	if handbrake:
		# On the throttle a slide keeps most of its speed; off it, the locked wheels drag.
		braking = maxf(braking, lerpf(4.2, 2.4, throttle * absf(steer)))
	var drag := ROLLING + DRAG * along * along + (0.0 if paved else DIRT_DRAG * absf(along))
	if throttle < 0.05:
		drag += 0.7 + 0.03 * absf(along)
	along += pull * delta
	return move_toward(along, 0.0, (drag + braking * hold) * delta)


func _turn(along: float, across: float, hold: float, delta: float) -> void:
	# Slow, the wheels set the turn. Fast, grip does, so full lock is always just about usable.
	var by_wheels := absf(along) / Model.WHEELBASE * tan(LOCK_ANGLE)
	var by_grip := TURN_GRIP * hold / maxf(absf(along), 1.0)
	var want := steer * minf(by_wheels, by_grip) * signf(along)
	if _drift > 0.0 and along > 3.0:
		want *= 1.0 + 1.1 * _drift
		# The body slides at an angle to its nose. The front wheels pull the nose back towards the
		# way it is really going, more so when steered into the slide, so it can be held and caught.
		var angle := atan2(across, along)
		if want * angle < 0.0:
			want *= 1.0 - smoothstep(DRIFT_ANGLE * 0.55, DRIFT_ANGLE, absf(angle))
		want += angle * _drift * (CATCH + (COUNTER * absf(steer) if steer * angle > 0.0 else 0.0))
	yaw_rate = lerpf(yaw_rate, want, 1.0 - exp(-delta * lerpf(9.0, 5.0, _drift)))


func _shift(along: float, delta: float) -> void:
	_shift_left = maxf(0.0, _shift_left - delta)
	var pace := absf(along)
	if along > 0.0 and _shift_left <= 0.0:
		if _gear < 4 and pace > UPSHIFT[_gear - 1]:
			_gear += 1
			_shift_left = SHIFT_TIME
		elif _gear > 1 and pace < DOWNSHIFT[_gear - 2]:
			_gear -= 1
	if pace < 0.6:
		_gear = 1
	var running := engine == Engine_.ON
	if along < -0.3:
		gear = "R"
	elif pace < 0.6:
		gear = "D" if running and not handbrake and occupant(DRIVER) else "P"
	else:
		gear = str(_gear)
	var want := 0.0
	if running:
		var share := pace / (REVERSE_SPEED * 1.2 if along < 0.0 else GEAR_TOP[_gear - 1])
		want = clampf(lerpf(900.0, 6400.0, share), 900.0 + 900.0 * throttle, 6600.0)
	rpm = lerpf(rpm, want, 1.0 - exp(-delta * 9.0))


## World zombies sit on another layer, so the slide never sees them. Strike anyone the hunt lists.
func _strike_prey() -> void:
	if following or not hunt.is_valid():
		return
	var pace := velocity.length()
	if pace < 1.2:
		return
	var found: Variant = hunt.call()
	if typeof(found) != TYPE_ARRAY:
		return
	for item: Variant in found:
		var body := item as Node3D
		if body == null or not is_instance_valid(body) or _spared.has(body) or body.get("dead") == true:
			continue
		var local: Vector3 = global_transform.affine_inverse() * body.global_position
		if absf(local.x) > 1.2 or local.y < -0.5 or local.y > 2.3 or local.z > 1.35 or local.z < -2.15:
			continue
		bumped.emit(body, pace)
		velocity *= 0.88
		_spare(body)


## Passes through someone for a moment, so they are neither hit again nor pushed along.
func _spare(body: Node3D) -> void:
	add_collision_exception_with(body)
	_spared[body] = 1.0


func _tick_spared(delta: float) -> void:
	for body: Variant in _spared.keys():
		_spared[body] -= delta
		if not is_instance_valid(body):
			_spared.erase(body)
		elif _spared[body] <= 0.0:
			remove_collision_exception_with(body)
			_spared.erase(body)


func _move(up: Vector3) -> void:
	var intent := velocity
	move_and_slide()
	velocity = intent
	var worst := 0.0
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var normal := hit.get_normal()
		var closing := -intent.dot(normal)
		var other := hit.get_collider() as Node3D
		if other is CharacterBody3D and not other.is_in_group("vehicles"):
			# People and zombies slow it down a little. They do not stop it like a wall.
			if closing > 1.0:
				bumped.emit(other, closing)
				velocity *= 0.88
			_spare(other)
			continue
		if velocity.dot(normal) < 0.0:
			velocity = velocity.slide(normal)
		if normal.dot(up) > 0.6 or closing <= worst:
			continue
		worst = closing
		# Scrub along the wall, spring back a touch, and let the nose swing away from it.
		velocity = velocity * (1.0 - clampf(closing / 40.0, 0.0, 0.5)) + normal.slide(up) * minf(closing * 0.16, 3.0)
		var arm := hit.get_position() - global_position
		yaw_rate += clampf(-arm.cross(normal).dot(up) * closing * 0.05, -1.6, 1.6)
	if worst > 2.5:
		_sound.crash(worst)
		if view:
			view.jolt(worst)
		crashed.emit(worst)


## Follow someone else's driving. vehicle_sync.gd moves the body; this works out the rest.
func _follow(delta: float) -> void:
	sync.carry(delta)
	_now = global_transform.orthonormalized()
	var nose := -global_basis.z
	speed = velocity.dot(nose)
	slip = velocity.dot(global_basis.x)
	_feel_ground(up_way(), delta)
	_drift = move_toward(_drift, 1.0 if handbrake and absf(speed) > 4.0 else 0.0, delta * (6.0 if handbrake else 1.5))
	_spend_boost(delta)
	for i in 4:
		_spins[i] = wrapf(_spins[i] + (0.0 if handbrake and i >= 2 else speed / model.tyre_radius) * delta, 0.0, TAU * 20.0)
	_tick_lean(delta)


## The body leans into its springs: back under power, down when braking, out in turns.
func _tick_lean(delta: float) -> void:
	var change := (velocity - _last_velocity) / delta
	_last_velocity = velocity
	var local := global_basis.inverse() * change
	var goal := Vector2(clampf(-local.z * 0.0062, -0.085, 0.065), clampf(local.x * 0.0062, -0.085, 0.085))
	if wheels_down < 2:
		goal = Vector2.ZERO
	_lean_speed += ((goal - _lean) * 210.0 - _lean_speed * 18.0) * delta
	_lean += _lean_speed * delta
	# A gentle, uneven bob from the road, rougher on dirt.
	var pace := top_speed_share()
	var rough := (0.0035 if paved else 0.011) * smoothstep(0.02, 0.5, pace)
	_bob = (sin(_clock * 9.1) + 0.6 * sin(_clock * 14.7 + 1.3) + 0.35 * sin(_clock * 23.3)) * rough
	if engine == Engine_.ON:
		_bob += sin(_clock * 71.0) * 0.0006


# Looks

## The prompt beside an empty seat, for whoever is walking on this computer.
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("interact") or event.is_echo() or not is_instance_valid(local_player):
		return
	var seat := seat_in_reach(local_player)
	if seat < 0 or Boot.map_open or local_player.get("chat_controls_locked") == true or local_player.get("match_controls_locked") == true:
		return
	if enter_seat(local_player, seat):
		get_viewport().set_input_as_handled()
	elif locked:
		_sound.latch()
		hud.note("DOORS LOCKED")
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# Between two physics steps, show the place in between.
	var shown := _before.interpolate_with(_now, Engine.get_physics_interpolation_fraction())
	model.global_transform = shown
	model.hub.transform = Transform3D(Basis.from_euler(Vector3(_lean.x, 0, _lean.y)), Vector3(0, _bob + (_lean.x * 0.25), 0))
	var angle := atan(yaw_rate * Model.WHEELBASE / maxf(absf(speed), 2.5)) * signf(speed) if absf(speed) > 8.0 else steer * LOCK_ANGLE
	model.pose_wheels(wheel_heights, lerpf(angle, steer * 0.3, _drift), _spins)
	model.pose_dash(steer * RIM_LOCK + (sin(_clock * 31.0) * 0.02 if engine == Engine_.HOTWIRING else 0.0), absf(speed) * MPH / 100.0, fuel / 100.0)
	# Someone has to be pressing the pedal: an empty buggy holds its own brakes with the lamps out.
	var braking := (brake > 0.05 or handbrake or gear == "R") and (occupant(DRIVER) != null or not autopilot.is_empty())
	var tail := int(lights_on) + 2 * int(braking) + 32 * int(high_beam) + 4 * int(radio_on) + 8 * int(has_key) + 16 * int(hotwired)
	if tail != _tail_state:
		_tail_state = tail
		model.show_lights(lights_on, braking, high_beam)
		model.show_radio(radio_on)
		model.show_ignition(has_key, hotwired)
	_sound.follow(self)
	_dust.follow(self)
	for i in 2:
		var who := occupant(i)
		if who:
			who.global_transform = _seat_place(i)
			var body: Variant = who.get("humanoid")
			if is_instance_valid(body):
				body.transform = Transform3D.IDENTITY  # A hit tips a standing body back.
	if hud == null and local_player != null and is_instance_valid(local_player) and _near(local_player):
		_make_hud()


func _seat_place(seat: int) -> Transform3D:
	return model.global_transform * model.hub.transform * Transform3D(Basis.IDENTITY, Model.SEATS[seat])


func _near(player: Node3D) -> bool:
	return player.global_position.distance_to(global_position) < REACH * 1.6


## The seat a player standing here would get into, or -1.
func seat_in_reach(player: Node3D) -> int:
	if player == null or not is_instance_valid(player) or not _near(player) or seat_of(player) >= 0:
		return -1
	var spot := global_transform.affine_inverse() * player.global_position
	var first := DRIVER if spot.x < 0.0 else PASSENGER
	if Vector2(spot.x, spot.z - 0.2).length() > REACH:
		return -1
	return first if seat_free(first) else (1 - first if seat_free(1 - first) else -1)


func _pose_player(player: Node3D, seat: int) -> void:
	player.global_transform = _seat_place(seat)
	var body: Variant = player.get("humanoid")
	if is_instance_valid(body):
		body.transform = Transform3D.IDENTITY
		body.force_clip("Driving_Loop" if seat == DRIVER else "Sitting_Idle_Loop", 0.0)


## After the bodies have been animated: hands on the wheel, then the exact close-up view.
func _finish_frame() -> void:
	var driver := occupant(DRIVER)
	if driver:
		var body: Variant = driver.get("humanoid")
		if is_instance_valid(body) and body.visible and body.has_method("_reach_arm"):
			var hub := model.global_transform * model.hub.transform
			for hand: Array in [["r", 0.12], ["l", PI - 0.12]]:
				var grip := hub * model.rim_point(hand[1])
				var side := 1.0 if hand[0] == "r" else -1.0
				var wrist := grip.origin + hub.basis * Vector3(side * 0.03, -0.015, 0.06)
				var elbow := hub * (Model.SEATS[DRIVER] + Vector3(side * 0.42, 0.55, 0.30))
				body._reach_arm("upperarm_" + hand[0], "lowerarm_" + hand[0], "hand_" + hand[0], wrist, elbow)
	if view and local_seat() >= 0:
		view.finish_frame()


func _open_view(player: Node3D, seat: int) -> void:
	_make_hud()
	if view == null:
		view = View.new()
		view.buggy = self
		add_child(view)
	view.begin(player, seat)
	hud.begin(seat)


func _close_view() -> void:
	if view:
		view.end()
	if hud:
		hud.end()


func _make_hud() -> void:
	if hud == null:
		hud = Hud.new()
		hud.buggy = self
		add_child(hud)


## Runs once a frame after mockup_human.gd (priority 80) has posed everyone.
class Late extends Node:
	var buggy: Node3D

	func _init() -> void:
		process_priority = 90

	func _process(_delta: float) -> void:
		buggy._finish_frame()
