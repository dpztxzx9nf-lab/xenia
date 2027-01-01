extends RefCounted
## What a gun has on it when it is found, and which parts turn up by themselves. This is the one
## place that decides: loot_spill.gd and world_loot_crates.gd ask it for every gun they lay down.
##
## A find is ["gun", 1, kind, how good, parts]. One that has its parts already keeps them.

const BARE := 0.42  # So many guns have nothing on them.
## How many parts the others have, each so many times.
const COUNTS := [1, 1, 1, 1, 1, 2, 2, 2, 3, 3, 4]
## The good ones are rarer. Everything that is not here counts 1.
const ODDS := {
	"bottle": 0.0, "heavy_can": 0.30, "suppressor": 0.60, "brake": 0.60, "drum": 0.25, "coupled": 0.45, "long_range": 0.25, "marksman": 0.35,
	"scope": 0.60, "lpvo": 0.60, "magnifier": 0.50, "holo2": 0.60, "grip_pod": 0.50, "marksman_stock": 0.45, "search_light": 0.50,
}
## The chance of a loose part in whatever is opened, by what it is.
const IN_CRATE: Array[float] = [0.34, 0.06, 0.30]  # Supply, medical, ammo.
const IN_BOX: Array[float] = [0.20, 0.16, 0.05]  # Locker, toolbox, dumpster.
const INDOORS := {&"gear_locker": 0.40, &"armory_case": 0.65, &"tool_chest": 0.20, &"parts_crate": 0.16, &"supply_crate": 0.16}
const IN_WRECK := 0.12


static func dress(row: Array) -> Array:
	if row.size() < 4 or String(row[0]) != "gun":
		return row
	var made := row.duplicate()
	if made.size() < 5:
		made.append(roll(String(row[2])))
	return made


## The parts of one gun of this kind, often none.
static func roll(kind: String, dice: RandomNumberGenerator = null) -> Array:
	var luck := dice if dice else _own()
	if not WeaponBuild.supports(kind) or luck.randf() < BARE:
		return []
	var places := {}
	for part in GunParts.all():
		if part != Homemade.BOTTLE and GunParts.fits(kind, part):
			(places.get_or_add(GunParts.place_of(part), []) as Array).append(part)
	var open: Array = places.keys()
	var made := []
	for i in mini(COUNTS[luck.randi() % COUNTS.size()], open.size()):
		var place: String = open.pop_at(luck.randi() % open.size())
		made.append(_pick(places[place], luck))
	return made


## Any part at all, as an item.
static func loose(dice: RandomNumberGenerator = null) -> String:
	return GunParts.item_of(_pick(GunParts.all(), dice if dice else _own()))


static func _pick(from: Array, luck: RandomNumberGenerator) -> String:
	var total := 0.0
	for part: String in from:
		total += float(ODDS.get(part, 1.0))
	var at := luck.randf() * total
	for part: String in from:
		at -= float(ODDS.get(part, 1.0))
		if at <= 0.0:
			return part
	return from[-1]


static var _dice: RandomNumberGenerator


static func _own() -> RandomNumberGenerator:
	if _dice == null:
		_dice = RandomNumberGenerator.new()
		_dice.randomize()
	return _dice
