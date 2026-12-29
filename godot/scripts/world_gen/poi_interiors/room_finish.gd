extends RefCounted
## What makes the bare shell of a two-storey town building a room: floorboards or tiles, a panelled
## foot to the walls, skirting, frames round the windows and doors, and a plain light ceiling.
##
## It is all one mesh, laid a few millimetres inside the shell of multi_story_building.gd. Nothing
## of it is solid. The thin inner walls can be blown away and bring their own, see _panel() there.

const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

const PANEL := 0.66  # How high the panelling goes, just under the window sills.
const LIFT := 0.006
const BOARD := 0.17
const TILE := 0.6


## The colours of a place by what it is used for.
static func look(use: StringName) -> Dictionary:
	match use:
		&"clinic": return {"wall": Color("eceadf"), "panel": Color("8cc4c8"), "trim": Color("f2efe6"), "floor": Color("e6dfc9"), "tiled": true, "stair": P.CONCRETE}
		&"station": return {"wall": Color("e2dccb"), "panel": Color("4c86c0"), "trim": Color("f0ebdd"), "floor": Color("d9c7a6"), "tiled": true, "stair": P.CONCRETE}
	return {"wall": Color("eadcbd"), "panel": Color("9c6b41"), "trim": Color("7d5434"), "floor": Color("c2905a"), "tiled": false, "stair": P.TIMBER_LIGHT}


## `walls` are the four outer ones: [middle of the foot, yaw, width, holes].
static func fit(use: StringName, walls: Array[Array]) -> Node3D:
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0}, PoiBuilder.DRAW_DETAIL)
	b.use(PoiBuilder.Tier.DETAIL)
	var paint := look(use)
	var half := Vector2(Building.WIDE - Building.WALL, Building.DEEP - Building.WALL) * 0.5
	var room := Rect2(-half, half * 2.0)
	var stairs := Building.STAIR_HOLE
	stairs = Rect2(stairs.position.x, Building.STAIR_TOP, stairs.size.x, stairs.end.y - Building.STAIR_TOP)
	var upper := Building.STOREY + Building.FLOOR
	for level: Array in [[Building.FLOOR, [room]], [upper, Building._cut(room, stairs)]]:
		for part: Rect2 in level[1]:
			_floor(b, part, level[0], paint)
	b.clad(Surface.Kind.STUCCO)
	for level: Array in [[Building.STOREY, Building.STAIR_HOLE], [Building.STOREY * 2.0, Building.HATCH_HOLE]]:
		for part: Rect2 in Building._cut(room, level[1]):
			_flat(b, part, level[0] - LIFT, Vector3.UP, Color("d6cfbf"))
	for row in walls:
		for level: Array in [[Building.FLOOR, Building.STOREY], [upper, Building.STOREY * 2.0]]:
			b.push(row[0].x, 0, row[0].z, row[1])
			_wall(b, row[2], level[0], level[1], row[3], paint)
			b.pop()
	var made := PoiStreamer._make_tier(b, PoiBuilder.DRAW_DETAIL)
	made.name = "Finish"
	for piece in made.get_children():
		if piece is MeshInstance3D:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piece.set_meta(&"lod", &"detail")
	return made


static func _flat(b: PoiBuilder, r: Rect2, y: float, away: Vector3, tint: Color) -> void:
	b.face([Vector3(r.position.x, y, r.position.y), Vector3(r.end.x, y, r.position.y), Vector3(r.end.x, y, r.end.y), Vector3(r.position.x, y, r.end.y)], Vector3(r.get_center().x, y, r.get_center().y) + away, tint)


## Boards that run across the house, or square tiles in two shades. The joints are the dark floor
## beneath them.
static func _floor(b: PoiBuilder, r: Rect2, y: float, paint: Dictionary) -> void:
	var tint: Color = paint["floor"]
	b.clad(Surface.Kind.PLAIN)
	_flat(b, r, y + LIFT * 0.6, Vector3.DOWN, tint.darkened(0.45))
	var across: float = TILE if paint["tiled"] else BOARD
	for row in range(floori(r.position.y / across), ceili(r.end.y / across)):
		var x := r.position.x
		var dice := absi(row * 7919 + 13)
		var k := floori(r.position.x / TILE) if paint["tiled"] else 0
		while x < r.end.x - 0.01:
			var next: float = (k + 1) * TILE if paint["tiled"] else x + 1.5 + 0.35 * ((dice + k * 5) % 7)
			var shade := 0.07 * float(absi(row + k) % 2) if paint["tiled"] else 0.03 * ((dice + k * 3) % 5)
			var piece := Rect2(x, row * across, next - x, across).grow(-0.003 if paint["tiled"] else -0.0025).intersection(r)
			if piece.size.x > 0.01 and piece.size.y > 0.01:
				_flat(b, piece, y + LIFT * 1.6, Vector3.DOWN, tint.darkened(shade))
			x = next
			k += 1


## The inside of one outer wall on one floor, in the frame of that wall: the street is at +z.
static func _wall(b: PoiBuilder, wide: float, low: float, high: float, holes: Array, paint: Dictionary) -> void:
	var z := -Building.WALL * 0.5
	var half := wide * 0.5 - Building.WALL * 0.5
	for band: Array in [[low, low + PANEL, paint["panel"], Surface.Kind.PLAIN], [low + PANEL, high, paint["wall"], Surface.Kind.STUCCO]]:
		b.clad(band[3])
		for r: Rect2 in _cut_all(Rect2(-half, band[0], half * 2.0, band[1] - band[0]), holes):
			b.face([Vector3(r.position.x, r.position.y, z - LIFT), Vector3(r.end.x, r.position.y, z - LIFT), Vector3(r.end.x, r.end.y, z - LIFT), Vector3(r.position.x, r.end.y, z - LIFT)], Vector3(r.get_center().x, r.get_center().y, z), band[2])
	b.clad(Surface.Kind.PLAIN)
	var trim: Color = paint["trim"]
	for band: Array in [[low, 0.12, 0.022], [low + PANEL, 0.05, 0.03], [high - 0.07, 0.07, 0.03]]:
		for r: Rect2 in _cut_all(Rect2(-half, band[0], half * 2.0, band[1]), holes):
			b.box(Vector3(r.get_center().x, r.get_center().y, z - band[2] * 0.5), Vector3(r.size.x, r.size.y, band[2]), trim)
	# Upright boards on the panelling, clear of the holes.
	var count := roundi(half * 2.0 / 0.62)
	for k in range(1, count):
		var x := -half + k * half * 2.0 / count
		var strip := Rect2(x - 0.03, low + 0.12, 0.06, PANEL - 0.12)
		if not holes.any(func(hole: Rect2) -> bool: return hole.grow(0.08).intersects(strip)):
			b.box(Vector3(x, strip.get_center().y, z - 0.009), Vector3(0.06, strip.size.y, 0.018), (paint["panel"] as Color).lightened(0.08))
	for hole: Rect2 in holes:
		if hole.position.y < low - 0.3 or hole.position.y > high:
			continue
		var door := hole.position.y < low + 0.1
		var from := low if door else hole.position.y
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(hole.get_center().x + way * (hole.size.x * 0.5 + 0.035), (from + hole.end.y) * 0.5, z - 0.02), Vector3(0.07, hole.end.y - from, 0.04), trim)
		b.box(Vector3(hole.get_center().x, hole.end.y + 0.035, z - 0.022), Vector3(hole.size.x + 0.18, 0.07, 0.044), trim)
		if not door:
			b.box(Vector3(hole.get_center().x, hole.position.y - 0.02, z - 0.06), Vector3(hole.size.x + 0.2, 0.04, 0.12), trim)


static func _cut_all(full: Rect2, holes: Array) -> Array[Rect2]:
	var left: Array[Rect2] = [full]
	for hole: Rect2 in holes:
		var next: Array[Rect2] = []
		for piece in left:
			next.append_array(Building._cut(piece, hole))
		left = next
	return left.filter(func(r: Rect2) -> bool: return r.size.x > 0.01 and r.size.y > 0.005)
