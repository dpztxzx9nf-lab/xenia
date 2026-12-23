extends "res://scripts/arena_depot.gd"
## Survival skins keep the Depot's nav, upgrades, shutters, loot, extraction and relay contracts.

const GRID := Color("C9EA78")
const GRID_DARK := Color("304747")
const GRID_STEEL := Color("536A66")
const DOCK_BLUE := Color("294B60")
const DOCK_CREAM := Color("DDDCC5")
const DOCK_RED := Color("D36D4D")
const WATERLINE := Color("36D7D6")

var map_id: String = "substation"

var _bake_queued := false


func rebake() -> void:
	# The engine registers newly added/freed shutter collision on physics
	# frames. Bake once the actual shell is settled, coalescing door changes.
	if _region == null or _bake_queued:
		return
	_bake_queued = true
	_bake_after_physics.call_deferred()


func _bake_after_physics() -> void:
	if not is_inside_tree():
		_bake_queued = false
		return
	await get_tree().physics_frame
	await get_tree().physics_frame
	_bake_queued = false
	if is_inside_tree() and is_instance_valid(_region):
		super.rebake()


func _lights() -> void:
	super._lights()
	for child in get_children():
		if child is OmniLight3D:
			child.light_color = Color("D8F3AC") if map_id == "substation" else Color("9BD7FF")
			child.light_energy *= 0.98
		elif child is WorldEnvironment:
			child.environment.ambient_light_color = Color("B8D2BD") if map_id == "substation" else Color("AECDE9")
	for child in get_children():
		if child is DirectionalLight3D:
			child.light_color = Color("FFF0BE") if map_id == "substation" else Color("DBEAFF")


func _dock() -> void:
	match map_id:
		"substation":
			_switchyard()
		"drydock":
			_shipyard()
		_:
			super._dock()


func _bay() -> void:
	# Reuse existing divider, openings and side-bay cover. Distinct wall fixtures
	# keep the two maintained routes and all mission coordinates intact.
	super._bay()
	if map_id == "substation":
		_sign("TRANSFORMER BANK / B", Vector3(17.8, 4.3, -2.5), -90.0, 78, GRID)
		for z: float in [-4.8, -1.5, 1.5, 5.0, 8.0]:
			_box(Vector3(18.68, 4.8, z), Vector3(0.12, 0.22, 1.8), GRID, false, true)
	elif map_id == "drydock":
		_sign("DOCK 02 / REPAIR BAY", Vector3(18.2, 4.35, -2.3), -90.0, 76, WATERLINE)
		for z: float in [-5.0, 0.0, 5.0, 10.0]:
			_box(Vector3(18.67, 1.2, z), Vector3(0.12, 0.20, 3.50), WATERLINE)


func _switchyard() -> void:
	# L-shaped cover to the north and low switchgear on the west approach.
	_transformer(Vector3(2.85, 0.0, -8.65), Vector3(3.0, 2.1, 3.75), 0.0)
	_transformer(Vector3(-10.8, 0.0, -0.4), Vector3(2.55, 1.85, 3.15), PI * 0.5)
	_switchgear(Vector3(-10.6, 0.0, 8.4), 3.6, 0.0)
	_switchgear(Vector3(3.8, 0.0, 10.3), 2.7, PI * 0.5)
	_box(Vector3(-1.6, 0.47, -11.5), Vector3(2.8, 0.94, 0.72), GRID_DARK, true)
	_box(Vector3(-1.6, 0.98, -11.5), Vector3(2.83, 0.13, 0.76), GRID)
	# Finned bus bars, feed conduits and continuous lime identification strips.
	for x in [1.48, 2.82, 4.17]:
		_segment(Vector3(x, 4.85, -10.5), Vector3(x, 4.85, -2.0), 0.055, Color("9FC485"))
		for z in [-10.5, -2.0]:
			_segment(Vector3(x, 4.85, z), Vector3(x, 5.34, z), 0.09, GRID_STEEL)
	for i in 4:
		_box(Vector3(-8.4 + i * 0.56, 0.023, 8.50), Vector3(0.33, 0.016, 3.55), GRID.darkened(0.32))
	for z in range(-14, 14, 3):
		_box(Vector3(5.55, 0.026, float(z)), Vector3(0.10, 0.02, 1.90), GRID)
	_sign("SUBSTATION 04", Vector3(-0.7, 4.33, -16.84), 0.0, 124, GRID)
	_sign("HIGH VOLTAGE", Vector3(-16.4, 3.98, 0.45), 90.0, 90, GRID)
	_sign("SWITCHGEAR", Vector3(-10.60, 2.02, 9.14), 0.0, 58, GRID)


func _transformer(at: Vector3, size: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	_box(at + Vector3.UP * 0.14, Vector3(size.x + 0.25, 0.26, size.z + 0.30), GRID_DARK).basis = turn
	_slab(at + Vector3.UP * (size.y * 0.5 + 0.21), size, turn, GRID_STEEL)
	for side in [-1.0, 1.0]:
		for i in 10:
			var z := (float(i) / 9.0 - 0.5) * size.z * 0.91
			var fin := Vector3(side * (size.x * 0.51), size.y * 0.52 + 0.23, z)
			_box(at + turn * fin, Vector3(0.26, size.y * 0.73, 0.12), GRID_DARK).basis = turn
		_box(at + turn * Vector3(side * (size.x * 0.51 + 0.04), size.y * 0.73 + 0.21, 0), Vector3(0.11, 0.12, size.z + 0.04), GRID, false, true).basis = turn
	for z in [-0.84, 0.0, 0.84]:
		var cap := at + turn * Vector3(0.0, size.y + 0.46, z)
		_cylinder(cap, 0.12, 0.5, Color("B5B38B"))
		for y in [-0.17, -0.04, 0.09, 0.22]:
			_cylinder(cap + Vector3.UP * y, 0.23, 0.06, GRID_DARK)
		_cylinder(cap + Vector3.UP * 0.29, 0.105, 0.09, GRID, true)


func _switchgear(at: Vector3, length: float, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	_slab(at + Vector3.UP * 0.66, Vector3(length, 1.32, 0.93), turn, GRID_DARK)
	_box(at + Vector3.UP * 1.37, Vector3(length + 0.05, 0.10, 1.03), GRID_STEEL).basis = turn
	for i in 4:
		var x := (float(i) - 1.5) * length * 0.24
		_box(at + turn * Vector3(x, 0.77, 0.48), Vector3(length * 0.207, 0.86, 0.025), GRID_STEEL).basis = turn
		_box(at + turn * Vector3(x + 0.07, 1.02, 0.503), Vector3(length * 0.17, 0.09, 0.03), GRID, false, true).basis = turn
		_box(at + turn * Vector3(x - 0.17, 0.78, 0.508), Vector3(0.06, 0.26, 0.04), GRID_DARK).basis = turn


func _shipyard() -> void:
	# One long hull creates two parallel lanes; a low lift and winch break
	# the sightline on the west. Preserved mission spots stay clear.
	_hull(Vector3(2.15, 0.0, -9.4))
	_winch(Vector3(-10.6, 0.0, 8.25))
	_slab(Vector3(-12.1, 0.56, 1.4), Vector3(0.92, 1.12, 3.10), Basis(Vector3.UP, deg_to_rad(22.0)), DOCK_BLUE)
	_box(Vector3(-12.1, 1.15, 1.4), Vector3(0.98, 0.11, 3.25), DOCK_RED).rotation_degrees.y = 22.0
	_box(Vector3(3.1, 0.6, 13.1), Vector3(2.65, 1.2, 0.72), DOCK_BLUE, true)
	_box(Vector3(3.1, 1.23, 13.1), Vector3(2.67, 0.10, 0.78), DOCK_CREAM)
	# Overhead crane and suspended lifting block are above all combat routes.
	for z in [-13.2, 0.6]:
		_box(Vector3(1.25, 5.35, z), Vector3(10.95, 0.27, 0.35), DOCK_RED)
	for x in [-3.55, 6.05]:
		_box(Vector3(x, 5.35, -6.3), Vector3(0.32, 0.28, 14.2), DOCK_RED)
	_box(Vector3(1.65, 4.92, -8.4), Vector3(1.25, 0.48, 0.55), DOCK_CREAM)
	_segment(Vector3(1.65, 4.80, -8.4), Vector3(1.65, 3.55, -8.4), 0.035, DOCK_BLUE)
	_box(Vector3(1.65, 3.50, -8.4), Vector3(0.27, 0.21, 0.26), DOCK_RED)
	for z in range(-15, -4, 2):
		for x in [-0.48, 5.4]:
			_box(Vector3(x, 0.026, float(z)), Vector3(0.115, 0.02, 1.15), WATERLINE)
	_sign("DRYDOCK 07", Vector3(-0.4, 4.42, -16.86), 0.0, 132, WATERLINE)
	_sign("HULL SERVICE", Vector3(2.3, 4.42, -0.1), 0.0, 75, DOCK_CREAM)


func _hull(at: Vector3) -> void:
	# Faceted actual hull rather than a boat-shaped painted box.
	var stations := [
		Vector2(-5.0, 0.62), Vector2(-4.0, 1.60), Vector2(1.65, 1.60),
		Vector2(3.33, 0.98), Vector2(4.36, 0.05),
	]
	_hull_side(at, stations, 0.46, 1.26, 0.59, 1.0, DOCK_BLUE)
	_hull_side(at, stations, 1.26, 1.37, 1.0, 1.025, DOCK_RED)
	_hull_side(at, stations, 1.37, 1.68, 1.025, 1.01, DOCK_CREAM)
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in stations.size() - 1:
		var a: Vector2 = stations[i]
		var b: Vector2 = stations[i + 1]
		_quad(top, Vector3(-a.y, 1.68, a.x), Vector3(-b.y, 1.68, b.x), Vector3(b.y, 1.68, b.x), Vector3(a.y, 1.68, a.x))
	top.generate_normals()
	_ship_mesh(top.commit(), at, Color("8E9996"))
	_solid(at + Vector3(0, 0.82, -1.1), Vector3(3.1, 1.64, 6.0), Basis.IDENTITY, self)
	_solid(at + Vector3(0, 0.81, 2.2), Vector3(2.35, 1.62, 1.35), Basis.IDENTITY, self)
	_solid(at + Vector3(0, 0.78, 3.25), Vector3(1.23, 1.56, 1.0), Basis.IDENTITY, self)
	for z in [-3.25, 0.65, 2.30]:
		_box(at + Vector3(0.0, 0.35, z), Vector3(3.64, 0.64, 0.30), DOCK_RED)
	_box(at + Vector3(0, 2.05, -1.22), Vector3(1.65, 0.72, 1.68), DOCK_CREAM, true)
	_box(at + Vector3(0, 2.49, -1.25), Vector3(1.85, 0.19, 1.90), DOCK_BLUE)
	_box(at + Vector3(0, 2.20, -0.36), Vector3(1.35, 0.25, 0.06), WATERLINE, false, true)
	for x in [-0.835, 0.835]:
		_box(at + Vector3(x, 2.20, -1.19), Vector3(0.045, 0.25, 1.0), DOCK_BLUE)


func _hull_side(at: Vector3, stations: Array, lower: float, upper: float, a_width: float, b_width: float, color: Color) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		for i in stations.size() - 1:
			var a: Vector2 = stations[i]
			var b: Vector2 = stations[i + 1]
			var lo_a := Vector3(a.y * side * a_width, lower, a.x)
			var lo_b := Vector3(b.y * side * a_width, lower, b.x)
			var up_a := Vector3(a.y * side * b_width, upper, a.x)
			var up_b := Vector3(b.y * side * b_width, upper, b.x)
			if side < 0.0:
				_quad(tool, lo_a, lo_b, up_b, up_a)
			else:
				_quad(tool, lo_a, up_a, up_b, lo_b)
	for i in [0, stations.size() - 1]:
		var p: Vector2 = stations[i]
		_quad(tool, Vector3(-p.y * a_width, lower, p.x), Vector3(p.y * a_width, lower, p.x), Vector3(p.y * b_width, upper, p.x), Vector3(-p.y * b_width, upper, p.x))
	tool.generate_normals()
	_ship_mesh(tool.commit(), at, color)


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for v: Vector3 in [a, b, c, a, c, d]:
		tool.add_vertex(v)


func _ship_mesh(model: Mesh, at: Vector3, color: Color) -> void:
	var body := MeshInstance3D.new()
	var material := _paint(color, false).duplicate() as StandardMaterial3D
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	body.material_override = material
	body.mesh = model
	body.position = at
	add_child(body)


func _winch(at: Vector3) -> void:
	_box(at + Vector3.UP * 0.26, Vector3(3.2, 0.51, 2.35), DOCK_BLUE, true)
	for x in [-1.12, 1.12]:
		var support := _box(at + Vector3(x, 0.86, 0), Vector3(0.38, 1.1, 1.2), DOCK_RED, true)
		support.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_segment(at + Vector3(-1.3, 1.13, 0), at + Vector3(1.3, 1.13, 0), 0.18, DOCK_BLUE)
	for x in [-0.63, -0.45, -0.27, -0.09, 0.09, 0.27, 0.45, 0.63]:
		_segment(at + Vector3(x - 0.075, 1.13, 0), at + Vector3(x + 0.075, 1.13, 0), 0.47, DOCK_CREAM.darkened(0.22))


func _cylinder(at: Vector3, radius: float, height: float, color: Color, luminous: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	shape.radial_segments = 10
	shape.rings = 1
	node.mesh = shape
	node.material_override = _paint(color, luminous)
	node.position = at
	add_child(node)
	return node


func _segment(a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var distance := a.distance_to(b)
	if distance < 0.001:
		return
	var mesh := _cylinder(a.lerp(b, 0.5), radius, distance, color)
	mesh.quaternion = Quaternion(Vector3.UP, (b - a).normalized())

