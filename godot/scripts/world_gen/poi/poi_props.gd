class_name PoiProps
extends RefCounted
## The things people leave about: gardens, streets, farmyards, mines, old towns and quays. Any
## kit can call these. The origin is on the ground at the middle of the prop, the front is +z,
## and `y` is the floor it stands on; left out, that is the ground under it. The footprint is
## given wide (x) by deep (z), in metres.
##
## Nothing here opens or is searched, so none of it needs a place in no_fake_props: what could
## be mistaken for a container stands open and empty. Small parts are all in Tier.DETAIL.
##
## Every prop but the fence, the track, the lamps and the jetty takes (b, x, z, yaw, y) first.
## PoiLife says where they stand in the places that are there already.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat

const HAY := Color("d9ab45")
const ROPE := Color("a88f5c")
const NET := Color("3f7f78")
const ORE := Color("6f5a4d")
const COAL := Color("2b2c33")
const OLD_WOOD := Surface.WEATHERED
const LYING := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))  # turned() along x.


# Shared strokes

static func _begin(b: PoiBuilder, x: float, z: float, yaw: float, y: float) -> void:
	b.push(x, b.ground(x, z) if is_nan(y) else y, z, yaw)
	b.hold(Tier.DETAIL)


static func _end(b: PoiBuilder) -> void:
	b.release()
	b.pop()


## A bent rod or pipe through all of these.
static func _rod(b: PoiBuilder, line: Array[Vector3], radius: float, tint: Color, sides := 8) -> void:
	for k in line.size() - 1:
		b.pipe(line[k], line[k + 1], radius, tint, sides)


## A round hoop. Its hole looks along y before `turn`.
static func _hoop(b: PoiBuilder, mid: Vector3, radius: float, thick: float, tint: Color, turn := Basis.IDENTITY, sides := 16, tall := 0.0) -> void:
	var ring: Array[Vector2] = []
	for k in 7:
		var a := TAU * k / 6.0 - PI * 0.5
		ring.append(Vector2(radius + cos(a) * thick, sin(a) * maxf(tall, thick)))
	b.turned(ring, sides, [tint], mid, turn)


## A wheel with a tire, turning about x.
static func _wheel(b: PoiBuilder, mid: Vector3, radius: float, wide: float, hub := P.STEEL, tire := P.RUBBER) -> void:
	var half := wide * 0.5
	b.turned([Vector2(radius * 0.6, -half), Vector2(radius * 0.88, -half), Vector2(radius, -half * 0.6), Vector2(radius, half * 0.6), Vector2(radius * 0.88, half), Vector2(radius * 0.6, half)], 16, [tire], mid, LYING)
	b.turned([Vector2(0, -half * 0.75), Vector2(radius * 0.2, -half * 0.9), Vector2(radius * 0.24, -half * 0.6), Vector2(radius * 0.62, -half * 0.7), Vector2(radius * 0.62, half * 0.7), Vector2(radius * 0.24, half * 0.6), Vector2(radius * 0.2, half * 0.9), Vector2(0, half * 0.75)], 14, [hub], mid, LYING)


## A wooden wheel with spokes and an iron rim, turning about x.
static func _spoked(b: PoiBuilder, mid: Vector3, radius: float, spokes: int, tint: Color, rim := P.STEEL_DARK, wide := 0.08) -> void:
	var half := wide * 0.5
	b.turned([Vector2(radius * 0.86, -half), Vector2(radius * 0.97, -half), Vector2(radius * 0.97, half), Vector2(radius * 0.86, half), Vector2(radius * 0.86, -half)], 20, [tint], mid, LYING)
	b.turned([Vector2(radius * 0.965, -half * 1.1), Vector2(radius, -half * 1.1), Vector2(radius, half * 1.1), Vector2(radius * 0.965, half * 1.1)], 20, [rim], mid, LYING)
	b.turned([Vector2(0, -wide * 1.4), Vector2(radius * 0.1, -wide * 1.4), Vector2(radius * 0.17, -half), Vector2(radius * 0.17, half), Vector2(radius * 0.1, wide * 1.4), Vector2(0, wide * 1.4)], 12, [rim], mid, LYING)
	for k in spokes:
		var way := Vector3(0, sin(TAU * k / spokes), cos(TAU * k / spokes))
		b.bar(mid + way * radius * 0.14, mid + way * radius * 0.88, half, half, tint)


## Heaped stuff: a low mound with loose lumps over it.
static func _heap(b: PoiBuilder, mid: Vector3, wide: float, tall: float, tint: Color, light: Color, lumps: int, dice: int) -> void:
	b.turned([Vector2(wide * 0.5, 0), Vector2(wide * 0.42, tall * 0.3), Vector2(wide * 0.27, tall * 0.68), Vector2(wide * 0.1, tall * 0.95), Vector2(0, tall)], 11, [tint], mid)
	for k in lumps:
		var a := k * 2.4 + dice
		var part := sqrt((k + 0.5) / lumps)
		var size := wide * (0.055 + 0.02 * ((k * 7 + dice) % 4))
		b.boulder(mid + Vector3(cos(a) * part * wide * 0.44, tall * (1.0 - part * 0.95) + size * 0.2, sin(a) * part * wide * 0.44), Vector3(size, size * 0.8, size * 0.9), tint if k % 3 else light, light, dice + k * 5, 0)


## Boards laid side by side along z, from x = -wide / 2.
static func _boards(b: PoiBuilder, mid: Vector3, wide: float, long: float, count: int, tint: Color, thick := 0.04) -> void:
	var each := wide / count
	for k in count:
		b.box(mid + Vector3((k + 0.5) * each - wide * 0.5, 0, 0), Vector3(each * 0.93, thick, long), tint.darkened(0.05 * ((k * 3) % 4)))


# Gardens and suburbs

## Two swings on an A-frame. 3.6 x 1.9, 2.3 tall. The legs are solid.
static func swing_set(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	b.pipe(Vector3(-1.7, 2.25, 0), Vector3(1.7, 2.25, 0), 0.045, tint, 10)
	for side: float in [-1.65, 1.65]:
		for way: float in [-1.0, 1.0]:
			b.pipe(Vector3(side * 1.06, 0, way * 0.92), Vector3(side, 2.27, 0), 0.04, P.WHITE, 10)
			b.box(Vector3(side * 1.06, 0.02, way * 0.92), Vector3(0.16, 0.05, 0.16), P.STEEL_DARK)
		b.pipe(Vector3(side * 1.03, 0.95, -0.54), Vector3(side * 1.03, 0.95, 0.54), 0.028, tint)
		b.solid_box(Vector3(side * 1.03, 0.5, 0), Vector3(0.12, 1.4, 1.5))
	for swing: Array in [[-0.75, 0.0], [0.75, 0.22]]:
		var foot := Vector3(swing[0], 0.55 + (swing[1] as float) * 0.2, swing[1])
		for way: float in [-0.23, 0.23]:
			b.pipe(Vector3(foot.x + way, 2.22, 0), foot + Vector3(way, 0.02, 0), 0.012, P.STEEL_DARK, 5)
			b.turned([Vector2(0.03, -0.05), Vector2(0.03, 0.05)], 8, [P.STEEL], Vector3(foot.x + way, 2.2, 0))
		b.box(foot, Vector3(0.54, 0.04, 0.2), P.CHARCOAL, Basis(Vector3.RIGHT, -(swing[1] as float) * 0.5))
	_end(b)


## Steps up to a deck and a slide down again. It can be walked up and slid down.
## 1.2 x 5.0 along z, the slide ends at +z. Solid.
static func slide(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.SKY) -> void:
	_begin(b, x, z, yaw, y)
	var top := 1.5
	b.block(Vector3(0, top - 0.05, -0.9), Vector3(0.9, 0.1, 0.9), P.MUSTARD)
	for sx: float in [-0.43, 0.43]:
		for sz: float in [-1.32, -0.48]:
			b.box(Vector3(sx, 1.15, sz), Vector3(0.08, 2.3, 0.08), P.WHITE)
			b.turned([Vector2(0.06, 0), Vector2(0.07, 0.05), Vector2(0, 0.1)], 10, [P.RED], Vector3(sx, 2.3, sz))
		for up: float in [1.95, 2.22]:
			b.box(Vector3(sx, up, -0.9), Vector3(0.05, 0.06, 0.84), P.RED)
	# The steps, over a slope to walk on.
	for k in 6:
		b.box(Vector3(0, (k + 0.5) * 0.25, -2.65 + k * 0.23), Vector3(0.78, 0.05, 0.22), P.WHITE)
	for sx: float in [-0.42, 0.42]:
		b.bar(Vector3(sx, 0.04, -2.75), Vector3(sx, top, -1.33), 0.05, 0.14, P.RED)
		b.pipe(Vector3(sx, 0.8, -2.7), Vector3(sx, 2.2, -1.33), 0.025, P.WHITE)
		b.pipe(Vector3(sx, 0.05, -2.72), Vector3(sx, 0.82, -2.7), 0.025, P.WHITE)
	b.solid_hull([Vector3(-0.42, 0, -2.85), Vector3(0.42, 0, -2.85), Vector3(0.42, 0, -1.35), Vector3(-0.42, 0, -1.35),
		Vector3(-0.42, 0.03, -2.85), Vector3(0.42, 0.03, -2.85), Vector3(0.42, top, -1.35), Vector3(-0.42, top, -1.35)])
	# The bed: a drop that flattens at the foot, with a lip down both sides.
	var line: Array[Vector2] = [Vector2(-0.46, top), Vector2(-0.2, top - 0.08), Vector2(1.5, 0.42), Vector2(1.85, 0.27), Vector2(2.2, 0.24)]
	for k in line.size() - 1:
		var from := Vector3(0, line[k].y, line[k].x)
		var to := Vector3(0, line[k + 1].y, line[k + 1].x)
		b.bar(from, to, 0.62, 0.05, tint, true)
		for sx: float in [-0.33, 0.33]:
			b.bar(from + Vector3(sx, 0.09, 0), to + Vector3(sx, 0.09, 0), 0.05, 0.24, tint.darkened(0.12))
	for sx: float in [-0.3, 0.3]:
		b.box(Vector3(sx, 0.12, 2.05), Vector3(0.06, 0.24, 0.06), P.WHITE)
		b.box(Vector3(sx, 0.4, 0.75), Vector3(0.06, 0.8, 0.06), P.WHITE)
	_end(b)


## A square pit of sand with a bucket and spade. 2.2 x 2.2, 0.3 tall. The edge is solid.
static func sandbox(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for side in 4:
		b.push(0, 0, 0, side * 90.0)
		b.block(Vector3(0, 0.14, 1.02), Vector3(2.2, 0.28, 0.14), P.TIMBER)
		b.box(Vector3(0, 0.3, 0.98), Vector3(2.0, 0.04, 0.26), P.TIMBER_LIGHT)
		b.pop()
	b.box(Vector3(0, 0.08, 0), Vector3(1.95, 0.16, 1.95), P.SAND)
	b.turned([Vector2(0.42, 0), Vector2(0.3, 0.12), Vector2(0.12, 0.2), Vector2(0, 0.22)], 12, [P.SAND.lightened(0.08)], Vector3(-0.35, 0.15, -0.3))
	b.turned([Vector2(0.09, 0), Vector2(0.125, 0.2), Vector2(0.135, 0.2), Vector2(0.135, 0.22), Vector2(0.11, 0.22), Vector2(0.08, 0.03), Vector2(0, 0.03)], 12, [P.RED], Vector3(0.4, 0.15, 0.25))
	b.bar(Vector3(0.05, 0.18, 0.5), Vector3(0.3, 0.2, 0.62), 0.03, 0.02, P.MUSTARD)
	b.box(Vector3(-0.02, 0.18, 0.46), Vector3(0.14, 0.02, 0.1), P.MUSTARD, Basis(Vector3.UP, -0.45))
	_end(b)


## A trampoline whose mat has torn away. 3.0 across, 0.85 tall. The frame is solid.
static func trampoline(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	_hoop(b, Vector3(0, 0.82, 0), 1.5, 0.045, P.STEEL, Basis.IDENTITY, 20)
	for k in 10:
		var from := TAU * k / 10.0
		var way := Vector3(cos(from), 0, sin(from))
		var next := Vector3(cos(from + TAU / 10.0), 0, sin(from + TAU / 10.0))
		if k != 3:  # A pad has gone missing.
			b.face([way * 1.56 + Vector3.UP * 0.88, next * 1.56 + Vector3.UP * 0.88, next * 1.26 + Vector3.UP * 0.86, way * 1.26 + Vector3.UP * 0.86], Vector3.ZERO, P.NAVY)
			b.face([way * 1.56 + Vector3.UP * 0.88, next * 1.56 + Vector3.UP * 0.88, next * 1.58 + Vector3.UP * 0.76, way * 1.58 + Vector3.UP * 0.76], Vector3.ZERO, P.NAVY)
		if k % 2 == 0:
			_rod(b, [way * 1.5 + Vector3.UP * 0.8, way * 1.5 + Vector3.UP * 0.05, next * 1.5 + Vector3.UP * 0.05, next * 1.5 + Vector3.UP * 0.8], 0.035, P.STEEL)
		b.solid_box((way + next) * 0.75 + Vector3.UP * 0.44, Vector3(0.96, 0.88, 0.12), Basis(Vector3.UP, PI * 0.5 - from - PI / 10.0))
	# Half the mat still hangs by its springs, and the rest has dropped to the grass.
	for k in 5:
		var from := TAU * k / 10.0 + 0.3
		var way := Vector3(cos(from), 0, sin(from))
		var next := Vector3(cos(from + TAU / 10.0), 0, sin(from + TAU / 10.0))
		var spots: Array[Vector3] = [way * 1.28 + Vector3.UP * 0.82, next * 1.28 + Vector3.UP * 0.82, Vector3(-0.15 + next.x * 0.25, 0.3, next.z * 0.3), Vector3(-0.15 + way.x * 0.25, 0.3, way.z * 0.3)]
		b.face(spots, Vector3(0, -9, 0), P.CHARCOAL)
		b.face(spots, Vector3(0, 9, 0), P.CHARCOAL)
		b.pipe(way * 1.47 + Vector3.UP * 0.82, way * 1.28 + Vector3.UP * 0.82, 0.02, P.STEEL_DARK, 5)
	b.turned([Vector2(0.62, 0), Vector2(0.4, 0.09), Vector2(0.15, 0.3), Vector2(0, 0.31)], 9, [P.CHARCOAL], Vector3(-0.15, 0.0, 0))
	_end(b)


## A blow-up pool with a duck in it. 2.2 across, 0.45 tall. Solid as a low box.
static func paddling_pool(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for k in 3:
		_hoop(b, Vector3(0, 0.09 + k * 0.145, 0), 1.0, 0.1, [P.SKY, P.WHITE, P.MUSTARD][k], Basis.IDENTITY, 20, 0.085)
	b.turned([Vector2(1.0, 0), Vector2(0, 0)], 20, [Color("6fc4e8")], Vector3(0, 0.3, 0))
	b.turned([Vector2(0.05, 0), Vector2(0.11, 0.04), Vector2(0.1, 0.1), Vector2(0, 0.13)], 10, [P.MUSTARD.lightened(0.1)], Vector3(0.35, 0.28, 0.2))
	b.turned([Vector2(0.02, 0), Vector2(0.06, 0.04), Vector2(0.05, 0.1), Vector2(0, 0.12)], 10, [P.MUSTARD.lightened(0.1)], Vector3(0.39, 0.39, 0.24))
	b.box(Vector3(0.44, 0.43, 0.28), Vector3(0.05, 0.015, 0.05), P.ORANGE, Basis(Vector3.UP, 0.8))
	b.solid_box(Vector3(0, 0.22, 0), Vector3(1.9, 0.44, 1.9))
	_end(b)


## A child's bicycle dropped on its side. 1.2 x 0.8, 0.35 tall. Not solid.
static func kids_bike(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	b.at = b.at * Transform3D(Basis(Vector3.RIGHT, 1.36), Vector3(0, 0.13, 0.35))
	bicycle_frame(b, 0.6, tint)
	_end(b)


## A bicycle along x standing on its wheels. The caller places it. About 1.7 long at size 1.
static func bicycle_frame(b: PoiBuilder, size: float, tint: Color) -> void:
	var r := 0.33 * size
	var back := Vector3(-0.52 * size, r, 0)
	var front := Vector3(0.52 * size, r, 0)
	var facing := Basis(Vector3.RIGHT, PI * 0.5)
	for hub: Vector3 in [back, front]:
		_hoop(b, hub, r - 0.022, 0.022, P.RUBBER, facing, 18)
		_hoop(b, hub, r - 0.05, 0.01, P.STEEL, facing, 18)
		b.pipe(hub + Vector3(0, 0, -0.05), hub + Vector3(0, 0, 0.05), 0.025, P.STEEL_DARK)
		for k in 8:
			var way := Vector3(cos(TAU * k / 8.0), sin(TAU * k / 8.0), 0)
			b.bar(hub, hub + way * (r - 0.05), 0.006, 0.006, P.STEEL)
	var crank := Vector3(-0.08, 0.28, 0) * size
	var seat := Vector3(-0.2, 0.78, 0) * size
	var head := Vector3(0.36, 0.8, 0) * size
	for pair: Array in [[crank, seat], [seat * 0.96, head * 0.97], [crank, head * 0.9], [back, crank], [back, seat * 0.9], [front, head]]:
		b.pipe(pair[0], pair[1], 0.02 * maxf(size, 0.7), tint)
	b.pipe(seat, seat + Vector3(-0.03, 0.12, 0) * size, 0.014, P.STEEL)
	b.hull([Vector3(-0.36, 0.89, -0.08) * size, Vector3(-0.08, 0.91, -0.025) * size, Vector3(-0.08, 0.91, 0.025) * size, Vector3(-0.36, 0.89, 0.08) * size,
		Vector3(-0.36, 0.95, -0.07) * size, Vector3(-0.08, 0.94, -0.02) * size, Vector3(-0.08, 0.94, 0.02) * size, Vector3(-0.36, 0.95, 0.07) * size], P.CHARCOAL, false)
	var bars := head + Vector3(0.0, 0.14, 0) * size
	b.pipe(head, bars, 0.016, P.STEEL)
	_rod(b, [bars + Vector3(-0.12, 0.05, -0.27) * size, bars + Vector3(0, 0.03, -0.12) * size, bars + Vector3(0, 0.03, 0.12) * size, bars + Vector3(-0.12, 0.05, 0.27) * size], 0.013, P.STEEL)
	b.turned([Vector2(0, -0.012), Vector2(0.085 * size, -0.012), Vector2(0.085 * size, 0.012), Vector2(0, 0.012)], 12, [P.STEEL_DARK], crank + Vector3(0, 0, 0.05), facing)
	for way: float in [-1.0, 1.0]:
		b.bar(crank + Vector3(0, 0, way * 0.07), crank + Vector3(way * 0.12 * size, way * -0.1 * size, way * 0.07), 0.02, 0.02, P.STEEL)
		b.box(crank + Vector3(way * 0.12 * size, way * -0.1 * size, way * 0.12), Vector3(0.08, 0.02, 0.08), P.RUBBER)


## A hoop on a post, looking at +z. 1.8 x 1.6, 3.9 tall. The post is solid.
static func basketball_hoop(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	b.block(Vector3(0, 0.02, -0.7), Vector3(0.6, 0.24, 0.6), P.CONCRETE)
	b.box(Vector3(0, 1.75, -0.7), Vector3(0.13, 3.5, 0.13), P.STEEL_DARK)
	b.solid_box(Vector3(0, 1.75, -0.7), Vector3(0.18, 3.5, 0.18))
	b.bar(Vector3(0, 2.75, -0.7), Vector3(0, 3.35, -0.03), 0.08, 0.08, P.STEEL_DARK)
	b.bar(Vector3(0, 3.45, -0.7), Vector3(0, 3.45, -0.03), 0.08, 0.08, P.STEEL_DARK)
	b.box(Vector3(0, 3.4, 0), Vector3(1.8, 1.05, 0.05), P.WHITE)
	for up: float in [-0.52, 0.52]:
		b.box(Vector3(0, 3.4 + up, 0.0), Vector3(1.86, 0.06, 0.09), P.RED)
	for side: float in [-0.91, 0.91]:
		b.box(Vector3(side, 3.4, 0.0), Vector3(0.06, 1.05, 0.09), P.RED)
	for up: float in [3.1, 3.52]:
		b.box(Vector3(0, up, 0.035), Vector3(0.6, 0.045, 0.02), P.RED)
	for side: float in [-0.28, 0.28]:
		b.box(Vector3(side, 3.31, 0.035), Vector3(0.045, 0.42, 0.02), P.RED)
	var rim := Vector3(0, 3.05, 0.34)
	b.box(Vector3(0, 3.05, 0.07), Vector3(0.16, 0.1, 0.12), P.ORANGE)
	_hoop(b, rim, 0.23, 0.014, P.ORANGE, Basis.IDENTITY, 16)
	for k in 10:
		var a := TAU * k / 10.0
		for way: float in [-1.0, 1.0]:
			var turn := a + way * 0.5
			b.bar(rim + Vector3(cos(a), 0, sin(a)) * 0.23, rim + Vector3(cos(turn) * 0.14, -0.4, sin(turn) * 0.14), 0.01, 0.01, P.WHITE)
	_end(b)


## A kettle barbecue with its lid hooked on the side. 1.0 x 0.7, 1.0 tall. Solid.
static func barbecue(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	var mid := Vector3(0, 0.62, 0)
	b.turned([Vector2(0.06, 0.0), Vector2(0.2, 0.04), Vector2(0.28, 0.13), Vector2(0.31, 0.26), Vector2(0.325, 0.26), Vector2(0.325, 0.285), Vector2(0.29, 0.285), Vector2(0.26, 0.17), Vector2(0, 0.17)], 18, [tint, tint, tint, P.STEEL, P.STEEL, P.STEEL, P.CHARCOAL, COAL], mid)
	for k in 9:
		var off := -0.24 + k * 0.06
		var reach := sqrt(0.285 * 0.285 - off * off)
		b.pipe(mid + Vector3(off, 0.26, -reach), mid + Vector3(off, 0.26, reach), 0.006, P.STEEL, 5)
	b.pipe(mid + Vector3(-0.28, 0.255, 0), mid + Vector3(0.28, 0.255, 0), 0.007, P.STEEL, 5)
	for k in 3:
		var way := Vector3.BACK.rotated(Vector3.UP, TAU * k / 3.0)
		b.pipe(mid + way * 0.17 + Vector3.UP * 0.05, way * 0.36 + Vector3.UP * (0.08 if k else 0.0), 0.016, P.STEEL)
		if k:
			b.turned([Vector2(0.03, -0.025), Vector2(0.08, -0.025), Vector2(0.08, 0.025), Vector2(0.03, 0.025)], 14, [P.RUBBER], way * 0.36 + Vector3.UP * 0.08, LYING)
	b.turned([Vector2(0, 0), Vector2(0.17, 0), Vector2(0.18, 0.03), Vector2(0, 0.02)], 14, [P.STEEL], Vector3(0, 0.36, 0))
	# The lid hangs down one side, its handle outwards.
	b.turned([Vector2(0.325, 0), Vector2(0.31, 0.08), Vector2(0.25, 0.17), Vector2(0.12, 0.225), Vector2(0, 0.23)], 18, [tint], mid + Vector3(0.36, 0.0, 0), LYING)
	b.turned([Vector2(0.3, 0.02), Vector2(0, 0.02)], 18, [P.CHARCOAL], mid + Vector3(0.345, 0.0, 0), LYING.rotated(Vector3.UP, PI))
	_rod(b, [mid + Vector3(0.58, 0, -0.08), mid + Vector3(0.65, 0, -0.07), mid + Vector3(0.65, 0, 0.07), mid + Vector3(0.58, 0, 0.08)], 0.013, P.TIMBER_DARK)
	b.box(mid + Vector3(-0.42, 0.24, 0), Vector3(0.2, 0.03, 0.44), P.TIMBER_LIGHT)
	b.solid_box(Vector3(0, 0.45, 0), Vector3(0.66, 0.9, 0.66))
	_end(b)


## Washing on a line. `long` x 1.2, 2.0 tall. Only the posts are solid.
static func clothes_line(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, long := 5.0) -> void:
	_begin(b, x, z, yaw, y)
	for side: float in [-0.5, 0.5]:
		b.pipe(Vector3(side * long, -0.3, 0), Vector3(side * long, 2.0, 0), 0.045, P.WHITE, 10)
		b.solid_box(Vector3(side * long, 1.0, 0), Vector3(0.14, 2.0, 0.14))
		b.box(Vector3(side * long, 1.95, 0), Vector3(0.07, 0.07, 1.2), P.WHITE)
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(side * long, 1.65, 0), Vector3(side * long, 1.93, way * 0.35), 0.03, 0.03, P.WHITE)
	var sag := func(part: float) -> float: return 1.95 - 0.1 * (1.0 - pow(part * 2.0 - 1.0, 2.0))
	for way: float in [-0.5, 0.5]:
		for k in 6:
			b.bar(Vector3((k / 6.0 - 0.5) * long, sag.call(k / 6.0), way), Vector3(((k + 1) / 6.0 - 0.5) * long, sag.call((k + 1) / 6.0), way), 0.012, 0.012, ROPE)
	var cloth := b.clad(Surface.Kind.CANVAS)
	var at := -long * 0.5 + 0.55
	for piece: Array in [[1.3, 1.35, P.WHITE], [0.62, 0.72, P.SKY], [0.62, 0.72, P.RED], [1.1, 1.2, P.CREAM]]:
		var wide: float = piece[0]
		if at + wide > long * 0.5 - 0.2:
			break
		var high: float = sag.call((at + wide * 0.5) / long + 0.5) - 0.02
		if wide > 1.0:
			_hung(b, at, high, wide, piece[1], piece[2])
		else:
			_shirt(b, at + wide * 0.5, high, piece[2])
		at += wide + 0.18
	b.clad(cloth)
	_end(b)


## A sheet in folds.
static func _hung(b: PoiBuilder, from: float, high: float, wide: float, tall: float, tint: Color) -> void:
	var folds := roundi(wide / 0.16)
	for k in folds:
		var a := Vector3(from + wide * k / folds, 0, 0.5 + 0.03 * sin(k * 2.1))
		var c := Vector3(from + wide * (k + 1) / folds, 0, 0.5 + 0.03 * sin((k + 1) * 2.1))
		var low := high - tall
		var spots: Array[Vector3] = [Vector3(a.x, low, a.z + (a.z - 0.5) * 2.0), Vector3(c.x, low, c.z + (c.z - 0.5) * 2.0), Vector3(c.x, high, 0.5), Vector3(a.x, high, 0.5)]
		b.face(spots, Vector3(0, 0, -99), tint)
		b.face(spots, Vector3(0, 0, 99), tint)
	for k in 2:
		b.box(Vector3(from + 0.1 + k * (wide - 0.2), high + 0.02, 0.5), Vector3(0.025, 0.1, 0.03), P.TIMBER_LIGHT)


static func _shirt(b: PoiBuilder, mid: float, high: float, tint: Color) -> void:
	b.prism([Vector2(mid - 0.2, high - 0.68), Vector2(mid + 0.2, high - 0.68), Vector2(mid + 0.21, high), Vector2(mid - 0.21, high)], 0.485, 0.515, tint, false)
	for way: float in [-1.0, 1.0]:
		var sleeve: Array[Vector2] = [Vector2(mid + way * 0.19, high - 0.2), Vector2(mid + way * 0.33, high - 0.3), Vector2(mid + way * 0.41, high - 0.18), Vector2(mid + way * 0.2, high)]
		b.prism(sleeve, 0.487, 0.513, tint.darkened(0.08), false)
		b.box(Vector3(mid + way * 0.16, high + 0.02, 0.5), Vector3(0.025, 0.1, 0.05), P.TIMBER_LIGHT)
	b.box(Vector3(mid, high - 0.01, 0.5), Vector3(0.16, 0.04, 0.035), tint.darkened(0.25))


## A shed to walk into, its door standing open. 2.8 x 2.4, 2.9 tall, door to +z. Solid walls.
static func garden_shed(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.SAGE, roof := P.SLATE) -> void:
	_begin(b, x, z, yaw, y)
	b.use(Tier.SHELL)
	b.box(Vector3(0, -0.3, 0), Vector3(2.8, 0.66, 2.4), P.CONCRETE)
	b.solid_box(Vector3(0, -0.3, 0), Vector3(2.8, 0.66, 2.4))
	PoiParts.walls(b, 2.8, 2.4, 2.1, tint, [PoiParts.gap(0.0, 1.1, 2.0)], [], [PoiParts.gap(0.0, 0.7, 0.6, 1.05)], [], P.WHITE, Surface.Kind.SIDING)
	b.push(0, 2.1, 0)
	PoiParts.gable(b, 2.8, 2.4, 0.8, roof, tint, P.WHITE, 0.25, true, Surface.Kind.SIDING)
	b.pop()
	b.use(Tier.DETAIL)
	# The window has lost its glass, but not its frame.
	for up: float in [1.01, 1.69]:
		b.box(Vector3(1.42, up, 0), Vector3(0.1, 0.08, 0.86), P.WHITE)
	for way: float in [-0.39, 0.39]:
		b.box(Vector3(1.42, 1.35, way), Vector3(0.1, 0.6, 0.08), P.WHITE)
	b.box(Vector3(1.4, 1.35, 0), Vector3(0.04, 0.6, 0.035), P.WHITE)
	# The door, swung right back against the wall.
	b.push(0.6, 0.05, 1.24, -8)
	b.box(Vector3(0.52, 1.0, 0), Vector3(1.02, 1.95, 0.05), tint.lightened(0.1))
	for up: float in [0.25, 1.75]:
		b.box(Vector3(0.52, up, 0.035), Vector3(0.98, 0.12, 0.03), P.WHITE)
	b.bar(Vector3(0.1, 0.32, 0.035), Vector3(0.94, 1.68, 0.035), 0.03, 0.12, P.WHITE)
	b.pop()
	# A bench along the back, and tools on the wall.
	b.block(Vector3(0, 0.82, -0.72), Vector3(2.1, 0.06, 0.5), P.TIMBER_LIGHT)
	for side: float in [-0.95, 0.95]:
		b.box(Vector3(side, 0.42, -0.6), Vector3(0.07, 0.8, 0.07), P.TIMBER_DARK)
	b.turned([Vector2(0.09, 0), Vector2(0.13, 0.2), Vector2(0.15, 0.2), Vector2(0.15, 0.23), Vector2(0.11, 0.23), Vector2(0.1, 0.15), Vector2(0, 0.15)], 12, [P.BRICK, P.BRICK, P.BRICK, P.BRICK, P.BRICK, P.SOIL], Vector3(-0.7, 0.85, -0.7))
	b.turned([Vector2(0.1, 0), Vector2(0.1, 0.18), Vector2(0.06, 0.2), Vector2(0, 0.2)], 12, [P.SKY], Vector3(-0.35, 0.85, -0.75))
	for tool: Array in [[0.15, P.RED], [0.45, P.MUSTARD], [0.75, P.GREEN]]:
		var tx: float = tool[0]
		b.pipe(Vector3(tx, 1.05, -0.86), Vector3(tx, 1.95, -0.86), 0.016, P.TIMBER_LIGHT, 6)
		b.prism([Vector2(tx, 0.88), Vector2(tx + 0.09, 0.96), Vector2(tx + 0.09, 1.12), Vector2(tx - 0.09, 1.12), Vector2(tx - 0.09, 0.96)], -0.875, -0.85, P.STEEL_DARK, false)
		b.box(Vector3(tx, 1.96, -0.86), Vector3(0.13, 0.035, 0.035), tool[1])
	_end(b)


## Two posts and a low gate standing open. 1.5 x 1.2, 1.2 tall. For the run of fence itself use the
## breakable &"picket" one. Solid posts and gate.
static func garden_gate(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.WHITE) -> void:
	_begin(b, x, z, yaw, y)
	for side: float in [-0.65, 0.65]:
		b.block(Vector3(side, 0.45, 0), Vector3(0.14, 1.4, 0.14), tint)
		b.hull(PoiBuilder.corners_of(Rect2(side - 0.1, -0.1, 0.2, 0.2), 1.15, Rect2(side - 0.02, -0.02, 0.04, 0.04), 1.28), tint, false)
	b.push(-0.56, 0, 0.02, -100)
	for k in 6:
		var tall := 0.8 + 0.12 * sin((k + 0.5) / 6.0 * PI)
		b.prism([Vector2(0.05 + k * 0.18, 0.1), Vector2(0.17 + k * 0.18, 0.1), Vector2(0.17 + k * 0.18, tall), Vector2(0.11 + k * 0.18, tall + 0.08), Vector2(0.05 + k * 0.18, tall)], 0.0, 0.03, tint, false)
	for up: float in [0.25, 0.7]:
		b.box(Vector3(0.55, up, -0.025), Vector3(1.08, 0.08, 0.04), tint)
	b.bar(Vector3(0.05, 0.27, -0.025), Vector3(1.05, 0.68, -0.025), 0.035, 0.07, tint)
	b.solid_box(Vector3(0.55, 0.5, 0), Vector3(1.1, 0.8, 0.08))
	b.pop()
	_end(b)


## A bin on wheels, tipped open and empty. 0.6 x 0.8, 1.1 tall. Solid.
static func wheelie_bin(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.GREEN) -> void:
	_begin(b, x, z, yaw, y)
	var deep := tint.darkened(0.55)
	b.hull(PoiBuilder.corners_of(Rect2(-0.22, -0.24, 0.44, 0.46), 0.06, Rect2(-0.28, -0.32, 0.56, 0.62), 0.98), tint, false, deep)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.28, 0.98, -0.01), Vector3(0.05, 0.07, 0.68), tint.darkened(0.1))
		b.box(Vector3(0, 0.98, way * 0.31 - 0.01), Vector3(0.6, 0.07, 0.05), tint.darkened(0.1))
		_wheel(b, Vector3(way * 0.25, 0.1, -0.26), 0.1, 0.06, P.STEEL_DARK)
		b.box(Vector3(way * 0.12, 0.52, 0.283), Vector3(0.04, 0.62, 0.03), tint.darkened(0.12))
	b.pipe(Vector3(-0.24, 0.98, -0.4), Vector3(0.24, 0.98, -0.4), 0.018, tint.darkened(0.25))
	for side: float in [-0.2, 0.2]:
		b.box(Vector3(side, 0.98, -0.36), Vector3(0.04, 0.05, 0.1), tint.darkened(0.25))
	# The lid has fallen back and hangs behind.
	b.push(0, 1.0, -0.43)
	b.hull([Vector3(-0.3, 0, 0), Vector3(0.3, 0, 0), Vector3(0.3, 0, 0.03), Vector3(-0.3, 0, 0.03), Vector3(-0.28, -0.68, -0.13), Vector3(0.28, -0.68, -0.13), Vector3(0.28, -0.68, -0.07), Vector3(-0.28, -0.68, -0.07)], tint.darkened(0.18), false)
	b.pop()
	b.solid_box(Vector3(0, 0.5, -0.05), Vector3(0.56, 1.0, 0.72))
	_end(b)


## A lawn mower. 0.6 x 1.5, 1.0 tall. Solid.
static func lawn_mower(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	b.hull(PoiBuilder.corners_of(Rect2(-0.26, -0.3, 0.52, 0.7), 0.09, Rect2(-0.2, -0.22, 0.4, 0.54), 0.25), tint, false)
	b.turned([Vector2(0.15, 0), Vector2(0.15, 0.1), Vector2(0.12, 0.15), Vector2(0.05, 0.17), Vector2(0, 0.17)], 14, [P.CHARCOAL, P.STEEL_DARK], Vector3(0, 0.25, 0.08))
	b.box(Vector3(0.14, 0.34, 0.02), Vector3(0.1, 0.12, 0.16), P.STEEL)
	for way: float in [-1.0, 1.0]:
		_wheel(b, Vector3(way * 0.29, 0.1, 0.3), 0.1, 0.05, P.WHITE)
		_wheel(b, Vector3(way * 0.29, 0.13, -0.24), 0.13, 0.05, P.WHITE)
		b.pipe(Vector3(way * 0.2, 0.2, -0.26), Vector3(way * 0.2, 0.98, -0.98), 0.014, P.STEEL)
	b.pipe(Vector3(-0.21, 0.98, -0.98), Vector3(0.21, 0.98, -0.98), 0.02, P.CHARCOAL)
	b.solid_box(Vector3(0, 0.22, 0.03), Vector3(0.6, 0.44, 0.76))
	_end(b)


## A barrow with soil in it. 0.7 x 1.6, 0.7 tall. Solid.
static func wheelbarrow(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.GREEN, load_tint := P.SOIL) -> void:
	_begin(b, x, z, yaw, y)
	_wheel(b, Vector3(0, 0.19, 0.62), 0.19, 0.09, tint)
	b.hull(PoiBuilder.corners_of(Rect2(-0.2, -0.28, 0.4, 0.6), 0.32, Rect2(-0.34, -0.42, 0.68, 0.98), 0.62), tint, false, load_tint)
	b.turned([Vector2(0.3, 0), Vector2(0.2, 0.1), Vector2(0.06, 0.16), Vector2(0, 0.17)], 10, [load_tint], Vector3(0, 0.6, 0.05))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.34, 0.63, 0.07), Vector3(0.03, 0.04, 1.0), tint.darkened(0.15))
		b.bar(Vector3(way * 0.08, 0.2, 0.66), Vector3(way * 0.27, 0.55, -0.86), 0.045, 0.045, P.TIMBER_LIGHT)
		b.bar(Vector3(way * 0.22, 0.36, -0.22), Vector3(way * 0.25, 0.0, -0.32), 0.04, 0.04, P.STEEL_DARK)
		b.pipe(Vector3(way * 0.264, 0.54, -0.8), Vector3(way * 0.28, 0.57, -0.95), 0.028, P.RUBBER)
	b.solid_box(Vector3(0, 0.34, 0.05), Vector3(0.62, 0.68, 1.1))
	_end(b)


## A kennel, with a bowl. 1.0 x 1.4, 1.0 tall, open to +z. Solid.
static func dog_house(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED, roof := P.SLATE) -> void:
	_begin(b, x, z, yaw, y)
	var plain := b.clad(Surface.Kind.SIDING)
	for side: float in [-0.42, 0.42]:
		b.box(Vector3(side, 0.32, -0.1), Vector3(0.05, 0.64, 1.0), tint)
		b.box(Vector3(side * 0.76, 0.3, 0.38), Vector3(0.2, 0.6, 0.05), tint)
	b.box(Vector3(0, 0.32, -0.58), Vector3(0.84, 0.64, 0.05), tint)
	b.clad(plain)
	b.box(Vector3(0, 0.03, -0.1), Vector3(0.84, 0.06, 1.0), P.TIMBER_DARK)
	b.box(Vector3(0, 0.6, 0.38), Vector3(0.86, 0.1, 0.06), P.WHITE)
	for end: float in [0.36, -0.6]:
		b.prism([Vector2(-0.44, 0.64), Vector2(0.44, 0.64), Vector2(0, 0.96)], end, end + 0.05, tint, false)
	plain = b.clad(Surface.Kind.SHINGLE)
	for way: float in [-1.0, 1.0]:
		b.hull([Vector3(0, 0.96, -0.72), Vector3(way * 0.56, 0.55, -0.72), Vector3(way * 0.56, 0.55, 0.54), Vector3(0, 0.96, 0.54),
			Vector3(0, 1.02, -0.72), Vector3(way * 0.56, 0.61, -0.72), Vector3(way * 0.56, 0.61, 0.54), Vector3(0, 1.02, 0.54)], roof, false)
	b.clad(plain)
	b.turned([Vector2(0.14, 0), Vector2(0.11, 0.09), Vector2(0.09, 0.09), Vector2(0.08, 0.03), Vector2(0, 0.03)], 12, [P.SKY], Vector3(0.55, 0, 0.75))
	b.solid_box(Vector3(0, 0.45, -0.1), Vector3(0.9, 0.9, 1.05))
	_end(b)


## A stone bath for birds. 0.7 across, 0.9 tall. Solid.
static func bird_bath(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	b.turned([Vector2(0.24, 0), Vector2(0.24, 0.07), Vector2(0.15, 0.13), Vector2(0.09, 0.24), Vector2(0.075, 0.5), Vector2(0.1, 0.68), Vector2(0.18, 0.73), Vector2(0.34, 0.8), Vector2(0.37, 0.87), Vector2(0.33, 0.88), Vector2(0.27, 0.83), Vector2(0, 0.83)], 16,
		[P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.STONE_LIGHT, P.SKY])
	b.solid_box(Vector3(0, 0.44, 0), Vector3(0.4, 0.88, 0.4))
	_end(b)


## A folding garden chair. 0.65 x 0.75, 0.95 tall. Solid.
static func lawn_chair(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.SKY) -> void:
	_begin(b, x, z, yaw, y)
	for way: float in [-0.28, 0.28]:
		_rod(b, [Vector3(way, 0.0, 0.3), Vector3(way, 0.6, -0.25), Vector3(way, 0.95, -0.42)], 0.014, P.STEEL)
		_rod(b, [Vector3(way, 0.0, -0.38), Vector3(way, 0.62, 0.22), Vector3(way, 0.62, -0.26)], 0.014, P.STEEL)
		b.box(Vector3(way, 0.64, -0.01), Vector3(0.06, 0.025, 0.42), P.WHITE)
	for k in 5:
		b.box(Vector3(-0.2 + k * 0.1, 0.4, 0.0), Vector3(0.075, 0.012, 0.46), tint if k % 2 else P.WHITE)
		b.bar(Vector3(-0.2 + k * 0.1, 0.4, -0.22), Vector3(-0.2 + k * 0.1, 0.93, -0.43), 0.075, 0.012, tint if k % 2 else P.WHITE)
	b.pipe(Vector3(-0.28, 0.4, 0.22), Vector3(0.28, 0.4, 0.22), 0.014, P.STEEL)
	b.pipe(Vector3(-0.28, 0.95, -0.42), Vector3(0.28, 0.95, -0.42), 0.014, P.STEEL)
	b.solid_box(Vector3(0, 0.3, -0.05), Vector3(0.6, 0.6, 0.55))
	_end(b)


# Streets

## A fire hydrant. 0.5 x 0.45, 0.85 tall. Solid.
static func hydrant(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	b.turned([Vector2(0.2, 0), Vector2(0.2, 0.05), Vector2(0.14, 0.07), Vector2(0.125, 0.5), Vector2(0.17, 0.52), Vector2(0.17, 0.58), Vector2(0.145, 0.6), Vector2(0.125, 0.7), Vector2(0.07, 0.77), Vector2(0.04, 0.78), Vector2(0.04, 0.84), Vector2(0, 0.85)], 14,
		[tint.darkened(0.2), tint.darkened(0.2), tint, tint, P.WHITE, tint])
	for k in 6:
		var a := TAU * k / 6.0
		b.turned([Vector2(0.018, 0), Vector2(0.018, 0.03), Vector2(0, 0.03)], 6, [P.STEEL_DARK], Vector3(cos(a) * 0.17, 0.05, sin(a) * 0.17))
	for way: float in [-1.0, 1.0]:
		var turn := LYING if way > 0.0 else LYING.rotated(Vector3.UP, PI)
		b.turned([Vector2(0.055, 0.08), Vector2(0.055, 0.19), Vector2(0.07, 0.19), Vector2(0.07, 0.24), Vector2(0.03, 0.25), Vector2(0.03, 0.28), Vector2(0, 0.28)], 10, [tint, tint, P.WHITE], Vector3(0, 0.42, 0), turn)
	b.turned([Vector2(0.075, 0.08), Vector2(0.075, 0.17), Vector2(0.09, 0.17), Vector2(0.09, 0.22), Vector2(0.03, 0.23), Vector2(0.03, 0.26), Vector2(0, 0.26)], 10, [tint, tint, P.WHITE], Vector3(0, 0.36, 0), Basis(Vector3.RIGHT, PI * 0.5))
	b.solid_box(Vector3(0, 0.42, 0), Vector3(0.36, 0.84, 0.36))
	_end(b)


## A parking meter. 0.3 x 0.3, 1.4 tall. Solid.
static func parking_meter(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	b.turned([Vector2(0.09, 0), Vector2(0.07, 0.04), Vector2(0.035, 0.06), Vector2(0.03, 1.02), Vector2(0.06, 1.05), Vector2(0.06, 1.09)], 10, [P.STEEL_DARK])
	b.box(Vector3(0, 1.18, 0), Vector3(0.19, 0.2, 0.13), P.CHARCOAL)
	b.turned([Vector2(0.095, -0.065), Vector2(0.095, 0.065), Vector2(0, 0.065)], 14, [P.CHARCOAL], Vector3(0, 1.28, 0), Basis(Vector3.RIGHT, PI * 0.5))
	b.turned([Vector2(0.095, 0), Vector2(0, 0)], 14, [P.CHARCOAL], Vector3(0, 1.28, -0.065), Basis(Vector3.RIGHT, -PI * 0.5))
	b.turned([Vector2(0.07, 0), Vector2(0.07, 0.012), Vector2(0, 0.012)], 14, [P.STEEL, P.PANE_LIGHT], Vector3(0, 1.29, 0.063), Basis(Vector3.RIGHT, PI * 0.5))
	b.box(Vector3(0, 1.3, 0.08), Vector3(0.09, 0.03, 0.006), P.RED)
	b.box(Vector3(0.04, 1.16, 0.07), Vector3(0.05, 0.015, 0.02), P.STEEL)
	b.turned([Vector2(0.02, 0), Vector2(0.02, 0.025), Vector2(0, 0.025)], 8, [P.STEEL], Vector3(-0.04, 1.15, 0.065), Basis(Vector3.RIGHT, PI * 0.5))
	b.solid_box(Vector3(0, 0.7, 0), Vector3(0.16, 1.4, 0.16))
	_end(b)


## Two newspaper boxes with their doors hanging down, long since emptied. 1.1 x 0.7, 1.2 tall. Solid.
static func newspaper_boxes(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for box: Array in [[-0.27, P.RED], [0.27, P.SKY]]:
		var mid: float = box[0]
		var tint: Color = box[1]
		b.box(Vector3(mid, 0.03, 0), Vector3(0.4, 0.06, 0.4), P.CHARCOAL)
		b.box(Vector3(mid, 0.25, 0), Vector3(0.1, 0.4, 0.1), P.CHARCOAL)
		b.box(Vector3(mid, 0.6, 0), Vector3(0.48, 0.34, 0.42), tint)
		for side: float in [-0.22, 0.22]:
			b.box(Vector3(mid + side, 0.94, 0), Vector3(0.04, 0.36, 0.42), tint)
		b.box(Vector3(mid, 0.94, -0.19), Vector3(0.42, 0.36, 0.04), tint.darkened(0.3))
		b.hull(PoiBuilder.corners_of(Rect2(mid - 0.25, -0.22, 0.5, 0.45), 1.11, Rect2(mid - 0.22, -0.22, 0.44, 0.34), 1.19), tint, false)
		# The door, open on its hinge, with nothing but an old sheet behind it.
		b.push(mid, 0.77, 0.21)
		b.box(Vector3(0, -0.02, 0.16), Vector3(0.42, 0.025, 0.32), tint.darkened(0.12), Basis(Vector3.RIGHT, 0.25))
		b.pop()
		b.box(Vector3(mid + 0.03, 0.785, -0.02), Vector3(0.26, 0.012, 0.2), P.WHITE, Basis(Vector3.UP, 0.4))
		b.letter("NEWS", Vector3(mid, 0.6, 0.215), 0.11, P.WHITE)
	b.solid_box(Vector3(0, 0.6, 0), Vector3(1.04, 1.2, 0.44))
	_end(b)


## Hoops to lock a bicycle to, with one left behind. 2.4 x 1.8, 0.9 tall. The hoops are solid.
static func bike_rack(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, left_behind := true) -> void:
	_begin(b, x, z, yaw, y)
	for k in 4:
		var side := -0.9 + k * 0.6
		var line: Array[Vector3] = [Vector3(side, 0, -0.36), Vector3(side, 0.6, -0.36)]
		for n in 5:
			var a := PI * (n + 1) / 6.0
			line.append(Vector3(side, 0.6 + sin(a) * 0.24, -0.36 * cos(a)))
		line.append_array([Vector3(side, 0.6, 0.36), Vector3(side, 0, 0.36)])
		_rod(b, line, 0.025, P.STEEL)
		b.solid_box(Vector3(side, 0.42, 0), Vector3(0.06, 0.84, 0.76))
	for way: float in [-0.36, 0.36]:
		b.box(Vector3(0, 0.015, way), Vector3(2.1, 0.03, 0.1), P.STEEL_DARK)
	if left_behind:
		b.push(-0.12, 0, 0.1, 90)
		b.at = b.at * Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3.ZERO)
		bicycle_frame(b, 1.0, P.TEAL)
		b.pop()
	_end(b)


## A small round table and two chairs under a parasol. 2.4 across, 2.5 tall. Solid.
static func cafe_table(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	b.turned([Vector2(0.24, 0), Vector2(0.24, 0.05), Vector2(0.06, 0.1), Vector2(0.035, 0.14), Vector2(0.035, 0.7)], 12, [P.CHARCOAL])
	b.turned([Vector2(0, 0.7), Vector2(0.4, 0.7), Vector2(0.42, 0.72), Vector2(0.4, 0.745), Vector2(0, 0.745)], 18, [P.STEEL_DARK, P.STEEL_DARK, P.STEEL_DARK, P.WHITE])
	b.turned([Vector2(0.03, 0), Vector2(0.04, 0.09), Vector2(0, 0.08)], 10, [P.WHITE, P.SOIL], Vector3(0.2, 0.745, 0.12))
	b.pipe(Vector3(0, 0.7, 0), Vector3(0, 2.42, 0), 0.022, P.WHITE, 8)
	b.solid_box(Vector3(0, 0.37, 0), Vector3(0.7, 0.74, 0.7))
	# Eight panels, their valance hanging straight down.
	var cloth := b.clad(Surface.Kind.CANVAS)
	for k in 8:
		var a := Vector3(cos(TAU * k / 8.0), 0, sin(TAU * k / 8.0)) * 1.15
		var c := Vector3(cos(TAU * (k + 1) / 8.0), 0, sin(TAU * (k + 1) / 8.0)) * 1.15
		var shade := tint if k % 2 else P.WHITE
		var up := Vector3.UP
		for inside: float in [-9.0, 9.0]:
			b.face([a + up * 2.08, c + up * 2.08, up * 2.44], Vector3(0, inside, 0), shade)
		for inside: Vector3 in [Vector3.UP * 2.0, (a + c) * 4.0]:
			b.face([a + up * 2.08, c + up * 2.08, c + up * 1.94, a + up * 1.94], inside, shade)
	b.clad(cloth)
	for k in 4:
		b.pipe(Vector3(0, 2.0, 0), Vector3(cos(TAU * k / 4.0), 0, sin(TAU * k / 4.0)) * 0.7 + Vector3.UP * 2.2, 0.009, P.WHITE, 5)
	b.turned([Vector2(0.03, 0), Vector2(0.045, 0.05), Vector2(0, 0.1)], 10, [tint], Vector3(0, 2.42, 0))
	for way: float in [-1.0, 1.0]:
		cafe_chair(b, way * 0.78, 0.05 * way, -90.0 * way, 0.0, tint)
	_end(b)


## A bent-metal chair. 0.45 x 0.5, 0.85 tall. Solid.
static func cafe_chair(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	b.turned([Vector2(0, 0), Vector2(0.2, 0), Vector2(0.21, 0.015), Vector2(0.2, 0.035), Vector2(0, 0.035)], 14, [tint], Vector3(0, 0.44, 0))
	for sx: float in [-1.0, 1.0]:
		b.pipe(Vector3(sx * 0.14, 0.45, 0.13), Vector3(sx * 0.18, 0, 0.18), 0.012, P.CHARCOAL, 6)
		_rod(b, [Vector3(sx * 0.18, 0, -0.2), Vector3(sx * 0.16, 0.45, -0.15), Vector3(sx * 0.16, 0.76, -0.2), Vector3(sx * 0.08, 0.86, -0.22), Vector3(0, 0.88, -0.225)], 0.012, P.CHARCOAL, 6)
		b.pipe(Vector3(sx * 0.055, 0.47, -0.17), Vector3(sx * 0.055, 0.87, -0.22), 0.009, P.CHARCOAL, 6)
	b.solid_box(Vector3(0, 0.3, -0.02), Vector3(0.4, 0.6, 0.4))
	_end(b)


## A cart under a striped roof, stripped bare. 2.2 x 1.4, 2.5 tall, the counter to +z. Solid.
static func food_cart(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, title := "TACOS", tint := P.MUSTARD) -> void:
	_begin(b, x, z, yaw, y)
	b.block(Vector3(0, 0.68, 0), Vector3(1.8, 0.66, 0.9), tint)
	b.solid_box(Vector3(0, 0.25, 0), Vector3(1.5, 0.6, 0.6))  # Nobody crawls between the wheels.
	b.box(Vector3(0, 0.37, 0), Vector3(1.84, 0.06, 0.94), P.CHARCOAL)
	b.box(Vector3(0, 1.03, 0.04), Vector3(1.96, 0.05, 1.12), P.STEEL)
	# Two sunk trays with nothing in them.
	for tray: float in [-0.45, 0.2]:
		b.box(Vector3(tray, 1.045, -0.1), Vector3(0.52, 0.04, 0.5), P.CHARCOAL)
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(tray, 1.075, -0.1 + way * 0.26), Vector3(0.58, 0.03, 0.03), P.STEEL)
			b.box(Vector3(tray + way * 0.28, 1.075, -0.1), Vector3(0.03, 0.03, 0.5), P.STEEL)
	b.box(Vector3(0, 0.7, 0.46), Vector3(1.5, 0.42, 0.03), P.WHITE)
	b.letter(title, Vector3(0, 0.7, 0.48), 0.26, P.RED)
	for way: float in [-1.0, 1.0]:
		_spoked(b, Vector3(way * 0.96, 0.4, -0.12), 0.4, 10, P.RED, P.CHARCOAL, 0.05)
		b.pipe(Vector3(way * 0.7, 0.36, 0.38), Vector3(way * 0.7, 0.0, 0.38), 0.025, P.STEEL_DARK)
		for sz: float in [-0.4, 0.4]:
			b.pipe(Vector3(way * 0.86, 1.05, sz), Vector3(way * 0.86, 2.1, sz), 0.02, P.STEEL)
		b.pipe(Vector3(way * 0.35, 0.86, -0.45), Vector3(way * 0.35, 0.92, -0.75), 0.018, P.STEEL)
	b.pipe(Vector3(-0.4, 0.92, -0.75), Vector3(0.4, 0.92, -0.75), 0.022, P.TIMBER)
	var cloth := b.clad(Surface.Kind.CANVAS)
	for k in 8:
		var from := -1.1 + k * 0.275
		var shade := P.WHITE if k % 2 else P.RED
		for way: float in [-1.0, 1.0]:
			b.hull([Vector3(from, 2.42, 0), Vector3(from + 0.275, 2.42, 0), Vector3(from + 0.275, 2.1, way * 0.72), Vector3(from, 2.1, way * 0.72),
				Vector3(from, 2.45, 0), Vector3(from + 0.275, 2.45, 0), Vector3(from + 0.275, 2.13, way * 0.74), Vector3(from, 2.13, way * 0.74)], shade, false)
			b.prism([Vector2(from, 2.12), Vector2(from + 0.02, 1.97), Vector2(from + 0.1375, 1.92), Vector2(from + 0.255, 1.97), Vector2(from + 0.275, 2.12)], way * 0.73 - 0.01, way * 0.73 + 0.01, shade, false)
	b.clad(cloth)
	_end(b)


# Farms

## A plough with three shares, as a tractor pulls it. 1.5 x 2.6, 1.1 tall. Solid.
static func plough(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	b.bar(Vector3(-0.5, 0.72, -1.1), Vector3(0.45, 0.72, 1.1), 0.12, 0.14, tint)
	b.box(Vector3(0.38, 0.72, 1.1), Vector3(0.9, 0.12, 0.12), tint)
	for side: float in [-0.02, 0.78]:
		b.bar(Vector3(side, 0.72, 1.1), Vector3(0.38, 1.15, 1.02), 0.07, 0.07, tint)
	for k in 3:
		var foot := Vector3(-0.42 + k * 0.36, 0, -0.95 + k * 0.82)
		b.bar(foot + Vector3(0, 0.72, 0), foot + Vector3(0.0, 0.2, 0.12), 0.08, 0.14, P.STEEL_DARK)
		# The mouldboard curls over as it goes back.
		var last: Array[Vector3] = []
		for n in 4:
			var part := n / 3.0
			var row: Array[Vector3] = [foot + Vector3(0.02 + part * part * 0.3, 0.02 + part * 0.06, 0.32 - part * 0.6), foot + Vector3(0.04 + part * part * 0.46, 0.2 + part * 0.32, 0.2 - part * 0.5)]
			if n:
				for inside: float in [-9.0, 9.0]:
					b.face([last[0], row[0], row[1], last[1]], Vector3(inside, 0.2, 0), P.STEEL)
			last = row
	_wheel(b, Vector3(-0.72, 0.28, -0.4), 0.28, 0.12, tint)
	b.bar(Vector3(-0.7, 0.28, -0.4), Vector3(-0.25, 0.7, -0.5), 0.06, 0.06, P.STEEL_DARK)
	b.solid_box(Vector3(0.05, 0.45, 0), Vector3(1.2, 0.9, 2.3))
	_end(b)


## A steel trough of water. 2.4 x 0.8, 0.6 tall. Solid.
static func water_trough(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for way: float in [-1.0, 1.0]:
		b.hull([Vector3(-1.1, 0.08, way * 0.26), Vector3(1.1, 0.08, way * 0.26), Vector3(1.1, 0.08, way * 0.29), Vector3(-1.1, 0.08, way * 0.29),
			Vector3(-1.1, 0.58, way * 0.34), Vector3(1.1, 0.58, way * 0.34), Vector3(1.1, 0.58, way * 0.38), Vector3(-1.1, 0.58, way * 0.38)], P.STEEL, false)
		b.pipe(Vector3(-1.1, 0.58, way * 0.36), Vector3(1.1, 0.58, way * 0.36), 0.025, P.STEEL)
		b.box(Vector3(way * 1.1, 0.33, 0), Vector3(0.04, 0.5, 0.66), P.STEEL)
		b.box(Vector3(way * 0.75, 0.05, 0), Vector3(0.12, 0.1, 0.7), P.TIMBER_DARK)
		for k in 4:
			b.bar(Vector3(-0.75 + k * 0.5, 0.1, way * 0.3), Vector3(-0.75 + k * 0.5, 0.56, way * 0.375), 0.05, 0.02, P.STEEL_DARK)
	b.box(Vector3(0, 0.1, 0), Vector3(2.16, 0.05, 0.52), P.STEEL_DARK)
	b.box(Vector3(0, 0.46, 0), Vector3(2.16, 0.05, 0.66), Color("5d9db5"))
	b.solid_box(Vector3(0, 0.3, 0), Vector3(2.2, 0.6, 0.76))
	for along: float in [-0.75, 0.0, 0.75]:
		b.tap(Vector3(along, 0.46, 0), 0.36)
	_end(b)


## A wind pump over a tank. 3.2 x 3.2, 9.5 tall. The tower's legs and the tank are solid.
static func wind_pump(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tall := 8.0) -> void:
	_begin(b, x, z, yaw, y)
	b.use(Tier.SHELL)
	var at := func(part: float, sx: float, sz: float) -> Vector3:
		var half := lerpf(1.15, 0.16, part)
		return Vector3(sx * half, tall * part, sz * half)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.bar(at.call(0.0, sx, sz) - Vector3.UP * 0.4, at.call(1.0, sx, sz), 0.08, 0.08, P.STEEL_DARK)
			b.solid_box(Vector3(sx * 1.1, 0.9, sz * 1.1), Vector3(0.16, 1.8, 0.16))
	b.use(Tier.DETAIL)
	for bay in 4:
		var low := bay / 4.0
		var high := (bay + 1) / 4.0
		for side in 4:
			var a: Array = [[-1.0, 1.0], [1.0, 1.0], [1.0, -1.0], [-1.0, -1.0]][side]
			var c: Array = [[1.0, 1.0], [1.0, -1.0], [-1.0, -1.0], [-1.0, 1.0]][side]
			b.bar(at.call(low, a[0], a[1]), at.call(high, c[0], c[1]), 0.03, 0.03, P.STEEL)
			b.bar(at.call(high, a[0], a[1]), at.call(high, c[0], c[1]), 0.05, 0.05, P.STEEL_DARK)
	b.pipe(Vector3(0, 0.2, 0), Vector3(0, tall, 0), 0.03, P.STEEL, 6)
	# The head: a gearbox, a wheel of slanted blades, and a tail to turn it to the wind.
	b.box(Vector3(0, tall + 0.18, 0), Vector3(0.3, 0.36, 0.5), P.STEEL_DARK)
	var hub := Vector3(0, tall + 0.2, 0.42)
	b.use(Tier.SHELL)
	for k in 14:
		var turn := Basis(Vector3.BACK, TAU * k / 14.0)
		b.box(hub + turn * Vector3(0, 0.88, 0), Vector3(0.27, 0.85, 0.02), P.WHITE if k % 7 else P.RED, turn * Basis(Vector3.UP, 0.55))
	b.use(Tier.DETAIL)
	for radius: float in [0.5, 1.15]:
		_hoop(b, hub, radius, 0.016, P.STEEL_DARK, Basis(Vector3.RIGHT, PI * 0.5), 20)
	b.turned([Vector2(0.12, -0.12), Vector2(0.12, 0.05), Vector2(0, 0.14)], 10, [P.RED], hub, Basis(Vector3.RIGHT, PI * 0.5))
	b.bar(Vector3(0, tall + 0.2, -0.2), Vector3(0, tall + 0.2, -1.4), 0.05, 0.05, P.STEEL_DARK)
	b.push(0, tall + 0.2, 0, 90)
	b.prism([Vector2(1.2, -0.18), Vector2(2.1, -0.42), Vector2(2.1, 0.42), Vector2(1.2, 0.18)], -0.015, 0.015, P.RED, false)
	b.pop()
	# The tank it fills.
	b.turned([Vector2(0.75, 0), Vector2(0.75, 0.66), Vector2(0.79, 0.68), Vector2(0.79, 0.74), Vector2(0.71, 0.74), Vector2(0.71, 0.6), Vector2(0, 0.6)], 18, [P.STEEL, P.STEEL, P.STEEL, P.STEEL, P.STEEL_DARK, Color("5d9db5")], Vector3(0, 0, 2.05))
	_rod(b, [Vector3(0, 0.95, 0), Vector3(0, 0.95, 1.55), Vector3(0, 0.78, 1.6)], 0.03, P.STEEL)
	b.solid_box(Vector3(0, 0.37, 2.05), Vector3(1.3, 0.74, 1.3))
	b.tap(Vector3(0, 0.6, 2.05), 0.6)
	_end(b)


## A roadside stand with crates of what grew. 3.0 x 1.9, 2.6 tall, open to +z. The table is solid.
static func market_stand(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, title := "FARM STAND", tint := P.GREEN) -> void:
	_begin(b, x, z, yaw, y)
	b.solid_box(Vector3(0, 0.45, 0.1), Vector3(2.8, 0.9, 1.0))
	_boards(b, Vector3(0, 0.62, -0.15), 2.8, 0.7, 7, OLD_WOOD)
	b.box(Vector3(0, 0.4, 0.55), Vector3(2.8, 0.7, 0.05), OLD_WOOD)
	for side: float in [-1.38, 1.38]:
		b.box(Vector3(side, 1.1, 0.58), Vector3(0.1, 2.2, 0.1), P.TIMBER_DARK)
		b.box(Vector3(side, 1.25, -0.75), Vector3(0.1, 2.5, 0.1), P.TIMBER_DARK)
		b.box(Vector3(side, 0.55, -0.1), Vector3(0.06, 0.08, 1.3), P.TIMBER_DARK)
		b.solid_box(Vector3(side, 1.1, -0.75), Vector3(0.14, 2.2, 0.14))
	var cloth := b.clad(Surface.Kind.CANVAS)
	for k in 9:
		var from := -1.53 + k * 0.34
		b.hull([Vector3(from, 2.5, -0.9), Vector3(from + 0.34, 2.5, -0.9), Vector3(from + 0.34, 2.12, 0.95), Vector3(from, 2.12, 0.95),
			Vector3(from, 2.54, -0.9), Vector3(from + 0.34, 2.54, -0.9), Vector3(from + 0.34, 2.16, 0.97), Vector3(from, 2.16, 0.97)], tint if k % 2 else P.WHITE, false)
		b.prism([Vector2(from, 2.15), Vector2(from + 0.03, 1.98), Vector2(from + 0.17, 1.92), Vector2(from + 0.31, 1.98), Vector2(from + 0.34, 2.15)], 0.95, 0.97, tint if k % 2 else P.WHITE, false)
	b.clad(cloth)
	b.box(Vector3(0, 0.42, 0.6), Vector3(title.length() * 0.2 + 0.3, 0.36, 0.04), P.CREAM)
	b.letter(title, Vector3(0, 0.42, 0.63), 0.2, P.RED)
	for k in 3:
		produce_crate(b, -0.88 + k * 0.88, 0.02, 0.0, 0.72, k)
	_end(b)


## An open tray heaped with apples (0), pumpkins (1) or corn (2). 0.75 x 0.55, 0.4 tall. Not solid.
static func produce_crate(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, what := 0) -> void:
	_begin(b, x, z, yaw, y)
	b.box(Vector3(0, 0.02, 0), Vector3(0.72, 0.03, 0.5), P.TIMBER_DARK)
	for way: float in [-1.0, 1.0]:
		for up: float in [0.08, 0.19]:
			b.box(Vector3(0, up, way * 0.25), Vector3(0.74, 0.085, 0.02), P.TIMBER_LIGHT)
			b.box(Vector3(way * 0.36, up, 0), Vector3(0.02, 0.085, 0.5), P.TIMBER_LIGHT)
	b.box(Vector3(0, 0.13, 0), Vector3(0.7, 0.05, 0.48), P.SOIL)
	match what:
		0:
			for k in 15:
				var mid := Vector3(-0.27 + (k % 5) * 0.135, 0.2 + 0.03 * ((k * 3) % 2), -0.15 + (k / 5) * 0.15)
				b.turned([Vector2(0, -0.05), Vector2(0.05, -0.035), Vector2(0.068, 0.01), Vector2(0.045, 0.055), Vector2(0, 0.045)], 10, [P.RED if k % 3 else P.RED.lerp(P.MUSTARD, 0.45)], mid)
		1:
			for k in 3:
				pumpkin(b, Vector3(-0.22 + k * 0.22, 0.14, 0.03 - 0.08 * (k % 2)), 0.13)
		_:
			for k in 9:
				var mid := Vector3(-0.26 + (k % 5) * 0.13, 0.19 + 0.06 * (k / 5), 0.0)
				b.turned([Vector2(0.015, -0.17), Vector2(0.035, -0.1), Vector2(0.035, 0.08), Vector2(0.01, 0.17)], 8, [P.MUSTARD], mid, Basis(Vector3.RIGHT, PI * 0.5))
				b.turned([Vector2(0.012, 0.18), Vector2(0.042, 0.1), Vector2(0.044, 0.0)], 6, [P.LEAF], mid, Basis(Vector3.RIGHT, -PI * 0.5))
	_end(b)


## A pumpkin sitting on `foot`.
static func pumpkin(b: PoiBuilder, foot: Vector3, radius: float) -> void:
	for k in 8:
		var a := TAU * k / 8.0
		var out := Vector3(cos(a), 0, sin(a)) * radius * 0.42
		b.turned([Vector2(0, 0), Vector2(radius * 0.42, radius * 0.18), Vector2(radius * 0.58, radius * 0.7), Vector2(radius * 0.42, radius * 1.2), Vector2(0, radius * 1.35)], 7, [P.ORANGE if k % 2 else P.ORANGE.darkened(0.08)], foot + out)
	b.bar(foot + Vector3.UP * radius * 1.1, foot + Vector3(radius * 0.15, radius * 1.65, 0), radius * 0.2, radius * 0.2, P.LEAF.darkened(0.3))


## Straw in old clothes. 1.7 x 0.5, 2.2 tall. The pole is solid.
static func scarecrow(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.RED) -> void:
	_begin(b, x, z, yaw, y)
	b.box(Vector3(0, 0.85, -0.06), Vector3(0.07, 2.1, 0.07), P.TIMBER_DARK)
	b.box(Vector3(0, 1.45, -0.05), Vector3(1.6, 0.06, 0.06), P.TIMBER_DARK)
	var cloth := b.clad(Surface.Kind.CANVAS)
	b.hull(PoiBuilder.corners_of(Rect2(-0.23, -0.12, 0.46, 0.26), 0.85, Rect2(-0.2, -0.1, 0.4, 0.2), 1.52), tint, false)
	for way: float in [-1.0, 1.0]:
		b.hull([Vector3(way * 0.18, 1.32, -0.09), Vector3(way * 0.18, 1.32, 0.09), Vector3(way * 0.68, 1.33, 0.07), Vector3(way * 0.68, 1.33, -0.09), Vector3(way * 0.18, 1.53, -0.09), Vector3(way * 0.18, 1.53, 0.09), Vector3(way * 0.68, 1.5, 0.07), Vector3(way * 0.68, 1.5, -0.09)], tint.darkened(0.06), false)
		b.hull(PoiBuilder.corners_of(Rect2(way * 0.12 - 0.08, -0.08, 0.16, 0.17), 0.35, Rect2(way * 0.11 - 0.1, -0.1, 0.2, 0.22), 0.88), P.NAVY, false)
		for k in 5:
			var out := Vector3(way * 0.68, 1.42, 0)
			b.bar(out, out + Vector3(way * 0.16, 0.07 * (k - 2), 0.05 * ((k * 2) % 3 - 1)), 0.018, 0.018, HAY)
			b.bar(Vector3(way * 0.12, 0.38, 0), Vector3(way * 0.12 + 0.05 * (k - 2), 0.2, 0.05 * ((k * 2) % 3 - 1)), 0.018, 0.018, HAY)
	b.clad(cloth)
	b.box(Vector3(0, 0.89, 0.01), Vector3(0.47, 0.05, 0.28), ROPE)
	b.turned([Vector2(0.05, 0), Vector2(0.13, 0.05), Vector2(0.15, 0.16), Vector2(0.12, 0.28), Vector2(0, 0.31)], 12, [ROPE], Vector3(0, 1.52, 0))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 0.055, 1.71, 0.143), Vector3(0.035, 0.035, 0.02), P.CHARCOAL)
	b.box(Vector3(0, 1.61, 0.14), Vector3(0.11, 0.015, 0.02), P.CHARCOAL)
	b.turned([Vector2(0.29, 0), Vector2(0.28, 0.025), Vector2(0.15, 0.04), Vector2(0.12, 0.17), Vector2(0, 0.19)], 14, [HAY.darkened(0.15), HAY.darkened(0.15), P.RED, HAY.darkened(0.15)], Vector3(0, 1.77, 0), Basis(Vector3.BACK, 0.12))
	b.solid_box(Vector3(0, 0.9, 0), Vector3(0.36, 1.8, 0.26))
	_end(b)


## Three painted hives on a stand. 2.2 x 0.7, 1.1 tall. Solid.
static func beehives(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for way: float in [-0.2, 0.2]:
		b.box(Vector3(0, 0.24, way), Vector3(2.2, 0.08, 0.08), P.TIMBER_DARK)
		for side: float in [-0.95, 0.95]:
			b.box(Vector3(side, 0.1, way), Vector3(0.09, 0.22, 0.09), P.TIMBER_DARK)
	for k in 3:
		var tint: Color = [P.WHITE, P.SKY, P.MUSTARD][k]
		var mid := -0.74 + k * 0.74
		var y0 := 0.29
		for n in 2 + (k + 1) % 2:
			b.box(Vector3(mid, y0 + 0.12, 0), Vector3(0.5, 0.235, 0.44), tint.darkened(0.05 * n))
			b.box(Vector3(mid, y0 + 0.15, 0.225), Vector3(0.14, 0.035, 0.02), tint.darkened(0.45))
			y0 += 0.245
		b.box(Vector3(mid, y0 + 0.03, 0), Vector3(0.56, 0.07, 0.5), P.STEEL)
		b.box(Vector3(mid, 0.3, 0.25), Vector3(0.44, 0.02, 0.12), P.TIMBER_LIGHT)
		b.box(Vector3(mid, 0.32, 0.222), Vector3(0.3, 0.025, 0.01), P.CHARCOAL)
	b.solid_box(Vector3(0, 0.55, 0), Vector3(2.1, 1.1, 0.5))
	_end(b)


## A ribbed grain silo with a cone on it. 2r + 0.4 across, `tall` to the eaves. Solid.
static func grain_silo(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, radius := 2.4, tall := 7.0) -> void:
	_begin(b, x, z, yaw, y)
	b.use(Tier.SHELL)
	b.turned([Vector2(radius + 0.2, -0.5), Vector2(radius + 0.2, 0.25), Vector2(0, 0.25)], 22, [P.CONCRETE])
	var line: Array[Vector2] = [Vector2(radius, 0.2)]
	var bands := roundi(tall / 0.42)
	for k in bands:
		var low := 0.25 + (tall - 0.25) * k / bands
		line.append_array([Vector2(radius, low), Vector2(radius + 0.045, low + (tall - 0.25) / bands * 0.5)])
	line.append(Vector2(radius, tall))
	b.turned(line, 22, [P.STEEL])
	b.turned([Vector2(radius + 0.14, tall - 0.06), Vector2(radius + 0.14, tall + 0.04), Vector2(0.45, tall + radius * 0.62), Vector2(0.45, tall + radius * 0.62 + 0.22), Vector2(0.52, tall + radius * 0.62 + 0.24), Vector2(0, tall + radius * 0.62 + 0.42)], 22, [P.STEEL_DARK, P.STEEL, P.STEEL_DARK])
	b.solid_points(_round_points(radius, 0.0, tall + 0.3, 10))
	b.use(Tier.DETAIL)
	for k in 11:
		var a := TAU * k / 11.0
		var way := Vector3(cos(a), 0, sin(a))
		b.bar(way * (radius + 0.05) + Vector3.UP * 0.25, way * (radius + 0.05) + Vector3.UP * tall, 0.07, 0.05, P.STEEL_DARK)
		b.bar(way * (radius + 0.12) + Vector3.UP * (tall + 0.07), way * 0.47 + Vector3.UP * (tall + radius * 0.62 + 0.03), 0.05, 0.05, P.STEEL_DARK)
	# A spout low on the front, chained shut.
	b.bar(Vector3(0, 1.75, radius), Vector3(0, 1.35, radius + 0.55), 0.3, 0.26, P.STEEL_DARK)
	b.box(Vector3(0, 1.28, radius + 0.62), Vector3(0.36, 0.05, 0.34), P.RED)
	_end(b)


static func _round_points(radius: float, low: float, high: float, sides: int) -> PackedVector3Array:
	var points := PackedVector3Array()
	for k in sides:
		var a := TAU * k / sides
		points.append(Vector3(cos(a) * radius, low, sin(a) * radius))
		points.append(Vector3(cos(a) * radius, high, sin(a) * radius))
	return points


## A big round bale lying down. 1.5 x 1.5, 1.6 tall. Solid.
static func round_bale(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	var line: Array[Vector2] = [Vector2(0, -0.72)]
	var tints: Array[Color] = []
	# The winds of straw show at both ends.
	for k in 5:
		line.append_array([Vector2(0.14 + k * 0.145, -0.72 - 0.02 * (k % 2)), Vector2(0.15 + k * 0.145, -0.7)])
		tints.append_array([HAY.darkened(0.06 * (k % 3)), HAY.darkened(0.3)])
	line.append_array([Vector2(0.78, -0.66), Vector2(0.8, -0.55), Vector2(0.8, 0.55), Vector2(0.78, 0.66)])
	tints.append_array([HAY.darkened(0.1), HAY.darkened(0.08), HAY, HAY.darkened(0.08), HAY.darkened(0.1)])
	for k in 5:
		line.append_array([Vector2(0.73 - k * 0.145, 0.7), Vector2(0.72 - k * 0.145, 0.72 + 0.02 * (k % 2))])
		tints.append_array([HAY.darkened(0.3), HAY.darkened(0.06 * (k % 3))])
	line.append(Vector2(0, 0.72))
	b.turned(line, 18, tints, Vector3(0, 0.77, 0), LYING)
	for off: float in [-0.36, -0.12, 0.12, 0.36]:
		b.turned([Vector2(0.806, -0.012), Vector2(0.812, 0), Vector2(0.806, 0.012)], 18, [P.WHITE], Vector3(off, 0.77, 0), LYING)
	for k in 14:
		var way := -1.0 if k % 2 else 1.0
		var a := k * 1.3
		var spot := Vector3(way * 0.7, 0.77 + sin(a) * 0.6, cos(a) * 0.6)
		b.bar(spot, spot + Vector3(way * 0.09, 0.05 * sin(k * 2.0), 0.05 * cos(k * 3.0)), 0.016, 0.016, HAY.lightened(0.15))
	b.solid_box(Vector3(0, 0.71, 0), Vector3(1.44, 1.42, 1.3))
	_end(b)


## Rails for cattle between two places, a post about every 2.5 m. 1.3 tall. Solid.
static func cattle_fence(b: PoiBuilder, from: Vector2, to: Vector2, y := NAN, tint := P.WHITE) -> void:
	var was := b.use(Tier.DETAIL)
	var count := maxi(roundi(from.distance_to(to) / 2.5), 1)
	var last := Vector3.ZERO
	for k in count + 1:
		var flat := from.lerp(to, float(k) / count)
		var foot := Vector3(flat.x, b.ground(flat.x, flat.y) if is_nan(y) else y, flat.y)
		b.box(foot + Vector3.UP * 0.45, Vector3(0.14, 1.75, 0.14), tint, Basis(Vector3.UP, -(to - from).angle()))
		if k:
			for up: float in [0.38, 0.78, 1.18]:
				b.bar(last + Vector3.UP * up, foot + Vector3.UP * (up + 0.01), 0.045, 0.14, tint.darkened(0.04 * ((k + roundi(up * 3.0)) % 3)))
			b.solid_box((last + foot) * 0.5 + Vector3.UP * 0.65, Vector3(0.12, 1.3, last.distance_to(foot)), PoiBuilder.along(foot - last))
		last = foot
	b.use(was)


## A tube-steel field gate standing open. 3.6 between its posts. Posts and gate are solid.
static func cattle_gate(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for side: float in [-1.8, 1.8]:
		b.turned([Vector2(0.12, -0.6), Vector2(0.115, 1.5), Vector2(0.07, 1.56), Vector2(0, 1.57)], 10, [P.TIMBER_DARK], Vector3(side, 0, 0))
		b.solid_box(Vector3(side, 0.75, 0), Vector3(0.24, 1.5, 0.24))
	b.push(-1.66, 0, 0, -78)
	for up: float in [0.25, 0.5, 0.75, 1.0, 1.25]:
		b.pipe(Vector3(0.04, up, 0), Vector3(3.3, up, 0), 0.024, P.STEEL)
	for across: float in [0.04, 1.65, 3.3]:
		b.pipe(Vector3(across, 0.25, 0), Vector3(across, 1.25, 0), 0.026, P.STEEL)
	b.bar(Vector3(0.06, 0.27, 0), Vector3(1.6, 1.23, 0), 0.02, 0.04, P.STEEL)
	b.solid_box(Vector3(1.67, 0.75, 0), Vector3(3.3, 1.05, 0.08))
	b.pop()
	_end(b)


## A flat farm trailer, its drawbar to +z. 2.0 x 4.6, 1.3 tall. Solid, and high enough to stand on.
static func farm_trailer(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.GREEN, loaded := true) -> void:
	_begin(b, x, z, yaw, y)
	b.solid_box(Vector3(0, 0.72, -0.5), Vector3(1.9, 0.24, 3.3))
	_boards(b, Vector3(0, 0.81, -0.5), 1.86, 3.3, 8, OLD_WOOD)
	for side: float in [-0.9, 0.9]:
		b.box(Vector3(side, 0.7, -0.5), Vector3(0.1, 0.2, 3.34), tint)
		b.box(Vector3(side * 0.5, 0.62, -0.5), Vector3(0.09, 0.16, 3.2), P.STEEL_DARK)
		for k in 3:
			b.box(Vector3(side, 1.05, -2.0 + k * 1.5), Vector3(0.05, 0.5, 0.07), P.STEEL_DARK)
		b.box(Vector3(side, 1.18, -0.5), Vector3(0.035, 0.16, 3.2), OLD_WOOD)
		b.solid_box(Vector3(side, 1.05, -0.5), Vector3(0.08, 0.45, 3.3))
		_wheel(b, Vector3(side * 0.98, 0.34, -0.75), 0.34, 0.2, tint)
		b.box(Vector3(side * 0.95, 0.72, -2.17), Vector3(0.14, 0.08, 0.03), P.RED)
	b.box(Vector3(0, 0.34, -0.75), Vector3(1.6, 0.08, 0.08), P.STEEL_DARK)
	for side: float in [-0.4, 0.4]:
		b.bar(Vector3(side, 0.62, 1.1), Vector3(0, 0.55, 2.1), 0.07, 0.09, P.STEEL_DARK)
	b.box(Vector3(0, 0.55, 2.15), Vector3(0.12, 0.1, 0.22), P.STEEL_DARK)
	b.pipe(Vector3(0.0, 0.0, 1.9), Vector3(0.0, 0.62, 1.9), 0.03, P.STEEL)
	b.solid_box(Vector3(0, 0.4, 1.65), Vector3(0.4, 0.6, 1.1))
	if loaded:
		for k in 3:
			b.push(-0.4 + 0.42 * (k % 2) * 2.0, 0.83, -1.55 + k * 0.5, 4.0 * k)
			b.block(Vector3(0, 0.2, 0), Vector3(0.72, 0.4, 0.42), HAY.darkened(0.05 * k))
			for off: float in [-0.18, 0.18]:
				b.box(Vector3(off, 0.2, 0), Vector3(0.02, 0.415, 0.435), P.CHARCOAL)
			b.pop()
	_end(b)


## Three milk churns. 1.2 x 0.6, 0.75 tall. Solid.
static func milk_churns(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for spot: Vector2 in [Vector2(-0.38, 0), Vector2(0.02, -0.1), Vector2(0.4, 0.06)]:
		b.turned([Vector2(0.17, 0), Vector2(0.17, 0.04), Vector2(0.155, 0.05), Vector2(0.155, 0.44), Vector2(0.165, 0.46), Vector2(0.15, 0.5), Vector2(0.09, 0.6), Vector2(0.09, 0.66), Vector2(0.125, 0.67), Vector2(0.125, 0.7), Vector2(0.03, 0.73), Vector2(0, 0.76)], 14, [P.STEEL], Vector3(spot.x, 0, spot.y))
		for way: float in [-1.0, 1.0]:
			_rod(b, [Vector3(spot.x + way * 0.15, 0.48, spot.y), Vector3(spot.x + way * 0.2, 0.55, spot.y), Vector3(spot.x + way * 0.1, 0.6, spot.y)], 0.012, P.STEEL_DARK, 6)
	b.solid_box(Vector3(0, 0.36, 0), Vector3(1.05, 0.72, 0.4))
	_end(b)


## Rows of vegetables in turned soil, along z. `rows` x 0.9 wide by `long`. Not solid.
static func vegetable_rows(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, rows := 4, long := 6.0) -> void:
	_begin(b, x, z, yaw, y)
	for row in rows:
		var mid := (row - (rows - 1) * 0.5) * 0.9
		b.hull(PoiBuilder.corners_of(Rect2(mid - 0.36, -long * 0.5, 0.72, long), -0.12, Rect2(mid - 0.16, -long * 0.5 + 0.1, 0.32, long - 0.2), 0.16), P.SOIL, false)
		var count := floori(long / 0.62)
		for k in count:
			var spot := Vector3(mid, 0.14, (k + 0.5) * long / count - long * 0.5)
			match row % 3:
				0:  # Cabbages.
					for n in 5:
						var a := TAU * n / 5.0 + k
						b.turned([Vector2(0.02, 0), Vector2(0.12, 0.05), Vector2(0.1, 0.12), Vector2(0, 0.14)], 6, [P.LEAF.lightened(0.06 * (n % 3))], spot + Vector3(cos(a), 0, sin(a)) * 0.08)
					b.turned([Vector2(0.09, 0.02), Vector2(0.11, 0.1), Vector2(0.07, 0.18), Vector2(0, 0.2)], 8, [P.LEAF.lightened(0.22)], spot)
				1:  # Pumpkins, on every other plant.
					if k % 2 == 0:
						pumpkin(b, spot + Vector3(0.12, -0.04, 0), 0.17)
					for n in 4:
						var a := TAU * n / 4.0 + k * 0.7
						b.turned([Vector2(0.13, 0), Vector2(0.09, 0.05), Vector2(0, 0.03)], 6, [P.LEAF.darkened(0.12)], spot + Vector3(cos(a) * 0.2, 0.05, sin(a) * 0.2))
				_:  # Corn.
					b.bar(spot, spot + Vector3(0.03, 1.5, 0), 0.035, 0.035, P.LEAF)
					for n in 5:
						var a := n * 2.6 + k
						var way := Vector3(cos(a), 0, sin(a))
						var low := spot + Vector3.UP * (0.3 + n * 0.24)
						b.bar(low, low + way * 0.26 + Vector3.UP * 0.16, 0.07, 0.012, P.LEAF.darkened(0.06 * (n % 2)))
						b.bar(low + way * 0.26 + Vector3.UP * 0.16, low + way * 0.44 + Vector3.UP * 0.02, 0.05, 0.012, P.LEAF)
					b.turned([Vector2(0.02, 0), Vector2(0.045, 0.06), Vector2(0.04, 0.2), Vector2(0, 0.27)], 7, [P.MUSTARD], spot + Vector3(0.05, 0.8, 0.02), Basis(Vector3.BACK, -0.4))
	b.patch(Vector3.ZERO, Vector3(rows * 0.9, 0.7, long), {"greenhouse_greens": 2, "corn": 2, "potato": 2} if rows > 2 else {"greenhouse_greens": 3})
	_end(b)


# Mines

## Rails on sleepers between two places. 1.2 wide. The rails are not solid.
static func mine_track(b: PoiBuilder, from: Vector3, to: Vector3) -> void:
	var was := b.use(Tier.DETAIL)
	var turn := PoiBuilder.along(to - from)
	var long := from.distance_to(to)
	for k in maxi(roundi(long / 0.62), 1):
		b.box(from.lerp(to, (k + 0.5) / maxi(roundi(long / 0.62), 1)) + Vector3.UP * 0.05, Vector3(1.2 + 0.08 * (k % 2), 0.1, 0.2), P.TIMBER_DARK, turn * Basis(Vector3.UP, 0.04 * ((k * 3) % 3 - 1)))
	for side: float in [-0.38, 0.38]:
		var off := turn.x * side
		b.bar(from + off + Vector3.UP * 0.115, to + off + Vector3.UP * 0.115, 0.1, 0.03, P.RUST)
		b.bar(from + off + Vector3.UP * 0.16, to + off + Vector3.UP * 0.16, 0.05, 0.08, P.STEEL_DARK)
	b.use(was)


## A tipping ore cart for mine_track(), running along z. 1.1 x 1.7, 1.3 tall. Solid.
static func ore_cart(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, full := true) -> void:
	_begin(b, x, z, yaw, y)
	for sz: float in [-0.45, 0.45]:
		for side: float in [-0.38, 0.38]:
			# The flange runs on the inner side of the rail.
			var wheel: Array[Vector2] = [Vector2(0, -0.05), Vector2(0.17, -0.05), Vector2(0.17, 0.01), Vector2(0.2, 0.02), Vector2(0.2, 0.05), Vector2(0, 0.05)]
			b.turned(wheel, 14, [P.STEEL_DARK], Vector3(side, 0.37, sz), LYING if side < 0.0 else LYING.rotated(Vector3.UP, PI))
		b.pipe(Vector3(-0.46, 0.37, sz), Vector3(0.46, 0.37, sz), 0.035, P.STEEL_DARK)
	for side: float in [-0.27, 0.27]:
		b.box(Vector3(side, 0.47, 0), Vector3(0.12, 0.12, 1.6), P.TIMBER_DARK)
	# The tub flares, with a rolled rim and riveted straps.
	b.hull(PoiBuilder.corners_of(Rect2(-0.32, -0.58, 0.64, 1.16), 0.55, Rect2(-0.52, -0.74, 1.04, 1.48), 1.18), P.RUST.darkened(0.25), false, COAL)
	for way: float in [-1.0, 1.0]:
		b.pipe(Vector3(-0.53, 1.18, way * 0.75), Vector3(0.53, 1.18, way * 0.75), 0.035, P.STEEL_DARK)
		b.pipe(Vector3(way * 0.53, 1.18, -0.75), Vector3(way * 0.53, 1.18, 0.75), 0.035, P.STEEL_DARK)
		for sz: float in [-0.4, 0.4]:
			b.bar(Vector3(way * 0.33, 0.56, sz), Vector3(way * 0.525, 1.17, sz), 0.08, 0.025, P.STEEL_DARK)
		b.box(Vector3(0, 0.47, way * 0.74), Vector3(0.66, 0.12, 0.1), P.TIMBER_DARK)
		b.box(Vector3(0, 0.47, way * 0.85), Vector3(0.18, 0.12, 0.14), P.STEEL_DARK)
	if full:
		b.turned([Vector2(0.62, 0), Vector2(0.5, 0.12), Vector2(0.25, 0.24), Vector2(0, 0.28)], 9, [ORE], Vector3(0, 1.12, 0))
		for k in 11:
			var a := k * 2.4
			var out := sqrt((k + 0.5) / 11.0)
			b.boulder(Vector3(cos(a) * out * 0.38, 1.36 - out * 0.16, sin(a) * out * 0.58), Vector3(0.13, 0.1, 0.12), P.MUSTARD.darkened(0.15) if k % 4 == 0 else ORE, ORE.lightened(0.2), k * 3, 0)
	b.solid_box(Vector3(0, 0.58, 0), Vector3(1.0, 1.44, 1.5))
	_end(b)


## A heap of ore. `wide` across. Solid enough to climb.
static func ore_pile(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, wide := 3.0, tint := ORE) -> void:
	_begin(b, x, z, yaw, y)
	_heap(b, Vector3(0, -0.1, 0), wide, wide * 0.36, tint, tint.lightened(0.18), 20, roundi(wide * 7.0))
	var points := _round_points(wide * 0.44, -0.1, 0.1, 8)
	points.append_array(_round_points(wide * 0.12, wide * 0.3, wide * 0.31, 8))
	b.solid_points(points)
	_end(b)


## Two props and a cap, to stand across a tunnel along z. `wide` between the props, 3.0 tall. Solid.
static func mine_timbers(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, wide := 3.2, tall := 2.7) -> void:
	_begin(b, x, z, yaw, y)
	b.use(Tier.SHELL)
	for way: float in [-1.0, 1.0]:
		var foot := Vector3(way * (wide * 0.5 + 0.2), -0.2, 0)
		var head := Vector3(way * wide * 0.5, tall, 0)
		b.bar(foot, head, 0.28, 0.28, OLD_WOOD, true)
		b.bar(Vector3(way * (wide * 0.5 - 0.02), tall - 0.7, 0), Vector3(way * (wide * 0.5 - 0.65), tall + 0.02, 0), 0.16, 0.16, P.TIMBER_DARK)
		b.box(Vector3(way * wide * 0.5, tall - 0.12, 0), Vector3(0.36, 0.08, 0.36), P.STEEL_DARK)
	b.block(Vector3(0, tall + 0.15, 0), Vector3(wide + 0.9, 0.32, 0.32), OLD_WOOD)
	_end(b)


## A belt climbing toward +z on trestles, stopped for good. 1.1 x `long`. The bed is solid.
static func conveyor(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, long := 9.0, rise := 3.2) -> void:
	_begin(b, x, z, yaw, y)
	var from := Vector3(0, 0.6, -long * 0.5)
	var to := Vector3(0, 0.6 + rise, long * 0.5)
	b.use(Tier.SHELL)
	b.bar(from, to, 0.72, 0.05, P.RUBBER)
	b.solid_box((from + to) * 0.5, Vector3(0.95, 0.24, from.distance_to(to)), PoiBuilder.along(to - from))
	for side: float in [-0.46, 0.46]:
		b.bar(from + Vector3(side, -0.03, 0), to + Vector3(side, -0.03, 0), 0.07, 0.22, P.MUSTARD)
	b.use(Tier.DETAIL)
	b.bar(from + Vector3(0, -0.2, 0), to + Vector3(0, -0.2, 0), 0.66, 0.03, P.RUBBER)
	for end: Vector3 in [from, to]:
		b.pipe(end + Vector3(-0.44, -0.1, 0), end + Vector3(0.44, -0.1, 0), 0.13, P.STEEL_DARK, 12)
	var stands := maxi(roundi(long / 2.6), 1)
	for k in stands + 1:
		var spot := from.lerp(to, k / float(stands))
		for side: float in [-1.0, 1.0]:
			b.bar(Vector3(side * 0.62, 0, spot.z), Vector3(side * 0.46, spot.y - 0.1, spot.z), 0.07, 0.07, P.STEEL_DARK)
		if spot.y > 1.1:
			PoiParts.cross(b, Vector3(-0.6, 0.2, spot.z), Vector3(-0.48, spot.y - 0.25, spot.z), Vector3(0.6, 0.2, spot.z), Vector3(0.48, spot.y - 0.25, spot.z), 0.04, P.STEEL_DARK)
	for k in 8:
		var spot := from.lerp(to, (k * 0.13 + 0.03))
		b.boulder(spot + Vector3(0.12 * sin(k * 2.0), 0.08, 0), Vector3(0.12, 0.09, 0.11), ORE, ORE.lightened(0.2), k * 4 + 1, 0)
	b.block(from + Vector3(0.68, -0.05, 0.1), Vector3(0.36, 0.36, 0.5), P.TEAL)
	_end(b)


## The tower over a shaft, its wheel at the top. 5.0 x 7.0, `tall` + 1.5. The legs are solid.
static func headframe(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tall := 11.0) -> void:
	_begin(b, x, z, yaw, y)
	b.use(Tier.SKYLINE)
	var leg := func(part: float, sx: float, sz: float) -> Vector3:
		return Vector3(sx * lerpf(2.1, 1.0, part), tall * part, sz * lerpf(1.7, 1.0, part))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.bar(leg.call(0.0, sx, sz) - Vector3.UP * 0.5, leg.call(1.0, sx, sz), 0.3, 0.3, OLD_WOOD, true)
		# The long back legs that take the pull of the rope.
		b.bar(Vector3(sx * 1.5, -0.5, -5.2), Vector3(sx * 0.95, tall, -0.9), 0.3, 0.3, OLD_WOOD, true)
	b.block(Vector3(0, tall + 0.1, -0.1), Vector3(2.8, 0.24, 2.8), OLD_WOOD)
	_spoked(b, Vector3(0, tall + 1.35, -0.2), 1.15, 8, P.RUST, P.STEEL_DARK, 0.14)
	b.use(Tier.SHELL)
	for bay in 3:
		for side in 4:
			var a: Array = [[-1.0, 1.0], [1.0, 1.0], [1.0, -1.0], [-1.0, -1.0]][side]
			var c: Array = [[1.0, 1.0], [1.0, -1.0], [-1.0, -1.0], [-1.0, 1.0]][side]
			if bay or side:  # The front stays open at the foot.
				b.bar(leg.call(bay / 3.0, a[0], a[1]), leg.call((bay + 1) / 3.0, c[0], c[1]), 0.12, 0.16, P.TIMBER_DARK)
			b.bar(leg.call((bay + 1) / 3.0, a[0], a[1]), leg.call((bay + 1) / 3.0, c[0], c[1]), 0.18, 0.22, OLD_WOOD)
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(way * 0.3, tall + 0.2, -0.9), Vector3(way * 0.3, tall + 1.35, -0.2), 0.14, 0.14, P.TIMBER_DARK)
		b.bar(Vector3(way * 0.3, tall + 0.2, 0.5), Vector3(way * 0.3, tall + 1.35, -0.2), 0.14, 0.14, P.TIMBER_DARK)
	b.use(Tier.DETAIL)
	b.pipe(Vector3(-0.4, tall + 1.35, -0.2), Vector3(0.4, tall + 1.35, -0.2), 0.08, P.STEEL_DARK, 10)
	b.bar(Vector3(0, 0.4, 0.93), Vector3(0, tall + 1.35, 0.93), 0.035, 0.035, P.CHARCOAL)
	b.bar(Vector3(0, tall + 2.3, -0.85), Vector3(0, 0.6, -6.4), 0.035, 0.035, P.CHARCOAL)
	# Planks over the shaft, so nobody falls in.
	_boards(b, Vector3(0, 0.12, 0), 2.6, 2.4, 8, P.TIMBER_DARK, 0.09)
	b.solid_box(Vector3(0, 0.02, 0), Vector3(2.6, 0.28, 2.4))
	_end(b)


## Caged bulbs on a sagging wire between two places. Not solid. The bulbs glow but light nothing;
## hang b.lamp() where a tunnel needs one.
static func lamp_string(b: PoiBuilder, from: Vector3, to: Vector3, sag := 0.35) -> void:
	var was := b.use(Tier.DETAIL)
	var count := maxi(roundi(from.distance_to(to) / 1.8), 2)
	var spot := func(part: float) -> Vector3: return from.lerp(to, part) + Vector3.DOWN * sag * (1.0 - pow(part * 2.0 - 1.0, 2.0))
	for k in count * 2:
		b.bar(spot.call(k / (count * 2.0)), spot.call((k + 1) / (count * 2.0)), 0.018, 0.018, P.CHARCOAL)
	for k in count:
		var at: Vector3 = spot.call((k + 0.5) / count)
		b.turned([Vector2(0.045, -0.12), Vector2(0.045, -0.02), Vector2(0.02, 0.01), Vector2(0, 0.01)], 10, [P.CHARCOAL], at)
		var coat := b.skin
		b.skin = Coat.GLOW
		b.turned([Vector2(0, -0.27), Vector2(0.04, -0.25), Vector2(0.055, -0.2), Vector2(0.03, -0.12)], 10, [P.WARM], at)
		b.skin = coat
		for n in 3:
			var a := TAU * n / 3.0
			_rod(b, [at + Vector3(cos(a) * 0.045, -0.1, sin(a) * 0.045), at + Vector3(cos(a) * 0.075, -0.2, sin(a) * 0.075), at + Vector3(0, -0.31, 0)], 0.005, P.STEEL_DARK, 4)
	b.use(was)


# Old towns

## A covered wagon, its canvas torn at the back. 2.2 x 4.4, 2.9 tall, the shaft to +z. Solid.
static func wagon(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, covered := true) -> void:
	_begin(b, x, z, yaw, y)
	b.solid_box(Vector3(0, 0.65, -0.3), Vector3(1.5, 1.4, 3.2))
	_boards(b, Vector3(0, 0.74, -0.3), 1.3, 3.2, 6, OLD_WOOD, 0.06)
	for side: float in [-1.0, 1.0]:
		for up in 2:
			b.bar(Vector3(side * (0.68 + up * 0.05), 0.88 + up * 0.24, -1.9), Vector3(side * (0.68 + up * 0.05), 0.88 + up * 0.24, 1.3), 0.05, 0.22, OLD_WOOD.darkened(0.08 * up))
		for k in 4:
			b.bar(Vector3(side * 0.7, 0.68, -1.7 + k * 0.95), Vector3(side * 0.79, 1.3, -1.7 + k * 0.95), 0.07, 0.05, P.TIMBER_DARK)
		_spoked(b, Vector3(side * 0.96, 0.68, -1.25), 0.68, 12, P.TIMBER_LIGHT)
		_spoked(b, Vector3(side * 0.96, 0.52, 0.85), 0.52, 10, P.TIMBER_LIGHT)
	for end: float in [-1.92, 1.32]:
		b.box(Vector3(0, 1.0, end), Vector3(1.4, 0.48, 0.05), OLD_WOOD)
	b.box(Vector3(0, 0.66, -1.25), Vector3(1.9, 0.1, 0.12), P.TIMBER_DARK)
	b.box(Vector3(0, 0.52, 0.85), Vector3(1.9, 0.1, 0.12), P.TIMBER_DARK)
	b.box(Vector3(0, 0.6, 0.85), Vector3(0.7, 0.16, 0.5), P.TIMBER_DARK)
	b.bar(Vector3(0, 0.55, 1.0), Vector3(0, 0.08, 3.3), 0.09, 0.09, P.TIMBER_DARK)
	b.box(Vector3(0, 1.36, 1.05), Vector3(1.3, 0.05, 0.34), P.TIMBER_LIGHT)
	if covered:
		var arch: Array[Vector2] = []
		for k in 9:
			var a := PI * k / 8.0
			arch.append(Vector2(cos(a) * 0.82, 1.3 + sin(a) * 1.45))
		for k in 4:
			var at := -1.85 + k * 0.85
			for n in 8:
				b.bar(Vector3(arch[n].x * 0.97, arch[n].y * 0.99, at), Vector3(arch[n + 1].x * 0.97, arch[n + 1].y * 0.99, at), 0.04, 0.03, P.TIMBER_DARK)
		var cloth := b.clad(Surface.Kind.CANVAS)
		for bay in 3:
			for n in 8:
				if bay == 0 and n in [1, 2, 5]:  # Torn away.
					continue
				var a := -1.85 + bay * 0.85
				var c := a + 0.85
				var dip := 0.97 if n in [2, 3, 4, 5] else 1.0
				var middle := (a + c) * 0.5
				for half: Array in [[a, middle, 1.0, dip], [middle, c, dip, 1.0]]:
					var spots: Array[Vector3] = [Vector3(arch[n].x, arch[n].y * half[2], half[0]), Vector3(arch[n].x, arch[n].y * half[3], half[1]), Vector3(arch[n + 1].x, arch[n + 1].y * half[3], half[1]), Vector3(arch[n + 1].x, arch[n + 1].y * half[2], half[0])]
					b.face(spots, Vector3(0, 1.4, middle), P.CREAM)
					b.face(spots, Vector3(arch[n].x, arch[n].y - 1.3, 0) * 20.0, P.CREAM.darkened(0.12))
		b.clad(cloth)
	_end(b)


## Rails to tie a horse to. `long` x 0.3, 1.1 tall. Solid.
static func hitching_rail(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, long := 3.0) -> void:
	_begin(b, x, z, yaw, y)
	for side: float in [-0.5, 0.5]:
		b.turned([Vector2(0.1, -0.4), Vector2(0.09, 1.1), Vector2(0.05, 1.15), Vector2(0, 1.16)], 9, [OLD_WOOD], Vector3(side * (long - 0.4), 0, 0))
	b.turned([Vector2(0.05, -long * 0.5), Vector2(0.075, -long * 0.3), Vector2(0.07, long * 0.3), Vector2(0.055, long * 0.5)], 9, [OLD_WOOD], Vector3(0, 0.98, 0.02), LYING)
	for k in 3:
		_hoop(b, Vector3(-long * 0.25 + k * long * 0.25, 0.98, 0.02), 0.085, 0.012, ROPE, LYING, 10)
	_rod(b, [Vector3(0.02, 0.9, 0.08), Vector3(0.06, 0.6, 0.12), Vector3(0.0, 0.42, 0.1)], 0.012, ROPE, 5)
	b.solid_box(Vector3(0, 0.55, 0), Vector3(long, 1.1, 0.16))
	_end(b)


## A staved barrel with no lid, holding rain. 0.75 across, 0.95 tall. Solid.
static func rain_barrel(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	b.turned([Vector2(0.27, 0), Vector2(0.33, 0.22), Vector2(0.355, 0.46), Vector2(0.33, 0.72), Vector2(0.285, 0.94), Vector2(0.255, 0.94), Vector2(0.275, 0.8), Vector2(0, 0.8)], 16, [OLD_WOOD, OLD_WOOD, OLD_WOOD, OLD_WOOD, P.TIMBER_LIGHT, P.TIMBER_DARK, Color("4c7f93")])
	for hoop: Array in [[0.1, 0.302], [0.3, 0.345], [0.62, 0.347], [0.84, 0.31]]:
		b.turned([Vector2(hoop[1], -0.028), Vector2((hoop[1] as float) + 0.008, 0), Vector2(hoop[1], 0.028)], 16, [P.STEEL_DARK], Vector3(0, hoop[0], 0))
	b.solid_box(Vector3(0, 0.47, 0), Vector3(0.6, 0.94, 0.6))
	b.tap(Vector3(0, 0.7, 0), 0.34)
	_end(b)


## A leaning wooden grave marker over a mound. 0.8 x 1.9, 1.0 tall. Not solid.
static func grave(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, crossed := false) -> void:
	_begin(b, x, z, yaw, y)
	for k in 3:
		b.boulder(Vector3(0.03 * (k - 1), -0.02, -0.28 + k * 0.5), Vector3(0.84, 0.4 - 0.04 * k, 0.95), P.SOIL, P.SOIL.lightened(0.06), k * 5 + 1, 1)
	var lean := Basis(Vector3.BACK, 0.07) * Basis(Vector3.RIGHT, -0.08)
	b.at = b.at * Transform3D(lean, Vector3(0, 0, -0.75))
	if crossed:
		b.box(Vector3(0, 0.4, 0), Vector3(0.12, 1.2, 0.06), OLD_WOOD)
		b.box(Vector3(0, 0.68, 0.02), Vector3(0.6, 0.12, 0.05), OLD_WOOD)
	else:
		b.prism([Vector2(-0.24, -0.2), Vector2(0.24, -0.2), Vector2(0.24, 0.68), Vector2(0.17, 0.82), Vector2(0, 0.88), Vector2(-0.17, 0.82), Vector2(-0.24, 0.68)], -0.03, 0.03, OLD_WOOD, false)
		b.letter("RIP", Vector3(0, 0.56, 0.035), 0.17, P.TIMBER_DARK)
	for k in 5:
		b.boulder(Vector3(-0.4 + 0.2 * k, 0.02, 0.1 + 0.05 * (k % 2)), Vector3(0.1, 0.08, 0.09), P.STONE, P.STONE_LIGHT, k * 3 + 2, 0)
	_end(b)


## A stave tank on a timber stand. 3.6 across, `tall` to the tank, 2.6 more over it. Legs solid.
static func timber_water_tower(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tall := 4.5) -> void:
	_begin(b, x, z, yaw, y)
	b.use(Tier.SHELL)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.bar(Vector3(sx * 1.45, -0.5, sz * 1.45), Vector3(sx * 1.05, tall, sz * 1.05), 0.24, 0.24, OLD_WOOD, true)
	for side in 4:
		b.push(0, 0, 0, side * 90.0)
		PoiParts.cross(b, Vector3(-1.4, 0.3, 1.42), Vector3(-1.1, tall - 0.4, 1.1), Vector3(1.4, 0.3, 1.42), Vector3(1.1, tall - 0.4, 1.1), 0.1, P.TIMBER_DARK)
		b.pop()
	b.block(Vector3(0, tall + 0.08, 0), Vector3(3.0, 0.18, 3.0), OLD_WOOD)
	b.turned([Vector2(1.42, 0), Vector2(1.34, 1.9), Vector2(0, 1.9)], 20, [OLD_WOOD], Vector3(0, tall + 0.17, 0))
	b.turned([Vector2(1.55, 0), Vector2(0.0, 0.7)], 20, [P.TIMBER_DARK], Vector3(0, tall + 2.05, 0))
	b.solid_box(Vector3(0, tall + 1.1, 0), Vector3(2.4, 1.9, 2.4))
	b.use(Tier.DETAIL)
	b.turned([Vector2(0.0, 0), Vector2(1.55, 0)], 20, [P.TIMBER_DARK], Vector3(0, tall + 2.05, 0))
	for up: float in [0.25, 0.7, 1.15, 1.6]:
		b.turned([Vector2(1.424 - up * 0.042, -0.035), Vector2(1.44 - up * 0.042, 0), Vector2(1.424 - up * 0.042, 0.035)], 20, [P.STEEL_DARK], Vector3(0, tall + 0.17 + up, 0))
	for k in 20:
		var a := TAU * k / 20.0
		b.bar(Vector3(cos(a) * 1.415, tall + 0.18, sin(a) * 1.415), Vector3(cos(a) * 1.34, tall + 2.05, sin(a) * 1.34), 0.025, 0.02, P.TIMBER_DARK)
	_rod(b, [Vector3(0, tall + 0.35, 1.38), Vector3(0, tall + 0.35, 1.75), Vector3(0, tall - 0.9, 2.0)], 0.09, P.STEEL_DARK, 10)
	_end(b)


# Quays

## A wide net drying over a rail. `long` x 1.1, 1.8 tall. Solid.
static func net_rack(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, long := 4.0, tint := NET) -> void:
	_begin(b, x, z, yaw, y)
	for side: float in [-0.5, 0.5]:
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(side * long, 0, way * 0.5), Vector3(side * long, 1.86, way * -0.05), 0.08, 0.08, OLD_WOOD)
	b.pipe(Vector3(-long * 0.54, 1.72, 0), Vector3(long * 0.54, 1.72, 0), 0.05, OLD_WOOD, 9)
	# Two sheets of mesh that sag between the knots, floats along one edge.
	var across := roundi(long / 0.2)
	for way: float in [-1.0, 1.0]:
		var drop := 1.25 if way > 0.0 else 0.95
		var spot := func(i: int, j: int) -> Vector3:
			var part := j / 6.0
			return Vector3((float(i) / across - 0.5) * long * 0.92, 1.77 - part * drop - 0.05 * absf(sin(i * 0.7)) * part, way * (0.06 + 0.32 * part + 0.04 * sin(i * 1.1) * part))
		for i in across:
			for j in 6:
				if (i + j) % 2 == 0:
					b.bar(spot.call(i, j), spot.call(i + 1, j + 1), 0.012, 0.012, tint)
				else:
					b.bar(spot.call(i + 1, j), spot.call(i, j + 1), 0.012, 0.012, tint)
		for i in range(0, across + 1, 2):
			b.turned([Vector2(0, -0.05), Vector2(0.045, -0.03), Vector2(0.045, 0.03), Vector2(0, 0.05)], 8, [P.ORANGE if way > 0.0 else P.WHITE], spot.call(i, 6), LYING)
	b.solid_box(Vector3(0, 0.88, 0), Vector3(long, 1.76, 0.5))
	_end(b)


## Slatted lobster pots stacked three high, a coil of rope and a buoy. 1.9 x 1.2, 1.3 tall. Solid.
static func lobster_pots(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for pot: Array in [[-0.45, 0.0, 4.0], [0.48, 0.04, -6.0], [0.0, 0.52, 3.0]]:
		b.push(pot[0], pot[1], 0, pot[2])
		b.box(Vector3(0, 0.03, 0), Vector3(0.84, 0.05, 0.5), P.TIMBER_DARK)
		b.box(Vector3(0, 0.12, 0), Vector3(0.3, 0.12, 0.26), P.CHARCOAL)
		for n in 4:
			var last := Vector3.ZERO
			for k in 7:
				var a := PI * k / 6.0
				var next := Vector3(-0.39 + n * 0.26, 0.06 + sin(a) * 0.42, cos(a) * 0.23)
				if k:
					b.bar(last, next, 0.025, 0.025, P.TIMBER_DARK)
				last = next
		for k in 9:
			var a := PI * k / 8.0
			b.box(Vector3(0, 0.07 + sin(a) * 0.43, cos(a) * 0.245), Vector3(0.84, 0.022, 0.045), OLD_WOOD, Basis(Vector3.RIGHT, -a + PI * 0.5))
		b.pop()
	for k in 4:
		_hoop(b, Vector3(1.05, 0.03 + k * 0.045, 0.3), 0.19 - 0.012 * (k % 2), 0.024, ROPE, Basis.IDENTITY, 14)
	b.push(-0.95, 0.13, 0.42, 30)
	b.at = b.at * Transform3D(Basis(Vector3.RIGHT, 1.25), Vector3.ZERO)
	buoy(b, P.RED)
	b.pop()
	b.solid_box(Vector3(0, 0.48, 0), Vector3(1.75, 0.96, 0.56))
	_end(b)


## A lobster buoy 0.75 long about its own middle. The caller places it.
static func buoy(b: PoiBuilder, tint: Color) -> void:
	b.turned([Vector2(0, -0.26), Vector2(0.08, -0.24), Vector2(0.13, -0.12), Vector2(0.135, 0.02), Vector2(0.135, 0.12), Vector2(0.08, 0.24), Vector2(0.025, 0.26), Vector2(0.025, 0.48), Vector2(0, 0.48)], 12, [tint, tint, tint, P.WHITE, tint, tint, P.TIMBER_LIGHT])


## A rowing boat turned over on two trestles. 1.5 x 3.8, 1.2 tall. Solid.
static func upturned_boat(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN, tint := P.SKY) -> void:
	_begin(b, x, z, yaw, y)
	for end: float in [-0.95, 0.95]:
		b.box(Vector3(0, 0.46, end), Vector3(1.2, 0.09, 0.1), P.TIMBER_DARK)
		for side: float in [-0.45, 0.45]:
			for way: float in [-1.0, 1.0]:
				b.bar(Vector3(side * 1.15, 0, end + way * 0.24), Vector3(side, 0.45, end), 0.06, 0.06, P.TIMBER_DARK)
	b.at = b.at * Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 1.05, 0))
	hull_of(b, 3.7, 1.36, 0.52, tint, P.WHITE)
	b.solid_box(Vector3(0, 0.5, 0), Vector3(1.1, 1.2, 3.0))
	_end(b)


## An open boat along z, its keel on y = 0 and its bow to +z. Not solid. The caller places it.
static func hull_of(b: PoiBuilder, long: float, wide: float, deep: float, tint: Color, inner: Color, seats := true) -> void:
	var steps := 12
	var rib := func(k: int, n: int) -> Vector3:
		var part := float(k) / steps
		var full := lerpf(0.8, 1.0, sin(minf(part / 0.45, 1.0) * PI * 0.5)) - pow(maxf(part - 0.45, 0.0) / 0.55, 2.0)
		var lift := 0.3 * deep * pow(maxf(part - 0.55, 0.0) / 0.45, 2.0)
		var across: Array[Vector2] = [Vector2(0, 0), Vector2(0.55, 0.06), Vector2(0.86, 0.42), Vector2(1.0, 1.0)]
		return Vector3(across[n].x * full * wide * 0.5, across[n].y * deep + lift * (0.4 + across[n].y * 0.6), (part - 0.5) * long)
	for way: float in [-1.0, 1.0]:
		var side := Vector3(way, 1, 1)
		for k in steps:
			for n in 3:
				var spots: Array[Vector3] = [(rib.call(k, n) as Vector3) * side, (rib.call(k + 1, n) as Vector3) * side, (rib.call(k + 1, n + 1) as Vector3) * side, (rib.call(k, n + 1) as Vector3) * side]
				var core := Vector3(0, deep * 0.75, spots[0].z)
				b.face(spots, core, tint if n < 2 else P.WHITE)
				b.face(spots, (spots[0] + spots[2]) * 0.5 + ((spots[0] + spots[2]) * 0.5 - core) * 3.0, inner)
			b.bar((rib.call(k, 3) as Vector3) * side, (rib.call(k + 1, 3) as Vector3) * side, 0.06, 0.05, P.TIMBER)
	b.face([rib.call(0, 1) * Vector3(-1, 1, 1), rib.call(0, 1), rib.call(0, 3), rib.call(0, 3) * Vector3(-1, 1, 1)], Vector3.ZERO, tint)
	b.face([rib.call(0, 1) * Vector3(-1, 1, 1), rib.call(0, 1), rib.call(0, 3), rib.call(0, 3) * Vector3(-1, 1, 1)], Vector3(0, 0, -99), inner)
	b.bar(Vector3(0, -0.02, -long * 0.5), Vector3(0, 0.03, long * 0.36), 0.05, 0.08, P.TIMBER_DARK)
	for part: float in ([0.28, 0.62] if seats else []):
		b.box(Vector3(0, deep * 0.66, (part - 0.5) * long), Vector3(wide * 0.88, 0.035, 0.24), P.TIMBER_LIGHT)


## A rack of split fish. 2.6 x 1.0, 1.9 tall. The posts are solid.
static func fish_rack(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	for side: float in [-1.25, 1.25]:
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(side, 0, way * 0.5), Vector3(side, 1.95, way * -0.06), 0.07, 0.07, OLD_WOOD)
		b.solid_box(Vector3(side, 0.9, 0), Vector3(0.12, 1.8, 0.7))
	for pole: Array in [[1.8, 0.0], [1.25, 0.2], [1.25, -0.2]]:
		b.pipe(Vector3(-1.36, pole[0], pole[1]), Vector3(1.36, pole[0], pole[1]), 0.025, P.TIMBER_LIGHT, 7)
		for k in 9:
			var at := Vector3(-1.04 + k * 0.26, pole[0], pole[1])
			var tint := P.STEEL.lerp(P.SAND, 0.25 + 0.2 * (k % 3))
			b.prism([Vector2(at.x, at.y - 0.42), Vector2(at.x + 0.055, at.y - 0.28), Vector2(at.x + 0.045, at.y - 0.12), Vector2(at.x + 0.012, at.y - 0.03), Vector2(at.x - 0.012, at.y - 0.03), Vector2(at.x - 0.045, at.y - 0.12), Vector2(at.x - 0.055, at.y - 0.28)], at.z - 0.014, at.z + 0.014, tint, false)
			b.prism([Vector2(at.x - 0.05, at.y + 0.06), Vector2(at.x, at.y - 0.05), Vector2(at.x + 0.05, at.y + 0.06)], at.z - 0.008, at.z + 0.008, tint.darkened(0.15), false)
	_end(b)


## An old anchor leaning on its stock. 1.3 x 0.9, 1.7 tall. Solid.
static func anchor(b: PoiBuilder, x: float, z: float, yaw := 0.0, y := NAN) -> void:
	_begin(b, x, z, yaw, y)
	b.at = b.at * Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(0, 0.08, 0.25))
	b.bar(Vector3(0, 0.05, 0), Vector3(0, 1.5, 0), 0.1, 0.12, P.CHARCOAL)
	_hoop(b, Vector3(0, 1.62, 0), 0.12, 0.025, P.CHARCOAL, Basis(Vector3.RIGHT, PI * 0.5), 14)
	b.pipe(Vector3(-0.5, 1.32, 0), Vector3(0.5, 1.32, 0), 0.04, P.CHARCOAL, 9)
	for way: float in [-1.0, 1.0]:
		var last := Vector3(0, 0.06, 0)
		for k in 4:
			var a := (k + 1) / 4.0 * 1.15
			var next := Vector3(way * sin(a) * 0.68, 0.06 + (1.0 - cos(a)) * 0.68, 0)
			b.bar(last, next, 0.1, 0.11 - k * 0.012, P.CHARCOAL)
			last = next
		b.prism([Vector2(last.x - way * 0.2, last.y - 0.02), Vector2(last.x + way * 0.04, last.y - 0.12), Vector2(last.x + way * 0.08, last.y + 0.2)], -0.1, 0.1, P.CHARCOAL, false)
		b.turned([Vector2(0, -0.06), Vector2(0.06, 0), Vector2(0, 0.06)], 10, [P.CHARCOAL], Vector3(way * 0.5, 1.32, 0))
	b.solid_box(Vector3(0, 0.65, 0), Vector3(0.8, 1.7, 0.2))
	_end(b)


## A length of plank jetty along z on piles, its deck at `top` and the piles down to `low`, both in
## the pad's own height. 2.2 x `long`. Put lengths end to end. Solid.
static func jetty(b: PoiBuilder, x: float, z: float, yaw := 0.0, long := 6.0, top := 0.6, low := -3.0) -> void:
	_begin(b, x, z, yaw, 0.0)
	b.use(Tier.SHELL)
	b.solid_box(Vector3(0, top - 0.09, 0), Vector3(2.2, 0.18, long))
	var count := roundi(long / 0.26)
	for k in count:
		b.box(Vector3(0.02 * ((k * 5) % 3 - 1), top - 0.03, (k + 0.5) * long / count - long * 0.5), Vector3(2.2, 0.06, long / count * 0.92), OLD_WOOD.darkened(0.05 * ((k * 3) % 4)))
	for side: float in [-0.85, 0.85]:
		b.box(Vector3(side, top - 0.15, 0), Vector3(0.14, 0.2, long), P.TIMBER_DARK)
	var bays := maxi(roundi(long / 3.0), 1)
	for k in bays:
		var at := (k + 0.5) * long / bays - long * 0.5
		b.box(Vector3(0, top - 0.32, at), Vector3(2.3, 0.18, 0.18), P.TIMBER_DARK)
		for side: float in [-1.12, 1.12]:
			var head := top + (0.7 if (k + (1 if side > 0.0 else 0)) % 2 == 0 else -0.05)
			b.turned([Vector2(0.15, low), Vector2(0.13, head), Vector2(0.09, head + 0.05), Vector2(0, head + 0.06)], 10, [P.TIMBER_DARK], Vector3(side, 0, at))
			b.solid_box(Vector3(side, (low + head) * 0.5, at), Vector3(0.24, head - low, 0.24))
			if head > top:
				for n in 3:
					_hoop(b, Vector3(side, top + 0.32 + n * 0.045, at), 0.15, 0.022, ROPE, Basis.IDENTITY, 10)
	_end(b)
