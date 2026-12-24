extends SceneTree
## Cut the character's own hands and forearms into small meshes for the first-person view.
## godot --headless --path godot -s res://tools/bake_view_hands.gd

const DESTINATION := "res://mockup_assets/view_hands/"


var Avatar: GDScript


func _initialize() -> void:
	# The project's autoloads and the scene tree are only ready after the first frame.
	await process_frame
	Avatar = load("res://scripts/mockup_human.gd")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DESTINATION))
	var poses := {
		"grip_r": ["r", Avatar.PISTOL_FINGERS_R], "wrap_l": ["l", Avatar.PISTOL_FINGERS_L],
		"cradle_l": ["l", Avatar.CRADLE_FINGERS], "grasp_l": ["l", Avatar.SUPPORT_FINGERS],
		"fist_r": ["r", Avatar.FIST_FINGERS], "fist_l": ["l", Avatar.FIST_FINGERS],
	}
	var ok := true
	for title: String in poses:
		ok = _bake(title, poses[title][0], poses[title][1], false) and ok
	for side: String in ["r", "l"]:
		ok = _bake("forearm_" + side, side, {}, true) and ok
	quit(0 if ok else 1)


func _bake(title: String, side: String, fingers: Dictionary, forearm: bool) -> bool:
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
	for t in range(0, indices.size(), 3):
		if mine[indices[t]] or mine[indices[t + 1]] or mine[indices[t + 2]]:
			for k in 3:
				tool.set_normal(facing[indices[t + k]])
				tool.add_vertex(placed[indices[t + k]])
	tool.index()
	var mesh := tool.commit()
	print(title, ": ", mesh.surface_get_array_index_len(0) / 3, " triangles, ", mesh.get_aabb())
	body.queue_free()
	return ResourceSaver.save(mesh, DESTINATION + title + ".res", ResourceSaver.FLAG_COMPRESS) == OK
