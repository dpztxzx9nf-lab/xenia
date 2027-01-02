extends RefCounted

## The jolt of a shot in the camera itself: the view widens for a moment and, over the
## shoulder, the lens is pushed straight back. Both run along the line of sight, so unlike the
## climb in orbit_camera.gd neither can move the aim. One damped spring drives them.
const RATE := TAU * 8.2
const DAMP := 0.76
static var PER_KICK := 28.0  # Degrees of view for each radian that the gun climbs.
const FOV_MOST := 2.6
const BACK_PER_DEGREE := 0.016  # Metres. Always well inside the camera's own clearance.
const REST := 0.0005
const STEP := 1.0 / 240.0

var _at := 0.0
var _speed := 0.0
# A struck spring swings out to 1 when it starts at this speed.
var _start := RATE * exp(DAMP * acos(DAMP) / sqrt(1.0 - DAMP * DAMP))


## `held` is how much of it is felt: 1 at the hip, less behind the sights.
func strike(climb: float, held: float) -> void:
	_speed += minf(climb * PER_KICK, FOV_MOST) * held * _start


## A heavier, shorter punch for a melee connect. Still along the line of sight, so the aim stays put.
func strike_impact(weight: float) -> void:
	strike(0.011 * clampf(weight, 0.35, 1.5), 1.0)


func advance(delta: float) -> void:
	if _at == 0.0 and _speed == 0.0:
		return
	# Small steps, so it settles the same at any tick rate.
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, STEP)
		_speed -= (_at * RATE + _speed * 2.0 * DAMP) * RATE * step
		_at += _speed * step
		left -= step
	if absf(_at) < REST and absf(_speed) < REST * RATE:
		clear()


func clear() -> void:
	_at = 0.0
	_speed = 0.0


## Degrees to add to a view this wide. A magnified one moves by the same share of itself.
func fov(wide: float) -> float:
	return clampf(_at, -FOV_MOST, FOV_MOST) * wide / 80.0


## Metres straight back from what is looked at.
func back() -> float:
	return clampf(_at, 0.0, FOV_MOST) * BACK_PER_DEGREE
