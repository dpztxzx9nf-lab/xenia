extends "res://scripts/zone_props.gd"

## What stands along the highway: the gas station, the barn, the country houses, the
## crossroads, and the rails, fences, signs and power lines between them.
##
## Each place is built in the frame that `beside` gives: +z faces the road and the origin
## is in the middle of it, so -z is the way in from the road.

const CREAM := Color("FFF4D6")
const TEAL := Color("1AA6B8")
const ORANGE := Color("F56B1A")
const CORAL := Color("E8453C")
const SUN := Color("F7B317")
const BARN_RED := Color("B7332B")
const HAY := Color("E6BC55")
const BLACK := Color("1E2126")
const SIGN_GREEN := Color("1F7A4D")
const RAIL := Color("C6CCD0")
const FENCE := Color("9C7148")
const DUMPSTER_BLUE := Color("2468B4")
const NEAR := 100.0  # How far off small things are still drawn.

const GAS_AT := Vector2(-50, 128)
const BARN_AT := Vector2(-50, -140)
const YARD := 19.0  # From the middle of the road to the front of a house.
const HOUSE := Vector2(11.0, 8.4)
## The country houses: the spot on the road, which road (0 the loop, 1 north-south, 2 main
## street, 3 mill lane), its side, the walls and the roof.
const HOUSES := [
	[Vector2(-50, -68), 1, -1.0, Color("F2D16B"), Color("5B6675")],
	[Vector2(-50, 78), 1, 1.0, Color("8CC7D6"), Color("8A4636")],
	[Vector2(8, -275), 0, 1.0, Color("F3EBD8"), Color("B0473A")],
	[Vector2(165, -221), 0, 1.0, Color("A9CF8E"), Color("5B6675")],
	[Vector2(265, -74), 0, 1.0, Color("F0A878"), Color("4F5B57")],
	[Vector2(265, 62), 0, -1.0, Color("F3EBD8"), Color("2F7F8C")],
	[Vector2(196, 204), 0, 1.0, Color("8CC7D6"), Color("5B6675")],
	[Vector2(-10, 263), 0, 1.0, Color("F2D16B"), Color("8A4636")],
	[Vector2(-226, 166), 0, 1.0, Color("F3EBD8"), Color("4F5B57")],
	[Vector2(-285, 8), 0, 1.0, Color("A9CF8E"), Color("B0473A")],
	[Vector2(-236, -174), 0, 1.0, Color("F0A878"), Color("5B6675")],
	[Vector2(57, 122), 3, -1.0, Color("F3EBD8"), Color("B0473A")],
	[Vector2(57, 196), 3, 1.0, Color("F2D16B"), Color("2F7F8C")],
	[Vector2(178, 0), 2, -1.0, Color("8CC7D6"), Color("8A4636")],
	[Vector2(214, 0), 2, 1.0, Color("F0A878"), Color("4F5B57")],
]

var wooden: Array[Rect2] = []  # Floors that sound like boards.
var _breaks: Array[Array] = []  # Openings in the roadside: [road, side, from, to].


func _lay_out() -> void:
	for home: Array in HOUSES:
		var road: Road = roads[home[1]]
		var s := road.along(home[0])
		var frame := road.at(s)
		var middle := frame.origin + frame.y * float(home[2]) * (YARD + HOUSE.y * 0.5)
		plots.append(Vector3(middle.x, middle.y, 15.0))
		wooden.append(Rect2(middle - Vector2.ONE * 4.2, Vector2.ONE * 8.4))
		_breaks.append([road, home[2], s - 7.0, s + 9.5])
	paved.append(Rect2(-39, 104, 43, 48))
	for x: float in [-15.0, 15.0]:
		paved.append(Rect2(-46, GAS_AT.y + x - 4.5, 7.5, 9))
	var up := north_south
	_breaks.append([up, -1.0, up.along(GAS_AT) - 27.0, up.along(GAS_AT) + 27.0])
	_breaks.append([up, 1.0, up.along(BARN_AT) - 6.0, up.along(BARN_AT) + 6.0])
	for side: float in [-1.0, 1.0]:
		_breaks.append([up, side, up.along(CROSSROADS) - 24.0, up.along(CROSSROADS) + 24.0])
		_breaks.append([main_street, side, -1.0, 210.0])
	for road in [north_south, main_street, mill_lane]:
		for end: float in [0.0, road.length]:
			var s := loop_road.along(road.at(end).origin)
			if loop_road.at(s).origin.distance_to(road.at(end).origin) < 2.0:
				_breaks.append([loop_road, 1.0, s - 20.0, s + 20.0])
				for side: float in [-1.0, 1.0]:
					_breaks.append([road, side, end - 20.0, end + 20.0])
	for side: float in [-1.0, 1.0]:
		_breaks.append([mill_lane, side, -1.0, 56.0])
		_breaks.append([pass_approach, side, -1.0, 20.0])
	var turn_off := loop_road.along(pass_approach.at(0).origin)
	_breaks.append([loop_road, -1.0, turn_off - 20.0, turn_off + 20.0])


func _open_at(road: Road, side: float, from: float, to: float) -> bool:
	for gap in _breaks:
		if gap[0] == road and gap[1] == side and from < gap[3] and to > gap[2]:
			return true
	return false


func _worn(spot: Vector2) -> float:
	var yard := _outside(Rect2(BARN_AT.x - 72, BARN_AT.y - 20, 52, 40), spot) + _rough.get_noise_2dv(spot * 5.0) * 9.0
	return maxf(super(spot), 1.0 - smoothstep(-1.0, 6.0, yard))


func _landmarks() -> void:
	beside(north_south, north_south.along(GAS_AT), -1.0, _gas_station)
	beside(north_south, north_south.along(BARN_AT), 1.0, _barn_yard)
	for i in HOUSES.size():
		var home: Array = HOUSES[i]
		beside(roads[home[1]], roads[home[1]].along(home[0]), home[2], _homestead.bind(home[3], home[4], i))
	_crossroads()


# Parts of buildings

## A wall along x with openings, its outside at z = 0. Each opening is
## [middle, width, sill, head]. What is drawn is exactly what is solid.
func _pierced(kind: String, tint: Color, wide: float, tall: float, gaps: Array, lining := Color.TRANSPARENT, frame := TRIM, thick := 0.2) -> void:
	var piece := func(from: float, to: float, low: float, high: float) -> void:
		if to - from < 0.02 or high - low < 0.02:
			return
		var middle := Vector3((from + to) * 0.5, (low + high) * 0.5, -thick * 0.5)
		box(kind, middle, Vector3(to - from, high - low, thick), tint, true)
		if lining.a > 0.0:
			box("flat", middle - Vector3(0, 0, thick * 0.5 + 0.015), Vector3(to - from, high - low, 0.03), lining)
	var x := -wide * 0.5
	for gap: Array in gaps:
		var from: float = gap[0] - gap[1] * 0.5
		var to: float = gap[0] + gap[1] * 0.5
		piece.call(x, from, 0.0, tall)
		piece.call(from, to, 0.0, gap[2])
		piece.call(from, to, gap[3], tall)
		x = to
		for side: float in [from - 0.02, to + 0.02]:
			box("flat", Vector3(side, (gap[2] + gap[3]) * 0.5, -thick * 0.5), Vector3(0.14, gap[3] - gap[2] + 0.14, thick + 0.12), frame)
		box("flat", Vector3(gap[0], gap[3] + 0.02, -thick * 0.5), Vector3(gap[1] + 0.3, 0.16, thick + 0.16), frame)
		if gap[2] > 0.3:
			box("flat", Vector3(gap[0], gap[2] - 0.02, -thick * 0.5), Vector3(gap[1] + 0.3, 0.1, thick + 0.24), frame)
			box("flat", Vector3(gap[0], (gap[2] + gap[3]) * 0.5, -thick * 0.5), Vector3(gap[1], 0.05, 0.05), frame)
			box("flat", Vector3(gap[0], (gap[2] + gap[3]) * 0.5, -thick * 0.5), Vector3(0.05, gap[3] - gap[2], 0.05), frame)
	piece.call(x, wide * 0.5, 0.0, tall)


## The end of a roof, seen from both sides. `line` is [half width, height], lowest first.
func _gable(kind: String, tint: Color, line: Array) -> void:
	for i in line.size() - 1:
		var low := [Vector3(-line[i][0], line[i][1], 0), Vector3(line[i][0], line[i][1], 0)]
		var high := [Vector3(line[i + 1][0], line[i + 1][1], 0), Vector3(-line[i + 1][0], line[i + 1][1], 0)]
		quad(kind, low[0], low[1], high[0], high[1], tint)
		var back := Vector3(0, 0, -0.15)
		quad(kind, low[1] + back, low[0] + back, high[1] + back, high[0] + back, tint.darkened(0.15))
		var wide: float = line[i][0] + line[i + 1][0]
		solid(Vector3(0, (line[i][1] + line[i + 1][1]) * 0.5, -0.075), Vector3(wide, line[i + 1][1] - line[i][1], 0.15))


## A roof over a gable line, its ridge along z.
func _roof(kind: String, tint: Color, line: Array, long: float, eaves := 0.6) -> void:
	for i in line.size() - 1:
		var low := Vector2(line[i][0], line[i][1])
		var high := Vector2(line[i + 1][0], line[i + 1][1])
		var way := (low - high).normalized()
		if i == 0:
			low += way * eaves
		var middle := (low + high) * 0.5 + Vector2(-way.y, way.x) * 0.08
		for side: float in [-1.0, 1.0]:
			var lean := Vector3(0, 0, rad_to_deg(way.angle()) * side)
			turned(kind, Vector3(middle.x * side, middle.y, 0), Vector3(low.distance_to(high) + 0.1, 0.16, long), lean, tint, true)
			for end: float in [-1.0, 1.0]:
				turned("flat", Vector3(middle.x * side, middle.y - 0.03, end * long * 0.5), Vector3(low.distance_to(high) + 0.12, 0.28, 0.1), lean, TRIM)


func _light(spot: Vector3, energy: float, reach: float) -> void:
	var lamp := _lamp(spot, Color("FFD9A6"), energy, reach)
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 45.0
	lamp.distance_fade_length = 12.0


# Gas station

func _gas_station() -> void:
	var lot := Color("8E8C86")
	# The lot, with driveways that open towards the road.
	patch(PackedVector2Array([Vector2(-24, -11), Vector2(24, -11), Vector2(24, -54), Vector2(-24, -54)]), DECK + 0.012, lot)
	for x: float in [-15.0, 15.0]:
		patch(PackedVector2Array([Vector2(x - 7.5, -HIGHWAY + 0.1), Vector2(x + 7.5, -HIGHWAY + 0.1), Vector2(x + 5.4, -8), Vector2(x + 4.5, -11.02), Vector2(x - 4.5, -11.02), Vector2(x - 5.4, -8)]), DECK + 0.012, lot)
	for i in 5:
		box("flat", Vector3(0, DECK + 0.014, -13.0 - i * 9.0), Vector3(48, 0.006, 0.07), lot.darkened(0.18))
		box("flat", Vector3(-18.0 + i * 9.0, DECK + 0.014, -32.5), Vector3(0.07, 0.006, 43), lot.darkened(0.18))
	for edge: Array in [[Vector3(0, 0.08, -10.85), Vector3(21, 0.2, 0.3)], [Vector3(-24.1, 0.08, -32.5), Vector3(0.3, 0.2, 43.3)], [Vector3(24.1, 0.08, -32.5), Vector3(0.3, 0.2, 43.3)]]:
		box("flat", edge[0], edge[1], CREAM.darkened(0.12), true)
	within(Vector3(0, DECK, -21.5), 0.0, _canopy)
	within(Vector3(0, DECK, -36), 0.0, _store)
	_pylon(Vector3(0, 0, -8.8))
	# Parking in front of the store.
	for i in 8:
		box("flat", Vector3(-9.8 + i * 2.8, DECK + 0.02, -32.2), Vector3(0.12, 0.006, 4.6), LINE_WHITE)
		if i < 7 and i != 3:
			bevel("concrete", Vector3(-8.4 + i * 2.8, DECK + 0.07, -34.1), Vector3(1.8, 0.14, 0.2), CREAM, 0.03, true)
	_car(Vector3(9.2, DECK, -13.6), 24.0, BLACK, false, true)
	_car(Vector3(-4.6, DECK, -21.6), 3.0, CORAL)
	_car(Vector3(-7.2, DECK, -31.6), 96.0, Color("E8E2D0"))
	_pickup(Vector3(18.5, DECK, -27.0), 78.0, SUN)
	_dumpster(Vector3(13.4, DECK, -39.5), 90.0, DUMPSTER_BLUE)
	_dumpster(Vector3(13.6, DECK, -43.2), 84.0, DUMPSTER_BLUE.darkened(0.12))
	_crates(Vector3(-13.6, DECK, -28.4))
	_crates(Vector3(5.6, DECK, -16.2))
	_crates(Vector3(-12.6, DECK, -44.4))
	_pallet(Vector3(15.2, DECK, -34.4), 12.0)
	_barrier(Vector3(-17.5, DECK, -14.2), 74.0)
	_barrier(Vector3(-20.0, DECK, -15.8), 40.0)
	reach = NEAR
	for i in 3:
		_rubbish(Vector3(12.0 - i * 9.0, DECK, -37.0 - 11.5 * float(i == 1)))
	reach = 0.0
	# The back fence, with a way through to the fields.
	for x: float in [-13.5, 13.5]:
		_board_fence(Vector3(x, 0, -55.2), 19.0)


func _canopy() -> void:
	const HIGH := 5.1
	for x: float in [-7.6, 7.6]:
		for z: float in [-2.6, 2.6]:
			bevel("flat", Vector3(x, HIGH * 0.5, z), Vector3(0.5, HIGH, 0.5), CREAM, 0.05)
			box("flat", Vector3(x, 0.75, z), Vector3(0.58, 1.0, 0.58), ORANGE)
			solid(Vector3(x, HIGH * 0.5, z), Vector3(0.52, HIGH, 0.52))
	# Three bands all round: cream, orange, teal.
	box("flat", Vector3(0, HIGH + 0.5, 0), Vector3(22, 1.0, 11.4), CREAM, true)
	for band: Array in [[0.22, 0.24, TEAL], [0.62, 0.42, ORANGE]]:
		box("flat", Vector3(0, HIGH + band[0], 0), Vector3(22.12, band[1], 11.52), band[2])
	box("flat", Vector3(0, HIGH + 1.02, 0), Vector3(22.2, 0.1, 11.6), CREAM.darkened(0.08))
	for i in 3:
		for z: float in [-2.6, 2.6]:
			box("glow", Vector3((i - 1) * 6.4, HIGH - 0.02, z), Vector3(1.8, 0.05, 0.7), Color("FFF3D2"))
	words("GAS", Vector3(-8.6, HIGH + 0.6, 5.78), 0.95, CREAM)
	words("OPEN ROAD", Vector3(5.6, HIGH + 0.62, 5.78), 0.62, CREAM)
	for side: float in [-1.0, 1.0]:
		words("GAS", Vector3(side * 11.08, HIGH + 0.6, 0), 0.95, CREAM, side * 90.0)
	for z: float in [-2.6, 2.6]:
		bevel("concrete", Vector3(0, 0.08, z), Vector3(17.4, 0.18, 1.3), CREAM.darkened(0.14), 0.04, true)
		for x: float in [-4.4, 4.4]:
			_pump(Vector3(x, 0.17, z))
		for x: float in [-9.2, 9.2]:
			rod("flat", Vector3(x, 0, z), Vector3(x, 0.95, z), 0.11, 0.11, SUN, 8)
			solid(Vector3(x, 0.47, z), Vector3(0.22, 0.95, 0.22))
	_light(Vector3(0, HIGH - 0.6, 0), 1.0, 12.0)


func _pump(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		bevel("flat", Vector3(0, 0.85, 0), Vector3(1.0, 1.7, 0.56), TEAL, 0.05, true)
		bevel("flat", Vector3(0, 1.86, 0), Vector3(1.08, 0.34, 0.62), ORANGE, 0.05)
		for side: float in [-1.0, 1.0]:
			box("flat", Vector3(0, 1.32, side * 0.285), Vector3(0.72, 0.44, 0.02), BLACK)
			box("flat", Vector3(0, 1.36, side * 0.3), Vector3(0.52, 0.2, 0.01), Color("C9E6C1"))
			box("flat", Vector3(0, 0.6, side * 0.285), Vector3(0.72, 0.6, 0.02), CREAM)
			box("flat", Vector3(side * 0.53, 1.12, 0), Vector3(0.1, 0.34, 0.18), BLACK)
			var last := Vector3(side * 0.55, 1.0, 0.06)
			for next: Vector3 in [Vector3(side * 0.68, 0.45, 0.1), Vector3(side * 0.66, 0.3, 0.2), Vector3(side * 0.56, 0.5, 0.24)]:
				rod("flat", last, next, 0.022, 0.022, BLACK, 5, false)
				last = next
	)


func _store() -> void:
	const WIDE := 20.0
	const DEEP := 11.0
	const TALL := 3.6
	var white := CREAM.lightened(0.1)
	box("flat", Vector3(0, 0.03, -DEEP * 0.5), Vector3(WIDE, 0.08, DEEP), Color("D8CFB8"), true)
	for i in 4:
		for j in 7:
			if (i + j) % 2:
				box("flat", Vector3(-WIDE * 0.5 + (j + 0.5) * WIDE / 7.0, 0.072, -(i + 0.5) * DEEP / 4.0), Vector3(WIDE / 7.0, 0.006, DEEP / 4.0), Color("9CC9C4"))
	_pierced("flat", white, WIDE, TALL, [[-6.2, 5.0, 0.7, 2.7], [0.0, 2.2, 0.0, 2.6], [6.2, 5.0, 0.7, 2.7]], CREAM, TEAL)
	within(Vector3(0, 0, -DEEP), 180.0, _pierced.bind("flat", white, WIDE, TALL, [[-6.5, 1.8, 0.0, 2.4]], CREAM, TEAL))
	for side: float in [-1.0, 1.0]:
		within(Vector3(side * WIDE * 0.5, 0, -DEEP * 0.5), side * 90.0, _pierced.bind("flat", white, DEEP, TALL, [], CREAM, TEAL))
		within(Vector3(side * WIDE * 0.5, 0, -DEEP * 0.5), side * 90.0, func() -> void:
			box("flat", Vector3(0, 0.45, 0.02), Vector3(DEEP, 0.7, 0.08), TEAL)
			box("flat", Vector3(0, 0.9, 0.02), Vector3(DEEP, 0.14, 0.08), ORANGE)
		)
	box("flat", Vector3(0, TALL + 0.12, -DEEP * 0.5), Vector3(WIDE + 0.5, 0.24, DEEP + 0.5), CREAM.darkened(0.1), true)
	box("flat", Vector3(0, TALL + 0.65, 0.02), Vector3(WIDE + 0.5, 1.0, 0.36), ORANGE, true)
	box("flat", Vector3(0, TALL + 1.18, 0.02), Vector3(WIDE + 0.7, 0.12, 0.5), CREAM)
	for side: float in [-1.0, 1.0]:
		box("flat", Vector3(side * (WIDE * 0.5 + 0.1), TALL + 0.5, -DEEP * 0.5), Vector3(0.3, 0.6, DEEP), ORANGE)
	words("FOOD MART", Vector3(0, TALL + 0.66, 0.21), 0.82, CREAM)
	box("sheet", Vector3(5.0, TALL + 0.8, -7.0), Vector3(2.2, 1.2, 1.6), Color("B4BBBC"))
	# A flat roof over the doors.
	box("flat", Vector3(0, 2.95, 0.85), Vector3(5.0, 0.18, 1.7), TEAL)
	for side: float in [-1.0, 1.0]:
		rod("flat", Vector3(side * 2.3, 0, 1.5), Vector3(side * 2.3, 2.9, 1.5), 0.06, 0.06, CREAM, 8)
	reach = NEAR
	# Ice, gas bottles and a board by the doors.
	bevel("flat", Vector3(4.6, 0.95, 0.5), Vector3(1.9, 1.8, 0.85), CREAM, 0.05, true)
	box("flat", Vector3(4.6, 1.45, 0.935), Vector3(1.7, 0.6, 0.02), Color("3C8FD0"))
	words("ICE", Vector3(4.6, 1.45, 0.95), 0.5, CREAM)
	box("metal", Vector3(-4.8, 0.8, 0.5), Vector3(1.9, 1.5, 0.75), STEEL)
	solid(Vector3(-4.8, 0.8, 0.5), Vector3(1.9, 1.5, 0.75))
	for i in 4:
		lathe("flat", Vector3(-5.5 + i * 0.46, 0.2, 0.92), [Vector2(0.16, 0), Vector2(0.18, 0.1), Vector2(0.18, 0.4), Vector2(0.08, 0.52), Vector2(0.08, 0.6)], CREAM, 8)
	# Inside: a counter by the doors, two aisles and coolers down the back.
	within(Vector3(0, 0.07, 0), 0.0, func() -> void:
		box("flat", Vector3(-6.4, 0.55, -2.9), Vector3(4.4, 1.1, 0.8), TEAL, true)
		box("flat", Vector3(-6.4, 1.13, -2.9), Vector3(4.6, 0.08, 0.96), CREAM)
		box("flat", Vector3(-5.4, 1.34, -2.9), Vector3(0.5, 0.34, 0.42), BLACK)
		box("flat", Vector3(-7.6, 1.32, -2.9), Vector3(0.7, 0.3, 0.3), ORANGE)
		_shelf(Vector3(1.6, 0, -4.6), 4.2, 90.0)
		_shelf(Vector3(4.6, 0, -4.6), 4.2, 90.0)
		_shelf(Vector3(8.9, 0, -3.8), 5.0, 90.0)
		for i in 6:
			var x := -7.2 + i * 1.7
			bevel("flat", Vector3(x, 1.15, -DEEP + 0.7), Vector3(1.62, 2.3, 0.9), CREAM.darkened(0.04), 0.04)
			box("glass", Vector3(x, 1.1, -DEEP + 1.16), Vector3(1.36, 1.8, 0.02), Color("27424B"))
			box("flat", Vector3(x, 2.12, -DEEP + 1.17), Vector3(1.4, 0.18, 0.02), Color("3C8FD0"))
		solid(Vector3(-2.95, 1.15, -DEEP + 0.7), Vector3(10.2, 2.3, 0.9))
		for x: float in [-5.0, 2.8]:
			box("glow", Vector3(x, TALL - 0.12, -5.2), Vector3(2.6, 0.05, 0.5), Color("FFF3D2"))
	)
	reach = 0.0
	_light(Vector3(0, TALL - 0.7, -5.0), 1.1, 12.0)


func _pylon(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		for z: float in [-0.95, 0.95]:
			box("flat", Vector3(0, 4.4, z), Vector3(0.34, 8.8, 0.34), CREAM)
			solid(Vector3(0, 2.4, z), Vector3(0.36, 4.8, 0.36))
		bevel("flat", Vector3(0, 8.7, 0), Vector3(0.62, 2.3, 3.8), ORANGE, 0.08)
		box("flat", Vector3(0, 7.38, 0), Vector3(0.66, 0.34, 3.86), TEAL)
		bevel("flat", Vector3(0, 6.05, 0), Vector3(0.56, 2.2, 3.5), CREAM, 0.06)
		for side: float in [-1.0, 1.0]:
			words("GAS", Vector3(side * 0.33, 8.68, 0), 1.7, CREAM, side * 90.0)
			words("REGULAR  3.19", Vector3(side * 0.3, 6.5, 0), 0.5, BLACK, side * 90.0)
			words("DIESEL  - - -", Vector3(side * 0.3, 5.7, 0), 0.5, CORAL, side * 90.0)
	)


# Farm

func _barn_yard() -> void:
	# A dirt drive in from the road.
	patch(PackedVector2Array([Vector2(-6.5, -HIGHWAY - 0.2), Vector2(6.5, -HIGHWAY - 0.2), Vector2(3.6, -10), Vector2(3.2, -34), Vector2(-3.2, -34), Vector2(-3.6, -10)]), 0.02, DIRT)
	within(Vector3(0, 0, -34), 0.0, _barn)
	_silo(Vector3(-14.6, 0, -41), 2.9, 11.5)
	_silo(Vector3(-15.4, 0, -48.4), 2.4, 8.5)
	within(Vector3(20.5, 0, -46), 0.0, _shed)
	_wind_pump(Vector3(27, 0, -27))
	_tractor(Vector3(8.4, 0, -25.5), 152.0)
	_pickup(Vector3(-10.4, 0, -24.5), 38.0, TEAL)
	_trough(Vector3(17.5, 0, -30.5), 8.0)
	_crates(Vector3(12.4, 0, -36.8))
	_crates(Vector3(-24.4, 0, -30.4))
	_pallet(Vector3(-20.5, 0, -22.5), 70.0)
	for spot: Array in [[-17.0, -19.5, 10.0], [-18.6, -20.2, 14.0], [15.4, -20.0, 95.0], [-27.0, -45.0, 40.0], [24.0, -61.0, 20.0], [2.0, -66.5, 70.0], [-13.0, -68.0, 0.0], [12.0, -82.0, 35.0], [-10.0, -86.0, 80.0], [-29.0, -79.0, 15.0], [30.0, -88.0, 120.0]]:
		_round_bale(Vector3(spot[0], 0, spot[1]), spot[2])
	# Fences all round, with gates to the road, the fields and each side.
	for run: Array in [
		[Vector2(-34, -13), Vector2(-5, -13)], [Vector2(5, -13), Vector2(34, -13)],
		[Vector2(-34, -13), Vector2(-34, -38)], [Vector2(-34, -44), Vector2(-34, -73)],
		[Vector2(34, -13), Vector2(34, -36)], [Vector2(34, -42), Vector2(34, -73)],
		[Vector2(-34, -73), Vector2(-4, -73)], [Vector2(4, -73), Vector2(34, -73)],
	]:
		_rail_fence(run[0], run[1])
	for x: float in [-5.0, 5.0]:
		bevel("boards", Vector3(x, 1.9, -13), Vector3(0.36, 3.8, 0.36), FENCE.darkened(0.25), 0.05, true)
	bevel("boards", Vector3(0, 3.9, -13), Vector3(11.4, 0.34, 0.36), FENCE.darkened(0.2), 0.05)
	box("flat", Vector3(0, 3.25, -13), Vector3(4.8, 0.8, 0.12), BARN_RED)
	words("RED BARN FARM", Vector3(0, 3.25, -12.93), 0.5, CREAM)
	words("RED BARN FARM", Vector3(0, 3.25, -13.07), 0.5, CREAM, 180.0)


func _barn() -> void:
	const WIDE := 18.0
	const DEEP := 26.0
	const EAVE := 5.2
	var line := [[9.0, EAVE], [6.1, 8.5], [0.0, 10.4]]
	var planks := FENCE.darkened(0.1)
	box("flat", Vector3(0, 0.02, -DEEP * 0.5), Vector3(WIDE, 0.08, DEEP), Color("B58E5E"), true)
	_pierced("boards", BARN_RED, WIDE, EAVE, [[-6.6, 1.4, 1.4, 2.6], [0.0, 5.6, 0.0, 4.5], [6.6, 1.4, 1.4, 2.6]], planks, CREAM, 0.24)
	_gable("boards", BARN_RED, line)
	within(Vector3(0, 0, -DEEP), 180.0, func() -> void:
		_pierced("boards", BARN_RED, WIDE, EAVE, [[0.0, 4.4, 0.0, 4.0]], planks, CREAM, 0.24)
		_gable("boards", BARN_RED, line)
	)
	for side: float in [-1.0, 1.0]:
		var gaps := [[-8.0, 1.4, 1.4, 2.6], [0.0, 1.4, 1.4, 2.6], [8.0, 1.8, 0.0, 2.4]]
		within(Vector3(side * WIDE * 0.5, 0, -DEEP * 0.5), side * 90.0, _pierced.bind("boards", BARN_RED, DEEP, EAVE, gaps, planks, CREAM, 0.24))
		for z: float in [0.04, -DEEP - 0.04]:
			box("flat", Vector3(side * (WIDE * 0.5 - 0.1), EAVE * 0.5, z), Vector3(0.42, EAVE, 0.14), CREAM)
	within(Vector3(0, 0, -DEEP * 0.5), 0.0, _roof.bind("sheet", Color("7E8B93"), line, DEEP + 1.5))
	# Sliding doors, left open.
	for side: float in [-1.0, 1.0]:
		within(Vector3(side * 4.4, 0.15, 0.18), 0.0, _barn_door.bind(2.9, 4.4))
		within(Vector3(side * 3.6, 0.15, -DEEP - 0.18), 180.0, _barn_door.bind(2.3, 3.9))
	box("metal", Vector3(0, 4.66, 0.22), Vector3(12.4, 0.12, 0.1), STEEL)
	within(Vector3(0, 6.0, 0.1), 0.0, _barn_door.bind(2.2, 2.0))
	bevel("boards", Vector3(0, 9.3, 0.9), Vector3(0.26, 0.3, 2.4), planks.darkened(0.2), 0.04)
	rod("flat", Vector3(0, 9.2, 1.8), Vector3(0, 7.9, 1.8), 0.025, 0.025, BLACK, 5)
	# The little tower on the ridge.
	within(Vector3(0, 10.2, -DEEP * 0.5), 0.0, func() -> void:
		box("boards", Vector3(0, 0.7, 0), Vector3(1.8, 1.5, 1.8), CREAM)
		taper("sheet", Vector3(0, 1.45, 0), Vector2(2.4, 2.4), Vector2(0.1, 0.1), 1.1, Color("7E8B93"))
		rod("flat", Vector3(0, 2.4, 0), Vector3(0, 3.6, 0), 0.03, 0.03, BLACK, 5)
		box("flat", Vector3(0.1, 3.25, 0), Vector3(1.1, 0.07, 0.04), BLACK)
		box("flat", Vector3(0.5, 3.3, 0), Vector3(0.3, 0.3, 0.04), BLACK)
	)
	_barn_inside(DEEP, planks)


func _barn_door(wide: float, tall: float) -> void:
	box("boards", Vector3(0, tall * 0.5, 0), Vector3(wide, tall, 0.1), BARN_RED.lightened(0.04))
	for side: float in [-1.0, 1.0]:
		box("flat", Vector3(side * (wide * 0.5 - 0.12), tall * 0.5, 0.04), Vector3(0.24, tall, 0.12), CREAM)
		box("flat", Vector3(0, tall * 0.5 + side * (tall * 0.5 - 0.12), 0.04), Vector3(wide, 0.24, 0.12), CREAM)
		turned("flat", Vector3(0, tall * 0.5, 0.04), Vector3(Vector2(wide, tall).length() - 0.4, 0.2, 0.08), Vector3(0, 0, side * rad_to_deg(atan2(tall, wide))), CREAM)


func _barn_inside(deep: float, planks: Color) -> void:
	for i in 4:
		var z := -4.0 - i * 6.0
		for side: float in [-1.0, 1.0]:
			box("boards", Vector3(side * 5.2, 2.6, z), Vector3(0.32, 5.2, 0.32), planks.darkened(0.2))
			solid(Vector3(side * 5.2, 2.6, z), Vector3(0.32, 5.2, 0.32))
			rod("boards", Vector3(side * 5.2, 3.9, z), Vector3(side * 3.9, 5.2, z), 0.1, 0.1, planks.darkened(0.15), 5)
		box("boards", Vector3(0, 5.3, z), Vector3(17.6, 0.3, 0.3), planks.darkened(0.2))
	# The hay loft over the back half.
	box("boards", Vector3(0, 5.5, -deep + 5.6), Vector3(17.5, 0.14, 10.8), planks, true)
	for i in 5:
		_bale(Vector3(-6.0 + i * 1.5, 5.85, -deep + 9.6), 90.0 if i % 2 else 84.0)
	reach = NEAR
	# Stalls down one side, bales down the other.
	for i in 3:
		var z := -7.0 - i * 6.0
		box("boards", Vector3(-7.0, 0.7, z), Vector3(3.4, 1.3, 0.12), planks, true)
		box("boards", Vector3(-7.0, 1.4, z), Vector3(3.4, 0.12, 0.2), planks.darkened(0.2))
	for part: Array in [[6.9, 0, -5.5, 2], [6.9, 0, -8.2, 3], [6.6, 0, -15.0, 2], [6.9, 0, -17.8, 3], [-7.2, 0, -9.6, 1], [-7.0, 0, -21.6, 2]]:
		for level in int(part[3]):
			for i in 2:
				_bale(Vector3(part[0] - 0.12 * level, 0.36 + level * 0.62, part[2] - i * 0.72), 0.0 + 3.0 * (level - i))
	box("boards", Vector3(7.6, 0.95, -23.4), Vector3(2.2, 0.1, 3.4), planks.lightened(0.1))
	solid(Vector3(7.6, 0.5, -23.4), Vector3(2.2, 1.0, 3.4))
	for x: float in [6.6, 8.6]:
		for z: float in [-24.9, -21.9]:
			box("boards", Vector3(x, 0.48, z), Vector3(0.14, 0.9, 0.14), planks.darkened(0.2))
	box("flat", Vector3(7.9, 1.18, -22.8), Vector3(0.8, 0.36, 0.42), CORAL)
	reach = 0.0
	_crates(Vector3(-7.6, 0.05, -14.4))
	_crates(Vector3(2.6, 0.05, -21.4))
	for z: float in [-7.0, -19.0]:
		lathe("glow", Vector3(0, 4.5, z), [Vector2(0.02, 0), Vector2(0.14, 0.12), Vector2(0.1, 0.34)], Color("FFDFA0"), 8)
		rod("flat", Vector3(0, 4.84, z), Vector3(0, 5.3, z), 0.02, 0.02, BLACK, 4)
		_light(Vector3(0, 4.2, z), 1.1, 11.0)


func _bale(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		bevel("flat", Vector3.ZERO, Vector3(1.35, 0.6, 0.68), HAY, 0.05, true)
		for x: float in [-0.35, 0.35]:
			box("flat", Vector3(x, 0, 0), Vector3(0.05, 0.62, 0.7), Color("B4552F"))
	)


func _round_bale(spot: Vector3, yaw: float) -> void:
	within(spot + Vector3(0, 0.78, 0), yaw, func() -> void:
		rod("flat", Vector3(-0.65, 0, 0), Vector3(0.65, 0, 0), 0.8, 0.8, HAY, 14)
		for side: float in [-1.0, 1.0]:
			rod("flat", Vector3(side * 0.64, 0, 0), Vector3(side * 0.665, 0, 0), 0.56, 0.56, HAY.darkened(0.16), 12)
			rod("flat", Vector3(side * 0.65, 0, 0), Vector3(side * 0.68, 0, 0), 0.3, 0.3, HAY.lightened(0.1), 10)
		solid(Vector3.ZERO, Vector3(1.3, 1.56, 1.2))
	)


func _silo(foot: Vector3, radius: float, tall: float) -> void:
	lathe("flat", foot, [Vector2(radius + 0.2, 0), Vector2(radius + 0.2, 0.5)], CEMENT, 18)
	lathe("sheet", foot, [Vector2(radius, 0.4), Vector2(radius, tall)], Color("D5DCDD"), 18)
	for i in int(tall / 1.7):
		lathe("flat", foot + Vector3(0, 1.2 + i * 1.7, 0), [Vector2(radius + 0.05, 0), Vector2(radius + 0.05, 0.14)], Color("9FAAAE"), 18)
	lathe("flat", foot + Vector3(0, tall, 0), [Vector2(radius + 0.16, 0), Vector2(radius * 0.86, radius * 0.45), Vector2(radius * 0.5, radius * 0.78), Vector2(0.02, radius * 0.92)], BARN_RED, 18)
	for side: float in [-0.22, 0.22]:
		rod("flat", foot + Vector3(side, 0.4, radius + 0.16), foot + Vector3(side, tall, radius + 0.16), 0.03, 0.03, STEEL, 5)
	for i in int(tall / 0.5):
		box("flat", foot + Vector3(0, 0.6 + i * 0.5, radius + 0.16), Vector3(0.44, 0.04, 0.04), STEEL)
	column(foot, radius + 0.1, tall)


func _shed() -> void:
	# Open towards the yard.
	box("flat", Vector3(0, 0.02, -2.6), Vector3(9.0, 0.08, 5.2), Color("B58E5E"), true)
	within(Vector3(0, 0, -5.2), 180.0, _pierced.bind("boards", FENCE, 9.0, 2.6, [], Color.TRANSPARENT, CREAM))
	for side: float in [-1.0, 1.0]:
		within(Vector3(side * 4.5, 0, -2.6), side * 90.0, _pierced.bind("boards", FENCE, 5.2, 2.6, [], Color.TRANSPARENT, CREAM))
	for x: float in [-4.35, 0.0, 4.35]:
		box("boards", Vector3(x, 1.5, -0.1), Vector3(0.24, 3.0, 0.24), FENCE.darkened(0.25), true)
	turned("sheet", Vector3(0, 2.95, -2.5), Vector3(9.8, 0.12, 6.4), Vector3(7, 0, 0), BARN_RED.darkened(0.1), true)
	_shelf(Vector3(-2.2, 0.06, -4.6), 3.4, 0.0)
	_crates(Vector3(1.6, 0.06, -3.8))
	reach = NEAR
	for i in 3:
		lathe("flat", Vector3(3.6, 0.06, -4.4 + i * 0.75), [Vector2(0.29, 0), Vector2(0.29, 0.86), Vector2(0.05, 0.88)], [DUMPSTER_BLUE, CORAL, SUN][i], 12)
	solid(Vector3(3.6, 0.5, -3.65), Vector3(0.6, 0.9, 2.1))
	reach = 0.0


func _wind_pump(spot: Vector3) -> void:
	within(spot, 20.0, func() -> void:
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				rod("flat", Vector3(x * 1.3, 0, z * 1.3), Vector3(x * 0.25, 8.6, z * 0.25), 0.08, 0.06, FENCE.darkened(0.2), 5)
				solid(Vector3(x * 1.2, 1.0, z * 1.2), Vector3(0.25, 2.0, 0.25))
		for level: Array in [[1.8, 1.08], [4.2, 0.78], [6.4, 0.52]]:
			for side: float in [-1.0, 1.0]:
				box("flat", Vector3(0, level[0], side * level[1]), Vector3(level[1] * 2.0, 0.09, 0.06), FENCE.darkened(0.1))
				box("flat", Vector3(side * level[1], level[0], 0), Vector3(0.06, 0.09, level[1] * 2.0), FENCE.darkened(0.1))
		rod("flat", Vector3(0, 8.9, -0.5), Vector3(0, 8.9, 0.9), 0.16, 0.1, STEEL, 8)
		for i in 12:
			var turn := TAU * i / 12.0
			turned("flat", Vector3(cos(turn) * 1.15, 8.9 + sin(turn) * 1.15, 0.85), Vector3(1.15, 0.42, 0.04), Vector3(24, 0, rad_to_deg(turn)), CREAM if i % 3 else CORAL)
		box("flat", Vector3(0, 8.9, -1.0), Vector3(0.05, 0.12, 1.4), STEEL)
		box("flat", Vector3(0, 8.95, -1.9), Vector3(0.05, 1.0, 0.9), CORAL)
	)


func _trough(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		bevel("metal", Vector3(0, 0.36, 0), Vector3(2.6, 0.6, 0.9), Color("A9B4B8"), 0.05, true)
		box("flat", Vector3(0, 0.665, 0), Vector3(2.4, 0.02, 0.7), Color("3F93A8"))
	)


func _tractor(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		var paint := Color("3C9A4A")
		bevel("flat", Vector3(1.0, 1.15, 0), Vector3(1.9, 0.8, 0.86), paint, 0.1)
		box("flat", Vector3(1.97, 1.1, 0), Vector3(0.04, 0.6, 0.66), BLACK)
		box("flat", Vector3(0.6, 0.66, 0), Vector3(2.8, 0.3, 0.6), BLACK)
		bevel("flat", Vector3(-0.75, 0.95, 0), Vector3(1.4, 0.5, 1.0), paint.darkened(0.1), 0.06)
		bevel("flat", Vector3(-0.9, 1.4, 0), Vector3(0.5, 0.14, 0.56), BLACK, 0.03)
		bevel("flat", Vector3(-1.2, 1.7, 0), Vector3(0.14, 0.6, 0.56), BLACK, 0.03)
		rod("flat", Vector3(1.5, 1.5, 0.22), Vector3(1.5, 2.3, 0.22), 0.05, 0.05, BLACK, 6)
		rod("flat", Vector3(0.0, 1.4, 0), Vector3(-0.3, 1.85, 0), 0.03, 0.03, BLACK, 5)
		for side: float in [-1.0, 1.0]:
			rod("flat", Vector3(-0.75, 0.85, side * 0.62), Vector3(-0.75, 0.85, side * 1.08), 0.85, 0.85, BLACK, 16)
			rod("flat", Vector3(-0.75, 0.85, side * 1.06), Vector3(-0.75, 0.85, side * 1.1), 0.5, 0.46, SUN, 12)
			rod("flat", Vector3(1.55, 0.46, side * 0.5), Vector3(1.55, 0.46, side * 0.78), 0.46, 0.46, BLACK, 14)
			rod("flat", Vector3(1.55, 0.46, side * 0.77), Vector3(1.55, 0.46, side * 0.8), 0.26, 0.24, SUN, 10)
			turned("flat", Vector3(-0.75, 1.78, side * 0.84), Vector3(1.3, 0.08, 0.5), Vector3.ZERO, paint)
			for x: float in [-1.45, 0.05]:
				rod("flat", Vector3(x, 1.2, side * 0.52), Vector3(x, 2.62, side * 0.52), 0.045, 0.045, BLACK, 5)
			box("flat", Vector3(1.98, 1.32, side * 0.26), Vector3(0.04, 0.14, 0.18), CREAM)
		bevel("flat", Vector3(-0.7, 2.68, 0), Vector3(1.9, 0.12, 1.3), CREAM, 0.03)
		solid(Vector3(-0.75, 0.9, 0), Vector3(1.6, 1.8, 2.1))
		solid(Vector3(1.05, 0.8, 0), Vector3(2.0, 1.5, 1.4))
	)


func _pickup(spot: Vector3, yaw: float, tint: Color) -> void:
	within(spot, yaw, func() -> void:
		shell("metal", [
			[-2.6, 0.45, 0.84, 0.7, 0.9, 0.78, 0.88], [0.9, 0.45, 0.86, 0.7, 0.93, 0.98, 0.88],
			[1.0, 0.45, 0.86, 0.7, 0.93, 1.12, 0.84], [2.35, 0.45, 0.84, 0.7, 0.9, 1.04, 0.78], [2.55, 0.5, 0.76, 0.7, 0.82, 0.9, 0.72],
		], tint)
		for side: float in [-1.0, 1.0]:
			box("metal", Vector3(-1.62, 0.96, side * 0.84), Vector3(1.96, 0.4, 0.1), tint)
			for x: float in [1.65, -1.6]:
				rod("flat", Vector3(x, 0.44, side * 0.72), Vector3(x, 0.44, side * 0.94), 0.47, 0.47, BLACK, 14)
				_wheel(Vector3(x, 0.38, side * 0.88))
			box("flat", Vector3(2.5, 0.82, side * 0.56), Vector3(0.12, 0.2, 0.3), CREAM)
			box("flat", Vector3(-2.62, 0.84, side * 0.7), Vector3(0.06, 0.26, 0.16), CORAL)
		box("metal", Vector3(-2.56, 0.96, 0), Vector3(0.1, 0.4, 1.7), tint)
		box("flat", Vector3(-1.62, 0.79, 0), Vector3(1.9, 0.02, 1.6), BLACK)
		shell("glass", [[-0.62, 1.0, 0.82, 1.3, 0.78, 1.7, 0.7], [0.35, 1.0, 0.82, 1.3, 0.78, 1.7, 0.7], [1.08, 1.0, 0.8, 1.05, 0.79, 1.1, 0.78]], PANE)
		bevel("metal", Vector3(-0.14, 1.75, 0), Vector3(1.12, 0.12, 1.46), tint, 0.04)
		for side: float in [-1.0, 1.0]:
			rod("metal", Vector3(1.08, 1.05, side * 0.79), Vector3(0.36, 1.7, side * 0.71), 0.05, 0.05, tint, 5)
			for x: float in [-0.62, 0.3]:
				rod("metal", Vector3(x, 0.98, side * 0.83), Vector3(x, 1.72, side * 0.71), 0.06, 0.06, tint, 5)
		for end: float in [-2.68, 2.6]:
			bevel("metal", Vector3(end, 0.5, 0), Vector3(0.16, 0.24, 1.76), Color("B9BDBB"), 0.05)
		_bale(Vector3(-1.7, 1.12, 0), 90.0)
		solid(Vector3(0, 0.62, 0), Vector3(5.2, 1.0, 1.84))
		solid(Vector3(0.1, 1.4, 0), Vector3(1.6, 0.7, 1.5))
	)


## Sacks and boxes on a pallet: cover to crouch behind.
func _pallet(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		for z: float in [-0.5, 0.0, 0.5]:
			box("boards", Vector3(0, 0.07, z), Vector3(1.5, 0.14, 0.12), TIMBER.darkened(0.2))
		box("boards", Vector3(0, 0.16, 0), Vector3(1.5, 0.05, 1.2), TIMBER)
		bevel("flat", Vector3(-0.36, 0.5, 0), Vector3(0.7, 0.62, 1.1), TEAL, 0.05)
		bevel("flat", Vector3(0.38, 0.46, 0), Vector3(0.68, 0.54, 1.1), SUN, 0.05)
		bevel("flat", Vector3(-0.1, 1.04, 0.1), Vector3(0.9, 0.44, 0.8), ORANGE, 0.05)
		solid(Vector3(0, 0.42, 0), Vector3(1.5, 0.84, 1.2))
		solid(Vector3(-0.1, 1.04, 0.1), Vector3(0.9, 0.44, 0.8))
	)


# Houses

func _homestead(walls: Color, roof: Color, index: int) -> void:
	var hand := 1.0 if index % 2 else -1.0
	# A gravel drive beside the house and a path to the porch.
	patch(PackedVector2Array([Vector2(4.6 * -hand, -HIGHWAY - 0.2), Vector2(10.4 * -hand, -HIGHWAY - 0.2), Vector2(9.2 * -hand, -10), Vector2(9.2 * -hand, -25), Vector2(5.9 * -hand, -25), Vector2(5.9 * -hand, -10)]), 0.02, GRAVEL)
	patch(PackedVector2Array([Vector2(-0.8, -12.6), Vector2(0.8, -12.6), Vector2(0.8, -16.6), Vector2(-0.8, -16.6)]), 0.022, GRAVEL.lightened(0.12))
	patch(PackedVector2Array([Vector2(-0.8, -12.6), Vector2(0.8, -12.6), Vector2(6.0 * -hand, -11.0), Vector2(6.0 * -hand, -12.6)]), 0.021, GRAVEL.lightened(0.12))
	within(Vector3(0, 0, -YARD), 0.0, _cabin.bind(walls, roof, hand))
	_mailbox(Vector3(3.6 * -hand, 0, -7.6), [CORAL, TEAL, SUN][index % 3])
	for i in 2:
		_bin(Vector3(11.0 * -hand, 0, -12.6 - i * 0.85), [SIGN_GREEN, DUMPSTER_BLUE][i])
	match index % 4:
		0: _car(Vector3(7.5 * -hand, 0.02, -20.5), 92.0, [CORAL, TEAL][index % 8 / 4])
		1: _pickup(Vector3(7.5 * -hand, 0.02, -21.0), 88.0, Color("D7DBD6"))
		2: _crates(Vector3(7.4 * -hand, 0, -23.5))
		3: _pallet(Vector3(7.6 * -hand, 0, -22.5), 20.0)
	# A yard fence with ways round both ends.
	_rail_fence(Vector2(2.6 * hand, -11.2), Vector2(13.0 * hand, -11.2))
	_rail_fence(Vector2(13.0 * hand, -11.2), Vector2(13.0 * hand, -21.5))
	reach = NEAR
	for i in 3:
		box("flat", Vector3(8.8 * hand, 0.5, -26.0 - i * 0.2), Vector3(2.2, 0.9, 0.18), FENCE.darkened(0.1 * i))
	solid(Vector3(8.8 * hand, 0.5, -26.2), Vector3(2.2, 0.9, 0.6))
	reach = 0.0


func _cabin(walls: Color, roof: Color, hand: float) -> void:
	const TALL := 2.75
	var wide := HOUSE.x
	var deep := HOUSE.y
	var inner := Color("EADFC6")
	var boards := Color("B98A5A")
	box("flat", Vector3(0, 0.05, -deep * 0.5), Vector3(wide + 0.1, 0.1, deep + 0.1), boards, true)
	for i in 5:
		box("flat", Vector3(0, 0.103, -(i + 0.5) * deep / 5.0), Vector3(wide - 0.4, 0.004, 0.04), boards.darkened(0.25))
	# Doors stand open front and back, so there is always another way out.
	_pierced("boards", walls, wide, TALL, [[-3.4, 1.5, 1.0, 2.2], [0.0, 1.7, 0.0, 2.3], [3.4, 1.5, 1.0, 2.2]], inner)
	within(Vector3(0, 0, -deep), 180.0, _pierced.bind("boards", walls, wide, TALL, [[-3.4, 1.3, 1.1, 2.2], [1.6 * hand, 1.7, 0.0, 2.3]] if hand > 0.0 else [[-1.6, 1.7, 0.0, 2.3], [3.4, 1.3, 1.1, 2.2]], inner))
	for side: float in [-1.0, 1.0]:
		within(Vector3(side * wide * 0.5, 0, -deep * 0.5), side * 90.0, _pierced.bind("boards", walls, deep, TALL, [[0.0, 1.5, 1.0, 2.2]], inner))
		for z: float in [0.02, -deep - 0.02]:
			box("flat", Vector3(side * (wide * 0.5 - 0.06), TALL * 0.5, z), Vector3(0.24, TALL, 0.1), TRIM)
	var line := [[deep * 0.5, TALL], [0.0, TALL + 2.3]]
	within(Vector3(0, 0, -deep * 0.5), 90.0, func() -> void:
		_roof("boards", roof, line, wide + 1.1)
		within(Vector3(0, 0, wide * 0.5), 0.0, _gable.bind("boards", walls, line))
		within(Vector3(0, 0, -wide * 0.5), 180.0, _gable.bind("boards", walls, line))
	)
	box("flat", Vector3(0, TALL + 0.03, -deep * 0.5), Vector3(wide - 0.3, 0.06, deep - 0.3), inner.lightened(0.2))
	box("brick", Vector3(3.2 * hand, TALL + 1.8, -deep * 0.72), Vector3(0.9, 2.6, 0.8), Color("A9523D"))
	box("flat", Vector3(3.2 * hand, TALL + 3.14, -deep * 0.72), Vector3(1.06, 0.14, 0.96), CREAM)
	# The porch.
	box("flat", Vector3(0, 0.05, 1.2), Vector3(wide * 0.78, 0.1, 2.4), boards.lightened(0.08), true)
	for i in 4:
		var x := (i - 1.5) * wide * 0.25
		box("flat", Vector3(x, 1.3, 2.2), Vector3(0.16, 2.5, 0.16), TRIM, true)
		if i != 1:
			var to := x + (wide * 0.25 if i < 3 else 0.0)
			if to > x:
				for y: float in [0.45, 0.9]:
					box("flat", Vector3((x + to) * 0.5, y, 2.2), Vector3(to - x, 0.09, 0.09), TRIM)
				solid(Vector3((x + to) * 0.5, 0.5, 2.2), Vector3(to - x, 0.95, 0.12))
	turned("boards", Vector3(0, 2.72, 1.25), Vector3(wide * 0.84, 0.12, 3.0), Vector3(9, 0, 0), roof.lightened(0.06), true)
	# What is left inside: a front room, a bedroom and the wall between them.
	reach = NEAR
	within(Vector3(2.0 * hand, 0.1, -deep * 0.5), 90.0 * hand, _pierced.bind("flat", inner, deep - 0.44, TALL - 0.1, [[1.2 * hand, 1.7, 0.0, 2.2]], Color.TRANSPARENT, TRIM, 0.12))
	turned("boards", Vector3(-0.92, 1.2, -0.85), Vector3(0.06, 2.1, 1.3), Vector3(0, 14, 0), roof.lightened(0.15))
	within(Vector3(0, 0.1, 0), 0.0, func() -> void:
		box("flat", Vector3(4.2 * hand, 0.28, -6.7), Vector3(1.5, 0.3, 2.1), TIMBER.darkened(0.2))
		bevel("flat", Vector3(4.2 * hand, 0.5, -6.7), Vector3(1.4, 0.24, 2.0), TEAL, 0.05)
		box("flat", Vector3(4.2 * hand, 0.66, -7.4), Vector3(1.0, 0.12, 0.42), CREAM)
		solid(Vector3(4.2 * hand, 0.35, -6.7), Vector3(1.5, 0.7, 2.1))
		bevel("boards", Vector3(4.9 * hand, 0.95, -1.2), Vector3(0.6, 1.9, 1.3), TIMBER, 0.04, true)
		box("flat", Vector3(-1.9 * hand, 0.006, -3.7), Vector3(2.6, 0.012, 2.0), CORAL.darkened(0.15))
		bevel("flat", Vector3(-4.6 * hand, 0.35, -3.6), Vector3(0.9, 0.5, 2.0), ORANGE.darkened(0.12), 0.06)
		bevel("flat", Vector3(-4.95 * hand, 0.7, -3.6), Vector3(0.26, 0.7, 2.0), ORANGE.darkened(0.2), 0.06)
		solid(Vector3(-4.7 * hand, 0.45, -3.6), Vector3(0.9, 0.9, 2.0))
		box("boards", Vector3(-2.2 * hand, 0.74, -6.9), Vector3(1.5, 0.08, 0.95), TIMBER)
		solid(Vector3(-2.2 * hand, 0.4, -6.9), Vector3(1.4, 0.76, 0.85))
		for x: float in [-0.62, 0.62]:
			box("boards", Vector3(-2.2 * hand + x, 0.36, -6.9), Vector3(0.1, 0.72, 0.8), TIMBER.darkened(0.2))
		bevel("flat", Vector3(-4.75 * hand, 0.46, -7.3), Vector3(1.2, 0.92, 1.4), CREAM, 0.04, true)
		box("flat", Vector3(-4.75 * hand, 0.94, -7.3), Vector3(1.24, 0.05, 1.44), STEEL)
	)
	reach = 0.0


func _mailbox(spot: Vector3, tint: Color) -> void:
	within(spot, 0.0, func() -> void:
		box("flat", Vector3(0, 0.55, 0), Vector3(0.12, 1.1, 0.12), FENCE, true)
		box("flat", Vector3(0, 1.2, 0.06), Vector3(0.26, 0.2, 0.52), tint)
		rod("flat", Vector3(0, 1.3, -0.2), Vector3(0, 1.3, 0.32), 0.13, 0.13, tint, 10)
		box("flat", Vector3(0.15, 1.38, 0.1), Vector3(0.02, 0.26, 0.05), CORAL)
	)


func _bin(spot: Vector3, tint: Color) -> void:
	taper("flat", spot + Vector3(0, 0.06, 0), Vector2(0.5, 0.52), Vector2(0.62, 0.68), 0.94, tint)
	bevel("flat", spot + Vector3(0, 1.04, 0), Vector3(0.68, 0.1, 0.76), tint.darkened(0.2), 0.03)
	solid(spot + Vector3(0, 0.55, 0), Vector3(0.62, 1.1, 0.68))


# Crossroads

func _crossroads() -> void:
	within(Vector3(CROSSROADS.x, 0, CROSSROADS.y), 0.0, func() -> void:
		# A lookout post on each far corner. Nothing here is taller than a person except
		# the signs, so every road can be seen from the middle.
		_sandbags(Vector3(11.5, 0, -10.6), 0.0, 4.4)
		_sandbags(Vector3(14.1, 0, -12.4), 90.0, 3.2)
		_crates(Vector3(12.2, 0, -14.2))
		_sandbags(Vector3(-11.8, 0, 14.4), 0.0, 3.8)
		_barrier(Vector3(-9.2, 0, 17.4), 8.0)
		_barrier(Vector3(9.4, 0, 19.4), -6.0)
		_barrier(Vector3(9.6, 0, 22.6), 4.0)
		_pallet(Vector3(12.6, 0, 20.8), 32.0)
		_car(Vector3(-9.4, 0, -21.5), 84.0, SUN)
		for side: float in [-1.0, 1.0]:
			# Traffic from the camp and from town gives way.
			within(Vector3(side * 9.6, 0, -side * 9.0), side * 90.0, _stop_sign)
			within(Vector3(side * 8.0, 0, side * 27.0), 0.0 if side > 0.0 else 180.0, _way_sign.bind(["GAS   120 m", "SOUTH FARMS"] if side < 0.0 else ["BARN   140 m", "NORTH FARMS"]))
		within(Vector3(23.6, 0, -8.4), 90.0, _way_sign.bind(["SURVIVOR CAMP", "GAS   BARN"]))
		within(Vector3(-15.4, 0, 9.6), -90.0, _way_sign.bind(["MAIN STREET", "TOWN CENTER"]))
	)
	_water_tower(Vector3(-22, 0, 48))
	within(Vector3(158, 0, 9.2), 90.0, _welcome)
	within(Vector3(-41.2, 0, -196), 0.0, _welcome)
	within(Vector3(-58.8, 0, 214), 180.0, _welcome)


func _stop_sign() -> void:
	rod("flat", Vector3.ZERO, Vector3(0, 2.7, 0), 0.05, 0.05, RAIL, 6)
	solid(Vector3(0, 1.2, 0), Vector3(0.12, 2.4, 0.12))
	for part: Array in [[0.46, RAIL, 0.0], [0.41, Color("D3222E"), 0.02]]:
		within(Vector3(0, 2.5, 0.05 + part[2]), 0.0, func() -> void:
			var before := at
			at = at * Transform3D(Basis(Vector3.BACK, PI / 8.0), Vector3.ZERO)
			rod("flat", Vector3(0, 0, -0.02), Vector3(0, 0, 0.01), part[0], part[0], part[1], 8)
			at = before
		)
	words("STOP", Vector3(0, 2.5, 0.09), 0.3, CREAM)


## A green sign with a line for each place.
func _way_sign(lines: Array) -> void:
	var tall := 0.62 * lines.size() + 0.3
	for x: float in [-1.5, 1.5]:
		rod("flat", Vector3(x, 0, -0.06), Vector3(x, 2.0 + tall, -0.06), 0.07, 0.07, RAIL, 6)
		solid(Vector3(x, 1.2, -0.06), Vector3(0.16, 2.4, 0.16))
	box("flat", Vector3(0, 2.0 + tall * 0.5, 0), Vector3(4.5, tall, 0.06), CREAM)
	box("flat", Vector3(0, 2.0 + tall * 0.5, -0.02), Vector3(4.44, tall - 0.06, 0.06), RAIL.darkened(0.3))
	box("flat", Vector3(0, 2.0 + tall * 0.5, 0.01), Vector3(4.36, tall - 0.14, 0.06), SIGN_GREEN)
	for i in lines.size():
		words(lines[i], Vector3(0, 2.0 + tall - 0.46 - i * 0.62, 0.05), 0.46, CREAM)


func _welcome() -> void:
	for x: float in [-2.3, 2.3]:
		bevel("boards", Vector3(x, 1.4, 0), Vector3(0.28, 2.8, 0.28), FENCE.darkened(0.2), 0.04, true)
	box("flat", Vector3(0, 1.8, 0), Vector3(5.0, 1.5, 0.14), CREAM)
	box("flat", Vector3(0, 1.8, 0.02), Vector3(4.8, 1.3, 0.14), TEAL.darkened(0.15))
	words("WELCOME TO", Vector3(0, 2.14, 0.1), 0.34, CREAM)
	words("XENIA COUNTY", Vector3(0, 1.62, 0.1), 0.6, SUN)


func _water_tower(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				rod("flat", Vector3(x * 3.2, 0, z * 3.2), Vector3(x * 2.2, 11.5, z * 2.2), 0.2, 0.17, RAIL, 8)
				bevel("concrete", Vector3(x * 3.2, 0.2, z * 3.2), Vector3(0.9, 0.4, 0.9), CEMENT, 0.05)
				solid(Vector3(x * 3.1, 1.5, z * 3.1), Vector3(0.6, 3.0, 0.6))
		for level: Array in [[3.8, 2.87], [7.6, 2.54]]:
			for side: float in [-1.0, 1.0]:
				rod("flat", Vector3(-level[1], level[0], side * level[1]), Vector3(level[1], level[0], side * level[1]), 0.07, 0.07, RAIL, 5)
				rod("flat", Vector3(side * level[1], level[0], -level[1]), Vector3(side * level[1], level[0], level[1]), 0.07, 0.07, RAIL, 5)
		rod("flat", Vector3(0, 0, 0), Vector3(0, 11.6, 0), 0.3, 0.3, RAIL, 10)
		solid(Vector3(0, 1.5, 0), Vector3(0.6, 3.0, 0.6))
		lathe("flat", Vector3(0, 11.2, 0), [Vector2(0.4, 0), Vector2(2.6, 0.5), Vector2(3.7, 1.5)], TEAL.darkened(0.12), 20)
		lathe("flat", Vector3(0, 12.7, 0), [Vector2(3.7, 0), Vector2(3.7, 3.2)], CREAM, 20)
		lathe("flat", Vector3(0, 13.3, 0), [Vector2(3.74, 0), Vector2(3.74, 0.5)], ORANGE, 20)
		lathe("flat", Vector3(0, 15.9, 0), [Vector2(3.95, 0), Vector2(2.4, 1.1), Vector2(0.05, 1.7)], TEAL, 20)
		lathe("flat", Vector3(0, 12.6, 0), [Vector2(4.1, 0), Vector2(4.1, 0.12)], RAIL, 20)
		for i in 4:
			words("XENIA", Vector3(0, 14.75, 3.74).rotated(Vector3.UP, i * PI * 0.5), 1.1, TEAL.darkened(0.2), i * 90.0)
	)


# Along the roads

func _roadside() -> void:
	for road in roads:
		for piece in road.pieces:
			if piece.has("middle"):
				_guard_rail(road, piece)
			elif road != main_street:
				for side: float in [-1.0, 1.0]:
					_roadside_fences(road, piece["start"], piece["start"] + piece["length"], side)
	_power_line(north_south, 1.0, 12.0, north_south.length - 12.0)
	_power_line(loop_road, -1.0, 4.0, loop_road.length + 4.0)
	_power_line(main_street, -1.0, 206.0, main_street.length - 14.0)
	_road_signs()
	_highway_wrecks()


## A rail on posts round the outside of a bend.
func _guard_rail(road: Road, piece: Dictionary) -> void:
	var side := -signf(piece["turn"])
	var from: float = piece["start"] - 12.0
	var steps := ceili((piece["length"] + 24.0) / 4.0)
	var each: float = (piece["length"] + 24.0) / steps
	var over := road.half + 2.1
	for i in steps:
		var a := road.at(from + i * each)
		var b := road.at(from + (i + 1) * each)
		var p := a.origin + a.y * side * over
		var q := b.origin + b.y * side * over
		var inward := -(a.y + b.y).normalized() * side
		within(Vector3((p.x + q.x) * 0.5, 0, (p.y + q.y) * 0.5), rad_to_deg(atan2(inward.x, inward.y)), func() -> void:
			var long := p.distance_to(q) + 0.06
			box("flat", Vector3(0, 0.62, 0), Vector3(long, 0.34, 0.05), RAIL.darkened(0.22))
			for y: float in [0.53, 0.71]:
				hull("flat", ring(Vector3(0, y - 0.07, 0.02), long, 0.06), ring(Vector3(0, y, 0.05), long, 0.08), RAIL)
				hull("flat", ring(Vector3(0, y, 0.05), long, 0.08), ring(Vector3(0, y + 0.07, 0.02), long, 0.06), RAIL.lightened(0.15))
			box("flat", Vector3(-long * 0.5, 0.4, -0.12), Vector3(0.12, 0.84, 0.16), FENCE.darkened(0.2))
			if i in [0, steps - 1]:
				bevel("flat", Vector3(long * (0.5 if i else -0.5), 0.6, 0.04), Vector3(0.3, 0.5, 0.24), SUN, 0.04)
			solid(Vector3(0, 0.4, -0.02), Vector3(long, 0.8, 0.2))
		)
	# Arrows pointing round the bend.
	var s: float = piece["start"] + 8.0
	while s < piece["start"] + piece["length"]:
		beside(road, s, side, func() -> void:
			within(Vector3(0, 0, -over - 1.0), 0.0, func() -> void:
				rod("flat", Vector3.ZERO, Vector3(0, 1.9, 0), 0.05, 0.05, RAIL, 6)
				solid(Vector3(0, 0.9, 0), Vector3(0.12, 1.8, 0.12))
				for face: float in [-90.0, 90.0]:
					within(Vector3(0, 1.75, 0), face, func() -> void:
						box("flat", Vector3(0, 0, 0.06), Vector3(0.72, 0.9, 0.03), SUN)
						# The road is on the left from one side, on the right from the other.
						for half: float in [-1.0, 1.0]:
							turned("flat", Vector3(0, half * 0.16, 0.08), Vector3(0.5, 0.15, 0.02), Vector3(0, 0, half * signf(face) * 45.0), BLACK)
					)
			)
		)
		s += 16.0


func _roadside_fences(road: Road, from: float, to: float, side: float) -> void:
	var s := from + 14.0
	while s + 26.0 < to - 8.0:
		var out := road.at(s + 13.0)
		var there := out.origin + out.y * side * 9.6
		var length := 26.0
		if not _open_at(road, side, s - 1.0, s + length + 1.0) and _rough.get_noise_2dv(there * 2.2) > -0.06:
			beside(road, s + length * 0.5, side, _rail_fence.bind(Vector2(-length * 0.5, -road.half - 4.0), Vector2(length * 0.5, -road.half - 4.0)))
		s += length + 5.2


## Two rails on wooden posts, between two spots of the current frame. Rails stop people
## and cars, but shots pass between them.
func _rail_fence(from: Vector2, to: Vector2) -> void:
	var way := to - from
	var count := maxi(1, roundi(way.length() / 2.6))
	var each := way.length() / count
	within(Vector3(from.x, 0, from.y), rad_to_deg(atan2(-way.y, way.x)), func() -> void:
		for i in count + 1:
			bevel("flat", Vector3(i * each, 0.66, 0), Vector3(0.18, 1.34, 0.18), FENCE.darkened(0.22), 0.03)
			if i == count:
				break
			for y: float in [0.55, 1.05]:
				var sag := _dress.randf_range(-1.2, 1.2)
				turned("flat", Vector3((i + 0.5) * each, y, 0.02), Vector3(each + 0.12, 0.15, 0.08), Vector3(0, 0, sag), FENCE.lightened(0.05).darkened(_dress.randf() * 0.14))
		for y: float in [0.55, 1.05]:
			solid(Vector3(way.length() * 0.5, y, 0), Vector3(way.length() + 0.1, 0.17, 0.12))
	)


func _board_fence(middle: Vector3, wide: float) -> void:
	within(middle, 0.0, func() -> void:
		var count := roundi(wide / 0.5)
		for i in count:
			box("flat", Vector3((i + 0.5) * wide / count - wide * 0.5, 1.0 + 0.04 * (i % 3), 0), Vector3(wide / count - 0.04, 2.0, 0.05), FENCE.darkened(0.05 * (i % 4)))
		for y: float in [0.4, 1.6]:
			box("flat", Vector3(0, y, -0.06), Vector3(wide, 0.14, 0.08), FENCE.darkened(0.25))
		solid(Vector3(0, 1.0, 0), Vector3(wide, 2.0, 0.14))
	)


## Poles with cross-arms, and three wires hanging between them.
func _power_line(road: Road, side: float, from: float, to: float) -> void:
	var count := roundi((to - from) / 38.0)
	var each := (to - from) / count
	var last: Array[Vector3] = []
	for i in count + 1:
		var s := from + i * each
		# Step aside for a driveway or a crossing.
		for nudge: float in [0.0, 5.0, -5.0, 9.0, -9.0, 13.0, -13.0]:
			if not _open_at(road, side, s + nudge - 0.6, s + nudge + 0.6) or road == main_street:
				s += nudge
				break
		var frame := road.at(s)
		var spot := frame.origin + frame.y * side * (road.half + 5.4)
		var tops: Array[Vector3] = []
		if not (road.closed and i == count):
			within(Vector3(spot.x, 0, spot.y), rad_to_deg(-frame.x.angle()), func() -> void:
				rod("flat", Vector3.ZERO, Vector3(0, 9.4, 0), 0.17, 0.12, FENCE.darkened(0.35), 8)
				box("flat", Vector3(0, 8.6, 0), Vector3(0.14, 0.18, 2.6), FENCE.darkened(0.3))
				box("flat", Vector3(0, 7.7, 0), Vector3(0.12, 0.14, 1.5), FENCE.darkened(0.3))
				for z: float in [-1.15, 0.0, 1.15]:
					rod("flat", Vector3(0, 8.66, z), Vector3(0, 8.9 if z else 9.55, z), 0.05, 0.04, TEAL, 6)
				if i % 4 == 1:
					rod("flat", Vector3(0.36, 6.6, 0), Vector3(0.36, 7.5, 0), 0.24, 0.24, RAIL.darkened(0.15), 10)
				box("flat", Vector3(0, 1.7, 0), Vector3(0.37, 0.24, 0.37), SUN)
				solid(Vector3(0, 2.0, 0), Vector3(0.32, 4.0, 0.32))
			)
		for z: float in [-1.15, 0.0, 1.15]:
			var across := frame.y * z
			tops.append(Vector3(spot.x + across.x, 8.92 if z else 9.55, spot.y + across.y))
		shade = false
		for wire in last.size():
			var before := last[wire]
			for step in 8:
				var t := (step + 1) / 8.0
				var next := last[wire].lerp(tops[wire], t) - Vector3(0, 4.4 * t * (1.0 - t), 0)
				rod("flat", before, next, 0.022, 0.022, BLACK, 3, false)
				before = next
		shade = true
		last = tops


## A yellow diamond facing traffic in the nearest lane.
func _warning(kind: String) -> void:
	rod("flat", Vector3.ZERO, Vector3(0, 2.4, 0), 0.055, 0.055, RAIL, 6)
	solid(Vector3(0, 1.2, 0), Vector3(0.12, 2.4, 0.12))
	within(Vector3(0, 2.45, 0), 90.0, func() -> void:
		for part: Array in [[1.06, 0.05, BLACK], [0.98, 0.062, SUN]]:
			turned("flat", Vector3(0, 0, part[1]), Vector3(part[0], part[0], 0.03), Vector3(0, 0, 45), part[2])
		var mark := func(x: float, y: float, wide: float, tall: float, lean := 0.0) -> void:
			turned("flat", Vector3(x, y, 0.082), Vector3(wide, tall, 0.02), Vector3(0, 0, lean), BLACK)
		match kind:
			"left", "right":
				var hand := 1.0 if kind == "right" else -1.0
				mark.call(-0.12 * hand, -0.18, 0.11, 0.42)
				mark.call(0.0, 0.1, 0.11, 0.34, -45.0 * hand)
				mark.call(0.2 * hand, 0.24, 0.32, 0.11, 0.0)
				mark.call(0.22 * hand, 0.18, 0.11, 0.24, 0.0)
			"cross":
				mark.call(0.0, 0.0, 0.12, 0.8)
				mark.call(0.0, 0.0, 0.8, 0.12)
			"end":
				mark.call(0.0, -0.14, 0.12, 0.5)
				mark.call(0.0, 0.14, 0.74, 0.12)
			"side":
				mark.call(0.0, 0.0, 0.12, 0.8)
				mark.call(0.2, 0.0, 0.36, 0.12)
	)


func _speed_sign(limit: String) -> void:
	rod("flat", Vector3.ZERO, Vector3(0, 2.3, 0), 0.05, 0.05, RAIL, 6)
	solid(Vector3(0, 1.2, 0), Vector3(0.12, 2.4, 0.12))
	within(Vector3(0, 2.3, 0), 90.0, func() -> void:
		box("flat", Vector3(0, 0, 0.05), Vector3(0.8, 1.05, 0.03), BLACK)
		box("flat", Vector3(0, 0, 0.058), Vector3(0.74, 0.99, 0.03), CREAM)
		words("SPEED", Vector3(0, 0.3, 0.08), 0.2, BLACK)
		words(limit, Vector3(0, -0.14, 0.08), 0.56, BLACK)
	)


func _road_signs() -> void:
	var post := func(road: Road, s: float, side: float, work: Callable) -> void:
		beside(road, s, side, func() -> void: within(Vector3(0, 0, -road.half - 2.4), 0.0, work))
	for piece in loop_road.pieces:
		if piece.has("middle"):
			post.call(loop_road, piece["start"] - 34.0, 1.0, _warning.bind("right"))
			post.call(loop_road, piece["start"] + piece["length"] + 34.0, -1.0, _warning.bind("left"))
	var middle := north_south.along(CROSSROADS)
	for side: float in [-1.0, 1.0]:
		post.call(north_south, middle - side * 52.0, side, _warning.bind("cross"))
		post.call(north_south, (north_south.length * 0.5) + side * (north_south.length * 0.5 - 46.0), side, _warning.bind("end"))
		post.call(north_south, middle + side * 40.0, side, _speed_sign.bind("55"))
	post.call(main_street, main_street.length - 46.0, 1.0, _warning.bind("end"))
	post.call(main_street, main_street.along(Vector2(142, 0)), 1.0, _speed_sign.bind("55"))
	post.call(main_street, main_street.along(Vector2(150, 0)), -1.0, _speed_sign.bind("25"))
	post.call(mill_lane, mill_lane.length - 40.0, 1.0, _warning.bind("end"))
	for road in [north_south, main_street]:
		for end: float in [0.0, road.length]:
			var s := loop_road.along(road.at(end).origin)
			if loop_road.at(s).origin.distance_to(road.at(end).origin) < 2.0:
				post.call(loop_road, s - 48.0, 1.0, _warning.bind("side"))


## Left where they stopped. Each leaves a lane open.
func _highway_wrecks() -> void:
	var tints := [CORAL, Color("D8DDDC"), TEAL, SUN, Color("5B79A8"), Color("8FB98A")]
	var spots := [
		[north_south, Vector2(-50, -96), 1.0, 1.9, 172.0], [north_south, Vector2(-50, -205), -1.0, 2.2, -14.0],
		[north_south, Vector2(-50, 62), -1.0, 5.6, 9.0], [north_south, Vector2(-50, 196), 1.0, 2.0, 201.0],
		[loop_road, Vector2(-120, -249), 1.0, 2.1, 186.0], [loop_road, Vector2(110, -254), -1.0, 5.8, 12.0],
		[loop_road, Vector2(265, -20), 1.0, 1.8, 158.0], [loop_road, Vector2(230, 168), -1.0, 2.0, -8.0],
		[loop_road, Vector2(-90, 256), 1.0, 5.6, 170.0], [loop_road, Vector2(-265, 116), -1.0, 2.0, 22.0],
		[loop_road, Vector2(-285, -60), 1.0, 2.2, 187.0], [main_street, Vector2(150, 0), 1.0, 2.2, 171.0],
		[mill_lane, Vector2(57, 88), -1.0, 5.0, 6.0],
	]
	for i in spots.size():
		var spot: Array = spots[i]
		beside(spot[0], spot[0].along(spot[1]), spot[2], _car.bind(Vector3(0, DECK, -spot[3]), spot[4], tints[i % tints.size()], i % 5 == 3))
	for spot: Array in [[Vector2(-50, -112), -1.0], [Vector2(265, 20), 1.0], [Vector2(-250, 135), 1.0], [Vector2(40, -281), -1.0], [Vector2(60, 269), -1.0]]:
		var road: Road = north_south if spot[0].x == -50.0 else loop_road
		beside(road, road.along(spot[0]), spot[1], func() -> void:
			_barrier(Vector3(-1.6, DECK, -3.4), 78.0)
			_barrier(Vector3(1.5, DECK, -2.4), 66.0)
			_crates(Vector3(3.4, 0, -7.8))
		)
	beside(loop_road, loop_road.along(Vector2(-285, 60)), 1.0, _bus.bind(Vector3(0, DECK, -3.2), 6.0))
