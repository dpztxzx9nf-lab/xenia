extends "res://scripts/range_site.gd"
## Shoot & Sprint and Checkpoint Sprint: the straight of an indoor track, under timber arches and a full house.

const TRACK := Color("9E4A39")
const TRACK_B := Color("954435")
const BIRCH := Color("CDB48B")
const BIRCH_B := Color("BFA57C")
const BEAM := Color("B07F4C")
const NAVY := Color("2B4468")
const SKYISH := Color("8FC3DC")
const LEMON := Color("EFC94C")
const CHALK := Color("ECE8DC")
const GREEN := Color("3E8A67")


func _light() -> void:
	_air(Color("CFE2EA"), Color("E6EEF4"), 0.60, Color("D5E2E6"), 0.003)
	_sun(Vector3(-0.35, 1.0, 0.25), Color("FFF6E6"), 0.70, 55.0)


func _build() -> void:
	_track()
	_stands()
	_roof()
	_lines(CHALK)


func _track() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	for k in 18:
		_flat(-11, stop - 0.3 + k * 2, 11, minf(stop + 1.7 + k * 2, 7), 0.0, TRACK if k % 2 else TRACK_B)
	for s: float in [-1.0, 1.0]:
		_flat(s * 9.6 if s > 0 else -11.0, stop, 11.0 if s > 0 else -9.6, 7, 0.006, NAVY)
	for lane in 5:
		_words(str(lane + 1), Vector3((lane - 2) * 4.0 + (0.0 if lane != 2 else 0.0), 0.02, 0.6), 0.0, 170, CHALK, true)
	_kit.ground_shade = true


func _stands() -> void:
	_kit.batch = "main"
	for s: float in [-1.0, 1.0]:
		for k in 18:
			var z0 := stop + k * (BACK - stop) / 18.0
			var z1 := z0 + (BACK - stop) / 18.0
			_kit.quad(Vector3(s * SIDE, 0, z0), Vector3(s * SIDE, 0, z1), Vector3(s * SIDE, 3.8, z1), Vector3(s * SIDE, 3.8, z0), Vector3(-s, 0, 0), BIRCH if k % 2 else BIRCH_B)
			if k % 3 == 1:
				_kit.quad(Vector3(s * (SIDE - 0.008), 0.9, z0 - 1.0), Vector3(s * (SIDE - 0.008), 0.9, z1), Vector3(s * (SIDE - 0.008), 2.9, z1 + 1.0), Vector3(s * (SIDE - 0.008), 2.9, z0), Vector3(-s, 0, 0), [NAVY, GREEN, LEMON][(k / 3) % 3])
		_brick(Vector3(s * 10.68, 0, stop), Vector3(s * 11.2, 0.3, BACK), NAVY, 0.0)
		_brick(Vector3(s * 10.6, 3.7, stop), Vector3(s * 11.3, 3.95, BACK), NAVY, 0.04)
	_brick(Vector3(-11, 0, BACK), Vector3(11, 3.8, BACK + 0.5), BIRCH, 0.0)
	_brick(Vector3(-11, 3.7, BACK - 0.1), Vector3(11, 3.95, BACK + 0.6), NAVY, 0.04)
	_brick(Vector3(-11, 0, stop - 0.5), Vector3(11, 4.8, stop), BIRCH_B, 0.0)
	_brick(Vector3(-11, 0, stop - 0.4), Vector3(11, 0.44, stop + 0.05), NAVY, 0.0)
	for band: Array in [[3.7, 4.2, NAVY], [4.25, 4.45, LEMON]]:
		_kit.quad(Vector3(-11, band[0], stop + 0.01), Vector3(11, band[0], stop + 0.01), Vector3(11, band[1], stop + 0.01), Vector3(-11, band[1], stop + 0.01), Vector3.BACK, band[2])
	# The board above the finish.
	_brick(Vector3(-8.5, 8.0, stop - 1.6), Vector3(8.5, 11.4, stop - 0.6), NAVY, 0.15)
	_brick(Vector3(-8.0, 8.4, stop - 0.62), Vector3(8.0, 11.0, stop - 0.55), Color("18283F"), 0.0)
	_words("XENIA  SPRINT", Vector3(0, 9.7, stop - 0.5), 0.0, 260, LEMON)
	for s: float in [-1.0, 1.0]:
		_kit.tube(Vector3(s * 7, 11.4, stop - 1.1), Vector3(s * 7, 14, stop - 1.1), 0.12, NAVY, 6)
	# Tiers with a crowd in team colours.
	var coats: Array[Color] = [NAVY, LEMON, GREEN, CHALK, SKYISH, Color("C9503F")]
	for s: float in [-1.0, 1.0]:
		for row in 6:
			var x := 11.4 + row * 1.25
			_brick(Vector3(s * x, 0, stop - 2), Vector3(s * (x + 1.25), 3.0 + row * 0.95, 8), CHALK.darkened(0.12 + 0.05 * (row % 2)), 0.0)
			for k in 30:
				if (k * 11 + row * 7) % 8 == 0 or k % 10 == 9:
					continue
				var at := Vector3(s * (x + 0.6), 3.0 + row * 0.95, stop - 1.2 + k * 1.22)
				_kit.tube(at, at + Vector3.UP * 0.72, 0.27, coats[(k * 5 + row * 2) % 6], 6, 0.20)
				_ball(at + Vector3.UP * 0.92, 0.19, [Color("8A5A3E"), Color("C98F6C"), Color("5E3B2A")][(k + row) % 3], 1.1, 6)


func _roof() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	const N := 16
	for z in 9:
		var z0 := stop - 3.0 + z * 4.9
		for m in N:
			var a := PI * m / N
			var b := PI * (m + 1) / N
			var p := Vector3(cos(a) * 20.5, 5.5 + sin(a) * 11.0, z0)
			var q := Vector3(cos(b) * 20.5, 5.5 + sin(b) * 11.0, z0)
			var glass: bool = m in [3, 4, 7, 8, 11, 12]
			_kit.batch = "glow" if glass else "far"
			_kit.quad(p, q, q + Vector3.BACK * 4.9, p + Vector3.BACK * 4.9, Vector3.DOWN * 10 + Vector3(0, 5.5, z0) - p, Color("CBE6F0") if glass else (BIRCH if m % 2 else BIRCH_B))
			_kit.batch = "main"
			var out := Vector3(cos(a), sin(a) * 0.6, 0) * 0.5
			_kit.tube(p - out, q - Vector3(cos(b), sin(b) * 0.6, 0) * 0.5, 0.32, BEAM, 6)
	_kit.batch = "far"
	for s: float in [-1.0, 1.0]:
		_kit.quad(Vector3(s * 20.5, 0, stop - 3), Vector3(s * 20.5, 0, 9), Vector3(s * 20.5, 5.6, 9), Vector3(s * 20.5, 5.6, stop - 3), Vector3(-s, 0, 0), SKYISH)
	for z: float in [stop - 3.0, 9.0]:
		for m in N:
			var a := PI * m / N
			var b := PI * (m + 1) / N
			_kit._tri(Vector3(0, 0, z), Vector3(cos(a) * 20.5, 5.5 + sin(a) * 11.0, z), Vector3(cos(b) * 20.5, 5.5 + sin(b) * 11.0, z), Vector3(0, 0, -signf(z)) if z > 0 else Vector3.BACK, SKYISH if m % 2 else SKYISH.darkened(0.05))
		_kit._tri(Vector3(0, 0, z), Vector3(20.5, 0, z), Vector3(20.5, 5.5, z), Vector3.FORWARD if z > 0 else Vector3.BACK, SKYISH)
		_kit._tri(Vector3(0, 0, z), Vector3(-20.5, 0, z), Vector3(-20.5, 5.5, z), Vector3.FORWARD if z > 0 else Vector3.BACK, SKYISH)
	# Pennants hang between the arches.
	_kit.batch = "main"
	var tints: Array[Color] = [NAVY, LEMON, GREEN, Color("C9503F")]
	for k in 7:
		for s: float in [-1.0, 1.0]:
			var at := Vector3(s * 7.4, 12.6, stop + 1.6 + k * 4.9)
			for f: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
				_kit.quad(at + Vector3(-0.8, 0, 0), at + Vector3(0.8, 0, 0), at + Vector3(0.8, -2.6, 0), at + Vector3(-0.8, -2.6, 0), f, tints[(k + int(s > 0)) % 4])
				_kit._tri(at + Vector3(-0.8, -2.6, 0), at + Vector3(0.8, -2.6, 0), at + Vector3(0, -3.4, 0), f, tints[(k + int(s > 0)) % 4])
	_kit.ground_shade = true
