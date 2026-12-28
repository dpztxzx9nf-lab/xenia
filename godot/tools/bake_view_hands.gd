extends SceneTree
## Cut the character's own hands and forearms into small meshes for the first-person view,
## and each person's clothed arms, so the sleeves are the ones the outfit really has.
## godot --headless --path godot -s res://tools/bake_view_hands.gd

const DESTINATION := "res://mockup_assets/view_hands/"
const PEOPLE := "res://mockup_assets/range_character/"
## The hands are the larger body's, so every bare wrist is given that shape, and anything worn on
## a slimmer one is moved out by the same amount. It is all there at FIT_FROM and gone by FIT_TO, up the arm.
const FIT_FROM := 0.055
const FIT_TO := 0.16
const AROUND := 48
const FIT_STEP := 0.01
## The arm runs on a little inside the hand. Further back the hand's cut edge dips under the arm,
## in view_hand.gdshader, so neither edge can be seen.
const TUCK := 0.0025
## How much room anything worn is given to clear the larger wrist.
const ROOM := 0.0035
const CLOTH := 0.0015  # The outside of a cuff stays at least this far off its lining.
## How far up from the wrist the arm keeps its shape, where it is cut before the armpit, and
## how far that last piece of the upper arm is drawn out so it always ends out of view. The
## slim body comes first. Both start past the stripes and patches on the upper sleeves.
const TRUE_TO: Array[float] = [0.405, 0.455]
const CUT_AT: Array[float] = [0.44, 0.48]
const REACH := 0.95

var Avatar: GDScript
var _wrists := {}  # For each side, the slim and the large bare wrist, as measured below.


func _initialize() -> void:
	# The project's autoloads and the scene tree are only ready after the first frame.
	await process_frame
	Avatar = load("res://scripts/mockup_human.gd")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DESTINATION))
	# Two still ones for the steering wheel, and a pair with joints for everything else.
	var poses := {"grip_r": ["r", Avatar.PISTOL_FINGERS_R], "wrap_l": ["l", Avatar.PISTOL_FINGERS_L]}
	var ok := true
	for side: String in ["r", "l"]:
		ok = _bake("hand_" + side, side, {}, false, true) and ok
	for title: String in poses:
		ok = _bake(title, poses[title][0], poses[title][1], false) and ok
	for side: String in ["r", "l"]:
		ok = _bake("forearm_" + side, side, {}, true) and ok
	var crew: Dictionary = load("res://scripts/crew_skin.gd").CREW
	var people := {"pace": true}
	for id: String in crew:
		people[crew[id]["file"]] = crew[id]["female"]
	for side: String in ["r", "l"]:
		_wrists[side] = [_wrist_shape(Avatar.FEMALE_PATH, side), _wrist_shape(Avatar.MALE_PATH, side)]
	for person: String in people:
		for side: String in ["r", "l"]:
			ok = _bake_arm(person, people[person], side) and ok
	quit(0 if ok else 1)


## `jointed` leaves the fingers straight and gives every point the joints that move it, for
## view_hand.gdshader. The joints themselves go along with the mesh, in the order of HandPose.
func _bake(title: String, side: String, fingers: Dictionary, forearm: bool, jointed := false) -> bool:
	var body := (load(Avatar.MALE_PATH) as PackedScene).instantiate()
	root.add_child(body)
	var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	skeleton.reset_bone_poses()
	for finger: String in fingers:
		for k in 3:
			var bone := skeleton.find_bone("%s_%s_%s" % [finger, ["01", "02", "03"][k], side])
			var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			skeleton.set_bone_pose_rotation(bone, rest * Quaternion(Vector3.RIGHT, fingers[finger][k]))
	var source: MeshInstance3D
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if String(mesh.name).to_lower().contains("superhero"):
			source = mesh
	var arrays := source.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var per: int = bones.size() / points.size()
	var binds: Array[Transform3D] = []
	var wanted: Array[bool] = []
	for i in source.skin.get_bind_count():
		var bone := source.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(source.skin.get_bind_name(i))
		binds.append(skeleton.get_bone_global_pose(bone) * source.skin.get_bind_pose(i))
		var label := skeleton.get_bone_name(bone).to_lower()
		var is_hand := label == "hand_" + side
		for word in ["thumb", "index", "middle", "ring", "pinky"]:
			is_hand = is_hand or (label.contains(word) and label.ends_with("_" + side))
		wanted.append(label == "lowerarm_" + side if forearm else is_hand)
	# The wrist is the origin. Y runs towards the fingers, as it does on the skeleton.
	var wrist := skeleton.get_bone_global_pose(skeleton.find_bone("hand_" + side))
	var frame := Transform3D(wrist.basis.orthonormalized(), wrist.origin)
	if forearm:
		var elbow := skeleton.get_bone_global_pose(skeleton.find_bone("lowerarm_" + side))
		frame = Transform3D(elbow.basis.orthonormalized(), wrist.origin)
	var size := skeleton.global_transform.basis.get_scale().x
	var into := Transform3D(Basis.from_scale(Vector3.ONE * size)) * frame.affine_inverse()
	var joints: Array[Transform3D] = [Transform3D.IDENTITY]
	var joint_of := {}  # From a bind to its joint. Anything that is not a finger moves with the hand.
	if jointed:
		for finger: String in HandPose.FINGERS:
			for k in 4:
				var bone := skeleton.find_bone("%s_%s_%s" % [finger, ["01", "02", "03", "04_leaf"][k], side])
				var at := frame.affine_inverse() * skeleton.get_bone_global_pose(bone)
				joints.append(Transform3D(at.basis.orthonormalized(), at.origin * size))
				for i in binds.size():
					var bound := source.skin.get_bind_bone(i)
					if (bound if bound >= 0 else skeleton.find_bone(source.skin.get_bind_name(i))) == bone:
						joint_of[i] = joints.size() - 1 - int(k == 3)
	var mine: Array[bool] = []
	var placed := PackedVector3Array()
	var facing := PackedVector3Array()
	for v in points.size():
		var at := Vector3.ZERO
		var out := Vector3.ZERO
		var share := 0.0
		for k in per:
			var w := weights[v * per + k]
			if w <= 0.0:
				continue
			var bind := bones[v * per + k]
			at += (binds[bind] * points[v]) * w
			out += (binds[bind].basis * normals[v]) * w
			if wanted[bind]:
				share += w
		placed.append(into * at)
		# The sleeve covers the rest of the forearm, so stop just inside it.
		mine.append(share > 0.12 and placed[v].y > -0.135)
		facing.append((into.basis * out).normalized())
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	if jointed:
		for i in 3:
			tool.set_custom_format(i, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for t in range(0, indices.size(), 3):
		if mine[indices[t]] or mine[indices[t + 1]] or mine[indices[t + 2]]:
			for k in 3:
				tool.set_normal(facing[indices[t + k]])
				if jointed:
					_joint_point(tool, indices[t + k], bones, weights, per, joint_of, joints, placed[indices[t + k]], facing[indices[t + k]])
				tool.add_vertex(placed[indices[t + k]])
	tool.index()
	var mesh := tool.commit()
	if jointed:
		mesh.set_meta("joints", joints)
	print(title, ": ", mesh.surface_get_array_index_len(0) / 3, " triangles, ", mesh.get_aabb())
	body.queue_free()
	return ResourceSaver.save(mesh, DESTINATION + title + ".res", ResourceSaver.FLAG_COMPRESS) == OK


## The four strongest joints of a point, how much each has of it, and where it is on its finger:
## how far along in joints, how far to the side and how far to the back in metres, and which finger.
func _joint_point(tool: SurfaceTool, v: int, bones: PackedInt32Array, weights: PackedFloat32Array, per: int, joint_of: Dictionary, joints: Array[Transform3D], at: Vector3, out: Vector3) -> void:
	var share := {}
	for k in per:
		var joint := int(joint_of.get(bones[v * per + k], 0))
		share[joint] = float(share.get(joint, 0.0)) + weights[v * per + k]
	var order := share.keys()
	order.sort_custom(func(a: int, b: int) -> bool: return share[a] > share[b])
	var which := Color(0, 0, 0, 0)
	var part := Color(0, 0, 0, 0)
	var sum := 0.0
	for i in mini(4, order.size()):
		which[i] = order[i]
		part[i] = share[order[i]]
		sum += part[i]
	tool.set_custom(0, which)
	tool.set_custom(1, part / sum)
	# The nearest finger, so that the coordinates run on smoothly over the knuckles.
	var best := INF
	var spot := Color(-1, 0, 0, 0)
	for finger in 5:
		for k in 3:
			var from := joints[1 + finger * 4 + k]
			var to := joints[2 + finger * 4 + k]
			var way := to.origin - from.origin
			var along := (at - from.origin).dot(way) / way.length_squared()
			var away := (at - from.origin - way * clampf(along, 0.0, 1.0)).length()
			if away < best:
				best = away
				var local := from.affine_inverse() * at
				spot = Color(k + (along if k == 2 or along < 0.0 else minf(along, 1.0)), local.x, (from.basis.inverse() * out).z, finger)
	tool.set_custom(2, spot)


## One person's whole arm in its sleeve, straight, textured like the body. It is
## placed exactly like the hands above, so the two lie on each other where they meet.
func _bake_arm(person: String, slim: bool, side: String) -> bool:
	var body := (load(Avatar.FEMALE_PATH if slim else Avatar.MALE_PATH) as PackedScene).instantiate()
	root.add_child(body)
	var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var skin: Skin
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if String(mesh.name).to_lower().contains("superhero"):
			skin = mesh.skin
	var wanted: Array[bool] = []
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		var label := String(skin.get_bind_name(i)) if bone < 0 else skeleton.get_bone_name(bone)
		wanted.append(label.to_lower() in ["hand_" + side, "lowerarm_" + side, "upperarm_" + side])
	var wrist := skeleton.get_bone_global_rest(skeleton.find_bone("hand_" + side))
	var into := Transform3D(wrist.basis.orthonormalized(), wrist.origin).affine_inverse()
	var arrays := (load(PEOPLE + person + ".res") as ArrayMesh).surface_get_arrays(0)
	# The outfit is modelled in the skeleton's rest pose, so its points can be used as they are.
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var per: int = bones.size() / points.size()
	var skin_points := _joined_to_hand(points, indices, into)
	var true_to := TRUE_TO[int(not slim)]
	var cut_at := CUT_AT[int(not slim)]
	var mine: Array[bool] = []
	var cuff := -1.0  # Where the cloth ends, or the last thing worn.
	for v in points.size():
		var share := 0.0
		for k in per:
			if wanted[bones[v * per + k]]:
				share += weights[v * per + k]
		var at := into * points[v]
		mine.append(share > 0.12 and at.y > -cut_at)
		var flat := Vector2(at.x, at.z)
		var facing := (into.basis * normals[v]).normalized()
		var worn := not skin_points.has(points[v])
		if worn and mine[v]:
			cuff = maxf(cuff, at.y)
		var fit := 1.0 - smoothstep(FIT_FROM, FIT_TO, -at.y)
		if fit > 0.0:
			var large: Vector4 = _around(_wrists[side][1], at.y, flat.angle())
			if not worn:
				var out := lerpf(flat.length(), large.w, fit) - TUCK * smoothstep(-0.018, 0.004, at.y)
				flat = flat.normalized() * out
				facing = facing.lerp(Vector3(large.x, large.y, large.z).normalized(), fit).normalized()
			elif slim:
				var bare: Vector4 = _around(_wrists[side][0], at.y, flat.angle())
				var lining := facing.x * flat.x + facing.z * flat.y < 0.0
				# A snug cuff can lie on the skin or a little inside it.
				var room := ROOM - CLOTH * float(lining) + maxf(0.0, bare.w - flat.length())
				flat += flat.normalized() * (large.w - bare.w + room) * fit
		if at.y < -true_to:
			at.y = -remap(minf(-at.y, cut_at), true_to, cut_at, true_to, REACH)
		points[v] = Vector3(flat.x, at.y, flat.y)
		normals[v] = facing
	# Past a long sleeve there is only the hand. A bare arm runs on until the hand covers it.
	var end := cuff + 0.0015 if cuff > -0.02 else 0.020
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in range(0, indices.size(), 3):
		var top := maxf(points[indices[t]].y, maxf(points[indices[t + 1]].y, points[indices[t + 2]].y))
		if top < end and mine[indices[t]] and mine[indices[t + 1]] and mine[indices[t + 2]]:
			for k in 3:
				tool.set_normal(normals[indices[t + k]])
				tool.set_uv(uvs[indices[t + k]])
				tool.add_vertex(points[indices[t + k]])
	tool.generate_tangents()
	tool.index()
	var arm := tool.commit()
	print("arm_", person, "_", side, ": cuff ", snappedf(cuff, 0.001), ", ", arm.surface_get_array_index_len(0) / 3, " triangles, ", arm.get_aabb())
	body.queue_free()
	return ResourceSaver.save(arm, DESTINATION + "arm_%s_%s.res" % [person, side], ResourceSaver.FLAG_COMPRESS) == OK


## The points of the person's own skin: everything in one piece with the fingertips. Clothes and
## a watch are separate pieces. Points are matched by place, as the seams of the texture split them.
func _joined_to_hand(points: PackedVector3Array, indices: PackedInt32Array, into: Transform3D) -> Dictionary:
	var beside := {}
	for t in range(0, indices.size(), 3):
		for k in 3:
			var from := points[indices[t + k]]
			if not beside.has(from):
				beside[from] = []
			beside[from].append(points[indices[t + (k + 1) % 3]])
			beside[from].append(points[indices[t + (k + 2) % 3]])
	var tip := points[0]
	for point: Vector3 in beside:
		if Vector2((into * point).x, (into * point).z).length() < 0.15 and (into * point).y > (into * tip).y:
			tip = point
	var found := {tip: true}
	var next: Array[Vector3] = [tip]
	while not next.is_empty():
		for point: Vector3 in beside[next.pop_back()]:
			if not found.has(point):
				found[point] = true
				next.append(point)
	return found


## The skin of a bare arm all the way round, in steps from the wrist towards the elbow: which
## way it faces, and how far it is from the line down the middle of the arm.
func _wrist_shape(path: String, side: String) -> Array[PackedVector4Array]:
	var body := (load(path) as PackedScene).instantiate()
	root.add_child(body)
	var skeleton := body.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var wrist := skeleton.get_bone_global_rest(skeleton.find_bone("hand_" + side))
	var into := Transform3D(wrist.basis.orthonormalized(), wrist.origin).affine_inverse()
	var near := PackedVector3Array()
	var facing := PackedVector3Array()
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if not String(mesh.name).to_lower().contains("superhero"):
			continue
		var arrays := mesh.mesh.surface_get_arrays(0)
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for t in range(0, indices.size(), 3):
			var corners: Array[Vector3] = []
			for k in 3:
				corners.append(into * (arrays[Mesh.ARRAY_VERTEX][indices[t + k]] as Vector3))
			var middle := (corners[0] + corners[1] + corners[2]) / 3.0
			if absf(middle.y) < FIT_TO + 0.05 and Vector2(middle.x, middle.z).length() < 0.12:
				for k in 3:
					near.append(corners[k])
					facing.append(into.basis * (arrays[Mesh.ARRAY_NORMAL][indices[t + k]] as Vector3))
	var rings: Array[PackedVector4Array] = []
	for r in int(FIT_TO / FIT_STEP) + 2:
		var ring := PackedVector4Array()
		for i in AROUND:
			var turn := TAU * i / AROUND
			var from := Vector3(0.0, -r * FIT_STEP, 0.0)
			var found := Vector4.ZERO
			for t in range(0, near.size(), 3):
				var hit: Variant = Geometry3D.ray_intersects_triangle(from, Vector3(cos(turn), 0.0, sin(turn)), near[t], near[t + 1], near[t + 2])
				if hit != null and from.distance_to(hit) > found.w:
					var share := Geometry3D.get_triangle_barycentric_coords(hit, near[t], near[t + 1], near[t + 2])
					var out := (facing[t] * share.x + facing[t + 1] * share.y + facing[t + 2] * share.z).normalized()
					found = Vector4(out.x, out.y, out.z, from.distance_to(hit))
			if found.w == 0.0:
				push_error("No skin found around the wrist of " + path)
			ring.append(found)
		rings.append(ring)
	body.queue_free()
	return rings


## One of the shapes above, at any place on the arm.
func _around(rings: Array[PackedVector4Array], height: float, turn: float) -> Vector4:
	var along := clampf(-height / FIT_STEP, 0.0, FIT_TO / FIT_STEP)
	var around := fposmod(turn, TAU) / TAU * AROUND
	var r := int(along)
	var i := int(around)
	var next := (i + 1) % AROUND
	i %= AROUND
	var part := around - floorf(around)
	return rings[r][i].lerp(rings[r][next], part).lerp(rings[r + 1][i].lerp(rings[r + 1][next], part), along - r)
