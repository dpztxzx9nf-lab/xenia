extends RefCounted
## Bold, clean shapes for the open-world gun range, time-trial gates and quarantine yard.
## Flat saturated V1 colour, no outlines. Scoreboards, gates and siren strobes sit above AgX.

const WorldGrade := preload("res://scripts/world_grade.gd")

const CONCRETE := Color("A5A49B")
const CONCRETE_DARK := Color("7F7E79")
const ASPHALT := Color("40434B")
const STEEL := Color("8A939C")
const STEEL_DARK := Color("3A424C")
const NAVY := Color("28466E")
const CREAM := Color("E9E4D6")
const RED := Color("D93A2F")
const AMBER := Color("FFB03A")
const GOLD := Color("F7B317")
const TEAL := Color("1C9A9C")
const GREEN := Color("3DCF7A")
const ORANGE := Color("F07F2A")
const RUST := Color("A9502C")
const CHAR := Color("2A2D33")
const SAND := Color("E2A468")
const WHITE := Color("F7F4EA")
const LED := Color("5CE1FF")

const GLOW_BOARD := 2.4
const GLOW_GATE := 2.6
const GLOW_STROBE := 3.2
const GLOW_LED := 2.2


static func paint(tint: Color, glow := false, energy := GLOW_LED) -> StandardMaterial3D:
	var skin := Boot.matte(tint)
	if glow:
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.emission_enabled = true
		skin.emission = WorldGrade.hot(tint)
		skin.emission_energy_multiplier = energy
	return skin


static func box(into: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false, energy := GLOW_LED) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow, energy)
	into.add_child(piece)
	return piece


static func drum(into: Node3D, at: Vector3, radius: float, tall: float, tint: Color, glow := false, energy := GLOW_LED) -> MeshInstance3D:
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


static func solid(into: Node3D, at: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = at
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	into.add_child(body)
	return body


static func slab(into: Node3D, at: Vector3, size: Vector3, tint: Color) -> StaticBody3D:
	var body := solid(into, at, size)
	box(body, Vector3.ZERO, size, tint)
	return body


static func post(into: Node3D, at: Vector3, tall: float, tint: Color, radius := 0.08) -> void:
	drum(into, at + Vector3.UP * tall * 0.5, radius, tall, tint)
	solid(into, at + Vector3.UP * tall * 0.5, Vector3(radius * 2.2, tall, radius * 2.2))


static func fence_run(into: Node3D, from: Vector3, to: Vector3, tall := 2.4) -> void:
	var span := to - from
	var length := span.length()
	if length < 0.2:
		return
	var mid := (from + to) * 0.5
	var yaw := atan2(span.x, span.z)
	var posts := maxi(2, int(ceil(length / 2.4)) + 1)
	for i in posts:
		var t := float(i) / float(posts - 1)
		post(into, from.lerp(to, t), tall, STEEL_DARK, 0.07)
	for rail_y: float in [0.35, tall * 0.5, tall - 0.12]:
		var rail := box(into, mid + Vector3.UP * rail_y, Vector3(0.05, 0.05, length), STEEL)
		rail.rotation.y = yaw
	var mesh := box(into, mid + Vector3.UP * tall * 0.5, Vector3(0.03, tall - 0.2, length), Color("6D7985"))
	mesh.rotation.y = yaw
	var wall := solid(into, mid + Vector3.UP * tall * 0.5, Vector3(0.12, tall, length))
	wall.rotation.y = yaw


static func kiosk(into: Node3D, at: Vector3, tint: Color, title: String) -> Node3D:
	var root := Node3D.new()
	root.position = at
	into.add_child(root)
	slab(root, Vector3(0, 0.55, 0), Vector3(0.72, 1.1, 0.42), STEEL_DARK)
	box(root, Vector3(0, 1.18, 0.18), Vector3(0.62, 0.38, 0.06), tint, true, GLOW_LED)
	box(root, Vector3(0, 0.22, 0), Vector3(0.86, 0.16, 0.56), CONCRETE_DARK)
	label(root, title, Vector3(0, 1.52, 0.12), 28, CREAM)
	return root


static func gate(into: Node3D, at: Vector3, yaw: float, tint: Color, title: String, wide := 3.4, tall := 3.2) -> Node3D:
	var root := Node3D.new()
	root.position = at
	root.rotation.y = yaw
	into.add_child(root)
	var half := wide * 0.5
	for side: float in [-1.0, 1.0]:
		slab(root, Vector3(side * half, tall * 0.5, 0), Vector3(0.28, tall, 0.28), tint)
		box(root, Vector3(side * half, tall + 0.12, 0.16), Vector3(0.22, 0.22, 0.08), tint, true, GLOW_GATE)
	box(root, Vector3(0, tall + 0.08, 0), Vector3(wide + 0.4, 0.28, 0.28), tint, true, GLOW_GATE)
	label(root, title, Vector3(0, tall + 0.42, 0.08), 32, WHITE)
	return root


static func ring(into: Node3D, at: Vector3, tint: Color, radius := 1.35) -> Node3D:
	var root := Node3D.new()
	root.position = at
	into.add_child(root)
	var hoop := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - 0.08
	mesh.outer_radius = radius
	mesh.rings = 16
	mesh.ring_segments = 12
	hoop.mesh = mesh
	hoop.rotation.x = PI * 0.5
	hoop.material_override = paint(tint, true, GLOW_GATE)
	root.add_child(hoop)
	return root


static func label(into: Node3D, text: String, at: Vector3, size: int, tint: Color) -> Label3D:
	var tag := Label3D.new()
	tag.text = text
	tag.font_size = size
	tag.modulate = tint
	tag.outline_size = 0
	tag.position = at
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	into.add_child(tag)
	return tag


static func glow_energy(piece: MeshInstance3D) -> float:
	if piece == null or piece.material_override == null:
		return 0.0
	return (piece.material_override as StandardMaterial3D).emission_energy_multiplier
