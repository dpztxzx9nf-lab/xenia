extends RefCounted
## Drift and the four people unlocked in zombie rounds. Each is one skinned mesh
## with its own face, hair and outfit, bound to the shipped skeleton.

const ART := "res://mockup_assets/range_character/"
const SHADER := preload("res://shaders/person_body.gdshader")
const GROUP := &"skin_visible_surface"

## Keyed by the unlock id that is saved and sent online. "" is Drift.
## The colors dress the first-person arms.
const CREW := {
	"": {"file": "drift", "female": true, "skin": Color("CF9672"), "sleeve": Color("2E4063")},
	"field": {"file": "field", "female": false, "skin": Color("BE845F"), "sleeve": Color("5F6B47")},
	"ember": {"file": "ember", "female": true, "skin": Color("DDA584"), "sleeve": Color("B0522C")},
	"bone": {"file": "bone", "female": false, "skin": Color("74452D"), "sleeve": Color("D5CAB4")},
	"blackout": {"file": "blackout", "female": false, "skin": Color("D3A07B"), "sleeve": Color("25272D")},
}


static func member(id: String) -> Dictionary:
	return CREW.get(id, CREW[""])


static func apply(body: Node, id: String) -> bool:
	return dress(body, ART + String(member(id)["file"])) != null


## Swap the stock body for an authored person. The face is part of the new mesh,
## so the stock eyes and brows go away.
static func dress(body: Node, art: String) -> MeshInstance3D:
	if not ResourceLoader.exists(art + ".res"):
		return null
	var subject: MeshInstance3D
	for node in body.find_children("*", "MeshInstance3D", true, false):
		if String(node.name).to_lower().begins_with("superhero_"):
			subject = node
		else:
			node.hide()
	var mesh := load(art + ".res") as ArrayMesh
	if subject == null or mesh == null:
		return null
	subject.mesh = mesh
	subject.material_override = null
	subject.set_surface_override_material(0, surface(art, SHADER))
	subject.add_to_group(GROUP)
	return subject


static func surface(art: String, shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	for map: String in ["albedo", "normal"]:
		var file := "%s_%s" % [art, map]
		material.set_shader_parameter(map + "_map", load(file + (".webp" if ResourceLoader.exists(file + ".webp") else ".png")))
	return material
