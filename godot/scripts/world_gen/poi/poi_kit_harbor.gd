class_name PoiKitHarbor
extends RefCounted
## The coast's places: Kelp Bay port, from the town end of the highway down to its quay,
## piers and harbour light, and the lighthouse on the eastern headland.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
## The headland stands in open country, so its buildings are set between the trees that
## WorldWilderness grows there. The check knows both and says if they ever meet.
## Heights here are world heights: metres over the sea.
const QUAY_TOP := 3.5
const QUAY := Rect2(-72, 266, 134, 66)
const PIER_X := -20.0
const PIER_END := 446.0
const PIER_HALF := 4.0
const SECOND_PIER_X := 38.0
const SECOND_PIER_END := 392.0
const LIGHT := Vector2(-104, 372)
const HEADLIGHT := Vector2(94, 76)


static func kelp_bay_port(b: PoiBuilder) -> void:
	b.group(&"Turnaround")
	b.plinth(Rect2(-7, -7, 14, 14), 0.03, P.ASPHALT, P.CONCRETE_DARK, 0.4, 0.6)
	_upper_yard(b)
	b.group(&"HarbourRoad")
	b.path([Vector2(0, 4), Vector2(0, 60), Vector2(-4, 130), Vector2(-4, 200), Vector2(-4, 262)], 8.0, P.ASPHALT)
	_quay(b)
	var top := b.level(QUAY_TOP)
	b.group(&"Warehouse")
	b.push(34, top, 282, 0)
	warehouse(b, "KELP BAY", P.TEAL)
	b.pop()
	b.group(&"MainPier")
	pier(b, PIER_X, QUAY.end.y - 0.6, PIER_END, PIER_HALF, top)
	_pier_head(b, top)
	b.group(&"SmallPier")
	pier(b, SECOND_PIER_X, QUAY.end.y - 0.6, SECOND_PIER_END, 2.4, top)
	b.group(&"Slipway")
	slipway(b)
	b.group(&"Crane")
	b.push(4, top, 322)
	crane(b)
	b.pop()
	b.group(&"Boats")
	boat(b, PIER_X + 8.4, 372, 0, 13.0, P.RED, P.WHITE)
	boat(b, PIER_X - 7.6, 404, 180, 10.0, P.SKY, P.CREAM)
	boat(b, SECOND_PIER_X + 6.2, 368, 0, 9.0, P.MUSTARD, P.WHITE)
	b.group(&"Breakwater")
	_breakwater(b)
	b.group(&"HarbourLight")
	b.push(LIGHT.x, b.level(3.2), LIGHT.y)
	lighthouse(b, 21.0, 3.5, P.RED, P.WHITE, 3)
	b.pop()


## The level ground at the end of the highway: harbour office, fish market, stores.
static func _upper_yard(b: PoiBuilder) -> void:
	b.group(&"HarbourOffice")
	b.plinth(Rect2(-36, -16, 22, 34), 0.1, P.PAVING, P.CONCRETE)
	b.push(-27, 0.1, 1, 90)
	PoiKitTown.storefront(b, 14.0, 11.0, 2, "HARBOR OFFICE", P.WHITE, P.NAVY, P.NAVY, false)
	b.pop()
	PoiParts.planter(b, -16.6, -13, 1.4, 3.0, 0.1, P.RED)
	PoiParts.bench(b, -17.4, 14, 90, 0.1)
	b.group(&"FishMarket")
	b.plinth(Rect2(15, 14, 20, 20), 0.1, P.PAVING, P.CONCRETE)
	b.push(26.5, 0.1, 24, -90)
	PoiKitTown.storefront(b, 15.0, 11.0, 1, "FISH MARKET", P.SKY, P.WHITE, P.RED, true)
	b.pop()
	b.group(&"UpperStore")
	b.plinth(Rect2(-58, 40, 40, 40), 0.08, P.CONCRETE, P.CONCRETE_DARK)
	b.push(-38, 0.08, 52)
	warehouse(b, "NET LOFT", P.RED)
	b.pop()
	b.group(&"UpperYard")
	b.plinth(Rect2(14, 52, 44, 42), 0.08, P.CONCRETE, P.CONCRETE_DARK)
	var tints: Array[Color] = [P.ORANGE, P.TEAL, P.NAVY, P.MUSTARD, P.RED, P.GREEN]
	for k in 6:
		container(b, 22.0 + (k % 3) * 13.2, 0.08, 62.0 + floori(k / 3.0) * 18.0, 0.0 if k % 2 else 90.0, tints[k])
	container(b, 22, 2.72, 62, 90, P.CREAM)
	b.group(&"Trees")
	for spot: Vector2 in [Vector2(-44, -10), Vector2(-46, 14), Vector2(42, 6), Vector2(48, 30), Vector2(-20, 104), Vector2(18, 110)]:
		PoiParts.tree(b, spot.x, spot.y, 1.1)
	for z: float in [24.0, 60.0, 100.0, 140.0, 180.0, 220.0]:
		PoiParts.streetlamp(b, 7.0, z, -90) if z < 130.0 else _path_lamp(b, 6.0, z)


static func _path_lamp(b: PoiBuilder, x: float, z: float) -> void:
	b.push(0, b.ground(x, z), 0)
	PoiParts.streetlamp(b, x, z, -90)
	b.pop()


static func _quay(b: PoiBuilder) -> void:
	b.group(&"Quay")
	var top := b.level(QUAY_TOP)
	b.footing(QUAY, top, P.CONCRETE)
	# The way down from the road, and a slope wherever the shore is lower than the quay.
	b.hull(PoiBuilder.corners_of(Rect2(-12, QUAY.position.y - 9, 16, 10), top - 2.0, Rect2(-10, QUAY.position.y - 0.5, 12, 1.5), top), P.CONCRETE_DARK, true, P.CONCRETE)
	# A dark sea wall with a coping, fenders and ladders.
	var z := QUAY.end.y
	var foot := b.survey(Rect2(QUAY.position.x, z, QUAY.size.x, 1.0)).x - 0.4
	for side: Array in [[Vector3(QUAY.get_center().x, 0, z + 0.12), QUAY.size.x, 0.0], [Vector3(QUAY.position.x - 0.12, 0, QUAY.get_center().y), QUAY.size.y, 90.0], [Vector3(QUAY.end.x + 0.12, 0, QUAY.get_center().y), QUAY.size.y, 90.0]]:
		var spot: Vector3 = side[0]
		var turn := Basis(Vector3.UP, deg_to_rad(side[2]))
		b.block(spot + Vector3.UP * (top - 0.5 + foot) * 0.5, Vector3(side[1], top - 0.5 - foot, 0.4), P.STONE, turn)
		b.box(spot + Vector3.UP * (top - 0.22), Vector3((side[1] as float) + 0.6, 0.56, 0.7), P.CONCRETE_DARK, turn)
	for x: float in [QUAY.position.x + 0.25, QUAY.end.x - 0.25]:
		b.block(Vector3(x, top + 0.18, QUAY.get_center().y), Vector3(0.45, 0.36, QUAY.size.y), P.MUSTARD)
	var was := b.use(Tier.DETAIL)
	for k in 14:
		var x := QUAY.position.x + 5.0 + k * 9.6
		b.box(Vector3(x, top - 1.3, z + 0.5), Vector3(0.7, 1.9, 0.4), P.RUBBER)
		if absf(x - PIER_X) > 6.0 and absf(x - SECOND_PIER_X) > 4.5:
			_cleat(b, x + 2.4, top, z - 0.7)
			b.block(Vector3(x, top + 0.14, z - 0.2), Vector3(3.6, 0.28, 0.32), P.MUSTARD)
	# Painted lanes.
	b.box(Vector3(-4, top + 0.01, 290), Vector3(0.3, 0.05, 66), P.WHITE)
	b.box(Vector3(-4, top + 0.01, 306), Vector3(120, 0.05, 0.3), P.WHITE)
	b.use(was)
	b.group(&"QuayStores")
	var tints: Array[Color] = [P.ORANGE, P.TEAL, P.NAVY, P.MUSTARD, P.RED, P.GREEN, P.SKY, P.CREAM]
	for k in 4:
		container(b, -62.0 + k * 3.3, top, 272, 90, tints[k])
	for k in 3:
		container(b, -62.0 + k * 3.3, top + 2.64, 272, 90, tints[k + 4])
	container(b, -60, top, 288, 8, tints[7])
	container(b, -42, top, 284, 90, tints[1])
	for k in 5:
		PoiParts.crate(b, -46.0 + k * 1.7, top, 318.0 + (k % 2) * 1.2, 1.2, P.TIMBER_LIGHT if k % 2 else P.TIMBER, k * 13.0)
	for k in 4:
		PoiParts.barrel(b, 24.0 + k * 0.8, top, 320.0, P.SKY if k % 2 else P.RED)
	_lobster_pots(b, -34, top, 322)
	for x: float in [-50.0, 12.0, 56.0]:
		b.push(0, top, 0)
		_quay_lamp(b, x, 312)
		b.pop()


static func _quay_lamp(b: PoiBuilder, x: float, z: float) -> void:
	var was := b.use(Tier.DETAIL)
	b.drum(Vector3(x, 0, z), 0.3, 0.6, P.CONCRETE_DARK, 8)
	b.solid_box(Vector3(x, 3.2, z), Vector3(0.2, 6.4, 0.2))
	b.turned([Vector2(0.13, 0.5), Vector2(0.09, 6.4), Vector2(0, 6.4)], 8, [P.NAVY], Vector3(x, 0, z))
	b.box(Vector3(x, 6.4, z), Vector3(2.0, 0.14, 0.4), P.NAVY)
	b.skin = Coat.GLOW
	for way: float in [-0.75, 0.75]:
		b.box(Vector3(x + way, 6.28, z), Vector3(0.5, 0.12, 0.34), P.WARM)
	b.skin = Coat.MATTE
	b.use(was)


static func _cleat(b: PoiBuilder, x: float, y: float, z: float) -> void:
	b.drum(Vector3(x, y, z), 0.2, 0.42, P.CHARCOAL, 8)
	b.turned([Vector2(0.32, 0.42), Vector2(0.32, 0.56), Vector2(0, 0.6)], 8, [P.CHARCOAL], Vector3(x, y, z))


static func _lobster_pots(b: PoiBuilder, x: float, y: float, z: float) -> void:
	var was := b.use(Tier.DETAIL)
	for k in 6:
		var spot := Vector3(x + (k % 3) * 1.25, y + 0.3 + floori(k / 3.0) * 0.62, z)
		b.solid_box(spot, Vector3(1.1, 0.6, 0.8))
		for edge: float in [-0.5, 0.0, 0.5]:
			b.box(spot + Vector3(edge, 0, 0), Vector3(0.09, 0.58, 0.8), P.TIMBER_LIGHT)
		b.box(spot, Vector3(1.0, 0.44, 0.66), P.GREEN.darkened(0.2))
	b.use(was)


## A gabled store on the quay: roll-up bays over a loading dock, open right through.
## y = 0 is the paving; the dock side is +z.
static func warehouse(b: PoiBuilder, title: String, accent: Color) -> void:
	var wide := 30.0
	var deep := 17.0
	var tall := 6.2
	var dock := 1.0
	b.block(Vector3(0, dock * 0.5 - 0.15, 1.6), Vector3(wide + 0.6, dock + 0.3, deep + 3.8), P.CONCRETE_DARK)
	b.box(Vector3(0, dock - 0.12, deep * 0.5 + 3.53), Vector3(wide + 0.62, 0.24, 0.1), P.MUSTARD)
	b.push(0, dock, 0)
	var bays: Array[float] = [-10.0, 0.0, 10.0]
	var front := []
	for x in bays:
		front.append(PoiParts.gap(x, 5.2, 4.2))
	var back := [PoiParts.gap(0, 5.2, 4.2)]
	for x: float in [-11.0, -6.6, 6.6, 11.0]:
		back.append(PoiParts.window(x, 3.4, 2.2, 1.4))
	var side := [PoiParts.window(-4.4, 3.4, 2.2, 1.4), PoiParts.window(4.4, 3.4, 2.2, 1.4)]
	PoiParts.walls(b, wide, deep, tall, accent, front, back, side, side, P.WHITE)
	b.push(0, tall, 0)
	PoiParts.gable(b, wide, deep, 4.0, P.STEEL_DARK, accent, P.WHITE, 0.9)
	for x: float in [-8.0, 0.0, 8.0]:
		PoiParts.roof_vent(b, Vector3(x, 4.2, 0))
	b.pop()
	# Frames, half-raised roll-up doors and rubber buffers.
	for x in bays:
		_bay(b, x, deep * 0.5, 0.0, 0.55 if x < -1.0 else 0.9)
	_bay(b, 0, -deep * 0.5, 180.0, 0.9)
	var was := b.use(Tier.DETAIL)
	for k in 16:
		for way: float in [-1.0, 1.0]:
			var x := -wide * 0.5 + 0.3 + k * (wide - 0.6) / 15.0
			if way < 0.0 and absf(x) > 3.2 or way > 0.0 and absf(absf(x) - 10.0) > 3.2 and absf(x) > 3.2:
				b.box(Vector3(x, 1.5, way * (deep * 0.5 + 0.03)), Vector3(0.14, 3.0, 0.08), accent.darkened(0.16))
	b.box(Vector3(0, tall - 1.1, deep * 0.5 + 0.2), Vector3(title.length() * 0.8 + 0.9, 0.9, 0.24), P.WHITE)
	b.letter(title, Vector3(0, tall - 1.1, deep * 0.5 + 0.33), 0.64, P.NAVY)
	b.box(Vector3(0, tall - 1.1, -deep * 0.5 - 0.2), Vector3(title.length() * 0.8 + 0.9, 0.9, 0.24), P.WHITE)
	b.letter(title, Vector3(0, tall - 1.1, -deep * 0.5 - 0.33), 0.64, P.NAVY, false, Basis(Vector3.UP, PI))
	for x: float in [-13.4, 13.4]:
		b.skin = Coat.GLOW
		b.box(Vector3(x, 4.6, deep * 0.5 + 0.3), Vector3(0.6, 0.24, 0.5), P.WARM)
		b.skin = Coat.MATTE
	b.use(was)
	for k in 3:
		PoiParts.crate(b, -12.5, 0, -6.0 + k * 1.9, 1.5, P.TIMBER_LIGHT, k * 7.0)
		PoiParts.crate(b, 12.4, 0, -5.0 + k * 1.9, 1.4, P.TIMBER, -k * 9.0)
	PoiParts.crate(b, -12.5, 1.5, -5.0, 1.3, P.TEAL, 14)
	b.lamp(Vector3(0, 5.2, 0), 14.0, 0.8)
	b.pop()
	# Ramps up to the dock at one end, and to the back door.
	var slope := dock / 0.3
	b.hull([Vector3(-wide * 0.5 - 0.3 - slope, -0.4, deep * 0.5), Vector3(-wide * 0.5 - 0.3, -0.4, deep * 0.5), Vector3(-wide * 0.5 - 0.3, -0.4, deep * 0.5 + 3.5), Vector3(-wide * 0.5 - 0.3 - slope, -0.4, deep * 0.5 + 3.5),
		Vector3(-wide * 0.5 - 0.3 - slope, 0, deep * 0.5), Vector3(-wide * 0.5 - 0.3, dock, deep * 0.5), Vector3(-wide * 0.5 - 0.3, dock, deep * 0.5 + 3.5), Vector3(-wide * 0.5 - 0.3 - slope, 0, deep * 0.5 + 3.5)], P.CONCRETE)
	b.hull([Vector3(-2.6, -0.4, -deep * 0.5 - 0.3 - slope), Vector3(2.6, -0.4, -deep * 0.5 - 0.3 - slope), Vector3(2.6, -0.4, -deep * 0.5 - 0.3), Vector3(-2.6, -0.4, -deep * 0.5 - 0.3),
		Vector3(-2.6, 0, -deep * 0.5 - 0.3 - slope), Vector3(2.6, 0, -deep * 0.5 - 0.3 - slope), Vector3(2.6, dock, -deep * 0.5 - 0.3), Vector3(-2.6, dock, -deep * 0.5 - 0.3)], P.CONCRETE)


static func _bay(b: PoiBuilder, x: float, z: float, yaw: float, raised: float) -> void:
	b.push(x, 0, z, yaw)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 2.75, 2.1, 0.05), Vector3(0.34, 4.4, 0.36), P.WHITE)
	b.box(Vector3(0, 4.38, 0.05), Vector3(5.84, 0.4, 0.4), P.WHITE)
	var drop := 4.2 * (1.0 - raised)
	b.block(Vector3(0, 4.2 - drop * 0.5, -0.15), Vector3(5.2, drop, 0.12), P.STEEL)
	var was := b.use(Tier.DETAIL)
	for k in roundi(drop / 0.35):
		b.box(Vector3(0, 4.2 - 0.3 - k * 0.35, -0.08), Vector3(5.1, 0.07, 0.06), P.STEEL_DARK)
	b.use(was)
	b.pop()


## A shipping container, 12 m long, with ribbed sides and doors at +x.
static func container(b: PoiBuilder, x: float, y: float, z: float, yaw: float, tint: Color) -> void:
	b.push(x, y, z, yaw)
	b.box(Vector3(0, 1.32, 0), Vector3(12.0, 2.5, 2.4), tint)
	b.solid_box(Vector3(0, 1.32, 0), Vector3(12.2, 2.64, 2.5))
	for px: float in [-5.95, 5.95]:
		for pz: float in [-1.17, 1.17]:
			b.box(Vector3(px, 1.32, pz), Vector3(0.2, 2.64, 0.2), tint.darkened(0.25))
	for py: float in [0.09, 2.55]:
		for pz: float in [-1.17, 1.17]:
			b.box(Vector3(0, py, pz), Vector3(12.0, 0.18, 0.18), tint.darkened(0.25))
	var was := b.use(Tier.DETAIL)
	for k in 19:
		for pz: float in [-1.0, 1.0]:
			b.box(Vector3(-5.4 + k * 0.6, 1.32, pz * 1.22), Vector3(0.28, 2.2, 0.08), tint.lightened(0.07))
	for pz: float in [-0.85, -0.25, 0.25, 0.85]:
		b.box(Vector3(6.05, 1.32, pz), Vector3(0.06, 2.3, 0.07), P.STEEL)
	b.box(Vector3(6.02, 1.32, 0), Vector3(0.06, 2.3, 0.05), tint.darkened(0.35))
	b.use(was)
	b.pop()


## A planked deck running out over the water along z, on pairs of driven piles.
static func pier(b: PoiBuilder, x: float, from: float, to: float, half: float, top: float) -> void:
	var length := to - from
	b.block(Vector3(x, top - 0.1, (from + to) * 0.5), Vector3(half * 2.0, 0.2, length), P.TIMBER_LIGHT)
	for way: float in [-1.0, 0.0, 1.0]:
		b.box(Vector3(x + way * (half - 0.5), top - 0.4, (from + to) * 0.5), Vector3(0.34, 0.44, length), P.TIMBER_DARK)
	var bents := roundi(length / 6.0)
	for k in bents + 1:
		var z := lerpf(from + 1.2, to - 0.5, float(k) / bents)
		var last := Vector3.ZERO
		for way: float in [-1.0, 1.0]:
			var px := x + way * (half - 0.35)
			# Piles stand up past the deck, capped, as moorings.
			var foot := b.leg(px, z, top + (0.85 if k % 2 == 0 else -0.3), 0.27, P.TIMBER_DARK, 8)
			if k % 2 == 0:
				b.turned([Vector2(0.33, 0), Vector2(0.33, 0.12), Vector2(0, 0.2)], 8, [P.WHITE], Vector3(px, top + 0.85, z))
			if way > 0.0:
				b.bar(Vector3(px, maxf(foot, b.level(-2.0)) + 0.5, z), Vector3(last.x, top - 0.7, z), 0.16, 0.16, P.TIMBER_DARK)
			last = Vector3(px, foot, z)
		b.box(Vector3(x, top - 0.72, z), Vector3(half * 2.0 + 0.5, 0.36, 0.4), P.TIMBER_DARK)
	# Kerbs along both edges, broken where boats lie.
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(x + way * (half - 0.14), top + 0.13, (from + to) * 0.5), Vector3(0.28, 0.26, length), P.MUSTARD)
	var was := b.use(Tier.DETAIL)
	for k in roundi(length / 0.6):
		b.box(Vector3(x, top + 0.004, from + 0.6 + k * 0.6), Vector3(half * 2.0 - 0.56, 0.02, 0.07), P.TIMBER)
	for k in maxi(roundi(length / 12.0), 1):
		for way: float in [-1.0, 1.0]:
			_cleat(b, x + way * (half - 0.7), top, from + 8.0 + k * 12.0)
	b.use(was)


## The T at the end of the main pier, with a shelter, a hoist and lamps.
static func _pier_head(b: PoiBuilder, top: float) -> void:
	var z := PIER_END + 5.0
	b.block(Vector3(PIER_X, top - 0.1, z), Vector3(30, 0.2, 10.4), P.TIMBER_LIGHT)
	for way: float in [-1.0, 0.0, 1.0]:
		b.box(Vector3(PIER_X, top - 0.4, z + way * 4.4), Vector3(30, 0.44, 0.34), P.TIMBER_DARK)
	for k in 6:
		for way: float in [-1.0, 1.0]:
			var x := PIER_X - 14.4 + k * 5.76
			b.leg(x, z + way * 4.9, top + 0.85, 0.27, P.TIMBER_DARK, 8)
			b.turned([Vector2(0.33, 0), Vector2(0.33, 0.12), Vector2(0, 0.2)], 8, [P.WHITE], Vector3(x, top + 0.85, z + way * 4.9))
	b.block(Vector3(PIER_X, top + 0.13, z + 5.0), Vector3(30, 0.26, 0.28), P.MUSTARD)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(PIER_X + way * 14.8, top + 0.13, z), Vector3(0.28, 0.26, 10.0), P.MUSTARD)
	b.push(PIER_X + 8.5, top, z + 0.6)
	for x: float in [-2.8, 2.8]:
		for pz: float in [-1.8, 1.8]:
			b.block(Vector3(x, 1.35, pz), Vector3(0.22, 2.7, 0.22), P.WHITE)
	b.block(Vector3(0, 1.2, 1.8), Vector3(5.6, 2.2, 0.12), P.TEAL)
	b.push(0, 2.7, 0)
	PoiParts.gable(b, 6.0, 4.2, 1.4, P.RED, P.TEAL, P.WHITE, 0.5)
	b.pop()
	b.pop()
	PoiParts.bench(b, PIER_X + 8.5, z + 1.6, 180, top)
	for spot: Vector2 in [Vector2(-12.5, -3.6), Vector2(-3.0, 3.6)]:
		b.push(0, top, 0)
		_quay_lamp(b, PIER_X + spot.x, z + spot.y)
		b.pop()
	PoiParts.crate(b, PIER_X - 9, top, z + 2.6, 1.1, P.TIMBER, 20)
	_lobster_pots(b, PIER_X - 7, top, z - 2.8)


## A concrete ramp from the shore down under the water, with kerbs and guide posts.
static func slipway(b: PoiBuilder) -> void:
	var x := -88.0
	var half := 4.5
	var high := 240.0
	var low := 322.0
	var top := b.ground(x, high) + 0.02
	var toe := b.level(-1.9)
	var foot := toe - 4.0
	b.hull([Vector3(x - half, foot, high), Vector3(x + half, foot, high), Vector3(x + half, foot, low), Vector3(x - half, foot, low),
		Vector3(x - half, top, high), Vector3(x + half, top, high), Vector3(x + half, toe, low), Vector3(x - half, toe, low)], P.CONCRETE)
	b.note([Vector2(x, low), Vector2(x - half, low), Vector2(x + half, low)], toe, foot, false)
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(x + way * (half + 0.1), top + 0.02, high), Vector3(x + way * (half + 0.1), toe + 0.02, low), 0.4, 0.5, P.MUSTARD, true)
	var was := b.use(Tier.DETAIL)
	for k in 40:
		var part := (k + 0.5) / 40.0
		b.box(Vector3(x, lerpf(top, toe, part) + 0.005, lerpf(high, low, part)), Vector3(half * 2.0 - 0.3, 0.03, 0.16), P.CONCRETE_DARK)
	for k in 4:
		var z := 288.0 + k * 9.0
		b.leg(x + half + 0.6, z, b.level(2.6), 0.18, P.TIMBER_DARK, 8)
	b.use(was)


## A yellow quayside crane, tall enough to find the harbour by.
static func crane(b: PoiBuilder) -> void:
	var was := b.use(Tier.SKYLINE)
	for x: float in [-2.2, 2.2]:
		for z: float in [-2.2, 2.2]:
			b.bar(Vector3(x, 0, z), Vector3(x * 0.6, 6.4, z * 0.6), 0.36, 0.36, P.MUSTARD, true)
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		b.bar(turn * Vector3(-2.0, 0.6, 2.0), turn * Vector3(1.4, 5.6, 1.4), 0.16, 0.16, P.MUSTARD.darkened(0.12))
		b.bar(turn * Vector3(-1.75, 3.2, 1.75), turn * Vector3(1.75, 3.2, 1.75), 0.2, 0.2, P.MUSTARD)
	b.drum(Vector3(0, 6.3, 0), 1.7, 0.6, P.CHARCOAL, 12)
	b.push(0, 6.9, 0, 28)
	b.block(Vector3(0, 1.3, -0.8), Vector3(2.6, 2.6, 3.6), P.MUSTARD)
	b.block(Vector3(1.9, 1.3, 0.7), Vector3(1.4, 2.0, 1.8), P.WHITE)
	b.box(Vector3(1.9, 1.6, 1.62), Vector3(1.2, 1.1, 0.06), P.PANE)
	b.box(Vector3(2.62, 1.6, 0.7), Vector3(0.06, 1.1, 1.4), P.PANE)
	b.block(Vector3(0, 1.0, -3.2), Vector3(2.8, 1.8, 1.4), P.CHARCOAL)
	var tip := Vector3(0, 12.0, 15.0)
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(way * 0.7, 1.4, 1.0), tip + Vector3(way * 0.15, 0, 0), 0.2, 0.2, P.MUSTARD)
		b.bar(Vector3(way * 0.7, 2.9, 0.4), tip + Vector3(way * 0.15, 0.5, 0), 0.16, 0.16, P.MUSTARD)
		for k in 9:
			var from := Vector3(way * 0.7, 1.4, 1.0).lerp(tip + Vector3(way * 0.15, 0, 0), k / 9.0)
			var to := Vector3(way * 0.7, 2.9, 0.4).lerp(tip + Vector3(way * 0.15, 0.5, 0), (k + 0.6) / 9.0)
			b.bar(from, to, 0.09, 0.09, P.MUSTARD.darkened(0.12))
	b.bar(Vector3(0, 2.6, -2.0), Vector3(0, 6.8, -1.6), 0.24, 0.24, P.MUSTARD)
	b.bar(Vector3(0, 6.8, -1.6), tip, 0.06, 0.06, P.CHARCOAL)
	b.bar(tip, tip + Vector3.DOWN * 9.0, 0.06, 0.06, P.CHARCOAL)
	b.box(tip + Vector3.DOWN * 9.2, Vector3(0.5, 0.7, 0.5), P.RED)
	b.pop()
	b.use(was)


## A work boat at its mooring, bow to +z, riding on the sea.
static func boat(b: PoiBuilder, x: float, z: float, yaw: float, length: float, tint: Color, cabin: Color) -> void:
	b.push(x, b.level(0.0), z, yaw)
	var half := length * 0.17
	var back := -length * 0.5
	var bow := length * 0.18
	var keel := -0.55
	var deck := length * 0.085
	b.hull(PoiBuilder.corners_of(Rect2(-half * 0.62, back + 0.25, half * 1.24, bow - back - 0.25), keel, Rect2(-half, back, half * 2.0, bow - back), deck), tint, true, P.TIMBER_LIGHT)
	b.hull([Vector3(-half * 0.62, keel, bow), Vector3(half * 0.62, keel, bow), Vector3(0.06, keel + 0.3, length * 0.42), Vector3(-0.06, keel + 0.3, length * 0.42),
		Vector3(-half, deck, bow), Vector3(half, deck, bow), Vector3(0.12, deck + 0.55, length * 0.5), Vector3(-0.12, deck + 0.55, length * 0.5)], tint, true, P.TIMBER_LIGHT)
	# Gunwales and a white line.
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(way * half, deck + 0.2, back), Vector3(way * half, deck + 0.2, bow), 0.16, 0.42, P.WHITE)
		b.bar(Vector3(way * half, deck + 0.2, bow), Vector3(way * 0.1, deck + 0.75, length * 0.5), 0.16, 0.42, P.WHITE)
	b.box(Vector3(0, deck + 0.2, back), Vector3(half * 2.0, 0.42, 0.16), P.WHITE)
	var house := length * 0.2
	b.block(Vector3(0, deck + 1.05, length * 0.03), Vector3(half * 1.3, 2.1, house), cabin)
	b.box(Vector3(0, deck + 1.5, length * 0.03), Vector3(half * 1.34, 0.7, house * 0.8), P.PANE)
	b.box(Vector3(0, deck + 1.5, length * 0.03), Vector3(half * 1.05, 0.7, house + 0.06), P.PANE)
	b.box(Vector3(0, deck + 2.18, length * 0.03), Vector3(half * 1.6, 0.16, house + 0.7), tint)
	var mast := Vector3(0, deck + 2.2, -length * 0.02)
	b.bar(mast, mast + Vector3.UP * length * 0.32, 0.12, 0.12, P.WHITE)
	b.bar(mast + Vector3.UP * 0.4, Vector3(0, deck + 3.0, back + 0.6), 0.1, 0.1, P.WHITE)
	b.bar(mast + Vector3.UP * length * 0.3, Vector3(0, deck + 3.0, back + 0.6), 0.04, 0.04, P.CHARCOAL)
	PoiParts.crate(b, 0.0, deck, back + 1.6, 0.8, P.ORANGE)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * (half + 0.1), deck - 0.2, -length * 0.15), Vector3(0.22, 0.55, 0.3), P.RUBBER)
	b.pop()


## Rough blocks tipped into the bay, with a walk along the top out to the harbour light.
static func _breakwater(b: PoiBuilder) -> void:
	var from := Vector2(-114, 276)
	var to := LIGHT + Vector2(0, 1.0)
	var top := b.level(3.2)
	var way := (to - from).normalized()
	var length := from.distance_to(to)
	var yaw := rad_to_deg(atan2(way.x, way.y))
	b.push(from.x, 0, from.y, yaw)
	# Its landward end runs into the rising shore, so it is no floor there.
	b.footing(Rect2(-1.8, -50, 3.6, length + 50), top, P.CONCRETE, false)
	var steps := roundi(length / 3.4)
	for k in steps + 1:
		for side: float in [-1.0, 1.0]:
			for row in 2:
				var dice := hash(Vector3i(k, int(side), row))
				var x := side * (2.6 + row * 2.0 + (dice % 7) * 0.1)
				var z := k * 3.4 + (dice % 5) * 0.3
				_boulder(b, x, z, top - 0.7 - row * 1.5, 2.6 + (dice % 4) * 0.35, dice)
	b.pop()
	# A round apron of the same stone carries the light.
	b.push(LIGHT.x, 0, LIGHT.y)
	var foot := b.survey(Rect2(-7, -7, 14, 14)).x - 0.8
	b.drum(Vector3(0, foot, 0), 7.0, top - foot, P.CONCRETE, 16)
	b.note([Vector2.ZERO, Vector2(6.9, 0), Vector2(-6.9, 0), Vector2(0, 6.9), Vector2(0, -6.9)], top, foot, false)
	for k in 14:
		var out := Vector2.from_angle(TAU * k / 14.0) * 8.0
		if out.y > -5.0:
			_boulder(b, out.x, out.y, top - 1.0, 3.0, hash(k))
	b.pop()


static func _boulder(b: PoiBuilder, x: float, z: float, top: float, size: float, dice: int) -> void:
	var foot := minf(b.ground(x, z), top - size * 0.6) - 0.6
	var turn := Basis(Vector3.UP, (dice % 60) * 0.1) * Basis(Vector3.RIGHT, ((dice >> 6) % 9 - 4) * 0.05)
	var tint := P.STONE if (dice >> 9) % 3 else P.STONE_LIGHT
	b.block(Vector3(x, top - size * 0.5, z), Vector3(size, size, size * 0.85), tint, turn)
	if foot < top - size:
		b.block(Vector3(x, (top - size * 0.7 + foot) * 0.5, z), Vector3(size * 1.15, top - size * 0.7 - foot, size), P.STONE.darkened(0.14), turn)


## A tapered striped tower: stone base, iron gallery, glass lantern, domed cap.
## y = 0 is the level it stands on.
static func lighthouse(b: PoiBuilder, tall: float, radius: float, stripe: Color, plain: Color, bands: int) -> void:
	var was := b.use(Tier.SKYLINE)
	var neck := radius * 0.62
	var plinth_top := 1.5
	b.turned([Vector2(radius + 0.75, -0.3), Vector2(radius + 0.6, plinth_top - 0.25), Vector2(radius + 0.75, plinth_top - 0.25), Vector2(radius + 0.75, plinth_top), Vector2(0, plinth_top)], 20, [P.STONE, P.STONE_LIGHT])
	var profile: Array[Vector2] = []
	var tints: Array[Color] = []
	for k in bands * 2 + 1:
		profile.append(Vector2(lerpf(radius, neck, pow(k / (bands * 2.0), 0.8)), lerpf(plinth_top, tall, k / (bands * 2.0))))
		tints.append(stripe if k % 2 == 0 else plain)
	b.turned(profile, 24, tints)
	b.solid_hull(PoiBuilder.corners_of(Rect2(-radius, -radius, radius * 2.0, radius * 2.0).grow(-radius * 0.12), -0.3, Rect2(-neck, -neck, neck * 2.0, neck * 2.0).grow(-neck * 0.12), tall))
	# The gallery, on brackets.
	var deck := neck + radius * 0.45
	b.turned([Vector2(neck, tall - radius * 0.3), Vector2(deck, tall), Vector2(deck, tall + 0.22), Vector2(0, tall + 0.22)], 20, [P.CHARCOAL])
	b.drum(Vector3(0, tall, 0), deck, 0.22, P.CHARCOAL, 20)
	var lantern := neck * 0.72
	var glass := radius * 0.72
	var y := tall + 0.22
	b.turned([Vector2(lantern + 0.12, 0), Vector2(lantern + 0.12, 0.6), Vector2(lantern, 0.6)], 16, [plain], Vector3(0, y, 0))
	b.solid_box(Vector3(0, y + 0.3 + glass * 0.5, 0), Vector3(lantern * 1.7, glass + 0.6, lantern * 1.7))
	b.skin = Coat.GLOW
	b.turned([Vector2(lantern * 0.34, 0.5), Vector2(lantern * 0.62, 0.6 + glass * 0.3), Vector2(lantern * 0.62, 0.6 + glass * 0.7), Vector2(lantern * 0.3, 0.6 + glass * 0.95)], 12, [P.BEACON], Vector3(0, y, 0))
	b.skin = Coat.GLASS
	b.turned([Vector2(lantern, 0.6), Vector2(lantern, 0.6 + glass)], 12, [P.PANE_WARM], Vector3(0, y, 0))
	b.skin = Coat.MATTE
	for k in 8:
		var way := Vector2.from_angle(TAU * k / 8.0) * lantern
		b.box(Vector3(way.x, y + 0.6 + glass * 0.5, way.y), Vector3(0.11, glass, 0.11), P.CHARCOAL)
	b.turned([Vector2(lantern + 0.4, 0), Vector2(lantern + 0.4, 0.16), Vector2(lantern * 0.8, glass * 0.36), Vector2(lantern * 0.3, glass * 0.6), Vector2(0, glass * 0.66)], 16, [stripe], Vector3(0, y + 0.6 + glass, 0))
	b.turned([Vector2(0.22, 0), Vector2(0.24, 0.24), Vector2(0, 0.42)], 8, [P.CHARCOAL], Vector3(0, y + 0.6 + glass * 1.64, 0))
	b.bar(Vector3(0, y + glass * 1.6, 0), Vector3(0, y + glass * 1.6 + 2.4, 0), 0.07, 0.07, P.CHARCOAL)
	b.use(Tier.SHELL)
	PoiParts.ring_rail(b, y, deck - 0.1, 14, P.CHARCOAL)
	# The door and stair windows.
	b.push(0, 0, 0, 0)
	b.box(Vector3(0, 1.4, radius + 0.35), Vector3(1.9, 2.8, 1.3), P.WHITE)
	b.solid_box(Vector3(0, 1.4, radius + 0.35), Vector3(1.9, 2.8, 1.3))
	b.use(Tier.DETAIL)
	b.box(Vector3(0, 1.15, radius + 1.0), Vector3(1.15, 2.2, 0.1), P.NAVY)
	b.box(Vector3(0, 1.75, radius + 1.05), Vector3(0.7, 0.6, 0.06), P.PANE_WARM)
	b.box(Vector3(0, 2.9, radius + 0.45), Vector3(2.2, 0.2, 1.7), stripe)
	b.box(Vector3(0.42, 1.1, radius + 1.07), Vector3(0.08, 0.18, 0.08), P.MUSTARD)
	b.pop()
	for k in 3:
		var part := 0.28 + k * 0.24
		var out := lerpf(radius, neck, pow(part, 0.8))
		b.push(0, lerpf(plinth_top, tall, part), 0, k * 90.0)
		b.box(Vector3(0, 0, out - 0.05), Vector3(0.95, 1.4, 0.34), P.STONE_LIGHT)
		b.box(Vector3(0, 0, out + 0.08), Vector3(0.66, 1.1, 0.14), P.PANE)
		b.pop()
	b.lamp(Vector3(0, y + 0.6 + glass * 0.5, 0), 12.0, 1.4)
	b.beacon(Vector3(0, y + 0.6 + glass * 0.5, 0))
	b.use(was)


# The headland

static func headland(b: PoiBuilder) -> void:
	b.group(&"Turnaround")
	b.plinth(Rect2(-7, -7, 14, 14), 0.03, P.ASPHALT, P.CONCRETE_DARK, 0.4, 0.6)
	b.group(&"Lighthouse")
	b.push(HEADLIGHT.x, 0, HEADLIGHT.y)
	var top := maxf(b.survey(Rect2(-7, -7, 14, 14)).y, 0.0) + 0.1
	b.plinth(Rect2(-6.4, -6.4, 12.8, 12.8), top, P.PAVING, P.STONE)
	b.push(0, top, 0, -135)
	lighthouse(b, 27.0, 4.2, P.RED, P.WHITE, 4)
	b.pop()
	b.pop()
	b.group(&"KeepersCottage")
	b.push(30, 0, 56, 210)
	PoiKitTown.cottage(b, 12.0, 8.5, P.WHITE, P.RED, P.NAVY)
	b.pop()
	b.group(&"FogSignal")
	b.push(98, 0, 55, 60)
	_fog_signal(b)
	b.pop()
	b.group(&"Grounds")
	b.path([Vector2(5, 5), Vector2(26, 26), Vector2(52, 36), Vector2(68, 42), Vector2(70, 50), Vector2(71, 66), Vector2(87, 74)], 2.6, P.PAVING)
	_bluff_wall(b)
	b.push(16, 0, 14, 215)
	PoiKitTown.timber_sign(b, "KELP BAY LIGHT")
	b.pop()
	b.group(&"Picnic")
	PoiParts.ramada(b, 0, 50, 10, 10.0, 6.5, P.TEAL, P.TIMBER_DARK)
	b.group(&"Flag")
	_flag(b, 78, 84)


## A dry stone wall round the edge of the bluff.
static func _bluff_wall(b: PoiBuilder) -> void:
	var line: Array[Vector2] = [Vector2(98, 96), Vector2(108, 94), Vector2(118, 88), Vector2(124, 78), Vector2(124, 62)]
	for i in line.size() - 1:
		var parts := maxi(roundi(line[i].distance_to(line[i + 1]) / 3.0), 1)
		for k in parts:
			var a := line[i].lerp(line[i + 1], float(k) / parts)
			var c := line[i].lerp(line[i + 1], float(k + 1) / parts)
			var middle := (a + c) * 0.5
			var y := minf(b.ground(a.x, a.y), b.ground(c.x, c.y))
			var high := maxf(b.ground(a.x, a.y), b.ground(c.x, c.y)) + 0.95
			var turn := Basis(Vector3.UP, atan2(-(c.y - a.y), c.x - a.x))
			b.block(Vector3(middle.x, (high + y - 0.6) * 0.5, middle.y), Vector3(a.distance_to(c) + 0.1, high - y + 0.6, 0.6), P.STONE_LIGHT if k % 2 else P.STONE, turn)
			b.box(Vector3(middle.x, high + 0.06, middle.y), Vector3(a.distance_to(c) + 0.12, 0.16, 0.76), P.WHITE, turn)


static func _fog_signal(b: PoiBuilder) -> void:
	b.plinth(Rect2(-3.2, -2.7, 6.4, 5.4), maxf(b.survey(Rect2(-3.2, -2.7, 6.4, 5.4)).y, 0.0) + 0.1, P.PAVING, P.STONE)
	b.push(0, maxf(b.survey(Rect2(-3.2, -2.7, 6.4, 5.4)).y, 0.0) + 0.1, 0)
	PoiParts.walls(b, 5.6, 4.6, 2.9, P.WHITE, [PoiParts.window(-1.3, 1.1, 1.2, 1.1), PoiParts.window(1.3, 1.1, 1.2, 1.1)], [PoiParts.door(0, 1.1, 2.2, P.NAVY)], [], [], P.NAVY)
	b.solid_box(Vector3(0, 1.4, 0), Vector3(4.8, 2.8, 3.8))
	b.push(0, 2.9, 0)
	PoiParts.gable(b, 5.6, 4.6, 1.7, P.RED, P.WHITE, P.WHITE, 0.4)
	b.pop()
	b.turned([Vector2(0.2, 0), Vector2(0.24, 0.9), Vector2(0.75, 1.5), Vector2(0.62, 1.5), Vector2(0.0, 0.9)], 14, [P.RED, P.RED, P.WHITE, P.CHARCOAL], Vector3(0, 3.3, 2.0), Basis(Vector3.RIGHT, PI * 0.5))
	b.pop()


static func _flag(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, b.ground(x, z), z)
	b.leg(0, 0, 0.3, 0.9, P.STONE)
	b.turned([Vector2(0.1, 0), Vector2(0.05, 9.0), Vector2(0, 9.0)], 8, [P.WHITE])
	b.solid_box(Vector3(0, 4.5, 0), Vector3(0.2, 9.0, 0.2))
	b.turned([Vector2(0, 0), Vector2(0.14, 0.1), Vector2(0, 0.24)], 8, [P.MUSTARD], Vector3(0, 9.0, 0))
	for k in 3:
		for part in 5:
			b.box(Vector3(0.35 + part * 0.5, 8.7 - k * 0.45 - part * 0.03, sin(part * 1.3) * 0.12), Vector3(0.52, 0.45, 0.05), [P.RED, P.WHITE, P.NAVY][k], Basis(Vector3.UP, cos(part * 1.3) * -0.3))
	b.pop()
