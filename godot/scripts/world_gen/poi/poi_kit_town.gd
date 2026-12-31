class_name PoiKitTown
extends RefCounted
## The valley's places: Main Street, with its town hall, shops, gas station, diner, motel
## and water tower, and the trail camp up the gravel road.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const FLOOR := 0.1
const GROUND_STOREY := 4.3
const STOREY := 3.2
## Outlines of (how far out, how high) for PoiParts.moulding().
const BELT: Array[Vector2] = [Vector2(0, 0), Vector2(0.06, 0), Vector2(0.12, 0.09), Vector2(0.12, 0.17), Vector2(0, 0.24)]


## The middle of the road through town, as (z, x): it swings east both ways out of the crossing.
const MIDDLE: Array[Vector2] = [Vector2(-88, 6.8), Vector2(-80, 6.1), Vector2(-56, 4.1), Vector2(-32, 2.3), Vector2(-16, 1.1), Vector2(0, 0), Vector2(16, 1.2), Vector2(40, 2.9), Vector2(64, 4.6), Vector2(88, 6.3)]
const LANES := 5.2
const LOT := 0.05
## What lies between the road and the fronts: [side of the road, from z, to z, out to x, height].
## A pavement or an asphalt lot; NAN is a pavement of its own WALK along the road.
const WALK := 3.0
const FRONTAGE: Array[Array] = [
	[-1.0, -27.0, -17.0, -14.0, FLOOR], [-1.0, -17.0, 16.0, -9.5, FLOOR],  # Past the plaza.
	[-1.0, -78.5, -27.0, -14.0, LOT],  # Where one parks for the shops.
	[-1.0, 16.0, 29.5, -12.0, LOT], [-1.0, 29.5, 56.5, -9.0, LOT],  # In and out of the gas station.
	[1.0, -76.0, -71.0, NAN, FLOOR], [1.0, -71.0, -54.0, 14.5, FLOOR], [1.0, -54.0, -28.0, NAN, FLOOR],
	[1.0, 15.0, 41.0, 17.5, LOT], [1.0, 41.0, 62.0, NAN, FLOOR],
]
## The corner before the diner, between the road and the highway east.
const CORNER: Array[Vector2] = [Vector2(5.65, 5.72), Vector2(17.5, 6.75), Vector2(17.5, 15.0), Vector2(6.27, 15.0)]
## The way from the pod stairs, round the back of the diner, to that corner.
const STATION_WALK: Array[Array] = [
	[[Vector2(38.2, 26.4), Vector2(43.5, 26.4), Vector2(43.5, 33.6), Vector2(38.2, 33.6)], P.PAVING],
	[[Vector2(38.2, 13.4), Vector2(40.8, 13.4), Vector2(40.8, 26.5), Vector2(38.2, 26.5)], P.PAVING],
	[[Vector2(17.4, 9.6), Vector2(40.8, 11.2), Vector2(40.8, 13.6), Vector2(17.4, 12.2)], P.PAVING],
]
const BANK := 0.8  # How far the edge of a pavement slopes out to the soil.
const STALL := 3.1
const STALL_DEEP := 5.2


## How far over the pad the paving beside the road lies at a spot, 0 where there is none.
static func paving_at(x: float, z: float) -> float:
	if x < -18.0 or x > 44.0 or z < -78.5 or z > 62.0:
		return 0.0
	if x > 17.5:
		for part in STATION_WALK:
			if z > 9.0 and z < 34.0 and Geometry2D.is_point_in_polygon(Vector2(x, z), PackedVector2Array(part[0])):
				return FLOOR
		return 0.0
	for strip in FRONTAGE:
		if z < strip[1] or z > strip[2] or signf(x - _middle(z)) != strip[0]:
			continue
		var from := _kerb(z, strip[0])
		var to: float = from + strip[0] * WALK if is_nan(strip[3]) else strip[3]
		if x >= minf(from, to) and x <= maxf(from, to):
			return strip[4]
	return FLOOR if Geometry2D.is_point_in_polygon(Vector2(x, z), CORNER) else 0.0


static func _middle(z: float) -> float:
	for k in range(1, MIDDLE.size()):
		if z <= MIDDLE[k].x:
			return remap(z, MIDDLE[k - 1].x, MIDDLE[k].x, MIDDLE[k - 1].y, MIDDLE[k].y)
	return MIDDLE[-1].y


static func _kerb(z: float, side: float) -> float:
	return _middle(z) + side * (LANES - 0.04)


static func main_street(b: PoiBuilder) -> void:
	_junction(b)
	_pavements(b)
	b.group(&"TownHall")
	b.push(-37, 0, -2, 90)
	town_hall(b)
	b.pop()
	_plaza(b)
	b.group(&"ShopRow")
	b.plinth(Rect2(-32, -78.5, 12.9, 55), FLOOR, P.PAVING, P.CONCRETE)
	b.yard(Rect2(-19.1, -78.5, 5.1, 55), FLOOR, P.PAVING, P.CONCRETE)
	var shops: Array[Array] = [
		[-31.0, 13.0, 2, "GENERAL STORE", P.CREAM, P.GREEN, P.GREEN, false],
		[-43.6, 11.0, 2, "HARDWARE", P.BRICK, P.CREAM, P.NAVY, true],
		[-56.2, 13.0, 3, "GRAND HOTEL", P.MUSTARD, P.WHITE, P.RED, false],
		[-69.8, 13.0, 1, "BAKERY", P.SKY, P.WHITE, P.ORANGE, true],
	]
	for shop in shops:
		b.push(-24.5, FLOOR, shop[0], 90)
		storefront(b, shop[1], 11.0, shop[2], shop[3], shop[4], shop[5], shop[6], shop[7])
		b.pop()
	for z: float in [-24.8, -50.0, -76.8]:
		PoiParts.streetlamp(b, -13.2, z, 90)
	for z: float in [-37.4, -63.0]:
		PoiParts.bench(b, -18.0, z, 90, FLOOR)
		PoiParts.planter(b, -14.9, z, 1.0, 2.4, FLOOR, P.MUSTARD)
	b.group(&"PostOffice")
	b.yard(Rect2(14.5, -71, 5.6, 17), FLOOR, P.PAVING, P.CONCRETE)
	b.plinth(Rect2(20.1, -71, 12.4, 17), FLOOR, P.PAVING, P.CONCRETE)
	b.push(25.5, FLOOR, -62.5, -90)
	storefront(b, 13.0, 11.0, 2, "POST OFFICE", P.WHITE, P.NAVY, P.RED, false)
	b.pop()
	b.group(&"WaterTower")
	PoiParts.water_tower(b, -58, -62, 25.0, 5.6, "XENIA", P.TEAL, P.CREAM, 30.0)
	b.group(&"GasStation")
	b.push(-20, 0, 43, 90)
	gas_station(b, "XENIA GAS", P.RED)
	b.pop()
	b.group(&"Diner")
	b.yard(Rect2(17.5, 17, 8.6, 22), FLOOR, P.PAVING, P.CONCRETE)
	b.plinth(Rect2(26.1, 17, 11.4, 22), FLOOR, P.PAVING, P.CONCRETE)
	b.push(30, FLOOR, 28, -90)
	diner(b, "ROSIE'S DINER")
	# Painted on its back, which is the first of the town that is seen from the pod stairs.
	var was := b.use(Tier.DETAIL)
	b.letter("WELCOME TO", Vector3(1.4, 2.56, -4.03), 0.46, P.NAVY, false, Basis(Vector3.UP, PI))
	b.letter("MAIN TOWN", Vector3(1.4, 1.68, -4.03), 1.0, P.RED, false, Basis(Vector3.UP, PI))
	b.use(was)
	b.pop()
	lots(b, STATION_WALK, FLOOR)
	b.group(&"Motel")
	b.push(40, 0, 78, -90)
	motel(b, 6, P.TEAL, P.CREAM, P.ORANGE)
	b.pop()
	b.group(&"MotelSign")
	PoiParts.pylon(b, 20, 60, 180, 9.0, "MOTEL", P.WARM, P.RED, ["VACANCY", "COLOR TV"] as Array[String])
	b.group(&"Homes")
	var homes: Array[Array] = [
		[76.0, -28.0, 0.0, P.CREAM, P.BRICK, P.TEAL], [102.0, -31.0, 0.0, P.SAGE, P.SLATE, P.RED],
		[66.0, 34.0, 180.0, P.SKY, P.SLATE, P.MUSTARD], [94.0, 38.0, 180.0, P.WHITE, P.GREEN, P.RED],
		[-66.0, 24.0, 90.0, P.WHITE, P.BRICK, P.NAVY], [-68.0, 52.0, 90.0, P.MUSTARD, P.SLATE, P.WHITE]]
	for home in homes:
		b.push(home[0], 0, home[1], home[2])
		cottage(b, 10.5, 8.0, home[3], home[4], home[5], "", home[0] != 66.0 and home[2] != 90.0 or home[1] == 52.0)  # Two have a sofa from spots.gd.
		b.pop()
	PoiKitPit.raise(b)
	b.group(&"Trees")
	for spot: Vector2 in [Vector2(-22, 23), Vector2(-38, 21), Vector2(-46, 68), Vector2(17, -36), Vector2(30, -40), Vector2(22, -84), Vector2(52, 20), Vector2(80, 26), Vector2(90, -40), Vector2(62, -30),
			Vector2(-82, 38), Vector2(-54, 38), Vector2(-44, -84), Vector2(-74, -62), Vector2(-60, -8), Vector2(54, 58), Vector2(56, 98), Vector2(-18, 72)]:
		PoiParts.tree(b, spot.x, spot.y, 1.0 + 0.25 * sin(spot.x * 7.0))


## Square off the crossing, where the ends of the roads meet, and paint its crosswalks.
static func _junction(b: PoiBuilder) -> void:
	b.group(&"Crossing")
	b.yard(Rect2(-6.4, -6.4, 12.8, 12.8), 0.03, P.ASPHALT, P.CONCRETE_DARK, 0.4, 0.6)
	var was := b.use(Tier.DETAIL)
	for k in 7:
		var off := -3.9 + k * 1.3
		b.box(Vector3(0.5 + off, 0.035, -9.0), Vector3(0.65, 0.05, 2.6), P.WHITE)
		b.box(Vector3(0.3 + off, 0.035, 9.0), Vector3(0.65, 0.05, 2.6), P.WHITE)
	b.use(was)


## Pavements with a kerb along the road, and the lots people left their cars on.
static func _pavements(b: PoiBuilder) -> void:
	b.group(&"Pavements")
	for strip in FRONTAGE:
		var side: float = strip[0]
		var top: float = strip[4]
		var pieces := ceili((strip[2] - strip[1]) / 8.0)
		for k in pieces:
			var z0 := lerpf(strip[1], strip[2], float(k) / pieces)
			var z1 := lerpf(strip[1], strip[2], (k + 1.0) / pieces)
			var in0 := _kerb(z0, side)
			var in1 := _kerb(z1, side)
			var out0: float = in0 + side * WALK if is_nan(strip[3]) else strip[3]
			var out1: float = in1 + side * WALK if is_nan(strip[3]) else strip[3]
			# An end with nothing after it slopes down to the soil, as the far edge does.
			var from := BANK if k == 0 and not _goes_on(side, strip[1]) else 0.0
			var to := BANK if k == pieces - 1 and not _goes_on(side, strip[2]) else 0.0
			var spread: Array[Vector2] = [Vector2(0, -from), Vector2(side * BANK, -from), Vector2(side * BANK, to), Vector2(0, to)]
			_slab(b, [Vector2(in0, z0), Vector2(out0, z0), Vector2(out1, z1), Vector2(in1, z1)], top, P.ASPHALT if top == LOT else P.PAVING, spread)
			if top == FLOOR:
				_stone(b, Vector2(in0, z0), Vector2(in1, z1), Vector2(side, 0))
	_slab(b, CORNER, FLOOR, P.PAVING, [Vector2.ZERO, Vector2(BANK, 0), Vector2(BANK, 0), Vector2.ZERO])
	_stone(b, CORNER[0], CORNER[3], Vector2.RIGHT)
	_stone(b, CORNER[1], CORNER[0], Vector2.DOWN)
	# The pole and the hydrant stand on an island, where nobody may park.
	_slab(b, [Vector2(-14, -50.6), Vector2(-9.4, -50.6), Vector2(-9.4, -46.6), Vector2(-14, -46.6)], FLOOR, P.CONCRETE, [])
	_stalls(b, -14.0, 1.0, -77.5, -50.8)
	_stalls(b, -14.0, 1.0, -46.4, -27.2)
	_stalls(b, 17.5, -1.0, 15.6, 40.4)


static func _goes_on(side: float, z: float) -> bool:
	var here := FRONTAGE.filter(func(strip: Array) -> bool: return strip[0] == side and (strip[1] == z or strip[2] == z))
	return here.size() > 1 or side > 0.0 and z == CORNER[2].y


## Paving from below the soil up to `top`, its foot moved out by `spread`.
static func _slab(b: PoiBuilder, outline: Array[Vector2], top: float, tint: Color, spread: Array[Vector2]) -> void:
	var corners: Array[Vector3] = []
	for k in 4:
		var foot := outline[k] + (spread[k] if k < spread.size() else Vector2.ZERO)
		corners.append(Vector3(foot.x, -0.5, foot.y))
	for spot in outline:
		corners.append(Vector3(spot.x, top, spot.y))
	var was := b.clad(PoiBuilder.outdoors(Surface.of_landmark(tint)))
	b.hull(corners, P.CONCRETE, true, tint)
	b.clad(was)


## Lots and driveways of another place: [four corners in order, colour]. They lie `top` over its pad.
static func lots(b: PoiBuilder, rows: Array[Array], top := LOT) -> void:
	b.group(&"Lots")
	for row in rows:
		var outline: Array[Vector2] = []
		outline.assign(row[0])
		var middle := (outline[0] + outline[1] + outline[2] + outline[3]) * 0.25
		var spread: Array[Vector2] = []
		for spot in outline:
			spread.append((spot - middle).sign() * 0.5)
		_slab(b, outline, top, row[1], spread)


## The kerb: a row of pale stone along the edge of a pavement.
static func _stone(b: PoiBuilder, from: Vector2, to: Vector2, inward: Vector2) -> void:
	var was := b.use(Tier.DETAIL)
	var wide := (to - from).orthogonal().normalized() * 0.2
	if wide.dot(inward) < 0.0:
		wide = -wide
	var y := FLOOR + 0.008
	b.face([Vector3(from.x, y, from.y), Vector3(to.x, y, to.y), Vector3(to.x + wide.x, y, to.y + wide.y), Vector3(from.x + wide.x, y, from.y + wide.y)], Vector3(from.x, -9, from.y), P.STONE_LIGHT)
	b.use(was)


## Slanted bays, their closed end along x, opening the way `out` points.
static func _stalls(b: PoiBuilder, x: float, out: float, from: float, to: float) -> void:
	var was := b.use(Tier.DETAIL)
	var y := LOT + 0.012
	var lean := STALL_DEEP * 0.45
	for k in floori((to - from - lean) / STALL) + 1:
		var z := from + k * STALL
		var near := x + out * 0.9
		var far := x + out * STALL_DEEP
		b.face([Vector3(near, y, z), Vector3(far, y, z + lean), Vector3(far, y, z + lean + 0.13), Vector3(near, y, z + 0.13)], Vector3(near, -9, z), P.WHITE)
	b.use(was)


static func _plaza(b: PoiBuilder) -> void:
	b.group(&"Plaza")
	b.yard(Rect2(-27.5, -17, 18, 32), FLOOR, P.PAVING, P.CONCRETE)
	var was := b.use(Tier.DETAIL)
	# A bold pattern of paving bands around the fountain.
	var plain := b.clad(Surface.Kind.BRICK)
	for k in 5:
		b.box(Vector3(-18.5, FLOOR + 0.01, -15.5 + k * 7.2), Vector3(17.6, 0.03, 0.5), P.BRICK)
	b.clad(plain)
	b.push(-18.5, FLOOR, -1.0)
	b.drum(Vector3.ZERO, 2.7, 0.55, P.STONE_LIGHT, 28)
	b.turned([Vector2(2.95, 0), Vector2(2.95, 0.1), Vector2(2.82, 0.18), Vector2(2.72, 0.2)], 28, [P.STONE_LIGHT])
	b.turned([Vector2(2.7, 0.46), Vector2(2.86, 0.55), Vector2(2.88, 0.66), Vector2(2.82, 0.72), Vector2(2.38, 0.72), Vector2(2.3, 0.66), Vector2(2.3, 0.6)], 28, [P.CREAM])
	b.turned([Vector2(2.35, 0.62), Vector2(0, 0.62)], 28, [P.SKY])
	b.turned([Vector2(0.62, 0.55), Vector2(0.62, 0.74), Vector2(0.42, 0.84), Vector2(0.26, 1.05), Vector2(0.24, 1.3), Vector2(0.34, 1.46), Vector2(0.3, 1.56), Vector2(0.75, 1.72), Vector2(1.2, 1.9), Vector2(1.29, 1.99), Vector2(1.29, 2.06), Vector2(1.16, 2.06), Vector2(1.12, 2.01), Vector2(0, 2.0)],
		20, [P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.CREAM, P.CREAM, P.CREAM, P.CREAM, P.CREAM, P.CREAM, P.CREAM, P.SKY])
	b.turned([Vector2(0.24, 2.0), Vector2(0.14, 2.14), Vector2(0.11, 2.6), Vector2(0.2, 2.7), Vector2(0.34, 2.86), Vector2(0.34, 2.92), Vector2(0.12, 2.94), Vector2(0.08, 3.08), Vector2(0, 3.24)], 14, [P.CREAM])
	b.solid_box(Vector3(0, 1.2, 0), Vector3(1.4, 1.6, 1.4))
	b.pop()
	b.use(was)
	for z: float in [-12.0, 10.0]:
		PoiParts.planter(b, -14.5, z, 4.0, 1.6, FLOOR, P.RED if z < 0.0 else P.MUSTARD)
		PoiParts.bench(b, -22.5, z, 0.0, FLOOR)
		PoiParts.bench(b, -14.5, z + (2.2 if z < 0.0 else -2.2), 180.0 if z > 0.0 else 0.0, FLOOR)
	for z: float in [-15.6, 13.6]:
		PoiParts.streetlamp(b, -10.6, z, 90)
		PoiParts.streetlamp(b, -26.0, z, 90)


## Two storeys and a clock tower behind a columned portico. The hall is open.
static func town_hall(b: PoiBuilder) -> void:
	var wide := 20.0
	var deep := 13.0
	var tall := 8.4
	b.plinth(Rect2(-wide * 0.5 - 0.6, -deep * 0.5 - 0.6, wide + 1.2, deep + 5.6), FLOOR, P.PAVING, P.CONCRETE)
	b.push(0, FLOOR, 0)
	var front := [PoiParts.doorway(0, 2.4, 3.0, P.GREEN)]
	var back := []
	for x: float in [-7.8, -5.2, 5.2, 7.8]:
		front.append(PoiParts.clear_window(x, 0.9, 1.4, 2.3))
		back.append(PoiParts.clear_window(x, 0.9, 1.4, 2.3))
	for x: float in [-7.8, -5.2, -2.0, 2.0, 5.2, 7.8]:
		front.append(PoiParts.window(x, 5.1, 1.4, 2.1))
		back.append(PoiParts.window(x, 5.1, 1.4, 2.1))
	var side := []
	for x: float in [-3.6, 0.0, 3.6]:
		side.append(PoiParts.clear_window(x, 0.9, 1.4, 2.3))
		side.append(PoiParts.window(x, 5.1, 1.4, 2.1))
	PoiParts.walls(b, wide, deep, tall, P.BRICK, front, back, side, side, P.CREAM)
	b.block(Vector3(0, 4.2, 0), Vector3(wide - 0.6, 0.24, deep - 0.6), P.CREAM)
	var was := b.use(Tier.DETAIL)
	for way: float in [-1.0, 1.0]:
		for along: bool in [true, false]:
			b.push(0, 4.22, 0, 90.0 * way if not along else 90.0 - 90.0 * way)
			PoiParts.moulding(b, Vector3(0, 0, (deep if along else wide) * 0.5), (wide if along else deep) + 0.2, BELT, P.CREAM)
			b.pop()
		for z: float in [-1.0, 1.0]:
			_pier(b, Vector3(way * (wide * 0.5 - 0.25), 0, z * (deep * 0.5 - 0.25)), 0.7, tall, P.CREAM)
	b.use(was)
	b.push(0, tall, 0)
	PoiParts.hip(b, wide, deep, 3.4, P.SLATE, P.CREAM)
	b.pop()
	# The portico: four columns and a pediment.
	b.push(0, 0, deep * 0.5 + 2.1)
	for x: float in [-4.6, -1.9, 1.9, 4.6]:
		b.drum(Vector3(x, 0, 1.4), 0.34, 5.0, P.WHITE, 12)
		var tier := b.use(Tier.DETAIL)
		b.box(Vector3(x, 0.14, 1.4), Vector3(0.95, 0.28, 0.95), P.WHITE)
		b.box(Vector3(x, 4.9, 1.4), Vector3(0.95, 0.24, 0.95), P.WHITE)
		b.use(tier)
	b.block(Vector3(0, 5.35, 0), Vector3(11.0, 0.7, 4.3), P.WHITE)
	b.push(0, 5.7, 0, 90)
	PoiParts.gable(b, 4.2, 10.6, 2.0, P.SLATE, P.CREAM, P.WHITE, 0.3, true, Surface.Kind.PLAIN)
	b.pop()
	b.use(Tier.DETAIL)
	b.letter("TOWN HALL", Vector3(0, 5.36, 2.18), 0.46, P.NAVY)
	b.turned([Vector2(0, 0), Vector2(0.62, 0), Vector2(0.62, 0.08), Vector2(0, 0.08)], 16, [P.MUSTARD], Vector3(0, 6.45, 2.1), Basis(Vector3.RIGHT, PI * 0.5))
	b.use(was)
	b.pop()
	_clock_tower(b, Vector3(0, tall + 1.6, 1.5))
	PoiParts.counter(b, 0, -2.5, 7.0, 0.0, P.TIMBER)
	for x: float in [-7.0, 7.0]:
		PoiParts.bench(b, x, 2.6, 90.0 if x < 0.0 else -90.0)
	PoiShops.town_hall(b, [front, back, side, side])
	b.lamp(Vector3(0, 3.7, 0), 10.0, 0.7)
	b.pop()


## A corner pier with a foot and a cap, standing a little proud of both walls.
static func _pier(b: PoiBuilder, foot: Vector3, wide: float, tall: float, tint: Color, made := Surface.Kind.PLAIN) -> void:
	var plain := b.clad(made)
	b.box(foot + Vector3(0, tall * 0.5, 0), Vector3(wide, tall, wide), tint)
	b.clad(plain)
	var stone := P.STONE_LIGHT if made == Surface.Kind.BRICK else tint
	b.box(foot + Vector3(0, 0.24, 0), Vector3(wide + 0.12, 0.48, wide + 0.12), stone)
	b.hull(PoiBuilder.corners_of(Rect2(foot.x - wide * 0.5 - 0.06, foot.z - wide * 0.5 - 0.06, wide + 0.12, wide + 0.12), foot.y + 0.48, Rect2(foot.x - wide * 0.5, foot.z - wide * 0.5, wide, wide), foot.y + 0.56), stone, false)
	b.box(foot + Vector3(0, tall - 0.42, 0), Vector3(wide + 0.08, 0.07, wide + 0.08), stone)
	b.box(foot + Vector3(0, tall - 0.12, 0), Vector3(wide + 0.14, 0.24, wide + 0.14), stone)


## Its hands are town_clock.gd's.
static func _clock_tower(b: PoiBuilder, foot: Vector3) -> void:
	var was := b.use(Tier.SKYLINE)
	b.push(foot.x, foot.y, foot.z)
	var plain := b.clad(Surface.Kind.BRICK)
	b.block(Vector3(0, 2.4, 0), Vector3(4.2, 5.2, 4.2), P.BRICK)
	b.clad(plain)
	b.block(Vector3(0, 5.1, 0), Vector3(4.9, 0.35, 4.9), P.CREAM)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(x * 1.95, 2.4, z * 1.95), Vector3(0.55, 5.2, 0.55), P.CREAM)
			b.block(Vector3(x * 1.6, 6.3, z * 1.6), Vector3(0.4, 2.2, 0.4), P.WHITE)
	b.block(Vector3(0, 7.45, 0), Vector3(4.4, 0.3, 4.4), P.CREAM)
	b.clad(Surface.Kind.METAL_ROOF)
	b.hull(PoiBuilder.corners_of(Rect2(-2.4, -2.4, 4.8, 4.8), 7.6, Rect2(-0.1, -0.1, 0.2, 0.2), 11.4), P.GREEN)
	b.clad(plain)
	b.bar(Vector3(0, 11.2, 0), Vector3(0, 13.0, 0), 0.1, 0.1, P.MUSTARD)
	b.turned([Vector2(0.62, 0), Vector2(0.45, 0.5), Vector2(0.2, 0.75), Vector2(0, 0.8)], 10, [P.MUSTARD], Vector3(0, 6.0, 0))
	for k in 4:
		b.push(0, 3.2, 0, k * 90.0)
		var flat := Basis(Vector3.RIGHT, PI * 0.5)
		b.turned([Vector2(0, 0), Vector2(1.35, 0), Vector2(1.35, 0.14), Vector2(0, 0.14)], 20, [P.CHARCOAL], Vector3(0, 0, 2.08), flat)
		b.skin = Coat.GLOW
		b.turned([Vector2(1.18, 0.0), Vector2(1.18, 0.05), Vector2(0, 0.05)], 20, [P.WARM], Vector3(0, 0, 2.2), flat)
		b.skin = Coat.MATTE
		b.use(Tier.DETAIL)
		for n in 12:
			var way := Vector2.from_angle(n * TAU / 12.0) * 1.02
			b.box(Vector3(way.x, way.y, 2.27), Vector3(0.1, 0.1, 0.04), P.CHARCOAL)
		b.use(Tier.SKYLINE)
		b.pop()
	b.pop()
	b.use(was)


## A board for a name, `out` thick on the wall, in a raised frame.
static func _sign_board(b: PoiBuilder, mid: Vector3, wide: float, tall: float, out: float, tint: Color, trim: Color) -> void:
	b.box(mid + Vector3(0, 0, out * 0.5), Vector3(wide, tall, out), tint)
	for way: float in [-1.0, 1.0]:
		b.box(mid + Vector3(0, way * tall * 0.5, out * 0.5 + 0.02), Vector3(wide + 0.1, 0.07, out + 0.04), trim)
		b.box(mid + Vector3(way * wide * 0.5, 0, out * 0.5 + 0.02), Vector3(0.07, tall + 0.07, out + 0.04), trim)


## A main street shop on its pavement: an open sales floor behind a porch or an awning,
## storeys above and a parapet that carries the name. y = 0 is the shop's floor.
static func storefront(b: PoiBuilder, wide: float, deep: float, storeys: int, title: String, tint: Color, trim: Color, accent: Color, awned: bool) -> void:
	var tall := GROUND_STOREY + STOREY * (storeys - 1)
	var pane := wide * 0.5 - 2.1
	var front := [PoiParts.doorway(0, 1.7, 2.6, accent)]
	for way: float in [-1.0, 1.0]:
		front.append(PoiParts.clear_window(way * (1.35 + pane * 0.5), 0.6, pane, 2.1))
	var back := [PoiParts.door(-wide * 0.25, 1.1, 2.2, accent)]
	var side := [PoiParts.clear_window(2.9, 1.0, 1.7, 1.5)]
	for floor_at in range(1, storeys):
		var y := GROUND_STOREY + STOREY * (floor_at - 1) + 0.75
		var count := maxi(roundi(wide / 2.7), 2)
		for k in count:
			var x := lerpf(-wide * 0.5, wide * 0.5, (k + 0.5) / count)
			front.append(PoiParts.window(x, y, 1.25, 1.75, (k * 5 + floor_at * 3 + title.length()) % 7 == 0))
			back.append(PoiParts.window(x, y, 1.25, 1.75))
		for x: float in [-2.6, 2.0]:
			side.append(PoiParts.window(x, y, 1.2, 1.7))
	PoiParts.walls(b, wide, deep, tall, tint, front, back, side, side, trim)
	b.block(Vector3(0, GROUND_STOREY - 0.75, 0), Vector3(wide - 0.6, 0.2, deep - 0.6), P.CREAM)
	b.push(0, tall, 0)
	PoiParts.parapet(b, wide, deep, 1.5, tint, trim)
	b.pop()
	var was := b.use(Tier.DETAIL)
	var brick := PoiParts.wall_kind(tint) == Surface.Kind.BRICK
	_sign_board(b, Vector3(0, tall + 0.72, deep * 0.5), minf(title.length() * 0.62 + 0.9, wide - 0.6), 0.86, 0.24, accent, trim)
	b.letter(title, Vector3(0, tall + 0.72, deep * 0.5 + 0.25), 0.52, P.WHITE)
	for way: float in [-1.0, 1.0]:
		# Brick corners are piers of brick; boards end against corner boards.
		for z: float in [-1.0, 1.0]:
			if brick:
				_pier(b, Vector3(way * (wide * 0.5 - 0.2), 0, z * (deep * 0.5 - 0.2)), 0.52, tall + 1.26, P.BRICK, Surface.Kind.BRICK)
			else:
				b.box(Vector3(way * (wide * 0.5 - 0.13), (tall + 1.26) * 0.5, z * (deep * 0.5 - 0.13)), Vector3(0.36, tall + 1.26, 0.36), trim)
		# A panelled bulkhead under the shop windows.
		var x := way * (1.35 + pane * 0.5)
		b.box(Vector3(x, 0.24, deep * 0.5 + 0.03), Vector3(pane, 0.42, 0.08), accent)
		var panels := maxi(roundi(pane / 1.1), 1)
		for k in panels:
			b.box(Vector3(x + lerpf(-pane * 0.5, pane * 0.5, (k + 0.5) / panels), 0.25, deep * 0.5 + 0.07), Vector3(pane / panels - 0.16, 0.26, 0.05), accent.lightened(0.1))
		# A painted name on both side walls, for people coming down the street.
		b.push(way * wide * 0.5, 0, 0, way * 90.0)
		_sign_board(b, Vector3(0, tall + 0.72, 0), minf(title.length() * 0.52 + 0.7, deep - 0.8), 0.76, 0.1, accent, trim)
		b.letter(title, Vector3(0, tall + 0.72, 0.12), 0.42, P.WHITE)
		PoiParts.moulding(b, Vector3(0, GROUND_STOREY - 0.45, 0), deep - 0.8, BELT, P.STONE_LIGHT if brick else trim)
		# Rain from the roof comes down at the back corner.
		b.box(Vector3(-way * (deep * 0.5 - 0.62), tall * 0.5 + 0.1, 0.06), Vector3(0.1, tall, 0.09), P.STEEL_DARK)
		for up: float in [0.2, 0.55, 0.9]:
			b.box(Vector3(-way * (deep * 0.5 - 0.62), tall * up, 0.05), Vector3(0.18, 0.05, 0.13), P.STEEL_DARK)
		b.pop()
	if storeys > 1:
		PoiParts.moulding(b, Vector3(0, GROUND_STOREY + 0.1, deep * 0.5), wide - 0.8, BELT, P.STONE_LIGHT if brick else trim)
	b.use(was)
	if awned:
		PoiParts.awning(b, 0, 3.75, deep * 0.5, wide - 0.8, 2.3, accent)
	else:
		PoiParts.porch(b, 0, deep * 0.5, wide - 0.3, 3.0, 2.95, accent, trim)
	PoiParts.counter(b, -wide * 0.2, -deep * 0.5 + 2.4, wide * 0.38, 0.0, accent)
	PoiShops.fit(b, title, wide, deep, [front, back, side, side], accent)
	PoiShops.pendant(b, 0.0, deep * 0.5 - 1.7, 2.75, 3.45, accent)
	b.lamp(Vector3(0, 2.6, deep * 0.5 - 1.7), 7.0, 0.8)


## A lit canopy over a pump island, and a shop with a covered front. The road is to +z.
static func gas_station(b: PoiBuilder, title: String, accent: Color, adobe := false) -> void:
	b.plinth(Rect2(-13.5, -16, 27, 27), FLOOR, P.CONCRETE, P.CONCRETE_DARK)
	b.push(0, FLOOR, 0)
	var wall_tint := P.ADOBE if adobe else P.WHITE
	# The shop.
	b.push(0, 0, -10.5)
	var wide := 15.0
	var deep := 8.0
	var tall := 4.0
	var front := [PoiParts.doorway(0, 1.8, 2.5, accent), PoiParts.clear_window(-4.0, 0.7, 4.6, 2.0), PoiParts.clear_window(4.0, 0.7, 4.6, 2.0)]
	var back := [PoiParts.door(-4.0, 1.1, 2.2, accent, &"steel")]
	var right := [PoiParts.clear_window(0, 1.2, 2.4, 1.3)]
	var left := [PoiParts.door(-1.8, 1.0, 2.2, P.NAVY), PoiParts.door(1.0, 1.0, 2.2, accent)]
	PoiParts.walls(b, wide, deep, tall, wall_tint, front, back, right, left, accent, Surface.Kind.STUCCO)
	b.push(0, tall, 0)
	PoiParts.parapet(b, wide, deep, 1.0, wall_tint, accent, Surface.Kind.STUCCO)
	b.pop()
	var was := b.use(Tier.DETAIL)
	b.box(Vector3(0, tall + 0.5, deep * 0.5 + 0.13), Vector3(7.2, 0.95, 0.26), accent)
	b.letter("FOOD MART", Vector3(0, tall + 0.5, deep * 0.5 + 0.27), 0.55, P.WHITE)
	b.use(was)
	PoiParts.porch(b, 0, deep * 0.5, wide - 0.4, 2.2, 2.75, accent, P.WHITE)
	PoiParts.counter(b, 4.6, -1.4, 3.6, -90, accent)
	PoiParts.shelves(b, -2.4, -deep * 0.5 + 0.7, 8.0)
	PoiParts.shelves(b, -3.4, 0.2, 4.0)
	PoiInsides.food_mart(b, [front, back, right, left], accent)
	b.hang(&"ice_chest", Vector3(-6.6, 0, deep * 0.5 + 0.55), 0.0, [[Vector3(0, 0.95, 0), Vector3(1.3, 1.9, 0.85)]])
	b.pop()
	# The canopy hangs out to both sides of one line of columns.
	b.push(0, 0, 4.0)
	var clear := 4.8
	for x: float in [-4.6, 4.6]:
		b.block(Vector3(x, clear * 0.5, 0), Vector3(0.5, clear, 0.5), P.WHITE)
		b.box(Vector3(x, 0.75, 0), Vector3(0.62, 1.2, 0.62), accent)
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(x, clear - 1.0, 0), Vector3(x, clear + 0.05, way * 2.6), 0.22, 0.22, P.STEEL)
	b.block(Vector3(0, clear + 0.5, 0), Vector3(17.0, 1.0, 10.0), P.WHITE)
	b.box(Vector3(0, clear + 0.55, 0), Vector3(17.12, 0.72, 10.12), accent)
	b.box(Vector3(0, clear + 1.04, 0), Vector3(17.3, 0.14, 10.3), P.STEEL)
	b.skin = Coat.GLOW
	b.box(Vector3(0, clear + 0.12, 0), Vector3(17.16, 0.1, 10.16), P.WARM)
	for x: float in [-6.2, -2.1, 2.1, 6.2]:
		for z: float in [-3.0, 3.0]:
			b.box(Vector3(x, clear - 0.03, z), Vector3(2.2, 0.1, 0.9), P.WARM)
	b.skin = Coat.MATTE
	was = b.use(Tier.DETAIL)
	b.letter(title, Vector3(0, clear + 0.56, 5.07), 0.5, P.WHITE, true)
	b.letter(title, Vector3(0, clear + 0.56, -5.07), 0.5, P.WHITE, true, Basis(Vector3.UP, PI))
	b.block(Vector3(0, 0.08, 0), Vector3(12.0, 0.16, 1.5), P.STONE_LIGHT)
	b.box(Vector3(0, 0.1, 0), Vector3(12.12, 0.1, 1.62), P.MUSTARD)
	b.use(was)
	for x: float in [-2.4, 2.4]:
		gas_pump(b, x, accent)
	for x: float in [-6.4, 6.4]:
		PoiParts.bollard(b, x, 0, 0.0)
	b.lamp(Vector3(-4.0, 4.0, 0), 9.0, 0.9)
	b.lamp(Vector3(4.0, 4.0, 0), 9.0, 0.9)
	b.pop()
	b.pop()
	PoiParts.pylon(b, -15.8, 8.0, 90, 8.2, "GAS", P.WARM, accent, ["REG 129", "DSL 144"] as Array[String])


static func gas_pump(b: PoiBuilder, x: float, accent: Color) -> void:
	var was := b.use(Tier.DETAIL)
	b.push(x, 0.16, 0)
	b.solid_box(Vector3(0, 1.0, 0), Vector3(1.0, 2.0, 0.62))
	b.box(Vector3(0, 0.08, 0), Vector3(1.1, 0.16, 0.72), P.CHARCOAL)
	b.box(Vector3(0, 0.72, 0), Vector3(0.94, 1.16, 0.56), accent)
	b.box(Vector3(0, 1.45, 0), Vector3(1.0, 0.36, 0.62), P.WHITE)
	b.hull(PoiBuilder.corners_of(Rect2(-0.5, -0.31, 1.0, 0.62), 1.63, Rect2(-0.36, -0.2, 0.72, 0.4), 1.8), P.WHITE, false)
	b.skin = Coat.GLOW
	b.turned([Vector2(0, 0), Vector2(0.24, 0.05), Vector2(0.3, 0.26), Vector2(0.2, 0.46), Vector2(0, 0.52)], 10, [P.WARM], Vector3(0, 1.8, 0))
	b.skin = Coat.MATTE
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(0, 1.45, way * 0.32), Vector3(0.7, 0.24, 0.03), P.CHARCOAL)
		b.box(Vector3(-0.1, 1.45, way * 0.34), Vector3(0.36, 0.12, 0.02), Color("9dffb0"))
		b.box(Vector3(0, 0.95, way * 0.29), Vector3(0.62, 0.34, 0.03), P.WHITE)
		b.box(Vector3(0.52 * way, 1.15, 0), Vector3(0.1, 0.42, 0.2), P.CHARCOAL)
		b.box(Vector3(0.6 * way, 1.3, 0.02), Vector3(0.1, 0.14, 0.36), P.RUBBER)
		# The hose, in a loop down the side.
		var before := Vector3(0.55 * way, 1.62, -0.18)
		for k in range(1, 9):
			var part := k / 8.0
			var next := Vector3((0.55 + sin(part * PI) * 0.3) * way, 1.62 - sin(part * PI) * 1.15 - part * 0.3, -0.18 + part * 0.36)
			b.bar(before, next, 0.05, 0.05, P.RUBBER)
			before = next
	b.pop()
	b.use(was)


## A long steel diner car with a counter, stools and booths. y = 0 is its floor.
static func diner(b: PoiBuilder, title: String) -> void:
	var wide := 17.0
	var deep := 8.0
	var tall := 3.8
	var front := [PoiParts.doorway(0, 1.6, 2.4, P.RED)]
	for x: float in [-6.4, -3.6, 3.6, 6.4]:
		front.append(PoiParts.clear_window(x, 1.05, 2.4, 1.5))
	var back := [PoiParts.door(5.0, 1.1, 2.2, P.RED, &"steel")]
	var end := [PoiParts.clear_window(0, 1.05, 3.4, 1.5)]
	PoiParts.walls(b, wide, deep, tall, P.WHITE, front, back, end, end, P.STEEL, Surface.Kind.PLAIN)
	b.block(Vector3(0, tall + 0.14, 0), Vector3(wide + 1.0, 0.28, deep + 1.0), P.WHITE)
	# A railway car's roof: a low vault from end to end.
	var vault: Array[Vector2] = []
	for k in 9:
		var angle := PI * k / 8.0
		vault.append(Vector2(cos(angle) * (deep * 0.5 - 0.35), tall + 0.28 + sin(angle) * 0.95))
	b.push(0, 0, 0, 90)
	b.prism(vault, -wide * 0.5 + 0.5, wide * 0.5 - 0.5, P.STEEL_DARK)
	b.pop()
	var was := b.use(Tier.DETAIL)
	for k in 7:
		var x := -wide * 0.5 + 1.4 + k * (wide - 2.8) / 6.0
		for part in 8:
			b.bar(Vector3(x, vault[part].y + 0.02, vault[part].x), Vector3(x, vault[part + 1].y + 0.02, vault[part + 1].x), 0.07, 0.05, P.STEEL)
	_diner_steel(b, wide, deep, tall)
	_diner_edge(b, wide + 1.0, deep + 1.0, tall)
	_diner_entrance(b, deep * 0.5)
	b.use(was)
	PoiParts.roof_vent(b, Vector3(-4.5, tall + 1.16, 0))
	PoiParts.roof_box(b, Vector3(4.5, tall + 1.16, -0.4))
	# The name, standing on the roof's edge between stepped fins.
	b.block(Vector3(0, tall + 1.35, deep * 0.5 - 0.2), Vector3(11.4, 1.7, 0.3), P.TEAL)
	b.box(Vector3(0, tall + 2.24, deep * 0.5 - 0.2), Vector3(11.7, 0.14, 0.44), P.WHITE)
	b.box(Vector3(0, tall + 0.5, deep * 0.5 - 0.2), Vector3(11.7, 0.1, 0.44), P.WHITE)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 5.76, tall + 1.35, deep * 0.5 - 0.2), Vector3(0.14, 1.8, 0.44), P.WHITE)
		b.bar(Vector3(way * 4.6, tall + 0.7, deep * 0.5 - 1.7), Vector3(way * 4.6, tall + 2.0, deep * 0.5 - 0.35), 0.1, 0.1, P.STEEL_DARK)
		for k in 3:
			var high := 1.4 - k * 0.38
			b.box(Vector3(way * (6.02 + k * 0.38), tall + 0.28 + high * 0.5, deep * 0.5 - 0.2), Vector3(0.38, high, 0.26 - k * 0.04), P.RED if k % 2 == 0 else P.WHITE)
	b.letter(title, Vector3(0, tall + 1.35, deep * 0.5 - 0.02), 0.95, P.WARM, true)
	PoiParts.counter(b, 0, -1.2, 11.0, 0.0, P.RED)
	PoiInsides.diner(b, [front, back, end, end])
	PoiParts.bench(b, -4.6, deep * 0.5 + 1.0)
	PoiParts.planter(b, 4.6, deep * 0.5 + 1.2, 3.0, 1.0)


## What a diner's walls wear: fluted steel under the sills and over the windows, two red belts,
## a hood that shades the glass, and rounded corners that carry it all the way round.
static func _diner_steel(b: PoiBuilder, wide: float, deep: float, tall: float) -> void:
	var plain := b.clad(Surface.Kind.PLAIN)
	var flute: Array[Vector2] = [Vector2(0, 0), Vector2(0.05, 0.015), Vector2(0.075, 0.055), Vector2(0.05, 0.095), Vector2(0, 0.11)]
	var belt: Array[Vector2] = [Vector2(0, 0), Vector2(0.1, 0.02), Vector2(0.1, 0.1), Vector2(0, 0.12)]
	var hood: Array[Vector2] = [Vector2(0, 0.06), Vector2(0.34, 0), Vector2(0.36, 0.05), Vector2(0, 0.24)]
	# Where the steel runs on each side, left to right as you face it: x from, x to.
	var skirts := [[Vector2(-8.2, -2.35), Vector2(2.35, 8.2)], [Vector2(-3.7, 3.7)], [Vector2(-8.2, 4.3), Vector2(5.7, 8.2)], [Vector2(-3.7, 3.7)]]
	var hoods := [[Vector2(-7.8, -2.3), Vector2(2.3, 7.8)], [Vector2(-1.95, 1.95)], [], [Vector2(-1.95, 1.95)]]
	for side in 4:
		var far := (deep if side % 2 == 0 else wide) * 0.5
		var long := (wide if side % 2 == 0 else deep) - 0.6
		b.push(0, 0, 0, side * 90.0)
		for run: Vector2 in skirts[side]:
			var mid := (run.x + run.y) * 0.5
			for row in 6:
				if row in [2, 5]:
					PoiParts.moulding(b, Vector3(mid, 0.2 + row * 0.12, far), run.y - run.x, belt, P.RED)
				else:
					PoiParts.moulding(b, Vector3(mid, 0.2 + row * 0.12, far), run.y - run.x, flute, P.STEEL)
		for row in 6:
			PoiParts.moulding(b, Vector3(0, 3.06 + row * 0.12, far), long, flute, P.STEEL)
		for run: Vector2 in hoods[side]:
			PoiParts.moulding(b, Vector3((run.x + run.y) * 0.5, 2.74, far), run.y - run.x, hood, P.RED)
		b.pop()
	# The corners, in the same bands as the walls.
	var post: Array[Vector2] = [Vector2(0.27, 0), Vector2(0.27, 0.44), Vector2(0.29, 0.44), Vector2(0.29, 0.56), Vector2(0.27, 0.56), Vector2(0.27, 0.8), Vector2(0.29, 0.8), Vector2(0.29, 0.92), Vector2(0.27, 0.92), Vector2(0.27, tall)]
	var paints: Array[Color] = [P.STEEL, P.RED, P.RED, P.RED, P.STEEL, P.RED, P.RED, P.RED, P.STEEL]
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.turned(post, 16, paints, Vector3(x * (wide * 0.5 - 0.18), 0, z * (deep * 0.5 - 0.18)))
	b.clad(plain)


## The rounded edge of a diner's roof: red over white over red, with a tube of light under it.
static func _diner_edge(b: PoiBuilder, wide: float, deep: float, tall: float) -> void:
	var plain := b.clad(Surface.Kind.PLAIN)
	var paints: Array[Color] = [P.RED, P.WHITE, P.RED]
	for row in 3:
		var foot := tall - 0.08 + row * 0.14
		var bulge: Array[Vector2] = []
		for k in 5:
			var angle := -PI * 0.5 + PI * k / 4.0
			bulge.append(Vector2(cos(angle) * 0.12, 0.07 + sin(angle) * 0.07))
		for side in 4:
			b.push(0, 0, 0, side * 90.0)
			PoiParts.moulding(b, Vector3(0, foot, (deep if side % 2 == 0 else wide) * 0.5), wide if side % 2 == 0 else deep, bulge, paints[row])
			b.pop()
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				b.turned(bulge, 12, [paints[row]], Vector3(x * wide, foot, z * deep))
	b.clad(plain)
	b.skin = Coat.GLOW
	for side in 4:
		b.push(0, 0, 0, side * 90.0)
		b.box(Vector3(0, tall - 0.05, (deep if side % 2 == 0 else wide) * 0.5 - 0.1), Vector3((wide if side % 2 == 0 else deep) - 0.2, 0.05, 0.05), Color("ff9ec0"))
		b.pop()
	b.skin = Coat.MATTE


## A diner's way in: glass blocks on both sides of the door and a round canopy on two posts.
static func _diner_entrance(b: PoiBuilder, far: float) -> void:
	var glass: Array[Color] = [P.PANE_LIGHT, P.PANE_LIGHT.lightened(0.25), P.PANE_LIGHT.darkened(0.12)]
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 1.62, 1.24, far + 0.02), Vector3(1.02, 2.48, 0.06), P.WHITE)
		for column in 4:
			for row in 10:
				b.box(Vector3(way * 1.62 + (column - 1.5) * 0.24, 0.16 + row * 0.24, far + 0.06), Vector3(0.21, 0.21, 0.06), glass[(column * 2 + row * row) % 3])
		b.drum(Vector3(way * 1.75, 0, far + 1.1), 0.055, 2.72, P.STEEL, 10)
		b.drum(Vector3(way * 1.75, 0, far + 1.1), 0.11, 0.08, P.STEEL_DARK, 10, false)
	# The canopy, drawn lying down and stood up flat over the door.
	var held := b.at
	b.at = b.at * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, far))
	for band: Array in [[1.0, 2.7, 0.09, P.RED], [0.97, 2.79, 0.08, P.WHITE], [1.0, 2.87, 0.09, P.RED]]:
		var half: Array[Vector2] = []
		for k in 13:
			var angle := PI * k / 12.0
			half.append(Vector2(cos(angle) * 2.2, sin(angle) * 1.5) * float(band[0]))
		b.prism(half, -float(band[1]) - float(band[2]), -float(band[1]), band[3], false)
	b.at = held


## Two floors of rooms off open walkways, with a stair at the end. The front is +z. Every other
## room on the ground floor stands open: see poi_motel_rooms.gd.
static func motel(b: PoiBuilder, rooms: int, accent: Color, tint: Color, other: Color) -> void:
	var each := 4.4
	var wide := rooms * each
	var deep := 7.0
	var storey := 3.2
	b.plinth(Rect2(-wide * 0.5 - 1.0, -deep * 0.5 - 0.8, wide + 8.4, deep + 3.6), FLOOR, P.PAVING, P.CONCRETE)
	b.push(0, FLOOR, 0)
	var front := []
	for k in rooms:
		var x := -wide * 0.5 + (k + 0.5) * each
		for floor_at in 2:
			var paint := accent if (k + floor_at) % 2 == 0 else other
			var way := PoiParts.door(x - 1.1, 1.0, 2.15, paint, &"steel" if (k + floor_at * 2) % 4 == 3 else &"boards")
			var pane := PoiParts.window(x + 0.75, 0.85, 1.9, 1.3, (k * 3 + floor_at) % 5 == 0)
			if floor_at == 0 and PoiMotelRooms.is_open(k):
				way = PoiMotelRooms.pried(x - 1.1, 1.0, 2.15, paint)
				pane["clear"] = true
			way["at"] = Rect2((way["at"] as Rect2).position + Vector2(0, floor_at * storey), (way["at"] as Rect2).size)
			pane["at"] = Rect2((pane["at"] as Rect2).position + Vector2(0, floor_at * storey), (pane["at"] as Rect2).size)
			front.append(way)
			front.append(pane)
	var back := []
	for k in rooms:
		for floor_at in 2:
			var pane := PoiParts.window(-wide * 0.5 + (k + 0.5) * each, 1.5 + floor_at * storey, 0.9, 0.7)
			pane["clear"] = floor_at == 0 and PoiMotelRooms.is_open(rooms - 1 - k)  # The back runs the other way.
			back.append(pane)
	PoiParts.walls(b, wide, deep, storey * 2.0, tint, front, back, [], [], P.WHITE, Surface.Kind.STUCCO)
	# Most rooms are shut for good and filled in. The others are real.
	b.solid_box(Vector3(0, storey * 1.5, -0.3), Vector3(wide - 1.0, storey - 0.2, deep - 1.6))
	for k in rooms:
		var x := -wide * 0.5 + (k + 0.5) * each
		if not PoiMotelRooms.is_open(k):
			b.solid_box(Vector3(x, storey * 0.5, -0.3), Vector3(each - (0.5 if k in [0, rooms - 1] else 0.0), storey, deep - 1.6))
			continue
		b.push(x, 0, 0)
		var paint := accent if k % 2 == 0 else other
		PoiMotelRooms.room(b, k, [PoiMotelRooms.pried(-1.1, 1.0, 2.15, paint), PoiParts.clear_window(0.75, 0.85, 1.9, 1.3)], [PoiParts.clear_window(0, 1.5, 0.9, 0.7)], paint)
		b.pop()
	PoiMotelRooms.dress(b, rooms, each, storey, deep * 0.5, accent, other)
	for x: float in [-wide * 0.25, wide * 0.25]:
		b.lamp(Vector3(x, 2.7, deep * 0.5 + 1.0), 7.0, 0.7, P.WARM, 0.25, 30.0)
	var edge := deep * 0.5 + 1.9
	b.block(Vector3(0, storey - 0.1, deep * 0.5 + 0.95), Vector3(wide, 0.2, 1.9), P.CONCRETE)
	b.box(Vector3(0, storey - 0.1, edge + 0.02), Vector3(wide + 0.04, 0.34, 0.08), accent)
	b.block(Vector3(0, storey * 2.0 + 0.16, 0.95), Vector3(wide + 1.0, 0.32, deep + 3.0), P.WHITE)
	b.box(Vector3(0, storey * 2.0 + 0.16, 0.95), Vector3(wide + 1.14, 0.16, deep + 3.14), accent)
	for k in rooms + 1:
		var x := clampf(-wide * 0.5 + k * each, -wide * 0.5 + 0.12, wide * 0.5 - 0.12)
		b.block(Vector3(x, storey, edge - 0.12), Vector3(0.16, storey * 2.0, 0.16), P.WHITE)
	PoiParts.rail(b, Vector3(-wide * 0.5, storey, edge - 0.12), Vector3(wide * 0.5, storey, edge - 0.12), P.WHITE, 1.05, 3)
	PoiParts.rail(b, Vector3(-wide * 0.5, storey, deep * 0.5), Vector3(-wide * 0.5, storey, edge - 0.12), P.WHITE, 1.05, 3)
	PoiParts.flight(b, Vector3(wide * 0.5 + storey / PoiParts.STAIR, 0, deep * 0.5 + 0.95), Vector3(wide * 0.5, storey, deep * 0.5 + 0.95), 1.5, P.CONCRETE, P.WHITE)
	PoiParts.roof_box(b, Vector3(-wide * 0.3, storey * 2.0 + 0.32, -1.0))
	PoiParts.roof_box(b, Vector3(wide * 0.2, storey * 2.0 + 0.32, -1.2))
	b.pop()
	# Marked bays in front.
	b.yard(Rect2(-wide * 0.5 - 1.0, edge + 1.4, wide + 2.0, 6.0), 0.06, P.ASPHALT, P.CONCRETE_DARK, 0.45)
	var was := b.use(Tier.DETAIL)
	for k in rooms * 2 + 1:
		b.box(Vector3(-wide * 0.5 + k * each * 0.5, 0.07, edge + 4.2), Vector3(0.12, 0.05, 4.4), P.WHITE)
	b.use(was)


## A small gabled house with a front porch and one open room. Stands on any gentle ground.
static func cottage(b: PoiBuilder, wide: float, deep: float, tint: Color, roof: Color, accent: Color, title := "", seated := true) -> void:
	var area := Rect2(-wide * 0.5 - 0.3, -deep * 0.5 - 0.3, wide + 0.6, deep + 3.2)
	var top := maxf(b.survey(area).y, 0.0) + 0.1
	b.plinth(area, top, P.TIMBER_LIGHT, P.STONE)
	b.push(0, top, 0)
	var tall := 3.1
	var pane := PoiParts.clear_window
	var sides := [[PoiParts.doorway(0, 1.3, 2.25, accent), pane.call(-wide * 0.3, 0.9, 1.6, 1.4), pane.call(wide * 0.3, 0.9, 1.6, 1.4)],
		[pane.call(-wide * 0.25, 1.0, 1.4, 1.2), pane.call(wide * 0.25, 1.0, 1.4, 1.2)], [pane.call(0, 1.0, 1.6, 1.3)], [pane.call(0, 1.0, 1.6, 1.3)]]
	PoiParts.walls(b, wide, deep, tall, tint, sides[0], sides[1], sides[2], sides[3])
	b.push(0, tall, 0)
	PoiParts.gable(b, wide, deep, deep * 0.36, roof, tint)
	b.pop()
	var was := b.use(Tier.DETAIL)
	# Panelled shutters, corner boards, and a porch floor of separate boards.
	var logs := tint == P.TIMBER
	b.push(0, 0, 0.06 if logs else 0.0)
	for x: float in [-wide * 0.3, wide * 0.3]:
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(x + way * 1.17, 1.6, deep * 0.5 + 0.03), Vector3(0.44, 1.5, 0.06), accent.darkened(0.14))
			for part: float in [-1.0, 0.0, 1.0]:
				b.box(Vector3(x + way * 1.17, 1.6 + part * 0.71, deep * 0.5 + 0.055), Vector3(0.44, 0.08, 0.06), accent)
			for part: float in [-1.0, 1.0]:
				b.box(Vector3(x + way * 1.17 + part * 0.185, 1.6, deep * 0.5 + 0.055), Vector3(0.07, 1.5, 0.06), accent)
				for k in 5:
					b.box(Vector3(x + way * 1.17, 1.6 + part * 0.355 + (k - 2) * 0.12, deep * 0.5 + 0.055), Vector3(0.3, 0.02, 0.085), accent, Basis(Vector3.RIGHT, 0.6))
	b.pop()
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			if logs:
				PoiParts.log_corner(b, x * wide * 0.5, z * deep * 0.5, tall)
			else:
				b.box(Vector3(x * (wide * 0.5 - 0.1), tall * 0.5, z * (deep * 0.5 - 0.1)), Vector3(0.28, tall, 0.28), P.WHITE)
	var boards := roundi(wide / 0.17)
	for k in boards:
		b.box(Vector3(lerpf(-wide * 0.5, wide * 0.5, (k + 0.5) / boards), 0.0, deep * 0.5 + 1.42), Vector3(wide / boards - 0.012, 0.03, 2.8), P.TIMBER_LIGHT if k % 3 else P.TIMBER)
	if title != "":
		b.box(Vector3(0, 3.95, deep * 0.5 + 0.7), Vector3(title.length() * 0.5 + 0.8, 0.75, 0.12), accent)
		b.letter(title, Vector3(0, 3.95, deep * 0.5 + 0.78), 0.44, P.WHITE)
	b.use(was)
	PoiParts.porch(b, 0, deep * 0.5, wide - 0.4, 2.5, 2.45, roof, P.WHITE)
	PoiParts.rail(b, Vector3(-wide * 0.5 + 0.4, 0, deep * 0.5 + 2.25), Vector3(-1.5, 0, deep * 0.5 + 2.25), P.WHITE, 0.95, 3)
	PoiParts.rail(b, Vector3(1.5, 0, deep * 0.5 + 2.25), Vector3(wide * 0.5 - 0.4, 0, deep * 0.5 + 2.25), P.WHITE, 0.95, 3)
	PoiParts.chimney(b, -wide * 0.5 - 0.35, -deep * 0.1, -0.4, tall + deep * 0.36 + 1.0, 1.0)
	PoiParts.counter(b, wide * 0.25, -deep * 0.5 + 0.8, 3.2, 0.0, accent)
	PoiHomes.fit(b, wide, deep, sides, tint, roof, accent, title, seated)
	b.pop()


# The camp

static func camp(b: PoiBuilder) -> void:
	b.group(&"Turnaround")
	b.plinth(Rect2(-5, -5, 10, 10), 0.03, Color("b39f7c"), P.STONE, 0.4, 0.8)
	b.group(&"CampStore")
	b.push(24, 0, -12, -90)
	cottage(b, 13.0, 9.0, P.TIMBER, P.GREEN, P.RED, "CAMP STORE")
	b.pop()
	b.group(&"Cabins")
	for cabin: Array in [[-32.0, -36.0, 90.0], [-37.0, -12.0, 90.0], [40.0, 24.0, -100.0], [30.0, 44.0, -140.0]]:
		b.push(cabin[0], 0, cabin[1], cabin[2])
		PoiKitMountain.a_frame(b, 7.0, 7.5, 6.4, P.GREEN if cabin[0] < 0.0 else P.BRICK, P.TIMBER_LIGHT, 2.2)
		b.pop()
	b.group(&"Shelter")
	PoiParts.ramada(b, 20, 12, -90, 11.0, 7.0, P.BRICK, P.TIMBER_DARK)
	b.group(&"WaterTower")
	PoiParts.water_tower(b, 44, -34, 13.0, 2.7, "CAMP", P.GREEN, P.CREAM, -90)
	b.group(&"Campfire")
	campfire(b, 4, 30)
	b.group(&"Tents")
	tent(b, 14, 46, 200, P.ORANGE)
	tent(b, 2, 48, 170, P.TEAL)
	tent(b, -9, 42, 130, P.MUSTARD)
	b.group(&"CampSign")
	b.push(13, 0, 22, 200)
	timber_sign(b, "PINE FLAT CAMP")
	b.pop()
	for spot: Vector2 in [Vector2(12, -28), Vector2(-14, -26)]:
		PoiParts.streetlamp(b, spot.x, spot.y, -90.0 if spot.x > 0.0 else 90.0, P.TIMBER_DARK)
	b.group(&"Trees")
	for spot: Vector2 in [Vector2(48, 4), Vector2(-46, -28), Vector2(34, -48), Vector2(-24, -56), Vector2(50, 40)]:
		PoiParts.tree(b, spot.x, spot.y, 1.2)


static func timber_sign(b: PoiBuilder, title: String) -> void:
	var wide := title.length() * 0.42 + 0.8
	for way: float in [-1.0, 1.0]:
		b.leg(way * wide * 0.5, 0, b.ground(way * wide * 0.5, 0) + 2.6, 0.3, P.TIMBER_DARK)
	var y := b.ground(0, 0) + 1.7
	b.block(Vector3(0, y, 0), Vector3(wide, 1.1, 0.16), P.TIMBER)
	# A frame, a little gabled roof along the top, and stones round the posts.
	for up: float in [-0.53, 0.5]:
		b.box(Vector3(0, y + up, 0), Vector3(wide, 0.11, 0.24), P.TIMBER_DARK)
	b.push(0, y + 0.62, 0, 90)
	for way: float in [-1.0, 1.0]:
		b.hull([Vector3(0, 0.3, -wide * 0.5 - 0.5), Vector3(way * 0.5, 0.02, -wide * 0.5 - 0.5), Vector3(way * 0.5, 0.02, wide * 0.5 + 0.5), Vector3(0, 0.3, wide * 0.5 + 0.5),
			Vector3(0, 0.38, -wide * 0.5 - 0.5), Vector3(way * 0.5, 0.1, -wide * 0.5 - 0.5), Vector3(way * 0.5, 0.1, wide * 0.5 + 0.5), Vector3(0, 0.38, wide * 0.5 + 0.5)], P.GREEN, false)
	b.pop()
	for way: float in [-1.0, 1.0]:
		for k in 4:
			var out := Vector2.from_angle(k * PI * 0.5 + 0.5) * 0.3
			var px := way * wide * 0.5 + out.x
			b.boulder(Vector3(px, b.ground(px, out.y) + 0.06, out.y), Vector3(0.24, 0.2, 0.22), P.STONE, P.STONE_LIGHT, k + 11 + int(way))
	b.letter(title, Vector3(0, y, 0.09), 0.42, P.CREAM)
	b.letter(title, Vector3(0, y, -0.09), 0.42, P.CREAM, false, Basis(Vector3.UP, PI))


static func campfire(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, b.ground(x, z), z)
	var was := b.use(Tier.DETAIL)
	b.solid_box(Vector3(0, 0.1, 0), Vector3(1.4, 0.5, 1.4))
	for k in 10:
		var way := Vector2.from_angle(k * TAU / 10.0) * 0.85
		b.boulder(Vector3(way.x, 0.08, way.y), Vector3(0.27, 0.22 + 0.03 * (k % 3), 0.24), P.STONE if k % 2 else P.STONE_LIGHT, P.STONE_LIGHT, k * 7 + 3)
	for k in 4:
		var way := Vector2.from_angle(k * PI * 0.5 + 0.4) * 0.5
		b.bar(Vector3(way.x, 0.0, way.y), Vector3(0, 0.75, 0), 0.14, 0.14, P.TIMBER_DARK)
	b.fire(Vector3.ZERO)
	for k in 5:
		var turn := Basis(Vector3.UP, k * TAU / 5.0)
		var spot := turn * Vector3(0, 0, 3.2)
		var y := b.ground(spot.x, spot.z)
		b.solid_box(Vector3(spot.x, y + 0.15, spot.z), Vector3(2.2, 0.7, 0.5), turn)
		# A log, sawn at both ends and flattened to sit on.
		b.turned([Vector2(0, 0), Vector2(0.23, 0), Vector2(0.27, 0.05), Vector2(0.26, 1.1), Vector2(0.28, 2.15), Vector2(0.24, 2.2), Vector2(0, 2.2)], 10, [P.TIMBER_LIGHT, P.TIMBER_LIGHT, P.TIMBER_DARK, P.TIMBER_DARK, P.TIMBER_LIGHT, P.TIMBER_LIGHT], Vector3(spot.x, y + 0.23, spot.z) - turn.x * 1.1, turn * Basis(Vector3.FORWARD, PI * 0.5))
		b.box(Vector3(spot.x, y + 0.47, spot.z), Vector3(2.1, 0.06, 0.3), P.TIMBER_LIGHT, turn)
	b.use(was)
	b.pop()


static func tent(b: PoiBuilder, x: float, z: float, yaw: float, tint: Color) -> void:
	b.push(x, b.ground(x, z), z, yaw)
	b.solid_hull([Vector3(-1.7, -0.3, -2.0), Vector3(1.7, -0.3, -2.0), Vector3(1.7, -0.3, 1.6), Vector3(-1.7, -0.3, 1.6),
		Vector3(-0.08, 2.05, -2.0), Vector3(0.08, 2.05, -2.0), Vector3(0.08, 2.05, 1.6), Vector3(-0.08, 2.05, 1.6)])
	# Canvas drawn tight between the poles: the ridge dips and the sides fall inwards.
	var cloth := b.clad(Surface.Kind.CANVAS)
	var rib := func(at: float, k: int, way: float) -> Vector3:
		var slack := 1.0 - pow(absf(at + 0.2) / 1.8, 2.0)
		var line: Array[Vector2] = [Vector2(0, 2.1 - 0.12 * slack), Vector2(0.62 - 0.05 * slack, 1.22 - 0.08 * slack), Vector2(1.22 - 0.05 * slack, 0.5 - 0.03 * slack), Vector2(1.75, 0.02), Vector2(1.77, -0.35)]
		return Vector3(line[k].x * way, line[k].y, at)
	for way: float in [-1.0, 1.0]:
		for n in 6:
			var from := -2.0 + n * 0.6
			for k in 4:
				b.face([rib.call(from, k, way), rib.call(from + 0.6, k, way), rib.call(from + 0.6, k + 1, way), rib.call(from, k + 1, way)], Vector3(0, 0.4, from + 0.3), tint if k < 3 else tint.darkened(0.3))
		# The back, and the front either side of the way in.
		for k in 4:
			b.face([rib.call(-2.0, k, way), rib.call(-2.0, k + 1, way), Vector3(0, (rib.call(-2.0, k + 1, way) as Vector3).y, -2.0), Vector3(0, (rib.call(-2.0, k, way) as Vector3).y, -2.0)], Vector3.ZERO, tint.darkened(0.12))
			var high: Vector3 = rib.call(1.6, k, way)
			var low: Vector3 = rib.call(1.6, k + 1, way)
			var gap := func(y: float) -> Vector3: return Vector3(way * 0.75 * clampf((1.65 - y) / 1.65, 0.0, 1.0), y, 1.6)
			b.face([high, low, gap.call(low.y), gap.call(high.y)], Vector3.ZERO, tint.darkened(0.12))
	b.clad(cloth)
	var was := b.use(Tier.DETAIL)
	b.face([Vector3(-0.8, -0.02, 1.58), Vector3(0.8, -0.02, 1.58), Vector3(0, 2.06, 1.58)], Vector3.ZERO, P.CHARCOAL)
	for way: float in [-1.0, 1.0]:
		# A door flap rolled back and tied, a guy rope at each corner, and pegs along the hem.
		b.pipe(Vector3(way * 0.06, 1.62, 1.66), Vector3(way * 0.8, 0.04, 1.68), 0.06, tint.lightened(0.12), 8)
		b.box(Vector3(way * 0.42, 0.86, 1.67), Vector3(0.16, 0.05, 0.15), P.CREAM)
		for end: float in [-2.0, 1.6]:
			b.bar(Vector3(0, 2.1, end), Vector3(way * 1.5, -0.05, end + signf(end) * 1.3), 0.018, 0.018, P.CREAM)
			b.bar(Vector3(way * 1.5, -0.12, end + signf(end) * 1.3), Vector3(way * 1.56, 0.14, end + signf(end) * 1.38), 0.035, 0.035, P.TIMBER_LIGHT)
		for n in 4:
			b.box(Vector3(way * 1.8, 0.04, -1.7 + n * 1.0), Vector3(0.1, 0.12, 0.04), P.TIMBER_LIGHT)
	for end: float in [-2.02, 1.62]:
		b.pipe(Vector3(0, 2.0, end), Vector3(0, 2.24, end), 0.03, P.TIMBER_LIGHT, 8)
	b.use(was)
	b.hang(&"tent", Vector3(0, 0.02, 1.64))
	b.pop()
