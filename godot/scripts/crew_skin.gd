extends RefCounted
## Drift, the four people unlocked in zombie rounds and nine more who are always free.
## Each is one skinned mesh with its own face, hair and outfit,
## bound to the shipped skeleton.

const ART := "res://mockup_assets/range_character/"
const SHADER := preload("res://shaders/person_body.gdshader")
const GROUP := &"skin_visible_surface"

## Keyed by the unlock id that is saved and sent online. "" is Drift.
## The colors dress the first-person arms. "bare" means short sleeves.
const CREW := {
	"": {"file": "drift", "female": true, "skin": Color("CF9672"), "sleeve": Color("2E4063")},
	"field": {"file": "field", "female": false, "skin": Color("BE845F"), "sleeve": Color("5F6B47")},
	"ember": {"file": "ember", "female": true, "skin": Color("DDA584"), "sleeve": Color("B0522C")},
	"bone": {"file": "bone", "female": false, "skin": Color("74452D"), "sleeve": Color("D5CAB4")},
	"blackout": {"file": "blackout", "female": false, "skin": Color("D3A07B"), "sleeve": Color("25272D")},
	"niko": {"file": "niko", "female": false, "skin": Color("7E4C31"), "sleeve": Color("5B7D99"), "bare": true},
	"june": {"file": "june", "female": true, "skin": Color("C8916A"), "sleeve": Color("2F8279")},
	"imani": {"file": "imani", "female": true, "skin": Color("613825"), "sleeve": Color("CF8A25")},
	"rhea": {"file": "rhea", "female": true, "skin": Color("E2B295"), "sleeve": Color("AE3A2F")},
	"mina": {"file": "mina", "female": true, "skin": Color("A06844"), "sleeve": Color("7E987C")},
	"tomas": {"file": "tomas", "female": false, "skin": Color("BD835B"), "sleeve": Color("2F6876")},
	"rowan": {"file": "rowan", "female": false, "skin": Color("DEAD8E"), "sleeve": Color("24385F")},
	"suna": {"file": "suna", "female": true, "skin": Color("DBAA84"), "sleeve": Color("CC992F")},
	"felix": {"file": "felix", "female": false, "skin": Color("DFB092"), "sleeve": Color("7C2836")},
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
