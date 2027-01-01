extends RefCounted
## What stands at the places of "The Gate": Tom Adair's helmet with the picture in it and his tags, the
## gate of a farm that is gone, and the bag that he kept for Wren. story_props.gd asks for them. `on` is
## its node, with +z in front and y = 0 for the floor.

const Kit := preload("res://scripts/map_kit.gd")
const Towns := preload("res://scripts/missions/town_props.gd")

const OLIVE := Color("5A6043")
const DARK := Color("262A2D")
const STEEL := Color("A9B1B5")
const PAPER := Color("E6DFC9")
const WOOD := Color("83786A")
const PALE := Color("9C907D")
const LEATHER := Color("5B3A26")
const BRASS := Color("B8924A")
const RUST := Color("7C4A30")
const CARVED := Color("3A322A")

const POST := Vector3(0, 0, -0.62)  # The one that the gate hangs on. What is buried lies before it.
const WIDE := 3.4  # To the other post.


## It lies on its crown, with the strap over the edge and the picture tucked into the webbing.
static func leave_helmet(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		var tilt := Basis(Vector3.RIGHT, 0.35)
		for i in 5:
			# A bowl of five rings, open to the top.
			var low := [0.05, 0.1, 0.125, 0.138, 0.142][i] as float
			var high := [0.1, 0.125, 0.138, 0.142, 0.15][i] as float
			kit.tube(tilt * Vector3(0, i * 0.034, 0) + Vector3(0, 0.005, 0), tilt * Vector3(0, (i + 1) * 0.034, 0) + Vector3(0, 0.005, 0), low, OLIVE.darkened(0.04 * (i % 2)), 18, high, i == 0)
		kit.tube(tilt * Vector3(0, 0.145, 0), tilt * Vector3(0, 0.152, 0), 0.124, DARK, 18)
		# The picture stands up out of it.
		var lean := Basis(Vector3.UP, 0.1) * Basis(Vector3.RIGHT, -0.5)
		kit.box(Vector3(0, 0.2, 0.0), Vector3(0.155, 0.11, 0.003), PAPER, lean, 0.0)
		kit.box(Vector3(0, 0.2, 0.0) + lean * Vector3(0, 0.014, 0.002), Vector3(0.14, 0.036, 0.001), Color("A9BCC2"), lean, 0.0)
		kit.box(Vector3(0, 0.2, 0.0) + lean * Vector3(0, -0.022, 0.002), Vector3(0.14, 0.038, 0.001), Color("8C8A4C"), lean, 0.0)
		kit.box(Vector3(0, 0.2, 0.0) + lean * Vector3(-0.006, 0.01, 0.003), Vector3(0.006, 0.036, 0.001), Color("4E4A5C"), lean, 0.0))
	on.targets.append([0, on, AABB(Vector3(-0.2, -0.02, -0.18), Vector3(0.4, 0.32, 0.32))])


static func draw_tags(kit: Kit) -> void:
	for i in 14:
		# The chain, in a loop.
		var a := TAU * i / 14.0
		var b := TAU * (i + 1) / 14.0
		kit.tube(Vector3(cos(a) * 0.07, 0.006, sin(a) * 0.05 - 0.04), Vector3(cos(b) * 0.07, 0.006, sin(b) * 0.05 - 0.04), 0.0028, STEEL.darkened(0.15), 5, -1.0, false)
	for side: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, side * 0.35)
		kit.box(Vector3(side * 0.018, 0.006 + side * 0.003, 0.045), Vector3(0.033, 0.003, 0.055), STEEL, turn, 0.001)
		for k in 3:
			kit.box(Vector3(side * 0.018, 0.0082 + side * 0.003, 0.035 + k * 0.011), Vector3(0.022, 0.0006, 0.003), DARK, turn, 0.0)


static func hang_tags(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.frame = Transform3D(Basis(Vector3.UP, 0.5), Vector3(0.24, 0.0, 0.16))
		draw_tags(kit))
	on.targets.append([0, on, AABB(Vector3(0.12, -0.02, 0.05), Vector3(0.24, 0.12, 0.24))])


## Two posts in the grass with the gate still between them, half open, and a few rails of a fence that
## went on from there. Returns the earth at the foot of the post, for show_dug().
static func raise_gate(on: Node3D) -> MeshInstance3D:
	on._piece(func(kit: Kit) -> void:
		for row: Array in [[0.0, 0.02, 0.0], [WIDE, -0.05, 0.03]]:
			var turn := Basis(Vector3.BACK, row[1]) * Basis(Vector3.RIGHT, row[2])
			kit.box(POST + Vector3(row[0], 0.62, 0), Vector3(0.2, 1.84, 0.2), WOOD, turn, 0.012)
			kit.box(POST + Vector3(row[0], 0, 0) + turn * Vector3(0, 1.55, 0), Vector3(0.24, 0.05, 0.24), PALE, turn, 0.01)
		# The gate hangs from the first, open away from whoever comes, and its far corner is in the grass.
		var swing := Basis(Vector3.UP, 1.05) * Basis(Vector3.BACK, -0.045)
		var hinge := POST + Vector3(0.11, 0.16, -0.08)
		for k in 5:
			kit.box(hinge + swing * Vector3(1.55, 0.12 + k * 0.25, 0), Vector3(3.1, 0.1, 0.035), WOOD.lightened(0.05 * (k % 3)), swing, 0.006)
		for x: float in [0.08, 1.55, 3.02]:
			kit.box(hinge + swing * Vector3(x, 0.62, 0.03), Vector3(0.1, 1.22, 0.04), PALE.darkened(0.1), swing, 0.006)
		kit.box(hinge + swing * Vector3(1.55, 0.62, -0.034), Vector3(3.2, 0.09, 0.03), WOOD.darkened(0.12), swing * Basis(Vector3.BACK, 0.34), 0.004)
		for y: float in [0.28, 1.08]:
			kit.box(hinge + swing * Vector3(0.12, y - 0.04, 0.055), Vector3(0.42, 0.045, 0.01), RUST, swing, 0.002)
			kit.tube(POST + Vector3(0.11, y + 0.04, -0.02), POST + Vector3(0.11, y + 0.16, -0.02), 0.018, RUST, 8)
		# The fence, as far as it still stands.
		for row: Array in [[-2.5, 0.07, 1.3], [-4.9, -0.16, 1.1], [WIDE + 2.4, -0.1, 1.2]]:
			kit.box(POST + Vector3(row[0], row[2] * 0.5 - 0.15, 0), Vector3(0.14, row[2] + 0.3, 0.14), WOOD.darkened(0.08), Basis(Vector3.BACK, row[1]), 0.01)
		for row: Array in [[Vector3(-1.25, 1.0, 0.1), 2.6, 0.02], [Vector3(-1.25, 0.55, 0.1), 2.6, -0.03], [Vector3(-3.7, 0.5, 0.1), 2.6, 0.02], [Vector3(-3.6, 0.42, 0.12), 2.5, 0.28], [Vector3(WIDE + 1.2, 0.95, 0.1), 2.5, -0.03], [Vector3(WIDE + 1.1, 0.33, 0.12), 2.4, 0.2]]:
			kit.box(POST + row[0], Vector3(row[1], 0.11, 0.035), PALE.darkened(0.06), Basis(Vector3.BACK, row[2]), 0.005)
		# Two letters, cut with a pocket knife: T, and W under it.
		for stroke: Array in [[0.0, 1.38, 0.07, 0.0], [0.0, 1.34, 0.08, PI * 0.5], [-0.027, 1.19, 0.075, -1.3], [-0.01, 1.19, 0.06, 1.25], [0.01, 1.19, 0.06, -1.25], [0.027, 1.19, 0.075, 1.3]]:
			kit.box(POST + Vector3(stroke[0] - 0.02, stroke[1], 0.1015), Vector3(stroke[2], 0.011, 0.002), CARVED, Basis(Vector3.BACK, stroke[3]), 0.0))
	on._solid(POST + Vector3(0, 0.75, 0), Vector3(0.22, 1.6, 0.22), "wood")
	on._solid(POST + Vector3(WIDE, 0.75, 0), Vector3(0.22, 1.6, 0.22), "wood")
	var earth := MeshInstance3D.new()
	earth.material_override = WorldStyle.loose(0.9, 0.0)
	# Dug by one man with a field spade, and long ago enough to have sunk.
	earth.scale = Vector3(0.72, 0.5, 0.5)
	on.add_child(earth)
	Towns.show_dug(earth, 0)
	on.targets.append([0, on, AABB(Vector3(-0.42, -0.05, -0.45), Vector3(0.84, 0.35, 0.95))])
	return earth


## A doctor's bag of old leather, as vets of the country carry it.
static func draw_bag(kit: Kit) -> void:
	kit.box(Vector3(0, 0.11, 0), Vector3(0.42, 0.2, 0.2), LEATHER, Basis.IDENTITY, 0.03)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0, 0.235, side * 0.045), Vector3(0.38, 0.1, 0.035), LEATHER.lightened(0.05), Basis(Vector3.RIGHT, side * 0.55), 0.012)
		kit.box(Vector3(side * 0.12, 0.13, 0.102), Vector3(0.035, 0.2, 0.008), LEATHER.darkened(0.25), Basis.IDENTITY, 0.002)
		kit.box(Vector3(side * 0.12, 0.17, 0.108), Vector3(0.03, 0.03, 0.006), BRASS, Basis.IDENTITY, 0.002)
		kit.tube(Vector3(side * 0.08, 0.27, 0), Vector3(side * 0.06, 0.34, 0), 0.009, LEATHER.darkened(0.3), 7)
	kit.tube(Vector3(-0.06, 0.34, 0), Vector3(0.06, 0.34, 0), 0.011, LEATHER.darkened(0.3), 8)
	kit.box(Vector3(0, 0.272, 0), Vector3(0.4, 0.016, 0.03), BRASS, Basis.IDENTITY, 0.004)
	kit.box(Vector3(0, 0.262, 0.03), Vector3(0.05, 0.036, 0.012), BRASS.darkened(0.15), Basis.IDENTITY, 0.003)


static func lift_bag(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		# In the oilcloth that he had wrapped it in.
		kit.pillow(Vector3(0.0, 0.035, 0.02), Vector3(0.66, 0.06, 0.46), Color("3E4638"), Basis(Vector3.UP, 0.2), 16, 5)
		kit.frame = Transform3D(Basis(Vector3.UP, 0.12), Vector3(0, 0.045, 0.0))
		draw_bag(kit))
	on.targets.append([0, on, AABB(Vector3(-0.35, -0.02, -0.25), Vector3(0.7, 0.45, 0.5))])
