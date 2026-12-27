class_name PoiParts
extends RefCounted
## The joinery shared by every kit: walls with real openings, recessed windows, doors,
## roofs with eaves and fascias, porches, stairs, rails and street furniture. Fronts face
## +z. Everything a person can bump into is solid; doorways and porches are open.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
const WALL := 0.3
## Stairs climb at this rise over run; a character can stand on 1.0.
const STAIR := 0.72


# Openings, in the plane of a wall: x from its middle, y from its foot.

static func window(x: float, y: float, w: float, h: float, lit := false) -> Dictionary:
	return {"kind": &"window", "at": Rect2(x - w * 0.5, y, w, h), "lit": lit, "clear": false}


## A window you can see through, for a place with an inside.
static func clear_window(x: float, y: float, w: float, h: float) -> Dictionary:
	return {"kind": &"window", "at": Rect2(x - w * 0.5, y, w, h), "lit": false, "clear": true}


## A window onto a room nobody can enter, whose glass still breaks.
static func room_window(x: float, y: float, w: float, h: float, lit := false) -> Dictionary:
	return {"kind": &"window", "at": Rect2(x - w * 0.5, y, w, h), "lit": lit, "clear": false, "breaks": true}


## A door that never opens, sealed with "boards" or a welded "steel" plate.
static func door(x: float, w := 1.1, h := 2.2, tint := P.TEAL, seal := &"boards") -> Dictionary:
	return {"kind": &"door", "at": Rect2(x - w * 0.5, 0, w, h), "tint": tint, "seal": seal}


## A way in. The live world hangs a door in it.
static func doorway(x: float, w := 1.5, h := 2.4, tint := P.TEAL) -> Dictionary:
	return {"kind": &"doorway", "at": Rect2(x - w * 0.5, 0, w, h), "tint": tint}


static func gap(x: float, w: float, h: float, y := 0.0) -> Dictionary:
	return {"kind": &"gap", "at": Rect2(x - w * 0.5, y, w, h)}


## A wall standing on y = 0 with its outer face at z = 0.
static func wall(b: PoiBuilder, wide: float, tall: float, tint: Color, holes: Array = [], trim := P.WHITE) -> void:
	var xs: Array[float] = [-wide * 0.5, wide * 0.5]
	var ys: Array[float] = [0.0, tall]
	for hole: Dictionary in holes:
		var r: Rect2 = hole["at"]
		for x: float in [r.position.x, r.end.x]:
			if not xs.has(x):
				xs.append(x)
		for y: float in [r.position.y, r.end.y]:
			if not ys.has(y):
				ys.append(y)
	xs.sort()
	ys.sort()
	# Upright strips, joined with the next strip where nothing changes.
	var open := {}
	for i in xs.size():
		var runs := {}
		if i < xs.size() - 1:
			var from := -1.0
			for j in ys.size():
				var filled := j < ys.size() - 1
				if filled:
					var middle := Vector2(xs[i] + xs[i + 1], ys[j] + ys[j + 1]) * 0.5
					for hole: Dictionary in holes:
						if (hole["at"] as Rect2).has_point(middle):
							filled = false
							break
				if filled and from < 0.0:
					from = ys[j]
				elif not filled and from >= 0.0:
					runs[Vector2(from, ys[j])] = true
					from = -1.0
		for run: Vector2 in open.keys():
			if not runs.has(run):
				var left: float = open[run]
				b.block(Vector3((left + xs[i]) * 0.5, (run.x + run.y) * 0.5, -WALL * 0.5), Vector3(xs[i] - left, run.y - run.x, WALL), tint)
				open.erase(run)
		for run: Vector2 in runs:
			if not open.has(run):
				open[run] = xs[i]
	for hole: Dictionary in holes:
		_fill(b, hole, trim)


static func _fill(b: PoiBuilder, hole: Dictionary, trim: Color) -> void:
	var r: Rect2 = hole["at"]
	var mid := r.get_center()
	var kind: StringName = hole["kind"]
	if kind == &"window":
		var back := Vector3(mid.x, mid.y, -0.2)
		if hole["clear"] or hole.get("breaks", false):
			b.opening(&"pane", Vector3(mid.x, r.position.y, -0.15), r.size, P.PANE_LIGHT, {"trim": trim})
			_surround(b, r, trim, true)
			if not hole["clear"]:
				_dark_room(b, r, hole["lit"])
			return
		b.solid_box(back, Vector3(r.size.x, r.size.y, 0.06))
		if hole["lit"]:
			b.skin = Coat.GLOW
			b.box(back, Vector3(r.size.x, r.size.y, 0.06), P.PANE_WARM)
			b.skin = Coat.MATTE
		else:
			# Two rooms in three have a light on after dark.
			b.skin = Coat.PANE if posmod(roundi(mid.x * 3.0) + roundi(mid.y * 5.0), 3) > 0 else Coat.MATTE
			b.box(back, Vector3(r.size.x, r.size.y, 0.06), P.PANE)
			b.skin = Coat.MATTE
			# One bold slanted glint, the way the art style draws glass.
			var was := b.use(Tier.DETAIL)
			var lean := minf(r.size.x, r.size.y) * 0.3
			var x := r.position.x + r.size.x * 0.22
			b.face([Vector3(x, r.position.y, -0.165), Vector3(x + r.size.x * 0.2, r.position.y, -0.165),
				Vector3(x + r.size.x * 0.2 + lean, r.end.y, -0.165), Vector3(x + lean, r.end.y, -0.165)], back + Vector3.FORWARD, P.PANE_LIGHT)
			b.use(was)
		_surround(b, r, trim, true)
		var was_tier := b.use(Tier.DETAIL)
		for k in range(1, maxi(roundi(r.size.x / 1.3), 1)):
			b.box(Vector3(r.position.x + r.size.x * k / maxi(roundi(r.size.x / 1.3), 1), mid.y, -0.13), Vector3(0.07, r.size.y, 0.08), trim)
		if r.size.y > 1.1:
			b.box(Vector3(mid.x, r.position.y + r.size.y * 0.62, -0.13), Vector3(r.size.x, 0.07, 0.08), trim)
		b.use(was_tier)
	elif kind == &"door":
		_surround(b, r, trim, false)
		if live_seal(b):
			# The live world hangs boards or a welded plate that can be pried off.
			b.opening(&"sealed", Vector3(mid.x, r.position.y, -0.15), r.size, hole["tint"], {"seal": hole["seal"], "live": true})
		else:
			b.block(Vector3(mid.x, mid.y, -0.2), Vector3(r.size.x, r.size.y, 0.08), hole["tint"])
			var was := b.use(Tier.DETAIL)
			b.box(Vector3(mid.x, r.position.y + r.size.y * 0.7, -0.15), Vector3(r.size.x * 0.6, r.size.y * 0.32, 0.04), P.PANE)
			b.box(Vector3(mid.x, r.position.y + r.size.y * 0.24, -0.15), Vector3(r.size.x * 0.6, r.size.y * 0.26, 0.05), (hole["tint"] as Color).darkened(0.18))
			b.box(Vector3(r.end.x - 0.14, r.position.y + r.size.y * 0.46, -0.11), Vector3(0.07, 0.18, 0.09), P.MUSTARD)
			b.use(was)
			_seal(b, r, hole["seal"])
	elif kind == &"doorway":
		_surround(b, r, trim, false)
		b.opening(&"door", Vector3(mid.x, r.position.y, -0.15), r.size, hole["tint"])


## What is behind the glass of a room nobody can enter: a dim wall and half-drawn curtains.
## After dark the lamp in there shows, as it does in the other windows.
static func _dark_room(b: PoiBuilder, r: Rect2, lit: bool) -> void:
	var mid := r.get_center()
	b.solid_box(Vector3(mid.x, mid.y, -0.27), Vector3(r.size.x, r.size.y, 0.06))
	b.skin = Coat.GLOW if lit else Coat.PANE
	b.box(Vector3(mid.x, mid.y, -0.27), Vector3(r.size.x, r.size.y, 0.06), P.PANE_WARM if lit else P.NAVY.darkened(0.35))
	b.skin = Coat.MATTE
	var was := b.use(Tier.DETAIL)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(mid.x + way * r.size.x * 0.4, mid.y, -0.22), Vector3(r.size.x * 0.2, r.size.y, 0.03), P.CREAM.darkened(0.12))
	b.use(was)


## Motel rooms and the fog-signal hut have no inside, so their seals stay part of the kit.
## Every other sealed door is hung live, and can be pried or shot off.
static func live_seal(b: PoiBuilder) -> bool:
	return b.current_group() not in [&"Motel", &"FogSignal"]


## Seen from across the street, this door is not a way in: planks nailed over it, or a steel
## plate welded to its frame.
static func _seal(b: PoiBuilder, r: Rect2, how: StringName) -> void:
	var mid := r.get_center()
	b.opening(&"sealed", Vector3(mid.x, r.position.y, 0.0), r.size, P.STEEL if how == &"steel" else P.TIMBER, {"seal": how})
	var was := b.use(Tier.DETAIL)
	if how == &"steel":
		var plate := Vector2(r.size.x + 0.34, r.size.y - 0.3)
		var y := r.position.y + 0.12 + plate.y * 0.5
		b.box(Vector3(mid.x, y, 0.1), Vector3(plate.x, plate.y, 0.05), P.STEEL)
		for part: float in [-0.3, 0.3]:
			b.box(Vector3(mid.x, y + plate.y * part, 0.14), Vector3(plate.x + 0.12, 0.16, 0.05), P.STEEL_DARK)
			for way: float in [-1.0, 1.0]:
				b.box(Vector3(mid.x + way * plate.x * 0.44, y + plate.y * part, 0.175), Vector3(0.07, 0.07, 0.04), P.CHARCOAL)
		# The weld, in burnt beads all the way round.
		for k in 9:
			var part := (k + 0.5) / 9.0 - 0.5
			for way: float in [-1.0, 1.0]:
				b.box(Vector3(mid.x + way * plate.x * 0.5, y + part * plate.y, 0.11), Vector3(0.05, 0.13, 0.06), P.RUST)
				if k % 2 == 0:
					b.box(Vector3(mid.x + part * plate.x, y + way * plate.y * 0.5, 0.11), Vector3(0.1, 0.05, 0.06), P.RUST)
		b.box(Vector3(mid.x, y, -WALL - 0.03), Vector3(r.size.x + 0.3, 0.3, 0.05), P.STEEL)
	else:
		var tints: Array[Color] = [P.TIMBER_LIGHT, P.TIMBER, P.TIMBER_LIGHT, P.TIMBER_DARK.lightened(0.12)]
		var leans: Array[float] = [6.0, -9.0, 8.0, -4.0]
		for k in 4:
			var spot := Vector3(mid.x, r.position.y + r.size.y * (0.18 + 0.22 * k), 0.12 + 0.012 * k)
			var turn := Basis(Vector3.BACK, deg_to_rad(leans[k]))
			b.box(spot, Vector3(r.size.x + 0.5, 0.21, 0.05), tints[k], turn)
			for way: float in [-1.0, 1.0]:
				for up: float in [-0.05, 0.05]:
					b.box(spot + turn * Vector3(way * (r.size.x * 0.5 + 0.15), up, 0.03), Vector3(0.035, 0.035, 0.02), P.CHARCOAL, turn)
		# And two on the inside, for whoever tries it from there.
		for k: int in [1, 2]:
			b.box(Vector3(mid.x, r.position.y + r.size.y * (0.18 + 0.22 * k), -WALL - 0.03), Vector3(r.size.x + 0.4, 0.21, 0.05), tints[k], Basis(Vector3.BACK, deg_to_rad(-leans[k])))
	b.use(was)


static func _surround(b: PoiBuilder, r: Rect2, trim: Color, sill: bool) -> void:
	var was := b.use(Tier.DETAIL)
	var mid := r.get_center()
	var edge := 0.13
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(mid.x + way * (r.size.x + edge) * 0.5, mid.y, 0.0), Vector3(edge, r.size.y, 0.14), trim)
	b.box(Vector3(mid.x, r.end.y + 0.09, 0.02), Vector3(r.size.x + edge * 2.0 + 0.12, 0.18, 0.2), trim)
	if sill:
		b.box(Vector3(mid.x, r.position.y - 0.06, 0.06), Vector3(r.size.x + edge * 2.0 + 0.16, 0.12, 0.28), trim)
	b.use(was)


## Four walls. Holes are listed front, back, right (+x), left (-x), each as seen from outside.
static func walls(b: PoiBuilder, wide: float, deep: float, tall: float, tint: Color, front: Array = [], back: Array = [], right: Array = [], left: Array = [], trim := P.WHITE) -> void:
	b.push(0, 0, deep * 0.5)
	wall(b, wide, tall, tint, front, trim)
	b.pop()
	b.push(0, 0, -deep * 0.5, 180)
	wall(b, wide, tall, tint, back, trim)
	b.pop()
	b.push(wide * 0.5, 0, 0, 90)
	wall(b, deep - WALL * 2.0, tall, tint, right, trim)
	b.pop()
	b.push(-wide * 0.5, 0, 0, -90)
	wall(b, deep - WALL * 2.0, tall, tint, left, trim)
	b.pop()


# Roofs. y = 0 is the top of the walls.

## A pitched roof whose ridge runs along x, with its gable walls, eaves and fascias.
static func gable(b: PoiBuilder, wide: float, deep: float, rise: float, tint: Color, wall_tint: Color, trim := P.WHITE, over := 0.6, solid := true) -> void:
	var half := deep * 0.5
	var fall := rise / half
	var low := -fall * over
	var thick := 0.24
	var x := wide * 0.5 + over
	for way: float in [-1.0, 1.0]:
		var z := (half + over) * way
		b.hull([Vector3(-x, rise, 0), Vector3(x, rise, 0), Vector3(x, low, z), Vector3(-x, low, z),
			Vector3(-x, rise + thick, 0), Vector3(x, rise + thick, 0), Vector3(x, low + thick, z), Vector3(-x, low + thick, z)], tint, solid)
		b.push(0, 0, 0, 0.0 if way > 0.0 else 180.0)
		b.box(Vector3(0, low + thick * 0.35, half + over + 0.05), Vector3(x * 2.0 + 0.1, 0.32, 0.1), trim)
		var was := b.use(Tier.DETAIL)
		# Raised seams down the slope.
		var seams := maxi(roundi(wide / 1.5), 3)
		for k in range(1, seams):
			var sx := lerpf(-x, x, float(k) / seams)
			b.bar(Vector3(sx, rise + thick, 0.02), Vector3(sx, low + thick, half + over - 0.02), 0.07, 0.1, tint.darkened(0.14))
		b.use(was)
		for side: float in [-1.0, 1.0]:
			b.bar(Vector3(side * (x + 0.03), rise + thick * 0.45, 0), Vector3(side * (x + 0.03), low + thick * 0.45, half + over + 0.08), 0.1, 0.34, trim)
		b.pop()
	b.box(Vector3(0, rise + thick + 0.03, 0), Vector3(x * 2.0 + 0.06, 0.14, 0.4), tint.darkened(0.14))
	for way: float in [-1.0, 1.0]:
		var outer := way * wide * 0.5
		b.push(outer, 0, 0, 90)
		var z0 := -WALL if way > 0.0 else 0.0
		b.prism([Vector2(-half, 0), Vector2(half, 0), Vector2(0, rise)], z0, z0 + WALL, wall_tint, solid)
		b.pop()


## A four-sided roof running up to a short ridge or a point.
static func hip(b: PoiBuilder, wide: float, deep: float, rise: float, tint: Color, trim := P.WHITE, over := 0.8) -> void:
	var low := Rect2(-wide * 0.5 - over, -deep * 0.5 - over, wide + over * 2.0, deep + over * 2.0)
	var ridge := maxf(wide - deep, 0.0) * 0.5 + 0.12
	b.block(Vector3(0, 0.1, 0), Vector3(low.size.x + 0.12, 0.26, low.size.y + 0.12), trim)
	b.hull(PoiBuilder.corners_of(low, 0.23, Rect2(-ridge, -0.12, ridge * 2.0, 0.24), rise), tint)
	var was := b.use(Tier.DETAIL)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.bar(Vector3(x * low.end.x, 0.27, z * low.end.y), Vector3(x * ridge, rise + 0.03, z * 0.12), 0.16, 0.12, tint.darkened(0.16))
	b.use(was)


## A flat roof behind a parapet with a stepped cornice.
static func parapet(b: PoiBuilder, wide: float, deep: float, tall: float, tint: Color, trim: Color) -> void:
	b.block(Vector3(0, 0.12, 0), Vector3(wide, 0.24, deep), P.STONE)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(0, tall * 0.5, way * (deep * 0.5 - 0.14)), Vector3(wide, tall, 0.28), tint)
		b.block(Vector3(way * (wide * 0.5 - 0.14), tall * 0.5, 0), Vector3(0.28, tall, deep - 0.56), tint)
		b.box(Vector3(0, tall + 0.06, way * (deep * 0.5 - 0.12)), Vector3(wide + 0.36, 0.16, 0.52), trim)
		b.box(Vector3(way * (wide * 0.5 - 0.12), tall + 0.06, 0), Vector3(0.52, 0.16, deep - 0.3), trim)
	var was := b.use(Tier.DETAIL)
	b.box(Vector3(0, tall - 0.2, deep * 0.5 + 0.08), Vector3(wide + 0.16, 0.2, 0.2), trim)
	b.box(Vector3(0, 0.02, deep * 0.5 + 0.05), Vector3(wide + 0.1, 0.16, 0.14), trim)
	var blocks := maxi(roundi(wide / 0.9), 2)
	for k in blocks + 1:
		b.box(Vector3(lerpf(-wide * 0.5 + 0.12, wide * 0.5 - 0.12, float(k) / blocks), tall - 0.38, deep * 0.5 + 0.1), Vector3(0.18, 0.28, 0.2), trim)
	b.use(was)
	roof_box(b, Vector3(wide * 0.2, 0.24, -deep * 0.15))
	roof_vent(b, Vector3(-wide * 0.25, 0.24, -deep * 0.1))


static func roof_box(b: PoiBuilder, foot: Vector3) -> void:
	var was := b.use(Tier.DETAIL)
	b.block(foot + Vector3(0, 0.55, 0), Vector3(1.7, 1.0, 1.3), P.STEEL)
	for k in 4:
		b.box(foot + Vector3(0, 0.3 + k * 0.18, 0.67), Vector3(1.4, 0.07, 0.05), P.STEEL_DARK)
	b.turned([Vector2(0, 0), Vector2(0.45, 0), Vector2(0.45, 0.14), Vector2(0, 0.14)], 10, [P.STEEL_DARK], foot + Vector3(0, 1.05, 0))
	b.use(was)


static func roof_vent(b: PoiBuilder, foot: Vector3) -> void:
	var was := b.use(Tier.DETAIL)
	b.turned([Vector2(0.18, -0.4), Vector2(0.18, 0.7), Vector2(0.42, 0.72), Vector2(0.42, 0.85), Vector2(0, 1.1)], 10, [P.STEEL], foot)
	b.use(was)


static func chimney(b: PoiBuilder, x: float, z: float, foot: float, top: float, size := 1.3) -> void:
	b.block(Vector3(x, (foot + top) * 0.5, z), Vector3(size, top - foot, size), P.STONE)
	b.box(Vector3(x, top + 0.1, z), Vector3(size + 0.35, 0.25, size + 0.35), P.STONE_LIGHT)
	var was := b.use(Tier.DETAIL)
	b.turned([Vector2(0.28, 0.2), Vector2(0.22, 0.75), Vector2(0, 0.75)], 8, [P.BRICK], Vector3(x, top, z))
	# Courses of proud stones.
	var rows := floori((top - foot) / 0.7)
	for k in rows:
		var y := foot + 0.35 + k * 0.7
		for side in 4:
			var turn := Basis(Vector3.UP, side * PI * 0.5)
			var off := -0.28 if (k + side) % 2 == 0 else 0.26
			b.box(Vector3(x, y, z) + turn * Vector3(off * size, 0, size * 0.5 + 0.02), Vector3(size * 0.42, 0.34, 0.1), P.STONE_LIGHT if k % 2 == 0 else P.STONE.darkened(0.12), turn)
	b.use(was)


# Porches, awnings, stairs, rails

## A sloped awning over a front, hung at y, with a striped top and a scalloped edge.
static func awning(b: PoiBuilder, x: float, y: float, z: float, wide: float, out: float, tint: Color, other := P.WHITE) -> void:
	var stripes := maxi(roundi(wide / 0.75), 2)
	var each := wide / stripes
	var fall := out * 0.38
	for k in stripes:
		var x0 := x - wide * 0.5 + k * each
		var paint := tint if k % 2 == 0 else other
		b.hull([Vector3(x0, y - 0.07, z), Vector3(x0 + each, y - 0.07, z), Vector3(x0 + each, y - fall - 0.07, z + out), Vector3(x0, y - fall - 0.07, z + out),
			Vector3(x0, y, z), Vector3(x0 + each, y, z), Vector3(x0 + each, y - fall, z + out), Vector3(x0, y - fall, z + out)], paint, false)
		var was := b.use(Tier.DETAIL)
		b.prism([Vector2(x0, y - fall), Vector2(x0, y - fall - 0.24), Vector2(x0 + each * 0.5, y - fall - 0.4), Vector2(x0 + each, y - fall - 0.24), Vector2(x0 + each, y - fall)], z + out - 0.03, z + out + 0.03, paint, false)
		b.use(was)
	b.solid_hull([Vector3(x - wide * 0.5, y - 0.07, z), Vector3(x + wide * 0.5, y - 0.07, z), Vector3(x + wide * 0.5, y - fall - 0.07, z + out), Vector3(x - wide * 0.5, y - fall - 0.07, z + out),
		Vector3(x - wide * 0.5, y, z), Vector3(x + wide * 0.5, y, z), Vector3(x + wide * 0.5, y - fall, z + out), Vector3(x - wide * 0.5, y - fall, z + out)])


## Posts, beam and a lean-to roof over a walk, from z outwards. Clear height is `tall`.
static func porch(b: PoiBuilder, x: float, z: float, wide: float, out: float, tall: float, roof: Color, post := P.WHITE, posts := 0) -> void:
	# Never an odd number: the middle one would stand in the doorway.
	var count := posts if posts > 1 else maxi(roundi(wide / 6.4), 1) * 2
	var edge := z + out - 0.25
	for k in count:
		var px := x + lerpf(-wide * 0.5 + 0.2, wide * 0.5 - 0.2, float(k) / (count - 1))
		b.block(Vector3(px, tall * 0.5, edge), Vector3(0.2, tall, 0.2), post)
		var was := b.use(Tier.DETAIL)
		b.box(Vector3(px, 0.18, edge), Vector3(0.32, 0.36, 0.32), post)
		b.box(Vector3(px, tall - 0.08, edge), Vector3(0.32, 0.14, 0.32), post)
		for way: float in [-1.0, 1.0]:
			if absf(px + way * 0.6 - x) < wide * 0.5:
				b.bar(Vector3(px, tall - 0.65, edge), Vector3(px + way * 0.6, tall, edge), 0.1, 0.1, post)
		b.use(was)
	b.block(Vector3(x, tall + 0.12, edge), Vector3(wide, 0.24, 0.24), post)
	var up := out * 0.28
	b.hull([Vector3(x - wide * 0.5 - 0.2, tall + 0.24 + up, z), Vector3(x + wide * 0.5 + 0.2, tall + 0.24 + up, z), Vector3(x + wide * 0.5 + 0.2, tall + 0.2, z + out + 0.15), Vector3(x - wide * 0.5 - 0.2, tall + 0.2, z + out + 0.15),
		Vector3(x - wide * 0.5 - 0.2, tall + 0.42 + up, z), Vector3(x + wide * 0.5 + 0.2, tall + 0.42 + up, z), Vector3(x + wide * 0.5 + 0.2, tall + 0.38, z + out + 0.15), Vector3(x - wide * 0.5 - 0.2, tall + 0.38, z + out + 0.15)], roof)
	b.box(Vector3(x, tall + 0.28, z + out + 0.18), Vector3(wide + 0.5, 0.24, 0.08), post)


## A handrail between two places on one floor or slope, `y` being the floor.
static func rail(b: PoiBuilder, from: Vector3, to: Vector3, tint: Color, tall := 1.05, bars := 2) -> void:
	var was := b.use(Tier.DETAIL)
	var up := Vector3.UP * tall
	b.bar(from + up, to + up, 0.09, 0.09, tint)
	for k in range(1, bars):
		b.bar(from + up * (float(k) / bars), to + up * (float(k) / bars), 0.05, 0.05, tint)
	var posts := maxi(ceili(from.distance_to(to) / 1.8), 1)
	for k in posts + 1:
		var foot := from.lerp(to, float(k) / posts)
		b.box(foot + up * 0.5, Vector3(0.08, tall, 0.08), tint)
	b.use(was)
	var side := (to - from).cross(Vector3.UP).normalized() * 0.04
	b.solid_hull([from - side, from + side, to + side, to - side, from - side + up, from + side + up, to + side + up, to - side + up])


## A straight flight between two floors, solid as a slope through the tread noses.
static func flight(b: PoiBuilder, from: Vector3, to: Vector3, wide: float, tread: Color, side_tint: Color, rails := 3) -> void:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var way := flat.normalized()
	var side := way.cross(Vector3.UP) * wide * 0.5
	var steps := maxi(roundi((to.y - from.y) / 0.19), 1)
	var was := b.use(Tier.DETAIL)
	for k in steps:
		var spot := from + flat * ((k + 0.5) / steps)
		spot.y = from.y + (to.y - from.y) * (k + 1.0) / steps - 0.09
		b.box(spot, Vector3(wide, 0.08, flat.length() / steps + 0.05), tread, PoiBuilder.along(way))
	b.use(was)
	for edge: float in [-1.0, 1.0]:
		b.bar(from + side * edge - Vector3.UP * 0.15, to + side * edge - Vector3.UP * 0.15, 0.09, 0.32, side_tint)
	var under := Vector3.DOWN * 0.22
	b.solid_hull([from - side + under, from + side + under, to + side + under, to - side + under, from - side, from + side, to + side, to - side])
	if rails & 1:
		rail(b, from + side * 1.04, to + side * 1.04, side_tint)
	if rails & 2:
		rail(b, from - side * 1.04, to - side * 1.04, side_tint)


## Flights that double back beside a tower. They run along x in two lanes, the outer lane
## first, and finish on the inner landing at -x with its inner edge open at z = 0.
## Needs an even number of flights. `foot` is the ground here.
static func stair_tower(b: PoiBuilder, flights: int, top: float, foot: float, tread: Color, frame: Color, lane := 1.25) -> void:
	var rise := (top - foot) / flights
	var run := rise / STAIR
	var end := run * 0.5
	var deep := 1.4
	var outer := lane * 1.5 + 0.1
	var inner := lane * 0.5
	for k in flights:
		var going := 1.0 if k % 2 == 0 else -1.0
		var z := outer if k % 2 == 0 else inner
		var y := foot + k * rise
		# Only the first flight has an open foot on the ground.
		flight(b, Vector3(-end * going, y, z), Vector3(end * going, y + rise, z), lane - 0.1, tread, frame)
		var x := (end + deep * 0.5) * going
		var last := k == flights - 1
		b.block(Vector3(x, y + rise - 0.07, lane + 0.05), Vector3(deep, 0.14, lane * 2.0 + 0.1), tread)
		var far := (end + deep) * going
		var h := y + rise
		rail(b, Vector3(far, h, 0.05), Vector3(far, h, lane * 2.0 + 0.05), frame)
		rail(b, Vector3(end * going, h, lane * 2.0 + 0.05), Vector3(far, h, lane * 2.0 + 0.05), frame)
		if last:
			rail(b, Vector3(end * going, h, lane + 0.05), Vector3(end * going, h, lane * 2.0 + 0.05), frame)
		else:
			rail(b, Vector3(end * going, h, 0.05), Vector3(far, h, 0.05), frame)
	for x: float in [-end - deep + 0.1, -end - 0.12, end + 0.12, end + deep - 0.1]:
		for z: float in [-0.1, lane * 2.0 + 0.18]:
			# The posts of the open foot stand clear of the way up.
			b.leg(x, z, top - 0.14 if x < 0.0 else top - rise - 0.14, 0.16, frame)
	var was := b.use(Tier.DETAIL)
	for k in flights - 1:
		var y := foot + k * rise
		for x: float in [-end - deep + 0.1, end + deep - 0.1]:
			b.bar(Vector3(x, y, 0.12), Vector3(x, y + rise, lane * 2.0 + 0.16), 0.08, 0.08, frame)
	b.use(was)


## Crossed braces between two uprights, as tubes or timbers.
static func cross(b: PoiBuilder, a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, thick: float, tint: Color) -> void:
	b.bar(a0, b1, thick, thick, tint)
	b.bar(b0, a1, thick, thick, tint)


# Street furniture

static func streetlamp(b: PoiBuilder, x: float, z: float, yaw := 0.0, tint := P.CHARCOAL) -> void:
	b.push(x, 0, z, yaw)
	var was := b.use(Tier.DETAIL)
	var foot := b.leg(0, 0, 0.35, 0.36, P.CONCRETE)
	b.solid_box(Vector3(0, (5.0 + foot) * 0.5, 0), Vector3(0.18, 5.0 - foot, 0.18))
	b.turned([Vector2(0.2, 0.3), Vector2(0.11, 0.8), Vector2(0.08, 4.9), Vector2(0, 5.0)], 8, [tint])
	b.bar(Vector3(0, 4.75, 0), Vector3(0, 5.05, 1.1), 0.08, 0.08, tint)
	b.box(Vector3(0, 5.05, 1.25), Vector3(0.42, 0.14, 0.75), tint)
	b.skin = Coat.GLOW
	b.box(Vector3(0, 4.95, 1.25), Vector3(0.32, 0.08, 0.6), P.WARM)
	b.lamp_head(Vector3(0, 4.9, 1.25))
	b.skin = Coat.MATTE
	b.use(was)
	b.pop()


static func bench(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := 0.0) -> void:
	b.push(x, y, z, yaw)
	var was := b.use(Tier.DETAIL)
	b.solid_box(Vector3(0, 0.25, 0), Vector3(1.8, 0.5, 0.55))
	for k in 3:
		b.box(Vector3(0, 0.47, -0.18 + k * 0.18), Vector3(1.8, 0.06, 0.15), P.TIMBER_LIGHT)
	for k in 2:
		b.box(Vector3(0, 0.7 + k * 0.2, -0.3), Vector3(1.8, 0.15, 0.06), P.TIMBER_LIGHT)
	for side: float in [-0.7, 0.7]:
		b.box(Vector3(side, 0.22, 0), Vector3(0.09, 0.44, 0.5), P.CHARCOAL)
		b.box(Vector3(side, 0.7, -0.34), Vector3(0.08, 0.6, 0.06), P.CHARCOAL)
	b.use(was)
	b.pop()


static func planter(b: PoiBuilder, x: float, z: float, wide := 2.4, deep := 1.2, y := 0.0, flowers := P.RED) -> void:
	b.push(x, y, z)
	var was := b.use(Tier.DETAIL)
	b.block(Vector3(0, 0.27, 0), Vector3(wide, 0.54, deep), P.BRICK)
	b.box(Vector3(0, 0.56, 0), Vector3(wide + 0.14, 0.1, deep + 0.14), P.CREAM)
	b.box(Vector3(0, 0.6, 0), Vector3(wide - 0.2, 0.06, deep - 0.2), P.SOIL)
	var count := maxi(roundi(wide / 0.8), 1)
	for k in count:
		var px := lerpf(-wide * 0.5 + 0.45, wide * 0.5 - 0.45, 0.5 if count == 1 else float(k) / (count - 1))
		b.turned([Vector2(0.2, 0), Vector2(0.44, 0.3), Vector2(0.26, 0.6), Vector2(0, 0.7)], 6, [P.LEAF], Vector3(px, 0.58, 0))
		for n in 3:
			var out := Vector2.from_angle(n * 2.1 + k) * 0.28
			b.box(Vector3(px + out.x, 1.1, out.y), Vector3(0.14, 0.12, 0.14), flowers)
	b.use(was)
	b.pop()


## A shade tree standing in a square of open soil.
static func tree(b: PoiBuilder, x: float, z: float, size := 1.0) -> void:
	var y := b.ground(x, z)
	b.push(x, y, z)
	b.solid_box(Vector3(0, 1.2 * size, 0), Vector3(0.45, 2.6 * size, 0.45))
	b.turned([Vector2(0.36, -0.6), Vector2(0.22, 2.7)], 6, [P.TIMBER_DARK], Vector3.ZERO, Basis.from_scale(Vector3.ONE * size))
	b.turned([Vector2(0, 1.9), Vector2(1.9, 2.6), Vector2(2.3, 3.8), Vector2(1.5, 5.0), Vector2(0, 5.6)], 7, [P.LEAF], Vector3.ZERO, Basis.from_scale(Vector3.ONE * size))
	b.turned([Vector2(0, 0), Vector2(1.2, 0.5), Vector2(1.1, 1.5), Vector2(0, 2.1)], 6, [P.LEAF.lightened(0.14)], Vector3(0.7, 3.9, 0.5) * size, Basis.from_scale(Vector3.ONE * size))
	b.pop()


static func crate(b: PoiBuilder, x: float, y: float, z: float, size := 1.0, tint := P.TIMBER_LIGHT, yaw := 0.0) -> void:
	b.push(x, y, z, yaw)
	var was := b.use(Tier.DETAIL)
	b.block(Vector3(0, size * 0.5, 0), Vector3(size, size, size), tint)
	for edge: float in [0.08, 0.92]:
		b.box(Vector3(0, size * edge, 0), Vector3(size + 0.06, size * 0.14, size + 0.06), tint.darkened(0.22))
	b.use(was)
	b.pop()


static func barrel(b: PoiBuilder, x: float, y: float, z: float, tint := P.SKY) -> void:
	var was := b.use(Tier.DETAIL)
	b.drum(Vector3(x, y, z), 0.32, 0.95, tint, 10)
	for h: float in [0.28, 0.62]:
		b.turned([Vector2(0.32, 0), Vector2(0.355, 0.03), Vector2(0.32, 0.06)], 10, [tint.darkened(0.2)], Vector3(x, y + h, z))
	b.use(was)


static func bollard(b: PoiBuilder, x: float, z: float, y := 0.0, tint := P.MUSTARD) -> void:
	var was := b.use(Tier.DETAIL)
	b.drum(Vector3(x, y - 0.3, z), 0.13, 1.25, tint, 8)
	b.turned([Vector2(0.14, 0), Vector2(0.14, 0.14)], 8, [P.WHITE], Vector3(x, y + 0.6, z))
	b.use(was)


## A tall roadside sign: two posts, a stack of boards and a lit edge.
static func pylon(b: PoiBuilder, x: float, z: float, yaw: float, tall: float, title: String, title_tint: Color, board: Color, lines: Array[String] = []) -> void:
	b.push(x, 0, z, yaw)
	for side: float in [-1.35, 1.35]:
		b.leg(side, 0, tall, 0.26, P.STEEL_DARK)
	var wide := maxf(title.length() * 0.78 + 0.9, 3.6)
	b.block(Vector3(0, tall - 1.0, 0), Vector3(wide, 1.9, 0.42), board)
	b.box(Vector3(0, tall + 0.08, 0), Vector3(wide + 0.3, 0.2, 0.6), P.WHITE)
	b.box(Vector3(0, tall - 2.02, 0), Vector3(wide + 0.3, 0.16, 0.6), P.WHITE)
	for face_yaw: float in [0.0, 180.0]:
		b.push(0, 0, 0, face_yaw)
		b.letter(title, Vector3(0, tall - 1.0, 0.24), 1.0, title_tint, true)
		for k in lines.size():
			var y := tall - 2.7 - k * 0.95
			if face_yaw == 0.0:
				b.block(Vector3(0, y, 0), Vector3(3.4, 0.85, 0.3), P.CREAM)
			b.letter(lines[k], Vector3(0, y, 0.18), 0.48, P.CHARCOAL)
		b.pop()
	b.pop()


## A riveted tank on braced legs with a walkway round it, seen from kilometres away.
static func water_tower(b: PoiBuilder, x: float, z: float, tall: float, radius: float, title: String, tank: Color, band: Color, yaw := 0.0) -> void:
	var was := b.use(Tier.SKYLINE)
	b.push(x, 0, z)
	var count := 6 if radius > 3.0 else 4
	var spread := radius * 1.25
	var tops: Array[Vector3] = []
	var feet: Array[Vector3] = []
	for k in count:
		var way := Vector2.from_angle(TAU * (k + 0.5) / count)
		var foot := way * spread
		b.leg(foot.x, foot.y, 0.5, 1.1, P.CONCRETE)
		feet.append(Vector3(foot.x, 0.4, foot.y))
		tops.append(Vector3(way.x * radius * 0.86, tall, way.y * radius * 0.86))
		b.bar(feet[-1], tops[-1], 0.34, 0.34, P.STEEL, true)
	var bays := 3
	for k in count:
		var next := (k + 1) % count
		for bay in bays:
			var low := float(bay) / bays
			var high := float(bay + 1) / bays
			cross(b, feet[k].lerp(tops[k], low), feet[k].lerp(tops[k], high), feet[next].lerp(tops[next], low), feet[next].lerp(tops[next], high), 0.11, P.STEEL_DARK)
			b.bar(feet[k].lerp(tops[k], high), feet[next].lerp(tops[next], high), 0.2, 0.2, P.STEEL)
	b.pipe(Vector3(0, -0.6, 0), Vector3(0, tall, 0), 0.42, P.STEEL, 10)
	b.solid_box(Vector3(0, tall * 0.5, 0), Vector3(0.7, tall + 1.0, 0.7))
	var body := radius * 1.25
	b.turned([Vector2(0.42, -radius * 0.3), Vector2(radius * 0.7, -radius * 0.16), Vector2(radius, 0.5), Vector2(radius, 0.5 + body * 0.3), Vector2(radius, 0.5 + body * 0.74), Vector2(radius, 0.5 + body), Vector2(radius * 1.07, 0.5 + body), Vector2(radius * 1.07, 0.7 + body), Vector2(0.35, 0.7 + body + radius * 0.55), Vector2(0, 1.3 + body + radius * 0.6)],
		20, [tank, tank, tank, band, tank, band, band, band, band], Vector3(0, tall, 0))
	b.drum(Vector3(0, tall - 0.05, 0), radius * 0.98, body + 0.8, tank, 12, true)
	# The walkway.
	b.turned([Vector2(radius * 0.9, 0), Vector2(radius + 1.25, 0), Vector2(radius + 1.25, 0.14), Vector2(radius * 0.9, 0.14)], 20, [P.STEEL_DARK], Vector3(0, tall + 0.3, 0))
	b.drum(Vector3(0, tall + 0.3, 0), radius + 1.2, 0.14, P.STEEL_DARK, 12, true)
	b.use(Tier.SHELL)
	# A gap in the rail where the live ladder meets the walkway.
	var sides := 16
	var ang := TAU * 0.5 / float(count)
	var nearest := posmod(roundi(ang / TAU * float(sides)), sides)
	var skip: Array[int] = [nearest, posmod(nearest - 1, sides)]
	ring_rail(b, tall + 0.44, radius + 1.2, sides, P.MUSTARD, skip)
	b.ring_sign(title, tall + 0.5 + body * 0.52, radius, body * 0.34, P.NAVY, yaw)
	b.ring_sign(title, tall + 0.5 + body * 0.52, radius, body * 0.34, P.NAVY, yaw + 180.0)
	b.use(Tier.DETAIL)
	# The live world hangs a climbable ladder on this first leg.
	b.pop()
	b.use(was)


static func ring_rail(b: PoiBuilder, y: float, radius: float, sides: int, tint: Color, skip: Array[int] = []) -> void:
	for k in sides:
		if skip.has(k):
			continue
		var a := Vector2.from_angle(TAU * k / sides) * radius
		var c := Vector2.from_angle(TAU * (k + 1) / sides) * radius
		rail(b, Vector3(a.x, y, a.y), Vector3(c.x, y, c.y), tint)


## A mast of lattice steel held by guys, with dishes and a red light.
static func radio_mast(b: PoiBuilder, x: float, z: float, tall: float, reach: float) -> void:
	var was := b.use(Tier.SKYLINE)
	b.push(x, 0, z)
	var foot := b.leg(0, 0, b.ground(0, 0) + 0.4, 1.8, P.CONCRETE) + PoiBuilder.BURY
	var legs: Array[Vector3] = []
	for k in 3:
		var way := Vector2.from_angle(TAU * k / 3.0) * 0.42
		legs.append(Vector3(way.x, 0, way.y))
		b.bar(legs[k] + Vector3.UP * foot, legs[k] + Vector3.UP * tall, 0.11, 0.11, P.RED)
	b.solid_box(Vector3(0, tall * 0.5, 0), Vector3(0.7, tall, 0.7))
	var bays := roundi(tall / 1.5)
	for k in bays:
		var tint := P.RED if floori(k / 3.0) % 2 == 0 else P.WHITE
		for n in 3:
			var from := legs[n] + Vector3.UP * (foot + 0.4 + (tall - foot - 0.4) * k / bays)
			var to := legs[(n + 1) % 3] + Vector3.UP * (foot + 0.4 + (tall - foot - 0.4) * (k + 1) / bays)
			b.bar(from, to, 0.08, 0.08, tint)
			b.bar(from, legs[n] + Vector3.UP * to.y, 0.14, 0.14, tint)
	b.bar(Vector3(0, tall, 0), Vector3(0, tall + 3.2, 0), 0.07, 0.07, P.WHITE)
	b.skin = Coat.GLOW
	b.box(Vector3(0, tall + 0.2, 0), Vector3(0.36, 0.4, 0.36), Color("ff5a3c"))
	b.skin = Coat.MATTE
	b.use(Tier.SHELL)
	for k in 3:
		var way := Vector2.from_angle(TAU * k / 3.0 + 0.5) * reach
		var y := b.ground(way.x, way.y)
		b.leg(way.x, way.y, y + 0.3, 0.7, P.CONCRETE)
		for h: float in [0.5, 0.95]:
			b.bar(Vector3(way.x, y + 0.3, way.y), Vector3(0, tall * h, 0), 0.045, 0.045, P.CHARCOAL)
	dish(b, Vector3(0.7, tall * 0.62, 0), 30.0, 10.0, 0.9)
	dish(b, Vector3(-0.5, tall * 0.74, -0.5), 215.0, 5.0, 0.7)
	for k in 4:
		var turn := Basis(Vector3.UP, k * PI * 0.5)
		b.box(turn * Vector3(0.62, 0, 0) + Vector3.UP * tall * 0.88, Vector3(0.16, 1.5, 0.3), P.WHITE, turn)
	b.pop()
	b.use(was)


static func dish(b: PoiBuilder, mid: Vector3, yaw: float, tilt: float, radius: float, tint := P.WHITE) -> void:
	# The bowl opens along its own +y; lean that over to face out.
	var turn := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(90.0 - tilt))
	b.turned([Vector2(0, 0), Vector2(radius * 0.6, radius * 0.12), Vector2(radius, radius * 0.4), Vector2(radius * 1.05, radius * 0.4), Vector2(radius * 1.05, radius * 0.32), Vector2(radius * 0.6, 0.0), Vector2(0, -radius * 0.14)], 14, [tint, tint, tint, tint, tint.darkened(0.12)], mid, turn)
	b.turned([Vector2(0, 0), Vector2(radius, radius * 0.4)], 14, [tint.darkened(0.2)], mid + turn * Vector3(0, 0.02, 0), turn * Basis.IDENTITY)
	b.bar(mid, mid + turn * Vector3(0, radius * 0.85, 0), 0.05, 0.05, P.CHARCOAL)
	b.box(mid + turn * Vector3(0, radius * 0.85, 0), Vector3.ONE * 0.16, P.RED)


## A round landing pad on its own footing, marked and lit.
static func helipad(b: PoiBuilder, x: float, z: float, top: float, radius: float) -> void:
	b.push(x, top, z)
	var sides := 12
	var spots: Array[Vector2] = []
	var low := 0.0
	for k in 25:
		spots.append(Vector2.from_angle(k * 2.4) * radius * sqrt(k / 24.0))
		low = minf(low, b.ground(spots[k].x, spots[k].y))
	var foot := low - PoiBuilder.BURY
	b.note(spots, 0.0, foot, true)
	b.drum(Vector3(0, foot, 0), radius, -foot, P.CONCRETE, 24)
	b.turned([Vector2(radius + 0.18, -0.5), Vector2(radius + 0.18, 0.02), Vector2(radius - 0.35, 0.03)], 24, [P.MUSTARD])
	var was := b.use(Tier.DETAIL)
	b.turned([Vector2(radius * 0.72, 0.05), Vector2(radius * 0.63, 0.05)], 24, [P.WHITE])
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * radius * 0.2, 0.03, 0), Vector3(radius * 0.1, 0.05, radius * 0.66), P.WHITE)
	b.box(Vector3(0, 0.03, 0), Vector3(radius * 0.32, 0.05, radius * 0.1), P.WHITE)
	for k in 12:
		var way := Vector2.from_angle(TAU * (k + 0.5) / 12.0) * (radius - 0.2)
		b.box(Vector3(way.x, 0.1, way.y), Vector3(0.22, 0.2, 0.22), P.CHARCOAL)
		b.skin = Coat.GLOW
		b.box(Vector3(way.x, 0.25, way.y), Vector3(0.18, 0.12, 0.18), Color("ffcf4a") if k % 3 else Color("8dff9c"))
		b.skin = Coat.MATTE
	b.use(was)
	b.pop()


## An open timber or steel shelter with tables.
static func ramada(b: PoiBuilder, x: float, z: float, yaw: float, wide: float, deep: float, roof: Color, post: Color) -> void:
	b.push(x, 0, z, yaw)
	var top := maxf(b.survey(Rect2(-wide * 0.5, -deep * 0.5, wide, deep)).y, 0.0) + 0.1
	b.plinth(Rect2(-wide * 0.5, -deep * 0.5, wide, deep), top, P.PAVING, P.CONCRETE)
	b.push(0, top, 0)
	for px: float in [-1.0, 1.0]:
		for pz: float in [-1.0, 1.0]:
			b.block(Vector3(px * (wide * 0.5 - 0.4), 1.45, pz * (deep * 0.5 - 0.4)), Vector3(0.28, 2.9, 0.28), post)
			b.box(Vector3(px * (wide * 0.5 - 0.4), 0.3, pz * (deep * 0.5 - 0.4)), Vector3(0.6, 0.6, 0.6), P.STONE)
	b.push(0, 2.9, 0)
	gable(b, wide, deep, deep * 0.24, roof, post, P.WHITE, 0.7)
	b.pop()
	for k in maxi(roundi(wide / 4.5), 1):
		var count := maxi(roundi(wide / 4.5), 1)
		picnic_table(b, lerpf(-wide * 0.5, wide * 0.5, (k + 0.5) / count), 0)
	b.pop()
	b.pop()


static func picnic_table(b: PoiBuilder, x: float, z: float, y := 0.0) -> void:
	var was := b.use(Tier.DETAIL)
	b.block(Vector3(x, y + 0.75, z), Vector3(2.0, 0.09, 0.85), P.TIMBER_LIGHT)
	b.solid_box(Vector3(x, y + 0.36, z), Vector3(1.6, 0.72, 1.5))
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(x, y + 0.45, z + way * 0.78), Vector3(2.0, 0.08, 0.3), P.TIMBER_LIGHT)
		b.bar(Vector3(x + way * 0.7, y, z - 0.75), Vector3(x + way * 0.7, y + 0.72, z + 0.2), 0.09, 0.09, P.TIMBER_DARK)
		b.bar(Vector3(x + way * 0.7, y, z + 0.75), Vector3(x + way * 0.7, y + 0.72, z - 0.2), 0.09, 0.09, P.TIMBER_DARK)
	b.use(was)


## A counter with things on it, or shelves, for a room you can walk into.
## Bare on top: a till on one is a real one, see cash_spots.gd.
static func counter(b: PoiBuilder, x: float, z: float, wide: float, yaw := 0.0, tint := P.TEAL) -> void:
	b.push(x, 0, z, yaw)
	var was := b.use(Tier.DETAIL)
	b.block(Vector3(0, 0.5, 0), Vector3(wide, 1.0, 0.65), tint)
	b.box(Vector3(0, 1.03, 0), Vector3(wide + 0.12, 0.08, 0.8), P.CREAM)
	b.use(was)
	b.pop()


static func shelves(b: PoiBuilder, x: float, z: float, wide: float, yaw := 0.0) -> void:
	b.push(x, 0, z, yaw)
	var was := b.use(Tier.DETAIL)
	b.solid_box(Vector3(0, 0.9, 0), Vector3(wide, 1.8, 0.5))
	b.box(Vector3(0, 0.9, -0.2), Vector3(wide, 1.8, 0.08), P.WHITE)
	var goods: Array[Color] = [P.RED, P.MUSTARD, P.TEAL, P.ORANGE, P.SKY, P.GREEN]
	for row in 3:
		var y := 0.15 + row * 0.58
		b.box(Vector3(0, y, 0), Vector3(wide, 0.06, 0.5), P.WHITE)
		var count := floori(wide / 0.5)
		for k in count:
			b.box(Vector3(-wide * 0.5 + 0.25 + k * 0.5, y + 0.2, 0.02), Vector3(0.38, 0.28 + 0.06 * ((k + row) % 3), 0.3), goods[(k + row * 2) % goods.size()])
	b.use(was)
	b.pop()
