extends "res://scripts/team_site.gd"
## Arcade: a dark games hall whose floor is one giant pinball table. Mushroom bumpers, slingshots,
## flippers and a chrome ball are the cover; cabinets line the walls and a lit backglass fills each end.
## Everything solid is the same after half a turn, except the ball, which sits dead centre.

const NIGHT := Color("1B1838")
const NIGHT_B := Color("232047")
const WALL := Color("2A2352")
const TRIM := Color("4A3B84")
const TABLE := Color("26406F")
const TABLE_B := Color("2B4A7E")
const PINK := Color("F0408F")
const CYAN := Color("35D6E6")
const LEMON := Color("FFD23E")
const LIME := Color("7BE05A")
const CREAM := Color("F3E9D8")
const CHROME := Color("AEB9CC")
const CHROME_DARK := Color("5C6680")
const RUBBER := Color("D8443F")
const INK := Color("12102A")
const X := 10.4
const Z := 13.4
const BEND := 5.0
const TOP := 7.4
const TINTS: Array[Color] = [PINK, CYAN, LEMON, LIME]

var _dice := RandomNumberGenerator.new()


func _init() -> void:
	map_id = "arcade"
	mode_id = ""
	_dice.seed = 77


func _light() -> void:
	_air(Color("0C0A1E"), Color("A29BE0"), 0.80, Color("1A1540"), 0.004)
	_sun(Vector3(0.22, 1.0, 0.30), Color("E2DCFF"), 0.62, 45.0)
	_lamp(Vector3(-7.4, 2.8, -8.0), PINK, 1.5, 9.0)
	_lamp(Vector3(7.4, 2.8, 8.0), PINK, 1.5, 9.0)
	_lamp(Vector3(7.8, 2.8, -6.5), CYAN, 1.5, 9.0)
	_lamp(Vector3(-7.8, 2.8, 6.5), CYAN, 1.5, 9.0)
	_lamp(Vector3(0, 4.6, -10.5), LEMON, 1.1, 8.0)
	_lamp(Vector3(0, 4.6, 10.5), LEMON, 1.1, 8.0)


func _half(h: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI * h), Vector3.ZERO)


func _build() -> void:
	_block(Vector3(-16, -2, -18), Vector3(16, 0, 18))
	_table()
	_ball()
	for h in 2:
		_kit.frame = _half(h)
		_bumper(Vector3(4.3, 0, 2.7), 1.05, PINK)
		_bumper(Vector3(-4.9, 0, 2.2), 1.05, CYAN)
		_sling(h)
		_flipper(Vector3(3.6, 0, 10.0), 2.62)
		_targets(Vector3(8.9, 0, 5.6))
		_side(h)
		_corner(h)
		_backglass(h)
	_kit.frame = Transform3D.IDENTITY
	_roof()


# --- Table ------------------------------------------------------------------------------------

func _table() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	for ix in 6:
		for iz in 8:
			var x := -X - 0.4 + ix * 3.6
			var z := -Z - 0.4 + iz * 3.45
			_flat(x, z, x + 3.6, z + 3.45, 0.0, TABLE if (ix + iz) % 2 else TABLE_B)
	# A sixteen-point star under the ball, then rings.
	for k in 16:
		var a := TAU * k / 16.0
		var b := TAU * (k + 0.5) / 16.0
		var c := TAU * (k - 0.5) / 16.0
		var tip := Vector3(cos(a), 0, sin(a)) * (3.5 if k % 2 == 0 else 2.7) + Vector3.UP * 0.012
		var mid := Vector3.UP * 0.012
		var p := Vector3(cos(b), 0, sin(b)) * 1.9 + Vector3.UP * 0.012
		var q := Vector3(cos(c), 0, sin(c)) * 1.9 + Vector3.UP * 0.012
		_kit._tri(mid, p, tip, Vector3.UP, LEMON if k % 2 == 0 else PINK)
		_kit._tri(mid, tip, q, Vector3.UP, LEMON.darkened(0.16) if k % 2 == 0 else PINK.darkened(0.16))
	_ring(Vector3.ZERO, 3.75, 3.95, CREAM)
	for h in 2:
		_kit.frame = _half(h)
		_ring(Vector3(4.3, 0, 2.7), 1.35, 1.6, PINK)
		_ring(Vector3(-4.9, 0, 2.2), 1.35, 1.6, CYAN)
		# Lit lane arrows and round inserts, as on a real playfield.
		for lane: Array in [[-7.6, 6.6, LIME], [7.0, 8.6, CYAN], [0.0, 7.4, LEMON]]:
			for k in 3:
				var z: float = lane[1] - k * 0.85
				_kit.batch = "glow"
				_kit._tri(Vector3(lane[0] - 0.36, 0.014, z), Vector3(lane[0] + 0.36, 0.014, z), Vector3(lane[0], 0.014, z - 0.62), Vector3.UP, (lane[2] as Color).darkened(0.10 + 0.14 * k))
		for k in 5:
			var a := PI * (0.24 + 0.13 * k)
			_disc(Vector3(cos(a) * 5.6, 0.014, sin(a) * 5.6 - 0.2), 0.30, TINTS[k % 4].darkened(0.12))
		_kit.batch = "floor"
		# A sweeping inlay from the start line round each side.
		for s: float in [-1.0, 1.0]:
			for k in 16:
				var a := PI * 0.5 * k / 16.0
				var b := PI * 0.5 * (k + 1) / 16.0
				var p := Vector3(s * (2.2 + sin(a) * 6.6), 0.008, 12.6 - (1.0 - cos(a)) * 8.6)
				var q := Vector3(s * (2.2 + sin(b) * 6.6), 0.008, 12.6 - (1.0 - cos(b)) * 8.6)
				var side := Vector3(-(q - p).z, 0, (q - p).x).normalized() * 0.16
				_kit.quad(p - side, p + side, q + side, q - side, Vector3.UP, PINK if s < 0.0 else CYAN)
		_flat(-1.9, 10.9, 1.9, 11.06, 0.016, BLUE if h == 0 else ORANGE)
	_kit.frame = Transform3D.IDENTITY
	_kit.ground_shade = true


func _ring(at: Vector3, inner: float, outer: float, color: Color) -> void:
	for k in 32:
		var a := TAU * k / 32.0
		var b := TAU * (k + 1) / 32.0
		var p := Vector3(cos(a), 0, sin(a))
		var q := Vector3(cos(b), 0, sin(b))
		_kit.quad(at + p * inner + Vector3.UP * 0.010, at + q * inner + Vector3.UP * 0.010, at + q * outer + Vector3.UP * 0.010, at + p * outer + Vector3.UP * 0.010, Vector3.UP, color)


func _disc(at: Vector3, r: float, color: Color) -> void:
	for k in 14:
		var a := TAU * k / 14.0
		var b := TAU * (k + 1) / 14.0
		_kit._tri(at, at + Vector3(cos(a), 0, sin(a)) * r, at + Vector3(cos(b), 0, sin(b)) * r, Vector3.UP, color)


# --- Cover --------------------------------------------------------------------------------------

## The ball: painted chrome, with the hall's lights drawn into it as bands.
func _ball() -> void:
	const R := 1.55
	_pillar(Vector3.ZERO, R * 0.98, 3.1)
	_kit.batch = "main"
	_kit.ground_shade = false
	const ROWS := 18
	const ROUND := 32
	var bands: Array[Color] = [INK, NIGHT_B, TABLE, CHROME_DARK, PINK.darkened(0.25), CHROME_DARK, CHROME, CREAM, CHROME, CHROME_DARK, NIGHT_B, CYAN.darkened(0.25), CHROME_DARK, CHROME, CREAM, CHROME, CHROME, CREAM]
	for i in ROWS:
		for k in ROUND:
			var p := _on_ball(i, k, ROWS, ROUND, R)
			var q := _on_ball(i, k + 1, ROWS, ROUND, R)
			var r := _on_ball(i + 1, k + 1, ROWS, ROUND, R)
			var t := _on_ball(i + 1, k, ROWS, ROUND, R)
			var out := (p + q + r + t) * 0.25 - Vector3.UP * R
			var row := clampi(i + roundi(sin(k * TAU / ROUND * 2.0) * 0.9), 0, ROWS - 1)
			if i > 0:
				_kit._tri(p, q, r, out, bands[row])
			if i < ROWS - 1:
				_kit._tri(p, r, t, out, bands[row])
			elif i == ROWS - 1:
				_kit._tri(p, q, t, out, bands[row])
			if i == 0:
				_kit._tri(p, r, t, out, bands[row])
	_kit.ground_shade = true


func _on_ball(i: int, k: int, rows: int, round_: int, r: float) -> Vector3:
	var up := PI * i / rows - PI * 0.5
	var a := TAU * k / round_
	return Vector3(cos(up) * cos(a), sin(up) + 1.0, cos(up) * sin(a)) * r


## A mushroom bumper: skirt, stem and a wide lit cap.
func _bumper(at: Vector3, r: float, tint: Color) -> void:
	_pillar(at, r, 2.55)
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.16, r + 0.04, INK, 24)
	_kit.tube(at + Vector3.UP * 0.16, at + Vector3.UP * 0.62, r, CREAM, 24, r * 0.92)
	_kit.tube(at + Vector3.UP * 0.62, at + Vector3.UP * 0.80, r * 1.0, RUBBER, 24)
	_kit.tube(at + Vector3.UP * 0.80, at + Vector3.UP * 1.95, r * 0.90, tint.darkened(0.35), 24)
	for k in 12:
		var a := TAU * k / 12.0
		_kit.box(at + Vector3(cos(a), 0, sin(a)) * r * 0.90 + Vector3.UP * 1.38, Vector3(0.05, 1.12, 0.14), CREAM, Basis(Vector3.UP, -a), 0.0)
	_kit.batch = "glow"
	_kit.tube(at + Vector3.UP * 1.95, at + Vector3.UP * 2.06, r * 1.0, CREAM, 24)
	_kit.batch = "main"
	_kit.ground_shade = false
	_kit.tube(at + Vector3.UP * 2.06, at + Vector3.UP * 2.34, r * 1.22, tint, 24, r * 1.12)
	_kit.tube(at + Vector3.UP * 2.34, at + Vector3.UP * 2.56, r * 1.12, tint.lightened(0.10), 24, r * 0.72)
	_kit.batch = "glow"
	for k in 10:
		var a := TAU * k / 10.0
		_kit.box(at + Vector3(cos(a), 0, sin(a)) * r * 1.18 + Vector3.UP * 2.2, Vector3(0.05, 0.12, 0.26), CREAM, Basis(Vector3.UP, -a), 0.0)
	_disc(at + Vector3.UP * 2.575, r * 0.62, LEMON)
	_kit.batch = "main"
	_kit.ground_shade = true


## A slingshot: a low rubber-bound triangle beside the start.
func _sling(_h: int) -> void:
	var ring := PackedVector2Array([Vector2(-3.0, 8.0), Vector2(-5.5, 6.7), Vector2(-5.8, 6.2), Vector2(-5.6, 5.1), Vector2(-5.2, 5.0), Vector2(-2.7, 7.4), Vector2(-2.6, 7.8)])
	var points := PackedVector3Array()
	for p in ring:
		points.append(Vector3(p.x, 0, p.y))
		points.append(Vector3(p.x, 1.12, p.y))
	_hull(points)
	var mid := Vector2.ZERO
	for p in ring:
		mid += p / ring.size()
	_kit.batch = "props"
	_kit.plate(_about(ring, mid, 0.98), 0.0, 0.34, INK)
	_kit.plate(ring, 0.34, 0.60, RUBBER)
	_kit.plate(_about(ring, mid, 0.94), 0.60, 0.98, PINK.darkened(0.2))
	_kit.plate(_about(ring, mid, 0.99), 0.98, 1.12, CREAM)
	_kit.plate(_about(ring, mid, 0.78), 1.12, 1.135, PINK)
	_kit.batch = "glow"
	for i in ring.size():
		var p := _about(ring, mid, 0.62)[i]
		if i in [0, 2, 4]:
			_disc(Vector3(p.x, 1.15, p.y), 0.13, LEMON)


func _about(ring: PackedVector2Array, mid: Vector2, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in ring:
		out.append(mid + (p - mid) * by)
	return out


## A big flipper, waist high, pivoting on a round post.
func _flipper(at: Vector3, turn: float) -> void:
	var back := _kit.frame
	_kit.frame = back * Transform3D(Basis(Vector3.UP, turn), at)
	var ring := PackedVector2Array()
	for k in 9:
		var a := PI * 0.5 + PI * k / 8.0
		ring.append(Vector2(cos(a), sin(a)) * 0.42)
	for k in 7:
		var a := -PI * 0.5 + PI * k / 6.0
		ring.append(Vector2(2.1 + cos(a) * 0.24, sin(a) * 0.24))
	var points := PackedVector3Array()
	for i in range(0, ring.size(), 2):
		points.append(Vector3(ring[i].x, 0, ring[i].y))
		points.append(Vector3(ring[i].x, 1.12, ring[i].y))
	_hull(points)
	_kit.batch = "props"
	_kit.plate(_about(ring, Vector2(0.9, 0), 0.97), 0.0, 0.26, INK)
	_kit.plate(ring, 0.26, 0.86, CREAM)
	_kit.plate(_about(ring, Vector2(0.9, 0), 1.03), 0.44, 0.70, RUBBER)
	_kit.plate(_about(ring, Vector2(0.9, 0), 0.97), 0.86, 1.10, LEMON)
	_kit.tube(Vector3(0, 1.10, 0), Vector3(0, 1.16, 0), 0.24, CHROME, 14)
	_kit.frame = back


## A bank of drop targets against the side rail.
func _targets(at: Vector3) -> void:
	_solid(at + Vector3(0, 0.95, 0), Vector3(0.7, 1.9, 2.5))
	_kit.batch = "props"
	_brick(at + Vector3(-0.35, 0, -1.25), at + Vector3(0.35, 0.3, 1.25), CHROME_DARK, 0.04)
	_brick(at + Vector3(-0.20, 0.3, -1.23), at + Vector3(0.33, 1.84, 1.23), WALL, 0.0)
	for k in 4:
		var z := -0.9 + k * 0.6
		_brick(at + Vector3(-0.34, 0.34, z - 0.26), at + Vector3(-0.18, 1.72, z + 0.26), TINTS[k], 0.03)
		_kit.box(at + Vector3(-0.35, 1.2, z), Vector3(0.02, 0.26, 0.26), CREAM, Basis(Vector3.RIGHT, PI * 0.25), 0.0)
	_brick(at + Vector3(-0.35, 1.76, -1.25), at + Vector3(0.35, 1.9, 1.25), CHROME, 0.03)


# --- Walls ------------------------------------------------------------------------------------------

func _along(h: int, a: Vector3, b: Vector3) -> float:
	var way := (b - a).normalized()
	_kit.frame = _half(h) * Transform3D(Basis(way, Vector3.UP, way.cross(Vector3.UP)), a)
	return a.distance_to(b)


## The long wall: a row of cabinets, a chrome ball rail in front and a neon wave above.
func _side(h: int) -> void:
	var long := _along(h, Vector3(X, 0, -Z + BEND), Vector3(X, 0, Z - BEND))
	_block(Vector3(-0.3, 0, -1.2), Vector3(long + 0.3, 10, 0))
	_kit.batch = "main"
	_brick(Vector3(-0.2, 0, -1.2), Vector3(long + 0.2, TOP, -0.95), WALL, 0.0)
	_kit.ground_shade = false
	for i in 9:
		_brick(Vector3(i * long / 8.0 - 0.09, 2.5, -0.95), Vector3(i * long / 8.0 + 0.09, TOP, -0.85), TRIM, 0.0)
	_kit.ground_shade = true
	var n := 16
	for i in n:
		_cabinet(Vector3((i + 0.5) * long / n, 0, -0.95), long / n - 0.10, i + h * 5)
	_kit.batch = "main"
	_kit.tube(Vector3(-0.1, 0.34, -0.05), Vector3(long + 0.1, 0.34, -0.05), 0.07, CHROME, 8)
	for i in 9:
		_kit.tube(Vector3(i * long / 8.0, 0, -0.05), Vector3(i * long / 8.0, 0.34, -0.05), 0.05, CHROME_DARK, 6)
	# Neon wave.
	_kit.batch = "glow"
	for line in 2:
		var last := Vector3.INF
		for k in 49:
			var x := long * k / 48.0
			var p := Vector3(x, 4.7 + line * 0.55 + 0.5 * sin(x * 0.95 + line * 1.1), -0.80)
			if last != Vector3.INF:
				_kit.tube(last, p, 0.045, PINK if line == 0 else CYAN, 5, -1.0, false)
			last = p


func _cabinet(at: Vector3, wide: float, number: int) -> void:
	var tint: Color = TINTS[(number * 3) % 4]
	var w := wide * 0.5
	_kit.batch = "main"
	_brick(at + Vector3(-w, 0, 0), at + Vector3(w, 0.95, 0.72), tint.darkened(0.42), 0.02)
	_brick(at + Vector3(-w, 0.95, 0), at + Vector3(w, 2.3, 0.40), INK, 0.0)
	for e: float in [-1.0, 1.0]:
		_brick(at + Vector3(e * w - 0.04, 0.0, 0), at + Vector3(e * w + 0.04, 2.36, 0.78), tint.darkened(0.12), 0.0)
	_kit.box(at + Vector3(0, 1.0, 0.62), Vector3(wide - 0.08, 0.07, 0.34), CHROME_DARK, Basis(Vector3.RIGHT, 0.18), 0.0)
	_kit.box(at + Vector3(-w * 0.45, 1.10, 0.62), Vector3(0.05, 0.16, 0.05), CREAM, Basis.IDENTITY, 0.0)
	for k in 3:
		_kit.box(at + Vector3(w * (0.05 + k * 0.28), 1.05, 0.62), Vector3(0.07, 0.05, 0.07), TINTS[k], Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(0, 0.5, 0.73), Vector3(wide * 0.36, 0.42, 0.03), INK, Basis.IDENTITY, 0.0)
	_kit.batch = "glow"
	var low := at + Vector3(-w + 0.10, 1.16, 0.46)
	var high := at + Vector3(w - 0.10, 1.84, 0.42)
	_kit.quad(low, Vector3(high.x, low.y, low.z), high, Vector3(low.x, high.y, high.z), Vector3.BACK, [Color("18365E"), Color("3A1A52"), Color("14463F")][number % 3])
	# A different little picture on each screen.
	for k in 9:
		var u := _dice.randf_range(0.1, 0.9)
		var v := _dice.randf_range(0.12, 0.88)
		if number % 3 == 0:
			u = 0.14 + 0.18 * (k % 5); v = 0.75 - 0.2 * int(k / 5.0)
		_kit.box(at + Vector3(lerpf(-w + 0.12, w - 0.12, u), lerpf(1.2, 1.8, v), 0.46), Vector3(0.09, 0.07, 0.02), TINTS[(number + k) % 4], Basis.IDENTITY, 0.0)
	_kit.quad(at + Vector3(-w + 0.05, 1.98, 0.44), at + Vector3(w - 0.05, 1.98, 0.44), at + Vector3(w - 0.05, 2.28, 0.60), at + Vector3(-w + 0.05, 2.28, 0.60), Vector3.BACK, tint)
	_kit.batch = "main"
	_brick(at + Vector3(-w, 2.30, 0), at + Vector3(w, 2.38, 0.66), INK, 0.0)


## Round corners, as on a table: curved rail, padded wall, and a stack of rings of light.
func _corner(h: int) -> void:
	_kit.frame = _half(h)
	for s: float in [-1.0, 1.0]:
		var heart := Vector3(s * (X - BEND), 0, Z - BEND)
		var last := Vector3.INF
		for k in 9:
			var a := PI * 0.5 * k / 8.0
			var p := heart + Vector3(s * cos(a), 0, sin(a)) * BEND
			if last != Vector3.INF:
				var way := (p - last).normalized()
				var turn := Basis(way, Vector3.UP, way.cross(Vector3.UP))
				var mid := (p + last) * 0.5
				var out := (mid - heart).normalized()
				var long := p.distance_to(last)
				_solid(mid + out * 0.6 + Vector3.UP * 5.0, Vector3(long + 0.3, 10, 1.2), turn)
				_kit.batch = "main"
				_kit.box(mid + out * 0.15 + Vector3.UP * TOP * 0.5, Vector3(long + 0.06, TOP, 0.3), WALL if k % 2 else TRIM.darkened(0.25), turn, 0.0)
				_kit.box(mid - out * 0.02 + Vector3.UP * 0.55, Vector3(long + 0.02, 1.1, 0.12), RUBBER if k % 2 else CREAM, turn, 0.02)
				_kit.batch = "glow"
				for r in 3:
					_kit.box(mid - out * 0.03 + Vector3.UP * (1.7 + r * 0.8), Vector3(long + 0.02, 0.10, 0.06), TINTS[(r + (1 if s > 0.0 else 0)) % 4], turn, 0.0)
			last = p


## The end wall: a huge lit backglass with a planet, a score and the hall's name.
func _backglass(h: int) -> void:
	var tint := BLUE if h == 0 else ORANGE
	var wide := X - BEND
	_block(Vector3(-wide - 0.4, 0, Z), Vector3(wide + 0.4, 10, Z + 1.2))
	_kit.batch = "main"
	_brick(Vector3(-wide - 0.1, 0, Z), Vector3(wide + 0.1, TOP, Z + 0.5), WALL, 0.0)
	_brick(Vector3(-wide, 0, Z - 0.12), Vector3(wide, 1.0, Z), INK, 0.0)
	_brick(Vector3(-wide, 0.92, Z - 0.2), Vector3(wide, 1.06, Z), CHROME, 0.02)
	_kit.batch = "glow"
	for k in 12:
		_kit.box(Vector3(-wide + 0.45 + k * (wide * 2.0 - 0.9) / 11.0, 0.5, Z - 0.13), Vector3(0.22, 0.22, 0.03), tint if k % 2 else CREAM, Basis(Vector3.BACK, PI * 0.25), 0.0)
	_kit.ground_shade = false
	# Picture: night gradient, sun, a ringed planet, a rocket trail.
	for k in 6:
		_kit.quad(Vector3(-wide + 0.3, 1.5 + k * 0.72, Z - 0.02), Vector3(wide - 0.3, 1.5 + k * 0.72, Z - 0.02), Vector3(wide - 0.3, 2.22 + k * 0.72, Z - 0.02), Vector3(-wide + 0.3, 2.22 + k * 0.72, Z - 0.02), Vector3.FORWARD, PINK.darkened(0.30).lerp(Color("241B5E"), k / 5.0))
	var hub := Vector3(1.9, 3.7, Z - 0.05)
	for k in 24:
		var a := TAU * k / 24.0
		var b := TAU * (k + 1) / 24.0
		_kit._tri(hub, hub + Vector3(cos(a), sin(a), 0) * 1.25, hub + Vector3(cos(b), sin(b), 0) * 1.25, Vector3.FORWARD, LEMON if sin(a) > -0.2 else LEMON.darkened(0.2))
		var tilt := Basis(Vector3.BACK, 0.35)
		_kit.quad(hub + tilt * Vector3(cos(a) * 1.65, sin(a) * 0.42, -0.03), hub + tilt * Vector3(cos(b) * 1.65, sin(b) * 0.42, -0.03), hub + tilt * Vector3(cos(b) * 2.1, sin(b) * 0.58, -0.03), hub + tilt * Vector3(cos(a) * 2.1, sin(a) * 0.58, -0.03), Vector3.FORWARD, CYAN)
	for k in 26:
		var p := Vector3(_dice.randf_range(-wide + 0.5, wide - 0.5), _dice.randf_range(3.0, 5.6), Z - 0.035)
		_kit.box(p, Vector3.ONE * _dice.randf_range(0.04, 0.10) * Vector3(1, 1, 0.1), CREAM, Basis(Vector3.BACK, PI * 0.25), 0.0)
	for k in 9:
		_kit.quad(Vector3(-wide + 0.4 + k * 1.15, 1.52, Z - 0.05), Vector3(-wide + 1.3 + k * 1.15, 1.52, Z - 0.05), Vector3(-wide + 1.3 + k * 1.15, 1.85 + 0.55 * absf(sin(k * 1.9)), Z - 0.05), Vector3(-wide + 0.4 + k * 1.15, 1.85 + 0.55 * absf(sin(k * 1.9)), Z - 0.05), Vector3.FORWARD, NIGHT)
	_kit.batch = "main"
	for y: float in [1.42, 5.9]:
		_brick(Vector3(-wide + 0.15, y, Z - 0.16), Vector3(wide - 0.15, y + 0.16, Z), CHROME, 0.02)
	for e: float in [-1.0, 1.0]:
		_brick(Vector3(e * (wide - 0.22) - 0.08, 1.42, Z - 0.16), Vector3(e * (wide - 0.22) + 0.08, 6.06, Z), CHROME, 0.02)
	_words("ARCADE", Vector3(-2.35, 4.55, Z - 0.10), 180.0, 215, CREAM)
	_brick(Vector3(-4.3, 2.75, Z - 0.09), Vector3(-0.3, 3.45, Z - 0.03), INK, 0.0)
	_words("1 0 2 4 8 0 0", Vector3(-2.3, 3.10, Z - 0.11), 180.0, 120, LEMON)
	_kit.batch = "glow"
	for k in 22:
		_kit.box(Vector3(-wide + 0.5 + k * (wide * 2.0 - 1.0) / 21.0, 6.35, Z - 0.05), Vector3(0.20, 0.20, 0.10), TINTS[k % 4], Basis.IDENTITY, 0.0)
	_kit.ground_shade = true


# --- Roof ---------------------------------------------------------------------------------------------

func _roof() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	_kit.quad(Vector3(-X - 1.2, TOP, -Z - 1), Vector3(X + 1.2, TOP, -Z - 1), Vector3(X + 1.2, TOP, Z + 1), Vector3(-X - 1.2, TOP, Z + 1), Vector3.DOWN, NIGHT)
	for i in 9:
		_kit.box(Vector3(0, TOP - 0.18, -12.0 + i * 3.0), Vector3(X * 2.0 + 1.0, 0.34, 0.26), NIGHT_B, Basis.IDENTITY, 0.0)
	# Hoops of neon that shrink toward the ball, hung on thin rods.
	for spec: Array in [[5.6, 6.9, PINK], [4.2, 6.45, CYAN], [2.8, 6.0, LEMON]]:
		var r: float = spec[0]
		var y: float = spec[1]
		_kit.batch = "glow"
		for k in 40:
			var a := TAU * k / 40.0
			var b := TAU * (k + 1) / 40.0
			_kit.tube(Vector3(cos(a) * r, y, sin(a) * r), Vector3(cos(b) * r, y, sin(b) * r), 0.07, spec[2], 6, -1.0, false)
		_kit.batch = "far"
		for k in 6:
			var a := TAU * k / 6.0
			_kit.tube(Vector3(cos(a) * r, y, sin(a) * r), Vector3(cos(a) * r, TOP, sin(a) * r), 0.02, CHROME_DARK, 4)
	for s: float in [-1.0, 1.0]:
		_kit.batch = "glow"
		_kit.box(Vector3(s * 7.6, TOP - 0.40, 0), Vector3(0.12, 0.08, 20.0), PINK if s < 0.0 else CYAN, Basis.IDENTITY, 0.0)
	_kit.ground_shade = true
