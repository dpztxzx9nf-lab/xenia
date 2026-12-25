extends RefCounted

## The rules of a supply run: a crate waits somewhere beyond the camp, one survivor at a
## time carries it, and everyone who helped is rewarded when it comes through the gate.
##
## Whoever runs the world's zombies runs this too: the dedicated server, the keeper on the
## relay, or a player on their own. The whole state goes out with every zombie update, and
## games work out what just happened by comparing it with the last one they saw.

const Regions := preload("res://scripts/world_regions.gd")

enum Phase { REST, FIND, CARRY }

const CAMP := Vector3(-96, 0, 6)
const HOME_RANGE := 20.0  # Inside the walls, so the crate has to come in by the gate.
const GATE := CAMP + Vector3(21, 0, 0)
## Open, level ground, clear for 4.5 m around and more than 100 m from the camp.
## Town routes stay in SITES so older checks still find them.
const SITES: Array[Vector3] = [
	Vector3(-26, 0, 108.5), Vector3(-70.5, 0, -140), Vector3(-142, 0, -142),  # Gas station, barn, hay field
	Vector3(90, 0, 122), Vector3(24, 0, 196), Vector3(-199.5, 0, 145.5), Vector3(-209.5, 0, -153.5),  # Behind houses
	Vector3(74.5, 0, 34),  # Main Street's back lane
]
## Every drop, town first, then the other three regions. `site` indexes this list. The live
## world has its own, in live_places.gd: ask drops(), camp() and gate().
const DROPS: Array[Dictionary] = [
	{"at": Vector3(-26, 0, 108.5), "region": "rural_highway", "contract": "MAIN TOWN", "cache": "GAS STATION"},
	{"at": Vector3(-70.5, 0, -140), "region": "rural_highway", "contract": "MAIN TOWN", "cache": "BARN"},
	{"at": Vector3(-142, 0, -142), "region": "rural_highway", "contract": "MAIN TOWN", "cache": "HAY FIELD"},
	{"at": Vector3(90, 0, 122), "region": "rural_highway", "contract": "MAIN TOWN", "cache": "EAST HOUSES"},
	{"at": Vector3(24, 0, 196), "region": "rural_highway", "contract": "MAIN TOWN", "cache": "SOUTH HOUSES"},
	{"at": Vector3(-199.5, 0, 145.5), "region": "rural_highway", "contract": "MAIN TOWN", "cache": "WEST HOUSES"},
	{"at": Vector3(-209.5, 0, -153.5), "region": "rural_highway", "contract": "MAIN TOWN", "cache": "NORTH HOUSES"},
	{"at": Vector3(74.5, 0, 34), "region": "rural_highway", "contract": "MAIN TOWN", "cache": "BACK LANE"},
	{"at": Vector3(34, 13, -674), "region": "rocky_mountain_pass", "contract": "ROCKY MOUNTAIN PASS", "cache": "MOUNTAIN OUTPOST"},
	{"at": Vector3(42, 50, -1016), "region": "rocky_mountain_pass", "contract": "ROCKY MOUNTAIN PASS", "cache": "TIMBER RIDGE"},
	{"at": Vector3(878, 0.03, 72), "region": "desert_airfield", "contract": "RED MESA", "cache": "AIRFIELD HANGAR"},
	{"at": Vector3(810, -0.06, 42), "region": "desert_airfield", "contract": "RED MESA", "cache": "CONTROL TOWER"},
	{"at": Vector3(-18, -13.18, 879), "region": "coastal_harbor", "contract": "COASTAL HARBOR", "cache": "KELP BAY PORT"},
	{"at": Vector3(-90, -13.2, 890), "region": "coastal_harbor", "contract": "COASTAL HARBOR", "cache": "PIER CARGO"},
	{"at": Vector3(-189.5, 8.95, 1165), "region": "coastal_harbor", "contract": "COASTAL HARBOR", "cache": "LIGHTHOUSE"},
]
const FIRST_WAIT := 12.0
const REST_TIME := 45.0
const TAKE_RANGE := 2.6
const HELP_RANGE := 45.0
const HELP_TIME := 4.0
const LOST_TIME := 90.0  # A crate left lying this long goes back to where it landed.
const MAX_OUT := 330.0  # How far a dropped crate may wander from its cache.
const MAX_CREW := 16
const MAX_OUT_LIVE := 12000.0  # There a cache can be kilometres from home, and is driven.
const WORLD_X := Vector2(-420.0, 1320.0)
const WORLD_Y := Vector2(-40.0, 120.0)
const WORLD_Z := Vector2(-1220.0, 1520.0)

var number := 0
var phase := Phase.REST
var site := 0
var at := Vector3.ZERO  # In the zone's space, while nobody carries it.
var carrier := 0
var left := FIRST_WAIT
var crew: Dictionary = {}  # id -> seconds spent helping
var _lost := 0.0


static func drops() -> Array[Dictionary]:
	return Regions.Live.drops() if Regions.live else DROPS


static func camp() -> Vector3:
	return Regions.Live.camp() if Regions.live else CAMP


static func gate() -> Vector3:
	return Regions.Live.gate() if Regions.live else GATE


static func drop_count() -> int:
	return drops().size()


static func drop_spot(index: int) -> Vector3:
	return drop_info(index)["at"]


static func drop_info(index: int) -> Dictionary:
	return drops()[clampi(index, 0, drop_count() - 1)]


static func clamp_at(spot: Vector3) -> Vector3:
	if Regions.live:
		return spot.clamp(Vector3(-MAX_OUT_LIVE, WORLD_Y.x, -MAX_OUT_LIVE), Vector3(MAX_OUT_LIVE, 1000.0, MAX_OUT_LIVE))
	return Vector3(
		clampf(spot.x, WORLD_X.x, WORLD_X.y),
		clampf(spot.y, WORLD_Y.x, WORLD_Y.y),
		clampf(spot.z, WORLD_Z.x, WORLD_Z.y),
	)


## `people` is id -> [place in the zone's space, standing]. True when the crate gets home.
func tick(delta: float, people: Dictionary) -> bool:
	if people.is_empty():
		return false
	if phase == Phase.REST:
		left -= delta
		if left <= 0.0:
			_start()
		return false
	if phase == Phase.CARRY:
		if not people.has(carrier):
			_put_down()
		else:
			at = people[carrier][0]
			if not people[carrier][1]:
				_put_down()
	elif at != drop_spot(site):
		_lost += delta
		if _lost > LOST_TIME:
			at = drop_spot(site)
	for id: int in people:
		if people[id][1] and _flat(people[id][0], at) < HELP_RANGE and _flat(people[id][0], camp()) > HOME_RANGE + 2.5:
			crew[id] = float(crew.get(id, 0.0)) + delta
	if phase != Phase.CARRY or _flat(at, camp()) > HOME_RANGE:
		return false
	for id: int in crew.keys():
		if not people.has(id) or crew[id] < HELP_TIME:
			crew.erase(id)
	phase = Phase.REST
	left = REST_TIME
	return true


func take(id: int, spot: Vector3, reach := TAKE_RANGE) -> bool:
	if phase != Phase.FIND or _flat(spot, at) > reach or absf(spot.y - at.y) > 3.0:
		return false
	phase = Phase.CARRY
	carrier = id
	at = spot
	crew[id] = HELP_TIME
	return true


func drop(id: int) -> bool:
	if phase != Phase.CARRY or carrier != id:
		return false
	_put_down()
	return true


func _start() -> void:
	number += 1
	# Never the same place twice running.
	site = randi() % drop_count() if number == 1 else (site + 1 + randi() % (drop_count() - 1)) % drop_count()
	at = drop_spot(site)
	carrier = 0
	crew.clear()
	phase = Phase.FIND
	_lost = 0.0


func _put_down() -> void:
	phase = Phase.FIND
	carrier = 0
	_lost = 0.0
	if _flat(at, drop_spot(site)) > (MAX_OUT_LIVE if Regions.live else MAX_OUT):
		at = drop_spot(site)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# Sending it

func pack() -> Array:
	var helped: Array = []
	for id: int in crew:
		if crew[id] >= HELP_TIME and helped.size() < MAX_CREW:
			helped.append(id)
	return [number, phase, snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), carrier, maxi(0, ceili(left)) if phase == Phase.REST else 0, site, helped]


## Empty when it isn't a state this game can follow, such as one from an older game.
static func unpack(row: Variant) -> Dictionary:
	if typeof(row) != TYPE_ARRAY or row.size() != 9 or typeof(row[8]) != TYPE_ARRAY:
		return {}
	for value: Variant in row.slice(0, 8) + row[8]:
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)):
			return {}
	var helped: Array[int] = []
	for id: Variant in row[8].slice(0, MAX_CREW):
		helped.append(int(id))
	return {
		"number": maxi(0, int(row[0])), "phase": clampi(int(row[1]), Phase.REST, Phase.CARRY),
		"at": clamp_at(Vector3(row[2], row[3], row[4])), "carrier": int(row[5]),
		"left": clampf(float(row[6]), 0.0, REST_TIME), "site": clampi(int(row[7]), 0, drop_count() - 1), "crew": helped,
	}


## Carry on with a run that someone else was in charge of.
func adopt(state: Dictionary) -> void:
	if state.is_empty():
		return
	number = state["number"]
	phase = state["phase"]
	at = state["at"]
	carrier = state["carrier"]
	left = state["left"]
	site = state["site"]
	for id: int in state["crew"]:
		crew[id] = HELP_TIME
