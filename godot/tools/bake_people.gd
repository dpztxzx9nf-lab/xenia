extends SceneTree
## Turn exported geometry for the playable people into game meshes bound to the
## shipped rigs. godot --headless --path godot -s res://tools/bake_people.gd -- <json files>

const FEMALE := "res://mockup_assets/quaternius_superhero_female.gltf"
const MALE := "res://mockup_assets/quaternius_superhero_male.glb"
const DESTINATION := "res://mockup_assets/range_character/"


func _initialize() -> void:
	var ok := not OS.get_cmdline_user_args().is_empty()
	for path in OS.get_cmdline_user_args():
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Dictionary:
			push_error("No geometry in " + path)
			ok = false
			continue
		var title := path.get_file().get_basename()
		var binds := _binds(MALE if data.get("male", false) else FEMALE)
		# Pace is exported in two parts so the ponytail can swing.
		if data.has("athlete"):
			ok = _save("pace.res", data["athlete"], binds) and _save("pace_ponytail.res", data["ponytail"], {}) and ok
		else:
			ok = _save(title + ".res", data, binds) and ok
	quit(0 if ok else 1)


func _binds(path: String) -> Dictionary:
	var rig := (load(path) as PackedScene).instantiate()
	var skeleton := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var binds := {}
	for mesh: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		if not String(mesh.name).to_lower().begins_with("superhero_"):
			continue
		for i in mesh.skin.get_bind_count():
			var bone := String(mesh.skin.get_bind_name(i))
			binds[bone if not bone.is_empty() else skeleton.get_bone_name(mesh.skin.get_bind_bone(i))] = i
	rig.free()
	return binds


func _save(file: String, part: Dictionary, binds: Dictionary) -> bool:
	var points := _vectors(part["p"])
	var normals := _vectors(part["n"])
	var uv := PackedVector2Array()
	for i in range(0, part["uv"].size(), 2):
		uv.append(Vector2(part["uv"][i], part["uv"][i + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(part["i"])
	if not binds.is_empty():
		var bones := PackedInt32Array()
		for i in part["b"].size():
			var bone: String = part["names"][int(part["b"][i])]
			if not binds.has(bone):
				push_error("The rig has no bind for " + bone)
				return false
			bones.append(binds[bone])
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array(part["w"])
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_tangents()
	var importer := ImporterMesh.new()
	importer.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays())
	importer.generate_lods(60.0, 25.0, [])
	var mesh := importer.get_mesh()
	print(file, ": ", points.size(), " vertices, ", part["i"].size() / 3, " triangles, ", importer.get_surface_lod_count(0), " levels")
	return ResourceSaver.save(mesh, DESTINATION + file, ResourceSaver.FLAG_COMPRESS) == OK


func _vectors(flat: Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	for i in range(0, flat.size(), 3):
		result.append(Vector3(flat[i], flat[i + 1], flat[i + 2]))
	return result
