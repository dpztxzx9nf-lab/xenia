extends RefCounted
## What people and floods have left in the corners of the storm drains' chambers. All of it is
## small, stands clear of the ladders, the tunnels and the crates that can be searched, and is
## solid where it would stop a step.
##
## The space is that of drain_sites.gd. A server asks for the solids alone.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Insides := preload("res://scripts/world_gen/poi/poi_insides.gd")
const Hangars := preload("res://scripts/world_gen/poi/poi_hangars.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

enum Thing { CAMP, SANDBAGS, PIPES, SACKS, TIRES, RUBBLE, BARRIER }

const BRICKS := Color("a0705a")
const SACKING := Color("b9a27c")
const CAST := Color("9a9a92")

## Which corner of which chamber: the signs of its x and z.
const PLACES: Array[Array] = [
	[&"central", 1, 1, Thing.CAMP], [&"central", 1, -1, Thing.SANDBAGS], [&"central", -1, 1, Thing.PIPES],
	[&"north", -1, -1, Thing.TIRES], [&"north", -1, 1, Thing.SANDBAGS],
	[&"east", -1, 1, Thing.SACKS], [&"east", -1, -1, Thing.BARRIER],
	[&"south", 1, 1, Thing.PIPES], [&"south", -1, -1, Thing.RUBBLE],
	[&"overflow", -1, 1, Thing.SANDBAGS], [&"overflow", -1, -1, Thing.RUBBLE],
	[&"main_street", -1, -1, Thing.SACKS], [&"camp", -1, 1, Thing.CAMP], [&"fire_lookout", 1, 1, Thing.TIRES],
	[&"airfield", 1, 1, Thing.PIPES], [&"desert_rose_motel", 1, -1, Thing.CAMP], [&"kelp_bay_port", -1, 1, Thing.SANDBAGS],
	[&"lighthouse", -1, 1, Thing.RUBBLE], [&"timber_lodge", -1, -1, Thing.SACKS],
]


## One builder for each chamber that has something in it.
static func furnish(what: int) -> Dictionary[StringName, PoiBuilder]:
	var made: Dictionary[StringName, PoiBuilder] = {}
	for row in PLACES:
		var id: StringName = row[0]
		if not made.has(id):
			made[id] = PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0}, what)
			made[id].use(PoiBuilder.Tier.DETAIL)
			made[id].clad(Surface.Kind.PLAIN)
		var b := made[id]
		var room := Sites.ROOMS[id]
		var out := Vector2(row[1], row[2])
		var corner: Vector2 = room["at"] + out * float(room["half"])
		# Turned so that the room lies towards +x and +z of the corner.
		var yaw: float = {Vector2(-1, -1): 0.0, Vector2(-1, 1): 90.0, Vector2(1, 1): 180.0, Vector2(1, -1): 270.0}[out]
		b.push(corner.x, 0.0, corner.y, yaw)
		match row[3]:
			Thing.CAMP: _camp(b)
			Thing.SANDBAGS: _sandbags(b)
			Thing.PIPES: _pipes(b)
			Thing.SACKS: _sacks(b)
			Thing.TIRES: Hangars._tires(b, 1.35, 1.55)
			Thing.RUBBLE: _rubble(b)
			Thing.BARRIER: _barrier(b)
		b.pop()
	return made


## Someone slept here: a mat and a blanket on cardboard, a ring of cans and a storm lantern.
static func _camp(b: PoiBuilder) -> void:
	b.box(Vector3(1.35, 0.012, 0.7), Vector3(2.3, 0.024, 1.1), Color("b08a5c"))
	b.box(Vector3(1.4, 0.07, 0.65), Vector3(1.95, 0.09, 0.75), P.NAVY)
	b.box(Vector3(1.75, 0.13, 0.66), Vector3(1.25, 0.05, 0.82), P.RED)
	b.box(Vector3(1.15, 0.135, 0.66), Vector3(0.12, 0.06, 0.82), P.CREAM)
	Insides._puffed(b, Vector3(0.68, 0.11, 0.64), Vector3(0.36, 0.14, 0.56), P.CREAM)
	Insides._puffed(b, Vector3(0.42, 0.0, 1.62), Vector3(0.5, 0.52, 0.42), P.GREEN)
	b.box(Vector3(0.68, 0.24, 1.62), Vector3(0.1, 0.24, 0.3), P.GREEN.darkened(0.2))
	for k in 5:
		b.turned([Vector2(0.036, 0), Vector2(0.036, 0.1), Vector2(0, 0.1)], 8, [[P.STEEL, P.RED, P.MUSTARD][k % 3]], Vector3(1.5 + 0.17 * k, 0.0, 1.42 + 0.12 * (k % 2)))
	var foot := Vector3(1.12, 0, 1.45)
	b.turned([Vector2(0.075, 0), Vector2(0.08, 0.05), Vector2(0.05, 0.07)], 10, [P.TEAL], foot)
	b.turned([Vector2(0.05, 0.07), Vector2(0.062, 0.13), Vector2(0.045, 0.2)], 10, [Color("dfeaec")], foot)
	b.turned([Vector2(0.06, 0.2), Vector2(0.05, 0.25), Vector2(0, 0.27)], 10, [P.TEAL], foot)
	b.solid_box(Vector3(0.42, 0.26, 1.62), Vector3(0.46, 0.52, 0.4))


## Bags against a flood that came anyway, along both walls.
static func _sandbags(b: PoiBuilder) -> void:
	for wing in 2:
		var turn := Basis(Vector3.UP, 0.0 if wing == 0 else -PI * 0.5)
		for row in 3:
			for k in 4 - row:
				var along := 0.55 + k * 0.56 + row * 0.28 + (0.0 if wing == 0 else 0.42)
				Insides._puffed(b, turn * Vector3(along, row * 0.19, 0.36 if wing == 0 else -0.36), Vector3(0.58, 0.21, 0.4), SACKING.darkened(0.05 * ((k + row * 2 + wing) % 3)), turn * Basis(Vector3.UP, 0.08 * ((k + row) % 3 - 1)))
	b.solid_box(Vector3(1.3, 0.25, 0.36), Vector3(2.1, 0.5, 0.42))
	b.solid_box(Vector3(0.36, 0.25, 1.7), Vector3(0.42, 0.5, 2.1))


## Lengths of drain pipe that were never laid, chocked against the wall.
static func _pipes(b: PoiBuilder) -> void:
	for spot: Vector2 in [Vector2(0.36, 0.32), Vector2(0.98, 0.32), Vector2(0.67, 0.86)]:
		var place := Vector3(0.35, spot.y, spot.x)
		var ring: Array[Vector2] = [Vector2(0.235, 0), Vector2(0.3, 0), Vector2(0.3, 2.3), Vector2(0.235, 2.3), Vector2(0.235, 0)]
		b.turned(ring, 14, [CAST.darkened(0.08)], place, Basis(Vector3.BACK, -PI * 0.5))
		b.turned([Vector2(0.3, 2.06), Vector2(0.335, 2.1), Vector2(0.335, 2.3), Vector2(0.3, 2.3)] as Array[Vector2], 14, [CAST], place, Basis(Vector3.BACK, -PI * 0.5))
	for x: float in [0.8, 2.1]:
		b.box(Vector3(x, 0.02, 0.7), Vector3(0.1, 0.05, 1.5), P.TIMBER_DARK)
		b.box(Vector3(x, 0.09, 1.38), Vector3(0.1, 0.14, 0.12), P.TIMBER_DARK)
	b.solid_box(Vector3(1.5, 0.32, 0.67), Vector3(2.3, 0.64, 1.3))
	b.solid_box(Vector3(1.5, 0.86, 0.67), Vector3(2.3, 0.6, 0.6))


## Cement on a pallet, set hard long ago.
static func _sacks(b: PoiBuilder) -> void:
	Insides.pallet(b, Vector3(0.95, 0, 0.85))
	for row in 3:
		for k in (4 if row < 2 else 2):
			var turn := Basis(Vector3.UP, PI * 0.5 * (row % 2) + 0.05 * (k - 1))
			var spot := Vector3(0.95, 0.14 + row * 0.15, 0.85) + turn * Vector3(0.29 * (1 if k % 2 else -1), 0, 0.24 * (1 if k < 2 else -1))
			Insides._puffed(b, spot, Vector3(0.56, 0.16, 0.44), Color("c6bda8").darkened(0.06 * ((k + row) % 3)), turn)
	b.solid_box(Vector3(0.95, 0.3, 0.85), Vector3(1.2, 0.6, 1.0))
	# A shovel leans in the corner.
	b.bar(Vector3(0.12, 1.45, 0.3), Vector3(0.34, 0.3, 0.26), 0.035, 0.035, P.TIMBER_LIGHT)
	b.box(Vector3(0.37, 0.15, 0.25), Vector3(0.03, 0.32, 0.22), P.STEEL_DARK, Basis(Vector3.BACK, 0.18))


## Bricks and lumps of the vault that have come down.
static func _rubble(b: PoiBuilder) -> void:
	for k in 9:
		var turn := fposmod(k * 0.381, 1.0) * PI * 0.5
		var far := 0.35 + 0.95 * fposmod(k * 0.618, 1.0)
		var big := 0.42 - 0.2 * far
		b.boulder(Vector3(0.25 + cos(turn) * far, 0.1 * big, 0.25 + sin(turn) * far), Vector3(big, big * 0.75, big), CAST.darkened(0.12), CAST, k + 5, 0)
	for k in 16:
		var turn := fposmod(k * 0.733, 1.0) * PI * 0.5
		var far := 0.6 + 1.15 * fposmod(k * 0.271, 1.0)
		b.box(Vector3(0.2 + cos(turn) * far, 0.035, 0.2 + sin(turn) * far), Vector3(0.22, 0.07, 0.105), BRICKS.darkened(0.1 * (k % 3)), Basis(Vector3.UP, k * 1.3))
	b.solid_box(Vector3(0.6, 0.18, 0.6), Vector3(1.0, 0.36, 1.0))


## A road barrier and three cones, put away and forgotten.
static func _barrier(b: PoiBuilder) -> void:
	b.push(1.35, 0, 0.42, 0)
	for side: float in [-1.0, 1.0]:
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(side * 0.75, 0, way * 0.26), Vector3(side * 0.75, 1.0, way * 0.03), 0.05, 0.07, P.TIMBER)
	for y: float in [0.86, 0.5]:
		var from := -0.9
		for k in 6:
			b.box(Vector3(from + 0.15 + k * 0.3, y, 0.09 if y > 0.6 else 0.16), Vector3(0.3, 0.2, 0.03), P.ORANGE if k % 2 else P.WHITE)
	b.solid_box(Vector3(0, 0.5, 0), Vector3(1.8, 1.0, 0.4))
	b.pop()
	for spot: Vector2 in [Vector2(0.4, 1.3), Vector2(0.45, 1.95), Vector2(1.05, 1.5)]:
		b.box(Vector3(spot.x, 0.02, spot.y), Vector3(0.38, 0.04, 0.38), P.CHARCOAL)
		b.turned([Vector2(0.14, 0.04), Vector2(0.1, 0.24), Vector2(0.076, 0.4), Vector2(0.035, 0.66), Vector2(0, 0.66)] as Array[Vector2], 12, [P.ORANGE, P.WHITE, P.ORANGE, P.ORANGE], Vector3(spot.x, 0, spot.y))
