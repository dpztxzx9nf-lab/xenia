extends Node
## Cuts the poncho of survival/gut_poncho.gd to fit over everybody's clothes, one for each of the two
## bodies, and lays the guts over it. Run it again when a person is added or gets a wider outfit:
## godot --headless --path godot res://tools/bake_gut_poncho.tscn -- --no-signin

const Crew := preload("res://scripts/crew_skin.gd")
const INTO := "res://mockup_assets/gear/gut_poncho_%s.res"
const AROUND := 40
const HEM := 0.66  # How high its edge hangs, for somebody whose hips are at one metre.
const SPARE := 0.022  # Metres from what is under it.

var _at := PackedVector3Array()
var _uv := PackedVector2Array()
var _tint := PackedColorArray()  # Red is how bloody, green is guts and not cloth.
var _bones := PackedInt32Array()
var _shares := PackedFloat32Array()
var _faces := PackedInt32Array()
var _rig: Skeleton3D


func _ready() -> void:
	for female: bool in [true, false]:
		var body: Node3D = load("res://scripts/mockup_human.gd").new()
		add_child(body)
		body.setup(female, true, "drift", "" if female else "field")
		_rig = body._dst
		_cut(female)
		body.queue_free()
	print("PASS  bake_gut_poncho  DONE")
	get_tree().quit()


func _joint(bone: String) -> Vector3:
	return _rig.get_bone_global_rest(_rig.find_bone(bone)).origin


func _cut(female: bool) -> void:
	for list: Variant in [_at, _uv, _tint, _bones, _shares, _faces]:
		list.clear()
	var hips := _joint("pelvis").y
	var neck := _joint("neck_01")
	var shoulder := _joint("upperarm_l")
	var heights: Array[float] = []
	var top := neck.y + 0.035
	for i in 9:
		heights.append(lerpf(top, shoulder.y - 0.06, pow(i / 8.0, 1.15)))
	for i in range(1, 15):
		heights.append(lerpf(shoulder.y - 0.06, HEM * hips, i / 14.0))
	# How far everybody reaches out at each height, all round.
	var reach: Array[PackedFloat32Array] = []
	for y in heights:
		var row := PackedFloat32Array()
		row.resize(AROUND)
		row.fill(0.03)
		reach.append(row)
	var arms := {}
	for side: String in ["l", "r"]:
		for bone: String in ["upperarm_", "lowerarm_", "hand_"]:
			arms[_rig.find_bone(bone + side)] = true
	for i in _rig.get_bone_count():
		if _rig.get_bone_parent(i) in arms:
			arms[i] = true
	var axis := Vector2(0, -0.02)
	var arts: Array = []
	for id: String in Crew.CREW:
		if Crew.CREW[id]["female"] == female:
			arts.append(Crew.ART + Crew.CREW[id]["file"])
	if female:
		arts.append(Crew.ART + "pace")
	for art: String in arts:
		var arrays := (load(art + ".res") as ArrayMesh).surface_get_arrays(0)
		var spots: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var shares: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var each := bones.size() / spots.size()
		for i in spots.size():
			var spot := spots[i]
			if spot.y > top + 0.01 or spot.y < HEM * hips - 0.03 or absf(spot.x) > shoulder.x + 0.03:
				continue
			var main := 0
			for k in each:
				if shares[i * each + k] > shares[i * each + main]:
					main = k
			if bones[i * each + main] in arms:
				continue
			if spot.y > neck.y and String(_rig.get_bone_name(bones[i * each + main])) == "Head":
				continue
			var out := Vector2(spot.x, spot.z) - axis
			var turn := posmod(roundi(out.angle() / TAU * AROUND), AROUND)
			var far := out.length()
			for row in heights.size():
				var gap := absf(heights[row] - spot.y)
				if gap < 0.02 or row > 0 and spot.y < heights[row - 1] and spot.y > heights[row]:
					reach[row][turn] = maxf(reach[row][turn], far)
	# Cloth spans what is hollow, and hangs straight down from what sticks out.
	var hang := PackedFloat32Array()
	hang.resize(AROUND)
	hang.fill(0.0)
	for row in heights.size():
		var taut := PackedFloat32Array()
		taut.resize(AROUND)
		for k in AROUND:
			for j in AROUND:
				var off := cos(TAU * (k - j) / AROUND)
				if off > 0.5:
					taut[k] = maxf(taut[k], reach[row][j] * off)
			hang[k] = maxf(taut[k] + SPARE, hang[k])
		var down := clampf((heights[0] - heights[row]) / (heights[0] - heights[-1]), 0.0, 1.0)
		for k in AROUND + 1:
			var way := TAU * (k % AROUND) / AROUND
			var fold := sin(way * 9.0 + 0.6) * 0.5 + sin(way * 5.0 + 2.1) * 0.5
			var far := hang[k % AROUND] + 0.10 * pow(down, 1.6) + fold * 0.020 * smoothstep(0.25, 1.0, down)
			if row == 0:
				far = maxf(taut[k % AROUND] + 0.012, 0.075)
			var spot := Vector3(axis.x + cos(way) * far, heights[row] - 0.02 * fold * down, axis.y + sin(way) * far)
			_point(spot, Vector2(float(k) / AROUND * 1.6, down * 1.2), _gore(spot, down), 0.0, _hangs(spot, hips, way))
	_grid(0, heights.size(), AROUND + 1, true)
	_collar(neck)
	for side: float in [1.0, -1.0]:
		_sleeve(shoulder, side)
	_guts(neck, reach, heights, axis)
	_save(female)


func _gore(spot: Vector3, down: float) -> float:
	return clampf(1.05 - down * 0.75 + 0.25 * sin(spot.x * 23.0 + spot.y * 17.0), 0.15, 1.0)


## Which bones a piece of the cloth over the trunk goes with.
func _hangs(spot: Vector3, hips: float, _way: float) -> Dictionary:
	var joints := {"pelvis": hips, "spine_01": _joint("spine_01").y, "spine_02": _joint("spine_02").y, "spine_03": _joint("spine_03").y}
	if spot.y >= joints["spine_03"]:
		return {"spine_03": 1.0}
	var names: Array = joints.keys()
	for i in 3:
		if spot.y >= joints[names[i]]:
			var t := inverse_lerp(joints[names[i]], joints[names[i + 1]], spot.y)
			return {names[i]: 1.0 - t, names[i + 1]: t}
	# Below the hips each half goes some way with the thigh on that side.
	var low := 0.80 * smoothstep(hips, HEM * hips, spot.y)
	var left := smoothstep(-0.10, 0.10, spot.x)
	return {"pelvis": 1.0 - low, "thigh_l": low * left, "thigh_r": low * (1.0 - left)}


## The hood, rolled down round the neck.
func _collar(neck: Vector3) -> void:
	var first := _at.size()
	for i in AROUND + 1:
		var way := TAU * (i % AROUND) / AROUND
		var back := maxf(0.0, -sin(way))
		var middle := Vector3(cos(way) * (0.088 + 0.02 * back), neck.y + 0.018 + 0.012 * back, -0.028 + sin(way) * (0.088 + 0.035 * back))
		var thick := 0.020 + 0.022 * back + 0.003 * sin(way * 7.0)
		for k in 9:
			var turn := TAU * k / 8.0
			var out := Vector3(cos(way), 0, sin(way))
			_point(middle + (out * cos(turn) + Vector3.UP * sin(turn) * 0.8) * thick, Vector2(i / 40.0, k / 8.0 * 0.15), 0.75, 0.0, {"spine_03": 0.8, "neck_01": 0.2})
	_grid(first, AROUND + 1, 9, true)


## The cloth over an upper arm: wide at the shoulder, open below the elbow's height.
func _sleeve(shoulder: Vector3, side: float) -> void:
	var first := _at.size()
	var rings := 9
	var elbow := absf(_joint("lowerarm_l").x)
	for i in rings:
		var t := i / (rings - 1.0)
		var x := lerpf(shoulder.x - 0.07, lerpf(shoulder.x, elbow, 0.62), t)
		var up := lerpf(0.070, 0.064, t) + 0.010 * sin(t * PI)
		var under := lerpf(0.20, 0.100, smoothstep(0.0, 0.8, t))
		var deep := lerpf(0.098, 0.088, t)
		for k in 21:
			var turn := TAU * (k % 20) / 20.0
			var fold := 0.006 * sin(turn * 5.0 + 1.0) * t
			var y := sin(turn) * ((up if sin(turn) > 0.0 else under) + fold)
			var spot := Vector3(x * side, shoulder.y + y, shoulder.z + 0.006 + cos(turn) * (deep + fold))
			var with_arm := smoothstep(shoulder.x - 0.05, shoulder.x + 0.07, x)
			var arm := "upperarm_l" if side > 0.0 else "upperarm_r"
			_point(spot, Vector2(k / 20.0 * 0.6, t * 0.35 + 0.1), _gore(spot, 0.15 + 0.4 * t), 0.0, {"spine_03": (1.0 - with_arm) * 0.5, ("clavicle_l" if side > 0.0 else "clavicle_r"): (1.0 - with_arm) * 0.5, arm: with_arm})
	_grid(first, rings, 21, side < 0.0)


## Lengths of gut hung round the neck and over the shoulders, lying on the cloth.
func _guts(neck: Vector3, reach: Array[PackedFloat32Array], heights: Array[float], axis: Vector2) -> void:
	# Each is a row of [angle round the body in turns, height below the neck].
	for plan: Array in [
		[0.021, [[0.62, 0.05], [0.52, 0.06], [0.44, 0.09], [0.36, 0.17], [0.30, 0.24], [0.24, 0.275], [0.18, 0.24], [0.12, 0.16], [0.05, 0.09], [-0.04, 0.06], [-0.13, 0.05]]],
		[0.018, [[0.56, 0.08], [0.46, 0.11], [0.38, 0.22], [0.345, 0.33], [0.31, 0.40], [0.285, 0.36], [0.27, 0.29], [0.22, 0.33], [0.19, 0.42], [0.165, 0.47]]],
		[0.017, [[-0.08, 0.06], [-0.16, 0.12], [-0.23, 0.20], [-0.30, 0.17], [-0.37, 0.10], [-0.44, 0.07]]],
	]:
		var curve := Curve3D.new()
		for knot: Array in plan[1]:
			var y := neck.y + 0.035 - float(knot[1])
			var way := TAU * float(knot[0])
			var far := 0.0
			for row in heights.size():
				if heights[row] > y - 0.005:
					for k in range(-1, 2):
						far = maxf(far, reach[row][posmod(roundi(float(knot[0]) * AROUND) + k, AROUND)])
			curve.add_point(Vector3(axis.x + cos(way) * (far + SPARE + plan[0] * 0.7), y, axis.y + sin(way) * (far + SPARE + plan[0] * 0.7)))
		for i in curve.point_count:
			var before := curve.get_point_position(maxi(i - 1, 0))
			var after := curve.get_point_position(mini(i + 1, curve.point_count - 1))
			curve.set_point_in(i, (before - after) / 6.0)
			curve.set_point_out(i, (after - before) / 6.0)
		var first := _at.size()
		var long := curve.get_baked_length()
		var steps := ceili(long / 0.014)
		for i in steps + 1:
			var at := curve.sample_baked(long * i / steps, true)
			var way := (curve.sample_baked(minf(long * i / steps + 0.008, long), true) - curve.sample_baked(maxf(long * i / steps - 0.008, 0.0), true)).normalized()
			var side := way.cross(Vector3(at.x - axis.x, 0, at.z - axis.y).normalized()).normalized()
			var up := side.cross(way)
			var thick: float = plan[0] * (1.0 + 0.17 * sin(i * 0.9) + 0.16 * sin(i * 0.31)) * smoothstep(-0.02, 0.06, minf(i, steps - i) / float(steps))
			for k in 9:
				var turn := TAU * k / 8.0
				_point(at + (side * cos(turn) + up * sin(turn)) * thick, Vector2(k / 8.0, i * 0.05), 1.0, 1.0, _hangs(at, _joint("pelvis").y, 0.0))
		_grid(first, steps + 1, 9)


func _point(at: Vector3, uv: Vector2, gore: float, guts: float, by: Dictionary) -> void:
	_at.append(at)
	_uv.append(uv)
	_tint.append(Color(gore, guts, 0))
	var left := 4
	for bone: String in by:
		if left > 0:
			_bones.append(_rig.find_bone(bone))
			_shares.append(by[bone])
			left -= 1
	for i in left:
		_bones.append(0)
		_shares.append(0.0)


func _grid(first: int, rows: int, wide: int, turned := false) -> void:
	for row in rows - 1:
		for k in wide - 1:
			var a := first + row * wide + k
			for corner: int in ([a, a + wide, a + 1, a + 1, a + wide, a + wide + 1] if turned else [a, a + 1, a + wide, a + 1, a + wide + 1, a + wide]):
				_faces.append(corner)


func _save(female: bool) -> void:
	# One normal for all that lies in the same place, so that no seam shows where a ring closes.
	var sums := {}
	for i in range(0, _faces.size(), 3):
		var a := _at[_faces[i]]
		var across := (_at[_faces[i + 2]] - a).cross(_at[_faces[i + 1]] - a)
		for k in 3:
			var key := (_at[_faces[i + k]] * 4000.0).round()
			sums[key] = sums.get(key, Vector3.ZERO) + across
	var normals := PackedVector3Array()
	for at in _at:
		normals.append((sums.get((at * 4000.0).round(), Vector3.UP) as Vector3).normalized())
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _at
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_COLOR] = _tint
	arrays[Mesh.ARRAY_BONES] = _bones
	arrays[Mesh.ARRAY_WEIGHTS] = _shares
	arrays[Mesh.ARRAY_INDEX] = _faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(INTO.get_base_dir()))
	ResourceSaver.save(mesh, INTO % ("f" if female else "m"), ResourceSaver.FLAG_COMPRESS)
	print("%s  %d points, %d triangles, %s" % ["f" if female else "m", _at.size(), _faces.size() / 3, mesh.get_aabb()])
