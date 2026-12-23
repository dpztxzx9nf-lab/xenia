extends "res://scripts/team_site.gd"
## Terminal: an airport concourse bent in the middle, with a jet parked in the crook. Timber
## slats run overhead, white tree columns hold them up, and first light comes through the glass.
## Inside, the desk and the departures board hold the bend. Outside, the short way across is
## under the nose of the plane. Each wing is the mirror of the other.
##
## A wing is laid out as (across, up, along): across grows from the shops to the glass and
## along grows from the bend to the far end.

const WHITE := Color("DCDDD5")
const WHITE_DIM := Color("BFC3BE")
const STONE := Color("B4AEA3")
const STONE_B := Color("A7A298")
const CARPET := Color("2F6B5E")
const CARPET_B := Color("3A7A69")
const TIMBER := Color("B98352")
const TIMBER_DARK := Color("8E5F3A")
const INK := Color("20302F")
const STEEL := Color("7C8A8C")
const STEEL_DARK := Color("4A585B")
const SIGN := Color("F2C230")
const CORAL := Color("D9684C")
const LEAF := Color("4F8A4A")
const PANE := Color("A9CBC8")
const TARMAC := Color("6B6E70")
const TARMAC_B := Color("626567")
const LINE := Color("E3C04A")
const JET := Color("E9E8E1")
const JET_GREEN := Color("1F7A66")
const GRASS := Color("7E8C5A")

const BEND := 0.384          # 22 degrees each side of straight
const SHOPS := -8.0
const GLASS := 5.0
const LONG := 21.0
const GATE := 15.0           # the partition in front of each start area
const DECK := 3.0
const DECK_IN := -4.7
const DECK_END := 5.4
const STEP_FOOT := 11.0
const STEPS := -6.55
const FENCE := 17.4
const SUN := Vector3(0.86, 0.46, 0.12)
const JET_Y := 4.75
const JET_R := 2.05
const NOSE := 7.7


## Where a point in a wing lies on the map.
static func _in(across: float, up: float, along: float, s: float) -> Vector3:
	return Vector3(across * cos(BEND) + along * sin(BEND), up, s * (-across * sin(BEND) + along * cos(BEND)))


## How far along a wing the bend's mitre lies at this distance across.
static func _seam(across: float) -> float:
	return across * tan(BEND)


func _init() -> void:
	map_id = "terminal"
	for s: float in [1.0, -1.0]:
		spawns[0 if s > 0.0 else 1] = [_in(-5.6, 0, 18.0, s), _in(-3.7, 0, 18.7, s), _in(0.3, 0, 18.7, s), _in(2.1, 0, 18.0, s)]
	zones = [Vector3(-6.5, 0, 0), Vector3(1.9, 0, 0), Vector3(10.6, 0, 0)]
	hills = [Vector3(1.9, 0, 0), Vector3(10.6, 0, 0), Vector3(-6.7, DECK, 0), Vector3(-6.5, 0, 0)]
	sites = [Vector3(-6.5, 0, 0), Vector3(10.6, 0, 0)]
	flags = [_in(-1.7, 0, 18.4, 1.0), _in(-1.7, 0, 18.4, -1.0)]
	var half := {
		"hall": [-1.7, 0.0, 17.0], "back_w": [-7.1, 0.0, 16.6], "gap_w": [-7.1, 0.0, 13.9], "gap_m": [-1.8, 0.0, 14.9], "gap_e": [3.7, 0.0, 14.9],
		"west": [-4.2, 0.0, 12.7], "west_in": [-3.9, 0.0, 5.8], "east": [1.2, 0.0, 12.7], "east_in": [1.2, 0.0, 5.2],
		"foot": [STEPS, 0.0, 12.5], "low": [STEPS, 0.6, 10.0], "half": [STEPS, DECK * 0.5, 8.4], "top": [STEPS, DECK, 4.6],
		"gate_in": [3.7, 0.0, 17.2], "gate_out": [6.6, 0.0, 17.2], "door_in": [3.4, 0.0, 5.8], "door_out": [6.6, 0.0, 5.8],
	}
	for key: String in half:
		var p: Array = half[key]
		places["s_" + key] = _in(p[0], p[1], p[2], 1.0)
		places["n_" + key] = _in(p[0], p[1], p[2], -1.0)
	for side: Array in [["s_", 1.0], ["n_", -1.0]]:
		places[side[0] + "stand"] = Vector3(13.6, 0, side[1] * 10.6)
		places[side[0] + "wing"] = Vector3(11.0, 0, side[1] * 5.6)
	places["under"] = Vector3(-6.5, 0, 0)
	places["mid"] = Vector3(1.9, 0, 0)
	places["nose"] = Vector3(10.6, 0, 0)
	places["lounge"] = Vector3(-6.7, DECK, 0)
	places["desk_w"] = Vector3(-4.0, 0, 0)
	for side: String in ["s_", "n_"]:
		for pair: Array in [
			["hall", "back_w"], ["back_w", "gap_w"], ["hall", "gap_m"], ["hall", "gate_in"], ["gap_e", "gate_in"],
			["gap_w", "west"], ["gap_w", "foot"], ["gap_m", "west"], ["gap_m", "east"], ["gap_e", "east"],
			["west", "foot"], ["west", "west_in"], ["west", "east"], ["east", "east_in"], ["west_in", "east_in"], ["east_in", "door_in"],
			["foot", "low"], ["low", "half"], ["half", "top"],
			["gate_in", "gate_out"], ["gate_out", "stand"], ["stand", "wing"], ["door_in", "door_out"], ["door_out", "wing"],
		]:
			links.append([side + pair[0], side + pair[1]])
		links.append_array([[side + "west_in", "desk_w"], [side + "east_in", "mid"], [side + "top", "lounge"], [side + "wing", "nose"], [side + "door_out", "nose"], [side + "door_in", "mid"]])
	links.append(["desk_w", "under"])
	var inner := [_in(3.7, 0, 17.2, 1.0), Vector3(11.0, 0, 5.6), Vector3(11.0, 0, -5.6), _in(3.7, 0, 17.2, -1.0)]
	var outer := [_in(-4.2, 0, 12.6, 1.0), Vector3(-4.0, 0, 0), _in(-4.2, 0, 12.6, -1.0)]
	var inner_back := inner.duplicate()
	inner_back.reverse()
	var outer_back := outer.duplicate()
	outer_back.reverse()
	lanes = [outer, inner, inner_back, outer_back]
	holds = [_in(-1.6, 0, 6.2, 1.0), _in(-1.6, 0, 6.2, -1.0)]


func _light() -> void:
	_sky("res://shaders/runway_sky.gdshader", {"sun_way": SUN})
	_air(Color("F0C79C"), Color("B9CCD6"), 0.66, Color("F0CFA8"), 0.0016)
	_sun(SUN, Color("FFDDA6"), 0.66, 62.0).shadow_normal_bias = 2.4


func _wing(s: float) -> void:
	_kit.frame = Transform3D(Basis(Vector3.UP, s * BEND), Vector3.ZERO)


func _straight() -> void:
	_kit.frame = Transform3D.IDENTITY


func _build() -> void:
	_block(Vector3(-20, -2, -30), Vector3(30, 0, 30))
	_floors()
	for s: float in [1.0, -1.0]:
		_wing(s)
		_shell(s)
		_glass_wall(s)
		_ceiling(s)
		_partition(s)
		_carousel(s)
		_moving_stairs(s)
		_shops(s)
		_seating(s)
		_straight()
		_stand(s)
	_lounge()
	_desk()
	_jet()
	_airfield()
	_straight()
	for spot: Array in [[Vector3(-6.6, 2.5, 0), Color("FFE2B0"), 1.1, 6.5], [_in(-6.6, 2.7, 15.6, 1.0), Color("FFE2B0"), 1.0, 7.0], [_in(-6.6, 2.7, 15.6, -1.0), Color("FFE2B0"), 1.0, 7.0]]:
		_lamp(spot[0], spot[1], spot[2], spot[3])


func _dress(made: Dictionary) -> void:
	if made.has("pane"):
		var clear := StandardMaterial3D.new()
		clear.albedo_color = Color(0.72, 0.90, 0.90, 0.17)
		clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		clear.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		clear.cull_mode = BaseMaterial3D.CULL_DISABLED
		made["pane"].material_override = clear
		made["pane"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Floors ------------------------------------------------------------------------------------

func _floors() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	for s: float in [1.0, -1.0]:
		_wing(s)
		# Terrazzo in long bays, cut to the mitre at the bend.
		for i in 7:
			var u0 := SHOPS + i * 13.0 / 7.0
			var u1 := u0 + 13.0 / 7.0
			var v := LONG
			var row := 0
			while v > -4.0:
				var next := v - 2.6
				_strip(u0, u1, maxf(next, -9.0), v, s, 0.0, STONE if (i + row) % 2 else STONE_B)
				v = next
				row += 1
		# A green carpet runs down the waiting side.
		for k in 9:
			_strip(1.9, GLASS - 0.15, 0.0 + k * 2.4 - 1.0, k * 2.4 + 1.4, s, 0.008, CARPET if k % 2 else CARPET_B)
		_strip(1.76, 1.9, -1.0, LONG, s, 0.010, SIGN)
	_straight()


## A floor patch between two distances across, trimmed where the wings meet.
func _strip(u0: float, u1: float, v0: float, v1: float, s: float, y: float, tint: Color) -> void:
	var a0 := maxf(v0, _seam(u0))
	var a1 := maxf(v0, _seam(u1))
	if a0 >= v1 and a1 >= v1:
		return
	a0 = minf(a0, v1)
	a1 = minf(a1, v1)
	_kit.quad(Vector3(u0, y, s * a0), Vector3(u1, y, s * a1), Vector3(u1, y, s * v1), Vector3(u0, y, s * v1), Vector3.UP, tint)


# --- Shell ---------------------------------------------------------------------------------------

func _shell(s: float) -> void:
	var seam := _seam(SHOPS)
	# Shop-side wall, far end wall.
	_block(Vector3(SHOPS - 1, 0, s * (seam - 1.0)), Vector3(SHOPS, 8.6, s * (LONG + 1)))
	_block(Vector3(SHOPS - 1, 0, s * LONG), Vector3(GLASS + 1, 8.6, s * (LONG + 1)))
	_kit.batch = "main"
	_kit.quad(Vector3(SHOPS, 0, s * seam), Vector3(SHOPS, 0, s * LONG), Vector3(SHOPS, 6.6, s * LONG), Vector3(SHOPS, 6.6, s * seam), Vector3.RIGHT, WHITE)
	_kit.quad(Vector3(SHOPS, 0, s * LONG), Vector3(GLASS, 0, s * LONG), Vector3(GLASS, 8.2, s * LONG), Vector3(SHOPS, 6.6, s * LONG), Vector3(0, 0, -s), WHITE)
	_brick(Vector3(SHOPS, 0, s * seam), Vector3(SHOPS + 0.08, 0.28, s * LONG), INK, 0.0)
	_brick(Vector3(SHOPS, 0, s * (LONG - 0.08)), Vector3(GLASS, 0.28, s * LONG), INK, 0.0)
	# Team colour and gate number on the end wall.
	var mark := BLUE if s > 0.0 else ORANGE
	_brick(Vector3(SHOPS, 4.35, s * (LONG - 0.10)), Vector3(GLASS, 4.62, s * LONG), mark, 0.0)
	for k in 3:
		_brick(Vector3(-7.0 + k * 3.9, 0.28, s * (LONG - 0.10)), Vector3(-4.0 + k * 3.9, 3.7, s * LONG), CARPET if k != 1 else TIMBER, 0.0)
	_words("GATE 1" if s > 0.0 else "GATE 9", Vector3(-1.6, 5.5, s * (LONG - 0.06)), 180.0 if s > 0.0 else 0.0, 190, INK)
	# Wall lights along the shop side.
	_kit.batch = "glow"
	_brick(Vector3(SHOPS + 0.02, 5.9, s * (seam + 0.4)), Vector3(SHOPS + 0.10, 6.05, s * (LONG - 0.3)), Color("FFE9C4"), 0.0)


func _glass_wall(s: float) -> void:
	var seam := _seam(GLASS)
	# Two ways out to the plane: by the gate and beside the bend.
	var runs := [[seam, 4.4], [7.2, 15.8], [18.6, LONG]]
	for run: Array in runs:
		_block(Vector3(GLASS - 0.12, 0, s * run[0]), Vector3(GLASS + 0.12, 8.4, s * run[1]))
		_kit.batch = "main"
		_brick(Vector3(GLASS - 0.10, 0, s * run[0]), Vector3(GLASS + 0.10, 1.05, s * run[1]), WHITE_DIM, 0.0)
		_brick(Vector3(GLASS - 0.16, 1.02, s * run[0]), Vector3(GLASS + 0.16, 1.14, s * run[1]), STEEL_DARK, 0.0)
		# Frosted up to head height, so nobody aims at somebody they cannot hit.
		_brick(Vector3(GLASS - 0.03, 1.14, s * run[0]), Vector3(GLASS + 0.03, 2.25, s * run[1]), PANE, 0.0)
		_brick(Vector3(GLASS - 0.04, 1.62, s * run[0]), Vector3(GLASS + 0.04, 1.74, s * run[1]), JET_GREEN, 0.0)
	for gap: Array in [[4.4, 7.2], [15.8, 18.6]]:
		_block(Vector3(GLASS - 0.12, 2.9, s * gap[0]), Vector3(GLASS + 0.12, 8.4, s * gap[1]))
		_kit.batch = "main"
		for v: float in gap:
			_brick(Vector3(GLASS - 0.22, 0, s * v - 0.12), Vector3(GLASS + 0.22, 2.95, s * v + 0.12), SIGN, 0.03)
		_brick(Vector3(GLASS - 0.22, 2.72, s * gap[0]), Vector3(GLASS + 0.22, 3.0, s * gap[1]), SIGN, 0.03)
	_kit.batch = "main"
	_brick(Vector3(GLASS - 0.10, 2.22, s * seam), Vector3(GLASS + 0.10, 2.34, s * 4.4), STEEL_DARK, 0.0)
	_brick(Vector3(GLASS - 0.10, 2.22, s * 7.2), Vector3(GLASS + 0.10, 2.34, s * 15.8), STEEL_DARK, 0.0)
	_brick(Vector3(GLASS - 0.10, 5.2, s * seam), Vector3(GLASS + 0.10, 5.32, s * LONG), STEEL_DARK, 0.0)
	# Slim mullions.
	for i in 11:
		var v := seam + 0.1 + i * (LONG - seam - 0.1) / 10.0
		var low := 0.0
		if (v > 4.4 and v < 7.2) or (v > 15.8 and v < 18.6):
			low = 3.0
		_brick(Vector3(GLASS - 0.13, low, s * v - 0.06), Vector3(GLASS + 0.13, 8.2, s * v + 0.06), WHITE, 0.0)
	_kit.batch = "pane"
	_kit.ground_shade = false
	_kit.quad(Vector3(GLASS, 2.3, s * seam), Vector3(GLASS, 2.3, s * LONG), Vector3(GLASS, 8.2, s * LONG), Vector3(GLASS, 8.2, s * seam), Vector3.RIGHT, Color.WHITE)
	_kit.ground_shade = true


## The ceiling rises to the glass in a shallow wave.
static func _rise(across: float) -> float:
	var t := (across - SHOPS) / (GLASS - SHOPS)
	return 6.5 + 1.7 * t + sin(t * PI * 2.0) * -0.35


func _ceiling(s: float) -> void:
	_kit.ground_shade = false
	const SLATS := 27
	var start := _seam(SHOPS)
	_kit.batch = "far"
	# Dark soffit above, bright timber slats below it.
	for i in 13:
		var u0 := SHOPS - 0.6 + i * 1.12
		var u1 := u0 + 1.12
		_kit.quad(Vector3(u0, _rise(u0) + 0.42, s * _seam(u0)), Vector3(u1, _rise(u1) + 0.42, s * _seam(u1)), Vector3(u1, _rise(u1) + 0.42, s * (LONG + 1)), Vector3(u0, _rise(u0) + 0.42, s * (LONG + 1)), Vector3.DOWN, INK)
	for i in SLATS:
		var u := SHOPS + 0.25 + i * (GLASS - SHOPS - 0.5) / (SLATS - 1)
		var y := _rise(u)
		var a := _seam(u)
		_kit.box(Vector3(u, y + 0.12, s * (a + LONG) * 0.5), Vector3(0.20, 0.34, LONG - a), TIMBER if i % 4 else TIMBER.lightened(0.10), Basis.IDENTITY, 0.0)
	# Roof edge seen from the stand.
	_kit.batch = "main"
	var edge := GLASS + 1.5
	_kit.box(Vector3(edge - 0.8, 8.72, s * (_seam(edge) + LONG + 1.0) * 0.5), Vector3(2.0, 0.42, LONG + 1.0 - _seam(edge)), WHITE, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(edge + 0.22, 8.72, s * (_seam(edge) + LONG + 1.0) * 0.5), Vector3(0.12, 0.56, LONG + 1.0 - _seam(edge)), JET_GREEN, Basis.IDENTITY, 0.0)
	_kit.batch = "main"
	_kit.quad(Vector3(SHOPS - 1, 9.0, s * start), Vector3(edge, 9.0, s * _seam(edge)), Vector3(edge, 9.0, s * (LONG + 1)), Vector3(SHOPS - 1, 9.0, s * (LONG + 1)), Vector3.UP, WHITE_DIM)
	_block(Vector3(SHOPS, 8.6, s * -3.4), Vector3(GLASS, 9.0, s * LONG))
	# Tree columns: one trunk, six boughs.
	_tree(Vector3(-2.7, 0, s * 7.2), s)
	_tree(Vector3(-5.4, 0, s * 14.2), s)
	_kit.ground_shade = true


func _tree(at: Vector3, _s: float) -> void:
	_pillar(at, 0.30, 6.4)
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.22, 0.46, STEEL_DARK, 14)
	_kit.tube(at + Vector3.UP * 0.2, at + Vector3.UP * 4.1, 0.27, WHITE, 12, 0.22)
	for i in 6:
		var way := Vector3(cos(TAU * i / 6.0 + 0.4), 0, sin(TAU * i / 6.0 + 0.4))
		var tip := at + way * 2.0
		tip.y = _rise(tip.x) + 0.05
		var knee := at + Vector3.UP * 4.8 + way * 0.45
		_kit.tube(at + Vector3.UP * 4.0, knee, 0.15, WHITE, 8, 0.12)
		_kit.tube(knee, tip, 0.12, WHITE, 8, 0.07)


# --- Start area ----------------------------------------------------------------------------------------

func _partition(s: float) -> void:
	# Security screens: tall enough to hide a start, with arches in the gaps.
	for part: Array in [[-6.4, -2.9], [-0.7, 2.7]]:
		var low := Vector3(part[0], 0, s * GATE - 0.35)
		var high := Vector3(part[1], 2.9, s * GATE + 0.35)
		_block(low, high)
		_brick(low, high, WHITE, 0.05)
		_brick(low - Vector3(0.04, 0, 0.04), Vector3(high.x + 0.04, 0.3, high.z + 0.04), INK, 0.0)
		_brick(Vector3(low.x - 0.06, 2.82, low.z - 0.06), high + Vector3(0.06, 0.12, 0.06), TIMBER, 0.03)
		var mid: float = (part[0] + part[1]) * 0.5
		for way: float in [1.0, -1.0]:
			# Travel posters in simple shapes.
			for k: float in [-0.8, 0.8]:
				var at := Vector3(mid + k, 1.55, s * GATE + way * 0.37)
				_kit.box(at, Vector3(1.3, 1.8, 0.05), INK, Basis.IDENTITY, 0.0)
				var first: Color = [CORAL, CARPET, SIGN][int(absf(part[0]) + k + 3.0) % 3]
				_kit.box(at + Vector3(0, 0, way * 0.03), Vector3(1.16, 1.66, 0.04), first, Basis.IDENTITY, 0.0)
				_kit.tube(at + Vector3(0.18, 0.32, way * 0.045), at + Vector3(0.18, 0.32, way * 0.06), 0.28, Color("F6E3B4"), 18)
				_kit.box(at + Vector3(0, -0.62, way * 0.055), Vector3(1.16, 0.42, 0.02), INK.lightened(0.12), Basis.IDENTITY, 0.0)
				_kit.box(at + Vector3(-0.2, -0.30, way * 0.052), Vector3(0.42, 0.42, 0.02), WHITE, Basis(Vector3.BACK, 0.785), 0.0)
	# Walk-through arches.
	for u: float in [-1.8, -7.2, 3.85]:
		var half := 1.02 if u == -1.8 else (0.76 if u < 0.0 else 1.05)
		for e: float in [-1.0, 1.0]:
			_kit.box(Vector3(u + e * half, 1.25, s * GATE), Vector3(0.12, 2.5, 0.9), STEEL, Basis.IDENTITY, 0.03)
			_kit.batch = "glow"
			_kit.box(Vector3(u + e * (half - 0.065), 1.3, s * GATE), Vector3(0.02, 1.9, 0.10), Color("8FF0C6"), Basis.IDENTITY, 0.0)
			_kit.batch = "main"
		_kit.box(Vector3(u, 2.58, s * GATE), Vector3(half * 2 + 0.24, 0.24, 0.9), STEEL_DARK, Basis.IDENTITY, 0.04)
	# Hanging wayfinding sign.
	_hang_sign("A  1-9     BAGS", Vector3(-1.7, 4.4, s * 13.9), 4.2)


func _hang_sign(text: String, at: Vector3, wide: float) -> void:
	_kit.batch = "main"
	_kit.box(at, Vector3(wide, 0.74, 0.16), INK, Basis.IDENTITY, 0.03)
	_kit.box(at - Vector3(0, 0.33, 0), Vector3(wide, 0.08, 0.18), SIGN, Basis.IDENTITY, 0.0)
	for e: float in [-0.4, 0.4]:
		_kit.tube(at + Vector3(e * wide, 0.3, 0), at + Vector3(e * wide, 2.9, 0), 0.025, STEEL, 5)
	for way: float in [0.0, 180.0]:
		_words(text, at + Vector3(0, 0.05, 0.09 if way == 0.0 else -0.09), way, 74, SIGN)


# --- Halls ---------------------------------------------------------------------------------------------------

func _oval(middle: Vector3, long: float, radius: float, y: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		var p := Vector2(cos(a), sin(a)) * radius
		p.y += long if sin(a) >= 0.0 else -long
		out.append(Vector2(middle.x + p.x, middle.z + p.y))
	return out


func _carousel(s: float) -> void:
	# A baggage carousel, cases riding round, with its flight sign in the middle.
	var at := Vector3(-1.45, 0, s * 9.5)
	_solid(at + Vector3.UP * 0.5, Vector3(2.9, 1.0, 2.2))
	for e: float in [-1.0, 1.0]:
		_pillar(at + Vector3(0, 0, e * 1.1), 1.45, 1.0)
	_kit.batch = "main"
	_kit.plate(_oval(at, 1.1, 1.45, 0), 0.0, 0.34, STEEL_DARK)
	_kit.plate(_oval(at, 1.1, 1.38, 0), 0.34, 0.50, STEEL)
	_kit.plate(_oval(at, 1.1, 0.62, 0), 0.50, 1.0, WHITE)
	_kit.plate(_oval(at, 1.1, 0.66, 0), 0.94, 1.02, TIMBER)
	for i in 28:
		var a := TAU * i / 28.0
		var p := at + Vector3(cos(a) * 1.0, 0.51, sin(a) * 1.0 + (1.1 if sin(a) >= 0.0 else -1.1))
		_kit.box(p, Vector3(0.74, 0.02, 0.05), INK, Basis(Vector3.UP, -a), 0.0)
	var bags := [CORAL, CARPET, SIGN, INK, STEEL, TIMBER_DARK]
	for i in 6:
		var side := -1.0 if i % 2 else 1.0
		var z := (-1.3 + i * 0.52) * s
		_case(at + Vector3(side * 1.02, 0.52, z), bags[i], 0.3 * side + i * 0.2, i % 3 == 0)
	# Screen pylon: also the tall cover in the middle of the hall.
	_block(at + Vector3(-0.22, 1.0, -1.2), at + Vector3(0.22, 2.9, 1.2))
	_kit.box(at + Vector3(0, 1.95, 0), Vector3(0.40, 1.9, 2.4), INK, Basis.IDENTITY, 0.05)
	for way: float in [-1.0, 1.0]:
		_kit.batch = "glow"
		_kit.box(at + Vector3(way * 0.205, 2.35, 0), Vector3(0.02, 0.72, 2.1), Color("1D5A50"), Basis.IDENTITY, 0.0)
		for r in 3:
			_kit.box(at + Vector3(way * 0.22, 2.58 - r * 0.22, -0.25), Vector3(0.02, 0.08, 1.2 - r * 0.2), Color("FFD968"), Basis.IDENTITY, 0.0)
			_kit.box(at + Vector3(way * 0.22, 2.58 - r * 0.22, 0.75), Vector3(0.02, 0.08, 0.36), Color("BFF5DE"), Basis.IDENTITY, 0.0)
		_kit.batch = "main"


func _case(at: Vector3, tint: Color, turn: float, tall: bool) -> void:
	var spin := Basis(Vector3.UP, turn)
	var size := Vector3(0.42, 0.62, 0.26) if tall else Vector3(0.68, 0.26, 0.44)
	_kit.box(at + Vector3.UP * size.y * 0.5, size, tint, spin, 0.04)
	_kit.box(at + Vector3.UP * size.y * 0.5, Vector3(size.x * 0.16, size.y + 0.02, size.z + 0.02), tint.darkened(0.3), spin, 0.0)


func _moving_stairs(s: float) -> void:
	# Two escalators side by side read as one broad climb.
	var foot := Vector3(STEPS, 0, s * STEP_FOOT)
	var head := Vector3(STEPS, DECK, s * DECK_END)
	_wedge(foot, head, Vector3(1.05, 0, 0))
	_kit.batch = "main"
	const COUNT := 15
	var rise := DECK / COUNT
	var run := (STEP_FOOT - DECK_END) / COUNT
	for i in COUNT:
		var z := s * (STEP_FOOT - (i + 0.5) * run)
		_kit.box(Vector3(STEPS, (i + 0.5) * rise, z), Vector3(2.06, rise + 0.02, run), STEEL if i % 2 else STEEL.darkened(0.12), Basis.IDENTITY, 0.0)
		_kit.box(Vector3(STEPS, (i + 1) * rise + 0.012, z + s * run * 0.46), Vector3(2.0, 0.02, 0.05), SIGN, Basis.IDENTITY, 0.0)
	for e: float in [-1.0, 1.0]:
		var x := STEPS + e * 1.13
		var a := Vector3(x, 0.0, foot.z)
		var b := Vector3(x, DECK, head.z)
		_kit.quad(a, Vector3(x, 0, head.z), b, a, Vector3(e, 0, 0), WHITE)
		# Solid balustrade, panelled in white with a black handrail.
		_hull(PackedVector3Array([a - Vector3(0.07, 0, 0), a + Vector3(0.07, 0, 0), b - Vector3(0.07, 0, 0), b + Vector3(0.07, 0, 0),
			a + Vector3(-0.07, 0.98, 0), a + Vector3(0.07, 0.98, 0), b + Vector3(-0.07, 0.98, 0), b + Vector3(0.07, 0.98, 0)]))
		for way: float in [-1.0, 1.0]:
			_kit.quad(a + Vector3(way * 0.05, 0, 0), b + Vector3(way * 0.05, 0, 0), b + Vector3(way * 0.05, 0.9, 0), a + Vector3(way * 0.05, 0.9, 0), Vector3(way, 0, 0), PANE)
		_kit.tube(a + Vector3.UP * 0.94, b + Vector3.UP * 0.94, 0.085, INK, 8)
		_kit.tube(a + Vector3.UP * 0.05, b + Vector3.UP * 0.05, 0.10, STEEL_DARK, 6)
	_words("LOUNGE", Vector3(STEPS + 1.19, 1.25, s * 7.4), 90.0, 70, INK)


func _shops(s: float) -> void:
	# Shop fronts along the wall, shallow but lit, between the lounge and the gate.
	var fronts := [[12.2, 14.2, "BOOKS", CORAL], [16.3, 20.3, "LAST CALL COFFEE", CARPET]]
	for shop: Array in fronts:
		var a: float = shop[0]
		var b: float = shop[1]
		var mid := (a + b) * 0.5
		var tint: Color = shop[3]
		_kit.batch = "main"
		_kit.box(Vector3(SHOPS + 0.06, 1.7, s * mid), Vector3(0.12, 3.4, b - a), TIMBER_DARK, Basis.IDENTITY, 0.0)
		_kit.batch = "glow"
		_kit.box(Vector3(SHOPS + 0.13, 1.5, s * mid), Vector3(0.03, 2.3, b - a - 0.4), Color("F3D9A4"), Basis.IDENTITY, 0.0)
		_kit.batch = "main"
		for r in 3:
			_kit.box(Vector3(SHOPS + 0.22, 0.75 + r * 0.62, s * mid), Vector3(0.22, 0.06, b - a - 0.5), TIMBER, Basis.IDENTITY, 0.0)
			var count := int((b - a - 0.6) / 0.26)
			for k in count:
				var tall := 0.24 + 0.05 * ((k * 7 + r * 3) % 5)
				_kit.box(Vector3(SHOPS + 0.24, 0.78 + r * 0.62 + tall * 0.5, s * (a + 0.42 + k * 0.26)), Vector3(0.14, tall, 0.17), [CORAL, SIGN, CARPET, WHITE, STEEL_DARK][(k * 3 + r) % 5], Basis.IDENTITY, 0.0)
		# Striped awning and name.
		var bars := int((b - a) / 0.4)
		for k in bars:
			var z0 := a + k * (b - a) / bars
			var z1 := z0 + (b - a) / bars
			_kit.quad(Vector3(SHOPS + 0.1, 3.35, s * z0), Vector3(SHOPS + 0.1, 3.35, s * z1), Vector3(SHOPS + 0.72, 2.92, s * z1), Vector3(SHOPS + 0.72, 2.92, s * z0), Vector3(0.6, 0.8, 0), tint if k % 2 else WHITE)
			_kit.quad(Vector3(SHOPS + 0.1, 3.33, s * z0), Vector3(SHOPS + 0.1, 3.33, s * z1), Vector3(SHOPS + 0.72, 2.90, s * z1), Vector3(SHOPS + 0.72, 2.90, s * z0), Vector3(-0.6, -0.8, 0), tint.darkened(0.3))
		_words(shop[2], Vector3(SHOPS + 0.05, 3.85, s * mid), 90.0, 84, INK)


func _seating(s: float) -> void:
	# Rows of gate seats: low cover along the glass, with planters between.
	for v: float in [9.3, 12.4]:
		_seats(Vector3(3.5, 0, s * v), 2.0)
	_planter(Vector3(3.6, 0, s * 10.9), 0.62)
	_planter(Vector3(-3.0, 0, s * 20.2), 0.62)
	_planter(Vector3(4.2, 0, s * 20.2), 0.62)
	# Luggage trolleys left by the wall.
	_trolley(Vector3(-0.4, 0, s * 20.0), 0.2)


func _seats(at: Vector3, long: float) -> void:
	_solid(at + Vector3.UP * 0.48, Vector3(1.24, 0.96, long))
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.24, Vector3(0.14, 0.34, long), STEEL_DARK, Basis.IDENTITY, 0.0)
	for e: float in [-1.0, 1.0]:
		_kit.box(at + Vector3(0, 0.05, e * (long * 0.5 - 0.2)), Vector3(1.0, 0.10, 0.12), STEEL_DARK, Basis.IDENTITY, 0.0)
		for k in 3:
			var z := (k - 1) * long / 3.0
			_kit.box(at + Vector3(e * 0.33, 0.45, z), Vector3(0.54, 0.12, long / 3.0 - 0.07), CORAL, Basis.IDENTITY, 0.04)
			_kit.box(at + Vector3(e * 0.10, 0.74, z), Vector3(0.12, 0.52, long / 3.0 - 0.07), CORAL.darkened(0.12), Basis(Vector3.BACK, e * 0.16), 0.04)


func _planter(at: Vector3, radius: float) -> void:
	_pillar(at, radius, 1.5)
	_kit.batch = "props"
	_kit.tube(at, at + Vector3.UP * 0.62, radius * 0.8, WHITE, 16, radius)
	_kit.tube(at + Vector3.UP * 0.60, at + Vector3.UP * 0.64, radius * 0.9, TIMBER_DARK, 16)
	for i in 11:
		var a := TAU * i / 11.0 + at.z
		var way := Vector3(cos(a), 0, sin(a))
		var tall := 0.75 + 0.2 * (i % 3)
		var root := at + Vector3.UP * 0.62 + way * 0.14
		var knee := root + way * 0.26 + Vector3.UP * tall
		var tip := knee + way * 0.42 - Vector3.UP * 0.12
		var wide := Vector3(-way.z, 0, way.x) * 0.13
		var tint := LEAF if i % 2 else LEAF.lightened(0.12)
		for face: float in [1.0, -1.0]:
			_kit.quad(root - wide * 0.4, root + wide * 0.4, knee + wide, knee - wide, (Vector3.UP * 0.6 - way) * face, tint)
			_kit._tri(knee - wide, knee + wide, tip, Vector3.UP * face, tint.lightened(0.05))


func _trolley(at: Vector3, turn: float) -> void:
	_solid(at + Vector3.UP * 0.55, Vector3(1.0, 1.1, 1.3), Basis(Vector3.UP, turn))
	var spin := Basis(Vector3.UP, turn)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.22, Vector3(0.8, 0.07, 1.2), STEEL, spin, 0.0)
	for x: float in [-0.34, 0.34]:
		for z: float in [-0.48, 0.48]:
			_kit.tube(at + spin * Vector3(x - 0.03, 0.10, z), at + spin * Vector3(x + 0.03, 0.10, z), 0.10, INK, 10)
		_kit.tube(at + spin * Vector3(x, 0.2, 0.56), at + spin * Vector3(x, 1.05, 0.66), 0.03, STEEL, 6)
	_kit.tube(at + spin * Vector3(-0.38, 1.05, 0.66), at + spin * Vector3(0.38, 1.05, 0.66), 0.045, CORAL, 7)
	_kit.box(at + spin * Vector3(0, 0.44, -0.05), Vector3(0.72, 0.34, 0.95), CARPET, spin, 0.05)
	_kit.box(at + spin * Vector3(0.04, 0.76, 0.0), Vector3(0.6, 0.28, 0.78), SIGN, spin, 0.05)


# --- The bend ---------------------------------------------------------------------------------------------------

func _lounge() -> void:
	# The deck follows the bend.
	_kit.ground_shade = false
	for s: float in [1.0, -1.0]:
		_wing(s)
		var inner := _seam(DECK_IN)
		var outer := _seam(SHOPS)
		var corners := [Vector3(SHOPS, 0, s * outer), Vector3(DECK_IN, 0, s * inner), Vector3(DECK_IN, 0, s * DECK_END), Vector3(SHOPS, 0, s * DECK_END)]
		var form := PackedVector3Array()
		for c: Vector3 in corners:
			form.append(c + Vector3.UP * (DECK - 0.26))
			form.append(c + Vector3.UP * DECK)
		_hull(form)
		_kit.batch = "main"
		_kit.quad(corners[0] + Vector3.UP * (DECK - 0.26), corners[1] + Vector3.UP * (DECK - 0.26), corners[2] + Vector3.UP * (DECK - 0.26), corners[3] + Vector3.UP * (DECK - 0.26), Vector3.DOWN, TIMBER_DARK)
		_kit.quad(corners[1] + Vector3.UP * (DECK - 0.34), corners[2] + Vector3.UP * (DECK - 0.34), corners[2] + Vector3.UP * (DECK + 0.02), corners[1] + Vector3.UP * (DECK + 0.02), Vector3.RIGHT, SIGN)
		_kit.quad(corners[2] + Vector3.UP * (DECK - 0.34), corners[3] + Vector3.UP * (DECK - 0.34), corners[3] + Vector3.UP * (DECK + 0.02), corners[2] + Vector3.UP * (DECK + 0.02), Vector3(0, 0, s), SIGN)
		_kit.batch = "floor"
		for k in 6:
			var u0 := SHOPS + k * (DECK_IN - SHOPS) / 6.0
			_strip(u0, u0 + (DECK_IN - SHOPS) / 6.0, -4.0, DECK_END, s, DECK + 0.004, CARPET if k % 2 else CARPET_B)
		# Slotted lights under the deck.
		_kit.batch = "glow"
		for u: float in [-7.2, -5.6]:
			_kit.box(Vector3(u, DECK - 0.27, s * (_seam(u) + 4.6) * 0.5), Vector3(0.12, 0.02, 4.6 - _seam(u) - 0.5), Color("FFE9C4"), Basis.IDENTITY, 0.0)
		# Parapet: solid low panel with a timber rail.
		_kit.batch = "main"
		var from := inner + 0.0
		_block(Vector3(DECK_IN - 0.14, DECK, s * from), Vector3(DECK_IN, DECK + 1.02, s * DECK_END))
		_brick(Vector3(DECK_IN - 0.12, DECK, s * from), Vector3(DECK_IN - 0.02, DECK + 0.94, s * DECK_END), WHITE, 0.0)
		_brick(Vector3(DECK_IN - 0.18, DECK + 0.92, s * from), Vector3(DECK_IN + 0.04, DECK + 1.04, s * DECK_END), TIMBER, 0.03)
		_block(Vector3(STEPS + 1.06, DECK, s * (DECK_END - 0.12)), Vector3(DECK_IN, DECK + 1.02, s * DECK_END))
		_brick(Vector3(STEPS + 1.06, DECK, s * (DECK_END - 0.12)), Vector3(DECK_IN, DECK + 1.0, s * DECK_END), WHITE, 0.0)
		_block(Vector3(SHOPS, DECK, s * (DECK_END - 0.12)), Vector3(STEPS - 1.06, DECK + 1.02, s * DECK_END))
		_brick(Vector3(SHOPS, DECK, s * (DECK_END - 0.12)), Vector3(STEPS - 1.06, DECK + 1.0, s * DECK_END), WHITE, 0.0)
		# Columns along the front edge.
		for v: float in [0.6, 4.7]:
			_pillar(Vector3(DECK_IN - 0.25, 0, s * v), 0.20, DECK)
			_kit.tube(Vector3(DECK_IN - 0.25, 0, s * v), Vector3(DECK_IN - 0.25, DECK - 0.26, s * v), 0.18, WHITE, 12)
			_kit.tube(Vector3(DECK_IN - 0.25, 0, s * v), Vector3(DECK_IN - 0.25, 0.16, s * v), 0.28, STEEL_DARK, 12)
		# Lounge armchairs up top, vending machines below, both against the wall.
		_solid(Vector3(-7.45, DECK + 0.45, s * 0.9), Vector3(0.9, 0.9, 1.4))
		_kit.batch = "props"
		_kit.box(Vector3(-7.45, DECK + 0.26, s * 0.9), Vector3(0.9, 0.34, 1.4), CORAL, Basis.IDENTITY, 0.08)
		_kit.box(Vector3(-7.80, DECK + 0.55, s * 0.9), Vector3(0.22, 0.75, 1.4), CORAL.darkened(0.1), Basis.IDENTITY, 0.08)
		for e: float in [-0.62, 0.62]:
			_kit.box(Vector3(-7.42, DECK + 0.45, s * 0.9 + e), Vector3(0.8, 0.5, 0.18), CORAL.darkened(0.16), Basis.IDENTITY, 0.06)
		for k in 2:
			var z := s * (2.2 + k * 1.15)
			_mass(Vector3(SHOPS, 0, z - 0.52), Vector3(SHOPS + 0.8, 2.1, z + 0.52), [JET_GREEN, CORAL][k], 0.05)
			_kit.batch = "glow"
			_kit.box(Vector3(SHOPS + 0.81, 1.3, z - 0.1), Vector3(0.02, 1.2, 0.66), Color("DDF6EC"), Basis.IDENTITY, 0.0)
			_kit.batch = "main"
			for r in 4:
				for c in 3:
					_kit.box(Vector3(SHOPS + 0.83, 0.85 + r * 0.29, z - 0.30 + c * 0.2), Vector3(0.03, 0.17, 0.10), [CORAL, SIGN, CARPET, STEEL_DARK][(r + c) % 4], Basis.IDENTITY, 0.0)
	_straight()
	_kit.ground_shade = true


func _desk() -> void:
	# Round information desk with the four-faced departures board hanging above it.
	var at := Vector3(-1.75, 0, 0)
	_pillar(at, 1.35, 1.12)
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.18, 1.22, INK, 24)
	_kit.tube(at + Vector3.UP * 0.18, at + Vector3.UP * 1.0, 1.26, WHITE, 24)
	for i in 24:
		var a := TAU * i / 24.0
		_kit.box(at + Vector3(cos(a) * 1.27, 0.58, sin(a) * 1.27), Vector3(0.05, 0.78, 0.15), TIMBER, Basis(Vector3.UP, -a), 0.0)
	_kit.tube(at + Vector3.UP * 1.0, at + Vector3.UP * 1.12, 1.40, TIMBER_DARK, 24)
	_kit.tube(at + Vector3.UP * 1.12, at + Vector3.UP * 1.13, 1.0, STEEL_DARK, 20)
	_kit.ground_shade = false
	_kit.tube(at + Vector3.UP * 1.12, at + Vector3.UP * 7.0, 0.10, WHITE, 10)
	# Board.
	var middle := at + Vector3.UP * 4.75
	_kit.box(middle, Vector3(3.4, 2.1, 3.4), INK, Basis.IDENTITY, 0.10)
	_kit.box(middle + Vector3.UP * 1.12, Vector3(3.7, 0.18, 3.7), SIGN, Basis.IDENTITY, 0.04)
	_kit.box(middle - Vector3.UP * 1.12, Vector3(3.7, 0.18, 3.7), SIGN, Basis.IDENTITY, 0.04)
	var names := ["AURORA", "KESTREL BAY", "PORT VALE", "MIRADOR", "SABLE ISLE"]
	for f in 4:
		var turn := Basis(Vector3.UP, f * PI * 0.5)
		for r in 5:
			_kit.batch = "glow"
			var y := 0.42 - r * 0.32
			_kit.box(middle + turn * Vector3(0, y, 1.705), Vector3(3.0, 0.27, 0.02), Color("28403D"), turn, 0.0)
			_kit.box(middle + turn * Vector3(1.15, y, 1.72), Vector3(0.52, 0.14, 0.02), Color("8FF0C6") if (r + f) % 3 else Color("FF8E6A"), turn, 0.0)
			_words(names[(r + f) % 5], middle + turn * Vector3(-0.35, y, 1.73), f * 90.0, 34, Color("FFE08A"))
		_words("DEPARTURES", middle + turn * Vector3(0, 0.80, 1.73), f * 90.0, 50, Color("F5F2E6"))
	_kit.ground_shade = true


# --- Outside: the stand -------------------------------------------------------------------------------------------------

func _stand(s: float) -> void:
	# Baggage train, freight containers and a fuel cart.
	_container(Vector3(14.9, 0, s * 7.6), Vector3(2.0, 1.75, 2.6), JET_GREEN)
	_container(Vector3(16.2, 0, s * 13.0), Vector3(2.0, 1.75, 2.4), CORAL)
	_tug(Vector3(10.5, 0, s * 8.3), s)
	# Blast fence closes the stand; the plane reaches over it.
	_block(Vector3(FENCE, 0, 0), Vector3(FENCE + 1, 9, s * 24))
	_kit.batch = "main"
	for i in 14:
		var z := s * (0.85 + i * 1.7)
		var tint := WHITE if i % 2 else CORAL
		_kit.quad(Vector3(FENCE, 0.12, z - 0.83), Vector3(FENCE, 0.12, z + 0.83), Vector3(FENCE + 0.7, 2.15, z + 0.83), Vector3(FENCE + 0.7, 2.15, z - 0.83), Vector3(-1, 0.3, 0), tint)
		_kit.quad(Vector3(FENCE, 0.12, z - 0.83), Vector3(FENCE, 0.12, z + 0.83), Vector3(FENCE + 0.7, 2.15, z + 0.83), Vector3(FENCE + 0.7, 2.15, z - 0.83), Vector3(1, -0.3, 0), STEEL)
		_kit.box(Vector3(FENCE + 0.84, 1.04, z), Vector3(0.12, 2.08, 0.12), STEEL_DARK, Basis.IDENTITY, 0.0)
	# The stand's far corner, beyond the end of the building.
	_block(Vector3(9, 0, s * 19.6), Vector3(FENCE + 1, 9, s * 21))
	_kit.batch = "main"
	for i in 5:
		_kit.box(Vector3(12.9 + i * 1.02, 0.95, s * 19.5), Vector3(0.94, 1.9, 0.12), WHITE if i % 2 else CORAL, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(12.9 + i * 1.02, 0.1, s * 19.5), Vector3(0.94, 0.2, 0.5), STEEL_DARK, Basis.IDENTITY, 0.0)
	# A leg under the air bridge on one side; a belt loader the same size on the other.
	var leg := Vector3(12.2, 0, s * 3.9)
	_block(leg - Vector3(0.45, 0, 0.45), leg + Vector3(0.45, 2.6, 0.45))
	_kit.box(leg + Vector3.UP * 1.4, Vector3(0.55, 2.8, 0.55), WHITE_DIM, Basis.IDENTITY, 0.05)
	_kit.box(leg + Vector3.UP * 0.45, Vector3(0.9, 0.5, 0.9), SIGN, Basis.IDENTITY, 0.06)
	for e: float in [-0.42, 0.42]:
		_kit.tube(leg + Vector3(e - 0.1, 0.34, 0), leg + Vector3(e + 0.1, 0.34, 0), 0.34, INK, 14)


func _container(at: Vector3, size: Vector3, tint: Color) -> void:
	_solid(at + Vector3.UP * size.y * 0.5, size)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.12, Vector3(size.x, 0.14, size.z), STEEL_DARK, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * (size.y * 0.5 + 0.1), Vector3(size.x - 0.06, size.y - 0.2, size.z - 0.06), WHITE_DIM, Basis.IDENTITY, 0.10)
	for e: float in [-1.0, 1.0]:
		_kit.box(at + Vector3(e * (size.x * 0.5 - 0.02), size.y * 0.55, 0), Vector3(0.05, size.y * 0.42, size.z - 0.3), tint, Basis.IDENTITY, 0.0)
		_kit.box(at + Vector3(0, size.y * 0.55, e * (size.z * 0.5 - 0.02)), Vector3(size.x - 0.3, size.y * 0.42, 0.05), tint, Basis.IDENTITY, 0.0)


func _tug(at: Vector3, s: float) -> void:
	# The little tractor and one loaded cart, nose to tail.
	_solid(at + Vector3.UP * 0.55, Vector3(1.3, 1.1, 1.9))
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.52, Vector3(1.24, 0.5, 1.9), SIGN, Basis.IDENTITY, 0.08)
	_kit.box(at + Vector3(0, 0.88, -s * 0.5), Vector3(1.1, 0.34, 0.8), SIGN, Basis.IDENTITY, 0.08)
	_kit.box(at + Vector3(0, 0.82, s * 0.45), Vector3(0.8, 0.22, 0.6), INK, Basis.IDENTITY, 0.05)
	_kit.tube(at + Vector3(0, 0.9, -s * 0.02), at + Vector3(0, 1.22, s * 0.1), 0.035, INK, 6)
	for x: float in [-0.56, 0.56]:
		for z: float in [-0.6, 0.6]:
			_kit.tube(at + Vector3(x - 0.12, 0.3, z), at + Vector3(x + 0.12, 0.3, z), 0.3, INK, 14)


func _ring(x: float, y: float, radius: float, n: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var a := TAU * i / n
		out.append(Vector3(x, y + cos(a) * radius, sin(a) * radius))
	return out


func _jet() -> void:
	# Nose over the stand, tail far beyond the fence.
	_kit.batch = "main"
	_kit.ground_shade = false
	var rows := [[NOSE, -0.55, 0.12], [NOSE + 0.35, -0.48, 0.62], [NOSE + 1.0, -0.34, 1.12], [NOSE + 1.9, -0.18, 1.55], [NOSE + 3.0, -0.05, 1.86], [NOSE + 4.4, 0.0, JET_R], [30.0, 0.0, JET_R], [36.0, 0.35, 1.7], [44.0, 1.1, 0.5]]
	const N := 28
	for r in rows.size() - 1:
		var a := _ring(rows[r][0], JET_Y + rows[r][1], rows[r][2], N)
		var b := _ring(rows[r + 1][0], JET_Y + rows[r + 1][1], rows[r + 1][2], N)
		for i in N:
			var mid := (i + 0.5) / N * TAU
			var tint := JET if cos(mid) > -0.42 else JET_GREEN
			_kit.quad(a[i], b[i], b[i + 1], a[i + 1], Vector3(-0.25 if r < 5 else 0.1, cos(mid), sin(mid)), tint)
	# Gold cheat line, windows and doors.
	for e: float in [-1.0, 1.0]:
		_kit.box(Vector3(21.5, JET_Y - 0.62, e * (JET_R - 0.08)), Vector3(19.0, 0.14, 0.08), SIGN, Basis(Vector3.RIGHT, e * 0.30), 0.0)
		for i in 19:
			_kit.box(Vector3(14.6 + i * 0.86, JET_Y + 0.42, e * (JET_R - 0.03)), Vector3(0.34, 0.46, 0.08), INK, Basis(Vector3.RIGHT, -e * 0.2), 0.03)
		_kit.box(Vector3(12.9, JET_Y + 0.05, e * (JET_R - 0.02)), Vector3(0.95, 1.75, 0.08), WHITE_DIM, Basis.IDENTITY, 0.04)
		# Cockpit panes lie on the brow, wrapping back to the sides.
		for pane: Array in [[0.05, 0.50, 0.08, 0.92], [0.56, 0.98, 0.16, 1.0], [1.04, 1.36, 0.36, 1.0]]:
			var corner := func(turn: float, along: float) -> Vector3:
				var low: Array = rows[2]
				var high: Array = rows[3]
				var radius := lerpf(low[2], high[2], along) + 0.025
				return Vector3(lerpf(low[0], high[0], along), JET_Y + lerpf(low[1], high[1], along) + cos(turn) * radius, e * sin(turn) * radius)
			var middle: float = (pane[0] + pane[1]) * 0.5
			_kit.quad(corner.call(pane[0], pane[2]), corner.call(pane[1], pane[2]), corner.call(pane[1], pane[3]), corner.call(pane[0], pane[3]), Vector3(-0.4, cos(middle), e * sin(middle)), INK)
	for e: float in [1.0, -1.0]:
		var name_plate := _words("XENIA AIR", Vector3(17.6, JET_Y + 1.27, e * 1.70), 0.0 if e > 0.0 else 180.0, 130, JET_GREEN)
		name_plate.basis = name_plate.basis * Basis(Vector3.RIGHT, -0.64)
	# Wings, engines, tail, all beyond the fence.
	for e: float in [-1.0, 1.0]:
		var root := Vector3(20.5, JET_Y - 1.0, e * 1.7)
		var tip := Vector3(30.5, JET_Y + 0.2, e * 17.0)
		for face: float in [1.0, -1.0]:
			_kit.quad(root + Vector3.UP * face * 0.22, tip + Vector3.UP * face * 0.08, tip + Vector3(2.2, face * 0.08, 0), root + Vector3(6.4, face * 0.22, 0), Vector3(0, face, 0), JET if face > 0.0 else WHITE_DIM)
		_kit.quad(root + Vector3.UP * 0.22, tip + Vector3.UP * 0.08, tip - Vector3.UP * 0.08, root - Vector3.UP * 0.22, Vector3(-1, 0, 0), JET_GREEN)
		_kit.quad(tip, tip + Vector3(2.2, 0, 0), tip + Vector3(2.6, 1.6, e * 0.4), tip + Vector3(1.4, 1.6, e * 0.4), Vector3(0, 0, e), JET_GREEN)
		_kit.quad(tip, tip + Vector3(2.2, 0, 0), tip + Vector3(2.6, 1.6, e * 0.4), tip + Vector3(1.4, 1.6, e * 0.4), Vector3(0, 0, -e), JET_GREEN)
		var pod := Vector3(20.6, 2.35, e * 6.4)
		_kit.tube(pod, pod + Vector3(3.6, 0.1, 0), 1.05, JET_GREEN, 18, 0.75)
		_kit.tube(pod - Vector3(0.12, 0, 0), pod + Vector3(0.05, 0, 0), 1.12, STEEL, 18)
		_kit.tube(pod - Vector3(0.14, 0, 0), pod - Vector3(0.13, 0, 0), 0.92, INK, 18)
		_kit.tube(pod - Vector3(0.4, 0, 0), pod - Vector3(0.12, 0, 0), 0.05, SIGN, 10, 0.26)
		_kit.box(pod + Vector3(2.2, 1.25, 0), Vector3(2.0, 0.8, 0.24), WHITE_DIM, Basis.IDENTITY, 0.0)
		_kit.tube(Vector3(25.0, 0.6, e * 2.4), Vector3(25.0, JET_Y - 1.2, e * 2.2), 0.18, STEEL, 8)
		for k: float in [-0.5, 0.5]:
			_kit.tube(Vector3(25.0 + k, 0.55, e * 2.4 - 0.45), Vector3(25.0 + k, 0.55, e * 2.4 + 0.45), 0.55, INK, 14)
		_kit.quad(Vector3(37.5, JET_Y + 0.9, e * 0.5), Vector3(42.0, JET_Y + 1.2, e * 6.0), Vector3(43.6, JET_Y + 1.2, e * 6.0), Vector3(42.0, JET_Y + 0.9, e * 0.3), Vector3.UP, JET)
		_kit.quad(Vector3(34.5, JET_Y + 1.8, e * 0.14), Vector3(40.6, JET_Y + 8.4, e * 0.08), Vector3(43.8, JET_Y + 8.4, e * 0.08), Vector3(42.6, JET_Y + 1.4, e * 0.14), Vector3(0, 0, e), JET_GREEN)
	# Nose gear: a solid post in the open middle of the stand.
	var gear := Vector3(13.4, 0, 0)
	_pillar(gear, 0.42, 2.7)
	_kit.ground_shade = true
	_kit.tube(gear + Vector3.UP * 0.35, gear + Vector3.UP * 2.9, 0.13, STEEL, 10)
	_kit.tube(gear + Vector3(-0.1, 1.0, 0), gear + Vector3(1.4, 2.8, 0), 0.08, STEEL, 8)
	for e: float in [-0.26, 0.26]:
		_kit.tube(gear + Vector3(0, 0.38, e - 0.11), gear + Vector3(0, 0.38, e + 0.11), 0.38, INK, 16)
		_kit.tube(gear + Vector3(0, 0.38, e - 0.12), gear + Vector3(0, 0.38, e + 0.12), 0.18, STEEL, 12)
	for z: float in [-0.75, 0.75]:
		_kit.box(gear + Vector3(0, 0.14, z), Vector3(0.6, 0.28, 0.22), SIGN, Basis.IDENTITY, 0.05)
	# Air bridge from the south wing to the front door, well over head height.
	var a := Vector3(8.2, 4.35, 8.2)
	var b := Vector3(12.9, 4.5, 2.55)
	var along := (b - a).normalized()
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var long := a.distance_to(b)
	_kit.ground_shade = false
	_kit.box((a + b) * 0.5, Vector3(long, 2.5, 2.1), WHITE, turn, 0.08)
	_kit.box((a + b) * 0.5 - Vector3.UP * 1.18, Vector3(long + 0.1, 0.22, 2.3), JET_GREEN, turn, 0.03)
	for k in 6:
		for e: float in [-1.0, 1.0]:
			_kit.box((a + b) * 0.5 + turn * Vector3((k - 2.5) * long / 6.6, 0.22, e * 1.055), Vector3(0.75, 1.1, 0.04), INK.lightened(0.10), turn, 0.0)
	_kit.box(b - Vector3(0, 0, 0.2), Vector3(1.9, 2.7, 1.3), INK, Basis.IDENTITY, 0.10)
	# The belt loader mirrors its height on the north side.
	var toe := Vector3(9.6, 0.9, -5.0)
	var top := Vector3(14.6, 3.5, -2.3)
	var slope := (top - toe).normalized()
	_kit.box((toe + top) * 0.5 + Vector3.UP * 0.45, Vector3(toe.distance_to(top), 0.22, 0.9), SIGN, Basis.looking_at(slope, Vector3.UP) * Basis(Vector3.UP, PI * 0.5), 0.03)
	_kit.ground_shade = true


# --- Beyond the fence -----------------------------------------------------------------------------------------------------------

func _airfield() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	# Tarmac slabs on the stand, trimmed under the building's floor.
	_flat(4.0, -26, 60, 26, -0.012, TARMAC)
	for ix in 5:
		for iz in 10:
			if (ix + iz) % 2:
				_flat(6.0 + ix * 4.4, -22 + iz * 4.4, 10.4 + ix * 4.4, -17.6 + iz * 4.4, -0.008, TARMAC_B)
	# Lead-in line, stop bar and stand number.
	_flat(9.0, -0.10, 60, 0.10, 0.004, LINE)
	_flat(8.9, -1.4, 9.15, 1.4, 0.004, LINE)
	for s: float in [1.0, -1.0]:
		for i in 9:
			_flat(8.6 + i * 1.0, s * 9.6 - 0.07, 9.2 + i * 1.0, s * 9.6 + 0.07, 0.004, WHITE)
	_kit.batch = "far"
	_flat(60, -420, 700, 420, -0.05, GRASS)
	_flat(4, 26, 60, 420, -0.05, GRASS)
	_flat(4, -420, 60, -26, -0.05, GRASS)
	_flat(120, -420, 150, 420, -0.03, TARMAC)
	for i in 24:
		_flat(134.2, -400 + i * 34, 135.8, -384 + i * 34, -0.02, WHITE)
	# Control tower, hangars and low hills.
	var tower := Vector3(74, 0, -46)
	_kit.tube(tower, tower + Vector3.UP * 25, 2.6, WHITE, 14, 1.9)
	_kit.tube(tower + Vector3.UP * 25, tower + Vector3.UP * 27, 2.2, JET_GREEN, 14, 5.0)
	_kit.tube(tower + Vector3.UP * 27, tower + Vector3.UP * 30.5, 4.6, INK, 14, 5.4)
	_kit.tube(tower + Vector3.UP * 30.5, tower + Vector3.UP * 31.4, 5.7, WHITE, 14)
	_kit.tube(tower + Vector3.UP * 31.4, tower + Vector3.UP * 38, 0.2, CORAL, 6)
	for i in 4:
		var at := Vector3(96, 0, 34 + i * 26)
		_kit.box(at + Vector3.UP * 5, Vector3(22, 10, 22), WHITE_DIM if i % 2 else STEEL, Basis.IDENTITY, 0.0)
		_kit.tube(at + Vector3(-11, 10, 0), at + Vector3(11, 10, 0), 9.6, STEEL_DARK if i % 2 else STEEL, 16, -1.0)
	for i in 26:
		var a := -1.45 + i * 0.116
		var far := Vector3(cos(a), 0, sin(a)) * (380 + 26 * (i % 3))
		var tall := 24.0 + 13.0 * ((i * 7) % 5)
		_kit.tube(far - Vector3.UP * 6, far + Vector3.UP * tall, 74, Color("8FA39B") if i % 2 else Color("9DAFA2"), 7, 14)
	# A second jet far across the field.
	var other := Vector3(100, 3.2, -14)
	_kit.tube(other, other + Vector3(0, 0, -26), 2.0, JET, 12)
	_kit.tube(other, other + Vector3(0, -0.4, 3), 2.0, JET, 12, 0.3)
	_kit.quad(other + Vector3(0, 1.4, -21), other + Vector3(0, 8.0, -25), other + Vector3(0, 8.0, -27), other + Vector3(0, 1.4, -26), Vector3(-1, 0, 0), CORAL)
	_kit.ground_shade = true
