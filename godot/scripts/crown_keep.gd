extends "res://scripts/team_site.gd"
## What the Crown Chase castle roof looks like. Nothing here is solid: crown_map.gd holds every body,
## and each one is drawn at its real size. Anything taller stands outside the parapet.

const FLAG := Color("5E6C86")
const FLAG_B := Color("586580")
const FLAG_C := Color("66748F")
const STONE := Color("75829B")
const STONE_B := Color("6A7790")
const STONE_DARK := Color("3C4760")
const SLATE := Color("2F4C68")
const SLATE_B := Color("28425C")
const RED := Color("A92F42")
const RED_DARK := Color("7C2234")
const BLUE_CLOTH := Color("2E6FA0")
const BLUE_DARK := Color("235678")
const GILT := Color("E2B04A")
const GILT_DARK := Color("A87A2E")
const TIMBER := Color("7A5038")
const TIMBER_DARK := Color("553829")
const FIRE := Color("FFC65C")
const PANE := Color("FFD98A")
const PINE := Color("1E3B45")
const E := 21.0
const RISE := 1.80
const MOON := Vector3(-0.62, 0.66, 0.42)

var _dice := RandomNumberGenerator.new()


func _init() -> void:
	map_id = "crown_chase"
	mode_id = ""
	_dice.seed = 9


func _light() -> void:
	_sky("res://shaders/aurora_sky.gdshader")
	_air(Color("16243F"), Color("9DBCE0"), 0.80, Color("35536E"), 0.0035)
	_sun(MOON, Color("CFE6F2"), 0.72, 80.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_lamp(Vector3(x * 19.2, 2.6, z * 19.2), FIRE, 1.9, 12.0)
	_lamp(Vector3(0, 3.6, -19.2), FIRE, 1.4, 11.0)
	_lamp(Vector3(0, 2.6, 0), GILT, 0.7, 7.0)


func _build() -> void:
	_floor()
	_walls()
	for s: float in [-1.0, 1.0]:
		_walk(s)
		for end: float in [-1.0, 1.0]:
			_ramp(s, end)
			_chest(Vector3(s * 4.95, 0, end * 7.15), s)
			_tower(Vector3(s * 24.6, 0, end * 24.6), s, end)
	_keep()
	_below()


# --- Roof ------------------------------------------------------------------------------------

func _floor() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	# Big worn flags, laid in courses of uneven length.
	var z := -E
	var row := 0
	while z < E - 0.01:
		var x := -E - (1.3 if row % 2 else 0.0)
		while x < E:
			var w := 2.4 + 0.8 * _dice.randf()
			_flat(maxf(x, -E) + 0.03, z + 0.03, minf(x + w, E) - 0.03, z + 2.07, 0.0, [FLAG, FLAG_B, FLAG_C][_dice.randi() % 3])
			x += w
		z += 2.1
		row += 1
	_flat(-E, -E, E, E, -0.012, STONE_DARK)
	# Carpets run to the crown from each side; the ends are the starting lines.
	for q in 4:
		_kit.frame = Transform3D(Basis(Vector3.UP, PI * 0.5 * q), Vector3.ZERO)
		var tint := RED if q % 2 == 0 else BLUE_CLOTH
		var dark := RED_DARK if q % 2 == 0 else BLUE_DARK
		var far := 17.6 if q % 2 == 0 else 7.2
		_flat(-1.5, 3.3, 1.5, far, 0.010, dark)
		_flat(-1.22, 3.3, 1.22, far - 0.25, 0.015, tint)
		for s: float in [-1.0, 1.0]:
			_flat(minf(s * 1.02, s * 1.12), 3.4, maxf(s * 1.02, s * 1.12), far - 0.35, 0.019, GILT)
		var k := 5.0
		while k < far - 1.2:
			_lozenge(Vector3(0, 0.019, k), 0.34, 0.52, GILT_DARK)
			_lozenge(Vector3(0, 0.022, k), 0.22, 0.36, dark)
			k += 1.9
		for f in 12:
			_flat(-1.42 + f * 0.25, far, -1.32 + f * 0.25, far + 0.22, 0.010, GILT)
	_kit.frame = Transform3D.IDENTITY
	# The crown's round: rings, rays and an inlaid crown.
	_ring(0.0, 3.35, 0.024, STONE_DARK)
	_ring(3.05, 3.28, 0.028, GILT)
	_ring(2.2, 2.3, 0.028, GILT_DARK)
	for k in 24:
		var a := TAU * k / 24.0
		var way := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-way.z, 0, way.x) * 0.10
		_kit._tri(way * 2.38 - side + Vector3.UP * 0.028, way * 2.38 + side + Vector3.UP * 0.028, way * 2.98 + Vector3.UP * 0.028, Vector3.UP, GILT if k % 2 else STONE)
	_flat(-1.1, 0.75, 1.1, 1.1, 0.030, GILT)
	for k in 5:
		var x := (k - 2) * 0.55
		var tip := -1.05 if k == 2 else (-0.75 if k % 2 == 0 else -0.35)
		_kit._tri(Vector3(x * 0.8 - 0.26, 0.030, 0.68), Vector3(x * 0.8 + 0.26, 0.030, 0.68), Vector3(x * 1.15, 0.030, tip), Vector3.UP, GILT)
		_lozenge(Vector3(x * 1.15, 0.033, tip - 0.12), 0.13, 0.13, PANE)
	# Grapple marks sit where the mode's own anchors are.
	for at: Vector3 in [Vector3(0, 0, 13.5), Vector3(0, 0, -13.5), Vector3(16, 0, 0), Vector3(-16, 0, 0),
			Vector3(10, RISE, 7), Vector3(10, RISE, 0), Vector3(10, RISE, -7), Vector3(-10, RISE, -7), Vector3(-10, RISE, 0), Vector3(-10, RISE, 7)]:
		_lozenge(at + Vector3.UP * 0.030, 0.62, 0.62, GILT)
		_lozenge(at + Vector3.UP * 0.034, 0.46, 0.46, STONE_DARK)
		_lozenge(at + Vector3.UP * 0.038, 0.20, 0.20, PANE)
	_kit.ground_shade = true


func _lozenge(at: Vector3, wide: float, long: float, color: Color) -> void:
	_kit.quad(at + Vector3(-wide, 0, 0), at + Vector3(0, 0, -long), at + Vector3(wide, 0, 0), at + Vector3(0, 0, long), Vector3.UP, color)


func _ring(inner: float, outer: float, y: float, color: Color) -> void:
	for k in 48:
		var p := Vector3(cos(TAU * k / 48.0), 0, sin(TAU * k / 48.0))
		var q := Vector3(cos(TAU * (k + 1) / 48.0), 0, sin(TAU * (k + 1) / 48.0))
		if inner <= 0.0:
			_kit._tri(Vector3.UP * y, p * outer + Vector3.UP * y, q * outer + Vector3.UP * y, Vector3.UP, color)
		else:
			_kit.quad(p * inner + Vector3.UP * y, q * inner + Vector3.UP * y, q * outer + Vector3.UP * y, p * outer + Vector3.UP * y, Vector3.UP, color)


# --- Parapet --------------------------------------------------------------------------------------

func _walls() -> void:
	for q in 4:
		_kit.frame = Transform3D(Basis(Vector3.UP, PI * 0.5 * q), Vector3.ZERO)
		_kit.batch = "main"
		# The solid parapet, exactly as thick and tall as its body.
		_brick(Vector3(-E, 0, E - 0.48), Vector3(E, 1.18, E), STONE_B, 0.0)
		_brick(Vector3(-E, 1.18, E - 0.50), Vector3(E, 1.28, E + 0.02), STONE, 0.02)
		for k in 21:
			_kit.box(Vector3(-E + 1.0 + k * 2.0, 0.86 if k % 2 else 0.42, E - 0.485), Vector3(1.5, 0.34, 0.03), STONE, Basis.IDENTITY, 0.0)
		_kit.ground_shade = false
		# Battlements standing on brackets outside the walkable edge.
		_brick(Vector3(-E - 0.2, -1.4, E), Vector3(E + 0.2, 0.9, E + 0.9), STONE_B, 0.0)
		for k in 15:
			var x := -E + 1.5 + k * 2.79
			_brick(Vector3(x - 0.85, 0.9, E + 0.06), Vector3(x + 0.85, 2.05, E + 0.86), STONE, 0.05)
			_brick(Vector3(x - 0.92, 2.05, E), Vector3(x + 0.92, 2.2, E + 0.92), SLATE, 0.03)
			_brick(Vector3(x - 0.25, -2.3, E), Vector3(x + 0.25, -1.4, E + 0.6), STONE_DARK, 0.0)
		# Curtain wall falling away into the dark.
		_kit.batch = "far"
		_brick(Vector3(-E, -34, E - 0.6), Vector3(E, -1.4, E), STONE_B, 0.0)
		for k in 7:
			_brick(Vector3(-18.6 + k * 6.2 - 0.9, -34, E), Vector3(-18.6 + k * 6.2 + 0.9, -4.0, E + 1.1), STONE_DARK, 0.0)
		# Heraldic banners hang on the inner face, flat to the stone.
		_kit.batch = "main"
		for x: float in [-12.0, -5.6, 5.6, 12.0]:
			var tint := RED if q % 2 == 0 else BLUE_CLOTH
			_kit.quad(Vector3(x - 0.6, 1.12, E - 0.51), Vector3(x + 0.6, 1.12, E - 0.51), Vector3(x + 0.6, 0.34, E - 0.51), Vector3(x - 0.6, 0.34, E - 0.51), Vector3.FORWARD, tint)
			_kit._tri(Vector3(x - 0.6, 0.34, E - 0.51), Vector3(x + 0.6, 0.34, E - 0.51), Vector3(x, 0.10, E - 0.51), Vector3.FORWARD, tint)
			_kit.box(Vector3(x, 0.72, E - 0.52), Vector3(0.34, 0.34, 0.02), GILT, Basis(Vector3.BACK, PI * 0.25), 0.0)
			_kit.box(Vector3(x, 1.13, E - 0.53), Vector3(1.4, 0.05, 0.05), GILT_DARK, Basis.IDENTITY, 0.0)
		_kit.ground_shade = true
	_kit.frame = Transform3D.IDENTITY


## A fat round corner tower with a slate cone, lit windows and a pennant.
func _tower(at: Vector3, s: float, end: float) -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	_kit.tube(at + Vector3.DOWN * 34, at + Vector3.UP * 6.6, 4.2, STONE_B, 20)
	_kit.tube(at + Vector3.UP * 6.2, at + Vector3.UP * 7.0, 4.2, STONE, 20, 4.9)
	_kit.tube(at + Vector3.UP * 7.0, at + Vector3.UP * 8.6, 4.9, STONE, 20)
	for k in 10:
		var a := TAU * k / 10.0
		_kit.box(at + Vector3(cos(a), 0, sin(a)) * 4.72 + Vector3.UP * 9.0, Vector3(0.7, 0.9, 1.5), STONE, Basis(Vector3.UP, -a), 0.0)
	_kit.tube(at + Vector3.UP * 8.6, at + Vector3.UP * 9.6, 4.0, STONE_DARK, 20)
	_kit.tube(at + Vector3.UP * 9.6, at + Vector3.UP * 17.5, 4.7, SLATE, 20, 0.12)
	for y: float in [10.9, 12.8, 14.6]:
		var r := lerpf(4.7, 0.12, (y - 9.6) / 7.9)
		_kit.tube(at + Vector3.UP * y, at + Vector3.UP * (y + 0.18), r + 0.10, SLATE_B, 20)
	_kit.tube(at + Vector3.UP * 17.4, at + Vector3.UP * 20.4, 0.08, GILT, 6)
	var cloth := RED if s * end > 0.0 else BLUE_CLOTH
	for side: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
		_kit._tri(at + Vector3(0, 20.2, 0), at + Vector3(0, 18.9, 0), at + Vector3(3.0, 19.4, 0.4), side, cloth)
	# Windows and a fire bowl toward the roof.
	var home := Vector3(-s, 0, -end).normalized()
	for turn: float in [-0.55, 0.0, 0.55]:
		var way := home.rotated(Vector3.UP, turn)
		var spin := Basis.looking_at(-way, Vector3.UP)
		_kit.batch = "far"
		_kit.box(at + way * 4.2 + Vector3.UP * 4.4, Vector3(1.0, 2.0, 0.16), STONE_DARK, spin, 0.0)
		_kit.batch = "glow"
		_kit.box(at + way * 4.28 + Vector3.UP * 4.4, Vector3(0.6, 1.6, 0.12), PANE, spin, 0.0)
	_kit.batch = "main"
	var bowl := Vector3(s * 21.0, 1.28, end * 21.0) - Vector3(s, 0, end) * 0.22
	_kit.tube(bowl, bowl + Vector3.UP * 0.55, 0.16, STONE_DARK, 8, 0.12)
	_kit.tube(bowl + Vector3.UP * 0.55, bowl + Vector3.UP * 0.95, 0.24, GILT_DARK, 12, 0.52)
	_flame(bowl + Vector3.UP * 0.92, 1.0)
	_kit.ground_shade = true


func _flame(at: Vector3, big: float) -> void:
	_kit.batch = "glow"
	for k in 5:
		var a := TAU * k / 5.0
		var foot := at + Vector3(cos(a), 0, sin(a)) * 0.20 * big
		_kit.tube(foot, foot + Vector3(cos(a + 1.0) * 0.08, 0.55 + 0.18 * (k % 3), sin(a + 1.0) * 0.08) * big, 0.17 * big, Color("FF9A3C"), 6, 0.0, false)
	_kit.tube(at, at + Vector3.UP * 1.05 * big, 0.22 * big, FIRE, 7, 0.0, false)
	_kit.batch = "main"


# --- Raised walks -------------------------------------------------------------------------------------

func _walk(s: float) -> void:
	var tint := BLUE_CLOTH if s < 0.0 else RED
	var dark := BLUE_DARK if s < 0.0 else RED_DARK
	var x := s * 10.0
	_kit.batch = "main"
	_brick(Vector3(x - 2.4, RISE - 0.37, -7.04), Vector3(x + 2.4, RISE - 0.02, 7.04), TIMBER_DARK, 0.0)
	for k in 22:
		_kit.box(Vector3(x, RISE - 0.02, -6.72 + k * 0.64), Vector3(4.8, 0.04, 0.60), TIMBER if k % 2 else TIMBER.lightened(0.05), Basis.IDENTITY, 0.0)
	_flat(x - 1.05, -7.04, x + 1.05, 7.04, RISE + 0.006, dark)
	_flat(x - 0.85, -7.04, x + 0.85, 7.04, RISE + 0.011, tint)
	for e: float in [-1.0, 1.0]:
		_flat(minf(x + e * 0.70, x + e * 0.76), -7.04, maxf(x + e * 0.70, x + e * 0.76), 7.04, RISE + 0.015, GILT)
		_brick(Vector3(minf(x + e * 2.30, x + e * 2.42), RISE - 0.34, -7.04), Vector3(maxf(x + e * 2.30, x + e * 2.42), RISE + 0.012, 7.04), GILT_DARK, 0.0)
		for post: float in [-5, 0, 5]:
			_brick(Vector3(x + e * 1.91 - 0.215, 0, post - 0.4), Vector3(x + e * 1.91 + 0.215, 1.43, post + 0.4), STONE, 0.03)
			_brick(Vector3(x + e * 1.91 - 0.25, 0, post - 0.44), Vector3(x + e * 1.91 + 0.25, 0.16, post + 0.44), STONE_DARK, 0.0)
		# Short cloth swags under the edge, above head height for nobody: they stay within the deck's own depth.
		for k in 10:
			var z := -6.3 + k * 1.4
			for face: float in [-1.0, 1.0]:
				_kit._tri(Vector3(x + e * 2.41, RISE - 0.34, z - 0.45), Vector3(x + e * 2.41, RISE - 0.34, z + 0.45), Vector3(x + e * 2.41, RISE - 0.68, z), Vector3(e * face, 0, 0), tint if k % 2 else GILT)


func _ramp(s: float, end: float) -> void:
	var tint := BLUE_CLOTH if s < 0.0 else RED
	var x := s * 10.0
	var n := 10
	_kit.batch = "main"
	for k in n:
		var z0 := end * lerpf(12.60, 7.0, float(k) / n)
		var z1 := end * lerpf(12.60, 7.0, float(k + 1) / n)
		var y0 := RISE * k / n
		var y1 := RISE * (k + 1) / n
		_kit.quad(Vector3(x - 2.4, y0, z0), Vector3(x + 2.4, y0, z0), Vector3(x + 2.4, y1, z1), Vector3(x - 2.4, y1, z1), Vector3.UP, TIMBER if k % 2 else TIMBER.lightened(0.05))
		_kit.quad(Vector3(x - 0.85, y0 + 0.012, z0), Vector3(x + 0.85, y0 + 0.012, z0), Vector3(x + 0.85, y1 + 0.012, z1), Vector3(x - 0.85, y1 + 0.012, z1), Vector3.UP, tint)
		for e: float in [-1.0, 1.0]:
			_kit.quad(Vector3(x + e * 2.2, y0 + 0.012, z0), Vector3(x + e * 2.4, y0 + 0.012, z0), Vector3(x + e * 2.4, y1 + 0.012, z1), Vector3(x + e * 2.2, y1 + 0.012, z1), Vector3.UP, GILT)
			_kit.quad(Vector3(x + e * 2.4, 0, z0), Vector3(x + e * 2.4, y0, z0), Vector3(x + e * 2.4, y1, z1), Vector3(x + e * 2.4, 0, z1), Vector3(e, 0, 0), STONE_B if k % 2 else STONE)


## A royal strongbox the size of a small car: iron bands, a curved lid and a gold lock.
func _chest(at: Vector3, s: float) -> void:
	_kit.batch = "props"
	var body := RED_DARK if s > 0.0 else BLUE_DARK
	_brick(at + Vector3(-1.05, 0, -1.4), at + Vector3(1.05, 0.10, 1.4), STONE_DARK, 0.0)
	_brick(at + Vector3(-1.02, 0.10, -1.37), at + Vector3(1.02, 0.58, 1.37), body, 0.0)
	_brick(at + Vector3(-1.05, 0.56, -1.4), at + Vector3(1.05, 0.64, 1.4), GILT_DARK, 0.0)
	_brick(at + Vector3(-1.03, 0.64, -1.38), at + Vector3(1.03, 0.84, 1.38), body.lightened(0.08), 0.06)
	for z: float in [-1.15, -0.4, 0.4, 1.15]:
		_brick(at + Vector3(-1.06, 0.0, z - 0.10), at + Vector3(1.06, 0.856, z + 0.10), GILT, 0.02)
		for e: float in [-1.0, 1.0]:
			for y: float in [0.2, 0.45]:
				_kit.box(at + Vector3(e * 1.07, y, z), Vector3(0.03, 0.07, 0.07), PANE, Basis.IDENTITY, 0.0)
	for e: float in [-1.0, 1.0]:
		_kit.box(at + Vector3(e * 1.08, 0.58, 0), Vector3(0.08, 0.34, 0.42), GILT_DARK, Basis.IDENTITY, 0.02)
		_kit.box(at + Vector3(e * 1.13, 0.56, 0), Vector3(0.02, 0.14, 0.08), STONE_DARK, Basis.IDENTITY, 0.0)


# --- The keep -----------------------------------------------------------------------------------------

## The great keep on the north side, topped with a giant gilded crown.
func _keep() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	var z := -E - 1.4
	_brick(Vector3(-11, -34, z - 14), Vector3(11, 11, z), STONE_B, 0.0)
	_brick(Vector3(-11.5, 10.4, z - 14.5), Vector3(11.5, 11.6, z + 0.5), STONE, 0.0)
	for k in 9:
		_brick(Vector3(-11.3 + k * 2.65, 11.6, z - 0.5), Vector3(-9.9 + k * 2.65, 12.9, z + 0.5), STONE, 0.0)
	for e: float in [-1.0, 1.0]:
		_brick(Vector3(e * 9.7 - 1.3, -34, z), Vector3(e * 9.7 + 1.3, 9.0, z + 0.9), STONE, 0.0)
		_kit.quad(Vector3(e * 9.7 - 1.4, 9.0, z + 1.0), Vector3(e * 9.7 + 1.4, 9.0, z + 1.0), Vector3(e * 9.7 + 1.4, 10.4, z), Vector3(e * 9.7 - 1.4, 10.4, z), Vector3(0, 1, 1), SLATE)
		# Long banners either side of the window.
		_kit.quad(Vector3(e * 6.4 - 1.1, 9.4, z + 0.12), Vector3(e * 6.4 + 1.1, 9.4, z + 0.12), Vector3(e * 6.4 + 1.1, 3.0, z + 0.12), Vector3(e * 6.4 - 1.1, 3.0, z + 0.12), Vector3.BACK, RED if e > 0.0 else BLUE_CLOTH)
		_kit._tri(Vector3(e * 6.4 - 1.1, 3.0, z + 0.12), Vector3(e * 6.4 + 1.1, 3.0, z + 0.12), Vector3(e * 6.4, 2.0, z + 0.12), Vector3.BACK, RED if e > 0.0 else BLUE_CLOTH)
		_kit.box(Vector3(e * 6.4, 9.45, z + 0.2), Vector3(2.6, 0.14, 0.14), GILT, Basis.IDENTITY, 0.0)
		_little_crown(Vector3(e * 6.4, 6.2, z + 0.16), 0.75)
	# Rose window.
	var hub := Vector3(0, 6.6, z + 0.10)
	for k in 24:
		var a := TAU * k / 24.0
		var b := TAU * (k + 1) / 24.0
		var p := Vector3(cos(a), sin(a), 0)
		var q := Vector3(cos(b), sin(b), 0)
		_kit.batch = "glow"
		_kit.quad(hub + p * 1.0, hub + q * 1.0, hub + q * 2.6, hub + p * 2.6, Vector3.BACK, [PANE, Color("F08A5A"), Color("7FC4E8")][k % 3])
		_kit._tri(hub, hub + p * 0.9, hub + q * 0.9, Vector3.BACK, PANE)
		_kit.batch = "far"
		_kit.tube(hub + p * 2.75, hub + q * 2.75, 0.26, STONE, 6, -1.0, false)
		_kit.tube(hub + p * 0.95 + Vector3.BACK * 0.05, hub + q * 0.95 + Vector3.BACK * 0.05, 0.09, STONE_DARK, 5, -1.0, false)
		if k % 2 == 0:
			_kit.tube(hub + p * 0.95 + Vector3.BACK * 0.05, hub + p * 2.7 + Vector3.BACK * 0.05, 0.07, STONE_DARK, 5, -1.0, false)
	# The gilded crown on the roof.
	var c := Vector3(0, 11.6, z - 6.5)
	_kit.tube(c, c + Vector3.UP * 1.8, 5.2, GILT, 28)
	_kit.tube(c + Vector3.UP * 0.1, c + Vector3.UP * 0.5, 5.4, GILT_DARK, 28)
	_kit.tube(c + Vector3.UP * 1.4, c + Vector3.UP * 1.8, 5.4, GILT_DARK, 28)
	for k in 8:
		var a := TAU * (k + 0.5) / 8.0
		var way := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-way.z, 0, way.x)
		var foot := c + way * 5.2 + Vector3.UP * 1.7
		var tip := c + way * 6.4 + Vector3.UP * 6.4
		for f: float in [-1.0, 1.0]:
			_kit._tri(foot - side * 1.9, foot + side * 1.9, tip, way * f, GILT if f > 0.0 else GILT_DARK)
		_kit.batch = "glow"
		_kit.tube(tip + Vector3.DOWN * 0.2, tip + Vector3.UP * 0.45, 0.28, PANE, 8, 0.50)
		_kit.tube(tip + Vector3.UP * 0.45, tip + Vector3.UP * 1.1, 0.50, PANE, 8, 0.05)
		_kit.box(c + way * 5.24 + Vector3.UP * 0.95, Vector3(0.14, 0.6, 0.9), Color("E8566A") if k % 2 else Color("63C9EE"), Basis(Vector3.UP, -a), 0.0)
		_kit.batch = "far"
	_kit.ground_shade = true


func _little_crown(at: Vector3, big: float) -> void:
	_kit.quad(at + Vector3(-big, -big * 0.6, 0), at + Vector3(big, -big * 0.6, 0), at + Vector3(big, -big * 0.25, 0), at + Vector3(-big, -big * 0.25, 0), Vector3.BACK, GILT)
	for k in 3:
		var x := (k - 1) * big * 0.66
		_kit._tri(at + Vector3(x - big * 0.34, -big * 0.2, 0), at + Vector3(x + big * 0.34, -big * 0.2, 0), at + Vector3(x * 1.2, big * (0.75 if k == 1 else 0.5), 0), Vector3.BACK, GILT)


# --- Below --------------------------------------------------------------------------------------------

func _below() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	_kit.quad(Vector3(-420, -34, -420), Vector3(420, -34, -420), Vector3(420, -34, 420), Vector3(-420, -34, 420), Vector3.UP, Color("24405A"))
	for k in 9:
		var a := TAU * k / 9.0 + 0.3
		_kit.tube(Vector3(cos(a) * 88, -36, sin(a) * 88), Vector3(cos(a) * 88, -27, sin(a) * 88), 34, PINE, 9, 14)
	# A village on the slope, its windows lit.
	for k in 46:
		var a := TAU * k / 46.0 * 2.0 + _dice.randf() * 0.2
		var far := 44.0 + (k % 4) * 8.0 + _dice.randf() * 3.0
		var at := Vector3(cos(a) * far, -34, sin(a) * far)
		if at.z < -20.0 and absf(at.x) < 20.0:
			continue
		_house(at, Basis(Vector3.UP, _dice.randf() * TAU), _dice.randf_range(6.0, 13.0))
	for k in 90:
		var a := _dice.randf() * TAU
		var far := _dice.randf_range(70.0, 130.0)
		var at := Vector3(cos(a) * far, -30, sin(a) * far)
		var tall := _dice.randf_range(9.0, 17.0)
		_kit.tube(at, at + Vector3.UP * tall, tall * 0.26, PINE.lightened(_dice.randf() * 0.06), 7, 0.0, false)
	for k in 13:
		var a := TAU * k / 13.0
		var wide := 70.0 + 30.0 * (k % 3)
		var tall := 74.0 + 34.0 * ((k * 5) % 4)
		var at := Vector3(cos(a) * 300, -40, sin(a) * 300)
		_kit.tube(at, at + Vector3.UP * tall * 0.62, wide, Color("2A4965"), 7, wide * 0.36, false)
		_kit.tube(at + Vector3.UP * tall * 0.62, at + Vector3.UP * tall, wide * 0.36, Color("A9C9DA"), 7, 0.0, false)
	_kit.ground_shade = true


func _house(at: Vector3, spin: Basis, tall: float) -> void:
	var back := _kit.frame
	_kit.frame = Transform3D(spin, at)
	_brick(Vector3(-2.6, 0, -2), Vector3(2.6, tall, 2), STONE_DARK.lightened(0.08), 0.0)
	for e: float in [-1.0, 1.0]:
		_kit.quad(Vector3(-3, tall - 0.2, e * 2.5), Vector3(3, tall - 0.2, e * 2.5), Vector3(3, tall + 2.6, 0), Vector3(-3, tall + 2.6, 0), Vector3(0, 1, e), SLATE)
		_kit._tri(Vector3(e * 2.6, tall, -2), Vector3(e * 2.6, tall, 2), Vector3(e * 2.6, tall + 2.4, 0), Vector3(e, 0, 0), STONE_DARK)
		_kit.batch = "glow"
		for x: float in [-1.3, 1.3]:
			_kit.box(Vector3(x, tall - 1.7, e * 2.02), Vector3(0.7, 0.9, 0.05), PANE, Basis.IDENTITY, 0.0)
		_kit.batch = "far"
	_kit.frame = back
