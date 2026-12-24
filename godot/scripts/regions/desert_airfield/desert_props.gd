extends "res://scripts/regions/desert_airfield/desert_builder.gd"
## Everything that is placed more than once: road furniture, fences, sandbags and wrecks.
## Each piece stands on the current frame's ground and faces +Z unless it says otherwise.

const CONCRETE := Color("A79A88")
const STEEL := Color("8E9088")
const RUST := Color("8A4B2C")
const RUST_DARK := Color("5E3524")
const TIMBER := Color("85694D")
const OLIVE := Color("66694A")
const CREAM := Color("DCCFB2")
const WHITE := Color("D8D1C0")
const RED := Color("A63B2B")
const TEAL := Color("5F9E98")
const YELLOW := Color("D29C34")
const DARK := Color("3A332E")
const TIRE := Color("37322E")
const SACK := Color("B79C71")
const WINDOW := Color("5D7C86")
const GLOOM := Color("2A2523")


# Along the road

## A rusted W-beam rail through `spots`, on the ground, seen from both sides.
func guardrail(spots: Array[Vector3], side: float) -> void:
	for i in spots.size():
		var ahead := (spots[mini(i + 1, spots.size() - 1)] - spots[maxi(i - 1, 0)]).normalized()
		within(spots[i], rad_to_deg(atan2(-ahead.x, -ahead.z)), func() -> void:
			box("boards", Vector3(side * 0.16, 0.36, 0), Vector3(0.15, 0.85, 0.2), TIMBER.darkened(0.2)))
		if i == 0:
			continue
		var from := spots[i - 1]
		var to := spots[i]
		var mid := (from + to) * 0.5
		var long := from.distance_to(to)
		var frame := Transform3D(Basis.looking_at((to - from).normalized()), mid)
		var tint := [RUST, RUST.lightened(0.12), RUST_DARK.lightened(0.18), Color("9A7A60")][(i * 7) % 4] as Color
		framed(frame, func() -> void:
			# The folded face: two ridges with a valley between them.
			var fold: Array[Vector2] = [Vector2(0.0, 0.46), Vector2(0.075, 0.53), Vector2(0.075, 0.57), Vector2(0.0, 0.62), Vector2(0.075, 0.67), Vector2(0.075, 0.71), Vector2(0.0, 0.78)]
			for k in fold.size() - 1:
				var a := Vector3(-side * fold[k].x, fold[k].y, long * 0.5 + 0.06)
				var b := Vector3(-side * fold[k + 1].x, fold[k + 1].y, long * 0.5 + 0.06)
				var back := Vector3(0, 0, long + 0.12)
				sheet("metal", a, a - back, b - back, b, tint)
			solid(Vector3(0, 0.38, 0), Vector3(0.24, 0.95, long + 0.1)))


func delineator(spot: Vector3) -> void:
	within(spot, 0.0, func() -> void:
		box("metal", Vector3(0, 0.5, 0), Vector3(0.09, 1.0, 0.03), WHITE)
		box("flat", Vector3(0, 0.86, 0), Vector3(0.095, 0.14, 0.04), YELLOW))


func telephone_pole(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		rod("boards", Vector3(0, -0.5, 0), Vector3(0.06, 8.6, 0), 0.17, 0.12, TIMBER.darkened(0.12), 8)
		box("boards", Vector3(0.05, 7.95, 0.13), Vector3(2.5, 0.13, 0.11), TIMBER.darkened(0.2))
		for x: float in [-1.1, -0.55, 0.55, 1.1]:
			rod("flat", Vector3(x, 8.0, 0.13), Vector3(x, 8.17, 0.13), 0.045, 0.03, Color("6E9A92"), 6)
		column(Vector3.ZERO, 0.2, 8.6))


func wires(from: Transform3D, to: Transform3D) -> void:
	shade = false
	for x: float in [-1.1, -0.55, 0.55, 1.1]:
		var a := from * Vector3(x, 8.17, 0.13)
		var b := to * Vector3(x, 8.17, 0.13)
		var run: Array = []
		for i in 7:
			var t := i / 6.0
			run.append(a.lerp(b, t) - Vector3(0, 4.0 * t * (1.0 - t) * 0.9, 0))
		wire("flat", run, 0.014, DARK, 3)
	shade = true


## A flat plate on one or two posts, with a border.
func plate(size: Vector2, low: float, face: Color, border: Color, posts := 1) -> void:
	var middle := Vector3(0, low + size.y * 0.5, 0)
	for i in posts:
		var x := 0.0 if posts == 1 else (i - 0.5) * size.x * 0.66
		box("metal", Vector3(x, (low + size.y) * 0.5 - 0.1, -0.05), Vector3(0.06, low + size.y + 0.1, 0.05), Color("8B8378"))
		solid(Vector3(x, low * 0.5, -0.05), Vector3(0.12, low, 0.12))
	box("metal", middle, Vector3(size.x, size.y, 0.03), border)
	quad("flat", middle + Vector3(-size.x * 0.5 + 0.035, -size.y * 0.5 + 0.035, 0.018), middle + Vector3(size.x * 0.5 - 0.035, -size.y * 0.5 + 0.035, 0.018),
		middle + Vector3(size.x * 0.5 - 0.035, size.y * 0.5 - 0.035, 0.018), middle + Vector3(-size.x * 0.5 + 0.035, size.y * 0.5 - 0.035, 0.018), face)


func speed_sign(limit: String) -> void:
	plate(Vector2(0.75, 0.95), 1.5, WHITE, DARK)
	words("SPEED\nLIMIT", Vector3(0, 2.23, 0.03), 0.17, DARK, 0.0, 80.0)
	words(limit, Vector3(0, 1.8, 0.03), 0.52, DARK, 0.0, 110.0)


## A yellow diamond with a bent arrow.
func curve_sign(hand: float) -> void:
	box("metal", Vector3(0, 1.2, -0.05), Vector3(0.06, 2.6, 0.05), Color("8B8378"))
	solid(Vector3(0, 1.2, -0.05), Vector3(0.12, 2.4, 0.12))
	turned("metal", Vector3(0, 2.1, 0), Vector3(0.82, 0.82, 0.03), Vector3(0, 0, 45), DARK)
	turned("flat", Vector3(0, 2.1, 0.008), Vector3(0.75, 0.75, 0.03), Vector3(0, 0, 45), YELLOW)
	box("flat", Vector3(-hand * 0.1, 1.95, 0.03), Vector3(0.09, 0.36, 0.015), DARK)
	turned("flat", Vector3(hand * 0.01, 2.2, 0.03), Vector3(0.09, 0.32, 0.015), Vector3(0, 0, -hand * 45), DARK)
	for turn: float in [0.0, 90.0]:
		turned("flat", Vector3(hand * 0.12, 2.31, 0.03) + (Vector3(-hand * 0.07, 0, 0) if turn == 90.0 else Vector3(0, -0.07, 0)), Vector3(0.07, 0.2, 0.015), Vector3(0, 0, turn), DARK)


## The old highway's shield.
func shield(number: String, over: String) -> void:
	box("metal", Vector3(0, 1.3, -0.05), Vector3(0.06, 2.8, 0.05), Color("8B8378"))
	solid(Vector3(0, 1.2, -0.05), Vector3(0.12, 2.4, 0.12))
	var half: Array[Vector2] = [Vector2(0, -0.44), Vector2(0.2, -0.36), Vector2(0.36, -0.2), Vector2(0.39, 0.02), Vector2(0.31, 0.22), Vector2(0.38, 0.38), Vector2(0.22, 0.42), Vector2(0, 0.37)]
	for layer in 2:
		var grow := 1.0 - layer * 0.1
		var z := 0.004 + layer * 0.012
		for i in half.size() - 1:
			var a := half[i] * grow
			var b := half[i + 1] * grow
			var m := Vector3(0, 2.3, z)
			quad("flat", m, m + Vector3(a.x, a.y, 0), m + Vector3(b.x, b.y, 0), m, WHITE if layer else DARK)
			quad("flat", m, m + Vector3(-b.x, b.y, 0), m + Vector3(-a.x, a.y, 0), m, WHITE if layer else DARK)
			if layer == 0:
				quad("flat", m + Vector3(0, 0, -0.01), m + Vector3(b.x, b.y, -0.01), m + Vector3(a.x, a.y, -0.01), m + Vector3(0, 0, -0.01), STEEL)
				quad("flat", m + Vector3(0, 0, -0.01), m + Vector3(-a.x, a.y, -0.01), m + Vector3(-b.x, b.y, -0.01), m + Vector3(0, 0, -0.01), STEEL)
	words(over, Vector3(0, 2.53, 0.03), 0.13, DARK, 0.0, 70.0)
	words(number, Vector3(0, 2.23, 0.03), 0.44, DARK, 0.0, 110.0)


## A big peeling roadside board.
func billboard(top: String, main: String, low: String, back: Color) -> void:
	const WIDE := 11.0
	const HIGH := 4.4
	const LOW := 2.7
	for x: float in [-4.2, 0.0, 4.2]:
		box("boards", Vector3(x, 3.2, -0.25), Vector3(0.26, 7.6, 0.26), TIMBER.darkened(0.15), true)
		turned("boards", Vector3(x, 2.2, -1.35), Vector3(0.14, 5.6, 0.14), Vector3(25, 0, 0), TIMBER.darkened(0.25))
	for i in 11:
		var tint := back.darkened(0.05 * ((i * 5) % 3))
		var tall := HIGH if i != 8 else HIGH * 0.72
		box("boards", Vector3(-WIDE * 0.5 + 0.5 + i, LOW + tall * 0.5, -0.06), Vector3(0.985, tall, 0.06), tint)
	for y: float in [LOW - 0.07, LOW + HIGH + 0.07]:
		box("boards", Vector3(0, y, -0.03), Vector3(WIDE + 0.3, 0.16, 0.16), TIMBER)
	solid(Vector3(0, LOW + HIGH * 0.5, -0.06), Vector3(WIDE, HIGH, 0.15))
	box("boards", Vector3(0, LOW - 0.35, 0.45), Vector3(WIDE, 0.06, 0.7), TIMBER.darkened(0.1))
	words(top, Vector3(0, LOW + 3.65, 0.0), 0.62, CREAM, 0.0, 260.0)
	words(main, Vector3(0, LOW + 2.35, 0.0), 1.35, Color("F0DDAE"), 0.0, 340.0)
	words(low, Vector3(0, LOW + 0.85, 0.0), 0.62, CREAM, 0.0, 260.0)


# Military

## Chain-link fence with barbed wire leaning out. `out` is which side the wire leans to.
func fence(from: Vector3, to: Vector3, out := 1.0) -> void:
	var long := from.distance_to(to)
	var bays := maxi(1, roundi(long / 3.0))
	var frame := Transform3D(Basis.looking_at((to - from).normalized()), from)
	framed(frame, func() -> void:
		var step := long / bays
		for i in bays + 1:
			var z := -i * step
			rod("metal", Vector3(0, -0.4, z), Vector3(0, 2.35, z), 0.035, 0.035, STEEL.darkened(0.1), 6)
			rod("metal", Vector3(0, 2.3, z), Vector3(out * 0.32, 2.7, z), 0.022, 0.022, STEEL.darkened(0.1), 5)
		rod("metal", Vector3(0, 2.3, 0), Vector3(0, 2.3, -long), 0.025, 0.025, STEEL, 5)
		shade = false
		for k in 3:
			var at_wire := Vector3(out * (0.10 + k * 0.10), 2.42 + k * 0.125, 0)
			rod("flat", at_wire, at_wire - Vector3(0, 0, long), 0.009, 0.009, RUST_DARK, 3, false)
		var links := floori(long / 0.42)
		for i in links:
			var z := -(i + 0.5) * long / links
			for lean: float in [-1.0, 1.0]:
				var low := Vector3(0, 0.05, clampf(z + lean * 1.1, -long, 0))
				var high := Vector3(0, 2.28, clampf(z - lean * 1.1, -long, 0))
				_strand(low, high)
		shade = true
		solid(Vector3(0, 1.15, -long * 0.5), Vector3(0.12, 2.5, long)))


## One wire of the mesh: a flat sliver, since there are thousands.
func _strand(a: Vector3, b: Vector3) -> void:
	var before := reach
	reach = 70.0
	var side := Vector3(0, 0, 0.007)
	sheet("flat", a - side, a + side, b + side, b - side, Color("8D8B80"))
	reach = before


## A wall of sandbags along local X, laid like bricks.
func sandbags(long: float, rows: int) -> void:
	for row in rows:
		var shift := 0.27 if row % 2 else 0.0
		var count := floori((long - shift * 2.0) / 0.54)
		for deep in (2 if row < rows - 1 else 1):
			for i in count:
				var x := -count * 0.27 + 0.27 + i * 0.54
				var tone := 0.88 + 0.16 * fposmod(sin(i * 12.9 + row * 78.2 + deep * 37.7) * 437.5, 1.0)
				var z := (deep - 0.5) * 0.34 if row < rows - 1 else 0.0
				_sack(Vector3(x, row * 0.17, z), SACK * Color(tone, tone, tone))
	solid(Vector3(0, rows * 0.085, 0), Vector3(long, rows * 0.17, 0.66))


func _sack(foot: Vector3, tint: Color) -> void:
	var rings: Array = [ring(foot, 0.44, 0.24), ring(foot + Vector3(0, 0.09, 0), 0.55, 0.36), ring(foot + Vector3(0, 0.18, 0), 0.42, 0.22)]
	for step in 2:
		for i in 4:
			var j := (i + 1) % 4
			quad("canvas", rings[step][i], rings[step][j], rings[step + 1][j], rings[step + 1][i], tint if step else tint.darkened(0.14))
	quad("canvas", rings[2][0], rings[2][1], rings[2][2], rings[2][3], tint.lightened(0.05))


func barrier() -> void:
	var low: Array[Vector3] = ring(Vector3.ZERO, 2.4, 0.6)
	var waist: Array[Vector3] = ring(Vector3(0, 0.28, 0), 2.4, 0.34)
	var top: Array[Vector3] = ring(Vector3(0, 0.82, 0), 2.4, 0.18)
	hull("concrete", low, waist, CONCRETE)
	hull("concrete", waist, top, CONCRETE.lightened(0.06))
	solid(Vector3(0, 0.41, 0), Vector3(2.4, 0.82, 0.42))


func barrel(spot: Vector3, tint: Color, fallen := false) -> void:
	within(spot, fposmod(spot.x * 57.0 + spot.z * 31.0, 360.0), func() -> void:
		var frame := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.29, -0.44)) if fallen else Transform3D.IDENTITY
		framed(frame, func() -> void:
			var skin: Array[Vector2] = [Vector2(0.27, 0), Vector2(0.29, 0.03), Vector2(0.28, 0.28), Vector2(0.30, 0.30), Vector2(0.28, 0.32), Vector2(0.28, 0.57), Vector2(0.30, 0.59), Vector2(0.28, 0.61), Vector2(0.29, 0.86), Vector2(0.27, 0.88)]
			lathe("metal", Vector3.ZERO, skin, tint, 12)
			rod("metal", Vector3(0, 0.83, 0), Vector3(0, 0.855, 0), 0.27, 0.27, tint.darkened(0.18), 12)
			rod("metal", Vector3(0, 0.02, 0), Vector3(0, 0.03, 0), 0.27, 0.27, tint.darkened(0.25), 12)
			column(Vector3.ZERO, 0.29, 0.88)))


func crate(spot: Vector3, size: Vector3, yaw: float, tint: Color) -> void:
	within(spot, yaw, func() -> void:
		var up := Vector3(0, size.y * 0.5, 0)
		box("boards", up, size - Vector3.ONE * 0.05, tint, false)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				box("boards", up + Vector3(x * (size.x * 0.5 - 0.05), 0, z * (size.z * 0.5 - 0.05)), Vector3(0.1, size.y, 0.1), tint.darkened(0.15))
		for y: float in [0.06, size.y - 0.05]:
			box("boards", Vector3(0, y, 0), Vector3(size.x + 0.012, 0.1, size.z + 0.012), tint.darkened(0.1))
		solid(up, size))


func tire(spot: Vector3, radius := 0.36, wide := 0.22, flat := false, yaw := 0.0) -> void:
	within(spot, yaw, func() -> void:
		var axis := Vector3(0, wide * 0.5, 0) if flat else Vector3(wide * 0.5, 0, 0)
		var middle := Vector3(0, wide * 0.5, 0) if flat else Vector3(0, radius, 0)
		rod("flat", middle - axis, middle + axis, radius, radius, TIRE, 16)
		rod("metal", middle - axis * 1.03, middle + axis * 1.03, radius * 0.58, radius * 0.58, RUST_DARK, 12)
		rod("chrome", middle - axis * 1.12, middle + axis * 1.12, radius * 0.24, radius * 0.22, Color("8E8375"), 8))


# Vehicles. All face +X.

## A finned saloon from the late fifties, left where it stopped.
func sedan(paint: Color, wear := 0.35, flat_tires := true) -> void:
	var drop := -0.10 if flat_tires else 0.0
	framed(Transform3D(Basis.IDENTITY, Vector3(0, drop, 0)), func() -> void:
		var body: Array[PackedVector3Array] = []
		for cut: Array in [
			[-2.62, 0.68, 0.80, 0.20], [-2.55, 0.70, 0.90, 0.30], [-2.2, 0.71, 0.95, 0.33], [-1.3, 0.70, 0.96, 0.34], [-0.5, 0.68, 0.96, 0.33],
			[0.7, 0.68, 0.96, 0.33], [1.6, 0.68, 0.95, 0.33], [2.3, 0.67, 0.92, 0.31], [2.56, 0.65, 0.86, 0.26], [2.62, 0.64, 0.78, 0.18],
		]:
			body.append(oval(cut[0], cut[1], cut[2], cut[3], 5.0, 20))
		loft("metal", body, paint, true, wear)
		# Fins, and the shut lines of the doors.
		for side: float in [-1.0, 1.0]:
			var fin: Array[Vector3] = [Vector3(-2.66, 0.90, side * 0.88), Vector3(-0.9, 0.98, side * 0.88), Vector3(-0.9, 1.0, side * 0.88), Vector3(-2.74, 1.24, side * 0.90)]
			for z: float in [-0.035, 0.035]:
				var o := Vector3(0, 0, z)
				if z > 0.0:
					quad("metal", fin[0] + o, fin[1] + o, fin[2] + o, fin[3] + o, paint)
				else:
					quad("metal", fin[1] + o, fin[0] + o, fin[3] + o, fin[2] + o, paint)
			var t := Vector3(0, 0, 0.035)
			quad("metal", fin[3] + t, fin[2] + t, fin[2] - t, fin[3] - t, paint.lightened(0.1))
			quad("metal", fin[0] - t, fin[0] + t, fin[3] + t, fin[3] - t, paint)
			turned("flat", Vector3(-2.68, 0.98, side * 0.88), Vector3(0.05, 0.16, 0.10), Vector3(0, 0, 8), RED.darkened(0.2))
			box("chrome", Vector3(-0.1, 0.62, side * 0.963), Vector3(4.4, 0.05, 0.02), Color("A89E90"))
			for x: float in [-0.95, 0.05, 1.02]:
				box("flat", Vector3(x, 0.72, side * 0.955), Vector3(0.018, 0.52, 0.02), paint.darkened(0.55))
			for x: float in [-0.82, 0.18]:
				box("chrome", Vector3(x, 0.86, side * 0.975), Vector3(0.16, 0.03, 0.03), Color("A89E90"))
			for x: float in [-1.62, 1.66]:
				# The wheel stands in a dark arch.
				rod("flat", Vector3(x, 0.46, side * 0.86), Vector3(x, 0.46, side * 0.972), 0.43, 0.43, GLOOM, 18)
				within(Vector3(x, -drop * 0.6, side * 0.84), 90.0, func() -> void: tire(Vector3.ZERO, 0.35, 0.20))
			for x: float in [2.60]:
				rod("chrome", Vector3(x - 0.06, 0.74, side * 0.62), Vector3(x + 0.05, 0.74, side * 0.62), 0.13, 0.12, Color("A89E90"), 12)
				rod("glass", Vector3(x, 0.74, side * 0.62), Vector3(x + 0.07, 0.74, side * 0.62), 0.09, 0.08, Color("C9C2B0"), 12)
		_cabin(Vector2(-1.5, 0.92), Vector2(-0.98, 0.42), 0.97, 1.50, 0.86, 0.66, paint.lightened(0.18))
		box("chrome", Vector3(2.66, 0.44, 0), Vector3(0.12, 0.17, 1.86), Color("A0968A"))
		box("chrome", Vector3(-2.68, 0.46, 0), Vector3(0.12, 0.17, 1.86), Color("8F8579"))
		box("flat", Vector3(2.615, 0.62, 0), Vector3(0.03, 0.17, 1.0), GLOOM)
		for i in 7:
			box("chrome", Vector3(2.635, 0.62, -0.42 + i * 0.14), Vector3(0.02, 0.17, 0.02), Color("A0968A")))
	solid(Vector3(0, 0.52, 0), Vector3(5.2, 0.95, 1.9))
	solid(Vector3(-0.28, 1.15, 0), Vector3(1.9, 0.6, 1.5))


## Glass all round, pillars at the corners and a roof. `low` and `high` are the back and
## front ends at the waist and at the roof.
func _cabin(low: Vector2, high: Vector2, waist: float, roof: float, half_low: float, half_high: float, tint: Color) -> void:
	var a: Array[Vector3] = [Vector3(low.x, waist, half_low), Vector3(low.y, waist, half_low), Vector3(low.y, waist, -half_low), Vector3(low.x, waist, -half_low)]
	var b: Array[Vector3] = [Vector3(high.x, roof, half_high), Vector3(high.y, roof, half_high), Vector3(high.y, roof, -half_high), Vector3(high.x, roof, -half_high)]
	hull("glass", a, b, WINDOW.darkened(0.35))
	for i in 4:
		rod("metal", a[i], b[i], 0.05, 0.045, tint, 6)
		rod("chrome", a[i], a[(i + 1) % 4], 0.022, 0.022, Color("A0968A"), 4)
	for side: float in [-1.0, 1.0]:
		rod("metal", Vector3((low.x + low.y) * 0.5, waist, side * half_low * 1.005), Vector3((high.x + high.y) * 0.5, roof, side * half_high * 1.01), 0.04, 0.035, tint, 5)
	var middle := (high.x + high.y) * 0.5
	var long := high.y - high.x
	var top: Array[PackedVector3Array] = []
	for cut: Array in [[-0.56, 0.90, 0.015], [-0.5, 1.03, 0.05], [0.0, 1.06, 0.075], [0.5, 1.03, 0.05], [0.56, 0.90, 0.015]]:
		top.append(oval(middle + cut[0] * long, roof + 0.02, half_high * cut[1], cut[2], 3.5, 12))
	loft("metal", top, tint, true, 0.3)


## A round-fendered pickup from around 1950.
func pickup(paint: Color, wear := 0.45) -> void:
	var nose: Array[PackedVector3Array] = []
	for cut: Array in [[0.55, 0.92, 0.66, 0.36], [1.2, 0.92, 0.58, 0.37], [1.8, 0.89, 0.46, 0.35], [2.1, 0.84, 0.38, 0.30], [2.16, 0.82, 0.30, 0.22]]:
		nose.append(oval(cut[0], cut[1], cut[2], cut[3], 3.0, 16))
	loft("metal", nose, paint, true, wear)
	bevel("metal", Vector3(0.05, 0.86, 0), Vector3(1.25, 0.82, 1.56), paint, 0.08)
	_cabin(Vector2(-0.52, 0.66), Vector2(-0.40, 0.34), 1.25, 1.78, 0.74, 0.62, paint)
	for side: float in [-1.0, 1.0]:
		for wheel: Array in [[1.52, 0.86], [-1.55, 0.90]]:
			var fender: Array[PackedVector3Array] = []
			for i in 9:
				var turn := PI * i / 8.0
				var ahead := Vector3(cos(turn) * 0.60, 0.46 + sin(turn) * 0.44, 0)
				var out := Vector3(cos(turn), sin(turn), 0)
				var loop := PackedVector3Array()
				for k in 10:
					var way := TAU * k / 10.0
					loop.append(Vector3(wheel[0], 0, side * wheel[1]) + ahead + out * sin(way) * 0.06 + Vector3(0, 0, cos(way) * 0.21))
				fender.append(loop)
			loft("metal", fender, paint.darkened(0.06), true, wear)
			within(Vector3(wheel[0], 0, side * 0.86), 90.0, func() -> void: tire(Vector3.ZERO, 0.38, 0.2))
		box("metal", Vector3(0, 0.42, side * 0.90), Vector3(1.9, 0.06, 0.26), paint.darkened(0.2))
		box("metal", Vector3(-1.55, 0.92, side * 0.66), Vector3(1.95, 0.46, 0.06), paint)
		box("metal", Vector3(-1.55, 1.16, side * 0.66), Vector3(1.97, 0.05, 0.10), paint.lightened(0.1))
		rod("chrome", Vector3(1.86, 0.92, side * 0.62), Vector3(2.12, 0.92, side * 0.62), 0.10, 0.12, Color("A0968A"), 12)
		rod("glass", Vector3(2.12, 0.92, side * 0.62), Vector3(2.135, 0.92, side * 0.62), 0.10, 0.10, Color("C9C2B0"), 12)
	box("boards", Vector3(-1.55, 0.72, 0), Vector3(1.95, 0.05, 1.28), TIMBER)
	box("metal", Vector3(-2.52, 0.92, 0), Vector3(0.05, 0.46, 1.36), paint.darkened(0.08))
	for i in 5:
		box("chrome", Vector3(2.155, 0.66 + i * 0.075, 0), Vector3(0.03, 0.03, 0.52), Color("A0968A"))
	box("metal", Vector3(2.3, 0.46, 0), Vector3(0.08, 0.14, 1.6), RUST)
	box("flat", Vector3(-0.2, 0.42, 0), Vector3(4.4, 0.14, 0.9), GLOOM)
	solid(Vector3(0, 0.62, 0), Vector3(4.7, 1.1, 1.9))
	solid(Vector3(0.05, 1.45, 0), Vector3(1.1, 0.7, 1.4))


## A canvas-backed army lorry.
func army_truck() -> void:
	for side: float in [-1.0, 1.0]:
		for x: float in [2.1, -1.2, -2.35]:
			within(Vector3(x, 0, side * 0.92), 90.0, func() -> void: tire(Vector3.ZERO, 0.5, 0.3))
		box("metal", Vector3(2.15, 1.08, side * 0.90), Vector3(1.35, 0.08, 0.5), OLIVE.darkened(0.1))
		turned("metal", Vector3(1.28, 0.86, side * 0.90), Vector3(0.62, 0.06, 0.5), Vector3(0, 0, 42), OLIVE.darkened(0.12))
		rod("chrome", Vector3(2.78, 1.22, side * 0.72), Vector3(2.92, 1.22, side * 0.72), 0.11, 0.13, Color("8E8878"), 10)
	box("metal", Vector3(0, 0.72, 0), Vector3(6.0, 0.22, 0.9), DARK)
	bevel("metal", Vector3(2.1, 1.28, 0), Vector3(1.5, 0.72, 1.15), OLIVE, 0.09)
	for i in 7:
		box("metal", Vector3(2.87, 1.25, -0.42 + i * 0.14), Vector3(0.04, 0.56, 0.05), OLIVE.darkened(0.3))
	box("metal", Vector3(3.02, 0.74, 0), Vector3(0.12, 0.26, 2.1), OLIVE.darkened(0.15))
	bevel("metal", Vector3(0.75, 1.32, 0), Vector3(1.25, 0.95, 1.9), OLIVE, 0.06)
	_cabin(Vector2(0.14, 1.34), Vector2(0.2, 1.18), 1.78, 2.36, 0.92, 0.84, OLIVE)
	box("boards", Vector3(-1.75, 1.14, 0), Vector3(3.5, 0.12, 2.2), TIMBER.darkened(0.2))
	for side: float in [-1.0, 1.0]:
		for y: float in [1.36, 1.62]:
			box("boards", Vector3(-1.75, y, side * 1.08), Vector3(3.5, 0.2, 0.05), OLIVE.darkened(0.06))
	var tilt: Array[Vector3] = []
	for i in 11:
		var turn := PI * i / 10.0
		tilt.append(Vector3(0, 1.72 + pow(sin(turn), 0.6) * 1.05, cos(turn) * 1.12))
	for i in 10:
		for part in 4:
			var x0 := 0.0 - part * 0.875
			var dip := -0.05
			var a := tilt[i] + Vector3(x0, 0, 0)
			var b := tilt[i + 1] + Vector3(x0, 0, 0)
			var back := Vector3(-0.4375, dip * sin(PI * (i + 0.5) / 10.0), 0)
			var end := Vector3(-0.875, 0, 0)
			sheet("canvas", a + back, a, b, b + back, Color("8B8259"))
			sheet("canvas", a + end, a + back, b + back, b + end, Color("80784F"))
	solid(Vector3(0, 0.95, 0), Vector3(6.1, 1.5, 2.3))
	solid(Vector3(-1.05, 2.2, 0), Vector3(4.2, 1.1, 2.2))


## An open army runabout.
func jeep() -> void:
	for side: float in [-1.0, 1.0]:
		for x: float in [1.02, -1.02]:
			within(Vector3(x, 0, side * 0.62), 90.0, func() -> void: tire(Vector3.ZERO, 0.37, 0.18))
		box("metal", Vector3(1.05, 0.86, side * 0.62), Vector3(1.0, 0.05, 0.34), OLIVE.darkened(0.08))
		box("metal", Vector3(-0.55, 0.74, side * 0.68), Vector3(1.9, 0.44, 0.05), OLIVE)
		rod("chrome", Vector3(1.5, 0.82, side * 0.32), Vector3(1.58, 0.82, side * 0.32), 0.09, 0.09, Color("A0968A"), 10)
		bevel("canvas", Vector3(-0.35, 0.82, side * 0.34), Vector3(0.46, 0.14, 0.46), Color("80784F"), 0.04)
		turned("canvas", Vector3(-0.60, 1.06, side * 0.34), Vector3(0.1, 0.46, 0.46), Vector3(0, 0, 10), Color("80784F"))
	bevel("metal", Vector3(0.98, 0.78, 0), Vector3(1.05, 0.44, 0.86), OLIVE, 0.05)
	for i in 6:
		box("flat", Vector3(1.51, 0.76, -0.22 + i * 0.088), Vector3(0.02, 0.32, 0.04), GLOOM)
	box("metal", Vector3(-0.1, 0.5, 0), Vector3(2.9, 0.12, 1.3), OLIVE.darkened(0.2))
	box("metal", Vector3(-1.5, 0.74, 0), Vector3(0.05, 0.44, 1.36), OLIVE)
	box("metal", Vector3(1.66, 0.52, 0), Vector3(0.1, 0.14, 1.3), OLIVE.darkened(0.25))
	for z: float in [-0.62, 0.0, 0.62]:
		rod("metal", Vector3(0.46, 0.98, z), Vector3(0.34, 1.46, z), 0.022, 0.022, OLIVE, 5)
	rod("metal", Vector3(0.34, 1.46, -0.62), Vector3(0.34, 1.46, 0.62), 0.025, 0.025, OLIVE, 5)
	within(Vector3(-1.62, 0.42, 0.25), 0.0, func() -> void: tire(Vector3.ZERO, 0.35, 0.17))
	solid(Vector3(0, 0.6, 0), Vector3(3.2, 0.9, 1.5))


# Roadside

func picnic_table(spot: Vector3, yaw: float) -> void:
	within(spot, yaw, func() -> void:
		for i in 4:
			box("boards", Vector3(0, 0.75, -0.3 + i * 0.2), Vector3(1.8, 0.045, 0.18), TIMBER.lightened(0.06 * (i % 2)))
		for side: float in [-1.0, 1.0]:
			box("boards", Vector3(0, 0.44, side * 0.72), Vector3(1.8, 0.045, 0.26), TIMBER)
			for x: float in [-0.7, 0.7]:
				turned("boards", Vector3(x, 0.37, side * 0.36), Vector3(0.07, 0.86, 0.09), Vector3(side * -28, 0, 0), TIMBER.darkened(0.15))
		for x: float in [-0.7, 0.7]:
			box("boards", Vector3(x, 0.40, 0), Vector3(0.06, 0.09, 1.6), TIMBER.darkened(0.15))
		solid(Vector3(0, 0.38, 0), Vector3(1.8, 0.76, 0.8))
		for side: float in [-1.0, 1.0]:
			solid(Vector3(0, 0.23, side * 0.72), Vector3(1.8, 0.46, 0.26)))


## A flight of steps climbing towards -Z, with a smooth ramp under it for walking.
func steps(low: Vector3, rise: float, run: float, wide: float, kind: String, tint: Color) -> void:
	var count := maxi(1, roundi(rise / 0.18))
	for i in count:
		var y := rise * (i + 1) / count
		var z := low.z - run * (i + 0.5) / count
		if kind == "metal":
			box(kind, Vector3(low.x, low.y + y - 0.025, z), Vector3(wide, 0.05, run / count + 0.03), tint)
		else:
			box(kind, Vector3(low.x, low.y + y * 0.5, z), Vector3(wide, y, run / count), tint)
	slope(low, low + Vector3(0, rise, -run), wide, 0.16)


## A round-topped handrail through the points, with posts down to `drop` below it.
func railing(points: Array[Vector3], tint: Color, drop := 1.0, blocked := true) -> void:
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var long := a.distance_to(b)
		rod("metal", a, b, 0.024, 0.024, tint, 6)
		rod("metal", a - Vector3(0, drop * 0.5, 0), b - Vector3(0, drop * 0.5, 0), 0.016, 0.016, tint, 5)
		var posts := maxi(1, roundi(long / 1.5))
		for k in posts + 1:
			var p := a.lerp(b, float(k) / posts)
			rod("metal", p, p - Vector3(0, drop, 0), 0.02, 0.02, tint, 5)
		if blocked:
			# Upright ends, unlike a tilted box, so a stair rail does not reach out over its landing.
			var mid := (a + b) * 0.5
			var thick := Vector3(a.z - b.z, 0, b.x - a.x).normalized() * 0.03
			var bar := ConvexPolygonShape3D.new()
			var corners := PackedVector3Array()
			for end: Vector3 in [a - mid, b - mid]:
				for low: float in [0.0, drop]:
					corners.append_array([end + thick - Vector3(0, low, 0), end - thick - Vector3(0, low, 0)])
			bar.points = corners
			add_solid(bar, Transform3D(Basis.IDENTITY, mid))


# Buildings

## A wall from one spot to another with openings in it. Its outer face is on the right of the
## way from `from` to `to` turned towards you, so a front wall runs left to right.
## Openings are [start, end, sill, head, fill, tint], where fill is "" for a way through,
## "glass" for a window, "door" for a door that stays shut, or "board" for one nailed up.
func wall(from: Vector3, to: Vector3, high: float, tint: Color, openings: Array = [], kind := "plaster", thick := 0.2, inner := Color.TRANSPARENT) -> void:
	var along := (to - from).normalized()
	var long := from.distance_to(to)
	framed(Transform3D(Basis(along, Vector3.UP, along.cross(Vector3.UP)), from), func() -> void:
		var x := 0.0
		for hole: Array in openings:
			_pier(x, hole[0], 0.0, high, thick, kind, tint, inner)
			_pier(hole[0], hole[1], 0.0, hole[2], thick, kind, tint, inner)
			_pier(hole[0], hole[1], hole[3], high, thick, kind, tint, inner)
			_fill(hole, thick)
			x = hole[1]
		_pier(x, long, 0.0, high, thick, kind, tint, inner))


func _pier(x0: float, x1: float, y0: float, y1: float, thick: float, kind: String, tint: Color, inner: Color) -> void:
	if x1 - x0 < 0.01 or y1 - y0 < 0.01:
		return
	var middle := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0)
	var size := Vector3(x1 - x0, y1 - y0, thick)
	solid(middle, size)
	if inner.a == 0.0:
		box(kind, middle, size, tint)
		return
	box(kind, middle + Vector3(0, 0, thick * 0.25), Vector3(size.x, size.y, thick * 0.5), tint)
	box("plaster", middle - Vector3(0, 0, thick * 0.25), Vector3(size.x, size.y, thick * 0.5), inner)


func _fill(hole: Array, thick: float) -> void:
	var wide: float = hole[1] - hole[0]
	var tall: float = hole[3] - hole[2]
	var middle := Vector3((hole[0] + hole[1]) * 0.5, (hole[2] + hole[3]) * 0.5, 0)
	var fill: String = hole[4]
	var tint: Color = hole[5] if hole.size() > 5 else WHITE
	# A frame that stands a little proud of the wall.
	for side: float in [-1.0, 1.0]:
		box("flat", middle + Vector3(side * (wide * 0.5 - 0.03), 0, 0), Vector3(0.07, tall, thick + 0.06), tint)
	box("flat", Vector3(middle.x, hole[3] - 0.03, 0), Vector3(wide, 0.07, thick + 0.06), tint)
	if fill == "":
		return
	solid(middle, Vector3(wide, tall, 0.08))
	match fill:
		"glass":
			box("flat", Vector3(middle.x, hole[2] + 0.02, 0.03), Vector3(wide + 0.1, 0.06, thick + 0.12), tint)
			# Only the outside shows. The panes mirror the sky from there and are clear from indoors.
			var x := Vector3(wide * 0.5 - 0.05, 0, 0)
			var y := Vector3(0, tall * 0.5 - 0.03, 0)
			quad("glass", middle - x - y, middle + x - y, middle + x + y, middle - x + y, WINDOW)
			for i in range(1, maxi(1, roundi(wide / 1.1))):
				box("flat", Vector3(hole[0] + wide * i / roundi(wide / 1.1), middle.y, 0), Vector3(0.05, tall, 0.06), tint)
		"door":
			box("boards", middle, Vector3(wide - 0.1, tall - 0.04, 0.05), tint)
			box("flat", middle + Vector3(0, tall * 0.22, 0.03), Vector3(wide * 0.6, tall * 0.28, 0.015), tint.lightened(0.10))
			box("flat", middle + Vector3(0, -tall * 0.22, 0.03), Vector3(wide * 0.6, tall * 0.34, 0.015), tint.lightened(0.10))
			box("chrome", middle + Vector3(wide * 0.36, -0.05, 0.05), Vector3(0.05, 0.05, 0.07), Color("A89E90"))
		"board":
			box("flat", middle - Vector3(0, 0, 0.03), Vector3(wide - 0.1, tall - 0.06, 0.02), GLOOM)
			var planks := maxi(2, roundi(tall / 0.24))
			for i in planks:
				if (i * 7 + int(wide * 10.0)) % 5 == 0:
					continue
				turned("boards", Vector3(middle.x, hole[2] + (i + 0.5) * tall / planks, thick * 0.5 + 0.02), Vector3(wide + 0.15, 0.19, 0.03), Vector3(0, 0, 3.0 * sin(i * 2.3)), TIMBER.darkened(0.06 * (i % 3)))
