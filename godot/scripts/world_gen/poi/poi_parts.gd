class_name PoiParts
extends RefCounted
## The joinery shared by every kit: walls with real openings, recessed windows, doors,
## roofs with eaves and fascias, porches, stairs, rails and street furniture. Fronts face
## +z. Everything a person can bump into is solid; doorways and porches are open.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const DARK := Color("1a2e48")  # A room with no light on.
const WALL := 0.3
## Stairs climb at this rise over run; a character can stand on 1.0.
const STAIR := 0.72


# What walls and roofs are made of, where the kit does not say

static func wall_kind(tint: Color) -> int:
	if tint in [P.BRICK, P.BRICK_DARK]:
		return Surface.Kind.BRICK
	if tint in [P.ADOBE, P.SAND]:
		return Surface.Kind.STUCCO
	if tint in [P.CREAM, P.WHITE, P.MUSTARD, P.SKY, P.SAGE, P.TEAL, P.RED, P.GREEN, P.NAVY, P.ORANGE]:
		return Surface.Kind.SIDING
	return PoiBuilder.GUESS


## Slate and red-brown tiles, or painted sheet metal.
static func roof_kind(tint: Color) -> int:
	if tint in [P.SLATE, P.SLATE_LIGHT, P.SHAKE, P.BRICK, P.BRICK_DARK]:
		return Surface.Kind.SHINGLE
	return PoiBuilder.GUESS if tint in [P.TIMBER, P.TIMBER_DARK, P.TIMBER_LIGHT] else Surface.Kind.METAL_ROOF


## A length of moulding along x, from an outline of (how far out, how high).
static func moulding(b: PoiBuilder, mid: Vector3, wide: float, outline: Array[Vector2], tint: Color) -> void:
	var turned_round: Array[Vector2] = []
	for spot in outline:
		turned_round.append(Vector2(-spot.x, spot.y))
	b.push(mid.x, mid.y, mid.z, 90)
	b.prism(turned_round, -wide * 0.5, wide * 0.5, tint, false)
	b.pop()


# Openings, in the plane of a wall: x from its middle, y from its foot.

## A window onto a room nobody can enter. Its glass breaks like any other.
static func window(x: float, y: float, w: float, h: float, lit := false) -> Dictionary:
	return {"kind": &"window", "at": Rect2(x - w * 0.5, y, w, h), "lit": lit, "clear": false}


## A window you can see through, for a place with an inside.
static func clear_window(x: float, y: float, w: float, h: float) -> Dictionary:
	return {"kind": &"window", "at": Rect2(x - w * 0.5, y, w, h), "lit": false, "clear": true}


## A door that never opens, sealed with "boards" or a welded "steel" plate.
static func door(x: float, w := 1.1, h := 2.2, tint := P.TEAL, seal := &"boards") -> Dictionary:
	return {"kind": &"door", "at": Rect2(x - w * 0.5, 0, w, h), "tint": tint, "seal": seal}


## A way in. The live world hangs a door in it.
static func doorway(x: float, w := 1.5, h := 2.4, tint := P.TEAL) -> Dictionary:
	return {"kind": &"doorway", "at": Rect2(x - w * 0.5, 0, w, h), "tint": tint}


static func gap(x: float, w: float, h: float, y := 0.0) -> Dictionary:
	return {"kind": &"gap", "at": Rect2(x - w * 0.5, y, w, h)}


## A wall standing on y = 0 with its outer face at z = 0. `made` is a Surface.Kind.
static func wall(b: PoiBuilder, wide: float, tall: float, tint: Color, holes: Array = [], trim := P.WHITE, made := PoiBuilder.GUESS) -> void:
	if made == PoiBuilder.GUESS:
		made = wall_kind(tint)
	var plain := b.clad(made)
	b.lined = made != PoiBuilder.GUESS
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
	b.lined = false
	b.clad(plain)
	for hole: Dictionary in holes:
		_fill(b, hole, trim, made)
	_base(b, wide, tint, holes, trim, made)
	if tint == P.TIMBER and made == PoiBuilder.GUESS and wide > 3.0:
		_logs(b, wide, tall, holes)


const LOG := 0.29  # How high one lies on the next.

## Rounded logs laid up the outside of a timber wall, sawn off at its openings.
static func _logs(b: PoiBuilder, wide: float, tall: float, holes: Array) -> void:
	var was := b.use(Tier.DETAIL)
	var round_side: Array[Vector2] = [Vector2(0, 0.01), Vector2(0.045, 0.03), Vector2(0.075, 0.09), Vector2(0.08, 0.15), Vector2(0.075, 0.2), Vector2(0.045, 0.26), Vector2(0, 0.28)]
	for row in floori(tall / LOG):
		var y := row * LOG
		var gaps: Array[Vector2] = []
		for hole: Dictionary in holes:
			var r: Rect2 = hole["at"]
			if y + LOG > r.position.y - 0.1 and y < r.end.y + 0.12:
				gaps.append(Vector2(r.position.x - 0.13, r.end.x + 0.13))
		gaps.sort()
		gaps.append(Vector2(wide * 0.5, wide * 0.5))
		var from := -wide * 0.5
		for gone in gaps:
			if gone.x - from > 0.06:
				moulding(b, Vector3((from + gone.x) * 0.5, y, 0), gone.x - from, round_side, P.TIMBER if row % 2 else P.TIMBER_LIGHT)
			from = maxf(from, gone.y)
	b.use(was)


## Where two log walls meet: each log runs on past the corner over the one below it.
static func log_corner(b: PoiBuilder, x: float, z: float, tall: float) -> void:
	var was := b.use(Tier.DETAIL)
	var end: Array[Vector2] = [Vector2(0, 0), Vector2(0.11, 0), Vector2(0.14, 0.02), Vector2(0.14, 0.62), Vector2(0.11, 0.64), Vector2(0, 0.64)]
	var tints: Array[Color] = [P.TIMBER_LIGHT, P.TIMBER_LIGHT, P.TIMBER, P.TIMBER_LIGHT, P.TIMBER_LIGHT]
	for row in floori(tall / LOG):
		var y := (row + 0.5) * LOG
		var side := row % 2 == 0
		var turn := Basis(Vector3.FORWARD, PI * 0.5) if side else Basis(Vector3.RIGHT, PI * 0.5)
		var way := signf(x) if side else signf(z)
		var from := Vector3(x + (way * 0.3 if way < 0.0 else -0.34), y, z - signf(z) * 0.08) if side else Vector3(x - signf(x) * 0.08, y, z + (way * 0.3 if way < 0.0 else -0.34))
		b.turned(end, 10, tints, from, turn)
	b.use(was)


## The strip a wall stands on: stone under brick, a board under siding, a thicker coat of stucco.
static func _base(b: PoiBuilder, wide: float, tint: Color, holes: Array, trim: Color, made: int) -> void:
	if made not in [Surface.Kind.BRICK, Surface.Kind.SIDING, Surface.Kind.STUCCO] or wide < 1.5:
		return
	var paint := trim
	var tall := 0.24
	if made == Surface.Kind.BRICK:
		paint = P.STONE_LIGHT
		tall = 0.42
	elif made == Surface.Kind.STUCCO:
		paint = tint.darkened(0.16)
		tall = 0.36
	var gaps: Array[Vector2] = []
	for hole: Dictionary in holes:
		var r: Rect2 = hole["at"]
		if r.position.y < tall:
			gaps.append(Vector2(r.position.x - 0.13, r.end.x + 0.13))
	gaps.sort()
	gaps.append(Vector2(wide * 0.5, wide * 0.5))
	var was := b.use(Tier.DETAIL)
	var from := -wide * 0.5
	for gone in gaps:
		if gone.x - from > 0.1:
			var mid := (from + gone.x) * 0.5
			b.box(Vector3(mid, tall * 0.5 - 0.02, 0.01), Vector3(gone.x - from, tall - 0.04, 0.09), paint)
			# Water runs off its sloped top.
			moulding(b, Vector3(mid, tall - 0.04, 0), gone.x - from, [Vector2(0, 0), Vector2(0.075, 0), Vector2(0.075, 0.02), Vector2(0, 0.06)] as Array[Vector2], paint)
		from = maxf(from, gone.y)
	b.use(was)


static func _fill(b: PoiBuilder, hole: Dictionary, trim: Color, made := PoiBuilder.GUESS) -> void:
	var r: Rect2 = hole["at"]
	var mid := r.get_center()
	var kind: StringName = hole["kind"]
	if kind == &"window":
		b.opening(&"pane", Vector3(mid.x, r.position.y, -0.15), r.size, P.PANE_LIGHT, {"trim": trim})
		_surround(b, r, trim, true, made)
		_sash(b, r, trim)
		if not hole["clear"]:
			_dark_room(b, r, hole["lit"])
	elif kind == &"door":
		_surround(b, r, trim, false, made)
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
	elif kind == &"ajar":
		# Nothing live. It is noted all the same, so that the panes after it keep their numbers.
		_surround(b, r, trim, false, made)
		b.opening(&"ajar", Vector3(mid.x, r.position.y, -0.15), r.size, hole["tint"])
	elif kind == &"doorway":
		_surround(b, r, trim, false, made)
		b.opening(&"door", Vector3(mid.x, r.position.y, -0.15), r.size, hole["tint"])


## A window set on the face of a solid wall: glass that breaks, and a dark room painted behind it.
static func shallow_window(b: PoiBuilder, foot: Vector3, size: Vector2, lit := false) -> void:
	b.box(foot + Vector3(0, size.y * 0.5, 0.01), Vector3(size.x, size.y, 0.02), P.PANE_WARM if lit else DARK)
	b.opening(&"pane", foot + Vector3(0, 0, 0.06), size, P.PANE_LIGHT)


## What is behind the glass of a room nobody can enter: a dim wall and half-drawn curtains.
## After dark the lamp in there shows, as it does in the other windows.
static func _dark_room(b: PoiBuilder, r: Rect2, lit: bool) -> void:
	var mid := r.get_center()
	b.solid_box(Vector3(mid.x, mid.y, -0.27), Vector3(r.size.x, r.size.y, 0.06))
	b.skin = Coat.GLOW if lit else Coat.PANE
	b.box(Vector3(mid.x, mid.y, -0.27), Vector3(r.size.x, r.size.y, 0.06), P.PANE_WARM if lit else DARK)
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
	nail_shut(b, r, how)


## The planks or the plate by themselves.
static func nail_shut(b: PoiBuilder, r: Rect2, how: StringName) -> void:
	var mid := r.get_center()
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


const LIP := 0.012


## The casing round an opening. In brick it is a slim frame under a stone lintel with a keystone;
## in anything else, flat boards with a cap that sheds the rain.
static func _surround(b: PoiBuilder, r: Rect2, trim: Color, sill: bool, made := PoiBuilder.GUESS) -> void:
	var was := b.use(Tier.DETAIL)
	var mid := r.get_center()
	var brick := made == Surface.Kind.BRICK
	var edge := 0.08 if brick else 0.13
	var full := r.size.x + edge * 2.0
	# It stands a little into the opening: flush with the cut wall, the two flicker.
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(mid.x + way * (r.size.x + edge - LIP) * 0.5, mid.y, 0.0 if not brick else -0.03), Vector3(edge + LIP, r.size.y, 0.14), trim)
	if brick:
		b.box(Vector3(mid.x, r.end.y + 0.04 - LIP * 0.5, -0.03), Vector3(full, 0.08 + LIP, 0.14), trim)
		b.box(Vector3(mid.x, r.end.y + 0.22, 0.0), Vector3(full + 0.34, 0.28, 0.12), P.STONE_LIGHT)
		if r.size.x < 1.8:
			b.prism([Vector2(mid.x - 0.09, r.end.y + 0.06), Vector2(mid.x + 0.09, r.end.y + 0.06), Vector2(mid.x + 0.14, r.end.y + 0.42), Vector2(mid.x - 0.14, r.end.y + 0.42)], 0.0, 0.1, P.STONE_LIGHT, false)
	else:
		b.box(Vector3(mid.x, r.end.y + 0.08 - LIP * 0.5, 0.0), Vector3(full, 0.16 + LIP, 0.16), trim)
		moulding(b, Vector3(mid.x, r.end.y + 0.16, 0), full + 0.14, [Vector2(-0.02, 0), Vector2(0.11, 0), Vector2(0.15, 0.05), Vector2(-0.02, 0.1)] as Array[Vector2], trim)
	if sill:
		var stone := P.STONE_LIGHT if brick else trim
		moulding(b, Vector3(mid.x, r.position.y - 0.12, 0), full + 0.16, [Vector2(-0.1, 0), Vector2(0.17, 0), Vector2(0.17, 0.07), Vector2(-0.1, 0.13)] as Array[Vector2], stone)
		if not brick and r.position.y > 0.5:
			b.box(Vector3(mid.x, r.position.y - 0.17, 0.0), Vector3(full - 0.04, 0.12, 0.08), trim)
	b.use(was)


## The frame that holds the glass, set back in the opening. The live pane brings its own bars.
static func _sash(b: PoiBuilder, r: Rect2, trim: Color) -> void:
	var was := b.use(Tier.DETAIL)
	var mid := r.get_center()
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(mid.x + way * (r.size.x * 0.5 - 0.035), mid.y, -0.14), Vector3(0.07, r.size.y, 0.1), trim)
		b.box(Vector3(mid.x, mid.y + way * (r.size.y * 0.5 - 0.035), -0.14), Vector3(r.size.x - 0.14, 0.07, 0.1), trim)
	b.use(was)


## Four walls. Holes are listed front, back, right (+x), left (-x), each as seen from outside.
static func walls(b: PoiBuilder, wide: float, deep: float, tall: float, tint: Color, front: Array = [], back: Array = [], right: Array = [], left: Array = [], trim := P.WHITE, made := PoiBuilder.GUESS) -> void:
	b.push(0, 0, deep * 0.5)
	wall(b, wide, tall, tint, front, trim, made)
	b.pop()
	b.push(0, 0, -deep * 0.5, 180)
	wall(b, wide, tall, tint, back, trim, made)
	b.pop()
	b.push(wide * 0.5, 0, 0, 90)
	wall(b, deep - WALL * 2.0, tall, tint, right, trim, made)
	b.pop()
	b.push(-wide * 0.5, 0, 0, -90)
	wall(b, deep - WALL * 2.0, tall, tint, left, trim, made)
	b.pop()


# Roofs. y = 0 is the top of the walls.

## A pitched roof whose ridge runs along x, with its gable walls, eaves, fascias and gutters.
static func gable(b: PoiBuilder, wide: float, deep: float, rise: float, tint: Color, wall_tint: Color, trim := P.WHITE, over := 0.6, solid := true, made := PoiBuilder.GUESS) -> void:
	var half := deep * 0.5
	var fall := rise / half
	var low := -fall * over
	var thick := 0.24
	var x := wide * 0.5 + over
	for way: float in [-1.0, 1.0]:
		var z := (half + over) * way
		var plain := b.clad(roof_kind(tint))
		b.hull([Vector3(-x, rise, 0), Vector3(x, rise, 0), Vector3(x, low, z), Vector3(-x, low, z),
			Vector3(-x, rise + thick, 0), Vector3(x, rise + thick, 0), Vector3(x, low + thick, z), Vector3(-x, low + thick, z)], tint, solid)
		b.clad(plain)
		b.push(0, 0, 0, 0.0 if way > 0.0 else 180.0)
		b.box(Vector3(0, low + thick * 0.35 + 0.03, half + over + 0.04), Vector3(x * 2.0 + 0.1, 0.38, 0.12), trim)
		for side: float in [-1.0, 1.0]:
			b.bar(Vector3(side * (x + 0.03), rise + thick * 0.45, 0), Vector3(side * (x + 0.03), low + thick * 0.45, half + over + 0.08), 0.1, 0.34, trim)
		var was := b.use(Tier.DETAIL)
		# The boards under the eaves, and rafters' ends below them.
		var drop := Vector3.DOWN * 0.03
		b.hull([Vector3(-x, -0.0, half) + drop, Vector3(x, 0.0, half) + drop, Vector3(x, low, half + over) + drop, Vector3(-x, low, half + over) + drop,
			Vector3(-x, 0.0, half), Vector3(x, 0.0, half), Vector3(x, low, half + over), Vector3(-x, low, half + over)], trim, false)
		for side: float in [-1.0, 1.0]:
			var x0 := side * wide * 0.5
			b.hull([Vector3(x0, rise, 0) + drop, Vector3(side * x, rise, 0) + drop, Vector3(side * x, 0, half) + drop, Vector3(x0, 0, half) + drop,
				Vector3(x0, rise, 0), Vector3(side * x, rise, 0), Vector3(side * x, 0, half), Vector3(x0, 0, half)], trim, false)
		if over >= 0.4:
			var rafters := maxi(roundi(wide / 0.9), 3)
			for k in rafters:
				var rx := lerpf(-wide * 0.5 + 0.2, wide * 0.5 - 0.2, float(k) / (rafters - 1))
				b.bar(Vector3(rx, -0.08, half - 0.02), Vector3(rx, low - 0.08 + fall * 0.06, half + over - 0.06), 0.07, 0.11, trim)
			_gutter(b, x * 2.0, low + thick * 0.62, half + over + 0.1, trim)
			# It empties down one corner of the house.
			var px := wide * 0.5 - 0.2
			b.bar(Vector3(px, low + thick * 0.45, half + over + 0.1), Vector3(px, low - 0.32, half + 0.07), 0.07, 0.07, trim)
			var foot := b.ground(px, half) + 0.25
			if foot < -6.6:
				foot = -2.5  # A roof over water or a deck.
			b.bar(Vector3(px, low - 0.3, half + 0.07), Vector3(px, foot, half + 0.07), 0.07, 0.07, trim)
		b.use(was)
		b.pop()
	# The ridge cap folds over both slopes.
	var cap := b.clad(roof_kind(tint) if roof_kind(tint) == Surface.Kind.METAL_ROOF else Surface.Kind.PLAIN)
	b.push(0, rise + thick, 0, 90)
	b.prism([Vector2(-0.24, -0.24 * fall + 0.0), Vector2(0.24, -0.24 * fall + 0.0), Vector2(0.24, -0.24 * fall + 0.07), Vector2(0, 0.08), Vector2(-0.24, -0.24 * fall + 0.07)], -x - 0.03, x + 0.03, tint.darkened(0.14), false)
	b.pop()
	b.clad(cap)
	for way: float in [-1.0, 1.0]:
		var outer := way * wide * 0.5
		b.push(outer, 0, 0, 90)
		var z0 := -WALL if way > 0.0 else 0.0
		var plain := b.clad(wall_kind(wall_tint) if made == PoiBuilder.GUESS else made)
		b.prism([Vector2(-half, 0), Vector2(half, 0), Vector2(0, rise)], z0, z0 + WALL, wall_tint, solid)
		b.clad(plain)
		b.pop()
		if wide > 5.0 and rise > 1.3 and solid:
			b.push(outer, 0, 0, 90.0 * way)
			_gable_vent(b, rise, trim)
			b.pop()


## A trough along the eave, open on top.
static func _gutter(b: PoiBuilder, wide: float, y: float, z: float, tint: Color) -> void:
	moulding(b, Vector3(0, y, z), wide, [Vector2(0, -0.11), Vector2(0.08, -0.11), Vector2(0.13, -0.03), Vector2(0.13, 0), Vector2(0, 0)] as Array[Vector2], tint)


## Slats in a frame high in the gable, and the board where the wall below ends.
static func _gable_vent(b: PoiBuilder, rise: float, trim: Color) -> void:
	var was := b.use(Tier.DETAIL)
	var y := rise * 0.5
	var size := Vector2(0.56, minf(rise * 0.34, 0.8))
	b.box(Vector3(0, y, 0.01), Vector3(size.x, size.y, 0.03), P.CHARCOAL)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * size.x * 0.5, y, 0.03), Vector3(0.09, size.y + 0.09, 0.09), trim)
		b.box(Vector3(0, y + way * size.y * 0.5, 0.03), Vector3(size.x + 0.09, 0.09, 0.1), trim)
	var slats := maxi(roundi(size.y / 0.13), 3)
	for k in slats:
		b.box(Vector3(0, y - size.y * 0.5 + (k + 0.5) * size.y / slats, 0.035), Vector3(size.x - 0.06, 0.025, 0.1), trim, Basis(Vector3.RIGHT, 0.6))
	b.use(was)


## A four-sided roof running up to a short ridge or a point.
static func hip(b: PoiBuilder, wide: float, deep: float, rise: float, tint: Color, trim := P.WHITE, over := 0.8) -> void:
	var low := Rect2(-wide * 0.5 - over, -deep * 0.5 - over, wide + over * 2.0, deep + over * 2.0)
	var ridge := maxf(wide - deep, 0.0) * 0.5 + 0.12
	b.block(Vector3(0, 0.1, 0), Vector3(low.size.x + 0.12, 0.26, low.size.y + 0.12), trim)
	var plain := b.clad(roof_kind(tint))
	b.hull(PoiBuilder.corners_of(low, 0.23, Rect2(-ridge, -0.12, ridge * 2.0, 0.24), rise), tint)
	b.clad(Surface.Kind.PLAIN)
	var was := b.use(Tier.DETAIL)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.bar(Vector3(x * low.end.x, 0.27, z * low.end.y), Vector3(x * ridge, rise + 0.03, z * 0.12), 0.16, 0.12, tint.darkened(0.16))
	b.box(Vector3(0, rise + 0.03, 0), Vector3(ridge * 2.0 + 0.2, 0.12, 0.36), tint.darkened(0.16))
	b.clad(plain)
	if over >= 0.6:
		# Brackets carry the eaves, and a gutter runs round them.
		for side in 4:
			var across := low.size.x if side % 2 == 0 else low.size.y
			var along := low.size.y if side % 2 == 0 else low.size.x
			b.push(0, 0, 0, side * 90.0)
			_gutter(b, across + 0.3, 0.24, along * 0.5 + 0.06, trim)
			var wall_wide := across - over * 2.0
			var count := maxi(roundi(wall_wide / 1.3), 2)
			for k in count:
				_bracket(b, Vector3(lerpf(-wall_wide * 0.5 + 0.25, wall_wide * 0.5 - 0.25, float(k) / (count - 1)), -0.03, along * 0.5 - over), over * 0.72, 0.5, 0.13, trim)
			b.pop()
	b.use(was)


## A shaped wooden bracket under an eave, its top at `at`.
static func _bracket(b: PoiBuilder, at: Vector3, out: float, tall: float, thick: float, tint: Color) -> void:
	moulding(b, at, thick, [Vector2(-0.02, 0), Vector2(-0.02, -tall), Vector2(out * 0.22, -tall * 0.92), Vector2(out * 0.55, -tall * 0.5), Vector2(out, -tall * 0.24), Vector2(out, 0)] as Array[Vector2], tint)


## A flat roof behind a parapet with a bracketed cornice.
static func parapet(b: PoiBuilder, wide: float, deep: float, tall: float, tint: Color, trim: Color, made := PoiBuilder.GUESS) -> void:
	b.block(Vector3(0, 0.12, 0), Vector3(wide, 0.24, deep), P.STONE)
	var plain := b.clad(wall_kind(tint) if made == PoiBuilder.GUESS else made)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(0, tall * 0.5, way * (deep * 0.5 - 0.14)), Vector3(wide, tall, 0.28), tint)
		b.block(Vector3(way * (wide * 0.5 - 0.14), tall * 0.5, 0), Vector3(0.28, tall, deep - 0.56), tint)
	b.clad(plain)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(0, tall + 0.06, way * (deep * 0.5 - 0.12)), Vector3(wide + 0.36, 0.16, 0.52), trim)
		b.box(Vector3(way * (wide * 0.5 - 0.12), tall + 0.06, 0), Vector3(0.52, 0.16, deep - 0.3), trim)
	var was := b.use(Tier.DETAIL)
	var face := deep * 0.5
	# The crown under the cap, the frieze board, and the bed mould where the wall below ends.
	moulding(b, Vector3(0, tall - 0.2, face), wide + 0.1, [Vector2(0, 0), Vector2(0.06, 0), Vector2(0.2, 0.12), Vector2(0.2, 0.18), Vector2(0, 0.18)] as Array[Vector2], trim)
	moulding(b, Vector3(0, -0.06, face), wide + 0.1, [Vector2(0, 0), Vector2(0.05, 0), Vector2(0.11, 0.08), Vector2(0.11, 0.13), Vector2(0, 0.17)] as Array[Vector2], trim)
	var count := maxi(roundi(wide / 0.9), 2)
	for k in count + 1:
		_bracket(b, Vector3(lerpf(-wide * 0.5 + 0.12, wide * 0.5 - 0.12, float(k) / count), tall - 0.2, face), 0.17, 0.34, 0.13, trim)
	for way: float in [-1.0, 1.0]:
		b.push(way * wide * 0.5, 0, 0, way * 90.0)
		moulding(b, Vector3(0, tall - 0.2, 0), deep, [Vector2(0, 0), Vector2(0.04, 0), Vector2(0.12, 0.12), Vector2(0.12, 0.18), Vector2(0, 0.18)] as Array[Vector2], trim)
		b.pop()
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


## A stack with a corbelled neck, a sloped cap and two clay pots. Of brick, or of rough stone.
static func chimney(b: PoiBuilder, x: float, z: float, foot: float, top: float, size := 1.3, tint := P.BRICK_DARK) -> void:
	var stone := tint != P.BRICK_DARK
	var plain := b.clad(PoiBuilder.GUESS if stone else Surface.Kind.BRICK)
	b.block(Vector3(x, (foot + top) * 0.5, z), Vector3(size, top - foot, size), tint)
	var was := b.use(Tier.DETAIL)
	if not stone:
		for k in 2:
			b.box(Vector3(x, top - 0.36 + k * 0.17, z), Vector3(size + 0.1 + k * 0.1, 0.17, size + 0.1 + k * 0.1), tint)
	b.clad(plain)
	b.use(was)
	b.box(Vector3(x, top + 0.04, z), Vector3(size + 0.32, 0.12, size + 0.32), P.STONE_LIGHT)
	b.hull(PoiBuilder.corners_of(Rect2(x - size * 0.5 - 0.12, z - size * 0.5 - 0.12, size + 0.24, size + 0.24), top + 0.1, Rect2(x - size * 0.3, z - size * 0.3, size * 0.6, size * 0.6), top + 0.24), P.STONE_LIGHT, false)
	b.use(Tier.DETAIL)
	for way: float in [-0.17, 0.17]:
		b.turned([Vector2(0.15, 0), Vector2(0.12, 0.36), Vector2(0.15, 0.4), Vector2(0.15, 0.46), Vector2(0.1, 0.46), Vector2(0.09, 0.2)], 10, [P.BRICK, P.BRICK, P.BRICK, P.BRICK, DARK], Vector3(x + way * size, top + 0.2, z))
	if stone:
		# Courses of proud stones.
		var rows := floori((top - foot) / 0.7)
		for k in rows:
			var y := foot + 0.35 + k * 0.7
			for side in 4:
				var turn := Basis(Vector3.UP, side * PI * 0.5)
				var off := -0.28 if (k + side) % 2 == 0 else 0.26
				b.box(Vector3(x, y, z) + turn * Vector3(off * size, 0, size * 0.5 + 0.02), Vector3(size * 0.42, 0.34, 0.1), P.STONE_LIGHT if k % 2 == 0 else tint.darkened(0.12), turn)
	b.use(was)


# Porches, awnings, stairs, rails

## A sloped awning over a front, hung at y, with a striped top and a scalloped edge.
static func awning(b: PoiBuilder, x: float, y: float, z: float, wide: float, out: float, tint: Color, other := P.WHITE) -> void:
	var stripes := maxi(roundi(wide / 0.75), 2)
	var each := wide / stripes
	var fall := out * 0.38
	var plain := b.clad(Surface.Kind.CANVAS)
	# The cloth hangs a little between the wall and the front bar.
	var rows: Array[Vector2] = []
	for k in 4:
		var part := k / 3.0
		rows.append(Vector2(z + out * part, y - fall * part - 0.07 * 4.0 * part * (1.0 - part)))
	for k in stripes:
		var x0 := x - wide * 0.5 + k * each
		var paint := tint if k % 2 == 0 else other
		for n in 3:
			var a := rows[n]
			var c := rows[n + 1]
			for skin: Array in [[0.0, -50.0], [-0.02, 50.0]]:
				var inside := Vector3(x0, a.y + float(skin[1]), a.x)
				b.face([Vector3(x0, a.y + skin[0], a.x), Vector3(x0 + each, a.y + skin[0], a.x), Vector3(x0 + each, c.y + skin[0], c.x), Vector3(x0, c.y + skin[0], c.x)], inside, paint if skin[0] == 0.0 else paint.darkened(0.12))
		var was := b.use(Tier.DETAIL)
		b.prism([Vector2(x0, y - fall), Vector2(x0, y - fall - 0.2), Vector2(x0 + each * 0.2, y - fall - 0.31), Vector2(x0 + each * 0.5, y - fall - 0.36), Vector2(x0 + each * 0.8, y - fall - 0.31), Vector2(x0 + each, y - fall - 0.2), Vector2(x0 + each, y - fall)], z + out - 0.01, z + out + 0.01, paint, false)
		b.use(was)
	b.clad(plain)
	var iron := b.use(Tier.DETAIL)
	b.pipe(Vector3(x - wide * 0.5, y - fall - 0.04, z + out - 0.04), Vector3(x + wide * 0.5, y - fall - 0.04, z + out - 0.04), 0.025, P.CHARCOAL, 6)
	b.box(Vector3(x, y + 0.02, z + 0.03), Vector3(wide + 0.1, 0.12, 0.1), other)
	for way: float in [-1.0, 1.0]:
		var ax := x + way * (wide * 0.5 - 0.05)
		b.pipe(Vector3(ax, y - fall - 0.04, z), Vector3(ax, y - fall - 0.04, z + out - 0.04), 0.02, P.CHARCOAL, 6)
		b.pipe(Vector3(ax, y - 0.05, z), Vector3(ax, y - fall - 0.04, z + out - 0.04), 0.02, P.CHARCOAL, 6)
	b.use(iron)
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
		b.box(Vector3(px, 0.13, edge), Vector3(0.34, 0.26, 0.34), post)
		b.hull(PoiBuilder.corners_of(Rect2(px - 0.17, edge - 0.17, 0.34, 0.34), 0.26, Rect2(px - 0.1, edge - 0.1, 0.2, 0.2), 0.34), post, false)
		b.box(Vector3(px, tall - 0.34, edge), Vector3(0.26, 0.05, 0.26), post)
		b.hull(PoiBuilder.corners_of(Rect2(px - 0.1, edge - 0.1, 0.2, 0.2), tall - 0.14, Rect2(px - 0.17, edge - 0.17, 0.34, 0.34), tall - 0.05), post, false)
		b.box(Vector3(px, tall - 0.025, edge), Vector3(0.36, 0.05, 0.36), post)
		for way: float in [-1.0, 1.0]:
			if absf(px + way * 0.6 - x) < wide * 0.5:
				# A curved brace, in two straight pieces.
				b.bar(Vector3(px + way * 0.08, tall - 0.62, edge), Vector3(px + way * 0.24, tall - 0.22, edge), 0.08, 0.1, post)
				b.bar(Vector3(px + way * 0.23, tall - 0.24, edge), Vector3(px + way * 0.6, tall - 0.02, edge), 0.08, 0.1, post)
		b.use(was)
	b.block(Vector3(x, tall + 0.12, edge), Vector3(wide, 0.24, 0.24), post)
	var up := out * 0.28
	var tier := b.use(Tier.DETAIL)
	# Rafters under the roof, and a ledger on the wall that they start from.
	var rafters := maxi(roundi(wide / 0.8), 2)
	for k in rafters:
		var rx := x + lerpf(-wide * 0.5 + 0.1, wide * 0.5 - 0.1, float(k) / (rafters - 1))
		b.bar(Vector3(rx, tall + 0.17 + up, z), Vector3(rx, tall + 0.17, z + out), 0.07, 0.13, post)
	# The boards of the ceiling, painted like the posts.
	var low := tall + 0.17
	var side := wide * 0.5 + 0.2
	b.hull([Vector3(x - side, low + 0.04 + up, z), Vector3(x + side, low + 0.04 + up, z), Vector3(x + side, low, z + out + 0.15), Vector3(x - side, low, z + out + 0.15),
		Vector3(x - side, low + 0.07 + up, z), Vector3(x + side, low + 0.07 + up, z), Vector3(x + side, low + 0.03, z + out + 0.15), Vector3(x - side, low + 0.03, z + out + 0.15)], post, false)
	b.box(Vector3(x, tall + 0.14 + up, z + 0.04), Vector3(wide, 0.2, 0.08), post)
	b.use(tier)
	var plain := b.clad(roof_kind(roof))
	b.hull([Vector3(x - wide * 0.5 - 0.2, tall + 0.24 + up, z), Vector3(x + wide * 0.5 + 0.2, tall + 0.24 + up, z), Vector3(x + wide * 0.5 + 0.2, tall + 0.2, z + out + 0.15), Vector3(x - wide * 0.5 - 0.2, tall + 0.2, z + out + 0.15),
		Vector3(x - wide * 0.5 - 0.2, tall + 0.42 + up, z), Vector3(x + wide * 0.5 + 0.2, tall + 0.42 + up, z), Vector3(x + wide * 0.5 + 0.2, tall + 0.38, z + out + 0.15), Vector3(x - wide * 0.5 - 0.2, tall + 0.38, z + out + 0.15)], roof)
	b.clad(plain)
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
	# A cast foot with an access door, a slim shaft with rings, and a neck that bends out.
	b.turned([Vector2(0.24, 0.3), Vector2(0.24, 0.38), Vector2(0.17, 0.46), Vector2(0.15, 0.95), Vector2(0.18, 1.0), Vector2(0.18, 1.06), Vector2(0.1, 1.14), Vector2(0.075, 4.3), Vector2(0.11, 4.33), Vector2(0.11, 4.4), Vector2(0.07, 4.43), Vector2(0.065, 4.6)], 12, [tint])
	b.box(Vector3(0, 0.7, 0.155), Vector3(0.15, 0.3, 0.03), tint.lightened(0.08))
	var neck: Array[Vector3] = []
	for k in 6:
		var part := k / 5.0 * PI * 0.5
		neck.append(Vector3(0, 4.58 + sin(part) * 0.5, (1.0 - cos(part)) * 0.95))
	for k in 5:
		b.pipe(neck[k], neck[k + 1], 0.045, tint, 8)
	b.pipe(Vector3(0, 4.38, 0.05), Vector3(0, 4.98, 0.5), 0.02, tint, 6)
	# The head: a hood that widens over the glass.
	b.hull(PoiBuilder.corners_of(Rect2(-0.24, 0.86, 0.48, 0.8), 4.98, Rect2(-0.12, 0.94, 0.24, 0.56), 5.17), tint, false)
	b.box(Vector3(0, 4.97, 1.26), Vector3(0.52, 0.04, 0.84), tint)
	b.skin = Coat.GLOW
	b.hull(PoiBuilder.corners_of(Rect2(-0.14, 1.0, 0.28, 0.52), 4.88, Rect2(-0.19, 0.93, 0.38, 0.66), 4.96), P.WARM, false)
	b.lamp_head(Vector3(0, 4.9, 1.25))
	b.skin = Coat.MATTE
	b.use(was)
	b.pop()


static func bench(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := 0.0) -> void:
	b.push(x, y, z, yaw)
	var was := b.use(Tier.DETAIL)
	b.solid_box(Vector3(0, 0.25, 0), Vector3(1.8, 0.5, 0.55))
	for k in 5:
		b.box(Vector3(0, 0.45 + 0.012 * absf(k - 2.0), -0.2 + k * 0.105), Vector3(1.8, 0.04, 0.085), P.TIMBER_LIGHT)
	for k in 4:
		b.box(Vector3(0, 0.58 + k * 0.105, -0.275 - k * 0.022), Vector3(1.8, 0.085, 0.035), P.TIMBER_LIGHT, Basis(Vector3.RIGHT, -0.2))
	# Cast iron ends: two legs that splay, a rail under the seat, the back and an armrest.
	for side: float in [-0.76, 0.76]:
		b.bar(Vector3(side, 0.0, 0.3), Vector3(side, 0.43, 0.18), 0.06, 0.05, P.CHARCOAL)
		b.bar(Vector3(side, 0.0, -0.36), Vector3(side, 0.43, -0.2), 0.06, 0.05, P.CHARCOAL)
		b.box(Vector3(side, 0.42, 0.0), Vector3(0.06, 0.04, 0.5), P.CHARCOAL)
		b.bar(Vector3(side, 0.42, -0.26), Vector3(side, 1.0, -0.39), 0.06, 0.05, P.CHARCOAL)
		b.bar(Vector3(side, 0.42, 0.21), Vector3(side, 0.66, 0.23), 0.05, 0.04, P.CHARCOAL)
		b.bar(Vector3(side, 0.67, 0.27), Vector3(side, 0.7, -0.32), 0.07, 0.04, P.CHARCOAL)
	b.use(was)
	b.pop()


static func planter(b: PoiBuilder, x: float, z: float, wide := 2.4, deep := 1.2, y := 0.0, flowers := P.RED) -> void:
	b.push(x, y, z)
	var was := b.use(Tier.DETAIL)
	var plain := b.clad(Surface.Kind.BRICK)
	b.block(Vector3(0, 0.27, 0), Vector3(wide, 0.54, deep), P.BRICK)
	b.clad(plain)
	b.box(Vector3(0, 0.05, 0), Vector3(wide + 0.1, 0.1, deep + 0.1), P.STONE_LIGHT)
	b.box(Vector3(0, 0.56, 0), Vector3(wide + 0.14, 0.1, deep + 0.14), P.CREAM)
	b.box(Vector3(0, 0.6, 0), Vector3(wide - 0.2, 0.06, deep - 0.2), P.SOIL)
	var count := maxi(roundi(wide / 0.8), 1)
	for k in count:
		var px := lerpf(-wide * 0.5 + 0.45, wide * 0.5 - 0.45, 0.5 if count == 1 else float(k) / (count - 1))
		b.grown(&"bush", k % 2, Vector3(px, 0.56, 0), k * 2.1, 0.62)
		for n in 5:
			var out := Vector2.from_angle(n * 1.26 + k) * (0.2 + 0.08 * (n % 2))
			flower(b, Vector3(px + out.x, 1.02 + 0.07 * (n % 3), out.y), flowers)
	b.use(was)
	b.pop()


## A round blossom with a yellow heart.
static func flower(b: PoiBuilder, at: Vector3, tint: Color) -> void:
	b.turned([Vector2(0, -0.03), Vector2(0.06, 0.0), Vector2(0.045, 0.03), Vector2(0, 0.045)], 6, [tint, tint.lightened(0.15), P.MUSTARD], at)


## A shade tree standing in a square of open soil.
static func tree(b: PoiBuilder, x: float, z: float, size := 1.0) -> void:
	var y := b.ground(x, z)
	b.push(x, y, z)
	b.solid_box(Vector3(0, 1.2 * size, 0), Vector3(0.45, 2.6 * size, 0.45))
	# Which way it grew comes from where it stands, so no two neighbours match.
	var dice := PlantShapes.dice_at(b.at.origin.x, b.at.origin.z)
	b.grown(&"oak", PlantShapes.variant_at(&"oak", dice), Vector3.ZERO, posmod(dice, 628) * 0.01, size)
	b.pop()


const CRATE := 1.02  # How tall one is, for the next to stand on.

## A crate to pry open, about a metre each way.
static func crate(b: PoiBuilder, x: float, y: float, z: float, yaw := 0.0) -> void:
	b.hang(&"crate", Vector3(x, y, z), yaw, [[Vector3(0, CRATE * 0.5, 0), Vector3(1.0, CRATE, 1.0)]])


## A fuel drum.
static func barrel(b: PoiBuilder, x: float, y: float, z: float, yaw := 0.0) -> void:
	b.hang(&"drum", Vector3(x, y, z), yaw, [[Vector3(0, 0.47, 0), Vector3(0.6, 0.94, 0.6)]])


static func bollard(b: PoiBuilder, x: float, z: float, y := 0.0, tint := P.MUSTARD) -> void:
	var was := b.use(Tier.DETAIL)
	b.drum(Vector3(x, y - 0.3, z), 0.12, 1.2, tint, 12)
	b.turned([Vector2(0.12, 0.0), Vector2(0.1, 0.06), Vector2(0.05, 0.1), Vector2(0, 0.11)], 12, [tint], Vector3(x, y + 0.9, z))
	b.turned([Vector2(0.17, -0.3), Vector2(0.17, 0.05), Vector2(0.12, 0.08)], 12, [P.CONCRETE], Vector3(x, y, z))
	for up: float in [0.5, 0.7]:
		b.turned([Vector2(0.127, 0), Vector2(0.127, 0.1)], 12, [P.WHITE], Vector3(x, y + up, z))
	b.use(was)


## A tall roadside sign: two posts, a stack of boards and a lit edge.
static func pylon(b: PoiBuilder, x: float, z: float, yaw: float, tall: float, title: String, title_tint: Color, board: Color, lines: Array[String] = []) -> void:
	b.push(x, 0, z, yaw)
	for side: float in [-1.35, 1.35]:
		b.leg(side, 0, tall, 0.26, P.STEEL_DARK)
	var wide := maxf(title.length() * 0.78 + 0.9, 3.6)
	b.block(Vector3(0, tall - 1.0, 0), Vector3(wide, 1.9, 0.42), board)
	var was := b.use(Tier.DETAIL)
	# Rounded ends, a stepped crest, collars round the posts and ties between them.
	for way: float in [-1.0, 1.0]:
		b.turned([Vector2(0.21, 0), Vector2(0.21, 1.9)], 12, [board], Vector3(way * wide * 0.5, tall - 1.95, 0))
		b.turned([Vector2(0.27, 0), Vector2(0.3, 0.08), Vector2(0.27, 0.16), Vector2(0, 0.16)], 12, [P.WHITE], Vector3(way * wide * 0.5, tall, 0))
		b.box(Vector3(way * 1.35, b.ground(way * 1.35, 0) + 0.14, 0), Vector3(0.62, 0.36, 0.62), P.CONCRETE)
		b.box(Vector3(way * 1.35, b.ground(way * 1.35, 0) + 0.36, 0), Vector3(0.42, 0.08, 0.42), P.STEEL_DARK)
	for k in 3:
		b.box(Vector3(0, tall + 0.24 + k * 0.13, 0), Vector3(wide * (0.6 - k * 0.18), 0.14, 0.42 - k * 0.08), P.WHITE if k % 2 else board)
	b.box(Vector3(0, tall - 2.32 - lines.size() * 0.95, 0), Vector3(2.7, 0.12, 0.12), P.STEEL_DARK)
	b.use(was)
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
	b.solid_box(Vector3(x, y + 0.75, z), Vector3(2.0, 0.09, 0.85))
	for k in 5:
		b.box(Vector3(x, y + 0.77, z + (k - 2) * 0.172), Vector3(2.0, 0.045, 0.155), P.TIMBER_LIGHT)
	b.solid_box(Vector3(x, y + 0.36, z), Vector3(1.6, 0.72, 1.5))
	for way: float in [-1.0, 1.0]:
		b.solid_box(Vector3(x, y + 0.45, z + way * 0.78), Vector3(2.0, 0.08, 0.3))
		for k: float in [-0.5, 0.5]:
			b.box(Vector3(x, y + 0.465, z + way * 0.78 + k * 0.155), Vector3(2.0, 0.045, 0.14), P.TIMBER_LIGHT)
		b.box(Vector3(x + way * 0.7, y + 0.4, z), Vector3(0.07, 0.09, 1.75), P.TIMBER_DARK)
		b.box(Vector3(x + way * 0.7, y + 0.7, z), Vector3(0.07, 0.09, 0.8), P.TIMBER_DARK)
		b.bar(Vector3(x + way * 0.7, y, z - 0.75), Vector3(x + way * 0.7, y + 0.72, z + 0.2), 0.09, 0.09, P.TIMBER_DARK)
		b.bar(Vector3(x + way * 0.7, y, z + 0.75), Vector3(x + way * 0.7, y + 0.72, z - 0.2), 0.09, 0.09, P.TIMBER_DARK)
	b.use(was)


## A counter with things on it, or shelves, for a room you can walk into.
## Bare on top: a till on one is a real one, see cash_spots.gd.
static func counter(b: PoiBuilder, x: float, z: float, wide: float, yaw := 0.0, tint := P.TEAL) -> void:
	b.push(x, 0, z, yaw)
	var was := b.use(Tier.DETAIL)
	b.shaded(false)
	b.block(Vector3(0, 0.54, -0.02), Vector3(wide, 0.92, 0.59), tint)
	b.box(Vector3(0, 0.05, -0.05), Vector3(wide - 0.06, 0.1, 0.5), P.CHARCOAL)
	# Framed panels along the front, and a top with a rounded lip.
	var panels := maxi(roundi(wide / 0.9), 1)
	for up: float in [0.17, 0.92]:
		b.box(Vector3(0, up, 0.29), Vector3(wide, 0.12, 0.05), tint.darkened(0.14))
	for k in panels + 1:
		b.box(Vector3((float(k) / panels - 0.5) * (wide - 0.1), 0.545, 0.29), Vector3(0.1, 0.63, 0.05), tint.darkened(0.14))
	b.box(Vector3(0, 1.035, 0), Vector3(wide + 0.12, 0.07, 0.8), P.CREAM)
	b.pipe(Vector3(-wide * 0.5 - 0.06, 1.035, 0.4), Vector3(wide * 0.5 + 0.06, 1.035, 0.4), 0.035, P.CREAM, 8)
	b.shaded(true)
	b.use(was)
	b.pop()


static func shelves(b: PoiBuilder, x: float, z: float, wide: float, yaw := 0.0) -> void:
	b.push(x, 0, z, yaw)
	var was := b.use(Tier.DETAIL)
	b.shaded(false)
	b.solid_box(Vector3(0, 0.9, 0), Vector3(wide, 1.8, 0.5))
	b.box(Vector3(0, 0.95, -0.22), Vector3(wide, 1.7, 0.04), P.CREAM)
	b.box(Vector3(0, 0.05, 0.0), Vector3(wide - 0.04, 0.1, 0.46), P.CHARCOAL)
	var bays := maxi(roundi(wide / 1.3), 1)
	for k in bays + 1:
		b.box(Vector3((float(k) / bays - 0.5) * (wide - 0.05), 0.93, -0.18), Vector3(0.05, 1.86, 0.06), P.STEEL_DARK)
	var goods: Array[Color] = [P.RED, P.MUSTARD, P.TEAL, P.ORANGE, P.SKY, P.GREEN]
	for row in 3:
		var y := 0.15 + row * 0.58
		b.box(Vector3(0, y, 0.02), Vector3(wide, 0.035, 0.46), P.WHITE)
		b.box(Vector3(0, y, 0.255), Vector3(wide, 0.06, 0.015), P.RED if row == 2 else P.CREAM)  # Price rail.
		# What people left: runs of one thing side by side, with bare board between.
		var at := -wide * 0.5 + 0.12
		var dice := roundi(wide * 10.0) + row * 5 + roundi(x * 3.0 + z * 7.0)
		while at < wide * 0.5 - 0.5:
			dice += 1
			var kind := posmod(hash(dice), 6)
			var tint := goods[posmod(hash(dice) / 7, goods.size())]
			if kind == 5:
				at += 0.45
				continue
			at = _goods(b, Vector3(at, y + 0.018, 0.1), kind, tint, 2 + posmod(dice, 3), dice, wide * 0.5 - 0.1)
	b.shaded(true)
	b.use(was)
	b.pop()


## Some of one product, from `at` rightwards. Says where the next may start.
static func _goods(b: PoiBuilder, at: Vector3, kind: int, tint: Color, count: int, dice: int, end: float) -> float:
	var step: float = [0.24, 0.13, 0.15, 0.36, 0.2][kind]
	for k in count:
		if at.x + step > end:
			break
		var mid := at + Vector3(step * 0.5, 0, 0.02 * (posmod(dice + k * 3, 3) - 1))
		match kind:
			0:  # Cereal boxes, one pushed askew.
				var turn := Basis(Vector3.UP, 0.25 if posmod(dice + k, 4) == 0 else 0.0)
				b.box(mid + Vector3.UP * 0.16, Vector3(0.2, 0.32, 0.08), tint, turn)
				b.box(mid + Vector3.UP * 0.18, Vector3(0.14, 0.12, 0.086), P.WHITE, turn)
			1:  # Tins, stacked two high at the start of the run.
				for up in 2 if k == 0 else 1:
					b.turned([Vector2(0.054, 0), Vector2(0.052, 0.025), Vector2(0.052, 0.115), Vector2(0.054, 0.14), Vector2(0, 0.135)], 10, [P.STEEL, tint, P.STEEL], mid + Vector3.UP * 0.14 * up)
			2:  # Bottles.
				b.turned([Vector2(0.05, 0), Vector2(0.05, 0.17), Vector2(0.018, 0.25), Vector2(0.021, 0.31), Vector2(0, 0.31)], 10, [tint, tint, P.WHITE], mid)
				b.turned([Vector2(0.052, 0.05), Vector2(0.052, 0.13)], 10, [P.CREAM], mid)
			3:  # A cut-open carton, empty.
				var was := b.clad(Surface.Kind.PLAIN)
				for way: float in [-1.0, 1.0]:
					b.box(mid + Vector3(way * 0.15, 0.09, 0), Vector3(0.012, 0.18, 0.26), P.TIMBER_LIGHT)
					b.box(mid + Vector3(0, 0.09, way * 0.13), Vector3(0.31, 0.18, 0.012), P.TIMBER_LIGHT)
				b.box(mid + Vector3.UP * 0.01, Vector3(0.3, 0.015, 0.26), P.TIMBER_LIGHT)
				b.clad(was)
			_:  # Jars.
				b.turned([Vector2(0.066, 0), Vector2(0.07, 0.12), Vector2(0.058, 0.145), Vector2(0.06, 0.18), Vector2(0, 0.18)], 10, [tint, tint, P.WHITE], mid)
		at.x += step
	return at.x + 0.06
