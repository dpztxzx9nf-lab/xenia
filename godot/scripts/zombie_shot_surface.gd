extends RefCounted
## Exact shot test for the detailed zombie bodies: the same posed triangles that
## are drawn, as in skin_surface_query.gd, but only near the shot. The mesh is cut
## into small patches once. A posed vertex is a blend of what each of its bones
## does to it, so boxes carried by those bones always contain the whole patch.

## A shot that met this posed mesh is flesh, for impact routing.
const SURFACE := "flesh"
const PATCH_TRIANGLES := 48
const REACH := 1.6  # nothing on a body is further than this from its hips
const SLACK := 0.004

static var _cuts := {}  # mesh -> {"task": id, "groups": [...]}

var _part: MeshInstance3D
var _skeleton: Skeleton3D
var _groups: Array = []
var _hips := -1
var _binds := PackedInt32Array()
var _frame := -1
var _moves: Array[Transform3D] = []
var _bounds: Array[AABB] = []
var _posed := {}
## How far each limb still goes, as in the body's shader. What came off stops no shot.
var ends := Vector4.ONE * 9.0


## Start cutting this body's mesh in the background, once for all who share it.
static func prepare(part: MeshInstance3D) -> void:
	if _cuts.has(part.mesh):
		return
	var surfaces: Array = []
	for i in part.mesh.get_surface_count():
		if part.mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES:
			surfaces.append(part.mesh.surface_get_arrays(i))
	var cut := {"groups": []}
	cut["task"] = WorkerThreadPool.add_task(func() -> void:
		_cut(surfaces, cut["groups"])
		_collect.call_deferred(cut), false, "Zombie shot surface")
	_cuts[part.mesh] = cut


## The game closes: a job that nobody waited for would keep it from doing so.
static func finish() -> void:
	for cut: Dictionary in _cuts.values():
		_collect(cut)


static func _collect(cut: Dictionary) -> void:
	if cut["task"] >= 0:
		WorkerThreadPool.wait_for_task_completion(cut["task"])
		cut["task"] = -1


func setup(part: MeshInstance3D, skeleton: Skeleton3D) -> void:
	_part = part
	_skeleton = skeleton
	_hips = skeleton.find_bone("pelvis")
	for i in part.skin.get_bind_count():
		var title := part.skin.get_bind_name(i)
		_binds.append(skeleton.find_bone(title) if not title.is_empty() else part.skin.get_bind_bone(i))
	prepare(part)


func intersect(from: Vector3, to: Vector3) -> Dictionary:
	if not is_instance_valid(_part) or not _part.is_visible_in_tree():
		return {}
	var place := _part.global_transform
	var inverse := place.affine_inverse()
	var a := inverse * from
	var b := inverse * to
	var hips := _skeleton.get_bone_global_pose(_hips).origin
	if Geometry3D.get_closest_point_to_segment(hips, a, b).distance_squared_to(hips) > REACH * REACH:
		return {}
	if _frame != Engine.get_process_frames():
		_follow_pose()
	var found := false
	var rest := Vector3.ZERO
	var along := Vector4.ZERO
	var cut_off := minf(minf(ends.x, ends.y), minf(ends.z, ends.w)) < 1.5
	for g in _groups.size():
		if _bounds[g].intersects_segment(a, b) == null:
			continue
		var patches: Array = _groups[g]["patches"]
		for n in patches.size():
			var patch: Dictionary = patches[n]
			if _around(patch["boxes"]).intersects_segment(a, b) == null:
				continue
			var key := g * 100000 + n
			if not _posed.has(key):
				_posed[key] = _pose(patch)
			var corners: PackedVector3Array = _posed[key]
			for i in range(0, corners.size(), 3):
				if cut_off and _is_gone(_along(patch, i, Vector3.ONE / 3.0)):
					continue
				var hit: Variant = Geometry3D.segment_intersects_triangle(a, b, corners[i], corners[i + 1], corners[i + 2])
				if hit != null:
					# Only something nearer can beat this one.
					b = hit
					found = true
					var share := Geometry3D.get_triangle_barycentric_coords(b, corners[i], corners[i + 1], corners[i + 2])
					var own: PackedInt32Array = patch["corners"]
					var points: PackedVector3Array = patch["points"]
					rest = points[own[i]] * share.x + points[own[i + 1]] * share.y + points[own[i + 2]] * share.z
					along = _along(patch, i, share)
	return {"position": place * b, "surface": _part.name, "rest": rest, "along": along} if found else {}


# How far along each limb this spot of a triangle lies, or nothing on a piece of gear.
func _along(patch: Dictionary, corner: int, share: Vector3) -> Vector4:
	var marks: PackedByteArray = patch["marks"]
	if marks.is_empty():
		return Vector4.ZERO
	var own: PackedInt32Array = patch["corners"]
	var made := Vector4.ZERO
	for k in 3:
		var at := own[corner + k] * 4
		made += Vector4(marks[at], marks[at + 1], marks[at + 2], marks[at + 3]) * (share[k] / 255.0)
	return made


func _is_gone(along: Vector4) -> bool:
	return along.x > ends.x or along.y > ends.y or along.z > ends.z or along.w > ends.w


func _follow_pose() -> void:
	_frame = Engine.get_process_frames()
	if _groups.is_empty():
		var cut: Dictionary = _cuts[_part.mesh]
		if cut["task"] >= 0:
			WorkerThreadPool.wait_for_task_completion(cut["task"])
			cut["task"] = -1
		_groups = cut["groups"]
	_posed.clear()
	_moves.clear()
	for i in _binds.size():
		_moves.append(_skeleton.get_bone_global_pose(_binds[i]) * _part.skin.get_bind_pose(i) if _binds[i] >= 0 else Transform3D.IDENTITY)
	_bounds.clear()
	for group: Dictionary in _groups:
		_bounds.append(_around(group["boxes"]))


func _around(boxes: Dictionary) -> AABB:
	var all := AABB()
	var first := true
	for bone: int in boxes:
		var box: AABB = _moves[bone] * (boxes[bone] as AABB)
		all = box if first else all.merge(box)
		first = false
	return all.grow(SLACK)


func _pose(patch: Dictionary) -> PackedVector3Array:
	var points: PackedVector3Array = patch["points"]
	var bones: PackedInt32Array = patch["bones"]
	var weights: PackedFloat32Array = patch["weights"]
	var starts: PackedInt32Array = patch["starts"]
	var moved := PackedVector3Array()
	moved.resize(points.size())
	for v in points.size():
		var total := Vector3.ZERO
		for i in range(starts[v], starts[v + 1]):
			total += (_moves[bones[i]] * points[v]) * weights[i]
		moved[v] = total
	var corners := PackedVector3Array()
	for v in patch["corners"]:
		corners.append(moved[v])
	return corners


# Runs on a worker thread. Triangles are grouped by the bone that moves them most,
# then cut into patches of neighbours.
static func _cut(surfaces: Array, groups: Array) -> void:
	for arrays: Array in surfaces:
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var marks: PackedByteArray = arrays[Mesh.ARRAY_CUSTOM1] if arrays[Mesh.ARRAY_CUSTOM1] is PackedByteArray else PackedByteArray()
		var stride := bones.size() / points.size()
		var sorted := {}
		for t in range(0, corners.size(), 3):
			var v := corners[t] * stride
			var main := v
			for i in range(v + 1, v + stride):
				if weights[i] > weights[main]:
					main = i
			var middle := (points[corners[t]] + points[corners[t + 1]] + points[corners[t + 2]]) / 3.0
			var cell := Vector3i((middle + Vector3.ONE * 4.0) / 0.03)
			var order := 0
			for bit in 9:
				order |= ((cell.x >> bit) & 1) << (bit * 3) | ((cell.y >> bit) & 1) << (bit * 3 + 1) | ((cell.z >> bit) & 1) << (bit * 3 + 2)
			if not sorted.has(bones[main]):
				sorted[bones[main]] = []
			sorted[bones[main]].append(order << 24 | t)
		for bone: int in sorted:
			var list := PackedInt64Array(sorted[bone])
			list.sort()
			var group := {"boxes": {}, "patches": []}
			for start in range(0, list.size(), PATCH_TRIANGLES):
				var patch := _patch(list.slice(start, start + PATCH_TRIANGLES), points, bones, weights, corners, stride, marks)
				group["patches"].append(patch)
				for b: int in patch["boxes"]:
					group["boxes"][b] = (group["boxes"][b] as AABB).merge(patch["boxes"][b]) if group["boxes"].has(b) else patch["boxes"][b]
			groups.append(group)


static func _patch(list: PackedInt64Array, points: PackedVector3Array, bones: PackedInt32Array,
		weights: PackedFloat32Array, corners: PackedInt32Array, stride: int, marks: PackedByteArray) -> Dictionary:
	var slots := {}
	var boxes := {}
	var own_points := PackedVector3Array()
	var own_bones := PackedInt32Array()
	var own_weights := PackedFloat32Array()
	var own_marks := PackedByteArray()
	var starts := PackedInt32Array([0])
	var own_corners := PackedInt32Array()
	for entry in list:
		var t := int(entry & 0xFFFFFF)
		for k in 3:
			var v := corners[t + k]
			if not slots.has(v):
				slots[v] = own_points.size()
				own_points.append(points[v])
				if not marks.is_empty():
					own_marks.append_array(marks.slice(v * 4, v * 4 + 4))
				for i in range(v * stride, (v + 1) * stride):
					if weights[i] <= 0.0:
						continue
					own_bones.append(bones[i])
					own_weights.append(weights[i])
					boxes[bones[i]] = (boxes[bones[i]] as AABB).expand(points[v]) if boxes.has(bones[i]) else AABB(points[v], Vector3.ZERO)
				starts.append(own_bones.size())
			own_corners.append(slots[v])
	return {"points": own_points, "bones": own_bones, "weights": own_weights, "starts": starts, "corners": own_corners, "marks": own_marks, "boxes": boxes}
