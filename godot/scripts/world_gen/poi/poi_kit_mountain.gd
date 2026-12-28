class_name PoiKitMountain
extends RefCounted
## The high country: the fire lookout on its summit, with a ranger lodge, a helipad and a
## radio mast along the same ridge, and the timber lodge where the fire road begins.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
const LOOKOUT_DECK := 13.0


static func fire_lookout(b: PoiBuilder) -> void:
	b.group(&"Turnaround")
	b.plinth(Rect2(-4.4, -4.4, 8.8, 8.8), 0.03, Color("b88c5c"), P.STONE, 0.4, 0.8)
	b.group(&"LookoutTower")
	b.push(5, 0, -15, 90)
	lookout_tower(b)
	b.pop()
	b.group(&"RangerLodge")
	b.push(27, 0, 4, 135)
	a_frame(b, 10.0, 11.0, 8.8, P.BRICK, P.TIMBER, 4.0, "RANGERS")
	b.pop()
	b.group(&"Helipad")
	PoiParts.helipad(b, 6, 24, 0.35, 6.5)
	b.group(&"RadioMast")
	PoiParts.radio_mast(b, -17, -20, 24.0, 8.0)
	b.group(&"Grounds")
	b.path([Vector2(3, -3), Vector2(9, -7), Vector2(20, -10), Vector2(32, -8), Vector2(34, -5)], 1.8, Color("b88c5c"))
	b.path([Vector2(2, 3), Vector2(5, 16)], 1.8, Color("b88c5c"))
	b.push(-7, 0, 9, 200)
	PoiKitTown.timber_sign(b, "LOOKOUT SUMMIT")
	b.pop()
	# A rail along the drop to the south.
	for k in 8:
		var a := Vector2.from_angle(deg_to_rad(20.0 + k * 9.0)) * 34.0
		var c := Vector2.from_angle(deg_to_rad(29.0 + k * 9.0)) * 34.0
		b.leg(a.x, a.y, b.ground(a.x, a.y) + 1.1, 0.2, P.TIMBER_DARK)
		for h: float in [0.5, 0.95]:
			b.bar(Vector3(a.x, b.ground(a.x, a.y) + h, a.y), Vector3(c.x, b.ground(c.x, c.y) + h, c.y), 0.1, 0.16, P.TIMBER_LIGHT, true)
	for spot: Vector2 in [Vector2(18, 20), Vector2(24, 18)]:
		PoiParts.bench(b, spot.x, spot.y, 0.0, b.ground(spot.x, spot.y))


## A cab on tall braced legs. Stairs double back up the +z side to a deck all round it.
static func lookout_tower(b: PoiBuilder) -> void:
	var top := LOOKOUT_DECK
	var was := b.use(Tier.SKYLINE)
	var feet: Array[Vector3] = []
	var heads: Array[Vector3] = []
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var foot := corner * 3.9
		b.leg(foot.x, foot.y, b.ground(foot.x, foot.y) + 0.5, 1.1, P.CONCRETE)
		feet.append(Vector3(foot.x, b.ground(foot.x, foot.y) + 0.4, foot.y))
		heads.append(Vector3(corner.x * 3.1, top - 0.45, corner.y * 3.1))
		b.bar(feet[-1], heads[-1], 0.42, 0.42, P.TIMBER_DARK, true)
	for k in 4:
		var next := (k + 1) % 4
		for bay in 3:
			var low := bay / 3.0
			var high := (bay + 1) / 3.0
			PoiParts.cross(b, feet[k].lerp(heads[k], low), feet[k].lerp(heads[k], high), feet[next].lerp(heads[next], low), feet[next].lerp(heads[next], high), 0.2, P.TIMBER)
			b.bar(feet[k].lerp(heads[k], high), feet[next].lerp(heads[next], high), 0.28, 0.3, P.TIMBER_DARK)
	# The deck, on joists.
	var half := 4.4
	b.block(Vector3(0, top - 0.09, 0), Vector3(half * 2.0, 0.18, half * 2.0), P.TIMBER_LIGHT)
	b.box(Vector3(0, top - 0.3, 0), Vector3(half * 2.0 - 0.3, 0.26, half * 2.0 - 0.3), P.TIMBER_DARK)
	b.use(Tier.DETAIL)
	for k in 12:
		b.box(Vector3(-half + 0.36 + k * 0.735, top + 0.005, 0), Vector3(0.05, 0.02, half * 2.0), P.TIMBER)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.bar(Vector3(x * 3.2, top - 2.0, z * 3.2), Vector3(x * 4.2, top - 0.35, z * 4.2), 0.18, 0.18, P.TIMBER)
	b.use(Tier.SKYLINE)
	_cab(b, top)
	b.use(Tier.SHELL)
	# Rails, open where the stair's last landing meets the deck.
	var ground_at := b.ground(-3.0, half + 2.0) + 0.02
	var end := (top - ground_at) / 4.0 / PoiParts.STAIR * 0.5
	PoiParts.rail(b, Vector3(-half, top, -half), Vector3(half, top, -half), P.TIMBER_DARK, 1.05, 3)
	PoiParts.rail(b, Vector3(half, top, -half), Vector3(half, top, half), P.TIMBER_DARK, 1.05, 3)
	PoiParts.rail(b, Vector3(-half, top, -half), Vector3(-half, top, half), P.TIMBER_DARK, 1.05, 3)
	PoiParts.rail(b, Vector3(-end + 0.1, top, half), Vector3(half, top, half), P.TIMBER_DARK, 1.05, 3)
	PoiParts.rail(b, Vector3(-half, top, half), Vector3(-end - 1.45, top, half), P.TIMBER_DARK, 1.05, 3)
	b.push(0, 0, half)
	PoiParts.stair_tower(b, 4, top, ground_at, P.TIMBER_LIGHT, P.TIMBER_DARK)
	b.pop()
	b.use(was)


## Glass on all four sides, a hipped roof with deep eaves, and the firefinder inside.
static func _cab(b: PoiBuilder, y: float) -> void:
	b.push(0, y, 0)
	var half := 2.4
	var sill := 0.95
	var head := 2.65
	for side in 4:
		b.push(0, 0, 0, side * 90.0)
		var open := side == 0
		# Side 0 has the way in, by the stairs.
		if open:
			b.block(Vector3(-1.95, head * 0.5, half - 0.08), Vector3(0.9, head, 0.16), P.WHITE)
			b.block(Vector3(1.0, sill * 0.5, half - 0.08), Vector3(2.8, sill, 0.16), P.WHITE)
		else:
			b.block(Vector3(0, sill * 0.5, half - 0.08), Vector3(half * 2.0, sill, 0.16), P.WHITE)
		b.block(Vector3(0, head + 0.15, half - 0.08), Vector3(half * 2.0, 0.3, 0.16), P.WHITE)
		b.block(Vector3(half - 0.09, (sill + head) * 0.5, half - 0.09), Vector3(0.2, head - sill, 0.2), P.WHITE)
		b.box(Vector3(0, sill, half), Vector3(half * 2.0 + 0.1, 0.09, 0.22), P.TIMBER_DARK) if not open else b.box(Vector3(1.0, sill, half), Vector3(2.8, 0.09, 0.22), P.TIMBER_DARK)
		var from := -0.4 if open else -half + 0.2
		b.opening(&"pane", Vector3((from + half - 0.2) * 0.5, sill, half - 0.08), Vector2(half - 0.2 - from, head - sill), P.PANE_LIGHT)
		if open:
			b.box(Vector3(-0.36, head * 0.5, half - 0.08), Vector3(0.12, head, 0.18), P.TIMBER_DARK)
			b.box(Vector3(-1.54, head * 0.5, half - 0.08), Vector3(0.12, head, 0.18), P.TIMBER_DARK)
		for x: float in ([0.55, 1.4] if open else [-1.2, 0.0, 1.2]):
			b.box(Vector3(x, (sill + head) * 0.5, half - 0.08), Vector3(0.08, head - sill, 0.12), P.WHITE)
		# Storm shutters, propped up over the glass.
		var tier := b.use(Tier.DETAIL)
		for x: float in [-1.2, 1.2]:
			b.bar(Vector3(x, head + 0.1, half + 0.04), Vector3(x, head + 0.02, half + 1.0), 2.2, 0.06, P.GREEN)
			b.bar(Vector3(x * 1.7, sill + 0.1, half), Vector3(x * 1.7, head, half + 0.95), 0.05, 0.05, P.TIMBER_DARK)
		b.use(tier)
		b.pop()
	b.push(0, head + 0.3, 0)
	PoiParts.hip(b, half * 2.0, half * 2.0, 1.9, P.GREEN, P.WHITE, 1.05)
	b.bar(Vector3(0, 1.8, 0), Vector3(0, 4.2, 0), 0.07, 0.07, P.CHARCOAL)
	b.pop()
	b.use(Tier.DETAIL)
	# The firefinder: a sighting ring over a round map on its stand.
	b.push(0.2, 0, -0.3)
	b.box(Vector3(0, 0.05, 0), Vector3(0.8, 0.1, 0.8), P.TIMBER_DARK)
	b.drum(Vector3(0, 0.1, 0), 0.26, 0.85, P.TIMBER, 8)
	b.turned([Vector2(0, 0), Vector2(0.52, 0), Vector2(0.52, 0.07), Vector2(0, 0.07)], 16, [P.CHARCOAL], Vector3(0, 0.95, 0))
	b.turned([Vector2(0.44, 0.075), Vector2(0, 0.08)], 16, [P.CREAM], Vector3(0, 0.95, 0))
	b.turned([Vector2(0.52, 0.07), Vector2(0.52, 0.13), Vector2(0.45, 0.13), Vector2(0.45, 0.07)], 16, [P.MUSTARD], Vector3(0, 0.95, 0))
	b.box(Vector3(0, 1.18, 0.44), Vector3(0.05, 0.24, 0.04), P.MUSTARD)
	b.box(Vector3(0, 1.18, -0.44), Vector3(0.05, 0.24, 0.04), P.MUSTARD)
	b.pop()
	b.block(Vector3(1.75, 0.42, -1.2), Vector3(0.95, 0.16, 1.95), P.RED)
	b.box(Vector3(1.75, 0.2, -1.2), Vector3(0.9, 0.3, 1.9), P.TIMBER)
	b.block(Vector3(-1.7, 0.78, -1.75), Vector3(1.0, 0.08, 0.7), P.TIMBER_LIGHT)
	b.lamp(Vector3(0, 2.4, 0), 6.0, 0.8)
	b.use(Tier.SKYLINE)
	b.pop()


## A steep timber A-frame: the roof runs to the ground, the front is glass over an open
## door, and the roof carries on over a deck. The front is +z.
static func a_frame(b: PoiBuilder, wide: float, deep: float, tall: float, roof: Color, timber: Color, deck: float, title := "") -> void:
	var half := wide * 0.5
	var area := Rect2(-half, -deep * 0.5, wide, deep + deck)
	var top := maxf(b.survey(area).y, 0.0) + 0.1
	b.plinth(area, top, P.TIMBER_LIGHT, P.STONE, 0.5, 0.9)
	b.push(0, top, 0)
	var big := wide > 9.0
	var was := b.use(Tier.SKYLINE if big else Tier.SHELL)
	var front := deep * 0.5
	var out := front + deck * 0.7
	var thick := 0.32
	for way: float in [-1.0, 1.0]:
		var foot := Vector3(way * (half + 0.55), -0.12, 0)
		var lift := Vector3(way * thick * 0.75, thick * 0.6, 0)
		var head := Vector3(0, tall, 0)
		b.hull([head + Vector3(0, 0, -front - 0.5), foot + Vector3(0, 0, -front - 0.5), foot + Vector3(0, 0, out), head + Vector3(0, 0, out),
			head + Vector3(0, thick * 1.5, -front - 0.5), foot + lift + Vector3(0, 0, -front - 0.5), foot + lift + Vector3(0, 0, out), head + Vector3(0, thick * 1.5, out)], roof)
		# Rake boards along both ends.
		for z: float in [out + 0.05, -front - 0.55]:
			b.bar(foot + lift * 0.4 + Vector3(0, 0, z), head + Vector3(0, thick * 0.7, z), 0.12, 0.5, P.CREAM)
		b.use(Tier.DETAIL)
		var seams := roundi((deep + deck) / 1.1)
		for k in range(1, seams):
			var z := lerpf(-front - 0.5, out, float(k) / seams)
			b.bar(foot + lift + Vector3(0, 0, z), head + Vector3(0, thick * 1.5, z), 0.07, 0.1, roof.darkened(0.15))
		b.use(Tier.SHELL)
		# Under the overhang the roof shows its boards and rafters.
		b.use(Tier.DETAIL)
		var inner := Vector3(-way * 0.05, -0.04, 0)
		var skin := 0.03
		for part: Array in [[front - 0.4, out], [-front - 0.5, -front + 0.4]]:
			var z0: float = part[0]
			var z1: float = part[1]
			b.hull([head + inner + Vector3(0, -skin, z0), foot + inner + Vector3(0, 0, z0), foot + inner + Vector3(0, 0, z1), head + inner + Vector3(0, -skin, z1),
				head + Vector3(0, 0, z0), foot + Vector3(0, 0, z0), foot + Vector3(0, 0, z1), head + Vector3(0, 0, z1)], P.TIMBER_LIGHT, false)
		var rafters := maxi(roundi((out - front) / 0.9), 1)
		for k in rafters:
			var z := front + (k + 0.6) * (out - front) / rafters
			b.bar(foot + inner * 2.4 + Vector3(0, 0, z), head + inner * 2.4 + Vector3(0, 0, z), 0.12, 0.18, P.TIMBER_DARK)
		b.use(Tier.SHELL)
		# The roof flares out past the end walls, so a wedge of boards closes each side of them.
		for z: float in [front - 0.3, -front]:
			var wall := Vector3(way * (half - 0.1), 0, z)
			var peak := head + Vector3(0, -0.12, z)
			var deep_in := Vector3(0, 0, 0.3)
			b.hull([peak, wall, wall + deep_in, peak + deep_in,
				head + Vector3(0, 0, z), foot + Vector3(0, 0, z), foot + Vector3(0, 0, z + 0.3), head + Vector3(0, 0, z + 0.3)], timber, false)
		# Posts that carry the overhang.
		if deck > 0.0:
			var x := way * half * 0.62
			b.block(Vector3(x, tall * 0.19, out - 0.35), Vector3(0.26, tall * 0.38, 0.26), P.TIMBER_DARK)
			b.use(Tier.DETAIL)
			# A squared stone foot in two courses, under a cap.
			b.box(Vector3(x, 0.13, out - 0.35), Vector3(0.52, 0.26, 0.52), P.STONE)
			b.box(Vector3(x, 0.37, out - 0.35), Vector3(0.46, 0.22, 0.46), P.STONE.lightened(0.06))
			b.box(Vector3(x, 0.51, out - 0.35), Vector3(0.56, 0.07, 0.56), P.STONE_LIGHT)
			b.bar(Vector3(x, tall * 0.38 - 1.1, out - 0.35), Vector3(x - way * 0.95, tall * 0.38 - 0.1, out - 0.35), 0.16, 0.18, P.TIMBER_DARK)
			b.use(Tier.SHELL)
		b.use(Tier.SKYLINE if big else Tier.SHELL)
	b.box(Vector3(0, tall + thick * 1.55, (out - front - 0.5) * 0.5), Vector3(0.5, 0.2, out + front + 0.6), roof.darkened(0.15))
	b.use(Tier.SHELL)
	# Field stones heaped along the foot of the roof.
	b.use(Tier.DETAIL)
	for way: float in [-1.0, 1.0]:
		var count := roundi((out + front) / 0.8)
		for k in count:
			var dice := hash(Vector3i(k, int(way), roundi(wide)))
			var size := 0.3 + 0.04 * (dice % 5)
			b.boulder(Vector3(way * (half + 0.62 + 0.03 * (dice % 6)), 0.0, lerpf(-front - 0.3, out - 0.2, (k + 0.5) / count)), Vector3(size, size * 0.75, size * 1.15), P.STONE if dice % 3 else P.STONE_LIGHT, P.STONE_LIGHT, dice)
	b.use(Tier.SHELL)
	if deck > 0.0:
		b.block(Vector3(0, tall * 0.38, out - 0.35), Vector3(half * 1.26, 0.28, 0.24), P.TIMBER_DARK)
	var door_wide := 1.6
	var outline: Array[Vector2] = [Vector2(-half, 0), Vector2(0, tall), Vector2(half, 0)]
	for end: float in [front, -front]:
		b.push(0, 0, end, 0.0 if end > 0.0 else 180.0)
		cut_wall(b, outline, Rect2(-door_wide * 0.5, 0, door_wide, 2.3) if end > 0.0 else Rect2(), timber)
		if end > 0.0:
			b.opening(&"door", Vector3(0, 0, -0.15), Vector2(door_wide, 2.3), P.TIMBER_DARK)
		_a_frame_glass(b, half, tall, end > 0.0, door_wide)
		b.pop()
	if deck > 0.0:
		var edge := front + deck - 0.15
		for way: float in [-1.0, 1.0]:
			PoiParts.rail(b, Vector3(way * half, 0, edge), Vector3(way * 1.4, 0, edge), P.TIMBER_DARK, 1.0, 3)
			PoiParts.rail(b, Vector3(way * half, 0, front + 0.3), Vector3(way * half, 0, edge), P.TIMBER_DARK, 1.0, 3)
	b.use(Tier.DETAIL)
	if title != "":
		b.box(Vector3(0, tall * 0.38, out - 0.2), Vector3(title.length() * 0.52 + 0.7, 0.72, 0.1), P.TIMBER_DARK)
		b.letter(title, Vector3(0, tall * 0.38, out - 0.13), 0.46, P.CREAM)
	b.use(Tier.SHELL)
	if big:
		PoiParts.chimney(b, -half * 0.55, -front * 0.45, 0.0, tall + 1.3, 1.5, P.STONE)
		var hearth := -half * 0.55 + 0.77
		b.use(Tier.DETAIL)
		b.box(Vector3(hearth, 0.6, -front * 0.45), Vector3(0.06, 0.9, 0.9), P.CHARCOAL)
		b.skin = Coat.GLOW
		b.box(Vector3(hearth + 0.03, 0.4, -front * 0.45), Vector3(0.06, 0.4, 0.6), Color("ff9a3c"))
		b.skin = Coat.MATTE
		b.block(Vector3(half * 0.35, 0.3, -front * 0.4), Vector3(0.9, 0.55, 2.2), P.RED)
		b.box(Vector3(half * 0.35 + 0.4, 0.6, -front * 0.4), Vector3(0.24, 0.8, 2.2), P.RED)
		b.box(Vector3(0, 0.02, -front * 0.4), Vector3(2.4, 0.03, 3.0), P.TEAL)
		PoiParts.bench(b, half * 0.6, front + deck * 0.45, 0.0)
	b.lamp(Vector3(0, minf(tall * 0.45, 3.0), 0), 7.0, 0.7)
	b.pop()
	b.use(was)


static func _a_frame_glass(b: PoiBuilder, half: float, tall: float, front: bool, door_wide: float) -> void:
	var z := 0.05
	var room := func(y: float) -> float: return half * (1.0 - y / tall) - 0.55
	b.use(Tier.SHELL)
	# The great window: a trapezium over the door, up into the gable.
	var low := 2.75 if front else 1.3
	var high := tall * 0.86
	var low_half: float = room.call(low)
	var high_half := maxf(room.call(high), 0.08)
	b.skin = Coat.PANE  # Lit from inside after dark, like the other windows.
	b.prism([Vector2(-low_half, low), Vector2(low_half, low), Vector2(high_half, high), Vector2(-high_half, high)], 0.0, 0.015, PoiParts.DARK, false)
	b.skin = Coat.MATTE
	var corners := PackedVector3Array()
	for part: Array in [[0.0, low_half], [high - low, high_half]]:
		for spot: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, -0.03), Vector2(-1, -0.03)]:
			corners.append(Vector3(spot.x * (part[1] as float), part[0], spot.y))
	b.opening(&"pane", Vector3(0, low, z), Vector2(low_half * 2.0, high - low), P.PANE_LIGHT, {"corners": corners})
	b.use(Tier.DETAIL)
	b.box(Vector3(0, (low + high) * 0.5, z + 0.02), Vector3(0.16, high - low, 0.12), P.CREAM)
	b.box(Vector3(0, low, z + 0.03), Vector3(low_half * 2.0 + 0.3, 0.18, 0.18), P.CREAM)
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(way * low_half, low, z + 0.02), Vector3(way * high_half, high, z + 0.02), 0.12, 0.16, P.CREAM)
		if low_half > 1.9:
			var x := way * low_half * 0.5
			b.box(Vector3(x, (low + tall * (1.0 - (absf(x) + 0.55) / half)) * 0.5, z + 0.02), Vector3(0.12, tall * (1.0 - (absf(x) + 0.55) / half) - low, 0.1), P.CREAM)
	var mid := lerpf(low, high, 0.5)
	b.box(Vector3(0, mid, z + 0.02), Vector3((room.call(mid) as float) * 2.0, 0.12, 0.1), P.CREAM)
	if front:
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(way * (door_wide * 0.5 + 0.09), 1.15, 0.03), Vector3(0.18, 2.3, 0.2), P.CREAM)
			if half > 4.0:
				b.box(Vector3(way * half * 0.42, 1.45, 0.02), Vector3(1.3, 1.2, 0.1), P.CREAM)
				PoiParts.shallow_window(b, Vector3(way * half * 0.42, 0.96, 0.07), Vector2(1.08, 0.98), true)
		b.box(Vector3(0, 2.4, 0.03), Vector3(door_wide + 0.36, 0.2, 0.22), P.CREAM)
	b.use(Tier.SHELL)


## A wall under any outline (left to right, y the top), with one opening from the floor.
## Its outer face is at z = 0.
static func cut_wall(b: PoiBuilder, outline: Array[Vector2], open: Rect2, tint: Color, thick := 0.3) -> void:
	var tops: Array[Vector2] = []
	for i in outline.size() - 1:
		tops.append(outline[i])
		for x: float in ([open.position.x, open.end.x] if open.has_area() else []):
			if x > outline[i].x + 0.001 and x < outline[i + 1].x - 0.001:
				tops.append(outline[i].lerp(outline[i + 1], (x - outline[i].x) / (outline[i + 1].x - outline[i].x)))
	tops.append(outline[-1])
	for i in tops.size() - 1:
		var a := tops[i]
		var c := tops[i + 1]
		var foot := 0.0
		if open.has_area() and (a.x + c.x) * 0.5 > open.position.x and (a.x + c.x) * 0.5 < open.end.x:
			foot = open.end.y
		if maxf(a.y, c.y) <= foot + 0.01 or c.x - a.x < 0.001:
			continue
		b.hull([Vector3(a.x, foot, -thick), Vector3(c.x, foot, -thick), Vector3(c.x, foot, 0), Vector3(a.x, foot, 0),
			Vector3(a.x, maxf(a.y, foot), -thick), Vector3(c.x, maxf(c.y, foot), -thick), Vector3(c.x, maxf(c.y, foot), 0), Vector3(a.x, maxf(a.y, foot), 0)], tint)


# The timber lodge, at the foot of the climb

static func timber_lodge(b: PoiBuilder) -> void:
	b.group(&"Turnaround")
	b.plinth(Rect2(-7, -7, 14, 14), 0.03, P.ASPHALT, P.STONE, 0.4, 0.8)
	b.group(&"Lodge")
	b.push(-36, 0, -6, 90)
	a_frame(b, 17.0, 19.0, 14.5, P.GREEN, P.TIMBER, 6.0, "TIMBER LODGE")
	b.pop()
	b.path([Vector2(-7, -3), Vector2(-20, -6)], 3.0, P.PAVING)
	b.group(&"Cabins")
	for cabin: Array in [[-30.0, -44.0, 60.0, P.BRICK], [-8.0, -54.0, 20.0, P.GREEN], [16.0, -50.0, -10.0, P.SLATE], [-34.0, 34.0, 90.0, P.BRICK]]:
		b.push(cabin[0], 0, cabin[1], cabin[2])
		a_frame(b, 8.0, 8.5, 7.2, cabin[3], P.TIMBER_LIGHT, 2.6)
		b.pop()
	b.group(&"Helipad")
	PoiParts.helipad(b, 48, 16, 0.3, 8.0)
	b.group(&"RadioMast")
	PoiParts.radio_mast(b, 52, -8, 22.0, 8.0)
	b.group(&"Woodshed")
	_woodshed(b, -36, 18)
	b.group(&"Campfire")
	PoiKitTown.campfire(b, -14, -26)
	b.group(&"LodgeSign")
	b.push(-15, 0, 18, 60)
	PoiKitTown.timber_sign(b, "ROCKY MOUNTAIN PASS")
	b.pop()
	for spot: Vector2 in [Vector2(-10, 10), Vector2(-13, -15), Vector2(10, -20)]:
		PoiParts.streetlamp(b, spot.x, spot.y, 90, P.TIMBER_DARK)


static func _woodshed(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, 0, z, 90)
	var area := Rect2(-3.2, -1.6, 6.4, 3.2)
	var top := maxf(b.survey(area).y, 0.0) + 0.1
	b.plinth(area, top, P.STONE_LIGHT, P.STONE)
	b.push(0, top, 0)
	for px: float in [-3.0, 0.0, 3.0]:
		for pz: float in [-1.4, 1.4]:
			b.block(Vector3(px, 1.2, pz), Vector3(0.2, 2.4, 0.2), P.TIMBER_DARK)
	b.push(0, 2.4, 0)
	PoiParts.gable(b, 6.2, 3.2, 1.2, P.GREEN, P.TIMBER, P.CREAM, 0.4)
	b.pop()
	b.solid_box(Vector3(0, 0.85, -0.2), Vector3(5.6, 1.7, 1.6))
	var was := b.use(Tier.DETAIL)
	for row in 5:
		for k in 15:
			b.pipe(Vector3(-2.6 + k * 0.37, 0.2 + row * 0.33, -1.0), Vector3(-2.6 + k * 0.37, 0.2 + row * 0.33, 0.6), 0.17, P.TIMBER_LIGHT if (k + row) % 3 else P.TIMBER, 6)
	b.use(was)
	b.pop()
	b.pop()
