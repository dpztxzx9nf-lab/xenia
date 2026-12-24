extends "res://scripts/regions/desert_airfield/desert_props.gd"
## Red Mesa Auxiliary Field: a runway, one great hangar, a control tower and a radar dish,
## left behind when the army went home.

const HANGAR := Vector3(120, 0.03, 55)  # The middle of its open front.
const HANGAR_HALF := 19.5
const HANGAR_DEEP := 44.0
const HANGAR_HIGH := 14.2
const MOUTH := Vector2(15.0, 9.2)  # Half the width of the way in, and its height.
const BACK_DOOR := Vector2(4.2, 5.2)
const TOWER := Vector3(30, 0.03, 38)
const CATWALK := 13.0
const DISH := Vector3(-44, 0, 66)
const GATE := Vector3(60, 0.03, -16)
const FENCE_WEST := -30.0
const FENCE_EAST := 206.0
const SKIN := Color("A39E90")

var land_height: Callable  # (x, z) -> height of the ground.


func build_airstrip(height_at: Callable) -> void:
	land_height = height_at
	within(HANGAR, 0.0, _hangar)
	within(TOWER, 0.0, _tower)
	within(DISH + Vector3(0, land_height.call(DISH.x, DISH.z), 0), 0.0, _radar)
	within(GATE, 180.0, _gate)
	_perimeter()
	within(Vector3(52, 0.03, 76), 24.0, _transport)
	for i in 2:
		within(Vector3(168 + i * 15.0, land_height.call(170, 30), 40), 0.0, func() -> void: _hut(i))
	_fuel_store()
	_field_things()


# Hangar

## A point on the roof's curve, from 0 at the right wall to 1 at the left one.
static func _roof(t: float, inset := 0.0) -> Vector2:
	var turn := PI * t
	return Vector2(cos(turn) * (HANGAR_HALF - inset), pow(sin(turn), 0.78) * (HANGAR_HIGH - inset))


func _hangar() -> void:
	const RIBS := 22
	const BAYS := 8
	underfoot = "metal"
	for i in RIBS:
		var a := _roof(float(i) / RIBS)
		var b := _roof(float(i + 1) / RIBS)
		var a_in := _roof(float(i) / RIBS, 0.14)
		var b_in := _roof(float(i + 1) / RIBS, 0.14)
		for bay in BAYS:
			# A few sheets have blown away, high up where nobody can climb through.
			if [i, bay] in [[8, 2], [9, 2], [13, 5], [7, 6], [12, 1]]:
				continue
			var z0 := -HANGAR_DEEP * bay / BAYS
			var z1 := -HANGAR_DEEP * (bay + 1) / BAYS
			var dice := fposmod(sin(i * 12.99 + bay * 78.23) * 4375.85, 1.0)
			var tint := SKIN.lerp(RUST, 0.12 + 0.34 * dice ** 4)
			quad("sheet", Vector3(a.x, a.y, z0), Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(b.x, b.y, z0), tint)
			quad("sheet", Vector3(b_in.x, b_in.y, z0), Vector3(b_in.x, b_in.y, z1), Vector3(a_in.x, a_in.y, z1), Vector3(a_in.x, a_in.y, z0), tint.darkened(0.25))
		var skin := BoxShape3D.new()
		skin.size = Vector3(a.distance_to(b) + 0.1, 0.2, HANGAR_DEEP)
		var mid := (a + b) * 0.5
		add_solid(skin, Transform3D(Basis(Vector3.BACK, (b - a).angle()), Vector3(mid.x, mid.y, -HANGAR_DEEP * 0.5)))
	underfoot = "dirt"
	# Steel arches carry it: an outer and an inner rib laced together.
	for k in 6:
		var z := -0.35 - (HANGAR_DEEP - 0.7) * k / 5.0
		var tint := Color("7C5442") if k % 2 else Color("6E6458")
		for i in 16:
			var a := _roof(i / 16.0, 0.22)
			var b := _roof((i + 1) / 16.0, 0.22)
			var c := _roof(i / 16.0, 1.05)
			var d := _roof((i + 1) / 16.0, 1.05)
			rod("metal", Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), 0.09, 0.09, tint, 5, false)
			rod("metal", Vector3(c.x, maxf(c.y, 0), z), Vector3(d.x, maxf(d.y, 0), z), 0.08, 0.08, tint, 5, false)
			var from := a if i % 2 else c
			var to := d if i % 2 else b
			rod("metal", Vector3(from.x, from.y, z), Vector3(to.x, to.y, z), 0.045, 0.045, tint, 4, false)
	for t: float in [0.2, 0.35, 0.5, 0.65, 0.8]:
		var p := _roof(t, 0.6)
		rod("metal", Vector3(p.x, p.y, -0.3), Vector3(p.x, p.y, -HANGAR_DEEP + 0.3), 0.06, 0.06, Color("6E6458"), 5)
	# A low concrete kerb along both walls.
	for hand: float in [-1.0, 1.0]:
		box("concrete", Vector3(hand * (HANGAR_HALF - 0.05), 0.4, -HANGAR_DEEP * 0.5), Vector3(0.7, 0.8, HANGAR_DEEP), CONCRETE.darkened(0.05), true)
	_gable(0.0, MOUTH, 1.0)
	_gable(-HANGAR_DEEP, BACK_DOOR, -1.0)
	# The great doors, run back on their rails to either side.
	for hand: float in [-1.0, 1.0]:
		for leaf in 2:
			var x := hand * (MOUTH.x + 2.3 + leaf * 0.5)
			var z := 0.45 + leaf * 0.32
			bevel("sheet", Vector3(x, 4.65, z), Vector3(5.0, 9.1, 0.18), SKIN.lerp(RUST, 0.22 + 0.2 * leaf), 0.03, true)
			for y: float in [0.5, 3.2, 6.0, 8.8]:
				box("metal", Vector3(x, y, z + 0.11), Vector3(5.0, 0.16, 0.06), RUST_DARK.lightened(0.1))
			box("metal", Vector3(x, 1.5, z + 0.12), Vector3(5.0, 0.8, 0.02), YELLOW.darkened(0.1))
			for i in 7:
				turned("metal", Vector3(x - 2.1 + i * 0.7, 1.5, z + 0.135), Vector3(0.22, 0.95, 0.01), Vector3(0, 0, -32), DARK)
		words("4", Vector3(hand * (MOUTH.x + 2.8), 6.9, 0.92), 2.6, CREAM.darkened(0.06), 0.0, 420.0)
	box("metal", Vector3(0, MOUTH.y + 0.25, 0.5), Vector3(HANGAR_HALF * 2.0 - 4.0, 0.3, 0.9), RUST)
	for k: float in [0.35, 0.67]:
		box("metal", Vector3(0, 0.005, k + 0.1), Vector3(HANGAR_HALF * 2.0, 0.03, 0.07), RUST_DARK)
	words("RED MESA", Vector3(0, 11.0, 0.14), 1.75, CREAM.darkened(0.04), 0.0, 520.0)
	close_up(_hangar_inside)


## The flat end of the hangar with a square way through it.
func _gable(z: float, door: Vector2, out: float) -> void:
	const STRIPS := 26
	underfoot = "metal"
	for i in STRIPS:
		var x0 := -HANGAR_HALF + HANGAR_HALF * 2.0 * i / STRIPS
		var x1 := x0 + HANGAR_HALF * 2.0 / STRIPS
		var top0 := _height_on(x0)
		var top1 := _height_on(x1)
		var middle := (x0 + x1) * 0.5
		var low := door.y if absf(middle) < door.x else 0.0
		if minf(top0, top1) < low:
			low = minf(low, minf(top0, top1))
		var tint := SKIN.lerp(RUST, 0.08 + 0.4 * pow(fposmod(sin(i * 91.7 + z) * 437.6, 1.0), 2.0))
		for face: float in [1.0, -1.0]:
			var d := z + face * 0.05
			var shown := tint if face == out else tint.darkened(0.25)
			if face > 0.0:
				quad("sheet", Vector3(x0, low, d), Vector3(x1, low, d), Vector3(x1, top1, d), Vector3(x0, top0, d), shown)
			else:
				quad("sheet", Vector3(x1, low, d), Vector3(x0, low, d), Vector3(x0, top0, d), Vector3(x1, top1, d), shown)
		var high := maxf(top0, top1)
		if high - low > 0.05:
			solid(Vector3(middle, (low + high) * 0.5, z), Vector3(x1 - x0, high - low, 0.16))
	underfoot = "dirt"
	for hand: float in [-1.0, 1.0]:
		box("metal", Vector3(hand * door.x, door.y * 0.5, z), Vector3(0.3, door.y, 0.4), RUST)
	box("metal", Vector3(0, door.y, z), Vector3(door.x * 2.0 + 0.3, 0.3, 0.4), RUST)
	if out < 0.0:
		for x: float in [-11.0, -7.4, 7.4, 11.0]:
			box("flat", Vector3(x, 4.0, z), Vector3(2.5, 1.9, 0.18), RUST_DARK)
			for i in 6:
				if (i + int(x)) % 4 == 0:
					continue
				box("glass", Vector3(x - 0.78 + (i % 3) * 0.78, 3.58 + (i / 3) * 0.86, z), Vector3(0.70, 0.78, 0.2), WINDOW)


static func _height_on(x: float) -> float:
	return pow(maxf(0.0, sin(acos(clampf(x / HANGAR_HALF, -1.0, 1.0)))), 0.78) * HANGAR_HIGH


func _hangar_inside() -> void:
	# Painted floor bay, workshop along the east wall, stores along the west. The middle stays
	# clear from one door to the other.
	for x: float in [-6.5, 6.5]:
		quad("flat", Vector3(x - 0.08, 0.008, -3), Vector3(x + 0.08, 0.008, -3), Vector3(x + 0.08, 0.008, -HANGAR_DEEP + 3), Vector3(x - 0.08, 0.008, -HANGAR_DEEP + 3), YELLOW.darkened(0.15))
	for i in 3:
		within(Vector3(16.2, 0, -10.0 - i * 5.2), -90.0, func() -> void:
			bevel("boards", Vector3(0, 0.88, 0), Vector3(4.2, 0.1, 1.0), TIMBER, 0.02)
			for x: float in [-1.9, 1.9]:
				box("boards", Vector3(x, 0.42, 0), Vector3(0.12, 0.84, 0.9), TIMBER.darkened(0.2))
			box("boards", Vector3(0, 0.25, 0), Vector3(3.9, 0.05, 0.8), TIMBER.darkened(0.1))
			solid(Vector3(0, 0.46, 0), Vector3(4.2, 0.94, 1.0))
			bevel("metal", Vector3(-1.2, 1.05, 0), Vector3(0.6, 0.26, 0.3), RED.darkened(0.15), 0.03)
			bevel("metal", Vector3(1.4, 1.02, 0.1), Vector3(0.22, 0.2, 0.42), STEEL.darkened(0.3), 0.03)
			for k in 4:
				rod("metal", Vector3(0.1 + k * 0.2, 0.95, -0.2), Vector3(0.16 + k * 0.2, 0.95, 0.15), 0.018, 0.018, STEEL, 5))
	# An aero engine on its stand.
	within(Vector3(11.4, 0, -14.0), 30.0, _radial_engine)
	within(Vector3(-13.0, 0, -9.5), -78.0, army_truck)
	within(Vector3(9.8, 0, -33.0), 112.0, jeep)
	var stack: Array = [
		[-15.4, 0.0, -20.0, 1.6, 1.3, 1.6, 4], [-13.5, 0.0, -20.6, 1.5, 1.2, 1.5, -8], [-15.1, 1.3, -20.2, 1.3, 1.0, 1.3, 17],
		[-15.2, 0.0, -24.0, 2.6, 1.0, 1.4, 88], [-15.2, 1.0, -24.2, 2.2, 0.9, 1.2, 94], [-12.6, 0.0, -25.0, 1.1, 0.9, 1.1, 31], [-14.6, 0.0, -29.0, 1.8, 1.5, 1.8, 3],
	]
	for one: Array in stack:
		crate(Vector3(one[0], one[1], one[2]), Vector3(one[3], one[4], one[5]), one[6], TIMBER.lerp(OLIVE, 0.45 if int(one[6]) % 2 else 0.1))
	for i in 7:
		barrel(Vector3(-16.4 + (i % 4) * 0.68, 0, -34.0 - (i / 4) * 0.7), [OLIVE, RUST, Color("5F7F86"), OLIVE][i % 4])
	barrel(Vector3(-12.2, 0, -33.0), RUST, true)
	for i in 4:
		tire(Vector3(15.4, i * 0.3, -29.0), 0.62, 0.3, true)
	# A chain hoist hangs from the middle rib.
	box("metal", Vector3(9.5, 9.1, -17.6), Vector3(0.24, 0.34, 11.0), YELLOW.darkened(0.2))
	bevel("metal", Vector3(9.5, 8.6, -15.0), Vector3(0.6, 0.6, 0.5), YELLOW.darkened(0.25), 0.05)
	rod("metal", Vector3(9.5, 8.3, -15.0), Vector3(9.5, 3.3, -15.0), 0.03, 0.03, RUST_DARK, 5)
	words("NO SMOKING", Vector3(-15.8, 4.2, -21.0), 0.8, RED, 90.0, 80.0)


func _radial_engine() -> void:
	for x: float in [-0.7, 0.7]:
		rod("metal", Vector3(x, 0.05, 0.6), Vector3(x * 0.5, 1.2, 0), 0.05, 0.05, YELLOW.darkened(0.2), 6)
		rod("metal", Vector3(x, 0.05, -0.6), Vector3(x * 0.5, 1.2, 0), 0.05, 0.05, YELLOW.darkened(0.2), 6)
		rod("metal", Vector3(x, 0.05, -0.7), Vector3(x, 0.05, 0.7), 0.05, 0.05, YELLOW.darkened(0.2), 6)
	_engine_face(Vector3(0, 1.35, 0.1))
	solid(Vector3(0, 0.95, 0), Vector3(1.5, 1.9, 1.4))


## Nine finned cylinders round a crankcase, facing +Z.
func _engine_face(middle: Vector3) -> void:
	rod("metal", middle - Vector3(0, 0, 0.35), middle + Vector3(0, 0, 0.32), 0.3, 0.24, STEEL.darkened(0.2), 12)
	rod("chrome", middle + Vector3(0, 0, 0.3), middle + Vector3(0, 0, 0.62), 0.09, 0.06, STEEL, 8)
	for i in 9:
		var out := Vector3(sin(TAU * i / 9.0), cos(TAU * i / 9.0), 0)
		rod("metal", middle + out * 0.24, middle + out * 0.62, 0.12, 0.12, DARK.lightened(0.12), 8)
		for k in 3:
			rod("metal", middle + out * (0.34 + k * 0.1), middle + out * (0.37 + k * 0.1), 0.15, 0.15, STEEL.darkened(0.25), 8)


# Tower

func _tower() -> void:
	const HALF := 3.0
	const HIGH := CATWALK - 0.2
	var pale := Color("BFB29D")
	# The shaft, with a plinth, corner ribs and one tall slot of windows on the south face.
	bevel("concrete", Vector3(0, 0.3, 0), Vector3(HALF * 2.0 + 0.5, 0.6, HALF * 2.0 + 0.5), pale.darkened(0.12), 0.06)
	box("concrete", Vector3(0, HIGH * 0.5, 0), Vector3(HALF * 2.0, HIGH, HALF * 2.0), pale)
	solid(Vector3(0, HIGH * 0.5, 0), Vector3(HALF * 2.0, HIGH, HALF * 2.0))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			box("concrete", Vector3(x * (HALF - 0.2), HIGH * 0.5, z * (HALF - 0.2)), Vector3(0.62, HIGH, 0.62), pale.lightened(0.05))
	for storey in 3:
		var y := 3.7 + storey * 3.0
		for face: float in [0.0, 90.0]:
			within(Vector3.ZERO, face, func() -> void:
				box("flat", Vector3(0, y, HALF), Vector3(1.9, 1.3, 0.12), pale.darkened(0.35))
				for i in 4:
					if (i + storey * 3 + int(face)) % 5 == 0:
						box("flat", Vector3(-0.42 + (i % 2) * 0.84, y - 0.28 + (i / 2) * 0.56, HALF + 0.05), Vector3(0.76, 0.5, 0.04), GLOOM)
					else:
						box("glass", Vector3(-0.42 + (i % 2) * 0.84, y - 0.28 + (i / 2) * 0.56, HALF + 0.05), Vector3(0.76, 0.5, 0.04), WINDOW)
				box("concrete", Vector3(0, y - 0.72, HALF + 0.08), Vector3(2.2, 0.12, 0.26), pale.lightened(0.06)))
	box("metal", Vector3(0.6, 1.05, HALF + 0.05), Vector3(1.05, 2.1, 0.1), OLIVE.darkened(0.1))
	box("concrete", Vector3(0.6, 2.35, HALF + 0.45), Vector3(1.7, 0.14, 0.9), pale)
	# Faded chequers under the lookout.
	for side in 4:
		within(Vector3.ZERO, side * 90.0, func() -> void:
			for i in 8:
				for k in 2:
					var tint := Color("B4573A") if (i + k) % 2 else CREAM
					quad("concrete", Vector3(-HALF - 0.03 + i * 0.7575, 11.2 + k * 0.76, HALF + 0.03), Vector3(-HALF - 0.03 + (i + 1) * 0.7575, 11.2 + k * 0.76, HALF + 0.03),
						Vector3(-HALF - 0.03 + (i + 1) * 0.7575, 11.96 + k * 0.76, HALF + 0.03), Vector3(-HALF - 0.03 + i * 0.7575, 11.96 + k * 0.76, HALF + 0.03), tint))
	words("RED MESA", Vector3(0, 10.62, HALF + 0.14), 0.7, DARK, 0.0, 240.0)
	_tower_stairs()
	_lookout(HALF)


func _tower_stairs() -> void:
	const RISE := CATWALK / 4.0
	const FAR := -2.0
	const NEAR_END := 3.0
	const OUTER := -5.10
	const INNER := -3.75
	var steel := Color("8B7F70")
	underfoot = "metal"
	for flight in 4:
		var y := RISE * flight
		var x := OUTER if flight % 2 == 0 else INNER
		var turn := 0.0 if flight % 2 == 0 else 180.0
		within(Vector3(x, y, NEAR_END if flight % 2 == 0 else FAR), turn, func() -> void:
			steps(Vector3.ZERO, RISE, NEAR_END - FAR, 1.2, "metal", steel)
			for side: float in [-0.62, 0.62]:
				turned("metal", Vector3(side, RISE * 0.5 - 0.08, (FAR - NEAR_END) * 0.5), Vector3(0.05, 0.24, 5.9), Vector3(rad_to_deg(atan2(RISE, NEAR_END - FAR)), 0, 0), RUST)
				railing([Vector3(side, 1.0, 0), Vector3(side, RISE + 1.0, FAR - NEAR_END)], steel.darkened(0.1), 0.95))
		# The landing it arrives at. The last one is part of the lookout.
		var top := y + RISE
		if flight == 3:
			continue
		var z := FAR - 0.7 if flight % 2 == 0 else NEAR_END + 0.7
		box("metal", Vector3(-4.42, top - 0.05, z), Vector3(2.62, 0.1, 1.4), steel, true)
		var end := z + (-0.7 if flight % 2 == 0 else 0.7)
		railing([Vector3(-5.72, top + 1.0, end), Vector3(-3.1, top + 1.0, end)], steel.darkened(0.1), 0.95)
		railing([Vector3(-5.72, top + 1.0, z - 0.7), Vector3(-5.72, top + 1.0, z + 0.7)], steel.darkened(0.1), 0.95)
	for z: float in [FAR - 1.35, NEAR_END + 1.35]:
		for x: float in [-5.75, -3.1]:
			var tall := CATWALK if z > 0.0 else RISE * 3.0
			box("metal", Vector3(x, tall * 0.5, z), Vector3(0.14, tall, 0.14), RUST)
			solid(Vector3(x, tall * 0.5, z), Vector3(0.14, tall, 0.14))
	for k in 4:
		var y := RISE * k + 0.2
		rod("metal", Vector3(-5.75, y, FAR - 1.35), Vector3(-5.75, y + RISE - 0.5, NEAR_END + 1.35), 0.03, 0.03, RUST, 5)
	underfoot = "dirt"


func _lookout(half: float) -> void:
	const OUT := 4.5
	var steel := Color("8B7F70")
	underfoot = "metal"
	# The walkway runs round three sides, and the stairs come up on the fourth.
	for part: Array in [[Vector3(-0.65, CATWALK - 0.06, 3.75), Vector3(10.3, 0.12, 1.5)], [Vector3(3.75, CATWALK - 0.06, 0), Vector3(1.5, 0.12, 6.0)], [Vector3(0.75, CATWALK - 0.06, -3.75), Vector3(7.5, 0.12, 1.5)]]:
		box("metal", part[0], part[1], steel, true)
	for side: float in [-2.4, 0.0, 2.4]:
		for spin: float in [0.0, 90.0, 180.0]:
			within(Vector3.ZERO, spin, func() -> void:
				rod("metal", Vector3(side, CATWALK - 1.5, half), Vector3(side, CATWALK - 0.12, OUT - 0.1), 0.05, 0.05, RUST, 5))
	var paint := YELLOW.darkened(0.15)
	railing([Vector3(-5.8, CATWALK + 1.05, 3.05), Vector3(-5.8, CATWALK + 1.05, OUT), Vector3(OUT, CATWALK + 1.05, OUT), Vector3(OUT, CATWALK + 1.05, -OUT), Vector3(-3.0, CATWALK + 1.05, -OUT), Vector3(-3.0, CATWALK + 1.05, -half)], paint, 1.05)
	railing([Vector3(-5.8, CATWALK + 1.05, 3.03), Vector3(-4.42, CATWALK + 1.05, 3.03)], paint, 1.05)
	underfoot = "dirt"
	# The cab: waist-high walls and glass that leans out, open at the south door.
	within(Vector3(0, CATWALK, 0), 0.0, func() -> void:
		const SILL := 1.0
		const HEAD := 2.65
		const LEAN := 0.38
		box("boards", Vector3(0, -0.06, 0), Vector3(half * 2.0, 0.16, half * 2.0), TIMBER.darkened(0.15), true)
		for side in 4:
			within(Vector3.ZERO, side * 90.0, func() -> void:
				var from := -half
				if side == 0:
					# The way in.
					from = 0.4
					_pier(-half, -0.75, 0.0, SILL, 0.16, "concrete", CREAM, Color.TRANSPARENT))
			var holes := side
			within(Vector3.ZERO, side * 90.0, func() -> void:
				var parts: Array = [[-half, -0.8], [0.4, half]] if holes == 0 else [[-half, half]]
				for part: Array in parts:
					var a: float = part[0]
					var b: float = part[1]
					box("concrete", Vector3((a + b) * 0.5, SILL * 0.5, half - 0.08), Vector3(b - a, SILL, 0.16), CREAM.darkened(0.05), true)
					var panes := roundi((b - a) / 1.25)
					for i in panes:
						var x0 := lerpf(a, b, float(i) / panes)
						var x1 := lerpf(a, b, float(i + 1) / panes)
						var spread := (half + LEAN) / half
						var low0 := Vector3(x0, SILL, half - 0.08)
						var low1 := Vector3(x1, SILL, half - 0.08)
						var high0 := Vector3(x0 * spread, HEAD, half + LEAN - 0.08)
						var high1 := Vector3(x1 * spread, HEAD, half + LEAN - 0.08)
						rod("metal", low0, high0, 0.05, 0.05, OLIVE.darkened(0.15), 5)
						rod("metal", low1, high1, 0.05, 0.05, OLIVE.darkened(0.15), 5)
						if (i + side * 2) % 5 != 3:
							quad("glass", low0, low1, high1, high0, WINDOW.lightened(0.05))
					solid_turned(Vector3((a + b) * 0.5, (SILL + HEAD) * 0.5, half + LEAN * 0.5 - 0.08), Vector3(b - a, HEAD - SILL + 0.1, 0.08), Vector3(rad_to_deg(atan2(LEAN, HEAD - SILL)), 0, 0)))
		bevel("concrete", Vector3(0, HEAD + 0.2, 0), Vector3(half * 2.0 + 1.9, 0.42, half * 2.0 + 1.9), CREAM, 0.06, true)
		box("sheet", Vector3(0, HEAD + 0.44, 0), Vector3(half * 2.0 + 1.3, 0.1, half * 2.0 + 1.3), RUST)
		bevel("metal", Vector3(1.2, HEAD + 0.85, -1.2), Vector3(1.4, 0.8, 1.2), OLIVE, 0.06)
		rod("metal", Vector3(-1.6, HEAD + 0.4, 1.4), Vector3(-1.6, HEAD + 4.6, 1.4), 0.05, 0.02, STEEL, 6)
		for k in 4:
			rod("metal", Vector3(-2.1 + k * 0.05, HEAD + 2.6 + k * 0.5, 1.4), Vector3(-1.1 - k * 0.05, HEAD + 2.6 + k * 0.5, 1.4), 0.015, 0.015, STEEL, 4)
		lathe("flat", Vector3(1.9, HEAD + 0.45, 1.9), [Vector2(0.28, 0), Vector2(0.28, 0.2), Vector2(0.22, 0.24), Vector2(0.24, 0.55), Vector2(0.0, 0.72)], RED, 12)
		close_up(func() -> void:
			# Desks under the glass, dead instruments, a swivel chair.
			for desk: Array in [[Vector3(0, 0, -half + 0.55), 0.0, 4.6], [Vector3(half - 0.55, 0, 0), -90.0, 3.4]]:
				within(desk[0], desk[1], func() -> void:
					bevel("metal", Vector3(0, 0.42, 0), Vector3(desk[2], 0.84, 0.72), OLIVE.darkened(0.12), 0.03, true)
					for i in floori(desk[2] / 0.75):
						var x: float = -desk[2] * 0.5 + 0.45 + i * 0.75
						bevel("metal", Vector3(x, 0.97, -0.1), Vector3(0.62, 0.28, 0.36), DARK.lightened(0.1), 0.02)
						rod("glass", Vector3(x - 0.13, 0.99, 0.07), Vector3(x - 0.13, 0.99, 0.09), 0.09, 0.09, Color("4C6A58"), 12)
						for k in 3:
							box("flat", Vector3(x + 0.08 + k * 0.08, 0.99, 0.085), Vector3(0.04, 0.08, 0.02), [RED, YELLOW, CREAM][k]))
			lathe("canvas", Vector3(-0.4, 0.46, -1.2), [Vector2(0.22, 0), Vector2(0.25, 0.04), Vector2(0.22, 0.1), Vector2(0.0, 0.11)], DARK, 10)
			rod("metal", Vector3(-0.4, 0.03, -1.2), Vector3(-0.4, 0.46, -1.2), 0.2, 0.035, STEEL, 8)))


# Radar

func _radar() -> void:
	bevel("concrete", Vector3(0, 0.35, 0), Vector3(6.4, 1.3, 6.4), CONCRETE, 0.08, true)
	taper("metal", Vector3(0, 1.0, 0), Vector2(3.4, 3.4), Vector2(2.1, 2.1), 3.2, OLIVE.lightened(0.05))
	solid(Vector3(0, 2.6, 0), Vector3(2.8, 3.2, 2.8))
	rod("metal", Vector3(0, 4.2, 0), Vector3(0, 5.0, 0), 1.25, 1.25, RUST, 16)
	for side: float in [-1.0, 1.0]:
		taper("metal", Vector3(side * 1.35, 4.9, 0), Vector2(0.4, 1.9), Vector2(0.4, 0.7), 2.6, OLIVE)
		rod("metal", Vector3(side * 1.1, 7.1, 0), Vector3(side * 1.7, 7.1, 0), 0.42, 0.42, RUST_DARK, 12)
	solid(Vector3(0, 5.9, 0), Vector3(3.2, 3.0, 1.8))
	within(Vector3(0, 0, 3.2), 0.0, func() -> void:
		box("metal", Vector3(1.9, 1.35, 0.1), Vector3(1.6, 0.9, 0.7), OLIVE.darkened(0.2)))
	# The dish has stopped looking up and to the south-west, where the light catches it.
	var frame := Basis.looking_at(Vector3(0.62, -0.50, -0.60).normalized())  # -Z is the back.
	framed(Transform3D(frame, Vector3(0, 7.1, 0)), func() -> void:
		const RIM := 6.2
		const DEEP := 1.7
		const SECTORS := 24
		const HOOPS := 5
		for h in HOOPS:
			var r0 := RIM * h / HOOPS
			var r1 := RIM * (h + 1) / HOOPS
			for i in SECTORS:
				if h == HOOPS - 1 and i in [3, 4, 15] or h == HOOPS - 2 and i == 4:
					continue
				var t0 := TAU * i / SECTORS
				var t1 := TAU * (i + 1) / SECTORS
				var z0 := 0.9 + DEEP * (r0 / RIM) ** 2
				var z1 := 0.9 + DEEP * (r1 / RIM) ** 2
				var dice := fposmod(sin(i * 12.9 + h * 78.2) * 4375.0, 1.0)
				var tint := Color("CDC4B2").lerp(RUST, 0.5 * dice ** 3)
				var a := Vector3(cos(t0) * r0, sin(t0) * r0, z0)
				var b := Vector3(cos(t0) * r1, sin(t0) * r1, z1)
				var c := Vector3(cos(t1) * r1, sin(t1) * r1, z1)
				var d := Vector3(cos(t1) * r0, sin(t1) * r0, z0)
				quad("metal", a, b, c, d, tint)
				var back := Vector3(0, 0, -0.05)
				quad("metal", b + back, a + back, d + back, c + back, tint.darkened(0.3))
		for i in 12:
			var turn := TAU * i / 12.0
			var way := Vector3(cos(turn), sin(turn), 0)
			rod("metal", way * 0.8 + Vector3(0, 0, 0.2), way * RIM + Vector3(0, 0, 2.5), 0.06, 0.05, RUST, 5)
			var next := Vector3(cos(TAU * (i + 1) / 12.0), sin(TAU * (i + 1) / 12.0), 0)
			rod("metal", way * RIM * 0.6 + Vector3(0, 0, 1.38), next * RIM * 0.6 + Vector3(0, 0, 1.38), 0.05, 0.05, RUST, 5)
			rod("metal", way * RIM + Vector3(0, 0, 2.56), next * RIM + Vector3(0, 0, 2.56), 0.06, 0.06, RUST, 5)
		rod("metal", Vector3(0, 0, -0.9), Vector3(0, 0, 0.95), 0.85, 0.9, OLIVE.darkened(0.1), 14)
		bevel("metal", Vector3(0, 0, -1.5), Vector3(1.7, 1.2, 1.3), RUST.darkened(0.1), 0.06)
		for i in 3:
			var turn := TAU * i / 3.0 + 0.5
			rod("metal", Vector3(cos(turn) * 4.4, sin(turn) * 4.4, 1.8), Vector3(cos(turn) * 0.2, sin(turn) * 0.2, 5.6), 0.05, 0.04, STEEL.darkened(0.2), 5)
		rod("metal", Vector3(0, 0, 5.2), Vector3(0, 0, 6.1), 0.22, 0.34, RUST, 10)
		var cup := CylinderShape3D.new()
		cup.radius = RIM
		cup.height = 1.4
		add_solid(cup, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 1.8))))
	# A machine hut and its cable run.
	within(Vector3(9.5, 0, -3.0), 8.0, func() -> void:
		bevel("concrete", Vector3(0, 1.4, 0), Vector3(4.6, 2.8, 3.6), Color("B5A58D"), 0.05, true)
		box("concrete", Vector3(0, 2.9, 0), Vector3(5.2, 0.22, 4.2), CONCRETE.lightened(0.05), true)
		box("metal", Vector3(-1.0, 1.05, 1.82), Vector3(1.0, 2.1, 0.08), OLIVE)
		box("flat", Vector3(1.1, 1.6, 1.82), Vector3(1.2, 0.7, 0.06), GLOOM)
		for i in 5:
			box("metal", Vector3(1.1, 1.32 + i * 0.14, 1.86), Vector3(1.2, 0.04, 0.05), RUST))
	wire("flat", [Vector3(3.2, 0.3, -1.0), Vector3(5.2, 0.05, -2.6), Vector3(7.2, 0.3, -3.0)], 0.07, DARK, 6)


# The way in

## Faces the road, so +Z is north.
func _gate() -> void:
	# A guard hut, a raised pole, and sandbags that make a driver slow down.
	within(Vector3(-6.6, 0, -1.6), 0.0, func() -> void:
		box("concrete", Vector3(0, 0.0, 0), Vector3(2.9, 0.16, 2.9), CONCRETE, true)
		wall(Vector3(-1.2, 0.08, 1.2), Vector3(1.2, 0.08, 1.2), 2.4, OLIVE.lightened(0.12), [[0.4, 2.0, 1.0, 2.0, "glass", CREAM]], "boards", 0.12)
		wall(Vector3(1.2, 0.08, 1.2), Vector3(1.2, 0.08, -1.2), 2.4, OLIVE.lightened(0.12), [[0.7, 1.7, 0.0, 2.1, "", CREAM]], "boards", 0.12)
		wall(Vector3(1.2, 0.08, -1.2), Vector3(-1.2, 0.08, -1.2), 2.4, OLIVE.lightened(0.12), [], "boards", 0.12)
		wall(Vector3(-1.2, 0.08, -1.2), Vector3(-1.2, 0.08, 1.2), 2.4, OLIVE.lightened(0.12), [[0.4, 2.0, 1.0, 2.0, "glass", CREAM]], "boards", 0.12)
		taper("sheet", Vector3(0, 2.48, 0), Vector2(3.2, 3.2), Vector2(0.4, 0.4), 0.8, RUST)
		solid(Vector3(0, 2.6, 0), Vector3(3.0, 0.24, 3.0)))
	within(Vector3(-4.7, 0, 0.6), 0.0, func() -> void:
		bevel("metal", Vector3(0, 0.55, 0), Vector3(0.4, 1.1, 0.4), YELLOW.darkened(0.1), 0.04, true)
		framed(Transform3D(Basis(Vector3.BACK, deg_to_rad(66)), Vector3(0, 1.05, 0)), func() -> void:
			for i in 8:
				box("metal", Vector3(0.45 + i * 0.95, 0, 0), Vector3(0.95, 0.12, 0.08), RED if i % 2 else CREAM)
			box("metal", Vector3(-0.6, 0, 0), Vector3(0.7, 0.36, 0.3), CONCRETE.darkened(0.2))))
	for hand: float in [-1.0, 1.0]:
		# Sandbagged positions either side, curved round to face the road.
		for i in 5:
			var turn := deg_to_rad(-64.0 + i * 32.0)
			within(Vector3(hand * 11.4 + sin(turn) * 3.1, 0, 1.6 + cos(turn) * 3.1), rad_to_deg(turn), func() -> void: sandbags(1.85, 7 if i != 2 else 6))
		within(Vector3(hand * 6.0, 0, 6.6), 0.0, func() -> void: sandbags(3.4, 4))
		# Gate leaves, one of them off its hinge.
		var leaf := Transform3D(Basis.from_euler(Vector3(0, deg_to_rad(hand * 74.0), 0.0 if hand > 0.0 else deg_to_rad(5.0))), Vector3(hand * 5.2, 0, 0.0))
		framed(leaf, func() -> void:
			var x := hand * 2.3
			for y: float in [0.15, 1.2, 2.25]:
				box("metal", Vector3(x, y, 0), Vector3(4.5, 0.07, 0.07), STEEL.darkened(0.1))
			for i in 4:
				box("metal", Vector3(hand * (0.05 + i * 1.5), 1.2, 0), Vector3(0.07, 2.15, 0.07), STEEL.darkened(0.1))
			for i in 11:
				for lean: float in [-1.0, 1.0]:
					var a := Vector3(hand * clampf(0.2 + i * 0.42 + lean * 0.5, 0.05, 4.5), 0.18, 0)
					var b := Vector3(hand * clampf(0.2 + i * 0.42 - lean * 0.5, 0.05, 4.5), 2.22, 0)
					var side := Vector3(0.007, 0, 0)
					sheet("flat", a - side, a + side, b + side, b - side, Color("8D8B80"))
			solid(Vector3(x, 1.2, 0), Vector3(4.5, 2.2, 0.1)))
		box("concrete", Vector3(hand * 5.4, 1.45, 0), Vector3(0.5, 2.9, 0.5), CONCRETE, true)
	within(Vector3(8.6, 0, 7.6), 0.0, func() -> void:
		plate(Vector2(3.6, 1.7), 0.9, Color("D8CDB3"), RED.darkened(0.1), 2)
		words("RED MESA\nAUXILIARY AIRFIELD", Vector3(0, 2.05, 0.03), 0.36, DARK, 0.0, 150.0)
		words("RESTRICTED AREA", Vector3(0, 1.22, 0.03), 0.34, RED, 0.0, 150.0))
	within(Vector3(12.6, 0, -1.4), 60.0, func() -> void: barrel(Vector3.ZERO, OLIVE))
	barrel(Vector3(10.6, 0, -1.0), RUST)
	crate(Vector3(-11.6, 0, 0.4), Vector3(1.0, 0.7, 0.8), 22.0, OLIVE)
	crate(Vector3(-11.4, 0.7, 0.4), Vector3(0.8, 0.5, 0.6), 8.0, OLIVE.darkened(0.1))


func _perimeter() -> void:
	var y := -0.06
	var z := GATE.z
	fence(Vector3(FENCE_WEST, y, z), Vector3(54.4, y, z), -1.0)
	fence(Vector3(65.6, y, z), Vector3(FENCE_EAST, y, z), -1.0)
	fence(Vector3(FENCE_WEST, y, 52), Vector3(FENCE_WEST, y, z), -1.0)
	fence(Vector3(FENCE_EAST, y, z), Vector3(FENCE_EAST, y, 52), -1.0)
	for x: float in [-6.0, 24.0, 96.0, 140.0, 182.0]:
		within(Vector3(x, 1.5, z - 0.08), 180.0, func() -> void:
			box("metal", Vector3.ZERO, Vector3(1.0, 0.62, 0.02), CREAM)
			words("NO TRESPASSING", Vector3(0, 0.12, 0.015), 0.105, RED, 0.0, 60.0)
			words("U.S. GOVERNMENT\nPROPERTY", Vector3(0, -0.12, 0.015), 0.09, DARK, 0.0, 60.0))


# Aircraft and stores

static func _aerofoil(z: float, front: float, chord: float, y: float, thick: float) -> PackedVector3Array:
	var loop := PackedVector3Array()
	for spot: Vector2 in [Vector2(0, 0), Vector2(0.06, 0.42), Vector2(0.28, 0.62), Vector2(0.62, 0.4), Vector2(1, 0.03), Vector2(0.62, -0.26), Vector2(0.28, -0.38), Vector2(0.06, -0.28)]:
		loop.append(Vector3(front - spot.x * chord, y + spot.y * thick, z))
	return loop


## A twin-engined tail-dragger that will not fly again. Its nose points to +X.
func _transport() -> void:
	const NOSE_UP := 9.5
	var metal := Color("A8A496")
	for side: float in [-1.0, 1.0]:
		within(Vector3(2.6, 0, side * 2.9), 90.0, func() -> void: tire(Vector3.ZERO, 0.62, 0.36))
		for x: float in [-0.25, 0.25]:
			rod("metal", Vector3(2.6 + x, 0.6, side * 2.9), Vector3(2.3 + x, 2.6, side * 2.9), 0.07, 0.07, STEEL.darkened(0.2), 6)
		solid(Vector3(2.5, 1.2, side * 2.9), Vector3(1.0, 2.4, 0.5))
	within(Vector3(-9.6, 0, 0), 90.0, func() -> void: tire(Vector3.ZERO, 0.3, 0.2))
	framed(Transform3D(Basis(Vector3.BACK, deg_to_rad(NOSE_UP)), Vector3(2.3, 3.3, 0)), func() -> void:
		var hull_rings: Array[PackedVector3Array] = []
		for cut: Array in [[6.3, -0.35, 0.18, 0.18], [6.05, -0.3, 0.55, 0.55], [5.3, -0.18, 0.95, 0.92], [4.2, 0.0, 1.18, 1.2], [2.6, 0.08, 1.25, 1.32], [-1.0, 0.08, 1.25, 1.32], [-4.5, 0.12, 1.2, 1.25], [-7.5, 0.35, 0.9, 0.95], [-10.5, 0.7, 0.5, 0.6], [-12.4, 0.95, 0.18, 0.3]]:
			hull_rings.append(oval(cut[0], cut[1], cut[2], cut[3], 2.2, 18))
		loft("metal", hull_rings, metal, true, 0.28)
		solid(Vector3(0.5, 0.05, 0), Vector3(11.0, 2.4, 2.3))
		solid(Vector3(-8.6, 0.5, 0), Vector3(7.0, 1.4, 1.2))
		# Cockpit glass, cabin windows, an open door and an olive band.
		for side: float in [-1.0, 1.0]:
			quad("glass", Vector3(5.05, 0.62, 0.06) if side > 0.0 else Vector3(4.1, 0.82, -1.04), Vector3(4.1, 0.82, 1.04) if side > 0.0 else Vector3(5.05, 0.62, -0.06),
				Vector3(3.85, 1.26, 0.74) if side > 0.0 else Vector3(4.55, 1.12, -0.05), Vector3(4.55, 1.12, 0.05) if side > 0.0 else Vector3(3.85, 1.26, -0.74), WINDOW.darkened(0.4))
			for i in 7:
				rod("glass", Vector3(2.2 - i * 0.95, 0.42, side * 1.15), Vector3(2.2 - i * 0.95, 0.42, side * 1.25), 0.2, 0.2, WINDOW.darkened(0.35), 10)
		box("flat", Vector3(-5.2, 0.05, 1.14), Vector3(1.3, 1.7, 0.12), GLOOM)
		words("RM · 47", Vector3(-2.2, -0.35, 1.29), 0.62, OLIVE.darkened(0.3), 0.0, 160.0)
		# Wings, engines, tail.
		for side: float in [-1.0, 1.0]:
			var wing: Array[PackedVector3Array] = [
				_aerofoil(side * 1.0, 2.2, 4.4, -0.75, 0.75), _aerofoil(side * 4.6, 2.0, 4.1, -0.65, 0.62), _aerofoil(side * 10.5, 0.7, 2.6, -0.1, 0.36), _aerofoil(side * 13.6, -0.1, 1.5, 0.2, 0.18), _aerofoil(side * 14.2, -0.5, 0.7, 0.26, 0.05)]
			loft("metal", wing, metal.lightened(0.04), true, 0.22)
			solid_turned(Vector3(0.0, -0.45, side * 5.5), Vector3(3.6, 0.36, 9.6), Vector3(-side * 4.0, 0, 0))
			var pod: Array[PackedVector3Array] = []
			for cut: Array in [[3.9, 0.72], [3.75, 0.82], [2.9, 0.84], [1.6, 0.7], [-0.2, 0.34], [-1.0, 0.08]]:
				var loop := oval(cut[0], -0.45, cut[1], cut[1], 2.0, 16)
				for i in loop.size():
					loop[i].z += side * 2.9
				pod.append(loop)
			loft("metal", pod, metal.darkened(0.08), side < 0.0, 0.35)
			solid(Vector3(2.4, -0.45, side * 2.9), Vector3(3.0, 1.5, 1.5))
			if side > 0.0:
				rod("flat", Vector3(3.5, -0.45, 2.9), Vector3(3.55, -0.45, 2.9), 0.74, 0.74, GLOOM, 16)
				framed(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(3.62, -0.45, 2.9)), func() -> void: _engine_face(Vector3.ZERO))
				for i in 3:
					var turn := TAU * i / 3.0 + 0.35
					var out := Vector3(0, cos(turn), sin(turn))
					var tip := out * 1.75 + (Vector3(-0.35, 0, 0) if i == 1 else Vector3.ZERO)
					var hub := Vector3(4.22, -0.45, 2.9)
					rod("metal", hub + out * 0.1, hub + tip, 0.11, 0.05, DARK, 5)
					rod("metal", hub + tip * 0.86, hub + tip, 0.075, 0.05, YELLOW, 5)
			else:
				rod("flat", Vector3(3.86, -0.45, -2.9), Vector3(3.93, -0.45, -2.9), 0.66, 0.6, GLOOM, 16)
			loft("metal", [_aerofoil(side * 0.3, -9.6, 2.2, 0.9, 0.24), _aerofoil(side * 3.6, -10.2, 1.5, 0.98, 0.14), _aerofoil(side * 4.0, -10.6, 0.7, 1.0, 0.05)] as Array[PackedVector3Array], metal, true, 0.2)
		var fin: Array[PackedVector3Array] = []
		for cut: Array in [[0.9, -8.0, 4.4, 0.24], [2.0, -9.8, 2.6, 0.2], [3.4, -10.5, 1.8, 0.14], [3.8, -10.9, 0.9, 0.05]]:
			var loop := PackedVector3Array()
			for p in _aerofoil(0.0, cut[1], cut[2], 0.0, cut[3]):
				loop.append(Vector3(p.x, cut[0], p.y))
			fin.append(loop)
		loft("metal", fin, metal.lerp(OLIVE, 0.35), true, 0.2)
		solid(Vector3(-10.6, 2.4, 0), Vector3(2.6, 2.8, 0.3)))
	close_up(func() -> void:
		crate(Vector3(-4.6, 0, 3.2), Vector3(1.2, 0.9, 0.9), 12.0, OLIVE)
		crate(Vector3(-6.2, 0, 3.9), Vector3(1.0, 0.7, 1.0), -20.0, TIMBER)
		barrel(Vector3(4.0, 0, 4.6), RUST, true)
		barrel(Vector3(0.6, 0, 4.4), OLIVE))


## A half-round barracks hut, boarded up.
func _hut(which: int) -> void:
	const WIDE := 4.2
	const LONG := 17.0
	var tint := OLIVE.lerp(SKIN, 0.45)
	box("concrete", Vector3(0, 0.0, -LONG * 0.5), Vector3(WIDE * 2.0 + 0.6, 0.3, LONG + 0.8), CONCRETE, true)
	for i in 12:
		var t0 := PI * i / 12.0
		var t1 := PI * (i + 1) / 12.0
		var a := Vector2(cos(t0), sin(t0)) * WIDE
		var b := Vector2(cos(t1), sin(t1)) * WIDE
		for bay in 5:
			var z0 := -LONG * bay / 5.0
			var z1 := -LONG * (bay + 1) / 5.0
			var dice := fposmod(sin(i * 7.9 + bay * 31.7 + which * 5.0) * 975.0, 1.0)
			quad("sheet", Vector3(a.x, a.y, z0), Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(b.x, b.y, z0), tint.lerp(RUST, dice * dice * 0.6))
		for end: float in [-0.25, -LONG + 0.25]:
			var m := Vector3(0, 0.1, end)
			if end > -1.0:
				quad("boards", m, Vector3(a.x, a.y, end), Vector3(b.x, b.y, end), m, CREAM.darkened(0.12))
			else:
				quad("boards", m, Vector3(b.x, b.y, end), Vector3(a.x, a.y, end), m, CREAM.darkened(0.12))
	for side: float in [-1.0, 1.0]:
		solid(Vector3(side * WIDE * 0.75, WIDE * 0.32, -LONG * 0.5), Vector3(WIDE * 0.42, WIDE * 0.64, LONG))
	solid(Vector3(0, WIDE * 0.45, -LONG * 0.5), Vector3(WIDE * 1.2, WIDE * 0.92, LONG))
	within(Vector3(0, 0.12, -0.2), 0.0, func() -> void:
		_fill([-0.55, 0.55, 0.0, 2.1, "door", OLIVE.darkened(0.1)], 0.16)
		for x: float in [-2.1, 2.1]:
			_fill([x - 0.6, x + 0.6, 1.0, 1.95, "board" if x < 0.0 else "glass", CREAM], 0.16))
	words("BARRACKS %d" % (which + 1), Vector3(0, 2.9, -0.1), 0.42, DARK, 0.0, 90.0)


func _fuel_store() -> void:
	within(Vector3(196, land_height.call(196, 78), 78), 90.0, func() -> void:
		for i in 2:
			within(Vector3(i * 5.0 - 2.5, 0, 0), 0.0, func() -> void:
				var shell: Array[PackedVector3Array] = []
				for cut: Array in [[-4.6, 0.3], [-4.45, 1.05], [-4.0, 1.42], [-2.0, 1.45], [0.0, 1.45], [2.0, 1.45], [4.0, 1.42], [4.45, 1.05], [4.6, 0.3]]:
					var loop := PackedVector3Array()
					for k in 18:
						var turn := TAU * k / 18.0
						loop.append(Vector3(cos(turn) * cut[1], 2.5 + sin(turn) * cut[1], cut[0]))
					shell.append(loop)
				loft("metal", shell, Color("C9BDA6"), true, 0.45)
				for z: float in [-2.8, 2.8]:
					taper("concrete", Vector3(0, 0, z), Vector2(2.6, 0.6), Vector2(2.2, 0.5), 1.4, CONCRETE)
					box("metal", Vector3(0, 2.5, z), Vector3(0.2, 3.0, 0.14), RUST)
				solid(Vector3(0, 2.0, 0), Vector3(2.7, 4.0, 9.0))
				words("FLAMMABLE", Vector3(-1.5, 2.6, 0), 0.62, RED, -90.0, 170.0))
		for x: float in [-6.0, 0.0, 6.0]:
			within(Vector3(x, 0, 6.6), 0.0, barrier))


func _field_things() -> void:
	# Lights along both edges of the runway, most of them knocked about.
	close_up(func() -> void:
		for i in 14:
			for z: float in [133.6, 166.4]:
				var x := -45.0 + i * 28.0
				if (i * 3 + int(z)) % 7 == 0:
					continue
				within(Vector3(x, -0.08, z), 0.0, func() -> void:
					rod("metal", Vector3.ZERO, Vector3(0.03, 0.42, 0), 0.05, 0.04, YELLOW.darkened(0.1), 6)
					lathe("flat", Vector3(0.03, 0.42, 0), [Vector2(0.10, 0), Vector2(0.09, 0.12), Vector2(0.0, 0.18)], Color("B7C6C0"), 8)))
	# Windsock, faded and torn.
	within(Vector3(96, -0.06, 122.5), 0.0, func() -> void:
		rod("metal", Vector3.ZERO, Vector3(0, 7.2, 0), 0.09, 0.05, CREAM, 8)
		column(Vector3.ZERO, 0.12, 7.0)
		for i in 5:
			var r0 := 0.46 - i * 0.06
			var r1 := 0.46 - (i + 1) * 0.06
			for k in 10:
				var t0 := TAU * k / 10.0
				var t1 := TAU * (k + 1) / 10.0
				var x0 := 0.15 + i * 0.68
				var x1 := x0 + 0.68
				var sag0 := 7.0 - 0.05 * i * i
				var sag1 := 7.0 - 0.05 * (i + 1) * (i + 1)
				sheet("canvas", Vector3(x0, sag0 + sin(t0) * r0, cos(t0) * r0), Vector3(x1, sag1 + sin(t0) * r1, cos(t0) * r1), Vector3(x1, sag1 + sin(t1) * r1, cos(t1) * r1), Vector3(x0, sag0 + sin(t1) * r0, cos(t1) * r0), Color("C4693C") if i % 2 == 0 else CREAM))
	# Concrete barriers across the far taxiway link, and a wreck beside the runway.
	for i in 3:
		within(Vector3(144.0 + i * 3.6, 0.03, 121.5 + 0.7 * (i % 2)), 6.0 * sin(i * 4.0), barrier)
	within(Vector3(238, land_height.call(238, 120), 120.5), 158.0, army_truck)
	within(Vector3(88, 0.03, 70), -38.0, jeep)
	for one: Array in [[96.5, 61.0, 0], [97.3, 60.6, 1], [96.9, 61.8, 0], [143.5, 60.5, 1], [144.3, 60.9, 0]]:
		barrel(Vector3(one[0], 0.03, one[1]), RUST if one[2] else OLIVE)
	for i in 3:
		within(Vector3(16.5, 0.03, 60.0 + i * 3.4), 90.0, func() -> void: sandbags(3.2, 4))
