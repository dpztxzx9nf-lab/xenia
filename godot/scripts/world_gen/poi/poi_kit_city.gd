class_name PoiKitCity
extends RefCounted
## Kelp Bay City: four full blocks round a crossing of two avenues, a ring street, and one row
## of buildings on its far side. Blocks are 66 metres square, near Portland's, so the next corner is
## always close and the tall buildings stand in the middle, as they do where land is dear.
##
## The ground floors are real and so is every floor there are stairs to. What is above those is a
## solid block with its windows drawn on: nobody can get there, and a tower costs what a shed does.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Parts := preload("res://scripts/world_gen/poi/poi_parts.gd")

const ROAD := 0.04  # The streets lie this far over the pad,
const KERB := 0.16  # and the pavements this far.
const STOREY := 3.6
const DECK := 0.3  # How thick a floor is.

## The streets, then the pavements, from the middle of the pad. live_places.gd stands people on them.
const STREETS := Rect2(-91, -91, 182, 182)
const BLOCKS: Array[Rect2] = [
	Rect2(-76, -76, 66, 66), Rect2(10, -76, 66, 66), Rect2(-76, 10, 66, 66), Rect2(10, 10, 66, 66),
	Rect2(-76, -132, 66, 40), Rect2(10, -132, 66, 40), Rect2(92, -76, 40, 66), Rect2(92, 10, 40, 66),
	Rect2(10, 92, 66, 40), Rect2(-76, 92, 66, 40), Rect2(-132, 10, 40, 66), Rect2(-132, -76, 40, 66),
]
## The avenues run on past the ring, to the roads out of town or to a barricade.
const STUBS: Array[Rect2] = [Rect2(-134, -9, 43, 18), Rect2(91, -9, 43, 18), Rect2(-9, -134, 18, 43), Rect2(-9, 91, 18, 43)]

const GLASS: Array[Color] = [Color("566b74"), Color("637b85"), Color("4b5f69"), Color("748d96")]
const GLOOM := Color("2b3338")  # A room with nothing in it.

## How the side of a tower is made.
enum Face { PUNCHED, PIERS, RIBBON }


## How far over the pad a foot rests here, in metres from the middle, or 0 off the paving.
static func paving_at(x: float, z: float) -> float:
	if absf(x) > 134.0 or absf(z) > 134.0:
		return 0.0
	var at := Vector2(x, z)
	for block in BLOCKS:
		if block.has_point(at):
			return KERB
	if STREETS.has_point(at):
		return ROAD
	for stub in STUBS:
		if stub.has_point(at):
			return ROAD
	return 0.0


static func kelp_bay_city(b: PoiBuilder) -> void:
	_streets(b)
	b.group(&"Hospital")
	b.push(-43, KERB, -61, 0)
	hospital(b)
	b.pop()
	b.group(&"Bank")
	b.push(55, KERB, -55, 0)
	bank(b)
	b.pop()
	b.group(&"Offices")
	b.push(26, KERB, -58, -90)
	offices(b)
	b.pop()
	_square(b)
	b.group(&"Site")
	b.push(42, KERB, 44, 0)
	unfinished(b)
	b.pop()
	_park(b)
	b.group(&"Police")
	b.push(43, KERB, -113, 0)
	police(b)
	b.pop()
	b.group(&"BayView")
	b.push(-26, KERB, -112, 0)
	flats(b, 27.0, 17.0, 8, "BAY VIEW", P.BRICK, P.STONE_LIGHT, P.NAVY)
	b.pop()
	b.group(&"Alder")
	b.push(-59, KERB, -112, 0)
	flats(b, 27.0, 17.0, 6, "ALDER COURT", P.CREAM, P.WHITE, P.GREEN)
	b.pop()
	b.group(&"Department")
	b.push(114, KERB, -43, -90)
	department_store(b)
	b.pop()
	b.group(&"Garage")
	b.push(-112, KERB, -43, 90)
	garage(b)
	b.pop()
	b.group(&"EastShops")
	var shops: Array[Array] = [
		[106.0, 18.5, -90.0, 2, "PHARMACY", P.WHITE, P.STONE_LIGHT, P.GREEN], [106.0, 34.0, -90.0, 3, "HARDWARE", P.BRICK, P.STONE_LIGHT, P.NAVY],
		[106.0, 49.5, -90.0, 2, "BOOKS", P.MUSTARD, P.CREAM, P.BRICK_DARK], [106.0, 65.0, -90.0, 4, "CORNER MART", P.BRICK_DARK, P.CREAM, P.RED]]
	for shop in shops:
		b.push(shop[0], KERB, shop[1], shop[2])
		store(b, 14.8, 16.0, shop[3], shop[4], shop[5], shop[6], shop[7])
		b.pop()
	b.group(&"WestShops")
	for shop: Array in [[-107.0, 52.0, 3, "GUN AND PAWN", P.BRICK, P.CREAM, P.CHARCOAL], [-107.0, 67.5, 2, "CAFE", P.SAGE, P.WHITE, P.BRICK_DARK]]:
		b.push(shop[0], KERB, shop[1], 90)
		store(b, 14.8, 16.0, shop[2], shop[3], shop[4], shop[5], shop[6])
		b.pop()
	b.group(&"Harbour")
	b.push(-108, KERB, 27, 90)
	flats(b, 27.0, 17.0, 7, "HARBOUR HOUSE", P.BRICK_DARK, P.CREAM, P.MUSTARD)
	b.pop()
	b.group(&"Hotel")
	b.push(-27, KERB, 112, 180)
	hotel(b)
	b.pop()
	b.group(&"CityDiner")
	b.push(-60, KERB, 106, 180)
	PoiKitTown.diner(b, "BAY DINER")
	b.pop()
	b.group(&"FireHouse")
	b.push(60, KERB, 112, 180)
	fire_house(b)
	b.pop()
	b.group(&"CityGas")
	b.push(29, KERB - PoiKitTown.FLOOR, 109, 180)
	PoiKitTown.gas_station(b, "BAY FUEL", P.TEAL)
	b.pop()
	_street_things(b)


# The ground

static func _streets(b: PoiBuilder) -> void:
	b.group(&"Streets")
	b.yard(STREETS, ROAD, P.ASPHALT, P.CONCRETE_DARK, 0.4, 0.6)
	for stub in STUBS:
		b.yard(stub, ROAD, P.ASPHALT, P.CONCRETE_DARK, 0.4, 0.6)
	b.group(&"Pavements")
	# The corners beyond the ring were never built on.
	for x: float in [-111.0, 111.0]:
		for z: float in [-111.0, 111.0]:
			for k in 3:
				var spot := Vector2(x, z) + Vector2.from_angle(k * 2.4 + x) * (4.0 + k * 2.6)
				Parts.tree(b, spot.x, spot.y, 0.9 + 0.12 * k)
	for block in BLOCKS:
		b.yard(block, KERB, P.PAVING, P.CONCRETE, 0.4, 0.22)
	var was := b.use(Tier.DETAIL)
	var y := ROAD + 0.012
	# Lane lines, a stop line and a crossing at every arm of every junction.
	for turn in 4:
		b.push(0, 0, 0, turn * 90.0)
		for part: Array in [[14.0, 72.0], [96.0, 130.0]]:
			var x: float = part[0]
			while x < part[1]:
				b.face(_flat(x, -0.09, 3.0, 0.18, y), Vector3(x, -9, 0), P.MUSTARD)
				x += 6.0
		for x: float in [-72.0, -58.0, -44.0, -30.0, 16.0, 30.0, 44.0, 58.0, 72.0]:
			b.face(_flat(x, 83.9, 3.0, 0.16, y), Vector3(x, -9, 0), P.WHITE)
		_zebra(b, 11.8, 0.0, 18.0, y)
		_zebra(b, 73.4, 0.0, 18.0, y)
		_zebra(b, 11.8, 84.0, 14.0, y)
		_zebra(b, 11.8, -84.0, 14.0, y)
		b.pop()
	b.use(was)


static func _flat(x: float, z: float, wide: float, deep: float, y: float) -> Array[Vector3]:
	return [Vector3(x, y, z), Vector3(x + wide, y, z), Vector3(x + wide, y, z + deep), Vector3(x, y, z + deep)]


## Bars across a street that runs along x, `wide` from kerb to kerb.
static func _zebra(b: PoiBuilder, x: float, z: float, wide: float, y: float) -> void:
	var bars := floori(wide / 1.2)
	for k in bars:
		b.face(_flat(x, z - wide * 0.5 + 0.35 + k * 1.2, 2.4, 0.55, y), Vector3(x, -9, z), P.WHITE)


# What every building here is made of

## Cells of a floor: everything in `all` but the hole. Solid, its top at `top`.
static func _deck(b: PoiBuilder, all: Rect2, hole: Rect2, top: float, tint: Color, thick := DECK) -> void:
	var parts: Array[Rect2] = [all]
	if hole.has_area():
		parts = [Rect2(all.position.x, all.position.y, all.size.x, hole.position.y - all.position.y),
			Rect2(all.position.x, hole.end.y, all.size.x, all.end.y - hole.end.y),
			Rect2(all.position.x, hole.position.y, hole.position.x - all.position.x, hole.size.y),
			Rect2(hole.end.x, hole.position.y, all.end.x - hole.end.x, hole.size.y)]
	for part in parts:
		if part.size.x > 0.02 and part.size.y > 0.02:
			var mid := part.get_center()
			b.block(Vector3(mid.x, top - thick * 0.5, mid.y), Vector3(part.size.x, thick, part.size.y), tint)


## A floor's covering, which only shows.
static func _tiles(b: PoiBuilder, area: Rect2, y: float, tint: Color, made := PoiBuilder.GUESS) -> void:
	var was := b.use(Tier.DETAIL)
	var plain := b.clad(made)
	b.face(_flat(area.position.x, area.position.y, area.size.x, area.size.y, y + 0.012), Vector3(area.position.x, y - 9.0, area.position.y), tint)
	b.clad(plain)
	b.use(was)


## The underside of a floor, plastered.
static func _ceiling(b: PoiBuilder, area: Rect2, y: float, tint: Color) -> void:
	var was := b.use(Tier.DETAIL)
	var plain := b.clad(Surface.Kind.PLAIN)
	b.face(_flat(area.position.x, area.position.y, area.size.x, area.size.y, y - 0.012), Vector3(area.position.x, y + 9.0, area.position.y), tint)
	b.clad(plain)
	b.use(was)


## An inside wall from one spot to another, with openings to walk through: [how far along, how wide].
static func _inner(b: PoiBuilder, from: Vector2, to: Vector2, y: float, tall: float, tint: Color, ways: Array = [], frame := P.STEEL_DARK) -> void:
	var was := b.use(Tier.DETAIL)
	var plain := b.clad(Surface.Kind.PLAIN)
	var long := from.distance_to(to)
	var home: Array = b.home if tint == PoiKitSuburb.PLASTER else []
	if not home.is_empty():
		tint = home[0]
	b.push((from.x + to.x) * 0.5, y, (from.y + to.y) * 0.5, -rad_to_deg((to - from).angle()))
	var at := 0.0
	for way: Array in ways + [[long + 1.0, 2.0]]:
		var end: float = minf(way[0] - way[1] * 0.5, long)
		if end - at > 0.02:
			b.block(Vector3((at + end - long) * 0.5, tall * 0.5, 0), Vector3(end - at, tall, 0.2), tint)
			b.box(Vector3((at + end - long) * 0.5, 0.07, 0), Vector3(end - at, 0.14, 0.24), tint.darkened(0.3))
			if not home.is_empty():
				b.clad(Surface.Kind.WOOD if home[1] == P.TIMBER or home[1] == P.TIMBER_LIGHT else Surface.Kind.PLAIN)
				b.box(Vector3((at + end - long) * 0.5, PoiKitSuburb.RAIL * 0.5 + 0.07, 0), Vector3(end - at + 0.004, PoiKitSuburb.RAIL - 0.14, 0.212), home[1])
				b.clad(Surface.Kind.PLAIN)
				b.box(Vector3((at + end - long) * 0.5, PoiKitSuburb.RAIL, 0), Vector3(end - at + 0.004, 0.07, 0.25), P.WHITE)
		if way[0] < long:
			var x: float = way[0] - long * 0.5
			b.block(Vector3(x, (tall + 2.5) * 0.5, 0), Vector3(way[1], tall - 2.5, 0.2), tint)
			for side: float in [-1.0, 1.0]:
				b.box(Vector3(x + side * (way[1] * 0.5 + 0.02), 1.27, 0), Vector3(0.12, 2.54, 0.28), frame)
			b.box(Vector3(x, 2.53, 0), Vector3(way[1] + 0.16, 0.1, 0.28), frame)
		at = way[0] + way[1] * 0.5
	b.pop()
	b.clad(plain)
	b.use(was)


## The windows of floors that cannot be reached, on a wall that faces +z at z = 0. Every pane is a
## little different: most hold the sky, some rooms are dark, a few are boarded up, fewer still lit.
static func _windows(b: PoiBuilder, wide: float, from: float, floors: int, each: Vector2, across: int, sill: float, dice: int, storey := STOREY) -> void:
	for n in floors:
		var y := from + n * storey + sill
		for k in across:
			var x := lerpf(-wide * 0.5, wide * 0.5, (k + 0.5) / across)
			var luck := posmod(hash(Vector3i(dice, n, k)), 100)
			var spots: Array[Vector3] = [Vector3(x - each.x * 0.5, y, 0.03), Vector3(x + each.x * 0.5, y, 0.03), Vector3(x + each.x * 0.5, y + each.y, 0.03), Vector3(x - each.x * 0.5, y + each.y, 0.03)]
			if luck < 3:
				b.skin = Coat.GLOW
				b.face(spots, Vector3(x, y, -5), P.PANE_WARM)
				b.skin = Coat.MATTE
			elif luck < 40:
				b.face(spots, Vector3(x, y, -5), GLOOM.lightened((luck % 5) * 0.02))
			elif luck < 45 and each.x < 2.6:
				b.face(spots, Vector3(x, y, -5), P.TIMBER_DARK)
				var was := b.use(Tier.DETAIL)
				for row in 3:
					b.box(Vector3(x, y + each.y * (row + 0.5) / 3.0, 0.07), Vector3(each.x + 0.24, 0.3, 0.05), P.TIMBER_LIGHT if row % 2 else P.TIMBER, Basis(Vector3.BACK, 0.05 * (row - 1)))
				b.use(was)
			else:
				b.skin = Coat.PANE if luck < 58 else Coat.MATTE
				b.face(spots, Vector3(x, y, -5), GLASS[luck % GLASS.size()])
				b.skin = Coat.MATTE


## One side of a tower over its ground floor.
static func _side(b: PoiBuilder, wide: float, from: float, floors: int, how: Face, tint: Color, trim: Color, dice: int, storey := STOREY) -> void:
	var tall := floors * storey
	match how:
		Face.PUNCHED:
			var across := maxi(roundi(wide / 3.1), 2)
			_windows(b, wide, from, floors, Vector2(1.45, 1.9), across, 0.95, dice, storey)
			var was := b.use(Tier.DETAIL)
			for n in floors:
				for k in across:
					var x := lerpf(-wide * 0.5, wide * 0.5, (k + 0.5) / across)
					b.box(Vector3(x, from + n * storey + 0.87, 0.08), Vector3(1.75, 0.16, 0.24), trim)
					b.box(Vector3(x, from + n * storey + 2.97, 0.05), Vector3(1.75, 0.24, 0.14), trim)
			b.use(was)
			for n in range(0, floors, 3):
				b.box(Vector3(0, from + n * storey + 0.08, 0.08), Vector3(wide + 0.2, 0.26, 0.3), trim)
		Face.PIERS:
			var bays := maxi(roundi(wide / 3.4), 2)
			var each := wide / bays
			_windows(b, wide, from, floors, Vector2(each - 0.8, storey - 1.05), bays, 0.9, dice, storey)
			for k in bays + 1:
				b.box(Vector3(-wide * 0.5 + k * each, from + tall * 0.5, 0.16), Vector3(0.8, tall, 0.5), trim)
			for n in floors:
				b.box(Vector3(0, from + n * storey + 0.42, 0.06), Vector3(wide, 0.86, 0.2), tint)
		Face.RIBBON:
			var panes := maxi(roundi(wide / 3.2), 2)
			_windows(b, wide, from, floors, Vector2(wide / panes, 2.2), panes, 1.05, dice, storey)
			for n in floors:
				b.box(Vector3(0, from + n * storey + 0.5, 0.12), Vector3(wide + 0.24, 1.0, 0.3), tint)
			var was := b.use(Tier.DETAIL)
			for k in panes * 2 + 1:
				b.box(Vector3(lerpf(-wide * 0.5, wide * 0.5, k / (panes * 2.0)), from + tall * 0.5, 0.07), Vector3(0.08, tall, 0.12), trim)
			b.use(was)


## All the floors nobody can reach, as one block with four drawn sides.
static func _mass(b: PoiBuilder, wide: float, deep: float, from: float, floors: int, how: Face, tint: Color, trim: Color, dice: int, storey := STOREY) -> void:
	if floors < 1:
		return
	var tall := floors * storey
	var was := b.use(Tier.SKYLINE)
	var plain := b.clad(Parts.wall_kind(tint) if how == Face.PUNCHED else Surface.Kind.PLAIN)
	b.block(Vector3(0, from + tall * 0.5, 0), Vector3(wide, tall, deep), tint)
	b.use(Tier.SHELL)
	b.clad(Surface.Kind.PLAIN)
	for side in 4:
		b.push(0, 0, 0, side * 90.0)
		b.push(0, 0, (deep if side % 2 == 0 else wide) * 0.5)
		_side(b, wide if side % 2 == 0 else deep, from, floors, how, tint, trim, dice * 7 + side, storey)
		b.pop()
		b.pop()
	b.clad(plain)
	b.use(was)


## A flat roof with a wall round it. `gap` is a way through the wall: [side, from the middle, wide].
static func _roof(b: PoiBuilder, wide: float, deep: float, y: float, tint: Color, trim: Color, gap: Array = [], tall := 1.05, plant := true) -> void:
	b.push(0, y, 0)
	b.box(Vector3(0, 0.02, 0), Vector3(wide - 0.5, 0.06, deep - 0.5), P.CONCRETE_DARK)
	for side in 4:
		var long := wide if side % 2 == 0 else deep - 0.6
		var runs: Array[Vector2] = [Vector2(-long * 0.5, long * 0.5)]
		if not gap.is_empty() and gap[0] == side:
			runs = [Vector2(-long * 0.5, gap[1] - gap[2] * 0.5), Vector2(gap[1] + gap[2] * 0.5, long * 0.5)]
		b.push(0, 0, 0, side * 90.0)
		var out := (deep if side % 2 == 0 else wide) * 0.5
		for run in runs:
			if run.y - run.x > 0.05:
				b.block(Vector3((run.x + run.y) * 0.5, tall * 0.5, out - 0.15), Vector3(run.y - run.x, tall, 0.3), tint)
				b.box(Vector3((run.x + run.y) * 0.5, tall + 0.05, out - 0.13), Vector3(run.y - run.x + 0.16, 0.14, 0.5), trim)
		b.pop()
	if plant:
		Parts.roof_box(b, Vector3(wide * 0.22, 0.05, -deep * 0.2))
		Parts.roof_box(b, Vector3(wide * 0.22, 0.05, deep * 0.12))
		Parts.roof_vent(b, Vector3(-wide * 0.3, 0.05, deep * 0.2))
	b.pop()


## The outer walls of floors with an inside. They show from as far off as what stands on them.
static func _walls(b: PoiBuilder, wide: float, deep: float, tall: float, tint: Color, front: Array, back: Array, right: Array, left: Array, trim: Color, made := PoiBuilder.GUESS) -> void:
	var was := b.use(Tier.SKYLINE)
	Parts.walls(b, wide, deep, tall, tint, front, back, right, left, trim, made)
	b.use(was)


## Iron stairs up the outside of a building, from its yard to its roof. Against a wall that faces +z.
static func _fire_escape(b: PoiBuilder, x: float, z: float, top: float) -> void:
	var flights := maxi(roundi(top / 6.6), 1) * 2
	b.push(x, 0, z + 0.12)
	Parts.stair_tower(b, flights, top, 0.0, P.STEEL_DARK, P.CHARCOAL)
	b.pop()


## How far along the wall, from the middle of those stairs, their last landing meets the roof.
static func _landing(top: float) -> float:
	var flights := maxi(roundi(top / 6.6), 1) * 2
	return -(top / flights / Parts.STAIR * 0.5 + 0.7)


static func _name(b: PoiBuilder, title: String, mid: Vector3, tall: float, tint: Color, board := Color.TRANSPARENT, lit := false) -> void:
	var was := b.use(Tier.DETAIL)
	if board.a > 0.0:
		b.box(mid + Vector3(0, 0, 0.08), Vector3(title.length() * tall * 0.92 + tall, tall * 1.7, 0.16), board)
		mid.z += 0.17
	b.letter(title, mid, tall, tint, lit)
	b.use(was)


## A flat canopy over a door, hung on two rods.
static func _canopy(b: PoiBuilder, x: float, y: float, z: float, wide: float, out: float, tint: Color) -> void:
	b.block(Vector3(x, y, z + out * 0.5), Vector3(wide, 0.22, out), tint)
	var was := b.use(Tier.DETAIL)
	b.box(Vector3(x, y, z + out), Vector3(wide + 0.1, 0.3, 0.1), P.STEEL_DARK)
	for side: float in [-1.0, 1.0]:
		b.bar(Vector3(x + side * wide * 0.4, y + 0.1, z + out - 0.3), Vector3(x + side * wide * 0.4, y + 1.3, z + 0.03), 0.05, 0.05, P.STEEL_DARK)
	b.skin = Coat.GLOW
	b.box(Vector3(x, y - 0.12, z + out * 0.5), Vector3(wide * 0.6, 0.04, 0.3), P.WARM)
	b.skin = Coat.MATTE
	b.use(was)


# The buildings. Fronts face +z and floors are at y = 0.

const HOSPITAL := Vector2(54, 18)
const WARD := 4.4  # The upper floor of the hospital, level with the roof of its emergency wing.

## Two floors of wards under four more, and an emergency wing in front with the helipad on its roof.
static func hospital(b: PoiBuilder) -> void:
	var wide := HOSPITAL.x
	var deep := HOSPITAL.y
	var tall := WARD * 2.0
	var front := [Parts.doorway(-14, 2.2, 2.6, P.TEAL), Parts.gap(13, 4.0, 3.0), {"kind": &"doorway", "at": Rect2(12.2, WARD, 1.6, 2.4), "tint": P.TEAL}]
	for x: float in [-23.5, -19.0, -9.0, -4.5]:
		front.append(Parts.clear_window(x, 0.9, 2.6, 2.0))
	for x: float in [-23.5, -19.0, -14.0, -9.0, -4.5, 4.5, 8.5, 17.5, 22.5]:
		front.append(Parts.clear_window(x, WARD + 0.9, 2.6, 1.9))
	_walls(b, wide, deep, tall, P.WHITE, front, [Parts.door(22, 1.3, 2.3, P.STEEL, &"steel")], [Parts.clear_window(5.4, WARD + 0.9, 2.4, 1.9)], [Parts.clear_window(-5.4, 0.9, 2.4, 1.9), Parts.clear_window(-5.4, WARD + 0.9, 2.4, 1.9)], P.STEEL, Surface.Kind.STUCCO)
	var hole := Rect2(-7.4, -8.7, 6.9, 2.0)
	_deck(b, Rect2(-wide * 0.5 + 0.3, -deep * 0.5 + 0.3, wide - 0.6, deep - 0.6), hole, WARD, P.CONCRETE)
	_tiles(b, Rect2(-wide * 0.5 + 0.3, -deep * 0.5 + 0.3, wide - 0.6, deep - 0.6), 0.0, P.CREAM.lightened(0.2), Surface.Kind.SLABS)
	for part: Rect2 in [Rect2(-26.7, -6.7, 53.4, 15.4), Rect2(-26.7, -8.7, 19.3, 2.0), Rect2(-0.5, -8.7, 27.2, 2.0)]:
		_tiles(b, part, WARD, P.CREAM.lightened(0.2), Surface.Kind.SLABS)
		_ceiling(b, part, WARD - DECK, P.WHITE)
	Parts.flight(b, Vector3(-0.9, 0, -7.7), Vector3(-7.0, WARD, -7.7), 1.8, P.STEEL, P.STEEL_DARK, 1)
	Parts.rail(b, Vector3(-7.4, WARD, -6.65), Vector3(-0.5, WARD, -6.65), P.STEEL_DARK)
	Parts.rail(b, Vector3(-0.45, WARD, -8.6), Vector3(-0.45, WARD, -6.65), P.STEEL_DARK)
	# Rooms along the back on both floors, off a corridor, and the front hall downstairs.
	var paint := Color("c6d8d2")
	for floor_at: float in [0.0, WARD]:
		var high := WARD - DECK
		_inner(b, Vector2(-26.7, -1.4), Vector2(-8.4, -1.4), floor_at, high, paint, [[4.5, 1.7], [13.7, 1.7]])
		_inner(b, Vector2(0.6, -1.4), Vector2(26.7, -1.4), floor_at, high, paint, [[4.0, 1.7], [12.8, 1.7], [22.0, 1.7]])
		for x: float in [-17.6, -8.4, 0.6, 9.2, 17.8]:
			_inner(b, Vector2(x, -8.7), Vector2(x, -1.3), floor_at, high, paint)
	for x: float in [-17.6, 1.8, 19.6]:
		_inner(b, Vector2(x, 2.6), Vector2(x, 8.7), WARD, WARD - DECK, paint)
	_inner(b, Vector2(20.0, 1.6), Vector2(20.0, 8.7), 0.0, WARD - DECK, paint)
	_inner(b, Vector2(20.0, 1.6), Vector2(26.7, 1.6), 0.0, WARD - DECK, paint, [[3.4, 1.7]])
	_mass(b, wide, deep, tall, 4, Face.RIBBON, P.WHITE, P.STEEL_DARK, 11)
	_roof(b, wide, deep, tall + 4 * STOREY, P.WHITE, P.STEEL)
	# A lift tower that carries the cross, seen from far down both avenues.
	var was := b.use(Tier.SKYLINE)
	var top := tall + 4 * STOREY
	b.block(Vector3(-14, top + 2.6, -3), Vector3(9, 5.2, 7), P.TEAL)
	b.skin = Coat.GLOW
	for side in 2:
		b.push(-14, top + 2.7, -3, side * 180.0)
		b.box(Vector3(0, 0, 3.55), Vector3(3.6, 1.1, 0.12), P.RED)
		b.box(Vector3(0, 0, 3.55), Vector3(1.1, 3.6, 0.12), P.RED)
		b.pop()
	b.skin = Coat.MATTE
	b.use(was)
	_name(b, "KELP BAY HOSPITAL", Vector3(4.0, tall + 0.52, deep * 0.5 + 0.3), 0.9, P.NAVY, P.WHITE)
	_canopy(b, -14, 3.3, deep * 0.5, 7.0, 3.0, P.TEAL)
	# The emergency wing.
	b.push(13, 0, deep * 0.5 + 8.5)
	var w := 24.0
	var d := 17.0
	var doors := [Parts.doorway(-3.4, 2.4, 2.7, P.RED), Parts.doorway(3.4, 2.4, 2.7, P.RED)]
	for x: float in [-9.0, 9.0]:
		doors.append(Parts.clear_window(x, 0.9, 3.6, 2.0))
	_walls(b, w, d, WARD - DECK, P.WHITE, doors, [Parts.gap(0, 4.0, 3.0)], [Parts.clear_window(0, 0.9, 3.0, 2.0)], [Parts.clear_window(0, 0.9, 3.0, 2.0)], P.STEEL, Surface.Kind.STUCCO)
	b.solid_box(Vector3(0, 0.01, 0), Vector3(w - 0.6, 0.02, d - 0.6))
	_tiles(b, Rect2(-w * 0.5 + 0.3, -d * 0.5, w - 0.6, d - 0.3), 0.0, P.CREAM.lightened(0.2), Surface.Kind.SLABS)
	# Its back wall has the same gap as the ward's own wall behind it.
	_deck(b, Rect2(-w * 0.5, -d * 0.5, w, d), Rect2(), WARD, P.CONCRETE)
	_ceiling(b, Rect2(-w * 0.5 + 0.3, -d * 0.5, w - 0.6, d - 0.3), WARD - DECK, P.WHITE)
	b.box(Vector3(0, WARD - 0.3, d * 0.5 + 0.06), Vector3(w + 0.2, 1.0, 0.2), P.RED)
	_name(b, "EMERGENCY", Vector3(0, WARD - 0.3, d * 0.5 + 0.18), 0.62, P.WHITE, Color.TRANSPARENT, true)
	Parts.counter(b, -6.6, -1.0, 6.0, 0.0, P.TEAL)
	b.lamp(Vector3(0, 3.6, 2), 12.0, 0.9, Color("dff3ff"))
	for side: Array in [[Vector3(-w * 0.5 + 0.1, WARD, -d * 0.5 + 0.1), Vector3(-w * 0.5 + 0.1, WARD, d * 0.5 - 0.1)], [Vector3(-w * 0.5 + 0.1, WARD, d * 0.5 - 0.1), Vector3(w * 0.5 - 0.1, WARD, d * 0.5 - 0.1)], [Vector3(w * 0.5 - 0.1, WARD, d * 0.5 - 0.1), Vector3(w * 0.5 - 0.1, WARD, -d * 0.5 + 0.1)]]:
		Parts.rail(b, side[0], side[1], P.STEEL_DARK)
	was = b.use(Tier.DETAIL)
	b.turned([Vector2(6.6, WARD + 0.005), Vector2(6.6, WARD + 0.03), Vector2(0, WARD + 0.03)], 32, [P.CHARCOAL], Vector3(0, 0, 0.6))
	b.turned([Vector2(6.2, WARD + 0.045), Vector2(5.8, WARD + 0.045)], 32, [P.MUSTARD], Vector3(0, 0, 0.6))
	for x: float in [-1.6, 1.6]:
		b.box(Vector3(x, WARD + 0.04, 0.6), Vector3(0.7, 0.03, 5.0), P.WHITE)
	b.box(Vector3(0, WARD + 0.04, 0.6), Vector3(2.6, 0.03, 0.7), P.WHITE)
	b.skin = Coat.GLOW
	for k in 12:
		var way := Vector2.from_angle(TAU * k / 12.0) * 6.9
		b.box(Vector3(way.x, WARD + 0.1, way.y + 0.6), Vector3(0.2, 0.18, 0.2), Color("8dff9c"))
	b.skin = Coat.MATTE
	b.use(was)
	b.block(Vector3(0, 3.5, d * 0.5 + 3.2), Vector3(17.0, 0.3, 6.2), P.WHITE)
	b.box(Vector3(0, 3.5, d * 0.5 + 6.3), Vector3(17.1, 0.44, 0.14), P.RED)
	for x: float in [-7.6, 7.6]:
		b.block(Vector3(x, 1.7, d * 0.5 + 5.6), Vector3(0.4, 3.4, 0.4), P.STEEL)
	b.pop()


const BANK := 26.0

## Twenty floors that step in near the top: the tallest thing for miles, with a red light on it. The
## hall below is two floors high, and the vault at the back stands open.
static func bank(b: PoiBuilder) -> void:
	var hall := 7.4
	var front := [Parts.doorway(-1.5, 2.2, 2.9, P.NAVY), Parts.doorway(1.5, 2.2, 2.9, P.NAVY)]
	for x: float in [-9.6, -5.8, 5.8, 9.6]:
		front.append(Parts.clear_window(x, 0.8, 2.6, 4.4))
	var side := []
	for x: float in [-1.0, 4.0, 9.0]:
		side.append(Parts.clear_window(x, 0.8, 2.6, 4.4))
	var other := []
	for x: float in [-9.0, -4.0, 1.0]:
		other.append(Parts.clear_window(x, 0.8, 2.6, 4.4))
	_walls(b, BANK, BANK, hall, P.STONE_LIGHT, front, [], other, side, P.CHARCOAL, Surface.Kind.FORMED)
	_tiles(b, Rect2(-12.7, -12.7, 25.4, 25.4), 0.0, P.STONE_LIGHT, Surface.Kind.SLABS)
	b.block(Vector3(0, hall - 0.1, 0), Vector3(BANK - 0.6, 0.2, BANK - 0.6), P.CREAM)
	for x: float in [-6.5, 6.5]:
		for z: float in [-1.5, 6.5]:
			b.block(Vector3(x, hall * 0.5, z), Vector3(1.1, hall, 1.1), P.STONE)
			b.box(Vector3(x, 0.3, z), Vector3(1.4, 0.6, 1.4), P.CHARCOAL)
	# Tellers' counters with a way round the end, and glass between.
	for x: float in [-5.4, 4.4]:
		Parts.counter(b, x, -4.0, 8.6, 0.0, P.NAVY)
	# The vault: thick walls, and a door that still swings. See hideouts/vault_hideout.gd.
	var steel := P.STEEL_DARK
	b.block(Vector3(-4.35, 1.9, -7.0), Vector3(4.3, 3.8, 0.7), steel)
	b.block(Vector3(4.35, 1.9, -7.0), Vector3(4.3, 3.8, 0.7), steel)
	b.block(Vector3(0, 3.15, -7.0), Vector3(4.4, 1.3, 0.7), steel)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(way * 1.65, 1.25, -7.0), Vector3(1.1, 2.5, 0.7), steel)
	b.opening(&"door", Vector3(0, 0, -6.8), Vector2(2.2, 2.5), P.STEEL, {"look": &"vault", "stout": 30.0})
	b.letter("SINCE 1938", Vector3(0, 3.1, -6.63), 0.42, P.MUSTARD)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(way * 6.15, 1.9, -9.85), Vector3(0.7, 3.8, 5.7), steel)
	b.block(Vector3(0, 3.95, -9.7), Vector3(13.0, 0.3, 6.1), steel)
	var was := b.use(Tier.DETAIL)
	# A cot along the boxes, where a guard sat it out, and the big drawer they kept their things in.
	b.push(-4.35, 0, -9.7)
	b.solid_box(Vector3(0, 0.22, 0), Vector3(0.8, 0.44, 1.95))
	for rail: float in [-1.0, 1.0]:
		b.bar(Vector3(rail * 0.36, 0.38, -0.95), Vector3(rail * 0.36, 0.38, 0.95), 0.05, 0.05, P.STEEL)
		for z: float in [-0.7, 0.7]:
			b.bar(Vector3(rail * 0.36, 0.0, z - 0.15), Vector3(-rail * 0.3, 0.38, z + 0.15), 0.04, 0.04, P.STEEL)
	b.box(Vector3(0, 0.4, 0), Vector3(0.72, 0.05, 1.9), Color("5d6648"))
	b.box(Vector3(0, 0.46, 0.25), Vector3(0.76, 0.1, 1.3), P.NAVY)
	b.box(Vector3(0, 0.47, -0.72), Vector3(0.55, 0.12, 0.34), P.CREAM)
	b.pop()
	b.solid_box(Vector3(4.55, 0.3, -9.7), Vector3(0.9, 0.6, 1.4))
	b.box(Vector3(4.55, 0.3, -9.7), Vector3(0.9, 0.6, 1.4), P.STEEL_DARK)
	b.box(Vector3(4.55, 0.62, -9.7), Vector3(0.94, 0.04, 1.44), P.STEEL)
	for k in 2:
		b.box(Vector3(4.09, 0.3, -10.04 + k * 0.68), Vector3(0.03, 0.48, 0.6), P.STEEL)
		b.box(Vector3(4.06, 0.36, -10.04 + k * 0.68), Vector3(0.03, 0.04, 0.22), P.MUSTARD)
	for k in 5:
		b.pipe(Vector3(-3.6 + (k % 3) * 0.12, 0, -8.45 - k * 0.09), Vector3(-3.6 + (k % 3) * 0.12, 0.12, -8.45 - k * 0.09), 0.04, [P.BRICK, P.STEEL, P.MUSTARD][k % 3], 10)
	# Deposit boxes from floor to ceiling, some pulled out.
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 5.6, 1.7, -9.7), Vector3(0.4, 3.2, 4.8), P.STEEL)
		for row in 6:
			for k in 8:
				var out := 0.16 if posmod(row * 5 + k * 3, 11) == 0 else 0.0
				b.box(Vector3(way * (5.38 - out * 0.5), 0.36 + row * 0.53, -11.8 + k * 0.6), Vector3(0.06 + out, 0.46, 0.53), P.MUSTARD if posmod(row + k, 7) == 0 else P.STEEL_DARK.lightened(0.15))
	b.use(was)
	b.lamp(Vector3(0, 6.4, 4), 16.0, 0.9)
	b.lamp(Vector3(0, 3.4, -9.5), 7.0, 0.8, Color("dff3ff"))
	var body := P.STONE_LIGHT
	_mass(b, BANK, BANK, hall, 11, Face.PIERS, P.SLATE, body, 23)
	var step := hall + 11 * STOREY
	_roof(b, BANK, BANK, step, body, P.STONE_LIGHT, [], 1.05, false)
	_mass(b, 20, 20, step, 7, Face.PIERS, P.SLATE, body, 29)
	var top := step + 7 * STOREY
	_roof(b, 20, 20, top, body, P.STONE_LIGHT, [], 1.4)
	was = b.use(Tier.SKYLINE)
	b.block(Vector3(0, top + 2.4, 0), Vector3(12, 4.8, 12), P.SLATE)
	b.hull(PoiBuilder.corners_of(Rect2(-6.4, -6.4, 12.8, 12.8), top + 4.8, Rect2(-1.0, -1.0, 2, 2), top + 11.0), P.GREEN)
	b.bar(Vector3(0, top + 10.8, 0), Vector3(0, top + 19.0, 0), 0.34, 0.34, P.STEEL)
	b.skin = Coat.GLOW
	b.box(Vector3(0, top + 19.1, 0), Vector3(0.7, 0.7, 0.7), Color("ff5a3c"))
	b.skin = Coat.MATTE
	for k in 4:
		b.push(0, 0, 0, k * 90.0)
		b.letter("KBT", Vector3(0, top + 2.6, 6.1), 2.6, P.WARM, true)
		b.pop()
	b.use(was)
	_name(b, "KELP BAY TRUST", Vector3(0, hall - 0.75, BANK * 0.5 + 0.02), 0.8, P.WARM, P.CHARCOAL, true)
	_canopy(b, 0, 3.7, BANK * 0.5, 8.0, 2.4, P.CHARCOAL)


## A glass office block of eleven floors.
static func offices(b: PoiBuilder) -> void:
	var wide := 22.0
	var deep := 20.0
	var tall := 4.6
	var front := [Parts.doorway(0, 2.2, 2.7, P.CHARCOAL)]
	for x: float in [-8.0, -4.4, 4.4, 8.0]:
		front.append(Parts.clear_window(x, 0.5, 3.0, 2.9))
	_walls(b, wide, deep, tall, P.CHARCOAL, front, [Parts.door(-6, 1.2, 2.3, P.STEEL, &"steel")], [Parts.clear_window(-6, 0.5, 3.0, 2.9), Parts.clear_window(-1.6, 0.5, 3.0, 2.9)], [Parts.clear_window(1.6, 0.5, 3.0, 2.9), Parts.clear_window(6, 0.5, 3.0, 2.9)], P.STEEL, Surface.Kind.PLAIN)
	_tiles(b, Rect2(-10.7, -9.7, 21.4, 19.4), 0.0, P.STONE, Surface.Kind.SLABS)
	b.block(Vector3(0, tall - 0.06, 0), Vector3(wide - 0.6, 0.12, deep - 0.6), P.CREAM)
	Parts.counter(b, -4.0, 0.5, 5.0, 0.0, P.TIMBER)
	_inner(b, Vector2(-10.7, -3.0), Vector2(10.7, -3.0), 0.0, tall - 0.12, P.CREAM, [[5.0, 1.7], [16.4, 1.7]])
	_inner(b, Vector2(0, -9.7), Vector2(0, -3.1), 0.0, tall - 0.12, P.CREAM)
	b.lamp(Vector3(0, 4.0, 4), 12.0, 0.8)
	_mass(b, wide, deep, tall, 10, Face.RIBBON, P.SLATE, P.STEEL, 41)
	_roof(b, wide, deep, tall + 10 * STOREY, P.SLATE, P.STEEL)
	_name(b, "HARBOR LIFE", Vector3(0, tall + 0.5, deep * 0.5 + 0.28), 0.8, P.WHITE, P.NAVY, true)
	var was := b.use(Tier.SKYLINE)
	b.letter("HARBOR LIFE", Vector3(0, tall + 10 * STOREY - 0.4, deep * 0.5 + 0.4), 1.7, P.WHITE, true)
	b.use(was)


const STORE := Vector2(58, 32)
const GALLERY := 4.8

## Two sales floors round an open well, stairs up both sides of it, and offices over them.
static func department_store(b: PoiBuilder) -> void:
	var wide := STORE.x
	var deep := STORE.y
	var tall := GALLERY * 2.0
	var front := [Parts.doorway(-2.0, 2.4, 2.8, P.BRICK_DARK), Parts.doorway(2.0, 2.4, 2.8, P.BRICK_DARK)]
	for x: float in [-24.0, -18.6, -13.2, -7.8, 7.8, 13.2, 18.6, 24.0]:
		front.append(Parts.clear_window(x, 0.6, 4.2, 2.6))
	for x: float in [-21.0, -12.6, -4.2, 4.2, 12.6, 21.0]:
		front.append(Parts.clear_window(x, GALLERY + 1.0, 2.6, 2.3))
	_walls(b, wide, deep, tall, P.CREAM, front, [Parts.doorway(-20, 1.8, 2.4, P.STEEL_DARK), Parts.door(16, 2.4, 2.6, P.STEEL, &"steel")], [], [], P.BRICK_DARK, Surface.Kind.STUCCO)
	var inside := Rect2(-wide * 0.5 + 0.3, -deep * 0.5 + 0.3, wide - 0.6, deep - 0.6)
	var well := Rect2(-9.0, -7.0, 18.0, 11.0)
	_deck(b, inside, well, GALLERY, P.CONCRETE)
	_tiles(b, inside, 0.0, P.CREAM, Surface.Kind.SLABS)
	b.block(Vector3(0, tall - 0.06, 0), Vector3(wide - 0.6, 0.12, deep - 0.6), P.WHITE)
	for part: Rect2 in [Rect2(-28.7, 4.0, 57.4, 11.7), Rect2(-28.7, -15.7, 57.4, 8.7), Rect2(-28.7, -7.0, 19.7, 11.0), Rect2(9.0, -7.0, 19.7, 11.0)]:
		_tiles(b, part, GALLERY, P.CREAM, Surface.Kind.SLABS)
		_ceiling(b, part, GALLERY - DECK, P.WHITE)
	# The name again, painted across both end walls.
	for way: float in [-1.0, 1.0]:
		b.push(way * wide * 0.5, 0, 0, way * 90.0)
		_name(b, "HARLOWS", Vector3(0, 5.6, 0.02), 2.6, P.BRICK_DARK)
		b.pop()
	# Two stairs climb through the well, side by side and the opposite way.
	var run := GALLERY / Parts.STAIR
	Parts.flight(b, Vector3(-9.0 + run, 0, 2.7), Vector3(-9.0, GALLERY, 2.7), 2.0, P.STEEL, P.STEEL_DARK)
	Parts.flight(b, Vector3(9.0 - run, 0, -5.7), Vector3(9.0, GALLERY, -5.7), 2.0, P.STEEL, P.STEEL_DARK)
	for edge: Array in [[Vector3(-9.0, GALLERY, 4.0), Vector3(9.0, GALLERY, 4.0)], [Vector3(-9.0, GALLERY, -7.0), Vector3(9.0, GALLERY, -7.0)],
			[Vector3(-9.0, GALLERY, -7.0), Vector3(-9.0, GALLERY, 1.6)], [Vector3(9.0, GALLERY, -4.6), Vector3(9.0, GALLERY, 4.0)]]:
		Parts.rail(b, edge[0], edge[1], P.STEEL_DARK)
	for x: float in [-19.0, -9.6, 9.6, 19.0]:
		for z: float in [-7.6, 6.4]:
			b.block(Vector3(x, tall * 0.5, z), Vector3(0.7, tall, 0.7), P.WHITE)
	# Racks in rows with room to run between them.
	for x: float in [-23.5, -14.4, 14.4, 23.5]:
		for z: float in [-4.0, 0.0, 9.8]:
			Parts.shelves(b, x, z, 5.4, 0.0 if z > 5.0 else 180.0)
		b.push(0, GALLERY, 0)
		for z: float in [-5.0, 1.5]:
			Parts.shelves(b, x, z, 5.4, 0.0)
		b.pop()
	for x: float in [-6.0, 6.0]:
		Parts.counter(b, x, 9.0, 3.6, 0.0, P.BRICK_DARK)
	_inner(b, Vector2(-28.7, -11.6), Vector2(28.7, -11.6), 0.0, GALLERY - DECK, P.CREAM, [[8.7, 1.9], [44.7, 1.9]])
	_inner(b, Vector2(0, -15.7), Vector2(0, -11.7), 0.0, GALLERY - DECK, P.CREAM)
	for x: float in [-18.0, 0.0, 18.0]:
		b.lamp(Vector3(x, 4.0, 8), 13.0, 0.7)
	_mass(b, wide, deep, tall, 1, Face.PIERS, P.CREAM, P.BRICK, 53)
	_roof(b, wide, deep, tall + STOREY, P.CREAM, P.BRICK_DARK)
	_name(b, "HARLOW AND SONS", Vector3(0, tall - 0.1, deep * 0.5 + 0.3), 1.2, P.WARM, P.BRICK_DARK, true)
	for x: float in [-18.6, 18.6]:
		Parts.awning(b, x, 4.2, deep * 0.5, 15.4, 2.2, P.BRICK_DARK, P.CREAM)


const GARAGE := Vector2(63, 36)
const LEVEL := 3.3
const LEVELS := 3
const RAMP := Rect2(-14, -17.4, 27, 7.4)

## Three decks over an open ground floor. One straight ramp climbs from each to the next along the
## back, wide enough for a truck, so the roof can be driven to.
static func garage(b: PoiBuilder) -> void:
	var wide := GARAGE.x
	var deep := GARAGE.y
	_tiles(b, Rect2(-wide * 0.5, -deep * 0.5, wide, deep), 0.0, P.CONCRETE_DARK)
	var was := b.use(Tier.SKYLINE)
	for k in range(1, LEVELS + 1):
		_deck(b, Rect2(-wide * 0.5, -deep * 0.5, wide, deep), RAMP, k * LEVEL, P.CONCRETE)
	for k in LEVELS:
		var low := k * LEVEL
		var a := Vector3(RAMP.position.x, low, RAMP.get_center().y)
		var up := Vector3(RAMP.end.x, low + LEVEL, a.z)
		var side := Vector3(0, 0, RAMP.size.y * 0.5)
		var under := Vector3.DOWN * DECK
		b.hull([a - side + under, a + side + under, up + side + under, up - side + under, a - side, a + side, up + side, up - side], P.CONCRETE)
	b.use(Tier.SHELL)
	# Bands of concrete to stop a car, on every open side of every deck.
	for k in LEVELS + 1:
		var y := k * LEVEL
		for side in 4:
			b.push(0, y, 0, side * 90.0)
			var long := wide if side % 2 == 0 else deep - 0.6
			var out := (deep if side % 2 == 0 else wide) * 0.5 - 0.15
			var runs: Array[Vector2] = [Vector2(-long * 0.5, long * 0.5)]
			if k == 0 and side == 0:
				runs = [Vector2(-long * 0.5, -23.0), Vector2(-15.0, 15.0), Vector2(23.0, long * 0.5)]
			for run in runs:
				b.block(Vector3((run.x + run.y) * 0.5, 0.52, out), Vector3(run.y - run.x, 1.04, 0.3), P.STONE_LIGHT)
				if k > 0:
					b.box(Vector3((run.x + run.y) * 0.5, -0.14, out + 0.03), Vector3(run.y - run.x, 0.56, 0.34), P.STONE_LIGHT)
			b.pop()
		if k > 0:
			Parts.rail(b, Vector3(RAMP.position.x + 7.0, y, RAMP.end.y + 0.1), Vector3(RAMP.end.x, y, RAMP.end.y + 0.1), P.MUSTARD)
	for x: float in [-31.2, -23.4, -15.0, -5.0, 5.0, 15.0, 23.4, 31.2]:
		b.block(Vector3(x, LEVELS * LEVEL * 0.5, 17.6), Vector3(0.6, LEVELS * LEVEL, 0.6), P.CONCRETE)
		b.block(Vector3(x, LEVELS * LEVEL * 0.5, -17.6), Vector3(0.6, LEVELS * LEVEL, 0.5), P.CONCRETE)
	for x: float in [-23.4, 15.0, 23.4]:
		for z: float in [-9.6, 5.6]:
			b.block(Vector3(x, LEVELS * LEVEL * 0.5, z), Vector3(0.6, LEVELS * LEVEL, 0.6), P.CONCRETE)
	for x: float in [-13.0, 0.0]:
		b.block(Vector3(x, LEVELS * LEVEL * 0.5, 5.6), Vector3(0.6, LEVELS * LEVEL, 0.6), P.CONCRETE)
	b.use(Tier.DETAIL)
	for k in LEVELS + 1:
		var y := k * LEVEL + 0.012
		for n in 21:
			b.face(_flat(-30.0 + n * 3.0, 11.8, 0.12, 5.4, y), Vector3(0, -99, 0), P.WHITE)
			if n % 2 == 0 and k > 0:
				continue
			if k < LEVELS and n in [3, 9, 15]:
				b.skin = Coat.GLOW
				b.box(Vector3(-30.0 + n * 3.0, k * LEVEL + LEVEL - DECK - 0.06, 1.0), Vector3(1.6, 0.08, 0.24), Color("dff3ff"))
				b.skin = Coat.MATTE
	b.use(was)
	for k in LEVELS:
		for x: float in [-20.0, 16.0]:
			b.lamp(Vector3(x, k * LEVEL + 2.7, 2.0), 14.0, 0.6, Color("dff3ff"))
	_name(b, "PARKING", Vector3(0, LEVEL * 3 + 0.35, deep * 0.5 + 0.04), 0.9, P.WHITE, P.NAVY, true)
	for x: float in [-19.0, 19.0]:
		b.block(Vector3(x, LEVEL - 0.5, deep * 0.5 + 0.02), Vector3(8.0, 0.5, 0.2), P.MUSTARD)
		_name(b, "ENTER" if x < 0.0 else "EXIT", Vector3(x, LEVEL - 0.5, deep * 0.5 + 0.13), 0.34, P.CHARCOAL)


const SITE_FLOORS := 9
const SITE_HALF := 13.0

## A tower that was never finished: nine open floors round a stair, and the crane that was building
## it. All of it can be climbed.
static func unfinished(b: PoiBuilder) -> void:
	var half := SITE_HALF
	var hole := Rect2(-11.6, -11.4, 7.0, 2.2)
	var was := b.use(Tier.SKYLINE)
	for k in range(1, SITE_FLOORS + 1):
		var y := k * STOREY
		var all := Rect2(-half, -half, half * 2.0, half * 2.0)
		if k == SITE_FLOORS:
			all.size.x = half + 3.0
		_deck(b, all, hole, y, P.CONCRETE)
	for i in 4:
		for j in 4:
			var x := -half + 0.7 + i * (half * 2.0 - 1.4) / 3.0
			var z := -half + 0.7 + j * (half * 2.0 - 1.4) / 3.0
			var top := SITE_FLOORS * STOREY + (1.4 if i < 3 else -STOREY + 1.2)
			b.block(Vector3(x, top * 0.5, z), Vector3(0.65, top, 0.65), P.CONCRETE)
			b.use(Tier.DETAIL)
			for turn in 4:
				var way := Vector2(0.2, 0.2).rotated(turn * PI * 0.5)
				b.bar(Vector3(x + way.x, top, z + way.y), Vector3(x + way.x * 1.3, top + 0.9, z + way.y * 1.3), 0.04, 0.04, P.RUST)
			b.use(Tier.SKYLINE)
	b.use(Tier.SHELL)
	for k in SITE_FLOORS:
		var y := k * STOREY
		Parts.flight(b, Vector3(-10.8, y, -10.3), Vector3(-10.8 + STOREY / Parts.STAIR, y + STOREY, -10.3), 1.8, P.STEEL_DARK, P.CHARCOAL, 0)
		if k == 0:
			continue
		Parts.rail(b, Vector3(-9.4, y, -9.1), Vector3(-4.6, y, -9.1), P.MUSTARD)
		# Rails on most edges. Where one is missing, somebody was still at work.
		for side in 4:
			if posmod(k * 3 + side * 5, 7) == 0:
				continue
			b.push(0, 0, 0, side * 90.0)
			if k == SITE_FLOORS and side in [0, 1, 2]:
				b.pop()
				continue
			Parts.rail(b, Vector3(-half + 1.1, y, half - 0.12), Vector3(half - 1.1, y, half - 0.12), P.MUSTARD)
			b.pop()
	b.use(Tier.DETAIL)
	# Orange netting down two sides, and block walls begun on the lower floors.
	for k in [1, 2, 4, 5]:
		b.box(Vector3(0.0, k * STOREY + 1.6, half + 0.04), Vector3(half * 1.1, STOREY - 0.4, 0.03), P.ORANGE)
	b.use(Tier.SHELL)
	var plain := b.clad(Surface.Kind.AGED)
	for part: Array in [[Vector3(4.3, 1.1, -half + 0.2), Vector3(7.4, 2.2, 0.24)], [Vector3(half - 0.2, STOREY + 0.8, 4.0), Vector3(0.24, 1.6, 7.0)], [Vector3(-half + 0.2, STOREY * 2.0 + 1.2, 4.0), Vector3(0.24, 2.4, 7.0)], [Vector3(2.0, STOREY * 3.0 + 0.7, 1.0), Vector3(8.0, 1.4, 0.24)], [Vector3(4.0, STOREY * 5.0 + 0.7, -3.0), Vector3(0.24, 1.4, 7.0)], [Vector3(-3.0, STOREY * 7.0 + 0.7, 3.0), Vector3(7.0, 1.4, 0.24)]]:
		b.block(part[0], part[1], P.STONE_LIGHT)
	b.clad(plain)
	b.use(was)
	_tower_crane(b, half + 3.6, -4.0)
	# The fence round the site, with two gates standing open.
	for side in 4:
		b.push(1.0, 0, -1.0, side * 90.0)
		for run: Array in [[-30.0, -4.0], [4.0, 30.0]] if side % 2 == 0 else [[-30.0, 30.0]]:
			_hoarding(b, run[0], run[1], 30.0)
		b.pop()
	# The foreman's cabin.
	b.push(19.0, 0, 20.0, 180)
	_walls(b, 8.0, 3.6, 2.8, P.MUSTARD, [Parts.doorway(-1.8, 1.2, 2.2, P.CHARCOAL), Parts.clear_window(1.8, 1.0, 2.0, 1.1)], [], [], [], P.STEEL_DARK, Surface.Kind.METAL_ROOF)
	b.block(Vector3(0, 2.9, 0), Vector3(8.3, 0.2, 3.9), P.STEEL_DARK)
	b.pop()
	for spot: Array in [[-22.0, 14.0, 10.0], [-22.6, 16.0, -20.0], [-20.4, 15.2, 40.0], [16.5, -20.0, 0.0], [18.0, -20.4, 25.0]]:
		Parts.crate(b, spot[0], 0.0, spot[1], spot[2])
	for x: float in [21.0, 22.0, 23.2]:
		Parts.barrel(b, x, 0.0, -22.0 + (x - 21.0) * 0.3)
	# Pipes and beams waiting to go up.
	for k in 3:
		b.pipe(Vector3(-24.0 + k * 0.72, 0.36, -16.0), Vector3(-24.0 + k * 0.72, 0.36, -7.0), 0.36, P.CONCRETE, 12)
	b.solid_box(Vector3(-23.3, 0.36, -11.5), Vector3(2.2, 0.72, 9.0))
	for k in 4:
		b.box(Vector3(-20.6 + k * 0.42, 0.2, -11.0), Vector3(0.3, 0.4, 8.0), P.RUST)
	b.solid_box(Vector3(-20.0, 0.2, -11.0), Vector3(1.6, 0.4, 8.0))


const SHEET := 2.44
const SHEET_PAINT: Array[Color] = [Color("4b7768"), Color("43695c"), Color("557f71"), Color("477064")]
const POSTERS: Array[Color] = [P.CREAM, Color("c9553d"), P.WHITE, Color("d9a441")]

## Plywood sheets on timber posts, painted a sheet at a time. A few were replaced and never painted,
## and people have pasted bills on the rest.
static func _hoarding(b: PoiBuilder, from: float, to: float, z: float) -> void:
	var mid := (from + to) * 0.5
	var long := to - from
	b.solid_box(Vector3(mid, 1.05, z), Vector3(long, 2.1, 0.08))
	b.box(Vector3(mid, 1.05, z - 0.01), Vector3(long, 2.1, 0.05), P.TIMBER_DARK)
	var was := b.use(Tier.DETAIL)
	var plain := b.clad(Surface.Kind.WOOD)
	var sheets := maxi(roundi(long / SHEET), 1)
	var wide := long / sheets
	var dice := absi(roundi(from * 3.0 + b.at.basis.x.x * 5.0 + b.at.basis.x.z * 9.0))
	for k in sheets:
		var x := from + (k + 0.5) * wide
		var roll := posmod(k * 7 + dice * 3, 11)
		var bare := roll == 4 and absf(x - mid) > 5.0
		var drop := 0.03 * posmod(k * 5 + dice, 3)
		b.clad(Surface.Kind.WOOD if bare else Surface.Kind.PLAIN)
		b.box(Vector3(x, 1.07 - drop * 0.5, z + 0.025), Vector3(wide - 0.015, 2.02 - drop, 0.03), P.TIMBER_LIGHT if bare else SHEET_PAINT[posmod(k * 3 + dice, SHEET_PAINT.size())])
		if roll in [1, 7] and absf(x - mid) > 6.5:
			# Two or three bills side by side, none quite level.
			for n in 2 + roll % 2:
				var lean := Basis(Vector3.BACK, 0.03 * (posmod(k + n * 2, 3) - 1))
				var spot := Vector3(x - 0.66 + n * 0.64, 1.32 - 0.05 * (n % 2), z + 0.044)
				var paper := POSTERS[posmod(k + n + dice, POSTERS.size())]
				b.clad(Surface.Kind.PLAIN)
				b.box(spot, Vector3(0.54, 0.76, 0.006), paper, lean)
				b.box(spot + lean * Vector3(0, 0.22, 0.005), Vector3(0.42, 0.14, 0.004), P.CHARCOAL, lean)
				b.box(spot + lean * Vector3(0, -0.06, 0.005), Vector3(0.42, 0.3, 0.004), paper.darkened(0.35), lean)
	b.clad(Surface.Kind.WOOD)
	# Posts and rails on the inside, a cap along the top, a board along the ground.
	for k in sheets + 1:
		var x := lerpf(from + 0.06, to - 0.06, float(k) / sheets)
		b.box(Vector3(x, 1.08, z - 0.1), Vector3(0.12, 2.16, 0.12), P.TIMBER)
		b.bar(Vector3(x, 1.5, z - 0.14), Vector3(x, 0.05, z - 0.95), 0.08, 0.08, P.TIMBER)
	for y: float in [0.5, 1.65]:
		b.box(Vector3(mid, y, z - 0.06), Vector3(long, 0.1, 0.06), P.TIMBER)
	b.box(Vector3(mid, 2.13, z), Vector3(long, 0.05, 0.16), P.TIMBER)
	b.box(Vector3(mid, 0.1, z + 0.05), Vector3(long, 0.2, 0.03), P.TIMBER_DARK)
	b.clad(plain)
	b.use(was)
	_name(b, "KELP BAY TOWER" if long > 40.0 else "HARD HATS ONLY", Vector3(mid, 1.15, z + 0.045), 0.62 if long > 40.0 else 0.42, P.WHITE)


static func _tower_crane(b: PoiBuilder, x: float, z: float) -> void:
	var was := b.use(Tier.SKYLINE)
	b.push(x, 0, z)
	var tall := 46.0
	var s := 0.8
	b.block(Vector3(0, 0.4, 0), Vector3(4.4, 0.8, 4.4), P.CONCRETE)
	b.solid_box(Vector3(0, tall * 0.5, 0), Vector3(1.8, tall, 1.8))
	_lattice(b, Vector3(0, 0.8, 0), Vector3(0, tall, 0), s, 20)
	b.push(0, tall, 0, 28)
	b.block(Vector3(0, 0.5, 0), Vector3(2.6, 1.0, 2.6), P.STEEL_DARK)
	b.box(Vector3(1.9, -0.6, 1.2), Vector3(1.5, 2.2, 1.9), P.WHITE)
	b.box(Vector3(1.9, -0.3, 2.17), Vector3(1.3, 1.2, 0.05), GLOOM)
	_lattice(b, Vector3(0, 1.0, 0), Vector3(0, 8.0, 0), 0.6, 4)
	_lattice(b, Vector3(0, 1.6, 0), Vector3(0, 1.6, 36.0), 0.6, 16)
	_lattice(b, Vector3(0, 1.6, 0), Vector3(0, 1.6, -12.0), 0.6, 6)
	b.box(Vector3(0, 0.6, -10.6), Vector3(1.8, 2.4, 2.4), P.CONCRETE)
	for end: float in [30.0, 17.0, -11.0]:
		b.bar(Vector3(0, 8.0, 0), Vector3(0, 2.2, end), 0.09, 0.09, P.CHARCOAL)
	b.box(Vector3(0, 0.8, 22.0), Vector3(1.3, 0.4, 1.4), P.STEEL_DARK)
	b.bar(Vector3(0, 0.7, 22.0), Vector3(0, -9.0, 22.0), 0.06, 0.06, P.CHARCOAL)
	b.box(Vector3(0, -9.4, 22.0), Vector3(0.5, 0.8, 0.5), P.MUSTARD)
	b.skin = Coat.GLOW
	b.box(Vector3(0, 8.3, 0), Vector3(0.4, 0.5, 0.4), Color("ff5a3c"))
	b.skin = Coat.MATTE
	b.pop()
	b.pop()
	b.use(was)


## Four long tubes with a zigzag on every side.
static func _lattice(b: PoiBuilder, from: Vector3, to: Vector3, half: float, bays: int) -> void:
	var turn := PoiBuilder.along(to - from)
	var corners: Array[Vector3] = [turn * Vector3(half, half, 0), turn * Vector3(-half, half, 0), turn * Vector3(-half, -half, 0), turn * Vector3(half, -half, 0)]
	for k in 4:
		b.bar(from + corners[k], to + corners[k], 0.15, 0.15, P.MUSTARD)
		var next := corners[(k + 1) % 4]
		for n in bays:
			var low := from.lerp(to, float(n) / bays)
			var high := from.lerp(to, float(n + 1) / bays)
			b.bar(low + (corners[k] if n % 2 == 0 else next), high + (next if n % 2 == 0 else corners[k]), 0.08, 0.08, P.MUSTARD)


const POLICE := Vector2(40, 24)

## The city's police: a front desk, cells, and an armory behind two walls.
static func police(b: PoiBuilder) -> void:
	var wide := POLICE.x
	var deep := POLICE.y
	var tall := 4.4
	var front := [Parts.doorway(0, 2.4, 2.7, P.NAVY)]
	for x: float in [-15.0, -10.0, -5.4, 5.4, 10.0, 15.0]:
		front.append(Parts.clear_window(x, 1.1, 2.2, 1.7))
	_walls(b, wide, deep, tall, P.BRICK, front, [Parts.doorway(0, 1.5, 2.4, P.NAVY)], [Parts.clear_window(-6.0, 1.1, 2.2, 1.7)], [Parts.clear_window(6.0, 1.1, 2.2, 1.7)], P.STONE_LIGHT)
	_tiles(b, Rect2(-19.7, -11.7, 39.4, 23.4), 0.0, P.STONE_LIGHT, Surface.Kind.SLABS)
	b.block(Vector3(0, tall - 0.06, 0), Vector3(wide - 0.6, 0.12, deep - 0.6), P.CREAM)
	var paint := Color("9fb0bd")
	var high := tall - 0.12
	Parts.counter(b, 0, 3.0, 8.0, 0.0, P.NAVY)
	_inner(b, Vector2(-19.7, 1.0), Vector2(-5.0, 1.0), 0.0, high, paint, [[11.0, 1.7]])
	_inner(b, Vector2(5.0, 1.0), Vector2(19.7, 1.0), 0.0, high, paint, [[4.0, 1.7]])
	_inner(b, Vector2(-5.0, -11.7), Vector2(-5.0, 1.0), 0.0, high, paint, [[9.8, 1.7]])
	_inner(b, Vector2(5.0, -11.7), Vector2(5.0, 1.0), 0.0, high, paint, [[3.0, 1.7]])
	_inner(b, Vector2(5.0, -5.4), Vector2(19.7, -5.4), 0.0, high, paint, [[7.0, 1.7]])
	# Three cells, their gates left open.
	var was := b.use(Tier.DETAIL)
	for k in 3:
		var x := -19.7 + k * 4.9
		if k > 0:
			_inner(b, Vector2(x, -11.7), Vector2(x, -6.4), 0.0, high, paint)
		_bars(b, x, x + 3.0, -6.4, high)
		b.block(Vector3(x + 2.4, 0.45, -11.32), Vector3(2.0, 0.12, 0.8), P.STEEL)
	b.use(was)
	b.lamp(Vector3(0, 4.0, 7), 12.0, 0.8)
	_mass(b, wide, deep, tall, 2, Face.PUNCHED, P.BRICK, P.STONE_LIGHT, 61)
	var top := tall + 2 * STOREY
	_roof(b, wide, deep, top, P.BRICK, P.STONE_LIGHT, [1, -4.0 + _landing(top), 1.5])
	b.push(0, 0, 0, 90)
	_fire_escape(b, -4.0, wide * 0.5, top)
	b.pop()
	_name(b, "POLICE", Vector3(0, tall + 0.5, deep * 0.5 + 0.1), 1.1, P.WHITE, P.NAVY, true)
	_canopy(b, 0, 3.3, deep * 0.5, 5.0, 2.4, P.STONE_LIGHT)
	was = b.use(Tier.DETAIL)
	b.skin = Coat.GLOW
	for x: float in [-2.2, 2.2]:
		b.turned([Vector2(0, 0), Vector2(0.22, 0.05), Vector2(0.26, 0.26), Vector2(0.18, 0.44), Vector2(0, 0.5)], 10, [P.SKY], Vector3(x, 2.6, deep * 0.5 + 0.4))
	b.skin = Coat.MATTE
	b.use(was)


static func _bars(b: PoiBuilder, from: float, to: float, z: float, tall: float) -> void:
	var count := roundi((to - from) / 0.2)
	for k in count + 1:
		b.box(Vector3(lerpf(from, to, float(k) / count), tall * 0.5, z), Vector3(0.035, tall, 0.035), P.STEEL_DARK)
	for y: float in [0.1, 1.2, 2.5]:
		b.box(Vector3((from + to) * 0.5, y, z), Vector3(to - from, 0.06, 0.06), P.STEEL_DARK)
	b.solid_box(Vector3((from + to) * 0.5, tall * 0.5, z), Vector3(to - from, tall, 0.08))


## Rented rooms over a hall and a laundry. The iron stairs up the back are the way to the roof.
static func flats(b: PoiBuilder, wide: float, deep: float, floors: int, title: String, tint: Color, trim: Color, accent: Color) -> void:
	var tall := 4.2
	var front := [Parts.doorway(0, 1.8, 2.5, accent)]
	for x: float in [-0.38, -0.2, 0.2, 0.38]:
		front.append(Parts.clear_window(x * wide, 0.9, 2.3, 1.9))
	_walls(b, wide, deep, tall, tint, front, [Parts.doorway(-wide * 0.3, 1.3, 2.3, accent)], [Parts.clear_window(-4.2, 0.9, 2.3, 1.9)], [Parts.clear_window(4.2, 0.9, 2.3, 1.9)], trim)
	_tiles(b, Rect2(-wide * 0.5 + 0.3, -deep * 0.5 + 0.3, wide - 0.6, deep - 0.6), 0.0, P.STONE, Surface.Kind.SLABS)
	b.block(Vector3(0, tall - 0.06, 0), Vector3(wide - 0.6, 0.12, deep - 0.6), P.CREAM)
	_inner(b, Vector2(-wide * 0.5 + 0.3, -0.6), Vector2(wide * 0.5 - 0.3, -0.6), 0.0, tall - 0.12, P.CREAM, [[wide * 0.2, 1.7], [wide * 0.8, 1.7]])
	_inner(b, Vector2(1.6, -deep * 0.5 + 0.3), Vector2(1.6, -0.7), 0.0, tall - 0.12, P.CREAM)
	b.lamp(Vector3(0, 3.7, 3), 10.0, 0.7)
	_mass(b, wide, deep, tall, floors - 1, Face.PUNCHED, tint, trim, title.hash() % 1000)
	var top := tall + (floors - 1) * STOREY
	var at := wide * 0.18
	_roof(b, wide, deep, top, tint, trim, [2, at + _landing(top), 1.5])
	b.push(0, 0, 0, 180)
	_fire_escape(b, at, deep * 0.5, top)
	b.pop()
	_name(b, title, Vector3(0, tall - 0.5, deep * 0.5), 0.5, P.WHITE, accent)
	_canopy(b, 0, 3.0, deep * 0.5, 3.4, 1.8, accent)


## Ten floors with its name down the corner.
static func hotel(b: PoiBuilder) -> void:
	var wide := 30.0
	var deep := 20.0
	var tall := 5.0
	var front := [Parts.doorway(0, 2.4, 2.8, P.BRICK_DARK)]
	for x: float in [-12.0, -7.5, 7.5, 12.0]:
		front.append(Parts.clear_window(x, 0.8, 3.0, 2.8))
	_walls(b, wide, deep, tall, P.SAND, front, [Parts.doorway(-10, 1.4, 2.4, P.BRICK_DARK)], [], [], P.CREAM, Surface.Kind.STUCCO)
	_tiles(b, Rect2(-14.7, -9.7, 29.4, 19.4), 0.0, P.BRICK_DARK, Surface.Kind.PLAIN)
	b.block(Vector3(0, tall - 0.06, 0), Vector3(wide - 0.6, 0.12, deep - 0.6), P.CREAM)
	Parts.counter(b, -5.0, -1.0, 6.0, 0.0, P.TIMBER)
	_inner(b, Vector2(-14.7, -3.6), Vector2(14.7, -3.6), 0.0, tall - 0.12, P.CREAM, [[5.0, 1.8], [22.0, 1.8]])
	_inner(b, Vector2(2.0, -9.7), Vector2(2.0, -3.7), 0.0, tall - 0.12, P.CREAM)
	for x: float in [-6.0, 6.0]:
		b.block(Vector3(x, tall * 0.5, 3.6), Vector3(0.8, tall, 0.8), P.CREAM)
	for x: float in [9.0, 12.0]:
		Parts.bench(b, x, 2.0, 0.0)
	b.lamp(Vector3(0, 4.3, 4), 13.0, 0.9)
	_mass(b, wide, deep, tall, 9, Face.PUNCHED, P.SAND, P.CREAM, 77)
	var top := tall + 9 * STOREY
	_roof(b, wide, deep, top, P.SAND, P.CREAM, [2, 4.0 + _landing(top), 1.5])
	b.push(0, 0, 0, 180)
	_fire_escape(b, 4.0, deep * 0.5, top)
	b.pop()
	var was := b.use(Tier.SKYLINE)
	b.block(Vector3(-wide * 0.5 + 1.6, tall + 13.0, deep * 0.5 + 1.0), Vector3(0.4, 21.0, 1.9), P.BRICK_DARK)
	for side: float in [-1.0, 1.0]:
		for k in 7:
			b.letter("PACIFIC"[k], Vector3(-wide * 0.5 + 1.6 + side * 0.22, tall + 22.0 - k * 2.9, deep * 0.5 + 1.0), 1.7, P.WARM, true, Basis(Vector3.UP, side * PI * 0.5))
	b.use(was)
	_name(b, "HOTEL PACIFIC", Vector3(0, tall - 0.6, deep * 0.5), 0.7, P.WARM, P.BRICK_DARK, true)
	_canopy(b, 0, 3.5, deep * 0.5, 7.0, 3.2, P.BRICK_DARK)


## Two bays for the engines, open to the street, with a drill tower at the back.
static func fire_house(b: PoiBuilder) -> void:
	var wide := 26.0
	var deep := 20.0
	var tall := 5.4
	_walls(b, wide, deep, tall, P.BRICK, [Parts.gap(-8.0, 5.0, 4.2), Parts.gap(-1.4, 5.0, 4.2), Parts.doorway(6.0, 1.6, 2.5, P.RED), Parts.clear_window(10.0, 1.0, 2.6, 1.8)], [Parts.doorway(8.0, 1.4, 2.4, P.RED)], [Parts.clear_window(4.0, 1.0, 2.4, 1.8)], [], P.STONE_LIGHT)
	b.block(Vector3(0, tall - 0.06, 0), Vector3(wide - 0.6, 0.12, deep - 0.6), P.CREAM)
	_tiles(b, Rect2(-12.7, -9.7, 25.4, 19.4), 0.0, P.CONCRETE)
	_inner(b, Vector2(3.0, -9.7), Vector2(3.0, 9.7), 0.0, tall - 0.12, P.CREAM, [[5.0, 1.8]])
	_inner(b, Vector2(3.0, -1.0), Vector2(12.7, -1.0), 0.0, tall - 0.12, P.CREAM, [[7.0, 1.7]])
	b.lamp(Vector3(-5, 4.8, 2), 13.0, 0.9)
	var was := b.use(Tier.DETAIL)
	for x: float in [-8.0, -1.4]:
		b.box(Vector3(x, 4.35, deep * 0.5 - 0.5), Vector3(5.0, 0.5, 0.5), P.RED)  # The doors, rolled up.
		for side: float in [-1.0, 1.0]:
			b.face(_flat(x + side * 1.9, -7.0, 0.14, 16.0, 0.02), Vector3(x, -9, 0), P.MUSTARD)
	b.use(was)
	_mass(b, wide, deep, tall, 2, Face.PUNCHED, P.BRICK, P.STONE_LIGHT, 83)
	var top := tall + 2 * STOREY
	_roof(b, wide, deep, top, P.BRICK, P.STONE_LIGHT)
	was = b.use(Tier.SKYLINE)
	var plain := b.clad(Surface.Kind.BRICK)
	b.block(Vector3(9.4, top + 3.0, -6.4), Vector3(5.0, 6.0, 5.0), P.BRICK)
	b.clad(plain)
	b.block(Vector3(9.4, top + 6.1, -6.4), Vector3(5.6, 0.3, 5.6), P.STONE_LIGHT)
	b.use(was)
	_name(b, "FIRE HOUSE 1", Vector3(-4.7, tall - 0.55, deep * 0.5), 0.62, P.WHITE, P.RED, true)


## A shop with rooms over it.
static func store(b: PoiBuilder, wide: float, deep: float, floors: int, title: String, tint: Color, trim: Color, accent: Color) -> void:
	var tall := 4.3
	var pane := wide * 0.5 - 2.3
	var front := [Parts.doorway(0, 1.7, 2.6, accent)]
	for way: float in [-1.0, 1.0]:
		front.append(Parts.clear_window(way * (1.4 + pane * 0.5), 0.6, pane, 2.2))
	var back := [Parts.doorway(-wide * 0.3, 1.3, 2.3, accent)]
	_walls(b, wide, deep, tall, tint, front, back, [], [], trim)
	b.block(Vector3(0, tall - 0.06, 0), Vector3(wide - 0.6, 0.12, deep - 0.6), P.CREAM)
	_inner(b, Vector2(-wide * 0.5 + 0.3, -3.6), Vector2(wide * 0.5 - 0.3, -3.6), 0.0, tall - 0.12, P.CREAM, [[wide * 0.72, 1.6]])
	Parts.counter(b, -3.4, -1.6, 4.4, 0.0, accent)
	PoiTrades.fit(b, title, [front, back, [], []], accent)
	b.lamp(Vector3(0, 2.8, 3), 9.0, 0.7)
	_mass(b, wide, deep, tall, floors - 1, Face.PUNCHED, tint, trim, title.hash() % 1000)
	_roof(b, wide, deep, tall + (floors - 1) * STOREY, tint, trim)
	_name(b, title, Vector3(0, tall - 0.55, deep * 0.5), 0.56, P.WHITE, accent)
	Parts.awning(b, 0, 3.4, deep * 0.5, wide - 1.0, 1.9, accent, P.CREAM)


# Between them

## The bank's square: planters, benches and a bent steel ribbon nobody ever understood.
static func _square(b: PoiBuilder) -> void:
	b.group(&"Square")
	for x: float in [16.0, 30.0, 44.0]:
		Parts.planter(b, x, -17.0, 5.0, 1.8, KERB, P.RED)
		Parts.bench(b, x, -19.4, 180.0, KERB)
	for spot: Vector2 in [Vector2(16, -30), Vector2(28, -36), Vector2(16, -40), Vector2(70, -16), Vector2(70, -28), Vector2(38, -36)]:
		_street_tree(b, spot)
	var was := b.use(Tier.SHELL)
	b.push(40, KERB, -27, 30)
	b.drum(Vector3.ZERO, 3.2, 0.35, P.STONE, 24)
	var before := Vector3(-2.2, 0.3, 0)
	for k in range(1, 15):
		var part := k / 14.0
		var next := Vector3(-2.2 + 4.4 * part, 0.3 + sin(part * PI) * 5.6, sin(part * TAU) * 1.3)
		b.bar(before, next, 1.0 - 0.6 * sin(part * PI), 0.3, P.RED, true)
		before = next
	b.pop()
	b.use(was)


## A tree in an iron grate, let into the pavement.
static func _street_tree(b: PoiBuilder, spot: Vector2, size := 0.9) -> void:
	var was := b.use(Tier.DETAIL)
	b.box(Vector3(spot.x, KERB + 0.005, spot.y), Vector3(1.8, 0.04, 1.8), P.CHARCOAL)
	b.box(Vector3(spot.x, KERB + 0.02, spot.y), Vector3(1.3, 0.04, 1.3), P.SOIL)
	b.use(was)
	b.push(0, KERB, 0)
	b.solid_box(Vector3(spot.x, 1.3 * size, spot.y), Vector3(0.45, 2.6 * size, 0.45))
	var dice := PlantShapes.dice_at(b.at.origin.x + spot.x, b.at.origin.z + spot.y)
	b.grown(&"oak", PlantShapes.variant_at(&"oak", dice), Vector3(spot.x, 0, spot.y), posmod(dice, 628) * 0.01, size)
	b.pop()


## A whole block left open: lawns, a pond, a bandstand, and the only trees in the middle of town.
static func _park(b: PoiBuilder) -> void:
	b.group(&"Park")
	var top := KERB + 0.05
	for lawn: Rect2 in [Rect2(-73, 13, 26, 26), Rect2(-39, 13, 26, 26), Rect2(-73, 47, 26, 26), Rect2(-39, 47, 26, 26)]:
		b.push(0, 0, 0)
		var plain := b.clad(Surface.Kind.LAWN)
		b.tread = &"grass"
		b.block(Vector3(lawn.get_center().x, top - 0.1, lawn.get_center().y), Vector3(lawn.size.x, 0.24, lawn.size.y), Color("5d7a3c"))
		b.tread = &""
		b.clad(plain)
		b.pop()
	b.push(-43, KERB, 43)
	b.drum(Vector3.ZERO, 5.2, 0.5, P.STONE_LIGHT, 28)
	b.turned([Vector2(5.4, 0.42), Vector2(5.4, 0.58), Vector2(4.7, 0.58), Vector2(4.7, 0.5)], 28, [P.CREAM])
	b.turned([Vector2(4.7, 0.52), Vector2(0, 0.52)], 28, [P.SKY.darkened(0.25)])
	b.turned([Vector2(1.1, 0.5), Vector2(0.8, 1.0), Vector2(0.4, 1.3), Vector2(0.35, 2.2), Vector2(1.7, 2.7), Vector2(1.7, 2.85), Vector2(0, 2.8)], 18, [P.STONE_LIGHT])
	b.solid_box(Vector3(0, 1.5, 0), Vector3(1.5, 2.6, 1.5))
	b.pop()
	b.push(0, top, 0)
	for spot: Vector2 in [Vector2(-69, 18), Vector2(-60, 27), Vector2(-52, 17), Vector2(-34, 20), Vector2(-22, 17), Vector2(-17, 31), Vector2(-29, 34), Vector2(-68, 35), Vector2(-70, 53), Vector2(-55, 68), Vector2(-68, 69), Vector2(-50, 52), Vector2(-17, 52), Vector2(-18, 68), Vector2(-35, 70)]:
		b.solid_box(Vector3(spot.x, 1.3, spot.y), Vector3(0.5, 2.6, 0.5))
		var dice := PlantShapes.dice_at(spot.x * 3.0, spot.y * 7.0)
		b.grown(&"oak", PlantShapes.variant_at(&"oak", dice), Vector3(spot.x, 0, spot.y), posmod(dice, 628) * 0.01, 1.0 + (posmod(dice, 40)) * 0.01)
	b.pop()
	for spot: Array in [[-43.0, 33.0, 0.0], [-43.0, 53.0, 180.0], [-53.0, 43.0, 90.0], [-33.0, 43.0, -90.0]]:
		Parts.bench(b, spot[0], spot[1], spot[2], KERB)
	# The bandstand.
	b.group(&"Bandstand")
	b.push(-28, top, 58, 45)
	b.block(Vector3(0, 0.12, 0), Vector3(8.4, 0.3, 8.4), P.TIMBER)
	for k in 8:
		var way := Vector2.from_angle(TAU * (k + 0.5) / 8.0) * 4.0
		b.block(Vector3(way.x, 1.8, way.y), Vector3(0.22, 3.2, 0.22), P.WHITE)
	b.hull(PoiBuilder.corners_of(Rect2(-4.6, -4.6, 9.2, 9.2), 3.4, Rect2(-0.4, -0.4, 0.8, 0.8), 5.6), P.GREEN)
	b.pop()


static func _street_things(b: PoiBuilder) -> void:
	b.group(&"StreetThings")
	b.push(0, KERB, 0)
	for turn in 4:
		b.push(0, 0, 0, turn * 90.0)
		for x: float in [22.0, 44.0, 66.0]:
			Parts.streetlamp(b, x, 11.4, 180.0)
			Parts.streetlamp(b, -x + 8.0, 11.4, 180.0)
		for x: float in [-60.0, -30.0, 30.0, 60.0]:
			Parts.streetlamp(b, x, 93.4, 180.0)
		_signal(b, 11.6, 11.6)
		b.pop()
	b.pop()
	for spot: Vector2 in [Vector2(94.6, -66), Vector2(94.6, -20), Vector2(94.6, 26), Vector2(94.6, 57), Vector2(-94.6, 44), Vector2(-94.6, 75), Vector2(-42, -93.8), Vector2(-70, -93.8), Vector2(16, -93.8), Vector2(68, -93.8), Vector2(-12, 94), Vector2(-44, 94)]:
		_street_tree(b, spot, 0.8)
	_bus_stop(b, -29.0, -11.6, 0.0)
	_bus_stop(b, 60.0, 11.8, 180.0)
	for spot: Array in [[-66.0, -20.0, 20.0], [-67.4, -21.0, 50.0], [71.0, -74.0, 0.0], [120.0, -9.0, 15.0]]:
		Parts.crate(b, spot[0], KERB, spot[1], spot[2])


## Traffic lights on a long arm, dead for years.
static func _signal(b: PoiBuilder, x: float, z: float) -> void:
	var was := b.use(Tier.DETAIL)
	b.push(x, 0, z)
	b.drum(Vector3.ZERO, 0.11, 6.0, P.STEEL_DARK, 10)
	b.box(Vector3(0, 0.25, 0), Vector3(0.45, 0.5, 0.45), P.CONCRETE)
	b.bar(Vector3(0, 5.8, 0), Vector3(-7.5, 6.2, 0), 0.13, 0.13, P.STEEL_DARK)
	for off: float in [-7.2, -4.0]:
		b.box(Vector3(off, 5.5, 0), Vector3(0.36, 1.1, 0.32), P.CHARCOAL)
		var glass: Array[Color] = [Color("5e1f1c"), Color("66511c"), Color("1e4a34")]
		for k in 3:
			for side: float in [-1.0, 1.0]:
				b.box(Vector3(off, 5.86 - k * 0.34, side * 0.17), Vector3(0.22, 0.22, 0.04), glass[k])
	b.pop()
	b.use(was)


static func _bus_stop(b: PoiBuilder, x: float, z: float, yaw: float) -> void:
	b.push(x, KERB, z - 1.6 if yaw == 0.0 else z + 1.6, yaw)
	b.block(Vector3(0, 2.55, 0), Vector3(5.0, 0.14, 1.9), P.STEEL_DARK)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 2.35, 1.25, -0.8), Vector3(0.12, 2.5, 0.12), P.STEEL_DARK)
		b.block(Vector3(side * 2.35, 1.25, 0.8), Vector3(0.12, 2.5, 0.12), P.STEEL_DARK)
	b.block(Vector3(0, 0.55, -0.85), Vector3(4.6, 0.9, 0.08), P.TEAL)
	b.pop()
	Parts.bench(b, x, z - 1.9 if yaw == 0.0 else z + 1.9, yaw, KERB)
