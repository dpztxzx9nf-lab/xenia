extends "res://scripts/team_site.gd"
## Skybridge: a glass tube slung between two towers above the clouds. The deck swells in the middle,
## white steel ribs cross overhead, and two long planters of blossom trees flank an open centre lane.
## Everything solid is the same after half a turn.

const SHELL := Color("DDE3E2")
const SHELL_DIM := Color("AEBDC0")
const DECK := Color("6F8C93")
const DECK_B := Color("67848B")
const DARK := Color("2C4750")
const TEAL := Color("1F7F86")
const TEAL_LIGHT := Color("3FA8A8")
const CORAL := Color("E0725E")
const WOOD := Color("B5835A")
const SOIL := Color("5B4238")
const LEAF := Color("4F8F62")
const BLOSSOM := Color("EE9FB2")
const BLOSSOM_B := Color("F6C1C6")
const PANE := Color("3A7F92")
const PANE_B := Color("2F6E82")
const GLOW := Color("FFE9BF")
const SUN := Vector3(-0.66, 0.56, 0.50)
const HALF := 13.2
const STEPS := 14

var _dice := RandomNumberGenerator.new()


func _init() -> void:
	map_id = "skybridge"
	mode_id = ""
	_dice.seed = 12


func _light() -> void:
	_sky("res://shaders/cloud_sky.gdshader", {"sun_way": SUN})
	_air(Color("CDE4E4"), Color("C6D9E2"), 0.62, Color("DDE6E6"), 0.0025)
	_sun(SUN, Color("FFE6CC"), 0.80, 60.0)


func _half(h: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI * h), Vector3.ZERO)


## Half the width of the deck at a distance along the bridge.
func _wide(z: float) -> float:
	return 5.6 + 3.9 * pow(cos(clampf(z / HALF, -1.0, 1.0) * PI * 0.5), 1.3)


func _tall(z: float) -> float:
	return 6.4 + 2.2 * cos(clampf(z / HALF, -1.0, 1.0) * PI * 0.5)


func _node(i: int) -> float:
	return lerpf(-HALF, HALF, float(i) / STEPS)


func _build() -> void:
	_block(Vector3(-13, -2, -17), Vector3(13, 0, 17))
	_deck()
	_tube()
	for h in 2:
		_kit.frame = _half(h)
		_tower(h)
		_planter(Vector3(3.9, 0, 1.5), 0.38)
		_lift_core(Vector3(-6.3, 0, 3.4))
		_seat(Vector3(2.9, 0, 7.0), 0.55)
	_kit.frame = Transform3D.IDENTITY
	_beyond()


func _dress(made: Dictionary) -> void:
	for key: String in ["pane", "pit"]:
		if made.has(key):
			var clear := StandardMaterial3D.new()
			clear.albedo_color = Color(0.72, 0.95, 0.95, 0.12) if key == "pane" else Color(0.35, 0.66, 0.70, 0.42)
			clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			clear.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			clear.cull_mode = BaseMaterial3D.CULL_DISABLED
			made[key].material_override = clear
			made[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Deck ------------------------------------------------------------------------------------

func _deck() -> void:
	_kit.ground_shade = false
	const LANE := 1.55
	for i in STEPS:
		var a := _node(i)
		var b := _node(i + 1)
		_kit.batch = "floor"
		for s: float in [-1.0, 1.0]:
			# Two rows of plates out to the wall, on either side of a glass centre strip.
			var ma := LANE + (_wide(a) - LANE) * 0.5
			var mb := LANE + (_wide(b) - LANE) * 0.5
			_kit.quad(Vector3(s * LANE, 0, a), Vector3(s * LANE, 0, b), Vector3(s * mb, 0, b), Vector3(s * ma, 0, a), Vector3.UP, DECK if i % 2 else DECK_B)
			_kit.quad(Vector3(s * ma, 0, a), Vector3(s * mb, 0, b), Vector3(s * _wide(b), 0, b), Vector3(s * _wide(a), 0, a), Vector3.UP, DECK_B if i % 2 else DECK)
			_kit.quad(Vector3(s * (_wide(a) - 0.75), 0.006, a), Vector3(s * (_wide(b) - 0.75), 0.006, b), Vector3(s * _wide(b), 0.006, b), Vector3(s * _wide(a), 0.006, a), Vector3.UP, SHELL_DIM)
			_flat(minf(s * LANE, s * (LANE + 0.16)), a, maxf(s * LANE, s * (LANE + 0.16)), b, 0.008, SHELL)
		var glass := i >= 3 and i < STEPS - 3
		if glass:
			_kit.batch = "pit"
			_flat(-LANE, a, LANE, b, 0.0, Color.WHITE)
			_kit.batch = "floor"
			_flat(-LANE, a - 0.05, LANE, a + 0.05, 0.006, SHELL)
			_flat(-0.04, a, 0.04, b, 0.005, SHELL)
			# Steel seen through the glass.
			_kit.batch = "main"
			_kit.box(Vector3(0, -0.75, a), Vector3(3.6, 0.35, 0.22), TEAL, Basis.IDENTITY, 0.0)
			_kit.box(Vector3(0, -0.75, (a + b) * 0.5), Vector3(4.0, 0.16, 0.16), TEAL_LIGHT, Basis(Vector3.UP, 0.62 if i % 2 else -0.62), 0.0)
		else:
			_flat(-LANE, a, LANE, b, 0.0, TEAL if i % 2 else TEAL.lightened(0.06))
	_kit.batch = "floor"
	_flat(-LANE, _node(STEPS - 3) - 0.05, LANE, _node(STEPS - 3) + 0.05, 0.006, SHELL)
	_kit.batch = "main"
	for s: float in [-1.0, 1.0]:
		_kit.box(Vector3(s * 1.75, -0.7, 0), Vector3(0.3, 1.2, 16.5), DARK, Basis.IDENTITY, 0.0)
	for h in 2:
		_kit.frame = _half(h)
		_kit.batch = "floor"
		_flat(-1.9, 10.9, 1.9, 11.06, 0.012, BLUE if h == 0 else ORANGE)
		for k in 3:
			var z := 7.6 - k * 0.55
			for s: float in [-1.0, 1.0]:
				_kit.quad(Vector3(0, 0.012, z - 0.5), Vector3(0, 0.012, z - 0.28), Vector3(s * 0.75, 0.012, z + 0.22), Vector3(s * 0.75, 0.012, z), Vector3.UP, SHELL)
	_kit.frame = Transform3D.IDENTITY
	_kit.ground_shade = true


# --- Tube -------------------------------------------------------------------------------------

func _arch(z: float, t: float) -> Vector3:
	# t runs 0 at the left wall over the top to 1 at the right wall.
	var a := PI * t
	return Vector3(-cos(a) * _wide(z), pow(sin(a), 0.72) * _tall(z), z)


func _tube() -> void:
	_kit.ground_shade = false
	for i in STEPS:
		var a := _node(i)
		var b := _node(i + 1)
		for s: float in [-1.0, 1.0]:
			var p := Vector3(s * _wide(a), 0, a)
			var q := Vector3(s * _wide(b), 0, b)
			var way := (q - p).normalized()
			var turn := Basis(way, Vector3.UP, way.cross(Vector3.UP))
			var out := Vector3(s, 0, 0)
			_solid((p + q) * 0.5 + out * 0.5 + Vector3.UP * 5.0, Vector3(p.distance_to(q) + 0.5, 10, 1.0), turn)
			# A solid kerb with a warm light strip and a hand rail in front of the glass.
			_kit.batch = "main"
			var mid := (p + q) * 0.5
			_kit.box(mid + out * 0.04 + Vector3.UP * 0.36, Vector3(p.distance_to(q) + 0.04, 0.72, 0.22), SHELL, turn, 0.0)
			_kit.box(mid - out * 0.03 + Vector3.UP * 1.12, Vector3(p.distance_to(q) + 0.04, 0.08, 0.10), CORAL, turn, 0.0)
			_kit.tube(p + Vector3.UP * 0.7 - out * 0.03, p + Vector3.UP * 1.12 - out * 0.03, 0.035, SHELL_DIM, 6)
			_kit.batch = "glow"
			_kit.box(mid - out * 0.075 + Vector3.UP * 0.12, Vector3(p.distance_to(q), 0.06, 0.02), GLOW, turn, 0.0)
	# Glass skin.
	_kit.batch = "pane"
	const ROUND := 12
	for i in STEPS:
		for k in ROUND:
			var p := _arch(_node(i), float(k) / ROUND)
			var q := _arch(_node(i), float(k + 1) / ROUND)
			var r := _arch(_node(i + 1), float(k + 1) / ROUND)
			var t := _arch(_node(i + 1), float(k) / ROUND)
			if p.y < 3.4 or q.y < 3.4:
				_kit.quad(p, q, r, t, Vector3.UP, Color.WHITE)
	# Crossing ribs, each leaning along the bridge as it climbs over, and a spine on top.
	_kit.batch = "main"
	for lean: float in [-1.0, 1.0]:
		for i in range(0, STEPS + 1, 2):
			var last := Vector3.INF
			for k in 19:
				var t := k / 18.0
				var z := _node(i) + lean * (t - 0.5) * 7.4
				if absf(z) > HALF + 0.05:
					last = Vector3.INF
					continue
				var p := _arch(z, t)
				if last != Vector3.INF:
					_kit.tube(last, p, 0.13, SHELL, 7, -1.0, false)
				last = p
	var tops := PackedVector3Array()
	for i in STEPS + 1:
		tops.append(_arch(_node(i), 0.5))
	for i in STEPS:
		_kit.tube(tops[i], tops[i + 1], 0.24, CORAL, 8, -1.0, false)
	# End hoops where the tube meets the towers.
	for z: float in [-HALF, HALF]:
		for k in 18:
			_kit.tube(_arch(z, k / 18.0), _arch(z, (k + 1) / 18.0), 0.30, CORAL, 8, -1.0, false)
	_kit.ground_shade = true


# --- Towers -------------------------------------------------------------------------------------

func _tower(h: int) -> void:
	var tint := BLUE if h == 0 else ORANGE
	_block(Vector3(-9, 0, HALF - 0.05), Vector3(9, 10, HALF + 1.2))
	_kit.batch = "main"
	# Lobby wall inside the hoop.
	_brick(Vector3(-5.9, 0, HALF), Vector3(5.9, 7.2, HALF + 0.6), TEAL, 0.0)
	_kit.ground_shade = false
	for e: float in [-1.0, 1.0]:
		for k in 5:
			_brick(Vector3(e * (2.3 + k * 0.72) - 0.09, 0, HALF - 0.14), Vector3(e * (2.3 + k * 0.72) + 0.09, 4.3 - k * 0.42, HALF), WOOD, 0.0)
	_kit.ground_shade = true
	_brick(Vector3(-1.75, 0, HALF - 0.16), Vector3(1.75, 3.0, HALF), SHELL, 0.04)
	_brick(Vector3(-1.5, 0.02, HALF - 0.20), Vector3(1.5, 2.75, HALF - 0.1), tint.darkened(0.35), 0.0)
	for e: float in [-0.76, 0.76]:
		_brick(Vector3(e - 0.70, 0.1, HALF - 0.24), Vector3(e + 0.70, 2.62, HALF - 0.16), DARK, 0.0)
	_words("SKYBRIDGE", Vector3(0, 3.62, HALF - 0.17), 180.0, 120, SHELL)
	_kit.batch = "glow"
	_kit.box(Vector3(0, 2.88, HALF - 0.2), Vector3(2.9, 0.09, 0.06), tint, Basis.IDENTITY, 0.0)
	# The tower itself: a tall rounded slab with bands of windows, going up out of sight and down into the cloud.
	_kit.batch = "far"
	_kit.ground_shade = false
	const N := 20
	for k in N:
		var a := PI * k / N
		var b := PI * (k + 1) / N
		var p := Vector3(-cos(a) * 15.0, 0, HALF + 0.6 + 12.0 - sin(a) * 12.0)
		var q := Vector3(-cos(b) * 15.0, 0, HALF + 0.6 + 12.0 - sin(b) * 12.0)
		var out := Vector3((p + q).x, 0, minf((p + q).z - 2.0 * (HALF + 12.6), -0.1)).normalized()
		var y := -46.0
		var row := 0
		while y < 40.0:
			var low := Vector3.UP * y
			var mid := Vector3.UP * (y + 2.1)
			var high := Vector3.UP * (y + 3.0)
			# Leave the front open where the bridge plugs in.
			if y + 3.0 < 0.0 or y > 7.0 or absf((p + q).x) > 13.0:
				var tone := PANE if (k * 3 + row * 5) % 7 else TEAL_LIGHT
				_kit.quad(p + low, q + low, q + mid, p + mid, out, tone if (k + row) % 2 else PANE_B)
				_kit.quad(p + mid + out * 0.25, q + mid + out * 0.25, q + high + out * 0.25, p + high + out * 0.25, out, SHELL)
				_kit.quad(p + mid, q + mid, q + mid + out * 0.25, p + mid + out * 0.25, Vector3.DOWN, SHELL_DIM)
			y += 3.0
			row += 1
	_kit.quad(Vector3(-15, 7.0, HALF + 0.6), Vector3(15, 7.0, HALF + 0.6), Vector3(15, 7.6, HALF + 0.6), Vector3(-15, 7.6, HALF + 0.6), Vector3.FORWARD, SHELL)
	_brick(Vector3(-13, 0, HALF + 3.0), Vector3(13, 8.5, HALF + 3.4), PANE_B, 0.0)
	_kit.ground_shade = true


# --- Cover ---------------------------------------------------------------------------------------

## A long rounded planter with a bench along one side and two blossom trees.
func _planter(at: Vector3, turn: float) -> void:
	var back := _kit.frame
	_kit.frame = back * Transform3D(Basis(Vector3.UP, turn), at)
	const LONG := 2.5
	const DEEP := 0.72
	var ring := PackedVector2Array()
	for k in 20:
		var a := TAU * k / 20.0
		var c := cos(a)
		var s := sin(a)
		ring.append(Vector2(signf(c) * (LONG - DEEP) + c * DEEP if absf(c) > 0.01 else 0.0, s * DEEP))
	var points := PackedVector3Array()
	for k in 12:
		var a := TAU * (k + 0.5) / 12.0
		for y: float in [0.0, 1.12]:
			points.append(Vector3(signf(cos(a)) * (LONG - DEEP) + cos(a) * DEEP, y, sin(a) * DEEP))
	_hull(points)
	_kit.batch = "props"
	_kit.plate(ring, 0.0, 0.14, DARK)
	_kit.plate(_grown(ring, 1.0), 0.14, 0.98, SHELL)
	_kit.plate(_grown(ring, 1.03), 0.98, 1.12, WOOD)
	_kit.plate(_grown(ring, 0.86), 1.12, 1.16, SOIL)
	for k in 13:
		_kit.box(Vector3(-LONG + 0.62 + k * 0.32, 0.56, DEEP + 0.01), Vector3(0.05, 0.7, 0.03), SHELL_DIM, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(-LONG + 0.62 + k * 0.32, 0.56, -DEEP - 0.01), Vector3(0.05, 0.7, 0.03), SHELL_DIM, Basis.IDENTITY, 0.0)
	for k in 11:
		_puff(Vector3(-LONG + 0.45 + k * 0.42, 1.18, 0.22 * sin(k * 2.1)), Vector3(0.28, 0.17, 0.26), 30 + k, LEAF if k % 3 else LEAF.lightened(0.12))
	_tree(Vector3(-1.15, 1.1, 0), 3.3, 5)
	_tree(Vector3(1.25, 1.1, 0), 2.7, 9)
	_kit.frame = back


func _grown(ring: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in ring:
		out.append(p * by)
	return out


## A lumpy low-poly ball, darker underneath.
func _puff(middle: Vector3, reach: Vector3, seed_value: int, color: Color) -> void:
	const ROWS := 5
	const ROUND := 9
	var at := func(i: int, k: int) -> Vector3:
		var up := PI * i / ROWS - PI * 0.5
		var a := TAU * (k + (0.5 if i % 2 else 0.0)) / ROUND
		var r := 1.0 + 0.10 * sin(a * 3.0 + seed_value) + 0.06 * sin(a * 5.0 + i * 2.0 + seed_value)
		return middle + Vector3(cos(up) * cos(a) * r, sin(up), cos(up) * sin(a) * r) * reach
	for i in ROWS:
		for k in ROUND:
			var p: Vector3 = at.call(i, k)
			var q: Vector3 = at.call(i, k + 1)
			var s: Vector3 = at.call(i + 1, k + 1)
			var t: Vector3 = at.call(i + 1, k)
			var out := (p + q + s + t) * 0.25 - middle
			var tone := color.darkened(0.16 * (1.0 - float(i) / (ROWS - 1)))
			if i > 0:
				_kit._tri(p, q, s if i % 2 else t, out, tone)
			if i < ROWS - 1:
				_kit._tri(p if i % 2 else q, s, t, out, tone)


func _tree(foot: Vector3, tall: float, seed_value: int) -> void:
	_solid(foot + Vector3.UP * tall * 0.35, Vector3(0.26, tall * 0.7, 0.26))
	var fork := foot + Vector3(0.12, tall * 0.52, 0.05)
	_kit.tube(foot, fork, 0.14, SOIL.lightened(0.1), 7, 0.10)
	var crown := [Vector3(0.75, 0.86, 0.2), Vector3(-0.7, 0.80, -0.3), Vector3(0.05, 1.08, 0.0), Vector3(0.15, 0.82, -0.75), Vector3(-0.2, 0.84, 0.75)]
	for i in crown.size():
		var c: Vector3 = crown[i]
		var at := foot + Vector3(c.x * tall * 0.3, c.y * tall, c.z * tall * 0.3)
		_kit.tube(fork, at, 0.08, SOIL.lightened(0.1), 5, 0.03, false)
		_puff(at, Vector3(1.0, 0.72, 1.0) * tall * (0.27 if i == 2 else 0.22), seed_value + i, BLOSSOM if i % 2 else BLOSSOM_B)
	# Petals on the deck.
	_kit.batch = "floor"
	for i in 16:
		var a := _dice.randf() * TAU
		var r := _dice.randf_range(0.9, 2.3)
		var p := Vector3(foot.x + cos(a) * r, 0.014, foot.z + sin(a) * r)
		var e := _dice.randf_range(0.04, 0.09)
		_kit.quad(p + Vector3(-e, 0, 0), p + Vector3(0, 0, -e * 0.7), p + Vector3(e, 0, 0), p + Vector3(0, 0, e * 0.7), Vector3.UP, BLOSSOM_B)
	_kit.batch = "props"


## A round lift shaft from deck to roof, doors facing the lane.
func _lift_core(at: Vector3) -> void:
	const R := 1.15
	_pillar(at, R, 10.0)
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.18, R + 0.05, DARK, 24)
	_kit.tube(at + Vector3.UP * 0.18, at + Vector3.UP * 2.75, R, TEAL, 24)
	_kit.tube(at + Vector3.UP * 2.75, at + Vector3.UP * 3.0, R + 0.10, CORAL, 24)
	_kit.ground_shade = false
	_kit.tube(at + Vector3.UP * 3.0, at + Vector3.UP * 7.6, R - 0.12, PANE, 24)
	for y: float in [4.2, 5.4, 6.6]:
		_kit.tube(at + Vector3.UP * y, at + Vector3.UP * (y + 0.14), R - 0.02, SHELL, 24)
	for k in 8:
		var a := TAU * k / 8.0
		_kit.tube(at + Vector3(cos(a), 0, sin(a)) * (R - 0.08) + Vector3.UP * 3.0, at + Vector3(cos(a), 0, sin(a)) * (R - 0.08) + Vector3.UP * 7.6, 0.05, SHELL, 5)
	_kit.ground_shade = true
	for e: float in [0.0, PI]:
		var way := Vector3(cos(e), 0, sin(e))
		var spin := Basis(Vector3.UP, -e)
		_kit.box(at + way * (R - 0.05) + Vector3.UP * 1.22, Vector3(0.16, 2.2, 1.0), SHELL_DIM, spin, 0.02)
		_kit.box(at + way * (R - 0.01) + Vector3.UP * 1.22, Vector3(0.12, 2.1, 0.03), DARK, spin, 0.0)
		_kit.batch = "glow"
		_kit.box(at + way * (R + 0.0) + Vector3.UP * 2.5, Vector3(0.10, 0.12, 0.5), GLOW, spin, 0.0)
		_kit.batch = "main"


## A solid curved bench with a high back: low cover near each start.
func _seat(at: Vector3, turn: float) -> void:
	var back := _kit.frame
	_kit.frame = back * Transform3D(Basis(Vector3.UP, turn), at)
	_kit.batch = "props"
	_solid(Vector3(0, 0.56, 0), Vector3(2.5, 1.12, 0.5))
	_brick(Vector3(-1.25, 0, -0.25), Vector3(1.25, 0.10, 0.25), DARK, 0.0)
	_brick(Vector3(-1.25, 0.10, -0.25), Vector3(1.25, 1.04, 0.25), CORAL, 0.05)
	_brick(Vector3(-1.28, 1.02, -0.28), Vector3(1.28, 1.12, 0.28), SHELL, 0.03)
	for k in 4:
		_kit.box(Vector3(-0.94 + k * 0.626, 0.6, 0.255), Vector3(0.54, 0.66, 0.05), CORAL.darkened(0.14), Basis.IDENTITY, 0.02)
		_kit.box(Vector3(-0.94 + k * 0.626, 0.6, -0.255), Vector3(0.54, 0.66, 0.05), CORAL.darkened(0.14), Basis.IDENTITY, 0.02)
	_kit.frame = back


# --- Around ----------------------------------------------------------------------------------------

func _beyond() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	# Other towers rising through the cloud, each with a bridge or a ring of its own.
	var i := 0
	for spec: Array in [[-62, -20, 9, 26], [-48, 34, 7, 14], [-95, 12, 12, 44], [58, 26, 8, 20], [74, -24, 11, 38], [46, -52, 7, 10], [-40, -66, 9, 30], [110, 40, 14, 50], [-120, -60, 15, 34]]:
		var at := Vector3(spec[0], -46, spec[1])
		var r: float = spec[2]
		var top: float = spec[3]
		var tone := Color("5E9AA6").lerp(Color("A9C4C8"), clampf(at.length() / 160.0, 0.0, 0.8))
		_kit.tube(at, Vector3(at.x, top, at.z), r, tone, 16, r * 0.82)
		var y := -40.0
		while y < top - 3.0:
			var f := lerpf(r, r * 0.82, (y + 46.0) / (top + 46.0))
			_kit.tube(Vector3(at.x, y, at.z), Vector3(at.x, y + 1.1, at.z), f + 0.2, SHELL_DIM.lerp(tone, 0.45), 16)
			y += 4.4
		_kit.tube(Vector3(at.x, top, at.z), Vector3(at.x, top + 1.5, at.z), r * 0.95, SHELL_DIM, 16, r * 0.6)
		_kit.tube(Vector3(at.x, top + 1.5, at.z), Vector3(at.x, top + 9.0, at.z), 0.35, CORAL, 6, 0.05)
		i += 1
	_kit.tube(Vector3(-62, 8, -20), Vector3(-48, 5, 34), 1.8, SHELL, 10)
	_kit.tube(Vector3(58, 8, 26), Vector3(74, 14, -24), 2.0, SHELL, 10)
	_kit.ground_shade = true
