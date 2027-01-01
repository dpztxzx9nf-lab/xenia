class_name PoiKitGhost
extends RefCounted
## Silver Gulch, the town that was left when the silver ran out. Boom towns were built in one
## summer along one street wide enough to turn a team of oxen in. Every shop wore a false front to
## look like more than a shed, the walks were boards because the street was mud, and whoever had
## the money built of brick. The church faces the saloon down the length of it.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Parts := preload("res://scripts/world_gen/poi/poi_parts.gd")
const City := preload("res://scripts/world_gen/poi/poi_kit_city.gd")
const Suburb := preload("res://scripts/world_gen/poi/poi_kit_suburb.gd")
const Farm := preload("res://scripts/world_gen/poi/poi_kit_farm.gd")
const Props := preload("res://scripts/world_gen/poi/poi_props.gd")
const Chapel := preload("res://scripts/settlements/chapel_place.gd")

const FLOOR := 0.16
const WALK := 2.6  # How far the boards reach out over the street.
const UP := 3.9  # The upper floor of the saloon and the hotel.

## What the sun leaves of paint and of bare wood.
const BONE := Color("c9bda1")
const DRIFT := Color("a58a6b")
const FADED_RED := Color("b0705a")
const FADED_GREEN := Color("93a07f")
const FADED_BLUE := Color("8fa3a6")
const FADED_GOLD := Color("cfa75f")
const CHAR := Color("37302c")
const DIRT := Color("b58259")

enum Inside { ASSAY, GOODS, BARBER, WIRE, SMITHY, COFFINS, BANK, JAIL, PRESS }
## The shops of one storey: [x, z, yaw, wide, deep, walls, trim, title, inside].
const SHOPS: Array[Array] = [
	[-76.0, -17.0, 0.0, 10.0, 12.0, FADED_GREEN, BONE, "ASSAYER", Inside.ASSAY],
	[-60.5, -19.0, 0.0, 14.0, 16.0, FADED_GOLD, BONE, "GENERAL STORE", Inside.GOODS],
	[5.0, -17.0, 0.0, 11.0, 12.0, FADED_BLUE, BONE, "BARBER", Inside.BARBER],
	[46.0, -17.0, 0.0, 10.0, 12.0, DRIFT, BONE, "TELEGRAPH", Inside.WIRE],
	[-78.0, 17.5, 180.0, 13.0, 13.0, DRIFT, P.TIMBER_DARK, "BLACKSMITH", Inside.SMITHY],
	[-60.0, 17.0, 180.0, 10.0, 12.0, BONE, P.CHARCOAL, "UNDERTAKER", Inside.COFFINS],
	[-42.0, 18.0, 180.0, 13.0, 14.0, P.BRICK_DARK, BONE, "BANK", Inside.BANK],
	[-23.5, 18.0, 180.0, 14.0, 14.0, P.ADOBE, P.TIMBER_DARK, "SHERIFF", Inside.JAIL],
	[27.0, 19.0, 180.0, 14.0, 16.0, FADED_RED, BONE, "DRY GOODS", Inside.GOODS],
	[43.5, 17.0, 180.0, 10.0, 12.0, FADED_GREEN, BONE, "GULCH NEWS", Inside.PRESS],
]
## And those of two: [x, z, yaw, wide, walls, trim, title]. All are 16 deep.
const HALLS: Array[Array] = [
	[-39.0, -19.0, 0.0, 20.0, FADED_RED, BONE, "GOLDEN SPUR"],
	[26.0, -19.0, 0.0, 18.0, BONE, P.TIMBER_DARK, "HOTEL"],
]
const RUIN := Vector3(-14.5, -17.0, 0)
const LIVERY := Vector3(-104, -30, 0)
const CHURCH := Vector3(104, 0, -90)
## x, z and yaw of the cabins on the lane behind the shops, half of them adobe.
const CABINS: Array[Vector3] = [Vector3(-66, 72, 180), Vector3(-44, 72, 180), Vector3(-22, 72, 180), Vector3(18, 72, 180), Vector3(40, 72, 180), Vector3(62, 72, 180)]
const LANE := 60.0
const DIGGINGS := Vector2(62, -96)
const HILL := Vector2(112, 44)  # Where they are buried.


static func silver_gulch(b: PoiBuilder) -> void:
	_ground(b)
	for i in SHOPS.size():
		var row := SHOPS[i]
		b.group(StringName("Shop%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		_shop(b, row)
		b.pop()
	for i in HALLS.size():
		var row := HALLS[i]
		b.group(StringName("Hall%d" % (i + 1)))
		b.push(row[0], FLOOR, row[1], row[2])
		_hall(b, row, i == 0)
		b.pop()
	b.group(&"Ruin")
	b.push(RUIN.x, FLOOR, RUIN.y, RUIN.z)
	_ruin(b)
	b.pop()
	b.group(&"Livery")
	b.push(LIVERY.x, FLOOR, LIVERY.y, LIVERY.z)
	Farm.barn(b, P.TIMBER)
	b.use(Tier.SHELL)
	b.letter("LIVERY", Vector3(0, 4.35, 11.12), 0.7, BONE)
	b.pop()
	b.group(&"Church")
	b.push(CHURCH.x, FLOOR, CHURCH.y, CHURCH.z)
	Farm.church(b, 0, true)
	Chapel.furnish(b)
	b.pop()
	for i in CABINS.size():
		b.group(StringName("Cabin%d" % (i + 1)))
		b.push(CABINS[i].x, FLOOR, CABINS[i].y, CABINS[i].z)
		_cabin(b, i)
		b.pop()
	b.group(&"Diggings")
	_diggings(b)
	b.group(&"Hill")
	_hill(b)


# Between them

static func _ground(b: PoiBuilder) -> void:
	b.group(&"Ground")
	var plain := b.clad(Surface.Kind.EARTH)  # Or its brown would be taken for boards.
	b.path([Vector2(-164, 0), Vector2(92, 0)], 16.4, DIRT, 0.1)
	b.path([Vector2(4, 8), Vector2(2, 30), Vector2(0, 60)], 5.0, DIRT, 0.055)
	b.path([Vector2(-80, LANE), Vector2(76, LANE)], 5.0, DIRT, 0.05)
	b.path([Vector2(60, -8), Vector2(63, -40), Vector2(62, -80)], 5.0, DIRT, 0.055)
	b.path([Vector2(-104, -8), Vector2(-104, -18)], 6.0, DIRT, 0.05)
	b.path([Vector2(88, 6), Vector2(98, 24), Vector2(104, 34)], 3.0, DIRT, 0.055)
	b.clad(plain)
	b.use(Tier.SHELL)
	# The well and the tank stand where the street is widest, and everybody met.
	_well(b, 0.0, 15.5)
	Props.timber_water_tower(b, 10.5, 19.0, 0.0, NAN, 5.5)
	Props.water_trough(b, 9.6, 10.6, 90.0)
	Props.wagon(b, -7.0, 14.0, 74.0)
	Props.wagon(b, 60.0, 4.0, 200.0, NAN, false)
	Props.wagon(b, -118.0, -10.0, 32.0, NAN, false)
	for row: Array in [[-66.0, -7.4], [-46.0, -7.4], [19.0, -7.4], [33.0, -7.4]]:
		Props.hitching_rail(b, row[0], row[1])
	for x: float in [-42.0, -56.0, 24.0]:
		Props.hitching_rail(b, x, 7.4)
	Props.water_trough(b, -36.0, -7.5, 90.0)
	for spot: Vector2 in [Vector2(-68.4, -12.2), Vector2(-50.6, -12.4), Vector2(12.2, -12.4), Vector2(-68.4, 12.4), Vector2(-33.4, 12.4), Vector2(36.6, 12.4)]:
		Props.rain_barrel(b, spot.x, spot.y)
	# The corral beside the livery, one side of it down.
	Props.cattle_fence(b, Vector2(-154, -44), Vector2(-116, -44), NAN, DRIFT)
	Props.cattle_fence(b, Vector2(-154, -44), Vector2(-154, -16), NAN, DRIFT)
	Props.cattle_fence(b, Vector2(-154, -16), Vector2(-134, -16), NAN, DRIFT)
	Props.water_trough(b, -146.0, -30.0)
	Props.wind_pump(b, -130.0, 30.0, 40.0, NAN, 9.0)
	for spot: Vector3 in [Vector3(-140, 14, 1.1), Vector3(-96, 44, 0.9), Vector3(82, 58, 1.2), Vector3(-28, -58, 1.0), Vector3(20, -66, 1.15), Vector3(-74, -62, 0.95), Vector3(130, -30, 1.2), Vector3(-120, 74, 1.1), Vector3(6, 104, 1.0), Vector3(-62, 108, 1.2), Vector3(92, -56, 0.9)]:
		b.grown(&"cactus", int(absf(spot.x)) % 3, Vector3(spot.x, b.ground(spot.x, spot.y), spot.y), spot.x, spot.z)
	for i in 34:
		var x := -150.0 + fposmod(i * 61.8, 300.0)
		var z := (26.0 + fposmod(i * 37.0, 88.0)) * (1.0 if i % 2 else -1.0)
		if not _built(x, z):
			b.grown(&"sage", i % 2, Vector3(x, b.ground(x, z), z), i * 1.7, 0.8 + 0.4 * fposmod(i * 0.37, 1.0))
	# Tumbleweeds, where the wind left them.
	for spot: Vector2 in [Vector2(-52, -7.0), Vector2(-20, 3.0), Vector2(16, 7.2), Vector2(52, -7.2), Vector2(-88, 5.0), Vector2(74, -5.0)]:
		_tumbleweed(b, spot)


static func _built(x: float, z: float) -> bool:
	for cabin in CABINS:
		if absf(x - cabin.x) < 9.0 and absf(z - cabin.y) < 14.0:
			return true
	return absf(z) < 32.0 or absf(z - LANE) < 4.0 or absf(x - DIGGINGS.x) < 26.0 and z < 0.0 or absf(x - HILL.x) < 22.0 and z > 0.0 or absf(x) < 6.0 and z > 0.0 or absf(x - LIVERY.x) < 14.0 and z < 0.0


static func _tumbleweed(b: PoiBuilder, spot: Vector2) -> void:
	var was := b.use(Tier.DETAIL)
	var y := b.ground(spot.x, spot.y) + 0.1
	for k in 9:
		var turn := Basis(Vector3(sin(k * 2.1), cos(k * 1.3), sin(k * 0.7)).normalized(), k * 0.7)
		for n in 7:
			var a := TAU * n / 7.0
			var c := TAU * (n + 1) / 7.0
			var mid := Vector3(spot.x, y + 0.42, spot.y)
			b.bar(mid + turn * Vector3(cos(a), sin(a), 0) * 0.42, mid + turn * Vector3(cos(c), sin(c), 0) * 0.42, 0.025, 0.025, P.TIMBER_LIGHT)
	b.use(was)


static func _well(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, b.ground(x, z), z)
	for k in 12:
		var a := TAU * k / 12.0
		b.box(Vector3(cos(a) * 1.05, 0.32, sin(a) * 1.05), Vector3(0.34, 1.0, 0.58), [P.STONE, P.STONE_LIGHT][k % 2], Basis(Vector3.UP, -a))
	b.solid_box(Vector3(0, 0.3, 0), Vector3(2.2, 1.04, 2.2))
	b.pipe(Vector3(0, 0.3, 0), Vector3(0, 0.34, 0), 0.9, CHAR, 12)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 1.25, 1.2, 0), Vector3(0.16, 2.6, 0.16), P.TIMBER_DARK)
	b.pipe(Vector3(-1.25, 1.75, 0), Vector3(1.25, 1.75, 0), 0.1, P.TIMBER, 8)
	b.bar(Vector3(0.2, 1.7, 0), Vector3(0.2, 1.1, 0), 0.03, 0.03, BONE)
	b.drum(Vector3(0.2, 0.84, 0), 0.17, 0.3, P.TIMBER_LIGHT, 10, false)
	b.tap(Vector3(0.1, 0.85, 0), 0.6)
	b.push(0, 2.4, 0)
	Parts.gable(b, 2.9, 2.0, 0.7, P.SHAKE, DRIFT, DRIFT, 0.2)
	b.pop()
	b.pop()


# The buildings. Fronts face +z and floors are at y = 0.

## The board wall that made a shed look like a bank: it stands on the front wall and hides the roof.
static func _false_front(b: PoiBuilder, wide: float, z: float, y: float, tall: float, tint: Color, trim: Color, title: String) -> void:
	b.use(Tier.SKYLINE)
	var plain := b.clad(_boards(tint))
	b.block(Vector3(0, y + tall * 0.5, z - 0.15), Vector3(wide, tall, 0.3), tint)
	b.block(Vector3(0, y + tall + 0.35, z - 0.15), Vector3(wide * 0.56, 0.7, 0.3), tint)
	b.clad(plain)
	b.use(Tier.SHELL)
	b.box(Vector3(0, y + tall + 0.78, z - 0.08), Vector3(wide * 0.56 + 0.3, 0.18, 0.56), trim)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * wide * 0.39, y + tall + 0.08, z - 0.08), Vector3(wide * 0.22 + 0.24, 0.18, 0.56), trim)
		b.box(Vector3(side * (wide * 0.5 - 0.1), y + tall * 0.5, z + 0.03), Vector3(0.22, tall, 0.08), trim)
		# What holds it up from behind.
		b.bar(Vector3(side * wide * 0.4, y + tall, z - 0.3), Vector3(side * wide * 0.4, y + 0.3, z - 2.2), 0.12, 0.12, P.TIMBER_DARK)
	var high := minf(0.94, (wide - 1.6) / (title.length() * 0.92))
	b.letter(title, Vector3(0, y + tall * 0.62, z + 0.07), high, P.CHARCOAL if tint.get_luminance() > 0.4 else BONE)


static func _boards(tint: Color) -> int:
	return Parts.wall_kind(tint) if tint in [P.BRICK_DARK, P.ADOBE] else Surface.Kind.SIDING


static func _shop(b: PoiBuilder, row: Array) -> void:
	var wide: float = row[3]
	var deep: float = row[4]
	var tint: Color = row[5]
	var trim: Color = row[6]
	var what: Inside = row[8]
	var tall := 3.5
	var half := wide * 0.5
	var back := -deep * 0.5
	b.use(Tier.SHELL)
	b.plinth(Rect2(-half - 0.2, back - 0.2, wide + 0.4, deep + 0.4 + WALK), 0.0, P.TIMBER_LIGHT, P.TIMBER_DARK, 0.5, 0.45)
	_step(b, wide, deep * 0.5 + 0.2 + WALK)
	var pane := half - 2.1
	var front: Array = [Parts.doorway(0, 1.4, 2.4, P.TIMBER_DARK), Parts.clear_window(-1.3 - pane * 0.5, 0.8, pane, 1.7), Parts.clear_window(1.3 + pane * 0.5, 0.8, pane, 1.7)]
	var rear: Array = [Parts.doorway(2.0 - half, 1.2, 2.2, P.TIMBER_DARK)]
	var side: Array = [Parts.clear_window(1.0, 1.2, 1.4, 1.3)]
	match what:
		Inside.SMITHY: front = [Parts.gap(-3.0, 4.6, 3.0), Parts.gap(3.0, 4.6, 3.0)]
		Inside.JAIL: rear = [Parts.clear_window(4.6, 2.1, 0.9, 0.6), Parts.clear_window(0.7, 2.1, 0.9, 0.6), Parts.doorway(2.0 - half, 1.2, 2.2, P.TIMBER_DARK)]
		Inside.BANK:
			side = []
			rear = []
	Suburb._shell(b, wide, deep, tall, tint, front, rear, side, side, trim, BONE, _boards(tint))
	Suburb._lid(b, wide, deep, tall)
	b.push(0, tall, 0, 90)
	Parts.gable(b, deep - 0.6, wide, 1.9, [P.RUST, P.SHAKE][absi(int(row[0])) % 2], tint, trim, 0.3, true, _boards(tint))
	b.pop()
	_false_front(b, wide, deep * 0.5, tall, 2.3, tint, trim, row[7])
	Parts.porch(b, 0, deep * 0.5, wide - 0.2, WALK - 0.2, 2.75, P.SHAKE, trim if trim != P.CHARCOAL else P.TIMBER_DARK)
	b.use(Tier.SHELL)
	b.shaded(false)
	var room := Rect2(-half + 0.3, back + 0.3, wide - 0.6, deep - 0.6)
	if what == Inside.SMITHY:
		City._tiles(b, room, 0.0, DIRT.darkened(0.25))
	else:
		Suburb._floor(b, room, P.TIMBER)
	var beams := roundi(deep / 2.6)
	for k in beams:
		b.box(Vector3(0, tall - 0.21, back + deep * (k + 0.5) / beams), Vector3(wide - 0.6, 0.2, 0.16), P.TIMBER_DARK)
	match what:
		Inside.ASSAY:
			City._inner(b, Vector2(-half + 0.3, -1.4), Vector2(half - 0.3, -1.4), 0.0, tall - 0.12, BONE, [[wide - 2.6, 1.4]], P.TIMBER_DARK)
			Parts.counter(b, -1.8, 1.0, 3.6, 0.0, P.TIMBER)
			# The scales everything here hung on.
			b.box(Vector3(-1.8, 1.3, 1.0), Vector3(0.05, 0.46, 0.05), P.MUSTARD)
			b.box(Vector3(-1.8, 1.52, 1.0), Vector3(0.6, 0.03, 0.03), P.MUSTARD)
			for way: float in [-0.29, 0.29]:
				b.box(Vector3(-1.8 + way, 1.36, 1.0), Vector3(0.02, 0.3, 0.02), P.MUSTARD)
				b.pipe(Vector3(-1.8 + way, 1.19, 1.0), Vector3(-1.8 + way, 1.21, 1.0), 0.1, P.MUSTARD, 10)
		Inside.GOODS:
			City._inner(b, Vector2(-half + 0.3, -3.6), Vector2(half - 0.3, -3.6), 0.0, tall - 0.12, BONE, [[wide * 0.72, 1.6]], P.TIMBER_DARK)
			Parts.counter(b, -3.2, -1.6, 4.0, 0.0, P.TIMBER)
			Parts.shelves(b, half - 0.7, 3.6, 4.4, -90)
			Parts.shelves(b, -half + 0.7, 3.6, 4.4, 90)
			Parts.shelves(b, 3.0, 1.6, 3.0, 0.0)
		Inside.BARBER:
			City._inner(b, Vector2(-half + 0.3, -1.2), Vector2(half - 0.3, -1.2), 0.0, tall - 0.12, BONE, [[wide - 2.6, 1.4]], P.TIMBER_DARK)
			for x: float in [-3.4, -1.2]:
				b.block(Vector3(x, 0.3, 1.2), Vector3(0.24, 0.6, 0.24), P.STEEL_DARK)
				b.block(Vector3(x, 0.64, 1.2), Vector3(0.66, 0.16, 0.66), P.BRICK_DARK)
				b.block(Vector3(x, 1.1, 1.52), Vector3(0.62, 0.9, 0.14), P.BRICK_DARK, Basis(Vector3.RIGHT, 0.2))
				b.box(Vector3(x, 1.75, -1.07), Vector3(0.9, 1.1, 0.05), P.PANE_LIGHT)
				b.box(Vector3(x, 1.02, -0.92), Vector3(1.2, 0.06, 0.34), P.TIMBER_DARK)
			Suburb._bath(b, -3.6, -3.4, 0.0)
			Suburb._bath(b, -1.6, -3.4, 0.0)
		Inside.WIRE:
			City._inner(b, Vector2(-half + 0.3, -1.4), Vector2(half - 0.3, -1.4), 0.0, tall - 0.12, BONE, [[wide - 2.6, 1.4]], P.TIMBER_DARK)
			Parts.counter(b, -1.8, 1.2, 3.6, 0.0, P.TIMBER)
			b.box(Vector3(-2.4, 1.12, 1.1), Vector3(0.36, 0.08, 0.2), P.TIMBER_DARK)
			b.box(Vector3(-2.4, 1.2, 1.1), Vector3(0.22, 0.05, 0.05), P.MUSTARD)
			for k in 3:
				b.box(Vector3(-3.6 + k * 1.5, 1.9, -1.26), Vector3(1.2, 1.1, 0.05), P.TIMBER)
				for n in 6:
					b.box(Vector3(-4.0 + k * 1.5 + (n % 3) * 0.4, 1.7 + (n / 3) * 0.45, -1.22), Vector3(0.24, 0.32, 0.03), BONE)
		Inside.SMITHY:
			# The forge under its hood, the anvil and the bellows.
			b.block(Vector3(-3.6, 0.45, -4.9), Vector3(2.4, 0.9, 1.7), P.BRICK_DARK)
			b.box(Vector3(-3.6, 0.93, -4.9), Vector3(1.6, 0.08, 1.0), CHAR)
			b.hull(PoiBuilder.corners_of(Rect2(-4.8, -5.8, 2.4, 1.8), 2.1, Rect2(-3.95, -5.6, 0.7, 0.7), 3.4), P.STEEL_DARK)
			b.pipe(Vector3(-3.6, 3.3, -5.25), Vector3(-3.6, 7.0, -5.25), 0.3, P.BRICK_DARK, 10)
			b.block(Vector3(-0.8, 0.3, -2.6), Vector3(0.6, 0.6, 0.6), P.TIMBER_DARK)
			b.block(Vector3(-0.8, 0.76, -2.6), Vector3(0.8, 0.2, 0.26), P.STEEL_DARK)
			b.box(Vector3(-0.28, 0.78, -2.6), Vector3(0.34, 0.12, 0.16), P.STEEL_DARK)
			b.block(Vector3(5.6, 0.46, -1.0), Vector3(1.0, 0.92, 4.4), P.TIMBER)
			for k: int in [0, 1, 5, 6]:  # The others would hang in front of the window.
				b.pipe(Vector3(6.1, 1.7 + 0.35 * (k % 2), -2.8 + k * 0.6), Vector3(6.21, 1.7 + 0.35 * (k % 2), -2.8 + k * 0.6), 0.14, P.STEEL_DARK, 10)
		Inside.COFFINS:
			City._inner(b, Vector2(-half + 0.3, -1.4), Vector2(half - 0.3, -1.4), 0.0, tall - 0.12, BONE, [[wide - 2.6, 1.4]], P.TIMBER_DARK)
			for k in 3:
				_coffin(b, Vector3(-3.7 + k * 1.25, 1.05, -0.95), Basis(Vector3.RIGHT, 0.1))
			for x: float in [-2.9, -1.5]:
				b.block(Vector3(x, 0.3, 2.6), Vector3(0.12, 0.6, 0.7), P.TIMBER_DARK)
			_coffin(b, Vector3(-2.2, 0.78, 2.6), Basis(Vector3.BACK, PI * 0.5) * Basis(Vector3.UP, PI * 0.5))
		Inside.BANK:
			# Tellers behind bars, and the strongroom with its door standing open.
			Parts.counter(b, -2.0, 0.4, 8.2, 0.0, P.TIMBER)
			City._bars(b, -6.1, 2.1, 0.4, 2.7)
			City._inner(b, Vector2(-half + 0.3, -2.8), Vector2(half - 0.3, -2.8), 0.0, tall - 0.12, P.STONE_LIGHT, [[4.4, 1.6]], P.STEEL_DARK)
			b.push(-1.05, 0, -2.6, -100)
			b.block(Vector3(0.78, 1.25, 0), Vector3(1.5, 2.44, 0.24), P.STEEL)
			b.pipe(Vector3(0.78, 1.25, 0.1), Vector3(0.78, 1.25, 0.24), 0.36, P.STEEL_DARK, 14)
			for k in 3:
				b.box(Vector3(0.78, 1.25, 0.26), Vector3(0.86, 0.06, 0.05), P.MUSTARD, Basis(Vector3.BACK, k * PI / 3.0))
			b.pop()
		Inside.JAIL:
			# Two cells along the back wall. One of them was left in a hurry.
			for from: float in [-6.6, -2.6]:
				City._bars(b, from, from + (2.6 if from < -3.0 else 3.8), -1.8, 3.2)
			b.push(-2.65, 0, -4.2, 90)
			City._bars(b, -2.4, 2.4, 0.0, 3.2)
			b.pop()
			b.push(1.25, 0, -4.2, 90)
			City._bars(b, -2.4, 2.4, 0.0, 3.2)
			b.pop()
			for x: float in [-5.9, -1.9]:
				b.block(Vector3(x, 0.23, -5.4), Vector3(0.8, 0.46, 2.0), P.TIMBER_DARK)
				b.box(Vector3(x, 0.51, -5.4), Vector3(0.72, 0.1, 1.9), BONE)
			b.block(Vector3(3.6, 0.4, 0.6), Vector3(1.9, 0.8, 0.9), P.TIMBER)
			for k in 3:
				b.box(Vector3(-5.2 + k * 0.8, 1.7, -1.6 + 8.27), Vector3(0.5, 0.66, 0.03), BONE)
		Inside.PRESS:
			City._inner(b, Vector2(-half + 0.3, -1.4), Vector2(half - 0.3, -1.4), 0.0, tall - 0.12, BONE, [[wide - 2.6, 1.4]], P.TIMBER_DARK)
			b.block(Vector3(-2.4, 0.5, 1.6), Vector3(1.3, 1.0, 1.9), P.STEEL_DARK)
			for way: float in [-0.7, 0.7]:
				b.block(Vector3(-2.4 + way, 1.1, 1.6), Vector3(0.16, 2.2, 0.3), P.STEEL_DARK)
			b.block(Vector3(-2.4, 2.1, 1.6), Vector3(1.56, 0.26, 0.4), P.STEEL_DARK)
			b.pipe(Vector3(-2.4, 1.3, 1.6), Vector3(-2.4, 2.1, 1.6), 0.09, P.STEEL, 8)
			b.bar(Vector3(-2.4, 1.6, 1.6), Vector3(-1.5, 1.7, 2.2), 0.05, 0.05, P.TIMBER_LIGHT)
			b.box(Vector3(-2.4, 1.04, 1.6), Vector3(0.9, 0.05, 1.2), BONE)
	b.shaded(true)
	b.lamp(Vector3(0, 2.9, 1.6), 8.0, 0.55)


static func _coffin(b: PoiBuilder, mid: Vector3, turn: Basis) -> void:
	var line: Array[Vector2] = [Vector2(-0.2, -1.0), Vector2(0.2, -1.0), Vector2(0.38, 0.45), Vector2(0.22, 1.0), Vector2(-0.22, 1.0), Vector2(-0.38, 0.45)]
	var fore: Array[Vector3] = []
	for spot in line:
		fore.append(mid + turn * Vector3(spot.x, spot.y, 0.17))
	for k in line.size():
		var next := (k + 1) % line.size()
		b.face([fore[k], fore[next], fore[next] - turn.z * 0.34, fore[k] - turn.z * 0.34], mid, P.TIMBER)
	for way: float in [0.0, -0.34]:
		var off := turn.z * way
		b.face([fore[0] + off, fore[1] + off, fore[2] + off, fore[5] + off], mid, P.TIMBER_LIGHT)
		b.face([fore[5] + off, fore[2] + off, fore[3] + off, fore[4] + off], mid, P.TIMBER_LIGHT)
	b.box(mid + turn * Vector3(0, 0.4, 0.18), Vector3(0.05, 0.6, 0.02), BONE, turn)
	b.box(mid + turn * Vector3(0, 0.5, 0.18), Vector3(0.3, 0.05, 0.02), BONE, turn)
	b.solid_box(mid, Vector3(0.7, 2.0, 0.34), turn)


## A plank along the front of the boards wherever the street lies too low to walk up from it.
static func _step(b: PoiBuilder, wide: float, z: float) -> void:
	var count := ceili(wide * 0.5)
	var each := wide / count
	var from := 0
	while from < count:
		var low := b.ground(-wide * 0.5 + (from + 0.5) * each, z + 0.6)
		var to := from + 1  # In one piece as far as the street is level, for nobody to catch on a seam.
		while to < count and absf(b.ground(-wide * 0.5 + (to + 0.5) * each, z + 0.6) - low) < 0.04:
			to += 1
		if low < -0.26:
			var x := -wide * 0.5 + (from + to) * 0.5 * each
			b.block(Vector3(x, low * 0.5 - 0.06, z + 0.3), Vector3((to - from) * each, 0.12, 0.72), P.TIMBER)
			b.block(Vector3(x, low * 0.75 - 0.1, z + 0.5), Vector3((to - from) * each - 0.2, absf(low) * 0.5, 0.1), P.TIMBER_DARK)
		from = to


## The saloon and the hotel: 16 deep, stairs along the right wall and a balcony over the street.
static func _hall(b: PoiBuilder, row: Array, saloon: bool) -> void:
	var wide: float = row[3]
	var tint: Color = row[4]
	var trim: Color = row[5]
	var half := wide * 0.5
	var top := 3.2
	b.use(Tier.SHELL)
	b.plinth(Rect2(-half - 0.2, -8.2, wide + 0.4, 16.4 + WALK), 0.0, P.TIMBER_LIGHT, P.TIMBER_DARK, 0.5, 0.45)
	_step(b, wide, 8.2 + WALK)
	var made := _boards(tint)
	Suburb._shell(b, wide, 16.0, UP, tint, [Parts.doorway(0, 1.7, 2.5, P.TIMBER_DARK), Parts.clear_window(-half * 0.55, 0.8, 3.6, 1.8), Parts.clear_window(half * 0.55, 0.8, 3.6, 1.8)],
		[Parts.doorway(-half + 2.4, 1.2, 2.2, P.TIMBER_DARK), Parts.clear_window(2.0, 1.2, 1.4, 1.3)], [], [Parts.clear_window(3.0, 1.1, 1.6, 1.5), Parts.clear_window(-3.0, 1.1, 1.6, 1.5)], trim, BONE, made)
	b.push(0, UP, 0)
	Suburb._shell(b, wide, 16.0, top, tint, [Parts.doorway(0, 1.4, 2.3, P.TIMBER_DARK), Parts.clear_window(-half * 0.6, 0.8, 1.4, 1.5), Parts.clear_window(half * 0.6, 0.8, 1.4, 1.5)],
		[Parts.clear_window(half * 0.5, 0.8, 1.3, 1.4), Parts.clear_window(-half * 0.5, 0.8, 1.3, 1.4)], [Parts.clear_window(4.6, 0.8, 1.3, 1.4)], [Parts.clear_window(4.6, 0.8, 1.3, 1.4), Parts.clear_window(-4.0, 0.8, 1.3, 1.4)], trim, BONE, made)
	Suburb._lid(b, wide, 16.0, top)
	b.push(0, top, 0, 90)
	Parts.gable(b, 15.4, wide, 2.3, P.SHAKE, tint, trim, 0.3, true, made)
	b.pop()
	_false_front(b, wide, 8.0, top, 2.6, tint, trim, row[6])
	# The balcony, and its own roof.
	b.use(Tier.SHELL)
	b.block(Vector3(0, -0.12, 8.0 + WALK * 0.5), Vector3(wide - 0.2, 0.24, WALK), P.TIMBER_LIGHT)
	Parts.porch(b, 0, 8.0, wide - 0.2, WALK, 2.45, P.SHAKE, trim)
	b.box(Vector3(0, -0.12, 8.0 + WALK + 0.03), Vector3(wide, 0.34, 0.08), trim)
	Parts.rail(b, Vector3(-half + 0.2, 0, 7.9 + WALK), Vector3(half - 0.2, 0, 7.9 + WALK), trim, 1.0, 3)
	for side: float in [-1.0, 1.0]:
		Parts.rail(b, Vector3(side * (half - 0.2), 0, 8.0), Vector3(side * (half - 0.2), 0, 7.9 + WALK), trim, 1.0, 3)
	b.pop()
	for k in 4:
		b.block(Vector3(lerpf(-half + 0.3, half - 0.3, k / 3.0), UP * 0.5 - 0.12, 7.75 + WALK), Vector3(0.22, UP - 0.24, 0.22), trim)
	b.shaded(false)
	var right := half - 0.3
	var hole := Rect2(right - 1.5, -2.6, 1.5, 4.4)
	var all := Rect2(-right, -7.7, right * 2.0, 15.4)
	City._deck(b, all, hole, UP, BONE, 0.24)
	Suburb._floor(b, all, P.TIMBER)
	for part: Rect2 in [Rect2(-right, -7.7, right * 2.0 - 1.5, 15.4), Rect2(right - 1.5, -7.7, 1.5, 5.1), Rect2(right - 1.5, 1.8, 1.5, 5.9)]:
		Suburb._floor(b, part, P.TIMBER, UP)
	Parts.flight(b, Vector3(right - 0.75, 0, 3.2), Vector3(right - 0.75, UP, -2.6), 1.3, P.TIMBER, P.TIMBER_DARK, 2)
	Parts.rail(b, Vector3(right - 1.54, UP, -2.5), Vector3(right - 1.54, UP, 1.8), P.TIMBER_DARK, 0.95, 3)
	Parts.rail(b, Vector3(right - 1.5, UP, 1.84), Vector3(right, UP, 1.84), P.TIMBER_DARK, 0.95, 3)
	# Upstairs: one room on the street, which owns the balcony, and two at the back off a passage.
	var pass_x := right - 3.4
	for z: float in [-6.8, -4.2, -1.4, 1.2, 4.4, 6.6]:
		b.box(Vector3(-0.8, UP - 0.34, z), Vector3(right * 2.0 - 1.6, 0.22, 0.2), P.TIMBER_DARK)
		b.box(Vector3(0, UP + top - 0.21, z), Vector3(right * 2.0, 0.18, 0.16), P.TIMBER_DARK)
	for x: float in [-2.6, 2.6]:
		b.block(Vector3(x, UP * 0.5 - 0.12, 1.2), Vector3(0.28, UP - 0.24, 0.28), P.TIMBER_DARK)
	City._inner(b, Vector2(-right, 2.4), Vector2(right, 2.4), UP, top - 0.12, BONE, [[right * 2.0 - 2.5, 1.2]], P.TIMBER_DARK)
	City._inner(b, Vector2(pass_x, -7.7), Vector2(pass_x, 2.3), UP, top - 0.12, BONE, [[2.2, 1.2], [8.4, 1.2]], P.TIMBER_DARK)
	City._inner(b, Vector2(-right, -2.6), Vector2(pass_x - 0.1, -2.6), UP, top - 0.12, BONE)
	if saloon:
		# The bar, the bottles behind it and a piano nobody shut.
		Parts.counter(b, -half + 3.4, 0.0, 9.0, 90.0, P.TIMBER_DARK)
		b.solid_box(Vector3(-right + 0.3, 1.3, 0), Vector3(0.5, 2.6, 8.4))
		b.box(Vector3(-right + 0.12, 1.3, 0), Vector3(0.24, 2.6, 8.4), P.TIMBER_DARK)
		b.box(Vector3(-right + 0.26, 1.85, 0), Vector3(0.04, 1.2, 3.0), P.PANE_LIGHT)
		for level: float in [0.95, 1.45, 1.95]:
			b.box(Vector3(-right + 0.4, level, 0), Vector3(0.4, 0.05, 8.2), P.TIMBER)
			for k in 20:
				var z := -3.9 + k * 0.41
				if absf(z) > 1.6:
					b.pipe(Vector3(-right + 0.42, level + 0.02, z), Vector3(-right + 0.42, level + 0.26, z), 0.045, [P.GREEN, P.RUST, P.PANE, P.MUSTARD][(k * 3 + int(level * 10.0)) % 4], 6)
		b.block(Vector3(0.6, 0.62, -7.2), Vector3(1.7, 1.24, 0.7), P.TIMBER_DARK)
		b.block(Vector3(0.6, 0.72, -6.72), Vector3(1.6, 0.1, 0.36), P.TIMBER_DARK)
		b.box(Vector3(0.6, 0.79, -6.68), Vector3(1.4, 0.03, 0.2), P.WHITE)
		for k in 9:
			b.box(Vector3(0.0 + k * 0.15, 0.81, -6.73), Vector3(0.06, 0.03, 0.12), P.CHARCOAL)
	else:
		Parts.counter(b, -4.4, -1.4, 5.0, 0.0, P.TIMBER_DARK)
		b.box(Vector3(-4.4, 1.9, -3.05), Vector3(3.0, 1.1, 0.08), P.TIMBER)
		for k in 12:
			b.box(Vector3(-5.7 + (k % 6) * 0.52, 1.65 + (k / 6) * 0.5, -3.0), Vector3(0.05, 0.16, 0.03), P.MUSTARD)
		City._inner(b, Vector2(-right, -3.2), Vector2(right - 2.0, -3.2), 0.0, UP - 0.24, BONE, [[right * 2.0 - 3.6, 1.6]], P.TIMBER_DARK)
	b.shaded(true)
	b.lamp(Vector3(0, 3.1, 2.4), 10.0, 0.7)
	b.lamp(Vector3(-2, UP + 2.6, 5.0), 8.0, 0.5)


## One burned, long before the end. Its posts still stand, and the chimney.
static func _ruin(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	b.plinth(Rect2(-6.2, -6.2, 12.4, 12.4), 0.0, CHAR.lightened(0.14), P.STONE, 0.5, 0.45)
	for k in 6:
		var x := -6.0 + k * 2.4
		var tall: float = [3.4, 2.2, 0.0, 1.3, 3.0, 3.5][k]
		if tall > 0.0:
			b.block(Vector3(x, tall * 0.5, 6.0), Vector3(0.2, tall, 0.2), CHAR)
		var other: float = [3.5, 3.5, 2.8, 1.6, 0.9, 2.4][k]
		b.block(Vector3(x, other * 0.5, -6.0), Vector3(0.2, other, 0.2), CHAR)
	for k in 4:
		b.block(Vector3(-6.0, 1.5 - k * 0.22, -3.6 + k * 2.4), Vector3(0.2, 3.0 - k * 0.44, 0.2), CHAR)
	b.block(Vector3(-4.8, 3.5, -6.0), Vector3(2.6, 0.2, 0.2), CHAR)
	b.block(Vector3(-6.0, 0.7, -3.4), Vector3(0.14, 1.4, 5.0), CHAR.lightened(0.06))
	b.block(Vector3(-2.4, 0.5, -6.0), Vector3(6.8, 1.0, 0.14), CHAR.lightened(0.06))
	b.bar(Vector3(-5.6, 3.2, -5.4), Vector3(0.6, 0.14, 1.6), 0.24, 0.24, CHAR, true)
	b.bar(Vector3(5.6, 3.0, 5.8), Vector3(1.4, 0.14, 0.6), 0.22, 0.22, CHAR, true)
	b.block(Vector3(4.6, 2.9, -5.4), Vector3(1.5, 5.8, 1.1), P.BRICK_DARK)
	b.block(Vector3(4.6, 0.7, -4.6), Vector3(2.0, 1.4, 0.7), P.BRICK_DARK)
	b.box(Vector3(4.6, 0.6, -4.23), Vector3(1.0, 0.8, 0.06), CHAR)


## A cabin of the lane: 7 by 8 like the miners' at Cinder Ridge, of boards or of mud brick.
static func _cabin(b: PoiBuilder, i: int) -> void:
	var mud := i % 2 == 0
	var tint: Color = P.ADOBE if mud else [DRIFT, BONE, FADED_BLUE][i / 2]
	b.use(Tier.SHELL)
	b.plinth(Rect2(-3.7, -4.2, 7.4, 10.4), 0.0, P.TIMBER_LIGHT, P.STONE, 0.5, 0.45)
	Suburb._shell(b, 7.0, 8.0, 2.9, tint, [Parts.doorway(-1.4, 1.2, 2.2, P.TIMBER_DARK), Parts.clear_window(1.6, 0.9, 1.5, 1.3)], [Parts.doorway(1.8, 1.1, 2.2, P.TIMBER_DARK)],
		[Parts.clear_window(-2.0, 1.0, 1.3, 1.2)], [Parts.clear_window(2.0, 1.0, 1.3, 1.2)], P.TIMBER_DARK if mud else BONE, BONE, _boards(tint))
	Suburb._lid(b, 7.0, 8.0, 2.9)
	if mud:
		# A flat roof on round beams that stick out through the wall.
		b.use(Tier.SKYLINE)
		b.block(Vector3(0, 3.0, 0), Vector3(6.9, 0.24, 7.9), tint.darkened(0.1))
		for side: float in [-1.0, 1.0]:
			b.block(Vector3(side * 3.35, 3.15, 0), Vector3(0.36, 0.62, 8.06), tint)
			b.block(Vector3(0, 3.15, side * 3.85), Vector3(7.06, 0.62, 0.36), tint)
		b.use(Tier.SHELL)
		for k in 6:
			b.pipe(Vector3(-2.75 + k * 1.1, 2.72, 3.9), Vector3(-2.75 + k * 1.1, 2.72, 4.5), 0.1, P.TIMBER_DARK, 8)
	else:
		b.push(0, 2.9, 0, 90)
		Parts.gable(b, 8.0, 7.0, 2.3, P.SHAKE, tint, BONE, 0.4, true, _boards(tint))
		b.pop()
	Parts.porch(b, 0, 4.0, 6.8, 2.0, 2.3, P.SHAKE, P.TIMBER_DARK if mud else BONE)
	b.use(Tier.SHELL)
	b.pipe(Vector3(2.4, 2.9, -2.4), Vector3(2.4, 5.4, -2.4), 0.13, P.CHARCOAL, 8)
	b.shaded(false)
	Suburb._floor(b, Rect2(-3.2, -3.7, 6.4, 7.4), P.TIMBER)
	City._inner(b, Vector2(-3.2, -0.4), Vector2(3.2, -0.4), 0.0, 2.78, BONE, [[2.2, 1.2]], P.TIMBER_DARK)
	b.shaded(true)
	b.lamp(Vector3(0, 2.5, 1.6), 6.0, 0.5)
	b.push(0, -FLOOR, 0)
	match i % 3:
		0: Props.rain_barrel(b, -3.0, -5.6)
		1: Props.wheelbarrow(b, 2.4, -7.4, 40.0, NAN, P.RUST)
		2: Props.clothes_line(b, 0.0, -8.4)
	b.pop()


## The claim that started it: a frame over the shaft, one cart on its rails and what came up.
static func _diggings(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	var x := DIGGINGS.x
	var z := DIGGINGS.y
	Props.headframe(b, x, z, 0.0, NAN, 13.0)
	Props.mine_track(b, Vector3(x + 4.0, b.ground(x + 4.0, z), z + 2.0), Vector3(x + 19.0, b.ground(x + 19.0, z), z + 2.0))
	Props.ore_cart(b, x + 11.0, z + 2.0, 90.0)
	Props.ore_pile(b, x + 23.0, z + 2.0, 20.0, NAN, 5.0)
	Props.ore_pile(b, x - 12.0, z - 7.0, 80.0, NAN, 6.0, Color("b98a63"))
	Props.ore_pile(b, x - 15.0, z + 3.0, 10.0, NAN, 4.0, Color("a97a58"))
	Props.wagon(b, x + 14.0, z + 9.0, 100.0, NAN, false)
	for spot: Vector3 in [Vector3(-34, -112, 2.6), Vector3(-6, -122, 3.4), Vector3(100, -108, 3.0), Vector3(28, -118, 2.2), Vector3(118, -84, 2.4)]:
		b.boulder(Vector3(spot.x, b.ground(spot.x, spot.y) + spot.z * 0.3, spot.y), Vector3(spot.z * 1.5, spot.z, spot.z * 1.3), Color("b5654a"), Color("d08a62"), int(spot.x))


## The graves, inside a fence that has outlasted everyone who tended them.
static func _hill(b: PoiBuilder) -> void:
	b.use(Tier.SHELL)
	var area := Rect2(HILL - Vector2(16, 11), Vector2(32, 22))
	for i in 5:
		for k in 3:
			if (i * 3 + k) % 7 != 5:
				Props.grave(b, area.position.x + 4.0 + i * 5.8, area.position.y + 4.0 + k * 6.4, 6.0 * sin(i * 3.0 + k), NAN, (i + k) % 3 != 0)
	Props.cattle_fence(b, area.position, Vector2(area.end.x, area.position.y), NAN, DRIFT)
	Props.cattle_fence(b, Vector2(area.end.x, area.position.y), area.end, NAN, DRIFT)
	Props.cattle_fence(b, area.end, Vector2(area.position.x, area.end.y), NAN, DRIFT)
	Props.cattle_fence(b, Vector2(area.position.x, area.end.y), Vector2(area.position.x, area.position.y + 9.0), NAN, DRIFT)
