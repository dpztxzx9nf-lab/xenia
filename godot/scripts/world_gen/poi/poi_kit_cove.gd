class_name PoiKitCove
extends RefCounted
## Gull Cove, the fishing village at the mouth of the river. Such villages were never planned: one
## street runs down to the water by the shortest way, narrow houses crowd it with their gables to
## the wind, and everything that earns money stands on the quay. Boats are built on the sheltered
## river side, nets dry on the beach on the open one, and the church stands furthest from the sea.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Parts := preload("res://scripts/world_gen/poi/poi_parts.gd")
const City := preload("res://scripts/world_gen/poi/poi_kit_city.gd")
const Suburb := preload("res://scripts/world_gen/poi/poi_kit_suburb.gd")
const Farm := preload("res://scripts/world_gen/poi/poi_kit_farm.gd")
const Harbor := preload("res://scripts/world_gen/poi/poi_kit_harbor.gd")
const Props := preload("res://scripts/world_gen/poi/poi_props.gd")
const Crew := preload("res://scripts/settlements/quay_place.gd")

const FLOOR := 0.16
const UP := 3.0  # The upper floor of a house.
const LOFT := 3.4  # And of the cannery's office.
const STREET := 3.6  # Half of the high street.

const SALT := Color("dfe3dc")  # Boards the sea has bleached.
const SHELL_PINK := Color("d99a8a")
const FOAM := Color("9fc4c0")
const BUTTER := Color("e6cf8e")
const DUSK := Color("6f86a3")
const TARRED := Color("4a4440")
const SHINGLE := Color("9a8f80")

## The narrow houses of the high street: [x, z, yaw, walls, roof, door].
const HOUSES: Array[Array] = [
	[-12.6, -76.0, 90.0, SALT, P.SLATE, P.RED], [-12.6, -67.0, 90.0, SHELL_PINK, P.SLATE, P.NAVY], [-12.6, -58.0, 90.0, FOAM, P.SLATE, P.MUSTARD],
	[12.6, -70.0, -90.0, BUTTER, P.SLATE, P.TEAL], [12.6, -61.0, -90.0, DUSK, P.SLATE, P.RED],
	[-12.6, -22.0, 90.0, DUSK, P.SLATE, P.MUSTARD], [-12.6, -13.0, 90.0, BUTTER, P.SLATE, P.GREEN], [-12.6, -4.0, 90.0, SALT, P.SLATE, P.SKY],
	[12.6, -22.0, -90.0, FOAM, P.SLATE, P.RED], [12.6, -13.0, -90.0, SHELL_PINK, P.SLATE, P.NAVY],
]
## The cottages of the lane that crosses it: [x, z, yaw, walls]. 7 by 8, on the plan of the miners' shacks.
const COTTAGES: Array[Array] = [
	[-34.0, -53.0, 0.0, SALT], [-50.0, -53.0, 0.0, FOAM], [-66.0, -53.0, 0.0, SHELL_PINK], [-42.0, -27.0, 180.0, BUTTER], [-60.0, -27.0, 180.0, SALT],
	[36.0, -53.0, 0.0, DUSK], [52.0, -53.0, 0.0, SALT], [44.0, -27.0, 180.0, SHELL_PINK],
]
const LANE := -40.0
const CHURCH := Vector3(38, -84, 0)
const PUB := Vector3(-20, 80, 0)
const MARKET := Vector3(18, 80, 0)
const CHANDLER := Vector3(-12, 26, 90)
const CANNERY := Vector3(60, 78, 0)
const SMOKERY := Vector3(-48, 82, 0)
const YARD := Vector3(78, 14, 90)  # Where boats are built.
const FRONT := 100.0  # The street along the water.
const QUAY := Rect2(-24, 92, 118, 58)
## Sheds on the quay, one to a boat, where nets were mended and stored: [x, z, yaw, walls].
const LOFTS: Array[Array] = [[-16.0, 126.0, 180.0, P.RED], [-7.0, 126.0, 180.0, P.MUSTARD], [2.0, 126.0, 180.0, P.TEAL], [11.0, 126.0, 180.0, SALT]]
const CRANE := Vector2(44, 138)
const PIER_X := 20.0
const PIER_END := 222.0
const FLOAT_X := 62.0
const FLOAT_TOP := 0.75  # Over the sea.
const MOLE := Rect2(94, 116, 8, 116)
const GREEN := Vector2(20, 34)  # The grass in the middle, with the anchor on it.
## The boats at the float: [x, z, yaw, paint].
const BOATS: Array[Array] = [[58.2, 174.0, 0.0, P.RED], [65.8, 180.0, 180.0, P.TEAL], [58.2, 192.0, 0.0, P.NAVY]]
const DECK := 1.0  # Of a fishing boat, over the sea.


static func gull_cove(b: PoiBuilder) -> void:
	_ground(b)
	_quay(b)
	for i in HOUSES.size():
		var row := HOUSES[i]
		b.group(StringName("House%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		Suburb.family(b, i + 2)
		house(b, row[3], row[4], row[5])
		Suburb.family(b, -1)
		b.pop()
	for i in COTTAGES.size():
		var row := COTTAGES[i]
		b.group(StringName("Cottage%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		Suburb.family(b, i + 3)
		_cottage(b, i, row[3])
		Suburb.family(b, -1)
		b.pop()
	for i in LOFTS.size():
		var row := LOFTS[i]
		b.group(StringName("Loft%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		_cottage(b, -1, row[3])
		b.pop()
	for spot: Array in [[&"Church", CHURCH, func() -> void: Farm.church(b)], [&"Pub", PUB, _pub.bind(b)], [&"Market", MARKET, _market.bind(b)], [&"Chandler", CHANDLER, _chandler.bind(b)],
			[&"Cannery", CANNERY, _cannery.bind(b)], [&"Smokery", SMOKERY, _smokery.bind(b)], [&"Boatyard", YARD, _boatyard.bind(b)]]:
		b.group(spot[0])
		var at: Vector3 = spot[1]
		b.push(at.x, FLOOR, at.y, at.z)
		(spot[2] as Callable).call()
		b.pop()
	b.group(&"Beach")
	_beach(b)
	for i in BOATS.size():
		var row := BOATS[i]
		b.group(StringName("Boat%d" % (i + 1)))
		b.push(row[0], b.level(0.0), row[1], row[2])
		_boat(b, row[3])
		b.pop()


# Between them

static func _ground(b: PoiBuilder) -> void:
	b.group(&"Streets")
	b.road([Vector2(0, 1), Vector2(0, 94)] as Array[Vector2], STREET * 2.0)
	b.path([Vector2(-4, LANE), Vector2(-78, LANE)], 4.6, P.ASPHALT, 0.07)
	b.path([Vector2(4, LANE), Vector2(66, LANE)], 4.6, P.ASPHALT, 0.07)
	b.path([Vector2(-24, FRONT), Vector2(-66, FRONT)], 6.0, P.PAVING, 0.07)
	b.path([Vector2(3, 14), Vector2(66, 14)], 5.0, P.PAVING, 0.07)
	b.path([Vector2(4, -100), Vector2(38, -100), Vector2(38, -74)], 3.0, P.PAVING, 0.06)
	b.path([Vector2(GREEN.x - 14, GREEN.y - 9), Vector2(GREEN.x + 14, GREEN.y + 11)], 1.8, P.PAVING, 0.06)
	for side: float in [-1.0, 1.0]:
		b.path([Vector2(side * 4.7, -96), Vector2(side * 4.7, -44)], 1.8, P.PAVING, 0.12)
		b.path([Vector2(side * 4.7, -36), Vector2(side * 4.7, 10 if side > 0.0 else 90)], 1.8, P.PAVING, 0.12)
	var was := b.use(Tier.DETAIL)
	for spot: Vector3 in [Vector3(-5.8, -88, 90), Vector3(5.8, -52, -90), Vector3(-5.8, -34, 90), Vector3(5.8, -4, -90), Vector3(-5.8, 12, 90), Vector3(5.8, 48, -90), Vector3(-5.8, 66, 90), Vector3(-58, -43.4, 180), Vector3(44, -43.4, 180)]:
		Parts.streetlamp(b, spot.x, spot.y, spot.z)
	b.use(was)
	b.group(&"Green")
	Props.anchor(b, GREEN.x, GREEN.y, 30.0)
	for spot: Vector3 in [Vector3(-6, -5, 40), Vector3(7, 4, -140)]:
		Parts.bench(b, GREEN.x + spot.x, GREEN.y + spot.y, spot.z)
	Props.upturned_boat(b, GREEN.x + 13, GREEN.y - 4, 20.0, NAN, P.WHITE)
	for spot: Vector2 in [Vector2(-9, 9), Vector2(16, 13), Vector2(2, -13)]:
		Parts.tree(b, GREEN.x + spot.x, GREEN.y + spot.y, 0.9)
	# What keeps the wind off the gardens.
	for spot: Vector2 in [Vector2(-26, -76), Vector2(-28, -90), Vector2(-84, -56), Vector2(-86, -36), Vector2(-76, -14), Vector2(-46, -4), Vector2(-32, 8), Vector2(-52, 24), Vector2(-74, 34), Vector2(-40, 46), Vector2(28, -4), Vector2(62, -70), Vector2(70, -48), Vector2(60, -18),
			Vector2(18, -98), Vector2(-22, -108), Vector2(56, -98)]:
		Parts.tree(b, spot.x, spot.y, 0.9 + 0.3 * absf(sin(spot.x)))
	for spot: Vector3 in [Vector3(-23, -67, 0), Vector3(-23, -13, 90), Vector3(24, -18, 90)]:
		Props.clothes_line(b, spot.x, spot.y, spot.z)
	Props.lobster_pots(b, -21, -56, 90.0)
	Props.lobster_pots(b, 21.5, -8, 90.0)
	Props.vegetable_rows(b, -51, -66, 90.0)
	Props.garden_shed(b, 24, -66, -90.0, NAN, SALT)


## The quay: one level floor of stone from the front of the houses to the water, a pier for the big
## boats, a float for the small ones and an arm of stone that keeps the sea off both.
## Something laid or painted flat on the quay.
static func _strip(b: PoiBuilder, area: Rect2, y: float, tint: Color) -> void:
	var low := area.position
	var high := area.end
	b.face([Vector3(low.x, y, low.y), Vector3(high.x, y, low.y), Vector3(high.x, y, high.y), Vector3(low.x, y, high.y)], Vector3(low.x, -9, low.y), tint)


static func _quay(b: PoiBuilder) -> void:
	b.group(&"Quay")
	b.use(Tier.SHELL)
	b.footing(QUAY, 0.05, P.CONCRETE)
	# The way up from the streets, where the ground falls a little.
	b.hull(PoiBuilder.corners_of(Rect2(-32, 95, 9, 10), -1.0, Rect2(-24.5, 95, 1.4, 10), 0.04), P.CONCRETE, true, P.CONCRETE)
	var z := QUAY.end.y
	var foot := b.survey(Rect2(QUAY.position.x, z, QUAY.size.x, 1.0)).x - 0.4
	b.block(Vector3(QUAY.get_center().x, (foot - 0.4) * 0.5, z + 0.12), Vector3(QUAY.size.x, -0.4 - foot, 0.4), P.STONE)
	b.box(Vector3(QUAY.get_center().x, -0.16, z + 0.12), Vector3(QUAY.size.x, 0.5, 0.7), P.STONE_LIGHT)
	var was := b.use(Tier.DETAIL)
	for k in 12:
		var x := QUAY.position.x + 6.0 + k * 9.6
		b.box(Vector3(x, -1.2, z + 0.5), Vector3(0.6, 1.7, 0.4), P.RUBBER)
		if absf(x + 2.4 - PIER_X) > 4.0 and absf(x + 2.4 - FLOAT_X) > 3.0:
			Harbor._cleat(b, x + 2.4, 0.05, z - 0.7)
	# A lane for the lorries, from the end of the street along the sheds, and where they load.
	var y := 0.066
	b.clad(PoiBuilder.outdoors(Surface.of_landmark(P.ASPHALT)))
	_strip(b, Rect2(-4, 92, 8, 9), y, P.ASPHALT)
	_strip(b, Rect2(-4, 101, 92, 7), y, P.ASPHALT)
	b.clad(PoiBuilder.GUESS)
	_strip(b, Rect2(-3.7, 107.5, 91.4, 0.16), y + 0.012, P.WHITE)
	_strip(b, Rect2(4.6, 101.34, 83.1, 0.16), y + 0.012, P.WHITE)
	for k in 10:
		_strip(b, Rect2(8.0 + k * 8.0, 104.4, 2.6, 0.16), y + 0.012, P.MUSTARD)
	for k in 9:
		_strip(b, Rect2(10.0 + k * 3.2, 95.6, 0.13, 5.0), 0.064, P.WHITE)
	var reach := Rect2(CRANE.x - 7.0, CRANE.y - 7.0, 14.0, 14.0)
	for side: float in [reach.position.y, reach.end.y - 0.2]:
		_strip(b, Rect2(reach.position.x, side, reach.size.x, 0.2), 0.064, P.MUSTARD)
	for side: float in [reach.position.x, reach.end.x - 0.2]:
		_strip(b, Rect2(side, reach.position.y, 0.2, reach.size.y), 0.064, P.MUSTARD)
	# Stone along the edge towards the grass.
	_strip(b, Rect2(QUAY.position.x, QUAY.position.y, QUAY.size.x, 0.45), 0.062, P.STONE_LIGHT)
	_strip(b, Rect2(QUAY.position.x, QUAY.position.y, 0.45, QUAY.size.y), 0.062, P.STONE_LIGHT)
	b.use(was)
	for x: float in [-14.0, 40.0, 82.0]:
		Harbor._quay_lamp(b, x, 146.0)
	for spot: Array in [[-18.0, 144.0, 0.0], [-15.6, 144.2, 10.0], [30.0, 147.0, 0.0], [46.0, 146.4, 90.0], [86.0, 140.0, 0.0]]:
		Props.lobster_pots(b, spot[0], spot[1], spot[2], 0.05)
	b.push(CRANE.x, 0.05, CRANE.y)
	Harbor.crane(b)
	b.pop()
	Props.net_rack(b, 5.0, 142.0, 0.0, 0.05, 6.0)
	Props.net_rack(b, 73.0, 138.0, 20.0, 0.05, 5.0)
	Props.fish_rack(b, -8.0, 138.0, 0.0, 0.05)
	Props.fish_rack(b, -4.0, 138.0, 0.0, 0.05)
	Props.anchor(b, 30.0, 122.0, -50.0, 0.05)
	Props.upturned_boat(b, 50.0, 124.0, 80.0, 0.05, P.TEAL)
	for k in 4:
		Parts.barrel(b, 76.0 + (k % 2) * 0.85, 0.05, 108.0 + k * 0.7, k * 50.0)
	for k in 5:
		Parts.crate(b, 6.0 + k * 1.7, 0.05, 112.0 + (k % 2) * 1.1, k * 13.0)
	# Boxes of the last catch, as the crane set them down.
	for spot: Array in [[54.0, 116.0, 3, 3], [36.0, 128.0, 2, 3], [84.0, 122.0, 3, 2], [58.0, 134.0, 2, 2]]:
		_boxes(b, Vector3(spot[0], 0.05, spot[1]), spot[2], spot[3])
	b.group(&"Pier")
	b.use(Tier.SHELL)
	Harbor.pier(b, PIER_X, z - 0.6, PIER_END, 2.6, 0.05)
	Props.lobster_pots(b, PIER_X - 1.2, PIER_END - 3.0, 90.0, 0.05)
	Parts.bench(b, PIER_X + 1.2, PIER_END - 6.0, 90, 0.05)
	# A float lies on the water, so it is always one easy step from the boats.
	b.group(&"Float")
	var top := b.level(FLOAT_TOP)
	Props.jetty(b, FLOAT_X, 182.0, 0.0, 44.0, top, b.level(-6.0))
	b.hull([Vector3(FLOAT_X - 1.0, -0.2, z - 0.4), Vector3(FLOAT_X + 1.0, -0.2, z - 0.4), Vector3(FLOAT_X + 1.0, top - 0.2, 163.0), Vector3(FLOAT_X - 1.0, top - 0.2, 163.0),
		Vector3(FLOAT_X - 1.0, 0.05, z - 0.4), Vector3(FLOAT_X + 1.0, 0.05, z - 0.4), Vector3(FLOAT_X + 1.0, top + 0.02, 163.0), Vector3(FLOAT_X - 1.0, top + 0.02, 163.0)], P.TIMBER)
	for side: float in [-1.0, 1.0]:
		Parts.rail(b, Vector3(FLOAT_X + side * 1.0, 0.05, z), Vector3(FLOAT_X + side * 1.0, top, 162.6), P.TIMBER_DARK, 1.0, 2)
	# The people who live where the float begins.
	b.push(FLOAT_X, 0.05, z, 180.0)
	Crew.furnish(b)
	b.pop()
	b.use(Tier.SHELL)
	b.group(&"Mole")
	b.footing(MOLE, 0.05, P.STONE)
	b.block(Vector3(MOLE.end.x - 0.4, 0.55, MOLE.get_center().y), Vector3(0.8, 1.1, MOLE.size.y), P.STONE_LIGHT)
	for k in 17:
		for side in 2:
			var x := MOLE.end.x + 1.6 + side * 2.4
			var along := MOLE.position.y + 4.0 + k * 7.2 + side * 3.0
			var size := 1.7 + 0.7 * absf(sin(k * 2.3 + side))
			b.boulder(Vector3(x, maxf(b.ground(x, along) + size * 0.4, b.level(-0.2) - side * 1.2), along), Vector3(size * 1.5, size * 1.2, size * 1.6), P.STONE, P.STONE_LIGHT, k * 2 + side)
	b.group(&"Light")
	b.push(MOLE.get_center().x, 0.05, MOLE.end.y - 5.0, 180.0)
	Harbor.lighthouse(b, 17.0, 2.5, P.RED, P.WHITE, 2)
	b.pop()


## Fish boxes stacked `high`, in `wide` columns.
static func _boxes(b: PoiBuilder, foot: Vector3, wide: int, high: int) -> void:
	var was := b.use(Tier.DETAIL)
	for k in wide:
		for row in 2:
			var up := maxi(high - (k + row) % 2, 1)
			var at := foot + Vector3(k * 0.95, 0, row * 0.66)
			b.solid_box(at + Vector3.UP * up * 0.17, Vector3(0.9, up * 0.34, 0.6))
			for n in up:
				b.box(at + Vector3.UP * (n * 0.34 + 0.15), Vector3(0.88, 0.28, 0.58), [P.SKY, P.ORANGE, P.WHITE][(k + n + row) % 3])
				b.box(at + Vector3.UP * (n * 0.34 + 0.31), Vector3(0.92, 0.05, 0.62), [P.SKY, P.ORANGE, P.WHITE][(k + n + row) % 3].darkened(0.15))
	b.use(was)


## The open side, where the nets dry and the old boats lie.
static func _beach(b: PoiBuilder) -> void:
	for spot: Array in [[-44.0, 112.0, 15.0, P.SKY], [-52.0, 118.0, -30.0, P.RED], [-36.0, 124.0, 70.0, P.GREEN], [110.0, 38.0, 100.0, P.MUSTARD]]:
		Props.upturned_boat(b, spot[0], spot[1], spot[2], NAN, spot[3])
	Props.net_rack(b, -62.0, 110.0, 80.0, NAN, 6.0)
	Props.net_rack(b, -68.0, 118.0, 95.0, NAN, 6.0)
	for k in 3:
		Props.fish_rack(b, -62.0 + k * 0.4, 84.0 + k * 3.0, 90.0)
	Props.lobster_pots(b, -34.0, 114.0, 10.0)
	Props.anchor(b, -56.0, 128.0, 140.0)
	for spot: Vector3 in [Vector3(-86, 122, 1.6), Vector3(-96, 104, 2.2), Vector3(-30, 142, 1.3), Vector3(120, 66, 1.7), Vector3(112, 84, 1.4), Vector3(-78, 142, 1.9)]:
		b.boulder(Vector3(spot.x, b.ground(spot.x, spot.y) + spot.z * 0.3, spot.y), Vector3(spot.z * 1.5, spot.z, spot.z * 1.3), P.STONE, P.STONE_LIGHT, int(absf(spot.x)))
	# The slip the boats go down, into the still water of the river's mouth.
	b.group(&"Slip")
	b.use(Tier.SHELL)
	var from := YARD.x + 34.0
	var to := from + 34.0
	for side: float in [-1.0, 1.0]:
		b.bar(Vector3(YARD.x + 10.6, 0.07, YARD.y + side * 1.1), Vector3(from, 0.05, YARD.y + side * 1.1), 0.14, 0.12, P.STEEL_DARK)
	var toe := b.level(-1.4)
	b.hull([Vector3(from, toe - 2.0, YARD.y - 3.0), Vector3(from, toe - 2.0, YARD.y + 3.0), Vector3(to, toe - 2.0, YARD.y + 3.0), Vector3(to, toe - 2.0, YARD.y - 3.0),
		Vector3(from, 0.1, YARD.y - 3.0), Vector3(from, 0.1, YARD.y + 3.0), Vector3(to, toe, YARD.y + 3.0), Vector3(to, toe, YARD.y - 3.0)], P.CONCRETE)
	for side: float in [-1.0, 1.0]:
		b.bar(Vector3(from, 0.12, YARD.y + side * 1.1), Vector3(to, toe + 0.06, YARD.y + side * 1.1), 0.14, 0.12, P.STEEL_DARK)


## A fishing boat, afloat: 10.6 long and 3.8 wide with its bow to +z, y = 0 at the water. You step
## aboard amidships, where its side is open.
static func _boat(b: PoiBuilder, tint: Color) -> void:
	b.use(Tier.SHELL)
	b.push(0, -0.9, 0)
	Props.hull_of(b, 10.6, 3.8, 2.3, tint, P.WHITE, false)
	b.pop()
	b.solid_box(Vector3(0, DECK * 0.5 - 0.5, -0.6), Vector3(3.3, DECK + 1.0, 8.4))
	b.box(Vector3(0, DECK - 0.05, -0.9), Vector3(3.3, 0.1, 8.0), P.TIMBER_LIGHT)
	b.box(Vector3(0, DECK - 0.05, 3.6), Vector3(2.0, 0.1, 1.4), P.TIMBER_LIGHT)
	# The wheelhouse, forward, with its door aft.
	b.push(0, DECK, 1.7)
	b.block(Vector3(0, 0.5, 0.95), Vector3(2.0, 1.0, 0.1), P.WHITE)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 0.95, 0.5, 0), Vector3(0.1, 1.0, 2.0), P.WHITE)
		b.block(Vector3(side * 0.95, 1.5, 0.92), Vector3(0.12, 1.2, 0.12), P.WHITE)
		b.block(Vector3(side * 0.95, 1.5, -0.92), Vector3(0.12, 1.2, 0.12), P.WHITE)
		b.block(Vector3(side * 0.72, 1.0, -0.95), Vector3(0.5, 2.1, 0.1), P.WHITE)
	b.block(Vector3(0, 2.15, 0), Vector3(2.4, 0.14, 2.5), tint)
	b.box(Vector3(0, 1.06, 0.72), Vector3(1.8, 0.1, 0.5), P.TIMBER)
	b.pipe(Vector3(0, 1.1, 0.4), Vector3(0, 1.1, 0.46), 0.22, P.TIMBER_DARK, 12)
	b.pipe(Vector3(0, 2.2, -0.4), Vector3(0, 5.4, -0.4), 0.08, P.TIMBER, 8)
	b.bar(Vector3(0, 5.2, -0.4), Vector3(0, 2.6, 2.6), 0.03, 0.03, P.CHARCOAL)
	b.pop()
	# The winch and the gallows its net hangs from.
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 1.4, DECK + 1.1, -4.3), Vector3(0.14, 2.2, 0.14), P.STEEL_DARK)
	b.box(Vector3(0, DECK + 2.2, -4.3), Vector3(3.0, 0.14, 0.14), P.STEEL_DARK)
	b.block(Vector3(0, DECK + 0.3, 0.1), Vector3(1.0, 0.6, 0.5), P.STEEL_DARK)
	b.pipe(Vector3(-0.42, DECK + 0.62, 0.1), Vector3(0.42, DECK + 0.62, 0.1), 0.2, P.MUSTARD, 10)
	for k in 3:
		b.push(-1.2, DECK + 0.3, -3.4 + k * 0.7)
		Props.buoy(b, [P.ORANGE, P.WHITE, P.RED][k])
		b.pop()


# The buildings. Fronts face +z and floors are at y = 0.

## Wide enough for a room and a stair, and its gable to the street: 7.6 by 10, two floors.
static func house(b: PoiBuilder, tint: Color, roof: Color, accent: Color) -> void:
	var wide := 7.6
	var deep := 10.0
	b.use(Tier.SHELL)
	b.plinth(Rect2(-4.0, -5.2, 8.0, 10.4), 0.0, P.STONE_LIGHT, P.STONE, 0.5, 0.45)
	b.plinth(Rect2(-2.7, 5.0, 2.2, 1.2), -0.01, P.STONE_LIGHT, P.STONE, 0.5, 0.3)
	_side(b, wide, deep, UP, tint, [Parts.doorway(-1.6, 1.3, 2.3, accent), Parts.clear_window(1.5, 0.8, 1.9, 1.5)], [Parts.doorway(-2.4, 1.2, 2.2, accent), Parts.clear_window(0.9, 1.2, 1.4, 1.0)], [], [])
	b.push(0, UP, 0)
	_side(b, wide, deep, 2.7, tint, [Parts.clear_window(-1.6, 0.8, 1.2, 1.4), Parts.clear_window(1.6, 0.8, 1.2, 1.4)], [Parts.clear_window(1.6, 0.8, 1.2, 1.3), Parts.clear_window(-2.0, 0.8, 1.0, 1.3)], [], [])
	Suburb._lid(b, wide, deep, 2.7)
	b.push(0, 2.7, 0, 90)
	Parts.gable(b, deep, wide, 3.6, roof, tint, P.WHITE, 0.35, true, Surface.Kind.SIDING)
	b.pop()
	b.pop()
	Parts.chimney(b, -2.6, -2.4, UP + 2.7, UP + 7.2, 0.9)
	for x: float in [-1.6, 1.6]:
		Suburb._shutters(b, x, UP + 0.8, 1.2, 1.4, deep * 0.5, accent)
	# A lamp and a little roof over the door.
	b.push(-1.6, 2.5, 5.4, 90)
	Parts.gable(b, 1.0, 1.9, 0.6, roof, P.WHITE, P.WHITE, 0.12, false)
	b.pop()
	b.shaded(false)
	var hole := Rect2(2.15, -1.0, 1.35, 3.3)
	var all := Rect2(-3.5, -4.7, 7.0, 9.4)
	City._deck(b, all, hole, UP, Suburb.PLASTER, 0.24)
	Suburb._floor(b, all)
	for part: Rect2 in [Rect2(-3.5, -4.7, 5.65, 9.4), Rect2(2.15, -4.7, 1.35, 3.7), Rect2(2.15, 2.3, 1.35, 2.4)]:
		Suburb._floor(b, part, P.TIMBER, UP)
	Parts.flight(b, Vector3(2.85, 0, 3.4), Vector3(2.85, UP, -1.0), 1.2, P.TIMBER, P.WHITE, 0)
	Parts.rail(b, Vector3(2.1, UP, -0.95), Vector3(2.1, UP, 2.3), P.WHITE, 0.95, 3)
	Parts.rail(b, Vector3(2.15, UP, 2.34), Vector3(3.5, UP, 2.34), P.WHITE, 0.95, 3)
	City._inner(b, Vector2(-3.5, -1.4), Vector2(3.5, -1.4), 0.0, UP - 0.24, Suburb.PLASTER, [[3.6, 1.5]], P.WHITE)
	City._inner(b, Vector2(0.7, -4.7), Vector2(0.7, 4.7), UP, 2.58, Suburb.PLASTER, [[2.4, 1.2], [7.4, 1.2]], P.WHITE)
	City._inner(b, Vector2(-3.5, 0.1), Vector2(0.6, 0.1), UP, 2.58, Suburb.PLASTER)
	b.shaded(true)
	b.lamp(Vector3(-0.8, 2.6, 2.0), 7.0, 0.6)


## Painted boards outside, plaster inside.
static func _side(b: PoiBuilder, wide: float, deep: float, tall: float, tint: Color, front: Array, back: Array, right: Array, left: Array, trim := P.WHITE, paint := Suburb.PLASTER) -> void:
	Suburb._shell(b, wide, deep, tall, tint, front, back, right, left, trim, paint, Parts.wall_kind(tint) if tint in [P.BRICK, P.BRICK_DARK, P.STONE, P.STONE_LIGHT] else Surface.Kind.SIDING)


static func _cottage(b: PoiBuilder, i: int, tint: Color) -> void:
	b.use(Tier.SHELL)
	b.plinth(Rect2(-3.7, -4.2, 7.4, 8.4), 0.0, P.STONE_LIGHT, P.STONE, 0.5, 0.45)
	_side(b, 7.0, 8.0, 2.9, tint, [Parts.doorway(-1.4, 1.2, 2.2, P.NAVY), Parts.clear_window(1.6, 0.9, 1.6, 1.3)], [Parts.doorway(1.8, 1.1, 2.2, P.NAVY)],
		[Parts.clear_window(-2.0, 1.0, 1.3, 1.2)], [Parts.clear_window(2.0, 1.0, 1.3, 1.2)])
	Suburb._lid(b, 7.0, 8.0, 2.9)
	b.push(0, 2.9, 0)
	Parts.gable(b, 7.0, 8.0, 3.0, P.SHAKE if i % 2 == 1 else P.SLATE, tint, P.WHITE, 0.35, true, Surface.Kind.SIDING)
	b.pop()
	if i >= 0:
		Parts.chimney(b, 3.0, 1.6, 2.6, 6.8, 0.9, P.STONE)
	b.shaded(false)
	Suburb._floor(b, Rect2(-3.2, -3.7, 6.4, 7.4))
	City._inner(b, Vector2(-3.2, -0.4), Vector2(3.2, -0.4), 0.0, 2.78, Suburb.PLASTER, [[2.2, 1.2]], P.WHITE)
	b.shaded(true)
	b.lamp(Vector3(0, 2.4, 1.6), 6.0, 0.5)
	b.push(0, -FLOOR, 0)
	match i % 4 if i >= 0 else 4:
		0: Props.lobster_pots(b, -2.4, -6.0, 0.0)
		1: Props.clothes_line(b, 0.0, -7.6)
		2: Props.net_rack(b, 0.4, -6.8, 0.0, NAN, 4.0)
		3: Props.upturned_boat(b, -1.0, -7.0, 90.0, NAN, P.RED)
	b.pop()


## The Drowned Bell: 18 by 14, where the whole village went when the boats were in.
static func _pub(b: PoiBuilder) -> void:
	var tall := 3.8
	b.use(Tier.SHELL)
	b.plinth(Rect2(-9.2, -7.2, 18.4, 14.4), 0.0, P.STONE_LIGHT, P.STONE, 0.5, 0.45)
	_side(b, 18.0, 14.0, tall, P.WHITE, [Parts.doorway(0, 1.7, 2.5, P.NAVY), Parts.clear_window(-6.4, 0.9, 2.2, 1.6), Parts.clear_window(-3.0, 0.9, 2.2, 1.6), Parts.clear_window(3.0, 0.9, 2.2, 1.6), Parts.clear_window(6.4, 0.9, 2.2, 1.6)],
		[Parts.doorway(-5.0, 1.2, 2.2, P.NAVY)], [Parts.clear_window(-3.4, 0.9, 1.8, 1.5)], [Parts.clear_window(-2.0, 0.9, 1.8, 1.5), Parts.clear_window(3.4, 0.9, 1.8, 1.5)], P.NAVY)
	Suburb._lid(b, 18.0, 14.0, tall)
	b.push(0, tall, 0)
	Parts.gable(b, 18.0, 14.0, 5.2, P.SLATE, P.WHITE, P.NAVY, 0.5)
	b.pop()
	Parts.chimney(b, -8.0, 0.4, tall - 0.4, tall + 6.6, 1.2)
	Parts.chimney(b, 7.4, -1.6, tall, tall + 6.4, 1.0)
	b.letter("THE DROWNED BELL", Vector3(0, 3.18, 7.06), 0.62, P.NAVY)
	# The bell itself, on an arm over the door.
	b.bar(Vector3(-1.6, 3.0, 7.0), Vector3(-1.6, 3.0, 8.5), 0.1, 0.1, P.CHARCOAL)
	b.turned([Vector2(0.34, 0), Vector2(0.27, 0.14), Vector2(0.2, 0.4), Vector2(0.06, 0.52), Vector2(0, 0.53)], 12, [P.MUSTARD], Vector3(-1.6, 2.44, 8.3))
	b.shaded(false)
	Suburb._floor(b, Rect2(-8.7, -6.7, 17.4, 13.4), P.TIMBER)
	for k in 5:
		b.box(Vector3(0, tall - 0.24, -5.6 + k * 2.8), Vector3(17.4, 0.24, 0.22), P.TIMBER_DARK)
	for x: float in [-3.6, 3.6]:
		b.block(Vector3(x, tall * 0.5, 0.0), Vector3(0.28, tall, 0.28), P.TIMBER_DARK)
	City._inner(b, Vector2(-8.7, -2.8), Vector2(8.7, -2.8), 0.0, tall - 0.12, Suburb.PLASTER, [[12.7, 1.4]], P.TIMBER_DARK)
	City._inner(b, Vector2(0.4, -6.7), Vector2(0.4, -2.9), 0.0, tall - 0.12, Suburb.PLASTER, [[1.9, 1.3]], P.TIMBER_DARK)
	# The bar along the inner wall, and what is left of its bottles.
	Parts.counter(b, -3.0, -0.7, 8.0, 0.0, P.TIMBER_DARK)
	for level: float in [1.1, 1.6, 2.1]:
		b.box(Vector3(-3.0, level, -2.5), Vector3(7.6, 0.05, 0.36), P.TIMBER)
		for k in 18:
			b.pipe(Vector3(-6.5 + k * 0.41, level + 0.02, -2.5), Vector3(-6.5 + k * 0.41, level + 0.26, -2.5), 0.045, [P.GREEN, P.RUST, P.PANE, P.MUSTARD][(k * 3 + int(level * 10.0)) % 4], 6)
	b.solid_box(Vector3(-3.0, 1.4, -2.55), Vector3(7.6, 2.0, 0.4))
	# The hearth.
	b.block(Vector3(-8.25, 1.0, 0.9), Vector3(0.9, 2.0, 2.6), P.BRICK_DARK)
	b.box(Vector3(-7.78, 0.7, 0.9), Vector3(0.06, 1.0, 1.4), P.CHARCOAL)
	b.box(Vector3(-7.9, 2.06, 0.9), Vector3(0.7, 0.14, 2.9), P.TIMBER_DARK)
	b.shaded(true)
	b.lamp(Vector3(0, 3.0, 3.2), 9.0, 0.7)


## Open at the front so that a barrow can go straight in from the boats: 24 by 14.
static func _market(b: PoiBuilder) -> void:
	var tall := 4.6
	b.use(Tier.SHELL)
	b.plinth(Rect2(-12.2, -7.2, 24.4, 14.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	_side(b, 24.0, 14.0, tall, FOAM, [Parts.gap(-7.6, 5.6, 3.2), Parts.gap(0, 5.6, 3.2), Parts.gap(7.6, 5.6, 3.2)], [Parts.doorway(8.6, 1.4, 2.3, P.WHITE), Parts.clear_window(-2.0, 2.0, 3.0, 1.2), Parts.clear_window(3.0, 2.0, 3.0, 1.2)],
		[Parts.clear_window(1.0, 1.8, 2.4, 1.4)], [Parts.clear_window(1.0, 1.8, 2.4, 1.4)], P.WHITE, SALT)
	Suburb._lid(b, 24.0, 14.0, tall)
	b.push(0, tall, 0)
	Parts.gable(b, 24.0, 14.0, 3.6, P.TEAL, FOAM, P.WHITE, 0.6, true, Surface.Kind.SIDING)
	b.pop()
	b.letter("FISH MARKET", Vector3(0, 3.92, 7.06), 0.86, P.NAVY)
	b.shaded(false)
	City._tiles(b, Rect2(-11.7, -6.7, 23.4, 13.4), 0.0, P.PAVING)
	City._inner(b, Vector2(-11.7, -3.6), Vector2(11.7, -3.6), 0.0, tall - 0.12, SALT, [[4.6, 1.6], [18.0, 1.6]], P.WHITE)
	# Slabs of ice, long melted, and what lay on them.
	for k in 4:
		var x := -9.0 + k * 6.0
		b.block(Vector3(x, 0.42, 0.4), Vector3(3.6, 0.84, 1.3), P.WHITE)
		b.box(Vector3(x, 0.88, 0.4), Vector3(3.4, 0.08, 1.1), P.STEEL)
		for n in 6:
			_fish(b, Vector3(x - 1.4 + n * 0.55, 0.96, 0.4), 80.0 + n * 7.0, [P.STEEL, SHELL_PINK, DUSK][(n + k) % 3])
	for x: float in [-10.6, 10.6]:
		b.block(Vector3(x, 0.5, 4.6), Vector3(1.0, 1.0, 1.0), P.STEEL_DARK)
		b.box(Vector3(x, 1.5, 4.6), Vector3(0.5, 0.6, 0.12), P.WHITE)
	b.shaded(true)
	b.lamp(Vector3(0, 3.8, 1.0), 11.0, 0.7)


## A fish 0.5 long, lying on its side.
static func _fish(b: PoiBuilder, mid: Vector3, yaw: float, tint: Color) -> void:
	b.push(mid.x, mid.y, mid.z, yaw)
	b.box(Vector3(0, 0, 0), Vector3(0.3, 0.05, 0.13), tint)
	b.box(Vector3(0.19, 0, 0), Vector3(0.1, 0.045, 0.09), tint.darkened(0.2))
	b.box(Vector3(-0.2, 0, 0), Vector3(0.14, 0.03, 0.05), tint)
	b.box(Vector3(-0.28, 0, 0), Vector3(0.05, 0.03, 0.16), tint.darkened(0.2))
	b.pop()


## Rope, paint, oilskins and everything else a boat runs out of: 12 by 13.
static func _chandler(b: PoiBuilder) -> void:
	var tall := 3.7
	b.use(Tier.SHELL)
	b.plinth(Rect2(-6.2, -6.7, 12.4, 13.4), 0.0, P.STONE_LIGHT, P.STONE, 0.5, 0.45)
	_side(b, 12.0, 13.0, tall, P.NAVY, [Parts.doorway(0, 1.5, 2.4, P.MUSTARD), Parts.clear_window(-3.5, 0.7, 3.2, 1.9), Parts.clear_window(3.5, 0.7, 3.2, 1.9)], [Parts.doorway(-4.0, 1.2, 2.2, P.MUSTARD)],
		[Parts.clear_window(1.0, 1.2, 1.4, 1.3)], [Parts.clear_window(-1.0, 1.2, 1.4, 1.3)], P.WHITE)
	Suburb._lid(b, 12.0, 13.0, tall)
	b.push(0, tall, 0, 90)
	Parts.gable(b, 13.0, 12.0, 4.4, P.SHAKE, P.NAVY, P.WHITE, 0.4, true, Surface.Kind.SIDING)
	b.pop()
	b.letter("SHIP CHANDLER", Vector3(0, 3.06, 6.56), 0.6, P.WHITE)
	b.shaded(false)
	Suburb._floor(b, Rect2(-5.7, -6.2, 11.4, 12.4), P.TIMBER)
	City._inner(b, Vector2(-5.7, -2.6), Vector2(5.7, -2.6), 0.0, tall - 0.12, Suburb.PLASTER, [[8.4, 1.5]], P.WHITE)
	Parts.counter(b, -2.8, -1.0, 4.0, 0.0, P.TEAL)
	Parts.shelves(b, 5.0, 2.8, 4.2, -90)
	Parts.shelves(b, -5.0, 3.2, 4.2, 90)
	Parts.shelves(b, 1.0, 2.6, 2.6, 0.0)
	for k in 4:
		Props._hoop(b, Vector3(-4.4 + k * 0.9, 2.2, -2.42), 0.3, 0.06, [P.TIMBER_LIGHT, P.WHITE, P.SKY, P.TIMBER_LIGHT][k], Basis(Vector3.RIGHT, PI * 0.5))
	b.shaded(true)
	b.lamp(Vector3(0, 3.0, 2.0), 8.0, 0.6)


## The only employer the cove ever had: 30 by 20, with its office over the vats at the back.
static func _cannery(b: PoiBuilder) -> void:
	var tall := 7.4
	b.use(Tier.SHELL)
	b.plinth(Rect2(-15.2, -10.2, 30.4, 20.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	var high := [Parts.clear_window(-9.0, 4.6, 3.6, 1.8), Parts.clear_window(-3.0, 4.6, 3.6, 1.8), Parts.clear_window(3.0, 4.6, 3.6, 1.8), Parts.clear_window(9.0, 4.6, 3.6, 1.8)]
	_side(b, 30.0, 20.0, tall, P.BRICK, [Parts.gap(-8.0, 5.0, 3.6), Parts.gap(4.0, 5.0, 3.6), Parts.doorway(11.4, 1.4, 2.4, P.TEAL)] + high, [Parts.gap(8.0, 4.0, 3.2), Parts.doorway(-11.0, 1.4, 2.4, P.TEAL)] + high.slice(1),
		[Parts.clear_window(-4.0, 1.4, 3.0, 1.8)], [Parts.clear_window(4.0, 1.4, 3.0, 1.8)], P.WHITE, SALT)
	Suburb._lid(b, 30.0, 20.0, tall)
	for side: float in [-1.0, 1.0]:
		b.push(0, tall, side * 5.0)
		Parts.gable(b, 30.0, 10.0, 3.0, P.STEEL, P.BRICK, P.WHITE, 0.3)
		b.pop()
	b.use(Tier.SKYLINE)
	b.drum(Vector3(11.6, -1.0, -12.2), 1.15, 24.0, P.BRICK_DARK, 14)
	b.drum(Vector3(11.6, 22.0, -12.2), 1.35, 1.0, P.WHITE, 14)
	b.solid_box(Vector3(11.6, 6.0, -12.2), Vector3(2.0, 12.0, 2.0))
	b.use(Tier.SHELL)
	b.letter("COVE PACKING CO", Vector3(0, 6.72, 10.06), 0.96, P.WHITE)
	b.shaded(false)
	City._tiles(b, Rect2(-14.7, -9.7, 29.4, 19.4), 0.0, P.CONCRETE)
	for x: float in [-7.4, 0.0, 7.4]:
		b.block(Vector3(x, tall * 0.5, 0), Vector3(0.34, tall, 0.34), P.STEEL_DARK)
		b.box(Vector3(x, tall - 0.4, 0), Vector3(0.26, 0.5, 19.4), P.STEEL_DARK)
	# The line: cans go down it one behind the other, as they stopped.
	b.block(Vector3(-3.4, 0.86, 4.6), Vector3(15.0, 0.12, 0.8), P.STEEL)
	for k in 6:
		for side: float in [-0.32, 0.32]:
			b.block(Vector3(-10.4 + k * 2.8, 0.4, 4.6 + side), Vector3(0.1, 0.8, 0.1), P.STEEL_DARK)
	for k in 26:
		b.pipe(Vector3(-10.6 + k * 0.55, 0.92, 4.6), Vector3(-10.6 + k * 0.55, 1.08, 4.6), 0.1, P.MUSTARD if k % 5 else P.RED, 8)
	b.block(Vector3(-3.4, 1.3, 4.6), Vector3(1.6, 1.3, 1.2), P.TEAL)
	# Four vats, and pipes from one to the next.
	for k in 4:
		var x := -12.0 + k * 3.8
		b.drum(Vector3(x, 0, -6.6), 1.35, 2.5, P.STEEL, 16)
		b.solid_box(Vector3(x, 1.25, -6.6), Vector3(2.2, 2.5, 2.2))
		b.pipe(Vector3(x, 2.5, -6.6), Vector3(x, 4.2, -6.6), 0.1, P.TEAL, 8)
	b.pipe(Vector3(-12.0, 4.2, -6.6), Vector3(-0.6, 4.2, -6.6), 0.12, P.TEAL, 8)
	# Up to the office.
	var hole := Rect2()
	City._deck(b, Rect2(5.4, -9.7, 9.3, 7.7), hole, LOFT, P.STEEL_DARK, 0.24)
	Suburb._floor(b, Rect2(5.4, -9.7, 9.3, 7.7), P.TIMBER, LOFT)
	Parts.flight(b, Vector3(7.6, 0, 4.0), Vector3(7.6, LOFT, -2.0), 1.4, P.STEEL_DARK, P.STEEL_DARK, 2)
	Parts.rail(b, Vector3(8.5, LOFT, -2.1), Vector3(14.6, LOFT, -2.1), P.MUSTARD, 1.0, 3)
	Parts.rail(b, Vector3(5.45, LOFT, -9.6), Vector3(5.45, LOFT, -2.1), P.MUSTARD, 1.0, 3)
	Parts.rail(b, Vector3(5.45, LOFT, -2.1), Vector3(6.8, LOFT, -2.1), P.MUSTARD, 1.0, 3)
	for spot: Vector2 in [Vector2(5.7, -2.4), Vector2(14.3, -2.4)]:
		b.block(Vector3(spot.x, LOFT * 0.5 - 0.12, spot.y), Vector3(0.24, LOFT - 0.24, 0.24), P.STEEL_DARK)
	City._inner(b, Vector2(9.6, -9.7), Vector2(9.6, -2.3), LOFT, 3.0, SALT, [[5.6, 1.3]], P.WHITE)
	City._inner(b, Vector2(9.7, -2.4), Vector2(14.7, -2.4), LOFT, 3.0, SALT)
	b.shaded(true)
	b.lamp(Vector3(-6, 6.4, 2.0), 14.0, 0.8)
	b.lamp(Vector3(6, 6.4, 4.0), 12.0, 0.7)


## Tarred boards with slats under the ridge, and fish on every pole: 9 by 9.
static func _smokery(b: PoiBuilder) -> void:
	var tall := 3.6
	b.use(Tier.SHELL)
	b.plinth(Rect2(-4.7, -4.7, 9.4, 9.4), 0.0, P.STONE_LIGHT, P.STONE, 0.5, 0.45)
	_side(b, 9.0, 9.0, tall, TARRED, [Parts.gap(0, 2.4, 2.6)], [Parts.doorway(2.4, 1.2, 2.2, P.RED)], [], [], P.TIMBER, P.SHAKE)
	b.push(0, tall, 0, 90)
	Parts.gable(b, 9.0, 9.0, 4.4, P.SHAKE, TARRED, P.TIMBER, 0.3, true, Surface.Kind.SIDING)
	b.pop()
	b.use(Tier.SKYLINE)
	b.block(Vector3(0, tall + 4.5, 0), Vector3(1.5, 1.4, 6.0), TARRED)
	b.push(0, tall + 5.2, 0, 90)
	Parts.gable(b, 6.2, 1.7, 0.7, P.SHAKE, TARRED, P.TIMBER, 0.2, false)
	b.pop()
	b.use(Tier.SHELL)
	b.letter("SMOKEHOUSE", Vector3(0, 3.0, 4.56), 0.54, P.WHITE)
	b.shaded(false)
	City._tiles(b, Rect2(-4.2, -4.2, 8.4, 8.4), 0.0, P.PAVING)
	for x: float in [-3.0, 3.0]:
		b.block(Vector3(x, 0.3, 0.4), Vector3(1.6, 0.6, 3.6), P.BRICK_DARK)
		b.box(Vector3(x, 0.62, 0.4), Vector3(1.2, 0.06, 3.2), P.CHARCOAL)
	for y: float in [2.5, 3.2]:
		for x: float in [-3.4, -2.6, 2.6, 3.4]:
			b.box(Vector3(x, y, 0.4), Vector3(0.06, 0.06, 7.4), P.TIMBER)
			for k in 9:
				b.box(Vector3(x, y - 0.24, -2.6 + k * 0.75), Vector3(0.06, 0.42, 0.14), [P.RUST, P.MUSTARD, P.TIMBER_LIGHT][(k + int(y * 10.0)) % 3])
	b.shaded(true)
	b.lamp(Vector3(0, 2.9, 0), 6.0, 0.5)


## The builder's shed, open to the slip, with the last boat still in its frame: 14 by 20.
static func _boatyard(b: PoiBuilder) -> void:
	var tall := 6.0
	b.use(Tier.SHELL)
	b.plinth(Rect2(-7.2, -10.2, 14.4, 20.8), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	_side(b, 14.0, 20.0, tall, P.RED, [Parts.gap(0, 8.0, 5.0)], [Parts.gap(-3.6, 3.0, 2.8), Parts.clear_window(3.0, 1.4, 3.0, 1.6)],
		[Parts.clear_window(-5.0, 1.6, 2.6, 1.6), Parts.clear_window(1.0, 1.6, 2.6, 1.6)], [Parts.clear_window(5.0, 1.6, 2.6, 1.6), Parts.clear_window(-1.0, 1.6, 2.6, 1.6)], P.WHITE, P.TIMBER_LIGHT)
	Suburb._lid(b, 14.0, 20.0, tall)
	b.push(0, tall, 0, 90)
	Parts.gable(b, 20.0, 14.0, 4.0, P.STEEL, P.RED, P.WHITE, 0.5, true, Surface.Kind.SIDING)
	b.pop()
	b.letter("BOATYARD", Vector3(0, 5.5, 10.06), 0.76, P.WHITE)
	b.shaded(false)
	City._tiles(b, Rect2(-6.7, -9.7, 13.4, 19.4), 0.0, P.CONCRETE_DARK)
	b.push(0, 0.7, -1.4)
	Props.hull_of(b, 9.0, 3.0, 1.7, P.TIMBER_LIGHT, P.TIMBER, false)
	b.solid_box(Vector3(0, 0.6, -0.4), Vector3(2.5, 2.4, 7.4))
	b.pop()
	for z: float in [-4.4, -1.4, 1.6]:
		b.block(Vector3(0, 0.34, z), Vector3(2.6, 0.68, 0.3), P.TIMBER_DARK)
		for side: float in [-1.0, 1.0]:
			b.bar(Vector3(side * 2.2, 0.02, z), Vector3(side * 1.36, 1.7, z), 0.14, 0.14, P.TIMBER_DARK)
	b.block(Vector3(6.1, 0.46, 2.0), Vector3(1.0, 0.92, 6.0), P.TIMBER)
	for k in 5:
		b.box(Vector3(-6.2, 0.2 + k * 0.1, -4.4), Vector3(0.7, 0.08, 5.0 - k * 0.3), P.TIMBER_LIGHT)
	b.solid_box(Vector3(-6.2, 0.35, -4.4), Vector3(0.7, 0.7, 5.0))
	b.shaded(true)
	b.lamp(Vector3(0, 5.2, 2.0), 12.0, 0.8)
