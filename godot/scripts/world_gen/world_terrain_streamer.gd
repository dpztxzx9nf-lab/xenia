class_name WorldTerrainStreamer
extends Node3D
## Streams the open world around one or more moving targets.
##
## Near a target the ground is 96 m chunks, finest closest in, with roads, roadside things,
## the river, wilderness and collision. Beyond them a coarse ring of the same ground, with
## holes exactly where chunks stand, carries on to the horizon landmarks.
##
## The work is done on worker threads and handed over a little each frame. On a headless
## server only the solid parts are built: no meshes, materials or lights.

signal chunk_ready(chunk: Vector2i)
signal chunk_removed(chunk: Vector2i)

const CHUNK := WorldField.CHUNK
const CELLS: Array[float] = [3.0, 6.0, 12.0]  # Ground detail by tier. 0 is also solid.
const STEEP := 0.84  # The y of a normal below which ground is drawn as facets.
const FAR_CHUNKS := 4  # Chunks along the side of a far tile.
const FAR_CELL := 24.0
const FAR_TIER := 9
const WATER := Color("2AA3B8", 0.8)
const RIVER := Color("3BAEC4", 0.86)

## How many chunks away the ground is drawn in detail.
@export_range(1, 40) var view_radius := 5
## How many chunks away the ground is finest and solid.
@export_range(0, 4) var collision_radius := 2
## How many chunks away the ground has middling detail, before the coarsest.
@export_range(1, 40) var middle_radius := 4
@export var far_distance := 2700.0
## How long a frame may spend placing finished chunks, in microseconds.
@export var handover_usec := 2500
## Build only what can be bumped into. Set by itself on a headless server.
@export var headless_collision_only := false
## Draw even when the display is headless, for QA.
@export var force_visuals := false
@export var show_water := true
@export var show_landmarks := true

var field: WorldField
var roads: WorldRoadSplines
var wilderness: WorldWilderness
var targets: Array[Node3D] = []


class Piece:
	var tier := 0
	var node: Node3D


var _chunks: Dictionary[Vector2i, Piece] = {}
var _tiles: Dictionary[Vector2i, Dictionary] = {}  # Far tiles: {"node", "arrays", "holes"}.
var _wanted: Dictionary[Vector2i, int] = {}
var _wanted_tiles: Dictionary[Vector2i, bool] = {}
var _queue: Array[Vector3i] = []  # x, z and tier, nearest first.
var _working: Dictionary[Vector3i, int] = {}  # The same -> task.
var _done: Array[Dictionary] = []
var _lock := Mutex.new()
var _centers: Array[Vector2i] = []
var _dirty := true
var _stale_tiles: Dictionary[Vector2i, bool] = {}
var _ground_paint: StandardMaterial3D
var _river_paint: StandardMaterial3D
var _water: MeshInstance3D
var _landmarks: Node3D


## Call before adding to the tree, or right after. Without a wilderness the land stays bare.
func setup(world: WorldField, growth: WorldWilderness = null) -> void:
	field = world
	roads = world.get_roads()
	wilderness = growth


func set_target(target: Node3D) -> void:
	targets.assign([target])
	_dirty = true


## A server keeps the ground solid around every player.
func add_target(target: Node3D) -> void:
	if target not in targets:
		targets.append(target)
		_dirty = true


func remove_target(target: Node3D) -> void:
	targets.erase(target)
	_dirty = true


func _ready() -> void:
	if DisplayServer.get_name() == "headless" and not force_visuals:
		headless_collision_only = true
	if not field:
		setup(WorldField.create_default(), WorldWilderness.new())
	if headless_collision_only:
		return
	_ground_paint = WorldMeshBrush.paint()
	_river_paint = _water_paint(RIVER)
	if show_water:
		_add_water()
	if show_landmarks:
		_add_landmarks()


func _exit_tree() -> void:
	# Workers hold on to the field, so let them finish before anything goes away.
	for task: int in _working.values():
		WorkerThreadPool.wait_for_task_completion(task)
	_working.clear()
	_done.clear()
	_dirty = true


func _process(_delta: float) -> void:
	if not field:
		return
	_look_around()
	_collect(handover_usec)
	_hand_out()


# What should be there

func _look_around() -> void:
	targets = targets.filter(func(each: Variant) -> bool: return is_instance_valid(each))
	var centers: Array[Vector2i] = []
	for target in targets:
		var at := to_local(target.global_position) if target.is_inside_tree() else target.position
		var center := WorldField.chunk_of(at.x, at.z)
		if center not in centers:
			centers.append(center)
	if centers == _centers and not _dirty:
		return
	_centers = centers
	_dirty = false
	_plan()


## The tier for a chunk this many chunks away, or -1 for none.
func _tier(ring: int) -> int:
	if ring <= collision_radius:
		return 0
	if headless_collision_only or ring > view_radius:
		return -1
	return 1 if ring <= middle_radius else 2


func _plan() -> void:
	_wanted.clear()
	_wanted_tiles.clear()
	var reach := collision_radius if headless_collision_only else maxi(view_radius, collision_radius)
	var gaps: Dictionary[Vector2i, int] = {}
	for center in _centers:
		for dz in range(-reach - 1, reach + 2):
			for dx in range(-reach - 1, reach + 2):
				var chunk := center + Vector2i(dx, dz)
				var ring := maxi(absi(dx), absi(dz))
				if ring < gaps.get(chunk, 1000):
					gaps[chunk] = ring
	for chunk in gaps:
		var tier := _tier(gaps[chunk])
		if _chunks.has(chunk):
			# Keep better ground for one more ring, so pacing along a border rebuilds nothing.
			var was := _chunks[chunk].tier
			if (tier < 0 or was < tier) and _tier(gaps[chunk] - 1) == was:
				tier = was
		if tier >= 0:
			_wanted[chunk] = tier
	for chunk: Vector2i in _chunks.keys():
		if not _wanted.has(chunk):
			_drop(chunk)
	if not headless_collision_only:
		_plan_tiles()
	_queue.clear()
	for chunk in _wanted:
		if not _chunks.has(chunk) or _chunks[chunk].tier != _wanted[chunk]:
			_queue.append(Vector3i(chunk.x, chunk.y, _wanted[chunk]))
	_queue.sort_custom(func(a: Vector3i, b: Vector3i) -> bool:
		var first: int = gaps[Vector2i(a.x, a.y)]
		var second: int = gaps[Vector2i(b.x, b.y)]
		return first < second or (first == second and a < b))
	for tile in _wanted_tiles:
		if not _tiles.has(tile):
			_queue.append(Vector3i(tile.x, tile.y, FAR_TIER))


func _plan_tiles() -> void:
	const SIDE := CHUNK * FAR_CHUNKS
	var reach := ceili(far_distance / SIDE)
	for center in _centers:
		var middle := Vector2i(floori(float(center.x) / FAR_CHUNKS), floori(float(center.y) / FAR_CHUNKS))
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				if Vector2(dx, dz).length() * SIDE <= far_distance:
					_wanted_tiles[middle + Vector2i(dx, dz)] = true
	for tile: Vector2i in _tiles.keys():
		if not _wanted_tiles.has(tile):
			_tiles[tile]["node"].queue_free()
			_tiles.erase(tile)


## Nothing left to build around the targets.
func is_settled() -> bool:
	_look_around()
	return not _dirty and _queue.is_empty() and _working.is_empty() and _done.is_empty()


func loaded_chunks() -> Array[Vector2i]:
	return _chunks.keys()


## Whether the ground under a spot can be stood on yet.
func is_solid_at(x: float, z: float) -> bool:
	var chunk := WorldField.chunk_of(x, z)
	return _chunks.has(chunk) and _chunks[chunk].tier == 0


## Build the solid ground at a spot right now, for spawning or teleporting somewhere new.
## A target should be there by the next frame, or it is taken away again.
func load_now(x: float, z: float) -> void:
	var chunk := WorldField.chunk_of(x, z)
	if not is_solid_at(x, z):
		_place_chunk(_make_chunk(chunk, 0))
		_dirty = true


# Work

func _hand_out() -> void:
	var most := maxi(2, OS.get_processor_count() - 2)
	while _working.size() < most and not _queue.is_empty():
		var job: Vector3i = _queue.pop_front()
		if not _working.has(job):
			_working[job] = WorkerThreadPool.add_task(_work.bind(job), false, "World chunk")


## On a worker thread.
func _work(job: Vector3i) -> void:
	var at := Vector2i(job.x, job.y)
	var made := _make_tile(at) if job.z == FAR_TIER else _make_chunk(at, job.z)
	made["job"] = job
	_lock.lock()
	_done.append(made)
	_lock.unlock()


func _collect(budget: int) -> void:
	var until := Time.get_ticks_usec() + budget
	while true:
		_lock.lock()
		var made: Dictionary = {} if _done.is_empty() else _done.pop_front()
		_lock.unlock()
		if made.is_empty():
			break
		var job: Vector3i = made["job"]
		WorkerThreadPool.wait_for_task_completion(_working[job])
		_working.erase(job)
		var at := Vector2i(job.x, job.y)
		if job.z == FAR_TIER:
			if _wanted_tiles.has(at) and not _tiles.has(at):
				_place_tile(made)
		elif _wanted.get(at, -1) == job.z and not (_chunks.has(at) and _chunks[at].tier == job.z):
			_place_chunk(made)
		if Time.get_ticks_usec() > until:
			break
	for tile in _stale_tiles:
		if _tiles.has(tile):
			_cut_tile(tile)
	_stale_tiles.clear()


## Everything about a chunk as plain data. Safe on any thread.
func _make_chunk(chunk: Vector2i, tier: int) -> Dictionary:
	var visual := not headless_collision_only
	var made := {"chunk": chunk, "tier": tier}
	made.merge(_make_ground(Vector2(chunk) * CHUNK, CHUNK, CELLS[tier], tier == 0, visual, tier == 2))
	if roads:
		made["roads"] = roads.build_chunk(chunk, field, visual, tier < 2)
	if visual:
		made["river"] = _make_river(chunk)
	if wilderness and (visual or tier == 0):
		made["wild"] = wilderness.plan_chunk(chunk, field, roads, tier, tier == 0, visual)
	return made


func _make_tile(tile: Vector2i) -> Dictionary:
	var made := _make_ground(Vector2(tile) * CHUNK * FAR_CHUNKS, CHUNK * FAR_CHUNKS, FAR_CELL, false, true, true)
	made["tile"] = tile
	return made


## A square of ground: "arrays" for its mesh and "heights" for its collision.
func _make_ground(origin: Vector2, side: float, cell: float, solid: bool, visual: bool, far: bool) -> Dictionary:
	var count := roundi(side / cell) + 1
	# With a margin of one, so that normals match across a border.
	var wide := count + 2
	var margin := 1 if visual else 0
	var heights := PackedFloat32Array()
	heights.resize(wide * wide)
	for j in range(1 - margin, count + 1 + margin):
		for i in range(1 - margin, count + 1 + margin):
			heights[j * wide + i] = field.height_at(origin.x + (i - 1) * cell, origin.y + (j - 1) * cell)
	var made := {}
	if solid:
		var ground := PackedFloat32Array()
		for j in range(1, count + 1):
			ground.append_array(heights.slice(j * wide + 1, j * wide + 1 + count))
		made["heights"] = ground
	if not visual:
		return made
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for j in range(1, count + 1):
		for i in range(1, count + 1):
			var here := j * wide + i
			var x := origin.x + (i - 1) * cell
			var z := origin.y + (j - 1) * cell
			var y := heights[here]
			var normal := Vector3(heights[here - 1] - heights[here + 1], cell * 2.0, heights[here - wide] - heights[here + wide]).normalized()
			colors.append(WorldGroundPaint.color_at(field, roads, x, z, y, normal.y, far))
			normals.append(normal)
			# The drawn ground ducks under a road, which has its own surface.
			if roads and cell < FAR_CELL and roads.edge_gap(x, z) < cell * 0.75 - 2.5:
				y -= 0.1 + cell * 0.07
			vertices.append(Vector3((i - 1) * cell, y, (j - 1) * cell))
	var indices := _grid_indices(count, Callable())
	if cell < CELLS[2]:
		indices = _facet(indices, vertices, normals, colors, origin, far)
	# A skirt round the edge hides the cracks between two levels of detail.
	var rim := PackedInt32Array()
	for i in count - 1:
		rim.append(i)
	for j in count - 1:
		rim.append(j * count + count - 1)
	for i in count - 1:
		rim.append(count * count - 1 - i)
	for j in count - 1:
		rim.append((count - 1 - j) * count)
	var first := vertices.size()
	for at in rim:
		vertices.append(vertices[at] - Vector3(0, 0.6 + cell * 0.7, 0))
		normals.append(normals[at])
		colors.append(colors[at])
	var skirt := PackedInt32Array()
	for i in rim.size():
		var next := (i + 1) % rim.size()
		skirt.append_array([rim[i], first + next, first + i, rim[i], rim[next], first + next])
	indices.append_array(skirt)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	made["arrays"] = arrays
	made["skirt"] = skirt
	return made


## Give every steep cell its own corners, one normal and one colour, so that cliffs are
## crisp facets while meadows stay smooth. Returns the indices to draw.
func _facet(indices: PackedInt32Array, vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, origin: Vector2, far: bool) -> PackedInt32Array:
	var out := PackedInt32Array()
	for t in range(0, indices.size(), 6):
		var corners: Array[Vector3] = []
		for k in 6:
			corners.append(vertices[indices[t + k]])
		var normal := ((corners[2] - corners[0]).cross(corners[1] - corners[0]) + (corners[5] - corners[3]).cross(corners[4] - corners[3])).normalized()
		if normal.y > STEEP:
			out.append_array(indices.slice(t, t + 6))
			continue
		var middle := (corners[1] + corners[2]) * 0.5
		if field.weights_at(origin.x + middle.x, origin.y + middle.z).z > 0.5:
			_strata(indices, t, vertices, normals, colors, out)
			continue
		var color := WorldGroundPaint.color_at(field, roads, origin.x + middle.x, origin.y + middle.z, middle.y, normal.y, far)
		for corner in corners:
			out.append(vertices.size())
			vertices.append(corner)
			normals.append(normal)
			colors.append(color)
	return out


## Slice the two triangles of a red cliff cell where one layer of rock meets the next, so the
## layers run dead level round every mesa.
func _strata(indices: PackedInt32Array, from: int, vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, out: PackedInt32Array) -> void:
	for t: int in [from, from + 3]:
		var corners := PackedVector3Array()
		var facing := PackedVector3Array()
		for k in 3:
			corners.append(vertices[indices[t + k]])
			facing.append(normals[indices[t + k]])
		var low := WorldGroundPaint.layer_at(minf(corners[0].y, minf(corners[1].y, corners[2].y)))
		var high := WorldGroundPaint.layer_at(maxf(corners[0].y, maxf(corners[1].y, corners[2].y)))
		for layer in range(low, high + 1):
			var part := [corners, facing]
			if layer > low:
				part = _clip(part[0], part[1], WorldGroundPaint.layer_floor(layer), 1.0)
			if layer < high:
				part = _clip(part[0], part[1], WorldGroundPaint.layer_floor(layer + 1), -1.0)
			var spots: PackedVector3Array = part[0]
			var color := WorldGroundPaint.RED_BANDS[posmod(layer, WorldGroundPaint.RED_BANDS.size())]
			var first := vertices.size()
			for k in spots.size():
				vertices.append(spots[k])
				normals.append(part[1][k])
				colors.append(color)
			for k in range(1, spots.size() - 1):
				out.append_array([first, first + k, first + k + 1])


## The part of a polygon above (side 1) or below (side -1) a height.
static func _clip(spots: PackedVector3Array, facing: PackedVector3Array, level: float, side: float) -> Array:
	var kept := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in spots.size():
		var j := (i + 1) % spots.size()
		var here := (spots[i].y - level) * side
		var there := (spots[j].y - level) * side
		if here >= 0.0:
			kept.append(spots[i])
			normals.append(facing[i])
		if here * there < 0.0:
			var part := here / (here - there)
			kept.append(spots[i].lerp(spots[j], part))
			normals.append(facing[i].lerp(facing[j], part).normalized())
	return [kept, normals]


## Two triangles per cell, split the same way as a HeightMapShape3D. `hole` can leave cells out.
static func _grid_indices(count: int, hole: Callable) -> PackedInt32Array:
	var indices := PackedInt32Array()
	for j in count - 1:
		for i in count - 1:
			if hole.is_valid() and hole.call(i, j):
				continue
			var a := j * count + i
			indices.append_array([a, a + 1, a + count, a + count, a + 1, a + count + 1])
	return indices


## The stretch of river whose points start in this chunk, as triangles.
func _make_river(chunk: Vector2i) -> PackedVector3Array:
	var line := field.river_line()
	var faces := PackedVector3Array()
	var origin := Vector3(chunk.x, 0, chunk.y) * CHUNK
	for i in line.size() - 1:
		if WorldField.chunk_of(line[i].x, line[i].z) != chunk:
			continue
		var corners: Array[Vector3] = []
		for j: int in [i, i + 1]:
			var along := line[mini(j + 1, line.size() - 1)] - line[maxi(j - 1, 0)]
			var right := Vector3(-along.z, 0, along.x).normalized() * (WorldField.RIVER_HALF + 1.4)
			corners.append_array([line[j] - right - origin, line[j] + right - origin])
		faces.append_array([corners[0], corners[2], corners[3], corners[0], corners[3], corners[1]])
	return faces


# Placing, on the main thread

func _place_chunk(made: Dictionary) -> void:
	var chunk: Vector2i = made["chunk"]
	_drop(chunk)
	var piece := Piece.new()
	piece.tier = made["tier"]
	piece.node = Node3D.new()
	piece.node.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	piece.node.position = Vector3(chunk.x, 0, chunk.y) * CHUNK
	if made.has("arrays"):
		_add_mesh(piece.node, "Ground", made["arrays"], _ground_paint, piece.tier == 0)
	var laid: Dictionary = made.get("roads", {})
	for part: String in ["surface", "roadside"]:
		var brush: WorldMeshBrush = laid.get(part)
		if brush and not brush.is_empty():
			_add_mesh(piece.node, part.capitalize(), brush.to_arrays(), _ground_paint, part == "roadside" and piece.tier == 0)
	for sign_face: Dictionary in laid.get("signs", []):
		_letter(piece.node, sign_face)
	var river: PackedVector3Array = made.get("river", PackedVector3Array())
	if not river.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = river
		var up := PackedVector3Array()
		up.resize(river.size())
		up.fill(Vector3.UP)
		arrays[Mesh.ARRAY_NORMAL] = up
		_add_mesh(piece.node, "River", arrays, _river_paint, false)
	if made.has("wild") and not headless_collision_only:
		wilderness.add_chunk(piece.node, made["wild"])
	if made.has("heights"):
		_add_body(piece.node, made)
	add_child(piece.node)
	_chunks[chunk] = piece
	_mark_tile(chunk)
	chunk_ready.emit(chunk)


func _drop(chunk: Vector2i) -> void:
	if not _chunks.has(chunk):
		return
	# Out of the tree at once, so old and new ground are never both solid.
	remove_child(_chunks[chunk].node)
	_chunks[chunk].node.queue_free()
	_chunks.erase(chunk)
	_mark_tile(chunk)
	chunk_removed.emit(chunk)


static func _add_mesh(parent: Node3D, title: String, arrays: Array, material: Material, shadow: bool) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _add_body(parent: Node3D, made: Dictionary) -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	var ground := HeightMapShape3D.new()
	var heights: PackedFloat32Array = made["heights"]
	var cell := CELLS[0]
	var count := roundi(CHUNK / cell) + 1
	# The shape's cells are 1 m, so it is scaled up evenly and its heights scaled down.
	for i in heights.size():
		heights[i] /= cell
	ground.map_width = count
	ground.map_depth = count
	ground.map_data = heights
	var holder := CollisionShape3D.new()
	holder.name = "Ground"
	holder.shape = ground
	holder.scale = Vector3.ONE * cell
	holder.position = Vector3(CHUNK * 0.5, 0, CHUNK * 0.5)
	body.add_child(holder)
	for solid: Array in made.get("roads", {}).get("solids", []):
		var box := BoxShape3D.new()
		box.size = solid[1]
		var owner_id := body.create_shape_owner(body)
		body.shape_owner_add_shape(owner_id, box)
		body.shape_owner_set_transform(owner_id, solid[0])
	if made.has("wild"):
		WorldWilderness.add_solids(body, made["wild"])
	parent.add_child(body)


static func _letter(parent: Node3D, face: Dictionary) -> void:
	var size: float = face["scale"]
	var note: String = face["note"]
	for text: Array in [[face["title"], 0.26 if note else 0.0, 0.52], [note, -0.42, 0.4]]:
		if not text[0]:
			continue
		var label := Label3D.new()
		label.text = text[0]
		label.font_size = 96
		label.outline_size = 0
		# Long names are set smaller to stay on the board.
		var tall: float = minf(text[2] * size, face["wide"] * 0.92 / (String(text[0]).length() * 0.62))
		label.pixel_size = tall / 70.0
		label.modulate = Color("FBF7EA")
		label.shaded = false
		label.double_sided = false
		label.visibility_range_end = 260.0
		label.transform = face["place"]
		label.position += face["place"].basis.y * text[1] * size
		parent.add_child(label)


# Far ground

func _mark_tile(chunk: Vector2i) -> void:
	if not headless_collision_only:
		_stale_tiles[Vector2i(floori(float(chunk.x) / FAR_CHUNKS), floori(float(chunk.y) / FAR_CHUNKS))] = true


func _place_tile(made: Dictionary) -> void:
	var tile: Vector2i = made["tile"]
	var node := MeshInstance3D.new()
	node.name = "Far_%d_%d" % [tile.x, tile.y]
	node.position = Vector3(tile.x, 0, tile.y) * CHUNK * FAR_CHUNKS
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_tiles[tile] = {"node": node, "arrays": made["arrays"], "skirt": made["skirt"], "holes": -1}
	_cut_tile(tile)


## Leave out the parts of a far tile where a chunk stands.
func _cut_tile(tile: Vector2i) -> void:
	var info := _tiles[tile]
	var holes := 0
	for dz in FAR_CHUNKS:
		for dx in FAR_CHUNKS:
			if _chunks.has(tile * FAR_CHUNKS + Vector2i(dx, dz)):
				holes |= 1 << (dz * FAR_CHUNKS + dx)
	if holes == info["holes"]:
		return
	info["holes"] = holes
	var node: MeshInstance3D = info["node"]
	if holes == (1 << (FAR_CHUNKS * FAR_CHUNKS)) - 1:
		node.mesh = null
		return
	const PER := int(CHUNK / FAR_CELL)
	var arrays: Array = info["arrays"].duplicate()
	var indices := _grid_indices(PER * FAR_CHUNKS + 1, func(i: int, j: int) -> bool:
		return holes & (1 << (j / PER * FAR_CHUNKS + i / PER)) != 0)
	if holes == 0:
		indices.append_array(info["skirt"])
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _ground_paint)
	node.mesh = mesh


# Sea and horizon

static func _water_paint(color: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.roughness = 0.25
	paint.metallic_specular = 0.35
	return paint


func _add_water() -> void:
	var sheet := PlaneMesh.new()
	# The land is above the sea everywhere north of the coast, so one still sheet is enough.
	sheet.size = Vector2(16000, 8000)
	sheet.material = _water_paint(WATER)
	_water = MeshInstance3D.new()
	_water.name = "Sea"
	_water.mesh = sheet
	_water.position = Vector3(0, WorldField.SEA_LEVEL, 700.0 + sheet.size.y * 0.5)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)


func _add_landmarks() -> void:
	_landmarks = Node3D.new()
	_landmarks.name = "Landmarks"
	add_child(_landmarks)
	for landmark in WorldHorizon.build(field):
		var node := MeshInstance3D.new()
		node.name = landmark["name"]
		node.mesh = landmark["mesh"]
		node.mesh.surface_set_material(0, _ground_paint)
		node.transform = landmark["place"]
		_landmarks.add_child(node)


## A named landmark's node, so a finished place can hide the stand-in for its own model.
func landmark(title: String) -> MeshInstance3D:
	return _landmarks.get_node_or_null(title) as MeshInstance3D if _landmarks else null
