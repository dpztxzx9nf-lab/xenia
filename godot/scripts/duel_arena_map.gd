extends "res://scripts/team_site.gd"
## Arena 01: a round bowl of turf steps under an afternoon sky. Clay floor, curved garden
## walls for cover, a bronze armillary sphere in the middle, white columns round the rim.
## The floor is flat and every wall is curved, so the duel rival slides round them.

const TURF := Color("4E8C48")
const TURF_B := Color("62A052")
const TURF_DIM := Color("366B43")
const CLAY := Color("B4603F")
const CLAY_B := Color("A35338")
const LIME := Color("DDD5C2")
const STONE := Color("D8D0BD")
const STONE_DIM := Color("B3B3A8")
const STONE_DARK := Color("7C8783")
const BRONZE := Color("B4772F")
const BRONZE_DARK := Color("7A4E27")
const VERDIGRIS := Color("4FA08C")
const LEAF := Color("2F6B47")
const LEAF_B := Color("3D8052")
const SHADE := Color("33413E")
const RIM := 12.4            # inner face of the bowl
const PODIUM := 2.7
const TIERS := 6
const STEP_OUT := 1.55
const STEP_UP := 0.92
const RING := 6.3            # middle line of the curved walls
const SUN := Vector3(-0.62, 0.66, -0.36)
const SIDES := 48
const HEART := Vector3(0, 6.75, 0)


func _init() -> void:
	map_id = "arena"
	mode_id = ""


static func _at(angle: float, reach: float, high := 0.0) -> Vector3:
	return Vector3(cos(angle) * reach, high, sin(angle) * reach)


func _light() -> void:
	_sky("res://shaders/meadow_sky.gdshader", {"sun_way": SUN})
	_air(Color("8FD3DC"), Color("BFDDE6"), 0.56, Color("BFE3DC"), 0.0012)
	_sun(SUN, Color("FFE9BE"), 0.68, 60.0)


func _build() -> void:
	_block(Vector3(-20, -2, -20), Vector3(20, 0, 20))
	_floor()
	_bowl()
	_gates()
	_sphere()
	_garden_walls()
	_rim()
	_land()


## A band of a ring lying flat.
func _band(inner: float, outer: float, from: float, to: float, y: float, color: Color, cuts := 0) -> void:
	var n := cuts if cuts > 0 else maxi(1, ceili(absf(to - from) / (TAU / SIDES)))
	for i in n:
		var a := lerpf(from, to, float(i) / n)
		var b := lerpf(from, to, float(i + 1) / n)
		_kit.quad(_at(a, inner, y), _at(b, inner, y), _at(b, outer, y), _at(a, outer, y), Vector3.UP, color)


## An upright band facing in or out.
func _face(reach: float, from: float, to: float, low: float, high: float, facing: float, color: Color) -> void:
	var n := maxi(1, ceili(absf(to - from) / (TAU / SIDES)))
	for i in n:
		var a := lerpf(from, to, float(i) / n)
		var b := lerpf(from, to, float(i + 1) / n)
		_kit.quad(_at(a, reach, low), _at(b, reach, low), _at(b, reach, high), _at(a, reach, high), _at((a + b) * 0.5, facing), color)


func _floor() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	# Raked clay in sun rays, lime lines, a stone star round the sphere.
	for i in 24:
		_band(2.9, RIM + 0.1, TAU * i / 24.0, TAU * (i + 1) / 24.0, 0.0, CLAY if i % 2 else CLAY_B)
	for i in 24:
		_kit._tri(Vector3.ZERO, _at(TAU * i / 24.0, 2.9), _at(TAU * (i + 1) / 24.0, 2.9), Vector3.UP, TURF_DIM)
	for i in 16:
		var a := TAU * i / 16.0
		_kit._tri(_at(a - 0.14, 1.5, 0.006), _at(a, 2.8 if i % 2 else 2.35, 0.006), _at(a + 0.14, 1.5, 0.006), Vector3.UP, VERDIGRIS if i % 2 else STONE)
	_band(2.86, 3.02, 0, TAU, 0.008, LIME)
	_band(8.55, 8.67, 0, TAU, 0.008, LIME)
	_band(11.75, RIM + 0.1, 0, TAU, 0.008, STONE_DIM)
	for s: float in [1.0, -1.0]:
		var tint := BLUE if s > 0.0 else ORANGE
		_band(9.9, 10.15, s * PI * 0.5 - 0.24, s * PI * 0.5 + 0.24, 0.012, tint)
	_kit.ground_shade = true


func _bowl() -> void:
	# One tall ring of solids behind the podium wall keeps everybody on the clay.
	for i in SIDES:
		var a := TAU * (i + 0.5) / SIDES
		var turn := Basis(Vector3.UP, -a)
		_solid(_at(a, RIM + 0.5, 5.0), Vector3(1.0, 10.0, TAU * (RIM + 0.5) / SIDES + 0.12), turn)
	_kit.batch = "main"
	# Podium: stone wall with a darker foot, a coping, and shallow panels.
	_face(RIM, 0, TAU, 0.0, 0.42, -1.0, STONE_DARK)
	_face(RIM + 0.03, 0, TAU, 0.42, PODIUM, -1.0, STONE_DIM)
	_kit.ground_shade = false
	_face(RIM - 0.10, 0, TAU, PODIUM - 0.05, PODIUM + 0.16, -1.0, STONE)
	_band(RIM - 0.10, RIM + 0.55, 0, TAU, PODIUM + 0.16, STONE)
	_band(RIM - 0.10, RIM + 0.05, 0, TAU, PODIUM - 0.05, STONE_DARK)
	for i in 24:
		var a := TAU * (i + 0.5) / 24.0
		if absf(sin(a)) > 0.965:
			continue
		var turn := Basis(Vector3.UP, -a)
		_kit.box(_at(a - TAU / 48.0, RIM - 0.04, 1.42), Vector3(0.16, 2.5, 0.34), STONE, Basis(Vector3.UP, -(a - TAU / 48.0)), 0.03)
		_kit.box(_at(a, RIM + 0.0, 1.55), Vector3(0.05, 1.35, 1.75), STONE_DARK.lightened(0.18), turn, 0.0)
		# A bronze disc in every other panel.
		if i % 2:
			_kit.tube(_at(a, RIM + 0.02, 1.58), _at(a, RIM - 0.10, 1.58), 0.42, BRONZE, 16, 0.36)
			_kit.tube(_at(a, RIM - 0.09, 1.58), _at(a, RIM - 0.15, 1.58), 0.15, VERDIGRIS, 10, 0.11)
	# Turf steps with stone fronts, cut by four stairs.
	for t in TIERS:
		var inner := RIM + 0.55 + t * STEP_OUT
		var y := PODIUM + 0.16 + t * STEP_UP
		# A steep grass bank, so the bowl looks green from the floor too, then a stone seat edge.
		for i in SIDES:
			var a := TAU * i / SIDES
			var b := TAU * (i + 1) / SIDES
			_kit.quad(_at(a, inner, y), _at(b, inner, y), _at(b, inner + 0.55, y + STEP_UP - 0.20), _at(a, inner + 0.55, y + STEP_UP - 0.20), _at((a + b) * 0.5, -1.0, 0.7), TURF if t % 2 else TURF_B)
		_face(inner + 0.50, 0, TAU, y + STEP_UP - 0.22, y + STEP_UP, -1.0, STONE)
		_band(inner + 0.50, inner + 0.95, 0, TAU, y + STEP_UP, STONE)
		_band(inner + 0.95, inner + STEP_OUT, 0, TAU, y + STEP_UP, TURF if t % 2 else TURF_B)
	for q in 8:
		var a := TAU * (q + 0.5) / 8.0
		var turn := Basis(Vector3.UP, -a)
		for k in TIERS * 2:
			var y := PODIUM + 0.16 + (k + 1) * STEP_UP * 0.5
			_kit.box(_at(a, RIM + 0.72 + k * STEP_OUT * 0.5 + 0.10, y - 0.42), Vector3(STEP_OUT * 0.5 + 0.40, 0.88, 1.30), STONE if k % 2 else STONE_DIM, turn, 0.0)
	_kit.ground_shade = true


func _gates() -> void:
	for s: float in [1.0, -1.0]:
		var tint := BLUE if s > 0.0 else ORANGE
		var z := s * (RIM - 0.02)
		var out := Vector3(0, 0, -s)
		_kit.batch = "main"
		# A dark arched mouth with a bronze gate, framed in stone and capped by a turf bank.
		_kit.box(Vector3(0, 1.55, z + s * 0.20), Vector3(3.7, 3.1, 0.7), STONE, Basis.IDENTITY, 0.04)
		_kit.box(Vector3(0, 3.22, z + s * 0.16), Vector3(4.1, 0.30, 0.95), STONE_DIM, Basis.IDENTITY, 0.04)
		var face := z - s * 0.16
		_kit.quad(Vector3(-1.05, 0, face), Vector3(1.05, 0, face), Vector3(1.05, 1.75, face), Vector3(-1.05, 1.75, face), out, SHADE)
		for i in 10:
			var a := PI * i / 10.0
			var b := PI * (i + 1) / 10.0
			_kit._tri(Vector3(0, 1.75, face), Vector3(cos(a) * 1.05, 1.75 + sin(a) * 1.05, face), Vector3(cos(b) * 1.05, 1.75 + sin(b) * 1.05, face), out, SHADE)
			_kit.box(Vector3(cos((a + b) * 0.5) * 1.18, 1.75 + sin((a + b) * 0.5) * 1.18, face - s * 0.03), Vector3(0.24, 0.40, 0.14), STONE_DIM if i % 2 else STONE, Basis(Vector3.BACK, (a + b) * 0.5), 0.02)
		for i in 7:
			var x := (i - 3) * 0.30
			_kit.tube(Vector3(x, 0, face - s * 0.05), Vector3(x, 1.75 + sqrt(maxf(0.0, 1.0 - x * x)), face - s * 0.05), 0.035, BRONZE, 6)
		for y: float in [0.5, 1.75]:
			_kit.box(Vector3(0, y, face - s * 0.05), Vector3(2.1, 0.09, 0.09), BRONZE_DARK, Basis.IDENTITY, 0.0)
		for e: float in [-1.0, 1.0]:
			# Team pennants either side. Their colour shows which end you are at.
			_kit.box(Vector3(e * 2.75, 1.75, z - s * 0.10), Vector3(0.86, 1.9, 0.05), tint.darkened(0.12), Basis.IDENTITY, 0.0)
			_kit.tube(Vector3(e * 2.75 - 0.52, 2.72, z - s * 0.12), Vector3(e * 2.75 + 0.52, 2.72, z - s * 0.12), 0.04, BRONZE, 6)
			_kit.box(Vector3(e * 2.75, 1.85, z - s * 0.14), Vector3(0.34, 0.34, 0.04), LIME, Basis(Vector3.BACK, PI * 0.25), 0.0)
	_words("ARENA 01", Vector3(0, 3.22, RIM - 0.36), 180.0, 40, SHADE)
	_words("ARENA 01", Vector3(0, 3.22, -RIM + 0.36), 0.0, 40, SHADE)


## Three nested bronze rings on an arch. The lane through the middle stays open, as it always was here.
func _sphere() -> void:
	const PIER := 3.2
	for e: float in [-1.0, 1.0]:
		var foot := Vector3(e * PIER, 0, 0)
		_pillar(foot, 1.12, 3.2)
		_kit.batch = "main"
		_kit.ground_shade = true
		_kit.tube(foot, foot + Vector3.UP * 0.34, 1.14, STONE_DARK, 20)
		_kit.tube(foot + Vector3.UP * 0.34, foot + Vector3.UP * 2.62, 0.98, STONE, 20)
		_kit.tube(foot + Vector3.UP * 2.62, foot + Vector3.UP * 2.90, 1.02, STONE_DIM, 20, 1.16)
		_kit.tube(foot + Vector3.UP * 2.90, foot + Vector3.UP * 3.10, 1.16, STONE_DIM, 20)
		for i in 10:
			var a := TAU * i / 10.0
			_kit.box(foot + _at(a, 0.99, 1.48), Vector3(0.09, 2.1, 0.18), STONE_DIM, Basis(Vector3.UP, -a), 0.02)
	_kit.ground_shade = false
	const N := 14
	for i in N:
		var t := (i + 0.5) / N
		var a := PI * t
		var b := PI / N
		var at := Vector3(cos(a) * (PIER + 0.1), 3.05 + sin(a) * 1.15, 0)
		var step := Vector3(-sin(a) * (PIER + 0.1), cos(a) * 1.15, 0)
		_kit.box(at, Vector3(step.length() * b + 0.10, 0.62, 1.25), STONE if i % 2 else STONE_DIM, Basis(Vector3.BACK, atan2(step.y, step.x)), 0.02)
	_solid(Vector3(0, 3.95, 0), Vector3(4.6, 0.8, 1.2))
	_kit.tube(Vector3(0, 4.40, 0), Vector3(0, 5.0, 0), 0.80, BRONZE_DARK, 16, 0.26)
	_hoop(HEART, Basis(Vector3.RIGHT, 0.0), 1.95, 0.13, BRONZE)
	_hoop(HEART, Basis(Vector3.BACK, 0.41) * Basis(Vector3.RIGHT, PI * 0.5), 1.80, 0.11, VERDIGRIS)
	_hoop(HEART, Basis(Vector3.UP, PI * 0.5), 1.68, 0.10, BRONZE_DARK)
	var pole := Vector3(sin(-0.41), cos(0.41), 0)
	_kit.tube(HEART - pole * 2.0, HEART + pole * 2.35, 0.045, BRONZE, 8)
	_kit.tube(HEART + pole * 2.35, HEART + pole * 2.75, 0.13, BRONZE, 8, 0.0)
	for i in 6:
		var y0 := -cos(PI * i / 6.0) * 0.52
		var y1 := -cos(PI * (i + 1) / 6.0) * 0.52
		_kit.tube(HEART + Vector3.UP * y0, HEART + Vector3.UP * y1, maxf(0.01, sin(PI * i / 6.0) * 0.52), Color("F0B64A"), 14, maxf(0.01, sin(PI * (i + 1) / 6.0) * 0.52), false)
	_kit.ground_shade = true


## A ring standing in its own xy plane.
func _hoop(at: Vector3, turn: Basis, reach: float, thick: float, color: Color) -> void:
	const N := 36
	for i in N:
		var a := TAU * i / N
		var b := TAU * (i + 1) / N
		# Each piece runs a little into the next, which hides the joints.
		var p := turn * Vector3(cos(a), sin(a), 0) * reach
		var q := turn * Vector3(cos(b), sin(b), 0) * reach
		_kit.tube(at + p - (q - p) * 0.10, at + q + (q - p) * 0.10, thick, color, 8, -1.0, false)


## Curved walls: two tall with hedges on top, two low planters. The far pair is the near pair turned half way round.
func _garden_walls() -> void:
	for h in 2:
		var turn := PI * h
		_arc(turn + deg_to_rad(12), turn + deg_to_rad(58), RING, 2.15, true)
		_arc(turn + deg_to_rad(128), turn + deg_to_rad(160), RING + 0.5, 1.08, false)
		# Broken columns near the wall give a last bit of cover on the wide side.
		_stump(_at(turn + deg_to_rad(28), 9.75), 2.5)
		_stump(_at(turn + deg_to_rad(146), 10.0), 1.15)
		_drum_lying(_at(turn + deg_to_rad(119), 10.6), turn + deg_to_rad(119))


func _arc(from: float, to: float, reach: float, tall: float, hedge: bool) -> void:
	const HALF := 0.42
	var n := maxi(3, roundi((to - from) / deg_to_rad(7.0)))
	for i in n:
		var a := lerpf(from, to, (i + 0.5) / n)
		_solid(_at(a, reach, tall * 0.5), Vector3(HALF * 2, tall, (to - from) / n * (reach + HALF) + 0.02), Basis(Vector3.UP, -a))
	for a: float in [from, to]:
		_pillar(_at(a, reach), HALF + 0.12, tall + 0.12)
	_kit.batch = "main"
	_face(reach - HALF - 0.05, from, to, 0.0, 0.30, -1.0, STONE_DARK)
	_face(reach + HALF + 0.05, from, to, 0.0, 0.30, 1.0, STONE_DARK)
	_band(reach - HALF - 0.05, reach - HALF, from, to, 0.30, STONE_DIM)
	_band(reach + HALF, reach + HALF + 0.05, from, to, 0.30, STONE_DIM)
	var body := tall - (0.42 if hedge else 0.20)
	_face(reach - HALF, from, to, 0.30, body, -1.0, STONE)
	_face(reach + HALF, from, to, 0.30, body, 1.0, STONE)
	_kit.ground_shade = false
	_face(reach - HALF - 0.06, from, to, body, body + 0.16, -1.0, STONE_DIM)
	_face(reach + HALF + 0.06, from, to, body, body + 0.16, 1.0, STONE_DIM)
	_band(reach - HALF - 0.06, reach + HALF + 0.06, from, to, body + 0.16, STONE_DIM)
	# Planting, kept inside the solid's height so nothing seen is unprotected.
	var m := maxi(4, roundi((to - from) * reach / 0.55))
	for i in m:
		var a := lerpf(from, to, (i + 0.5) / m)
		_kit.box(_at(a, reach, body + 0.24), Vector3(0.62, 0.34 if hedge else 0.22, 0.60), LEAF if i % 2 else LEAF_B, Basis(Vector3.UP, -a + 0.2 * (i % 3)), 0.10)
		if not hedge and i % 2:
			_kit.box(_at(a, reach + 0.12, body + 0.36), Vector3(0.16, 0.13, 0.16), Color("F6D155") if i % 4 == 1 else Color("F2F0F4"), Basis(Vector3.UP, a), 0.04)
	_kit.ground_shade = true
	for a: float in [from, to]:
		var foot := _at(a, reach)
		_kit.tube(foot, foot + Vector3.UP * 0.30, HALF + 0.14, STONE_DARK, 14)
		_kit.tube(foot + Vector3.UP * 0.30, foot + Vector3.UP * tall, HALF + 0.05, STONE, 14)
		_kit.tube(foot + Vector3.UP * tall, foot + Vector3.UP * (tall + 0.14), HALF + 0.14, STONE_DIM, 14)


func _stump(foot: Vector3, tall: float) -> void:
	_pillar(foot, 0.50, tall)
	_kit.batch = "main"
	_kit.box(foot + Vector3.UP * 0.12, Vector3(1.08, 0.24, 1.08), STONE_DARK, Basis(Vector3.UP, 0.4), 0.03)
	_column(foot + Vector3.UP * 0.22, tall - 0.22, 0.44)


## A fluted shaft: a tube with narrow raised strips.
func _column(foot: Vector3, tall: float, reach: float) -> void:
	_kit.tube(foot, foot + Vector3.UP * tall, reach, STONE_DIM, 12, reach * 0.92)
	for i in 8:
		var a := TAU * i / 8.0
		_kit.box(foot + _at(a, reach * 0.95, tall * 0.5), Vector3(0.09, tall - 0.04, 0.15), STONE, Basis(Vector3.UP, -a), 0.0)


func _drum_lying(at: Vector3, angle: float) -> void:
	var along := _at(angle + PI * 0.5, 1.0)
	_solid(at + Vector3.UP * 0.46, Vector3(0.9, 0.92, 1.5), Basis(Vector3.UP, -angle))
	_kit.batch = "main"
	_kit.tube(at + Vector3.UP * 0.46 - along * 0.75, at + Vector3.UP * 0.46 + along * 0.75, 0.46, STONE_DIM, 14)
	_kit.tube(at + Vector3.UP * 0.46 - along * 0.78, at + Vector3.UP * 0.46 + along * 0.78, 0.16, STONE_DARK, 10)


## White columns round the top of the bowl, with a gap where the hills show, cypresses between.
func _rim() -> void:
	var reach := RIM + 0.55 + TIERS * STEP_OUT + 0.9
	var y := PODIUM + 0.16 + TIERS * STEP_UP
	_kit.batch = "main"
	_kit.ground_shade = false
	_band(reach - 0.9, reach + 2.4, 0, TAU, y, STONE_DIM)
	_face(reach + 2.4, 0, TAU, -3.0, y, 1.0, STONE_DARK)
	const N := 32
	for i in N:
		var a := TAU * (i + 0.5) / N
		var missing := i in [3, 4, 13, 21, 22, 23, 28]
		var foot := _at(a, reach, y)
		_kit.box(foot + Vector3.UP * 0.16, Vector3(1.15, 0.32, 1.15), STONE_DIM, Basis(Vector3.UP, -a), 0.03)
		if missing:
			_column(foot + Vector3.UP * 0.3, 0.8 + 0.5 * (i % 3), 0.40)
			continue
		_column(foot + Vector3.UP * 0.3, 4.2, 0.40)
		_kit.box(foot + Vector3.UP * 4.62, Vector3(1.1, 0.26, 1.1), STONE, Basis(Vector3.UP, -a), 0.03)
		if not (i + 1) % N in [3, 4, 13, 21, 22, 23, 28]:
			var b := a + TAU / N
			var mid := (a + b) * 0.5
			var span := _at(a, reach).distance_to(_at(b, reach))
			_kit.box(_at(mid, reach * cos(PI / N), y + 5.05), Vector3(0.95, 0.62, span + 0.5), STONE, Basis(Vector3.UP, -mid), 0.0)
			_kit.box(_at(mid, reach * cos(PI / N), y + 5.44), Vector3(1.25, 0.20, span + 0.6), STONE_DIM, Basis(Vector3.UP, -mid), 0.0)
	for i in 14:
		var a := TAU * (i + 0.35) / 14.0
		_cypress(_at(a, reach + 1.9 + 0.7 * (i % 2), y - 0.2), 5.6 + 1.7 * ((i * 5) % 3))
	# Bunting from the rim to the sphere's pole, high above play.
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0 + 0.10
		_bunting(_at(a, reach - 0.5, y + 4.4), HEART + Vector3(-0.94, 2.16, 0), i)
	_kit.ground_shade = true


func _cypress(foot: Vector3, tall: float) -> void:
	_kit.tube(foot, foot + Vector3.UP * 0.6, 0.13, BRONZE_DARK, 6)
	_kit.tube(foot + Vector3.UP * 0.4, foot + Vector3.UP * tall * 0.36, 0.42, LEAF, 9, 0.80, false)
	_kit.tube(foot + Vector3.UP * tall * 0.36, foot + Vector3.UP * tall * 0.72, 0.80, LEAF_B, 9, 0.50, false)
	_kit.tube(foot + Vector3.UP * tall * 0.72, foot + Vector3.UP * tall, 0.50, LEAF_B, 9, 0.0, false)


func _bunting(a: Vector3, b: Vector3, pick: int) -> void:
	const TINTS := [Color("F2C54B"), Color("F3EBD8"), Color("4FA08C"), Color("D9603F")]
	var n := int(a.distance_to(b) / 0.9)
	var last := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var at := a.lerp(b, t) - Vector3.UP * sin(t * PI) * 1.5
		_kit.batch = "fine"
		_kit.tube(last, at, 0.016, BRONZE_DARK, 3, -1.0, false)
		if i < n:
			var mid := (last + at) * 0.5
			var tip := mid - Vector3.UP * 0.52
			var tint: Color = TINTS[(i + pick) % 4]
			var way := Vector3.UP.cross(at - last).normalized()
			_kit._tri(last, at, tip, way, tint)
			_kit._tri(at, last, tip, -way, tint)
		last = at
	_kit.batch = "main"


## Meadow, round hills and a blue ridge beyond the bowl.
func _land() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	_kit.quad(Vector3(-400, -3, -400), Vector3(400, -3, -400), Vector3(400, -3, 400), Vector3(-400, -3, 400), Vector3.UP, TURF.lightened(0.05))
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	for i in 22:
		var a := TAU * i / 22.0 + dice.randf() * 0.2
		var far := dice.randf_range(70, 120)
		_hill(_at(a, far, -4), dice.randf_range(24, 40), dice.randf_range(11, 22), [TURF_DIM, TURF, Color("6FA765")][i % 3])
	for i in 18:
		var a := TAU * i / 18.0 + dice.randf() * 0.25
		_hill(_at(a, 230, -6), dice.randf_range(55, 85), dice.randf_range(42, 78), Color("7FB4B4") if i % 2 else Color("93C2C0"))
	_kit.ground_shade = true


func _hill(foot: Vector3, wide: float, tall: float, tint: Color) -> void:
	const RINGS := [[1.0, 0.0], [0.86, 0.34], [0.62, 0.68], [0.32, 0.92], [0.0, 1.0]]
	for k in 4:
		_kit.tube(foot + Vector3.UP * tall * RINGS[k][1], foot + Vector3.UP * tall * RINGS[k + 1][1], wide * RINGS[k][0], tint.lightened(0.03 * k), 14, maxf(0.01, wide * RINGS[k + 1][0]), false)
