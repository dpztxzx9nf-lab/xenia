class_name PoiKitMine
extends RefCounted
## Cinder Ridge, the copper mine under the western mountains. Mining towns are laid out by the
## ore: the pit and the shaft lie where it was found, the mill stands between them and the road,
## and the workers got the row of equal houses that was left over. The powder stands far from all.
##
## Two ways lead under the ridge and meet in a chamber. The pit is dug by mine_pit.gd.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Parts := preload("res://scripts/world_gen/poi/poi_parts.gd")
const City := preload("res://scripts/world_gen/poi/poi_kit_city.gd")
const Suburb := preload("res://scripts/world_gen/poi/poi_kit_suburb.gd")
const Props := preload("res://scripts/world_gen/poi/poi_props.gd")

const FLOOR := 0.16
## [x, z, yaw, wide, deep, tall, walls, roof, title]. Fronts are on the street.
const SHEDS: Array[Array] = [
	[-28.0, 18.0, 90.0, 20.0, 15.0, 6.0, P.RUST, P.STEEL_DARK, "MACHINE SHOP"],
	[-23.0, 50.0, 90.0, 14.0, 10.0, 3.6, P.CREAM, P.SLATE, "MINE OFFICE"],
	[-23.0, 78.0, 90.0, 18.0, 10.0, 3.8, P.BRICK, P.STEEL_DARK, "CHANGE HOUSE"],
]
## [x, z, yaw, title, walls, trim, doors, plan].
const STORES: Array[Array] = [
	[18.6, 74.0, -90.0, "COMPANY STORE", P.WHITE, P.GREEN, P.GREEN, &"city_grocer"],
	[18.6, 91.0, -90.0, "CANTEEN", P.MUSTARD, P.CREAM, P.RED, &""],
]
## The company row: x, z and yaw of eight houses that differ in nothing but their paint.
const SHACKS: Array[Vector3] = [
	Vector3(-30, 119, 0), Vector3(-52, 119, 0), Vector3(-74, 119, 0), Vector3(-96, 119, 0),
	Vector3(-30, 149, 180), Vector3(-52, 149, 180), Vector3(-74, 149, 180), Vector3(-96, 149, 180),
]
const LANE := 134.0
const MILL := Vector3(84, 116, 0)
const SHAFT := Vector3(4, -142, 180)
const MAGAZINE := Vector3(-158, 6, 90)
const HEAPS: Array[Vector3] = [Vector3(-120, 60, 26), Vector3(-152, 78, 21), Vector3(-134, 30, 15), Vector3(-164, 48, 14)]  # x, z and radius.

const STRATA: Array[Color] = [Color("b0794c"), Color("94593c"), Color("c39a63"), Color("7d6254"), Color("a56a45")]
const BENCH := Color("b38f68")
const ROCK := Color("77716c")
const TURF := Color("64973f")
const DARK := Color("665b54")
const DIRT := Color("9c8160")
const ORE := Color("6b9484")
const POOL := Color("4d7f84")

## The ridge: columns of rock six metres square, from the corner of the pad.
const CELL := 6.0
const RIDGE := Rect2i(-30, -22, 22, 18)
const CEILING := 4.4
## The cells that are tunnel, in the ridge's own columns and rows.
const DRIFTS: Array[Rect2i] = [Rect2i(12, 9, 10, 1), Rect2i(9, 8, 3, 3), Rect2i(10, 11, 1, 7), Rect2i(10, 3, 1, 5), Rect2i(3, 9, 6, 1), Rect2i(3, 6, 1, 3)]


static func cinder_ridge(b: PoiBuilder) -> void:
	_ground(b)
	b.group(&"Pit")
	_pit(b)
	_pit_gear(b)
	b.group(&"Ridge")
	_ridge(b)
	b.group(&"Tunnels")
	_tunnels(b)
	for i in SHEDS.size():
		var row := SHEDS[i]
		b.group(StringName("Shed%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		_shed(b, i, row)
		b.pop()
	for i in STORES.size():
		var row := STORES[i]
		b.group(StringName("Store%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		b.plinth(Rect2(-7.6, -8.2, 15.2, 16.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
		City.store(b, 14.8, 16.0, 1, row[3], row[4], row[5], row[6])
		b.pop()
	for i in SHACKS.size():
		b.group(StringName("Shack%d" % (i + 1)))
		b.push(SHACKS[i].x, FLOOR, SHACKS[i].y, SHACKS[i].z)
		_shack(b, [P.SKY, P.CREAM, P.SAGE, P.MUSTARD, P.WHITE, P.RED, P.CREAM, P.SKY][i], i)
		b.pop()
	b.group(&"Mill")
	b.push(MILL.x, FLOOR, MILL.y, MILL.z)
	_mill(b)
	b.pop()
	b.group(&"Shaft")
	b.push(SHAFT.x, 0, SHAFT.y, SHAFT.z)
	_shaft(b)
	b.pop()
	b.group(&"Magazine")
	b.push(MAGAZINE.x, FLOOR, MAGAZINE.y, MAGAZINE.z)
	_magazine(b)
	b.pop()
	b.group(&"Heaps")
	for heap in HEAPS:
		_heap(b, heap)


# Between them

static func _ground(b: PoiBuilder) -> void:
	b.group(&"Ground")
	# The yard, the way into the pit, the lanes to the shaft, the tunnel, the row, the mill and the powder.
	b.path([Vector2(0, 40), Vector2(0, -44)], 15.0, DIRT, 0.1)
	b.path([Vector2(7.5, -34), Vector2(23, -34)], 15.0, DIRT, 0.11)
	b.path([Vector2(0, -44), Vector2(-2, -84), Vector2(4, -124)], 8.0, DIRT, 0.055)
	b.path([Vector2(-3, -75), Vector2(-46, -75)], 6.0, DIRT, 0.065)
	b.path([Vector2(-4, LANE), Vector2(-112, LANE)], 7.0, DIRT, 0.06)
	b.path([Vector2(4, 134), Vector2(62, 134), Vector2(78, 138)], 9.0, DIRT, 0.065)
	b.path([Vector2(-6, -12), Vector2(-60, -14), Vector2(-110, -4), Vector2(-146, 6)], 5.0, DIRT, 0.055)
	b.path([Vector2(-117, -24), Vector2(-117, -8)], 6.0, DIRT, 0.06)
	b.path([Vector2(-80, -10), Vector2(-98, 30), Vector2(-102, 44)], 5.0, DIRT, 0.06)
	var was := b.use(Tier.DETAIL)
	for z: float in [-20, 32, 62, 104, 150]:
		Parts.streetlamp(b, -9.4, z, 90)
	for z: float in [60, 120]:
		Parts.streetlamp(b, 9.4, z, -90)
	for x: float in [-41, -85]:
		Parts.streetlamp(b, x, LANE - 5.0, 0)
	b.use(was)
	Parts.water_tower(b, -30, -44, 13.0, 4.0, "CINDER RIDGE", P.CREAM, P.RUST, 60)
	# Rails from the tunnel to the bins by the shaft.
	Props.mine_track(b, Vector3(-120, 0.06, -75), Vector3(-20, 0.06, -75))
	Props.mine_track(b, Vector3(-20, 0.06, -75), Vector3(-12, 0.06, -78))
	Props.ore_cart(b, -28.0, -75.0, 90.0, 0.06)
	Props.ore_cart(b, -30.4, -75.0, 90.0, 0.06)
	Props.ore_cart(b, -68.0, -75.0, 90.0, 0.06, false)
	Props.ore_pile(b, -10.0, -82.0, 0.0, NAN, 6.0, ORE)
	Props.ore_pile(b, 14.0, 24.0, 0.0, NAN, 4.0)
	_dump_truck(b, 12.4, 0, 6.0, 195.0)
	for spot: Vector2 in [Vector2(-60, 8), Vector2(-66, 40), Vector2(-48, 66), Vector2(-60, 94), Vector2(-112, 110), Vector2(-118, 160), Vector2(-20, 172), Vector2(24, 158), Vector2(40, 176), Vector2(150, 120), Vector2(136, 148), Vector2(118, 164), Vector2(48, -150), Vector2(66, -168), Vector2(32, -176), Vector2(-37, -173), Vector2(-24, -112), Vector2(-170, 124), Vector2(-150, 146), Vector2(-186, 20), Vector2(-182, -22), Vector2(174, 72), Vector2(46, 74)]:
		b.grown(&"pine", int(absf(spot.x)) % 2, Vector3(spot.x, 0, spot.y), spot.y, 1.0 + 0.3 * absf(sin(spot.x)))
		b.solid_box(Vector3(spot.x, 1.5, spot.y), Vector3(0.5, 3.0, 0.5))


# The pit

static func _pit(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	# Some of these layers are as brown as timber, and would be taken for boards.
	var guess := b.clad(Surface.Kind.PLAIN)
	for ring in MinePit.RINGS.size() - 1:
		for side in MinePit.SIDES:
			var a := MinePit.spot(ring, side)
			var c := MinePit.spot(ring, side + 1)
			var d := MinePit.spot(ring + 1, side + 1)
			var e := MinePit.spot(ring + 1, side)
			var fall := maxf(a.y - e.y, c.y - d.y)
			var under := (a + c + d + e) * 0.25 + Vector3.DOWN * 40.0
			if fall > 1.2:
				# The face of a bench shows what it was cut through.
				var bands := 4
				for k in bands:
					var tint := STRATA[(k + (ring >> 1) * 2) % STRATA.size()]
					tint = tint.lightened(0.05 * ((side * 7 + k * 3) % 3))
					b.face([a.lerp(e, float(k) / bands), c.lerp(d, float(k) / bands), c.lerp(d, float(k + 1) / bands), a.lerp(e, float(k + 1) / bands)], under, tint)
			else:
				var tint := BENCH.darkened(0.04 * ((side * 5 + ring) % 3)) if ring else DIRT
				# Level rock lies a finger over the soil, which it meets at the outer edge.
				var over := Vector3.UP * 0.045
				var out := over if ring else Vector3.UP * 0.01
				var was := b.clad(Surface.Kind.EARTH)
				b.face([a + out, c + out, d + over], under, tint)
				b.face([a + out, d + over, e + over], under, tint)
				b.clad(was)
			var low := Vector3.DOWN * 1.6
			b.tread = &"" if fall > 1.2 else &"dirt"
			b.solid_points(PackedVector3Array([a, c, d, e, a + low, c + low, d + low, e + low]))
			b.tread = &""
	# Rubble at the foot of the faces, and a berm of it along the outer edge of the way down.
	b.use(Tier.DETAIL)
	for ring: int in [3, 5, 7]:
		for side in MinePit.SIDES:
			var a := MinePit.spot(ring, side)
			if side % 3 == 0:
				var away := Vector3(cos(TAU * side / 36.0), 0, sin(TAU * side / 36.0))
				var foot := MinePit.spot(ring - 1, side) - away * 1.4
				foot.y = b.ground(foot.x, foot.z)
				if ring < 7 or side % 2:
					b.boulder(foot, Vector3(1.0, 0.6, 0.9) * (0.8 + 0.5 * absf(sin(side * 3.0))), STRATA[side % 5], STRATA[side % 5].lightened(0.15), side + ring, 0)
			if side % 2 == 0:
				b.boulder(a + Vector3(0, 0.1, 0), Vector3(0.8, 0.45, 0.8), STRATA[(side + ring) % 5], BENCH.lightened(0.1), side * 3 + ring, 0)
	b.clad(guess)


static func _pit_gear(b: PoiBuilder) -> void:
	var low := MinePit.FLOOR
	var mid := MinePit.MIDDLE
	# Rain gathered at the lowest spot, green with copper.
	b.use(Tier.DETAIL)
	var round: Array[Vector3] = []
	for k in 26:
		var out := 7.5 + 0.9 * sin(k * 0.97) + 0.7 * sin(k * 1.7)
		round.append(Vector3(mid.x + 9.0 + cos(TAU * k / 26.0) * out * 1.3, low + 0.05, mid.y + 9.0 + sin(TAU * k / 26.0) * out))
	var plain := b.clad(Surface.Kind.PLAIN)
	b.face(round, Vector3(mid.x, low - 9.0, mid.y), POOL)
	b.clad(plain)
	_digger(b, mid.x - 9.0, low, mid.y - 9.0, 215.0)
	_dump_truck(b, mid.x - 13.0, low, mid.y + 6.0, 330.0)
	Props.ore_pile(b, mid.x - 17.0, mid.y - 15.0, 0.0, low, 7.0, ORE)
	Props.ore_pile(b, mid.x + 14.0, mid.y - 14.0, 0.0, low, 5.0, ORE)
	_drill(b, mid.x + 53.0, -10.0, mid.y - 5.0, 80.0)
	for k in 5:
		Parts.barrel(b, mid.x + 50.0 + (k % 3) * 0.8, -10.0, mid.y + 4.0 + (k >> 1) * 0.9)


## A rigid dump truck, 4.4 by 8.6 and as tall as a house. Its front looks to +z.
static func _dump_truck(b: PoiBuilder, x: float, y: float, z: float, yaw: float) -> void:
	b.push(x, y, z, yaw)
	b.use(Tier.SHELL)
	for side: float in [-1.0, 1.0]:
		for axle: Array in [[2.7, 0.55], [-2.2, 1.1]]:
			var out: float = side * (2.1 - axle[1] * 0.5)
			var flat: bool = side > 0.0 and float(axle[0]) > 0.0
			b.pipe(Vector3(out - axle[1] * 0.5, 0.55 if flat else 1.2, axle[0]), Vector3(out + axle[1] * 0.5, 0.55 if flat else 1.2, axle[0]), 0.55 if flat else 1.2, P.RUBBER, 16)
			b.pipe(Vector3(side * 2.0, 0.55 if flat else 1.2, axle[0]), Vector3(side * 2.14, 0.55 if flat else 1.2, axle[0]), 0.42 if flat else 0.62, P.RUST, 12)
			b.solid_box(Vector3(out, 0.7 if flat else 1.0, axle[0]), Vector3(axle[1], 1.4 if flat else 2.4, 2.1))
	b.block(Vector3(0, 1.55, 0.3), Vector3(1.9, 0.8, 7.6), P.CHARCOAL)
	b.block(Vector3(0, 2.55, 3.3), Vector3(3.9, 1.5, 1.9), P.RUST)
	b.box(Vector3(0, 2.4, 4.28), Vector3(2.0, 1.1, 0.08), P.CHARCOAL)
	b.box(Vector3(0, 1.4, 4.2), Vector3(4.2, 0.5, 0.3), P.CHARCOAL)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 1.5, 2.3, 4.28), Vector3(0.5, 0.34, 0.08), P.CHARCOAL)
	b.block(Vector3(-1.05, 4.0, 3.0), Vector3(1.7, 1.5, 1.7), P.RUST)
	b.box(Vector3(-1.05, 4.2, 3.88), Vector3(1.4, 0.8, 0.06), P.CHARCOAL)
	b.box(Vector3(-1.94, 4.2, 3.0), Vector3(0.06, 0.8, 1.2), P.CHARCOAL)
	# The bed, open to the back, with its lip over the cab.
	b.hull(PoiBuilder.corners_of(Rect2(-1.7, -4.0, 3.4, 5.8), 2.2, Rect2(-2.2, -4.5, 4.4, 6.5), 2.7), P.RUST.darkened(0.18))
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 2.14, 3.5, -1.25), Vector3(0.14, 1.7, 6.5), P.RUST.darkened(0.22))
		for k in 4:
			b.box(Vector3(side * 2.24, 3.4, -3.8 + k * 1.7), Vector3(0.12, 1.5, 0.2), P.RUST.darkened(0.3))
	b.block(Vector3(0, 3.5, 1.95), Vector3(4.4, 1.7, 0.14), P.RUST.darkened(0.22))
	b.block(Vector3(0, 4.9, 2.9), Vector3(4.4, 0.14, 2.2), P.RUST.darkened(0.22))
	b.bar(Vector3(0, 4.3, 1.95), Vector3(0, 4.9, 1.95), 4.4, 0.14, P.RUST.darkened(0.22))
	b.use(Tier.DETAIL)
	for k in 9:
		b.boulder(Vector3(-1.3 + (k % 3) * 1.3, 3.0, -3.4 + (k / 3) * 1.7), Vector3(0.8, 0.6, 0.8), ORE, ORE.lightened(0.2), k * 5, 0)
	b.solid_box(Vector3(0, 3.0, -1.6), Vector3(3.8, 0.7, 5.0))
	b.hang(&"crate", Vector3(0.4, 2.55, -2.2), 12.0, [[Vector3(0, 0.51, 0), Vector3(1.0, 1.02, 1.0)]])
	# The ladder to the cab.
	for k in 6:
		b.box(Vector3(1.4, 0.55 + k * 0.42, 4.36), Vector3(0.7, 0.06, 0.12), P.STEEL)
	b.pop()


## A crawler shovel with its arm out over +z.
static func _digger(b: PoiBuilder, x: float, y: float, z: float, yaw: float) -> void:
	var paint := P.ORANGE
	b.push(x, y, z, yaw)
	b.use(Tier.SHELL)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 1.5, 0.6, 0), Vector3(0.8, 0.8, 5.0), P.CHARCOAL)
		for way: float in [-1.0, 1.0]:
			b.pipe(Vector3(side * 1.1, 0.6, way * 2.5), Vector3(side * 1.9, 0.6, way * 2.5), 0.6, P.CHARCOAL, 14)
		b.box(Vector3(side * 1.92, 0.6, 0), Vector3(0.06, 0.4, 4.4), P.STEEL_DARK)
	b.drum(Vector3(0, 0.9, 0), 1.1, 0.5, P.CHARCOAL, 14)
	b.block(Vector3(0, 2.2, -1.1), Vector3(3.2, 1.7, 4.2), paint)
	b.block(Vector3(0, 2.0, -3.4), Vector3(3.2, 1.3, 0.7), P.CHARCOAL)
	b.block(Vector3(-1.0, 3.0, 1.2), Vector3(1.2, 2.2, 1.7), paint)
	b.box(Vector3(-1.0, 3.3, 2.08), Vector3(1.0, 1.3, 0.06), P.PANE)
	b.box(Vector3(-1.62, 3.3, 1.2), Vector3(0.06, 1.2, 1.3), P.PANE)
	b.bar(Vector3(0.3, 2.0, 0.8), Vector3(0.3, 5.8, 4.4), 0.6, 0.8, paint, true)
	b.bar(Vector3(0.3, 5.8, 4.2), Vector3(0.3, 4.2, 7.6), 0.5, 0.7, paint, true)
	b.bar(Vector3(0.3, 4.4, 7.4), Vector3(0.3, 1.6, 6.8), 0.45, 0.5, paint, true)
	b.bar(Vector3(0.3, 3.0, 1.9), Vector3(0.3, 5.0, 3.0), 0.22, 0.22, P.STEEL)
	b.hull(PoiBuilder.corners_of(Rect2(-0.6, 5.7, 1.8, 1.0), 0.2, Rect2(-0.7, 5.5, 2.0, 1.7), 1.7), P.STEEL_DARK)
	for k in 4:
		b.bar(Vector3(-0.45 + k * 0.5, 0.45, 5.75), Vector3(-0.45 + k * 0.5, 0.0, 5.4), 0.16, 0.16, P.STEEL)
	b.pop()


## The rig that bored the holes for the powder.
static func _drill(b: PoiBuilder, x: float, y: float, z: float, yaw: float) -> void:
	b.push(x, y, z, yaw)
	b.use(Tier.SHELL)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 1.1, 0.5, 0), Vector3(0.6, 0.8, 4.0), P.CHARCOAL)
	b.block(Vector3(0, 1.7, -0.6), Vector3(2.4, 1.6, 3.4), P.TEAL)
	b.block(Vector3(0, 1.1, 1.9), Vector3(1.6, 0.4, 1.8), P.STEEL_DARK)
	for side: float in [-0.4, 0.4]:
		b.bar(Vector3(side, 0.3, 2.6), Vector3(side, 9.0, 2.6), 0.16, 0.16, P.RED)
	for k in 9:
		b.box(Vector3(0, 0.8 + k * 1.0, 2.6), Vector3(0.8, 0.1, 0.12), P.RED)
	b.solid_box(Vector3(0, 4.6, 2.6), Vector3(1.0, 8.8, 0.3))
	b.pipe(Vector3(0, 0.0, 2.85), Vector3(0, 8.4, 2.85), 0.1, P.STEEL, 8)
	b.pop()


# The ridge and what runs under it

## Whether this column of the ridge is hollow.
static func hollow(i: int, j: int) -> bool:
	for drift in DRIFTS:
		if drift.has_point(Vector2i(i, j)):
			return true
	return false


## Whether this spot, from the middle of the pad, is under the ridge in one of its tunnels.
static func in_tunnel(x: float, z: float) -> bool:
	return hollow(floori(x / CELL) - RIDGE.position.x, floori(z / CELL) - RIDGE.position.y)


## How high the rock stands at a corner of the ridge: nothing along its edge, except where it was
## cut away to go in.
static func crest(i: int, j: int) -> float:
	var wide := RIDGE.size.x
	var deep := RIDGE.size.y
	var dice := fposmod(sin(i * 12.99 + j * 78.23) * 43758.5, 1.0)
	var edge := float(mini(mini(i, wide - i), mini(j, deep - j)))
	edge -= 1.3 + 1.3 * sin(i * 0.9 + 2.0) * cos(j * 0.8 + i * 0.3)
	var tall := 25.0 * smoothstep(0.0, 5.6, edge + dice * 0.8 - 0.4) * (0.72 + 0.28 * sin(i * 0.7 + 1.0) * cos(j * 0.55)) + dice * 2.6
	if edge <= 0.15:
		tall = 0.0
	# Over the two ways in, and over everything hollow, there is always enough of it.
	if absf(j - 9.5) < 1.6 and i > wide - 5:
		tall = maxf(tall, 8.0 + dice * 1.6)
	if absf(i - 10.5) < 1.6 and j > deep - 5:
		tall = maxf(tall, 8.0 + dice * 1.6)
	for x in range(i - 1, i + 1):
		for z in range(j - 1, j + 1):
			if hollow(x, z):
				tall = maxf(tall, 7.4 + dice * 1.4)
	return tall


static func _corner(i: int, j: int) -> Vector3:
	return Vector3((RIDGE.position.x + i) * CELL, crest(i, j), (RIDGE.position.y + j) * CELL)


static func _ridge(b: PoiBuilder) -> void:
	b.use(Tier.SKYLINE)
	var plain := b.clad(Surface.Kind.PLAIN)
	for j in RIDGE.size.y:
		for i in RIDGE.size.x:
			var top: Array[Vector3] = [_corner(i, j), _corner(i + 1, j), _corner(i + 1, j + 1), _corner(i, j + 1)]
			if maxf(maxf(top[0].y, top[1].y), maxf(top[2].y, top[3].y)) < 0.05:
				continue
			var under := (top[0] + top[2]) * 0.5 + Vector3.DOWN * 60.0
			for part: Array in [[0, 1, 2], [0, 2, 3]]:
				var one: Array[Vector3] = [top[part[0]], top[part[1]], top[part[2]]]
				var flat := absf((one[1] - one[0]).cross(one[2] - one[0]).normalized().y)
				var shade: float = 0.06 * ((i * 5 + j * 3 + part[1]) % 4)
				b.clad(Surface.Kind.LAWN if flat > 0.86 else Surface.Kind.PLAIN)
				b.face(one, under, TURF.darkened(shade) if flat > 0.86 else ROCK.darkened(shade) if (i + j) % 3 else STRATA[3].darkened(shade))
			var foot := CEILING if hollow(i, j) else -3.0
			var points := PackedVector3Array(top)
			for spot in top:
				points.append(Vector3(spot.x, foot, spot.z))
			b.solid_points(points)
	# Where the rock ends upright it needs a face: at the two ways in.
	for j in RIDGE.size.y:
		_cliff(b, _corner(RIDGE.size.x, j), _corner(RIDGE.size.x, j + 1), Vector3.LEFT, hollow(RIDGE.size.x - 1, j))
	for i in RIDGE.size.x:
		_cliff(b, _corner(i, RIDGE.size.y), _corner(i + 1, RIDGE.size.y), Vector3.FORWARD, hollow(i, RIDGE.size.y - 1))
	b.clad(plain)


static func _cliff(b: PoiBuilder, from: Vector3, to: Vector3, inward: Vector3, open: bool) -> void:
	if from.y + to.y < 0.2:
		return
	var low := CEILING if open else -1.0
	b.face([Vector3(from.x, low, from.z), Vector3(to.x, low, to.z), Vector3(to.x, maxf(to.y, low), to.z), Vector3(from.x, maxf(from.y, low), from.z)], (from + to) * 0.5 + inward * 9.0, ROCK.darkened(0.08))


static func _tunnels(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	b.shaded(false)
	var plain := b.clad(Surface.Kind.PLAIN)
	for j in RIDGE.size.y:
		for i in RIDGE.size.x:
			if not hollow(i, j):
				continue
			var x := (RIDGE.position.x + i) * CELL
			var z := (RIDGE.position.y + j) * CELL
			var mid := Vector3(x + 3.0, 2.0, z + 3.0)
			b.face([Vector3(x, 0.04, z), Vector3(x + CELL, 0.04, z), Vector3(x + CELL, 0.04, z + CELL), Vector3(x, 0.04, z + CELL)], mid + Vector3.DOWN * 9.0, DIRT.darkened(0.45))
			for part in 4:
				var at := Vector3(x + (part % 2) * 3.0, 0, z + (part >> 1) * 3.0)
				_patch(b, [at, at + Vector3(3, 0, 0), at + Vector3(3, 0, 3), at + Vector3(0, 0, 3)], mid, true)
			for side: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var inside := Rect2i(Vector2i.ZERO, RIDGE.size).has_point(Vector2i(i, j) + side)
				if not inside or hollow(i + side.x, j + side.y):
					continue
				var out := Vector3(side.x, 0, side.y)
				var along := Vector3(-side.y, 0, side.x)
				var foot := Vector3(mid.x, 0, mid.z) + out * 3.0 - along * 3.0
				for k in 4:
					var from := foot + along * (k % 2) * 3.0 + Vector3.UP * (k >> 1) * CEILING * 0.5
					var up := Vector3.UP * CEILING * 0.5
					_patch(b, [from, from + along * 3.0, from + along * 3.0 + up, from + up], mid, false, -out)
	b.clad(plain)
	# Timber sets, lights on a wire, and what was left lying.
	for k in 9:
		Props.mine_timbers(b, -51.0 - k * 6.0, -75.0, 90.0, 0.0, 4.8, 3.6)
	for k in 6:
		Props.mine_timbers(b, -117.0, -27.0 - k * 6.0, 0.0, 0.0, 4.8, 3.6)
	for z: float in [-93, -99, -105, -111]:
		Props.mine_timbers(b, -117.0, z, 0.0, 0.0, 4.8, 3.6)
	for x: float in [-129, -138, -147, -156]:
		Props.mine_timbers(b, x, -75.0, 90.0, 0.0, 4.8, 3.6)
	for k in 7:
		Props.lamp_string(b, Vector3(-50.0 - k * 9.0, 3.7, -73.2), Vector3(-59.0 - k * 9.0, 3.7, -73.2))
	for k in 3:
		Props.lamp_string(b, Vector3(-115.2, 3.7, -26.0 - k * 12.0), Vector3(-115.2, 3.7, -38.0 - k * 12.0))
	for spot: Vector3 in [Vector3(-58, 3.3, -75), Vector3(-76, 3.3, -75), Vector3(-94, 3.3, -75), Vector3(-117, 3.6, -75), Vector3(-117, 3.3, -40), Vector3(-117, 3.3, -102), Vector3(-144, 3.3, -75)]:
		b.lamp(spot, 12.0, 1.7)
	Props.mine_track(b, Vector3(-117, 0.06, -80), Vector3(-117, 0.06, -112))
	Props.ore_cart(b, -117.0, -104.0, 0.0, 0.06)
	Props.ore_cart(b, -110.4, -75.0, 90.0, 0.06)
	Props.ore_pile(b, -122.6, -80.6, 0.0, 0.0, 3.2, ORE)
	# The face where the work stopped, and the copper in it.
	for k in 7:
		b.boulder(Vector3(-119.4 + k * 0.8, 0.5 + 0.8 * sin(k * 2.0), -113.6), Vector3(0.9, 0.9, 0.7), ORE if k % 2 else ROCK, ORE.lightened(0.25), k * 3, 0)
	for k in 4:
		Parts.barrel(b, -125.0 + (k % 2) * 0.8, 0.04, -70.6 + (k >> 1) * 0.8)
	Parts.crate(b, -109.6, 0.04, -81.4, 12)
	b.shaded(true)
	# A frame of heavy timber round each way in.
	for spot: Vector3 in [Vector3(-47.4, -75, 90), Vector3(-117, -23.4, 0)]:
		b.push(spot.x, 0, spot.y, spot.z)
		b.use(Tier.SHELL)
		for side: float in [-1.0, 1.0]:
			b.block(Vector3(side * 2.85, 2.2, 0.9), Vector3(0.5, 4.8, 1.6), P.TIMBER_DARK)
		b.block(Vector3(0, 4.7, 0.9), Vector3(7.4, 0.7, 1.8), P.TIMBER_DARK)
		b.box(Vector3(0, 5.6, 1.7), Vector3(6.2, 1.0, 0.12), P.MUSTARD)
		b.letter("CINDER RIDGE %d" % (1 if spot.z > 0.0 else 2), Vector3(0, 5.6, 1.78), 0.46, P.CHARCOAL)
		b.pop()


## One rough patch of the rock around a tunnel. Its corners lean in by as much as they please, but
## the same corner always by the same, and where two walls meet by nothing, so that no crack opens.
static func _patch(b: PoiBuilder, corners: Array[Vector3], mid: Vector3, over: bool, inward := Vector3.ZERO) -> void:
	for k in 4:
		var spot := corners[k]
		if over:
			spot.y = CEILING
		var dice := fposmod(sin(spot.x * 3.17 + spot.y * 7.9 + spot.z * 5.33) * 43758.5, 1.0)
		if over:
			# Flat in the middle of each cell, where the lamps hang.
			if absf(fposmod(spot.x, CELL) - 3.0) > 0.1 or absf(fposmod(spot.z, CELL) - 3.0) > 0.1:
				spot.y -= dice * 0.35
		else:
			if spot.y > CEILING - 0.1:
				spot.y = CEILING + 0.1
			if absf(fposmod(spot.x + 0.5, CELL) - 0.5) > 0.4 or absf(fposmod(spot.z + 0.5, CELL) - 0.5) > 0.4:
				spot += inward * dice * 0.42
		corners[k] = spot
	var tint := DARK.lightened(0.05 * (absi(roundi(corners[0].x + corners[0].z + corners[0].y)) % 4))
	b.face([corners[0], corners[1], corners[2]], corners[0] + (corners[0] - mid) * 4.0, tint)
	b.face([corners[0], corners[2], corners[3]], corners[0] + (corners[0] - mid) * 4.0, tint.darkened(0.08))


# Buildings. Fronts face +z and floors are at y = 0.

## The machine shop, the office and the change house: long sheds under tin.
static func _shed(b: PoiBuilder, what: int, row: Array) -> void:
	var wide: float = row[3]
	var deep: float = row[4]
	var tall: float = row[5]
	var half := wide * 0.5
	b.plinth(Rect2(-half - 0.2, -deep * 0.5 - 0.2, wide + 0.4, deep + 0.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	var front: Array = []
	match what:
		0: front = [Parts.gap(-4.4, 6.4, 5.0), Parts.gap(4.4, 6.4, 5.0)]
		1: front = [Parts.doorway(0, 1.6, 2.5, P.GREEN), Parts.clear_window(-4.2, 0.9, 2.4, 1.6), Parts.clear_window(4.2, 0.9, 2.4, 1.6)]
		2: front = [Parts.doorway(-5.0, 1.6, 2.5, P.TEAL), Parts.doorway(5.0, 1.6, 2.5, P.TEAL), Parts.clear_window(0, 2.0, 5.0, 1.0)]
	Suburb._shell(b, wide, deep, tall, row[6], front, [Parts.doorway(half - 3.0, 1.3, 2.3, P.CHARCOAL), Parts.clear_window(-half + 3.0, 1.4, 2.4, 1.2)],
		[Parts.clear_window(0, 1.4, 1.8, 1.2)], [Parts.clear_window(0, 1.4, 1.8, 1.2)], P.WHITE, P.CONCRETE if what == 0 else P.CREAM)
	if what:
		Suburb._lid(b, wide, deep, tall)
	b.push(0, tall, 0)
	Parts.gable(b, wide, deep, 2.6 if what else 3.4, row[7], row[6], P.WHITE, 0.5)
	b.pop()
	b.use(Tier.SHELL)
	b.box(Vector3(0, tall - 0.42, deep * 0.5 + 0.1), Vector3(minf(wide - 3.0, 10.0), 0.72, 0.1), P.CHARCOAL)
	b.letter(row[8], Vector3(0, tall - 0.42, deep * 0.5 + 0.17), 0.46, P.CREAM)
	b.shaded(false)
	match what:
		0:
			# A crane on its beam over the two bays, a pit to work from and the benches.
			b.block(Vector3(0, 5.3, 0), Vector3(wide - 0.8, 0.4, 0.4), P.MUSTARD)
			b.box(Vector3(3.0, 5.0, 0), Vector3(1.0, 0.6, 0.9), P.RED)
			b.bar(Vector3(3.0, 4.8, 0), Vector3(3.0, 3.2, 0), 0.06, 0.06, P.CHARCOAL)
			b.block(Vector3(0, 0.46, -6.6), Vector3(6.4, 0.92, 1.0), P.TIMBER)
			b.block(Vector3(3.0, 0.7, -1.0), Vector3(1.6, 1.4, 1.9), P.STEEL_DARK)
			b.pipe(Vector3(2.0, 1.1, -1.0), Vector3(4.0, 1.1, -1.0), 0.45, P.RUST, 12)
			for k in 3:
				b.pipe(Vector3(-9.2, 1.1 + 0.02 * k, 3.0 - k * 1.3), Vector3(-8.2, 1.1, 3.0 - k * 1.3), 1.1 - k * 0.12, P.RUBBER, 14)
			b.solid_box(Vector3(-8.7, 1.1, 1.8), Vector3(1.0, 2.2, 4.4))
		1:
			Suburb._floor(b, Rect2(-half + 0.3, -deep * 0.5 + 0.3, wide - 0.6, deep - 0.6))
			City._inner(b, Vector2(2.0, -deep * 0.5 + 0.3), Vector2(2.0, deep * 0.5 - 0.3), 0.0, tall - 0.12, P.CREAM, [[6.4, 1.5]], P.GREEN)
			Parts.counter(b, -3.0, -1.2, 4.0, 0.0, P.GREEN)
			b.block(Vector3(4.6, 0.4, -1.6), Vector3(2.2, 0.8, 1.1), P.TIMBER)
			# The map of the workings, on the wall behind the counter.
			b.box(Vector3(-1.0, 1.9, -4.62), Vector3(2.7, 1.5, 0.06), P.WHITE)
			for k in 4:
				b.box(Vector3(-1.0 + 0.2 * k, 2.35 - k * 0.3, -4.58), Vector3(2.2 - k * 0.4, 0.07, 0.04), [P.RUST, P.TEAL, P.MUSTARD, P.RED][k])
		2:
			City._tiles(b, Rect2(-half + 0.3, -deep * 0.5 + 0.3, wide - 0.6, deep - 0.6), 0.0, P.PAVING)
			for x: float in [-3.2, 0.0, 3.2]:
				b.block(Vector3(x, 0.24, 0.6), Vector3(0.5, 0.48, 3.6), P.TIMBER_LIGHT)
			# Clothes were hoisted to the roof to dry, on chains.
			for k in 8:
				var x := -6.4 + k * 1.8
				b.bar(Vector3(x, 3.7, -1.8), Vector3(x, 2.5, -1.8), 0.03, 0.03, P.STEEL_DARK)
				b.box(Vector3(x, 2.15, -1.8), Vector3(0.5, 0.7, 0.16), [P.NAVY, P.MUSTARD, P.CHARCOAL][k % 3])
	b.shaded(true)
	b.lamp(Vector3(0, minf(tall - 0.5, 4.6), 0), 10.0, 0.7)
	b.use(Tier.SHELL)


## A house of the row: 7 by 8, two rooms, a stove pipe and a porch as wide as itself.
static func _shack(b: PoiBuilder, tint: Color, i: int) -> void:
	b.plinth(Rect2(-3.7, -4.2, 7.4, 10.4), 0.0, P.TIMBER_LIGHT, P.STONE, 0.5, 0.45)
	Suburb._shell(b, 7.0, 8.0, 2.9, tint, [Parts.doorway(-1.4, 1.2, 2.2, P.BRICK_DARK), Parts.clear_window(1.6, 0.9, 1.5, 1.3)], [Parts.doorway(1.8, 1.1, 2.2, P.BRICK_DARK)],
		[Parts.clear_window(-2.0, 1.0, 1.3, 1.2)], [Parts.clear_window(2.0, 1.0, 1.3, 1.2)], P.WHITE)
	Suburb._lid(b, 7.0, 8.0, 2.9)
	b.push(0, 2.9, 0, 90)
	Parts.gable(b, 8.0, 7.0, 2.3, P.STEEL_DARK if i % 2 else P.RUST, tint, P.WHITE, 0.4)
	b.pop()
	Parts.porch(b, 0, 4.0, 6.8, 2.0, 2.4, P.STEEL_DARK if i % 2 else P.RUST, P.WHITE)
	b.use(Tier.SHELL)
	b.pipe(Vector3(2.4, 3.2, -2.4), Vector3(2.4, 5.8, -2.4), 0.13, P.CHARCOAL, 8)
	b.shaded(false)
	Suburb._floor(b, Rect2(-3.2, -3.7, 6.4, 7.4))
	City._inner(b, Vector2(-3.2, -0.4), Vector2(3.2, -0.4), 0.0, 2.78, P.CREAM, [[2.2, 1.2]], P.WHITE)
	b.shaded(true)
	b.lamp(Vector3(0, 2.5, 1.6), 6.0, 0.6)
	# What each of them made of the yard behind.
	b.push(0, -FLOOR, 0)
	match i % 4:
		0: Props.clothes_line(b, 0.0, -8.4)
		1: Props.vegetable_rows(b, 0.0, -9.0, 90.0)
		2: Props.rain_barrel(b, -3.0, -5.4)
		3: Props.wheelbarrow(b, 2.4, -7.4, 40.0)
	b.pop()


## The mill. The ore went in at the top and fell from step to step, ground finer on each, so mills
## stand like stairs. One hall, 20 by 38, under three roofs.
static func _mill(b: PoiBuilder) -> void:
	var wide := 20.0
	var tint := P.RUST
	b.use(Tier.SHELL)
	b.plinth(Rect2(-10.2, -19.2, 20.4, 38.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	var lights: Array = []
	for k in 5:
		lights.append(Parts.clear_window(-14.0 + k * 7.0, 1.4, 2.6, 1.8))
	City._walls(b, wide, 38.0, 5.0, tint, [Parts.gap(-3.6, 5.0, 4.4), Parts.clear_window(5.4, 1.4, 3.0, 1.8)], [Parts.doorway(6.0, 1.4, 2.4, P.MUSTARD)], lights, lights, P.STEEL_DARK)
	b.use(Tier.SKYLINE)
	var iron := b.clad(Parts.wall_kind(tint))
	var steps: Array[Array] = [[-19.0, -7.0, 16.0], [-7.0, 6.0, 11.0], [6.0, 19.0, 6.6]]
	for k in 3:
		var from: float = steps[k][0]
		var to: float = steps[k][1]
		var top: float = steps[k][2]
		var long := to - from
		var shade: Color = [tint, P.RUST.darkened(0.12), tint][k]
		var mid := (from + to) * 0.5
		# Walls over the hall, and a roof that falls toward the front.
		for side: float in [-1.0, 1.0]:
			b.block(Vector3(side * 9.85, (5.0 + top) * 0.5, mid), Vector3(0.3, top - 5.0, long), shade)
		if k == 0:  # Inside, the three halls are one.
			b.block(Vector3(0, (5.0 + top) * 0.5, from + 0.15), Vector3(wide, top - 5.0, 0.3), shade)
		b.block(Vector3(0, (5.0 + top) * 0.5, to - 0.15), Vector3(wide, top - 5.0, 0.3), shade) if k == 2 else null
		b.block(Vector3(0, (steps[k + 1][2] + top) * 0.5, to - 0.15), Vector3(wide, top - float(steps[k + 1][2]), 0.3), shade) if k < 2 else null
		b.clad(Surface.Kind.METAL_ROOF)
		b.hull([Vector3(-10.5, top + 1.8, from - 0.4), Vector3(10.5, top + 1.8, from - 0.4), Vector3(10.5, top - 0.05, to + 0.6), Vector3(-10.5, top - 0.05, to + 0.6),
			Vector3(-10.5, top + 2.05, from - 0.4), Vector3(10.5, top + 2.05, from - 0.4), Vector3(10.5, top + 0.2, to + 0.6), Vector3(-10.5, top + 0.2, to + 0.6)], P.STEEL_DARK)
		b.clad(Parts.wall_kind(tint))
		b.block(Vector3(0, top + 0.9, from + 0.15), Vector3(wide, 1.8, 0.3), shade)
		for side: float in [-1.0, 1.0]:
			b.face([Vector3(side * 10.0, top, from), Vector3(side * 10.0, top, to), Vector3(side * 10.0, top + 1.75, from)], Vector3(0, top, mid), shade)
			b.face([Vector3(side * 9.7, top, from), Vector3(side * 9.7, top, to), Vector3(side * 9.7, top + 1.75, from)], Vector3(side * 20.0, top, mid), shade)
		# A band of glass under each roof.
		b.use(Tier.SHELL)
		for n in 5:
			if k == 0:
				b.box(Vector3(-8.0 + n * 4.0, top - 1.5, to + 0.03), Vector3(2.8, 1.5, 0.08), P.PANE)
				b.box(Vector3(-8.0 + n * 4.0, top - 1.5, to + 0.06), Vector3(0.12, 1.5, 0.08), P.STEEL_DARK)
		b.use(Tier.SKYLINE)
	b.clad(iron)
	b.letter("CINDER RIDGE COPPER", Vector3(0, 5.65, 19.06), 1.05, P.CREAM)
	b.beacon(Vector3(0, 18.6, -18.6))
	# Two drums that ground the ore, the hoppers over them and a gantry along the wall.
	b.use(Tier.SHELL)
	b.shaded(false)
	for z: float in [-9.0, 2.0]:
		b.pipe(Vector3(2.0, 2.3, z), Vector3(8.0, 2.3, z), 1.8, P.TEAL, 18)
		b.solid_box(Vector3(5.0, 2.3, z), Vector3(6.0, 3.2, 3.0))
		for x: float in [2.6, 7.4]:
			b.block(Vector3(x, 0.55, z), Vector3(0.8, 1.1, 3.4), P.CONCRETE)
			b.pipe(Vector3(x - 0.2, 2.3, z), Vector3(x + 0.2, 2.3, z), 1.95, P.STEEL_DARK, 18)
		b.hull(PoiBuilder.corners_of(Rect2(3.9, z - 1.0, 2.2, 2.0), 3.84, Rect2(2.4, z - 2.2, 5.2, 4.4), 6.6), P.STEEL_DARK)
	b.block(Vector3(-7.6, 3.5, -8.0), Vector3(3.6, 0.2, 20.0), P.STEEL_DARK)
	for z: float in [-16.0, -10.0, -4.0, 1.4]:
		b.block(Vector3(-6.0, 1.7, z), Vector3(0.24, 3.4, 0.24), P.MUSTARD)
	Parts.flight(b, Vector3(-7.6, 0, 8.6), Vector3(-7.6, 3.6, 2.0), 1.4, P.STEEL, P.MUSTARD, 1)
	Parts.rail(b, Vector3(-5.9, 3.6, 2.0), Vector3(-5.9, 3.6, -17.8), P.MUSTARD, 1.1, 2)
	for k in 4:
		b.drum(Vector3(6.6, 0, 9.0 + k * 2.6), 1.0, 1.7, [P.STEEL, P.SAGE][k % 2], 14)
	b.shaded(true)
	b.lamp(Vector3(-2, 6.4, -9), 12.0, 0.8)
	b.lamp(Vector3(-2, 4.4, 10), 11.0, 0.7)
	# The belt that fed it, from the crusher on the rim of the pit.
	b.use(Tier.SKYLINE)
	var low := Vector3(-3.0, 2.4, -53.0)
	var high := Vector3(-3.0, 14.4, -18.6)
	b.bar(low, high, 2.2, 0.3, P.STEEL_DARK, true)
	b.bar(low + Vector3.UP * 1.3, high + Vector3.UP * 1.3, 2.3, 1.9, P.STEEL)
	for part: float in [0.3, 0.6, 0.85]:
		var spot := low.lerp(high, part)
		for side: float in [-1.0, 1.0]:
			b.bar(Vector3(spot.x + side * 2.0, -0.6, spot.z), Vector3(spot.x + side * 0.9, spot.y, spot.z), 0.24, 0.24, P.STEEL_DARK, true)
		Parts.cross(b, Vector3(spot.x - 1.9, 0.4, spot.z), Vector3(spot.x - 1.0, spot.y - 0.6, spot.z), Vector3(spot.x + 1.9, 0.4, spot.z), Vector3(spot.x + 1.0, spot.y - 0.6, spot.z), 0.14, P.STEEL_DARK)
	b.block(Vector3(-3.0, 1.6, -54.6), Vector3(4.2, 3.6, 4.0), P.MUSTARD)
	b.hull(PoiBuilder.corners_of(Rect2(-4.6, -56.2, 3.2, 3.2), 3.4, Rect2(-6.0, -57.6, 6.0, 6.0), 5.6), P.STEEL_DARK)


## The tower over the shaft, its wheels against the sky, with stairs to the deck under them. The
## house beside it held the engine that wound the rope.
static func _shaft(b: PoiBuilder) -> void:
	var tall := 24.0
	var deck := 14.4
	b.use(Tier.SKYLINE)
	b.push(0, FLOOR, 0)
	b.plinth(Rect2(-5.4, -5.4, 10.8, 10.8), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	b.pop()
	var leg := func(part: float, sx: float, sz: float) -> Vector3:
		return Vector3(sx * lerpf(4.4, 1.7, part), tall * part, sz * lerpf(4.4, 1.7, part))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.bar(leg.call(0.0, sx, sz), leg.call(1.0, sx, sz), 0.5, 0.5, P.RED, true)
		b.bar(Vector3(sx * 2.6, -0.5, -16.0), Vector3(sx * 1.6, tall, -1.6), 0.5, 0.6, P.RED, true)
	for part: float in [0.2, 0.4, 0.6, 0.8, 1.0]:
		for side in 4:
			var a: Array = [[-1.0, 1.0], [1.0, 1.0], [1.0, -1.0], [-1.0, -1.0]][side]
			var c: Array = [[1.0, 1.0], [1.0, -1.0], [-1.0, -1.0], [-1.0, 1.0]][side]
			b.bar(leg.call(part, a[0], a[1]), leg.call(part, c[0], c[1]), 0.26, 0.26, P.RED)
			if part > 0.3:
				b.bar(leg.call(part - 0.2, a[0], a[1]), leg.call(part, c[0], c[1]), 0.16, 0.16, P.RED)
	b.block(Vector3(0, tall + 0.1, 0), Vector3(4.6, 0.3, 4.6), P.STEEL_DARK)
	for side: float in [-0.8, 0.8]:
		b.push(side, 0, 0)
		Props._spoked(b, Vector3(0, tall + 2.4, 0), 2.0, 8, P.RUST, P.STEEL_DARK, 0.2)
		b.bar(Vector3(0, tall + 0.4, 1.98), Vector3(0, 1.0, 1.98), 0.06, 0.06, P.CHARCOAL)
		b.bar(Vector3(0, tall + 4.2, -0.8), Vector3(0, 3.0, -19.6), 0.06, 0.06, P.CHARCOAL)
		b.pop()
	b.beacon(Vector3(0, tall + 5.0, 0))
	# The deck, a third of the way from the top.
	b.block(Vector3(0, deck - 0.15, 0), Vector3(9.0, 0.3, 9.0), P.STEEL_DARK)
	b.use(Tier.SHELL)
	Parts.rail(b, Vector3(-4.4, deck, -4.4), Vector3(4.4, deck, -4.4), P.MUSTARD, 1.1, 2)
	for side: float in [-1.0, 1.0]:
		Parts.rail(b, Vector3(side * 4.4, deck, -4.4), Vector3(side * 4.4, deck, 4.4), P.MUSTARD, 1.1, 2)
	Parts.rail(b, Vector3(-4.4, deck, 4.4), Vector3(-3.2, deck, 4.4), P.MUSTARD, 1.1, 2)
	Parts.rail(b, Vector3(0.2, deck, 4.4), Vector3(4.4, deck, 4.4), P.MUSTARD, 1.1, 2)
	b.push(0.6, 0, 4.6)
	Parts.stair_tower(b, 6, deck, 0.0, P.STEEL, P.STEEL_DARK)
	b.pop()
	# The cage, stopped at the top of the shaft.
	b.push(0, FLOOR, 0)
	b.block(Vector3(0, 0.1, 0), Vector3(3.4, 0.2, 3.0), P.STEEL_DARK)
	b.block(Vector3(0, 2.9, 0), Vector3(3.4, 0.2, 3.0), P.STEEL_DARK)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 1.65, 1.5, 0), Vector3(0.12, 2.8, 3.0), P.MUSTARD.darkened(0.1))
	b.pop()
	# The engine house.
	b.push(0, FLOOR, -24.0)
	b.plinth(Rect2(-7.2, -5.2, 14.4, 10.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	Suburb._shell(b, 14.0, 10.0, 5.2, P.BRICK, [Parts.gap(0, 3.0, 3.6), Parts.clear_window(-4.6, 1.2, 1.8, 2.6), Parts.clear_window(4.6, 1.2, 1.8, 2.6)], [Parts.clear_window(-3.0, 1.2, 1.8, 2.6), Parts.clear_window(3.0, 1.2, 1.8, 2.6)],
		[Parts.doorway(2.4, 1.3, 2.3, P.CHARCOAL)], [Parts.clear_window(0, 1.2, 1.8, 2.6)], P.STONE_LIGHT, P.CREAM)
	Suburb._lid(b, 14.0, 10.0, 5.2)
	b.push(0, 5.2, 0)
	Parts.gable(b, 14.0, 10.0, 2.8, P.STEEL_DARK, P.BRICK, P.WHITE, 0.5)
	b.pop()
	b.use(Tier.SHELL)
	b.shaded(false)
	b.pipe(Vector3(-2.2, 1.9, -1.6), Vector3(2.2, 1.9, -1.6), 1.5, P.GREEN, 20)
	b.solid_box(Vector3(0, 1.7, -1.6), Vector3(4.4, 3.2, 2.6))
	for side: float in [-1.0, 1.0]:
		b.pipe(Vector3(side * 2.3, 1.9, -1.6), Vector3(side * 2.5, 1.9, -1.6), 1.8, P.CHARCOAL, 20)
		b.block(Vector3(side * 2.9, 0.8, -1.6), Vector3(0.6, 1.6, 1.4), P.CONCRETE)
	b.shaded(true)
	b.lamp(Vector3(0, 4.6, 1.0), 9.0, 0.7)
	b.pop()


## Where the powder was kept: thick walls, one door, and earth heaped round it.
static func _magazine(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	b.plinth(Rect2(-4.7, -4.2, 9.4, 8.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	Suburb._shell(b, 9.0, 8.0, 3.2, P.CONCRETE, [Parts.doorway(0, 1.6, 2.4, P.RED)], [], [], [], P.CONCRETE_DARK, P.CONCRETE)
	b.block(Vector3(0, 3.4, 0), Vector3(9.8, 0.5, 8.8), P.CONCRETE_DARK)
	b.box(Vector3(0, 2.95, 4.08), Vector3(4.6, 0.5, 0.08), P.RED)
	b.letter("DANGER  EXPLOSIVES", Vector3(0, 2.95, 4.14), 0.34, P.WHITE)
	b.push(0, -FLOOR, 0)
	var was := b.clad(Surface.Kind.LAWN)
	for side: float in [-1.0, 1.0]:
		b.hull(PoiBuilder.corners_of(Rect2(side * 9.0 - 3.4, -8.4, 6.8, 14.8), -0.3, Rect2(side * 9.0 - 0.7, -6.4, 1.4, 10.8), 2.9), TURF.darkened(0.08))
	b.hull(PoiBuilder.corners_of(Rect2(-12.4, -11.4, 24.8, 6.6), -0.3, Rect2(-9.6, -8.8, 19.2, 1.4), 2.9), TURF.darkened(0.12))
	b.clad(was)
	b.pop()
	b.shaded(false)
	b.block(Vector3(-3.6, 0.9, -1.0), Vector3(1.0, 1.8, 4.6), P.TIMBER)
	b.shaded(true)
	b.lamp(Vector3(0, 2.8, 0), 6.0, 0.6)


## Waste rock tipped from the end of a track: a cone with a flat top, streaked where it slid.
static func _heap(b: PoiBuilder, heap: Vector3) -> void:
	var tall := heap.z * 0.52
	b.use(Tier.SKYLINE)
	var plain := b.clad(Surface.Kind.PLAIN)
	var rings: Array[Vector2] = [Vector2(heap.z, -0.6), Vector2(heap.z * 0.66, tall * 0.42), Vector2(heap.z * 0.3, tall)]
	var sides := 14
	var points := PackedVector3Array()
	var spot := func(ring: int, k: int) -> Vector3:
		var bend := 1.0 + 0.09 * sin((k % sides) * 2.7 + heap.x + ring)
		return Vector3(heap.x + cos(TAU * k / sides) * rings[ring].x * bend, rings[ring].y, heap.y + sin(TAU * k / sides) * rings[ring].x * bend)
	var under := Vector3(heap.x, -40.0, heap.y)
	var top: Array[Vector3] = []
	for k in sides:
		for ring in 2:
			var tint: Color = [Color("a89a86"), Color("b7a184"), Color("988b7c")][(k * 5 + ring) % 3]
			b.face([spot.call(ring, k), spot.call(ring, k + 1), spot.call(ring + 1, k + 1), spot.call(ring + 1, k)], under, tint)
			var wedge := PackedVector3Array([spot.call(ring, k), spot.call(ring, k + 1), spot.call(ring + 1, k + 1), spot.call(ring + 1, k), Vector3(heap.x, -1.0, heap.y), Vector3(heap.x, rings[ring + 1].y - 0.4, heap.y)])
			b.solid_points(wedge)
		top.append(spot.call(2, k))
		points.append(spot.call(2, k))
	points.append(Vector3(heap.x, 0.0, heap.y))
	b.solid_points(points)
	b.face(top, under, Color("b9a88f"))
	b.clad(plain)
