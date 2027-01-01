class_name PoiHangars
extends RefCounted
## What stands inside the airfield: three working hangars, the flight office on the side of one,
## and the control tower's cab. PoiKitMesa draws the shells and calls these.
##
## A hangar's middle stays clear from end to end, 9 m to each side, for aircraft and cars. The
## toolboxes, lockers and the till that spots.gd and cash_spots.gd stand in here keep their places.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const In := preload("res://scripts/world_gen/poi/poi_insides.gd")
const Shop := preload("res://scripts/world_gen/poi/poi_shops.gd")
const Lodge := preload("res://scripts/world_gen/poi/poi_lodges.gd")
const Coat := PoiMaterials.Coat
const PLY := Color("c99f66")


static func hangar(b: PoiBuilder, accent: Color, number: int) -> void:
	Shop._begin(b)
	# Painted floor: a bay down the middle, and walkways along the walls.
	for way: float in [-1.0, 1.0]:
		In._sheet(b, Rect2(way * 9.2 - 0.07, -16.0, 0.14, 32.0), 0.012, P.MUSTARD)
		In._sheet(b, Rect2(way * 11.2 - 1.9, -16.0, 3.8, 32.0), 0.008, accent.lerp(P.CONCRETE, 0.55))
	_bench(b, 11.35, -6.0, accent)
	match number:
		1:
			In.pallet_rack(b, -12.0, 0.8, 90.0, 1)
			In.pallet_rack(b, -12.0, 7.4, 90.0, 2)
			_engine(b, 10.6, -1.2, accent)
		2:
			In.pallet_rack(b, -12.0, 3.0, 90.0, 4)
			_steps(b, -10.9, 10.4, accent)
			_tires(b, 11.4, 0.0)
		_:
			_wing(b, -11.2, 3.2, accent)
			_steps(b, -10.9, 10.4, accent)
			_engine(b, 10.6, -1.2, accent)
	_propeller(b, Vector3(12.3, 1.5, 10.4), accent)
	# Shades on the lamps, on chains from the ribs.
	for z: float in [-9.0, 0.0, 9.0]:
		b.hull([Vector3(-1.1, 10.55, z - 0.6), Vector3(1.1, 10.55, z - 0.6), Vector3(1.1, 10.55, z + 0.6), Vector3(-1.1, 10.55, z + 0.6),
			Vector3(-0.7, 10.85, z - 0.25), Vector3(0.7, 10.85, z - 0.25), Vector3(0.7, 10.85, z + 0.25), Vector3(-0.7, 10.85, z + 0.25)], P.WHITE, false)
	# A hoist on a beam between two ribs.
	b.box(Vector3(6.4, 7.6, -5.6), Vector3(0.24, 0.34, 11.4), P.MUSTARD)
	for z: float in [-11.2, -5.6, 0.0]:
		b.box(Vector3(6.4, 9.1, z), Vector3(0.1, 2.9, 0.1), P.STEEL_DARK)
	b.box(Vector3(6.4, 7.25, -3.0), Vector3(0.4, 0.4, 0.6), P.CHARCOAL)
	b.pipe(Vector3(6.4, 7.1, -3.0), Vector3(6.4, 4.2, -3.0), 0.02, P.STEEL_DARK, 6)
	PoiProps._hoop(b, Vector3(6.4, 4.08, -3.0), 0.1, 0.028, P.RED, Basis(Vector3.RIGHT, PI * 0.5), 12)
	Shop._end(b)


## The long bench, its top at y = 1 under the toolbox, with a board of tools behind it.
static func _bench(b: PoiBuilder, x: float, z: float, accent: Color) -> void:
	b.push(x, 0, z, -90)
	b.solid_box(Vector3(0, 0.5, 0), Vector3(4.4, 1.0, 1.0))
	b.box(Vector3(0, 0.95, 0), Vector3(4.4, 0.1, 1.0), PLY)
	b.box(Vector3(0, 0.95, 0.5), Vector3(4.4, 0.12, 0.03), P.STEEL_DARK)
	for sx: float in [-2.1, -0.7, 0.7, 2.1]:
		for sz: float in [-0.42, 0.42]:
			b.box(Vector3(sx, 0.45, sz), Vector3(0.09, 0.9, 0.09), P.STEEL_DARK)
	b.box(Vector3(0, 0.22, 0), Vector3(4.2, 0.05, 0.9), P.STEEL)
	# Oil in cans and rags in a tub, under it.
	for k in 5:
		b.turned([Vector2(0.12, 0), Vector2(0.12, 0.3), Vector2(0.1, 0.33), Vector2(0, 0.33)], 12, [[P.RED, P.MUSTARD, P.NAVY][k % 3]], Vector3(-1.8 + k * 0.3, 0.245, 0.1 * (k % 2)))
	b.turned([Vector2(0.2, 0), Vector2(0.26, 0.34), Vector2(0.24, 0.34), Vector2(0.19, 0.24), Vector2(0, 0.26)], 12, [P.STEEL, P.STEEL, P.STEEL, P.CREAM], Vector3(1.4, 0.245, 0))
	b.box(Vector3(0, 1.85, -0.54), Vector3(4.2, 1.3, 0.05), PLY.darkened(0.15))
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * 2.0, 1.2, -0.6), Vector3(0.09, 2.6, 0.07), P.STEEL_DARK)
	b.box(Vector3(0, 2.53, -0.5), Vector3(4.3, 0.09, 0.12), accent)
	for k in 7:
		var tall := 0.52 - k * 0.05
		b.box(Vector3(-1.8 + k * 0.2, 2.35 - tall * 0.5, -0.505), Vector3(0.034, tall, 0.02), P.STEEL)
		for y: float in [2.35, 2.35 - tall]:
			PoiProps._hoop(b, Vector3(-1.8 + k * 0.2, y, -0.505), 0.036, 0.013, P.STEEL, Basis(Vector3.RIGHT, PI * 0.5), 10)
	for k in 5:
		b.box(Vector3(-0.1 + k * 0.17, 2.25, -0.49), Vector3(0.05, 0.16, 0.05), [P.RED, P.MUSTARD][k % 2])
		b.box(Vector3(-0.1 + k * 0.17, 2.05, -0.49), Vector3(0.016, 0.26, 0.016), P.STEEL)
	for k in 2:
		b.pipe(Vector3(1.1 + k * 0.32, 1.75, -0.48), Vector3(1.1 + k * 0.32, 2.3, -0.48), 0.02, PLY.lightened(0.15), 8)
		b.box(Vector3(1.1 + k * 0.32, 2.33, -0.46), Vector3(0.2, 0.07, 0.06), P.STEEL_DARK)
	PoiProps._hoop(b, Vector3(1.78, 2.1, -0.46), 0.17, 0.035, P.ORANGE, Basis(Vector3.RIGHT, PI * 0.5), 16)
	b.pop()


## A radial engine off its aircraft, on a stand with castors. 1.4 across.
static func _engine(b: PoiBuilder, x: float, z: float, accent: Color) -> void:
	b.push(x, 0, z, -90)
	b.solid_box(Vector3(0, 0.85, 0), Vector3(1.4, 1.7, 1.2))
	for sx: float in [-0.5, 0.5]:
		b.bar(Vector3(sx, 0.16, -0.6), Vector3(sx, 0.16, 0.6), 0.1, 0.1, accent)
		b.bar(Vector3(sx, 0.16, -0.4), Vector3(sx * 0.5, 1.05, -0.3), 0.09, 0.09, accent)
		for sz: float in [-0.52, 0.52]:
			PoiProps._wheel(b, Vector3(sx, 0.09, sz), 0.09, 0.06)
	b.box(Vector3(0, 0.16, -0.4), Vector3(1.0, 0.1, 0.1), accent)
	var over := Basis(Vector3.RIGHT, PI * 0.5)
	var mid := Vector3(0, 1.1, 0)
	b.turned([Vector2(0, -0.42), Vector2(0.24, -0.4), Vector2(0.28, -0.2), Vector2(0.28, 0.16), Vector2(0.2, 0.26), Vector2(0.1, 0.32), Vector2(0.07, 0.56), Vector2(0, 0.56)], 18, [P.STEEL_DARK, P.STEEL_DARK, P.STEEL, P.STEEL, P.STEEL_DARK], mid, over)
	for k in 9:
		var turn := Basis(Vector3.BACK, TAU * k / 9.0)
		var line: Array[Vector2] = [Vector2(0.1, 0.24)]
		for fin in 5:
			var y := 0.3 + fin * 0.06
			line.append_array([Vector2(0.1, y), Vector2(0.135, y + 0.012), Vector2(0.135, y + 0.03), Vector2(0.1, y + 0.042)])
		line.append_array([Vector2(0.11, 0.62), Vector2(0.09, 0.68), Vector2(0, 0.69)])
		b.turned(line, 10, [P.STEEL.darkened(0.18)], mid, turn)
		PoiProps._rod(b, [mid + turn * Vector3(0.05, 0.24, 0.2), mid + turn * Vector3(0.05, 0.6, 0.12)], 0.014, P.CHARCOAL, 6)
	b.pop()


## Steps on wheels, for reaching an engine or a door. They climb toward -z. Solid, and can be climbed.
static func _steps(b: PoiBuilder, x: float, z: float, accent: Color) -> void:
	b.push(x, 0, z)
	var rise := 0.24
	for k in 7:
		b.box(Vector3(0, (k + 1) * rise - 0.03, 0.9 - k * 0.3), Vector3(1.1, 0.06, 0.32), P.STEEL)
		b.solid_box(Vector3(0, (k + 0.5) * rise, 0.9 - k * 0.3), Vector3(1.1, rise + 0.02, 0.32))
	b.block(Vector3(0, 7 * rise - 0.03, -1.6), Vector3(1.1, 0.06, 1.1), P.STEEL)
	for way: float in [-1.0, 1.0]:
		b.bar(Vector3(way * 0.56, 0.12, 1.05), Vector3(way * 0.56, 7 * rise, -1.05), 0.06, 0.14, accent)
		b.bar(Vector3(way * 0.56, 7 * rise, -1.05), Vector3(way * 0.56, 7 * rise, -2.15), 0.06, 0.14, accent)
		for spot: Vector2 in [Vector2(-2.05, 0), Vector2(-1.05, 0)]:
			b.box(Vector3(way * 0.56, 7 * rise * 0.5 + 0.06, spot.x), Vector3(0.07, 7 * rise - 0.12, 0.07), accent)
		b.bar(Vector3(way * 0.56, 0.3, -2.05), Vector3(way * 0.56, 1.5, -1.05), 0.04, 0.04, accent)
		for sz: float in [-2.05, 0.7]:
			PoiProps._wheel(b, Vector3(way * 0.62, 0.13, sz), 0.13, 0.07)
		PoiProps._rod(b, [Vector3(way * 0.56, 0.5, 0.9), Vector3(way * 0.56, 1.2, 0.9), Vector3(way * 0.56, 7 * rise + 0.95, -1.05), Vector3(way * 0.56, 7 * rise + 0.95, -2.1), Vector3(way * 0.56, 7 * rise, -2.1)], 0.025, P.MUSTARD)
		b.solid_box(Vector3(way * 0.56, 7 * rise + 0.5, -1.6), Vector3(0.06, 1.0, 1.1))
	PoiProps._rod(b, [Vector3(-0.56, 7 * rise + 0.95, -2.1), Vector3(0.56, 7 * rise + 0.95, -2.1)], 0.025, P.MUSTARD)
	b.solid_box(Vector3(0, 7 * rise + 0.5, -2.12), Vector3(1.1, 1.0, 0.06))
	b.pop()


static func _tires(b: PoiBuilder, x: float, z: float) -> void:
	for pile: Array in [[0.0, 0.0, 4], [0.1, -1.0, 3], [-0.75, -0.45, 2]]:
		for up: int in pile[2]:
			b.turned([Vector2(0.2, 0.02), Vector2(0.38, 0), Vector2(0.43, 0.06), Vector2(0.43, 0.18), Vector2(0.38, 0.24), Vector2(0.2, 0.22), Vector2(0.2, 0.02)], 18, [P.RUBBER], Vector3(x + pile[0] + 0.03 * (up % 2), up * 0.24, z + pile[1]))
		b.solid_box(Vector3(x + pile[0], pile[2] * 0.12, z + pile[1]), Vector3(0.78, pile[2] * 0.24, 0.78))


## A wing off for repair, on two trestles: half of its skin is on, and the ribs show in the rest.
static func _wing(b: PoiBuilder, x: float, z: float, accent: Color) -> void:
	b.push(x, 0, z)
	for sz: float in [-1.9, 1.9]:
		b.box(Vector3(0, 0.82, sz), Vector3(1.5, 0.1, 0.12), P.TIMBER)
		for sx: float in [-0.6, 0.6]:
			for way: float in [-0.25, 0.25]:
				b.bar(Vector3(sx * 1.1, 0, sz + way), Vector3(sx, 0.8, sz), 0.07, 0.07, P.TIMBER)
	b.solid_box(Vector3(0, 0.55, 0), Vector3(1.6, 1.1, 5.4))
	var form: Array[Vector2] = [Vector2(-0.78, 0.0), Vector2(-0.66, 0.1), Vector2(-0.3, 0.16), Vector2(0.2, 0.12), Vector2(0.8, 0.01), Vector2(0.2, -0.05), Vector2(-0.4, -0.07), Vector2(-0.7, -0.05)]
	b.push(0, 0.95, 0)
	b.prism(form, -2.7, 0.4, P.WHITE, false)
	b.box(Vector3(-0.1, 0.1, -2.1), Vector3(1.32, 0.13, 0.5), accent, Basis(Vector3.BACK, -0.03))
	for k in 6:
		b.prism(form, 0.75 + k * 0.38, 0.78 + k * 0.38, PLY, false)
	for spot: Vector2 in [Vector2(-0.45, 0.04), Vector2(0.25, 0.03)]:
		b.box(Vector3(spot.x, spot.y, 1.55), Vector3(0.05, 0.13, 2.4), PLY.darkened(0.12))
	b.pop()
	b.pop()


## Three blades on a hub, leaning on the wall.
static func _propeller(b: PoiBuilder, at: Vector3, accent: Color) -> void:
	b.push(at.x, at.y, at.z, -90)
	b.turned([Vector2(0.16, 0), Vector2(0.17, 0.14), Vector2(0.1, 0.24), Vector2(0, 0.28)], 14, [accent], Vector3.ZERO, Basis(Vector3.RIGHT, PI * 0.5))
	for k in 3:
		var turn := Basis(Vector3.BACK, TAU * k / 3.0 + PI)
		var line: Array[Vector3] = []
		for part: Array in [[0.1, 0.06, 0.05], [0.45, 0.13, 0.03], [1.0, 0.14, 0.02], [1.3, 0.1, 0.014]]:
			line.append_array([turn * Vector3(-part[1], part[0], part[2] + 0.07), turn * Vector3(part[1], part[0], 0.07 - part[2]), turn * Vector3(part[1], part[0], 0.05 - part[2]), turn * Vector3(-part[1], part[0], part[2] + 0.05)])
		for n in 3:
			var ends: Array[Vector3] = []
			ends.append_array(line.slice(n * 4, n * 4 + 8))
			b.hull(ends, P.CHARCOAL if n < 2 else P.MUSTARD, false)
	b.pop()


# The flight office: 12 by 6, its front to +z

static func office(b: PoiBuilder, sides: Array, accent: Color) -> void:
	Shop._begin(b)
	var half := Vector2(5.7, 2.7)
	In.tiles(b, Rect2(-half, half * 2.0), 0.5, Shop.PALE, Shop.PALE.darkened(0.12))
	In.line_walls(b, 12.0, 6.0, sides, [[0.0, 0.12, 0.05, P.CHARCOAL], [0.12, 0.9, 0.03, accent], [0.9, 0.97, 0.05, P.WHITE], [0.97, 3.0, 0.02, Shop.PALE]])
	In._sheet(b, Rect2(-half, half * 2.0), 3.08, Shop.PALE, false)
	# The desert from the air, with the runway on it, over the desk with the till.
	b.push(1.5, 1.95, -half.y, 0)
	b.box(Vector3(0, 0, 0.03), Vector3(2.6, 1.4, 0.05), Shop.WALNUT)
	b.box(Vector3(0, 0, 0.04), Vector3(2.48, 1.28, 0.05), Color("ecd2a0"))
	for spot: Array in [[-0.8, 0.35, 0.7, 0.36], [0.75, 0.4, 0.8, 0.3], [0.9, -0.4, 0.5, 0.3], [-0.9, -0.42, 0.5, 0.26]]:
		b.box(Vector3(spot[0], spot[1], 0.062), Vector3(spot[2], spot[3], 0.012), Color("cf7d4c"))
	b.box(Vector3(0.0, -0.05, 0.066), Vector3(0.9, 0.07, 0.01), P.CHARCOAL, Basis(Vector3.BACK, 0.12))
	for k in 3:
		PoiProps._hoop(b, Vector3(0, -0.05, 0.068), 0.24 + k * 0.17, 0.005, P.NAVY, Basis(Vector3.RIGHT, PI * 0.5), 28)
	b.pop()
	Shop._notices(b, Vector3(4.6, 1.8, -half.y), 0.0, Vector2(1.5, 0.95))
	Lodge._radio(b, Vector3(2.7, 1.072, -1.25), 0.0)
	# Seats for whoever waits for a flight.
	Shop._sofa(b, 5.2, 0.6, -90.0, 1.7, P.NAVY)
	Shop._table(b, 4.2, 0.6, Vector3(0.5, 0.42, 0.9), Shop.OAK)
	b.box(Vector3(4.2, 0.43, 0.6), Vector3(0.22, 0.012, 0.3), P.ORANGE, Basis(Vector3.UP, 0.3))
	Shop._palm(b, 5.25, 2.2, P.BRICK)
	Shop._ledgers(b, -5.5, -1.6, 90.0, 1.4, 2.0, 5)
	Shop._picture(b, Vector3(-4.4, 1.9, -half.y), 0.0, Vector2(1.1, 0.75), 0)
	Shop._end(b)


# The control tower's cab: eight sides, 3.3 m to each, glass from y = 1

static func cab(b: PoiBuilder) -> void:
	Shop._begin(b)
	b.push(0, 0, 0, 22.5)
	b.turned([Vector2(3.28, 0.012), Vector2(0, 0.013)], 8, [P.NAVY.lerp(P.STEEL, 0.35)])
	b.turned([Vector2(0, 3.06), Vector2(4.2, 3.07)], 8, [Shop.PALE])
	b.pop()
	# Desks under the glass, with their screens dark and the switches in rows.
	_console(b, Vector3(0, 0, -2.35), 0.0, 3.4)
	_console(b, Vector3(-2.38, 0, -0.4), 90.0, 2.4)
	_chair(b, -0.75, -1.25, 170.0)
	_chair(b, 0.95, -1.15, 200.0)
	Lodge._radio(b, Vector3(-2.45, 1.0, 0.45), 90.0)
	In._mug(b, Vector3(-2.2, 1.0, -0.1), P.RED)
	# Somebody lived up here: a bed on the floor and the crew's locker. See hideouts/tower_hideout.gd.
	b.push(-1.84, 0, 1.84, 45)
	b.solid_box(Vector3(0, 0.1, 0), Vector3(0.74, 0.2, 1.9))
	b.box(Vector3(0, 0.09, 0), Vector3(0.74, 0.16, 1.9), P.STEEL.lerp(P.CREAM, 0.4))
	b.box(Vector3(0, 0.19, 0.25), Vector3(0.78, 0.07, 1.36), P.BRICK)
	b.box(Vector3(0, 0.22, -0.4), Vector3(0.78, 0.05, 0.14), P.CREAM)
	b.box(Vector3(0, 0.22, -0.72), Vector3(0.5, 0.12, 0.3), P.SKY)
	b.pop()
	b.push(1.9, 0, 1.9, 225)
	b.solid_box(Vector3(0, 0.45, 0), Vector3(1.1, 0.9, 0.5))
	b.box(Vector3(0, 0.45, 0), Vector3(1.1, 0.9, 0.48), P.SAGE.darkened(0.2))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(side * 0.27, 0.46, 0.245), Vector3(0.5, 0.8, 0.02), P.SAGE)
		b.box(Vector3(side * 0.07, 0.5, 0.262), Vector3(0.025, 0.14, 0.02), P.STEEL)
		for row in 3:
			b.box(Vector3(side * 0.27, 0.72 + row * 0.04, 0.257), Vector3(0.26, 0.012, 0.006), P.SAGE.darkened(0.45))
	b.pop()
	# A strip board of flights by the way in.
	Shop._table(b, 2.45, 0.5, Vector3(0.7, 0.9, 1.5), P.STEEL_DARK)
	for row in 3:
		for k in 5:
			if (row * 3 + k) % 4 == 3:
				continue
			b.box(Vector3(2.24 + row * 0.2, 0.912, -0.05 + k * 0.24), Vector3(0.17, 0.02, 0.2), [P.SKY, P.MUSTARD, Shop.PAPER][(row + k) % 3])
	Shop._end(b)


static func _console(b: PoiBuilder, at: Vector3, yaw: float, wide: float) -> void:
	b.push(at.x, at.y, at.z, yaw)
	b.solid_box(Vector3(0, 0.5, 0), Vector3(wide, 1.0, 0.8))
	b.box(Vector3(0, 0.36, -0.12), Vector3(wide, 0.72, 0.5), P.SAGE.darkened(0.12))
	for k in roundi(wide / 0.8) + 1:
		b.box(Vector3((float(k) / roundi(wide / 0.8) - 0.5) * (wide - 0.05), 0.36, 0.02), Vector3(0.05, 0.72, 0.62), P.SAGE.darkened(0.3))
	b.box(Vector3(0, 0.74, 0.08), Vector3(wide, 0.05, 0.66), Shop.PALE)
	# The sloping panel.
	b.hull([Vector3(-wide * 0.5, 0.76, -0.4), Vector3(wide * 0.5, 0.76, -0.4), Vector3(wide * 0.5, 0.76, 0.02), Vector3(-wide * 0.5, 0.76, 0.02),
		Vector3(-wide * 0.5, 1.12, -0.4), Vector3(wide * 0.5, 1.12, -0.4), Vector3(wide * 0.5, 1.12, -0.24), Vector3(-wide * 0.5, 1.12, -0.24)], P.CHARCOAL.lightened(0.12), false)
	var lean := Basis(Vector3.RIGHT, -0.624)
	b.push(0, 0.94, -0.11)
	b.at = b.at * Transform3D(lean, Vector3.ZERO)
	var bays := roundi(wide / 0.8)
	for k in bays:
		var x := (k + 0.5) / bays * wide - wide * 0.5
		if k % 2 == 0:
			b.box(Vector3(x, 0.02, 0.006), Vector3(0.44, 0.3, 0.02), P.STEEL_DARK)
			b.box(Vector3(x, 0.02, 0.012), Vector3(0.38, 0.24, 0.02), Color("24483f"))
			PoiProps._hoop(b, Vector3(x, 0.02, 0.022), 0.08, 0.003, P.SAGE, Basis(Vector3.RIGHT, PI * 0.5), 18)
		else:
			for row in 3:
				for n in 5:
					b.box(Vector3(x - 0.2 + n * 0.1, 0.11 - row * 0.09, 0.01), Vector3(0.035, 0.05, 0.03), [P.CREAM, P.RED, P.CREAM, P.MUSTARD, P.GREEN][(n * 2 + row) % 5])
	b.pop()
	b.pop()


## A swivel chair, facing +z.
static func _chair(b: PoiBuilder, x: float, z: float, yaw: float) -> void:
	b.push(x, 0, z, yaw)
	b.solid_box(Vector3(0, 0.25, 0), Vector3(0.42, 0.5, 0.42))
	for k in 5:
		var a := TAU * k / 5.0
		b.bar(Vector3(0, 0.1, 0), Vector3(cos(a) * 0.28, 0.07, sin(a) * 0.28), 0.04, 0.035, P.CHARCOAL)
		b.box(Vector3(cos(a) * 0.28, 0.03, sin(a) * 0.28), Vector3(0.05, 0.06, 0.05), P.CHARCOAL)
	b.pipe(Vector3(0, 0.08, 0), Vector3(0, 0.44, 0), 0.028, P.STEEL, 8)
	b.turned([Vector2(0, 0.42), Vector2(0.22, 0.42), Vector2(0.24, 0.46), Vector2(0.22, 0.51), Vector2(0, 0.52)], 14, [P.BRICK])
	b.bar(Vector3(0, 0.45, -0.16), Vector3(0, 0.8, -0.26), 0.05, 0.03, P.CHARCOAL)
	b.box(Vector3(0, 0.86, -0.25), Vector3(0.4, 0.36, 0.07), P.BRICK, Basis(Vector3.RIGHT, -0.12))
	b.pop()
