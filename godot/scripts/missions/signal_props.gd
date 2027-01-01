extends RefCounted
## What stands at the places of "Dead Air" and "Low Water": the radio man's book and his loop, the
## trailer that his daughter speaks from, the keeper's card, the signal lamp and what the boat leaves.
## story_props.gd asks for them. `on` is its node, with +z in front and y = 0 for the floor.

const Kit := preload("res://scripts/map_kit.gd")
const Human := preload("res://scripts/mockup_human.gd")

const PAPER := Color("CBBB97")
const INK := Color("2A2621")
const STEEL := Color("8B9498")
const DARK := Color("262A2D")
const OLIVE := Color("5A6043")
const TIMBER := Color("7A5A3C")
const BRASS := Color("B08A3E")
const WHITE := Color("D8DAD5")
const ORANGE := Color("C4622A")
const COPPER := Color("9C5B34")
const LOOP_HIGH := 1.62
const LAMP_HIGH := 1.42
const MAST := 9.4


## The field book lies open on the picnic table, with the headset he left there.
static func lay_book(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		var top := 0.795
		kit.box(Vector3(0, top + 0.008, 0), Vector3(0.32, 0.014, 0.22), OLIVE.darkened(0.2), Basis.IDENTITY, 0.004)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.077, top + 0.02, 0), Vector3(0.148, 0.012, 0.205), PAPER.lightened(0.1), Basis(Vector3.BACK, side * -0.05), 0.003)
			for i in 7:
				kit.box(Vector3(side * 0.077 - 0.008 * (i % 3), top + 0.0275, -0.078 + i * 0.025), Vector3(0.112 - 0.016 * (i % 3), 0.001, 0.004), INK, Basis(Vector3.BACK, side * -0.05), 0.0)
		# Two lines that cross, drawn by hand.
		for turn: float in [0.5, -0.7]:
			kit.box(Vector3(0.08, top + 0.029, 0.03), Vector3(0.09, 0.001, 0.003), ORANGE, Basis(Vector3.UP, turn), 0.0)
		kit.tube(Vector3(0.2, top + 0.005, -0.06), Vector3(0.23, top + 0.005, 0.08), 0.0045, BRASS, 6)
		# The headset, a band and two cups, and a flask.
		var last := Vector3(-0.42, top + 0.03, -0.06)
		for i in range(1, 9):
			var a := PI * i / 8.0
			var next := Vector3(-0.42 - sin(a) * 0.13, top + 0.03, -0.06 + (1.0 - cos(a)) * 0.075)
			kit.tube(last, next, 0.007, DARK, 6)
			last = next
		for z: float in [-0.06, 0.09]:
			kit.tube(Vector3(-0.42, top, z), Vector3(-0.42, top + 0.035, z), 0.036, DARK, 12)
		kit.tube(Vector3(0.52, top, 0.12), Vector3(0.52, top + 0.24, 0.12), 0.042, OLIVE.lightened(0.05), 14)
		kit.tube(Vector3(0.52, top + 0.24, 0.12), Vector3(0.52, top + 0.29, 0.12), 0.03, STEEL, 12))
	on.targets.append([0, on, AABB(Vector3(-0.2, 0.76, -0.14), Vector3(0.4, 0.1, 0.28))])


## A loop of wire on a tripod, with the set hung between its legs. Returns what turns.
static func raise_loop(on: Node3D) -> Node3D:
	on._piece(func(kit: Kit) -> void:
		var hub := Vector3(0, LOOP_HIGH - 0.52, 0)
		for i in 3:
			var out := Vector3(sin(TAU * (i + 0.5) / 3.0), 0, cos(TAU * (i + 0.5) / 3.0))
			kit.tube(out * 0.55, hub + out * 0.05, 0.017, TIMBER, 8)
			kit.tube(out * 0.57, out * 0.545 + Vector3.UP * 0.05, 0.012, STEEL, 6)
			kit.tube(out * 0.3 + Vector3.UP * 0.5, hub * 0.46, 0.008, STEEL, 6)
		kit.tube(hub - Vector3.UP * 0.05, hub + Vector3.UP * 0.05, 0.05, DARK, 14)
		# The set on its strap, with a dial and two knobs, and the lead up to the loop.
		kit.box(Vector3(0, 0.66, 0.05), Vector3(0.3, 0.24, 0.13), OLIVE, Basis.IDENTITY, 0.012)
		kit.box(Vector3(0, 0.79, 0.05), Vector3(0.31, 0.03, 0.14), OLIVE.darkened(0.2), Basis.IDENTITY, 0.006)
		kit.box(Vector3(-0.05, 0.7, 0.118), Vector3(0.15, 0.09, 0.006), PAPER.lightened(0.2), Basis.IDENTITY, 0.0)
		for i in 9:
			kit.box(Vector3(-0.11 + 0.015 * i, 0.72, 0.122), Vector3(0.002, 0.03 if i % 4 == 0 else 0.018, 0.002), INK, Basis.IDENTITY, 0.0)
		for spot: Vector3 in [Vector3(0.1, 0.71, 0.115), Vector3(0.1, 0.6, 0.115), Vector3(-0.1, 0.59, 0.115)]:
			kit.tube(spot, spot + Vector3(0, 0, 0.025), 0.021, DARK, 12)
		for x: float in [-0.13, 0.13]:
			kit.tube(Vector3(x, 0.8, 0.05), hub + Vector3(x * 0.2, -0.04, 0.03), 0.006, DARK, 6)
		var from := Vector3(0.15, 0.7, 0.05)
		for spot: Vector3 in [Vector3(0.24, 0.72, 0.06), Vector3(0.22, 0.95, 0.04), Vector3(0.05, 1.12, 0.02)]:
			kit.tube(from, spot, 0.006, DARK, 6)
			from = spot)
	on._words("COUNTY RADIO 46.8", Vector3(0, 0.545, 0.1185), 26, PAPER.lightened(0.2))
	on._solid(Vector3(0, 0.55, 0), Vector3(0.45, 1.1, 0.45))
	var head := Node3D.new()
	head.position.y = LOOP_HIGH
	on.add_child(head)
	on._piece(func(kit: Kit) -> void:
		# It is loudest along its own plane, so the loop stands edge on to the voice.
		kit.tube(Vector3(0, -0.5, 0), Vector3(0, 0.44, 0), 0.014, TIMBER, 8)
		kit.tube(Vector3(0, 0, -0.42), Vector3(0, 0, 0.42), 0.012, TIMBER, 8)
		for way: float in [-0.018, 0.0, 0.018]:
			for i in 28:
				var a := TAU * i / 28.0
				var b := TAU * (i + 1) / 28.0
				kit.tube(Vector3(way, sin(a), cos(a)) * Vector3(1, 0.42, 0.42), Vector3(way, sin(b), cos(b)) * Vector3(1, 0.42, 0.42), 0.006, COPPER, 5, -1.0, false)
		# A pointer at the front and the handle it is turned by.
		kit.tube(Vector3(0, -0.36, 0), Vector3(0, -0.36, -0.3), 0.009, STEEL, 6)
		kit.tube(Vector3(0, -0.36, -0.3), Vector3(0, -0.36, -0.36), 0.022, ORANGE, 8, 0.002)
		kit.tube(Vector3(0, -0.36, 0.0), Vector3(0, -0.36, 0.2), 0.013, DARK, 8), head)
	on.targets.append([0, on, AABB(Vector3(-0.32, 0.45, -0.42), Vector3(0.64, 1.6, 0.84))])
	return head


## He sat down against the wall and stayed there. The case of the second loop is beside him.
static func lay_officer(on: Node3D) -> Node3D:
	var body := Human.new()
	on.add_child(body)
	body.setup(false, false, "drift", "bone")
	body.set_downed(true)
	on._piece(func(kit: Kit) -> void:
		kit.box(Vector3(0.95, 0.17, -0.5), Vector3(0.62, 0.34, 0.24), OLIVE, Basis(Vector3.UP, 0.3), 0.02)
		kit.box(Vector3(0.95, 0.35, -0.5), Vector3(0.63, 0.03, 0.25), OLIVE.darkened(0.25), Basis(Vector3.UP, 0.3), 0.006)
		for x: float in [-0.2, 0.2]:
			kit.box(Vector3(0.95, 0.27, -0.5) + Basis(Vector3.UP, 0.3) * Vector3(x, 0, 0.125), Vector3(0.05, 0.07, 0.012), STEEL, Basis(Vector3.UP, 0.3), 0.002)
		on._draw_sheet(kit, Vector3(0.36, 0.025, -0.3), Vector2(0.15, 0.21), 0.9))
	on.targets.append([0, on, AABB(Vector3(-0.75, 0.0, -1.3), Vector3(1.5, 0.55, 2.5))])
	return body


## A white box on two wheels with its door open, a mast beside it that is held by three wires, and
## the panels it lives on. The set inside is on. Returns the lamps of it.
static func park_trailer(on: Node3D) -> Array[StandardMaterial3D]:
	on._piece(_draw_trailer)
	on._piece(_draw_inside)
	on._piece(_draw_mast)
	for row: Array in [[Vector3(-1.0, 1.36, -1.1), Vector3(1.4, 1.9, 1.9)], [Vector3(0.95, 1.36, -1.1), Vector3(1.5, 1.9, 1.9)], [Vector3(0, 1.36, -1.95), Vector3(3.4, 1.9, 0.16)], [Vector3(0, 0.42, -1.1), Vector3(3.4, 0.3, 1.9)], [Vector3(-2.35, 1.5, -1.0), Vector3(0.34, 3.0, 0.34)], [Vector3(3.0, 0.75, 0.0), Vector3(1.7, 1.4, 0.8)], [Vector3(-0.95, 0.24, 0.75), Vector3(0.8, 0.46, 0.5)]]:
		on._solid(row[0], row[1])
	on._words("COUNTY EMERGENCY RADIO", Vector3(-1.0, 1.95, -0.137), 74, Color("8E2F22"))
	on._words("UNIT 2", Vector3(1.37, 1.95, -0.137), 74, Color("8E2F22"))
	on._words("46.8", Vector3(-1.0, 1.76, -0.137), 110, Color("8E2F22"))
	var lamps: Array[StandardMaterial3D] = []
	for row: Array in [[Vector3(-2.35, MAST + 0.06, -1.0), 0.07, Color("FF4330"), 400.0], [Vector3(-0.09, 1.52, -1.62), 0.011, Color("7BE08A"), 20.0], [Vector3(-0.04, 1.52, -1.62), 0.011, Color("FFB347"), 20.0]]:
		var paint := StandardMaterial3D.new()
		paint.albedo_color = row[2]
		paint.emission_enabled = true
		paint.emission = row[2]
		var ball := SphereMesh.new()
		ball.radius = row[1]
		ball.height = row[1] * 2.0
		ball.radial_segments = 10
		ball.rings = 5
		var glass := MeshInstance3D.new()
		glass.mesh = ball
		glass.material_override = paint
		glass.position = row[0]
		glass.visibility_range_end = row[3]
		glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		on.add_child(glass)
		lamps.append(paint)
	on.targets.append([0, on, AABB(Vector3(-0.34, 0.55, -1.75), Vector3(0.68, 1.6, 1.7))])
	return lamps


static func _draw_trailer(kit: Kit) -> void:
	# Walls of sheet with ribs, a gap for the door in the middle, a roof with a lip.
	var side := WHITE
	kit.box(Vector3(0, 1.36, -2.02), Vector3(3.4, 1.9, 0.06), side, Basis.IDENTITY, 0.01)
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * 1.67, 1.36, -1.1), Vector3(0.06, 1.9, 1.86), side, Basis.IDENTITY, 0.01)
		kit.box(Vector3(x * 1.025, 1.36, -0.18), Vector3(1.35, 1.9, 0.06), side, Basis.IDENTITY, 0.01)
		kit.box(Vector3(x * 1.025, 0.86, -0.145), Vector3(1.35, 0.16, 0.02), ORANGE, Basis.IDENTITY, 0.0)
		for i in 2:
			kit.box(Vector3(x * (0.42 + 1.2 * i), 1.36, -0.145), Vector3(0.05, 1.9, 0.03), side.darkened(0.12), Basis.IDENTITY, 0.004)
		kit.box(Vector3(x * 1.66, 1.36, -0.15), Vector3(0.09, 1.94, 0.09), STEEL, Basis.IDENTITY, 0.01)
		kit.box(Vector3(x * 1.66, 1.36, -2.03), Vector3(0.09, 1.94, 0.09), STEEL, Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 2.34, -1.1), Vector3(3.5, 0.07, 1.98), side.darkened(0.08), Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 2.27, -0.16), Vector3(3.44, 0.08, 0.05), STEEL, Basis.IDENTITY, 0.006)
	kit.box(Vector3(0, 0.4, -1.1), Vector3(3.44, 0.1, 1.9), DARK, Basis.IDENTITY, 0.01)
	# The door, folded back flat against the front, with its handle.
	kit.box(Vector3(0.72, 1.33, -0.115), Vector3(0.68, 1.76, 0.035), side.darkened(0.05), Basis.IDENTITY, 0.01)
	kit.box(Vector3(0.98, 1.25, -0.09), Vector3(0.03, 0.16, 0.03), DARK, Basis.IDENTITY, 0.004)
	kit.box(Vector3(0, 0.2, 0.06), Vector3(0.62, 0.04, 0.3), STEEL.darkened(0.2), Basis.IDENTITY, 0.006)
	for x: float in [-0.27, 0.27]:
		kit.box(Vector3(x, 0.28, -0.02), Vector3(0.03, 0.2, 0.2), STEEL.darkened(0.2), Basis.IDENTITY, 0.003)
	# Wheels under their arches, legs at the corners, and the drawbar with its jack.
	for z: float in [-0.12, -2.08]:
		kit.tube(Vector3(0.3, 0.33, z - 0.09), Vector3(0.3, 0.33, z + 0.09), 0.33, DARK, 20)
		kit.tube(Vector3(0.3, 0.33, z - 0.1), Vector3(0.3, 0.33, z + 0.1), 0.17, STEEL, 14)
	for x: float in [-1.5, 1.5]:
		for z: float in [-0.3, -1.9]:
			kit.tube(Vector3(x, 0.0, z), Vector3(x, 0.38, z), 0.028, STEEL, 8)
			kit.box(Vector3(x, 0.012, z), Vector3(0.17, 0.024, 0.17), STEEL.darkened(0.3), Basis.IDENTITY, 0.0)
	for z: float in [-0.6, -1.6]:
		kit.tube(Vector3(1.6, 0.4, z), Vector3(2.55, 0.42, -1.1), 0.035, DARK, 8)
	kit.tube(Vector3(2.5, 0.0, -1.1), Vector3(2.5, 0.62, -1.1), 0.03, STEEL, 8)
	kit.box(Vector3(2.62, 0.45, -1.1), Vector3(0.16, 0.09, 0.1), STEEL, Basis.IDENTITY, 0.01)
	# The panels on their frame, tilted at the sun, and the lead to the box.
	var lean := Basis(Vector3.RIGHT, 0.62)
	for x: float in [2.58, 3.42]:
		kit.box(Vector3(x, 0.95, 0.0), Vector3(0.8, 0.035, 1.3), STEEL, lean, 0.006)
		kit.box(Vector3(x, 0.95, 0.0) + lean * Vector3(0, 0.02, 0), Vector3(0.75, 0.008, 1.25), Color("1C2A44"), lean, 0.0)
		for i in 5:
			kit.box(Vector3(x, 0.95, 0.0) + lean * Vector3(0, 0.026, -0.5 + 0.25 * i), Vector3(0.75, 0.002, 0.008), STEEL.lightened(0.1), lean, 0.0)
	for x: float in [2.25, 3.0, 3.75]:
		kit.tube(Vector3(x, 0.0, -0.5), Vector3(x, 1.3, -0.5), 0.02, STEEL, 6)
		kit.tube(Vector3(x, 0.0, 0.48), Vector3(x, 0.6, 0.48), 0.02, STEEL, 6)
	kit.tube(Vector3(2.4, 0.03, -0.5), Vector3(1.6, 0.03, -0.35), 0.014, DARK, 6)
	# What she left for whoever comes: a crate by the step.
	kit.box(Vector3(-0.95, 0.24, 0.75), Vector3(0.78, 0.4, 0.46), OLIVE, Basis.IDENTITY, 0.015)
	kit.box(Vector3(-0.95, 0.46, 0.75), Vector3(0.82, 0.05, 0.5), OLIVE.darkened(0.2), Basis.IDENTITY, 0.01)
	for x: float in [-1.2, -0.7]:
		kit.box(Vector3(x, 0.4, 0.99), Vector3(0.06, 0.1, 0.014), STEEL, Basis.IDENTITY, 0.002)


static func _draw_inside(kit: Kit) -> void:
	kit.box(Vector3(0, 0.46, -1.1), Vector3(3.2, 0.03, 1.8), Color("5B5F60"), Basis.IDENTITY, 0.0)
	# The bench along the back with the rack on it, facing the door.
	kit.box(Vector3(0, 1.16, -1.78), Vector3(2.4, 0.04, 0.42), TIMBER, Basis.IDENTITY, 0.004)
	for x: float in [-0.5, 0.5]:
		kit.box(Vector3(x, 0.8, -1.78), Vector3(0.05, 0.7, 0.38), DARK, Basis.IDENTITY, 0.004)
	for row: Array in [[1.27, 0.18, OLIVE.darkened(0.15)], [1.47, 0.18, DARK], [1.68, 0.18, OLIVE.darkened(0.15)]]:
		kit.box(Vector3(0.0, row[0], -1.79), Vector3(0.5, row[1], 0.32), row[2], Basis.IDENTITY, 0.008)
		for x: float in [-0.23, 0.23]:
			kit.tube(Vector3(x, row[0], -1.632), Vector3(x, row[0], -1.6), 0.008, STEEL, 6)
	# A dial, a speaker, and knobs.
	kit.box(Vector3(0.1, 1.5, -1.626), Vector3(0.2, 0.08, 0.006), PAPER.lightened(0.25), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.13, 1.5, -1.622), Vector3(0.003, 0.06, 0.004), Color("B23A2C"), Basis.IDENTITY, 0.0)
	for i in 5:
		kit.box(Vector3(-0.07, 1.64 + 0.02 * i, -1.626), Vector3(0.2, 0.007, 0.006), DARK, Basis.IDENTITY, 0.0)
	for x: float in [-0.16, -0.06, 0.05, 0.15]:
		kit.tube(Vector3(x, 1.26, -1.635), Vector3(x, 1.26, -1.605), 0.02, DARK, 12)
	# The recorder that speaks for her, a mug, a jacket on the chair, and her note on the door frame.
	kit.box(Vector3(-0.44, 1.215, -1.74), Vector3(0.26, 0.07, 0.2), Color("6B3A2A"), Basis.IDENTITY, 0.01)
	for x: float in [-0.5, -0.38]:
		kit.tube(Vector3(x, 1.25, -1.75), Vector3(x, 1.262, -1.75), 0.045, WHITE, 14)
	kit.tube(Vector3(0.4, 1.18, -1.68), Vector3(0.4, 1.27, -1.68), 0.038, ORANGE, 12)
	kit.box(Vector3(-0.395, 1.42, -0.142), Vector3(0.14, 0.2, 0.004), PAPER.lightened(0.15), Basis(Vector3.BACK, 0.04), 0.0)
	for i in 7:
		kit.box(Vector3(-0.4 + 0.006 * (i % 2), 1.49 - 0.022 * i, -0.139), Vector3(0.1 - 0.02 * (i % 3), 0.003, 0.001), INK, Basis(Vector3.BACK, 0.04), 0.0)
	kit.box(Vector3(-0.395, 1.525, -0.139), Vector3(0.07, 0.02, 0.003), Color("9FB7B4"), Basis(Vector3.BACK, 0.06), 0.0)


static func _draw_mast(kit: Kit) -> void:
	var foot := Vector3(-2.35, 0, -1.0)
	kit.box(foot + Vector3.UP * 0.03, Vector3(0.5, 0.06, 0.5), STEEL.darkened(0.3), Basis.IDENTITY, 0.006)
	kit.lattice(foot, foot + Vector3.UP * 6.2, 0.3, 0.2, 0.022, STEEL)
	kit.tube(foot + Vector3.UP * 6.0, foot + Vector3.UP * MAST, 0.032, STEEL, 8, 0.024)
	for y: float in [6.9, 7.7, 8.5]:
		kit.tube(foot + Vector3(-0.62, y, 0), foot + Vector3(0.62, y, 0), 0.012, STEEL.lightened(0.1), 6)
	kit.tube(foot + Vector3(0, 6.7, 0), foot + Vector3(0, 6.7, 0.5), 0.012, STEEL, 6)
	kit.tube(foot + Vector3(0, 6.7, 0.5), foot + Vector3(0, 8.9, 0.5), 0.01, WHITE, 6)
	for i in 3:
		var out := Vector3(sin(TAU * i / 3.0 + 0.5), 0, cos(TAU * i / 3.0 + 0.5)) * 4.4
		if out.x > 1.0:
			out *= 0.36  # That one is tied to the roof of the trailer.
			out.y = 2.36
		kit.tube(foot + out, foot + Vector3.UP * 6.1, 0.006, STEEL.darkened(0.2), 4)
		if out.y == 0.0:
			kit.tube(foot + out, foot + out * 1.03 + Vector3.UP * 0.25, 0.018, DARK, 6)
	var from := foot + Vector3(0.1, 2.6, 0.1)
	for spot: Vector3 in [foot + Vector3(0.35, 2.42, 0.15), foot + Vector3(0.7, 2.4, 0.1)]:
		kit.tube(from, spot, 0.012, DARK, 6)
		from = spot


## The keeper's card, stained, under a tin of matches.
static func lay_card(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		var turn := Basis(Vector3.UP, 0.16)
		kit.box(Vector3(0, 0.004, 0), Vector3(0.24, 0.006, 0.32), PAPER.lightened(0.06), turn, 0.002)
		kit.box(turn * Vector3(0, 0.0075, -0.12), Vector3(0.18, 0.001, 0.018), Color("7B2B22"), turn, 0.0)
		# Shorts and longs, as he had them printed.
		var rows: Array[Array] = [[1, 0, 0, 1], [0, 0, 0], [1, 0, 1], [0, 1, 0], [1, 1, 0]]
		for i in rows.size():
			var x := -0.09
			for long: int in rows[i]:
				var wide := 0.026 if long else 0.009
				kit.box(turn * Vector3(x + wide * 0.5, 0.0075, -0.082 + i * 0.046), Vector3(wide, 0.001, 0.008), INK, turn, 0.0)
				x += wide + 0.009
			kit.box(turn * Vector3(0.055, 0.0075, -0.082 + i * 0.046), Vector3(0.075, 0.001, 0.004), INK.lightened(0.2), turn, 0.0)
		kit.box(Vector3(0.17, 0.012, 0.1), Vector3(0.065, 0.024, 0.045), Color("A33A2C"), Basis(Vector3.UP, -0.4), 0.003))
	on.targets.append([0, on, AABB(Vector3(-0.17, -0.03, -0.2), Vector3(0.34, 0.1, 0.4))])


## A signal lamp on a post with a shutter that a lever opens. It looks out to -z, over the sea.
## Returns [its glass, its beam].
static func stand_lamp(on: Node3D) -> Array:
	on._piece(func(kit: Kit) -> void:
		var at := Vector3(0, LAMP_HIGH, 0)
		kit.box(Vector3(0, 0.03, 0), Vector3(0.52, 0.06, 0.52), STEEL.darkened(0.35), Basis.IDENTITY, 0.008)
		for x: float in [-0.2, 0.2]:
			for z: float in [-0.2, 0.2]:
				kit.tube(Vector3(x, 0.06, z), Vector3(x, 0.085, z), 0.016, DARK, 6)
		kit.tube(Vector3(0, 0.06, 0), Vector3(0, 1.02, 0), 0.055, STEEL.darkened(0.25), 12, 0.045)
		kit.tube(Vector3(0, 1.0, 0), Vector3(0, 1.07, 0), 0.075, BRASS, 14)
		for x: float in [-0.265, 0.265]:
			kit.tube(Vector3(0, 1.08, 0), Vector3(x, 1.2, 0), 0.02, BRASS, 8)
			kit.tube(Vector3(x, 1.18, 0), Vector3(x, LAMP_HIGH + 0.02, 0), 0.02, BRASS, 8)
			kit.tube(Vector3(x * 0.88, LAMP_HIGH, 0), Vector3(x * 1.14, LAMP_HIGH, 0), 0.034, BRASS, 10)
		# The drum, its rims, the vent on top, and slats across the glass.
		kit.tube(at + Vector3(0, 0, 0.2), at + Vector3(0, 0, -0.2), 0.225, DARK.lightened(0.06), 24, -1.0, false)
		kit.tube(at + Vector3(0, 0, 0.2), at + Vector3(0, 0, 0.27), 0.225, DARK.lightened(0.06), 24, 0.1)
		for z: float in [-0.2, 0.19]:
			kit.tube(at + Vector3(0, 0, z - 0.014), at + Vector3(0, 0, z + 0.014), 0.238, BRASS, 24, -1.0, false)
		kit.tube(at + Vector3(0, 0.2, 0.03), at + Vector3(0, 0.31, 0.03), 0.06, DARK, 12)
		kit.tube(at + Vector3(0, 0.31, 0.03), at + Vector3(0, 0.33, 0.03), 0.085, BRASS, 12)
		for i in 7:
			var y := -0.165 + 0.055 * i
			kit.box(at + Vector3(0, y, -0.205), Vector3(sqrt(0.0484 - y * y) * 2.0, 0.006, 0.03), DARK, Basis(Vector3.RIGHT, 0.5), 0.0)
		# The lever on its right side, two grips behind, and the battery box on the ground.
		kit.tube(at + Vector3(0.24, 0.05, 0.05), at + Vector3(0.36, 0.09, 0.16), 0.011, STEEL, 6)
		kit.tube(at + Vector3(0.36, 0.09, 0.16), at + Vector3(0.36, 0.09, 0.24), 0.02, Color("A32D22"), 8)
		for x: float in [-0.13, 0.13]:
			kit.tube(at + Vector3(x, -0.05, 0.23), at + Vector3(x, -0.05, 0.36), 0.017, DARK, 8)
		kit.box(Vector3(0.52, 0.17, 0.08), Vector3(0.34, 0.3, 0.24), OLIVE, Basis(Vector3.UP, 0.2), 0.012)
		for x: float in [0.44, 0.58]:
			kit.tube(Vector3(x, 0.32, 0.08), Vector3(x, 0.35, 0.08), 0.017, BRASS, 8)
		var from := Vector3(0.44, 0.35, 0.08)
		for spot: Vector3 in [Vector3(0.36, 0.5, 0.1), Vector3(0.12, 0.8, 0.09), Vector3(0.1, 1.24, 0.12)]:
			kit.tube(from, spot, 0.01, DARK, 6)
			from = spot)
	on._solid(Vector3(0, 0.8, 0), Vector3(0.5, 1.6, 0.5))
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("5C5A50")
	paint.emission = Color("FFF1CE")
	paint.emission_energy_multiplier = 5.0
	var glass := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.21
	disc.bottom_radius = 0.21
	disc.height = 0.012
	disc.radial_segments = 24
	glass.mesh = disc
	glass.material_override = paint
	glass.rotation.x = PI * 0.5
	glass.position = Vector3(0, LAMP_HIGH, -0.185)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(glass)
	var beam := SpotLight3D.new()
	beam.position = Vector3(0, LAMP_HIGH, -0.24)
	beam.spot_range = 60.0
	beam.spot_angle = 14.0
	beam.light_energy = 6.0
	beam.light_color = Color("FFF1CE")
	beam.visible = false
	on.add_child(beam)
	on.targets.append([0, on, AABB(Vector3(-0.4, 1.0, -0.3), Vector3(0.8, 0.8, 0.7))])
	return [paint, beam]


## What the boat put down on the pier: a fish crate with a lid and a float tied to it. Returns the lid.
static func leave_crate(on: Node3D) -> Node3D:
	on._piece(func(kit: Kit) -> void:
		for y in 3:
			for z: float in [-0.29, 0.29]:
				kit.box(Vector3(0, 0.1 + 0.15 * y, z), Vector3(0.92, 0.13, 0.025), TIMBER.lightened(0.05 * (y % 2)), Basis.IDENTITY, 0.004)
			for x: float in [-0.45, 0.45]:
				kit.box(Vector3(x, 0.1 + 0.15 * y, 0), Vector3(0.025, 0.13, 0.56), TIMBER.darkened(0.05 * (y % 2)), Basis.IDENTITY, 0.004)
		for x: float in [-0.42, 0.42]:
			for z: float in [-0.26, 0.26]:
				kit.box(Vector3(x, 0.25, z), Vector3(0.05, 0.5, 0.05), TIMBER.darkened(0.2), Basis.IDENTITY, 0.004)
		kit.box(Vector3(0, 0.05, 0), Vector3(0.88, 0.03, 0.54), TIMBER.darkened(0.25), Basis.IDENTITY, 0.0)
		# Wet rope, coiled beside it, and the float.
		for turn in 3:
			for i in 14:
				var a := TAU * i / 14.0
				var b := TAU * (i + 1) / 14.0
				var r := 0.2 - 0.035 * turn
				kit.tube(Vector3(0.82 + cos(a) * r, 0.016 + 0.022 * turn, sin(a) * r), Vector3(0.82 + cos(b) * r, 0.016 + 0.022 * turn, sin(b) * r), 0.013, Color("A8966C"), 5, -1.0, false)
		kit.tube(Vector3(-0.72, 0.12, 0.1), Vector3(-0.72, 0.12, 0.42), 0.12, ORANGE, 14)
		kit.tube(Vector3(-0.72, 0.12, 0.42), Vector3(-0.72, 0.12, 0.47), 0.03, DARK, 8))
	on._solid(Vector3(0, 0.27, 0), Vector3(0.94, 0.54, 0.6), "wood")
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.51, -0.29)
	on.add_child(lid)
	on._piece(func(kit: Kit) -> void:
		for i in 4:
			kit.box(Vector3(0, 0.012, 0.075 + 0.147 * i), Vector3(0.95, 0.024, 0.137), TIMBER.lightened(0.04 * (i % 2)), Basis.IDENTITY, 0.004)
		for x: float in [-0.34, 0.34]:
			kit.box(Vector3(x, 0.034, 0.295), Vector3(0.07, 0.02, 0.54), TIMBER.darkened(0.15), Basis.IDENTITY, 0.003), lid)
	on.targets.append([0, on, AABB(Vector3(-0.47, 0.0, -0.3), Vector3(0.94, 0.6, 0.6))])
	return lid
