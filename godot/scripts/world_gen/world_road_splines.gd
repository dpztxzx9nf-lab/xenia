class_name WorldRoadSplines
extends RefCounted
## The roads between the macro places: highways along the valley and canyon floors, gravel
## to the camp, and a switchback fire road to the lookout summit.
##
## Each road is a smooth line of even steps. Its climb follows the land as closely as its
## grade limit allows, then the land is cut and filled to meet it. shape() is that
## earthwork, and WorldField applies it, so the ground and the road can not disagree.

enum Kind { HIGHWAY, GRAVEL, FIRE_ROAD }

const STEP := 8.0
const CELL := 48.0
const OWNER := 96.0
## Level ground past the paving. Wider than one near-chunk triangle, so soil can not poke
## up through the road.
const VERGE := 4.8
const SHOULDER := 1.5
const DROP := 0.3
## Cut and fill banks, rise over run.
const BANK := 0.75
const REACH := 170.0
const HALF: Array[float] = [5.2, 3.8, 3.6]
## The hard limits are 8% and 13%; the survey stays under them.
const GRADE: Array[float] = [0.07, 0.1, 0.118]
const STEEPEST := 0.13
const PULLOUT_EVERY := 150  # steps
const PULLOUT_STEPS := 6
const PULLOUT_WIDE := 7.0
## A road over the river runs on a deck this far out from the middle of the water, and this far
## over it. The last ten metres at each end lie on the bank.
const BRIDGE_REACH := 42.0
const BRIDGE_OVER := 4.6
## Where a road joins another on a slope it lies as that one does, and is level again this many steps on.
const LEVEL_AGAIN := 6

var lines: Array[Dictionary] = []

# Every road's points end to end. Segment i runs from point i to i + 1.
var px := PackedFloat64Array()
var py := PackedFloat64Array()
var pz := PackedFloat64Array()
var half := PackedFloat64Array()
## How much the paving climbs for each metre to the right. Only where a road joins another on a slope.
var tilt := PackedFloat64Array()
var verge := PackedFloat64Array()
var road_of := PackedInt32Array()
## 1 where segment i is a bridge: its paving hangs over ground that stays as it was.
var bridge := PackedByteArray()

var _near: Dictionary[Vector2i, PackedInt32Array] = {}
var _owned: Dictionary[Vector2i, PackedInt32Array] = {}


func build(field: WorldField) -> void:
	_lay(field, &"valley_highway", Kind.HIGHWAY, &"main_street", &"timber_lodge", _spline([
		Vector2(0, 0), Vector2(40, -600), Vector2(-20, -1250), Vector2(120, -1950), Vector2(260, -2600), Vector2(350, -3150)]))
	_lay(field, &"scrubland_highway", Kind.HIGHWAY, &"main_street", &"desert_rose_motel", _spline([
		Vector2(0, 0), Vector2(700, 60), Vector2(1500, -60), Vector2(2300, 240), Vector2(3000, 350)]))
	var canyon: Array[Vector2] = []
	for i in 11:
		var x := lerpf(WorldField.CANYON_FROM.x, WorldField.CANYON_TO.x, i / 10.0)
		canyon.append(Vector2(x, field.canyon_z(x)))
	_lay(field, &"red_mesa_highway", Kind.HIGHWAY, &"desert_rose_motel", &"airfield", _spline(canyon))
	_lay(field, &"bay_highway", Kind.HIGHWAY, &"main_street", &"kelp_bay_port", _spline([
		Vector2(0, 0), Vector2(60, 800), Vector2(180, 1700), Vector2(330, 2600), Vector2(500, 3450)]))
	_lay(field, &"coast_highway", Kind.HIGHWAY, &"kelp_bay_port", &"lighthouse", _spline(_bluffs(field)))
	_lay(field, &"camp_road", Kind.GRAVEL, &"main_street", &"camp", _spline([
		Vector2(0, 0), Vector2(420, -330), Vector2(700, -850), Vector2(1150, -1450)]))
	_lay(field, &"timber_road", Kind.GRAVEL, &"camp", &"timber_lodge", _spline([
		Vector2(1150, -1450), Vector2(1050, -2050), Vector2(700, -2600), Vector2(350, -3150)]))
	_lay(field, &"lookout_fire_road", Kind.FIRE_ROAD, &"timber_lodge", &"fire_lookout", _switchbacks())
	# Later roads go at the end, so that every road before them keeps its number.
	var city := Vector2(field.poi(&"kelp_bay_city").get("x", 0.0), field.poi(&"kelp_bay_city").get("z", 0.0))
	if city != Vector2.ZERO:
		var turn := _join(field, &"city_turn", &"bay_highway", 305)
		_lay(field, &"city_road", Kind.HIGHWAY, &"city_turn", &"kelp_bay_city", _spline([
			turn, turn + Vector2(150, 22), Vector2(600, 2520), city - Vector2(200, 0), city - Vector2(100, 0), city]))
		var shore := _join(field, &"shore_turn", &"coast_highway", 50)
		_lay(field, &"city_coast_road", Kind.HIGHWAY, &"kelp_bay_city", &"shore_turn", _spline([
			city, city + Vector2(0, 100), city + Vector2(0, 200), Vector2(948, 3000), shore + Vector2(8, -160), shore]))
	var homes := Vector2(field.poi(&"maple_heights").get("x", 0.0), field.poi(&"maple_heights").get("z", 0.0))
	if homes != Vector2.ZERO:
		_lay(field, &"maple_avenue", Kind.HIGHWAY, &"kelp_bay_city", &"maple_heights", _spline([
			city, city - Vector2(0, 100), city - Vector2(0, 200), homes + Vector2(85, 400), homes + Vector2(70, 260), homes + Vector2(58, 170), homes + Vector2(40, 95), homes + Vector2(18, 38), homes]))
		var fork := _join(field, &"maple_turn", &"bay_highway", 233)
		_lay(field, &"maple_road", Kind.HIGHWAY, &"maple_heights", &"maple_turn", _spline([
			homes, homes + Vector2(-26, -30), homes + Vector2(-70, -54), homes + Vector2(-130, -66), homes + Vector2(-210, -62), homes + Vector2(-330, -40), fork + Vector2(150, -20), fork]))
	var farms := Vector2(field.poi(&"millbrook").get("x", 0.0), field.poi(&"millbrook").get("z", 0.0))
	if farms != Vector2.ZERO:
		var ford := _join(field, &"millbrook_turn", &"bay_highway", 80)
		_lay(field, &"millbrook_road", Kind.HIGHWAY, &"millbrook_turn", &"millbrook", _spline([
			ford, ford - Vector2(160, 10), Vector2(-300, 612), Vector2(-433, 604), Vector2(-570, 600), farms + Vector2(400, 0), farms + Vector2(200, 0), farms + Vector2(100, 0), farms]))
	var mine := Vector2(field.poi(&"cinder_ridge").get("x", 0.0), field.poi(&"cinder_ridge").get("z", 0.0))
	if farms != Vector2.ZERO and mine != Vector2.ZERO:
		_lay(field, &"cinder_road", Kind.HIGHWAY, &"millbrook", &"cinder_ridge", _spline([
			farms, farms - Vector2(0, 100), farms - Vector2(0, 210), farms + Vector2(-20, -420), Vector2(-1190, -500), Vector2(-1110, -1050), Vector2(-1100, -1650), Vector2(-1170, -2200), Vector2(-1238, -2580), mine + Vector2(0, 205), mine + Vector2(0, 100), mine]), true)
	var gulch := Vector2(field.poi(&"silver_gulch").get("x", 0.0), field.poi(&"silver_gulch").get("z", 0.0))
	if gulch != Vector2.ZERO:
		# Round the foot of the mesas, as the wagons had to.
		var turn := _join(field, &"gulch_turn", &"red_mesa_highway", 30)
		_lay(field, &"gulch_road", Kind.GRAVEL, &"gulch_turn", &"silver_gulch", _spline([
			turn, turn + Vector2(-14, 110), Vector2(3090, 640), Vector2(2880, 900), Vector2(2730, 1180), Vector2(2720, 1430), Vector2(2830, 1680), Vector2(2990, 1900), Vector2(3130, 2040), gulch - Vector2(176, 0), gulch - Vector2(90, 0), gulch]), true)
	var cove := Vector2(field.poi(&"gull_cove").get("x", 0.0), field.poi(&"gull_cove").get("z", 0.0))
	if cove != Vector2.ZERO:
		# Down the river's far side from the farms, and over its mouth to the harbor: a way round.
		var south := _join(field, &"cove_turn", &"millbrook_road", 124)
		_lay(field, &"cove_road", Kind.HIGHWAY, &"cove_turn", &"gull_cove", _spline([
			south, south + Vector2(6, 110), Vector2(-930, 1000), Vector2(-880, 1500), Vector2(-920, 2000), Vector2(-860, 2500), Vector2(-770, 2950), Vector2(-600, 3230), Vector2(-420, 3390), Vector2(-290, 3490), cove - Vector2(0, 130), cove - Vector2(0, 60), cove]))
		var fork := _join(field, &"cove_fork", &"cove_road", line(&"cove_road")["count"] - 48)
		var shore := _join(field, &"shore_fork", &"bay_highway", 372)
		_lay(field, &"cove_link", Kind.HIGHWAY, &"cove_fork", &"shore_fork", _spline([
			fork, fork + Vector2(60, -90), Vector2(-370, 3140), Vector2(-240, 3090), Vector2(-60, 3060), Vector2(160, 3030), shore - Vector2(110, -20), shore]))
	_index(field)


## Where a road leaves another one partway: point `at` of the line that is there already. It is
## kept with the pads as the place where the new road ends.
func _join(field: WorldField, id: StringName, on: StringName, at: int) -> Vector2:
	var i: int = line(on)["first"] + at
	field.junctions[id] = {"id": id, "x": px[i], "z": pz[i], "inner": 12.0, "outer": 24.0, "height": py[i], "road": on, "point": i}
	return Vector2(px[i], pz[i])


func line(id: StringName) -> Dictionary:
	for road in lines:
		if road["id"] == id:
			return road
	return {}


func point(i: int) -> Vector3:
	return Vector3(px[i], py[i], pz[i])


## Level and to the right of the way the road runs.
func side(i: int) -> Vector3:
	var a := i
	var b := i
	if i > 0 and road_of[i - 1] == road_of[i]:
		a = i - 1
	if i < road_of.size() - 1 and road_of[i + 1] == road_of[i]:
		b = i + 1
	return Vector3(-(pz[b] - pz[a]), 0.0, px[b] - px[a]).normalized()


## Segments whose middle is in this square of the world.
func owned_by(x: float, z: float, size: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	var count := roundi(size / OWNER)
	var from := Vector2i(roundi(x / OWNER), roundi(z / OWNER))
	for j in count:
		for i in count:
			var here := from + Vector2i(i, j)
			if _owned.has(here):
				found.append_array(_owned[here])
	return found


## Metres from the edge of the nearest paving; INF when no road is near.
func gap_at(x: float, z: float) -> float:
	var cell := Vector2i(floori(x / CELL), floori(z / CELL))
	if not _near.has(cell):
		return INF
	var best := INF
	for i in _near[cell]:
		best = minf(best, _gap(i, x, z) - half[i])
	return best


## The kind of road whose paving covers this spot, or -1.
func kind_at(x: float, z: float) -> int:
	for i in _near.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedInt32Array()):
		if _gap(i, x, z) <= half[i]:
			return lines[road_of[i]]["kind"]
	return -1


func _gap(i: int, x: float, z: float) -> float:
	var part := _part(i, x, z)
	var dx := x - px[i] - (px[i + 1] - px[i]) * part
	var dz := z - pz[i] - (pz[i + 1] - pz[i]) * part
	return sqrt(dx * dx + dz * dz)


## How far along segment i this spot is, 0 to 1.
func _part(i: int, x: float, z: float) -> float:
	var dx := px[i + 1] - px[i]
	var dz := pz[i + 1] - pz[i]
	return clampf(((x - px[i]) * dx + (z - pz[i]) * dz) / (dx * dx + dz * dz), 0.0, 1.0)


## Cut and fill. The nearest road sets the level of its paving and verge. Past that, every
## stretch allows a band of heights that widens with distance from it, and the land is held
## inside all the bands at once, so the banks of two switchback legs meet cleanly.
func shape(x: float, z: float, land: float, paved: bool) -> float:
	var cell := Vector2i(floori(x / CELL), floori(z / CELL))
	if not _near.has(cell):
		return land
	var low := -INF
	var high := INF
	var low_gap := 0.0
	var high_gap := 0.0
	var nearest := INF
	var level := land
	var flat := VERGE
	for i in _near[cell]:
		if bridge[i] == 1:
			if paved and _gap(i, x, z) <= half[i]:
				return py[i] + (py[i + 1] - py[i]) * _part(i, x, z)  # No road joins another on a bridge.
			continue
		var ax := px[i]
		var az := pz[i]
		var dx := px[i + 1] - ax
		var dz := pz[i + 1] - az
		var part := clampf(((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz), 0.0, 1.0)
		dx = x - ax - dx * part
		dz = z - az - dz * part
		var far := sqrt(dx * dx + dz * dz)
		var off := far - half[i]
		var bed := py[i] + (py[i + 1] - py[i]) * part
		var even := verge[i] + (verge[i + 1] - verge[i]) * part
		if tilt[i] != 0.0 or tilt[i + 1] != 0.0:
			var ran := Vector2(px[i + 1] - ax, pz[i + 1] - az).normalized()
			var out := clampf(dz * ran.x - dx * ran.y, -half[i] - even, half[i] + even)
			bed += (tilt[i] + (tilt[i + 1] - tilt[i]) * part) * out
		if off < nearest:
			nearest = off
			level = bed
			flat = even
		# The road's own climb is allowed for, or its next stretch would argue with this one.
		var band := BANK * maxf(off - even, 0.0) + STEEPEST * far
		if bed - DROP - band > low:
			low = bed - DROP - band
			low_gap = far
		if bed - DROP + band < high:
			high = bed - DROP + band
			high_gap = far
	if nearest == INF:
		return land
	level -= DROP * smoothstep(0.0, SHOULDER, nearest) if paved else DROP
	if nearest <= flat:
		return level
	# Where two legs still want different ground, the nearer one has more say.
	var bank := clampf(land, low, high) if low <= high else lerpf(high, low, high_gap / (high_gap + low_gap))
	return lerpf(level, bank, smoothstep(flat, flat + 8.0, nearest))


# Laying them out

func _lay(field: WorldField, id: StringName, kind: Kind, from: StringName, to: StringName, path: PackedVector2Array, level := false) -> void:
	var flat := _even(path)
	var count := flat.size()
	var climb := PackedFloat64Array()
	climb.resize(count)
	for i in count:
		climb[i] = field.graded_at(flat[i].x, flat[i].y)
	var over := _bridged(field, flat, climb)
	climb[0] = field.poi(from)["height"]
	climb[-1] = field.poi(to)["height"]
	var last := count
	if level:
		# A place under a steep slope: the climb ends where its pad begins, not in the middle of it.
		var pad := field.poi(to)
		while last > 2 and flat[last - 2].distance_to(Vector2(pad["x"], pad["z"])) < pad["inner"] + 8.0:
			last -= 1
			climb[last - 1] = pad["height"]
	var lean := PackedFloat64Array()
	lean.resize(count)
	var held := _meet(field, from, flat, climb, lean, false)
	last -= _meet(field, to, flat, climb, lean, true)
	climb = climb.slice(0, held) + _ease_climb(climb.slice(held, last), flat[0].distance_to(flat[1]), GRADE[kind]) + climb.slice(last)
	var first := px.size()
	for i in count:
		px.append(flat[i].x)
		py.append(climb[i])
		pz.append(flat[i].y)
		half.append(HALF[kind])
		tilt.append(lean[i])
		verge.append(VERGE + _pullout(kind, i, count) * PULLOUT_WIDE)
		road_of.append(lines.size())
		bridge.append(over[i])
	lines.append({"id": id, "kind": kind, "from": from, "to": to, "first": first, "count": count,
		"length": flat[0].distance_to(flat[1]) * (count - 1)})


## A road that ends on another one lies in that one's slope there, or its level end would stick out
## of it as a ridge. Returns how many of its points before the last of those are settled.
func _meet(field: WorldField, id: StringName, flat: PackedVector2Array, climb: PackedFloat64Array, lean: PackedFloat64Array, at_end: bool) -> int:
	if not field.junctions.has(id):
		return 0
	var on: int = field.junctions[id]["point"]
	var before := maxi(on - 1, 0)
	if road_of[before] != road_of[on]:
		before = on
	var after := on + 1 if on + 1 < px.size() and road_of[on + 1] == road_of[on] else on
	var run := Vector2(px[after] - px[before], pz[after] - pz[before])
	var slope := run.normalized() * (py[after] - py[before]) / run.length()
	var settled := 0
	for k in mini(LEVEL_AGAIN, flat.size() - 1):
		var i := flat.size() - 1 - k if at_end else k
		var way := (flat[mini(i + 1, flat.size() - 1)] - flat[maxi(i - 1, 0)]).normalized()
		lean[i] = slope.dot(Vector2(-way.y, way.x)) * (1.0 - smoothstep(1.0, LEVEL_AGAIN, k))
		var off := flat[i] - Vector2(px[on], pz[on])
		if absf(off.cross(run.normalized())) < half[on] + SHOULDER + 1.5 and settled == k:
			climb[i] = py[on] + slope.dot(off)
			settled += 1
	return maxi(settled - 1, 0)


## Where this road crosses the river. Its survey there goes from bank to bank, not down to the bed.
static func _bridged(field: WorldField, flat: PackedVector2Array, climb: PackedFloat64Array) -> PackedByteArray:
	var over := PackedByteArray()
	over.resize(flat.size())
	var wet := range(1, flat.size() - 1).filter(func(i: int) -> bool:
		return WorldField.has_river(flat[i].y) and absf(flat[i].x - field.river_x(flat[i].y)) < WorldField.RIVER_HALF)
	if wet.is_empty():
		return over
	var middle: int = wet[wet.size() >> 1]
	var from := middle
	var to := middle
	while from > 1 and flat[from].distance_to(flat[middle]) < BRIDGE_REACH:
		from -= 1
	while to < flat.size() - 2 and flat[to].distance_to(flat[middle]) < BRIDGE_REACH:
		to += 1
	var least := field.river_level(flat[middle].y) + BRIDGE_OVER
	for i in range(from, to + 1):
		climb[i] = maxf(lerpf(climb[from], climb[to], float(i - from) / (to - from)), least)
		over[i] = 1 if i < to else 0
	return over


## 1 alongside a gravel pullout, easing to 0 at both ends of it.
static func _pullout(kind: Kind, i: int, count: int) -> float:
	if kind != Kind.HIGHWAY or i < 60 or i > count - 60:
		return 0.0
	var off := absi(i % PULLOUT_EVERY - 75)
	return 1.0 - smoothstep(PULLOUT_STEPS * 0.5, PULLOUT_STEPS + 1.0, off)


func pullout_at(i: int) -> float:
	return (verge[i] - VERGE) / PULLOUT_WIDE


## Hold a climb under a grade while keeping both ends, then round off its changes.
static func _ease_climb(climb: PackedFloat64Array, each: float, grade: float) -> PackedFloat64Array:
	var count := climb.size()
	var rise := grade * each
	for i in range(1, count - 1):
		var low := maxf(climb[0] - rise * i, climb[-1] - rise * (count - 1 - i))
		var high := minf(climb[0] + rise * i, climb[-1] + rise * (count - 1 - i))
		climb[i] = clampf(climb[i], low, high) if low <= high else (low + high) * 0.5
	# The highest line under the land and the lowest one over it both obey the grade, so
	# their mean does too.
	var under := climb.duplicate()
	var over := climb.duplicate()
	for i in range(1, count):
		under[i] = minf(under[i], under[i - 1] + rise)
		over[i] = maxf(over[i], over[i - 1] - rise)
	for i in range(count - 2, -1, -1):
		under[i] = minf(under[i], under[i + 1] + rise)
		over[i] = maxf(over[i], over[i + 1] - rise)
	for i in count:
		climb[i] = (under[i] + over[i]) * 0.5
	for again in 2:
		var before := climb.duplicate()
		for i in range(1, count - 1):
			var reach := mini(6, mini(i, count - 1 - i))
			var sum := 0.0
			for k in range(-reach, reach + 1):
				sum += before[i + k]
			climb[i] = sum / (reach * 2 + 1)
	return climb


## A Catmull-Rom curve through every stop.
static func _spline(stops: Array[Vector2]) -> PackedVector2Array:
	var path := PackedVector2Array([stops[0]])
	for i in stops.size() - 1:
		var before := stops[i - 1] if i > 0 else stops[0] * 2.0 - stops[1]
		var after := stops[i + 2] if i < stops.size() - 2 else stops[-1] * 2.0 - stops[-2]
		for k in range(1, 65):
			path.append(stops[i].cubic_interpolate(stops[i + 1], before, after, k / 64.0))
	return path


## Around the head of the bay, then along the top of its eastern bluffs.
static func _bluffs(field: WorldField) -> Array[Vector2]:
	var stops: Array[Vector2] = [Vector2(500, 3450), Vector2(900, 3420)]
	for z: float in [3850.0, 4200.0, 4550.0, 4850.0]:
		var x := 700.0
		while field.shore_at(x, z, 1.0) < 190.0 and x < 2300.0:
			x += 10.0
		stops.append(Vector2(x, z))
	stops.append(Vector2(2500, 5150))
	return stops


## From the lodge up the even south face of the lookout's mountain, ten legs and a run
## along the top. Corners are true arcs, so a 4x4 can hold them.
static func _switchbacks() -> PackedVector2Array:
	var corners: Array[Vector2] = [Vector2(350, -3150), Vector2(760, -3450), Vector2(1200, -3780)]
	var turns: Array[float] = [0.0, 200.0, 120.0]
	for k in 10:
		corners.append(Vector2(1500.0 + (190.0 if k % 2 == 0 else -190.0), WorldField.LOOKOUT_Z + 800.0 - 80.0 * k))
		turns.append(20.0)
	corners.append(Vector2(1500, WorldField.LOOKOUT_Z))
	var path := PackedVector2Array([corners[0]])
	for i in range(1, corners.size() - 1):
		var into := (corners[i] - corners[i - 1]).normalized()
		var turn := into.angle_to((corners[i + 1] - corners[i]).normalized())
		var from := corners[i] - into * turns[i] * tan(absf(turn) * 0.5)
		var middle := from + into.rotated(PI * 0.5 * signf(turn)) * turns[i]
		var steps := maxi(ceili(absf(turn) * turns[i] / 2.0), 1)
		for k in steps + 1:
			path.append(middle + (from - middle).rotated(turn * k / steps))
	path.append(corners[-1])
	return path


## The same path in even steps, both ends kept.
static func _even(path: PackedVector2Array) -> PackedVector2Array:
	var length := 0.0
	for i in path.size() - 1:
		length += path[i].distance_to(path[i + 1])
	var count := roundi(length / STEP)
	var each := length / count
	var even := PackedVector2Array([path[0]])
	var left := each
	for i in path.size() - 1:
		var at := path[i]
		var gap := at.distance_to(path[i + 1])
		while gap > left and even.size() < count:
			at = at.move_toward(path[i + 1], left)
			gap -= left
			left = each
			even.append(at)
		left -= gap
	even.append(path[-1])
	return even


func _index(field: WorldField) -> void:
	for i in px.size() - 1:
		if road_of[i] != road_of[i + 1]:
			continue
		var middle := Vector2i(floori((px[i] + px[i + 1]) * 0.5 / OWNER), floori((pz[i] + pz[i + 1]) * 0.5 / OWNER))
		_put(_owned, middle, i)
		var reach := _bank_reach(field, i)
		for cz in range(floori((minf(pz[i], pz[i + 1]) - reach) / CELL), floori((maxf(pz[i], pz[i + 1]) + reach) / CELL) + 1):
			for cx in range(floori((minf(px[i], px[i + 1]) - reach) / CELL), floori((maxf(px[i], px[i + 1]) + reach) / CELL) + 1):
				var dx := maxf(maxf(cx * CELL - maxf(px[i], px[i + 1]), minf(px[i], px[i + 1]) - (cx + 1) * CELL), 0.0)
				var dz := maxf(maxf(cz * CELL - maxf(pz[i], pz[i + 1]), minf(pz[i], pz[i + 1]) - (cz + 1) * CELL), 0.0)
				if dx * dx + dz * dz <= reach * reach:
					_put(_near, Vector2i(cx, cz), i)


static func _put(into: Dictionary[Vector2i, PackedInt32Array], key: Vector2i, i: int) -> void:
	if not into.has(key):
		into[key] = PackedInt32Array()
	into[key].append(i)


## How far out this stretch's banks still move the land.
func _bank_reach(field: WorldField, i: int) -> float:
	var out := side(i)
	var reach := 24.0
	for way: float in [-1.0, 1.0]:
		var off := 24.0
		var clear := 0
		while off < REACH and clear < 3:
			var land := field.graded_at(px[i] + out.x * off * way, pz[i] + out.z * off * way)
			if absf(land - py[i]) > BANK * (off - half[i] - verge[i]) - 1.0:
				clear = 0
				reach = maxf(reach, off + 14.0)
			else:
				clear += 1
			off += 14.0
	return reach
