extends RefCounted
## Where everything that fills the country between the places goes: the railway loop round the
## island, the power line beside every highway, and the filling stations, diners, motels and
## houses along the way. It is worked out from WorldField alone, so every game has the same.
##
## Nothing here changes the ground. The railway rides over the land as it lies, on ballast where
## it is low and on timber trestles where it is not, and comes down flush with each road it
## crosses. The stops stand on level stretches found beside the highways.
##
## clears() is asked by WorldWilderness, WorldRoadside and WorldPropLayout, on worker threads,
## so that no tree, fence or crate stands in any of it.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Undergrounds := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Rally := preload("res://scripts/world_activities/rally_route.gd")
const Substations := preload("res://scripts/fire_grid/substation_mesh.gd")

enum Stop { GAS, DINER, MOTEL, HOUSES, SCRAPYARD, CHECKPOINT, FARM, RANGER, SHOP }

# The railway

const RAIL_STEP := 6.0
## Rise over run, and what a road may ask for beside it.
const RAIL_GRADE := 0.045
const RAIL_STEEPEST := 0.07
const CLEARANCE := 0.35  # Ballast over the highest ground under it.
const FLUSH := 0.11  # Sleepers under the paving at a crossing, so that only the railheads show.
const HALF_BED := 1.7
const SAMPLES := 3
const TRESTLE_FROM := 2.4  # More air than this under the ballast is bridged.
const RAIL_CLEAR := 8.0
const CROSSING_CLEAR := 13.0
## The loop, from the west side of Main Town clockwise: north past the lodge and the camp, along
## the canyon round the airfield, down through the desert to the lighthouse, and home by the port.
const ROUTE: Array[Vector2] = [
	Vector2(-233, 13), Vector2(-202, -222), Vector2(-189, -425), Vector2(-199, -658), Vector2(-199, -861), Vector2(-183, -1077), Vector2(-162, -1298),
	Vector2(-160, -1500), Vector2(-155, -1718), Vector2(-156, -1922), Vector2(-172, -2161), Vector2(-162, -2371), Vector2(-129, -2571), Vector2(-118, -2790),
	Vector2(-20, -2983), Vector2(197, -2965), Vector2(442, -2953), Vector2(655, -2850), Vector2(803, -2644), Vector2(931, -2476), Vector2(1077, -2330),
	Vector2(1231, -2173), Vector2(1281, -1964), Vector2(1318, -1720), Vector2(1367, -1510), Vector2(1423, -1299), Vector2(1653, -1169), Vector2(1879, -1100),
	Vector2(2076, -1020), Vector2(2185, -838), Vector2(2210, -592), Vector2(2278, -397), Vector2(2426, -219), Vector2(2629, -171), Vector2(2731, 7),
	Vector2(2889, 168), Vector2(3136, 163), Vector2(3330, 90), Vector2(3543, -3), Vector2(3748, -88), Vector2(3965, -184), Vector2(4191, -284),
	Vector2(4392, -350), Vector2(4600, -389), Vector2(4785, -466), Vector2(4893, -428), Vector2(4940, -325), Vector2(5025, -210), Vector2(5200, -130), Vector2(5435, -74),
	Vector2(5673, -99), Vector2(5740, 34), Vector2(5666, 244), Vector2(5703, 445), Vector2(5719, 660), Vector2(5702, 878), Vector2(5659, 1078),
	Vector2(5554, 1305), Vector2(5400, 1498), Vector2(5240, 1682), Vector2(5120, 1851), Vector2(5001, 2031), Vector2(4893, 2219), Vector2(4810, 2451),
	Vector2(4788, 2691), Vector2(4883, 2869), Vector2(4929, 3098), Vector2(4789, 3306), Vector2(4613, 3447), Vector2(4444, 3571), Vector2(4342, 3741),
	Vector2(4215, 3953), Vector2(4008, 4075), Vector2(3836, 4216), Vector2(3719, 4436), Vector2(3589, 4639), Vector2(3388, 4808), Vector2(3202, 4896),
	Vector2(2971, 4969), Vector2(2737, 5003), Vector2(2520, 5013), Vector2(2301, 4944), Vector2(2095, 4806), Vector2(1939, 4660), Vector2(1803, 4509),
	Vector2(1661, 4312), Vector2(1597, 4084), Vector2(1617, 3862), Vector2(1685, 3650), Vector2(1574, 3476), Vector2(1404, 3490), Vector2(1190, 3411),
	Vector2(985, 3260), Vector2(756, 3191), Vector2(520, 3178), Vector2(352, 3038), Vector2(302, 2802), Vector2(255, 2595), Vector2(207, 2387),
	Vector2(170, 2150), Vector2(137, 1917), Vector2(109, 1689), Vector2(82, 1462), Vector2(56, 1236), Vector2(8, 988), Vector2(-59, 761),
	Vector2(-136, 524), Vector2(-216, 284),
]

# The power line

const POLE_OFF := WorldRoadside.POLE_OFF
const POLE_EVERY := WorldRoadside.POLE_EVERY
const LAMP_EVERY := 12  # Road points: every other pole.
const CITY_LINES := 160.0  # In the city the line runs under the streets,
const HOME_LINES := 212.0  # and in the suburb and the farm town out of sight.
const LONGEST_SPAN := 150.0
const POLE_RAIL_GAP := 5.0
## Poles that would stand in something of a place, and how many road points they move: the lodge's
## sign is where this one would be.
const POLE_MOVED: Dictionary[StringName, Dictionary] = {&"valley_highway": {396: -2}}

# The stops

## [id, what, name on it, road, road point, paint]. All of them are to the right of the road as it
## is counted, because the power line runs along the left.
const STOPS: Array[Array] = [
	[&"valley_houses", Stop.HOUSES, "", &"valley_highway", 60, [[P.CREAM, P.BRICK, P.TEAL], [P.SAGE, P.SLATE, P.RED], [P.SKY, P.SLATE, P.MUSTARD]]],
	[&"valley_gas", Stop.GAS, "PINE GAS", &"valley_highway", 114, [P.GREEN]],
	[&"valley_motel", Stop.MOTEL, "PINES MOTEL", &"valley_highway", 250, [P.GREEN, P.CREAM, P.ORANGE]],
	[&"scrub_gas", Stop.GAS, "ROUTE GAS", &"scrubland_highway", 248, [P.NAVY]],
	[&"mesa_motel", Stop.MOTEL, "MESA MOTEL", &"red_mesa_highway", 86, [P.RED, P.ADOBE, P.TEAL]],
	[&"mesa_gas", Stop.GAS, "MESA GAS", &"red_mesa_highway", 194, [P.ORANGE]],
	[&"bay_diner", Stop.DINER, "MILES DINER", &"bay_highway", 122, []],
	[&"bay_gas", Stop.GAS, "BAY GAS", &"bay_highway", 214, [P.TEAL]],
	[&"bay_houses", Stop.HOUSES, "", &"bay_highway", 324, [[P.WHITE, P.BRICK, P.NAVY], [P.MUSTARD, P.SLATE, P.WHITE], [P.WHITE, P.GREEN, P.RED]]],
	[&"coast_diner", Stop.DINER, "KELP DINER", &"coast_highway", 64, []],
	[&"valley_checkpoint", Stop.CHECKPOINT, "CHECKPOINT 1", &"valley_highway", 30, []],
	[&"valley_farm", Stop.FARM, "", &"valley_highway", 148, [P.BRICK, P.SLATE, P.CREAM, P.TEAL]],
	[&"valley_shop", Stop.SHOP, "PINE GOODS", &"valley_highway", 202, [P.CREAM, P.GREEN]],
	[&"valley_yard", Stop.SCRAPYARD, "VALLEY SCRAP", &"valley_highway", 284, [P.ORANGE]],
	[&"valley_ranger", Stop.RANGER, "RANGERS", &"valley_highway", 175, []],
	[&"scrub_farm", Stop.FARM, "", &"scrubland_highway", 40, [P.ADOBE, P.BRICK, P.WHITE, P.NAVY]],
	[&"scrub_yard", Stop.SCRAPYARD, "ROUTE SALVAGE", &"scrubland_highway", 72, [P.TEAL]],
	[&"scrub_clinic", Stop.SHOP, "CLINIC", &"scrubland_highway", 103, [P.WHITE, P.RED]],
	[&"scrub_checkpoint", Stop.CHECKPOINT, "CHECKPOINT 2", &"scrubland_highway", 364, []],
	[&"mesa_shop", Stop.SHOP, "MESA PARTS", &"red_mesa_highway", 54, [P.ADOBE, P.TEAL]],
	[&"mesa_yard", Stop.SCRAPYARD, "MESA SCRAP", &"red_mesa_highway", 119, [P.RED]],
	[&"mesa_checkpoint", Stop.CHECKPOINT, "CHECKPOINT 3", &"red_mesa_highway", 228, []],
	[&"bay_farm", Stop.FARM, "", &"bay_highway", 46, [P.RED, P.SLATE, P.WHITE, P.GREEN]],
	[&"bay_shop", Stop.SHOP, "BAY OUTFITTERS", &"bay_highway", 86, [P.SKY, P.NAVY]],
	[&"bay_ranger", Stop.RANGER, "RANGERS", &"bay_highway", 179, []],
	[&"bay_clinic", Stop.SHOP, "CLINIC", &"bay_highway", 252, [P.WHITE, P.TEAL]],
	[&"bay_yard", Stop.SCRAPYARD, "BAY SCRAP", &"bay_highway", 285, [P.NAVY]],
	[&"bay_checkpoint", Stop.CHECKPOINT, "CHECKPOINT 4", &"bay_highway", 364, []],
	[&"harbor_farm", Stop.FARM, "", &"bay_highway", 410, [P.SAGE, P.SLATE, P.CREAM, P.ORANGE]],
	[&"coast_ranger", Stop.RANGER, "RANGERS", &"coast_highway", 25, []],
	[&"camp_farm", Stop.FARM, "", &"camp_road", 58, [P.TIMBER, P.GREEN, P.MUSTARD, P.BRICK]],
	[&"camp_ranger", Stop.RANGER, "RANGERS", &"camp_road", 143, []],
	[&"camp_shop", Stop.SHOP, "TRAIL SUPPLY", &"camp_road", 190, [P.TIMBER_LIGHT, P.GREEN]],
	[&"timber_checkpoint", Stop.CHECKPOINT, "CHECKPOINT 5", &"timber_road", 220, []],
	[&"lookout_ranger", Stop.RANGER, "RANGERS", &"lookout_fire_road", 22, []],
]
## How far the middle of a stop is from the edge of the paving, and the ground it takes up.
const SETBACK: Array[float] = [16.0, 17.6, 16.4, 15.4, 17.0, 17.0, 17.0, 17.0, 17.0]
const YARD := Rect2(-18.6, -14.6, 37.2, 27.6)
const GROUNDS: Array[Rect2] = [Rect2(-18.5, -18.0, 34.0, 31.0), Rect2(-15.0, -13.0, 28.0, 27.5), Rect2(-15.5, -11.0, 31.0, 24.0), Rect2(-31.0, -13.0, 62.0, 26.0),
	YARD, YARD, YARD, YARD, YARD]

const CELL := 32.0
## The widest radius anyone may ask is_taken() with.
const MOST_ASKED := 6.0

## The railway's points, closed: the last joins the first. `bed` is the top of the sleepers.
var rail_x := PackedFloat64Array()
var rail_z := PackedFloat64Array()
var bed := PackedFloat64Array()
## The highest ground under the ballast at each point.
var under := PackedFloat64Array()
var rail_step := RAIL_STEP
## Where it crosses a road: {i, part, at, road, kind, half, way, rail_way, index}.
var crossings: Array[Dictionary] = []
## The power line: {i, road, at, out, lamp}. `at` stands on the ground.
var poles: Array[Dictionary] = []
var spans: Array[Vector2i] = []
## {id, kind, title, frame, at, road, paint}
var stops: Array[Dictionary] = []

var _field: WorldField
var _taken: Dictionary[Vector2i, PackedVector3Array] = {}  # x, z, radius
var _yards: Array[Dictionary] = []

## Open ground that something of a mission stands on: x, z, radius. See missions/story_plan.gd.
const STORY_GROUND: Array[Vector3] = [Vector3(2375.0, -700.0, 11.0), Vector3(1112.0, -4956.0, 7.0), Vector3(-1087.0, 822.0, 7.0), Vector3(1916.0, 101.0, 3.0)]

static var _plan: RefCounted
static var _lock := Mutex.new()


## The one plan of this process. Safe to ask for from any thread.
static func of(field: WorldField) -> RefCounted:
	if _plan == null:
		_lock.lock()
		if _plan == null:
			var made: RefCounted = new()
			made._lay_out(field)
			_plan = made
		_lock.unlock()
	return _plan


## Whether something of ours is within `radius` of this place in world metres.
static func clears(field: WorldField, x: float, z: float, radius := 0.0) -> bool:
	return field.roads != null and of(field).is_taken(x, z, radius)


func is_taken(x: float, z: float, radius := 0.0) -> bool:
	for spot: Vector3 in _taken.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedVector3Array()):
		var reach := spot.z + radius
		if (spot.x - x) * (spot.x - x) + (spot.y - z) * (spot.y - z) < reach * reach:
			return true
	for yard in _yards:
		if absf(x - yard["x"]) < 60.0 and absf(z - yard["z"]) < 60.0:
			var local: Vector3 = (yard["turn"] as Basis).inverse() * Vector3(x - yard["x"], 0, z - yard["z"])
			if (yard["area"] as Rect2).grow(radius).has_point(Vector2(local.x, local.z)):
				return true
	return false


func _claim(x: float, z: float, radius: float) -> void:
	# In every square it reaches, with room for whoever asks with a radius of their own.
	var reach := radius + MOST_ASKED
	for j in range(floori((z - reach) / CELL), floori((z + reach) / CELL) + 1):
		for i in range(floori((x - reach) / CELL), floori((x + reach) / CELL) + 1):
			var cell := Vector2i(i, j)
			var held: PackedVector3Array = _taken.get(cell, PackedVector3Array())
			held.append(Vector3(x, z, radius))
			_taken[cell] = held


func _lay_out(field: WorldField) -> void:
	_field = field
	_lay_rail()
	_find_crossings()
	for i in rail_x.size():
		_claim(rail_x[i], rail_z[i], RAIL_CLEAR)
	for crossing in crossings:
		_claim(crossing["at"].x, crossing["at"].z, CROSSING_CLEAR)
	for row in STOPS:
		stops.append(_stop(row))
	for spot in Rally.lane(field):
		_claim(spot.x, spot.y, Rally.LANE_CLEAR)
	for spot in STORY_GROUND:
		_claim(spot.x, spot.y, spot.z)
	_yards.append_array(Substations.yards(field))
	# The lids of the storm drains and the open cuts that lead down.
	for way in Undergrounds.ways():
		var hole: Rect2 = way["hole"]
		var mid := hole.get_center()
		_claim(mid.x, mid.y, hole.size.length() * 0.5 + (Undergrounds.LID_CLEAR if way["kind"] == &"lid" else 1.0))
		if way["kind"] == &"mouth":
			var before: Vector3 = way["street"] * Vector3(0, 0, 2.5)
			_claim(before.x, before.z, Undergrounds.MOUTH_CLEAR * 0.6)
	_lay_poles()


# The railway

func _lay_rail() -> void:
	var path := PackedVector2Array()
	var count := ROUTE.size()
	for i in count:
		for k in 24:
			path.append(ROUTE[i].cubic_interpolate(ROUTE[(i + 1) % count], ROUTE[i - 1], ROUTE[(i + 2) % count], k / 24.0))
	path.append(path[0])
	var even := WorldRoadSplines._even(path)
	var total := 0.0
	for i in even.size() - 1:
		total += even[i].distance_to(even[i + 1])
	# _even() steps as a road does; take every place along it that a rail joint needs.
	var steps := roundi(total / RAIL_STEP)
	rail_step = total / steps
	var gone := 0.0
	var at := 0
	for k in steps:
		var want := k * rail_step
		while at < even.size() - 2 and gone + even[at].distance_to(even[at + 1]) < want:
			gone += even[at].distance_to(even[at + 1])
			at += 1
		var spot := even[at].move_toward(even[at + 1], want - gone)
		rail_x.append(spot.x)
		rail_z.append(spot.y)


func rail_count() -> int:
	return rail_x.size()


func rail_length() -> float:
	return rail_step * rail_x.size()


func rail_flat(i: int) -> Vector2:
	var k := posmod(i, rail_x.size())
	return Vector2(rail_x[k], rail_z[k])


## The top of the sleepers, in world metres.
func rail_point(i: int) -> Vector3:
	var k := posmod(i, rail_x.size())
	return Vector3(rail_x[k], bed[k], rail_z[k])


## Level and to the right of the way it is counted.
func rail_side(i: int) -> Vector3:
	var way := rail_flat(i + 1) - rail_flat(i - 1)
	return Vector3(-way.y, 0, way.x).normalized()


## Where something this many metres along the loop is, looking the way it is going (-z). For
## whatever runs on it one day. Any distance will do: the loop has no end.
func rail_transform(metres: float) -> Transform3D:
	var along := fposmod(metres, rail_length()) / rail_step
	var i := floori(along)
	var from := rail_point(i)
	var to := rail_point(i + 1)
	return Transform3D(Basis.looking_at(to - from), from.lerp(to, along - i))


func _find_crossings() -> void:
	var roads := _field.roads
	for i in rail_x.size():
		var a := rail_flat(i)
		var b := rail_flat(i + 1)
		var seen: Dictionary[int, bool] = {}
		for spot: Vector2 in [a, b]:
			for j: int in roads._near.get(Vector2i(floori(spot.x / WorldRoadSplines.CELL), floori(spot.y / WorldRoadSplines.CELL)), PackedInt32Array()):
				if seen.has(j):
					continue
				seen[j] = true
				var c := Vector2(roads.px[j], roads.pz[j])
				var d := Vector2(roads.px[j + 1], roads.pz[j + 1])
				var met: Variant = Geometry2D.segment_intersects_segment(a, b, c, d)
				if met == null:
					continue
				var at: Vector2 = met
				var road := (d - c).normalized()
				var along := (b - a).normalized()
				crossings.append({"index": crossings.size(), "i": i, "part": a.distance_to(at) / a.distance_to(b), "road_point": j,
					"at": Vector3(at.x, lerpf(roads.py[j], roads.py[j + 1], c.distance_to(at) / c.distance_to(d)), at.y),
					"road": roads.lines[roads.road_of[j]]["id"], "kind": roads.lines[roads.road_of[j]]["kind"], "half": roads.half[j],
					"way": Vector3(road.x, 0, road.y), "rail_way": Vector3(along.x, 0, along.y)})


## The heights, which take a while and only the live world needs. Call it on the main thread.
func survey() -> void:
	if not bed.is_empty():
		return
	var count := rail_x.size()
	under.resize(count)
	var gaps := PackedFloat64Array()
	gaps.resize(count)
	var blocks := 32
	var job := func(block: int) -> void:
		for i in range(count * block / blocks, count * (block + 1) / blocks):
			var side := rail_side(i)
			var high := -INF
			for k in SAMPLES:
				var off := lerpf(-HALF_BED, HALF_BED, float(k) / (SAMPLES - 1))
				high = maxf(high, _field.height_at(rail_x[i] + side.x * off, rail_z[i] + side.z * off))
			under[i] = high
			gaps[i] = _field.roads.gap_at(rail_x[i], rail_z[i])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, blocks, -1, true, "Railway survey"))
	bed = _climb(gaps)


## The lowest line over the land that a train could climb, tied to the paving at every crossing.
func _climb(gaps: PackedFloat64Array) -> PackedFloat64Array:
	var count := under.size()
	var need := PackedFloat64Array()
	var pinned: Dictionary[int, float] = {}
	for i in count:
		need.append(under[i] + (CLEARANCE if gaps[i] > WorldRoadSplines.VERGE + 2.0 else 0.06))
	for crossing in crossings:
		for i in range(crossing["i"] - 4, crossing["i"] + 6):
			var k := posmod(i, count)
			if gaps[k] < 0.7:
				var at := rail_flat(k)
				pinned[k] = _field.height_at(at.x, at.y) + (WorldRoadSplines.DROP * smoothstep(0.0, WorldRoadSplines.SHOULDER, gaps[k])) - FLUSH
				need[k] = pinned[k]
	var line := need.duplicate()
	var rise := RAIL_GRADE * rail_step
	for turn in 2:
		for i in count:
			line[i] = maxf(line[i], line[i - 1 if i > 0 else count - 1] - rise)
		for i in range(count - 1, -1, -1):
			line[i] = maxf(line[i], line[(i + 1) % count] - rise)
	for turn in 2:
		var before := line.duplicate()
		for i in count:
			var sum := 0.0
			for k in range(-4, 5):
				sum += before[posmod(i + k, count)]
			line[i] = maxf(sum / 9.0, need[i])
	# Down to the road, as steeply as it takes and no more.
	for k in pinned:
		for off in range(-60, 61):
			var i := posmod(k + off, count)
			line[i] = minf(line[i], maxf(pinned[k] + RAIL_STEEPEST * rail_step * maxf(absf(off) - 1.0, 0.0), pinned[k]))
	for k in pinned:
		line[k] = pinned[k]
	return line


## Air between the sleepers and the ground at a point.
func fill(i: int) -> float:
	var k := posmod(i, bed.size())
	return bed[k] - under[k]


# The power line

func _lay_poles() -> void:
	var roads := _field.roads
	var city := _field.poi(&"kelp_bay_city")
	var homes := [_field.poi(&"maple_heights"), _field.poi(&"millbrook"), _field.poi(&"cinder_ridge"), _field.poi(&"gull_cove")]
	for road in roads.lines:
		if road["kind"] != WorldRoadSplines.Kind.HIGHWAY:
			continue
		var before := -1
		for step in range(POLE_EVERY, road["count"] - 1, POLE_EVERY):
			var i: int = road["first"] + step + int((POLE_MOVED.get(road["id"], {}) as Dictionary).get(step, 0))
			var out := roads.side(i)
			var off := roads.half[i] + POLE_OFF
			var x := roads.px[i] - out.x * off
			var z := roads.pz[i] - out.z * off
			if _near_rail(x, z) or roads.gap_at(x, z) < 3.0 or Vector2(x - city["x"], z - city["z"]).length() < CITY_LINES or homes.any(func(pad: Dictionary) -> bool: return Vector2(x - pad["x"], z - pad["z"]).length() < HOME_LINES):
				continue
			poles.append({"i": i, "road": road["id"], "at": Vector3(x, _field.soil_at(x, z), z), "out": out, "lamp": _wants_lamp(step, x, z)})
			_claim(x, z, 0.5)
			var here := poles.size() - 1
			if before >= 0 and poles[before]["at"].distance_to(poles[here]["at"]) < LONGEST_SPAN:
				spans.append(Vector2i(before, here))
			before = here


func _near_rail(x: float, z: float) -> bool:
	for spot: Vector3 in _taken.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedVector3Array()):
		if spot.z == RAIL_CLEAR and Vector2(spot.x - x, spot.y - z).length() < POLE_RAIL_GAP:
			return true
	return false


## Lamps stand thick on the ways into a place already, so these begin where those end.
func _wants_lamp(step: int, x: float, z: float) -> bool:
	for id: StringName in WorldPropLayout.WAYS_IN:
		var pad := _field.poi(id)
		if Vector2(x - pad["x"], z - pad["z"]).length() < maxf(WorldPropLayout.WAYS_IN[id][2], pad["inner"]) + 20.0:
			return false
	for stop in stops:
		if Vector2(stop["at"].x - x, stop["at"].z - z).length() < 62.0:
			return true
	return step % LAMP_EVERY == 0


# The stops

func _stop(row: Array) -> Dictionary:
	var made := frame_at(row[1], _field.roads.line(row[3])["first"] + int(row[4]))
	made.merge({"id": row[0], "kind": row[1], "title": row[2], "road": row[3], "paint": row[5]})
	_yards.append({"x": made["at"].x, "z": made["at"].z, "turn": (made["frame"] as Transform3D).basis, "area": (GROUNDS[row[1]] as Rect2).grow(3.0)})
	return made


## A stop beside this road point, its front (+z) to the road. Its floor is level with the highest
## ground under it, and never lower than the verge.
func frame_at(kind: Stop, i: int) -> Dictionary:
	var roads := _field.roads
	var out := roads.side(i)
	var off := roads.half[i] + SETBACK[kind]
	var turn := Basis(Vector3.UP.cross(-out), Vector3.UP, -out)
	var x := roads.px[i] + out.x * off
	var z := roads.pz[i] + out.z * off
	var area := GROUNDS[kind]
	var low := INF
	var high := -INF
	for a in 7:
		for b in 5:
			var spot := turn * Vector3(area.position.x + area.size.x * a / 6.0, 0, area.position.y + area.size.y * b / 4.0)
			var h := _field.height_at(x + spot.x, z + spot.z)
			low = minf(low, h)
			high = maxf(high, h)
	var y := maxf(high, roads.py[i] - WorldRoadSplines.DROP) + 0.04
	return {"at": Vector3(x, y, z), "frame": Transform3D(turn, Vector3(x, y, z)), "low": low, "high": high, "road_point": i, "road_y": roads.py[i]}
