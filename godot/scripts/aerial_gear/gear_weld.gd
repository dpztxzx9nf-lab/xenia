extends RefCounted
## Welds simple shapes into one mesh with a surface for each paint, so a whole drone or canopy
## costs a handful of draws.

var _tools: Dictionary[Material, SurfaceTool] = {}


## Flat paint. `glow` over 1.2 blooms.
static func paint(tint: Color, glow := 0.0, rough := 0.75) -> StandardMaterial3D:
	var coat := StandardMaterial3D.new()
	coat.albedo_color = tint
	coat.roughness = rough
	coat.metallic_specular = 0.3
	if glow > 0.0:
		coat.emission_enabled = true
		coat.emission = tint
		coat.emission_energy_multiplier = glow
	return coat


func add(shape: Mesh, coat: Material, at := Transform3D.IDENTITY) -> void:
	tool_for(coat).append_from(shape, 0, at)


func tool_for(coat: Material) -> SurfaceTool:
	if not _tools.has(coat):
		var fresh := SurfaceTool.new()
		fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[coat] = fresh
	return _tools[coat]


func box(coat: Material, size: Vector3, at: Vector3, turn := Basis.IDENTITY) -> void:
	var shape := BoxMesh.new()
	shape.size = size
	add(shape, coat, Transform3D(turn, at))


## Stands along y unless turned.
func tube(coat: Material, radius: float, long: float, at: Vector3, turn := Basis.IDENTITY, top := -1.0, sides := 12) -> void:
	var shape := CylinderMesh.new()
	shape.bottom_radius = radius
	shape.top_radius = radius if top < 0.0 else top
	shape.height = long
	shape.radial_segments = sides
	shape.rings = 1
	add(shape, coat, Transform3D(turn, at))


## A tube from one point to another.
func strut(coat: Material, from: Vector3, to: Vector3, radius: float, sides := 6) -> void:
	var way := to - from
	var long := way.length()
	if long < 0.001:
		return
	var y := way / long
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	tube(coat, radius, long, (from + to) * 0.5, Basis(x, y, x.cross(y)), -1.0, sides)


func done(title: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for coat in _tools:
		_tools[coat].commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, coat)
	var part := MeshInstance3D.new()
	part.name = title
	part.mesh = mesh
	return part
