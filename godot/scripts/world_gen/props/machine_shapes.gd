extends RefCounted
## What the machines of the world look like: generators, breakers, yard lamps, consoles, the gear
## of a raid, tills and safes. Each func is one still mesh; the parts that move or light up stay
## with whoever asks. Everything stands on y = 0 with its front to +z.

const Kit := preload("res://scripts/world_gen/props/prop_kit.gd")

const YELLOW := Color("DDA22C")
const YELLOW_LIGHT := Color("E6B045")
const YELLOW_DEEP := Color("B98420")
const SLATE := Color("5A6673")
const SLATE_LIGHT := Color("6E7B88")
const CEMENT := Color("A09B92")
const PAPER := Color("EFE9DA")
const RUST := Color("7A4A33")
const FLAT := Basis(Vector3.RIGHT, PI * 0.5)  # turned() and hoop() along z.
const LYING := Basis(Vector3.BACK, PI * 0.5)  # And along x.


# Power

## A diesel set in its hood, on skids. The fuel gauge, the lamp and the flywheel are not in it.
static func generator() -> MeshInstance3D:
	return Kit.piece(&"machine_generator", func(kit: Kit) -> void:
		# Two channel rails with the tank between them.
		for z: float in [-0.45, 0.45]:
			kit.worked(Vector3(0, 0.03, z), Vector3(1.72, 0.05, 0.16), Kit.DARK, 0.008)
			kit.worked(Vector3(0, 0.09, z), Vector3(1.7, 0.1, 0.06), Kit.DARK, 0.008)
		for x: float in [-0.72, 0.0, 0.72]:
			kit.box(Vector3(x, 0.09, 0), Vector3(0.1, 0.08, 0.9), Kit.INK, Basis.IDENTITY, 0.0)
		kit.worked(Vector3(0, 0.2, 0), Vector3(1.6, 0.14, 0.94), Kit.DARK, 0.02)
		# The hood and its lid.
		kit.worked(Vector3(0.05, 0.68, 0), Vector3(1.46, 0.82, 0.9), YELLOW, 0.045)
		kit.worked(Vector3(0.05, 1.1, 0), Vector3(1.52, 0.07, 0.98), YELLOW_DEEP, 0.025)
		kit.worked(Vector3(0.05, 1.145, 0), Vector3(1.1, 0.03, 0.62), YELLOW_DEEP, 0.012)
		for side: float in [-1.0, 1.0]:
			var turn := Basis(Vector3.UP, 0.0 if side > 0.0 else PI)
			var face := side * 0.45
			for x: float in [-0.44, 0.27]:
				var wide := 0.56 if x < 0.0 else 0.78
				kit.worked(Vector3(x, 0.68, face), Vector3(wide, 0.7, 0.03), YELLOW_LIGHT, 0.01)
				for y: float in [0.46, 0.9]:
					kit.hinge(Vector3(x - wide * 0.5 + 0.02, y, face + side * 0.018), 0.07)
				kit.worked(Vector3(x + wide * 0.5 - 0.05, 0.68, face + side * 0.022), Vector3(0.035, 0.11, 0.02), Kit.IRON, 0.006)
			kit.louvres(Vector3(-0.44, 0.76, face + side * 0.018), Vector2(0.36, 0.34), 7, YELLOW_DEEP, turn)
			kit.stripes(Vector3(-0.44, 0.44, face + side * 0.018), Vector2(0.36, 0.07), 6, turn)
		# The panel: a slot for the fuel gauge, three dials, breakers and the red button.
		kit.worked(Vector3(0.2, 0.74, 0.47), Vector3(0.7, 0.46, 0.03), Kit.INK, 0.01)
		kit.box(Vector3(0.18, 0.6, 0.487), Vector3(0.66, 0.11, 0.008), Kit.IRON, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0.18, 0.6, 0.49), Vector3(0.63, 0.08, 0.006), Kit.INK, Basis.IDENTITY, 0.0)
		for i in 3:
			kit.gauge(Vector3(-0.05 + i * 0.13, 0.86, 0.484), 0.05, [-0.7, 0.3, 0.9][i])
			kit.worked(Vector3(-0.06 + i * 0.09, 0.735, 0.492), Vector3(0.05, 0.07, 0.022), Kit.IRON, 0.005)
			kit.box(Vector3(-0.06 + i * 0.09, 0.745, 0.507), Vector3(0.018, 0.026, 0.014), Kit.PALE, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(0.45, 0.86, 0.484), Vector3(0.45, 0.86, 0.5), 0.05, YELLOW, 14)
		kit.tube(Vector3(0.45, 0.86, 0.5), Vector3(0.45, 0.86, 0.525), 0.03, Kit.SIGNAL, 12, 0.034)
		for x: float in [0.32, 0.44]:
			kit.tube(Vector3(x, 0.735, 0.484), Vector3(x, 0.735, 0.51), 0.036, Kit.IRON, 12)
			kit.tube(Vector3(x, 0.735, 0.51), Vector3(x, 0.735, 0.512), 0.024, Kit.INK, 10)
		# Radiator at one end, the guard round the belt at the other.
		kit.louvres(Vector3(0.782, 0.7, 0), Vector2(0.64, 0.54), 9, Kit.IRON, Basis(Vector3.UP, PI * 0.5))
		for z: float in [-0.35, 0.35]:
			kit.worked(Vector3(0.79, 0.7, z), Vector3(0.03, 0.62, 0.05), YELLOW_DEEP, 0.008)
		for y: float in [0.4, 1.0]:
			kit.worked(Vector3(0.79, y, 0), Vector3(0.03, 0.05, 0.74), YELLOW_DEEP, 0.008)
		kit.box(Vector3(-0.683, 0.62, 0), Vector3(0.02, 0.6, 0.6), Kit.INK, Basis.IDENTITY, 0.0)
		kit.hoop(Vector3(-0.8, 0.62, 0), 0.28, 0.012, Kit.IRON, LYING, 18)
		for a: float in [0.4, 1.97, 3.54, 5.11]:
			var way := Vector3(0, cos(a), sin(a)) * 0.28
			kit.tube(Vector3(-0.69, 0.62, 0) + way, Vector3(-0.8, 0.62, 0) + way, 0.012, Kit.IRON, 6)
		# On top: the silencer and its stack with a rain cap, the filler, the lifting eye, the lamp's foot.
		kit.tube(Vector3(0.2, 1.24, -0.22), Vector3(0.68, 1.24, -0.22), 0.085, RUST, 14)
		for x: float in [0.28, 0.6]:
			kit.tube(Vector3(x, 1.24, -0.22), Vector3(x + 0.025, 1.24, -0.22), 0.092, Kit.IRON, 14)
			kit.box(Vector3(x + 0.012, 1.15, -0.22), Vector3(0.025, 0.06, 0.12), Kit.IRON, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(0.58, 1.26, -0.22), Vector3(0.58, 1.76, -0.22), 0.042, Kit.STEEL, 12)
		kit.tube(Vector3(0.58, 1.38, -0.22), Vector3(0.58, 1.62, -0.22), 0.06, Kit.IRON, 12)
		kit.box(Vector3(0.61, 1.79, -0.22), Vector3(0.12, 0.012, 0.1), Kit.IRON, Basis(Vector3.BACK, 0.55), 0.0)
		kit.tube(Vector3(0.52, 1.13, 0.3), Vector3(0.52, 1.18, 0.3), 0.055, Kit.INK, 14)
		kit.hoop(Vector3(0.05, 1.2, 0), 0.045, 0.012, Kit.IRON, FLAT, 12)
		kit.tube(Vector3(-0.58, 1.12, 0.28), Vector3(-0.58, 1.2, 0.28), 0.06, Kit.INK, 12)
		for a in 4:
			var way := Vector3(cos(a * PI * 0.5), 0, sin(a * PI * 0.5)) * 0.075
			kit.rod([Vector3(-0.58, 1.18, 0.28) + way, Vector3(-0.58, 1.29, 0.28) + way, Vector3(-0.58, 1.34, 0.28)], 0.007, Kit.IRON, 5))


## The belt wheel at its end. It turns about x, so it has spokes to be seen turning.
static func flywheel() -> MeshInstance3D:
	return Kit.piece(&"machine_flywheel", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.turned([Vector2(0.17, -0.035), Vector2(0.225, -0.035), Vector2(0.225, 0.035), Vector2(0.17, 0.035), Vector2(0.17, -0.035)], Kit.STEEL, Vector3.ZERO, LYING, 20)
		kit.tube(Vector3(-0.05, 0, 0), Vector3(0.05, 0, 0), 0.05, Kit.IRON, 12)
		for k in 5:
			kit.box(Vector3.ZERO + Basis(Vector3.RIGHT, k * TAU / 5.0) * Vector3(0, 0.11, 0), Vector3(0.03, 0.14, 0.035), Kit.IRON, Basis(Vector3.RIGHT, k * TAU / 5.0), 0.0))


## The post of a yard lamp on its footing, with a fuse box and a cable up its side.
static func lamp_post(tall: float, arm: float) -> MeshInstance3D:
	return Kit.piece("machine_lamp_post_%.1f_%.1f" % [tall, arm], func(kit: Kit) -> void:
		kit.turned([Vector2(0.33, 0.0), Vector2(0.31, 0.12), Vector2(0.25, 0.18), Vector2(0.0, 0.18)], CEMENT, Vector3.ZERO, Basis(Vector3.UP, PI / 8.0), 8)
		kit.worked(Vector3(0, 0.2, 0), Vector3(0.34, 0.03, 0.34), Kit.IRON, 0.008)
		kit.bolts(Vector3(0, 0.215, 0), Vector3(0.13, 0, 0), Vector3(0, 0, 0.13), Vector3.UP, 0.02)
		kit.tube(Vector3(0, 0.2, 0), Vector3(0, tall * 0.45, 0), 0.1, SLATE, 10, 0.085, false)
		kit.tube(Vector3(0, tall * 0.45, 0), Vector3(0, tall * 0.45 + 0.05, 0), 0.1, SLATE_LIGHT, 10)
		kit.tube(Vector3(0, tall * 0.45, 0), Vector3(0, tall, 0), 0.075, SLATE, 10, 0.055)
		for k in 4:
			kit.box(Basis(Vector3.UP, k * PI * 0.5 + PI * 0.25) * Vector3(0, 0.29, 0.13), Vector3(0.014, 0.15, 0.1), SLATE, Basis(Vector3.UP, k * PI * 0.5 + PI * 0.25), 0.0)
		# The fuse box, and the cable from it.
		kit.worked(Vector3(0, 1.25, 0.14), Vector3(0.22, 0.32, 0.12), SLATE_LIGHT, 0.012)
		kit.worked(Vector3(0, 1.25, 0.203), Vector3(0.18, 0.27, 0.012), Kit.STEEL, 0.004)
		kit.box(Vector3(0.065, 1.25, 0.212), Vector3(0.016, 0.05, 0.012), Kit.INK, Basis.IDENTITY, 0.0)
		kit.rod([Vector3(0.06, 1.41, 0.12), Vector3(0.09, 1.6, 0.06), Vector3(0.09, tall * 0.8, 0.045), Vector3(0.05, tall - 0.05, 0.05)], 0.013, Kit.RUBBER)
		# The arm across the top.
		kit.worked(Vector3(0, tall - 0.02, 0), Vector3(arm, 0.08, 0.08), Kit.IRON, 0.012)
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(side * 0.05, tall - 0.3, 0), Vector3(side * arm * 0.36, tall - 0.04, 0), 0.016, Kit.IRON, 6), 420.0)


## One lamp head that looks along +z: a finned box with a hood. Its glass goes 0.075 in front of it.
static func lamp_head(kit: Kit, at: Transform3D, face: Vector2) -> void:
	var was := kit.frame
	kit.frame = kit.frame * at
	kit.worked(Vector3(0, 0, 0), Vector3(face.x, face.y, 0.13), YELLOW, 0.02)
	kit.box(Vector3(0, 0, 0.066), Vector3(face.x - 0.04, face.y - 0.04, 0.01), Kit.INK, Basis.IDENTITY, 0.0)
	for k in 6:
		kit.box(Vector3((k - 2.5) * face.x / 6.5, 0, -0.095), Vector3(0.014, face.y * 0.8, 0.07), Kit.DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, face.y * 0.5 + 0.008, 0.11), Vector3(face.x + 0.02, 0.014, 0.12), YELLOW_DEEP, Basis(Vector3.RIGHT, 0.12), 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * (face.x * 0.5 + 0.012), -0.03, -0.01), Vector3(0.014, face.y * 0.7, 0.05), Kit.IRON, Basis.IDENTITY, 0.0)
		kit.bolt(Vector3(side * (face.x * 0.5 + 0.018), 0, -0.01), Vector3(side, 0, 0), 0.022)
	kit.frame = was


static func lamp_heads(named: StringName, spots: Array[Transform3D], face: Vector2) -> MeshInstance3D:
	return Kit.piece(named, func(kit: Kit) -> void:
		kit.ground_shade = false
		for spot in spots:
			lamp_head(kit, spot, face), 420.0)


## Their glass, as one piece since they burn together.
static func lamp_glass(spots: Array[Transform3D], face: Vector2) -> Mesh:
	var tool := SurfaceTool.new()
	var pane := BoxMesh.new()
	pane.size = Vector3(face.x - 0.06, face.y - 0.06, 0.012)
	for spot in spots:
		tool.append_from(pane, 0, spot * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.075)))
	return tool.commit()


## A roadside switch cabinet, 1.6 m tall. Its handle hangs at (0, 0.98, 0.29).
static func breaker_box() -> MeshInstance3D:
	return Kit.piece(&"machine_breaker_box", func(kit: Kit) -> void:
		kit.worked(Vector3(0, 0.07, 0), Vector3(1.06, 0.16, 0.58), CEMENT, 0.025)
		kit.worked(Vector3(0, 0.86, 0), Vector3(0.92, 1.42, 0.42), SLATE, 0.02)
		kit.worked(Vector3(0, 1.6, 0.03), Vector3(1.02, 0.05, 0.56), SLATE, 0.015, Basis(Vector3.RIGHT, 0.07))
		# Two doors, hung at the sides.
		for side: float in [-1.0, 1.0]:
			kit.worked(Vector3(side * 0.221, 0.86, 0.217), Vector3(0.43, 1.3, 0.025), Kit.STEEL, 0.008)
			for y: float in [0.34, 0.86, 1.38]:
				kit.hinge(Vector3(side * 0.44, y, 0.232), 0.1)
			kit.louvres(Vector3(side * 0.29, 1.34, 0.232), Vector2(0.2, 0.14), 4, Kit.IRON)
			for y: float in [0.6, 1.1]:
				kit.louvres(Vector3(side * 0.462, y, 0), Vector2(0.26, 0.2), 5, SLATE_LIGHT, Basis(Vector3.UP, side * PI * 0.5))
		kit.stripes(Vector3(0, 0.33, 0.232), Vector2(0.82, 0.11), 9)
		# The plate the handle turns in, with its two stops.
		kit.worked(Vector3(0, 0.98, 0.245), Vector3(0.3, 0.72, 0.04), Kit.INK, 0.012)
		kit.box(Vector3(0, 0.98, 0.267), Vector3(0.05, 0.6, 0.004), Kit.IRON, Basis.IDENTITY, 0.0)
		kit.bolts(Vector3(0, 0.98, 0.265), Vector3(0.12, 0, 0), Vector3(0, 0.325, 0))
		kit.box(Vector3(-0.09, 1.24, 0.267), Vector3(0.05, 0.05, 0.004), Color("3E8F5B"), Basis.IDENTITY, 0.0)
		kit.box(Vector3(-0.09, 0.72, 0.267), Vector3(0.05, 0.05, 0.004), Kit.SIGNAL, Basis.IDENTITY, 0.0)
		# A warning plate: a black bolt on a yellow triangle.
		_warning(kit, Vector3(0.29, 0.62, 0.232), 0.16)
		kit.box(Vector3(-0.29, 0.62, 0.232), Vector3(0.18, 0.12, 0.006), PAPER, Basis.IDENTITY, 0.0)
		for k in 3:
			kit.box(Vector3(-0.29, 0.65 - k * 0.028, 0.236), Vector3(0.14, 0.008, 0.002), Kit.DARK, Basis.IDENTITY, 0.0)
		# Pipes with the cables, up the back.
		for x: float in [0.28, 0.4]:
			kit.tube(Vector3(x, 1.55, -0.14), Vector3(x, 2.3 - (0.4 - x), -0.14), 0.032, Kit.STEEL, 10)
			kit.tube(Vector3(x, 1.72, -0.14), Vector3(x, 1.77, -0.14), 0.041, Kit.IRON, 10)
			kit.tube(Vector3(x, 2.28 - (0.4 - x), -0.14), Vector3(x, 2.34 - (0.4 - x), -0.14), 0.045, Kit.IRON, 10))


static func _warning(kit: Kit, at: Vector3, wide: float) -> void:
	for step: Array in [[1.0, Kit.INK, 0.0], [0.8, YELLOW, 0.002]]:
		var half: float = wide * 0.5 * step[0]
		var lift := Vector3(0, 0, step[2] + 0.002)
		kit._tri(at + lift + Vector3(-half, -half * 0.8, 0), at + lift + Vector3(half, -half * 0.8, 0), at + lift + Vector3(0, half * 0.94, 0), Vector3.BACK, step[1])
	kit.box(at + Vector3(0.004, wide * 0.09, 0.006), Vector3(wide * 0.07, wide * 0.24, 0.002), Kit.INK, Basis(Vector3.BACK, -0.35), 0.0)
	kit.box(at + Vector3(-0.004, -wide * 0.1, 0.006), Vector3(wide * 0.07, wide * 0.22, 0.002), Kit.INK, Basis(Vector3.BACK, -0.35), 0.0)


## The handle of a breaker, up from where it turns.
static func breaker_handle() -> MeshInstance3D:
	return Kit.piece(&"machine_breaker_handle", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.tube(Vector3(-0.09, 0, 0), Vector3(0.09, 0, 0), 0.04, Kit.IRON, 12)
		for x: float in [-0.06, 0.06]:
			kit.worked(Vector3(x, 0.14, 0.035), Vector3(0.025, 0.3, 0.035), Kit.STEEL, 0.006, Basis(Vector3.RIGHT, 0.2))
		kit.tube(Vector3(-0.13, 0.29, 0.065), Vector3(0.13, 0.29, 0.065), 0.034, Kit.SIGNAL, 12)
		for x: float in [-0.13, 0.115]:
			kit.tube(Vector3(x, 0.29, 0.065), Vector3(x + 0.015, 0.29, 0.065), 0.04, Kit.INK, 12))


## A wall breaker on a post. Its handle hangs at (0.18, 1.22, 0.17), its lamps at x = -0.2.
static func yard_breaker() -> MeshInstance3D:
	return Kit.piece(&"machine_yard_breaker", func(kit: Kit) -> void:
		for x: float in [-0.3, 0.3]:
			kit.worked(Vector3(x, 0.98, -0.08), Vector3(0.08, 1.96, 0.08), Kit.IRON, 0.01)
			kit.worked(Vector3(x, 0.03, -0.08), Vector3(0.2, 0.06, 0.2), CEMENT, 0.015)
		kit.worked(Vector3(0, 1.3, 0), Vector3(0.86, 1.26, 0.24), SLATE, 0.025)
		kit.worked(Vector3(0, 1.3, 0.125), Vector3(0.76, 1.16, 0.025), SLATE_LIGHT, 0.008)
		kit.worked(Vector3(0, 1.97, 0.03), Vector3(0.96, 0.04, 0.38), YELLOW, 0.012, Basis(Vector3.RIGHT, 0.1))
		for y: float in [0.9, 1.7]:
			kit.hinge(Vector3(-0.385, y, 0.14), 0.12)
		kit.worked(Vector3(0.18, 1.24, 0.14), Vector3(0.3, 0.72, 0.025), Kit.INK, 0.01)
		kit.box(Vector3(0.18, 1.24, 0.154), Vector3(0.05, 0.6, 0.004), Kit.IRON, Basis.IDENTITY, 0.0)
		kit.bolts(Vector3(0.18, 1.24, 0.152), Vector3(0.12, 0, 0), Vector3(0, 0.33, 0))
		kit.worked(Vector3(-0.2, 1.6, 0.14), Vector3(0.16, 0.36, 0.02), Kit.INK, 0.008)
		for y: float in [1.5, 1.7]:
			kit.hoop(Vector3(-0.2, y, 0.15), 0.058, 0.01, Kit.STEEL, FLAT, 14)
		kit.gauge(Vector3(-0.2, 1.26, 0.138), 0.085, 0.5)
		_warning(kit, Vector3(-0.2, 1.02, 0.138), 0.17)
		kit.stripes(Vector3(0, 0.8, 0.138), Vector2(0.68, 0.08), 8)
		for x: float in [-0.12, 0.0, 0.12]:
			kit.tube(Vector3(x, 0.0, 0), Vector3(x, 0.68, 0), 0.026, Kit.STEEL, 8)
			kit.tube(Vector3(x, 0.62, 0), Vector3(x, 0.68, 0), 0.036, Kit.IRON, 8))


# Consoles

## A steel desk with a rugged screen on it. `screen` is where the middle of its glass goes and
## how large it is; the glass itself belongs to whoever lights it.
static func console(wide: float, tall: float, deep: float, screen: Vector3, glass: Vector2) -> MeshInstance3D:
	return Kit.piece("machine_console_%.2f_%.2f" % [wide, tall], func(kit: Kit) -> void:
		var face := deep * 0.5
		kit.worked(Vector3(0, 0.04, -0.02), Vector3(wide - 0.12, 0.08, deep - 0.1), Kit.INK, 0.01)
		kit.worked(Vector3(0, tall * 0.5 + 0.04, 0), Vector3(wide, tall - 0.08, deep), SLATE, 0.018)
		kit.worked(Vector3(0, tall + 0.025, 0.02), Vector3(wide + 0.1, 0.05, deep + 0.08), Kit.DARK, 0.016)
		# Drawers down one side and a door on the other, clear of the middle.
		for k in 3:
			var high := (tall - 0.2) / 3.0
			var y := 0.14 + high * (k + 0.5)
			kit.worked(Vector3(wide * 0.34, y, face + 0.004), Vector3(wide * 0.25, high - 0.025, 0.022), SLATE_LIGHT, 0.007)
			kit.grip(Vector3(wide * 0.34, y + high * 0.18, face + 0.014), wide * 0.14, 0.025, Kit.STEEL, Basis.IDENTITY, 0.007)
		kit.worked(Vector3(-wide * 0.34, tall * 0.5 + 0.04, face + 0.004), Vector3(wide * 0.25, tall - 0.2, 0.022), SLATE_LIGHT, 0.007)
		kit.louvres(Vector3(-wide * 0.34, tall * 0.74, face + 0.017), Vector2(wide * 0.17, 0.13), 5, Kit.IRON)
		kit.worked(Vector3(-wide * 0.245, tall * 0.5, face + 0.02), Vector3(0.02, 0.09, 0.02), Kit.STEEL, 0.005)
		# The screen in a deep frame with corner guards, on a stout foot.
		var back := screen - Vector3(0, 0, 0.055)
		kit.worked(Vector3(0, tall + 0.065, back.z - 0.02), Vector3(0.32, 0.035, 0.22), Kit.INK, 0.01)
		kit.worked(Vector3(0, tall + 0.12, back.z - 0.05), Vector3(0.1, 0.16, 0.06), Kit.IRON, 0.01)
		kit.worked(back - Vector3(0, 0, 0.02), Vector3(glass.x + 0.1, glass.y + 0.1, 0.1), Kit.DARK, 0.022)
		for side: float in [-1.0, 1.0]:
			kit.worked(screen + Vector3(side * (glass.x * 0.5 + 0.03), 0, 0.01), Vector3(0.05, glass.y + 0.11, 0.05), Kit.DARK, 0.012)
			kit.worked(screen + Vector3(0, side * (glass.y * 0.5 + 0.03), 0.01), Vector3(glass.x + 0.11, 0.05, 0.05), Kit.DARK, 0.012)
			for up: float in [-1.0, 1.0]:
				kit.worked(screen + Vector3(side * (glass.x * 0.5 + 0.035), up * (glass.y * 0.5 + 0.035), 0.0), Vector3(0.09, 0.09, 0.09), Kit.INK, 0.02)
		for k in 5:
			kit.box(back + Vector3((k - 2) * glass.x * 0.15, 0, -0.074), Vector3(glass.x * 0.09, glass.y * 0.6, 0.012), Kit.INK, Basis.IDENTITY, 0.0)
		# What it says: a frame, a plan and some lines.
		var ink := screen + Vector3(0, 0, 0.0125)
		kit.box(ink + Vector3(0, glass.y * 0.41, 0), Vector3(glass.x * 0.92, glass.y * 0.07, 0.001), Kit.INK, Basis.IDENTITY, 0.0)
		for k in 6:
			var long: float = glass.x * [0.32, 0.26, 0.36, 0.2, 0.3, 0.24][k]
			kit.box(ink + Vector3(-glass.x * 0.44 + long * 0.5, glass.y * (0.25 - k * 0.125), 0), Vector3(long, glass.y * 0.035, 0.001), Kit.INK, Basis.IDENTITY, 0.0)
		for k in 4:
			var along := k % 2 == 0
			kit.box(ink + Vector3(glass.x * (0.23 if along else (0.02 if k == 1 else 0.44)), glass.y * (-0.06 if not along else (0.26 if k == 0 else -0.38)), 0), Vector3(glass.x * 0.43 if along else 0.006, 0.006 if along else glass.y * 0.65, 0.001), Kit.INK, Basis.IDENTITY, 0.0)
		for spot: Vector2 in [Vector2(0.12, 0.1), Vector2(0.3, 0.02), Vector2(0.2, -0.2), Vector2(0.36, -0.22)]:
			kit.box(ink + Vector3(glass.x * spot.x, glass.y * spot.y, 0), Vector3(glass.x * 0.08, glass.y * 0.11, 0.001), Kit.INK, Basis.IDENTITY, 0.0)
		# A keyboard, and its cable.
		var tilt := Basis(Vector3.RIGHT, 0.09)
		var keys := Vector3(0, tall + 0.065, minf(face - 0.06, 0.18))
		kit.worked(keys, Vector3(0.48, 0.025, 0.17), Kit.INK, 0.008, tilt)
		for row in 4:
			for k in 11:
				if row == 3 and k in [4, 5, 6]:
					continue
				kit.box(keys + tilt * Vector3((k - 5) * 0.039, 0.017, (row - 1.5) * 0.036), Vector3(0.031, 0.012, 0.028), Kit.SIGNAL if row == 0 and k == 0 else Kit.IRON, tilt, 0.0)
		kit.box(keys + tilt * Vector3(0, 0.017, 0.054), Vector3(0.11, 0.012, 0.028), Kit.IRON, tilt, 0.0)
		kit.rod([keys + Vector3(-0.12, 0, -0.08), keys + Vector3(-0.16, -0.005, -0.14), Vector3(-0.1, tall + 0.055, back.z)], 0.006, Kit.INK, 5))


# A raid

## A field set in its transit case on a skid, with a mast for the flare.
static func raid_set() -> MeshInstance3D:
	return Kit.piece(&"machine_raid_set", func(kit: Kit) -> void:
		for z: float in [-0.35, 0.0, 0.35]:
			kit.worked(Vector3(0, 0.03, z), Vector3(1.5, 0.06, 0.12), Kit.WOOD_DARK, 0.008)
		for i in 7:
			kit.worked(Vector3(-0.66 + i * 0.22, 0.085, 0), Vector3(0.19, 0.03, 1.2), Kit.WOOD.darkened(0.07 * (i % 3)), 0.006)
		# Two stacked cases, clipped together.
		for part: Array in [[0.36, 0.5], [0.87, 0.5]]:
			var y: float = part[0]
			kit.worked(Vector3(0, y, 0.08), Vector3(0.7, part[1], 0.46), Kit.OLIVE, 0.02)
			for side: float in [-1.0, 1.0]:
				for z: float in [-0.13, 0.29]:
					for up: float in [-1.0, 1.0]:
						kit.worked(Vector3(side * 0.325, y + up * 0.225, z), Vector3(0.085, 0.085, 0.085), Kit.DARK, 0.02)
				kit.worked(Vector3(side * 0.355, y + 0.03, 0.08), Vector3(0.012, 0.15, 0.22), Kit.OLIVE_DARK, 0.004)
				kit.rod([Vector3(side * 0.36, y + 0.05, 0.0), Vector3(side * 0.4, y + 0.03, 0.01), Vector3(side * 0.4, y + 0.03, 0.15), Vector3(side * 0.36, y + 0.05, 0.16)], 0.011, Kit.INK)
		for x: float in [-0.22, 0.22]:
			kit.worked(Vector3(x, 0.615, 0.318), Vector3(0.07, 0.1, 0.018), Kit.STEEL, 0.005)
		# The upper one is open: a screen, a dial and rows of keys in a black face.
		kit.worked(Vector3(0, 0.88, 0.318), Vector3(0.6, 0.4, 0.02), Kit.INK, 0.008)
		kit.worked(Vector3(-0.12, 0.92, 0.33), Vector3(0.31, 0.24, 0.012), Kit.IRON, 0.005)
		kit.box(Vector3(-0.12, 0.92, 0.338), Vector3(0.27, 0.2, 0.004), Color("2E4A3A"), Basis.IDENTITY, 0.0)
		for k in 4:
			kit.box(Vector3(-0.16 + 0.01 * (k % 2), 0.98 - k * 0.035, 0.341), Vector3(0.14 - 0.03 * (k % 2), 0.009, 0.002), Color("8CC79A"), Basis.IDENTITY, 0.0)
		for k in 9:
			kit.box(Vector3(0.11 + (k % 3) * 0.055, 0.98 - (k / 3) * 0.05, 0.333), Vector3(0.04, 0.034, 0.014), Kit.PALE if k != 8 else Kit.SIGNAL, Basis.IDENTITY, 0.0)
		for x: float in [-0.22, -0.12, -0.02]:
			kit.tube(Vector3(x, 0.745, 0.328), Vector3(x, 0.745, 0.35), 0.024, Kit.IRON, 10)
		kit.gauge(Vector3(0.18, 0.77, 0.328), 0.045, -0.5)
		# The lower one is batteries, with leads up to the set.
		kit.louvres(Vector3(0, 0.33, 0.313), Vector2(0.44, 0.2), 6, Kit.OLIVE_DARK)
		kit.rod([Vector3(0.28, 0.42, 0.31), Vector3(0.31, 0.5, 0.36), Vector3(0.29, 0.7, 0.35), Vector3(0.26, 0.74, 0.32)], 0.01, Kit.INK)
		kit.worked(Vector3(0, 1.17, 0.08), Vector3(0.72, 0.06, 0.48), Kit.OLIVE_DARK, 0.016)
		kit.grip(Vector3(0, 1.2, -0.02), 0.26, 0.04, Kit.INK, Basis(Vector3.RIGHT, -PI * 0.5))
		for x: float in [-0.18, 0.0, 0.18]:
			kit.tube(Vector3(x, 1.2, 0.28), Vector3(x, 1.235, 0.28), 0.045, Kit.INK, 12)
		# The mast in three draws, held by stays.
		var foot := Vector3(0.52, 0, -0.28)
		kit.worked(foot + Vector3(0, 0.12, 0), Vector3(0.24, 0.05, 0.24), Kit.IRON, 0.01)
		kit.bolts(foot + Vector3(0, 0.145, 0), Vector3(0.09, 0, 0), Vector3(0, 0, 0.09), Vector3.UP, 0.016)
		for part: Array in [[0.12, 1.6, 0.05], [1.6, 3.0, 0.038], [3.0, 4.3, 0.026]]:
			kit.tube(foot + Vector3.UP * part[0], foot + Vector3.UP * part[1], part[2], Kit.STEEL, 10)
			kit.tube(foot + Vector3.UP * (part[1] - 0.05), foot + Vector3.UP * (part[1] + 0.03), part[2] + 0.014, Kit.DARK, 10)
		for spot: Vector3 in [Vector3(-0.7, 0.1, -0.5), Vector3(0.72, 0.1, 0.5), Vector3(-0.7, 0.1, 0.5)]:
			kit.tube(foot + Vector3.UP * 2.95, spot, 0.005, Kit.INK, 4)
		kit.rod([Vector3(0.3, 1.0, -0.14), Vector3(0.42, 0.8, -0.24), foot + Vector3(-0.05, 1.1, 0.02), foot + Vector3(-0.04, 2.9, 0.02)], 0.01, Kit.INK))


## A lock on its pedestal: a hood over a keypad and a card slot.
static func raid_lock() -> MeshInstance3D:
	return Kit.piece(&"machine_raid_lock", func(kit: Kit) -> void:
		kit.worked(Vector3(0, 0.06, 0), Vector3(1.1, 0.12, 0.8), CEMENT, 0.02)
		kit.stripes(Vector3(0, 0.06, 0.401), Vector2(1.04, 0.08), 10)
		kit.worked(Vector3(0, 0.14, 0), Vector3(0.62, 0.05, 0.42), Kit.IRON, 0.01)
		kit.bolts(Vector3(0, 0.165, 0), Vector3(0.26, 0, 0), Vector3(0, 0, 0.16), Vector3.UP, 0.02)
		kit.worked(Vector3(0, 0.6, -0.03), Vector3(0.5, 0.9, 0.3), SLATE, 0.03)
		kit.worked(Vector3(0, 0.55, 0.125), Vector3(0.4, 0.62, 0.02), SLATE_LIGHT, 0.008)
		kit.hinge(Vector3(-0.2, 0.75, 0.135), 0.08)
		kit.hinge(Vector3(-0.2, 0.36, 0.135), 0.08)
		kit.louvres(Vector3(0, 0.36, 0.136), Vector2(0.24, 0.12), 4, Kit.IRON)
		# The head leans back, under a steel hood.
		var lean := Basis(Vector3.RIGHT, -0.45)
		var head := Vector3(0, 1.17, 0.05)
		kit.worked(head, Vector3(0.74, 0.44, 0.2), Kit.DARK, 0.03, lean)
		kit.worked(head + lean * Vector3(0, 0.23, 0.06), Vector3(0.8, 0.025, 0.34), Kit.STEEL, 0.008, lean)
		for side: float in [-1.0, 1.0]:
			kit.worked(head + lean * Vector3(side * 0.385, 0.05, 0.06), Vector3(0.025, 0.38, 0.32), Kit.STEEL, 0.008, lean)
		kit.box(head + lean * Vector3(-0.15, 0.09, 0.102), Vector3(0.32, 0.13, 0.008), Color("24404C"), lean, 0.0)
		for k in 6:
			kit.box(head + lean * Vector3(-0.265 + k * 0.046, 0.09, 0.107), Vector3(0.028, 0.05, 0.003), Color("7FD0E0"), lean, 0.0)
		for k in 12:
			kit.worked(head + lean * Vector3(0.14 + (k % 3) * 0.075, 0.12 - (k / 3) * 0.075, 0.106), Vector3(0.058, 0.056, 0.02), Kit.PALE if k < 9 else (Kit.SIGNAL if k == 9 else Kit.IRON), 0.006, lean)
		kit.worked(head + lean * Vector3(-0.15, -0.1, 0.105), Vector3(0.24, 0.09, 0.03), Kit.IRON, 0.008, lean)
		kit.box(head + lean * Vector3(-0.15, -0.09, 0.121), Vector3(0.18, 0.012, 0.004), Kit.INK, lean, 0.0)
		# The foot and the cage of its lamp.
		kit.tube(Vector3(0, 1.34, 0.12), Vector3(0, 1.42, 0.12), 0.075, Kit.INK, 12)
		for a in 4:
			var way := Vector3(cos(a * PI * 0.5 + 0.8), 0, sin(a * PI * 0.5 + 0.8)) * 0.105
			kit.rod([Vector3(0, 1.4, 0.12) + way * 0.7, Vector3(0, 1.48, 0.12) + way, Vector3(0, 1.6, 0.12)], 0.007, Kit.STEEL, 5))


## A strongroom 2.4 m wide, hollow behind its door, with bare shelves.
static func raid_vault() -> MeshInstance3D:
	return Kit.piece(&"machine_raid_vault", func(kit: Kit) -> void:
		var wall := Kit.DARK
		kit.worked(Vector3(0, 1.15, -0.35), Vector3(2.4, 2.3, 0.9), wall, 0.03)
		kit.worked(Vector3(0, 0.08, 0.4), Vector3(2.4, 0.16, 0.8), wall, 0.02)
		kit.worked(Vector3(0, 2.2, 0.4), Vector3(2.4, 0.2, 0.8), wall, 0.02)
		for side: float in [-1.0, 1.0]:
			kit.worked(Vector3(side * 1.02, 1.15, 0.4), Vector3(0.36, 2.3, 0.8), wall, 0.03)
			# Straps and rivets round the mouth.
			kit.worked(Vector3(side * 1.02, 1.15, 0.805), Vector3(0.24, 2.2, 0.03), Kit.IRON, 0.01)
			for k in 8:
				kit.bolt(Vector3(side * 1.08, 0.2 + k * 0.27, 0.82), Vector3.BACK, 0.024)
			for k in 3:
				kit.worked(Vector3(side * 1.205, 0.45 + k * 0.7, 0), Vector3(0.03, 0.12, 1.5), Kit.IRON, 0.01)
		kit.worked(Vector3(0, 2.2, 0.805), Vector3(1.8, 0.14, 0.03), Kit.IRON, 0.01)
		kit.box(Vector3(0, 1.13, 0.104), Vector3(1.68, 1.94, 0.01), Kit.INK, Basis.IDENTITY, 0.0)
		# Its shelves are bare: what was worth locking up is in the cache.
		for side: float in [-1.0, 1.0]:
			for z: float in [0.18, 0.5]:
				kit.box(Vector3(side * 0.82, 1.12, z), Vector3(0.03, 1.9, 0.04), Kit.IRON, Basis.IDENTITY, 0.0)
		for row in 4:
			var y := 0.4 + row * 0.45
			kit.worked(Vector3(0, y, 0.34), Vector3(1.64, 0.03, 0.42), Kit.STEEL, 0.006)
			kit.worked(Vector3(0, y - 0.01, 0.55), Vector3(1.64, 0.06, 0.02), Kit.IRON, 0.005))


## Its door, middle at the origin and 0.12 thick: a wheel, a dial and three thick hinges.
static func raid_vault_door() -> MeshInstance3D:
	return Kit.piece(&"machine_raid_vault_door", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.worked(Vector3.ZERO, Vector3(1.7, 2.05, 0.12), Kit.STEEL, 0.03)
		kit.worked(Vector3(0, 0, 0.065), Vector3(1.4, 1.76, 0.03), Kit.IRON, 0.012)
		kit.worked(Vector3(0, 0, 0.08), Vector3(1.24, 1.6, 0.025), Kit.STEEL, 0.01)
		for k in 7:
			for side: float in [-1.0, 1.0]:
				kit.bolt(Vector3(side * 0.66, -0.78 + k * 0.26, 0.08), Vector3.BACK, 0.022, Kit.PALE)
		for y: float in [-0.7, 0.0, 0.7]:
			kit.tube(Vector3(-0.83, y - 0.14, 0.05), Vector3(-0.83, y + 0.14, 0.05), 0.05, Kit.DARK, 12)
			kit.worked(Vector3(-0.68, y, 0.09), Vector3(0.3, 0.12, 0.04), Kit.DARK, 0.012)
		# The wheel.
		var hub := Vector3(0.12, 0.0, 0.1)
		kit.tube(hub, hub + Vector3(0, 0, 0.1), 0.06, Kit.IRON, 14)
		kit.hoop(hub + Vector3(0, 0, 0.09), 0.25, 0.02, Kit.BRASS, FLAT, 24)
		for k in 5:
			var way := Vector3(cos(k * TAU / 5.0), sin(k * TAU / 5.0), 0)
			kit.tube(hub + Vector3(0, 0, 0.09), hub + Vector3(0, 0, 0.09) + way * 0.32, 0.014, Kit.BRASS, 8)
		kit.turned([Vector2(0.085, 0.0), Vector2(0.07, 0.05), Vector2(0, 0.05)], Kit.INK, Vector3(0.12, 0.5, 0.092), FLAT, 20)
		for k in 12:
			var way := Vector3(sin(k * TAU / 12.0), cos(k * TAU / 12.0), 0)
			kit.box(Vector3(0.12, 0.5, 0.144) + way * 0.055, Vector3(0.005, 0.018, 0.002), Kit.PALE, Basis(Vector3.BACK, -k * TAU / 12.0), 0.0)
		kit.worked(Vector3(0.12, -0.52, 0.095), Vector3(0.5, 0.16, 0.012), Kit.DARK, 0.005)
		kit.stripes(Vector3(0.12, -0.52, 0.106), Vector2(0.46, 0.12), 6))


# Money

## The till, 0.42 m wide: a sloping bank of keys, a paper roll and a display for the customer.
static func till() -> MeshInstance3D:
	return Kit.piece(&"machine_till", func(kit: Kit) -> void:
		kit.ground_shade = false
		var shell := Color("4A5058")
		# The drawer's case, open in front.
		kit.worked(Vector3(0, 0.012, -0.01), Vector3(0.42, 0.024, 0.34), Kit.INK, 0.004)
		kit.worked(Vector3(0, 0.128, -0.01), Vector3(0.42, 0.024, 0.34), shell, 0.008)
		kit.box(Vector3(0, 0.07, -0.16), Vector3(0.4, 0.1, 0.03), Kit.INK, Basis.IDENTITY, 0.0)
		for side: float in [-1.0, 1.0]:
			kit.worked(Vector3(side * 0.2, 0.07, -0.01), Vector3(0.02, 0.11, 0.34), shell, 0.005)
		# The keys lean towards whoever stands behind the counter.
		var lean := Basis(Vector3.RIGHT, 0.38)
		kit.worked(Vector3(0, 0.17, 0.0), Vector3(0.38, 0.075, 0.27), shell, 0.015, lean)
		kit.worked(Vector3(0, 0.2, -0.11), Vector3(0.38, 0.13, 0.1), shell, 0.015)
		for row in 4:
			for k in 6:
				var tint := Kit.PALE if k < 3 else (Color("6F94AC") if k < 5 else Kit.HAZARD)
				if k == 5 and row > 1:
					tint = Kit.SIGNAL if row == 2 else Color("5E9A6B")
				kit.worked(Vector3(0, 0.17, 0.0) + lean * Vector3(-0.145 + k * 0.042 + (0.012 if k > 2 else 0.0), 0.042, -0.045 + row * 0.041), Vector3(0.033, 0.016, 0.031), tint, 0.004, lean)
		# Its small screen, and the receipt that was never torn off.
		kit.worked(Vector3(-0.07, 0.275, -0.115), Vector3(0.22, 0.05, 0.07), Kit.INK, 0.012)
		kit.box(Vector3(-0.07, 0.277, -0.078), Vector3(0.18, 0.028, 0.004), Color("74B58A"), Basis.IDENTITY, 0.0)
		kit.worked(Vector3(0.12, 0.27, -0.115), Vector3(0.12, 0.035, 0.08), Kit.DARK, 0.01)
		kit.box(Vector3(0.12, 0.31, -0.12), Vector3(0.075, 0.06, 0.002), PAPER, Basis(Vector3.RIGHT, 0.12), 0.0)
		kit.box(Vector3(0.12, 0.35, -0.105), Vector3(0.075, 0.035, 0.002), PAPER, Basis(Vector3.RIGHT, 0.7), 0.0)
		for k in 3:
			kit.box(Vector3(0.112, 0.327 - k * 0.012, -0.1165 - k * 0.0015), Vector3(0.05 - 0.01 * k, 0.003, 0.002), Kit.DARK, Basis(Vector3.RIGHT, 0.12), 0.0))


## Its drawer, shut with the front at z = 0.16: trays for coins and clips for notes, all bare.
static func till_drawer() -> MeshInstance3D:
	return Kit.piece(&"machine_till_drawer", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.box(Vector3(0, -0.044, 0.02), Vector3(0.37, 0.008, 0.28), Kit.INK, Basis.IDENTITY, 0.0)
		kit.worked(Vector3(0, -0.012, 0.155), Vector3(0.375, 0.09, 0.018), Kit.STEEL, 0.006)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.182, -0.02, 0.02), Vector3(0.006, 0.05, 0.27), Kit.IRON, Basis.IDENTITY, 0.0)
		for k in 4:
			kit.box(Vector3(-0.11 + k * 0.073, -0.022, 0.02), Vector3(0.005, 0.042, 0.26), Kit.DARK, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, -0.022, 0.06), Vector3(0.36, 0.042, 0.005), Kit.DARK, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(0.12, 0.0, 0.164), Vector3(0.12, 0.0, 0.172), 0.016, Kit.BRASS, 12)
		kit.box(Vector3(0.12, 0.0, 0.173), Vector3(0.004, 0.014, 0.002), Kit.INK, Basis.IDENTITY, 0.0)
		kit.worked(Vector3(-0.03, -0.02, 0.17), Vector3(0.14, 0.022, 0.016), Kit.IRON, 0.005))


## A safe set in a steel frame, 0.46 m wide, with one bare shelf in it.
static func safe() -> MeshInstance3D:
	return Kit.piece(&"machine_safe", func(kit: Kit) -> void:
		kit.ground_shade = false
		var shell := Color("4B5B57")
		kit.box(Vector3(0, 0.26, -0.115), Vector3(0.44, 0.5, 0.02), Kit.INK, Basis.IDENTITY, 0.0)
		for side: float in [-1.0, 1.0]:
			kit.worked(Vector3(side * 0.21, 0.26, 0), Vector3(0.04, 0.52, 0.25), shell, 0.012)
			kit.worked(Vector3(0, 0.26 + side * 0.24, 0), Vector3(0.46, 0.04, 0.25), shell, 0.012)
			for k in 3:
				kit.tube(Vector3(0.186, 0.26 + (k - 1) * 0.15, 0.06), Vector3(0.192, 0.26 + (k - 1) * 0.15, 0.06), 0.018, Kit.INK, 10)
		kit.box(Vector3(0, 0.27, -0.01), Vector3(0.38, 0.01, 0.2), Kit.IRON, Basis.IDENTITY, 0.0))


## Its door, reaching 0.4 m along +x from the hinge.
static func safe_door() -> MeshInstance3D:
	return Kit.piece(&"machine_safe_door", func(kit: Kit) -> void:
		kit.ground_shade = false
		var face := Color("62756F")
		kit.worked(Vector3(0.2, 0, 0), Vector3(0.375, 0.435, 0.045), face, 0.012)
		kit.worked(Vector3(0.2, 0, 0.022), Vector3(0.31, 0.37, 0.012), face.lightened(0.08), 0.004)
		for y: float in [-0.14, 0.14]:
			kit.tube(Vector3(0.0, y - 0.04, 0.018), Vector3(0.0, y + 0.04, 0.018), 0.016, Kit.STEEL, 10)
		for y: float in [-0.15, 0.0, 0.15]:
			kit.tube(Vector3(0.38, y, -0.004), Vector3(0.4, y, -0.004), 0.016, Kit.STEEL, 10)
		kit.turned([Vector2(0.058, 0.0), Vector2(0.058, 0.008), Vector2(0.038, 0.012), Vector2(0.034, 0.03), Vector2(0, 0.03)], Kit.INK, Vector3(0.2, 0.075, 0.028), FLAT, 20)
		for k in 10:
			var a := k * TAU / 10.0
			kit.box(Vector3(0.2, 0.075, 0.0375) + Vector3(sin(a), cos(a), 0) * 0.048, Vector3(0.003, 0.011, 0.002), Kit.PALE, Basis(Vector3.BACK, -a), 0.0)
		kit.tube(Vector3(0.2, -0.07, 0.026), Vector3(0.2, -0.07, 0.06), 0.018, Kit.BRASS, 12)
		for k in 3:
			var way := Vector3(sin(k * TAU / 3.0), cos(k * TAU / 3.0), 0)
			kit.tube(Vector3(0.2, -0.07, 0.054), Vector3(0.2, -0.07, 0.054) + way * 0.07, 0.008, Kit.BRASS, 8)
			kit.tube(Vector3(0.2, -0.07, 0.054) + way * 0.066, Vector3(0.2, -0.07, 0.054) + way * 0.084, 0.012, Kit.INK, 8)
		kit.box(Vector3(0.2, -0.155, 0.0295), Vector3(0.1, 0.03, 0.003), Kit.BRASS, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(0.2, -0.155, 0.03), Vector3(0.2, -0.155, 0.0325), 0.0105, Kit.STEEL, 12)
		kit.box(Vector3(0.2, -0.155, 0.033), Vector3(0.0035, 0.013, 0.001), Kit.INK, Basis.IDENTITY, 0.0))


# Supplies

## A trestle table laid with what tops people up: ammo cans, loose magazines and a medical case.
static func supply_table(wide: float, deep: float) -> MeshInstance3D:
	return Kit.piece("machine_supply_table_%.1f" % wide, func(kit: Kit) -> void:
		var planks := 5
		for k in planks:
			kit.worked(Vector3(0, 0.845, ((k + 0.5) / planks - 0.5) * deep), Vector3(wide, 0.045, deep / planks - 0.008), Kit.WOOD.darkened(0.06 * ((k * 2) % 3)), 0.008)
		for side: float in [-1.0, 1.0]:
			var x := side * (wide * 0.5 - 0.22)
			kit.worked(Vector3(x, 0.79, 0), Vector3(0.09, 0.07, deep - 0.06), Kit.WOOD_DARK, 0.01)
			for z: float in [-1.0, 1.0]:
				kit.worked(Vector3(x, 0.38, z * deep * 0.34), Vector3(0.075, 0.8, 0.075), Kit.WOOD_DARK, 0.01, Basis(Vector3.RIGHT, -z * 0.14))
			kit.worked(Vector3(x, 0.26, 0), Vector3(0.05, 0.08, deep * 0.72), Kit.WOOD_DARK, 0.01)
		kit.worked(Vector3(0, 0.26, 0), Vector3(wide - 0.4, 0.07, 0.05), Kit.WOOD_DARK, 0.01)
		# Ammo cans on the left, one stood across the others.
		var y := 0.868
		for can: Array in [[-0.36, 0.1, 0.0, 0.0], [-0.27, 0.1, 0.0, 0.05], [-0.17, 0.08, 0.0, -0.1], [-0.32, 0.1, 0.27, 1.45]]:
			_ammo_can(kit, Transform3D(Basis(Vector3.UP, can[3]), Vector3(wide * can[0], y + can[2], -can[1])))
		for k in 4:
			var spot := Vector3(-wide * 0.36 + k * 0.1, y + 0.014, deep * 0.32)
			var turn := Basis(Vector3.UP, 0.2 - 0.13 * k)
			kit.worked(spot, Vector3(0.06, 0.028, 0.17), Kit.DARK, 0.007, turn)
			kit.box(spot + turn * Vector3(0, 0, -0.088), Vector3(0.026, 0.018, 0.012), Kit.BRASS, turn, 0.0)
		# The medical case: white, round at the edges, its cross flat on the lid and the front.
		var case_at := Vector3(wide * 0.27, y, -0.04)
		kit.worked(case_at + Vector3(0, 0.115, 0), Vector3(0.58, 0.23, 0.38), Kit.CLOTH, 0.035)
		kit.worked(case_at + Vector3(0, 0.275, 0), Vector3(0.6, 0.1, 0.4), Kit.CLOTH, 0.035)
		kit.box(case_at + Vector3(0, 0.225, 0), Vector3(0.575, 0.012, 0.375), Kit.IRON, Basis.IDENTITY, 0.0)
		for x: float in [-0.2, 0.2]:
			kit.worked(case_at + Vector3(x, 0.215, 0.2), Vector3(0.06, 0.08, 0.018), Kit.STEEL, 0.005)
		kit.grip(case_at + Vector3(0, 0.215, 0.195), 0.17, 0.035, Kit.INK)
		for arm: Vector2 in [Vector2(0.13, 0.042), Vector2(0.042, 0.13)]:
			kit.box(case_at + Vector3(0, 0.105, 0.191), Vector3(arm.x, arm.y, 0.004), Kit.SIGNAL, Basis.IDENTITY, 0.0)
			kit.box(case_at + Vector3(0, 0.326, 0), Vector3(arm.x * 1.6, 0.004, arm.y * 1.6), Kit.SIGNAL, Basis.IDENTITY, 0.0)
		# Rolls of bandage and a bottle beside it.
		for k in 3:
			var at := Vector3(wide * 0.06 + k * 0.065, y, 0.1 + 0.07 * (k % 2))
			kit.tube(at, at + Vector3(0, 0.075, 0), 0.032, Kit.CLOTH, 12)
			kit.tube(at + Vector3(0, 0.075, 0), at + Vector3(0, 0.077, 0), 0.011, Kit.IRON, 8)
		var flask := Vector3(wide * 0.03, y, -0.13)
		kit.turned([Vector2(0.045, 0.0), Vector2(0.045, 0.13), Vector2(0.022, 0.16), Vector2(0.022, 0.2), Vector2(0.0, 0.2)], Color("6B4A2B"), flask, Basis.IDENTITY, 12)
		kit.tube(flask + Vector3(0, 0.04, 0), flask + Vector3(0, 0.11, 0), 0.0465, PAPER, 12, -1.0, false)
		kit.tube(flask + Vector3(0, 0.185, 0), flask + Vector3(0, 0.215, 0), 0.027, Kit.PALE, 12))


## A steel ammunition can standing at `at`, 0.27 m tall: ribbed sides, a lipped lid and its latch.
static func _ammo_can(kit: Kit, at: Transform3D) -> void:
	var was := kit.frame
	kit.frame = kit.frame * at
	kit.worked(Vector3(0, 0.11, 0), Vector3(0.155, 0.22, 0.3), Kit.OLIVE, 0.012)
	kit.worked(Vector3(0, 0.235, 0), Vector3(0.172, 0.035, 0.316), Kit.OLIVE_DARK, 0.008)
	kit.worked(Vector3(0, 0.1, 0.153), Vector3(0.1, 0.13, 0.008), Kit.OLIVE_DARK, 0.003)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.08, 0.13, 0), Vector3(0.004, 0.045, 0.2), Color("D8B64A"), Basis.IDENTITY, 0.0)
	kit.worked(Vector3(0, 0.205, 0.163), Vector3(0.07, 0.075, 0.014), Kit.STEEL, 0.004)
	kit.rod([Vector3(0, 0.25, -0.09), Vector3(0, 0.272, -0.07), Vector3(0, 0.272, 0.07), Vector3(0, 0.25, 0.09)], 0.008, Kit.IRON, 6)
	kit.frame = was


## The lift pad of a garage: tread plate in a steel frame, with a gutter for each wheel.
static func garage_pad(size: Vector3) -> MeshInstance3D:
	return Kit.piece(&"machine_garage_pad", func(kit: Kit) -> void:
		kit.ground_shade = false
		var top := size.y
		kit.worked(Vector3(0, top * 0.5, 0), size, Kit.DARK, 0.03)
		kit.worked(Vector3(0, top + 0.004, 0), Vector3(size.x - 0.3, 0.03, size.z - 0.3), SLATE, 0.01)
		for x: float in [-1.0, 1.0]:
			kit.worked(Vector3(x * 0.98, top + 0.02, 0), Vector3(0.72, 0.03, size.z - 0.5), Kit.IRON, 0.008)
			for edge: float in [-1.0, 1.0]:
				kit.worked(Vector3(x * 0.98 + edge * 0.38, top + 0.035, 0), Vector3(0.05, 0.06, size.z - 0.5), YELLOW, 0.012)
			for k in 26:
				kit.box(Vector3(x * 0.98, top + 0.038, (k - 12.5) * (size.z - 0.7) / 26.0), Vector3(0.6, 0.012, 0.03), Kit.STEEL, Basis.IDENTITY, 0.0)
			kit.stripes(Vector3(0, top * 0.5, x * (size.z * 0.5 + 0.002)), Vector2(size.x - 0.4, 0.09), 26, Basis(Vector3.UP, 0.0 if x > 0.0 else PI))
			for z: float in [-1.0, 1.0]:
				kit.bolt(Vector3(x * (size.x * 0.5 - 0.09), top, z * (size.z * 0.5 - 0.09)), Vector3.UP, 0.035))


## The two rams beside the pad and the gantry over it, `tall` to the top.
static func garage_gantry(tall: float) -> MeshInstance3D:
	return Kit.piece(&"machine_garage_gantry", func(kit: Kit) -> void:
		for side: float in [-1.0, 1.0]:
			# The ram: a cylinder in a guarded post, with hoses.
			var ram := side * 2.3
			kit.worked(Vector3(ram, 0.03, 0.3), Vector3(0.36, 0.06, 0.36), Kit.IRON, 0.01)
			kit.bolts(Vector3(ram, 0.06, 0.3), Vector3(0.14, 0, 0), Vector3(0, 0, 0.14), Vector3.UP, 0.022)
			kit.tube(Vector3(ram, 0.05, 0.3), Vector3(ram, 0.72, 0.3), 0.095, YELLOW, 16)
			kit.tube(Vector3(ram, 0.7, 0.3), Vector3(ram, 0.76, 0.3), 0.11, Kit.DARK, 16)
			kit.tube(Vector3(ram, 0.76, 0.3), Vector3(ram, 1.12, 0.3), 0.05, Kit.PALE, 14)
			kit.worked(Vector3(ram, 1.14, 0.3), Vector3(0.24, 0.07, 0.24), Kit.DARK, 0.015)
			kit.rod([Vector3(ram, 0.6, 0.4), Vector3(ram, 0.5, 0.48), Vector3(ram, 0.15, 0.46), Vector3(side * 2.45, 0.08, 0.2)], 0.018, Kit.RUBBER)
			# An H-section post on a base plate, braced at the top.
			var post := side * 2.45
			kit.worked(Vector3(post, 0.02, 0), Vector3(0.36, 0.04, 0.36), Kit.IRON, 0.01)
			kit.bolts(Vector3(post, 0.04, 0), Vector3(0.14, 0, 0), Vector3(0, 0, 0.14), Vector3.UP, 0.02)
			kit.box(Vector3(post, tall * 0.5, 0), Vector3(0.14, tall, 0.022), SLATE, Basis.IDENTITY, 0.0)
			for flange: float in [-1.0, 1.0]:
				kit.worked(Vector3(post + flange * 0.075, tall * 0.5, 0), Vector3(0.022, tall, 0.17), SLATE, 0.005)
			kit.stripes(Vector3(post, 0.9, 0.0895), Vector2(0.17, 0.9), 2)
			kit.worked(Vector3(side * 2.13, tall - 0.42, 0), Vector3(0.07, 0.86, 0.07), SLATE_LIGHT, 0.01, Basis(Vector3.BACK, side * 0.8))
		# A truss across, and the track the lamps hang from.
		for y: float in [tall - 0.02, tall - 0.3]:
			kit.worked(Vector3(0, y, 0), Vector3(4.9, 0.07, 0.1), SLATE, 0.012)
		for k in 14:
			var x := (k - 6.5) * 0.35
			kit.tube(Vector3(x - 0.175, tall - (0.28 if k % 2 else 0.04), 0), Vector3(x + 0.175, tall - (0.04 if k % 2 else 0.28), 0), 0.018, SLATE_LIGHT, 6), 200.0)


## A strip lamp's tray, hung at the origin; its tube goes 0.06 below. `drop` is how far up it hangs from.
static func strip_lamp(wide: float, deep: float, drop: float) -> MeshInstance3D:
	return Kit.piece("machine_strip_lamp_%.2f_%.2f" % [wide, drop], func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.worked(Vector3(0, 0.025, 0), Vector3(wide, 0.05, deep * 0.5), Kit.PALE, 0.012)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(0, 0.0, side * deep * 0.37), Vector3(wide, 0.01, deep * 0.32), Kit.PALE, Basis(Vector3.RIGHT, side * 0.5), 0.0)
			kit.worked(Vector3(side * (wide * 0.5 - 0.012), -0.02, 0), Vector3(0.024, 0.09, deep * 0.72), Kit.IRON, 0.005)
			kit.tube(Vector3(side * wide * 0.36, 0.04, 0), Vector3(side * wide * 0.36, drop, 0), 0.006, Kit.IRON, 5)
		kit.rod([Vector3(0, 0.05, 0), Vector3(0.05, drop * 0.5, 0.02), Vector3(0, drop, 0)], 0.007, Kit.INK, 5))


## A strongbox of boards with iron at its corners, 1.15 m wide. The lid is its own piece.
static func raid_cache() -> MeshInstance3D:
	return Kit.piece(&"machine_raid_cache", func(kit: Kit) -> void:
		kit.plank_crate(Vector3(1.15, 0.56, 0.78), 3, Kit.WOOD)
		for side: float in [-1.0, 1.0]:
			kit.grip(Vector3(side * 0.575, 0.36, 0), 0.24, 0.05, Kit.IRON, Basis(Vector3.UP, side * PI * 0.5), 0.013)
			for y: float in [0.06, 0.5]:
				kit.worked(Vector3(side * 0.53, y, 0.41), Vector3(0.12, 0.1, 0.02), Kit.IRON, 0.005)
		kit.worked(Vector3(0, 0.42, 0.392), Vector3(0.3, 0.22, 0.025), Kit.IRON, 0.008)
		kit.bolts(Vector3(0, 0.42, 0.404), Vector3(0.13, 0, 0), Vector3(0, 0.09, 0)))


static func raid_cache_lid() -> MeshInstance3D:
	return Kit.piece(&"machine_raid_cache_lid", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.plank_lid(Vector2(1.2, 0.84), 5, Kit.WOOD.darkened(0.1), 0.035)
		for x: float in [-0.35, 0.35]:
			kit.worked(Vector3(x, 0.02, 0), Vector3(0.05, 0.012, 0.85), Kit.IRON, 0.004))
