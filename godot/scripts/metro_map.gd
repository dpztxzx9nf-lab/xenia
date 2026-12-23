extends "res://scripts/team_site.gd"
## Metro: a deep station under a ribbed blue vault. A lit train stands along the whole
## west track, so its open cars are the way across. A footbridge crosses above it, and the
## empty east track is a sunken lane between two works wagons. Both ends mirror each other.

const TILE := Color("CFC3AB")
const TILE_DARK := Color("A99D8B")
const GROUT := Color("8F8578")
const VAULT := Color("34407F")
const VAULT_DEEP := Color("29346B")
const RIB := Color("C9BEA8")
const FLOOR_A := Color("767181")
const FLOOR_B := Color("686375")
const EDGE := Color("D9A93A")
const BED := Color("3C3A47")
const BALLAST := Color("4A4753")
const SLEEPER := Color("5B4A45")
const RAIL := Color("9A98A3")
const TRAIN := Color("C8412E")
const TRAIN_DARK := Color("8E2C2A")
const TRAIN_CREAM := Color("E3D6B8")
const TRAIN_ROOF := Color("595468")
const INSIDE := Color("B9B29F")
const SEAT := Color("2F6F86")
const WINDOW := Color("F0CF86")
const STEEL := Color("D08E2C")
const STEEL_DARK := Color("7C5130")
const INK := Color("232544")
const LAMP := Color("FFF0CC")
const RED := Color("FF5A44")
const POSTERS := [Color("3F8E86"), Color("D9794A"), Color("7D4F8C"), Color("D3A33C"), Color("4C6FAE")]

const WEST := -16.0
const EAST := 15.6
const END := 19.4
const HIGH := 3.7       # bridge deck
const LOW := -1.56       # track bed
const CAR := -7.7       # middle of the train
const CAR_HALF := 1.65
const ISLE_W := -5.95
const ISLE_E := 4.2
const FAR_E := 8.0      # east platform edge
const STAIR_Z := 1.7
const STAIR_RUN := 5.6
const WAGON := [9.2, 13.4]
const ROOM := [10.7, 3.3]
const DOORS := [15.2, 9.4, 3.9]
const SPRING := 3.4
const APEX := 9.4


func _init() -> void:
	map_id = "metro"
	var blue := [Vector3(-3.4, 0, 17.4), Vector3(-1.5, 0, 17.9), Vector3(0.2, 0, 17.9), Vector3(1.8, 0, 17.4)]
	spawns = [blue, blue.map(_across)]
	zones = [Vector3(-11.7, 0, 0), Vector3(-3.7, 0, 0), Vector3(6.1, LOW, 0)]
	hills = [Vector3(-3.7, 0, 0), Vector3(13.2, 0, 0), Vector3(-11.7, 0, 0), Vector3(6.1, LOW, 0)]
	sites = [Vector3(-11.7, 0, -0.4), Vector3(13.2, 0, 0.0)]
	flags = [Vector3(-0.4, 0, 17.4), Vector3(-0.4, 0, -17.4)]
	var half := {
		"hall": Vector3(-0.4, 0, 16.0), "hall_w": Vector3(-4.4, 0, 15.2), "hall_e": Vector3(3.1, 0, 15.0),
		"west_end": Vector3(-11.9, 0, 15.2), "west_k": Vector3(-12.0, 0, 9.4), "west_c": Vector3(-12.0, 0, 3.9),
		"isl_k": Vector3(-3.0, 0, 9.4), "isl_c": Vector3(-4.7, 0, 3.9),
		"wst_foot": Vector3(-14.4, 0, 8.6), "wst_low": Vector3(-14.4, 0.6, 6.4), "wst_mid": Vector3(-14.4, HIGH * 0.5, 4.5), "wst_top": Vector3(-14.4, HIGH, 1.2),
		"ist_foot": Vector3(-0.4, 0, 8.6), "ist_low": Vector3(-0.4, 0.6, 6.4), "ist_mid": Vector3(-0.4, HIGH * 0.5, 4.5), "ist_top": Vector3(-0.4, HIGH, 1.2),
		"edge_k": Vector3(3.1, 0, 10.6), "wagon": Vector3(6.1, 0, 11.0), "slope": Vector3(6.1, LOW * 0.5, 8.0), "bed": Vector3(6.1, LOW, 5.2),
		"east_k": Vector3(9.0, 0, 10.8), "east_c": Vector3(9.0, 0, 5.0), "door": Vector3(13.9, 0, 4.8),
	}
	for key: String in half:
		places["s_" + key] = half[key]
		places["n_" + key] = _across(half[key])
	places["west"] = Vector3(-11.7, 0, 0)
	places["isle"] = Vector3(-3.7, 0, 0)
	places["edge"] = Vector3(3.1, 0, 0)
	places["pit"] = Vector3(6.1, LOW, 0)
	places["east"] = Vector3(9.3, 0, 0)
	places["room"] = Vector3(13.2, 0, 0)
	places["over"] = Vector3(-7.7, HIGH, 0)
	for side: String in ["s_", "n_"]:
		for pair: Array in [
			["hall", "hall_w"], ["hall", "hall_e"], ["hall_w", "west_end"], ["hall_w", "isl_k"], ["hall_e", "edge_k"],
			["west_end", "west_k"], ["west_k", "isl_k"], ["west_k", "wst_foot"], ["west_k", "west_c"], ["west_c", "isl_c"],
			["isl_k", "isl_c"], ["isl_k", "ist_foot"], ["ist_foot", "edge_k"], ["edge_k", "wagon"], ["wagon", "east_k"],
			["wagon", "slope"], ["slope", "bed"], ["east_k", "east_c"], ["east_c", "door"],
			["wst_foot", "wst_low"], ["wst_low", "wst_mid"], ["wst_mid", "wst_top"],
			["ist_foot", "ist_low"], ["ist_low", "ist_mid"], ["ist_mid", "ist_top"],
		]:
			links.append([side + pair[0], side + pair[1]])
		links.append_array([
			[side + "west_c", "west"], [side + "isl_c", "isle"], [side + "edge_k", "edge"], [side + "bed", "pit"],
			[side + "east_c", "east"], [side + "door", "room"], [side + "wst_top", "over"], [side + "ist_top", "over"],
		])
	links.append(["isle", "edge"])
	var west := [Vector3(-11.4, 0, 9.4), Vector3(-11.7, 0, 0), Vector3(-11.4, 0, -9.4)]
	var east := [Vector3(6.1, 0, 11.0), Vector3(9.3, 0, 0), Vector3(6.1, 0, -11.0)]
	lanes = [west, east, east.map(_across), west.map(_across)]
	holds = [Vector3(-3.4, 0, 9.0), Vector3(-3.4, 0, -9.0)]


static func _across(at: Vector3) -> Vector3:
	return Vector3(at.x, at.y, -at.z)


func _light() -> void:
	_air(Color("14162B"), Color("A9A8CF"), 0.66, Color("2C2F58"), 0.004)
	# The strip lights along the crown, as one soft overhead light.
	var sun := _sun(Vector3(0.24, 0.94, 0.20), Color("FFF1D8"), 0.50, 48.0)
	sun.shadow_opacity = 0.70


func _build() -> void:
	_ground()
	_vault()
	for s: float in [1.0, -1.0]:
		_end_wall(s)
		_hall(s)
		_stairs(s, -14.4)
		_stairs(s, -0.4)
		_wagon(s)
		_fittings(s)
	_side_walls()
	_barriers()
	_bridge()
	_train()
	_control_room()
	for spot: Array in [
		[Vector3(CAR, 2.3, 0), WINDOW, 1.5, 6.0], [Vector3(CAR, 2.3, 12.4), WINDOW, 1.5, 6.0], [Vector3(CAR, 2.3, -12.4), WINDOW, 1.5, 6.0],
		[Vector3(13.4, 2.6, 0), Color("6FE3D2"), 1.8, 5.5], [Vector3(6.1, 0.4, 17.2), RED, 2.2, 7.0], [Vector3(6.1, 0.4, -17.2), RED, 2.2, 7.0],
	]:
		_lamp(spot[0], spot[1], spot[2], spot[3])


# --- Ground ---------------------------------------------------------------------------------

func _ground() -> void:
	_block(Vector3(WEST - 1, LOW - 1, -END - 1), Vector3(EAST + 1, LOW, END + 1))
	_block(Vector3(WEST - 1, LOW, -END - 1), Vector3(ISLE_E, 0, END + 1))
	_block(Vector3(FAR_E, LOW, -END - 1), Vector3(EAST + 1, 0, END + 1))
	_kit.batch = "floor"
	_kit.ground_shade = false
	for strip: Array in [[WEST, CAR - 1.75], [ISLE_W, ISLE_E], [FAR_E, EAST]]:
		_flat(strip[0], -END, strip[1], END, 0, FLOOR_A)
		var wide: float = strip[1] - strip[0]
		var count := roundi(wide / 1.3)
		var pace := wide / count
		for ix in count:
			for iz in 30:
				if (ix + iz) % 2 == 0:
					var x: float = strip[0] + ix * pace
					var z := -END + iz * END / 15.0
					_flat(x + 0.02, z + 0.02, x + pace - 0.02, z + END / 15.0 - 0.02, 0.006, FLOOR_B)
	# Yellow warning strips along every platform edge.
	for x: float in [CAR - 2.15, ISLE_W + 0.34, ISLE_E - 0.42, FAR_E + 0.42]:
		_flat(x - 0.17, -END, x + 0.17, END, 0.012, EDGE)
		for i in 64:
			_flat(x - 0.10, -END + i * 0.606 + 0.1, x + 0.10, -END + i * 0.606 + 0.34, 0.016, EDGE.darkened(0.22))
	# The open track: ballast, sleepers and two rails.
	_flat(ISLE_E, -END - 6, FAR_E, END + 6, LOW, BED)
	for i in 60:
		var dice := RandomNumberGenerator.new()
		dice.seed = 40 + i
		_kit.blob(Vector3(dice.randf_range(4.9, 7.3), LOW + 0.004 + i * 0.0002, dice.randf_range(-18, 18)), Vector2(dice.randf_range(0.3, 0.8), dice.randf_range(0.2, 0.6)), i, BALLAST, 1.0, 9)
	_kit.batch = "fine"
	for i in 62:
		_kit.box(Vector3(6.1, LOW + 0.03, -21.0 + i * 0.69), Vector3(2.5, 0.06, 0.24), SLEEPER if i % 3 else SLEEPER.darkened(0.12), Basis.IDENTITY, 0.0)
	for x: float in [5.38, 6.82]:
		_kit.box(Vector3(x, LOW + 0.10, 0), Vector3(0.09, 0.10, 46), RAIL, Basis.IDENTITY, 0.0)
	_kit.ground_shade = true
	# Platform fronts.
	_kit.batch = "main"
	for front: Array in [[ISLE_E, 1.0], [FAR_E, -1.0]]:
		var x: float = front[0]
		var way: float = front[1]
		_kit.quad(Vector3(x, LOW, -END), Vector3(x, LOW, END), Vector3(x, 0, END), Vector3(x, 0, -END), Vector3(way, 0, 0), TILE_DARK.darkened(0.25))
		_kit.box(Vector3(x - way * 0.10, -0.07, 0), Vector3(0.28, 0.14, END * 2), RIB, Basis.IDENTITY, 0.0)
		for i in 13:
			_kit.box(Vector3(x + way * 0.02, (LOW - 0.14) * 0.5, -18.0 + i * 3.0), Vector3(0.05, 0.86, 0.22), INK, Basis.IDENTITY, 0.0)


## A low works barrier along both edges of the open track. You can hop in, and walk out by the slopes.
func _barriers() -> void:
	var long: float = WAGON[0]
	for x: float in [ISLE_E - 0.08, FAR_E + 0.08]:
		_solid(Vector3(x, 0.38, 0), Vector3(0.14, 0.76, long * 2))
		_kit.batch = "main"
		_kit.box(Vector3(x, 0.40, 0), Vector3(0.07, 0.46, long * 2), TILE, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(x, 0.73, 0), Vector3(0.14, 0.08, long * 2), STEEL, Basis.IDENTITY, 0.0)
		for i in 13:
			var z := -long + 0.1 + i * (long * 2 - 0.2) / 12.0
			_kit.box(Vector3(x, 0.37, z), Vector3(0.14, 0.74, 0.12), STEEL_DARK, Basis.IDENTITY, 0.0)
			if i < 12 and i % 2 == 0:
				_kit.box(Vector3(x, 0.40, z + (long - 0.1) / 12.0), Vector3(0.09, 0.30, 0.9), TRAIN, Basis.IDENTITY, 0.0)
		# Taller boards beside the slopes, so nobody steps off the wagon by mistake.
		for s: float in [1.0, -1.0]:
			_solid(Vector3(x, 0.60, s * 6.3), Vector3(0.14, 1.20, 6.6))
			for k in 11:
				_kit.box(Vector3(x, 0.92, s * (3.3 + k * 0.6)), Vector3(0.10, 0.44, 0.6), TRAIN if k % 2 else TRAIN_CREAM, Basis.IDENTITY, 0.0)
			_kit.box(Vector3(x, 1.17, s * 6.3), Vector3(0.15, 0.07, 6.6), STEEL, Basis.IDENTITY, 0.0)


# --- Shell ------------------------------------------------------------------------------------

func _curve(t: float) -> Vector3:
	# From the west wall over the crown to the east wall.
	var mid := (WEST + EAST) * 0.5
	var half := (EAST - WEST) * 0.5
	return Vector3(mid - cos(PI * t) * half, SPRING + pow(sin(PI * t), 0.86) * (APEX - SPRING), 0)


func _vault() -> void:
	const STEPS := 18
	const BAYS := 10
	_kit.ground_shade = false
	for i in STEPS:
		var a := _curve(float(i) / STEPS)
		var b := _curve(float(i + 1) / STEPS)
		var mid := (a + b) * 0.5
		var inward := Vector3(-(b - a).y, (b - a).x, 0).normalized() * -1.0
		_solid(mid - inward * 0.2, Vector3(a.distance_to(b) + 0.2, 0.4, END * 2 + 2), Basis((b - a).normalized(), -inward, Vector3.BACK))
		_kit.batch = "far"
		for k in BAYS:
			var z0 := -END + k * END * 2 / BAYS
			var z1 := z0 + END * 2 / BAYS
			var tint := VAULT if (i + k) % 2 else VAULT_DEEP
			var end := Vector3(0, 0, 1)
			_kit.quad(a + end * z0, b + end * z0, b + end * z1, a + end * z1, inward, tint)
			# One inset panel in each field gives the vault its depth.
			var c := a.lerp(b, 0.16) + inward * 0.03
			var d := a.lerp(b, 0.84) + inward * 0.03
			_kit.quad(c + end * (z0 + 0.6), d + end * (z0 + 0.6), d + end * (z1 - 0.6), c + end * (z1 - 0.6), inward, tint.lightened(0.07))
		for k in BAYS + 1:
			var z := -END + k * END * 2 / BAYS
			var turn := Basis((b - a).normalized(), -inward, Vector3.BACK)
			_kit.batch = "far"
			_kit.box(mid + inward * 0.16 + Vector3(0, 0, z), Vector3(a.distance_to(b) + 0.06, 0.34, 0.52), RIB, turn, 0.0)
			if i > 3 and i < STEPS - 4 and k > 0 and k < BAYS:
				_kit.batch = "glow"
				_kit.box(mid + inward * 0.35 + Vector3(0, 0, z), Vector3(a.distance_to(b) + 0.03, 0.06, 0.16), LAMP, turn, 0.0)
	_kit.ground_shade = true


func _tiles(a: Vector3, b: Vector3, inward: Vector3, top := SPRING + 0.1) -> void:
	## Tiled wall face with a blue band, a rail and a red line.
	var mid := (a + b) * 0.5
	var long := a.distance_to(b)
	var turn := Basis(inward.cross(Vector3.UP) * -1.0, Vector3.UP, inward)
	_kit.batch = "main"
	_kit.quad(a, b, b + Vector3.UP * top, a + Vector3.UP * top, inward, TILE)
	_kit.box(mid + inward * 0.03 + Vector3.UP * 0.22, Vector3(long, 0.44, 0.08), INK, turn, 0.0)
	_kit.box(mid + inward * 0.03 + Vector3.UP * 1.06, Vector3(long, 0.10, 0.09), RIB, turn, 0.0)
	_kit.box(mid + inward * 0.02 + Vector3.UP * 0.76, Vector3(long, 0.50, 0.05), VAULT, turn, 0.0)
	_kit.box(mid + inward * 0.02 + Vector3.UP * (top - 0.30), Vector3(long, 0.26, 0.05), TRAIN, turn, 0.0)
	_kit.box(mid + inward * 0.04 + Vector3.UP * (top - 0.04), Vector3(long, 0.16, 0.14), RIB, turn, 0.0)
	_kit.batch = "fine"
	for i in 5:
		_kit.box(mid + inward * 0.006 + Vector3.UP * (1.42 + i * 0.38), Vector3(long, 0.02, 0.012), GROUT, turn, 0.0)
	var count := roundi(long / 0.76)
	for i in count + 1:
		_kit.box(a.lerp(b, float(i) / count) + inward * 0.006 + Vector3.UP * 2.1, Vector3(0.02, 1.84, 0.012), GROUT, turn, 0.0)


func _side_walls() -> void:
	_block(Vector3(WEST - 1, 0, -END - 1), Vector3(WEST, SPRING + 1.4, END + 1))
	_block(Vector3(EAST, 0, -END - 1), Vector3(EAST + 1, SPRING + 1.4, END + 1))
	_tiles(Vector3(WEST, 0, -END), Vector3(WEST, 0, END), Vector3.RIGHT)
	_tiles(Vector3(EAST, 0, -END), Vector3(EAST, 0, END), Vector3.LEFT)
	for i in 6:
		var z := -15.0 + i * 6.0
		_roundel(Vector3(WEST + 0.05, 2.15, z), 90.0, "EXCHANGE", 0.62)
		_poster(Vector3(WEST + 0.05, 2.0, z + 3.0), Vector3.RIGHT, i)
		if absf(z) > 4.0:
			_roundel(Vector3(EAST - 0.05, 2.15, z), -90.0, "EXCHANGE", 0.62)
			_poster(Vector3(EAST - 0.05, 2.0, z + (3.0 if z < 0.0 else -3.0) * (-1.0 if absf(z) < 4.0 else 1.0)), Vector3.LEFT, i + 2)


## The station sign: a brass diamond ring with a dark name bar.
func _roundel(at: Vector3, yaw: float, text: String, size: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	_kit.batch = "main"
	const SIDES := 4
	for i in SIDES:
		var a := TAU * i / SIDES
		var b := TAU * (i + 1) / SIDES
		var out := turn * Vector3.BACK
		var p := turn * Vector3(cos(a), sin(a), 0)
		var q := turn * Vector3(cos(b), sin(b), 0)
		_kit.quad(at + out * 0.05 + p * size * 0.68, at + out * 0.05 + q * size * 0.68, at + out * 0.05 + q * size, at + out * 0.05 + p * size, out, STEEL)
		_kit.quad(at + out * 0.05 + p * size, at + out * 0.05 + q * size, at + q * size, at + p * size, p + q, STEEL_DARK)
		_kit._tri(at + out * 0.04, at + out * 0.04 + p * size * 0.7, at + out * 0.04 + q * size * 0.7, out, Color("2F6F86"))
	_kit.box(at + turn * Vector3(0, 0, 0.07), Vector3(size * 2.7, size * 0.52, 0.07), INK, turn, 0.0)
	_words(text, at + turn * Vector3(0, 0, 0.112), yaw, int(size * 92), TRAIN_CREAM)


func _poster(at: Vector3, inward: Vector3, pick: int) -> void:
	var turn := Basis(inward.cross(Vector3.UP) * -1.0, Vector3.UP, inward)
	var tint: Color = POSTERS[posmod(pick, POSTERS.size())]
	var other: Color = POSTERS[posmod(pick + 2, POSTERS.size())]
	_kit.batch = "main"
	_kit.box(at + inward * 0.02, Vector3(1.36, 1.76, 0.08), INK, turn, 0.0)
	_kit.box(at + inward * 0.05, Vector3(1.20, 1.60, 0.06), TRAIN_CREAM, turn, 0.0)
	_kit.box(at + inward * 0.07 + Vector3.UP * 0.17, Vector3(1.08, 1.12, 0.05), tint, turn, 0.0)
	# Three simple printed shapes, picked by number.
	match posmod(pick, 3):
		0:
			for k in 3:
				_kit.box(at + inward * 0.10 + turn * Vector3(-0.3 + k * 0.3, 0.0 + k * 0.1, 0), Vector3(0.2, 0.55 + k * 0.2, 0.02), other, turn, 0.0)
		1:
			_kit.box(at + inward * 0.10 + Vector3.UP * 0.2, Vector3(0.58, 0.58, 0.02), other, turn * Basis(Vector3.BACK, PI * 0.25), 0.0)
			_kit.box(at + inward * 0.112 + Vector3.UP * 0.2, Vector3(0.30, 0.30, 0.02), TRAIN_CREAM, turn * Basis(Vector3.BACK, PI * 0.25), 0.0)
		2:
			for k in 4:
				_kit.box(at + inward * 0.10 + Vector3.UP * (-0.2 + k * 0.24), Vector3(0.95 - k * 0.2, 0.12, 0.02), other, turn, 0.0)
	_kit.box(at + inward * 0.09 - Vector3.UP * 0.58, Vector3(0.8, 0.10, 0.02), INK, turn, 0.0)


func _end_wall(s: float) -> void:
	var z := s * END
	var inward := Vector3(0, 0, -s)
	_block(Vector3(WEST - 1, LOW, z), Vector3(EAST + 1, APEX + 1, z + s))
	_tiles(Vector3(WEST, 0, z), Vector3(CAR - 1.95, 0, z), inward)
	_tiles(Vector3(ISLE_W + 0.2, 0, z), Vector3(ISLE_E - 0.1, 0, z), inward)
	_tiles(Vector3(FAR_E + 0.1, 0, z), Vector3(EAST, 0, z), inward)
	# Everything above the tiles, following the vault.
	_kit.batch = "far"
	const STEPS := 24
	for i in STEPS:
		var a := _curve(float(i) / STEPS)
		var b := _curve(float(i + 1) / STEPS)
		_kit.quad(Vector3(a.x, SPRING, z), Vector3(b.x, SPRING, z), Vector3(b.x, b.y, z), Vector3(a.x, a.y, z), inward, TILE_DARK)
	# A mural of rising arches fills the end of the vault.
	var middle := Vector3((WEST + EAST) * 0.5, SPRING, z)
	var bands := [VAULT_DEEP, Color("2F6F86"), STEEL, TRAIN, TRAIN_CREAM]
	for n in bands.size():
		var size := 0.86 - n * 0.15
		var out := inward * (0.02 + n * 0.02)
		for i in STEPS:
			var a := (_curve(float(i) / STEPS) - Vector3(middle.x, SPRING, 0)) * size
			var b := (_curve(float(i + 1) / STEPS) - Vector3(middle.x, SPRING, 0)) * size
			_kit._tri(middle + out, middle + out + a, middle + out + b, inward, bands[n])
	# Two tunnel mouths with stone rings. The train fills one; the other is dark with a red signal.
	for mouth: Array in [[CAR, 1.95, 3.2], [6.1, 1.95, 3.0]]:
		var x: float = mouth[0]
		var half: float = mouth[1]
		var top: float = mouth[2]
		_kit.batch = "main"
		_kit.box(Vector3(x, (LOW + SPRING) * 0.5, z + s * 0.02), Vector3(half * 2, SPRING - LOW, 0.05), Color("12132A"), Basis.IDENTITY, 0.0)
		for e: float in [-1.0, 1.0]:
			_kit.box(Vector3(x + e * (half + 0.02), (LOW + top) * 0.5, z - s * 0.06), Vector3(0.40, top - LOW, 0.36), RIB, Basis.IDENTITY, 0.03)
			_kit.box(Vector3(x + e * (half + 0.02), 1.15, z - s * 0.10), Vector3(0.44, 0.30, 0.36), TRAIN, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(x, top + 0.16, z - s * 0.06), Vector3(half * 2 + 0.7, 0.46, 0.36), RIB, Basis.IDENTITY, 0.03)
	_kit.batch = "props"
	# A red and white barrier closes the empty tunnel.
	for y: float in [LOW + 0.6, LOW + 1.25]:
		for k in 6:
			_kit.box(Vector3(6.1 - 1.45 + k * 0.58, y, z - s * 0.30), Vector3(0.58, 0.28, 0.10), TRAIN if k % 2 else TRAIN_CREAM, Basis.IDENTITY, 0.0)
	_kit.batch = "glow"
	for x: float in [5.1, 7.1]:
		_kit.box(Vector3(x, 1.0, z - s * 0.28), Vector3(0.34, 0.34, 0.12), RED, Basis(Vector3.BACK, PI * 0.25), 0.0)


# --- The end halls where the teams start -----------------------------------------------------------

func _hall(s: float) -> void:
	var mark := BLUE if s > 0.0 else ORANGE
	var z := s * 13.5
	# A tiled screen between the platform and the hall, open at both sides.
	_block(Vector3(-2.7, 0, z - 0.3), Vector3(2.3, 3.1, z + 0.3))
	for way: float in [1.0, -1.0]:
		_tiles(Vector3(-2.7, 0, z + way * 0.3), Vector3(2.3, 0, z + way * 0.3), Vector3(0, 0, way), 3.1)
	_kit.batch = "main"
	_kit.box(Vector3(-0.2, 3.16, z), Vector3(5.3, 0.18, 0.84), INK, Basis.IDENTITY, 0.03)
	for x: float in [-2.7, 2.3]:
		_kit.box(Vector3(x, 1.6, z), Vector3(0.34, 3.2, 0.78), RIB, Basis.IDENTITY, 0.04)
	_roundel(Vector3(-0.2, 2.0, z + s * 0.36), 0.0 if s > 0.0 else 180.0, "METRO", 0.72)
	_line_map(Vector3(-0.2, 1.95, z - s * 0.36), -s)
	_kit.batch = "glow"
	_kit.box(Vector3(-0.2, 3.29, z), Vector3(5.0, 0.08, 0.3), mark, Basis.IDENTITY, 0.0)
	# The way out is shuttered for the night.
	_kit.batch = "main"
	for k in 9:
		_kit.box(Vector3(-0.8, 0.18 + k * 0.29, s * (END - 0.10)), Vector3(4.4, 0.27, 0.12), TRAIN_ROOF if k % 2 else TRAIN_ROOF.lightened(0.10), Basis.IDENTITY, 0.0)
	for x: float in [-3.15, 1.55]:
		_kit.box(Vector3(x, 1.45, s * (END - 0.15)), Vector3(0.34, 2.9, 0.34), RIB, Basis.IDENTITY, 0.04)
	_kit.box(Vector3(-0.8, 3.02, s * (END - 0.18)), Vector3(5.2, 0.62, 0.36), INK, Basis.IDENTITY, 0.04)
	_words("WAY OUT", Vector3(-0.8, 3.02, s * (END - 0.37)), 180.0 if s > 0.0 else 0.0, 72, mark)
	_kit.batch = "props"
	for x: float in [-4.85, 3.2]:
		var at := Vector3(x, 0, s * 18.75)
		_solid(at + Vector3.UP * 0.95, Vector3(1.0, 1.9, 0.7))
		_ticket_machine(at, -s)


func _ticket_machine(at: Vector3, way: float) -> void:
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.95, Vector3(1.0, 1.9, 0.7), VAULT, Basis.IDENTITY, 0.06)
	_kit.box(at + Vector3(0, 1.35, way * 0.35), Vector3(0.72, 0.5, 0.05), INK, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(0, 0.62, way * 0.35), Vector3(0.72, 0.26, 0.06), STEEL, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(0, 1.80, way * 0.35), Vector3(0.9, 0.16, 0.06), TRAIN, Basis.IDENTITY, 0.0)
	_kit.batch = "glow"
	_kit.box(at + Vector3(-0.08, 1.37, way * 0.385), Vector3(0.46, 0.32, 0.02), Color("7FE0D2"), Basis.IDENTITY, 0.0)


## The route map: four coloured lines with stops.
func _line_map(at: Vector3, way: float) -> void:
	_kit.batch = "main"
	_kit.box(at, Vector3(3.3, 1.35, 0.06), TRAIN_CREAM, Basis.IDENTITY, 0.0)
	var front := at + Vector3(0, 0, way * 0.04)
	var paints := [TRAIN, Color("2F6F86"), EDGE, Color("6F4A86")]
	for i in 4:
		var y := -0.42 + i * 0.27
		var bend := -0.7 + i * 0.45
		_kit.box(front + Vector3((bend - 1.5) * 0.5, y, 0), Vector3(bend + 1.5, 0.07, 0.02), paints[i], Basis.IDENTITY, 0.0)
		_kit.box(front + Vector3((bend + 1.5) * 0.5, y + (0.13 if i < 2 else -0.13), 0.0), Vector3(1.5 - bend, 0.07, 0.02), paints[i], Basis.IDENTITY, 0.0)
		_kit.box(front + Vector3(bend, y + (0.065 if i < 2 else -0.065), 0.0), Vector3(0.07, 0.20, 0.02), paints[i], Basis.IDENTITY, 0.0)
		for k in 5:
			var x := -1.35 + k * 0.62
			_kit.box(front + Vector3(x, y if x < bend else y + (0.13 if i < 2 else -0.13), way * 0.012), Vector3(0.12, 0.12, 0.02), INK, Basis(Vector3.BACK, PI * 0.25), 0.0)


# --- Bridge and stairs --------------------------------------------------------------------------------

func _stairs(s: float, x: float) -> void:
	const HALF := 1.1
	var foot := Vector3(x, 0, s * (STAIR_Z + STAIR_RUN))
	var head := Vector3(x, HIGH, s * STAIR_Z)
	_wedge(foot, head, Vector3(HALF, 0, 0))
	_kit.batch = "main"
	const COUNT := 18
	for i in COUNT:
		var top := HIGH * (i + 0.62) / COUNT
		var z := s * (STAIR_Z + STAIR_RUN * (1.0 - (i + 0.5) / COUNT))
		var tint := TILE_DARK if i % 2 else TILE_DARK.lightened(0.06)
		_kit.box(Vector3(x, top * 0.5, z), Vector3(HALF * 2, top, STAIR_RUN / COUNT + 0.01), tint, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(x, top - 0.03, z + s * STAIR_RUN * 0.5 / COUNT), Vector3(HALF * 2 + 0.01, 0.07, 0.03), EDGE, Basis.IDENTITY, 0.0)
	# Solid sides follow the slope, tiled like the walls.
	for e: float in [-1.0, 1.0]:
		var side := x + e * (HALF + 0.09)
		var a := Vector3(side, 1.05, foot.z)
		var b := Vector3(side, HIGH + 1.05, head.z)
		_hull(PackedVector3Array([
			Vector3(side - 0.09, 0, foot.z), Vector3(side + 0.09, 0, foot.z), Vector3(side - 0.09, 0, head.z), Vector3(side + 0.09, 0, head.z),
			a + Vector3(-0.09, 0, 0), a + Vector3(0.09, 0, 0), b + Vector3(-0.09, 0, 0), b + Vector3(0.09, 0, 0),
		]))
		for face: float in [-1.0, 1.0]:
			var f := side + face * 0.09
			_kit.quad(Vector3(f, 0, foot.z), Vector3(f, 0, head.z), Vector3(f, HIGH + 0.72, head.z), Vector3(f, 0.72, foot.z), Vector3(face, 0, 0), TILE if face == e else TILE_DARK)
			_kit.quad(Vector3(f + face * 0.01, HIGH + 0.02, head.z), Vector3(f + face * 0.01, 0.02, foot.z), Vector3(f + face * 0.01, 0.34, foot.z), Vector3(f + face * 0.01, HIGH + 0.34, head.z), Vector3(face, 0, 0), VAULT)
			_kit.quad(Vector3(f, HIGH + 0.72, head.z), Vector3(f, 0.72, foot.z), Vector3(f, 1.05, foot.z), Vector3(f, HIGH + 1.05, head.z), Vector3(face, 0, 0), TILE_DARK)
		_kit.quad(Vector3(side - 0.09, 0, foot.z), Vector3(side + 0.09, 0, foot.z), Vector3(side + 0.09, 1.05, foot.z), Vector3(side - 0.09, 1.05, foot.z), Vector3(0, 0, s), TILE)
		_kit.tube(a + Vector3.UP * 0.02, b + Vector3.UP * 0.02, 0.10, STEEL, 8)
		_kit.batch = "main"


func _bridge() -> void:
	var x0 := -15.6
	var x1 := 0.8
	_block(Vector3(x0, HIGH - 0.3, -STAIR_Z), Vector3(x1, HIGH, STAIR_Z))
	_kit.batch = "main"
	_kit.ground_shade = false
	_kit.box(Vector3((x0 + x1) * 0.5, HIGH - 0.15, 0), Vector3(x1 - x0, 0.29, STAIR_Z * 2), STEEL_DARK, Basis.IDENTITY, 0.0)
	_kit.batch = "floor"
	for i in 16:
		for k in 3:
			var x := x0 + i * (x1 - x0) / 16.0
			_flat(x + 0.02, -STAIR_Z + k * 1.133 + 0.02, x + (x1 - x0) / 16.0 - 0.02, -STAIR_Z + k * 1.133 + 1.11, HIGH + 0.004, FLOOR_A if (i + k) % 2 else FLOOR_B)
	# Parapets between the stairs, and across both ends.
	for s: float in [1.0, -1.0]:
		_parapet(Vector3(-13.1, HIGH, s * (STAIR_Z - 0.09)), Vector3(-1.7, HIGH, s * (STAIR_Z - 0.09)))
	_parapet(Vector3(x0 + 0.09, HIGH, -STAIR_Z), Vector3(x0 + 0.09, HIGH, STAIR_Z))
	_parapet(Vector3(x1 - 0.09, HIGH, -STAIR_Z), Vector3(x1 - 0.09, HIGH, STAIR_Z))
	# Deep side beams and legs.
	_kit.batch = "main"
	for s: float in [1.0, -1.0]:
		_kit.box(Vector3((x0 + x1) * 0.5, HIGH - 0.24, s * (STAIR_Z + 0.02)), Vector3(x1 - x0, 0.52, 0.14), STEEL, Basis.IDENTITY, 0.0)
		for i in 14:
			_kit.box(Vector3(-12.6 + i * 0.82, HIGH - 0.24, s * (STAIR_Z + 0.10)), Vector3(0.10, 0.44, 0.05), STEEL_DARK, Basis.IDENTITY, 0.0)
		for x: float in [-10.15, -5.45]:
			_pillar(Vector3(x, 0, s * (STAIR_Z - 0.25)), 0.2, HIGH)
			_kit.tube(Vector3(x, 0, s * (STAIR_Z - 0.25)), Vector3(x, HIGH - 0.2, s * (STAIR_Z - 0.25)), 0.17, STEEL, 12)
			_kit.box(Vector3(x, 0.14, s * (STAIR_Z - 0.25)), Vector3(0.5, 0.28, 0.5), INK, Basis.IDENTITY, 0.04)
	_kit.ground_shade = true
	# The station clock hangs over the island: the landmark everyone can point to.
	_clock(Vector3(-3.4, 6.0, 0))


func _parapet(a: Vector3, b: Vector3) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var mid := (a + b) * 0.5
	_solid(mid + Vector3.UP * 0.52, Vector3(along.length(), 1.04, 0.18), turn)
	_kit.batch = "main"
	_kit.box(mid + Vector3.UP * 0.48, Vector3(along.length(), 0.84, 0.10), TILE, turn, 0.0)
	_kit.box(mid + Vector3.UP * 0.30, Vector3(along.length(), 0.26, 0.12), VAULT, turn, 0.0)
	_kit.box(mid + Vector3.UP * 1.0, Vector3(along.length(), 0.10, 0.20), STEEL, turn, 0.0)
	var count := maxi(1, roundi(along.length() / 1.4))
	for i in count + 1:
		_kit.box(a.lerp(b, float(i) / count) + Vector3.UP * 0.5, Vector3(0.12, 1.0, 0.18), STEEL_DARK, turn, 0.0)


func _clock(at: Vector3) -> void:
	_kit.batch = "main"
	_kit.ground_shade = false
	_kit.tube(at + Vector3.UP * 1.0, Vector3(at.x, 9.0, at.z), 0.07, STEEL_DARK, 8)
	_kit.box(at + Vector3.UP * 1.05, Vector3(0.7, 0.24, 0.7), STEEL, Basis.IDENTITY, 0.04)
	for s: float in [1.0, -1.0]:
		var turn := Basis(Vector3.UP, 0.0 if s > 0.0 else PI)
		_kit.batch = "main"
		_kit.tube(at + Vector3(0, 0, s * 0.02), at + Vector3(0, 0, s * 0.34), 1.05, STEEL, 28)
		_kit.batch = "glow"
		_kit.tube(at + Vector3(0, 0, s * 0.34), at + Vector3(0, 0, s * 0.37), 0.90, Color("F4E6C2"), 28)
		_kit.batch = "main"
		for i in 12:
			var way := turn * Vector3(sin(TAU * i / 12.0), cos(TAU * i / 12.0), 0)
			_kit.box(at + way * 0.74 + Vector3(0, 0, s * 0.385), Vector3(0.07, 0.20 if i % 3 else 0.28, 0.02), INK, turn * Basis(Vector3.BACK, -TAU * i / 12.0), 0.0)
		# Ten past twelve, the last train.
		for hand: Array in [[0.09, 0.46, 0.11], [1.05, 0.68, 0.075]]:
			var way := turn * Vector3(sin(hand[0]), cos(hand[0]), 0)
			_kit.box(at + way * hand[1] * 0.45 + Vector3(0, 0, s * 0.40), Vector3(hand[2], hand[1], 0.02), INK, turn * Basis(Vector3.BACK, -hand[0]), 0.0)
	_kit.ground_shade = true


# --- Train --------------------------------------------------------------------------------------------------

func _train() -> void:
	var w := CAR_HALF
	# Two car joints; the ends run on into the tunnels.
	var joints := [-END - 0.2, -6.6, 6.6, END + 0.2]
	_block(Vector3(CAR - w - 0.12, LOW, -END), Vector3(CAR + w + 0.12, 0, END))
	_block(Vector3(CAR - w, 2.55, -END), Vector3(CAR + w, 3.05, END))
	_kit.batch = "main"
	_kit.ground_shade = false
	_kit.box(Vector3(CAR, 0.004, 0), Vector3(w * 2 - 0.1, 0.012, END * 2), INSIDE.darkened(0.35), Basis.IDENTITY, 0.0)
	for i in 38:
		_kit.box(Vector3(CAR, 0.013, -END + 0.5 + i * 1.02), Vector3(w * 2 - 0.5, 0.008, 0.06), INSIDE.darkened(0.5), Basis.IDENTITY, 0.0)
	for c in 3:
		var z0: float = joints[c] + 0.12
		var z1: float = joints[c + 1] - 0.12
		var mid := (z0 + z1) * 0.5
		var long := z1 - z0
		# Rounded roof in five facets, with vents.
		var ring := [Vector2(-w, 2.55), Vector2(-w + 0.12, 2.86), Vector2(-w * 0.55, 3.10), Vector2(w * 0.55, 3.10), Vector2(w - 0.12, 2.86), Vector2(w, 2.55)]
		for i in 5:
			var p: Vector2 = ring[i]
			var q: Vector2 = ring[i + 1]
			var out := Vector3((p + q).x, 0.6 + (p + q).y * 0.2, 0)
			_kit.quad(Vector3(CAR + p.x, p.y, z0), Vector3(CAR + q.x, q.y, z0), Vector3(CAR + q.x, q.y, z1), Vector3(CAR + p.x, p.y, z1), out, TRAIN_ROOF if i % 2 else TRAIN_ROOF.lightened(0.08))
		for k in 3:
			_kit.box(Vector3(CAR, 3.17, z0 + long * (k + 0.5) / 3.0), Vector3(1.1, 0.18, 1.5), TRAIN_ROOF.darkened(0.2), Basis.IDENTITY, 0.04)
		# Inside: ceiling and a bright strip.
		_kit.quad(Vector3(CAR - w, 2.54, z0), Vector3(CAR + w, 2.54, z0), Vector3(CAR + w, 2.54, z1), Vector3(CAR - w, 2.54, z1), Vector3.DOWN, INSIDE)
		_kit.batch = "glow"
		_kit.box(Vector3(CAR, 2.51, mid), Vector3(0.34, 0.05, long - 0.8), LAMP, Basis.IDENTITY, 0.0)
		_kit.batch = "main"
		# Closed ends between the cars.
		for z: float in [z0, z1]:
			if absf(z) > END - 0.5:
				continue
			_block(Vector3(CAR - w, 0, z - 0.08), Vector3(CAR + w, 2.6, z + 0.08))
			_kit.box(Vector3(CAR, 1.3, z), Vector3(w * 2, 2.6, 0.12), INSIDE, Basis.IDENTITY, 0.0)
			var face := signf(mid - z)
			_kit.box(Vector3(CAR, 1.05, z + face * 0.07), Vector3(0.95, 2.1, 0.05), SEAT, Basis.IDENTITY, 0.0)
			_kit.box(Vector3(CAR, 1.55, z + face * 0.10), Vector3(0.5, 0.6, 0.03), INK, Basis.IDENTITY, 0.0)
		for e: float in [-1.0, 1.0]:
			_car_side(e, z0, z1)
	# Black bellows fill the joints.
	for z: float in [-6.6, 6.6]:
		for k in 3:
			_kit.box(Vector3(CAR, 1.42, z - 0.1 + k * 0.1), Vector3(w * 2 - 0.25 - (k % 2) * 0.12, 2.9, 0.06), INK, Basis.IDENTITY, 0.0)
	_kit.ground_shade = true


## One side of one car: wall panels with lit windows between open doors.
func _car_side(e: float, z0: float, z1: float) -> void:
	var cuts: Array = [[z0, 0.0]]
	var doors: Array = []
	for d: float in DOORS:
		for s: float in [1.0, -1.0]:
			if d * s > z0 and d * s < z1:
				doors.append(d * s)
	doors.sort()
	const HALF := 0.95
	var x := CAR + e * (CAR_HALF - 0.05)
	var from := z0
	for d: float in doors + [INF]:
		var to: float = minf(d - HALF, z1)
		_panel(e, x, from, to)
		if d == INF:
			break
		from = d + HALF
		# Lintel, threshold and the two leaves slid back over the panels.
		_block(Vector3(x - 0.06, 2.12, d - HALF), Vector3(x + 0.06, 2.6, d + HALF))
		_kit.box(Vector3(x, 2.36, d), Vector3(0.12, 0.48, HALF * 2), TRAIN, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(x, 0.012, d), Vector3(0.34, 0.024, HALF * 2), EDGE, Basis.IDENTITY, 0.0)
		for k: float in [-1.0, 1.0]:
			_kit.box(Vector3(x + e * 0.09, 1.06, d + k * (HALF + 0.42)), Vector3(0.06, 2.1, 0.84), TRAIN_CREAM, Basis.IDENTITY, 0.0)
			_kit.box(Vector3(x + e * 0.125, 1.45, d + k * (HALF + 0.42)), Vector3(0.02, 0.86, 0.5), INK, Basis.IDENTITY, 0.0)
			_kit.box(Vector3(x + e * 0.02, 1.06, d + k * (HALF + 0.02)), Vector3(0.18, 2.12, 0.07), STEEL, Basis.IDENTITY, 0.0)
		_kit.batch = "glow"
		_kit.box(Vector3(x + e * 0.08, 2.36, d), Vector3(0.05, 0.10, 0.5), EDGE, Basis.IDENTITY, 0.0)
		_kit.batch = "main"


func _panel(e: float, x: float, from: float, to: float) -> void:
	if to - from < 0.1:
		return
	_block(Vector3(x - 0.06, 0, from), Vector3(x + 0.06, 2.6, to))
	var mid := (from + to) * 0.5
	var long := to - from
	_kit.box(Vector3(x, 0.45, mid), Vector3(0.12, 0.90, long), TRAIN, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(x, 1.42, mid), Vector3(0.11, 1.05, long), TRAIN_CREAM, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(x, 2.27, mid), Vector3(0.12, 0.66, long), TRAIN, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(x + e * 0.065, 0.12, mid), Vector3(0.02, 0.24, long), TRAIN_DARK, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(x + e * 0.065, 0.82, mid), Vector3(0.02, 0.07, long), TRAIN_CREAM, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(x - e * 0.065, 1.3, mid), Vector3(0.01, 2.5, long), INSIDE, Basis.IDENTITY, 0.0)
	var room := long - 1.9
	if room < 0.7:
		return
	var count := maxi(1, roundi(room / 1.35))
	for i in count:
		var z := mid - room * 0.5 + (i + 0.5) * room / count
		_kit.batch = "glow"
		_kit.box(Vector3(x, 1.46, z), Vector3(0.155, 0.74, room / count - 0.24), WINDOW, Basis.IDENTITY, 0.0)
		_kit.batch = "main"
		_kit.box(Vector3(x, 1.70, z), Vector3(0.17, 0.05, room / count - 0.24), TRAIN_CREAM, Basis.IDENTITY, 0.0)
	# A bench on one side only, so the aisle stays wide.
	if e > 0.0:
		_solid(Vector3(x - e * 0.32, 0.24, mid), Vector3(0.5, 0.48, room))
		_kit.box(Vector3(x - e * 0.32, 0.40, mid), Vector3(0.52, 0.16, room), SEAT, Basis.IDENTITY, 0.04)
		_kit.box(Vector3(x - e * 0.12, 0.74, mid), Vector3(0.12, 0.56, room), SEAT.darkened(0.15), Basis.IDENTITY, 0.04)
		_kit.box(Vector3(x - e * 0.34, 0.16, mid), Vector3(0.40, 0.32, room - 0.1), INK, Basis.IDENTITY, 0.0)


# --- East track: works wagons and slopes ----------------------------------------------------------------------

func _wagon(s: float) -> void:
	var z0: float = WAGON[0]
	var z1: float = WAGON[1]
	var mid := s * (z0 + z1) * 0.5
	_block(Vector3(ISLE_E, LOW, s * z0), Vector3(FAR_E, 0, s * z1))
	_kit.batch = "main"
	_kit.shade_floor = LOW
	_kit.box(Vector3(6.1, -0.16, mid), Vector3(3.76, 0.30, z1 - z0), STEEL, Basis.IDENTITY, 0.03)
	_kit.box(Vector3(6.1, -0.55, mid), Vector3(2.6, 0.5, z1 - z0 - 0.5), STEEL_DARK, Basis.IDENTITY, 0.03)
	for i in 9:
		_kit.box(Vector3(6.1, 0.004, s * (z0 + 0.25 + i * 0.462)), Vector3(3.70, 0.02, 0.42), SLEEPER.lightened(0.18 + 0.05 * (i % 3)), Basis.IDENTITY, 0.0)
	for z: float in [z0 + 0.8, z1 - 0.8]:
		for x: float in [5.38, 6.82]:
			_kit.tube(Vector3(x - 0.07, LOW + 0.42, s * z), Vector3(x + 0.07, LOW + 0.42, s * z), 0.34, INK, 16)
	# The slope down to the track, timber on a steel frame.
	var high := Vector3(6.1, 0, s * z0)
	var low := Vector3(6.1, LOW, s * (z0 - 2.4))
	_wedge(low, high, Vector3(1.88, 0, 0), 0.2)
	var along := (high - low).normalized()
	var up := along.cross(Vector3.RIGHT)
	if up.y < 0.0:
		up = -up
	var turn := Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up))
	for i in 9:
		_kit.box(low.lerp(high, (i + 0.5) / 9.0) - up * 0.02, Vector3(3.6, 0.07, 0.27), SLEEPER.lightened(0.15 + 0.06 * (i % 2)), turn, 0.0)
	for e: float in [-1.0, 1.0]:
		_kit.box(low.lerp(high, 0.5) + Vector3(e * 1.82, -0.02, 0), Vector3(0.12, 0.2, low.distance_to(high)), STEEL, turn, 0.0)
	_kit.shade_floor = 0.0
	# Work gear on the wagon's outer edge.
	_crate(Vector3(5.1, 0, s * 12.75), Vector3(1.5, 1.15, 0.9), Color("3F8E86"))
	_drum(Vector3(7.3, 0, s * 12.9), 0.36, TRAIN)
	# A sleeper pile in the track gives cover.
	var pile := Vector3(7.15, LOW, s * 2.95)
	_solid(pile + Vector3.UP * 0.52, Vector3(1.3, 1.04, 1.9))
	_kit.batch = "props"
	for layer in 4:
		for k in 4:
			if layer % 2:
				_kit.box(pile + Vector3(0, 0.13 + layer * 0.26, -0.72 + k * 0.48), Vector3(1.3, 0.24, 0.40), SLEEPER.lightened(0.06 * (k % 2)), Basis.IDENTITY, 0.03)
			elif k < 3:
				_kit.box(pile + Vector3(-0.44 + k * 0.44, 0.13 + layer * 0.26, 0), Vector3(0.38, 0.24, 1.9), SLEEPER.lightened(0.05 * (k % 2)), Basis.IDENTITY, 0.03)


func _crate(at: Vector3, size: Vector3, tint: Color) -> void:
	_solid(at + Vector3.UP * size.y * 0.5, size)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * size.y * 0.5, size, tint, Basis.IDENTITY, 0.05)
	_kit.box(at + Vector3.UP * (size.y - 0.07), size * Vector3(1.03, 0, 1.03) + Vector3(0, 0.12, 0), tint.darkened(0.2), Basis.IDENTITY, 0.03)
	for e: float in [-0.32, 0.32]:
		_kit.box(at + Vector3(size.x * e, size.y * 0.5, 0), Vector3(0.12, size.y * 0.96, size.z + 0.05), tint.darkened(0.28), Basis.IDENTITY, 0.0)


func _drum(at: Vector3, radius: float, tint: Color) -> void:
	_pillar(at, radius, 0.9)
	_kit.batch = "props"
	_kit.tube(at, at + Vector3.UP * 0.9, radius, tint, 14)
	for y: float in [0.06, 0.32, 0.6, 0.86]:
		_kit.tube(at + Vector3.UP * (y - 0.03), at + Vector3.UP * (y + 0.03), radius + 0.025, tint.darkened(0.2), 14)


# --- Platform furniture ------------------------------------------------------------------------------------------

func _fittings(s: float) -> void:
	# Fat advertising drums stand like chess pieces and cut the long views.
	_ad_drum(Vector3(-4.75, 0, s * 11.6), 0)
	_ad_drum(Vector3(-2.75, 0, s * 6.3), 1)
	_ad_drum(Vector3(1.55, 0, s * 8.1), 2)
	_ad_drum(Vector3(-10.35, 0, s * 12.3), 3)
	_ad_drum(Vector3(-10.35, 0, s * 6.6), 4)
	# West platform: a tiled kiosk against the wall.
	_kiosk(Vector3(-14.3, 0, s * 12.2), s)
	_seat(Vector3(-15.45, 0, s * 16.6), 90.0)
	_seat(Vector3(1.35, 0, s * 4.6), 90.0)
	# Steps out of the short dead end behind the wagon.
	_mass(Vector3(4.5, LOW, s * 13.4), Vector3(7.7, LOW + 0.75, s * 14.3), STEEL_DARK)
	# East platform: columns, vending wall and bins.
	for z: float in [15.6, 8.2]:
		_column(Vector3(11.3, 0, s * z))
	_block(Vector3(9.9, 0, s * 7.2 - 0.55), Vector3(11.0, 2.1, s * 7.2 + 0.55))
	_kit.batch = "props"
	_kit.box(Vector3(10.45, 1.05, s * 7.2), Vector3(1.1, 2.1, 1.1), TRAIN, Basis.IDENTITY, 0.07)
	for way: float in [1.0, -1.0]:
		_kit.box(Vector3(10.45, 1.2, s * 7.2 + way * 0.55), Vector3(0.86, 1.4, 0.05), INK, Basis.IDENTITY, 0.0)
		for r in 4:
			for k in 4:
				_kit.box(Vector3(10.45 - 0.3 + k * 0.2, 0.75 + r * 0.32, s * 7.2 + way * 0.58), Vector3(0.12, 0.2, 0.05), POSTERS[(r + k) % 5], Basis.IDENTITY, 0.0)
	_crate(Vector3(14.6, 0, s * 9.4), Vector3(1.4, 1.1, 1.6), Color("4C6FAE"))
	_crate(Vector3(13.5, 0, s * 14.2), Vector3(1.8, 1.1, 1.1), Color("D9794A"))
	_seat(Vector3(15.05, 0, s * 12.3), -90.0)
	for x: float in [-13.4, 12.2]:
		_hanging_sign(Vector3(x, 0, s * 10.6), "PLATFORM 1" if x < 0.0 else "PLATFORM 3")
	_hanging_sign(Vector3(-3.9, 0, s * 10.0), "PLATFORM 2")


func _ad_drum(at: Vector3, pick: int) -> void:
	_pillar(at, 0.72, 2.75)
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.32, 0.78, INK, 18)
	_kit.tube(at + Vector3.UP * 0.32, at + Vector3.UP * 0.42, 0.75, STEEL, 18)
	_kit.tube(at + Vector3.UP * 0.42, at + Vector3.UP * 2.35, 0.66, TRAIN_CREAM, 18, -1.0, false)
	_kit.tube(at + Vector3.UP * 2.35, at + Vector3.UP * 2.60, 0.80, VAULT, 18)
	_kit.tube(at + Vector3.UP * 2.60, at + Vector3.UP * 2.95, 0.74, STEEL, 18, 0.12)
	# Three curved bills round the drum.
	for i in 3:
		var tint: Color = POSTERS[(pick + i) % 5]
		var other: Color = POSTERS[(pick + i + 2) % 5]
		for k in 5:
			var a := TAU * (i * 6 + k) / 18.0
			var b := TAU * (i * 6 + k + 1) / 18.0
			var p := Vector3(cos(a), 0, sin(a)) * 0.675
			var q := Vector3(cos(b), 0, sin(b)) * 0.675
			_kit.quad(at + p + Vector3.UP * 0.62, at + q + Vector3.UP * 0.62, at + q + Vector3.UP * 2.15, at + p + Vector3.UP * 2.15, p + q, tint)
			_kit.quad(at + p * 1.01 + Vector3.UP * (0.85 + 0.12 * k), at + q * 1.01 + Vector3.UP * (0.85 + 0.12 * k), at + q * 1.01 + Vector3.UP * (1.25 + 0.12 * k), at + p * 1.01 + Vector3.UP * (1.25 + 0.12 * k), p + q, other)


func _column(at: Vector3) -> void:
	_pillar(at, 0.42, 7.0)
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.4, 0.48, INK, 16)
	_kit.tube(at + Vector3.UP * 0.4, at + Vector3.UP * 5.6, 0.38, TILE, 16, -1.0, false)
	_kit.tube(at + Vector3.UP * 1.9, at + Vector3.UP * 2.35, 0.40, TRAIN, 16)
	_kit.tube(at + Vector3.UP * 5.6, at + Vector3.UP * 6.9, 0.38, RIB, 16, 1.0, false)


func _seat(at: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	_solid(at + Vector3.UP * 0.26, Vector3(2.3, 0.52, 0.55), turn)
	_kit.batch = "props"
	for k in 4:
		_kit.box(at + turn * Vector3(-0.84 + k * 0.56, 0.48, 0), Vector3(0.50, 0.09, 0.50), SEAT, turn, 0.03)
		_kit.box(at + turn * Vector3(-0.84 + k * 0.56, 0.78, -0.24), Vector3(0.50, 0.46, 0.08), SEAT, turn, 0.03)
	for e: float in [-0.8, 0.8]:
		_kit.box(at + turn * Vector3(e, 0.22, 0), Vector3(0.12, 0.44, 0.42), INK, turn, 0.0)


func _kiosk(at: Vector3, s: float) -> void:
	_solid(at + Vector3.UP * 1.35, Vector3(3.0, 2.7, 2.4))
	_kit.batch = "main"
	_kit.box(at + Vector3.UP * 0.55, Vector3(3.0, 1.1, 2.4), Color("3F8E86"), Basis.IDENTITY, 0.05)
	_kit.box(at + Vector3.UP * 1.75, Vector3(2.84, 1.4, 2.24), INK, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * 1.14, Vector3(3.24, 0.10, 2.64), STEEL, Basis.IDENTITY, 0.02)
	_kit.box(at + Vector3.UP * 2.56, Vector3(3.2, 0.42, 2.6), TRAIN_CREAM, Basis.IDENTITY, 0.05)
	for z: float in [-1.1, 1.1]:
		_kit.box(at + Vector3(1.44, 1.75, z), Vector3(0.14, 1.4, 0.14), STEEL, Basis.IDENTITY, 0.0)
	# Awning in stripes on the platform side, papers on the counter.
	for k in 6:
		_kit.box(at + Vector3(1.78, 2.22, -1.1 + k * 0.44), Vector3(0.72, 0.05, 0.44), TRAIN if k % 2 else TRAIN_CREAM, Basis(Vector3.BACK, -0.42), 0.0)
	for k in 5:
		_kit.box(at + Vector3(1.45, 1.50, -0.84 + k * 0.42), Vector3(0.05, 0.48, 0.32), POSTERS[k], Basis.IDENTITY, 0.0)
	_words("LATE EDITION", at + Vector3(1.61, 2.56, 0), 90.0, 40, INK)
	for way: float in [1.0, -1.0]:
		_words("LATE EDITION", at + Vector3(0, 2.56, way * 1.31), 0.0 if way > 0.0 else 180.0, 46, INK)


func _hanging_sign(at: Vector3, text: String) -> void:
	_kit.batch = "main"
	_kit.ground_shade = false
	var y := 3.55
	_kit.box(at + Vector3.UP * y, Vector3(2.7, 0.52, 0.16), INK, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * (y - 0.29), Vector3(2.7, 0.07, 0.18), TRAIN, Basis.IDENTITY, 0.0)
	for e: float in [-1.0, 1.0]:
		_kit.tube(at + Vector3(e, y + 0.26, 0), at + Vector3(e, y + 3.4, 0), 0.035, STEEL_DARK, 6)
	_kit.ground_shade = true
	for way: float in [1.0, -1.0]:
		_words(text, at + Vector3(0, y + 0.01, way * 0.09), 0.0 if way > 0.0 else 180.0, 52, LAMP)


# --- Control room ---------------------------------------------------------------------------------------------------

func _control_room() -> void:
	var x: float = ROOM[0]
	var half: float = ROOM[1]
	const TOP := 3.0
	_kit.batch = "main"
	# Track side: a low wall and one long window you can shoot through.
	_mass(Vector3(x - 0.12, 0, -half), Vector3(x + 0.12, 1.05, half), TILE, 0.0)
	_brick(Vector3(x - 0.15, 0, -half), Vector3(x + 0.15, 0.4, half), INK, 0.0)
	_brick(Vector3(x - 0.2, 1.02, -half), Vector3(x + 0.2, 1.12, half), STEEL, 0.0)
	_mass(Vector3(x - 0.12, 2.3, -half), Vector3(x + 0.12, TOP, half), TILE, 0.0)
	_brick(Vector3(x - 0.15, 2.5, -half), Vector3(x + 0.15, 2.76, half), TRAIN, 0.0)
	for z: float in [-half + 0.15, 0.0, half - 0.15]:
		_mass(Vector3(x - 0.14, 1.05, z - 0.15), Vector3(x + 0.14, 2.3, z + 0.15), RIB, 0.0)
	for s: float in [1.0, -1.0]:
		var z := s * half
		# End walls with a doorway beside the east wall.
		_mass(Vector3(x - 0.12, 0, z - 0.12), Vector3(12.9, TOP, z + 0.12), TILE, 0.0)
		_mass(Vector3(14.9, 0, z - 0.12), Vector3(EAST, TOP, z + 0.12), TILE, 0.0)
		_mass(Vector3(12.9, 2.25, z - 0.12), Vector3(14.9, TOP, z + 0.12), TILE, 0.0)
		_brick(Vector3(x - 0.14, 0, z - 0.15), Vector3(12.9, 0.4, z + 0.15), INK, 0.0)
		for e: float in [12.9, 14.9]:
			_brick(Vector3(e - 0.09, 0, z - 0.18), Vector3(e + 0.09, 2.3, z + 0.18), STEEL, 0.0)
		_brick(Vector3(12.8, 2.22, z - 0.18), Vector3(15.0, 2.4, z + 0.18), STEEL, 0.0)
		_words("CONTROL", Vector3(13.9, 2.68, z + s * 0.13), 0.0 if s > 0.0 else 180.0, 54, INK)
		_poster(Vector3(11.9, 1.9, z + s * 0.12), Vector3(0, 0, s), 1)
	_mass(Vector3(x - 0.35, TOP, -half - 0.3), Vector3(EAST, TOP + 0.22, half + 0.3), INK, 0.04)
	_kit.batch = "glow"
	_kit.box(Vector3(13.2, TOP - 0.03, 0), Vector3(0.3, 0.05, 4.6), Color("CFF7EC"), Basis.IDENTITY, 0.0)
	# The line diagram over the desks, lit up.
	_kit.batch = "main"
	_kit.box(Vector3(EAST - 0.08, 1.9, 0), Vector3(0.12, 1.3, 5.2), INK, Basis.IDENTITY, 0.0)
	_kit.batch = "glow"
	for i in 3:
		_kit.box(Vector3(EAST - 0.16, 1.55 + i * 0.35, 0), Vector3(0.03, 0.05, 4.6), [Color("6FE3D2"), EDGE, RED][i], Basis.IDENTITY, 0.0)
		for k in 7:
			_kit.box(Vector3(EAST - 0.18, 1.55 + i * 0.35, -2.1 + k * 0.7), Vector3(0.03, 0.13, 0.13), LAMP, Basis.IDENTITY, 0.0)
	# Desks: low, against the east wall.
	_solid(Vector3(EAST - 0.42, 0.45, 0), Vector3(0.84, 0.9, 3.4))
	_kit.batch = "props"
	_kit.box(Vector3(EAST - 0.42, 0.45, 0), Vector3(0.84, 0.9, 3.4), Color("4B5A78"), Basis.IDENTITY, 0.05)
	_kit.box(Vector3(EAST - 0.46, 0.92, 0), Vector3(0.96, 0.07, 3.5), TRAIN_CREAM, Basis.IDENTITY, 0.0)
	for k in 9:
		_kit.box(Vector3(EAST - 0.62, 0.98, -1.5 + k * 0.375), Vector3(0.18, 0.05, 0.14), POSTERS[k % 5], Basis.IDENTITY, 0.0)
