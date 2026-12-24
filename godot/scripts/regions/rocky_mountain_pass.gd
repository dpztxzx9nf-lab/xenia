extends Node3D
## Rocky Mountain Pass, north of the rural highway. The road leaves the foothills, crosses a
## gorge on a concrete arch, climbs four switchbacks and ends at a timber lodge, below a
## fire lookout on its own knoll.
##
## The ground is one grid of heights in step with the home zone's grid, so the two share
## every point along the border. Walking, the drawn ground and the solid ground all read
## that grid. region_streamer.gd says which chunks are worth their full detail.

const Kit := preload("res://scripts/zone_landmarks.gd")
const ART := "res://mockup_assets/open_world/"

const WEST := -240.0
const EAST := 240.0
const SOUTH := -396.0
const NORTH := -1164.0
const GRID := 6.0  # As in zone_land.gd.
const TILE := 96.0
const COLUMNS := 81
const ROWS := 129
const STEPS := 16  # Cells along one side of a chunk.
const PEAK_CELL := 24.0

const HALF := 5.3  # As the highway it carries on from.
const VERGE := 1.6
const DECK := 0.03
const SOIL := -0.09  # The ground beside the road, below its surface.
const SHELF := 14.0  # Level this far from the middle of the road.
const SPACING := 3.0
## The steepest ground things rest on, as the upward part of its normal. Anything on a cliff
## looks like it hangs in the air.
const ROOTED := 0.72  # About 44 degrees, for trees.
const RESTING := 0.80  # About 37 degrees, for loose rocks and the trees on the peaks.

## Corners of the road from the border to the lodge: x, z and how wide the bend is.
const CORNERS: Array[Vector3] = [
	Vector3(-50, -396, 0), Vector3(-50, -505, 70), Vector3(-95, -580, 34), Vector3(20, -640, 40),
	Vector3(20, -800, 28), Vector3(-125, -806, 28), Vector3(-125, -866, 28), Vector3(125, -880, 29),
	Vector3(125, -942, 29), Vector3(-60, -948, 29), Vector3(-60, -1010, 29), Vector3(42, -1016, 0),
]
## How high the road is where it passes these places. It climbs evenly between them.
const CLIMB: Array[Vector3] = [
	Vector3(-50, 0.03, -396), Vector3(-50, 0.03, -436), Vector3(20, 13, -654), Vector3(20, 13, -768),
	Vector3(10, 50, -1015), Vector3(42, 50, -1016),
]
const GORGE_Z := -718.0
const GORGE_FLOOR := -8.0
const BRIDGE := Vector2(-752, -684)  # From and to, along z.
const BRIDGE_AT := Vector3(20, 13, -718)
## Paved places level with the road: where, and how high.
const LOTS: Array[Array] = [
	[Rect2(24.8, -686, 20, 24), 13.0],
	[Rect2(38, -1034, 50, 36), 50.0],
]
## Ground kept level for a building, just below the paving.
const LEVELS: Array[Array] = [[Rect2(46, -1062, 34, 30), 50.0]]
const WRECKS: Array[Vector3] = [Vector3(22.7, 13, -705), Vector3(17, 13, -738)]  # Left on the bridge.
const LODGE := Vector3(62, 50, -1040)  # The middle of its front wall.
const LOOKOUT := Vector3(150, 74, -1078)
const TRAIL: Array[Vector2] = [Vector2(84, -1035), Vector2(98, -1046), Vector2(118, -1054), Vector2(134, -1062), Vector2(147, -1066)]

const GRANITE := Color("8D877D")
const LOG := Color("8A5A34")
const LOG_DARK := Color("5E3D26")
const ROOF_GREEN := Color("2F5B4A")
const GLASS := Color("27424E")
const PARAPET := Color("C9C3B6")
const SNOW := Color("C6D2DC")
const RUST := Color("6B4632")

var spec: Dictionary = {}
var line: Array[Vector3] = []  # The middle of the road, every few metres.
var grounds: Array[StaticBody3D] = []  # Whatever the footing in open_world.gd stands in for.
var walker: PhysicsBody3D  # Walks on that footing, so passes through `grounds`.
var kit: Node3D
var drawn := true
var peak_trees: Array[Transform3D] = []

var _zone: Node3D
var _heights := PackedFloat32Array()
var _gaps := PackedFloat32Array()
var _chunks: Dictionary = {}
var _jobs: Array[Callable] = []
var _rough := FastNoiseLite.new()
var _bridge_from := 0
var _bridge_to := 0

static var _paint: ShaderMaterial
static var _meshes: Dictionary = {}


func build(zone: Node3D, region: Dictionary, visuals := true) -> void:
	_zone = zone
	spec = region
	drawn = visuals
	_rough.seed = 19
	_rough.frequency = 0.012
	_rough.fractal_octaves = 4
	_lay_road()
	_shape_ground()
	_pave()
	kit = Node3D.new()
	kit.set_script(Kit)
	kit.name = "Places"
	add_child(kit)
	_bridge()
	_overlook()
	_lodge()
	_lookout()
	_trail()
	_roadside()
	kit.finish()
	for j in (ROWS - 1) / STEPS:
		for i in (COLUMNS - 1) / STEPS:
			var middle := Vector2(WEST + (i + 0.5) * TILE, SOUTH - (j + 0.5) * TILE)
			_chunks[Vector2i(i, j)] = {"middle": middle, "near": null, "ground": null}
	if drawn:
		for key: Vector2i in _chunks:
			_outline(key)
		_creek()
		_peaks()


# What the zone asks

func covers(x: float, z: float) -> bool:
	return z < SOUTH and z > NORTH and x > WEST and x < EAST


func on_deck(spot: Vector2) -> bool:
	return is_finite(_deck_under(spot).d)


func ground_plane(x: float, z: float) -> Plane:
	var deck := _deck_under(Vector2(x, z))
	return deck if is_finite(deck.d) else soil_plane(x, z)


## The surface to stand on from here. Under the bridge that is the bed of the gorge.
func footing(spot: Vector3) -> Plane:
	var deck := _deck_under(Vector2(spot.x, spot.z))
	if is_finite(deck.d) and (not _on_bridge(Vector2(spot.x, spot.z)) or spot.y > BRIDGE_AT.y - 1.5):
		return deck
	return soil_plane(spot.x, spot.z)


func soil_plane(x: float, z: float) -> Plane:
	var u := clampf((x - WEST) / GRID, 0.0, COLUMNS - 1.001)
	var v := clampf((SOUTH - z) / GRID, 0.0, ROWS - 1.001)
	var i := int(u)
	var j := int(v)
	var a := _point(i, j)
	var b := _point(i + 1, j)
	var c := _point(i, j + 1)
	var under := Plane(a, c, b) if u - i + v - j < 1.0 else Plane(b, c, _point(i + 1, j + 1))
	return under if under.normal.y > 0.0 else -under


## The steepest ground within a few metres, as the upward part of its normal. One flat
## triangle halfway up a cliff is no place to stand.
func _footing_slope(spot: Vector2) -> float:
	var least := soil_plane(spot.x, spot.y).normal.y
	for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		least = minf(least, soil_plane(spot.x + way.x * 4.0, spot.y + way.y * 4.0).normal.y)
	return least


func soil_at(spot: Vector2) -> float:
	var under := soil_plane(spot.x, spot.y)
	return (under.d - under.normal.x * spot.x - under.normal.z * spot.y) / under.normal.y


func height_over_gorge() -> float:
	return BRIDGE_AT.y - soil_at(Vector2(BRIDGE_AT.x, BRIDGE_AT.z))


func _on_bridge(spot: Vector2) -> bool:
	return absf(spot.x - BRIDGE_AT.x) < HALF + 1.6 and spot.y > BRIDGE.x and spot.y < BRIDGE.y


## The paving here, or a plane with an infinite `d`.
func _deck_under(spot: Vector2) -> Plane:
	var none := Plane(Vector3.UP, INF)
	if not covers(spot.x, spot.y):
		return none
	for lot in LOTS:
		if (lot[0] as Rect2).has_point(spot):
			return Plane(Vector3.UP, lot[1])
	var i := roundi((spot.x - WEST) / GRID)
	var j := roundi((SOUTH - spot.y) / GRID)
	if _gaps[j * COLUMNS + i] > HALF + GRID:
		return none
	var road := _closest(spot)
	if road["gap"] > HALF:
		return none
	var way: Vector3 = road["way"]
	var normal := Vector3(-way.x * way.y, 1.0, -way.z * way.y).normalized()
	return Plane(normal, road["at"])


## The nearest point on the middle of the road. `way` is level but for y, the climb per metre.
func _closest(spot: Vector2) -> Dictionary:
	var best := INF
	var near := 0
	for i in range(0, line.size(), 4):
		var gap := Vector2(line[i].x, line[i].z).distance_squared_to(spot)
		if gap < best:
			best = gap
			near = i
	best = INF
	var found := {}
	for i in range(maxi(0, near - 5), mini(line.size() - 1, near + 5)):
		var a := line[i]
		var b := line[i + 1]
		var from := Vector2(a.x, a.z)
		var to := Vector2(b.x, b.z)
		var part := clampf((spot - from).dot(to - from) / from.distance_squared_to(to), 0.0, 1.0)
		var gap := spot.distance_to(from.lerp(to, part))
		if gap < best:
			best = gap
			var flat := (to - from).normalized()
			found = {"gap": gap, "at": a.lerp(b, part), "way": Vector3(flat.x, (b.y - a.y) / from.distance_to(to), flat.y), "index": i}
	return found


# The road

func _lay_road() -> void:
	var fine := PackedVector2Array([_corner(0)])
	for i in range(1, CORNERS.size() - 1):
		var into := (_corner(i) - _corner(i - 1)).normalized()
		var out := (_corner(i + 1) - _corner(i)).normalized()
		var turn := into.angle_to(out)
		var bend := CORNERS[i].z
		var from := _corner(i) - into * bend * tan(absf(turn) * 0.5)
		var middle := from + into.rotated(PI * 0.5 * signf(turn)) * bend
		var steps := ceili(absf(turn) * bend / 1.0)
		for k in steps + 1:
			fine.append(middle + (from - middle).rotated(turn * k / steps))
	fine.append(_corner(CORNERS.size() - 1))
	# Even steps along the whole road, so the paving and its markings never bunch up.
	var length := 0.0
	for i in fine.size() - 1:
		length += fine[i].distance_to(fine[i + 1])
	var each := length / roundi(length / SPACING)
	var flat := PackedVector2Array([fine[0]])
	var left := each
	for i in fine.size() - 1:
		var a := fine[i]
		var gap := a.distance_to(fine[i + 1])
		while gap > left + 0.0001:
			a = a.move_toward(fine[i + 1], left)
			gap -= left
			left = each
			flat.append(a)
		left -= gap
	if flat[-1].distance_to(fine[-1]) > each * 0.5:
		flat.append(fine[-1])
	flat[-1] = fine[-1]
	var stops: Array[Vector2] = []  # [index, height]
	for place in CLIMB:
		var best := 0
		for i in flat.size():
			if flat[i].distance_to(Vector2(place.x, place.z)) < flat[best].distance_to(Vector2(place.x, place.z)):
				best = i
		stops.append(Vector2(best, place.y))
	var climb := PackedFloat32Array()
	for i in flat.size():
		var k := 0
		while k < stops.size() - 2 and i > stops[k + 1].x:
			k += 1
		climb.append(remap(i, stops[k].x, stops[k + 1].x, stops[k].y, stops[k + 1].y))
	# Ease each change of grade over about 40 m.
	for again in 3:
		var before := climb.duplicate()
		for i in range(1, climb.size() - 1):
			var reach := mini(4, mini(i, climb.size() - 1 - i))
			var sum := 0.0
			for k in range(-reach, reach + 1):
				sum += before[i + k]
			climb[i] = sum / (reach * 2 + 1)
	for i in flat.size():
		line.append(Vector3(flat[i].x, climb[i], flat[i].y))
		if absf(flat[i].x - BRIDGE_AT.x) < 0.5 and flat[i].y < BRIDGE.y + 2.0 and flat[i].y > BRIDGE.x - 2.0:
			_bridge_to = i
			if _bridge_from == 0:
				_bridge_from = i


static func _corner(i: int) -> Vector2:
	return Vector2(CORNERS[i].x, CORNERS[i].y)


## Sideways from the road at a point, to its right.
func _side(i: int) -> Vector3:
	var way := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
	return Vector3(-way.z, 0, way.x).normalized()


func _pave() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var across := [-HALF - VERGE, -HALF, HALF, HALF + VERGE]
	for i in line.size():
		var side := _side(i)
		var turning := i > 2 and i < line.size() - 3 and _side(i - 2).angle_to(_side(i + 2)) > 0.03
		for u: float in across:
			var spot := line[i] + side * u
			if absf(u) > HALF:
				spot.y -= 0.24
			tool.set_normal(Vector3.UP)
			tool.set_uv(Vector2(u, i * SPACING))
			tool.set_color(Color(1.0 if turning else 0.0, 0, 0))
			tool.add_vertex(spot)
		if i == 0:
			continue
		for lane in 3:
			var a := (i - 1) * 4 + lane
			for step: int in [0, 4, 1, 1, 4, 5]:
				tool.add_index(a + step)
		var last := _side(i - 1)
		_deck_quad(faces, line[i - 1] - last * HALF, line[i] - side * HALF, line[i] + side * HALF, line[i - 1] + last * HALF)
	for lot in LOTS:
		var area: Rect2 = lot[0]
		var y: float = lot[1] - 0.006
		_deck_quad(faces, Vector3(area.position.x, y, area.position.y), Vector3(area.end.x, y, area.position.y), Vector3(area.end.x, y, area.end.y), Vector3(area.position.x, y, area.end.y))
	var body := _ground_body("PassDeck", self)
	var deck := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	deck.shape = shape
	body.add_child(deck)
	if not drawn:
		return
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/highway.gdshader")
	paint.set_shader_parameter("paved", HALF)
	paint.set_shader_parameter("edge", HALF - Kit.EDGE_LINE)
	paint.set_shader_parameter("asphalt", Kit.ASPHALT)
	paint.set_shader_parameter("gravel", Kit.GRAVEL)
	paint.set_shader_parameter("white", Kit.LINE_WHITE)
	paint.set_shader_parameter("yellow", Kit.LINE_YELLOW)
	var strip := MeshInstance3D.new()
	strip.name = "Road"
	strip.mesh = tool.commit()
	strip.material_override = paint
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(strip)


static func _deck_quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for spot: Vector3 in [a, b, c, a, c, d]:
		faces.append(spot)


func _ground_body(named: String, into: Node) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = named
	into.add_child(body)
	grounds.append(body)
	if is_instance_valid(walker):
		walker.add_collision_exception_with(body)
	return body


## Let this body walk on the footing instead of the solid ground.
func walk_on_footing(body: PhysicsBody3D) -> void:
	walker = body
	for ground in grounds:
		body.add_collision_exception_with(ground)


# The ground

func _spot(i: int, j: int) -> Vector2:
	return Vector2(WEST + i * GRID, SOUTH - j * GRID)


func _point(i: int, j: int) -> Vector3:
	return Vector3(WEST + i * GRID, _heights[j * COLUMNS + i], SOUTH - j * GRID)


func _shape_ground() -> void:
	var count := COLUMNS * ROWS
	_gaps.resize(count)
	_gaps.fill(200.0)
	_heights.resize(count)
	var beds := PackedFloat32Array()
	var sums := PackedFloat32Array()
	var weights := PackedFloat32Array()
	var bridged := PackedByteArray()
	for list: Variant in [beds, sums, weights]:
		list.resize(count)
	bridged.resize(count)
	# Every stretch of road tells the ground around it how high it is, which costs far less
	# than asking the whole road from every point of the grid.
	for k in line.size():
		var at := line[k]
		var wide := k % 4 == 0
		var reach := 96.0 if wide else 42.0
		var next := line[mini(k + 1, line.size() - 1)]
		var from := Vector2(at.x, at.z)
		var way := Vector2(next.x, next.z) - from
		for j in range(maxi(0, ceili((SOUTH - at.z - reach) / GRID)), mini(ROWS - 1, floori((SOUTH - at.z + reach) / GRID)) + 1):
			for i in range(maxi(0, ceili((at.x - WEST - reach) / GRID)), mini(COLUMNS - 1, floori((at.x - WEST + reach) / GRID)) + 1):
				var here := j * COLUMNS + i
				var off := _spot(i, j) - from
				var part := clampf(off.dot(way) / maxf(way.length_squared(), 0.001), 0.0, 1.0)
				var gap := (off - way * part).length()
				if gap < _gaps[here]:
					_gaps[here] = gap
					beds[here] = lerpf(at.y, next.y, part)
					bridged[here] = int(k >= _bridge_from and k < _bridge_to)
				if wide:
					var weight := 1.0 / pow(off.length_squared() + 60.0, 2.0)
					weights[here] += weight
					sums[here] += weight * at.y
	for j in ROWS:
		for i in COLUMNS:
			var here := j * COLUMNS + i
			var spot := _spot(i, j)
			if j == 0:
				_heights[here] = _zone.soil_height(spot, _gaps[here])
				continue
			var trend := _trend(spot.y)
			var prior := 1.0 / pow(80.0, 4.0)
			var around := (sums[here] + trend * prior) / (weights[here] + prior)
			var gap := _gaps[here]
			var bed := lerpf(beds[here], around, smoothstep(SHELF, 30.0, gap)) if gap < 40.0 else around
			_heights[here] = _shape(spot, gap, bed, bridged[here] == 1)


## Roughly how high the country is this far north.
static func _trend(z: float) -> float:
	if z > -654.0:
		return remap(clampf(z, -654.0, -436.0), -436.0, -654.0, 0.0, 13.0)
	return remap(clampf(z, -1016.0, -768.0), -768.0, -1016.0, 13.0, 50.0)


func _shape(spot: Vector2, gap: float, bed: float, bridged: bool) -> float:
	var rise := _rough.get_noise_2dv(spot * 1.6)
	var ridge := _rough.get_noise_2d(spot.x * 0.6 + 80.0, spot.y * 0.6)
	var h := bed + SOIL
	h += smoothstep(SHELF, 44.0, gap) * (2.5 + 5.0 * rise + 5.0 * ridge)
	h += smoothstep(46.0, 150.0, gap) * (30.0 + 26.0 * ridge)
	# Both sides and the far end rise too steeply to climb. That is what ends the region.
	var edge := minf(minf(spot.x - WEST, EAST - spot.x), spot.y - NORTH)
	h += smoothstep(54.0, 0.0, edge) * (56.0 + 20.0 * ridge)
	# The knoll under the fire lookout.
	var off := spot.distance_to(Vector2(LOOKOUT.x, LOOKOUT.z))
	var knoll := lerpf(LOOKOUT.y, 51.0, smoothstep(9.0, 74.0, off)) + rise * 2.0 * smoothstep(12.0, 30.0, off)
	h = lerpf(h, knoll, 1.0 - smoothstep(52.0, 84.0, off))
	var cut := _gorge(spot) * (1.0 if bridged else smoothstep(12.0, 34.0, gap))
	h = lerpf(h, GORGE_FLOOR + rise * 1.2, cut)
	for pad: Array in LOTS + LEVELS:
		h = lerpf(h, pad[1] + SOIL, 1.0 - smoothstep(9.0, 26.0, Kit._outside(pad[0], spot)))
	# A level lot beside a sloping road must not bury the road.
	h = lerpf(minf(h, bed + SOIL), h, smoothstep(SHELF, SHELF + 12.0, gap))
	# Out of the home zone's own hills, over the first stretch.
	var into := smoothstep(0.0, 84.0, SOUTH - spot.y)
	if into < 1.0:
		h = lerpf(_zone.soil_height(spot, gap), h, into)
	return h


static func _gorge_middle(x: float) -> float:
	return GORGE_Z + 13.0 * sin((x - BRIDGE_AT.x) * 0.024) * smoothstep(18.0, 60.0, absf(x - BRIDGE_AT.x))


## The canyon the bridge crosses: from 0 outside it to 1 on its floor. Steep at the bridge,
## and wide and gentle to the west, so there is a way back up on both sides.
func _gorge(spot: Vector2) -> float:
	var off := absf(spot.y - _gorge_middle(spot.x))
	var wide := smoothstep(-28.0, -120.0, spot.x)
	var across := 1.0 - smoothstep(lerpf(9.0, 5.0, wide), lerpf(28.0, 82.0, wide), off)
	return across * smoothstep(-214.0, -150.0, spot.x) * (1.0 - smoothstep(150.0, 184.0, spot.x))


func _normal(i: int, j: int) -> Vector3:
	var x0 := _heights[j * COLUMNS + maxi(i - 1, 0)]
	var x1 := _heights[j * COLUMNS + mini(i + 1, COLUMNS - 1)]
	var north := _heights[mini(j + 1, ROWS - 1) * COLUMNS + i]
	var south: float = _heights[(j - 1) * COLUMNS + i] if j > 0 else _zone.soil_height(_spot(i, -1), INF)
	return Vector3(x0 - x1, GRID * 2.0, north - south).normalized()


## Red is how much grass grows, green how fresh it is and blue how deep in the woods.
func _ground_tint(i: int, j: int, normal: Vector3) -> Color:
	var spot := _spot(i, j)
	var grass := 1.0 - smoothstep(0.10, 0.24, 1.0 - normal.y)
	grass *= smoothstep(1.0, 7.0, _trail_gap(spot))
	grass *= smoothstep(5.0, 12.0, spot.distance_to(Vector2(LOOKOUT.x, LOOKOUT.z)))
	if _gorge(spot) > 0.6:
		grass *= 0.25
	return Color(grass, 0.5 + 0.5 * _rough.get_noise_2dv(spot * 0.7 + Vector2(900, 0)), _wooded(spot) * smoothstep(14.0, 30.0, _gaps[j * COLUMNS + i]))


static func _trail_gap(spot: Vector2) -> float:
	var best := INF
	for i in TRAIL.size() - 1:
		best = minf(best, spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, TRAIL[i], TRAIL[i + 1])))
	return best


func _ground_mesh(key: Vector2i) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var places := PackedVector2Array()
	var order := PackedInt32Array()
	var side := STEPS + 1
	for b in side:
		for a in side:
			var i := key.x * STEPS + a
			var j := key.y * STEPS + b
			var normal := _normal(i, j)
			points.append(_point(i, j))
			normals.append(normal)
			tints.append(_ground_tint(i, j, normal))
			places.append(_spot(i, j) / 5.0)
	for b in side - 1:
		for a in side - 1:
			var here := b * side + a
			order.append_array([here, here + side, here + 1, here + 1, here + side, here + side + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_INDEX] = order
	var tangents := PackedFloat32Array()
	for normal in normals:
		var along := Vector3.RIGHT.slide(normal).normalized()
		tangents.append_array([along.x, along.y, along.z, 1.0])
	arrays[Mesh.ARRAY_TANGENT] = tangents
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _ground_paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = load("res://shaders/zone_ground.gdshader")
		for kind: String in ["soil", "grass"]:
			for layer: String in ["albedo", "normal"]:
				_paint.set_shader_parameter("%s_%s" % [kind, layer], load("%s%s_%s.webp" % [ART, kind, layer]))
		_paint.set_shader_parameter("soil_color", Color("6A6055"))
	return _paint


func _draw_ground(mesh: Mesh, into: Node) -> void:
	var ground := MeshInstance3D.new()
	ground.mesh = mesh
	ground.material_override = _ground_paint()
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(ground)


# Chunks

## Bring in the chunks near these spots, and let go of those far from all of them. Someone
## looking around needs detail much further out than a buggy, which only needs its ground.
func stream(eyes: Array[Vector2], wheels: Array[Vector2]) -> void:
	for key: Vector2i in _chunks:
		var row: Dictionary = _chunks[key]
		var middle: Vector2 = row["middle"]
		var bring := false
		var keep := false
		var urgent := false
		for spot in eyes:
			var gap := spot.distance_to(middle)
			bring = bring or gap < spec["load_radius"]
			keep = keep or gap < spec["unload_radius"]
			urgent = urgent or gap < TILE
		for spot in wheels:
			var gap := spot.distance_to(middle)
			bring = bring or gap < spec["buggy_radius"]
			keep = keep or gap < spec["buggy_radius"] + TILE * 0.5
			urgent = urgent or gap < TILE
		if row["near"] == null and bring:
			_bring(key, urgent)
		elif row["near"] != null and not keep:
			_let_go(key)


func load_all() -> void:
	for key: Vector2i in _chunks:
		if _chunks[key]["near"] == null:
			_bring(key, true)
	while work():
		pass


## Do one waiting piece of work. False when there is none.
func work() -> bool:
	while not _jobs.is_empty():
		var job: Callable = _jobs.pop_front()
		if job.is_valid():
			job.call()
			return true
	return false


func loaded() -> Array:
	return _chunks.keys().filter(func(key: Vector2i) -> bool: return _chunks[key]["near"] != null)


func chunk_count() -> int:
	return _chunks.size()


func _bring(key: Vector2i, first: bool) -> void:
	var near := Node3D.new()
	near.name = "Chunk_%d_%d" % [key.x, key.y]
	add_child(near)
	_chunks[key]["near"] = near
	var jobs: Array[Callable] = [_near_ground.bind(near, key), _near_trees.bind(near, key)]
	if drawn:
		jobs.append(_near_growth.bind(near, key))
	if first:
		jobs.reverse()
		for job in jobs:
			_jobs.push_front(job)
	else:
		_jobs.append_array(jobs)


func _let_go(key: Vector2i) -> void:
	var row: Dictionary = _chunks[key]
	for body in row["near"].find_children("*", "StaticBody3D", false, false):
		grounds.erase(body)
		if is_instance_valid(walker):
			walker.remove_collision_exception_with(body)
	var near: Node3D = row["near"]
	_jobs = _jobs.filter(func(job: Callable) -> bool: return job.get_bound_arguments()[0] != near)
	near.queue_free()
	row["near"] = null


func _near_ground(near: Variant, key: Vector2i) -> void:
	if not is_instance_valid(near) or near.is_queued_for_deletion():
		return
	var mesh: ArrayMesh = _chunks[key]["ground"] if drawn else _ground_mesh(key)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	_ground_body("Ground", near).add_child(shape)


func _near_trees(near: Variant, key: Vector2i) -> void:
	if not is_instance_valid(near) or near.is_queued_for_deletion():
		return
	var plan := _planting(key)
	var solid := StaticBody3D.new()
	solid.name = "Trunks"
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.3
	trunk.height = 5.0
	for kind: String in ["pine", "aspen"]:
		for place: Transform3D in plan[kind]:
			var shape := CollisionShape3D.new()
			shape.shape = trunk
			shape.position = place.origin + Vector3(0, 2.4, 0)
			solid.add_child(shape)
	for place: Transform3D in plan["rock"]:
		var size := place.basis.get_scale()
		if size.x < 0.8:
			continue
		var ball := SphereShape3D.new()
		ball.radius = size.x * 0.82
		var shape := CollisionShape3D.new()
		shape.shape = ball
		shape.position = place.origin
		solid.add_child(shape)
	near.add_child(solid)
	if not drawn:
		return
	_scatter(near, "pine", plan["pine"], 0.0, 150.0, true)
	_scatter(near, "aspen", plan["aspen"], 0.0, 150.0, true)
	_scatter(near, "rock", plan["rock"], 0.0, 170.0, true)


func _near_growth(near: Variant, key: Vector2i) -> void:
	if not is_instance_valid(near) or near.is_queued_for_deletion():
		return
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(key) + 7
	var tufts: Array[Transform3D] = []
	var bushes: Array[Transform3D] = []
	var from := _spot(key.x * STEPS, key.y * STEPS)
	for i in 460:
		var spot := from + Vector2(dice.randf(), -dice.randf()) * TILE
		var size := dice.randf_range(0.55, 1.05)
		var turn := dice.randf() * TAU
		if not _open_ground(spot, 7.4) or _trail_gap(spot) < 1.6:
			continue
		var under := soil_plane(spot.x, spot.y)
		if under.normal.y < 0.86:
			continue
		var into := bushes if i % 14 == 0 else tufts
		into.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), Vector3(spot.x, soil_at(spot) - 0.03, spot.y)))
	_scatter(near, "tuft", tufts, 0.0, 110.0, false)
	_scatter(near, "bush", bushes, 0.0, 140.0, false)


## What stays of a chunk at any distance: its ground, and trees in a third of the triangles.
## The ground is never simplified. It is only 512 triangles, and on these slopes a coarser
## grid is many metres off the one the trees stand on.
func _outline(key: Vector2i) -> void:
	var mesh := _ground_mesh(key)
	_chunks[key]["ground"] = mesh
	_draw_ground(mesh, self)
	var plan := _planting(key)
	var trees := Node3D.new()
	trees.name = "FarTrees_%d_%d" % [key.x, key.y]
	add_child(trees)
	_scatter(trees, "pine_far", plan["pine"], 150.0, 0.0, false)
	_scatter(trees, "aspen_far", plan["aspen"], 150.0, 0.0, false)


func _wooded(spot: Vector2) -> float:
	var woods := smoothstep(-0.30, 0.02, _rough.get_noise_2d(spot.x * 0.8 + 70.0, spot.y * 0.8))
	# A meadow opens around the lodge, and the lookout stands above the trees.
	woods *= smoothstep(30.0, 62.0, spot.distance_to(Vector2(66, -1022)))
	return woods * smoothstep(20.0, 46.0, spot.distance_to(Vector2(LOOKOUT.x, LOOKOUT.z)))


func _open_ground(spot: Vector2, off_road: float) -> bool:
	if not covers(spot.x, spot.y):
		return false
	var i := roundi((spot.x - WEST) / GRID)
	var j := roundi((SOUTH - spot.y) / GRID)
	if _gaps[j * COLUMNS + i] < off_road + GRID and _closest(spot)["gap"] < off_road:
		return false
	for pad: Array in LOTS + LEVELS:
		if (pad[0] as Rect2).grow(1.5).has_point(spot):
			return false
	return spot.distance_to(Vector2(LOOKOUT.x, LOOKOUT.z)) > 11.0


## How far a trunk goes into the ground, so its downhill side is not left in the air.
static func _root(normal: Vector3, size: float) -> Vector3:
	return Vector3(0, 0.15 + 0.3 * size * sqrt(1.0 - normal.y * normal.y) / normal.y, 0)


## Where things grow in a chunk. Every game and server rolls the same dice for it.
func _planting(key: Vector2i) -> Dictionary:
	if _chunks[key].has("plan"):
		return _chunks[key]["plan"]
	const CELL := 6.4
	var plan := {"pine": [], "aspen": [], "rock": []}
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(key)
	var from := _spot(key.x * STEPS, key.y * STEPS)
	for b in int(TILE / CELL):
		for a in int(TILE / CELL):
			var spot := from + Vector2(a + dice.randf_range(0.1, 0.9), -(b + dice.randf_range(0.1, 0.9))) * CELL
			var roll := dice.randf()
			var size := dice.randf_range(0.8, 1.4)
			var turn := dice.randf() * TAU
			var stone := dice.randf()
			if not _open_ground(spot, 11.5) or _trail_gap(spot) < 3.0:
				continue
			var normal := soil_plane(spot.x, spot.y).normal
			var slope := normal.y
			var ground := Vector3(spot.x, soil_at(spot), spot.y)
			var gorge := _gorge(spot)
			if stone < (0.03 + 0.16 * smoothstep(0.92, 0.72, slope) + 0.12 * float(gorge > 0.3)):
				var big := lerpf(0.45, 1.9, pow(dice.randf(), 2.0))
				var flat := dice.randf_range(0.6, 0.9)
				if _footing_slope(spot) > RESTING:
					plan["rock"].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(1.0, flat, 1.0) * big), ground + Vector3(0, big * 0.12, 0)))
				continue
			if gorge > 0.2 or roll > lerpf(0.05, 0.62, _wooded(spot)) or _footing_slope(spot) < ROOTED:
				continue
			var low := ground.y < 62.0 and _rough.get_noise_2d(spot.x * 1.4 + 40.0, spot.y * 1.4 + 500.0) > 0.17
			plan["aspen" if low else "pine"].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(size, size * dice.randf_range(0.95, 1.3), size)), ground - _root(normal, size)))
	_chunks[key]["plan"] = plan
	return plan


func _scatter(into: Node3D, kind: String, places: Array, from: float, to: float, shadows: bool) -> void:
	if places.is_empty():
		return
	var box := AABB(places[0].origin, Vector3.ZERO)
	for place: Transform3D in places:
		box = box.expand(place.origin)
	var middle := box.get_center()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = _plant(kind)
	many.instance_count = places.size()
	for i in places.size():
		var place: Transform3D = places[i]
		many.set_instance_transform(i, Transform3D(place.basis, place.origin - middle))
		var tone := 0.84 + 0.3 * fposmod(place.origin.x * 3.7 + place.origin.z * 1.9, 1.0)
		many.set_instance_color(i, Color(tone, tone, tone * 0.97))
	var field := MultiMeshInstance3D.new()
	field.multimesh = many
	field.position = middle
	field.material_override = Kit.surface("flat")
	field.visibility_range_begin = from
	field.visibility_range_end = to
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(field)


static func _plant(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	match kind:
		"pine": _meshes[kind] = Kit._pine(true)
		"pine_far": _meshes[kind] = Kit._pine(false)
		"tuft": _meshes[kind] = Kit._tuft()
		"bush": _meshes[kind] = Kit._bush()
		_:
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			var near := kind == "aspen"
			if kind == "rock":
				Kit._ball(tool, Vector3(0, 0, 0), Vector3(1.0, 0.95, 0.86), GRANITE, 1)
			else:
				# Quaking aspen: a slim pale trunk under a light crown.
				Kit._cone(tool, 0.0, 0.19, 5.2, Color("E6E2D3"), 6 if near else 3, 0.0, 0.1)
				Kit._ball(tool, Vector3(0, 5.6, 0), Vector3(1.35, 1.9, 1.35), Color("9DB83F"), 1 if near else 0)
				if near:
					Kit._ball(tool, Vector3(0.75, 4.5, 0.3), Vector3(0.85, 0.95, 0.8), Color("86A836"), 0)
					Kit._ball(tool, Vector3(-0.6, 4.9, -0.45), Vector3(0.85, 1.0, 0.85), Color("B7C44B"), 0)
			_meshes[kind] = tool.commit()
	return _meshes[kind]


# Beyond the edge

## The peaks behind the pass. They carry on from the ridges that close the region, and
## nobody can reach them, so they are only drawn.
func _peaks() -> void:
	const OUT := 18
	var wide := int((EAST - WEST) / PEAK_CELL) + OUT * 2
	var long := int((SOUTH - NORTH) / PEAK_CELL) + OUT
	var points: Array[Vector3] = []
	for j in long + 1:
		for i in wide + 1:
			var spot := Vector2(WEST + (i - OUT) * PEAK_CELL, SOUTH - j * PEAK_CELL)
			points.append(Vector3(spot.x, _peak(spot), spot.y))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in long:
		for i in wide:
			if i >= OUT and i < wide - OUT and j < long - OUT:
				continue
			var a := points[j * (wide + 1) + i]
			var b := points[j * (wide + 1) + i + 1]
			var c := points[(j + 1) * (wide + 1) + i]
			var d := points[(j + 1) * (wide + 1) + i + 1]
			# Turning every other cell keeps the ridges from all leaning one way.
			for face: Array in ([[a, c, b], [b, c, d]] if (i + j) % 2 else [[a, c, d], [a, d, b]]):
				var normal: Vector3 = (face[2] - face[0]).cross(face[1] - face[0]).normalized()
				var middle: Vector3 = (face[0] + face[1] + face[2]) / 3.0
				var wobble := _rough.get_noise_2d(middle.x * 3.0, middle.z * 3.0)
				var tint := Color("2C5A38").lerp(Color("3C6B3C"), 0.5 + wobble)
				tint = tint.lerp(Color("5F6068").lerp(Color("7A756F"), 0.5 + wobble), smoothstep(96.0, 132.0, middle.y + wobble * 40.0 + (1.0 - normal.y) * 70.0))
				tint = tint.lerp(SNOW, smoothstep(158.0, 176.0, middle.y + wobble * 34.0 - (1.0 - normal.y) * 24.0))
				for corner: Vector3 in face:
					tool.set_normal(normal)
					tool.set_color(tint)
					tool.add_vertex(corner)
	var range_mesh := MeshInstance3D.new()
	range_mesh.name = "Peaks"
	range_mesh.mesh = tool.commit()
	range_mesh.material_override = Kit.surface("flat")
	range_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(range_mesh)
	peak_trees = _peak_trees(points, wide, long)
	_scatter(self, "pine_far", peak_trees, 0.0, 0.0, false)


## Trees on the peaks. They stand on the big flat faces that are drawn, not on the finer
## folds of `_peak()`, which the faces cut across.
func _peak_trees(points: Array[Vector3], wide: int, long: int) -> Array[Transform3D]:
	var trees: Array[Transform3D] = []
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	for i in 9000:
		var spot := Vector2(dice.randf_range(WEST - 200, EAST + 200), dice.randf_range(NORTH - 170, SOUTH - 60))
		var size := dice.randf_range(1.1, 1.7)
		if Rect2(WEST, NORTH, EAST - WEST, SOUTH - NORTH).has_point(spot) or _rough.get_noise_2dv(spot) < -0.12:
			continue
		var under := _peak_plane(points, wide, long, spot)
		var y := (under.d - under.normal.x * spot.x - under.normal.z * spot.y) / under.normal.y
		var least := under.normal.y
		for way: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			least = minf(least, _peak_plane(points, wide, long, spot + way * 9.0).normal.y)
		if least > RESTING and y > 6.0 and y < 118.0:
			trees.append(Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3(spot.x, y, spot.y) - _root(under.normal, size)))
	return trees


static func _peak_plane(points: Array[Vector3], wide: int, long: int, spot: Vector2) -> Plane:
	var u := (spot.x - points[0].x) / PEAK_CELL
	var v := (points[0].z - spot.y) / PEAK_CELL
	var i := clampi(int(u), 0, wide - 1)
	var j := clampi(int(v), 0, long - 1)
	u -= i
	v -= j
	var a := points[j * (wide + 1) + i]
	var b := points[j * (wide + 1) + i + 1]
	var c := points[(j + 1) * (wide + 1) + i]
	var d := points[(j + 1) * (wide + 1) + i + 1]
	var under: Plane
	if (i + j) % 2:
		under = Plane(a, c, b) if u + v < 1.0 else Plane(b, c, d)
	else:
		under = Plane(a, c, d) if v > u else Plane(a, d, b)
	return under if under.normal.y > 0.0 else -under


func _peak(spot: Vector2) -> float:
	var inside := spot.clamp(Vector2(WEST, NORTH), Vector2(EAST, SOUTH))
	var off := spot.distance_to(inside)
	var rim := _heights[roundi((SOUTH - inside.y) / GRID) * COLUMNS + roundi((inside.x - WEST) / GRID)]
	var fold := 1.0 - absf(_rough.get_noise_2d(spot.x * 0.42 + 300.0, spot.y * 0.42)) * 2.4
	var tall := 40.0 + 150.0 * clampf(fold, 0.0, 1.0) + 26.0 * _rough.get_noise_2dv(spot * 1.8)
	var h := rim - 2.0 + smoothstep(0.0, 230.0, off) * tall
	# Down to the plains at the outer rim, and beside the home zone's own hills.
	h = lerpf(h, -110.0, smoothstep(300.0, 432.0, off))
	return h if off == 0.0 else lerpf(-60.0, h, smoothstep(0.0, 190.0, SOUTH - spot.y))


func _creek() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x := -186.0
	var row := 0
	while x <= 172.0:
		for side: float in [-1.0, 1.0]:
			tool.set_normal(Vector3.UP)
			tool.set_color(Color.WHITE)
			tool.add_vertex(Vector3(x, GORGE_FLOOR + 0.55, _gorge_middle(x) + side * (4.6 + 1.2 * sin(x * 0.13))))
		if row > 0:
			var a := (row - 1) * 2
			for step: int in [0, 2, 1, 1, 2, 3]:
				tool.add_index(a + step)
		row += 1
		x += 6.0
	var water := MeshInstance3D.new()
	water.name = "Creek"
	water.mesh = tool.commit()
	var paint := ShaderMaterial.new()
	paint.shader = load("res://shaders/mountain_creek.gdshader")
	water.material_override = paint
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


# Places

## A straight piece between two points, `size` across and tall, its top along the line.
func _beam(kind: String, from: Vector3, to: Vector3, size: Vector2, tint: Color, solid := false) -> void:
	var way := to - from
	var before: Transform3D = kit.at
	var turn := Basis.looking_at(way.normalized(), Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT)
	kit.at = kit.at * Transform3D(turn, (from + to) * 0.5)
	kit.hull(kind, Kit.ring(Vector3(0, -size.y * 0.5, 0), size.x, way.length()), Kit.ring(Vector3(0, size.y * 0.5, 0), size.x, way.length()), tint, true)
	if solid:
		kit.solid(Vector3.ZERO, Vector3(size.x, size.y, way.length()))
	kit.at = before


## A concrete arch over the gorge, in the manner of the old mountain highways.
func _bridge() -> void:
	const SPAN := 27.0
	kit.reach = 700.0
	kit.within(BRIDGE_AT, 0.0, func() -> void:
		var long := BRIDGE.y - BRIDGE.x
		kit.box("concrete", Vector3(0, -0.55, 0), Vector3(13.6, 0.9, long), PARAPET.darkened(0.14))
		kit.solid(Vector3(0, -0.6, 0), Vector3(13.6, 0.9, long))
		var arch := func(z: float) -> float: return -2.0 - 13.5 * pow(z / SPAN, 2.0)
		for side: float in [-1.0, 1.0]:
			var x := side * 4.9
			_beam("concrete", Vector3(side * 5.6, -1.35, -long * 0.5), Vector3(side * 5.6, -1.35, long * 0.5), Vector2(0.9, 0.8), PARAPET.darkened(0.06))
			for i in 12:
				var a := lerpf(-SPAN, SPAN, i / 12.0)
				var b := lerpf(-SPAN, SPAN, (i + 1) / 12.0)
				_beam("concrete", Vector3(x, arch.call(a), a), Vector3(x, arch.call(b), b), Vector2(1.5, 1.4), PARAPET.darkened(0.02), true)
			for i in 9:
				var z := (i - 4) * 6.0
				var foot: float = arch.call(z)
				if foot < -2.6:
					kit.box("concrete", Vector3(x, (foot - 1.0) * 0.5, z), Vector3(0.9, -1.0 - foot, 0.8), PARAPET.darkened(0.08), true)
			# The parapet: a kerb, stout posts and two rails to look out between.
			kit.box("concrete", Vector3(side * 6.2, 0.2, 0), Vector3(0.7, 0.6, long), PARAPET, false)
			for i in 18:
				var z := -long * 0.5 + (i + 0.5) * long / 18.0
				kit.box("concrete", Vector3(side * 6.2, 0.82, z), Vector3(0.42, 0.7, 0.5), PARAPET.lightened(0.06))
			kit.box("concrete", Vector3(side * 6.2, 1.22, 0), Vector3(0.56, 0.18, long), PARAPET.lightened(0.1))
			kit.solid(Vector3(side * 6.2, 0.6, 0), Vector3(0.6, 1.4, long))
			for end: float in [-1.0, 1.0]:
				kit.bevel("concrete", Vector3(side * 6.2, 0.75, end * (long * 0.5 + 0.2)), Vector3(1.2, 1.9, 1.2), PARAPET.lightened(0.08), 0.08, true)
				kit.box("concrete", Vector3(side * 6.2, 1.78, end * (long * 0.5 + 0.2)), Vector3(1.4, 0.16, 1.4), PARAPET.darkened(0.12))
				kit.box("flat", Vector3(side * 6.2, 1.0, end * (long * 0.5 + 0.84)), Vector3(0.5, 0.7, 0.05), Kit.SUN)
		for i in 5:
			var z := (i - 2) * 9.0
			_beam("concrete", Vector3(-4.9, arch.call(z) - 0.1, z), Vector3(4.9, arch.call(z) - 0.1, z), Vector2(0.7, 0.7), PARAPET.darkened(0.12))
	)
	kit.reach = 0.0
	# Left where they stopped, each with a lane to get past.
	kit._car(WRECKS[0], 84.0, Kit.CORAL)
	kit._car(WRECKS[1], -96.0, Color("5B79A8"), true)


func _overlook() -> void:
	var area: Rect2 = LOTS[0][0]
	var y: float = LOTS[0][1]
	_lot(area, y)
	# A low stone wall along the drop, open to the road.
	var corners := [Vector2(area.position.x + 2.6, area.position.y), Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x + 6.0, area.end.y)]
	for i in 3:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[i + 1]
		_beam("concrete", Vector3(a.x, y + 0.35, a.y), Vector3(b.x, y + 0.35, b.y), Vector2(0.55, 0.9), GRANITE, true)
		_beam("concrete", Vector3(a.x, y + 0.86, a.y), Vector3(b.x, y + 0.86, b.y), Vector2(0.72, 0.14), GRANITE.lightened(0.2))
	kit.within(Vector3(area.end.x - 6.0, y, area.position.y + 1.6), 0.0, func() -> void:
		for x: float in [-1.0, 1.0]:
			kit.rod("metal", Vector3(x * 2.4, 0, 0), Vector3(x * 2.4, 1.15, 0), 0.09, 0.07, Kit.STEEL, 8)
			kit.bevel("metal", Vector3(x * 2.4, 1.36, 0), Vector3(0.46, 0.36, 0.34), Kit.TEAL.darkened(0.1), 0.06)
			kit.rod("metal", Vector3(x * 2.4, 1.38, 0.1), Vector3(x * 2.4, 1.34, -0.34), 0.13, 0.15, Kit.STEEL.darkened(0.3), 10)
			kit.solid(Vector3(x * 2.4, 0.75, 0), Vector3(0.4, 1.5, 0.4))
		_panel(["CANYON", "OVERLOOK"], 1.3)
	)
	_picnic(Vector3(area.end.x - 4.6, y, area.end.y - 4.6), 20.0)
	kit._car(Vector3(area.position.x + 8.6, y, area.end.y - 4.4), 90.0, Kit.SUN)


## Bays painted on a paved lot. The paving itself is drawn here and is solid with the road.
func _lot(area: Rect2, y: float) -> void:
	var middle := area.get_center()
	kit.box("asphalt", Vector3(middle.x, y - 0.506, middle.y), Vector3(area.size.x, 1.0, area.size.y), Kit.ASPHALT.lightened(0.32))


func _bays(from: Vector3, count: int, deep: float) -> void:
	for i in count + 1:
		kit.box("flat", from + Vector3(i * 3.2, 0.002, deep * 0.5), Vector3(0.12, 0.01, absf(deep)), Kit.LINE_WHITE)


## A routed timber sign on two posts, facing +z.
func _panel(lines: Array, low := 1.7) -> void:
	var tall := 0.62 * lines.size() + 0.34
	var wide := 0.0
	for text: String in lines:
		wide = maxf(wide, text.length() * 0.36 + 0.8)
	for x: float in [-1.0, 1.0]:
		kit.box("boards", Vector3(x * wide * 0.5, (low + tall) * 0.5, -0.06), Vector3(0.24, low + tall + 0.24, 0.24), LOG_DARK, true)
	kit.box("boards", Vector3(0, low + tall * 0.5, 0), Vector3(wide, tall, 0.14), RUST)
	for y: float in [low, low + tall]:
		kit.box("boards", Vector3(0, y, 0.02), Vector3(wide + 0.1, 0.12, 0.2), LOG)
	for i in lines.size():
		kit.words(lines[i], Vector3(0, low + tall - 0.47 - i * 0.62, 0.085), 0.5, Kit.CREAM if i else Kit.SUN)


func _picnic(spot: Vector3, yaw: float) -> void:
	kit.within(spot, yaw, func() -> void:
		kit.box("boards", Vector3(0, 0.76, 0), Vector3(2.0, 0.08, 0.8), LOG)
		for side: float in [-1.0, 1.0]:
			kit.box("boards", Vector3(0, 0.45, side * 0.75), Vector3(2.0, 0.07, 0.3), LOG)
			kit.box("boards", Vector3(side * 0.7, 0.38, 0), Vector3(0.12, 0.76, 1.5), LOG_DARK)
		kit.solid(Vector3(0, 0.4, 0), Vector3(2.0, 0.8, 1.7))
	)


func _lodge() -> void:
	const WIDE := 18.0
	const DEEP := 13.0
	const TALL := 3.5
	var lot: Rect2 = LOTS[1][0]
	_lot(lot, LODGE.y)
	_bays(Vector3(lot.position.x + 8.0, LODGE.y, lot.end.y - 6.4), 11, 5.6)
	kit.reach = 700.0
	kit.within(LODGE + Vector3(0, SOIL, 0), 0.0, func() -> void:
		var inner := Color("D9B98A")
		kit.box("boards", Vector3(0, -0.4, -DEEP * 0.5), Vector3(WIDE + 0.3, 1.0, DEEP + 0.3), Color("B07F4E"), true)
		# Log walls on a granite foot, with a double door and wide windows to the front.
		kit._pierced("boards", LOG, WIDE, TALL, [[-6.2, 2.4, 1.0, 2.7], [-2.95, 1.5, 1.0, 2.7], [0.0, 2.6, 0.0, 2.6], [2.95, 1.5, 1.0, 2.7], [6.2, 2.4, 1.0, 2.7]], inner, Kit.TRIM, 0.3)
		kit.within(Vector3(0, 0, -DEEP), 180.0, kit._pierced.bind("boards", LOG, WIDE, TALL, [[-5.4, 2.0, 1.0, 2.6], [0.0, 1.8, 0.0, 2.4], [5.4, 2.0, 1.0, 2.6]], inner, Kit.TRIM, 0.3))
		for side: float in [-1.0, 1.0]:
			kit.within(Vector3(side * WIDE * 0.5, 0, -DEEP * 0.5), side * 90.0, kit._pierced.bind("boards", LOG.darkened(0.06), DEEP, TALL, [[-3.4, 2.0, 1.0, 2.6], [3.4, 2.0, 1.0, 2.6]], inner, Kit.TRIM, 0.3))
			for i in 7:
				# Courses of logs, proud of the wall.
				for z: float in [0.12, -DEEP - 0.12]:
					kit.box("boards", Vector3(side * (WIDE * 0.5 + 0.12), 0.25 + i * 0.5, z), Vector3(0.7, 0.42, 0.42), LOG_DARK.lightened(0.05 * (i % 2)))
			for front: float in [0.1, -DEEP - 0.1]:
				var gaps := [[1.3, 9.0]] if front > 0.0 else [[0.9, 9.0]]
				for gap: Array in gaps:
					var width: float = gap[1] - gap[0] - 0.2
					kit.box("concrete", Vector3(side * (gap[0] + 0.2 + width * 0.5), 0.42, front), Vector3(width, 0.96, 0.26), GRANITE)
			kit.box("concrete", Vector3(side * (WIDE * 0.5 + 0.1), 0.42, -DEEP * 0.5), Vector3(0.26, 0.96, DEEP), GRANITE.darkened(0.05))
		var roof := [[WIDE * 0.5, TALL], [0.0, TALL + 5.4]]
		kit.within(Vector3(0, 0, -DEEP * 0.5 + 0.9), 0.0, kit._roof.bind("sheet", ROOF_GREEN, roof, DEEP + 3.4, 1.2))
		kit._gable("boards", LOG.lightened(0.05), roof)
		kit.within(Vector3(0, 0, -DEEP), 180.0, kit._gable.bind("boards", LOG.lightened(0.05), roof))
		# Glass under the front gable, between timbers.
		for i in 6:
			var x := (i - 2.5) * 1.5
			var top := TALL + 5.4 - (absf(x) + 0.75) * 0.6 - 0.7
			kit.box("glass", Vector3(x, (TALL + 0.5 + top) * 0.5, 0.04), Vector3(1.32, top - TALL - 0.5, 0.06), GLASS)
		for i in 7:
			var x := (i - 3) * 1.5
			kit.box("boards", Vector3(x, TALL + 0.4 + (4.7 - absf(x) * 0.6) * 0.5, 0.1), Vector3(0.18, 4.7 - absf(x) * 0.6, 0.16), LOG_DARK)
		kit.box("boards", Vector3(0, TALL + 0.34, 0.14), Vector3(WIDE, 0.34, 0.3), LOG_DARK)
		_porch(WIDE)
		_chimney(Vector3(WIDE * 0.5 + 0.62, 0, -DEEP * 0.5))
		kit.box("boards", Vector3(0, 3.28, 3.42), Vector3(8.4, 0.72, 0.16), RUST)
		kit.words("TIMBER MOUNTAIN LODGE", Vector3(0, 3.28, 3.52), 0.56, Kit.CREAM)
		kit.reach = Kit.NEAR
		_lodge_inside(DEEP)
		kit.reach = 700.0
	)
	kit.reach = 0.0
	_zone.wooden.append(Rect2(LODGE.x - WIDE * 0.5, LODGE.z - DEEP, WIDE, DEEP + 3.2))
	_lodge_yard(lot)


func _porch(wide: float) -> void:
	kit.box("boards", Vector3(0, -0.4, 1.65), Vector3(wide, 1.0, 3.1), Color("9A6B41"), true)
	kit.turned("boards", Vector3(0, -0.098, 3.68), Vector3(3.4, 0.2, 1.03), Vector3(11.3, 0, 0), Color("9A6B41"), true)
	for i in 6:
		var x := (i - 2.5) * (wide - 0.8) / 5.0
		kit.rod("boards", Vector3(x, 0, 2.95), Vector3(x, 3.0, 2.95), 0.19, 0.17, LOG_DARK, 8)
		kit.column(Vector3(x, 0, 2.95), 0.2, 3.0)
		if i in [2]:
			continue
		if i < 5:
			var mid := x + (wide - 0.8) / 10.0
			for y: float in [0.5, 0.95]:
				kit.box("boards", Vector3(mid, y, 2.95), Vector3((wide - 0.8) / 5.0, 0.13, 0.13), LOG)
			kit.solid(Vector3(mid, 0.5, 2.95), Vector3((wide - 0.8) / 5.0, 1.0, 0.16))
	kit.box("boards", Vector3(0, 2.98, 2.95), Vector3(wide, 0.26, 0.3), LOG_DARK)
	kit.turned("sheet", Vector3(0, 3.36, 1.75), Vector3(wide + 0.8, 0.14, 3.9), Vector3(9, 0, 0), ROOF_GREEN.lightened(0.05), true)


func _chimney(foot: Vector3) -> void:
	kit.taper("concrete", foot, Vector2(1.5, 3.0), Vector2(1.4, 2.6), 3.2, GRANITE.darkened(0.04))
	kit.taper("concrete", foot + Vector3(0, 3.2, 0), Vector2(1.4, 2.0), Vector2(1.3, 1.6), 5.8, GRANITE)
	kit.box("concrete", foot + Vector3(0, 9.1, 0), Vector3(1.7, 0.3, 2.0), GRANITE.lightened(0.15))
	kit.solid(foot + Vector3(0, 4.5, 0), Vector3(1.5, 9.0, 2.8))


func _lodge_inside(deep: float) -> void:
	kit.box("flat", Vector3(0, 0.106, -deep * 0.5), Vector3(5.4, 0.01, 4.0), Kit.CORAL.darkened(0.25))
	kit.box("flat", Vector3(0, 0.11, -deep * 0.5), Vector3(4.6, 0.01, 3.2), Kit.CREAM.darkened(0.1))
	for x: float in [-4.4, 4.4]:
		for z: float in [-3.6, -9.4]:
			kit.rod("boards", Vector3(x, 0.1, z), Vector3(x, 4.6, z), 0.22, 0.2, LOG_DARK, 8)
			kit.column(Vector3(x, 0, z), 0.24, 4.0)
	for z: float in [-3.6, -9.4]:
		kit.box("boards", Vector3(0, 4.3, z), Vector3(13.8, 0.34, 0.3), LOG_DARK)
	# A stone hearth on the chimney wall.
	kit.box("concrete", Vector3(8.2, 1.9, -deep * 0.5), Vector3(0.8, 3.6, 2.6), GRANITE, true)
	kit.box("flat", Vector3(7.78, 0.75, -deep * 0.5), Vector3(0.06, 1.1, 1.3), Color("17120F"))
	kit.box("boards", Vector3(7.7, 1.6, -deep * 0.5), Vector3(0.5, 0.18, 2.8), LOG_DARK)
	for z: float in [-1.9, 1.9]:
		kit.bevel("flat", Vector3(4.9, 0.42, -deep * 0.5 + z), Vector3(2.0, 0.5, 0.9), Kit.ORANGE.darkened(0.2), 0.06)
		kit.bevel("flat", Vector3(4.9, 0.78, -deep * 0.5 + z * 1.18), Vector3(2.0, 0.72, 0.24), Kit.ORANGE.darkened(0.28), 0.06)
		kit.solid(Vector3(4.9, 0.5, -deep * 0.5 + z), Vector3(2.0, 0.9, 0.9))
	# The desk, and maps and keys behind it.
	kit.box("boards", Vector3(-6.0, 0.62, -7.6), Vector3(0.8, 1.05, 4.0), LOG, true)
	kit.box("boards", Vector3(-6.0, 1.18, -7.6), Vector3(1.0, 0.08, 4.2), LOG_DARK)
	kit.box("flat", Vector3(-8.62, 1.9, -7.6), Vector3(0.05, 1.3, 2.4), Color("CFE0C4"))
	kit.box("flat", Vector3(-8.6, 1.9, -7.6), Vector3(0.05, 0.1, 2.0), Kit.CORAL)
	_picnic(Vector3(-5.6, 0.1, -3.0), 0.0)
	kit._light(Vector3(0, 3.6, -deep * 0.5), 1.1, 11.0)


func _lodge_yard(lot: Rect2) -> void:
	kit.within(Vector3(lot.end.x - 3.2, LODGE.y, lot.position.y + 0.4), -24.0, _panel.bind(["LOOKOUT TRAIL", "FIRE TOWER 0.1 MI"], 1.1))
	kit.within(Vector3(lot.position.x + 1.6, LODGE.y, lot.position.y - 1.4), 14.0, _panel.bind(["TRAILHEAD", "ELEV 9,114 FT"], 1.1))
	# Split firewood under the eaves, and a table in the sun.
	for i in 14:
		var spot := LODGE + Vector3(-10.4, 0.16 + (i / 5) * 0.3, -3.4 - (i % 5) * 0.62)
		kit.rod("boards", spot + Vector3(-0.55, 0, 0), spot + Vector3(0.55, 0, 0), 0.16, 0.15, LOG.lightened(0.06 * (i % 3)), 7)
	kit.solid(LODGE + Vector3(-10.4, 0.45, -4.6), Vector3(1.2, 0.9, 3.3))
	_picnic(LODGE + Vector3(-13.0, 0, 1.8), 72.0)
	_picnic(LODGE + Vector3(13.6, 0, 1.4), 100.0)
	kit._pickup(Vector3(lot.position.x + 28.8, LODGE.y, lot.end.y - 3.6), 90.0, Color("D7DBD6"))
	kit._car(Vector3(lot.position.x + 38.4, LODGE.y, lot.end.y - 3.6), 90.0, Kit.TEAL)
	kit._crates(LODGE + Vector3(7.4, 0.1, 1.2))
	# The flag that says the lodge is open.
	var pole := Vector3(lot.position.x + 4.0, LODGE.y, lot.position.y + 4.0)
	kit.rod("metal", pole, pole + Vector3(0, 9.0, 0), 0.09, 0.05, Kit.RAIL, 8)
	kit.column(pole, 0.12, 4.0)
	kit.box("flat", pole + Vector3(1.05, 8.2, 0), Vector3(2.0, 1.2, 0.04), Kit.TEAL.darkened(0.1))
	kit.box("flat", pole + Vector3(1.05, 8.2, 0), Vector3(2.0, 0.34, 0.06), Kit.CREAM)


## A cab on braced legs, with a walk all the way round and stairs in two flights.
func _lookout() -> void:
	const FLOOR := 9.0
	const DECK_HALF := 3.7
	const CAB := 2.3
	var steel := Color("7A6A58")
	kit.reach = 900.0
	kit.within(LOOKOUT + Vector3(0, SOIL, 0), 0.0, func() -> void:
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				kit.bevel("concrete", Vector3(x * 3.3, 0.1, z * 3.3), Vector3(1.0, 0.7, 1.0), GRANITE, 0.06, true)
				_beam("boards", Vector3(x * 3.3, 0.3, z * 3.3), Vector3(x * 2.7, FLOOR - 0.2, z * 2.7), Vector2(0.36, 0.36), LOG_DARK, true)
		for tier in 2:
			var low := 0.6 + tier * 4.1
			var high := low + 4.1
			var a := lerpf(3.3, 2.7, low / FLOOR)
			var b := lerpf(3.3, 2.7, high / FLOOR)
			for turn in 4:
				kit.within(Vector3.ZERO, turn * 90.0, func() -> void:
					_beam("boards", Vector3(-a, low, a), Vector3(b, high, b), Vector2(0.14, 0.2), LOG)
					_beam("boards", Vector3(a, low, a), Vector3(-b, high, b), Vector2(0.14, 0.2), LOG)
					_beam("boards", Vector3(-b, high, b), Vector3(b, high, b), Vector2(0.16, 0.22), LOG)
				)
		# The walk, its rail, and the gap where the stairs arrive.
		kit.box("boards", Vector3(0, FLOOR - 0.1, 0), Vector3(DECK_HALF * 2, 0.2, DECK_HALF * 2), Color("A5774A"), true)
		for turn in 4:
			kit.within(Vector3(0, FLOOR, 0), turn * 90.0, func() -> void:
				var from := -DECK_HALF
				var to := DECK_HALF if turn else 2.2
				for y: float in [0.55, 1.05]:
					kit.box("boards", Vector3((from + to) * 0.5, y, DECK_HALF - 0.08), Vector3(to - from, 0.1, 0.1), LOG)
				for i in 5:
					var x := lerpf(from, to, i / 4.0)
					kit.box("boards", Vector3(x, 0.54, DECK_HALF - 0.08), Vector3(0.12, 1.08, 0.12), LOG_DARK)
				kit.solid(Vector3((from + to) * 0.5, 0.55, DECK_HALF - 0.05), Vector3(to - from, 1.1, 0.1))
			)
		_cab(FLOOR, CAB)
		_flight(Vector3(2.4, -0.1, 5.95), Vector3(-4.5, FLOOR * 0.5, 5.95), 1.3)
		_flight(Vector3(-4.6, FLOOR * 0.5, 4.5), Vector3(2.1, FLOOR, 4.5), 1.3)
		kit.box("boards", Vector3(-5.4, FLOOR * 0.5 - 0.1, 5.2), Vector3(1.7, 0.2, 2.9), Color("A5774A"), true)
		kit.box("boards", Vector3(2.95, FLOOR - 0.1, 4.45), Vector3(1.6, 0.2, 1.55), Color("A5774A"), true)
		for post: Array in [[Vector3(-6.1, 0, 3.9), FLOOR * 0.5], [Vector3(-6.1, 0, 6.5), FLOOR * 0.5], [Vector3(-4.7, 0, 6.5), FLOOR * 0.5], [Vector3(3.6, 0, 5.1), FLOOR]]:
			_beam("boards", post[0] - Vector3(0, 0.4, 0), post[0] + Vector3(0, post[1] + 1.0, 0), Vector2(0.2, 0.2), LOG_DARK, true)
		for rail: Array in [
			[Vector3(-6.15, FLOOR * 0.5, 3.8), Vector3(-6.15, FLOOR * 0.5, 6.6)], [Vector3(-6.15, FLOOR * 0.5, 6.6), Vector3(-4.6, FLOOR * 0.5, 6.6)],
			[Vector3(-6.15, FLOOR * 0.5, 3.8), Vector3(-4.6, FLOOR * 0.5, 3.8)], [Vector3(2.2, FLOOR, 5.2), Vector3(3.7, FLOOR, 5.2)], [Vector3(3.7, FLOOR, 3.7), Vector3(3.7, FLOOR, 5.2)],
		]:
			for y: float in [0.55, 1.05]:
				_beam("boards", rail[0] + Vector3(0, y, 0), rail[1] + Vector3(0, y, 0), Vector2(0.1, 0.1), LOG)
			var middle: Vector3 = (rail[0] + rail[1]) * 0.5
			var size: Vector3 = (rail[1] - rail[0]).abs() + Vector3(0.08, 1.1, 0.08)
			kit.solid(middle + Vector3(0, 0.55, 0), size)
	)
	kit.reach = 0.0


## Steps between two heights, with a rail each side. The slope under them is what is solid.
func _flight(from: Vector3, to: Vector3, wide: float) -> void:
	var before: Transform3D = kit.at
	var way := to - from
	var down := Basis.looking_at(way.normalized(), Vector3.UP)
	kit.at = before * Transform3D(down, (from + to) * 0.5)
	kit.solid(Vector3(0, -0.12, 0), Vector3(wide, 0.24, way.length()))
	kit.at = before
	for side: float in [-1.0, 1.0]:
		var over := Vector3(0, 0, side * wide * 0.5)
		_beam("boards", from + over + Vector3(0, -0.2, 0), to + over + Vector3(0, -0.2, 0), Vector2(0.1, 0.32), LOG_DARK)
		_beam("boards", from + over + Vector3(0, 1.0, 0), to + over + Vector3(0, 1.0, 0), Vector2(0.09, 0.09), LOG)
		for i in 5:
			var foot := from.lerp(to, i / 4.0) + over
			_beam("boards", foot - Vector3(0, 0.2, 0), foot + Vector3(0, 1.0, 0), Vector2(0.09, 0.09), LOG_DARK)
		kit.at = before * Transform3D(down, (from + to) * 0.5 + over + Vector3(0, 0.5, 0))
		kit.solid(Vector3.ZERO, Vector3(0.08, 1.0, way.length()))
		kit.at = before
	var count := roundi((to.y - from.y) / 0.24)
	for i in count:
		var spot := from.lerp(to, (i + 0.5) / count)
		kit.box("boards", spot + Vector3(0, -0.04, 0), Vector3(absf(way.x) / count + 0.06, 0.07, wide), Color("B08050"))


func _cab(y: float, half: float) -> void:
	kit.within(Vector3(0, y, 0), 0.0, func() -> void:
		for turn in 4:
			kit.within(Vector3.ZERO, turn * 90.0, func() -> void:
				# The way in is on the side the stairs reach.
				var gaps := [[0.0, 1.5, 0.0, 2.2]] if turn == 0 else [[-1.05, 1.7, 0.95, 2.2], [1.05, 1.7, 0.95, 2.2]]
				kit.within(Vector3(0, 0, half), 0.0, kit._pierced.bind("boards", Color("E4DAC2"), half * 2, 2.5, gaps, Color.TRANSPARENT, LOG_DARK, 0.12))
			)
		var eaves := Kit.ring(Vector3(0, 2.45, 0), 7.2, 7.2)
		kit.hull("sheet", eaves, Kit.ring(Vector3(0, 2.6, 0), 7.2, 7.2), Color("9C3F2C"), true)
		kit.hull("sheet", Kit.ring(Vector3(0, 2.6, 0), 7.2, 7.2), Kit.ring(Vector3(0, 4.3, 0), 0.5, 0.5), Color("B24A33"))
		kit.solid(Vector3(0, 2.7, 0), Vector3(7.0, 0.5, 7.0))
		kit.rod("metal", Vector3(0, 4.2, 0), Vector3(0, 6.0, 0), 0.05, 0.02, Kit.STEEL, 6)
		# The fire finder in the middle of the floor.
		kit.box("boards", Vector3(0, 0.45, -0.3), Vector3(0.7, 0.9, 0.7), LOG, true)
		kit.lathe("metal", Vector3(0, 0.9, -0.3), [Vector2(0.42, 0.0), Vector2(0.42, 0.06), Vector2(0.05, 0.08)] as Array[Vector2], Kit.SUN, 16)
		kit.box("boards", Vector3(-1.75, 0.4, -1.2), Vector3(0.8, 0.5, 1.8), Kit.TEAL.darkened(0.2), true)
	)


## Log steps and cairns from the lot up to the lookout.
func _trail() -> void:
	kit.reach = 160.0
	for i in TRAIL.size() - 1:
		var length := TRAIL[i].distance_to(TRAIL[i + 1])
		var way := (TRAIL[i + 1] - TRAIL[i]).normalized()
		var s := 1.5
		while s < length:
			var spot := TRAIL[i] + way * s
			var side := way.orthogonal() * 1.15
			var a := spot - side
			var b := spot + side
			kit.rod("boards", Vector3(a.x, soil_at(a) + 0.01, a.y), Vector3(b.x, soil_at(b) + 0.01, b.y), 0.09, 0.09, LOG, 6)
			s += 2.6
		var post := TRAIL[i] + way.orthogonal() * 1.9
		var foot := Vector3(post.x, soil_at(post), post.y)
		kit.box("boards", foot + Vector3(0, 0.55, 0), Vector3(0.16, 1.3, 0.16), LOG_DARK)
		kit.box("flat", foot + Vector3(0, 1.0, 0), Vector3(0.19, 0.2, 0.19), Kit.SUN)
	kit.reach = 0.0


func _roadside() -> void:
	# A rail wherever the hill falls away.
	var drops: Array[Array] = [[], []]
	for i in line.size():
		for hand in 2:
			var side := _side(i) * (1.0 if hand else -1.0)
			var out := line[i] + side * 24.0
			var flat := Vector2(line[i].x, line[i].z)
			var open := _on_bridge(flat) or i < 6 or i > line.size() - 6
			for lot in LOTS:
				open = open or (lot[0] as Rect2).grow(2.0).has_point(flat + Vector2(side.x, side.z) * (HALF + 2.0))
			drops[hand].append(not open and covers(out.x, out.z) and soil_at(Vector2(out.x, out.z)) < line[i].y - 2.2)
	for hand in 2:
		var i := 0
		while i < line.size() - 2:
			if not drops[hand][i]:
				i += 1
				continue
			var from := i
			while i < line.size() - 2 and (drops[hand][i] or drops[hand][mini(i + 3, line.size() - 1)]):
				i += 1
			if i - from >= 4:
				_rail(from, i, 1.0 if hand else -1.0)
	for i in range(1, CORNERS.size() - 1):
		_bend_signs(i)
	var stand := func(index: int, side: float, facing: float, work: Callable) -> void:
		var spot := line[index] + _side(index) * side * (HALF + 3.4)
		var way := line[index + 1] - line[index - 1]
		kit.within(Vector3(spot.x, soil_at(Vector2(spot.x, spot.z)), spot.z), rad_to_deg(atan2(way.x, way.z)) + (180.0 if facing > 0.0 else 0.0), work)
	stand.call(8, 1.0, 1.0, _panel.bind(["ROCKY MOUNTAIN PASS", "CHAINS ADVISED"], 1.5))
	stand.call(5, -1.0, -1.0, kit._way_sign.bind(["RURAL HIGHWAY", "XENIA COUNTY"]))
	stand.call(22, 1.0, 1.0, kit._speed_sign.bind("40"))
	stand.call(_bridge_from - 26, 1.0, 1.0, kit._way_sign.bind(["GORGE BRIDGE"]))
	stand.call(_bridge_to + 4, 1.0, 1.0, kit._speed_sign.bind("25"))
	stand.call(line.size() - 22, 1.0, 1.0, kit._way_sign.bind(["TIMBER LODGE", "FIRE LOOKOUT"]))


func _rail(from: int, to: int, side: float) -> void:
	kit.reach = 320.0
	var i := from
	while i < to:
		var next := mini(i + 2, to)
		var a := line[i] + _side(i) * side * (HALF + 2.0)
		var b := line[next] + _side(next) * side * (HALF + 2.0)
		var long := a.distance_to(b) + 0.08
		var before: Transform3D = kit.at
		# Its face to the road, following the grade.
		var along := (b - a).normalized() * side
		var inward := along.cross(Vector3.UP).normalized() * -1.0
		if inward.dot(_side(i)) * side > 0.0:
			along = -along
			inward = -inward
		kit.at = Transform3D(Basis(along, inward.cross(along).normalized(), inward), (a + b) * 0.5)
		kit.box("flat", Vector3(0, 0.62, 0), Vector3(long, 0.34, 0.05), Kit.RAIL.darkened(0.22))
		for y: float in [0.53, 0.71]:
			kit.hull("flat", Kit.ring(Vector3(0, y - 0.07, 0.02), long, 0.06), Kit.ring(Vector3(0, y, 0.05), long, 0.08), Kit.RAIL)
			kit.hull("flat", Kit.ring(Vector3(0, y, 0.05), long, 0.08), Kit.ring(Vector3(0, y + 0.07, 0.02), long, 0.06), Kit.RAIL.lightened(0.15))
		for x: float in [-0.5, 0.0]:
			kit.box("flat", Vector3(x * long, 0.3, -0.12), Vector3(0.13, 1.04, 0.16), LOG_DARK)
		if i == from or next == to:
			kit.bevel("flat", Vector3(long * (0.5 if (along.dot(line[next] - line[i]) > 0.0) == (next == to) else -0.5), 0.6, 0.04), Vector3(0.3, 0.5, 0.24), Kit.SUN, 0.04)
		kit.solid(Vector3(0, 0.4, -0.02), Vector3(long, 0.9, 0.2))
		kit.at = before
		i = next
	kit.reach = 0.0


## Yellow arrows round the outside of a tight bend.
func _bend_signs(corner: int) -> void:
	if CORNERS[corner].z > 45.0:
		return
	var turn := (_corner(corner) - _corner(corner - 1)).angle_to(_corner(corner + 1) - _corner(corner))
	var side := -signf(turn)
	var near := 0
	for i in line.size():
		if Vector2(line[i].x, line[i].z).distance_to(_corner(corner)) < Vector2(line[near].x, line[near].z).distance_to(_corner(corner)):
			near = i
	for step: int in [-4, 0, 4]:
		var i := near + step
		var out := _side(i) * side
		var spot := line[i] + out * (HALF + 3.0)
		kit.within(Vector3(spot.x, soil_at(Vector2(spot.x, spot.z)), spot.z), rad_to_deg(atan2(-out.x, -out.z)), func() -> void:
			kit.rod("flat", Vector3.ZERO, Vector3(0, 2.1, 0), 0.05, 0.05, Kit.RAIL, 6)
			kit.solid(Vector3(0, 0.9, 0), Vector3(0.12, 1.8, 0.12))
			for face: float in [-58.0, 58.0]:
				kit.within(Vector3(0, 1.9, 0), face, func() -> void:
					kit.box("flat", Vector3(0, 0, 0.06), Vector3(0.8, 1.0, 0.03), Kit.SUN)
					for half: float in [-1.0, 1.0]:
						kit.turned("flat", Vector3(0, half * 0.17, 0.08), Vector3(0.54, 0.16, 0.02), Vector3(0, 0, half * signf(face) * 45.0), Kit.BLACK)
				)
		)
