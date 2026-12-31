extends RefCounted
## What an old mining town and a fishing village worked and lived with: stoves, barrels, sacks, the
## smith's and the printer's things, crates of fish and stacks of tins. Drawn and answered as
## room_furniture.gd does it, which hands over what it does not know itself.
##
## As there, nothing here has a door or a drawer. What does is a container, see poi_container.gd.

const Kit := preload("res://scripts/map_kit.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const IRON := Color("34363b")
const PAPER := Color("e6dcbf")
const INK := Color("4b4a52")
const SACKING := Color("c4a876")
const ICE := Color("d5e4e8")
const CLOTH: Array[Color] = [P.BRICK, P.NAVY, P.CREAM, P.SAGE, P.MUSTARD, P.TEAL]


static func furnish(kit: Kit, what: StringName, size: Vector3, tint: Color) -> Array[Array]:
	match what:
		&"stove": return _stove(kit, size.y)
		&"barrel": return _barrel(kit, tint)
		&"sacks": return _sacks(kit)
		&"cloth_bolts": return _cloth_bolts(kit, size, tint)
		&"smith_tools": return _smith_tools(kit)
		&"trough": return _trough(kit)
		&"cart_wheel": return _cart_wheel(kit)
		&"grindstone": return _grindstone(kit)
		&"lumber": return _lumber(kit, size)
		&"type_case": return _type_case(kit, size.x)
		&"drying_line": return _drying_line(kit, size.x)
		&"news_piles": return _news_piles(kit)
		&"fish_crates": return _fish_crates(kit)
		&"tins": return _tins(kit)
		&"rope_coil": return _rope_coil(kit, tint)
	return []


## A round iron stove on legs with its pipe up to the ceiling, `tall` over the floor.
static func _stove(kit: Kit, tall: float) -> Array[Array]:
	kit.box(Vector3(0, 0.02, 0.04), Vector3(0.9, 0.04, 0.96), P.BRICK_DARK)
	for k in 4:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * (k + 0.5) / 4.0)
		kit.tube(way * 0.28 + Vector3(0, 0.04, 0), way * 0.2 + Vector3(0, 0.22, 0), 0.02, IRON, 8, 0.03)
	kit.tube(Vector3(0, 0.2, 0), Vector3(0, 0.26, 0), 0.29, IRON.lightened(0.05), 20)
	kit.tube(Vector3(0, 0.26, 0), Vector3(0, 0.5, 0), 0.2, IRON, 20, 0.27)
	kit.tube(Vector3(0, 0.5, 0), Vector3(0, 0.8, 0), 0.27, IRON, 20, 0.19)
	kit.tube(Vector3(0, 0.8, 0), Vector3(0, 0.85, 0), 0.25, IRON.lightened(0.05), 20)
	kit.tube(Vector3(0, 0.85, 0), Vector3(0, 0.89, 0), 0.19, IRON, 20, 0.12)
	kit.tube(Vector3(0, 0.88, -0.04), Vector3(0, tall, -0.04), 0.07, IRON.lightened(0.08), 14)
	for y: float in [1.4, 2.2]:
		if y < tall:
			kit.tube(Vector3(0, y, -0.04), Vector3(0, y + 0.04, -0.04), 0.078, IRON, 14)
	# The grate in front, with cold ash behind it.
	kit.box(Vector3(0, 0.44, 0.235), Vector3(0.22, 0.16, 0.05), Color("16171a"), Basis.IDENTITY, 0.01)
	for k in 5:
		kit.box(Vector3(-0.08 + k * 0.04, 0.44, 0.262), Vector3(0.012, 0.16, 0.012), IRON.lightened(0.12))
	kit.box(Vector3(0, 0.27, 0.3), Vector3(0.3, 0.02, 0.14), IRON)
	# A coffee pot that boiled dry.
	var pot := Vector3(0.1, 0.89, 0.09)
	kit.tube(pot, pot + Vector3(0, 0.17, 0), 0.075, P.SKY.darkened(0.25), 14, 0.05)
	kit.tube(pot + Vector3(0, 0.17, 0), pot + Vector3(0, 0.2, 0), 0.05, P.SKY.darkened(0.35), 14, 0.012)
	kit.tube(pot + Vector3(0.06, 0.07, 0), pot + Vector3(0.14, 0.17, 0), 0.02, P.SKY.darkened(0.25), 8, 0.012)
	return [[Vector3(0, 0.45, 0), Vector3(0.62, 0.9, 0.62)], [Vector3(0, tall * 0.5 + 0.44, -0.04), Vector3(0.16, tall - 0.88, 0.16)]]


## Staves and hoops, standing open and empty.
static func _barrel(kit: Kit, tint: Color) -> Array[Array]:
	var line := [Vector2(0.24, 0.0), Vector2(0.285, 0.2), Vector2(0.3, 0.42), Vector2(0.285, 0.64), Vector2(0.245, 0.84)]
	for k in line.size() - 1:
		kit.tube(Vector3(0, line[k].y, 0), Vector3(0, line[k + 1].y, 0), line[k].x, tint.darkened(0.04 * (k % 2)), 16, line[k + 1].x)
	for ring: Vector2 in [Vector2(0.08, 0.262), Vector2(0.25, 0.294), Vector2(0.56, 0.297), Vector2(0.75, 0.268)]:
		kit.tube(Vector3(0, ring.x, 0), Vector3(0, ring.x + 0.035, 0), ring.y, IRON, 16)
	kit.tube(Vector3(0, 0.84, 0), Vector3(0, 0.845, 0), 0.215, Color("2b1f18"), 16)
	return [[Vector3(0, 0.42, 0), Vector3(0.54, 0.84, 0.54)]]


static func _sacks(kit: Kit) -> Array[Array]:
	for row: Array in [[Vector3(-0.34, 0.13, 0.02), 0.08], [Vector3(0.34, 0.13, -0.02), -0.12], [Vector3(-0.3, 0.36, 0.0), -0.1], [Vector3(0.36, 0.36, 0.02), 0.15], [Vector3(0.02, 0.58, 0.0), 0.3]]:
		var turn := Basis(Vector3.UP, row[1])
		var shade := SACKING.lightened(0.05 * (int(row[0].x * 10.0) & 1))
		kit.pillow(row[0], Vector3(0.7, 0.26, 0.46), shade, turn, 14, 6)
		kit.box(row[0] + turn * Vector3(0, 0.02, 0.228), Vector3(0.2, 0.09, 0.006), P.BRICK, turn)
		for end: float in [-1.0, 1.0]:
			kit.box(row[0] + turn * Vector3(end * 0.33, 0.0, 0), Vector3(0.05, 0.05, 0.36), shade.darkened(0.1), turn, 0.018)
	return [[Vector3(0, 0.24, 0), Vector3(1.36, 0.48, 0.5)], [Vector3(0.02, 0.58, 0), Vector3(0.66, 0.24, 0.44)]]


## A counter to cut on, with cloth on its rolls and one length pulled out.
static func _cloth_bolts(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (s.x * 0.5 - 0.06), s.y * 0.5, z * (s.z * 0.5 - 0.06)), Vector3(0.08, s.y, 0.08), tint.darkened(0.15))
	kit.box(Vector3(0, s.y - 0.025, 0), Vector3(s.x, 0.05, s.z), tint, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.25, 0), Vector3(s.x - 0.12, 0.03, s.z - 0.12), tint.darkened(0.08))
	for level in 2:
		var y := s.y if level else 0.265
		var count := int((s.x - 0.2) / 0.2)
		for k in count:
			if (k * 3 + level) % 7 == 5:
				continue
			var x := -s.x * 0.5 + 0.2 + k * 0.2
			var long := s.z * 0.42
			kit.tube(Vector3(x, y + 0.085, -long), Vector3(x, y + 0.085, long), 0.085, CLOTH[(k + level * 2) % CLOTH.size()].darkened(0.08), 12)
			kit.tube(Vector3(x, y + 0.085, -long - 0.03), Vector3(x, y + 0.085, long + 0.03), 0.022, P.TIMBER_LIGHT, 8)
			if level == 1 and k == 2:
				kit.box(Vector3(x, s.y * 0.72, s.z * 0.5 + 0.012), Vector3(0.18, s.y * 0.5, 0.01), CLOTH[(k + 2) % CLOTH.size()])
	return [[Vector3(0, s.y * 0.5, 0), s]]


## Tongs, hammers and horseshoes on their nails over a rail.
static func _smith_tools(kit: Kit) -> Array[Array]:
	for y: float in [0.3, -0.28]:
		kit.box(Vector3(0, y, 0.015), Vector3(2.2, 0.1, 0.03), P.TIMBER_DARK)
	for k in 5:
		var x := -0.94 + k * 0.22
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(x + side * 0.012, 0.3, 0.05), Vector3(x + side * 0.05, -0.18, 0.05), 0.009, IRON, 6)
			kit.tube(Vector3(x + side * 0.012, 0.3, 0.05), Vector3(x - side * 0.035, 0.42, 0.05), 0.011, IRON, 6)
	for k in 3:
		var x := 0.3 + k * 0.24
		kit.tube(Vector3(x, -0.1, 0.06), Vector3(x, 0.34, 0.06), 0.015, P.TIMBER_LIGHT, 8)
		kit.box(Vector3(x, 0.36, 0.06), Vector3(0.16 - 0.02 * k, 0.06 + 0.012 * k, 0.06), IRON, Basis.IDENTITY, 0.01)
	for k in 6:
		var mid := Vector3(-0.9 + k * 0.35, -0.38, 0.045)
		for n in 7:
			var a := lerpf(-0.55, PI + 0.55, n / 7.0)
			var c := lerpf(-0.55, PI + 0.55, (n + 1) / 7.0)
			kit.tube(mid + Vector3(cos(a) * 0.055, sin(a) * 0.07, 0), mid + Vector3(cos(c) * 0.055, sin(c) * 0.07, 0), 0.011, IRON.lightened(0.1), 6)
	return []


## Where hot iron was cooled, with black water still in it.
static func _trough(kit: Kit) -> Array[Array]:
	var s := Vector3(1.3, 0.52, 0.5)
	for z: float in [-1.0, 1.0]:
		for row in 3:
			kit.box(Vector3(0, 0.1 + row * 0.165, z * (s.z * 0.5 - 0.025)), Vector3(s.x, 0.158, 0.05), P.TIMBER_DARK.lightened(0.05 * (row % 2)))
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * (s.x * 0.5 - 0.06), 0.26, 0), Vector3(0.05, s.y, s.z - 0.08), P.TIMBER_DARK)
		kit.box(Vector3(x * (s.x * 0.5 - 0.2), 0.26, 0), Vector3(0.05, s.y + 0.01, s.z + 0.02), IRON)
	kit.box(Vector3(0, 0.4, 0), Vector3(s.x - 0.12, 0.01, s.z - 0.1), Color("1c2529"))
	return [[Vector3(0, s.y * 0.5, 0), s]]


## A cart's wheel leaning on the wall behind it, one spoke still to be set.
static func _cart_wheel(kit: Kit) -> Array[Array]:
	var tip := Basis(Vector3.RIGHT, -0.2)
	var r := 0.56
	var mid := Vector3(0, r + 0.02, 0.1)
	for k in 20:
		var a := tip * Vector3(cos(TAU * k / 20.0), sin(TAU * k / 20.0), 0)
		var c := tip * Vector3(cos(TAU * (k + 1) / 20.0), sin(TAU * (k + 1) / 20.0), 0)
		var way := (c - a).normalized()
		var turn := Basis(way, tip.z, way.cross(tip.z))
		kit.box(mid + (a + c) * 0.5 * (r - 0.045), Vector3((r - 0.03) * TAU / 20.0, 0.06, 0.07), P.TIMBER, turn)
		kit.box(mid + (a + c) * 0.5 * (r - 0.004), Vector3(r * TAU / 20.0, 0.066, 0.014), IRON, turn)
	for k in 10:
		if k == 3:
			continue
		var a := tip * Vector3(cos(TAU * k / 10.0), sin(TAU * k / 10.0), 0)
		kit.tube(mid + a * 0.07, mid + a * (r - 0.07), 0.02, P.TIMBER_LIGHT, 8, 0.015)
	kit.tube(mid - tip.z * 0.09, mid + tip.z * 0.09, 0.085, P.TIMBER_DARK, 14)
	kit.tube(mid - tip.z * 0.1, mid + tip.z * 0.1, 0.035, IRON, 10)
	return [[Vector3(0, r, 0.04), Vector3(r * 2.0, r * 2.0, 0.3)]]


static func _grindstone(kit: Kit) -> Array[Array]:
	for z: float in [-0.16, 0.16]:
		for x: float in [-1.0, 1.0]:
			kit.tube(Vector3(x * 0.36, 0, z * 1.3), Vector3(x * 0.1, 0.74, z), 0.03, P.TIMBER_DARK, 8)
		kit.box(Vector3(0, 0.72, z), Vector3(0.7, 0.07, 0.06), P.TIMBER)
	kit.tube(Vector3(0, 0.8, -0.055), Vector3(0, 0.8, 0.055), 0.3, P.STONE_LIGHT, 24)
	kit.tube(Vector3(0, 0.8, -0.22), Vector3(0, 0.8, 0.28), 0.018, IRON, 8)
	kit.tube(Vector3(0, 0.8, 0.28), Vector3(0.1, 0.64, 0.28), 0.014, IRON, 8)
	kit.tube(Vector3(0.1, 0.64, 0.26), Vector3(0.1, 0.64, 0.38), 0.02, P.TIMBER_LIGHT, 8)
	return [[Vector3(0, 0.5, 0), Vector3(0.74, 1.0, 0.46)]]


## Planks leaning against the wall behind them, no two of a length.
static func _lumber(kit: Kit, s: Vector3) -> Array[Array]:
	var count := maxi(roundi(s.x / 0.21), 2)
	for k in count:
		var tall := s.y * (0.72 + 0.07 * ((k * 5) % 5))
		var tip := Basis(Vector3.RIGHT, -0.13)
		var x := (k + 0.5) / count * s.x - s.x * 0.5
		kit.box(Vector3(x, tall * 0.5, 0.05 - 0.04 * (k % 2)), Vector3(0.19, tall, 0.035), P.TIMBER_LIGHT.darkened(0.07 * (k % 3)), tip * Basis(Vector3.BACK, 0.02 * (k % 3 - 1)))
	return [[Vector3(0, s.y * 0.45, 0.0), Vector3(s.x, s.y * 0.9, 0.36)]]


# The printer

## A sloping case of type in its little boxes, on a frame at the height of a hand.
static func _type_case(kit: Kit, wide: float) -> Array[Array]:
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.24, 0.24]:
			kit.box(Vector3(x * (wide * 0.5 - 0.04), 0.46 - z * 0.3, z), Vector3(0.06, 0.92 - z * 0.6, 0.06), P.TIMBER_DARK)
	kit.box(Vector3(0, 0.3, 0), Vector3(wide - 0.08, 0.03, 0.5), P.TIMBER_DARK)
	var tip := Basis(Vector3.RIGHT, 0.5)
	var mid := Vector3(0, 0.99, 0)
	kit.box(mid, Vector3(wide, 0.03, 0.66), P.TIMBER, tip)
	for z: float in [-0.32, 0.0, 0.32]:
		kit.box(mid + tip * Vector3(0, 0.035, z), Vector3(wide, 0.05, 0.02), P.TIMBER, tip)
	var across := roundi(wide / 0.13)
	for k in across + 1:
		kit.box(mid + tip * Vector3((float(k) / across - 0.5) * (wide - 0.02), 0.03, 0), Vector3(0.012, 0.04, 0.64), P.TIMBER, tip)
	for row in 2:
		for k in across:
			if (k * 5 + row * 3) % 7 == 0:
				continue
			for n in 3:
				kit.box(mid + tip * Vector3(((k + 0.5) / across - 0.5) * (wide - 0.02) + 0.028 * (n - 1), 0.024, -0.22 + row * 0.32 + 0.05 * ((n + k) % 3)), Vector3(0.018, 0.02, 0.05), P.STEEL_DARK, tip * Basis(Vector3.UP, 0.7 * n + k))
	return [[Vector3(0, 0.55, 0), Vector3(wide, 1.1, 0.6)]]


## The last edition, pegged up to dry from one wall to the other. Its foot is the height of the line.
static func _drying_line(kit: Kit, wide: float) -> Array[Array]:
	for n in 12:
		var a := n / 12.0
		var c := (n + 1) / 12.0
		kit.tube(Vector3((a - 0.5) * wide, -sin(a * PI) * 0.14, 0), Vector3((c - 0.5) * wide, -sin(c * PI) * 0.14, 0), 0.006, SACKING, 6)
	var count := int(wide / 0.62)
	for k in count:
		if k % 6 == 4:
			continue
		var at := (k + 0.5) / count
		var top := Vector3((at - 0.5) * wide, -sin(at * PI) * 0.14, 0)
		var sway := Basis(Vector3.RIGHT, 0.07 * (k % 3 - 1))
		kit.box(top + sway * Vector3(0, -0.3, 0), Vector3(0.42, 0.58, 0.004), PAPER.darkened(0.03 * (k % 2)), sway)
		for side: float in [-1.0, 1.0]:
			var z := side * 0.0035
			kit.box(top + sway * Vector3(0, -0.07, z), Vector3(0.34, 0.05, 0.002), INK, sway)
			kit.box(top + sway * Vector3(-0.09, -0.21, z), Vector3(0.16, 0.13, 0.002), INK.lightened(0.25), sway)
			for line in 9:
				kit.box(top + sway * Vector3(0.1 if line < 4 else 0.0, -0.16 - line * 0.045, z), Vector3(0.15 if line < 4 else 0.34, 0.012, 0.002), INK.lightened(0.15), sway)
			kit.box(top + Vector3(side * 0.16, -0.01, 0), Vector3(0.015, 0.06, 0.016), P.TIMBER_LIGHT)
	return []


## Bundles tied with string that were never carried out.
static func _news_piles(kit: Kit) -> Array[Array]:
	for pile: Array in [[-0.32, 5, 0.1], [0.3, 3, -0.2]]:
		for k: int in pile[1]:
			var at := Vector3(pile[0] + 0.02 * (k % 2), 0.075 + k * 0.15, 0.015 * (k % 3))
			var turn := Basis(Vector3.UP, float(pile[2]) + 0.06 * (k % 3))
			for n in 4:
				kit.box(at + Vector3(0, -0.055 + n * 0.036, 0), Vector3(0.44, 0.033, 0.33), PAPER.darkened(0.05 * (n % 2)), turn, 0.006)
			kit.box(at, Vector3(0.012, 0.152, 0.34), P.BRICK, turn)
			kit.box(at, Vector3(0.45, 0.152, 0.012), P.BRICK, turn)
	return [[Vector3(-0.32, 0.38, 0), Vector3(0.48, 0.76, 0.4)], [Vector3(0.3, 0.23, 0), Vector3(0.48, 0.46, 0.4)]]


# The fishery

## Open boxes in two stacks, the upper ones with fish in what used to be ice.
static func _fish_crates(kit: Kit) -> Array[Array]:
	for pile: Array in [[-0.48, 4, P.SKY], [0.48, 2, P.TEAL]]:
		for k: int in pile[1]:
			var foot := Vector3(pile[0] + 0.015 * (k % 2), k * 0.24, 0)
			var tint: Color = (pile[2] as Color).darkened(0.08 * (k % 2))
			kit.box(foot + Vector3(0, 0.02, 0), Vector3(0.82, 0.03, 0.5), tint.darkened(0.15))
			for z: float in [-1.0, 1.0]:
				for row in 2:
					kit.box(foot + Vector3(0, 0.07 + row * 0.11, z * 0.24), Vector3(0.84, 0.09, 0.022), tint)
			for x: float in [-1.0, 1.0]:
				kit.box(foot + Vector3(x * 0.41, 0.12, 0), Vector3(0.022, 0.21, 0.5), tint)
			if k < int(pile[1]) - 1:
				continue
			kit.box(foot + Vector3(0, 0.12, 0), Vector3(0.79, 0.06, 0.45), ICE, Basis.IDENTITY, 0.02)
			for n in 5:
				var at := foot + Vector3(-0.3 + n * 0.15, 0.175, 0.02 * (n % 2))
				var skin: Color = [P.STEEL, P.STEEL_DARK, Color("b98a7c")][n % 3]
				kit.pillow(at, Vector3(0.11, 0.07, 0.36), skin, Basis(Vector3.UP, 0.15 * (n % 3 - 1)), 10, 5)
				kit.box(at + Vector3(0, 0, -0.2), Vector3(0.1, 0.015, 0.07), skin.darkened(0.15), Basis(Vector3.UP, PI * 0.25))
	return [[Vector3(-0.48, 0.47, 0), Vector3(0.86, 0.94, 0.52)], [Vector3(0.48, 0.23, 0), Vector3(0.86, 0.46, 0.52)]]


## A pallet of tins, labelled and stacked, that no truck came for. Empty: they were never filled.
static func _tins(kit: Kit) -> Array[Array]:
	for k in 5:
		kit.box(Vector3(0, 0.125, -0.44 + k * 0.22), Vector3(1.1, 0.025, 0.14), P.TIMBER_LIGHT.darkened(0.06 * (k % 2)))
	for x: float in [-0.5, 0.0, 0.5]:
		kit.box(Vector3(x, 0.06, 0), Vector3(0.1, 0.1, 1.0), P.TIMBER)
	for level in 4:
		for i in 6:
			for j in 6:
				# Only what can be seen, and a corner is missing.
				if level < 3 and i in [1, 2, 3, 4] and j in [1, 2, 3, 4] or level > 1 and i > 3 and j > 2:
					continue
				var at := Vector3(-0.44 + i * 0.176, 0.14 + level * 0.2, -0.44 + j * 0.176)
				kit.tube(at, at + Vector3(0, 0.19, 0), 0.082, P.STEEL, 10)
				kit.tube(at + Vector3(0, 0.025, 0), at + Vector3(0, 0.165, 0), 0.0835, P.TEAL if (i + j) % 5 else P.MUSTARD, 10, -1.0, false)
	return [[Vector3(0, 0.47, 0), Vector3(1.1, 0.94, 1.1)]]


static func _rope_coil(kit: Kit, tint: Color) -> Array[Array]:
	for level in 4:
		var r := 0.3 - 0.012 * (level % 2)
		for k in 14:
			var a := Vector3(cos(TAU * k / 14.0) * r, 0.03 + level * 0.052, sin(TAU * k / 14.0) * r)
			var c := Vector3(cos(TAU * (k + 1) / 14.0) * r, 0.03 + level * 0.052, sin(TAU * (k + 1) / 14.0) * r)
			kit.tube(a, c, 0.03, tint.darkened(0.06 * (level % 2)), 7, -1.0, false)
	kit.tube(Vector3(0.3, 0.2, 0), Vector3(0.52, 0.03, 0.2), 0.028, tint, 7)
	return [[Vector3(0, 0.11, 0), Vector3(0.64, 0.22, 0.64)]]
