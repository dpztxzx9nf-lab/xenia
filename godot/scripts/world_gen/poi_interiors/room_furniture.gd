extends RefCounted
## The furniture of the enterable places, drawn into the one mesh that a room shares. Everything
## stands on y = 0 with its front to +z, unless it hangs: then its back is at z = 0.
##
## Nothing here has a door or a drawer. What does is a container, see poi_container.gd.

const Kit := preload("res://scripts/map_kit.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Civic := preload("res://scripts/world_gen/poi_interiors/civic_furniture.gd")
const Frontier := preload("res://scripts/world_gen/poi_interiors/frontier_furniture.gd")

const CROSS := Color("d93a2f")
const LINEN := Color("eee8da")
const PAPER := Color("f1ead6")
const OAK := Color("b07a45")
const WALNUT := Color("7a5233")
const INK := Color("4b4a52")
const BOOKS: Array[Color] = [P.BRICK, P.NAVY, P.MUSTARD, P.GREEN, P.CREAM, P.TEAL, P.BRICK_DARK]


## Gives back the solid boxes that go with a piece, as [middle, size] in the space of the piece.
static func furnish(kit: Kit, what: StringName, size: Vector3, tint: Color) -> Array[Array]:
	match what:
		&"bed": return _bed(kit, tint)
		&"home_bed": return _home_bed(kit, tint)
		&"bunk": return _bunk(kit, tint)
		&"desk": return _reception(kit, size, tint) if size.y > 0.95 else _desk(kit, size, tint)
		&"table": return _table(kit, size, tint)
		&"round_table": return _round_table(kit, tint)
		&"chair": return _chair(kit, tint)
		&"stool": return _stool(kit, tint)
		&"seats": return _seats(kit, size.x, tint)
		&"sofa": return _sofa(kit, size.x, tint)
		&"low_table": return _low_table(kit, size, tint)
		&"bookcase": return _bookcase(kit, size, tint)
		&"screen": return _screen(kit, size.x, tint)
		&"drip": return _drip(kit)
		&"pot_plant": return _pot_plant(kit, tint)
		&"rug": return _rug(kit, size, tint)
		&"curtains": return _curtains(kit, size, tint)
		&"picture": return _picture(kit, size, tint)
		&"notices": return _notices(kit, size)
		&"eye_chart": return _eye_chart(kit)
		&"coats": return _coats(kit, tint)
		&"beam": return _beam(kit, size)
		&"plaque": return _plaque(kit, tint)
		&"rail": return _rail(kit, size, tint)
		&"stove", &"barrel", &"sacks", &"cloth_bolts", &"smith_tools", &"trough", &"cart_wheel", &"grindstone", &"lumber", &"type_case", &"drying_line", &"news_piles", &"fish_crates", &"tins", &"rope_coil":
			return Frontier.furnish(kit, what, size, tint)
	return Civic.furnish(kit, what, size, tint)


# Beds

## A clinic bed: tubes bent at both ends, wheels, a mattress, a pillow at -z and a turned-down blanket.
## A double bed of wood, as people have at home. Its head is at -z.
static func _home_bed(kit: Kit, tint: Color) -> Array[Array]:
	var oak := P.TIMBER
	for x: float in [-0.7, 0.7]:
		kit.box(Vector3(x, 0.52, -0.99), Vector3(0.07, 1.04, 0.07), oak)
		kit.box(Vector3(x, 0.26, 0.99), Vector3(0.07, 0.52, 0.07), oak)
		kit.box(Vector3(x, 0.27, 0), Vector3(0.05, 0.16, 1.92), oak)
	kit.box(Vector3(0, 0.72, -0.99), Vector3(1.34, 0.5, 0.035), oak.lightened(0.06))
	kit.box(Vector3(0, 1.0, -0.99), Vector3(1.4, 0.07, 0.06), oak)
	kit.box(Vector3(0, 0.32, 0.99), Vector3(1.34, 0.24, 0.035), oak.lightened(0.06))
	kit.box(Vector3(0, 0.33, 0), Vector3(1.34, 0.04, 1.92), oak.darkened(0.2))
	_bedding(kit, 0.35, Vector2(1.34, 1.9), tint)
	return [[Vector3(0, 0.3, 0), Vector3(1.46, 0.6, 2.05)]]


static func _bed(kit: Kit, tint: Color) -> Array[Array]:
	for z: float in [-0.99, 0.99]:
		var top := 0.98 if z < 0.0 else 0.78
		for x: float in [-0.42, 0.42]:
			kit.tube(Vector3(x, 0.1, z), Vector3(x, top - 0.06, z), 0.02, P.STEEL, 8)
			kit.tube(Vector3(x, top - 0.06, z), Vector3(x * 0.86, top, z), 0.02, P.STEEL, 8)
			kit.tube(Vector3(x - 0.018, 0.055, z), Vector3(x + 0.018, 0.055, z), 0.055, P.RUBBER, 12)
		kit.tube(Vector3(-0.361, top, z), Vector3(0.361, top, z), 0.02, P.STEEL, 8)
		kit.box(Vector3(0, top - 0.2, z), Vector3(0.78, 0.26, 0.018), LINEN)
	for x: float in [-0.42, 0.42]:
		kit.tube(Vector3(x, 0.38, -0.98), Vector3(x, 0.38, 0.98), 0.024, P.STEEL, 8)
	kit.box(Vector3(0, 0.4, 0), Vector3(0.82, 0.03, 1.92), P.STEEL_DARK)
	_bedding(kit, 0.415, Vector2(0.88, 1.92), tint)
	return [[Vector3(0, 0.31, 0), Vector3(0.95, 0.62, 2.05)]]


## A mattress with its bedding, lying at `y`.
static func _bedding(kit: Kit, y: float, wide: Vector2, tint: Color) -> void:
	kit.box(Vector3(0, y + 0.075, 0), Vector3(wide.x, 0.15, wide.y), LINEN, Basis.IDENTITY, 0.045)
	kit.pillow(Vector3(0, y + 0.2, -wide.y * 0.5 + 0.24), Vector3(wide.x * 0.68, 0.15, 0.38), LINEN.lightened(0.25))
	# The blanket hangs over both sides, and its top end is folded back.
	var from := -wide.y * 0.5 + 0.62
	var long := wide.y * 0.5 - from + 0.01
	kit.box(Vector3(0, y + 0.09, from + long * 0.5), Vector3(wide.x + 0.05, 0.17, long), tint, Basis.IDENTITY, 0.045)
	kit.box(Vector3(0, y + 0.175, from + 0.1), Vector3(wide.x + 0.06, 0.035, 0.24), LINEN, Basis.IDENTITY, 0.016)


static func _bunk(kit: Kit, tint: Color) -> Array[Array]:
	var frame := P.STEEL_DARK
	for x: float in [-0.445, 0.445]:
		for z: float in [-0.99, 0.99]:
			kit.tube(Vector3(x, 0, z), Vector3(x, 1.72, z), 0.026, frame, 8)
			kit.tube(Vector3(x, 1.72, z), Vector3(x, 1.745, z), 0.032, frame, 8)
	for y: float in [0.36, 1.26]:
		for x: float in [-0.445, 0.445]:
			kit.box(Vector3(x, y, 0), Vector3(0.03, 0.07, 1.96), frame)
		for z: float in [-0.99, 0.99]:
			kit.box(Vector3(0, y, z), Vector3(0.87, 0.07, 0.03), frame)
			kit.tube(Vector3(-0.445, y + 0.3, z), Vector3(0.445, y + 0.3, z), 0.016, frame, 6)
		for k in 7:
			kit.box(Vector3(0, y + 0.02, -0.84 + k * 0.28), Vector3(0.87, 0.02, 0.09), OAK)
		_bedding(kit, y + 0.035, Vector2(0.84, 1.92), tint)
	# A guard rail along the upper bed, and the ladder up to it.
	for x: float in [-0.445, 0.445]:
		kit.tube(Vector3(x, 1.6, -0.99), Vector3(x, 1.6, 0.42), 0.016, frame, 6)
		kit.tube(Vector3(x, 1.28, 0.42), Vector3(x, 1.6, 0.42), 0.016, frame, 6)
	for z: float in [0.55, 0.88]:
		kit.tube(Vector3(0.475, 0.02, z), Vector3(0.475, 1.6, z), 0.016, frame, 6)
	for k in 5:
		kit.tube(Vector3(0.475, 0.28 + k * 0.27, 0.55), Vector3(0.475, 0.28 + k * 0.27, 0.88), 0.014, frame, 6)
	return [[Vector3(0, 0.85, 0), Vector3(0.95, 1.7, 2.05)]]


# Tables and seats

## A counter to be received at: panels on the front, a toe space and a top that juts out.
static func _reception(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	kit.box(Vector3(0, 0.05, -0.02), Vector3(s.x - 0.06, 0.1, s.z - 0.1), INK)
	kit.box(Vector3(0, (s.y + 0.04) * 0.5, 0), Vector3(s.x, s.y - 0.14, s.z - 0.04), tint)
	var count := maxi(roundi(s.x / 0.7), 1)
	var each := s.x / count
	for way: float in [-1.0, 1.0]:
		var z := way * (s.z * 0.5 - 0.012)
		for k in count + 1:
			kit.box(Vector3(clampf(-s.x * 0.5 + k * each, -s.x * 0.5 + 0.035, s.x * 0.5 - 0.035), s.y * 0.5 + 0.02, z), Vector3(0.07, s.y - 0.16, 0.024), tint.lightened(0.1))
		for y: float in [0.15, s.y - 0.1]:
			kit.box(Vector3(0, y, z), Vector3(s.x, 0.09, 0.02), tint.lightened(0.1))
	kit.box(Vector3(0, s.y - 0.025, 0), Vector3(s.x + 0.1, 0.05, s.z + 0.1), OAK, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, s.y - 0.06, 0), Vector3(s.x + 0.04, 0.02, s.z + 0.04), WALNUT)
	_papers(kit, Vector3(-s.x * 0.24, s.y, 0.02), 3)
	_mug(kit, Vector3(s.x * 0.3, s.y, -0.08), P.MUSTARD)
	return [[Vector3(0, s.y * 0.5, 0), s]]


## A writing desk: four legs, a panel for modesty, and what somebody was working on.
static func _desk(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	_legs(kit, s, tint.darkened(0.15), 0.06)
	kit.box(Vector3(0, s.y - 0.025, 0), Vector3(s.x, 0.05, s.z), tint, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, s.y - 0.1, 0), Vector3(s.x - 0.12, 0.1, s.z - 0.12), tint.darkened(0.1))
	kit.box(Vector3(0, s.y * 0.6, s.z * 0.5 - 0.1), Vector3(s.x - 0.14, s.y * 0.5, 0.025), tint.darkened(0.06))
	# A blotter, papers and a mug.
	kit.box(Vector3(0, s.y + 0.004, -s.z * 0.12), Vector3(0.62, 0.008, 0.42), P.GREEN.darkened(0.2))
	_papers(kit, Vector3(0.05, s.y + 0.008, -s.z * 0.12), 2)
	_papers(kit, Vector3(-s.x * 0.34, s.y, 0.04), 5)
	_mug(kit, Vector3(s.x * 0.3, s.y, 0.08), P.WHITE)
	return [[Vector3(0, s.y * 0.5, 0), s]]


static func _table(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	_legs(kit, s, tint.darkened(0.12), 0.065)
	kit.box(Vector3(0, s.y - 0.09, 0), Vector3(s.x - 0.12, 0.09, s.z - 0.12), tint.darkened(0.1))
	var count := maxi(roundi(s.z / 0.16), 1)
	for k in count:
		kit.box(Vector3(0, s.y - 0.02, (k + 0.5) * s.z / count - s.z * 0.5), Vector3(s.x, 0.04, s.z / count - 0.006), tint.lightened(0.05 * (k % 2)))
	_mug(kit, Vector3(-s.x * 0.22, s.y, 0.06), P.SKY)
	return [[Vector3(0, s.y * 0.5, 0), s]]


static func _legs(kit: Kit, s: Vector3, tint: Color, thick: float) -> void:
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (s.x * 0.5 - thick * 0.9), (s.y - 0.04) * 0.5, z * (s.z * 0.5 - thick * 0.9)), Vector3(thick, s.y - 0.04, thick), tint)


static func _round_table(kit: Kit, tint: Color) -> Array[Array]:
	kit.tube(Vector3(0, 0.72, 0), Vector3(0, 0.76, 0), 0.5, tint, 24)
	kit.tube(Vector3(0, 0.67, 0), Vector3(0, 0.72, 0), 0.4, tint.darkened(0.15), 24, 0.44)
	kit.tube(Vector3(0, 0.1, 0), Vector3(0, 0.67, 0), 0.055, tint.darkened(0.12), 10)
	for k in 4:
		var way := Vector3(cos(PI * 0.25 + k * PI * 0.5), 0, sin(PI * 0.25 + k * PI * 0.5))
		kit.tube(Vector3(0, 0.18, 0) + way * 0.04, Vector3(0, 0.03, 0) + way * 0.38, 0.034, tint.darkened(0.12), 8, 0.026)
	# Supper for one, some time ago.
	kit.tube(Vector3(0.14, 0.76, 0.18), Vector3(0.14, 0.775, 0.18), 0.07, P.WHITE, 16, 0.12)
	_mug(kit, Vector3(-0.1, 0.76, 0.24), P.TEAL)
	return [[Vector3(0, 0.38, 0), Vector3(0.9, 0.76, 0.9)]]


static func _chair(kit: Kit, tint: Color) -> Array[Array]:
	for x: float in [-0.18, 0.18]:
		kit.box(Vector3(x, 0.22, 0.18), Vector3(0.04, 0.44, 0.04), tint)
		kit.box(Vector3(x, 0.22, -0.19), Vector3(0.04, 0.44, 0.04), tint)
		kit.box(Vector3(x, 0.67, -0.215), Vector3(0.04, 0.48, 0.035), tint, Basis(Vector3.RIGHT, -0.1))
		kit.box(Vector3(x, 0.2, 0), Vector3(0.025, 0.03, 0.34), tint)
	kit.box(Vector3(0, 0.45, 0), Vector3(0.44, 0.045, 0.43), tint.lightened(0.08), Basis.IDENTITY, 0.02)
	for y: float in [0.6, 0.72, 0.85]:
		kit.box(Vector3(0, y, -0.205 - (y - 0.45) * 0.1), Vector3(0.36, 0.075, 0.022), tint.lightened(0.08), Basis(Vector3.RIGHT, -0.1))
	return [[Vector3(0, 0.23, 0), Vector3(0.44, 0.46, 0.44)], [Vector3(0, 0.68, -0.22), Vector3(0.42, 0.46, 0.06)]]


static func _stool(kit: Kit, tint: Color) -> Array[Array]:
	kit.tube(Vector3(0, 0.44, 0), Vector3(0, 0.48, 0), 0.17, tint, 18)
	for k in 3:
		var way := Vector3(sin(k * TAU / 3.0), 0, cos(k * TAU / 3.0))
		kit.tube(way * 0.17, Vector3(0, 0.45, 0) + way * 0.1, 0.018, tint.darkened(0.15), 8)
	return [[Vector3(0, 0.24, 0), Vector3(0.3, 0.48, 0.3)]]


## Moulded seats on one steel rail, as in any waiting room.
static func _seats(kit: Kit, wide: float, tint: Color) -> Array[Array]:
	var count := maxi(roundi(wide / 0.54), 1)
	kit.box(Vector3(0, 0.36, 0), Vector3(wide - 0.1, 0.05, 0.05), P.STEEL_DARK)
	for x: float in [-wide * 0.5 + 0.25, wide * 0.5 - 0.25]:
		kit.tube(Vector3(x, 0.02, 0), Vector3(x, 0.36, 0), 0.022, P.STEEL, 8)
		kit.box(Vector3(x, 0.015, 0), Vector3(0.05, 0.03, 0.44), P.STEEL)
	for k in count:
		var x := (k - (count - 1) * 0.5) * 0.54
		kit.box(Vector3(x, 0.415, 0.02), Vector3(0.48, 0.06, 0.42), tint, Basis(Vector3.RIGHT, -0.05), 0.028)
		kit.box(Vector3(x, 0.66, -0.2), Vector3(0.47, 0.42, 0.05), tint, Basis(Vector3.RIGHT, -0.18), 0.022)
	return [[Vector3(0, 0.22, 0), Vector3(wide, 0.45, 0.46)], [Vector3(0, 0.65, -0.21), Vector3(wide, 0.44, 0.1)]]


## A sofa, or an armchair when it is a metre wide.
static func _sofa(kit: Kit, wide: float, tint: Color) -> Array[Array]:
	var count := maxi(roundi((wide - 0.36) / 0.62), 1)
	var each := (wide - 0.36) / count
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.32, 0.34]:
			kit.tube(Vector3(x * (wide * 0.5 - 0.09), 0, z), Vector3(x * (wide * 0.5 - 0.09), 0.12, z), 0.018, WALNUT, 8, 0.028)
		kit.box(Vector3(x * (wide * 0.5 - 0.09), 0.36, 0.0), Vector3(0.18, 0.5, 0.82), tint, Basis.IDENTITY, 0.06)
		kit.tube(Vector3(x * (wide * 0.5 - 0.09), 0.6, -0.4), Vector3(x * (wide * 0.5 - 0.09), 0.6, 0.42), 0.1, tint, 14)
	kit.box(Vector3(0, 0.22, 0.0), Vector3(wide - 0.3, 0.2, 0.78), tint.darkened(0.12), Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.5, -0.33), Vector3(wide - 0.3, 0.72, 0.16), tint, Basis(Vector3.RIGHT, -0.08), 0.06)
	for k in count:
		var x := (k - (count - 1) * 0.5) * each
		kit.box(Vector3(x, 0.39, 0.06), Vector3(each - 0.015, 0.17, 0.66), tint.lightened(0.07), Basis.IDENTITY, 0.055)
		kit.box(Vector3(x, 0.64, -0.2), Vector3(each - 0.02, 0.38, 0.15), tint.lightened(0.07), Basis(Vector3.RIGHT, -0.16), 0.055)
	if count > 1:
		kit.pillow(Vector3(-wide * 0.5 + 0.38, 0.62, -0.02), Vector3(0.38, 0.15, 0.36), P.MUSTARD, Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, 1.15))
	return [[Vector3(0, 0.24, 0), Vector3(wide, 0.48, 0.84)], [Vector3(0, 0.66, -0.33), Vector3(wide, 0.42, 0.2)]]


static func _low_table(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	_legs(kit, s, tint.darkened(0.12), 0.055)
	kit.box(Vector3(0, s.y - 0.02, 0), Vector3(s.x, 0.04, s.z), tint, Basis.IDENTITY, 0.018)
	kit.box(Vector3(0, s.y * 0.4, 0), Vector3(s.x - 0.12, 0.02, s.z - 0.12), tint.darkened(0.08))
	_papers(kit, Vector3(-s.x * 0.2, s.y, 0.0), 4)
	_mug(kit, Vector3(s.x * 0.28, s.y, 0.08), P.BRICK)
	return [[Vector3(0, s.y * 0.5, 0), s]]


# Standing things

## Shelves of books with gaps where some were taken, some leaning into the space.
static func _bookcase(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	kit.box(Vector3(0, s.y * 0.5, -s.z * 0.5 + 0.01), Vector3(s.x, s.y, 0.02), tint.darkened(0.3))
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * (s.x * 0.5 - 0.016), s.y * 0.5, 0), Vector3(0.032, s.y, s.z), tint)
	kit.box(Vector3(0, s.y - 0.01, 0.01), Vector3(s.x + 0.05, 0.035, s.z + 0.03), tint.lightened(0.05))
	kit.box(Vector3(0, 0.04, s.z * 0.5 - 0.03), Vector3(s.x - 0.06, 0.08, 0.02), tint.darkened(0.12))
	var rows := maxi(roundi((s.y - 0.1) / 0.36), 1)
	var rise := (s.y - 0.1) / rows
	for row in rows:
		var y := 0.09 + row * rise
		kit.box(Vector3(0, y - 0.012, 0), Vector3(s.x - 0.06, 0.024, s.z - 0.02), tint)
		var x := -s.x * 0.5 + 0.05
		var k := 0
		while x < s.x * 0.5 - 0.09:
			var dice := (row * 37 + k * 23 + k * k * 7) % 11
			var thick := 0.026 + 0.005 * (dice % 4)
			var tall := rise * (0.6 + 0.03 * (dice % 6))
			k += 1
			if dice < 2:
				x += 0.09 + 0.05 * dice
				continue
			var lean := 0.22 if dice == 2 and x < s.x * 0.5 - 0.2 else 0.0
			kit.box(Vector3(x + thick * 0.5 + lean * tall * 0.5, y + tall * 0.5, -0.01), Vector3(thick, tall, s.z * 0.66), BOOKS[(dice + row) % BOOKS.size()], Basis(Vector3.BACK, -lean))
			x += thick + 0.002 + lean * tall
	return [[Vector3(0, s.y * 0.5, 0), s]]


## A folding screen of cloth on a steel frame, for some privacy.
static func _screen(kit: Kit, wide: float, tint: Color) -> Array[Array]:
	var count := maxi(roundi(wide / 0.6), 2)
	var each := wide / count
	for k in count:
		var bend := 0.07 * (1.0 if k % 2 == 0 else -1.0)
		var a := Vector3(-wide * 0.5 + k * each, 0, -bend)
		var b := Vector3(a.x + each, 0, bend)
		for foot: Vector3 in [a, b]:
			kit.tube(foot + Vector3(0, 0.03, 0), foot + Vector3(0, 1.72, 0), 0.014, P.STEEL, 8)
			kit.tube(foot + Vector3(0, 0.0, 0), foot + Vector3(0, 0.05, 0), 0.03, P.RUBBER, 10)
		for y: float in [0.22, 1.7]:
			kit.tube(a + Vector3(0, y, 0), b + Vector3(0, y, 0), 0.012, P.STEEL, 6)
		# The cloth is gathered into soft folds.
		var folds := 6
		for n in folds:
			var p := a.lerp(b, float(n) / folds)
			var q := a.lerp(b, float(n + 1) / folds)
			var out := Vector3(0, 0, 0.018 * (1.0 if n % 2 == 0 else -1.0))
			for side: float in [-1.0, 1.0]:
				kit.quad(p + Vector3(0, 0.26, 0) - out, q + Vector3(0, 0.26, 0) + out, q + Vector3(0, 1.67, 0) + out, p + Vector3(0, 1.67, 0) - out, Vector3(0, 0, side), tint.darkened(0.07 * (n % 2)))
	return [[Vector3(0, 0.86, 0), Vector3(wide, 1.72, 0.12)]]


static func _drip(kit: Kit) -> Array[Array]:
	for k in 5:
		var way := Vector3(cos(k * TAU / 5.0), 0, sin(k * TAU / 5.0))
		kit.tube(Vector3(0, 0.09, 0), way * 0.24 + Vector3(0, 0.05, 0), 0.012, P.STEEL, 6)
		kit.tube(way * 0.24, way * 0.24 + Vector3(0, 0.05, 0), 0.02, P.RUBBER, 8)
	kit.tube(Vector3(0, 0.07, 0), Vector3(0, 1.86, 0), 0.012, P.STEEL, 8)
	kit.tube(Vector3(-0.14, 1.86, 0), Vector3(0.14, 1.86, 0), 0.008, P.STEEL, 6)
	kit.pillow(Vector3(0.13, 1.7, 0), Vector3(0.13, 0.24, 0.05), Color("d7e6e6"), Basis.IDENTITY, 10, 4)
	kit.tube(Vector3(0.13, 1.58, 0), Vector3(0.05, 1.05, 0.02), 0.004, LINEN, 5)
	return [[Vector3(0, 0.93, 0), Vector3(0.12, 1.86, 0.12)]]


## A house plant that has gone without water: the leaves hang.
static func _pot_plant(kit: Kit, tint: Color) -> Array[Array]:
	kit.tube(Vector3(0, 0, 0), Vector3(0, 0.3, 0), 0.13, tint, 16, 0.18)
	kit.tube(Vector3(0, 0.27, 0), Vector3(0, 0.32, 0), 0.195, tint.lightened(0.08), 16)
	kit.tube(Vector3(0, 0.315, 0), Vector3(0, 0.325, 0), 0.165, P.SOIL, 16)
	for k in 11:
		var a := k * 2.4
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x)
		var reach := 0.16 + 0.03 * (k % 4)
		var tall := 0.86 - 0.045 * k
		var green := Color("6f8f3c") if k % 3 else Color("a9974a")
		var foot := Vector3(0, 0.32, 0) + out * 0.03
		var bend := Vector3(0, 0.32 + tall * 0.75, 0) + out * reach * 0.7
		var tip := Vector3(0, 0.32 + tall * 0.55, 0) + out * (reach + 0.16)
		kit.tube(foot, bend, 0.008, green.darkened(0.2), 5)
		for way: float in [-1.0, 1.0]:
			kit.quad(bend - out * 0.04, bend + out * 0.09 + side * 0.055, tip, bend + out * 0.09 - side * 0.055, Vector3(0, way, 0) + out * 0.3 * way, green)
	return [[Vector3(0, 0.2, 0), Vector3(0.34, 0.4, 0.34)]]


# Flat on the floor and on the walls. Nobody bumps into these.

static func _rug(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	var y := 0.012
	for part: Array in [[0.0, tint], [0.09, P.CREAM], [0.13, tint.darkened(0.14)], [0.34, tint.lightened(0.12)]]:
		var half := Vector2(s.x * 0.5 - part[0], s.z * 0.5 - part[0])
		kit.plate(PackedVector2Array([-half, Vector2(half.x, -half.y), half, Vector2(-half.x, half.y)]), 0.0, y, part[1], y < 0.013)
		y += 0.003
	# The fringe at both ends.
	var count := roundi(s.z / 0.06)
	for x: float in [-1.0, 1.0]:
		for k in count:
			var z := (k + 0.5) * s.z / count - s.z * 0.5
			kit.quad(Vector3(x * s.x * 0.5, 0.012, z - 0.012), Vector3(x * s.x * 0.5, 0.012, z + 0.012), Vector3(x * (s.x * 0.5 + 0.06), 0.012, z + 0.008), Vector3(x * (s.x * 0.5 + 0.06), 0.012, z - 0.008), Vector3.UP, P.CREAM)
	return []


## Drawn to both sides of a window `size.x` wide and `size.y` tall, whose foot is at y = 0, so that
## the glass between them is as clear and as breakable as before.
static func _curtains(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	var top := s.y + 0.16
	kit.tube(Vector3(-s.x * 0.5 - 0.34, top, 0.09), Vector3(s.x * 0.5 + 0.34, top, 0.09), 0.014, WALNUT, 8)
	for x: float in [-1.0, 1.0]:
		kit.tube(Vector3(x * (s.x * 0.5 + 0.34), top, 0.09), Vector3(x * (s.x * 0.5 + 0.38), top, 0.09), 0.03, WALNUT, 10)
		kit.box(Vector3(x * (s.x * 0.5 + 0.3), top, 0.045), Vector3(0.03, 0.03, 0.09), WALNUT)
		var from := s.x * 0.5 + 0.02
		var folds := 7
		for n in folds:
			var a := from + 0.3 * n / folds
			var b := from + 0.3 * (n + 1) / folds
			var z0 := 0.09 + 0.028 * (1.0 if n % 2 == 0 else -1.0)
			var z1 := 0.18 - z0
			kit.quad(Vector3(x * a, -0.22, z0), Vector3(x * b, -0.22, z1), Vector3(x * b, top + 0.02, z1), Vector3(x * a, top + 0.02, z0), Vector3(0, 0, 1), tint if n % 2 else tint.darkened(0.07))
			kit.quad(Vector3(x * a, -0.22, z0), Vector3(x * b, -0.22, z1), Vector3(x * b, top + 0.02, z1), Vector3(x * a, top + 0.02, z0), Vector3(0, 0, -1), tint.darkened(0.1))
	return []


## A framed view of the country round here: sky, hills, a sun or a pine.
static func _picture(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	_frame(kit, Vector2(s.x, s.y), WALNUT)
	var w := s.x * 0.5 - 0.05
	var h := s.y * 0.5 - 0.05
	_flat(kit, [Vector2(-w, -h), Vector2(w, -h), Vector2(w, h), Vector2(-w, h)], 0.014, Color("a9cfdc"))
	_flat(kit, [Vector2(-w, -h * 0.1), Vector2(-w * 0.45, h * 0.5), Vector2(w * 0.2, -h * 0.1)], 0.016, tint.lightened(0.2))
	_flat(kit, [Vector2(-w * 0.2, -h * 0.1), Vector2(w * 0.4, h * 0.36), Vector2(w, -h * 0.1)], 0.018, tint)
	_flat(kit, [Vector2(-w, -h), Vector2(w, -h), Vector2(w, -h * 0.02), Vector2(-w, -h * 0.12)], 0.020, P.SAGE)
	_flat(kit, [Vector2(-w * 0.62, -h * 0.5), Vector2(-w * 0.34, -h * 0.5), Vector2(-w * 0.48, h * 0.22)], 0.022, P.GREEN)
	return []


static func _frame(kit: Kit, s: Vector2, tint: Color) -> void:
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * (s.x * 0.5 - 0.022), 0, 0.02), Vector3(0.044, s.y, 0.04), tint)
	for y: float in [-1.0, 1.0]:
		kit.box(Vector3(0, y * (s.y * 0.5 - 0.022), 0.02), Vector3(s.x - 0.088, 0.044, 0.036), tint)


static func _flat(kit: Kit, line: Array, z: float, tint: Color) -> void:
	for k in range(1, line.size() - 1):
		kit._tri(Vector3(line[0].x, line[0].y, z), Vector3(line[k].x, line[k].y, z), Vector3(line[k + 1].x, line[k + 1].y, z), Vector3.BACK, tint)


## A cork board with notes, a map with a route on it and some empty pins.
static func _notices(kit: Kit, s: Vector3) -> Array[Array]:
	kit.box(Vector3(0, 0, 0.008), Vector3(s.x - 0.04, s.y - 0.04, 0.016), Color("c79a63"))
	_frame(kit, Vector2(s.x, s.y), OAK)
	var map := Vector2(-s.x * 0.2, 0.0)
	var half := Vector2(s.x * 0.2, s.y * 0.34)
	_flat(kit, [map - half, map + Vector2(half.x, -half.y), map + half, map + Vector2(-half.x, half.y)], 0.019, Color("d9d3a4"))
	_flat(kit, [map - half, map + Vector2(half.x * 0.1, -half.y), map + Vector2(-half.x * 0.3, half.y * 0.2), map + Vector2(-half.x, half.y * 0.5)], 0.021, Color("8fb7b6"))
	var route: Array[Vector2] = [Vector2(-0.1, -0.7), Vector2(0.25, -0.2), Vector2(0.1, 0.25), Vector2(0.7, 0.6)]
	for k in route.size() - 1:
		kit.tube(Vector3(map.x + route[k].x * half.x, route[k].y * half.y, 0.022), Vector3(map.x + route[k + 1].x * half.x, route[k + 1].y * half.y, 0.022), 0.005, CROSS, 5)
	var notes: Array[Vector3] = [Vector3(0.1, 0.24, 0.1), Vector3(0.3, 0.2, -0.08), Vector3(0.12, -0.18, -0.05), Vector3(0.33, -0.2, 0.12)]
	for k in notes.size():
		var at := Vector3(notes[k].x * s.x, notes[k].y * s.y, 0.02)
		var turn := Basis(Vector3.BACK, notes[k].z)
		kit.box(at, Vector3(0.15, 0.2, 0.004), PAPER if k != 2 else Color("f0d27c"), turn)
		for line in 4:
			kit.box(at + turn * Vector3(-0.01, 0.045 - line * 0.03, 0.003), Vector3(0.1 - 0.02 * (line % 2), 0.007, 0.002), INK, turn)
		kit.box(at + turn * Vector3(0, 0.085, 0.006), Vector3(0.016, 0.016, 0.012), CROSS if k % 2 else P.SKY)
	return []


static func _eye_chart(kit: Kit) -> Array[Array]:
	kit.box(Vector3(0, 0, 0.006), Vector3(0.4, 0.66, 0.012), LINEN.lightened(0.3))
	for y: float in [-0.335, 0.335]:
		kit.box(Vector3(0, y, 0.01), Vector3(0.42, 0.02, 0.02), INK)
	var y := 0.24
	for row in 6:
		var tall := 0.09 - row * 0.013
		for k in row + 1:
			var x := (k - row * 0.5) * tall * 1.35
			# A tumbling E: a stem and three arms, turned a quarter each time.
			var turn := Basis(Vector3.BACK, ((row * 2 + k * 3) % 4) * PI * 0.5)
			var at := Vector3(x, y, 0.014)
			kit.box(at + turn * Vector3(-tall * 0.35, 0, 0), Vector3(tall * 0.2, tall * 0.9, 0.002), INK, turn)
			for arm: float in [-1.0, 0.0, 1.0]:
				kit.box(at + turn * Vector3(0.05 * tall, arm * tall * 0.36, 0), Vector3(tall * 0.7, tall * 0.18, 0.002), INK, turn)
		y -= tall * 0.75 + 0.045
	return []


## Pegs with two work jackets and a hard hat.
static func _coats(kit: Kit, tint: Color) -> Array[Array]:
	kit.box(Vector3(0, 0, 0.012), Vector3(1.3, 0.12, 0.024), OAK)
	for k in 5:
		var x := -0.52 + k * 0.26
		kit.tube(Vector3(x, 0, 0.02), Vector3(x, 0.03, 0.1), 0.012, WALNUT, 8, 0.016)
	for k in 2:
		var x := -0.52 + k * 0.52
		var cloth := tint if k == 0 else P.MUSTARD.darkened(0.1)
		kit.pillow(Vector3(x, -0.36, 0.09), Vector3(0.42, 0.78, 0.15), cloth, Basis.IDENTITY, 14, 6)
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(x + side * 0.15, -0.1, 0.09), Vector3(x + side * 0.24, -0.66, 0.08), 0.06, cloth.darkened(0.08), 10, 0.05)
		kit.box(Vector3(x, -0.56, 0.16), Vector3(0.38, 0.05, 0.012), Color("e8e6c4"))
		kit.box(Vector3(x, -0.02, 0.1), Vector3(0.14, 0.06, 0.08), cloth.darkened(0.2), Basis.IDENTITY, 0.02)
	kit.pillow(Vector3(0.52, 0.0, 0.14), Vector3(0.24, 0.24, 0.2), tint, Basis.IDENTITY, 14, 6)
	kit.box(Vector3(0.52, 0.0, 0.07), Vector3(0.29, 0.32, 0.02), tint.darkened(0.12), Basis.IDENTITY, 0.009)
	return []


# Small things on tables

static func _papers(kit: Kit, at: Vector3, count: int) -> void:
	for k in count:
		kit.box(at + Vector3(0.012 * (k % 3), 0.002 + k * 0.0035, 0.008 * (k % 2)), Vector3(0.21, 0.003, 0.297), PAPER.darkened(0.03 * (k % 2)), Basis(Vector3.UP, 0.1 * (k % 3) - 0.08))
	var top := at + Vector3(0.012 * ((count - 1) % 3), 0.0045 + (count - 1) * 0.0035, 0)
	for line in 5:
		kit.box(top + Vector3(0, 0, -0.09 + line * 0.035), Vector3(0.13 - 0.03 * (line % 2), 0.001, 0.006), INK)


static func _mug(kit: Kit, at: Vector3, tint: Color) -> void:
	kit.tube(at, at + Vector3(0, 0.095, 0), 0.04, tint, 14)
	kit.tube(at + Vector3(0, 0.094, 0), at + Vector3(0, 0.0965, 0), 0.034, Color("4a3527"), 14)
	for part: Array in [[Vector3(0.036, 0.075, 0), Vector3(0.068, 0.07, 0)], [Vector3(0.068, 0.07, 0), Vector3(0.068, 0.032, 0)], [Vector3(0.068, 0.032, 0), Vector3(0.036, 0.025, 0)]]:
		kit.tube(at + part[0], at + part[1], 0.007, tint, 6)


# As they were

static func _beam(kit: Kit, s: Vector3) -> Array[Array]:
	# A steel joist from wall to wall, for the high lights to hang on.
	kit.box(Vector3(0, -0.02, 0), Vector3(0.26, 0.05, s.z), P.STEEL_DARK)
	kit.box(Vector3(0, 0.12, 0), Vector3(0.08, 0.24, s.z), P.STEEL_DARK)
	kit.box(Vector3(0, 0.26, 0), Vector3(0.26, 0.05, s.z), P.STEEL_DARK)
	return []


## What a room is for, flat on its wall: a red cross or a gold shield.
static func _plaque(kit: Kit, tint: Color) -> Array[Array]:
	kit.box(Vector3(0, 0, 0.015), Vector3(0.8, 0.8, 0.03), P.WHITE if tint == CROSS else P.NAVY)
	if tint == CROSS:
		kit.box(Vector3(0, 0, 0.04), Vector3(0.56, 0.18, 0.025), CROSS)
		kit.box(Vector3(0, 0, 0.04), Vector3(0.18, 0.56, 0.025), CROSS)
	else:
		kit.box(Vector3(0, 0.05, 0.04), Vector3(0.42, 0.36, 0.025), tint)
		kit.box(Vector3(0, -0.13, 0.04), Vector3(0.3, 0.3, 0.024), tint, Basis(Vector3.BACK, PI * 0.25))
	return []


static func _rail(kit: Kit, s: Vector3, tint: Color) -> Array[Array]:
	for k in 4:
		kit.box(Vector3((k / 3.0 - 0.5) * (s.x - 0.06), s.y * 0.5, 0), Vector3(0.06, s.y, 0.06), tint)
	for y: float in [0.5, 1.0]:
		kit.box(Vector3(0, s.y * y - 0.03, 0), Vector3(s.x, 0.06, 0.06), tint)
	return [[Vector3(0, s.y * 0.5, 0), Vector3(s.x, s.y, 0.08)]]
