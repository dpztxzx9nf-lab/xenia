extends SceneTree
## Turn the exported Pace geometry into game meshes bound to the shipped rig.
## godot --headless --path godot -s res://tools/bake_pace.gd -- <geometry json>

const BODY := "res://mockup_assets/quaternius_superhero_female.gltf"
const DESTINATION := "res://mockup_assets/range_character/"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[-1])) if not args.is_empty() else null
	if not data is Dictionary:
		push_error("Pass the exported geometry JSON")
		quit(1)
		return
	var rig := (load(BODY) as PackedScene).instantiate()
	var skeleton := rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var skin := (rig.find_child("Superhero_Female", true, false) as MeshInstance3D).skin
	var binds := {}
	for i in skin.get_bind_count():
		var bone := String(skin.get_bind_name(i))
		binds[bone if not bone.is_empty() else skeleton.get_bone_name(skin.get_bind_bone(i))] = i
	var ok := _save("pace.res", data["athlete"], binds) and _save("pace_ponytail.res", data["ponytail"], {})
	rig.free()
	quit(0 if ok else 1)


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
