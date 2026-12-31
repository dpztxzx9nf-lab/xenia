extends RefCounted
## How high the storm drains stand in water. It is the rain of the last half hour that is still on
## its way to the sea, so a storm fills them within minutes and they take a good ten to empty.
##
## Spring brings the melting snow on top of it and dry desert ground lets nothing sink in, while a
## storm in the frost falls as snow and fills nothing. All of it follows from the shared clock and
## the calendar, so every game and the server have the same water without a word about it.
##
## "Deep" is metres over the walkways. A storm main falls all the way, and so does its water.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Plan := preload("res://scripts/world_gen/storm_drains/drain_plan.gd")

const LOW := -0.13  # What always runs in the troughs.
const MOST := 2.2  # Leaves air under every roof for a swimmer's head.
const EMPTIES := 400.0  # Seconds until about two thirds of it have run off.
const FILLS := 280.0  # Seconds of storm for a full drain, if none of it ran off.
const DRIZZLE := 0.2  # What light rain brings beside a storm.
const SHOWS := Vector2(0.12, 1.0)  # Below the first the troughs hold it all.
const LOOK_BACK := 7  # Turns of the weather. What fell before that has long gone.

## How much of a storm's rain comes down the drains, by season from spring to winter,
const RUNS_OFF: Array[float] = [1.15, 0.5, 0.95, 0.9]
## and in the desert, where summer storms make flash floods.
const DESERT: Array[float] = [0.7, 1.5, 0.9, 0.6]
const MELT := 0.25  # On top in spring, below mountains.

const FLOWS := 1.5  # Metres a second at its highest. Less than an unhurried stroke.
const FLOWS_FROM := 0.1
const DRAGS_FROM := 0.5  # Infected this deep in it are slowed,
const DRAGS_FULL := 1.3
const DRAGS := 0.6  # by this much.

static var _zone: WeakRef
static var _held := -1.0
static var _second := -1.0
static var _rain := 0.0
static var _land: Dictionary[StringName, Vector4] = {}
static var _tall: Dictionary[StringName, float] = {}
static var _ways: Dictionary[int, float] = {}  # Tunnel -> which way it runs, 1 to its far end.


## StormDrains does this.
static func host(zone: Node3D) -> void:
	_zone = weakref(zone)
	_second = -1.0


## Hold the drains this full, 0 to 1, in this game only. For checks and pictures.
static func hold(full: float) -> void:
	_held = clampf(full, 0.0, 1.0)


static func release() -> void:
	_held = -1.0


# How much

## Rain still in the drains at a second of the shared clock, where 1 fills them. The ground has had no say yet.
static func fallen(seconds: float) -> float:
	var slot: float = WorldWeather.SLOT * WeeklyModifiers.storm_slot_scale()
	var now := floorf(seconds / slot)
	var sum := 0.0
	for back in LOOK_BACK:
		var from := (now - back) * slot
		if from + slot <= 0.0:
			break
		var state := WorldWeather.state_at(from + 0.5)
		var rain := 1.0 if state == WorldWeather.State.THUNDERSTORM else DRIZZLE if state == WorldWeather.State.LIGHT_RAIN else 0.0
		if rain > 0.0:
			sum += rain * (exp(-(seconds - minf(from + slot, seconds)) / EMPTIES) - exp(-(seconds - maxf(from, 0.0)) / EMPTIES))
	return sum * EMPTIES / FILLS


## The share of it that this area gets, at this time of the year.
static func runoff(area: StringName) -> float:
	var row := Sites.areas()[area]
	if not row["wet"]:
		return 0.0
	if not _land.has(area):
		var spot: Vector3 = row["origin"]
		_land[area] = Sites.Places.field().biome_weights(spot.x, spot.z)
		_tall[area] = Sites.Places.field().height_at(spot.x, spot.z)
	return runoff_of(_land[area], _tall[area], Climate.shares())


static func runoff_of(land: Vector4, tall: float, seasons: Vector4) -> float:
	var made := 0.0
	for i in 4:
		made += seasons[i] * lerpf(RUNS_OFF[i], DESERT[i], land.z)
	made += MELT * seasons.x * land.y
	return made * (1.0 - Climate.frost_from(Climate.reckon(land, tall, 12.0, seasons, 1.0, 1.0)))


## 0 to 1.
static func full(area: StringName, seconds: float) -> float:
	if _held >= 0.0:
		return _held if Sites.areas()[area]["wet"] else 0.0
	return clampf(fallen(seconds) * runoff(area), 0.0, 1.0)


static func deep_from(share: float) -> float:
	return lerpf(LOW, MOST, smoothstep(SHOWS.x, SHOWS.y, share))


## Metres of water over the walkways of an area, now. Under nothing it is only in the troughs.
static func deep(area: StringName) -> float:
	if _held < 0.0:
		var now := _clock()
		if absf(now - _second) > 0.05:
			_second = now
			_rain = fallen(now)
		return deep_from(clampf(_rain * runoff(area), 0.0, 1.0)) if Sites.areas()[area]["wet"] else LOW
	return deep_from(full(area, 0.0))


static func _clock() -> float:
	var zone: Node3D = _zone.get_ref() if _zone else null
	return zone.atmosphere._spell_seconds if zone and zone.get("atmosphere") else 0.0


## Whether it stands higher in a little while.
static func rising(area: StringName) -> bool:
	if _held >= 0.0 or not Sites.areas()[area]["wet"]:
		return false
	var now := _clock()
	return fallen(now + 5.0) > fallen(now) and deep_from(clampf(fallen(now + 60.0) * runoff(area), 0.0, 1.0)) > LOW + 0.03


## The number of the last flood that has run off again here, or -1. It is another one each time.
static func last_over(area: StringName) -> int:
	if _held >= 0.0 or not Sites.areas()[area]["wet"]:
		return -1
	var slot: float = WorldWeather.SLOT * WeeklyModifiers.storm_slot_scale()
	var now := _clock()
	if deep(area) > 0.0:
		return -1
	for back in range(1, WorldWeather.ROUND.size() + 1):
		var k := floori(now / slot) - back
		if k < 0:
			return -1
		if WorldWeather.state_at((k + 0.5) * slot) == WorldWeather.State.THUNDERSTORM:
			return k if deep_from(clampf(fallen((k + 1) * slot) * runoff(area), 0.0, 1.0)) > 0.8 else -1
	return -1


# Where

## The flood at a place in world metres, or nothing where it is dry: {top, floor, flow}. The first two
## are heights, and the flow is metres a second.
static func at(spot: Vector3) -> Dictionary:
	var here := Sites.where(spot)
	if here.is_empty():
		return {}
	var over := deep(here["area"])
	if over <= 0.02:
		return {}
	var origin: Vector3 = Sites.areas()[here["area"]]["origin"]
	if here.has("room"):
		var ground := origin.y + Sites.height_of(here["room"])
		return {"top": ground + over, "floor": ground, "flow": flow_in(here["room"]) * _pace(over)}
	var run: Dictionary = here["run"]
	var from: Vector3 = run["frame"].origin
	var under: float = spot.y - (here["at"] as Vector3).y
	var top := under + over
	if is_climb(run):
		top = origin.y + from.y + over  # It stands level in the mouth, as far up as it reaches.
		if top <= under + 0.02:
			return {}
	var way: Vector2 = run["way"] * way_of(run)
	return {"top": top, "floor": under, "flow": Vector3(way.x, 0, way.y) * _pace(over)}


static func is_climb(run: Dictionary) -> bool:
	return run["roof"] != INF


static func _pace(over: float) -> float:
	return FLOWS * smoothstep(FLOWS_FROM, MOST, over)


## Metres of water over somebody's feet at a place in world metres.
static func over_feet(spot: Vector3) -> float:
	var water := at(spot)
	return maxf(water["top"] - spot.y, 0.0) if not water.is_empty() else 0.0


## 1 if a tunnel runs from its first end to its last, or -1. Down where it slopes, else to the nearest mouth.
static func way_of(run: Dictionary) -> float:
	var i: int = run["i"]
	if not _ways.has(i):
		var fall: float = (run["frame"] as Transform3D).basis.z.y
		if run["mouth"] >= 0:
			_ways[i] = 1.0
		elif absf(fall) > 0.001:
			_ways[i] = -signf(fall)
		else:
			_ways[i] = 1.0 if _to_mouth(run["to"]) < _to_mouth(run["from"]) else -1.0
	return _ways[i]


static func _to_mouth(room: StringName) -> float:
	var known := Sites.reach_from(room)
	var best := INF
	for way in Sites.ways():
		if way["kind"] == &"mouth" and known.has(way["room"]):
			best = minf(best, known[way["room"]][0])
	return best


## Through a room it goes from where it comes in to where it leaves: the nearest mouth, or down.
static func flow_in(room: StringName) -> Vector3:
	var sum := Vector2.ZERO
	for way in Sites.WAYS:
		var run := Sites.run_at(room, way)
		if not run.is_empty() and run["trough"] or not run.is_empty() and run["mouth"] >= 0:
			sum += way if (run["way"] as Vector2).dot(way) * way_of(run) > 0.0 else -way
	sum = sum.limit_length(1.0)
	return Vector3(sum.x, 0, sum.y) * 0.5


## How much of their pace wading leaves the infected at a place in the scene.
static func pace_at(place: Vector3) -> float:
	var zone: Node3D = _zone.get_ref() if _zone else null
	if zone == null or not zone.is_inside_tree():
		return 1.0
	return 1.0 - DRAGS * smoothstep(DRAGS_FROM, DRAGS_FULL, over_feet(zone.to_local(place)))
