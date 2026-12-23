extends "res://scripts/range_site.gd"
## Steel Clear: the test deck of an orbital station, open to space, with a ringed world overhead.

const WHITE_B := Color("C9CBD6")
const WHITE_C := Color("B4B7C6")
const DECK := Color("8E92A6")
const DECK_B := Color("83879C")
const SEAM := Color("4A4D66")
const CORAL := Color("F0644B")
const LILAC := Color("A79BD0")
const LILAC_B := Color("9A8EC4")
const PANEL := Color("2B3F8C")
const PANEL_B := Color("35509F")
const MINT := Color("86F0D0")

var _spinner: Node3D


func _light() -> void:
	_sky("res://shaders/orbit_sky.gdshader")
	_air(Color("121228"), Color("B9B6E6"), 0.50, Color("121228"), 0.0)
	_sun(Vector3(0.7, 0.85, 0.35), Color("FFF4E4"), 0.86, 45.0)


func _build() -> void:
	_deck()
	_walls()
	_station()
	_lines(MINT)


func _deck() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	_flat(-11, -18, 11, 7, -0.01, SEAM)
	# Six-sided plates.
	const R := 1.22
	for i in 13:
		for k in 15:
			var c := Vector3((i - 6) * R * 1.5, 0.0, 6.0 - k * R * 1.732 - (R * 0.866 if i % 2 else 0.0))
			for m in 6:
				var a := TAU * m / 6.0
				var b := TAU * (m + 1) / 6.0
				var p := c + Vector3(cos(a), 0, sin(a)) * R * 0.97
				var q := c + Vector3(cos(b), 0, sin(b)) * R * 0.97
				p = Vector3(clampf(p.x, -11, 11), 0, clampf(p.z, -18, 7))
				q = Vector3(clampf(q.x, -11, 11), 0, clampf(q.z, -18, 7))
				if (p - c).cross(q - c).length() > 0.001 and absf(c.x) < 11.0 and c.z > -18.0 and c.z < 7.0:
					_kit._tri(c, p, q, Vector3.UP, DECK if (i + k) % 3 else DECK_B)
	for k in 11:
		var x := -10.0 + k * 2.0
		_kit.quad(Vector3(x - 0.5, 0.008, -1.5), Vector3(x + 0.1, 0.008, -1.5), Vector3(x + 0.5, 0.008, -1.02), Vector3(x - 0.1, 0.008, -1.02), Vector3.UP, CORAL)
	_kit.ground_shade = true


func _walls() -> void:
	_kit.batch = "main"
	for s: float in [-1.0, 1.0]:
		_brick(Vector3(s * SIDE, 0, stop), Vector3(s * 11.25, 3.8, BACK), WHITE_C, 0.0)
		_brick(Vector3(s * 10.7, 0, stop), Vector3(s * 11.25, 0.5, BACK), SEAM, 0.0)
		for k in 8:
			var z := stop + 1.6 + k * 3.12
			_kit.box(Vector3(s * 10.75, 2.1, z), Vector3(0.05, 2.7, 2.9), WHITE_B, Basis.IDENTITY, 0.02)
			_kit.tube(Vector3(s * 10.75, 2.2, z), Vector3(s * 10.68, 2.2, z), 0.72, CORAL if k % 2 else WHITE_C, 20)
			_kit.tube(Vector3(s * 10.75, 2.2, z), Vector3(s * 10.665, 2.2, z), 0.56, Color("1C1F42"), 20)
			_star(Vector3(s * 10.66, 2.35, z + 0.1), 0.10, Vector3(-s, 0, 0), Vector3.UP, Color("F6EBCB"))
		_brick(Vector3(s * 10.6, 3.72, stop), Vector3(s * 11.4, 4.0, BACK), CORAL, 0.05)
	# Quiet lilac panels behind the plates.
	for x in 9:
		for y in 2:
			_kit.box(Vector3((x - 4) * 2.42, 1.35 + y * 2.3, stop - 0.02), Vector3(2.36, 2.24, 0.05), LILAC if (x + y) % 2 else LILAC_B, Basis.IDENTITY, 0.02)
	_brick(Vector3(-11, 0, stop - 0.5), Vector3(11, 4.8, stop - 0.02), SEAM, 0.0)
	_brick(Vector3(-11.3, 4.72, stop - 0.6), Vector3(11.3, 5.05, stop + 0.1), CORAL, 0.05)
	_brick(Vector3(-11, 0, BACK), Vector3(11, 3.8, BACK + 0.5), WHITE_B, 0.0)
	_brick(Vector3(-1.9, 0, BACK - 0.04), Vector3(1.9, 3.2, BACK + 0.1), CORAL, 0.0)
	_brick(Vector3(-1.6, 0, BACK - 0.06), Vector3(1.6, 2.95, BACK + 0.1), SEAM, 0.0)
	_words("STEEL CLEAR", Vector3(-6.2, 2.1, BACK - 0.03), 180.0, 130, SEAM)
	_words("DECK 08", Vector3(6.2, 2.1, BACK - 0.03), 180.0, 130, SEAM)
	_kit.batch = "glow"
	for s: float in [-1.0, 1.0]:
		_brick(Vector3(s * 10.58, 3.80, stop), Vector3(s * 10.62, 3.88, BACK), MINT, 0.0)
	_brick(Vector3(-11, 4.84, stop + 0.09), Vector3(11, 4.92, stop + 0.12), MINT, 0.0)
	_kit.batch = "main"
	# Open ribs, so the sky stays in view.
	for z: float in [stop + 0.3, -5.6, BACK - 0.3]:
		for m in 14:
			var a := PI * m / 14.0
			var b := PI * (m + 1) / 14.0
			_kit.tube(Vector3(cos(a) * 11.3, 3.9 + sin(a) * 7.0, z), Vector3(cos(b) * 11.3, 3.9 + sin(b) * 7.0, z), 0.22, WHITE_B if m % 2 else WHITE_C, 7)


func _station() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	# Hull under the deck, arms and solar wings to both sides.
	_brick(Vector3(-13, -4, -21), Vector3(13, -0.7, 10), WHITE_C, 0.4)
	for s: float in [-1.0, 1.0]:
		_kit.lattice(Vector3(s * 12, 1.5, -6), Vector3(s * 62, 5, -14), 1.6, 1.6, 0.14, WHITE_B)
		for w in 3:
			var at := Vector3(s * (24 + w * 15), 2.6 + w * 1.0, -8.0 - w * 2.4)
			for f: float in [-1.0, 1.0]:
				_kit.frame = Transform3D(Basis(Vector3.RIGHT, 0.5), at)
				for i in 4:
					for k in 6:
						_kit.box(Vector3((i - 1.5) * 2.6, 0, f * (3.0 + k * 2.6)), Vector3(2.45, 0.12, 2.45), PANEL if (i + k) % 2 else PANEL_B, Basis.IDENTITY, 0.0)
				_kit.tube(Vector3(0, 0, 0), Vector3(0, 0, f * 18), 0.18, WHITE_B, 6)
				_kit.frame = Transform3D.IDENTITY
	# A docked ship noses in from the right.
	_kit.frame = Transform3D(Basis(Vector3.UP, 0.35), Vector3(24, 7.5, -36))
	_kit.tube(Vector3(-9, 0, 0), Vector3(6, 0, 0), 2.4, WHITE_B, 14)
	_kit.tube(Vector3(-14, 0, 0), Vector3(-9, 0, 0), 0.5, CORAL, 14, 2.4)
	_kit.tube(Vector3(-4, 0, 0), Vector3(-2.6, 0, 0), 2.46, CORAL, 14)
	_kit.tube(Vector3(6, 0, 0), Vector3(8.4, 0, 0), 1.6, SEAM, 12, 2.2)
	for a: float in [0.5, 2.6, 4.7]:
		_kit.frame = Transform3D(Basis(Vector3.UP, 0.35) * Basis(Vector3.RIGHT, a), Vector3(24, 7.5, -36))
		_kit._tri(Vector3(0, 2.2, 0), Vector3(7, 2.2, 0), Vector3(8.5, 6.4, 0), Vector3.BACK, CORAL)
		_kit._tri(Vector3(0, 2.2, 0), Vector3(7, 2.2, 0), Vector3(8.5, 6.4, 0), Vector3.FORWARD, CORAL)
	_kit.frame = Transform3D.IDENTITY
	_kit.ground_shade = true
	# The wheel turning behind the end wall.
	_spinner = Node3D.new()
	_spinner.position = Vector3(-30, 9, -52)
	_spinner.rotation = Vector3(0.0, 0.45, 0.0)
	var kit := Kit.new()
	kit.batch = "far"
	kit.ground_shade = false
	for k in 28:
		var a := TAU * k / 28.0
		var b := TAU * (k + 1) / 28.0
		kit.tube(Vector3(cos(a), sin(a), 0) * 13, Vector3(cos(b), sin(b), 0) * 13, 1.3, CORAL if k % 7 == 0 else WHITE_B, 8)
	for k in 4:
		var a := TAU * k / 4.0
		kit.tube(Vector3.ZERO, Vector3(cos(a), sin(a), 0) * 12.4, 0.5, WHITE_C, 7)
	kit.tube(Vector3(0, 0, -4), Vector3(0, 0, 4), 2.3, WHITE_B, 14)
	kit.tube(Vector3(0, 0, 4), Vector3(0, 0, 4.6), 1.4, CORAL, 14)
	kit.commit(_spinner, Kit.painted(), ["far"])
	add_child(_spinner)


func _process(delta: float) -> void:
	_spinner.rotate_object_local(Vector3.BACK, delta * 0.08)
