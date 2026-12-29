class_name PoiShops
extends RefCounted
## What each shop on a main street sells. PoiKitTown.storefront() draws the shell and the counter
## with its till, and then asks for the inside by the name over the door. The town hall and the
## desert trading post are here too.
##
## The front is +z and the floor y = 0. A lane from the door to the counter stays clear, and so do
## the lockers, safes and tills that spots.gd and cash_spots.gd stand in here. Shelves that hid the
## boarded back door before still do.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")
const Tier := PoiBuilder.Tier
const In := preload("res://scripts/world_gen/poi/poi_insides.gd")
const PALE := Color("ece4d2")
const OAK := Color("b07a45")
const WALNUT := Color("7a5233")
const CRUST := Color("cf8d43")
const PAPER := Color("f3ecd9")
const ICE := Color("dcedf2")
const LYING := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))  # turned() along x.


static func fit(b: PoiBuilder, title: String, wide: float, deep: float, sides: Array, accent: Color) -> void:
	var half := Vector2(wide, deep) * 0.5 - Vector2.ONE * PoiParts.WALL
	match title:
		"HARDWARE", "MESA PARTS": _hardware(b, wide, deep, half, sides, accent)
		"GRAND HOTEL": _hotel(b, wide, deep, half, sides, accent)
		"BAKERY": _bakery(b, wide, deep, half, sides, accent)
		"POST OFFICE": _post_office(b, wide, deep, half, sides, accent)
		"HARBOR OFFICE": _harbor_office(b, wide, deep, half, sides, accent)
		"FISH MARKET": _fish_market(b, wide, deep, half, sides, accent)
		"CLINIC": _clinic(b, wide, deep, half, sides, accent)
		_: _general_store(b, wide, deep, half, sides, accent)


# Shared pieces

static func _begin(b: PoiBuilder) -> void:
	b.hold(Tier.DETAIL)
	b.shaded(false)
	b.clad(Surface.Kind.PLAIN)


static func _end(b: PoiBuilder) -> void:
	b.clad(PoiBuilder.GUESS)
	b.shaded(true)
	b.release()


static func _shelves(b: PoiBuilder, wide: float, deep: float) -> void:
	PoiParts.shelves(b, wide * 0.24, -deep * 0.5 + 0.7, wide * 0.42)
	PoiParts.shelves(b, -wide * 0.5 + 0.7, 1.0, 4.0, 90)
	PoiParts.shelves(b, wide * 0.5 - 0.7, 0.6, 5.0, -90)


## Floorboards along x, in a few shades.
static func planks(b: PoiBuilder, half: Vector2, tint: Color) -> void:
	In._sheet(b, Rect2(-half, half * 2.0), 0.008, tint.darkened(0.45))
	var rows := roundi(half.y * 2.0 / 0.2)
	var each := half.y * 2.0 / rows
	for row in rows:
		var x := -half.x
		var k := 0
		while x < half.x - 0.05:
			var next := minf(x + 1.7 + 0.4 * ((row * 7 + k * 5) % 6), half.x)
			In._sheet(b, Rect2(x, -half.y + row * each, next - x, each).grow(-0.003), 0.013, tint.darkened(0.035 * ((row * 5 + k * 3) % 5)))
			x = next
			k += 1


## Panelling to `high`, plain paint over it and a cornice.
static func _dress(b: PoiBuilder, wide: float, deep: float, sides: Array, high: float, low: Color, trim: Color, up: Color, top := 3.45) -> void:
	In.line_walls(b, wide, deep, sides, [[0.0, 0.14, 0.05, trim], [0.14, high, 0.03, low], [high, high + 0.07, 0.055, trim], [high + 0.07, top - 0.1, 0.02, up], [top - 0.1, top, 0.07, trim]])


## A plain table. Solid.
static func _table(b: PoiBuilder, x: float, z: float, size: Vector3, tint: Color, yaw := 0.0) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, size.y * 0.5, 0), size)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			b.box(Vector3(sx * (size.x * 0.5 - 0.06), size.y * 0.5 - 0.02, sz * (size.z * 0.5 - 0.06)), Vector3(0.07, size.y - 0.04, 0.07), tint.darkened(0.15))
	b.box(Vector3(0, size.y - 0.09, 0), Vector3(size.x - 0.1, 0.09, size.z - 0.1), tint.darkened(0.08))
	b.box(Vector3(0, size.y - 0.02, 0), Vector3(size.x, 0.04, size.z), tint)
	b.pop()


## A lit shade on a cord from the ceiling at `top`. `y` is its rim.
static func pendant(b: PoiBuilder, x: float, z: float, y: float, top: float, tint: Color) -> void:
	_begin(b)
	var at := Vector3(x, y, z)
	b.pipe(at + Vector3(0, 0.2, 0), Vector3(x, top, z), 0.01, P.CHARCOAL, 6)
	b.turned([Vector2(0.06, 0), Vector2(0.06, 0.03), Vector2(0, 0.03)], 12, [P.CHARCOAL], Vector3(x, top - 0.03, z))
	b.turned([Vector2(0.27, 0), Vector2(0.27, 0.02), Vector2(0.17, 0.13), Vector2(0.05, 0.19), Vector2(0.03, 0.24), Vector2(0, 0.24)], 18, [tint], at)
	b.turned([Vector2(0.04, 0.17), Vector2(0.16, 0.115), Vector2(0.262, 0.0)], 18, [P.CREAM], at)
	b.skin = PoiMaterials.Coat.GLOW
	b.turned([Vector2(0, -0.03), Vector2(0.05, -0.01), Vector2(0.065, 0.045), Vector2(0.03, 0.12)], 12, [P.WARM], at)
	b.skin = PoiMaterials.Coat.MATTE
	_end(b)


static func _rug(b: PoiBuilder, area: Rect2, tint: Color, band: Color) -> void:
	In._sheet(b, area, 0.018, tint)
	In._sheet(b, area.grow(-0.12), 0.022, band)
	In._sheet(b, area.grow(-0.2), 0.026, tint)
	var mid := area.get_center()
	for k in 3:
		var part := area.size * (0.36 - k * 0.11)
		In._sheet(b, Rect2(mid - part * 0.5, part), 0.03 + k * 0.004, band if k % 2 == 0 else tint.darkened(0.2))


## A framed picture on a wall: hills under a sky, or somebody's portrait.
static func _picture(b: PoiBuilder, at: Vector3, yaw: float, size: Vector2, kind: int) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.box(Vector3(0, 0, 0.02), Vector3(size.x, size.y, 0.04), P.MUSTARD.darkened(0.25))
	var s := size - Vector2.ONE * 0.12
	if kind == 0:
		b.box(Vector3(0, 0, 0.03), Vector3(s.x, s.y, 0.03), P.SKY.lightened(0.35))
		b.box(Vector3(0, -s.y * 0.3, 0.035), Vector3(s.x, s.y * 0.4, 0.03), P.GREEN)
		b.box(Vector3(s.x * 0.18, -s.y * 0.06, 0.033), Vector3(s.x * 0.5, s.y * 0.2, 0.03), P.SAGE)
		b.box(Vector3(-s.x * 0.25, s.y * 0.24, 0.035), Vector3(0.09, 0.09, 0.03), P.MUSTARD)
	else:
		b.box(Vector3(0, 0, 0.03), Vector3(s.x, s.y, 0.03), P.GREEN.darkened(0.35))
		b.box(Vector3(0, -s.y * 0.34, 0.035), Vector3(s.x * 0.62, s.y * 0.32, 0.03), P.NAVY if kind == 1 else P.BRICK_DARK)
		b.box(Vector3(0, s.y * 0.02, 0.037), Vector3(s.x * 0.28, s.y * 0.32, 0.03), Color("d9a37c"))
		b.box(Vector3(0, s.y * 0.2, 0.04), Vector3(s.x * 0.32, s.y * 0.1, 0.03), P.CHARCOAL if kind == 1 else P.WHITE)
	b.pop()


## Notes pinned to a cork board.
static func _notices(b: PoiBuilder, at: Vector3, yaw: float, size: Vector2) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.box(Vector3(0, 0, 0.02), Vector3(size.x, size.y, 0.04), WALNUT)
	b.box(Vector3(0, 0, 0.03), Vector3(size.x - 0.08, size.y - 0.08, 0.03), Color("c79a63"))
	var tints: Array[Color] = [PAPER, P.MUSTARD, PAPER, P.SKY.lightened(0.4), PAPER, P.RED.lightened(0.3)]
	var across := maxi(int(size.x / 0.34), 1)
	for k in across * 2:
		var spot := Vector3(((k % across) + 0.5) / across * (size.x - 0.12) - size.x * 0.5 + 0.06, (0.25 - 0.5 * (k / across)) * (size.y - 0.1), 0.048)
		b.box(spot, Vector3(0.2 + 0.03 * (k % 3), 0.27 - 0.03 * (k % 2), 0.004), tints[(k * 5) % 6], Basis(Vector3.BACK, 0.05 * (k % 5 - 2)))
		b.box(spot + Vector3(0, 0.1, 0.006), Vector3(0.022, 0.022, 0.012), P.RED)
	b.pop()


## A leafy plant in a pot. 1.5 tall.
static func _palm(b: PoiBuilder, x: float, z: float, pot: Color) -> void:
	b.push(x, 0, z)
	b.solid_box(Vector3(0, 0.25, 0), Vector3(0.5, 0.5, 0.5))
	b.turned([Vector2(0.19, 0), Vector2(0.26, 0.4), Vector2(0.29, 0.42), Vector2(0.29, 0.48), Vector2(0.24, 0.48), Vector2(0.23, 0.42), Vector2(0, 0.42)], 14, [pot, pot, pot, pot, pot, P.SOIL])
	for k in 9:
		var a := TAU * k / 9.0 + 0.2
		var out := Vector3(cos(a), 0, sin(a))
		var across := Vector3(-sin(a), 0, cos(a)) * 0.075
		var high := 1.35 - 0.16 * (k % 3)
		var line: Array[Vector3] = [Vector3(0, 0.42, 0), out * 0.16 + Vector3.UP * high * 0.8, out * 0.42 + Vector3.UP * high, out * 0.66 + Vector3.UP * (high - 0.24)]
		var tint := P.LEAF.darkened(0.12 * (k % 3))
		for part in 3:
			var w0 := across * ([0.15, 1.0, 0.9][part] as float)
			var w1 := across * ([1.0, 0.9, 0.05][part] as float)
			for way: float in [-6.0, 6.0]:
				b.face([line[part] - w0, line[part] + w0, line[part + 1] + w1, line[part + 1] - w1], (line[part] + line[part + 1]) * 0.5 + Vector3.UP * way + out * way, tint)
	b.pop()


## An upholstered seat, `wide` over its arms, facing +z.
static func _sofa(b: PoiBuilder, x: float, z: float, yaw: float, wide: float, tint: Color) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.24, 0), Vector3(wide, 0.48, 0.84))
	b.solid_box(Vector3(0, 0.55, -0.33), Vector3(wide, 0.7, 0.2))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-0.34, 0.34]:
			b.box(Vector3(sx * (wide * 0.5 - 0.08), 0.05, sz), Vector3(0.06, 0.1, 0.06), WALNUT)
		b.box(Vector3(sx * (wide * 0.5 - 0.09), 0.34, 0.01), Vector3(0.18, 0.5, 0.8), tint)
		b.pipe(Vector3(sx * (wide * 0.5 - 0.09), 0.59, -0.38), Vector3(sx * (wide * 0.5 - 0.09), 0.59, 0.42), 0.1, tint, 10)
	b.box(Vector3(0, 0.2, 0.0), Vector3(wide - 0.3, 0.2, 0.78), tint.darkened(0.12))
	b.box(Vector3(0, 0.56, -0.34), Vector3(wide - 0.3, 0.6, 0.16), tint)
	b.pipe(Vector3(-wide * 0.5 + 0.12, 0.88, -0.34), Vector3(wide * 0.5 - 0.12, 0.88, -0.34), 0.09, tint, 10)
	var count := maxi(roundi((wide - 0.36) / 0.68), 1)
	var each := (wide - 0.38) / count
	for k in count:
		var mid := (k + 0.5) * each - (wide - 0.38) * 0.5
		b.box(Vector3(mid, 0.37, 0.06), Vector3(each - 0.02, 0.15, 0.68), tint.lightened(0.07))
		b.box(Vector3(mid, 0.62, -0.23), Vector3(each - 0.03, 0.36, 0.1), tint.lightened(0.07), Basis(Vector3.RIGHT, -0.16))
	b.pop()


## A rope between brass posts, for people to queue along.
static func _queue(b: PoiBuilder, spots: Array[Vector2], tint: Color) -> void:
	for k in spots.size():
		var foot := Vector3(spots[k].x, 0, spots[k].y)
		b.turned([Vector2(0.16, 0), Vector2(0.15, 0.025), Vector2(0.03, 0.05), Vector2(0.022, 0.9), Vector2(0.04, 0.94), Vector2(0, 0.98)], 12, [P.MUSTARD], foot)
		b.solid_box(foot + Vector3.UP * 0.48, Vector3(0.12, 0.96, 0.12))
		if k == 0:
			continue
		var from := Vector3(spots[k - 1].x, 0.86, spots[k - 1].y)
		var last := from
		for part in range(1, 7):
			var next := from.lerp(foot + Vector3.UP * 0.86, part / 6.0) + Vector3.DOWN * 0.22 * sin(PI * part / 6.0)
			b.pipe(last, next, 0.02, tint, 7)
			last = next


static func _books(b: PoiBuilder, from: Vector3, wide: float, dice: int) -> void:
	var tints: Array[Color] = [P.BRICK, P.NAVY, P.GREEN, P.MUSTARD, P.BRICK_DARK, P.CREAM]
	var x := 0.0
	while x < wide - 0.09:
		dice += 1
		if dice % 11 == 0:
			x += 0.16
			continue
		var thick := 0.05 + 0.012 * (dice % 4)
		var tall := 0.25 + 0.025 * ((dice * 3) % 4)
		b.box(from + Vector3(x + thick * 0.5, tall * 0.5, 0), Vector3(thick - 0.004, tall, 0.2), tints[(dice * 7) % 6])
		b.box(from + Vector3(x + thick * 0.5, tall * 0.72, 0.001), Vector3(thick - 0.003, 0.03, 0.201), P.CREAM)
		x += thick


## A tall open bookcase with its back at z = -0.17.
static func _ledgers(b: PoiBuilder, x: float, z: float, yaw: float, wide: float, tall: float, dice: int) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, tall * 0.5, 0), Vector3(wide, tall, 0.34))
	b.box(Vector3(0, tall * 0.5, -0.155), Vector3(wide, tall, 0.03), WALNUT.darkened(0.15))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * (wide * 0.5 - 0.025), tall * 0.5, 0), Vector3(0.05, tall, 0.34), WALNUT)
	b.box(Vector3(0, tall + 0.03, 0), Vector3(wide + 0.1, 0.07, 0.4), WALNUT)
	var rows := int((tall - 0.1) / 0.42)
	for k in rows:
		var y := 0.1 + k * (tall - 0.1) / rows
		b.box(Vector3(0, y, 0), Vector3(wide - 0.08, 0.03, 0.32), WALNUT)
		_books(b, Vector3(-wide * 0.5 + 0.07, y + 0.016, 0.02), wide - 0.14, dice + k * 5)
	b.pop()


# General store

static func _general_store(b: PoiBuilder, wide: float, deep: float, half: Vector2, sides: Array, accent: Color) -> void:
	_shelves(b, wide, deep)
	_begin(b)
	planks(b, half, OAK)
	_dress(b, wide, deep, sides, 0.9, accent, P.WHITE, PALE)
	In._sign(b, Vector3(wide * 0.24, 2.62, -half.y + 0.02), 0.0, "GROCERIES", 2.6, accent)
	In._sign(b, Vector3(half.x - 0.02, 2.75, 1.2), -90.0, "HOUSEHOLD", 2.6, accent)
	# Apples, carrots and pumpkins on two tables, and more in the window.
	for side: float in [-1.0, 1.0]:
		_table(b, side * 2.55, 1.0, Vector3(0.9, 0.62, 1.9), OAK)
		for k in 2:
			PoiProps.produce_crate(b, side * 2.55, 0.52 + k * 0.96, 90.0, 0.62, (k + (1 if side > 0.0 else 0)) % 3)
	_table(b, -3.7, half.y - 0.5, Vector3(2.2, 0.5, 0.7), WALNUT)
	for k in 2:
		PoiProps.produce_crate(b, -4.25 + k * 1.1, half.y - 0.5, 0.0, 0.5, k * 2)
	# Tins built up into a tower.
	b.push(3.4, 0, half.y - 0.6)
	b.solid_box(Vector3(0, 0.45, 0), Vector3(0.9, 0.9, 0.6))
	b.box(Vector3(0, 0.12, 0), Vector3(1.1, 0.24, 0.6), P.WHITE)
	for up in 5:
		for k in 7 - up:
			b.turned([Vector2(0.068, 0), Vector2(0.066, 0.03), Vector2(0.066, 0.12), Vector2(0.068, 0.15), Vector2(0, 0.145)], 10, [P.STEEL, P.RED, P.STEEL], Vector3((k - (6 - up) * 0.5) * 0.145, 0.24 + up * 0.151, 0))
	b.pop()
	_end(b)


# Hardware

static func _hardware(b: PoiBuilder, wide: float, deep: float, half: Vector2, sides: Array, accent: Color) -> void:
	_begin(b)
	planks(b, half, WALNUT.lightened(0.1))
	_dress(b, wide, deep, sides, 0.9, OAK, WALNUT, PALE)
	_paint_shelf(b, wide * 0.24, -deep * 0.5 + 0.62, wide * 0.42)
	In._sign(b, Vector3(wide * 0.24, 2.7, -half.y + 0.02), 0.0, "PAINT", 1.8, accent)
	In._sign(b, Vector3(half.x - 0.02, 2.75, 1.6), -90.0, "TOOLS", 1.8, accent)
	In._sign(b, Vector3(-half.x + 0.02, 2.95, 0.6), 90.0, "LUMBER", 1.8, accent)
	In._workbench(b, half.x - 0.42, 1.6, -90.0)
	# Boards on end, each length in its own stall.
	b.push(-half.x + 0.34, 0, 0.6, 90)
	b.solid_box(Vector3(0, 1.2, 0), Vector3(3.0, 2.4, 0.6))
	for k in 5:
		b.box(Vector3(-1.5 + k * 0.75, 0.62, 0.0), Vector3(0.05, 1.24, 0.6), WALNUT)
	b.box(Vector3(0, 1.0, 0.29), Vector3(3.05, 0.09, 0.04), WALNUT)
	b.box(Vector3(0, 0.06, 0), Vector3(3.0, 0.12, 0.6), WALNUT)
	for k in 4:
		var tall := 2.45 - 0.2 * k
		for n in 6 - k % 2:
			var lean := Basis(Vector3.RIGHT, -0.05 - 0.02 * (n / 3))
			b.box(Vector3(-1.2 + k * 0.75 + (n % 3) * 0.17 - 0.06, 0.12 + tall * 0.5 - 0.04 * (n % 2), 0.12 - 0.1 * (n / 3)), Vector3(0.15, tall - 0.08 * (n % 3), 0.045), [OAK, PALE.darkened(0.12), P.TIMBER_LIGHT, OAK.darkened(0.12)][k], lean)
	b.pop()
	# Kegs of nails, open, and rope.
	for k in 3:
		_keg(b, Vector3(2.0 + 0.62 * (k % 2), 0, 0.7 + 0.5 * k), k)
	for k in 3:
		for up in 4 - k:
			PoiProps._hoop(b, Vector3(-2.3, 0.05 + up * 0.09, 0.3 + k * 0.62), 0.21, 0.048, [PoiProps.ROPE, P.SKY, P.ORANGE][k], Basis.IDENTITY, 14)
	b.solid_box(Vector3(-2.3, 0.15, 0.9), Vector3(0.5, 0.3, 1.7))
	PoiProps.wheelbarrow(b, -2.9, half.y - 0.7, 70.0, 0.0)
	In.pallet(b, Vector3(3.1, 0, half.y - 0.75))
	In._sacks(b, Vector3(3.1, 0.145, half.y - 0.75), 3)
	_end(b)


static func _keg(b: PoiBuilder, foot: Vector3, kind: int) -> void:
	b.turned([Vector2(0.17, 0), Vector2(0.21, 0.24), Vector2(0.18, 0.52), Vector2(0.155, 0.52), Vector2(0.165, 0.44)], 14, [P.TIMBER_LIGHT], foot)
	for y: float in [0.1, 0.4]:
		b.turned([Vector2(0.2, y - 0.02), Vector2(0.206, y + 0.02)], 14, [P.STEEL_DARK], foot)
	b.turned([Vector2(0.165, 0.44), Vector2(0.08, 0.475), Vector2(0, 0.48)], 14, [[P.STEEL_DARK, P.STEEL, P.RUST][kind]], foot)
	for k in 9:
		var a := k * 2.4
		b.bar(foot + Vector3(cos(a) * 0.1, 0.47, sin(a) * 0.1), foot + Vector3(cos(a + 1.0) * 0.06, 0.5, sin(a + 1.0) * 0.06), 0.008, 0.008, P.STEEL)
	b.solid_box(foot + Vector3.UP * 0.26, Vector3(0.38, 0.52, 0.38))


## Tins of paint with a dab of the color on each label, and a card of every shade over them.
static func _paint_shelf(b: PoiBuilder, x: float, z: float, wide: float) -> void:
	b.push(x, 0, z)
	b.solid_box(Vector3(0, 0.95, 0), Vector3(wide, 1.9, 0.5))
	b.box(Vector3(0, 0.95, -0.23), Vector3(wide, 1.9, 0.03), PALE.darkened(0.12))
	for side: float in [-1.0, 0.0, 1.0]:
		b.box(Vector3(side * (wide * 0.5 - 0.03), 0.95, 0), Vector3(0.06, 1.9, 0.48), WALNUT)
	var tints: Array[Color] = [P.RED, P.ORANGE, P.MUSTARD, P.LEAF, P.GREEN, P.TEAL, P.SKY, P.NAVY, P.BRICK, P.SAGE, P.WHITE, P.CHARCOAL]
	for row in 4:
		var y := 0.1 + row * 0.45
		b.box(Vector3(0, y, 0), Vector3(wide - 0.08, 0.035, 0.46), WALNUT)
		var count := int((wide - 0.3) / 0.24)
		for k in count:
			var mid := Vector3((k + 0.5) / count * (wide - 0.24) - wide * 0.5 + 0.12, y + 0.018, 0.08)
			if (k * 3 + row * 5) % 9 == 0 or absf(mid.x) < 0.12:
				continue
			var tint := tints[(k + row * 4) % 12]
			for up in 2 if (k + row) % 3 == 0 else 1:
				var foot := mid + Vector3.UP * up * 0.195
				b.turned([Vector2(0.094, 0), Vector2(0.09, 0.012), Vector2(0.09, 0.17), Vector2(0.095, 0.178), Vector2(0.095, 0.19), Vector2(0.075, 0.182), Vector2(0, 0.182)], 12, [P.STEEL, P.STEEL, P.STEEL, P.STEEL, P.STEEL, tint], foot)
				b.turned([Vector2(0.0915, 0.035), Vector2(0.0915, 0.14)], 12, [tint], foot)
	b.pop()


# Hotel

static func _hotel(b: PoiBuilder, wide: float, deep: float, half: Vector2, sides: Array, accent: Color) -> void:
	_begin(b)
	planks(b, half, WALNUT)
	_dress(b, wide, deep, sides, 0.95, OAK.darkened(0.1), WALNUT, Color("d8b56a"))
	# Where the keys hang: one for every room, most of them still here.
	b.push(-2.6, 1.95, -half.y, 0)
	b.box(Vector3(0, 0, 0.03), Vector3(2.5, 1.3, 0.06), WALNUT)
	for row in 4:
		for k in 8:
			var spot := Vector3(-1.05 + k * 0.3, 0.44 - row * 0.3, 0.06)
			b.box(spot, Vector3(0.24, 0.24, 0.02), OAK)
			b.box(spot + Vector3(0, 0.075, 0.015), Vector3(0.05, 0.015, 0.04), P.MUSTARD)
			if (k * 3 + row * 7) % 5 != 1:
				b.box(spot + Vector3(0, 0.02, 0.03), Vector3(0.012, 0.11, 0.008), P.MUSTARD)
				b.box(spot + Vector3(0, -0.055, 0.03), Vector3(0.06, 0.07, 0.012), accent)
	b.pop()
	In._sign(b, Vector3(-2.6, 2.95, -half.y + 0.02), 0.0, "RECEPTION", 2.5, accent)
	# A bell and the guest book on the desk.
	b.turned([Vector2(0.06, 0), Vector2(0.055, 0.02), Vector2(0.03, 0.05), Vector2(0.008, 0.055), Vector2(0.008, 0.07), Vector2(0, 0.07)], 12, [P.MUSTARD], Vector3(-1.2, 1.072, -2.95))
	b.box(Vector3(-1.9, 1.085, -2.95), Vector3(0.5, 0.025, 0.32), P.BRICK_DARK)
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(-1.9 + way * 0.115, 1.1, -2.95), Vector3(0.22, 0.012, 0.29), PAPER)
	_rug(b, Rect2(-0.9, -1.9, 1.8, half.y + 1.6), accent.darkened(0.1), P.MUSTARD)
	# Somewhere to wait on each side of the way in.
	_rug(b, Rect2(1.7, -0.9, 3.6, 3.6), P.NAVY, P.MUSTARD)
	_sofa(b, half.x - 0.62, 0.9, -90.0, 2.0, accent)
	_sofa(b, 3.4, -1.0, 0.0, 0.98, P.GREEN)
	_sofa(b, 3.4, 2.8, 180.0, 0.98, P.GREEN)
	_table(b, 3.5, 0.9, Vector3(0.7, 0.42, 1.1), WALNUT)
	b.box(Vector3(3.45, 0.43, 0.7), Vector3(0.22, 0.012, 0.3), P.SKY, Basis(Vector3.UP, 0.3))
	b.box(Vector3(3.52, 0.442, 0.72), Vector3(0.22, 0.012, 0.3), P.RED, Basis(Vector3.UP, -0.2))
	In._mug(b, Vector3(3.6, 0.42, 1.15), P.WHITE)
	_sofa(b, -half.x + 0.62, 0.0, 90.0, 2.0, accent)
	_table(b, -half.x + 0.5, 1.45, Vector3(0.5, 0.55, 0.5), WALNUT)
	b.turned([Vector2(0.09, 0), Vector2(0.11, 0.12), Vector2(0.06, 0.24), Vector2(0.075, 0.28)], 12, [P.TEAL], Vector3(-half.x + 0.5, 0.55, 1.45))
	for spot: Vector2 in [Vector2(half.x - 0.5, half.y - 0.55), Vector2(-half.x + 0.5, half.y - 0.55), Vector2(1.5, -half.y + 0.5)]:
		_palm(b, spot.x, spot.y, P.BRICK)
	_picture(b, Vector3(half.x, 2.1, 0.9), -90.0, Vector2(1.3, 0.85), 0)
	_picture(b, Vector3(-half.x, 2.1, 0.0), 90.0, Vector2(1.3, 0.85), 0)
	_picture(b, Vector3(1.55, 2.1, -half.y), 0.0, Vector2(0.7, 0.9), 2)
	_picture(b, Vector3(4.65, 2.1, -half.y), 0.0, Vector2(0.7, 0.9), 1)
	_end(b)


# Bakery

static func _bakery(b: PoiBuilder, wide: float, deep: float, half: Vector2, sides: Array, accent: Color) -> void:
	_begin(b)
	In.tiles(b, Rect2(-half, half * 2.0), 0.5, PALE, Color("a9c6d0"))
	_dress(b, wide, deep, sides, 0.95, P.WHITE, P.SKY, PALE)
	# The oven: brick with an arched mouth, and loaves on its stone.
	b.push(wide * 0.24, 0, -half.y + 0.75)
	var brick := b.clad(Surface.Kind.BRICK)
	for side: float in [-1.0, 1.0]:
		b.block(Vector3(side * 1.05, 1.1, 0), Vector3(1.0, 2.2, 1.5), P.BRICK)
	b.block(Vector3(0, 0.42, 0), Vector3(1.12, 0.84, 1.5), P.BRICK)
	b.block(Vector3(0, 1.95, 0), Vector3(1.12, 0.5, 1.5), P.BRICK)
	b.box(Vector3(0, 2.85, -0.2), Vector3(1.0, 1.25, 0.9), P.BRICK)
	# The brick over the arch, in narrow courses that follow its curve.
	for k in 10:
		var x := -0.504 + k * 0.112
		var low := 1.2 + 0.46 * sqrt(1.0 - pow(minf(absf(x) + 0.04, 0.55) / 0.56, 2.0))
		b.box(Vector3(x, (low + 1.71) * 0.5, 0.6), Vector3(0.114, 1.71 - low, 0.296), P.BRICK)
	b.clad(brick)
	b.block(Vector3(0, 1.25, -0.68), Vector3(1.12, 0.9, 0.12), P.CHARCOAL)
	b.box(Vector3(0, 2.23, 0.03), Vector3(3.2, 0.08, 1.56), P.STONE_LIGHT)
	b.box(Vector3(0, 0.86, 0.42), Vector3(1.2, 0.05, 0.8), P.STONE_LIGHT)
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.62, 1.02, 0.765), Vector3(0.16, 0.3, 0.05), P.STONE_LIGHT)
	for k in 11:
		var a := PI * k / 10.0
		b.box(Vector3(cos(a) * 0.62, 1.2 + sin(a) * 0.52, 0.765), Vector3(0.16, 0.17, 0.05), P.STONE_LIGHT, Basis(Vector3.BACK, a))
	for k in 3:
		_loaf(b, Vector3(-0.3 + k * 0.3, 0.885, 0.3 - 0.14 * (k % 2)), 0.25, 90.0)
	b.pop()
	b.bar(Vector3(wide * 0.24 + 1.72, 0.05, -half.y + 0.9), Vector3(wide * 0.24 + 1.68, 1.9, -half.y + 0.35), 0.035, 0.035, OAK)
	b.box(Vector3(wide * 0.24 + 1.675, 2.05, -half.y + 0.31), Vector3(0.3, 0.36, 0.02), OAK)
	# Flour behind the counter.
	In.pallet(b, Vector3(-0.9, 0, -half.y + 0.55))
	In._sacks(b, Vector3(-0.9, 0.145, -half.y + 0.55), 2)
	_bread_rack(b, -half.x + 0.36, 0.2, 90.0, 3.0)
	In._sign(b, Vector3(-half.x + 0.02, 2.85, 0.2), 90.0, "FRESH BREAD", 2.8, accent)
	_cakes(b, Vector3(-1.5, 1.072, -3.05))
	# Tables by the right-hand wall.
	for z: float in [-0.4, 2.0]:
		_round_table(b, half.x - 1.15, z)
		PoiProps.cafe_chair(b, half.x - 1.15, z - 0.72, 0.0, 0.0, accent)
		PoiProps.cafe_chair(b, half.x - 1.15, z + 0.72, 180.0, 0.0, accent)
	_picture(b, Vector3(half.x, 2.0, 0.8), -90.0, Vector2(1.2, 0.8), 0)
	# The window: long loaves standing in baskets, round ones on a table.
	_table(b, -3.5, half.y - 0.5, Vector3(2.2, 0.55, 0.7), OAK)
	for k in 8:
		_loaf(b, Vector3(-4.35 + (k % 4) * 0.55, 0.55, half.y - 0.64 + 0.3 * (k / 4)), 0.24, 20.0 * k)
	for x: float in [2.6, 3.3, 4.0]:
		_basket(b, Vector3(x, 0, half.y - 0.55), 0.24, 0.42)
		for k in 6:
			var a := k * TAU / 6.0
			var lean := Basis(Vector3(sin(a), 0, -cos(a)), 0.14)
			b.turned([Vector2(0, 0), Vector2(0.036, 0.05), Vector2(0.042, 0.35), Vector2(0.034, 0.66), Vector2(0, 0.72)], 8, [CRUST.darkened(0.08 * (k % 3))], Vector3(x + cos(a) * 0.1, 0.12, half.y - 0.55 + sin(a) * 0.1), lean)
	_end(b)


static func _basket(b: PoiBuilder, foot: Vector3, radius: float, tall: float) -> void:
	b.turned([Vector2(radius * 0.8, 0), Vector2(radius, tall), Vector2(radius * 0.92, tall), Vector2(radius * 0.74, 0.03), Vector2(0, 0.03)], 14, [P.TIMBER_LIGHT], foot)
	for up in 3:
		PoiProps._hoop(b, foot + Vector3.UP * (0.06 + up * (tall - 0.06) * 0.5), radius * (0.82 + 0.09 * up), 0.016, OAK.darkened(0.15), Basis.IDENTITY, 14)
	b.solid_box(foot + Vector3.UP * tall * 0.5, Vector3(radius * 1.7, tall, radius * 1.7))


## A loaf lying down, scored across its top.
static func _loaf(b: PoiBuilder, foot: Vector3, long: float, yaw: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	var r := long * 0.3
	b.turned([Vector2(0, -long * 0.5), Vector2(r * 0.7, -long * 0.42), Vector2(r, -long * 0.15), Vector2(r, long * 0.15), Vector2(r * 0.7, long * 0.42), Vector2(0, long * 0.5)], 10, [CRUST], foot + Vector3.UP * r * 0.72, turn * LYING)
	for k in 3:
		b.box(foot + turn * Vector3((k - 1) * long * 0.22, r * 1.69, 0), Vector3(0.018, 0.014, r * 0.9), PALE, turn * Basis(Vector3.UP, 0.4))


static func _bread_rack(b: PoiBuilder, x: float, z: float, yaw: float, wide: float) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 1.0, 0), Vector3(wide, 2.0, 0.62))
	for side: float in [-1.0, 0.0, 1.0]:
		b.box(Vector3(side * (wide * 0.5 - 0.03), 1.0, -0.02), Vector3(0.06, 2.0, 0.56), OAK)
	b.box(Vector3(0, 1.0, -0.29), Vector3(wide, 2.0, 0.03), OAK.darkened(0.1))
	b.box(Vector3(0, 2.02, 0), Vector3(wide + 0.08, 0.06, 0.66), OAK)
	var lean := Basis(Vector3.RIGHT, 0.24)
	for row in 4:
		var mid := Vector3(0, 0.3 + row * 0.44, 0)
		b.box(mid, Vector3(wide - 0.08, 0.025, 0.54), OAK, lean)
		b.box(mid + lean * Vector3(0, 0.03, 0.27), Vector3(wide - 0.08, 0.08, 0.02), OAK.lightened(0.1), lean)
		var count := int(wide / 0.3)
		for k in count:
			var at := Vector3((k + 0.5) / count * (wide - 0.2) - wide * 0.5 + 0.1, 0.012, 0.1)
			if (k + row * 3) % 7 == 3 or absf(at.x) < 0.14:
				continue
			for back in 2:
				var foot := mid + lean * (at + Vector3(0, 0, -0.24 * back))
				if row % 2 == 0:
					_loaf(b, foot, 0.24, 90.0)
				else:
					b.turned([Vector2(0.085, 0), Vector2(0.1, 0.035), Vector2(0.075, 0.085), Vector2(0, 0.1)], 10, [CRUST.darkened(0.12 * (k % 2))], foot)
	b.pop()


## Cakes on stands.
static func _cakes(b: PoiBuilder, at: Vector3) -> void:
	for k in 3:
		var foot := at + Vector3(-0.42 + k * 0.42, 0, 0)
		var tall := 0.1 + 0.06 * (k % 2)
		b.turned([Vector2(0.09, 0), Vector2(0.02, 0.03), Vector2(0.02, tall), Vector2(0.17, tall + 0.01), Vector2(0.17, tall + 0.022), Vector2(0, tall + 0.022)], 16, [P.WHITE], foot)
		var top := foot + Vector3.UP * (tall + 0.022)
		b.turned([Vector2(0.13, 0), Vector2(0.13, 0.09), Vector2(0.11, 0.105), Vector2(0, 0.105)], 16, [[Color("e9a7b4"), Color("6b3d25"), P.CREAM][k]], top)
		for n in 7:
			b.turned([Vector2(0.016, 0), Vector2(0.018, 0.016), Vector2(0, 0.03)], 6, [[P.RED, P.WHITE, P.ORANGE][k]], top + Vector3(cos(TAU * n / 7.0) * 0.09, 0.103, sin(TAU * n / 7.0) * 0.09))


static func _round_table(b: PoiBuilder, x: float, z: float) -> void:
	var foot := Vector3(x, 0, z)
	b.turned([Vector2(0.24, 0), Vector2(0.24, 0.03), Vector2(0.05, 0.07), Vector2(0.035, 0.12), Vector2(0.035, 0.7)], 14, [P.CHARCOAL], foot)
	b.turned([Vector2(0, 0.7), Vector2(0.38, 0.7), Vector2(0.4, 0.72), Vector2(0.38, 0.745), Vector2(0, 0.745)], 18, [P.WHITE], foot)
	In._mug(b, foot + Vector3(0.12, 0.745, 0.1), P.TEAL)
	In._plate(b, foot + Vector3(-0.12, 0.745, -0.06))
	b.solid_box(foot + Vector3.UP * 0.37, Vector3(0.66, 0.74, 0.66))


# Post office

static func _post_office(b: PoiBuilder, wide: float, deep: float, half: Vector2, sides: Array, accent: Color) -> void:
	_begin(b)
	In.tiles(b, Rect2(-half, half * 2.0), 0.6, PALE, Color("cbc6ba"))
	_dress(b, wide, deep, sides, 0.95, P.NAVY, P.WHITE, PALE)
	# Where letters are sorted by street, open on the front.
	b.push(wide * 0.2, 0, -half.y + 0.32)
	var w := 4.2
	b.solid_box(Vector3(0, 1.05, 0), Vector3(w, 2.1, 0.5))
	b.box(Vector3(0, 1.05, -0.24), Vector3(w, 2.1, 0.03), OAK.darkened(0.3))
	b.box(Vector3(0, 0.3, 0), Vector3(w, 0.6, 0.48), OAK)
	b.box(Vector3(0, 0.62, 0.05), Vector3(w + 0.06, 0.05, 0.6), OAK.lightened(0.08))
	for k in 13:
		b.box(Vector3((k / 12.0 - 0.5) * (w - 0.03), 1.37, 0), Vector3(0.025, 1.46, 0.46), OAK)
	for row in 6:
		b.box(Vector3(0, 0.66 + row * 0.287, 0), Vector3(w, 0.025, 0.46), OAK)
		if row == 5:
			continue
		for k in 12:
			var dice := (k * 7 + row * 11) % 10
			for n in dice % 5:
				b.box(Vector3((k + 0.5) / 12.0 * (w - 0.03) - w * 0.5 + 0.03 - 0.1 + n * 0.045, 0.77 + row * 0.287, 0.06), Vector3(0.012, 0.17, 0.26), PAPER if n % 3 else P.SKY.lightened(0.35), Basis(Vector3.BACK, -0.12))
			b.box(Vector3((k + 0.5) / 12.0 * (w - 0.03) - w * 0.5, 0.665 + row * 0.287, 0.235), Vector3(0.12, 0.03, 0.008), PAPER)
	b.pop()
	In._sign(b, Vector3(wide * 0.2, 2.65, -half.y + 0.02), 0.0, "MAIL", 1.7, accent)
	# Mail sacks hung open in their frames, and scales on the counter.
	for x: float in [-3.6, -2.6, -1.6]:
		_mail_sack(b, Vector3(x, 0, -half.y + 0.42))
	b.box(Vector3(-1.5, 1.11, -3.1), Vector3(0.34, 0.08, 0.3), accent)
	b.box(Vector3(-1.5, 1.165, -3.1), Vector3(0.38, 0.02, 0.32), P.STEEL)
	b.box(Vector3(-1.5, 1.3, -3.22), Vector3(0.2, 0.22, 0.04), P.WHITE)
	b.box(Vector3(-1.5, 1.3, -3.195), Vector3(0.012, 0.13, 0.008), P.RED, Basis(Vector3.BACK, 0.5))
	_queue(b, [Vector2(-3.9, -1.6), Vector2(-2.4, -1.6), Vector2(-0.95, -1.6)], accent)
	# A high desk to write at, with forms, and a bench to wait on.
	_table(b, 3.4, 1.2, Vector3(2.0, 1.05, 0.7), OAK)
	for k in 3:
		for n in 3:
			b.box(Vector3(2.75 + k * 0.62, 1.055 + n * 0.006, 1.2), Vector3(0.24, 0.005, 0.32), PAPER, Basis(Vector3.UP, 0.12 * (n - 1)))
		b.bar(Vector3(2.95 + k * 0.62, 1.07, 1.05), Vector3(3.0 + k * 0.62, 1.07, 1.2), 0.012, 0.012, P.NAVY)
	b.clad(PoiBuilder.GUESS)
	PoiParts.bench(b, -half.x + 0.5, 0.6, 90.0)
	b.clad(Surface.Kind.PLAIN)
	_notices(b, Vector3(-half.x, 1.95, 0.6), 90.0, Vector2(2.2, 0.9))
	# Stamps, as large as life.
	for k in 3:
		b.push(half.x, 2.0, 0.0 + k * 1.0, -90)
		b.box(Vector3(0, 0, 0.015), Vector3(0.74, 0.94, 0.03), PAPER)
		b.box(Vector3(0, 0, 0.02), Vector3(0.6, 0.8, 0.03), [P.SKY, P.MUSTARD, P.GREEN][k])
		b.turned([Vector2(0.18, 0), Vector2(0.18, 0.01), Vector2(0, 0.01)], 16, [[P.WHITE, P.RED, P.CREAM][k]], Vector3(0, 0.06, 0.035), Basis(Vector3.RIGHT, PI * 0.5))
		b.letter(["5", "10", "25"][k], Vector3(0.16, -0.29, 0.037), 0.13, P.WHITE)
		b.pop()
	_palm(b, half.x - 0.5, half.y - 0.6, P.STONE_LIGHT)
	_end(b)


static func _mail_sack(b: PoiBuilder, foot: Vector3) -> void:
	b.solid_box(foot + Vector3.UP * 0.5, Vector3(0.62, 1.0, 0.56))
	for sx: float in [-0.3, 0.3]:
		for sz: float in [-0.26, 0.26]:
			b.pipe(foot + Vector3(sx, 0, sz), foot + Vector3(sx, 0.98, sz), 0.014, P.STEEL_DARK, 6)
		b.pipe(foot + Vector3(sx, 0.96, -0.26), foot + Vector3(sx, 0.96, 0.26), 0.014, P.STEEL_DARK, 6)
	b.turned([Vector2(0.2, 0.1), Vector2(0.28, 0.24), Vector2(0.27, 0.6), Vector2(0.3, 0.96), Vector2(0.27, 0.95), Vector2(0.25, 0.7), Vector2(0, 0.7)], 12, [In.SACK, In.SACK, In.SACK, In.SACK, In.SACK, P.CHARCOAL], foot)
	for k in 6:
		b.box(foot + Vector3(cos(k * 1.9) * 0.12, 0.76 + 0.02 * k, sin(k * 1.9) * 0.12), Vector3(0.2, 0.01, 0.13), PAPER if k % 3 else P.SKY.lightened(0.35), Basis(Vector3.UP, k * 1.3) * Basis(Vector3.RIGHT, 0.5))


# Harbor office

static func _harbor_office(b: PoiBuilder, wide: float, deep: float, half: Vector2, sides: Array, accent: Color) -> void:
	_begin(b)
	planks(b, half, OAK)
	_dress(b, wide, deep, sides, 0.95, P.NAVY, P.WHITE, PALE)
	_ledgers(b, 1.6, -half.y + 0.19, 0.0, 2.2, 2.2, 3)
	_ledgers(b, 4.1, -half.y + 0.19, 0.0, 2.2, 2.2, 8)
	In._sign(b, Vector3(2.85, 2.8, -half.y + 0.02), 0.0, "TIDES AND BERTHS", 3.4, accent)
	# The bay on the wall: water, two shores, and where the light is.
	b.push(half.x, 1.95, 0.9, -90)
	b.box(Vector3(0, 0, 0.02), Vector3(2.4, 1.4, 0.04), WALNUT)
	b.box(Vector3(0, 0, 0.03), Vector3(2.26, 1.26, 0.04), Color("a9d3dc"))
	for land: Array in [[-0.75, 0.4, 0.74, 0.44], [-0.98, 0.0, 0.3, 1.2], [0.6, 0.5, 0.9, 0.24], [0.85, -0.44, 0.5, 0.36], [0.02, -0.12, 0.2, 0.14]]:
		b.box(Vector3(land[0], land[1], 0.045), Vector3(land[2], land[3], 0.02), Color("e4cf9c"))
	for k in 5:
		b.box(Vector3(-0.9 + k * 0.45, 0, 0.052), Vector3(0.006, 1.26, 0.004), P.NAVY)
	b.box(Vector3(0.68, -0.32, 0.06), Vector3(0.05, 0.05, 0.01), P.RED)
	b.pop()
	# A chart unrolled on the big table, with weights on its corners.
	_table(b, 3.5, 1.0, Vector3(2.4, 0.85, 1.2), WALNUT)
	b.box(Vector3(3.5, 0.856, 1.0), Vector3(1.5, 0.008, 0.95), PAPER)
	b.box(Vector3(3.62, 0.862, 1.05), Vector3(0.9, 0.006, 0.6), Color("a9d3dc"))
	b.box(Vector3(3.3, 0.866, 0.85), Vector3(0.36, 0.006, 0.3), Color("e4cf9c"), Basis(Vector3.UP, 0.4))
	b.pipe(Vector3(2.78, 0.885, 0.55), Vector3(2.78, 0.885, 1.47), 0.03, PAPER, 8)
	for sx: float in [-0.68, 0.68]:
		for sz: float in [-0.4, 0.4]:
			b.turned([Vector2(0.035, 0), Vector2(0.035, 0.03), Vector2(0, 0.035)], 8, [P.MUSTARD], Vector3(3.5 + sx, 0.86, 1.0 + sz))
	PoiProps.cafe_chair(b, 3.5, 2.05, 180.0, 0.0, P.NAVY)
	PoiProps.cafe_chair(b, 2.9, -0.1, 0.0, 0.0, P.NAVY)
	# Life rings and oars by the other wall.
	for k in 3:
		PoiProps._hoop(b, Vector3(-half.x + 0.09, 1.95, -0.8 + k * 0.95), 0.28, 0.07, P.WHITE, Basis(Vector3.BACK, PI * 0.5), 20)
		for n in 4:
			var a := TAU * n / 4.0 + 0.4
			b.box(Vector3(-half.x + 0.09, 1.95 + sin(a) * 0.28, -0.8 + k * 0.95 + cos(a) * 0.28), Vector3(0.15, 0.15, 0.11), P.RED, Basis(Vector3.RIGHT, -a))
	for k in 2:
		var z := 1.95 + k * 0.28
		b.bar(Vector3(-half.x + 0.3, 0.02, z), Vector3(-half.x + 0.1, 2.0, z), 0.04, 0.04, OAK)
		b.bar(Vector3(-half.x + 0.1, 2.0, z), Vector3(-half.x + 0.06, 2.6, z), 0.17, 0.025, P.RED)
	b.clad(PoiBuilder.GUESS)
	PoiParts.bench(b, -half.x + 0.5, 0.1, 90.0)
	b.clad(Surface.Kind.PLAIN)
	_palm(b, -half.x + 0.5, half.y - 0.6, P.NAVY)
	_end(b)


# Fish market

static func _fish_market(b: PoiBuilder, wide: float, deep: float, half: Vector2, sides: Array, accent: Color) -> void:
	_begin(b)
	In.tiles(b, Rect2(-half, half * 2.0), 0.5, PALE, P.SKY.lightened(0.45))
	_dress(b, wide, deep, sides, 0.95, P.TEAL, P.WHITE, PALE)
	_ice_table(b, half.x - 0.6, 0.6, -90.0, 4.4, 0)
	_ice_table(b, -half.x + 0.6, 0.6, 90.0, 4.0, 1)
	_ice_table(b, wide * 0.22, -half.y + 0.6, 0.0, 5.4, 2)
	In._sign(b, Vector3(wide * 0.22, 2.7, -half.y + 0.02), 0.0, "CATCH OF THE DAY", 4.0, accent)
	In._sign(b, Vector3(half.x - 0.02, 2.85, 0.8), -90.0, "FRESH OFF THE BOAT", 4.0, P.NAVY)
	for spot: Array in [[-3.6, 10.0], [3.6, -14.0]]:
		PoiProps.lobster_pots(b, spot[0], half.y - 0.9, spot[1], 0.0)
	_end(b)


## Fish on crushed ice, tipped towards the customer.
static func _ice_table(b: PoiBuilder, x: float, z: float, yaw: float, wide: float, dice: int) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.48, 0), Vector3(wide, 0.96, 1.0))
	b.box(Vector3(0, 0.06, -0.03), Vector3(wide - 0.1, 0.12, 0.84), P.CHARCOAL)
	b.box(Vector3(0, 0.42, 0), Vector3(wide, 0.62, 0.94), P.WHITE)
	for k in maxi(roundi(wide / 0.9), 1):
		var each := wide / maxi(roundi(wide / 0.9), 1)
		b.box(Vector3(-wide * 0.5 + (k + 0.5) * each, 0.42, 0.475), Vector3(each - 0.12, 0.46, 0.02), P.SKY)
	var lean := Basis(Vector3.RIGHT, 0.16)
	b.box(Vector3(0, 0.79, 0), Vector3(wide, 0.14, 1.0), P.STEEL, lean)
	b.box(Vector3(0, 0.86, 0), Vector3(wide - 0.08, 0.07, 0.9), ICE, lean)
	b.box(Vector3(0, 0.83, 0.49), Vector3(wide, 0.16, 0.03), P.STEEL, lean)
	for k in int(wide * 9.0):
		var spot := Vector3(-wide * 0.5 + 0.1 + fposmod(k * 0.618, 1.0) * (wide - 0.2), 0.9, -0.38 + fposmod(k * 0.377, 1.0) * 0.76)
		b.box(lean * spot, Vector3(0.07, 0.05, 0.06), ICE.lightened(0.4 * (k % 2)), lean * Basis(Vector3(0.4, 1, 0.2).normalized(), k * 1.1))
	var tints: Array[Color] = [Color("7fa3b5"), Color("e08c6c"), Color("9db08a"), P.STEEL]
	var count := int(wide / 0.32)
	for k in count:
		if (k + dice * 2) % 8 == 5:
			continue
		var at := -wide * 0.5 + (k + 0.5) / count * wide
		var kind := (k / 4 + dice) % 4
		for row in 2:
			_fish(b, lean * Vector3(at, 0.945, 0.2 - row * 0.42), 0.36 if kind != 1 else 0.4, tints[kind], lean * Basis(Vector3.UP, PI * 0.5 + 0.12 * ((k + row) % 3 - 1)))
	for k in int(wide / 1.3):
		var at := -wide * 0.5 + (k + 0.5) * wide / int(wide / 1.3)
		b.box(lean * Vector3(at, 1.02, 0.4), Vector3(0.24, 0.15, 0.012), PAPER, lean)
		b.letter(["9", "12", "7", "15"][(k + dice) % 4], lean * Vector3(at, 1.02, 0.41), 0.09, P.RED, false, lean)
	b.pop()


## Its nose along -x before `turn`, flat on its side.
static func _fish(b: PoiBuilder, at: Vector3, long: float, tint: Color, turn: Basis) -> void:
	var flat := Basis.from_scale(Vector3(1, 0.5, 1))
	b.turned([Vector2(0, -long * 0.5), Vector2(long * 0.09, -long * 0.38), Vector2(long * 0.15, -long * 0.12), Vector2(long * 0.12, long * 0.12), Vector2(long * 0.04, long * 0.34), Vector2(0, long * 0.36)], 8, [tint, tint, tint.lightened(0.12), tint, tint], at, turn * flat * LYING)
	var up := turn * Vector3(0, 0.012, 0)
	for side: float in [-6.0, 6.0]:
		b.face([at + turn * Vector3(long * 0.3, 0, 0), at + turn * Vector3(long * 0.5, 0, long * 0.13), at + turn * Vector3(long * 0.44, 0, 0), at + turn * Vector3(long * 0.5, 0, -long * 0.13)], at + turn * Vector3(0, side, 0), tint.darkened(0.2))
	b.box(at + turn * Vector3(-long * 0.36, 0.0, 0) + up * 1.6, Vector3(0.016, 0.012, 0.016), P.CHARCOAL, turn)


# Roadside clinic

static func _clinic(b: PoiBuilder, wide: float, deep: float, half: Vector2, sides: Array, accent: Color) -> void:
	_shelves(b, wide, deep)
	_begin(b)
	In.tiles(b, Rect2(-half, half * 2.0), 0.6, P.WHITE, PALE.darkened(0.08))
	_dress(b, wide, deep, sides, 0.95, P.SKY.lightened(0.2), P.WHITE, P.WHITE)
	In._sign(b, Vector3(wide * 0.24, 2.62, -half.y + 0.02), 0.0, "PHARMACY", 2.6, accent)
	# Chairs to wait on, back to back.
	for side: float in [-1.0, 1.0]:
		for k in 3:
			PoiProps.cafe_chair(b, side * 2.7, 0.3 + k * 0.66, 90.0, 0.0, accent)
	_palm(b, half.x - 0.5, half.y - 0.6, P.WHITE)
	_palm(b, -half.x + 0.5, half.y - 0.6, P.WHITE)
	_notices(b, Vector3(half.x, 2.45, 0.6), -90.0, Vector2(1.8, 0.8))
	_end(b)


# The town hall, 20 by 13, its counter at z = -2.5.

static func town_hall(b: PoiBuilder, sides: Array) -> void:
	_begin(b)
	var half := Vector2(9.7, 6.2)
	In.tiles(b, Rect2(-half, half * 2.0), 0.9, PALE, Color("cdc4b0"))
	_dress(b, 20.0, 13.0, sides, 0.8, OAK.darkened(0.12), WALNUT, PALE, 4.08)
	_rug(b, Rect2(-1.0, -1.8, 2.0, 7.7), P.RED.darkened(0.15), P.MUSTARD)
	_ledgers(b, -2.7, -half.y + 0.19, 0.0, 2.6, 2.6, 1)
	_ledgers(b, 2.7, -half.y + 0.19, 0.0, 2.6, 2.6, 6)
	# The town's arms between two flags.
	b.push(0, 3.1, -half.y)
	b.turned([Vector2(0.52, 0), Vector2(0.52, 0.05), Vector2(0.44, 0.07), Vector2(0, 0.07)], 24, [P.MUSTARD, P.MUSTARD, P.GREEN], Vector3.ZERO, Basis(Vector3.RIGHT, PI * 0.5))
	b.letter("X", Vector3(0, 0, 0.08), 0.5, P.CREAM)
	b.pop()
	for side: float in [-1.0, 1.0]:
		_flag(b, Vector3(side * 4.35, 0, -5.5), P.GREEN if side < 0.0 else P.NAVY)
	# Benches for a meeting, in rows on both sides of the carpet.
	b.clad(PoiBuilder.GUESS)
	for z: float in [0.7, 2.3, 3.9]:
		for side: float in [-1.0, 1.0]:
			PoiParts.bench(b, side * 2.9, z, 180.0)
	b.clad(Surface.Kind.PLAIN)
	_notices(b, Vector3(2.85, 1.9, half.y), 180.0, Vector2(1.7, 1.0))
	_picture(b, Vector3(-2.85, 2.0, half.y), 180.0, Vector2(1.6, 1.0), 0)
	for side: float in [-1.0, 1.0]:
		for z: float in [-1.8, 1.8]:
			_picture(b, Vector3(side * half.x, 2.1, z), -90.0 * side, Vector2(0.8, 1.05), 1 if z * side > 0.0 else 2)
	for spot: Vector2 in [Vector2(-half.x + 0.55, half.y - 0.6), Vector2(half.x - 0.55, half.y - 0.6)]:
		_palm(b, spot.x, spot.y, P.BRICK)
	for x: float in [-2.6, 2.2]:
		In._mug(b, Vector3(x, 1.072, -2.6), P.GREEN)
		for n in 5:
			b.box(Vector3(x + 0.4, 1.076 + n * 0.007, -2.45), Vector3(0.24, 0.006, 0.32), PAPER, Basis(Vector3.UP, 0.08 * (n % 3)))
	_end(b)


## A flag at rest on its staff.
static func _flag(b: PoiBuilder, foot: Vector3, tint: Color) -> void:
	b.turned([Vector2(0.17, 0), Vector2(0.16, 0.04), Vector2(0.03, 0.08), Vector2(0.018, 0.1), Vector2(0.018, 2.5), Vector2(0.045, 2.55), Vector2(0, 2.65)], 12, [P.MUSTARD], foot)
	b.solid_box(foot + Vector3.UP * 0.6, Vector3(0.24, 1.2, 0.24))
	for k in 6:
		var a := PI * (k / 5.0) - 0.2
		var low := foot + Vector3(cos(a) * 0.13, 0.95 + 0.1 * (k % 3), sin(a) * 0.13)
		b.hull([low + Vector3(-0.05, 0, -0.03), low + Vector3(0.05, 0, -0.03), low + Vector3(0.05, 0, 0.03), low + Vector3(-0.05, 0, 0.03),
			foot + Vector3(-0.025, 2.42, -0.02), foot + Vector3(0.025, 2.42, -0.02), foot + Vector3(0.025, 2.42, 0.02), foot + Vector3(-0.025, 2.42, 0.02)], tint if k % 3 else P.CREAM, false)


# The trading post and the cafe in the desert, 13 by 8, the counter at z = -1.8 and shelves behind.

static func roadhouse(b: PoiBuilder, title: String, sides: Array) -> void:
	_begin(b)
	var half := Vector2(6.2, 3.7)
	In.tiles(b, Rect2(-half, half * 2.0), 0.55, Color("c98a5c"), Color("bd7c50"))
	In.line_walls(b, 13.0, 8.0, sides, [[0.0, 0.14, 0.05, P.TIMBER_DARK], [0.14, 0.75, 0.03, P.RUST], [0.75, 0.83, 0.05, P.TEAL], [0.83, 3.68, 0.02, Color("ecd3aa")]])
	In._sheet(b, Rect2(-half, half * 2.0).grow(0.12), 3.68, Color("e6d8bd"), false)
	for spot: Vector2 in [Vector2(-half.x + 0.5, half.y - 0.5), Vector2(half.x - 0.5, half.y - 0.5)]:
		_cactus(b, spot)
	if title == "MESA CAFE":
		for side: float in [-1.0, 1.0]:
			for x: float in [2.2, 4.4]:
				_round_table(b, side * x, 1.2)
				PoiProps.cafe_chair(b, side * x, 0.48, 0.0, 0.0, P.TEAL)
				PoiProps.cafe_chair(b, side * x, 1.92, 180.0, 0.0, P.TEAL)
			_blanket(b, Vector3(side * half.x, 2.62, -2.2), -90.0 * side, 1.5, 1.7, 0 if side < 0.0 else 1)
		_cakes(b, Vector3(1.6, 1.072, -1.8))
		In._sign(b, Vector3(0.6, 2.75, -half.y + 0.02), 0.0, "COFFEE AND PIE", 3.4, P.TEAL)
		_end(b)
		return
	_rug(b, Rect2(-0.95, -0.9, 1.9, 4.0), P.RUST, P.TEAL)
	# Blankets on the side walls and over a rail.
	_blanket(b, Vector3(-half.x, 2.62, -2.2), 90.0, 1.5, 1.7, 0)
	_blanket(b, Vector3(half.x, 2.62, -2.2), -90.0, 1.5, 1.7, 1)
	_blanket(b, Vector3(-half.x, 2.62, 2.5), 90.0, 1.4, 1.7, 2)
	_blanket(b, Vector3(half.x, 2.62, 2.5), -90.0, 1.4, 1.7, 0)
	# Pots on a table by each window, baskets under the walls.
	for side: float in [-1.0, 1.0]:
		_table(b, side * 3.6, 1.5, Vector3(2.0, 0.7, 0.8), P.TIMBER_DARK.lightened(0.12))
		for k in 5:
			_pot(b, Vector3(side * 3.6 - 0.8 + k * 0.4, 0.7, 1.5 + 0.12 * (k % 2 * 2 - 1)), 0.13 + 0.03 * ((k * 3) % 3), k + (3 if side > 0.0 else 0))
		for k in 2:
			_basket(b, Vector3(side * (half.x - 0.45), 0, 0.1 + k * 0.7), 0.26 - 0.04 * k, 0.36)
	_end(b)


static func _blanket(b: PoiBuilder, top: Vector3, yaw: float, wide: float, tall: float, kind: int) -> void:
	b.push(top.x, top.y, top.z, yaw)
	b.pipe(Vector3(-wide * 0.5 - 0.1, 0, 0.05), Vector3(wide * 0.5 + 0.1, 0, 0.05), 0.022, P.TIMBER_DARK, 8)
	var tints := _dyes(kind)
	var order: Array[int] = [0, 3, 0, 1, 2, 1, 3, 1, 2, 1, 0, 3, 0]
	var each := tall / order.size()
	for k in order.size():
		b.box(Vector3(0, -(k + 0.5) * each, 0.04), Vector3(wide, each, 0.02), tints[order[k]])
	# A row of diamonds across the middle, and a fringe.
	for k in 5:
		b.box(Vector3((k - 2) * wide * 0.18, -tall * 0.5, 0.05), Vector3(0.12, 0.12, 0.012), tints[0], Basis(Vector3.BACK, PI * 0.25))
	for k in 18:
		b.box(Vector3((k + 0.5) / 18.0 * wide - wide * 0.5, -tall - 0.05, 0.04), Vector3(0.018, 0.1, 0.012), tints[3])
	b.pop()


static func _dyes(kind: int) -> Array[Color]:
	match kind:
		0: return [P.RED, P.MUSTARD, P.TEAL, P.CREAM]
		1: return [P.TEAL, P.CREAM, P.RUST, P.MUSTARD]
	return [P.MUSTARD, P.RUST, P.NAVY, P.CREAM]


static func _pot(b: PoiBuilder, foot: Vector3, radius: float, dice: int) -> void:
	var clay: Color = [P.BRICK, P.TEAL, P.CREAM, P.RUST][dice % 4]
	var band: Color = [P.CREAM, P.MUSTARD, P.BRICK, P.TEAL][dice % 4]
	b.turned([Vector2(radius * 0.5, 0), Vector2(radius * 0.92, radius * 0.7), Vector2(radius, radius * 1.1), Vector2(radius * 0.92, radius * 1.5), Vector2(radius * 0.45, radius * 2.0), Vector2(radius * 0.55, radius * 2.25), Vector2(radius * 0.42, radius * 2.2), Vector2(radius * 0.3, radius * 1.9), Vector2(0, radius * 1.8)],
		14, [clay, clay, band, clay, clay, clay, P.CHARCOAL, P.CHARCOAL], foot)


static func _cactus(b: PoiBuilder, at: Vector2) -> void:
	var foot := Vector3(at.x, 0, at.y)
	b.turned([Vector2(0.18, 0), Vector2(0.25, 0.36), Vector2(0.27, 0.42), Vector2(0.22, 0.42), Vector2(0.21, 0.37), Vector2(0, 0.37)], 14, [P.BRICK, P.BRICK, P.BRICK, P.BRICK, P.SAND], foot)
	b.turned([Vector2(0.09, 0.36), Vector2(0.12, 0.6), Vector2(0.12, 1.15), Vector2(0.08, 1.3), Vector2(0, 1.35)], 9, [P.GREEN], foot)
	for side: float in [-1.0, 1.0]:
		var y := 0.75 if side < 0.0 else 0.9
		b.pipe(foot + Vector3(side * 0.08, y, 0), foot + Vector3(side * 0.24, y, 0), 0.055, P.GREEN, 8)
		b.turned([Vector2(0, -0.06), Vector2(0.06, 0), Vector2(0.06, 0.26), Vector2(0.035, 0.33), Vector2(0, 0.34)], 8, [P.GREEN], foot + Vector3(side * 0.24, y, 0))
	b.solid_box(foot + Vector3.UP * 0.5, Vector3(0.46, 1.0, 0.46))
