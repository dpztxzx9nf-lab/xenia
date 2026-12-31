extends RefCounted
## What lies about that the dead would eat: a deer, a raider, or whatever a player left behind.
## Whoever kills or loses somebody lays it here, and zombie_wits.gd smells it. Each one that
## feeds takes from it, so it lasts as long as there is something left and somebody has not
## carried it off. It is all shared state in one game; nothing here is sent to others.
##
## Places are in the scene, and `shift` moves them along with the floating origin.

const SMELLS := 22.0  # Metres, on a dry day.
const ROUND := 0.92  # How far from the middle they kneel.
const SEATS := 5
const MOST := 24
const DEER := 220.0  # Seconds for one mouth.
const PERSON := 130.0
const LEAVINGS := 75.0


class Meal:
	var at := Vector3.ZERO
	var left := 0.0
	var body: Node3D
	var had_body := false
	var ends: Callable  # Of a long body: gives its head and its feet, and they kneel along its sides.
	var seats: Array[int] = []  # Instance ids of those around it, or 0.

	func place() -> Vector3:
		if not (had_body and is_instance_valid(body)):
			return at
		var middle := body.global_position
		if ends.is_valid():
			var both: Array = ends.call()
			var half: Vector3 = (both[0] + both[1]) * 0.5
			middle = Vector3(half.x, middle.y, half.z)
		return middle

	## Half of it, from the feet to the head, or zero for something round.
	func along() -> Vector3:
		if not (had_body and is_instance_valid(body) and ends.is_valid()):
			return Vector3.ZERO
		var both: Array = ends.call()
		return ((both[0] - both[1]) as Vector3).slide(Vector3.UP) * 0.5

	func gone() -> bool:
		return left <= 0.0 or had_body and (not is_instance_valid(body) or body.is_queued_for_deletion())

	func free_seat(id: int) -> int:
		var own := seats.find(id)
		if own >= 0:
			return own
		for i in seats.size():
			if seats[i] == 0 or not is_instance_id_valid(seats[i]):
				return i
		return -1


static var _all: Array[Meal] = []


static func reset() -> void:
	_all.clear()


static func shift(by: Vector3) -> void:
	for meal in _all:
		meal.at += by


static func lay(at: Vector3, left: float, body: Node3D = null, ends := Callable()) -> Meal:
	var meal := Meal.new()
	meal.at = at
	meal.left = left
	meal.body = body
	meal.had_body = body != null
	meal.ends = ends
	meal.seats.resize(4 if ends.is_valid() else SEATS)
	meal.seats.fill(0)
	_clear_away()
	if _all.size() >= MOST:
		_all.pop_front()
	_all.append(meal)
	return meal


## The nearest that this one can smell and still get to, or null.
static func smelt(who: Node3D) -> Meal:
	if _all.is_empty():
		return null
	_clear_away()
	var best: Meal = null
	var least := SMELLS * WorldStimuli.step_scale()
	for meal in _all:
		var gap := who.global_position.distance_to(meal.place())
		if gap < least and absf(who.global_position.y - meal.place().y) < 3.0 and meal.free_seat(who.get_instance_id()) >= 0:
			best = meal
			least = gap
	return best


## Take the place nearest to where it comes from. Returns where that is.
static func sit(who: Node3D, meal: Meal) -> int:
	var id := who.get_instance_id()
	leave(who, meal)
	var best := -1
	var least := INF
	for seat in meal.seats.size():
		var gap := who.global_position.distance_to(seat_at(meal, seat))
		if gap < least and (meal.seats[seat] == 0 or not is_instance_id_valid(meal.seats[seat])):
			best = seat
			least = gap
	if best >= 0:
		meal.seats[best] = id
	return best


static func seat_at(meal: Meal, seat: int) -> Vector3:
	var along := meal.along()
	if along == Vector3.ZERO:
		return meal.place() + Vector3.BACK.rotated(Vector3.UP, TAU * seat / SEATS) * ROUND
	return faces(meal, seat) + along.normalized().cross(Vector3.UP) * (ROUND if seat < 2 else -ROUND)


## What the one on this place has before it.
static func faces(meal: Meal, seat: int) -> Vector3:
	return meal.place() + meal.along() * (0.45 if seat % 2 == 0 else -0.45)


static func leave(who: Node3D, meal: Meal) -> void:
	var seat := meal.seats.find(who.get_instance_id())
	if seat >= 0:
		meal.seats[seat] = 0


static func _clear_away() -> void:
	_all = _all.filter(func(meal: Meal) -> bool: return not meal.gone())
