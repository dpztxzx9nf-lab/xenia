extends "res://scripts/arena_depot.gd"
## Drydock: a long drained basin with a trawler standing on tall keel blocks, so the
## fight runs under the hull, along both quays and over the ship's deck.
## North is -z, the sea gate is east. Basin floor y 0, quays y 3, ship's deck y 6.

const Kit := preload("res://scripts/map_kit.gd")

const STONE := Color("768C98")
const STONE_WET := Color("4A6474")
const STONE_PALE := Color("7D919A")
const ALGAE := Color("2F6B62")
const NAVY := Color("1D3148")
const NAVY_LIGHT := Color("2C4A66")
const HULL_RED := Color("B23A34")
const CREAM := Color("E9E2CC")
const CORAL := Color("F0644A")
const TIMBER := Color("A8774A")
const TIMBER_DARK := Color("6E4B34")
const BRONZE := Color("D79A3E")
const STEEL_BLUE := Color("6C8CA0")
const INK_NAVY := Color("101C2C")
const AMBER := Color("FFC873")
const CYAN := Color("5FE6E0")

const HALF_X := 22.0
const QUAY := 3.0
const LEDGE := 7.0
const BACK := 14.5
const DECK_Y := 6.0
const DECK_X0 := -11.0
const DECK_X1 := 6.0
const GATE_TOP := 6.4
## Direction from the yard to the moon; the sky, sea and key light all use it.
const MOON := Vector3(0.80, 0.50, 0.43)

const BASIN_DOORS := [
	{"name": "PLATE QUAY", "cost": 1000, "area": Area.BAY, "at": [Vector3(-19, 0, -8.55), Vector3(19, 0, -8.55)]},
	{"name": "SHIP'S DECK", "cost": 1500, "area": Area.DECK, "at": [Vector3(-16.4, QUAY, 5.6)]},
]
const BASIN_DRUMS := [
	Vector3(-15.6, 0, -5.8), Vector3(13.0, 0, 4.9), Vector3(-6.5, QUAY, 13.6), Vector3(19.0, QUAY, 9.0),
	Vector3(-1.5, QUAY, -13.6), Vector3(-12.4, QUAY, -13.6), Vector3(5.0, DECK_Y, 2.3),
]
## Hull ribs from stern to bow: how far aft each height sits, then height and half width
## at the keel, bilge, waterline, deck edge and bulwark top.
const RIBS := [
	[[15.4, 15.6, 15.7, 15.9, 16.1], [4.7, 5.0, 5.3, 6.0, 7.1], [0.25, 1.5, 2.3, 2.7, 2.8]],
	[[12.4, 12.4, 12.4, 12.4, 12.4], [3.6, 4.0, 4.7, 6.0, 7.1], [0.7, 2.1, 2.9, 3.1, 3.2]],
	[[9.0, 9.0, 9.0, 9.0, 9.0], [2.9, 3.5, 4.7, 6.0, 7.1], [1.9, 2.75, 3.2, 3.3, 3.3]],
	[[-1.0, -1.0, -1.0, -1.0, -1.0], [2.9, 3.5, 4.7, 6.0, 7.1], [2.2, 2.95, 3.25, 3.3, 3.3]],
	[[-11.0, -11.0, -11.0, -11.0, -11.0], [2.9, 3.5, 4.7, 6.0, 7.1], [1.8, 2.5, 3.0, 3.25, 3.3]],
	[[-11.02, -11.02, -11.02, -11.02, -11.02], [2.9, 3.5, 4.7, 6.0, 8.75], [1.8, 2.5, 3.0, 3.25, 3.34]],
	[[-14.4, -14.4, -14.4, -14.5, -14.6], [2.9, 3.5, 4.7, 6.0, 8.9], [0.95, 1.5, 2.1, 2.6, 3.0]],
	[[-17.0, -17.1, -17.2, -17.4, -17.7], [2.95, 3.5, 4.7, 6.0, 9.2], [0.3, 0.55, 0.95, 1.45, 2.1]],
	[[-18.2, -18.6, -19.0, -19.5, -20.5], [3.2, 3.6, 4.7, 6.0, 9.6], [0.03, 0.05, 0.07, 0.10, 0.18]],
]

var map_id := "drydock"

var _kit: Kit
var _hook: Node3D
var _beacon: MeshInstance3D
var _clock := 0.0


func _init() -> void:
	doors = BASIN_DOORS
	drum_spots = BASIN_DRUMS
	supply_at = Vector3(17.2, QUAY, 13.3)
	spawns = [
		[Area.DOCK, Vector3(-14.0, QUAY, 13.8), 180.0], [Area.DOCK, Vector3(5.4, QUAY, 13.8), 180.0],
		[Area.DOCK, Vector3(-21.3, QUAY, 10.6), 90.0], [Area.DOCK, Vector3(3.9, 0, -6.3), 0.0],
		[Area.DOCK, Vector3(16.6, 0, 6.3), 180.0],
		[Area.BAY, Vector3(-17.0, QUAY, -13.8), 0.0], [Area.BAY, Vector3(5.0, QUAY, -13.8), 0.0],
		[Area.BAY, Vector3(21.3, QUAY, -12.2), -90.0],
		[Area.DECK, Vector3(-10.3, DECK_Y, 0), 90.0], [Area.DECK, Vector3(5.3, DECK_Y, 0), -90.0],
	]
	mode_spots = {
		"players": [
			Vector3(-1.6, QUAY, 10.8), Vector3(-4.0, QUAY, 10.8), Vector3(-6.4, QUAY, 10.8), Vector3(0.8, QUAY, 10.8),
			Vector3(-1.6, QUAY, 12.9), Vector3(-4.0, QUAY, 12.9), Vector3(-8.6, QUAY, 12.0), Vector3(1.6, QUAY, 12.9),
		],
		"relay": Vector3(-1.5, QUAY, 9.4), "relay_start": Vector3(-2.85, QUAY, 13.2),
		"exit": Vector3(-1.5, QUAY, 12.9), "exit_start": Vector3(-1.4, QUAY, 10.1),
		"loot": [
			Vector3(-13.6, QUAY, 9.4), Vector3(-6.6, DECK_Y, 1.8), Vector3(13.4, QUAY, 9.4),
			Vector3(7.7, 0, 0.0), Vector3(17.8, 0, -2.6), Vector3(8.7, QUAY, -9.3),
		],
	}


func build(with_navigation: bool) -> void:
	_kit = Kit.new()
	super.build(with_navigation)
	var made := _kit.commit(self, Kit.painted(), ["floor", "far", "glow", "water", "wires"])
	made["glow"].material_override = Kit.glowing(1.25)
	var pool := ShaderMaterial.new()
	pool.shader = load("res://shaders/rain_pool.gdshader")
	pool.set_shader_parameter("rings", 0.0)
	pool.set_shader_parameter("deep", Color("123446"))
	pool.set_shader_parameter("sky", Color("6FC7CC"))
	made["water"].material_override = pool


# --- Light, sky and sound --------------------------------------------------------

func _lights() -> void:
	var env := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("2E6F7C")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("7FA6D0")
	air.ambient_light_energy = 0.74
	air.fog_enabled = true
	air.fog_light_color = Color("3F8791")
	air.fog_density = 0.0065
	air.fog_sky_affect = 0.0
	WorldGrade.apply(air)
	env.environment = air
	add_child(env)
	var key := DirectionalLight3D.new()
	key.light_color = Color("B9F4EC")
	key.light_energy = 0.95
	key.basis = Basis.looking_at(-MOON.normalized(), Vector3.UP)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 60.0
	Kit.smooth_shadows(self, key)
	Kit.hold_effects(self)
	add_child(key)
	var dome := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 900.0
	ball.height = 1800.0
	ball.radial_segments = 48
	ball.rings = 24
	dome.mesh = ball
	var sky := ShaderMaterial.new()
	sky.shader = load("res://shaders/moon_sky.gdshader")
	sky.set_shader_parameter("moon_way", MOON)
	dome.material_override = sky
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	Kit.ambience(self, "res://audio/maps/dock_water.wav", -21.0)
	# Eight lamps at most: every one stands at a visible fitting.
	_lamp(Vector3(-9.0, 2.5, 0.0), AMBER, 1.5, 9.0)
	_lamp(Vector3(5.0, 2.5, 0.0), AMBER, 1.5, 9.0)
	_lamp(Vector3(-20.0, 2.6, -5.6), AMBER, 1.4, 7.5)
	_lamp(Vector3(19.4, 3.2, -4.6), AMBER, 1.6, 9.0)
	_lamp(Vector3(-8.5, 6.6, 12.2), AMBER, 1.5, 12.0)
	_lamp(Vector3(17.2, 5.7, 11.4), Color("FFE0AE"), 1.5, 7.5)
	_lamp(Vector3(-1.0, 6.4, -12.2), AMBER, 1.6, 13.0)
	_lamp(Vector3(3.6, 8.2, 0.0), Color("FFDDA6"), 1.3, 8.5)


func _process(delta: float) -> void:
	_clock += delta
	if _hook:
		_hook.rotation.z = sin(_clock * 0.55) * 0.028
		_hook.rotation.x = sin(_clock * 0.41 + 1.0) * 0.022
	if _beacon:
		_beacon.visible = fmod(_clock, 4.0) < 0.7


func _lamp(at: Vector3, tint: Color, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	add_child(lamp)
	return lamp


# --- Small builders ----------------------------------------------------------------

## A solid block between two corners, without any drawing.
func _block(low: Vector3, high: Vector3) -> void:
	_solid((low + high) * 0.5, high - low, Basis.IDENTITY, self)


func _brick(low: Vector3, high: Vector3, color: Color, bevel := 0.05) -> void:
	_kit.box((low + high) * 0.5, high - low, color, Basis.IDENTITY, bevel)


func _convex(points: PackedVector3Array) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var form := ConvexPolygonShape3D.new()
	form.points = points
	shape.shape = form
	body.add_child(shape)
	add_child(body)


## A full wedge from a low edge to a high edge; side is the half-width direction.
func _wedge(low: Vector3, high: Vector3, side: Vector3) -> void:
	var foot := Vector3(high.x, low.y, high.z)
	_convex(PackedVector3Array([low - side, low + side, high - side, high + side, foot - side, foot + side]))


## Stone facing in courses. It hangs a few centimetres proud of the solid behind it.
func _courses(a: Vector3, b: Vector3, out: Vector3, top: float, tone: Color) -> void:
	var along := b - a
	var length := along.length()
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var rows := maxi(1, roundi(top))
	# Dark mortar behind the joints.
	var behind := out * 0.02
	_kit.quad(a + behind, b + behind, b + behind + Vector3.UP * top, a + behind + Vector3.UP * top, out, tone.darkened(0.55))
	for row in rows:
		var parts := maxi(1, roundi(length / 2.2))
		var shift := 0.5 if row % 2 else 0.0
		for i in parts + (1 if shift > 0.0 else 0):
			var from := clampf((i - shift) / parts, 0.0, 1.0)
			var to := clampf((i + 1 - shift) / parts, 0.0, 1.0)
			var tint := tone.darkened(0.05 * ((i * 7 + row * 3) % 4))
			if a.y < 1.0 and row == 0:
				tint = ALGAE.lerp(tone, 0.45).darkened(0.05 * (i % 3))
			_kit.box(a + along * (from + to) * 0.5 + Vector3.UP * (row + 0.5) * top / rows, Vector3(length * (to - from) - 0.05, top / rows - 0.05, 0.12), tint, turn, 0.04)


func _rail_line(a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var turned := absf(b.z - a.z) > absf(b.x - a.x)
	_solid((a + b) * 0.5 + Vector3.UP * 0.55, Vector3(0.1, 1.1, length) if turned else Vector3(length, 1.1, 0.1), Basis.IDENTITY, self)
	for y: float in [0.52, 1.06]:
		_kit.tube(a + Vector3.UP * y, b + Vector3.UP * y, 0.042, CREAM, 6)
	var posts := maxi(1, roundi(length / 1.6))
	for i in posts + 1:
		var foot := a.lerp(b, float(i) / posts)
		_kit.tube(foot, foot + Vector3.UP * 1.06, 0.05, CORAL, 6)


# --- Basin, quays and walls -----------------------------------------------------------

func _shell() -> void:
	_solid(Vector3(0, -0.5, 0), Vector3(48, 1, 33), Basis.IDENTITY, self)
	_basin_floor()
	_south_quay()
	_north_quay()
	_edges()
	_sea_gate()
	_harbour()


func _basin_floor() -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	_kit.plate(PackedVector2Array([Vector2(-22, -10), Vector2(22, -10), Vector2(22, 7), Vector2(-22, 7)]), -0.4, 0.0, STONE_WET.darkened(0.25), false)
	# Cast slabs, each slightly different, with the joints left dark.
	for i in 11:
		for k in 4:
			var tone: Color = [STONE_WET, STONE_WET.lightened(0.05), STONE_WET.darkened(0.07), STONE_WET.lightened(0.09)][(i * 5 + k * 3) % 4]
			var x := -22.0 + i * 4.0
			var z := -7.0 + k * 3.5
			_kit.plate(PackedVector2Array([Vector2(x + 0.03, z + 0.03), Vector2(x + 3.97, z + 0.03), Vector2(x + 3.97, z + 3.47), Vector2(x + 0.03, z + 3.47)]), 0.0, 0.012, tone, false)
	for x: float in [-20.5, 20.5]:
		_kit.plate(PackedVector2Array([Vector2(x - 1.5, -9.8), Vector2(x + 1.5, -9.8), Vector2(x + 1.5, -7.03), Vector2(x - 1.5, -7.03)]), 0.0, 0.012, STONE_WET, false)
	# Drains run the length of the basin under iron grids.
	for z: float in [-4.6, 4.6]:
		_kit.plate(PackedVector2Array([Vector2(-18.8, z - 0.28), Vector2(21.6, z - 0.28), Vector2(21.6, z + 0.28), Vector2(-18.8, z + 0.28)]), 0.0, 0.016, INK_NAVY, false)
		for i in 74:
			_kit.box(Vector3(-18.6 + i * 0.545, 0.02, z), Vector3(0.10, 0.012, 0.56), STEEL_BLUE.darkened(0.35), Basis.IDENTITY, 0.0)
	# Painted centre line and station marks where the keel is set down.
	for i in 9:
		_kit.box(Vector3(-15.0 + i * 3.8, 0.018, 0), Vector3(0.12, 0.008, 5.2), CREAM.darkened(0.25), Basis.IDENTITY, 0.0)
	var seed_value := 11
	for spot: Array in [[-17.0, -4.6, 2.1, 0.9], [-3.4, -5.3, 1.9, 0.7], [9.6, -5.0, 2.0, 0.8], [18.8, 0.6, 1.7, 1.5], [0.6, 4.6, 2.3, 0.8], [11.4, 2.6, 1.2, 0.7]]:
		seed_value += 17
		_kit.batch = "floor"
		_kit.blob(Vector3(spot[0], 0.022, spot[1]), Vector2(spot[2], spot[3]), seed_value, STONE_WET.darkened(0.38), 1.16)
		_kit.batch = "water"
		_kit.blob(Vector3(spot[0], 0.027, spot[1]), Vector2(spot[2], spot[3]), seed_value, Color.WHITE)
	_kit.ground_shade = true
	# A thin sheet of mist hangs in the basin, ankle to knee high.
	for y: float in [0.28, 0.62]:
		var sheet := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(43, 13.6)
		sheet.mesh = plane
		var look := ShaderMaterial.new()
		look.shader = load("res://shaders/low_mist.gdshader")
		look.set_shader_parameter("strength", 0.20 if y < 0.5 else 0.12)
		sheet.material_override = look
		sheet.position = Vector3(0, y, 0)
		sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(sheet)


func _quay_top(x0: float, x1: float, z0: float, z1: float) -> void:
	_kit.batch = "floor"
	_kit.ground_shade = false
	var columns := maxi(1, roundi((x1 - x0) / 2.6))
	var rows := maxi(1, roundi((z1 - z0) / 2.5))
	_kit.plate(PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)]), 0.0, QUAY, STONE.darkened(0.35), false)
	for i in columns:
		for k in rows:
			var tone := STONE.darkened(0.045 * ((i * 3 + k * 5) % 4))
			var a := Vector2(lerpf(x0, x1, float(i) / columns) + 0.03, lerpf(z0, z1, float(k) / rows) + 0.03)
			var b := Vector2(lerpf(x0, x1, float(i + 1) / columns) - 0.03, lerpf(z0, z1, float(k + 1) / rows) - 0.03)
			_kit.plate(PackedVector2Array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]), 0.0, QUAY + 0.012, tone, false)
	_kit.ground_shade = true


## Granite kerb with a painted lip along a quay edge.
func _kerb(a: Vector3, b: Vector3) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var parts := maxi(1, roundi(along.length() / 1.9))
	for i in parts:
		var at := a.lerp(b, (i + 0.5) / parts)
		_kit.box(at + Vector3(0, -0.13, 0), Vector3(along.length() / parts - 0.03, 0.30, 0.5), CREAM if i % 2 else CORAL, turn, 0.04)


func _south_quay() -> void:
	const SLOT0 := 8.0
	const SLOT1 := 11.0
	const TOP_Z := 12.3
	_block(Vector3(-HALF_X, 0, LEDGE), Vector3(SLOT0, QUAY, BACK))
	_block(Vector3(SLOT1, 0, LEDGE), Vector3(HALF_X, QUAY, BACK))
	_block(Vector3(SLOT0, 0, TOP_Z), Vector3(SLOT1, QUAY, BACK))
	_quay_top(-HALF_X, SLOT0, LEDGE, BACK)
	_quay_top(SLOT1, HALF_X, LEDGE, BACK)
	_quay_top(SLOT0, SLOT1, TOP_Z, BACK)
	_kit.batch = "stone"
	_courses(Vector3(-HALF_X, 0, LEDGE), Vector3(SLOT0, 0, LEDGE), Vector3.FORWARD, 2.72, STONE)
	_courses(Vector3(SLOT1, 0, LEDGE), Vector3(HALF_X, 0, LEDGE), Vector3.FORWARD, 2.72, STONE)
	_courses(Vector3(SLOT0, 0, LEDGE), Vector3(SLOT0, 0, TOP_Z), Vector3.RIGHT, 2.95, STONE_PALE)
	_courses(Vector3(SLOT1, 0, LEDGE), Vector3(SLOT1, 0, TOP_Z), Vector3.LEFT, 2.95, STONE_PALE)
	_kerb(Vector3(-19.1, QUAY, LEDGE + 0.2), Vector3(-19.05, QUAY, LEDGE + 0.2))
	_kerb(Vector3(-16.2, QUAY, LEDGE + 0.2), Vector3(SLOT0, QUAY, LEDGE + 0.2))
	_kerb(Vector3(SLOT1, QUAY, LEDGE + 0.2), Vector3(HALF_X, QUAY, LEDGE + 0.2))
	# Stone stair down into the basin, cut through the quay.
	_wedge(Vector3(9.5, 0, LEDGE), Vector3(9.5, QUAY, TOP_Z), Vector3(1.5, 0, 0))
	for i in 15:
		var z := LEDGE + (i + 0.5) * (TOP_Z - LEDGE) / 15.0
		var y := (i + 0.62) * QUAY / 15.0
		_kit.box(Vector3(9.5, y * 0.5, z), Vector3(2.94, y, 0.36), STONE_PALE.darkened(0.12 * (i % 2)), Basis.IDENTITY, 0.0)
		_kit.box(Vector3(9.5, y - 0.005, z - 0.14), Vector3(2.94, 0.06, 0.08), CREAM, Basis.IDENTITY, 0.0)
	_rail_line(Vector3(SLOT0 - 0.15, QUAY, 8.0), Vector3(SLOT0 - 0.15, QUAY, TOP_Z))
	_rail_line(Vector3(SLOT1 + 0.15, QUAY, 8.0), Vector3(SLOT1 + 0.15, QUAY, TOP_Z))
	# Long haul ramp along the west wall.
	_ramp(Vector3(-20.6, 0, -2.5), Vector3(-20.6, QUAY, LEDGE), 1.4)
	# Its open side has a raised kerb, so walkers use the foot of the ramp.
	var kerb := PackedVector3Array()
	for x: float in [-19.42, -19.2]:
		for y: float in [0.0, 0.8]:
			kerb.append(Vector3(x, y, -2.6))
			kerb.append(Vector3(x, QUAY + y, LEDGE))
	_convex(kerb)
	_kit.batch = "stone"
	var rise := Vector3(0, QUAY, LEDGE + 2.55)
	_kit.box(Vector3(-19.31, 0.4, -2.5) + rise * 0.5, Vector3(0.22, 0.72, rise.length()), CORAL, Basis.looking_at(-rise.normalized(), Vector3.UP), 0.03)


## A plated ramp with raised treads and a bright edge on both sides.
func _ramp(low: Vector3, high: Vector3, half: float) -> void:
	var run := high - low
	var flat := Vector3(run.x, 0, run.z).normalized()
	var side := Vector3(-flat.z, 0, flat.x)
	_wedge(low, high, side * half)
	var foot := Vector3(high.x, low.y, high.z)
	_kit.batch = "stone"
	_kit.quad(low - side * half, high - side * half, high + side * half, low + side * half, Vector3.UP, STEEL_BLUE.darkened(0.30))
	for edge: float in [-1.0, 1.0]:
		var out := side * edge * half
		_kit._tri(low + out, high + out, foot + out, side * edge, STONE)
	var turn := Basis.looking_at(-run.normalized(), Vector3.UP)
	var count := int(run.length() / 0.62)
	for i in count:
		_kit.box(low.lerp(high, (i + 0.5) / count) + turn.y * 0.014, Vector3(half * 2.0 - 0.5, 0.03, 0.09), STEEL_BLUE.darkened(0.08), turn, 0.0)
	for edge: float in [-1.0, 1.0]:
		_kit.box((low + high) * 0.5 + side * edge * (half - 0.1) + turn.y * 0.02, Vector3(0.18, 0.06, run.length()), CORAL, turn, 0.0)


func _north_quay() -> void:
	const SLOT := -9.8
	_block(Vector3(-HALF_X, 0, -BACK), Vector3(HALF_X, QUAY, SLOT))
	_block(Vector3(-10, 0, SLOT), Vector3(10, QUAY, -LEDGE))
	_quay_top(-HALF_X, HALF_X, -BACK, SLOT)
	_quay_top(-10, 10, SLOT, -LEDGE)
	_kit.batch = "stone"
	_courses(Vector3(-10, 0, -LEDGE), Vector3(10, 0, -LEDGE), Vector3.BACK, 2.72, STONE)
	_courses(Vector3(-HALF_X, 0, SLOT), Vector3(-10, 0, SLOT), Vector3.BACK, 2.95, STONE_PALE)
	_courses(Vector3(10, 0, SLOT), Vector3(HALF_X, 0, SLOT), Vector3.BACK, 2.95, STONE_PALE)
	_kerb(Vector3(-10, QUAY, -LEDGE - 0.2), Vector3(10, QUAY, -LEDGE - 0.2))
	for side: float in [-1.0, 1.0]:
		var low := Vector3(side * 19.0, 0, -8.55)
		var high := Vector3(side * 10.0, QUAY, -8.55)
		# The wall between the basin and the rising way, and its rail.
		_block(Vector3(minf(low.x, high.x), 0, -7.3), Vector3(maxf(low.x, high.x), QUAY, -LEDGE))
		_kit.batch = "stone"
		_brick(Vector3(minf(low.x, high.x), 0, -7.26), Vector3(maxf(low.x, high.x), QUAY - 0.02, -7.04), STONE_WET, 0.0)
		_courses(Vector3(minf(low.x, high.x), 0, -LEDGE), Vector3(maxf(low.x, high.x), 0, -LEDGE), Vector3.BACK, 2.72, STONE)
		_kerb(Vector3(minf(low.x, high.x), QUAY, -LEDGE - 0.2), Vector3(maxf(low.x, high.x), QUAY, -LEDGE - 0.2))
		if side < 0.0:
			_ramp(low, high, 1.25)
		else:
			_wedge(low, high, Vector3(0, 0, 1.25))
			_kit.batch = "stone"
			for i in 18:
				var y := (i + 0.6) * QUAY / 18.0
				_kit.box(Vector3(19.0 - (i + 0.5) * 0.5, y * 0.5, -8.55), Vector3(0.52, y, 2.46), STONE_PALE.darkened(0.06 * (i % 2)), Basis.IDENTITY, 0.0)
				_kit.box(Vector3(19.0 - i * 0.5 - 0.04, y - 0.02, -8.55), Vector3(0.07, 0.05, 2.46), CREAM, Basis.IDENTITY, 0.0)
		# A tall barred screen: nobody balances on the wall between basin and ramp.
		_bars(Vector3(minf(low.x, high.x), QUAY, -7.15), Vector3(maxf(low.x, high.x), QUAY, -7.15), 2.9)
		_rail_line(Vector3(side * 21.9, QUAY, SLOT - 0.12), Vector3(side * 10.2, QUAY, SLOT - 0.12))
		# Gate frame around the shutter, with the lit board above.
		_kit.batch = "steel"
		for z: float in [-9.68, -7.12]:
			_block(Vector3(low.x - 0.2, 0, z - 0.14), Vector3(low.x + 0.2, 3.9, z + 0.14))
			_brick(Vector3(low.x - 0.24, 0, z - 0.16), Vector3(low.x + 0.24, 3.9, z + 0.16), NAVY_LIGHT)
		_block(Vector3(low.x - 0.2, 2.82, -9.7), Vector3(low.x + 0.2, 3.9, -7.1))
		_brick(Vector3(low.x - 0.3, 2.84, -9.84), Vector3(low.x + 0.3, 3.9, -6.96), NAVY_LIGHT)
		_bars(Vector3(low.x, 3.9, -9.7), Vector3(low.x, 3.9, -7.1), 2.4)
		_chevrons(Vector3(low.x + side * 0.31, 3.36, -8.4), Vector3(0, 0, 1), 2.6)
		_way_board(Vector3(low.x, 3.9, -8.4), "PLATE QUAY", side * 90.0)


## Upright steel bars with a bright top rail; solid for play.
func _bars(a: Vector3, b: Vector3, tall: float) -> void:
	var along := b - a
	var length := along.length()
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	_solid((a + b) * 0.5 + Vector3.UP * tall * 0.5, Vector3(length, tall, 0.12), turn, self)
	_kit.batch = "steel"
	for i in roundi(length / 0.3) + 1:
		_kit.box(a.lerp(b, float(i) / roundi(length / 0.3)) + Vector3.UP * tall * 0.5, Vector3(0.05, tall, 0.05), STEEL_BLUE, turn, 0.0)
	for y: float in [0.1, tall * 0.5]:
		_kit.box((a + b) * 0.5 + Vector3.UP * y, Vector3(length, 0.09, 0.09), NAVY_LIGHT, turn, 0.0)
	_kit.box((a + b) * 0.5 + Vector3.UP * tall, Vector3(length + 0.1, 0.12, 0.14), CORAL, turn, 0.0)


## Slanted warning bars along a beam.
func _chevrons(at: Vector3, along: Vector3, length: float) -> void:
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var count := int(length / 0.34)
	for i in count:
		_kit.box(at + along * ((i + 0.5) / count - 0.5) * length, Vector3(0.16, 0.52, 0.03), CORAL if i % 2 else CREAM, turn * Basis(Vector3.BACK, 0.45), 0.0)


## A lit board on two poles with an arrow pointing down at a gate.
func _way_board(at: Vector3, words: String, yaw: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	_kit.batch = "steel"
	for x: float in [-1.35, 1.35]:
		_kit.tube(at + turn * Vector3(x, 0, 0), at + turn * Vector3(x, 2.35, 0), 0.06, STEEL_BLUE, 6)
	_kit.box(at + turn * Vector3(0, 1.9, 0), Vector3(3.5, 0.95, 0.2), INK_NAVY, turn, 0.05)
	_kit.batch = "glow"
	_kit.box(at + turn * Vector3(0, 1.45, 0), Vector3(3.3, 0.07, 0.24), CYAN, turn, 0.0)
	for x: float in [-0.3, 0.3]:
		_kit.box(at + turn * Vector3(x, 0.92, 0), Vector3(0.82, 0.16, 0.16), CYAN, turn * Basis(Vector3.BACK, 0.75 if x > 0.0 else -0.75), 0.0)
	for face: float in [0.0, 180.0]:
		_sign(words, at + turn * Vector3(0, 1.93, 0.12 if face == 0.0 else -0.12), yaw + face, 84, CYAN)


## Buildings and parapets that close the yard. South: fitting sheds. West: pump house.
func _edges() -> void:
	_kit.batch = "sheds"
	# Fitting shed along the whole south side.
	_block(Vector3(-23, 0, BACK), Vector3(23, 10, BACK + 1.0))
	_brick(Vector3(-23, QUAY, BACK), Vector3(23, QUAY + 1.1, BACK + 1.0), STONE_WET, 0.0)
	_brick(Vector3(-23, QUAY + 1.1, BACK + 0.12), Vector3(23, 9.2, BACK + 1.0), NAVY, 0.0)
	for i in 77:
		_kit.box(Vector3(-22.8 + i * 0.6, 6.6, BACK + 0.10), Vector3(0.24, 5.0, 0.14), NAVY_LIGHT.darkened(0.12), Basis.IDENTITY, 0.0)
	_brick(Vector3(-23, QUAY + 1.05, BACK - 0.04), Vector3(23, QUAY + 1.22, BACK + 0.3), CORAL, 0.0)
	for i in 6:
		# Saw-tooth roof bays, each with a lit north light.
		var x := -19.2 + i * 7.7
		var low := 9.2
		var peak := 12.4
		var a := Vector3(x - 3.8, low, BACK - 0.3)
		var b := Vector3(x + 3.8, low, BACK - 0.3)
		var c := Vector3(x - 3.0, peak, BACK - 0.3)
		var back := Vector3(0, 0, 12)
		_kit._tri(a, b, c, Vector3.FORWARD, NAVY)
		_kit._tri(a + back, b + back, c + back, Vector3.BACK, NAVY)
		_kit.quad(b, c, c + back, b + back, Vector3(0.5, 1, 0), STEEL_BLUE.darkened(0.45))
		_kit.quad(a, c, c + back, a + back, Vector3(-1, 0.2, 0), NAVY_LIGHT)
		_kit.tube(a + Vector3(0, 0, -0.05), c + Vector3(0, 0, -0.05), 0.10, CORAL, 6)
		_kit.tube(b + Vector3(0, 0, -0.05), c + Vector3(0, 0, -0.05), 0.10, CORAL, 6)
	_brick(Vector3(-23, 9.05, BACK - 0.34), Vector3(23, 9.35, BACK + 0.2), CORAL, 0.03)
	for x: float in [-19.6, -9.6, -4.2, 0.6, 14.0, 19.8]:
		_window(Vector3(x, 7.35, BACK - 0.02), 0.0)
	# West pump house, tall enough to close the view.
	_block(Vector3(-23.2, 0, -15.5), Vector3(-HALF_X, 9, 15.5))
	_brick(Vector3(-24.6, 0, -8.2), Vector3(-HALF_X + 0.02, 10.6, 8.2), STONE_WET.darkened(0.15), 0.0)
	_courses(Vector3(-HALF_X, 0, -9.8), Vector3(-HALF_X, 0, 7.0), Vector3.RIGHT, 2.95, STONE)
	for z: float in [-8.0, -4.0, 0.0, 4.0, 8.0]:
		_brick(Vector3(-22.3, QUAY, z - 0.4), Vector3(-21.72, 10.2, z + 0.4), STONE, 0.06)
	_brick(Vector3(-24.6, 10.2, -8.6), Vector3(-21.6, 10.8, 8.6), CREAM.darkened(0.2), 0.06)
	_brick(Vector3(-24.4, 10.8, -6.0), Vector3(-22.2, 13.0, 6.0), NAVY, 0.06)
	for z: float in [-6.0, -2.0, 2.0, 6.0]:
		_brick(Vector3(-22.12, 5.0, z - 1.05), Vector3(-21.94, 8.9, z + 1.05), INK_NAVY, 0.0)
		_kit.batch = "glow"
		for i in 3:
			for k in 2:
				_brick(Vector3(-21.93, 5.2 + i * 1.22, z - 0.92 + k * 0.96), Vector3(-21.91, 6.28 + i * 1.22, z - 0.04 + k * 0.96), Color("FFC36A") if (i + k + int(z)) % 3 else Color("8A6A4A"), 0.0)
		_kit.batch = "sheds"
	_brick(Vector3(-22.9, QUAY, 8.2), Vector3(-HALF_X + 0.02, 7.2, 15.2), NAVY_LIGHT, 0.0)
	_brick(Vector3(-22.9, QUAY, -15.2), Vector3(-HALF_X + 0.02, 7.2, -8.2), NAVY_LIGHT, 0.0)
	for z: float in [9.0, 12.3, 14.0, -9.4, -11.6, -13.8]:
		_brick(Vector3(-22.0, QUAY, z - 0.12), Vector3(-21.86, 7.3, z + 0.12), NAVY, 0.0)
	for z0: float in [8.2, -15.2]:
		_brick(Vector3(-23.0, 7.1, z0), Vector3(-21.8, 7.36, z0 + 7.0), CORAL, 0.03)
	# Outfall pipes still drain into the basin.
	for z: float in [-5.4, -3.7]:
		_kit.tube(Vector3(-22.4, 2.05, z), Vector3(-21.62, 2.05, z), 0.52, NAVY_LIGHT, 14)
		_kit.tube(Vector3(-21.66, 2.05, z), Vector3(-21.5, 2.05, z), 0.62, CORAL, 14)
		_kit.batch = "glow"
		_kit.tube(Vector3(-21.51, 2.05, z), Vector3(-21.485, 2.05, z), 0.44, Color("07111A"), 14)
		_kit.batch = "sheds"
		_fall(Vector3(-21.36, 0.95, z), Vector2(0.62, 1.9), 90.0)
	# North and east parapets: folded sheet piling, higher than any jump.
	for run: Array in [[Vector3(-HALF_X, 0, -BACK), Vector3(23, 0, -BACK)], [Vector3(HALF_X, 0, -15.0), Vector3(HALF_X, 0, -LEDGE)], [Vector3(HALF_X, 0, LEDGE), Vector3(HALF_X, 0, 15.0)]]:
		_piling(run[0], run[1])


func _piling(a: Vector3, b: Vector3) -> void:
	var along := (b - a).normalized()
	var out := Vector3(along.z, 0, -along.x)
	if out.dot(a + b) < 0.0:
		out = -out
	var length := a.distance_to(b)
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	_solid((a + b) * 0.5 + Vector3.UP * 3.2 + out * 0.4, Vector3(length + 0.4, 6.4, 0.8), turn, self)
	_kit.batch = "sheds"
	_kit.box((a + b) * 0.5 + Vector3.UP * 3.0 + out * 0.42, Vector3(length, 6.0, 0.5), NAVY, turn, 0.0)
	var count := roundi(length / 0.95)
	for i in count:
		_kit.box(a + along * (i + 0.5) * length / count + Vector3.UP * 4.65 + out * 0.10, Vector3(0.5, 3.3, 0.2), NAVY_LIGHT if i % 2 else NAVY_LIGHT.darkened(0.10), turn, 0.04)
	_kit.box((a + b) * 0.5 + Vector3.UP * 6.33 + out * 0.34, Vector3(length + 0.3, 0.26, 0.86), CREAM.darkened(0.12), turn, 0.05)


func _window(at: Vector3, _yaw: float) -> void:
	_kit.batch = "sheds"
	_kit.box(at, Vector3(2.7, 1.6, 0.24), INK_NAVY, Basis.IDENTITY, 0.03)
	_kit.batch = "glow"
	for i in 4:
		for k in 2:
			_kit.box(at + Vector3(-0.96 + i * 0.64, -0.36 + k * 0.72, -0.13), Vector3(0.56, 0.64, 0.02), Color("FFC36A") if (i * 2 + k + int(absf(at.x))) % 4 else Color("6E5A48"), Basis.IDENTITY, 0.0)
	_kit.batch = "sheds"


func _fall(at: Vector3, size: Vector2, yaw: float) -> void:
	var ribbon := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = size
	ribbon.mesh = sheet
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/leak.gdshader")
	ribbon.material_override = look
	ribbon.position = at
	ribbon.rotation_degrees.y = yaw
	ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ribbon)


## The caisson that holds back the sea: ribbed plate with a walkway on top.
func _sea_gate() -> void:
	_block(Vector3(HALF_X, 0, -9.8), Vector3(HALF_X + 1.6, GATE_TOP, 9.8))
	_kit.batch = "steel"
	_brick(Vector3(HALF_X + 0.1, 0, -9.8), Vector3(HALF_X + 1.6, GATE_TOP, LEDGE), HULL_RED.darkened(0.22), 0.0)
	for z: float in [-6.3, -4.2, -2.1, 0.0, 2.1, 4.2, 6.3]:
		_brick(Vector3(HALF_X - 0.12, 0, z - 0.13), Vector3(HALF_X + 0.2, GATE_TOP - 0.3, z + 0.13), HULL_RED, 0.04)
	for y: float in [1.3, 2.9, 4.5]:
		_brick(Vector3(HALF_X - 0.06, y - 0.12, -7.0), Vector3(HALF_X + 0.2, y + 0.12, 7.0), HULL_RED.lightened(0.06), 0.03)
	_brick(Vector3(HALF_X - 0.16, GATE_TOP - 0.32, -7.2), Vector3(HALF_X + 1.8, GATE_TOP, 7.2), CREAM.darkened(0.08), 0.05)
	for i in 8:
		_kit.tube(Vector3(HALF_X + 0.2, GATE_TOP, -7.0 + i * 2.0), Vector3(HALF_X + 0.2, GATE_TOP + 1.05, -7.0 + i * 2.0), 0.045, CREAM, 6)
	_kit.tube(Vector3(HALF_X + 0.2, GATE_TOP + 1.05, -7.0), Vector3(HALF_X + 0.2, GATE_TOP + 1.05, 7.0), 0.045, CREAM, 6)
	# Handwheels on top and two leaks through the seal.
	for z: float in [-3.2, 3.2]:
		_kit.tube(Vector3(HALF_X + 0.9, GATE_TOP, z), Vector3(HALF_X + 0.9, GATE_TOP + 1.2, z), 0.09, NAVY_LIGHT, 8)
		_kit.tube(Vector3(HALF_X + 0.9, GATE_TOP + 1.2, z), Vector3(HALF_X + 0.9, GATE_TOP + 1.28, z), 0.5, CORAL, 14)
	_fall(Vector3(HALF_X - 0.18, 1.45, -5.25), Vector2(0.5, 2.9), -90.0)
	_fall(Vector3(HALF_X - 0.18, 1.45, 1.05), Vector2(0.34, 2.9), -90.0)
	# Depth marks, as on a real dock sill.
	for i in 6:
		_sign(str(6 - i), Vector3(HALF_X - 0.14, 5.55 - i * 0.92, 3.15), -90.0, 70, CREAM)


# --- The ship and the crane ------------------------------------------------------------

func _dock() -> void:
	_hull()
	_keel_blocks()
	_deckhouse()
	_crane()
	_quay_stores()


func _rib(index: int, side: float) -> PackedVector3Array:
	var rib: Array = RIBS[index]
	var line := PackedVector3Array()
	for i in 5:
		line.append(Vector3(rib[0][i], rib[1][i], rib[2][i] * side))
	return line


func _hull() -> void:
	_kit.batch = "ship"
	_kit.ground_shade = false
	var tones := [HULL_RED.darkened(0.12), HULL_RED, NAVY_LIGHT, NAVY_LIGHT.lightened(0.05)]
	for i in RIBS.size() - 1:
		var points := PackedVector3Array()
		var upper := PackedVector3Array()
		for side: float in [-1.0, 1.0]:
			var a := _rib(i, side)
			var b := _rib(i + 1, side)
			_kit.skin(a, b, Vector3((a[2].x + b[2].x) * 0.5, 4.8, 0), tones)
			for k in 4:
				points.append(a[k])
				points.append(b[k])
			for k: int in [3, 4]:
				upper.append(a[k])
				upper.append(b[k])
			# White boot stripe just above the waterline, and a cream rail cap.
			var lift := Vector3(0, 0.02, side * 0.02)
			_kit.quad(a[2] + lift, b[2] + lift, b[2].lerp(b[3], 0.16) + lift, a[2].lerp(a[3], 0.16) + lift, Vector3(0, 0, side), CREAM)
			_kit.tube(a[4], b[4], 0.09, CREAM, 6)
		# Flat bottom plate.
		var p := _rib(i, 1.0)[0]
		var q := _rib(i + 1, 1.0)[0]
		_kit.quad(p, q, Vector3(q.x, q.y, -q.z), Vector3(p.x, p.y, -p.z), Vector3.DOWN, HULL_RED.darkened(0.22))
		_convex(points)
		# Forward of the open deck the forecastle fills the bow; aft of it, the poop.
		if RIBS[i][0][3] < DECK_X0 - 0.01 or RIBS[i + 1][0][3] >= DECK_X1:
			_convex(upper)
	var stern := _rib(0, 1.0)
	for k in 4:
		_kit.quad(stern[k], stern[k + 1], Vector3(stern[k + 1].x, stern[k + 1].y, -stern[k + 1].z), Vector3(stern[k].x, stern[k].y, -stern[k].z), Vector3.RIGHT, tones[k])
	# Forecastle top and the poop deck behind the wheelhouse.
	for i in range(5, RIBS.size() - 1):
		var a := _rib(i, 1.0)[4]
		var b := _rib(i + 1, 1.0)[4]
		_kit.quad(a - Vector3.UP * 0.5, b - Vector3.UP * 0.5, Vector3(b.x, b.y - 0.5, -b.z), Vector3(a.x, a.y - 0.5, -a.z), Vector3.UP, STEEL_BLUE.darkened(0.3))
	# Open working deck in wet planks.
	_kit.batch = "deck"
	for i in 21:
		var z := -3.08 + i * 0.308
		_brick(Vector3(DECK_X0, DECK_Y - 0.05, z - 0.146), Vector3(DECK_X1, DECK_Y + 0.012, z + 0.146), TIMBER.darkened(0.12 + 0.05 * ((i * 5) % 4)), 0.0)
	_brick(Vector3(DECK_X0, DECK_Y - 0.2, -3.2), Vector3(DECK_X1, DECK_Y - 0.05, 3.2), INK_NAVY, 0.0)
	# Bulwarks with an opening for the gangway.
	_bulwark(DECK_X0, DECK_X1, -1.0)
	_bulwark(DECK_X0, -7.45, 1.0)
	_bulwark(-5.05, DECK_X1, 1.0)
	# Hatch cover: waist-high cover in the middle of the deck.
	_block(Vector3(-3.6, DECK_Y, -1.0), Vector3(0.2, DECK_Y + 0.8, 1.0) - Vector3(1.2, 0, 0))
	_brick(Vector3(-3.6, DECK_Y, -1.0), Vector3(-1.0, DECK_Y + 0.62, 1.0), NAVY_LIGHT, 0.05)
	_brick(Vector3(-3.7, DECK_Y + 0.62, -1.1), Vector3(-0.9, DECK_Y + 0.8, 1.1), CORAL, 0.05)
	_forecastle()
	_weather_screen()
	_propeller()
	_kit.ground_shade = true
	_sign("HALCYON", Vector3(-12.75, 7.5, 3.2), -8.0, 112, CREAM)
	_sign("HALCYON", Vector3(-12.75, 7.5, -3.2), 188.0, 112, CREAM)


func _bulwark(x0: float, x1: float, side: float) -> void:
	_block(Vector3(x0, DECK_Y, side * 3.24 - 0.08), Vector3(x1, DECK_Y + 1.1, side * 3.24 + 0.08))
	_brick(Vector3(x0, DECK_Y, side * 3.2 - 0.05), Vector3(x1, DECK_Y + 1.06, side * 3.2 + 0.05), CREAM.darkened(0.22), 0.0)
	_brick(Vector3(x0, DECK_Y + 1.04, side * 3.24 - 0.14), Vector3(x1, DECK_Y + 1.14, side * 3.24 + 0.14), TIMBER_DARK, 0.03)
	var posts := maxi(1, roundi((x1 - x0) / 1.5))
	for i in posts:
		var x := lerpf(x0, x1, (i + 0.5) / posts)
		_brick(Vector3(x - 0.05, DECK_Y, side * 3.05 - 0.12), Vector3(x + 0.05, DECK_Y + 1.0, side * 3.05 + 0.12), CREAM.darkened(0.34), 0.0)


func _forecastle() -> void:
	# The wall that faces the deck; the crew door in it is a zombie entrance.
	_kit.batch = "ship"
	_block(Vector3(DECK_X0 - 0.3, DECK_Y, -3.25), Vector3(DECK_X0, 8.7, 3.25))
	_brick(Vector3(DECK_X0 - 0.3, DECK_Y, -3.25), Vector3(DECK_X0, 8.7, 3.25), CREAM, 0.04)
	_brick(Vector3(DECK_X0 - 0.4, 8.6, -3.4), Vector3(DECK_X0 + 0.16, 8.8, 3.4), TIMBER_DARK, 0.03)
	for z: float in [-2.3, 2.3]:
		_porthole(Vector3(DECK_X0 + 0.02, 7.6, z), Vector3.RIGHT)
	# A barred rail round the forecastle keeps everyone on the working deck.
	_block(Vector3(DECK_X0 - 0.3, 8.7, -3.3), Vector3(DECK_X0 - 0.1, 9.8, 3.3))
	for side: float in [-1.0, 1.0]:
		_block(Vector3(-14.6, 8.6, side * 3.2 - 0.12), Vector3(DECK_X0 - 0.1, 9.8, side * 3.2 + 0.12))
		for y: float in [9.25, 9.8]:
			_kit.tube(Vector3(-11.2, y, side * 3.25), Vector3(-14.5, y + 0.1, side * 2.95), 0.04, CREAM, 6)
		for i in 4:
			_kit.tube(Vector3(-11.2 - i * 1.1, 8.6, side * (3.25 - i * 0.1)), Vector3(-11.2 - i * 1.1, 9.83, side * (3.25 - i * 0.1)), 0.045, CORAL, 6)
	for y: float in [9.25, 9.8]:
		_kit.tube(Vector3(-11.2, y, -3.25), Vector3(-11.2, y, 3.25), 0.04, CREAM, 6)
	# Windlass and anchor chain above, a landmark from the quay.
	_kit.tube(Vector3(-13.4, 9.0, -1.0), Vector3(-13.4, 9.0, 1.0), 0.42, CORAL, 12)
	for z: float in [-1.15, 1.15]:
		_kit.tube(Vector3(-13.4, 9.0, z - 0.1), Vector3(-13.4, 9.0, z + 0.1), 0.66, NAVY, 14)
	# Anchors in the hawse at each bow.
	for side: float in [-1.0, 1.0]:
		var at := Vector3(-16.9, 6.7, side * 1.95)
		_kit.box(at, Vector3(0.22, 1.5, 0.2), INK_NAVY, Basis(Vector3.BACK, 0.1), 0.05)
		_kit.box(at + Vector3(0.08, -0.72, side * 0.06), Vector3(1.3, 0.26, 0.24), INK_NAVY, Basis(Vector3.BACK, 0.1), 0.06)


func _porthole(at: Vector3, out: Vector3) -> void:
	_kit.batch = "ship"
	_kit.tube(at, at + out * 0.06, 0.33, BRONZE, 14)
	_kit.batch = "glow"
	_kit.tube(at + out * 0.05, at + out * 0.075, 0.23, Color("FFCF84"), 14)
	_kit.batch = "ship"


## Painters' sheeting clamped to the north rail. It hides the locked quay and is far too
## high to jump, so nobody can skip that gate from the deck.
func _weather_screen() -> void:
	_block(Vector3(DECK_X0, DECK_Y, -3.42), Vector3(DECK_X1, 8.9, -3.30))
	_kit.batch = "deck"
	var bays := 7
	var width := (DECK_X1 - DECK_X0) / bays
	for i in bays:
		var x := DECK_X0 + i * width
		_brick(Vector3(x + 0.05, 6.95, -3.44), Vector3(x + width - 0.05, 8.85, -3.36), CORAL if i % 2 else CORAL.darkened(0.10), 0.0)
		_brick(Vector3(x + 0.05, 7.85, -3.455), Vector3(x + width - 0.05, 8.05, -3.345), CREAM, 0.0)
	for i in bays + 1:
		var x := DECK_X0 + i * width
		_kit.tube(Vector3(x, 5.6, -3.5), Vector3(x, 9.0, -3.5), 0.055, STEEL_BLUE, 6)
		_kit.tube(Vector3(x, 6.4, -3.5), Vector3(x, 7.6, -4.1), 0.04, STEEL_BLUE, 6)
		_kit.tube(Vector3(x, 7.6, -4.1), Vector3(x, 8.6, -3.5), 0.04, STEEL_BLUE, 6)
	_kit.tube(Vector3(DECK_X0, 8.9, -3.5), Vector3(DECK_X1, 8.9, -3.5), 0.055, STEEL_BLUE, 6)


func _propeller() -> void:
	_kit.batch = "ship"
	var hub := Vector3(14.05, 3.55, 0)
	_kit.tube(Vector3(12.2, 3.75, 0), hub + Vector3(0.3, 0, 0), 0.24, STEEL_BLUE, 10)
	_kit.tube(hub + Vector3(0.05, 0, 0), hub + Vector3(0.75, 0, 0), 0.34, BRONZE, 12, 0.10)
	for i in 4:
		var spin := Basis(Vector3.RIGHT, TAU * i / 4.0 + 0.5)
		var root := hub + Vector3(0.22, 0, 0)
		for face: float in [-1.0, 1.0]:
			_kit.quad(root + spin * Vector3(-0.12, 0.2, -0.16), root + spin * Vector3(0.12, 0.2, 0.16), root + spin * Vector3(0.26, 0.85, 0.52), root + spin * Vector3(-0.22, 0.95, -0.36), Vector3(face, 0, 0), BRONZE if face > 0.0 else BRONZE.darkened(0.2))
			_kit.quad(root + spin * Vector3(0.26, 0.85, 0.52), root + spin * Vector3(-0.22, 0.95, -0.36), root + spin * Vector3(-0.08, 1.38, -0.12), root + spin * Vector3(0.12, 1.34, 0.28), Vector3(face, 0, 0), BRONZE.lightened(0.08) if face > 0.0 else BRONZE.darkened(0.2))
	# Rudder on its post.
	_brick(Vector3(15.15, 2.35, -0.09), Vector3(16.35, 5.0, 0.09), HULL_RED, 0.05)
	_kit.tube(Vector3(15.2, 2.2, 0), Vector3(15.2, 5.2, 0), 0.13, INK_NAVY, 8)
	_block(Vector3(13.9, 2.15, -1.1), Vector3(16.35, 5.0, 1.1))


func _keel_blocks() -> void:
	# Tall cribs leave a full-height way under the ship.
	_kit.batch = "stone"
	for i in 7:
		_crib(Vector3(-13.2 + i * 3.8, 0, 0), Vector3(1.3, 2.9, 1.3))
	for x: float in [-7.4, 0.3, 7.7]:
		for side: float in [-1.0, 1.0]:
			_crib(Vector3(x, 0, side * 2.45), Vector3(0.9, 3.15, 0.8))
	# Work lights clipped to the hull bottom.
	for x: float in [-9.0, 5.0, -2.0]:
		_kit.batch = "steel"
		_kit.box(Vector3(x, 2.84, 1.25), Vector3(1.7, 0.1, 0.24), INK_NAVY, Basis.IDENTITY, 0.0)
		_kit.batch = "glow"
		_kit.box(Vector3(x, 2.78, 1.25), Vector3(1.55, 0.05, 0.16), Color("FFE7B8"), Basis.IDENTITY, 0.0)
	_kit.batch = "stone"


func _crib(at: Vector3, size: Vector3) -> void:
	_block(at - Vector3(size.x, 0, size.z) * 0.5, at + Vector3(size.x * 0.5, size.y, size.z * 0.5))
	_kit.box(at + Vector3(0, 0.75, 0), Vector3(size.x, 1.5, size.z), STONE_PALE, Basis.IDENTITY, 0.07)
	_kit.box(at + Vector3(0, 1.2, 0), Vector3(size.x + 0.03, 0.2, size.z + 0.03), CORAL, Basis.IDENTITY, 0.0)
	var rows := 3
	var tall := (size.y - 1.5) / rows
	for i in rows:
		var y := 1.5 + (i + 0.5) * tall
		for k: float in [-0.5, 0.5]:
			if i % 2:
				_kit.box(at + Vector3(k * size.x * 0.5, y, 0), Vector3(size.x * 0.5 - 0.03, tall - 0.02, size.z), TIMBER_DARK, Basis.IDENTITY, 0.03)
			else:
				_kit.box(at + Vector3(0, y, k * size.z * 0.5), Vector3(size.x, tall - 0.02, size.z * 0.5 - 0.03), TIMBER, Basis.IDENTITY, 0.03)


func _deckhouse() -> void:
	_kit.batch = "ship"
	_kit.ground_shade = false
	_block(Vector3(DECK_X1, DECK_Y, -3.25), Vector3(13.2, 8.8, 3.25))
	_brick(Vector3(DECK_X1, DECK_Y, -2.95), Vector3(13.2, 8.7, 2.95), CREAM, 0.07)
	for side: float in [-1.0, 1.0]:
		_brick(Vector3(DECK_X1, DECK_Y, side * 3.05 - 0.2), Vector3(DECK_X1 + 0.3, 8.7, side * 3.05 + 0.2), CREAM, 0.03)
		for i in 4:
			_porthole(Vector3(7.6 + i * 1.5, 7.75, side * 2.94), Vector3(0, 0, side))
	for z: float in [-2.1, 2.1]:
		_porthole(Vector3(DECK_X1 - 0.02, 7.7, z), Vector3.LEFT)
	_brick(Vector3(DECK_X1 - 0.35, 8.68, -3.3), Vector3(13.5, 8.9, 3.3), CORAL, 0.05)
	# Wheelhouse with a raked band of lit glass.
	_block(Vector3(6.5, 8.8, -2.4), Vector3(10.6, 11.7, 2.4))
	_brick(Vector3(6.6, 8.9, -2.35), Vector3(10.6, 9.75, 2.35), CREAM, 0.05)
	_brick(Vector3(6.75, 9.75, -2.2), Vector3(10.45, 10.9, 2.2), INK_NAVY, 0.0)
	_brick(Vector3(6.2, 10.9, -2.65), Vector3(10.9, 11.15, 2.65), NAVY_LIGHT, 0.05)
	_brick(Vector3(6.5, 11.15, -2.3), Vector3(10.6, 11.4, 2.3), CREAM, 0.05)
	_kit.batch = "glow"
	for i in 5:
		_brick(Vector3(6.72, 9.86, -2.05 + i * 0.83), Vector3(6.745, 10.8, -1.28 + i * 0.83), Color("FFD48A"), 0.0)
	for side: float in [-1.0, 1.0]:
		for i in 4:
			_brick(Vector3(6.95 + i * 0.88, 9.86, side * 2.215 - 0.012), Vector3(7.72 + i * 0.88, 10.8, side * 2.215 + 0.012), Color("FFD48A") if i < 3 else Color("8E7450"), 0.0)
	_kit.batch = "ship"
	# Funnel, mast and radar.
	_kit.tube(Vector3(12.0, 8.9, 0), Vector3(12.3, 13.2, 0), 1.05, CORAL, 16, 0.92)
	_kit.tube(Vector3(12.16, 11.2, 0), Vector3(12.22, 12.0, 0), 1.03, CREAM, 16, 1.01)
	_kit.tube(Vector3(12.29, 13.1, 0), Vector3(12.32, 13.55, 0), 0.98, INK_NAVY, 16, 0.94)
	_kit.tube(Vector3(8.6, 11.4, 0), Vector3(8.6, 13.9, 0), 0.10, CREAM, 8, 0.07)
	_kit.box(Vector3(8.6, 12.6, 0), Vector3(0.1, 0.1, 2.6), CREAM, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(8.35, 11.95, 0), Vector3(0.2, 0.22, 1.7), CORAL, Basis(Vector3.UP, 0.4), 0.04)
	_kit.batch = "wires"
	_kit.tube(Vector3(8.6, 13.7, 0), Vector3(-13.4, 9.6, 0), 0.025, STEEL_BLUE, 4, -1.0, false)
	_kit.batch = "glow"
	for i in 15:
		_kit.box(Vector3(8.0 - i * 1.45, 13.5 - i * 0.27, 0), Vector3(0.13, 0.16, 0.13), Color("FFE2A0"), Basis.IDENTITY, 0.0)
	_kit.ground_shade = true


## The travelling gantry crane that straddles basin and ship.
func _crane() -> void:
	const X := 5.2
	const Z := 8.7
	const TOP := 15.6
	_kit.batch = "floor"
	for side: float in [-1.0, 1.0]:
		var x0 := -HALF_X if side > 0.0 else -10.0
		var x1 := 7.8 if side > 0.0 else 10.0
		_kit.box(Vector3((x0 + x1) * 0.5, QUAY + 0.025, side * Z), Vector3(x1 - x0, 0.03, 0.34), INK_NAVY, Basis.IDENTITY, 0.0)
		_kit.box(Vector3((x0 + x1) * 0.5, QUAY + 0.045, side * Z), Vector3(x1 - x0, 0.03, 0.10), STEEL_BLUE, Basis.IDENTITY, 0.0)
	_kit.batch = "crane"
	_kit.ground_shade = false
	for side: float in [-1.0, 1.0]:
		for x: float in [X - 2.1, X + 2.1]:
			_block(Vector3(x - 0.55, QUAY, side * Z - 0.42), Vector3(x + 0.55, QUAY + 5.5, side * Z + 0.42))
			_kit.box(Vector3(x, QUAY + 0.42, side * Z), Vector3(1.1, 0.7, 0.8), NAVY, Basis.IDENTITY, 0.08)
			for wheel: float in [-0.3, 0.3]:
				_kit.tube(Vector3(x + wheel, QUAY + 0.24, side * Z - 0.44), Vector3(x + wheel, QUAY + 0.24, side * Z + 0.44), 0.2, STEEL_BLUE, 10)
			_kit.box(Vector3(x, QUAY + 1.75, side * Z), Vector3(0.95, 2.0, 0.72), CORAL, Basis.IDENTITY, 0.06)
			var knee := Vector3(x, QUAY + 2.7, side * Z)
			_kit.tube(knee, Vector3(lerpf(x, X, 0.45), TOP, side * (Z - 0.7)), 0.36, CORAL, 8, 0.28)
		for t: float in [0.32, 0.66]:
			var at := Vector3(X, lerpf(QUAY + 2.7, TOP, t), side * (Z - 0.7 * t))
			_kit.box(at, Vector3(4.2 * (1.0 - 0.45 * t), 0.3, 0.3), CORAL.darkened(0.12), Basis.IDENTITY, 0.04)
	# Twin box girders with lattice walkways, the longest line in the skyline.
	for x: float in [X - 1.15, X + 1.15]:
		_kit.box(Vector3(x, TOP + 0.4, 0), Vector3(0.55, 1.1, 21.6), CORAL, Basis.IDENTITY, 0.06)
		_kit.box(Vector3(x, TOP + 0.4, 0), Vector3(0.58, 0.16, 21.7), CREAM, Basis.IDENTITY, 0.0)
	for i in 13:
		var z := -10.0 + i * 1.66
		_kit.box(Vector3(X, TOP + 0.86, z), Vector3(2.0, 0.12, 0.16), NAVY_LIGHT, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(X, TOP + 1.35, 1.0), Vector3(2.9, 1.0, 2.2), NAVY, Basis.IDENTITY, 0.08)
	_kit.tube(Vector3(X - 0.9, TOP + 1.95, 1.0), Vector3(X + 0.9, TOP + 1.95, 1.0), 0.42, STEEL_BLUE, 12)
	# Driver's cab hangs under the south end.
	_kit.box(Vector3(X + 1.2, TOP - 1.1, 6.2), Vector3(1.6, 1.7, 1.9), CREAM, Basis.IDENTITY, 0.08)
	_kit.batch = "glow"
	_kit.box(Vector3(X + 1.2, TOP - 1.0, 5.23), Vector3(1.3, 0.8, 0.03), Color("FFD48A"), Basis.IDENTITY, 0.0)
	_kit.box(Vector3(X + 0.38, TOP - 1.0, 6.2), Vector3(0.03, 0.8, 1.5), Color("FFD48A"), Basis.IDENTITY, 0.0)
	for z: float in [-9.8, 9.8]:
		_kit.box(Vector3(X, TOP + 1.05, z), Vector3(0.26, 0.26, 0.26), Color("FF5A48"), Basis.IDENTITY, 0.0)
	_kit.ground_shade = true
	# The load: a new engine block swinging gently above the fore deck side of the house.
	_hook = Node3D.new()
	_hook.position = Vector3(X, TOP + 0.9, 1.0)
	add_child(_hook)
	var load_kit := Kit.new()
	load_kit.ground_shade = false
	for x: float in [-0.35, 0.35]:
		load_kit.tube(Vector3(x, 0, 0), Vector3(x * 0.5, -3.0, 0), 0.03, INK_NAVY, 5, -1.0, false)
	load_kit.box(Vector3(0, -3.2, 0), Vector3(0.75, 0.6, 0.4), CORAL, Basis.IDENTITY, 0.06)
	for x: float in [-0.75, 0.75]:
		load_kit.tube(Vector3(0, -3.5, 0), Vector3(x, -4.3, 0), 0.025, INK_NAVY, 5, -1.0, false)
	load_kit.box(Vector3(0, -4.75, 0), Vector3(2.0, 0.9, 1.0), NAVY_LIGHT, Basis.IDENTITY, 0.08)
	for i in 4:
		load_kit.tube(Vector3(-0.72 + i * 0.48, -4.35, 0), Vector3(-0.72 + i * 0.48, -4.12, 0), 0.17, BRONZE, 10)
	load_kit.commit(_hook, Kit.painted())


## Low cover and working clutter on both quays; nothing blocks a lane narrower than two metres.
func _quay_stores() -> void:
	# Capstan and bollards on the start quay.
	for x: float in [-12.4, -2.0, 13.6, 20.0]:
		_bollard(Vector3(x, QUAY, 7.85))
	for x: float in [-7.6, 1.0, 8.6]:
		_bollard(Vector3(x, QUAY, -7.85))
	# Stacked keel timbers: a waist-high wall between the west door and the start.
	_timbers(Vector3(-11.2, QUAY, 10.2), 0.0)
	_timbers(Vector3(-4.6, QUAY, -11.6), PI * 0.5)
	# Hull plates in a rack on the north quay.
	var rack := Vector3(12.0, QUAY, -12.1)
	_block(rack - Vector3(1.7, 0, 0.6), rack + Vector3(1.7, 1.15, 0.6))
	_kit.batch = "steel"
	_kit.box(rack + Vector3(0, 0.12, 0), Vector3(3.4, 0.24, 1.2), INK_NAVY, Basis.IDENTITY, 0.03)
	for i in 6:
		_kit.box(rack + Vector3(0.04 * (i % 3), 0.34 + i * 0.145, 0), Vector3(3.3 - 0.07 * i, 0.12, 1.14), STEEL_BLUE.darkened(0.06 * (i % 3)) if i != 3 else HULL_RED, Basis.IDENTITY, 0.0)
	# A spare anchor standing against the pump house wall on the north quay.
	var at := Vector3(-20.9, QUAY, -12.2)
	_block(at - Vector3(1.1, 0, 0.9), at + Vector3(0.5, 2.3, 0.9))
	_kit.tube(at + Vector3(-0.3, 0.25, 0), at + Vector3(-0.3, 2.5, 0), 0.16, CREAM, 8)
	_kit.box(at + Vector3(-0.3, 2.1, 0), Vector3(0.2, 0.2, 1.5), CREAM, Basis.IDENTITY, 0.04)
	for side: float in [-1.0, 1.0]:
		_kit.box(at + Vector3(-0.2, 0.42, side * 0.45), Vector3(0.34, 0.3, 1.1), CREAM, Basis(Vector3.RIGHT, side * -0.45), 0.06)
	# Lamp standards at the lamps placed in _lights().
	for spot: Array in [[Vector3(-8.5, QUAY, 14.2), 12.6], [Vector3(-1.0, QUAY, -14.2), -12.6]]:
		var foot: Vector3 = spot[0]
		_kit.batch = "steel"
		_kit.tube(foot, foot + Vector3.UP * 4.1, 0.08, CREAM, 8, 0.06)
		_kit.tube(foot + Vector3.UP * 4.1, Vector3(foot.x, 7.1, spot[1]), 0.05, CREAM, 6)
		_kit.tube(Vector3(foot.x, 6.8, spot[1]), Vector3(foot.x, 7.1, spot[1]), 0.36, NAVY, 12, 0.10)
		_kit.batch = "glow"
		_kit.tube(Vector3(foot.x, 6.74, spot[1]), Vector3(foot.x, 6.8, spot[1]), 0.27, Color("FFE4AE"), 12)


func _bollard(at: Vector3) -> void:
	_solid(at + Vector3.UP * 0.35, Vector3(0.5, 0.7, 0.5), Basis.IDENTITY, self)
	_kit.batch = "steel"
	_kit.tube(at, at + Vector3.UP * 0.55, 0.20, INK_NAVY, 10)
	_kit.tube(at + Vector3.UP * 0.5, at + Vector3.UP * 0.72, 0.30, CREAM, 10, 0.24)


func _timbers(at: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	_solid(at + Vector3.UP * 0.5, Vector3(3.0, 1.0, 1.1), turn, self)
	_kit.batch = "steel"
	for row in 3:
		for i in 3:
			_kit.box(at + turn * Vector3(0.05 * ((i + row) % 3) - 0.05, 0.17 + row * 0.33, (i - 1) * 0.36), Vector3(2.95, 0.31, 0.34), TIMBER.darkened(0.07 * ((i * 2 + row) % 4)), turn, 0.03)
	for x: float in [-1.0, 1.0]:
		_kit.box(at + turn * Vector3(x, 0.5, 0), Vector3(0.10, 1.04, 1.14), NAVY_LIGHT, turn, 0.0)


# --- Way up to the deck -------------------------------------------------------------------

func _bay() -> void:
	pass # The north quay is built with the shell.


## A caged gangway from the start quay to the ship's deck.
func _deck() -> void:
	const NEAR := 6.85
	const FAR := 4.4
	var mid := (NEAR + FAR) * 0.5
	_kit.batch = "steel"
	_kit.ground_shade = false
	# Foot platform level with the quay.
	_block(Vector3(-19.0, 2.7, FAR), Vector3(-16.4, QUAY, LEDGE + 0.1))
	_brick(Vector3(-19.0, 2.7, FAR), Vector3(-16.4, QUAY + 0.012, LEDGE), STEEL_BLUE.darkened(0.25), 0.03)
	_rail_line(Vector3(-18.95, QUAY, FAR), Vector3(-16.5, QUAY, FAR))
	_rail_line(Vector3(-18.95, QUAY, FAR), Vector3(-18.95, QUAY, 6.3))
	# The gangway itself.
	var low := Vector3(-16.4, QUAY, mid)
	var high := Vector3(-7.4, DECK_Y, mid)
	var run := high - low
	var turn := Basis(Vector3.BACK, atan2(run.y, run.x))
	_solid((low + high) * 0.5 - turn.y * 0.12, Vector3(run.length() + 0.1, 0.24, NEAR - FAR), turn, self)
	_kit.box((low + high) * 0.5 - turn.y * 0.12, Vector3(run.length() + 0.1, 0.22, NEAR - FAR), STEEL_BLUE.darkened(0.3), turn, 0.0)
	for i in 17:
		_kit.box(low.lerp(high, (i + 0.5) / 17.0) + turn.y * 0.012, Vector3(0.09, 0.03, 2.1), CREAM.darkened(0.2), turn, 0.0)
	var cage := 2.9
	for z: float in [FAR, NEAR]:
		var middle := (low + high) * 0.5
		middle.z = z
		# Upright sides that follow the slope, so the cage meets the gate squarely.
		var side := PackedVector3Array()
		for end: Vector3 in [low, high]:
			for y: float in [-0.2, cage]:
				for thick: float in [-0.05, 0.05]:
					side.append(Vector3(end.x, end.y + y, z + thick))
		_convex(side)
		_kit.box(middle - turn.y * 0.1, Vector3(run.length() + 0.1, 0.36, 0.12), CORAL, turn, 0.03)
		_kit.box(middle + Vector3.UP * cage, Vector3(run.length() + 0.1, 0.14, 0.14), CORAL, turn, 0.0)
		for i in 7:
			_kit.box(low.lerp(high, i / 6.0) + Vector3(0, 0, z - mid) + Vector3.UP * cage * 0.5, Vector3(0.1, cage, 0.1), NAVY_LIGHT, Basis.IDENTITY, 0.0)
		for i in 6:
			_kit.box(middle + Vector3.UP * (0.42 + i * 0.42), Vector3(run.length(), 0.05, 0.05), STEEL_BLUE, turn, 0.0)
	# Landing bridge across to the ship.
	_block(Vector3(-7.45, DECK_Y - 0.24, 3.2), Vector3(-5.05, DECK_Y, NEAR + 0.05))
	_brick(Vector3(-7.45, DECK_Y - 0.24, 3.2), Vector3(-5.05, DECK_Y + 0.012, NEAR + 0.05), STEEL_BLUE.darkened(0.25), 0.03)
	_rail_line(Vector3(-7.4, DECK_Y, NEAR), Vector3(-5.1, DECK_Y, NEAR))
	_rail_line(Vector3(-5.1, DECK_Y, NEAR), Vector3(-5.1, DECK_Y, 3.35))
	_rail_line(Vector3(-7.4, DECK_Y, FAR), Vector3(-7.4, DECK_Y, 3.35))
	# Trestle legs stand in the south lane.
	_kit.ground_shade = true
	for at: Vector3 in [Vector3(-16.7, 2.7, FAR + 0.15), Vector3(-7.2, DECK_Y - 0.24, FAR + 0.15), Vector3(-7.2, DECK_Y - 0.24, NEAR - 0.1)]:
		_block(Vector3(at.x - 0.17, 0, at.z - 0.17), Vector3(at.x + 0.17, at.y, at.z + 0.17))
		_brick(Vector3(at.x - 0.16, 0, at.z - 0.16), Vector3(at.x + 0.16, at.y, at.z + 0.16), CORAL, 0.03)
	# Gate frame.
	for z: float in [FAR + 0.02, NEAR - 0.02]:
		_block(Vector3(-16.6, QUAY, z - 0.12), Vector3(-16.2, 6.3, z + 0.12))
		_brick(Vector3(-16.62, QUAY, z - 0.14), Vector3(-16.18, 6.3, z + 0.14), NAVY_LIGHT)
	_block(Vector3(-16.6, 5.82, FAR), Vector3(-16.2, 6.5, NEAR))
	_brick(Vector3(-16.68, 5.84, FAR - 0.14), Vector3(-16.12, 6.55, NEAR + 0.14), NAVY_LIGHT)
	_chevrons(Vector3(-16.7, 6.2, mid), Vector3(0, 0, 1), 2.3)
	_way_board(Vector3(-16.4, 6.5, mid), "SHIP'S DECK", 90.0)


# --- Shop, shutters and entrances --------------------------------------------------------

## A chandlery built from an upturned boat.
func _supply() -> void:
	var at := supply_at
	_block(at + Vector3(-2.1, 0, -0.55), at + Vector3(2.1, 1.05, 0.1))
	_block(at + Vector3(-2.3, 0, 0.1), at + Vector3(2.3, 3.4, 1.2))
	_kit.batch = "stores"
	_kit.ground_shade = false
	_brick(at + Vector3(-2.05, 0, -0.42), at + Vector3(2.05, 0.96, 0.1), TIMBER, 0.04)
	for i in 9:
		_brick(at + Vector3(-1.98 + i * 0.45, 0.06, -0.46), at + Vector3(-1.62 + i * 0.45, 0.9, -0.40), TIMBER.darkened(0.08 * (i % 2)), 0.0)
	_brick(at + Vector3(-2.15, 0.96, -0.56), at + Vector3(2.15, 1.05, 0.12), CREAM, 0.03)
	_brick(at + Vector3(-2.2, 0, 0.6), at + Vector3(2.2, 3.0, 1.2), NAVY, 0.0)
	for x: float in [-2.2, 2.2]:
		_brick(at + Vector3(x - 0.12, 0, -0.3), at + Vector3(x + 0.12, 2.7, 1.2), TIMBER_DARK, 0.04)
	for row in 3:
		_brick(at + Vector3(-2.1, 1.22 + row * 0.52, 0.2), at + Vector3(2.1, 1.27 + row * 0.52, 0.62), TIMBER_DARK, 0.0)
		for i in 8:
			var spot := at + Vector3(-1.75 + i * 0.5, 1.27 + row * 0.52, 0.4)
			var tint: Color = [CORAL, CREAM, STEEL_BLUE, BRONZE, HULL_RED][(i * 3 + row * 2) % 5]
			if (i + row) % 3:
				_kit.box(spot + Vector3.UP * 0.15, Vector3(0.36, 0.3, 0.3), tint, Basis.IDENTITY, 0.03)
			else:
				_kit.tube(spot, spot + Vector3.UP * 0.33, 0.14, tint, 10)
	# Boat hull for a roof: ribs from stem to stem, planked in bands.
	var rings: Array[PackedVector3Array] = []
	for i in 9:
		var t := i / 8.0 * 2.0 - 1.0
		var wide := 1.35 * (1.0 - pow(absf(t), 2.6)) + 0.04
		var tall := 1.15 * (1.0 - 0.35 * t * t)
		var ring := PackedVector3Array()
		for k in 9:
			var way := PI * k / 8.0
			ring.append(at + Vector3(t * 3.1, 2.65 + sin(way) * tall + 0.35 * t * t, 0.25 - cos(way) * wide))
		rings.append(ring)
	for i in 8:
		_kit.skin(rings[i], rings[i + 1], at + Vector3((i - 3.5) * 0.78, 2.6, 0.25), [CREAM, CORAL, CORAL, CORAL.lightened(0.05), CORAL.lightened(0.05), CORAL, CORAL, CREAM])
	_kit.tube(at + Vector3(-2.9, 3.86, 0.25), at + Vector3(2.9, 3.86, 0.25), 0.08, TIMBER_DARK, 6)
	_brick(at + Vector3(-1.75, 2.2, -0.62), at + Vector3(1.75, 2.86, -0.5), INK_NAVY, 0.03)
	_kit.ground_shade = true
	_sign("SUPPLIES", at + Vector3(0, 2.54, -0.64), 180.0, 96, AMBER)


func _opening(at: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	var back := -0.62
	_kit.batch = "ports"
	_kit.ground_shade = false
	_box(at + turn * Vector3(0, 1.22, back), Vector3(1.86, 2.44, 0.05), Color("050A10"), false, true).basis = turn
	if at.y < 1.0:
		# Drain culvert: granite ring and bars forced apart.
		for side: float in [-1.0, 1.0]:
			_kit.box(at + turn * Vector3(side * 1.1, 1.25, back + 0.1), Vector3(0.36, 2.5, 0.34), STONE_PALE, turn, 0.06)
		_kit.box(at + turn * Vector3(0, 2.55, back + 0.1), Vector3(2.6, 0.32, 0.36), STONE_PALE, turn, 0.06)
		for bar: Array in [[-0.72, -0.60], [-0.45, -0.62], [0.52, 0.70], [0.78, 0.80]]:
			_kit.tube(at + turn * Vector3(bar[0], 2.4, back + 0.14), at + turn * Vector3(bar[1], 0.05, back + 0.2), 0.045, HULL_RED.darkened(0.3), 6)
	elif at.y < 5.0:
		# Shed door, torn off its track.
		for side: float in [-1.0, 1.0]:
			_kit.box(at + turn * Vector3(side * 1.06, 1.25, back + 0.08), Vector3(0.24, 2.5, 0.22), CORAL, turn, 0.04)
		_kit.box(at + turn * Vector3(0, 2.6, back + 0.1), Vector3(2.9, 0.26, 0.3), CORAL, turn, 0.04)
		_kit.box(at + turn * Vector3(1.5, 1.2, back + 0.14), Vector3(0.95, 2.3, 0.08), STEEL_BLUE, turn * Basis(Vector3.BACK, 0.09), 0.03)
		for i in 3:
			_kit.box(at + turn * Vector3(1.5, 0.5 + i * 0.7, back + 0.19), Vector3(0.9, 0.08, 0.04), STEEL_BLUE.darkened(0.25), turn * Basis(Vector3.BACK, 0.09), 0.0)
	else:
		# Ship's door swung open on its hinges.
		for side: float in [-1.0, 1.0]:
			_kit.box(at + turn * Vector3(side * 1.02, 1.22, back + 0.06), Vector3(0.18, 2.44, 0.16), NAVY_LIGHT, turn, 0.04)
		_kit.box(at + turn * Vector3(0, 2.5, back + 0.06), Vector3(2.22, 0.18, 0.16), NAVY_LIGHT, turn, 0.04)
		_kit.batch = "glow"
		_kit.box(at + turn * Vector3(0, 2.72, back + 0.02), Vector3(0.5, 0.14, 0.12), CORAL, turn, 0.0)
	_kit.ground_shade = true


func _shutter(at: Vector3, index: int) -> Node3D:
	var door: Dictionary = doors[index]
	var root := Node3D.new()
	root.position = at
	add_child(root)
	_solid(Vector3(0, 1.4, 0), Vector3(0.22, 2.8, 2.5), Basis.IDENTITY, root)
	var panel := Kit.new()
	panel.ground_shade = false
	for i in 5:
		panel.box(Vector3(0, 1.4, -0.98 + i * 0.49), Vector3(0.16, 2.78, 0.46), STEEL_BLUE.darkened(0.08 * (i % 2)), Basis.IDENTITY, 0.04)
	for y: float in [0.25, 2.5]:
		panel.box(Vector3(0, y, 0), Vector3(0.22, 0.2, 2.42), CORAL, Basis.IDENTITY, 0.03)
	panel.box(Vector3(0, 1.6, 0), Vector3(0.24, 0.92, 2.2), INK_NAVY, Basis.IDENTITY, 0.03)
	panel.commit(root, Kit.painted())
	for face: float in [-1.0, 1.0]:
		_sign(String(door["name"]), Vector3(face * 0.135, 1.8, 0), face * 90.0, 50, Color.WHITE, root)
		_sign("%d POINTS" % door["cost"], Vector3(face * 0.135, 1.42, 0), face * 90.0, 46, CYAN, root)
	return root


# --- Harbour beyond the walls -----------------------------------------------------------

func _harbour() -> void:
	var sea := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1500, 1500)
	sea.mesh = plane
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/moon_sea.gdshader")
	look.set_shader_parameter("moon_way", Vector2(MOON.x, MOON.z))
	sea.material_override = look
	sea.position = Vector3(0, -1.4, 0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	_kit.batch = "far"
	_kit.ground_shade = false
	# The yard stands on a stone mole; more sheds fill the land side.
	# It is built in four pieces round the basin, so nothing covers the drained floor.
	for part: Array in [[Vector3(-60, -4, 15.4), Vector3(23.6, 2.6, 60)], [Vector3(-60, -4, -15.4), Vector3(-23.4, 2.6, 15.4)], [Vector3(-23.4, -4, -15.4), Vector3(23.6, 2.6, -14.9)], [Vector3(22.6, -4, -14.9), Vector3(23.6, 2.6, 15.4)]]:
		_brick(part[0], part[1], STONE_WET.darkened(0.3), 0.0)
	for shed: Array in [[-47, 24, 15, 10], [-32, 40, 18, 12], [-8, 42, 16, 9], [12, 38, 14, 11], [-46, -2, 13, 9]]:
		var x: float = shed[0]
		var z: float = shed[1]
		var w: float = shed[2]
		var h: float = shed[3]
		_brick(Vector3(x - w * 0.5, 2.6, z - 7), Vector3(x + w * 0.5, h, z + 7), NAVY.darkened(0.1), 0.0)
		_kit.quad(Vector3(x - w * 0.5, h, z - 7.3), Vector3(x + w * 0.5, h, z - 7.3), Vector3(x + w * 0.5, h + 3.2, z), Vector3(x - w * 0.5, h + 3.2, z), Vector3(0, 1, -1), STEEL_BLUE.darkened(0.5))
		_kit.quad(Vector3(x - w * 0.5, h, z + 7.3), Vector3(x + w * 0.5, h, z + 7.3), Vector3(x + w * 0.5, h + 3.2, z), Vector3(x - w * 0.5, h + 3.2, z), Vector3(0, 1, 1), STEEL_BLUE.darkened(0.55))
		for side: float in [-1.0, 1.0]:
			_kit._tri(Vector3(x + side * w * 0.5, h, z - 7), Vector3(x + side * w * 0.5, h, z + 7), Vector3(x + side * w * 0.5, h + 3.2, z), Vector3(side, 0, 0), NAVY)
	# Cranes and moored ships across the water.
	for spot: Array in [[Vector3(-38, 0, -74), 26.0, 0.5], [Vector3(-6, 0, -92), 31.0, -0.6], [Vector3(38, 0, -84), 24.0, 0.3], [Vector3(86, 0, -46), 28.0, -0.4]]:
		var foot: Vector3 = spot[0]
		var tall: float = spot[1]
		var way := Basis(Vector3.UP, spot[2])
		_brick(foot + Vector3(-11, -3, -7), foot + Vector3(11, 1.6, 7), NAVY.darkened(0.2), 0.0)
		_kit.lattice(foot + Vector3(0, 1.6, 0), foot + Vector3(0, tall, 0), 3.0, 2.0, 0.22, NAVY_LIGHT)
		_kit.lattice(foot + way * Vector3(-7, tall, 0), foot + way * Vector3(22, tall + 5.0, 0), 1.9, 0.8, 0.18, NAVY_LIGHT)
		_kit.box(foot + way * Vector3(-6, tall - 0.6, 0), Vector3(4, 2.6, 2.6), NAVY, way, 0.0)
		_kit.batch = "glow"
		_kit.box(foot + way * Vector3(22, tall + 5.6, 0), Vector3.ONE * 0.6, Color("FF5A48"), way, 0.0)
		_kit.batch = "far"
	for spot: Array in [[Vector3(-22, -1.4, -52), 30.0, 0.1], [Vector3(30, -1.4, -58), 24.0, -0.2], [Vector3(74, -1.4, -6), 34.0, 1.2]]:
		_moored(spot[0], spot[1], spot[2])
	# Breakwater and lighthouse out past the sea gate.
	for i in 16:
		_kit.box(Vector3(96 + sin(i * 2.3) * 1.5, -0.6, 22 + i * 6.0), Vector3(7, 3.6, 7), STONE_WET.darkened(0.25 + 0.05 * (i % 3)), Basis(Vector3.UP, i * 0.7), 0.4)
	var light := Vector3(95, 0, 16)
	_kit.tube(light + Vector3.UP * -2.0, light + Vector3.UP * 2.4, 5.0, STONE_WET, 10, 4.2)
	for i in 5:
		_kit.tube(light + Vector3.UP * (2.4 + i * 3.0), light + Vector3.UP * (5.4 + i * 3.0), 2.1 - i * 0.2, CORAL if i % 2 else CREAM, 12, 1.9 - i * 0.2)
	_kit.tube(light + Vector3.UP * 17.4, light + Vector3.UP * 17.9, 1.9, NAVY, 12)
	_kit.tube(light + Vector3.UP * 19.9, light + Vector3.UP * 21.4, 1.4, NAVY, 12, 0.1)
	_kit.batch = "glow"
	_kit.tube(light + Vector3.UP * 17.9, light + Vector3.UP * 19.9, 0.9, Color("FFE9B0"), 10)
	_beacon = _box(light + Vector3.UP * 18.9, Vector3(3.2, 1.7, 3.2), Color("FFF3C8"), false, true)
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Low hills with a scatter of town lights.
	_kit.batch = "far"
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for i in 15:
		var way := TAU * i / 15.0
		var at := Vector3(cos(way), 0, sin(way)) * 330.0
		if at.normalized().dot(Vector3(MOON.x, 0, MOON.z).normalized()) > 0.86:
			continue
		_kit.tube(at + Vector3.UP * -6.0, at + Vector3.UP * dice.randf_range(20.0, 42.0), dice.randf_range(80.0, 110.0), Color("1C4656"), 9, 22.0)
	_kit.batch = "glow"
	for i in 90:
		var way := dice.randf_range(PI * 0.75, PI * 1.85)
		_kit.box(Vector3(cos(way) * 226.0, dice.randf_range(0.5, 9.0), sin(way) * 226.0), Vector3.ONE * dice.randf_range(0.5, 0.9), Color("FFC36A") if i % 4 else CYAN, Basis.IDENTITY, 0.0)
	_kit.ground_shade = true


func _moored(at: Vector3, length: float, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	_kit.batch = "far"
	_kit.box(at + turn * Vector3(0, 2.0, 0), Vector3(length, 4.6, 6.4), NAVY, turn, 0.9)
	_kit.box(at + turn * Vector3(0, 0.4, 0), Vector3(length + 0.1, 0.9, 6.5), HULL_RED.darkened(0.3), turn, 0.0)
	_kit.box(at + turn * Vector3(length * 0.33, 6.6, 0), Vector3(length * 0.2, 4.8, 5.2), CREAM.darkened(0.35), turn, 0.1)
	_kit.tube(at + turn * Vector3(length * 0.40, 8.0, 0), at + turn * Vector3(length * 0.40, 12.0, 0), 1.0, CORAL.darkened(0.2), 10)
	_kit.tube(at + turn * Vector3(-length * 0.2, 4.0, 0), at + turn * Vector3(-length * 0.2, 12.5, 0), 0.2, NAVY_LIGHT, 6)
	_kit.batch = "glow"
	for i in 5:
		for side: float in [-1.0, 1.0]:
			_kit.box(at + turn * Vector3(length * (0.25 + i * 0.04), 7.2, side * 2.65), Vector3(0.7, 0.6, 0.04), Color("FFC36A"), turn, 0.0)
	_kit.batch = "far"
