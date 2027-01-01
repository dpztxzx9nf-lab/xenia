extends RefCounted
## What the Hales have made of their barn: bales and planks across the big gap, a table, a place to
## sit and something to mend. roadside_places.gd puts it up with the rest of the farm, so it is solid
## on the world's server too. `b` stands in the barn, with +z to the yard.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const WOOD := Color("7d5f42")
const PALE := Color("a08258")


static func furnish(b: PoiBuilder, bale: Callable) -> void:
	b.group(&"Barn")
	_barricade(b, bale)
	# The table, where things are put down.
	b.solid_box(Vector3(2.6, 0.42, 2.4), Vector3(2.0, 0.84, 0.8))
	for k in 4:
		b.box(Vector3(2.6, 0.81, 2.1 + k * 0.2), Vector3(2.06, 0.05, 0.19), PALE.darkened(0.06 * (k % 2)))
	for x: float in [1.7, 3.5]:
		for z: float in [2.1, 2.7]:
			b.box(Vector3(x, 0.39, z), Vector3(0.09, 0.79, 0.09), WOOD)
		b.box(Vector3(x, 0.3, 2.4), Vector3(0.06, 0.08, 0.6), WOOD)
	# A bench along the wall.
	b.solid_box(Vector3(5.0, 0.22, 1.5), Vector3(0.42, 0.44, 1.7))
	b.box(Vector3(5.0, 0.43, 1.5), Vector3(0.42, 0.06, 1.7), PALE)
	for z: float in [0.85, 2.15]:
		b.box(Vector3(5.0, 0.2, z), Vector3(0.36, 0.4, 0.07), WOOD)
	# A wheel off its cart, up on two blocks.
	for x: float in [-3.75, -3.25]:
		b.box(Vector3(x, 0.09, 2.35), Vector3(0.16, 0.18, 0.5), WOOD)
	b.solid_box(Vector3(-3.5, 0.15, 2.35), Vector3(0.8, 0.3, 0.8))
	for k in 12:
		var turn := TAU * k / 12.0
		var at := Vector3(-3.5 + cos(turn) * 0.38, 0.23, 2.35 + sin(turn) * 0.38)
		b.box(at, Vector3(0.07, 0.09, 0.21), WOOD.darkened(0.2), Basis(Vector3.UP, -turn))
		if k % 2:
			b.bar(Vector3(-3.5, 0.23, 2.35), at, 0.04, 0.04, PALE)
	b.pipe(Vector3(-3.5, 0.17, 2.35), Vector3(-3.5, 0.32, 2.35), 0.07, P.STEEL_DARK, 10)
	# The board by the door, for whoever comes up from the road. What is on it changes, see settlements.gd.
	b.box(Vector3(2.35, 1.55, 5.66), Vector3(1.62, 1.02, 0.05), Color("3a3f3b"))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(2.35, 1.55 + side * 0.53, 5.67), Vector3(1.76, 0.07, 0.08), WOOD)
		b.box(Vector3(2.35 + side * 0.845, 1.55, 5.67), Vector3(0.07, 1.0, 0.08), WOOD)


static func _barricade(b: PoiBuilder, bale: Callable) -> void:
	for k in 3:
		bale.call(b, Vector3(-2.5 + k * 1.3, 0.0, 4.95), [0.0, 2.0, -2.0][k])
	# Posts driven in behind the walls of the gap, planks across them, and braces to the floor.
	b.solid_box(Vector3(-1.2, 0.6, 5.3), Vector3(3.8, 1.2, 0.3))
	for x: float in [-2.95, -1.75, -0.6, 0.55]:
		b.box(Vector3(x, 0.6, 5.44), Vector3(0.11, 1.2, 0.11), WOOD)
		b.bar(Vector3(x, 0.95, 5.5), Vector3(x + 0.05, 0.02, 6.1), 0.09, 0.07, WOOD.darkened(0.1))
	for k in 4:
		b.box(Vector3(-1.2 + 0.05 * (k % 3 - 1), 0.28 + k * 0.27, 5.53), Vector3(3.85, 0.2, 0.045), [PALE, WOOD, PALE.darkened(0.12), WOOD.lightened(0.1)][k], Basis(Vector3.BACK, [0.01, -0.02, 0.015, -0.01][k]))
