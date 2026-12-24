extends "res://scripts/vehicles/vehicle_model.gd"
## The 4x4 pickup: a tall cab and an open bed standing high on a ladder frame, over big tyres.

const LOOKS := {
	"town_patrol": {
		"body": Color("2468C8"), "deep": Color("174A94"), "stripe": Color("FFF4D6"), "seat": Color("8A5A3C"), "seat_deep": Color("6B432B"),
		"rim": Color("E4E8EC"), "spoke": Color("3A4350"), "cap": Color("F7B317"),
	},
	"mountain_trail": {
		"body": Color("2F7D46"), "deep": Color("1F5A31"), "stripe": Color("FFE3A1"), "seat": Color("9A6236"), "seat_deep": Color("744725"),
		"rim": Color("F0E2BC"), "spoke": Color("2A4A33"), "cap": Color("2F7D46"),
	},
	"desert_baja": {
		"body": Color("D9572B"), "deep": Color("A63C1B"), "stripe": Color("FFF0D2"), "seat": Color("2C8C8C"), "seat_deep": Color("1F6A6C"),
		"rim": Color("2B2A33"), "spoke": Color("FFF0D2"), "cap": Color("D9572B"),
	},
	"harbor_utility": {
		"body": Color("F2B51D"), "deep": Color("C98A0E"), "stripe": Color("1E3F68"), "seat": Color("56677A"), "seat_deep": Color("3E4C5C"),
		"rim": Color("E8EEF2"), "spoke": Color("1E3F68"), "cap": Color("1E3F68"),
	},
}
const ARCHES: Array[Vector3] = [Vector3(-1.55, 0.47, 0.64), Vector3(1.50, 0.47, 0.64)]
const HOOD := [[-2.29, 0.80, 1.20, 0.03, 0.12], [-2.22, 0.865, 1.265, 0.04, 0.16], [-1.55, 0.885, 1.31, 0.05, 0.18], [-0.82, 0.89, 1.345, 0.05, 0.18]]


func looks() -> Dictionary:
	return LOOKS


func _lay_out() -> void:
	_seat_at(Vector2(0.72, -0.22), 0.12)
	cockpit = Transform3D(Basis.IDENTITY, Vector3(0, 0.36, -0.19))
	lamps = [Vector3(-0.69, 1.04, -2.33), Vector3(0.69, 1.04, -2.33)]
	tail_at = Vector3(0, 0.45, 3.0)
	arm_from = Vector3(0.30, 0.56, 0.0)
	spring_from = Vector3(0.50, 1.02, 0.10)
	knuckle_in = 0.17


## How far the bodywork stands from the middle.
func _out(z: float, y: float) -> float:
	var x := 0.93 - 0.06 * smoothstep(-1.95, -2.32, z)
	x -= 0.55 * pow(maxf(0.0, y - 1.16), 2.0) + 0.10 * pow(maxf(0.0, 0.86 - y), 2.0)
	x += 0.016 * exp(-pow((y - 1.14) / 0.045, 2.0))  # A pressed line down the side.
	for arch in ARCHES:
		x += 0.05 * (1.0 - smoothstep(0.0, 0.17, Vector2(z - arch.x, y - arch.y).length() - arch.z))
	return x


func _panel(kit: Shapes, from: float, to: float, low: float, high: Array, color: Color) -> void:
	for side: float in [-1.0, 1.0]:
		kit.side(side, Shapes.stops(from, to, ARCHES), func(z: float) -> float: return Shapes.over_arches(z, low, ARCHES), func(z: float) -> float: return _along(high, z), _out, 0.06, color)


func _draw_body(kit: Shapes) -> void:
	_frame(kit)
	_front(kit)
	_cab(kit)
	_bed(kit)
	_draw_cockpit(kit)
	# The dashboard runs from door to door.
	kit.box(Vector3(0, 1.36, -0.68), Vector3(1.66, 0.18, 0.16), TRIM, Basis.IDENTITY, 0.03)
	match variant:
		"town_patrol": _toolbox(kit)
		"mountain_trail": _camping(kit)
		"desert_baja": _spare(kit)
		"harbor_utility": _freight(kit)


## Two long rails with the body bolted on top.
func _frame(kit: Shapes) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.42, 0.60, 0.05), Vector3(0.10, 0.15, 4.50), FRAME, Basis.IDENTITY, 0.02)
		# Side steps.
		kit.pipe([Vector3(side * 0.70, 0.60, -0.76), Vector3(side * 0.99, 0.54, -0.66), Vector3(side * 0.99, 0.54, 0.62), Vector3(side * 0.70, 0.60, 0.72)], 0.045, FRAME)
	for z: float in [-2.0, -1.0, 0.0, 1.0, 2.1]:
		kit.box(Vector3(0, 0.60, z), Vector3(0.84, 0.10, 0.12), FRAME, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.50, -0.55), Vector3(0.42, 0.20, 0.70), TRIM, Basis.IDENTITY, 0.05)
	kit.tube(Vector3(0, 0.50, -0.2), Vector3(0, 0.47, 1.45), 0.045, METAL, 12)
	kit.pipe([Vector3(0.58, 0.52, 0.3), Vector3(0.60, 0.50, 1.9), Vector3(0.66, 0.50, 2.50)], 0.045, METAL)


func _front(kit: Shapes) -> void:
	var paint: Color = _look["body"]
	_panel(kit, -2.28, -0.825, 0.70, [[-2.28, 1.19], [-2.20, 1.27], [-1.55, 1.32], [-0.82, 1.355]], paint)
	kit.deck(HOOD, paint)
	# A broad bulge down the hood, and vents either side of it.
	kit.deck([[-2.20, 0.30, 1.285, 0.02, 0.05], [-2.10, 0.36, 1.335, 0.03, 0.08], [-1.2, 0.40, 1.375, 0.03, 0.08], [-0.92, 0.38, 1.375, 0.025, 0.06]], paint)
	for side: float in [-1.0, 1.0]:
		for i in 3:
			kit.box(Vector3(side * 0.60, 1.368, -1.32 + i * 0.12), Vector3(0.24, 0.022, 0.05), FRAME, Basis(Vector3.RIGHT, 0.2), 0.0)
	kit.box(Vector3(0, 0.90, -1.50), Vector3(1.10, 0.62, 1.40), FRAME, Basis.IDENTITY, 0.03)
	# The face: a wide black grille with one heavy bar.
	kit.box(Vector3(0, 0.99, -2.24), Vector3(1.70, 0.44, 0.10), paint, Basis.IDENTITY, 0.035)
	kit.box(Vector3(0, 1.03, -2.29), Vector3(1.66, 0.30, 0.05), FRAME, Basis.IDENTITY, 0.02)
	for i in 4:
		kit.box(Vector3(0, 0.925 + i * 0.07, -2.318), Vector3(1.02, 0.020, 0.02), TRIM, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.03, -2.328), Vector3(1.04, 0.075, 0.03), _look["stripe"], Basis.IDENTITY, 0.012)
	for lamp in lamps:
		kit.box(lamp + Vector3(0, 0, 0.012), Vector3(0.29, 0.25, 0.05), METAL, Basis.IDENTITY, 0.02)
	# Steel bumper, winch, tow hooks and a bull bar.
	kit.shell(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.70, -2.40)), [[-1.0, 0.07, 0.07], [-0.92, 0.10, 0.11], [0.92, 0.10, 0.11], [1.0, 0.07, 0.07]], FRAME, 6.0)
	kit.box(Vector3(0, 0.71, -2.50), Vector3(0.44, 0.12, 0.05), METAL, Basis.IDENTITY, 0.02)
	kit.tube(Vector3(-0.17, 0.71, -2.53), Vector3(0.17, 0.71, -2.53), 0.035, TRIM, 12)
	for side: float in [-1.0, 1.0]:
		kit.pipe([Vector3(side * 0.52, 0.62, -2.49), Vector3(side * 0.52, 0.58, -2.58), Vector3(side * 0.60, 0.58, -2.58), Vector3(side * 0.60, 0.62, -2.49)], 0.020, Color("E1342B"), false, 8)
	kit.pipe([Vector3(-0.42, 0.74, -2.44), Vector3(-0.38, 1.22, -2.46), Vector3(0.38, 1.22, -2.46), Vector3(0.42, 0.74, -2.44)], 0.040, FRAME)
	kit.box(Vector3(0, 0.55, -2.18), Vector3(1.10, 0.03, 0.46), METAL, Basis(Vector3.RIGHT, 0.45), 0.01)
	for arch in ARCHES:
		for side: float in [-1.0, 1.0]:
			_lip(kit, Vector3(side * 0.955, arch.y, arch.x), arch.z + 0.005, 0.075, 0.034, FRAME)


func _cab(kit: Shapes) -> void:
	var paint: Color = _look["body"]
	_panel(kit, -0.810, 0.610, 0.70, [[-0.81, 1.355], [0.61, 1.365]], paint)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.945, 1.22, 0.42), Vector3(0.035, 0.035, 0.17), FRAME, Basis.IDENTITY, 0.01)
		kit.box(Vector3(side * 0.925, 0.80, -0.10), Vector3(0.05, 0.12, 1.34), _look["stripe"], Basis.IDENTITY, 0.015)
		# Pillars.
		kit.pipe([Vector3(side * 0.865, 1.32, -0.84), Vector3(side * 0.745, 2.08, -0.36)], 0.046, paint)
		kit.pipe([Vector3(side * 0.865, 1.32, 0.56), Vector3(side * 0.755, 2.08, 0.54)], 0.062, paint)
		kit.pipe([Vector3(side * 0.755, 2.095, -0.36), Vector3(side * 0.77, 2.105, 0.10), Vector3(side * 0.755, 2.095, 0.55)], 0.040, paint)
		# Mirrors.
		kit.tube(Vector3(side * 0.88, 1.40, -0.66), Vector3(side * 1.06, 1.47, -0.68), 0.018, FRAME)
		kit.box(Vector3(side * 1.10, 1.52, -0.68), Vector3(0.17, 0.24, 0.08), FRAME, Basis.IDENTITY, 0.025)
		kit.box(Vector3(side * 1.10, 1.52, -0.638), Vector3(0.13, 0.19, 0.012), Color("BFD8E2"), Basis.IDENTITY, 0.0)
	kit.deck([[-0.42, 0.68, 2.075, 0.01, 0.03], [-0.36, 0.76, 2.105, 0.025, 0.05], [0.10, 0.79, 2.125, 0.035, 0.055], [0.54, 0.77, 2.110, 0.025, 0.05], [0.62, 0.70, 2.075, 0.01, 0.03]], paint)
	kit.deck([[-0.88, 0.84, 1.340, 0.045, 0.05], [-0.74, 0.84, 1.360, 0.045, 0.05]], FRAME)
	kit.box(Vector3(0, 0.70, -0.10), Vector3(1.76, 0.07, 1.44), TRIM, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 1.03, -0.80), Vector3(1.72, 0.62, 0.05), TRIM, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 1.04, 0.60), Vector3(1.76, 0.66, 0.06), paint, Basis.IDENTITY, 0.02)
	# Five marker lamps along the brow.
	for i in 5:
		kit.box(Vector3(-0.44 + i * 0.22, 2.138, -0.30), Vector3(0.09, 0.035, 0.07), AMBER, Basis.IDENTITY, 0.01)


func _bed(kit: Shapes) -> void:
	var paint: Color = _look["body"]
	_panel(kit, 0.645, 2.40, 0.72, [[0.64, 1.335], [2.40, 1.335]], paint)
	kit.box(Vector3(0, 0.88, 1.52), Vector3(1.74, 0.06, 1.74), TRIM, Basis.IDENTITY, 0.01)
	for i in 7:
		kit.box(Vector3(-0.54 + i * 0.18, 0.917, 1.52), Vector3(0.07, 0.016, 1.68), FRAME, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		# Wheel boxes and rail caps.
		kit.box(Vector3(side * 0.75, 1.02, 1.50), Vector3(0.26, 0.26, 1.04), paint, Basis.IDENTITY, 0.05)
		kit.box(Vector3(side * 0.885, 1.350, 1.52), Vector3(0.13, 0.05, 1.78), FRAME, Basis.IDENTITY, 0.015)
		# A hoop behind the cab, braced to the bed.
		kit.pipe([Vector3(side * 0.74, 1.36, 0.80), Vector3(side * 0.70, 1.95, 0.80)], 0.042, FRAME)
		kit.pipe([Vector3(side * 0.71, 1.80, 0.80), Vector3(side * 0.80, 1.37, 1.42)], 0.034, FRAME)
	kit.pipe([Vector3(-0.72, 1.70, 0.80), Vector3(-0.68, 1.98, 0.80), Vector3(0.68, 1.98, 0.80), Vector3(0.72, 1.70, 0.80)], 0.042, FRAME)
	kit.box(Vector3(0, 1.12, 0.68), Vector3(1.74, 0.42, 0.06), paint, Basis.IDENTITY, 0.02)
	# The tailgate, with a pressed panel and a handle.
	kit.box(Vector3(0, 1.10, 2.395), Vector3(1.60, 0.46, 0.08), paint, Basis.IDENTITY, 0.025)
	kit.box(Vector3(0, 1.06, 2.438), Vector3(1.20, 0.22, 0.012), _look["deep"], Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 1.265, 2.440), Vector3(0.26, 0.06, 0.03), FRAME, Basis.IDENTITY, 0.01)
	kit.box(Vector3(0, 1.340, 2.395), Vector3(1.62, 0.035, 0.10), FRAME, Basis.IDENTITY, 0.01)
	kit.shell(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0.70, 2.44)), [[-0.94, 0.05, 0.05], [-0.88, 0.08, 0.085], [0.88, 0.08, 0.085], [0.94, 0.05, 0.05]], METAL, 6.0)
	kit.box(Vector3(0, 0.71, 2.525), Vector3(0.30, 0.10, 0.012), CREAM, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0, 0.60, 2.46), Vector3(0, 0.60, 2.62), 0.030, FRAME, 12)


# What each region carries

func _toolbox(kit: Shapes) -> void:
	kit.box(Vector3(0, 1.16, 1.02), Vector3(1.30, 0.46, 0.42), METAL, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 1.41, 1.02), Vector3(1.36, 0.05, 0.48), METAL.lightened(0.15), Basis.IDENTITY, 0.015)
	for x: float in [-0.40, 0.40]:
		kit.box(Vector3(x, 1.33, 1.245), Vector3(0.10, 0.09, 0.03), FRAME, Basis.IDENTITY, 0.01)


func _camping(kit: Shapes) -> void:
	for i in 3:
		kit.turned(Vector3(0, 1.03 + (0.20 if i == 2 else 0.0), 1.06 + [0.0, 0.25, 0.125][i]), [[-0.56, 0.06], [-0.54, 0.12], [0.54, 0.12], [0.56, 0.06]], [Color("DE9A26"), Color("8A5A32"), Color("C64F2E")][i], 18)
	for x: float in [-0.30, 0.02]:
		kit.shell(Transform3D(Basis.IDENTITY, Vector3(x, 1.13, 1.72)), [[-0.10, 0.12, 0.18], [-0.08, 0.14, 0.21], [0.08, 0.14, 0.21], [0.10, 0.12, 0.18]], Color("CF3527"), 6.0)
		kit.pipe([Vector3(x - 0.07, 1.32, 1.72), Vector3(x - 0.07, 1.40, 1.72), Vector3(x + 0.07, 1.40, 1.72), Vector3(x + 0.07, 1.32, 1.72)], 0.016, Color("CF3527"), false, 8)


func _spare(kit: Shapes) -> void:
	kit.frame = Transform3D(Basis(Vector3.RIGHT, -0.30) * Basis(Vector3.UP, -PI * 0.5), Vector3(0, 1.38, 1.13))
	_draw_tyre(kit, 0)
	kit.frame = Transform3D.IDENTITY
	kit.box(Vector3(0.0, 1.05, 1.92), Vector3(0.90, 0.26, 0.44), Color("C98B4A"), Basis.IDENTITY, 0.03)


func _freight(kit: Shapes) -> void:
	for load: Array in [[Vector3(-0.30, 1.15, 1.16), Vector3(0.54, 0.46, 0.60), "C98B4A"], [Vector3(0.30, 1.11, 1.20), Vector3(0.52, 0.38, 0.66), "2F8F8A"], [Vector3(-0.05, 1.10, 1.92), Vector3(0.80, 0.36, 0.56), "D5532E"]]:
		var tone := Color(load[2])
		kit.box(load[0], load[1], tone, Basis.IDENTITY, 0.02)
		for y: float in [-0.36, 0.36]:
			kit.box(load[0] + Vector3(0, y * load[1].y, 0), load[1] * Vector3(1.03, 0.12, 1.03), tone.darkened(0.3), Basis.IDENTITY, 0.0)


# Lights and glass

func _has_markers() -> bool:
	return true


## Lamps on the hoop.
func _draw_markers(kit: Shapes) -> void:
	for x: float in [-0.48, -0.16, 0.16, 0.48]:
		kit.shell(Transform3D(Basis.IDENTITY, Vector3(x, 2.215, 0.78)), [[0.07, 0.04, 0.04], [0.05, 0.085, 0.085], [-0.040, 0.095, 0.095]], FRAME, 2.0)
		kit.shell(Transform3D(Basis.IDENTITY, Vector3(x, 2.215, 0.78)), [[-0.035, 0.082, 0.082], [-0.055, 0.070, 0.070], [-0.062, 0.02, 0.02]], Color("FFE9A8"), 2.0)
		kit.box(Vector3(x, 2.08, 0.79), Vector3(0.05, 0.12, 0.05), FRAME, Basis.IDENTITY, 0.0)


func _draw_lenses(kit: Shapes) -> void:
	for lamp in lamps:
		kit.box(lamp + Vector3(0, 0, -0.018), Vector3(0.24, 0.20, 0.03), Color.WHITE, Basis.IDENTITY, 0.012)


func _draw_tail(kit: Shapes) -> void:
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.875, 1.11, 2.415), Vector3(0.13, 0.36, 0.06), Color.WHITE, Basis.IDENTITY, 0.02)


func _draw_glass(kit: Shapes) -> void:
	kit.pane(Vector3(-0.83, 1.36, -0.82), Vector3(0.83, 1.36, -0.82), Vector3(0.72, 2.07, -0.37), Vector3(-0.72, 2.07, -0.37))
	kit.pane(Vector3(-0.80, 1.36, 0.58), Vector3(0.80, 1.36, 0.58), Vector3(0.70, 2.07, 0.55), Vector3(-0.70, 2.07, 0.55))
	for side: float in [-1.0, 1.0]:
		kit.pane(Vector3(side * 0.86, 1.35, -0.80), Vector3(side * 0.86, 1.35, 0.55), Vector3(side * 0.75, 2.08, 0.53), Vector3(side * 0.75, 2.08, -0.35))


func _draw_tyre(kit: Shapes, _wheel: int) -> void:
	_road_wheel(kit, 0.45, 0.155, 0.56, 16, 0.032, 6)
