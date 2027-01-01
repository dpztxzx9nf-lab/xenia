extends RefCounted
## One helicopter in an online world. Exactly one game flies it, see heli_desk.gd for whose, and tells
## the others where it is; they follow it a moment behind, with their friends in its seats. This asks for
## the seat that the local player took and gives it up again when somebody was quicker.
## A server from before this says nothing of helicopters. Then it stays this player's own.

const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Vehicles := preload("res://scripts/vehicles/vehicle_sync.gd")

const OP := "ow_heli"
## Bits of "e".
const ENGINE := 1
const LIGHT := 2
const DOWN := 4  # It stands on something.
const ROPE := 8
const REST := 16  # Switched off, and nobody in it.

const RATE := 15.0
const IDLE_RATE := 2.0
const DELAY := 0.14
const GUESS_AHEAD := 0.3
const JUMP := 60.0
const ASK_TIME := 2.0  # Seconds in which a seat that was asked for may still be given to somebody else.
const CARE_EVERY := 0.4
const NUMBER_WAIT := 8.0  # Seconds on the ground before a crate without one is this game's alone.
const KNOCK := 5.0  # m/s lost between two messages: it hit something.

var craft: Node3D
var tell: Callable = _send
var frame_of: Callable  # How far the scene is from the shared world.
var body_of: Callable  # Player id -> their node here, or null.
var my_id: Callable = func() -> int: return Net.local_id
var clock: Callable = func() -> float: return Time.get_ticks_msec() * 0.001
var online: Callable = func() -> bool: return Net.using_dedicated and Net.connected

var shared := false
var following := false
var seats: Array = [0, 0, 0, 0]
var by := 0
var silent := 0.0  # Seconds since the last word of it.

var _mine := -1
var _asked := 0.0
var _heard := -1
var _wait := 0.0
var _care_wait := 0.0
var _told := [100.0, 100.0]  # Fuel and engine, as last heard or sent on.
var _due := [0.0, 0.0]  # What was filled in and mended here since, and not sent yet.
var _hurt := 0.0  # What it took here, not sent yet.
var _rope_wait := 0.0
var _flags := -1
var _buffer: Array[Dictionary] = []
var _lag := INF
var _falling: Array = []  # Crates of this game that the server has not numbered yet.


## Every physics step, before it flies. True when another game flies it.
func step(delta: float) -> bool:
	if not shared:
		return false
	if not online.call():
		stop()
		return false
	_asked = maxf(0.0, _asked - delta)
	_rope_wait = maxf(0.0, _rope_wait - delta)
	silent += delta
	_watch_seat()
	_seat_friends()
	if following:
		_watch_care(delta)
		_carry()
		return true
	_wait -= delta
	if _wait <= 0.0:
		_say()
	return false


## The online world has gone. What is here stays this player's own.
func stop() -> void:
	shared = false
	following = false
	seats = [0, 0, 0, 0]
	by = 0
	_mine = -1
	_heard = -1
	_flags = -1
	_buffer.clear()
	craft.cabin.part_from_friends()


func _send(words: Dictionary) -> void:
	Net.send(words)


func ask(what: String) -> void:
	_rope_wait = 1.0
	tell.call({"op": OP, "id": craft.id, "do": what, "sure": true})


# What this game does

func crate_dropped(crate: Node3D) -> void:
	_falling = _falling.filter(func(old: Variant) -> bool: return is_instance_valid(old) and old.number == 0 and old.told > 0.0)
	_falling.append(crate)
	crate.told = NUMBER_WAIT
	tell.call({"op": OP, "id": craft.id, "do": "drop", "p": Vehicles.pack(crate.global_position + frame_of.call(), 0.01), "rows": crate.finds(crate.pack), "sure": true})


func crate_landed(number: int, at: Vector3) -> void:
	tell.call({"op": OP, "id": craft.id, "do": "landed", "crate": number, "p": Vehicles.pack(at + frame_of.call(), 0.01), "sure": true})


func _hear_crate(data: Dictionary) -> void:
	if data.get("own") == true:
		for crate: Variant in _falling:
			if is_instance_valid(crate) and crate.number == 0 and crate.told > 0.0:
				crate.number = int(data["crate"])
				return
	elif data.get("p") is Array and data["p"].size() == 3 and data["p"].all(func(value: Variant) -> bool: return Vehicles._is_number(value, 1e6)):
		craft.cargo.show_drop(Vehicles._vector(data["p"]) - frame_of.call())


func _watch_seat() -> void:
	var seat: int = craft.cabin.local_place()
	if seat == _mine:
		return
	_mine = seat
	if seat >= 0:
		_asked = ASK_TIME
		tell.call({"op": OP, "id": craft.id, "do": "sit", "s": seat, "sure": true})
	else:
		tell.call({"op": OP, "id": craft.id, "do": "leave", "sure": true})
	_settle_role()


func _settle_role() -> void:
	var me: int = my_id.call()
	var was := following
	following = not (_mine == 0 or by == me or by == 0 and _mine > 0)
	if was == following:
		return
	_buffer.clear()
	_lag = INF
	_flags = -1
	_wait = 0.0
	_due = [0.0, 0.0]
	_hurt = 0.0
	if following:
		# The next word of it says what it has, and nothing here counts as added until then.
		_told = [craft.fuel, craft.health]
		return
	craft.take_over()


func _say() -> void:
	var me: int = my_id.call()
	if by != me:
		return  # The seat has been asked for, and until it is given nobody would listen.
	var rests: bool = craft.parked()
	var flags: int = int(craft.engine_on) * ENGINE | int(craft.searchlight_on) * LIGHT | int(craft.grounded) * DOWN | int(craft.rope.deployed) * ROPE | int(rests) * REST
	_wait = maxf(0.0, _wait + 1.0 / (RATE if craft.rpm > 0.0 and not rests else IDLE_RATE))
	tell.call({
		"op": OP, "id": craft.id, "do": "fly",
		"p": Vehicles.pack(craft.global_position + frame_of.call(), 0.001), "q": Vehicles.pack_turn(craft.global_basis), "l": Vehicles.pack(craft.velocity.limit_length(70.0), 0.01),
		"r": snappedf(clampf(craft.rpm, 0.0, 1.0), 0.001), "c": snappedf(clampf(craft.collective, 0.0, 1.0), 0.001),
		"f": snappedf(maxf(craft.fuel, 0.0), 0.01), "h": snappedf(maxf(craft.health, 0.0), 0.1), "e": flags, "sure": flags != _flags,
	})
	_flags = flags


## Shots and blasts at one that another game looks after.
func struck(amount: float) -> void:
	_hurt += clampf(amount, 0.0, Condition.HIT_MOST)


## Every word of it says anew how full and how whole it is, so what was added here is put aside before.
func _note_care() -> void:
	_due[0] += maxf(0.0, craft.fuel - _told[0])
	_due[1] += maxf(0.0, craft.health - _told[1])
	_told = [craft.fuel, craft.health]


## Filling, mending and hurting one that another game looks after. It goes there as what was added.
func _watch_care(delta: float) -> void:
	_care_wait -= delta
	if _care_wait > 0.0:
		return
	_care_wait = CARE_EVERY
	_note_care()
	if _due[0] > 0.05 or _due[1] > 0.05:
		tell.call({"op": OP, "id": craft.id, "do": "care", "f": snappedf(_due[0], 0.01), "h": snappedf(_due[1], 0.01), "sure": true})
		_due = [0.0, 0.0]
	if _hurt > 0.05:
		tell.call({"op": OP, "id": craft.id, "do": "hit", "h": snappedf(minf(_hurt, 200.0), 0.01), "sure": true})
		_hurt = 0.0


# What the server says

func hear(data: Dictionary) -> void:
	if data.get("ask") is String:
		_do_for_another(data)
		return
	if Vehicles._is_number(data.get("crate"), Vehicles.MAX_ID):
		_hear_crate(data)
		return
	if not _is_row(data):
		return
	var fresh: bool = data.get("new") == true
	if fresh:
		_heard = -1
		_mine = -1
	# A refusal and a correction repeat what may be known already.
	elif int(data["n"]) <= _heard and data.get("no") != true and data.get("back") != true:
		return
	_heard = maxi(_heard, int(data["n"]))
	if not shared:
		shared = true
		craft.speed_limit = craft.TOP_SPEED
	silent = 0.0
	seats = [int(data["o"][0]), int(data["o"][1]), int(data["o"][2]), int(data["o"][3])]
	by = int(data["by"])
	if fresh and craft.cabin.local_place() >= 0:
		# The connection was lost in the air and is back.
		_mine = craft.cabin.local_place()
		_asked = ASK_TIME
		tell.call({"op": OP, "id": craft.id, "do": "sit", "s": _mine, "again": true, "sure": true})
	elif data.get("no") == true or _asked <= 0.0 or _mine >= 0 and seats[_mine] != 0:
		_check_seat(data.get("no") == true)
	if _mine >= 0 and seats[_mine] == my_id.call():
		_asked = 0.0
	_settle_role()
	if following:
		_take_in(data)
	elif data.get("back") == true:
		craft.move_to(Vehicles._vector(data["p"]) - frame_of.call())


## The server has the last word about who sits where.
func _check_seat(refused: bool) -> void:
	var me: int = my_id.call()
	if _mine < 0 or seats[_mine] == me:
		return
	var other := seats.find(me)
	_mine = other
	craft.cabin.put_in(other)
	if refused and other < 0 and craft.hud:
		craft.hud.note("SOMEBODY WAS QUICKER")


func _do_for_another(data: Dictionary) -> void:
	if following:
		return
	match data["ask"]:
		"rope":
			craft.rope.deploy()
		"stow":
			craft.rope.stow()
		"care":
			if Vehicles._is_number(data.get("f"), 200.0) and Vehicles._is_number(data.get("h"), 200.0):
				craft.add_fuel(maxf(0.0, data["f"]))
				craft.repair_vehicle(maxf(0.0, data["h"]))
		"hit":
			if Vehicles._is_number(data.get("h"), 200.0):
				var left := maxf(0.0, data["h"])
				while left > 0.0:  # No single knock takes more than so much.
					craft.apply_vehicle_damage(minf(left, Condition.HIT_MOST))
					left -= Condition.HIT_MOST


func _take_in(data: Dictionary) -> void:
	var now: float = clock.call()
	var sent: float = float(data["at"]) * 0.001
	# The quickest message so far shows how far apart the two clocks are.
	_lag = minf(_lag + 0.0002, now - sent) if is_finite(_lag) else now - sent
	var flags := int(data["e"])
	var state := {"when": sent + _lag, "p": Vehicles._vector(data["p"]), "q": Quaternion(data["q"][0], data["q"][1], data["q"][2], data["q"][3]).normalized(), "l": Vehicles._vector(data["l"]), "r": float(data["r"]), "c": float(data["c"]), "e": flags}
	if _buffer and _buffer[-1]["l"].distance_to(state["l"]) > KNOCK and state["when"] - _buffer[-1]["when"] < 0.3 and flags & REST == 0:
		craft.knocked_about(DELAY)
	_buffer.append(state)
	while _buffer.size() > 30:
		_buffer.pop_front()
	_note_care()
	craft.fuel = clampf(float(data["f"]) + _due[0], 0.0, craft.fuel_max)
	craft.health = clampf(float(data["h"]) + _due[1], 0.0, craft.health_max)
	_told = [craft.fuel, craft.health]
	# Asked for here, it may hang for a moment before the pilot's game agrees, or does not.
	if _rope_wait <= 0.0 and craft.rope.deployed != (flags & ROPE != 0):
		craft.rope.follow(flags & ROPE != 0)
	if flags == _flags:
		return
	_flags = flags
	craft.engine_on = flags & ENGINE != 0
	craft.show_light(flags & LIGHT != 0)


## Where it was a moment ago in the other game.
func _carry() -> void:
	if _buffer.is_empty():
		return
	var now: float = clock.call() - DELAY
	while _buffer.size() >= 2 and _buffer[1]["when"] <= now:
		_buffer.pop_front()
	var a := _buffer[0]
	var b := _buffer[mini(1, _buffer.size() - 1)]
	var span: float = b["when"] - a["when"]
	var frame: Vector3 = frame_of.call()
	if a["e"] & REST != 0 and (span <= 0.0001 or a["p"].is_equal_approx(b["p"])):
		# It stands where it is. The ground here says how high that is.
		if _buffer.size() == 1:
			_buffer.clear()
		craft.stand_at(Transform3D(Basis(a["q"]), a["p"] - frame))
		return
	var spot: Vector3 = a["p"]
	var turn: Quaternion = a["q"]
	var share := 0.0
	if span > 0.0001 and now >= a["when"]:
		share = clampf((now - a["when"]) / span, 0.0, 1.0)
		spot = Vehicles._curve(a["p"], a["l"], b["p"], b["l"], span, share) if span < 1.0 and a["p"].distance_to(b["p"]) < JUMP else a["p"].lerp(b["p"], share)
		turn = a["q"].slerp(b["q"], share)
	elif now > a["when"]:
		spot += a["l"] * minf(now - a["when"], GUESS_AHEAD)
	craft.fly_along(Transform3D(Basis(turn), spot - frame), a["l"].lerp(b["l"], share), lerpf(a["r"], b["r"], share), lerpf(a["c"], b["c"], share), a["e"] & DOWN != 0)


func _seat_friends() -> void:
	var me: int = my_id.call()
	for seat in seats.size():
		var who: int = seats[seat]
		var body: Variant = body_of.call(who) if who != 0 and who != me else null
		craft.cabin.seat_friend(seat, body if is_instance_valid(body) else null)


static func _is_row(data: Dictionary) -> bool:
	var seated: Variant = data.get("o")
	if seated is not Array or seated.size() != 4 or not seated.all(func(value: Variant) -> bool: return Vehicles._is_number(value, Vehicles.MAX_ID)):
		return false
	for part: Array in [["p", 3, 1e6], ["q", 4, 1.01], ["l", 3, 100.0]]:
		var list: Variant = data.get(part[0])
		if list is not Array or list.size() != part[1] or not list.all(func(value: Variant) -> bool: return Vehicles._is_number(value, part[2])):
			return false
	for key: String in ["by", "n", "at", "r", "c", "f", "h", "e"]:
		if not Vehicles._is_number(data.get(key), Vehicles.MAX_ID):
			return false
	return absf(Quaternion(data["q"][0], data["q"][1], data["q"][2], data["q"][3]).length() - 1.0) < 0.02
