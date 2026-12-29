extends RefCounted
## Railway cars that stand on a siding: box car, covered grain hopper, tank car, flat car with
## lumber, and the crew's caboose. Each lies along z with its middle at the origin and the top of
## the rails at y = 0, on two four-wheeled trucks. An open one can be climbed into from +x.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Insides := preload("res://scripts/world_gen/poi/poi_insides.gd")
const Tier := PoiBuilder.Tier

const DECK := 1.1
const HALF := 1.45
const WHEEL := 0.42
const BLACK := Color("2f343c")
const IRON := Color("4a505a")


## The bed: trucks, a sill with its frame, couplers, and a brake wheel at one end.
static func _bed(b: PoiBuilder, long: float, tint: Color, trucks := 4.2, planked := false) -> void:
	b.use(Tier.SHELL)
	var was := b.clad(Surface.Kind.PLAIN)
	b.block(Vector3(0, DECK - 0.14, 0), Vector3(HALF * 2.0, 0.28, long), tint)
	b.box(Vector3(0, DECK - 0.4, 0), Vector3(0.5, 0.3, long - 0.5), BLACK)
	for way: float in [-1.0, 1.0]:
		_truck(b, way * trucks)
		b.solid_box(Vector3(0, 0.38, way * trucks), Vector3(1.7, 1.6, 2.6))
	b.use(Tier.DETAIL)
	for way: float in [-1.0, 1.0]:
		var end := way * long * 0.5
		# A knuckle on its shank, and the air hose that hangs beside it.
		b.box(Vector3(0, 0.72, end + way * 0.2), Vector3(0.18, 0.2, 0.5), BLACK)
		b.box(Vector3(0.07, 0.72, end + way * 0.5), Vector3(0.24, 0.28, 0.2), IRON)
		b.box(Vector3(-0.1, 0.72, end + way * 0.56), Vector3(0.1, 0.24, 0.24), IRON)
		b.bar(Vector3(0.36, 0.8, end + way * 0.02), Vector3(0.4, 0.42, end + way * 0.24), 0.05, 0.05, P.RUBBER)
		b.bar(Vector3(0.4, 0.42, end + way * 0.24), Vector3(0.34, 0.36, end + way * 0.42), 0.05, 0.05, P.RUBBER)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (HALF + 0.01), DECK - 0.26, 0), Vector3(0.05, 0.06, long - 0.1), BLACK)
		# Steps at the corners.
		for way: float in [-1.0, 1.0]:
			var z := way * (long * 0.5 - 0.4)
			for x: float in [-0.2, 0.2]:
				b.box(Vector3(side * (HALF - 0.04), 0.66, z + x), Vector3(0.04, 0.46, 0.04), IRON)
			b.box(Vector3(side * (HALF - 0.04), 0.45, z), Vector3(0.08, 0.04, 0.44), IRON)
	# The brake cylinder and its rods under the floor.
	b.pipe(Vector3(0.7, 0.68, -0.5), Vector3(0.7, 0.68, 0.4), 0.17, IRON, 10)
	b.bar(Vector3(0.7, 0.68, 0.4), Vector3(0.3, 0.6, trucks - 1.3), 0.04, 0.04, IRON)
	b.clad(was)
	if planked:
		for k in roundi(long / 0.3):
			b.box(Vector3(0, DECK + 0.02, -long * 0.5 + 0.15 + k * 0.3), Vector3(HALF * 2.0, 0.04, 0.28), P.TIMBER.darkened(0.12 * absf(sin(k * 2.3))))


## Two axles in a pair of cast side frames, with springs between.
static func _truck(b: PoiBuilder, z: float) -> void:
	for axle: float in [-0.9, 0.9]:
		b.use(Tier.SHELL)
		for side: float in [-1.0, 1.0]:
			# Tread, then the flange on the inside of the rail.
			var turn := Basis(Vector3.BACK, -side * PI * 0.5)
			b.turned([Vector2(0, 0), Vector2(WHEEL + 0.03, 0), Vector2(WHEEL + 0.03, 0.03), Vector2(WHEEL, 0.05), Vector2(WHEEL - 0.01, 0.15), Vector2(WHEEL - 0.07, 0.15), Vector2(WHEEL - 0.08, 0.11), Vector2(0.14, 0.11), Vector2(0.12, 0.17), Vector2(0, 0.17)] as Array[Vector2],
				16, [IRON, IRON, P.STEEL, P.STEEL, P.STEEL, IRON, P.RUST.darkened(0.35), IRON, IRON], Vector3(side * 0.67, WHEEL, z + axle), turn)
		b.use(Tier.DETAIL)
		b.pipe(Vector3(-0.68, WHEEL, z + axle), Vector3(0.68, WHEEL, z + axle), 0.07, IRON, 8)
	b.use(Tier.SHELL)
	b.box(Vector3(0, 0.62, z), Vector3(2.0, 0.24, 0.36), BLACK)
	for side: float in [-1.0, 1.0]:
		var x := side * 0.96
		b.bar(Vector3(x, 0.7, z - 0.95), Vector3(x, 0.72, z + 0.95), 0.12, 0.13, BLACK)
		b.use(Tier.DETAIL)
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(x, 0.68, z + way * 0.95), Vector3(x, 0.24, z + way * 0.3), 0.11, 0.12, BLACK)
			b.box(Vector3(x, WHEEL, z + way * 0.9), Vector3(0.18, 0.24, 0.26), IRON)
			for k in 2:
				b.turned([Vector2(0.055, 0.29), Vector2(0.075, 0.35), Vector2(0.055, 0.42), Vector2(0.075, 0.48), Vector2(0.055, 0.56)] as Array[Vector2], 8, [P.RUST], Vector3(x, 0, z + way * 0.09 - 0.0 + (k - 0.5) * 0.0))
		b.bar(Vector3(x, 0.24, z - 0.34), Vector3(x, 0.24, z + 0.34), 0.14, 0.1, BLACK)
		b.use(Tier.SHELL)


## Rungs on the side of a car near one end, and at that end too.
static func _ladder(b: PoiBuilder, side: float, z: float, low: float, high: float) -> void:
	for k in floori((high - low) / 0.36) + 1:
		b.box(Vector3(side * (HALF + 0.12), low + k * 0.36, z), Vector3(0.035, 0.035, 0.46), IRON)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(side * (HALF + 0.1), (low + high) * 0.5, z + way * 0.23), Vector3(0.05, high - low + 0.2, 0.035), IRON)


static func _brake_wheel(b: PoiBuilder, mid: Vector3, way: float) -> void:
	var turn := Basis(Vector3.RIGHT, way * PI * 0.5)
	b.turned([Vector2(0.19, 0), Vector2(0.23, 0), Vector2(0.23, 0.04), Vector2(0.19, 0.04), Vector2(0.19, 0)] as Array[Vector2], 14, [P.RUST], mid, turn)
	for k in 3:
		b.box(mid + Vector3(0, 0, way * 0.02), Vector3(0.4, 0.03, 0.02), P.RUST, Basis(Vector3.BACK, k * PI / 3.0))
	b.box(mid - Vector3(0, 0, way * 0.08), Vector3(0.05, 0.05, 0.16), IRON)


## Open treads from the ground up to the floor at `x`, between two slanting sides. They are
## walked up as one slope.
static func _steps(b: PoiBuilder, x: float, z: float, wide: float, tint: Color) -> void:
	var foot := x + 1.9
	var low := -0.34  # The ground, from the top of the rails.
	var high := DECK + 0.03
	for k in 5:
		var part := (k + 0.5) / 5.0
		b.box(Vector3(lerpf(foot, x, part), lerpf(low, high, part) + 0.06, z), Vector3(0.36, 0.05, wide - 0.1), tint)
	for side: float in [-1.0, 1.0]:
		b.bar(Vector3(foot + 0.05, low - 0.06, z + side * (wide * 0.5 - 0.03)), Vector3(x - 0.02, high - 0.06, z + side * (wide * 0.5 - 0.03)), 0.05, 0.2, tint.darkened(0.2))
	b._paint = tint
	var points: Array[Vector3] = []
	for y: Array in [[low - 0.3, low - 0.3], [low, high]]:
		points.append_array([Vector3(foot + 0.1, y[0], z - wide * 0.5), Vector3(foot + 0.1, y[0], z + wide * 0.5), Vector3(x - 0.02, y[1], z + wide * 0.5), Vector3(x - 0.02, y[1], z - wide * 0.5)] as Array[Vector3])
	b.solid_hull(points)


## The reporting mark and number that every car carries on its side.
static func _marks(b: PoiBuilder, side: float, spot: Vector3, words: String, number: String, tint := P.CREAM) -> void:
	var turn := Basis(Vector3.UP, side * PI * 0.5)
	b.letter(words, Vector3(side * spot.x, spot.y, spot.z), 0.42, tint, false, turn)
	b.letter(number, Vector3(side * spot.x, spot.y - 0.52, spot.z), 0.26, tint, false, turn)


## Twelve metres of box car. An open one has its near door slid back and steps before it.
static func box_car(b: PoiBuilder, tint: Color, open: bool, number := "40127") -> void:
	var long := 12.0
	var tall := 2.9
	var top := DECK + tall
	_bed(b, long, BLACK)
	b.use(Tier.SHELL)
	var was := b.clad(Surface.Kind.PLAIN)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(0, DECK + tall * 0.5, way * 5.92), Vector3(HALF * 2.0, tall, 0.12), tint)
		for side: float in [-1.0, 1.0]:
			b.block(Vector3(side * 1.4, DECK + tall * 0.5, way * 3.6), Vector3(0.1, tall, 4.6), tint)
	for side: float in [-1.0, 1.0]:
		var aside := 2.5 if open and side > 0.0 else 0.0
		b.block(Vector3(side * 1.52, DECK + tall * 0.5, aside), Vector3(0.08, tall - 0.14, 2.6), tint.lightened(0.07))
	# A low roof with a ridge, and the walk along it.
	b.hull([Vector3(-1.55, top, -6.1), Vector3(1.55, top, -6.1), Vector3(1.55, top, 6.1), Vector3(-1.55, top, 6.1), Vector3(-0.3, top + 0.24, -6.1), Vector3(0.3, top + 0.24, -6.1), Vector3(0.3, top + 0.24, 6.1), Vector3(-0.3, top + 0.24, 6.1)] as Array[Vector3], P.SLATE_LIGHT)
	b.use(Tier.DETAIL)
	b.box(Vector3(0, top + 0.31, 0), Vector3(0.5, 0.04, 12.0), P.STEEL_DARK)
	for k in 9:
		b.box(Vector3(0, top + 0.13, -5.6 + k * 1.4), Vector3(2.9, 0.05, 0.07), P.SLATE)
	for side: float in [-1.0, 1.0]:
		for way: float in [-1.0, 1.0]:
			for k in 6:
				b.box(Vector3(side * 1.475, DECK + tall * 0.5, way * (1.42 + k * 0.87)), Vector3(0.05, tall, 0.09), tint.darkened(0.14))
			for y: float in [DECK + 0.05, top - 0.06]:
				b.box(Vector3(side * 1.48, y, way * 3.64), Vector3(0.07, 0.12, 4.6), tint.darkened(0.22))
		# The track the door hangs from and the one it runs on.
		for y: float in [DECK + 0.02, top - 0.03]:
			b.box(Vector3(side * 1.57, y, 1.3), Vector3(0.1, 0.09, 5.4), IRON)
		var aside := 2.5 if open and side > 0.0 else 0.0
		for z: float in [-1.24, -0.42, 0.42, 1.24]:
			b.box(Vector3(side * 1.575, DECK + tall * 0.5, aside + z), Vector3(0.05, tall - 0.18, 0.08), tint.darkened(0.1))
		for y: float in [0.3, 0.62]:
			b.box(Vector3(side * 1.575, DECK + tall * y, aside), Vector3(0.05, 0.08, 2.5), tint.darkened(0.1))
		b.box(Vector3(side * 1.62, DECK + 1.1, aside - 1.1), Vector3(0.05, 0.36, 0.06), IRON)
		_ladder(b, side, side * 5.6, DECK + 0.2, top - 0.2)
		_marks(b, side, Vector3(1.505, top - 0.75, -side * 3.7), "KBN", number)
		if open and side > 0.0:
			# Boards inside, and a door frame.
			for z: float in [-1.27, 1.27]:
				b.box(Vector3(1.42, DECK + tall * 0.5, z), Vector3(0.16, tall, 0.09), tint.darkened(0.3))
	_brake_wheel(b, Vector3(0.7, top - 0.6, 6.1), 1.0)
	b.clad(was)
	if open:
		_box_car_room(b, top)
		b.use(Tier.SHELL)
		_steps(b, 1.5, 0.0, 1.4, P.TIMBER_LIGHT)
	b.use(Tier.SHELL)


## What is inside: board lining, sacks on a pallet, and where somebody rode along.
static func _box_car_room(b: PoiBuilder, top: float) -> void:
	b.shaded(false)
	for k in 38:
		b.box(Vector3(0, DECK + 0.012, -5.7 + k * 0.308), Vector3(2.7, 0.024, 0.29), P.TIMBER.darkened(0.14 * absf(sin(k * 1.9))))
	for side: float in [-1.0, 1.0]:
		for way: float in [-1.0, 1.0]:
			for y in 7:
				if side > 0.0 and way < 0.0 and y == 4:
					continue  # One is missing.
				b.box(Vector3(side * 1.335, DECK + 0.24 + y * 0.4, way * 3.6), Vector3(0.03, 0.37, 4.55), P.TIMBER_LIGHT.darkened(0.08 * ((y + int(way) + 1) % 3)))
	for way: float in [-1.0, 1.0]:
		for y in 7:
			b.box(Vector3(0, DECK + 0.24 + y * 0.4, way * 5.84), Vector3(2.64, 0.37, 0.03), P.TIMBER_LIGHT.darkened(0.06 * (y % 3)))
	var was := b.clad(Surface.Kind.PLAIN)
	Insides.pallet(b, Vector3(-0.6, DECK + 0.024, 4.9))
	for k in 6:
		Insides._puffed(b, Vector3(-0.6 + 0.29 * (1 if k % 2 else -1), DECK + 0.17 + 0.16 * (k / 4), 4.9 + (0.24 * (1 if k % 4 < 2 else -1))), Vector3(0.54, 0.17, 0.44), Color("c3ac80").darkened(0.05 * (k % 3)))
	b.solid_box(Vector3(-0.6, DECK + 0.25, 4.9), Vector3(1.2, 0.5, 1.0))
	b.box(Vector3(0.85, DECK + 0.06, 4.6), Vector3(0.75, 0.08, 1.9), P.NAVY)
	b.box(Vector3(0.85, DECK + 0.115, 4.35), Vector3(0.8, 0.05, 1.2), P.MUSTARD.darkened(0.15))
	Insides._puffed(b, Vector3(0.85, DECK + 0.1, 5.35), Vector3(0.56, 0.13, 0.34), P.CREAM)
	b.clad(was)
	b.shaded(true)


## A covered hopper: sloped ends, three bays with gates below and round hatches above.
static func hopper(b: PoiBuilder, tint: Color, number := "7315") -> void:
	var top := DECK + 2.95
	_bed(b, 12.0, BLACK)
	b.use(Tier.SHELL)
	var was := b.clad(Surface.Kind.PLAIN)
	# The body narrows towards the floor at both ends; the ladders stand under the slopes.
	var half := HALF + 0.02
	b.hull([Vector3(-half, DECK + 1.0, -5.9), Vector3(half, DECK + 1.0, -5.9), Vector3(half, DECK + 1.0, 5.9), Vector3(-half, DECK + 1.0, 5.9), Vector3(-half, top, -5.9), Vector3(half, top, -5.9), Vector3(half, top, 5.9), Vector3(-half, top, 5.9)] as Array[Vector3], tint)
	b.hull([Vector3(-half, DECK, -4.2), Vector3(half, DECK, -4.2), Vector3(half, DECK, 4.2), Vector3(-half, DECK, 4.2), Vector3(-half, DECK + 1.0, -5.9), Vector3(half, DECK + 1.0, -5.9), Vector3(half, DECK + 1.0, 5.9), Vector3(-half, DECK + 1.0, 5.9)] as Array[Vector3], tint)
	b.hull([Vector3(-half, top, -5.9), Vector3(half, top, -5.9), Vector3(half, top, 5.9), Vector3(-half, top, 5.9), Vector3(-0.8, top + 0.26, -5.9), Vector3(0.8, top + 0.26, -5.9), Vector3(0.8, top + 0.26, 5.9), Vector3(-0.8, top + 0.26, 5.9)] as Array[Vector3], tint.lightened(0.06))
	for z: float in [-2.6, 0.0, 2.6]:
		b.hull([Vector3(-0.5, 0.34, z - 0.35), Vector3(0.5, 0.34, z - 0.35), Vector3(0.5, 0.34, z + 0.35), Vector3(-0.5, 0.34, z + 0.35), Vector3(-1.3, DECK - 0.28, z - 1.1), Vector3(1.3, DECK - 0.28, z - 1.1), Vector3(1.3, DECK - 0.28, z + 1.1), Vector3(-1.3, DECK - 0.28, z + 1.1)] as Array[Vector3], tint.darkened(0.12), absf(z) < 1.0)
	b.use(Tier.DETAIL)
	for z: float in [-2.6, 0.0, 2.6]:
		b.box(Vector3(0, 0.31, z), Vector3(1.3, 0.07, 0.8), IRON)
	for side: float in [-1.0, 1.0]:
		for k in 11:
			var z := -5.5 + k * 1.1
			var foot := DECK + maxf(absf(z) - 4.2, 0.0) / 1.7
			b.box(Vector3(side * (half + 0.03), (foot + top) * 0.5, z), Vector3(0.07, top - foot, 0.1), tint.darkened(0.12))
		b.box(Vector3(side * (half + 0.04), top - 0.05, 0), Vector3(0.1, 0.12, 11.8), tint.darkened(0.2))
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(side * 1.3, DECK, way * 5.6), Vector3(side * 1.3, DECK + 1.1, way * 5.6), 0.08, 0.08, IRON)
		_ladder(b, side, side * 5.62, DECK + 0.5, top - 0.1)
		_marks(b, side, Vector3(half + 0.075, top - 0.75, -side * 2.75), "MILLBROOK", "GRAIN " + number, P.CHARCOAL)
	b.box(Vector3(0, top + 0.31, 0), Vector3(0.4, 0.04, 11.6), P.STEEL_DARK)
	for z: float in [-4.4, -1.5, 1.5, 4.4]:
		for side: float in [-1.0, 1.0]:
			b.turned([Vector2(0.32, 0), Vector2(0.32, 0.1), Vector2(0.24, 0.16), Vector2(0, 0.17)] as Array[Vector2], 12, [IRON, P.STEEL, P.STEEL], Vector3(side * 0.55, top + 0.24, z))
	_brake_wheel(b, Vector3(0.7, top - 0.5, 6.05), 1.0)
	b.clad(was)
	b.use(Tier.SHELL)


## A tank with a dome, on saddles, banded down, with a walk round it.
static func tank_car(b: PoiBuilder, tint: Color, number := "1184") -> void:
	var mid := DECK + 1.3
	_bed(b, 11.0, BLACK, 3.9)
	b.use(Tier.SHELL)
	var was := b.clad(Surface.Kind.PLAIN)
	var turn := Basis(Vector3.RIGHT, PI * 0.5)
	b.turned([Vector2(0, -4.95), Vector2(0.7, -4.86), Vector2(1.12, -4.6), Vector2(1.22, -4.3), Vector2(1.22, 4.3), Vector2(1.12, 4.6), Vector2(0.7, 4.86), Vector2(0, 4.95)] as Array[Vector2], 24, [tint, tint, tint, tint, tint, tint, tint], Vector3(0, mid, 0), turn)
	# Solid as three boxes inside the round.
	b.solid_box(Vector3(0, mid, 0), Vector3(2.4, 1.0, 9.4))
	b.solid_box(Vector3(0, mid, 0), Vector3(1.75, 1.75, 9.4))
	b.solid_box(Vector3(0, mid, 0), Vector3(1.0, 2.42, 9.4))
	b.drum(Vector3(0, mid + 1.1, 0), 0.62, 0.6, tint, 18)
	b.turned([Vector2(0.62, 0), Vector2(0.45, 0.12), Vector2(0, 0.16)] as Array[Vector2], 18, [tint], Vector3(0, mid + 1.7, 0))
	b.use(Tier.DETAIL)
	b.turned([Vector2(0.28, 0.1), Vector2(0.28, 0.2), Vector2(0, 0.22)] as Array[Vector2], 12, [IRON], Vector3(0, mid + 1.72, 0))
	for z: float in [-3.6, -1.6, 1.6, 3.6]:
		b.turned([Vector2(1.215, -0.05), Vector2(1.25, -0.05), Vector2(1.25, 0.05), Vector2(1.215, 0.05)] as Array[Vector2], 24, [IRON], Vector3(0, mid, z), turn)
		b.box(Vector3(0, DECK + 0.14, z), Vector3(1.8, 0.28, 0.4), BLACK)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 1.38, DECK + 0.03, 0), Vector3(0.36, 0.05, 10.9), P.STEEL_DARK)
		for k in 7:
			b.box(Vector3(side * 1.5, DECK + 0.5, -5.1 + k * 1.7), Vector3(0.04, 0.95, 0.04), IRON)
		b.box(Vector3(side * 1.5, DECK + 0.97, 0), Vector3(0.045, 0.045, 10.24), IRON)
		# Up to the dome.
		for k in 5:
			b.box(Vector3(side * (1.32 - 0.06 * maxf(k - 2, 0)), DECK + 0.5 + k * 0.38, 0), Vector3(0.05, 0.04, 0.46), IRON)
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(side * 1.34, DECK, way * 0.23), Vector3(side * 1.3, DECK + 1.5, way * 0.23), 0.04, 0.04, IRON)
			b.bar(Vector3(side * 1.3, DECK + 1.5, way * 0.23), Vector3(side * 0.6, mid + 1.35, way * 0.23), 0.04, 0.04, IRON)
		_marks(b, side, Vector3(1.235, mid + 0.18, side * 2.6), "KBOX", number, P.CHARCOAL)
	b.pipe(Vector3(0, DECK - 0.3, 0), Vector3(0, 0.4, 0), 0.12, IRON, 10)
	b.clad(was)
	b.use(Tier.SHELL)


## A flat car with stakes along its sides and sawn lumber chained down on it.
static func flat_car(b: PoiBuilder, number := "2260") -> void:
	_bed(b, 12.0, P.RUST.darkened(0.25), 4.2, true)
	b.use(Tier.SHELL)
	var top := DECK + 0.04
	for stack: Array in [[-3.0, 5], [2.4, 3]]:
		var z: float = stack[0]
		var rows: int = stack[1]
		for side: float in [-1.0, 1.0]:
			for row in rows:
				if row == rows - 1 and side > 0.0:
					continue
				for k in 4:
					b.box(Vector3(side * 0.62 + (k - 1.5) * 0.27, top + 0.2 + row * 0.24, z + 0.04 * sin(k * 3.0 + row)), Vector3(0.255, 0.2, 4.6), P.TIMBER_LIGHT.lightened(0.12).darkened(0.05 * ((k + row) % 3)))
			var tall := (rows - (1 if side > 0.0 else 0)) * 0.24 + 0.1
			b.solid_box(Vector3(side * 0.62, top + tall * 0.5, z), Vector3(1.1, tall, 4.6))
	b.use(Tier.DETAIL)
	for stack: Array in [[-3.0, 5], [2.4, 3]]:
		for off: float in [-1.6, 0.0, 1.6]:
			b.box(Vector3(0, top + 0.05, stack[0] + off), Vector3(2.5, 0.1, 0.12), P.TIMBER_DARK)
			if off != 0.0:
				# A chain over the load, down to the sill on both sides.
				var high: float = top + 0.12 + stack[1] * 0.24
				b.bar(Vector3(-1.45, DECK, stack[0] + off), Vector3(-1.2, high, stack[0] + off), 0.03, 0.05, IRON)
				b.bar(Vector3(-1.2, high, stack[0] + off), Vector3(0.05, high, stack[0] + off), 0.05, 0.03, IRON)
				b.bar(Vector3(0.05, high, stack[0] + off), Vector3(1.2, high - 0.24, stack[0] + off), 0.05, 0.03, IRON)
				b.bar(Vector3(1.2, high - 0.24, stack[0] + off), Vector3(1.45, DECK, stack[0] + off), 0.03, 0.05, IRON)
	for side: float in [-1.0, 1.0]:
		for k in 8:
			b.box(Vector3(side * 1.4, DECK + 0.42, -5.25 + k * 1.5), Vector3(0.09, 0.9, 0.12), P.TIMBER_DARK)
			b.box(Vector3(side * 1.47, DECK - 0.1, -5.25 + k * 1.5), Vector3(0.05, 0.2, 0.2), IRON)
		_marks(b, side, Vector3(1.48, DECK - 0.0, 0), "", "KBN " + number)
	_brake_wheel(b, Vector3(0.9, DECK + 0.8, 5.9), 1.0)
	b.use(Tier.SHELL)


## The crew's car: a porch with steps at each end, a room with bunks, a desk and a stove, and a
## cupola to look over the train from. Its doors stand open.
static func caboose(b: PoiBuilder, tint := P.RED) -> void:
	var tall := 2.45
	var top := DECK + tall
	var room := 3.3  # Half the length of the room; porches lie beyond it.
	_bed(b, 9.6, BLACK, 3.0, true)
	b.use(Tier.SHELL)
	var was := b.clad(Surface.Kind.PLAIN)
	var trim := P.CREAM
	for side: float in [-1.0, 1.0]:
		# A window on each side of the middle, open to the wind.
		for part: Array in [[-room, -2.2], [-1.3, 1.3], [2.2, room]]:
			b.block(Vector3(side * 1.36, DECK + tall * 0.5, (part[0] + part[1]) * 0.5), Vector3(0.1, tall, part[1] - part[0]), tint)
		for z: float in [-1.75, 1.75]:
			b.block(Vector3(side * 1.36, DECK + 0.5, z), Vector3(0.1, 1.0, 0.9), tint)
			b.block(Vector3(side * 1.36, top - 0.275, z), Vector3(0.1, 0.55, 0.9), tint)
	for way: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			b.block(Vector3(side * 0.92, DECK + tall * 0.5, way * room), Vector3(0.94, tall, 0.1), tint)
		b.block(Vector3(0, top - 0.12, way * room), Vector3(0.9, 0.24, 0.1), tint)
	b.hull([Vector3(-1.6, top, -4.9), Vector3(1.6, top, -4.9), Vector3(1.6, top, 4.9), Vector3(-1.6, top, 4.9), Vector3(-0.7, top + 0.26, -4.8), Vector3(0.7, top + 0.26, -4.8), Vector3(0.7, top + 0.26, 4.8), Vector3(-0.7, top + 0.26, 4.8)] as Array[Vector3], P.SLATE_LIGHT)
	# The cupola.
	b.block(Vector3(0, top + 0.42, 0), Vector3(2.0, 0.5, 2.2), tint)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(x * 0.94, top + 0.9, z * 1.04), Vector3(0.12, 0.5, 0.12), tint)
	b.box(Vector3(0, top + 0.9, 0), Vector3(1.84, 0.46, 2.04), P.PANE.darkened(0.25))
	b.block(Vector3(0, top + 1.2, 0), Vector3(2.3, 0.12, 2.5), P.SLATE_LIGHT)
	b.solid_box(Vector3(0, top + 0.9, 0), Vector3(2.0, 0.5, 2.2))
	b.pipe(Vector3(0.95, top - 0.4, -2.75), Vector3(0.95, top + 0.95, -2.75), 0.09, P.CHARCOAL, 10)
	b.use(Tier.DETAIL)
	b.turned([Vector2(0.17, 0), Vector2(0.02, 0.14), Vector2(0, 0.14)] as Array[Vector2], 10, [P.CHARCOAL], Vector3(0.95, top + 1.0, -2.75))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 1.43, DECK + 0.08, 0), Vector3(0.05, 0.12, room * 2.0), trim)
		b.box(Vector3(side * 1.43, top - 0.06, 0), Vector3(0.05, 0.1, room * 2.0), trim)
		for z: float in [-1.75, 1.75]:
			for y: float in [DECK + 1.0, top - 0.55]:
				b.box(Vector3(side * 1.38, y, z), Vector3(0.2, 0.07, 1.04), trim)
			for way: float in [-0.48, 0.48]:
				b.box(Vector3(side * 1.38, DECK + 1.45, z + way), Vector3(0.18, 0.92, 0.07), trim)
		_marks(b, side, Vector3(1.43, DECK + 1.5, 0), "KBN", "CREW 9", trim)
	for way: float in [-1.0, 1.0]:
		var end := way * 4.72
		for side: float in [-1.0, 1.0]:
			# Rails at the end with a gap in the middle, posts up to the roof, and steps down.
			b.box(Vector3(side * 1.36, DECK + tall * 0.5, end), Vector3(0.07, tall, 0.07), P.MUSTARD)
			b.box(Vector3(side * 0.45, DECK + 0.5, end), Vector3(0.05, 1.0, 0.05), P.MUSTARD)
			for y: float in [0.5, 1.0]:
				b.box(Vector3(side * 0.9, DECK + y, end), Vector3(0.94, 0.05, 0.05), P.MUSTARD)
			b.solid_box(Vector3(side * 0.9, DECK + 0.5, end), Vector3(0.94, 1.0, 0.08))
			b.box(Vector3(side * 0.5, DECK + 1.02, way * (room + 0.06)), Vector3(0.07, 2.05, 0.05), trim)
			# The door, hooked back against the wall.
		b.box(Vector3(-0.92, DECK + 1.0, way * (room + 0.09)), Vector3(0.84, 1.98, 0.05), P.GREEN)
		b.box(Vector3(-0.92, DECK + 1.45, way * (room + 0.12)), Vector3(0.5, 0.6, 0.02), P.PANE.darkened(0.2))
	_brake_wheel(b, Vector3(0.92, DECK + 1.15, 4.76), 1.0)
	# Steps up to both porches, from the side that people come from.
	b.use(Tier.SHELL)
	for way: float in [-1.0, 1.0]:
		_steps(b, 1.47, way * 4.05, 1.0, IRON)
	_caboose_room(b, room, top)
	b.clad(was)
	b.use(Tier.SHELL)


static func _caboose_room(b: PoiBuilder, room: float, top: float) -> void:
	b.use(Tier.DETAIL)
	b.shaded(false)
	b.box(Vector3(0, top - 0.02, 0), Vector3(2.7, 0.03, room * 2.0), P.CREAM)
	# Its walls are boarded inside, round the windows and the doors.
	var board := P.CREAM.darkened(0.12)
	for side: float in [-1.0, 1.0]:
		for part: Array in [[-room, -2.2], [-1.3, 1.3], [2.2, room]]:
			b.box(Vector3(side * 1.3, (DECK + top) * 0.5, (part[0] + part[1]) * 0.5), Vector3(0.02, top - DECK, part[1] - part[0]), board)
		for z: float in [-1.75, 1.75]:
			b.box(Vector3(side * 1.3, DECK + 0.5, z), Vector3(0.02, 1.0, 0.9), board)
			b.box(Vector3(side * 1.3, top - 0.275, z), Vector3(0.02, 0.55, 0.9), board)
		b.box(Vector3(side * 1.28, DECK + 0.93, 0), Vector3(0.03, 0.08, room * 2.0 - 0.1), P.GREEN)
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(side * 0.88, (DECK + top) * 0.5, way * (room - 0.06)), Vector3(0.86, top - DECK, 0.02), board)
	# Two long seats with cushions, under the windows on one side.
	for z: float in [-1.9, 1.5]:
		b.box(Vector3(-0.98, DECK + 0.24, z), Vector3(0.66, 0.4, 1.9), P.TIMBER)
		b.box(Vector3(-0.98, DECK + 0.49, z), Vector3(0.64, 0.11, 1.86), P.GREEN)
		b.solid_box(Vector3(-0.98, DECK + 0.28, z), Vector3(0.66, 0.54, 1.9))
	Insides._puffed(b, Vector3(-0.98, DECK + 0.545, -2.6), Vector3(0.5, 0.13, 0.34), P.CREAM)
	b.box(Vector3(-0.98, DECK + 0.57, 1.75), Vector3(0.67, 0.05, 1.1), P.MUSTARD)
	# The conductor's desk with a map and a mug, and a stool.
	b.box(Vector3(0.98, DECK + 0.76, 1.7), Vector3(0.62, 0.05, 1.2), P.TIMBER_LIGHT)
	for x: float in [0.72, 1.24]:
		for z: float in [1.16, 2.24]:
			b.box(Vector3(x, DECK + 0.38, z), Vector3(0.06, 0.72, 0.06), P.TIMBER_DARK)
	b.solid_box(Vector3(0.98, DECK + 0.4, 1.7), Vector3(0.62, 0.78, 1.2))
	b.box(Vector3(0.96, DECK + 0.79, 1.6), Vector3(0.42, 0.008, 0.6), P.WHITE)
	b.box(Vector3(0.94, DECK + 0.796, 1.56), Vector3(0.03, 0.006, 0.5), P.RED, Basis(Vector3.UP, 0.5))
	b.turned([Vector2(0.04, 0), Vector2(0.045, 0.1), Vector2(0, 0.09)] as Array[Vector2], 10, [P.SKY], Vector3(1.1, DECK + 0.785, 2.1))
	b.turned([Vector2(0.17, 0), Vector2(0.05, 0.04), Vector2(0.05, 0.42), Vector2(0.18, 0.44), Vector2(0.18, 0.49), Vector2(0, 0.49)] as Array[Vector2], 12, [P.CHARCOAL, P.CHARCOAL, P.CHARCOAL, P.BRICK], Vector3(0.4, DECK, 1.7))
	# A pot-bellied stove, cold, in its tray.
	b.box(Vector3(0.95, DECK + 0.05, -2.75), Vector3(0.66, 0.05, 0.66), P.STEEL_DARK)
	b.turned([Vector2(0.2, 0.08), Vector2(0.16, 0.2), Vector2(0.25, 0.42), Vector2(0.23, 0.68), Vector2(0.12, 0.84), Vector2(0.09, 0.84), Vector2(0.09, 2.2)] as Array[Vector2], 14, [P.CHARCOAL], Vector3(0.95, DECK, -2.75))
	b.box(Vector3(0.95, DECK + 0.44, -2.5), Vector3(0.2, 0.18, 0.04), IRON)
	b.solid_box(Vector3(0.95, DECK + 0.45, -2.75), Vector3(0.5, 0.9, 0.5))
	# Lanterns on hooks, a coat and a signal flag.
	for z: float in [-0.7, 0.7]:
		b.turned([Vector2(0.075, 0), Vector2(0.08, 0.05), Vector2(0.05, 0.07), Vector2(0.062, 0.13), Vector2(0.045, 0.2), Vector2(0.06, 0.2), Vector2(0, 0.27)] as Array[Vector2], 10, [P.RED, P.RED, P.CREAM, P.CREAM, P.RED, P.RED], Vector3(1.2, DECK + 1.6, z))
		b.box(Vector3(1.25, DECK + 1.9, z), Vector3(0.12, 0.03, 0.03), IRON)
	b.box(Vector3(1.24, DECK + 1.3, 0), Vector3(0.12, 0.85, 0.42), P.NAVY)
	b.box(Vector3(1.24, DECK + 1.76, 0), Vector3(0.1, 0.1, 0.2), P.NAVY)
	b.shaded(true)
