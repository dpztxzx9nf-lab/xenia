class_name WorldTile
extends RefCounted
## One square of real terrain at one level of detail. measure() does all the thinking and
## is safe on a worker thread; the streamer turns the result into nodes.
##
## Every ring samples the same WorldField, so a mountain 8 km away is the one you climb.

## Tile size, cells along a side and skirt depth for Ring 0 (near) to Ring 3 (macro).
const SIZE: Array[float] = [96.0, 384.0, 1536.0, 3072.0]
const CELLS: Array[int] = [32, 32, 48, 48]
## A skirt hangs from every edge. It must be deeper than two rings can disagree.
const SKIRT: Array[float] = [32.0, 64.0, 150.0, 210.0]
## Roads and rivers are narrower than far cells, so out there they ride on the mesh.
const LIFT: Array[float] = [0.0, 0.35, 1.6, 3.0]
const BORDER := 2
const GRASS := Color("6fb236")
const GRASS_DRY := Color("a9b84a")
const GRASS_LUSH := Color("4a9a3a")
const WHEAT := Color("dcb84e")
const CROP := Color("4f9f45")
const ALPINE_GRASS := Color("5a9150")
const TUNDRA := Color("8f9a62")
const DESERT_SAND := Color("dd8449")
const DESERT_PALE := Color("e09358")
const COAST_GRASS := Color("8fb04a")
const GRAVEL := Color("b39f7c")
## Places that stand among lawns, where the others stand on trodden gravel.
const LAWNS: Array[StringName] = [&"maple_heights", &"millbrook", &"gull_cove"]
## And those that stand on the ground as it was.
const BARE: Array[StringName] = [&"silver_gulch"]
## Trees stay this far from bare land, for their branches.
const TREE_ROOM := 3.2
## The root of what is never shown in full. See world_foliage.gdshader.
const NO_ROOT := Vector2(200.0, 0.0)
const Bunkers := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")

var level := 0
var ix := 0
var iz := 0
var size := 96.0
var cells := 32
var step := 3.0
## The north-west corner and the middle, in 64-bit world metres.
var x := 0.0
var z := 0.0
var middle_x := 0.0
var middle_z := 0.0

var low := INF
var high := -INF
## The steepest slope in it, as rise over run. Ground flatter than the lowest sun shades nothing.
var steep := 0.0
var faces := PackedVector3Array()
var land: Array = []
var road: Array = []
var water: Array = []
var river: Array = []
var props: Dictionary[StringName, Array] = {}
## All of it as two meshes, because every kind has the same paint: what throws a shadow on the
## nearest ring, and the grass or anything further off.
var standing: Array = []
var strewn: Array = []

## Squares where nothing grows, each as [x, z, half, yaw]. Set it before measure().
var bare: Array = []

var _heights := PackedFloat32Array()  # with BORDER more cells all round
var _wide := 0
static var _patches: FastNoiseLite


func _init(ring: int, tile_x: int, tile_z: int) -> void:
	level = ring
	ix = tile_x
	iz = tile_z
	size = SIZE[ring]
	cells = CELLS[ring]
	step = size / cells
	x = ix * size
	z = iz * size
	middle_x = x + size * 0.5
	middle_z = z + size * 0.5
	if _patches == null:
		_patches = FastNoiseLite.new()
		_patches.noise_type = FastNoiseLite.TYPE_CELLULAR
		_patches.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
		_patches.cellular_distance_function = FastNoiseLite.DISTANCE_MANHATTAN
		_patches.seed = 4201
		_patches.frequency = 1.0 / 190.0


## Work everything out. `solid` asks for collision faces, `drawn` for looks.
func measure(field: WorldField, solid: bool, drawn: bool) -> void:
	_sample(field, drawn)
	var segments := PackedInt32Array()
	if field.roads and level < 3:
		segments = field.roads.owned_by(x, z, size)
	if solid:
		_solidify(field, segments)
	if not drawn:
		return
	_draw_land(field)
	if not segments.is_empty():
		_draw_road(field, segments)
	if low < 1.0:
		_draw_sea()
	if level < 3 and absf(middle_x) < 1000.0 + size and z < 3800.0 and z + size > WorldField.RIVER[0].x:
		_draw_river(field)
	if level < 2:
		props = WorldWilderness.scatter(field, x, z, size, ground, level == 1)
		_weed()
		if not segments.is_empty():
			var beside := WorldRoadside.furnish(field, segments, middle_x, middle_z)
			for id in beside:
				props[id] = beside[id]
		standing = _joined(func(id: StringName) -> bool: return level == 0 and id != &"tuft")
		strewn = _joined(func(id: StringName) -> bool: return level > 0 or id == &"tuft")


func _weed() -> void:
	for row: Array in bare:
		var middle := Vector3(row[0] - middle_x, 0.0, row[1] - middle_z)
		var back := Basis(Vector3.UP, -float(row[3]))
		for id in props:
			var room: float = row[2] + (TREE_ROOM if id in [&"pine", &"oak"] else 0.4)
			props[id] = props[id].filter(func(spot: Transform3D) -> bool:
				var off := back * (spot.origin - middle)
				return maxf(absf(off.x), absf(off.z)) > room)


## The shapes of those kinds, each where it stands. Every corner knows where its plant is rooted,
## so that world_foliage.gdshader can leave out the ones close_plants.gd shows in full.
func _joined(wanted: Callable) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var roots := PackedVector2Array()
	var order := PackedInt32Array()
	for id in props:
		if id == &"wires" or not wanted.call(id):
			continue
		var grows := level == 0 and PlantShapes.VARIANTS.has(id)
		for spot: Transform3D in props[id]:
			# By its place in the world, so a tree keeps its shape and tone when a finer ring takes over.
			var dice := PlantShapes.dice_at(middle_x + spot.origin.x, middle_z + spot.origin.z)
			var variant := PlantShapes.variant_at(id, dice)
			var shape := WorldShapes.arrays(id, variant)
			var corners: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
			var faced: PackedVector3Array = shape[Mesh.ARRAY_NORMAL]
			var turns: PackedInt32Array = shape[Mesh.ARRAY_INDEX]
			var first := points.size()
			for i in turns:
				order.append(first + i)
			points.append_array(spot * corners)
			normals.append_array(Transform3D(spot.basis.inverse().transposed(), Vector3.ZERO) * faced)
			colors.append_array(WorldShapes.toned(id, posmod(dice, WorldShapes.TONES), variant))
			var root := PackedVector2Array()
			root.resize(corners.size())
			root.fill(Vector2(spot.origin.x, spot.origin.z) if grows else NO_ROOT)
			roots.append_array(root)
	if points.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = roots
	arrays[Mesh.ARRAY_INDEX] = order
	return arrays


func _sample(field: WorldField, border: bool) -> void:
	_wide = cells + 1 + BORDER * 2
	_heights.resize(_wide * _wide)
	var skip := 0 if border else BORDER
	for j in range(skip, _wide - skip):
		for i in range(skip, _wide - skip):
			var h := field.soil_at(x + (i - BORDER) * step, z + (j - BORDER) * step, step * 1.45)
			_heights[j * _wide + i] = h
			if i >= BORDER and j >= BORDER and i <= cells + BORDER and j <= cells + BORDER:
				low = minf(low, h)
				high = maxf(high, h)


## The sampled height of a grid corner, 0 to `cells` each way.
func corner(i: int, j: int) -> float:
	return _heights[(j + BORDER) * _wide + i + BORDER]


func _spot(i: int, j: int) -> Vector3:
	return Vector3(i * step - size * 0.5, corner(i, j), j * step - size * 0.5)


## The height of this tile's own triangles at a world place, and how steep they are.
func ground(world_x: float, world_z: float) -> Vector2:
	var u := clampf((world_x - x) / step, 0.0, cells - 0.001)
	var v := clampf((world_z - z) / step, 0.0, cells - 0.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var a := corner(i, j)
	var b := corner(i + 1, j)
	var c := corner(i, j + 1)
	var d := corner(i + 1, j + 1)
	var right := b - a if u + v < 1.0 else d - c
	var down := c - a if u + v < 1.0 else d - b
	var h := a + right * u + down * v if u + v < 1.0 else d - right * (1.0 - u) - down * (1.0 - v)
	return Vector2(h, sqrt(right * right + down * down) / step)


# Solids

func _solidify(field: WorldField, segments: PackedInt32Array) -> void:
	for j in cells:
		for i in cells:
			var b := _spot(i + 1, j)
			var c := _spot(i, j + 1)
			faces.append_array([_spot(i, j), b, c, b, _spot(i + 1, j + 1), c])
	faces = Bunkers.cut_faces(faces, Bunkers.holes_in(x, z, size, Vector2(middle_x, middle_z)))
	for i in segments:
		var from := _across(field, i)
		var to := _across(field, i + 1)
		for k in 3:
			faces.append_array([from[k], to[k], to[k + 1], from[k], to[k + 1], from[k + 1]])


## Left shoulder, left edge, right edge, right shoulder of a road, in tile space.
func _across(field: WorldField, i: int) -> PackedVector3Array:
	var roads := field.roads
	var at := Vector3(roads.px[i] - middle_x, roads.py[i], roads.pz[i] - middle_z)
	var out := roads.side(i)
	var half := roads.half[i]
	var foot := Vector3.DOWN * (WorldRoadSplines.DROP + 0.05)
	out.y = roads.tilt[i]
	return PackedVector3Array([at - out * (half + WorldRoadSplines.SHOULDER) + foot, at - out * half,
		at + out * half, at + out * (half + WorldRoadSplines.SHOULDER) + foot])


# Looks

func _draw_land(field: WorldField) -> void:
	var side := cells + 1
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	for j in side:
		for i in side:
			var here := (j + BORDER) * _wide + i + BORDER
			var tilt := Vector3(_heights[here - 1] - _heights[here + 1], step * 2.0, _heights[here - _wide] - _heights[here + _wide])
			if level == 0:
				# A wider look evens out the small teeth where a bank crosses the grid.
				tilt += Vector3(_heights[here - 2] - _heights[here + 2], step * 4.0, _heights[here - _wide * 2] - _heights[here + _wide * 2])
			var normal := tilt.normalized()
			var wx := x + i * step
			var wz := z + j * step
			var weights := field.biome_weights(wx, wz)
			steep = maxf(steep, absf(_heights[here + 1] - _heights[here]) / step)
			steep = maxf(steep, absf(_heights[here + _wide] - _heights[here]) / step)
			spots.append(_spot(i, j))
			normals.append(normal)
			tints.append(_soil_tint(field, wx, wz, _heights[here], 1.0 - normal.y, weights))
			uv.append(Vector2(weights.z, weights.y))
			uv2.append(Vector2(field.moisture_from(wx + 900.0, wz, weights) - 0.5, weights.w))
	var holes: Array[Rect2] = []
	if level == 0:
		holes = Bunkers.holes_in(x, z, size, Vector2(middle_x, middle_z))
	for j in cells:
		for i in cells:
			var a := j * side + i
			var square := Rect2(i * step - size * 0.5, j * step - size * 0.5, step, step)
			if holes.any(func(hole: Rect2) -> bool: return hole.intersects(square)):
				_draw_cut(holes, square, PackedInt32Array([a, a + 1, a + side, a + side + 1]), spots, normals, tints, uv, uv2, index)
				continue
			index.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	# The skirt: the rim again, hung straight down with the rim's own look.
	var rim := PackedInt32Array()
	for k in cells:
		rim.append(k)
	for k in cells:
		rim.append(k * side + cells)
	for k in cells:
		rim.append(cells * side + cells - k)
	for k in cells:
		rim.append((cells - k) * side)
	var first := spots.size()
	# Not down into the tunnels that people walk in.
	var under: Array[Dictionary] = []
	if level < 2:
		under = Drains.covers_in(Rect2(x, z, size, size).grow(step))
	for at in rim:
		var deep := SKIRT[level]
		var here := Vector2(middle_x + spots[at].x, middle_z + spots[at].z)
		for part in under:
			if (part["on"] as Rect2).grow(step).has_point(here):
				deep = clampf(spots[at].y - float(part["top"]), 0.02, deep)
		spots.append(spots[at] + Vector3.DOWN * deep)
		normals.append(normals[at])
		tints.append(tints[at])
		uv.append(uv[at])
		uv2.append(uv2[at])
	for k in rim.size():
		var next := (k + 1) % rim.size()
		index.append_array([rim[k], first + k, rim[next], rim[next], first + k, first + next])
	land = _arrays(spots, normals, tints, uv, index)
	land[Mesh.ARRAY_TEX_UV2] = uv2


## One cell with the stairs of a bunker going down through it. `at` is its four corners.
func _draw_cut(holes: Array[Rect2], square: Rect2, at: PackedInt32Array, spots: PackedVector3Array, normals: PackedVector3Array, tints: PackedColorArray, uv: PackedVector2Array, uv2: PackedVector2Array, index: PackedInt32Array) -> void:
	for piece in Bunkers.cut([PackedVector3Array([spots[at[0]], spots[at[1]], spots[at[2]]]), PackedVector3Array([spots[at[1]], spots[at[3]], spots[at[2]]])], holes):
		var from := spots.size()
		for spot in piece:
			var u := clampf((spot.x - square.position.x) / square.size.x, 0.0, 1.0)
			var v := clampf((spot.z - square.position.y) / square.size.y, 0.0, 1.0)
			spots.append(spot)
			normals.append(normals[at[0]].lerp(normals[at[1]], u).lerp(normals[at[2]].lerp(normals[at[3]], u), v).normalized())
			tints.append(tints[at[0]].lerp(tints[at[1]], u).lerp(tints[at[2]].lerp(tints[at[3]], u), v))
			uv.append(uv[at[0]].lerp(uv[at[1]], u).lerp(uv[at[2]].lerp(uv[at[3]], u), v))
			uv2.append(uv2[at[0]].lerp(uv2[at[1]], u).lerp(uv2[at[2]].lerp(uv2[at[3]], u), v))
		for k in range(1, piece.size() - 1):
			index.append_array([from, from + k, from + k + 1])


static func _arrays(spots: PackedVector3Array, normals: PackedVector3Array, tints: PackedColorArray, uv: PackedVector2Array, index: PackedInt32Array) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = index
	return arrays


static func _soil_tint(field: WorldField, wx: float, wz: float, h: float, steep: float, weights: Vector4) -> Color:
	var damp := field.moisture_from(wx, wz, weights)
	var patch := _patches.get_noise_2d(wx, wz)
	var valley := GRASS_DRY.lerp(GRASS, smoothstep(0.32, 0.46, damp)).lerp(GRASS_LUSH, smoothstep(0.62, 0.72, damp))
	# Fields on the level ground around the farms and towns.
	if weights.x > 0.6 and steep < 0.006 and patch > 0.1:
		valley = WHEAT if patch > 0.55 else CROP
	var alpine := ALPINE_GRASS.lerp(TUNDRA, smoothstep(WorldField.TREELINE - 40.0, WorldField.TREELINE + 10.0, h))
	var desert := DESERT_SAND.lerp(DESERT_PALE, smoothstep(-0.05, 0.05, patch))
	var tint := valley * weights.x + alpine * weights.y + desert * weights.z + COAST_GRASS * weights.w
	for pad in field.pads:
		var dx: float = wx - pad["x"]
		var dz: float = wz - pad["z"]
		var inner: float = pad["inner"]
		if absf(dx) < inner and absf(dz) < inner:
			if pad["id"] in LAWNS:
				tint = tint.lerp(GRASS.lerp(GRASS_LUSH, 0.5 + patch * 0.5), 1.0 - smoothstep(inner * 0.86, inner, sqrt(dx * dx + dz * dz)))
			elif pad["id"] not in BARE:
				tint = tint.lerp(GRAVEL, 0.85 * (1.0 - smoothstep(inner * 0.62, inner * 0.72, sqrt(dx * dx + dz * dz))))
	tint.a = 1.0
	return tint


## The roads whose middles are in this tile. Near, the paving is exact; far off it rides
## on the coarse mesh, a little wider so that it stays readable.
func _draw_road(field: WorldField, segments: PackedInt32Array) -> void:
	var roads := field.roads
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	var grow := 1.0 if level < 2 else 1.5
	for i in segments:
		var road_info: Dictionary = roads.lines[roads.road_of[i]]
		var dirt := 0.0 if road_info["kind"] == WorldRoadSplines.Kind.HIGHWAY else 1.0
		var from := spots.size()
		for p: int in [i, i + 1]:
			var across := _across(field, p)
			var middle := (across[1] + across[2]) * 0.5
			var along: float = (p - road_info["first"]) * WorldRoadSplines.STEP
			for k in 4:
				var spot := middle + (across[k] - middle) * Vector3(grow, 1.0, grow)
				if level > 0:
					spot.y = maxf(spot.y, ground(spot.x + middle_x, spot.z + middle_z).x) + LIFT[level]
				else:
					# Junctions overlap at one height; keep the busier road on top.
					spot.y += 0.03 - 0.02 * dirt - 0.001 * roads.road_of[i]
				spots.append(spot)
				normals.append(Vector3.UP)
				tints.append(Color(dirt, roads.half[p] / 10.0, 0.0))
				uv.append(Vector2([-1.0, -1.0, 1.0, 1.0][k] * (roads.half[p] + (WorldRoadSplines.SHOULDER if k % 3 == 0 else 0.0)), along))
		for k in 3:
			index.append_array([from + k, from + k + 4, from + k + 1, from + k + 1, from + k + 4, from + k + 5])
		if level < 2 and roads.pullout_at(i) + roads.pullout_at(i + 1) > 0.0:
			_draw_pullout(field, i, spots, normals, tints, uv, index)
	road = _arrays(spots, normals, tints, uv, index)


func _draw_pullout(field: WorldField, i: int, spots: PackedVector3Array, normals: PackedVector3Array, tints: PackedColorArray, uv: PackedVector2Array, index: PackedInt32Array) -> void:
	var roads := field.roads
	var from := spots.size()
	for p: int in [i, i + 1]:
		var out := roads.side(p)
		var at := Vector3(roads.px[p] - middle_x, roads.py[p] - WorldRoadSplines.DROP + 0.06, roads.pz[p] - middle_z)
		for off: float in [roads.half[p] + 0.6, roads.half[p] + 0.6 + roads.pullout_at(p) * WorldRoadSplines.PULLOUT_WIDE]:
			spots.append(at + out * off + Vector3.UP * LIFT[level])
			normals.append(Vector3.UP)
			tints.append(Color(0.0, 0.0, 0.0))
			uv.append(Vector2(off, 0.0))
	index.append_array([from, from + 2, from + 1, from + 1, from + 2, from + 3])


## The sea, on this tile's own grid so its edges always meet the next tile's: every
## vertex is at y = 0. Only cells that touch water are kept.
func _draw_sea() -> void:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	for j in cells:
		for i in cells:
			if minf(minf(corner(i, j), corner(i + 1, j)), minf(corner(i, j + 1), corner(i + 1, j + 1))) > 0.6:
				continue
			var from := spots.size()
			for k in 4:
				var a := i + k % 2
				var b := j + (1 if k > 1 else 0)
				spots.append(Vector3(a * step - size * 0.5, WorldField.SEA, b * step - size * 0.5))
				normals.append(Vector3.UP)
				tints.append(Color.WHITE)
				uv.append(Vector2(maxf(WorldField.SEA - corner(a, b), 0.0), 0.0))
			index.append_array([from, from + 1, from + 2, from + 1, from + 3, from + 2])
	if not index.is_empty():
		water = _arrays(spots, normals, tints, uv, index)


func _draw_river(field: WorldField) -> void:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var uv := PackedVector2Array()
	var index := PackedInt32Array()
	var reach: float = [8.0, 16.0, 48.0][level]
	for k in roundi(size / reach):
		var z0 := z + k * reach
		var center := field.river_x(z0 + reach * 0.5)
		if not WorldField.has_river(z0) or not WorldField.has_river(z0 + reach) or center < x or center >= x + size:
			continue
		var from := spots.size()
		for wz: float in [z0, z0 + reach]:
			var at := field.river_x(wz)
			var top := field.river_level(wz)
			for off: float in [-24.0, -12.0, 12.0, 24.0]:
				var h := top
				if level > 0:
					# Coarse cells can not hold the channel, so the water lies on the mesh.
					off *= 0.72
					h = maxf(top, ground(at + off, wz).x + LIFT[level] * 0.5)
				# Just over the sea where the two meet.
				spots.append(Vector3(at + off - middle_x, h + 0.04, wz - middle_z))
				normals.append(Vector3.UP)
				tints.append(Color.WHITE)
				uv.append(Vector2(3.0, 0.0) if absf(off) < 13.0 else Vector2(1.2, 0.0))
		for i in 3:
			index.append_array([from + i, from + i + 1, from + i + 4, from + i + 1, from + i + 5, from + i + 4])
	if not index.is_empty():
		river = _arrays(spots, normals, tints, uv, index)
