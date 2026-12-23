extends "res://scripts/range_site.gd"
## The Gun Range: five lanes cut through a farm at harvest, straw bales for backstops, a windmill beyond.

const BARN := Color("A8453A")
const BARN_B := Color("9A3D35")
const TRIMW := Color("E4DAC2")
const STRAW := Color("D2A955")
const STRAW_B := Color("C49A48")
const STRAW_C := Color("DBB564")
const EARTH := Color("A98A5E")
const EARTH_B := Color("A08157")
const PLANK := Color("8C6A4A")
const PLANK_B := Color("7F5F42")
const WHEAT := Color("C39A45")
const WHEAT_B := Color("B3883A")
const RUST := Color("C8672E")
const PUMPKIN := Color("DE7A2A")
const GREENISH := Color("7C8F48")
const SLATE := Color("4C5A62")
const SUN := Vector3(0.55, 0.62, 0.50)
const BAYS: Array = [[-36.0, -14.75, "A6DEBC"], [-18.0, -14.75, "FFC092"], [0.0, -29.75, "F3C46E"], [18.0, -14.75, "7DC6EC"], [36.0, -57.35, "D7B8F4"]]

var _sails: Node3D


func _light() -> void:
	_sky("res://shaders/harvest_sky.gdshader", {"sun_way": SUN})
	_air(Color("DCCB9A"), Color("E4DDD8"), 0.56, Color("E6CF9C"), 0.0028)
	_sun(SUN, Color("FFE4B0"), 0.78, 60.0)


func _build() -> void:
	if mode == "free":
		_yard()
		_land(45.0)
	else:
		_single()
		_land(11.0)
		_lines(TRIMW)


func _boards(a: Vector3, b: Vector3, tall: float, facing: Vector3) -> void:
	var n := maxi(1, roundi(a.distance_to(b) / 0.62))
	for k in n:
		var p := a.lerp(b, float(k) / n)
		var q := a.lerp(b, float(k + 1) / n)
		_kit.quad(p, q, q + Vector3.UP * tall, p + Vector3.UP * tall, facing, BARN if k % 2 else BARN_B)


## A wall of bales, its face on the solid backstop.
func _bales(x0: float, x1: float, z: float, tall: float) -> void:
	var rows := roundi(tall / 1.1)
	var n := roundi((x1 - x0) / 2.0)
	for r in rows:
		for k in n + 1:
			var w := (x1 - x0) / n
			var low := maxf(x0, x0 + (k - (0.5 if r % 2 else 0.0)) * w)
			var high := minf(x1, x0 + (k + (0.5 if r % 2 else 1.0)) * w)
			if high - low < 0.2:
				continue
			var tone: Color = [STRAW, STRAW_B, STRAW_C][(k * 2 + r) % 3]
			_brick(Vector3(low + 0.03, r * tall / rows, z - 1.0), Vector3(high - 0.03, (r + 1) * tall / rows - 0.03, z), tone, 0.05)
			for s: float in [0.28, 0.72]:
				var x := lerpf(low, high, s)
				_kit.quad(Vector3(x - 0.03, r * tall / rows + 0.05, z + 0.004), Vector3(x + 0.03, r * tall / rows + 0.05, z + 0.004), Vector3(x + 0.03, (r + 1) * tall / rows - 0.08, z + 0.004), Vector3(x - 0.03, (r + 1) * tall / rows - 0.08, z + 0.004), Vector3.BACK, RUST.darkened(0.2))


func _pumpkin(at: Vector3, r: float) -> void:
	_ball(at + Vector3.UP * r * 0.7, r, PUMPKIN, 0.75, 12)
	_kit.tube(at + Vector3.UP * r * 1.35, at + Vector3(0.05, r * 1.8, 0), r * 0.14, GREENISH, 5)


func _yard() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	_flat(-45, -58, 45, 0.5, 0.0, EARTH)
	_flat(-45, 0.5, 45, 12, -0.004, PLANK_B.darkened(0.35))
	for k in 90:
		_flat(-45 + k, 0.5, -44.04 + k, 12, 0.0, PLANK if k % 2 else PLANK_B)
	_flat(-44.7, 8.45, 44.7, 8.55, 0.012, TRIMW)
	for spec: Array in BAYS:
		var x: float = spec[0]
		var end: float = spec[1]
		var tint := Color(String(spec[2]))
		for k in ceili(-end / 4.0):
			_flat(x - 8.8, maxf(end, -4.0 - k * 4.0), x + 8.8, -k * 4.0 - 2.0, 0.004, EARTH_B)
		_flat(x - 8.7, 0.48, x + 8.7, 0.62, 0.014, tint)
		for s: float in [-5.7, 5.7]:
			_flat(x + s - 0.04, end, x + s + 0.04, 0.2, 0.012, tint)
		for m in range(8, int(-end), 8):
			_flat(x - 8.5, -m - 0.03, x + 8.5, -m + 0.03, 0.010, TRIMW)
			_words("%d m" % m, Vector3(x - 7.4, 0.02, -m + 0.5), 0.0, 90, TRIMW, true)
	_kit.ground_shade = true
	_kit.batch = "main"
	_boards(Vector3(-44.8, 0, 12), Vector3(-44.8, 0, -58), 2.7, Vector3.RIGHT)
	_boards(Vector3(44.8, 0, 12), Vector3(44.8, 0, -58), 2.7, Vector3.LEFT)
	_boards(Vector3(-45, 0, 11.775), Vector3(45, 0, 11.775), 2.7, Vector3.FORWARD)
	_brick(Vector3(-45, 2.6, 11.7), Vector3(45, 2.8, 12.3), TRIMW, 0.03)
	for s: float in [-1.0, 1.0]:
		_brick(Vector3(s * 44.7, 2.6, -58), Vector3(s * 45.3, 2.8, 12), TRIMW, 0.03)
	for i in BAYS.size():
		var x: float = BAYS[i][0]
		var end: float = BAYS[i][1]
		var tint := Color(String(BAYS[i][2]))
		_bales(x - 9.0, x + 9.0, end, 4.4)
		_brick(Vector3(x - 8.7, 0.24, end), Vector3(x + 8.7, 0.44, end + 0.10), tint, 0.0)
		if i > 0:
			var wx := x - 9.0
			_boards(Vector3(wx - 0.2, 0, -58), Vector3(wx - 0.2, 0, 0), 2.9, Vector3.LEFT)
			_boards(Vector3(wx + 0.2, 0, -58), Vector3(wx + 0.2, 0, 0), 2.9, Vector3.RIGHT)
			_brick(Vector3(wx - 0.27, 2.82, -58), Vector3(wx + 0.27, 3.0, 0.3), TRIMW, 0.03)
			_brick(Vector3(wx - 0.27, 0, -0.18), Vector3(wx + 0.27, 2.9, 0.34), TRIMW, 0.03)
		# The entrance sign is a small barn gable.
		_brick(Vector3(x - 4.5, 2.87, -0.105), Vector3(x + 4.5, 4.23, 0.105), SLATE, 0.02)
		_brick(Vector3(x - 4.5, 2.78, 0.05), Vector3(x + 4.5, 2.92, 0.21), tint, 0.0)
		for s: float in [-1.0, 1.0]:
			_brick(Vector3(x + s * 4.35 - 0.09, 0, -0.09), Vector3(x + s * 4.35 + 0.09, 2.8, 0.09), TRIMW, 0.0)
			var ridge := Vector3(x, 5.75, 0)
			var eave := Vector3(x + s * 5.1, 4.2, 0)
			_kit.quad(ridge + Vector3(0, 0, -0.5), ridge + Vector3(0, 0, 0.5), eave + Vector3(0, 0, 0.5), eave + Vector3(0, 0, -0.5), Vector3(s, 2, 0), SLATE)
			_kit.quad(ridge + Vector3(0, -0.14, -0.5), ridge + Vector3(0, -0.14, 0.5), eave + Vector3(0, -0.14, 0.5), eave + Vector3(0, -0.14, -0.5), Vector3(-s, -2, 0), SLATE.darkened(0.3))
			for f: float in [-1.0, 1.0]:
				_kit.quad(ridge + Vector3(0, 0, f * 0.5), eave + Vector3(0, 0, f * 0.5), eave + Vector3(0, -0.16, f * 0.5), ridge + Vector3(0, -0.16, f * 0.5), Vector3(0, 0, f), TRIMW)
				_kit._tri(Vector3(x, 5.6, f * 0.1), Vector3(x + s * 4.7, 4.2, f * 0.1), Vector3(x, 4.2, f * 0.1), Vector3(0, 0, f), BARN)
		_star(Vector3(x, 4.75, 0.12), 0.36, Vector3.BACK, Vector3.UP, tint)
	_bales(-45, 45, -57.72, 5.0)
	# Harvest set along the back wall where nobody walks into it: shelf height, above the boards.
	for k in 22:
		_pumpkin(Vector3(-42 + k * 4.0, 2.78, 12.0), 0.26 + 0.07 * (k % 3))


func _single() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	for k in ceili((7.0 - stop) / 2.0):
		_flat(-11, maxf(stop, 5.0 - k * 2), 11, 7.0 - k * 2, 0.0, EARTH if k % 2 else EARTH_B)
	_kit.ground_shade = true
	_kit.batch = "main"
	for s: float in [-1.0, 1.0]:
		_boards(Vector3(s * SIDE, 0, stop), Vector3(s * SIDE, 0, BACK), 3.8, Vector3(-s, 0, 0))
		_brick(Vector3(s * 10.65, 3.7, stop), Vector3(s * 11.3, 3.92, BACK), TRIMW, 0.03)
	_boards(Vector3(-11, 0, BACK), Vector3(11, 0, BACK), 3.8, Vector3.FORWARD)
	_bales(-11, 11, stop, 4.8)


# --- The farm -------------------------------------------------------------------------------------

func _land(wide: float) -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	# Rows of standing wheat run away over low hills on every side.
	for i in 40:
		for k in 40:
			var spot := func(x: int, z: int) -> Vector3:
				var p := Vector3(-300 + x * 15, 0, -340 + z * 15)
				var away := maxf(maxf(absf(p.x) - wide - 6.0, 0.0), maxf(-65.0 - p.z, p.z - 16.0))
				p.y = -0.4 + minf(1.0, maxf(away, 0.0) / 60.0) * (5.0 + 5.0 * sin(p.x * 0.021 + 1.0) * cos(p.z * 0.017)) + maxf(0.0, away - 120.0) * 0.07
				return p
			var a: Vector3 = spot.call(i, k)
			var b: Vector3 = spot.call(i + 1, k)
			var c: Vector3 = spot.call(i + 1, k + 1)
			var d: Vector3 = spot.call(i, k + 1)
			if absf(a.x + 7.5) < wide - 6.0 and a.z > -64.0 and a.z < 4.0:
				continue
			var field := (i / 4 + (k / 3) * 2) % 5
			var tone: Color = [WHEAT, WHEAT_B, GREENISH, WHEAT, RUST.lerp(WHEAT_B, 0.6)][field]
			tone = tone.darkened(0.05 * (i % 2))
			_kit._tri(a, b, c, Vector3.UP, tone)
			_kit._tri(a, c, d, Vector3.UP, tone)
	for k in 60:
		var a := TAU * k / 60.0
		var at := Vector3(sin(a) * (wide + 52.0 + 28.0 * (k % 3)), 3.0, -22.0 + cos(a) * (88.0 + 26.0 * (k % 4)))
		var big := 3.4 + 0.9 * (k % 3)
		_kit.tube(at, at + Vector3.UP * big * 1.2, big * 0.11, PLANK_B, 6)
		_ball(at + Vector3.UP * big * 1.75, big, [RUST, PUMPKIN, Color("D9A13A"), Color("A84A34")][k % 4], 0.92, 9)
	# Barn and silo on the left, the mill on the right.
	_kit.frame = Transform3D(Basis(Vector3.UP, 0.5), Vector3(-wide * 0.35 - 8, 5.5, -92))
	_kit.tube(Vector3(3, -7, 0), Vector3(3, 0, 0), 30.0, GREENISH, 18, 21.0)
	_brick(Vector3(-11, 0, -8), Vector3(11, 9, 8), BARN, 0.1)
	for s: float in [-1.0, 1.0]:
		_kit.quad(Vector3(-11.6, 17, 0), Vector3(11.6, 17, 0), Vector3(11.6, 13.6, s * 5.6), Vector3(-11.6, 13.6, s * 5.6), Vector3(0, 2, s), SLATE)
		_kit.quad(Vector3(-11.6, 13.6, s * 5.6), Vector3(11.6, 13.6, s * 5.6), Vector3(11.6, 8.6, s * 8.9), Vector3(-11.6, 8.6, s * 8.9), Vector3(0, 1, s), SLATE.lightened(0.06))
		for f: float in [-1.0, 1.0]:
			_kit._tri(Vector3(f * 11, 17, 0), Vector3(f * 11, 13.6, s * 5.6), Vector3(f * 11, 13.6, 0), Vector3(f, 0, 0), BARN_B)
			_kit.quad(Vector3(f * 11, 13.6, 0), Vector3(f * 11, 13.6, s * 5.6), Vector3(f * 11, 9, s * 8.2), Vector3(f * 11, 9, 0), Vector3(f, 0, 0), BARN_B)
	_brick(Vector3(-3.2, 0, 8), Vector3(3.2, 6, 8.2), TRIMW, 0.0)
	_brick(Vector3(-2.8, 0, 8.1), Vector3(2.8, 5.6, 8.3), BARN_B, 0.0)
	_kit.tube(Vector3(17, 0, -2), Vector3(17, 17, -2), 3.6, TRIMW, 18)
	_kit.tube(Vector3(17, 17, -2), Vector3(17, 20, -2), 3.8, SLATE, 18, 0.4)
	for r in 5:
		_kit.tube(Vector3(17, 2.5 + r * 3.2, -2), Vector3(17, 2.8 + r * 3.2, -2), 3.68, SLATE, 18)
	_kit.frame = Transform3D.IDENTITY
	var mill := Vector3(14.0 if wide > 20 else 9.0, 1.0, -88 if wide > 20 else -76)
	_kit.tube(mill + Vector3.DOWN * 2, mill + Vector3.UP * 7, 17.0, GREENISH, 16, 8.0)
	mill.y += 7.0
	_kit.tube(mill, mill + Vector3.UP * 16, 5.0, TRIMW, 14, 3.1)
	_kit.tube(mill + Vector3.UP * 5.4, mill + Vector3.UP * 5.9, 5.4, PLANK, 14)
	_kit.tube(mill + Vector3.UP * 16, mill + Vector3.UP * 20, 3.6, BARN, 14, 0.5)
	for y: float in [3.0, 9.0, 12.5]:
		_brick(mill + Vector3(-0.7, y, 2.6), mill + Vector3(0.7, y + 1.7, 5.0 - y * 0.12), SLATE, 0.0)
	_kit.ground_shade = true
	_sails = Node3D.new()
	_sails.position = mill + Vector3(0, 16.2, 4.6)
	var kit := Kit.new()
	kit.batch = "far"
	kit.ground_shade = false
	kit.tube(Vector3(0, 0, -2.2), Vector3(0, 0, 0.6), 0.55, PLANK_B, 10)
	for k in 4:
		kit.frame = Transform3D(Basis(Vector3.BACK, TAU * k / 4.0 + 0.4), Vector3.ZERO)
		kit.box(Vector3(0, 5.6, 0), Vector3(0.34, 11.2, 0.26), PLANK_B, Basis.IDENTITY, 0.0)
		kit.box(Vector3(1.05, 6.4, 0), Vector3(1.8, 8.8, 0.08), TRIMW, Basis.IDENTITY, 0.0)
		for m in 7:
			kit.box(Vector3(1.05, 2.4 + m * 1.3, 0.06), Vector3(1.9, 0.12, 0.10), RUST, Basis.IDENTITY, 0.0)
	kit.commit(_sails, Kit.painted(), ["far"])
	add_child(_sails)


func _process(delta: float) -> void:
	_sails.rotate_z(-delta * 0.35)
