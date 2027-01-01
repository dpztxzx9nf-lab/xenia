class_name PoiKitSuburb
extends RefCounted
## Maple Heights, the suburb between Kelp Bay City and the valley. One through road, a crescent and
## two dead ends hang off it, so nobody drives past a house who does not live there. The shops
## stand at the way in, the school and the park in the middle, where every child can walk to them.
##
## Every house can be walked into, front to back and up the stairs. The through road itself is
## WorldRoadSplines' own; the side streets are paint on level ground.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Parts := preload("res://scripts/world_gen/poi/poi_parts.gd")
const City := preload("res://scripts/world_gen/poi/poi_kit_city.gd")
const Props := preload("res://scripts/world_gen/poi/poi_props.gd")

enum House { RANCH, COLONIAL, BUNGALOW }

const FLOOR := 0.16  # Every floor here is this far over the pad.
const UP := 3.1  # And the upper one of a colonial this far over that.
const HALF := 3.6  # Of a side street.
const WALK := 6.0  # From the middle of a street to that of its pavement.
const BULB := 11.0  # Where a dead end turns round.

## Side streets, as the stops of a smooth line: a crescent and two dead ends.
const BIRCH: Array[Vector2] = [Vector2(54, 150), Vector2(98, 142), Vector2(132, 112), Vector2(142, 55), Vector2(136, -10), Vector2(108, -66), Vector2(58, -98), Vector2(4, -98), Vector2(-36, -76), Vector2(-52, -45)]
const CEDAR: Array[Vector2] = [Vector2(46, 118), Vector2(8, 128), Vector2(-36, 130), Vector2(-84, 122)]
const DOGWOOD: Array[Vector2] = [Vector2(103, -72), Vector2(122, -104), Vector2(126, -140)]

## [x, z, yaw, kind, walls, roof, doors]. suburb_rooms.gd furnishes them by the same rows, and
## no_fake_props/spots.gd names them maple_1 to maple_24.
const HOUSES: Array[Array] = [
	[93.4, 123.0, 28.0, House.BUNGALOW, P.SAGE, P.SHAKE, P.BRICK_DARK],
	[120.7, 88.5, 78.0, House.RANCH, P.CREAM, P.BRICK_DARK, P.TEAL],
	[123.7, 61.4, 87.0, House.COLONIAL, P.WHITE, P.SLATE, P.RED],
	[124.0, 33.2, 93.0, House.RANCH, P.BRICK, P.SLATE_LIGHT, P.WHITE],
	[120.5, 2.4, 102.0, House.BUNGALOW, P.MUSTARD, P.BRICK_DARK, P.NAVY],
	[104.8, -39.3, 119.0, House.COLONIAL, P.SKY, P.SHAKE, P.MUSTARD],
	[87.6, -60.8, 139.0, House.RANCH, P.WHITE, P.GREEN, P.GREEN],
	[63.8, -76.5, 156.0, House.BUNGALOW, P.CREAM, P.SLATE_LIGHT, P.RED],
	[112.9, 154.5, -152.0, House.COLONIAL, P.CREAM, P.BRICK_DARK, P.NAVY],
	[146.2, 123.5, -119.0, House.RANCH, P.SAGE, P.SHAKE, P.MUSTARD],
	[156.8, 91.2, -100.0, House.BUNGALOW, P.WHITE, P.NAVY, P.NAVY],
	[159.8, 61.3, -93.0, House.RANCH, P.SKY, P.SLATE_LIGHT, P.WHITE],
	[159.9, 31.6, -87.0, House.COLONIAL, P.BRICK, P.SLATE, P.GREEN],
	[156.9, 1.4, -80.0, House.RANCH, P.WHITE, P.BRICK_DARK, P.RED],
	[127.0, -70.2, -53.0, House.BUNGALOW, P.TEAL, P.SLATE_LIGHT, P.CREAM],
	[76.5, -110.2, -24.0, House.COLONIAL, P.SAGE, P.SHAKE, P.WHITE],
	[41.9, -119.1, -5.0, House.RANCH, P.MUSTARD, P.SLATE, P.BRICK_DARK],
	[-15.8, 148.2, -178.0, House.RANCH, P.CREAM, P.SHAKE, P.NAVY],
	[-46.9, 147.0, 172.0, House.BUNGALOW, P.BRICK, P.SLATE_LIGHT, P.CREAM],
	[-75.5, 141.9, 169.0, House.COLONIAL, P.WHITE, P.BRICK_DARK, P.TEAL],
	[-15.3, 112.2, 2.0, House.COLONIAL, P.MUSTARD, P.SHAKE, P.BRICK_DARK],
	[-42.1, 111.3, -8.0, House.RANCH, P.WHITE, P.SLATE, P.NAVY],
	[141.7, -104.2, -103.0, House.RANCH, P.BRICK, P.SLATE_LIGHT, P.CREAM],
	[105.6, -118.2, 85.0, House.COLONIAL, P.CREAM, P.GREEN, P.GREEN],
]
const SCHOOL := Vector3(-72, 34, 150)  # x, z and yaw.
const SHOPS := Vector3(6, 179, 90)
const PARK := Vector2(66, 18)
const TOWER := Vector2(-62, -112)

const PLASTER := Color("ded5c1")
## How families painted their rooms: [walls, what is under the chair rail], boards where that is timber.
## Strong colours, because world paint turns faint ones grey, and a faint blue counts as steel.
const FAMILIES: Array[Array] = [
	[Color("bcd596"), Color("7f9e58")], [Color("efdcae"), P.TIMBER_LIGHT], [Color("a3cbe6"), Color("4f86b0")],
	[Color("eeb596"), Color("b8573a")], [Color("f0cf74"), Color("f0e6d0")], [Color("93cfc0"), P.TIMBER],
]
const RAIL := 0.92  # The height of a chair rail.
const CHALK := Color("cfd9c4")  # The school's walls.


## Paint the home that is built next as this family did. Call it with -1 when it is done.
static func family(b: PoiBuilder, k: int) -> void:
	b.home = FAMILIES[posmod(k, FAMILIES.size())] if k >= 0 else []


static func maple_heights(b: PoiBuilder) -> void:
	_streets(b)
	for i in HOUSES.size():
		var row := HOUSES[i]
		b.group(StringName("House%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		family(b, i)
		match row[3]:
			House.RANCH: ranch(b, row[4], row[5], row[6])
			House.COLONIAL: colonial(b, row[4], row[5], row[6])
			House.BUNGALOW: bungalow(b, row[4], row[5], row[6])
		family(b, -1)
		b.pop()
		b.push(row[0], 0, row[1], row[2])
		_yard(b, i, row[3])
		b.pop()
	b.group(&"School")
	b.push(SCHOOL.x, FLOOR, SCHOOL.y, SCHOOL.z)
	school(b)
	b.pop()
	b.push(SCHOOL.x, 0, SCHOOL.y, SCHOOL.z)
	_school_yard(b)
	b.pop()
	b.group(&"Shops")
	b.push(SHOPS.x, FLOOR, SHOPS.y, SHOPS.z)
	shops(b)
	b.pop()
	b.group(&"Park")
	b.push(PARK.x, 0, PARK.y)
	_park(b)
	b.pop()
	b.group(&"Tower")
	Parts.water_tower(b, TOWER.x, TOWER.y, 19.0, 5.4, "MAPLE HEIGHTS", P.SKY, P.WHITE, 40.0)


# Streets

## A smooth line through the stops, with `from` and `to` metres left off its ends.
static func line_of(stops: Array[Vector2], from := 0.0, to := 0.0) -> Array[Vector2]:
	var all: Array[Vector2] = []
	for i in stops.size() - 1:
		var before := stops[i - 1] if i > 0 else stops[0] * 2.0 - stops[1]
		var after := stops[i + 2] if i + 2 < stops.size() else stops[-1] * 2.0 - stops[-2]
		for k in 10:
			all.append(stops[i].cubic_interpolate(stops[i + 1], before, after, k / 10.0))
	all.append(stops[-1])
	var kept: Array[Vector2] = []
	for spot in all:
		if spot.distance_to(all[0]) >= from and spot.distance_to(all[-1]) >= to:
			kept.append(spot)
	if from > 0.0:
		kept.push_front(all[0].move_toward(kept[0], from))
	if to > 0.0:
		kept.append(all[-1].move_toward(kept[-1], to))
	return kept


static func _beside(line: Array[Vector2], off: float) -> Array[Vector2]:
	var found: Array[Vector2] = []
	for i in line.size():
		var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		found.append(line[i] + Vector2(-way.y, way.x) * off)
	return found


static func _streets(b: PoiBuilder) -> void:
	b.group(&"Streets")
	for street: Array in [[BIRCH, 5.0, 5.0, 9.0, 9.0], [CEDAR, 5.0, 0.0, 9.0, 13.0], [DOGWOOD, 3.4, 0.0, 8.0, 13.0]]:
		var stops: Array[Vector2] = []
		stops.assign(street[0])
		var line := line_of(stops, street[1], street[2])
		b.path(line, HALF * 2.0, P.ASPHALT)
		for side: float in [-1.0, 1.0]:
			b.path(_beside(line_of(stops, street[3], street[4]), side * WALK), 1.7, P.CONCRETE, 0.06)
			var was := b.use(Tier.DETAIL)
			# The kerbs stop short of the avenue they come from.
			var kerb := line_of(stops, street[1] + 3.0, street[2] + 3.0 if street[2] > 0.0 else 0.0)
			b.path(_beside(kerb, side * (HALF + 0.12)), 0.24, P.CONCRETE, 0.12)
			b.use(was)
		if street[2] == 0.0:
			_bulb(b, stops[-1])
	var was := b.use(Tier.DETAIL)
	for spot: Vector3 in [Vector3(84, 138.4, 160), Vector3(133.4, 70, 90), Vector3(128.2, -14.0, 100), Vector3(88.6, -72.6, 150), Vector3(20.0, -92.0, 180), Vector3(-10, 122.4, 180), Vector3(-62, 119.6, 170), Vector3(116.8, -108, 80)]:
		Parts.streetlamp(b, spot.x, spot.y, spot.z)
	for spot: Vector2 in [Vector2(109, 129), Vector2(134.2, 46), Vector2(134.6, -34), Vector2(40, -93.4), Vector2(-26, 124.2), Vector2(131.4, -118)]:
		Props.hydrant(b, spot.x, spot.y)
	b.use(was)
	# Street trees on the strip of grass, a little irregular as they are after sixty years.
	for spot: Vector2 in [Vector2(77, 153), Vector2(119, 112), Vector2(149.6, 76), Vector2(150.4, 46), Vector2(134, 18), Vector2(147, -12), Vector2(114, -44), Vector2(96, -88), Vector2(58, -105.6), Vector2(22, -106), Vector2(-22, -96),
			Vector2(26, 131.6), Vector2(-30, 137.8), Vector2(-60, 134.4), Vector2(3, 119), Vector2(-28, 121.6), Vector2(132, -90)]:
		Parts.tree(b, spot.x, spot.y, 0.95 + 0.25 * absf(sin(spot.x)))
	# And a row down each side of the avenue, clear of where the streets and drives come out.
	for spot: Vector2 in [Vector2(70, 184), Vector2(74, 170), Vector2(38, 134), Vector2(58, 112), Vector2(30, 100), Vector2(50, 88), Vector2(20, 76), Vector2(41, 65), Vector2(10, 52), Vector2(30, 40), Vector2(-6, 14), Vector2(14, 6), Vector2(-22, -8), Vector2(-14, -34), Vector2(-76, -38), Vector2(-84, -72), Vector2(-112, -50), Vector2(-122, -80), Vector2(-150, -52), Vector2(-160, -80)]:
		Parts.tree(b, spot.x, spot.y, 1.0 + 0.2 * absf(sin(spot.y)))
	# The woods behind the last gardens, where nobody has built yet.
	for spot: Vector2 in [Vector2(-104, 92), Vector2(-112, 70), Vector2(-120, 48), Vector2(-112, 112), Vector2(-104, 146), Vector2(-60, 168), Vector2(-28, 172), Vector2(76, 178), Vector2(92, 184), Vector2(140, 156), Vector2(184, 104), Vector2(188, 48), Vector2(184, 16),
			Vector2(152, -36), Vector2(170, -54), Vector2(164, -128), Vector2(84, -146), Vector2(60, -142), Vector2(22, -146), Vector2(-8, -128), Vector2(-30, -120), Vector2(-90, -96), Vector2(-104, -118), Vector2(-124, -28), Vector2(-140, 6)]:
		Parts.tree(b, spot.x, spot.y, 1.15 + 0.3 * absf(cos(spot.y)))


static func _bulb(b: PoiBuilder, mid: Vector2) -> void:
	for ring: Array in [[BULB, P.ASPHALT, 0.095], [2.6, P.LEAF.darkened(0.25), 0.13]]:
		for k in 24:
			var a: Vector2 = Vector2.from_angle(TAU * k / 24.0) * float(ring[0])
			var c: Vector2 = Vector2.from_angle(TAU * (k + 1) / 24.0) * float(ring[0])
			b.face([Vector3(mid.x, ring[2], mid.y), Vector3(mid.x + a.x, ring[2], mid.y + a.y), Vector3(mid.x + c.x, ring[2], mid.y + c.y)], Vector3(mid.x, -50, mid.y), ring[1])
	Parts.tree(b, mid.x, mid.y, 0.9)


# What homes are made of. Fronts face +z and floors are at y = 0.

static func _floor(b: PoiBuilder, area: Rect2, tint := P.TIMBER_LIGHT, y := 0.0) -> void:
	City._tiles(b, area, y, tint, Surface.Kind.WOOD if tint == P.TIMBER_LIGHT or tint == P.TIMBER else Surface.Kind.PLAIN)


## Outer walls that are painted on their inside.
static func _shell(b: PoiBuilder, wide: float, deep: float, tall: float, tint: Color, front: Array, back: Array, right: Array, left: Array, trim: Color, paint := PLASTER, made := PoiBuilder.GUESS) -> void:
	City._walls(b, wide, deep, tall, tint, front, back, right, left, trim, made)
	var was := b.use(Tier.DETAIL)
	var plain := b.clad(Surface.Kind.PLAIN)
	b.shaded(false)
	var sides: Array[Array] = [front, right, back, left]
	for side in 4:
		b.push(0, 0, 0, side * 90.0)
		var long := (wide if side % 2 == 0 else deep) * 0.5 - Parts.WALL
		_lining(b, long, (deep if side % 2 == 0 else wide) * 0.5 - Parts.WALL - 0.012, tall, sides[side], paint)
		b.pop()
	b.shaded(true)
	b.clad(plain)
	b.use(was)


## Paint on the inside of a wall that faces +z, from -long to long, round its holes.
static func _lining(b: PoiBuilder, long: float, z: float, tall: float, holes: Array, paint: Color) -> void:
	var cuts: Array[float] = [-long, long]
	for hole: Dictionary in holes:
		cuts.append(clampf(hole["at"].position.x, -long, long))
		cuts.append(clampf(hole["at"].end.x, -long, long))
	cuts.sort()
	for i in cuts.size() - 1:
		var x0 := cuts[i]
		var x1 := cuts[i + 1]
		if x1 - x0 < 0.01:
			continue
		var y := 0.0
		var over: Array = holes.filter(func(hole: Dictionary) -> bool: return hole["at"].position.x < (x0 + x1) * 0.5 and hole["at"].end.x > (x0 + x1) * 0.5)
		over.sort_custom(func(one: Dictionary, other: Dictionary) -> bool: return one["at"].position.y < other["at"].position.y)
		for hole: Dictionary in over + [{"at": Rect2(0, tall, 1, 1)}]:
			var top: float = hole["at"].position.y
			if top - y > 0.01:
				var low := minf(top, RAIL) if paint == PLASTER and not b.home.is_empty() else y
				if low > y:
					_paint(b, x0, x1, y, low, z, b.home[1])
					if low == RAIL:
						b.box(Vector3((x0 + x1) * 0.5, RAIL, z - 0.012), Vector3(x1 - x0, 0.07, 0.04), P.WHITE)
				if top > maxf(low, y) + 0.001:
					_paint(b, x0, x1, maxf(low, y), top, z, b.home[0] if paint == PLASTER and not b.home.is_empty() else paint)
			y = hole["at"].end.y


static func _paint(b: PoiBuilder, x0: float, x1: float, low: float, top: float, z: float, tint: Color) -> void:
	var was := b.clad(Surface.Kind.WOOD) if tint == P.TIMBER or tint == P.TIMBER_LIGHT else b.clad(Surface.Kind.PLAIN)
	b.face([Vector3(x0, low, z), Vector3(x1, low, z), Vector3(x1, top, z), Vector3(x0, top, z)], Vector3(x0, low, z + 9.0), tint)
	b.clad(was)


static func _lid(b: PoiBuilder, wide: float, deep: float, tall: float) -> void:
	var plain := b.clad(Surface.Kind.PLAIN)
	b.block(Vector3(0, tall - 0.06, 0), Vector3(wide - 0.6, 0.12, deep - 0.6), P.CREAM)
	b.clad(plain)


## A sectional garage door rolled up under the ceiling, and its tracks.
static func _rolled(b: PoiBuilder, x: float, z: float, wide: float, y: float, tint: Color) -> void:
	var was := b.use(Tier.DETAIL)
	b.box(Vector3(x, y - 0.12, z - 1.6), Vector3(wide, 0.07, 2.4), tint)
	b.box(Vector3(x, y - 0.24, z - 0.42), Vector3(wide, 0.34, 0.08), tint)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(x + side * (wide * 0.5 + 0.05), y * 0.5, z - 0.4), Vector3(0.06, y, 0.08), P.STEEL)
	b.use(was)


## One long roof over everything, the garage in the same line as the rooms: 21.6 by 9.
static func ranch(b: PoiBuilder, tint: Color, roof: Color, accent: Color) -> void:
	var wide := 21.6
	var deep := 9.0
	var tall := 2.9
	b.plinth(Rect2(-wide * 0.5 - 0.2, -deep * 0.5 - 0.2, wide + 0.4, deep + 0.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	b.plinth(Rect2(-4.2, deep * 0.5, 4.4, 1.7), -0.01, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	_shell(b, wide, deep, tall, tint,
		[Parts.doorway(-2.0, 1.3, 2.25, accent), Parts.clear_window(-8.0, 0.9, 2.0, 1.4), Parts.clear_window(1.4, 0.7, 2.6, 1.6), Parts.gap(7.2, 4.8, 2.35)],
		[Parts.doorway(-0.8, 1.2, 2.2, accent), Parts.clear_window(4.0, 1.4, 0.8, 0.7), Parts.clear_window(-7.0, 1.2, 1.4, 0.9)],
		[], [Parts.clear_window(-2.4, 0.9, 1.6, 1.3)], P.WHITE)
	_lid(b, wide, deep, tall)
	b.push(0, tall, 0)
	Parts.gable(b, wide, deep, 2.3, roof, tint)
	b.pop()
	# The porch roof is a smaller gable that looks at the street.
	b.push(-2.0, 2.55, deep * 0.5 + 0.75, 90)
	Parts.gable(b, 2.1, 3.6, 0.9, roof, tint, P.WHITE, 0.25)
	b.pop()
	for x: float in [-3.6, -0.4]:
		b.block(Vector3(x, 1.28, deep * 0.5 + 1.5), Vector3(0.16, 2.56, 0.16), P.WHITE)
	Parts.chimney(b, 3.0, -1.4, tall, tall + 3.0, 0.9)
	_shutters(b, -8.0, 0.9, 2.0, 1.4, deep * 0.5, accent)
	_shutters(b, 1.4, 0.7, 2.6, 1.6, deep * 0.5, accent)
	b.shaded(false)
	_floor(b, Rect2(-10.5, -4.2, 14.2, 8.4))
	City._inner(b, Vector2(-10.5, -0.4), Vector2(-1.6, -0.4), 0.0, tall - 0.12, PLASTER, [[6.6, 1.3]], P.WHITE)
	City._inner(b, Vector2(-6.2, -4.2), Vector2(-6.2, -0.5), 0.0, tall - 0.12, PLASTER, [[2.6, 1.3]], P.WHITE)
	City._inner(b, Vector2(-5.6, -0.3), Vector2(-5.6, 4.2), 0.0, tall - 0.12, PLASTER, [[1.2, 1.3]], P.WHITE)
	City._inner(b, Vector2(-1.6, -4.2), Vector2(-1.6, -0.3), 0.0, tall - 0.12, PLASTER)
	City._inner(b, Vector2(3.8, -4.2), Vector2(3.8, 4.2), 0.0, tall - 0.12, PLASTER, [[3.4, 1.3]], P.WHITE)
	_kitchen(b, 1.6, -1.0, 2.2, accent)
	_bath(b, -2.6, -3.1, 0.0)
	_sofa(b, -3.6, 3.5, 180.0, accent)
	_television(b, 3.35, 2.4, -90.0)
	_rug(b, 0.4, 2.0, Vector2(3.0, 2.2), accent)
	b.shaded(true)
	b.lamp(Vector3(-1.0, 2.5, 2.0), 7.0, 0.6)
	_rolled(b, 7.2, deep * 0.5, 4.8, 2.4, P.WHITE)


## Two floors under a steep roof, with the garage in a wing of its own: 16.6 by 9 in all.
static func colonial(b: PoiBuilder, tint: Color, roof: Color, accent: Color) -> void:
	b.plinth(Rect2(-8.4, -4.7, 17.0, 9.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	b.plinth(Rect2(3.8, 4.5, 3.2, 1.6), -0.01, P.STONE_LIGHT, P.STONE_LIGHT, 0.5, 0.45)
	b.push(3.4, 0, 0)
	_shell(b, 10.0, 9.0, UP, tint, [Parts.doorway(2.0, 1.4, 2.3, accent), Parts.clear_window(-3.0, 0.8, 2.0, 1.6)],
		[Parts.doorway(0.2, 1.2, 2.2, accent), Parts.clear_window(-3.0, 1.2, 1.4, 1.0)], [], [Parts.gap(-2.0, 1.3, 2.2)], P.WHITE)
	b.push(0, UP, 0)
	_shell(b, 10.0, 9.0, 2.75, tint, [Parts.clear_window(-3.4, 0.8, 1.3, 1.4), Parts.clear_window(-0.6, 0.8, 1.3, 1.4), Parts.clear_window(3.2, 0.8, 1.3, 1.4)],
		[Parts.clear_window(3.2, 0.8, 1.3, 1.3), Parts.clear_window(0.6, 0.8, 1.3, 1.3)], [Parts.clear_window(2.6, 0.9, 1.2, 1.2)], [Parts.clear_window(2.0, 0.8, 1.3, 1.3)], P.WHITE)
	_lid(b, 10.0, 9.0, 2.75)
	b.push(0, 2.75, 0)
	Parts.gable(b, 10.0, 9.0, 3.2, roof, tint)
	b.pop()
	b.pop()
	b.pop()
	Parts.chimney(b, 8.95, 1.2, -0.3, UP + 7.0, 1.1)
	for x: float in [0.0, 2.8, 6.6]:
		_shutters(b, x, UP + 0.8, 1.3, 1.4, 4.5, accent)
	_shutters(b, 0.4, 0.8, 2.0, 1.6, 4.5, accent)
	# A little pediment on two columns over the door.
	b.push(5.4, 2.6, 5.15, 90)
	Parts.gable(b, 1.5, 2.6, 0.8, roof, P.WHITE, P.WHITE, 0.15)
	b.pop()
	for x: float in [4.3, 6.5]:
		b.drum(Vector3(x, 0, 5.75), 0.11, 2.62, P.WHITE, 10)
	b.push(-5.0, 0, -0.3)
	var painted := b.home
	b.home = []
	_shell(b, 6.6, 7.8, 2.8, tint, [Parts.gap(0, 4.6, 2.3)], [Parts.clear_window(0, 1.3, 1.4, 0.9)], [Parts.gap(1.7, 1.3, 2.2)], [], P.WHITE)
	_lid(b, 6.6, 7.8, 2.8)
	b.push(0, 2.8, 0, 90)
	Parts.gable(b, 7.8, 6.6, 2.0, roof, tint, P.WHITE, 0.35)
	b.pop()
	_rolled(b, 0, 3.9, 4.6, 2.35, P.WHITE)
	b.home = painted
	b.pop()
	b.shaded(false)
	# The stairs climb along the outer wall to a landing at the back.
	var hole := Rect2(6.75, -1.0, 1.35, 3.3)
	City._deck(b, Rect2(-1.3, -4.2, 9.4, 8.4), hole, UP, PLASTER, 0.24)
	_floor(b, Rect2(-1.3, -4.2, 9.4, 8.4))
	for part: Rect2 in [Rect2(-1.3, -4.2, 8.05, 8.4), Rect2(6.75, -4.2, 1.35, 3.2), Rect2(6.75, 2.3, 1.35, 1.9)]:
		_floor(b, part, P.TIMBER, UP)
	Parts.flight(b, Vector3(7.45, 0, 3.4), Vector3(7.45, UP, -1.0), 1.2, P.TIMBER, P.WHITE, 0)
	Parts.rail(b, Vector3(6.7, UP, -0.95), Vector3(6.7, UP, 2.3), P.WHITE, 0.95, 3)
	Parts.rail(b, Vector3(6.75, UP, 2.34), Vector3(8.1, UP, 2.34), P.WHITE, 0.95, 3)
	City._inner(b, Vector2(-1.3, -0.4), Vector2(6.0, -0.4), 0.0, UP - 0.24, PLASTER, [[5.6, 1.6]], P.WHITE)
	City._inner(b, Vector2(5.3, -4.2), Vector2(5.3, 4.2), UP, 2.63, PLASTER, [[2.2, 1.2], [6.6, 1.2]], P.WHITE)
	City._inner(b, Vector2(-1.3, 0.2), Vector2(5.2, 0.2), UP, 2.63, PLASTER)
	_kitchen(b, 1.4, -1.6, 2.4, accent)
	_sofa(b, -0.8, 1.6, 90.0, accent)
	_rug(b, 1.8, 2.0, Vector2(2.6, 2.6), accent)
	_television(b, 3.4, 0.05, 0.0)
	b.shaded(true)
	b.lamp(Vector3(1.6, 2.6, 2.0), 7.0, 0.6)


## Low and deep with a porch right across its front, its gable to the street: 11 by 10.
static func bungalow(b: PoiBuilder, tint: Color, roof: Color, accent: Color) -> void:
	var wide := 11.0
	var deep := 10.0
	var tall := 2.9
	b.plinth(Rect2(-wide * 0.5 - 0.2, -deep * 0.5 - 0.2, wide + 0.4, deep + 3.1), 0.0, P.TIMBER_LIGHT, P.STONE, 0.5, 0.45)
	_shell(b, wide, deep, tall, tint,
		[Parts.doorway(0, 1.4, 2.25, accent), Parts.clear_window(-3.3, 0.8, 2.2, 1.5), Parts.clear_window(3.3, 0.8, 2.2, 1.5)],
		[Parts.doorway(-2.4, 1.2, 2.2, accent), Parts.clear_window(3.4, 1.0, 1.4, 1.2)], [Parts.clear_window(-2.4, 1.0, 1.6, 1.2)], [Parts.clear_window(2.2, 1.0, 1.6, 1.2)], P.WHITE)
	_lid(b, wide, deep, tall)
	b.push(0, tall, 0, 90)
	Parts.gable(b, deep, wide, 2.7, roof, tint)
	b.pop()
	Parts.porch(b, 0, deep * 0.5, wide - 0.4, 2.7, 2.3, roof, P.WHITE)
	for side: float in [-1.0, 1.0]:
		Parts.rail(b, Vector3(side * (wide * 0.5 - 0.4), 0, deep * 0.5 + 2.45), Vector3(side * 1.5, 0, deep * 0.5 + 2.45), P.WHITE, 0.95, 3)
	# A small window up in the gable.
	var was := b.use(Tier.DETAIL)
	b.box(Vector3(0, tall + 1.1, deep * 0.5 + 0.03), Vector3(1.5, 0.9, 0.08), P.WHITE)
	b.box(Vector3(0, tall + 1.1, deep * 0.5 + 0.06), Vector3(1.26, 0.68, 0.08), City.GLASS[1])
	b.use(was)
	Parts.chimney(b, -wide * 0.5 - 0.35, 1.0, -0.3, tall + 2.6, 0.95)
	b.shaded(false)
	_floor(b, Rect2(-5.2, -4.7, 10.4, 9.4))
	City._inner(b, Vector2(-5.2, -0.3), Vector2(5.2, -0.3), 0.0, tall - 0.12, PLASTER, [[2.4, 1.3], [8.0, 1.6]], P.WHITE)
	City._inner(b, Vector2(-0.4, -4.7), Vector2(-0.4, -0.4), 0.0, tall - 0.12, PLASTER)
	_kitchen(b, 1.7, -1.9, 1.8, accent, 90.0)
	_sofa(b, -4.6, 2.0, 90.0, accent)
	_rug(b, -2.4, 2.0, Vector2(2.4, 2.8), accent)
	_television(b, -0.4, 0.15, 0.0)
	b.shaded(true)
	b.lamp(Vector3(0, 2.5, 2.2), 7.0, 0.6)


static func _shutters(b: PoiBuilder, x: float, y: float, wide: float, tall: float, z: float, tint: Color) -> void:
	var was := b.use(Tier.DETAIL)
	for side: float in [-1.0, 1.0]:
		var at := x + side * (wide * 0.5 + 0.36)
		b.box(Vector3(at, y + tall * 0.5, z + 0.03), Vector3(0.42, tall + 0.1, 0.06), tint)
		for k in 2:
			b.box(Vector3(at, y + tall * (0.27 + 0.46 * k), z + 0.05), Vector3(0.3, tall * 0.36, 0.06), tint.darkened(0.16))
	b.use(was)


# Inside

## A stove, a sink and an island with its worktop bare.
static func _kitchen(b: PoiBuilder, x: float, z: float, wide: float, tint: Color, yaw := 0.0) -> void:
	Parts.counter(b, x, z, wide, yaw, tint)


static func _sofa(b: PoiBuilder, x: float, z: float, yaw: float, tint: Color) -> void:
	var was := b.use(Tier.DETAIL)
	var plain := b.clad(Surface.Kind.CANVAS)
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.32, 0), Vector3(2.1, 0.64, 0.86))
	b.box(Vector3(0, 0.24, 0), Vector3(2.0, 0.26, 0.82), tint.darkened(0.2))
	b.box(Vector3(0, 0.58, -0.33), Vector3(2.0, 0.62, 0.22), tint.darkened(0.1), Basis(Vector3.RIGHT, -0.12))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.96, 0.36, 0), Vector3(0.2, 0.52, 0.86), tint.darkened(0.1))
		b.box(Vector3(side * 0.43, 0.43, 0.06), Vector3(0.84, 0.16, 0.68), tint, Basis(Vector3.UP, side * 0.03))
	b.pop()
	b.clad(plain)
	b.use(was)


static func _television(b: PoiBuilder, x: float, z: float, yaw: float) -> void:
	var was := b.use(Tier.DETAIL)
	b.push(x, 0, z, yaw)
	b.block(Vector3(0, 0.28, 0.2), Vector3(1.5, 0.5, 0.4), P.TIMBER_DARK)
	b.box(Vector3(0, 0.98, 0.18), Vector3(1.3, 0.76, 0.08), P.CHARCOAL)
	b.box(Vector3(0, 0.99, 0.225), Vector3(1.2, 0.66, 0.02), Color("161b22"))
	b.box(Vector3(0, 0.56, 0.18), Vector3(0.4, 0.08, 0.2), P.CHARCOAL)
	b.pop()
	b.use(was)


static func _rug(b: PoiBuilder, x: float, z: float, size: Vector2, tint: Color) -> void:
	City._tiles(b, Rect2(x - size.x * 0.5, z - size.y * 0.5, size.x, size.y), 0.012, tint.darkened(0.25), Surface.Kind.CANVAS)
	City._tiles(b, Rect2(x - size.x * 0.5 + 0.25, z - size.y * 0.5 + 0.25, size.x - 0.5, size.y - 0.5), 0.024, tint.lerp(P.CREAM, 0.5), Surface.Kind.CANVAS)


## A tub along the wall, dry.
static func _bath(b: PoiBuilder, x: float, z: float, yaw: float) -> void:
	var was := b.use(Tier.DETAIL)
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.28, 0), Vector3(0.8, 0.56, 1.7))
	b.box(Vector3(0, 0.1, 0), Vector3(0.7, 0.12, 1.6), P.WHITE)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.36, 0.28, 0), Vector3(0.09, 0.56, 1.7), P.WHITE)
		b.box(Vector3(0, 0.28, side * 0.81), Vector3(0.64, 0.56, 0.09), P.WHITE)
	b.pipe(Vector3(0, 0.56, -0.78), Vector3(0, 0.82, -0.78), 0.02, P.STEEL, 6)
	b.pipe(Vector3(0, 0.8, -0.78), Vector3(0, 0.78, -0.6), 0.02, P.STEEL, 6)
	b.pop()
	b.use(was)


# Gardens

## The drive and path to the street, a letter box, and what this family did out of doors.
static func _yard(b: PoiBuilder, i: int, kind: House) -> void:
	var gate: float = {House.RANCH: 7.2, House.COLONIAL: -5.0, House.BUNGALOW: 8.0}[kind]
	var door: float = {House.RANCH: -2.0, House.COLONIAL: 5.4, House.BUNGALOW: 0.0}[kind]
	var street := 18.0 - HALF
	b.path([Vector2(gate, -2.0 if kind == House.BUNGALOW else 4.8), Vector2(gate, street)], 4.4 if kind != House.BUNGALOW else 3.2, P.CONCRETE, 0.075)
	b.path([Vector2(door, 6.2), Vector2(door, 11.2)], 1.3, P.PAVING, 0.07)
	var out := gate - 3.2 if gate > 0.0 else gate + 3.2
	var was := b.use(Tier.DETAIL)
	b.block(Vector3(out, 0.52, 13.4), Vector3(0.1, 1.04, 0.1), P.WHITE)
	b.box(Vector3(out, 1.12, 13.45), Vector3(0.2, 0.22, 0.46), P.STEEL_DARK)
	b.box(Vector3(out + 0.12, 1.2, 13.36), Vector3(0.02, 0.16, 0.05), P.RED)
	# Clipped bushes under the front windows.
	for x: float in ([-9.2, -8.0, -6.8] if kind == House.RANCH else [-0.8, 0.4, 1.6] if kind == House.COLONIAL else []):
		b.grown(&"bush", i % 2, Vector3(x, 0.0, 5.6), x, 0.55)
	b.use(was)
	Props.wheelie_bin(b, 3.7 if kind == House.RANCH else -9.2 if kind == House.COLONIAL else 6.4, 5.6 if kind == House.RANCH else 2.4, 0.0, NAN, P.GREEN if i % 2 else P.NAVY)
	match i % 8:
		0:
			Props.swing_set(b, -4.0, -11.0)
			Props.sandbox(b, 2.0, -10.0, 8.0)
			Props.kids_bike(b, 2.6, 9.0, 35.0)
		1:
			Props.garden_shed(b, -6.0, -11.4, 0.0, NAN, P.SAGE, P.SLATE)
			Props.vegetable_rows(b, 3.0, -11.0, 90.0, NAN, 4, 5.6)
			Props.wheelbarrow(b, -2.6, -9.4, 60.0)
		2:
			Props.trampoline(b, 4.0, -11.0)
			Props.dog_house(b, -5.0, -9.4, 30.0)
			Props.lawn_chair(b, -1.0, -8.6, 30.0)
		3:
			# The grill is a working one: flamethrower/propane_sites.gd.
			Props.lawn_chair(b, 1.6, -9.6, 40.0, NAN, P.RED)
			Props.lawn_chair(b, 3.6, -10.6, 170.0, NAN, P.MUSTARD)
			Props.paddling_pool(b, -4.0, -10.4)
		4:
			Props.clothes_line(b, -3.0, -10.0)
			Props.bird_bath(b, 4.0, -9.4)
			Props.lawn_mower(b, -3.8, 10.0, 60.0)
		5:
			Props.garden_shed(b, 5.4, -11.2, 0.0, NAN, P.CREAM, P.GREEN)
			# And a grill, the same way.
			Props.lawn_chair(b, -5.0, -9.4, 60.0, NAN, P.GREEN)
		6:
			Props.slide(b, -4.4, -10.8, 90.0)
			Props.dog_house(b, 5.0, -9.2, -30.0, NAN, P.TEAL)
			Props.kids_bike(b, 1.8, 10.0, 100.0, NAN, P.SKY)
		7:
			Props.trampoline(b, -4.6, -11.0)
			Props.clothes_line(b, 4.0, -10.4)
			Props.wheelbarrow(b, 0.4, -8.0, 20.0)
	if i % 3 != 1:
		Parts.tree(b, 0.6 if kind != House.COLONIAL else -0.6, -15.2, 1.1 + 0.1 * (i % 4))
	if i % 2 == 0:
		Parts.tree(b, {House.RANCH: -8.6, House.COLONIAL: 0.4, House.BUNGALOW: -4.2}[kind], 9.6, 0.8 + 0.08 * (i % 3))
	if i % 4 == 1 and kind != House.BUNGALOW:
		Props.basketball_hoop(b, out + (0.9 if gate > 0.0 else -0.9), 7.4, 90.0 if gate > 0.0 else -90.0)


# The school

const CLASSES := Vector2(36, 22)
const GYM := Vector2(18, 26)
const ROOMS := 3.9  # How tall the classrooms are,
const HALL := 7.4  # and the gym.

## Classrooms either side of one long corridor, and the gym at its end, where people were told to
## go when it started. 54 by 26, the middle of the front at the origin's +z.
static func school(b: PoiBuilder) -> void:
	b.plinth(Rect2(-27.3, -11.3, 36.4, 22.6), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	b.plinth(Rect2(8.9, -13.3, 18.4, 26.6), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	b.plinth(Rect2(-7.0, 11.0, 8.0, 4.2), -0.01, P.PAVING, P.CONCRETE, 0.5, 0.45)
	b.push(-9, 0, 0)
	var front := [Parts.doorway(4.4, 1.5, 2.5, P.BRICK_DARK), Parts.doorway(7.6, 1.5, 2.5, P.BRICK_DARK)]
	for x: float in [-15.6, -12.4, -9.2, -6.0, -2.8, 13.2, 16.0]:
		front.append(Parts.clear_window(x, 0.9, 2.5, 2.0))
	var back := [Parts.door(16.6, 1.2, 2.2, P.STEEL, &"steel")]
	for x: float in [-13.6, -10.4, -7.2, -2.0, 1.2, 4.4, 8.6, 11.8]:
		back.append(Parts.clear_window(x, 0.9, 2.5, 2.0))
	_shell(b, CLASSES.x, CLASSES.y, ROOMS, P.BRICK, front, back, [Parts.gap(0, 2.4, 2.6)], [Parts.doorway(0, 1.8, 2.5, P.BRICK_DARK)], P.CREAM, CHALK)
	_lid(b, CLASSES.x, CLASSES.y, ROOMS)
	City._roof(b, CLASSES.x, CLASSES.y, ROOMS, P.BRICK, P.CREAM, [2, -4.6 + City._landing(ROOMS), 1.5], 0.8)
	b.push(0, 0, 0, 180)
	City._fire_escape(b, -4.6, CLASSES.y * 0.5, ROOMS)
	b.pop()
	b.pop()
	b.push(18, 0, 0)
	_shell(b, GYM.x, GYM.y, HALL, P.BRICK, [Parts.doorway(0, 2.2, 2.6, P.BRICK_DARK), Parts.clear_window(-5.6, 4.6, 3.0, 1.6), Parts.clear_window(5.6, 4.6, 3.0, 1.6)],
		[Parts.doorway(0, 2.2, 2.6, P.BRICK_DARK), Parts.clear_window(-5.6, 4.6, 3.0, 1.6), Parts.clear_window(5.6, 4.6, 3.0, 1.6)],
		[Parts.clear_window(-7.0, 4.6, 3.4, 1.6), Parts.clear_window(0, 4.6, 3.4, 1.6), Parts.clear_window(7.0, 4.6, 3.4, 1.6)], [Parts.gap(0, 2.4, 2.6)], P.CREAM, CHALK)
	_lid(b, GYM.x, GYM.y, HALL)
	City._roof(b, GYM.x, GYM.y, HALL, P.BRICK, P.CREAM, [], 0.8)
	b.pop()
	City._name(b, "MAPLE HEIGHTS SCHOOL", Vector3(-3.0, ROOMS + 0.45, 11.05), 0.7, P.WHITE, P.NAVY)
	City._canopy(b, -3.0, 3.0, 11.0, 7.4, 4.0, P.CREAM)
	for x: float in [-6.4, 0.4]:
		b.block(Vector3(x, 1.45, 14.6), Vector3(0.3, 2.9, 0.3), P.BRICK)
	b.shaded(false)
	City._tiles(b, Rect2(-26.7, -10.7, 35.4, 21.4), 0.0, P.CREAM.lightened(0.15), Surface.Kind.SLABS)
	City._tiles(b, Rect2(-26.7, -1.7, 35.4, 0.3), 0.012, P.TEAL, Surface.Kind.PLAIN)
	City._tiles(b, Rect2(-26.7, 1.4, 35.4, 0.3), 0.012, P.TEAL, Surface.Kind.PLAIN)
	_floor(b, Rect2(9.3, -12.7, 17.4, 25.4))
	var high := ROOMS - 0.12
	var paint := CHALK
	City._inner(b, Vector2(-26.7, 1.8), Vector2(-7.2, 1.8), 0.0, high, paint, [[4.0, 1.5], [15.6, 1.5]])
	City._inner(b, Vector2(1.2, 1.8), Vector2(8.7, 1.8), 0.0, high, paint, [[3.6, 1.5]])
	City._inner(b, Vector2(-26.7, -1.8), Vector2(8.7, -1.8), 0.0, high, paint, [[4.0, 1.5], [15.8, 1.5], [27.2, 1.5]])
	for x: float in [-17.0, -7.2, 1.2]:
		City._inner(b, Vector2(x, 1.7), Vector2(x, 10.7), 0.0, high, paint)
	for x: float in [-15.0, -3.2]:
		City._inner(b, Vector2(x, -10.7), Vector2(x, -1.7), 0.0, high, paint)
	_class(b, Rect2(-26.7, 1.9, 9.6, 8.8), 1.0)
	_class(b, Rect2(-16.9, 1.9, 9.6, 8.8), 1.0)
	_class(b, Rect2(-26.7, -10.7, 11.6, 8.8), -1.0)
	_class(b, Rect2(-14.9, -10.7, 11.6, 8.8), -1.0)
	Parts.counter(b, 5.0, 5.2, 3.4, 0.0, P.TEAL)
	_gym(b)
	b.shaded(true)
	b.lamp(Vector3(-3, 3.4, 6), 10.0, 0.8)
	b.lamp(Vector3(-15, 3.4, 0), 11.0, 0.6)
	b.lamp(Vector3(18, 6.6, 0), 15.0, 0.9)


## Desks in rows that look at a blackboard on the left wall. The way in stays clear.
static func _class(b: PoiBuilder, area: Rect2, way: float) -> void:
	var was := b.use(Tier.DETAIL)
	var mid := area.get_center()
	b.box(Vector3(area.position.x + 0.05, 1.7, mid.y + way * 0.8), Vector3(0.08, 1.3, 4.2), P.TIMBER)
	b.box(Vector3(area.position.x + 0.1, 1.7, mid.y + way * 0.8), Vector3(0.06, 1.14, 4.0), Color("2d4a3c"))
	b.box(Vector3(area.position.x + 0.14, 1.09, mid.y + way * 0.8), Vector3(0.12, 0.05, 4.0), P.TIMBER_LIGHT)
	for row in 3:
		for k in 3:
			# One in five has been dragged off to block a door somewhere.
			if (row * 3 + k + roundi(absf(area.position.x))) % 5 == 0:
				continue
			b.push(area.position.x + 3.0 + row * 1.9, 0, mid.y + way * (0.6 + (k - 1) * 1.9), 90.0 + 9.0 * sin(row * 7.0 + k * 3.0))
			b.solid_box(Vector3(0, 0.37, 0), Vector3(0.7, 0.74, 0.5))
			b.box(Vector3(0, 0.72, 0), Vector3(0.7, 0.04, 0.5), P.TIMBER_LIGHT)
			b.box(Vector3(0, 0.62, 0), Vector3(0.6, 0.14, 0.42), P.STEEL_DARK)
			for x: float in [-0.3, 0.3]:
				b.box(Vector3(x, 0.35, 0), Vector3(0.04, 0.7, 0.42), P.STEEL)
			b.box(Vector3(0, 0.44, 0.62), Vector3(0.4, 0.04, 0.38), P.SKY)
			b.box(Vector3(0, 0.68, 0.8), Vector3(0.4, 0.34, 0.04), P.SKY)
			for x: float in [-0.17, 0.17]:
				b.box(Vector3(x, 0.22, 0.62), Vector3(0.03, 0.44, 0.34), P.STEEL)
			b.pop()
	b.use(was)


## A court with a hoop at each end, and steps to sit on along the outer wall.
static func _gym(b: PoiBuilder) -> void:
	var was := b.use(Tier.DETAIL)
	b.push(17.0, 0, 0)
	for x: float in [-6.4, 6.0]:
		b.face(City._flat(x, -11.0, 0.08, 22.0, 0.024), Vector3(x, -9, 0), P.WHITE)
	for z: float in [-11.0, -0.04, 10.92]:
		b.face(City._flat(-6.4, z, 12.48, 0.08, 0.024), Vector3(0, -9, z), P.WHITE)
	for side: float in [-1.0, 1.0]:
		b.face(City._flat(-2.0, side * 8.4 - 2.6, 3.6, 5.2, 0.02), Vector3(0, -9, side * 8.4), P.RED.darkened(0.2))
	b.pop()
	b.use(was)
	for row in 4:
		var x := 26.7 - 0.45 - (3 - row) * 0.7
		b.block(Vector3(x, 0.2 + row * 0.2, 0), Vector3(0.7, 0.4 + row * 0.4, 15.0), P.TIMBER if row % 2 else P.TIMBER_LIGHT)


## The turning circle for the buses, one of which never left, the flag, and a field behind.
static func _school_yard(b: PoiBuilder) -> void:
	b.path([Vector2(-22, 24), Vector2(22, 24)], 11.0, P.ASPHALT)
	b.path([Vector2(16, 29.4), Vector2(20, 44), Vector2(20, 73)], 6.4, P.ASPHALT, 0.085)
	b.path([Vector2(-3, 15.0), Vector2(-3, 18.6)], 5.0, P.PAVING, 0.07)
	var was := b.use(Tier.DETAIL)
	for k in 8:
		var x := -20.0 + k * 3.0
		b.face(City._flat(x, 25.0, 0.12, 4.4, 0.11), Vector3(x, -9, 27), P.WHITE)
	b.use(was)
	bus(b, 8.5, 21.6, 86.0)
	b.block(Vector3(6.0, 4.5, 16.8), Vector3(0.12, 9.0, 0.12), P.WHITE)
	was = b.use(Tier.DETAIL)
	b.box(Vector3(6.75, 8.1, 16.8), Vector3(1.4, 0.9, 0.03), P.RED, Basis(Vector3.UP, 0.2))
	b.use(was)
	Props.bike_rack(b, -10.4, 13.6)
	Props.bike_rack(b, -13.4, 13.6, 0.0, NAN, false)
	Props.swing_set(b, -18.0, -19.0)
	Props.slide(b, -11.0, -19.0, 90.0)
	Props.basketball_hoop(b, 4.0, -26.0)
	Props.basketball_hoop(b, 4.0, -14.6, 180.0)
	b.path([Vector2(4, -27), Vector2(4, -13.4)], 11.0, P.CONCRETE_DARK, 0.06)
	for x: float in [-30.5, 31.0]:
		Parts.tree(b, x, 14.0, 1.2)
		Parts.tree(b, x, -8.0, 1.05)


## A yellow school bus, long out of fuel. 2.5 by 11 along z.
static func bus(b: PoiBuilder, x: float, z: float, yaw: float) -> void:
	b.push(x, 0, z, yaw)
	b.block(Vector3(0, 1.0, -0.7), Vector3(2.5, 0.9, 9.0), P.MUSTARD)
	b.block(Vector3(0, 2.55, -0.7), Vector3(2.44, 0.6, 9.0), P.MUSTARD)
	b.solid_box(Vector3(0, 1.85, -0.7), Vector3(2.44, 0.9, 9.0))
	b.box(Vector3(0, 1.85, -0.7), Vector3(2.3, 0.86, 8.8), Color("2a333b"))
	b.block(Vector3(0, 0.98, 4.5), Vector3(2.2, 0.86, 1.5), P.MUSTARD)
	b.hull(PoiBuilder.corners_of(Rect2(-1.1, 3.75, 2.2, 1.5), 1.4, Rect2(-1.0, 3.75, 2.0, 1.1), 1.6), P.MUSTARD, false)
	b.box(Vector3(0, 2.9, -0.7), Vector3(2.2, 0.14, 8.7), P.CREAM)
	var was := b.use(Tier.DETAIL)
	for side: float in [-1.0, 1.0]:
		for y: float in [0.75, 1.1, 1.38]:
			b.box(Vector3(side * 1.255, y, -0.7), Vector3(0.03, 0.05, 9.0), P.CHARCOAL)
		for k in 10:
			b.box(Vector3(side * 1.2, 1.85, -5.1 + k * 0.96), Vector3(0.08, 0.9, 0.1), P.MUSTARD)
		for at: float in [-3.4, 4.3]:
			b.solid_box(Vector3(side * 1.02, 0.46, at), Vector3(0.32, 0.92, 0.9))
			b.push(side * 1.02, 0.46, at)
			b.turned([Vector2(0, -0.16), Vector2(0.46, -0.16), Vector2(0.46, 0.16), Vector2(0, 0.16)], 14, [P.RUBBER, P.RUBBER, P.RUBBER], Vector3.ZERO, Basis(Vector3.BACK, PI * 0.5))
			b.turned([Vector2(0, -0.18), Vector2(0.24, -0.18), Vector2(0.24, 0.18), Vector2(0, 0.18)], 10, [P.STEEL], Vector3.ZERO, Basis(Vector3.BACK, PI * 0.5))
			b.pop()
		b.box(Vector3(side * 0.8, 1.05, 5.27), Vector3(0.3, 0.3, 0.06), P.CREAM)
		b.box(Vector3(side * 0.9, 2.62, 3.84), Vector3(0.26, 0.2, 0.06), P.RED)
	b.box(Vector3(0, 0.98, 5.27), Vector3(1.1, 0.5, 0.05), P.CHARCOAL)
	b.box(Vector3(0, 0.62, 5.3), Vector3(2.3, 0.2, 0.14), P.CHARCOAL)
	b.box(Vector3(0, 0.62, -5.26), Vector3(2.4, 0.22, 0.14), P.CHARCOAL)
	b.box(Vector3(0, 1.92, 3.8), Vector3(2.1, 0.76, 0.06), City.GLASS[0])
	b.letter("SCHOOL BUS", Vector3(0, 2.62, 3.82), 0.24, P.CHARCOAL)
	b.push(0, 0, -5.21, 180)
	b.letter("SCHOOL BUS", Vector3(0, 2.62, 0), 0.24, P.CHARCOAL)
	b.box(Vector3(0, 1.6, 0.01), Vector3(0.9, 1.6, 0.04), P.MUSTARD.darkened(0.15))
	b.box(Vector3(0, 1.95, 0.03), Vector3(0.66, 0.6, 0.04), City.GLASS[1])
	b.pop()
	b.use(was)
	b.pop()


# The shops

const SHOP_NAMES: Array[Array] = [
	["MAPLE MARKET", P.CREAM, P.GREEN], ["FAMILY DRUG", P.WHITE, P.RED], ["VIDEO RENTAL", P.BRICK, P.NAVY]]

## Three under one roof with their parking in front.
static func shops(b: PoiBuilder) -> void:
	b.plinth(Rect2(-22.6, -8.4, 45.2, 20.0), 0.0, P.PAVING, P.CONCRETE, 0.5, 0.45)
	for k in SHOP_NAMES.size():
		var row := SHOP_NAMES[k]
		b.push((k - 1) * 14.8, 0, 0)
		City.store(b, 14.8, 16.0, 1, row[0], row[1], P.WHITE, row[2])
		b.pop()
	b.push(0, -FLOOR, 0)
	b.path([Vector2(-20, 21), Vector2(20, 21)], 18.0, P.ASPHALT)
	b.path([Vector2(8, 29.6), Vector2(8, 46.0)], 7.0, P.ASPHALT, 0.085)
	var was := b.use(Tier.DETAIL)
	for k in 13:
		var x := -19.0 + k * 3.0
		b.face(City._flat(x, 12.6, 0.12, 5.0, 0.11), Vector3(x, -9, 14), P.WHITE)
	b.use(was)
	Parts.pylon(b, -8.0, 33.0, 0.0, 7.0, "MAPLE PLAZA", P.WHITE, P.GREEN, ["MARKET", "DRUGS", "VIDEO"])
	for x: float in [-14.0, 14.0]:
		Parts.streetlamp(b, x, 28.4, 180.0)
	b.pop()
	Props.newspaper_boxes(b, 4.6, 9.0, 0.0, 0.0)
	Props.bike_rack(b, -20.0, 10.4, 0.0, 0.0)


# The park

static func _park(b: PoiBuilder) -> void:
	b.path([Vector2(-34, 12), Vector2(-14, 6), Vector2(4, 0), Vector2(22, -10), Vector2(36, -14)], 1.8, P.PAVING, 0.06)
	b.path([Vector2(4, 0), Vector2(0, 22), Vector2(4, 44)], 1.8, P.PAVING, 0.065)
	Parts.ramada(b, -12.0, -8.0, 20.0, 7.0, 5.0, P.BRICK_DARK, P.TIMBER)
	Parts.picnic_table(b, -12.0, -8.0)
	Parts.picnic_table(b, -20.0, 0.0)
	Props.swing_set(b, 12.0, 8.0, 20.0)
	Props.swing_set(b, 17.0, 6.2, 20.0, NAN, P.TEAL)
	Props.slide(b, 11.0, 17.0, -40.0)
	Props.sandbox(b, 18.0, 15.0, 10.0)
	Parts.bench(b, 6.6, 9.0, 90.0)
	Parts.bench(b, -4.0, 14.0, 60.0)
	for spot: Vector3 in [Vector3(-26, -10, 1.3), Vector3(-18, -20, 1.1), Vector3(-2, -22, 1.4), Vector3(12, -20, 1.2), Vector3(24, 24, 1.15), Vector3(-12, 26, 1.35), Vector3(-26, 22, 1.0), Vector3(-20, 44, 1.3), Vector3(10, 36, 1.1), Vector3(-34, -26, 1.2), Vector3(-6, -44, 1.3), Vector3(-34, -52, 1.15)]:
		Parts.tree(b, spot.x, spot.y, spot.z)
