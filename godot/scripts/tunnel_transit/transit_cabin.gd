extends RefCounted
## Somebody on their own feet inside a pod, whether it stands or drives. They walk up and down it, are
## stopped by its benches and walls, and sit down on any of the benches. All of it is in the space of
## the pod, so it is the same at rest and at full speed.
##
## tunnel_transit.gd ticks the one of this player and sends `pack()` along with their pose. The others
## and the server `read()` that, and put them at the same spot in the pod wherever it is by then.

enum Sit { NO, DOWN, SITS, UP }

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")

const FLOOR := 0.03
const BODY := 0.3  # From the middle of somebody to what they bump into.
const PACE := 2.2  # Metres a second: nobody strides through a cabin,
const BRISK := 3.4  # and this is as fast as it goes with the key for a sprint.
const GRIP := 15.0  # How quickly they get going and stop.
const TURNING := 11.0
const ELBOWS := 0.5  # Nearer than this to somebody else, both make way.
const SHOVE := 6.0
const WALL := 1.13  # From the middle to either side,
const END := 2.6  # and the furthest that anybody stands towards either end.
const BENCH := Vector2(0.71, 0.43)  # Where a bench begins, across the pod and along it, with the rail before it.
const BENCH_END := 2.25
const SEAT_IN := 0.6  # Somebody who sits has their feet this far from the middle.
const SEAT_ALONG: Array[float] = [0.98, 1.82]
const SEAT_TALL := 0.485
const STEP_UP_TO := 0.12  # So near to the bench they turn round and sit down.
const DOWN_TIME := 0.95
const UP_TIME := 0.75
const LOW := 0.44  # How much lower the eyes are.
const CLIPS := {Sit.DOWN: "Sitting_Enter", Sit.SITS: "Sitting_Idle_Loop", Sit.UP: "Sitting_Exit"}
const RATES := {Sit.DOWN: 1.29 / DOWN_TIME, Sit.SITS: 1.0, Sit.UP: 1.0 / UP_TIME}

var spot := Vector2.ZERO  # Across the pod and along it. Its +z is the end away from the hub.
var way := Vector2.ZERO  # How they move, in metres a second.
var yaw := 0.0  # Where the body faces, against the pod.
var sit := Sit.NO
var bench := -1  # The place that they sit on, or walk up to.
var age := 0.0  # Of `sit`.

var _from := Vector2.ZERO
var _from_yaw := 0.0


# The benches

static func benches() -> int:
	return 8


static func _side(k: int) -> float:
	return -1.0 if k < 4 else 1.0


static func _along(k: int) -> float:
	return SEAT_ALONG[k % 2] * (-1.0 if k % 4 < 2 else 1.0)


## Where the feet are of somebody who sits there, and the yaw of their body: they look across the pod.
static func seat_spot(k: int) -> Vector2:
	return Vector2(_side(k) * SEAT_IN, _along(k))


static func seat_yaw(k: int) -> float:
	return _side(k) * PI * 0.5


## What the crosshair has to be on to sit there: the seat and its back, in the space of the pod.
static func seat_box(k: int) -> AABB:
	return AABB(Vector3(_side(k) * 0.93 - 0.21, 0.36, _along(k) - 0.4), Vector3(0.42, 0.5, 0.8))


## Whether somebody who is at `at` and sits takes up this place.
static func is_on(k: int, at: Vector2) -> bool:
	return at.distance_to(seat_spot(k)) < 0.5


# Walking

static func place(at: Vector2) -> Vector3:
	return Vector3(at.x, FLOOR, at.y)


## The nearest spot to this one where there is room to stand.
static func room_at(at: Vector2) -> Vector2:
	at = Vector2(clampf(at.x, BODY - WALL, WALL - BODY), clampf(at.y, -END, END))
	for turn in 2:
		for side: float in [-1.0, 1.0]:
			for end: float in [-1.0, 1.0]:
				# In the quarter where all of it is positive.
				var own := Vector2(at.x * side, at.y * end)
				var near := Vector2(maxf(own.x, BENCH.x), clampf(own.y, BENCH.y, BENCH_END))
				var out := own - near
				if own.x < 0.0 or own.y < 0.0 or out.length_squared() >= BODY * BODY:
					continue
				if out.is_zero_approx():
					own.x = BENCH.x - BODY
				else:
					own = near + out.normalized() * BODY
				at = Vector2(own.x * side, own.y * end)
	return at


## One step. `wish` is where they want to go, against the pod, and up to 1 long. `others` are where the
## rest stand, whom they squeeze past.
func tick(delta: float, wish: Vector2, brisk: bool, others: Array[Vector2] = []) -> void:
	age += delta
	match sit:
		Sit.NO:
			var goal := wish * (BRISK if brisk else PACE)
			if bench >= 0:
				var before := seat_spot(bench)
				before.x = signf(before.x) * (BENCH.x - BODY)
				if wish.length() > 0.5 or age > 2.0:
					bench = -1
				elif spot.distance_to(before) < STEP_UP_TO:
					_change(Sit.DOWN)
					way = Vector2.ZERO
					return
				else:
					goal = (before - spot).normalized() * minf(PACE, spot.distance_to(before) * 8.0)
			way = way.move_toward(goal, GRIP * delta)
			var next := room_at(spot + way * delta)
			way = (next - spot) / delta
			spot = next
			for other in others:
				var off := spot - other
				if off.length() < ELBOWS:
					# Right on top of each other, everybody goes to their own right.
					off = off if off.length() > 0.02 else Vector2.RIGHT.rotated(-yaw) * 0.02
					spot = room_at(spot + off.normalized() * (ELBOWS - off.length()) * minf(SHOVE * delta, 1.0))
			if way.length() > 0.35:
				yaw = lerp_angle(yaw, atan2(-way.x, -way.y), 1.0 - exp(-TURNING * delta))
		Sit.DOWN:
			# They turn round on the first steps of it.
			var share := smoothstep(0.0, 0.5, age / DOWN_TIME)
			spot = _from.lerp(seat_spot(bench), share)
			yaw = lerp_angle(_from_yaw, seat_yaw(bench), share)
			if age >= DOWN_TIME:
				_change(Sit.SITS)
		Sit.SITS:
			if wish.length() > 0.5:
				rise()
		Sit.UP:
			spot = _from.lerp(Vector2(signf(_from.x) * (BENCH.x - BODY - 0.01), _from.y), smoothstep(0.35, 1.0, age / UP_TIME))
			if age >= UP_TIME:
				bench = -1
				spot = room_at(spot)
				_change(Sit.NO)


## Go and sit there.
func take(k: int) -> void:
	if sit == Sit.NO:
		bench = k
		age = 0.0


func rise() -> void:
	if sit == Sit.SITS or sit == Sit.DOWN and age > DOWN_TIME * 0.6:
		_change(Sit.UP)
	elif sit == Sit.NO:
		bench = -1


func _change(to: Sit) -> void:
	sit = to
	age = 0.0
	_from = spot
	_from_yaw = yaw


## How far down they are, from 0 on their feet to 1 on the bench.
func lowered() -> float:
	match sit:
		Sit.DOWN:
			return smoothstep(0.2, 0.85, age / DOWN_TIME)
		Sit.SITS:
			return 1.0
		Sit.UP:
			return 1.0 - smoothstep(0.25, 0.9, age / UP_TIME)
	return 0.0


# For the others

func pack() -> Array:
	return [snappedf(spot.x, 0.01), snappedf(spot.y, 0.01), snappedf(wrapf(yaw, -PI, PI), 0.01), sit]


## {spot, yaw, sit} from what another game sent, or nothing.
static func read(row: Variant) -> Dictionary:
	if not row is Array or row.size() != 4 or not row.all(func(each: Variant) -> bool: return (each is float or each is int) and is_finite(float(each))):
		return {}
	var down := int(row[3])
	if not down in Sit.values():
		return {}
	var at := Vector2(clampf(float(row[0]), -WALL, WALL), clampf(float(row[1]), -END, END))
	return {"spot": at if down != Sit.NO else room_at(at), "yaw": wrapf(float(row[2]), -PI, PI), "sit": down}


## The same between two of them, and how they move from the one to the other in `span` seconds.
static func between(a: Variant, b: Variant, share: float, span: float) -> Dictionary:
	var to := read(b)
	if to.is_empty():
		return {}
	var from := read(a)
	to["way"] = Vector2.ZERO
	if from.is_empty():
		return to
	if span > 0.0001:
		to["way"] = (to["spot"] - from["spot"]) / span
	to["spot"] = (from["spot"] as Vector2).lerp(to["spot"], share)
	to["yaw"] = lerp_angle(from["yaw"], to["yaw"], share)
	return to


## Show a body the way that it sits, or on its feet again.
static func pose(human: Node3D, how: int) -> void:
	human.pose_clip = CLIPS.get(how, "")
	human.pose_once = how == Sit.DOWN or how == Sit.UP
	human.pose_clip_rate = RATES.get(how, 1.0)
