extends RefCounted
## Where the bunker vaults lie and what shape they are. The ground, the footing under the
## player, the dedicated server and the vaults themselves all ask here, so they agree.
##
## Each bunker has its own space: the top of its stairs is at the origin, on the ground, with
## +z the way in and down. It is turned by quarter turns only, so the hole over its stairs
## lies square to the terrain's grid.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Drains := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")

## "at" is [pad, x, z] of the top of the stairs. All of them lie on level pads.
const SITES: Array[Dictionary] = [
	{"id": "town_hall", "name": "Town Hall Shelter", "at": [&"main_street", -56.0, 4.0], "yaw": 180.0, "breakers": 2, "sleepers": 4},
	{"id": "timber_lodge", "name": "Timberline Bunker", "at": [&"timber_lodge", 32.0, 4.0], "yaw": 90.0, "breakers": 2, "sleepers": 4},
	{"id": "rose_motel", "name": "Desert Rose Vault", "at": [&"desert_rose_motel", 2.0, 26.0], "yaw": 0.0, "breakers": 3, "sleepers": 5},
	{"id": "airfield", "name": "Red Mesa Silo", "at": [&"airfield", 24.0, 8.0], "yaw": 180.0, "breakers": 3, "sleepers": 6},
	{"id": "kelp_bay", "name": "Kelp Bay Vault", "at": [&"kelp_bay_port", -28.0, -16.0], "yaw": 180.0, "breakers": 3, "sleepers": 5},
]

const DEPTH := 6.4  # The floor, under the ground.
const TALL := 3.2  # From that floor to the ceiling.
const RUN := 11.2  # How far the stairs go in.
const STAIR_HALF := 1.5
const HOLE_LONG := 6.0  # From here on the stairs are roofed by the ground itself.
const HALL_HALF := 1.8
## Rooms by x and z.
const HALL := Rect2(-1.8, 11.2, 3.6, 15.8)
const ALCOVE := Rect2(1.8, 16.0, 3.6, 5.0)
const BREAKER_ROOM := Rect2(-5.0, 27.0, 10.0, 8.0)
const VAULT := Rect2(-5.0, 35.6, 10.0, 8.4)
const VAULT_DOORWAY := Rect2(-1.3, 35.0, 2.6, 0.6)
const ROOMS: Array[Rect2] = [HALL, ALCOVE, BREAKER_ROOM, VAULT, VAULT_DOORWAY]
const MIDDLE := Vector3(0.0, -DEPTH, 22.0)
const REACH := 40.0  # Everything is this near to the middle, on the flat.
const HEADROOM := 2.6  # Someone under the ground is at least this far down.

static var _frames: Array[Transform3D] = []
static var _inverses: Array[Transform3D] = []
static var _holes: Array[Rect2] = []


## Work out where they all are. The terrain is measured on worker threads that only read
## this, so it has to be done before the first tile.
static func survey(field: WorldField) -> void:
	if not _frames.is_empty():
		return
	var frames: Array[Transform3D] = []
	for site in SITES:
		var pad := field.poi(site["at"][0])
		frames.append(Transform3D(Basis(Vector3.UP, deg_to_rad(site["yaw"])).orthonormalized(), Vector3(pad["x"] + site["at"][1], pad["height"], pad["z"] + site["at"][2])))
	for frame in frames:
		_inverses.append(frame.affine_inverse())
		var a := frame * Vector3(-STAIR_HALF, 0, 0)
		var b := frame * Vector3(STAIR_HALF, 0, HOLE_LONG)
		_holes.append(Rect2(Vector2(a.x, a.z), Vector2(b.x - a.x, b.z - a.z)).abs())
	# The stations of the pod network have stairs like these.
	Transit.survey()
	_holes.append_array(Transit.holes())
	# So have the storm drains, the cellars and the old workings, and shafts for their ladders.
	_holes.append_array(Drains.holes())
	_frames = frames


static func frame_of(i: int) -> Transform3D:
	survey(Places.field())
	return _frames[i]


## A place in world metres, in a bunker's own space.
static func into(i: int, spot: Vector3) -> Vector3:
	survey(Places.field())
	return _inverses[i] * spot


## The bunker whose grounds this is, above or below, or -1.
static func near(spot: Vector3, reach := REACH) -> int:
	survey(Places.field())
	for i in _frames.size():
		var middle := _frames[i] * MIDDLE
		if Vector2(spot.x - middle.x, spot.z - middle.z).length_squared() < reach * reach:
			return i
	return -1


static func ramp_at(z: float) -> float:
	return -DEPTH * clampf(z / RUN, 0.0, 1.0)


# Whether something in a bunker's own space is on its stairs, over the hole or beyond it.
static func _on_stairs(at: Vector3) -> bool:
	return absf(at.x) <= STAIR_HALF + 0.05 and at.z >= 0.0 and at.z < RUN and (at.z <= HOLE_LONG or at.y < -1.5)


static func _in_rooms(at: Vector3) -> bool:
	if at.y > -HEADROOM:
		return false
	for room in ROOMS:
		if room.grow(0.45).has_point(Vector2(at.x, at.z)):
			return true
	return false


## The bunker that this place in world metres is inside of, stairs included, or -1.
static func inside(spot: Vector3) -> int:
	var i := near(spot)
	if i < 0:
		return -1
	var at := _inverses[i] * spot
	return i if _in_rooms(at) or _on_stairs(at) and at.y < 1.0 else -1


## The floor or the stairs under a place in world metres. Its normal is zero where there is
## only the land.
static func footing(spot: Vector3) -> Plane:
	var i := near(spot)
	if i < 0:
		return Plane()
	var at := _inverses[i] * spot
	if _on_stairs(at):
		var up := (_frames[i].basis * Vector3(0, RUN, DEPTH)).normalized()
		return Plane(up, _frames[i] * Vector3(0, ramp_at(at.z), at.z))
	if _in_rooms(at):
		return Plane(Vector3.UP, _frames[i] * Vector3(at.x, -DEPTH, at.z))
	return Plane()


# The hole in the ground

## The holes that touch this square, moved so that `middle` is the origin.
static func holes_in(x: float, z: float, size: float, middle: Vector2) -> Array[Rect2]:
	var found: Array[Rect2] = []
	for hole in _holes:
		if hole.intersects(Rect2(x, z, size, size)):
			found.append(Rect2(hole.position - middle, hole.size))
	return found


## What is left of some convex shapes once the holes are cut out of them, seen from above.
static func cut(shapes: Array[PackedVector3Array], holes: Array[Rect2]) -> Array[PackedVector3Array]:
	for hole in holes:
		var left: Array[PackedVector3Array] = []
		for shape in shapes:
			var between := _clip(_clip(shape, 0, hole.position.x, 1.0), 0, hole.end.x, -1.0)
			for piece: PackedVector3Array in [_clip(shape, 0, hole.position.x, -1.0), _clip(shape, 0, hole.end.x, 1.0),
					_clip(between, 2, hole.position.y, -1.0), _clip(between, 2, hole.end.y, 1.0)]:
				if piece.size() >= 3:
					left.append(piece)
		shapes = left
	return shapes


## The same as triangles, for a run of them.
static func cut_faces(faces: PackedVector3Array, holes: Array[Rect2]) -> PackedVector3Array:
	if holes.is_empty():
		return faces
	var reach := holes[0]
	for hole in holes:
		reach = reach.merge(hole)
	var kept := PackedVector3Array()
	for t in range(0, faces.size(), 3):
		var tri := faces.slice(t, t + 3)
		var box := Rect2(tri[0].x, tri[0].z, 0, 0).expand(Vector2(tri[1].x, tri[1].z)).expand(Vector2(tri[2].x, tri[2].z))
		if not box.intersects(reach):
			kept.append_array(tri)
			continue
		for piece in cut([tri], holes):
			for k in range(1, piece.size() - 1):
				kept.append_array([piece[0], piece[k], piece[k + 1]])
	return kept


# The part of a convex shape on one side of a line, keeping its winding.
static func _clip(shape: PackedVector3Array, axis: int, limit: float, side: float) -> PackedVector3Array:
	var kept := PackedVector3Array()
	for k in shape.size():
		var a := shape[k]
		var b := shape[(k + 1) % shape.size()]
		var from := (a[axis] - limit) * side
		var to := (b[axis] - limit) * side
		if from >= 0.0:
			kept.append(a)
		if from > 0.0 and to < 0.0 or from < 0.0 and to > 0.0:
			kept.append(a.lerp(b, from / (from - to)))
	# A sliver along the line is nothing.
	var area := Vector3.ZERO
	for k in range(1, kept.size() - 1):
		area += (kept[k] - kept[0]).cross(kept[k + 1] - kept[0])
	return kept if area.length() > 0.0005 else PackedVector3Array()
