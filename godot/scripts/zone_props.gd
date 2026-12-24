extends "res://scripts/zone_land.gd"

## Things found all over the zone: windows and shelves, cars, barriers, crates and rubbish.

const BRICK := Color("A5694F")
const BRICK_DARK := Color("845145")
const STUCCO := Color("D9C49A")
const SAGE := Color("8FA58E")
const TRIM := Color("E0D8C6")
const DARK := Color("191C1F")
const STEEL := Color("5C6163")
const TIMBER := Color("9A7650")
const CEMENT := Color("A7A39A")
const PANE := Color("1C262B")
const PATROL_WHITE := Color("F2F1EC")


func _window(middle: Vector3, size: Vector2, sound := false) -> void:
	# The opening is 0.24 deep; the glass sits at its back.
	var trim := TRIM.darkened(0.12)
	var broken := not sound and _rng.randf() < 0.3
	box("flat" if broken else "glass", middle + Vector3(0, 0, -0.2), Vector3(size.x, size.y, 0.04), Color("0C0E10") if broken else PANE)
	for side: float in [-1.0, 1.0]:
		box("boards", middle + Vector3(side * (size.x * 0.5 - 0.04), 0, -0.12), Vector3(0.08, size.y, 0.12), trim)
		box("boards", middle + Vector3(0, side * (size.y * 0.5 - 0.04), -0.12), Vector3(size.x, 0.08, 0.12), trim)
	box("boards", middle + Vector3(0, 0.05, -0.13), Vector3(size.x, 0.06, 0.09), trim)
	if not broken:
		box("boards", middle + Vector3(0, 0, -0.14), Vector3(0.05, size.y, 0.07), trim)
	box("concrete", middle + Vector3(0, -size.y * 0.5 - 0.07, 0.05), Vector3(size.x + 0.24, 0.14, 0.26), CEMENT)
	if not sound and _rng.randf() < 0.28:
		for i in 3:
			turned("boards", middle + Vector3(0, (i - 1) * size.y * 0.29, 0.05), Vector3(size.x + 0.36, 0.2, 0.04), Vector3(0, 0, _rng.randf_range(-9, 9)), TIMBER.darkened(_rng.randf() * 0.3))


## Wall with a row of windows, `front` at z = 0 and 0.25 thick.
func _wall_row(kind: String, tint: Color, wide: float, foot: float, tall: float, sill: float, glass: Vector2) -> void:
	var bays := maxi(1, roundi(wide / 2.7))
	var bay := wide / bays
	box(kind, Vector3(0, foot + sill * 0.5, -0.125), Vector3(wide, sill, 0.25), tint)
	var over := tall - sill - glass.y
	box(kind, Vector3(0, foot + tall - over * 0.5, -0.125), Vector3(wide, over, 0.25), tint)
	for i in bays + 1:
		var thick := (bay - glass.x) * (0.5 if i in [0, bays] else 1.0)
		var x := -wide * 0.5 + i * bay + (thick * 0.5 if i == 0 else (-thick * 0.5 if i == bays else 0.0))
		box(kind, Vector3(x, foot + sill + glass.y * 0.5, -0.125), Vector3(thick, glass.y, 0.25), tint)
	for i in bays:
		var x := -wide * 0.5 + (i + 0.5) * bay
		_window(Vector3(x, foot + sill + glass.y * 0.5, 0), glass)
		box("concrete", Vector3(x, foot + sill + glass.y + 0.11, 0.025), Vector3(glass.x + 0.3, 0.22, 0.07), TRIM.darkened(0.05))


func _shelf(spot: Vector3, length: float, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		solid(Vector3(0, 0.95, 0), Vector3(length, 1.9, 0.5))
		box("metal", Vector3(0, 0.95, 0), Vector3(length, 1.9, 0.04), Color("8E8F88"))
		for level in 4:
			box("metal", Vector3(0, 0.12 + level * 0.52, 0), Vector3(length, 0.04, 0.5), Color("A3A49C"))
			for side: float in [-1.0, 1.0]:
				var x := -length * 0.5 + 0.2
				while x < length * 0.5 - 0.2:
					var wide := _rng.randf_range(0.1, 0.26)
					# Most of it was taken long ago.
					if _rng.randf() < 0.3:
						var tall := _rng.randf_range(0.14, 0.3)
						box("flat", Vector3(x, 0.14 + level * 0.52 + tall * 0.5, side * 0.14), Vector3(wide * 0.9, tall, 0.17), Color.from_hsv(_rng.randf_range(0.0, 0.13) if _rng.randf() < 0.8 else 0.55, _rng.randf_range(0.15, 0.5), _rng.randf_range(0.2, 0.55)))
					x += wide
	)


func _wheel(spot: Vector3, flat := false) -> void:
	var out := Vector3(0, 0, signf(spot.z))
	var low := 0.05 if flat else 0.0
	rod("flat", spot - out * 0.11 - Vector3(0, low, 0), spot + out * 0.11 - Vector3(0, low, 0), 0.33, 0.32, Color("252423"), 16)
	rod("metal", spot + out * 0.1 - Vector3(0, low, 0), spot + out * 0.125 - Vector3(0, low, 0), 0.21, 0.18, Color("B4B2AA"), 12)


func _car(spot: Vector3, yaw: float, tint: Color, burnt := false, police := false) -> void:
	within(spot, yaw, func() -> void:
		var kind := "metal"
		# One long body, back to front, then the glass and a roof that tucks in above it.
		shell(kind, [
			[-2.24, 0.40, 0.70, 0.62, 0.76, 0.80, 0.68], [-2.08, 0.28, 0.80, 0.62, 0.87, 0.90, 0.76],
			[-1.45, 0.24, 0.82, 0.62, 0.90, 0.94, 0.80], [0.95, 0.24, 0.82, 0.62, 0.90, 0.91, 0.79],
			[1.85, 0.26, 0.81, 0.60, 0.88, 0.80, 0.74], [2.16, 0.32, 0.76, 0.56, 0.82, 0.72, 0.66], [2.24, 0.42, 0.68, 0.54, 0.72, 0.62, 0.62],
		], tint)
		if police:
			_police_marks()
		var cabin := "flat" if burnt else "glass"
		var pane := Color("0E1113") if burnt else PANE
		shell(cabin, [
			[-1.68, 0.90, 0.72, 0.91, 0.72, 0.92, 0.70], [-1.12, 0.90, 0.76, 1.15, 0.69, 1.37, 0.61],
			[0.02, 0.90, 0.76, 1.15, 0.69, 1.38, 0.61], [0.92, 0.88, 0.75, 0.89, 0.75, 0.90, 0.72],
		], pane)
		shell(kind, [
			[-1.26, 1.33, 0.58, 1.35, 0.62, 1.38, 0.52], [-0.95, 1.35, 0.60, 1.39, 0.64, 1.45, 0.52],
			[-0.15, 1.35, 0.60, 1.39, 0.64, 1.45, 0.52], [0.12, 1.32, 0.58, 1.34, 0.62, 1.37, 0.52],
		], PATROL_WHITE if police else tint)
		for side: float in [-1.0, 1.0]:
			rod(kind, Vector3(0.90, 0.88, side * 0.755), Vector3(0.05, 1.37, side * 0.62), 0.05, 0.045, tint, 5)
			rod(kind, Vector3(-1.62, 0.90, side * 0.735), Vector3(-1.14, 1.36, side * 0.62), 0.09, 0.07, tint, 5)
			rod(kind, Vector3(-0.42, 0.88, side * 0.77), Vector3(-0.46, 1.36, side * 0.625), 0.045, 0.04, tint, 5)
			for x: float in [1.38, -1.36]:
				rod(kind, Vector3(x, 0.38, side * 0.70), Vector3(x, 0.38, side * 0.915), 0.47, 0.46, tint.darkened(0.12), 16)
				rod("flat", Vector3(x, 0.37, side * 0.70), Vector3(x, 0.37, side * 0.92), 0.41, 0.41, Color("0D0D0D"), 16)
				_wheel(Vector3(x, 0.33, side * 0.84), _rng.randf() < 0.5)
			box("flat", Vector3(2.17, 0.60, side * 0.55), Vector3(0.12, 0.13, 0.30), Color("EDE8D2") if not burnt else Color("1A1A1A"))
			box("flat", Vector3(-2.2, 0.68, side * 0.56), Vector3(0.10, 0.14, 0.32), Color("A3261E"))
			for x: float in [-1.02, -0.4, 0.62]:
				box("flat", Vector3(x, 0.58, side * 0.893), Vector3(0.016, 0.5, 0.02), Color("1B1B1B"))
			for x: float in [-0.88, 0.0]:
				box("metal", Vector3(x, 0.74, side * 0.885), Vector3(0.17, 0.035, 0.05), Color("B9B8B0"))
			bevel(kind, Vector3(0.72, 0.98, side * 0.88), Vector3(0.12, 0.13, 0.22), tint.darkened(0.15), 0.03)
		for end: float in [-1.0, 1.0]:
			bevel("metal", Vector3(end * 2.23, 0.42, 0), Vector3(0.18, 0.2, 1.64), Color("8D8E8A"), 0.05)
		box("flat", Vector3(2.215, 0.59, 0), Vector3(0.05, 0.12, 0.74), Color("141414"))
		solid(Vector3(0, 0.5, 0), Vector3(4.4, 0.9, 1.76))
		solid(Vector3(-0.45, 1.15, 0), Vector3(1.7, 0.5, 1.35))
	)


## White doors with a badge, and the light bar.
func _police_marks() -> void:
	for side: float in [-1.0, 1.0]:
		for part: Array in [[0.24, 0.835, 0.62, 0.915], [0.62, 0.915, 0.91, 0.80]]:
			var corners := [Vector3(-1.02, part[0], side * part[1]), Vector3(0.62, part[0], side * part[1]), Vector3(0.62, part[2], side * part[3]), Vector3(-1.02, part[2], side * part[3])]
			if side < 0.0:
				corners = [corners[1], corners[0], corners[3], corners[2]]
			quad("metal", corners[0], corners[1], corners[2], corners[3], PATROL_WHITE)
		words("POLICE", Vector3(-0.2, 0.47, side * 0.915), 0.27, DARK, 0.0 if side > 0.0 else 180.0)
		box("flat", Vector3(-0.4, 1.53, side * 0.33), Vector3(0.24, 0.15, 0.46), Color("E11D2E") if side > 0.0 else Color("1F5FE0"))
	box("flat", Vector3(-0.4, 1.465, 0), Vector3(0.3, 0.05, 1.18), Color("202327"))
	box("flat", Vector3(-0.4, 1.53, 0), Vector3(0.22, 0.13, 0.18), Color("D9DCDD"))
	for side: float in [-0.35, 0.35]:
		rod("flat", Vector3(2.36, 0.34, side), Vector3(2.36, 0.78, side), 0.035, 0.035, Color("202327"), 6)
	rod("flat", Vector3(2.36, 0.7, -0.5), Vector3(2.36, 0.7, 0.5), 0.03, 0.03, Color("202327"), 6)


func _bus(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		var tint := Color("D79A2B")
		box("metal", Vector3(0, 0.95, 0), Vector3(9.6, 1.1, 2.4), tint)
		box("glass", Vector3(-0.1, 1.95, 0), Vector3(9.2, 0.95, 2.3), PANE)
		taper("metal", Vector3(0, 2.4, 0), Vector2(9.6, 2.42), Vector2(9.3, 2.0), 0.32, tint.lightened(0.05))
		taper("metal", Vector3(5.4, 0.42, 0), Vector2(1.5, 2.1), Vector2(1.3, 1.9), 1.0, tint)
		for i in 10:
			for side: float in [-1.0, 1.0]:
				box("metal", Vector3(-4.6 + i * 1.02, 1.95, side * 1.17), Vector3(0.13, 0.95, 0.06), tint)
		for side: float in [-1.0, 1.0]:
			for y: float in [0.72, 1.12]:
				box("flat", Vector3(0, y, side * 1.215), Vector3(9.4, 0.07, 0.02), Color("171614"))
			for x: float in [-2.9, 4.9]:
				rod("flat", Vector3(x, 0.5, side * 0.9), Vector3(x, 0.5, side * 1.225), 0.56, 0.56, Color("0D0D0D"), 14)
				rod("flat", Vector3(x, 0.46, side * 0.95), Vector3(x, 0.46, side * 1.24), 0.46, 0.46, Color("1B1A19"), 14)
				rod("metal", Vector3(x, 0.46, side * 1.23), Vector3(x, 0.46, side * 1.26), 0.24, 0.22, Color("8A7F6A"), 10)
			box("flat", Vector3(6.1, 0.95, side * 0.75), Vector3(0.06, 0.2, 0.28), Color("C9C6B8"))
		box("metal", Vector3(6.2, 0.55, 0), Vector3(0.16, 0.24, 2.3), Color("222222"))
		solid(Vector3(0, 1.4, 0), Vector3(9.6, 2.7, 2.4))
		solid(Vector3(5.4, 0.8, 0), Vector3(1.6, 1.3, 2.1))
	)


func _barrier(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		var tint := CEMENT.darkened(_rng.randf() * 0.12)
		taper("concrete", Vector3.ZERO, Vector2(0.62, 2.6), Vector2(0.58, 2.6), 0.12, tint)
		taper("concrete", Vector3(0, 0.12, 0), Vector2(0.58, 2.6), Vector2(0.28, 2.58), 0.22, tint)
		taper("concrete", Vector3(0, 0.34, 0), Vector2(0.28, 2.58), Vector2(0.18, 2.56), 0.52, tint)
		solid(Vector3(0, 0.43, 0), Vector3(0.42, 0.86, 2.6))
	)


func _dumpster(spot: Vector3, yaw: float, tint := Color("3E6B52")) -> void:
	within(spot, yaw, func() -> void:
		taper("metal", Vector3(0, 0.12, 0), Vector2(1.9, 0.95), Vector2(2.0, 1.2), 1.0, tint)
		turned("metal", Vector3(0, 1.2, -0.02), Vector3(2.04, 0.06, 1.26), Vector3(5, 0, 0), tint.darkened(0.3))
		for i in 4:
			box("metal", Vector3(-0.75 + i * 0.5, 0.65, 0.55), Vector3(0.07, 0.9, 0.12), tint.darkened(0.15))
		solid(Vector3(0, 0.62, 0), Vector3(2.0, 1.24, 1.2))
	)


func _rubbish(spot: Vector3) -> void:
	for i in _rng.randi_range(1, 3):
		var where := spot + Vector3(_rng.randf_range(-0.6, 0.6), 0, _rng.randf_range(-0.4, 0.4))
		if _rng.randf() < 0.5:
			lathe("flat", where, [Vector2(0.2, 0.0), Vector2(0.29, 0.1), Vector2(0.27, 0.26), Vector2(0.13, 0.4), Vector2(0.05, 0.44), Vector2(0.09, 0.52)], Color("3A4048"), 9)
		else:
			turned("boards", where + Vector3(0, 0.17, 0), Vector3(0.45, 0.34, 0.36), Vector3(0, _rng.randf() * 90.0, 0), Color("B08A5A").darkened(_rng.randf() * 0.2))


func _rubble(spot: Vector3, spread: float) -> void:
	for i in 34:
		var out := sqrt(_rng.randf()) * spread
		var turn := _rng.randf() * TAU
		var size := _rng.randf_range(0.12, 0.42)
		turned("brick" if i % 3 else "concrete", spot + Vector3(cos(turn) * out, size * 0.3 + (spread - out) * 0.22, sin(turn) * out), Vector3(size * 1.5, size * 0.7, size), Vector3(_rng.randf_range(-35, 35), _rng.randf() * 180.0, _rng.randf_range(-35, 35)), BRICK if i % 3 else CEMENT)


func _lamp(spot: Vector3, tint: Color, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.position = at * spot
	add_child(lamp)
	return lamp


func _sandbags(spot: Vector3, yaw: float, length: float) -> void:
	within(spot, yaw, func() -> void:
		for row in 4:
			var count := int(length / 0.55)
			for i in count:
				var x := (i - (count - 1) * 0.5 + (0.5 if row % 2 else 0.0)) * 0.55
				var tone := Color("9A8A69").darkened(_rng.randf() * 0.18)
				taper("canvas", Vector3(x, row * 0.21, 0), Vector2(0.5, 0.34), Vector2(0.56, 0.4), 0.1, tone)
				taper("canvas", Vector3(x, row * 0.21 + 0.1, 0), Vector2(0.56, 0.4), Vector2(0.42, 0.28), 0.12, tone)
		solid(Vector3(0, 0.43, 0), Vector3(length, 0.86, 0.42))
	)


func _crates(spot: Vector3) -> void:
	for i in 3:
		var where: Vector3 = spot + [Vector3(0, 0.42, 0), Vector3(0.98, 0.42, 0.12), Vector3(0.4, 1.2, 0.05)][i]
		turned("boards", where, Vector3(0.88, 0.8, 0.8), Vector3(0, _rng.randf_range(-12, 12), 0), TIMBER.darkened(0.08 * i), true)
