extends RefCounted
## Drift is a fixed outfit with its own skinned silhouette, not a palette.

const ID := "drift"
const BODY := "res://mockup_assets/range_character/drift.res"
const BODY_SHADER := preload("res://shaders/drift_body.gdshader")
const DETAIL := preload("res://scripts/range_character_look.gd")
const GROUP := &"drift_visible_surface"

## Jacket and trouser colors earned in zombie rounds. "" is the standard navy.
const TINTS := {
	"ember": {"navy": Color("7A2F1D"), "trousers": Color("3A3233"), "trim": Color("3B1610"), "zip": Color("C99A54")},
	"field": {"navy": Color("49553A"), "trousers": Color("6B6048"), "trim": Color("272F20"), "zip": Color("8C8A72")},
	"blackout": {"navy": Color("1C1D21"), "trousers": Color("26272C"), "trim": Color("0D0E10"), "zip": Color("B23A2E")},
	"bone": {"navy": Color("D8CDB8"), "trousers": Color("41444C"), "trim": Color("8B7D67"), "zip": Color("5B5751")},
}


static func apply(body: Node, skeleton: Skeleton3D, tint: String = "") -> bool:
	if skeleton == null or not ResourceLoader.exists(BODY):
		return false
	var mesh := load(BODY) as ArrayMesh
	if mesh == null:
		return false
	var subject := body.find_child("Superhero_Female", true, false) as MeshInstance3D
	if subject == null:
		for node in body.find_children("*", "MeshInstance3D", true, false):
			if String(node.name).to_lower() == "superhero_female":
				subject = node
				break
	if subject == null:
		return false
	subject.mesh = mesh
	subject.material_override = null
	var material := ShaderMaterial.new()
	material.shader = BODY_SHADER
	for part: String in TINTS.get(tint, {}):
		material.set_shader_parameter(part, TINTS[tint][part])
	subject.set_surface_override_material(0, material)
	for side in [-1.0, 1.0]:
		DETAIL._add_shoe(skeleton, side, true)
	_add_bob(skeleton)
	# Collect the actual render surfaces (body, facial details, hair and shoes)
	# before the humanoid attaches any held items.
	for node in body.find_children("*", "MeshInstance3D", true, false):
		node.add_to_group(GROUP)
	return true


static func _add_bob(skeleton: Skeleton3D) -> void:
	var frame := DETAIL._rest_frame(skeleton, "Head")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in 64:
		var a := TAU * i / 64.0
		var b := TAU * (i+1) / 64.0
		for j in 14:
			var u := float(j) / 14.0
			var v := float(j+1) / 14.0
			for p in [_hair_point(a,u),_hair_point(b,u),_hair_point(a,v),
				_hair_point(b,u),_hair_point(b,v),_hair_point(a,v)]:
				st.add_vertex(p)
	DETAIL._finish_shape(frame, st, Color("322923"))


static func _hair_point(a: float, t: float) -> Vector3:
	var front := smoothstep(-.12,.74,cos(a))
	var side := sin(a)
	var asym := .012 * side * front
	var crown := sin(t * PI * .5)
	var radius := maxf(.002,cos(t * PI * .5))
	var y := lerpf(lerpf(1.56,1.716,front)+asym,1.819,crown)
	var x := side*(.110+.009*(1.0-front))*radius - .014*sin(t*PI)
	var z := cos(a)*(.118+.013*(1.0-front))*radius-.023 + .011*front*sin(t*PI)
	return Vector3(x,y,z)
