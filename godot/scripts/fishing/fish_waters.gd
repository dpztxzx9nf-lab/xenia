extends RefCounted
## Where there is water to fish in, and what swims there just now. Nobody sends fish over the net:
## a stretch of water has the same fish for everybody, because the place and the world's clock decide
## which they are and where they are at this moment. Every EPOCH a stretch gets new ones, and not all
## stretches at once.
##
## Places are world metres, as in live_zone.gd, and Vector2 is x and z.

const Catalog := preload("res://scripts/fishing/fish_catalog.gd")

const CELL := 15.0
const EPOCH := 420.0  # Seconds.
const SHOAL := 0.35  # Water less deep than this has no fish.
const RIVER_WIDE := 24.0  # Metres from its middle to where the drawn water ends.
const DEEP := 11.0
const BLUE := 24.0
const HEADWATER := -2600.0  # The river is a mountain river north of this,
const MOUTH := 2300.0  # and slow, wide and full of silt south of this.
const BOILS := 0.13  # The share of stretches where a whole school feeds at the top,
const EMPTY := 0.22  # that have nothing,
const BAGS := 0.03  # and that have something on the bottom that is no fish.
const SICK := 0.05
const LAIR := 26.0  # Metres round its hole in which a legend is met.

var zone: Node3D
var gone: Dictionary[String, float] = {}  # Fish that somebody has caught: their key, and when.
var waiting := 0  # Stretches that the last near() left out.
var _kept: Dictionary[Vector2i, Array] = {}


func _init(live_zone: Node3D) -> void:
	zone = live_zone


# The water

## {"kind", "level", "depth"} of the water at a place, or {} on land.
func at(x: float, z: float) -> Dictionary:
	return water_of(zone.field, x, z)


static func water_of(field: WorldField, x: float, z: float) -> Dictionary:
	var ground := field.height_at(x, z)
	if WorldField.has_river(z) and absf(x - field.river_x(z)) < RIVER_WIDE:
		var level := maxf(field.river_level(z), WorldField.SEA)
		if ground > level - SHOAL:
			return {}
		var kind := Catalog.Water.MOUNTAIN if z < HEADWATER else (Catalog.Water.LOWER if z > MOUTH else Catalog.Water.RIVER)
		return {"kind": kind, "level": level, "depth": level - ground}
	var depth := WorldField.SEA - ground
	if depth < SHOAL:
		return {}
	var out := Catalog.Water.BLUE if depth > BLUE else (Catalog.Water.DEEP if depth > DEEP else Catalog.Water.SHORE)
	return {"kind": out, "level": WorldField.SEA, "depth": depth}


func clock() -> float:
	var sky: Variant = zone.get("atmosphere")
	return sky._seconds if is_instance_valid(sky) else 0.0


func hour_at(seconds: float) -> float:
	var sky: Variant = zone.get("atmosphere")
	return sky.compute_time_of_day_from_clock(seconds, sky.day_length_seconds) if is_instance_valid(sky) else 12.0


func rain() -> float:
	var sky: Variant = zone.get("atmosphere")
	return sky.climate.rain_intensity if is_instance_valid(sky) and sky.climate else 0.0


# The fish

## Every fish within reach of a place. Each is a dictionary that only this one makes: "key", "id",
## "kilos", "infected", "legend", "home", "wide", "pace", "phase", "level" and "deep". Finding out who
## lives in a stretch for the first time takes a while: with `fresh`, only so many are done in this
## call and `waiting` says how many are left for the next.
func near(spot: Vector2, reach: float, fresh := 1 << 20) -> Array[Dictionary]:
	var now := clock()
	var found: Array[Dictionary] = []
	waiting = 0
	var from := Vector2i(((spot - Vector2.ONE * reach) / CELL).floor())
	var to := Vector2i(((spot + Vector2.ONE * reach) / CELL).floor())
	for cx in range(from.x, to.x + 1):
		for cz in range(from.y, to.y + 1):
			var cell := Vector2i(cx, cz)
			if not _knows(cell, now):
				if fresh <= 0:
					waiting += 1
					continue
				fresh -= 1
			for fish: Dictionary in _of(cell, now):
				if not gone.has(fish["key"]) and place(fish, now).distance_to(spot) < reach:
					found.append(fish)
	for id: String in Catalog.LEGENDS:
		var great := legend(id)
		if not great.is_empty() and (great["home"] as Vector2).distance_to(spot) < reach + LAIR:
			found.append(great)
	return found


## The stretch of water with the most life within reach, for whoever hunts fish: {"at", "fish"} or {}.
func school(spot: Vector2, reach: float) -> Dictionary:
	var best := {}
	var now := clock()
	var from := Vector2i(((spot - Vector2.ONE * reach) / CELL).floor())
	var to := Vector2i(((spot + Vector2.ONE * reach) / CELL).floor())
	for cx in range(from.x, to.x + 1):
		for cz in range(from.y, to.y + 1):
			var fish := _of(Vector2i(cx, cz), now)
			if fish.size() > (best["fish"] as Array).size() if best else not fish.is_empty():
				best = {"at": place(fish[0], now), "fish": fish}
	return best


## Where a fish is at a moment of the world's clock.
static func place(fish: Dictionary, now: float) -> Vector2:
	var turn: float = now * float(fish["pace"]) + float(fish["phase"])
	var wide: float = fish["wide"]
	return fish["home"] + Vector2(sin(turn) + 0.35 * sin(turn * 2.3 + 1.0), cos(turn * 0.71 + float(fish["phase"])) + 0.3 * sin(turn * 1.7)) * wide


## Somebody has it, so it is not there any more.
func take(key: String) -> void:
	if key != "":
		gone[key] = clock()


## Takes over which ones are gone from the server or the keeper of a shared world: pairs of a key and
## how many seconds ago.
func hear_gone(rows: Variant) -> void:
	if rows is not Array:
		return
	for row: Variant in (rows as Array).slice(0, 800):
		if row is Array and row.size() == 2 and row[0] is String and row[0].length() < 40 and ClanPass.number(row[1]):
			gone[row[0]] = clock() - maxf(row[1], 0.0)


## The same for somebody who arrives in a world that this game keeps.
func told_gone() -> Array:
	return gone.keys().map(func(key: String) -> Array: return [key, snappedf(clock() - gone[key], 0.1)])


## Whether somebody has it. A legend comes back after its rest.
func is_gone(key: String) -> bool:
	return gone.has(key) and (not Catalog.LEGENDS.has(key) or clock() - gone[key] < Catalog.REST_LEGEND and clock() >= gone[key])


## A fish that nobody has seen yet, for when none was in sight: the water is never empty for long.
func unseen(spot: Vector2, bait: String, luck: RandomNumberGenerator) -> Dictionary:
	var water := at(spot.x, spot.y)
	if water.is_empty():
		return {}
	var hour := hour_at(clock())
	var id := Catalog.pick(water["kind"], hour, rain(), luck.randf(), bait)
	return _fish("", id, Catalog.weigh(id, luck.randf()), luck.randf() < _sick(hour, water["kind"]), spot, water, luck)


## The legend with this name if it is at home, or {}.
func legend(id: String) -> Dictionary:
	var row: Dictionary = Catalog.LEGENDS[id]
	var now := clock()
	if not Catalog.in_hours(hour_at(now), row["hours"]) or is_gone(id):
		return {}
	var home := lair(id)
	var water := at(home.x, home.y)
	if water.is_empty():
		return {}
	return {"key": id, "id": row["fish"], "kilos": row["kg"], "infected": row.get("infected", false), "legend": id,
		"home": home, "wide": 3.5, "pace": 0.12, "phase": 0.0, "level": water["level"], "deep": 0.35}


func lair(id: String) -> Vector2:
	var home: Vector2 = Catalog.LEGENDS[id]["at"]
	return Vector2(zone.field.river_x(home.y), home.y) if WorldField.has_river(home.y) and absf(home.x) < 1000.0 else home


static func _sick(hour: float, kind: Catalog.Water) -> float:
	var share := SICK * (2.6 if hour < 5.0 or hour > 20.0 else 1.0)
	return share * (1.8 if kind == Catalog.Water.LOWER else (0.35 if kind == Catalog.Water.MOUNTAIN else 1.0))


static func _offset(cell: Vector2i) -> float:
	return float(hash(cell) & 0xffff) / 65535.0 * EPOCH


func _knows(cell: Vector2i, now: float) -> bool:
	return _kept.has(cell) and _kept[cell][0] == floori((now + _offset(cell)) / EPOCH)


func _of(cell: Vector2i, now: float) -> Array:
	var offset := _offset(cell)
	var epoch := floori((now + offset) / EPOCH)
	var kept: Array = _kept.get(cell, [])
	if kept.is_empty() or kept[0] != epoch:
		if _kept.size() > 900:
			_kept.clear()
		kept = [epoch, _settle(cell, epoch, epoch * EPOCH - offset)]
		_kept[cell] = kept
		for key: String in gone.keys():
			if not Catalog.LEGENDS.has(key) and absf(now - gone[key]) > EPOCH * 2.0:
				gone.erase(key)
	return kept[1]


## Who lives in this stretch from `since` on.
func _settle(cell: Vector2i, epoch: int, since: float) -> Array:
	var luck := RandomNumberGenerator.new()
	luck.seed = hash([cell.x, cell.y, epoch])
	var spot := (Vector2(cell) + Vector2(luck.randf_range(0.2, 0.8), luck.randf_range(0.2, 0.8))) * CELL
	var water := at(spot.x, spot.y)
	var made: Array = []
	var name := "%d.%d.%d" % [cell.x, cell.y, epoch]
	if water.is_empty() or luck.randf() < EMPTY:
		return made
	var hour := hour_at(maxf(since, 0.0))
	if luck.randf() < BAGS and water["depth"] < DEEP:
		var bag := _fish(name + ".b", Catalog.SUNK, 6.0, false, spot, water, luck)
		bag["wide"] = 0.0
		made.append(bag)
	var id := Catalog.pick(water["kind"], hour, 0.0, luck.randf())
	var many: int = 1
	if Catalog.FISH[id].has("small") or float(Catalog.FISH[id]["kg"][1]) < 1.0:
		many = luck.randi_range(3, 5)
	elif float(Catalog.FISH[id]["kg"][1]) < 5.0:
		many = luck.randi_range(1, 3)
	var boils := luck.randf() < BOILS and many > 1
	for i in many + (4 if boils else 0):
		var by := spot + Vector2.from_angle(luck.randf() * TAU) * luck.randf_range(0.3, 2.8)
		if at(by.x, by.y).is_empty():
			continue
		var fish := _fish("%s.%d" % [name, i], id, Catalog.weigh(id, luck.randf()), luck.randf() < _sick(hour, water["kind"]), by, water, luck)
		fish["boils"] = boils
		made.append(fish)
	return made


func _fish(key: String, id: String, kilos: float, infected: bool, home: Vector2, water: Dictionary, luck: RandomNumberGenerator) -> Dictionary:
	var room := 1.6
	while room < 4.6 and not at(home.x + room * 1.4, home.y).is_empty() and not at(home.x - room * 1.4, home.y).is_empty() and not at(home.x, home.y + room * 1.4).is_empty() and not at(home.x, home.y - room * 1.4).is_empty():
		room += 1.0
	return {"key": key, "id": id, "kilos": kilos, "infected": infected and id != Catalog.SUNK, "legend": "", "home": home, "wide": room - 1.0,
		"pace": luck.randf_range(0.10, 0.24) * (1.0 if luck.randf() < 0.5 else -1.0), "phase": luck.randf() * TAU,
		"level": water["level"], "deep": clampf(float(water["depth"]) / 6.0, 0.0, 1.0) * luck.randf_range(0.3, 1.0)}
