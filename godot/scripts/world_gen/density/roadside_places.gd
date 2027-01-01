extends RefCounted
## The larger stops along the roads: scrapyards, checkpoints, farms, ranger stations and shops.
## Each has a high spot to hold, cover, and things to search. roadside_stops.gd puts them up and
## owns whatever answers back; these only say what stands where, with +z to the road.

const Stops := preload("res://scripts/world_gen/density/roadside_stops.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Ranch := preload("res://scripts/settlements/ranch_place.gd")
const Tier := PoiBuilder.Tier

const LOCKER := Searchable.Kind.LOCKER
const TOOLBOX := Searchable.Kind.TOOLBOX
const DUMPSTER := Searchable.Kind.DUMPSTER
const FLOOR := 0.1
const YARD := Rect2(-17.0, -13.0, 34.0, 24.4)
const GRAVEL := Color("a39677")
const DIRT := Color("9b7f5b")
const HAY := Color("d3ac58")
const OLIVE := Color("6b7050")
const BAG := Color("b09a70")
const SHED := Color("8f9688")


## Rows of dead cars round an office whose roof one can hold.
static func scrapyard(s: Stops, b: PoiBuilder, row: Dictionary) -> void:
	var accent: Color = row["paint"][0]
	_yard(s, b, GRAVEL)
	b.push(-10.6, FLOOR, -6.6)
	var pane := PoiParts.clear_window
	PoiParts.walls(b, 8.4, 6.4, 2.9, SHED, [PoiParts.doorway(-2.2, 1.2, 2.2, accent), pane.call(1.6, 0.95, 2.6, 1.2)], [pane.call(0.0, 1.2, 2.0, 0.9)], [pane.call(0.0, 1.0, 1.7, 1.1)], [], P.WHITE)
	_flat_roof(b, 8.4, 6.4, 2.9, accent, 0.45)
	PoiParts.counter(b, 2.4, -1.7, 2.6, 0.0, accent)
	s._container(b, TOOLBOX, Vector3(2.4, 1.1, -1.7), 0.0, P.RED)
	s._container(b, LOCKER, Vector3(-3.3, 0.0, -2.6))
	s._simready(b, &"cabinet", Vector3(-1.9, 0.02, -2.5))
	_sign(b, row["title"], Vector3(0, 3.75, 3.2), accent)
	b.lamp(Vector3(0, 2.5, 4.0), 7.0, 0.6)
	b.pop()
	_ladder(s, b, "roof", Vector3(-6.22, FLOOR, -7.6), 90.0, 3.18, Vector3(0, 3.18, -1.0))
	for spot: Array in [[-1.0, -9.6, 4.0], [3.4, -9.4, -6.0], [7.9, -9.7, 9.0], [12.6, -9.2, 184.0], [13.2, 1.6, 92.0], [2.6, 0.4, 24.0]]:
		s._wreck(b, spot[0], spot[1], spot[2], FLOOR)
	# Tyres in stacks, for cover.
	for spot: Vector2 in [Vector2(-2.2, 1.8), Vector2(-3.5, 2.3), Vector2(-2.8, 3.3), Vector2(7.6, 1.2), Vector2(8.7, 1.9)]:
		_tyres(b, spot.x, spot.y, 4 if spot.y < 2.0 else 3)
	for spot: Array in [[7.4, -3.6, 10.0], [8.3, -3.1, 80.0], [7.7, -2.5, 40.0]]:
		s._barrel(b, spot[0], FLOOR, spot[1], spot[2])
	s._container(b, DUMPSTER, Vector3(-14.8, FLOOR, 1.4), 90.0)
	s._simready(b, &"crate", Vector3(-9.0, FLOOR, 3.2), 15.0)
	s._simready(b, &"pallet", Vector3(-7.4, FLOOR, 3.4), 0.0)
	_fences(s, b, Stops.WEATHERED)


## A road block the army left: a hut, sandbags, a shelter and a tower over the road.
static func checkpoint(s: Stops, b: PoiBuilder, row: Dictionary) -> void:
	_yard(s, b, P.ASPHALT)
	b.push(-10.4, FLOOR, -4.0)
	var pane := PoiParts.clear_window
	PoiParts.walls(b, 6.6, 5.2, 2.8, OLIVE, [PoiParts.doorway(-1.7, 1.2, 2.2, P.CHARCOAL), pane.call(1.2, 1.0, 2.4, 1.0)], [pane.call(0.0, 1.2, 1.8, 0.8)], [pane.call(0.0, 1.0, 1.8, 1.0)], [pane.call(0.0, 1.0, 1.8, 1.0)], P.CHARCOAL)
	_flat_roof(b, 6.6, 5.2, 2.8, P.CHARCOAL, 0.3)
	PoiParts.counter(b, 1.6, -1.6, 2.2, 0.0, P.STEEL_DARK)
	s._container(b, TOOLBOX, Vector3(1.6, 1.1, -1.6), 0.0, P.STEEL_DARK)
	s._container(b, LOCKER, Vector3(-2.5, 0.0, -2.0))
	_sign(b, row["title"], Vector3(0, 3.35, 2.6), P.CHARCOAL)
	b.lamp(Vector3(0, 2.4, 3.4), 7.0, 0.7)
	b.pop()
	_tower(s, b, Vector2(9.6, -5.4), 4.4, OLIVE, true)
	# The shelter: a canvas roof on four posts, with cots.
	b.push(-0.4, FLOOR, -8.4)
	for x: float in [-3.4, 3.4]:
		for z: float in [-2.2, 2.2]:
			b.block(Vector3(x, 1.25, z), Vector3(0.14, 2.5, 0.14), P.STEEL_DARK)
	b.push(0, 2.5, 0)
	PoiParts.gable(b, 6.8, 4.4, 1.0, OLIVE.lightened(0.08), OLIVE, OLIVE.darkened(0.15), 0.3)
	b.pop()
	for x: float in [-2.5, -0.9]:
		b.block(Vector3(x, 0.24, -0.5), Vector3(0.8, 0.48, 2.1), P.STEEL_DARK)
		b.box(Vector3(x, 0.54, -0.5), Vector3(0.76, 0.12, 2.0), OLIVE.lightened(0.2))
	s._simready(b, &"crate", Vector3(0.9, 0.02, -1.5), 0.0)
	s._simready(b, &"crate", Vector3(2.6, 0.02, 1.5), 12.0)
	b.pop()
	# Concrete either side of a gap that a car fits through, and bags to shoot over.
	for spot: Array in [[-12.6, 7.6, 0.0], [-9.4, 7.6, 0.0], [3.8, 7.6, 0.0], [-3.4, 3.6, 90.0]]:
		_barrier(b, spot[0], spot[1], spot[2])
	_bags(b, Vector2(4.4, 2.2), Vector2(8.6, 2.2))
	_bags(b, Vector2(8.9, 2.4), Vector2(8.9, 5.0))
	_bags(b, Vector2(-6.4, 3.4), Vector2(-6.4, 6.4))
	s._barrel(b, 13.8, FLOOR, 0.6, 20.0)
	s._barrel(b, 14.4, FLOOR, 1.4, 70.0)
	s._simready(b, &"trash_can", Vector3(-15.3, FLOOR, 0.6), 90.0)
	s._wreck(b, 12.6, 6.6, 82.0, FLOOR)
	_fences(s, b, OLIVE.darkened(0.1))


## A barn with a hay loft, the farmhouse beside it, and a yard.
static func farm(s: Stops, b: PoiBuilder, row: Dictionary) -> void:
	var paint: Array = row["paint"]
	_yard(s, b, DIRT)
	b.group(&"Barn")
	b.push(-8.4, FLOOR, -4.8)
	var wide := 13.0
	var deep := 11.0
	var tall := 4.4
	var wall: Color = paint[0]
	PoiParts.walls(b, wide, deep, tall, wall, [PoiParts.gap(-1.2, 3.8, 3.5), PoiParts.doorway(4.6, 1.2, 2.2, P.WHITE)], [PoiParts.clear_window(-3.0, 3.25, 1.5, 0.85), PoiParts.clear_window(3.0, 3.25, 1.5, 0.85)],
		[PoiParts.clear_window(0.0, 1.2, 1.5, 1.2)], [PoiParts.clear_window(0.0, 1.2, 1.5, 1.2)], P.WHITE, Surface.Kind.SIDING)
	b.push(0, tall, 0)
	PoiParts.gable(b, wide, deep, 4.2, paint[1], wall, P.WHITE, 0.6, true, Surface.Kind.SIDING)
	b.pop()
	_barn_roof(b, tall + 4.2, deep)
	# The loft, over the back half.
	b.block(Vector3(0, 2.8, -2.7), Vector3(wide - 0.6, 0.2, 4.8), P.TIMBER_LIGHT)
	for x: float in [-3.4, 0.0, 3.4]:
		b.block(Vector3(x, 1.35, -0.5), Vector3(0.24, 2.7, 0.24), P.TIMBER_DARK)
	PoiParts.flight(b, Vector3(-5.5, 0.0, 3.7), Vector3(-5.5, 2.9, -0.32), 1.2, P.TIMBER, P.TIMBER_DARK, 0)
	PoiParts.rail(b, Vector3(-4.8, 2.9, -0.36), Vector3(wide * 0.5 - 0.35, 2.9, -0.36), P.TIMBER_DARK, 1.0, 3)
	for spot: Array in [[4.9, 0.0, -4.2, 0.0], [3.5, 0.0, -4.3, 4.0], [4.3, 0.72, -4.25, 2.0], [0.6, 2.9, -4.3, 0.0], [-0.9, 2.9, -4.2, 6.0], [5.0, 2.9, -1.4, 90.0]]:
		_bale(b, Vector3(spot[0], spot[1], spot[2]), spot[3])
	s._container(b, LOCKER, Vector3(-5.6, 0.0, -4.85))
	s._simready(b, &"crate", Vector3(-2.2, 0.02, -4.3), 8.0)
	s._simready(b, &"crate", Vector3(2.8, 2.92, -4.2), -6.0)
	b.lamp(Vector3(0, 3.6, 2.4), 8.0, 0.6)
	if row["id"] == &"valley_farm":
		Ranch.furnish(b, _bale)  # People live in this one.
	b.pop()
	b.group(&"Silo")
	b.drum(Vector3(0.6, FLOOR, -10.0), 1.7, 8.2, P.STEEL, 20)
	b.solid_box(Vector3(0.6, FLOOR + 8.55, -10.0), Vector3(1.8, 0.7, 1.8))
	# Hooped sheet steel under a domed lid with a filler cap.
	var hoops: Array[Vector2] = []
	var paints: Array[Color] = []
	for k in 25:
		hoops.append(Vector2(1.7 + (0.06 if k % 2 else 0.0), 0.35 + k * 0.32))
		paints.append(P.STEEL if k % 2 else P.STEEL.darkened(0.06))
	b.turned(hoops, 20, paints, Vector3(0.6, FLOOR, -10.0))
	b.turned([Vector2(1.95, 0), Vector2(1.95, 0.35), Vector2(1.76, 0.42)], 20, [P.CONCRETE], Vector3(0.6, FLOOR, -10.0))
	b.turned([Vector2(1.72, 0), Vector2(1.86, 0.02), Vector2(1.82, 0.12), Vector2(1.6, 0.42), Vector2(1.2, 0.74), Vector2(0.7, 0.95), Vector2(0.3, 1.02), Vector2(0.3, 1.25), Vector2(0.36, 1.25), Vector2(0.36, 1.33), Vector2(0, 1.38)], 20,
		[P.STEEL_DARK], Vector3(0.6, FLOOR + 8.15, -10.0))
	b.group(&"House")
	b.push(9.6, FLOOR, -5.2)
	PoiKitTown.cottage(b, 9.6, 7.6, paint[2], paint[1], paint[3], "", false)
	s._simready(b, &"cabinet", Vector3(0.45, 0.12, -3.2))
	s._container(b, TOOLBOX, Vector3(2.0, 1.2, -3.0), 0.0, P.RED)
	s._simready(b, &"sofa", Vector3(-4.1, 0.12, 0.6), 90.0)
	b.pop()
	b.group(&"Yard")
	s._wreck(b, 13.2, 5.6, 14.0, FLOOR)
	s._container(b, DUMPSTER, Vector3(-15.2, FLOOR, 3.6), 90.0)
	for spot: Array in [[-12.6, 6.4, 20.0], [-11.0, 7.2, -14.0], [6.6, 5.4, 80.0]]:
		_bale(b, Vector3(spot[0], FLOOR, spot[1]), spot[2])
	s._barrel(b, -0.9, FLOOR, 3.0, 15.0)
	s._barrel(b, -0.2, FLOOR, 2.4, 65.0)
	_fences(s, b, Stops.WEATHERED)


## A louvred cupola with a vane on the ridge at `y`, and the beam hay was once hauled up by.
static func _barn_roof(b: PoiBuilder, y: float, deep: float) -> void:
	b.push(0, y, 0)
	b.block(Vector3(0, 0.55, 0), Vector3(1.3, 1.5, 1.3), P.WHITE)
	var was := b.use(Tier.DETAIL)
	for side in 4:
		b.push(0, 0, 0, side * 90.0)
		b.box(Vector3(0, 0.75, 0.655), Vector3(0.86, 0.74, 0.02), P.CHARCOAL)
		for k in 6:
			b.box(Vector3(0, 0.45 + k * 0.12, 0.69), Vector3(0.86, 0.03, 0.1), P.WHITE, Basis(Vector3.RIGHT, 0.6))
		b.pop()
	b.use(was)
	b.hull([Vector3(-0.85, 1.3, -0.85), Vector3(0.85, 1.3, -0.85), Vector3(0.85, 1.3, 0.85), Vector3(-0.85, 1.3, 0.85),
		Vector3(-0.05, 2.0, -0.05), Vector3(0.05, 2.0, -0.05), Vector3(0.05, 2.0, 0.05), Vector3(-0.05, 2.0, 0.05)], P.STEEL_DARK)
	was = b.use(Tier.DETAIL)
	b.pipe(Vector3(0, 1.95, 0), Vector3(0, 2.95, 0), 0.025, P.CHARCOAL, 6)
	b.push(0, 2.65, 0, 35)
	b.box(Vector3.ZERO, Vector3(1.0, 0.035, 0.03), P.CHARCOAL)
	b.prism([Vector2(0.45, -0.12), Vector2(0.72, 0), Vector2(0.45, 0.12)], -0.012, 0.012, P.CHARCOAL, false)
	b.prism([Vector2(-0.6, -0.16), Vector2(-0.35, 0), Vector2(-0.6, 0.16)], -0.012, 0.012, P.CHARCOAL, false)
	b.pop()
	b.use(was)
	b.pop()


## A cabin and a lookout that is climbed.
static func ranger(s: Stops, b: PoiBuilder, row: Dictionary) -> void:
	_yard(s, b, GRAVEL)
	b.group(&"Cabin")
	b.push(-8.6, FLOOR, -5.4)
	PoiKitTown.cottage(b, 11.0, 8.4, P.TIMBER, P.GREEN, P.MUSTARD, row["title"])
	s._container(b, LOCKER, Vector3(0.3, 0.1, -3.55))
	s._container(b, TOOLBOX, Vector3(2.4, 1.2, -3.4), 0.0, P.GREEN)
	s._simready(b, &"table", Vector3(-3.6, 0.12, 0.8), 90.0)
	b.pop()
	_tower(s, b, Vector2(8.8, -5.6), 7.2, P.TIMBER_DARK, false)
	b.group(&"Yard")
	for spot: Vector2 in [Vector2(-10.4, 4.6), Vector2(-5.2, 5.4)]:
		PoiParts.picnic_table(b, spot.x, spot.y, FLOOR)
	s._simready(b, &"crate", Vector3(4.4, FLOOR, -9.4), -8.0)
	s._simready(b, &"trash_can", Vector3(-14.8, FLOOR, 2.6), 90.0)
	# Split logs, chest high.
	for k in 3:
		for j in 6 - k:
			var spot := Vector3(2.0 + (j + k * 0.5) * 0.42, FLOOR + 0.21 + k * 0.36, -1.95 + 0.03 * ((j * 2 + k) % 3))
			b.turned([Vector2(0, 0), Vector2(0.17, 0), Vector2(0.205, 0.03), Vector2(0.2, 1.47), Vector2(0.17, 1.5), Vector2(0, 1.5)], 10, [P.TIMBER_LIGHT, P.TIMBER_LIGHT, P.TIMBER_DARK if (j + k) % 2 else P.TIMBER, P.TIMBER_LIGHT, P.TIMBER_LIGHT], spot, Basis(Vector3.RIGHT, PI * 0.5))
	b.solid_box(Vector3(3.05, FLOOR + 0.55, -1.2), Vector3(2.5, 1.1, 1.5))
	s._wreck(b, 12.4, 5.4, 78.0, FLOOR)
	for spot: Vector2 in [Vector2(-15.4, -11.4), Vector2(1.0, -11.6), Vector2(15.2, -11.2)]:
		PoiParts.tree(b, spot.x, spot.y, 1.1)
	_fences(s, b, P.TIMBER)


## A shop that one can go into, with its yard behind.
static func shop(s: Stops, b: PoiBuilder, row: Dictionary) -> void:
	var paint: Array = row["paint"]
	_yard(s, b, P.PAVING)
	b.push(-2.0, FLOOR, -5.0)
	PoiKitTown.storefront(b, 14.0, 10.0, 1, row["title"], paint[0], P.WHITE, paint[1], paint[1] != P.GREEN)
	s._container(b, TOOLBOX, Vector3(-3.0, 1.12, -2.6), 0.0, paint[1])
	s._container(b, LOCKER, Vector3(-6.0, 0.0, -4.35))
	s._simready(b, &"cabinet", Vector3(-4.6, 0.02, -4.2))
	b.pop()
	b.use(Tier.DETAIL)
	for k in 6:
		b.box(Vector3(-9.6 + k * 3.1, FLOOR + 0.015, 7.4), Vector3(0.12, 0.03, 4.4), P.WHITE)
	b.use(Tier.SHELL)
	s._container(b, DUMPSTER, Vector3(7.6, FLOOR, -9.2))
	s._simready(b, &"crate", Vector3(10.4, FLOOR, -9.4), 6.0)
	s._simready(b, &"crate", Vector3(14.4, FLOOR, -6.0), -80.0)
	s._simready(b, &"pallet", Vector3(13.8, FLOOR, -9.4), 0.0)
	s._simready(b, &"trash_can", Vector3(6.2, FLOOR, 1.0))
	s._wreck(b, 11.6, 0.6, 8.0, FLOOR)
	PoiParts.pylon(b, -15.0, 6.0, 90, 7.4, "RX" if row["title"] == "CLINIC" else "SHOP", P.WARM, paint[1], ["OPEN"] as Array[String])
	_fences(s, b, Stops.WEATHERED)


# Parts

static func _yard(s: Stops, b: PoiBuilder, tint: Color) -> void:
	# The ground falls away on some sides. The banks go down to it, no steeper than one can walk.
	var drop := 0.5
	for k in 9:
		for way: float in [-1.0, 1.0]:
			var mid := YARD.get_center()
			var along := (k - 4.0) / 4.0
			drop = maxf(drop, FLOOR - b.ground(mid.x + along * (YARD.size.x * 0.5 + 2.0), mid.y + way * (YARD.size.y * 0.5 + 2.0)) + 0.1)
			drop = maxf(drop, FLOOR - b.ground(mid.x + way * (YARD.size.x * 0.5 + 2.0), mid.y + along * (YARD.size.y * 0.5 + 2.0)) + 0.1)
	b.plinth(YARD, FLOOR, tint, tint.darkened(0.12), drop, maxf(1.4, drop * 1.5))
	s._driveway(b, 0.0, YARD.end.y, FLOOR, 7.0)
	b.group(&"Yard")


## Along the back and the sides, and in front as far as the way in.
static func _fences(s: Stops, b: PoiBuilder, tint: Color) -> void:
	s._fence(b, &"plank", tint, [Vector2(-16.7, 3.0), Vector2(-16.7, -12.7), Vector2(-7.0, -12.7)], FLOOR)
	s._fence(b, &"plank", tint, [Vector2(7.0, -12.7), Vector2(16.7, -12.7), Vector2(16.7, 3.0)], FLOOR)
	s._fence(b, &"plank", tint, [Vector2(-16.7, 10.8), Vector2(-7.1, 10.8)], FLOOR)


static func _flat_roof(b: PoiBuilder, wide: float, deep: float, tall: float, trim: Color, lip: float) -> void:
	b.block(Vector3(0, tall + 0.09, 0), Vector3(wide + 0.3, 0.18, deep + 0.3), P.CONCRETE)
	for z: float in [-1.0, 1.0]:
		b.block(Vector3(0, tall + 0.18 + lip * 0.5, z * (deep * 0.5 + 0.05)), Vector3(wide + 0.3, lip, 0.2), trim)
	b.block(Vector3(-wide * 0.5 - 0.05, tall + 0.18 + lip * 0.5, 0), Vector3(0.2, lip, deep + 0.3), trim)
	# A coping that sheds the rain, a drip edge and two spouts at the open end.
	var was := b.use(Tier.DETAIL)
	var y := tall + 0.18 + lip
	for z: float in [-1.0, 1.0]:
		b.box(Vector3(0, y + 0.03, z * (deep * 0.5 + 0.05)), Vector3(wide + 0.42, 0.07, 0.32), P.STONE_LIGHT)
		b.box(Vector3(0, tall - 0.02, z * (deep * 0.5 + 0.1)), Vector3(wide + 0.4, 0.09, 0.16), trim)
		b.bar(Vector3(wide * 0.5 + 0.1, tall + 0.1, z * deep * 0.3), Vector3(wide * 0.5 + 0.5, tall + 0.02, z * deep * 0.3), 0.14, 0.08, P.STEEL_DARK)
	b.box(Vector3(-wide * 0.5 - 0.05, y + 0.03, 0), Vector3(0.32, 0.07, deep + 0.42), P.STONE_LIGHT)
	b.box(Vector3(-wide * 0.5 - 0.1, tall - 0.02, 0), Vector3(0.16, 0.09, deep + 0.4), trim)
	b.box(Vector3(wide * 0.5 + 0.1, tall - 0.02, 0), Vector3(0.16, 0.09, deep + 0.4), trim)
	b.use(was)


static func _sign(b: PoiBuilder, title: String, mid: Vector3, tint: Color) -> void:
	var was := b.use(Tier.DETAIL)
	# Clear of the coping, which reaches 0.21 out from the wall.
	b.block(mid + Vector3(0, 0, 0.2), Vector3(title.length() * 0.42 + 0.7, 0.8, 0.24), tint)
	b.letter(title, mid + Vector3(0, 0, 0.33), 0.46, P.WARM, true)
	b.use(was)


## `spot` is on the floor in front of the wall, and the climber's side looks along `yaw`.
static func _ladder(s: Stops, b: PoiBuilder, named: String, spot: Vector3, yaw: float, tall: float, land: Vector3) -> void:
	if s.bare:
		return
	s._now["ladders"].append(s._landmarks.add_ladder(StringName("%s_%s" % [s._now["id"], named]), Transform3D(Basis(Vector3.UP, s._yaw(b, yaw)), s._world(b, spot)), tall, land))


## Four legs, a deck with something to hide behind, a roof, and a ladder up the front.
static func _tower(s: Stops, b: PoiBuilder, at: Vector2, tall: float, tint: Color, bagged: bool) -> void:
	b.group(&"Tower")
	b.push(at.x, FLOOR, at.y)
	var was := b.use(Tier.SHELL)
	var half := 2.3
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.block(Vector3(x * (half - 0.2), (tall + 2.4) * 0.5, z * (half - 0.2)), Vector3(0.26, tall + 2.4, 0.26), tint)
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		if k == 0:
			continue  # The ladder's side.
		var bays := maxi(roundi(tall / 3.4), 1)
		for bay in bays:
			var low := tall * bay / bays
			var high := tall * (bay + 1) / bays - 0.2
			PoiParts.cross(b, turn * Vector3(-half + 0.2, low, half - 0.2), turn * Vector3(-half + 0.2, high, half - 0.2), turn * Vector3(half - 0.2, low, half - 0.2), turn * Vector3(half - 0.2, high, half - 0.2), 0.13, tint.lightened(0.08))
	b.use(Tier.DETAIL)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.box(Vector3(x * (half - 0.2), 0.12, z * (half - 0.2)), Vector3(0.6, 0.24, 0.6), P.CONCRETE)
			b.bar(Vector3(x * (half - 0.2), tall - 0.9, z * (half - 0.2)), Vector3(x * (half - 0.95), tall - 0.2, z * (half - 0.2)), 0.12, 0.14, tint)
	for z: float in [-1.0, 0.0, 1.0]:
		b.box(Vector3(0, tall - 0.3, z * (half - 0.2)), Vector3(half * 2.0 + 0.2, 0.22, 0.14), tint)
	b.use(Tier.SHELL)
	b.block(Vector3(0, tall - 0.1, 0), Vector3(half * 2.0, 0.2, half * 2.0), P.TIMBER_LIGHT)
	var edge := half - 0.1
	for ends: Array in [[Vector3(-edge, tall, -edge), Vector3(edge, tall, -edge)], [Vector3(-edge, tall, -edge), Vector3(-edge, tall, edge)], [Vector3(edge, tall, -edge), Vector3(edge, tall, edge)],
			[Vector3(-edge, tall, edge), Vector3(-0.65, tall, edge)], [Vector3(0.65, tall, edge), Vector3(edge, tall, edge)]]:
		if bagged:
			var from: Vector3 = ends[0]
			var to: Vector3 = ends[1]
			b.block((from + to) * 0.5 + Vector3.UP * 0.5, (to - from).abs() + Vector3(0.14, 1.0, 0.14), tint)
			# Boards nailed up outside it, and a cap along the top.
			b.use(Tier.DETAIL)
			b.box((from + to) * 0.5 + Vector3.UP * 1.03, (to - from).abs() + Vector3(0.24, 0.07, 0.24), tint.darkened(0.2))
			var boards := maxi(roundi(from.distance_to(to) / 0.3), 1)
			for k in boards:
				b.box(from.lerp(to, (k + 0.5) / boards) + Vector3.UP * (0.42 + 0.03 * (k % 3)), Vector3(0.05 if from.x != to.x else 0.2, 1.1, 0.05 if from.x == to.x else 0.2), tint.darkened(0.12))
			b.use(Tier.SHELL)
		else:
			PoiParts.rail(b, ends[0], ends[1], tint, 1.05, 3)
	b.push(0, tall + 2.4, 0)
	PoiParts.hip(b, half * 2.0, half * 2.0, 1.1, P.GREEN if not bagged else P.CHARCOAL, tint, 0.5)
	b.pop()
	b.lamp(Vector3(0, tall + 2.1, 0), 9.0, 0.7)
	b.use(was)
	s._container(b, LOCKER, Vector3(-1.45, tall + 0.02, -1.75))
	_ladder(s, b, "tower", Vector3(0, 0, half + 0.12), 0.0, tall, Vector3(0, tall, -1.15))
	b.pop()


static func _tyres(b: PoiBuilder, x: float, z: float, high: int) -> void:
	for k in high:
		# Round shoulders, a tread band and an open middle.
		b.turned([Vector2(0.24, 0.05), Vector2(0.34, 0.0), Vector2(0.41, 0.04), Vector2(0.43, 0.09), Vector2(0.43, 0.17), Vector2(0.41, 0.22), Vector2(0.34, 0.26), Vector2(0.24, 0.21), Vector2(0.24, 0.05)], 16,
			[P.RUBBER, P.RUBBER, P.CHARCOAL, P.CHARCOAL, P.CHARCOAL, P.RUBBER, P.RUBBER, P.RUBBER], Vector3(x + 0.05 * (k % 2), FLOOR + k * 0.265, z + 0.04 * ((k * 2) % 3 - 1)))
	b.drum(Vector3(x, FLOOR, z), 0.25, high * 0.265 - 0.12, P.RUBBER.darkened(0.3), 10, false)
	b.solid_box(Vector3(x, FLOOR + high * 0.135, z), Vector3(0.74, high * 0.27, 0.74))


static func _bale(b: PoiBuilder, foot: Vector3, yaw: float) -> void:
	b.push(foot.x, foot.y, foot.z, yaw)
	b.solid_box(Vector3(0, 0.36, 0), Vector3(1.3, 0.72, 0.85))
	# Pressed straw: round shoulders, pinched where the twine goes round, loose ends sticking out.
	var shape := func(grow: float) -> Array[Vector2]:
		var outline: Array[Vector2] = []
		for spot: Vector2 in [Vector2(-0.43, -0.29), Vector2(-0.36, -0.36), Vector2(0.36, -0.36), Vector2(0.43, -0.29), Vector2(0.43, 0.27), Vector2(0.34, 0.36), Vector2(-0.34, 0.36), Vector2(-0.43, 0.27)]:
			outline.append(spot * grow + Vector2(0, 0.36))
		return outline
	b.push(0, 0, 0, 90)
	for part: Array in [[-0.65, -0.35, 1.0], [-0.35, -0.29, 0.94], [-0.29, 0.29, 1.0], [0.29, 0.35, 0.94], [0.35, 0.65, 1.0]]:
		b.prism(shape.call(part[2]), part[0], part[1], HAY if part[2] == 1.0 else HAY.darkened(0.12), false)
	for z: float in [-0.32, 0.32]:
		b.prism(shape.call(0.965), z - 0.012, z + 0.012, HAY.darkened(0.45), false)
	b.pop()
	var was := b.use(Tier.DETAIL)
	for k in 12:
		var way := -1.0 if k % 2 else 1.0
		var spot := Vector3(way * 0.64, 0.1 + 0.052 * k, sin(k * 2.3) * 0.36)
		b.bar(spot, spot + Vector3(way * 0.09, 0.05 * sin(k * 1.7), 0.05 * cos(k * 3.1)), 0.018, 0.018, HAY.lightened(0.15))
	b.use(was)
	b.pop()


static func _barrier(b: PoiBuilder, x: float, z: float, yaw: float) -> void:
	b.push(x, FLOOR, z, yaw)
	b.solid_hull(PoiBuilder.corners_of(Rect2(-1.5, -0.32, 3.0, 0.64), 0.0, Rect2(-1.5, -0.12, 3.0, 0.24), 0.95))
	# A road barrier's own outline: a kerb, a slope and a steep face, in two halves.
	b.push(0, 0, 0, 90)
	for way: float in [-1.0, 1.0]:
		var low: Array[Vector2] = [Vector2(0, 0), Vector2(way * 0.32, 0), Vector2(way * 0.32, 0.09), Vector2(way * 0.17, 0.34), Vector2(0, 0.34)]
		var high: Array[Vector2] = [Vector2(0, 0.34), Vector2(way * 0.17, 0.34), Vector2(way * 0.115, 0.91), Vector2(way * 0.085, 0.95), Vector2(0, 0.95)]
		b.prism(low, -1.5, 1.5, P.CONCRETE, false)
		b.prism(high, -1.5, 1.5, P.CONCRETE, false)
	b.pop()
	var was := b.use(Tier.DETAIL)
	for slot: float in [-0.8, 0.8]:  # For the forks that set it down.
		b.box(Vector3(slot, 0.045, 0), Vector3(0.36, 0.09, 0.66), P.CHARCOAL)
	for mark: float in [-1.1, 0.0, 1.1]:
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(mark, 0.72, way * 0.142), Vector3(0.2, 0.08, 0.02), P.ORANGE)
	b.use(was)
	b.pop()


## One filled sack, slumped flat, with its neck tied off at one end.
static func _bag(b: PoiBuilder, mid: Vector3, turn: Basis, tint: Color, dice: int) -> void:
	var way := -1.0 if dice % 2 else 1.0
	var lie := turn * Basis(Vector3.UP, ((dice % 5) - 2) * 0.05) * Basis.from_scale(Vector3(1.0, 0.62, 1.08)) * Basis(Vector3.FORWARD, PI * 0.5 * way)
	b.turned([Vector2(0, -0.33), Vector2(0.12, -0.31), Vector2(0.19, -0.22), Vector2(0.215, 0.0), Vector2(0.19, 0.2), Vector2(0.1, 0.29), Vector2(0.045, 0.31), Vector2(0.075, 0.37), Vector2(0, 0.37)], 10,
		[tint, tint, tint, tint, tint, tint, tint.darkened(0.25)], mid, lie)


## Three courses of sandbags, waist high.
static func _bags(b: PoiBuilder, from: Vector2, to: Vector2) -> void:
	var way := to - from
	var count := maxi(roundi(way.length() / 0.62), 1)
	var turn := Basis(Vector3.UP, -way.angle())
	var was := b.use(Tier.DETAIL)
	for course in 4:
		for k in count - course % 2:
			var spot := from + way * ((k + 0.5 + 0.5 * (course % 2)) / count)
			_bag(b, Vector3(spot.x, FLOOR + 0.12 + course * 0.235, spot.y), turn, BAG if (k + course) % 3 else BAG.darkened(0.1), k * 3 + course)
	b.use(was)
	var mid := (from + to) * 0.5
	b.solid_box(Vector3(mid.x, FLOOR + 0.5, mid.y), Vector3(way.length(), 1.0, 0.42), turn)
