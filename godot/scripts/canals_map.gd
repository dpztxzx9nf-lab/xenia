extends "res://scripts/team_site.gd"
## Canals: a waterside quarter just after sunset. Two canals cut the map into three banks.
## Arched bridges, a raised chapel bridge and wading steps cross them, and a bell tower stands
## over the square between. Rose light in the west, lanterns and festival bulbs below.
## Both ends mirror each other.

const PAVE := Color("7C7390")
const PAVE_B := Color("716885")
const PAVE_EDGE := Color("A99BB0")
const STONE := Color("B5A5B4")
const STONE_DIM := Color("94869C")
const STONE_DARK := Color("5C5271")
const WET := Color("443E5C")
const BRICK := Color("9A5560")
const BRICK_LIT := Color("AE6568")
const ROOF := Color("A24A48")
const ROOF_DARK := Color("7F3A44")
const OCHRE := Color("C98A54")
const ROSE := Color("C06A6C")
const PLUM := Color("84597F")
const CREAM := Color("CDB49E")
const SAGE := Color("6C8481")
const SHUTTER := Color("35616A")
const SHUTTER_B := Color("6A3A56")
const LAMP := Color("FFC46B")
const WINDOW := Color("FFB85C")
const WINDOW_OFF := Color("3B3557")
const WOOD := Color("6B4638")
const WOOD_LIT := Color("8A5D45")
const LEAF := Color("4C7058")
const GOLD := Color("DDA548")
const BLACK := Color("231F36")
const DOME := Color("4E8C88")

const WEST := -17.0
const EAST := 17.0
const END := 20.0
const NEAR := 5.2            # inner quay
const FAR := 9.2             # outer quay
const BED := -1.0
const TIDE := -0.58
const WEST_BRIDGE := -11.5
const MID_BRIDGE := -0.9
const HALF := 1.55
const CROWN := 1.35
const REACH := 4.0           # from the crown to a bridge foot
const RAISED := 1.4          # chapel terrace
const CHAPEL_X := 13.2
const FORD := 5.9
const FORD_HALF := 1.25
const TOWER := Vector3(-5.3, 0, 0)
const SUN := Vector3(-0.84, 0.44, 0.10)


static func _across(at: Vector3) -> Vector3:
	return Vector3(at.x, at.y, -at.z)


func _init() -> void:
	map_id = "canals"
	var blue := [Vector3(-7.4, 0, 17.8), Vector3(-5.0, 0, 18.3), Vector3(4.0, 0, 18.3), Vector3(6.6, 0, 17.8)]
	spawns = [blue, blue.map(_across)]
	zones = [Vector3(-11.6, 0, 0), Vector3(-0.8, 0, 0), Vector3(13.0, RAISED, 0)]
	hills = [Vector3(-0.8, 0, 0), Vector3(13.0, RAISED, 0), Vector3(-11.6, 0, 0), Vector3(5.6, 0, 0)]
	sites = [Vector3(-11.6, 0, 0), Vector3(13.0, RAISED, 0)]
	flags = [Vector3(-0.9, 0, 18.2), Vector3(-0.9, 0, -18.2)]
	var half := {
		"home": Vector3(-0.9, 0, 17.0), "lane_w": Vector3(-11.6, 0, 17.0), "lane_e": Vector3(11.6, 0, 17.0),
		"bank_w": Vector3(WEST_BRIDGE, 0, 12.2), "bank_m": Vector3(MID_BRIDGE, 0, 12.2), "bank_f": Vector3(FORD, 0, 11.4), "bank_e": Vector3(10.2, 0, 13.0),
		"top_w": Vector3(WEST_BRIDGE, CROWN, 7.2), "top_m": Vector3(MID_BRIDGE, CROWN, 7.2), "water": Vector3(FORD, BED, 7.2),
		"in_w": Vector3(WEST_BRIDGE, 0, 2.3), "in_m": Vector3(MID_BRIDGE, 0, 2.3), "in_f": Vector3(FORD, 0, 3.2),
		"high_foot": Vector3(CHAPEL_X, 0, 14.4), "high_half": Vector3(CHAPEL_X, RAISED * 0.5, 11.2), "high": Vector3(CHAPEL_X, RAISED, 8.4), "porch": Vector3(CHAPEL_X, RAISED, 3.0),
	}
	for key: String in half:
		places["s_" + key] = half[key]
		places["n_" + key] = _across(half[key])
	places["market"] = Vector3(-11.6, 0, 0)
	places["square"] = Vector3(-0.8, 0, 0)
	places["steps"] = Vector3(6.6, 0, 0)
	places["rise"] = Vector3(9.3, 0.75, 0)
	places["chapel"] = Vector3(12.2, RAISED, 0)
	for side: String in ["s_", "n_"]:
		for pair: Array in [
			["home", "lane_w"], ["home", "lane_e"], ["home", "bank_m"], ["lane_w", "bank_w"], ["lane_e", "high_foot"], ["lane_e", "bank_e"],
			["bank_w", "bank_m"], ["bank_m", "bank_f"], ["bank_f", "bank_e"], ["bank_e", "high_foot"],
			["bank_w", "top_w"], ["top_w", "in_w"], ["bank_m", "top_m"], ["top_m", "in_m"], ["bank_f", "water"], ["water", "in_f"],
			["high_foot", "high_half"], ["high_half", "high"], ["high", "porch"],
			["in_w", "in_m"], ["in_m", "in_f"],
		]:
			links.append([side + pair[0], side + pair[1]])
		links.append_array([[side + "in_w", "market"], [side + "in_m", "square"], [side + "in_f", "steps"], [side + "porch", "chapel"], [side + "in_f", "square"]])
	links.append_array([["square", "steps"], ["steps", "rise"], ["rise", "chapel"]])
	var west := [Vector3(WEST_BRIDGE, 0, 12.2), Vector3(-11.6, 0, 0), Vector3(WEST_BRIDGE, 0, -12.2)]
	var east := [Vector3(FORD, 0, 11.4), Vector3(5.8, 0, 0), Vector3(FORD, 0, -11.4)]
	lanes = [west, east, east.map(_across), west.map(_across)]
	holds = [Vector3(2.4, 0, 11.4), Vector3(2.4, 0, -11.4)]


func _light() -> void:
	_sky("res://shaders/dusk_sky.gdshader", {"sun_way": SUN})
	_air(Color("4A3468"), Color("A79BD6"), 0.70, Color("6D4C82"), 0.0045)
	_sun(SUN, Color("FF9C86"), 0.52, 58.0).shadow_opacity = 0.86


func _build() -> void:
	_ground()
	for s: float in [1.0, -1.0]:
		_canal(s)
		_arch_bridge(WEST_BRIDGE, s)
		_arch_bridge(MID_BRIDGE, s)
		_chapel_bridge(s)
		_blocks(s)
		_bank(s)
		_square_side(s)
	_tower()
	_chapel()
	_edges()
	_skyline()
	for spot: Array in [
		[Vector3(-8.7, 3.1, 11.6), 2.2, 9.5], [Vector3(-8.7, 3.1, -11.6), 2.2, 9.5], [Vector3(3.0, 3.1, 3.9), 2.2, 9.5], [Vector3(3.0, 3.1, -3.9), 2.2, 9.5],
		[Vector3(9.0, 3.1, 14.8), 2.0, 9.0], [Vector3(9.0, 3.1, -14.8), 2.0, 9.0], [Vector3(-14.6, 3.0, 0), 2.0, 8.5], [Vector3(15.6, 3.8, 0), 2.4, 9.0],
	]:
		_lamp(spot[0], Color("FFB45E"), spot[1], spot[2])


func _dress(made: Dictionary) -> void:
	var wet := ShaderMaterial.new()
	wet.shader = load("res://shaders/canal_water.gdshader")
	made["water"].material_override = wet


# --- Ground and water ---------------------------------------------------------------------------

func _slab(x0: float, z0: float, x1: float, z1: float) -> void:
	_block(Vector3(x0, -2.4, minf(z0, z1)), Vector3(x1, 0, maxf(z0, z1)))


func _paving(x0: float, z0: float, x1: float, z1: float, seed_value: int) -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	var low := minf(z0, z1)
	var high := maxf(z0, z1)
	_flat(x0, low, x1, high, 0.0, PAVE)
	var row := 0
	var z := low
	while z < high - 0.05:
		var next := minf(z + 1.1, high)
		var x := x0 + (0.8 if row % 2 else 0.0)
		var k := 0
		while x < x1 - 0.05:
			var end := minf(x + 1.6, x1)
			if (k * 5 + row * 3 + seed_value) % 4 == 0:
				_flat(x + 0.03, z + 0.03, end - 0.03, next - 0.03, 0.005, PAVE_B)
			elif (k * 7 + row * 5 + seed_value) % 11 == 0:
				_flat(x + 0.03, z + 0.03, end - 0.03, next - 0.03, 0.005, PAVE.lightened(0.06))
			x = end
			k += 1
		z = next
		row += 1
	_kit.ground_shade = true


func _ground() -> void:
	_block(Vector3(WEST - 1, -3, -END - 1), Vector3(EAST + 1, BED, END + 1))
	# The square between the canals, with the wading steps cut out of its edges.
	_slab(WEST, -NEAR + 1.1, EAST, NEAR - 1.1)
	_paving(WEST, -NEAR + 1.1, EAST, NEAR - 1.1, 1)
	for s: float in [1.0, -1.0]:
		for part: Array in [[WEST, FORD - FORD_HALF], [FORD + FORD_HALF, EAST]]:
			_slab(part[0], s * (NEAR - 1.1), part[1], s * NEAR)
			_paving(part[0], s * (NEAR - 1.1), part[1], s * NEAR, 2)
			_slab(part[0], s * FAR, part[1], s * (FAR + 1.1))
			_paving(part[0], s * FAR, part[1], s * (FAR + 1.1), 3)
		_slab(WEST, s * (FAR + 1.1), EAST, s * END)
		_paving(WEST, s * (FAR + 1.1), EAST, s * END, 4)
	# A pale star set into the middle of the square.
	_kit.batch = "floor"
	_kit.ground_shade = false
	for i in 16:
		var a := TAU * i / 16.0
		var b := TAU * (i + 1) / 16.0
		var reach := 2.6 if i % 2 else 1.5
		var other := 1.5 if i % 2 else 2.6
		_kit._tri(Vector3(-0.8, 0.010, 0), Vector3(-0.8 + cos(a) * reach, 0.010, sin(a) * reach), Vector3(-0.8 + cos(b) * other, 0.010, sin(b) * other), Vector3.UP, PAVE_EDGE if i % 2 else BRICK)
	_kit.ground_shade = true


func _canal(s: float) -> void:
	_kit.batch = "water"
	_kit.ground_shade = false
	_flat(WEST - 1.5, minf(s * NEAR, s * FAR), EAST + 1.5, maxf(s * NEAR, s * FAR), TIDE, Color.WHITE)
	for edge: Array in [[NEAR, 1.0, NEAR - 1.7], [FAR, -1.0, FAR + 1.7]]:
		var z: float = s * edge[0]
		var out := Vector3(0, 0, s * edge[1])
		# Quay walls: wet band, brick, pale coping.
		_kit.batch = "main"
		for part: Array in [[WEST, FORD - FORD_HALF], [FORD + FORD_HALF, EAST]]:
			_kit.quad(Vector3(part[0], BED, z), Vector3(part[1], BED, z), Vector3(part[1], 0, z), Vector3(part[0], 0, z), out, WET)
			_kit.box(Vector3((part[0] + part[1]) * 0.5, -0.24, z), Vector3(part[1] - part[0], 0.32, 0.06), BRICK, Basis.IDENTITY, 0.0)
			_kit.box(Vector3((part[0] + part[1]) * 0.5, -0.04, z - out.z * 0.12), Vector3(part[1] - part[0], 0.12, 0.42), PAVE_EDGE, Basis.IDENTITY, 0.0)
		# Wading steps.
		var top: float = s * (edge[2] + (0.6 if edge[1] > 0.0 else -0.6))
		var foot: float = z + out.z * 0.55
		_hull(PackedVector3Array([
			Vector3(FORD - FORD_HALF, 0, top), Vector3(FORD + FORD_HALF, 0, top), Vector3(FORD - FORD_HALF, BED, foot), Vector3(FORD + FORD_HALF, BED, foot),
			Vector3(FORD - FORD_HALF, BED - 0.4, top), Vector3(FORD + FORD_HALF, BED - 0.4, top),
			# A lip laid a finger over the paving hides the seam, so nobody snags on it.
			Vector3(FORD - FORD_HALF, 0.05, top - out.z * 0.04), Vector3(FORD + FORD_HALF, 0.05, top - out.z * 0.04), Vector3(FORD - FORD_HALF, 0.0, top - out.z * 0.9), Vector3(FORD + FORD_HALF, 0.0, top - out.z * 0.9)]))
		for i in 6:
			var t := (i + 0.5) / 6.0
			var at := lerpf(top, foot, t)
			_kit.box(Vector3(FORD, lerpf(0.0, BED, t) - 0.13, at), Vector3(FORD_HALF * 2, 0.30, absf(foot - top) / 6.0 + 0.02), STONE if i % 2 else STONE_DIM, Basis.IDENTITY, 0.0)
		for e: float in [-1.0, 1.0]:
			var x := FORD + e * FORD_HALF
			_kit.quad(Vector3(x, BED, top), Vector3(x, BED, z), Vector3(x, 0, z), Vector3(x, 0, top), Vector3(-e, 0, 0), WET)
	_kit.batch = "floor"
	_flat(WEST - 1, minf(s * NEAR, s * FAR), EAST + 1, maxf(s * NEAR, s * FAR), BED + 0.001, WET.darkened(0.3))
	_kit.ground_shade = true
	# Balustrades along the water, open at bridges and steps.
	var runs_near := [[WEST, WEST_BRIDGE - HALF - 0.1], [WEST_BRIDGE + HALF + 0.1, MID_BRIDGE - HALF - 0.1], [MID_BRIDGE + HALF + 0.1, FORD - FORD_HALF - 0.1], [FORD + FORD_HALF + 0.1, 8.7]]
	var runs_far := [[WEST, WEST_BRIDGE - HALF - 0.1], [WEST_BRIDGE + HALF + 0.1, MID_BRIDGE - HALF - 0.1], [MID_BRIDGE + HALF + 0.1, FORD - FORD_HALF - 0.1], [FORD + FORD_HALF + 0.1, CHAPEL_X - HALF - 0.1]]
	for run: Array in runs_near:
		_balustrade(Vector3(run[0], 0, s * (NEAR - 0.2)), Vector3(run[1], 0, s * (NEAR - 0.2)))
	for run: Array in runs_far:
		_balustrade(Vector3(run[0], 0, s * (FAR + 0.2)), Vector3(run[1], 0, s * (FAR + 0.2)))
	_gondola(Vector3(-6.6, TIDE, s * (NEAR + 0.68)), 0.0, PLUM)
	_gondola(Vector3(1.0, TIDE, s * (FAR - 0.68)), 0.0, SHUTTER)
	for x: float in [-9.3, -4.0, 4.05, 8.8]:
		_mooring(Vector3(x, BED, s * 8.75))


## Turned stone posts between a plinth and a broad rail. Solid, waist high.
func _balustrade(a: Vector3, b: Vector3) -> void:
	var along := b - a
	if along.length() < 0.4:
		return
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var flat := Vector3(along.x, 0, along.z).length()
	var lean := turn * Basis(Vector3.BACK, atan2(along.y, flat))
	var mid := (a + b) * 0.5
	_solid(mid + Vector3.UP * 0.48, Vector3(along.length(), 0.96, 0.26), lean)
	_kit.batch = "main"
	_kit.box(mid + Vector3.UP * 0.09, Vector3(along.length(), 0.18, 0.30), STONE_DIM, lean, 0.0)
	_kit.box(mid + Vector3.UP * 0.90, Vector3(along.length() + 0.02, 0.14, 0.34), STONE, lean, 0.03)
	var count := maxi(2, roundi(along.length() / 0.42))
	for i in count:
		var at := a.lerp(b, (i + 0.5) / count)
		if i % 6 == 0:
			_kit.box(at + Vector3.UP * 0.5, Vector3(0.26, 0.72, 0.27), STONE_DIM, turn, 0.0)
		else:
			_kit.tube(at + Vector3.UP * 0.17, at + Vector3.UP * 0.42, 0.055, STONE, 6, 0.10, false)
			_kit.tube(at + Vector3.UP * 0.42, at + Vector3.UP * 0.84, 0.10, STONE, 6, 0.05, false)


func _mooring(at: Vector3) -> void:
	_kit.batch = "main"
	_pillar(at, 0.12, 2.7)
	for k in 9:
		_kit.tube(at + Vector3.UP * k * 0.28, at + Vector3.UP * (k + 1) * 0.28, 0.10, CREAM if k % 2 else SHUTTER, 8, -1.0, false)
	_kit.tube(at + Vector3.UP * 2.52, at + Vector3.UP * 2.72, 0.14, GOLD, 8, 0.03)


func _gondola(at: Vector3, turn: float, tint: Color) -> void:
	var spin := Basis(Vector3.UP, turn)
	_solid(at + Vector3.UP * 0.12, Vector3(4.6, 0.85, 1.32), spin)
	_kit.batch = "props"
	const N := 12
	for i in N:
		var t0 := float(i) / N * 2.0 - 1.0
		var t1 := float(i + 1) / N * 2.0 - 1.0
		var w0 := 0.52 * sqrt(maxf(0.0, 1.0 - t0 * t0 * 0.96))
		var w1 := 0.52 * sqrt(maxf(0.0, 1.0 - t1 * t1 * 0.96))
		var y0 := 0.34 + 0.85 * pow(absf(t0), 3.2)
		var y1 := 0.34 + 0.85 * pow(absf(t1), 3.2)
		for e: float in [-1.0, 1.0]:
			var a := at + spin * Vector3(t0 * 2.7, y0, e * w0)
			var b := at + spin * Vector3(t1 * 2.7, y1, e * w1)
			var c := at + spin * Vector3(t1 * 2.4, y1 - 0.62, e * w1 * 0.5)
			var d := at + spin * Vector3(t0 * 2.4, y0 - 0.62, e * w0 * 0.5)
			_kit.quad(a, b, c, d, spin * Vector3(0, -0.3, e), BLACK)
			_kit.quad(a, b, at + spin * Vector3(t1 * 2.6, y1, e * w1 * 0.72), at + spin * Vector3(t0 * 2.6, y0, e * w0 * 0.72), Vector3.UP, GOLD)
		_kit.quad(at + spin * Vector3(t0 * 2.6, y0 - 0.10, -w0 * 0.72), at + spin * Vector3(t1 * 2.6, y1 - 0.10, -w1 * 0.72), at + spin * Vector3(t1 * 2.6, y1 - 0.10, w1 * 0.72), at + spin * Vector3(t0 * 2.6, y0 - 0.10, w0 * 0.72), Vector3.UP, WOOD)
	_kit.box(at + spin * Vector3(-0.5, 0.44, 0), Vector3(0.7, 0.26, 0.62), tint, spin, 0.06)
	_kit.box(at + spin * Vector3(-0.86, 0.66, 0), Vector3(0.14, 0.52, 0.66), tint.darkened(0.12), spin, 0.05)
	_kit.box(at + spin * Vector3(2.62, 1.10, 0), Vector3(0.10, 0.62, 0.05), STONE, spin, 0.0)
	_kit.box(at + spin * Vector3(2.72, 1.32, 0), Vector3(0.26, 0.10, 0.05), STONE, spin, 0.0)


# --- Bridges ---------------------------------------------------------------------------------------

## Height of an arched bridge at this distance along it from the crown.
static func _hump(z: float) -> float:
	var t := clampf(absf(z) / REACH, 0.0, 1.0)
	return CROWN * (1.0 - t * t * (1.35 - 0.35 * t * t))


func _arch_bridge(x: float, s: float) -> void:
	var centre := s * (NEAR + FAR) * 0.5
	const N := 12
	_kit.batch = "main"
	_kit.ground_shade = false
	for i in N:
		var a := -REACH + REACH * 2.0 * i / N
		var b := -REACH + REACH * 2.0 * (i + 1) / N
		var ya := _hump(a)
		var yb := _hump(b)
		var over := absf((a + b) * 0.5) < 2.0
		var under_a := _soffit(a) if over else -0.3
		var under_b := _soffit(b) if over else -0.3
		_hull(PackedVector3Array([
			Vector3(x - HALF, ya, centre + a), Vector3(x + HALF, ya, centre + a), Vector3(x - HALF, yb, centre + b), Vector3(x + HALF, yb, centre + b),
			Vector3(x - HALF, minf(under_a, ya - 0.05), centre + a), Vector3(x + HALF, minf(under_a, ya - 0.05), centre + a), Vector3(x - HALF, minf(under_b, yb - 0.05), centre + b), Vector3(x + HALF, minf(under_b, yb - 0.05), centre + b)]))
		# Shallow treads with a pale nosing, laid on the curve.
		var tint := PAVE if i % 2 else PAVE_B
		_kit.quad(Vector3(x - HALF, ya + 0.005, centre + a), Vector3(x + HALF, ya + 0.005, centre + a), Vector3(x + HALF, yb + 0.005, centre + b), Vector3(x - HALF, yb + 0.005, centre + b), Vector3.UP, tint)
		if absf(a) > 0.1:
			_kit.box(Vector3(x, ya + 0.008, centre + a), Vector3(HALF * 2 - 0.5, 0.03, 0.10), PAVE_EDGE, Basis.IDENTITY, 0.0)
		for e: float in [-1.0, 1.0]:
			var side := x + e * HALF
			_kit.quad(Vector3(side, under_a, centre + a), Vector3(side, under_b, centre + b), Vector3(side, yb, centre + b), Vector3(side, ya, centre + a), Vector3(e, 0, 0), BRICK if i % 2 else BRICK_LIT)
			if over:
				_kit.quad(Vector3(side + e * 0.05, under_a, centre + a), Vector3(side + e * 0.05, under_b, centre + b), Vector3(side + e * 0.05, under_b + 0.24, centre + b), Vector3(side + e * 0.05, under_a + 0.24, centre + a), Vector3(e, 0, 0), STONE)
		if over:
			_kit.quad(Vector3(x - HALF, under_a, centre + a), Vector3(x + HALF, under_a, centre + a), Vector3(x + HALF, under_b, centre + b), Vector3(x - HALF, under_b, centre + b), Vector3.DOWN, STONE_DARK)
	_kit.ground_shade = true
	for e: float in [-1.0, 1.0]:
		for i in 4:
			var a := -REACH + 0.25 + i * (REACH * 2.0 - 0.5) / 4.0
			var b := a + (REACH * 2.0 - 0.5) / 4.0
			_balustrade(Vector3(x + e * (HALF - 0.12), _hump(a) - 0.02, centre + a), Vector3(x + e * (HALF - 0.12), _hump(b) - 0.02, centre + b))
		for end: float in [-1.0, 1.0]:
			var post := Vector3(x + e * (HALF - 0.12), 0, centre + end * (REACH - 0.15))
			_kit.batch = "main"
			_block(post - Vector3(0.2, 0, 0.2), post + Vector3(0.2, 1.3, 0.2))
			_kit.box(post + Vector3.UP * 0.62, Vector3(0.40, 1.24, 0.40), STONE, Basis.IDENTITY, 0.04)
			_kit.tube(post + Vector3.UP * 1.24, post + Vector3.UP * 1.62, 0.20, STONE, 10, 0.06)


static func _soffit(z: float) -> float:
	var t := clampf(absf(z) / 2.05, 0.0, 1.0)
	return -0.75 + (CROWN - 0.30 + 0.75) * sqrt(1.0 - t * t)


func _chapel_bridge(s: float) -> void:
	# From the bank up to terrace height, then level over the water.
	var foot := Vector3(CHAPEL_X, 0, s * 12.8)
	var top := Vector3(CHAPEL_X, RAISED, s * 9.6)
	_wedge(foot, top, Vector3(HALF, 0, 0))
	_block(Vector3(CHAPEL_X - HALF, RAISED - 0.35, s * 4.0), Vector3(CHAPEL_X + HALF, RAISED, s * 9.6))
	_kit.batch = "main"
	_kit.ground_shade = false
	const COUNT := 9
	for i in COUNT:
		var t := (i + 0.5) / COUNT
		_kit.box(Vector3(CHAPEL_X, lerpf(0, RAISED, t) - 0.10, lerpf(foot.z, top.z, t)), Vector3(HALF * 2, 0.32, 3.2 / COUNT + 0.02), STONE if i % 2 else STONE_DIM, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(CHAPEL_X, RAISED - 0.16, s * 6.8), Vector3(HALF * 2, 0.33, 5.62), STONE_DIM, Basis.IDENTITY, 0.0)
	for i in 5:
		_flat_on(CHAPEL_X - HALF + 0.05, s * (4.1 + i * 1.1), CHAPEL_X + HALF - 0.05, s * (5.16 + i * 1.1), RAISED + 0.007, PAVE if i % 2 else PAVE_B)
	for e: float in [-1.0, 1.0]:
		var x := CHAPEL_X + e * HALF
		_kit.quad(Vector3(x, 0, foot.z), Vector3(x, 0, top.z), Vector3(x, RAISED, top.z), Vector3(x, 0.02, foot.z), Vector3(e, 0, 0), BRICK)
		_balustrade(Vector3(x - e * 0.12, -0.02, foot.z - s * 0.2), Vector3(x - e * 0.12, RAISED - 0.02, top.z))
		_balustrade(Vector3(x - e * 0.12, RAISED, s * 9.6), Vector3(x - e * 0.12, RAISED, s * 4.5))
		_kit.batch = "main"
		_kit.box(Vector3(x, RAISED - 0.36, s * 7.2), Vector3(0.10, 0.16, 4.4), STONE, Basis.IDENTITY, 0.0)
	_kit.ground_shade = true


func _flat_on(x0: float, z0: float, x1: float, z1: float, y: float, tint: Color) -> void:
	_kit.batch = "floor"
	_flat(x0, minf(z0, z1), x1, maxf(z0, z1), y, tint)
	_kit.batch = "main"


# --- Houses ------------------------------------------------------------------------------------------

## A drawn house front between two ground points: door bays, shuttered windows, cornice.
func _front(a: Vector3, b: Vector3, out: Vector3, tall: float, tint: Color, seed_value: int, ground_floor := true) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	var long := a.distance_to(b)
	var turn := Basis(Vector3.UP.cross(out), Vector3.UP, out)
	var mid := (a + b) * 0.5
	_kit.batch = "main"
	_kit.quad(a, b, b + Vector3.UP * tall, a + Vector3.UP * tall, out, tint)
	_kit.box(mid + out * 0.05 + Vector3.UP * 0.35, Vector3(long, 0.70, 0.12), STONE_DARK, turn, 0.0)
	_kit.box(mid + out * 0.10 + Vector3.UP * (tall - 0.12), Vector3(long + 0.1, 0.24, 0.30), STONE, turn, 0.0)
	var bays := maxi(1, int(long / 1.9))
	var floors := maxi(1, int((tall - 0.4) / 2.5))
	for f in floors:
		var y := 1.55 + f * 2.45
		if f > 0:
			_kit.box(mid + out * 0.04 + Vector3.UP * (y - 1.22), Vector3(long, 0.12, 0.10), tint.lightened(0.14), turn, 0.0)
		for i in bays:
			var at := a.lerp(b, (i + 0.5) / bays) + Vector3.UP * y
			var lit := dice.randf() < 0.62
			var blind := SHUTTER if seed_value % 2 else SHUTTER_B
			if f == 0 and ground_floor and dice.randf() < 0.34:
				# A door under a round head.
				_kit.box(at + out * 0.05 - Vector3.UP * 0.42, Vector3(1.10, 2.26, 0.10), STONE, turn, 0.0)
				_kit.box(at + out * 0.09 - Vector3.UP * 0.50, Vector3(0.84, 2.06, 0.08), blind, turn, 0.0)
				_kit.tube(at + out * 0.0 + Vector3.UP * 0.68, at + out * 0.10 + Vector3.UP * 0.68, 0.55, STONE, 14)
				_kit.batch = "glow"
				_kit.tube(at + out * 0.05 + Vector3.UP * 0.68, at + out * 0.115 + Vector3.UP * 0.68, 0.40, WINDOW, 14)
				_kit.batch = "main"
				continue
			_kit.box(at + out * 0.04, Vector3(0.98, 1.46, 0.08), STONE, turn, 0.0)
			_kit.batch = "glow"
			_kit.box(at + out * 0.075, Vector3(0.76, 1.24, 0.04), WINDOW.lerp(Color("FF8E4A"), dice.randf() * 0.4) if lit else WINDOW_OFF, turn, 0.0)
			_kit.batch = "main"
			_kit.box(at + out * 0.10, Vector3(0.05, 1.24, 0.03), STONE_DARK, turn, 0.0)
			_kit.box(at + out * 0.10 + Vector3.UP * 0.15, Vector3(0.76, 0.05, 0.03), STONE_DARK, turn, 0.0)
			for e: float in [-1.0, 1.0]:
				_kit.box(at + out * 0.09 + turn * Vector3(e * 0.66, 0, 0), Vector3(0.36, 1.36, 0.07), blind, turn, 0.0)
				for k in 4:
					_kit.box(at + out * 0.13 + turn * Vector3(e * 0.66, 0.48 - k * 0.32, 0), Vector3(0.28, 0.05, 0.02), blind.darkened(0.25), turn, 0.0)
			_kit.box(at + out * 0.14 - Vector3.UP * 0.78, Vector3(1.1, 0.10, 0.24), STONE, turn, 0.0)
			if f > 0 and dice.randf() < 0.4:
				_kit.box(at + out * 0.22 - Vector3.UP * 0.62, Vector3(0.9, 0.22, 0.24), WOOD, turn, 0.0)
				for k in 5:
					_kit.box(at + out * 0.24 + turn * Vector3(-0.34 + k * 0.17, -0.43, 0), Vector3(0.17, 0.20, 0.20), [LEAF, ROSE, LEAF, GOLD, LEAF][k], turn * Basis(Vector3.UP, k), 0.03)


## A hipped tile roof over a rectangle.
func _tiles(low: Vector3, high: Vector3, rise: float, tint: Color) -> void:
	_kit.batch = "main"
	_kit.ground_shade = false
	var y := low.y
	var x0 := low.x - 0.35
	var x1 := high.x + 0.35
	var z0 := low.z - 0.35
	var z1 := high.z + 0.35
	var along_x := (x1 - x0) > (z1 - z0)
	var inset := minf(x1 - x0, z1 - z0) * 0.5
	var ridge_a := Vector3(x0 + inset, y + rise, (z0 + z1) * 0.5) if along_x else Vector3((x0 + x1) * 0.5, y + rise, z0 + inset)
	var ridge_b := Vector3(x1 - inset, y + rise, (z0 + z1) * 0.5) if along_x else Vector3((x0 + x1) * 0.5, y + rise, z1 - inset)
	var c := [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]
	if along_x:
		_kit.quad(c[0], c[1], ridge_b, ridge_a, Vector3(0, 1, -1), tint)
		_kit.quad(c[3], c[2], ridge_b, ridge_a, Vector3(0, 1, 1), tint)
		_kit._tri(c[0], c[3], ridge_a, Vector3(-1, 1, 0), tint.darkened(0.10))
		_kit._tri(c[1], c[2], ridge_b, Vector3(1, 1, 0), tint.darkened(0.10))
	else:
		_kit.quad(c[0], c[3], ridge_b, ridge_a, Vector3(-1, 1, 0), tint)
		_kit.quad(c[1], c[2], ridge_b, ridge_a, Vector3(1, 1, 0), tint)
		_kit._tri(c[0], c[1], ridge_a, Vector3(0, 1, -1), tint.darkened(0.10))
		_kit._tri(c[3], c[2], ridge_b, Vector3(0, 1, 1), tint.darkened(0.10))
	_kit.quad(c[0], c[1], c[2], c[3], Vector3.DOWN, WOOD)
	# Ribs of rounded tile down the long slopes.
	var long := (x1 - x0) if along_x else (z1 - z0)
	var n := int(long / 0.62)
	for i in n:
		var t := (i + 0.5) / n
		for e: float in [-1.0, 1.0]:
			var foot := Vector3(lerpf(x0, x1, t), y + 0.02, z0 if e < 0.0 else z1) if along_x else Vector3(x0 if e < 0.0 else x1, y + 0.02, lerpf(z0, z1, t))
			var cut := minf(1.0, minf(t, 1.0 - t) * long / inset)
			var head := Vector3(foot.x, y + rise * cut + 0.02, lerpf(foot.z, (z0 + z1) * 0.5, cut)) if along_x else Vector3(lerpf(foot.x, (x0 + x1) * 0.5, cut), y + rise * cut + 0.02, foot.z)
			_kit.tube(foot, head, 0.075, tint.lightened(0.07) if i % 2 else tint.darkened(0.08), 4, -1.0, false)
	_kit.tube(ridge_a, ridge_b, 0.12, tint.darkened(0.2), 6)
	_kit.ground_shade = true


func _house(low: Vector3, high: Vector3, tint: Color, seed_value: int, rise := 1.5) -> void:
	_block(low, high)
	_front(Vector3(low.x, 0, high.z), Vector3(high.x, 0, high.z), Vector3.BACK, high.y, tint, seed_value)
	_front(Vector3(low.x, 0, low.z), Vector3(high.x, 0, low.z), Vector3.FORWARD, high.y, tint, seed_value + 1)
	_front(Vector3(low.x, 0, low.z), Vector3(low.x, 0, high.z), Vector3.LEFT, high.y, tint, seed_value + 2)
	_front(Vector3(high.x, 0, low.z), Vector3(high.x, 0, high.z), Vector3.RIGHT, high.y, tint, seed_value + 3)
	_tiles(Vector3(low.x, high.y, low.z), high, rise, ROOF if seed_value % 2 else ROOF_DARK)


func _blocks(s: float) -> void:
	# Two houses screen each start and leave three lanes to the water.
	for spec: Array in [[Vector3(-9.0, 0, 13.3), Vector3(-3.0, 5.2, 15.8), OCHRE, 11], [Vector3(1.4, 0, 13.3), Vector3(8.2, 5.2, 15.8), ROSE, 24]]:
		var low: Vector3 = spec[0]
		var high: Vector3 = spec[1]
		if s < 0.0:
			_house(Vector3(low.x, 0, -high.z), Vector3(high.x, high.y, -low.z), spec[2], spec[3])
		else:
			_house(low, high, spec[2], spec[3])
	# Team banners on the start side of each house.
	var mark := BLUE if s > 0.0 else ORANGE
	_kit.batch = "main"
	for x: float in [-6.0, 4.8]:
		_kit.box(Vector3(x, 3.3, s * 15.98), Vector3(0.9, 2.5, 0.05), mark.darkened(0.28), Basis.IDENTITY, 0.0)
		_kit.box(Vector3(x, 3.4, s * 16.01), Vector3(0.34, 0.34, 0.04), CREAM, Basis(Vector3.BACK, 0.785), 0.0)
		_kit.tube(Vector3(x - 0.6, 4.58, s * 15.98), Vector3(x + 0.6, 4.58, s * 15.98), 0.04, GOLD, 6)


func _bank(s: float) -> void:
	_street_lamp(Vector3(-8.7, 0, s * 11.0))
	_street_lamp(Vector3(9.0, 0, s * 15.0))
	# Barrels, crates and a flower cart, close to walls so the lanes stay clear.
	_crate(Vector3(-15.6, 0, s * 14.2), 1.1, 0.1)
	_crate(Vector3(-15.7, 0, s * 12.9), 0.9, -0.2)
	_crate(Vector3(-15.65, 1.1, s * 14.2), 0.7, 0.4)
	_barrel(Vector3(-14.6, 0, s * 18.9))
	_barrel(Vector3(-13.7, 0, s * 19.2))
	_barrel(Vector3(10.4, 0, s * 19.2))
	_cart(Vector3(-5.8, 0, s * 10.2), 0.0)
	_cart(Vector3(15.4, 0, s * 17.8), 1.4)
	_well(Vector3(-14.1, 0, s * 10.9))


func _street_lamp(at: Vector3) -> void:
	_pillar(at, 0.20, 3.4)
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.30, 0.24, BLACK, 8, 0.18)
	_kit.tube(at + Vector3.UP * 0.3, at + Vector3.UP * 2.75, 0.07, BLACK, 8, 0.05)
	_kit.tube(at + Vector3.UP * 2.70, at + Vector3.UP * 2.80, 0.17, BLACK, 6)
	_kit.tube(at + Vector3.UP * 3.24, at + Vector3.UP * 3.50, 0.27, BLACK, 6, 0.05)
	_kit.batch = "glow"
	_kit.tube(at + Vector3.UP * 2.80, at + Vector3.UP * 3.24, 0.15, LAMP, 6, 0.23)


func _crate(at: Vector3, size: float, turn: float) -> void:
	var spin := Basis(Vector3.UP, turn)
	_solid(at + Vector3.UP * size * 0.5, Vector3.ONE * size, spin)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * size * 0.5, Vector3.ONE * size * 0.94, WOOD_LIT, spin, 0.0)
	for e: float in [-0.44, 0.44]:
		_kit.box(at + Vector3.UP * size * 0.5 + spin * Vector3(e * size, 0, 0), Vector3(size * 0.13, size, size), WOOD, spin, 0.0)
		_kit.box(at + Vector3.UP * (0.5 + e) * size, Vector3(size, size * 0.12, size), WOOD, spin, 0.0)


func _barrel(at: Vector3) -> void:
	_pillar(at, 0.40, 1.05)
	_kit.batch = "props"
	_kit.tube(at, at + Vector3.UP * 0.52, 0.31, WOOD_LIT, 12, 0.40)
	_kit.tube(at + Vector3.UP * 0.52, at + Vector3.UP * 1.05, 0.40, WOOD_LIT, 12, 0.31)
	for y: float in [0.16, 0.42, 0.66, 0.90]:
		_kit.tube(at + Vector3.UP * (y - 0.03), at + Vector3.UP * (y + 0.03), 0.40 if y > 0.3 and y < 0.8 else 0.37, BLACK, 12)


func _cart(at: Vector3, turn: float) -> void:
	var spin := Basis(Vector3.UP, turn)
	_solid(at + Vector3.UP * 0.62, Vector3(2.0, 1.24, 1.0), spin)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.58, Vector3(2.0, 0.34, 0.96), SHUTTER, spin, 0.03)
	for e: float in [-0.5, 0.5]:
		_kit.tube(at + spin * Vector3(0.3, 0.36, e - 0.04), at + spin * Vector3(0.3, 0.36, e + 0.04), 0.36, WOOD, 14)
		_kit.tube(at + spin * Vector3(0.3, 0.36, e - 0.06), at + spin * Vector3(0.3, 0.36, e + 0.06), 0.10, GOLD, 8)
		_kit.box(at + spin * Vector3(-0.8, 0.22, e * 0.8), Vector3(0.1, 0.44, 0.1), WOOD, spin, 0.0)
	for i in 18:
		var spot := spin * Vector3(-0.8 + (i % 6) * 0.32, 0.92 + 0.10 * ((i * 5) % 3), -0.3 + int(i / 6.0) * 0.3)
		_kit.box(at + spot, Vector3(0.30, 0.34, 0.28), [ROSE, LEAF, GOLD, LEAF, CREAM, PLUM, LEAF][(i * 3) % 7], spin * Basis(Vector3.UP, i * 0.7), 0.06)


func _well(at: Vector3) -> void:
	_pillar(at, 0.85, 1.0)
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.16, 1.0, STONE_DIM, 8)
	_kit.tube(at + Vector3.UP * 0.16, at + Vector3.UP * 0.88, 0.70, STONE, 8, 0.80)
	_kit.tube(at + Vector3.UP * 0.86, at + Vector3.UP * 1.0, 0.92, STONE_DIM, 8)
	_kit.tube(at + Vector3.UP * 1.0, at + Vector3.UP * 1.01, 0.62, BLACK, 12)


# --- The square ---------------------------------------------------------------------------------------

func _square_side(s: float) -> void:
	_street_lamp(Vector3(3.0, 0, s * 4.3))
	# Market stalls on the west side.
	_stall(Vector3(-15.2, 0, s * 3.2), ROSE)
	_stall(Vector3(-7.9, 0, s * 3.4), SHUTTER)
	# Cafe tables by the tower and a flower bed by the chapel steps.
	_table(Vector3(-3.0, 0, s * 3.9), GOLD)
	_table(Vector3(1.5, 0, s * 4.1), ROSE)
	_bed(Vector3(8.3, 0, s * 3.6))
	# Festival bulbs from the tower to both sides of the square.
	_bulbs(TOWER + Vector3(0, 6.4, s * 1.7), Vector3(-6.2, 4.8, s * 13.3))
	_bulbs(TOWER + Vector3(1.7, 6.4, s * 0.8), Vector3(16.35, 6.3, s * 4.35))
	_bulbs(TOWER + Vector3(-1.7, 6.4, s * 0.8), Vector3(WEST + 0.2, 5.0, s * 3.6))


func _bulbs(a: Vector3, b: Vector3) -> void:
	var n := maxi(6, int(a.distance_to(b) / 0.85))
	var last := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var at := a.lerp(b, t) - Vector3.UP * sin(t * PI) * a.distance_to(b) * 0.09
		_kit.batch = "main"
		_kit.tube(last, at, 0.018, BLACK, 3, -1.0, false)
		if i < n:
			_kit.batch = "glow"
			_kit.tube(at - Vector3.UP * 0.20, at - Vector3.UP * 0.03, 0.085, [LAMP, Color("FF8E6A"), Color("FFE3A0")][i % 3], 6, 0.045)
		last = at
	_kit.batch = "main"


func _stall(at: Vector3, tint: Color) -> void:
	_block(at - Vector3(1.05, 0, 0.55), at + Vector3(1.05, 1.02, 0.55))
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.48, Vector3(2.1, 0.96, 1.1), WOOD_LIT, Basis.IDENTITY, 0.03)
	for k in 7:
		_kit.box(at + Vector3(-0.9 + k * 0.3, 0.48, 0), Vector3(0.05, 0.98, 1.13), WOOD, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * 1.0, Vector3(2.2, 0.07, 1.2), WOOD, Basis.IDENTITY, 0.0)
	for i in 10:
		_kit.box(at + Vector3(-0.8 + (i % 5) * 0.4, 1.12, -0.25 + int(i / 5.0) * 0.5), Vector3(0.32, 0.20, 0.36), [GOLD, ROSE, LEAF, CREAM, PLUM][(i * 2) % 5], Basis.IDENTITY, 0.05)
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.55, 0.55]:
			_kit.tube(at + Vector3(x, 0.9, z), at + Vector3(x, 2.45, z), 0.035, WOOD, 5)
	for k in 7:
		var x0 := -1.2 + k * 0.343
		var shade := tint if k % 2 else CREAM
		for e: float in [-1.0, 1.0]:
			_kit.quad(at + Vector3(x0, 2.85, 0), at + Vector3(x0 + 0.343, 2.85, 0), at + Vector3(x0 + 0.343, 2.38, e * 0.85), at + Vector3(x0, 2.38, e * 0.85), Vector3(0, 1, e * 0.5), shade)
			_kit.quad(at + Vector3(x0, 2.83, 0), at + Vector3(x0 + 0.343, 2.83, 0), at + Vector3(x0 + 0.343, 2.36, e * 0.85), at + Vector3(x0, 2.36, e * 0.85), Vector3(0, -1, -e * 0.5), shade.darkened(0.3))
			_kit.quad(at + Vector3(x0, 2.38, e * 0.85), at + Vector3(x0 + 0.343, 2.38, e * 0.85), at + Vector3(x0 + 0.343, 2.16, e * 0.86), at + Vector3(x0, 2.16, e * 0.86), Vector3(0, 0, e), shade)
	_kit.batch = "glow"
	_kit.tube(at + Vector3.UP * 2.35, at + Vector3.UP * 2.55, 0.10, LAMP, 6)


func _table(at: Vector3, tint: Color) -> void:
	_pillar(at, 0.55, 1.0)
	_kit.batch = "props"
	_kit.tube(at, at + Vector3.UP * 0.06, 0.34, BLACK, 10)
	_kit.tube(at + Vector3.UP * 0.05, at + Vector3.UP * 2.6, 0.04, BLACK, 6)
	_kit.tube(at + Vector3.UP * 0.76, at + Vector3.UP * 0.82, 0.52, CREAM, 14)
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		var spot := at + Vector3(cos(a), 0, sin(a)) * 0.62
		_kit.tube(spot + Vector3.UP * 0.40, spot + Vector3.UP * 0.46, 0.20, SHUTTER, 10)
		_kit.tube(spot, spot + Vector3.UP * 0.42, 0.045, BLACK, 5)
	# Umbrella in wedges.
	for i in 8:
		var a := TAU * i / 8.0
		var b := TAU * (i + 1) / 8.0
		var p := at + Vector3(cos(a) * 1.15, 2.22, sin(a) * 1.15)
		var q := at + Vector3(cos(b) * 1.15, 2.22, sin(b) * 1.15)
		var shade := tint if i % 2 else CREAM
		_kit._tri(at + Vector3.UP * 2.66, p, q, Vector3.UP, shade)
		_kit._tri(at + Vector3.UP * 2.63, p, q, Vector3.DOWN, shade.darkened(0.3))


func _bed(at: Vector3) -> void:
	_block(at - Vector3(0.9, 0, 0.5), at + Vector3(0.9, 0.95, 0.5))
	_kit.batch = "main"
	_kit.box(at + Vector3.UP * 0.25, Vector3(1.8, 0.50, 1.0), STONE_DIM, Basis.IDENTITY, 0.05)
	_kit.batch = "props"
	for i in 14:
		_kit.box(at + Vector3(-0.72 + (i % 7) * 0.24, 0.62 + 0.12 * ((i * 3) % 4), -0.2 + int(i / 7.0) * 0.4), Vector3(0.30, 0.46, 0.34), [LEAF, ROSE, LEAF, LEAF.lightened(0.1), GOLD][(i * 3) % 5], Basis(Vector3.UP, i * 0.8), 0.07)


func _tower() -> void:
	var at := TOWER
	const W := 1.7
	_block(at - Vector3(W, 0, W), at + Vector3(W, 22, W))
	_kit.batch = "main"
	_kit.box(at + Vector3.UP * 0.4, Vector3(W * 2 + 0.24, 0.8, W * 2 + 0.24), STONE_DARK, Basis.IDENTITY, 0.05)
	_kit.box(at + Vector3.UP * 7.6, Vector3(W * 2, 14.0, W * 2), BRICK, Basis.IDENTITY, 0.0)
	_kit.ground_shade = false
	for f in 4:
		var turn := Basis(Vector3.UP, f * PI * 0.5)
		for e: float in [-1.0, 0.0, 1.0]:
			_kit.box(at + turn * Vector3(e * (W - 0.16), 7.7, W + 0.03), Vector3(0.32 if e else 0.24, 13.8, 0.10), BRICK_LIT, turn, 0.0)
		for y: float in [3.6, 7.2, 10.8]:
			_kit.box(at + turn * Vector3(0, y, W + 0.05), Vector3(W * 2 + 0.12, 0.18, 0.14), STONE_DIM, turn, 0.0)
		for y: float in [5.3, 9.0, 12.6]:
			for e: float in [-0.75, 0.75]:
				_kit.batch = "glow"
				_kit.box(at + turn * Vector3(e, y, W + 0.03), Vector3(0.24, 1.1, 0.04), WINDOW if f % 2 else WINDOW_OFF, turn, 0.0)
				_kit.batch = "main"
		# Door and lit niche at ground level.
		_kit.box(at + turn * Vector3(0, 1.35, W + 0.06), Vector3(1.24, 2.1, 0.10), STONE, turn, 0.0)
		_kit.box(at + turn * Vector3(0, 1.28, W + 0.10), Vector3(0.94, 1.9, 0.08), SHUTTER_B, turn, 0.0)
		# Belfry: paired arches with light behind.
		var by := 16.3
		_kit.box(at + turn * Vector3(0, by - 1.55, W + 0.12), Vector3(W * 2 + 0.6, 0.34, 0.5), STONE, turn, 0.0)
		for e: float in [-1.0, 0.0, 1.0]:
			_kit.box(at + turn * Vector3(e * (W - 0.18), by, W - 0.12), Vector3(0.36, 2.9, 0.36), STONE, turn, 0.0)
		_kit.box(at + turn * Vector3(0, by + 1.65, W + 0.08), Vector3(W * 2 + 0.5, 0.42, 0.44), STONE, turn, 0.0)
		# Clock face low enough to read from the square.
		_kit.tube(at + turn * Vector3(0, 13.4, W), at + turn * Vector3(0, 13.4, W + 0.16), 0.95, GOLD, 22)
		_kit.batch = "glow"
		_kit.tube(at + turn * Vector3(0, 13.4, W + 0.1), at + turn * Vector3(0, 13.4, W + 0.19), 0.80, Color("FFE9BE"), 22)
		_kit.batch = "main"
		_kit.box(at + turn * Vector3(0.0, 13.66, W + 0.20), Vector3(0.09, 0.56, 0.02), BLACK, turn, 0.0)
		_kit.box(at + turn * Vector3(0.17, 13.32, W + 0.20), Vector3(0.40, 0.09, 0.02), BLACK, turn * Basis(Vector3.BACK, -0.4), 0.0)
	_kit.batch = "glow"
	_kit.box(at + Vector3.UP * 16.3, Vector3(2.4, 2.4, 2.4), Color("E98A45"), Basis.IDENTITY, 0.0)
	_kit.batch = "main"
	_kit.tube(at + Vector3.UP * 15.4, at + Vector3.UP * 16.9, 0.75, GOLD, 12, 0.35)
	for i in 4:
		var a := PI * 0.5 * i + PI * 0.25
		var b := a + PI * 0.5
		_kit._tri(at + Vector3(cos(a) * 2.75, 18.1, sin(a) * 2.75), at + Vector3(cos(b) * 2.75, 18.1, sin(b) * 2.75), at + Vector3.UP * 25.0, Vector3(cos(a + PI * 0.25), 0.4, sin(a + PI * 0.25)), DOME if i % 2 else DOME.darkened(0.12))
	_kit.tube(at + Vector3.UP * 24.7, at + Vector3.UP * 26.3, 0.08, GOLD, 6)
	_kit.tube(at + Vector3.UP * 25.0, at + Vector3.UP * 25.5, 0.26, GOLD, 10, 0.12)
	_kit.ground_shade = true


func _chapel() -> void:
	# Terrace with a broad flight of steps down to the square.
	_block(Vector3(10.4, 0, -4.5), Vector3(EAST, RAISED, 4.5))
	_hull(PackedVector3Array([Vector3(8.2, 0, -2.6), Vector3(8.2, 0, 2.6), Vector3(10.4, RAISED, -2.6), Vector3(10.4, RAISED, 2.6), Vector3(10.4, 0, -2.6), Vector3(10.4, 0, 2.6)]))
	_kit.batch = "main"
	_kit.ground_shade = false
	_brick(Vector3(10.4, 0, -4.5), Vector3(EAST, RAISED - 0.02, 4.5), BRICK, 0.0)
	_brick(Vector3(10.32, RAISED - 0.20, -4.56), Vector3(EAST, RAISED - 0.01, 4.56), STONE, 0.0)
	for i in 7:
		var t := (i + 0.5) / 7.0
		_kit.box(Vector3(lerpf(8.2, 10.4, t), RAISED * t * 0.5, 0), Vector3(2.2 / 7.0 + 0.01, RAISED * t + 0.10, 5.2), STONE if i % 2 else STONE_DIM, Basis.IDENTITY, 0.0)
	_kit.batch = "floor"
	for ix in 5:
		for iz in 7:
			_flat(10.45 + ix * 1.3, -4.45 + iz * 1.27, 11.72 + ix * 1.3, -3.21 + iz * 1.27, RAISED + 0.006, PAVE_EDGE if (ix + iz) % 2 else PAVE)
	_kit.ground_shade = true
	for s: float in [1.0, -1.0]:
		_balustrade(Vector3(10.55, RAISED, s * 2.75), Vector3(10.55, RAISED, s * 4.4))
		_balustrade(Vector3(10.4, RAISED, s * 4.38), Vector3(CHAPEL_X - HALF - 0.1, RAISED, s * 4.38))
		_balustrade(Vector3(CHAPEL_X + HALF + 0.1, RAISED, s * 4.38), Vector3(EAST, RAISED, s * 4.38))
		_kit.batch = "main"
		_block(Vector3(8.0, 0, s * 2.6), Vector3(10.4, 1.0, s * 3.0))
		_kit.box(Vector3(9.2, 0.5, s * 2.8), Vector3(2.4, 1.0, 0.4), STONE_DIM, Basis.IDENTITY, 0.04)
	# Chapel front: four columns, a pediment, a glowing rose window and a dome behind.
	_block(Vector3(16.4, RAISED, -4.5), Vector3(EAST + 1, 12, 4.5))
	_kit.batch = "main"
	_kit.quad(Vector3(16.4, RAISED, -4.5), Vector3(16.4, RAISED, 4.5), Vector3(16.4, 8.4, 4.5), Vector3(16.4, 8.4, -4.5), Vector3.LEFT, CREAM)
	for z: float in [-3.9, -1.75, 1.75, 3.9]:
		var foot := Vector3(16.0, RAISED, z)
		_pillar(foot, 0.36, 5.4)
		_kit.box(foot + Vector3.UP * 0.18, Vector3(0.84, 0.36, 0.84), STONE_DIM, Basis.IDENTITY, 0.04)
		_kit.tube(foot + Vector3.UP * 0.36, foot + Vector3.UP * 4.9, 0.30, STONE, 14, 0.25)
		_kit.box(foot + Vector3.UP * 5.05, Vector3(0.80, 0.34, 0.80), STONE_DIM, Basis.IDENTITY, 0.05)
	_kit.ground_shade = false
	_kit.box(Vector3(16.1, RAISED + 5.5, 0), Vector3(1.0, 0.60, 9.2), STONE, Basis.IDENTITY, 0.04)
	_kit._tri(Vector3(15.65, RAISED + 5.8, -4.7), Vector3(15.65, RAISED + 5.8, 4.7), Vector3(15.65, RAISED + 8.3, 0), Vector3.LEFT, CREAM)
	for e: float in [-1.0, 1.0]:
		_kit.quad(Vector3(15.5, RAISED + 5.8, e * 4.8), Vector3(17.6, RAISED + 5.8, e * 4.8), Vector3(17.6, RAISED + 8.45, 0), Vector3(15.5, RAISED + 8.45, 0), Vector3(0, 1, e * 0.55), ROOF)
		_kit.tube(Vector3(15.55, RAISED + 5.85, e * 4.75), Vector3(15.55, RAISED + 8.4, 0), 0.13, STONE, 6)
	_kit.box(Vector3(16.36, RAISED + 1.65, 0), Vector3(0.14, 3.3, 2.0), STONE, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(16.30, RAISED + 1.5, 0), Vector3(0.12, 3.0, 1.6), SHUTTER, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(16.22, RAISED + 1.5, 0), Vector3(0.06, 3.0, 0.06), GOLD, Basis.IDENTITY, 0.0)
	_kit.tube(Vector3(15.72, RAISED + 6.75, 0), Vector3(15.58, RAISED + 6.75, 0), 0.72, STONE, 16)
	_kit.batch = "glow"
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		_kit.tube(Vector3(15.6, RAISED + 6.75 + sin(a) * 0.40, cos(a) * 0.40), Vector3(15.55, RAISED + 6.75 + sin(a) * 0.40, cos(a) * 0.40), 0.16, [WINDOW, ROSE, Color("8FC9D8")][i % 3], 8)
	_kit.tube(Vector3(15.6, RAISED + 6.75, 0), Vector3(15.55, RAISED + 6.75, 0), 0.17, WINDOW, 8)
	for z: float in [-2.8, 2.8]:
		_kit.box(Vector3(16.36, RAISED + 2.9, z), Vector3(0.10, 2.2, 0.7), WINDOW, Basis.IDENTITY, 0.0)
		_kit.batch = "main"
		_kit.box(Vector3(16.30, RAISED + 2.9, z), Vector3(0.06, 2.2, 0.06), STONE_DARK, Basis.IDENTITY, 0.0)
		_kit.batch = "glow"
	_kit.batch = "main"
	_dome(Vector3(24.0, 8.2, 0), 5.6)
	_kit.ground_shade = true


func _dome(at: Vector3, radius: float) -> void:
	_kit.tube(at - Vector3.UP * 8.0, at + Vector3.UP * 3.0, radius, CREAM, 20)
	for i in 10:
		var a := TAU * i / 10.0
		_kit.batch = "glow"
		_kit.box(at + Vector3(cos(a) * (radius + 0.02), 1.4, sin(a) * (radius + 0.02)), Vector3(0.10, 1.9, 0.9), WINDOW, Basis(Vector3.UP, -a), 0.0)
		_kit.batch = "main"
	_kit.tube(at + Vector3.UP * 2.9, at + Vector3.UP * 3.4, radius + 0.35, STONE, 20)
	const ROWS := 7
	for r in ROWS:
		var a := PI * 0.5 * r / ROWS
		var b := PI * 0.5 * (r + 1) / ROWS
		_kit.tube(at + Vector3.UP * (3.4 + sin(a) * radius * 1.1), at + Vector3.UP * (3.4 + sin(b) * radius * 1.1), cos(a) * radius, DOME, 20, maxf(0.3, cos(b) * radius), false)
	_kit.tube(at + Vector3.UP * (3.3 + radius * 1.1), at + Vector3.UP * (5.2 + radius * 1.1), 0.75, STONE, 10)
	_kit.tube(at + Vector3.UP * (5.2 + radius * 1.1), at + Vector3.UP * (6.5 + radius * 1.1), 0.9, DOME, 10, 0.05)


# --- Edges ------------------------------------------------------------------------------------------------

func _edges() -> void:
	const TALL := 12.0
	_block(Vector3(WEST - 1, BED - 1, -END - 1), Vector3(WEST, TALL, END + 1))
	_block(Vector3(EAST, BED - 1, -END - 1), Vector3(EAST + 1, TALL, END + 1))
	var tones := [ROSE, CREAM, OCHRE, SAGE, PLUM]
	for s: float in [1.0, -1.0]:
		_block(Vector3(WEST - 1, 0, s * END), Vector3(EAST + 1, TALL, s * (END + 1)))
		# Tall houses behind each start.
		var x := WEST
		var i := 0
		for wide: float in [6.2, 5.4, 7.0, 6.4, 9.0]:
			var tall: float = 7.4 + [1.2, 3.0, 0.4, 2.3, 1.6][i]
			_front(Vector3(x, 0, s * END), Vector3(x + wide, 0, s * END), Vector3(0, 0, -s), tall, tones[(i + (0 if s > 0.0 else 2)) % 5], 60 + i + (7 if s > 0.0 else 0))
			_tiles(Vector3(x, tall, s * END if s > 0.0 else -END - 6.0), Vector3(x + wide, tall, END + 6.0 if s > 0.0 else -END), 2.0, ROOF if i % 2 else ROOF_DARK)
			x += wide
			i += 1
		# Sides: a house on each bank, water gates where the canals leave.
		for side: Array in [[WEST, Vector3.RIGHT, 80], [EAST, Vector3.LEFT, 90]]:
			var wall: float = side[0]
			var out: Vector3 = side[1]
			var tall := 8.2 if wall < 0.0 else 7.2
			_front(Vector3(wall, 0, s * FAR), Vector3(wall, 0, s * END), out, tall, tones[(int(side[2]) + (1 if s > 0.0 else 3)) % 5], int(side[2]) + (3 if s > 0.0 else 0))
			var back := wall + (6.0 if wall > 0.0 else -6.0)
			_tiles(Vector3(minf(wall, back), tall, minf(s * FAR, s * END)), Vector3(maxf(wall, back), tall, maxf(s * FAR, s * END)), 1.9, ROOF_DARK)
			_kit.batch = "main"
			_kit.quad(Vector3(wall, 1.5, s * NEAR), Vector3(wall, 1.5, s * FAR), Vector3(wall, 5.2, s * FAR), Vector3(wall, 5.2, s * NEAR), out, BRICK)
			_kit.box(Vector3(wall, 5.2, s * 7.2), Vector3(0.5, 0.3, 4.2), STONE, Basis.IDENTITY, 0.0)
			_kit.quad(Vector3(wall - out.x * 0.02, BED, s * NEAR), Vector3(wall - out.x * 0.02, BED, s * FAR), Vector3(wall - out.x * 0.02, 1.6, s * FAR), Vector3(wall - out.x * 0.02, 1.6, s * NEAR), out, BLACK)
			for k in 7:
				_kit.box(Vector3(wall + out.x * 0.05, 0.3, s * (NEAR + 0.3 + k * 0.57)), Vector3(0.06, 2.6, 0.06), STONE_DARK, Basis.IDENTITY, 0.0)
			_kit.box(Vector3(wall + out.x * 0.06, 1.5, s * 7.2), Vector3(0.24, 0.3, 4.1), STONE, Basis.IDENTITY, 0.0)
	# West side of the square.
	_front(Vector3(WEST, 0, -NEAR), Vector3(WEST, 0, NEAR), Vector3.RIGHT, 9.6, OCHRE, 101)
	_tiles(Vector3(WEST - 6.0, 9.6, -NEAR), Vector3(WEST, 9.6, NEAR), 2.0, ROOF)
	_kit.batch = "main"
	for s: float in [1.0, -1.0]:
		_kit.quad(Vector3(EAST - 0.02, 0, s * 4.5), Vector3(EAST - 0.02, 0, s * NEAR), Vector3(EAST - 0.02, 7.0, s * NEAR), Vector3(EAST - 0.02, 7.0, s * 4.5), Vector3.LEFT, BRICK)


func _skyline() -> void:
	# More of the town: roofs, chimneys and far towers in the haze.
	_kit.batch = "far"
	_kit.ground_shade = false
	_flat(-320, -320, 320, 320, -3.2, Color("3D3158"))
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	for i in 74:
		var a := TAU * i / 74.0 + dice.randf() * 0.05
		var far := dice.randf_range(36.0, 84.0)
		var at := Vector3(cos(a) * far, 0, sin(a) * far * 1.05)
		var wide := dice.randf_range(6.0, 11.0)
		var tall := dice.randf_range(6.0, 12.5)
		var tint: Color = [PLUM, ROSE, STONE_DIM, OCHRE][i % 4]
		tint = tint.lerp(Color("5B4478"), 0.35 + far / 170.0)
		_kit.box(at + Vector3.UP * tall * 0.5, Vector3(wide, tall, wide), tint, Basis.IDENTITY, 0.0)
		var top := at + Vector3.UP * tall
		for k in 4:
			var p := TAU * (k + 0.5) / 4.0
			var q := TAU * (k + 1.5) / 4.0
			_kit._tri(top + Vector3(cos(p), 0, sin(p)) * wide * 0.78, top + Vector3(cos(q), 0, sin(q)) * wide * 0.78, top + Vector3.UP * 2.8, Vector3(cos(p + PI * 0.25), 0.6, sin(p + PI * 0.25)), ROOF_DARK.lerp(Color("5B4478"), far / 130.0))
		_kit.batch = "glow"
		for k in 3:
			var way := -at.normalized()
			var side := Vector3(-way.z, 0, way.x)
			var spot := at + (Vector3(signf(way.x), 0, 0) if absf(way.x) > absf(way.z) else Vector3(0, 0, signf(way.z))) * (wide * 0.5 + 0.05)
			side = Vector3(0, 0, 1) if absf(way.x) > absf(way.z) else Vector3(1, 0, 0)
			_kit.box(spot + side * (k - 1) * wide * 0.28 + Vector3.UP * tall * (0.55 + 0.12 * (k % 2)), Vector3(0.8, 1.1, 0.8), WINDOW.darkened(0.18), Basis.IDENTITY, 0.0)
		_kit.batch = "far"
	for spot: Vector3 in [Vector3(-70, 0, 60), Vector3(66, 0, -78), Vector3(-92, 0, -40)]:
		_kit.box(spot + Vector3.UP * 14, Vector3(5, 28, 5), Color("6A4C80"), Basis.IDENTITY, 0.0)
		_kit.tube(spot + Vector3.UP * 28, spot + Vector3.UP * 37, 3.6, Color("4F4A7C"), 4, 0.1)
	_kit.ground_shade = true
