extends RefCounted
## What the things people build, carry and loot look like: barricades, a campfire, crates, gun
## racks, the weapon bench, the stash locker, a pack and a camera. Each func is one still mesh;
## moving parts and lamps stay with whoever asks. Everything stands on y = 0, front to +z.

const Kit := preload("res://scripts/world_gen/props/prop_kit.gd")

const BAG := Color("CDB683")
const PLATE := Color("7F8A93")
const PLATE_DARK := Color("59636C")
const FRESH := Color("D9B27C")  # Wood where it has just been cut or split.
const STONE := Color("8C8780")
const BARK := Color("6A4830")
const CHAR := Color("2C2622")
const CRATE := Color("8E6B3F")
const CABINET := Color("66727E")
const CABINET_LIGHT := Color("7D8A96")
const AMBER := Color("DDA22C")
const BENCH_TOP := Color("9C7347")
const FELT := Color("7A3B33")
const PACK := Color("66704A")
const PACK_DARK := Color("4B5337")
const WEBBING := Color("2E302B")
const SHELL := Color("CFCFC8")
const FLAT := Basis(Vector3.RIGHT, PI * 0.5)


# Barricades. What breaks on them is drawn by itself, to be shown as they wear down.

## Boards nailed to posts, held down by two courses of sandbags. 2.2 m wide and 1.3 m tall.
static func wood_barricade() -> MeshInstance3D:
	return Kit.piece(&"camp_wood_barricade", func(kit: Kit) -> void:
		for i in 4:
			kit.pillow(Vector3(-0.81 + i * 0.54, 0.1, 0.0), Vector3(0.6, 0.22, 0.46), BAG.darkened(0.06 * (i % 3)), Basis(Vector3.UP, 0.05 * (i % 2 * 2 - 1)), 20, 9)
		for i in 3:
			kit.pillow(Vector3(-0.54 + i * 0.54, 0.28, 0.02), Vector3(0.58, 0.2, 0.4), BAG.darkened(0.03 + 0.05 * ((i + 1) % 3)), Basis(Vector3.UP, 0.07 * (1 - i)), 20, 9)
		for i in 7:
			# The seam at the end of each bag.
			var row := i / 4
			var x := (-0.81 + i * 0.54) if row == 0 else (-0.54 + (i - 4) * 0.54)
			kit.box(Vector3(x, 0.1 + row * 0.18, 0.232 - row * 0.012), Vector3(0.2, 0.012, 0.012), BAG.darkened(0.3), Basis.IDENTITY, 0.0)
		for x: float in [-0.9, 0.0, 0.9]:
			kit.worked(Vector3(x, 0.66, -0.06), Vector3(0.1, 1.3, 0.09), Kit.WOOD_DARK, 0.012, Basis(Vector3.BACK, x * 0.03))
			kit.worked(Vector3(x, 0.42, -0.17), Vector3(0.07, 0.86, 0.06), Kit.WOOD_DARK, 0.01, Basis(Vector3.RIGHT, 0.24))
		for row: Array in [[0.5, 2.14, 0.0, 0.012, 0.0], [0.71, 2.06, 0.03, -0.02, 0.1], [0.925, 2.16, -0.01, 0.015, 0.05], [1.14, 2.02, -0.05, -0.012, 0.14]]:
			var lean := Basis(Vector3.BACK, row[3])
			kit.worked(Vector3(row[2], row[0], 0.005), Vector3(row[1], 0.185, 0.038), Kit.WOOD.darkened(row[4]), 0.008, lean)
			for x: float in [-0.9, 0.0, 0.9]:
				for y: float in [-0.045, 0.045]:
					kit.bolt(Vector3(row[2], row[0], 0.024) + lean * Vector3(x + 0.02, y, 0), Vector3.BACK, 0.009, Kit.IRON)
		# One more, nailed across them.
		kit.worked(Vector3(0.02, 0.83, 0.043), Vector3(1.95, 0.13, 0.034), Kit.WOOD.darkened(0.2), 0.008, Basis(Vector3.BACK, 0.36))
		for side: float in [-1.0, 1.0]:
			kit.bolt(Vector3(side * 0.86, 0.83 + side * 0.31, 0.06), Vector3.BACK, 0.01, Kit.IRON))


## A steel roadblock: pressed plate in an angle frame, on braced feet. 2.35 m wide, 1.42 m tall.
static func metal_barricade() -> MeshInstance3D:
	return Kit.piece(&"camp_metal_barricade", func(kit: Kit) -> void:
		for side: float in [-1.0, 1.0]:
			kit.worked(Vector3(side * 0.56, 0.72, 0), Vector3(1.08, 1.2, 0.03), PLATE, 0.008)
			# Each plate is pressed into ribs so that it does not bend.
			for k in 4:
				kit.worked(Vector3(side * 0.56, 0.3 + k * 0.2, 0.0), Vector3(0.92, 0.09, 0.075), PLATE, 0.028)
			kit.worked(Vector3(side * 1.12, 0.72, 0), Vector3(0.08, 1.36, 0.09), PLATE_DARK, 0.014)
		kit.worked(Vector3(0, 0.72, 0), Vector3(0.09, 1.3, 0.09), PLATE_DARK, 0.014)
		for y: float in [0.09, 1.36]:
			kit.worked(Vector3(0, y, 0), Vector3(2.32, 0.09, 0.09), PLATE_DARK, 0.014)
		for side: float in [-1.0, 1.0]:
			for face: float in [-1.0, 1.0]:
				kit.stripes(Vector3(side * 0.56, 1.17, face * 0.0175), Vector2(1.02, 0.17), 7, Basis(Vector3.UP, 0.0 if face > 0.0 else PI))
				for y: float in [0.16, 0.7, 1.28]:
					kit.bolt(Vector3(side * 1.12, y, face * 0.045), Vector3(0, 0, face), 0.019)
			kit.grip(Vector3(side * 1.16, 0.84, 0), 0.2, 0.05, Kit.STEEL, Basis(Vector3.UP, side * PI * 0.5) * Basis(Vector3.BACK, PI * 0.5), 0.012)
			# Its feet, and the braces that keep it from going over.
			var x := side * 0.86
			kit.worked(Vector3(x, 0.035, 0), Vector3(0.13, 0.07, 0.52), PLATE_DARK, 0.012)
			kit.worked(Vector3(x, 0.5, -0.135), Vector3(0.06, 0.95, 0.05), PLATE_DARK, 0.01, Basis(Vector3.RIGHT, 0.21))
			for z: float in [-0.21, 0.21]:
				kit.bolt(Vector3(x, 0.07, z), Vector3.UP, 0.022))


## The marks of wear, `step` from 0 to 2: splits in the boards, or tears in the plate.
static func barricade_wear(metal: bool, step: int) -> MeshInstance3D:
	return Kit.piece("camp_wear_%s_%d" % ["metal" if metal else "wood", step], func(kit: Kit) -> void:
		kit.ground_shade = false
		var spots: Array = [[Vector2(-0.45, 0.62), Vector2(0.35, 0.98)], [Vector2(0.55, 0.45), Vector2(-0.7, 0.85)], [Vector2(0.72, 1.0), Vector2(-0.15, 0.42)]][step]
		for spot: Vector2 in spots:
			for face: float in [-1.0, 1.0]:
				var z := face * (0.064 if not metal else 0.04)
				if metal:
					# A hole with its edges bent out.
					for k in 7:
						var a := k * TAU / 7.0
						var way := Vector3(cos(a), sin(a), 0)
						var side := Vector3(-way.y, way.x, 0) * 0.032
						var foot := Vector3(spot.x, spot.y, z)
						kit._tri(foot, foot + way * 0.075 + side, foot + way * 0.075 - side, Vector3(0, 0, face), Kit.INK)
						var out := foot + way * (0.105 + 0.02 * (k % 2)) + Vector3(0, 0, face * 0.035)
						for way_round: float in [-1.0, 1.0]:
							kit._tri(foot + way * 0.06 + side, foot + way * 0.06 - side, out, Vector3(0, 0, way_round), Kit.STEEL)
				else:
					# A long dark split, with a few pale splinters still in it.
					for k in 4:
						var along := Vector3((k - 1.5) * 0.12, 0.012 * (k % 2 * 2 - 1), 0)
						kit.box(Vector3(spot.x, spot.y, z) + along, Vector3(0.14, 0.026 - 0.004 * absf(k - 1.5), 0.005), CHAR, Basis(Vector3.BACK, 0.16 * (k % 2 * 2 - 1)), 0.0)
						kit.box(Vector3(spot.x + 0.02, spot.y + 0.009, z + face * 0.004) + along, Vector3(0.1, 0.007, 0.009), FRESH.darkened(0.15), Basis(Vector3.BACK, 0.12 - 0.09 * k) * Basis(Vector3.UP, 0.1), 0.0))


# Fire

## A ring of stones round charred logs on ash.
static func campfire() -> MeshInstance3D:
	return Kit.piece(&"camp_campfire", func(kit: Kit) -> void:
		kit.tube(Vector3(0, 0.0, 0), Vector3(0, 0.03, 0), 0.4, Color("4C4844"), 14, 0.36)
		for i in 9:
			var a := TAU * i / 9.0
			var wide := 0.2 + 0.045 * ((i * 5) % 4) / 3.0
			var turn := Basis(Vector3.UP, -a + 0.4 * ((i * 3) % 3 - 1)) * Basis(Vector3.RIGHT, 0.12 * ((i * 7) % 3 - 1))
			kit.worked(Vector3(cos(a) * 0.45, 0.07, sin(a) * 0.45), Vector3(0.17, 0.15 + 0.03 * (i % 3), wide), STONE.darkened(0.07 * ((i * 2) % 4)), 0.052, turn)
		for i in 5:
			# Logs leant together, burnt at the top and pale where they were sawn.
			var a := TAU * i / 5.0 + 0.3
			var foot := Vector3(cos(a) * 0.3, 0.05, sin(a) * 0.3)
			var top := Vector3(cos(a + 0.5) * 0.05, 0.36 + 0.03 * (i % 2), sin(a + 0.5) * 0.05)
			var middle := foot.lerp(top, 0.45)
			kit.tube(foot, middle, 0.052, BARK.darkened(0.06 * (i % 3)), 8)
			kit.tube(foot - (top - foot).normalized() * 0.004, foot, 0.042, FRESH, 8)
			kit.tube(middle, top, 0.053, CHAR, 8, 0.036)
		for i in 4:
			var a := TAU * i / 4.0 + 0.9
			kit.worked(Vector3(cos(a) * 0.14, 0.045, sin(a) * 0.14), Vector3(0.1, 0.06, 0.07), CHAR, 0.018, Basis(Vector3.UP, a)))


# Crates

## A closed crate of boards with a rope grip at each end.
static func kit_crate(size: Vector3, tint := CRATE) -> MeshInstance3D:
	return Kit.piece("camp_kit_crate_%.2f_%s" % [size.x, tint.to_html()], func(kit: Kit) -> void:
		kit.plank_crate(Vector3(size.x, size.y - 0.03, size.z), 3, tint)
		var was := kit.frame
		kit.frame = Transform3D(Basis.IDENTITY, Vector3(0, size.y - 0.014, 0))
		kit.plank_lid(Vector2(size.x + 0.04, size.z + 0.06), 4, tint.lightened(0.05))
		kit.frame = was
		for side: float in [-1.0, 1.0]:
			kit.rod([Vector3(side * size.x * 0.5, size.y * 0.68, -0.09), Vector3(side * (size.x * 0.5 + 0.035), size.y * 0.54, -0.06), Vector3(side * (size.x * 0.5 + 0.035), size.y * 0.54, 0.06), Vector3(side * size.x * 0.5, size.y * 0.68, 0.09)], 0.012, BAG)
			kit.worked(Vector3(side * size.x * 0.24, size.y - 0.05, size.z * 0.5 + 0.012), Vector3(0.05, 0.11, 0.02), Kit.IRON, 0.005))


## Salvage on a pallet: a big crate strapped down, with an eye on top for the hook.
static func salvage() -> MeshInstance3D:
	return Kit.piece(&"camp_salvage", func(kit: Kit) -> void:
		for z: float in [-0.42, 0.0, 0.42]:
			for x: float in [-0.52, 0.0, 0.52]:
				kit.worked(Vector3(x, 0.05, z), Vector3(0.14, 0.09, 0.12), Kit.WOOD_DARK, 0.008)
			kit.worked(Vector3(0, 0.012, z), Vector3(1.24, 0.024, 0.12), Kit.WOOD_DARK, 0.005)
		for i in 7:
			kit.worked(Vector3(-0.54 + i * 0.18, 0.108, 0), Vector3(0.155, 0.026, 1.04), Kit.WOOD.darkened(0.05 * (i % 3)), 0.006)
		var was := kit.frame
		kit.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0))
		kit.plank_crate(Vector3(1.1, 0.76, 0.88), 4, CRATE)
		kit.frame = Transform3D(Basis.IDENTITY, Vector3(0, 0.895, 0))
		kit.plank_lid(Vector2(1.13, 0.94), 5, CRATE.lightened(0.05))
		kit.frame = was
		# Two straps right round it, each with its ratchet.
		for x: float in [-0.27, 0.27]:
			for z: float in [-1.0, 1.0]:
				kit.worked(Vector3(x, 0.52, z * 0.482), Vector3(0.065, 0.82, 0.012), AMBER, 0.003)
			kit.worked(Vector3(x, 0.932, 0), Vector3(0.065, 0.012, 0.97), AMBER, 0.003)
			kit.worked(Vector3(x, 0.72, 0.5), Vector3(0.085, 0.13, 0.03), Kit.IRON, 0.008)
			kit.tube(Vector3(x - 0.055, 0.76, 0.52), Vector3(x + 0.055, 0.76, 0.52), 0.014, Kit.STEEL, 8)
		kit.worked(Vector3(0, 0.925, 0), Vector3(0.24, 0.025, 0.24), Kit.IRON, 0.007)
		kit.bolts(Vector3(0, 0.937, 0), Vector3(0.09, 0, 0), Vector3(0, 0, 0.09), Vector3.UP, 0.014)
		kit.hoop(Vector3(0, 0.985, 0), 0.05, 0.014, Kit.STEEL, FLAT, 14))


## A thick post to pull against, with steel round it. Its ring is not in it.
static func anchor_post() -> MeshInstance3D:
	return Kit.piece(&"camp_anchor_post", func(kit: Kit) -> void:
		for i in 6:
			var a := TAU * i / 6.0
			kit.worked(Vector3(cos(a) * 0.2, 0.03, sin(a) * 0.2), Vector3(0.17, 0.14, 0.2), STONE.darkened(0.06 * (i % 3)), 0.045, Basis(Vector3.UP, -a))
		kit.worked(Vector3(0, 0.83, 0), Vector3(0.25, 1.66, 0.25), Kit.WOOD_DARK.lightened(0.05), 0.014)
		kit.worked(Vector3(0, 1.67, 0), Vector3(0.21, 0.06, 0.21), FRESH, 0.02)
		for y: float in [0.5, 1.18, 1.5]:
			kit.worked(Vector3(0, y, 0), Vector3(0.28, 0.07, 0.28), Kit.IRON, 0.008)
			for side: float in [-1.0, 1.0]:
				kit.bolt(Vector3(side * 0.138, y, 0), Vector3(side, 0, 0), 0.018)
		kit.worked(Vector3(0, 1.18, 0.138), Vector3(0.16, 0.2, 0.025), Kit.IRON, 0.008)
		kit.bolts(Vector3(0, 1.18, 0.15), Vector3(0.055, 0, 0), Vector3(0, 0.075, 0), Vector3.BACK, 0.013)
		kit.tube(Vector3(0, 1.21, 0.14), Vector3(0, 1.21, 0.2), 0.022, Kit.STEEL, 10))


static func anchor_ring() -> MeshInstance3D:
	return Kit.piece(&"camp_anchor_ring", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.hoop(Vector3.ZERO, 0.075, 0.015, Kit.STEEL, FLAT, 16))


# Guns

## A rack for four, standing or on a wall, of wood or of steel. The pegs are pegs().
static func gun_rack(steel: bool, wall: bool, pegs: Array[Vector3]) -> MeshInstance3D:
	return Kit.piece("camp_gun_rack_%s_%s" % [steel, wall], func(kit: Kit) -> void:
		var frame := CABINET_LIGHT if steel else Kit.WOOD
		var dark := CABINET if steel else Kit.WOOD_DARK
		var top := 2.16 if wall else 1.68
		var low := 0.68 if wall else 0.0
		if wall:
			for i in 8:
				if not steel:
					kit.worked(Vector3(-0.91 + i * 0.26, 1.42, 0.03), Vector3(0.25, 1.46, 0.04), Kit.WOOD.darkened(0.12 + 0.05 * (i % 3)), 0.007)
			if steel:
				kit.worked(Vector3(0, 1.42, 0.03), Vector3(2.04, 1.5, 0.03), CABINET, 0.008)
				for x in 15:
					for y in 9:
						kit.box(Vector3((x - 7) * 0.125, 1.42 + (y - 4) * 0.13, 0.046), Vector3(0.028, 0.028, 0.002), Kit.INK, Basis.IDENTITY, 0.0)
			for x: float in [-1.02, 1.02]:
				kit.worked(Vector3(x, 1.42, 0.06), Vector3(0.09, 1.56, 0.12), frame, 0.014)
			for y: float in [low, top]:
				kit.worked(Vector3(0, y, 0.06), Vector3(2.16, 0.09, 0.13), frame, 0.014)
			# The ledge the butts rest over.
			kit.worked(Vector3(0, 0.79, 0.15), Vector3(1.95, 0.03, 0.2), frame, 0.008)
			kit.worked(Vector3(0, 0.82, 0.24), Vector3(1.95, 0.06, 0.02), dark, 0.006)
		else:
			kit.worked(Vector3(0, 0.05, 0.02), Vector3(2.08, 0.1, 0.5), dark, 0.018)
			kit.worked(Vector3(0, 0.106, 0.04), Vector3(1.86, 0.014, 0.36), FELT, 0.004)
			kit.worked(Vector3(0, 0.13, 0.255), Vector3(2.0, 0.07, 0.03), frame, 0.008)
			for side: float in [-1.0, 1.0]:
				kit.worked(Vector3(side * 0.98, 0.88, -0.04), Vector3(0.1, 1.6, 0.12), frame, 0.016)
				kit.worked(Vector3(side * 0.98, 0.33, 0.13), Vector3(0.06, 0.5, 0.06), dark, 0.01, Basis(Vector3.RIGHT, -0.5))
			kit.worked(Vector3(0, top, -0.03), Vector3(2.1, 0.09, 0.16), frame, 0.018)
			for y: float in [0.45, 0.72, 0.99]:
				kit.worked(Vector3(0, y, -0.06), Vector3(1.9, 0.12, 0.035), dark, 0.009)
		# The rail the guns lean on, faced with felt, and the two prongs of each peg.
		var rail := pegs[0].y
		kit.worked(Vector3(0, rail, 0.075 if wall else 0.0), Vector3(1.95, 0.1, 0.06), dark, 0.012)
		kit.worked(Vector3(0, rail, 0.109 if wall else 0.034), Vector3(1.9, 0.075, 0.012), FELT, 0.004)
		for peg in pegs:
			for side: float in [-1.0, 1.0]:
				var at := peg + Vector3(side * 0.045, 0, 0)
				kit.rod([Vector3(at.x, at.y, 0.09 if wall else 0.02), at + Vector3(0, 0, 0.05), at + Vector3(0, 0.035, 0.075)], 0.011, Kit.STEEL if steel else Kit.IRON)
		for side: float in [-1.0, 1.0]:
			for y: float in [low + 0.1, top - 0.1]:
				kit.bolt(Vector3(side * (1.02 if wall else 0.98), y, 0.12 if wall else 0.02), Vector3.BACK, 0.016))


## The weapon bench, 1.78 m wide: a steel frame under a timber top, a vise, a tool board behind.
static func weapon_bench() -> MeshInstance3D:
	return Kit.piece(&"camp_weapon_bench", func(kit: Kit) -> void:
		for x: float in [-0.8, 0.8]:
			for z: float in [-0.33, 0.33]:
				kit.worked(Vector3(x, 0.43, z), Vector3(0.07, 0.86, 0.07), CABINET, 0.01)
				kit.worked(Vector3(x, 0.012, z), Vector3(0.12, 0.024, 0.12), Kit.IRON, 0.005)
			kit.worked(Vector3(x, 0.78, 0), Vector3(0.05, 0.08, 0.62), CABINET, 0.008)
		kit.worked(Vector3(0, 0.2, 0), Vector3(1.6, 0.03, 0.66), CABINET_LIGHT, 0.008)
		kit.worked(Vector3(0, 0.79, 0.33), Vector3(1.6, 0.1, 0.04), CABINET, 0.008)
		# The top is three thick boards with a cutting mat on it.
		for k in 3:
			kit.worked(Vector3(0, 0.892, -0.275 + k * 0.275), Vector3(1.78, 0.06, 0.268), BENCH_TOP.darkened(0.06 * k), 0.012)
		kit.worked(Vector3(0.12, 0.926, 0.12), Vector3(0.8, 0.01, 0.42), Color("3F6B5C"), 0.004)
		# Drawers on the right.
		kit.worked(Vector3(0.52, 0.58, 0.02), Vector3(0.48, 0.44, 0.6), CABINET, 0.012)
		for k in 3:
			var y := 0.44 + k * 0.14
			kit.worked(Vector3(0.52, y, 0.328), Vector3(0.43, 0.125, 0.02), CABINET_LIGHT, 0.006)
			kit.grip(Vector3(0.52, y + 0.015, 0.337), 0.18, 0.025, Kit.STEEL, Basis.IDENTITY, 0.007)
		# Below: a case and a coil of cable.
		kit.worked(Vector3(-0.38, 0.33, 0.02), Vector3(0.5, 0.22, 0.36), Kit.OLIVE, 0.025)
		kit.grip(Vector3(-0.38, 0.35, 0.2), 0.16, 0.03, Kit.INK)
		# The board: steel sheet with a grid of holes, and the tools hung on it.
		kit.worked(Vector3(0, 1.24, -0.39), Vector3(1.7, 0.6, 0.025), CABINET_LIGHT, 0.006)
		for x: float in [-0.84, 0.84]:
			kit.worked(Vector3(x, 1.2, -0.39), Vector3(0.05, 0.72, 0.05), CABINET, 0.01)
		for x in 13:
			for y in 5:
				kit.box(Vector3((x - 6) * 0.12, 1.24 + (y - 2) * 0.115, -0.376), Vector3(0.018, 0.018, 0.002), Kit.INK, Basis.IDENTITY, 0.0)
		var z := -0.355
		for k in 4:  # Spanners, from large to small.
			var x := -0.7 + k * 0.095
			var long := 0.3 - k * 0.04
			kit.worked(Vector3(x, 1.46 - long * 0.5, z), Vector3(0.022, long * 0.8, 0.012), Kit.STEEL, 0.004)
			kit.hoop(Vector3(x, 1.46 - long * 0.95, z), 0.018, 0.008, Kit.STEEL, FLAT, 10)
			for side: float in [-1.0, 1.0]:
				kit.worked(Vector3(x + side * 0.014, 1.462, z), Vector3(0.013, 0.045, 0.014), Kit.STEEL, 0.004, Basis(Vector3.BACK, side * -0.25))
		kit.worked(Vector3(-0.22, 1.3, z), Vector3(0.028, 0.3, 0.024), Kit.WOOD, 0.008)  # A hammer.
		kit.worked(Vector3(-0.22, 1.45, z + 0.005), Vector3(0.14, 0.045, 0.045), Kit.IRON, 0.01)
		for k in 3:  # Screwdrivers.
			var x := -0.06 + k * 0.07
			kit.tube(Vector3(x, 1.36, z), Vector3(x, 1.47, z), 0.017, [Kit.SIGNAL, AMBER, Color("4C7FA6")][k], 8)
			kit.tube(Vector3(x, 1.22 + k * 0.02, z), Vector3(x, 1.36, z), 0.006, Kit.STEEL, 6)
		kit.worked(Vector3(0.36, 1.43, z), Vector3(0.36, 0.022, 0.03), Kit.IRON, 0.006)  # A rail with a saw.
		kit.box(Vector3(0.36, 1.35, z), Vector3(0.3, 0.05, 0.004), Kit.STEEL, Basis(Vector3.BACK, 0.06), 0.0)
		kit.worked(Vector3(0.55, 1.34, z), Vector3(0.09, 0.12, 0.026), Kit.WOOD, 0.012)
		# The vise, bolted to the left corner.
		var jaw := Vector3(-0.62, 0.922, 0.14)
		kit.worked(jaw + Vector3(0, 0.02, 0), Vector3(0.2, 0.04, 0.2), Color("44698A"), 0.01)
		kit.worked(jaw + Vector3(0, 0.09, -0.05), Vector3(0.15, 0.13, 0.08), Color("44698A"), 0.014)
		kit.worked(jaw + Vector3(0, 0.09, 0.09), Vector3(0.15, 0.13, 0.06), Color("44698A"), 0.014)
		for side: float in [-0.012, 0.062]:
			kit.worked(jaw + Vector3(0, 0.145, side), Vector3(0.17, 0.035, 0.016), Kit.STEEL, 0.004)
		kit.tube(jaw + Vector3(0, 0.07, -0.02), jaw + Vector3(0, 0.07, 0.2), 0.017, Kit.STEEL, 10)
		kit.tube(jaw + Vector3(-0.08, 0.05, 0.2), jaw + Vector3(0.08, 0.09, 0.2), 0.009, Kit.STEEL, 8)
		# On the mat: a barrel, a spring, a magazine and an oil can.
		kit.tube(Vector3(-0.2, 0.945, 0.2), Vector3(0.28, 0.945, 0.12), 0.015, Kit.DARK, 10)
		kit.tube(Vector3(-0.22, 0.945, 0.203), Vector3(-0.16, 0.945, 0.193), 0.022, Kit.INK, 10)
		for k in 8:
			kit.hoop(Vector3(0.02 + k * 0.016, 0.943, 0.24), 0.012, 0.0035, Kit.STEEL, Basis(Vector3.BACK, PI * 0.5), 8)
		kit.worked(Vector3(0.38, 0.945, 0.2), Vector3(0.055, 0.028, 0.16), Kit.DARK, 0.007, Basis(Vector3.UP, 0.5))
		kit.turned([Vector2(0.045, 0), Vector2(0.045, 0.09), Vector2(0.014, 0.13), Vector2(0.006, 0.2), Vector2(0, 0.2)], Kit.SIGNAL, Vector3(0.68, 0.922, -0.1), Basis.IDENTITY, 12)
		# The foot of its lamp.
		kit.rod([Vector3(0.8, 0.92, -0.32), Vector3(0.8, 1.3, -0.34), Vector3(0.74, 1.4, -0.3)], 0.012, Kit.IRON)
		kit.tube(Vector3(0.74, 1.4, -0.29), Vector3(0.74, 1.45, -0.275), 0.03, Kit.INK, 10, 0.05))


# The stash locker, an open cabinet 0.9 m wide, and its door, which reaches 0.76 m along +x.

static func stash_locker() -> MeshInstance3D:
	return Kit.piece(&"camp_stash_locker", func(kit: Kit) -> void:
		kit.worked(Vector3(0, 0.06, 0), Vector3(0.84, 0.12, 0.54), Kit.INK, 0.01)
		kit.worked(Vector3(0, 1.05, -0.275), Vector3(0.88, 1.88, 0.03), CABINET, 0.008)
		for side: float in [-1.0, 1.0]:
			kit.worked(Vector3(side * 0.42, 1.05, 0), Vector3(0.05, 1.88, 0.58), CABINET, 0.012)
			kit.louvres(Vector3(side * 0.446, 1.72, 0), Vector2(0.28, 0.18), 5, CABINET_LIGHT, Basis(Vector3.UP, side * PI * 0.5))
			kit.worked(Vector3(side * 0.449, 0.95, 0), Vector3(0.01, 1.1, 0.4), CABINET_LIGHT, 0.004)
		for y: float in [0.15, 1.95]:
			kit.worked(Vector3(0, y, 0), Vector3(0.88, 0.07, 0.58), CABINET, 0.014)
		kit.worked(Vector3(0, 2.0, 0), Vector3(0.92, 0.035, 0.62), CABINET_LIGHT, 0.01)
		kit.box(Vector3(0, 1.05, -0.255), Vector3(0.8, 1.74, 0.006), Kit.DARK, Basis.IDENTITY, 0.0)
		for y: float in [0.62, 1.1, 1.58]:
			kit.worked(Vector3(0, y, -0.02), Vector3(0.8, 0.025, 0.48), CABINET_LIGHT, 0.006))


static func stash_door() -> MeshInstance3D:
	return Kit.piece(&"camp_stash_door", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.worked(Vector3(0.4, 0, 0.012), Vector3(0.78, 1.72, 0.04), CABINET_LIGHT, 0.012)
		for y: float in [-0.42, 0.42]:
			kit.worked(Vector3(0.4, y, 0.033), Vector3(0.64, 0.72, 0.014), CABINET_LIGHT.lightened(0.06), 0.006)
			kit.louvres(Vector3(0.4, y + 0.22 * signf(y), 0.042), Vector2(0.36, 0.13), 4, CABINET)
		for y: float in [-0.66, 0.0, 0.66]:
			kit.tube(Vector3(0.0, y - 0.06, 0.03), Vector3(0.0, y + 0.06, 0.03), 0.018, Kit.STEEL, 10)
		kit.worked(Vector3(0.4, 0.0, 0.036), Vector3(0.74, 0.07, 0.014), AMBER, 0.004)
		# A handle that turns and the dial of its lock.
		kit.worked(Vector3(0.68, 0.0, 0.047), Vector3(0.09, 0.3, 0.02), Kit.DARK, 0.008)
		kit.tube(Vector3(0.68, 0.07, 0.055), Vector3(0.68, 0.07, 0.095), 0.018, Kit.STEEL, 10)
		kit.worked(Vector3(0.68, 0.02, 0.098), Vector3(0.028, 0.14, 0.02), Kit.STEEL, 0.007)
		kit.turned([Vector2(0.034, 0.0), Vector2(0.03, 0.028), Vector2(0, 0.028)], Kit.INK, Vector3(0.68, -0.1, 0.057), FLAT, 16)
		kit.box(Vector3(0.68, -0.08, 0.087), Vector3(0.005, 0.02, 0.002), Kit.PALE, Basis.IDENTITY, 0.0))


# Small things

## A full duffel, 0.74 m long: soft ends, a zip, webbing right round it and two grips.
static func duffel() -> MeshInstance3D:
	return Kit.piece(&"camp_duffel", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.pillow(Vector3(0, 0.145, 0), Vector3(0.78, 0.31, 0.4), PACK, Basis.IDENTITY, 18, 9)
		for side: float in [-1.0, 1.0]:
			kit.pillow(Vector3(side * 0.33, 0.13, 0), Vector3(0.15, 0.22, 0.3), PACK_DARK, Basis.IDENTITY, 12, 6)
			# Webbing: one hoop round the bag, then the grip over the top.
			var x := side * 0.17
			var ring: Array[Vector3] = []
			for k in 17:
				var a := TAU * k / 16.0
				ring.append(Vector3(x, 0.145 + signf(sin(a)) * pow(absf(sin(a)), 0.62) * 0.157, signf(cos(a)) * pow(absf(cos(a)), 0.62) * 0.203))
			for k in 16:
				var a := ring[k]
				var b := ring[k + 1]
				var along := (b - a).normalized()
				kit.box((a + b) * 0.5, Vector3(0.045, 0.012, a.distance_to(b) + 0.008), WEBBING, Basis(Vector3.RIGHT, along.cross(Vector3.RIGHT), along).orthonormalized(), 0.0)
			kit.worked(Vector3(x, 0.17, 0.207), Vector3(0.065, 0.05, 0.016), Kit.BRASS, 0.005)
		kit.pillow(Vector3(0, 0.12, 0.185), Vector3(0.24, 0.16, 0.09), PACK_DARK, Basis.IDENTITY, 12, 6)
		kit.box(Vector3(0, 0.302, 0), Vector3(0.56, 0.006, 0.026), Kit.IRON, Basis.IDENTITY, 0.0)
		for z: float in [-0.055, 0.055]:
			kit.rod([Vector3(-0.17, 0.285, z * 1.9), Vector3(-0.1, 0.345, z), Vector3(0.1, 0.345, z), Vector3(0.17, 0.285, z * 1.9)], 0.011, WEBBING))


## What holds a camera: a plate on the wall behind it (+z) or on the ceiling, and its arm.
static func camera_mount(ceiling: bool) -> MeshInstance3D:
	return Kit.piece("camp_camera_mount_%s" % ceiling, func(kit: Kit) -> void:
		kit.ground_shade = false
		if ceiling:
			kit.tube(Vector3(0, 0.145, 0), Vector3(0, 0.175, 0), 0.12, SHELL, 20)
			kit.tube(Vector3(0, 0.07, 0), Vector3(0, 0.15, 0), 0.032, SHELL, 14)
		else:
			kit.worked(Vector3(0, 0.05, 0.178), Vector3(0.16, 0.24, 0.03), SHELL, 0.01)
			kit.bolts(Vector3(0, 0.05, 0.163), Vector3(0.055, 0, 0), Vector3(0, 0.095, 0), Vector3.FORWARD, 0.011, Kit.IRON)
			kit.rod([Vector3(0, 0.02, 0.165), Vector3(0, 0.1, 0.1), Vector3(0, 0.11, 0.0)], 0.024, SHELL, 12)
			kit.tube(Vector3(0, 0.065, 0), Vector3(0, 0.125, 0), 0.034, SHELL, 14)
			kit.rod([Vector3(0.05, -0.04, 0.165), Vector3(0.05, 0.03, 0.13), Vector3(0.02, 0.02, 0.09)], 0.008, Kit.INK), 150.0)


## The camera itself. It looks along -z from the origin.
static func camera_head() -> MeshInstance3D:
	return Kit.piece(&"camp_camera_head", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.tube(Vector3(0, 0.045, 0), Vector3(0, 0.07, 0), 0.04, Kit.IRON, 14)
		kit.worked(Vector3(0, 0, 0.0), Vector3(0.115, 0.1, 0.24), SHELL, 0.022)
		# A hood against sun and rain, further out than the glass.
		kit.worked(Vector3(0, 0.056, -0.03), Vector3(0.135, 0.012, 0.29), SHELL, 0.005)
		for side: float in [-1.0, 1.0]:
			kit.worked(Vector3(side * 0.064, 0.036, -0.03), Vector3(0.01, 0.045, 0.29), SHELL, 0.004)
		kit.worked(Vector3(0, 0, -0.122), Vector3(0.1, 0.084, 0.012), Kit.INK, 0.004)
		kit.turned([Vector2(0.033, 0.0), Vector2(0.033, 0.026), Vector2(0.026, 0.026), Vector2(0.024, 0.012), Vector2(0, 0.012)], Kit.DARK, Vector3(-0.012, -0.003, -0.126), Basis(Vector3.RIGHT, -PI * 0.5), 18)
		kit.tube(Vector3(-0.012, -0.003, -0.137), Vector3(-0.012, -0.003, -0.141), 0.023, Color("3A6EA8"), 16, 0.014)
		kit.box(Vector3(-0.02, 0.006, -0.142), Vector3(0.007, 0.007, 0.001), Kit.PALE, Basis.IDENTITY, 0.0)
		kit.rod([Vector3(0, -0.02, 0.118), Vector3(0, -0.03, 0.14), Vector3(0, 0.03, 0.14), Vector3(0, 0.06, 0.05)], 0.007, Kit.INK), 150.0)
