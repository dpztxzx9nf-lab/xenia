extends "res://scripts/range_site.gd"
## Flick Switch: the ring of a striped circus tent, plates popping up in front of the stage curtain.

const RED := Color("C23B3B")
const RED_B := Color("A93036")
const CREAM := Color("E9D7B4")
const CREAM_B := Color("D9C49E")
const GOLD := Color("E3A83A")
const DUST := Color("A27C58")
const DUST_B := Color("977250")
const BLUE_B := Color("2F6C8F")
const CURTAIN := Color("C99A8A")
const CURTAIN_B := Color("BC8A7C")
const WOOD := Color("6E4630")
const PEAK := Vector3(0, 19.0, -5.5)


func _light() -> void:
	_air(Color("7C3038"), Color("FFE2C4"), 0.62, Color("D9A080"), 0.004)
	_sun(Vector3(0.3, 1.0, 0.45), Color("FFE3B4"), 0.62, 45.0)
	_lamp(Vector3(-7, 5.5, -13), Color("FFC070"), 1.1, 12.0)
	_lamp(Vector3(7, 5.5, -13), Color("FFC070"), 1.1, 12.0)


func _build() -> void:
	_floor()
	_walls()
	_canvas()
	_stage()
	_lines(CREAM)


func _floor() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	for x in 11:
		for z in 13:
			_flat(-11 + x * 2, -18 + z * 2, -9 + x * 2, minf(-16 + z * 2, 7), 0.0, DUST if (x + z) % 2 else DUST_B)
	var mid := Vector3(0, 0.005, -8.6)
	for k in 48:
		var a := Vector3(cos(TAU * k / 48.0), 0, sin(TAU * k / 48.0))
		var b := Vector3(cos(TAU * (k + 1) / 48.0), 0, sin(TAU * (k + 1) / 48.0))
		_kit.quad(mid + a * 6.6, mid + b * 6.6, mid + b * 7.1, mid + a * 7.1, Vector3.UP, RED if (k / 3) % 2 else CREAM)
		_kit.quad(mid + a * 2.7, mid + b * 2.7, mid + b * 2.9, mid + a * 2.9, Vector3.UP, GOLD)
	_star(mid + Vector3.UP * 0.002, 2.5, Vector3.UP, Vector3.FORWARD, BLUE_B)
	_star(mid + Vector3.UP * 0.004, 1.5, Vector3.UP, Vector3.FORWARD, GOLD)
	_kit.ground_shade = true


## Striped boards all round, with a gold rail and bulbs along the top.
func _walls() -> void:
	_kit.batch = "main"
	for s: float in [-1.0, 1.0]:
		for k in 20:
			var z0 := stop + k * (BACK - stop) / 20.0
			var z1 := z0 + (BACK - stop) / 20.0
			_kit.quad(Vector3(s * SIDE, 0, z0), Vector3(s * SIDE, 0, z1), Vector3(s * SIDE, 3.8, z1), Vector3(s * SIDE, 3.8, z0), Vector3(-s, 0, 0), RED if k % 2 else CREAM)
			_star(Vector3(s * (SIDE - 0.012), 2.35, (z0 + z1) * 0.5), 0.34, Vector3(-s, 0, 0), Vector3.UP, GOLD if k % 2 else BLUE_B)
		_brick(Vector3(s * 10.72, 0, stop), Vector3(s * 11.2, 0.42, BACK), WOOD, 0.0)
		_brick(Vector3(s * 10.66, 3.7, stop), Vector3(s * 11.3, 3.95, BACK), GOLD, 0.03)
	for k in 16:
		var x0 := -SIDE + k * SIDE / 8.0
		_kit.quad(Vector3(x0, 0, BACK), Vector3(x0 + SIDE / 8.0, 0, BACK), Vector3(x0 + SIDE / 8.0, 3.8, BACK), Vector3(x0, 3.8, BACK), Vector3.FORWARD, RED if k % 2 else CREAM)
	_brick(Vector3(-11, 3.7, 6.66), Vector3(11, 3.95, 7.3), GOLD, 0.03)
	_kit.batch = "glow"
	for s: float in [-1.0, 1.0]:
		for k in 25:
			_ball(Vector3(s * 10.6, 4.05, stop + 0.6 + k), 0.09, Color("FFE9A8"), 1.0, 6)
	# Benches full of people behind the boards.
	_kit.batch = "main"
	var coats: Array[Color] = [Color("3C6E8C"), Color("D08A3E"), Color("7F4C6E"), Color("5F8A62"), Color("C4C0B0"), Color("944040")]
	for s: float in [-1.0, 1.0]:
		for row in 4:
			_brick(Vector3(s * (11.4 + row * 1.3), 0, stop - 1), Vector3(s * (12.7 + row * 1.3), 3.2 + row * 0.9, 7), WOOD.lightened(0.05 * row), 0.0)
			for k in 20:
				if (k * 7 + row * 5) % 6 == 0:
					continue
				var at := Vector3(s * (12.0 + row * 1.3), 3.2 + row * 0.9, stop + 0.6 + k * 1.22 + 0.4 * (row % 2))
				_kit.tube(at, at + Vector3.UP * 0.72, 0.27, coats[(k * 3 + row) % 6], 7, 0.20)
				_ball(at + Vector3.UP * 0.92, 0.19, [Color("8A5A3E"), Color("C98F6C"), Color("5E3B2A")][(k + row) % 3], 1.1, 7)


## The big top: a many-sided canvas rising to a mast, with a valance where it meets its wall.
func _canvas() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	const N := 36
	for k in N:
		var tone := RED if k % 2 else CREAM
		var a := Vector3(cos(TAU * k / N), 0, sin(TAU * k / N))
		var b := Vector3(cos(TAU * (k + 1) / N), 0, sin(TAU * (k + 1) / N))
		var ring: Array[float] = [24.0, 15.0, 7.0, 1.0]
		var tall: Array[float] = [8.0, 10.4, 13.8, 19.0]
		var c := Vector3(PEAK.x, 0, PEAK.z)
		_kit.quad(c + a * 24, c + b * 24, c + b * 24 + Vector3.UP * 8, c + a * 24 + Vector3.UP * 8, -(a + b), tone.darkened(0.12))
		for i in 3:
			_kit.quad(c + a * ring[i] + Vector3.UP * tall[i], c + b * ring[i] + Vector3.UP * tall[i], c + b * ring[i + 1] + Vector3.UP * tall[i + 1], c + a * ring[i + 1] + Vector3.UP * tall[i + 1], Vector3.DOWN - (a + b) * 0.3, tone.darkened(0.05 * i))
		var low := c + (a + b).normalized() * 23.6 + Vector3.UP * 6.4
		_kit._tri(c + a * 23.7 + Vector3.UP * 8, c + b * 23.7 + Vector3.UP * 8, low, -(a + b), GOLD if k % 2 else BLUE_B)
	_kit.batch = "main"
	for spot: Vector3 in [Vector3(-13.4, 0, -13), Vector3(13.4, 0, -13), Vector3(-13.4, 0, 3), Vector3(13.4, 0, 3)]:
		_kit.tube(spot, spot + Vector3.UP * 11.0, 0.22, GOLD, 10)
		for r in 6:
			_kit.tube(spot + Vector3.UP * (4.4 + r), spot + Vector3.UP * (4.9 + r), 0.24, RED, 10)
	# Trapeze and strings of bulbs above the ring.
	for s: float in [-1.0, 1.0]:
		_kit.tube(Vector3(s * 0.9, 7.2, -9), Vector3(s * 0.9, 14.5, -9), 0.03, WOOD, 4)
	_kit.tube(Vector3(-1.1, 7.2, -9), Vector3(1.1, 7.2, -9), 0.06, GOLD, 6)
	_kit.batch = "glow"
	for k in 12:
		var a := TAU * k / 12.0
		var from := PEAK + Vector3(cos(a), -3.6, sin(a))
		var to := Vector3(PEAK.x + cos(a) * 21.0, 8.4, PEAK.z + sin(a) * 21.0)
		for m in 11:
			var u := (m + 1) / 12.0
			_ball(from.lerp(to, u) + Vector3.DOWN * 2.0 * sin(u * PI), 0.13, Color("FFE6A0") if m % 2 else Color("FFB28A"), 1.0, 6)
	_kit.ground_shade = true


## A pale curtain keeps the plates readable; the show is above and beside it.
func _stage() -> void:
	_kit.batch = "main"
	for k in 43:
		var x0 := -SIDE + k * 0.5
		var tone := CURTAIN if k % 2 else CURTAIN_B
		_kit.quad(Vector3(x0, 0.4, stop + 0.004), Vector3(x0 + 0.5, 0.4, stop + 0.004), Vector3(x0 + 0.5, 4.8, stop + 0.004), Vector3(x0, 4.8, stop + 0.004), Vector3.BACK, tone)
	_brick(Vector3(-11, 0, stop - 0.4), Vector3(11, 0.44, stop + 0.06), GOLD, 0.0)
	_brick(Vector3(-11.6, 4.7, stop - 0.6), Vector3(11.6, 5.7, stop + 0.12), RED_B, 0.06)
	for k in 11:
		var x := -10.0 + k * 2.0
		for m in 8:
			var a := PI * m / 8.0
			var b := PI * (m + 1) / 8.0
			_kit._tri(Vector3(x, 4.75, stop + 0.15), Vector3(x + cos(a), 4.75 - 0.62 * sin(a), stop + 0.15), Vector3(x + cos(b), 4.75 - 0.62 * sin(b), stop + 0.15), Vector3.BACK, GOLD if k % 2 else RED)
	# The sun-face sign over the stage.
	var c := Vector3(0, 8.0, stop - 0.2)
	for k in 16:
		var a := TAU * k / 16.0
		var side := Vector3(-sin(a), cos(a), 0) * 0.55
		var way := Vector3(cos(a), sin(a), 0)
		_kit._tri(c + way * 1.9 - side, c + way * 1.9 + side, c + way * (3.4 if k % 2 else 2.8), Vector3.BACK, GOLD if k % 2 else RED)
	_kit.tube(c + Vector3.FORWARD * 0.3, c + Vector3.BACK * 0.12, 2.05, GOLD, 28)
	_kit.tube(c + Vector3.BACK * 0.12, c + Vector3.BACK * 0.2, 1.75, CREAM, 28)
	for s: float in [-1.0, 1.0]:
		_kit.tube(c + Vector3(s * 0.65, 0.35, 0.2), c + Vector3(s * 0.65, 0.35, 0.26), 0.24, BLUE_B, 12)
		_kit.tube(c + Vector3(s * 1.05, -0.30, 0.2), c + Vector3(s * 1.05, -0.30, 0.25), 0.26, RED, 12)
	for m in 8:
		var a := PI + PI * m / 8.0
		var b := PI + PI * (m + 1) / 8.0
		_kit.quad(c + Vector3(cos(a) * 0.7, sin(a) * 0.62 - 0.35, 0.24), c + Vector3(cos(b) * 0.7, sin(b) * 0.62 - 0.35, 0.24), c + Vector3(cos(b) * 0.86, sin(b) * 0.80 - 0.35, 0.24), c + Vector3(cos(a) * 0.86, sin(a) * 0.80 - 0.35, 0.24), Vector3.BACK, RED)
	_words("FLICK  SWITCH", Vector3(0, 5.2, stop + 0.14), 0.0, 130, CREAM)
	# Balancing balls and drums stand along the ring's edge, outside the walls.
	for s: float in [-1.0, 1.0]:
		_kit.tube(Vector3(s * 8.4, 5.7, stop - 0.2), Vector3(s * 8.4, 6.9, stop - 0.2), 1.0, BLUE_B, 14, 0.75)
		_ball(Vector3(s * 8.4, 7.75, stop - 0.2), 0.85, RED if s > 0 else CREAM, 1.0, 14)
