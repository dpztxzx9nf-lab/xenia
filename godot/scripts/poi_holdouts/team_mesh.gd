extends RefCounted
## What the jobs for two look like: the battery rack with its breaker, the power cell that is carried,
## and the steel store with the doors that are pried open. All stand on y = 0 with their front to +z.

const Kit := preload("res://scripts/world_gen/props/prop_kit.gd")
const Lamp := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const YELLOW := Color("DDA22C")
const YELLOW_DEEP := Color("B98420")
const SLATE := Color("5A6673")
const SLATE_LIGHT := Color("6E7B88")
const CONTAINER := Color("5E6B52")
const CONTAINER_DEEP := Color("48533F")
const RUST := Color("7A4A33")

const CELL := Vector3(0.36, 0.28, 0.22)
const GRIPS := 0.205  # From the middle of a cell to the middle of each of its handles.
const DOCK := Vector3(-0.3, 0.86, 0.06)  # Where the cell that can be taken stands in the rack.
const LEVER := Vector3(0.36, 1.02, 0.34)
const LEVER_UP := 0.75  # Radians from level.
const RACK := Vector3(1.36, 1.62, 0.64)
const STORE := Vector3(2.0, 2.2, 1.4)
const LEAF := Vector3(0.92, 1.92, 0.05)
const OPENS := 1.95


static func _solid(root: StaticBody3D, at: Vector3, size: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position = at
	root.add_child(shape)
	return shape


static func _body(named: String) -> StaticBody3D:
	var root := StaticBody3D.new()
	root.name = named
	root.collision_layer = 1
	root.collision_mask = 0
	root.set_meta(&"surface", "metal")
	return root


# The rack

## "Cell" is the one that can be taken, "Lever" the breaker and "Status" its lamp.
static func rack() -> StaticBody3D:
	var root := _body("BatteryRack")
	_solid(root, Vector3(0, RACK.y * 0.5, 0), RACK)
	root.add_child(Kit.piece(&"team_rack", _draw_rack, 120.0))
	var held := cell()
	held.position = DOCK
	root.add_child(held)
	var lever := Node3D.new()
	lever.name = "Lever"
	lever.position = LEVER
	lever.add_child(Kit.piece(&"team_lever", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.tube(Vector3(-0.06, 0, 0), Vector3(0.06, 0, 0), 0.028, Kit.IRON, 10)
		for x: float in [-0.045, 0.045]:
			kit.worked(Vector3(x, 0, 0.09), Vector3(0.014, 0.03, 0.18), Kit.IRON, 0.004)
		kit.tube(Vector3(-0.075, 0, 0.18), Vector3(0.075, 0, 0.18), 0.019, Kit.SIGNAL, 10), 60.0))
	root.add_child(lever)
	var lamp := MeshInstance3D.new()
	lamp.name = "Status"
	var knob := CylinderMesh.new()
	knob.top_radius = 0.026
	knob.bottom_radius = 0.026
	knob.height = 0.03
	knob.radial_segments = 12
	knob.rings = 1
	lamp.mesh = knob
	lamp.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.2, 1.32, 0.325))
	lamp.visibility_range_end = 60.0
	root.add_child(lamp)
	show_rack(root, true, true)
	return root


static func show_rack(root: Node3D, has_cell: bool, up: bool, warn := false) -> void:
	root.get_node(^"Cell").visible = has_cell
	var lever := root.get_node(^"Lever") as Node3D
	var to := -LEVER_UP if up else LEVER_UP
	if not is_equal_approx(lever.rotation.x, to):
		lever.rotation.x = to
	Lamp.repaint(root.get_node(^"Status"), Color("2FBF6A") if up and not warn else Color("D93A2F"), true)


static func _draw_rack(kit: Kit) -> void:
	for z: float in [-0.24, 0.24]:
		kit.worked(Vector3(0, 0.05, z), Vector3(1.34, 0.1, 0.09), Kit.DARK, 0.01)
	kit.worked(Vector3(0, 0.12, 0), Vector3(1.32, 0.04, 0.6), Kit.IRON, 0.008)
	# The open half: a back, a side, two shelves and what keeps the cells from sliding out.
	kit.worked(Vector3(0, 0.84, -0.285), Vector3(1.32, 1.42, 0.03), SLATE, 0.008)
	kit.louvres(Vector3(-0.3, 1.36, -0.302), Vector2(0.5, 0.26), 6, SLATE_LIGHT, Basis(Vector3.UP, PI))
	for x: float in [-0.645, 0.02]:
		kit.worked(Vector3(x, 0.84, 0), Vector3(0.03, 1.42, 0.58), SLATE, 0.008)
	for y: float in [0.42, 0.84, 1.26]:
		kit.worked(Vector3(-0.31, y - 0.02, 0), Vector3(0.63, 0.035, 0.56), Kit.IRON, 0.006)
		kit.worked(Vector3(-0.31, y + 0.02, 0.27), Vector3(0.63, 0.05, 0.016), YELLOW_DEEP, 0.004)
	# Cells that are wired in and stay: two below and one on top.
	for at: Vector3 in [Vector3(-0.3, 0.14, 0.04), Vector3(-0.3, 0.44, 0.04), Vector3(-0.3, 1.28, 0.04)]:
		_draw_cell(kit, at, Vector3(0.44, 0.24, 0.3) if at.y < 1.0 else Vector3(0.44, 0.2, 0.3), SLATE_LIGHT)
		kit.rod([at + Vector3(0.12, 0.2, 0.0), at + Vector3(0.2, 0.26 if at.y < 1.0 else 0.22, -0.12), at + Vector3(0.28, 0.2, -0.22)], 0.012, Kit.RUBBER)
	# The dock: two rails and the two contacts behind.
	for x: float in [-0.13, 0.13]:
		kit.worked(Vector3(-0.3 + x, 0.85, 0.05), Vector3(0.03, 0.02, 0.36), Kit.STEEL, 0.004)
		kit.worked(Vector3(-0.3 + x, 1.0, -0.25), Vector3(0.05, 0.09, 0.05), Kit.BRASS, 0.006)
	# The breaker's cabinet.
	kit.worked(Vector3(0.345, 0.84, 0), Vector3(0.62, 1.4, 0.56), SLATE, 0.02)
	kit.worked(Vector3(0.345, 1.0, 0.285), Vector3(0.54, 0.84, 0.03), SLATE_LIGHT, 0.01)
	kit.worked(Vector3(0.345, 0.36, 0.285), Vector3(0.54, 0.34, 0.02), SLATE_LIGHT, 0.008)
	kit.louvres(Vector3(0.345, 0.36, 0.297), Vector2(0.42, 0.22), 5, SLATE)
	kit.stripes(Vector3(0.345, 0.62, 0.302), Vector2(0.5, 0.06), 8)
	kit.gauge(Vector3(0.44, 1.3, 0.3), 0.07, 0.7)
	kit.worked(Vector3(0.36, 1.02, 0.306), Vector3(0.2, 0.36, 0.016), Kit.INK, 0.006)
	kit.worked(Vector3(0.36, 1.02, 0.325), Vector3(0.16, 0.1, 0.04), Kit.IRON, 0.008)
	for y: float in [0.72, 1.3]:
		kit.hinge(Vector3(0.63, y, 0.29), 0.1)
	# A roof that sheds the rain, and the conduit that goes into the ground.
	kit.worked(Vector3(0, 1.575, 0.03), Vector3(1.42, 0.05, 0.74), SLATE_LIGHT, 0.012, Basis(Vector3.RIGHT, 0.06))
	kit.rod([Vector3(0.5, 0.5, -0.3), Vector3(0.5, 0.5, -0.37), Vector3(0.5, 0.0, -0.37)], 0.03, Kit.IRON, 8)
	kit.rod([Vector3(0.38, 0.62, -0.3), Vector3(0.38, 0.62, -0.36), Vector3(0.38, 0.0, -0.36)], 0.022, Kit.RUBBER, 8)


# The cell

## Stands on its own foot. Its handles are at its two ends.
static func cell() -> MeshInstance3D:
	var made := Kit.piece(&"team_cell", func(kit: Kit) -> void:
		kit.ground_shade = false
		_draw_cell(kit, Vector3.ZERO, CELL, YELLOW), 90.0)
	made.name = "Cell"
	return made


static func _draw_cell(kit: Kit, at: Vector3, size: Vector3, tint: Color) -> void:
	var half := size * 0.5
	kit.worked(at + Vector3(0, half.y, 0), size - Vector3(0.05, 0.03, 0.0), tint, 0.022)
	kit.worked(at + Vector3(0, 0.02, 0), Vector3(size.x, 0.04, size.z + 0.01), Kit.INK, 0.01)
	kit.worked(at + Vector3(0, size.y - 0.02, 0), Vector3(size.x, 0.045, size.z + 0.01), Kit.INK, 0.012)
	for side: float in [-1.0, 1.0]:
		var face := half.z * side
		kit.worked(at + Vector3(0, half.y, face), Vector3(size.x * 0.5, size.y * 0.42, 0.012), Kit.PALE, 0.004)
		for i in 4:
			kit.box(at + Vector3((i - 1.5) * size.x * 0.1, half.y + 0.012, face + side * 0.008), Vector3(size.x * 0.07, size.y * 0.13, 0.004), Color("2FBF6A"), Basis.IDENTITY, 0.0)
		kit.box(at + Vector3(0, half.y - size.y * 0.13, face + side * 0.008), Vector3(size.x * 0.38, 0.012, 0.004), Kit.INK, Basis.IDENTITY, 0.0)
		# A folding handle at each end.
		var end := at + Vector3(side * (half.x - 0.012), size.y * 0.66, 0)
		kit.rod([end + Vector3(0, 0, -0.065), end + Vector3(side * 0.045, 0, -0.06), end + Vector3(side * 0.045, 0, 0.06), end + Vector3(0, 0, 0.065)], 0.012, Kit.DARK, 8)
		kit.worked(at + Vector3(side * size.x * 0.24, size.y + 0.012, 0), Vector3(0.05, 0.03, 0.05), Kit.BRASS, 0.006)


# The store

## A lockable steel store. "Left" and "Right" are its doors, "Status" the lamp of its lock and
## "Shut" what is solid while they are.
static func store() -> StaticBody3D:
	var root := _body("SteelStore")
	var wall := 0.08
	_solid(root, Vector3(0, STORE.y * 0.5, -STORE.z * 0.5 + wall), Vector3(STORE.x, STORE.y, wall * 2.0))
	for side: float in [-1.0, 1.0]:
		_solid(root, Vector3(side * (STORE.x * 0.5 - wall * 0.5), STORE.y * 0.5, 0), Vector3(wall, STORE.y, STORE.z))
	_solid(root, Vector3(0, STORE.y - 0.05, 0), Vector3(STORE.x, 0.1, STORE.z))
	_solid(root, Vector3(0, 0.07, 0), Vector3(STORE.x, 0.14, STORE.z))
	_solid(root, Vector3(0, STORE.y * 0.5, STORE.z * 0.5 - 0.05), Vector3(STORE.x - 0.1, STORE.y - 0.1, 0.1)).name = "Shut"
	root.add_child(Kit.piece(&"team_store", _draw_store, 150.0))
	for side: float in [-1.0, 1.0]:
		var hinge := Node3D.new()
		hinge.name = "Left" if side < 0.0 else "Right"
		hinge.position = Vector3(side * (LEAF.x + 0.005), 0.16, STORE.z * 0.5 - 0.02)
		hinge.add_child(Kit.piece(&"team_leaf_l" if side < 0.0 else &"team_leaf_r", _draw_leaf.bind(side), 150.0))
		root.add_child(hinge)
	var lamp := MeshInstance3D.new()
	lamp.name = "Status"
	var glass := BoxMesh.new()
	glass.size = Vector3(0.14, 0.05, 0.02)
	lamp.mesh = glass
	lamp.position = Vector3(0, 2.135, STORE.z * 0.5 + 0.035)
	lamp.visibility_range_end = 80.0
	root.add_child(lamp)
	show_store(root, false, 0.0)
	return root


## `share` is how far the doors have given way. They hang open once it is 1.
static func show_store(root: Node3D, released: bool, share: float) -> void:
	var turn := OPENS if share >= 1.0 else share * 0.16
	(root.get_node(^"Left") as Node3D).rotation.y = -turn
	(root.get_node(^"Right") as Node3D).rotation.y = turn * (0.92 if share >= 1.0 else 1.0)
	(root.get_node(^"Shut") as CollisionShape3D).set_deferred(&"disabled", share >= 1.0)
	Lamp.repaint(root.get_node(^"Status"), Color("2FBF6A") if released else Color("D93A2F"), true)


static func _draw_store(kit: Kit) -> void:
	var w := STORE.x * 0.5
	var d := STORE.z * 0.5
	for x: float in [-0.7, 0.7]:
		kit.worked(Vector3(x, 0.05, 0), Vector3(0.14, 0.1, STORE.z - 0.1), Kit.DARK, 0.012)
	kit.worked(Vector3(0, 0.12, 0), Vector3(STORE.x, 0.06, STORE.z), CONTAINER_DEEP, 0.01)
	kit.worked(Vector3(0, STORE.y - 0.03, 0), Vector3(STORE.x + 0.04, 0.06, STORE.z + 0.04), CONTAINER_DEEP, 0.015)
	kit.box(Vector3(0, 1.15, -d + 0.03), Vector3(STORE.x - 0.1, 2.0, 0.04), CONTAINER, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * (w - 0.03), 1.15, 0), Vector3(0.04, 2.0, STORE.z - 0.1), CONTAINER, Basis.IDENTITY, 0.0)
		for i in 6:
			kit.worked(Vector3(side * w, 1.15, -d + 0.2 + i * 0.2), Vector3(0.045, 1.94, 0.1), CONTAINER, 0.014)
		for z: float in [-1.0, 1.0]:
			kit.worked(Vector3(side * (w - 0.03), 1.15, z * (d - 0.03)), Vector3(0.1, 2.02, 0.1), CONTAINER_DEEP, 0.012)
			for y: float in [0.13, STORE.y - 0.03]:
				kit.worked(Vector3(side * (w - 0.04), y, z * (d - 0.04)), Vector3(0.15, 0.12, 0.15), Kit.IRON, 0.012)
	for i in 9:
		kit.worked(Vector3(-0.8 + i * 0.2, 1.15, -d), Vector3(0.1, 1.94, 0.045), CONTAINER, 0.014)
	# Shelves, bare: what was on them is what flies out.
	for y: float in [0.75, 1.35]:
		kit.worked(Vector3(0, y, -0.36), Vector3(STORE.x - 0.12, 0.03, 0.5), Kit.IRON, 0.006)
		kit.worked(Vector3(0, y - 0.01, -0.1), Vector3(STORE.x - 0.12, 0.05, 0.02), Kit.DARK, 0.004)
	# The frame round the doors, the lock over them and where water has run down.
	kit.worked(Vector3(0, STORE.y - 0.09, d - 0.02), Vector3(STORE.x - 0.08, 0.09, 0.08), CONTAINER_DEEP, 0.01)
	kit.worked(Vector3(0, STORE.y - 0.075, d + 0.02), Vector3(0.3, 0.11, 0.06), Kit.INK, 0.01)
	kit.rod([Vector3(0.15, STORE.y - 0.07, d + 0.02), Vector3(0.5, STORE.y - 0.06, d + 0.03), Vector3(w - 0.03, STORE.y - 0.1, d + 0.03), Vector3(w + 0.03, 1.2, d - 0.03), Vector3(w + 0.03, 0.1, d - 0.03)], 0.014, Kit.RUBBER)


static func _draw_leaf(kit: Kit, side: float) -> void:
	kit.ground_shade = false
	var mid := -side * LEAF.x * 0.5
	kit.worked(Vector3(mid, LEAF.y * 0.5, 0), LEAF, CONTAINER, 0.012)
	for i in 4:
		kit.worked(Vector3(mid + (i - 1.5) * 0.2, LEAF.y * 0.5, 0.03), Vector3(0.1, LEAF.y - 0.2, 0.03), CONTAINER, 0.012)
	kit.worked(Vector3(mid, 0.06, 0.028), Vector3(LEAF.x, 0.1, 0.02), RUST, 0.006)
	# Two locking bars with their cams and handles.
	for x: float in [0.3, 0.68]:
		var at := -side * x
		kit.tube(Vector3(at, 0.04, 0.075), Vector3(at, LEAF.y - 0.04, 0.075), 0.016, Kit.STEEL, 8)
		for y: float in [0.1, 0.7, 1.3, LEAF.y - 0.1]:
			kit.worked(Vector3(at, y, 0.06), Vector3(0.07, 0.05, 0.05), Kit.IRON, 0.008)
		kit.worked(Vector3(at - side * 0.09, 0.98, 0.09), Vector3(0.2, 0.035, 0.018), Kit.IRON, 0.005)
	for y: float in [0.25, 0.95, 1.65]:
		kit.hinge(Vector3(0, y, 0.02), 0.13)
	# Bent and bright along the edge where somebody has tried before.
	kit.worked(Vector3(-side * (LEAF.x - 0.02), 1.02, 0.03), Vector3(0.03, 0.22, 0.012), Kit.STEEL, 0.004)
	kit.worked(Vector3(-side * (LEAF.x - 0.02), 0.72, 0.03), Vector3(0.025, 0.1, 0.012), RUST, 0.004)
