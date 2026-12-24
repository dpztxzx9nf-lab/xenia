extends RefCounted
## The land itself: where the roads run, the sand they lie on, the red-rock walls that close
## the region in, and what grows between them.
##
## The highway comes in from the west through a canyon, crosses a level basin that holds the
## motel and the airfield, and leaves through a gap in the east. Cliffs stand all the way
## round, so the two gaps are the only ways in or out for anyone on foot or on wheels.

const Builder := preload("res://scripts/regions/desert_airfield/desert_builder.gd")
const Road := preload("res://scripts/regions/desert_airfield/desert_road.gd")
const GROUND_PAINT := preload("res://scripts/regions/desert_airfield/shaders/desert_ground.gdshader")
const ROCK_PAINT := preload("res://scripts/regions/desert_airfield/shaders/red_rock.gdshader")
const ROAD_PAINT := preload("res://scripts/regions/desert_airfield/shaders/desert_road.gdshader")
const PAVE_PAINT := preload("res://scripts/regions/desert_airfield/shaders/desert_pave.gdshader")

const HALF := Vector2(420, 310)  # The region reaches this far from its middle.
const GRID := 5.0
const DECK := 0.03  # Height of level paving, the same as the first zone's.
const SAND := -0.06  # Level ground lies just under it.
const HIGHWAY := 5.3  # Half the paved width, the same as the first zone's.
const VERGE := 2.0
const LEVEL := 9.0  # The ground is level this far beyond the middle of a road.
const TALUS := 0.72  # Rise over run of the rubble at the foot of a cliff.

const WAY: Array[Vector2] = [
	Vector2(-420, 0), Vector2(-330, 0), Vector2(-215, 55), Vector2(-70, -60), Vector2(250, -60), Vector2(340, 0), Vector2(420, 0),
]
const HILLS := [[40.0, 210.0, 6.5], [255.0, 435.0, -6.5], [684.0, 772.0, 3.2], [776.0, 864.0, -3.2]]

## Paved ground, each with how it is laid. See _pave().
const LOTS := {
	"motel": Rect2(30, -145, 110, 75),
	"motel_west_drive": Rect2(41, -71, 11, 6),
	"motel_east_drive": Rect2(118, -71, 11, 6),
	"runway": Rect2(-60, 135, 390, 30),
	"taxiway": Rect2(-60, 97, 390, 13),
	"link_west": Rect2(-60, 109, 16, 27),
	"link_middle": Rect2(140, 109, 16, 27),
	"link_east": Rect2(314, 109, 16, 27),
	"apron": Rect2(15, 55, 165, 43),
	"hangar": Rect2(99, 10, 42, 45),
}
## Level ground around the buildings.
const PADS: Array[Rect2] = [
	Rect2(24, -150, 122, 86), Rect2(-66, 90, 402, 82), Rect2(-40, -22, 250, 122),
]
## The swimming pool is a real hole, so the sand has to be out of its way.
const POOL := Rect2(74, -121, 18, 9)
const TURNOUTS := [[196.0, 1.0], [452.0, -1.0], [668.0, 1.0]]  # How far along, and which side.

var kit: Builder
var highway: Road
var base_road: Road
var roads: Array[Road] = []
var ground_body: StaticBody3D
var paved_body: StaticBody3D
## The foot of every cliff, for keeping things clear of them.
var rock_feet: Array[PackedVector2Array] = []

var _rng := RandomNumberGenerator.new()
# Plants nobody can bump into draw from their own dice, so they never move anything solid.
var _dress := RandomNumberGenerator.new()
var _rough := FastNoiseLite.new()
var _flutes := FastNoiseLite.new()
var _columns := int(HALF.x * 2.0 / GRID) + 1
var _rows := int(HALF.y * 2.0 / GRID) + 1
var _heights := PackedFloat32Array()
var _rock_paint: ShaderMaterial
static var _crack_map: Texture2D


func _init(builder: Builder) -> void:
	kit = builder
	_rng.seed = 66
	_dress.seed = 1957
	_rough.seed = 11
	_rough.frequency = 0.012
	_rough.fractal_octaves = 4
	_flutes.seed = 23
	_flutes.frequency = 0.075
	_flutes.fractal_octaves = 3
	highway = Road.new("Highway 66", WAY, HIGHWAY, 120.0, HILLS)
	base_road = Road.new("Airfield road", [Vector2(60, -60.0 + HIGHWAY - 0.1), Vector2(60, 56)], 3.6, 40.0)
	roads = [highway, base_road]


func build() -> void:
	_shape_ground()
	_draw_ground()
	_lay_roads()
	_lay_lots()
	_raise_cliffs()
	_boulders()
	_joshua_trees()
	if kit.visuals:
		_scrub()


# Where things are

static func outside(area: Rect2, spot: Vector2) -> float:
	var off := (spot - area.get_center()).abs() - area.size * 0.5
	return Vector2(maxf(off.x, 0.0), maxf(off.y, 0.0)).length() + minf(maxf(off.x, off.y), 0.0)


func road_gap(spot: Vector2) -> float:
	return minf(highway.nearest(spot).x, base_road.nearest(spot).x)


func on_deck(spot: Vector2) -> bool:
	if POOL.has_point(spot):
		return false
	for name: String in LOTS:
		if LOTS[name].has_point(spot):
			return true
	for road in roads:
		if road.nearest(spot).x < road.half:
			return true
	return false


## Room around a spot before it reaches a road or level building ground.
func clearance(spot: Vector2) -> float:
	var gap := road_gap(spot) - LEVEL - 4.0
	for pad in PADS:
		gap = minf(gap, outside(pad, spot))
	for i in TURNOUTS.size():
		gap = minf(gap, spot.distance_to(turnout(i)) - 21.0)
	return gap


func in_rock(spot: Vector2) -> bool:
	for foot in rock_feet:
		if Geometry2D.is_point_in_polygon(spot, foot):
			return true
	return false


## The middle of a gravel pull-off beside the highway.
func turnout(index: int) -> Vector2:
	var where := highway.at(TURNOUTS[index][0])
	return where.origin + where.y * TURNOUTS[index][1] * (HIGHWAY + 5.0)


## The height anyone stands at.
func height_at(x: float, z: float) -> float:
	var spot := Vector2(x, z)
	for name: String in LOTS:
		if LOTS[name].has_point(spot) and not POOL.has_point(spot):
			return DECK
	for road in roads:
		var near := road.nearest(spot)
		if near.x < road.half:
			return road.height(near.y) + DECK
	return soil_at(x, z)


func soil_at(x: float, z: float) -> float:
	var column := clampf((x + HALF.x) / GRID, 0.0, _columns - 1.001)
	var row := clampf((z + HALF.y) / GRID, 0.0, _rows - 1.001)
	var i := int(column)
	var j := int(row)
	var u := column - i
	var v := row - j
	var first := j * _columns + i
	# The same two triangles that are drawn.
	if u + v < 1.0:
		return _heights[first] + (_heights[first + 1] - _heights[first]) * u + (_heights[first + _columns] - _heights[first]) * v
	var last := _heights[first + _columns + 1]
	return last + (_heights[first + _columns] - last) * (1.0 - u) + (_heights[first + 1] - last) * (1.0 - v)


# Ground

func _shape(spot: Vector2) -> float:
	var near := highway.nearest(spot)
	var road_high := highway.height(near.y)
	if near.x < HIGHWAY - 1.0:
		return road_high - 0.5
	if base_road.nearest(spot).x < base_road.half - 1.0:
		return -0.5
	if outside(POOL, spot) < GRID:
		return -4.0
	for name: String in LOTS:
		if outside(LOTS[name], spot) < -1.0:
			return -0.5
	var pad_gap := INF
	for pad in PADS:
		pad_gap = minf(pad_gap, outside(pad, spot))
	# The land follows the road up its hills, but the building ground stays level.
	road_high *= (1.0 - smoothstep(70.0, 170.0, near.x)) * lerpf(1.0, smoothstep(0.0, 40.0, pad_gap), smoothstep(LEVEL, 30.0, near.x))
	var level := minf(road_gap(spot) - LEVEL, pad_gap)
	for i in TURNOUTS.size():
		level = minf(level, spot.distance_to(turnout(i)) - 17.0)
	var dunes := (0.5 + 0.5 * _rough.get_noise_2dv(spot)) * 4.2 + _rough.get_noise_2dv(spot * 3.1) * 0.5
	return road_high + SAND + dunes * smoothstep(0.0, 42.0, level)


func _shape_ground() -> void:
	_heights.resize(_columns * _rows)
	for j in _rows:
		for i in _columns:
			_heights[j * _columns + i] = _shape(Vector2(i, j) * GRID - HALF)


## Packed, driven-over earth from 0 to 1.
func _worn(spot: Vector2) -> float:
	var gap := road_gap(spot) - 6.5
	for name: String in LOTS:
		gap = minf(gap, outside(LOTS[name], spot))
	for i in TURNOUTS.size():
		gap = minf(gap, spot.distance_to(turnout(i)) - 15.0)
	gap = minf(gap, outside(Rect2(-5, 0, 200, 70), spot) + 3.0)
	return 1.0 - smoothstep(0.0, 9.0, gap + _rough.get_noise_2dv(spot * 6.0) * 7.0)


## A dry stream bed that wanders across the basin.
func _wash(spot: Vector2) -> float:
	var middle := 20.0 * sin(spot.x * 0.019) - 32.0 + 12.0 * sin(spot.x * 0.047 + 1.0)
	return (1.0 - smoothstep(3.0, 11.0, absf(spot.y - middle))) * smoothstep(-95.0, -60.0, spot.x) * (1.0 - smoothstep(250.0, 300.0, spot.x))


func _draw_ground() -> void:
	ground_body = StaticBody3D.new()
	ground_body.name = "DesertSoil"
	ground_body.add_to_group("step_dirt")
	kit.add_child(ground_body)
	var paint: ShaderMaterial
	if kit.visuals:
		paint = ShaderMaterial.new()
		paint.shader = GROUND_PAINT
		paint.set_shader_parameter("grain", load(Builder.ART + "soil_albedo.webp"))
		paint.set_shader_parameter("bumps", load(Builder.ART + "soil_normal.webp"))
		paint.set_shader_parameter("cracks", crack_map())
	const PATCH := 28
	for top in range(0, _rows - 1, PATCH):
		for left in range(0, _columns - 1, PATCH):
			_ground_patch(left, top, mini(PATCH, _columns - 1 - left), mini(PATCH, _rows - 1 - top), paint)


func _ground_patch(left: int, top: int, wide: int, deep: int, paint: ShaderMaterial) -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	for j in deep + 1:
		for i in wide + 1:
			var c := left + i
			var r := top + j
			var spot := Vector2(c, r) * GRID - HALF
			points.append(Vector3(spot.x, _heights[r * _columns + c], spot.y))
			if not kit.visuals:
				continue
			var run := Vector2(
				_heights[r * _columns + mini(c + 1, _columns - 1)] - _heights[r * _columns + maxi(c - 1, 0)],
				_heights[mini(r + 1, _rows - 1) * _columns + c] - _heights[maxi(r - 1, 0) * _columns + c]) / (GRID * 2.0)
			# The dip under a road or a slab must not shade the sand beside it.
			var bare := road_gap(spot) > 12.0
			normals.append(Vector3(-run.x, 1.0, -run.y).normalized() if bare and run.length() < 0.35 else Vector3.UP)
			tangents.append_array([1.0, 0.0, 0.0, 1.0])
			uvs.append(spot)
			var scree := 1.0 - smoothstep(-4.0, 26.0, _to_cliff(spot))
			tints.append(Color(_worn(spot), scree, _wash(spot)))
	for j in deep:
		for i in wide:
			var a := j * (wide + 1) + i
			order.append_array([a, a + 1, a + wide + 1, a + wide + 1, a + 1, a + wide + 2])
	var faces := PackedVector3Array()
	for index in order:
		faces.append(points[index])
	_add_faces(ground_body, faces)
	if not kit.visuals:
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = order
	_show(arrays, paint, "Sand_%d_%d" % [left, top], false)


## Roughly how far the nearest wall is, before any wall has been built.
func _to_cliff(spot: Vector2) -> float:
	var best := INF
	for wall in walls():
		var line: PackedVector2Array = wall["line"]
		for i in line.size():
			var a := line[i]
			var b := line[(i + 1) % line.size()]
			best = minf(best, spot.distance_to(Geometry2D.get_closest_point_to_segment(spot, a, b)))
	return best


static func _add_faces(body: StaticBody3D, faces: PackedVector3Array) -> void:
	var form := ConcavePolygonShape3D.new()
	form.set_faces(faces)
	var shape := CollisionShape3D.new()
	shape.shape = form
	body.add_child(shape)


func _show(arrays: Array, paint: Material, named: String, shadows: bool) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var piece := MeshInstance3D.new()
	piece.name = named
	piece.mesh = mesh
	piece.material_override = paint
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.add_child(piece)
	return piece


## A web of cracks, made once and shared by the paving, the mud and the rock.
static func crack_map() -> Texture2D:
	if _crack_map == null:
		var noise := FastNoiseLite.new()
		noise.seed = 8
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		noise.frequency = 0.016
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.domain_warp_enabled = true
		noise.domain_warp_amplitude = 18.0
		noise.domain_warp_frequency = 0.03
		var image := noise.get_seamless_image(512, 512, false, false, 0.12, true)
		image.generate_mipmaps()
		_crack_map = ImageTexture.create_from_image(image)
	return _crack_map


# Paving

func _lay_roads() -> void:
	paved_body = StaticBody3D.new()
	# Boots sound like they are on hard earth here, but it is not in a "step_" group, because
	# the buggy reads those as being off the road.
	paved_body.name = "PavedEarth"
	kit.add_child(paved_body)
	for road in roads:
		_ribbon(road)
	_mouth()


func _ribbon(road: Road) -> void:
	var stops: Array[float] = []
	var count := ceili(road.length / 4.0)
	for i in count + 1:
		stops.append(road.length * i / count)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	var across := [-road.half - VERGE, -road.half, road.half, road.half + VERGE]
	for i in stops.size():
		var s := stops[i]
		var flat := road.at(s)
		var y := road.height(s) + DECK
		var up := road.frame(s).basis.y
		for u: float in across:
			var spot := flat.origin + flat.y * u
			points.append(Vector3(spot.x, y if absf(u) <= road.half else y - 0.40, spot.y))
			normals.append(up)
			uvs.append(Vector2(u, s))
			tints.append(Color(_no_passing(road, s), _joined(road, s, -1.0), _joined(road, s, 1.0)))
		if i == 0:
			continue
		for lane in 3:
			var a := (i - 1) * 4 + lane
			order.append_array([a, a + 4, a + 1, a + 1, a + 4, a + 5])
	var faces := PackedVector3Array()
	for index in order:
		faces.append(points[index])
	_add_faces(paved_body, faces)
	if not kit.visuals:
		return
	var paint := ShaderMaterial.new()
	paint.shader = ROAD_PAINT
	paint.set_shader_parameter("paved", road.half)
	paint.set_shader_parameter("edge", road.half - 1.55 if road == highway else 0.0)
	paint.set_shader_parameter("middle_line", 1.0 if road == highway else 0.0)
	paint.set_shader_parameter("grain", load(Builder.ART + "asphalt_albedo.webp"))
	paint.set_shader_parameter("cracks", crack_map())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = order
	_show(arrays, paint, road.label.replace(" ", ""), false)


## 1 in bends and over the brow of a hill, where the middle line is double.
func _no_passing(road: Road, s: float) -> float:
	var turn := absf(road.at(s + 12.0).get_rotation() - road.at(s - 12.0).get_rotation())
	return 1.0 if turn > 0.02 else 0.0


func _joined(road: Road, s: float, side: float) -> float:
	if road != highway:
		return 0.0
	var spots: Array = [Vector2(60, -60)] if side > 0.0 else [Vector2(46.5, -60), Vector2(123.5, -60)]
	for spot: Vector2 in spots:
		if absf(s - highway.nearest(spot).y) < (9.0 if side > 0.0 else 7.0):
			return 1.0
	return 0.0


## Rounded corners where the airfield road leaves the highway.
func _mouth() -> void:
	var edge := -60.0 + HIGHWAY
	for hand: float in [-1.0, 1.0]:
		var corner := Vector2(60.0 + hand * 3.5, edge - 0.05)
		var middle := Vector2(60.0 + hand * 12.6, edge + 9.0)
		var fan := PackedVector3Array()
		for i in 9:
			var turn := PI * 0.5 * i / 8.0
			var spot := middle + Vector2(-hand * sin(turn), -cos(turn)) * 9.0
			fan.append(Vector3(spot.x, DECK - 0.004, spot.y))
		for i in fan.size() - 1:
			var a := Vector3(corner.x, DECK - 0.004, corner.y)
			var b := fan[i]
			var c := fan[i + 1]
			if (b - a).cross(c - a).y < 0.0:
				var held := b
				b = c
				c = held
			kit.quad("flat", a, b, c, c, Color("5C5652"))
			_add_faces(paved_body, PackedVector3Array([a, c, b]))


func _lay_lots() -> void:
	var asphalt := {"base": Color("56524E"), "slab": 0.0, "dust_amount": 0.6}
	var concrete := {"base": Color("77716A"), "slab": 6.0, "dust_amount": 0.7}
	for name: String in LOTS:
		var area: Rect2 = LOTS[name]
		var look: Dictionary = (asphalt if name.begins_with("motel") else concrete).duplicate()
		var skirts := [true, true, true, true]  # North, south, west, east.
		match name:
			"runway":
				look["runway"] = 1.0
			"taxiway":
				look["taxi_line"] = 1.0
			"motel_west_drive", "motel_east_drive":
				skirts = [false, false, true, true]
				look["dust_amount"] = 0.7
			"hangar":
				skirts = [true, false, true, true]
				look["dust_amount"] = 0.45
			"link_west", "link_middle", "link_east":
				skirts = [false, false, true, true]
		_lot(name, area, look, skirts)


func _lot(named: String, area: Rect2, look: Dictionary, skirts: Array) -> void:
	# Short slabs that run into others sit a hair lower, so the two never flicker.
	var y := DECK - (0.004 if not skirts[0] else 0.0)
	var pieces: Array[Rect2] = [area]
	if area.encloses(POOL):
		pieces = [
			Rect2(area.position, Vector2(area.size.x, POOL.position.y - area.position.y)),
			Rect2(area.position.x, POOL.end.y, area.size.x, area.end.y - POOL.end.y),
			Rect2(area.position.x, POOL.position.y, POOL.position.x - area.position.x, POOL.size.y),
			Rect2(POOL.end.x, POOL.position.y, area.end.x - POOL.end.x, POOL.size.y),
		]
	var points := PackedVector3Array()
	for piece in pieces:
		_rect(points, piece, y)
	const OUT := 1.6
	const DROP := 0.36
	var a := area.position
	var b := area.end
	var rim := [
		[Vector2(a.x, a.y), Vector2(b.x, a.y), Vector2(0, -OUT)], [Vector2(b.x, b.y), Vector2(a.x, b.y), Vector2(0, OUT)],
		[Vector2(a.x, b.y), Vector2(a.x, a.y), Vector2(-OUT, 0)], [Vector2(b.x, a.y), Vector2(b.x, b.y), Vector2(OUT, 0)],
	]
	for i in 4:
		if not skirts[i]:
			continue
		var from: Vector2 = rim[i][0]
		var to: Vector2 = rim[i][1]
		var out: Vector2 = rim[i][2]
		var way := (to - from).normalized() * OUT
		var p := Vector3(from.x, y, from.y)
		var q := Vector3(to.x, y, to.y)
		var p_low := Vector3(from.x + out.x - way.x, y - DROP, from.y + out.y - way.y)
		var q_low := Vector3(to.x + out.x + way.x, y - DROP, to.y + out.y + way.y)
		points.append_array([p, p_low, q_low, p, q_low, q])
	_add_faces(paved_body, points)
	if not kit.visuals:
		return
	var middle := area.get_center()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	for p in points:
		normals.append(Vector3.UP)
		uvs.append(Vector2(p.x, p.z) - middle)
	var paint := ShaderMaterial.new()
	paint.shader = PAVE_PAINT
	paint.set_shader_parameter("grain", load(Builder.ART + "concrete_albedo.webp" if look["slab"] > 0.0 else Builder.ART + "asphalt_albedo.webp"))
	paint.set_shader_parameter("cracks", crack_map())
	paint.set_shader_parameter("half_size", area.size * 0.5 + Vector2(0.0 if skirts[2] else 6.0, 0.0 if skirts[0] else 6.0))
	for key: String in look:
		paint.set_shader_parameter(key, look[key])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	_show(arrays, paint, "Lot_" + named, false)


static func _rect(points: PackedVector3Array, area: Rect2, y: float) -> void:
	var a := area.position
	var b := area.end
	points.append_array([Vector3(a.x, y, a.y), Vector3(b.x, y, a.y), Vector3(b.x, y, b.y), Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(a.x, y, b.y)])


# Cliffs

var _walls: Array[Dictionary] = []


## The cliff lines. `tiers` are [how far back, how much higher, how high its own rubble is].
func walls() -> Array[Dictionary]:
	if not _walls.is_empty():
		return _walls
	var north := _beside(-1.0, 12.0, 385.0)
	north.append_array([Vector2(-114, -112), Vector2(-128, -160), Vector2(-128, -309.6), Vector2(-419.6, -309.6), Vector2(-419.6, -33)])
	var south := _beside(1.0, 12.0, 322.0)
	south.append_array([Vector2(-96, 62), Vector2(-108, 120), Vector2(-96, 176), Vector2(-104, 309.6), Vector2(-419.6, 309.6), Vector2(-419.6, 33)])
	_walls = [
		{"line": north, "tiers": [[0.0, 27.0, 8.0], [19.0, 25.0, 6.0], [30.0, 20.0, 5.0]]},
		{"line": south, "tiers": [[0.0, 31.0, 8.0], [23.0, 21.0, 6.0], [34.0, 24.0, 6.0]]},
		{"line": PackedVector2Array([
			Vector2(-146, -206), Vector2(-70, -186), Vector2(0, -198), Vector2(84, -184), Vector2(166, -198), Vector2(236, -190),
			Vector2(300, -158), Vector2(318, -100), Vector2(322, -66), Vector2(348, -34), Vector2(419.6, -32), Vector2(419.6, -309.6), Vector2(-146, -309.6),
		]), "tiers": [[0.0, 30.0, 11.0], [24.0, 26.0, 7.0], [26.0, 16.0, 4.0]]},
		{"line": PackedVector2Array([
			Vector2(419.6, 32), Vector2(352, 34), Vector2(336, 62), Vector2(358, 112), Vector2(364, 172), Vector2(330, 206), Vector2(236, 214),
			Vector2(150, 204), Vector2(62, 216), Vector2(-24, 206), Vector2(-84, 198), Vector2(-124, 214), Vector2(-124, 309.6), Vector2(419.6, 309.6),
		]), "tiers": [[0.0, 25.0, 9.0], [22.0, 24.0, 7.0], [25.0, 18.0, 5.0]]},
	]
	return _walls


## A line that follows the highway, closest where the canyon is at its deepest.
func _beside(side: float, from: float, to: float) -> PackedVector2Array:
	var line := PackedVector2Array()
	var s := from
	while s <= to:
		var where := highway.at(s)
		var squeeze := smoothstep(60.0, 150.0, s) * (1.0 - smoothstep(250.0, 330.0, s))
		line.append(where.origin + where.y * side * lerpf(33.0, 26.0, squeeze))
		s += 12.0
	return line


func _raise_cliffs() -> void:
	if kit.visuals:
		_rock_paint = ShaderMaterial.new()
		_rock_paint.shader = ROCK_PAINT
		_rock_paint.set_shader_parameter("grain", load(Builder.ART + "soil_albedo.webp"))
		_rock_paint.set_shader_parameter("cracks", crack_map())
	for wall in walls():
		_terraces([wall["line"]], wall["tiers"])
	# Buttes standing free in the basin, and three spires below the canyon mouth.
	_terraces([_ellipse(Vector2(228, -126), Vector2(27, 14), 0.25)], [[0.0, 58.0, 17.0]], 2.6)
	_terraces([_ellipse(Vector2(262, -117), Vector2(6.0, 5.0), 0.0)], [[0.0, 41.0, 13.0]], 1.8)
	_terraces([_ellipse(Vector2(276, 40), Vector2(20, 13), -0.5)], [[0.0, 37.0, 12.0], [8.0, 9.0, 1.5]], 2.6)
	for spire: Array in [[Vector2(-70, 34), Vector2(6.4, 5.0), 34.0, 8.0], [Vector2(-60, 47), Vector2(4.6, 4.0), 26.0, 7.0], [Vector2(-74, 56), Vector2(5.4, 4.2), 21.0, 6.0]]:
		_terraces([_ellipse(spire[0], spire[1], 0.4)], [[0.0, spire[2], spire[3]]], 1.6)
	_arch(Vector3(-38, 0, -116), Vector3(-4, 0, -122), 21.0)


static func _ellipse(middle: Vector2, size: Vector2, turn: float) -> PackedVector2Array:
	var line := PackedVector2Array()
	for i in 20:
		var way := TAU * i / 20.0
		line.append(middle + Vector2(cos(way) * size.x, sin(way) * size.y).rotated(turn))
	return line


func _terraces(lines: Array, tiers: Array, step := 3.4) -> void:
	var foot := -1.0
	for tier: Array in tiers:
		var next: Array = []
		for line: PackedVector2Array in lines:
			for shrunk: PackedVector2Array in ([line] if tier[0] == 0.0 else Geometry2D.offset_polygon(line, -tier[0], Geometry2D.JOIN_ROUND)):
				if absf(_area(shrunk)) > 40.0:
					next.append(_rock(shrunk, foot, tier[1], tier[2], step))
		foot += tier[1] - 0.8
		lines = next


static func _border_gap(spot: Vector2) -> float:
	return minf(HALF.x - absf(spot.x), HALF.y - absf(spot.y))


static func _area(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size():
		sum += line[i].cross(line[(i + 1) % line.size()])
	return sum * 0.5


static func _resample(line: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in line.size():
		var a := line[i]
		var b := line[(i + 1) % line.size()]
		var parts := maxi(1, roundi(a.distance_to(b) / step))
		for k in parts:
			out.append(a.lerp(b, float(k) / parts))
	return out


static func _outward(line: PackedVector2Array, reach: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var hand := signf(_area(line))
	var count := line.size()
	for i in count:
		var along := (line[(i + reach) % count] - line[(i - reach + count) % count]).normalized()
		out.append(Vector2(along.y, -along.x) * hand)
	return out


## One block of cliff: rubble at its foot, two sheer bands with a ledge between them, and a
## cap. Returns the line of its top edge.
func _rock(outline: PackedVector2Array, foot: float, tall: float, talus: float, step: float) -> PackedVector2Array:
	var line := _resample(outline, step)
	var count := line.size()
	var out := _outward(line, 2)
	var girth := clampf(sqrt(absf(_area(line))) / 60.0, 0.12, 1.0)
	# Buttresses and alcoves, never closer to a road or a building than there is room for.
	for i in count:
		var push := (_rough.get_noise_2dv(line[i] * 1.6) * 9.0 + _rough.get_noise_2dv(line[i] * 4.0 + Vector2(500, 0)) * 3.5) * girth
		if foot < 1.0:
			push = minf(push, clearance(line[i]) - 4.0)
		# Straight along the region's own border, so the next region can stand against it.
		push *= smoothstep(0.0, 16.0, _border_gap(line[i]) - 3.0)
		line[i] += out[i] * push
	out = _outward(line, 1)
	var widths := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var flutes := PackedFloat32Array()
	var insets := PackedFloat32Array()
	for i in count:
		var wide := talus / TALUS * (0.85 + 0.6 * _rough.get_noise_2dv(line[i] * 2.3 + Vector2(0, 900)))
		if foot < 1.0:
			wide = clampf(clearance(line[i]), 2.0, wide)
		if _border_gap(line[i]) < 16.0:
			wide = maxf(0.3, _border_gap(line[i]) - 1.0)
		widths.append(wide)
		tops.append(tall * (1.0 + 0.10 * _rough.get_noise_2dv(line[i] * 1.2 + Vector2(77, 40))))
		var groove := 1.0 - absf(_flutes.get_noise_2dv(line[i])) * 2.6
		var free := smoothstep(0.0, 16.0, _border_gap(line[i]) - 3.0)
		flutes.append(clampf(groove, -0.4, 1.0) * free)
		insets.append(girth * lerpf(0.2, 1.0, free))
	var rings: Array[PackedVector3Array] = []
	var marks: Array[PackedColorArray] = []
	var edge := PackedVector2Array()
	# [share of the rubble, or of the cliff above it; how far in; how deep the grooves are]
	var profile := [
		[-1, 0.0, 0.0, 0.0], [0, 0.0, 0.0, 0.0], [0, 0.38, 0.0, 0.3], [0, 0.74, 0.0, 0.6], [0, 1.0, 0.0, 0.8],
		[1, 0.05, 0.4, 1.0], [1, 0.26, 0.7, 1.3], [1, 0.45, 1.1, 1.2], [1, 0.47, 3.4, 0.9], [1, 0.60, 3.8, 1.5], [1, 0.79, 4.4, 1.3],
		[1, 0.81, 5.8, 0.8], [1, 0.95, 5.5, 1.0], [1, 1.0, 6.6, 0.6],
	]
	for level: Array in profile:
		var loop := PackedVector3Array()
		var tint := PackedColorArray()
		for i in count:
			var rise := widths[i] * TALUS
			var y := 0.0
			var off := 0.0
			var loose := 0.0
			if level[0] < 1:
				var share: float = level[1]
				var deep := 7.0 if level[0] < 0 else 0.0
				y = rise * share - deep
				off = widths[i] * pow(1.0 - share, 1.12) + deep / TALUS
				loose = 1.0 - 0.4 * share
			else:
				y = lerpf(rise, tops[i], level[1])
				off = -level[2] * insets[i]
			off -= maxf(0.0, flutes[i]) * level[3] * 1.5 * minf(1.0, girth * 2.0)
			var spot := line[i] + out[i] * off
			loop.append(Vector3(spot.x, foot + y, spot.y))
			tint.append(Color(loose, 1.0 if level[1] == 1.0 and level[0] == 1 else 0.0, maxf(0.0, flutes[i]) * minf(1.0, level[3]) * 0.55))
			if level == profile[-1]:
				edge.append(spot)
		rings.append(loop)
		marks.append(tint)
	if foot < 1.0:
		var base := PackedVector2Array()
		for p in rings[1]:
			base.append(Vector2(p.x, p.z))
		rock_feet.append(base)
	_skin_rock(rings, marks, edge)
	return edge


func _skin_rock(rings: Array[PackedVector3Array], marks: Array[PackedColorArray], edge: PackedVector2Array) -> void:
	var faces := PackedVector3Array()
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := rings[0].size()
	var hand := signf(_area(edge)) if edge else 1.0
	var around := PackedFloat32Array([0.0])
	for i in count:
		around.append(around[i] + rings[1][i].distance_to(rings[1][(i + 1) % count]))
	for r in rings.size() - 1:
		tool.set_smooth_group(r)
		for i in count:
			var j := (i + 1) % count
			var corners := [[r, i, i], [r, j, i + 1], [r + 1, i, i], [r + 1, i, i], [r, j, i + 1], [r + 1, j, i + 1]]
			if hand < 0.0:
				corners = [corners[0], corners[2], corners[1], corners[3], corners[5], corners[4]]
			for corner: Array in corners:
				var p: Vector3 = rings[corner[0]][corner[1]]
				faces.append(p)
				if kit.visuals:
					tool.set_color(marks[corner[0]][corner[1]])
					tool.set_uv(Vector2(around[corner[2]], p.y))
					tool.add_vertex(p)
	var top := rings[-1]
	var lid := _cap(edge, top)
	tool.set_smooth_group(90)
	for i in range(0, lid.size(), 3):
		var p := [lid[i], lid[i + 1], lid[i + 2]]
		if (p[1] - p[0]).cross(p[2] - p[0]).y > 0.0:
			p = [p[0], p[2], p[1]]
		for spot: Vector3 in p:
			faces.append(spot)
			if kit.visuals:
				tool.set_color(Color(0, 1, 0))
				tool.set_uv(Vector2(spot.x, spot.z))
				tool.add_vertex(spot)
	var body := StaticBody3D.new()
	body.name = "RockEarth"
	body.add_to_group("step_dirt")
	kit.add_child(body)
	_add_faces(body, faces)
	if not kit.visuals:
		return
	tool.generate_normals()
	var piece := MeshInstance3D.new()
	piece.name = "RedRock"
	piece.mesh = tool.commit()
	piece.material_override = _rock_paint
	kit.add_child(piece)


## The flat top of a rock, as loose triangles.
static func _cap(edge: PackedVector2Array, top: PackedVector3Array) -> PackedVector3Array:
	var lid := PackedVector3Array()
	if edge.is_empty():
		return lid
	var order := Geometry2D.triangulate_polygon(edge)
	for index in order:
		lid.append(top[index])
	if not order.is_empty():
		return lid
	# Two buttresses cross each other: cut the tangle into clean outlines first.
	for clean in Geometry2D.offset_polygon(edge, 0.02):
		var level := PackedFloat32Array()
		for corner in clean:
			var best := INF
			var high := 0.0
			for i in edge.size():
				var gap := corner.distance_squared_to(edge[i])
				if gap < best:
					best = gap
					high = top[i].y
			level.append(high)
		for index in Geometry2D.triangulate_polygon(clean):
			lid.append(Vector3(clean[index].x, level[index], clean[index].y))
	return lid


## A natural arch: one thick limb of stone bent between two feet.
func _arch(from: Vector3, to: Vector3, tall: float) -> void:
	var rings: Array[PackedVector3Array] = []
	var marks: Array[PackedColorArray] = []
	var side := (to - from).normalized()
	var over := side.cross(Vector3.UP)
	const RIBS := 26
	const SIDES := 13
	for i in RIBS + 1:
		var t := float(i) / RIBS
		var turn := PI * t
		var middle := (from + to) * 0.5 - side * cos(turn) * from.distance_to(to) * 0.5
		middle += Vector3.UP * (pow(sin(turn), 0.72) * tall - 2.5) + over * sin(turn * 2.0) * 1.6
		var next_turn := PI * minf(t + 0.02, 1.0)
		var last_turn := PI * maxf(t - 0.02, 0.0)
		var ahead := (-side * (cos(next_turn) - cos(last_turn)) * from.distance_to(to) * 0.5 + Vector3.UP * (pow(sin(next_turn), 0.72) - pow(maxf(sin(last_turn), 0.0), 0.72)) * tall).normalized()
		var up := over.cross(ahead)
		var thick := lerpf(2.5, 5.6, pow(absf(t - 0.52) * 2.0, 1.7))
		var loop := PackedVector3Array()
		var tint := PackedColorArray()
		for k in SIDES:
			var way := TAU * k / SIDES
			var lump := 1.0 + 0.20 * _rough.get_noise_3d(i * 24.0, k * 40.0, 7.0) + 0.09 * sin(way * 3.0 + i)
			loop.append(middle + (over * cos(way) * 1.12 + up * sin(way)) * thick * lump)
			tint.append(Color(0, 0, 0.15))
		rings.append(loop)
		marks.append(tint)
	# Wind the skin the same way as a cliff, and leave the buried ends open.
	_skin_arch(rings, marks)
	for foot: Vector3 in [from, to]:
		_terraces([_ellipse(Vector2(foot.x, foot.z), Vector2(6.0, 5.4), 0.3)], [[0.0, 6.0, 3.6]], 1.8)


func _skin_arch(rings: Array[PackedVector3Array], marks: Array[PackedColorArray]) -> void:
	var middle := Vector3.ZERO
	for p in rings[3]:
		middle += p / rings[3].size()
	var a := rings[3][0]
	var normal := (rings[3][1] - a).cross(rings[4][0] - a)
	if normal.dot(a - middle) > 0.0:
		for loop in rings:
			loop.reverse()
	_skin_rock(rings, marks, PackedVector2Array())


# Loose stones and plants

func _boulders() -> void:
	var shapes: Array[PackedVector3Array] = []
	var meshes: Array[Mesh] = []
	for kind in 4:
		var stone := _stone(kind)
		shapes.append(stone[0])
		meshes.append(stone[1])
	var groups: Dictionary = {}
	var placed := 0
	var body := StaticBody3D.new()
	body.name = "BoulderEarth"
	body.add_to_group("step_dirt")
	kit.add_child(body)
	for i in 5200:
		var spot := Vector2(_rng.randf_range(-HALF.x + 20.0, HALF.x - 20.0), _rng.randf_range(-HALF.y + 20.0, HALF.y - 20.0))
		var size := lerpf(0.35, 2.3, pow(_rng.randf(), 3.2))
		var turn := Basis.from_euler(Vector3(_rng.randf_range(-0.3, 0.3), _rng.randf() * TAU, _rng.randf_range(-0.3, 0.3)))
		var kind := _rng.randi() % 4
		var roll := _rng.randf()
		if placed > 620 or clearance(spot) < 1.0 + size or in_rock(spot):
			continue
		# Most have rolled down from a cliff.
		if roll > lerpf(1.0, 0.05, smoothstep(6.0, 40.0, _to_cliff(spot))):
			continue
		placed += 1
		var where := Transform3D(turn.scaled(Vector3(size, size * 0.85, size)), Vector3(spot.x, soil_at(spot.x, spot.y) + size * 0.18, spot.y))
		if size > 0.6:
			var hull := ConvexPolygonShape3D.new()
			hull.points = where * shapes[kind]
			var shape := CollisionShape3D.new()
			shape.shape = hull
			body.add_child(shape)
		var key := [kind, floori(spot.x / 140.0), floori(spot.y / 140.0)]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(where)
	if kit.visuals:
		for key: Array in groups:
			_scatter(meshes[key[0]], groups[key], Vector3(key[1] + 0.5, 0, key[2] + 0.5) * 140.0, 300.0, true)


## A weathered block, as its points and its mesh.
func _stone(kind: int) -> Array:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 9
	ball.rings = 5
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in points.size():
		var p := points[i]
		# Push the ball out towards a block, then chip it.
		var most := maxf(absf(p.x), maxf(absf(p.y), absf(p.z)))
		p = p.lerp(p / most, 0.55)
		points[i] = p * (1.0 + 0.30 * _rough.get_noise_3dv(p * 42.0 + Vector3.ONE * kind * 90.0)) * Vector3(1.0 + kind * 0.12, 0.82, 0.9)
	var mesh: Mesh = null
	if kit.visuals:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_smooth_group(-1)
		for index in order:
			var p := points[index]
			var shade := 0.78 + 0.22 * clampf(p.y + 0.4, 0.0, 1.0)
			tool.set_color(Color("B8623A") * Color(shade, shade, shade))
			tool.add_vertex(p)
		tool.generate_normals()
		mesh = tool.commit()
	return [points, mesh]


func _joshua_trees() -> void:
	var groups := {0: [], 1: [], 2: []}
	var body := StaticBody3D.new()
	body.name = "TrunkWood"
	kit.add_child(body)
	var trunk := CylinderShape3D.new()
	trunk.radius = 0.24
	trunk.height = 3.0
	var placed: Array[Vector2] = []
	for i in 900:
		var spot := Vector2(_rng.randf_range(-100, 350), _rng.randf_range(-190, 205))
		var size := _rng.randf_range(0.8, 1.35)
		var turn := _rng.randf() * TAU
		var kind := _rng.randi() % 3
		if placed.size() >= 74 or clearance(spot) < 2.0 or in_rock(spot):
			continue
		var crowded := false
		for other in placed:
			crowded = crowded or spot.distance_to(other) < 9.0
		if crowded:
			continue
		placed.append(spot)
		var at := Vector3(spot.x, soil_at(spot.x, spot.y) - 0.1, spot.y)
		groups[kind].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), at))
		var shape := CollisionShape3D.new()
		shape.shape = trunk
		shape.position = at + Vector3(0, 1.5, 0)
		body.add_child(shape)
	if kit.visuals:
		for kind: int in groups:
			_scatter(_joshua(kind), groups[kind], Vector3(125, 0, 0), 0.0, true)


static func _facet(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color, normal := Vector3.ZERO) -> void:
	# Godot draws clockwise triangles.
	var face := (c - a).cross(b - a).normalized() if normal == Vector3.ZERO else normal
	for corner: Vector3 in [a, b, c]:
		tool.set_normal(face)
		tool.set_color(tint)
		tool.add_vertex(corner)


static func _limb(tool: SurfaceTool, a: Vector3, b: Vector3, thick: float, thin: float, tint: Color) -> void:
	var along := (b - a).normalized()
	var u := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var v := along.cross(u)
	for i in 6:
		var p := u * cos(TAU * i / 6.0) + v * sin(TAU * i / 6.0)
		var q := u * cos(TAU * (i + 1) / 6.0) + v * sin(TAU * (i + 1) / 6.0)
		_facet(tool, a + p * thick, b + p * thin, a + q * thick, tint)
		_facet(tool, a + q * thick, b + p * thin, b + q * thin, tint)


## A Joshua tree: forked shaggy limbs, each ending in a burst of stiff leaves.
static func _joshua(kind: int) -> Mesh:
	var dice := RandomNumberGenerator.new()
	dice.seed = 40 + kind
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bark := Color("7A5B43")
	var ends: Array = [[Vector3.ZERO, Vector3(dice.randf_range(-0.1, 0.1), 1.0, dice.randf_range(-0.1, 0.1)), 0.26, 0]]
	while not ends.is_empty():
		var limb: Array = ends.pop_back()
		var from: Vector3 = limb[0]
		var way: Vector3 = (limb[1] as Vector3).normalized()
		var depth: int = limb[3]
		var long := [1.9, 1.15, 0.85, 0.6][depth] * dice.randf_range(0.85, 1.2) as float
		var to := from + way * long
		_limb(tool, from, to, limb[2], limb[2] * 0.82, bark.darkened(0.08 * (depth % 2)))
		var forks := [3, 2, 2, 0][depth] as int
		if depth >= 1 and dice.randf() < 0.3:
			forks = 0
		if forks == 0:
			_burst(tool, to, way, dice)
			continue
		var spin := dice.randf() * TAU
		for i in forks:
			var out := Vector3.FORWARD.rotated(Vector3.UP, spin + TAU * i / forks)
			ends.append([to - way * 0.05, way * 0.75 + out * dice.randf_range(0.55, 0.95) + Vector3.UP * 0.25, limb[2] * 0.78, depth + 1])
	return tool.commit()


static func _burst(tool: SurfaceTool, at: Vector3, way: Vector3, dice: RandomNumberGenerator) -> void:
	for i in 34:
		var out := Vector3(dice.randf_range(-1, 1), dice.randf_range(-1, 1), dice.randf_range(-1, 1)).normalized()
		out = (out + way * 0.55).normalized()
		var side := out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized() * 0.055
		var tint := Color("5E7040").lerp(Color("87864F"), dice.randf())
		if out.dot(way) < -0.1:
			tint = Color("7E6743")
		var tip := at + out * dice.randf_range(0.48, 0.66)
		_facet(tool, at - side, tip, at + side, tint, (out + Vector3.UP * 0.6).normalized())
		_facet(tool, at + side, tip, at - side, tint.darkened(0.1), (out + Vector3.UP * 0.6).normalized())


## Sagebrush, creosote and dry grass. Nobody can bump into these.
func _scrub() -> void:
	const PATCH := 48.0
	var groups: Dictionary = {}
	for i in 30000:
		var spot := Vector2(_dress.randf_range(-HALF.x + 4.0, HALF.x - 4.0), _dress.randf_range(-215, 220))
		var kind := 0 if i % 5 == 0 else (1 if i % 5 == 1 else 2)
		var room := clearance(spot)
		if room < (-3.0 if kind == 2 else 0.5):
			continue
		var gap := road_gap(spot)
		if gap < 8.0 or _worn(spot) > (0.75 if kind == 2 else 0.45) or _rough.get_noise_2dv(spot * 4.0) < -0.10:
			continue
		if in_rock(spot):
			continue
		var size := _dress.randf_range(0.7, 1.35)
		var turn := Basis(Vector3.UP, _dress.randf() * TAU).scaled(Vector3(size, size * _dress.randf_range(0.8, 1.15), size))
		var key := [kind, floori(spot.x / PATCH), floori(spot.y / PATCH)]
		if not groups.has(key):
			groups[key] = []
		groups[key].append(Transform3D(turn, Vector3(spot.x, soil_at(spot.x, spot.y) - 0.03, spot.y)))
	var meshes := [_bush(Color("5F6A4C"), Color("808563"), 0.62), _bush(Color("4F5C2E"), Color("737539"), 0.85), _grass()]
	for key: Array in groups:
		_scatter(meshes[key[0]], groups[key], Vector3(key[1] + 0.5, 0, key[2] + 0.5) * PATCH, 95.0 if key[0] == 2 else 230.0, false)


static func _bush(deep: Color, light: Color, tall: float) -> Mesh:
	var dice := RandomNumberGenerator.new()
	dice.seed = int(tall * 100.0)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 46:
		var way := TAU * dice.randf()
		var lean := dice.randf_range(0.1, 1.05)
		var out := Vector3(cos(way) * sin(lean), cos(lean), sin(way) * sin(lean))
		var long := tall * dice.randf_range(0.7, 1.1)
		var side := out.cross(Vector3.UP + Vector3(0.01, 0, 0)).normalized() * dice.randf_range(0.09, 0.17)
		var root := Vector3(cos(way), 0, sin(way)) * 0.07
		var elbow := root + out * long * 0.62
		var tip := root + out * long + Vector3.UP * 0.05
		var normal := (out + Vector3.UP * 0.8).normalized()
		var tint := deep.lerp(light, dice.randf())
		_facet(tool, root, elbow - side, elbow + side, tint.darkened(0.32), normal)
		_facet(tool, elbow - side, tip, elbow + side, tint, normal)
		_facet(tool, root, elbow + side, elbow - side, tint.darkened(0.36), normal)
		_facet(tool, elbow + side, tip, elbow - side, tint.darkened(0.05), normal)
	return tool.commit()


static func _grass() -> Mesh:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 15:
		var way := TAU * i / 15.0 + dice.randf() * 0.4
		var out := Vector3(cos(way), 0, sin(way))
		var root := out * 0.06
		var tip := out * dice.randf_range(0.14, 0.34) + Vector3.UP * dice.randf_range(0.26, 0.50)
		var side := Vector3(-out.z, 0, out.x) * 0.022
		var tint := Color("A98348").lerp(Color("876635"), dice.randf())
		_facet(tool, root - side, tip, root + side, tint, Vector3(0, 1, 0))
		_facet(tool, root + side, tip, root - side, tint, Vector3(0, 1, 0))
	return tool.commit()


func _scatter(mesh: Mesh, places: Array, middle: Vector3, seen: float, shadows: bool) -> void:
	if places.is_empty():
		return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.mesh = mesh
	many.instance_count = places.size()
	for i in places.size():
		var where: Transform3D = places[i]
		many.set_instance_transform(i, Transform3D(where.basis, where.origin - middle))
		var tone := 0.88 + 0.24 * fposmod(where.origin.x * 3.7 + where.origin.z * 1.9, 1.0)
		many.set_instance_color(i, Color(tone, tone, tone * 0.97))
	var field := MultiMeshInstance3D.new()
	field.name = "Scatter"
	field.multimesh = many
	field.position = middle
	field.material_override = Builder.surface("flat")
	field.visibility_range_end = seen
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.add_child(field)
