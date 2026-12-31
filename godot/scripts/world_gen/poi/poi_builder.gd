class_name PoiBuilder
extends RefCounted
## Draws one place into plain arrays: flat-shaded boxes, bars, turned shapes and hulls,
## with the solid shapes that go with them. It touches no node and no GPU, so a whole
## place is worked out on a worker thread; PoiStreamer turns the result into nodes.
##
## Local space is metres from the middle of the pad, y = 0 at the pad's level, -z north.
## Buildings are drawn with their front to +z and set down with push().
##
## Everything belongs to a tier. Tiers add up, so a level of detail never redraws or
## swaps what is already there:
##   SKYLINE  what must read from kilometres away
##   SHELL    walls, roofs and large pieces
##   DETAIL   trim, rails, furniture and signs

const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Undergrounds := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const Holes := preload("res://scripts/world_gen/bunker_vaults/bunker_sites.gd")

enum Tier { SKYLINE, SHELL, DETAIL }

const DRAW_SKYLINE := 1
const DRAW_SHELL := 2
const DRAW_DETAIL := 4
const SOLID := 8
const EVERYTHING := 15
## How far every foundation goes into the ground.
const BURY := 0.6
const SAMPLE := 2.5
## The bin of all leaves. They are up with the details, in a coat that shows both sides.
const LEAVES := 12
## A mesh of more triangles than this is cut into squares this wide.
const SQUARED_FROM := 6000
const SQUARE := 64.0
const GUESS := -1
const GRAVEL := Color("a28663")  # The shoulders of the highways, as in world_road.gdshader.
## A triangle with no side longer than this throws no shadow: a tin, a bolt, the end of a letter.
const FAINT := 0.09


## The vertices of one tier in one material.
class Bin:
	extends RefCounted
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	## Where in `order` things begin and end that throw no shadow, see PoiBuilder.shaded().
	var unshaded := PackedInt32Array()
	var _throws := PackedInt32Array()

	func arrays() -> Array:
		var made := []
		made.resize(Mesh.ARRAY_MAX)
		made[Mesh.ARRAY_VERTEX] = spots
		made[Mesh.ARRAY_NORMAL] = normals
		made[Mesh.ARRAY_COLOR] = tints
		made[Mesh.ARRAY_INDEX] = order
		return made

	## Only what throws a shadow, as a mesh of its own shape and nothing else.
	func shadow() -> Array:
		_sort_out()
		if _throws.is_empty() or _throws.size() > order.size() * 0.9:
			return []
		var made := []
		made.resize(Mesh.ARRAY_MAX)
		made[Mesh.ARRAY_VERTEX] = spots
		made[Mesh.ARRAY_INDEX] = _throws
		return made

	## Cut what lies flat between two heights away over a hole, seen from above.
	func open(hole: Rect2, low: float, high: float) -> void:
		var kept := PackedInt32Array()
		var marks := PackedInt32Array()
		var touched := false
		var ends := 0
		for i in range(0, order.size(), 3):
			while ends < unshaded.size() and i >= unshaded[ends]:
				marks.append(kept.size())
				ends += 1
			var a := spots[order[i]]
			var b := spots[order[i + 1]]
			var c := spots[order[i + 2]]
			if maxf(a.y, maxf(b.y, c.y)) > high or minf(a.y, minf(b.y, c.y)) < low or absf(normals[order[i]].y) < 0.5 \
					or not Rect2(a.x, a.z, 0, 0).expand(Vector2(b.x, b.z)).expand(Vector2(c.x, c.z)).intersects(hole):
				kept.append_array([order[i], order[i + 1], order[i + 2]])
				continue
			touched = true
			for piece in Holes.cut([PackedVector3Array([a, b, c])], [hole]):
				var first := spots.size()
				for spot in piece:
					spots.append(spot)
					normals.append(normals[order[i]])
					tints.append(tints[order[i]])
				for k in range(1, piece.size() - 1):
					kept.append_array([first, first + k, first + k + 1])
		while ends < unshaded.size():
			marks.append(kept.size())
			ends += 1
		if touched:
			order = kept
			unshaded = marks

	func _sort_out() -> void:
		if not _throws.is_empty():
			return
		var ends := 0
		var least := FAINT * FAINT
		for i in range(0, order.size(), 3):
			while ends < unshaded.size() and i >= unshaded[ends]:
				ends += 1
			if ends % 2 == 1:
				continue
			var a := spots[order[i]]
			var b := spots[order[i + 1]]
			var c := spots[order[i + 2]]
			if a.distance_squared_to(b) > least or b.distance_squared_to(c) > least or c.distance_squared_to(a) > least:
				_throws.append(order[i])
				_throws.append(order[i + 1])
				_throws.append(order[i + 2])

	## The same thing cut into squares of the ground, so that a street behind the camera or out of
	## reach of the shadows is not drawn along with the house in front.
	func squares(wide: float, least: int) -> Array[Bin]:
		if order.size() < least * 3:
			return [self]
		var ends := 0
		var found: Dictionary[Vector2i, Bin] = {}
		var moved: Dictionary[Vector2i, Dictionary] = {}
		for i in range(0, order.size(), 3):
			var mid := (spots[order[i]] + spots[order[i + 1]] + spots[order[i + 2]]) / 3.0
			var key := Vector2i(floori(mid.x / wide), floori(mid.z / wide))
			if not found.has(key):
				found[key] = Bin.new()
				moved[key] = {}
			var into := found[key]
			while ends < unshaded.size() and i >= unshaded[ends]:
				ends += 1
			if ends % 2 != into.unshaded.size() % 2:
				into.unshaded.append(into.order.size())
			var at: Dictionary = moved[key]
			for k in 3:
				var corner := order[i + k]
				if not at.has(corner):
					at[corner] = into.spots.size()
					into.spots.append(spots[corner])
					into.normals.append(normals[corner])
					into.tints.append(tints[corner])
				into.order.append(at[corner])
		return found.values()


var wants := EVERYTHING
var tier := Tier.SHELL
var skin := PoiMaterials.Coat.MATTE
var at := Transform3D.IDENTITY

## What came out. Bins are keyed by tier * 4 + skin, and LEAVES.
var bins: Dictionary[int, Bin] = {}
## The same as meshes are made of it: several arrays for a large one, and for each of those what
## throws its shadow, or nothing if that is all of it. See cut().
var cuts: Dictionary[int, Array] = {}
var shadows: Dictionary[int, Array] = {}
var solids: Array[Dictionary] = []  # {group, xf, and size | radius + height | points}
var lamps: Array[Dictionary] = []
## Campfires, which burn whether there is any power or not.
var fires := PackedVector3Array()
## Where somebody can drink: the middle of the water, and how wide it is each way.
var taps: Array[Vector4] = []
## What grows wild or was left standing and can be picked: {"xf", "size", "gives": {food: how many}}.
var patches: Array[Dictionary] = []
## Where the light comes out of each streetlamp and lighthouse, for whoever runs the night.
var heads := PackedVector3Array()
var beacons := PackedVector3Array()
## Every foundation, leg and piling: {group, spots (world x, z), top, foot, floor}.
var footings: Array[Dictionary] = []
## What the live world hangs or glazes itself, see no_fake_props.gd: {kind, xf, size, tint,
## group} and whatever else its kind needs. `xf` is the middle of its foot, facing out along
## +z. The kinds are "door", "sealed" and "pane". Always noted, whatever tiers are asked for.
var openings: Array[Dictionary] = []
## Crates, drums and whatever else stands about and is used, for the live world to put here:
## {kind, xf, group, solids} and what its kind needs. See no_fake_props.gd's hang(). `solids` is
## [middle, size] of each box it fills. Always noted, like the openings.
var live: Array[Dictionary] = []

var _field: WorldField
var _pad_x := 0.0
var _pad_y := 0.0
var _pad_z := 0.0
var _group := &"Grounds"
## What a home is painted in: [walls, what is under the chair rail]. Empty for plain plaster.
var home: Array = []
var _clad := GUESS
## A wall is clad on the outside only: while this is set, just the +z side of a box is.
var lined := false
var _stack: Array[Transform3D] = []
var _held: Array[Tier] = []
var _shaded := true
var _kinds: Dictionary[Color, int] = {}  # What each colour so far is made of.
## What every solid sounds like underfoot, while its colour cannot tell: a painted container.
var tread := &""
var _treads: Dictionary[Color, StringName] = {}
var _paint := Color.WHITE  # The colour of the last shape drawn, which the next solid stands for.


## Get every bin ready for its meshes. Meant for the worker thread that built it.
func cut() -> void:
	_open_ground()
	for key in bins:
		if not cuts.has(key) and not bins[key].order.is_empty():
			var parts := bins[key].squares(SQUARE, SQUARED_FROM)
			cuts[key] = parts.map(func(part: Bin) -> Array: return part.arrays())
			shadows[key] = parts.map(func(part: Bin) -> Array: return part.shadow() if key % 4 == PoiMaterials.Coat.MATTE and key != LEAVES else [])


## Paving and floors have an opening wherever a shaft or a cut leads down through them.
func _open_ground() -> void:
	if _field == null:
		return
	var here := Rect2(_pad_x, _pad_z, 0, 0).grow(260.0)
	for way in Undergrounds.ways():
		var hole: Rect2 = way["hole"]
		if not here.intersects(hole):
			continue
		hole.position -= Vector2(_pad_x, _pad_z)
		var level: float = way["street"].origin.y - _pad_y
		for bin: Bin in bins.values():
			bin.open(hole, level - 1.5, level + 0.3)


func _init(field: WorldField, pad: Dictionary, what := EVERYTHING) -> void:
	_field = field
	_pad_x = pad["x"]
	_pad_y = pad["height"]
	_pad_z = pad["z"]
	wants = what


# Where to draw

func push(x: float, y: float, z: float, yaw := 0.0) -> void:
	_stack.append(at)
	at = at * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), Vector3(x, y, z))


func pop() -> void:
	at = _stack.pop_back()


## Name what follows. Each name becomes one solid body.
func group(named: StringName) -> void:
	_group = named


## The name of what is being drawn now.
func current_group() -> StringName:
	return _group


## Switch tier and say which one it was, to put it back afterwards.
func use(next: Tier) -> Tier:
	var was := tier
	tier = next
	return was


## Like use(), until the matching release(). Kept here because places are built side by side.
func hold(next: Tier) -> void:
	_held.append(use(next))


func release() -> void:
	use(_held.pop_back())


## The kind of a floor that has only the sky over it.
static func outdoors(kind: int) -> int:
	return Surface.Kind.PAVED if kind == Surface.Kind.SLABS else Surface.Kind.STREET if kind == Surface.Kind.ASPHALT else kind


## A plinth() that nothing is built on.
func yard(area: Rect2, top: float, tint: Color, edge := Color.TRANSPARENT, drop := 0.5, flare := 0.8) -> void:
	var was := clad(outdoors(Surface.of_landmark(tint)))
	plinth(area, top, tint, edge, drop, flare)
	clad(was)


## Say what the shapes that follow are made of, a Surface.Kind, or GUESS to go by their colours.
## Returns what it was, to put it back afterwards.
func clad(kind: int) -> int:
	var was := _clad
	_clad = kind
	return was


## Whether what follows throws a shadow. Turn it off for what only stands indoors, and back on.
func shaded(on: bool) -> void:
	_shaded = on
	for bin: Bin in bins.values():
		if bin.unshaded.size() % 2 == int(on):
			bin.unshaded.append(bin.order.size())


## The ground here, in the current local height.
func ground(x: float, z: float) -> float:
	var spot := at * Vector3(x, 0, z)
	return _field.height_at(_pad_x + spot.x, _pad_z + spot.z) - _pad_y - spot.y


## A world height, such as the sea, in the current local height.
func level(world_y: float) -> float:
	return world_y - _pad_y - at.origin.y


func _drawn() -> bool:
	return wants & (1 << tier) != 0


func _bin(key := -1) -> Bin:
	if key < 0:
		key = tier * 4 + skin
	if not bins.has(key):
		bins[key] = Bin.new()
		if not _shaded:
			bins[key].unshaded.append(0)
	return bins[key]


## The colour with its material noted in it. `grain` is the axis that wood runs along.
func _made_of(tint: Color, grain := 1) -> Color:
	if skin != PoiMaterials.Coat.MATTE:
		return tint
	if _clad != GUESS:
		return Surface.marked(tint, _clad + grain if _clad == Surface.Kind.WOOD else _clad)
	if not _kinds.has(tint):
		_kinds[tint] = Surface.of_landmark(tint)
	var kind := _kinds[tint]
	return Surface.marked(tint, kind + grain if kind == Surface.Kind.WOOD else kind)


## What walking on that colour sounds like, for WorldSfx.
func _tread() -> StringName:
	if tread != &"":
		return tread
	if not _treads.has(_paint):
		var kind := Surface.of_landmark(_paint)
		var made := &"concrete"
		if kind == Surface.Kind.WOOD:
			made = &"wood"
		elif kind == Surface.Kind.STEEL or _paint == PoiMaterials.RUST or _paint == PoiMaterials.CHARCOAL:
			made = &"metal"
		elif _paint == PoiMaterials.SOIL:
			made = &"dirt"
		_treads[_paint] = made
	return _treads[_paint]


# Shapes

## A box that is only seen.
func box(mid: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	_paint = tint
	if not _drawn():
		return
	var bin := _bin()
	var place := at * Transform3D(turn, mid)
	var made := _made_of(tint, Surface.grain_of(size, place.basis))
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			tint = Surface.marked(tint, Surface.Kind.PLAIN) if lined and (axis != 2 or way < 0.0) else made
			var out := Vector3.ZERO
			out[axis] = way * 0.5 * size[axis]
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 0.5 * size[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = 0.5 * way * size[(axis + 2) % 3]
			var normal := (place.basis * out).normalized()
			var first := bin.spots.size()
			bin.spots.append(place * (out - u - v))
			bin.spots.append(place * (out + u - v))
			bin.spots.append(place * (out + u + v))
			bin.spots.append(place * (out - u + v))
			for k in 4:
				bin.normals.append(normal)
				bin.tints.append(tint)
			for k: int in [0, 2, 1, 0, 3, 2]:
				bin.order.append(first + k)


## A box that is seen and solid.
func block(mid: Vector3, size: Vector3, tint: Color, turn := Basis.IDENTITY) -> void:
	box(mid, size, tint, turn)
	solid_box(mid, size, turn)


func solid_box(mid: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	if wants & SOLID:
		solids.append({"group": _group, "xf": at * Transform3D(turn, mid), "size": size, "tread": _tread()})


## Leave a place for a live door or pane, or note a door that is sealed for good.
func opening(kind: StringName, foot: Vector3, size: Vector2, tint: Color, more := {}) -> void:
	var made := {"kind": kind, "xf": at * Transform3D(Basis.IDENTITY, foot), "size": size, "tint": tint, "group": _group}
	made.merge(more)
	openings.append(made)


## Leave a place for something live that stands about. Its front is +z at a yaw of 0.
func hang(kind: StringName, foot: Vector3, yaw := 0.0, boxes: Array = [], more := {}) -> void:
	var made := {"kind": kind, "xf": at * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), foot), "group": _group, "solids": boxes}
	made.merge(more)
	live.append(made)


## For a game that has walls but no live glass, such as the server's: every pane as a solid,
## and every crate and drum.
func fix_panes() -> void:
	for made in live:
		for part: Array in made["solids"]:
			solids.append({"group": made["group"], "xf": (made["xf"] as Transform3D).translated_local(part[0]), "size": part[1]})
	for made in openings:
		if made["kind"] != &"pane":
			continue
		var xf: Transform3D = made["xf"]
		if made.has("corners"):
			solids.append({"group": made["group"], "xf": Transform3D.IDENTITY, "points": xf * (made["corners"] as PackedVector3Array)})
		else:
			var size: Vector2 = made["size"]
			solids.append({"group": made["group"], "xf": xf.translated_local(Vector3.UP * size.y * 0.5), "size": Vector3(size.x, size.y, 0.06)})
	for made in openings:
		if made["kind"] != &"sealed" or not made.get("live", false):
			continue
		var xf: Transform3D = made["xf"]
		var size: Vector2 = made["size"]
		solids.append({"group": made["group"], "xf": xf.translated_local(Vector3.UP * size.y * 0.5), "size": Vector3(size.x, size.y, 0.12)})


## A square bar between two places.
func bar(from: Vector3, to: Vector3, wide: float, tall: float, tint: Color, solid := false) -> void:
	var turn := along(to - from)
	var size := Vector3(wide, tall, from.distance_to(to))
	box((from + to) * 0.5, size, tint, turn)
	if solid:
		solid_box((from + to) * 0.5, size, turn)


## A turn whose z runs along this way and whose y is as upright as it can be.
static func along(way: Vector3) -> Basis:
	var z := way.normalized()
	var x := Vector3.UP.cross(z)
	x = Vector3.RIGHT if x.length_squared() < 0.0001 else x.normalized()
	return Basis(x, z.cross(x), z)


func pipe(from: Vector3, to: Vector3, radius: float, tint: Color, sides := 8) -> void:
	var way := along(to - from)
	# turned() runs up its own y.
	turned([Vector2(0, 0), Vector2(radius, 0), Vector2(radius, from.distance_to(to)), Vector2(0, from.distance_to(to))],
		sides, [tint], from, Basis(way.x, way.z, -way.y))


## A profile of (radius, height) turned around y. One colour, or one for each band.
## Ten sides or more are shaded round.
func turned(profile: Array[Vector2], sides: int, tints: Array[Color], mid := Vector3.ZERO, turn := Basis.IDENTITY) -> void:
	_paint = tints[-1]
	if not _drawn():
		return
	var bin := _bin()
	var place := at * Transform3D(turn, mid)
	var smooth := sides >= 10
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		var tint := _made_of(tints[mini(i, tints.size() - 1)], place.basis.y.abs().max_axis_index())
		# Outwards for a profile drawn from the bottom up.
		var out := Vector2(b.y - a.y, a.x - b.x).normalized()
		for k in sides:
			var from := TAU * k / sides
			var to := TAU * (k + 1) / sides
			var middle := (from + to) * 0.5
			var first := bin.spots.size()
			for corner: Array in [[from, a], [from, b], [to, b], [to, a]]:
				var angle: float = corner[0]
				var spot: Vector2 = corner[1]
				var facing := angle if smooth else middle
				bin.spots.append(place * Vector3(cos(angle) * spot.x, spot.y, sin(angle) * spot.x))
				bin.normals.append((place.basis * Vector3(cos(facing) * out.x, out.y, sin(facing) * out.x)).normalized())
				bin.tints.append(tint)
			for n: int in [0, 2, 1, 0, 3, 2]:
				bin.order.append(first + n)


## A plant from PlantShapes standing on `foot`: its trunk and masses in this tier, the loose
## leaves over them with the details.
func grown(id: StringName, variant: int, foot: Vector3, yaw := 0.0, size := 1.0) -> void:
	var place := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * size), foot)
	add(PlantShapes.layer(id, variant, PlantShapes.Part.BODY), place)
	var was := use(Tier.DETAIL)
	add(PlantShapes.layer(id, variant, PlantShapes.Part.LEAVES), place, true)
	use(was)


## A broken boulder about `size` from its middle to each side. `dice` picks how it broke.
func boulder(mid: Vector3, size: Vector3, tint: Color, light: Color, dice: int, finer := 1) -> void:
	_paint = tint
	if not _drawn():
		return
	var rock := PlantShapes.new()
	rock.shuffle(dice)
	rock.stone(Vector3.ZERO, size, finer, tint, light, 8 + posmod(dice, 3), 0.56)
	add(rock.arrays(), Transform3D(Basis(Vector3.UP, dice * 1.7), mid))


## Arrays made elsewhere. The matte coat hides back faces, so leaves have one of their own.
func add(arrays: Array, place: Transform3D, leaves := false) -> void:
	if not _drawn() or arrays[Mesh.ARRAY_VERTEX].is_empty():
		return
	var bin := _bin(LEAVES if leaves else -1)
	place = at * place
	var turn := place.basis.orthonormalized()
	var first := bin.spots.size()
	bin.spots.append_array(place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
		bin.normals.append(turn * normal)
	for tint: Color in arrays[Mesh.ARRAY_COLOR]:
		var kind := Surface.Kind.PLAIN
		if tint.a < 1.0:
			kind = Surface.Kind.LEAVES
		elif tint == WorldShapes.BARK:
			kind = Surface.Kind.BARK
		bin.tints.append(Surface.marked(tint, kind))
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, order.size(), 3):
		bin.order.append(first + order[i])
		bin.order.append(first + order[i + 1])
		bin.order.append(first + order[i + 2])


## A closed cylinder standing on `foot`.
func drum(foot: Vector3, radius: float, tall: float, tint: Color, sides := 12, solid := true) -> void:
	turned([Vector2(0, 0), Vector2(radius, 0), Vector2(radius, tall), Vector2(0, tall)], sides, [tint], foot)
	if solid and wants & SOLID:
		solids.append({"group": _group, "xf": at * Transform3D(Basis.IDENTITY, foot + Vector3.UP * tall * 0.5), "radius": radius, "height": tall, "tread": _tread()})


## One flat face, turned to look away from `inside`.
func face(corners: Array[Vector3], inside: Vector3, tint: Color) -> void:
	if not _drawn():
		return
	var bin := _bin()
	var normal := Vector3.ZERO
	var middle := Vector3.ZERO
	for k in corners.size():
		normal += corners[k].cross(corners[(k + 1) % corners.size()])
		middle += corners[k] / corners.size()
	normal = normal.normalized()
	var flip := normal.dot(middle - inside) < 0.0
	if flip:
		normal = -normal
	# Wood runs along the longest edge.
	var edge := Vector3.ZERO
	for k in corners.size():
		var next := at.basis * (corners[(k + 1) % corners.size()] - corners[k])
		if next.length_squared() > edge.length_squared():
			edge = next
	if _clad in [Surface.Kind.SHINGLE, Surface.Kind.METAL_ROOF] and (at.basis * normal).y < 0.1:
		tint = Surface.marked(tint, Surface.Kind.PLAIN)  # The edge and the underside of a roof.
	else:
		tint = _made_of(tint, edge.abs().max_axis_index())
	var first := bin.spots.size()
	for spot in corners:
		bin.spots.append(at * spot)
		bin.normals.append(at.basis * normal)
		bin.tints.append(tint)
	for k in range(1, corners.size() - 1):
		bin.order.append(first)
		bin.order.append(first + (k if flip else k + 1))
		bin.order.append(first + (k + 1 if flip else k))


## Six faces from any eight corners: four below and the four above them, in turn.
func hull(corners: Array[Vector3], tint: Color, solid := true, cap := Color.TRANSPARENT) -> void:
	var inside := Vector3.ZERO
	for spot in corners:
		inside += spot / 8.0
	face([corners[0], corners[1], corners[2], corners[3]], inside, tint)
	face([corners[4], corners[5], corners[6], corners[7]], inside, tint if cap.a == 0.0 else cap)
	for k in 4:
		var next := (k + 1) % 4
		face([corners[k], corners[next], corners[next + 4], corners[k + 4]], inside, tint)
	_paint = tint if cap.a == 0.0 else cap
	if solid:
		solid_hull(corners)


func solid_hull(corners: Array[Vector3]) -> void:
	if wants & SOLID:
		var points := PackedVector3Array()
		for spot in corners:
			points.append(at * spot)
		solids.append({"group": _group, "xf": Transform3D.IDENTITY, "points": points, "tread": _tread()})


## Any convex cloud of corners, solid but not drawn.
func solid_points(points: PackedVector3Array) -> void:
	if wants & SOLID:
		solids.append({"group": _group, "xf": Transform3D.IDENTITY, "points": at * points, "tread": _tread()})


static func corners_of(low: Rect2, y0: float, high: Rect2, y1: float) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for part: Array in [[low, y0], [high, y1]]:
		var r: Rect2 = part[0]
		var y: float = part[1]
		found.append_array([Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y),
			Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)])
	return found


## A convex outline in x and y, anticlockwise, given depth from z0 to z1.
func prism(outline: Array[Vector2], z0: float, z1: float, tint: Color, solid := true) -> void:
	var inside := Vector3(0, 0, (z0 + z1) * 0.5)
	var back: Array[Vector3] = []
	var front: Array[Vector3] = []
	for spot in outline:
		inside += Vector3(spot.x, spot.y, 0) / outline.size()
		back.append(Vector3(spot.x, spot.y, z0))
		front.append(Vector3(spot.x, spot.y, z1))
	face(back, inside, tint)
	face(front, inside, tint)
	for k in outline.size():
		var next := (k + 1) % outline.size()
		face([back[k], back[next], front[next], front[k]], inside, tint)
	_paint = tint
	if solid:
		solid_hull(back + front)


# Letters and light

func letter(text: String, mid: Vector3, tall: float, tint: Color, lit := false, turn := Basis.IDENTITY) -> void:
	if _drawn():
		var was := skin
		skin = PoiMaterials.Coat.GLOW if lit else skin
		PoiLetters.draw(self, text, mid, tall, tint, turn)
		skin = was


## Lettering that follows a round wall, centred on the way `yaw` faces.
func ring_sign(text: String, y: float, radius: float, tall: float, tint: Color, yaw := 0.0) -> void:
	var step := tall * 0.92 / radius
	for i in text.length():
		if text[i] != " ":
			var turn := Basis(Vector3.UP, deg_to_rad(yaw) + (i - (text.length() - 1) * 0.5) * step)
			letter(text[i], turn * Vector3(0, 0, radius + 0.03) + Vector3.UP * y, tall, tint, false, turn)


## `by_day` is how much of its light it gives while the sun is up. More suits a room with few windows.
## `seen` is how far off it still shines. Every lamp costs time on all of a place's meshes, so one
## that only lights a small room goes out as soon as nobody is near enough to look in.
func lamp(spot: Vector3, reach: float, energy := 1.0, tint := PoiMaterials.WARM, by_day := 0.25, seen := 60.0) -> void:
	if wants & DRAW_DETAIL:
		lamps.append({"at": at * spot, "reach": reach, "energy": energy, "tint": tint, "by_day": by_day, "seen": seen})


func fire(spot: Vector3) -> void:
	if wants & DRAW_DETAIL:
		fires.append(at * spot)


## Fresh water to drink. See survival/water_spots.gd.
func tap(spot: Vector3, wide := 0.45) -> void:
	if wants & DRAW_DETAIL:
		var there := at * spot
		taps.append(Vector4(there.x, there.y, there.z, wide))


## `size` goes up from the ground it stands on.
func patch(mid: Vector3, size: Vector3, gives: Dictionary) -> void:
	if wants & DRAW_DETAIL:
		patches.append({"xf": at.translated_local(mid), "size": size, "gives": gives})


func lamp_head(spot: Vector3) -> void:
	if wants & DRAW_DETAIL:
		heads.append(at * spot)


func beacon(spot: Vector3) -> void:
	if wants & DRAW_SKYLINE:
		beacons.append(at * spot)


# Meeting the ground

## [lowest, highest] ground under a rectangle, in local height.
func survey(area: Rect2) -> Vector2:
	return _survey(_spots(area))


func _spots(area: Rect2) -> Array[Vector2]:
	var found: Array[Vector2] = []
	var step := maxf(SAMPLE, maxf(area.size.x, area.size.y) / 40.0)
	var wide := maxi(ceili(area.size.x / step), 1)
	var deep := maxi(ceili(area.size.y / step), 1)
	for j in deep + 1:
		for i in wide + 1:
			found.append(area.position + area.size * Vector2(float(i) / wide, float(j) / deep))
	return found


func _survey(spots: Array[Vector2]) -> Vector2:
	var low := INF
	var high := -INF
	for spot in spots:
		var y := ground(spot.x, spot.y)
		low = minf(low, y)
		high = maxf(high, y)
	return Vector2(low, high)


## A solid foundation from `top` down into the lowest ground under it.
func footing(area: Rect2, top: float, tint: Color, is_floor := true) -> float:
	var spots := _spots(area)
	var foot := minf(_survey(spots).x, top) - BURY
	var middle := area.get_center()
	block(Vector3(middle.x, (top + foot) * 0.5, middle.y), Vector3(area.size.x, top - foot, area.size.y), tint)
	note(spots, top, foot, is_floor)
	return foot


## A floor or pavement with sloped edges, so feet and tyres can cross them, on a
## foundation of its own.
func plinth(area: Rect2, top: float, tint: Color, edge := Color.TRANSPARENT, drop := 0.5, flare := 0.8) -> void:
	var wide := area.grow(flare)
	var rim := tint if edge.a == 0.0 else edge
	hull(corners_of(wide, top - drop, area, top), rim, true, tint)
	var spots := _spots(wide)
	var foot := minf(_survey(spots).x, top - drop) - BURY
	var middle := area.get_center()
	block(Vector3(middle.x, (top - drop + foot) * 0.5, middle.y), Vector3(wide.size.x, top - drop - foot, wide.size.y), rim)
	note(_spots(area), top, foot, true)


## A leg or piling: from `top` into the ground straight below. Returns its foot.
func leg(x: float, z: float, top: float, thick: float, tint: Color, turn_sides := 0) -> float:
	var foot := minf(ground(x, z), top) - BURY - 0.4
	if turn_sides > 0:
		drum(Vector3(x, foot, z), thick, top - foot, tint, turn_sides)
	else:
		block(Vector3(x, (top + foot) * 0.5, z), Vector3(thick, top - foot, thick), tint)
	note([Vector2(x, z)], top, foot, false)
	return foot


func note(spots: Array[Vector2], top: float, foot: float, is_floor: bool) -> void:
	var places := PackedFloat64Array()
	for spot in spots:
		var there := at * Vector3(spot.x, 0, spot.y)
		places.append(_pad_x + there.x)
		places.append(_pad_z + there.z)
	footings.append({"group": _group, "spots": places, "top": _pad_y + at.origin.y + top, "foot": _pad_y + at.origin.y + foot, "floor": is_floor})


## A strip of paving laid over the ground along a line of (x, z). It is only paint: the
## ground under it is what carries. What is no known paving is bare earth.
func path(line: Array[Vector2], wide: float, tint: Color, lift := 0.09) -> void:
	if not _drawn():
		return
	var was := _clad
	if _clad == GUESS:
		var kind := Surface.of_landmark(tint)
		clad(Surface.Kind.EARTH if kind == Surface.Kind.PLAIN else outdoors(kind))
	var spots: Array[Vector2] = []
	for i in line.size() - 1:
		var steps := maxi(ceili(line[i].distance_to(line[i + 1]) / 2.0), 1)
		for k in steps:
			spots.append(line[i].lerp(line[i + 1], float(k) / steps))
	spots.append(line[-1])
	var lanes := maxi(ceili(wide / 1.6), 1)
	var rows: Array[Array] = []
	for i in spots.size():
		var way := (spots[mini(i + 1, spots.size() - 1)] - spots[maxi(i - 1, 0)]).normalized()
		var side := Vector2(-way.y, way.x)
		var row: Array[Vector3] = []
		for k in lanes + 1:
			var spot := spots[i] + side * wide * (float(k) / lanes - 0.5)
			row.append(Vector3(spot.x, ground(spot.x, spot.y) + lift, spot.y))
		rows.append(row)
	for i in rows.size() - 1:
		for k in lanes:
			var a: Vector3 = rows[i][k]
			face([a, rows[i][k + 1], rows[i + 1][k + 1], rows[i + 1][k]], a + Vector3.DOWN * 50.0, tint)
	clad(was)


## A paved road of a place's own, drawn as the highways are: worn shoulders, a white line
## along each edge and yellow dashes down the middle.
func road(line: Array[Vector2], wide: float, lift := 0.09) -> void:
	path(line, wide + 2.4, GRAVEL, lift - 0.065)
	path(line, wide, PoiMaterials.ASPHALT, lift)
	var was := use(Tier.DETAIL)
	var plain := clad(Surface.Kind.PLAIN)
	for side: float in [-1.0, 1.0]:
		var edge: Array[Vector2] = []
		for i in line.size():
			var way := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
			edge.append(line[i] + Vector2(-way.y, way.x) * side * (wide * 0.5 - 0.3))
		path(edge, 0.16, PoiMaterials.WHITE, lift + 0.02)
	var from := 0.0
	var next := 3.0
	for i in line.size() - 1:
		var long := line[i].distance_to(line[i + 1])
		while next < from + long:
			var way := (line[i + 1] - line[i]).normalized()
			var spot := line[i] + way * (next - from)
			path([spot, spot + way * minf(2.6, from + long - next)] as Array[Vector2], 0.16, PoiMaterials.MUSTARD, lift + 0.02)
			next += 8.0
		from += long
	clad(plain)
	use(was)


## Where roads come together: a round of asphalt just over the highways' own height.
func crossing(radius: float) -> void:
	var was := clad(outdoors(Surface.of_landmark(PoiMaterials.ASPHALT)))
	turned([Vector2(radius + 1.4, -0.3), Vector2(radius - 0.1, -0.02)], 32, [GRAVEL])
	drum(Vector3(0, -0.4, 0), radius, 0.45, PoiMaterials.ASPHALT, 32)
	clad(was)
