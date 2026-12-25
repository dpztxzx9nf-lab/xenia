extends RefCounted

## A person knocked off balance by a round: the whole body tips from the feet, away from where
## it came from, and is caught again. A few degrees, whatever hits it and however often.
const RATE := TAU * 2.6
const DAMP := 0.62
const BODY := 0.085  # Radians.
const HEAD := 0.125
const MOST := 0.16
const REST := 0.0005
const STEP := 1.0 / 120.0

var _lean := Vector2.ZERO  # Towards +X and +Z of the body that wears it.
var _speed := Vector2.ZERO
var _start := RATE * exp(DAMP * acos(DAMP) / sqrt(1.0 - DAMP * DAMP))


## `away` is where the hit pushes, in the body's own space.
func strike(away: Vector3, head: bool) -> void:
	var push := Vector2(away.x, away.z)
	if push.length_squared() < 0.0001:
		return
	_speed = (_speed + push.normalized() * (HEAD if head else BODY) * _start).limit_length(MOST * _start)


## False once it stands straight again and there is nothing to show.
func advance(delta: float) -> bool:
	if _lean == Vector2.ZERO and _speed == Vector2.ZERO:
		return false
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, STEP)
		_speed -= (_lean * RATE + _speed * 2.0 * DAMP) * RATE * step
		_lean += _speed * step
		left -= step
	if _lean.length() < REST and _speed.length() < REST * RATE:
		clear()
	return true


func clear() -> void:
	_lean = Vector2.ZERO
	_speed = Vector2.ZERO


func turn() -> Basis:
	var angle := minf(_lean.length(), MOST)
	if angle < 0.00001:
		return Basis.IDENTITY
	# Turning about this brings the head over towards the lean.
	return Basis(Vector3(_lean.y, 0.0, -_lean.x).normalized(), angle)
