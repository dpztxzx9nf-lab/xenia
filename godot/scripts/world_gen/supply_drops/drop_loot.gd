extends RefCounted
## What came out of the drops, convoys, flares, supply runs and containers of a shared world and still lies on the
## ground. There is one of each thing, for whoever picks it up first. Whoever runs that world's
## zombies has one of these, inside drop_rules.gd, and everybody's game shows what it says.
##
## A thing is {row, from, at, age}: `row` is a find as loot_spill.gd has them, places are in world
## metres. How high the ground is where it lies is for each game to find out.

const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const GunFind := preload("res://scripts/world_gen/gun_find.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const Events := preload("res://scripts/world_gen/public_world_events.gd")
const Weekly := preload("res://scripts/world_gen/weekly_modifiers.gd")
const Convoy := preload("res://scripts/world_gen/supply_drops/convoy_ambush.gd")
const Schedule := preload("res://scripts/world_gen/supply_drops/drop_schedule.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Kind := Schedule.Kind

const FALLS := 8.0  # Metres that something may be let down.
const REACH := 4.0  # Metres, flat. A wall may have kept it from flying as far as is said here.
const STAYS := 300.0
const BIG_STAYS := 1800.0  # A part for a vehicle waits for somebody to come back with a truck.
const MOST_BIG := 60
const MOST := 400
const AT_ONCE := 10  # In one message. A long one gets lost on the relay.
const NIGHT := 0.45
const NEAR := 1.55  # Metres from the middle of a crate, so that nothing lies on top of it.
const DROP_WORTH := 180
const DROP_SCRAP := 45
const SEARCH_WORTH := 40
const SEARCH_SCRAP := 12
const CARGO_WORTH := 260
const CARGO_SCRAP := 70
const FLARE_WORTH := 70
const FLARE_SCRAP := 18
const DRONE_CHANCE := 0.3  # In what the army drops.
const PLATE := 20.0
const MOST_GUNS := 4

var things: Dictionary[int, Dictionary] = {}
var dice := RandomNumberGenerator.new()
var _next := 1
var _news: Array[Dictionary] = []


static func bonus_now() -> float:
	return Events.NIGHT_MULT if WorldStimuli.darkness > NIGHT else Events.get_night_loot_bonus()


# What is in them

static func rows_of(kind: int, part: int, roll: RandomNumberGenerator, bonus: float) -> Array:
	var night := bonus > 1.0
	var kit := [["ammo", 1], ["medkit", 2 if night else 1], ["armor", roundi(PLATE * bonus)]]
	var pay := func(worth: float, scrap: float) -> Array: return [["swap", roundi(worth * bonus), "pay"], ["scrap", roundi(scrap * bonus)]]
	match [kind, part]:
		[Kind.DROP, _]:
			return pay.call(DROP_WORTH, DROP_SCRAP) + kit + [_gun(Pickup.RARE, roll, night), [GunFind.loose(roll), 1], AmmoTypes.found([], [], roll), AmmoTypes.found([], [], roll), ["skin", 1]] + ([["drone", 1]] if roll.randf() < DRONE_CHANCE else [["road_flare", 3]])
		[Kind.CONVOY, 2]:
			return pay.call(CARGO_WORTH * Weekly.goods_scale("convoy"), CARGO_SCRAP) + kit + [["ammo", 1], _gun(Pickup.HEAVY if night else Pickup.RARE, roll, night), [CarParts.ITEM + CarParts.find(roll), 1]]
		[Kind.CONVOY, _]:
			return pay.call(SEARCH_WORTH * Weekly.goods_scale("convoy"), SEARCH_SCRAP) + [["ammo", 1]]
	return pay.call(FLARE_WORTH, FLARE_SCRAP) + kit


## The crate that comes down in the open field.
static func field_rows(roll: RandomNumberGenerator, bonus: float) -> Array:
	return [["ammo", 2], ["medkit", 2], ["armor", 50], _gun(Pickup.RARE, roll, bonus > 1.0), _gun(Pickup.RARE, roll, bonus > 1.0)]


## The crate of a supply run holds enough for all who brought it in.
static func run_rows(pay: Vector2i, helpers: int, roll: RandomNumberGenerator, bonus: float) -> Array:
	var many := clampi(helpers, 1, 16)
	var rows := [["hardware", pay.x * many], ["scrap", pay.y * many], ["ammo", mini(many + 1, 6)], ["medkit", mini(many, 4)]]
	for i in mini(many, MOST_GUNS):
		rows.append(_gun(Pickup.RARE, roll, bonus > 1.0))
	return rows


static func _gun(pool: Array[String], roll: RandomNumberGenerator, night: bool) -> Array:
	return ["gun", 1, pool[roll.randi() % pool.size()], Rarity.roll("supply_drop", roll, night)]


## Where it comes out: over the crate, at the cargo doors, or at the side of the wreck they stand at.
static func mouth(kind: int, part: int, at: Vector3, yaw: float, spot: Vector3) -> Vector3:
	if kind != Kind.CONVOY:
		return at + Vector3.UP * 0.85
	if part == 2:
		return at + Basis(Vector3.UP, yaw) * Vector3(0, 0, -3.1) + Vector3.UP * 0.9
	var middle := at + (Basis(Vector3.UP, yaw) * Convoy.WRECK_AT if part == 1 else Basis(Vector3.UP, yaw) * Vector3(0, 0, 1.8))
	var into := (middle - spot).slide(Vector3.UP)
	return spot + into.limit_length(0.7) + Vector3.UP * 0.9


static func near_of(kind: int) -> float:
	return Spill.NEAR if kind == Kind.CONVOY else NEAR


# Who runs the world

func spill(rows: Array, from: Vector3, spot: Vector3, near := NEAR, water := -INF) -> void:
	var way := (spot - from).slide(Vector3.UP)
	way = way.normalized() if way.length() > 0.15 else Vector3.FORWARD
	var made := Spill.split(rows)
	var ids: Array[int] = []
	for i in made.size():
		things[_next] = {"row": made[i], "from": from, "at": from + Spill.fan(i, made.size(), way, near), "age": 0.0, "water": water}
		ids.append(_next)
		_next += 1
	_tell(ids, true)
	while things.size() > MOST:
		_gone(things.keys()[0], 0)


## Somebody at `spot` lays down what they carried. Only parts for vehicles are laid down like this.
func lay(row: Variant, at: Variant, spot: Vector3) -> bool:
	var find := clean(row)
	if find.is_empty() or not CarParts.is_item(find[0]) or not _is_place(at):
		return false
	# It may have been let down over an edge.
	var off := WorldNet.vec3(at) - spot
	if Vector2(off.x, off.z).length() > REACH or absf(off.y) > FALLS:
		return false
	var big := things.keys().filter(func(id: int) -> bool: return CarParts.is_item(things[id]["row"][0]))
	if big.size() >= MOST_BIG:
		_gone(big[0], 0)
	var place := WorldNet.vec3(at)
	things[_next] = {"row": [find[0], 1], "from": place + Vector3.UP * 0.7, "at": place, "age": 0.0, "water": -INF}
	_tell([_next] as Array[int], true)
	_next += 1
	return true


static func stays(row: Array) -> float:
	return BIG_STAYS if CarParts.is_item(row[0]) else STAYS


## Somebody standing at `spot` wants it. The first to ask has it, and everybody hears of that.
func take(id: int, who: int, spot: Vector3, slack := 0.0) -> bool:
	if not things.has(id):
		return false
	var off: Vector3 = things[id]["at"] - spot
	if Vector2(off.x, off.z).length() > REACH + slack or absf(off.y) > 6.0:
		return false
	_gone(id, who)
	return true


func tick(delta: float) -> void:
	for id: int in things.keys():
		things[id]["age"] += delta
		if things[id]["age"] > stays(things[id]["row"]):
			_gone(id, 0)


## Everything that there is news of goes out through `send`.
func flush(send: Callable) -> void:
	for words in _news:
		send.call(words)
	_news.clear()


## For somebody who has just come: all of it.
func whole() -> Array[Dictionary]:
	var all: Array[Dictionary] = [{"do": "gone", "but": things.keys()}]
	return all + _pack(things.keys(), false)


func adopt(known: Dictionary[int, Dictionary]) -> void:
	forget()
	for id: int in known:
		things[id] = known[id].duplicate()
		_next = maxi(_next, id + 1)


func forget() -> void:
	things.clear()
	_news.clear()


func _gone(id: int, who: int) -> void:
	things.erase(id)
	_news.append({"do": "gone", "ids": [id], "by": who})


func _tell(ids: Array[int], fresh: bool) -> void:
	_news.append_array(_pack(ids, fresh))


func _pack(ids: Array, fresh: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for start in range(0, ids.size(), AT_ONCE):
		out.append({"do": "spill", "fresh": fresh, "things": ids.slice(start, start + AT_ONCE).map(func(id: int) -> Array:
			var thing := things[id]
			var told := [id, WorldNet.pack_vec3(thing["from"]), WorldNet.pack_vec3(thing["at"]), snappedf(thing["age"], 0.1), thing["row"]]
			return told + [thing["water"]] if is_finite(thing.get("water", -INF)) else told)})
	return out


# Everybody else

## id -> thing, for what of it makes sense.
static func checked(told: Variant) -> Dictionary[int, Dictionary]:
	var known: Dictionary[int, Dictionary] = {}
	if told is not Array:
		return known
	for each: Variant in (told as Array).slice(0, AT_ONCE):
		if each is not Array or not (each as Array).size() in [5, 6] or not ClanPass.number(each[0]) or not ClanPass.number(each[3]) or not _is_place(each[1]) or not _is_place(each[2]):
			continue
		var find := clean(each[4])
		if find.is_empty():
			continue
		known[int(each[0])] = {"row": find, "from": WorldNet.vec3(each[1]), "at": WorldNet.vec3(each[2]), "age": clampf(float(each[3]), 0.0, stays(find)),
			"water": float(each[5]) if each.size() == 6 and ClanPass.number(each[5]) else -INF}
	return known


## A find as loot_spill.gd has them, or nothing if it makes no sense.
static func clean(row: Variant, most := 5000) -> Array:
	if row is not Array or (row as Array).size() < 2 or row[0] is not String or not ClanPass.number(row[1]):
		return []
	var what: String = "swap" if row[0] == "cash" else row[0]  # From a game that is a version behind.
	if not Spill.KINDS.has(what) and what != "swap" and what != "blueprint" and not Spill.Trunk.ITEMS.has(what) and not Spill.Gadgets.is_one(what) or what == "weapon":
		return []
	var which: String = row[2] if row.size() > 2 and row[2] is String else ""
	var find := [what, clampi(int(row[1]), 1, most if what in ["swap", "hardware", "scrap"] else 200)]
	match what:
		"gun":
			if row.size() < 4 or not which in Weapons.ORDER or not ClanPass.number(row[3]):
				return []
			find.append_array([which, Rarity.clamp_tier(int(row[3]))])
			if row.size() > 4:
				find.append(GunParts.clean(which, row[4]))
		"food":
			if not Pickup.Small.Food.FOOD.has(which):
				return []
			find.append(which)
		"swap":
			if Spill.Goods.FOUND.has(which):
				find.append(which)
		"rounds":
			if which in Weapons.ORDER:
				find.append(which)
		"blueprint":
			if Spill.Registry.SPECS.has(which):
				find.append(which)
	return find


static func _is_place(told: Variant) -> bool:
	return told is Array and (told as Array).size() == 3 and (told as Array).all(ClanPass.number)
