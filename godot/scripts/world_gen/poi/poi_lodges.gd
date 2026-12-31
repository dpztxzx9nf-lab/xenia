class_name PoiLodges
extends RefCounted
## The insides of the timber A-frames: the great hall of the lodge, the rangers' post and the
## cabins. PoiKitMountain.a_frame() draws the roof and deck, and asks here for the front wall with
## its real window, the lining, and what stands on the floor.
##
## The front is +z and the floor y = 0. A lane from the door to the middle stays clear, and so do
## the lockers and boxes that spots.gd and loot_spots.gd stand in here.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const In := preload("res://scripts/world_gen/poi/poi_insides.gd")
const Shop := preload("res://scripts/world_gen/poi/poi_shops.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
const LOG := Color("b98650")
const PINE := Color("d3a468")
const BEAM := Color("70492c")
const OAK := Color("a06c3d")
const LINEN := Color("eee8da")
const EMBER := Color("ff9a3c")


## The gable over the front door with its great window cut out: left to right, the window is
## `low.x` to each side at height `low.y` and `high.x` at `high.y`. The outer face is z = 0.
static func front_wall(b: PoiBuilder, half: float, tall: float, door: Vector2, low: Vector2, high: Vector2, tint: Color) -> void:
	var edge := func(y: float) -> float: return half * (1.0 - y / tall)
	for way: float in [-1.0, 1.0]:
		_slab(b, way, Vector2(door.x * 0.5, 0), edge.call(0.0), Vector2(door.x * 0.5, door.y), edge.call(door.y), tint)
		_slab(b, way, Vector2(0, door.y), edge.call(door.y), low * Vector2(0, 1), edge.call(low.y), tint)
		_slab(b, way, low, edge.call(low.y), high, edge.call(high.y), tint)
		_slab(b, way, Vector2(0, high.y), edge.call(high.y), Vector2(0, tall), 0.001, tint)


# From one height to the next, on one side of the middle.
static func _slab(b: PoiBuilder, way: float, low: Vector2, low_out: float, high: Vector2, high_out: float, tint: Color, thick := 0.3) -> void:
	b.hull([Vector3(way * low.x, low.y, -thick), Vector3(way * low_out, low.y, -thick), Vector3(way * low_out, low.y, 0), Vector3(way * low.x, low.y, 0),
		Vector3(way * high.x, high.y, -thick), Vector3(way * high_out, high.y, -thick), Vector3(way * high_out, high.y, 0), Vector3(way * high.x, high.y, 0)], tint)


static func fit(b: PoiBuilder, wide: float, deep: float, tall: float, roof: Color, door: Vector2, low: Vector2, high: Vector2) -> void:
	var half := wide * 0.5
	var inner := deep * 0.5 - 0.3
	Shop._begin(b)
	Shop.planks(b, Vector2(half, inner), Color("b98852") if wide < 15.0 else Color("a8753f"))
	_lining(b, half, inner, tall)
	_logs(b, half, tall, inner, true, door, low, high)
	_logs(b, half, tall, inner, false, door, low, high)
	if wide > 15.0:
		_hall(b, half, inner, tall)
	elif wide > 9.0:
		_rangers(b, half, inner, tall)
	else:
		_cabin(b, half, inner, tall, roof)
	Shop._end(b)


# The shell from inside

## Boards under the roof, rafters across them, and a log along each foot where roof meets floor.
static func _lining(b: PoiBuilder, half: float, inner: float, tall: float) -> void:
	var long := Vector2(half + 0.55, tall + 0.12).length()
	var strips := roundi(long / 0.34)
	for way: float in [-1.0, 1.0]:
		var foot := Vector3(way * (half + 0.55), -0.12, 0)
		var head := Vector3(0, tall, 0)
		var inward := Vector3(-way * (tall + 0.12), -(half + 0.55), 0).normalized()
		for k in strips:
			var a := foot.lerp(head, float(k) / strips) + inward * 0.03
			var c := foot.lerp(head, (k + 0.94) / strips) + inward * 0.03
			var deep := Vector3(0, 0, inner)
			b.face([a - deep, c - deep, c + deep, a + deep], a - inward, PINE.darkened(0.045 * ((k * 5) % 4)))
		# What shows between the boards.
		var back := inward * 0.012
		b.face([foot + back + Vector3(0, 0, -inner), head + back + Vector3(0, 0, -inner), head + back + Vector3(0, 0, inner), foot + back + Vector3(0, 0, inner)], foot - inward, BEAM.darkened(0.35))
		b.bar(Vector3(way * (half + 0.12), 0.2, -inner), Vector3(way * (half + 0.12), 0.2, inner), 0.62, 0.42, BEAM)
	var bays := maxi(roundi(inner * 2.0 / (3.1 if half > 7.0 else 2.0)), 2)
	var tie := tall * (0.36 if half > 7.0 else 0.47)
	for k in range(1, bays):
		var z := lerpf(-inner, inner, float(k) / bays)
		var thick := 0.3 if half > 7.0 else 0.18
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(way * (half + 0.3), -0.1, z), Vector3(0, tall - 0.35, z), thick * 0.8, thick, BEAM)
		var reach := half * (1.0 - tie / tall) + 0.2
		b.bar(Vector3(-reach, tie, z), Vector3(reach, tie, z), thick * 0.7, thick, BEAM)
		b.box(Vector3(0, (tie + tall - 0.3) * 0.5, z), Vector3(thick * 0.7, tall - 0.3 - tie, thick * 0.7), BEAM)


## Round logs across the inside of a gable, cut round the door and the window.
static func _logs(b: PoiBuilder, half: float, tall: float, inner: float, front: bool, door: Vector2, low: Vector2, high: Vector2) -> void:
	var each := 0.34
	var z := inner if front else -inner
	var rows := int((tall - 0.6) / each)
	for k in rows:
		var y := (k + 0.5) * each
		var out := (half + 0.55) * (1.0 - y / tall) + 0.04  # Past the boards of the roof.
		var gap := 0.0
		if front and y < door.y + 0.1:
			gap = door.x * 0.5 + 0.12
		elif front and y > low.y - 0.1 and y < high.y + 0.1:
			gap = lerpf(low.x, high.x, clampf((y - low.y) / (high.y - low.y), 0.0, 1.0)) + 0.1
		var tint := LOG.darkened(0.05 * ((k * 3) % 4))
		if out - gap < 0.12:
			continue
		if gap > 0.0:
			for way: float in [-1.0, 1.0]:
				b.pipe(Vector3(way * gap, y, z), Vector3(way * out, y, z), 0.185, tint, 10)
		else:
			b.pipe(Vector3(-out, y, z), Vector3(out, y, z), 0.185, tint, 10)
	if not front:
		return
	# Casings, on the room's side of the door and the window.
	var face := inner - 0.17
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * (door.x * 0.5 + 0.1), door.y * 0.5, face + 0.07), Vector3(0.18, door.y, 0.26), P.CREAM)
		b.bar(Vector3(way * (low.x + 0.05), low.y, face + 0.07), Vector3(way * (high.x + 0.05), high.y, face + 0.07), 0.16, 0.26, P.CREAM)
	b.box(Vector3(0, door.y + 0.08, face + 0.07), Vector3(door.x + 0.4, 0.18, 0.28), P.CREAM)
	b.box(Vector3(0, low.y - 0.05, face + 0.05), Vector3(low.x * 2.0 + 0.4, 0.14, 0.34), P.CREAM)


# Pieces

## Field stones in courses over a flat face that looks along +z, `wide` by `tall`, foot at y = 0.
static func _stones(b: PoiBuilder, wide: float, tall: float, hole := Rect2()) -> void:
	var tints: Array[Color] = [Color("9a958c"), Color("b1aa9d"), Color("857f78"), Color("a69a88")]
	var rows := roundi(tall / 0.3)
	var each := tall / rows
	for row in rows:
		var x := -wide * 0.5
		var k := 0
		while x < wide * 0.5 - 0.04:
			var size := 0.3 + 0.085 * ((row * 5 + k * 3) % 4)
			var next := x + size if x + size < wide * 0.5 - 0.14 else wide * 0.5
			var y := (row + 0.5) * each
			var mid := (x + next) * 0.5
			if not hole.has_area() or not hole.grow(0.02).intersects(Rect2(x, y - each * 0.5, next - x, each)):
				var out := 0.07 + 0.025 * ((row * 3 + k * 5) % 4)
				var w := (next - x) * 0.5 - 0.012
				var h := each * 0.5 - 0.012
				b.hull([Vector3(mid - w, y - h, -0.05), Vector3(mid + w, y - h, -0.05), Vector3(mid + w, y + h, -0.05), Vector3(mid - w, y + h, -0.05),
					Vector3(mid - w + 0.035, y - h + 0.03, out), Vector3(mid + w - 0.035, y - h + 0.03, out), Vector3(mid + w - 0.035, y + h - 0.03, out), Vector3(mid - w + 0.035, y + h - 0.03, out)], tints[(row * 7 + k * 5) % 4], false)
			x = next
			k += 1


## A stone fireplace built onto a chimney whose face is at x, looking +x, with a fire in it.
static func _fireplace(b: PoiBuilder, x: float, z: float, wide: float, breast: float) -> void:
	var stone := Color("8f8a82")
	b.push(x, 0, z, 90)
	# Two piers, a lintel, and the breast over them.
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(way * (wide * 0.5 - 0.3), 0.6, 0.28), Vector3(0.6, 1.2, 0.56), stone.darkened(0.25))
	b.block(Vector3(0, 1.32, 0.28), Vector3(wide, 0.3, 0.56), stone.darkened(0.25))
	b.block(Vector3(0, 1.47 + breast * 0.5, 0.2), Vector3(wide, breast, 0.4), stone.darkened(0.25))
	for way: float in [-1.0, 1.0]:
		b.push(way * (wide * 0.5 - 0.3), 0, 0.56)
		_stones(b, 0.6, 1.2)
		b.pop()
		b.push(way * wide * 0.5, 0, 0.28, 90.0 * way)
		_stones(b, 0.56, 1.47)
		b.pop()
		b.push(way * wide * 0.5, 1.47, 0.2, 90.0 * way)
		_stones(b, 0.4, breast)
		b.pop()
	b.push(0, 1.2, 0.56)
	_stones(b, wide, 0.27)
	b.pop()
	b.push(0, 1.47, 0.4)
	_stones(b, wide, breast)
	b.pop()
	b.block(Vector3(0, 1.53, 0.42), Vector3(wide + 0.36, 0.14, 0.7), BEAM)
	b.block(Vector3(0, 0.07, 0.75), Vector3(wide + 0.5, 0.14, 1.1), Color("b1aa9d"))
	# The firebox: soot, a grate, logs burning low.
	var mouth := wide - 1.2
	b.box(Vector3(0, 0.66, 0.02), Vector3(mouth, 1.06, 0.03), P.CHARCOAL.darkened(0.4))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * (mouth * 0.5 - 0.01), 0.66, 0.28), Vector3(0.02, 1.06, 0.54), P.CHARCOAL.darkened(0.2))
		PoiProps._rod(b, [Vector3(way * mouth * 0.32, 0.14, 0.5), Vector3(way * mouth * 0.32, 0.42, 0.5)], 0.018, P.CHARCOAL)
		b.bar(Vector3(way * mouth * 0.32, 0.22, 0.1), Vector3(way * mouth * 0.32, 0.22, 0.5), 0.03, 0.03, P.CHARCOAL)
	for k in 3:
		b.pipe(Vector3(-mouth * 0.42, 0.29 + 0.09 * (k % 2), 0.18 + k * 0.1), Vector3(mouth * 0.42, 0.3 + 0.06 * ((k + 1) % 2), 0.2 + k * 0.09), 0.065, Color("4a3428"), 9)
	var was := b.skin
	b.skin = Coat.GLOW
	b.box(Vector3(0, 0.2, 0.27), Vector3(mouth * 0.7, 0.05, 0.3), Color("e8541e"))
	for k in 5:
		var at := Vector3((k - 2) * mouth * 0.15, 0.3, 0.27 + 0.04 * (k % 2))
		var high := 0.24 + 0.1 * ((k * 3) % 4)
		b.turned([Vector2(0, 0), Vector2(0.075, high * 0.28), Vector2(0.05, high * 0.62), Vector2(0, high)], 7, [EMBER if k % 2 else Color("ffc25a")], at)
	b.skin = was
	b.pop()


## Split logs between two uprights, against a wall behind it.
static func _wood_rack(b: PoiBuilder, x: float, z: float, yaw: float, wide: float, rows: int) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, rows * 0.07 + 0.1, 0), Vector3(wide + 0.1, rows * 0.14 + 0.2, 0.46))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * (wide * 0.5 + 0.03), rows * 0.07 + 0.15, 0), Vector3(0.05, rows * 0.14 + 0.3, 0.36), P.CHARCOAL)
	b.box(Vector3(0, 0.08, 0), Vector3(wide, 0.04, 0.36), P.CHARCOAL)
	var across := int(wide / 0.15)
	for row in rows:
		for k in across - row % 2:
			var at := Vector3(-wide * 0.5 + 0.08 + (k + 0.5 * (row % 2)) * 0.15, 0.17 + row * 0.135, 0.015 * ((k * 3 + row) % 3))
			b.turned([Vector2(0, 0), Vector2(0.072, 0), Vector2(0.075, 0.42), Vector2(0, 0.42)], 7, [Color("e0bd84"), Color("6d4b34"), Color("e0bd84")], at + Vector3(0, 0, -0.21), Basis(Vector3.RIGHT, PI * 0.5))
	b.pop()


## A long table with a bench on each side. Along z.
static func _long_table(b: PoiBuilder, x: float, z: float, long: float) -> void:
	b.push(x, 0, z)
	b.solid_box(Vector3(0, 0.38, 0), Vector3(0.95, 0.77, long))
	for k in 5:
		b.box(Vector3(-0.38 + k * 0.19, 0.74, 0), Vector3(0.184, 0.06, long), OAK.darkened(0.05 * ((k * 3) % 3)))
	for end: float in [-1.0, 1.0]:
		var at := end * (long * 0.5 - 0.5)
		for way: float in [-1.0, 1.0]:
			b.bar(Vector3(way * 0.4, 0, at), Vector3(-way * 0.28, 0.71, at), 0.09, 0.1, BEAM)
		b.box(Vector3(0, 0.67, at), Vector3(0.86, 0.08, 0.1), BEAM)
	b.bar(Vector3(0, 0.36, -long * 0.5 + 0.5), Vector3(0, 0.36, long * 0.5 - 0.5), 0.06, 0.12, BEAM)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 0.82, 0.43, 0), Vector3(0.3, 0.05, long - 0.2), OAK)
		for end: float in [-1.0, 1.0]:
			b.block(Vector3(side * 0.82, 0.2, end * (long * 0.5 - 0.5)), Vector3(0.24, 0.4, 0.07), BEAM)
	b.pop()


## A made bed with its headboard at -z. 2.05 long.
static func _bed(b: PoiBuilder, x: float, z: float, yaw: float, wide: float, tint: Color) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.3, 0), Vector3(wide, 0.6, 2.05))
	for sx: float in [-1.0, 1.0]:
		b.pipe(Vector3(sx * wide * 0.5, 0, -1.0), Vector3(sx * wide * 0.5, 1.15, -1.0), 0.06, LOG, 10)
		b.pipe(Vector3(sx * wide * 0.5, 0, 1.0), Vector3(sx * wide * 0.5, 0.72, 1.0), 0.06, LOG, 10)
		b.pipe(Vector3(sx * wide * 0.5, 0.3, -1.0), Vector3(sx * wide * 0.5, 0.3, 1.0), 0.05, LOG, 8)
	for y: float in [0.55, 0.8, 1.05]:
		b.pipe(Vector3(-wide * 0.5, y, -1.0), Vector3(wide * 0.5, y, -1.0), 0.045, LOG.darkened(0.06), 8)
	b.pipe(Vector3(-wide * 0.5, 0.6, 1.0), Vector3(wide * 0.5, 0.6, 1.0), 0.045, LOG.darkened(0.06), 8)
	b.box(Vector3(0, 0.42, 0), Vector3(wide - 0.06, 0.2, 1.92), LINEN)
	b.box(Vector3(0, 0.47, 0.28), Vector3(wide + 0.02, 0.18, 1.36), tint)
	for k in 3:
		b.box(Vector3(0, 0.474, -0.16 + k * 0.42), Vector3(wide + 0.028, 0.184, 0.09), P.CREAM if k != 1 else tint.darkened(0.35))
	b.box(Vector3(0, 0.54, -0.46), Vector3(wide + 0.02, 0.06, 0.2), LINEN)
	var pillows := 2 if wide > 1.2 else 1
	for k in pillows:
		In._puffed(b, Vector3((k - (pillows - 1) * 0.5) * wide * 0.48, 0.52, -0.73), Vector3(minf(wide / pillows - 0.12, 0.62), 0.15, 0.4), LINEN)
	b.pop()


## An iron stove on a stone hearth, its pipe going up through the roof at `top`.
static func _stove(b: PoiBuilder, x: float, z: float, yaw: float, top: float) -> void:
	b.push(x, 0, z, yaw)
	b.block(Vector3(0, 0.05, 0.1), Vector3(1.1, 0.1, 1.2), Color("9a958c"))
	b.solid_box(Vector3(0, 0.5, 0), Vector3(0.62, 0.9, 0.6))
	for sx: float in [-0.24, 0.24]:
		for sz: float in [-0.2, 0.2]:
			b.box(Vector3(sx, 0.19, sz), Vector3(0.06, 0.2, 0.06), P.CHARCOAL)
	b.box(Vector3(0, 0.56, 0), Vector3(0.58, 0.56, 0.52), P.CHARCOAL)
	b.box(Vector3(0, 0.86, 0), Vector3(0.68, 0.05, 0.62), P.CHARCOAL.lightened(0.08))
	b.box(Vector3(0, 0.54, 0.27), Vector3(0.42, 0.36, 0.03), P.CHARCOAL.lightened(0.1))
	var was := b.skin
	b.skin = Coat.GLOW
	b.box(Vector3(0, 0.56, 0.287), Vector3(0.28, 0.18, 0.01), EMBER)
	b.skin = was
	for k in 3:
		b.box(Vector3(-0.07 + k * 0.07, 0.56, 0.295), Vector3(0.012, 0.18, 0.01), P.CHARCOAL)
	b.pipe(Vector3(0.18, 0.72, 0.3), Vector3(0.18, 0.72, 0.36), 0.015, P.STEEL, 6)
	b.pipe(Vector3(0, 0.88, -0.1), Vector3(0, top, -0.1), 0.075, P.CHARCOAL.lightened(0.05), 10)
	for y: float in [1.4, 2.1]:
		if y < top - 0.2:
			PoiProps._hoop(b, Vector3(0, y, -0.1), 0.078, 0.012, P.STEEL_DARK, Basis.IDENTITY, 12)
	_kettle(b, Vector3(0.12, 0.885, 0.12), P.RED)
	b.pop()


static func _kettle(b: PoiBuilder, at: Vector3, tint: Color) -> void:
	b.turned([Vector2(0.09, 0), Vector2(0.115, 0.05), Vector2(0.09, 0.13), Vector2(0.04, 0.16), Vector2(0.015, 0.165), Vector2(0.015, 0.19), Vector2(0, 0.195)], 12, [tint], at)
	PoiProps._rod(b, [at + Vector3(-0.08, 0.13, 0), at + Vector3(-0.06, 0.23, 0), at + Vector3(0.06, 0.23, 0), at + Vector3(0.08, 0.13, 0)], 0.009, P.CHARCOAL, 6)
	b.pipe(at + Vector3(0.09, 0.06, 0), at + Vector3(0.17, 0.15, 0), 0.018, tint, 7)


## An oil lamp, burning.
static func _oil_lamp(b: PoiBuilder, at: Vector3) -> void:
	b.turned([Vector2(0.07, 0), Vector2(0.075, 0.05), Vector2(0.035, 0.08), Vector2(0.035, 0.1), Vector2(0, 0.1)], 10, [P.MUSTARD], at)
	var was := b.skin
	b.skin = Coat.GLOW
	b.turned([Vector2(0.03, 0.1), Vector2(0.055, 0.15), Vector2(0.045, 0.22), Vector2(0.025, 0.27), Vector2(0, 0.27)], 10, [P.WARM], at)
	b.skin = was


## A pair of skis crossed on a wall, or snowshoes side by side.
static func _on_wall(b: PoiBuilder, at: Vector3, yaw: float, kind: int, tint := P.RED) -> void:
	b.push(at.x, at.y, at.z, yaw)
	for way: float in [-1.0, 1.0]:
		if kind == 0:
			var turn := Basis(Vector3.BACK, way * 0.5)
			b.box(turn * Vector3(0, 0, 0.0) + Vector3(0, 0, 0.05 + 0.02 * way), Vector3(0.09, 1.9, 0.018), tint, turn)
			b.box(turn * Vector3(0, 0.99, 0.02) + Vector3(0, 0, 0.05 + 0.02 * way), Vector3(0.08, 0.14, 0.016), tint, turn * Basis(Vector3.RIGHT, 0.45))
			b.box(turn * Vector3(0, -0.05, 0.03) + Vector3(0, 0, 0.05 + 0.02 * way), Vector3(0.1, 0.24, 0.05), P.CHARCOAL, turn)
		else:
			b.push(way * 0.24, 0, 0.05)
			var line: Array[Vector3] = []
			for k in 13:
				var a := TAU * k / 12.0
				line.append(Vector3(sin(a) * 0.17 * (1.0 if cos(a) > -0.2 else 0.62), cos(a) * 0.36, 0))
			PoiProps._rod(b, line, 0.016, OAK, 6)
			for k in 5:
				b.box(Vector3(0, -0.2 + k * 0.1, 0), Vector3(0.29 - 0.03 * absf(k - 3), 0.008, 0.008), P.CREAM)
			for k in 3:
				b.box(Vector3(-0.07 + k * 0.07, 0.02, 0), Vector3(0.008, 0.56, 0.008), P.CREAM)
			b.box(Vector3(0, 0.02, 0.015), Vector3(0.2, 0.07, 0.02), BEAM)
			b.pop()
	b.pop()


# The lodge

static func _hall(b: PoiBuilder, half: float, inner: float, tall: float) -> void:
	var fire := -4.275
	var face := -half * 0.55 + 0.75
	_fireplace(b, face, fire, 2.7, 3.6)
	_on_wall(b, Vector3(face + 0.5, 3.2, fire), 90.0, 0)
	_wood_rack(b, face + 0.3, fire + 2.35, 90.0, 1.2, 6)
	# Seats round the fire.
	Shop._rug(b, Rect2(-2.3, fire - 1.8, 2.9, 3.6), P.RED.darkened(0.15), P.CREAM)
	Shop._sofa(b, 1.1, fire, -90.0, 2.3, P.GREEN.darkened(0.1))
	Shop._sofa(b, -1.1, fire - 2.35, 0.0, 1.05, P.MUSTARD.darkened(0.12))
	Shop._sofa(b, -1.1, fire + 2.35, 180.0, 1.05, P.MUSTARD.darkened(0.12))
	Shop._table(b, -0.75, fire, Vector3(0.7, 0.42, 1.3), OAK)
	In._mug(b, Vector3(-0.7, 0.42, fire + 0.35), P.RED)
	In._mug(b, Vector3(-0.85, 0.42, fire - 0.3), P.CREAM)
	b.box(Vector3(-0.68, 0.43, fire - 0.02), Vector3(0.2, 0.012, 0.28), P.SKY, Basis(Vector3.UP, 0.3))
	# Long tables down the other side.
	for z: float in [-5.3, 5.6]:
		_long_table(b, 5.0, z, 3.6)
		for k in 4:
			var side := 1.0 if k % 2 else -1.0
			var at := Vector3(5.0 + side * 0.26, 0.77, z - 1.2 + (k / 2) * 1.6 + 0.3 * (k % 2))
			In._plate(b, at)
			In._mug(b, at + Vector3(0, 0, 0.26), P.RED if k % 2 else P.NAVY)
		_oil_lamp(b, Vector3(5.0, 0.77, z))
		b.lamp(Vector3(4.6, 1.9, z), 7.0, 0.8, PoiMaterials.WARM, 1.1, 24.0)
	# The desk by the door, with the book and a bell on it.
	b.clad(PoiBuilder.GUESS)
	PoiParts.counter(b, -4.2, 5.2, 3.4, 90, P.GREEN)
	b.clad(Shop.Surface.Kind.PLAIN)
	b.box(Vector3(-4.2, 1.085, 5.7), Vector3(0.32, 0.025, 0.5), P.BRICK_DARK)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(-4.2, 1.1, 5.7 + way * 0.115), Vector3(0.29, 0.012, 0.22), Shop.PAPER)
	b.turned([Vector2(0.06, 0), Vector2(0.055, 0.02), Vector2(0.03, 0.05), Vector2(0.008, 0.055), Vector2(0.008, 0.07), Vector2(0, 0.07)], 12, [P.MUSTARD], Vector3(-4.15, 1.072, 4.9))
	Shop._ledgers(b, -6.75, 5.2, 90.0, 2.4, 1.5, 4)
	In._sign(b, Vector3(-3.6, 2.35, inner - 0.2), 180.0, "FRONT DESK", 2.4, P.GREEN)
	# The back wall.
	Shop._ledgers(b, 0.0, -inner + 0.36, 0.0, 2.2, 2.2, 6)
	Shop._picture(b, Vector3(0.0, 3.35, -inner + 0.2), 0.0, Vector2(2.2, 1.3), 0)
	_on_wall(b, Vector3(-2.2, 2.0, -inner + 0.18), 0.0, 1)
	_on_wall(b, Vector3(4.3, 2.1, -inner + 0.18), 0.0, 1)
	# A canoe up on the beams, and a wheel of lamps over the middle.
	b.push(-2.6, tall * 0.36 + 0.2, 4.7)
	PoiProps.hull_of(b, 4.6, 0.95, 0.42, P.RED, PINE)
	b.pop()
	_chandelier(b, tall * 0.36 - 0.9, tall * 0.36)
	b.lamp(Vector3(face + 1.3, 1.0, fire), 6.5, 0.9, EMBER)


static func _chandelier(b: PoiBuilder, y: float, top: float) -> void:
	PoiProps._hoop(b, Vector3(0, y, 0), 0.95, 0.06, BEAM, Basis.IDENTITY, 20)
	for k in 4:
		b.bar(Vector3(cos(k * PI / 4.0) * 0.95, y, sin(k * PI / 4.0) * 0.95), Vector3(-cos(k * PI / 4.0) * 0.95, y, -sin(k * PI / 4.0) * 0.95), 0.05, 0.05, BEAM)
		var a := k * PI * 0.5
		b.pipe(Vector3(cos(a) * 0.95, y, sin(a) * 0.95), Vector3(0, top + 0.1, 0), 0.012, P.CHARCOAL, 5)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		_oil_lamp(b, Vector3(cos(a) * 0.95, y + 0.05, sin(a) * 0.95))


# The rangers' post

static func _rangers(b: PoiBuilder, half: float, inner: float, tall: float) -> void:
	var face := -half * 0.55 + 0.75
	var fire := -(inner + 0.3) * 0.45
	_fireplace(b, face, fire, 2.0, 2.2)
	_wood_rack(b, face + 0.3, fire + 1.75, 90.0, 0.8, 5)
	Shop._rug(b, Rect2(-1.35, fire - 1.1, 1.9, 2.4), P.GREEN, P.CREAM)
	Shop._sofa(b, 0.9, fire, -90.0, 1.05, P.BRICK)
	# The desk: a radio, papers, and the map of the pass on the wall behind it.
	Shop._table(b, 2.7, 1.0, Vector3(0.8, 0.76, 1.9), OAK)
	_radio(b, Vector3(2.8, 0.76, 0.5), -90.0)
	for k in 3:
		b.box(Vector3(2.6, 0.768 + k * 0.004, 1.2 + k * 0.12), Vector3(0.3, 0.004, 0.22), Shop.PAPER, Basis(Vector3.UP, 0.3 * k))
	_oil_lamp(b, Vector3(2.85, 0.76, 1.7))
	PoiProps.cafe_chair(b, 1.95, 1.0, 90.0, 0.0, P.GREEN)
	_map(b, Vector3(1.0, 2.0, -inner + 0.2), 0.0)
	Shop._ledgers(b, -3.0, 2.6, 90.0, 1.8, 1.5, 9)
	Shop._notices(b, Vector3(-2.6, 1.75, inner - 0.2), 180.0, Vector2(1.5, 0.95))
	_on_wall(b, Vector3(2.5, 1.7, inner - 0.18), 180.0, 1)


static func _radio(b: PoiBuilder, at: Vector3, yaw: float) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.box(Vector3(0, 0.15, 0), Vector3(0.5, 0.3, 0.3), P.SAGE.darkened(0.3))
	b.box(Vector3(-0.1, 0.17, 0.152), Vector3(0.24, 0.18, 0.012), P.CHARCOAL)
	for k in 5:
		b.box(Vector3(-0.1, 0.1 + k * 0.035, 0.16), Vector3(0.21, 0.01, 0.008), P.STEEL)
	for k in 2:
		b.pipe(Vector3(0.15, 0.1 + k * 0.12, 0.15), Vector3(0.15, 0.1 + k * 0.12, 0.185), 0.035, P.CREAM, 10)
	b.pipe(Vector3(0.2, 0.3, -0.1), Vector3(0.26, 0.85, -0.12), 0.006, P.STEEL, 5)
	b.box(Vector3(0.36, 0.03, 0.12), Vector3(0.07, 0.06, 0.13), P.CHARCOAL)
	b.pop()


## The mountains on a wall: forest, a river, the road and a pin.
static func _map(b: PoiBuilder, at: Vector3, yaw: float) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.box(Vector3(0, 0, 0.02), Vector3(1.7, 1.15, 0.04), BEAM)
	b.box(Vector3(0, 0, 0.03), Vector3(1.6, 1.05, 0.04), Color("dfe3c2"))
	for spot: Array in [[-0.5, 0.2, 0.5, 0.4], [0.45, -0.22, 0.6, 0.42], [-0.3, -0.35, 0.4, 0.22]]:
		b.box(Vector3(spot[0], spot[1], 0.045), Vector3(spot[2], spot[3], 0.014), Color("a9c48b"))
	for k in 3:
		var foot := Vector3(0.12 + k * 0.24, 0.14 + 0.06 * (k % 2), 0.053)
		b.face([foot + Vector3(-0.15, 0, 0), foot + Vector3(0.15, 0, 0), foot + Vector3(0, 0.26, 0)], foot - Vector3.BACK, Color("a89f90"))
		b.face([foot + Vector3(-0.055, 0.165, 0.002), foot + Vector3(0.055, 0.165, 0.002), foot + Vector3(0, 0.26, 0.002)], foot - Vector3.BACK, P.WHITE)
	var river: Array[Vector3] = [Vector3(-0.8, -0.1, 0.056), Vector3(-0.4, -0.05, 0.056), Vector3(-0.05, -0.2, 0.056), Vector3(0.1, -0.5, 0.056)]
	var road: Array[Vector3] = [Vector3(-0.8, -0.46, 0.058), Vector3(-0.2, -0.12, 0.058), Vector3(0.2, 0.02, 0.058), Vector3(0.78, 0.0, 0.058)]
	for k in 3:
		b.bar(river[k], river[k + 1], 0.035, 0.006, P.SKY)
		b.bar(road[k], road[k + 1], 0.02, 0.006, P.RED)
	b.box(Vector3(0.36, 0.42, 0.07), Vector3(0.05, 0.05, 0.03), P.RED)
	b.pop()


# A cabin

static func _cabin(b: PoiBuilder, half: float, inner: float, tall: float, roof: Color) -> void:
	var quilt := P.NAVY if roof == P.GREEN else (P.RED if roof == P.BRICK else P.GREEN)
	_bed(b, -half * 0.5 - 0.15, -inner + 1.3, 0.0, 1.35, quilt)
	Shop._picture(b, Vector3(-half * 0.36, 2.0, -inner + 0.2), 0.0, Vector2(0.9, 0.6), 0)
	Shop._rug(b, Rect2(-0.8, -0.95, 1.7, 2.2), quilt.lightened(0.12), P.CREAM)
	# The stove, under the slope of the roof on the other side.
	var x := half * 0.6
	_stove(b, x, -inner * 0.35, -90.0, tall * (1.0 - x / (half + 0.55)))
	_wood_rack(b, x + 0.1, -inner * 0.35 - 1.05, -90.0, 0.6, 4)
	# A table for two, and a kitchen shelf by the door.
	Shop._round_table(b, -half * 0.5, inner * 0.36)
	PoiProps.cafe_chair(b, -half * 0.5, inner * 0.36 - 0.72, 0.0, 0.0, quilt)
	PoiProps.cafe_chair(b, -half * 0.5, inner * 0.36 + 0.72, 180.0, 0.0, quilt)
	Shop._table(b, half * 0.52, inner - 0.5, Vector3(1.3, 0.88, 0.5), OAK)
	b.box(Vector3(half * 0.52, 0.3, inner - 0.5), Vector3(1.2, 0.03, 0.44), OAK)
	for k in 3:
		b.turned([Vector2(0.09, 0), Vector2(0.1, 0.12), Vector2(0.095, 0.12), Vector2(0.09, 0.02), Vector2(0, 0.02)], 12, [[P.RED, P.STEEL, P.CREAM][k]], Vector3(half * 0.52 - 0.36 + k * 0.34, 0.315, inner - 0.5))
	_kettle(b, Vector3(half * 0.52 - 0.4, 0.88, inner - 0.5), P.SKY)
	for k in 3:
		In._mug(b, Vector3(half * 0.52 - 0.02 + k * 0.17, 0.88, inner - 0.48), [P.CREAM, P.RED, P.MUSTARD][k])
	_on_wall(b, Vector3(-half * 0.5, 1.75, inner - 0.18), 180.0, 1)
	_oil_lamp(b, Vector3(half * 0.52 + 0.5, 0.88, inner - 0.5))


# The fire lookout's cab: 4.8 square, glass from y = 0.95

static func lookout(b: PoiBuilder) -> void:
	Shop._begin(b)
	b.push(0, 0.01, 0)  # Clear of the battens on the deck.
	Shop.planks(b, Vector2.ONE * 2.24, PINE)
	b.pop()
	# The firefinder: a sighting ring over a round map on its stand.
	b.push(0.2, 0, -0.3)
	b.solid_box(Vector3(0, 0.5, 0), Vector3(0.7, 1.0, 0.7))
	b.box(Vector3(0, 0.05, 0), Vector3(0.72, 0.1, 0.72), BEAM)
	b.turned([Vector2(0.17, 0.1), Vector2(0.13, 0.2), Vector2(0.13, 0.82), Vector2(0.26, 0.95)], 12, [OAK])
	b.turned([Vector2(0, 0), Vector2(0.52, 0), Vector2(0.52, 0.07), Vector2(0, 0.07)], 24, [P.CHARCOAL], Vector3(0, 0.95, 0))
	b.turned([Vector2(0.44, 0.075), Vector2(0, 0.08)], 24, [Color("dfe3c2")], Vector3(0, 0.95, 0))
	for k in 3:
		PoiProps._hoop(b, Vector3(0, 1.032, 0), 0.12 + k * 0.12, 0.003, P.GREEN, Basis.IDENTITY, 24)
	b.turned([Vector2(0.52, 0.07), Vector2(0.52, 0.13), Vector2(0.45, 0.13), Vector2(0.45, 0.07)], 24, [P.MUSTARD], Vector3(0, 0.95, 0))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(0, 1.18, way * 0.48), Vector3(0.05, 0.24, 0.03), P.MUSTARD)
	b.pipe(Vector3(0, 1.29, -0.48), Vector3(0, 1.29, 0.48), 0.012, P.MUSTARD, 6)
	b.pop()
	_low_bed(b, 1.7, -1.15)
	# A desk in the corner for the radio and the log.
	Shop._table(b, -1.65, -1.7, Vector3(1.1, 0.78, 0.8), OAK)
	_radio(b, Vector3(-1.9, 0.78, -1.85), 40.0)
	b.box(Vector3(-1.4, 0.79, -1.55), Vector3(0.3, 0.02, 0.24), P.CREAM, Basis(Vector3.UP, -0.2))
	PoiProps.cafe_chair(b, -1.5, -0.95, 180.0, 0.0, P.GREEN)
	Shop._rug(b, Rect2(-1.5, 0.35, 1.9, 1.2), P.RED.darkened(0.1), P.CREAM)
	_oil_lamp(b, Vector3(-1.25, 0.78, -1.95))
	# The ranger's footlocker, without its lid, and the brackets for the bar of the door. What moves
	# is in hideouts/lookout_hideout.gd.
	b.solid_box(Vector3(1.98, 0.22, 0.62), Vector3(0.46, 0.44, 1.2))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(1.98 + side * 0.215, 0.23, 0.62), Vector3(0.03, 0.38, 1.2), P.GREEN.darkened(0.25))
		b.box(Vector3(1.98, 0.23, 0.62 + side * 0.585), Vector3(0.4, 0.38, 0.03), P.GREEN.darkened(0.25))
		b.box(Vector3(1.98, 0.02, 0.62 + side * 0.5), Vector3(0.44, 0.05, 0.08), OAK)
	b.box(Vector3(1.98, 0.06, 0.62), Vector3(0.4, 0.03, 1.14), OAK)
	for x: float in [-1.6, -0.3]:
		b.box(Vector3(x, 0.79, 2.19), Vector3(0.07, 0.05, 0.12), P.CHARCOAL)
		b.box(Vector3(x, 0.84, 2.135), Vector3(0.07, 0.12, 0.02), P.CHARCOAL)
	Shop._end(b)


## A narrow bed below the sill, its pillow at -z.
static func _low_bed(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, 0, z)
	b.solid_box(Vector3(0, 0.27, 0), Vector3(0.95, 0.54, 1.95))
	b.box(Vector3(0, 0.2, 0), Vector3(0.95, 0.14, 1.95), OAK)
	for sx: float in [-0.42, 0.42]:
		for sz: float in [-0.92, 0.92]:
			b.box(Vector3(sx, 0.16, sz), Vector3(0.08, 0.32, 0.08), OAK)
	b.box(Vector3(0, 0.36, 0), Vector3(0.9, 0.18, 1.88), LINEN)
	b.box(Vector3(0, 0.4, 0.28), Vector3(0.94, 0.16, 1.34), P.RED)
	for k in 2:
		b.box(Vector3(0, 0.403, 0.05 + k * 0.6), Vector3(0.948, 0.163, 0.1), P.CREAM)
	In._puffed(b, Vector3(0, 0.45, -0.68), Vector3(0.62, 0.14, 0.36), LINEN)
	b.pop()
