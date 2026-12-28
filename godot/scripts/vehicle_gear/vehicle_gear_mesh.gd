extends RefCounted
## Bold V1 steel for the winch, the ram bar and the roof floodlight bar.
## Flat saturated colour, no outlines. LED lenses glow over WorldGrade.GLOW_FROM.

const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Tubes := preload("res://scripts/vehicles/vehicle_mesh.gd")

const STEEL := Color("AAB4BC")
const STEEL_DARK := Color("4A535C")
const IRON := Color("2B2A33")
const YELLOW := Color("E2B02A")
const CABLE := Color("8A939C")
const TIMBER := Color("A8713F")
const TIMBER_DARK := Color("714A2E")
const LED := Color("FFF4D6")
const LENS_OFF := Color("3A3F46")
const CRATE := Color("C47A2A")
const CRATE_DARK := Color("8A4E18")
const PALLET := Color("B08958")

const LED_GLOW := 2.4
const LED_LOW := 1.45


static func paint(tint: Color, glow := false, energy := LED_GLOW) -> StandardMaterial3D:
	var skin := Kit.paint(tint, glow)
	if glow:
		skin.emission_energy_multiplier = energy
	return skin


static func box(into: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false, energy := LED_GLOW) -> MeshInstance3D:
	var piece := Kit.box(into, at, size, tint, glow)
	if glow:
		piece.material_override = paint(tint, true, energy)
	return piece


static func drum(into: Node3D, at: Vector3, radius: float, tall: float, tint: Color) -> MeshInstance3D:
	return Kit.drum(into, at, radius, tall, tint)


static func winch_drum() -> Node3D:
	var root := Node3D.new()
	root.name = "WinchDrum"
	box(root, Vector3(0, 0.08, 0), Vector3(0.28, 0.16, 0.22), STEEL_DARK)
	var spool := drum(root, Vector3(0, 0.18, 0), 0.07, 0.18, STEEL)
	spool.rotation.z = PI * 0.5
	spool.name = "Spool"
	box(root, Vector3(0, 0.18, -0.12), Vector3(0.08, 0.08, 0.06), YELLOW)
	return root


static func ram_bar(nose: float, half: float) -> Node3D:
	var root := Node3D.new()
	root.name = "RamBar"
	var z := -nose - 0.12
	box(root, Vector3(0, 0.48, z), Vector3(half * 2.05, 0.14, 0.16), STEEL)
	box(root, Vector3(0, 0.72, z + 0.04), Vector3(half * 1.85, 0.1, 0.12), STEEL)
	box(root, Vector3(0, 0.36, z - 0.08), Vector3(half * 1.15, 0.22, 0.28), STEEL_DARK)
	box(root, Vector3(0, 0.34, z - 0.22), Vector3(half * 0.72, 0.16, 0.18), YELLOW)
	for x: float in [-half * 0.72, half * 0.72]:
		box(root, Vector3(x, 0.58, z + 0.18), Vector3(0.1, 0.52, 0.1), STEEL_DARK)
		box(root, Vector3(x, 0.28, z + 0.08), Vector3(0.12, 0.12, 0.22), IRON)
	return root


## What a dirt bike has room for: a hoop of tube on each side of the engine, bolted to the frame.
static func crash_bars() -> Node3D:
	var root := Node3D.new()
	root.name = "CrashBars"
	var kit := Tubes.new()
	for side: float in [-1.0, 1.0]:
		kit.pipe([Vector3(side * 0.05, 0.74, -0.35), Vector3(side * 0.25, 0.66, -0.31), Vector3(side * 0.29, 0.50, -0.22), Vector3(side * 0.24, 0.37, -0.12), Vector3(side * 0.09, 0.345, -0.06)], 0.015, STEEL)
		kit.tube(Vector3(side * 0.275, 0.49, -0.225), Vector3(side * 0.285, 0.59, -0.27), 0.021, YELLOW, 12)
	var coat := ShaderMaterial.new()
	coat.shader = preload("res://scripts/vehicles/vehicle_paint.gdshader")
	kit.single(root, coat, "Hoops")
	return root


static func floodlight_bar(half: float, roof: float) -> Node3D:
	var root := Node3D.new()
	root.name = "RoofFloodlightBar"
	root.position = Vector3(0, roof, 0.08)
	box(root, Vector3(0, 0.04, 0), Vector3(half * 1.55, 0.08, 0.18), IRON)
	box(root, Vector3(0, 0.1, 0), Vector3(half * 1.62, 0.06, 0.22), STEEL_DARK)
	for x: float in [-half * 0.62, -half * 0.22, half * 0.22, half * 0.62]:
		var lens := box(root, Vector3(x, 0.1, -0.12), Vector3(0.16, 0.1, 0.06), LENS_OFF)
		lens.name = "Lens%d" % int((x + half) * 10.0)
	for x: float in [-half * 0.7, half * 0.7]:
		box(root, Vector3(x, -0.04, 0.02), Vector3(0.08, 0.12, 0.08), STEEL)
	return root


static func cable_mesh() -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.name = "WinchCableMesh"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.018
	mesh.bottom_radius = 0.018
	mesh.height = 1.0
	mesh.radial_segments = 8
	piece.mesh = mesh
	piece.material_override = paint(CABLE)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return piece


static func hook() -> Node3D:
	var root := Node3D.new()
	root.name = "WinchHook"
	box(root, Vector3(0, 0, 0), Vector3(0.06, 0.06, 0.14), STEEL)
	box(root, Vector3(0, -0.05, 0.08), Vector3(0.04, 0.1, 0.04), STEEL_DARK)
	return root


static func salvage_crate() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "SalvageCrate"
	body.mass = 180.0
	body.linear_damp = 1.4
	body.angular_damp = 2.2
	body.add_to_group("hookable")
	body.add_to_group("salvage_cargo")
	body.set_meta(&"hookable", true)
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(1.15, 0.85, 0.95)
	shape.shape = block
	shape.position.y = 0.52
	body.add_child(shape)
	box(body, Vector3(0, 0.12, 0), Vector3(1.25, 0.1, 1.05), PALLET)
	box(body, Vector3(0, 0.54, 0), Vector3(1.12, 0.78, 0.92), CRATE)
	box(body, Vector3(0, 0.54, 0), Vector3(1.16, 0.12, 0.96), CRATE_DARK)
	box(body, Vector3(0, 0.96, 0), Vector3(0.22, 0.08, 0.22), STEEL)
	return body


static func winch_anchor() -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "WinchAnchor"
	body.add_to_group("hookable")
	body.add_to_group("winch_anchor")
	body.set_meta(&"hookable", true)
	body.set_meta(&"surface", "wood")
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(0.28, 1.7, 0.28)
	shape.shape = block
	shape.position.y = 0.85
	body.add_child(shape)
	box(body, Vector3(0, 0.85, 0), Vector3(0.26, 1.7, 0.26), TIMBER)
	box(body, Vector3(0, 1.62, 0), Vector3(0.42, 0.12, 0.42), TIMBER_DARK)
	var ring := drum(body, Vector3(0, 1.18, 0.16), 0.07, 0.05, STEEL)
	ring.rotation.x = PI * 0.5
	ring.name = "HookRing"
	return body


static func sparks() -> GPUParticles3D:
	var bits := GPUParticles3D.new()
	bits.name = "RamSparks"
	bits.emitting = false
	bits.one_shot = true
	bits.amount = 18
	bits.lifetime = 0.35
	bits.explosiveness = 0.92
	var mat := ParticleProcessMaterial.new()
	mat.direction = Vector3(0, 0.4, 1)
	mat.spread = 48.0
	mat.initial_velocity_min = 2.4
	mat.initial_velocity_max = 6.5
	mat.gravity = Vector3(0, -9.0, 0)
	mat.scale_min = 0.04
	mat.scale_max = 0.09
	mat.color = Color("FFE08A")
	bits.process_material = mat
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.04, 0.04, 0.08)
	bits.draw_pass_1 = mesh
	return bits
