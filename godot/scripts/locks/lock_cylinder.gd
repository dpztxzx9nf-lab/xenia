extends RefCounted
## One lock and the pick in it: no screen, no sound, only what happens. The pick stands at an angle,
## and somewhere there is an angle at which the pin in front of it gives way. The core turns as far as
## the pick is near to that. Past there it shakes, and a pick that is held in a shaking lock snaps.
## Each pin that is set stays set, and the next one wants another angle.

signal ticked(near: float)  # The pick went over something. 1 is right on the spot.
signal pin_set(left: int)
signal snapped
signal opened

const SWEEP := 90.0  # Degrees to either side of straight up.
const APART := 34.0  # At least this far from one pin's angle to the next one's.
const GRADES := 3  # 1 is a plain padlock, 2 a better one and 3 a safe.
const PINS: Array[int] = [1, 2, 4]
const TIGHT: Array[float] = [1.0, 0.78, 0.6]  # How wide the spot is, by grade,
const FADES: Array[float] = [1.0, 0.8, 0.62]  # and how far from it the core still gives a little.
const TICK := 5.0  # Degrees between two ticks.
const TURN_OF_ALL := 90.0  # Degrees the core has turned once it is open.

static var SPOT := 12.0  # Degrees to either side of the right angle, in a plain padlock.
static var GIVES := 48.0  # Degrees beyond that in which the core turns part of the way.
static var HEARD := 24.0  # Degrees from the spot at which the pick begins to click differently.
static var TURN_TIME := 0.38  # Seconds for one pin with the trigger held down.
static var PICK_LASTS := 1.0  # Seconds in a shaking lock until a new pick snaps.
const EASES := 0.55  # Of its strength that a pick gets back in a second without a load.
const FEEL_SPOT := 0.75  # How much wider the spot is for a master,
const FEEL_HEARD := 1.0  # from how much further it is heard,
const FEEL_LASTS := 1.6  # and how much longer a pick lasts.

var grade := 1
var feel := 0.0
var angle := 0.0
var turn := 0.0  # Of the pin at hand, from 0 to 1.
var strain := 0.0  # Of the pick. It snaps at 1.
var shaking := false
var done := 0  # Pins.
var is_open := false
var spots: Array[float] = []

var _from := 0.0  # The angle of the last tick.


func _init(hard := 1, skill := 0.0, dice: RandomNumberGenerator = null) -> void:
	grade = clampi(hard, 1, GRADES)
	feel = clampf(skill, 0.0, 1.0)
	var luck := dice if dice else RandomNumberGenerator.new()
	if dice == null:
		luck.randomize()
	var last := 0.0  # The pick begins straight up, and that is never right.
	for i in PINS[grade - 1]:
		var spot := last
		while absf(spot - last) < APART:
			spot = luck.randf_range(-SWEEP + 6.0, SWEEP - 6.0)
		spots.append(spot)
		last = spot


func pins() -> int:
	return spots.size()


func wide() -> float:
	return SPOT * TIGHT[grade - 1] * (1.0 + FEEL_SPOT * feel)


## Degrees from where the pick is to where it would be right. 0 within the spot.
func gap() -> float:
	return 0.0 if is_open else maxf(0.0, absf(angle - spots[done]) - wide())


## How near that is, for the ear and the hand: 0 is nowhere, 1 is right.
func near() -> float:
	return clampf(1.0 - gap() / (HEARD * (1.0 + FEEL_HEARD * feel)), 0.0, 1.0)


## How far the core would turn with the pick where it is.
func limit() -> float:
	var off := gap()
	return 1.0 if off <= 0.0 else 0.92 * pow(clampf(1.0 - off / (GIVES * FADES[grade - 1]), 0.0, 1.0), 1.4)


## Of the whole lock, in degrees, for whoever draws it.
func turned() -> float:
	return TURN_OF_ALL if is_open else TURN_OF_ALL * (done + turn) / pins()


## `by` is how far the pick is moved, in degrees, and `press` how hard the core is turned, 0 to 1.
func work(by: float, press: float, delta: float) -> void:
	if is_open:
		return
	# Under load the pick hardly moves, so nobody can sweep it through a turned lock.
	angle = clampf(angle + by * lerpf(1.0, 0.25, minf(press * 2.0, 1.0)), -SWEEP, SWEEP)
	if absf(angle - _from) >= TICK:
		_from = angle
		ticked.emit(near())
	var most := limit()
	shaking = false
	if press > 0.02:
		var want := minf(most, turn + delta * (0.35 + 0.65 * press) / TURN_TIME)
		turn = want if want >= turn else move_toward(turn, most, delta * 4.0)
		if most < 1.0 and turn >= most - 0.001:
			shaking = true
			strain += delta * (0.3 + 0.7 * press) / (PICK_LASTS * (1.0 + FEEL_LASTS * feel))
	else:
		turn = move_toward(turn, 0.0, delta * 5.0)
		strain = maxf(0.0, strain - EASES * delta)
	if turn >= 1.0:
		_set_pin()
	elif strain >= 1.0:
		_snap()


func _set_pin() -> void:
	done += 1
	turn = 0.0
	strain *= 0.4
	shaking = false
	is_open = done >= pins()
	pin_set.emit(pins() - done)
	if is_open:
		opened.emit()


## A new pick goes in straight, and one pin has dropped back. It wants the same angle as before.
func _snap() -> void:
	strain = 0.0
	turn = 0.0
	shaking = false
	angle = 0.0
	_from = 0.0
	done = maxi(0, done - 1)
	snapped.emit()
