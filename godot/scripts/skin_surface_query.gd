extends RefCounted
## Exact shot test against the same posed triangles that are drawn. The movement
## capsule is not used to accept or resolve a shot.
##
## Posing a whole body takes several milliseconds, so each mesh is cut once into
## small patches of neighbouring triangles. A posed vertex is a blend of what each
## of its bones does to it, so boxes carried by those bones always contain the patch,
## and only patches the shot can touch are posed. tools/qa_shot_match.gd checks that
## every answer equals posing the whole body (tools/skin_surface_reference.gd).

const PATCH_TRIANGLES := 48
const SLACK := 0.004

static var _cuts := {}  # mesh -> {"task": id, "groups": [...]}

var _parts: Array[Dictionary] = []
var _frame := -1


## Start cutting a body's meshes in the background, once for everyone who shares them.
static func prepare(actor: Node3D, group: StringName) -> void:
	for child in actor.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh != null and (group.is_empty() or part.is_in_group(group)):
			_prepare_mesh(part.mesh)


static func _prepare_mesh(mesh: Mesh) -> Dictionary:
	if not _cuts.has(mesh):
		var surfaces: Array = []
		for i in mesh.get_surface_count():
			surfaces.append(mesh.surface_get_arrays(i) if mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES else [])
		var cut := {"groups": []}
		cut["task"] = WorkerThreadPool.add_task(func() -> void:
			_cut(surfaces, cut["groups"])
			_collect.call_deferred(cut), false, "Player shot surface")
		_cuts[mesh] = cut
	return _cuts[mesh]


## The game closes: a job that nobody waited for would keep it from doing so.
static func finish() -> void:
	for cut: Dictionary in _cuts.values():
		_collect(cut)


static func _collect(cut: Dictionary) -> void:
	if cut["task"] >= 0:
		WorkerThreadPool.wait_for_task_completion(cut["task"])
		cut["task"] = -1


func intersect(actor: Node3D, from: Vector3, to: Vector3, group: StringName = &"") -> Dictionary:
	# The broad phase is deliberately generous: crouching and extended arms must
	# not be rejected. No hit can be accepted at this stage.
	var local := actor.global_transform.affine_inverse()
	if AABB(Vector3(-1.6, -.70, -1.6), Vector3(3.2, 3.5, 3.2)).intersects_segment(local * from, local * to) == null:
		return {}
	if _frame != Engine.get_process_frames():
		_follow_pose(actor, group)
	var nearest := from.distance_squared_to(to)
	var result := {}
	for entry in _parts:
		var part: MeshInstance3D = entry["part"]
		if not is_instance_valid(part) or not part.is_visible_in_tree():
			continue
		var place := part.global_transform
		var inverse := place.affine_inverse()
		var a := inverse * from
		var b := inverse * to
		var last := -1
		var bounds: Array[AABB] = entry["bounds"]
		var groups: Array = entry["groups"]
		var moves: Array[Transform3D] = entry["moves"]
		var posed: Dictionary = entry["posed"]
		for g in bounds.size():
			if bounds[g].intersects_segment(a, b) == null:
				continue
			var patches: Array = groups[g]["patches"]
			for n in patches.size():
				var patch: Dictionary = patches[n]
				if _around(patch, moves).intersects_segment(a, b) == null:
					continue
				var key := g * 100000 + n
				if not posed.has(key):
					posed[key] = _pose(patch, moves)
				var corners: PackedVector3Array = posed[key]
				for i in range(0, corners.size(), 3):
					var hit: Variant = Geometry3D.segment_intersects_triangle(a, b, corners[i], corners[i + 1], corners[i + 2])
					if hit == null:
						continue
					var point: Vector3 = place * (hit as Vector3)
					var distance := from.distance_squared_to(point)
					# Two triangles can share the point. The later one in the mesh wins.
					var order: int = patch["order"][i / 3]
					if distance < nearest or (distance == nearest and order > last):
						nearest = distance
						last = order
						result = {"position": point, "surface": part.name}
	return result


func _follow_pose(actor: Node3D, group: StringName) -> void:
	_frame = Engine.get_process_frames()
	_parts.clear()
	for child in actor.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh == null or (not group.is_empty() and not part.is_in_group(group)) or not part.is_visible_in_tree():
			continue
		var moves: Array[Transform3D] = []
		if part.skin != null:
			var skeleton := part.get_node_or_null(part.skeleton) as Skeleton3D
			if skeleton != null:
				for i in part.skin.get_bind_count():
					var bone_name := part.skin.get_bind_name(i)
					var bone := skeleton.find_bone(bone_name) if not bone_name.is_empty() else part.skin.get_bind_bone(i)
					moves.append(skeleton.get_bone_global_pose(bone) * part.skin.get_bind_pose(i)
						if bone >= 0 and bone < skeleton.get_bone_count() else Transform3D.IDENTITY)
		var cut := _prepare_mesh(part.mesh)
		if cut["task"] >= 0:
			WorkerThreadPool.wait_for_task_completion(cut["task"])
			cut["task"] = -1
		var bounds: Array[AABB] = []
		for piece: Dictionary in cut["groups"]:
			bounds.append(_around(piece, moves))
		_parts.append({"part": part, "moves": moves, "groups": cut["groups"], "bounds": bounds, "posed": {}})


static func _around(piece: Dictionary, moves: Array[Transform3D]) -> AABB:
	var boxes: Dictionary = piece["boxes"]
	if moves.is_empty() or boxes.is_empty():
		return (piece["rest"] as AABB).grow(SLACK)
	var all := AABB()
	var first := true
	for bone: int in boxes:
		var box: AABB = (moves[bone] if bone < moves.size() else Transform3D.IDENTITY) * (boxes[bone] as AABB)
		all = box if first else all.merge(box)
		first = false
	return all.grow(SLACK)


static func _pose(patch: Dictionary, moves: Array[Transform3D]) -> PackedVector3Array:
	var points: PackedVector3Array = patch["points"]
	var moved := points
	if not moves.is_empty() and not (patch["boxes"] as Dictionary).is_empty():
		var bones: PackedInt32Array = patch["bones"]
		var weights: PackedFloat32Array = patch["weights"]
		var starts: PackedInt32Array = patch["starts"]
		moved = PackedVector3Array()
		moved.resize(points.size())
		for v in points.size():
			var rest := points[v]
			var total := Vector3.ZERO
			for i in range(starts[v], starts[v + 1]):
				total += (moves[bones[i]] * rest) * weights[i]
			moved[v] = total if starts[v + 1] > starts[v] else rest
	var corners := PackedVector3Array()
	for v in patch["corners"]:
		corners.append(moved[v])
	return corners


# Runs on a worker thread. Triangles are grouped by the bone that moves them most,
# then cut into patches of neighbours.
static func _cut(surfaces: Array, groups: Array) -> void:
	for s in surfaces.size():
		var arrays: Array = surfaces[s]
		if arrays.is_empty() or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var corners := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and not (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
			corners = arrays[Mesh.ARRAY_INDEX]
		else:
			corners = PackedInt32Array(range(points.size()))
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		var stride := 0
		if arrays[Mesh.ARRAY_BONES] != null and arrays[Mesh.ARRAY_WEIGHTS] != null:
			bones = arrays[Mesh.ARRAY_BONES]
			weights = arrays[Mesh.ARRAY_WEIGHTS]
			stride = bones.size() / points.size()
			if (stride != 4 and stride != 8) or bones.size() != weights.size():
				stride = 0
		var sorted := {}
		for t in range(0, corners.size() - 2, 3):
			var main := -1
			if stride > 0:
				var v := corners[t] * stride
				main = v
				for i in range(v + 1, v + stride):
					if weights[i] > weights[main]:
						main = i
				main = bones[main]
			var middle := (points[corners[t]] + points[corners[t + 1]] + points[corners[t + 2]]) / 3.0
			var cell := Vector3i((middle + Vector3.ONE * 4.0) / 0.03)
			var code := 0
			for bit in 9:
				code |= ((cell.x >> bit) & 1) << (bit * 3) | ((cell.y >> bit) & 1) << (bit * 3 + 1) | ((cell.z >> bit) & 1) << (bit * 3 + 2)
			if not sorted.has(main):
				sorted[main] = []
			sorted[main].append(code << 24 | t)
		for bone: int in sorted:
			var list := PackedInt64Array(sorted[bone])
			list.sort()
			var group := {"boxes": {}, "patches": []}
			for start in range(0, list.size(), PATCH_TRIANGLES):
				var patch := _patch(list.slice(start, start + PATCH_TRIANGLES), s, points, bones, weights, corners, stride)
				group["patches"].append(patch)
				group["rest"] = (group["rest"] as AABB).merge(patch["rest"]) if group.has("rest") else patch["rest"]
				for b: int in patch["boxes"]:
					group["boxes"][b] = (group["boxes"][b] as AABB).merge(patch["boxes"][b]) if group["boxes"].has(b) else patch["boxes"][b]
			groups.append(group)


static func _patch(list: PackedInt64Array, surface: int, points: PackedVector3Array, bones: PackedInt32Array,
		weights: PackedFloat32Array, corners: PackedInt32Array, stride: int) -> Dictionary:
	var slots := {}
	var boxes := {}
	var rest := AABB(points[corners[int(list[0] & 0xFFFFFF)]], Vector3.ZERO)
	var own_points := PackedVector3Array()
	var own_bones := PackedInt32Array()
	var own_weights := PackedFloat32Array()
	var starts := PackedInt32Array([0])
	var own_corners := PackedInt32Array()
	var order := PackedInt64Array()
	for entry in list:
		var t := int(entry & 0xFFFFFF)
		order.append(surface << 24 | t)
		for k in 3:
			var v := corners[t + k]
			if not slots.has(v):
				slots[v] = own_points.size()
				own_points.append(points[v])
				rest = rest.expand(points[v])
				for i in range(v * stride, (v + 1) * stride):
					if weights[i] <= 0.0:
						continue
					own_bones.append(bones[i])
					own_weights.append(weights[i])
					boxes[bones[i]] = (boxes[bones[i]] as AABB).expand(points[v]) if boxes.has(bones[i]) else AABB(points[v], Vector3.ZERO)
				starts.append(own_bones.size())
			own_corners.append(slots[v])
	return {"points": own_points, "bones": own_bones, "weights": own_weights, "starts": starts,
		"corners": own_corners, "boxes": boxes, "rest": rest, "order": order}
