extends RefCounted
## The outside of multi_story_building.gd: brick, boards or render on its walls, a stone foot, a
## band between the storeys, a cornice, frames round the windows and a porch over the door.
##
## It is laid a finger's width outside the plain boxes that stop people and bullets, and only the
## porch is solid as well. Two meshes: one that is seen as far as the walls, one for close up.

const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const SKIN := Building.WALL * 0.5 + 0.015
const FOOT := 0.55
const TOP := Building.STOREY * 2.0 + Building.FLOOR + Building.PARAPET
const SHUTTER := 0.42


static func material_of(use: StringName, tint: Color) -> int:
	if tint == P.BRICK:
		return Surface.Kind.BRICK
	return Surface.Kind.STUCCO if use == &"clinic" or tint == P.ADOBE else Surface.Kind.SIDING


## `walls` as for room_finish.gd: [middle of the foot, yaw, width, holes], the front one first.
static func fit(use: StringName, tint: Color, accent: Color, walls: Array[Array]) -> Node3D:
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0}, PoiBuilder.DRAW_SHELL | PoiBuilder.DRAW_DETAIL)
	var kind := material_of(use, tint)
	var trim := Color("f3eee0") if tint != P.WHITE else Color("cfc8b8")
	if accent == P.TEAL:
		accent = Color("36a898")  # In the shade the town's teal turns blue on this coat.
	for i in walls.size():
		var row: Array = walls[i]
		b.push(row[0].x, 0, row[0].z, row[1])
		_wall(b, row[2], row[3], kind, tint, trim, accent, i)
		b.pop()
	# The corners, which also close the gap where two walls meet.
	b.use(PoiBuilder.Tier.SHELL)
	b.clad(Surface.Kind.PLAIN)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			if kind == Surface.Kind.BRICK:
				# Stones, long and short by turns.
				var each := (TOP - FOOT - 0.12) / 13.0
				for k in 13:
					_corner(b, x, z, FOOT + k * each + 0.01, each - 0.02, 0.05, 0.62 if k % 2 else 0.46, trim.darkened(0.04 * (k % 3)))
				_corner(b, x, z, 0.05, TOP - 0.1, 0.02, 0.4, trim.darkened(0.2))
			else:
				_corner(b, x, z, 0.03, TOP - 0.06, 0.04, 0.36, trim)
			_corner(b, x, z, 0.0, FOOT + 0.03, 0.1, 0.48, P.CONCRETE_DARK)
	var root := Node3D.new()
	root.name = "Front"
	for tier: Array in [[PoiBuilder.DRAW_SHELL, &"shell"], [PoiBuilder.DRAW_DETAIL, &"detail"]]:
		var made := PoiStreamer._make_tier(b, tier[0])
		for piece in made.get_children():
			if piece is GeometryInstance3D:
				piece.set_meta(&"lod", tier[1])
		root.add_child(made)
	return root


## A block round a corner of the house, `out` past the skin and `wide` along both walls. It is laid
## as two slabs that end inside the walls, so that nothing of it shows in the rooms.
static func _corner(b: PoiBuilder, x: float, z: float, low: float, tall: float, out: float, wide: float, tint: Color) -> void:
	var tip := Vector2(Building.WIDE, Building.DEEP) * 0.5 + Vector2.ONE * (Building.WALL * 0.5 + out)
	var deep := Building.WALL * 0.5 + out
	b.box(Vector3(x * (tip.x - wide * 0.5), low + tall * 0.5, z * (tip.y - deep * 0.5)), Vector3(wide, tall, deep), tint)
	b.box(Vector3(x * (tip.x - deep * 0.5), low + tall * 0.5, z * (tip.y - deep - (wide - deep) * 0.5)), Vector3(deep, tall, wide - deep), tint)


static func _pieces(full: Rect2, holes: Array[Rect2]) -> Array[Rect2]:
	var left: Array[Rect2] = [full]
	for hole in holes:
		var next: Array[Rect2] = []
		for part in left:
			next.append_array(Building._cut(part, hole))
		left = next
	return left


## Boxes along the wall from `low` to `high`, `out` from it, that stop at every hole.
static func _band(b: PoiBuilder, wide: float, low: float, high: float, out: float, holes: Array[Rect2], tint: Color) -> void:
	for part in _pieces(Rect2(-wide * 0.5, low, wide, high - low), holes):
		if part.size.x > 0.05 and part.size.y > 0.03:
			b.box(Vector3(part.get_center().x, part.get_center().y, SKIN + out * 0.5), Vector3(part.size.x, part.size.y, out), tint)


static func _wall(b: PoiBuilder, wide: float, holes: Array[Rect2], kind: int, tint: Color, trim: Color, accent: Color, side: int) -> void:
	b.use(PoiBuilder.Tier.SHELL)
	b.clad(kind)
	for part in _pieces(Rect2(-wide * 0.5, 0.0, wide, TOP), holes):
		b.face([Vector3(part.position.x, part.position.y, SKIN), Vector3(part.end.x, part.position.y, SKIN), Vector3(part.end.x, part.end.y, SKIN), Vector3(part.position.x, part.end.y, SKIN)], Vector3(part.get_center().x, part.get_center().y, 0), tint)
	b.clad(Surface.Kind.PLAIN)
	_band(b, wide, 0.0, FOOT, 0.05, holes, P.CONCRETE)
	_band(b, wide, FOOT, FOOT + 0.06, 0.08, holes, P.CONCRETE.lightened(0.15))
	_band(b, wide, Building.STOREY + 0.02, Building.STOREY + 0.24, 0.06, holes, trim)
	_band(b, wide, Building.STOREY + 0.24, Building.STOREY + 0.3, 0.1, holes, trim.darkened(0.05))
	var eaves := Building.STOREY * 2.0
	b.box(Vector3(0, eaves + 0.02, SKIN + 0.05), Vector3(wide + 0.36, 0.2, 0.1), trim)
	b.box(Vector3(0, eaves + 0.14, SKIN + 0.09), Vector3(wide + 0.5, 0.06, 0.18), trim)
	# The coping lies over the top of the parapet.
	b.box(Vector3(0, TOP + 0.005, 0.02), Vector3(wide + 0.52, 0.07, 0.46), trim)
	for hole in holes:
		if hole == Building.BREACH_SIDE:
			continue
		var middle := hole.get_center().x
		if hole.position.y < 0.1:
			_door_frame(b, hole, trim, accent, side == 0)
			continue
		# A window: a sill to stand a pot on, a frame, and a lintel or a head board.
		b.use(PoiBuilder.Tier.SHELL)
		b.box(Vector3(middle, hole.position.y - 0.045, SKIN + 0.075), Vector3(hole.size.x + 0.34, 0.09, 0.19), trim)
		b.box(Vector3(middle, hole.end.y + 0.11, SKIN + 0.03), Vector3(hole.size.x + 0.3, 0.22, 0.08), trim)
		b.box(Vector3(middle, hole.end.y + 0.24, SKIN + 0.05), Vector3(hole.size.x + 0.38, 0.05, 0.13), trim.darkened(0.05))
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(middle + way * (hole.size.x * 0.5 + 0.055), hole.get_center().y, SKIN + 0.02), Vector3(0.11, hole.size.y, 0.06), trim)
			if side == 0 and kind != Surface.Kind.BRICK:
				_shutter(b, Vector3(middle + way * (hole.size.x * 0.5 + 0.13 + SHUTTER * 0.5), hole.get_center().y, SKIN), hole.size.y, accent)
	b.use(PoiBuilder.Tier.DETAIL)
	if side == 0:
		return
	# Rain comes down a pipe beside the corner.
	var x := wide * 0.5 - 0.52
	var z := SKIN + 0.09
	b.box(Vector3(x, eaves - 0.18, z), Vector3(0.24, 0.2, 0.16), P.STEEL_DARK)
	b.pipe(Vector3(x, eaves - 0.26, z), Vector3(x, 0.24, z), 0.05, P.STEEL_DARK, 10)
	b.pipe(Vector3(x, 0.26, z), Vector3(x, 0.1, z + 0.16), 0.05, P.STEEL_DARK, 10)
	for y: float in [0.9, 2.6, 4.2, 5.7]:
		b.box(Vector3(x, y, SKIN + 0.05), Vector3(0.17, 0.045, 0.1), P.STEEL)
	if side == 1:
		# The meter, and the pipe its cable comes down in.
		b.box(Vector3(-1.35, 1.5, SKIN + 0.08), Vector3(0.36, 0.5, 0.16), P.STEEL)
		b.box(Vector3(-1.35, 1.5, SKIN + 0.165), Vector3(0.3, 0.44, 0.012), P.STEEL.lightened(0.1))
		b.pipe(Vector3(-1.35, 1.75, SKIN + 0.07), Vector3(-1.35, eaves - 0.1, SKIN + 0.07), 0.028, P.STEEL_DARK, 8)
	else:
		# Air for the rooms.
		for y: float in [2.62, 5.9]:
			b.box(Vector3(-2.3, y, SKIN + 0.02), Vector3(0.5, 0.3, 0.05), P.STEEL_DARK)
			for k in 5:
				b.box(Vector3(-2.3, y - 0.1 + k * 0.05, SKIN + 0.05), Vector3(0.42, 0.028, 0.02), P.STEEL, Basis(Vector3.RIGHT, 0.5))


static func _shutter(b: PoiBuilder, at: Vector3, tall: float, tint: Color) -> void:
	b.use(PoiBuilder.Tier.SHELL)
	b.box(at + Vector3(0, 0, 0.02), Vector3(SHUTTER, tall, 0.03), tint.darkened(0.12))
	b.use(PoiBuilder.Tier.DETAIL)
	for way: float in [-1.0, 1.0]:
		b.box(at + Vector3(way * (SHUTTER * 0.5 - 0.03), 0, 0.045), Vector3(0.06, tall, 0.03), tint)
	for part: float in [-0.5, 0.0, 0.5]:
		b.box(at + Vector3(0, part * (tall - 0.07), 0.045), Vector3(SHUTTER - 0.12, 0.07, 0.03), tint)
	for half: float in [-0.25, 0.25]:
		for k in 7:
			b.box(at + Vector3(0, half * (tall - 0.07) + (k - 3) * tall * 0.055, 0.042), Vector3(SHUTTER - 0.12, tall * 0.036, 0.012), tint.lightened(0.05), Basis(Vector3.RIGHT, 0.5))
	b.use(PoiBuilder.Tier.SHELL)


static func _door_frame(b: PoiBuilder, hole: Rect2, trim: Color, accent: Color, front: bool) -> void:
	var middle := hole.get_center().x
	var wide := 0.2 if front else 0.12
	for way: float in [-1.0, 1.0]:
		var x := middle + way * (hole.size.x + wide) * 0.5
		b.box(Vector3(x, hole.size.y * 0.5, SKIN + 0.05), Vector3(wide, hole.size.y, 0.12), trim)
		if front:
			b.box(Vector3(x, 0.14, SKIN + 0.07), Vector3(wide + 0.05, 0.28, 0.16), trim.darkened(0.08))
			b.box(Vector3(x, hole.size.y - 0.06, SKIN + 0.07), Vector3(wide + 0.05, 0.12, 0.16), trim.darkened(0.05))
	b.box(Vector3(middle, hole.end.y + 0.1, SKIN + 0.05), Vector3(hole.size.x + wide * 2.0, 0.2, 0.12), trim)
	if not front:
		return
	# What holds the porch up. The slab itself is porch().
	for way: float in [-1.0, 1.0]:
		var x := middle + way * (hole.size.x * 0.5 + 0.1)
		b.bar(Vector3(x, 2.22, SKIN + 0.1), Vector3(x, 2.6, SKIN + 0.86), 0.07, 0.07, accent)
		b.box(Vector3(x, 2.4, SKIN + 0.13), Vector3(0.09, 0.42, 0.05), accent)
	b.box(porch().position + Vector3(0, 0.085, 0.02), Vector3(porch().size.x + 0.1, 0.05, porch().size.z + 0.06), accent.lightened(0.08))


## The slab over the front door, as a middle and a size.
static func porch() -> AABB:
	return AABB(Vector3(0, 2.68, SKIN + 0.5), Vector3(2.2, 0.13, 1.0))
