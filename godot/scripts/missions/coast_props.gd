extends RefCounted
## What stands at the places of "The Horn": what the keeper left at the end of the breakwater, the
## reed in its box, the brass case that it goes into and the engine that blows it. story_props.gd
## asks for them. `on` is its node, with +z in front and y = 0 for the floor.

const Kit := preload("res://scripts/map_kit.gd")

const PAPER := Color("D6C9A6")
const INK := Color("2A2621")
const STEEL := Color("8B9498")
const DARK := Color("262A2D")
const TIMBER := Color("7A5A3C")
const GREY_WOOD := Color("83786A")
const BRASS := Color("B8924A")
const OILSKIN := Color("C9A02E")
const ROPE := Color("B9A67C")
const RED := Color("8E3B2C")
const GREEN := Color("3F5F4C")
const ENGINE := Vector3(1.75, 0.5, -0.05)
const MOUTH := Vector3(-0.6, 4.6, -3.4)  # Where the sound comes from, from the levers.


## An iron bollard with a rope that was let go, his coat over a fish box and his boots on the note.
static func leave_mooring(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.tube(Vector3(-0.75, 0, -0.25), Vector3(-0.75, 0.42, -0.25), 0.13, DARK, 16, 0.11)
		kit.tube(Vector3(-0.75, 0.42, -0.25), Vector3(-0.75, 0.52, -0.25), 0.19, DARK, 16, 0.17)
		for i in 3:
			_ring(kit, Vector3(-0.75, 0.1 + 0.05 * i, -0.25), 0.155, 0.026)
		var from := Vector3(-0.6, 0.12, -0.2)
		for spot: Vector3 in [Vector3(-0.42, 0.03, 0.05), Vector3(-0.5, 0.03, 0.4), Vector3(-0.85, 0.03, 0.55), Vector3(-1.2, 0.03, 0.4), Vector3(-1.5, 0.03, 0.55)]:
			kit.tube(from, spot, 0.026, ROPE, 7)
			from = spot
		# The fish box, and the yellow coat thrown over the end of it.
		for y: float in [0.06, 0.18, 0.3]:
			for z: float in [-0.24, 0.24]:
				kit.box(Vector3(0.05, y, z - 0.1), Vector3(0.9, 0.1, 0.022), GREY_WOOD.darkened(0.05 * (y * 10.0)), Basis.IDENTITY, 0.004)
			for x: float in [-0.44, 0.44]:
				kit.box(Vector3(0.05 + x, y, -0.1), Vector3(0.022, 0.1, 0.48), GREY_WOOD, Basis.IDENTITY, 0.004)
		kit.box(Vector3(0.05, 0.37, -0.1), Vector3(0.94, 0.03, 0.54), GREY_WOOD.lightened(0.08), Basis.IDENTITY, 0.005)
		kit.pillow(Vector3(-0.22, 0.43, -0.12), Vector3(0.42, 0.11, 0.5), OILSKIN, Basis(Vector3.UP, 0.15), 16, 6)
		kit.pillow(Vector3(-0.43, 0.26, -0.06), Vector3(0.09, 0.36, 0.4), OILSKIN.darkened(0.08), Basis(Vector3.BACK, 0.08), 12, 6)
		kit.pillow(Vector3(-0.2, 0.49, -0.2), Vector3(0.24, 0.08, 0.2), OILSKIN.darkened(0.14), Basis(Vector3.UP, 0.5), 12, 5)
		on._draw_sheet(kit, Vector3(0.29, 0.388, -0.02), Vector2(0.21, 0.28), 0.12)
		for x: float in [0.22, 0.37]:
			_boot(kit, Vector3(x, 0.386, -0.2)))
	on._solid(Vector3(0.05, 0.2, -0.1), Vector3(0.94, 0.4, 0.54), "wood")
	on._solid(Vector3(-0.75, 0.26, -0.25), Vector3(0.3, 0.52, 0.3))
	on.targets.append([0, on, AABB(Vector3(0.1, 0.34, -0.36), Vector3(0.42, 0.42, 0.56))])


static func _ring(kit: Kit, at: Vector3, out: float, thick: float) -> void:
	for i in 14:
		var a := TAU * i / 14.0
		var b := TAU * (i + 1) / 14.0
		kit.tube(at + Vector3(cos(a), 0, sin(a)) * out, at + Vector3(cos(b), 0, sin(b)) * out, thick, ROPE.darkened(0.06 * (i % 2)), 6, -1.0, false)


static func _boot(kit: Kit, at: Vector3) -> void:
	kit.box(at + Vector3(0, 0.012, 0.045), Vector3(0.095, 0.024, 0.27), DARK, Basis.IDENTITY, 0.008)
	kit.pillow(at + Vector3(0, 0.055, 0.09), Vector3(0.095, 0.085, 0.17), GREEN.darkened(0.25), Basis.IDENTITY, 12, 5)
	kit.tube(at + Vector3(0, 0.03, -0.03), at + Vector3(0, 0.33, -0.035), 0.05, GREEN.darkened(0.25), 12, 0.058)
	kit.tube(at + Vector3(0, 0.33, -0.035), at + Vector3(0, 0.345, -0.035), 0.06, GREEN, 12)


## A brass flange with the tongue of the reed in its slot.
static func draw_reed(kit: Kit) -> void:
	kit.tube(Vector3(0, 0, 0), Vector3(0, 0.025, 0), 0.1, BRASS, 20)
	for i in 6:
		var a := TAU * i / 6.0
		kit.tube(Vector3(cos(a) * 0.08, 0.025, sin(a) * 0.08), Vector3(cos(a) * 0.08, 0.034, sin(a) * 0.08), 0.01, STEEL, 6)
	kit.tube(Vector3(0, 0.025, 0), Vector3(0, 0.24, 0), 0.052, BRASS.lightened(0.06), 16, 0.046)
	kit.box(Vector3(0, 0.15, 0.047), Vector3(0.05, 0.17, 0.012), BRASS.darkened(0.45), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.155, 0.056), Vector3(0.036, 0.16, 0.005), BRASS.lightened(0.28), Basis(Vector3.RIGHT, 0.03), 0.0)
	kit.tube(Vector3(0, 0.24, 0), Vector3(0, 0.255, 0), 0.05, BRASS.darkened(0.1), 16)


## It lies in an open tea box, in a bed of net.
static func lay_reed(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0.015, 0), Vector3(0.44, 0.03, 0.32), TIMBER, Basis.IDENTITY, 0.004)
		for z: float in [-0.15, 0.15]:
			kit.box(Vector3(0, 0.1, z), Vector3(0.44, 0.17, 0.018), TIMBER.lightened(0.05), Basis.IDENTITY, 0.004)
		for x: float in [-0.21, 0.21]:
			kit.box(Vector3(x, 0.1, 0), Vector3(0.018, 0.17, 0.3), TIMBER, Basis.IDENTITY, 0.004)
		kit.box(Vector3(0, 0.16, -0.235), Vector3(0.45, 0.33, 0.016), TIMBER.lightened(0.1), Basis(Vector3.RIGHT, -0.2), 0.004)
		kit.pillow(Vector3(0, 0.07, 0), Vector3(0.4, 0.1, 0.28), GREEN.lightened(0.1), Basis.IDENTITY, 14, 5)
		kit.frame = Transform3D(Basis(Vector3.UP, 0.25) * Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, PI * 0.5), Vector3(0.12, 0.16, 0.0))
		draw_reed(kit))
	on.targets.append([0, on, AABB(Vector3(-0.25, 0.0, -0.2), Vector3(0.5, 0.3, 0.4))])


## An open brass case on two legs against the wall, with the pipe from it up to the horn. Returns
## the reed in it, which is not there yet.
static func hang_case(on: Node3D) -> Node3D:
	on._piece(func(kit: Kit) -> void:
		for x: float in [-0.17, 0.17]:
			kit.box(Vector3(x, 0.45, -0.06), Vector3(0.05, 0.94, 0.05), DARK, Basis.IDENTITY, 0.006)
			kit.box(Vector3(x, 0.02, -0.02), Vector3(0.1, 0.04, 0.26), DARK, Basis.IDENTITY, 0.006)
		kit.box(Vector3(0, 1.18, -0.1), Vector3(0.46, 0.54, 0.02), BRASS.darkened(0.3), Basis.IDENTITY, 0.0)
		for x: float in [-0.22, 0.22]:
			kit.box(Vector3(x, 1.18, 0), Vector3(0.025, 0.54, 0.22), BRASS, Basis.IDENTITY, 0.005)
		for y: float in [0.92, 1.44]:
			kit.box(Vector3(0, y, 0), Vector3(0.46, 0.025, 0.22), BRASS, Basis.IDENTITY, 0.005)
		# The seat for the flange, and the door that hangs open.
		kit.tube(Vector3(0, 0.932, 0), Vector3(0, 0.965, 0), 0.115, DARK, 20)
		var wide := Basis(Vector3.UP, -2.2)
		kit.box(Vector3(-0.23, 1.18, 0.115) + wide * Vector3(0.22, 0, 0), Vector3(0.44, 0.54, 0.018), BRASS.lightened(0.05), wide, 0.005)
		kit.tube(Vector3(-0.23, 1.18, 0.115) + wide * Vector3(0.38, 0, -0.015), Vector3(-0.23, 1.18, 0.115) + wide * Vector3(0.38, 0, -0.05), 0.02, STEEL, 10)
		# The pipe: over the edge of the floor to the wall, and up under the roof.
		var from := Vector3(0, 1.45, 0)
		for spot: Vector3 in [Vector3(0, 1.72, 0), Vector3(0, 1.86, -0.14), Vector3(0, 1.9, -0.52), Vector3(0, 2.02, -0.6), Vector3(0, 3.16, -0.6)]:
			kit.tube(from, spot, 0.055, RED, 12)
			from = spot
		for y: float in [2.2, 2.8]:
			kit.box(Vector3(0, y, -0.62), Vector3(0.2, 0.05, 0.1), DARK, Basis.IDENTITY, 0.004)
		kit.tube(Vector3(0, 1.5, 0), Vector3(0, 1.55, 0), 0.085, BRASS, 14))
	on._words("FOG SIGNAL", Vector3(0, 1.375, 0.112), 44, INK)
	on._solid(Vector3(0, 0.75, -0.02), Vector3(0.48, 1.5, 0.26))
	on.targets.append([0, on, AABB(Vector3(-0.24, 0.88, -0.12), Vector3(0.48, 0.6, 0.3))])
	var reed := Node3D.new()
	reed.position = Vector3(0, 0.965, 0)
	reed.visible = false
	on.add_child(reed)
	on._piece(draw_reed, reed)
	return reed


## One cylinder on a skid that drives a pump, and the red tank that it fills.
static func set_engine(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		for z: float in [-0.3, 0.22]:
			kit.box(Vector3(1.75, 0.05, z), Vector3(1.5, 0.1, 0.09), DARK, Basis.IDENTITY, 0.008)
		kit.tube(Vector3(1.2, 0.98, -0.05), Vector3(2.35, 0.98, -0.05), 0.24, RED, 20)
		for x: float in [1.2, 2.35]:
			kit.tube(Vector3(x - 0.03, 0.98, -0.05), Vector3(x + 0.03, 0.98, -0.05), 0.2, RED.darkened(0.15), 20)
		for x: float in [1.38, 2.16]:
			for z: float in [-0.24, 0.14]:
				kit.tube(Vector3(x, 0.1, z), Vector3(x, 0.84, z), 0.022, DARK, 6)
		kit.tube(Vector3(2.0, 1.22, -0.05), Vector3(2.0, 1.3, -0.05), 0.03, BRASS, 10)
		kit.tube(Vector3(1.55, 1.2, 0.05), Vector3(1.55, 1.3, 0.05), 0.014, BRASS, 8)
		kit.tube(Vector3(1.55, 1.34, 0.03), Vector3(1.55, 1.34, 0.075), 0.06, Color("E8DFC6"), 16)
		kit.box(Vector3(1.565, 1.355, 0.078), Vector3(0.006, 0.05, 0.003), INK, Basis(Vector3.BACK, -0.6), 0.0)
		# The engine: block, ribs, flywheel and the belt to the pump.
		kit.box(Vector3(1.62, 0.3, -0.05), Vector3(0.34, 0.34, 0.32), GREEN, Basis.IDENTITY, 0.02)
		for i in 6:
			kit.box(Vector3(1.62, 0.5 + 0.026 * i, -0.05), Vector3(0.27, 0.011, 0.27), STEEL.darkened(0.3), Basis.IDENTITY, 0.0)
		kit.tube(Vector3(1.62, 0.34, 0.13), Vector3(1.62, 0.34, 0.19), 0.19, DARK, 22)
		kit.tube(Vector3(1.62, 0.34, 0.19), Vector3(1.62, 0.34, 0.205), 0.06, STEEL, 12)
		kit.tube(Vector3(2.12, 0.28, 0.13), Vector3(2.12, 0.28, 0.19), 0.1, DARK, 18)
		kit.box(Vector3(1.87, 0.485, 0.16), Vector3(0.52, 0.01, 0.045), INK, Basis(Vector3.BACK, -0.3), 0.0)
		kit.box(Vector3(1.87, 0.165, 0.16), Vector3(0.5, 0.01, 0.045), INK, Basis(Vector3.BACK, 0.06), 0.0)
		kit.box(Vector3(2.12, 0.28, -0.05), Vector3(0.24, 0.3, 0.3), STEEL.darkened(0.15), Basis.IDENTITY, 0.02)
		kit.tube(Vector3(2.2, 0.42, -0.05), Vector3(2.28, 0.8, -0.05), 0.022, BRASS.darkened(0.2), 8)
		kit.tube(Vector3(1.44, 0.4, -0.12), Vector3(1.1, 0.4, -0.2), 0.024, DARK, 8)
		kit.tube(Vector3(1.1, 0.4, -0.2), Vector3(1.1, 1.5, -0.2), 0.03, DARK, 10)
		# From the tank to the case, behind the levers.
		var from := Vector3(1.2, 1.1, -0.15)
		for spot: Vector3 in [Vector3(0.9, 1.72, -0.2), Vector3(-1.35, 1.72, -0.2), Vector3(-1.6, 1.62, -0.1)]:
			kit.tube(from, spot, 0.028, RED, 10)
			from = spot)
	on._solid(Vector3(1.75, 0.62, -0.05), Vector3(1.55, 1.24, 0.6))
