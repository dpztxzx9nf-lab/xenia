extends RefCounted
## Whether a zombie stays on its feet. A standing body is a weight on top of a pole: a hit sets that
## weight going, the ankles hold it as long as it stays over the feet, a step brings the feet back
## under it, and when no step gets there in time it goes down. Nothing here is drawn or random, so a
## server without bodies works out the same as everybody else. zombie.gd says what hits it, and what
## it does about a fall.

## Metres a second that one point of damage sends the weight off with.
static var PUSH := 0.46
## How far the weight may get ahead of the feet before it goes down, in metres.
static var FALLS_AT := 0.72
const TIPS := 3.1  # How fast a pole as long as a person goes over: the root of gravity over its length.
const FEET := 0.11  # Metres that the weight can be off and the ankles still hold it.
const STEP_TIME := 0.24
const STEP_MOST := 0.52  # The longest step it can throw out behind itself.
const MISSES := 0.88  # It is dead, and never quite puts a foot where it should.
const REST := 0.010
const MOST := 6.0
const TICK := 1.0 / 60.0

## How hard it is to shift, 1 for most of them.
var firm := 1.0
## Its weight, as seen from its feet, and how fast that is going. Both along the ground.
var off := Vector3.ZERO
var speed := Vector3.ZERO
## Steps it has taken since it last stood still.
var steps := 0
var fallen := false
var _step := Vector3.ZERO  # Where the foot is going,
var _left := 0.0  # and for how much longer.


func is_still() -> bool:
	return _left <= 0.0 and off == Vector3.ZERO and speed == Vector3.ZERO


## Catching itself right now: it goes where its feet must, not where it wants to.
func reels() -> bool:
	return _left > 0.0


## How fast that step takes the body along.
func step_speed() -> Vector3:
	return _step / STEP_TIME if _left > 0.0 else Vector3.ZERO


## How far it is from going down, from 0 for steady to 1.
func strain() -> float:
	return clampf(_ahead().length() / FALLS_AT, 0.0, 1.0)


## Something sends it off this fast.
func push(by: Vector3) -> void:
	if by.is_finite():
		speed = (speed + by / firm).limit_length(MOST)


func clear() -> void:
	off = Vector3.ZERO
	speed = Vector3.ZERO
	_left = 0.0
	steps = 0
	fallen = false


# Where a foot would have to be for it to come to rest there.
func _ahead() -> Vector3:
	return off + speed / TIPS


## Returns true in the moment in which it can no longer be saved.
func tick(delta: float) -> bool:
	if is_still() or fallen:
		return false
	while delta > 0.0001:
		var part := minf(delta, TICK)
		delta -= part
		var ahead := _ahead()
		if ahead.length() > FALLS_AT:
			fallen = true
			_left = 0.0
			return true
		# The ankles press back, as far as the soles reach.
		var held := (ahead * 1.7).limit_length(FEET)
		speed += (off - held) * TIPS * TIPS * part
		speed *= exp(-1.1 * part)
		off += speed * part
		if _left > 0.0:
			_left -= part
			if _left <= 0.0:
				off -= _step
		elif _ahead().length() > FEET:
			_step = (_ahead() * 1.25).limit_length(STEP_MOST) * MISSES
			_left = STEP_TIME
			steps += 1
		elif off.length() < REST and speed.length() < REST * TIPS:
			clear()
	return false
