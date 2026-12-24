extends SceneTree
## Turn exported zombie geometry into skinned scenes on the game's bone names.
## godot --headless --path godot -s res://tools/bake_zombies.gd -- <folder of JSON files>
## Put `gear` before the folder for the pieces from make_zombie_gear.py. Those are saved
## without a skeleton, because they hang on the body's own.

const DESTINATION := "res://mockup_assets/zombies/v1/"
const GEAR := "res://mockup_assets/zombies/gear/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var files := DirAccess.get_files_at(args[-1]) if not args.is_empty() else PackedStringArray()
	var ok := not files.is_empty()
	for file in files:
		if file.get_extension() != "json":
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[-1].path_join(file)))
		if not data is Dictionary or not _bake(file.get_basename(), data):
			push_error("Could not bake " + file)
			ok = false
	quit(0 if ok else 1)


func _bake(title: String, data: Dictionary) -> bool:
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton"
	var skin := Skin.new()
	var rests: Array[Transform3D] = []
	for bone: Dictionary in data["bones"]:
		var index := skeleton.add_bone(bone["name"])
		var rest := _transform(bone["rest"])
		rests.append(rest)
		var parent := skeleton.find_bone(bone["parent"]) if bone["parent"] != "" else -1
		if parent >= 0:
			skeleton.set_bone_parent(index, parent)
			rest = rests[parent].affine_inverse() * rest
		skeleton.set_bone_rest(index, rest)
		# The body was sculpted with lowered arms, so it is bound in that pose.
		skin.add_named_bind(bone["name"], _transform(bone["bind"]).affine_inverse())
	skeleton.reset_bone_poses()
	var importer := ImporterMesh.new()
	for part: Dictionary in data["surfaces"]:
		importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, _surface(part))
	importer.generate_lods(60.0, 25.0, [])
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = importer.get_mesh()
	body.skin = skin
	body.extra_cull_margin = 1.0
	if "gear" in OS.get_cmdline_user_args():
		return _save_gear(title, body, skeleton)
	var root := Node3D.new()
	root.name = title.capitalize()
	root.add_child(skeleton)
	skeleton.owner = root
	skeleton.add_child(body)
	body.owner = root
	body.skeleton = NodePath("..")
	var scene := PackedScene.new()
	var saved := scene.pack(root) == OK and ResourceSaver.save(scene, DESTINATION + title + ".scn", ResourceSaver.FLAG_COMPRESS) == OK
	for i in importer.get_surface_count():
		print(title, " surface ", i, ": ", data["surfaces"][i]["i"].size() / 3, " triangles, ", importer.get_surface_lod_count(i), " levels")
	root.free()
	return saved


func _save_gear(title: String, piece: MeshInstance3D, skeleton: Skeleton3D) -> bool:
	piece.name = "Gear"
	piece.skeleton = NodePath("..")
	var scene := PackedScene.new()
	var saved := scene.pack(piece) == OK and ResourceSaver.save(scene, GEAR + title + ".scn", ResourceSaver.FLAG_COMPRESS) == OK
	print(title, ": ", piece.mesh.surface_get_array_index_len(0) / 3, " triangles")
	piece.free()
	skeleton.free()
	return saved


func _surface(part: Dictionary) -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vectors(part["p"])
	arrays[Mesh.ARRAY_NORMAL] = _vectors(part["n"])
	var uv := PackedVector2Array()
	for i in range(0, part["uv"].size(), 2):
		uv.append(Vector2(part["uv"][i], part["uv"][i + 1]))
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_BONES] = PackedInt32Array(part["b"])
	arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array(part["w"])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(part["i"])
	if part.has("t"):
		# The relief map was baked against these exact tangents.
		var tangents := PackedFloat32Array()
		for i in range(0, part["t"].size(), 3):
			tangents.append_array([part["t"][i], part["t"][i + 1], part["t"][i + 2], 1.0])
		arrays[Mesh.ARRAY_TANGENT] = tangents
		return arrays
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	return tool.commit_to_arrays()


func _transform(m: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(m[0], m[1], m[2]), Vector3(m[3], m[4], m[5]), Vector3(m[6], m[7], m[8])), Vector3(m[9], m[10], m[11]))


func _vectors(flat: Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in range(0, flat.size(), 3):
		result.append(Vector3(flat[i], flat[i + 1], flat[i + 2]))
	return result
