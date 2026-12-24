extends "res://scripts/regions/desert_airfield/desert_props.gd"
## The Desert Rose: a Route 66 motor court with a diner, a filling station and a dry pool.
## Its fronts face south, because that is where the light comes from.

const PINK := Color("C98A74")
const ADOBE := Color("D6BE9C")
const DOOR := Color("4F8C88")
const FASCIA := Color("E0D5BE")
const ROOFING := Color("8D7A68")
const ROOM := 4.4
const DEEP := 7.0
const STOREY := 3.05
const WALK := 2.0  # How far the roof and the upper walkway reach out over the doors.

const LONG_WING := Vector3(68.5, 0.03, -133)
const LONG_ROOMS := 13
const SHORT_WING := Vector3(128, 0.03, -134)
const SHORT_ROOMS := 8
const OFFICE := Vector3(124.6, 0.03, -98.4)
const DINER := Vector3(44, 0.03, -112)
const PUMPS := Vector3(84, 0.03, -88)
const SIGN := Vector3(63, 0.03, -76)


func build_motel() -> void:
	within(LONG_WING, 0.0, func() -> void: _wing(LONG_ROOMS, 2, [2, 6, 17], 101))
	within(SHORT_WING, -90.0, func() -> void: _wing(SHORT_ROOMS, 1, [3], 114))
	within(OFFICE, -90.0, _office)
	within(DINER, 0.0, _diner)
	within(PUMPS, 0.0, _station)
	within(SIGN, -28.0, _big_sign)
	_pool()
	_lot_things()


# Rooms

func _wing(count: int, storeys: int, open_rooms: Array, first_number: int) -> void:
	var long := count * ROOM
	for storey in storeys:
		var y := storey * STOREY
		for i in count:
			var index := storey * count + i
			within(Vector3(i * ROOM, y, 0), 0.0, func() -> void:
				_room(index, index in open_rooms, str(first_number + i + storey * 100)))
		# The slab over each storey reaches out as a walkway or as the eaves.
		var last := storey == storeys - 1
		var out := WALK + (0.35 if last else 0.0)
		var from := -0.35 if last else 0.0
		box("concrete", Vector3((from + long - from) * 0.5, y + STOREY - 0.075, (out - DEEP) * 0.5), Vector3(long - from * 2.0, 0.15, DEEP + out), CONCRETE.lightened(0.05), true)
		if last:
			var middle := Vector3(long * 0.5, y + STOREY + 0.14, (out - DEEP - 0.3) * 0.5)
			box("sheet", middle, Vector3(long + 0.9, 0.28, DEEP + out + 0.4), FASCIA)
			box("flat", middle + Vector3(0, -0.02, 0), Vector3(long + 0.93, 0.09, DEEP + out + 0.43), PINK.darkened(0.1))
			box("concrete", middle + Vector3(0, 0.145, 0), Vector3(long + 0.6, 0.02, DEEP + out + 0.1), ROOFING)
			solid(middle, Vector3(long + 0.9, 0.28, DEEP + out + 0.4))
			for i in range(1, count, 3):
				bevel("metal", Vector3(i * ROOM, y + STOREY + 0.66, -4.2), Vector3(1.3, 0.72, 0.9), STEEL, 0.05, true)
	for x: float in [0.0, long]:
		var hand := -1.0 if x == 0.0 else 1.0
		var high := storeys * STOREY - 0.15
		box("brick", Vector3(x + hand * 0.06, high * 0.5, -DEEP * 0.5 + 0.05), Vector3(0.14, high, DEEP + 0.1), Color("B0775C"))
	box("plaster", Vector3(long * 0.5, storeys * STOREY * 0.5, -DEEP - 0.05), Vector3(long, storeys * STOREY, 0.1), ADOBE.darkened(0.08))
	# Slim steel posts, splayed at the top the way they liked them.
	for i in count + 1:
		var x := clampf(i * ROOM, 0.08, long - 0.08)
		var top := storeys * STOREY - 0.15
		box("metal", Vector3(x, top * 0.5, WALK - 0.09), Vector3(0.09, top, 0.09), FASCIA.darkened(0.06))
		solid(Vector3(x, top * 0.5, WALK - 0.09), Vector3(0.1, top, 0.1))
		for hand: float in [-1.0, 1.0]:
			if (i == 0 and hand < 0.0) or (i == count and hand > 0.0):
				continue
			rod("metal", Vector3(x, top - 0.75, WALK - 0.09), Vector3(x + hand * 0.6, top - 0.02, WALK - 0.09), 0.03, 0.03, FASCIA.darkened(0.06), 5)
	if storeys < 2:
		return
	# The upper walkway: a panelled balustrade, open where the stairs arrive.
	close_up(func() -> void:
		for i in count:
			var x0 := i * ROOM + 0.05
			railing([Vector3(x0, STOREY + 1.02, WALK - 0.09), Vector3(x0 + ROOM - 0.1, STOREY + 1.02, WALK - 0.09)], FASCIA.darkened(0.1), 0.98)
			if i % 2 == 1:
				box("flat", Vector3(x0 + ROOM * 0.5, STOREY + 0.52, WALK - 0.09), Vector3(ROOM * 0.62, 0.66, 0.03), DOOR.lightened(0.12) if i % 4 == 1 else PINK)
		railing([Vector3(long - 0.05, STOREY + 1.02, WALK - 0.1), Vector3(long - 0.05, STOREY + 1.02, 0.1)], FASCIA.darkened(0.1), 0.98))
	within(Vector3(-5.1, 0, WALK * 0.5 + 0.02), -90.0, func() -> void:
		steps(Vector3.ZERO, STOREY, 5.1, 1.5, "metal", STEEL.lightened(0.05))
		for x: float in [-0.76, 0.76]:
			railing([Vector3(x, 1.0, 0), Vector3(x, STOREY + 1.0, -5.1)], FASCIA.darkened(0.1), 0.95)
			turned("metal", Vector3(x, STOREY * 0.5 - 0.05, -2.55), Vector3(0.05, 0.24, 5.9), Vector3(rad_to_deg(atan2(STOREY, 5.1)), 0, 0), STEEL.darkened(0.15)))


## One room, with its front on z = 0.
func _room(index: int, opened: bool, number: String) -> void:
	var paint := ADOBE if index % 2 == 0 else ADOBE.lerp(PINK, 0.35)
	var shut := "board" if index % 7 == 4 else "glass"
	var holes := [[0.5, 1.45, 0.0, 2.12, "" if opened else "door", DOOR.darkened(0.05 * (index % 3))], [2.0, 3.9, 0.92, 2.2, shut, FASCIA]]
	if opened:
		wall(Vector3.ZERO, Vector3(ROOM, 0, 0), STOREY - 0.15, paint, holes, "plaster", 0.2, Color("CDBB95"))
		_furnish(index)
	else:
		# Nobody can get in, so one block stands for the whole room.
		var before := _bodies_off
		_bodies_off = true
		wall(Vector3.ZERO, Vector3(ROOM, 0, 0), STOREY - 0.15, paint, holes)
		_bodies_off = before
		solid(Vector3(ROOM * 0.5, STOREY * 0.5 - 0.075, -DEEP * 0.5 + 0.05), Vector3(ROOM, STOREY - 0.15, DEEP + 0.1))
		# Closed curtains just behind the glass.
		if shut == "glass":
			var cloth := [Color("B9A27C"), Color("A9735C"), Color("8FA39A")][index % 3] as Color
			for i in 10:
				var x := 2.05 + i * 0.18
				quad("canvas", Vector3(x, 0.95, -0.12 - 0.05 * (i % 2)), Vector3(x + 0.18, 0.95, -0.12 - 0.05 * ((i + 1) % 2)), Vector3(x + 0.18, 2.2, -0.12 - 0.05 * ((i + 1) % 2)), Vector3(x, 2.2, -0.12 - 0.05 * (i % 2)), cloth)
	box("brick", Vector3(2.95, 0.42, 0.13), Vector3(2.3, 0.84, 0.08), Color("B0775C"))
	close_up(func() -> void:
		words(number, Vector3(0.24, 1.72, 0.115), 0.17, GLOOM, 0.0, 45.0)
		box("metal", Vector3(1.72, 2.1, 0.17), Vector3(0.13, 0.2, 0.14), GLOOM)
		if index % 3 != 1:
			# A window cooler on its bracket.
			bevel("metal", Vector3(2.95, 0.62, 0.32), Vector3(0.7, 0.42, 0.42), STEEL.lightened(0.12), 0.03)
			for k in 4:
				box("flat", Vector3(2.95, 0.5 + k * 0.08, 0.535), Vector3(0.58, 0.02, 0.01), GLOOM)
		if index % 4 == 1 and index < 13:
			_metal_chair(Vector3(1.75, 0, 0.75), 12.0, [RED, DOOR, YELLOW][index % 3]))


## Set while drawing walls whose solids are already covered by a bigger block.
var _bodies_off := false


func add_solid(block: Shape3D, place: Transform3D) -> void:
	if not _bodies_off:
		super(block, place)


func _metal_chair(spot: Vector3, yaw: float, tint: Color) -> void:
	within(spot, yaw, func() -> void:
		bevel("metal", Vector3(0, 0.42, 0), Vector3(0.52, 0.05, 0.5), tint, 0.015)
		turned("metal", Vector3(0, 0.72, -0.27), Vector3(0.52, 0.52, 0.03), Vector3(-14, 0, 0), tint)
		for x: float in [-0.27, 0.27]:
			wire("metal", [Vector3(x, 0.03, -0.3), Vector3(x, 0.03, 0.28), Vector3(x, 0.62, 0.24), Vector3(x, 0.62, -0.26)], 0.018, WHITE.darkened(0.12)))


func _furnish(index: int) -> void:
	var wallpaper := [Color("C3AD84"), Color("A9B39C"), Color("C79C86")][index % 3] as Color
	for x: float in [0.0, ROOM]:
		var hand := 1.0 if x == 0.0 else -1.0
		box("plaster", Vector3(x + hand * 0.06, STOREY * 0.5 - 0.08, -DEEP * 0.5), Vector3(0.12, STOREY - 0.16, DEEP - 0.2), wallpaper, true)
	box("plaster", Vector3(ROOM * 0.5, STOREY * 0.5 - 0.08, -DEEP + 0.06), Vector3(ROOM - 0.2, STOREY - 0.16, 0.12), wallpaper, true)
	box("canvas", Vector3(ROOM * 0.5, 0.012, -DEEP * 0.5), Vector3(ROOM - 0.24, 0.024, DEEP - 0.24), Color("8C5B45"), true)
	# The bed, a side table with a lamp, a dresser with a television, and a door to the bath.
	bevel("boards", Vector3(3.05, 0.2, -4.4), Vector3(2.0, 0.28, 1.5), TIMBER.darkened(0.2), 0.03)
	bevel("canvas", Vector3(3.05, 0.47, -4.4), Vector3(1.96, 0.26, 1.46), Color("A4543F"), 0.07)
	bevel("canvas", Vector3(3.8, 0.66, -4.4), Vector3(0.42, 0.16, 1.2), CREAM, 0.06)
	box("boards", Vector3(4.24, 0.7, -4.4), Vector3(0.07, 1.0, 1.7), TIMBER.darkened(0.25))
	solid(Vector3(3.05, 0.3, -4.4), Vector3(2.0, 0.6, 1.5))
	bevel("boards", Vector3(4.0, 0.28, -3.25), Vector3(0.45, 0.56, 0.45), TIMBER, 0.02, true)
	lathe("flat", Vector3(4.0, 0.56, -3.25), [Vector2(0.09, 0), Vector2(0.11, 0.12), Vector2(0.03, 0.26), Vector2(0.03, 0.3)], DOOR, 10)
	lathe("canvas", Vector3(4.0, 0.84, -3.25), [Vector2(0.2, 0), Vector2(0.12, 0.26), Vector2(0.0, 0.26)], CREAM, 12)
	bevel("boards", Vector3(0.45, 0.4, -4.3), Vector3(0.5, 0.8, 1.5), TIMBER.darkened(0.1), 0.02, true)
	bevel("boards", Vector3(0.45, 1.03, -4.3), Vector3(0.42, 0.44, 0.6), TIMBER.darkened(0.35), 0.04)
	box("glass", Vector3(0.665, 1.05, -4.36), Vector3(0.02, 0.32, 0.4), Color("4A5A55"))
	box("boards", Vector3(1.4, 1.05, -DEEP + 0.14), Vector3(0.85, 2.06, 0.05), DOOR)
	box("boards", Vector3(3.0, 1.6, -DEEP + 0.135), Vector3(0.9, 0.62, 0.03), TIMBER.darkened(0.3))
	box("flat", Vector3(3.0, 1.6, -DEEP + 0.155), Vector3(0.78, 0.5, 0.01), Color("C77B4C"))
	box("flat", Vector3(3.0, 1.46, -DEEP + 0.165), Vector3(0.78, 0.22, 0.01), Color("8E4630"))
	# Its door hangs open, folded back against the wall inside.
	turned("boards", Vector3(0.44, 1.05, -0.56), Vector3(0.05, 2.08, 0.92), Vector3(0, -8, 0), DOOR)


# The office

const OFFICE_WIDE := 12.0
const OFFICE_DEEP := 10.6

func _office() -> void:
	const HIGH := 3.3
	var w := OFFICE_WIDE
	var d := OFFICE_DEEP
	box("concrete", Vector3(w * 0.5, 0.02, -d * 0.5), Vector3(w, 0.05, d), Color("B98C6A"), true)
	# Plate glass on the two sides that guests see, brick on the rest.
	wall(Vector3.ZERO, Vector3(w, 0, 0), HIGH, Color("B0775C"), [[0.6, 4.6, 0.45, 2.7, "glass", FASCIA], [5.1, 6.7, 0.0, 2.4, "", FASCIA], [7.2, 11.6, 0.45, 2.7, "glass", FASCIA]], "brick", 0.24, CREAM)
	wall(Vector3(w, 0, 0), Vector3(w, 0, -d), HIGH, Color("B0775C"), [[0.5, 5.4, 0.45, 2.7, "glass", FASCIA]], "brick", 0.24, CREAM)
	wall(Vector3(w, 0, -d), Vector3(0, 0, -d), HIGH, ADOBE, [], "plaster", 0.24, CREAM)
	wall(Vector3(0, 0, -d), Vector3.ZERO, HIGH, ADOBE, [], "plaster", 0.24, CREAM)
	# A folded roof that flies out over the drive on splayed legs.
	const FOLDS := 6
	var out := 4.6
	for i in FOLDS:
		var x0 := -0.8 + (w + 1.6) * i / FOLDS
		var x1 := -0.8 + (w + 1.6) * (i + 1) / FOLDS
		var xm := (x0 + x1) * 0.5
		var low := HIGH + 0.02
		var peak := HIGH + 0.95
		for half: Array in [[x0, low, xm, peak], [xm, peak, x1, low]]:
			var a := Vector3(half[0], half[1], out)
			var b := Vector3(half[2], half[3], out)
			var back := Vector3(0, 0, -out - d - 0.6)
			var up := Vector3(0, 0.12, 0)
			quad("sheet", a + up, b + up, b + up + back, a + up + back, FASCIA)
			quad("plaster", b, a, a + back, b + back, CREAM)
			quad("flat", a, b, b + up, a + up, PINK)
			quad("flat", b + back, a + back, a + up + back, b + up + back, PINK)
			# The gables over the glass and over the back wall.
			for z: float in [0.1, -d]:
				sheet("plaster", Vector3(a.x, HIGH, z), Vector3(b.x, HIGH, z), Vector3(b.x, b.y + 0.06, z), Vector3(a.x, a.y + 0.06, z), CREAM)
	quad("sheet", Vector3(-0.8, HIGH + 0.02, out), Vector3(-0.8, HIGH + 0.14, out), Vector3(-0.8, HIGH + 0.14, -d - 0.6), Vector3(-0.8, HIGH + 0.02, -d - 0.6), PINK)
	quad("sheet", Vector3(w + 0.8, HIGH + 0.14, out), Vector3(w + 0.8, HIGH + 0.02, out), Vector3(w + 0.8, HIGH + 0.02, -d - 0.6), Vector3(w + 0.8, HIGH + 0.14, -d - 0.6), PINK)
	solid(Vector3(w * 0.5, HIGH + 0.5, (out - d - 0.6) * 0.5), Vector3(w + 1.6, 0.9, d + out + 0.6))
	for x: float in [0.35, w - 0.35]:
		for lean: float in [-0.5, 0.5]:
			rod("metal", Vector3(x, 0, out - 0.7), Vector3(x + lean, HIGH + 0.3, out - 0.7), 0.05, 0.05, DOOR.darkened(0.1), 8)
		column(Vector3(x, 0, out - 0.7), 0.12, HIGH)
	words("OFFICE", Vector3(5.9, 2.84, 0.15), 0.42, RED.darkened(0.1), 0.0, 130.0)
	close_up(_office_inside)


func _office_inside() -> void:
	# Counter, key rack, bell, register, sofa and a rack of postcards.
	bevel("boards", Vector3(3.4, 0.53, -6.6), Vector3(5.0, 1.0, 0.65), TIMBER.darkened(0.12), 0.03, true)
	bevel("flat", Vector3(3.4, 1.07, -6.55), Vector3(5.2, 0.07, 0.85), DOOR.darkened(0.1), 0.02)
	for i in 6:
		box("flat", Vector3(1.3 + i * 0.84, 0.55, -6.26), Vector3(0.6, 0.6, 0.02), TIMBER.lightened(0.1))
	bevel("metal", Vector3(2.0, 1.28, -6.6), Vector3(0.5, 0.36, 0.42), Color("77705F"), 0.05)
	turned("metal", Vector3(2.0, 1.47, -6.5), Vector3(0.44, 0.04, 0.3), Vector3(30, 0, 0), CREAM)
	lathe("chrome", Vector3(3.7, 1.1, -6.4), [Vector2(0.07, 0), Vector2(0.07, 0.02), Vector2(0.05, 0.05), Vector2(0.0, 0.065)], Color("C0A860"), 10)
	box("boards", Vector3(3.4, 1.75, -10.42), Vector3(2.6, 1.1, 0.08), TIMBER.darkened(0.25))
	for i in 24:
		var spot := Vector3(2.35 + (i % 8) * 0.3, 2.1 - (i / 8) * 0.34, -10.36)
		box("flat", spot, Vector3(0.2, 0.22, 0.02), GLOOM)
		if i % 3 != 1:
			box("chrome", spot + Vector3(0, -0.03, 0.02), Vector3(0.05, 0.12, 0.015), Color("B89A5A"))
	bevel("canvas", Vector3(10.9, 0.28, -4.0), Vector3(0.8, 0.36, 2.2), Color("A8573F"), 0.06, true)
	bevel("canvas", Vector3(11.4, 0.66, -4.0), Vector3(0.24, 0.72, 2.2), Color("9C4F39"), 0.06, true)
	bevel("boards", Vector3(9.3, 0.36, -4.0), Vector3(0.6, 0.05, 1.1), TIMBER, 0.01)
	for x: float in [9.08, 9.52]:
		for z: float in [-4.45, -3.55]:
			rod("boards", Vector3(x, 0.04, z), Vector3(x, 0.35, z), 0.02, 0.025, TIMBER, 5)
	solid(Vector3(9.3, 0.2, -4.0), Vector3(0.6, 0.38, 1.1))
	rod("metal", Vector3(8.0, 0.05, -1.0), Vector3(8.0, 1.75, -1.0), 0.025, 0.025, STEEL, 6)
	for i in 12:
		var turn := TAU * (i % 4) / 4.0
		turned("flat", Vector3(8.0 + sin(turn) * 0.16, 0.8 + (i / 4) * 0.33, -1.0 + cos(turn) * 0.16), Vector3(0.2, 0.26, 0.02), Vector3(-8, rad_to_deg(turn), 0), [Color("C77B4C"), Color("6E9AA6"), CREAM][i % 3])
	box("canvas", Vector3(6.0, 0.05, -2.2), Vector3(2.4, 0.015, 1.5), Color("9A4B38"))
	words("NO CHECKS\nCASH ONLY", Vector3(5.4, 2.0, -10.46), 0.18, RED.darkened(0.2), 0.0, 30.0)


# The diner

const DINER_HALF := 9.6
const DINER_DEEP := 6.8
const STEEL_SKIN := Color("B9B2A6")

func _diner() -> void:
	const HIGH := 2.75
	var h := DINER_HALF
	var d := DINER_DEEP
	box("concrete", Vector3(0, 0.0, -d * 0.5), Vector3(h * 2.0 + 0.5, 0.08, d + 0.5), CONCRETE, true)
	var front: Array = []
	for i in 10:
		var x := 0.55 + i * 1.86
		if i == 4:
			front.append([8.9, 10.3, 0.04, 2.2, "", RED])
		elif i != 5:
			front.append([x if i < 5 else x + 0.10, (x if i < 5 else x + 0.10) + 1.6, 1.0, 2.15, "glass", STEEL_SKIN])
	wall(Vector3(-h, 0, 0), Vector3(h, 0, 0), HIGH, CREAM, front, "metal", 0.2, Color("CFC3A4"))
	for hand: float in [-1.0, 1.0]:
		var hole := [[0.8, 3.0, 1.0, 2.15, "glass", STEEL_SKIN], [3.8, 6.0, 1.0, 2.15, "glass", STEEL_SKIN]]
		if hand > 0.0:
			wall(Vector3(h, 0, 0), Vector3(h, 0, -d), HIGH, CREAM, hole, "metal", 0.2, Color("CFC3A4"))
		else:
			wall(Vector3(-h, 0, -d), Vector3(-h, 0, 0), HIGH, CREAM, hole, "metal", 0.2, Color("CFC3A4"))
	wall(Vector3(h, 0, -d), Vector3(-h, 0, -d), HIGH, CREAM.darkened(0.1), [[14.0, 14.95, 0.04, 2.1, "door", RED.darkened(0.25)]], "metal", 0.2, Color("CFC3A4"))
	# Fluted steel below the windows, with a red band above and below them.
	var skirt := func(from: Vector3, to: Vector3) -> void:
		var along := (to - from).normalized()
		framed(Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), from), func() -> void:
			var long := from.distance_to(to)
			var mid := long * 0.5
			for k in 7:
				rod("chrome", Vector3(0, 0.16 + k * 0.105, 0.11), Vector3(long, 0.16 + k * 0.105, 0.11), 0.055, 0.055, STEEL_SKIN.darkened(0.05 * (k % 2)), 6, false)
			box("flat", Vector3(mid, 0.93, 0.115), Vector3(long, 0.09, 0.05), RED)
			box("flat", Vector3(mid, 2.36, 0.115), Vector3(long + 0.04, 0.26, 0.05), RED)
			box("chrome", Vector3(mid, 2.21, 0.125), Vector3(long + 0.04, 0.05, 0.06), STEEL_SKIN)
			box("chrome", Vector3(mid, 2.51, 0.125), Vector3(long + 0.04, 0.05, 0.06), STEEL_SKIN))
	skirt.call(Vector3(-h - 0.1, 0, 0), Vector3(-0.75, 0, 0))
	skirt.call(Vector3(0.75, 0, 0), Vector3(h + 0.1, 0, 0))
	skirt.call(Vector3(h, 0, 0.1), Vector3(h, 0, -d - 0.1))
	skirt.call(Vector3(-h, 0, -d - 0.1), Vector3(-h, 0, 0.1))
	box("flat", Vector3(0, 2.36, 0.115), Vector3(1.6, 0.26, 0.05), RED)
	# The roof is a barrel, like the dining cars these places started as.
	var hoops: Array[PackedVector3Array] = []
	for cut: Array in [[-h - 0.42, 0.72], [-h - 0.3, 0.93], [-h + 0.5, 1.0], [0.0, 1.0], [h - 0.5, 1.0], [h + 0.3, 0.93], [h + 0.42, 0.72]]:
		var loop := PackedVector3Array()
		for i in 15:
			var turn := PI * i / 14.0
			loop.append(Vector3(cut[0], HIGH + 0.02 + pow(sin(turn), 0.75) * 0.72 * cut[1], -d * 0.5 + cos(turn) * (d * 0.5 + 0.32) * cut[1]))
		loop.append(Vector3(cut[0], HIGH - 0.10, -d * 0.5 - (d * 0.5 + 0.30) * cut[1]))
		loop.append(Vector3(cut[0], HIGH - 0.10, -d * 0.5 + (d * 0.5 + 0.30) * cut[1]))
		hoops.append(loop)
	loft("sheet", hoops, Color("C9BFAE"), true, 0.4)
	solid(Vector3(0, HIGH + 0.25, -d * 0.5), Vector3(h * 2.0 + 0.6, 0.6, d + 0.5))
	for x: float in [-5.2, 4.4]:
		lathe("metal", Vector3(x, HIGH + 0.66, -d * 0.5 - 0.6), [Vector2(0.2, 0), Vector2(0.2, 0.42), Vector2(0.34, 0.46), Vector2(0.05, 0.68)], STEEL, 10)
	_diner_name(HIGH + 0.62)
	close_up(_diner_inside)


## Faded letters standing on the roof.
func _diner_name(y: float) -> void:
	for x: float in [-2.6, 2.6]:
		rod("metal", Vector3(x, y - 0.4, -0.5), Vector3(x, y + 1.2, -0.5), 0.04, 0.04, RUST, 6)
		rod("metal", Vector3(x, y - 0.2, -1.6), Vector3(x, y + 0.9, -0.55), 0.03, 0.03, RUST, 6)
	for i in 5:
		var tint := RED.lightened(0.05 * (i % 2))
		bevel("sheet", Vector3(-2.5 + i * 1.25, y + 0.72, -0.4), Vector3(1.12, 1.28, 0.2), tint, 0.03)
		box("flat", Vector3(-2.5 + i * 1.25, y + 0.72, -0.4), Vector3(1.0, 1.16, 0.215), tint.darkened(0.16))
		words("DINER"[i], Vector3(-2.5 + i * 1.25, y + 0.74, -0.28), 1.06, Color("EADDBD"), 0.0, 240.0)


func _diner_inside() -> void:
	var h := DINER_HALF
	var d := DINER_DEEP
	# Checked floor.
	box("flat", Vector3(0, 0.05, -d * 0.5), Vector3(h * 2.0 - 0.2, 0.03, d - 0.2), Color("CDC2A8"), true)
	for i in 32:
		for k in 11:
			if (i + k) % 2:
				continue
			var x := -h + 0.1 + i * 0.6
			var z := -0.1 - k * 0.6
			quad("flat", Vector3(x, 0.069, z), Vector3(x + 0.6, 0.069, z), Vector3(x + 0.6, 0.069, z - 0.6), Vector3(x, 0.069, z - 0.6), Color("8E3A2E"))
	quad("plaster", Vector3(-h, 2.72, -d), Vector3(h, 2.72, -d), Vector3(h, 2.72, 0), Vector3(-h, 2.72, 0), CREAM)
	# The counter and its stools.
	bevel("metal", Vector3(-1.2, 0.56, -4.5), Vector3(13.0, 1.0, 0.55), STEEL_SKIN, 0.03, true)
	bevel("flat", Vector3(-1.2, 1.09, -4.42), Vector3(13.2, 0.07, 0.8), RED.lightened(0.05), 0.02)
	for k in 5:
		rod("chrome", Vector3(-7.7, 0.25 + k * 0.15, -4.22), Vector3(5.3, 0.25 + k * 0.15, -4.22), 0.03, 0.03, STEEL_SKIN, 5, false)
	for i in 11:
		var spot := Vector3(-7.2 + i * 1.2, 0.06, -3.62)
		lathe("chrome", spot, [Vector2(0.2, 0), Vector2(0.18, 0.03), Vector2(0.045, 0.06), Vector2(0.045, 0.6), Vector2(0.17, 0.62)], STEEL_SKIN, 10)
		lathe("canvas", spot + Vector3(0, 0.62, 0), [Vector2(0.19, 0), Vector2(0.21, 0.05), Vector2(0.19, 0.11), Vector2(0.0, 0.13)], RED, 12)
		column(spot, 0.2, 0.72)
		if i % 3 == 0:
			lathe("flat", Vector3(spot.x + 0.3, 1.125, -4.3), [Vector2(0.12, 0), Vector2(0.15, 0.02), Vector2(0.0, 0.015)], CREAM, 12)
			lathe("flat", Vector3(spot.x + 0.02, 1.125, -4.35), [Vector2(0.035, 0), Vector2(0.045, 0.09), Vector2(0.03, 0.09)], WHITE, 8)
	# Back bar: griddle, hood, urn and shelves.
	bevel("metal", Vector3(-1.2, 0.5, -6.3), Vector3(13.0, 0.92, 0.7), STEEL_SKIN.darkened(0.1), 0.03, true)
	box("metal", Vector3(-4.6, 0.99, -6.3), Vector3(2.4, 0.06, 0.62), DARK)
	taper("metal", Vector3(-4.6, 1.95, -6.3), Vector2(2.7, 0.8), Vector2(1.2, 0.5), 0.75, STEEL_SKIN)
	lathe("chrome", Vector3(-1.7, 0.96, -6.3), [Vector2(0.17, 0), Vector2(0.18, 0.08), Vector2(0.18, 0.6), Vector2(0.12, 0.72), Vector2(0.0, 0.76)], STEEL_SKIN, 12)
	for y: float in [1.45, 1.85]:
		box("metal", Vector3(2.0, y, -6.52), Vector3(5.2, 0.03, 0.3), STEEL_SKIN)
		for i in 14:
			var tall := 0.16 + 0.05 * (i % 3)
			rod("flat", Vector3(-0.3 + i * 0.35, y + 0.015, -6.52), Vector3(-0.3 + i * 0.35, y + 0.015 + tall, -6.52), 0.05, 0.04, [CREAM, RED, DOOR, YELLOW][i % 4], 7)
	box("boards", Vector3(-0.4, 2.35, -6.62), Vector3(3.4, 0.5, 0.04), GLOOM)
	words("BURGERS 45c   PIE 20c\nCOFFEE 10c   MALTS 35c", Vector3(-0.4, 2.36, -6.59), 0.15, CREAM, 0.0, 30.0)
	# Booths under the front windows.
	for i in 6:
		var x := -8.0 + i * 1.92 if i < 3 else 2.4 + (i - 3) * 2.1
		_booth(Vector3(x, 0.06, -1.05))
	# A jukebox by the far wall.
	bevel("boards", Vector3(8.95, 0.72, -3.4), Vector3(0.62, 1.3, 0.95), TIMBER.darkened(0.2), 0.10, true)
	bevel("glass", Vector3(8.66, 1.05, -3.4), Vector3(0.10, 0.5, 0.7), Color("8C6B4A"), 0.03)
	bevel("flat", Vector3(8.63, 0.45, -3.4), Vector3(0.06, 0.55, 0.6), YELLOW.darkened(0.2), 0.02)


func _booth(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		bevel("flat", Vector3(0, 0.74, 0), Vector3(0.7, 0.05, 1.2), CREAM, 0.015)
		rod("chrome", Vector3(0, 0, 0), Vector3(0, 0.72, 0), 0.05, 0.05, STEEL_SKIN, 8)
		solid(Vector3(0, 0.38, 0), Vector3(0.66, 0.76, 1.2))
		rod("flat", Vector3(0.1, 0.765, -0.4), Vector3(0.1, 0.9, -0.4), 0.03, 0.025, RED, 6)
		rod("flat", Vector3(-0.05, 0.765, -0.42), Vector3(-0.05, 0.9, -0.42), 0.03, 0.025, YELLOW, 6)
		for hand: float in [-1.0, 1.0]:
			bevel("canvas", Vector3(hand * 0.62, 0.3, 0), Vector3(0.5, 0.28, 1.2), RED.darkened(0.08), 0.05)
			bevel("canvas", Vector3(hand * 0.86, 0.72, 0), Vector3(0.14, 0.7, 1.2), RED, 0.04)
			solid(Vector3(hand * 0.66, 0.24, 0), Vector3(0.5, 0.46, 1.2))
			solid(Vector3(hand * 0.86, 0.55, 0), Vector3(0.14, 1.06, 1.2)))


# Filling station

func _station() -> void:
	# A tilted canopy on two steel masts.
	const LEAN := 5.0
	framed(Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-LEAN)), Vector3(0, 4.7, 0)), func() -> void:
		box("sheet", Vector3(0, 0.12, 0), Vector3(17.0, 0.10, 9.4), FASCIA)
		box("sheet", Vector3(0, -0.12, 0), Vector3(16.9, 0.06, 9.3), CREAM)
		box("flat", Vector3(0, 0, 4.72), Vector3(17.1, 0.40, 0.1), RED)
		box("flat", Vector3(0, 0, -4.72), Vector3(17.1, 0.40, 0.1), RED)
		for hand: float in [-1.0, 1.0]:
			box("flat", Vector3(hand * 8.52, 0, 0), Vector3(0.1, 0.40, 9.5), RED)
			box("metal", Vector3(hand * 4.6, -0.24, 0), Vector3(0.2, 0.2, 8.6), RUST.lightened(0.1))
		solid(Vector3.ZERO, Vector3(17.0, 0.4, 9.4))
		words("DESERT ROSE GAS", Vector3(0, 0.0, 4.78), 0.34, Color("EFE2C2"), 0.0, 170.0))
	for hand: float in [-1.0, 1.0]:
		taper("metal", Vector3(hand * 4.6, 0, 0), Vector2(0.44, 0.44), Vector2(0.26, 0.26), 4.5, FASCIA.darkened(0.08))
		solid(Vector3(hand * 4.6, 2.2, 0), Vector3(0.4, 4.4, 0.4))
	bevel("concrete", Vector3(0, 0.07, 0), Vector3(12.4, 0.14, 1.3), CONCRETE.lightened(0.05), 0.04, true)
	close_up(func() -> void:
		for x: float in [-2.6, -1.3, 1.6]:
			_pump(Vector3(x, 0.14, 0), RED if x != -1.3 else DOOR)
		# One pump has been pulled over.
		framed(Transform3D(Basis.from_euler(Vector3(0, 0.5, 1.45)), Vector3(4.2, 0.35, 1.9)), func() -> void: _pump(Vector3.ZERO, RED.darkened(0.1)))
		barrel(Vector3(5.7, 0.14, 0.1), Color("7B5C3E"))
		rod("metal", Vector3(-5.8, 0.14, 0), Vector3(-5.8, 1.1, 0), 0.05, 0.05, YELLOW, 8)
		rod("metal", Vector3(6.1, 0.14, -0.35), Vector3(6.1, 1.1, -0.35), 0.05, 0.05, YELLOW, 8)
		column(Vector3(-5.8, 0.14, 0), 0.08, 1.0))


func _pump(spot: Vector3, tint: Color) -> void:
	within(spot, 0.0, func() -> void:
		bevel("metal", Vector3(0, 0.12, 0), Vector3(0.66, 0.24, 0.5), DARK, 0.03)
		bevel("metal", Vector3(0, 0.78, 0), Vector3(0.58, 1.1, 0.42), tint, 0.05)
		bevel("metal", Vector3(0, 1.52, 0), Vector3(0.62, 0.40, 0.44), CREAM, 0.08)
		for side: float in [-1.0, 1.0]:
			box("flat", Vector3(0, 1.53, side * 0.222), Vector3(0.44, 0.24, 0.01), GLOOM)
			box("flat", Vector3(0, 1.53, side * 0.228), Vector3(0.36, 0.07, 0.01), WHITE)
			box("flat", Vector3(0, 0.95, side * 0.213), Vector3(0.40, 0.3, 0.01), CREAM)
		# The glass globe that carried the brand.
		lathe("flat", Vector3(0, 1.72, 0), [Vector2(0.1, 0), Vector2(0.1, 0.05), Vector2(0.2, 0.16), Vector2(0.22, 0.28), Vector2(0.17, 0.42), Vector2(0.0, 0.48)], CREAM, 12)
		wire("flat", [Vector3(0.30, 1.1, 0), Vector3(0.44, 0.7, 0.05), Vector3(0.42, 0.32, 0.08), Vector3(0.36, 0.5, 0.12), Vector3(0.33, 1.02, 0.12)], 0.02, GLOOM, 5)
		box("chrome", Vector3(0.33, 1.08, 0.12), Vector3(0.05, 0.22, 0.06), STEEL)
		solid(Vector3(0, 0.95, 0), Vector3(0.62, 1.9, 0.46)))


# The sign

func _big_sign() -> void:
	bevel("concrete", Vector3(0, 0.25, 0), Vector3(4.2, 0.5, 1.5), Color("B0775C"), 0.05, true)
	for x: float in [-1.2, 1.2]:
		box("metal", Vector3(x, 5.6, 0), Vector3(0.3, 11.2, 0.3), DOOR.darkened(0.15))
		solid(Vector3(x, 5.0, 0), Vector3(0.32, 10.0, 0.32))
	# DESERT ROSE on a lozenge, MOTEL on five tiles, and an arrow that swings round to point in.
	var pink := Color("B9614C")
	_board_shape([Vector2(-3.5, 9.3), Vector2(-3.0, 8.3), Vector2(3.0, 8.3), Vector2(3.9, 9.6), Vector2(3.2, 10.9), Vector2(-2.6, 10.5)], 0.42, pink, CREAM)
	for i in 5:
		var tilt := [-3.0, 2.0, -1.0, 3.0, -2.0][i] as float
		turned("sheet", Vector3(-2.7 + i * 1.35, 7.1, 0), Vector3(1.24, 1.5, 0.34), Vector3(0, 0, tilt), DOOR if i % 2 == 0 else CREAM)
		turned("flat", Vector3(-2.7 + i * 1.35, 7.1, 0), Vector3(1.10, 1.36, 0.36), Vector3(0, 0, tilt), (DOOR if i % 2 == 0 else CREAM).darkened(0.10))
	_board_shape([Vector2(-2.3, 5.95), Vector2(-2.3, 5.2), Vector2(2.3, 5.2), Vector2(2.3, 5.95)], 0.40, CREAM, RED)
	_board_shape([Vector2(-1.9, 4.95), Vector2(-1.9, 4.3), Vector2(1.9, 4.3), Vector2(1.9, 4.95)], 0.38, Color("6E6A5C"), CREAM)
	var sweep: Array[Vector2] = []
	for i in 13:
		var turn := lerpf(-0.35, 1.18, i / 12.0) * PI
		sweep.append(Vector2(4.5 + cos(turn) * 1.75, 6.9 + sin(turn) * 5.1))
	for i in 12:
		var a := sweep[i]
		var b := sweep[i + 1]
		var out := (b - a).orthogonal().normalized() * 0.30
		_board_shape([a + out, a - out, b - out, b + out] if (a - b).cross(out) > 0.0 else [a - out, a + out, b + out, b - out], 0.3, YELLOW, YELLOW.darkened(0.2))
	var head := sweep[0]
	var way := (sweep[0] - sweep[1]).normalized()
	var wide := way.orthogonal() * 0.95
	var tip := head + way * 1.35
	_board_shape([head + wide, head - wide, tip, tip] if (tip - head).cross(wide) < 0.0 else [head - wide, head + wide, tip, tip], 0.34, YELLOW, YELLOW.darkened(0.2))
	close_up(func() -> void:
		# Dead bulbs along the arrow.
		for i in 12:
			for side: float in [-1.0, 1.0]:
				var spot := (sweep[i] + sweep[i + 1]) * 0.5
				rod("flat", Vector3(spot.x, spot.y, side * 0.15), Vector3(spot.x, spot.y, side * 0.24), 0.07, 0.045, Color("EDE3C8") if i % 4 else GLOOM, 7))
	# A starburst on a mast.
	rod("metal", Vector3(-1.2, 11.0, 0), Vector3(-1.2, 12.9, 0), 0.06, 0.04, DOOR.darkened(0.15), 8)
	for i in 14:
		var turn := TAU * i / 14.0
		var ray := Vector3(cos(turn), sin(turn), 0.25 * sin(turn * 3.0)) * (1.05 if i % 2 else 0.7)
		rod("metal", Vector3(-1.2, 12.9, 0), Vector3(-1.2, 12.9, 0) + ray, 0.05, 0.012, YELLOW if i % 2 else RED, 5)
	for yaw: float in [0.0, 180.0]:
		within(Vector3.ZERO, yaw, func() -> void:
			var hand := 1.0 if yaw == 0.0 else -1.0
			words("Desert Rose", Vector3(0.15 * hand, 9.55, 0.225), 1.06, Color("F1E4C4"), 0.0, 420.0)
			for i in 5:
				var letter := i if yaw == 0.0 else 4 - i
				words("MOTEL"[i], Vector3(-2.7 + i * 1.35, 7.12, 0.19), 1.3, Color("EFE3C6") if letter % 2 == 0 else RED, 0.0, 420.0)
			words("POOL · TV · AIR COOLED", Vector3(0, 5.57, 0.215), 0.36, RED.darkened(0.1), 0.0, 170.0)
			words("NO VACANCY", Vector3(0, 4.62, 0.205), 0.4, Color("D9CDB0"), 0.0, 170.0))


## A flat board cut to any convex outline, given in order, with the same face on both sides.
func _board_shape(outline: Array, thick: float, face: Color, rim: Color) -> void:
	var spin := 0.0
	for i in outline.size():
		spin += (outline[i] as Vector2).cross(outline[(i + 1) % outline.size()])
	if spin < 0.0:
		outline = outline.duplicate()
		outline.reverse()
	var z := Vector3(0, 0, thick * 0.5)
	var middle := Vector2.ZERO
	for p: Vector2 in outline:
		middle += p / outline.size()
	var m := Vector3(middle.x, middle.y, 0)
	for i in outline.size():
		var a := Vector3(outline[i].x, outline[i].y, 0)
		var b := Vector3(outline[(i + 1) % outline.size()].x, outline[(i + 1) % outline.size()].y, 0)
		if a.is_equal_approx(b):
			continue
		quad("sheet", m + z, a + z, b + z, b + z, face)
		quad("sheet", m - z, b - z, a - z, a - z, face)
		quad("flat", a - z, b - z, b + z, a + z, rim)


# The dry pool and what is lying about

func _pool() -> void:
	const X0 := 74.0
	const X1 := 92.0
	const Z0 := -121.0
	const Z1 := -112.0
	const SHALLOW := -1.05
	const LOW := -2.0
	var tile := Color("83B3AE")
	var wide := X1 - X0
	var deep := Z1 - Z0
	var mid := Vector3((X0 + X1) * 0.5, 0, (Z0 + Z1) * 0.5)
	dusty = 0.0
	for side: Array in [[Vector3(mid.x, -1.2, Z0 - 0.15), Vector3(wide + 0.6, 2.4, 0.3)], [Vector3(mid.x, -1.2, Z1 + 0.15), Vector3(wide + 0.6, 2.4, 0.3)],
		[Vector3(X0 - 0.15, -1.2, mid.z), Vector3(0.3, 2.4, deep)], [Vector3(X1 + 0.15, -1.2, mid.z), Vector3(0.3, 2.4, deep)]]:
		box("plaster", side[0], side[1], tile, true)
		var rim: Vector3 = side[0]
		bevel("concrete", Vector3(rim.x, 0.03, rim.z), Vector3(side[1].x + 0.2, 0.12, side[1].z + 0.2), CONCRETE.lightened(0.12), 0.03, true)
	# Floor: a slab has tipped to make a way out at the shallow end, then it falls to the drain.
	var line: Array[Vector2] = [Vector2(X0 + 0.1, 0.09), Vector2(X0 + 3.4, SHALLOW), Vector2(X0 + 9.0, SHALLOW - 0.1), Vector2(X1 - 4.0, LOW), Vector2(X1, LOW)]
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var tint := (tile.lerp(CONCRETE, 0.5) if i == 0 else tile).lerp(DUST, 0.15 + 0.16 * i)
		quad("plaster", Vector3(a.x, a.y, Z1), Vector3(b.x, b.y, Z1), Vector3(b.x, b.y, Z0), Vector3(a.x, a.y, Z0), tint)
		within(Vector3(0, 0, mid.z), 0.0, func() -> void:
			var run := Vector3(b.x - a.x, b.y - a.y, 0)
			var slab := BoxShape3D.new()
			slab.size = Vector3(deep, 0.3, run.length())
			var frame := Basis.looking_at(run.normalized())
			add_solid(slab, Transform3D(frame, Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, 0) - frame.y * 0.15)))
	# Blown sand in the deep end.
	for i in 12:
		var t0 := TAU * i / 12.0
		var t1 := TAU * (i + 1) / 12.0
		var heap := Vector3(X1 - 3.4, LOW + 0.34, Z0 + 3.6)
		quad("flat", heap, heap + Vector3(cos(t1) * 3.2, -0.36, -sin(t1) * 3.4), heap + Vector3(cos(t0) * 3.2, -0.36, -sin(t0) * 3.4), heap, DUST)
	dusty = 1.0
	close_up(func() -> void:
		within(Vector3(X1 - 0.6, 0.09, mid.z), 0.0, func() -> void:
			box("metal", Vector3(0.9, 0.22, 0), Vector3(0.5, 0.44, 0.5), STEEL, true)
			turned("boards", Vector3(-0.5, 0.46, 0), Vector3(3.0, 0.06, 0.45), Vector3(0, 0, 3), DOOR.lightened(0.25)))
		for z: float in [mid.z - 0.3, mid.z + 0.3]:
			wire("chrome", [Vector3(X0 + 7.0, -1.0, Z1 + z - mid.z - 0.1), Vector3(X0 + 7.0, 0.8, Z1 + z - mid.z - 0.1), Vector3(X0 + 7.0, 0.8, Z1 + 0.5 + z - mid.z), Vector3(X0 + 7.0, 0.05, Z1 + 0.5 + z - mid.z)], 0.025, STEEL, 6)
		tire(Vector3(X1 - 6.2, LOW + 0.34, mid.z + 2.4), 0.35, 0.2, true)
		for i in 4:
			within(Vector3(X0 + 2.0 + i * 3.9, 0.03, Z0 - 2.0), 180.0 + 14.0 * sin(i * 3.0), _lounger)
		_parasol(Vector3(X0 + 4.0, 0.03, Z0 - 2.6), 6.0, PINK)
		_parasol(Vector3(X0 + 12.0, 0.03, Z0 - 2.4), -11.0, DOOR.lightened(0.15)))


func _lounger() -> void:
	for i in 7:
		box("canvas", Vector3(0, 0.34, 0.75 - i * 0.2), Vector3(0.56, 0.025, 0.15), WHITE if i % 2 else DOOR.lightened(0.2))
	for i in 4:
		turned("canvas", Vector3(0, 0.44 + i * 0.14, -0.66 - i * 0.11), Vector3(0.56, 0.025, 0.15), Vector3(-52, 0, 0), WHITE if i % 2 else DOOR.lightened(0.2))
	for x: float in [-0.29, 0.29]:
		rod("metal", Vector3(x, 0.33, 0.85), Vector3(x, 0.33, -0.6), 0.016, 0.016, STEEL, 5)
		rod("metal", Vector3(x, 0.33, -0.6), Vector3(x, 0.92, -1.05), 0.016, 0.016, STEEL, 5)
		for z: float in [0.7, -0.5]:
			rod("metal", Vector3(x, 0, z), Vector3(x, 0.33, z), 0.016, 0.016, STEEL, 5)
	solid(Vector3(0, 0.18, 0), Vector3(0.6, 0.36, 1.7))


func _parasol(spot: Vector3, lean: float, tint: Color) -> void:
	framed(Transform3D(Basis(Vector3.BACK, deg_to_rad(lean)), spot), func() -> void:
		rod("metal", Vector3.ZERO, Vector3(0, 2.4, 0), 0.025, 0.025, WHITE, 6)
		for i in 8:
			var t0 := TAU * i / 8.0
			var t1 := TAU * (i + 1) / 8.0
			if i == 3:
				continue
			var a := Vector3(cos(t0) * 1.3, 1.95, -sin(t0) * 1.3)
			var b := Vector3(cos(t1) * 1.3, 1.95, -sin(t1) * 1.3)
			sheet("canvas", a, b, Vector3(0, 2.42, 0), Vector3(0, 2.42, 0), tint if i % 2 else CREAM)
		column(Vector3.ZERO, 0.06, 2.4))


func _lot_things() -> void:
	# Bay lines and wheel stops in front of the long wing and the diner.
	shade = false
	reach = 60.0  # Paint this close to the ground would flicker from further off.
	for i in 12:
		_paint_line(Vector3(72.5 + i * 4.4, 0.036, -127.4), Vector3(0.1, 0, 4.6))
	for i in 7:
		_paint_line(Vector3(34.6 + i * 3.0, 0.036, -106.0), Vector3(0.1, 0, 4.6))
	shade = true
	reach = 0.0
	for i in 11:
		within(Vector3(74.7 + i * 4.4, 0.03, -129.6), 2.0 * sin(i * 5.0), func() -> void:
			bevel("concrete", Vector3(0, 0.05, 0), Vector3(1.8, 0.11, 0.16), CONCRETE, 0.025)
			# Low enough to walk over: people stop dead at anything higher than 0.09.
			solid(Vector3.ZERO, Vector3(1.8, 0.1, 0.16)))
	within(Vector3(76.6, 0.03, -127.2), 87.0, func() -> void: sedan(Color("6E9C96"), 0.45))
	within(Vector3(103.2, 0.03, -126.9), 93.0, func() -> void: sedan(Color("B9694F"), 0.6))
	within(Vector3(118.0, 0.03, -108.0), 24.0, func() -> void: sedan(Color("C9B78F"), 0.55))
	within(Vector3(50.4, 0.03, -105.6), 88.0, func() -> void: pickup(Color("7E9A78")))
	within(Vector3(89.5, 0.03, -84.8), 176.0, func() -> void: pickup(Color("A9583F"), 0.6))
	# This one never made it to the pumps.
	within(Vector3(108.5, 0.03, -80.5), -152.0, func() -> void: sedan(Color("8E5A42"), 0.95))
	close_up(func() -> void:
		tire(Vector3(106.0, 0.03, -83.4), 0.35, 0.2, true)
		tire(Vector3(107.0, 0.03, -83.0), 0.35, 0.2, true)
		tire(Vector3(106.1, 0.23, -83.3), 0.35, 0.2, true)
		# Ice and drinks in the corner, a phone box, bins behind the diner.
		bevel("metal", Vector3(126.6, 0.98, -139.0), Vector3(1.0, 1.9, 0.8), RED, 0.05, true)
		words("ICE COLD", Vector3(126.6, 1.6, -138.59), 0.2, CREAM, 0.0, 50.0)
		bevel("metal", Vector3(126.0, 0.65, -136.6), Vector3(1.3, 1.2, 0.8), CREAM, 0.05, true)
		words("ICE", Vector3(126.0, 0.75, -136.19), 0.34, DOOR.darkened(0.2), 0.0, 60.0)
		for i in 3:
			barrel(Vector3(38.2 + i * 0.8, 0.03, -120.4), STEEL)
		crate(Vector3(41.5, 0.03, -120.6), Vector3(0.9, 0.8, 0.9), 14.0, TIMBER)
		picnic_table(Vector3(57.2, 0.03, -108.6), 24.0)
		picnic_table(Vector3(58.0, 0.03, -114.0), -12.0))
	_phone_box(Vector3(56.6, 0.03, -96.0))
	# A low wall with planters keeps cars off the office glass.
	within(Vector3(131.0, 0.03, -83.4), 0.0, func() -> void:
		bevel("brick", Vector3(0, 0.35, 0), Vector3(12.0, 0.7, 0.8), Color("B0775C"), 0.04, true))


func _paint_line(middle: Vector3, size: Vector3) -> void:
	var x := Vector3(size.x * 0.5, 0, 0)
	var z := Vector3(0, 0, size.z * 0.5)
	quad("flat", middle - x + z, middle + x + z, middle + x - z, middle - x - z, Color("B8AE9C"))


func _phone_box(spot: Vector3) -> void:
	within(spot, -30.0, func() -> void:
		for x: float in [-0.44, 0.44]:
			for z: float in [-0.44, 0.44]:
				box("metal", Vector3(x, 1.15, z), Vector3(0.07, 2.3, 0.07), DOOR)
		bevel("metal", Vector3(0, 2.36, 0), Vector3(1.04, 0.24, 1.04), DOOR, 0.04)
		words("TELEPHONE", Vector3(0, 2.36, 0.525), 0.13, CREAM, 0.0, 60.0)
		for side: Array in [[Vector3(-0.44, 1.3, 0), Vector3(0.02, 1.8, 0.82)], [Vector3(0.44, 1.3, 0), Vector3(0.02, 1.8, 0.82)], [Vector3(0, 1.3, -0.44), Vector3(0.82, 1.8, 0.02)]]:
			box("glass", side[0], side[1], WINDOW)
			solid(side[0], side[1] + Vector3(0.04, 0.5, 0.04))
		bevel("metal", Vector3(0, 1.35, -0.33), Vector3(0.3, 0.5, 0.18), GLOOM, 0.03)
		solid(Vector3(0, 2.36, 0), Vector3(1.0, 0.24, 1.0)))
