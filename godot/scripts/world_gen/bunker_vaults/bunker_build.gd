extends RefCounted
## The concrete of a bunker: a blast hood over real stairs, the generator hall and its alcove,
## the breaker room and the vault. Every wall, floor and roof that is drawn is also solid.
##
## All bunkers share one set of meshes and one list of solids, in the space of bunker_sites.gd.

const Sites := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const CONCRETE := Color("8D9089")
const CONCRETE_DARK := Color("6C716E")
const FLOOR := Color("5C615F")
const STEP := Color("777C78")
const STEEL := Color("55606A")
const STEEL_DARK := Color("363E46")
const PIPE := Color("7A5A3C")
const CABLE := Color("2B3036")
const HAZARD := Color("E2A92A")
const BLACK := Color("23272C")
const FLOOR_LIGHT := Color("696E6C")
const KINDS: Dictionary[Color, int] = {
	CONCRETE: Surface.Kind.FORMED, CONCRETE_DARK: Surface.Kind.FORMED, FLOOR: Surface.Kind.AGED, FLOOR_LIGHT: Surface.Kind.AGED,
	STEP: Surface.Kind.AGED, STEEL: Surface.Kind.STEEL, STEEL_DARK: Surface.Kind.STEEL, PIPE: Surface.Kind.STEEL,
}

const D := Sites.DEPTH
const ROOF := -Sites.DEPTH + Sites.TALL
const MID := -Sites.DEPTH + Sites.TALL * 0.5
## The solid floor lies this far under the one that is drawn, because the player walks on the
## exact plane from bunker_sites.gd and would catch on a second one at the same height.
const SUNK := 0.015
const HOOD_FRONT := 3.0
const HOOD_BACK := 1.3
const SEEN_FROM := 420.0

static var _shown: Node3D
static var _solids: Array[Dictionary] = []


## Everything that can be seen, sharing its meshes with the other bunkers.
static func shown() -> Node3D:
	if _shown == null:
		_shown = Node3D.new()
		var kit := Kit.new()
		kit.ground_shade = false
		kit.kinds = KINDS
		_shell(kit)
		_dress(kit)
		var parts := kit.commit(_shown, Surface.painted())
		for part: String in parts:
			parts[part].visibility_range_end = SEEN_FROM if part == "hood" else 90.0
	var copy := _shown.duplicate() as Node3D
	copy.name = "Shell"
	return copy


## The body all of it is solid with.
static func solid() -> StaticBody3D:
	if _solids.is_empty():
		_shell(null)
	var body := StaticBody3D.new()
	body.name = "BunkerConcrete"
	body.collision_layer = 1
	body.collision_mask = 0
	for row in _solids:
		var shape := CollisionShape3D.new()
		if row.has("points"):
			var hull := ConvexPolygonShape3D.new()
			hull.points = row["points"]
			shape.shape = hull
		else:
			var block := BoxShape3D.new()
			block.size = row["size"]
			shape.shape = block
			shape.transform = Transform3D(row["turn"], row["at"])
		body.add_child(shape)
	return body


## Let go of the shared meshes.
static func clear() -> void:
	Surface.clear()
	if _shown:
		_shown.free()
		_shown = null


# One slab: drawn when there is a kit, noted as solid when there is none.
static func _slab(kit: Kit, at: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY, sunk := 0.0) -> void:
	if kit:
		kit.box(at, size, tint, turn, 0.0)
	else:
		_solids.append({"at": at - turn.y * sunk, "size": size, "turn": turn})


# From x to x and z to z, floor to ceiling unless told otherwise.
static func _wall(kit: Kit, x0: float, x1: float, z0: float, z1: float, low := -D, high := ROOF, tint := CONCRETE) -> void:
	_slab(kit, Vector3((x0 + x1) * 0.5, (low + high) * 0.5, (z0 + z1) * 0.5), Vector3(x1 - x0, high - low, z1 - z0), tint)


static func _batch(kit: Kit, named: String) -> void:
	if kit:
		kit.batch = named


static func _shell(kit: Kit) -> void:
	var slope := atan2(D, Sites.RUN)
	var lean := Basis(Vector3.RIGHT, slope)
	var long := sqrt(D * D + Sites.RUN * Sites.RUN)
	var half := Sites.STAIR_HALF
	# The hood over the stairs.
	_batch(kit, "hood")
	for side: float in [-1.0, 1.0]:
		var profile: Array[Vector2] = [Vector2(-0.3, -0.3), Vector2(6.4, -0.3), Vector2(6.4, HOOD_BACK), Vector2(-0.3, HOOD_FRONT)]
		var inner := side * half
		var outer := side * (half + 0.4)
		if kit:
			var a: Array[Vector3] = []
			var b: Array[Vector3] = []
			for point in profile:
				a.append(Vector3(inner, point.y, point.x))
				b.append(Vector3(outer, point.y, point.x))
			kit.quad(a[0], a[1], a[2], a[3], Vector3.LEFT * side, CONCRETE)
			kit.quad(b[0], b[1], b[2], b[3], Vector3.RIGHT * side, CONCRETE)
			kit.quad(a[0], b[0], b[3], a[3], Vector3.FORWARD, CONCRETE)
		else:
			var points := PackedVector3Array()
			for point in profile:
				points.append(Vector3(inner, point.y, point.x))
				points.append(Vector3(outer, point.y, point.x))
			_solids.append({"points": points})
	var fall := atan2(HOOD_FRONT - HOOD_BACK, 6.7)
	_slab(kit, Vector3(0, (HOOD_FRONT + HOOD_BACK) * 0.5 + 0.12, 3.0), Vector3(half * 2.0 + 1.2, 0.26, 7.4), CONCRETE_DARK, Basis(Vector3.RIGHT, fall))
	_wall(kit, -half, half, 6.0, 6.4, -0.62, HOOD_BACK + 0.08)
	_wall(kit, -half, half, -0.3, 0.02, 2.6, HOOD_FRONT + 0.02)
	# Two posts that let people through but no vehicles.
	for side: float in [-1.0, 1.0]:
		_slab(kit, Vector3(side * 0.75, 0.42, -2.0), Vector3(0.2, 1.0, 0.2), HAZARD)
	# The way down.
	_batch(kit, "stairs")
	if kit == null:
		_slab(kit, Vector3(0, -D * 0.5, Sites.RUN * 0.5) - lean.y * 0.15, Vector3(half * 2.0, 0.3, long), STEP, lean, SUNK)
	else:
		var steps := 32
		for k in steps:
			var z := (k + 0.5) * Sites.RUN / steps
			kit.box(Vector3(0, Sites.ramp_at(z) - 0.2, z), Vector3(half * 2.0, 0.4, Sites.RUN / steps), STEP, Basis.IDENTITY, 0.0)
			kit.box(Vector3(0, Sites.ramp_at(z) + 0.002, z - Sites.RUN / steps * 0.5 + 0.03), Vector3(half * 2.0 - 0.2, 0.006, 0.05), HAZARD.darkened(0.25), Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		var edge := side * half
		_wall(kit, minf(edge, edge + side * 0.45), maxf(edge, edge + side * 0.45), 0.0, Sites.RUN, -D, -0.02)
	# Its roof slopes with it once it is under the ground.
	var from := 5.3
	var to := Sites.RUN + 0.25
	var along := (to - from) / cos(slope)
	_slab(kit, Vector3(0, -(from + to) * 0.5 * D / Sites.RUN + 2.9, (from + to) * 0.5) + lean.y * 0.15, Vector3(half * 2.0, 0.3, along), CONCRETE_DARK, lean)
	_wall(kit, -half - 0.45, half + 0.45, Sites.RUN, Sites.RUN + 0.2, ROOF - 0.35, ROOF + 0.2)
	# The hall and the alcove with the generator.
	_batch(kit, "hall")
	_slab(kit, Vector3(1.75, -D - 0.2, 19.1), Vector3(7.6, 0.4, 15.8), FLOOR, Basis.IDENTITY, SUNK)
	_slab(kit, Vector3(1.75, ROOF + 0.15, 19.1), Vector3(7.6, 0.3, 15.8), CONCRETE_DARK)
	_wall(kit, -2.1, -1.8, Sites.RUN, 27.0)
	_wall(kit, 1.8, 2.1, Sites.RUN, 16.0)
	_wall(kit, 1.8, 2.1, 21.0, 27.0)
	_wall(kit, 5.4, 5.7, 15.7, 21.3)
	_wall(kit, 2.1, 5.4, 15.7, 16.0)
	_wall(kit, 2.1, 5.4, 21.0, 21.3)
	_wall(kit, 1.8, 2.05, 16.0, 21.0, ROOF - 0.4, ROOF, CONCRETE_DARK)
	# The breaker room.
	_batch(kit, "room")
	_slab(kit, Vector3(0, -D - 0.2, 31.0), Vector3(10.6, 0.4, 8.6), FLOOR, Basis.IDENTITY, SUNK)
	_slab(kit, Vector3(0, ROOF + 0.15, 31.0), Vector3(10.6, 0.3, 8.6), CONCRETE_DARK)
	_wall(kit, -5.3, -1.1, 26.7, 27.0)
	_wall(kit, 1.1, 5.3, 26.7, 27.0)
	_wall(kit, -1.1, 1.1, 26.7, 27.0, -D + 2.5)
	_wall(kit, -5.3, -5.0, 27.0, 35.0)
	_wall(kit, 5.0, 5.3, 27.0, 35.0)
	# The wall the vault door closes, thicker than any other.
	_batch(kit, "vault")
	_wall(kit, -5.3, -1.3, 35.0, 35.6, -D, ROOF, STEEL)
	_wall(kit, 1.3, 5.3, 35.0, 35.6, -D, ROOF, STEEL)
	_wall(kit, -1.3, 1.3, 35.0, 35.6, -D + 2.6, ROOF, STEEL)
	_slab(kit, Vector3(0, -D - 0.2, 39.8), Vector3(10.6, 0.4, 9.0), FLOOR_LIGHT, Basis.IDENTITY, SUNK)
	_slab(kit, Vector3(0, ROOF + 0.15, 39.8), Vector3(10.6, 0.3, 9.0), CONCRETE_DARK)
	_wall(kit, -5.3, -5.0, 35.6, 44.3)
	_wall(kit, 5.0, 5.3, 35.6, 44.3)
	_wall(kit, -5.0, 5.0, 44.0, 44.3)


# What lies flat against the walls and needs no solid of its own.
static func _dress(kit: Kit) -> void:
	var flat := Basis.IDENTITY
	kit.batch = "hood"
	# The rail the blast doors run on, and hazard paint round the mouth.
	kit.box(Vector3(0, 2.72, -0.46), Vector3(6.5, 0.14, 0.2), STEEL_DARK, flat, 0.0)
	kit.box(Vector3(0, 0.02, -0.46), Vector3(6.5, 0.04, 0.24), STEEL_DARK, flat, 0.0)
	for side: float in [-1.0, 1.0]:
		for k in 6:
			kit.box(Vector3(side * 1.7, 0.22 + k * 0.44, -0.312), Vector3(0.36, 0.2, 0.024), HAZARD if k % 2 == 0 else BLACK, flat, 0.0)
		kit.box(Vector3(side * 3.15, 1.36, -0.46), Vector3(0.1, 2.72, 0.2), STEEL_DARK, flat, 0.0)
		kit.box(Vector3(side * 1.94, 0.9, 3.2), Vector3(0.08, 0.12, 5.6), CONCRETE_DARK, flat, 0.0)
	kit.batch = "stairs"
	for side: float in [-1.0, 1.0]:
		var top := Vector3(side * 1.42, 0.95, 0.4)
		kit.tube(top, top + Vector3(0, -D * 10.4 / Sites.RUN, 10.4), 0.028, HAZARD, 8)
		for k in 5:
			var at := top + Vector3(0, -D / Sites.RUN, 1.0) * (0.6 + k * 2.3)
			kit.tube(at, at + Vector3(side * 0.09, 0, 0), 0.018, STEEL_DARK, 6)
	kit.batch = "hall"
	for z: float in [12.6, 15.4, 22.0, 24.6]:
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 1.76, MID, z), Vector3(0.1, 3.2, 0.24), CONCRETE_DARK, flat, 0.0)
		kit.box(Vector3(0, ROOF - 0.07, z), Vector3(3.6, 0.14, 0.24), CONCRETE_DARK, flat, 0.0)
	for row: Array in [[ROOF - 0.32, 0.07, PIPE], [ROOF - 0.52, 0.045, STEEL], [ROOF - 0.66, 0.03, CABLE]]:
		kit.tube(Vector3(-1.66, row[0], 11.4), Vector3(-1.66, row[0], 26.7), row[1], row[2], 8)
	kit.tube(Vector3(4.1, ROOF - 0.2, 16.0), Vector3(-1.66, ROOF - 0.2, 16.0), 0.05, CABLE, 8)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 1.45, -D + 0.004, 19.1), Vector3(0.09, 0.008, 15.4), HAZARD.darkened(0.2), flat, 0.0)
	kit.batch = "room"
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 4.92, ROOF - 0.3, 27.0), Vector3(side * 4.92, ROOF - 0.3, 35.0), 0.06, CABLE, 8)
		kit.tube(Vector3(side * 4.92, ROOF - 0.3, 31.0), Vector3(side * 4.92, -D + 1.9, 31.0), 0.05, CABLE, 8)
		for z: float in [28.6, 33.4]:
			kit.box(Vector3(side * 4.95, MID, z), Vector3(0.1, 3.2, 0.3), CONCRETE_DARK, flat, 0.0)
	for k in 9:
		kit.box(Vector3(-1.6 + k * 0.4, -D + 0.004, 33.9), Vector3(0.2, 0.008, 0.6), HAZARD if k % 2 == 0 else BLACK, flat, 0.0)
	kit.batch = "vault"
	for k in 2:
		var way := k * 2.0 - 1.0
		kit.box(Vector3(way * 1.24, -D + 1.3, 35.3), Vector3(0.12, 2.6, 0.62), HAZARD.darkened(0.1), flat, 0.0)
	kit.box(Vector3(-1.5, -D + 2.78, 34.76), Vector3(6.2, 0.14, 0.46), STEEL_DARK, flat, 0.0)
	for z: float in [37.6, 40.2, 42.6]:
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 4.94, MID, z), Vector3(0.12, 3.2, 0.3), STEEL, flat, 0.0)
		kit.box(Vector3(0, ROOF - 0.08, z), Vector3(10.0, 0.16, 0.3), STEEL, flat, 0.0)
	kit.box(Vector3(0, -D + 0.006, 39.8), Vector3(2.2, 0.012, 7.6), STEEL, flat, 0.0)


## Where zombies may walk: the ground round the hood and over the rooms, the stairs, and the
## rooms. One mesh whose parts share their corners, so nothing has to be joined.
static func walkways() -> NavigationMesh:
	var spots := PackedVector3Array()
	var known := {}
	var mesh := NavigationMesh.new()
	var polygons: Array[PackedInt32Array] = []
	var rows: Array[Array] = []
	# [x0, x1, z0, z1, y at z0, y at z1]
	var bars: Array[Array] = [[-14.0, -3.7], [-3.7, -1.1], [-1.1, 1.1], [1.1, 3.7], [3.7, 14.0]]
	for bar in bars:
		rows.append([bar[0], bar[1], -14.0, -1.0, 0.0, 0.0])
		rows.append([bar[0], bar[1], 7.2, 47.0, 0.0, 0.0])
	for side: Array in [bars[0], bars[4]]:
		rows.append([side[0], side[1], -1.0, 7.2, 0.0, 0.0])
	rows.append([-1.1, 1.1, -1.0, 0.0, 0.0, 0.0])
	rows.append([-1.1, 1.1, 0.0, Sites.RUN, 0.0, -D])
	var stops: Array[float] = [Sites.RUN, 16.4, 20.6, 27.4, 34.2, 36.2, 43.4]
	for k in stops.size() - 1:
		rows.append([-1.1, 1.1, stops[k], stops[k + 1], -D, -D])
	rows.append([1.1, 3.0, 16.4, 20.6, -D, -D])
	for side: Array in [[-4.3, -1.1], [1.1, 4.3]]:
		rows.append([side[0], side[1], 27.4, 34.2, -D, -D])
		rows.append([side[0], side[1], 36.2, 43.4, -D, -D])
	for row in rows:
		var polygon := PackedInt32Array()
		for corner: Vector3 in [Vector3(row[0], row[4], row[2]), Vector3(row[1], row[4], row[2]), Vector3(row[1], row[5], row[3]), Vector3(row[0], row[5], row[3])]:
			if not known.has(corner):
				known[corner] = spots.size()
				spots.append(corner)
			polygon.append(known[corner])
		polygons.append(polygon)
	mesh.vertices = spots
	for polygon in polygons:
		mesh.add_polygon(polygon)
	return mesh
