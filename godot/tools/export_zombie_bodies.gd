extends SceneTree
## Write the zombie bodies out as JSON, so make_zombie_gear.py can tailor gear to them.
## godot --headless --path godot -s res://tools/export_zombie_bodies.gd -- <folder>

const SOURCE := "res://mockup_assets/zombies/v1/"
const BODIES := ["shambler", "runner", "office", "woman", "jogger"]


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[-1]
	DirAccess.make_dir_recursive_absolute(folder)
	for title: String in BODIES:
		var scene := (load(SOURCE + title + ".scn") as PackedScene).instantiate()
		var skeleton := scene.get_node("Skeleton") as Skeleton3D
		var body := skeleton.get_node("Body") as MeshInstance3D
		var arrays := body.mesh.surface_get_arrays(0)
		var points := []
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			points.append_array([v.x, v.y, v.z])
		var binds := []
		var bones := []
		for i in body.skin.get_bind_count():
			binds.append(body.skin.get_bind_name(i))
		for i in skeleton.get_bone_count():
			var bone := skeleton.get_bone_name(i)
			var parent := skeleton.get_bone_parent(i)
			bones.append({
				"name": bone, "parent": skeleton.get_bone_name(parent) if parent >= 0 else "",
				"rest": _flat(skeleton.get_bone_global_rest(i)), "bind": _flat(body.skin.get_bind_pose(binds.find(bone)).affine_inverse()),
			})
		var file := FileAccess.open(folder.path_join(title + ".json"), FileAccess.WRITE)
		file.store_string(JSON.stringify({
			"p": points, "b": Array(arrays[Mesh.ARRAY_BONES]), "w": Array(arrays[Mesh.ARRAY_WEIGHTS]), "i": Array(arrays[Mesh.ARRAY_INDEX]),
			"binds": binds, "bones": bones,
		}))
		file.close()
		scene.free()
	quit()


func _flat(t: Transform3D) -> Array:
	var b := t.basis
	return [b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z, t.origin.x, t.origin.y, t.origin.z]
