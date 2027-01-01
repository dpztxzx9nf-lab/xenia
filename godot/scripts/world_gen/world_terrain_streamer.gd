class_name WorldTerrainStreamer
extends Node3D
## Streams the WorldField around the players as four nested rings of real terrain:
##   Ring 0  96 m tiles, 3 m cells: exact collision, all plants and roadside things
##   Ring 1  384 m tiles, 12 m cells, to 1.3-3 km
##   Ring 2  1,536 m tiles, 32 m cells, to 3.7-7 km
##   Ring 3  3,072 m tiles, 64 m cells, to 9-12 km
## A tile is only replaced once everything that covers its ground is ready, and skirts
## close the seams between rings, so there is never a hole.
##
## A dedicated server calls setup() with collision_only: it then keeps just the solid
## tiles around each focus and makes no mesh, material or MultiMesh at all.
##
## This node must stay at the scene's origin; WorldOrigin decides where its tiles sit.

## Collision was added or taken away. Spawns can wait for this.
signal ground_ready(tile: Vector2i)

## A tile splits into the next ring when the focus is closer than this.
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const SPLIT: Array[float] = [0.0, 200.0, 1300.0, 3700.0]
const VIEW := 9200.0
const SOLID_REACH := 150.0
## Solid tiles stay this much longer, so walking a border does not rebuild them.
const SOLID_KEEP := 60.0
const RETHINK := 24.0
const BUDGET_USEC := 1200
## A slope less than this is never steep enough to throw a shadow, however low the sun stands: see
## LOWEST_LIGHT in world_atmosphere.gd. Along a diagonal the ground may be steeper than either way.
const SHADES_FROM := 0.09
const SIGHT := 10000.0

var field: WorldField
var origin: WorldOrigin
var collision_only := false
## The physics layers of the solid tiles. Set it before setup().
var solid_layers := 1

var _tiles: Dictionary[Vector3i, Node3D] = {}
var _bounds: Dictionary[Vector3i, Vector2] = {}
var _wanted: Dictionary[Vector3i, bool] = {}
var _split: Dictionary[Vector3i, bool] = {}
var _solids: Dictionary[Vector2i, StaticBody3D] = {}
var _solid_wanted: Dictionary[Vector2i, bool] = {}
var _queue: Array[Dictionary] = []
var _jobs: Dictionary[Vector4i, Dictionary] = {}
## Squares of land where nothing grows, such as the yard of a base: owner -> [x, z, half, yaw].
var _bare: Dictionary[int, Array] = {}
var _overgrown: Dictionary[Vector3i, bool] = {}  # Tiles to draw again because _bare has changed.
var _view_x := INF
var _view_z := INF
var _solid_from: Array[Vector2] = []
var _land_paint: ShaderMaterial
var _road_paint: ShaderMaterial
var _water_paint: ShaderMaterial
var _thread: StandardMaterial3D
var _close: ClosePlants  # Null where nothing is drawn.


func setup(world: WorldField, floating: WorldOrigin, solids_only := false) -> void:
	field = world
	origin = floating
	collision_only = solids_only or DisplayServer.get_name() == "headless"
	origin.recentered.connect(_on_recentered)
	if collision_only:
		return
	WorldShapes.warm_up()
	_land_paint = ShaderMaterial.new()
	_land_paint.shader = load("res://scripts/world_gen/world_ground.gdshader")
	_land_paint.set_shader_parameter("snowline", WorldField.SNOWLINE)
	_road_paint = ShaderMaterial.new()
	_road_paint.shader = load("res://scripts/world_gen/world_road.gdshader")
	_road_paint.set_shader_parameter("snowline", WorldField.SNOWLINE)
	Surface.dress(_road_paint)
	_water_paint = ShaderMaterial.new()
	_water_paint.shader = load("res://scripts/world_gen/world_water.gdshader")
	_close = ClosePlants.new()
	_close.setup(self, origin)


## What every road is painted with, or null where nothing is drawn.
func road_paint() -> ShaderMaterial:
	return _road_paint


## What changes with the daylight, or nothing where nothing is drawn. See WorldAtmosphere.add_daylit().
func daylit_paints() -> Array[ShaderMaterial]:
	var paints: Array[ShaderMaterial] = []
	if not collision_only:
		paints.assign([_land_paint, _water_paint, WorldShapes.foliage(), WorldShapes.close_foliage()])
	return paints


## Look from this world place. Cheap to call every frame.
func set_view(x: float, z: float) -> void:
	if collision_only:
		return
	if _close != null:
		_close.look_from(x, z)
	if absf(x - _view_x) + absf(z - _view_z) < RETHINK:
		return
	_view_x = x
	_view_z = z
	_choose()


## Let nothing grow on a square of land turned by `yaw`, or anything again without a `half`.
## Only the nearest ring shows plants well enough to matter.
func keep_bare(owner_key: int, x: float, z: float, half: float, yaw := 0.0) -> void:
	var was: Array = _bare.get(owner_key, [])
	var now: Array = [x, z, half, yaw] if half > 0.0 else []
	if collision_only or was == now:
		return
	_bare.erase(owner_key)
	if not now.is_empty():
		_bare[owner_key] = now
	for row: Array in [was, now]:
		if not row.is_empty():
			for key in _around(Vector2(row[0], row[1]), row[2] * sqrt(2.0) + WorldTile.TREE_ROOM, WorldTile.SIZE[0]):
				_overgrown[Vector3i(0, key.x, key.y)] = true
	_draw_again()
	_sort()


func _draw_again() -> void:
	for key: Vector3i in _overgrown.keys():
		if not _wanted.has(key):
			_overgrown.erase(key)  # It is made afresh whenever somebody comes near.
		elif _tiles.has(key) and not _jobs.has(Vector4i(0, key.y, key.z, 0)) and not _queue.any(func(job: Dictionary) -> bool: return not job["solid"] and job["key"] == key):
			_queue.append({"key": key, "solid": false, "order": _distance(key)})


## Keep solid ground under all of these world places: every player and vehicle.
func set_solid_focuses(spots: Array[Vector2]) -> void:
	var moved := spots.size() != _solid_from.size()
	if not moved:
		for i in spots.size():
			if spots[i].distance_squared_to(_solid_from[i]) > RETHINK * RETHINK:
				moved = true
				break
	if not moved:
		return
	_solid_from = spots.duplicate()
	_solid_wanted.clear()
	var size := WorldTile.SIZE[0]
	for spot in spots:
		for key in _around(spot, SOLID_REACH, size):
			_solid_wanted[key] = true
	for key: Vector2i in _solids.keys():
		if not _solid_wanted.has(key) and not _kept(key, size):
			_solids[key].queue_free()
			_solids.erase(key)
	_queue = _queue.filter(func(job: Dictionary) -> bool: return not job["solid"])
	for key in _solid_wanted:
		if not _solids.has(key) and not _jobs.has(Vector4i(0, key.x, key.y, 1)):
			_queue.append({"key": Vector3i(0, key.x, key.y), "solid": true, "order": -1.0})
	_sort()


func has_solid_ground(x: float, z: float) -> bool:
	var size := WorldTile.SIZE[0]
	return _solids.has(Vector2i(floori(x / size), floori(z / size)))


## Wait here until everything asked for is in place: a spawn, a long jump, a screenshot.
func flush() -> void:
	while not is_settled():
		_start(OS.get_processor_count())
		for job_key: Vector4i in _jobs.keys():
			WorkerThreadPool.wait_for_task_completion(_jobs[job_key]["task"])
			_finish(job_key)
	_settle()


## The same for the ground underfoot only, and leave the view to fill in by itself.
func flush_solids() -> void:
	while _solids_due():
		_start(OS.get_processor_count())
		for job_key: Vector4i in _jobs.keys():
			if job_key.w == 1 or WorkerThreadPool.is_task_completed(_jobs[job_key]["task"]):
				WorkerThreadPool.wait_for_task_completion(_jobs[job_key]["task"])
				_finish(job_key)
	_settle()


func _solids_due() -> bool:
	for key in _solid_wanted:
		if not _solids.has(key):
			return true
	return false


## The solid tile under a world place, or null while it is being made.
func solid_at(x: float, z: float) -> StaticBody3D:
	var size := WorldTile.SIZE[0]
	return _solids.get(Vector2i(floori(x / size), floori(z / size)))


func is_settled() -> bool:
	return _queue.is_empty() and _jobs.is_empty()


func _process(_delta: float) -> void:
	if field == null:
		return
	if not _queue.is_empty():
		_start(clampi(OS.get_processor_count() - 2, 1, 6))
	var from := Time.get_ticks_usec()
	var done := false
	for job_key: Vector4i in _jobs.keys():
		if WorkerThreadPool.is_task_completed(_jobs[job_key]["task"]):
			WorkerThreadPool.wait_for_task_completion(_jobs[job_key]["task"])
			_finish(job_key)
			done = true
			if Time.get_ticks_usec() - from > BUDGET_USEC:
				break
	if done:
		_settle()


func _exit_tree() -> void:
	for job: Dictionary in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(job["task"])
	_jobs.clear()
	_queue.clear()


# Choosing tiles

func _choose() -> void:
	_wanted.clear()
	_split.clear()
	for key in _around(Vector2(_view_x, _view_z), VIEW, WorldTile.SIZE[3]):
		_divide(Vector3i(3, key.x, key.y))
	_queue = _queue.filter(func(job: Dictionary) -> bool: return job["solid"])
	for key in _wanted:
		if not _tiles.has(key) and not _jobs.has(Vector4i(key.x, key.y, key.z, 0)):
			_queue.append({"key": key, "solid": false, "order": _distance(key)})
	_draw_again()
	_sort()
	_settle()


func _divide(key: Vector3i) -> void:
	if key.x == 0 or _distance(key) >= SPLIT[key.x]:
		_wanted[key] = true
		return
	_split[key] = true
	for child in children_of(key):
		_divide(child)


static func children_of(key: Vector3i) -> Array[Vector3i]:
	var ratio := roundi(WorldTile.SIZE[key.x] / WorldTile.SIZE[key.x - 1])
	var found: Array[Vector3i] = []
	for j in ratio:
		for i in ratio:
			found.append(Vector3i(key.x - 1, key.y * ratio + i, key.z * ratio + j))
	return found


static func parent_of(key: Vector3i) -> Vector3i:
	var ratio := WorldTile.SIZE[key.x + 1] / WorldTile.SIZE[key.x]
	return Vector3i(key.x + 1, floori(key.y / ratio), floori(key.z / ratio))


func _distance(key: Vector3i) -> float:
	var size := WorldTile.SIZE[key.x]
	return _away(_view_x, _view_z, key.y * size, key.z * size, size)


static func _away(x: float, z: float, left: float, top: float, size: float) -> float:
	var dx := maxf(maxf(left - x, x - left - size), 0.0)
	var dz := maxf(maxf(top - z, z - top - size), 0.0)
	return sqrt(dx * dx + dz * dz)


static func _around(spot: Vector2, reach: float, size: float) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for j in range(floori((spot.y - reach) / size), floori((spot.y + reach) / size) + 1):
		for i in range(floori((spot.x - reach) / size), floori((spot.x + reach) / size) + 1):
			if _away(spot.x, spot.y, i * size, j * size, size) <= reach:
				found.append(Vector2i(i, j))
	return found


func _kept(key: Vector2i, size: float) -> bool:
	for spot in _solid_from:
		if _away(spot.x, spot.y, key.x * size, key.y * size, size) <= SOLID_REACH + SOLID_KEEP:
			return true
	return false


## Nearest last, because work is taken from the end. Ground to stand on comes first.
func _sort() -> void:
	_queue.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["order"] > b["order"])


# Work

func _start(most: int) -> void:
	while _jobs.size() < most and not _queue.is_empty():
		var job: Dictionary = _queue.pop_back()
		var key: Vector3i = job["key"]
		var tile := WorldTile.new(key.x, key.y, key.z)
		job["tile"] = tile
		if key.x == 0 and not job["solid"]:
			_overgrown.erase(key)
			tile.bare = _bare.values()
		job["task"] = WorkerThreadPool.add_task(tile.measure.bind(field, job["solid"], not job["solid"]))
		_jobs[Vector4i(key.x, key.y, key.z, int(job["solid"]))] = job


func _finish(job_key: Vector4i) -> void:
	var tile: WorldTile = _jobs[job_key]["tile"]
	_jobs.erase(job_key)
	if job_key.w == 1:
		var spot := Vector2i(job_key.y, job_key.z)
		if (_solid_wanted.has(spot) or _kept(spot, tile.size)) and not _solids.has(spot):
			_solids[spot] = _make_solid(tile)
			ground_ready.emit(spot)
		return
	var key := Vector3i(job_key.x, job_key.y, job_key.z)
	if _wanted.has(key):
		var old: Node3D = _tiles.get(key)
		_tiles[key] = _make_tile(tile)
		_bounds[key] = Vector2(tile.low, tile.high)
		if key.x == 0:
			if _close != null:
				_close.know(key, tile)
		if old:
			_tiles[key].visible = old.visible
			old.queue_free()
		if _overgrown.has(key):
			_draw_again()


## Swap in tiles that are ready and drop the ones they replace, in the same frame.
func _settle() -> void:
	for key: Vector3i in _tiles.keys():
		if not _wanted.has(key) and _covered(key):
			_tiles[key].queue_free()
			_tiles.erase(key)
			_bounds.erase(key)
			if _close != null:
				_close.forget(key)
	for key in _tiles:
		if _wanted.has(key) and not _tiles[key].visible:
			_tiles[key].visible = not _under_old(key)
	if _close != null:
		_close.refresh(func(key: Vector3i) -> bool: return _tiles[key].visible)


## True when all the ground of an unwanted tile has its replacement ready.
func _covered(key: Vector3i) -> bool:
	var above := key
	while above.x < 3:
		above = parent_of(above)
		if _wanted.has(above):
			return _tiles.has(above)
	return _ready_below(key)


func _ready_below(key: Vector3i) -> bool:
	if _wanted.has(key):
		return _tiles.has(key)
	if not _split.has(key):
		return true  # out of sight now
	for child in children_of(key):
		if not _ready_below(child):
			return false
	return true


func _under_old(key: Vector3i) -> bool:
	var above := key
	while above.x < 3:
		above = parent_of(above)
		if _tiles.has(above):
			return true
	return false


# Nodes

func _place(node: Node3D, tile: WorldTile) -> void:
	node.set_meta(&"middle", PackedFloat64Array([tile.middle_x, tile.middle_z]))
	node.position = origin.to_local(tile.middle_x, 0.0, tile.middle_z)
	add_child(node)


func _on_recentered(_shift: Vector3) -> void:
	for node: Node3D in _tiles.values() + _solids.values():
		var middle: PackedFloat64Array = node.get_meta(&"middle")
		node.position = origin.to_local(middle[0], 0.0, middle[1])
		node.reset_physics_interpolation()


func _make_solid(tile: WorldTile) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Solid_%d_%d" % [tile.ix, tile.iz]
	body.collision_layer = solid_layers
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(tile.faces)
	var holder := CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	_place(body, tile)
	return body


func _make_tile(tile: WorldTile) -> Node3D:
	var node := Node3D.new()
	node.name = "Ring%d_%d_%d" % [tile.level, tile.ix, tile.iz]
	node.visible = false
	_add_mesh(node, "Land", tile.land, _land_paint, tile.level == 0 and tile.steep > SHADES_FROM)
	_add_mesh(node, "Road", tile.road, _road_paint, false)
	_add_mesh(node, "Sea", tile.water, _water_paint, false)
	_add_mesh(node, "River", tile.river, _water_paint, false)
	_add_mesh(node, "Standing", tile.standing, WorldShapes.foliage(), true, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	_add_mesh(node, "Strewn", tile.strewn, WorldShapes.foliage(), false, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	if tile.props.has(&"wires"):
		var wires := MeshInstance3D.new()
		wires.name = "Wires"
		wires.mesh = WorldRoadside.wire_mesh(tile.props[&"wires"])
		if _thread == null:
			_thread = WorldShapes.paint().duplicate()
			_thread.cull_mode = BaseMaterial3D.CULL_DISABLED
		wires.material_override = _thread
		wires.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(wires)
	_place(node, tile)
	return node


static func _add_mesh(into: Node3D, named: String, arrays: Array, paint: Material, shadow: bool, packed := 0) -> void:
	if arrays.is_empty():
		return
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, packed)
	mesh.surface_set_material(0, paint)
	var piece := MeshInstance3D.new()
	piece.name = named
	piece.mesh = mesh
	if not shadow:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	into.add_child(piece)
