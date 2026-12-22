extends RefCounted
## Pace is an athlete in a performance tee, shorts and running shoes. The whole
## outfit is one skinned mesh; only the ponytail is separate, so it can swing.

const ID := "pace"
const ART := "res://mockup_assets/range_character/pace"
const DETAIL := preload("res://scripts/range_character_look.gd")
const PONYTAIL := preload("res://scripts/pace_ponytail.gd")
const GROUP := &"skin_visible_surface"


static func apply(body: Node, skeleton: Skeleton3D) -> bool:
	if skeleton == null or not ResourceLoader.exists(ART + ".res"):
		return false
	var subject := body.find_child("Superhero_Female", true, false) as MeshInstance3D
	var mesh := load(ART + ".res") as ArrayMesh
	if subject == null or mesh == null:
		return false
	# The face is part of the new mesh, so the stock eyes and brows go away.
	for node in body.find_children("*", "MeshInstance3D", true, false):
		if node != subject:
			node.hide()
	subject.mesh = mesh
	subject.material_override = null
	var albedo := load(ART + "_albedo.png") as Texture2D
	var normal := load(ART + "_normal.png") as Texture2D
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/pace_body.gdshader")
	material.set_shader_parameter("albedo_map", albedo)
	material.set_shader_parameter("normal_map", normal)
	subject.set_surface_override_material(0, material)
	subject.add_to_group(GROUP)
	var tail := PONYTAIL.new()
	tail.setup(load(ART + "_ponytail.res"), albedo, normal, skeleton)
	DETAIL._rest_frame(skeleton, "Head").add_child(tail)
	tail.add_to_group(GROUP)
	return true
