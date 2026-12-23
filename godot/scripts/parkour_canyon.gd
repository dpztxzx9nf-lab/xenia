extends "res://scripts/team_site.gd"
## What Parkour Rush looks like: rock stacks capped with timber decks, crossing a red canyon toward a
## natural arch, with hot-air balloons drifting over it. The mode owns every deck body; each deck is
## drawn at its body's exact size.

const ROCK := Color("B5553A")
const ROCK_B := Color("A34A34")
const ROCK_C := Color("C76A45")
const ROCK_D := Color("8C3E30")
const CREAMY := Color("DDA877")
const SHADE := Color("6A3129")
const PLANK := Color("B07C50")
const PLANK_B := Color("A27047")
const BEAM := Color("6E4430")
const TEALISH := Color("1F9A94")
const PALE := Color("F2E2C4")
const YOLK := Color("F0B23C")
const NAVY := Color("2D4A7A")
const ROSE := Color("D9486A")
const SAGE := Color("6F8E5A")
const RIVER := Color("3D9CA8")
const SUN := Vector3(0.66, 0.62, 0.42)
const BED := -30.0

var route: Array[Vector3] = []
var sizes: Array[Vector2] = []
var _dice := RandomNumberGenerator.new()
var _afloat: Array[Node3D] = []
var _age := 0.0


func _init() -> void:
	map_id = "parkour_rush"
	mode_id = ""
	_dice.seed = 51


func _light() -> void:
	_sky("res://shaders/desert_sky.gdshader", {"sun_way": SUN})
	_air(Color("E8C8A8"), Color("C9CFE6"), 0.58, Color("E9C3A2"), 0.0035)
	_sun(SUN, Color("FFE2BC"), 0.80, 70.0)


func _build() -> void:
	for i in route.size():
		if i != 3:
			_stack(i)
	_canyon()
	_arch()
	_rail_posts()
	for spec: Array in [[Vector3(-19, 13, -44), 5.0, TEALISH, PALE], [Vector3(24, 20, -62), 6.0, ROSE, YOLK], [Vector3(-34, 26, -88), 6.5, NAVY, PALE],
			[Vector3(13, 30, -110), 6.0, YOLK, TEALISH], [Vector3(-15, 17, 24), 5.0, ROSE, PALE], [Vector3(38, 14, -20), 5.5, NAVY, YOLK]]:
		var node := Node3D.new()
		node.position = spec[0]
		var kit := Kit.new()
		_balloon(kit, Vector3.ZERO, spec[1], spec[2], spec[3], true)
		kit.commit(node, Kit.painted(), ["far"])
		add_child(node)
		_afloat.append(node)


## The far balloons bob a little. Looks only.
func _process(delta: float) -> void:
	_age += delta
	for i in _afloat.size():
		_afloat[i].position.y += sin(_age * 0.35 + i * 1.7) * 0.25 * delta
		_afloat[i].rotation.y = sin(_age * 0.06 + i) * 0.4


# --- Decks --------------------------------------------------------------------------------------

func _stack(i: int) -> void:
	var at := route[i]
	var w := sizes[i].x
	var d := sizes[i].y
	var low := at - Vector3(w * 0.5, 0.48, d * 0.5)
	_kit.batch = "main"
	_kit.ground_shade = false
	# Timber cap: boards across, beams at the ends, a painted lip on the edges that matter.
	_brick(low, low + Vector3(w, 0.44, d), BEAM, 0.0)
	var n := maxi(5, roundi(d / 0.42))
	for k in n:
		var z := at.z - d * 0.5 + (k + 0.5) * d / n
		_kit.box(Vector3(at.x, at.y - 0.03, z), Vector3(w, 0.06, d / n - 0.03), PLANK if k % 2 else PLANK_B, Basis.IDENTITY, 0.0)
	var paint := YOLK if i == 7 else TEALISH
	for s: float in [-1.0, 1.0]:
		_flat(at.x - w * 0.5, minf(at.z + s * d * 0.5, at.z + s * (d * 0.5 - 0.22)), at.x + w * 0.5, maxf(at.z + s * d * 0.5, at.z + s * (d * 0.5 - 0.22)), at.y + 0.006, paint)
		_kit.quad(Vector3(at.x - w * 0.5, at.y - 0.16, at.z + s * (d * 0.5 + 0.004)), Vector3(at.x + w * 0.5, at.y - 0.16, at.z + s * (d * 0.5 + 0.004)), Vector3(at.x + w * 0.5, at.y, at.z + s * (d * 0.5 + 0.004)), Vector3(at.x - w * 0.5, at.y, at.z + s * (d * 0.5 + 0.004)), Vector3(0, 0, s), paint)
		for k in 4:
			_kit.box(Vector3(at.x + (k - 1.5) * w * 0.27, at.y - 0.34, at.z + s * d * 0.5), Vector3(0.16, 0.18, 0.12), CREAMY, Basis.IDENTITY, 0.0)
	if i in [2, 4]:
		_star(at + Vector3.UP * 0.009, 0.9, PALE)
	if i == 7:
		for x in 8:
			for z in 3:
				_flat(at.x - 2.0 + x * 0.5, at.z + 0.5 + z * 0.5, at.x - 1.5 + x * 0.5, at.z + 1.0 + z * 0.5, at.y + 0.008, SHADE if (x + z) % 2 else PALE)
	# The rock under it: rough drums, wider toward the river.
	_kit.batch = "far"
	var y := at.y - 0.48
	var r := minf(w, d) * 0.40
	var j := 0
	while y > BED:
		var tall := 1.1 + 1.5 * _dice.randf()
		var next := r * (1.0 + 0.04 * _dice.randf_range(-1.4, 3.2))
		_lump(Vector3(at.x, y, at.z), Vector3(at.x, maxf(y - tall, BED), at.z), r, next, [ROCK_C, ROCK, CREAMY, ROCK_B, ROCK][j % 5], i * 3 + j, w / minf(w, d))
		y -= tall
		r = next * (0.96 if j % 2 else 1.05)
		j += 1
	_kit.ground_shade = true


## One course of an uneven rock column.
func _lump(top: Vector3, foot: Vector3, r0: float, r1: float, color: Color, seed_value: int, long: float) -> void:
	const N := 11
	for k in N:
		var ring: Array[Vector3] = []
		for m in 2:
			var a := TAU * (k + m) / N
			var bump := 1.0 + 0.13 * sin(a * 3.0 + seed_value) + 0.07 * sin(a * 5.0 + seed_value * 1.7)
			ring.append(Vector3(cos(a) * long, 0, sin(a)) * bump)
		var out := ring[0] + ring[1]
		_kit.quad(top + ring[0] * r0, top + ring[1] * r0, foot + ring[1] * r1, foot + ring[0] * r1, out, color.darkened(0.05 * (k % 3)))
		_kit._tri(top, top + ring[0] * r0, top + ring[1] * r0, Vector3.UP, color.lightened(0.08))
		_kit._tri(foot, foot + ring[0] * r1, foot + ring[1] * r1, Vector3.DOWN, color.darkened(0.3))


func _star(at: Vector3, big: float, color: Color) -> void:
	for k in 8:
		var a := TAU * k / 8.0
		var tip := at + Vector3(cos(a), 0, sin(a)) * big * (1.0 if k % 2 == 0 else 0.6)
		var side := Vector3(-sin(a), 0, cos(a)) * big * 0.2
		_kit._tri(at - side, at + side, tip, Vector3.UP, color if k % 2 == 0 else TEALISH)


## Rope rails and prayer-flag lines tie the stacks together well below the jumps.
func _rail_posts() -> void:
	_kit.batch = "main"
	_kit.ground_shade = false
	for i in route.size() - 1:
		var a := route[i] + Vector3(sizes[i].x * -0.36, -1.0, -sizes[i].y * 0.44)
		var b := route[i + 1] + Vector3(sizes[i + 1].x * -0.36, -1.0, sizes[i + 1].y * 0.44)
		if i == 2 or i == 3:
			continue
		_flags(a, b, 0.5, 5)
		_flags(a + Vector3(sizes[i].x * 0.72, 0, 0), b + Vector3(sizes[i + 1].x * 0.72, 0, 0), 0.5, 5)
	# Two long flag lines cross the canyon high overhead.
	_flags(Vector3(-13, 8.5, -7), Vector3(13, 9.5, -12), 2.2, 26)
	_flags(Vector3(-13, 10.0, -26), Vector3(13, 9.0, -21), 2.2, 26)
	_kit.ground_shade = true


func _flags(a: Vector3, b: Vector3, sag: float, n: int) -> void:
	var tints: Array[Color] = [TEALISH, PALE, YOLK, ROSE, NAVY]
	for k in n:
		var u := float(k) / n
		var v := float(k + 1) / n
		var p := a.lerp(b, u) + Vector3.DOWN * sag * sin(u * PI)
		var q := a.lerp(b, v) + Vector3.DOWN * sag * sin(v * PI)
		_kit.tube(p, q, 0.022, BEAM, 4, -1.0, false)
		var out := (q - p).cross(Vector3.UP).normalized()
		var big := minf(p.distance_to(q) * 0.8, 0.75)
		for f: float in [-1.0, 1.0]:
			_kit._tri(p.lerp(q, 0.15), p.lerp(q, 0.85), p.lerp(q, 0.5) + Vector3.DOWN * big, out * f, tints[k % 5])


# --- Canyon ------------------------------------------------------------------------------------------

func _wall_x(s: float, k: int, layer: int) -> float:
	var z := 26.0 - k * 5.0
	return s * (14.5 + layer * 1.5 + 2.6 * sin(z * 0.11 + s + layer * 0.5) + 1.3 * sin(z * 0.33 + layer * 1.3 + s * 2.0) + (5.0 if layer > 4 else 0.0))


func _canyon() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	const LONG := 30
	var tones: Array[Color] = [ROCK_D, ROCK_B, ROCK, CREAMY, ROCK_C, ROCK_B, ROCK, ROCK_C]
	var heights: Array[float] = [-30.0, -22.0, -14.5, -7.0, -5.4, 0.5, 4.5, 9.0, 13.0]
	for s: float in [-1.0, 1.0]:
		for layer in 8:
			for k in LONG:
				var z0 := 26.0 - k * 5.0
				var z1 := z0 - 5.0
				var x0 := _wall_x(s, k, layer)
				var x1 := _wall_x(s, k + 1, layer)
				var y0 := heights[layer]
				var y1 := heights[layer + 1]
				_kit.quad(Vector3(x0, y0, z0), Vector3(x1, y0, z1), Vector3(x1 + s * 0.6, y1, z1), Vector3(x0 + s * 0.6, y1, z0), Vector3(-s, 0.1, 0.15 * (x1 - x0)), tones[layer].darkened(0.045 * ((k * 2 + layer) % 3)))
				var o0 := _wall_x(s, k, layer + 1)
				var o1 := _wall_x(s, k + 1, layer + 1)
				var far := 90.0 if layer == 7 else 0.0
				_kit.quad(Vector3(x0, y1, z0), Vector3(x1, y1, z1), Vector3(o1 + s * (1.0 + far), y1, z1), Vector3(o0 + s * (1.0 + far), y1, z0), Vector3.UP, tones[layer].lightened(0.10))
				# Undersides, where an upper band leans out past the one below.
				if layer < 7 and (s * (o0 - x0) < 0.6 or s * (o1 - x1) < 0.6):
					_kit.quad(Vector3(x0 + s * 0.8, y1 - 0.06, z0), Vector3(x1 + s * 0.8, y1 - 0.06, z1), Vector3(o1 - s * 0.2, y1 - 0.06, z1), Vector3(o0 - s * 0.2, y1 - 0.06, z0), Vector3.DOWN, tones[layer].darkened(0.3))
				if layer == 7 and k % 3 == int(s > 0.0):
					_cactus(Vector3(o0 + s * 2.5, y1, z0 - 1.5), 2.0 + 0.7 * (k % 4))
				if layer in [2, 4] and (k + layer) % 5 == 0:
					_kit.tube(Vector3(x0 + s * 1.0, y1 - 0.2, z0 - 2.0), Vector3(x0 + s * 1.0, y1 + 0.9, z0 - 2.0), 0.9, SAGE, 7, 0.4)
	# River.
	_kit.quad(Vector3(-26, BED + 0.1, 30), Vector3(26, BED + 0.1, 30), Vector3(26, BED + 0.1, -130), Vector3(-26, BED + 0.1, -130), Vector3.UP, CREAMY.darkened(0.12))
	for k in 34:
		var z0 := 30.0 - k * 5.0
		var z1 := z0 - 5.0
		var c0 := 4.0 * sin(z0 * 0.07)
		var c1 := 4.0 * sin(z1 * 0.07)
		_kit.quad(Vector3(c0 - 5.0, BED + 0.2, z0), Vector3(c0 + 5.0, BED + 0.2, z0), Vector3(c1 + 5.0, BED + 0.2, z1), Vector3(c1 - 5.0, BED + 0.2, z1), Vector3.UP, RIVER if k % 2 else RIVER.lightened(0.05))
	# Mesas on the plain beyond.
	for k in 22:
		var a := TAU * k / 22.0
		var at := Vector3(sin(a) * (150.0 + 40.0 * (k % 3)), 5.0, -20.0 + cos(a) * (170.0 + 34.0 * (k % 2)))
		var wide := 14.0 + 7.0 * (k % 4)
		var tall := 20.0 + 13.0 * ((k * 3) % 4)
		for m in 4:
			_kit.tube(at + Vector3.UP * tall * m * 0.25, at + Vector3.UP * tall * (m + 1) * 0.25, wide * (1.35 - m * 0.13), [ROCK_B, ROCK, CREAMY, ROCK_C][m].lerp(Color("E2B79B"), 0.35), 9, wide * (1.24 - m * 0.13))
	_kit.quad(Vector3(-400, 5, -130), Vector3(400, 5, -130), Vector3(400, 5, -420), Vector3(-400, 5, -420), Vector3.UP, CREAMY)
	_kit.quad(Vector3(-400, 5, 30), Vector3(400, 5, 30), Vector3(400, 5, 320), Vector3(-400, 5, 320), Vector3.UP, CREAMY)
	# The canyon's near end is closed by a rock face with a mine door behind the start.
	_kit.quad(Vector3(-30, BED, 26), Vector3(30, BED, 26), Vector3(30, 13, 27), Vector3(-30, 13, 27), Vector3.FORWARD, ROCK_B)
	_kit.ground_shade = true


func _cactus(at: Vector3, tall: float) -> void:
	_kit.tube(at, at + Vector3.UP * tall, 0.36, SAGE, 8, 0.32)
	for s: float in [-1.0, 1.0]:
		var elbow := at + Vector3(s * 0.95, tall * (0.42 + 0.12 * s), 0)
		_kit.tube(at + Vector3.UP * tall * (0.40 + 0.12 * s), elbow, 0.20, SAGE, 6)
		_kit.tube(elbow, elbow + Vector3.UP * tall * 0.38, 0.22, SAGE, 6, 0.18)


## The natural arch behind the finish.
func _arch() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	const N := 22
	const ROUND := 9
	var rings: Array = []
	for k in N + 1:
		var t := PI * k / N
		var mid := Vector3(cos(t) * 13.5, BED * 0.35 + pow(sin(t), 0.75) * 27.5, -58.0 + 2.0 * sin(t * 2.0))
		var thick := 4.6 - 2.0 * sin(t) + 0.5 * sin(k * 1.9)
		var out := Vector3(cos(t), sin(t), 0)
		var ring := PackedVector3Array()
		for m in ROUND:
			var a := TAU * m / ROUND
			ring.append(mid + out * cos(a) * thick + Vector3.BACK * sin(a) * thick * 1.15)
		rings.append([mid, ring])
	for s: float in [-1.0, 1.0]:
		for m in 5:
			_lump(Vector3(s * 13.5, -8.5 - m * 4.4, -58), Vector3(s * 13.5, -12.9 - m * 4.4, -58), 5.2 + m * 0.3, 5.4 + m * 0.3, [ROCK_C, ROCK, CREAMY, ROCK_B, ROCK][m], m + 4, 1.0)
	var tones: Array[Color] = [ROCK, ROCK_C, CREAMY, ROCK_B]
	for k in N:
		for m in ROUND:
			var p: Vector3 = rings[k][1][m]
			var q: Vector3 = rings[k][1][(m + 1) % ROUND]
			var r: Vector3 = rings[k + 1][1][(m + 1) % ROUND]
			var t: Vector3 = rings[k + 1][1][m]
			var level := int(absf(p.y + 40.0) / 3.4) % 4
			_kit.quad(p, q, r, t, (p + r) * 0.5 - (rings[k][0] as Vector3), tones[level].darkened(0.04 * (m % 3)))
	_kit.ground_shade = true


# --- Balloons ---------------------------------------------------------------------------------------------

static func _balloon(kit: Kit, foot: Vector3, big: float, a_tint: Color, b_tint: Color, basket: bool) -> void:
	kit.batch = "far"
	kit.ground_shade = false
	const GORES := 16
	const ROWS := 11
	var middle := foot + Vector3.UP * big * 1.9
	var spot := func(i: int, k: int) -> Vector3:
		var t := float(i) / ROWS
		var r := sin(PI * pow(t, 0.80) * 0.97 + 0.03) if t > 0.0 else 0.0
		r = maxf(r, 0.16 if i == ROWS else 0.0) * (1.0 - 0.22 * smoothstep(0.55, 1.0, t))
		var a := TAU * k / GORES
		return middle + Vector3(cos(a) * r, 1.05 - 2.25 * t, sin(a) * r) * big
	for i in ROWS:
		for k in GORES:
			var p: Vector3 = spot.call(i, k)
			var q: Vector3 = spot.call(i, k + 1)
			var r: Vector3 = spot.call(i + 1, k + 1)
			var t: Vector3 = spot.call(i + 1, k)
			var tint := a_tint if k % 2 else b_tint
			if i in [4, 5]:
				tint = b_tint if (k + i) % 2 else a_tint
			var out := (p + q + r + t) * 0.25 - middle
			kit._tri(p, r, t, out, tint)
			if i > 0:
				kit._tri(p, q, r, out, tint)
	if basket:
		var base := foot + Vector3.DOWN * big * 0.25
		kit.box(base, Vector3(big * 0.42, big * 0.34, big * 0.42), PLANK_B, Basis.IDENTITY, 0.02)
		kit.box(base + Vector3.UP * big * 0.17, Vector3(big * 0.46, big * 0.06, big * 0.46), BEAM, Basis.IDENTITY, 0.0)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				kit.tube(base + Vector3(x, 0, z) * big * 0.2 + Vector3.UP * big * 0.17, foot + Vector3(x * 0.12, 0.74, z * 0.12) * big, 0.05, BEAM, 4)


## The moving deck is a wicker raft under its own balloon, so the whole thing slides together.
static func dress_basket(deck: Node3D, size: Vector2) -> void:
	var kit := Kit.new()
	kit.batch = "main"
	kit.ground_shade = false
	kit.box(Vector3(0, -0.26, 0), Vector3(size.x, 0.44, size.y), BEAM, Basis.IDENTITY, 0.0)
	for k in 9:
		kit.box(Vector3(0, -0.03, (k - 4) * size.y / 9.0), Vector3(size.x, 0.06, size.y / 9.0 - 0.03), YOLK.darkened(0.12) if k % 2 else PLANK, Basis.IDENTITY, 0.0)
	for s: float in [-1.0, 1.0]:
		for k in 8:
			kit.box(Vector3((k - 3.5) * size.x / 8.0, -0.24, s * (size.y * 0.5 + 0.005)), Vector3(size.x / 8.0 - 0.05, 0.40, 0.02), YOLK if k % 2 else ROSE, Basis.IDENTITY, 0.0)
			kit.box(Vector3(s * (size.x * 0.5 + 0.005), -0.24, (k - 3.5) * size.y / 8.0), Vector3(0.02, 0.40, size.y / 8.0 - 0.05), YOLK if k % 2 else ROSE, Basis.IDENTITY, 0.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.tube(Vector3(x * (size.x * 0.5 - 0.06), 0, z * (size.y * 0.5 - 0.06)), Vector3(x * 0.4, 6.95, z * 0.4), 0.03, BEAM, 5)
	_balloon(kit, Vector3(0, 4.6, 0), 3.3, YOLK, ROSE, false)
	kit.commit(deck, Kit.painted(), ["far"])
