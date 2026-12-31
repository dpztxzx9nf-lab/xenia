extends RefCounted
## What a holdout asks for besides holding out, in two places at once. In the second wave its
## generator runs down, and somebody has to carry a power cell over from the battery rack while the
## others keep the infected off. In the third its breakers trip: one is on the rack, one on the
## generator, and both have to be up together. Two people just throw them. Alone the far one stays
## up long enough to run back.
##
## Whoever runs the holdout keeps one of these for it, and everybody else a copy made by read().
## Places are in world metres. People are id -> [where, whether they stand].

const Sites := preload("res://scripts/poi_holdouts/holdout_sites.gd")

enum Kind { NONE, CELL, BREAKERS }
enum Cell { RACKED, CARRIED, LYING, FITTED }

const OF_WAVE := {2: Kind.CELL, 3: Kind.BREAKERS}
const REACH := 3.0
const LEAVE_RANGE := 52.0  # Whoever is further from the generator has left the holdout.
const STAYS_UP := 5.0  # Seconds that a breaker holds before it trips again,
const ALONE := 18.0  # and with nobody else there to throw the other one.
const GIVES_UP := 200.0  # Then the generator gets by without. A holdout never gets stuck on this.
const LATE_EVERY := 11.0  # While it is not done, more of them come, one at a time,
const LATE_MOST := 5  # up to this many.

var site := 0
var kind := Kind.NONE
var done := false
var cell := Cell.RACKED
var cell_at := Vector3.ZERO  # Where it lies.
var carrier := 0
var far_left := 0.0  # Seconds that the breaker on the rack is still up,
var near_left := 0.0  # and the one on the generator.
var age := 0.0
var late := 0
var _late_wait := LATE_EVERY


static func for_wave(i: int, wave: int) -> RefCounted:
	var made := new()
	made.site = i
	made.kind = OF_WAVE.get(wave, Kind.NONE)
	made.done = made.kind == Kind.NONE
	return made


func open() -> bool:
	return not done


## Somebody at `spot` does something: "take" or "drop" the cell, "fit" it, or throw the "far" or the
## "near" breaker. True if that worked. `alone` is whether nobody else is there to help.
func act(what: String, who: int, spot: Vector3, alone: bool, slack := 0.0) -> bool:
	if done:
		return false
	match [kind, what]:
		[Kind.CELL, "take"]:
			var at := Sites.rack_of(site) if cell == Cell.RACKED else cell_at
			if cell not in [Cell.RACKED, Cell.LYING] or not _near(spot, at, slack):
				return false
			cell = Cell.CARRIED
			carrier = who
			cell_at = at
		[Kind.CELL, "drop"]:
			if cell != Cell.CARRIED or carrier != who:
				return false
			_put_down(spot)
		[Kind.CELL, "fit"]:
			if cell != Cell.CARRIED or carrier != who or not _near(spot, Sites.stand_of(site), slack):
				return false
			cell = Cell.FITTED
			carrier = 0
			done = true
		[Kind.BREAKERS, "far"]:
			if not _near(spot, Sites.rack_of(site), slack):
				return false
			far_left = ALONE if alone else STAYS_UP
		[Kind.BREAKERS, "near"]:
			if not _near(spot, Sites.stand_of(site), slack):
				return false
			near_left = ALONE if alone else STAYS_UP
		_:
			return false
	if kind == Kind.BREAKERS and far_left > 0.0 and near_left > 0.0:
		done = true
	return true


## True if there is news for everybody.
func tick(delta: float, people: Dictionary) -> bool:
	if done:
		return false
	age += delta
	var before := [cell, far_left > 0.0, near_left > 0.0, done]
	far_left = maxf(far_left - delta, 0.0)
	near_left = maxf(near_left - delta, 0.0)
	if cell == Cell.CARRIED:
		var who: Array = people.get(carrier, [])
		if who.is_empty() or Vector2(who[0].x - Sites.stand_of(site).x, who[0].z - Sites.stand_of(site).z).length() > LEAVE_RANGE:
			# It stays behind, where the others can get at it.
			_put_down(cell_at)
		else:
			cell_at = who[0]
			if not who[1]:
				_put_down(who[0])
	if age > GIVES_UP:
		done = true
		if cell == Cell.CARRIED:
			carrier = 0
			cell = Cell.LYING
	return before != [cell, far_left > 0.0, near_left > 0.0, done]


## Whether one more should come, while the wave itself is over and this is not.
func one_more(delta: float) -> bool:
	if done or late >= LATE_MOST:
		return false
	_late_wait -= delta
	if _late_wait > 0.0:
		return false
	_late_wait = LATE_EVERY
	late += 1
	return true


func _put_down(at: Vector3) -> void:
	cell = Cell.LYING
	carrier = 0
	cell_at = at


static func _near(spot: Vector3, at: Vector3, slack: float) -> bool:
	return Vector2(spot.x - at.x, spot.z - at.z).length() <= REACH + slack and absf(spot.y - at.y) < 4.0


func pack() -> Array:
	return [site, kind, int(done), cell, WorldNet.pack_vec3(cell_at), carrier, snappedf(far_left, 0.1), snappedf(near_left, 0.1), roundi(age), late]


## A copy of what somebody else keeps, or null if it makes no sense.
static func read(told: Variant) -> RefCounted:
	if told is not Array or (told as Array).size() != 10 or told[4] is not Array or (told[4] as Array).size() != 3 or not (told[4] as Array).all(ClanPass.number):
		return null
	if not (told as Array).slice(0, 4).all(ClanPass.number) or not (told as Array).slice(5).all(ClanPass.number):
		return null
	if int(told[0]) < 0 or int(told[0]) >= Sites.count():
		return null
	var made := new()
	made.site = int(told[0])
	made.kind = clampi(int(told[1]), 0, Kind.BREAKERS)
	made.done = int(told[2]) == 1
	made.cell = clampi(int(told[3]), 0, Cell.FITTED)
	made.cell_at = WorldNet.vec3(told[4])
	made.carrier = int(told[5])
	made.far_left = clampf(float(told[6]), 0.0, ALONE)
	made.near_left = clampf(float(told[7]), 0.0, ALONE)
	made.age = clampf(float(told[8]), 0.0, GIVES_UP)
	made.late = clampi(int(told[9]), 0, LATE_MOST)
	return made
