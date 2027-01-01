extends Node
## Shares one vehicle between games over Net, the same way players share their poses.
##
## One game at a time runs the vehicle and sends its state; the others follow. Taking the wheel
## takes over. Every claim has a higher number than the last, and if two players sit down in the
## same moment the lower player id keeps the seat. Passengers send requests to whoever runs it.

const Profiles := preload("res://scripts/vehicles/vehicle_profiles.gd")
const Stations := preload("res://scripts/radio/radio_stations.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const VERSION := 1
const FUEL_MAX := 140.0  # A garage tank holds 40% more than the stock 100.
const SEND_RATE := 15.0
const REST_RATE := 1.0
const DELAY := 0.12  # As in remote_player.gd.
const GUESS_AHEAD := 0.25
const JUMP := 40.0
const SEAT_GRACE := 1.2
const GEARS: Array[String] = ["P", "R", "D", "1", "2", "3", "4"]
const CARE_REACH := 6.0  # How near someone has to stand to fill or mend it.
## Towing an empty one with a winch, see haul().
const HAUL_KEEP := 0.3  # Seconds that it goes on without a pull.
const HAUL_ROLL := 4.0  # How long it may roll to a stop after that.
const HAUL_REACH := 32.0  # From whoever pulls, a whole cable and a truck.
const HAUL_FAST := 20.0  # m/s.
const MAX_ID := 9007199254740992.0
## The looks a buggy can have. States carry the place in this list, so only add to the end.
const VARIANTS: Array[String] = ["town_patrol", "mountain_trail", "desert_baja", "harbor_utility"]
## Bits of the optional "x" field. Games and servers from before it leave it out.
const HORN := 1
const BOOST := 2
const HIGH_BEAM := 4
## "g" stops at fourth, because servers and games from before the longer gearboxes refuse more.
const FIFTH := 8
const SIXTH := 16
## The top three bits are how damaged it is, from 0 to 7.
const DAMAGE_SHIFT := 5
const DAMAGE := 7 << DAMAGE_SHIFT

var buggy: Node3D
var vehicle_id := ""
var body_of: Callable  # Player id -> their node in this game, or null.
## Another way to send, such as a dedicated server: post.call(to, data), with 0 for everyone.
## Hand what arrives to receive(). This game's own id then goes in local_id.
var post: Callable
var local_id := 0
## Seconds that only go forwards. Tests that run faster than real time bring their own.
var clock: Callable
var told_parts := 0  # The build in the last state from elsewhere.

var _runner := 0  # Whose game runs it. 0 until anyone has touched it.
var _claim := 0
var _count := 0
var _heard := -1
var _wait := 0.0
var _lag := INF
var _buffer: Array[Dictionary] = []
var _asked := 0.0
var _driver := 0  # Whoever the last state from elsewhere put at the wheel.
var _hauling := false
var _haul_left := 0.0
var _haul_shut := 0.0  # Refused, so this game leaves it alone for a moment.
var _sent_seats: Array = [0, 0]


func _exit_tree() -> void:
	if Net.message.is_connected(receive):
		Net.message.disconnect(receive)
		Net.peer_joined.disconnect(_greet)
		Net.peer_left.disconnect(_check_runner)


## The id must be the same in every game. body_of(id) finds a player's node.
func go_online(id: String, bodies: Callable) -> void:
	vehicle_id = id
	if not buggy.radio_on:
		buggy.station = posmod(hash(id), Stations.LIST.size())
	body_of = bodies
	if not post.is_valid() and not Net.message.is_connected(receive):
		Net.message.connect(receive)
		Net.peer_joined.connect(_greet)
		Net.peer_left.connect(_check_runner)


## Live on the relay, and on the dedicated world once this buggy has a way to post.
func is_live() -> bool:
	return vehicle_id != "" and (post.is_valid() or Net.is_online())


func my_id() -> int:
	if local_id != 0:
		return local_id
	return Net.local_id if Net.local_id != 0 else -1


func is_local(player: Node3D) -> bool:
	return player == buggy.local_player or is_instance_valid(player.get("camera_rig"))


func id_of(player: Node3D) -> int:
	if is_local(player):
		return my_id()
	if body_of.is_valid():
		for id: int in Net.peers:
			if body_of.call(id) == player:
				return id
	return -2 - int(player.get_instance_id() % 1000000007)


func body(id: int) -> Node3D:
	return body_of.call(id) if body_of.is_valid() else null


# What this game does

func sat_down(seat: int) -> void:
	if not is_live():
		# After the online world drops, a buggy left following has nobody to hear from.
		if buggy.following:
			buggy.take_over()
		return
	if Net.using_dedicated:
		# The server seats people. The driver still runs the buggy and sends its state.
		if seat == 0:
			_take_over()
		else:
			_asked = SEAT_GRACE
			_send(0, {"t": "vehicle_ask", "id": vehicle_id, "do": "sit", "seat": seat})
		return
	if seat == 0 or _runner == 0 or not _present(_runner):
		_take_over()
	elif _runner == my_id():
		_send_state()
	else:
		_asked = SEAT_GRACE
		_send(_runner, {"t": "vehicle_ask", "id": vehicle_id, "do": "sit"})


func got_up() -> void:
	if not is_live():
		return
	if Net.using_dedicated:
		_send(0, {"t": "vehicle_ask", "id": vehicle_id, "do": "leave"})
		if _runner == my_id():
			_send_state()
		return
	if _runner == my_id():
		_send_state()
	else:
		_asked = SEAT_GRACE
		_send(_runner, {"t": "vehicle_ask", "id": vehicle_id, "do": "leave"})


## A passenger working the dashboard of a buggy that someone else's game runs. Also "fuel" and
## "mend", from someone beside it with a can or a repair kit.
func ask(action: String) -> void:
	if not is_live() or _runner == my_id():
		return
	_send(0 if Net.using_dedicated else _runner, {"t": "vehicle_ask", "id": vehicle_id, "do": action})


## Somebody beside a vehicle says what they bolted on: "parts" and the number of the build.
static func build_in(wish: String) -> int:
	var number := wish.trim_prefix("parts")
	return int(number) if number.is_valid_int() and number.length() < 9 and int(number) >= 0 and int(number) <= Parts.MOST else -1


static func can_refit(wish: String, driver: int) -> bool:
	return driver == 0 and build_in(wish) >= 0


## Something pulls at this vehicle. With nobody at its wheel, this game moves it for as long as
## that goes on and tells the others where it is. False when it is not this game's to move.
func haul() -> bool:
	if not is_live() or not (buggy.following or _hauling):
		return true
	if _driver != 0 or _haul_shut > 0.0 or (buggy.locked and buggy.key_holder != my_id()):
		return false
	if not Net.using_dedicated and not post.is_valid():
		_take_over()
		return true
	_haul_left = HAUL_KEEP
	if not _hauling:
		_hauling = true
		_wait = 0.0
		buggy.following = false
		buggy.velocity = Vector3.ZERO
		buggy.settle()
	return true


## Who was at the wheel in the last state from elsewhere, or 0.
func driver() -> int:
	return _driver


func is_hauling() -> bool:
	return _hauling


func _tick_haul(delta: float) -> void:
	_haul_left -= delta
	var done: bool = _haul_left < 0.0 and buggy.velocity.length() < 0.05 or _haul_left < -HAUL_ROLL
	_wait -= delta
	if _wait > 0.0 and not done:
		return
	_wait = 1.0 / SEND_RATE
	var pace: Vector3 = Vector3.ZERO if done else buggy.velocity
	_count += 1
	_send(0, {"t": "vehicle_tow", "id": vehicle_id, "n": _count, "p": pack(buggy.global_position + buggy.frame, 0.001), "q": pack_turn(buggy.global_basis), "l": pack(pace, 0.01), "sure": done})
	if done:
		_end_haul()
		# It rests here until the server says something else.
		var state: Dictionary = checked(buggy.get_network_state())
		if not state.is_empty():
			state["l"] = Vector3.ZERO
			place(state)


func _end_haul() -> void:
	_hauling = false
	_buffer.clear()
	_lag = INF
	buggy.following = true


func _take_over() -> void:
	_hauling = false
	_driver = 0
	_claim += 1
	_runner = my_id()
	_buffer.clear()
	buggy.take_over()
	_send_state()


func _now() -> float:
	return clock.call() if clock.is_valid() else Time.get_ticks_msec() / 1000.0


func _present(id: int) -> bool:
	return id == my_id() or post.is_valid() or Net.peers.has(id)


## The player whose game ran it has gone. The lowest id left picks it up.
func _check_runner() -> void:
	if _runner == 0 or _present(_runner):
		return
	for id: int in Net.peers:
		if id < my_id():
			return
	_take_over()


func _greet() -> void:
	if is_live() and _runner == my_id():
		_send_state()


func _physics_process(delta: float) -> void:
	_asked = maxf(0.0, _asked - delta)
	_haul_shut = maxf(0.0, _haul_shut - delta)
	if _hauling:
		if is_live():
			_tick_haul(delta)
		else:
			_hauling = false
		return
	if _runner != my_id() or not is_live():
		return
	_wait -= delta
	if _wait <= 0.0:
		_send_state()


func _send_state() -> void:
	var busy: bool = buggy.velocity.length() > 0.05 or buggy.occupant(0) != null
	_wait = 1.0 / (SEND_RATE if busy else REST_RATE)
	_count += 1
	var state: Dictionary = buggy.get_network_state()
	var seats: Array = state.get("o", [0, 0])
	var sure := seats != _sent_seats
	_sent_seats = seats.duplicate()
	_send(0, {"t": "vehicle", "id": vehicle_id, "claim": _claim, "n": _count, "at": roundi(_now() * 1000.0), "state": state, "sure": sure})


func _send(to: int, data: Dictionary) -> void:
	if post.is_valid():
		post.call(to, data)
	elif to == 0:
		Net.send(data)
	else:
		Net.send_to(to, data)


# What other games say

func receive(from: int, data: Dictionary) -> void:
	if vehicle_id == "" or data.get("id") is not String or data["id"] != vehicle_id:
		return
	# The dedicated server speaks as id 0, including corrections meant for this game.
	if from == my_id() and from != 0 and data.get("fix") != true:
		return
	match data.get("t"):
		"vehicle":
			_hear_state(from, data)
		"vehicle_ask":
			_hear_ask(from, String(data["do"]) if data.get("do") is String else "")


func _hear_state(from: int, data: Dictionary) -> void:
	if not (_is_number(data.get("claim"), 1e9) and _is_number(data.get("n"), MAX_ID) and _is_number(data.get("at"), MAX_ID) and data.get("state") is Dictionary):
		return
	var claim := int(data["claim"])
	var count := int(data["n"])
	var state: Dictionary = (data["state"] as Dictionary).duplicate()
	state["_at"] = float(data["at"]) / 1000.0
	var clean := checked(state)
	if clean.is_empty():
		return
	if from == 0:
		# The dedicated server numbers every state itself. The driver named in the seats runs it.
		if _hauling and data.get("halt") == true and claim == _claim and count >= _heard:
			# It may repeat a state that is known already, which has to count once more.
			_end_haul()
			_haul_shut = 2.0
			_heard = count - 1
		if claim < _claim or (claim == _claim and count <= _heard):
			return
		if claim != _claim:
			_lag = INF
			_buffer.clear()
		_claim = claim
		var driver := int(clean["o"][0])
		_runner = my_id() if driver == my_id() else driver
		_heard = count
		_driver = driver
		if _hauling and driver != 0:
			_end_haul()
			_haul_shut = 2.0
		buggy.apply_network_state(state)
		_check_own_seat(clean["o"])
		return
	if claim < _claim or (claim == _claim and _runner != 0 and from > _runner):
		return
	if claim == _claim and from == _runner and count <= _heard:
		return
	if claim != _claim or from != _runner:
		_claim = claim
		_runner = from
		_lag = INF
		_buffer.clear()
	_heard = count
	_driver = int(clean["o"][0])
	buggy.apply_network_state(state)
	_check_own_seat(clean["o"])


## Someone else was quicker, or the seat was refused.
func _check_own_seat(seats: Array) -> void:
	var mine: int = buggy.local_seat()
	if mine < 0:
		return
	if seats[mine] != my_id() and (seats[mine] != 0 or mine == 0 or _asked <= 0.0):
		buggy.exit_vehicle(buggy.occupant(mine))


func _hear_ask(from: int, wish: String) -> void:
	# On the dedicated world the server seats people. This game only follows the state.
	if post.is_valid() and Net.using_dedicated:
		return
	if _runner != my_id():
		return
	var who := body(from)
	match wish:
		"sit":
			if who and buggy.seat_free(1) and buggy.seat_of(who) < 0 and (not buggy.locked or buggy.key_holder == from):
				buggy._take(who, 1, from)
		"leave":
			if who and buggy.seat_of(who) == 1:
				buggy.exit_vehicle(who)
		"lights", "lock", "radio":
			if who and buggy.seat_of(who) >= 0:
				buggy.work(wish, from)
		_ when wish.begins_with("tune"):
			if who and buggy.seat_of(who) >= 0:
				buggy.work(wish, from)
		_ when wish.begins_with("parts"):
			if who and can_refit(wish, int(buggy._seats[0].get("id", 0))) and who.global_position.distance_to(buggy.global_position) < CARE_REACH:
				buggy.wear(build_in(wish))
		"fuel":
			if who and who.global_position.distance_to(buggy.global_position) < CARE_REACH:
				buggy.add_fuel(Condition.CAN)
		"mend":
			if who and who.global_position.distance_to(buggy.global_position) < CARE_REACH:
				buggy.repair_vehicle(Condition.KIT)
		"tape":
			if who and who.global_position.distance_to(buggy.global_position) < CARE_REACH:
				buggy.tape_up()
		"wrench":
			if who and who.global_position.distance_to(buggy.global_position) < CARE_REACH:
				buggy.health = buggy.health_max
				if buggy.has_method("apply_tires_mask"):
					buggy.apply_tires_mask(0)
				if buggy.get("_stalled") == true and buggy.fuel > 0.0:
					buggy.engine = buggy.Engine_.ON
					buggy._stalled = false
		_:
			return
	_send_state()


# Following

func place(state: Dictionary) -> void:
	var now := _now()
	var sent: float = state["_at"] if state.has("_at") else now
	# The quickest message so far shows how far apart the two clocks are.
	_lag = minf(_lag + 0.0002, now - sent) if is_finite(_lag) else now - sent
	state["when"] = sent + _lag
	told_parts = int(state.get("m", 0))
	_buffer.append(state)
	while _buffer.size() > 30:
		_buffer.pop_front()


## The other game has said nothing but that it stands where it is.
func stands_still() -> bool:
	for state in _buffer:
		if state["l"].length_squared() > 0.0025 or state["p"].distance_squared_to(_buffer[0]["p"]) > 0.0001 or not state["q"].is_equal_approx(_buffer[0]["q"]):
			return false
	return _buffer.is_empty() or (_buffer[0]["p"] - buggy.frame).distance_squared_to(buggy.global_position) < 0.01


## The states wait in shared places, so the floating origin can move while they do.
## Moves the buggy to where it was a moment ago in the other game.
func carry(_delta: float) -> void:
	if _buffer.is_empty():
		return
	var now := _now() - DELAY
	while _buffer.size() >= 2 and _buffer[1]["when"] <= now:
		_buffer.pop_front()
	var a := _buffer[0]
	var b := _buffer[mini(1, _buffer.size() - 1)]
	var span: float = b["when"] - a["when"]
	var spot: Vector3
	var turn: Quaternion
	if span > 0.0001 and now >= a["when"]:
		var share := clampf((now - a["when"]) / span, 0.0, 1.0)
		# A curve through both speeds, so corners stay round at 15 messages a second.
		spot = _curve(a["p"], a["l"], b["p"], b["l"], span, share) if a["p"].distance_to(b["p"]) < JUMP else b["p"]
		turn = a["q"].slerp(b["q"], share)
		buggy.velocity = a["l"].lerp(b["l"], share)
	else:
		var ahead := clampf(now - a["when"], 0.0, GUESS_AHEAD)
		spot = a["p"] + a["l"] * ahead
		turn = a["q"]
		buggy.velocity = a["l"] if now - a["when"] < GUESS_AHEAD * 2.0 else Vector3.ZERO
	spot -= buggy.frame
	var before: Quaternion = buggy.global_basis.get_rotation_quaternion()
	buggy.yaw_rate = -(turn * before.inverse()).get_euler().dot(buggy.up_way()) / maxf(_delta, 0.001) if _delta > 0.0 else 0.0
	var far: bool = spot.distance_to(buggy.global_position) > JUMP
	buggy.global_transform = Transform3D(Basis(turn), spot)
	if far:
		buggy.settle()


static func _curve(p0: Vector3, v0: Vector3, p1: Vector3, v1: Vector3, span: float, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	# Around p0, because the world is too large to square positions in.
	return p0 + v0 * span * (t3 - 2.0 * t2 + t) + (p1 - p0) * (3.0 * t2 - 2.0 * t3) + v1 * span * (t3 - t2)


# Reading and writing states

static func pack(v: Vector3, grain: float) -> Array:
	return [snappedf(v.x, grain), snappedf(v.y, grain), snappedf(v.z, grain)]


static func pack_turn(basis: Basis) -> Array:
	var q := basis.orthonormalized().get_rotation_quaternion()
	return [snappedf(q.x, 0.00001), snappedf(q.y, 0.00001), snappedf(q.z, 0.00001), snappedf(q.w, 0.00001)]


## The state with proper types, or an empty dictionary when any part of it is not believable.
static func checked(state: Dictionary) -> Dictionary:
	if not _is_number(state.get("v"), 1e6) or int(state["v"]) != VERSION:
		return {}
	for part: Array in [["p", 3, 1e6], ["q", 4, 1.01], ["l", 3, 90.0], ["o", 2, MAX_ID]]:
		var list: Variant = state.get(part[0])
		if not list is Array or list.size() != part[1]:
			return {}
		for number: Variant in list:
			if not _is_number(number, part[2]):
				return {}
	for part: Array in [["st", -1.0, 1.0], ["th", 0.0, 1.0], ["r", 0.0, 9000.0], ["e", 0.0, 3.0], ["f", 0.0, FUEL_MAX], ["b", 0.0, 255.0], ["k", -MAX_ID, MAX_ID]]:
		var number: Variant = state.get(part[0])
		if not _is_number(number, MAX_ID) or number < part[1] or number > part[2]:
			return {}
	for extra: String in ["x", "w", "c", "t", "s"]:
		if state.has(extra) and (not _is_number(state[extra], 255.0) or state[extra] < 0):
			return {}
	if state.has("m") and (not _is_number(state["m"], Parts.MOST) or state["m"] < 0):
		return {}
	if not state.get("g") is String or not state["g"] in GEARS:
		return {}
	var q := Quaternion(state["q"][0], state["q"][1], state["q"][2], state["q"][3])
	if absf(q.length() - 1.0) > 0.02:
		return {}
	var seats := [int(state["o"][0]), int(state["o"][1])]
	if seats[0] != 0 and seats[0] == seats[1]:
		return {}
	var bits: Array[bool] = []
	for i in 8:
		bits.append(bool((int(state["b"]) >> i) & 1))
	var clean := {
		"p": _vector(state["p"]), "q": q.normalized(), "l": _vector(state["l"]),
		"st": float(state["st"]), "th": float(state["th"]), "g": state["g"], "r": float(state["r"]),
		"e": int(state["e"]), "f": float(state["f"]), "b": bits, "k": int(state["k"]), "o": seats,
	}
	if state.has("x"):
		clean["x"] = int(state["x"])
	# A look added by a later version is left out, not refused.
	if state.has("w") and int(state["w"]) < VARIANTS.size():
		clean["w"] = int(state["w"])
	# And so is a vehicle class.
	if state.has("c") and int(state["c"]) < Profiles.CLASSES.size():
		clean["c"] = int(state["c"])
	# Blown tyres, one bit each, and four more for the taped ones. Older games leave the field out.
	if state.has("t"):
		clean["t"] = int(state["t"]) & 255
	# The radio station. Older games leave it out, and one added later is left out here.
	if state.has("s") and Stations.known(int(state["s"])):
		clean["s"] = int(state["s"])
	# What is bolted on. Older games leave it out.
	if state.has("m"):
		clean["m"] = int(state["m"])
	if state.get("_at") is float:
		clean["_at"] = state["_at"]
	return clean


static func _vector(list: Array) -> Vector3:
	return Vector3(list[0], list[1], list[2])


static func _is_number(value: Variant, most: float) -> bool:
	return (value is int or value is float) and is_finite(value) and absf(value) <= most
