extends "res://scripts/team_site.gd"
## Harbor: a container port in fog. The west side is an open quay under a ship crane, with
## a freighter alongside. The east side is stacks with long canyons, a truck lane and a shed.
## The two ends mirror each other, so west to east it is lopsided but the teams are even.

const QUAY := Color("8E979C")
const YARD := Color("5C6872")
const YARD_WET := Color("4C5A66")
const LINE := Color("D9C27A")
const WHITE := Color("C9D0CF")
const STEEL := Color("55636E")
const STEEL_DARK := Color("2F3B46")
const CRANE := Color("D9502E")
const HULL := Color("27425A")
const KEEL := Color("8E3B33")
const RUST := Color("A9523A")
const MUSTARD := Color("C99A3B")
const TEAL := Color("3A7F84")
const NAVY := Color("355778")
const CREAM := Color("BFC0B2")
const MOSS := Color("66805C")
const FOG := Color("A9BAC4")
const PAINTS := [RUST, TEAL, NAVY, MUSTARD, CREAM, MOSS]
const LINES := ["NORDVIK", "TIDEWAY", "OSPREY", "KESTREL", "HALYARD", "MERIDIAN"]

const TALL := 2.6
const WIDE := 2.5
const EDGE := -15.6
const END := 20.0
const WALL := 11.2
const SEA := -2.7
const SUN := Vector3(0.42, 0.74, 0.52)

var _count := 0


func _init() -> void:
	map_id = "harbor"
	var blue := [Vector3(-6.4, 0, 17.6), Vector3(-3.6, 0, 18.0), Vector3(3.0, 0, 18.0), Vector3(5.8, 0, 17.6)]
	spawns = [blue, blue.map(_across)]
	zones = [Vector3(-11.7, 0, 0), Vector3(-4.2, 0, 0), Vector3(12.8, 0, 0)]
	hills = [Vector3(-4.2, 0, 0), Vector3(-11.7, 0, 0), Vector3(5.65, TALL, 0), Vector3(12.8, 0, 0)]
	sites = [Vector3(-11.6, 0, -0.7), Vector3(12.7, 0, 0.9)]
	flags = [Vector3(-0.4, 0, 18.0), Vector3(-0.4, 0, -18.0)]
	var half := {
		"yard": Vector3(-0.4, 0, 16.7), "gate": Vector3(-0.4, 0, 13.4), "mouth_w": Vector3(-9.35, 0, 15.4),
		"apron_in": Vector3(-9.4, 0, 10.6), "junction": Vector3(-4.6, 0, 10.4), "junction_e": Vector3(2.9, 0, 11.2),
		"canyon": Vector3(-4.4, 0, 5.0), "quay": Vector3(-13.9, 0, 7.2), "quay_end": Vector3(-14.2, 0, 15.8),
		"stair_foot": Vector3(5.65, 0, 11.7), "stair_low": Vector3(5.65, 0.6, 10.53), "stair_mid": Vector3(5.65, TALL * 0.5, 9.2), "stair_top": Vector3(5.65, TALL, 6.7),
		"mouth_e": Vector3(8.6, 0, 15.8), "lane": Vector3(7.85, 0, 11.2), "lane_in": Vector3(7.85, 0, 4.6),
	}
	for key: String in half:
		places["s_" + key] = half[key]
		places["n_" + key] = _across(half[key])
	places["heart"] = Vector3(-4.2, 0, 0)
	places["apron"] = Vector3(-11.7, 0, 0)
	places["under"] = Vector3(2.9, 0, 0)
	places["lane_mid"] = Vector3(8.9, 0, 0)
	places["bay"] = Vector3(12.8, 0, 0)
	places["cat"] = Vector3(5.65, TALL, 0)
	for side: String in ["s_", "n_"]:
		for pair: Array in [
			["yard", "gate"], ["yard", "mouth_w"], ["yard", "mouth_e"], ["gate", "junction"], ["gate", "junction_e"],
			["mouth_w", "apron_in"], ["mouth_w", "quay_end"], ["quay_end", "quay"], ["apron_in", "junction"],
			["junction", "junction_e"], ["junction", "canyon"], ["junction_e", "stair_foot"], ["stair_foot", "stair_low"], ["stair_low", "stair_mid"], ["stair_mid", "stair_top"],
			["stair_foot", "lane"], ["mouth_e", "lane"], ["lane", "lane_in"],
		]:
			links.append([side + pair[0], side + pair[1]])
		links.append_array([
			[side + "canyon", "heart"], [side + "quay", "apron"], [side + "apron_in", "apron"], [side + "junction_e", "under"],
			[side + "stair_top", "cat"], [side + "lane_in", "lane_mid"],
		])
	links.append_array([["apron", "heart"], ["under", "lane_mid"], ["lane_mid", "bay"]])
	var west := [Vector3(-9.4, 0, 10.6), Vector3(-11.7, 0, 0), Vector3(-9.35, 0, -15.4)]
	var east := [Vector3(8.6, 0, 15.8), Vector3(8.9, 0, 0), Vector3(8.6, 0, -15.8)]
	lanes = [west, east, east.map(_across), west.map(_across)]
	holds = [Vector3(-4.0, 0, 9.0), Vector3(-4.0, 0, -9.0)]


## The same place at the other end of the port.
static func _across(at: Vector3) -> Vector3:
	return Vector3(at.x, at.y, -at.z)


func _light() -> void:
	_sky("res://shaders/fog_sky.gdshader", {"sun_way": SUN})
	_air(FOG, Color("B4C8D6"), 0.62, FOG, 0.0135)
	var sun := _sun(SUN, Color("EAF0EE"), 0.52, 60.0)
	sun.shadow_normal_bias = 2.5
	sun.shadow_opacity = 0.72


func _build() -> void:
	_ground()
	for s: float in [1.0, -1.0]:
		_stacks(s)
		_stairs(s)
		_quay_side(s)
		_lane_side(s)
	_catwalk()
	_shed()
	_crane()
	_freighter()
	_far_port()


# --- Ground -------------------------------------------------------------------------------

func _ground() -> void:
	_block(Vector3(EDGE, -1, -END - 1), Vector3(WALL + 7, 0, END + 1))
	_kit.batch = "floor"
	_kit.ground_shade = false
	_flat(EDGE + 0.6, -END - 1, -8.4, END + 1, 0, QUAY)
	_flat(-8.4, -END - 1, WALL + 7, END + 1, 0, YARD)
	for i in 14:
		var dice := RandomNumberGenerator.new()
		dice.seed = 300 + i
		_kit.blob(Vector3(dice.randf_range(-6, 9), 0.006 + i * 0.0006, dice.randf_range(-17, 17)), Vector2(dice.randf_range(0.8, 2.6), dice.randf_range(0.5, 1.4)), 20 + i, YARD_WET)
	# Slab joints on the quay, crane rails, slot outlines and the lane arrows.
	for i in 11:
		_flat(EDGE + 0.6, -20.0 + i * 4.0 - 0.03, -8.4, -20.0 + i * 4.0 + 0.03, 0.008, QUAY.darkened(0.22))
	_flat(-8.46, -END, -8.30, END, 0.010, LINE)
	for x: float in [-14.75, -9.2]:
		_flat(x - 0.22, -END, x + 0.22, END, 0.012, STEEL_DARK)
		_flat(x - 0.06, -END, x + 0.06, END, 0.02, WHITE.darkened(0.25))
	for x: float in [7.15, 11.0]:
		_flat(x - 0.06, -END, x + 0.06, END, 0.010, LINE)
	for s: float in [1.0, -1.0]:
		for x: float in [-5.7, -2.3]:
			_flat(x - 0.05, s * 6.4 - 5.0, x + 0.05, s * 6.4 + 5.0, 0.010, WHITE.darkened(0.1))
		for i in 5:
			_flat(8.9, s * (3.4 + i * 2.6) - 0.55, 9.05, s * (3.4 + i * 2.6) + 0.55, 0.012, WHITE)
	_words("QUAY 07", Vector3(-11.9, 0.03, 17.3), 0.0, 210, WHITE, true)
	_words("QUAY 07", Vector3(-11.9, 0.03, -17.3), 180.0, 210, WHITE, true)
	_kit.ground_shade = true
	# The quay wall, its kerb, tyres and bollards.
	_kit.batch = "main"
	_brick(Vector3(EDGE, SEA - 3, -END - 30), Vector3(EDGE + 0.62, 0.02, END + 30), QUAY.darkened(0.12), 0.0)
	_mass(Vector3(EDGE, 0, -END), Vector3(EDGE + 0.34, 0.42, END), MUSTARD, 0.06)
	# Nobody falls in: the chain line stops at the kerb.
	_block(Vector3(EDGE - 0.5, 0, -END - 1), Vector3(EDGE + 0.16, 9, END + 1))
	for i in 17:
		var z := -20.0 + i * 2.5
		_kit.batch = "props"
		_kit.tube(Vector3(EDGE + 0.17, 0.4, z), Vector3(EDGE + 0.17, 1.15, z), 0.055, STEEL_DARK, 7)
		if i < 16:
			for k in 6:
				var a := float(k) / 6.0
				var b := float(k + 1) / 6.0
				for high: float in [1.08, 0.74]:
					_kit.tube(Vector3(EDGE + 0.17, high - 0.13 * sin(PI * a), z + 2.5 * a), Vector3(EDGE + 0.17, high - 0.13 * sin(PI * b), z + 2.5 * b), 0.025, WHITE, 4, -1.0, false)
		if i % 2 == 0:
			_kit.tube(Vector3(EDGE - 0.02, -1.1, z), Vector3(EDGE - 0.42, -1.1, z), 0.62, STEEL_DARK, 12)
	for z: float in [-17.0, -9.5, 9.5, 17.0]:
		_kit.tube(Vector3(EDGE + 0.72, 0, z), Vector3(EDGE + 0.72, 0.42, z), 0.17, STEEL_DARK, 10)
		_kit.tube(Vector3(EDGE + 0.72, 0.38, z), Vector3(EDGE + 0.72, 0.56, z), 0.27, STEEL_DARK, 10)


# --- Containers ----------------------------------------------------------------------------

## One container standing on `foot`. `along_x` turns it; far ones skip the small parts.
func _box_on(foot: Vector3, long: float, along_x: bool, tint: Color, name_ := "", far := false) -> void:
	var turn := Basis(Vector3.UP, PI * 0.5) if along_x else Basis.IDENTITY
	var mid := foot + Vector3.UP * TALL * 0.5
	if far:
		_kit.box(mid, Vector3(WIDE, TALL - 0.06, long - 0.1), tint, turn, 0.0)
		return
	_kit.box(mid, Vector3(WIDE - 0.14, TALL - 0.10, long - 0.12), tint, turn, 0.0)
	# Frame rails and corner posts, a shade darker, so stacked boxes read one by one.
	var rim := tint.darkened(0.24)
	for y: float in [0.07, TALL - 0.07]:
		for x: float in [-1.0, 1.0]:
			_kit.box(foot + turn * Vector3(x * (WIDE * 0.5 - 0.06), y, 0), Vector3(0.12, 0.14, long), rim, turn, 0.0)
		for z: float in [-1.0, 1.0]:
			_kit.box(foot + turn * Vector3(0, y, z * (long * 0.5 - 0.06)), Vector3(WIDE, 0.14, 0.12), rim, turn, 0.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_kit.box(mid + turn * Vector3(x * (WIDE * 0.5 - 0.07), 0, z * (long * 0.5 - 0.07)), Vector3(0.16, TALL, 0.16), rim, turn, 0.0)
	var ribs := roundi(long / 0.5)
	for x: float in [-1.0, 1.0]:
		for i in ribs:
			var z := -long * 0.5 + (i + 0.5) * long / ribs
			_kit.box(mid + turn * Vector3(x * (WIDE * 0.5 - 0.055), 0, z), Vector3(0.05, TALL - 0.28, 0.24), tint.lightened(0.07), turn, 0.0)
	for end: float in [-1.0, 1.0]:
		for x: float in [-0.75, -0.28, 0.28, 0.75]:
			_kit.box(mid + turn * Vector3(x, 0, end * (long * 0.5 - 0.02)), Vector3(0.05, TALL - 0.3, 0.06), WHITE.darkened(0.12), turn, 0.0)
		_kit.box(mid + turn * Vector3(0, 0, end * (long * 0.5 - 0.045)), Vector3(0.05, TALL - 0.3, 0.05), rim, turn, 0.0)
	if name_ != "":
		for x: float in [-1.0, 1.0]:
			_words(name_, mid + turn * Vector3(x * (WIDE * 0.5 + 0.005), 0.55, 0), rad_to_deg(PI * 0.5 * x + (PI * 0.5 if along_x else 0.0)), 120, HULL if tint == CREAM else WHITE)


## A solid stack of containers, colours picked in turn so neighbours never match.
func _stack(foot: Vector3, long: float, along_x: bool, high: int, first: int, named := true) -> void:
	_kit.batch = "stacks"
	for i in high:
		var k := posmod(first + i * 2 + (i / 3), PAINTS.size())
		_box_on(foot + Vector3.UP * TALL * i, long, along_x, PAINTS[k], LINES[k] if named and i < 2 else "")
	var size := Vector3(long, TALL * high, WIDE) if along_x else Vector3(WIDE, TALL * high, long)
	_solid(foot + Vector3.UP * TALL * high * 0.5, size)


func _stacks(s: float) -> void:
	var blue := s > 0.0
	# Row A stands between quay and canyon, two high.
	_stack(Vector3(-7.35, 0, s * 5.6), 6.0, false, 2, 0 if blue else 3)
	# The ends of the canyons are closed by boxes set crosswise.
	_stack(Vector3(-5.1, 0, s * 14.0), 6.0, true, 2 if blue else 3, 0 if blue else 1)
	_stack(Vector3(4.2, 0, s * 14.0), 6.0, true, 3 if blue else 2, 5 if blue else 0)
	# Row C carries the catwalk, one high.
	_stack(Vector3(5.65, 0, s * 4.5), 6.0, false, 1, 1 if blue else 4)
	# The yard's end wall.
	for i in 4:
		_stack(Vector3(-12.4 + i * 6.1, 0, s * (END + 1.0)), 6.0, true, [2, 3, 4, 3][i] if blue else [3, 4, 2, 3][i], [2, 0, 1, 2][i] if blue else [0, 3, 5, 3][i], false)
	_block(Vector3(EDGE - 0.5, 0, s * (END - 0.25)), Vector3(WALL + 7, 11, s * (END + 2.2)))
	# Low cover: hatch lids, spools and pallets.
	_lid(Vector3(-2.65, 0, s * 7.5), 90.0)
	_lid(Vector3(-14.05, 0, s * 2.4), 90.0)
	_spool(Vector3(1.4, 0, s * 6.4))
	_pallet(Vector3(-0.3, 0, s * 6.9), 8.0 * s, 1.15)
	_pallet(Vector3(10.0, 0, s * 18.3), -14.0 * s, 1.3)
	_pallet(Vector3(-10.0, 0, s * 18.4), 8.0 * s, 1.3)
	if blue:
		# Row B, the tall wall of the port, set once across the middle.
		_stack(Vector3(-0.65, 0, 0), 12.0, false, 3, 4)


func _lid(at: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	_solid(at + Vector3.UP * 0.6, Vector3(2.3, 1.2, 1.3), turn)
	_kit.batch = "props"
	for i in 3:
		_kit.box(at + Vector3.UP * (0.2 + i * 0.4), Vector3(2.3 - 0.04 * i, 0.32, 1.3), [CRANE.darkened(0.25), CRANE.darkened(0.12), CRANE.darkened(0.2)][i], turn, 0.05)
		_kit.box(at + Vector3.UP * (0.02 + i * 0.4), Vector3(2.0, 0.09, 1.1), STEEL_DARK, turn, 0.0)


func _spool(at: Vector3) -> void:
	_pillar(at, 0.78, 1.25)
	_kit.batch = "props"
	_kit.tube(at, at + Vector3.UP * 0.12, 0.8, MUSTARD.darkened(0.2), 16)
	_kit.tube(at + Vector3.UP * 0.12, at + Vector3.UP * 1.13, 0.6, STEEL_DARK, 14)
	for i in 6:
		_kit.tube(at + Vector3.UP * (0.18 + i * 0.16), at + Vector3.UP * (0.28 + i * 0.16), 0.64, NAVY, 14)
	_kit.tube(at + Vector3.UP * 1.13, at + Vector3.UP * 1.25, 0.8, MUSTARD.darkened(0.1), 16)


func _pallet(at: Vector3, yaw: float, tall: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	_solid(at + Vector3.UP * tall * 0.5, Vector3(1.5, tall, 1.2), turn)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.08, Vector3(1.5, 0.14, 1.2), MUSTARD.darkened(0.35), turn, 0.0)
	for i in 4:
		var spot := Vector3((i % 2 - 0.5) * 0.72, 0.15 + (tall - 0.15) * (0.25 + 0.5 * (i / 2)), 0)
		_kit.box(at + turn * spot, Vector3(0.68, (tall - 0.15) * 0.48, 1.08), CREAM.darkened(0.05 + 0.06 * (i % 3)), turn, 0.05)
	_kit.box(at + Vector3.UP * (tall * 0.55), Vector3(1.47, 0.09, 1.12), TEAL, turn, 0.0)


# --- Upper route ------------------------------------------------------------------------------

func _stairs(s: float) -> void:
	var low := Vector3(5.65, 0, s * 10.9)
	var high := Vector3(5.65, TALL, s * 7.5)
	_wedge(low, high, Vector3(1.05, 0, 0))
	_kit.batch = "steel"
	for i in 13:
		var t := (i + 0.5) / 13.0
		_kit.box(low.lerp(high, t) + Vector3.UP * 0.06, Vector3(2.0, 0.07, 0.30), STEEL.lightened(0.12), Basis.IDENTITY, 0.0)
		_kit.box(low.lerp(high, t) + Vector3(0, 0.07, s * 0.14), Vector3(2.0, 0.08, 0.04), MUSTARD, Basis.IDENTITY, 0.0)
	var run := high - low
	var tilt := Basis(Vector3.RIGHT, atan2(-run.y, absf(run.z)) * -s)
	for x: float in [-1.06, 1.06]:
		_kit.box(low.lerp(high, 0.5) + Vector3(x, -0.10, 0), Vector3(0.09, 0.30, run.length()), CRANE, tilt, 0.0)
		# A solid sheet under each side keeps players out from below.
		_kit.quad(low + Vector3(x, 0, 0), high + Vector3(x, -0.1, 0), Vector3(high.x + x, 0, high.z), low + Vector3(x, 0, 0), Vector3(x, 0, 0), STEEL_DARK)
		for i in 4:
			var foot := low.lerp(high, i / 3.0) + Vector3(x, 0, 0)
			_kit.tube(foot, foot + Vector3.UP * 1.0, 0.04, WHITE, 6)
		_kit.tube(low + Vector3(x, 1.0, 0), high + Vector3(x, 1.0, 0), 0.045, WHITE, 6)
		_kit.tube(low + Vector3(x, 0.55, 0), high + Vector3(x, 0.55, 0), 0.03, WHITE, 6)
		_wedge(low + Vector3(x, 1.0, 0), high + Vector3(x, 1.0, 0), Vector3(0.05, 0, 0), 1.0)


func _rail(a: Vector3, b: Vector3) -> void:
	var mid := (a + b) * 0.5
	var run := b - a
	_solid(mid + Vector3.UP * 0.55, Vector3(maxf(0.1, absf(run.x)), 1.1, maxf(0.1, absf(run.z))))
	_kit.batch = "steel"
	var posts := maxi(1, roundi(run.length() / 1.5))
	for i in posts + 1:
		var foot := a.lerp(b, float(i) / posts)
		_kit.tube(foot, foot + Vector3.UP * 1.08, 0.04, WHITE, 6)
	for y: float in [1.08, 0.72]:
		_kit.tube(a + Vector3.UP * y, b + Vector3.UP * y, 0.04, WHITE, 6)
	# Kick plates make the rail real cover at knee height.
	_kit.box(mid + Vector3.UP * 0.24, Vector3(maxf(0.05, absf(run.x)), 0.46, maxf(0.05, absf(run.z))), CRANE, Basis.IDENTITY, 0.0)


func _catwalk() -> void:
	# Grating over the row, with a bridge across the gap in its middle.
	_block(Vector3(4.4, TALL - 0.24, -1.6), Vector3(6.9, TALL, 1.6))
	_kit.batch = "steel"
	_brick(Vector3(4.4, TALL - 0.24, -1.55), Vector3(6.9, TALL - 0.02, 1.55), STEEL_DARK, 0.03)
	for i in 38:
		var z := -7.4 + i * 0.4
		_kit.box(Vector3(5.65, TALL + 0.005, z), Vector3(2.36, 0.035, 0.31), STEEL.lightened(0.10 if i % 2 else 0.05), Basis.IDENTITY, 0.0)
	for z: float in [-1.5, 1.5]:
		_kit.box(Vector3(5.65, TALL - 0.36, z), Vector3(2.5, 0.24, 0.16), CRANE, Basis.IDENTITY, 0.0)
	for x: float in [4.46, 6.84]:
		for s: float in [1.0, -1.0]:
			_rail(Vector3(x, TALL, s * 7.45), Vector3(x, TALL, s * 5.2))
			_rail(Vector3(x, TALL, s * 3.6), Vector3(x, TALL, s * (1.2 if x < 5.0 else 1.5)))
	# The bridge runs on over the truck lane into the shed's loft.
	_block(Vector3(6.9, TALL - 0.24, -1.1), Vector3(14.8, TALL, 1.1))
	_kit.batch = "steel"
	_brick(Vector3(6.9, TALL - 0.24, -1.1), Vector3(14.8, TALL - 0.02, 1.1), STEEL_DARK, 0.03)
	for i in 19:
		_kit.box(Vector3(7.1 + i * 0.41, TALL + 0.005, 0), Vector3(0.32, 0.035, 2.1), STEEL.lightened(0.10 if i % 2 else 0.05), Basis.IDENTITY, 0.0)
	for s: float in [1.0, -1.0]:
		_rail(Vector3(6.9, TALL, s * 1.12), Vector3(14.75, TALL, s * 1.12))
		_kit.box(Vector3(10.85, TALL - 0.30, s * 1.06), Vector3(7.9, 0.34, 0.12), CRANE, Basis.IDENTITY, 0.0)
	_words("MAX 2.3 m", Vector3(9.05, TALL - 0.28, 1.13), 0.0, 48, WHITE)
	_words("MAX 2.3 m", Vector3(9.05, TALL - 0.28, -1.13), 180.0, 48, WHITE)


# --- Quay, truck lane and shed -------------------------------------------------------------------

func _quay_side(s: float) -> void:
	# A box on a trailer, splitting the apron in two at each end.
	_trailer(Vector3(-11.8, 0, s * 12.2), 0 if s > 0.0 else 1, s)


func _wheel(at: Vector3, radius: float) -> void:
	_kit.tube(at - Vector3(0.17, 0, 0), at + Vector3(0.17, 0, 0), radius, STEEL_DARK.darkened(0.3), 12)
	_kit.tube(at - Vector3(0.19, 0, 0), at + Vector3(0.19, 0, 0), radius * 0.5, WHITE.darkened(0.2), 9)


func _trailer(at: Vector3, tint: int, s: float) -> void:
	_kit.batch = "stacks"
	_box_on(at + Vector3.UP * 1.0, 6.0, false, [MUSTARD, TEAL][tint], ["KESTREL", "TIDEWAY"][tint])
	_solid(at + Vector3.UP * 1.8, Vector3(WIDE, 3.6, 6.0))
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.86, Vector3(2.1, 0.24, 6.1), STEEL_DARK, Basis.IDENTITY, 0.03)
	_kit.box(at + Vector3.UP * 0.55, Vector3(1.2, 0.4, 5.4), STEEL_DARK.darkened(0.2), Basis.IDENTITY, 0.0)
	for z: float in [-2.2, -1.2, 1.9]:
		for x: float in [-0.95, 0.95]:
			_wheel(at + Vector3(x, 0.48, z * s), 0.48)


func _lane_side(s: float) -> void:
	# East wall: stacks along the lane, with a truck parked against them.
	for i in 3:
		_stack(Vector3(WALL + 1.25, 0, s * (8.2 + i * 6.05)), 5.95, false, [3, 2, 4][i] if s > 0.0 else [2, 4, 3][i], [3, 5, 0][i] if s > 0.0 else [1, 2, 4][i], i == 0)
	_block(Vector3(WALL, 0, s * 5.2), Vector3(WALL + 1, 11, s * (END + 1)))
	_truck(Vector3(9.95, 0, s * 9.0), s)
	_pallet(Vector3(10.2, 0, s * 4.3), 6.0 * s, 1.2)


## A yard tractor with an empty flatbed: chest-high bed, tall cab.
func _truck(at: Vector3, s: float) -> void:
	_solid(at + Vector3(0, 0.62, s * 1.1), Vector3(2.3, 1.24, 5.0))
	_solid(at + Vector3(0, 1.35, -s * 2.3), Vector3(2.3, 2.7, 1.9))
	_kit.batch = "props"
	var paint := CRANE if s > 0.0 else TEAL
	_kit.box(at + Vector3(0, 1.08, s * 1.1), Vector3(2.3, 0.30, 5.0), STEEL, Basis.IDENTITY, 0.04)
	_kit.box(at + Vector3(0, 0.75, s * 0.4), Vector3(1.1, 0.4, 6.0), STEEL_DARK, Basis.IDENTITY, 0.0)
	for i in 8:
		_kit.box(at + Vector3(0, 1.24, s * (-1.1 + i * 0.62)), Vector3(2.2, 0.03, 0.5), MUSTARD.darkened(0.3 + 0.05 * (i % 2)), Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(0, 1.05, -s * 2.3), Vector3(2.3, 1.1, 1.9), paint, Basis.IDENTITY, 0.12)
	_kit.box(at + Vector3(0, 2.05, -s * 2.25), Vector3(2.1, 1.3, 1.6), paint.lightened(0.05), Basis.IDENTITY, 0.14)
	_kit.box(at + Vector3(0, 2.12, -s * 2.36), Vector3(1.86, 0.62, 1.46), Color("3D5B6E"), Basis.IDENTITY, 0.04)
	_kit.box(at + Vector3(0, 2.12, -s * 2.25), Vector3(2.14, 0.58, 0.95), Color("3D5B6E"), Basis.IDENTITY, 0.04)
	_kit.box(at + Vector3(0, 0.75, -s * 3.27), Vector3(1.7, 0.36, 0.08), STEEL_DARK, Basis.IDENTITY, 0.0)
	for x: float in [-0.95, 0.95]:
		_kit.box(at + Vector3(x, 1.12, -s * 3.27), Vector3(0.3, 0.2, 0.06), Color("F1E7BE"), Basis.IDENTITY, 0.0)
		for z: float in [-2.3, 0.6, 1.7, 2.8]:
			_wheel(at + Vector3(x * 1.02, 0.48, s * z), 0.48)


func _shed() -> void:
	const BACK := 17.3
	const HIGH := 6.4
	# Three sheet walls, open to the lane. The loft runs along the back.
	_mass(Vector3(BACK, 0, -5.2), Vector3(BACK + 0.3, HIGH, 5.2), NAVY, 0.03)
	for s: float in [1.0, -1.0]:
		_mass(Vector3(WALL, 0, s * 5.0 - 0.12), Vector3(BACK, HIGH, s * 5.0 + 0.12), NAVY, 0.03)
		_kit.batch = "steel"
		for i in 11:
			_kit.box(Vector3(WALL + 0.4 + i * 0.55, HIGH * 0.5, s * 4.86), Vector3(0.24, HIGH - 0.3, 0.05), NAVY.lightened(0.08), Basis.IDENTITY, 0.0)
		_kit.box(Vector3(WALL, HIGH * 0.5, s * 5.0), Vector3(0.34, HIGH, 0.42), CRANE, Basis.IDENTITY, 0.04)
		_kit.batch = "main"
	_kit.batch = "steel"
	for i in 18:
		_kit.box(Vector3(BACK - 0.03, HIGH * 0.5, -4.7 + i * 0.553), Vector3(0.05, HIGH - 0.3, 0.24), NAVY.lightened(0.08), Basis.IDENTITY, 0.0)
	# A saw-edged roof with pale skylights.
	for i in 4:
		var z := -5.2 + i * 2.6
		_kit.quad(Vector3(WALL - 0.9, HIGH, z), Vector3(BACK + 0.4, HIGH, z), Vector3(BACK + 0.4, HIGH + 1.2, z + 2.6), Vector3(WALL - 0.9, HIGH + 1.2, z + 2.6), Vector3(0, 1, -0.4), TEAL.darkened(0.2))
		_kit.quad(Vector3(WALL - 0.9, HIGH - 0.02, z), Vector3(BACK + 0.4, HIGH - 0.02, z), Vector3(BACK + 0.4, HIGH + 1.16, z + 2.6), Vector3(WALL - 0.9, HIGH + 1.16, z + 2.6), Vector3(0, -1, 0.4), STEEL_DARK.lightened(0.1))
		_kit.quad(Vector3(WALL - 0.9, HIGH, z + 2.6), Vector3(BACK + 0.4, HIGH, z + 2.6), Vector3(BACK + 0.4, HIGH + 1.2, z + 2.6), Vector3(WALL - 0.9, HIGH + 1.2, z + 2.6), Vector3(0, 0, 1), WHITE)
		_kit.quad(Vector3(WALL - 0.9, HIGH, z), Vector3(WALL - 0.9, HIGH, z + 2.6), Vector3(WALL - 0.9, HIGH + 1.2, z + 2.6), Vector3(WALL - 0.9, HIGH, z), Vector3(-1, 0, 0), NAVY.lightened(0.05))
	_brick(Vector3(WALL - 0.95, HIGH - 0.75, -5.2), Vector3(WALL - 0.65, HIGH + 0.02, 5.2), CRANE, 0.04)
	_words("CUSTOMS  /  SHED 3", Vector3(WALL - 0.97, HIGH - 0.37, 0), -90.0, 96, WHITE)
	_block(Vector3(WALL - 0.9, HIGH, -5.2), Vector3(BACK + 0.4, HIGH + 1.2, 5.2))
	# Loft.
	_block(Vector3(14.8, TALL - 0.24, -4.9), Vector3(BACK, TALL, 4.9))
	_kit.batch = "steel"
	_brick(Vector3(14.8, TALL - 0.24, -4.9), Vector3(BACK, TALL, 4.9), STEEL.darkened(0.1), 0.03)
	_brick(Vector3(14.72, TALL - 0.36, -4.9), Vector3(14.86, TALL - 0.04, 4.9), CRANE, 0.0)
	for s: float in [1.0, -1.0]:
		_rail(Vector3(14.85, TALL, s * 1.2), Vector3(14.85, TALL, s * 3.2))
		# Racks of goods stand under the loft, crates on top of it.
		_block(Vector3(15.3, 0, s * 1.0), Vector3(BACK, TALL - 0.24, s * 4.9))
		for shelf in 3:
			_brick(Vector3(15.3, 0.1 + shelf * 0.75, s * 1.0), Vector3(BACK, 0.2 + shelf * 0.75, s * 4.88), CRANE.darkened(0.2), 0.0)
			for i in 4:
				_kit.box(Vector3(15.95, 0.48 + shelf * 0.75, s * (1.5 + i * 0.95)), Vector3(1.0, 0.52, 0.74), [CREAM, MUSTARD, TEAL, RUST][(i + shelf * 3) % 4].darkened(0.08), Basis.IDENTITY, 0.04)
		_brick(Vector3(16.6, 0, s * 1.0), Vector3(16.8, TALL - 0.24, s * 4.88), STEEL_DARK, 0.0)
		_pallet(Vector3(16.3, TALL, s * 3.9), 90.0, 1.1)
		_pallet(Vector3(12.6, 0, s * 3.6), 4.0 * s, 1.25)
	_mass(Vector3(15.5, 0, -1.0), Vector3(BACK, 2.2, 1.0), CREAM, 0.06)
	_words("BONDED STORE", Vector3(15.48, 1.5, 0), -90.0, 60, NAVY)
	_kit.batch = "glow"
	for z: float in [-2.8, 2.8]:
		_kit.box(Vector3(13.4, HIGH - 0.35, z), Vector3(2.6, 0.10, 0.3), Color("FFE9B8"), Basis.IDENTITY, 0.0)
	_lamp(Vector3(13.6, 5.2, 0), Color("FFD79A"), 1.5, 9.0)


# --- Landmarks -------------------------------------------------------------------------------------

## The ship-to-shore crane: two portals on rails, a boom out over the ship, a tall A-frame.
func _crane() -> void:
	const TOP := 19.0
	for s: float in [1.0, -1.0]:
		for x: float in [-14.75, -9.2]:
			_solid(Vector3(x, 2.5, s * 4.9), Vector3(0.8, 5.0, 0.9))
			_kit.batch = "crane"
			_kit.box(Vector3(x, 0.45, s * 4.9), Vector3(0.78, 0.7, 2.3), STEEL_DARK, Basis.IDENTITY, 0.06)
			_solid(Vector3(x, 0.45, s * 4.9), Vector3(0.78, 0.9, 2.3))
			for k: float in [-0.7, 0.0, 0.7]:
				_kit.tube(Vector3(x - 0.2, 0.18, s * 4.9 + k), Vector3(x + 0.2, 0.18, s * 4.9 + k), 0.2, WHITE.darkened(0.3), 9)
			_kit.box(Vector3(x, TOP * 0.5 + 0.4, s * 4.9), Vector3(0.7, TOP - 0.6, 0.8), CRANE, Basis.IDENTITY, 0.08)
			_kit.box(Vector3(x, 1.7, s * 4.9), Vector3(0.74, 0.5, 0.84), WHITE, Basis.IDENTITY, 0.0)
		_kit.batch = "crane"
		_kit.box(Vector3(-11.97, 6.6, s * 4.9), Vector3(5.0, 0.8, 0.7), CRANE, Basis.IDENTITY, 0.06)
		_kit.tube(Vector3(-14.6, 7.0, s * 4.9), Vector3(-9.3, TOP - 1.0, s * 4.9), 0.2, CRANE.darkened(0.08), 8)
		# Boom girders, reaching far over the ship and a little way inland.
		_kit.box(Vector3(-20.5, TOP, s * 1.5), Vector3(34.0, 1.0, 0.45), CRANE, Basis.IDENTITY, 0.05)
		_kit.tube(Vector3(-13.4, 27.5, 0), Vector3(-14.75, TOP, s * 4.9), 0.26, CRANE, 8)
		_kit.tube(Vector3(-13.4, 27.5, 0), Vector3(-9.2, TOP, s * 4.9), 0.2, CRANE, 8)
		_kit.tube(Vector3(-13.4, 27.3, 0), Vector3(-36.5, TOP + 0.4, s * 1.5), 0.10, STEEL_DARK, 6)
		_kit.tube(Vector3(-13.4, 27.3, 0), Vector3(-25.0, TOP + 0.4, s * 1.5), 0.10, STEEL_DARK, 6)
		_kit.tube(Vector3(-13.4, 27.3, 0), Vector3(-4.2, TOP + 0.4, s * 1.5), 0.10, STEEL_DARK, 6)
	for x: float in [-14.75, -9.2]:
		_kit.box(Vector3(x, TOP - 0.2, 0), Vector3(0.7, 0.9, 10.4), CRANE, Basis.IDENTITY, 0.06)
		_kit.box(Vector3(x, 6.6, 0), Vector3(0.6, 0.7, 9.6), CRANE, Basis.IDENTITY, 0.06)
	for i in 14:
		_kit.box(Vector3(-37.0 + i * 2.5, TOP, 0), Vector3(0.22, 0.4, 3.0), CRANE.darkened(0.12), Basis.IDENTITY, 0.0)
	_kit.box(Vector3(-6.6, TOP + 1.7, 0), Vector3(5.0, 2.4, 3.4), WHITE, Basis.IDENTITY, 0.10)
	_kit.box(Vector3(-6.6, TOP + 3.0, 0), Vector3(5.2, 0.24, 3.6), STEEL_DARK, Basis.IDENTITY, 0.0)
	_words("07", Vector3(-4.09, TOP + 1.7, 0), 90.0, 330, CRANE)
	for s: float in [1.0, -1.0]:
		_words("PORT OF XENIA", Vector3(-11.97, 6.6, s * 5.26), 0.0 if s > 0.0 else 180.0, 100, WHITE)
	# Trolley, driver's cab and a box hanging above the apron.
	_kit.box(Vector3(-12.0, TOP - 0.7, 0), Vector3(3.0, 0.6, 3.6), STEEL_DARK, Basis.IDENTITY, 0.05)
	_kit.box(Vector3(-9.6, TOP - 2.0, 0), Vector3(1.5, 1.8, 1.7), WHITE, Basis.IDENTITY, 0.10)
	_kit.box(Vector3(-9.9, TOP - 2.1, 0), Vector3(1.2, 1.0, 1.76), Color("3D5B6E"), Basis.IDENTITY, 0.0)
	for x: float in [-0.9, 0.9]:
		for z: float in [-1.6, 1.6]:
			_kit.tube(Vector3(-12.0 + x, 12.1, z), Vector3(-12.0 + x, TOP - 0.9, z), 0.035, STEEL_DARK, 5)
	_kit.box(Vector3(-12.0, 11.95, 0), Vector3(2.4, 0.35, 6.0), MUSTARD, Basis.IDENTITY, 0.04)
	_kit.batch = "stacks"
	_box_on(Vector3(-12.0, 9.1, 0), 6.0, false, TEAL, "TIDEWAY")


func _freighter() -> void:
	# Hull ribs from stern (+z) to bow (-z): half beam at deck, half beam at the waterline, deck height.
	const MIDDLE := -27.0
	const RIBS := [
		[46.0, 7.2, 4.0, 4.6], [43.0, 8.4, 6.6, 4.4], [36.0, 9.0, 8.4, 4.3], [10.0, 9.0, 8.8, 4.3], [-16.0, 9.0, 8.8, 4.3],
		[-30.0, 8.6, 7.4, 4.8], [-38.0, 6.8, 4.4, 5.6], [-44.0, 3.8, 1.8, 6.6], [-48.0, 0.3, 0.1, 7.4],
	]
	_kit.batch = "ship"
	_kit.ground_shade = false
	var tints := [HULL.lightened(0.06), HULL, HULL.darkened(0.08), KEEL]
	for i in RIBS.size() - 1:
		for side: float in [-1.0, 1.0]:
			var rows: Array[PackedVector3Array] = []
			for r: Array in [RIBS[i], RIBS[i + 1]]:
				var row := PackedVector3Array()
				row.append(Vector3(MIDDLE + side * r[1], r[3] + 0.9, r[0]))
				row.append(Vector3(MIDDLE + side * r[1], r[3] - 0.2, r[0]))
				row.append(Vector3(MIDDLE + side * lerpf(r[2], r[1], 0.6), 1.6, r[0]))
				row.append(Vector3(MIDDLE + side * lerpf(r[2], r[1], 0.2), -1.3, r[0]))
				row.append(Vector3(MIDDLE + side * r[2], SEA - 1.0, r[0]))
				rows.append(row)
			_kit.skin(rows[0], rows[1], Vector3(MIDDLE, 1.0, (RIBS[i][0] + RIBS[i + 1][0]) * 0.5), tints)
			_kit.tube(rows[0][0], rows[1][0], 0.12, WHITE, 6, -1.0, false)
		_kit.quad(Vector3(MIDDLE - RIBS[i][1], RIBS[i][3], RIBS[i][0]), Vector3(MIDDLE + RIBS[i][1], RIBS[i][3], RIBS[i][0]), Vector3(MIDDLE + RIBS[i + 1][1], RIBS[i + 1][3], RIBS[i + 1][0]), Vector3(MIDDLE - RIBS[i + 1][1], RIBS[i + 1][3], RIBS[i + 1][0]), Vector3.UP, STEEL)
	_kit.quad(Vector3(MIDDLE - 7.2, 5.5, 46), Vector3(MIDDLE + 7.2, 5.5, 46), Vector3(MIDDLE + 4.0, SEA - 1, 46), Vector3(MIDDLE - 4.0, SEA - 1, 46), Vector3(0, 0, 1), HULL)
	# Plate seams and a load line along the near side.
	for z: float in [-14.0, -6.0, 2.0, 10.0, 18.0, 26.0]:
		_kit.box(Vector3(MIDDLE + 9.02, 3.0, z), Vector3(0.05, 2.6, 0.12), HULL.darkened(0.2), Basis.IDENTITY, 0.0)
	_words("NORDVIK STAR", Vector3(MIDDLE + 9.12, 3.3, 3.0), 90.0, 420, WHITE)
	# Bridge block near the stern, with a funnel.
	for deck in 5:
		var y := 4.3 + deck * 2.6
		_brick(Vector3(MIDDLE - 8.0 + deck * 0.3, y, 30.0 + deck * 0.35), Vector3(MIDDLE + 8.0 - deck * 0.3, y + 2.5, 38.5), WHITE.lightened(0.12), 0.08)
		for i in 9:
			_kit.box(Vector3(MIDDLE - 6.4 + i * 1.6, y + 1.5, 29.98 + deck * 0.35), Vector3(0.8 if deck < 4 else 1.4, 0.8, 0.08), HULL.darkened(0.2), Basis.IDENTITY, 0.0)
		_kit.box(Vector3(MIDDLE, y + 2.55, 33.9), Vector3(17.0 - deck * 0.6, 0.14, 9.6), STEEL, Basis.IDENTITY, 0.0)
	_brick(Vector3(MIDDLE - 10.0, 17.4, 31.6), Vector3(MIDDLE + 10.0, 19.6, 35.0), WHITE.lightened(0.12), 0.08)
	_kit.box(Vector3(MIDDLE, 18.7, 31.58), Vector3(19.4, 0.8, 0.08), HULL.darkened(0.2), Basis.IDENTITY, 0.0)
	_kit.box(Vector3(MIDDLE, 20.0, 41.0), Vector3(3.6, 9.0, 3.4), CRANE, Basis.IDENTITY, 0.25)
	_kit.box(Vector3(MIDDLE, 23.4, 41.0), Vector3(3.7, 1.4, 3.5), STEEL_DARK, Basis.IDENTITY, 0.2)
	_kit.tube(Vector3(MIDDLE, 19.6, 33.3), Vector3(MIDDLE, 27.0, 33.3), 0.18, WHITE, 7)
	# Deck cargo, higher toward the stern.
	var dice := RandomNumberGenerator.new()
	dice.seed = 12
	for bay in 9:
		var z := -29.0 + bay * 6.35
		for across in 6:
			for up in dice.randi_range(1, 2 + mini(bay / 3 + 1, 3)):
				_box_on(Vector3(MIDDLE - 6.6 + across * 2.62, 4.7 + up * TALL, z), 6.0, false, PAINTS[dice.randi() % 6].darkened(0.06), "", true)
	# Mooring lines.
	for pair: Array in [[-17.0, -34.0], [-9.5, -20.0], [9.5, 22.0], [17.0, 36.0]]:
		var a := Vector3(EDGE + 0.72, 0.5, pair[0])
		var b := Vector3(MIDDLE + 8.9, 4.6, pair[1])
		for k in 8:
			var t0 := k / 8.0
			var t1 := (k + 1) / 8.0
			_kit.tube(a.lerp(b, t0) - Vector3.UP * sin(PI * t0) * 0.9, a.lerp(b, t1) - Vector3.UP * sin(PI * t1) * 0.9, 0.06, CREAM, 5, -1.0, false)
	_kit.ground_shade = true


## Everything past the plot: more yard, more cranes, all sinking into the fog.
func _far_port() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	_flat(WALL - 3.0, -260, 260, 260, -0.06, YARD.darkened(0.05))
	_flat(EDGE + 0.6, END + 1, 12, 260, -0.05, YARD)
	_flat(EDGE + 0.6, -260, 12, -END - 1, -0.05, YARD)
	var dice := RandomNumberGenerator.new()
	dice.seed = 91
	for row in 7:
		for col in 15:
			var at := Vector3(24.0 + row * 9.5 + (3.0 if row % 2 else 0.0), 0, -52.0 + col * 7.4)
			for lane in 2:
				for up in dice.randi_range(1, 4):
					_box_on(at + Vector3(lane * 2.7, up * TALL - TALL, 0), 6.0, false, PAINTS[dice.randi() % 6], "", true)
	for end: float in [-1.0, 1.0]:
		for row in 4:
			for col in 5:
				for up in dice.randi_range(1, 4):
					_box_on(Vector3(-5.0 + col * 5.4, up * TALL - TALL, end * (29.0 + row * 8.4)), 6.0, false, PAINTS[dice.randi() % 6], "", true)
	# Sister cranes along the same quay, with raised booms.
	for z: float in [-46.0, -78.0, 52.0, 88.0]:
		for s: float in [-2.6, 2.6]:
			for x: float in [-14.75, -7.6]:
				_kit.box(Vector3(x, 10.5, z + s * 1.9), Vector3(0.9, 21.0, 0.9), CRANE.darkened(0.05), Basis.IDENTITY, 0.0)
			_kit.box(Vector3(-9.0, 21.0, z + s * 0.6), Vector3(16.0, 1.1, 0.6), CRANE, Basis.IDENTITY, 0.0)
			_kit.tube(Vector3(-15.5, 21.0, z + s * 0.6), Vector3(-26.0, 47.0, z + s * 0.6), 0.55, CRANE, 6)
			_kit.tube(Vector3(-13.0, 32.0, z), Vector3(-15.0, 21.0, z + s * 1.9), 0.35, CRANE, 6)
		_kit.box(Vector3(-5.0, 23.0, z), Vector3(6.0, 3.0, 4.0), WHITE, Basis.IDENTITY, 0.0)
	# Light masts over the yard.
	for at: Vector3 in [Vector3(20.5, 0, -13), Vector3(20.5, 0, 14), Vector3(-2, 0, 27), Vector3(3, 0, -27)]:
		_kit.tube(at, at + Vector3.UP * 19.0, 0.28, STEEL, 8, 0.16)
		_kit.box(at + Vector3.UP * 19.0, Vector3(3.0, 0.5, 0.5), STEEL_DARK, Basis.IDENTITY, 0.0)
		_kit.batch = "glow"
		for x: float in [-1.1, 0.0, 1.1]:
			_kit.box(at + Vector3(x, 18.68, 0), Vector3(0.7, 0.14, 0.42), Color("FFF0CC"), Basis.IDENTITY, 0.0)
		_kit.batch = "far"
	# A breakwater and its light out in the fog.
	_kit.box(Vector3(-95, SEA, -30), Vector3(7, 3.4, 150), QUAY.darkened(0.2), Basis.IDENTITY, 0.0)
	_kit.tube(Vector3(-95, 0, -88), Vector3(-95, 17, -88), 3.0, WHITE, 12, 2.0)
	_kit.tube(Vector3(-95, 6, -88), Vector3(-95, 10, -88), 2.68, CRANE, 12, 2.42)
	_kit.tube(Vector3(-95, 17, -88), Vector3(-95, 20, -88), 1.6, STEEL_DARK, 10, 1.2)
	_kit.batch = "water"
	_kit.quad(Vector3(-700, SEA, -700), Vector3(EDGE + 0.3, SEA, -700), Vector3(EDGE + 0.3, SEA, 700), Vector3(-700, SEA, 700), Vector3.UP, HULL)
	_kit.ground_shade = true


func _dress(made: Dictionary) -> void:
	var sea := ShaderMaterial.new()
	sea.shader = load("res://shaders/harbor_water.gdshader")
	made["water"].material_override = sea
