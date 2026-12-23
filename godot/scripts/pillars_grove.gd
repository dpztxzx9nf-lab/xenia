extends "res://scripts/team_site.gd"
## What Pillars looks like: carved stone columns standing in a jungle sinkhole, ringed by cliffs and
## waterfalls, with a giant stone face pouring one of them. Nothing here is solid.

const MAP := preload("res://scripts/pillars_map.gd")
const SAND := Color("AFA68A")
const SAND_B := Color("9A9179")
const SAND_DARK := Color("7C7459")
const SHADE := Color("565642")
const MOSS := Color("5E9148")
const MOSS_B := Color("4C7D42")
const LEAF := Color("2F7A4C")
const LEAF_B := Color("3F9457")
const LEAF_C := Color("266648")
const CLIFF := Color("66776A")
const CLIFF_B := Color("566860")
const CLIFF_C := Color("788674")
const CLAY := Color("C9623C")
const JADE := Color("2FA58C")
const SUNNY := Color("EDB949")
const BARK := Color("6B5138")
const BLOOM := Color("E8557A")
const SUN := Vector3(0.34, 0.80, 0.42)
const POOL := -12.0
const RIM := 50.0
## What each column's carving and paint is made of.
const PAINT: Array[Color] = [CLAY, JADE, SUNNY, CLAY, JADE, SUNNY, CLAY, JADE]

var _dice := RandomNumberGenerator.new()


func _init() -> void:
	map_id = "pillars"
	mode_id = ""
	_dice.seed = 23


func _light() -> void:
	_sky("res://shaders/jungle_sky.gdshader", {"sun_way": SUN})
	_air(Color("BBDCC0"), Color("B4D3CE"), 0.54, Color("9CCBBB"), 0.0022)
	_sun(SUN, Color("FFF1D2"), 0.70, 75.0)


func _build() -> void:
	var seats := MAP.centers()
	for i in MAP.COUNT:
		var at := seats[i] - Vector3.UP * (FLOOR + 0.05)
		_kit.frame = Transform3D(Basis(Vector3.UP, TAU * i / MAP.COUNT), at)
		_column(i)
	_kit.frame = Transform3D.IDENTITY
	_hub()
	_cliffs()
	_face()
	_kit.batch = "pool"
	_kit.ground_shade = false
	_kit.quad(Vector3(-60, POOL, -60), Vector3(60, POOL, -60), Vector3(60, POOL, 60), Vector3(-60, POOL, 60), Vector3.UP, Color.WHITE)


func _dress(made: Dictionary) -> void:
	for pair: Array in [["pool", "pool_water"], ["falls", "falls"]]:
		var wet := ShaderMaterial.new()
		wet.shader = load("res://shaders/%s.gdshader" % pair[1])
		made[pair[0]].material_override = wet
		made[pair[0]].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Decks -----------------------------------------------------------------------------------

func _disc(r: float, y: float, color: Color, sides := 40) -> void:
	for k in sides:
		_kit._tri(Vector3.UP * y, Vector3(cos(TAU * k / sides), 0, sin(TAU * k / sides)) * r + Vector3.UP * y, Vector3(cos(TAU * (k + 1) / sides), 0, sin(TAU * (k + 1) / sides)) * r + Vector3.UP * y, Vector3.UP, color)


func _band(inner: float, outer: float, y: float, colors: Array, sides := 40) -> void:
	for k in sides:
		var p := Vector3(cos(TAU * k / sides), 0, sin(TAU * k / sides))
		var q := Vector3(cos(TAU * (k + 1) / sides), 0, sin(TAU * (k + 1) / sides))
		_kit.quad(p * inner + Vector3.UP * y, q * inner + Vector3.UP * y, q * outer + Vector3.UP * y, p * outer + Vector3.UP * y, Vector3.UP, colors[k % colors.size()])


## The top of a column: paving in rings, a painted edge so the drop is easy to see, and patches of moss.
func _top(r: float, paint: Color) -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	_disc(r, 0.0, SAND_DARK, 48)
	_band(r - 0.30, r - 0.02, 0.008, [paint, paint, paint, SAND], 48)
	_band(r * 0.62, r - 0.36, 0.006, [SAND, SAND, SAND_B, SAND, SAND_B, SAND_B], 48)
	_band(r * 0.30, r * 0.62 - 0.05, 0.006, [SAND_B, SAND_B, SAND, SAND], 48)
	_kit.ground_shade = true


func _moss(at: Vector3, big: float) -> void:
	_kit.batch = "floor"
	var n := 12
	for k in n:
		var a := TAU * k / n
		var b := TAU * (k + 1) / n
		var p := at + Vector3(cos(a), 0, sin(a)) * big * (1.0 + 0.22 * sin(a * 3.0 + at.x * 5.0))
		var q := at + Vector3(cos(b), 0, sin(b)) * big * (1.0 + 0.22 * sin(b * 3.0 + at.x * 5.0))
		_kit._tri(at, p, q, Vector3.UP, MOSS)


## One carved column: a lid, a face on the side toward the hub, painted collars, and vines.
func _column(i: int) -> void:
	var paint := PAINT[i]
	_top(3.5, paint)
	_kit.batch = "floor"
	_kit.ground_shade = false
	# A different sign in the middle of each deck, one mark for each place in the ring.
	_disc(0.92, 0.010, SHADE, 28)
	_disc(0.80, 0.013, paint, 28)
	for k in i + 1:
		var a := TAU * k / (i + 1)
		var at := Vector3(sin(a), 0, cos(a)) * (0.0 if i == 0 else 0.48) + Vector3.UP * 0.017
		for m in 10:
			_kit._tri(at, at + Vector3(cos(TAU * m / 10.0), 0, sin(TAU * m / 10.0)) * 0.15, at + Vector3(cos(TAU * (m + 1) / 10.0), 0, sin(TAU * (m + 1) / 10.0)) * 0.15, Vector3.UP, SAND)
	for k in 3:
		var a := _dice.randf() * TAU
		_moss(Vector3(cos(a), 0, sin(a)) * _dice.randf_range(2.1, 2.7) + Vector3.UP * 0.012, _dice.randf_range(0.35, 0.7))
	_kit.ground_shade = true
	_kit.batch = "main"
	_kit.ground_shade = false
	_kit.tube(Vector3(0, -0.45, 0), Vector3(0, -0.005, 0), 3.5, SAND, 32)
	_kit.tube(Vector3(0, -1.05, 0), Vector3(0, -0.45, 0), 3.0, SAND_B, 32, 3.42)
	_kit.tube(Vector3(0, -1.35, 0), Vector3(0, -1.05, 0), 3.12, paint, 32)
	# Drums get narrower toward the water; every other one is stepped in.
	var y := -1.35
	var drums: Array[float] = [3.7, 0.45, 2.2, 0.45, 4.2]
	for d in drums.size():
		var r := 2.92 - d * 0.13
		var thin := drums[d] < 1.0
		_kit.tube(Vector3(0, y - drums[d], 0), Vector3(0, y, 0), r + (0.14 if thin else -0.05), paint if thin else (SAND_B if d % 4 else SAND), 28)
		y -= drums[d]
	for k in 16:
		var a := TAU * k / 16.0
		var way := Vector3(sin(a), 0, cos(a))
		_kit.box(way * 3.13 + Vector3.DOWN * 1.2, Vector3(0.44, 0.20, 0.08), SAND, Basis(Vector3.UP, a), 0.0)
		_kit.box(way * 2.62 + Vector3.DOWN * 6.6, Vector3(0.50, 1.5, 0.16), SAND_DARK, Basis(Vector3.UP, a), 0.0)
	_mask(paint, i)
	_mask_back(paint)
	# Vines spill from the lip.
	for k in 9:
		var a := TAU * (k + 0.4 * _dice.randf()) / 9.0 + 0.2
		_vine(Vector3(cos(a), 0, sin(a)) * 3.44 + Vector3.DOWN * 0.12, Vector3(cos(a), 0, sin(a)), _dice.randf_range(1.0, 3.6))
	# A skirt of leaves where it meets the pool.
	for k in 11:
		var a := TAU * k / 11.0
		_frond(Vector3(cos(a) * 2.5, POOL, sin(a) * 2.5), a, 1.7)
	_kit.ground_shade = true


## A big square-jawed face, eyes and teeth in paint, looking at the hub.
func _mask(paint: Color, i: int) -> void:
	var back := _kit.frame
	_kit.frame = back * Transform3D(Basis(Vector3.UP, PI), Vector3(0, -3.2, 0))
	_kit.box(Vector3(0, 0.95, 2.86), Vector3(2.5, 0.42, 0.62), SAND, Basis.IDENTITY, 0.06)
	_kit.box(Vector3(0, 0.05, 2.98), Vector3(0.62, 1.5, 0.72), SAND, Basis.IDENTITY, 0.08)
	for e: float in [-1.0, 1.0]:
		_kit.box(Vector3(e * 0.78, 0.42, 2.76), Vector3(0.74, 0.52, 0.36), SHADE, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(e * 0.78, 0.42, 2.92), Vector3(0.40, 0.32, 0.12), SUNNY if i % 2 else JADE, Basis(Vector3.BACK, PI * 0.25 if i % 3 == 0 else 0.0), 0.0)
		_kit.box(Vector3(e * 1.32, -0.3, 2.50), Vector3(0.42, 1.8, 0.56), paint, Basis(Vector3.UP, e * 0.42), 0.05)
	_kit.box(Vector3(0, -1.02, 2.78), Vector3(1.8, 0.66, 0.46), SHADE, Basis.IDENTITY, 0.0)
	for k in 5:
		_kit.box(Vector3((k - 2) * 0.34, -0.86, 2.98), Vector3(0.26, 0.30, 0.16), SAND, Basis.IDENTITY, 0.02)
	_kit.box(Vector3(0, -1.46, 2.84), Vector3(2.1, 0.26, 0.60), SAND, Basis.IDENTITY, 0.04)
	_kit.frame = back


func _mask_back(paint: Color) -> void:
	# Stepped fret on the outer side, seen from across the ring.
	for k in 5:
		_kit.box(Vector3((k - 2) * 0.56, -2.7 - 0.5 * (k % 2), 2.78 - 0.13 * absf(k - 2.0)), Vector3(0.46, 1.3, 0.22), paint if k % 2 else SAND, Basis.IDENTITY, 0.02)


func _vine(at: Vector3, out: Vector3, long: float) -> void:
	var side := Vector3(-out.z, 0, out.x)
	var n := ceili(long / 0.34)
	_kit.tube(at + out * 0.05, at + out * 0.05 + Vector3.DOWN * long, 0.035, LEAF_C, 4, 0.02, false)
	for k in n:
		var p := at + out * 0.07 + Vector3.DOWN * (k + 0.3) * long / n
		var s := 1.0 if k % 2 else -1.0
		_kit._tri(p, p + side * s * 0.26 + Vector3.UP * 0.05, p + side * s * 0.13 + Vector3.DOWN * 0.22, out, LEAF_B if k % 3 else MOSS)


func _frond(at: Vector3, turn: float, big: float) -> void:
	var way := Vector3(cos(turn), 0, sin(turn))
	var side := Vector3(-way.z, 0, way.x) * big * 0.17
	var mid := at + way * big * 0.5 + Vector3.UP * big * 0.62
	var tip := at + way * big * 1.15 + Vector3.UP * big * 0.36
	for up: Vector3 in [Vector3.UP, Vector3.DOWN]:
		_kit._tri(at, mid - side, mid + side, up + way * -0.5, LEAF_B)
		_kit._tri(mid - side, tip, mid + side, up + way * 0.5, LEAF)


## The wide middle column: a sun calendar on top of a stepped, carved drum.
func _hub() -> void:
	_top(6.25, CLAY)
	_kit.batch = "floor"
	_kit.ground_shade = false
	_band(3.55, 3.80, 0.012, [JADE], 48)
	_band(2.55, 3.45, 0.010, [SAND_DARK, SAND_DARK, SAND_B, SAND_B], 48)
	_disc(2.45, 0.010, SHADE, 48)
	for k in 16:
		var a := TAU * k / 16.0
		var b := TAU * (k + 0.5) / 16.0
		var c := TAU * (k - 0.5) / 16.0
		var tip := 2.35 if k % 2 == 0 else 1.75
		_kit._tri(Vector3(cos(b), 0, sin(b)) * 1.05 + Vector3.UP * 0.014, Vector3(cos(a), 0, sin(a)) * tip + Vector3.UP * 0.014, Vector3(cos(c), 0, sin(c)) * 1.05 + Vector3.UP * 0.014, Vector3.UP, SUNNY if k % 2 == 0 else CLAY)
	_disc(1.10, 0.018, SUNNY, 32)
	_band(0.62, 0.74, 0.021, [CLAY], 32)
	for e: float in [-1.0, 1.0]:
		_flat(e * 0.30 - 0.12, -0.30, e * 0.30 + 0.12, -0.12, 0.022, SHADE)
	_flat(-0.30, 0.18, 0.30, 0.30, 0.022, SHADE)
	for k in 8:
		var a := TAU * k / 8.0
		_kit.frame = Transform3D(Basis(Vector3.UP, a), Vector3.ZERO)
		_kit._tri(Vector3(-0.42, 0.013, 4.4), Vector3(0.42, 0.013, 4.4), Vector3(0, 0.013, 5.3), Vector3.UP, PAINT[k])
	_kit.frame = Transform3D.IDENTITY
	for k in 6:
		var a := TAU * k / 6.0 + 0.3
		_moss(Vector3(cos(a), 0, sin(a)) * _dice.randf_range(4.5, 5.4) + Vector3.UP * 0.012, _dice.randf_range(0.5, 0.95))
	_kit.batch = "main"
	_kit.tube(Vector3(0, -0.5, 0), Vector3(0, -0.005, 0), 6.25, SAND, 48)
	_kit.tube(Vector3(0, -1.05, 0), Vector3(0, -0.5, 0), 5.7, SAND_B, 48, 6.15)
	var y := -1.05
	for d in 5:
		var r := 5.55 - d * 0.22
		_kit.tube(Vector3(0, y - 0.4, 0), Vector3(0, y, 0), r + 0.18, [CLAY, SUNNY, JADE][d % 3], 40)
		_kit.tube(Vector3(0, y - 2.2, 0), Vector3(0, y - 0.4, 0), r, SAND_B if d % 2 else SAND, 40)
		for k in 20:
			var a := TAU * k / 20.0
			_kit.box(Vector3(sin(a), 0, cos(a)) * (r + 0.02) + Vector3.UP * (y - 1.3), Vector3(0.8, 1.1, 0.16), SAND_DARK if (k + d) % 2 else SAND_B, Basis(Vector3.UP, a), 0.0)
		y -= 2.2
	for k in 18:
		var a := TAU * k / 18.0
		_vine(Vector3(cos(a), 0, sin(a)) * 6.2 + Vector3.DOWN * 0.12, Vector3(cos(a), 0, sin(a)), _dice.randf_range(0.8, 3.2))
	_kit.ground_shade = true


# --- The sinkhole ---------------------------------------------------------------------------------

func _edge(k: int, n: int, layer: int) -> float:
	var a := TAU * k / n
	return RIM + layer * 1.7 + 2.4 * sin(a * 3.0 + layer * 0.8) + 1.5 * sin(a * 7.0 + layer * 1.9)


func _cliffs() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	const N := 64
	const LAYERS := 7
	var tones: Array[Color] = [CLIFF_B, CLIFF, CLIFF_C, CLIFF, CLIFF_B, CLIFF_C, MOSS_B]
	for layer in LAYERS:
		var low := POOL - 1.0 + layer * 4.4
		var high := low + 4.4
		for k in N:
			var a := TAU * k / N
			var b := TAU * (k + 1) / N
			var p := Vector3(cos(a), 0, sin(a))
			var q := Vector3(cos(b), 0, sin(b))
			var r0 := _edge(k, N, layer)
			var r1 := _edge((k + 1) % N, N, layer)
			var tone := tones[layer].lightened(0.05 * (k % 3))
			_kit.quad(p * r0 + Vector3.UP * low, q * r1 + Vector3.UP * low, q * (r1 + 0.4) + Vector3.UP * high, p * (r0 + 0.4) + Vector3.UP * high, -(p + q), tone)
			var o0 := _edge(k, N, layer + 1)
			var o1 := _edge((k + 1) % N, N, layer + 1)
			_kit.quad(p * (r0 - 0.5) + Vector3.UP * high, q * (r1 - 0.5) + Vector3.UP * high, q * (o1 + 1.0) + Vector3.UP * high, p * (o0 + 1.0) + Vector3.UP * high, Vector3.UP, MOSS if (k + layer) % 3 else MOSS_B)
			_kit.quad(p * (r0 - 0.5) + Vector3.UP * (high - 0.5), q * (r1 - 0.5) + Vector3.UP * (high - 0.5), q * (r1 - 0.5) + Vector3.UP * high, p * (r0 - 0.5) + Vector3.UP * high, -(p + q), MOSS_B)
			_kit.quad(p * (r0 + 0.6) + Vector3.UP * high, q * (r1 + 0.6) + Vector3.UP * high, q * (o1 - 0.2) + Vector3.UP * high, p * (o0 - 0.2) + Vector3.UP * high, Vector3.DOWN, MOSS_B.darkened(0.3))
			if (k * 5 + layer * 3) % 7 == 0:
				_bush(p * (r0 + 0.8) + Vector3.UP * (high + 0.3), _dice.randf_range(1.2, 2.3))
	# Rim jungle: big round trees with a few tall palms.
	for k in 58:
		var a := TAU * k / 58.0
		var way := Vector3(cos(a), 0, sin(a))
		var at := way * (RIM + 14.0 + 7.0 * (k % 3)) + Vector3.UP * 18.0
		if k % 4 == 1:
			_palm(at - way * 3.0, 10.0 + 3.0 * (k % 3))
		else:
			_canopy(at, 5.5 + 1.8 * (k % 3), k)
	# Falls. The one at the back comes out of the stone face.
	for spec: Array in [[0.55, 3.2], [1.35, 1.8], [2.55, 4.2], [3.55, 2.2], [5.75, 2.6]]:
		_fall(spec[0], spec[1], 18.8, 1.4)


func _fall(turn: float, wide: float, top: float, inset: float) -> void:
	var way := Vector3(cos(turn), 0, sin(turn))
	var side := Vector3(-way.z, 0, way.x)
	var r := RIM - inset - 2.0
	const ACROSS := 6
	const DOWN := 10
	_kit.batch = "falls"
	for i in ACROSS:
		for j in DOWN:
			var u0 := float(i) / ACROSS
			var u1 := float(i + 1) / ACROSS
			var v0 := float(j) / DOWN
			var v1 := float(j + 1) / DOWN
			var spots: Array[Vector3] = []
			for uv: Vector2 in [Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1), Vector2(u0, v1)]:
				var bow := 1.2 * sin(uv.x * PI) + 1.6 * minf(uv.y * 3.0, 1.0)
				spots.append(way * (r + 2.6 - bow) + side * (uv.x - 0.5) * wide * 2.0 * (1.0 + 0.15 * uv.y) + Vector3.UP * lerpf(top, POOL, uv.y))
			# The shader reads the place on the sheet from the vertex colour.
			_kit._tri(spots[0], spots[1], spots[2], -way, Color(u0, v0, 0))
			_kit._tri(spots[0], spots[2], spots[3], -way, Color(u0, v1, 0))
	_kit.batch = "glow"
	for k in 9:
		var p := way * (r - 0.6) + side * (k - 4) * wide * 0.28 + Vector3.UP * POOL
		_kit.tube(p, p + Vector3.UP * (0.8 + 0.5 * (k % 3)), 0.9, Color("DDF6EE"), 7, 0.25)
	_kit.batch = "far"


func _bush(at: Vector3, big: float) -> void:
	_kit.tube(at + Vector3.DOWN * big * 0.4, at + Vector3.UP * big * 0.25, big * 0.72, LEAF_C, 7, big, false)
	_kit.tube(at + Vector3.UP * big * 0.25, at + Vector3.UP * big * 0.9, big, LEAF if int(at.x) % 2 else LEAF_B, 7, big * 0.35)


func _canopy(at: Vector3, big: float, k: int) -> void:
	_kit.tube(at + Vector3.DOWN * 3, at + Vector3.UP * big * 0.9, big * 0.13, BARK, 6)
	var tone: Color = [LEAF, LEAF_B, LEAF_C][k % 3]
	for m in 3:
		var a := TAU * m / 3.0 + k
		var p := at + Vector3(cos(a) * big * 0.5, big * (0.75 + 0.16 * m), sin(a) * big * 0.5)
		_kit.tube(p, p + Vector3.UP * big * 0.35, big * 0.55, tone.darkened(0.14), 8, big * 0.82, false)
		_kit.tube(p + Vector3.UP * big * 0.35, p + Vector3.UP * big * 0.85, big * 0.82, tone, 8, big * 0.34)
	if k % 5 == 0:
		for m in 7:
			var a := TAU * m / 7.0
			_kit.tube(at + Vector3(cos(a) * big * 0.7, big * 1.25, sin(a) * big * 0.7), at + Vector3(cos(a) * big * 0.7, big * 1.45, sin(a) * big * 0.7), 0.5, BLOOM, 6, 0.2)


func _palm(at: Vector3, tall: float) -> void:
	var top := at + Vector3(sin(at.x) * 1.6, tall, cos(at.z) * 1.6)
	_kit.tube(at + Vector3.DOWN * 2, top, 0.42, BARK, 6, 0.26)
	for k in 9:
		var a := TAU * k / 9.0
		_frond(top, a, 3.6)


# --- The face -------------------------------------------------------------------------------------------

## A stone head as tall as a house, grown into the cliff behind column five. Water runs from its mouth.
func _face() -> void:
	var turn := -PI * 0.5
	_kit.frame = Transform3D(Basis(Vector3.UP, 0.0), Vector3(0, 0, -RIM + 1.5))
	_kit.batch = "far"
	_kit.ground_shade = false
	_kit.box(Vector3(0, 6, -1), Vector3(21, 27, 8), SAND_B, Basis.IDENTITY, 1.2)
	# Neck and shoulders carry it down into the pool.
	for e: float in [-1.0, 1.0]:
		_kit.box(Vector3(e * 7.4, -9.0, 0.5), Vector3(6.4, 10.0, 7.0), SAND_B, Basis.IDENTITY, 0.8)
		_kit.box(Vector3(e * 13.0, -9.5, 0.5), Vector3(8.0, 7.0, 8.0), SAND_DARK, Basis.IDENTITY, 0.8)
	_kit.box(Vector3(0, -9.0, -1.5), Vector3(12, 10.0, 5), SHADE, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(0, 20.6, 0), Vector3(25, 4.0, 10), SAND, Basis.IDENTITY, 0.8)
	for k in 9:
		_kit.box(Vector3((k - 4) * 2.7, 24.4 + 1.6 * (4 - absi(k - 4)) * 0.5, 0), Vector3(2.0, 5.0 + 1.6 * (4 - absi(k - 4)), 3.0), [CLAY, JADE, SUNNY][absi(k - 4) % 3], Basis.IDENTITY, 0.4)
		_kit.box(Vector3((k - 4) * 2.7, 20.6, 5.1), Vector3(1.6, 1.6, 0.5), SUNNY if k % 2 else CLAY, Basis(Vector3.BACK, PI * 0.25), 0.0)
	_kit.box(Vector3(0, 15.6, 4.2), Vector3(18, 2.4, 3.6), SAND, Basis.IDENTITY, 0.5)
	_kit.box(Vector3(0, 9.4, 5.0), Vector3(4.0, 11.0, 4.4), SAND, Basis.IDENTITY, 0.7)
	_kit.box(Vector3(0, 4.9, 5.6), Vector3(6.0, 2.6, 4.2), SAND, Basis.IDENTITY, 0.6)
	for e: float in [-1.0, 1.0]:
		_kit.box(Vector3(e * 5.7, 11.8, 3.1), Vector3(5.6, 3.6, 0.8), SHADE, Basis.IDENTITY, 0.0)
		_kit.batch = "glow"
		_kit.box(Vector3(e * 5.5, 11.8, 3.6), Vector3(2.3, 2.3, 0.6), Color("5BE0B8"), Basis(Vector3.BACK, PI * 0.25), 0.0)
		_kit.batch = "far"
		_kit.box(Vector3(e * 8.2, 5.6, 3.2), Vector3(4.4, 8.0, 3.2), SAND, Basis(Vector3.UP, e * 0.3), 0.7)
		_kit.box(Vector3(e * 12.6, 8.0, 0.6), Vector3(4.2, 12.0, 5.0), SAND_B, Basis.IDENTITY, 0.7)
		_kit.tube(Vector3(e * 12.8, 2.0, 3.4), Vector3(e * 12.8, 2.0, 4.6), 2.6, JADE, 18)
		_kit.tube(Vector3(e * 12.8, 2.0, 4.6), Vector3(e * 12.8, 2.0, 5.0), 1.3, SUNNY, 14)
		for k in 3:
			_kit.box(Vector3(e * (8.0 + k * 0.9), 7.6 - k * 1.7, 4.9), Vector3(2.6, 0.6, 0.5), CLAY, Basis(Vector3.BACK, e * 0.3), 0.0)
	_kit.box(Vector3(0, -0.2, 3.0), Vector3(12.4, 5.4, 2.4), SHADE, Basis.IDENTITY, 0.0)
	for k in 6:
		_kit.box(Vector3((k - 2.5) * 2.0, 1.7, 4.4), Vector3(1.6, 1.9, 1.0), Color("DDD3B0"), Basis.IDENTITY, 0.2)
	_kit.box(Vector3(0, -3.9, 3.6), Vector3(14.5, 2.6, 4.6), SAND, Basis.IDENTITY, 0.6)
	for k in 11:
		_vine(Vector3(-10 + k * 2.0, 18.6, 5.1), Vector3.BACK, 2.0 + 3.0 * absf(sin(k * 1.7)))
	_kit.frame = Transform3D.IDENTITY
	_fall(turn, 2.9, -2.3, 8.0)
	_kit.ground_shade = true
