extends RefCounted
## Cork job boards, hangout games and compound furniture.
## Flat saturated V1 colour, no outlines. The amber lamp and the radio dial sit above AgX.

const WorldGrade := preload("res://scripts/world_grade.gd")

const WOOD := Color("8A5A32")
const WOOD_DARK := Color("5A3A20")
const WOOD_LIGHT := Color("C4925A")
const STEEL := Color("8A939C")
const STEEL_DARK := Color("3A424C")
const IRON := Color("4A5158")
const CORK := Color("C4A06A")
const PAPER := Color("EFE4C8")
const CREAM := Color("E9E4D6")
const INK := Color("FFF4D6")
const AMBER := Color("FFB03A")
const GOLD := Color("F7B317")
const ORANGE := Color("E86A1A")
const RED := Color("C43A2A")
const GREEN := Color("2F9A4A")
const NAVY := Color("243044")
const RUBBER := Color("1C1F24")
const CANVAS := Color("C4B48A")
const COPPER := Color("B86A32")
const STEAM := Color("E8EEF2")

const LAMP_GLOW := 2.15
const DIAL_GLOW := 1.85
const HOOP_GLOW := 1.45


static func paint(tint: Color, glow := false, energy := LAMP_GLOW) -> StandardMaterial3D:
	var skin := Boot.matte(tint)
	if glow:
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.emission_enabled = true
		skin.emission = WorldGrade.hot(tint)
		skin.emission_energy_multiplier = energy
	return skin


static func box(into: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false, energy := LAMP_GLOW) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow, energy)
	into.add_child(piece)
	return piece


static func drum(into: Node3D, at: Vector3, radius: float, tall: float, tint: Color, glow := false, energy := LAMP_GLOW) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = tall
	mesh.radial_segments = 12
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow, energy)
	into.add_child(piece)
	return piece


static func ball(into: Node3D, at: Vector3, radius: float, tint: Color, glow := false, energy := LAMP_GLOW) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow, energy)
	into.add_child(piece)
	return piece


static func solid(into: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = at
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	into.add_child(body)
	return body


static func plate(text: String, at: Vector3) -> Label3D:
	var plate := Label3D.new()
	plate.text = text
	plate.font_size = 42
	plate.pixel_size = 0.007
	plate.position = at
	plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	plate.modulate = WorldGrade.hot(INK, 1.25)
	plate.outline_size = 0
	plate.visibility_range_end = 48.0
	return plate


static func lamp_energy(root: Node3D) -> float:
	var lamp := root.get_node_or_null(^"AmberLamp") as MeshInstance3D
	if lamp == null or lamp.material_override == null:
		return 0.0
	return (lamp.material_override as StandardMaterial3D).emission_energy_multiplier


static func dial_energy(root: Node3D) -> float:
	var dial := root.get_node_or_null(^"RadioDial") as MeshInstance3D
	if dial == null or dial.material_override == null:
		return 0.0
	return (dial.material_override as StandardMaterial3D).emission_energy_multiplier


static func job_board() -> Node3D:
	var root := Node3D.new()
	root.name = "JobBoard"
	box(root, Vector3(-0.72, 0.92, 0.0), Vector3(0.12, 1.84, 0.12), WOOD_DARK)
	box(root, Vector3(0.72, 0.92, 0.0), Vector3(0.12, 1.84, 0.12), WOOD_DARK)
	box(root, Vector3(0.0, 0.08, 0.0), Vector3(1.72, 0.16, 0.42), STEEL_DARK)
	box(root, Vector3(0.0, 1.62, 0.0), Vector3(1.78, 1.22, 0.1), WOOD)
	box(root, Vector3(0.0, 1.62, 0.06), Vector3(1.58, 1.04, 0.04), CORK)
	box(root, Vector3(-0.38, 1.86, 0.09), Vector3(0.52, 0.34, 0.02), PAPER)
	box(root, Vector3(0.34, 1.78, 0.09), Vector3(0.5, 0.3, 0.02), Color("F4E8C4"))
	box(root, Vector3(-0.08, 1.42, 0.09), Vector3(0.62, 0.28, 0.02), Color("E8D7A8"))
	box(root, Vector3(0.42, 1.38, 0.09), Vector3(0.4, 0.26, 0.02), PAPER)
	box(root, Vector3(0.0, 2.38, 0.0), Vector3(1.86, 0.1, 0.18), STEEL)
	drum(root, Vector3(0.0, 2.52, 0.12), 0.05, 0.18, IRON)
	var lamp := ball(root, Vector3(0.0, 2.42, 0.18), 0.09, AMBER, true, LAMP_GLOW)
	lamp.name = "AmberLamp"
	var light := OmniLight3D.new()
	light.name = "BoardLight"
	light.light_color = AMBER
	light.light_energy = 2.2
	light.omni_range = 6.4
	light.shadow_enabled = false
	light.position = Vector3(0.0, 2.42, 0.22)
	root.add_child(light)
	root.add_child(plate("JOB BOARD", Vector3(0.0, 2.18, 0.1)))
	solid(root, Vector3(0.0, 1.15, 0.0), Vector3(1.8, 2.3, 0.36))
	return root


static func basketball_hoop() -> Node3D:
	var root := Node3D.new()
	root.name = "BasketballHoop"
	box(root, Vector3(0.0, 1.55, -0.08), Vector3(0.12, 3.1, 0.12), STEEL_DARK)
	box(root, Vector3(0.0, 3.18, 0.02), Vector3(1.2, 0.82, 0.08), CREAM)
	box(root, Vector3(0.0, 3.18, 0.07), Vector3(0.46, 0.34, 0.02), ORANGE)
	drum(root, Vector3(0.0, 2.92, 0.28), 0.23, 0.04, ORANGE, true, HOOP_GLOW)
	box(root, Vector3(0.0, 0.08, 0.0), Vector3(0.7, 0.16, 0.7), STEEL)
	solid(root, Vector3(0.0, 1.55, -0.08), Vector3(0.16, 3.1, 0.16))
	var board := solid(root, Vector3(0.0, 3.18, 0.02), Vector3(1.2, 0.82, 0.1))
	board.name = "Backboard"
	var rim := Area3D.new()
	rim.name = "Swish"
	rim.position = Vector3(0.0, 2.78, 0.28)
	rim.monitoring = true
	rim.monitorable = false
	var hole := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.2
	cyl.height = 0.28
	hole.shape = cyl
	rim.add_child(hole)
	root.add_child(rim)
	root.add_child(plate("HOOP", Vector3(0.0, 3.72, 0.08)))
	return root


static func dartboard() -> Node3D:
	var root := Node3D.new()
	root.name = "Dartboard"
	box(root, Vector3(0.0, 1.58, 0.0), Vector3(0.72, 0.72, 0.08), WOOD_DARK)
	drum(root, Vector3(0.0, 1.58, 0.05), 0.3, 0.05, CREAM)
	drum(root, Vector3(0.0, 1.58, 0.07), 0.2, 0.04, GREEN)
	drum(root, Vector3(0.0, 1.58, 0.09), 0.1, 0.035, RED)
	drum(root, Vector3(0.0, 1.58, 0.11), 0.035, 0.03, GOLD, true, DIAL_GLOW)
	var board := solid(root, Vector3(0.0, 1.58, 0.04), Vector3(0.74, 0.74, 0.12))
	board.name = "Board"
	root.add_child(plate("DARTS", Vector3(0.0, 2.08, 0.08)))
	return root


static func boombox() -> Node3D:
	var root := Node3D.new()
	root.name = "Boombox"
	box(root, Vector3(0.0, 0.28, 0.0), Vector3(0.72, 0.42, 0.32), NAVY)
	box(root, Vector3(-0.22, 0.3, 0.16), Vector3(0.2, 0.2, 0.04), RUBBER)
	box(root, Vector3(0.22, 0.3, 0.16), Vector3(0.2, 0.2, 0.04), RUBBER)
	box(root, Vector3(0.0, 0.52, 0.0), Vector3(0.28, 0.06, 0.08), STEEL)
	var dial := drum(root, Vector3(0.18, 0.3, 0.17), 0.05, 0.03, AMBER, true, DIAL_GLOW)
	dial.name = "RadioDial"
	dial.rotation.x = PI * 0.5
	solid(root, Vector3(0.0, 0.28, 0.0), Vector3(0.74, 0.44, 0.34))
	root.add_child(plate("RADIO", Vector3(0.0, 0.68, 0.08)))
	return root


static func camp_chair() -> Node3D:
	var root := Node3D.new()
	root.name = "CampChair"
	box(root, Vector3(-0.22, 0.22, -0.18), Vector3(0.06, 0.44, 0.06), WOOD_DARK)
	box(root, Vector3(0.22, 0.22, -0.18), Vector3(0.06, 0.44, 0.06), WOOD_DARK)
	box(root, Vector3(-0.22, 0.22, 0.18), Vector3(0.06, 0.44, 0.06), WOOD_DARK)
	box(root, Vector3(0.22, 0.22, 0.18), Vector3(0.06, 0.44, 0.06), WOOD_DARK)
	box(root, Vector3(0.0, 0.46, 0.0), Vector3(0.56, 0.08, 0.5), CANVAS)
	box(root, Vector3(0.0, 0.78, -0.22), Vector3(0.56, 0.56, 0.08), CANVAS)
	solid(root, Vector3(0.0, 0.28, 0.0), Vector3(0.58, 0.56, 0.52))
	return root


static func coffee_station() -> Node3D:
	var root := Node3D.new()
	root.name = "CoffeeStation"
	box(root, Vector3(0.0, 0.42, 0.0), Vector3(0.7, 0.84, 0.46), WOOD)
	box(root, Vector3(0.0, 0.88, 0.0), Vector3(0.76, 0.08, 0.5), WOOD_LIGHT)
	drum(root, Vector3(-0.12, 1.08, 0.0), 0.1, 0.32, COPPER)
	drum(root, Vector3(-0.12, 1.26, 0.0), 0.11, 0.05, STEEL)
	box(root, Vector3(0.18, 0.98, 0.06), Vector3(0.12, 0.14, 0.12), CREAM)
	solid(root, Vector3(0.0, 0.46, 0.0), Vector3(0.72, 0.92, 0.48))
	root.add_child(plate("COFFEE", Vector3(0.0, 1.48, 0.08)))
	return root


static func basketball() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Ball"
	body.mass = 0.62
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.bounce = 0.72
	body.physics_material_override.friction = 0.55
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	var draw := MeshInstance3D.new()
	draw.mesh = mesh
	draw.material_override = paint(ORANGE)
	body.add_child(draw)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.12
	shape.shape = sphere
	body.add_child(shape)
	return body


static func dart() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Dart"
	body.mass = 0.04
	body.contact_monitor = true
	body.max_contacts_reported = 4
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.bounce = 0.05
	var shaft := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.008
	mesh.bottom_radius = 0.012
	mesh.height = 0.16
	shaft.mesh = mesh
	shaft.rotation.x = PI * 0.5
	shaft.material_override = paint(STEEL)
	body.add_child(shaft)
	ball(body, Vector3(0.0, 0.0, 0.09), 0.012, GOLD)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(0.03, 0.03, 0.18)
	shape.shape = box_shape
	body.add_child(shape)
	return body
