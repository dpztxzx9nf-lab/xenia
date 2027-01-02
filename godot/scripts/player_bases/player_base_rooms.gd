extends RefCounted
## The buildings of a compound: the workshop that stands around each machine, the home, the
## watchtower and the ammo bench. player_base_mesh.gd keeps what is drawn here and raises it, and
## asks `solids` for what somebody can walk into, so what is seen and what is solid stay together.
##
## +z is the front, which looks into the yard, and y = 0 the top of the pad.

const Kit := preload("res://scripts/map_kit.gd")
const Surface := preload("res://scripts/world_gen/surfaces/surface_pbr.gd")

const STEEL := Color("59636E")
const DARK := Color("333B44")
const RUBBER := Color("23272C")
const CONCRETE := Color("A8A59B")
const WOOD := Color("9A6B3E")
const FLOOR := Color("8A6238")
const HAZARD := Color("E8AE2C")
const OLIVE := Color("66704A")
const CREAM := Color("E4DAC3")
const ROOF := Color("4A4F57")
const SHINGLE := Color("6B4A3C")
const RED := Color("C8443A")
const FRIDGE_COAT := Color("D9E2DC")
const CLOTH := Color("7A3B34")

# A workshop
const WIDE := 1.8  # Half of it.
const BACK := -1.72
const FRONT := 1.45
const LOW := 2.75  # The roof at the back, and in front.
const HIGH := 3.15
const THICK := 0.12
# The garage, which has its own size.
const GARAGE := {"wide": 2.36, "back": -2.68, "front": 1.5, "low": 3.05, "high": 3.4}
# The home
const HALF := 2.45
const TALL := 2.75
const WALL := 0.16
const DOOR := Vector3(-0.95, 1.05, 2.15)  # Its middle, how wide and how high.
const PARAPET := 0.95
const PANTRY := Vector3(2.03, 0, 1.76)  # Both stand along the right wall and open into the room.
const PANTRY_SIZE := Vector3(0.5, 1.95, 0.96)
const FRIDGE := Vector3(1.96, 0, -1.2)
const FRIDGE_SIZE := Vector3(0.62, 1.72, 0.68)
const SHELVES: Array[float] = [0.14, 0.6, 1.04, 1.48]
const HATCH := Vector2(1.45, 2.45)  # The gap in the parapet for the ladder, from here to there.
const LADDER_X := 1.95
# The bunkhouse, in the same four walls
const BUNKS: Array[Array] = [
	[Vector3(-1.2, 0, -1.8), 0.0, Vector3(-1.2, 0, -0.95)],
	[Vector3(1.05, 0, -1.8), 0.0, Vector3(0.9, 0, -0.95)],
	[Vector3(1.8, 0, 0.35), PI * 0.5, Vector3(0.95, 0, 0.35)],
	[Vector3(-1.8, 0, 0.35), -PI * 0.5, Vector3(-0.95, 0, 0.35)],
	[Vector3(0.2, 0, 1.55), PI, Vector3(0.2, 0, 0.7)],
]
const BUNK_TOPS: Array[float] = [0.5, 1.52]
const BENCH := Vector3(1.0, 0.46, 2.78)
const BENCH_SEATS: Array[float] = [0.68, 1.36]
# The tower
const DECK := 1.6  # Half of it.
const RAIL := 1.05
const GAP := 0.5  # Half of the opening for the ladder.


static func _paint(tint: Color, kind := Surface.Kind.STEEL) -> Color:
	return Surface.marked(tint, kind)


static func shop(kind: String) -> Dictionary:
	return GARAGE if kind == "garage" else {"wide": WIDE, "back": BACK, "front": FRONT, "low": LOW, "high": HIGH}


## Whether a machine stands in a workshop of its own.
static func has_shop(kind: String) -> bool:
	return kind in ["generator", "gunsmith", "vault", "armory", "garage"]


## What is solid of a station's building, as [size, middle, pitch]. `walls` can be broken with the
## station, `plain` are roofs and floors that nobody tears down.
static func solids(kind: String, t: int, deck := 0.0) -> Dictionary:
	var walls: Array[Array] = []
	var plain: Array[Array] = []
	if has_shop(kind):
		var s := shop(kind)
		var deep: float = s["front"] - s["back"]
		var mid: float = (s["front"] + s["back"]) * 0.5
		walls.append([Vector3(s["wide"] * 2.0, s["low"], THICK), Vector3(0, s["low"] * 0.5, s["back"]), 0.0])
		for side: float in [-1.0, 1.0]:
			if t > 1:
				walls.append([Vector3(THICK, s["low"], deep), Vector3(side * s["wide"], s["low"] * 0.5, mid), 0.0])
			else:
				walls.append([Vector3(0.14, s["high"], 0.14), Vector3(side * s["wide"], s["high"] * 0.5, s["front"]), 0.0])
		plain.append([Vector3(s["wide"] * 2.0 + 0.3, 0.1, deep + 0.5), Vector3(0, (s["low"] + s["high"]) * 0.5 + 0.05, mid + 0.05), -_pitch(s)])
	elif kind == "home":
		for part in _home_walls():
			walls.append([part[1], part[0], 0.0])
		plain.append([Vector3(HALF * 2.0, 0.16, HALF * 2.0), Vector3(0, TALL + 0.08, 0), 0.0])
		if t > 2:
			for part in _parapet():
				plain.append([part[1], part[0], 0.0])
		for part in _fittings(t):
			plain.append([part[1], part[0], 0.0])
	elif kind == "bunkhouse":
		for part in _home_walls():
			walls.append([part[1], part[0], 0.0])
		plain.append([Vector3(HALF * 2.0, 0.16, HALF * 2.0), Vector3(0, TALL + 0.08, 0), 0.0])
		for k in mini(t, BUNKS.size()):
			var long: bool = BUNKS[k][1] == 0.0
			plain.append([Vector3(2.0 if long else 0.9, 1.6, 0.9 if long else 2.0), (BUNKS[k][0] as Vector3) + Vector3.UP * 0.8, 0.0])
		plain.append([Vector3(1.5, 0.46, 0.4), Vector3(BENCH.x, 0.23, BENCH.z), 0.0])
	elif kind == "tower":
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				walls.append([Vector3(0.26, deck, 0.26), Vector3(x * (DECK - 0.12), deck * 0.5, z * (DECK - 0.12)), 0.0])
		plain.append([Vector3(DECK * 2.0, 0.16, DECK * 2.0), Vector3(0, deck - 0.08, 0), 0.0])
		for part in _rails(deck):
			plain.append([part[1], part[0], 0.0])
		if t > 1:
			plain.append([Vector3(DECK * 2.0 + 0.5, 0.12, DECK * 2.0 + 0.5), Vector3(0, deck + 2.45, 0), 0.0])
	return {"walls": walls, "plain": plain}


static func _pitch(s: Dictionary) -> float:
	return atan2(float(s["high"]) - float(s["low"]), float(s["front"]) - float(s["back"]))


# Workshops

## Sheet metal with ribs that stand out on both sides. It lies in the plane of `turn`'s x and y.
static func _sheet(kit: Kit, at: Vector3, size: Vector2, tint: Color, turn := Basis.IDENTITY) -> void:
	kit.box(at, Vector3(size.x, size.y, 0.04), tint, turn, 0.0)
	var count := maxi(2, roundi(size.x / 0.3))
	for k in count:
		var x := (k + 0.5) / count * size.x - size.x * 0.5
		kit.box(at + turn * Vector3(x, 0, 0), Vector3(0.09, size.y, THICK), tint.darkened(0.07) if k % 2 else tint, turn, 0.0)


## A shelter with a back wall at the first tier, a workshop with walls and lights at the second, and
## a proper building with a sign board and a flat top at the third.
static func draw_shop(kit: Kit, kind: String, t: int, trim: Color, accent: Color) -> void:
	var s := shop(kind)
	var wide: float = s["wide"]
	var back: float = s["back"]
	var front: float = s["front"]
	var low: float = s["low"]
	var high: float = s["high"]
	var deep := front - back
	var mid := (front + back) * 0.5
	var steel := _paint(STEEL)
	var dark := _paint(DARK)
	var stone := _paint(CONCRETE, Surface.Kind.FORMED)
	var bunker := kind == "vault"
	var sheet := trim.lerp(STEEL, 0.6)  # Plain metal with a cast of the base's own color.
	var foot := 0.0 if t == 1 else 0.85 if not bunker else low
	# The back wall, and the side walls from the second tier on.
	if foot > 0.0:
		kit.box(Vector3(0, foot * 0.5, back), Vector3(wide * 2.0 + 0.1, foot, 0.2), stone, Basis.IDENTITY, 0.03)
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * wide, foot * 0.5, mid), Vector3(0.2, foot, deep), stone, Basis.IDENTITY, 0.03)
	if low - foot > 0.1:
		_sheet(kit, Vector3(0, (low + foot) * 0.5, back), Vector2(wide * 2.0, low - foot), sheet)
		if t > 1:
			for side: float in [-1.0, 1.0]:
				_sheet(kit, Vector3(side * wide, (low + foot) * 0.5, mid), Vector2(deep, low - foot), sheet, Basis(Vector3.UP, PI * 0.5))
	for side: float in [-1.0, 1.0]:
		if t > 1:
			# What is over the side walls, up to the slope of the roof.
			for face: float in [-0.05, 0.05]:
				var x := side * wide + face
				kit.quad(Vector3(x, low, back), Vector3(x, low, front), Vector3(x, high, front), Vector3(x, low + 0.01, back), Vector3(face, 0, 0), sheet.darkened(0.05))
		for end: Array in [[back, low], [front, high]]:
			kit.box(Vector3(side * wide, float(end[1]) * 0.5, end[0]), Vector3(0.16, end[1], 0.16), steel if t > 1 else _paint(WOOD, Surface.Kind.WOOD), Basis.IDENTITY, 0.0)
	var pitch := Basis(Vector3.RIGHT, -_pitch(s))
	kit.box(Vector3(0, (low + high) * 0.5 + 0.06, mid + 0.05), Vector3(wide * 2.0 + 0.36, 0.07, deep + 0.56), _paint(ROOF if t > 1 else STEEL, Surface.Kind.METAL_ROOF), pitch, 0.0)
	for k in 3:
		var z := lerpf(back, front, k * 0.5)
		kit.box(Vector3(0, lerpf(low, high, k * 0.5) - 0.05, z), Vector3(wide * 2.0, 0.12, 0.1), dark, Basis.IDENTITY, 0.0)
	if t == 1:
		# Braces at the corners, and one lamp.
		for side: float in [-1.0, 1.0]:
			kit.tube(Vector3(side * wide, high - 0.6, front), Vector3(side * (wide - 0.55), high - 0.08, front), 0.035, dark, 5)
	else:
		# A painted edge along the floor.
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * (wide - 0.24), 0.008, mid), Vector3(0.08, 0.016, deep - 0.2), HAZARD, Basis.IDENTITY, 0.0)
	if t > 2:
		# Shoulders beside the opening, a board over it, and a flat rim round the roof.
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * (wide - 0.02), high * 0.5, front + 0.06), Vector3(0.34, high, 0.3), stone, Basis.IDENTITY, 0.04)
			kit.box(Vector3(side * (wide + 0.02), (low + high + 0.3) * 0.5, mid), Vector3(0.14, high - low + 0.4, deep + 0.4), trim, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, high + 0.12, front + 0.14), Vector3(wide * 2.0 + 0.36, 0.56, 0.2), trim, Basis.IDENTITY, 0.03)
		kit.box(Vector3(0, high + 0.42, front + 0.14), Vector3(wide * 2.0 + 0.44, 0.08, 0.28), steel, Basis.IDENTITY, 0.0)
		# A vent with a hood on top.
		kit.box(Vector3(wide * 0.45, low + 0.42, back + 0.8), Vector3(0.62, 0.5, 0.62), steel, Basis.IDENTITY, 0.03)
		kit.box(Vector3(wide * 0.45, low + 0.7, back + 0.8), Vector3(0.78, 0.07, 0.78), dark, Basis.IDENTITY, 0.0)
	if kind == "generator":
		# The exhaust goes out through the roof.
		for k in t:
			var x := -0.8 + k * 0.32
			kit.tube(Vector3(x, 2.15, -0.3), Vector3(x, high + 0.65, -0.3), 0.09, steel, 8)
			kit.tube(Vector3(x, high + 0.62, -0.3), Vector3(x, high + 0.8, -0.3), 0.15, dark, 8, 0.1)
	kit.batch = "lit"
	for k in (1 if t == 1 else 2):
		var x := 0.0 if t == 1 else (k - 0.5) * wide
		kit.box(Vector3(x, high - 0.17, front - 0.5), Vector3(0.9, 0.05, 0.14), accent.lightened(0.5), Basis.IDENTITY, 0.0)
	if t > 2:
		kit.box(Vector3(0, high - 0.2, front + 0.2), Vector3(wide * 2.0 - 0.5, 0.045, 0.03), accent, Basis.IDENTITY, 0.0)
	kit.batch = "main"
	_dress_shop(kit, kind, t, s)


## What hangs and stands along the walls of each.
static func _dress_shop(kit: Kit, kind: String, t: int, s: Dictionary) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(DARK)
	var back: float = s["back"] + 0.12
	var wide: float = s["wide"]
	if kind == "generator" and t > 1:
		# A breaker board with its cables.
		kit.box(Vector3(wide - 0.16, 1.45, -0.7), Vector3(0.12, 0.8, 0.6), steel, Basis.IDENTITY, 0.02)
		for k in 3:
			kit.tube(Vector3(wide - 0.14, 1.85, -0.9 + k * 0.2), Vector3(wide - 0.14, float(s["low"]) - 0.05, -0.9 + k * 0.2), 0.024, _paint(RUBBER, Surface.Kind.PLAIN), 5)
	if kind == "garage" and t > 1:
		for k in 2 + t:
			var x := -1.0 + k * 0.42
			kit.box(Vector3(x, 1.95, back), Vector3(0.05, 0.42, 0.03), dark, Basis.IDENTITY, 0.0)
			kit.box(Vector3(x, 2.18, back), Vector3(0.14, 0.09, 0.035), _paint(RED if k % 2 else STEEL), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 1.94, back - 0.03), Vector3(2.4, 0.72, 0.03), _paint(WOOD, Surface.Kind.WOOD), Basis.IDENTITY, 0.0)
	if kind == "vault" and t > 2:
		for side: float in [-1.0, 1.0]:
			for k in 5:
				kit.tube(Vector3(side * (wide - 0.3 - k * 0.11), 0.0, back + 0.02), Vector3(side * (wide - 0.3 - k * 0.11), 2.5, back + 0.02), 0.02, steel, 5)


static func draw_armory(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(DARK)
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	var olive := _paint(OLIVE)
	var brass := _paint(Color("C99A45"))
	kit.box(Vector3(0, 0.92, -0.9), Vector3(2.5, 0.09, 0.85), wood, Basis.IDENTITY, 0.02)
	for x: float in [-1.14, 1.14]:
		kit.box(Vector3(x, 0.44, -0.9), Vector3(0.09, 0.88, 0.78), steel, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.26, -0.9), Vector3(2.2, 0.05, 0.75), steel, Basis.IDENTITY, 0.0)
	# One press for every tier: a frame, a ram with a lever, and a tray of rounds under it.
	for k in t:
		var x := -0.8 + k * 0.62
		kit.box(Vector3(x, 1.0, -0.95), Vector3(0.36, 0.08, 0.42), dark, Basis.IDENTITY, 0.02)
		for side: float in [-0.12, 0.12]:
			kit.tube(Vector3(x + side, 1.02, -1.0), Vector3(x + side, 1.56, -1.0), 0.026, steel, 6)
		kit.box(Vector3(x, 1.58, -1.0), Vector3(0.36, 0.12, 0.2), trim, Basis.IDENTITY, 0.02)
		kit.tube(Vector3(x, 1.24, -1.0), Vector3(x, 1.54, -1.0), 0.045, dark, 8)
		kit.tube(Vector3(x + 0.18, 1.58, -1.0), Vector3(x + 0.3, 1.78, -0.72), 0.018, steel, 5)
		kit.tube(Vector3(x + 0.3, 1.78, -0.72), Vector3(x + 0.31, 1.8, -0.68), 0.04, _paint(RED), 6)
		for n in 6:
			kit.tube(Vector3(x - 0.13 + (n % 3) * 0.13, 0.97, -0.66 + (n / 3) * 0.1), Vector3(x - 0.13 + (n % 3) * 0.13, 1.07, -0.66 + (n / 3) * 0.1), 0.02, brass, 6, 0.012)
	# Tins under the bench and on the shelf.
	for k in 4:
		kit.box(Vector3(-0.8 + k * 0.52, 0.42, -0.9), Vector3(0.42, 0.26, 0.3), olive.darkened(0.05 * (k % 3)), Basis.IDENTITY, 0.02)
		kit.box(Vector3(-0.8 + k * 0.52, 0.56, -0.9), Vector3(0.44, 0.04, 0.32), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 2.0, -1.5), Vector3(2.8, 0.05, 0.34), wood, Basis.IDENTITY, 0.0)
	for k in 3 + t:
		kit.box(Vector3(-1.15 + k * 0.42, 2.13, -1.5), Vector3(0.34, 0.2, 0.24), [olive, _paint(HAZARD), trim][k % 3], Basis.IDENTITY, 0.02)
	kit.batch = "lit"
	kit.box(Vector3(0, 1.9, -1.36), Vector3(1.8, 0.03, 0.05), accent.lightened(0.4), Basis.IDENTITY, 0.0)
	kit.batch = "main"


# The home

## The four walls with a door and windows let in, as [middle, size].
static func _home_walls() -> Array[Array]:
	var found: Array[Array] = []
	var z := HALF - WALL * 0.5
	_pierce(found, true, z, [[DOOR.x - DOOR.y * 0.5, DOOR.x + DOOR.y * 0.5, 0.0, DOOR.z], [0.1, 1.2, 0.95, 2.0]])
	_pierce(found, true, -z, [[0.35, 1.75, 1.25, 2.05]])
	_pierce(found, false, z, [[-0.4, 0.9, 0.95, 2.0]])
	_pierce(found, false, -z, [[0.35, 1.45, 1.15, 2.0]])
	return found


## One wall. `cuts` are [from, to, low, high], from left to right.
static func _pierce(found: Array[Array], along_x: bool, at: float, cuts: Array) -> void:
	var piece := func(a: float, b: float, low: float, high: float) -> void:
		if b - a > 0.01 and high - low > 0.01:
			var mid := Vector3((a + b) * 0.5, (low + high) * 0.5, at)
			var size := Vector3(b - a, high - low, WALL)
			found.append([mid, size] if along_x else [Vector3(mid.z, mid.y, mid.x), Vector3(size.z, size.y, size.x)])
	var reach := HALF if along_x else HALF - WALL
	var from := -reach
	for cut: Array in cuts:
		piece.call(from, cut[0], 0.0, TALL)
		piece.call(cut[0], cut[1], 0.0, cut[2])
		piece.call(cut[0], cut[1], cut[3], TALL)
		from = cut[1]
	piece.call(from, reach, 0.0, TALL)


static func _parapet() -> Array[Array]:
	var y := TALL + 0.16 + PARAPET * 0.5
	var z := HALF - 0.09
	var found: Array[Array] = [
		[Vector3(0, y, -z), Vector3(HALF * 2.0, PARAPET, 0.18)],
		[Vector3(-z, y, 0), Vector3(0.18, PARAPET, HALF * 2.0 - 0.36)],
		[Vector3(z, y, 0), Vector3(0.18, PARAPET, HALF * 2.0 - 0.36)],
		[Vector3((HATCH.x - HALF) * 0.5, y, z), Vector3(HATCH.x + HALF, PARAPET, 0.18)],
	]
	return found


## Bed, desk, pantry, kitchen, fridge and stand: what cannot be walked through in there, as [middle, size, name].
static func _fittings(t: int) -> Array[Array]:
	var found: Array[Array] = [
		[Vector3(-1.25, 0.28, -1.8), Vector3(2.0, 0.55, 0.9), "bed"],
		[Vector3(-1.95, 0.38, 0.75), Vector3(0.6, 0.76, 1.2), "desk"],
		[PANTRY + Vector3.UP * PANTRY_SIZE.y * 0.5, PANTRY_SIZE, "pantry"],
	]
	if t > 1:
		found.append([Vector3(1.35, 0.46, -1.95), Vector3(1.8, 0.92, 0.62), "stove"])
		found.append([FRIDGE + Vector3.UP * FRIDGE_SIZE.y * 0.5, FRIDGE_SIZE, "fridge"])
	if t > 2:
		found.append([Vector3(2.0, 0.8, 0.85), Vector3(0.5, 1.6, 0.6), "armor"])
	return found


## The same by what they are used for.
static func fitting_boxes(t: int) -> Dictionary:
	var found := {}
	for part in _fittings(t):
		found[part[2]] = AABB(part[0] - part[1] * 0.5, part[1])
	return found


## What somebody can do in a home of this tier, and where they stand for it.
static func uses(t: int) -> Dictionary:
	var found := {"bed": Vector3(-1.1, 0, -0.95), "desk": Vector3(-1.2, 0, 0.75), "pantry": Vector3(1.05, 0, 1.75)}
	if t > 1:
		found["stove"] = Vector3(0.95, 0, -1.15)
		found["fridge"] = Vector3(0.95, 0, -0.95)
	if t > 2:
		found["armor"] = Vector3(1.25, 0, 0.85)
	return found


static func draw_home(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var skin := _paint(trim.darkened(0.04), Surface.Kind.WOOD if t == 1 else Surface.Kind.SIDING if t == 2 else Surface.Kind.STUCCO)
	var inner := _paint(CREAM, Surface.Kind.PLAIN)
	var white := _paint(Color("F0EADB"), Surface.Kind.PLAIN)
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	var stone := _paint(CONCRETE, Surface.Kind.FORMED)
	# Every wall has its outer coat and a lighter one inside.
	for part in _home_walls():
		var at: Vector3 = part[0]
		var size: Vector3 = part[1]
		var out := Vector3(0, 0, signf(at.z)) if is_equal_approx(size.z, WALL) and absf(at.z) > HALF - WALL else Vector3(signf(at.x), 0, 0)
		var slim := size - out.abs() * WALL * 0.5
		kit.box(at + out * WALL * 0.25, slim, skin, Basis.IDENTITY, 0.0)
		kit.box(at - out * WALL * 0.25, slim, inner, Basis.IDENTITY, 0.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (HALF - 0.05), TALL * 0.5, z * (HALF - 0.05)), Vector3(0.2, TALL, 0.2), white if t > 1 else wood, Basis.IDENTITY, 0.0)
	# Floor boards, a skirting of concrete and a ceiling.
	for k in 12:
		kit.box(Vector3(-2.09 + k * 0.38, 0.012, 0), Vector3(0.365, 0.024, HALF * 2.0 - WALL * 2.0), _paint(FLOOR.darkened(0.06 * (k * 7 % 3)), Surface.Kind.WOOD), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, TALL + 0.06, 0), Vector3(HALF * 2.0 - 0.02, 0.1, HALF * 2.0 - 0.02), white, Basis.IDENTITY, 0.0)
	# Frames, sills and shutters.
	_frame(kit, Vector3(DOOR.x, DOOR.z * 0.5, HALF), Vector2(DOOR.y, DOOR.z), Basis.IDENTITY, white, false)
	_frame(kit, Vector3(0.65, 1.475, HALF), Vector2(1.1, 1.05), Basis.IDENTITY, white, true)
	_frame(kit, Vector3(1.05, 1.65, -HALF), Vector2(1.4, 0.8), Basis(Vector3.UP, PI), white, true)
	_frame(kit, Vector3(HALF, 1.475, 0.25), Vector2(1.3, 1.05), Basis(Vector3.UP, PI * 0.5), white, true)
	_frame(kit, Vector3(-HALF, 1.575, 0.9), Vector2(1.1, 0.85), Basis(Vector3.UP, -PI * 0.5), white, true)
	if t > 2:
		for part in _parapet():
			kit.box(part[0], part[1], skin, Basis.IDENTITY, 0.0)
			kit.box((part[0] as Vector3) + Vector3.UP * (PARAPET * 0.5 + 0.03), (part[1] as Vector3) * Vector3(1, 0, 1) + Vector3(0.08, 0.07, 0.08), stone, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, TALL + 0.135, 0), Vector3(HALF * 2.0 - 0.3, 0.05, HALF * 2.0 - 0.3), _paint(ROOF, Surface.Kind.SLABS), Basis.IDENTITY, 0.0)
		# Sandbags on the two sides that look out over the wall.
		for k in 6:
			kit.pillow(Vector3(-1.9 + k * 0.62, TALL + PARAPET + 0.34, -HALF + 0.1), Vector3(0.6, 0.24, 0.34), Color("C9B98F").darkened(0.05 * (k % 3)), Basis.IDENTITY, 8, 4)
	else:
		_gable(kit, t, skin)
	# The porch: a step and a roof on two posts.
	if t > 1:
		for x: float in [-1.75, -0.15]:
			kit.box(Vector3(x, 1.22, HALF + 0.85), Vector3(0.11, 2.44, 0.11), white, Basis.IDENTITY, 0.0)
		kit.box(Vector3(DOOR.x, 2.5, HALF + 0.5), Vector3(1.95, 0.08, 1.1), _paint(SHINGLE if t == 2 else ROOF, Surface.Kind.SHINGLE if t == 2 else Surface.Kind.METAL_ROOF), Basis(Vector3.RIGHT, 0.14), 0.0)
	kit.box(Vector3(DOOR.x, -0.7, HALF + 0.5), Vector3(1.9, 1.4, 1.0), stone, Basis.IDENTITY, 0.0)
	kit.box(Vector3(DOOR.x, 0.02, HALF + 0.42), Vector3(0.8, 0.03, 0.5), _paint(CLOTH, Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
	_furnish(kit, t, trim, accent)


# The bunkhouse

## Every bed of that tier: [where to stand beside it, the top of the mattress, which way it lies].
static func beds(t: int) -> Array[Array]:
	var found: Array[Array] = []
	for k in mini(t, BUNKS.size()):
		for high in BUNK_TOPS:
			found.append([BUNKS[k][2], (BUNKS[k][0] as Vector3) + Vector3.UP * high, float(BUNKS[k][1])])
	return found


## Rough boards and a tin roof with a stove pipe, bunks in twos along the walls, a bench by the door.
static func draw_bunkhouse(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var boards := _paint(WOOD.lerp(trim, 0.3).darkened(0.08), Surface.Kind.WOOD)
	var inner := _paint(WOOD.lightened(0.22), Surface.Kind.WOOD)
	var wood := _paint(WOOD.darkened(0.1), Surface.Kind.WOOD)
	var steel := _paint(STEEL)
	var dark := _paint(DARK)
	var stone := _paint(CONCRETE, Surface.Kind.FORMED)
	for part in _home_walls():
		var at: Vector3 = part[0]
		var size: Vector3 = part[1]
		var along := is_equal_approx(size.z, WALL) and absf(at.z) > HALF - WALL
		var out := Vector3(0, 0, signf(at.z)) if along else Vector3(signf(at.x), 0, 0)
		var slim := size - out.abs() * WALL * 0.5
		kit.box(at + out * WALL * 0.25, slim, boards, Basis.IDENTITY, 0.0)
		kit.box(at - out * WALL * 0.25, slim, inner, Basis.IDENTITY, 0.0)
		# Battens over the joints.
		var long := size.x if along else size.z
		for k in floori(long / 0.42):
			var aside := (k + 0.5) * 0.42 - floorf(long / 0.42) * 0.21
			kit.box(at + out * (WALL * 0.5 + 0.012) + (Vector3(aside, 0, 0) if along else Vector3(0, 0, aside)), Vector3(0.05, size.y, 0.05), boards.darkened(0.12), Basis.IDENTITY, 0.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (HALF - 0.05), TALL * 0.5, z * (HALF - 0.05)), Vector3(0.2, TALL, 0.2), wood, Basis.IDENTITY, 0.0)
	for k in 12:
		kit.box(Vector3(-2.09 + k * 0.38, 0.012, 0), Vector3(0.365, 0.024, HALF * 2.0 - WALL * 2.0), _paint(FLOOR.darkened(0.12 + 0.06 * (k * 7 % 3)), Surface.Kind.WOOD), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, TALL + 0.06, 0), Vector3(HALF * 2.0 - 0.02, 0.1, HALF * 2.0 - 0.02), inner, Basis.IDENTITY, 0.0)
	_frame(kit, Vector3(DOOR.x, DOOR.z * 0.5, HALF), Vector2(DOOR.y, DOOR.z), Basis.IDENTITY, wood, false)
	_frame(kit, Vector3(0.65, 1.475, HALF), Vector2(1.1, 1.05), Basis.IDENTITY, wood, true)
	_frame(kit, Vector3(1.05, 1.65, -HALF), Vector2(1.4, 0.8), Basis(Vector3.UP, PI), wood, true)
	_frame(kit, Vector3(HALF, 1.475, 0.25), Vector2(1.3, 1.05), Basis(Vector3.UP, PI * 0.5), wood, true)
	_frame(kit, Vector3(-HALF, 1.575, 0.9), Vector2(1.1, 0.85), Basis(Vector3.UP, -PI * 0.5), wood, true)
	_gable(kit, 1, boards)
	kit.box(Vector3(DOOR.x, -0.7, HALF + 0.5), Vector3(1.9, 1.4, 1.0), stone, Basis.IDENTITY, 0.0)
	# The bench by the door.
	kit.box(Vector3(BENCH.x, BENCH.y - 0.03, BENCH.z), Vector3(1.5, 0.06, 0.38), wood.lightened(0.12), Basis.IDENTITY, 0.01)
	for side: float in [-0.6, 0.6]:
		kit.box(Vector3(BENCH.x + side, -0.47, BENCH.z), Vector3(0.09, 1.8, 0.32), wood, Basis.IDENTITY, 0.0)
	for k in mini(t, BUNKS.size()):
		kit.frame = Transform3D(Basis(Vector3.UP, BUNKS[k][1]), BUNKS[k][0])
		_draw_double(kit, wood, trim, accent, k)
	kit.frame = Transform3D.IDENTITY
	# A small iron stove in the corner by the door, with its pipe through the roof.
	kit.box(Vector3(-2.0, 0.42, 0.1), Vector3(0.46, 0.62, 0.5), dark, Basis.IDENTITY, 0.03)
	for x: float in [-2.17, -1.83]:
		kit.box(Vector3(x, 0.06, 0.1), Vector3(0.05, 0.12, 0.4), dark, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(-2.0, 0.72, 0.1), Vector3(-2.0, TALL + 1.25, 0.1), 0.065, steel, 9)
	kit.tube(Vector3(-2.0, TALL + 1.22, 0.1), Vector3(-2.0, TALL + 1.38, 0.1), 0.13, dark, 9, 0.05)
	kit.box(Vector3(-2.0, 0.012, 0.1), Vector3(0.75, 0.03, 0.8), stone, Basis.IDENTITY, 0.0)
	# Hooks with what they own: a coat and a bag.
	kit.box(Vector3(-HALF + WALL + 0.03, 1.75, -0.75), Vector3(0.04, 0.1, 0.9), wood, Basis.IDENTITY, 0.0)
	kit.pillow(Vector3(-HALF + WALL + 0.13, 1.32, -0.55), Vector3(0.2, 0.8, 0.44), _paint(OLIVE, Surface.Kind.CANVAS), Basis.IDENTITY, 8, 5)
	kit.pillow(Vector3(-HALF + WALL + 0.14, 1.48, -1.02), Vector3(0.22, 0.42, 0.34), _paint(CLOTH, Surface.Kind.CANVAS), Basis.IDENTITY, 8, 5)
	kit.batch = "lit"
	kit.box(Vector3(0.2, TALL - 0.09, 0.1), Vector3(0.34, 0.05, 0.34), accent.lightened(0.6), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	kit.box(Vector3(0.2, TALL - 0.04, 0.1), Vector3(0.42, 0.06, 0.42), dark, Basis.IDENTITY, 0.0)


## Two beds, one over the other, along x with the heads at +x.
static func _draw_double(kit: Kit, wood: Color, trim: Color, accent: Color, k: int) -> void:
	for x: float in [-0.97, 0.97]:
		for z: float in [-0.41, 0.41]:
			kit.box(Vector3(x, 0.92, z), Vector3(0.08, 1.84, 0.08), wood, Basis.IDENTITY, 0.0)
	for row in BUNK_TOPS.size():
		var top := BUNK_TOPS[row]
		for z: float in [-0.42, 0.42]:
			kit.box(Vector3(0, top - 0.2, z), Vector3(1.94, 0.13, 0.04), wood.lightened(0.06), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, top - 0.17, 0), Vector3(1.9, 0.03, 0.8), wood, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, top - 0.09, 0), Vector3(1.86, 0.15, 0.78), CREAM.darkened(0.1), Basis.IDENTITY, 0.05)
		var cover: Color = [trim, OLIVE, accent.darkened(0.35), CLOTH][(k * 2 + row) % 4]
		kit.box(Vector3(-0.28, top - 0.075, 0), Vector3(1.32, 0.17, 0.82), _paint(cover.darkened(0.15), Surface.Kind.CANVAS), Basis.IDENTITY, 0.05)
		kit.box(Vector3(0.44, top - 0.06, 0), Vector3(0.18, 0.17, 0.83), _paint(cover.lightened(0.2), Surface.Kind.CANVAS), Basis.IDENTITY, 0.05)
		kit.pillow(Vector3(0.74, top + 0.03, 0), Vector3(0.34, 0.14, 0.56), Color("EFE8D8"))
	# A rail so that nobody rolls out of the upper one, and rungs up to it.
	kit.box(Vector3(0.2, 1.72, 0.42), Vector3(1.5, 0.07, 0.035), wood, Basis.IDENTITY, 0.0)
	for y: float in [0.35, 0.68, 1.01, 1.34]:
		kit.box(Vector3(-0.78, y, 0.45), Vector3(0.4, 0.05, 0.05), wood.darkened(0.1), Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.59, 0.88, 0.45), Vector3(0.05, 1.7, 0.05), wood, Basis.IDENTITY, 0.0)


static func _frame(kit: Kit, at: Vector3, size: Vector2, turn: Basis, tint: Color, window: bool) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(at + turn * Vector3(side * (size.x * 0.5 + 0.03), 0, -WALL * 0.5), Vector3(0.09, size.y + 0.1, WALL + 0.08), tint, turn, 0.0)
	kit.box(at + turn * Vector3(0, size.y * 0.5 + 0.04, -WALL * 0.5), Vector3(size.x + 0.22, 0.1, WALL + 0.1), tint, turn, 0.0)
	if not window:
		return
	kit.box(at + turn * Vector3(0, -size.y * 0.5 - 0.02, -WALL * 0.5 + 0.02), Vector3(size.x + 0.26, 0.07, WALL + 0.18), tint, turn, 0.0)
	# Bars, so nobody asks why it has no glass.
	var steel := _paint(DARK)
	for k in range(1, 5):
		kit.tube(at + turn * Vector3((k / 5.0 - 0.5) * size.x, -size.y * 0.5, -WALL * 0.5), at + turn * Vector3((k / 5.0 - 0.5) * size.x, size.y * 0.5, -WALL * 0.5), 0.014, steel, 5, -1.0, false)


static func _gable(kit: Kit, t: int, skin: Color) -> void:
	var tint := _paint(SHINGLE, Surface.Kind.SHINGLE) if t == 2 else _paint(STEEL, Surface.Kind.METAL_ROOF)
	var rise := 1.3 if t == 2 else 0.85
	var base := TALL + 0.1
	var over := HALF + 0.32
	var lean := atan2(rise, HALF)
	for side: float in [-1.0, 1.0]:
		var long := over / cos(lean)
		var middle := Vector3(side * over * 0.5, base + rise - over * 0.5 * tan(lean) + 0.05, 0)
		kit.box(middle, Vector3(long, 0.09, HALF * 2.0 + 0.5), tint, Basis(Vector3.BACK, -side * lean), 0.0)
		for face: float in [-1.0, 1.0]:
			kit.quad(Vector3(0, base + rise, face * (HALF - 0.02)), Vector3(side * HALF, base, face * (HALF - 0.02)), Vector3(0, base, face * (HALF - 0.02)), Vector3(0, base + rise * 0.5, face * (HALF - 0.02)), Vector3(0, 0, face), skin)
			var a := Vector3(0, base + rise + 0.02, face * (HALF + 0.22))
			kit.box((a + Vector3(side * over, base + rise - over * tan(lean) + 0.02, face * (HALF + 0.22))) * 0.5, Vector3(long, 0.16, 0.06), _paint(Color("F0EADB"), Surface.Kind.PLAIN), Basis(Vector3.BACK, -side * lean), 0.0)
	kit.box(Vector3(0, base + rise + 0.09, 0), Vector3(0.24, 0.07, HALF * 2.0 + 0.52), tint.darkened(0.15), Basis.IDENTITY, 0.0)
	if t == 2:
		kit.box(Vector3(1.5, base + 1.05, -1.2), Vector3(0.55, 1.5, 0.55), _paint(Color("9A5644"), Surface.Kind.BRICK), Basis.IDENTITY, 0.0)
		kit.box(Vector3(1.5, base + 1.83, -1.2), Vector3(0.68, 0.1, 0.68), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.0)


static func _furnish(kit: Kit, t: int, trim: Color, accent: Color) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	var steel := _paint(STEEL)
	var dark := _paint(DARK)
	# A rug with a border.
	kit.box(Vector3(0.35, 0.03, 0.35), Vector3(1.9, 0.02, 1.4), CLOTH, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.35, 0.036, 0.35), Vector3(1.6, 0.02, 1.1), Color("C9A66B"), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.35, 0.042, 0.35), Vector3(1.44, 0.02, 0.94), CLOTH.darkened(0.12), Basis.IDENTITY, 0.0)
	# The desk that the base is run from.
	kit.box(Vector3(-1.95, 0.74, 0.75), Vector3(0.62, 0.05, 1.24), wood, Basis.IDENTITY, 0.0)
	for z: float in [0.2, 1.3]:
		kit.box(Vector3(-1.95, 0.36, z), Vector3(0.54, 0.72, 0.06), wood.darkened(0.1), Basis.IDENTITY, 0.0)
	var lid := Basis(Vector3.BACK, 0.28)
	kit.box(Vector3(-1.86, 0.778, 0.75), Vector3(0.26, 0.022, 0.38), dark, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-2.02, 0.9, 0.75), Vector3(0.018, 0.26, 0.38), dark, lid, 0.0)
	kit.batch = "lit"
	kit.box(Vector3(-2.006, 0.9, 0.75), Vector3(0.012, 0.22, 0.34), accent.darkened(0.35), lid, 0.0)
	for k in 3:
		kit.box(Vector3(-1.998, 0.84 + k * 0.055, 0.7), Vector3(0.01, 0.016, 0.16 - 0.03 * k), accent.lightened(0.4), lid, 0.0)
	# The ceiling lamp.
	kit.box(Vector3(0.2, TALL - 0.09, 0.1), Vector3(0.5, 0.05, 0.5), accent.lightened(0.6), Basis.IDENTITY, 0.0)
	kit.batch = "main"
	kit.box(Vector3(0.2, TALL - 0.04, 0.1), Vector3(0.6, 0.06, 0.6), dark, Basis.IDENTITY, 0.0)
	# A plan of the compound on the wall, over the bed.
	kit.box(Vector3(-1.3, 1.62, -HALF + WALL + 0.02), Vector3(1.0, 0.68, 0.04), wood.darkened(0.2), Basis.IDENTITY, 0.0)
	kit.box(Vector3(-1.3, 1.62, -HALF + WALL + 0.045), Vector3(0.9, 0.58, 0.012), _paint(Color("2C5C86"), Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
	for way: Array in [[0.0, 0.2, 0.44, 0.012], [0.0, -0.2, 0.44, 0.012], [0.22, 0.0, 0.012, 0.4], [-0.22, 0.0, 0.012, 0.4], [0.0, 0.0, 0.08, 0.08]]:
		kit.box(Vector3(-1.3 + way[0], 1.62 + way[1], -HALF + WALL + 0.054), Vector3(way[2], way[3], 0.008), Color("DCE9F2"), Basis.IDENTITY, 0.0)
	_pantry(kit, trim)
	if t > 1:
		_kitchen(kit, trim)
		_fridge(kit)
	if t > 2:
		# A stand with a vest and a helmet on it.
		kit.box(Vector3(2.0, 0.05, 0.85), Vector3(0.5, 0.1, 0.55), wood, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(2.0, 0.1, 0.85), Vector3(2.0, 1.5, 0.85), 0.04, wood, 6)
		kit.box(Vector3(2.0, 1.12, 0.85), Vector3(0.24, 0.5, 0.42), _paint(OLIVE, Surface.Kind.CANVAS), Basis.IDENTITY, 0.06)
		kit.box(Vector3(1.87, 1.12, 0.85), Vector3(0.06, 0.34, 0.34), _paint(OLIVE.darkened(0.2), Surface.Kind.CANVAS), Basis.IDENTITY, 0.02)
		for z: float in [0.72, 0.85, 0.98]:
			kit.box(Vector3(1.83, 1.0, z), Vector3(0.06, 0.18, 0.1), _paint(OLIVE.darkened(0.1), Surface.Kind.CANVAS), Basis.IDENTITY, 0.0)
		kit.tube(Vector3(2.0, 1.5, 0.85), Vector3(2.0, 1.62, 0.85), 0.15, steel, 12, 0.14)
		kit.tube(Vector3(2.0, 1.62, 0.85), Vector3(2.0, 1.7, 0.85), 0.14, steel, 12, 0.06)


static func _kitchen(kit: Kit, trim: Color) -> void:
	var steel := _paint(STEEL)
	var dark := _paint(DARK)
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	var z := -1.95
	kit.box(Vector3(1.35, 0.43, z), Vector3(1.8, 0.86, 0.6), trim.darkened(0.2), Basis.IDENTITY, 0.0)
	kit.box(Vector3(1.35, 0.89, z), Vector3(1.84, 0.06, 0.66), wood.lightened(0.1), Basis.IDENTITY, 0.0)
	# The stove with two rings and a pot.
	kit.box(Vector3(0.85, 0.46, z + 0.02), Vector3(0.62, 0.9, 0.62), dark, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0.85, 0.42, z + 0.335), Vector3(0.5, 0.42, 0.02), steel, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.85, 0.66, z + 0.36), Vector3(0.42, 0.025, 0.03), steel.lightened(0.3), Basis.IDENTITY, 0.0)
	for k in 2:
		kit.tube(Vector3(0.7 + k * 0.3, 0.92, z), Vector3(0.7 + k * 0.3, 0.94, z), 0.11, steel, 10)
	kit.tube(Vector3(0.7, 0.94, z), Vector3(0.7, 1.12, z), 0.12, steel.lightened(0.2), 12, 0.125)
	kit.tube(Vector3(0.7, 1.12, z), Vector3(0.7, 1.14, z), 0.13, steel.lightened(0.3), 12, 0.03)
	for k in 2:
		var x := 1.5 + k * 0.42
		kit.box(Vector3(x, 0.45, z + 0.31), Vector3(0.38, 0.68, 0.02), trim.darkened(0.08), Basis.IDENTITY, 0.0)
		kit.box(Vector3(x + (0.13 if k == 0 else -0.13), 0.62, z + 0.33), Vector3(0.025, 0.12, 0.02), dark, Basis.IDENTITY, 0.0)
	# Plates and a jar.
	for k in 4:
		kit.tube(Vector3(1.6, 0.92 + k * 0.022, z), Vector3(1.6, 0.94 + k * 0.022, z), 0.13, Color("EFE8D8"), 12)
	kit.tube(Vector3(2.0, 0.92, z - 0.05), Vector3(2.0, 1.12, z - 0.05), 0.065, _paint(RED, Surface.Kind.PLAIN), 10)


## Open shelves, so that everybody sees what there is.
static func _pantry(kit: Kit, trim: Color) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	var s := PANTRY_SIZE
	for side: float in [-1.0, 1.0]:
		kit.box(PANTRY + Vector3(0, s.y * 0.5, side * (s.z * 0.5 - 0.02)), Vector3(s.x, s.y, 0.04), wood, Basis.IDENTITY, 0.0)
	kit.box(PANTRY + Vector3(s.x * 0.5 - 0.012, s.y * 0.5, 0), Vector3(0.024, s.y, s.z - 0.06), wood.darkened(0.25), Basis.IDENTITY, 0.0)
	for y in SHELVES + [s.y - 0.02]:
		kit.box(PANTRY + Vector3(0, y - 0.018, 0), Vector3(s.x - 0.01, 0.036, s.z - 0.06), wood.lightened(0.06), Basis.IDENTITY, 0.0)
		kit.box(PANTRY + Vector3(-s.x * 0.5 + 0.006, y - 0.018, 0), Vector3(0.018, 0.05, s.z - 0.06), trim.darkened(0.15), Basis.IDENTITY, 0.0)
	kit.box(PANTRY + Vector3(0, 0.05, 0), Vector3(s.x - 0.08, 0.1, s.z - 0.08), wood.darkened(0.3), Basis.IDENTITY, 0.0)


## What stands on the shelves, `n` of the four of them, from the top down to the sacks at the bottom.
static func draw_goods(kit: Kit, n: int) -> void:
	var tin := _paint(Color("B9BEC2"))
	var glass := _paint(Color("BFD4D6"), Surface.Kind.PLAIN)
	var wood := _paint(Color("B58A55"), Surface.Kind.WOOD)
	for k in 5:
		if n < 1:
			break
		# Cans with a paper label, some of them two high.
		for row in 2:
			for high in (2 if (k + row) % 3 == 0 else 1):
				var at := PANTRY + Vector3(-0.12 + row * 0.18, SHELVES[2] + high * 0.125, -0.34 + k * 0.17)
				kit.tube(at, at + Vector3.UP * 0.12, 0.052, tin, 12)
				kit.tube(at + Vector3.UP * 0.02, at + Vector3.UP * 0.1, 0.054, _paint([Color("8F4236"), Color("A8823C"), Color("566F48")][(k + row) % 3], Surface.Kind.PLAIN), 12, -1.0, false)
	for k in 5:
		if n < 2:
			break
		# Jars of what was grown, with a lid.
		var at := PANTRY + Vector3(-0.08 + 0.06 * (k % 2), SHELVES[3], -0.35 + k * 0.175)
		var tall := 0.2 if k % 2 else 0.25
		kit.tube(at, at + Vector3.UP * tall, 0.066, _paint([Color("96452F"), Color("B58A3A"), Color("66803F"), Color("8F5240"), Color("B9A470")][k], Surface.Kind.PLAIN), 12)
		kit.tube(at + Vector3.UP * tall, at + Vector3.UP * (tall + 0.03), 0.05, glass, 12)
		kit.tube(at + Vector3.UP * (tall + 0.03), at + Vector3.UP * (tall + 0.06), 0.06, _paint(HAZARD), 12)
	for k in 2:
		if n < 3:
			break
		# Crates of corn and potatoes.
		var at := PANTRY + Vector3(-0.03, SHELVES[1], -0.22 + k * 0.44)
		for side: float in [-1.0, 1.0]:
			kit.box(at + Vector3(side * 0.18, 0.1, 0), Vector3(0.02, 0.16, 0.4), wood, Basis.IDENTITY, 0.0)
			kit.box(at + Vector3(0, 0.1, side * 0.19), Vector3(0.36, 0.16, 0.02), wood.darkened(0.08), Basis.IDENTITY, 0.0)
		kit.box(at + Vector3(0, 0.08, 0), Vector3(0.34, 0.14, 0.36), wood.darkened(0.4), Basis.IDENTITY, 0.0)
		for each in 12:
			var spot := at + Vector3(-0.11 + (each % 3) * 0.11, 0.18 + 0.02 * (each * 5 % 3), -0.135 + (each / 3) * 0.09)
			if k == 0:
				kit.pillow(spot, Vector3(0.11, 0.075, 0.085), Color("B98F55").darkened(0.06 * (each % 3)), Basis(Vector3.UP, each * 1.3), 8, 4)
			else:
				kit.tube(spot + Vector3(-0.07, 0, 0), spot + Vector3(0.07, 0, 0), 0.026, Color("E8BE46").darkened(0.05 * (each % 3)), 7, 0.014)
	for k in 2:
		if n < 4:
			break
		# Two sacks on the floor board.
		kit.pillow(PANTRY + Vector3(-0.02, SHELVES[0] + 0.18, -0.22 + k * 0.44), Vector3(0.38, 0.38, 0.4), _paint(Color("C6AE82").darkened(0.08 * k), Surface.Kind.CANVAS), Basis(Vector3.UP, 0.2 - 0.4 * k), 10, 6)
		kit.tube(PANTRY + Vector3(-0.02, SHELVES[0] + 0.34, -0.22 + k * 0.44), PANTRY + Vector3(-0.02, SHELVES[0] + 0.41, -0.22 + k * 0.44), 0.04, _paint(Color("B09566"), Surface.Kind.CANVAS), 8, 0.075)


## The fridge without its door, see player_base_mesh.gd.
static func _fridge(kit: Kit) -> void:
	var coat := _paint(FRIDGE_COAT)
	var inner := _paint(Color("E9EEF0"), Surface.Kind.PLAIN)
	var s := FRIDGE_SIZE
	for side: float in [-1.0, 1.0]:
		kit.box(FRIDGE + Vector3(0, s.y * 0.5, side * (s.z * 0.5 - 0.025)), Vector3(s.x, s.y, 0.05), coat, Basis.IDENTITY, 0.012)
	for y: float in [0.06, s.y - 0.03]:
		kit.box(FRIDGE + Vector3(0, y, 0), Vector3(s.x, 0.12 if y < 1.0 else 0.06, s.z), coat, Basis.IDENTITY, 0.012)
	kit.box(FRIDGE + Vector3(s.x * 0.5 - 0.03, s.y * 0.5, 0), Vector3(0.06, s.y - 0.1, s.z - 0.08), inner, Basis.IDENTITY, 0.0)
	for y: float in [0.5, 0.86, 1.22]:
		kit.box(FRIDGE + Vector3(0.02, y, 0), Vector3(s.x - 0.12, 0.018, s.z - 0.1), inner.darkened(0.12), Basis.IDENTITY, 0.0)
	kit.box(FRIDGE + Vector3(-s.x * 0.5 + 0.02, 0.05, 0), Vector3(0.02, 0.07, s.z - 0.14), _paint(DARK), Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.box(FRIDGE + Vector3(0.05, s.y - 0.075, 0), Vector3(0.3, 0.02, 0.3), Color("EAF6FF"), Basis.IDENTITY, 0.0)
	kit.batch = "main"


## On its hinge, which is at the counter.
static func draw_fridge_door(kit: Kit) -> void:
	var coat := _paint(FRIDGE_COAT)
	var s := FRIDGE_SIZE
	kit.box(Vector3(-0.025, s.y * 0.5 + 0.05, s.z * 0.5), Vector3(0.05, s.y - 0.12, s.z - 0.01), coat, Basis.IDENTITY, 0.014)
	kit.box(Vector3(0.006, s.y * 0.5 + 0.05, s.z * 0.5), Vector3(0.012, s.y - 0.2, s.z - 0.1), _paint(Color("E9EEF0"), Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
	kit.tube(Vector3(-0.085, 0.85, s.z - 0.09), Vector3(-0.085, 1.3, s.z - 0.09), 0.013, _paint(Color("C6CCD0")), 8)
	for y: float in [0.87, 1.28]:
		kit.tube(Vector3(-0.05, y, s.z - 0.09), Vector3(-0.085, y, s.z - 0.09), 0.011, _paint(Color("C6CCD0")), 6)
	# A note under two magnets.
	kit.box(Vector3(-0.053, 1.32, 0.26), Vector3(0.004, 0.17, 0.13), Color("F2E9C9"), Basis(Vector3.RIGHT, 0.06), 0.0)
	kit.box(Vector3(-0.058, 1.39, 0.26), Vector3(0.012, 0.03, 0.03), _paint(RED, Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.056, 1.12, 0.2), Vector3(0.012, 0.03, 0.05), _paint(Color("4C7FA8"), Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)


## `n` of 4: how full it is.
static func draw_cold(kit: Kit, n: int) -> void:
	var steel := _paint(Color("AEB6BB"))
	var inside := FRIDGE + Vector3(0.0, 0, 0)
	if n > 0:
		# Pots and a covered bowl.
		for k in 2:
			var at := inside + Vector3(-0.02, 0.87, -0.14 + k * 0.29)
			kit.tube(at, at + Vector3.UP * 0.13, 0.115, steel if k == 0 else _paint(Color("4C7FA8"), Surface.Kind.PLAIN), 14)
			kit.tube(at + Vector3.UP * 0.13, at + Vector3.UP * 0.155, 0.12, steel.lightened(0.2), 14, 0.03)
	if n > 1:
		# Meat on a tray.
		kit.box(inside + Vector3(-0.02, 0.525, 0), Vector3(0.4, 0.02, 0.5), steel, Basis.IDENTITY, 0.0)
		for k in 4:
			kit.pillow(inside + Vector3(-0.1 + (k % 2) * 0.17, 0.575, -0.13 + (k / 2) * 0.24), Vector3(0.16, 0.08, 0.21), Color("86403A").darkened(0.08 * (k % 3)), Basis(Vector3.UP, 0.5 * k), 10, 5)
	if n > 2:
		# Boxes with a lid.
		for k in 4:
			var at := inside + Vector3(-0.02, 1.27 + (k / 2) * 0.1, -0.14 + (k % 2) * 0.28)
			kit.box(at, Vector3(0.28, 0.08, 0.24), _paint([Color("D9C08A"), Color("B8643F"), Color("8AA05A"), Color("D88C4A")][k], Surface.Kind.PLAIN), Basis.IDENTITY, 0.012)
			kit.box(at + Vector3.UP * 0.045, Vector3(0.3, 0.016, 0.26), _paint(Color("DDE8EE"), Surface.Kind.PLAIN), Basis.IDENTITY, 0.0)
	if n > 3:
		# Wrapped joints at the bottom.
		for k in 3:
			kit.pillow(inside + Vector3(-0.04, 0.23, -0.19 + k * 0.19), Vector3(0.38, 0.18, 0.18), Color("D8CDB8").darkened(0.05 * k), Basis(Vector3.UP, 0.1 * k), 10, 5)


# The watchtower

static func _rails(deck: float) -> Array[Array]:
	var y := deck + RAIL * 0.5
	var out := DECK - 0.05
	var part := (DECK - GAP) * 0.5
	return [
		[Vector3(0, y, -out), Vector3(DECK * 2.0, RAIL, 0.1)],
		[Vector3(-out, y, 0), Vector3(0.1, RAIL, DECK * 2.0 - 0.2)],
		[Vector3(out, y, 0), Vector3(0.1, RAIL, DECK * 2.0 - 0.2)],
		[Vector3(-GAP - part, y, out), Vector3(part * 2.0, RAIL, 0.1)],
		[Vector3(GAP + part, y, out), Vector3(part * 2.0, RAIL, 0.1)],
	]


static func draw_tower(kit: Kit, t: int, trim: Color, deck: float) -> void:
	var post := _paint(WOOD, Surface.Kind.WOOD) if t == 1 else _paint(STEEL)
	var dark := _paint(DARK)
	var planks := _paint(FLOOR, Surface.Kind.WOOD)
	var leg := DECK - 0.12
	var top := deck + (2.4 if t > 1 else RAIL)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * leg, top * 0.5, z * leg), Vector3(0.2, top, 0.2), post, Basis.IDENTITY, 0.0)
			kit.box(Vector3(x * leg, 0.12, z * leg), Vector3(0.42, 0.24, 0.42), _paint(CONCRETE, Surface.Kind.FORMED), Basis.IDENTITY, 0.03)
	# Crossed braces on three sides. The front is the ladder's.
	for turn in 3:
		var side := Basis(Vector3.UP, PI * 0.5 * (turn + 1))
		for way: float in [-1.0, 1.0]:
			kit.tube(side * Vector3(-way * leg, 0.4, leg), side * Vector3(way * leg, deck - 0.3, leg), 0.045, dark if t > 1 else post.darkened(0.1), 5)
	for z: float in [-leg, 0.0, leg]:
		kit.box(Vector3(0, deck - 0.24, z), Vector3(DECK * 2.0, 0.18, 0.14), post.darkened(0.08), Basis.IDENTITY, 0.0)
	for k in 8:
		kit.box(Vector3(-DECK + 0.2 + k * 0.4, deck - 0.06, 0), Vector3(0.385, 0.12, DECK * 2.0), planks.darkened(0.05 * (k * 5 % 3)), Basis.IDENTITY, 0.0)
	for part in _rails(deck):
		var at: Vector3 = part[0]
		var size: Vector3 = part[1]
		var long := maxf(size.x, size.z)
		var turn := Basis.IDENTITY if size.x > size.z else Basis(Vector3.UP, PI * 0.5)
		if t == 1:
			for y: float in [0.3, 0.68, 1.02]:
				kit.box(Vector3(at.x, deck + y, at.z), Vector3(long, 0.13 if y < 1.0 else 0.08, 0.06), post, turn, 0.0)
		elif t == 2:
			_sheet(kit, Vector3(at.x, deck + 0.48, at.z), Vector2(long, 0.94), trim, turn)
			kit.box(Vector3(at.x, deck + RAIL - 0.04, at.z), Vector3(long, 0.08, 0.16), post, turn, 0.0)
		else:
			kit.box(Vector3(at.x, deck + 0.5, at.z), Vector3(long, 1.0, 0.09), trim.darkened(0.06), turn, 0.0)
			for k in maxi(1, roundi(long / 1.0)):
				var x := (k + 0.5) / maxi(1, roundi(long / 1.0)) * long - long * 0.5
				for face: float in [-1.0, 1.0]:
					kit.box(at + turn * Vector3(x, 0, face * 0.06), Vector3(minf(0.86, long - 0.1), 0.78, 0.04), trim, turn, 0.0)
			kit.box(Vector3(at.x, deck + RAIL, at.z), Vector3(long, 0.09, 0.2), dark, turn, 0.0)
	if t > 1:
		var roof := _paint(ROOF, Surface.Kind.METAL_ROOF)
		kit.box(Vector3(0, deck + 2.45, 0), Vector3(DECK * 2.0 + 0.5, 0.12, DECK * 2.0 + 0.5), roof, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, deck + 2.36, 0), Vector3(DECK * 2.0 + 0.2, 0.08, DECK * 2.0 + 0.2), post, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, deck + 2.53, 0), Vector3(DECK * 1.4, 0.08, DECK * 1.4), roof.darkened(0.08), Basis.IDENTITY, 0.0)
	if t > 2:
		# Plate over the rail on the sides that look out, with a slit to shoot through.
		for x: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (DECK - 0.05), deck + 2.1, 0), Vector3(0.07, 0.5, DECK * 2.0 - 0.3), trim, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, deck + 2.1, -DECK + 0.05), Vector3(DECK * 2.0 - 0.3, 0.5, 0.07), trim, Basis.IDENTITY, 0.0)
	if t == 1:
		for k in 5:
			kit.pillow(Vector3(-1.2 + k * 0.6, deck + 0.13, -DECK + 0.32), Vector3(0.58, 0.26, 0.34), Color("C9B98F").darkened(0.05 * (k % 3)), Basis.IDENTITY, 8, 4)


## The searchlight on top. It looks along +z.
static func draw_beam(kit: Kit, trim: Color, accent: Color) -> void:
	kit.tube(Vector3(0, -0.3, 0), Vector3(0, 0.0, 0), 0.07, _paint(DARK), 8)
	kit.tube(Vector3(0, 0.18, -0.2), Vector3(0, 0.18, 0.2), 0.17, trim, 12, 0.23)
	kit.tube(Vector3(0, 0.18, 0.2), Vector3(0, 0.18, 0.24), 0.25, _paint(DARK), 12)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.26, 0.1, 0), Vector3(0.04, 0.3, 0.12), _paint(STEEL), Basis.IDENTITY, 0.0)
	kit.batch = "lit"
	kit.tube(Vector3(0, 0.18, 0.241), Vector3(0, 0.18, 0.25), 0.2, accent.lightened(0.65), 12)
	kit.batch = "main"


## Four stakes and a line between them, where a building can go.
static func draw_lot(kit: Kit, half: float) -> void:
	var wood := _paint(WOOD, Surface.Kind.WOOD)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		kit.box(turn * Vector3(half, -0.45, half), Vector3(0.07, 1.8, 0.07), wood, Basis.IDENTITY, 0.0)
		kit.box(turn * Vector3(half, 0.41, half), Vector3(0.08, 0.1, 0.08), HAZARD, Basis.IDENTITY, 0.0)
		kit.box(turn * Vector3(0, 0.3, half), Vector3(half * 2.0, 0.014, 0.014), HAZARD, turn, 0.0)
