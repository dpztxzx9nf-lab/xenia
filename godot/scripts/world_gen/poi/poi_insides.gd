class_name PoiInsides
extends RefCounted
## What stands inside the diners, the food marts and the warehouses of the building kits: linings
## for the walls, floors, and the fittings each was built for. All of it is drawn with the shell
## in Tier.DETAIL, in the shell's own frame, with the floor at y = 0.
##
## Nothing here is searched. What is stands in room_plans.gd and roadside_stops.gd, and these keep
## clear of it. What could be mistaken for a container is open, so one sees what is in it.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Coat := PoiMaterials.Coat
const Tier := PoiBuilder.Tier

const PALE := Color("ece4d2")
const SACK := Color("c9ab78")
const PALLET := Color("b98d58")


# Linings

## Bands of paint and trim on the inside of PoiParts.walls(), cut round the same openings.
## A band is [from, to, how far it stands off, tint].
static func line_walls(b: PoiBuilder, wide: float, deep: float, sides: Array, bands: Array) -> void:
	for side in 4:
		var turn: float = [0.0, 180.0, 90.0, -90.0][side]
		var out := deep * 0.5 if side < 2 else wide * 0.5
		var half := (wide if side < 2 else deep) * 0.5 - PoiParts.WALL
		b.push(sin(deg_to_rad(turn)) * out, 0, cos(deg_to_rad(turn)) * out, turn)
		for band: Array in bands:
			for r in _around(Rect2(-half, band[0], half * 2.0, band[1] - band[0]), sides[side]):
				b.box(Vector3(r.get_center().x, r.get_center().y, -PoiParts.WALL - band[2] * 0.5), Vector3(r.size.x, r.size.y, band[2]), band[3])
		b.pop()


## What is left of `full` without the openings and their frames.
static func _around(full: Rect2, holes: Array) -> Array[Rect2]:
	var left: Array[Rect2] = [full]
	for hole: Dictionary in holes:
		var gone := (hole["at"] as Rect2).grow(0.0 if hole["kind"] == &"gap" else 0.13)
		var next: Array[Rect2] = []
		for r in left:
			var cut := r.intersection(gone)
			if not cut.has_area():
				next.append(r)
				continue
			next.append(Rect2(r.position.x, r.position.y, cut.position.x - r.position.x, r.size.y))
			next.append(Rect2(cut.end.x, r.position.y, r.end.x - cut.end.x, r.size.y))
			next.append(Rect2(cut.position.x, r.position.y, cut.size.x, cut.position.y - r.position.y))
			next.append(Rect2(cut.position.x, cut.end.y, cut.size.x, r.end.y - cut.end.y))
		left = next.filter(func(r: Rect2) -> bool: return r.size.x > 0.01 and r.size.y > 0.01)
	return left


## Square tiles in two colors over a dark joint.
## `y` lifts them clear of a floor that already lies there.
static func tiles(b: PoiBuilder, area: Rect2, each: float, one: Color, two: Color, y := 0.0) -> void:
	var plain := b.clad(Surface.Kind.PLAIN)
	_sheet(b, area, y + 0.008, one.darkened(0.4))
	var across := roundi(area.size.x / each)
	var down := roundi(area.size.y / each)
	var size := Vector2(area.size.x / across, area.size.y / down)
	for i in across:
		for k in down:
			_sheet(b, Rect2(area.position + Vector2(i, k) * size, size).grow(-0.004), y + 0.013, one if (i + k) % 2 == 0 else two)
	b.clad(plain)


static func _sheet(b: PoiBuilder, r: Rect2, y: float, tint: Color, up := true) -> void:
	b.face([Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)],
		Vector3(r.get_center().x, y + (-1.0 if up else 1.0), r.get_center().y), tint)


static func _begin(b: PoiBuilder) -> void:
	b.hold(Tier.DETAIL)
	b.shaded(false)
	b.clad(Surface.Kind.PLAIN)


static func _end(b: PoiBuilder) -> void:
	b.clad(PoiBuilder.GUESS)
	b.shaded(true)
	b.release()


# The diner: 17 by 8 with a counter at z = -1.2 and the kitchen behind it.

static func diner(b: PoiBuilder, sides: Array) -> void:
	_begin(b)
	tiles(b, Rect2(-8.2, -3.7, 16.4, 7.4), 0.46, PALE, Color("74b3ae"))
	line_walls(b, 17.0, 8.0, sides, [
		[0.0, 0.14, 0.05, P.CHARCOAL], [0.14, 0.86, 0.03, P.TEAL], [0.86, 0.94, 0.05, P.STEEL],
		[3.42, 3.5, 0.04, P.STEEL], [3.5, 3.72, 0.03, P.RED], [3.72, 3.8, 0.04, P.STEEL]])
	for k in 7:
		_stool(b, -4.8 + k * 1.6, -0.2)
	var dice := 0
	for x: float in [-6.4, -4.2, 4.2, 6.4]:
		_booth(b, x, 2.7, dice)
		dice += 1
	# Along the counter: napkins and sauces, and a breakfast somebody never finished.
	for x: float in [-4.4, 3.0, 4.8]:
		_table_set(b, Vector3(x, 1.072, -1.05))
	_plate(b, Vector3(1.6, 1.072, -0.98), true)
	_mug(b, Vector3(1.9, 1.072, -1.05), P.CREAM)
	_griddle(b, -4.2, -3.3)
	_plate_shelf(b, 0.6, 2.32, 6.6)
	_plate_rack(b, 7.0, -3.42)
	# What there was to eat, over the kitchen.
	var menu := [["BURGERS", "CLASSIC 6", "CHEESE 7", "DOUBLE 9"], ["BREAKFAST", "PANCAKES 5", "EGGS 4", "WAFFLES 6"], ["DRINKS", "COFFEE 2", "SHAKE 4", "SODA 2"]]
	for k in 3:
		b.push(-1.7 + k * 2.3, 3.02, -3.7)
		b.box(Vector3(0, 0, 0.03), Vector3(2.14, 0.74, 0.06), P.STEEL)
		b.box(Vector3(0, 0, 0.05), Vector3(2.04, 0.64, 0.05), Color("22433f"))
		b.letter(menu[k][0], Vector3(0, 0.21, 0.08), 0.13, P.MUSTARD)
		for line in 3:
			b.letter(menu[k][line + 1], Vector3(0, 0.03 - line * 0.14, 0.08), 0.09, P.WHITE)
		b.pop()
	# Pictures between the windows.
	for spot: Array in [[-1.75, P.RED], [1.75, P.MUSTARD]]:
		b.push(spot[0], 2.3, 3.7, 180)
		b.box(Vector3(0, 0, 0.02), Vector3(0.62, 0.82, 0.04), P.STEEL)
		b.box(Vector3(0, 0, 0.03), Vector3(0.54, 0.74, 0.04), PALE)
		_burger(b, Vector3(0, -0.06, 0.05), 0.42)
		b.box(Vector3(0, 0.28, 0.052), Vector3(0.42, 0.1, 0.01), spot[1])
		b.pop()
	_end(b)


static func _stool(b: PoiBuilder, x: float, z: float) -> void:
	var at := Vector3(x, 0, z)
	b.turned([Vector2(0.2, 0), Vector2(0.2, 0.02), Vector2(0.06, 0.05), Vector2(0.04, 0.09)], 14, [P.STEEL], at)
	b.pipe(at + Vector3.UP * 0.05, at + Vector3.UP * 0.66, 0.035, P.STEEL, 10)
	PoiProps._hoop(b, at + Vector3.UP * 0.26, 0.17, 0.014, P.STEEL, Basis.IDENTITY, 14)
	for k in 3:
		var way := Vector3(0.17, 0, 0).rotated(Vector3.UP, TAU * k / 3.0)
		b.pipe(at + Vector3.UP * 0.26, at + way + Vector3.UP * 0.26, 0.01, P.STEEL, 5)
	b.turned([Vector2(0.1, 0.63), Vector2(0.21, 0.66), Vector2(0.215, 0.7)], 16, [P.STEEL], at)
	b.turned([Vector2(0.2, 0.695), Vector2(0.215, 0.73), Vector2(0.19, 0.775), Vector2(0.1, 0.79), Vector2(0, 0.785)], 16, [P.TEAL], at)


## A table between two padded benches, with its sides to the window.
static func _booth(b: PoiBuilder, x: float, z: float, dice: int) -> void:
	b.push(x, 0, z)
	b.solid_box(Vector3(0, 0.38, 0), Vector3(0.74, 0.76, 1.5))
	b.turned([Vector2(0.26, 0), Vector2(0.26, 0.025), Vector2(0.07, 0.07), Vector2(0.05, 0.12)], 14, [P.STEEL])
	b.pipe(Vector3(0, 0.05, 0), Vector3(0, 0.72, 0), 0.05, P.STEEL, 10)
	b.box(Vector3(0, 0.735, 0), Vector3(0.76, 0.045, 1.52), P.STEEL)
	b.box(Vector3(0, 0.75, 0), Vector3(0.73, 0.03, 1.49), PALE)
	_table_set(b, Vector3(0, 0.765, 0.5))
	if dice % 2 == 0:
		_plate(b, Vector3(-0.14, 0.765, -0.3), dice == 0)
		_mug(b, Vector3(0.16, 0.765, -0.12), P.WHITE)
	else:
		_mug(b, Vector3(0.2, 0.765, -0.34), P.CREAM)
	for way: float in [-1.0, 1.0]:
		b.solid_box(Vector3(way * 0.74, 0.24, 0), Vector3(0.44, 0.48, 1.6))
		b.solid_box(Vector3(way * 0.92, 0.55, 0), Vector3(0.14, 1.1, 1.6))
		b.box(Vector3(way * 0.76, 0.06, 0), Vector3(0.38, 0.12, 1.52), P.CHARCOAL)
		b.box(Vector3(way * 0.76, 0.24, 0), Vector3(0.44, 0.26, 1.58), P.RED.darkened(0.12))
		# The seat and the back are rolls of padding side by side.
		b.box(Vector3(way * 0.75, 0.41, 0), Vector3(0.46, 0.1, 1.6), P.RED)
		b.pipe(Vector3(way * 0.53, 0.41, -0.8), Vector3(way * 0.53, 0.41, 0.8), 0.05, P.RED, 8)
		b.box(Vector3(way * 0.95, 0.66, 0), Vector3(0.07, 0.92, 1.6), P.RED.darkened(0.12))
		for k in 8:
			b.pipe(Vector3(way * 0.88, 0.46, -0.7 + k * 0.2), Vector3(way * 0.88, 1.02, -0.7 + k * 0.2), 0.086, P.RED, 8)
		b.pipe(Vector3(way * 0.935, 1.08, -0.8), Vector3(way * 0.935, 1.08, 0.8), 0.06, P.RED, 10)
		for end: float in [-0.8, 0.8]:
			b.box(Vector3(way * 0.93, 0.62, end), Vector3(0.11, 1.0, 0.02), P.STEEL)
	b.pop()


## A napkin holder with a sauce on each side.
static func _table_set(b: PoiBuilder, at: Vector3) -> void:
	b.box(at + Vector3(0, 0.07, 0), Vector3(0.09, 0.14, 0.11), P.STEEL)
	b.box(at + Vector3(0, 0.075, 0), Vector3(0.095, 0.09, 0.07), P.WHITE)
	for way: float in [-1.0, 1.0]:
		var tint := P.RED if way < 0.0 else P.MUSTARD
		b.turned([Vector2(0.028, 0), Vector2(0.03, 0.12), Vector2(0.012, 0.15), Vector2(0.004, 0.19), Vector2(0, 0.19)], 8, [tint], at + Vector3(way * 0.1, 0, 0.01))


static func _plate(b: PoiBuilder, at: Vector3, full := false) -> void:
	b.turned([Vector2(0.07, 0), Vector2(0.13, 0.018), Vector2(0.128, 0.022), Vector2(0.075, 0.01), Vector2(0, 0.01)], 16, [P.WHITE], at)
	if full:
		_burger(b, at + Vector3(0, 0.012, 0), 0.12)


static func _mug(b: PoiBuilder, at: Vector3, tint: Color) -> void:
	b.turned([Vector2(0.036, 0), Vector2(0.04, 0.09), Vector2(0.034, 0.09), Vector2(0.032, 0.07)], 10, [tint], at)
	b.turned([Vector2(0.034, 0.072), Vector2(0, 0.072)], 10, [Color("4a2f20")], at)
	PoiProps._rod(b, [at + Vector3(0.036, 0.075, 0), at + Vector3(0.062, 0.07, 0), at + Vector3(0.062, 0.03, 0), at + Vector3(0.036, 0.022, 0)], 0.006, tint, 5)


## `wide` across. On a wall it is a picture, a hand deep.
static func _burger(b: PoiBuilder, at: Vector3, wide: float) -> void:
	var r := wide * 0.5
	var flat := Vector3(1, 1, 0.05) if wide > 0.3 else Vector3.ONE
	var shape := Basis.from_scale(flat)
	for layer: Array in [[[Vector2(0.86, 0), Vector2(0.98, 0.1), Vector2(0.95, 0.24)], Color("d99a4a")], [[Vector2(1.0, 0.24), Vector2(1.06, 0.3), Vector2(1.0, 0.36)], P.GREEN],
			[[Vector2(0.98, 0.36), Vector2(1.0, 0.46), Vector2(0.96, 0.56)], Color("6b3d25")], [[Vector2(1.02, 0.56), Vector2(1.04, 0.6), Vector2(0.98, 0.62)], P.MUSTARD],
			[[Vector2(0.98, 0.62), Vector2(0.95, 0.8), Vector2(0.72, 1.02), Vector2(0.36, 1.14), Vector2(0, 1.16)], Color("d99a4a")]]:
		var line: Array[Vector2] = []
		for spot: Vector2 in layer[0]:
			line.append(spot * r)
		b.turned(line, 14, [layer[1]] as Array[Color], at, shape)


## A flat grill on an open stand, pans under it and a hood over it that goes up through the roof.
static func _griddle(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, 0, z)
	b.solid_box(Vector3(0, 0.5, 0), Vector3(1.6, 1.0, 0.76))
	for sx: float in [-0.76, 0.76]:
		for sz: float in [-0.33, 0.33]:
			b.box(Vector3(sx, 0.4, sz), Vector3(0.05, 0.8, 0.05), P.STEEL_DARK)
	b.box(Vector3(0, 0.24, 0), Vector3(1.54, 0.03, 0.7), P.STEEL)
	b.box(Vector3(0, 0.86, 0), Vector3(1.6, 0.16, 0.76), P.STEEL)
	b.box(Vector3(-0.2, 0.95, -0.02), Vector3(1.1, 0.03, 0.62), P.CHARCOAL)
	b.box(Vector3(0, 1.08, -0.36), Vector3(1.6, 0.3, 0.03), P.STEEL)
	b.pipe(Vector3(-0.8, 0.9, 0.42), Vector3(0.8, 0.9, 0.42), 0.014, P.STEEL, 6)
	for k in 3:
		b.turned([Vector2(0.045, 0), Vector2(0.05, 0.015), Vector2(0.04, 0.025), Vector2(0, 0.025)], 10, [Color("6b3d25")], Vector3(-0.55 + k * 0.22, 0.965, 0.02 + 0.06 * (k % 2)))
	# A spatula, plates to serve on, and pots below.
	b.box(Vector3(0.18, 0.97, 0.1), Vector3(0.1, 0.006, 0.12), P.STEEL, Basis(Vector3.UP, 0.5))
	b.pipe(Vector3(0.21, 0.975, 0.15), Vector3(0.36, 0.99, 0.37), 0.01, P.RED, 6)
	for k in 5:
		_plate(b, Vector3(0.6, 0.945 + k * 0.012, -0.05))
	for pot: Array in [[-0.5, 0.17, 0.26], [-0.05, 0.14, 0.2], [0.42, 0.19, 0.3]]:
		b.turned([Vector2(pot[1], 0), Vector2(pot[1], pot[2]), Vector2(pot[1] + 0.012, pot[2]), Vector2(pot[1] - 0.012, pot[2]), Vector2(pot[1] - 0.012, 0.02), Vector2(0, 0.02)], 14, [P.STEEL], Vector3(pot[0], 0.255, 0))
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(pot[0] + way * (pot[1] + 0.025), 0.255 + pot[2] * 0.75, 0), Vector3(0.05, 0.015, 0.09), P.STEEL_DARK)
	b.hull([Vector3(-0.9, 2.1, -0.4), Vector3(0.9, 2.1, -0.4), Vector3(0.9, 2.1, 0.45), Vector3(-0.9, 2.1, 0.45),
		Vector3(-0.3, 2.75, -0.4), Vector3(0.3, 2.75, -0.4), Vector3(0.3, 2.75, 0.05), Vector3(-0.3, 2.75, 0.05)], P.STEEL, false)
	b.box(Vector3(0, 2.08, 0.03), Vector3(1.84, 0.12, 0.88), P.STEEL_DARK)
	b.box(Vector3(0, 3.27, -0.18), Vector3(0.56, 1.06, 0.42), P.STEEL)
	b.pop()


## Crockery on a shelf along the back wall, over everything that stands there.
static func _plate_shelf(b: PoiBuilder, x: float, y: float, wide: float) -> void:
	b.push(x, y, -3.54)
	b.box(Vector3.ZERO, Vector3(wide, 0.03, 0.3), P.STEEL)
	for k in 6:
		b.box(Vector3((k / 5.0 - 0.5) * (wide - 0.2), -0.08, -0.05), Vector3(0.03, 0.14, 0.2), P.STEEL_DARK)
	var at := -wide * 0.5 + 0.25
	var k := 0
	while at < wide * 0.5 - 0.3:
		k += 1
		if k % 3 == 0:
			for cup in 4:
				_mug(b, Vector3(at + cup * 0.12, 0.015, 0.02), [P.WHITE, P.TEAL, P.RED][k % 9 / 3])
			at += 0.75
		else:
			for up in 4 + k % 4:
				_plate(b, Vector3(at, 0.015 + up * 0.014, 0))
			at += 0.42
	b.pop()


## Open wire shelves for the dry store, with flour, tins and trays.
static func _plate_rack(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, 0, z)
	b.solid_box(Vector3(0, 0.9, 0), Vector3(1.9, 1.8, 0.5))
	for sx: float in [-0.93, 0.0, 0.93]:
		for sz: float in [-0.22, 0.22]:
			b.pipe(Vector3(sx, 0, sz), Vector3(sx, 1.8, sz), 0.016, P.STEEL, 6)
	for y: float in [0.2, 0.75, 1.3, 1.78]:
		b.box(Vector3(0, y, 0), Vector3(1.88, 0.025, 0.46), P.STEEL)
	for k in 3:
		sack(b, Vector3(-0.6 + k * 0.6, 0.21, 0), 0.5, 0.36, PALE if k != 1 else SACK)
	var at := -0.85
	for run: Array in [[1, P.RED, 6], [3, P.CREAM, 1], [4, P.MUSTARD, 3]]:
		at = PoiParts._goods(b, Vector3(at, 0.764, 0.06), run[0], run[1], run[2], 4, 0.9)
	at = -0.85
	for run: Array in [[4, P.GREEN, 4], [2, P.BRICK, 3], [1, P.SKY, 3]]:
		at = PoiParts._goods(b, Vector3(at, 1.314, 0.06), run[0], run[1], run[2], 2, 0.9)
	b.pop()


# The food mart: 15 by 8 with its door in front, a till at the right and doors in the left end.

static func food_mart(b: PoiBuilder, sides: Array, accent: Color) -> void:
	_begin(b)
	tiles(b, Rect2(-7.2, -3.7, 14.4, 7.4), 0.6, PALE, PALE.darkened(0.1))
	_sheet(b, Rect2(-7.2, -3.7, 14.4, 7.4), 3.985, PALE, false)
	line_walls(b, 15.0, 8.0, sides, [
		[0.0, 0.12, 0.04, P.CHARCOAL], [0.12, 0.5, 0.02, accent], [0.5, 0.55, 0.035, P.WHITE],
		[3.3, 3.62, 0.02, accent], [3.62, 3.68, 0.035, P.WHITE]])
	b.box(Vector3(0, 0.02, 2.9), Vector3(1.7, 0.03, 1.0), P.CHARCOAL)
	_sign(b, Vector3(-2.4, 2.75, -3.68), 0.0, "SNACKS", 2.2, accent)
	_sign(b, Vector3(-7.18, 2.78, -0.4), 90.0, "MOTOR OIL", 2.4, accent)
	_chiller(b, 6.86, 2.6, 2.1, accent)
	_magazines(b, 3.7, 3.42, 2.6)
	_spinner(b, 1.6, -1.3, accent)
	# Behind the till, over the lockers.
	b.push(6.0, 2.2, -3.52)
	b.box(Vector3(0, 0, 0), Vector3(2.2, 0.03, 0.34), P.WHITE)
	b.box(Vector3(0, 0, 0.175), Vector3(2.2, 0.07, 0.015), accent)
	b.box(Vector3(0, 0.32, -0.16), Vector3(2.2, 0.66, 0.03), P.CREAM)
	var at := -1.0
	for run: Array in [[2, P.BRICK, 4], [4, P.TEAL, 2], [2, P.GREEN, 3]]:
		at = PoiParts._goods(b, Vector3(at, 0.018, 0.04), run[0], run[1], run[2], 3, 1.05)
	b.pop()
	_end(b)


static func _sign(b: PoiBuilder, at: Vector3, yaw: float, text: String, wide: float, tint: Color) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.box(Vector3(0, 0, 0.03), Vector3(wide, 0.44, 0.06), P.WHITE)
	b.box(Vector3(0, 0, 0.04), Vector3(wide - 0.08, 0.36, 0.06), tint)
	b.letter(text, Vector3(0, 0, 0.075), 0.2, P.WHITE)
	b.pop()


## Cold drinks in a cabinet without doors, its back to the right-hand wall.
static func _chiller(b: PoiBuilder, x: float, z: float, wide: float, accent: Color) -> void:
	b.push(x, 0, z, -90)
	b.solid_box(Vector3(0, 1.05, 0), Vector3(wide, 2.1, 0.68))
	b.box(Vector3(0, 0.16, 0), Vector3(wide, 0.32, 0.68), P.CHARCOAL)
	for k in 5:
		b.box(Vector3(0, 0.08 + k * 0.045, 0.343), Vector3(wide - 0.3, 0.018, 0.012), P.STEEL_DARK)
	b.box(Vector3(0, 1.05, -0.31), Vector3(wide, 1.6, 0.06), P.WHITE)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * (wide * 0.5 - 0.03), 1.05, 0), Vector3(0.06, 1.6, 0.68), P.WHITE)
	b.box(Vector3(0, 1.97, 0.02), Vector3(wide, 0.3, 0.72), accent)
	b.letter("COLD DRINKS", Vector3(0, 1.97, 0.39), 0.16, P.WHITE)
	b.skin = Coat.GLOW
	b.box(Vector3(0, 1.8, 0.28), Vector3(wide - 0.16, 0.04, 0.05), Color("d8f4ff"))
	b.skin = Coat.MATTE
	var tints: Array[Color] = [P.RED, P.SKY, P.GREEN, P.ORANGE, P.TEAL, P.MUSTARD, P.NAVY]
	for row in 4:
		var y := 0.36 + row * 0.37
		b.box(Vector3(0, y, 0.0), Vector3(wide - 0.12, 0.022, 0.56), P.STEEL)
		b.box(Vector3(0, y + 0.01, 0.285), Vector3(wide - 0.12, 0.05, 0.012), P.WHITE)
		var at := -wide * 0.5 + 0.1
		var dice := row * 3 + 1
		while at < wide * 0.5 - 0.3:
			dice += 1
			if dice % 6 == 0:
				at += 0.34  # Sold out.
			else:
				at = PoiParts._goods(b, Vector3(at, y + 0.012, 0.14), 1 if row == 1 else 2, tints[dice % tints.size()], 3, dice, wide * 0.5 - 0.08)
	b.pop()


## Papers and magazines on two steps, low enough to stand under the window.
static func _magazines(b: PoiBuilder, x: float, z: float, wide: float) -> void:
	b.push(x, 0, z, 180)
	b.solid_box(Vector3(0, 0.3, 0), Vector3(wide, 0.6, 0.46))
	b.box(Vector3(0, 0.14, 0), Vector3(wide, 0.28, 0.44), P.TIMBER_LIGHT)
	b.box(Vector3(0, 0.36, -0.12), Vector3(wide, 0.2, 0.2), P.TIMBER_LIGHT)
	var tints: Array[Color] = [P.RED, P.SKY, P.MUSTARD, P.TEAL, P.BRICK, P.GREEN, P.NAVY, P.ORANGE]
	var count := int(wide / 0.26)
	for step in 2:
		for k in count:
			if (k + step * 2) % 5 == 4:
				continue
			var mid := Vector3((k + 0.5) / count * wide - wide * 0.5, 0.28 + step * 0.18, 0.12 - step * 0.2)
			var lean := Basis(Vector3.RIGHT, -0.32)
			var tint := tints[(k * 3 + step * 5) % tints.size()]
			for page in 2:
				b.box(mid + lean * Vector3(0.008 * page, 0.13, -0.012 * page), Vector3(0.19, 0.25, 0.01), tint, lean)
			b.box(mid + lean * Vector3(0, 0.215, 0.006), Vector3(0.16, 0.045, 0.004), P.WHITE, lean)
			b.box(mid + lean * Vector3(0, 0.09, 0.006), Vector3(0.12, 0.11, 0.004), tint.lightened(0.35), lean)
		b.box(Vector3(0, 0.3 + step * 0.18, 0.2 - step * 0.2), Vector3(wide, 0.05, 0.012), P.TIMBER)
	b.pop()


## Bags of crisps on a round stand.
static func _spinner(b: PoiBuilder, x: float, z: float, accent: Color) -> void:
	b.push(x, 0, z)
	b.solid_box(Vector3(0, 0.8, 0), Vector3(0.5, 1.6, 0.5))
	b.turned([Vector2(0.26, 0), Vector2(0.26, 0.03), Vector2(0.05, 0.07)], 14, [P.STEEL_DARK])
	b.pipe(Vector3(0, 0.05, 0), Vector3(0, 1.62, 0), 0.02, P.STEEL, 8)
	b.turned([Vector2(0, 1.62), Vector2(0.17, 1.62), Vector2(0.17, 1.76), Vector2(0, 1.76)], 14, [accent])
	var tints: Array[Color] = [P.MUSTARD, P.RED, P.GREEN, P.SKY]
	for row in 3:
		var y := 0.42 + row * 0.42
		PoiProps._hoop(b, Vector3(0, y, 0), 0.24, 0.007, P.STEEL, Basis.IDENTITY, 16)
		for k in 6:
			var turn := Basis(Vector3.UP, TAU * (k + row * 0.5) / 6.0)
			b.pipe(Vector3(0, y, 0), turn * Vector3(0, y, 0.24), 0.005, P.STEEL, 4)
			if (k + row * 2) % 5 == 3:
				continue
			var bag := turn * Vector3(0, y - 0.13, 0.22)
			var tint := tints[(k + row) % 4]
			_puffed(b, bag + turn * Vector3(0, 0, -0.03), Vector3(0.18, 0.07, 0.24), tint, turn * Basis(Vector3.RIGHT, PI * 0.5))
			b.box(bag + turn * Vector3(0, 0.0, 0.041), Vector3(0.1, 0.07, 0.006), P.WHITE, turn)
	b.pop()


# The warehouse: 30 by 17, three bays in front at x = -10, 0 and 10 and one behind at 0.

static func warehouse(b: PoiBuilder, sides: Array) -> void:
	_begin(b)
	line_walls(b, 30.0, 17.0, sides, [
		[0.0, 1.15, 0.03, Color("56788a")], [1.15, 1.27, 0.04, P.MUSTARD], [1.27, 6.15, 0.02, PALE]])
	# A lane from the front to the back, and the numbers of the bays.
	for x: float in [-2.75, 2.75]:
		_sheet(b, Rect2(x - 0.06, -8.1, 0.12, 16.2), 0.012, P.MUSTARD)
	for x: float in [-10.0, 10.0]:
		for way: float in [-2.75, 2.75]:
			_sheet(b, Rect2(x + way - 0.06, 3.4, 0.12, 4.7), 0.012, P.MUSTARD)
		_sheet(b, Rect2(x - 2.81, 3.28, 5.62, 0.12), 0.012, P.MUSTARD)
	for k in 3:
		b.letter(str(k + 1), Vector3(-10.0 + k * 10.0, 0.014, 6.2), 1.5, P.MUSTARD, false, Basis(Vector3.RIGHT, -PI * 0.5))
		b.push(-7.0 + k * 10.0 if k < 2 else 13.4, 2.5, 8.2, 180)
		b.box(Vector3(0, 0, 0.03), Vector3(0.9, 0.9, 0.05), P.NAVY)
		b.letter(str(k + 1), Vector3(0, 0, 0.06), 0.56, P.WHITE)
		b.pop()
	b.shaded(true)
	pallet_rack(b, -5.0, 0.4, 90.0, 0)
	pallet_rack(b, 5.0, 0.4, 90.0, 1)
	# Empty pallets by the crates, a full one by the front.
	for k in 7:
		pallet(b, Vector3(-10.7, k * 0.145, -6.6), 4.0 * ((k * 5) % 3 - 1))
	b.solid_box(Vector3(-10.7, 0.51, -6.6), Vector3(1.2, 1.02, 1.0))
	pallet(b, Vector3(13.4, 0, 6.6), 6.0)
	_sacks(b, Vector3(13.4, 0.145, 6.6), 4)
	_workbench(b, -14.22, 5.6)
	_end(b)


static func pallet(b: PoiBuilder, at: Vector3, yaw := 0.0) -> void:
	b.push(at.x, at.y, at.z, yaw)
	for k in 7:
		b.box(Vector3(-0.54 + k * 0.18, 0.132, 0), Vector3(0.12, 0.02, 1.0), PALLET.darkened(0.05 * (k % 3)))
	for z: float in [-0.44, 0.0, 0.44]:
		b.box(Vector3(0, 0.07, z), Vector3(1.2, 0.1, 0.09), PALLET.darkened(0.12))
		b.box(Vector3(0, 0.01, z), Vector3(1.2, 0.02, 0.1), PALLET.darkened(0.06))
	b.pop()


## A filled sack lying down, `long` by `wide`.
static func sack(b: PoiBuilder, at: Vector3, long: float, wide: float, tint: Color, turn := Basis.IDENTITY) -> void:
	_puffed(b, at, Vector3(long, wide * 0.36, wide), tint, turn)


## Something soft: narrower at its foot and its top than halfway up.
static func _puffed(b: PoiBuilder, at: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	var rings: Array[Vector3] = [Vector3(0.84, 0.0, 0.8), Vector3(1.0, 0.5, 1.0), Vector3(0.74, 1.0, 0.64)]
	for k in 2:
		var corners: Array[Vector3] = []
		for ring: Vector3 in [rings[k], rings[k + 1]]:
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				corners.append(at + turn * Vector3(corner.x * ring.x * size.x * 0.5, ring.y * size.y, corner.y * ring.z * size.z * 0.5))
		b.hull(corners, tint, false)


static func _sacks(b: PoiBuilder, at: Vector3, layers: int) -> void:
	for up in layers:
		for k in 4:
			var spot := Vector3(-0.29 + 0.58 * (k % 2), up * 0.15, -0.23 + 0.46 * (k / 2))
			sack(b, at + spot, 0.6, 0.5, SACK.darkened(0.04 * ((k + up) % 3)))
	b.solid_box(at + Vector3(0, layers * 0.075 - 0.07, 0), Vector3(1.2, layers * 0.15 + 0.14, 1.0))


## Two bays of pallet racking, three pallets high, its length along x.
static func pallet_rack(b: PoiBuilder, x: float, z: float, yaw: float, dice: int) -> void:
	b.push(x, 0, z, yaw)
	var blue := Color("2f6fa8")
	for sx: float in [-2.8, 0.0, 2.8]:
		for sz: float in [-0.5, 0.5]:
			b.block(Vector3(sx, 1.95, sz), Vector3(0.09, 3.9, 0.09), blue)
			b.box(Vector3(sx, 0.01, sz), Vector3(0.18, 0.02, 0.18), P.STEEL_DARK)
		for k in 6:
			var y := 0.25 + k * 0.6
			b.bar(Vector3(sx, y, -0.5 if k % 2 == 0 else 0.5), Vector3(sx, y + 0.6, 0.5 if k % 2 == 0 else -0.5), 0.035, 0.035, blue)
	for y: float in [1.35, 2.65]:
		for sz: float in [-0.5, 0.5]:
			b.box(Vector3(0, y, sz), Vector3(5.6, 0.12, 0.05), P.ORANGE)
		b.solid_box(Vector3(0, y, 0), Vector3(5.6, 0.14, 1.05))
		for k in 14:
			b.box(Vector3(-2.6 + k * 0.4, y + 0.05, 0), Vector3(0.1, 0.025, 0.98), PALLET)
	for level in 3:
		for k in 4:
			var kind := (k * 3 + level * 2 + dice * 5) % 7
			var at := Vector3([-2.1, -0.72, 0.72, 2.1][k], [0.0, 1.415, 2.715][level], 0)
			if kind == 6:
				continue
			pallet(b, at)
			_load(b, at + Vector3.UP * 0.145, kind)
	b.pop()


## What came in on a pallet.
static func _load(b: PoiBuilder, at: Vector3, kind: int) -> void:
	match kind:
		0, 4:
			_sacks(b, at, 3 if kind == 0 else 5)
		1:  # Drums, strapped together.
			for x: float in [-0.29, 0.29]:
				for z: float in [-0.25, 0.25]:
					b.turned([Vector2(0.235, 0), Vector2(0.24, 0.3), Vector2(0.25, 0.32), Vector2(0.24, 0.34), Vector2(0.24, 0.6), Vector2(0.25, 0.62), Vector2(0.235, 0.86), Vector2(0.2, 0.84), Vector2(0, 0.84)], 14, [P.TEAL if x * z > 0.0 else P.SKY], at + Vector3(x, 0, z))
			b.solid_box(at + Vector3.UP * 0.36, Vector3(1.08, 1.0, 0.98))
		2:  # Tires, lying in stacks.
			for x: float in [-0.3, 0.3]:
				for up in 4:
					b.turned([Vector2(0.16, 0.02), Vector2(0.27, 0), Vector2(0.3, 0.05), Vector2(0.3, 0.13), Vector2(0.27, 0.18), Vector2(0.16, 0.16), Vector2(0.16, 0.02)], 16, [P.RUBBER], at + Vector3(x, up * 0.18, 0.03 * (up % 2)))
			b.solid_box(at + Vector3.UP * 0.29, Vector3(1.18, 0.86, 0.62))
		3:  # Planks with battens between.
			for up in 5:
				for k in 5:
					b.box(at + Vector3(0, 0.05 + up * 0.11, -0.4 + k * 0.2), Vector3(1.28, 0.05, 0.17), P.TIMBER_LIGHT.darkened(0.05 * ((k + up) % 3)))
				for x: float in [-0.5, 0.5]:
					b.box(at + Vector3(x, 0.01 + up * 0.11, 0), Vector3(0.05, 0.04, 0.94), P.TIMBER)
			b.solid_box(at + Vector3.UP * 0.22, Vector3(1.28, 0.72, 0.98))
		_:  # Coils of rope.
			for x: float in [-0.29, 0.29]:
				for up in 6:
					PoiProps._hoop(b, at + Vector3(x, 0.05 + up * 0.08, 0), 0.2, 0.045, PoiProps.ROPE.darkened(0.07 * (up % 2)), Basis.IDENTITY, 14)
			b.solid_box(at + Vector3.UP * 0.18, Vector3(1.08, 0.64, 0.52))


## Its back to a wall: a vice, a tin of screws and tools on a board.
static func _workbench(b: PoiBuilder, x: float, z: float, yaw := 90.0) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.46, 0), Vector3(2.4, 0.92, 0.76))
	for sx: float in [-1.12, 1.12]:
		for sz: float in [-0.3, 0.3]:
			b.box(Vector3(sx, 0.43, sz), Vector3(0.1, 0.86, 0.1), P.TIMBER)
	b.box(Vector3(0, 0.25, 0), Vector3(2.2, 0.04, 0.64), P.TIMBER_LIGHT)
	for k in 4:
		b.box(Vector3(0, 0.89, -0.285 + k * 0.19), Vector3(2.4, 0.06, 0.184), P.TIMBER_LIGHT.darkened(0.05 * (k % 2)))
	b.box(Vector3(0, 0.8, 0.34), Vector3(2.3, 0.12, 0.05), P.TIMBER)
	PoiProps._rod(b, [Vector3(-0.8, 0.31, 0), Vector3(0.3, 0.31, 0.05)], 0.04, P.STEEL_DARK)
	PoiProps._rod(b, [Vector3(-0.7, 0.31, 0.14), Vector3(0.5, 0.31, 0.16)], 0.03, P.STEEL)
	# The vice.
	b.box(Vector3(0.8, 0.95, 0.2), Vector3(0.18, 0.06, 0.2), P.NAVY)
	b.box(Vector3(0.8, 1.04, 0.14), Vector3(0.2, 0.14, 0.08), P.NAVY)
	b.box(Vector3(0.8, 1.04, 0.34), Vector3(0.2, 0.14, 0.06), P.NAVY)
	b.pipe(Vector3(0.8, 1.01, 0.14), Vector3(0.8, 1.01, 0.48), 0.018, P.STEEL, 8)
	b.pipe(Vector3(0.68, 1.01, 0.47), Vector3(0.92, 1.01, 0.47), 0.009, P.STEEL, 6)
	b.turned([Vector2(0.05, 0), Vector2(0.05, 0.12), Vector2(0.045, 0.12), Vector2(0.045, 0.02), Vector2(0, 0.02)], 12, [P.RED], Vector3(-0.3, 0.92, -0.1))
	# The board: a saw, a hammer, spanners by size.
	b.box(Vector3(0, 1.75, -0.36), Vector3(2.2, 0.9, 0.03), PALLET)
	b.push(-0.7, 1.8, -0.33)
	b.hull([Vector3(-0.28, -0.03, 0), Vector3(0.24, -0.09, 0), Vector3(0.24, 0.07, 0), Vector3(-0.28, 0.03, 0), Vector3(-0.28, -0.03, 0.006), Vector3(0.24, -0.09, 0.006), Vector3(0.24, 0.07, 0.006), Vector3(-0.28, 0.03, 0.006)], P.STEEL, false)
	b.box(Vector3(0.3, -0.02, 0.005), Vector3(0.13, 0.17, 0.03), P.BRICK)
	b.pop()
	b.pipe(Vector3(0.0, 1.5, -0.32), Vector3(0.0, 1.88, -0.32), 0.017, P.TIMBER_LIGHT, 8)
	b.box(Vector3(0.0, 1.9, -0.32), Vector3(0.16, 0.05, 0.045), P.STEEL_DARK)
	for k in 5:
		var tall := 0.3 - k * 0.035
		var foot := Vector3(0.36 + k * 0.13, 1.98 - tall, -0.335)
		b.box(foot + Vector3.UP * tall * 0.5, Vector3(0.022, tall, 0.012), P.STEEL)
		for y: float in [0.0, tall]:
			PoiProps._hoop(b, foot + Vector3.UP * y, 0.026, 0.009, P.STEEL, Basis(Vector3.RIGHT, PI * 0.5), 10)
	b.pop()
