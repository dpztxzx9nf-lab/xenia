extends SceneTree
## Turn exported weapon geometry into meshes with simpler versions for distance.
## godot --headless --path godot -s res://tools/bake_weapons.gd -- <folder of JSON files>

const DESTINATION := "res://mockup_assets/weapons/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var files := DirAccess.get_files_at(args[-1]) if not args.is_empty() else PackedStringArray()
	var ok := not files.is_empty()
	for file in files:
		if file.get_extension() != "json":
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[-1].path_join(file)))
		if not data is Dictionary:
			push_error("Could not read " + file)
			ok = false
			continue
		for part: String in data:
			var title := file.get_basename() + ("" if part == "body" else "_" + part)
			ok = _bake(title, data[part]) and ok
	quit(0 if ok else 1)


func _bake(title: String, part: Dictionary) -> bool:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vectors(part["p"])
	arrays[Mesh.ARRAY_NORMAL] = _vectors(part["n"])
	arrays[Mesh.ARRAY_TEX_UV] = _pairs(part["uv"])
	arrays[Mesh.ARRAY_TEX_UV2] = _pairs(part["uv2"])
	var tint := PackedColorArray()
	var c: Array = part["c"]
	for i in range(0, c.size(), 4):
		tint.append(Color(c[i], c[i + 1], c[i + 2], c[i + 3]))
	arrays[Mesh.ARRAY_COLOR] = tint
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(part["i"])
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays)
	importer.generate_lods(60.0, 25.0, [])
	print(title, ": ", part["i"].size() / 3, " triangles, ", importer.get_surface_lod_count(0), " levels")
	return ResourceSaver.save(importer.get_mesh(), DESTINATION + title + ".res", ResourceSaver.FLAG_COMPRESS) == OK


func _vectors(flat: Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in range(0, flat.size(), 3):
		result.append(Vector3(flat[i], flat[i + 1], flat[i + 2]))
	return result


func _pairs(flat: Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		result.append(Vector2(flat[i], flat[i + 1]))
	return result
