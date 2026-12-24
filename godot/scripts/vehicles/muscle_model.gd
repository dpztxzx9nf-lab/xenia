extends "res://scripts/vehicles/vehicle_model.gd"
## The muscle car: a low, wide two-door fastback with a long hood, a scoop and two exhausts.

const LOOKS := {
	"town_patrol": {
		"body": Color("D9202E"), "deep": Color("A01420"), "stripe": Color("FFF4D6"), "seat": Color("35333D"), "seat_deep": Color("24232B"),
		"rim": Color("D5DAE0"), "spoke": Color("5A6070"), "cap": Color("D9202E"),
	},
	"mountain_trail": {
		"body": Color("1F6B4A"), "deep": Color("154B34"), "stripe": Color("F2C14A"), "seat": Color("A8703E"), "seat_deep": Color("80522B"),
		"rim": Color("F2C14A"), "spoke": Color("8A6A1E"), "cap": Color("2B2A33"),
	},
	"desert_baja": {
		"body": Color("F07A1A"), "deep": Color("B85710"), "stripe": Color("2B2A33"), "seat": Color("FFF0D2"), "seat_deep": Color("D9C49C"),
		"rim": Color("3A3944"), "spoke": Color("A7AFBA"), "cap": Color("F07A1A"),
	},
	"harbor_utility": {
		"body": Color("1597A8"), "deep": Color("0F6C79"), "stripe": Color("FFF4D6"), "seat": Color("FFF4D6"), "seat_deep": Color("D8CDAE"),
		"rim": Color("E8EEF2"), "spoke": Color("6D7A86"), "cap": Color("1E3F68"),
	},
}
const ARCHES: Array[Vector3] = [Vector3(-1.30, 0.36, 0.43), Vector3(1.32, 0.36, 0.44)]
const LOW := 0.21
## The plan and the shoulder line: narrow at the doors, wide over the rear wheels.
const HALF := [[-2.18, 0.80], [-1.90, 0.89], [-1.30, 0.945], [-0.60, 0.905], [0.10, 0.895], [0.75, 0.93], [1.32, 0.970], [1.85, 0.94], [2.18, 0.87]]
const SHOULDER := [[-2.18, 0.69], [-1.95, 0.77], [-1.30, 0.855], [-0.65, 0.845], [0.10, 0.830], [0.75, 0.885], [1.32, 0.950], [1.80, 0.945], [2.18, 0.925]]
## The roof runs into the tail in one line. [z, half width, height, crown, thickness]
const ROOF := [[-0.17, 0.57, 1.345, 0.012, 0.030], [-0.10, 0.625, 1.370, 0.025, 0.045], [0.25, 0.645, 1.385, 0.035, 0.050], [0.58, 0.645, 1.360, 0.040, 0.050], [0.90, 0.655, 1.275, 0.045, 0.050], [1.30, 0.680, 1.125, 0.045, 0.050], [1.72, 0.715, 0.985, 0.030, 0.050]]

var _hood: Array = []


func looks() -> Dictionary:
	return LOOKS


func _lay_out() -> void:
	_seat_at(Vector2(0.24, -0.63), 0.48)
	cockpit = Transform3D(Basis(Vector3.RIGHT, 0.05), Vector3(0, -0.325, -0.15))
	lamps = [Vector3(-0.63, 0.545, -2.245), Vector3(0.63, 0.545, -2.245)]
	tail_at = Vector3(0, 0.30, 2.75)
	arm_from = Vector3(0.42, 0.32, 0.0)
	spring_from = Vector3(0.56, 0.70, 0.04)
	knuckle_in = 0.12


func _out(z: float, y: float) -> float:
	var top := _along(SHOULDER, z)
	var x := _along(HALF, z)
	x -= 0.085 * pow(clampf((y - 0.60) / (top - 0.60), 0.0, 1.0), 2.2)
	x -= 0.070 * pow(clampf((0.46 - y) / 0.26, 0.0, 1.0), 1.6)
	# A sharp line from the front wheel to the tail, hollow underneath it.
	x -= 0.022 * exp(-pow((y - 0.52) / 0.07, 2.0)) * smoothstep(-1.0, -0.6, z) * (1.0 - smoothstep(0.65, 0.95, z))
	for arch in ARCHES:
		x += 0.028 * (1.0 - smoothstep(0.0, 0.11, Vector2(z - arch.x, y - arch.y).length() - arch.z))
	return x


func _panel(kit: Shapes, from: float, to: float, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		kit.side(side, Shapes.stops(from, to, ARCHES), func(z: float) -> float: return Shapes.over_arches(z, LOW, ARCHES), func(z: float) -> float: return _along(SHOULDER, z), _out, 0.05, color)


func _draw_body(kit: Shapes) -> void:
	_hood.clear()
	for z: float in [-2.16, -2.05, -1.9, -1.7, -1.5, -1.3, -1.1, -0.9, -0.64]:
		var edge := _along(SHOULDER, z)
		_hood.append([z, _out(z, edge) - 0.004, edge, 0.055 * smoothstep(-2.2, -1.7, z), 0.09])
	_panel(kit, -2.16, -0.625, _look["body"])
	_panel(kit, -0.612, 0.640, _look["body"])
	_panel(kit, 0.653, 2.16, _look["body"])
	_nose(kit)
	_cabin(kit)
	_tail_end(kit)
	_draw_cockpit(kit)
	kit.box(Vector3(0, 0.71, -0.60), Vector3(1.58, 0.17, 0.18), TRIM, Basis.IDENTITY, 0.03)


func _nose(kit: Shapes) -> void:
	var paint: Color = _look["body"]
	kit.deck(_hood, paint)
	kit.shell(Transform3D.IDENTITY, [[-2.255, 0.66, 0.13, 0.500], [-2.225, 0.77, 0.185, 0.495], [-2.10, 0.835, 0.235, 0.485], [-1.80, 0.85, 0.260, 0.480]], paint, 6.0)
	# One wide black mouth with the lamps inside it.
	kit.box(Vector3(0, 0.545, -2.245), Vector3(1.52, 0.205, 0.05), FRAME, Basis.IDENTITY, 0.02)
	for i in 3:
		kit.box(Vector3(0, 0.50 + i * 0.045, -2.274), Vector3(0.86, 0.012, 0.012), TRIM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.545, -2.280), Vector3(0.15, 0.07, 0.016), _look["stripe"], Basis.IDENTITY, 0.0)
	for lamp in lamps:
		for x: float in [0.0, -signf(lamp.x) * 0.175]:
			kit.shell(Transform3D(Basis.IDENTITY, lamp + Vector3(x, 0, -0.018)), [[0.02, 0.078, 0.078], [-0.024, 0.078, 0.078], [-0.026, 0.060, 0.060]], METAL, 2.0)
	kit.shell(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.375, -2.245)), [[-0.80, 0.025, 0.02], [-0.76, 0.040, 0.034], [0.76, 0.040, 0.034], [0.80, 0.025, 0.02]], METAL, 4.0)
	kit.box(Vector3(0, 0.225, -2.08), Vector3(1.62, 0.045, 0.40), FRAME, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.50, -1.32), Vector3(1.10, 0.50, 1.00), FRAME, Basis.IDENTITY, 0.02)
	# The scoop: a raised pod breathing through a black slot.
	kit.shell(Transform3D.IDENTITY, [[-1.42, 0.24, 0.030, 0.915], [-1.38, 0.275, 0.070, 0.925], [-1.05, 0.265, 0.062, 0.925], [-0.80, 0.22, 0.020, 0.910]], _look["deep"], 5.0)
	kit.box(Vector3(0, 0.945, -1.418), Vector3(0.44, 0.060, 0.02), FRAME, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		_band(kit, _hood, side * 0.30 - 0.05, side * 0.30 + 0.05, _look["stripe"])
		for i in 3:
			kit.box(Vector3(side * 0.56, 0.905, -1.28 + i * 0.10), Vector3(0.20, 0.018, 0.035), FRAME, Basis(Vector3.RIGHT, 0.25), 0.0)


func _cabin(kit: Shapes) -> void:
	var paint: Color = _look["body"]
	kit.deck(ROOF, paint)
	for side: float in [-1.0, 1.0]:
		_band(kit, ROOF, side * 0.30 - 0.05, side * 0.30 + 0.05, _look["stripe"])
		kit.pipe([Vector3(side * 0.815, 0.835, -0.70), Vector3(side * 0.595, 1.350, -0.13)], 0.030, paint)
		kit.pipe([Vector3(side * 0.61, 1.362, -0.13), Vector3(side * 0.640, 1.378, 0.25), Vector3(side * 0.640, 1.352, 0.60)], 0.026, paint)
		# The sail behind the door joins the roof to the haunch.
		var low := func(z: float) -> float: return _along(SHOULDER, z) - 0.03
		var high := func(z: float) -> float: return maxf(_along(SHOULDER, z) - 0.01, _along(ROOF.map(func(stop: Array) -> Array: return [stop[0], stop[2] - 0.012]), z))
		var out := func(z: float, y: float) -> float:
			var a: float = low.call(z)
			var b: float = high.call(z)
			var inner := _along(ROOF.map(func(stop: Array) -> Array: return [stop[0], stop[1]]), z)
			return lerpf(_out(z, a) - 0.02, inner, clampf((y - a) / maxf(b - a, 0.03), 0.0, 1.0))
		kit.side(side, Shapes.stops(0.56, 1.72), low, high, out, 0.045, paint)
		for i in 3:
			# Gills in the sail.
			var z := 0.80 + i * 0.09
			kit.box(Vector3(side * (float(out.call(z, 1.06)) + 0.004), 1.06, z), Vector3(0.02, 0.15 - i * 0.02, 0.030), FRAME, Basis(Vector3.BACK, side * 0.45), 0.0)
		kit.box(Vector3(side * 0.865, 0.72, 0.46), Vector3(0.03, 0.026, 0.14), METAL, Basis.IDENTITY, 0.008)
		kit.box(Vector3(side * 0.835, LOW + 0.015, 0.0), Vector3(0.09, 0.07, 1.64), FRAME, Basis.IDENTITY, 0.02)
		kit.tube(Vector3(side * 0.84, 0.84, -0.44), Vector3(side * 0.95, 0.90, -0.46), 0.014, FRAME)
		kit.shell(Transform3D(Basis.IDENTITY, Vector3(side * 0.985, 0.925, -0.46)), [[-0.06, 0.03, 0.02], [-0.03, 0.085, 0.050], [0.04, 0.085, 0.050]], paint, 4.0)
	# Louvres over the back window.
	for i in 6:
		var z := 0.70 + i * 0.13
		var y := _along(ROOF.map(func(stop: Array) -> Array: return [stop[0], stop[2] + stop[3]]), z)
		kit.box(Vector3(0, y + 0.012, z), Vector3(0.98 - i * 0.02, 0.018, 0.105), FRAME, Basis(Vector3.RIGHT, 0.16), 0.0)
	kit.deck([[-0.76, 0.80, 0.832, 0.045, 0.04], [-0.62, 0.80, 0.838, 0.045, 0.04]], FRAME)
	kit.box(Vector3(0, 0.225, -0.05), Vector3(1.62, 0.05, 1.90), TRIM, Basis.IDENTITY, 0.015)
	kit.box(Vector3(0, 0.52, -0.94), Vector3(1.50, 0.56, 0.04), TRIM, Basis.IDENTITY, 0.015)
	kit.box(Vector3(0, 0.62, 0.80), Vector3(1.52, 0.80, 0.05), TRIM, Basis(Vector3.RIGHT, 0.25), 0.015)


func _tail_end(kit: Shapes) -> void:
	var paint: Color = _look["body"]
	# The lid kicks up into a lip.
	var lid := [[1.60, _out(1.60, 0.94) - 0.004, 0.945, 0.04, 0.08], [1.85, _out(1.85, 0.94) - 0.004, 0.945, 0.03, 0.08], [2.05, _out(2.05, 0.93) - 0.004, 0.955, 0.025, 0.09], [2.20, 0.80, 1.015, 0.012, 0.055], [2.245, 0.77, 1.030, 0.006, 0.030]]
	kit.deck(lid, paint)
	for side: float in [-1.0, 1.0]:
		_band(kit, lid, side * 0.30 - 0.05, side * 0.30 + 0.05, _look["stripe"])
		# Two pipes, and a diffuser between them.
		for x: float in [0.44, 0.56]:
			kit.shell(Transform3D(Basis.IDENTITY, Vector3(side * x, 0.275, 2.10)), [[-0.30, 0.042, 0.042], [0.15, 0.050, 0.050], [0.17, 0.050, 0.050], [0.172, 0.036, 0.036], [0.10, 0.034, 0.034]], METAL, 2.0)
	kit.shell(Transform3D.IDENTITY, [[1.79, 0.86, 0.300, 0.610], [2.08, 0.855, 0.300, 0.610], [2.17, 0.81, 0.270, 0.620], [2.20, 0.72, 0.220, 0.630]], paint, 6.0)
	kit.box(Vector3(0, 0.70, 2.190), Vector3(1.50, 0.185, 0.04), FRAME, Basis.IDENTITY, 0.015)
	kit.box(Vector3(0, 0.46, 2.195), Vector3(1.54, 0.055, 0.06), METAL, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.28, 2.06), Vector3(0.70, 0.12, 0.24), FRAME, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.70, 2.213), Vector3(0.26, 0.09, 0.012), CREAM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.52, 1.32), Vector3(1.14, 0.52, 1.00), FRAME, Basis.IDENTITY, 0.02)


func _draw_lenses(kit: Shapes) -> void:
	for lamp in lamps:
		for x: float in [0.0, -signf(lamp.x) * 0.175]:
			kit.shell(Transform3D(Basis.IDENTITY, lamp + Vector3(x, 0, -0.018)), [[-0.024, 0.064, 0.064], [-0.036, 0.056, 0.056], [-0.044, 0.02, 0.02]], Color.WHITE, 2.0)


## Three upright bars on each side.
func _draw_tail(kit: Shapes) -> void:
	for side: float in [-1.0, 1.0]:
		for i in 3:
			kit.box(Vector3(side * (0.30 + i * 0.165), 0.70, 2.212), Vector3(0.13, 0.125, 0.02), Color.WHITE, Basis.IDENTITY, 0.0)


func _draw_glass(kit: Shapes) -> void:
	kit.pane(Vector3(-0.78, 0.865, -0.68), Vector3(0.78, 0.865, -0.68), Vector3(0.575, 1.35, -0.14), Vector3(-0.575, 1.35, -0.14))
	for side: float in [-1.0, 1.0]:
		kit.pane(Vector3(side * 0.805, 0.835, -0.66), Vector3(side * 0.835, 0.86, 0.60), Vector3(side * 0.635, 1.36, 0.58), Vector3(side * 0.595, 1.35, -0.12))


func _draw_tyre(kit: Shapes, _wheel: int) -> void:
	_road_wheel(kit, 0.36, 0.140, 0.68, 30, 0.007, 5)
