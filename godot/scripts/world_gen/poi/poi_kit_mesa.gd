class_name PoiKitMesa
extends RefCounted
## The desert's places: Red Mesa airfield, with its runway, hangars, control tower and
## fuel depot, and the Desert Rose motel at the mouth of the canyon.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Tier := PoiBuilder.Tier
const Coat := PoiMaterials.Coat
const RUNWAY_Z := -170.0
const RUNWAY_HALF := 300.0
const HANGAR_WIDE := 27.0
const HANGAR_TALL := 11.5
const HANGAR_DEEP := 34.0
## The way through a hangar, wide and tall enough for any vehicle.
const HANGAR_DOOR := Vector2(18.0, 6.6)
const HANGAR_X: Array[float] = [-104.0, -68.0, -32.0]
const HANGAR_Z := -58.0
const ATC := Vector2(8, -58)
const ATC_DECK := 19.2

## What is paved between the highway and the doors: [four corners in order, colour].
const ROSE_LOTS: Array[Array] = [
	[[Vector2(-43, -29.8), Vector2(-9.6, -29.8), Vector2(-9.6, -20), Vector2(-43, -20)], P.ASPHALT],  # Before the motel,
	[[Vector2(-42, -20.1), Vector2(-33, -20.1), Vector2(-33, -10.2), Vector2(-42, -11.5)], P.ASPHALT],  # and in
	[[Vector2(-20, -20.1), Vector2(-11, -20.1), Vector2(-11, -6.9), Vector2(-20, -8.2)], P.ASPHALT],  # and out of it.
	[[Vector2(-34.5, 0), Vector2(-9.6, 3.7), Vector2(-9.6, 16.2), Vector2(-34.5, 16.2)], P.ASPHALT],  # Past the pumps.
	[[Vector2(16, 3.5), Vector2(35, 1.4), Vector2(35, 20.8), Vector2(16, 20.8)], P.ASPHALT],  # The trading post.
]
const AIR_LOTS: Array[Array] = [
	[[Vector2(-11, 7.4), Vector2(12, 4), Vector2(12, 23), Vector2(-11, 23)], P.ASPHALT],  # The cafe.
]


static func airfield(b: PoiBuilder) -> void:
	_tarmac(b)
	var tints: Array[Color] = [P.TEAL, P.RED, P.MUSTARD]
	for k in 3:
		b.group(StringName("Hangar%d" % (k + 1)))
		b.push(HANGAR_X[k], 0.06, HANGAR_Z)
		hangar(b, tints[k], str(k + 1), k == 2)
		b.pop()
	b.group(&"ControlTower")
	b.push(ATC.x, 0, ATC.y)
	control_tower(b)
	b.pop()
	b.group(&"FuelDepot")
	b.push(62, 0, -58)
	fuel_depot(b)
	b.pop()
	b.group(&"Cargo")
	for spot: Array in [[108.0, -64.0, 90.0, P.RUST], [112.0, -64.0, 90.0, P.TEAL], [118.0, -84.0, 20.0, P.RUST]]:
		PoiKitHarbor.container(b, spot[0], b.survey(Rect2(spot[0] - 3.0, spot[1] - 3.0, 6.0, 6.0)).y - 0.05, spot[1], spot[2], spot[3])
	b.group(&"Windsock")
	windsock(b, 40, -138)
	b.group(&"RestStop")
	PoiParts.ramada(b, 34, 26, 0, 14.0, 7.0, P.TEAL, P.RUST)
	b.push(2, 0, 36, 180)
	outpost(b, "MESA CAFE")
	b.pop()
	b.group(&"AirfieldSign")
	PoiParts.pylon(b, -28, 22, 90, 8.4, "RED MESA AIR", P.WARM, P.RUST, ["AIRFIELD"] as Array[String])
	for x: float in [-86.0, -50.0, -14.0, 42.0]:
		PoiParts.streetlamp(b, x, -34, 180)


static func _tarmac(b: PoiBuilder) -> void:
	b.group(&"Tarmac")
	b.crossing(7.6)
	b.yard(Rect2(-RUNWAY_HALF, RUNWAY_Z - 17, RUNWAY_HALF * 2.0, 34), 0.06, P.ASPHALT, P.SAND, 0.4, 1.0)
	b.plinth(Rect2(-126, -138, 212, 100), 0.06, P.CONCRETE, P.SAND, 0.4, 1.0)
	for x: float in [-110.0, 60.0]:
		b.plinth(Rect2(x, RUNWAY_Z + 17, 14, 15), 0.07, P.CONCRETE, P.SAND, 0.4, 0.2)
	# The way in from the highway.
	b.road(PoiKitSuburb.line_of([Vector2(-2.5, -6.6), Vector2(-8, -16), Vector2(-11.6, -26), Vector2(-12, -37.6)] as Array[Vector2]), 8.4)
	PoiKitTown.lots(b, AIR_LOTS)
	PoiKitTown._stalls(b, -11.0, 1.0, 8.2, 23.0)
	var y := 0.075
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(0, y, RUNWAY_Z + way * 15.6), Vector3(RUNWAY_HALF * 2.0 - 8.0, 0.05, 0.5), P.WHITE)
		for k in 8:
			b.box(Vector3(way * (RUNWAY_HALF - 22), y, RUNWAY_Z - 12.2 + k * 3.5), Vector3(28, 0.05, 1.7), P.WHITE)
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(way * (RUNWAY_HALF - 95), y, RUNWAY_Z + side * 6.0), Vector3(34, 0.05, 3.0), P.WHITE)
	for k in 13:
		b.box(Vector3(-216 + k * 36, y, RUNWAY_Z), Vector3(20, 0.05, 0.9), P.WHITE)
	# Yellow lead-in lines across the apron and through each hangar.
	b.box(Vector3(-20, y, -122), Vector3(196, 0.05, 0.4), P.MUSTARD)
	for x in HANGAR_X:
		b.box(Vector3(x, y, -80), Vector3(0.4, 0.05, 84), P.MUSTARD)
	for x: float in [-103.0, 67.0]:
		b.box(Vector3(x, y + 0.01, -138), Vector3(0.4, 0.05, 32), P.MUSTARD)
	var was := b.use(Tier.DETAIL)
	b.letter("09", Vector3(-RUNWAY_HALF + 52, 0.1, RUNWAY_Z), 9.0, P.WHITE, false, Basis(Vector3.UP, -PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5))
	b.letter("27", Vector3(RUNWAY_HALF - 52, 0.1, RUNWAY_Z), 9.0, P.WHITE, false, Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5))
	for k in 25:
		for way: float in [-1.0, 1.0]:
			b.box(Vector3(-288 + k * 24, 0.2, RUNWAY_Z + way * 17.3), Vector3(0.3, 0.4, 0.3), P.MUSTARD)
			b.skin = Coat.GLOW
			b.box(Vector3(-288 + k * 24, 0.46, RUNWAY_Z + way * 17.3), Vector3(0.24, 0.16, 0.24), P.WARM)
			b.skin = Coat.MATTE
	b.use(was)


## The arch of a hangar roof at this part of the way across, 0 to 1.
static func _arch(part: float) -> Vector2:
	var angle := PI * (1.0 - part)
	# Straighter at the feet than half a circle, so there is room along the walls.
	return Vector2(signf(cos(angle)) * pow(absf(cos(angle)), 0.82) * HANGAR_WIDE * 0.5, pow(sin(angle), 0.82) * HANGAR_TALL)


## A barrel vault of corrugated steel, open at both ends. It runs along z; y = 0 is its floor.
static func hangar(b: PoiBuilder, accent: Color, number: String, office: bool) -> void:
	var was := b.use(Tier.SHELL)
	var half := HANGAR_DEEP * 0.5
	var sides := 18
	var thick := 0.28
	b.footing(Rect2(-HANGAR_WIDE * 0.5 - 0.5, -half, 1.0, HANGAR_DEEP), 0.35, P.CONCRETE_DARK, false)
	b.footing(Rect2(HANGAR_WIDE * 0.5 - 0.5, -half, 1.0, HANGAR_DEEP), 0.35, P.CONCRETE_DARK, false)
	var outline: Array[Vector2] = []
	for k in sides + 1:
		outline.append(_arch(float(k) / sides))
	for k in sides:
		var a := outline[k]
		var c := outline[k + 1]
		var out := Vector2(a.y - c.y, c.x - a.x).normalized() * thick
		if out.y < 0.0 and a.y > 1.0:
			out = -out
		# Alternate strips stand proud: that is the corrugation, at a scale that reads.
		var tint := P.STEEL if k % 2 == 0 else P.STEEL.darkened(0.1)
		b.hull([Vector3(a.x, a.y, -half), Vector3(c.x, c.y, -half), Vector3(c.x, c.y, half), Vector3(a.x, a.y, half),
			Vector3(a.x + out.x, a.y + out.y, -half), Vector3(c.x + out.x, c.y + out.y, -half), Vector3(c.x + out.x, c.y + out.y, half), Vector3(a.x + out.x, a.y + out.y, half)], tint)
		# A coloured stripe over the roof, and ribs outside and in.
		for band: float in [-half + 0.45, half - 0.45]:
			b.bar(Vector3(a.x + out.x, a.y + out.y, band), Vector3(c.x + out.x, c.y + out.y, band), 0.9, 0.16, accent)
		b.use(Tier.DETAIL)
		for rib in range(1, 6):
			var z := lerpf(-half, half, rib / 6.0)
			b.bar(Vector3(a.x + out.x, a.y + out.y, z), Vector3(c.x + out.x, c.y + out.y, z), 0.28, 0.16, P.STEEL_DARK)
			b.bar(Vector3(a.x * 0.985, a.y * 0.985, z), Vector3(c.x * 0.985, c.y * 0.985, z), 0.24, 0.3, P.STEEL_DARK)
		b.use(Tier.SHELL)
	var open := Rect2(-HANGAR_DOOR.x * 0.5, 0, HANGAR_DOOR.x, HANGAR_DOOR.y)
	for end: float in [half, -half]:
		b.push(0, 0, end - signf(end) * 0.3, 0.0 if end > 0.0 else 180.0)
		PoiKitMountain.cut_wall(b, outline, open, P.STEEL.lightened(0.12))
		# Door leaves slid back on their rail, either side of the way through.
		b.box(Vector3(0, open.end.y + 0.25, 0.14), Vector3(HANGAR_WIDE * 0.86, 0.34, 0.3), P.STEEL_DARK)
		for way: float in [-1.0, 1.0]:
			b.block(Vector3(way * (open.end.x + 1.55), open.end.y * 0.5, 0.16), Vector3(3.0, open.end.y, 0.16), accent)
			b.use(Tier.DETAIL)
			for k in 5:
				b.box(Vector3(way * (open.end.x + 0.35 + k * 0.6), open.end.y * 0.5, 0.27), Vector3(0.1, open.end.y - 0.3, 0.08), accent.darkened(0.18))
			b.box(Vector3(way * open.end.x, open.end.y * 0.5, 0.05), Vector3(0.3, open.end.y, 0.44), P.MUSTARD)
			PoiParts.bollard(b, way * (open.end.x + 0.2), 1.2, 0.0)
			b.use(Tier.SHELL)
		b.letter(number, Vector3(0, 9.0, 0.03), 1.7, accent)
		b.use(Tier.DETAIL)
		for k in 4:
			var x := -5.4 + k * 3.6
			if absf(x) > 2.0:
				PoiParts.shallow_window(b, Vector3(x, 7.6, 0.03), Vector2(1.9, 1.0))
		b.use(Tier.SHELL)
		b.pop()
	b.skin = Coat.GLOW
	for z: float in [-9.0, 0.0, 9.0]:
		b.box(Vector3(0, HANGAR_TALL - 0.9, z), Vector3(1.6, 0.14, 0.7), P.WARM)
	b.skin = Coat.MATTE
	b.lamp(Vector3(0, 8.0, 0), 18.0, 0.8)
	PoiParts.crate(b, -11.0, 0, -9.0)
	PoiParts.crate(b, -10.8, 0, -6.8, 20)
	PoiParts.crate(b, -11.0, PoiParts.CRATE, -9.0, 12)
	for k in 4:
		PoiParts.barrel(b, 11.2, 0, 4.0 + k * 0.85, k * 50.0)
	b.use(Tier.DETAIL)
	b.hang(&"toolbox", Vector3(11.2, 1.0, -7.0), -90.0, [], {"tint": P.RED})
	b.use(Tier.SHELL)
	PoiHangars.hangar(b, accent, int(number))
	if office:
		_hangar_office(b, accent)
	b.use(was)


## A lean-to office along the hangar's east wall.
static func _hangar_office(b: PoiBuilder, accent: Color) -> void:
	b.push(HANGAR_WIDE * 0.5 + 3.4, 0, 6, 90)
	b.footing(Rect2(-6.0, -3.0, 12.0, 6.0), 0.05, P.CONCRETE)
	b.push(0, 0.05, 0)
	var sides := [[PoiParts.doorway(-3.6, 1.3, 2.3, accent), PoiParts.clear_window(0.3, 1.0, 2.4, 1.3), PoiParts.clear_window(3.9, 1.0, 2.4, 1.3)], [], [PoiParts.clear_window(0, 1.0, 2.0, 1.3)], [PoiParts.clear_window(0, 1.0, 2.0, 1.3)]]
	PoiParts.walls(b, 12.0, 6.0, 3.1, P.WHITE, sides[0], sides[1], sides[2], sides[3], accent)
	PoiHangars.office(b, sides, accent)
	b.block(Vector3(0, 3.24, 0.3), Vector3(12.8, 0.28, 7.2), accent)
	b.pop()
	PoiParts.roof_box(b, Vector3(3.2, 3.43, -0.6))
	PoiParts.counter(b, 1.5, -1.2, 4.0, 0.0, accent)
	var was := b.use(Tier.DETAIL)
	b.letter("FLIGHT OFFICE", Vector3(0.8, 2.72, 3.05), 0.36, P.NAVY)
	b.use(was)
	b.pop()


## A battered shaft, a deck all round, and a cab whose glass leans out over the field.
static func control_tower(b: PoiBuilder) -> void:
	var was := b.use(Tier.SKYLINE)
	var top := ATC_DECK
	b.push(0, 0, 0, 22.5)
	var foot := b.ground(0, 0) - 1.2
	b.turned([Vector2(4.3, foot), Vector2(4.3, 0.6), Vector2(3.7, 0.7), Vector2(2.7, top - 1.6), Vector2(4.2, top - 0.4), Vector2(0, top - 0.4)], 8, [P.CONCRETE_DARK, P.CONCRETE_DARK, P.CONCRETE, P.CONCRETE_DARK])
	var ring := PackedVector3Array()
	for level_at: Array in [[4.3, foot], [4.3, 0.6], [2.7, top - 1.6]]:
		for k in 8:
			var way := Vector2.from_angle(TAU * k / 8.0) * (level_at[0] as float)
			ring.append(Vector3(way.x, level_at[1], way.y))
	b.solid_points(ring)
	b.note([Vector2.ZERO, Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4)], 0.6, foot, false)
	b.pop()
	# Bands of colour and a line of windows up the shaft.
	for y: float in [6.0, 12.0]:
		var r := lerpf(3.7, 2.7, (y - 0.7) / (top - 2.3))
		b.push(0, y, 0, 22.5)
		b.turned([Vector2(r + 0.06, 0), Vector2(r - 0.02, 1.2)], 8, [P.RUST])
		b.pop()
	b.use(Tier.DETAIL)
	for y: float in [3.4, 9.0, 14.8]:
		var r := lerpf(3.7, 2.7, (y - 0.7) / (top - 2.3)) * 0.924
		for yaw: float in [0.0, 180.0, 270.0]:
			b.push(0, y, 0, yaw)
			b.box(Vector3(0, 0, r - 0.02), Vector3(0.9, 1.5, 0.24), P.WHITE)
			PoiParts.shallow_window(b, Vector3(0, -0.63, r + 0.11), Vector2(0.66, 1.26))
			b.pop()
	b.use(Tier.SKYLINE)
	var deck := 5.4
	b.block(Vector3(0, top - 0.2, 0), Vector3(deck * 2.0, 0.4, deck * 2.0), P.CONCRETE)
	b.box(Vector3(0, top - 0.2, 0), Vector3(deck * 2.0 + 0.14, 0.16, deck * 2.0 + 0.14), P.RUST)
	b.use(Tier.SHELL)
	var gap_at := b.ground(0, deck + 2.0) + 0.02
	var end := (top - gap_at) / 6.0 / PoiParts.STAIR * 0.5
	PoiParts.rail(b, Vector3(-deck, top, -deck), Vector3(deck, top, -deck), P.MUSTARD, 1.1, 3)
	PoiParts.rail(b, Vector3(deck, top, -deck), Vector3(deck, top, deck), P.MUSTARD, 1.1, 3)
	PoiParts.rail(b, Vector3(-deck, top, -deck), Vector3(-deck, top, deck), P.MUSTARD, 1.1, 3)
	PoiParts.rail(b, Vector3(-end + 0.1, top, deck), Vector3(deck, top, deck), P.MUSTARD, 1.1, 3)
	PoiParts.rail(b, Vector3(-deck, top, deck), Vector3(-end - 1.45, top, deck), P.MUSTARD, 1.1, 3)
	b.push(0, 0, deck)
	PoiParts.stair_tower(b, 6, top, gap_at, P.STEEL, P.STEEL_DARK)
	b.pop()
	b.use(Tier.SKYLINE)
	_atc_cab(b, top)
	b.use(was)


static func _atc_cab(b: PoiBuilder, y: float) -> void:
	b.push(0, y, 0)
	# Eight sides, with a flat one facing each way; the +z side is the way in.
	var low := 3.5
	var high := 4.35
	var sill := 1.0
	var head := 3.1
	for k in 8:
		var from := TAU * (k - 0.5) / 8.0
		var to := TAU * (k + 0.5) / 8.0
		var a := Vector3(sin(from), 0, cos(from))
		var c := Vector3(sin(to), 0, cos(to))
		var up := Vector3.UP
		if k != 0:
			b.hull([a * low, c * low, c * (low - 0.2), a * (low - 0.2), a * low + up * sill, c * low + up * sill, c * (low - 0.2) + up * sill, a * (low - 0.2) + up * sill], P.WHITE)
			var pane: Array[Vector3] = [a * low + up * sill, c * low + up * sill, c * (low - 0.1) + up * sill, a * (low - 0.1) + up * sill,
				a * high + up * head, c * high + up * head, c * (high - 0.1) + up * head, a * (high - 0.1) + up * head]
			var middle := (a + c) * 0.5 * (low + high) * 0.5 + up * sill
			var corners := PackedVector3Array()
			for corner in pane:
				corners.append(corner - middle)
			b.opening(&"pane", middle, Vector2(a.distance_to(c) * low, head - sill), P.TEAL.darkened(0.35), {"corners": corners})
		else:
			# The way in: a door that stands upright, in a front that leans out like the glass.
			b.opening(&"door", Vector3(0, 0, c.z * low - 0.06), Vector2(1.2, 2.2), P.RUST, {"stout": 4.0})
			var back := Vector3(0, 0, -0.14)
			var jamb := c.z * low
			for side: float in [-1.0, 1.0]:
				var foot := Vector3(side * c.x * low, 0, jamb)
				var peak := Vector3(side * c.x * high, head, c.z * high)
				b.hull([foot, Vector3(side * 0.6, 0, jamb), Vector3(side * 0.6, 2.2, jamb), peak,
					foot + back, Vector3(side * 0.6, 0, jamb) + back, Vector3(side * 0.6, 2.2, jamb) + back, peak + back], P.WHITE)
			b.hull([Vector3(-0.6, 2.2, jamb), Vector3(0.6, 2.2, jamb), Vector3(c.x * high, head, c.z * high), Vector3(-c.x * high, head, c.z * high),
				Vector3(-0.6, 2.2, jamb) + back, Vector3(0.6, 2.2, jamb) + back, Vector3(c.x * high, head, c.z * high) + back, Vector3(-c.x * high, head, c.z * high) + back], P.WHITE)
		b.bar(a * low + up * (sill if k > 1 else 0.0), a * high + up * head, 0.2, 0.2, P.CHARCOAL, true)
	b.push(0, head, 0, 22.5)
	b.turned([Vector2(0, 0), Vector2(high + 0.9, 0), Vector2(high + 0.9, 0.42), Vector2(high + 0.3, 0.72), Vector2(0, 0.95)], 8, [P.CHARCOAL, P.WHITE, P.RUST, P.RUST])
	b.pop()
	b.solid_box(Vector3(0, head + 0.4, 0), Vector3(high * 1.8, 0.8, high * 1.8))
	# Radar, whips and a beacon on the roof.
	b.pipe(Vector3(0, head + 0.8, 0), Vector3(0, head + 2.4, 0), 0.22, P.STEEL_DARK)
	b.box(Vector3(0, head + 2.7, 0), Vector3(3.6, 0.9, 0.24), P.ORANGE, Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -0.16))
	b.bar(Vector3(0, head + 2.6, 0), Vector3(0.7, head + 2.6, 1.2), 0.1, 0.1, P.STEEL_DARK)
	for spot: Vector2 in [Vector2(-2.6, -1.4), Vector2(2.6, -1.6), Vector2(-2.0, 2.2)]:
		b.bar(Vector3(spot.x, head + 0.7, spot.y), Vector3(spot.x, head + 4.2, spot.y), 0.07, 0.07, P.WHITE)
	PoiParts.dish(b, Vector3(2.2, head + 1.5, 2.0), 40, 25, 0.6)
	b.skin = Coat.GLOW
	b.box(Vector3(0, head + 3.35, 0), Vector3(0.3, 0.3, 0.3), Color("ff5a3c"))
	b.skin = Coat.MATTE
	b.use(Tier.DETAIL)
	PoiHangars.cab(b)
	b.lamp(Vector3(0, 2.6, 0), 7.0, 0.6)
	b.use(Tier.SKYLINE)
	b.pop()


## Two tanks lying on cradles and one standing, inside a wall that would hold a spill.
static func fuel_depot(b: PoiBuilder) -> void:
	b.footing(Rect2(-12, -9, 24, 18), 0.12, P.CONCRETE)
	b.push(0, 0.12, 0)
	for way: float in [-1.0, 1.0]:
		b.block(Vector3(way * 11.8, 0.4, 0), Vector3(0.4, 0.8, 18), P.CONCRETE_DARK)
		b.box(Vector3(way * 11.8, 0.84, 0), Vector3(0.5, 0.1, 18.1), P.MUSTARD)
	b.block(Vector3(0, 0.4, -8.8), Vector3(23.2, 0.8, 0.4), P.CONCRETE_DARK)
	b.box(Vector3(0, 0.84, -8.8), Vector3(23.2, 0.1, 0.5), P.MUSTARD)
	# The front wall leaves a gate.
	for x: float in [-6.8, 6.8]:
		b.block(Vector3(x, 0.4, 8.8), Vector3(9.6, 0.8, 0.4), P.CONCRETE_DARK)
		b.box(Vector3(x, 0.84, 8.8), Vector3(9.6, 0.1, 0.5), P.MUSTARD)
	for k in 2:
		var z := -5.2 + k * 5.4
		var tint := P.WHITE if k == 0 else P.CREAM
		b.push(-3.2, 2.5, z)
		var over := Basis(Vector3.FORWARD, PI * 0.5)
		var shell: Array[Vector2] = []
		var paints: Array[Color] = []
		for n in 7:  # Dished ends.
			shell.append(Vector2(sin(n / 6.0 * PI * 0.5) * 1.75, -5.2 - cos(n / 6.0 * PI * 0.5)))
			paints.append(tint)
		shell.append_array([Vector2(1.75, -1.0), Vector2(1.75, 1.0)] as Array[Vector2])
		paints.append_array([P.ORANGE, tint] as Array[Color])
		for n in 7:
			shell.append(Vector2(cos(n / 6.0 * PI * 0.5) * 1.75, 5.2 + sin(n / 6.0 * PI * 0.5)))
			paints.append(tint)
		b.turned(shell, 24, paints, Vector3.ZERO, over)
		b.solid_box(Vector3.ZERO, Vector3(12.0, 2.9, 2.9))
		for x: float in [-4.0, 0.0, 4.0]:
			b.hull(PoiBuilder.corners_of(Rect2(x - 0.3, -1.7, 0.6, 3.4), -2.5, Rect2(x - 0.3, -1.35, 0.6, 2.7), -0.95), P.CONCRETE_DARK)
		var was := b.use(Tier.DETAIL)
		b.letter("JET A" if k == 0 else "AVGAS", Vector3(-3.0, 0.1, 1.77), 0.85, P.RED)
		# Weld rings, straps over the cradles, a manhole with its bolts and a vent.
		for x: float in [-5.2, 5.2]:
			b.turned([Vector2(1.75, -0.05), Vector2(1.79, -0.03), Vector2(1.79, 0.03), Vector2(1.75, 0.05)], 24, [tint.darkened(0.1)], Vector3(x, 0, 0), over)
		for x: float in [-4.0, 0.0, 4.0]:
			b.turned([Vector2(1.75, -0.12), Vector2(1.8, -0.12), Vector2(1.8, 0.12), Vector2(1.75, 0.12)], 24, [P.STEEL_DARK], Vector3(x, 0, 0), over)
		b.drum(Vector3(2.4, 1.6, 0), 0.4, 0.42, P.STEEL_DARK, 14, false)
		b.drum(Vector3(2.4, 2.02, 0), 0.5, 0.08, P.STEEL, 14, false)
		for n in 8:
			var bolt := Vector2.from_angle(TAU * n / 8.0) * 0.42
			b.drum(Vector3(2.4 + bolt.x, 2.1, bolt.y), 0.035, 0.04, P.CHARCOAL, 6, false)
		b.pipe(Vector3(-2.0, 1.6, 0), Vector3(-2.0, 2.6, 0), 0.07, P.STEEL_DARK)
		b.drum(Vector3(-2.0, 2.56, 0), 0.16, 0.1, P.STEEL_DARK, 10, false)
		b.pipe(Vector3(5.2, -1.5, 0), Vector3(5.2, -2.1, 0), 0.12, P.STEEL_DARK)
		b.pipe(Vector3(5.2, -2.1, 0), Vector3(8.2, -2.1, 0), 0.12, P.STEEL_DARK)
		b.use(was)
		b.pop()
	b.drum(Vector3(7.6, 0, -4.6), 2.7, 7.2, P.WHITE, 18)
	b.turned([Vector2(2.75, 5.4), Vector2(2.75, 6.4)], 18, [P.ORANGE], Vector3(7.6, 0, -4.6))
	b.turned([Vector2(2.85, 7.2), Vector2(2.85, 7.35), Vector2(2.2, 7.72), Vector2(1.2, 8.0), Vector2(0.3, 8.1), Vector2(0.3, 8.32), Vector2(0, 8.4)], 20, [P.STEEL], Vector3(7.6, 0, -4.6))
	for y: float in [0.1, 2.4, 4.8]:
		b.turned([Vector2(2.7, -0.05), Vector2(2.76, -0.03), Vector2(2.76, 0.03), Vector2(2.7, 0.05)], 20, [P.WHITE.darkened(0.1)], Vector3(7.6, y, -4.6))
	var tier := b.use(Tier.DETAIL)
	b.pipe(Vector3(5.0, 0.4, -5.2), Vector3(5.0, 0.4, 5.6), 0.14, P.STEEL_DARK)
	b.pipe(Vector3(5.0, 0.4, 5.6), Vector3(9.0, 0.4, 5.6), 0.14, P.STEEL_DARK)
	# The live world hangs a climbable ladder on the standing tank.
	# The pump fills up from here too: a bay of the station in world_interactive_props.gd.
	b.block(Vector3(9.4, 0.75, 5.6), Vector3(1.2, 1.5, 0.8), P.RED)
	b.box(Vector3(9.4, 1.1, 6.02), Vector3(0.7, 0.4, 0.05), P.WHITE)
	b.box(Vector3(9.4, 1.12, 6.05), Vector3(0.5, 0.2, 0.03), P.CHARCOAL)
	b.box(Vector3(10.05, 1.05, 5.75), Vector3(0.1, 0.34, 0.12), P.CHARCOAL)
	for part: Array in [[Vector3(10.08, 0.9, 5.75), Vector3(10.16, 0.3, 5.8)], [Vector3(10.16, 0.3, 5.8), Vector3(10.1, 0.24, 5.4)], [Vector3(10.1, 0.24, 5.4), Vector3(10.0, 0.5, 5.35)]]:
		b.pipe(part[0], part[1], 0.035, P.CHARCOAL, 6)
	b.use(tier)
	b.pop()


static func windsock(b: PoiBuilder, x: float, z: float) -> void:
	b.push(x, 0, z)
	b.leg(0, 0, 0.3, 1.4, P.CONCRETE)
	b.turned([Vector2(0.16, 0.2), Vector2(0.08, 8.0), Vector2(0, 8.0)], 8, [P.WHITE])
	b.solid_box(Vector3(0, 4.0, 0), Vector3(0.24, 8.0, 0.24))
	# The sock streams out on the wind and droops a little towards its end.
	b.push(0, 7.7, 0, -35)
	for k in 5:
		var from := Vector3(0.25 + k * 0.9, -0.08 * k * k * 0.5, 0)
		var to := Vector3(0.25 + (k + 1) * 0.9, -0.08 * (k + 1) * (k + 1) * 0.5, 0)
		var way := PoiBuilder.along(to - from)
		var turn := Basis(way.x, way.z, -way.y)
		var r0 := 0.6 - k * 0.075
		var length := from.distance_to(to)
		var tint := P.ORANGE if k % 2 == 0 else P.WHITE
		b.turned([Vector2(r0, 0), Vector2(r0 - 0.075, length)], 12, [tint], from, turn)
		b.turned([Vector2(r0 - 0.1, length), Vector2(r0 - 0.03, 0)], 12, [tint.darkened(0.25)], from, turn)
	b.pop()
	b.pop()


## A flat-roofed adobe roadhouse with poles through its walls and a shaded front.
static func outpost(b: PoiBuilder, title: String) -> void:
	var wide := 13.0
	var deep := 8.0
	b.plinth(Rect2(-wide * 0.5 - 0.6, -deep * 0.5 - 0.6, wide + 1.2, deep + 4.6), 0.1, P.PAVING, P.CONCRETE)
	b.push(0, 0.1, 0)
	var tall := 3.7
	var front := [PoiParts.doorway(0, 1.6, 2.4, P.TEAL), PoiParts.clear_window(-3.9, 0.9, 2.4, 1.5), PoiParts.clear_window(3.9, 0.9, 2.4, 1.5)]
	var back := [PoiParts.door(3.0, 1.1, 2.2, P.TEAL), PoiParts.clear_window(-2.0, 1.2, 1.4, 1.0)]
	var side := [PoiParts.clear_window(0, 1.0, 1.8, 1.3)]
	PoiParts.walls(b, wide, deep, tall, P.ADOBE, front, back, side, side, P.TEAL)
	b.push(0, tall, 0)
	PoiParts.parapet(b, wide, deep, 0.9, P.ADOBE, P.RUST)
	b.pop()
	# Mud brick piled thicker at the corners, worn round, with spouts for the rain.
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			b.turned([Vector2(0.62, -0.1), Vector2(0.5, 0.9), Vector2(0.4, 2.4), Vector2(0.33, tall + 0.5), Vector2(0.3, tall + 0.98), Vector2(0.18, tall + 1.1), Vector2(0, tall + 1.14)], 14, [P.ADOBE], Vector3(x * (wide * 0.5 - 0.14), 0, z * (deep * 0.5 - 0.14)))
	var was := b.use(Tier.DETAIL)
	for way: float in [-1.0, 1.0]:
		for z: float in [-1.9, 1.9]:
			b.bar(Vector3(way * wide * 0.5, tall + 0.16, z), Vector3(way * (wide * 0.5 + 0.6), tall + 0.08, z), 0.2, 0.12, P.TIMBER_DARK)
	for k in 9:
		b.pipe(Vector3(-5.6 + k * 1.4, tall - 0.2, deep * 0.5 - 0.1), Vector3(-5.6 + k * 1.4, tall - 0.2, deep * 0.5 + 0.55), 0.13, P.TIMBER_DARK)
	b.box(Vector3(0, tall + 0.62, deep * 0.5 + 0.13), Vector3(title.length() * 0.66 + 0.8, 0.95, 0.26), P.RUST)
	b.letter(title, Vector3(0, tall + 0.62, deep * 0.5 + 0.27), 0.58, P.WARM, true)
	b.use(was)
	PoiParts.porch(b, 0, deep * 0.5, wide - 0.4, 3.0, 2.5, P.RUST, P.TIMBER_DARK)
	PoiParts.counter(b, 0, -1.8, 6.0, 0.0, P.RUST)
	PoiParts.shelves(b, 0, -deep * 0.5 + 0.6, 7.0)
	PoiShops.roadhouse(b, title, [front, back, side, side])
	PoiParts.barrel(b, -5.6, 0, deep * 0.5 + 0.8)
	PoiParts.bench(b, 3.8, deep * 0.5 + 0.7)
	b.lamp(Vector3(0, 3.0, 0), 8.0, 0.7)
	b.pop()


# The motel at the canyon mouth

static func desert_rose_motel(b: PoiBuilder) -> void:
	b.group(&"Turnaround")
	b.crossing(5.2)
	PoiKitTown.lots(b, ROSE_LOTS)
	PoiKitTown._stalls(b, 35.0, -1.0, 3.0, 20.6)
	b.group(&"Motel")
	b.push(-26, 0, -42)
	PoiKitTown.motel(b, 7, P.TEAL, P.ADOBE, P.RUST)
	b.pop()
	b.group(&"MotelSign")
	_rose_sign(b, 2, -20)
	b.group(&"GasStation")
	b.push(-22, 0, 27, 180)
	PoiKitTown.gas_station(b, "DESERT ROSE", P.TEAL, true)
	b.pop()
	b.group(&"Outpost")
	b.push(24, 0, 30, 180)
	outpost(b, "TRADING POST")
	b.pop()
	b.group(&"RestStop")
	PoiParts.ramada(b, 46, 24, 180, 10.0, 6.5, P.TEAL, P.RUST)
	PoiParts.ramada(b, 28, -28, 0, 10.0, 6.5, P.RUST, P.TIMBER_DARK)
	b.group(&"WaterTower")
	PoiParts.water_tower(b, 34, -50, 15.0, 3.2, "ROSE", P.RUST, P.CREAM, 0)
	b.group(&"FuelTank")
	b.push(-50, 0, 34)
	b.footing(Rect2(-3, -3, 6, 6), 0.15, P.CONCRETE)
	b.drum(Vector3(0, 0.15, 0), 2.2, 5.0, P.WHITE, 16)
	b.turned([Vector2(2.26, 3.6), Vector2(2.26, 4.4)], 16, [P.TEAL])
	b.turned([Vector2(2.3, 5.15), Vector2(0, 5.8)], 16, [P.STEEL])
	b.pop()
	for spot: Vector2 in [Vector2(-44, -26), Vector2(-8, -26), Vector2(44, -20)]:
		PoiParts.streetlamp(b, spot.x, spot.y, 0)


## A tall blade sign with a lit rose on top.
static func _rose_sign(b: PoiBuilder, x: float, z: float) -> void:
	var was := b.use(Tier.SKYLINE)
	b.push(x, 0, z, 90)
	for side: float in [-1.0, 1.0]:
		b.leg(side * 0.9, 0, 12.0, 0.34, P.WHITE)
	b.block(Vector3(0, 8.0, 0), Vector3(3.0, 6.4, 0.5), P.TEAL)
	b.box(Vector3(0, 11.3, 0), Vector3(3.3, 0.2, 0.7), P.WHITE)
	b.box(Vector3(0, 4.7, 0), Vector3(3.3, 0.2, 0.7), P.WHITE)
	b.block(Vector3(0, 3.7, 0), Vector3(5.2, 1.4, 0.4), P.CREAM)
	b.skin = Coat.GLOW
	for k in 5:
		var way := Vector2.from_angle(TAU * k / 5.0 + 0.3) * 0.75
		b.box(Vector3(way.x, 12.6 + way.y, 0), Vector3(1.05, 1.05, 0.34), Color("ff5d7a"), Basis(Vector3.BACK, TAU * k / 5.0 + 0.3))
	b.box(Vector3(0, 12.6, 0), Vector3(0.8, 0.8, 0.5), P.WARM, Basis(Vector3.BACK, PI * 0.25))
	b.skin = Coat.MATTE
	b.use(Tier.SHELL)
	for face_yaw: float in [0.0, 180.0]:
		b.push(0, 0, 0, face_yaw)
		for k in 5:
			b.letter("MOTEL"[k], Vector3(0, 10.4 - k * 1.2, 0.28), 0.95, P.WARM, true)
		b.letter("VACANCY", Vector3(0, 3.7, 0.23), 0.72, P.RUST)
		b.pop()
	b.pop()
	b.use(was)
