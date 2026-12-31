class_name Wildfire
extends RefCounted
## The wildfire that is burning somewhere in the forest, if any. Ask here:
##
##   Wildfire.heat_at(x, z)     # 0 to 1: how much of it burns at a world place now
##   Wildfire.scorched(x, z)    # 0 to 1: whether it has been there
##   Wildfire.now()             # the fire itself, or {}
##
## One starts where the forest has had no rain since the last storm and the day is hot, so only in
## summer. The wind drives it, it cannot burn towns, bases, water or rock, and the next rain puts it
## out. Its embers fly over a road or a rocky strip, but it never starts where it would get to the river. Where it starts and when it gets anywhere follows from the shared clock and the calendar, so
## every game and the server see the same fire and nothing about it is sent.
##
## Places are world metres. The shaders work out the same front, see wildfire.gdshaderinc.

const Places := preload("res://scripts/world_gen/live_places.gd")

const DRY_SLOTS := 5  # Turns of the weather after the last rain, in WorldWeather.ROUND: from 8 to 0.
const FIRST_RAIN := 7  # Where in the round it still rains.
const LEAST := 3  # Turns that it needs before it rains, or it was never a wildfire.
const HOT := 20.0  # Mean of the day in degrees.

## Metres a second: with the wind A + C, against it A - C, and B sideways. Everybody can outrun that.
const A := 0.62
const C := 0.48
const B := 0.36
const UNEVEN := 50.0  # Seconds that it is held up here and there, never so long that it leaps ahead of itself.

const FLAMES := 42.0  # Seconds that it burns in one place,
const EMBERS := 220.0  # and that it glows there afterwards.
const DIES := 45.0  # Until the rain has put all of it out.
const HEALS := 700.0  # The black land turns green over the last minutes before the next one.

const TRIES := 60
const REACHES := 5600.0  # From the middle of the map.
const CLEAR := 45.0  # Metres outside a place that it never gets into.
const TREES_TO := 260.0  # Metres up the mountains.

## The way of the wind on the map, as RegionalWeather.WIND_WAY: always from the northwest.
const WAY := Vector2(0.860132, 0.510078)

static var _known: Dictionary[Vector2i, Dictionary] = {}
static var _held := {}


# Which fire

## {id, at, from, lasts, out}: where it started, the second of the shared clock at which it did, for how
## long it spreads, and when the last of it is gone from the land. {} without one.
static func now() -> Dictionary:
	if not _held.is_empty():
		return _held
	return at_clock(Climate.clock())


static func at_clock(clock: float) -> Dictionary:
	var slot: float = WorldWeather.SLOT * WeeklyModifiers.storm_slot_scale()
	var turns := WorldWeather.ROUND.size()
	var number := floori((clock / slot - 1.0) / turns)
	if number < 0:
		return {}
	var from := (number * turns + 1) * slot
	var key := Vector2i(number, Climate.season_number(from - clock))
	if not _known.has(key):
		if _known.size() > 6:
			_known.clear()
		_known[key] = _find(key, from, slot, Climate.shares(Climate.year_in(from - clock)))
	var fire := _known[key]
	return fire if not fire.is_empty() and clock < float(fire["out"]) else {}


static func _find(key: Vector2i, from: float, slot: float, seasons: Vector4) -> Dictionary:
	if seasons.y < 0.5:
		return {}
	var first := roundi(from / slot)
	var dry := 0
	while dry < WorldWeather.ROUND.size() and not _rains((first + dry + 0.5) * slot):
		dry += 1
	if dry < LEAST:
		return {}
	var lasts := minf(dry, 5.0) * slot
	var at := site(key, lasts, seasons)
	if not at.is_finite():
		return {}
	return {"id": key, "at": at, "from": from, "lasts": lasts, "out": from + WorldWeather.ROUND.size() * slot}


static func _rains(clock: float) -> bool:
	return WorldWeather.state_at(clock) in [WorldWeather.State.LIGHT_RAIN, WorldWeather.State.THUNDERSTORM]


## Start one here now, in this game only. For checks and pictures.
static func hold(at: Vector2, burned := 0.0, lasts := 1440.0) -> void:
	_held = {"id": Vector2i(-1, roundi(at.x)), "at": at, "from": Climate.clock() - burned, "lasts": lasts, "out": INF}


static func release() -> void:
	_held = {}
	_known.clear()


# Where

## Out of the places where the forest would burn, the one that comes closest to where people live
## without reaching them.
static func site(key: Vector2i, lasts: float, seasons: Vector4) -> Vector2:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(key)
	var best := Vector2.INF
	var least := INF
	var field := Places.field()
	for i in TRIES:
		var at := Vector2(dice.randf_range(-REACHES, REACHES), dice.randf_range(-REACHES, REACHES * 0.7))
		var gap := _gap(at, lasts)
		# A little chance in it, or it would be the same few woods every time.
		var score := gap + dice.randf() * 500.0
		if gap <= 0.0 or score >= least:
			continue
		var land := field.biome_weights(at.x, at.y)
		var tall := field.height_at(at.x, at.y)
		if land.x + land.y < 0.7 or tall > TREES_TO or tall < 6.0 or Climate.day_mean_of(land, tall, seasons) < HOT - 8.0 * land.y:
			continue
		var burns := 0
		for k in 8:
			var spot := at + WAY * (A + C) * lasts * k / 7.0
			burns += int(fuel_at(spot.x, spot.y) > 0.2)
		if burns >= 6 and not _meets_river(at, lasts):
			least = score
			best = at
	return best


# Whether both banks of the river lie within its reach. Embers do not fly that far.
static func _meets_river(at: Vector2, lasts: float) -> bool:
	var field := Places.field()
	var bank := 0.0
	for k in 32:
		var way := WAY.rotated(TAU * k / 32.0)
		var far := _far(way, lasts)
		for part: float in [0.25, 0.5, 0.75, 1.0]:
			var spot := at + way * far * part
			if not WorldField.has_river(spot.y):
				continue
			var side := signf(spot.x - field.river_x(spot.y))
			if bank != 0.0 and side != bank:
				return true
			bank = side
	return false


# Metres that the front has got this way after so many seconds.
static func _far(way: Vector2, time: float) -> float:
	var far := time * (A + C)
	for i in 6:
		far *= time / maxf(arrival(way * far), 0.01)
	return far


# Metres that a fire from here stays clear of the nearest place, or 0 if it would get into one.
static func _gap(at: Vector2, lasts: float) -> float:
	var ahead := at + WAY * (A + C) * lasts
	var least := INF
	for pad in Places.field().pads:
		var middle := Vector2(pad["x"], pad["z"])
		var round_it: float = pad["inner"] + CLEAR
		var near := middle.distance_to(Geometry2D.get_closest_point_to_segment(middle, at, ahead)) - round_it
		if near > 900.0:
			continue
		if near <= 0.0:
			return 0.0
		for k in 12:
			if arrival(middle + Vector2.from_angle(TAU * k / 12.0) * round_it - at) < lasts:
				return 0.0
		least = minf(least, near)
	return least if least < INF else 3000.0


## What the ground has to burn at a place, 0 to 1.
static func fuel_at(x: float, z: float) -> float:
	var field := Places.field()
	var tall := field.height_at(x, z)
	if tall < 1.0 or tall > WorldField.TREELINE or field.roads.gap_at(x, z) < 3.0:
		return 0.0
	if WorldField.has_river(z) and absf(x - field.river_x(z)) < 90.0 and tall < field.river_level(z) + 0.4:
		return 0.0
	if field.slope_at(x, z) > 0.75:
		return 0.0
	for pad in field.pads:
		if Vector2(x - pad["x"], z - pad["z"]).length() < float(pad["inner"]) + CLEAR * 0.5:
			return 0.0
	var land := field.biome_weights(x, z)
	return clampf(land.x + land.y * 0.9 + land.w * 0.6 + land.z * 0.1, 0.0, 1.0)


# When

## Seconds after it started until the fire gets to a place, so many metres from there.
static func arrival(off: Vector2) -> float:
	var u := off.dot(WAY)
	var v := off.dot(WAY.orthogonal())
	const LEFT := 1.0 - C * C / (A * A)
	var lean := u * C / (A * A)
	var even := (sqrt(lean * lean + LEFT * (u * u / (A * A) + v * v / (B * B))) - lean) / LEFT
	return even + UNEVEN * minf(even / 100.0, 1.0) * (0.6 + unevenness(off))


## -0.6 to 0.6.
static func unevenness(off: Vector2) -> float:
	return 0.4 * sin(off.x * 0.013 + 1.7 * sin(off.y * 0.009)) + 0.2 * sin(off.y * 0.031 + off.x * 0.011 + 2.0)


## Seconds that this fire has been spreading. It stops with the rain.
static func burned(fire: Dictionary) -> float:
	return clampf(Climate.clock() - float(fire["from"]), 0.0, fire["lasts"])


## 1 while it burns, down to 0 as the rain puts it out.
static func alive(fire: Dictionary) -> float:
	return 1.0 - clampf((Climate.clock() - float(fire["from"]) - float(fire["lasts"])) / DIES, 0.0, 1.0)


## How much of its black trail is left to see.
static func trail(fire: Dictionary) -> float:
	return clampf((float(fire["out"]) - Climate.clock()) / HEALS, 0.0, 1.0)


static func burning() -> bool:
	var fire := now()
	return not fire.is_empty() and alive(fire) > 0.0


## How high it burns so many seconds after it got there, 0 to 1.
static func flame(age: float) -> float:
	return smoothstep(-1.0, 4.0, age) * (1.0 - smoothstep(FLAMES * 0.6, FLAMES, age))


static func heat_at(x: float, z: float) -> float:
	var fire := now()
	if fire.is_empty():
		return 0.0
	var left := alive(fire)
	if left <= 0.0:
		return 0.0
	var made := flame(burned(fire) - arrival(Vector2(x, z) - fire["at"])) * left
	return made * smoothstep(0.05, 0.3, fuel_at(x, z)) if made > 0.0 else 0.0


static func scorched(x: float, z: float) -> float:
	var fire := now()
	if fire.is_empty():
		return 0.0
	var made := smoothstep(4.0, FLAMES, burned(fire) - arrival(Vector2(x, z) - fire["at"])) * trail(fire)
	return made * smoothstep(0.05, 0.3, fuel_at(x, z)) if made > 0.0 else 0.0


## Seconds until the front is at a place, less than 0 where it has been and INF where it never comes.
static func due_at(x: float, z: float) -> float:
	var fire := now()
	if fire.is_empty() or alive(fire) < 1.0:
		return INF
	var after := arrival(Vector2(x, z) - fire["at"])
	return after - burned(fire) if after < float(fire["lasts"]) else INF


## Whether nothing lives at a place, because it burns there soon or has burnt.
static func empties(x: float, z: float) -> bool:
	return due_at(x, z) < 40.0 or scorched(x, z) > 0.3


## Where the front stands so many radians off the wind. `ahead` seconds from now.
static func front(fire: Dictionary, angle: float, ahead := 0.0) -> Vector2:
	var way := WAY.rotated(angle)
	var time := minf(burned(fire) + ahead, fire["lasts"])
	return fire["at"] + way * _far(way, time)


static func head(fire: Dictionary, ahead := 0.0) -> Vector2:
	return front(fire, 0.0, ahead)


## The glow of it on somebody close by, 0 to 1.
static func glow_at(x: float, z: float) -> float:
	var due := due_at(x, z)
	if due > 60.0 or due < -120.0:
		return 0.0
	var most := heat_at(x, z)
	for k in 6:
		var way := Vector2.from_angle(TAU * k / 6.0)
		most = maxf(most, maxf(heat_at(x + way.x * 7.0, z + way.y * 7.0) * 0.8, heat_at(x + way.x * 16.0, z + way.y * 16.0) * 0.4))
	return most


## How thick its smoke is on the ground, 0 to 1. It lies on the lee of the fire.
static func smoke_at(x: float, z: float) -> float:
	var fire := now()
	if fire.is_empty() or alive(fire) <= 0.0 or (Vector2(x, z) - fire["at"]).length() > 2600.0:
		return 0.0
	var time := burned(fire)
	var most := 0.0
	for back: float in [0.0, 12.0, 30.0, 55.0, 85.0, 120.0]:
		var age := time - arrival(Vector2(x, z) - WAY * back - fire["at"])
		most = maxf(most, smoothstep(-6.0, 4.0, age) * (1.0 - smoothstep(FLAMES, FLAMES * 2.5, age)) * (1.0 - back / 140.0))
	return most * alive(fire)
