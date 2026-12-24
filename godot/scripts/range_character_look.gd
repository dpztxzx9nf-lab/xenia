extends RefCounted
## Range-only cosmetics for the original Quaternius body and rig.

const BODY_SHADER := preload("res://shaders/range_character.gdshader")
const SHOE_SHADER := preload("res://shaders/range_shoe.gdshader")
const EYE := """shader_type spatial;
render_mode specular_disabled;
uniform vec3 iris : source_color;
varying vec3 at;
void vertex() { at = normalize(VERTEX); }
void fragment() {
	// The head faces +Z. The top of the iris sits under the lid.
	float ring = length(at.xy - vec2(0.0, 0.05));
	float edge = fwidth(ring);
	vec3 c = mix(iris, vec3(0.90, 0.89, 0.87), smoothstep(0.50 - edge, 0.50 + edge, ring));
	ALBEDO = mix(vec3(0.02), c, smoothstep(0.24 - edge, 0.24 + edge, ring));
	ROUGHNESS = 0.9;
}
"""
const ROOT := "res://mockup_assets/range_character/"

static func apply(body: Node, skel: Skeleton3D, slim: bool) -> bool:
	if skel == null:
		return false
	var profile := "female" if slim else "male"
	var name_contains := "superhero_" + profile
	var dest: MeshInstance3D
	for node in body.find_children("*", "MeshInstance3D", true, false):
		if String(node.name).to_lower() == name_contains:
			dest = node as MeshInstance3D
			break
	if dest == null:
		return false
	var mesh := load(ROOT + profile + ".res") as ArrayMesh
	if mesh == null or mesh.get_surface_count() != 2:
		return false
	dest.mesh = mesh
	for slot in range(2):
		var material := ShaderMaterial.new()
		material.shader = BODY_SHADER
		material.set_shader_parameter("small_body", slim)
		material.set_shader_parameter("shell", slot == 1)
		material.set_shader_parameter("skin_color", Color("DDA27C") if slim else Color("B8815F"))
		var shirt := Boot.player_shirt
		if not Boot.range_shirt_chosen and shirt.is_equal_approx(Boot.SHIRT):
			shirt = Color("A74936" if slim else "278198")
		var trousers := Boot.player_pants
		if not Boot.range_pants_chosen and trousers.is_equal_approx(Boot.PANTS):
			trousers = Color("40505E" if slim else "3C444C")
		material.set_shader_parameter("shirt_color", shirt)
		material.set_shader_parameter("canvas_color", trousers)
		dest.set_surface_override_material(slot, material)
	for side in [-1.0, 1.0]:
		_add_shoe(skel, side, slim)
	_add_hair(skel, slim)
	_add_eyes(body, skel, slim)
	return true

## The stock eyes are one flat dark colour. These have a white, an iris and a pupil.
static func _add_eyes(body: Node, sk: Skeleton3D, slim: bool) -> void:
	for node in body.find_children("*", "MeshInstance3D", true, false):
		if String(node.name).to_lower() == "eyes":
			node.hide()
	var head := _rest_frame(sk, "Head")
	var ball := SphereMesh.new()
	ball.radius = .0165 if slim else .0150
	ball.height = ball.radius * 2.0
	ball.radial_segments = 20
	ball.rings = 10
	var shader := Shader.new()
	shader.code = EYE
	var look := ShaderMaterial.new()
	look.shader = shader
	look.set_shader_parameter("iris", Color("4F6B4A") if slim else Color("5A3B24"))
	for side in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = ball
		eye.material_override = look
		eye.position = Vector3(side * .0345, 1.6560, .0591) if slim else Vector3(side * .0338, 1.6986, .0659)
		head.add_child(eye)

static func _rest_frame(sk: Skeleton3D, bone_name: String) -> Node3D:
	var attach := BoneAttachment3D.new()
	attach.bone_name = bone_name
	sk.add_child(attach)
	var frame := Node3D.new()
	frame.transform = sk.get_bone_global_rest(sk.find_bone(bone_name)).affine_inverse()
	attach.add_child(frame)
	return frame

static func _add_hair(sk: Skeleton3D, slim: bool) -> void:
	var head := _rest_frame(sk,"Head")
	var top := (1.774 if slim else 1.819)
	var hair := Color("39261F") if slim else Color("29241F")
	_hair(head, slim, top, hair)

static func _hair(frame: Node3D, slim: bool, top: float, color: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(104):
		var a := TAU * i / 104.0
		var b := TAU * (i+1) / 104.0
		for j in range(15):
			var u := float(j)/15.0
			var v := float(j+1)/15.0
			for p in [_hair_pt(a,u,slim,top),_hair_pt(b,u,slim,top),_hair_pt(a,v,slim,top),_hair_pt(b,u,slim,top),_hair_pt(b,v,slim,top),_hair_pt(a,v,slim,top)]:
				st.add_vertex(p)
	_finish_shape(frame, st, color)
	if slim:
		_rounded_piece(frame,Vector3(.005,top-.112,-.133),Vector3(.113,.101,.096),.043,color)
		_rounded_piece(frame,Vector3(.003,top-.127,-.117),Vector3(.074,.016,.071),.007,Color("A87F5D"))

static func _hair_pt(a: float, t: float, slim: bool, top: float) -> Vector3:
	var front := smoothstep(-.51,.51,cos(a))
	# Swept from a side parting: the fringe is longer on one side.
	var wave := sin(a+.3) * front
	var base := top - lerpf(.190 if slim else .146,.068 if slim else .058,front) + .016 * wave
	var shell := maxf(.004,pow(cos(t * PI * .5),.82))
	# Broad locks that run back from the hairline and close up at the crown.
	var lock := sin(a*13.0 + t*2.6 + wave*1.4) * (1.0 - t) * smoothstep(0.0,.12,t)
	shell *= 1.0 + .026 * lock
	var crown := top + (.022 if slim else .024)
	var x := sin(a)*(.097 if slim else .094)*shell - sin(t*PI) * .005
	var z := cos(a)*(.114 if slim else .112)*shell-.025 + .016 * sin(t*PI)*front
	var y := lerpf(base,crown,sin(t*PI*.5)) + .004 * lock
	return Vector3(x,y,z)

static func _finish_shape(frame: Node3D, st: SurfaceTool, color: Color) -> void:
	st.index()
	st.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = st.commit()
	var mat := Boot.matte(color)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	part.material_override = mat
	frame.add_child(part)

static func _add_shoe(sk: Skeleton3D, side: float, slim: bool) -> void:
	var attach := BoneAttachment3D.new()
	attach.bone_name = "foot_l" if side > 0 else "foot_r"
	sk.add_child(attach)
	var fit := Node3D.new()
	var rest := sk.get_bone_global_rest(sk.find_bone(attach.bone_name))
	fit.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, Vector3(rest.origin.x, 0.0, 0.0))
	attach.add_child(fit)
	var ranges := [
		Vector4(-.159, .023, .092, .014),
		Vector4(-.147, .047, .135, -.004),
		Vector4(-.085, .056, .143, -.014),
		Vector4(-.006, .058, .121, -.014),
		Vector4(.083, .067, .067, -.014),
		Vector4(.122, .057, .050, -.010),
		Vector4(.141, .032, .033, .000),
		Vector4(.146, .009, .019, .010),
	]
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var material := ShaderMaterial.new()
	material.shader = SHOE_SHADER
	material.set_shader_parameter("uppers", Color("3C4D56") if slim else Color("333D43"))
	material.set_shader_parameter("rubber", Color("BAB3A2"))
	mesh.set_material(material)
	for section in ranges.size() - 1:
		for i in range(32):
			var p := _boot_point(ranges[section], i, slim)
			var q := _boot_point(ranges[section], i+1, slim)
			var r := _boot_point(ranges[section+1], i, slim)
			var s := _boot_point(ranges[section+1], i+1, slim)
			for v: Vector3 in [p,q,r,q,s,r]:
				mesh.add_vertex(v)
	for j in [0,ranges.size() - 1]:
		var edge: Vector4 = ranges[j]
		for i in range(32):
			var mid := Vector3(0.0,(edge.z+edge.w)*.5,edge.x*.94)
			mesh.add_vertex(mid)
			mesh.add_vertex(_boot_point(edge, i+1 if j == 0 else i, slim))
			mesh.add_vertex(_boot_point(edge, i if j == 0 else i+1, slim))
	mesh.index()
	mesh.generate_normals()
	var part := MeshInstance3D.new()
	part.mesh = mesh.commit()
	fit.add_child(part)

static func _boot_point(section: Vector4, i: int, slim: bool) -> Vector3:
	var theta := TAU * i / 32.0
	var u := cos(theta)
	var v := sin(theta)
	var yy := lerpf(section.w, section.z, (signf(v) * pow(absf(v), .59) + 1.0) * .5)
	var resolution := .93 if slim else 1.0
	return Vector3(signf(u) * pow(absf(u), .63) * section.y * resolution, yy * resolution, section.x * .94)

static func _rounded_piece(frame: Node3D, at: Vector3, size: Vector3, radius: float, color: Color) -> void:
	var cube := BoxMesh.new()
	cube.size = size
	cube.subdivide_width = 5
	cube.subdivide_height = 5
	cube.subdivide_depth = 5
	var arrays := cube.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var inner := size * 0.5 - Vector3.ONE * radius
	for i in points.size():
		var p := points[i]
		var corner := p.clamp(-inner, inner)
		var normal := (p-corner).normalized()
		points[i] = corner + normal * radius
		normals[i] = normal
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = Boot.matte(color)
	part.material_override.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	frame.add_child(part)
	part.position = at
