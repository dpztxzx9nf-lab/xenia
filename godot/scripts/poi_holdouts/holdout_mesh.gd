extends RefCounted
## Grounded holdout generator, worklight mast and the unlocked supply crate.
## The generator is one shared mesh with the light of the world on it.

const WorldTag := preload("res://scripts/hud/world_tag.gd")
const MapKit := preload("res://scripts/map_kit.gd")
const Shapes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Camp := preload("res://scripts/world_gen/props/camp_shapes.gd")

const WARM := Color("FFE3A3")
const RED := Color("D93A2F")
const GREEN := Color("2FBF6A")
const GLOW := 1.55
# The light tower. Safety yellow gone a little dull, over dark steel.
const HOOD := Color("D9A02B")
const HOOD_LIGHT := Color("E0AC3C")
const HOOD_DEEP := Color("B9831F")
const DARK := Color("33373C")
const IRON := Color("6E767D")
const PALE := Color("C9CDCB")
const TYRE := Color("26262A")
const RUST := Color("7A4A33")
const SIGNAL := Color("C8402F")
const PANEL := Vector3(0.36, 0.76, 0.4)
const MAST := Vector2(-0.55, -0.24)  # Where it stands, x and z.


## A towed light tower: a diesel in a hood on two wheels, with four lamps on its mast. "Status"
## is the lamp on its panels and "Flood" the glass of the lamps.
static func generator() -> Node3D:
	var root := Node3D.new()
	root.name = "HoldoutGenerator"
	root.add_child(Shapes._shape(&"light_tower", _draw_tower))
	root.add_child(_lamp_glass())
	root.add_child(_status())
	WorldTag.over(root, "", Vector3(0, 1.75, 0)).name = "Title"
	var body := StaticBody3D.new()
	body.name = "Solid"
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface", "metal")
	for part: Array in [[Vector3(0, 0.62, 0), Vector3(1.62, 1.1, 0.86)], [Vector3(MAST.x, 1.7, MAST.y), Vector3(0.14, 1.3, 0.14)]]:
		var shape := CollisionShape3D.new()
		var block := BoxShape3D.new()
		block.size = part[1]
		shape.shape = block
		shape.position = part[0]
		body.add_child(shape)
	root.add_child(body)
	return root


## One lamp on each panel.
static func _status() -> MeshInstance3D:
	var lamps := MeshInstance3D.new()
	lamps.name = "Status"
	var tool := SurfaceTool.new()
	var knob := CylinderMesh.new()
	knob.top_radius = 0.028
	knob.bottom_radius = 0.028
	knob.height = 0.03
	knob.radial_segments = 12
	knob.rings = 1
	for turn: float in [0.0, PI]:
		tool.append_from(knob, 0, Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), PANEL + Vector3(0.17, 0.09, 0.02)))
	lamps.mesh = tool.commit()
	return lamps


## The glass of all four lamps is one piece, since they burn together.
static func _lamp_glass() -> MeshInstance3D:
	var glass := MeshInstance3D.new()
	glass.name = "Flood"
	var tool := SurfaceTool.new()
	var pane := BoxMesh.new()
	pane.size = Vector3(0.2, 0.13, 0.012)
	for spot in _heads():
		tool.append_from(pane, 0, spot * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.066)))
	glass.mesh = tool.commit()
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return glass


static func _heads() -> Array[Transform3D]:
	var all: Array[Transform3D] = []
	for i in 4:
		var side := i - 1.5
		all.append(Transform3D(Basis.from_euler(Vector3(0.42, side * 0.3, 0)), Vector3(MAST.x + side * 0.27, 2.36, MAST.y + 0.07 - absf(side) * 0.02)))
	return all


static func _draw_tower(kit: MapKit) -> void:
	# The frame, its drawbar and the legs that hold it level.
	for z: float in [-0.36, 0.36]:
		kit.box(Vector3(0, 0.3, z), Vector3(1.6, 0.08, 0.07), DARK, Basis.IDENTITY, 0.008)
		kit.tube(Vector3(-0.78, 0.3, z), Vector3(-1.2, 0.28, 0), 0.028, DARK, 6)
	kit.box(Vector3(-1.23, 0.29, 0), Vector3(0.14, 0.07, 0.08), IRON, Basis.IDENTITY, 0.01)
	kit.tube(Vector3(-1.16, 0.06, 0), Vector3(-1.16, 0.52, 0), 0.022, IRON, 8)
	kit.box(Vector3(-1.16, 0.02, 0), Vector3(0.16, 0.03, 0.16), IRON, Basis.IDENTITY, 0.004)
	for x: float in [-0.7, 0.74]:
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(x, 0.03, side * 0.45), Vector3(x, 0.44, side * 0.45), 0.02, IRON, 6)
			kit.box(Vector3(x, 0.02, side * 0.45), Vector3(0.13, 0.03, 0.13), IRON, Basis.IDENTITY, 0.004)
	# Wheels under mudguards.
	kit.tube(Vector3(0.1, 0.22, -0.4), Vector3(0.1, 0.22, 0.4), 0.025, DARK, 6)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(0.1, 0.22, side * 0.4), Vector3(0.1, 0.22, side * 0.54), 0.22, TYRE, 18)
		kit.tube(Vector3(0.1, 0.22, side * 0.535), Vector3(0.1, 0.22, side * 0.55), 0.125, PALE, 14)
		kit.tube(Vector3(0.1, 0.22, side * 0.55), Vector3(0.1, 0.22, side * 0.57), 0.04, DARK, 8)
		kit.box(Vector3(0.1, 0.475, side * 0.485), Vector3(0.5, 0.025, 0.17), DARK, Basis.IDENTITY, 0.008)
		for end: float in [-1.0, 1.0]:
			kit.box(Vector3(0.1 + end * 0.285, 0.42, side * 0.485), Vector3(0.025, 0.14, 0.17), DARK, Basis(Vector3.BACK, end * 0.5), 0.006)
	# The hood, with a lid that overhangs it and doors on both sides.
	kit.box(Vector3(0, 0.7, 0), Vector3(1.42, 0.72, 0.76), HOOD, Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, 1.08, 0), Vector3(1.48, 0.07, 0.82), HOOD_DEEP, Basis.IDENTITY, 0.025)
	kit.box(Vector3(0, 0.39, 0), Vector3(1.46, 0.1, 0.8), DARK, Basis.IDENTITY, 0.015)
	for side: float in [-1.0, 1.0]:
		for x: float in [-0.36, 0.36]:
			kit.box(Vector3(x, 0.74, side * 0.383), Vector3(0.64, 0.54, 0.02), HOOD_LIGHT, Basis.IDENTITY, 0.006)
		kit.box(Vector3(-0.08, 0.72, side * 0.4), Vector3(0.03, 0.12, 0.025), IRON, Basis.IDENTITY, 0.004)
		# Louvres, where the engine breathes.
		for i in 6:
			kit.box(Vector3(side * -0.36, 0.56 + i * 0.066, side * 0.398), Vector3(0.4, 0.018, 0.035), DARK, Basis(Vector3.RIGHT, side * 0.5), 0.0)
	# The radiator at one end.
	kit.box(Vector3(0.715, 0.72, 0), Vector3(0.02, 0.5, 0.56), DARK, Basis.IDENTITY, 0.004)
	for i in 8:
		kit.box(Vector3(0.73, 0.52 + i * 0.058, 0), Vector3(0.018, 0.014, 0.54), IRON, Basis.IDENTITY, 0.0)
	# The same panel on both sides: a gauge, three breakers and the switch.
	for turn: float in [0.0, PI]:
		kit.frame = Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		kit.box(PANEL, Vector3(0.48, 0.34, 0.03), DARK, Basis.IDENTITY, 0.01)
		kit.tube(PANEL + Vector3(-0.14, 0.07, 0.01), PANEL + Vector3(-0.14, 0.07, 0.026), 0.058, PALE, 14)
		kit.box(PANEL + Vector3(-0.128, 0.085, 0.029), Vector3(0.05, 0.008, 0.004), SIGNAL, Basis(Vector3.BACK, 0.8), 0.0)
		for i in 3:
			kit.box(PANEL + Vector3(-0.03 + i * 0.06, 0.07, 0.022), Vector3(0.034, 0.07, 0.02), IRON, Basis.IDENTITY, 0.004)
		for i in 3:
			kit.tube(PANEL + Vector3(-0.15 + i * 0.1, -0.08, 0.01), PANEL + Vector3(-0.15 + i * 0.1, -0.08, 0.03), 0.034, IRON, 10)
		kit.box(PANEL + Vector3(0.17, -0.07, 0.035), Vector3(0.03, 0.09, 0.045), SIGNAL, Basis(Vector3.RIGHT, -0.4), 0.006)
	kit.frame = Transform3D.IDENTITY
	# Exhaust with its rain cap, filler cap and the eye it is lifted by.
	kit.tube(Vector3(0.5, 1.1, -0.2), Vector3(0.5, 1.2, -0.2), 0.055, IRON, 10)
	kit.tube(Vector3(0.5, 1.2, -0.2), Vector3(0.5, 1.42, -0.2), 0.034, RUST, 10)
	kit.box(Vector3(0.52, 1.44, -0.2), Vector3(0.09, 0.012, 0.08), RUST, Basis(Vector3.BACK, 0.5), 0.0)
	kit.tube(Vector3(0.26, 1.1, 0.24), Vector3(0.26, 1.14, 0.24), 0.05, DARK, 10)
	kit.box(Vector3(0.0, 1.15, 0), Vector3(0.05, 0.08, 0.02), IRON, Basis.IDENTITY, 0.004)
	# The mast slides out of itself, with its winch at the foot and the cable up its side.
	kit.box(Vector3(MAST.x, 0.98, MAST.y), Vector3(0.12, 1.3, 0.12), IRON, Basis.IDENTITY, 0.012)
	kit.box(Vector3(MAST.x, 1.86, MAST.y), Vector3(0.08, 0.7, 0.08), PALE, Basis.IDENTITY, 0.01)
	kit.box(Vector3(MAST.x, 1.62, MAST.y), Vector3(0.15, 0.05, 0.15), DARK, Basis.IDENTITY, 0.008)
	kit.tube(Vector3(MAST.x - 0.09, 1.26, MAST.y), Vector3(MAST.x - 0.17, 1.26, MAST.y), 0.05, DARK, 10)
	kit.tube(Vector3(MAST.x - 0.18, 1.26, MAST.y), Vector3(MAST.x - 0.18, 1.38, MAST.y), 0.01, IRON, 6)
	for i in 5:
		var low := Vector3(MAST.x + 0.075 + 0.02 * (i % 2), 1.3 + i * 0.2, MAST.y + 0.05)
		kit.tube(low, Vector3(MAST.x + 0.075 + 0.02 * ((i + 1) % 2), 1.5 + i * 0.2, MAST.y + 0.05), 0.011, TYRE, 5)
	kit.tube(Vector3(MAST.x - 0.52, 2.24, MAST.y), Vector3(MAST.x + 0.52, 2.24, MAST.y), 0.025, IRON, 8)
	for head in _heads():
		kit.box(head.origin, Vector3(0.24, 0.17, 0.11), DARK, head.basis, 0.02)
		kit.box(head * Vector3(0, 0.09, 0.075), Vector3(0.24, 0.012, 0.06), DARK, head.basis, 0.0)
		kit.box(Vector3(head.origin.x, 2.26, MAST.y), Vector3(0.03, 0.08, 0.03), IRON, Basis.IDENTITY, 0.0)


static func crate() -> Node3D:
	var root := StaticBody3D.new()
	root.name = "HoldoutCrate"
	root.collision_layer = 1
	root.collision_mask = 0
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Shapes.CRATE_SIZE
	shape.shape = block
	shape.position.y = block.size.y * 0.5
	root.add_child(shape)
	root.add_child(Shapes.crate())
	root.set_meta(&"surface", "metal")
	root.add_to_group("loot")
	return root


## The lid swings up and stays open, and the lamp goes out.
static func open_crate(root: Node3D) -> void:
	root.remove_from_group("loot")
	Shapes.open_lid(root.get_node(^"Crate"))
	root.get_node(^"Crate/BeaconLed").hide()


## Sandbags and a boarded barricade round a generator. The front and the crate stay open.
static func nest(at: Vector3, which: int) -> Node3D:
	var root := Node3D.new()
	root.name = "HoldoutNest%d" % which
	root.position = at
	_cover(root, Camp.wood_barricade(), Vector3(0.0, 0.0, -2.55), 0.0, Vector3(2.2, 1.3, 0.52))
	_cover(root, Camp.wood_barricade(), Vector3(-2.75, 0.0, -0.35), 90.0, Vector3(2.2, 1.3, 0.52))
	_bags(root, Vector3(2.55, 0.0, -1.35), 90.0)
	return root


static func _cover(into: Node3D, mesh: MeshInstance3D, at: Vector3, yaw: float, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.y = deg_to_rad(yaw)
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface", "wood")
	mesh.visibility_range_end = 140.0
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	body.add_child(shape)
	into.add_child(body)


static func _bags(into: Node3D, at: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	body.position = at
	body.rotation.y = deg_to_rad(yaw)
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"surface", "dirt")
	var bags := MeshInstance3D.new()
	var tool := SurfaceTool.new()
	var bag := SphereMesh.new()
	bag.radius = 0.22
	bag.height = 0.28
	bag.radial_segments = 8
	bag.rings = 4
	for course in 3:
		for k in 4 - course % 2:
			var spot := Vector3((k - 1.5 + 0.5 * (course % 2)) * 0.42, 0.14 + course * 0.22, 0.0)
			tool.append_from(bag, 0, Transform3D(Basis.IDENTITY, spot))
	bags.mesh = tool.commit()
	bags.visibility_range_end = 140.0
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Camp.BAG
	paint.roughness = 0.92
	bags.material_override = paint
	body.add_child(bags)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 0.85, 0.48)
	shape.shape = box
	shape.position.y = 0.42
	body.add_child(shape)
	into.add_child(body)


static func set_running(root: Node3D, on: bool) -> void:
	if root == null:
		return
	var status := root.get_node_or_null("Status") as MeshInstance3D
	var flood := root.get_node_or_null("Flood") as MeshInstance3D
	Kit.repaint(status, GREEN if on else RED, true)
	Kit.repaint(flood, WARM, on)
	if flood:
		(flood.material_override as StandardMaterial3D).emission_energy_multiplier = GLOW if on else 0.2
