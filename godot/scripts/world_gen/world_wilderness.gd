class_name WorldWilderness
extends RefCounted
## Trees, scrub, cactus and rocks, scattered by slope, height and moisture.
##
## plan_chunk() is a pure function of the chunk, so a client and a server always agree on
## what is solid. It may run on a worker thread. add_chunk() then turns a plan into one
## MultiMeshInstance3D per kind of thing.

enum Kind { PINE, BROADLEAF, SHORE_PINE, SHRUB, SAGE, CACTUS, BOULDER, RED_ROCK, SHORE_ROCK, SCREE, DRIFTWOOD, GRASS, DRY_GRASS }

const NAMES: Array[String] = ["Pines", "Broadleaves", "ShorePines", "Shrubs", "Sage", "Cactus", "Boulders", "RedRocks", "ShoreRocks", "Scree", "Driftwood", "Grass", "DryGrass"]
const TREES: Array[Kind] = [Kind.PINE, Kind.BROADLEAF, Kind.SHORE_PINE]
## Rise per metre, squared, at the slopes that matter: 28 degrees is where trees stop.
const TREE_LIMIT := 0.2827
const GENTLE := 0.07
const FLOATS := 16  # Per instance: a 3x4 transform and a colour.

const TREE_ROWS := 15  # Candidates along each side of a chunk.
const ROCK_ROWS := 9
const SCRUB_ROWS := 13
const GRASS_ROWS := 34

const BARK := Color("6B4A35")
const PINE_GREEN := Color("2F7A43")
const PINE_DARK := Color("23623A")
const LEAF := Color("5C9E35")
const LEAF_DARK := Color("478430")

var _meshes: Dictionary[int, ArrayMesh] = {}
var _material: StandardMaterial3D


## What grows in a chunk. `tier` 0 has everything, 1 leaves out the small things and 2 keeps
## only trees. Whatever is kept is always in the same place. Returns "items", a buffer per
## kind in chunk space, and "solids", as [x, y, z, radius, height, is round] apiece.
func plan_chunk(chunk: Vector2i, field: WorldField, roads: WorldRoadSplines, tier := 0, solid := true, visual := true) -> Dictionary:
	var items: Dictionary[int, PackedFloat32Array] = {}
	var solids := PackedFloat32Array()
	var plan := {"items": items, "solids": solids, "tier": tier}
	var origin := Vector2(chunk) * WorldField.CHUNK
	# Each pass has its own dice, so a chunk drawn from afar matches the same one up close.
	var dice := RandomNumberGenerator.new()
	dice.seed = _seed(chunk, 1, field)
	_trees(origin, field, roads, dice, items, solids)
	if tier < 2:
		dice.seed = _seed(chunk, 2, field)
		_rocks(origin, field, roads, dice, items, solids)
		dice.seed = _seed(chunk, 3, field)
		_scrub(origin, field, roads, dice, items, solids)
	if tier < 1 and visual:
		dice.seed = _seed(chunk, 4, field)
		_grass(origin, field, roads, dice, items)
	plan["solids"] = solids if solid else PackedFloat32Array()
	if not visual:
		items.clear()
	return plan


static func _seed(chunk: Vector2i, turn: int, field: WorldField) -> int:
	return ((chunk.x + 32768) * 65536 + chunk.y + 32768) * 16 + turn + field.world_seed * 7919


## How clear a spot is of roads and places: 0 keeps everything away.
static func _room(x: float, z: float, off_road: float, field: WorldField, roads: WorldRoadSplines) -> float:
	if roads and roads.edge_gap(x, z) < off_road:
		return 0.0
	return field.poi_clearance_factor(x, z)


func _trees(origin: Vector2, field: WorldField, roads: WorldRoadSplines, dice: RandomNumberGenerator, items: Dictionary[int, PackedFloat32Array], solids: PackedFloat32Array) -> void:
	const GAP := WorldField.CHUNK / TREE_ROWS
	for row in TREE_ROWS:
		for column in TREE_ROWS:
			var at := origin + Vector2(column + dice.randf_range(0.1, 0.9), row + dice.randf_range(0.1, 0.9)) * GAP
			var keep := dice.randf()
			var pick := dice.randf()
			var size := dice.randf()
			var yaw := dice.randf() * TAU
			var tint := dice.randf()
			var w := field.weights_at(at.x, at.y)
			if w.z > 0.85:
				continue
			var room := _room(at.x, at.y, 8.0, field, roads)
			if room < 0.35 or keep > room:
				continue
			var height := field.height_at(at.x, at.y)
			# A thin sprinkle everywhere, and proper woods where the ground is wooded.
			var cover := field.forest_at(at.x, at.y, height, w)
			var lone := 0.03 * (1.0 - w.z) * smoothstep(WorldField.TREELINE, WorldField.TREELINE - 60.0, height)
			if keep > cover * 0.92 + lone or height < 2.4:
				continue
			if field.gradient_at(at.x, at.y, 2.0).length_squared() > TREE_LIMIT or field.water_level_at(at.x, at.y) > -INF:
				continue
			var kind := Kind.PINE
			if pick < w.w:
				kind = Kind.SHORE_PINE
			elif pick < w.w + w.x * smoothstep(70.0, 25.0, height) * 0.72:
				kind = Kind.BROADLEAF
			# Trees shrink towards the treeline.
			var scale := lerpf(0.72, 1.35, size * size) * lerpf(0.5, 1.0, smoothstep(WorldField.TREELINE + 10.0, WorldField.TREELINE - 80.0, height))
			var shade := lerpf(0.82, 1.16, tint)
			_put(items, kind, Vector3(at.x - origin.x, height - 0.25, at.y - origin.y), Basis(Vector3.UP, yaw if kind != Kind.SHORE_PINE else yaw * 0.08) * scale, Color(shade * lerpf(0.94, 1.08, size), shade, shade * 0.95))
			solids.append_array([at.x - origin.x, height, at.y - origin.y, 0.34 * scale, 5.0 * scale, 0.0])


func _rocks(origin: Vector2, field: WorldField, roads: WorldRoadSplines, dice: RandomNumberGenerator, items: Dictionary[int, PackedFloat32Array], solids: PackedFloat32Array) -> void:
	const GAP := WorldField.CHUNK / ROCK_ROWS
	for row in ROCK_ROWS:
		for column in ROCK_ROWS:
			var at := origin + Vector2(column + dice.randf(), row + dice.randf()) * GAP
			var keep := dice.randf()
			var pick := dice.randf()
			var size := dice.randf()
			var turn := Vector3(dice.randf_range(-0.35, 0.35), dice.randf() * TAU, dice.randf_range(-0.35, 0.35))
			var tint := dice.randf_range(0.88, 1.1)
			if keep > 0.62 or _room(at.x, at.y, 3.0, field, roads) < 0.8:
				continue
			var height := field.height_at(at.x, at.y)
			if height < -3.0:
				continue
			var steep := field.gradient_at(at.x, at.y, 2.0).length_squared()
			var w := field.weights_at(at.x, at.y)
			var chance := lerpf(0.05 + 0.1 * w.z + 0.05 * w.w, 0.62, smoothstep(GENTLE, TREE_LIMIT, steep))
			chance += 0.25 * w.y * smoothstep(WorldField.TREELINE - 30.0, WorldField.TREELINE + 30.0, height)
			if keep > chance:
				continue
			var kind := Kind.BOULDER
			if pick < w.z:
				kind = Kind.RED_ROCK
			elif pick < w.z + w.w:
				kind = Kind.SHORE_ROCK
			var scale := 0.45 + 2.3 * size * size * size
			if kind == Kind.RED_ROCK:
				scale *= 1.45
			_put(items, kind, Vector3(at.x - origin.x, height, at.y - origin.y), Basis.from_euler(turn) * scale, Color(tint, tint, tint))
			if scale > 0.7:
				solids.append_array([at.x - origin.x, height + 0.1 * scale, at.y - origin.y, 0.88 * scale, 0.0, 1.0])
			if steep > GENTLE:
				# Loose stones around whatever came down the hill.
				for i in 3:
					var angle := pick * TAU + i * 2.1
					var beside := at + Vector2(cos(angle), sin(angle)) * (scale + 0.8 + i * 0.5)
					var y := field.height_at(beside.x, beside.y)
					var color := Color("8B9099") if kind == Kind.BOULDER else Color("C0603A") if kind == Kind.RED_ROCK else Color("A89A80")
					_put(items, Kind.SCREE, Vector3(beside.x - origin.x, y, beside.y - origin.y), Basis(Vector3.UP, angle) * (0.22 + 0.2 * size), color * tint)


func _scrub(origin: Vector2, field: WorldField, roads: WorldRoadSplines, dice: RandomNumberGenerator, items: Dictionary[int, PackedFloat32Array], solids: PackedFloat32Array) -> void:
	const GAP := WorldField.CHUNK / SCRUB_ROWS
	for row in SCRUB_ROWS:
		for column in SCRUB_ROWS:
			var at := origin + Vector2(column + dice.randf(), row + dice.randf()) * GAP
			var keep := dice.randf()
			var pick := dice.randf()
			var size := dice.randf_range(0.7, 1.35)
			var yaw := dice.randf() * TAU
			var tint := dice.randf_range(0.86, 1.14)
			if keep > 0.4 or _room(at.x, at.y, 2.5, field, roads) < 0.7:
				continue
			var height := field.height_at(at.x, at.y)
			if height < 0.35 or height > WorldField.TREELINE + 15.0 or field.water_level_at(at.x, at.y) > -INF:
				continue
			if field.gradient_at(at.x, at.y, 2.0).length_squared() > TREE_LIMIT:
				continue
			var w := field.weights_at(at.x, at.y)
			var place := Vector3(at.x - origin.x, height - 0.05, at.y - origin.y)
			var color := Color(tint, tint, tint)
			if height < 2.3:
				if field.inland_at(at.x, at.y) < 32.0 and keep < 0.13:
					_put(items, Kind.DRIFTWOOD, place, Basis(Vector3.UP, yaw) * size, color)
				continue
			if pick < w.z:
				if keep < 0.055:
					_put(items, Kind.CACTUS, place, Basis(Vector3.UP, yaw) * size, color)
					solids.append_array([place.x, height, place.z, 0.3 * size, 3.4 * size, 0.0])
				elif keep < 0.36:
					_put(items, Kind.SAGE, place, Basis(Vector3.UP, yaw) * size, color)
			elif keep < 0.08 + 0.3 * smoothstep(0.4, 0.75, field.moisture_for(at.x, at.y, w)):
				_put(items, Kind.SHRUB, place, Basis(Vector3.UP, yaw) * size, color)


func _grass(origin: Vector2, field: WorldField, roads: WorldRoadSplines, dice: RandomNumberGenerator, items: Dictionary[int, PackedFloat32Array]) -> void:
	const GAP := WorldField.CHUNK / GRASS_ROWS
	for row in GRASS_ROWS:
		for column in GRASS_ROWS:
			var at := origin + Vector2(column + dice.randf(), row + dice.randf()) * GAP
			var keep := dice.randf()
			var pick := dice.randf()
			var size := dice.randf_range(0.7, 1.4)
			var tint := dice.randf_range(0.88, 1.14)
			if keep > 0.45 + 0.5 * field.patch_at(at.x, at.y) or _room(at.x, at.y, 0.8, field, roads) < 0.3:
				continue
			var height := field.height_at(at.x, at.y)
			if height < 2.2 or height > WorldField.SNOWLINE - 40.0 or field.water_level_at(at.x, at.y) > -INF:
				continue
			if field.gradient_at(at.x, at.y).length_squared() > TREE_LIMIT:
				continue
			var kind := Kind.DRY_GRASS if pick < field.weights_at(at.x, at.y).z else Kind.GRASS
			if kind == Kind.DRY_GRASS and keep > 0.25:
				continue
			_put(items, kind, Vector3(at.x - origin.x, height - 0.03, at.y - origin.y), Basis(Vector3.UP, pick * 40.0) * size, Color(tint, tint, tint * 0.95))


static func _put(items: Dictionary[int, PackedFloat32Array], kind: int, at: Vector3, basis: Basis, color: Color) -> void:
	var buffer: PackedFloat32Array = items.get(kind, PackedFloat32Array())
	buffer.append_array([
		basis.x.x, basis.y.x, basis.z.x, at.x, basis.x.y, basis.y.y, basis.z.y, at.y, basis.x.z, basis.y.z, basis.z.z, at.z,
		color.r, color.g, color.b, 1.0])
	items[kind] = buffer


# Drawing

func add_chunk(parent: Node3D, plan: Dictionary) -> void:
	var items: Dictionary[int, PackedFloat32Array] = plan["items"]
	var tier: int = plan["tier"]
	for kind: int in items:
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.use_colors = true
		many.mesh = mesh_for(kind, tier > 0)
		many.instance_count = items[kind].size() / FLOATS
		many.buffer = items[kind]
		var node := MultiMeshInstance3D.new()
		node.name = NAMES[kind]
		node.multimesh = many
		if tier > 0 or kind in [Kind.GRASS, Kind.DRY_GRASS, Kind.SCREE]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)


## Trunks, cactus and boulders to walk into, added straight to a chunk's body.
static func add_solids(body: StaticBody3D, plan: Dictionary) -> void:
	var solids: PackedFloat32Array = plan["solids"]
	for i in range(0, solids.size(), 6):
		var at := Vector3(solids[i], solids[i + 1], solids[i + 2])
		var shape: Shape3D
		if solids[i + 5] > 0.0:
			shape = SphereShape3D.new()
			shape.radius = solids[i + 3]
		else:
			shape = CylinderShape3D.new()
			shape.radius = solids[i + 3]
			shape.height = solids[i + 4]
			at.y += solids[i + 4] * 0.5
		var holder := body.create_shape_owner(body)
		body.shape_owner_add_shape(holder, shape)
		body.shape_owner_set_transform(holder, Transform3D(Basis(), at))


## The model for a kind of thing. Trees have a much simpler one for the distance.
func mesh_for(kind: int, far := false) -> ArrayMesh:
	var key := kind + (100 if far and kind in TREES else 0)
	if not _meshes.has(key):
		if not _material:
			_material = WorldMeshBrush.paint()
		var brush := WorldMeshBrush.new()
		_model(brush, kind, key >= 100)
		var mesh := brush.commit()
		mesh.surface_set_material(0, _material)
		_meshes[key] = mesh
	return _meshes[key]


static func _at(x: float, y: float, z: float, lean := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(lean), Vector3(x, y, z))


static func _model(brush: WorldMeshBrush, kind: int, far: bool) -> void:
	match kind:
		Kind.PINE:
			if far:
				brush.cone(_at(0, 1.2, 0), 2.3, 0.0, 4.6, 5, PINE_DARK)
				brush.cone(_at(0, 4.2, 0), 1.6, 0.0, 5.0, 5, PINE_GREEN)
				return
			brush.cone(_at(0, 0, 0), 0.3, 0.16, 3.0, 6, BARK)
			for i in 4:
				var wide := lerpf(2.35, 0.95, i / 3.0)
				brush.cone(_at(0, 1.5 + i * 1.75, 0, Vector3(0, i * 0.5, 0)), wide, 0.0, 2.9 - i * 0.12, 9, PINE_DARK.lerp(PINE_GREEN, i / 3.0))
		Kind.BROADLEAF:
			if far:
				brush.lump(_at(0, 4.6, 0), Vector3(2.7, 2.9, 2.7), 0.2, 4, LEAF, 0, 0.0)
				return
			brush.cone(_at(0, 0, 0), 0.34, 0.2, 3.4, 7, BARK)
			brush.beam(Vector3(0, 2.3, 0), Vector3(1.1, 3.9, 0.4), 0.2, 0.2, BARK)
			brush.beam(Vector3(0, 2.5, 0), Vector3(-1.0, 4.0, -0.5), 0.2, 0.2, BARK)
			brush.lump(_at(0.1, 5.3, 0), Vector3(2.0, 1.9, 2.0), 0.35, 4, LEAF, 1, 0.0)
			brush.lump(_at(1.25, 4.2, 0.6), Vector3(1.55, 1.3, 1.5), 0.35, 7, LEAF_DARK, 1, 0.0)
			brush.lump(_at(-1.2, 4.3, -0.6), Vector3(1.65, 1.4, 1.6), 0.35, 9, LEAF_DARK, 1, 0.0)
		Kind.SHORE_PINE:
			# Bent inland, away from the sea wind.
			var bark := Color("7D6048")
			if far:
				brush.lump(_at(0, 4.6, -1.3), Vector3(2.4, 1.0, 2.6), 0.2, 3, Color("3E7D56"), 0, 0.2)
				brush.beam(Vector3.ZERO, Vector3(0, 4.4, -1.0), 0.3, 0.3, bark)
				return
			brush.beam(Vector3(0, -0.2, 0.1), Vector3(0, 2.2, -0.25), 0.36, 0.36, bark)
			brush.beam(Vector3(0, 2.1, -0.22), Vector3(0.1, 4.5, -1.3), 0.28, 0.28, bark)
			brush.beam(Vector3(0, 2.6, -0.4), Vector3(-0.9, 3.7, -1.4), 0.18, 0.18, bark)
			brush.lump(_at(0.2, 4.8, -1.5), Vector3(2.1, 0.8, 2.5), 0.35, 3, Color("44895F"), 1, 0.45)
			brush.lump(_at(-1.0, 3.8, -1.7), Vector3(1.5, 0.6, 1.8), 0.35, 5, Color("397550"), 1, 0.45)
			brush.lump(_at(0.4, 5.5, -2.0), Vector3(1.2, 0.6, 1.5), 0.35, 6, Color("52976A"), 1, 0.45)
		Kind.SHRUB:
			brush.lump(_at(0, 0.45, 0), Vector3(0.85, 0.65, 0.8), 0.4, 2, Color("4F8F31"), 1, 0.4)
			brush.lump(_at(0.6, 0.3, 0.35), Vector3(0.55, 0.45, 0.55), 0.4, 5, Color("679F38"), 0, 0.4)
		Kind.SAGE:
			for i in 7:
				brush.cone(_at(0, 0, 0, Vector3(0.75 if i else 0.0, i * TAU / 6.0, 0)), 0.09, 0.2, 0.62, 4, Color("7E9A6E"), Color("A3B585"))
		Kind.CACTUS:
			var green := Color("4E8F4B")
			brush.cone(_at(0, -0.1, 0), 0.27, 0.25, 3.5, 8, green)
			brush.cone(_at(0, 3.4, 0), 0.25, 0.1, 0.22, 8, green)
			for arm: Array in [[1.0, 1.35, 1.15], [-1.0, 1.85, 0.85]]:
				brush.beam(Vector3(0, arm[1], 0), Vector3(arm[0] * 0.78, arm[1], 0), 0.3, 0.3, green.darkened(0.08))
				brush.cone(_at(arm[0] * 0.78, arm[1] - 0.15, 0), 0.19, 0.17, arm[2] + 0.15, 7, green)
				brush.cone(_at(arm[0] * 0.78, arm[1] + arm[2], 0), 0.17, 0.06, 0.16, 7, green)
		Kind.BOULDER:
			brush.lump(_at(0, 0.25, 0), Vector3(1.1, 0.95, 1.0), 0.55, 12, Color("8B9099"), 1, 0.3)
		Kind.RED_ROCK:
			# Worn into slabs, like the cliffs it fell from.
			brush.lump(_at(0, 0.15, 0), Vector3(1.25, 0.65, 1.1), 0.45, 21, Color("B5472B"), 1, 0.3)
			brush.lump(_at(0.12, 0.62, -0.05), Vector3(0.95, 0.5, 0.85), 0.45, 22, Color("D57440"), 1, 0.35)
		Kind.SHORE_ROCK:
			brush.lump(_at(0, 0.2, 0), Vector3(1.2, 0.8, 1.05), 0.5, 31, Color("948A78"), 1, 0.3)
		Kind.SCREE:
			brush.lump(_at(0, 0.2, 0), Vector3(1.1, 0.7, 0.9), 0.5, 41, Color.WHITE, 0, 0.3)
		Kind.DRIFTWOOD:
			var pale := Color("C9B898")
			brush.beam(Vector3(-1.6, 0.12, 0), Vector3(1.4, 0.3, 0.2), 0.28, 0.28, pale)
			brush.beam(Vector3(0.5, 0.25, 0.1), Vector3(1.3, 0.85, -0.5), 0.14, 0.14, pale.darkened(0.08))
			brush.beam(Vector3(-0.6, 0.2, 0.05), Vector3(-1.1, 0.5, 0.7), 0.12, 0.12, pale.darkened(0.08))
		Kind.GRASS, Kind.DRY_GRASS:
			var low := Color("4F8A30") if kind == Kind.GRASS else Color("B98E45")
			var high := Color("8FC04A") if kind == Kind.GRASS else Color("E0BE6C")
			for i in 7:
				var out := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 7.0)
				var side := out.cross(Vector3.UP) * 0.085
				var foot := out * 0.1
				var tip := out * (0.2 + 0.06 * (i % 3)) + Vector3(0, 0.3 + 0.1 * (i % 2), 0)
				brush.tri(foot - side, tip, foot + side, low.lerp(high, 0.35 + 0.3 * (i % 2)))
				brush.tri(foot + side, tip, foot - side, low.lerp(high, 0.35 + 0.3 * (i % 2)))
