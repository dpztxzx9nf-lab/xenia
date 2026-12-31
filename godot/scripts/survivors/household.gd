extends RefCounted
## What becomes of those who live at a base, for as long as its owner plays: they eat out of the
## pantry, heal, mend what is worn, and are hurt when infected get in where they hide. Only the
## owner's game reckons this. All the others see it in the row of the base, where one of them is
## [who, when they came, how well fed, health], both in percent, and no health is lying on the ground.
##
## At night they hide in the bunkhouse, or in the home before there is one. As long as that stands
## nobody gets at them. Broken open, it is what the infected go for until somebody stops them, see
## `marks` in player_base_compound.gd. Nobody is lost while the owner is somewhere else.

const People := preload("res://scripts/survivors/survivor_people.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")
const Trade := People.Trade

enum { WHO, SINCE, FED, HEALTH }

const DAY := 2880.0  # Seconds in which a full stomach is empty.
const EATS := 50.0  # Percent at which they look into the pantry.
const LEAVES := -30.0  # Unfed for so long that they go and look elsewhere: 14 minutes past empty.
const LOOKS := 20.0  # Seconds from one look into the pantry to the next.
const OUT_OF_SIGHT := 90.0  # Metres. Nobody goes while the owner watches.
const HEALS := 0.12  # Percent a second. Twice that with a medic.
const BLEEDS := 75.0  # As for those on the way, see walker.gd.
const HELPED := 45.0
const HARM := 0.45  # Of a blow meant for a machine.
const MENDS := 5.0  # Percent of one part, by each mechanic,
const MENDS_EVERY := 20.0  # so often in seconds.
const THINK := 1.0
const SAVES := 60.0
const TELLS := 5.0  # Percent. Smaller steps are not worth a message to everybody.
const NAGS := 600.0

var base: Object
var down: Dictionary[int, float] = {}  # Who lies there -> seconds left.
var _think := 0.0
var _look := 0.0
var _mend := 0.0
var _save := SAVES
var _nag := 0.0


func _init(home: Node3D) -> void:
	base = home


static func clean(raw: Array) -> Array:
	return [int(raw[WHO]), maxi(0, int(raw[SINCE])), _part(raw, FED, LEAVES), _part(raw, HEALTH, 0.0)]


## A row from before they ate has neither.
static func _part(raw: Array, i: int, least: float) -> float:
	return clampf(float(raw[i]), least, 100.0) if raw.size() > i and typeof(raw[i]) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw[i])) else 100.0


static func able(row: Array) -> bool:
	return row[HEALTH] > 0.0 and row[FED] > 0.0


## The part of the base they hide in, or "".
static func shelter(home: Object) -> String:
	for kind: String in ["bunkhouse", "home"]:
		for bay in Catalog.BAYS:
			if String(home.bay_of(bay).get("kind", "")) == kind:
				return "b%d" % bay
	return ""


static func hides(row: Array) -> bool:
	return row[HEALTH] > 0.0 and int(People.of(row[WHO])["trade"]) != Trade.GUARD


## The part that is broken open with somebody in it, or "".
static func exposed(home: Object) -> String:
	if home.folk.is_empty() or home.is_absent():
		return ""
	var part := shelter(home)
	return part if part != "" and home.stage_of(part) == 2 and home.folk.any(hides) else ""


## As the others are told.
func pack() -> Array:
	return base.folk.map(func(row: Array) -> Array: return [row[WHO], row[SINCE], snappedf(row[FED], TELLS), 0.0 if row[HEALTH] <= 0.0 else maxf(TELLS, snappedf(row[HEALTH], TELLS))])


func row_of(who: int) -> Array:
	for row: Array in base.folk:
		if row[WHO] == who:
			return row
	return []


func tick(delta: float) -> void:
	_think += delta
	if _think < THINK:
		return
	var step := _think
	_think = 0.0
	if base.folk.is_empty():
		down.clear()
		return
	_nag = maxf(0.0, _nag - step)
	_look -= step
	var looks := _look <= 0.0
	if looks:
		_look = LOOKS
	var eats: bool = base.has_method(&"serve")
	var cares: bool = base.folk.any(func(row: Array) -> bool: return able(row) and _is(row, Trade.MEDIC))
	for row: Array in base.folk.duplicate():
		if row[HEALTH] <= 0.0:
			_bleed(row, step)
			continue
		if eats:
			row[FED] = maxf(LEAVES, row[FED] - 100.0 / DAY * step)
			if looks and row[FED] <= EATS:
				_eat(row)
		if row[HEALTH] < 100.0 and row[FED] > 0.0 and not base.embattled:
			row[HEALTH] = minf(100.0, row[HEALTH] + HEALS * (2.0 if cares else 1.0) * step)
	_mend += step
	if _mend >= MENDS_EVERY:
		_mend = 0.0
		if not base.embattled:
			_repair()
	_save -= step
	if _save <= 0.0:
		_save = SAVES
		base.save_state()


static func _is(row: Array, trade: Trade) -> bool:
	return int(People.of(row[WHO])["trade"]) == trade


func _eat(row: Array) -> void:
	var meal: String = base.serve()
	if meal != "":
		row[FED] = minf(100.0, maxf(0.0, row[FED]) + maxf(15.0, Food.fills(meal).x))
		return
	var name_of: String = People.of(row[WHO])["name"]
	if row[FED] <= LEAVES and base._away_from_home() > OUT_OF_SIGHT:
		base.folk.erase(row)
		base.prompt.toast("%s has left your base. There was nothing to eat" % name_of, base.BAD)
		base.save_state()
	elif row[FED] < 25.0 and _nag <= 0.0:
		_nag = NAGS
		base.prompt.toast("%s is hungry. Put food in the pantry" % name_of, base.AMBER)


## The most worn thing first, a little at a time.
func _repair() -> void:
	var many: int = base.folk.filter(func(row: Array) -> bool: return able(row) and _is(row, Trade.MECHANIC)).size()
	if many == 0 or base.wear.is_empty():
		return
	base.ease_wear(worst(base), MENDS * many)


static func worst(home: Object) -> String:
	var most := ""
	for part: String in home.wear:
		if most == "" or home.wear[part] > home.wear[most] or home.wear[part] == home.wear[most] and part < most:
			most = part
	return most


# Harm

## Infected are at what is broken open already. True if that was about somebody in there.
func bitten(part: String, harm: float) -> bool:
	if part != exposed(base):
		return false
	var inside: Array = base.folk.filter(hides)
	var row: Array = inside[randi() % inside.size()]
	row[HEALTH] = maxf(0.0, row[HEALTH] - harm * HARM)
	if row[HEALTH] <= 0.0:
		down[row[WHO]] = BLEEDS
		base.prompt.toast("%s is down in your %s" % [People.of(row[WHO])["name"], base.part_title(part).to_lower()], base.BAD)
	return true


func _bleed(row: Array, step: float) -> void:
	var left := float(down.get(row[WHO], BLEEDS)) - step
	down[row[WHO]] = left
	if left > 0.0:
		return
	down.erase(row[WHO])
	base.folk.erase(row)
	base.prompt.toast("%s is dead" % People.of(row[WHO])["name"], base.BAD)
	base.save_state()


func help_up(who: int) -> bool:
	var row := row_of(who)
	if row.is_empty() or row[HEALTH] > 0.0:
		return false
	row[HEALTH] = HELPED
	down.erase(who)
	base.save_state()
	return true
