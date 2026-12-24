class_name WorldRoadSplines
extends RefCounted
## Every road of the open world: where it runs, how high it lies, the ground it is cut into,
## and the ribbons and roadside things that are drawn for each chunk.
##
## Roads are written down as a few corners between places. build() then lets each one settle
## sideways onto the easiest ground, rounds it into a smooth curve and gives it a gentle
## height profile. Like WorldField, the result is the same everywhere and read only.

const HIGHWAY := &"highway"
const DIRT := &"dirt_spur"

const STEP := 6.0  # Between two points along a road.
const REACH := 80.0  # How far from its middle a road can move the ground.
const LEVEL_PAD := 3.0  # Level ground beyond the shoulder, so coarse triangles stay under it.
const DITCH := 5.0
const DITCH_DEPTH := 0.65
const PULLOUT := 7.0  # How much wider the right shoulder gets at a pullout.
const PULLOUT_GAP := 75  # Points between pullouts, at least.

const HALF := {HIGHWAY: 5.3, DIRT: 2.7}
const SHOULDER := {HIGHWAY: 1.6, DIRT: 0.7}
const GRADE := {HIGHWAY: 0.085, DIRT: 0.14}

const LIFT := 0.06  # Asphalt above the ground.
const SHOULDER_LIFT := 0.035
const POLE_GAP := 8  # Points between power poles.
const POLE_ASIDE := 6.8
const POLE_TALL := 8.6
const RAIL_DROP := 3.0

const ASPHALT := Color("4A505C")
const GRAVEL := Color("A08E70")
const DIRT_COLOR := Color("A97C4C")
const DIRT_TRACK := Color("8F6538")
const LINE_WHITE := Color("EDEADF")
const LINE_YELLOW := Color("F2AE1C")
const WOOD := Color("7A5438")
const FENCE := Color("9C7148")
const RAIL := Color("C6CCD0")
const STEEL := Color("5C6163")
const WIRE := Color("2A2D33")
const SIGN_GREEN := Color("1F7A4D")
const SIGN_BROWN := Color("7A4A28")

## Drawn first wins at a crossing. A spur starts or ends on a finished road with "join".
const NETWORK: Array[Dictionary] = [
	{"id": &"valley_highway", "type": HIGHWAY, "from": &"main_street", "to": &"timber_lodge", "via": [
		Vector2(10, -190), Vector2(-50, -370), Vector2(60, -520), Vector2(50, -680), Vector2(-60, -790)]},
	{"id": &"pass_highway", "type": HIGHWAY, "from": &"timber_lodge", "to_spot": Vector2(-30, -2160), "sign": "ALPINE PASS", "via": [
		Vector2(-230, -930), Vector2(-150, -1080), Vector2(40, -1130), Vector2(110, -1260), Vector2(20, -1400),
		Vector2(60, -1560), Vector2(-20, -1760), Vector2(30, -1960)]},
	{"id": &"mesa_highway", "type": HIGHWAY, "from": &"main_street", "to": &"desert_rose_motel", "via": [
		Vector2(200, 25), Vector2(410, -35), Vector2(610, -80)]},
	{"id": &"canyon_highway", "type": HIGHWAY, "from": &"desert_rose_motel", "to": &"airfield", "via": [
		Vector2(950, -70), Vector2(1080, 0), Vector2(1200, 95), Vector2(1290, 165)]},
	{"id": &"bay_highway", "type": HIGHWAY, "from": &"main_street", "to": &"kelp_bay_port", "via": [
		Vector2(50, 190), Vector2(30, 390), Vector2(110, 570), Vector2(130, 720)]},
	{"id": &"camp_highway", "type": HIGHWAY, "from": &"main_street", "to": &"camp", "via": [
		Vector2(-190, 20), Vector2(-370, 90)]},
	{"id": &"headland_highway", "type": HIGHWAY, "from": &"kelp_bay_port", "to": &"lighthouse", "via": [
		Vector2(80, 800), Vector2(-60, 850), Vector2(-190, 930), Vector2(-320, 1030), Vector2(-400, 1110)]},
	{"id": &"lookout_trail", "type": DIRT, "join": &"pass_highway", "at": Vector2(20, -1400), "to": &"fire_lookout", "via": [
		Vector2(120, -1380), Vector2(195, -1310), Vector2(235, -1230), Vector2(265, -1160)]},
	{"id": &"camp_trail", "type": DIRT, "from": &"camp", "to": &"timber_lodge", "via": [
		Vector2(-610, -60), Vector2(-540, -260), Vector2(-570, -450), Vector2(-450, -600), Vector2(-370, -760)]},
	{"id": &"foothill_trail", "type": DIRT, "from": &"desert_rose_motel", "join": &"valley_highway", "at": Vector2(50, -690), "via": [
		Vector2(750, -250), Vector2(730, -440), Vector2(640, -610), Vector2(480, -720), Vector2(310, -760), Vector2(170, -730)]},
	{"id": &"coast_trail", "type": DIRT, "from": &"airfield", "to": &"kelp_bay_port", "via": [
		Vector2(1390, 520), Vector2(1200, 660), Vector2(1000, 740), Vector2(790, 800), Vector2(570, 780), Vector2(390, 800)]},
	{"id": &"ferry_trail", "type": DIRT, "from": &"camp", "join": &"headland_highway", "at": Vector2(-320, 1030), "via": [
		Vector2(-600, 330), Vector2(-590, 520), Vector2(-520, 700), Vector2(-430, 860)]},
]


class Route:
	var id := &""
	var type := HIGHWAY
	var half := 0.0
	var shoulder := 0.0
	var step := STEP
	var points := PackedVector2Array()
	var heights := PackedFloat32Array()
	var ditches := PackedFloat32Array()  # How deep the ditch beside the road is.
	var aprons := PackedFloat32Array()  # Extra width at a pullout.
	var settled := PackedFloat32Array()  # Closeness to a place, from 0 to 1.
	var open := PackedByteArray()  # 1 where the road is clear of pads and other roads.
	var from_name := ""
	var to_name := ""

	## Unit direction of travel.
	func along(i: int) -> Vector2:
		return (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()

	## Unit vector to the right of travel.
	func right(i: int) -> Vector2:
		var on := along(i)
		return Vector2(-on.y, on.x)


var routes: Array[Route] = []
var _grid: WorldPolylineGrid
var _runs: Dictionary[Vector2i, PackedInt32Array] = {}  # Chunk -> [route, first, last] of its segments.
var _signs: Dictionary[Vector2i, Array] = {}


# Laying out

func build(field: WorldField) -> void:
	routes.clear()
	_runs.clear()
	_signs.clear()
	_grid = WorldPolylineGrid.new(REACH)
	var plans: Array[Dictionary] = []
	for plan in NETWORK:
		# A world without some of the default places simply lacks the roads to them.
		if (plan.has("from") and field.poi_stamp(plan["from"]).is_empty()) or (plan.has("to") and field.poi_stamp(plan["to"]).is_empty()):
			continue
		if plan.has("join") and not route(plan["join"]):
			continue
		var made := _lay(plan, field)
		routes.append(made)
		plans.append(plan)
		_grid.add_line(made.points)
	for index in routes.size():
		_survey(index, field)
		_index_runs(index)
	for index in routes.size():
		_post_signs(index, plans[index], field)


func route(id: StringName) -> Route:
	for each in routes:
		if each.id == id:
			return each
	return null


func _lay(plan: Dictionary, field: WorldField) -> Route:
	var road := Route.new()
	road.id = plan["id"]
	road.type = plan["type"]
	road.half = HALF[road.type]
	road.shoulder = SHOULDER[road.type]
	var joined := NAN
	var junction := Vector2.ZERO
	if plan.has("join"):
		var main := route(plan["join"])
		var best := INF
		for i in main.points.size():
			var gap := main.points[i].distance_squared_to(plan["at"])
			if gap < best:
				best = gap
				junction = main.points[i]
				joined = main.heights[i]
	var corners := PackedVector2Array()
	if plan.has("from"):
		var stamp := field.poi_stamp(plan["from"])
		corners.append(stamp["center"])
		road.from_name = stamp["name"]
	else:
		corners.append(junction)
	for corner: Vector2 in plan["via"]:
		corners.append(corner)
	if plan.has("to"):
		var stamp := field.poi_stamp(plan["to"])
		corners.append(stamp["center"])
		road.to_name = stamp["name"]
	else:
		corners.append(plan.get("to_spot", junction))
		road.to_name = plan.get("sign", "")
	road.points = WorldPolylineGrid.smooth(_settle(corners, GRADE[road.type], field), STEP)
	var length := 0.0
	for i in road.points.size() - 1:
		length += road.points[i].distance_to(road.points[i + 1])
	road.step = length / (road.points.size() - 1)
	_profile(road, field, joined if not plan.has("from") else NAN, joined if plan.has("from") else NAN)
	return road


## Slide the road sideways onto the path of least resistance: of every way through a fan of
## spots across the plan, take the one with the least climbing, turning and wading.
func _settle(corners: PackedVector2Array, grade: float, field: WorldField) -> PackedVector2Array:
	const ACROSS := 4
	const SLIDE := 15.0
	var coarse := WorldPolylineGrid.smooth(corners, 85.0)
	var count := coarse.size()
	var wide := ACROSS * 2 + 1
	var spots: Array[PackedVector2Array] = []
	var heights: Array[PackedFloat32Array] = []
	for i in count:
		var on := (coarse[mini(i + 1, count - 1)] - coarse[maxi(i - 1, 0)]).normalized()
		var fixed := i == 0 or i == count - 1 or field.poi_clearance_factor(coarse[i].x, coarse[i].y) < 0.5
		var row := PackedVector2Array()
		var tall := PackedFloat32Array()
		for k in range(-ACROSS, ACROSS + 1):
			var spot := coarse[i] + Vector2(-on.y, on.x) * (0.0 if fixed else k * SLIDE)
			row.append(spot)
			tall.append(field.ungraded_height_at(spot.x, spot.y))
		spots.append(row)
		heights.append(tall)
	var costs := PackedFloat32Array()
	costs.resize(wide)
	var came: Array[PackedInt32Array] = []
	for i in range(1, count):
		var next := PackedFloat32Array()
		var back := PackedInt32Array()
		for k in wide:
			var best := INF
			var from := 0
			var here := spots[i][k]
			# Stay out of the water, and near the plan when nothing is gained by leaving it.
			var own := 6.0 * smoothstep(2.5, 0.0, heights[i][k]) + 0.008 * (k - ACROSS) * (k - ACROSS)
			for j in wide:
				var rise := absf(heights[i][k] - heights[i - 1][j]) / here.distance_to(spots[i - 1][j])
				var over := maxf(rise - grade, 0.0)
				var turn := (k - j) * SLIDE / 85.0
				var cost := costs[j] + own + rise * 1.5 + over * over * 90.0 + turn * turn * 5.0
				if cost < best:
					best = cost
					from = j
			next.append(best)
			back.append(from)
		costs = next
		came.append(back)
	var at := ACROSS
	var out := PackedVector2Array()
	for i in range(count - 1, -1, -1):
		out.append(spots[i][at])
		if i > 0:
			at = came[i - 1][at]
	out.reverse()
	return out


## Follow the ground, but smoothly, never steeper than the road allows, level with the pads
## at both ends and dry where it crosses the river on a causeway.
func _profile(road: Route, field: WorldField, first: float, last: float) -> void:
	var count := road.points.size()
	var ground := PackedFloat32Array()
	var dry := PackedFloat32Array()
	var fixed := PackedByteArray()
	for spot in road.points:
		var pad := field.pad_height_at(spot.x, spot.y)
		ground.append(field.ungraded_height_at(spot.x, spot.y) if is_nan(pad) else pad)
		fixed.append(0 if is_nan(pad) else 1)
		var water := field.water_level_at(spot.x, spot.y)
		dry.append(maxf(water + 2.0, WorldField.SEA_LEVEL + 1.6))
	for end: Array in [[0, first], [count - 1, last]]:
		if not is_nan(end[1]):
			ground[end[0]] = end[1]
			fixed[end[0]] = 1
	# Widen each causeway, so the road does not dip right beside the water.
	var causeway := dry.duplicate()
	for i in count:
		for j in range(maxi(i - 3, 0), mini(i + 4, count)):
			causeway[i] = maxf(causeway[i], dry[j])
	var y := ground.duplicate()
	for turn in 200:
		for i in range(1, count - 1):
			if not fixed[i]:
				y[i] = maxf(lerpf((y[i - 1] + y[i + 1]) * 0.5, ground[i], 0.03), causeway[i])
	var grade: float = GRADE[road.type]
	var anchor := -1
	for i in count:
		if fixed[i]:
			if anchor >= 0 and i > anchor + 1:
				grade = maxf(grade, absf(ground[i] - ground[anchor]) / ((i - anchor) * road.step) * 1.04)
			anchor = i
	var most := grade * road.step
	# First within reach of every fixed point, then nowhere too steep: the mean of the
	# highest road below and the lowest road above, which both keep to the grade.
	var low := PackedFloat32Array()
	var high := PackedFloat32Array()
	for i in count:
		low.append(ground[i] if fixed[i] else -INF)
		high.append(ground[i] if fixed[i] else INF)
	_spread(high, most)
	_spread(low, -most)
	for i in count:
		if not fixed[i]:
			y[i] = clampf(y[i], low[i], high[i])
	var under := y.duplicate()
	var over := y.duplicate()
	_spread(under, most)
	_spread(over, -most)
	for i in count:
		if not fixed[i]:
			y[i] = maxf((under[i] + over[i]) * 0.5, causeway[i])
	for turn in 30:
		for i in range(1, count - 1):
			if not fixed[i]:
				y[i] = maxf((y[i - 1] + y[i + 1]) * 0.5, causeway[i])
	road.heights = y


## Limit how fast heights rise away from the low points (most > 0) or fall away from the
## high ones (most < 0).
static func _spread(heights: PackedFloat32Array, most: float) -> void:
	var count := heights.size()
	var way := signf(most)
	for i in range(1, count):
		heights[i] = way * minf(way * heights[i], way * (heights[i - 1] + most))
	for i in range(count - 2, -1, -1):
		heights[i] = way * minf(way * heights[i], way * (heights[i + 1] + most))


## Note where each road is open country, and where a pullout or a ditch belongs.
func _survey(index: int, field: WorldField) -> void:
	var road := routes[index]
	var count := road.points.size()
	for i in count:
		var spot := road.points[i]
		var clear := field.poi_clearance_factor(spot.x, spot.y)
		var alone := true
		var hits := _grid.query(spot.x, spot.y)
		for h in range(0, hits.size(), WorldPolylineGrid.HIT):
			if int(hits[h]) != index and hits[h + 3] < routes[int(hits[h])].half + road.half + 16.0:
				alone = false
		road.settled.append(field.civilization_at(spot.x, spot.y))
		road.ditches.append(DITCH_DEPTH * smoothstep(0.4, 1.0, clear) if field.water_level_at(spot.x, spot.y) == -INF else 0.0)
		road.open.append(1 if alone and clear > 0.3 else 0)
	road.aprons.resize(count)
	if road.type != HIGHWAY:
		return
	var next := 40
	while next < count - 12:
		var free := true
		for i in range(next - 9, next + 10):
			free = free and road.open[i] == 1 and road.settled[i] < 0.72
		if not free:
			next += 6
			continue
		for i in range(next - 6, next + 7):
			road.aprons[i] = PULLOUT * smoothstep(6.0, 3.0, absf(i - next))
		next += PULLOUT_GAP


# Asking

## Ground height with the roads cut in, given the height without them.
func grade(x: float, z: float, natural: float) -> float:
	var hits := _grid.query(x, z)
	if hits.is_empty():
		return natural
	var keep := 1.0
	var total := 0.0
	var weights := 0.0
	var ditch := 0.0
	for h in range(0, hits.size(), WorldPolylineGrid.HIT):
		var road := routes[int(hits[h])]
		var i := int(hits[h + 1])
		var part := hits[h + 2]
		var gap := hits[h + 3]
		var y := lerpf(road.heights[i], road.heights[i + 1], part)
		var level := road.half + road.shoulder + LEVEL_PAD + lerpf(road.aprons[i], road.aprons[i + 1], part)
		var dip := 0.0
		var pull := 1.0
		if gap > level:
			# The bigger the cut or fill, the wider the bank, so it never becomes a wall.
			var bank := clampf(9.0 + 2.3 * absf(natural - y), 9.0, REACH - level - 1.0)
			pull = smoothstep(level + bank, level, gap)
			var out := (gap - level) / DITCH
			if out < 1.0:
				dip = lerpf(road.ditches[i], road.ditches[i + 1], part) * 16.0 * out * out * (1.0 - out) * (1.0 - out)
		if pull <= 0.0:
			continue
		# Where two roads meet, each keeps its own surface and they share the ground between.
		var close := 0.5 + maxf(gap - road.half * 0.5, 0.0)
		var weight := pull / (close * close * close)
		total += y * weight
		weights += weight
		ditch = ditch * (1.0 - pull) + dip * keep
		keep *= 1.0 - pull
	return lerpf(total / weights, natural, keep) - ditch if weights > 0.0 else natural


## The nearest road within REACH. Without one, "distance" is INF and "type" is empty.
func sample_road_influence(x: float, z: float) -> Dictionary:
	var hits := _grid.query(x, z)
	var best := INF
	var at := -1
	for h in range(0, hits.size(), WorldPolylineGrid.HIT):
		var edge := hits[h + 3] - routes[int(hits[h])].half
		if edge < best:
			best = edge
			at = h
	if at < 0:
		return {"distance": INF, "height": 0.0, "width": 0.0, "shoulder": 0.0, "type": &"", "tangent": Vector2.ZERO, "route": &"", "along": 0.0}
	var road := routes[int(hits[at])]
	var i := int(hits[at + 1])
	return {
		"distance": hits[at + 3],  # From the middle of the road.
		"height": lerpf(road.heights[i], road.heights[i + 1], hits[at + 2]),
		"width": road.half * 2.0,
		"shoulder": road.shoulder + lerpf(road.aprons[i], road.aprons[i + 1], hits[at + 2]),
		"type": road.type,
		"tangent": (road.points[i + 1] - road.points[i]).normalized(),
		"route": road.id,
		"along": (i + hits[at + 2]) * road.step,
	}


## How far a spot is from the outer edge of the nearest shoulder. Negative on the road, INF
## when no road is near. The quick question for anything that must keep off the roads.
func edge_gap(x: float, z: float) -> float:
	var hits := _grid.query(x, z)
	var best := INF
	for h in range(0, hits.size(), WorldPolylineGrid.HIT):
		var road := routes[int(hits[h])]
		var i := int(hits[h + 1])
		best = minf(best, hits[h + 3] - road.half - road.shoulder - lerpf(road.aprons[i], road.aprons[i + 1], hits[h + 2]))
	return best


# Drawing. Everything below only fills arrays, so it can run on a worker thread.

## What a chunk needs for its roads: "surface" and "roadside" brushes in chunk space (null
## when headless), "solids" as [Transform3D, size] boxes to bump into, and "signs" to letter.
func build_chunk(chunk: Vector2i, field: WorldField, visual := true, dressed := true) -> Dictionary:
	var out := {"surface": null, "roadside": null, "solids": [], "signs": []}
	var runs := _runs_in(chunk)
	if runs.is_empty():
		return out
	var origin := Vector3(chunk.x, 0, chunk.y) * WorldField.CHUNK
	var surface := WorldMeshBrush.new() if visual else null
	var roadside := WorldMeshBrush.new() if visual and dressed else null
	for r in range(0, runs.size(), 3):
		if surface:
			_ribbon(runs[r], runs[r + 1], runs[r + 2], field, origin, surface)
		if dressed:
			_dress(runs[r], runs[r + 1], runs[r + 2], field, origin, roadside, out["solids"])
	if dressed:
		for sign_post: Dictionary in _signs.get(chunk, []):
			_sign(sign_post, field, origin, roadside, out["solids"], out["signs"])
	out["surface"] = surface
	out["roadside"] = roadside
	return out


## Just the road mesh of a chunk, for tools and tests.
func build_chunk_mesh(chunk: Vector2i, field: WorldField) -> ArrayMesh:
	var surface: WorldMeshBrush = build_chunk(chunk, field, true, false)["surface"]
	return surface.commit() if surface else ArrayMesh.new()


## A segment belongs to the chunk its first point is in.
func _runs_in(chunk: Vector2i) -> PackedInt32Array:
	return _runs.get(chunk, PackedInt32Array())


func _index_runs(index: int) -> void:
	var points := routes[index].points
	for i in points.size() - 1:
		var chunk := WorldField.chunk_of(points[i].x, points[i].y)
		var runs := _runs_in(chunk)
		var end := runs.size()
		if end > 0 and runs[end - 3] == index and runs[end - 1] == i - 1:
			runs[end - 1] = i
		else:
			runs.append_array([index, i, i])
		_runs[chunk] = runs


static func _spot(field: WorldField, at: Vector2, up: float, origin: Vector3) -> Vector3:
	return Vector3(at.x, field.height_at(at.x, at.y) + up, at.y) - origin


## Points across the road at one station: skirt, shoulder, edge, middle, edge, shoulder, skirt.
func _section(road: Route, i: int, lower: float, field: WorldField, origin: Vector3) -> PackedVector3Array:
	var side := road.right(i)
	var middle := road.points[i]
	var left_out := middle - side * (road.half + road.shoulder)
	var right_out := middle + side * (road.half + road.shoulder + road.aprons[i])
	var section := PackedVector3Array()
	section.append(_spot(field, left_out - side * 0.7, -0.35, origin))
	section.append(_spot(field, left_out, SHOULDER_LIFT - lower, origin))
	for u: float in [-1.0, -0.62, -0.25, 0.25, 0.62, 1.0]:
		section.append(_spot(field, middle + side * road.half * u, LIFT - lower, origin))
	section.append(_spot(field, right_out, SHOULDER_LIFT - lower, origin))
	section.append(_spot(field, right_out + side * 0.7, -0.35, origin))
	return section


func _ribbon(index: int, first: int, last: int, field: WorldField, origin: Vector3, brush: WorldMeshBrush) -> void:
	var road := routes[index]
	var lower := index * 0.002
	var edge := GRAVEL if road.type == HIGHWAY else DIRT_COLOR.lightened(0.08)
	var strips: Array[Color] = [edge, edge]
	if road.type == HIGHWAY:
		strips.append_array([ASPHALT, ASPHALT, ASPHALT, ASPHALT, ASPHALT])
	else:
		strips.append_array([DIRT_COLOR, DIRT_TRACK, DIRT_COLOR, DIRT_TRACK, DIRT_COLOR])
	strips.append_array([edge, edge])
	var before := _section(road, first, lower, field, origin)
	for i in range(first, last + 1):
		var after := _section(road, i + 1, lower, field, origin)
		for s in strips.size():
			brush.quad(before[s], after[s], after[s + 1], before[s + 1], strips[s])
		if road.type == HIGHWAY and not _crossed(index, i) and not _crossed(index, i + 1):
			_paint_lines(road, i, before, after, brush)
		before = after


## Solid white edges, and a yellow middle: dashed, or doubled where passing is unsafe.
func _paint_lines(road: Route, i: int, before: PackedVector3Array, after: PackedVector3Array, brush: WorldMeshBrush) -> void:
	var up := Vector3(0, 0.02, 0)
	for u: float in [0.93, -0.93]:
		_line(before, after, u, 0.09, 0.0, 1.0, up, LINE_WHITE, brush, road.half)
	var bend := absf(road.along(maxi(i - 2, 0)).angle_to(road.along(mini(i + 3, road.points.size() - 1))))
	if bend > 0.16:
		for u: float in [0.035, -0.035]:
			_line(before, after, u, 0.07, 0.0, 1.0, up, LINE_YELLOW, brush, road.half)
	elif i % 2 == 0:
		_line(before, after, 0.0, 0.09, 0.0, 0.62, up, LINE_YELLOW, brush, road.half)


## `u` is from -1 to 1 across the asphalt; `wide` is half the line's width in metres.
func _line(before: PackedVector3Array, after: PackedVector3Array, u: float, wide: float, from: float, to: float, up: Vector3, color: Color, brush: WorldMeshBrush, half: float) -> void:
	var corners: Array[Vector3] = []
	for spot: Array in [[from, -1.0], [to, -1.0], [to, 1.0], [from, 1.0]]:
		var across: float = u + spot[1] * wide / half
		corners.append(_across(before, across).lerp(_across(after, across), spot[0]) + up)
	brush.quad(corners[0], corners[1], corners[2], corners[3], color)


## The asphalt's surface at a point across a section. See _section().
static func _across(section: PackedVector3Array, u: float) -> Vector3:
	if u < -0.62:
		return section[2].lerp(section[3], (u + 1.0) / 0.38)
	if u > 0.62:
		return section[6].lerp(section[7], (u - 0.62) / 0.38)
	return section[4].lerp(section[5], (u + 0.25) / 0.5)


## Whether another road runs over this point, where lines would only make a mess.
func _crossed(index: int, i: int) -> bool:
	var road := routes[index]
	if road.open[i]:
		return false
	var hits := _grid.query(road.points[i].x, road.points[i].y)
	for h in range(0, hits.size(), WorldPolylineGrid.HIT):
		if int(hits[h]) != index and hits[h + 3] < routes[int(hits[h])].half + road.half:
			return true
	return false


# Roadside

func _dress(index: int, first: int, last: int, field: WorldField, origin: Vector3, brush: WorldMeshBrush, solids: Array) -> void:
	var road := routes[index]
	for i in range(first, last + 1):
		if _pole_at(road, i):
			_pole(road, i, field, origin, brush, solids)
		for side: float in [-1.0, 1.0]:
			if _railed(road, i, side, field):
				_guardrail(road, i, side, field, origin, brush, solids)
		if _fenced(road, i, field):
			_fence(road, i, field, origin, brush, solids)
		if road.aprons[i] >= PULLOUT and road.aprons[i + 1] >= PULLOUT:
			_curb(road, i, field, origin, brush, solids)


static func _pole_at(road: Route, i: int) -> bool:
	return road.type == HIGHWAY and i % POLE_GAP == 4 and i < road.points.size() and road.open[i] == 1 and road.settled[i] > 0.14


## Along the left side, out of the way of the pullouts.
func _pole_foot(road: Route, i: int, field: WorldField, origin: Vector3) -> Vector3:
	return _spot(field, road.points[i] - road.right(i) * (road.half + road.shoulder + POLE_ASIDE), 0.0, origin)


func _pole(road: Route, i: int, field: WorldField, origin: Vector3, brush: WorldMeshBrush, solids: Array) -> void:
	var foot := _pole_foot(road, i, field, origin)
	solids.append([Transform3D(Basis(), foot + Vector3(0, POLE_TALL * 0.5, 0)), Vector3(0.36, POLE_TALL, 0.36)])
	if not brush:
		return
	var arm := road.right(i)
	var across := Vector3(arm.x, 0, arm.y)
	brush.cone(Transform3D(Basis(), foot - Vector3(0, 0.5, 0)), 0.2, 0.14, POLE_TALL + 0.5, 6, WOOD)
	var bar := foot + Vector3(0, POLE_TALL - 0.7, 0)
	brush.beam(bar - across * 1.25, bar + across * 1.25, 0.14, 0.18, WOOD.darkened(0.15))
	for u: float in [-1.1, 0.0, 1.1]:
		brush.cone(Transform3D(Basis(), bar + across * u + Vector3(0, 0.09, 0)), 0.07, 0.05, 0.22, 5, Color("4F8C88"))
	if not _pole_at(road, i + POLE_GAP):
		return
	var next := _pole_foot(road, i + POLE_GAP, field, origin) + Vector3(0, POLE_TALL - 0.7, 0)
	var arm_next := road.right(i + POLE_GAP)
	for u: float in [-1.1, 0.0, 1.1]:
		var from := bar + across * u + Vector3(0, 0.3, 0)
		var to := next + Vector3(arm_next.x, 0, arm_next.y) * u + Vector3(0, 0.3, 0)
		var last := from
		for s in range(1, 7):
			var t := s / 6.0
			var here := from.lerp(to, t) - Vector3(0, 1.1 * 4.0 * t * (1.0 - t), 0)
			brush.beam(last, here, 0.045, 0.045, WIRE)
			last = here


## Whether the ground beside a road falls away steeply here or one point either way.
func _railed(road: Route, i: int, side: float, field: WorldField) -> bool:
	if road.type != HIGHWAY:
		return false
	for j in range(maxi(i - 1, 0), mini(i + 3, road.points.size())):
		if road.open[j] == 0:
			return false
	for j in range(maxi(i - 1, 0), mini(i + 3, road.points.size())):
		var out := road.points[j] + road.right(j) * side * (_edge(road, j, side) + 21.0)
		if field.height_at(out.x, out.y) < road.heights[j] - RAIL_DROP:
			return true
	return false


static func _edge(road: Route, i: int, side: float) -> float:
	return road.half + road.shoulder + (road.aprons[i] if side > 0.0 else 0.0)


func _guardrail(road: Route, i: int, side: float, field: WorldField, origin: Vector3, brush: WorldMeshBrush, solids: Array) -> void:
	var from := _spot(field, road.points[i] + road.right(i) * side * (_edge(road, i, side) + 0.7), 0.0, origin)
	var to := _spot(field, road.points[i + 1] + road.right(i + 1) * side * (_edge(road, i + 1, side) + 0.7), 0.0, origin)
	var up := Vector3(0, 0.66, 0)
	solids.append([WorldMeshBrush.beam_place(from + up * 0.6, to + up * 0.6), Vector3(0.16, 0.9, from.distance_to(to))])
	if not brush:
		return
	brush.beam(from + up + Vector3(0, 0.09, 0), to + up + Vector3(0, 0.09, 0), 0.1, 0.13, RAIL)
	brush.beam(from + up - Vector3(0, 0.09, 0), to + up - Vector3(0, 0.09, 0), 0.1, 0.13, RAIL)
	brush.beam(from + up, to + up, 0.05, 0.14, RAIL.darkened(0.25))
	for t: float in [0.0, 0.5]:
		brush.box(Transform3D(Basis(), from.lerp(to, t) + Vector3(0, 0.3, 0)), Vector3(0.14, 1.0, 0.14), STEEL)


## Pasture fences near the towns of the valley, with gaps.
func _fenced(road: Route, i: int, field: WorldField) -> bool:
	if road.settled[i] < 0.42 or (i / 13 + 3) % 4 == 0:
		return false
	for j in [i, i + 1]:
		if road.open[j] == 0 or road.aprons[j] > 0.0:
			return false
		var spot := road.points[j] + road.right(j) * (_edge(road, j, 1.0) + 9.5)
		if edge_gap(spot.x, spot.y) < 7.0 or field.water_level_at(spot.x, spot.y) > -INF:
			return false
	return field.weights_at(road.points[i].x, road.points[i].y).x > 0.6


func _fence(road: Route, i: int, field: WorldField, origin: Vector3, brush: WorldMeshBrush, solids: Array) -> void:
	var from := _spot(field, road.points[i] + road.right(i) * (_edge(road, i, 1.0) + 9.5), 0.0, origin)
	var to := _spot(field, road.points[i + 1] + road.right(i + 1) * (_edge(road, i + 1, 1.0) + 9.5), 0.0, origin)
	solids.append([WorldMeshBrush.beam_place(from + Vector3(0, 0.6, 0), to + Vector3(0, 0.6, 0)), Vector3(0.14, 1.2, from.distance_to(to))])
	if not brush:
		return
	for up: float in [0.45, 0.95]:
		brush.beam(from + Vector3(0, up, 0), to + Vector3(0, up, 0), 0.07, 0.16, FENCE)
	for t: float in [0.0, 0.5]:
		brush.box(Transform3D(Basis(), from.lerp(to, t) + Vector3(0, 0.5, 0)), Vector3(0.16, 1.5, 0.16), FENCE.darkened(0.18))


## Logs along the outer edge of a pullout.
func _curb(road: Route, i: int, field: WorldField, origin: Vector3, brush: WorldMeshBrush, solids: Array) -> void:
	if _railed(road, i, 1.0, field):
		return
	var out := _edge(road, i, 1.0) - 0.7
	var from := _spot(field, road.points[i] + road.right(i) * out, 0.24, origin)
	var to := _spot(field, road.points[i + 1] + road.right(i + 1) * out, 0.24, origin).lerp(from, 0.22)
	solids.append([WorldMeshBrush.beam_place(from, to), Vector3(0.45, 0.5, from.distance_to(to))])
	if brush:
		brush.beam(from, to, 0.42, 0.46, FENCE)


# Signs

func _post_signs(index: int, plan: Dictionary, field: WorldField) -> void:
	var road := routes[index]
	var count := road.points.size()
	var length := (count - 1) * road.step
	var highway := road.type == HIGHWAY
	# At each end: one for whoever is leaving, one for whoever is arriving.
	for way: int in [1, -1]:
		var start := 0 if way > 0 else count - 1
		var ahead := road.to_name if way > 0 else road.from_name
		var behind := road.from_name if way > 0 else road.to_name
		var i := start
		while i >= 0 and i < count and road.open[i] == 0:
			i += way
		i += way * 3
		if i < 8 or i > count - 9:
			continue
		if ahead:
			_place_sign(index, i, way, ahead, "%.1f KM" % maxf(0.1, snappedf(length / 1000.0, 0.1)), SIGN_GREEN if highway else SIGN_BROWN)
		if behind:
			_place_sign(index, i + way * 7, -way, behind, "", SIGN_GREEN if highway else SIGN_BROWN)
	if not highway:
		return
	# One at each border between regions, facing both ways.
	var titles := {WorldField.RURAL: "RURAL VALLEY", WorldField.MOUNTAIN: "ROCKY MOUNTAIN PASS", WorldField.MESA: "RED MESA DESERT", WorldField.COAST: "COASTAL HARBOR"}
	var region := field.dominant_biome(road.points[0].x, road.points[0].y)
	var last := -100
	for i in range(1, count):
		var here := field.dominant_biome(road.points[i].x, road.points[i].y)
		if here != region and road.open[i] and i - last > 40 and i < count - 9 and i > 8:
			_place_sign(index, i, 1, titles[here], "ENTERING", SIGN_BROWN)
			_place_sign(index, i, -1, titles[region], "ENTERING", SIGN_BROWN)
			last = i
		region = here


## `way` is the direction of the traffic that reads it, which has it on its right.
func _place_sign(index: int, i: int, way: int, title: String, note: String, color: Color) -> void:
	var road := routes[index]
	# Move on from a pullout, whose gravel would run round the post.
	while way > 0 and i < road.points.size() - 9 and road.aprons[i] > 0.0:
		i += 1
	var spot := road.points[i] + road.right(i) * way * (_edge(road, i, way) + 2.6)
	var chunk := WorldField.chunk_of(spot.x, spot.y)
	var here: Array = _signs.get(chunk, [])
	here.append({"spot": spot, "along": road.along(i) * way, "title": title, "note": note, "color": color, "small": road.type != HIGHWAY})
	_signs[chunk] = here


func _sign(info: Dictionary, field: WorldField, origin: Vector3, brush: WorldMeshBrush, solids: Array, letters: Array) -> void:
	var foot := _spot(field, info["spot"], 0.0, origin)
	var along: Vector2 = info["along"]
	# Local +z faces the oncoming reader.
	var turn := Basis.looking_at(Vector3(along.x, 0, along.y), Vector3.UP)
	var scale := 0.62 if info["small"] else 1.0
	var size := Vector3(4.6, 1.7 if info["note"] else 1.2, 0.1) * scale
	var middle := foot + Vector3(0, 2.0 * scale + size.y * 0.5, 0)
	solids.append([Transform3D(turn, middle - Vector3(0, scale, 0)), Vector3(size.x * 0.75, size.y + 2.0 * scale, 0.3)])
	if not brush:
		return
	for u: float in [-0.34, 0.34]:
		brush.box(Transform3D(turn, foot + turn.x * size.x * u + Vector3(0, middle.y - foot.y, 0) * 0.5 - turn.z * 0.1), Vector3(0.14, middle.y - foot.y + size.y * 0.8, 0.12), STEEL if not info["small"] else WOOD)
	brush.box(Transform3D(turn, middle), size + Vector3(0.14, 0.14, -0.03), LINE_WHITE)
	brush.box(Transform3D(turn, middle + turn.z * 0.03), size, info["color"])
	brush.box(Transform3D(turn, middle - turn.z * 0.05), size, STEEL.lightened(0.2))
	letters.append({"place": Transform3D(turn, middle + turn.z * 0.1), "title": info["title"], "note": info["note"], "scale": scale, "wide": size.x})
