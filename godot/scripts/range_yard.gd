extends "res://scripts/range_farm.gd"
## The walkable Gun Range: five covered firing bays in front of open lanes with earth berms.
## Posts, dividers, benches and berms are drawn and made solid together here.

const LONG_END := -205.0
## Middle of each bay, the face of its end wall, and its colour.
const BAYS: Array = [
	[-36.0, -14.75, "4FC98A"], [-18.0, -14.75, "FF9A4D"], [0.0, -29.75, "F0A021"],
	[18.0, -14.75, "3FB4F0"], [36.0, LONG_END, "B58CF2"],
]
## Where each telemetry board hangs, from the middle of its firing line. Right of centre, so
## the text in the top left of the screen never covers it.
const BOARD := Vector3(1.05, 3.20, -2.0)
## The paddle that clears it, hanging off its right-hand side.
const BOARD_RESET := Vector3(3.10, 3.12, -1.98)
const BOARD_SCALE := 0.78
const BOARD_TILT := 0.20
## The front face of the entrance sign, from the same place.
const SIGN := Vector3(0, 4.50, 3.48)

const GRASS := Color("5F9440")
const GRASS_B := Color("568A3A")
const TURF := Color("4C7E33")
const SOIL := Color("B5763F")
const SOIL_B := Color("A96C39")
const SOIL_C := Color("9C6233")
const DECK := Color("C08A55")
const DECK_B := Color("B47F4C")
const TIMBER := Color("B87440")
const TIMBER_B := Color("9E6034")
const STEEL := Color("37536B")
const SAND := Color("DDBB78")
const SAND_B := Color("CFAB67")
const OLIVE := Color("5F7A3C")
const NAVY := Color("172636")
const WHITE := Color("FFF8E8")
const YARDS: Array[int] = [15, 35, 75, 120, 200]
## A lane that stops between two of those gets a board on its own backstop.
const BACKSTOP_YARD := {-29.75: 30}
const RUBBER := Color("33424F")
const TYRE := Color("28323B")
const LAMP := Color("FFF6DC")
const TRUSSES := [-4.35, 0.0, 4.35]
const BENCHES := [-6.65, -2.95, 2.95, 6.65]
const EAVE := 4.42
const RIDGE := 5.75


func _build() -> void:
	_floor()
	_walls()
	for i in BAYS.size():
		_bay(BAYS[i][0], BAYS[i][1], Color(String(BAYS[i][2])), i)
	_canopy()
	_land(45.0)


# The long lane runs far past the others, so the hills stay clear of it.
func _from_lane(x: float, z: float) -> float:
	return maxf(0.0, maxf(maxf(18.0 - x, x - 54.0), LONG_END - 15.0 - z))


# A lighter shade under the roof, so benches and hands stay readable there.
func _sun(way: Vector3, tint: Color, energy: float, reach: float) -> DirectionalLight3D:
	var sun := super(way, tint, energy, reach)
	sun.shadow_opacity = 0.72
	return sun


func _yards(end: float) -> Array[int]:
	var out: Array[int] = []
	for yard in YARDS:
		if -yard >= end - 0.5:
			out.append(yard)
	if BACKSTOP_YARD.has(end):
		out.append(BACKSTOP_YARD[end])
	return out


func _floor() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	_flat(-45, 0.5, 45, 12, -0.004, TIMBER_B)
	for k in 90:
		_flat(-45 + k, 0.5, -44.04 + k, 12, 0.0, DECK if k % 2 else DECK_B)
	_flat(-44.7, 8.45, 44.7, 8.55, 0.012, WHITE)
	for spec: Array in BAYS:
		var x: float = spec[0]
		var end: float = spec[1]
		var tint := Color(String(spec[2]))
		var far := -58.0 if end > -58.0 else end
		for k in ceili((-far - 2.4) / 5.0):
			var near := -2.4 - k * 5.0
			_flat(x - 9.0, maxf(far, near - 5.0), x + 9.0, near, 0.0, GRASS if k % 2 else GRASS_B)
		# A packed-earth apron under the roof, where everyone stands.
		_flat(x - 9.0, -2.4, x + 9.0, 0.5, 0.0, SOIL)
		_flat(x - 8.7, -0.52, x + 8.7, -0.36, 0.014, WHITE)
		_flat(x - 8.7, 0.44, x + 8.7, 0.62, 0.014, tint)
		for s: float in [0.0, -4.8, 4.8]:
			# A rubber mat at each shooting position, with a pale edge.
			var wide := 1.45 if s == 0.0 else 0.35
			_flat(x + s - wide - 0.05, -0.31, x + s + wide + 0.05, 0.40, 0.016, WHITE)
			_flat(x + s - wide, -0.26, x + s + wide, 0.35, 0.020, RUBBER)
		_words("FIRING LINE", Vector3(x, 0.02, -0.72), 0.0, 60, WHITE, true)
		for yard in _yards(end):
			if -yard > end + 2.0:
				_flat(x - 8.7, -yard - 0.07, x + 8.7, -yard + 0.07, 0.012, WHITE)
	_kit.ground_shade = true


func _walls() -> void:
	_kit.batch = "main"
	_boards(Vector3(-44.8, 0, 12), Vector3(-44.8, 0, -58), 2.7, Vector3.RIGHT)
	_boards(Vector3(44.8, 0, 12), Vector3(44.8, 0, LONG_END), 2.7, Vector3.LEFT)
	_boards(Vector3(27.2, 0, -58), Vector3(27.2, 0, LONG_END), 2.7, Vector3.RIGHT)
	_boards(Vector3(-45, 0, 11.775), Vector3(45, 0, 11.775), 2.7, Vector3.FORWARD)
	_brick(Vector3(-45, 2.6, 11.7), Vector3(45, 2.8, 12.3), TRIMW, 0.03)
	_brick(Vector3(-45.3, 2.6, -58), Vector3(-44.7, 2.8, 12), TRIMW, 0.03)
	_brick(Vector3(44.7, 2.6, LONG_END), Vector3(45.3, 2.8, 12), TRIMW, 0.03)
	_brick(Vector3(26.7, 2.6, LONG_END), Vector3(27.3, 2.8, -58), TRIMW, 0.03)
	for i in range(1, BAYS.size()):
		var wx: float = BAYS[i][0] - 9.0
		_boards(Vector3(wx - 0.2, 0, -58), Vector3(wx - 0.2, 0, 0), 2.9, Vector3.LEFT)
		_boards(Vector3(wx + 0.2, 0, -58), Vector3(wx + 0.2, 0, 0), 2.9, Vector3.RIGHT)
		_brick(Vector3(wx - 0.27, 2.82, -58), Vector3(wx + 0.27, 3.0, 0.3), TRIMW, 0.03)
		_brick(Vector3(wx - 0.27, 0, -0.18), Vector3(wx + 0.27, 2.9, 0.34), TRIMW, 0.03)
	_bales(-45, 27, -57.72, 5.0)
	for k in 22:
		_pumpkin(Vector3(-42 + k * 4.0, 2.78, 12.0), 0.26 + 0.07 * (k % 3))


func _pumpkin(at: Vector3, r: float) -> void:
	_ball(at + Vector3.UP * r * 0.7, r, PUMPKIN, 0.75, 12)
	_kit.tube(at + Vector3.UP * r * 1.35, at + Vector3(0.05, r * 1.8, 0), r * 0.14, GREENISH, 5)


func _bay(x: float, end: float, tint: Color, number: int) -> void:
	_kit.batch = "main"
	_bales(x - 9.0, x + 9.0, end, 4.4)
	_berm(x, end, 2.5 if end > -50.0 else 3.2, tint)
	for yard in _yards(end):
		_yard_marker(x, end, yard, tint)
	# The entrance sign faces the concourse from the back eave, clear of the view downrange.
	_brick(Vector3(x - 4.5, SIGN.y - 0.70, SIGN.z - 0.16), Vector3(x + 4.5, SIGN.y + 0.70, SIGN.z), NAVY, 0.02)
	_brick(Vector3(x - 4.5, SIGN.y - 0.80, SIGN.z - 0.18), Vector3(x + 4.5, SIGN.y - 0.68, SIGN.z + 0.06), tint, 0.0)
	for s: float in [-1.0, 1.0]:
		_divider(x + s * 4.35, tint)
	for k in BENCHES.size():
		_bench(x + BENCHES[k], tint, k + number)


## Packed earth in front of the end wall: a steep face you can put a round into, turf on top.
func _berm(x: float, end: float, tall: float, tint: Color) -> void:
	var deep := tall * 0.95
	var shelf := 0.7
	var side := Vector3(8.8, 0, 0)
	_wedge(Vector3(x, 0, end + deep + shelf), Vector3(x, tall, end + shelf), side)
	_block(Vector3(x - 8.8, 0, end), Vector3(x + 8.8, tall, end + shelf))
	_kit.ground_shade = false
	var n := 8
	var steps := 3
	for k in n:
		var x0 := lerpf(x - 8.8, x + 8.8, float(k) / n)
		var x1 := lerpf(x - 8.8, x + 8.8, float(k + 1) / n)
		for r in steps:
			var a := float(r) / steps
			var b := float(r + 1) / steps
			var za := end + shelf + deep * (1.0 - a)
			var zb := end + shelf + deep * (1.0 - b)
			_kit.quad(Vector3(x0, tall * a, za), Vector3(x1, tall * a, za), Vector3(x1, tall * b, zb), Vector3(x0, tall * b, zb), Vector3(0, 1, 1), [SOIL_C, SOIL_B, SOIL][r])
		_brick(Vector3(x0, tall - 0.02, end), Vector3(x1, tall + 0.10 + 0.07 * ((k * 5) % 3), end + shelf + 0.10), TURF if k % 2 else GRASS_B, 0.05)
	_kit.ground_shade = true
	# Railway sleepers hold the foot of the slope, pinned with steel, and tyres fill the corners.
	var toe := end + deep + shelf
	for k in 6:
		var a := x - 8.8 + k * 17.6 / 6.0
		var b := a + 17.6 / 6.0
		for r in 2:
			_brick(Vector3(a + 0.03, r * 0.19, toe - 0.12 - r * 0.05), Vector3(b - 0.03, r * 0.19 + 0.18, toe + 0.16 - r * 0.05), TIMBER if (k + r) % 2 else TIMBER_B, 0.03)
		_brick(Vector3(a + 0.42, 0, toe + 0.15), Vector3(a + 0.52, 0.46, toe + 0.21), STEEL, 0.0)
		_brick(Vector3(b - 0.52, 0, toe + 0.15), Vector3(b - 0.42, 0.46, toe + 0.21), STEEL, 0.0)
	_block(Vector3(x - 8.8, 0, toe - 0.15), Vector3(x + 8.8, 0.38, toe + 0.15))
	for s: float in [-1.0, 1.0]:
		var foot := Vector3(x + s * 8.22, 0, toe + 0.62)
		for r in 4:
			_kit.tube(foot + Vector3(0.03 * (r % 2), r * 0.21 + 0.01, 0), foot + Vector3(0.03 * (r % 2), r * 0.21 + 0.20, 0), 0.40, TYRE.lightened(0.05 * (r % 2)), 16)
		_kit.tube(foot + Vector3.UP * 0.84, foot + Vector3.UP * 0.86, 0.22, SOIL_C, 14)
		_kit.tube(foot + Vector3.UP * 0.86, foot + Vector3.UP * 0.87, 0.10, tint, 12)
		_pillar(foot, 0.40, 0.86)


## Distance boards on the left of the lane. They grow with range so each reads from the line.
func _yard_marker(x: float, end: float, yard: int, tint: Color) -> void:
	var size := 0.78 + yard * 0.0130
	var at := Vector3(x - 8.5 + size * 0.95, 0, -float(yard))
	var foot := 0.0
	if -yard < end + 4.0:
		# The end of the lane: the board stands on the berm.
		at.z = end + 0.45
		foot = 2.5 if end > -50.0 else 3.2
	var low := foot + (1.05 + yard * 0.018 if foot == 0.0 else 0.35)
	var wide := size * 0.92
	var leg := 0.05 + size * 0.03
	for s: float in [-0.6, 0.6]:
		_brick(at + Vector3(s * wide - leg, foot, -0.10 - leg * 2.0), at + Vector3(s * wide + leg, low + size, -0.08), STEEL, 0.02)
		if foot == 0.0:
			_kit.tube(at + Vector3(s * wide, 0, -0.08 - leg), at + Vector3(s * wide, 0.16 + size * 0.05, -0.08 - leg), leg * 4.2, TURF, 12, leg * 1.8)
	# A thick board in the bay's colour with the dark face let into it.
	var rim := size * 0.075
	_brick(at + Vector3(-wide, low, -0.08), at + Vector3(wide, low + size, 0.05), tint, 0.03)
	_brick(at + Vector3(-wide + rim, low + size * 0.16, 0.0), at + Vector3(wide - rim, low + size - rim, 0.075), NAVY, 0.0)
	var words := _words("%dm" % yard, at + Vector3(0, low + size * 0.54, 0.09), 0.0, 128, WHITE)
	words.pixel_size = size * 0.0050
	if foot > 0.0:
		return
	# Banded posts on both edges carry the same line across the lane.
	for s: float in [-1.0, 1.0]:
		var post := Vector3(x + s * 8.45, 0, at.z)
		var tall := 0.85 + yard * 0.012
		var r := 0.10 + yard * 0.0011
		_kit.tube(post, post + Vector3.UP * tall, r, WHITE, 12)
		for band: float in [0.52, 0.80]:
			_kit.tube(post + Vector3.UP * tall * band, post + Vector3.UP * tall * (band + 0.13), r * 1.12, tint, 12)
		_kit.tube(post + Vector3.UP * tall, post + Vector3.UP * (tall + r * 0.7), r, NAVY, 12, r * 0.45)


func _divider(x: float, tint: Color) -> void:
	# Tall by the shooter's shoulder, sloping down towards the lane. Points are (forward, up).
	var side := PackedVector2Array([Vector2(1.60, 0.16), Vector2(1.60, 2.02), Vector2(0.62, 2.02), Vector2(-1.30, 1.22), Vector2(-1.30, 0.16)])
	_slab(x, side, 0.055, TIMBER)
	var hull := PackedVector3Array()
	for p in side:
		hull.append(Vector3(x - 0.055, p.y, p.x))
		hull.append(Vector3(x + 0.055, p.y, p.x))
	_hull(hull)
	# A raised panel in the bay's colour on both faces, then steel kick plates and uprights.
	_slab(x, PackedVector2Array([Vector2(1.36, 0.92), Vector2(1.36, 1.80), Vector2(0.64, 1.80), Vector2(-1.08, 1.08), Vector2(-1.08, 0.92)]), 0.072, tint)
	_brick(Vector3(x - 0.07, 0.10, -1.28), Vector3(x + 0.07, 0.46, 1.58), STEEL, 0.0)
	for y: float in [0.66, 0.80]:
		_brick(Vector3(x - 0.062, y, -1.26), Vector3(x + 0.062, y + 0.03, 1.56), TIMBER_B, 0.0)
	_bar(Vector3(x, 2.05, 1.68), Vector3(x, 2.05, 0.58), 0.09, STEEL)
	_bar(Vector3(x, 2.05, 0.62), Vector3(x, 1.235, -1.33), 0.09, STEEL)
	_brick(Vector3(x - 0.08, 0, -1.37), Vector3(x + 0.08, 1.26, -1.25), STEEL, 0.02)
	_brick(Vector3(x - 0.08, 0, 1.55), Vector3(x + 0.08, 2.09, 1.67), STEEL, 0.02)


## An upright panel cut to an outline of (forward, up) points, drawn on both faces.
func _slab(x: float, outline: PackedVector2Array, half: float, color: Color) -> void:
	var held := _kit.frame
	_kit.frame = held * Transform3D(Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP), Vector3(x, 0, 0))
	_kit.plate(outline, -half, half, color)
	var turned := PackedVector2Array()
	for p in outline:
		turned.append(Vector2(p.y, p.x))
	_kit.frame = held * Transform3D(Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK), Vector3(x, 0, 0))
	_kit.plate(turned, -half, half, color, false)
	_kit.frame = held


func _bench(x: float, tint: Color, kind: int) -> void:
	var z := -0.15
	_block(Vector3(x - 0.95, 0, z - 0.36), Vector3(x + 0.95, 0.92, z + 0.36))
	_brick(Vector3(x - 1.0, 0.84, z - 0.42), Vector3(x + 1.0, 0.94, z + 0.42), TIMBER, 0.03)
	_brick(Vector3(x - 1.0, 0.76, z + 0.36), Vector3(x + 1.0, 0.84, z + 0.40), tint, 0.0)
	for s: float in [-0.84, 0.84]:
		_brick(Vector3(x + s - 0.06, 0, z - 0.36), Vector3(x + s + 0.06, 0.84, z - 0.24), STEEL, 0.0)
		_brick(Vector3(x + s - 0.06, 0, z + 0.24), Vector3(x + s + 0.06, 0.84, z + 0.36), STEEL, 0.0)
	_brick(Vector3(x - 0.84, 0.24, z - 0.30), Vector3(x + 0.84, 0.30, z + 0.30), TIMBER_B, 0.0)
	# A rest of three bags to shoot over, and an ammo can beside it.
	var flip := -1.0 if kind % 2 else 1.0
	var rest := x - 0.24 * flip
	_bag(Vector3(rest - 0.27, 1.03, z - 0.16), Vector3(0.27, 0.10, 0.17), 0.06, SAND)
	_bag(Vector3(rest + 0.27, 1.03, z - 0.16), Vector3(0.27, 0.10, 0.17), -0.08, SAND_B)
	_bag(Vector3(rest, 1.19, z - 0.17), Vector3(0.28, 0.09, 0.16), 0.03, SAND)
	_block(Vector3(rest - 0.5, 0.92, z - 0.30), Vector3(rest + 0.5, 1.24, z - 0.02))
	_ammo_can(Vector3(x + 0.66 * flip, 0.94, z + 0.02), 0.25 * flip)
	if kind % 3 == 0:
		_ammo_can(Vector3(x + 0.35 * flip, 0.30, z), 1.4)


func _ammo_can(at: Vector3, turn: float) -> void:
	_kit.frame = Transform3D(Basis(Vector3.UP, turn), at)
	_brick(Vector3(-0.09, 0, -0.16), Vector3(0.09, 0.21, 0.16), OLIVE, 0.02)
	_brick(Vector3(-0.10, 0.20, -0.17), Vector3(0.10, 0.245, 0.17), OLIVE.lightened(0.12), 0.0)
	_brick(Vector3(-0.094, 0.07, -0.10), Vector3(0.094, 0.13, 0.10), Color("FFC93C"), 0.0)
	_brick(Vector3(-0.015, 0.245, -0.07), Vector3(0.015, 0.275, 0.07), STEEL, 0.0)
	_kit.frame = Transform3D.IDENTITY


## A plump, soft-cornered sandbag with smooth shading.
func _bag(at: Vector3, half: Vector3, turn: float, color: Color) -> void:
	var around := 14
	var rows := 6
	var bend := func(v: float) -> float: return signf(v) * pow(absf(v), 0.55)
	var spin := Basis(Vector3.UP, turn)
	var spots := PackedVector3Array()
	var ways := PackedVector3Array()
	for r in rows + 1:
		var up := -PI * 0.5 + PI * r / rows
		for k in around + 1:
			var a := TAU * k / around
			var flat := Vector3(bend.call(cos(a)), 0, bend.call(sin(a))) * pow(maxf(cos(up), 0.0), 0.55)
			var p := Vector3(flat.x * half.x, bend.call(sin(up)) * half.y, flat.z * half.z)
			spots.append(at + spin * p)
			ways.append(spin * (p / (half * half)).normalized())
	for r in rows:
		for k in around:
			var i := r * (around + 1) + k
			for j: int in [i, i + 1, i + around + 2, i, i + around + 2, i + around + 1]:
				_kit._point(spots[j], ways[j], color)


# --- The roof -------------------------------------------------------------------------------------

func _canopy() -> void:
	_kit.batch = "main"
	var front := -2.35
	var back := 3.05
	var middle := (front + back) * 0.5
	for spec: Array in BAYS:
		var x: float = spec[0]
		var tint := Color(String(spec[2]))
		for t: float in TRUSSES:
			_truss(x + t, front + 0.12, back - 0.12)
		for s: float in [-4.35, 4.35]:
			_post(x + s, 0.0)
			_post(x + s, 2.35)
		# Steel sheet on timber purlins, edged in the bay's colour.
		for way: float in [-1.0, 1.0]:
			var edge := middle + way * (back - middle + 0.18)
			var out := Vector3(0, 1.0, way * 0.55)
			for k in 9:
				var x0 := x - 9.0 + k * 2.0
				_kit.quad(Vector3(x0, RIDGE + 0.12, middle), Vector3(x0 + 2.0, RIDGE + 0.12, middle), Vector3(x0 + 2.0, EAVE + 0.10, edge), Vector3(x0, EAVE + 0.10, edge), out, STEEL if k % 2 else STEEL.lightened(0.07))
			_kit.quad(Vector3(x - 9, RIDGE + 0.05, middle), Vector3(x + 9, RIDGE + 0.05, middle), Vector3(x + 9, EAVE + 0.03, edge), Vector3(x - 9, EAVE + 0.03, edge), -out, DECK)
			_brick(Vector3(x - 8.96, EAVE - 0.12, edge - 0.05), Vector3(x + 8.96, EAVE + 0.16, edge + 0.05), tint, 0.0)
			for f: float in [0.3, 0.68]:
				var y := lerpf(RIDGE, EAVE, f)
				_kit.box(Vector3(x, y - 0.02, lerpf(middle, edge, f)), Vector3(18.0, 0.12, 0.10), TIMBER_B, Basis.IDENTITY, 0.0)
		_brick(Vector3(x - 9.0, RIDGE + 0.06, middle - 0.14), Vector3(x + 9.0, RIDGE + 0.20, middle + 0.14), tint, 0.0)
		# The telemetry board hangs from the front rafter line.
		_brick(Vector3(x - 4.35, EAVE - 0.42, -2.08), Vector3(x + 4.35, EAVE - 0.24, -1.92), TIMBER, 0.0)
		for s: float in [BOARD.x - 1.4, BOARD.x + 1.4]:
			_kit.tube(Vector3(x + s, BOARD.y + 0.55, -1.92), Vector3(x + s, EAVE - 0.4, -1.98), 0.03, STEEL, 6)
		_kit.tube(Vector3(x + BOARD_RESET.x, BOARD_RESET.y + 0.2, -2.0), Vector3(x + BOARD_RESET.x, EAVE - 0.4, -2.0), 0.03, STEEL, 6)
		# Strip lights in steel housings under the ties, one row over the bench and one behind it.
		for z: float in [-1.15, 1.35]:
			for s: float in [-6.6, -2.2, 2.2, 6.6]:
				_brick(Vector3(x + s - 1.30, EAVE - 0.25, z - 0.13), Vector3(x + s + 1.30, EAVE - 0.13, z + 0.13), STEEL, 0.0)
				_kit.batch = "glow"
				_brick(Vector3(x + s - 1.22, EAVE - 0.285, z - 0.08), Vector3(x + s + 1.22, EAVE - 0.25, z + 0.08), LAMP, 0.0)
				_kit.batch = "main"
	for k in BAYS.size() + 1:
		var x := -45.0 + k * 18.0
		x = clampf(x, -44.6, 44.6)
		_truss(x, front + 0.12, back - 0.12)
		_post(x, 2.35)
		if k == 0 or k == BAYS.size():
			_post(x, 0.0)
	for z: float in [0.0, 2.35]:
		_brick(Vector3(-44.7, EAVE - 0.24, z - 0.09), Vector3(44.7, EAVE - 0.02, z + 0.09), TIMBER, 0.0)


func _post(x: float, z: float) -> void:
	_mass(Vector3(x - 0.11, 0, z - 0.11), Vector3(x + 0.11, EAVE - 0.24, z + 0.11), TIMBER, 0.02)
	_brick(Vector3(x - 0.16, 0, z - 0.16), Vector3(x + 0.16, 0.34, z + 0.16), STEEL, 0.02)
	_brick(Vector3(x - 0.14, EAVE - 0.50, z - 0.14), Vector3(x + 0.14, EAVE - 0.24, z + 0.14), STEEL, 0.0)


func _bar(a: Vector3, b: Vector3, wide: float, color: Color) -> void:
	var along := (b - a).normalized()
	_kit.box((a + b) * 0.5, Vector3(0.11, wide, a.distance_to(b)), color, Basis(Vector3.RIGHT, along.cross(Vector3.RIGHT), -along), 0.0)


## King-post truss: timber rafters, tie and struts, joined with steel plates.
func _truss(x: float, front: float, back: float) -> void:
	var middle := (front + back) * 0.5
	var top := Vector3(x, RIDGE - 0.10, middle)
	var tie := Vector3(x, EAVE - 0.02, middle)
	_bar(Vector3(x, tie.y, front), Vector3(x, tie.y, back), 0.18, TIMBER)
	_bar(tie, top, 0.14, TIMBER_B)
	for z: float in [front, back]:
		var eave := Vector3(x, EAVE - 0.02, z)
		_bar(eave, top, 0.17, TIMBER)
		_bar(tie, eave.lerp(top, 0.5), 0.12, TIMBER_B)
		_kit.box(eave.lerp(top, 0.06), Vector3(0.15, 0.24, 0.34), STEEL, Basis.IDENTITY, 0.0)
	_kit.box(tie, Vector3(0.15, 0.26, 0.42), STEEL, Basis.IDENTITY, 0.0)
	_kit.box(top, Vector3(0.15, 0.26, 0.36), STEEL, Basis.IDENTITY, 0.0)
