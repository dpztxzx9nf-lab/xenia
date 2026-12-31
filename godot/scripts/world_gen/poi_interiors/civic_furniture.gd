extends RefCounted
## What the big halls of a city are worked in with: the ward, the bank, the police, the fire house,
## the hotel and the department store. Drawn and answered as room_furniture.gd does it, which hands
## over what it does not know itself: on y = 0 with the front to +z, or hung with the back at z = 0.
##
## As there, nothing here has a door or a drawer. What does is a container, see poi_container.gd.

const Kit := preload("res://scripts/map_kit.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const PAPER := Color("f1ead6")
const INK := Color("4b4a52")
const DARK := Color("23272e")
const LINEN := Color("eee8da")
const CLOTH: Array[Color] = [P.NAVY, P.BRICK, P.CREAM, P.SAGE, P.CHARCOAL, P.MUSTARD, P.TEAL]


static func furnish(kit: Kit, what: StringName, size: Vector3, tint: Color) -> Array[Array]:
	match what:
		&"office_desk": return _office_desk(kit, size, tint)
		&"task_chair": return _task_chair(kit, tint)
		&"divider": return _divider(kit, size, tint)
		&"whiteboard": return _whiteboard(kit, size)
		&"bench": return _bench(kit, size, tint)
		&"vitals": return _vitals(kit)
		&"overbed": return _overbed(kit)
		&"wheelchair": return _wheelchair(kit, tint)
		&"basin": return _basin(kit)
		&"xray": return _xray(kit)
		&"queue": return _queue(kit, size.x, tint)
		&"turnout": return _turnout(kit, size.x)
		&"hose_rack": return _hose_rack(kit)
		&"laid_hose": return _laid_hose(kit, size.z)
		&"wall_ladder": return _wall_ladder(kit, size.x)
		&"workbench": return _workbench(kit, size.x)
		&"prep_table": return _prep_table(kit, size)
		&"pot_rail": return _pot_rail(kit, size)
		&"sink": return _sink(kit, size.x)
		&"key_rack": return _key_rack(kit, size)
		&"trolley": return _trolley(kit, tint)
		&"clothes_rail": return _clothes_rail(kit, size.x, tint)
		&"folded": return _folded(kit, size, tint)
		&"form": return _form(kit, tint)
		&"mattress": return _mattress(kit)
		&"cell_basin": return _cell_basin(kit)
	return []


# At a desk

## A steel desk with a dead computer on it.
static func _office_desk(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * (s.x * 0.5 - 0.05), 0.02, 0), Vector3(0.07, 0.04, s.z - 0.06), P.STEEL_DARK, Basis.IDENTITY, 0.012)
		kit.box(Vector3(x * (s.x * 0.5 - 0.05), s.y * 0.5, 0), Vector3(0.05, s.y - 0.06, 0.09), P.STEEL_DARK)
	kit.box(Vector3(0, s.y - 0.02, 0), Vector3(s.x, 0.04, s.z), tint, Basis.IDENTITY, 0.015)
	kit.box(Vector3(0, s.y * 0.62, s.z * 0.5 - 0.09), Vector3(s.x - 0.14, s.y * 0.5, 0.02), tint.darkened(0.12))
	# The screen looks at whoever sits at -z.
	var on := Vector3(0.08, s.y, 0.12)
	kit.box(on + Vector3(0, 0.008, 0), Vector3(0.24, 0.016, 0.17), DARK, Basis.IDENTITY, 0.006)
	kit.box(on + Vector3(0, 0.11, 0.02), Vector3(0.05, 0.2, 0.02), DARK)
	var tip := Basis(Vector3.RIGHT, 0.1)
	kit.box(on + Vector3(0, 0.3, 0), Vector3(0.54, 0.33, 0.03), DARK, tip, 0.01)
	kit.box(on + Vector3(0, 0.303, -0.017), Vector3(0.505, 0.285, 0.004), Color("3a444f"), tip)
	kit.box(Vector3(0.08, s.y + 0.012, -0.16), Vector3(0.44, 0.02, 0.14), DARK, Basis.IDENTITY, 0.007)
	for row in 4:
		kit.box(Vector3(0.08, s.y + 0.024, -0.206 + row * 0.03), Vector3(0.41, 0.006, 0.022), P.SLATE)
	kit.box(Vector3(0.4, s.y + 0.014, -0.15), Vector3(0.06, 0.024, 0.1), DARK, Basis(Vector3.UP, 0.2), 0.01)
	_sheets(kit, Vector3(-s.x * 0.33, s.y, -0.08), 6)
	_sheets(kit, Vector3(-s.x * 0.31, s.y, 0.2), 3)
	return [[Vector3(0, s.y * 0.5, 0), s]]


static func _sheets(kit: Kit, at: Vector3, count: int) -> void:
	for k in count:
		kit.box(at + Vector3(0.012 * (k % 3), 0.002 + k * 0.0035, 0.008 * (k % 2)), Vector3(0.21, 0.003, 0.297), PAPER.darkened(0.03 * (k % 2)), Basis(Vector3.UP, 0.12 * (k % 3) - 0.1))
	for line in 5:
		kit.box(at + Vector3(0.012, count * 0.0035 + 0.002, -0.09 + line * 0.035), Vector3(0.13 - 0.03 * (line % 2), 0.001, 0.006), INK)


static func _task_chair(kit: Kit, tint: Color) -> Array[Array]:
	for k in 5:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 5.0)
		kit.tube(Vector3(0, 0.1, 0), way * 0.28 + Vector3(0, 0.07, 0), 0.022, DARK, 8, 0.016)
		kit.tube(way * 0.28 + Vector3(-0.015, 0.03, 0), way * 0.28 + Vector3(0.015, 0.03, 0), 0.03, P.RUBBER, 10)
	kit.tube(Vector3(0, 0.08, 0), Vector3(0, 0.42, 0), 0.026, P.STEEL_DARK, 10)
	kit.box(Vector3(0, 0.46, 0), Vector3(0.48, 0.08, 0.46), tint, Basis.IDENTITY, 0.035)
	kit.box(Vector3(0, 0.6, -0.24), Vector3(0.05, 0.3, 0.025), DARK, Basis(Vector3.RIGHT, -0.1))
	kit.box(Vector3(0, 0.8, -0.24), Vector3(0.43, 0.46, 0.07), tint, Basis(Vector3.RIGHT, -0.12), 0.035)
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * 0.27, 0.56, -0.02), Vector3(0.03, 0.2, 0.05), DARK)
		kit.box(Vector3(x * 0.27, 0.67, 0.0), Vector3(0.06, 0.03, 0.26), DARK, Basis.IDENTITY, 0.012)
	return [[Vector3(0, 0.5, -0.02), Vector3(0.52, 1.0, 0.52)]]


## Cloth stretched on a frame between two desks, with what was pinned to it.
static func _divider(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	kit.box(Vector3(0, s.y * 0.5 + 0.03, 0), Vector3(s.x - 0.05, s.y - 0.1, 0.045), tint, Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, s.y - 0.015, 0), Vector3(s.x, 0.03, 0.06), P.STEEL)
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * (s.x * 0.5 - 0.015), s.y * 0.5, 0), Vector3(0.03, s.y, 0.06), P.STEEL)
		kit.box(Vector3(x * (s.x * 0.5 - 0.1), 0.015, 0), Vector3(0.06, 0.03, 0.36), P.STEEL_DARK)
	for side: float in [-1.0, 1.0]:
		for k in 3:
			kit.box(Vector3((k - 1.0) * s.x * 0.24 + 0.05 * side, s.y * 0.76 - 0.06 * (k % 2), side * 0.026), Vector3(0.2, 0.27, 0.003), [PAPER, P.MUSTARD.lightened(0.4), PAPER][k], Basis(Vector3.BACK, 0.05 * (k - 1)))
	return [[Vector3(0, s.y * 0.5, 0), Vector3(s.x, s.y, 0.08)]]


## What was last worked out on it is still there: streets, a ring round one block, and a list.
static func _whiteboard(kit: Kit, s: Vector3) -> Array[Array]:
	kit.box(Vector3(0, 0, 0.012), Vector3(s.x, s.y, 0.024), P.STEEL, Basis.IDENTITY, 0.006)
	kit.box(Vector3(0, 0, 0.025), Vector3(s.x - 0.06, s.y - 0.06, 0.004), Color("f4f3ec"))
	kit.box(Vector3(0, -s.y * 0.5 - 0.01, 0.05), Vector3(s.x * 0.6, 0.02, 0.09), P.STEEL)
	for k in 3:
		kit.tube(Vector3(-0.2 + k * 0.15, -s.y * 0.5 + 0.012, 0.055), Vector3(-0.09 + k * 0.15, -s.y * 0.5 + 0.012, 0.06), 0.009, [P.RED, P.NAVY, DARK][k], 8)
	var z := 0.0285
	var left := -s.x * 0.24
	for k in 4:
		kit.box(Vector3(left, s.y * (0.27 - k * 0.18), z), Vector3(s.x * 0.4, 0.012, 0.002), P.NAVY, Basis(Vector3.BACK, 0.03 * (k % 2)))
		kit.box(Vector3(left + s.x * (k - 1.5) * 0.11, 0, z), Vector3(0.012, s.y * 0.66, 0.002), P.NAVY, Basis(Vector3.BACK, -0.04 * (k % 2)))
	for k in 14:
		var a := Vector2.from_angle(TAU * k / 14.0) * 0.15
		var c := Vector2.from_angle(TAU * (k + 1) / 14.0) * 0.15
		kit.tube(Vector3(left + 0.1 + a.x, 0.06 + a.y, z), Vector3(left + 0.1 + c.x, 0.06 + c.y, z), 0.007, P.RED, 5)
	for k in 6:
		var wide := s.x * (0.3 - 0.05 * ((k * 5) % 3))
		kit.box(Vector3(s.x * 0.1 + wide * 0.5, s.y * (0.34 - k * 0.125), z), Vector3(wide, 0.02, 0.002), P.RED if k == 0 else DARK)
		if k in [2, 3]:
			kit.box(Vector3(s.x * 0.1 + wide * 0.5, s.y * (0.34 - k * 0.125), z + 0.001), Vector3(wide + 0.06, 0.008, 0.002), P.RED, Basis(Vector3.BACK, 0.05))
	return []


static func _bench(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * (s.x * 0.5 - 0.22), s.y * 0.5, 0), Vector3(0.05, s.y - 0.04, 0.05), P.STEEL_DARK)
		kit.box(Vector3(x * (s.x * 0.5 - 0.22), 0.015, 0), Vector3(0.06, 0.03, s.z), P.STEEL_DARK)
	for k in 3:
		kit.box(Vector3(0, s.y - 0.02, (k - 1) * s.z / 3.0), Vector3(s.x, 0.04, s.z / 3.0 - 0.015), tint.lightened(0.05 * (k % 2)), Basis.IDENTITY, 0.012)
	return [[Vector3(0, s.y * 0.5, 0), s]]


# On a ward

## What watched over somebody, on its pole.
static func _vitals(kit: Kit) -> Array[Array]:
	for k in 5:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 5.0)
		kit.tube(Vector3(0, 0.09, 0), way * 0.25 + Vector3(0, 0.065, 0), 0.016, P.STEEL, 8)
		kit.tube(way * 0.25 + Vector3(0, 0, 0), way * 0.25 + Vector3(0, 0.055, 0), 0.026, P.RUBBER, 10)
	kit.tube(Vector3(0, 0.07, 0), Vector3(0, 1.3, 0), 0.018, P.STEEL, 10)
	kit.box(Vector3(0, 1.42, 0.02), Vector3(0.36, 0.29, 0.12), P.WHITE, Basis(Vector3.RIGHT, -0.1), 0.02)
	kit.box(Vector3(-0.03, 1.435, 0.083), Vector3(0.25, 0.2, 0.004), DARK, Basis(Vector3.RIGHT, -0.1))
	for k in 4:
		kit.box(Vector3(0.14, 1.35 + k * 0.045, 0.088), Vector3(0.028, 0.022, 0.01), [P.RED, P.TEAL, P.MUSTARD, P.SLATE][k], Basis(Vector3.RIGHT, -0.1))
	# A basket, and leads that hang where they were pulled off.
	kit.box(Vector3(0, 0.86, 0.08), Vector3(0.26, 0.012, 0.18), P.STEEL)
	for z: float in [0.0, 0.17]:
		kit.box(Vector3(0, 0.93, z), Vector3(0.26, 0.01, 0.01), P.STEEL)
	for k in 3:
		var x := -0.1 + k * 0.05
		kit.tube(Vector3(x, 1.29, 0.06), Vector3(x - 0.05, 0.94, 0.15), 0.005, [P.RED, P.WHITE, DARK][k], 5)
		kit.tube(Vector3(x - 0.05, 0.94, 0.15), Vector3(x - 0.03, 0.62 + 0.06 * k, 0.21), 0.005, [P.RED, P.WHITE, DARK][k], 5)
	return [[Vector3(0, 0.78, 0.02), Vector3(0.36, 1.56, 0.3)]]


## The table that swings over a bed, with a tray that was brought and not eaten.
static func _overbed(kit: Kit) -> Array[Array]:
	for x: float in [-0.16, 0.16]:
		kit.box(Vector3(x, 0.05, 0), Vector3(0.04, 0.03, 0.6), P.STEEL_DARK)
	kit.box(Vector3(0, 0.05, -0.27), Vector3(0.36, 0.03, 0.05), P.STEEL_DARK)
	kit.box(Vector3(0, 0.45, -0.27), Vector3(0.07, 0.8, 0.04), P.STEEL)
	kit.box(Vector3(0, 0.86, 0), Vector3(0.78, 0.03, 0.4), P.TIMBER_LIGHT, Basis.IDENTITY, 0.012)
	kit.box(Vector3(-0.1, 0.882, 0.01), Vector3(0.38, 0.012, 0.28), P.SKY, Basis.IDENTITY, 0.005)
	kit.tube(Vector3(-0.14, 0.888, 0.0), Vector3(-0.14, 0.905, 0.0), 0.08, P.WHITE, 16, 0.1)
	kit.tube(Vector3(0.02, 0.888, 0.05), Vector3(0.02, 0.97, 0.05), 0.03, P.TEAL, 12, 0.036)
	return [[Vector3(0, 0.44, 0), Vector3(0.78, 0.88, 0.6)]]


static func _wheelchair(kit: Kit, tint: Color) -> Array[Array]:
	for side: float in [-1.0, 1.0]:
		var x := side * 0.3
		var mid := Vector3(x, 0.3, -0.08)
		for k in 16:
			var a := Vector2.from_angle(TAU * k / 16.0)
			var c := Vector2.from_angle(TAU * (k + 1) / 16.0)
			kit.tube(mid + Vector3(0, a.x, a.y) * 0.29, mid + Vector3(0, c.x, c.y) * 0.29, 0.014, P.RUBBER, 6)
			kit.tube(mid + Vector3(side * 0.03, a.x * 0.25, a.y * 0.25), mid + Vector3(side * 0.03, c.x * 0.25, c.y * 0.25), 0.007, P.STEEL, 5)
			if k % 2 == 0:
				kit.tube(mid, mid + Vector3(0, a.x, a.y) * 0.28, 0.003, P.STEEL, 4)
		kit.tube(Vector3(x - 0.02, 0.08, 0.3), Vector3(x + 0.02, 0.08, 0.3), 0.08, P.RUBBER, 12)
		# The frame: up the back to a grip, along the arm and down to a foot rest.
		var line: Array[Vector3] = [Vector3(0, 0.98, -0.36), Vector3(0, 0.95, -0.26), Vector3(0, 0.46, -0.2), Vector3(0, 0.46, 0.24), Vector3(0, 0.16, 0.42), Vector3(0, 0.12, 0.52)]
		for k in line.size() - 1:
			kit.tube(line[k] + Vector3(side * 0.24, 0, 0), line[k + 1] + Vector3(side * 0.24, 0, 0), 0.012, P.STEEL, 8)
		kit.tube(Vector3(side * 0.24, 0.98, -0.4), Vector3(side * 0.24, 0.98, -0.3), 0.017, P.RUBBER, 8)
		kit.box(Vector3(side * 0.25, 0.68, 0.0), Vector3(0.05, 0.035, 0.32), DARK, Basis.IDENTITY, 0.012)
		kit.tube(Vector3(side * 0.24, 0.46, 0.14), Vector3(side * 0.24, 0.67, 0.14), 0.01, P.STEEL, 8)
		kit.box(Vector3(side * 0.13, 0.13, 0.5), Vector3(0.17, 0.015, 0.14), DARK)
	kit.box(Vector3(0, 0.47, 0.02), Vector3(0.46, 0.04, 0.42), tint, Basis.IDENTITY, 0.016)
	kit.box(Vector3(0, 0.71, -0.24), Vector3(0.46, 0.42, 0.03), tint, Basis(Vector3.RIGHT, -0.12), 0.012)
	return [[Vector3(0, 0.48, 0.02), Vector3(0.66, 0.96, 0.86)]]


## A wash basin on the wall with a long lever, a towel holder and a soap pump.
static func _basin(kit: Kit) -> Array[Array]:
	kit.box(Vector3(0, 0.0, 0.2), Vector3(0.5, 0.05, 0.4), P.WHITE, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, -0.09, 0.19), Vector3(0.42, 0.15, 0.34), P.WHITE, Basis.IDENTITY, 0.05)
	kit.box(Vector3(0, 0.023, 0.22), Vector3(0.36, 0.008, 0.25), P.STONE_LIGHT.lightened(0.25), Basis.IDENTITY, 0.004)
	kit.box(Vector3(0, 0.12, 0.012), Vector3(0.5, 0.22, 0.024), P.WHITE)
	kit.tube(Vector3(0, -0.16, 0.14), Vector3(0, -0.4, 0.14), 0.02, P.STEEL, 8)
	kit.tube(Vector3(0, -0.4, 0.14), Vector3(0, -0.4, 0.0), 0.02, P.STEEL, 8)
	kit.tube(Vector3(0, 0.02, 0.05), Vector3(0, 0.17, 0.06), 0.013, P.STEEL, 8)
	kit.tube(Vector3(0, 0.17, 0.06), Vector3(0, 0.14, 0.2), 0.012, P.STEEL, 8)
	kit.box(Vector3(0.05, 0.09, 0.08), Vector3(0.02, 0.012, 0.14), P.STEEL, Basis(Vector3.UP, 0.3))
	kit.tube(Vector3(-0.19, 0.025, 0.08), Vector3(-0.19, 0.12, 0.08), 0.025, P.TEAL, 10)
	kit.box(Vector3(0, 0.6, 0.05), Vector3(0.28, 0.32, 0.1), P.WHITE, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.41, 0.05), Vector3(0.2, 0.08, 0.004), LINEN)
	return [[Vector3(0, -0.05, 0.2), Vector3(0.5, 0.24, 0.4)]]


## Two films clipped to a lit board that went dark: a chest and a hand.
static func _xray(kit: Kit) -> Array[Array]:
	kit.box(Vector3(0, 0, 0.03), Vector3(1.0, 0.6, 0.06), P.STEEL, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0, 0.061), Vector3(0.93, 0.53, 0.004), Color("dfe8ea"))
	var bone := Color("a9bcc4")
	for k in 2:
		var x := -0.23 + k * 0.46
		kit.box(Vector3(x, 0, 0.065), Vector3(0.38, 0.47, 0.003), Color("2b3942"))
		if k == 0:
			kit.box(Vector3(x, 0.0, 0.068), Vector3(0.03, 0.42, 0.002), bone)
			for rib in 6:
				for side: float in [-1.0, 1.0]:
					kit.box(Vector3(x + side * 0.08, 0.13 - rib * 0.05, 0.068), Vector3(0.12, 0.012, 0.002), bone.darkened(0.15), Basis(Vector3.BACK, -side * 0.25))
			kit.box(Vector3(x, 0.17, 0.068), Vector3(0.26, 0.014, 0.002), bone)
		else:
			kit.box(Vector3(x, -0.05, 0.068), Vector3(0.12, 0.11, 0.002), bone.darkened(0.2))
			kit.box(Vector3(x, -0.17, 0.068), Vector3(0.06, 0.14, 0.002), bone.darkened(0.1))
			for f in 5:
				var turn := (2 - f) * 0.2
				kit.box(Vector3(x - 0.055 + f * 0.0275, 0.08 - absf(f - 1.8) * 0.018, 0.068), Vector3(0.014, 0.15, 0.002), bone, Basis(Vector3.BACK, turn))
	return []


# Where people were served

## Two posts and more with a rope between them, one of them knocked askew.
static func _queue(kit: Kit, wide: float, tint: Color) -> Array[Array]:
	var solid: Array[Array] = []
	var count := maxi(roundi(wide / 1.5), 1)
	for k in count + 1:
		var x := (float(k) / count - 0.5) * wide
		kit.tube(Vector3(x, 0, 0), Vector3(x, 0.03, 0), 0.16, P.MUSTARD.darkened(0.2), 18)
		kit.tube(Vector3(x, 0.03, 0), Vector3(x, 0.95, 0), 0.024, P.MUSTARD.darkened(0.1), 10)
		kit.tube(Vector3(x, 0.95, 0), Vector3(x, 1.0, 0), 0.036, P.MUSTARD.darkened(0.1), 12, 0.02)
		solid.append([Vector3(x, 0.5, 0), Vector3(0.2, 1.0, 0.2)])
		if k == count:
			continue
		var each := wide / count
		for n in 8:
			var a := n / 8.0
			var c := (n + 1) / 8.0
			kit.tube(Vector3(x + a * each, 0.88 - sin(a * PI) * 0.2, 0), Vector3(x + c * each, 0.88 - sin(c * PI) * 0.2, 0), 0.018, tint, 8, -1.0, false)
	return solid


# The fire house

## Open stalls, each with a turnout coat, a helmet above it and boots with the trousers round them.
static func _turnout(kit: Kit, wide: float) -> Array[Array]:
	var count := maxi(roundi(wide / 0.62), 1)
	var each := wide / count
	var deep := 0.46
	var tall := 1.95
	for k in count + 1:
		kit.box(Vector3((float(k) / count - 0.5) * wide, tall * 0.5, 0), Vector3(0.03, tall, deep), P.RED)
	for y: float in [0.1, tall - 0.34, tall - 0.015]:
		kit.box(Vector3(0, y, 0), Vector3(wide, 0.03, deep), P.RED.darkened(0.12))
	kit.box(Vector3(0, tall * 0.5, -deep * 0.5 + 0.01), Vector3(wide, tall, 0.02), P.RED.darkened(0.3))
	for k in count:
		var x := (k + 0.5 - count * 0.5) * each
		if k % 4 == 2:
			# Somebody went out in theirs.
			kit.tube(Vector3(x, 1.5, -0.2), Vector3(x, 1.52, -0.1), 0.012, P.STEEL, 8)
			continue
		var cloth := Color("b8925a") if k % 3 else Color("3c3a38")
		kit.pillow(Vector3(x, 1.14, 0.0), Vector3(each * 0.72, 0.86, 0.24), cloth, Basis.IDENTITY, 14, 6)
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(x + side * each * 0.29, 1.42, 0.02), Vector3(x + side * each * 0.36, 0.86, 0.06), 0.07, cloth.darkened(0.06), 10, 0.06)
			kit.tube(Vector3(x + side * each * 0.355, 0.95, 0.052), Vector3(x + side * each * 0.36, 0.89, 0.057), 0.068, Color("e9e58a"), 10)
			# Boots with the trousers pushed down over them, ready to be stepped into.
			kit.box(Vector3(x + side * 0.1, 0.17, 0.04), Vector3(0.11, 0.1, 0.28), P.RUBBER, Basis.IDENTITY, 0.03)
			kit.tube(Vector3(x + side * 0.1, 0.16, -0.03), Vector3(x + side * 0.1, 0.4, -0.03), 0.06, P.RUBBER, 12, 0.07)
			kit.pillow(Vector3(x + side * 0.1, 0.4, -0.02), Vector3(0.2, 0.16, 0.2), cloth.darkened(0.1), Basis.IDENTITY, 12, 4)
		for y: float in [0.86, 1.12]:
			kit.box(Vector3(x, y, 0.115), Vector3(each * 0.6, 0.05, 0.02), Color("e9e58a"), Basis.IDENTITY, 0.008)
		# The helmet: a crown with a ridge, and a brim that is longer behind.
		var top := Vector3(x, tall - 0.32, 0.02)
		var shell := P.RED if k % 3 else P.MUSTARD
		kit.box(top + Vector3(0, 0.03, -0.02), Vector3(0.28, 0.02, 0.38), shell.darkened(0.1), Basis.IDENTITY, 0.009)
		kit.pillow(top + Vector3(0, 0.08, 0), Vector3(0.23, 0.2, 0.27), shell, Basis.IDENTITY, 14, 6)
		kit.box(top + Vector3(0, 0.17, 0), Vector3(0.022, 0.03, 0.22), shell.darkened(0.15), Basis.IDENTITY, 0.008)
		kit.box(top + Vector3(0, 0.12, 0.13), Vector3(0.09, 0.1, 0.012), P.CREAM, Basis(Vector3.RIGHT, -0.2))
	return [[Vector3(0, tall * 0.5, 0), Vector3(wide, tall, deep)]]


## Rolled hoses standing in a steel rack, in two rows.
static func _hose_rack(kit: Kit) -> Array[Array]:
	var s := Vector3(1.7, 1.5, 0.5)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (s.x * 0.5 - 0.02), s.y * 0.5, z * (s.z * 0.5 - 0.02)), Vector3(0.04, s.y, 0.04), P.STEEL_DARK)
	for row in 2:
		var y := 0.16 + row * 0.72
		for z: float in [-0.16, 0.16]:
			kit.box(Vector3(0, y, z), Vector3(s.x, 0.04, 0.04), P.STEEL_DARK)
		for k in 7:
			if (k + row * 3) % 6 == 5:
				continue
			var x := -0.69 + k * 0.23
			var tint: Color = [P.CREAM, P.MUSTARD, P.CREAM, P.RED][(k + row) % 4]
			var mid := Vector3(x, y + 0.27, 0)
			for ring in 4:
				var r := 0.245 - ring * 0.052
				var wide := 0.052 - 0.002 * ring
				kit.tube(mid - Vector3(wide, 0, 0), mid + Vector3(wide, 0, 0), r, tint.darkened(0.1 * (ring % 2)), 18)
			kit.tube(mid + Vector3(-0.06, 0, 0), mid + Vector3(0.06, 0, 0), 0.05, P.STEEL, 12)
	return [[Vector3(0, s.y * 0.5, 0), s]]


## A hose laid flat to dry down the length of a bay. Nobody trips over it.
static func _laid_hose(kit: Kit, long: float) -> Array[Array]:
	var count := maxi(roundi(long / 0.5), 2)
	for k in count:
		var a := Vector3(sin(k * 0.45) * 0.12, 0.012, (float(k) / count - 0.5) * long)
		var c := Vector3(sin((k + 1) * 0.45) * 0.12, 0.012, (float(k + 1) / count - 0.5) * long)
		kit.box((a + c) * 0.5, Vector3(0.1, 0.02, a.distance_to(c) + 0.01), P.CREAM.darkened(0.08), Basis(Vector3.UP, atan2(c.x - a.x, c.z - a.z)), 0.008)
	for end: float in [-0.5, 0.5]:
		var at := Vector3(sin(0.0 if end < 0.0 else count * 0.45) * 0.12, 0.035, end * long)
		kit.tube(at, at + Vector3(0, 0, signf(end) * 0.14), 0.035, P.MUSTARD.darkened(0.15), 12, 0.042)
	return []


## A long ladder on two hooks, on its side.
static func _wall_ladder(kit: Kit, long: float) -> Array[Array]:
	for y: float in [-0.2, 0.2]:
		kit.box(Vector3(0, y, 0.12), Vector3(long, 0.07, 0.04), P.STEEL, Basis.IDENTITY, 0.01)
	var rungs := roundi(long / 0.3)
	for k in rungs:
		var x := (float(k) + 0.5) / rungs * long - long * 0.5
		kit.tube(Vector3(x, -0.18, 0.12), Vector3(x, 0.18, 0.12), 0.014, P.STEEL.darkened(0.08), 8)
	for side: float in [-0.32, 0.32]:
		kit.box(Vector3(side * long, -0.02, 0.02), Vector3(0.06, 0.6, 0.03), P.RED)
		kit.box(Vector3(side * long, -0.26, 0.09), Vector3(0.05, 0.04, 0.17), P.RED)
		kit.box(Vector3(side * long, -0.2, 0.17), Vector3(0.05, 0.12, 0.03), P.RED)
	return [[Vector3(0, 0, 0.09), Vector3(long, 0.48, 0.18)]]


## A bench with a vice, and tools on their hooks over it.
static func _workbench(kit: Kit, wide: float) -> Array[Array]:
	var y := 0.9
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.24, 0.24]:
			kit.box(Vector3(x * (wide * 0.5 - 0.06), y * 0.5, z), Vector3(0.08, y, 0.08), P.TIMBER_DARK)
	for k in 4:
		kit.box(Vector3(0, y - 0.03, -0.225 + k * 0.15), Vector3(wide, 0.06, 0.143), P.TIMBER.lightened(0.05 * (k % 2)), Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 0.22, 0), Vector3(wide - 0.1, 0.03, 0.5), P.TIMBER_DARK)
	for k in 3:
		var at := Vector3(-wide * 0.3 + k * 0.32, 0.235, 0.02)
		kit.tube(at, at + Vector3(0, 0.2, 0), 0.09, [P.RED, P.SLATE, P.MUSTARD][k], 16)
		kit.tube(at + Vector3(0, 0.2, 0), at + Vector3(0, 0.215, 0), 0.094, P.STEEL, 16)
	# The vice, open by a hand.
	var v := Vector3(wide * 0.34, y, 0.16)
	kit.box(v + Vector3(0, 0.03, -0.02), Vector3(0.16, 0.06, 0.2), P.SLATE, Basis.IDENTITY, 0.012)
	for z: float in [-0.05, 0.09]:
		kit.box(v + Vector3(0, 0.11, z), Vector3(0.17, 0.11, 0.045), P.SLATE, Basis.IDENTITY, 0.01)
	kit.tube(v + Vector3(0, 0.09, -0.05), v + Vector3(0, 0.09, 0.2), 0.018, P.STEEL, 10)
	kit.tube(v + Vector3(-0.09, 0.09, 0.19), v + Vector3(0.09, 0.09, 0.19), 0.008, P.STEEL, 8)
	# Rags and an oil can.
	kit.pillow(Vector3(-wide * 0.3, y + 0.025, 0.05), Vector3(0.24, 0.06, 0.19), P.BRICK, Basis(Vector3.UP, 0.5), 10, 4)
	kit.tube(Vector3(-0.05, y, 0.0), Vector3(-0.05, y + 0.1, 0.0), 0.05, P.STEEL_DARK, 14)
	kit.tube(Vector3(-0.05, y + 0.1, 0.0), Vector3(0.05, y + 0.24, 0.0), 0.014, P.STEEL_DARK, 8, 0.004)
	# The board behind it.
	kit.box(Vector3(0, 1.55, -0.29), Vector3(wide, 0.8, 0.02), P.TIMBER_LIGHT)
	for k in 6:
		var x := -wide * 0.4 + k * wide * 0.16
		match k % 3:
			0:
				kit.tube(Vector3(x, 1.4, -0.26), Vector3(x, 1.68, -0.26), 0.013, P.RED, 8)
				kit.box(Vector3(x, 1.72, -0.26), Vector3(0.13, 0.04, 0.04), P.STEEL_DARK, Basis.IDENTITY, 0.01)
			1:
				kit.box(Vector3(x, 1.54, -0.265), Vector3(0.032, 0.28, 0.014), P.STEEL)
				for end: float in [-1.0, 1.0]:
					kit.box(Vector3(x, 1.54 + end * 0.15, -0.265), Vector3(0.062, 0.05, 0.016), P.STEEL, Basis.IDENTITY, 0.006)
			2:
				kit.tube(Vector3(x, 1.62, -0.26), Vector3(x, 1.74, -0.26), 0.018, P.MUSTARD, 8)
				kit.tube(Vector3(x, 1.4, -0.26), Vector3(x, 1.62, -0.26), 0.006, P.STEEL, 8)
	return [[Vector3(0, y * 0.5, 0), Vector3(wide, y, 0.6)], [Vector3(0, 1.55, -0.28), Vector3(wide, 0.8, 0.06)]]


# A hotel's kitchen and hall

## Steel, with a shelf under it: a board with a knife, bowls, and pots below.
static func _prep_table(kit: Kit, s: Vector3) -> Array[Array]:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.tube(Vector3(x * (s.x * 0.5 - 0.05), 0, z * (s.z * 0.5 - 0.05)), Vector3(x * (s.x * 0.5 - 0.05), s.y - 0.03, z * (s.z * 0.5 - 0.05)), 0.022, P.STEEL, 10)
	kit.box(Vector3(0, s.y - 0.02, 0), Vector3(s.x, 0.04, s.z), P.STEEL.lightened(0.12), Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.24, 0), Vector3(s.x - 0.08, 0.025, s.z - 0.08), P.STEEL)
	kit.box(Vector3(-s.x * 0.18, s.y + 0.015, 0.03), Vector3(0.48, 0.03, 0.3), P.TIMBER_LIGHT, Basis(Vector3.UP, 0.08), 0.01)
	kit.box(Vector3(-s.x * 0.18 + 0.06, s.y + 0.034, 0.02), Vector3(0.2, 0.004, 0.04), P.STEEL, Basis(Vector3.UP, 0.5))
	kit.tube(Vector3(-s.x * 0.18 - 0.03, s.y + 0.036, 0.07), Vector3(-s.x * 0.18 - 0.12, s.y + 0.036, 0.12), 0.011, DARK, 8)
	for k in 4:
		kit.tube(Vector3(s.x * 0.2, s.y + k * 0.022, -0.06), Vector3(s.x * 0.2, s.y + 0.07 + k * 0.022, -0.06), 0.07, P.WHITE, 18, 0.14)
	for k in maxi(roundi(s.x / 0.5) - 1, 1):
		var at := Vector3(-s.x * 0.5 + 0.38 + k * 0.5, 0.253, 0.02 * (k % 2))
		var r := 0.17 - 0.02 * (k % 3)
		var tall := 0.2 + 0.05 * (k % 2)
		kit.tube(at, at + Vector3(0, tall, 0), r, P.STEEL_DARK if k % 2 else P.STEEL, 18)
		kit.tube(at + Vector3(0, tall, 0), at + Vector3(0, tall + 0.02, 0), r + 0.01, P.STEEL.lightened(0.1), 18, r * 0.4)
		kit.tube(at + Vector3(0, tall + 0.02, 0), at + Vector3(0, tall + 0.05, 0), 0.02, DARK, 8)
	return [[Vector3(0, s.y * 0.5, 0), s]]


## A rail that hangs from the ceiling over the table, `size.y` below it, with pans on hooks.
static func _pot_rail(kit: Kit, s: Vector3) -> Array[Array]:
	for x: float in [-1.0, 1.0]:
		kit.tube(Vector3(x * s.x * 0.42, 0, 0), Vector3(x * s.x * 0.42, s.y, 0), 0.008, P.STEEL_DARK, 6)
	kit.tube(Vector3(-s.x * 0.5, 0, 0), Vector3(s.x * 0.5, 0, 0), 0.016, P.STEEL_DARK, 8)
	var count := maxi(roundi(s.x / 0.34), 1)
	for k in count:
		if k % 5 == 3:
			continue
		var x := (k + 0.5) / count * s.x - s.x * 0.5
		var r := 0.12 - 0.018 * (k % 3)
		var tint: Color = [Color("b5673a"), P.STEEL, DARK][k % 3]
		kit.tube(Vector3(x, 0, 0), Vector3(x, -0.05, 0.01), 0.005, P.STEEL, 5)
		kit.box(Vector3(x, -0.15, 0.01), Vector3(0.022, 0.21, 0.009), tint.darkened(0.15))
		kit.tube(Vector3(x, -0.25 - r, -0.02), Vector3(x, -0.25 - r, 0.05), r, tint, 18, r * 1.05)
	return []


## A long steel sink with two bowls and a draining board, against a wall.
static func _sink(kit: Kit, wide: float) -> Array[Array]:
	var y := 0.9
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.24, 0.24]:
			kit.tube(Vector3(x * (wide * 0.5 - 0.05), 0, z), Vector3(x * (wide * 0.5 - 0.05), y - 0.03, z), 0.02, P.STEEL, 8)
	kit.box(Vector3(0, y - 0.02, 0), Vector3(wide, 0.04, 0.6), P.STEEL.lightened(0.1), Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, y + 0.14, -0.285), Vector3(wide, 0.3, 0.03), P.STEEL)
	for k in 2:
		var x := -wide * 0.5 + 0.32 + k * 0.5
		kit.box(Vector3(x, y - 0.17, 0.02), Vector3(0.42, 0.28, 0.42), P.STEEL_DARK, Basis.IDENTITY, 0.02)
		kit.box(Vector3(x, y + 0.001, 0.02), Vector3(0.38, 0.004, 0.38), P.STEEL_DARK.darkened(0.35))
		kit.tube(Vector3(x, y - 0.3, 0.02), Vector3(x, 0.3, -0.1), 0.022, P.CHARCOAL, 8)
	var tap := Vector3(-wide * 0.5 + 0.57, y, -0.24)
	kit.tube(tap, tap + Vector3(0, 0.32, 0), 0.014, P.STEEL, 8)
	kit.tube(tap + Vector3(0, 0.32, 0), tap + Vector3(0, 0.3, 0.24), 0.013, P.STEEL, 8)
	for side: float in [-0.07, 0.07]:
		kit.tube(tap + Vector3(side, 0.05, 0), tap + Vector3(side, 0.05, 0.06), 0.014, [P.RED, P.SKY][int(side > 0.0)], 8)
	for k in 5:
		kit.tube(Vector3(wide * 0.5 - 0.42 + k * 0.05, y + 0.12, 0.0), Vector3(wide * 0.5 - 0.405 + k * 0.05, y + 0.12, 0.0), 0.12, P.WHITE, 18)
	return [[Vector3(0, y * 0.5, 0), Vector3(wide, y, 0.6)]]


## Pigeonholes with the room keys on their hooks. A few guests never gave theirs back.
static func _key_rack(kit: Kit, s: Vector3) -> Array[Array]:
	kit.box(Vector3(0, 0, 0.012), Vector3(s.x, s.y, 0.024), P.TIMBER_DARK.darkened(0.2))
	for y: float in [-1.0, 1.0]:
		kit.box(Vector3(0, y * s.y * 0.5, 0.07), Vector3(s.x + 0.04, 0.04, 0.16), P.TIMBER_DARK, Basis.IDENTITY, 0.01)
	var across := maxi(roundi(s.x / 0.2), 2)
	var rows := maxi(roundi(s.y / 0.22), 2)
	for k in across + 1:
		kit.box(Vector3((float(k) / across - 0.5) * s.x, 0, 0.07), Vector3(0.018, s.y, 0.13), P.TIMBER_DARK)
	for row in range(1, rows):
		kit.box(Vector3(0, (float(row) / rows - 0.5) * s.y, 0.07), Vector3(s.x, 0.014, 0.13), P.TIMBER_DARK)
	for row in rows:
		for k in across:
			var at := Vector3(((k + 0.5) / across - 0.5) * s.x, ((row + 0.5) / rows - 0.5) * s.y, 0.03)
			var dice := (row * 7 + k * 5) % 9
			if dice in [2, 6]:
				kit.box(at + Vector3(0, -0.03, 0.05), Vector3(0.02, 0.12, 0.1), PAPER, Basis(Vector3.BACK, 0.3))
			if dice in [1, 4]:
				continue
			kit.tube(at + Vector3(0, 0.05, 0), at + Vector3(0, 0.05, 0.1), 0.005, P.MUSTARD, 6)
			kit.box(at + Vector3(0, 0.0, 0.092), Vector3(0.042, 0.075, 0.008), P.MUSTARD.darkened(0.15), Basis.IDENTITY, 0.003)
	return []


## The brass cart that took the bags up. A coat still hangs from it.
static func _trolley(kit: Kit, tint: Color) -> Array[Array]:
	var brass := P.MUSTARD.darkened(0.12)
	kit.box(Vector3(0, 0.22, 0), Vector3(1.1, 0.06, 0.62), tint, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.18, 0), Vector3(1.14, 0.035, 0.66), brass, Basis.IDENTITY, 0.012)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.tube(Vector3(x * 0.44 - 0.025, 0.08, z * 0.22), Vector3(x * 0.44 + 0.025, 0.08, z * 0.22), 0.08, P.RUBBER, 14)
			kit.tube(Vector3(x * 0.52, 0.2, z * 0.28), Vector3(x * 0.52, 1.45, z * 0.28), 0.018, brass, 10)
			kit.tube(Vector3(x * 0.52, 1.45, z * 0.28), Vector3(x * 0.3, 1.74, z * 0.14), 0.018, brass, 10)
			kit.tube(Vector3(x * 0.3, 1.74, z * 0.14), Vector3(0, 1.8, 0), 0.018, brass, 10)
	kit.tube(Vector3(-0.32, 1.72, 0), Vector3(0.32, 1.72, 0), 0.014, brass, 8)
	_garment(kit, Vector3(0.16, 1.72, 0), P.CHARCOAL, 1.0)
	return [[Vector3(0, 0.13, 0), Vector3(1.14, 0.26, 0.66)], [Vector3(-0.52, 0.8, 0), Vector3(0.06, 1.5, 0.6)], [Vector3(0.52, 0.8, 0), Vector3(0.06, 1.5, 0.6)]]


# The department store

## Something on a hanger, seen from its side: the rail runs along x.
static func _garment(kit: Kit, at: Vector3, tint: Color, long: float) -> void:
	kit.tube(at + Vector3(0, 0.02, 0), at + Vector3(0, -0.05, 0), 0.005, P.STEEL, 5)
	for side: float in [-1.0, 1.0]:
		kit.tube(at + Vector3(0, -0.05, 0), at + Vector3(0, -0.13, side * 0.2), 0.008, P.TIMBER_LIGHT, 5)
		kit.tube(at + Vector3(0, -0.13, side * 0.19), at + Vector3(0.01, -0.13 - long * 0.62, side * 0.24), 0.045, tint.darkened(0.08), 8, 0.036)
	kit.pillow(at + Vector3(0, -0.07 - long * 0.5, 0), Vector3(0.085, long, 0.42), tint, Basis.IDENTITY, 10, 5)


static func _clothes_rail(kit: Kit, wide: float, tint: Color) -> Array[Array]:
	for x: float in [-1.0, 1.0]:
		kit.tube(Vector3(x * wide * 0.5, 0.05, 0), Vector3(x * wide * 0.5, 1.52, 0), 0.018, P.STEEL, 10)
		kit.tube(Vector3(x * wide * 0.5, 0.06, -0.26), Vector3(x * wide * 0.5, 0.06, 0.26), 0.018, P.STEEL, 8)
		for z: float in [-0.24, 0.24]:
			kit.tube(Vector3(x * wide * 0.5, 0, z), Vector3(x * wide * 0.5, 0.05, z), 0.026, P.RUBBER, 10)
	for y: float in [0.16, 1.52]:
		kit.tube(Vector3(-wide * 0.5, y, 0), Vector3(wide * 0.5, y, 0), 0.016, P.STEEL, 8)
	var x := -wide * 0.5 + 0.12
	var k := 0
	while x < wide * 0.5 - 0.08:
		var dice := (k * 7 + k * k * 3) % 10
		k += 1
		if dice in [3, 8]:
			x += 0.16  # Somebody took a few along.
			continue
		var shade: Color = tint if dice < 5 else CLOTH[(dice + k) % CLOTH.size()]
		_garment(kit, Vector3(x, 1.52, 0.012 * (dice % 3)), shade, 0.78 + 0.05 * (dice % 4))
		x += 0.105
	return [[Vector3(0, 0.76, 0), Vector3(wide, 1.52, 0.5)]]


## A low table with jumpers folded in piles, one of them pulled apart.
static func _folded(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (s.x * 0.5 - 0.05), s.y * 0.5, z * (s.z * 0.5 - 0.05)), Vector3(0.06, s.y, 0.06), tint.darkened(0.15))
	kit.box(Vector3(0, s.y - 0.025, 0), Vector3(s.x, 0.05, s.z), tint, Basis.IDENTITY, 0.015)
	kit.box(Vector3(0, 0.22, 0), Vector3(s.x - 0.1, 0.03, s.z - 0.1), tint.darkened(0.08))
	var across := maxi(roundi(s.x / 0.42), 1)
	var deep := maxi(roundi(s.z / 0.42), 1)
	for level in 2:
		for i in across:
			for j in deep:
				var dice := (i * 5 + j * 3 + level * 4) % 7
				if dice == 6:
					continue
				var at := Vector3(((i + 0.5) / across - 0.5) * (s.x - 0.08), s.y if level else 0.235, ((j + 0.5) / deep - 0.5) * (s.z - 0.08))
				var shade := CLOTH[(i + j * 2 + level * 3) % CLOTH.size()]
				if level == 1 and dice == 3:
					kit.pillow(at + Vector3(0.02, 0.05, 0), Vector3(0.36, 0.14, 0.34), shade, Basis(Vector3.UP, 0.6), 12, 5)
					continue
				for n in 2 + dice % 4:
					kit.box(at + Vector3(0.006 * (n % 2), 0.022 + n * 0.043, 0), Vector3(0.29, 0.042, 0.25), shade.lightened(0.04 * (n % 2)), Basis(Vector3.UP, 0.04 * (n % 3 - 1)), 0.016)
	return [[Vector3(0, s.y * 0.5, 0), s]]


## A dressmaker's form in a coat, on its turned foot.
static func _form(kit: Kit, tint: Color) -> Array[Array]:
	for k in 3:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 3.0)
		kit.tube(Vector3(0, 0.16, 0), way * 0.26 + Vector3(0, 0.02, 0), 0.02, P.TIMBER_DARK, 8, 0.015)
	kit.tube(Vector3(0, 0.12, 0), Vector3(0, 0.8, 0), 0.02, P.TIMBER_DARK, 10)
	kit.pillow(Vector3(0, 1.36, 0), Vector3(0.38, 0.32, 0.23), LINEN, Basis.IDENTITY, 16, 7)
	kit.tube(Vector3(0, 1.48, 0), Vector3(0, 1.6, 0), 0.055, LINEN, 14, 0.048)
	kit.tube(Vector3(0, 1.6, 0), Vector3(0, 1.625, 0), 0.052, P.TIMBER_DARK, 14, 0.02)
	# The coat flares out below the belt and is open at the neck.
	kit.tube(Vector3(0, 0.62, 0), Vector3(0, 1.14, 0), 0.24, tint, 18, 0.15)
	kit.pillow(Vector3(0, 1.27, 0), Vector3(0.45, 0.5, 0.31), tint, Basis.IDENTITY, 16, 7)
	kit.tube(Vector3(0, 1.07, 0), Vector3(0, 1.12, 0), 0.175, tint.darkened(0.3), 18, 0.168)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.19, 1.42, 0), Vector3(side * 0.27, 0.94, 0.03), 0.06, tint.darkened(0.05), 12, 0.048)
		kit.box(Vector3(side * 0.06, 1.38, 0.14), Vector3(0.07, 0.22, 0.02), tint.lightened(0.1), Basis(Vector3.BACK, side * 0.35), 0.008)
	return [[Vector3(0, 0.8, 0), Vector3(0.5, 1.6, 0.4)]]


# A cell

static func _mattress(kit: Kit) -> Array[Array]:
	kit.box(Vector3(0, 0.05, 0), Vector3(1.86, 0.1, 0.7), Color("6f86a0"), Basis.IDENTITY, 0.04)
	for k in 6:
		kit.box(Vector3(-0.75 + k * 0.3, 0.101, 0), Vector3(0.03, 0.003, 0.66), Color("4f637c"))
	kit.pillow(Vector3(-0.7, 0.14, 0), Vector3(0.36, 0.12, 0.5), LINEN, Basis.IDENTITY, 12, 5)
	kit.box(Vector3(0.42, 0.125, 0.02), Vector3(0.7, 0.06, 0.6), P.SLATE_LIGHT, Basis(Vector3.UP, 0.12), 0.025)
	return []


## Steel, in one piece, so that nothing of it can be broken off.
static func _cell_basin(kit: Kit) -> Array[Array]:
	kit.box(Vector3(0, 0.5, -0.02), Vector3(0.42, 1.0, 0.26), P.STEEL, Basis.IDENTITY, 0.02)
	kit.tube(Vector3(0, 0.95, 0.02), Vector3(0, 1.005, 0.02), 0.13, P.STEEL_DARK, 18, 0.15)
	kit.tube(Vector3(0, 1.0, -0.12), Vector3(0, 1.09, -0.06), 0.012, P.STEEL, 8)
	kit.tube(Vector3(0, 0, 0.26), Vector3(0, 0.4, 0.28), 0.11, P.STEEL, 18, 0.19)
	kit.tube(Vector3(0, 0.4, 0.28), Vector3(0, 0.425, 0.28), 0.2, P.STEEL.lightened(0.08), 20)
	kit.tube(Vector3(0, 0.426, 0.28), Vector3(0, 0.43, 0.28), 0.13, P.CHARCOAL, 18)
	return [[Vector3(0, 0.5, -0.02), Vector3(0.42, 1.0, 0.26)], [Vector3(0, 0.21, 0.28), Vector3(0.4, 0.42, 0.4)]]
