extends RefCounted
## Where the five clan bases stand and how each is drawn. Every one is the same plan, so the
## breaker, the terminal, the stash and the bench are always where a clan expects them: a walled
## yard with its gate to +z, and one building at the back of it whose door looks at the gate.
##
## The walls themselves cannot be broken. The wooden lengths between them, the door and the
## windows can, and those come from no_fake_props.gd.
##
## They stand on the level ground of a place, clear of its buildings, roads, crates, helicopter
## pads and extraction beacons. The check in tools/qa_clan_bases.gd says if that ever changes.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Tier := PoiBuilder.Tier

## `at` is metres from the middle of the place.
const SITES: Array[Dictionary] = [
	{"id": &"farmhouse", "name": "Fortified Farmhouse", "pad": &"main_street", "at": Vector2(118, 106), "yaw": 180.0},
	{"id": &"watchtower", "name": "Mountain Watchtower Compound", "pad": &"timber_lodge", "at": Vector2(-58, 26), "yaw": 90.0},
	{"id": &"mesa_bunker", "name": "Mesa Radio Bunker", "pad": &"airfield", "at": Vector2(46, -14), "yaw": -90.0},
	{"id": &"harbor_warehouse", "name": "Harbor Warehouse", "pad": &"kelp_bay_port", "at": Vector2(-64, -82), "yaw": 90.0},
	{"id": &"lumber_mill", "name": "Lumber Mill Outpost", "pad": &"camp", "at": Vector2(-61, 5), "yaw": 90.0},
]

## The yard, from its middle to the walls.
const HALF := Vector2(12.0, 11.0)
const FLOOR := 0.12
const ROOM := Rect2(-5.0, -7.5, 10.0, 7.0)  # The building, x and z.
const TALL := 3.2
const WALL_TALL := 2.1
const TOWER := Vector3(8.4, 8.0, 5.6)  # x, deck height and z of the watchtower.

## In the yard's own space.
const BREAKER := Vector3(-3.7, FLOOR, -7.02)
const TERMINAL := Vector3(-1.7, FLOOR, -6.86)
const STASH := Vector3(0.4, FLOOR, -6.86)
const BENCH := Vector3(3.1, FLOOR, -6.72)
const GENERATOR := Vector3(8.3, 0.0, -4.0)
const BANNER := Vector3(-8.2, 0.0, 6.0)
const GARAGE := Vector3(0.0, 0.0, 2.6)
const CONSOLE := Vector3(3.9, FLOOR, 2.4)
const PANEL := Vector3(-5.95, FLOOR, -6.42)
const SOLAR := Vector3(0.0, 0.0, -4.0)
const WIND := Vector3(-8.8, 0.0, 1.35)
const BATTERY := Vector3(6.35, 0.0, -2.15)
const FLOODS: Array[Vector2] = [Vector2(-10.9, 5.5), Vector2(10.9, 5.5), Vector2(-10.9, -5.5), Vector2(10.9, -5.5)]
const LAMPS: Array[Vector3] = [Vector3(-2.5, 2.95, -4.0), Vector3(2.5, 2.95, -4.0)]

## The parts of the walls that never give way, as [from, to] in the yard, and the wooden lengths.
const RAMPARTS: Array[Array] = [
	[Vector2(-12, 11), Vector2(-8, 11)], [Vector2(8, 11), Vector2(12, 11)],
	[Vector2(-12, -11), Vector2(-5, -11)], [Vector2(5, -11), Vector2(12, -11)],
	[Vector2(-12, 11), Vector2(-12, 8)], [Vector2(-12, 3), Vector2(-12, -3)], [Vector2(-12, -8), Vector2(-12, -11)],
	[Vector2(12, 11), Vector2(12, 8)], [Vector2(12, 3), Vector2(12, -3)], [Vector2(12, -8), Vector2(12, -11)],
]
const FENCES: Array[Array] = [
	[Vector2(-8, 11), Vector2(-3, 11)], [Vector2(3, 11), Vector2(8, 11)],
	[Vector2(-5, -11), Vector2(5, -11)],
	[Vector2(-12, 8), Vector2(-12, 3)], [Vector2(-12, -3), Vector2(-12, -8)],
	[Vector2(12, 8), Vector2(12, 3)], [Vector2(12, -3), Vector2(12, -8)],
]
const FENCE_LONG := 2.5

## [walls of the house, trim, door, roof, yard wall, wooden lengths]
const PAINT := {
	&"farmhouse": [P.CREAM, P.WHITE, P.BRICK, P.BRICK_DARK, P.TIMBER_DARK, P.TIMBER],
	&"watchtower": [P.TIMBER_LIGHT, P.CREAM, P.GREEN, P.GREEN, P.TIMBER_DARK, P.TIMBER],
	&"mesa_bunker": [P.ADOBE, P.CONCRETE, P.STEEL_DARK, P.CONCRETE_DARK, P.CONCRETE, P.TIMBER_LIGHT],
	&"harbor_warehouse": [P.STEEL, P.NAVY, P.NAVY, P.SLATE, P.STEEL_DARK, P.TIMBER],
	&"lumber_mill": [P.TIMBER, P.CREAM, P.TEAL, P.CHARCOAL, P.TIMBER_DARK, P.TIMBER_LIGHT],
}


## The wooden lengths as single fences: [from, to, last of its row].
static func fence_parts() -> Array[Array]:
	var found: Array[Array] = []
	for row in FENCES:
		var from: Vector2 = row[0]
		var to: Vector2 = row[1]
		var count := roundi(from.distance_to(to) / FENCE_LONG)
		for k in count:
			found.append([from.lerp(to, float(k) / count), from.lerp(to, float(k + 1) / count), k == count - 1])
	return found


## Where the yard of one lies, in world metres.
static func frame_of(field: WorldField, site: Dictionary) -> Transform3D:
	var place: Dictionary = field.poi(site["pad"])
	var x: float = place["x"] + site["at"].x
	var z: float = place["z"] + site["at"].y
	return Transform3D(Basis(Vector3.UP, deg_to_rad(site["yaw"])), Vector3(x, field.height_at(x, z), z))


## All of its walls and what hangs in them, round the middle of its yard.
static func build(field: WorldField, site: Dictionary) -> PoiBuilder:
	var at := frame_of(field, site).origin
	var b := PoiBuilder.new(field, {"id": site["id"], "x": at.x, "z": at.z, "height": at.y})
	b.push(0, 0, 0, site["yaw"])
	draw(b, site["id"])
	b.pop()
	return b


static func on_ground(frame: Transform3D, spot: Vector2) -> Vector3:
	var at := frame * Vector3(spot.x, 0, spot.y)
	return Vector3(at.x, Places.height_at(at.x, at.z), at.z)


static func draw(b: PoiBuilder, id: StringName) -> void:
	var paint: Array = PAINT[id]
	b.group(&"Ramparts")
	for row in RAMPARTS:
		_rampart(b, row[0], row[1], paint[4], id)
	for way: float in [-1.0, 1.0]:
		_gatepost(b, way * 2.85, paint[4])
	b.group(&"House")
	b.footing(ROOM.grow(0.25), FLOOR, P.CONCRETE)
	b.push(ROOM.get_center().x, FLOOR, ROOM.get_center().y)
	var side := [PoiParts.clear_window(0.6, 1.15, 1.6, 1.1)]
	PoiParts.walls(b, ROOM.size.x, ROOM.size.y, TALL, paint[0],
		[PoiParts.clear_window(-3.1, 1.0, 1.7, 1.25), PoiParts.doorway(0.0, 1.4, 2.35, paint[2]), PoiParts.clear_window(3.1, 1.0, 1.7, 1.25)],
		[], side, side, paint[1])
	b.push(0, TALL, 0)
	if id == &"mesa_bunker" or id == &"harbor_warehouse":
		PoiParts.parapet(b, ROOM.size.x, ROOM.size.y, 0.9, paint[0], paint[3])
	else:
		PoiParts.gable(b, ROOM.size.x, ROOM.size.y, 2.1, paint[3], paint[0], paint[1])
	b.pop()
	b.pop()
	b.group(&"Yard")
	_sandbags(b, Vector3(-4.6, 0, 8.6), 0.0)
	_sandbags(b, Vector3(4.6, 0, 8.6), 0.0)
	match id:
		&"farmhouse":
			_draw_farm(b)
		&"watchtower":
			_draw_tower(b)
		&"mesa_bunker":
			_draw_mast(b)
		&"harbor_warehouse":
			_draw_cargo(b)
		&"lumber_mill":
			_draw_mill(b)


static func _rampart(b: PoiBuilder, from: Vector2, to: Vector2, tint: Color, id: StringName) -> void:
	var middle := (from + to) * 0.5
	var long := from.distance_to(to)
	var flat := absf(to.x - from.x) > absf(to.y - from.y)
	b.push(middle.x, 0, middle.y, 0.0 if flat else 90.0)
	b.block(Vector3(0, WALL_TALL * 0.5 - 0.25, 0), Vector3(long + 0.24, WALL_TALL + 0.5, 0.26), tint)
	var was := b.use(Tier.DETAIL)
	b.box(Vector3(0, WALL_TALL + 0.04, 0), Vector3(long + 0.3, 0.1, 0.4), tint.lightened(0.12))
	var posts := maxi(roundi(long / 1.5), 1)
	for k in posts + 1:
		var x := lerpf(-long * 0.5, long * 0.5, float(k) / posts)
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(x, WALL_TALL * 0.5, way * 0.17), Vector3(0.16, WALL_TALL, 0.1), tint.darkened(0.18))
	# What has been patched since: a sheet of whatever was lying about.
	b.box(Vector3(-long * 0.12, 1.0, 0.15), Vector3(minf(1.3, long * 0.6), 0.95, 0.05), P.RUST if id != &"mesa_bunker" else P.STEEL_DARK, Basis(Vector3.BACK, 0.05))
	b.box(Vector3(long * 0.2, 1.35, -0.15), Vector3(minf(1.1, long * 0.5), 0.6, 0.05), P.STEEL_DARK, Basis(Vector3.BACK, -0.07))
	b.use(was)
	b.pop()


static func _gatepost(b: PoiBuilder, x: float, tint: Color) -> void:
	b.block(Vector3(x, 1.3, HALF.y), Vector3(0.34, 3.2, 0.34), tint.darkened(0.1))
	b.box(Vector3(x, 2.95, HALF.y), Vector3(0.46, 0.12, 0.46), P.MUSTARD)


static func _sandbags(b: PoiBuilder, at: Vector3, yaw: float) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.solid_box(Vector3(0, 0.42, 0), Vector3(2.5, 0.84, 0.6))
	for row in 3:
		for k in 5 - row:
			b.box(Vector3((k - (4 - row) * 0.5) * 0.5, 0.14 + row * 0.27, 0), Vector3(0.48, 0.25, 0.54), P.SAND.darkened(0.12 + 0.07 * ((k + row) % 3)), Basis(Vector3.UP, 0.06 * ((k + row) % 3 - 1)))
	b.pop()


static func _draw_farm(b: PoiBuilder) -> void:
	b.drum(Vector3(8.4, -0.3, 5.8), 1.7, 6.2, P.STEEL, 14)
	b.turned([Vector2(1.85, 5.9), Vector2(0.3, 7.1), Vector2(0, 7.1)], 14, [P.BRICK], Vector3(8.4, 0, 5.8))
	var was := b.use(Tier.DETAIL)
	for k in 5:
		b.turned([Vector2(1.7, k * 1.15 + 0.6), Vector2(1.76, k * 1.15 + 0.6), Vector2(1.76, k * 1.15 + 0.72), Vector2(1.7, k * 1.15 + 0.72)], 14, [P.STEEL_DARK], Vector3(8.4, 0, 5.8))
	b.use(was)
	for spot: Vector3 in [Vector3(8.0, 0.42, -7.4), Vector3(8.0, 0.42, -8.8), Vector3(8.0, 1.22, -8.1)]:
		b.block(spot, Vector3(1.5, 0.84, 1.1), P.MUSTARD.darkened(0.16))
		b.box(spot, Vector3(0.1, 0.87, 1.13), P.TIMBER_DARK)


static func _draw_tower(b: PoiBuilder) -> void:
	b.push(TOWER.x, 0, TOWER.z)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.bar(Vector3(x * 1.75, -0.5, z * 1.75), Vector3(x * 1.45, TOWER.y, z * 1.45), 0.24, 0.24, P.TIMBER_DARK, true)
	for k in 3:
		var y := 0.6 + k * 2.4
		for turn in 4:
			b.push(0, 0, 0, turn * 90.0)
			b.bar(Vector3(-1.65, y, 1.62), Vector3(1.6, y + 2.1, 1.55), 0.1, 0.14, P.TIMBER)
			b.pop()
	b.block(Vector3(0, TOWER.y - 0.1, 0), Vector3(3.9, 0.2, 3.9), P.TIMBER_LIGHT)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.block(Vector3(x * 1.8, TOWER.y + 1.2, z * 1.8), Vector3(0.16, 2.4, 0.16), P.TIMBER_DARK)
	# Breast-high boards all round, but for the way in from the ladder.
	b.block(Vector3(1.85, TOWER.y + 0.5, 0), Vector3(0.1, 1.0, 3.6), P.TIMBER)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(0, TOWER.y + 0.5, way * 1.85), Vector3(3.6, 1.0, 0.1), P.TIMBER)
		b.block(Vector3(-1.85, TOWER.y + 0.5, way * 1.22), Vector3(0.1, 1.0, 1.16), P.TIMBER)
	b.push(0, TOWER.y + 2.4, 0)
	PoiParts.hip(b, 3.9, 3.9, 1.2, P.GREEN, P.CREAM, 0.3)
	b.pop()
	b.pop()


static func _draw_mast(b: PoiBuilder) -> void:
	b.push(8.4, 0, 5.8)
	b.block(Vector3(0, 0.1, 0), Vector3(2.4, 0.8, 2.4), P.CONCRETE)
	for turn in 3:
		var foot := Basis(Vector3.UP, turn * TAU / 3.0) * Vector3(0, 0, 0.75)
		b.bar(foot + Vector3.UP * 0.4, foot * 0.35 + Vector3.UP * 15.0, 0.12, 0.12, P.STEEL_DARK, true)
	for k in 11:
		var y := 1.2 + k * 1.25
		var reach := lerpf(0.75, 0.27, y / 15.0)
		for turn in 3:
			b.bar(Basis(Vector3.UP, turn * TAU / 3.0) * Vector3(0, 0, reach) + Vector3.UP * y, Basis(Vector3.UP, (turn + 1) * TAU / 3.0) * Vector3(0, 0, reach * 0.95) + Vector3.UP * (y + 0.7), 0.06, 0.06, P.BRICK if k % 2 else P.WHITE)
	b.turned([Vector2(0, 0), Vector2(0.9, 0.42), Vector2(0.96, 0.42), Vector2(0.1, -0.1)], 14, [P.WHITE], Vector3(0.35, 11.0, 0.4), Basis(Vector3.RIGHT, deg_to_rad(70)))
	b.pop()


static func _draw_cargo(b: PoiBuilder) -> void:
	var stack: Array[Array] = [[Vector3(8.7, 1.2, 5.5), P.RUST], [Vector3(8.1, 1.2, -8.0), P.TEAL]]
	for row in stack:
		var at: Vector3 = row[0]
		var tint: Color = row[1]
		b.block(at, Vector3(2.3, 2.4, 5.0), tint)
		var was := b.use(Tier.DETAIL)
		for k in 9:
			for way: float in [-1.0, 1.0]:
				b.box(at + Vector3(way * 1.17, 0, -2.2 + k * 0.55), Vector3(0.06, 2.1, 0.2), tint.darkened(0.14))
		b.box(at + Vector3(0, 0, 2.53), Vector3(0.08, 2.2, 0.06), P.CHARCOAL)
		b.use(was)
	for spot: Vector3 in [Vector3(6.4, 0.45, 8.2), Vector3(-6.2, 0.45, 1.2)]:
		b.block(spot, Vector3(1.0, 0.9, 1.0), P.TIMBER)
		b.box(spot, Vector3(1.05, 0.12, 1.05), P.TIMBER_DARK)


static func _draw_mill(b: PoiBuilder) -> void:
	for row in 3:
		for k in 4 - row:
			var at := Vector3(8.6 + (k - (3 - row) * 0.5) * 0.74, 0.36 + row * 0.62, 5.6)
			b.turned([Vector2(0, -2.4), Vector2(0.36, -2.4), Vector2(0.36, 2.4), Vector2(0, 2.4)], 10, [P.TIMBER_LIGHT, P.TIMBER_DARK, P.TIMBER_LIGHT], at, Basis(Vector3.RIGHT, PI * 0.5))
	b.solid_box(Vector3(8.6, 0.9, 5.6), Vector3(2.9, 1.8, 4.8))
	# The saw bench.
	b.block(Vector3(8.2, 0.45, -8.0), Vector3(1.3, 0.9, 3.4), P.TIMBER)
	b.turned([Vector2(0, -0.02), Vector2(0.62, -0.02), Vector2(0.62, 0.02), Vector2(0, 0.02)], 18, [P.STEEL], Vector3(8.2, 1.0, -8.0), Basis(Vector3.BACK, PI * 0.5))
	b.box(Vector3(7.75, 1.02, -7.2), Vector3(0.3, 0.22, 2.4), P.TIMBER_LIGHT)
