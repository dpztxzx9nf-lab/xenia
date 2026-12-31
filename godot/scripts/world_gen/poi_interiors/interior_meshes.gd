extends RefCounted
## The shapes of what stands inside the enterable places: medicine cabinets, carts, coolers,
## cases and crates, the wall switches and ceiling lights, and the furniture round them. Made
## as break_meshes.gd makes its own: one merged mesh for each size and colour, shared.
##
## Bold and flat. Everything stands on y = 0 with its front to +z, unless it hangs.

const Break := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")
const Kit := preload("res://scripts/map_kit.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const DARK := Color("23272e")
const ENAMEL := Color("dfe3df")
const CROSS := Color("d93a2f")
const OLIVE := Color("5e7434")
const OPAL := Color("c9ccc4")  # The lens of a light that is off.
const SOOT := Color("33302d")


# Containers. Each is a fixed part, then the part that moves, drawn round its own hinge.

static func body(style: StringName, size: Vector3, tint: Color) -> Mesh:
	return Break._make("room_%s_%s" % [style, tint.to_html()], func(kit: Kit) -> void:
		match style:
			&"med_cabinet": _cabinet(kit, size, tint)
			&"med_cart": _drawers(kit, size, tint, true)
			&"tool_chest": _drawers(kit, size, tint, false)
			&"pantry": _cupboard(kit, size, tint)
			&"gear_locker": _gear_locker(kit, size, tint)
			_: _chest(kit, style, size, tint)
	)


static func lid(style: StringName, size: Vector3, tint: Color) -> Mesh:
	return Break._make("room_lid_%s_%s" % [style, tint.to_html()], func(kit: Kit) -> void:
		match style:
			&"med_cabinet": _cabinet_door(kit, size, tint)
			&"med_cart", &"tool_chest": _drawer(kit, size, tint, style == &"med_cart")
			&"pantry": _cupboard_door(kit, size, tint)
			&"gear_locker": _gear_door(kit, size, tint)
			_: _chest_lid(kit, style, size, tint)
	)


## An open-fronted box of thin sheets, with its back to -z.
static func _shell(kit: Kit, s: Vector3, tint: Color, thick := 0.03) -> void:
	kit.box(Vector3(0, s.y * 0.5, -s.z * 0.5 + thick * 0.5), Vector3(s.x, s.y, thick), tint.darkened(0.25))
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(way * (s.x - thick) * 0.5, s.y * 0.5, 0), Vector3(thick, s.y, s.z), tint)
	for y: float in [thick * 0.5, s.y - thick * 0.5]:
		kit.box(Vector3(0, y, 0), Vector3(s.x, thick, s.z), tint)


static func _cross(kit: Kit, at: Vector3, wide: float) -> void:
	kit.box(at, Vector3(wide, wide * 0.32, 0.016), CROSS)
	kit.box(at, Vector3(wide * 0.32, wide, 0.016), CROSS)


static func _cabinet(kit: Kit, s: Vector3, tint: Color) -> void:
	_shell(kit, s, tint)
	kit.box(Vector3(0, s.y * 0.5, -0.01), Vector3(s.x - 0.05, 0.025, s.z - 0.05), Break.SHELF)
	# Bottles and boxes, to be seen once it is open.
	for row: Array in [[-0.22, 0.03, 0.09, 0.2, P.ORANGE], [-0.08, 0.03, 0.09, 0.15, P.WHITE], [0.12, 0.03, 0.18, 0.12, P.SKY],
			[-0.16, 0.43, 0.2, 0.13, CROSS], [0.1, 0.43, 0.09, 0.19, P.TEAL], [0.22, 0.43, 0.08, 0.15, P.ORANGE]]:
		if row[2] < 0.1:
			_bottle(kit, Vector3(row[0], row[1], -0.02), row[2] * 0.5, row[3], row[4])
		else:
			kit.box(Vector3(row[0], row[1] + row[3] * 0.5, -0.02), Vector3(row[2], row[3], 0.09), row[4])


static func _bottle(kit: Kit, foot: Vector3, wide: float, tall: float, tint: Color) -> void:
	kit.tube(foot, foot + Vector3.UP * tall * 0.66, wide, tint, 12)
	kit.tube(foot + Vector3.UP * tall * 0.66, foot + Vector3.UP * tall * 0.84, wide, tint, 12, wide * 0.42, false)
	kit.tube(foot + Vector3.UP * tall * 0.84, foot + Vector3.UP * tall, wide * 0.46, P.CREAM, 10)


static func _cabinet_door(kit: Kit, s: Vector3, tint: Color) -> void:
	kit.box(Vector3(s.x * 0.5, s.y * 0.5, 0), Vector3(s.x - 0.01, s.y - 0.01, 0.03), tint.lightened(0.05))
	_cross(kit, Vector3(s.x * 0.5, s.y * 0.56, 0.02), 0.3)
	kit.box(Vector3(s.x - 0.07, s.y * 0.4, 0.03), Vector3(0.035, 0.14, 0.035), P.STEEL_DARK)


static func _cupboard(kit: Kit, s: Vector3, tint: Color) -> void:
	_shell(kit, s, tint, 0.04)
	kit.box(Vector3(0, s.y * 0.5, 0), Vector3(0.035, s.y, s.z - 0.04), tint)
	var goods: Array[Color] = [P.RED, P.MUSTARD, P.GREEN, P.ORANGE, P.TEAL, P.CREAM]
	for row in 3:
		var y := 0.08 + row * 0.58
		kit.box(Vector3(-s.x * 0.25, y, -0.01), Vector3(s.x * 0.46, 0.03, s.z - 0.08), Break.SHELF)
		for k in 3:
			var tint_of := goods[(k + row * 2) % goods.size()]
			var spot := Vector3(-s.x * 0.42 + k * 0.155, y + 0.015, -0.02)
			match (k + row) % 3:
				0:
					kit.box(spot + Vector3(0, 0.115, 0), Vector3(0.12, 0.23, 0.2), tint_of)
				1:
					_bottle(kit, spot, 0.05, 0.24, tint_of)
				2:
					# Two tins, one on the other.
					for n in 2:
						kit.tube(spot + Vector3.UP * (0.105 * n), spot + Vector3.UP * (0.105 * n + 0.1), 0.055, tint_of.darkened(0.12 * n), 12)
						kit.tube(spot + Vector3.UP * (0.105 * n + 0.1), spot + Vector3.UP * (0.105 * n + 0.105), 0.058, P.STEEL, 12)
	# The other leaf stays shut.
	_leaf(kit, Vector3(0.01, 0.05, s.z * 0.5 - 0.02), Vector2(s.x * 0.5 - 0.03, s.y - 0.1), tint)


static func _leaf(kit: Kit, at: Vector3, face: Vector2, tint: Color) -> void:
	kit.box(at + Vector3(face.x * 0.5, face.y * 0.5, 0), Vector3(face.x, face.y, 0.03), tint.lightened(0.06))
	for part: float in [0.27, 0.73]:
		kit.box(at + Vector3(face.x * 0.5, face.y * part, 0.017), Vector3(face.x * 0.7, face.y * 0.36, 0.014), tint.darkened(0.12))
	kit.box(at + Vector3(face.x - 0.05, face.y * 0.5, 0.03), Vector3(0.035, 0.2, 0.035), P.STEEL)


static func _cupboard_door(kit: Kit, s: Vector3, tint: Color) -> void:
	_leaf(kit, Vector3.ZERO, Vector2(s.x * 0.5 - 0.03, s.y - 0.1), tint)


## A tall locker with a mesh window, a vest on its rail and a shelf of kit.
static func _gear_locker(kit: Kit, s: Vector3, tint: Color) -> void:
	_shell(kit, s, tint, 0.035)
	kit.box(Vector3(0, s.y * 0.78, 0), Vector3(s.x - 0.06, 0.03, s.z - 0.06), Break.SHELF)
	kit.box(Vector3(0, s.y * 0.73, 0), Vector3(s.x - 0.06, 0.03, 0.03), P.STEEL)
	kit.box(Vector3(0, 1.08, 0.0), Vector3(0.4, 0.52, 0.16), DARK, Basis.IDENTITY, 0.04)
	kit.box(Vector3(0, 1.1, 0.085), Vector3(0.26, 0.07, 0.02), P.MUSTARD)
	kit.box(Vector3(-0.12, s.y * 0.78 + 0.09, 0), Vector3(0.26, 0.15, 0.24), OLIVE)
	kit.box(Vector3(0.0, 0.17, 0.0), Vector3(0.44, 0.26, 0.28), P.CHARCOAL, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, s.y + 0.03, 0), Vector3(s.x + 0.03, 0.06, s.z + 0.03), tint.darkened(0.25))


static func _gear_door(kit: Kit, s: Vector3, tint: Color) -> void:
	var wide := s.x - 0.02
	var tall := s.y - 0.08
	kit.box(Vector3(wide * 0.5, tall * 0.5, 0), Vector3(wide, tall, 0.03), tint.lightened(0.07))
	kit.box(Vector3(wide * 0.5, tall * 0.76, 0.017), Vector3(wide * 0.66, tall * 0.2, 0.014), DARK)
	for k in 4:
		kit.box(Vector3(wide * (0.24 + 0.173 * k), tall * 0.76, 0.026), Vector3(0.03, tall * 0.2, 0.012), P.STEEL)
	kit.box(Vector3(wide * 0.5, tall * 0.56, 0.018), Vector3(wide * 0.5, 0.1, 0.014), P.MUSTARD)
	for k in 3:
		kit.box(Vector3(wide * 0.5, tall * 0.2 - k * 0.06, 0.017), Vector3(wide * 0.6, 0.025, 0.014), DARK)
	kit.box(Vector3(wide - 0.07, tall * 0.46, 0.035), Vector3(0.045, 0.18, 0.04), P.STEEL)


## A chest on castors: fixed drawers below, and the top one is the one that slides.
static func _drawers(kit: Kit, s: Vector3, tint: Color, medical: bool) -> void:
	var foot := 0.12
	var tall := s.y - foot
	var top := s.y - 0.27  # The foot of the loose drawer.
	kit.box(Vector3(0, foot + (top - foot) * 0.5, 0), Vector3(s.x, top - foot, s.z), tint)
	kit.box(Vector3(0, top + 0.12, -s.z * 0.5 + 0.02), Vector3(s.x, 0.24, 0.04), tint)
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(way * (s.x * 0.5 - 0.02), top + 0.12, 0), Vector3(0.04, 0.24, s.z), tint)
	kit.box(Vector3(0, s.y - 0.02, 0), Vector3(s.x + 0.05, 0.05, s.z + 0.05), P.STEEL if medical else DARK)
	var rows := 2 if medical else 3
	for k in rows:
		var high := (top - foot - 0.06) / rows
		var y := foot + 0.03 + high * (k + 0.5)
		kit.box(Vector3(0, y, s.z * 0.5 + 0.01), Vector3(s.x - 0.08, high - 0.04, 0.025), tint.lightened(0.09))
		kit.box(Vector3(0, y + high * 0.2, s.z * 0.5 + 0.035), Vector3(s.x * 0.5, 0.03, 0.03), P.STEEL)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (s.x * 0.5 - 0.09), foot * 0.5, z * (s.z * 0.5 - 0.09)), Vector3(0.09, foot, 0.09), P.RUBBER)
	if medical:
		_cross(kit, Vector3(-s.x * 0.5 + 0.18, foot + tall * 0.33, s.z * 0.5 + 0.03), 0.17)
		kit.box(Vector3(0.1, s.y + 0.05, -0.04), Vector3(0.34, 0.09, 0.22), P.SKY)
	else:
		kit.box(Vector3(-0.12, s.y + 0.035, 0), Vector3(0.42, 0.04, 0.05), P.STEEL, Basis(Vector3.UP, 0.25))


static func _drawer(kit: Kit, s: Vector3, tint: Color, medical: bool) -> void:
	var wide := s.x - 0.1
	var deep := s.z - 0.08
	kit.box(Vector3(0, 0.02, -deep * 0.5), Vector3(wide, 0.02, deep), Break.SHELF)
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(way * wide * 0.5, 0.07, -deep * 0.5), Vector3(0.02, 0.12, deep), Break.SHELF)
	kit.box(Vector3(0, 0.1, 0.01), Vector3(s.x - 0.08, 0.2, 0.025), tint.lightened(0.09))
	kit.box(Vector3(0, 0.13, 0.035), Vector3(s.x * 0.5, 0.03, 0.03), P.STEEL)
	var goods: Array = [CROSS, P.WHITE, P.SKY] if medical else [P.STEEL, P.MUSTARD, P.STEEL_DARK]
	for k in 3:
		kit.box(Vector3((k - 1) * wide * 0.3, 0.07, -deep * 0.45), Vector3(wide * 0.2, 0.08, deep * 0.5), goods[k])


## Everything with a lid on top: a cooler, a weapon case, a crate of parts or of supplies.
static func _chest(kit: Kit, style: StringName, s: Vector3, tint: Color) -> void:
	var tall := s.y * 0.84
	var wood := style == &"parts_crate" or style == &"supply_crate"
	var thick := 0.05
	kit.box(Vector3(0, 0.03, 0), Vector3(s.x - 0.02, 0.06, s.z - 0.02), tint.darkened(0.3))
	if wood:
		# Laid of boards, with a gap between them.
		var rows := maxi(2, roundi(tall / 0.17))
		var high := tall / rows
		for row in rows:
			var y := high * (row + 0.5)
			for way: float in [-1.0, 1.0]:
				var shade := tint.darkened(0.05 * ((row * 2 + int(way > 0.0)) % 3))
				kit.worked(Vector3(way * (s.x - thick) * 0.5, y, 0), Vector3(thick, high - 0.012, s.z), shade, 0.006)
				kit.worked(Vector3(0, y, way * (s.z - thick) * 0.5), Vector3(s.x - thick * 2.0, high - 0.012, thick), shade, 0.006)
	else:
		for way: float in [-1.0, 1.0]:
			kit.worked(Vector3(way * (s.x - thick) * 0.5, tall * 0.5, 0), Vector3(thick, tall, s.z), tint, 0.018)
			kit.worked(Vector3(0, tall * 0.5, way * (s.z - thick) * 0.5), Vector3(s.x - thick, tall, thick), tint, 0.018)
	var filled := tall * 0.62
	kit.box(Vector3(0, filled, 0), Vector3(s.x - thick * 2.0, 0.03, s.z - thick * 2.0), DARK)
	var face := s.z * 0.5
	if wood:
		for way: float in [-1.0, 1.0]:
			for x: float in [-1.0, 1.0]:
				kit.worked(Vector3(x * (s.x * 0.5 - 0.045), tall * 0.5, way * (face + 0.011)), Vector3(0.09, tall, 0.024), tint.darkened(0.2), 0.006)
				for y: float in [0.12, 0.5, 0.88]:
					kit.tube(Vector3(x * (s.x * 0.5 - 0.045), tall * y, way * (face + 0.022)), Vector3(x * (s.x * 0.5 - 0.045), tall * y, way * (face + 0.03)), 0.011, P.STEEL, 6)
			# A rope to carry it by.
			var end := way * s.x * 0.5
			for part: Array in [[-0.1, 0.72, 0.0, -0.06, 0.6, 0.035], [-0.06, 0.6, 0.035, 0.06, 0.6, 0.035], [0.06, 0.6, 0.035, 0.1, 0.72, 0.0]]:
				kit.tube(Vector3(end + way * part[2], tall * part[1], part[0]), Vector3(end + way * part[5], tall * part[4], part[3]), 0.012, P.CREAM, 6)
		if style == &"supply_crate":
			kit.box(Vector3(0, tall * 0.5, face + 0.006), Vector3(0.3, 0.2, 0.014), P.CREAM)
			for k in 3:
				kit.box(Vector3(-0.03 * (k % 2), tall * 0.5 + 0.055 - k * 0.05, face + 0.014), Vector3(0.22 - 0.06 * (k % 2), 0.018, 0.002), DARK)
	elif style == &"cooler":
		kit.box(Vector3(0, tall * 0.55, face + 0.008), Vector3(s.x * 0.7, tall * 0.36, 0.02), P.WHITE)
		kit.box(Vector3(0, tall * 0.55, face + 0.02), Vector3(s.x * 0.5, 0.06, 0.02), P.NAVY)
		kit.box(Vector3(s.x * 0.36, 0.13, face + 0.008), Vector3(0.22, 0.12, 0.02), DARK)
	else:
		# A hard case: ribs down its sides, caps on its corners, two latches.
		for way: float in [-1.0, 1.0]:
			kit.worked(Vector3(way * s.x * 0.3, tall - 0.05, face + 0.012), Vector3(0.075, 0.12, 0.024), P.STEEL, 0.006)
			for x: float in [-1.0, 1.0]:
				kit.worked(Vector3(x * (s.x * 0.5 - 0.03), 0.045, way * (face - 0.03)), Vector3(0.09, 0.09, 0.09), DARK, 0.02)
			for k in 5:
				kit.worked(Vector3((k - 2) * s.x * 0.2, tall * 0.5, -face - 0.006), Vector3(0.04, tall * 0.8, 0.02), tint.darkened(0.12), 0.007)
			for z: float in [-0.25, 0.25]:
				kit.worked(Vector3(way * (s.x * 0.5 + 0.006), tall * 0.45, z * s.z), Vector3(0.02, tall * 0.7, 0.04), tint.darkened(0.12), 0.007)
		kit.box(Vector3(0, tall * 0.42, face + 0.01), Vector3(s.x * 0.42, 0.1, 0.02), P.MUSTARD)
	var goods: Array = {
		&"cooler": [P.RED, P.GREEN, P.MUSTARD], &"armory_case": [OLIVE, P.STEEL_DARK, P.MUSTARD],
		&"parts_crate": [P.STEEL, P.RUST, P.STEEL_DARK],
	}.get(style, [P.TEAL, P.CREAM, P.ORANGE])
	for k in 3:
		kit.box(Vector3((k - 1) * s.x * 0.28, filled + 0.05, 0.02 * (k - 1)), Vector3(s.x * 0.2, 0.1, s.z * 0.5), goods[k], Basis(Vector3.UP, 0.2 * (k - 1)))


## Hinged along its back edge, reaching out along +z.
static func _chest_lid(kit: Kit, style: StringName, s: Vector3, tint: Color) -> void:
	var tall := s.y * 0.16
	var wood := style == &"parts_crate" or style == &"supply_crate"
	if wood:
		var boards := maxi(3, roundi(s.z / 0.15))
		var deep := (s.z + 0.03) / boards
		for k in boards:
			kit.worked(Vector3(0, tall * 0.5, (k + 0.5) * deep - 0.015), Vector3(s.x + 0.03, minf(tall, 0.05), deep - 0.01), tint.lightened(0.07).darkened(0.05 * (k % 3)), 0.007)
		for x: float in [-0.36, 0.36]:
			kit.worked(Vector3(x * s.x, tall * 0.5 + minf(tall, 0.05) * 0.5 + 0.011, s.z * 0.5), Vector3(0.085, 0.024, s.z - 0.02), tint.darkened(0.2), 0.005)
			kit.worked(Vector3(x * s.x, tall * 0.5 - 0.03, s.z + 0.02), Vector3(0.05, 0.1, 0.014), P.STEEL, 0.004)
	else:
		kit.worked(Vector3(0, tall * 0.5, s.z * 0.5), Vector3(s.x + 0.03, tall, s.z + 0.03), P.WHITE if style == &"cooler" else tint.lightened(0.07), 0.025)
		kit.worked(Vector3(0, tall + 0.004, s.z * 0.5), Vector3(s.x * 0.8, 0.02, s.z * 0.68), P.WHITE.darkened(0.06) if style == &"cooler" else tint, 0.008)
		kit.worked(Vector3(0, tall * 0.5, s.z + 0.035), Vector3(0.26, 0.04, 0.05), DARK, 0.012)


# Lights and switches

## The pan of a ceiling light. y = 0 is the ceiling, or the end of its rod, and it hangs down.
static func fixture(style: StringName, rod: float) -> Mesh:
	return Break._make("room_light_%s_%.2f" % [style, rod], func(kit: Kit) -> void:
		if style == &"lantern":
			# An enamelled shade on its chain, over a glass in a wire cage.
			kit.tube(Vector3(0, 0, 0), Vector3(0, -0.03, 0), 0.07, P.STEEL_DARK, 14)
			kit.tube(Vector3(0, 0, 0), Vector3(0, -rod, 0), 0.01, P.STEEL_DARK, 8)
			kit.tube(Vector3(0, -rod, 0), Vector3(0, -rod - 0.07, 0), 0.045, P.STEEL_DARK, 14)
			kit.tube(Vector3(0, -rod - 0.05, 0), Vector3(0, -rod - 0.14, 0), 0.07, P.GREEN.darkened(0.25), 20, 0.24, false)
			kit.tube(Vector3(0, -rod - 0.055, 0), Vector3(0, -rod - 0.142, 0), 0.06, P.WHITE, 20, 0.232, false)
			for k in 4:
				var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 4.0) * 0.085
				kit.tube(way + Vector3(0, -rod - 0.1, 0), way + Vector3(0, -rod - 0.3, 0), 0.005, P.STEEL_DARK, 6)
			kit.tube(Vector3(0, -rod - 0.295, 0), Vector3(0, -rod - 0.31, 0), 0.09, P.STEEL_DARK, 14)
			return
		if rod > 0.0:
			for x: float in [-0.3, 0.3]:
				kit.box(Vector3(x, -rod * 0.5, 0), Vector3(0.035, rod, 0.035), P.STEEL_DARK)
		if style == &"bay":
			kit.box(Vector3(0, -rod - 0.05, 0), Vector3(0.7, 0.1, 0.34), P.STEEL_DARK)
			kit.tube(Vector3(0, -rod - 0.1, 0), Vector3(0, -rod - 0.36, 0), 0.2, P.GREEN, 14, 0.52, false)
			kit.tube(Vector3(0, -rod - 0.13, 0), Vector3(0, -rod - 0.35, 0), 0.17, P.WHITE, 14, 0.49, false)
			return
		kit.box(Vector3(0, -rod - 0.04, 0), Vector3(1.3, 0.08, 0.32), P.STEEL)
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(0, -rod - 0.09, way * 0.15), Vector3(1.3, 0.05, 0.03), P.STEEL_DARK)
			kit.box(Vector3(way * 0.635, -rod - 0.1, 0), Vector3(0.035, 0.09, 0.32), P.STEEL_DARK))


## The part that shines, under the pan. A broken one leaves two stumps and a hanging tube.
static func lens(style: StringName, rod: float, broken: bool) -> Mesh:
	return Break._make("room_lens_%s_%.2f_%s" % [style, rod, broken], func(kit: Kit) -> void:
		if style == &"lantern":
			if broken:
				kit.tube(Vector3(0, -rod - 0.28, 0), Vector3(0, -rod - 0.295, 0), 0.06, Color.WHITE, 12)
			else:
				kit.tube(Vector3(0, -rod - 0.1, 0), Vector3(0, -rod - 0.2, 0), 0.045, Color.WHITE, 14, 0.068)
				kit.tube(Vector3(0, -rod - 0.2, 0), Vector3(0, -rod - 0.295, 0), 0.068, Color.WHITE, 14, 0.05)
			return
		if style == &"bay":
			if broken:
				kit.box(Vector3(0, -rod - 0.2, 0), Vector3(0.12, 0.12, 0.12), Color.WHITE)
			else:
				kit.tube(Vector3(0, -rod - 0.3, 0), Vector3(0, -rod - 0.35, 0), 0.45, Color.WHITE, 14)
		elif broken:
			for way: float in [-1.0, 1.0]:
				kit.box(Vector3(way * 0.54, -rod - 0.1, 0), Vector3(0.14, 0.05, 0.12), Color.WHITE)
			kit.box(Vector3(0.36, -rod - 0.2, 0.05), Vector3(0.3, 0.035, 0.035), Color.WHITE, Basis(Vector3.BACK, 0.9))
		else:
			kit.box(Vector3(0, -rod - 0.105, 0), Vector3(1.22, 0.05, 0.25), Color.WHITE))


## A wall plate, its back to -z and its middle at the origin.
static func switch_plate() -> Mesh:
	return Break._make("room_switch", func(kit: Kit) -> void:
		kit.box(Vector3(0, 0, 0.01), Vector3(0.17, 0.25, 0.02), P.CREAM)
		kit.box(Vector3(0, 0, 0.022), Vector3(0.09, 0.15, 0.01), DARK))


static func switch_rocker() -> Mesh:
	return Break._make("room_rocker", func(kit: Kit) -> void:
		kit.box(Vector3(0, 0, 0.018), Vector3(0.07, 0.13, 0.03), P.WHITE))


# Things of wood that give way. `long` runs along x, and it stands in the plane z = 0.

static func barrier(style: StringName, size: Vector3, tint: Color, broken: bool) -> Mesh:
	return Break._make("room_%s_%.2f_%.2f_%s_%s" % [style, size.x, size.y, tint.to_html(), broken], func(kit: Kit) -> void:
		if broken:
			_stumps(kit, size, tint)
		elif style == &"rack":
			_rack(kit, size, tint)
		else:
			_boards(kit, size, tint))


## Posts with boards nailed across: rough, with gaps to see through.
static func _boards(kit: Kit, s: Vector3, tint: Color) -> void:
	for x: float in [-1.0, 0.0, 1.0]:
		kit.box(Vector3(x * (s.x * 0.5 - 0.05), s.y * 0.5, -0.045), Vector3(0.1, s.y, 0.08), tint.darkened(0.25))
	var rows := maxi(roundi(s.y / 0.27), 2)
	for k in rows:
		var y := (k + 0.5) * s.y / rows
		var lean := (0.012 if k % 2 else -0.014) * (1.0 + 0.4 * (k % 3))
		kit.box(Vector3(0, y, 0.022), Vector3(s.x - 0.02 * (k % 3), s.y / rows * 0.82, 0.045), tint.darkened(0.07 * (k % 3)), Basis(Vector3.BACK, lean))
		for x: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (s.x * 0.5 - 0.06), y, 0.05), Vector3(0.035, 0.035, 0.015), DARK)


## A free-standing rack of goods with a slatted back.
static func _rack(kit: Kit, s: Vector3, tint: Color) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (s.x * 0.5 - 0.03), s.y * 0.5, z * (s.z * 0.5 - 0.025)), Vector3(0.06, s.y, 0.05), tint.darkened(0.15))
		kit.box(Vector3(x * (s.x * 0.5 - 0.03), s.y * 0.5, 0), Vector3(0.03, s.y - 0.1, s.z - 0.08), tint.darkened(0.1))
	kit.box(Vector3(0, s.y * 0.5, 0), Vector3(s.x - 0.1, s.y - 0.06, 0.025), tint.darkened(0.08))
	var goods: Array[Color] = [P.MUSTARD, P.RED, P.TEAL, P.ORANGE, P.SKY, P.GREEN]
	for row in 2:
		var y := 0.1 + row * (s.y - 0.14) * 0.5
		kit.box(Vector3(0, y, 0), Vector3(s.x - 0.07, 0.035, s.z - 0.01), tint)
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(0, y + 0.01, way * (s.z * 0.5 - 0.008)), Vector3(s.x - 0.07, 0.055, 0.016), tint.lightened(0.12))
			var x := -s.x * 0.5 + 0.12
			var k := row * 5 + int(way > 0.0) * 2
			while x < s.x * 0.5 - 0.32:
				x = _goods(kit, Vector3(x, y + 0.018, way * s.z * 0.26), k % 5, goods[(k * 5 + row) % goods.size()], 2 + k % 2, s.x * 0.5 - 0.1) + 0.05
				k += 1
	kit.box(Vector3(0, s.y - 0.02, 0), Vector3(s.x, 0.04, s.z), tint)


## A few of one thing side by side: cartons, tins, bottles, jars, or a gap where they were. Says
## where the next may start.
static func _goods(kit: Kit, at: Vector3, kind: int, tint: Color, count: int, end: float) -> float:
	if kind == 4:
		return at.x + 0.22
	var step: float = [0.2, 0.125, 0.11, 0.14][kind]
	for k in count:
		if at.x + step > end:
			break
		var foot := at + Vector3(step * 0.5, 0, 0.012 * (k % 2))
		match kind:
			0:
				kit.box(foot + Vector3(0, 0.14, 0), Vector3(0.18, 0.28, 0.07), tint, Basis(Vector3.UP, 0.2 * (k % 2)))
				kit.box(foot + Vector3(0, 0.16, 0), Vector3(0.12, 0.1, 0.076), P.WHITE, Basis(Vector3.UP, 0.2 * (k % 2)))
			1:
				for up in 2 - k % 2:
					var low := foot + Vector3(0, up * 0.13, 0)
					kit.tube(low, low + Vector3(0, 0.128, 0), 0.054, P.STEEL, 10)
					kit.tube(low + Vector3(0, 0.018, 0), low + Vector3(0, 0.11, 0), 0.0555, tint, 10, -1.0, false)
			2:
				kit.tube(foot, foot + Vector3(0, 0.17, 0), 0.044, tint, 10)
				kit.tube(foot + Vector3(0, 0.17, 0), foot + Vector3(0, 0.23, 0), 0.044, tint, 10, 0.017)
				kit.tube(foot + Vector3(0, 0.23, 0), foot + Vector3(0, 0.29, 0), 0.018, P.WHITE, 8)
				kit.tube(foot + Vector3(0, 0.05, 0), foot + Vector3(0, 0.13, 0), 0.0455, P.CREAM, 10, -1.0, false)
			_:
				kit.tube(foot, foot + Vector3(0, 0.14, 0), 0.06, tint, 10)
				kit.tube(foot + Vector3(0, 0.14, 0), foot + Vector3(0, 0.17, 0), 0.054, P.WHITE, 10)
		at.x += step
	return at.x


static func _stumps(kit: Kit, s: Vector3, tint: Color) -> void:
	for row: Array in [[-0.5, 0.3, 0.1], [-0.28, 0.12, 0.2], [0.05, 0.2, 0.1], [0.3, 0.1, 0.24], [0.5, 0.26, 0.1]]:
		var x: float = row[0] * (s.x - 0.1)
		kit.box(Vector3(x, row[1] * 0.5, -0.03), Vector3(row[2], row[1], 0.07), tint.darkened(0.15))
		kit.box(Vector3(x - 0.02, row[1] + 0.03, -0.03), Vector3(0.04, 0.1, 0.05), P.TIMBER_LIGHT.lightened(0.12), Basis(Vector3.BACK, 0.22))
