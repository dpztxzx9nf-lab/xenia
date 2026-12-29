extends RefCounted
## The concrete of the storm drains: arched tunnels with ribs, a trough of water between two
## walkways and pipes along the walls, vaulted junction chambers, and the ladder shafts of the
## landings. Every floor, wall and vault is drawn and made solid by the same call, so what
## can be seen is what can be stood on.
##
## All of it is in the space of drain_sites.gd.

const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Dress := preload("res://scripts/world_gen/storm_drains/drain_dress.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const CONCRETE := Color("9A9A92")
const VAULT := Color("A0705A")  # Brick, over walls of cast concrete.
const RIB := Color("77787A")
const WALK := Color("85857F")
const SHAFT := Color("8C8D88")
const TRAY := Color("4F5B59")
const DAMP := Color("5D6864")
const RUST := Color("9A4E2C")
const RUST_DARK := Color("6E3A24")
const STEEL := Color("78838C")
const STEEL_DARK := Color("3A424A")
const HAZARD := Color("E2A92A")
const KINDS: Dictionary[Color, int] = {
	VAULT: Surface.Kind.BRICK, WALK: Surface.Kind.SLABS,
	RUST: Surface.Kind.STEEL, RUST_DARK: Surface.Kind.STEEL, STEEL: Surface.Kind.STEEL, STEEL_DARK: Surface.Kind.STEEL,
}
const HALF := Sites.HALF
const THICK := 0.4
## A solid floor lies this far under the one that is drawn, because the player walks on the
## exact plane from drain_sites.gd and would catch on a second one at the same height.
const SUNK := 0.015
const RIB_EVERY := 6.0
const WATER_AT := -0.13
const SEEN_FROM := 210.0  # To the end of the longest straight, or the land outside shows through.
const THINGS_SEEN := 45.0
const BLACK := Color("14181A")
const BAR_EVERY := 0.11  # The bars of the gratings.

var kit: Kit
var solids: Array[PackedVector3Array] = []
var frame := Transform3D.IDENTITY


## Draws into a kit if there is one, and notes every solid.
func _init(draw: bool) -> void:
	if draw:
		kit = Kit.new()
		kit.ground_shade = false
		kit.kinds = KINDS
	for i in Sites.runs().size():
		_batch("run_%d" % i)
		_tunnel(Sites.runs()[i])
	for id in Sites.ROOMS:
		_batch("room_%s" % id)
		_chamber(id)


func body() -> StaticBody3D:
	var made := StaticBody3D.new()
	made.name = "DrainConcrete"
	made.collision_layer = 1
	made.collision_mask = 0
	made.set_meta(&"surface", "stone")
	for points in solids:
		var hull := ConvexPolygonShape3D.new()
		hull.points = points
		var shape := CollisionShape3D.new()
		shape.shape = hull
		made.add_child(shape)
	var things := Dress.furnish(PoiBuilder.SOLID)
	for id: StringName in things:
		for piece in things[id].solids:
			var holder := CollisionShape3D.new()
			holder.shape = PoiStreamer.shape_of(piece)
			holder.transform = piece["xf"]
			made.add_child(holder)
	return made


func commit(into: Node3D) -> void:
	var parts := kit.commit(into, Surface.painted())
	for part: String in parts:
		parts[part].visibility_range_end = SEEN_FROM
	var things := Dress.furnish(PoiBuilder.DRAW_DETAIL)
	for id: StringName in things:
		var shown := PoiStreamer._make_tier(things[id], PoiBuilder.DRAW_DETAIL)
		shown.name = "Things_%s" % id
		for piece: GeometryInstance3D in shown.get_children():
			piece.visibility_range_end = THINGS_SEEN
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		into.add_child(shown)


func _batch(named: String) -> void:
	if kit:
		kit.batch = named


func _stand_in(where: Transform3D) -> void:
	frame = where
	if kit:
		kit.frame = where


# One face, drawn from the side that `facing` points to and solid behind it.
func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, tint: Color, sunk := 0.0) -> void:
	if kit:
		kit.quad(a, b, c, d, facing, tint)
	var hull := PackedVector3Array()
	for corner: Vector3 in [a, b, c, d]:
		hull.append(frame * (corner - facing * sunk))
		hull.append(frame * (corner - facing * (THICK + sunk)))
	solids.append(hull)


func _floor(x0: float, x1: float, z0: float, z1: float, tint: Color, y := 0.0) -> void:
	_face(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, tint, SUNK)


# Something to look at that nobody can walk into.
func _box(at: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	if kit:
		kit.box(at, size, tint, turn, 0.0)


func _tube(a: Vector3, b: Vector3, radius: float, tint: Color, sides := 10) -> void:
	if kit:
		kit.tube(a, b, radius, tint, sides)


# A wall in the plane z = 0 of the frame, seen from +z. Holes are [from, to, top], in order.
func _wall(from: float, to: float, tall: float, holes: Array, tint: Color) -> void:
	var at := from
	for hole: Array in holes + [[to, to, 0.0]]:
		if hole[0] - at > 0.01:
			_face(Vector3(at, 0, 0), Vector3(hole[0], 0, 0), Vector3(hole[0], tall, 0), Vector3(at, tall, 0), Vector3.BACK, tint)
			_box(Vector3((at + hole[0]) * 0.5, 0.2, 0.012), Vector3(hole[0] - at, 0.4, 0.024), DAMP)
		if hole[2] > 0.0 and tall - hole[2] > 0.01:
			_face(Vector3(hole[0], hole[2], 0), Vector3(hole[1], hole[2], 0), Vector3(hole[1], tall, 0), Vector3(hole[0], tall, 0), Vector3.BACK, tint)
		at = hole[1]


# A recess behind such a wall: its floor, back and sides, and a roof unless it is a shaft.
func _recess(middle: float, size: Vector3, tint: Color, roof := true) -> void:
	var x0 := middle - size.x * 0.5
	var x1 := middle + size.x * 0.5
	var z := -size.z
	_floor(x0, x1, z, 0.0, WALK)
	_face(Vector3(x0, 0, z), Vector3(x1, 0, z), Vector3(x1, size.y, z), Vector3(x0, size.y, z), Vector3.BACK, tint)
	_face(Vector3(x0, 0, z), Vector3(x0, 0, 0), Vector3(x0, size.y, 0), Vector3(x0, size.y, z), Vector3.RIGHT, tint)
	_face(Vector3(x1, 0, z), Vector3(x1, 0, 0), Vector3(x1, size.y, 0), Vector3(x1, size.y, z), Vector3.LEFT, tint)
	if roof:
		_face(Vector3(x0, size.y, z), Vector3(x1, size.y, z), Vector3(x1, size.y, 0), Vector3(x0, size.y, 0), Vector3.DOWN, tint)


## The arch from one wall over to the other, x and y.
static func arch() -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in Sites.FACETS + 1:
		var turn := PI * k / Sites.FACETS
		points.append(Vector2(-cos(turn) * HALF, Sites.SPRING + sin(turn) * (Sites.CROWN - Sites.SPRING)))
	return points


static func tint_of(run: Dictionary) -> Color:
	for id: StringName in [run["from"], run["to"]]:
		if Sites.is_landing(id):
			return Places.PLACES[id]["tint"]
	return HAZARD


# Tunnels

func _tunnel(run: Dictionary) -> void:
	var long: float = run["long"]
	var here := Sites.frame_of(run)
	_stand_in(here)
	var rim := Sites.RIM
	var bed := Sites.TROUGH
	var low := -Sites.DEEP
	var z0 := Sites.TRAY_FROM
	var z1 := z0 + Sites.TRAY_RAMP
	var z2 := long - z1
	var z3 := long - z0
	_floor(-rim, rim, 0.0, z0, WALK)
	_floor(-rim, rim, z3, long, WALK)
	_floor(-bed, bed, z1, z2, TRAY, low)
	var slope := Vector3(0, Sites.TRAY_RAMP, Sites.DEEP).normalized()
	_face(Vector3(-rim, 0, z0), Vector3(rim, 0, z0), Vector3(bed, low, z1), Vector3(-bed, low, z1), slope, TRAY, SUNK)
	_face(Vector3(-rim, 0, z3), Vector3(rim, 0, z3), Vector3(bed, low, z2), Vector3(-bed, low, z2), slope * Vector3(1, 1, -1), TRAY, SUNK)
	for side: float in [-1.0, 1.0]:
		_floor(minf(side * rim, side * HALF), maxf(side * rim, side * HALF), 0.0, long, WALK)
		_face(Vector3(side * rim, 0, z0), Vector3(side * rim, 0, z3), Vector3(side * bed, low, z2), Vector3(side * bed, low, z1), Vector3(-side * Sites.DEEP, Sites.LIP, 0).normalized(), TRAY, SUNK)
		_box(Vector3(side * (rim + 0.05), 0.004, long * 0.5), Vector3(0.08, 0.008, long - z0 * 2.0), HAZARD.darkened(0.25))
	var tint := tint_of(run)
	for side: float in [-1.0, 1.0]:
		# Seen from inside, along +x of the wall's own frame.
		var wall := here * Transform3D(Basis(Vector3.UP, -side * PI * 0.5), Vector3(side * HALF, 0, 0 if side > 0.0 else long))
		var holes := []
		for niche: Array in run["niches"]:
			if niche[1] == side:
				var middle: float = niche[0] if side > 0.0 else long - niche[0]
				holes.append([middle - Sites.NICHE.x * 0.5, middle + Sites.NICHE.x * 0.5, Sites.NICHE.y])
		_stand_in(wall)
		_wall(0.0, long, Sites.SPRING, holes, CONCRETE)
		for hole: Array in holes:
			_recess((hole[0] + hole[1]) * 0.5, Sites.NICHE, SHAFT)
		# A stripe in the colour of the landmark that it leads to.
		var at := 0.0
		for hole: Array in holes + [[long, long, 0.0]]:
			_box(Vector3((at + hole[0]) * 0.5, 1.28, 0.012), Vector3(hole[0] - at, 0.13, 0.024), tint)
			at = hole[1]
	_stand_in(here)
	var points := arch()
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		var inward := (b - a).orthogonal().normalized()
		if inward.dot(Vector2(0, 1.5) - a) < 0.0:
			inward = -inward
		# Each runs a little into the next, so nothing slips through where they meet.
		var over := (b - a).normalized() * 0.01
		a -= over
		b += over
		_face(Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(b.x, b.y, long), Vector3(a.x, a.y, long), Vector3(inward.x, inward.y, 0), VAULT)
	if kit == null:
		return
	var ribs := roundi(long / RIB_EVERY)
	for r in ribs + 1:
		var z := clampf(r * long / ribs, 0.18, long - 0.18)
		for k in points.size() - 1:
			var a := points[k]
			var b := points[k + 1]
			_box(Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, z) * Vector3(0.985, 0.99, 1), Vector3(a.distance_to(b) + 0.05, 0.16, 0.34), RIB, Basis(Vector3.BACK, (b - a).angle()))
		for side: float in [-1.0, 1.0]:
			if not _by_niche(run, z, side):
				_box(Vector3(side * (HALF - 0.04), Sites.SPRING * 0.5, z), Vector3(0.12, Sites.SPRING, 0.34), RIB)
	# Service pipes: an old main and a thinner one over the left walkway, a conduit on the right.
	_tube(Vector3(-2.3, 2.34, 0), Vector3(-2.3, 2.34, long), 0.13, RUST, 12)
	_tube(Vector3(-2.12, 2.62, 0), Vector3(-2.12, 2.62, long), 0.075, STEEL)
	_tube(Vector3(2.38, 2.45, 0), Vector3(2.38, 2.45, long), 0.045, STEEL_DARK, 8)
	for r in ribs:
		var z := (r + 0.5) * long / ribs
		_tube(Vector3(-2.3, 2.34, z - 0.09), Vector3(-2.3, 2.34, z + 0.09), 0.175, RUST_DARK, 12)
		_box(Vector3(-2.4, 2.46, z + 0.3), Vector3(0.36, 0.05, 0.07), STEEL_DARK)
		# Every so often a street drain empties here, and has left the wall and the walkway wet.
		var side := 1.0 if r % 2 else -1.0
		if r % 3 == 0 and not _by_niche(run, z, side):
			_outfall(side, z)
		# Rust has run down the wall under some of the joints.
		if r % 3 == 1 and not _by_niche(run, z, -1.0):
			_box(Vector3(-HALF + 0.008, 1.72, z), Vector3(0.016, 0.72, 0.16), RUST_DARK.lerp(CONCRETE, 0.35))


func _outfall(side: float, z: float) -> void:
	var mouth := Vector3(side * (HALF - 0.16), 0.62, z)
	_tube(mouth + Vector3(side * 0.16, 0, 0), mouth, 0.2, RIB, 12)
	_tube(mouth + Vector3(side * 0.02, 0, 0), mouth - Vector3(side * 0.006, 0, 0), 0.155, BLACK, 12)
	_box(Vector3(side * (HALF - 0.014), 0.22, z), Vector3(0.028, 0.44, 0.2), DAMP)
	_box(Vector3(side * (HALF + Sites.RIM) * 0.5, 0.003, z), Vector3(HALF - Sites.RIM, 0.006, 0.26), DAMP)


static func _by_niche(run: Dictionary, z: float, side: float) -> bool:
	return run["niches"].any(func(niche: Array) -> bool: return niche[1] == side and absf(z - niche[0]) < Sites.NICHE.x * 0.5 + 0.4)


# Chambers

func _chamber(id: StringName) -> void:
	var room := Sites.ROOMS[id]
	var half: float = room["half"]
	var middle := Transform3D(Basis.IDENTITY, Vector3(room["at"].x, 0, room["at"].y))
	_stand_in(middle)
	_floor(-half, half, -half, half, WALK)
	# The channels go on under steel gratings: flat bars on edge in a frame, over the dark.
	_box(Vector3(0, 0.003, 0), Vector3(2.0, 0.006, 2.0), BLACK)
	_grate(Vector2(1.0, 1.0), Transform3D.IDENTITY)
	for way in Sites.WAYS:
		if Sites.neighbour(id, way) == &"":
			continue
		var turn := Basis(Vector3.UP, atan2(way.x, way.y))
		var long := half - 1.0
		_box(turn * Vector3(0, 0.003, 1.0 + long * 0.5), Vector3(1.7, 0.006, long), BLACK, turn)
		var panels := roundi(long / 1.4)
		for k in panels:
			_grate(Vector2(0.85, long / panels * 0.5), Transform3D(turn, turn * Vector3(0, 0, 1.0 + (k + 0.5) * long / panels)))
	var shafts: Array[int] = []
	for i in Sites.entrances().size():
		if Sites.entrances()[i]["pad"] == id:
			shafts.append(i)
	for way in Sites.WAYS:
		# From inside, with +x along the wall and +z into the room.
		var wall := middle * Transform3D(Basis(Vector3.UP, atan2(-way.x, -way.y)), Vector3(way.x, 0, way.y) * half)
		_stand_in(wall)
		if Sites.neighbour(id, way) != &"":
			_mouth(half)
			continue
		var holes := []
		for i in shafts:
			if (Sites.entrances()[i]["wall"] as Vector2).is_equal_approx(way):
				holes.append([-Sites.SHAFT.x * 0.5, Sites.SHAFT.x * 0.5, Sites.SHAFT.y])
		_wall(-half, half, Sites.WALL, holes, CONCRETE)
		if not holes.is_empty():
			_shaft()
	_stand_in(middle)
	_dome(half)


# One panel of grating, `half` its width and length.
func _grate(half: Vector2, where: Transform3D) -> void:
	if kit == null:
		return
	for side: float in [-1.0, 1.0]:
		_box(where * Vector3(side * (half.x - 0.03), 0.009, 0), Vector3(0.06, 0.018, half.y * 2.0 - 0.02), STEEL, where.basis)
		_box(where * Vector3(0, 0.009, side * (half.y - 0.035)), Vector3(half.x * 2.0, 0.018, 0.05), STEEL, where.basis)
	var bars := floori((half.y * 2.0 - 0.12) / BAR_EVERY)
	for k in bars:
		_box(where * Vector3(0, 0.007, -half.y + 0.06 + (k + 0.5) * (half.y * 2.0 - 0.12) / bars), Vector3(half.x * 2.0 - 0.1, 0.014, 0.03), STEEL, where.basis)
	_box(where * Vector3(0, 0.008, 0), Vector3(0.03, 0.016, half.y * 2.0 - 0.1), STEEL, where.basis)


# The wall round the end of a tunnel: solid to the top but for the arch.
func _mouth(half: float) -> void:
	_wall(-half, half, Sites.WALL, [[-HALF, HALF, 0.0]], CONCRETE)
	var points := arch()
	for k in points.size() - 1:
		var a := points[k]
		var b := points[k + 1]
		_face(Vector3(a.x, a.y, 0), Vector3(b.x, b.y, 0), Vector3(b.x, Sites.WALL, 0), Vector3(a.x, Sites.WALL, 0), Vector3.BACK, CONCRETE)
		_box(Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0.05) * Vector3(1.03, 1.02, 1), Vector3(a.distance_to(b) + 0.08, 0.26, 0.12), RIB, Basis(Vector3.BACK, (b - a).angle()))
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * (HALF + 0.12), Sites.SPRING * 0.5, 0.05), Vector3(0.26, Sites.SPRING, 0.12), RIB)


func _dome(half: float) -> void:
	var steps := 4
	var rings: Array[Vector2] = []
	for k in steps + 1:
		var turn := deg_to_rad(76.0) * k / steps
		rings.append(Vector2(half * cos(turn), Sites.WALL + Sites.DOME * sin(turn)))
	for k in steps:
		var a := rings[k]
		var b := rings[k + 1]
		for side in 4:
			var turn := Basis(Vector3.UP, side * PI * 0.5)
			var inward := Vector3(0, -(a.x - b.x), -(b.y - a.y)).normalized()
			_face(turn * Vector3(-a.x, a.y, a.x), turn * Vector3(a.x, a.y, a.x), turn * Vector3(b.x, b.y, b.x), turn * Vector3(-b.x, b.y, b.x), turn * inward, VAULT)
			# Ribs up the four edges.
			_tube(turn * Vector3(a.x - 0.05, a.y - 0.05, a.x - 0.05), turn * Vector3(b.x - 0.05, b.y - 0.05, b.x - 0.05), 0.2, RIB, 8)
	var top := rings[steps]
	_face(Vector3(-top.x, top.y, -top.x), Vector3(top.x, top.y, -top.x), Vector3(top.x, top.y, top.x), Vector3(-top.x, top.y, top.x), Vector3.DOWN, VAULT)
	# The ribs meet in a square of beams round an iron vent.
	_tube(Vector3(0, top.y - 0.06, 0), Vector3(0, top.y, 0), 0.62, STEEL_DARK, 16)
	_tube(Vector3(0, top.y - 0.07, 0), Vector3(0, top.y, 0), 0.5, BLACK, 16)
	for k in 5:
		_box(Vector3(-0.36 + k * 0.18, top.y - 0.08, 0), Vector3(0.04, 0.04, 0.98), STEEL)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		_box(turn * Vector3(0, top.y - 0.05, top.x - 0.03), Vector3(top.x * 2.0 + 0.3, 0.38, 0.34), RIB, turn)
		_box(turn * Vector3(0, Sites.WALL, half - 0.09), Vector3(half * 2.0, 0.22, 0.18), RIB, turn)


# A ladder up to the street, in the frame of the wall that it is let into.
func _shaft() -> void:
	var size := Sites.SHAFT
	var top := Sites.SHAFT_TOP
	_recess(0.0, Vector3(size.x, top, size.z), SHAFT, false)
	# The far side of the room's own wall over the opening, and the underside of that wall.
	var x := size.x * 0.5
	_face(Vector3(-x, size.y, -THICK), Vector3(x, size.y, -THICK), Vector3(x, top, -THICK), Vector3(-x, top, -THICK), Vector3.FORWARD, SHAFT)
	_face(Vector3(-x, size.y, -THICK), Vector3(x, size.y, -THICK), Vector3(x, size.y, 0), Vector3(-x, size.y, 0), Vector3.DOWN, SHAFT)
	_face(Vector3(-size.x * 0.5, top, -size.z), Vector3(size.x * 0.5, top, -size.z), Vector3(size.x * 0.5, top, 0), Vector3(-size.x * 0.5, top, 0), Vector3.DOWN, STEEL_DARK)
	if kit == null:
		return
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 0.28, top * 0.5, -size.z + 0.2), Vector3(0.06, top, 0.08), STEEL)
		_box(Vector3(side * (size.x * 0.5 + 0.09), size.y * 0.5, 0.03), Vector3(0.18, size.y, 0.06), HAZARD)
	_box(Vector3(0, size.y + 0.09, 0.03), Vector3(size.x + 0.36, 0.18, 0.06), HAZARD)
	for k in floori(top / 0.3):
		_tube(Vector3(-0.28, 0.3 + k * 0.3, -size.z + 0.2), Vector3(0.28, 0.3 + k * 0.3, -size.z + 0.2), 0.022, STEEL, 6)
	for k in 5:
		_box(Vector3(-0.5 + k * 0.25, top - 0.32, -size.z * 0.5), Vector3(0.07, 0.08, size.z), STEEL_DARK)


# Water

## The surface in every trough, as one mesh. Its u runs along the way it flows.
static func water() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.UP)
	var part: float = -WATER_AT / Sites.DEEP
	var wide := Sites.RIM - Sites.LIP * part
	var ends := Sites.TRAY_FROM + Sites.TRAY_RAMP * part
	for run in Sites.runs():
		var frame := Sites.frame_of(run)
		var long: float = run["long"]
		var corners := [Vector3(-wide, WATER_AT, ends), Vector3(wide, WATER_AT, ends), Vector3(wide, WATER_AT, long - ends), Vector3(-wide, WATER_AT, long - ends)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			var at: Vector3 = corners[k]
			tool.set_uv(Vector2(at.z, at.x))
			tool.add_vertex(frame * at)
	return tool.commit()
