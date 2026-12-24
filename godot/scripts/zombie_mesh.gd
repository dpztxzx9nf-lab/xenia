extends RefCounted
## Builds the chunky V1 zombie parts: solid boxes and short tubes, painted with
## vertex colors so a whole limb is one mesh and one draw.

static var _paint: StandardMaterial3D


static func painted() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 1.0
		_paint.metallic = 0.0
		_paint.metallic_specular = 0.12
	return _paint


static func glow(color: Color) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.albedo_color = color
	made.emission_enabled = true
	made.emission = color
	made.emission_energy_multiplier = 2.1
	made.roughness = 1.0
	made.metallic = 0.0
	return made


static func begin() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


static func commit(tool: SurfaceTool) -> ArrayMesh:
	tool.generate_normals()
	return tool.commit()


static func box(tool: SurfaceTool, at: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY) -> void:
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var faces := [
		[Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz), Vector3.RIGHT],
		[Vector3(-hx, -hy, hz), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3.LEFT],
		[Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3.UP],
		[Vector3(-hx, -hy, hz), Vector3(hx, -hy, hz), Vector3(hx, -hy, -hz), Vector3(-hx, -hy, -hz), Vector3.DOWN],
		[Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz), Vector3.BACK],
		[Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(-hx, hy, -hz), Vector3(-hx, -hy, -hz), Vector3.FORWARD],
	]
	for face: Array in faces:
		var n: Vector3 = (turn * (face[4] as Vector3)).normalized()
		_tri(tool, at + turn * face[0], at + turn * face[1], at + turn * face[2], n, color)
		_tri(tool, at + turn * face[0], at + turn * face[2], at + turn * face[3], n, color)


static func tube(tool: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color, sides := 8, end_radius := -1.0) -> void:
	var along := b - a
	if along.length() < 0.0001:
		return
	along = along.normalized()
	var u := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var v := along.cross(u)
	var top := radius if end_radius < 0.0 else end_radius
	for i in sides:
		var d0 := u * cos(TAU * i / sides) + v * sin(TAU * i / sides)
		var d1 := u * cos(TAU * (i + 1) / sides) + v * sin(TAU * (i + 1) / sides)
		var p0 := a + d0 * radius
		var p1 := a + d1 * radius
		var p2 := b + d1 * top
		var p3 := b + d0 * top
		_tri(tool, p0, p2, p1, d0, color)
		_tri(tool, p0, p3, p2, d0, color)
		_tri(tool, a, p1, p0, -along, color)
		_tri(tool, b, p3, p2, along, color)


static func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	if (b - a).cross(c - a).dot(normal) > 0.0:
		var held := b
		b = c
		c = held
	for p: Vector3 in [a, b, c]:
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(p)
