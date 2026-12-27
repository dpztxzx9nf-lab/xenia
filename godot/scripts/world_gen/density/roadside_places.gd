extends RefCounted
## The larger stops along the roads: scrapyards, checkpoints, farms, ranger stations and shops.
## Each has a high spot to hold, cover, and things to search. roadside_stops.gd puts them up and
## owns whatever answers back; these only say what stands where, with +z to the road.

const Stops := preload("res://scripts/world_gen/density/roadside_stops.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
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
		[PoiParts.clear_window(0.0, 1.2, 1.5, 1.2)], [PoiParts.clear_window(0.0, 1.2, 1.5, 1.2)], P.WHITE)
	b.push(0, tall, 0)
	PoiParts.gable(b, wide, deep, 4.2, paint[1], wall)
	b.pop()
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
	b.pop()
	b.group(&"Silo")
	b.drum(Vector3(0.6, FLOOR, -10.0), 1.7, 8.2, P.STEEL, 14)
	b.drum(Vector3(0.6, FLOOR + 8.2, -10.0), 1.25, 0.7, P.STEEL_DARK, 14)
	b.group(&"House")
	b.push(9.6, FLOOR, -5.2)
	PoiKitTown.cottage(b, 9.6, 7.6, paint[2], paint[1], paint[3])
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
			b.box(Vector3(2.0 + (j + k * 0.5) * 0.42, FLOOR + 0.2 + k * 0.36, -1.2), Vector3(0.38, 0.36, 1.5), P.TIMBER if (j + k) % 2 else P.TIMBER_LIGHT)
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


static func _sign(b: PoiBuilder, title: String, mid: Vector3, tint: Color) -> void:
	var was := b.use(Tier.DETAIL)
	b.block(mid + Vector3(0, 0, 0.12), Vector3(title.length() * 0.42 + 0.7, 0.8, 0.14), tint)
	b.letter(title, mid + Vector3(0, 0, 0.2), 0.46, P.WARM, true)
	b.use(was)


## `spot` is on the floor in front of the wall, and the climber's side looks along `yaw`.
static func _ladder(s: Stops, b: PoiBuilder, named: String, spot: Vector3, yaw: float, tall: float, land: Vector3) -> void:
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
	b.block(Vector3(0, tall - 0.1, 0), Vector3(half * 2.0, 0.2, half * 2.0), P.TIMBER_LIGHT)
	var edge := half - 0.1
	for ends: Array in [[Vector3(-edge, tall, -edge), Vector3(edge, tall, -edge)], [Vector3(-edge, tall, -edge), Vector3(-edge, tall, edge)], [Vector3(edge, tall, -edge), Vector3(edge, tall, edge)],
			[Vector3(-edge, tall, edge), Vector3(-0.65, tall, edge)], [Vector3(0.65, tall, edge), Vector3(edge, tall, edge)]]:
		if bagged:
			var from: Vector3 = ends[0]
			var to: Vector3 = ends[1]
			b.block((from + to) * 0.5 + Vector3.UP * 0.5, (to - from).abs() + Vector3(0.14, 1.0, 0.14), tint)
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
		b.drum(Vector3(x + 0.05 * (k % 2), FLOOR + k * 0.27, z), 0.42, 0.25, P.RUBBER if k % 2 else P.CHARCOAL, 12, false)
	b.solid_box(Vector3(x, FLOOR + high * 0.135, z), Vector3(0.74, high * 0.27, 0.74))


static func _bale(b: PoiBuilder, foot: Vector3, yaw: float) -> void:
	b.push(foot.x, foot.y, foot.z, yaw)
	b.block(Vector3(0, 0.36, 0), Vector3(1.3, 0.7, 0.85), HAY)
	for x: float in [-0.32, 0.32]:
		b.box(Vector3(x, 0.36, 0), Vector3(0.05, 0.73, 0.88), HAY.darkened(0.35))
	b.pop()


static func _barrier(b: PoiBuilder, x: float, z: float, yaw: float) -> void:
	b.push(x, FLOOR, z, yaw)
	b.hull(PoiBuilder.corners_of(Rect2(-1.5, -0.32, 3.0, 0.64), 0.0, Rect2(-1.5, -0.12, 3.0, 0.24), 0.95), P.CONCRETE)
	b.pop()


## Three courses of sandbags, waist high.
static func _bags(b: PoiBuilder, from: Vector2, to: Vector2) -> void:
	var way := to - from
	var count := maxi(roundi(way.length() / 0.62), 1)
	var turn := Basis(Vector3.UP, -way.angle())
	var was := b.use(Tier.DETAIL)
	for course in 4:
		for k in count - course % 2:
			var spot := from + way * ((k + 0.5 + 0.5 * (course % 2)) / count)
			b.box(Vector3(spot.x, FLOOR + 0.13 + course * 0.25, spot.y), Vector3(0.6, 0.23, 0.42), BAG if (k + course) % 3 else BAG.darkened(0.1), turn)
	b.use(was)
	var mid := (from + to) * 0.5
	b.solid_box(Vector3(mid.x, FLOOR + 0.5, mid.y), Vector3(way.length(), 1.0, 0.42), turn)
