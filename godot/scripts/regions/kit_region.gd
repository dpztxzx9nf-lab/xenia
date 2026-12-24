extends Node3D
## Places a self-contained region kit in the live zone and gives it the same questions
## Rocky Mountain Pass answers: cover, footing, streaming and walking on the footing plane.
##
## The kits already build in 96 m pieces. This adapter keeps every solid, and on a client
## it shows or hides those visual pieces around the player so a crossing never waits on
## a full rebuild. A dedicated server builds the solids and skips the looks.

const Desert := preload("res://scripts/regions/desert_airfield/desert_airfield_region.gd")
const Harbor := preload("res://scripts/regions/coastal_harbor/coastal_harbor_region.gd")
const TILE := 96.0

var spec: Dictionary = {}
var details: Dictionary = {}
var kit: Node3D
var line: Array[Vector3] = []
var grounds: Array[StaticBody3D] = []
var drawn := true
var TRAIL: Array[Vector2] = []

var _zone: Node3D
var _origin := Vector3.ZERO
var _chunks: Dictionary = {}
var _jobs: Array[Callable] = []
var _shown: Dictionary = {}


func build(zone: Node3D, region: Dictionary, visuals := true) -> void:
	_zone = zone
	spec = region
	drawn = visuals
	_origin = region["origin"]
	if String(region.get("kit", "")) == "harbor":
		details = Harbor.build_region(self, _origin, {"visuals": visuals, "bounds": true})
		kit = details["root"]
		_open_join("Bounds_north")
	else:
		details = Desert.build_region_with(self, _origin, visuals)
		kit = details["node"]
	_collect_grounds()
	_survey_line()
	_seam()
	_index_chunks()
	if drawn:
		_set_all_visible(false)


func covers(x: float, z: float) -> bool:
	var area: Rect2 = spec["bounds"]
	return area.has_point(Vector2(x, z))


func on_deck(spot: Vector2) -> bool:
	var local := _local(spot)
	if spec.get("kit") == "harbor":
		return kit.on_deck(local)
	return kit.land.on_deck(local)


func height_at(x: float, z: float) -> float:
	var local := _local(Vector2(x, z))
	return kit.height_at(local.x, local.y)


func ground_plane(x: float, z: float) -> Plane:
	var local := _local(Vector2(x, z))
	if spec.get("kit") == "harbor":
		return _shift_plane(kit.ground_plane(local.x, local.y))
	var here := height_at(x, z)
	var dx := height_at(x + 1.2, z) - height_at(x - 1.2, z)
	var dz := height_at(x, z + 1.2) - height_at(x, z - 1.2)
	var normal := Vector3(-dx / 2.4, 1.0, -dz / 2.4).normalized()
	return Plane(normal, Vector3(x, here, z))


func footing(spot: Vector3) -> Plane:
	return ground_plane(spot.x, spot.z)


func walk_on_footing(body: PhysicsBody3D) -> void:
	for ground in grounds:
		body.add_collision_exception_with(ground)


func stream(eyes: Array[Vector2], wheels: Array[Vector2]) -> void:
	if not drawn:
		return
	for key: Vector2i in _chunks:
		var middle: Vector2 = _chunks[key]["middle"]
		var bring := false
		var keep := false
		for spot in eyes:
			var gap := spot.distance_to(middle)
			bring = bring or gap < spec["load_radius"]
			keep = keep or gap < spec["unload_radius"]
		for spot in wheels:
			var gap := spot.distance_to(middle)
			bring = bring or gap < spec["buggy_radius"]
			keep = keep or gap < spec["buggy_radius"] + TILE * 0.5
		var want: bool = bring or (bool(_shown.get(key, false)) and keep)
		if want != _shown.get(key, false):
			_jobs.append(_show_chunk.bind(key, want))


func load_all() -> void:
	for key: Vector2i in _chunks:
		_show_chunk(key, true)
	_jobs.clear()


func work() -> bool:
	while not _jobs.is_empty():
		var job: Callable = _jobs.pop_front()
		if job.is_valid():
			job.call()
			return true
	return false


func loaded() -> Array:
	return _chunks.keys().filter(func(key: Vector2i) -> bool: return _shown.get(key, false))


func chunk_count() -> int:
	return _chunks.size()


func _local(spot: Vector2) -> Vector2:
	return Vector2(spot.x - _origin.x, spot.y - _origin.z)


func _shift_plane(plane: Plane) -> Plane:
	return Plane(plane.normal, plane.d + plane.normal.dot(_origin))


func _open_join(named: String) -> void:
	var wall := kit.get_node_or_null(named)
	if wall:
		wall.queue_free()


func _collect_grounds() -> void:
	grounds.clear()
	for body: StaticBody3D in kit.find_children("*", "StaticBody3D", true, false):
		var named := String(body.name)
		if named in ["DesertSoil", "PavedEarth"] or named.begins_with("Solid_grass") or named.begins_with("Solid_dirt") or named.begins_with("Solid_metal") or named.begins_with("Solid_wood"):
			grounds.append(body)
		for group in body.get_groups():
			if String(group).begins_with("step_") and body not in grounds:
				grounds.append(body)


func _survey_line() -> void:
	line.clear()
	var roads: Array = details.get("roads", [])
	if roads.is_empty():
		return
	var highway: Dictionary = roads[0]
	for point: Vector3 in highway["points"]:
		line.append(point)


func _index_chunks() -> void:
	_chunks.clear()
	_shown.clear()
	if not drawn:
		return
	var visuals: Array[Node] = []
	visuals.append_array(kit.find_children("*", "MeshInstance3D", true, false))
	visuals.append_array(kit.find_children("*", "MultiMeshInstance3D", true, false))
	visuals.append_array(kit.find_children("*", "GPUParticles3D", true, false))
	visuals.append_array(kit.find_children("*", "CPUParticles3D", true, false))
	visuals.append_array(kit.find_children("*", "OmniLight3D", true, false))
	visuals.append_array(kit.find_children("*", "SpotLight3D", true, false))
	for node: Node in visuals:
		var at := _flat_of(node as Node3D)
		var key := Vector2i(floori(at.x / TILE), floori(at.y / TILE))
		if not _chunks.has(key):
			_chunks[key] = {"middle": Vector2((key.x + 0.5) * TILE, (key.y + 0.5) * TILE), "nodes": []}
		_chunks[key]["nodes"].append(node)
		_shown[key] = true


func _flat_of(node: Node3D) -> Vector2:
	var local: Vector3 = _zone.to_local(node.global_position) if node.is_inside_tree() else node.position + _origin
	return Vector2(local.x, local.z)


func _set_all_visible(on: bool) -> void:
	for key: Vector2i in _chunks:
		_show_chunk(key, on)


func _show_chunk(key: Vector2i, on: bool) -> void:
	_shown[key] = on
	for node: Node in _chunks[key]["nodes"]:
		if is_instance_valid(node):
			node.visible = on


## A strip of solid ground along the joined edge, so the home zone and the kit meet
## without a hole or a step beside the highway.
func _seam() -> void:
	var join := String(spec.get("join", ""))
	if join == "":
		return
	var faces := PackedVector3Array()
	var along := 310.0 if join == "west" else 250.0
	var step := 6.0
	var t := -along
	while t < along:
		var a := _seam_pair(join, t)
		var b := _seam_pair(join, t + step)
		if a[0].is_finite() and b[0].is_finite():
			_quad(faces, a[0], a[1], b[1], b[0])
		t += step
	if faces.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "SeamGround"
	var shape := CollisionShape3D.new()
	var solid := ConcavePolygonShape3D.new()
	solid.set_faces(faces)
	shape.shape = solid
	body.add_child(shape)
	add_child(body)
	grounds.append(body)
	if drawn:
		var mesh := ArrayMesh.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = faces
		var normals := PackedVector3Array()
		normals.resize(faces.size())
		normals.fill(Vector3.UP)
		arrays[Mesh.ARRAY_NORMAL] = normals
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var draw := MeshInstance3D.new()
		draw.name = "SeamDraw"
		draw.mesh = mesh
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("8A6A48") if join == "west" else Color("5E6A48")
		paint.roughness = 1.0
		draw.material_override = paint
		draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)


func _seam_pair(join: String, along: float) -> Array[Vector3]:
	var inner: Vector2
	var outer: Vector2
	if join == "west":
		inner = Vector2(spec["bounds"].position.x - 18.0, along)
		outer = Vector2(spec["bounds"].position.x + 8.0, along)
		if absf(along) < 8.0:
			return [Vector3(NAN, NAN, NAN), Vector3(NAN, NAN, NAN)]
	else:
		inner = Vector2(-50.0 + along, spec["bounds"].position.y - 18.0)
		outer = Vector2(-50.0 + along, spec["bounds"].position.y + 8.0)
		if absf(along) < 8.0:
			return [Vector3(NAN, NAN, NAN), Vector3(NAN, NAN, NAN)]
	var y0: float = _zone.soil_height(inner, 40.0)
	var y1: float = height_at(outer.x, outer.y) if covers(outer.x, outer.y) else y0
	if not is_finite(y0) or not is_finite(y1):
		return [Vector3(NAN, NAN, NAN), Vector3(NAN, NAN, NAN)]
	return [Vector3(inner.x, y0, inner.y), Vector3(outer.x, y1, outer.y)]


func _quad(faces: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array([a, b, c, a, c, d])
