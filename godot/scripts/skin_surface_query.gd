extends RefCounted
## An on-demand narrow-phase query against the same triangles used to render a
## skin. The movement capsule is not used to accept or resolve a shot.

var _surfaces: Array[Dictionary] = []
var _frame := -1


func intersect(actor: Node3D, from: Vector3, to: Vector3, group: StringName) -> Dictionary:
	# The broad phase is deliberately generous: crouching and extended arms must
	# not be rejected. No hit can be accepted at this stage.
	var local := actor.global_transform.affine_inverse()
	if AABB(Vector3(-1.6, -.70, -1.6), Vector3(3.2, 3.5, 3.2)).intersects_segment(local * from, local * to) == null:
		return {}
	if _frame != Engine.get_process_frames():
		_sample(actor, group)
	var nearest := from.distance_squared_to(to)
	var result := {}
	for surface in _surfaces:
		var part: MeshInstance3D = surface["part"]
		if not is_instance_valid(part):
			continue
		var inverse := part.global_transform.affine_inverse()
		var a := inverse * from
		var b := inverse * to
		var bounds: AABB = surface["bounds"]
		if bounds.grow(.0001).intersects_segment(a, b) == null:
			continue
		var vertices: PackedVector3Array = surface["vertices"]
		var indices: PackedInt32Array = surface["indices"]
		var count := vertices.size() if indices.is_empty() else indices.size()
		for i in range(0, count, 3):
			var j := indices[i] if not indices.is_empty() else i
			var k := indices[i+1] if not indices.is_empty() else i+1
			var l := indices[i+2] if not indices.is_empty() else i+2
			var hit: Variant = Geometry3D.segment_intersects_triangle(a, b, vertices[j], vertices[k], vertices[l])
			if hit == null:
				continue
			var point: Vector3 = part.global_transform * (hit as Vector3)
			var distance := from.distance_squared_to(point)
			if distance <= nearest:
				nearest = distance
				result = {"position": point, "surface": part.name}
	return result


func _sample(actor: Node3D, group: StringName) -> void:
	_frame = Engine.get_process_frames()
	_surfaces.clear()
	for child in actor.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh == null or not part.is_in_group(group):
			continue
		var mesh: Mesh = part.mesh
		if part.skin != null:
			mesh = part.bake_mesh_from_current_skeleton_pose()
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var arrays := mesh.surface_get_arrays(i)
			var raw: Variant = arrays[Mesh.ARRAY_INDEX]
			var indices := raw as PackedInt32Array if raw is PackedInt32Array else PackedInt32Array()
			_surfaces.append({"part": part, "bounds": mesh.get_aabb(),
				"vertices": arrays[Mesh.ARRAY_VERTEX], "indices": indices})
