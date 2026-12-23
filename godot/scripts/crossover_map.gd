extends "res://scripts/team_site.gd"
## Crossover: a motorway interchange stacked three high. A sunken road runs west to east,
## a bridge carries the main road over it, and a curved flyover crosses above both.
## The site is a slanted six-sided plot, the same for both teams after a half turn.

const CONCRETE := Color("CFC8B8")
const CONCRETE_SHADE := Color("A8A39C")
const ASPHALT := Color("59616F")
const ASPHALT_LOW := Color("4C5665")
const GRASS := Color("7CA35E")
const GRASS_DEEP := Color("658F56")
const FIELD := Color("6F9760")
const VERGE := Color("C9B98C")
const PAINT := Color("EDE6D4")
const SIGN_GREEN := Color("1E6B55")
const SAFETY := Color("F2C230")
const CORAL := Color("E8604C")
const TEAL := Color("3E8E8C")
const INK := Color("26303F")
const MINT := Color("A9CDB6")
const GLASS := Color("4F7C92")

const LOW := -3.4
const CUT := 3.5
const BAY := 6.5
const HALF := 19.5
const TOP := 4.2
const SUN := Vector3(-0.72, 0.62, -0.42)

## The flyover's line on the ground from the blue side to the middle. The rest is its twin.
const FLYOVER := [
	Vector2(-17, 15.2), Vector2(-17, 12.0), Vector2(-16.9, 8.4), Vector2(-15.3, 5.3),
	Vector2(-11.6, 3.5), Vector2(-6, 1.7), Vector2(0, 0),
]
const RAMP_RUN := 10.0


func _init() -> void:
	map_id = "crossover"
	var blue := [Vector3(-10.6, 0, 15.9), Vector3(-6.4, 0, 16.0), Vector3(-2.4, 0, 16.0), Vector3(7.4, 0, 16.6)]
	spawns = [blue, blue.map(twin)]
	# The side bays sit a little off the middle so both teams need the same time to reach them.
	zones = [Vector3(-15.6, LOW, 1.3), Vector3.ZERO, Vector3(15.6, LOW, -1.3)]
	hills = [Vector3.ZERO, Vector3(-15.6, LOW, 1.3), Vector3(0, TOP, 0), Vector3(15.6, LOW, -1.3)]
	sites = [Vector3(-11.9, 0, -9.3), Vector3(12.5, 0, -8.7)]
	flags = [Vector3(1.6, 0, 12.8), Vector3(-1.6, 0, -12.8)]
	var half := {
		"start": Vector3(-12.4, 0, 15.9), "gap": Vector3(1.6, 0, 13.6), "corner": Vector3(10.0, 0, 13.6),
		"lane": Vector3(-12.3, 0, 9.0), "road": Vector3(0.4, 0, 8.3), "layby": Vector3(11.4, 0, 8.3),
		"ramp": Vector3(-6.9, 0, 5.1), "steps": Vector3(7.45, 0, 5.05), "bridge": Vector3(0, 0, 4.6),
		"low": Vector3(-18.5, LOW, 5.0), "low_end": Vector3(-18.5, LOW, 1.2), "under": Vector3(0, LOW, 2.0), "hollow": Vector3(15.6, LOW, 5.0),
		"ramp_side": Vector3(-6.4, 0, 7.8), "steps_side": Vector3(7.2, 0, 8.3),
		"ramp_mid": Vector3(-12.5, LOW * 0.5, 5.07), "steps_mid": Vector3(10.5, LOW * 0.5, 5.07), "fly_mid": Vector3(-17, TOP * 0.5, 10.2),
		"fly_foot": Vector3(-16.9, 0, 16.3), "fly_low": Vector3(-17, TOP * 0.15, 13.7), "steps_low": Vector3(12.5, LOW + 0.6, 5.07), "fly_top": Vector3(-15.4, TOP, 5.5), "fly_bend": Vector3(-7.4, TOP, 2.1),
	}
	for key: String in half:
		places["s_" + key] = half[key]
		places["n_" + key] = twin(half[key])
	# No place on the bridge's middle: bots below a hill on the flyover would settle there.
	places["west"] = Vector3(-15.6, LOW, 0)
	places["east"] = Vector3(15.6, LOW, 0)
	places["fly_middle"] = Vector3(0, TOP, 0)
	for side: String in ["s_", "n_"]:
		for pair: Array in [
			["start", "gap"], ["start", "lane"], ["start", "fly_foot"], ["gap", "corner"], ["gap", "road"],
			["corner", "layby"], ["lane", "ramp_side"], ["ramp_side", "ramp"], ["ramp_side", "road"], ["road", "bridge"],
			["ramp", "bridge"], ["steps", "bridge"], ["steps", "steps_side"], ["steps_side", "layby"],
			["ramp", "ramp_mid"], ["ramp_mid", "low"], ["low", "low_end"], ["steps", "steps_mid"], ["steps_mid", "steps_low"], ["steps_low", "hollow"],
			["fly_foot", "fly_low"], ["fly_low", "fly_mid"], ["fly_mid", "fly_top"], ["fly_top", "fly_bend"],
		]:
			links.append([side + pair[0], side + pair[1]])
		links.append([side + "fly_bend", "fly_middle"])
	links.append_array([
		["s_bridge", "n_bridge"], ["s_low_end", "west"], ["n_hollow", "west"], ["n_low_end", "east"], ["s_hollow", "east"],
		["west", "s_under"], ["n_under", "east"], ["s_under", "n_under"],
	])
	var up := [Vector3(0, TOP, 0), Vector3(16.9, 0, -16.3)]
	var down := [Vector3(15.6, LOW, -1.3), Vector3(6.4, 0, -5.2)]
	lanes = [up, down, up.map(twin), down.map(twin)]
	holds = [Vector3(0.4, 0, 9.4), Vector3(-0.4, 0, -9.4)]


func _light() -> void:
	_sky("res://shaders/morning_sky.gdshader", {"sun_way": SUN})
	_air(Color("CFE3E6"), Color("BFD3EA"), 0.56, Color("DDE3D4"), 0.0028)
	_sun(SUN, Color("FFEBC8"), 0.60, 64.0).shadow_normal_bias = 2.5


func _build() -> void:
	for turn: float in [0.0, PI]:
		_kit.frame = Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
		_half(turn == 0.0)
	_kit.frame = Transform3D.IDENTITY
	_bridge()
	_flyover()
	_surroundings()


# --- One team's half. South is +z; the frame turns it for the other team. ---------------

func _half(blue: bool) -> void:
	_ground()
	_sunken_road()
	_ramp()
	_steps()
	_edges(blue)
	_cover(blue)
	_gantry()


func _ground() -> void:
	_block(Vector3(-HALF - 1, LOW - 1, BAY), Vector3(-7.5, 0, 21))
	_block(Vector3(-7.5, LOW - 1, CUT), Vector3(8, 0, 21))
	_block(Vector3(8, LOW - 1, BAY), Vector3(HALF + 1, 0, 21))
	_kit.batch = "floor"
	_kit.ground_shade = false
	# Grass infields either side, road through the middle.
	_kit.plate(PackedVector2Array([Vector2(-HALF, BAY), Vector2(-7.5, BAY), Vector2(-7.5, 19.4), Vector2(-HALF, 19.4)]), LOW, 0.0, GRASS, false)
	_kit.plate(PackedVector2Array([Vector2(8, BAY), Vector2(HALF, BAY), Vector2(HALF, 7.4), Vector2(8.8, 19.4), Vector2(8, 19.4)]), LOW, 0.0, GRASS, false)
	_flat(-7.5, CUT, -5.5, 19.4, 0.0, GRASS)
	_flat(5.5, CUT, 8, 19.4, 0.0, GRASS)
	_flat(-5.5, CUT, 5.5, 19.4, 0.0, ASPHALT)
	# Mown stripes, cut to the shape of the plot.
	for i in 6:
		var x := -18.4 + i * 2.2
		_flat(x, BAY + 0.1, x + 1.1, 19.4, 0.008, GRASS_DEEP)
	for i in 4:
		var x := 9.0 + i * 2.5
		var end := minf(19.4, 19.4 - (x + 1.25 - 8.8) * 1.12)
		_flat(x, BAY + 0.1, x + 1.25, end, 0.008, GRASS_DEEP)
	# Worn gravel where people cut across, and the works area under the cabin.
	_kit.blob(Vector3(-12.2, 0.014, 9.2), Vector2(1.7, 3.2), 5, VERGE)
	_kit.blob(Vector3(-11.4, 0.016, 15.6), Vector2(2.6, 1.5), 8, VERGE)
	_kit.blob(Vector3(8.9, 0.015, 8.2), Vector2(3.4, 1.5), 12, VERGE)
	_kit.blob(Vector3(9.8, 0.017, 13.4), Vector2(2.0, 2.2), 15, VERGE)
	# Road edges, kerbs and lane dashes.
	for x: float in [-5.2, 5.2]:
		_flat(x - 0.07, CUT + 0.3, x + 0.07, 19.2, 0.012, PAINT)
	for i in 5:
		for x: float in [-1.75, 1.75]:
			_flat(x - 0.07, 5.0 + i * 3.0, x + 0.07, 6.5 + i * 3.0, 0.012, PAINT)
	for x: float in [-5.5, 5.5]:
		for i in 8:
			_kit.box(Vector3(x, 0.03, 4.6 + i * 1.9), Vector3(0.22, 0.1, 1.84), CONCRETE_SHADE, Basis.IDENTITY, 0.0)
	# Patched tar and tyre marks give the lanes some scale.
	_kit.quad(Vector3(-4.4, 0.010, 7.0), Vector3(-2.6, 0.010, 7.0), Vector3(-2.6, 0.010, 9.6), Vector3(-4.4, 0.010, 9.6), Vector3.UP, ASPHALT.darkened(0.12))
	_kit.quad(Vector3(2.4, 0.010, 14.2), Vector3(4.7, 0.010, 14.2), Vector3(4.7, 0.010, 15.8), Vector3(2.4, 0.010, 15.8), Vector3.UP, ASPHALT.lightened(0.06))
	for x: float in [2.1, 3.7]:
		_kit.quad(Vector3(x, 0.013, 7.2), Vector3(x + 0.24, 0.013, 7.2), Vector3(x + 0.5, 0.013, 12.6), Vector3(x + 0.26, 0.013, 12.6), Vector3.UP, ASPHALT.darkened(0.22))
	_kit.ground_shade = true


func _sunken_road() -> void:
	_kit.shade_floor = LOW
	# The floor of this half, with the side bays.
	_block(Vector3(-HALF - 1, LOW - 1, 0), Vector3(HALF + 1, LOW, CUT))
	_block(Vector3(-HALF - 1, LOW - 1, CUT), Vector3(-17.5, LOW, BAY))
	_block(Vector3(13, LOW - 1, CUT), Vector3(HALF + 1, LOW, BAY))
	_kit.batch = "floor"
	_kit.ground_shade = false
	_flat(-HALF - 5, 0, HALF + 5, CUT, LOW, ASPHALT_LOW)
	_flat(-HALF, CUT, -17.5, BAY, LOW, ASPHALT_LOW)
	_flat(13, CUT, HALF, BAY, LOW, CONCRETE_SHADE.darkened(0.12))
	_flat(-HALF, 3.0, HALF, 3.14, LOW + 0.012, PAINT)
	for i in 7:
		_flat(-18.2 + i * 5.6, 0.07, -15.6 + i * 5.6, -0.07, LOW + 0.012, PAINT)
	for i in 5:
		_kit.quad(Vector3(13.4 + i * 1.25, LOW + 0.012, 3.7), Vector3(13.7 + i * 1.25, LOW + 0.012, 3.7), Vector3(14.9 + i * 1.25, LOW + 0.012, 6.3), Vector3(14.6 + i * 1.25, LOW + 0.012, 6.3), Vector3.UP, SAFETY)
	_kit.ground_shade = true
	# Retaining walls: tall ribbed panels with a coloured band, the way cuttings are faced.
	_kit.batch = "walls"
	_facing(Vector3(-7.5, LOW, CUT), Vector3(8, LOW, CUT), Vector3.FORWARD)
	_facing(Vector3(-HALF, LOW, BAY), Vector3(-17.5, LOW, BAY), Vector3.FORWARD)
	_facing(Vector3(13, LOW, BAY), Vector3(HALF, LOW, BAY), Vector3.FORWARD)
	# Dividing walls between the sunken road and the two ways down.
	for span: Array in [[-17.5, -7.5], [8.0, 13.0]]:
		_mass(Vector3(span[0], LOW, CUT - 0.14), Vector3(span[1], 0.95, CUT + 0.14), CONCRETE)
		_brick(Vector3(span[0] - 0.03, 0.0, CUT - 0.18), Vector3(span[1] + 0.03, 0.16, CUT + 0.18), TEAL, 0.0)
		_brick(Vector3(span[0] - 0.03, 0.88, CUT - 0.19), Vector3(span[1] + 0.03, 1.0, CUT + 0.19), CONCRETE_SHADE, 0.02)
	_kit.shade_floor = 0.0
	# Closed road mouth at the west end, lit from inside.
	_kit.shade_floor = LOW
	for z: float in [CUT + 0.0]:
		_kit.quad(Vector3(-HALF, LOW, z), Vector3(-HALF - 5, LOW, z), Vector3(-HALF - 5, -0.2, z), Vector3(-HALF, -0.2, z), Vector3.FORWARD, INK.lightened(0.08))
	_kit.shade_floor = 0.0


## Ribbed concrete panels from the low road up to the ground above.
func _facing(a: Vector3, b: Vector3, out: Vector3) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var parts := maxi(1, roundi(along.length() / 1.55))
	var tall := -LOW
	_kit.quad(a, b, b + Vector3.UP * tall, a + Vector3.UP * tall, out, CONCRETE_SHADE.darkened(0.35))
	for i in parts:
		var at := a.lerp(b, (i + 0.5) / parts) + out * 0.03
		var wide := along.length() / parts - 0.07
		_kit.box(at + Vector3.UP * 0.62, Vector3(wide, 1.16, 0.12), CONCRETE_SHADE, turn, 0.03)
		_kit.box(at + Vector3.UP * 1.45, Vector3(wide, 0.36, 0.14), TEAL if i % 4 else MINT, turn, 0.02)
		_kit.box(at + Vector3.UP * 2.48, Vector3(wide, 1.66, 0.12), CONCRETE.darkened(0.03 * (i % 3)), turn, 0.03)


## The long way down: a slip road beside the cutting.
func _ramp() -> void:
	var low := Vector3(-17.5, LOW, 5.07)
	var high := Vector3(-7.5, 0, 5.07)
	_wedge(low, high, Vector3(0, 0, 1.43), 0.5)
	_kit.batch = "floor"
	_kit.ground_shade = false
	var out := Vector3(0, 0, 1.43)
	_kit.quad(low - out, high - out, high + out, low + out, Vector3.UP, ASPHALT)
	var turn := Basis(Vector3.BACK, atan2(-LOW, 10.0))
	for i in 5:
		_kit.box(low.lerp(high, 0.12 + i * 0.19) + turn.y * 0.008, Vector3(1.0, 0.01, 0.12), PAINT, turn, 0.0)
	for z: float in [-1.2, 1.2]:
		_kit.box((low + high) * 0.5 + Vector3(0, 0, z) + turn.y * 0.008, Vector3(low.distance_to(high), 0.01, 0.1), SAFETY, turn, 0.0)
	_kit.ground_shade = true
	_kit.batch = "walls"
	_kit.shade_floor = LOW
	_kit._tri(Vector3(-17.5, LOW, BAY), Vector3(-17.5, 0, BAY), Vector3(-7.5, 0, BAY), Vector3.FORWARD, CONCRETE_SHADE)
	for i in 6:
		var x := -16.9 + i * 1.6
		var foot := LOW + (x + 17.5) * -LOW / 10.0
		_brick(Vector3(x, foot, BAY - 0.05), Vector3(x + 0.12, -0.1, BAY + 0.02), CONCRETE_SHADE.darkened(0.3), 0.0)
	_brick(Vector3(-HALF, -0.3, BAY - 0.09), Vector3(-7.5, 0.02, BAY + 0.1), TEAL, 0.0)
	_kit.shade_floor = 0.0
	_guard(Vector3(-HALF, 0, BAY + 0.12), Vector3(-7.4, 0, BAY + 0.12))


## The short way down: a broad stair into the service bay.
func _steps() -> void:
	var high := Vector3(8, 0, 5.07)
	var low := Vector3(13, LOW, 5.07)
	_wedge(low, high, Vector3(0, 0, 1.43), 0.5)
	_kit.batch = "walls"
	_kit.shade_floor = LOW
	var count := 17
	for i in count:
		var x := 8.0 + (i + 0.5) * 5.0 / count
		var y := -(i + 0.38) * -LOW / count
		_kit.box(Vector3(x, (y + LOW) * 0.5, 5.07), Vector3(5.0 / count + 0.02, y - LOW, 2.86), CONCRETE.darkened(0.10 * (i % 2)), Basis.IDENTITY, 0.0)
		_kit.box(Vector3(x + 0.13, y - 0.01, 5.07), Vector3(0.07, 0.05, 2.86), SAFETY, Basis.IDENTITY, 0.0)
	_brick(Vector3(8, -0.3, BAY - 0.09), Vector3(HALF, 0.02, BAY + 0.1), TEAL, 0.0)
	_kit.quad(Vector3(8, LOW, BAY), Vector3(13, LOW, BAY), Vector3(13, 0, BAY), Vector3(8, 0, BAY), Vector3.FORWARD, CONCRETE_SHADE)
	_kit.shade_floor = 0.0
	_guard(Vector3(7.9, 0, BAY + 0.12), Vector3(HALF, 0, BAY + 0.12))


## A steel motorway guard rail: chunky posts and a double rail.
func _guard(a: Vector3, b: Vector3) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	_solid((a + b) * 0.5 + Vector3.UP * 0.5, Vector3(along.length(), 1.0, 0.16), turn)
	_kit.batch = "steel"
	for y: float in [0.46, 0.86]:
		_kit.box((a + b) * 0.5 + Vector3.UP * y, Vector3(along.length(), 0.24, 0.10), CONCRETE.lightened(0.15), turn, 0.03)
	var posts := maxi(1, roundi(along.length() / 1.7))
	for i in posts + 1:
		_kit.box(a.lerp(b, float(i) / posts) + Vector3.UP * 0.48, Vector3(0.15, 0.96, 0.17), INK.lightened(0.18), turn, 0.02)


# --- Edges of the plot ----------------------------------------------------------------

func _edges(blue: bool) -> void:
	var flag := BLUE.darkened(0.12) if blue else ORANGE.darkened(0.08)
	_screen(Vector3(-HALF, 0, 19), Vector3(9, 0, 19), 5.0, flag)
	_screen(Vector3(9, 0, 19), Vector3(HALF, 0, 7.2), 5.0, flag)
	_screen(Vector3(HALF, 0, 7.2), Vector3(HALF, 0, BAY), 5.0, flag)
	_screen(Vector3(-HALF, 0, BAY), Vector3(-HALF, 0, 19), 7.0, flag)
	# Both ends of the sunken road, with the screens carried across on a deep beam.
	for x: float in [-HALF, HALF]:
		_block(Vector3(x - 0.3, LOW, -0.02), Vector3(x + 0.3, 13, BAY + 0.2))
	_kit.shade_floor = LOW
	_kit.batch = "walls"
	for x: float in [-HALF, HALF]:
		var way := signf(x)
		_brick(Vector3(x - 0.35 * way, LOW, CUT), Vector3(x + 0.4 * way, 0, BAY + 0.1), CONCRETE_SHADE)
		_brick(Vector3(x - 0.42 * way, -0.55, 0), Vector3(x + 0.4 * way, 0.45, BAY + 0.1), CONCRETE)
		_brick(Vector3(x - 0.45 * way, -0.40, 0), Vector3(x - 0.40 * way, -0.24, BAY + 0.1), TEAL, 0.0)
		# A mesh gate of heavy bars shuts the road mouth.
		_kit.batch = "steel"
		for i in 6:
			_kit.box(Vector3(x, LOW + 1.42, 0.3 + i * 0.6), Vector3(0.12, 2.84, 0.12), INK.lightened(0.2), Basis.IDENTITY, 0.0)
		for i in 6:
			_kit.box(Vector3(x - 0.09 * way, LOW + 0.78, 0.3 + i * 0.6), Vector3(0.06, 0.5, 0.58), SAFETY if i % 2 else INK, Basis.IDENTITY, 0.0)
		_kit.batch = "walls"
	_kit.shade_floor = 0.0
	for x: float in [-HALF, HALF]:
		_screen_look(Vector3(x, 0.45, 0), Vector3(x, 0.45, BAY + 0.1), 6.55 if x < 0.0 else 4.55, flag)
	# The road is shut at the back of the plot.
	_kit.batch = "steel"
	for i in 11:
		_kit.box(Vector3(-5.0 + i, 1.25, 18.62), Vector3(0.98, 0.42, 0.10), CORAL if i % 2 else PAINT, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(-5.0 + i, 0.62, 18.62), Vector3(0.98, 0.42, 0.10), PAINT if i % 2 else CORAL, Basis.IDENTITY, 0.0)


## A solid sound screen, taller for play than it looks, so nobody hops out of the plot.
func _screen(a: Vector3, b: Vector3, tall: float, flag: Color) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	_solid((a + b) * 0.5 + Vector3.UP * 6.5, Vector3(along.length() + 0.4, 13, 0.5), turn)
	_screen_look(a, b, tall, flag)


## Coloured sound panels between posts, in a rolling pattern of heights.
func _screen_look(a: Vector3, b: Vector3, tall: float, flag: Color) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var parts := maxi(1, roundi(along.length() / 2.4))
	var wide := along.length() / parts
	_kit.batch = "walls"
	for i in parts:
		var at := a.lerp(b, (i + 0.5) / parts)
		var wave := 0.5 + 0.5 * sin((at.x - at.z) * 0.33)
		_kit.box(at + Vector3.UP * 0.55, Vector3(wide, 1.1, 0.5), CONCRETE, turn, 0.04)
		var rows := maxi(3, roundi((tall - 1.1) / 0.8))
		for row in rows:
			var y := 1.1 + (row + 0.5) * (tall - 1.1) / rows
			var tint := MINT if float(row) / rows < wave else CONCRETE.lightened(0.2)
			if row == roundi(wave * (rows - 1)):
				tint = TEAL
			if row == rows - 1:
				tint = flag
			_kit.box(at + Vector3.UP * y, Vector3(wide - 0.2, (tall - 1.1) / rows - 0.05, 0.22), tint, turn, 0.03)
	for i in parts + 1:
		_kit.box(a.lerp(b, float(i) / parts) + Vector3.UP * tall * 0.5, Vector3(0.24, tall + 0.1, 0.44), INK.lightened(0.24), turn, 0.03)


# --- Bridge and flyover -----------------------------------------------------------------

func _bridge() -> void:
	_block(Vector3(-5.5, -0.42, -CUT), Vector3(5.5, 0, CUT))
	_kit.batch = "floor"
	_kit.ground_shade = false
	_flat(-5.5, -CUT, 5.5, CUT, 0.0, ASPHALT)
	for x: float in [-5.2, 5.2]:
		_flat(x - 0.07, -CUT, x + 0.07, CUT, 0.012, PAINT)
	for z: float in [-CUT, CUT]:
		_kit.box(Vector3(0, 0.012, z), Vector3(10.6, 0.03, 0.34), INK, Basis.IDENTITY, 0.0)
	_kit.batch = "walls"
	_kit.quad(Vector3(-5.5, -0.42, -CUT), Vector3(5.5, -0.42, -CUT), Vector3(5.5, -0.42, CUT), Vector3(-5.5, -0.42, CUT), Vector3.DOWN, CONCRETE_SHADE.darkened(0.25))
	for x: float in [-4.4, -2.2, 0.0, 2.2, 4.4]:
		_brick(Vector3(x - 0.3, -0.72, -CUT), Vector3(x + 0.3, -0.42, CUT), CONCRETE_SHADE.darkened(0.12))
	for way: float in [-1.0, 1.0]:
		_mass(Vector3(way * 5.5, -0.62, -CUT - 0.1), Vector3(way * 5.84, 1.0, CUT + 0.1), CONCRETE)
		_brick(Vector3(way * 5.46, 1.0, -CUT - 0.14), Vector3(way * 5.88, 1.12, CUT + 0.14), CORAL, 0.02)
		_brick(Vector3(way * 5.83, -0.2, -CUT), Vector3(way * 5.90, 0.1, CUT), TEAL, 0.0)
		# Edge of the ground beyond the bridge, as far as the ways down.
		for z: float in [-CUT, CUT]:
			var end := 7.6 if way * z < 0.0 else 8.1
			_mass(Vector3(way * 5.84, 0, z - 0.14), Vector3(way * end, 1.0, z + 0.14), CONCRETE)
			_brick(Vector3(way * 5.84, 1.0, z - 0.18), Vector3(way * end, 1.12, z + 0.18), CORAL, 0.02)
	_kit.shade_floor = LOW
	for x: float in [-3.5, 3.5]:
		_pillar(Vector3(x, LOW, 0), 0.5, -LOW - 0.6)
		_kit.tube(Vector3(x, LOW, 0), Vector3(x, -0.7, 0), 0.5, CONCRETE, 14, -1.0, false)
		_kit.tube(Vector3(x, LOW, 0), Vector3(x, LOW + 0.9, 0), 0.54, SAFETY, 14)
		_kit.tube(Vector3(x, LOW + 0.3, 0), Vector3(x, LOW + 0.6, 0), 0.55, INK, 14, -1.0, false)
	_brick(Vector3(-4.6, -0.98, -0.5), Vector3(4.6, -0.7, 0.5), CONCRETE_SHADE)
	_kit.shade_floor = 0.0


func flyover_line(step: float) -> PackedVector3Array:
	var spots := PackedVector2Array()
	for p: Vector2 in FLYOVER:
		spots.append(p)
	for i in range(FLYOVER.size() - 2, -1, -1):
		spots.append(-FLYOVER[i])
	# A smooth curve through the marks, then walked at an even pace.
	var fine := PackedVector2Array()
	for i in spots.size() - 1:
		for k in 16:
			fine.append(spots[i].cubic_interpolate(spots[i + 1], spots[maxi(i - 1, 0)], spots[mini(i + 2, spots.size() - 1)], k / 16.0))
	fine.append(spots[-1])
	var total := 0.0
	for i in fine.size() - 1:
		total += fine[i].distance_to(fine[i + 1])
	var count := roundi(total / step)
	var out := PackedVector3Array()
	var gone := 0.0
	var at := 0
	for i in count + 1:
		var want := total * i / count
		while at < fine.size() - 2 and gone + fine[at].distance_to(fine[at + 1]) < want:
			gone += fine[at].distance_to(fine[at + 1])
			at += 1
		var p := fine[at].lerp(fine[at + 1], clampf((want - gone) / fine[at].distance_to(fine[at + 1]), 0.0, 1.0))
		out.append(Vector3(p.x, TOP * clampf(minf(want, total - want) / RAMP_RUN, 0.0, 1.0), p.y))
	return out


func _flyover() -> void:
	var line := flyover_line(1.55)
	for i in line.size() - 1:
		_deck_solid(line, i)
	var smooth := flyover_line(0.8)
	_kit.batch = "deck"
	_kit.ground_shade = false
	_deck_look(smooth)
	# The ramps stand on solid earth banks until there is room to walk beneath.
	for end in 2:
		for i in smooth.size() - 1:
			var k := i if end == 0 else smooth.size() - 2 - i
			var a := smooth[k]
			var b := smooth[k + 1]
			if maxf(a.y, b.y) > 3.35 or absf(a.z) < BAY + 0.1:
				break
			var side := Vector3(-(b - a).z, 0, (b - a).x).normalized()
			for way: float in [-1.0, 1.0]:
				var off := side * way * 2.3
				_kit.quad(a + off, b + off, Vector3(b.x, 0, b.z) + off, Vector3(a.x, 0, a.z) + off, side * way, CONCRETE_SHADE.darkened(0.05 * (k % 2)))
	# Expansion joints, dashes and arrows on the surface.
	_kit.batch = "floor"
	for i in range(3, smooth.size() - 3, 2):
		var ahead := (smooth[i + 1] - smooth[i - 1]).normalized()
		var turn := Basis.looking_at(ahead, Vector3.UP)
		if i % 4 == 1:
			_kit.box(smooth[i] + turn.y * 0.012, Vector3(0.12, 0.01, 1.1), PAINT, turn, 0.0)
		if i % 10 == 3:
			_kit.box(smooth[i] + turn.y * 0.014, Vector3(4.3, 0.012, 0.16), INK, turn, 0.0)
	_kit.ground_shade = true
	# Three tall piers carry the high part.
	for way: float in [-1.0, 1.0]:
		var foot := Vector3(-7.6, LOW, 2.15) * Vector3(way, 1, way)
		var yaw := Basis(Vector3.UP, 0.30)
		_kit.batch = "walls"
		_kit.shade_floor = LOW
		_solid(foot + Vector3.UP * (TOP - LOW - 0.8) * 0.5, Vector3(0.8, TOP - LOW - 0.8, 1.1), yaw)
		_kit.box(foot + Vector3.UP * (TOP - LOW - 1.2) * 0.5, Vector3(0.8, TOP - LOW - 1.2, 1.1), CONCRETE, yaw, 0.14)
		_kit.box(foot + Vector3.UP * 0.5, Vector3(0.88, 1.0, 1.18), SAFETY, yaw, 0.10)
		_kit.box(foot + Vector3.UP * 0.5, Vector3(0.90, 0.3, 1.20), INK, yaw, 0.10)
		_kit.box(foot + Vector3.UP * (TOP - LOW - 1.0), Vector3(1.1, 0.55, 3.2), CONCRETE, yaw, 0.12)
		var end := Vector3(-16.6, LOW, 5.9) * Vector3(way, 1, way)
		_solid(end + Vector3.UP * (TOP - LOW - 0.8) * 0.5, Vector3(0.7, TOP - LOW - 0.8, 0.7))
		_kit.box(end + Vector3.UP * (TOP - LOW - 1.0) * 0.5, Vector3(0.7, TOP - LOW - 0.8, 0.7), CONCRETE, Basis.IDENTITY, 0.10)
		_kit.shade_floor = 0.0


func _deck_look(path: PackedVector3Array, far := false) -> void:
	var rim := CONCRETE.lightened(0.12)
	var under := CONCRETE_SHADE.darkened(0.18)
	_sweep(path, PackedVector2Array([
		Vector2(-2.45, -0.28), Vector2(-2.45, 0.0), Vector2(-2.45, 0.92), Vector2(-2.45, 1.04), Vector2(-2.18, 1.04), Vector2(-2.18, 0),
		Vector2(2.18, 0), Vector2(2.18, 1.04), Vector2(2.45, 1.04), Vector2(2.45, 0.92), Vector2(2.45, 0.0), Vector2(2.45, -0.28),
		Vector2(1.5, -0.8), Vector2(-1.5, -0.8), Vector2(-2.45, -0.28),
	]), [CORAL, rim, CORAL, CORAL, rim, ASPHALT.lightened(0.05), rim, CORAL, CORAL, rim, CORAL, under, under.darkened(0.12), under])
	if far:
		return


func _deck_solid(line: PackedVector3Array, i: int) -> void:
	var rows: Array = []
	for k: int in [i, i + 1]:
		var ahead := line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]
		rows.append([line[k], Vector3(-ahead.z, 0, ahead.x).normalized()])
	var deck := PackedVector3Array()
	var rails := [PackedVector3Array(), PackedVector3Array()]
	var grounded: bool = maxf(rows[0][0].y, rows[1][0].y) <= 3.35 and absf(line[i].z) > BAY + 0.1 and absf(line[i + 1].z) > BAY - 0.2
	for row: Array in rows:
		for way: float in [-1.0, 1.0]:
			var edge: Vector3 = row[0] + row[1] * way * 2.45
			deck.append(edge)
			deck.append(Vector3(edge.x, -0.4, edge.z) if grounded else edge - Vector3.UP * 0.8)
			for across: float in [2.18, 2.45]:
				var at: Vector3 = row[0] + row[1] * way * across
				rails[0 if way < 0.0 else 1].append(at - Vector3.UP * 0.1)
				rails[0 if way < 0.0 else 1].append(at + Vector3.UP * 1.04)
	_hull(deck)
	_hull(rails[0])
	_hull(rails[1])


# --- Cover and landmarks ------------------------------------------------------------------

func _cover(blue: bool) -> void:
	_lorry(Vector3(-5.7, 0, 11.6), 0.0, SIGN_GREEN if blue else CORAL, "NORTHWAY" if blue else "SUNRISE")
	_cabin(Vector3(6.6, 0, 10.6), TEAL if blue else SAFETY.darkened(0.08))
	_car(Vector3(3.4, 0, 6.95), 7.0, CORAL if blue else MINT.darkened(0.15))
	_divider(Vector3(-3.4, 0, 6.9), 0.0, 3.0)
	_divider(Vector3(-3.9, 0, 1.9), 90.0, 2.6)
	_kit.shade_floor = LOW
	_divider(Vector3(-11.2, LOW, -1.6), 90.0, 2.4)
	_divider(Vector3(12.4, LOW, -1.7), 0.0, 2.6)
	_kit.shade_floor = 0.0
	for spot: Array in [[8.9, 7.35], [9.7, 7.2], [10.6, 7.3], [1.5, 9.9], [2.3, 9.4], [-1.2, 6.6]]:
		_cone(Vector3(spot[0], 0, spot[1]))
	# Twin-headed road lights.
	for at: Vector3 in [Vector3(-9.7, 0, 9.6), Vector3(6.4, 0, 15.6)]:
		_kit.batch = "steel"
		_pillar(at, 0.14, 8.0)
		_kit.tube(at, at + Vector3.UP * 0.7, 0.17, SAFETY, 8)
		_kit.tube(at, at + Vector3.UP * 9.4, 0.12, CONCRETE_SHADE, 8, 0.08)
		for way: float in [-1.0, 1.0]:
			_kit.tube(at + Vector3.UP * 9.3, at + Vector3(way * 1.7, 9.75, 0), 0.06, CONCRETE_SHADE, 6)
			_kit.box(at + Vector3(way * 2.0, 9.76, 0), Vector3(0.9, 0.14, 0.34), INK, Basis.IDENTITY, 0.03)


func _divider(at: Vector3, yaw: float, long: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	_solid(at + Vector3.UP * 0.65, Vector3(long, 1.3, 0.5), turn)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.15, Vector3(long, 0.30, 0.66), CONCRETE_SHADE, turn, 0.05)
	_kit.box(at + Vector3.UP * 0.72, Vector3(long - 0.02, 0.90, 0.40), CONCRETE, turn, 0.07)
	_kit.box(at + Vector3.UP * 1.21, Vector3(long, 0.18, 0.46), CORAL, turn, 0.04)
	for i in maxi(2, roundi(long)):
		_kit.box(at + turn * Vector3(-long * 0.5 + (i + 0.5) * long / maxi(2, roundi(long)), 0.76, 0), Vector3(0.34, 0.18, 0.44), SAFETY, turn, 0.0)


func _cone(at: Vector3) -> void:
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.03, Vector3(0.36, 0.06, 0.36), INK, Basis.IDENTITY, 0.0)
	_kit.tube(at + Vector3.UP * 0.05, at + Vector3.UP * 0.30, 0.145, CORAL, 9, 0.105, false)
	_kit.tube(at + Vector3.UP * 0.30, at + Vector3.UP * 0.44, 0.105, PAINT, 9, 0.075, false)
	_kit.tube(at + Vector3.UP * 0.44, at + Vector3.UP * 0.66, 0.075, CORAL, 9, 0.03)


func _wheel(at: Vector3, across: Vector3, radius: float, wide := 0.34) -> void:
	_kit.tube(at - across * wide * 0.5, at + across * wide * 0.5, radius, INK, 14)
	_kit.tube(at - across * (wide * 0.5 + 0.02), at + across * (wide * 0.5 + 0.02), radius * 0.52, CONCRETE_SHADE, 10)


func _lorry(at: Vector3, yaw: float, paint: Color, name_: String) -> void:
	var held := _kit.frame
	_kit.frame = held * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at)
	_kit.batch = "props"
	_block(Vector3(-4.6, 0, -1.3), Vector3(2.2, 3.7, 1.3))
	_block(Vector3(2.2, 0, -1.25), Vector3(4.7, 2.95, 1.25))
	_brick(Vector3(-4.6, 0.95, -1.3), Vector3(2.2, 3.7, 1.3), PAINT, 0.09)
	_brick(Vector3(-4.62, 1.25, -1.32), Vector3(2.22, 1.75, 1.32), paint, 0.05)
	_brick(Vector3(-4.62, 3.36, -1.33), Vector3(2.22, 3.60, 1.33), paint, 0.05)
	# Side skirts close the space under the trailer, so nobody aims through a solid gap.
	_brick(Vector3(-4.5, 0.18, -1.2), Vector3(2.3, 0.95, 1.2), INK.lightened(0.12), 0.06)
	for i in 3:
		for z: float in [-1.08, 1.08]:
			_wheel(Vector3(-3.7 + i * 1.05, 0.46, z), Vector3.BACK, 0.46)
	_kit.box(Vector3(3.55, 1.72, 0), Vector3(2.3, 2.45, 2.46), paint, Basis.IDENTITY, 0.16)
	_brick(Vector3(2.2, 0.35, -1.12), Vector3(4.72, 0.95, 1.12), INK.lightened(0.12), 0.08)
	_brick(Vector3(4.66, 1.75, -1.02), Vector3(4.74, 2.62, 1.02), GLASS, 0.03)
	for z: float in [-1.24, 1.24]:
		_brick(Vector3(3.55, 1.75, z - 0.02), Vector3(4.45, 2.55, z + 0.02), GLASS, 0.0)
		_wheel(Vector3(3.8, 0.5, z * 0.88), Vector3.BACK, 0.5)
	_brick(Vector3(4.68, 1.0, -0.8), Vector3(4.77, 1.5, 0.8), INK, 0.02)
	_kit.batch = "glow"
	for z: float in [-1.0, 1.0]:
		_kit.box(Vector3(4.76, 0.78, z), Vector3(0.05, 0.2, 0.32), Color("FFE9B0"), Basis.IDENTITY, 0.0)
	_words(name_, Vector3(-1.2, 2.55, 1.315), 0.0, 170, paint)
	_words(name_, Vector3(-1.2, 2.55, -1.315), 180.0, 170, paint)
	_kit.frame = held


func _cabin(at: Vector3, paint: Color) -> void:
	var held := _kit.frame
	_kit.frame = held * Transform3D(Basis.IDENTITY, at)
	_kit.batch = "props"
	_mass(Vector3(-2.6, 0, -1.25), Vector3(2.6, 2.9, 1.25), PAINT.darkened(0.04), 0.07)
	_brick(Vector3(-2.66, 0, -1.31), Vector3(2.66, 0.28, 1.31), INK.lightened(0.15))
	_brick(Vector3(-2.72, 2.72, -1.38), Vector3(2.72, 2.98, 1.38), paint)
	for x: float in [-2.62, 2.62]:
		for z: float in [-1.26, 1.26]:
			_kit.box(Vector3(x, 1.5, z), Vector3(0.14, 2.6, 0.14), paint, Basis.IDENTITY, 0.02)
	for z: float in [-1.27, 1.27]:
		for x: float in [-1.45, 0.15]:
			_kit.box(Vector3(x, 1.75, z), Vector3(1.15, 0.82, 0.05), paint, Basis.IDENTITY, 0.0)
			_kit.box(Vector3(x, 1.75, z * 1.01), Vector3(0.97, 0.64, 0.06), GLASS, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(1.72, 1.25, z), Vector3(0.86, 1.95, 0.05), paint, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(1.42, 1.2, z * 1.03), Vector3(0.06, 0.22, 0.05), INK, Basis.IDENTITY, 0.0)
	_kit.frame = held


func _car(at: Vector3, yaw: float, paint: Color) -> void:
	var held := _kit.frame
	_kit.frame = held * Transform3D(Basis(Vector3.UP, deg_to_rad(yaw)), at)
	_kit.batch = "props"
	_block(Vector3(-2.15, 0, -0.95), Vector3(2.15, 1.02, 0.95))
	_block(Vector3(-1.45, 1.0, -0.82), Vector3(0.85, 1.62, 0.82))
	_kit.box(Vector3(0, 0.64, 0), Vector3(4.3, 0.66, 1.9), paint, Basis.IDENTITY, 0.16)
	_brick(Vector3(-2.05, 0.2, -0.86), Vector3(2.05, 0.42, 0.86), INK, 0.04)
	# Glass house, narrower at the roof.
	var low := [Vector3(-1.75, 0.95, 0.86), Vector3(1.2, 0.95, 0.86), Vector3(1.2, 0.95, -0.86), Vector3(-1.75, 0.95, -0.86)]
	var high := [Vector3(-1.35, 1.6, 0.70), Vector3(0.55, 1.6, 0.70), Vector3(0.55, 1.6, -0.70), Vector3(-1.35, 1.6, -0.70)]
	var ways := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT]
	for i in 4:
		_kit.quad(low[i], low[(i + 1) % 4], high[(i + 1) % 4], high[i], ways[i], GLASS)
	_brick(Vector3(-1.40, 1.56, -0.74), Vector3(0.60, 1.66, 0.74), paint, 0.03)
	for z: float in [-0.79, 0.79]:
		_kit.box(Vector3(-0.35, 1.28, z), Vector3(0.12, 0.66, 0.07), paint, Basis(Vector3.RIGHT, -signf(z) * 0.24), 0.0)
	for x: float in [-1.35, 1.35]:
		for z: float in [-0.86, 0.86]:
			_wheel(Vector3(x, 0.36, z), Vector3.BACK, 0.36, 0.26)
	for z: float in [-0.66, 0.66]:
		_kit.box(Vector3(2.15, 0.70, z), Vector3(0.06, 0.18, 0.36), PAINT, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(-2.15, 0.70, z), Vector3(0.06, 0.16, 0.36), CORAL.darkened(0.35), Basis.IDENTITY, 0.0)
	_kit.frame = held


## A sign bridge over the main road.
func _gantry() -> void:
	const Z := 8.9
	_kit.batch = "steel"
	for x: float in [-7.6, 3.75]:
		_pillar(Vector3(x, 0, Z), 0.2, 5.4)
		_kit.tube(Vector3(x, 0, Z), Vector3(x, 6.9, Z), 0.19, CONCRETE_SHADE, 10)
		_kit.tube(Vector3(x, 0, Z), Vector3(x, 0.8, Z), 0.23, SAFETY, 10)
	_kit.lattice(Vector3(-7.9, 6.5, Z), Vector3(4.05, 6.5, Z), 0.75, 0.75, 0.055, CONCRETE_SHADE)
	for side: float in [-1.0, 1.0]:
		for board: Array in [[-3.6, 4.4, "CITY" if side > 0.0 else "COAST"], [1.35, 3.9, "7A" if side > 0.0 else "7B"]]:
			_kit.box(Vector3(board[0], 6.35, Z + side * 0.44), Vector3(board[1], 1.75, 0.10), INK, Basis.IDENTITY, 0.03)
			_kit.box(Vector3(board[0], 6.35, Z + side * 0.51), Vector3(board[1], 1.75, 0.06), PAINT, Basis.IDENTITY, 0.02)
			_kit.box(Vector3(board[0], 6.35, Z + side * 0.53), Vector3(board[1] - 0.18, 1.57, 0.10), SIGN_GREEN, Basis.IDENTITY, 0.03)
			var yaw := 0.0 if side > 0.0 else 180.0
			_words(board[2], Vector3(board[0] - side * 0.55, 6.35 + (0.16 if board[0] < 0.0 and side > 0.0 else 0.0), Z + side * 0.59), yaw, 190, PAINT)
			var tip := Vector3(board[0] + side * board[1] * 0.33, 6.35, Z + side * 0.60)
			_kit.box(tip - Vector3.UP * 0.12, Vector3(0.18, 0.85, 0.03), PAINT, Basis.IDENTITY, 0.0)
			for lean: float in [-0.75, 0.75]:
				_kit.box(tip + Vector3(lean * 0.27, 0.26, 0), Vector3(0.16, 0.62, 0.03), PAINT, Basis(Vector3.BACK, lean), 0.0)
	_words("CROSSOVER", Vector3(-4.15, 5.8, Z + 0.59), 0.0, 44, PAINT)


# --- The rest of the interchange ----------------------------------------------------------

func _surroundings() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	# The fields start at the foot of the screens, so the cutting stays open to the sky.
	var plot := PackedVector2Array([Vector2(-19.7, 19.2), Vector2(9.1, 19.2), Vector2(19.7, 7.3), Vector2(19.7, -19.2), Vector2(-9.1, -19.2), Vector2(-19.7, -7.3)])
	for i in 6:
		var a := plot[i]
		var b := plot[(i + 1) % 6]
		for k in 6:
			var p := a.lerp(b, k / 6.0)
			var q := a.lerp(b, (k + 1) / 6.0)
			_kit.quad(Vector3(p.x, -0.12, p.y), Vector3(q.x, -0.12, q.y), Vector3(q.x, -0.12, q.y).normalized() * 560.0 - Vector3(0, 0.12, 0), Vector3(p.x, -0.12, p.y).normalized() * 560.0 - Vector3(0, 0.12, 0), Vector3.UP, FIELD)
	for i in 34:
		var dice := RandomNumberGenerator.new()
		dice.seed = 40 + i
		var way := dice.randf() * TAU
		var far := dice.randf_range(74, 260)
		_kit.blob(Vector3(cos(way) * far, -0.10 + i * 0.001, sin(way) * far), Vector2(dice.randf_range(14, 40), dice.randf_range(8, 22)), 90 + i, [Color("648C5B"), Color("A9A56A"), Color("7DA266")][i % 3])
	# The roads carry on beyond the screens.
	for way: float in [-1.0, 1.0]:
		var ahead := PackedVector3Array()
		for i in 24:
			ahead.append(Vector3(sin(i * 0.12) * i * 1.3 * way, -0.05, way * (20.0 + i * 9.0)))
		_sweep(ahead, PackedVector2Array([Vector2(-6.5, 0), Vector2(6.5, 0)]), [ASPHALT.lightened(0.1)])
		_sweep(ahead, PackedVector2Array([Vector2(-0.3, 0.04), Vector2(0.3, 0.04)]), [CONCRETE])
	# Great sweeping flyovers around the plot, each at its own height.
	for ring: Array in [[Vector2(0, 0), 48.0, 10.0, -2.9, -0.5], [Vector2(12, 8), 58.0, 15.0, -0.9, 1.7], [Vector2(-6, 4), 52.0, 12.0, 1.2, 3.6], [Vector2(-100, -70), 90.0, 8.5, -0.9, 1.2], [Vector2(120, 60), 95.0, 20.0, 2.2, 4.6]]:
		var path := PackedVector3Array()
		var centre: Vector2 = ring[0]
		for i in 45:
			var t := float(i) / 44.0
			var turn := lerpf(ring[3], ring[4], t)
			path.append(Vector3(centre.x + cos(turn) * ring[1], ring[2] + sin(t * PI) * 2.5, centre.y + sin(turn) * ring[1]))
		_far_road(path)
	# Two long rows of downs, the far one higher and paler.
	for row in 2:
		_downs([285.0, 400.0][row], [13.0, 34.0][row], row * 1.7, [Color("7FA389"), Color("9DBBB4")][row])
	# Rows of poplars, and the pale city on the skyline.
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	for i in 64:
		var way := dice.randf() * TAU
		var far := dice.randf_range(34, 130)
		_poplar(Vector3(cos(way) * far, -0.1, sin(way) * far), dice.randf_range(5.0, 9.5), GRASS_DEEP.darkened(dice.randf_range(0.12, 0.3)))
	for i in 30:
		var way := -2.3 + i * 0.034 + 0.012 * sin(i * 5.1)
		var peak := maxf(0.0, 1.0 - absf(i - 13.0) / 13.0)
		var tall := 14.0 + (18.0 + 38.0 * absf(sin(i * 2.3))) * peak
		var wide := 8.0 + 4.0 * absf(sin(i * 3.1))
		var tint := Color("93AFB6").lerp(Color("AEC5C6"), 0.5 + 0.5 * sin(i * 4.0))
		var turn := Basis(Vector3.UP, -way)
		var at := Vector3(cos(way), 0, sin(way)) * (270.0 - 14.0 * (i % 2))
		_kit.box(at + Vector3.UP * tall * 0.5, Vector3(wide, tall, wide), tint, turn, 0.0)
		if tall > 30.0:
			_kit.box(at + Vector3.UP * (tall + 3.0), Vector3(wide * 0.6, 6.0, wide * 0.6), tint.darkened(0.06), turn, 0.0)
	_kit.ground_shade = true


func _far_road(path: PackedVector3Array) -> void:
	for p in path:
		if Vector2(p.x, p.z).length() < 27.0:
			return
	_sweep(path, PackedVector2Array([
		Vector2(-4.2, -0.6), Vector2(-4.2, 1.0), Vector2(-3.8, 1.0), Vector2(-3.8, 0), Vector2(3.8, 0), Vector2(3.8, 1.0), Vector2(4.2, 1.0),
		Vector2(4.2, -0.6), Vector2(2.4, -1.5), Vector2(-2.4, -1.5), Vector2(-4.2, -0.6),
	]), [CONCRETE, CONCRETE, CONCRETE, ASPHALT.lightened(0.1), CONCRETE, CONCRETE, CONCRETE, CONCRETE_SHADE, CONCRETE_SHADE.darkened(0.15), CONCRETE_SHADE])
	for i in range(2, path.size() - 1, 5):
		var ahead := path[i + 1] - path[i - 1]
		var turn := Basis(Vector3.UP, atan2(-ahead.z, ahead.x))
		_kit.box(Vector3(path[i].x, (path[i].y - 1.5) * 0.5, path[i].z), Vector3(1.3, path[i].y - 1.3, 2.4), CONCRETE_SHADE, turn, 0.2)
		_kit.box(path[i] - Vector3.UP * 1.9, Vector3(1.6, 0.9, 6.0), CONCRETE, turn, 0.2)
	for i in range(4, path.size() - 2, 9):
		var ahead := path[i + 1] - path[i]
		var turn := Basis(Vector3.UP, atan2(-ahead.z, ahead.x))
		var tint: Color = [CORAL, PAINT, SAFETY, TEAL][i % 4]
		_kit.box(path[i] + turn * Vector3(0, 0.8, 1.7 if i % 2 else -1.7), Vector3(4.2, 0.9, 1.8), tint, turn, 0.15)
		_kit.box(path[i] + turn * Vector3(-0.3, 1.5, 1.7 if i % 2 else -1.7), Vector3(2.2, 0.7, 1.6), GLASS, turn, 0.15)


## A rolling ridge all the way round, drawn as one smooth band.
func _downs(far: float, tall: float, shift: float, tint: Color) -> void:
	const STEPS := 120
	for i in STEPS:
		var foot: Array[Vector3] = []
		var brow: Array[Vector3] = []
		for k in 2:
			var way := TAU * (i + k) / STEPS
			var high := tall * (0.62 + 0.26 * sin(way * 5.0 + shift) + 0.16 * sin(way * 11.0 + shift * 2.0))
			var out := Vector3(cos(way), 0, sin(way))
			foot.append(out * far - Vector3.UP)
			brow.append(out * (far + 70.0) + Vector3.UP * high)
		_kit.quad(foot[0], foot[1], brow[1], brow[0], Vector3.UP - foot[0].normalized(), tint)


func _poplar(at: Vector3, tall: float, tint: Color) -> void:
	_kit.tube(at, at + Vector3.UP * tall * 0.2, 0.22, VERGE.darkened(0.4), 5, -1.0, false)
	_kit.tube(at + Vector3.UP * tall * 0.14, at + Vector3.UP * tall * 0.45, tall * 0.07, tint, 7, tall * 0.13)
	_kit.tube(at + Vector3.UP * tall * 0.45, at + Vector3.UP * tall, tall * 0.13, tint.lightened(0.06), 7, 0.05)
