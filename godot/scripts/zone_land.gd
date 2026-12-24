extends "res://scripts/zone_builder.gd"

## The countryside of the first zone: where the roads run, the ground they lie on and the
## woods between them. Every road is level, straight or a clean arc, and its solid surface
## is one flat plane, so anything on wheels can take it at speed.
##
## Places on the map are Vector2(x, z), with north towards -z.

const Regions := preload("res://scripts/world_regions.gd")

const RADIUS := 480.0
const GRID := 6.0
const LIFT := 0.3
const DECK := 0.03  # Height of every paved surface.
const LEVEL := 14.0  # The ground is level this far from the middle of a road.
const VERGE := 1.6

const HIGHWAY := 5.3  # Half the paved width: two lanes and their hard shoulders.
const LANE := 3.6
const EDGE_LINE := 1.55  # From the edge of the paving to the white line.
const BEND := 90.0

## The outer loop, clockwise. Corners are rounded with BEND.
const LOOP: Array[Vector2] = [
	Vector2(-190, -235), Vector2(60, -285), Vector2(265, -160), Vector2(265, 130),
	Vector2(130, 275), Vector2(-160, 250), Vector2(-285, 90), Vector2(-285, -110),
]
const CROSSROADS := Vector2(-50, 0)
## Ground that Rocky Mountain Pass draws instead of this zone. Its edges lie on the grid.
const NORTH_BORDER := Rect2(-240, -1164, 480, 768)
const TOWN := [Vector2(-96, 4), Vector2(112, 0)]
## Level ground for buildings beside the roads.
const PADS: Array[Rect2] = [
	Rect2(-46, 92, 58, 72),  # Gas station
	Rect2(-152, -186, 98, 92),  # Barn
]

const ASPHALT := Color("454A54")
const GRAVEL := Color("8E7B5A")
const DIRT := Color("8F6C43")
const LINE_WHITE := Color("DEDBCF")
const LINE_YELLOW := Color("E8A512")
const BARK := Color("6B4A35")
const PINE := [Color("1C4A2C"), Color("235A33"), Color("2C6B39"), Color("3A7F42")]
const LEAF := [Color("3C7A2C"), Color("4F8F31"), Color("679F38")]


## One road, as straight and curved pieces laid end to end.
class Road:
	var label := ""
	var half := HIGHWAY
	var top := DECK
	var closed := false
	var length := 0.0
	var pieces: Array[Dictionary] = []

	func _init(named: String, corners: Array, width: float, height: float, loop := false) -> void:
		label = named
		half = width
		top = height
		closed = loop
		var count := corners.size()
		var last: Vector2 = corners[0]
		if loop:
			last = _bend(corners[-1], corners[0], corners[1])["to"]
		for i in range(1, count + (1 if loop else 0)):
			var corner: Vector2 = corners[i % count]
			if not loop and i == count - 1:
				_line(last, corner)
				break
			var arc := _bend(corners[i - 1], corner, corners[(i + 1) % count])
			_line(last, arc["from"])
			arc["start"] = length
			length += arc["length"]
			pieces.append(arc)
			last = arc["to"]

	func _line(from: Vector2, to: Vector2) -> void:
		pieces.append({"from": from, "to": to, "along": (to - from).normalized(), "length": from.distance_to(to), "start": length})
		length += from.distance_to(to)

	static func _bend(before: Vector2, corner: Vector2, after: Vector2) -> Dictionary:
		var into := (corner - before).normalized()
		var out := (after - corner).normalized()
		var turn := into.angle_to(out)
		var back := BEND * tan(absf(turn) * 0.5)
		var from := corner - into * back
		var middle := from + into.rotated(PI * 0.5 * signf(turn)) * BEND
		return {"from": from, "to": corner + out * back, "middle": middle, "first": (from - middle).angle(), "turn": turn, "length": BEND * absf(turn)}

	func piece_at(s: float) -> Dictionary:
		s = fposmod(s, length) if closed else clampf(s, 0.0, length)
		for piece in pieces:
			if s <= piece["start"] + piece["length"]:
				return piece
		return pieces[-1]

	## Place and direction this far along.
	func at(s: float) -> Transform2D:
		s = fposmod(s, length) if closed else clampf(s, 0.0, length)
		var piece := piece_at(s)
		var on: float = s - piece["start"]
		if not piece.has("middle"):
			return Transform2D(piece["along"].angle(), piece["from"] + piece["along"] * on)
		var side := signf(piece["turn"])
		var angle: float = piece["first"] + on / BEND * side
		return Transform2D(angle + PI * 0.5 * side, piece["middle"] + Vector2.from_angle(angle) * BEND)

	func gap(spot: Vector2) -> float:
		var best := INF
		for piece in pieces:
			if not piece.has("middle"):
				best = minf(best, spot.distance_squared_to(Geometry2D.get_closest_point_to_segment(spot, piece["from"], piece["to"])))
				continue
			var out: Vector2 = spot - piece["middle"]
			var turned_by := angle_difference(piece["first"], out.angle()) * signf(piece["turn"])
			if turned_by >= 0.0 and turned_by <= absf(piece["turn"]):
				best = minf(best, pow(out.length() - BEND, 2.0))
		return sqrt(best)

	## How far along the road is closest to a spot.
	func along(spot: Vector2) -> float:
		var best := INF
		var found := 0.0
		for piece in pieces:
			var on := 0.0
			var gap_here := INF
			if piece.has("middle"):
				var out: Vector2 = spot - piece["middle"]
				var turned_by := angle_difference(piece["first"], out.angle()) * signf(piece["turn"])
				if turned_by < 0.0 or turned_by > absf(piece["turn"]):
					continue
				on = turned_by * BEND
				gap_here = absf(out.length() - BEND)
			else:
				on = clampf((spot - piece["from"]).dot(piece["along"]), 0.0, piece["length"])
				gap_here = spot.distance_to(piece["from"] + piece["along"] * on)
			if gap_here < best:
				best = gap_here
				found = piece["start"] + on
		return found


var ground_body: StaticBody3D
var loop_road: Road
var north_south: Road
var main_street: Road
var mill_lane: Road
var pass_approach: Road
var desert_approach: Road
var harbor_approach: Road
var roads: Array[Road] = []
var streamer: Node  # The regions beyond this one. See region_streamer.gd.
var paved: Array[Rect2] = []  # Lots, level with the roads.
var plots: Array[Vector3] = []  # Level ground for houses: x, z and how far it reaches.

var _heights := PackedFloat32Array()
var _levels := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()
# Details nobody can bump into draw from their own dice, so adding one never moves a tree,
# a wreck or anything else that every game and server must agree on.
var _dress := RandomNumberGenerator.new()
var _rough := FastNoiseLite.new()
var _side := int(RADIUS * 2.0 / GRID) + 1


func _init() -> void:
	_rng.seed = 41
	_dress.seed = 97
	_rough.seed = 5
	_rough.frequency = 0.012
	_rough.fractal_octaves = 4
	loop_road = Road.new("loop", LOOP, HIGHWAY, DECK, true)
	north_south = Road.new("north-south", [_on_loop(CROSSROADS.x, -1.0), _on_loop(CROSSROADS.x, 1.0)], HIGHWAY, DECK - 0.003)
	main_street = Road.new("main street", [Vector2(-66, 0), Vector2(LOOP[2].x, 0)], HIGHWAY, DECK - 0.006)
	mill_lane = Road.new("mill lane", [Vector2(57, 0), _on_loop(57.0, 1.0)], LANE, DECK - 0.009)
	pass_approach = Road.new("pass approach", [_on_loop(CROSSROADS.x, -1.0), Vector2(CROSSROADS.x, NORTH_BORDER.end.y)], HIGHWAY, DECK - 0.003)
	desert_approach = Road.new("desert approach", [Regions.EAST_STREET, Regions.DESERT_WEST], HIGHWAY, DECK - 0.003)
	harbor_approach = Road.new("harbor approach", [Regions.SOUTH_LOOP, Regions.HARBOR_NORTH], HIGHWAY, DECK - 0.003)
	roads = [loop_road, north_south, main_street, mill_lane, pass_approach, desert_approach, harbor_approach]


## Where the loop crosses a north-south line, on its north (-1) or south (1) side.
static func _on_loop(x: float, side: float) -> Vector2:
	for i in LOOP.size():
		var a := LOOP[i]
		var b := LOOP[(i + 1) % LOOP.size()]
		if signf(a.y) == side and signf(b.y) == side and (a.x - x) * (b.x - x) <= 0.0:
			return a.lerp(b, (x - a.x) / (b.x - a.x))
	return Vector2(x, 0)


# Ground

static func _between(spot: Vector2, a: Vector2, b: Vector2) -> float:
	return spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, a, b))


static func _outside(area: Rect2, spot: Vector2) -> float:
	var off := (spot - area.get_center()).abs() - area.size * 0.5
	return Vector2(maxf(off.x, 0.0), maxf(off.y, 0.0)).length() + minf(maxf(off.x, off.y), 0.0)


func road_gap(spot: Vector2) -> float:
	var best := INF
	for road in roads:
		best = minf(best, road.gap(spot))
	return best


func _on_lot(spot: Vector2) -> bool:
	for area in paved:
		if area.has_point(spot):
			return true
	return false


func on_deck(spot: Vector2) -> bool:
	var beyond := region_over(spot.x, spot.y)
	if beyond:
		return beyond.on_deck(spot)
	if _on_lot(spot):
		return true
	for road in roads:
		if road.gap(spot) < road.half:
			return true
	return false


## How far a spot is from the nearest road's level strip, the town or a building plot.
func _level_gap(spot: Vector2) -> float:
	var gap := minf(road_gap(spot) - LEVEL, _between(spot, TOWN[0], TOWN[1]) - 40.0)
	for area in PADS:
		gap = minf(gap, _outside(area, spot))
	for plot in plots:
		gap = minf(gap, spot.distance_to(Vector2(plot.x, plot.y)) - plot.z)
	return gap


## Level along the roads, then rolling grass, then a ring of wooded hills.
func _shape(spot: Vector2, level: float) -> float:
	var out := spot.length()
	var tall := 0.5 + 0.5 * _rough.get_noise_2dv(spot)
	var ridge := _rough.get_noise_2d(spot.x * 0.55 + 300.0, spot.y * 0.55)
	var high := smoothstep(0.0, 48.0, level) * tall * 8.0
	high += smoothstep(4.0, 62.0, level) * smoothstep(296.0, 382.0, out + ridge * 30.0) * (18.0 + 14.0 * ridge)
	# The hills run on into Rocky Mountain Pass, and fall away to the plains everywhere else.
	var north := smoothstep(-318.0, -384.0, spot.y) * smoothstep(300.0, 240.0, absf(spot.x))
	return lerpf(high, -16.0, smoothstep(385.0, RADIUS, out) * (1.0 - north))


## The ground this zone would have at a spot, for a region that carries on from it.
## `gap` is how far that region's own road is.
func soil_height(spot: Vector2, gap: float) -> float:
	return _shape(spot, minf(_level_gap(spot), gap - LEVEL))


## The ground anyone stands on.
func height_at(x: float, z: float) -> float:
	return _on_plane(ground_plane(x, z), x, z)


## The region that has the ground here instead of this zone, or null.
func region_over(x: float, z: float) -> Node3D:
	return streamer.region_over(x, z) if streamer else null


## The surface to stand on from a spot, which on a bridge depends on how high it is.
func footing(spot: Vector3) -> Plane:
	var beyond := region_over(spot.x, spot.z)
	return beyond.footing(spot) if beyond else ground_plane(spot.x, spot.z)


static func _on_plane(under: Plane, x: float, z: float) -> float:
	return (under.d - under.normal.x * x - under.normal.z * z) / under.normal.y


func _level_at(spot: Vector2) -> float:
	var where := (spot + Vector2.ONE * RADIUS) / GRID
	var column := clampi(int(where.x), 0, _side - 2)
	var row := clampi(int(where.y), 0, _side - 2)
	var part := where - Vector2(column, row)
	var first := row * _side + column
	return lerpf(lerpf(_levels[first], _levels[first + 1], part.x), lerpf(_levels[first + _side], _levels[first + _side + 1], part.x), part.y)


## The surface under a spot, as a plane in the zone's space: paving, or the drawn triangle.
func ground_plane(x: float, z: float) -> Plane:
	var beyond := region_over(x, z)
	if beyond:
		return beyond.ground_plane(x, z)
	return Plane(Vector3.UP, DECK) if on_deck(Vector2(x, z)) else _soil_plane(x, z)


func _soil_plane(x: float, z: float) -> Plane:
	var column := clampi(int((x + RADIUS) / GRID), 0, _side - 2)
	var row := clampi(int((z + RADIUS) / GRID), 0, _side - 2)
	var near := (x + RADIUS) / GRID - column + (z + RADIUS) / GRID - row < 1.0
	var corners: Array[Vector3] = []
	for step: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)] if near else [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]:
		var spot := Vector2i(column, row) + step
		corners.append(Vector3(spot.x * GRID - RADIUS, _heights[spot.y * _side + spot.x], spot.y * GRID - RADIUS))
	var under := Plane(corners[0], corners[1], corners[2])
	return under if under.normal.y > 0.0 else -under


## Bare earth here, from 0 to 1. Places add their own yards.
func _worn(spot: Vector2) -> float:
	var town := _between(spot, TOWN[0], TOWN[1]) + _rough.get_noise_2dv(spot * 4.0) * 14.0
	return 1.0 - smoothstep(17.0, 29.0, town)


func _terrain() -> void:
	for j in _side:
		for i in _side:
			var spot := Vector2(i, j) * GRID - Vector2.ONE * RADIUS
			var border := spot.y <= -318.0 and spot.y >= NORTH_BORDER.end.y - GRID and absf(spot.x) <= 300.0
			var level := _level_gap(spot) if spot.length_squared() < 390.0 * 390.0 or border else 90.0
			_levels.append(level)
			_heights.append(_shape(spot, level))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in _side:
		for i in _side:
			var here := j * _side + i
			var y := _heights[here]
			var spot := Vector2(i, j) * GRID - Vector2.ONE * RADIUS
			var slope := absf(_heights[mini(here + 1, _heights.size() - 1)] - y) + absf(_heights[mini(here + _side, _heights.size() - 1)] - y)
			var grass := (1.0 - _worn(spot)) * (1.0 - smoothstep(4.5, 7.0, slope))
			tool.set_color(Color(grass, 0.5 + 0.5 * _rough.get_noise_2dv(spot * 0.7 + Vector2(900, 0)), _wooded(spot) * smoothstep(2.0, 12.0, _levels[here])))
			tool.set_uv(spot / 5.0)
			tool.add_vertex(Vector3(spot.x, y, spot.y))
	for j in _side - 1:
		for i in _side - 1:
			if Vector2(i + 0.5, j + 0.5).distance_to(Vector2.ONE * (_side - 1) * 0.5) * GRID > RADIUS:
				continue
			if NORTH_BORDER.has_point(Vector2(i + 0.5, j + 0.5) * GRID - Vector2.ONE * RADIUS):
				continue
			if Regions.in_kit(Vector2(i + 0.5, j + 0.5) * GRID - Vector2.ONE * RADIUS):
				continue
			var a := j * _side + i
			for step: int in [0, 1, _side, _side, 1, _side + 1]:
				tool.add_index(a + step)
	tool.generate_normals()
	tool.generate_tangents()
	var mesh := tool.commit()
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/zone_ground.gdshader")
	for kind: String in ["soil", "grass"]:
		for layer: String in ["albedo", "normal"]:
			paint.set_shader_parameter("%s_%s" % [kind, layer], load("%s%s_%s.webp" % [ART, kind, layer]))
	var ground := MeshInstance3D.new()
	ground.mesh = mesh
	ground.material_override = paint
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	ground_body = StaticBody3D.new()
	ground_body.name = "ZoneGround"
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	ground_body.add_child(shape)
	add_child(ground_body)


# Roads

func _pave() -> void:
	var faces := PackedVector3Array()
	for road in roads:
		_ribbon(road, faces)
	for area in paved:
		_deck_quad(faces, area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y))
	var deck := CollisionShape3D.new()
	deck.name = "Deck"
	var solid_deck := ConcavePolygonShape3D.new()
	solid_deck.set_faces(faces)
	deck.shape = solid_deck
	# Part of the ground, so walking on it uses the same exact plane. See open_world.gd.
	ground_body.add_child(deck)
	for side: float in [-1.0, 1.0]:
		_mouth(north_south, north_south.along(CROSSROADS), side, main_street, 9.0, true)
	_mouth(loop_road, loop_road.along(north_south.at(0).origin), 1.0, north_south, 9.0)
	_mouth(loop_road, loop_road.along(north_south.at(north_south.length).origin), 1.0, north_south, 9.0)
	_mouth(loop_road, loop_road.along(main_street.at(main_street.length).origin), 1.0, main_street, 9.0)
	_mouth(loop_road, loop_road.along(mill_lane.at(mill_lane.length).origin), 1.0, mill_lane, 7.0)
	_mouth(main_street, main_street.along(mill_lane.at(0).origin), 1.0, mill_lane, 2.5)
	_mouth(loop_road, loop_road.along(pass_approach.at(0).origin), -1.0, pass_approach, 9.0)


static func _deck_quad(faces: PackedVector3Array, a: Vector2, b: Vector2, c: Vector2, d: Vector2) -> void:
	for spot: Vector2 in [a, b, c, a, c, d]:
		faces.append(Vector3(spot.x, DECK, spot.y))


func _ribbon(road: Road, faces: PackedVector3Array) -> void:
	var stops: Array[Array] = []  # [distance, whether passing is forbidden]
	for piece in road.pieces:
		var curved: bool = piece.has("middle")
		var steps := maxi(1, ceili(piece["length"] / (4.0 if curved else 24.0)))
		for i in steps:
			stops.append([piece["start"] + piece["length"] * i / steps, curved])
	stops.append([road.length, stops[0][1] if road.closed else false])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := [-road.half - VERGE, -road.half, road.half, road.half + VERGE]
	for i in stops.size():
		# The last point of a closed road is its first one again.
		var frame := road.at(stops[i][0] if i < stops.size() - 1 or not road.closed else 0.0)
		for u: float in across:
			var spot := frame.origin + frame.y * u
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(u, stops[i][0]))
			tool.set_color(Color(1.0 if stops[i][1] else 0.0, 0, 0))
			tool.add_vertex(Vector3(spot.x, road.top if absf(u) <= road.half else -0.05, spot.y))
		if i == 0:
			continue
		for lane in 3:
			var a := (i - 1) * 4 + lane
			for step: int in [0, 4, 1, 1, 4, 5]:
				tool.add_index(a + step)
		var before := road.at(stops[i - 1][0])
		_deck_quad(faces, before.origin - before.y * road.half, frame.origin - frame.y * road.half, frame.origin + frame.y * road.half, before.origin + before.y * road.half)
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/highway.gdshader")
	paint.set_shader_parameter("paved", road.half)
	paint.set_shader_parameter("edge", road.half - EDGE_LINE if road.half > 4.0 else 0.0)
	paint.set_shader_parameter("asphalt", ASPHALT)
	paint.set_shader_parameter("gravel", GRAVEL)
	paint.set_shader_parameter("white", LINE_WHITE)
	paint.set_shader_parameter("yellow", LINE_YELLOW)
	var strip := MeshInstance3D.new()
	strip.name = road.label.capitalize().replace(" ", "")
	strip.mesh = tool.commit()
	strip.material_override = paint
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)


## A flat shape laid on the ground, corners in order.
func patch(corners: PackedVector2Array, y: float, tint: Color, kind := "flat") -> void:
	var order := Geometry2D.triangulate_polygon(corners)
	var kept := shade
	shade = false
	for i in range(0, order.size(), 3):
		var p: Array[Vector3] = []
		for k in 3:
			p.append(Vector3(corners[order[i + k]].x, y, corners[order[i + k]].y))
		if (p[1] - p[0]).cross(p[2] - p[0]).y > 0.0:
			quad(kind, p[0], p[1], p[2], p[2], tint)
		else:
			quad(kind, p[0], p[2], p[1], p[1], tint)
	shade = kept


## Where a side road meets a road: paving with rounded corners over both, and a stop line.
func _mouth(road: Road, s: float, side: float, branch: Road, curve: float, cross := false) -> void:
	var frame := road.at(s)
	var along := frame.x
	var out := frame.y * side
	# Follow the branch even where it leaves at a slant.
	var branch_way := branch.at(branch.along(frame.origin + out * 30.0)).x
	if branch_way.dot(out) < 0.0:
		branch_way = -branch_way
	out = branch_way / branch_way.dot(out)
	var from := -0.05 if cross else road.half - EDGE_LINE - 0.1
	var wide := branch.half
	var shape := PackedVector2Array()
	for hand: float in [-1.0, 1.0]:
		var part := PackedVector2Array([Vector2(hand * (wide + curve), from), Vector2(hand * (wide + curve), road.half)])
		var line := PackedVector2Array()
		for i in 9:
			var turn := PI * 0.5 * i / 8.0
			part.append(Vector2(hand * (wide + curve * (1.0 - sin(turn))), road.half + curve * (1.0 - cos(turn))))
			var reach := curve + EDGE_LINE
			line.append(Vector2(hand * (wide + curve - reach * sin(turn)), road.half + curve - reach * cos(turn)))
		if branch.half > 4.0:
			for i in line.size() - 1:
				_stripe(_spread(frame.origin, along, out, line[i]), _spread(frame.origin, along, out, line[i + 1]), 0.12, LINE_WHITE)
		if hand > 0.0:
			part.reverse()
		shape.append_array(part)
	for i in shape.size():
		shape[i] = _spread(frame.origin, along, out, shape[i])
	patch(shape, DECK + 0.004, ASPHALT)
	# Traffic keeps right, so the way in is on this side.
	var hand := -signf(along.cross(out))
	var depth := road.half + 1.4
	_stripe(_spread(frame.origin, along, out, Vector2(hand * 0.3, depth)), _spread(frame.origin, along, out, Vector2(hand * (wide - EDGE_LINE), depth)), 0.45, LINE_WHITE)
	for i in 2 if branch.half > 4.0 else 0:
		var x := 0.16 * (1.0 if i else -1.0)
		_stripe(_spread(frame.origin, along, out, Vector2(x, depth)), _spread(frame.origin, along, out, Vector2(x, road.half + curve)), 0.12, LINE_YELLOW)


static func _spread(from: Vector2, along: Vector2, out: Vector2, spot: Vector2) -> Vector2:
	return from + along * spot.x + out * spot.y


func _stripe(a: Vector2, b: Vector2, wide: float, tint: Color) -> void:
	var over := (b - a).normalized().orthogonal() * wide * 0.5
	patch(PackedVector2Array([a - over, b - over, b + over, a + over]), DECK + 0.008, tint)


## Place things beside a road. In `work`, +z faces the road, -z leads away from it and the
## origin is in the middle of the road. `side` is 1 for the right-hand side.
func beside(road: Road, s: float, side: float, work: Callable) -> void:
	var frame := road.at(s)
	var facing := -frame.y * side
	within(Vector3(frame.origin.x, 0, frame.origin.y), rad_to_deg(atan2(facing.x, facing.y)), work)


# Woods

## How thickly trees stand, from 0 for a clearing to 1.
func _wooded(spot: Vector2) -> float:
	var woods := smoothstep(-0.24, 0.0, _rough.get_noise_2d(spot.x * 0.85 + 70.0, spot.y * 0.85))
	return maxf(woods, 0.85 * smoothstep(300.0, 330.0, spot.length()))


func _plants() -> void:
	const CELL := 6.4
	const PATCH := 96.0
	const FULL := 135.0
	var groves: Dictionary = {}
	var trunks: Dictionary = {}
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.3
	trunk.height = 5.0
	var reach := int(382.0 / CELL)
	for j in range(-reach, reach + 1):
		for i in range(-reach, reach + 1):
			var spot := (Vector2(i, j) + Vector2(_rng.randf_range(-0.42, 0.42), _rng.randf_range(-0.42, 0.42))) * CELL
			var roll := _rng.randf()
			var size := _rng.randf_range(0.78, 1.3)
			var turn := _rng.randf() * TAU
			if spot.length_squared() > 382.0 * 382.0:
				continue
			if Regions.in_kit(spot):
				continue
			# A few stand alone in the meadows. The rest keep together.
			if roll > lerpf(0.05, 0.66, _wooded(spot)) or _level_at(spot) < 3.5:
				continue
			var round_top := _rough.get_noise_2d(spot.x * 1.3, spot.y * 1.3 + 500.0) + (roll * 97.0 - floorf(roll * 97.0) - 0.5) * 0.3 > 0.08
			var place := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(size, size * _tall(turn), size)), Vector3(spot.x, _on_plane(_soil_plane(spot.x, spot.y), spot.x, spot.y) - 0.15, spot.y))
			var ground := Vector2i((spot / PATCH).floor())
			if not groves.has(ground):
				groves[ground] = [[], []]
			groves[ground][int(round_top)].append(place)
			if not trunks.has(ground):
				trunks[ground] = StaticBody3D.new()
				trunks[ground].add_to_group("zone_trunks")
				add_child(trunks[ground])
			var shape := CollisionShape3D.new()
			shape.shape = trunk
			shape.position = place.origin + Vector3(0, 2.4, 0)
			trunks[ground].add_child(shape)
	# The distance is measured to the middle of a patch, so both must fill the same box.
	var around := AABB(Vector3(-0.5, 0, -0.5) * (PATCH + 6.0) - Vector3(0, 12, 0), Vector3(PATCH + 6.0, 56.0, PATCH + 6.0))
	var full := [_pine(true), _broadleaf(true)]
	var plain := [_pine(false), _broadleaf(false)]
	for ground: Vector2i in groves:
		var middle := (Vector2(ground) + Vector2.ONE * 0.5) * PATCH
		var centre := Vector3(middle.x, 0, middle.y)
		var outline := SurfaceTool.new()
		for kind in 2:
			for place: Transform3D in groves[ground][kind]:
				outline.append_from(plain[kind], 0, place.translated(-centre))
			if groves[ground][kind]:
				_scatter(full[kind], groves[ground][kind], centre, FULL, true).custom_aabb = around
		# Beyond that, the same outlines in a fifth of the triangles, as one mesh.
		var far := MeshInstance3D.new()
		far.mesh = outline.commit()
		far.position = centre
		far.material_override = surface("flat")
		far.visibility_range_begin = FULL
		far.custom_aabb = around
		far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(far)
	_undergrowth()


static func _tall(turn: float) -> float:
	return 0.9 + 0.35 * fposmod(turn * 7.0, 1.0)


## Grass and bushes. Nobody can bump into these.
func _undergrowth() -> void:
	const PATCH := 40.0
	var patches: Dictionary = {}
	for i in 42000:
		var spot := Vector2.from_angle(_dress.randf() * TAU) * sqrt(_dress.randf()) * 325.0
		var size := _dress.randf_range(0.5, 1.0)
		var bush := i % 20 == 0
		if _level_at(spot) < (1.0 if bush else LEVEL * -0.42) or _worn(spot) > 0.35:
			continue
		if _rough.get_noise_2dv(spot * 5.0) < -0.12 or _on_lot(spot):
			continue
		var key := [bush, floori(spot.x / PATCH), floori(spot.y / PATCH)]
		if not patches.has(key):
			patches[key] = []
		patches[key].append(Transform3D(Basis(Vector3.UP, _dress.randf() * TAU).scaled(Vector3(size, size * _dress.randf_range(0.7, 1.15), size)), Vector3(spot.x, _on_plane(_soil_plane(spot.x, spot.y), spot.x, spot.y) - 0.03, spot.y)))
	var tuft := _tuft()
	var bushes := _bush()
	for key: Array in patches:
		_scatter(bushes if key[0] else tuft, patches[key], Vector3(key[1] + 0.5, 0, key[2] + 0.5) * PATCH, 120.0 if key[0] else 78.0, false)


func _scatter(mesh: Mesh, places: Array, middle: Vector3, seen: float, shadows: bool) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		var where: Transform3D = places[i]
		many.set_instance_transform(i, Transform3D(where.basis, where.origin - middle))
		var tone := 0.86 + 0.28 * fposmod(where.origin.x * 3.7 + where.origin.z * 1.9, 1.0)
		many.set_instance_color(i, Color(tone, tone, tone * 0.96))
	var field := MultiMeshInstance3D.new()
	field.multimesh = many
	field.position = middle
	field.material_override = surface("flat")
	field.visibility_range_end = seen
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)
	return field


static func _facet(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color, normal := Vector3.ZERO) -> void:
	# Godot draws clockwise triangles.
	var face := (c - a).cross(b - a).normalized() if normal == Vector3.ZERO else normal
	for corner: Vector3 in [a, b, c]:
		tool.set_normal(face)
		tool.set_color(tint)
		tool.set_uv(Vector2.ZERO)
		tool.add_vertex(corner)


static func _cone(tool: SurfaceTool, y: float, radius: float, tall: float, tint: Color, sides: int, twist := 0.0, top := 0.0) -> void:
	for i in sides:
		var a := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / sides + twist)
		var b := Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + 1) / sides + twist)
		var low := Vector3(0, y, 0)
		var high := Vector3(0, y + tall, 0)
		_facet(tool, low + a * radius, high + b * top, low + b * radius, tint)
		if top > 0.0:
			_facet(tool, low + a * radius, high + a * top, high + b * top, tint)
		else:
			# The dark underside of a layer of branches.
			_facet(tool, low + a * radius, low + b * radius, low + Vector3(0, tall * 0.12, 0), tint.darkened(0.45))


## A spruce: a trunk and layers of branches, about 9 m tall.
static func _pine(near: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(tool, 0.0, 0.3, 2.2, BARK, 6 if near else 3, 0.0, 0.2)
	if near:
		for i in 4:
			_cone(tool, 1.5 + i * 1.65, 2.25 - i * 0.48, 2.9 - i * 0.12, PINE[i], 8, i * 0.4)
	else:
		_cone(tool, 1.5, 2.2, 4.2, PINE[0].lerp(PINE[1], 0.6), 5)
		_cone(tool, 4.3, 1.5, 4.9, PINE[2], 5, 0.5)
	return tool.commit()


## A maple or an oak: a trunk and a few rounded masses of leaves, about 7 m tall.
static func _broadleaf(near: bool) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(tool, 0.0, 0.32, 3.4, BARK.lightened(0.08), 6 if near else 3, 0.0, 0.2)
	if near:
		_ball(tool, Vector3(0, 4.7, 0), Vector3(2.1, 1.9, 2.1), LEAF[1], 1)
		_ball(tool, Vector3(1.35, 3.9, 0.5), Vector3(1.35, 1.15, 1.3), LEAF[0], 0)
		_ball(tool, Vector3(-1.2, 4.0, -0.75), Vector3(1.4, 1.2, 1.35), LEAF[0], 0)
		_ball(tool, Vector3(0.2, 5.9, -0.3), Vector3(1.35, 1.15, 1.3), LEAF[2], 0)
	else:
		_ball(tool, Vector3(0, 4.75, 0), Vector3(2.35, 2.2, 2.35), LEAF[1], 0)
	return tool.commit()


static func _bush() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_ball(tool, Vector3(0, 0.35, 0), Vector3(0.75, 0.62, 0.7), LEAF[0], 0)
	_ball(tool, Vector3(0.55, 0.22, 0.2), Vector3(0.5, 0.42, 0.5), LEAF[1], 0)
	return tool.commit()


## A faceted ball, from a twenty-sided one.
static func _ball(tool: SurfaceTool, middle: Vector3, size: Vector3, tint: Color, finer: int) -> void:
	var tips: Array[Vector3] = [Vector3.UP]
	for ring_at in 2:
		for i in 5:
			var turn := TAU * (i + 0.5 * ring_at) / 5.0
			tips.append(Vector3(cos(turn) * 0.894, 0.447 if ring_at == 0 else -0.447, sin(turn) * 0.894))
	tips.append(Vector3.DOWN)
	var faces: Array[Array] = []
	for i in 5:
		var a := 1 + i
		var b := 1 + (i + 1) % 5
		var c := 6 + i
		var d := 6 + (i + 1) % 5
		faces.append_array([[tips[0], tips[a], tips[b]], [tips[a], tips[c], tips[b]], [tips[b], tips[c], tips[d]], [tips[11], tips[d], tips[c]]])
	for i in finer:
		var split: Array[Array] = []
		for f in faces:
			var ab: Vector3 = (f[0] + f[1]).normalized()
			var bc: Vector3 = (f[1] + f[2]).normalized()
			var ca: Vector3 = (f[2] + f[0]).normalized()
			split.append_array([[f[0], ab, ca], [ab, f[1], bc], [ca, bc, f[2]], [ab, bc, ca]])
		faces = split
	for f in faces:
		var face: Vector3 = (f[0] + f[1] + f[2]).normalized()
		var flip: bool = (f[2] - f[0]).cross(f[1] - f[0]).dot(face) < 0.0
		# Lighter where the sky reaches, darker underneath.
		_facet(tool, middle + f[0] * size, middle + (f[2] if flip else f[1]) * size, middle + (f[1] if flip else f[2]) * size, tint.lightened(maxf(face.y, 0.0) * 0.12).darkened(maxf(-face.y, 0.0) * 0.35))


static func _tuft() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for clump in 3:
		var middle := Vector3(cos(clump * 2.3), 0, sin(clump * 2.3)) * 0.42 * clump
		for i in 5:
			var turn := TAU * i / 5.0 + clump
			var out := Vector3(cos(turn), 0, sin(turn))
			var side := Vector3(-out.z, 0, out.x) * 0.06
			var foot := middle + out * 0.07
			var tip := middle + out * (0.26 + 0.05 * (i % 2)) + Vector3(0, 0.36 + 0.09 * ((i + clump) % 3), 0)
			var tint: Color = LEAF[0].lerp(LEAF[1], 0.3 + 0.25 * (i % 3))
			# Drawn from both sides, and lit like the ground it grows from.
			_facet(tool, foot - side, tip, foot + side, tint, Vector3.UP)
			_facet(tool, foot + side, tip, foot - side, tint, Vector3.UP)
	return tool.commit()
