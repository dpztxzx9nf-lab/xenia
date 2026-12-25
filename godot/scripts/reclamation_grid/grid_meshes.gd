extends RefCounted
## Physical Reclamation Grid kit: breaker cabinets, fuse boxes, warning beacons, repeater
## masts, rail-switch stands, overhead line indicators and market-dock platforms.

const IRON := Color("4A5158")
const IRON_DARK := Color("2C3238")
const CONCRETE := Color("6A7076")
const WOOD := Color("8A5A32")
const CREAM := Color("E9E4D6")
const RED := Color("D93A2F")
const GREEN := Color("2FBF6A")
const AMBER := Color("FFB03A")
const GOLD := Color("F7B317")
const COPPER := Color("B87333")
const WARM := Color("FFE3A3")
const STEEL := Color("AAB4BC")


static func paint(tint: Color, glow := false) -> StandardMaterial3D:
	var skin := Boot.matte(tint)
	if glow:
		skin.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		skin.emission_enabled = true
		skin.emission = tint
		skin.emission_energy_multiplier = 1.55
	return skin


static func box(into: Node3D, at: Vector3, size: Vector3, tint: Color, glow := false) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow)
	into.add_child(piece)
	return piece


static func drum(into: Node3D, at: Vector3, radius: float, tall: float, tint: Color, glow := false) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = tall
	mesh.radial_segments = 12
	piece.mesh = mesh
	piece.position = at
	piece.material_override = paint(tint, glow)
	into.add_child(piece)
	return piece


static func solid(root: Node3D, size: Vector3, at := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.name = "Solid"
	var holder := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	holder.shape = shape
	holder.position = at + Vector3(0, size.y * 0.5, 0)
	body.add_child(holder)
	root.add_child(body)


static func beacon(into: Node3D, at: Vector3) -> MeshInstance3D:
	var lamp := drum(into, at, 0.11, 0.18, RED, true)
	lamp.name = "Beacon"
	return lamp


static func indicator(into: Node3D, at: Vector3) -> MeshInstance3D:
	var lamp := box(into, at, Vector3(0.16, 0.16, 0.08), RED, true)
	lamp.name = "Indicator"
	return lamp


static func set_live(lamp: MeshInstance3D, on: bool) -> void:
	if lamp == null:
		return
	lamp.material_override = paint(GREEN if on else RED, true)


static func substation() -> Node3D:
	var root := Node3D.new()
	root.name = "TownSubstation"
	box(root, Vector3(0, 0.08, 0), Vector3(4.6, 0.16, 3.4), CONCRETE)
	box(root, Vector3(-1.15, 1.05, -0.2), Vector3(1.5, 1.9, 1.2), IRON)
	drum(root, Vector3(1.15, 1.15, -0.15), 0.55, 2.1, IRON_DARK)
	drum(root, Vector3(1.15, 2.28, -0.15), 0.18, 0.22, COPPER)
	# Breaker panel and fuse box the player actually uses.
	var panel := box(root, Vector3(-1.15, 1.15, 0.46), Vector3(0.72, 0.92, 0.08), IRON_DARK)
	panel.name = "Breaker"
	box(root, Vector3(-1.15, 1.42, 0.52), Vector3(0.18, 0.28, 0.06), CREAM)
	var fuse := box(root, Vector3(-0.42, 0.72, 0.46), Vector3(0.38, 0.52, 0.1), IRON)
	fuse.name = "FuseBox"
	indicator(root, Vector3(-0.92, 1.62, 0.52))
	beacon(root, Vector3(0.0, 2.55, 1.35))
	drum(root, Vector3(0.0, 1.25, 1.35), 0.06, 2.4, WOOD)
	# Overhead line indicator over the yard.
	box(root, Vector3(0.0, 3.15, -1.35), Vector3(3.4, 0.06, 0.06), STEEL)
	drum(root, Vector3(-1.6, 1.55, -1.35), 0.07, 3.1, WOOD)
	drum(root, Vector3(1.6, 1.55, -1.35), 0.07, 3.1, WOOD)
	solid(root, Vector3(4.6, 2.4, 3.4))
	return root


static func repeater() -> Node3D:
	var root := Node3D.new()
	root.name = "RadioRepeater"
	box(root, Vector3(0, 0.07, 0), Vector3(1.8, 0.14, 1.8), CONCRETE)
	drum(root, Vector3(0, 3.1, 0), 0.09, 6.1, STEEL)
	box(root, Vector3(0.42, 5.55, 0), Vector3(0.08, 0.7, 0.7), IRON)
	box(root, Vector3(-0.55, 0.85, 0.2), Vector3(0.7, 1.4, 0.55), IRON_DARK)
	var panel := box(root, Vector3(-0.55, 0.95, 0.5), Vector3(0.42, 0.55, 0.06), IRON)
	panel.name = "Breaker"
	indicator(root, Vector3(-0.55, 1.28, 0.54))
	beacon(root, Vector3(0, 6.25, 0))
	solid(root, Vector3(1.8, 2.2, 1.8))
	return root


static func rail_switch() -> Node3D:
	var root := Node3D.new()
	root.name = "RailSwitch"
	box(root, Vector3(0, 0.08, 0), Vector3(1.6, 0.16, 1.4), CONCRETE)
	box(root, Vector3(0, 0.7, 0), Vector3(0.28, 1.2, 0.28), IRON)
	var lever := box(root, Vector3(0.28, 1.15, 0), Vector3(0.55, 0.08, 0.08), CREAM)
	lever.name = "Breaker"
	indicator(root, Vector3(0, 1.42, 0.18))
	beacon(root, Vector3(0, 1.72, 0))
	box(root, Vector3(0, 2.35, 0), Vector3(1.8, 0.05, 0.05), STEEL)
	solid(root, Vector3(1.6, 1.8, 1.4))
	return root


static func market_dock() -> Node3D:
	var root := Node3D.new()
	root.name = "OutpostMarketDock"
	box(root, Vector3(0, 0.12, 0), Vector3(6.4, 0.24, 4.2), WOOD)
	box(root, Vector3(-2.4, 0.7, 1.4), Vector3(1.1, 1.1, 1.1), WOOD)
	box(root, Vector3(-1.1, 0.55, 1.45), Vector3(0.9, 0.8, 0.9), Color("C4B48A"))
	box(root, Vector3(2.3, 1.4, -1.3), Vector3(0.18, 2.6, 0.18), IRON)
	box(root, Vector3(1.5, 2.55, -1.3), Vector3(1.8, 0.12, 0.12), IRON)
	drum(root, Vector3(2.6, 1.55, 1.5), 0.07, 2.9, WOOD)
	var lamp := drum(root, Vector3(2.6, 3.05, 1.5), 0.16, 0.18, WARM, true)
	lamp.name = "DockLamp"
	indicator(root, Vector3(0.0, 1.15, 1.95))
	solid(root, Vector3(6.4, 1.2, 4.2))
	return root


static func street_lamp() -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = WARM
	lamp.omni_range = 11.0
	lamp.light_energy = 0.0
	lamp.name = "TownFeed"
	return lamp
