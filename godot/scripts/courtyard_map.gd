extends "res://scripts/team_site.gd"
## Courtyard: a sandstone palace at noon. An eight-sided cloister runs right round a sunken
## garden with a fountain. Deep arcades and gatehouse walls keep every view short.
## The two ends mirror each other; the west has a chapel, the east a water stair.

const STONE := Color("D2AC7A")
const STONE_LIT := Color("DBBD8E")
const STONE_DARK := Color("B58A58")
const TRIM := Color("EAD6AE")
const CLAY := Color("B8573A")
const CLAY_DARK := Color("96432F")
const TILE := Color("1F8E93")
const TILE_DEEP := Color("155F72")
const TILE_PALE := Color("7CC4BC")
const LEAF := Color("3F7350")
const LEAF_LIT := Color("5B8F55")
const CYPRESS := Color("2C5A47")
const FRUIT := Color("E08A2C")
const LAWN := Color("6E9A52")
const EARTH := Color("7B5237")
const WOOD := Color("6A3F2B")
const PLUM := Color("6C3553")
const NIGHT := Color("3A2A35")
const BRASS := Color("C99437")

const DEEP := -1.7
const PIT := 7.6
const PIT_CUT := 3.0
const STAIR := 9.8
const STAIR_WIDE := 1.6
const RING := 11.5
const RING_CUT := 7.0
const BACK_X := 17.4
const BACK_Z := 18.6
const CEIL := 4.5
const SUN := Vector3(-0.26, 0.93, 0.22)


func _init() -> void:
	map_id = "courtyard"
	var blue := [Vector3(-6.2, 0, 16.6), Vector3(-2.3, 0, 17.0), Vector3(2.3, 0, 17.0), Vector3(6.2, 0, 16.6)]
	spawns = [blue, blue.map(_across)]
	zones = [Vector3(-14.4, 0, 0), Vector3(4.9, DEEP, 0), Vector3(14.4, 0, 0)]
	hills = [Vector3(-4.9, DEEP, 0), Vector3(14.4, 0, 0), Vector3(4.9, DEEP, 0), Vector3(-14.4, 0, 0)]
	sites = [Vector3(-14.4, 0, -0.4), Vector3(4.9, DEEP, -0.4)]
	flags = [Vector3(0, 0, 17.0), Vector3(0, 0, -17.0)]
	var half := {
		"in_w": Vector3(-3.6, 0, 14.6), "in_e": Vector3(3.6, 0, 14.6), "hall_w": Vector3(-8.7, 0, 14.6), "hall_e": Vector3(8.7, 0, 14.6),
		"door_w": Vector3(-3.6, 0, 10.8), "door_e": Vector3(3.6, 0, 10.8),
		"wing_w": Vector3(-14.4, 0, 5.6), "wing_e": Vector3(14.4, 0, 5.6),
		"terr_w": Vector3(-10.1, 0, 5.6), "terr_e": Vector3(10.1, 0, 5.6),
		"top": Vector3(0, 0, 10.5), "step": Vector3(0, DEEP * 0.5, 8.7),
	}
	for key: String in half:
		places["s_" + key] = half[key]
		places["n_" + key] = _across(half[key])
	for side: float in [-1.0, 1.0]:
		var tag := "w_" if side < 0.0 else "e_"
		places[tag + "ring"] = Vector3(side * 14.4, 0, 0)
		places[tag + "top"] = Vector3(side * 10.5, 0, 0)
		places[tag + "step"] = Vector3(side * 8.7, DEEP * 0.5, 0)
		places[tag + "garden"] = Vector3(side * 4.9, DEEP, 0)
		links.append_array([[tag + "ring", tag + "top"], [tag + "top", tag + "step"], [tag + "step", tag + "garden"]])
	for side: String in ["s_", "n_"]:
		for pair: Array in [
			["in_w", "in_e"], ["in_w", "hall_w"], ["in_e", "hall_e"], ["in_w", "door_w"], ["in_e", "door_e"],
			["hall_w", "wing_w"], ["hall_e", "wing_e"], ["door_w", "terr_w"], ["door_e", "terr_e"],
			["wing_w", "terr_w"], ["wing_e", "terr_e"], ["door_w", "top"], ["door_e", "top"], ["top", "step"],
		]:
			links.append([side + pair[0], side + pair[1]])
		links.append_array([
			[side + "wing_w", "w_ring"], [side + "wing_e", "e_ring"], [side + "terr_w", "w_top"], [side + "terr_e", "e_top"],
			[side + "step", "w_garden"], [side + "step", "e_garden"],
		])
	var west := [Vector3(-14.4, 0, 5.6), Vector3(-14.4, 0, -5.6)]
	var east := [Vector3(14.4, 0, 5.6), Vector3(14.4, 0, -5.6)]
	lanes = [west, east, east.map(_across), west.map(_across)]
	holds = [Vector3(0, 0, 10.5), Vector3(0, 0, -10.5)]


static func _across(at: Vector3) -> Vector3:
	return Vector3(at.x, at.y, -at.z)


func _light() -> void:
	_sky("res://shaders/noon_sky.gdshader", {"sun_way": SUN})
	_air(Color("8FC3D6"), Color("C2C3D4"), 0.72, Color("DCC9A8"), 0.0018)
	_sun(SUN, Color("FFEED0"), 0.50, 56.0)


func _build() -> void:
	_floor()
	for s: float in [1.0, -1.0]:
		_gatehouse(s)
		_stair(Vector3(0, 0, s))
		_stair(Vector3(s, 0, 0))
		for e: float in [1.0, -1.0]:
			_corner(e, s)
		_side(s)
	_roof()
	_fountain()
	_chapel()
	_water_stair()
	_tower()
	_city()


# --- Ground --------------------------------------------------------------------------------

func _floor() -> void:
	# Solid ground around the pit, with a slot for each stair.
	_block(Vector3(-24, DEEP - 1, -PIT - 0.5), Vector3(24, DEEP, PIT + 0.5))
	for s: float in [1.0, -1.0]:
		_block(Vector3(-24, DEEP - 1, s * STAIR), Vector3(24, 0, s * 24))
		_block(Vector3(s * STAIR, DEEP - 1, -STAIR), Vector3(s * 24, 0, STAIR))
		for e: float in [1.0, -1.0]:
			_block(Vector3(e * STAIR_WIDE, DEEP - 1, s * PIT), Vector3(e * STAIR, 0, s * STAIR))
			_block(Vector3(e * PIT, DEEP - 1, s * STAIR_WIDE), Vector3(e * STAIR, 0, s * PIT))
			_hull(PackedVector3Array([
				Vector3(e * PIT, 0, s * PIT), Vector3(e * PIT, 0, s * (PIT - PIT_CUT)), Vector3(e * (PIT - PIT_CUT), 0, s * PIT),
				Vector3(e * PIT, DEEP - 1, s * PIT), Vector3(e * PIT, DEEP - 1, s * (PIT - PIT_CUT)), Vector3(e * (PIT - PIT_CUT), DEEP - 1, s * PIT),
			]))
	_kit.batch = "floor"
	_kit.ground_shade = false
	for s: float in [1.0, -1.0]:
		_flat(-22, s * STAIR, 22, s * 22, 0, STONE)
		_flat(s * STAIR, -STAIR, s * 22, STAIR, 0, STONE)
		for e: float in [1.0, -1.0]:
			_flat(e * STAIR_WIDE, s * PIT, e * STAIR, s * STAIR, 0, STONE)
			_flat(e * PIT, s * STAIR_WIDE, e * STAIR, s * PIT, 0, STONE)
			_kit._tri(Vector3(e * PIT, 0, s * PIT), Vector3(e * PIT, 0, s * (PIT - PIT_CUT)), Vector3(e * (PIT - PIT_CUT), 0, s * PIT), Vector3.UP, STONE)
	# Large slabs in two tones under the arcades, laid a hair above the ground.
	for ix in range(-9, 10):
		for iz in range(-10, 11):
			var at := Vector2(ix * 1.9, iz * 1.9)
			var away := maxf(maxf(absf(at.x) - RING, absf(at.y) - RING), (absf(at.x) + absf(at.y) - RING - RING_CUT) * 0.707)
			if away < 1.05 or absf(at.x) > BACK_X or absf(at.y) > BACK_Z or absf(at.x) + absf(at.y) > 28.0:
				continue
			if (ix + iz) % 2 == 0:
				_flat(at.x - 0.93, at.y - 0.93, at.x + 0.93, at.y + 0.93, 0.008, STONE_DARK.lerp(STONE, 0.45))
			else:
				_flat(at.x - 0.30, at.y - 0.30, at.x + 0.30, at.y + 0.30, 0.008, TILE_DEEP.lerp(STONE_DARK, 0.25))
	# The garden: lawns cut by a cross of tiled walks round the fountain.
	_flat(-PIT, -PIT, PIT, PIT, DEEP, STONE_LIT)
	for s: float in [1.0, -1.0]:
		for e: float in [1.0, -1.0]:
			_kit.plate(PackedVector2Array([Vector2(e * 1.9, s * 7.3), Vector2(e * 4.5, s * 7.3), Vector2(e * 7.3, s * 4.5), Vector2(e * 7.3, s * 1.9), Vector2(e * 4.0, s * 1.9), Vector2(e * 1.9, s * 4.0)]), DEEP, DEEP + 0.012, LAWN, false)
			_kit.plate(PackedVector2Array([Vector2(e * 2.3, s * 6.9), Vector2(e * 4.3, s * 6.9), Vector2(e * 6.9, s * 4.3), Vector2(e * 6.9, s * 2.3), Vector2(e * 4.2, s * 2.3), Vector2(e * 2.3, s * 4.2)]), DEEP, DEEP + 0.022, LAWN.lightened(0.08), false)
		for i in 7:
			var a := 2.9 + i * 0.68
			_kit.box(Vector3(0, DEEP + 0.012, s * a), Vector3(0.42, 0.012, 0.42), TILE if i % 2 else TILE_PALE, Basis(Vector3.UP, PI * 0.25), 0.0)
			_kit.box(Vector3(s * a, DEEP + 0.012, 0), Vector3(0.42, 0.012, 0.42), TILE if i % 2 else TILE_PALE, Basis(Vector3.UP, PI * 0.25), 0.0)
	_kit.ground_shade = true
	# Retaining walls of the pit, banded with tile.
	_kit.batch = "main"
	_kit.shade_floor = DEEP
	var rim: Array[Vector2] = []
	for quarter: Array in [[1, 1], [-1, 1], [-1, -1], [1, -1]]:
		var e: float = quarter[0]
		var s: float = quarter[1]
		var one := Vector2(e * PIT, s * (PIT - PIT_CUT))
		var two := Vector2(e * (PIT - PIT_CUT), s * PIT)
		rim.append_array([one, two] if e * s > 0.0 else [two, one])
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var parts := [[a, b]]
		if i % 2 == 1:
			# A straight side: leave the stair open.
			var mid := (a + b) * 0.5
			var half := (b - a).normalized() * STAIR_WIDE
			parts = [[a, mid - half], [mid + half, b]]
		for part: Array in parts:
			var p: Vector2 = part[0]
			var q: Vector2 = part[1]
			var inward := -(p + q) * 0.5
			for band: Array in [[DEEP, -1.28, STONE_DARK], [-1.28, -0.98, TILE], [-0.98, -0.12, STONE], [-0.12, 0.0, TRIM]]:
				_kit.quad(Vector3(p.x, band[0], p.y), Vector3(q.x, band[0], q.y), Vector3(q.x, band[1], q.y), Vector3(p.x, band[1], p.y), Vector3(inward.x, 0, inward.y), band[2])
			var along := Vector3(q.x - p.x, 0, q.y - p.y)
			_kit.box(Vector3(p.x + q.x, 0.05, p.y + q.y) * Vector3(0.5, 1, 0.5) + Vector3(p.x + q.x, 0, p.y + q.y).normalized() * 0.16, Vector3(along.length(), 0.10, 0.34), TRIM, Basis(Vector3.UP, atan2(-along.z, along.x)), 0.0)
	_kit.shade_floor = 0.0


## A stair from the terrace into the garden; `way` points from the fountain to it.
func _stair(way: Vector3) -> void:
	var across := Vector3(way.z, 0, -way.x)
	_wedge(way * 7.4 + Vector3.UP * DEEP, way * STAIR, across * STAIR_WIDE, 0.4)
	_kit.batch = "main"
	_kit.shade_floor = DEEP
	var count := 9
	for i in count:
		var t := (i + 0.5) / count
		var top := DEEP + (i + 0.62) * -DEEP / count
		var size := Vector3(STAIR_WIDE * 2.0, top - DEEP, 2.4 / count + 0.01)
		var turn := Basis(across, Vector3.UP, across.cross(Vector3.UP))
		_kit.box(way * (7.4 + 2.4 * t) + Vector3.UP * (top + DEEP) * 0.5, size, STONE_LIT if i % 2 else STONE, turn, 0.0)
		_kit.box(way * (7.4 + 2.4 * t - 0.135) + Vector3.UP * (top - 0.06), Vector3(size.x, 0.10, 0.02), TILE if i % 2 else TILE_PALE, turn, 0.0)
	for side: float in [-1.0, 1.0]:
		var edge := across * side * STAIR_WIDE
		_kit._tri(way * PIT + edge + Vector3.UP * DEEP, way * STAIR + edge, way * PIT + edge, -across * side, STONE_DARK)
		_kit._tri(way * PIT + edge + Vector3.UP * DEEP, way * STAIR + edge + Vector3.UP * DEEP, way * STAIR + edge, -across * side, STONE_DARK)
	_kit.shade_floor = 0.0
	# A pot on each side at the head of the stair.
	for side: float in [-1.0, 1.0]:
		var at := way * 8.0 + across * side * (STAIR_WIDE + 0.42)
		_pillar(at, 0.34, 0.95)
		_pot(at, 0.42, CLAY)
		_kit.batch = "plants"
		_ball(at + Vector3.UP * 1.1, 0.46, LEAF_LIT)


# --- Building parts ------------------------------------------------------------------------------

## A lumpy ball for leaves and fruit, cheap and clean.
func _ball(at: Vector3, radius: float, tint: Color, squash := 1.0) -> void:
	const RINGS := 5
	const SIDES := 9
	for r in RINGS:
		for i in SIDES:
			var spots: Array[Vector3] = []
			for k: Vector2 in [Vector2(r, i), Vector2(r, i + 1), Vector2(r + 1, i + 1), Vector2(r + 1, i)]:
				var down := PI * k.x / RINGS
				var round_ := TAU * (k.y + 0.5 * k.x) / SIDES
				spots.append(at + Vector3(sin(down) * cos(round_), cos(down) * squash, sin(down) * sin(round_)) * radius)
			var out := (spots[0] + spots[1] + spots[2] + spots[3]) * 0.25 - at
			_kit._tri(spots[0], spots[1], spots[2], out, tint)
			_kit._tri(spots[0], spots[2], spots[3], out, tint)


func _pot(at: Vector3, radius: float, tint: Color) -> void:
	_kit.batch = "props"
	_kit.tube(at, at + Vector3.UP * 0.12, radius * 0.62, tint.darkened(0.15), 12)
	_kit.tube(at + Vector3.UP * 0.12, at + Vector3.UP * 0.55, radius * 0.6, tint, 12, radius, false)
	_kit.tube(at + Vector3.UP * 0.55, at + Vector3.UP * 0.80, radius, tint, 12, radius * 0.8, false)
	_kit.tube(at + Vector3.UP * 0.80, at + Vector3.UP * 0.92, radius * 0.92, tint.lightened(0.08), 12)


func _column(at: Vector3) -> void:
	_pillar(at, 0.30, CEIL)
	_kit.batch = "main"
	_kit.box(at + Vector3.UP * 0.12, Vector3(0.74, 0.24, 0.74), STONE_DARK, Basis.IDENTITY, 0.04)
	_kit.tube(at + Vector3.UP * 0.24, at + Vector3.UP * 0.36, 0.33, TRIM, 14)
	_kit.tube(at + Vector3.UP * 0.36, at + Vector3.UP * 2.32, 0.255, STONE_LIT, 14, 0.225, false)
	_kit.tube(at + Vector3.UP * 2.30, at + Vector3.UP * 2.38, 0.27, TILE, 14)
	_kit.tube(at + Vector3.UP * 2.38, at + Vector3.UP * 2.56, 0.23, TRIM, 14, 0.36, false)
	_kit.box(at + Vector3.UP * 2.65, Vector3(0.78, 0.18, 0.78), TRIM, Basis.IDENTITY, 0.03)


## One pointed arch from foot to foot, filled up to `top`, with a tiled edge.
func _arch(a: Vector3, b: Vector3, spring: float, top: float, thick: float, gap: float, tint := STONE) -> void:
	_kit.batch = "main"
	var along := (b - a).normalized()
	var long := a.distance_to(b)
	var out := Vector3(-along.z, 0, along.x)
	var half := long * 0.5 - gap
	var line: Array[Vector2] = [Vector2(0, spring)]
	const STEPS := 6
	for i in STEPS * 2 + 1:
		var t := float(i) / STEPS - 1.0
		# Two leaning arcs that meet in a soft point.
		line.append(Vector2(long * 0.5 + half * t, spring + half * 1.12 * pow(1.0 - pow(absf(t), 1.75), 0.62)))
	line.append(Vector2(long, spring))
	for foot: Vector3 in [a + along * gap * 0.5, b - along * gap * 0.5]:
		_kit.box(foot + Vector3.UP * (spring - 0.02), Vector3(gap + 0.34, 0.2, thick + 0.16), TRIM, Basis(along, Vector3.UP, along.cross(Vector3.UP)), 0.03)
	for i in line.size() - 1:
		var p := a + along * line[i].x + Vector3.UP * line[i].y
		var q := a + along * line[i + 1].x + Vector3.UP * line[i + 1].y
		var p_top := Vector3(p.x, a.y + top, p.z)
		var q_top := Vector3(q.x, a.y + top, q.z)
		if p.distance_to(q) < 0.001:
			continue
		for side: float in [-0.5, 0.5]:
			_kit.quad(p + out * side * thick, q + out * side * thick, q_top + out * side * thick, p_top + out * side * thick, out * side, tint)
		_kit.quad(p - out * thick * 0.5, q - out * thick * 0.5, q + out * thick * 0.5, p + out * thick * 0.5, Vector3.DOWN, tint.darkened(0.12))
		if i > 0 and i < line.size() - 2:
			var mid := (p + q) * 0.5
			var run := (q - p).normalized()
			var lean := Basis(run, out.cross(run), out)
			var middle := a + along * long * 0.5 + Vector3.UP * spring
			_kit.box(mid + out.cross(run) * 0.07 * signf(out.cross(run).dot(mid - middle)), Vector3(p.distance_to(q) + 0.02, 0.16, thick + 0.07), TILE if i % 2 else TRIM, lean, 0.0)


## A run of arcade between two corners.
func _arcade(a: Vector3, b: Vector3, bays: int, walls: Array) -> void:
	for i in bays:
		var p := a.lerp(b, float(i) / bays)
		var q := a.lerp(b, float(i + 1) / bays)
		_arch(p, q, 2.74, CEIL, 0.5, 0.34)
		if i > 0:
			_column(p)
		if i in walls:
			_balustrade(p, q)
	var mid := (a + b) * 0.5
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	_solid(mid + Vector3.UP * (CEIL + 2.4), Vector3(along.length(), 4.8, 0.5), turn)
	_solid(mid + Vector3.UP * (CEIL - 0.35), Vector3(along.length(), 0.7, 0.5), turn)
	_facade(a, b, bays)


func _balustrade(a: Vector3, b: Vector3) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var mid := (a + b) * 0.5
	var long := along.length() - 0.5
	_solid(mid + Vector3.UP * 0.52, Vector3(long, 1.04, 0.34), turn)
	_kit.batch = "main"
	_kit.box(mid + Vector3.UP * 0.10, Vector3(long, 0.20, 0.34), STONE_DARK, turn, 0.03)
	_kit.box(mid + Vector3.UP * 0.97, Vector3(long, 0.14, 0.40), TRIM, turn, 0.03)
	var count := maxi(3, roundi(long / 0.34))
	for i in count:
		var at := mid + turn * Vector3(-long * 0.5 + (i + 0.5) * long / count, 0, 0)
		_kit.tube(at + Vector3.UP * 0.20, at + Vector3.UP * 0.50, 0.07, STONE_LIT, 7, 0.115, false)
		_kit.tube(at + Vector3.UP * 0.50, at + Vector3.UP * 0.90, 0.115, STONE_LIT, 7, 0.06, false)
	# A dark sheet inside keeps it honest: what stops bullets looks closed.
	_kit.box(mid + Vector3.UP * 0.55, Vector3(long, 0.72, 0.06), STONE_DARK.darkened(0.18), turn, 0.0)


## The upper storey over an arcade: shuttered windows, a tile band and a cornice.
func _facade(a: Vector3, b: Vector3, bays: int) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var mid := (a + b) * 0.5
	var inward := Vector3(-mid.x, 0, -mid.z).normalized()
	_kit.batch = "main"
	_kit.box(mid + Vector3.UP * (CEIL + 1.75), Vector3(along.length(), 3.5, 0.5), STONE, turn, 0.0)
	_kit.box(mid + Vector3.UP * (CEIL + 0.12), Vector3(along.length() + 0.1, 0.26, 0.72), TRIM, turn, 0.04)
	_kit.box(mid + Vector3.UP * (CEIL + 0.44), Vector3(along.length(), 0.32, 0.56), TILE, turn, 0.0)
	_kit.box(mid + Vector3.UP * (CEIL + 3.34), Vector3(along.length() + 0.2, 0.34, 0.9), TRIM, turn, 0.05)
	for i in bays:
		var at := a.lerp(b, (i + 0.5) / bays) + inward * 0.26 + Vector3.UP * (CEIL + 1.75)
		_kit.box(at, Vector3(1.02, 1.62, 0.05), TRIM, turn, 0.0)
		_kit.box(at + inward * 0.02, Vector3(0.78, 1.40, 0.06), NIGHT, turn, 0.0)
		for side: float in [-1.0, 1.0]:
			_kit.box(at + inward * 0.07 + turn * Vector3(side * 0.62, 0, 0), Vector3(0.44, 1.44, 0.07), TILE_DEEP if i % 2 else TILE, turn, 0.0)
			for k in 5:
				_kit.box(at + inward * 0.115 + turn * Vector3(side * 0.62, -0.5 + k * 0.25, 0), Vector3(0.34, 0.05, 0.03), TILE_PALE, turn, 0.0)
		_kit.box(at + inward * 0.12 - Vector3.UP * 0.80, Vector3(1.2, 0.12, 0.34), TRIM, turn, 0.03)


## A thick wall, solid to the sky, drawn with a plinth and a tile band on the inside.
func _wall(a: Vector3, b: Vector3, tall: float, thick := 0.6) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var mid := (a + b) * 0.5
	_solid(mid + Vector3.UP * tall * 0.5, Vector3(along.length() + thick * 0.4, tall, thick), turn)
	_kit.batch = "main"
	_kit.box(mid + Vector3.UP * tall * 0.5, Vector3(along.length() + thick * 0.4, tall, thick), STONE, turn, 0.0)
	_kit.box(mid + Vector3.UP * 0.35, Vector3(along.length(), 0.7, thick + 0.12), STONE_DARK, turn, 0.03)
	_kit.box(mid + Vector3.UP * 1.0, Vector3(along.length(), 0.42, thick + 0.05), TILE, turn, 0.0)
	_kit.box(mid + Vector3.UP * 1.25, Vector3(along.length(), 0.10, thick + 0.10), TRIM, turn, 0.0)
	var count := roundi(along.length() / 0.42)
	for i in count:
		var at := mid + turn * Vector3(-along.length() * 0.5 + (i + 0.5) * along.length() / count, 1.0, 0)
		_kit.box(at, Vector3(0.20, 0.20, thick + 0.07), TILE_PALE if i % 2 else BRASS, turn * Basis(Vector3.BACK, PI * 0.25), 0.0)


# --- One end: the gatehouse hall where a team starts ---------------------------------------------------

func _gatehouse(s: float) -> void:
	var blue := s > 0.0
	var mark := BLUE if blue else ORANGE
	_wall(Vector3(-10.6, 0, s * BACK_Z), Vector3(10.6, 0, s * BACK_Z), CEIL + 3.0)
	# The garden wall of the hall, closed but for two doors.
	const Z := RING + 0.15
	for part: Array in [[-7.2, -4.9], [-2.3, 2.3], [4.9, 7.2]]:
		_wall(Vector3(part[0], 0, s * Z), Vector3(part[1], 0, s * Z), CEIL, 0.7)
	for x: float in [-3.6, 3.6]:
		_arch(Vector3(x - 1.3, 0, s * Z), Vector3(x + 1.3, 0, s * Z), 2.0, CEIL, 0.7, 0.06)
		_kit.batch = "glow"
		_kit.box(Vector3(x, 3.95, s * (Z - 0.37)), Vector3(0.5, 0.5, 0.05), mark, Basis(Vector3.BACK, PI * 0.25), 0.0)
		_kit.box(Vector3(x, 3.95, s * (Z + 0.37)), Vector3(0.5, 0.5, 0.05), mark, Basis(Vector3.BACK, PI * 0.25), 0.0)
	_solid(Vector3(0, CEIL - 0.35, s * Z), Vector3(14.4, 0.7, 0.7))
	_solid(Vector3(0, CEIL + 2.4, s * Z), Vector3(14.4, 4.8, 0.7))
	_facade(Vector3(-7, 0, s * RING), Vector3(7, 0, s * RING), 5)
	# A hanging banner between the doors, team coloured.
	_kit.batch = "props"
	_kit.box(Vector3(0, 2.75, s * (Z - 0.40)), Vector3(1.7, 2.3, 0.05), mark.darkened(0.25), Basis.IDENTITY, 0.0)
	_kit.box(Vector3(0, 2.75, s * (Z - 0.44)), Vector3(1.4, 2.0, 0.03), mark.darkened(0.42), Basis.IDENTITY, 0.0)
	_kit.box(Vector3(0, 2.75, s * (Z - 0.47)), Vector3(0.62, 0.62, 0.03), BRASS, Basis(Vector3.BACK, PI * 0.25), 0.0)
	_kit.tube(Vector3(-1.0, 3.95, s * (Z - 0.42)), Vector3(1.0, 3.95, s * (Z - 0.42)), 0.05, BRASS, 7)
	# Clipped hedges in long pots stop the view from door to door.
	for x: float in [-3.25, 3.25]:
		_hedge(Vector3(x, 0, s * 8.75), Vector3(2.2, 1.95, 0.95))
	for x: float in [-8.2, 8.2]:
		_bench(Vector3(x * 0.72, 0, s * (BACK_Z - 0.75)), s)
	for x: float in [-9.4, 9.4]:
		var at := Vector3(x, 0, s * 16.6)
		_pillar(at, 0.42, 1.3)
		_urn(at, TILE_DEEP if x < 0.0 else CLAY)


func _hedge(at: Vector3, size: Vector3) -> void:
	_solid(at + Vector3.UP * size.y * 0.5, size)
	_kit.batch = "main"
	_kit.box(at + Vector3.UP * 0.28, Vector3(size.x, 0.56, size.z), STONE_DARK, Basis.IDENTITY, 0.04)
	_kit.box(at + Vector3.UP * 0.56, Vector3(size.x + 0.08, 0.10, size.z + 0.08), TRIM, Basis.IDENTITY, 0.02)
	_kit.batch = "plants"
	# Clipped topiary: a solid body, a lighter flat crown and a row of rounded shoulders.
	_kit.box(at + Vector3.UP * (0.6 + (size.y - 0.82) * 0.5), Vector3(size.x - 0.12, size.y - 0.82, size.z - 0.12), LEAF, Basis.IDENTITY, 0.10)
	_kit.box(at + Vector3.UP * (size.y - 0.13), Vector3(size.x + 0.02, 0.26, size.z + 0.02), LEAF_LIT, Basis.IDENTITY, 0.11)


func _bench(at: Vector3, s: float) -> void:
	_solid(at + Vector3.UP * 0.25, Vector3(2.4, 0.5, 0.6))
	_kit.batch = "main"
	_kit.box(at + Vector3.UP * 0.44, Vector3(2.4, 0.12, 0.62), TRIM, Basis.IDENTITY, 0.03)
	for x: float in [-0.9, 0.9]:
		_kit.box(at + Vector3(x, 0.19, 0), Vector3(0.3, 0.38, 0.5), STONE_DARK, Basis.IDENTITY, 0.03)
	_kit.batch = "props"
	for x: float in [-0.6, 0.65]:
		_kit.box(at + Vector3(x, 0.62, s * 0.12), Vector3(0.62, 0.30, 0.22), [PLUM, TILE][int(x > 0.0)], Basis(Vector3.RIGHT, -0.25 * s), 0.08)


func _urn(at: Vector3, tint: Color) -> void:
	_kit.batch = "props"
	_kit.tube(at, at + Vector3.UP * 0.10, 0.26, tint.darkened(0.2), 12)
	_kit.tube(at + Vector3.UP * 0.10, at + Vector3.UP * 0.68, 0.22, tint, 14, 0.44, false)
	_kit.tube(at + Vector3.UP * 0.68, at + Vector3.UP * 1.02, 0.44, tint, 14, 0.22, false)
	_kit.tube(at + Vector3.UP * 0.62, at + Vector3.UP * 0.74, 0.452, BRASS, 14)
	_kit.tube(at + Vector3.UP * 1.02, at + Vector3.UP * 1.18, 0.20, tint.darkened(0.1), 12)
	_kit.tube(at + Vector3.UP * 1.18, at + Vector3.UP * 1.28, 0.29, tint.lightened(0.08), 12)


# --- The ring ------------------------------------------------------------------------------------------------

func _corner(e: float, s: float) -> void:
	# Slanted arcade inside, slanted wall outside.
	_arcade(Vector3(e * RING, 0, s * RING_CUT), Vector3(e * RING_CUT, 0, s * RING), 2, [])
	_column(Vector3(e * RING, 0, s * RING_CUT))
	_wall(Vector3(e * 10.4, 0, s * BACK_Z), Vector3(e * BACK_X, 0, s * 11.2), CEIL + 3.0)
	# A palm in the pit's corner bed, a cypress on the terrace.
	var bed := Vector3(e * 4.95, DEEP, s * 4.95)
	var turn := Basis(Vector3.UP, PI * 0.25)
	_solid(bed + Vector3.UP * 0.5, Vector3(2.3, 1.0, 2.3), turn)
	_kit.batch = "main"
	_kit.shade_floor = DEEP
	_kit.box(bed + Vector3.UP * 0.22, Vector3(2.3, 0.44, 2.3), STONE_DARK, turn, 0.04)
	_kit.box(bed + Vector3.UP * 0.46, Vector3(2.4, 0.10, 2.4), TRIM, turn, 0.02)
	_kit.batch = "plants"
	_kit.box(bed + Vector3.UP * 0.74, Vector3(2.1, 0.52, 2.1), LEAF, turn, 0.14)
	_kit.shade_floor = -20.0
	if e * s > 0.0:
		_orange_tree(bed + Vector3.UP * 0.9)
	else:
		_palm(bed + Vector3.UP * 0.9, 5.4)
	_kit.shade_floor = 0.0
	var post := Vector3(e * 6.85, 0, s * 6.75)
	_pillar(post, 0.5, 5.0)
	_kit.batch = "main"
	_kit.tube(post, post + Vector3.UP * 0.4, 0.54, STONE_DARK, 12)
	_kit.tube(post + Vector3.UP * 0.4, post + Vector3.UP * 0.5, 0.60, TRIM, 12)
	_kit.batch = "plants"
	_kit.tube(post + Vector3.UP * 0.5, post + Vector3.UP * 1.9, 0.36, CYPRESS, 9, 0.56, false)
	_kit.tube(post + Vector3.UP * 1.9, post + Vector3.UP * 6.4, 0.56, CYPRESS.lightened(0.05), 9, 0.04, false)


func _orange_tree(at: Vector3) -> void:
	_pillar(at, 0.18, 1.8)
	_kit.tube(at, at + Vector3.UP * 1.5, 0.15, WOOD, 7, 0.10, false)
	_ball(at + Vector3(0, 2.2, 0), 1.18, LEAF, 0.85)
	_ball(at + Vector3(0.65, 1.9, 0.35), 0.72, LEAF_LIT, 0.9)
	_ball(at + Vector3(-0.6, 2.45, -0.3), 0.78, LEAF_LIT, 0.9)
	for i in 11:
		var way := i * 2.4
		_ball(at + Vector3(cos(way) * 1.12, 1.8 + 0.09 * (i % 7), sin(way) * 1.12), 0.13, FRUIT)


func _palm(at: Vector3, tall: float) -> void:
	_pillar(at, 0.2, 2.4)
	for i in 7:
		var y0 := tall * i / 7.0
		_kit.tube(at + Vector3(0.05 * i, y0, 0), at + Vector3(0.05 * (i + 1), y0 + tall / 7.0, 0), 0.20, WOOD.lightened(0.10 + 0.05 * (i % 2)), 8, 0.15, false)
	var top := at + Vector3(0.36, tall, 0)
	for i in 9:
		var way := TAU * i / 9.0 + 0.2
		var out := Vector3(cos(way), 0, sin(way))
		var wide := Vector3(-out.z, 0, out.x)
		var before := top
		for k in 4:
			var t := (k + 1) / 4.0
			var next := top + out * 2.3 * t + Vector3.UP * (0.75 * t - 1.75 * t * t)
			var w0: float = [0.10, 0.34, 0.38, 0.26][k]
			var w1: float = [0.34, 0.38, 0.26, 0.02][k]
			for lean: float in [-1.0, 1.0]:
				var droop := Vector3.DOWN * 0.14
				_kit.quad(before, next, next + (wide * lean + droop) * w1, before + (wide * lean + droop) * w0, Vector3.UP, LEAF_LIT if i % 2 else LEAF)
				_kit.quad(before - Vector3.UP * 0.01, next - Vector3.UP * 0.01, next + (wide * lean + droop) * w1 - Vector3.UP * 0.01, before + (wide * lean + droop) * w0 - Vector3.UP * 0.01, Vector3.DOWN, LEAF.darkened(0.2))
			before = next
	for i in 5:
		_ball(top + Vector3(cos(i * 1.3) * 0.2, -0.18, sin(i * 1.3) * 0.2), 0.12, FRUIT.darkened(0.2))


## East or west wing. The arcade has five bays; the middle and outer ones stay open.
func _side(e: float) -> void:
	_arcade(Vector3(e * RING, 0, -RING_CUT), Vector3(e * RING, 0, RING_CUT), 5, [1, 3])
	for s: float in [1.0, -1.0]:
		_wall(Vector3(e * BACK_X, 0, s * 11.2), Vector3(e * BACK_X, 0, s * 3.1), CEIL + 3.0)
		# Piers narrow the wing, so nobody sees from one end to the other.
		_mass(Vector3(e * (BACK_X - 1.7), 0, s * 7.9), Vector3(e * BACK_X, CEIL, s * 8.7), STONE_LIT, 0.05)
		_kit.batch = "main"
		_brick(Vector3(e * (BACK_X - 1.82), 0, s * 7.8), Vector3(e * BACK_X, 0.4, s * 8.8), STONE_DARK, 0.03)
		_brick(Vector3(e * (BACK_X - 1.80), 2.65, s * 7.82), Vector3(e * BACK_X, 2.9, s * 8.78), TRIM, 0.03)
		_arch(Vector3(e * RING, 0, s * 8.3), Vector3(e * (BACK_X - 1.6), 0, s * 8.3), 2.9, CEIL, 0.5, 0.1, STONE_LIT)
		var at := Vector3(e * 12.7, 0, s * 2.8)
		_pillar(at, 0.44, 1.28)
		_urn(at, CLAY if e * s > 0.0 else TILE_DEEP)
		_chest(Vector3(e * 16.45, 0, s * 4.7), e)


func _chest(at: Vector3, e: float) -> void:
	_solid(at + Vector3.UP * 0.55, Vector3(1.0, 1.1, 1.8))
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.42, Vector3(1.0, 0.76, 1.8), WOOD, Basis.IDENTITY, 0.05)
	_kit.box(at + Vector3.UP * 0.93, Vector3(1.04, 0.32, 1.84), WOOD.lightened(0.07), Basis.IDENTITY, 0.12)
	for z: float in [-0.6, 0.6]:
		_kit.box(at + Vector3(0, 0.55, z), Vector3(1.07, 1.1, 0.12), BRASS, Basis.IDENTITY, 0.02)
	_kit.box(at + Vector3(-e * 0.52, 0.76, 0), Vector3(0.06, 0.26, 0.24), BRASS, Basis.IDENTITY, 0.0)


func _roof() -> void:
	# Beamed ceiling over the ring, a sloping clay roof above, both left off the minimap.
	_kit.batch = "roof"
	_kit.ground_shade = false
	var inner: Array[Vector2] = []
	var outer: Array[Vector2] = []
	for q: Array in [[1, 1], [-1, 1], [-1, -1], [1, -1]]:
		var one := [Vector2(q[0] * RING, q[1] * RING_CUT), Vector2(q[0] * RING_CUT, q[1] * RING)]
		var two := [Vector2(q[0] * (BACK_X + 0.5), q[1] * 11.4), Vector2(q[0] * 10.6, q[1] * (BACK_Z + 0.5))]
		if q[0] * q[1] < 0:
			one.reverse()
			two.reverse()
		inner.append_array(one)
		outer.append_array(two)
	for i in 8:
		var a := inner[i]
		var b := inner[(i + 1) % 8]
		var c := outer[(i + 1) % 8]
		var d := outer[i]
		_kit.quad(Vector3(a.x, CEIL, a.y), Vector3(b.x, CEIL, b.y), Vector3(c.x, CEIL, c.y), Vector3(d.x, CEIL, d.y), Vector3.DOWN, WOOD.lightened(0.16))
		_hull(PackedVector3Array([
			Vector3(a.x, CEIL, a.y), Vector3(b.x, CEIL, b.y), Vector3(c.x, CEIL, c.y), Vector3(d.x, CEIL, d.y),
			Vector3(a.x, CEIL + 0.5, a.y), Vector3(b.x, CEIL + 0.5, b.y), Vector3(c.x, CEIL + 0.5, c.y), Vector3(d.x, CEIL + 0.5, d.y),
		]))
		var beams := maxi(3, roundi(a.distance_to(b) / 1.1))
		for k in beams:
			var t := (k + 0.5) / beams
			var p := a.lerp(b, t)
			var q := d.lerp(c, t)
			_kit.box(Vector3((p.x + q.x) * 0.5, CEIL - 0.11, (p.y + q.y) * 0.5), Vector3(p.distance_to(q), 0.22, 0.2), WOOD, Basis(Vector3.UP, atan2(-(q.y - p.y), q.x - p.x)), 0.0)
		# Clay slope in ribs, falling inward to the cornice.
		var rows := maxi(4, roundi(d.distance_to(c) / 0.75))
		for k in rows:
			var t0 := float(k) / rows
			var t1 := float(k + 1) / rows
			var low0 := a.lerp(b, t0) * 0.965
			var low1 := a.lerp(b, t1) * 0.965
			var far0 := d.lerp(c, t0) * 1.03
			var far1 := d.lerp(c, t1) * 1.03
			_kit.quad(Vector3(low0.x, CEIL + 3.5, low0.y), Vector3(low1.x, CEIL + 3.5, low1.y), Vector3(far1.x, CEIL + 5.4, far1.y), Vector3(far0.x, CEIL + 5.4, far0.y), Vector3.UP, CLAY if k % 2 else CLAY_DARK.lerp(CLAY, 0.4))
			_kit.tube(Vector3(low0.x, CEIL + 3.52, low0.y), Vector3(far0.x, CEIL + 5.42, far0.y), 0.10, CLAY.lightened(0.07), 5, -1.0, false)
		var out := (c + d).normalized()
		_kit.quad(Vector3(d.x, -3, d.y) * Vector3(1.012, 1, 1.012), Vector3(c.x, -3, c.y) * Vector3(1.012, 1, 1.012), Vector3(c.x, CEIL + 5.4, c.y) * Vector3(1.012, 1, 1.012), Vector3(d.x, CEIL + 5.4, d.y) * Vector3(1.012, 1, 1.012), Vector3(out.x, 0, out.y), STONE)
	_kit.ground_shade = true
	# Brass lanterns down the ring.
	for at: Vector3 in [Vector3(14.4, 0, 0), Vector3(-14.4, 0, 0), Vector3(14.4, 0, 5.6), Vector3(-14.4, 0, 5.6), Vector3(14.4, 0, -5.6), Vector3(-14.4, 0, -5.6), Vector3(0, 0, 15.0), Vector3(0, 0, -15.0), Vector3(5.4, 0, 15.0), Vector3(-5.4, 0, 15.0), Vector3(5.4, 0, -15.0), Vector3(-5.4, 0, -15.0)]:
		_kit.batch = "props"
		_kit.tube(at + Vector3.UP * 3.55, at + Vector3.UP * CEIL, 0.02, BRASS, 5, -1.0, false)
		_kit.tube(at + Vector3.UP * 3.42, at + Vector3.UP * 3.58, 0.20, BRASS, 8, 0.05)
		_kit.tube(at + Vector3.UP * 2.98, at + Vector3.UP * 3.05, 0.10, BRASS, 8, 0.18)
		_kit.batch = "glow"
		_kit.tube(at + Vector3.UP * 3.05, at + Vector3.UP * 3.42, 0.15, Color("FFD78A"), 8, 0.17)


# --- The middle and the two sides' own places -------------------------------------------------------------------

func _fountain() -> void:
	var at := Vector3(0, DEEP, 0)
	_pillar(at, 2.35, 0.55)
	_pillar(at, 1.05, 2.0)
	_kit.batch = "main"
	_kit.shade_floor = DEEP
	for i in 8:
		var turn := Basis(Vector3.UP, TAU * i / 8.0)
		_kit.box(at + turn * Vector3(0, 0.26, 2.13), Vector3(1.93, 0.52, 0.42), STONE_LIT, turn, 0.04)
		_kit.box(at + turn * Vector3(0, 0.52, 2.13), Vector3(1.98, 0.10, 0.54), TRIM, turn, 0.02)
		_kit.box(at + turn * Vector3(0, 0.27, 2.345), Vector3(1.5, 0.22, 0.02), TILE, turn, 0.0)
	_kit.tube(at, at + Vector3.UP * 0.9, 0.95, TILE_DEEP, 8, 0.72, false)
	_kit.tube(at + Vector3.UP * 0.9, at + Vector3.UP * 1.5, 0.42, TRIM, 12, 0.34, false)
	_kit.tube(at + Vector3.UP * 1.5, at + Vector3.UP * 1.95, 0.40, TRIM, 16, 1.42, false)
	_kit.tube(at + Vector3.UP * 1.95, at + Vector3.UP * 2.05, 1.46, STONE_LIT, 16)
	_kit.tube(at + Vector3.UP * 2.05, at + Vector3.UP * 2.8, 0.26, TRIM, 12, 0.20, false)
	_kit.tube(at + Vector3.UP * 2.8, at + Vector3.UP * 3.1, 0.22, TRIM, 14, 0.76, false)
	_kit.tube(at + Vector3.UP * 3.1, at + Vector3.UP * 3.17, 0.79, STONE_LIT, 14)
	_kit.tube(at + Vector3.UP * 3.17, at + Vector3.UP * 3.75, 0.15, BRASS, 9, 0.02)
	_kit.shade_floor = 0.0
	_kit.batch = "water"
	for ring: Array in [[2.0, 0.40], [1.32, 2.065], [0.68, 3.185]]:
		for i in 16:
			_kit._tri(at + Vector3.UP * ring[1], at + Vector3(cos(TAU * i / 16.0) * ring[0], ring[1], sin(TAU * i / 16.0) * ring[0]), at + Vector3(cos(TAU * (i + 1) / 16.0) * ring[0], ring[1], sin(TAU * (i + 1) / 16.0) * ring[0]), Vector3.UP, TILE)
	# Falling threads of water from each bowl.
	_kit.batch = "glow"
	for i in 8:
		var out := Vector3(cos(TAU * i / 8.0 + 0.2), 0, sin(TAU * i / 8.0 + 0.2))
		_kit.tube(at + out * 1.46 + Vector3.UP * 2.0, at + out * 1.62 + Vector3.UP * 0.42, 0.035, Color("CFEFEA"), 5, 0.05, false)
		if i % 2 == 0:
			_kit.tube(at + out * 0.78 + Vector3.UP * 3.12, at + out * 0.94 + Vector3.UP * 2.08, 0.025, Color("CFEFEA"), 5, 0.04, false)


## West: a tiled chapel niche behind the ring.
func _chapel() -> void:
	const DEPTH := 21.0
	_block(Vector3(-DEPTH - 0.6, 0, -3.4), Vector3(-DEPTH, 8, 3.4))
	for s: float in [1.0, -1.0]:
		_mass(Vector3(-DEPTH, 0, s * 2.8), Vector3(-BACK_X + 0.22, CEIL + 3.0, s * 3.05), STONE, 0.0)
		_kit.batch = "main"
		_brick(Vector3(-DEPTH, 0, s * 2.74), Vector3(-BACK_X, 1.3, s * 2.82), TILE, 0.0)
		_brick(Vector3(-DEPTH, 1.3, s * 2.70), Vector3(-BACK_X, 1.42, s * 2.82), TRIM, 0.0)
	_arch(Vector3(-BACK_X, 0, -2.8), Vector3(-BACK_X, 0, 2.8), 1.2, CEIL, 0.6, 0.1)
	_kit.batch = "main"
	_brick(Vector3(-DEPTH - 0.3, 0, -3.0), Vector3(-DEPTH, 7, 3.0), TILE_DEEP, 0.0)
	# A star window over the altar.
	for i in 4:
		_kit.box(Vector3(-DEPTH + 0.05, 2.9, 0), Vector3(0.08, 1.7, 0.42), BRASS, Basis(Vector3.RIGHT, PI * i / 4.0), 0.0)
	_kit.batch = "glow"
	for i in 8:
		var way := TAU * (i + 0.5) / 8.0
		_kit.box(Vector3(-DEPTH + 0.06, 2.9 + sin(way) * 0.62, cos(way) * 0.62), Vector3(0.06, 0.34, 0.34), [Color("FFC766"), Color("6FE0D4")][i % 2], Basis(Vector3.RIGHT, PI * 0.25 - way), 0.0)
	_mass(Vector3(-DEPTH, 0, -1.2), Vector3(-DEPTH + 1.0, 1.05, 1.2), TRIM, 0.05)
	_kit.batch = "props"
	_brick(Vector3(-DEPTH, 1.0, -0.5), Vector3(-DEPTH + 1.05, 1.09, 0.5), PLUM, 0.0)
	for z: float in [-0.85, 0.85]:
		_kit.tube(Vector3(-DEPTH + 0.5, 1.05, z), Vector3(-DEPTH + 0.5, 1.6, z), 0.07, BRASS, 7)
	_kit.batch = "roof"
	_kit.ground_shade = false
	_kit.quad(Vector3(-DEPTH - 0.6, CEIL, -3.4), Vector3(-BACK_X, CEIL, -3.4), Vector3(-BACK_X, CEIL, 3.4), Vector3(-DEPTH - 0.6, CEIL, 3.4), Vector3.DOWN, TILE)
	_dome(Vector3(-19.4, CEIL + 3.0, 0), 3.7, TILE, TILE_PALE)
	_kit.ground_shade = true
	_block(Vector3(-DEPTH - 0.6, CEIL, -3.4), Vector3(-BACK_X, CEIL + 0.5, 3.4))
	_lamp(Vector3(-18.8, 3.2, 0), Color("FFC98A"), 1.3, 7.5)
	for z: float in [15.0, -15.0]:
		for x: float in [-5.4, 5.4]:
			_lamp(Vector3(x, 3.0, z), Color("FFC58A"), 1.1, 8.5)


func _dome(at: Vector3, radius: float, tint: Color, rib: Color) -> void:
	_kit.tube(at, at + Vector3.UP * 0.9, radius * 1.02, STONE_LIT, 16)
	_kit.tube(at + Vector3.UP * 0.8, at + Vector3.UP * 1.05, radius * 1.08, TRIM, 16)
	const ROWS := 6
	for r in ROWS:
		var a := PI * 0.5 * r / ROWS
		var b := PI * 0.5 * (r + 1) / ROWS
		for i in 16:
			var w0 := TAU * i / 16.0
			var w1 := TAU * (i + 1) / 16.0
			var base := at + Vector3.UP * 1.05
			var p := base + Vector3(cos(w0) * cos(a), sin(a) * 1.15, sin(w0) * cos(a)) * radius
			var q := base + Vector3(cos(w1) * cos(a), sin(a) * 1.15, sin(w1) * cos(a)) * radius
			var p2 := base + Vector3(cos(w0) * cos(b), sin(b) * 1.15, sin(w0) * cos(b)) * radius
			var q2 := base + Vector3(cos(w1) * cos(b), sin(b) * 1.15, sin(w1) * cos(b)) * radius
			var out := (p + q) * 0.5 - base
			_kit._tri(p, q, q2, out, tint if i % 2 else rib.lerp(tint, 0.55))
			_kit._tri(p, q2, p2, out, tint if i % 2 else rib.lerp(tint, 0.55))
	var top := at + Vector3.UP * (1.05 + radius * 1.15)
	_kit.tube(top - Vector3.UP * 0.1, top + Vector3.UP * 1.3, 0.09, BRASS, 7, 0.02)
	_ball(top + Vector3.UP * 0.3, 0.24, BRASS)


## East: water steps down a tiled wall into a long basin.
func _water_stair() -> void:
	_block(Vector3(BACK_X - 0.3, 0, -3.2), Vector3(BACK_X + 0.6, 8, 3.2))
	_kit.batch = "main"
	_brick(Vector3(BACK_X - 0.1, 0, -3.2), Vector3(BACK_X + 0.3, CEIL + 3, 3.2), TILE_DEEP, 0.0)
	for i in 5:
		_brick(Vector3(BACK_X - 0.62 + i * 0.09, 0.5 + i * 0.52, -1.5 + i * 0.12), Vector3(BACK_X, 0.98 + i * 0.52, 1.5 - i * 0.12), TILE if i % 2 else TILE_PALE, 0.03)
	_mass(Vector3(BACK_X - 1.25, 0, -2.2), Vector3(BACK_X - 0.95, 0.5, 2.2), TRIM, 0.04)
	for s: float in [1.0, -1.0]:
		_mass(Vector3(BACK_X - 1.25, 0, s * 2.2), Vector3(BACK_X - 0.2, 0.5, s * 1.9), TRIM, 0.04)
		_kit.batch = "main"
		_brick(Vector3(BACK_X - 0.36, 0, s * 2.5), Vector3(BACK_X, CEIL, s * 3.2), TRIM, 0.04)
	_block(Vector3(BACK_X - 1.0, 0, -2.0), Vector3(BACK_X, 0.42, 2.0))
	_kit.batch = "water"
	_kit.quad(Vector3(BACK_X - 1.0, 0.40, -1.95), Vector3(BACK_X - 0.1, 0.40, -1.95), Vector3(BACK_X - 0.1, 0.40, 1.95), Vector3(BACK_X - 1.0, 0.40, 1.95), Vector3.UP, TILE)
	_kit.batch = "glow"
	for i in 5:
		_kit.box(Vector3(BACK_X - 0.64 + i * 0.09, 0.72 + i * 0.52, 0), Vector3(0.02, 0.46, 1.7 - i * 0.2), Color("A9DFDC"), Basis.IDENTITY, 0.0)


## The landmark: a square tower with an open belfry and a blue dome, north-east.
func _tower() -> void:
	var at := Vector3(16.5, 0, -24.5)
	_kit.batch = "far"
	_kit.ground_shade = false
	_brick(at + Vector3(-3, -3, -3), at + Vector3(3, 20, 3), STONE_LIT, 0.12)
	for y: float in [6.5, 12.5, 19.6]:
		_brick(at + Vector3(-3.25, y, -3.25), at + Vector3(3.25, y + 0.5, 3.25), TRIM, 0.05)
		_brick(at + Vector3(-3.06, y - 0.8, -3.06), at + Vector3(3.06, y - 0.15, 3.06), TILE, 0.0)
	for turn_at in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * turn_at)
		for y: float in [9.5, 15.5]:
			_kit.box(at + turn * Vector3(0, y, 3.03), Vector3(1.4, 2.6, 0.1), TRIM, turn, 0.0)
			_kit.box(at + turn * Vector3(0, y, 3.06), Vector3(1.0, 2.2, 0.1), NIGHT, turn, 0.0)
	for x: float in [-2.5, 2.5]:
		for z: float in [-2.5, 2.5]:
			_brick(at + Vector3(x - 0.5, 20, z - 0.5), at + Vector3(x + 0.5, 25.4, z + 0.5), STONE_LIT, 0.06)
	for turn_at in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * turn_at)
		_arch(at + turn * Vector3(-2.5, 20, 2.5), at + turn * Vector3(2.5, 20, 2.5), 2.9, 5.6, 0.8, 0.5, STONE_LIT)
	_kit.batch = "far"
	_kit.tube(at + Vector3.UP * 21.8, at + Vector3.UP * 23.6, 1.15, BRASS, 12, 0.5)
	_brick(at + Vector3(-3.3, 25.5, -3.3), at + Vector3(3.3, 26.1, 3.3), TRIM, 0.06)
	_dome(at + Vector3.UP * 26.0, 2.75, TILE, TILE_PALE)
	_kit.ground_shade = true


func _city() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	_kit.plate(_circle(620.0, 40), -4, -2.4, Color("C49A68"), false)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for i in 88:
		var way := dice.randf() * TAU
		var far := dice.randf_range(34, 125)
		var at := Vector3(cos(way) * far, -2.4, sin(way) * far)
		if at.distance_to(Vector3(16.5, 0, -24.5)) < 11.0:
			continue
		var size := Vector3(dice.randf_range(6, 13), dice.randf_range(4, 10), dice.randf_range(6, 13))
		var turn := Basis(Vector3.UP, dice.randf_range(-0.3, 0.3))
		var tint: Color = [STONE, STONE_LIT, STONE_DARK.lightened(0.12), Color("DCC3A0")][i % 4]
		_kit.box(at + Vector3.UP * size.y * 0.5, size, tint, turn, 0.0)
		_kit.box(at + Vector3.UP * (size.y + 0.15), Vector3(size.x + 0.5, 0.5, size.z + 0.5), TRIM if i % 3 else CLAY, turn, 0.0)
		for k in 3:
			for face: float in [-1.0, 1.0]:
				_kit.box(at + turn * Vector3((k - 1) * size.x * 0.28, size.y * 0.62, face * (size.z * 0.5 + 0.02)), Vector3(0.9, 1.4, 0.06), NIGHT if (i + k) % 3 else TILE_DEEP, turn, 0.0)
		if i % 9 == 4:
			_dome(at + Vector3.UP * size.y, minf(size.x, size.z) * 0.36, TILE if i % 2 else CLAY, TILE_PALE if i % 2 else CLAY.lightened(0.15))
	for i in 34:
		var way := dice.randf() * TAU
		var far := dice.randf_range(28, 90)
		var foot := Vector3(cos(way) * far, -2.4, sin(way) * far)
		_kit.tube(foot, foot + Vector3.UP * 2.0, 0.7, CYPRESS, 7, 1.0, false)
		_kit.tube(foot + Vector3.UP * 2.0, foot + Vector3.UP * dice.randf_range(8, 13), 1.0, CYPRESS.lightened(0.05), 7, 0.05, false)
	# Dunes, then bare hills.
	for row in 2:
		var far: float = [230.0, 380.0][row]
		var tall: float = [11.0, 42.0][row]
		for i in 90:
			var foot: Array[Vector3] = []
			var brow: Array[Vector3] = []
			for k in 2:
				var way := TAU * (i + k) / 90.0
				var ridge := absf(sin(way * (4.0 + row * 3.0) + row)) * 0.7 + 0.3 * absf(sin(way * 9.0 + 2.0))
				var out := Vector3(cos(way), 0, sin(way))
				foot.append(out * far - Vector3.UP * 3.0)
				brow.append(out * (far + 60.0) + Vector3.UP * tall * (0.25 + ridge))
			_kit.quad(foot[0], foot[1], brow[1], brow[0], Vector3.UP - foot[0].normalized(), [Color("C99E6A"), Color("B48A76")][row])
	_kit.ground_shade = true


func _circle(radius: float, sides: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(Vector2(cos(TAU * i / sides), sin(TAU * i / sides)) * radius)
	return out


func _dress(made: Dictionary) -> void:
	var pool := ShaderMaterial.new()
	pool.shader = load("res://shaders/palace_water.gdshader")
	made["water"].material_override = pool
