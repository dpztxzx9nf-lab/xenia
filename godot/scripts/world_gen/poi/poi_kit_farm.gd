class_name PoiKitFarm
extends RefCounted
## Millbrook, the farm town across the river. It stands where a road met a railway, as towns on
## the plains do: the grain elevator by the tracks is the tallest thing for miles, one main street
## runs past it, and behind the last house the fields begin. Two farms stand out in them.
##
## The corn is taller than a man. It stops nobody and hides everybody.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Parts := preload("res://scripts/world_gen/poi/poi_parts.gd")
const City := preload("res://scripts/world_gen/poi/poi_kit_city.gd")
const Suburb := preload("res://scripts/world_gen/poi/poi_kit_suburb.gd")
const Props := preload("res://scripts/world_gen/poi/poi_props.gd")

const FLOOR := 0.16  # Every floor here is this far over the pad.
const STREET := 5.6  # Half of the main street.
const LOFT := 3.7

## [x, z, yaw, floors, title, walls, trim, doors, plan of its rooms]. Fronts are on the street.
const STORES: Array[Array] = [
	[-17.8, -20.5, 90.0, 2, "MILLBROOK MARKET", P.CREAM, P.WHITE, P.GREEN, &"city_grocer"],
	[-17.8, -35.6, 90.0, 1, "BARBER", P.SKY, P.WHITE, P.RED, &""],
	[-17.8, 20.5, 90.0, 2, "FEED AND SEED", P.MUSTARD, P.CREAM, P.BRICK_DARK, &"city_hardware"],
	[17.8, -20.5, -90.0, 2, "HARDWARE", P.BRICK, P.CREAM, P.NAVY, &"city_hardware"],
	[17.8, 20.5, -90.0, 1, "DRUG STORE", P.WHITE, P.SAGE, P.TEAL, &"city_pharmacy"],
	[17.8, 35.6, -90.0, 2, "GUNS AND TACKLE", P.BRICK_DARK, P.CREAM, P.CHARCOAL, &"city_guns"],
]
## As Suburb.HOUSES. The last two are the farmhouses.
const HOUSES: Array[Array] = [
	[26.0, -84.0, 0.0, Suburb.House.BUNGALOW, P.WHITE, P.BRICK_DARK, P.GREEN],
	[52.0, -84.0, 0.0, Suburb.House.COLONIAL, P.CREAM, P.SHAKE, P.NAVY],
	[50.0, -48.0, 180.0, Suburb.House.BUNGALOW, P.SKY, P.SLATE, P.WHITE],
	[-32.0, -84.0, 0.0, Suburb.House.RANCH, P.WHITE, P.SHAKE, P.RED],
	[102.0, -72.0, 90.0, Suburb.House.COLONIAL, P.WHITE, P.SLATE, P.BRICK_DARK],
	[77.0, 46.0, 90.0, Suburb.House.BUNGALOW, P.MUSTARD, P.BRICK_DARK, P.WHITE],
]
## x, z and yaw.
const BARNS: Array[Vector3] = [Vector3(142, -98, -90), Vector3(112, 88, 180)]
const CHURCH := Vector3(26, 66, -90)
const ELEVATOR := Vector3(-74, -34, 0)
const DEPOT := Vector3(-78, 24, -90)
const TRACK := -98.0
const SIDING := -90.0
const CARS: Array[Array] = [[-64.0, P.BRICK_DARK, false], [-49.0, P.RUST, true], [-34.0, P.GREEN, false]]  # [z, paint, standing open]
const CORN: Array[Rect2] = [Rect2(30, -172, 62, 66), Rect2(40, 104, 66, 62)]
const WHEAT := Rect2(124, 18, 58, 46)
const PATCH := Rect2(-66, 48, 46, 54)

const WALLS := Color("ded5c1")
const STALK: Array[Color] = [Color("6fae38"), Color("83bd42"), Color("96c552"), Color("a8b848")]
const TASSEL := Color("d9b45a")
const LANE := Color("a48b68")
const STUBBLE := Color("cfa552")


static func millbrook(b: PoiBuilder) -> void:
	_streets(b)
	for i in STORES.size():
		var row := STORES[i]
		b.group(StringName("Store%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		b.plinth(Rect2(-7.6, -8.2, 15.2, 16.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
		City.store(b, 14.8, 16.0, row[3], row[4], row[5], row[6], row[7])
		b.pop()
	for i in HOUSES.size():
		var row := HOUSES[i]
		b.group(StringName("House%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		match row[3]:
			Suburb.House.RANCH: Suburb.ranch(b, row[4], row[5], row[6])
			Suburb.House.COLONIAL: Suburb.colonial(b, row[4], row[5], row[6])
			Suburb.House.BUNGALOW: Suburb.bungalow(b, row[4], row[5], row[6])
		b.pop()
		b.push(row[0], 0, row[1], row[2])
		Suburb._yard(b, [4, 1, 7, 2, 4, 1][i], row[3])
		b.pop()
	for i in BARNS.size():
		b.group(StringName("Barn%d" % (i + 1)))
		b.push(BARNS[i].x, FLOOR, BARNS[i].y, BARNS[i].z)
		barn(b, [P.RED, P.BRICK_DARK][i])
		b.pop()
	b.group(&"Church")
	b.push(CHURCH.x, FLOOR, CHURCH.y, CHURCH.z)
	church(b)
	b.pop()
	b.group(&"Elevator")
	b.push(ELEVATOR.x, FLOOR, ELEVATOR.y, ELEVATOR.z)
	elevator(b)
	b.pop()
	b.group(&"Depot")
	b.push(DEPOT.x, FLOOR, DEPOT.y, DEPOT.z)
	depot(b)
	b.pop()
	b.group(&"Railway")
	_railway(b)
	b.group(&"Farms")
	_farms(b)
	b.group(&"Fields")
	for field in CORN:
		_corn(b, field)
	_wheat(b, WHEAT)
	_patch(b, PATCH)


# Between them

static func _streets(b: PoiBuilder) -> void:
	b.group(&"Streets")
	b.path([Vector2(0, -92), Vector2(0, 92)], STREET * 2.0, P.ASPHALT)
	b.path([Vector2(-STREET, 0), Vector2(-66, 0)], 7.0, P.ASPHALT, 0.085)
	for side: float in [-1.0, 1.0]:
		b.path([Vector2(side * STREET, -66), Vector2(74 if side > 0.0 else -46, -66)], 7.0, P.ASPHALT, 0.085)
		# Pavements before the shops, broken where the other streets come in.
		for run: Array in [[-59.0, -12.6], [12.6, 76.0]]:
			b.plinth(Rect2(STREET if side > 0.0 else -STREET - 4.2, run[0], 4.2, run[1] - run[0]), FLOOR, P.PAVING, P.CONCRETE, 0.4, 0.22)
	# Gravel lanes out to the farms, and the yards at the end of them.
	b.path([Vector2(120, -6), Vector2(120, -98), Vector2(131, -98)], 4.4, LANE, 0.07)
	b.path([Vector2(95, 6), Vector2(95, 62), Vector2(112, 66), Vector2(112, 76)], 4.4, LANE, 0.07)
	b.path([Vector2(-70, -4), Vector2(-60, -34), Vector2(-67, -34)], 5.0, LANE, 0.06)
	var was := b.use(Tier.DETAIL)
	for k in 14:
		var z := -84.0 + k * 12.6
		if absf(z) > 8.0 and absf(z + 66.0) > 5.0:
			b.box(Vector3(0, 0.1, z), Vector3(0.16, 0.02, 3.4), P.MUSTARD)
	for z: float in [-54, -28, 14, 42, 72]:
		Parts.streetlamp(b, -6.4, z, 90)
		Parts.streetlamp(b, 6.4, z + 6.0, -90)
	for spot: Vector3 in [Vector3(-8.6, -28.2, 90), Vector3(8.6, 28.2, -90), Vector3(8.6, -13.6, -90)]:
		Parts.bench(b, spot.x, spot.y, spot.z, 0.16)
	for spot: Vector2 in [Vector2(-8.8, -13.8), Vector2(8.8, 13.8)]:
		Parts.planter(b, spot.x, spot.y, 1.0, 2.2, 0.16, P.MUSTARD)
	Props.hydrant(b, 6.6, -57.0)
	Props.hydrant(b, -6.6, 40.0)
	b.use(was)
	Props.market_stand(b, -12.0, 44.0, 90.0)
	Props.produce_crate(b, -11.6, 47.4, 80.0, NAN, 1)
	Props.produce_crate(b, -12.6, 48.6, 20.0, NAN, 2)
	for spot: Vector2 in [Vector2(-14, -52), Vector2(14, -50), Vector2(16, -58), Vector2(-14, 60), Vector2(-16, 76), Vector2(14, 92), Vector2(38, -98), Vector2(70, -96), Vector2(12, -98), Vector2(-16, -98), Vector2(-56, -98), Vector2(66, -36), Vector2(36, -34),
			Vector2(84, -88), Vector2(88, -58), Vector2(60, 60), Vector2(62, 34), Vector2(-46, 14), Vector2(-52, -14), Vector2(-40, -46), Vector2(-48, -56), Vector2(44, 14), Vector2(64, 14), Vector2(100, 14), Vector2(60, -14), Vector2(90, -14),
			Vector2(150, -14), Vector2(164, -18), Vector2(130, 110), Vector2(134, 78), Vector2(-120, -60), Vector2(-126, 20), Vector2(-118, 84), Vector2(-140, -20), Vector2(-132, -110), Vector2(-60, 126), Vector2(-20, 128), Vector2(-60, -140), Vector2(-20, -150)]:
		Parts.tree(b, spot.x, spot.y, 1.0 + 0.35 * absf(sin(spot.x + spot.y)))


static func _railway(b: PoiBuilder) -> void:
	b.path([Vector2(TRACK, -196), Vector2(TRACK, 196)], 4.4, P.STONE, 0.1)
	b.path([Vector2(TRACK, -124), Vector2(SIDING, -92), Vector2(SIDING, 46)], 4.0, P.STONE, 0.08)
	var was := b.use(Tier.DETAIL)
	for line: Array in [[TRACK, -195.0, 195.0], [SIDING, -91.0, 45.0]]:
		var z: float = line[1]
		while z <= line[2]:
			b.box(Vector3(line[0], 0.14, z), Vector3(2.5, 0.12, 0.26), P.TIMBER_DARK)
			z += 1.3
	b.use(Tier.SHELL)
	for side: float in [-0.75, 0.75]:
		b.box(Vector3(TRACK + side, 0.27, 0), Vector3(0.09, 0.16, 391), P.STEEL_DARK)
		b.box(Vector3(SIDING + side, 0.27, -23), Vector3(0.09, 0.16, 137), P.STEEL_DARK)
		b.bar(Vector3(TRACK + side, 0.26, -124), Vector3(SIDING + side, 0.26, -91.4), 0.09, 0.16, P.STEEL_DARK)
	b.use(was)
	# The stop at the end of the siding.
	for side: float in [-0.9, 0.9]:
		b.bar(Vector3(SIDING + side, 0, 47.4), Vector3(SIDING + side, 1.3, 45.6), 0.24, 0.24, P.TIMBER_DARK, true)
	b.block(Vector3(SIDING, 1.15, 45.6), Vector3(2.6, 0.4, 0.3), P.RED)
	for car in CARS:
		b.push(SIDING, 0.34, car[0])
		_box_car(b, car[1], car[2])
		b.pop()


## Twelve metres of box car along z, on two bogies. An open one can be climbed into.
static func _box_car(b: PoiBuilder, tint: Color, open: bool) -> void:
	var deck := 1.1
	var tall := 2.9
	b.use(Tier.SHELL)
	b.block(Vector3(0, deck - 0.14, 0), Vector3(2.9, 0.28, 12.0), P.STEEL_DARK)
	for way: float in [-1.0, 1.0]:
		for axle: float in [-0.9, 0.9]:
			for side: float in [-0.75, 0.75]:
				b.pipe(Vector3(side - 0.07, 0.42, way * 4.2 + axle), Vector3(side + 0.07, 0.42, way * 4.2 + axle), 0.42, P.CHARCOAL, 14)
		b.block(Vector3(0, 0.55, way * 4.2), Vector3(2.0, 0.36, 2.5), P.CHARCOAL)
		b.solid_box(Vector3(0, 0.32, way * 4.2), Vector3(1.7, 1.3, 2.6))
		b.solid_box(Vector3(0, 0.75, way * 4.2), Vector3(1.4, 0.5, 2.0))
		b.block(Vector3(0, deck + tall * 0.5, way * 5.92), Vector3(2.9, tall, 0.12), tint)
		b.box(Vector3(0, 0.95, way * 6.3), Vector3(0.24, 0.24, 0.8), P.CHARCOAL)
		for side: float in [-1.0, 1.0]:
			b.block(Vector3(side * 1.4, deck + tall * 0.5, way * 3.6), Vector3(0.1, tall, 4.6), tint)
			for k in 4:
				b.box(Vector3(side * 1.48, deck + tall * 0.5, way * (1.7 + k * 1.35)), Vector3(0.08, tall, 0.12), tint.darkened(0.2))
	for side: float in [-1.0, 1.0]:
		var aside := 2.5 if open and side > 0.0 else 0.0
		b.block(Vector3(side * 1.5, deck + tall * 0.5, aside), Vector3(0.08, tall - 0.1, 2.6), tint.lightened(0.08))
		b.box(Vector3(side * 1.55, deck + tall - 0.06, 1.2), Vector3(0.08, 0.1, 5.4), P.STEEL_DARK)
	b.block(Vector3(0, deck + tall + 0.08, 0), Vector3(3.1, 0.16, 12.2), P.STEEL_DARK)
	if open:
		for k in 3:
			b.block(Vector3(2.85 - k * 0.42, (k + 1) * 0.3 - 0.34, 0), Vector3(0.44, (k + 1) * 0.6, 1.4), P.TIMBER_LIGHT)


static func _farms(b: PoiBuilder) -> void:
	# North of the road they kept cattle. The round pen lies behind the barn.
	Props.grain_silo(b, 142.0, -124.0, 0.0, NAN, 3.2, 11.0)
	Props.grain_silo(b, 149.6, -124.0, 0.0, NAN, 3.2, 9.0)
	Props.wind_pump(b, 112.0, -108.0, 0.0, NAN, 10.0)
	Props.water_trough(b, 160.0, -84.0, 0.0)
	Props.farm_trailer(b, 126.0, -86.0, 20.0)
	# What its wheels stand on.
	for spot: Vector3 in [Vector3(126, -86, 20), Vector3(101, 74, 100)]:
		b.push(spot.x, 0, spot.y, spot.z)
		b.solid_box(Vector3(0, 0.36, 0), Vector3(1.7, 0.72, 0.8))
		b.solid_box(Vector3(0, 0.3, 1.8), Vector3(0.2, 0.6, 1.0))
		b.pop()
	Props.plough(b, 128.0, -112.0, -30.0)
	for run: Array in [[Vector2(156, -80), Vector2(180, -80)], [Vector2(180, -80), Vector2(180, -114)], [Vector2(180, -114), Vector2(156, -114)], [Vector2(156, -114), Vector2(156, -106)], [Vector2(156, -90), Vector2(156, -80)]]:
		Props.cattle_fence(b, run[0], run[1])
	Props.round_bale(b, 166.0, -100.0, 20.0)
	Props.round_bale(b, 168.6, -98.6, 70.0)
	# South of it, wheat and bees.
	Props.grain_silo(b, 126.0, 86.0, 0.0, NAN, 2.8, 9.0)
	Props.farm_trailer(b, 101.0, 74.0, 100.0, NAN, P.RED, false)
	Props.beehives(b, 72.0, 66.0, 30.0)
	Props.milk_churns(b, 104.6, 78.8, 0.0)
	Props.wheelbarrow(b, 119.0, 74.0, 40.0)


# Fields. Nothing in them stops a step or a shot.

static func _soil(b: PoiBuilder, area: Rect2, tint: Color) -> void:
	b.use(Tier.SHELL)
	b.path([Vector2(area.get_center().x, area.position.y), Vector2(area.get_center().x, area.end.y)], area.size.x, tint, 0.05)


## Rows of corn 2.4 m tall with a way in at each side, and a clearing somewhere in the middle.
static func _corn(b: PoiBuilder, area: Rect2) -> void:
	_soil(b, area, Color("4f4a26"))
	b.shaded(false)
	var clear := clearing(area)
	var rows := int(area.size.x / 1.3)
	var steps := int(area.size.y / 0.7)
	for i in rows:
		var x := area.position.x + 0.8 + i * 1.3
		for k in steps:
			var z := area.position.y + 0.6 + k * 0.7
			var dice := fposmod(sin(x * 12.99 + z * 78.23) * 43758.5, 1.0)
			var other := fposmod(dice * 57.3, 1.0)
			if dice < 0.06 or Vector2(x, z).distance_to(clear) < 5.5 or absf(z - clear.y) < 1.1 and x < clear.x:
				continue
			var tall := 2.0 + other * 0.65
			var foot := Vector3(x + (other - 0.5) * 0.3, 0.02, z)
			var tint := STALK[int(dice * 97.0) % STALK.size()]
			# A stalk, and three leaves that rise from it, arch over and hang; each is seen from both sides.
			var top := foot + Vector3(0.12 * sin(dice * 40.0), tall, 0.12 * cos(dice * 40.0))
			var across := Vector3(cos(dice * 6.0), 0, sin(dice * 6.0)) * 0.05
			_blade(b, [foot - across, foot + across, top], tint.darkened(0.18))
			for n in 3:
				var turn := dice * 6.0 + n * 2.3
				var way := Vector3(cos(turn), 0, sin(turn))
				var wide := Vector3(-way.z, 0, way.x) * 0.095
				var base := foot.lerp(top, 0.24 + n * 0.2)
				var bend := base + way * 0.34 + Vector3.UP * 0.55
				_blade(b, [base, bend + wide, bend + way * 0.5 - Vector3.UP * 0.42, bend - wide], tint.lightened(0.05 * n))
			if dice > 0.35:
				_blade(b, [top - across * 0.8, top + across * 0.8, top + across * 1.2 + Vector3.UP * 0.26, top - across * 2.4 + Vector3.UP * 0.34], TASSEL)
	b.shaded(true)


static func _blade(b: PoiBuilder, corners: Array[Vector3], tint: Color) -> void:
	var out := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized() * 9.0
	b.face(corners, corners[0] - out, tint)
	b.face(corners, corners[0] + out, tint.darkened(0.08))


## Where somebody camped out of sight.
static func clearing(area: Rect2) -> Vector2:
	return area.position + area.size * Vector2(0.62, 0.55)


static func _wheat(b: PoiBuilder, area: Rect2) -> void:
	_soil(b, area, STUBBLE)
	var was := b.use(Tier.DETAIL)
	b.shaded(false)
	for i in int(area.size.y / 1.6):
		var z := area.position.y + 0.8 + i * 1.6
		b.box(Vector3(area.get_center().x, 0.14, z), Vector3(area.size.x - 0.8, 0.2, 0.3), STUBBLE.lightened(0.12 if i % 2 else 0.0))
	b.shaded(true)
	b.use(was)
	for k in 7:
		Props.round_bale(b, area.position.x + 7.0 + fposmod(k * 23.0, area.size.x - 14.0), area.position.y + 6.0 + fposmod(k * 17.0, area.size.y - 12.0), k * 50.0)


## Cabbages in ridges, and one end of the field where somebody still tended the beds.
static func _patch(b: PoiBuilder, area: Rect2) -> void:
	_soil(b, area, Color("5a4530"))
	b.shaded(false)
	for i in int(area.size.x / 1.4) - 1:
		var x := area.position.x + 1.4 + i * 1.4
		b.box(Vector3(x, 0.07, area.get_center().y - 5.0), Vector3(0.7, 0.14, area.size.y - 12.0), Color("6a5138"))
		for k in int((area.size.y - 12.0) / 1.1):
			var z := area.position.y + 1.6 + k * 1.1
			var dice := fposmod(sin(x * 12.99 + z * 78.23) * 43758.5, 1.0)
			if dice < 0.12:
				continue
			var foot := Vector3(x, 0.13, z)
			for n in 4:
				var way := Vector3(cos(dice * 6.0 + n * 1.57), 0, sin(dice * 6.0 + n * 1.57)) * (0.3 + dice * 0.12)
				var wide := Vector3(-way.z, 0, way.x) * 0.7
				_blade(b, [foot, foot + way * 0.7 + wide + Vector3.UP * 0.16, foot + way * 1.1 + Vector3.UP * 0.34, foot + way * 0.7 - wide + Vector3.UP * 0.16], [P.SAGE, STALK[0], STALK[1]][int(dice * 31.0) % 3])
	b.shaded(true)
	for i in 5:
		Props.vegetable_rows(b, area.position.x + 6.0 + i * 8.4, area.end.y - 4.6, 0.0, NAN, 4, 6.4)
	Props.scarecrow(b, area.get_center().x + 0.7, area.get_center().y - 5.0, 160.0)


# Buildings. Fronts face +z and floors are at y = 0.

## A gambrel barn, 14.8 by 22, open at both ends, with a hayloft over its back half.
static func barn(b: PoiBuilder, tint: Color) -> void:
	var wide := 14.8
	var deep := 22.0
	var tall := 4.5
	var half := wide * 0.5
	b.use(Tier.SHELL)
	b.plinth(Rect2(-half - 0.2, -deep * 0.5 - 0.2, wide + 0.4, deep + 0.4), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	Suburb._shell(b, wide, deep, tall, tint, [Parts.gap(0, 4.8, 3.9)], [Parts.gap(0, 3.0, 3.0)],
		[Parts.clear_window(-6, 1.4, 1.0, 1.0), Parts.clear_window(6, 1.4, 1.0, 1.0)], [Parts.clear_window(-6, 1.4, 1.0, 1.0), Parts.clear_window(6, 1.4, 1.0, 1.0)], P.WHITE, P.TIMBER_LIGHT)
	var line: Array[Vector2] = [Vector2(half, 0), Vector2(half - 2.3, 3.5), Vector2(0, 5.4), Vector2(2.3 - half, 3.5), Vector2(-half, 0)]
	b.push(0, tall, 0)
	b.use(Tier.SKYLINE)
	for k in 4:
		var one := line[k]
		var two := line[k + 1]
		var out := (one - two).orthogonal().normalized()
		if out.y < 0.0:
			out = -out
		if k == 0:
			one += (one - two).normalized() * 0.5
		if k == 3:
			two += (two - one).normalized() * 0.5
		var z := deep * 0.5 + 0.6
		var plain := b.clad(Surface.Kind.METAL_ROOF)
		b.hull([Vector3(one.x, one.y, z), Vector3(two.x, two.y, z), Vector3(two.x, two.y, -z), Vector3(one.x, one.y, -z),
			Vector3(one.x + out.x * 0.2, one.y + out.y * 0.2, z), Vector3(two.x + out.x * 0.2, two.y + out.y * 0.2, z), Vector3(two.x + out.x * 0.2, two.y + out.y * 0.2, -z), Vector3(one.x + out.x * 0.2, one.y + out.y * 0.2, -z)] as Array[Vector3], P.STEEL)
		b.clad(plain)
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(one.x, one.y + 0.06, way * (z + 0.04)), Vector3(two.x, two.y + 0.06, way * (z + 0.04)), 0.12, 0.34, P.WHITE)
	b.use(Tier.SHELL)
	for way: float in [-1.0, 1.0]:
		var z := way * (deep * 0.5 - 0.15)
		var plain := b.clad(Parts.wall_kind(tint))
		b.prism(line, z - 0.15, z + 0.15, tint)
		b.clad(plain)
		# The loft door with its white cross, and the beam that lifted the hay.
		b.box(Vector3(0, 1.9, way * (deep * 0.5 + 0.03)), Vector3(2.4, 2.4, 0.08), P.WHITE)
		b.box(Vector3(0, 1.9, way * (deep * 0.5 + 0.06)), Vector3(2.1, 2.1, 0.08), tint.darkened(0.12))
		for lean: float in [-0.785, 0.785]:
			b.box(Vector3(0, 1.9, way * (deep * 0.5 + 0.1)), Vector3(0.16, 2.8, 0.04), P.WHITE, Basis(Vector3.BACK, lean))
		b.bar(Vector3(0, 4.5, way * deep * 0.5), Vector3(0, 4.5, way * (deep * 0.5 + 1.5)), 0.2, 0.26, P.TIMBER_DARK)
	b.pop()
	# Sliding doors, pushed aside.
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 3.9, 1.98, deep * 0.5 + 0.16), Vector3(2.5, 3.9, 0.12), tint.darkened(0.08))
		b.bar(Vector3(side * 2.8, 0.2, deep * 0.5 + 0.25), Vector3(side * 5.0, 3.76, deep * 0.5 + 0.25), 0.05, 0.16, P.WHITE)
	b.shaded(false)
	# The loft, on posts, and the steps up to it.
	b.block(Vector3(0, LOFT - 0.12, -5.4), Vector3(wide - 0.6, 0.24, 10.6), P.TIMBER)
	for x: float in [-3.6, 3.6]:
		for z: float in [-7.4, -0.3]:
			b.block(Vector3(x, LOFT * 0.5 - 0.12, z), Vector3(0.28, LOFT - 0.24, 0.28), P.TIMBER_DARK)
	Parts.flight(b, Vector3(5.9, 0, 5.6), Vector3(5.9, LOFT, -0.1), 1.3, P.TIMBER_LIGHT, P.TIMBER_DARK, 1)
	Parts.rail(b, Vector3(-half + 0.4, LOFT, -0.15), Vector3(5.1, LOFT, -0.15), P.TIMBER_LIGHT, 1.0, 2)
	# Stalls down one side, a stack of bales on the other and more of them above.
	for k in 3:
		b.block(Vector3(-5.3, 0.7, 1.2 + k * 3.2), Vector3(3.8, 1.4, 0.14), P.TIMBER_LIGHT)
	var bales := b.clad(Surface.Kind.CANVAS)
	for spot: Vector3 in [Vector3(-5.8, LOFT, -9.0), Vector3(-5.8, LOFT, -7.4), Vector3(-4.0, LOFT, -9.4), Vector3(-5.8, LOFT + 0.8, -8.6), Vector3(5.6, LOFT, -9.0), Vector3(4.2, LOFT, -9.4), Vector3(5.8, 0, -9.4), Vector3(4.2, 0, -9.6), Vector3(5.4, 0.8, -9.5)]:
		b.block(spot + Vector3(0, 0.4, 0), Vector3(1.5, 0.78, 0.9), STUBBLE.lightened(0.05 * fposmod(spot.x, 2.0)), Basis(Vector3.UP, 0.06 * spot.z))
	b.clad(bales)
	b.shaded(true)
	b.lamp(Vector3(0, 3.4, -5.0), 9.0, 0.6)


## White boards and a steeple: 10 by 18, pews and all.
static func church(b: PoiBuilder, graves := 12) -> void:
	var wide := 10.0
	var deep := 18.0
	var tall := 5.0
	b.use(Tier.SHELL)
	b.plinth(Rect2(-5.2, -9.2, 10.4, 20.4), 0.0, P.STONE_LIGHT, P.STONE, 0.5, 0.45)
	var lights := [Parts.clear_window(-5.6, 1.3, 1.1, 2.6), Parts.clear_window(-1.6, 1.3, 1.1, 2.6), Parts.clear_window(2.4, 1.3, 1.1, 2.6)]
	Suburb._shell(b, wide, deep, tall, P.WHITE, [Parts.doorway(0, 1.8, 2.8, P.RED)], [Parts.doorway(3.2, 1.2, 2.2, P.RED)], lights, lights, P.WHITE, P.CREAM)
	b.push(0, tall, 0, 90)
	Parts.gable(b, deep, wide, 4.4, P.SLATE, P.WHITE)
	b.pop()
	# The tower stands on the front of the roof.
	b.use(Tier.SKYLINE)
	b.block(Vector3(0, 9.6, 6.6), Vector3(3.2, 5.6, 3.2), P.WHITE)
	b.box(Vector3(0, 12.5, 6.6), Vector3(3.7, 0.3, 3.7), P.WHITE)
	for side in 4:
		b.push(0, 11.0, 6.6, side * 90.0)
		b.box(Vector3(0, 0, 1.6), Vector3(1.4, 1.7, 0.1), P.CHARCOAL)
		for k in 5:
			b.box(Vector3(0, -0.64 + k * 0.32, 1.66), Vector3(1.3, 0.06, 0.12), P.WHITE)
		b.face([Vector3(-1.75, 1.65, 1.75), Vector3(1.75, 1.65, 1.75), Vector3(0, 9.0, 0)], Vector3(0, 2, 0), P.SLATE)
		b.pop()
	b.box(Vector3(0, 20.6, 6.6), Vector3(0.12, 1.6, 0.12), P.MUSTARD)
	b.box(Vector3(0, 20.9, 6.6), Vector3(0.8, 0.12, 0.12), P.MUSTARD)
	b.use(Tier.DETAIL)
	b.shaded(false)
	Suburb._floor(b, Rect2(-4.7, -8.7, 9.4, 17.4), P.TIMBER)
	City._tiles(b, Rect2(-0.8, -5.0, 1.6, 13.4), 0.014, P.BRICK_DARK, Surface.Kind.CANVAS)
	b.block(Vector3(0, 0.12, -7.0), Vector3(9.3, 0.24, 3.2), P.TIMBER_DARK)
	b.block(Vector3(-1.9, 0.78, -6.0), Vector3(0.7, 1.1, 0.5), P.TIMBER)
	b.box(Vector3(0, 3.1, -8.6), Vector3(0.16, 2.2, 0.1), P.TIMBER_DARK)
	b.box(Vector3(0, 3.5, -8.6), Vector3(1.3, 0.16, 0.1), P.TIMBER_DARK)
	for k in 5:
		for side: float in [-1.0, 1.0]:
			var z := -3.0 + k * 1.9
			b.block(Vector3(side * 2.75, 0.44, z), Vector3(3.4, 0.08, 0.46), P.TIMBER_LIGHT)
			b.block(Vector3(side * 2.75, 0.56, z + 0.25), Vector3(3.4, 0.9, 0.07), P.TIMBER_LIGHT)
	b.shaded(true)
	b.lamp(Vector3(0, 4.2, 0), 9.0, 0.6)
	b.use(Tier.SHELL)
	b.push(0, -FLOOR, 0)
	for i in graves / 3:
		for k in 3:
			Props.grave(b, -9.0 - k * 2.6, -8.0 + i * 3.2, 90.0 + 8.0 * sin(i * 3.0 + k), NAN, (i + k) % 4 == 0)
	b.pop()


## Where the trucks tipped and the trains filled. A drive runs through the foot of it; the stairs
## at its far end lead over the bins, from where the whole valley lies open.
static func elevator(b: PoiBuilder) -> void:
	var boards := P.CREAM
	b.use(Tier.SHELL)
	b.plinth(Rect2(-6.4, -6.4, 12.8, 12.8), 0.0, P.CONCRETE, P.CONCRETE, 0.5, 0.45)
	City._walls(b, 12.0, 12.0, 5.0, boards, [], [Parts.doorway(-3.4, 1.2, 2.3, P.RED)], [Parts.gap(0, 4.2, 4.2)], [Parts.gap(0, 4.2, 4.2)], P.WHITE)
	b.use(Tier.SKYLINE)
	var plain := b.clad(Parts.wall_kind(boards))
	b.block(Vector3(0, 11.0, 0), Vector3(12.0, 12.0, 12.0), boards)
	b.block(Vector3(0, 21.6, 0), Vector3(5.4, 6.6, 11.0), boards)
	b.clad(plain)
	b.push(0, 17.0, 0, 90)
	Parts.gable(b, 12.0, 12.0, 3.0, P.STEEL, boards, P.WHITE, 0.4)
	b.pop()
	b.push(0, 24.9, 0, 90)
	Parts.gable(b, 11.0, 5.4, 1.7, P.STEEL, boards, P.WHITE, 0.4)
	b.pop()
	for way: float in [-1.0, 1.0]:
		b.letter("MILLBROOK", Vector3(way * 6.06, 14.2, 0), 1.7, P.BRICK_DARK, false, Basis(Vector3.UP, way * PI * 0.5))
		b.letter("GRAIN CO-OP", Vector3(way * 6.06, 12.2, 0), 1.1, P.CHARCOAL, false, Basis(Vector3.UP, way * PI * 0.5))
	# Spouts down to the rails.
	b.use(Tier.SHELL)
	b.pipe(Vector3(-6.0, 13.0, -3.4), Vector3(-14.6, 5.6, -3.4), 0.24, P.STEEL_DARK, 8)
	b.pipe(Vector3(-14.6, 5.7, -3.4), Vector3(-14.6, 4.9, -3.4), 0.28, P.STEEL_DARK, 8)
	# Four concrete bins, the deck over them, and a covered belt from the house.
	var top := 14.4
	b.use(Tier.SKYLINE)
	for x: float in [-3.45, 3.45]:
		for z: float in [9.9, 16.8]:
			b.drum(Vector3(x, -0.5, z), 3.45, top + 0.2, P.CONCRETE, 20)
	b.block(Vector3(0, top - 0.15, 13.35), Vector3(14.2, 0.3, 14.2), P.CONCRETE_DARK)
	b.block(Vector3(0, top + 1.3, 9.0), Vector3(2.6, 2.6, 5.4), P.STEEL)
	b.use(Tier.SHELL)
	for side: float in [-1.0, 1.0]:
		Parts.rail(b, Vector3(side * 7.0, top, 6.4), Vector3(side * 7.0, top, 20.4), P.MUSTARD, 1.1, 2)
	Parts.rail(b, Vector3(-7.0, top, 20.4), Vector3(-0.4, top, 20.4), P.MUSTARD, 1.1, 2)
	Parts.rail(b, Vector3(3.0, top, 20.4), Vector3(7.0, top, 20.4), P.MUSTARD, 1.1, 2)
	b.push(3.4, 0, 20.5)
	Parts.stair_tower(b, 6, top, -FLOOR, P.STEEL, P.STEEL_DARK)
	b.pop()
	b.beacon(Vector3(0, 27.2, 0))
	# Inside: the pit under its grating, the leg that lifted the grain, and the scale.
	b.shaded(false)
	b.box(Vector3(0, 0.02, 0), Vector3(3.6, 0.04, 3.4), P.STEEL_DARK)
	for k in 9:
		b.box(Vector3(-1.6 + k * 0.4, 0.05, 0), Vector3(0.08, 0.04, 3.4), P.STEEL)
	b.block(Vector3(-3.6, 2.45, -4.6), Vector3(1.2, 4.9, 1.0), P.STEEL_DARK)
	b.block(Vector3(-4.2, 0.55, 4.2), Vector3(1.6, 1.1, 0.9), P.TIMBER_LIGHT)
	b.shaded(true)
	b.lamp(Vector3(0, 4.4, 0), 8.0, 0.6)


## The railway's little station, its platform along the siding.
static func depot(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	b.plinth(Rect2(-8.0, -3.6, 16.0, 11.4), 0.0, P.TIMBER_LIGHT, P.STONE, 0.5, 0.45)
	Suburb._shell(b, 13.0, 6.4, 3.3, P.MUSTARD, [Parts.doorway(-3.0, 1.4, 2.4, P.GREEN), Parts.clear_window(1.0, 0.9, 1.8, 1.5), Parts.clear_window(4.2, 0.9, 1.4, 1.5)],
		[Parts.doorway(3.6, 1.2, 2.3, P.GREEN), Parts.clear_window(-3.0, 1.0, 1.6, 1.4)], [], [Parts.clear_window(0, 1.0, 1.4, 1.4)], P.GREEN)
	Suburb._lid(b, 13.0, 6.4, 3.3)
	b.push(0, 3.3, 0)
	Parts.gable(b, 13.0, 6.4, 2.0, P.BRICK_DARK, P.MUSTARD, P.GREEN, 1.4)
	b.pop()
	for x: float in [-5.4, 0.0, 5.4]:
		b.block(Vector3(x, 1.25, 4.4), Vector3(0.18, 2.5, 0.18), P.GREEN)
	b.box(Vector3(0, 2.75, 3.3), Vector3(4.4, 0.66, 0.1), P.WHITE)
	b.letter("MILLBROOK", Vector3(0, 2.75, 3.36), 0.42, P.CHARCOAL)
	b.use(Tier.DETAIL)
	Parts.bench(b, 3.0, 3.8, 0.0, 0.0)
	b.shaded(false)
	Suburb._floor(b, Rect2(-6.2, -2.9, 12.4, 5.8))
	City._inner(b, Vector2(-0.6, -2.9), Vector2(-0.6, 2.9), 0.0, 3.1, WALLS, [[2.0, 1.4]], P.GREEN)
	Parts.counter(b, -4.2, -1.4, 2.6, 0.0, P.GREEN)
	b.shaded(true)
	b.lamp(Vector3(-3, 2.9, 0.8), 6.0, 0.6)
	b.use(Tier.SHELL)
