extends "res://scripts/team_site.gd"
## Foundry: the casting hall of an old ironworks at night. A blast furnace fills the west
## side, and a channel of molten iron runs from it across the middle of the hall into a row
## of moulds. Two plate bridges and an upper gallery cross it. Firelight from below, soot above.
## Both ends mirror each other.

const SOOT := Color("2A2529")
const SOOT_LIT := Color("3A3236")
const BRICK := Color("5E3A34")
const BRICK_LIT := Color("71463B")
const PAVE := Color("4B4347")
const PAVE_B := Color("544A4C")
const SAND := Color("7A5A41")
const SAND_DARK := Color("634733")
const IRON := Color("474B57")
const IRON_LIT := Color("5D6270")
const IRON_DARK := Color("2D303A")
const RUST := Color("8C4B2E")
const RUST_LIT := Color("A9603A")
const PLATE := Color("666875")
const HAZARD := Color("DDA032")
const HOT := Color("FF8A2B")
const WHITE_HOT := Color("FFD27A")
const EMBER := Color("D8431C")
const CRUST := Color("6B2417")
const GLASS := Color("7C3A2A")
const PIPE := Color("3F6466")

const WEST := -17.0
const EAST := 16.5
const END := 20.0
const TALL := 11.0
const DECK := 3.0
const RUN_Z := 1.15          # half width of the iron channel
const FURNACE := Vector3(-14.6, 0, 0)
const BRIDGES := [-6.6, 3.2]
const BRIDGE_HALF := 1.35
const RUNNER_W := -10.6
const RUNNER_E := 9.2
const GALLERY_X := 13.4
const GALLERY_HALF := 1.5
const STAIR_FOOT := 12.4
const STAIR_HEAD := 7.4


func _init() -> void:
	map_id = "foundry"
	var blue := [Vector3(-4.6, 0, 17.4), Vector3(-2.0, 0, 18.1), Vector3(3.2, 0, 18.1), Vector3(5.4, 0, 17.4)]
	spawns = [blue, blue.map(_across)]
	zones = [Vector3(-6.6, 0.12, 0), Vector3(3.2, 0.12, 0), Vector3(12.6, 0, 0)]
	hills = [Vector3(3.2, 0.12, 0), Vector3(-6.6, 0.12, 0), Vector3(GALLERY_X, DECK, 0), Vector3(10.9, 0, 0)]
	sites = [Vector3(-6.6, 0.12, 0), Vector3(12.0, 0, 0)]
	flags = [Vector3(-0.4, 0, 17.8), Vector3(-0.4, 0, -17.8)]
	var half := {
		"yard": Vector3(0.6, 0, 16.4), "yard_w": Vector3(-8.2, 0, 16.0), "yard_e": Vector3(8.3, 0, 16.0),
		"gate_w": Vector3(-6.6, 0, 11.8), "gate_m": Vector3(1.0, 0, 12.0),
		"hearth": Vector3(-11.8, 0, 9.4), "cast_w": Vector3(-6.6, 0, 6.2), "cast_m": Vector3(-1.6, 0, 7.4), "cast_e": Vector3(3.2, 0, 5.4),
		"lane": Vector3(11.2, 0, 12.5), "lane_in": Vector3(11.2, 0, 5.4),
		"st_foot": Vector3(GALLERY_X, 0, 13.6), "st_low": Vector3(GALLERY_X, 0.6, 11.4), "st_mid": Vector3(GALLERY_X, DECK * 0.5, 9.9), "st_top": Vector3(GALLERY_X, DECK, 6.4),
		"bin": Vector3(11.0, 0, 3.0),
	}
	for key: String in half:
		places["s_" + key] = half[key]
		places["n_" + key] = _across(half[key])
	places["bridge_w"] = Vector3(-6.6, 0.12, 0)
	places["bridge_e"] = Vector3(3.2, 0.12, 0)
	places["under"] = Vector3(11.4, 0, 0)
	places["gallery"] = Vector3(GALLERY_X, DECK, 0)
	for side: String in ["s_", "n_"]:
		for pair: Array in [
			["yard", "yard_w"], ["yard", "yard_e"], ["yard", "gate_m"], ["yard_w", "gate_w"], ["yard_e", "lane"], ["yard_e", "st_foot"],
			["gate_w", "gate_m"], ["gate_w", "hearth"], ["gate_w", "cast_w"], ["gate_m", "cast_m"], ["gate_m", "lane"],
			["hearth", "cast_w"], ["cast_w", "cast_m"], ["cast_m", "cast_e"], ["cast_e", "lane_in"], ["lane", "lane_in"], ["lane_in", "bin"],
			["st_foot", "st_low"], ["st_low", "st_mid"], ["st_mid", "st_top"],
		]:
			links.append([side + pair[0], side + pair[1]])
		links.append_array([[side + "cast_w", "bridge_w"], [side + "cast_e", "bridge_e"], [side + "bin", "under"], [side + "st_top", "gallery"]])
	var west := [Vector3(-6.6, 0, 11.8), Vector3(-6.6, 0.12, 0), Vector3(-6.6, 0, -11.8)]
	var east := [Vector3(11.2, 0, 12.5), Vector3(11.4, 0, 0), Vector3(11.2, 0, -12.5)]
	lanes = [west, east, east.map(_across), west.map(_across)]
	holds = [Vector3(-1.6, 0, 8.0), Vector3(-1.6, 0, -8.0)]


static func _across(at: Vector3) -> Vector3:
	return Vector3(at.x, at.y, -at.z)


func _light() -> void:
	_air(Color("1A1216"), Color("C9A9A6"), 0.56, Color("7A3521"), 0.010)
	# One cold shaft of moonlight from the roof lantern against all the fire below.
	var sun := _sun(Vector3(0.52, 0.80, 0.30), Color("BFD0F2"), 0.46, 52.0)
	sun.shadow_opacity = 0.82


func _build() -> void:
	_ground()
	_walls()
	_roof()
	_furnace()
	_iron_run()
	for s: float in [1.0, -1.0]:
		_yard(s)
		_moulds(s)
		_stair(s)
		_lane_side(s)
		_west_side(s)
	_gallery()
	_crane()
	for spot: Array in [
		[Vector3(-10.4, 1.4, 0), HOT, 3.4, 9.0], [Vector3(-1.6, 1.0, 0), HOT, 2.6, 7.5], [Vector3(7.4, 1.1, 0), HOT, 2.8, 8.0],
		[Vector3(-4.6, 4.6, 14.2), WHITE_HOT, 1.6, 9.0], [Vector3(-4.6, 4.6, -14.2), WHITE_HOT, 1.6, 9.0],
		[Vector3(9.6, 4.4, 10.4), WHITE_HOT, 1.5, 8.0], [Vector3(9.6, 4.4, -10.4), WHITE_HOT, 1.5, 8.0],
	]:
		_lamp(spot[0], spot[1], spot[2], spot[3])


func _dress(made: Dictionary) -> void:
	if made.has("iron"):
		var melt := ShaderMaterial.new()
		melt.shader = load("res://shaders/molten_iron.gdshader")
		made["iron"].material_override = melt
		made["iron"].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Ground -----------------------------------------------------------------------------------

func _ground() -> void:
	_block(Vector3(WEST - 1, -2, -END - 1), Vector3(EAST + 1, 0, END + 1))
	_kit.batch = "floor"
	_kit.ground_shade = false
	_flat(WEST, -END, EAST, END, 0, PAVE)
	# Cast floor plates with worn edges.
	for ix in 13:
		for iz in 16:
			if (ix * 7 + iz * 5) % 3 == 0:
				var x := WEST + ix * 2.58
				var z := -END + iz * 2.5
				_flat(x + 0.05, z + 0.05, x + 2.53, z + 2.45, 0.006, PAVE_B)
				for c: Vector2 in [Vector2(0.2, 0.2), Vector2(2.38, 0.2), Vector2(0.2, 2.3), Vector2(2.38, 2.3)]:
					_flat(x + c.x - 0.05, z + c.y - 0.05, x + c.x + 0.05, z + c.y + 0.05, 0.010, IRON_LIT)
	# The casting beds are damp moulding sand.
	for s: float in [1.0, -1.0]:
		_kit.plate(_order(PackedVector2Array([Vector2(-10.4, s * 1.7), Vector2(7.0, s * 1.7), Vector2(7.0, s * 8.9), Vector2(-9.0, s * 8.9)])), 0, 0.012, SAND, false)
		for i in 9:
			var dice := RandomNumberGenerator.new()
			dice.seed = 90 + i
			_kit.blob(Vector3(dice.randf_range(-8.5, 5.5), 0.016 + i * 0.0006, s * dice.randf_range(2.8, 8.0)), Vector2(dice.randf_range(0.6, 1.6), dice.randf_range(0.4, 0.9)), 70 + i, SAND_DARK)
	# Charge-car rails up the east lane.
	for x: float in [8.7, 10.1]:
		_flat(x - 0.09, -END, x + 0.09, END, 0.014, IRON_DARK)
		_flat(x - 0.035, -END, x + 0.035, END, 0.022, PLATE)
	for s: float in [1.0, -1.0]:
		for x: float in [-7.4, 6.6]:
			_flat(x - 0.07, s * 13.0, x + 0.07, s * 19.0, 0.012, HAZARD)
	_kit.ground_shade = true


static func _order(points: PackedVector2Array) -> PackedVector2Array:
	return points


# --- Shell -------------------------------------------------------------------------------------

func _brick_wall(a: Vector3, b: Vector3, inward: Vector3, tall: float) -> void:
	var mid := (a + b) * 0.5
	var long := a.distance_to(b)
	var turn := Basis(inward.cross(Vector3.UP) * -1.0, Vector3.UP, inward)
	_kit.batch = "main"
	_kit.quad(a, b, b + Vector3.UP * tall, a + Vector3.UP * tall, inward, BRICK)
	_kit.box(mid + inward * 0.10 + Vector3.UP * 0.45, Vector3(long, 0.9, 0.2), SOOT_LIT, turn, 0.0)
	_kit.box(mid + inward * 0.12 + Vector3.UP * 0.94, Vector3(long, 0.12, 0.26), IRON, turn, 0.0)
	var dice := RandomNumberGenerator.new()
	dice.seed = int(a.x * 13 + a.z * 7 + b.z)
	for i in int(long * 2.6):
		var at := a.lerp(b, dice.randf()) + Vector3.UP * (1.2 + 0.24 * dice.randi_range(0, int((tall - 1.6) / 0.24)))
		_kit.box(at + inward * 0.012, Vector3(0.46, 0.17, 0.03), BRICK_LIT if dice.randf() < 0.6 else BRICK.darkened(0.22), turn, 0.0)


func _walls() -> void:
	_block(Vector3(WEST - 1, 0, -END - 1), Vector3(WEST, TALL, END + 1))
	_block(Vector3(EAST, 0, -END - 1), Vector3(EAST + 1, TALL, END + 1))
	_brick_wall(Vector3(WEST, 0, -END), Vector3(WEST, 0, END), Vector3.RIGHT, 7.6)
	_brick_wall(Vector3(EAST, 0, -END), Vector3(EAST, 0, END), Vector3.LEFT, 7.6)
	for s: float in [1.0, -1.0]:
		_block(Vector3(WEST - 1, 0, s * END), Vector3(EAST + 1, TALL + 4, s * (END + 1)))
		_brick_wall(Vector3(WEST, 0, s * END), Vector3(EAST, 0, s * END), Vector3(0, 0, -s), 7.6)
		_kit.batch = "main"
		# The gable above the brickwork.
		_kit.quad(Vector3(WEST, 7.6, s * END), Vector3(EAST, 7.6, s * END), Vector3(EAST, 9.0, s * END), Vector3(WEST, 9.0, s * END), Vector3(0, 0, -s), SOOT_LIT)
		_kit._tri(Vector3(WEST, 9.0, s * END), Vector3(EAST, 9.0, s * END), Vector3((WEST + EAST) * 0.5, 13.6, s * END), Vector3(0, 0, -s), SOOT_LIT)
		# Three tall windows with the night glow of the town behind.
		for x: float in [-9.6, -0.25, 9.1]:
			_window(Vector3(x, 4.9, s * (END - 0.05)), Vector3(0, 0, -s), 2.3, 3.6)
	for side: Array in [[WEST, 1.0], [EAST, -1.0]]:
		for i in 7:
			var z := -16.8 + i * 5.6
			_buttress(Vector3(side[0], 0, z), side[1])
			if i < 6 and not (side[0] == WEST and absf(z + 2.8) < 6.0):
				_window(Vector3(side[0] + side[1] * 0.05, 4.9, z + 2.8), Vector3(side[1], 0, 0), 1.8, 3.2)


func _window(at: Vector3, inward: Vector3, wide: float, high: float) -> void:
	var turn := Basis(inward.cross(Vector3.UP) * -1.0, Vector3.UP, inward)
	_kit.batch = "main"
	_kit.box(at, Vector3(wide + 0.4, high + 0.4, 0.14), SOOT, turn, 0.0)
	_kit.batch = "glow"
	for r in 5:
		for c in 3:
			var tint := GLASS.lerp(Color("B5612F"), 0.12 * r).lerp(SOOT, 0.55 if (r * 3 + c * 5 + int(at.z * 3.0 + at.x)) % 7 == 0 else 0.0)
			_kit.box(at + turn * Vector3((c - 1) * wide / 3.0, (2 - r) * high / 5.0, 0.08), Vector3(wide / 3.0 - 0.09, high / 5.0 - 0.09, 0.03), tint, turn, 0.0)
	_kit.batch = "main"
	_kit.box(at + turn * Vector3(0, -high * 0.5 - 0.26, 0.12), Vector3(wide + 0.8, 0.2, 0.4), IRON, turn, 0.0)


func _buttress(at: Vector3, way: float) -> void:
	_block(at + Vector3(-0.1 * way, 0, -0.4), at + Vector3(way * 0.7, 8.8, 0.4))
	_kit.batch = "main"
	_kit.box(at + Vector3(way * 0.32, 0.6, 0), Vector3(0.80, 1.2, 0.96), SOOT_LIT, Basis.IDENTITY, 0.05)
	_kit.box(at + Vector3(way * 0.30, 4.9, 0), Vector3(0.20, 7.6, 0.62), IRON, Basis.IDENTITY, 0.0)
	for e: float in [-0.32, 0.32]:
		_kit.box(at + Vector3(way * 0.34, 4.9, e), Vector3(0.60, 7.6, 0.10), IRON_LIT, Basis.IDENTITY, 0.0)
	for k in 5:
		_kit.box(at + Vector3(way * 0.64, 2.0 + k * 1.5, 0), Vector3(0.06, 0.12, 0.72), IRON_DARK, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(way * 0.55, 8.75, 0), Vector3(1.1, 0.3, 0.9), IRON_DARK, Basis.IDENTITY, 0.0)


func _roof() -> void:
	var mid := (WEST + EAST) * 0.5
	var half := (EAST - WEST) * 0.5
	_kit.ground_shade = false
	_block(Vector3(WEST, 9.0, -END), Vector3(EAST, 9.4, END)) # shots stop at the truss line
	for e: float in [-1.0, 1.0]:
		var eave := Vector3(mid + e * half, 9.0, 0)
		var lip := Vector3(mid + e * 2.8, 12.6, 0)
		_kit.batch = "far"
		for i in 16:
			var z0 := -END + i * END / 8.0
			_kit.quad(eave + Vector3(0, 0, z0), lip + Vector3(0, 0, z0), lip + Vector3(0, 0, z0 + END / 8.0), eave + Vector3(0, 0, z0 + END / 8.0), Vector3(-e, -2, 0), SOOT if i % 2 else SOOT.lightened(0.035))
	# The lantern along the ridge lets the moon in.
	_kit.batch = "glow"
	for i in 12:
		_kit.box(Vector3(mid, 12.9, -18.3 + i * 3.33), Vector3(5.2, 0.05, 2.9), Color("5C6C93") if i % 3 else Color("7386B0"), Basis.IDENTITY, 0.0)
	_kit.batch = "far"
	for i in 13:
		_kit.box(Vector3(mid, 12.8, -END + i * 3.33), Vector3(5.8, 0.16, 0.26), IRON_DARK, Basis.IDENTITY, 0.0)
	# Riveted trusses.
	for i in 7:
		var z := -16.8 + i * 5.6
		var low := 8.9
		_kit.box(Vector3(mid, low, z), Vector3(half * 2, 0.24, 0.24), IRON, Basis.IDENTITY, 0.0)
		for e: float in [-1.0, 1.0]:
			_kit.tube(Vector3(mid + e * half, low, z), Vector3(mid + e * 2.6, 12.5, z), 0.15, IRON, 4, -1.0, false)
			for k in 4:
				var t := (k + 1) / 5.0
				var foot := Vector3(mid + e * lerpf(half, 2.6, t), low, z)
				var top := Vector3(foot.x, lerpf(low, 12.5, t), z)
				_kit.tube(foot, top, 0.08, IRON_LIT, 4, -1.0, false)
				_kit.tube(foot, Vector3(mid + e * lerpf(half, 2.6, t + 0.2), lerpf(low, 12.5, t + 0.2), z), 0.06, IRON_LIT, 4, -1.0, false)
	_kit.ground_shade = true


# --- The furnace -----------------------------------------------------------------------------------

func _furnace() -> void:
	var at := FURNACE
	# Solid as stacked drums; nobody walks behind it.
	_pillar(at, 3.5, 9.4)
	_block(Vector3(WEST, 0, -3.0), Vector3(at.x, 9.4, 3.0))
	_kit.batch = "main"
	_kit.tube(at, at + Vector3.UP * 0.7, 3.55, SOOT_LIT, 20)
	_kit.tube(at + Vector3.UP * 0.7, at + Vector3.UP * 3.1, 3.05, BRICK, 20, 3.05, false)
	_kit.tube(at + Vector3.UP * 3.1, at + Vector3.UP * 4.4, 3.05, RUST, 20, 3.45, false)
	_kit.tube(at + Vector3.UP * 4.4, at + Vector3.UP * 9.6, 3.45, RUST, 20, 2.3, false)
	_kit.tube(at + Vector3.UP * 9.6, at + Vector3.UP * 12.4, 1.5, IRON, 14, 1.3, false)
	for ring: Array in [[1.4, 3.14], [2.7, 3.14], [4.4, 3.56], [6.0, 3.20], [7.6, 2.84], [9.2, 2.48]]:
		_kit.tube(at + Vector3.UP * (ring[0] - 0.13), at + Vector3.UP * (ring[0] + 0.13), ring[1], IRON_DARK, 20)
		for i in 20:
			var way := Vector3(cos(TAU * i / 20.0), 0, sin(TAU * i / 20.0))
			_kit.box(at + way * (ring[1] + 0.02) + Vector3.UP * ring[0], Vector3(0.11, 0.11, 0.11), IRON_LIT, Basis(Vector3.UP, -TAU * i / 20.0), 0.0)
	# The fat ring main and its blast pipes.
	for i in 20:
		var a := TAU * i / 20.0
		var b := TAU * (i + 1) / 20.0
		_kit.tube(at + Vector3(cos(a) * 3.95, 3.6, sin(a) * 3.95), at + Vector3(cos(b) * 3.95, 3.6, sin(b) * 3.95), 0.34, PIPE, 9, -1.0, false)
	for i in 9:
		var a := -1.35 + i * 0.3375
		if absf(a) < 0.3:
			continue
		var way := Vector3(cos(a), 0, sin(a))
		_kit.tube(at + way * 3.95 + Vector3.UP * 3.4, at + way * 3.9 + Vector3.UP * 2.2, 0.14, PIPE, 8)
		_kit.tube(at + way * 3.9 + Vector3.UP * 2.2, at + way * 3.0 + Vector3.UP * 1.95, 0.14, PIPE, 8)
		_kit.batch = "glow"
		_kit.box(at + way * 3.10 + Vector3.UP * 1.75, Vector3(0.10, 0.34, 0.34), WHITE_HOT, Basis(Vector3.UP, -a), 0.0)
		_kit.batch = "main"
	# The tap hole: an arched mouth, white hot, where the iron starts its run.
	_kit.box(Vector3(-11.55, 1.05, 0), Vector3(0.7, 2.1, 3.0), SOOT, Basis.IDENTITY, 0.08)
	_kit.box(Vector3(-11.5, 2.2, 0), Vector3(0.9, 0.36, 3.3), IRON_LIT, Basis.IDENTITY, 0.05)
	_kit.batch = "glow"
	_kit.box(Vector3(-11.17, 0.95, 0), Vector3(0.05, 1.3, 1.7), HOT, Basis.IDENTITY, 0.0)
	_kit.box(Vector3(-11.14, 0.80, 0), Vector3(0.05, 1.0, 1.15), WHITE_HOT, Basis.IDENTITY, 0.0)
	# A big flue leans from the throat to the west wall.
	_kit.batch = "main"
	_kit.ground_shade = false
	_kit.tube(at + Vector3(0.6, 8.2, 0), Vector3(-6.0, 10.6, 0), 0.75, IRON, 12)
	_kit.tube(Vector3(-6.0, 10.6, 0), Vector3(-6.0, 12.8, 0), 0.75, IRON, 12)
	for t: float in [0.25, 0.5, 0.75]:
		var p := (at + Vector3(0.6, 8.2, 0)).lerp(Vector3(-6.0, 10.6, 0), t)
		var way := (Vector3(-6.0, 10.6, 0) - at - Vector3(0.6, 8.2, 0)).normalized()
		_kit.tube(p - way * 0.1, p + way * 0.1, 0.86, IRON_DARK, 12)
	_kit.ground_shade = true
	_words("No. 9", Vector3(-11.22, 5.6, 0), 90.0, 260, WHITE_HOT.darkened(0.12))


# --- Molten iron ---------------------------------------------------------------------------------------

func _iron_run() -> void:
	# Kerbs hold the channel. It is walled by a low invisible lip, so nobody can stand in it.
	var gaps := [[RUNNER_W, BRIDGES[0] - BRIDGE_HALF], [BRIDGES[0] + BRIDGE_HALF, BRIDGES[1] - BRIDGE_HALF], [BRIDGES[1] + BRIDGE_HALF, RUNNER_E]]
	_kit.batch = "iron"
	_kit.ground_shade = false
	_flat(-11.3, -RUN_Z + 0.2, RUNNER_E - 0.2, RUN_Z - 0.2, 0.05, HOT)
	_kit.ground_shade = true
	for gap: Array in gaps:
		var a: float = gap[0]
		var b: float = gap[1]
		# A hood of heat shields: solid to chest height, open slits glow through.
		_block(Vector3(a, 0, -RUN_Z - 0.12), Vector3(b, 1.12, RUN_Z + 0.12))
		var count := maxi(2, roundi((b - a) / 1.15))
		var pace := (b - a) / count
		for s: float in [1.0, -1.0]:
			_kit.batch = "main"
			_kit.box(Vector3((a + b) * 0.5, 0.17, s * RUN_Z), Vector3(b - a, 0.34, 0.34), IRON_DARK, Basis.IDENTITY, 0.04)
			_kit.box(Vector3((a + b) * 0.5, 1.03, s * (RUN_Z - 0.02)), Vector3(b - a, 0.12, 0.22), IRON_LIT, Basis.IDENTITY, 0.03)
			for i in count:
				var x := a + (i + 0.5) * pace
				_kit.box(Vector3(x, 0.66, s * (RUN_Z - 0.02)), Vector3(pace - 0.22, 0.66, 0.10), RUST if i % 2 else IRON, Basis.IDENTITY, 0.0)
				_kit.box(Vector3(x, 0.66, s * (RUN_Z + 0.04)), Vector3(0.14, 0.62, 0.06), IRON_DARK, Basis.IDENTITY, 0.0)
			for i in count + 1:
				_kit.batch = "glow"
				_kit.box(Vector3(a + i * pace, 0.62, s * (RUN_Z - 0.05)), Vector3(0.20, 0.56, 0.05), HOT, Basis.IDENTITY, 0.0)
		# Grid over the top, with the melt bright beneath.
		_kit.batch = "main"
		for i in count + 1:
			_kit.box(Vector3(clampf(a + i * pace, a + 0.08, b - 0.08), 1.03, 0), Vector3(0.16, 0.12, RUN_Z * 2), IRON_LIT, Basis.IDENTITY, 0.0)
	# Plate bridges with a low ramp each side.
	for x: float in BRIDGES:
		_hull(PackedVector3Array([
			Vector3(x - BRIDGE_HALF, 0.12, -1.6), Vector3(x + BRIDGE_HALF, 0.12, -1.6), Vector3(x - BRIDGE_HALF, 0.12, 1.6), Vector3(x + BRIDGE_HALF, 0.12, 1.6),
			Vector3(x - BRIDGE_HALF, 0, -2.2), Vector3(x + BRIDGE_HALF, 0, -2.2), Vector3(x - BRIDGE_HALF, 0, 2.2), Vector3(x + BRIDGE_HALF, 0, 2.2),
		]))
		_kit.batch = "floor"
		_kit.ground_shade = false
		_flat(x - BRIDGE_HALF, -1.6, x + BRIDGE_HALF, 1.6, 0.122, PLATE)
		for s: float in [1.0, -1.0]:
			_kit.quad(Vector3(x - BRIDGE_HALF, 0.122, s * 1.6), Vector3(x + BRIDGE_HALF, 0.122, s * 1.6), Vector3(x + BRIDGE_HALF, 0.004, s * 2.2), Vector3(x - BRIDGE_HALF, 0.004, s * 2.2), Vector3.UP, PLATE.darkened(0.12))
		# Raised tread marks.
		for i in 5:
			for k in 6:
				_kit.box(Vector3(x - 1.0 + i * 0.5, 0.128, -1.35 + k * 0.54), Vector3(0.24, 0.014, 0.05), IRON_LIT.lightened(0.15), Basis(Vector3.UP, 0.7 if (i + k) % 2 else -0.7), 0.0)
		_kit.ground_shade = true
		_kit.batch = "main"
		for e: float in [-1.0, 1.0]:
			for k in 5:
				_kit.box(Vector3(x + e * (BRIDGE_HALF - 0.05), 0.135, -1.28 + k * 0.64), Vector3(0.12, 0.03, 0.34), HAZARD if k % 2 else SOOT, Basis.IDENTITY, 0.0)
	# The channel ends in a brick basin that feeds the ladle pit.
	_mass(Vector3(RUNNER_E - 0.3, 0, -1.5), Vector3(RUNNER_E + 0.5, 1.3, 1.5), BRICK, 0.06)


# --- Casting beds -----------------------------------------------------------------------------------------

func _moulds(s: float) -> void:
	# Long mould boxes. Some still glow.
	_mould(Vector3(-3.4, 0, s * 4.6), Vector3(2.3, 1.15, 1.5), true)
	_mould(Vector3(0.6, 0, s * 3.5), Vector3(1.7, 1.15, 1.7), false)
	_mould(Vector3(-9.7, 0, s * 5.0), Vector3(1.8, 1.15, 1.6), true)
	_mould(Vector3(5.9, 0, s * 7.2), Vector3(1.6, 1.15, 2.4), false)
	# The giant gear casting stands on edge: this map's big piece of cover.
	_gear(Vector3(-4.3, 0, s * 9.3), 1.55)
	# A ladle waits on its stand by the east bridge.
	_ladle(Vector3(0.9, 0, s * 8.2), s)


func _mould(at: Vector3, size: Vector3, hot: bool) -> void:
	_solid(at + Vector3.UP * size.y * 0.5, size)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.30, Vector3(size.x, 0.6, size.z), RUST, Basis.IDENTITY, 0.05)
	_kit.box(at + Vector3.UP * 0.86, Vector3(size.x, 0.50, size.z), RUST_LIT, Basis.IDENTITY, 0.05)
	_kit.box(at + Vector3.UP * 0.61, Vector3(size.x + 0.14, 0.10, size.z + 0.14), IRON_DARK, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * (size.y - 0.02), Vector3(size.x - 0.3, 0.06, size.z - 0.3), SAND_DARK, Basis.IDENTITY, 0.0)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			_kit.box(at + Vector3(x * size.x * 0.8, 0.61, z * (size.z + 0.12)), Vector3(0.16, 0.42, 0.12), IRON_LIT, Basis.IDENTITY, 0.02)
	if hot:
		_kit.batch = "glow"
		_kit.box(at + Vector3.UP * (size.y + 0.012), Vector3(size.x - 0.75, 0.03, 0.24), EMBER, Basis.IDENTITY, 0.0)
		_kit.box(at + Vector3.UP * (size.y + 0.012), Vector3(0.24, 0.03, size.z - 0.65), EMBER, Basis.IDENTITY, 0.0)
		_kit.box(at + Vector3.UP * (size.y + 0.03), Vector3(0.40, 0.03, 0.40), HOT, Basis(Vector3.UP, 0.78), 0.0)


func _gear(at: Vector3, radius: float) -> void:
	var middle := at + Vector3.UP * (radius + 0.12)
	_solid(middle, Vector3(radius * 2.0, radius * 2.0 + 0.2, 0.6))
	_kit.batch = "props"
	_kit.tube(middle - Vector3(0, 0, 0.24), middle + Vector3(0, 0, 0.24), radius * 0.9, IRON, 24)
	for face: float in [-1.0, 1.0]:
		_kit.tube(middle + Vector3(0, 0, face * 0.24), middle + Vector3(0, 0, face * 0.27), radius * 0.70, IRON_DARK, 24)
		_kit.tube(middle + Vector3(0, 0, face * 0.24), middle + Vector3(0, 0, face * 0.33), radius * 0.26, RUST_LIT, 14)
		_kit.tube(middle + Vector3(0, 0, face * 0.33), middle + Vector3(0, 0, face * 0.35), radius * 0.12, SOOT, 10)
		for i in 6:
			var a := TAU * i / 6.0
			_kit.box(middle + Vector3(cos(a), sin(a), 0) * radius * 0.48 + Vector3(0, 0, face * 0.285), Vector3(radius * 0.5, 0.20, 0.05), IRON_LIT, Basis(Vector3.BACK, a), 0.0)
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		_kit.box(middle + Vector3(cos(a), sin(a), 0) * radius * 0.95, Vector3(0.30, 0.30, 0.50), IRON_LIT, Basis(Vector3.BACK, a), 0.04)
	for x: float in [-0.8, 0.8]:
		_kit.box(at + Vector3(x, 0.2, 0), Vector3(0.5, 0.4, 1.1), SAND_DARK.darkened(0.2), Basis.IDENTITY, 0.05)


func _ladle(at: Vector3, s: float) -> void:
	_pillar(at, 0.95, 2.1)
	_kit.batch = "props"
	_kit.tube(at + Vector3.UP * 0.35, at + Vector3.UP * 1.95, 0.72, IRON, 16, 0.98)
	_kit.tube(at + Vector3.UP * 0.95, at + Vector3.UP * 1.20, 0.92, RUST, 16)
	_kit.tube(at + Vector3.UP * 1.86, at + Vector3.UP * 2.04, 1.04, IRON_LIT, 16)
	for a: float in [0.6, 2.2, 3.7, 5.2]:
		_kit.box(at + Vector3(cos(a) * 0.66, 0.2, sin(a) * 0.66), Vector3(0.24, 0.4, 0.24), IRON_DARK, Basis.IDENTITY, 0.03)
	for e: float in [-1.0, 1.0]:
		_kit.tube(at + Vector3(e * 0.9, 1.35, 0), at + Vector3(e * 1.18, 1.35, 0), 0.16, IRON_LIT, 10)
	_kit.box(at + Vector3(0, 1.98, -s * 1.02), Vector3(0.44, 0.16, 0.4), IRON_LIT, Basis.IDENTITY, 0.03)
	_kit.batch = "glow"
	_kit.tube(at + Vector3.UP * 2.03, at + Vector3.UP * 2.05, 0.86, HOT, 16)
	_kit.tube(at + Vector3.UP * 2.05, at + Vector3.UP * 2.06, 0.5, WHITE_HOT, 12)


# --- Start yards ----------------------------------------------------------------------------------------------

func _yard(s: float) -> void:
	var mark := BLUE if s > 0.0 else ORANGE
	# Two brick pattern stores leave three ways into the hall.
	for part: Array in [[-6.0, -0.2], [2.2, 7.0]]:
		var low := Vector3(part[0], 0, s * 14.0 - 0.55)
		var high := Vector3(part[1], 3.3, s * 14.0 + 0.55)
		_block(low, high)
		_brick(low, high, BRICK, 0.0)
		_brick(low - Vector3(0.1, 0, 0.1), Vector3(high.x + 0.1, 0.5, high.z + 0.1), SOOT_LIT, 0.03)
		_brick(Vector3(low.x - 0.16, 3.2, low.z - 0.16), high + Vector3(0.16, 0.18, 0.16), IRON, 0.03)
		var mid := (low + high) * 0.5
		for way: float in [1.0, -1.0]:
			_kit.batch = "main"
			_kit.box(Vector3(mid.x, 1.55, mid.z + way * 0.57), Vector3(2.5, 1.7, 0.08), SOOT, Basis.IDENTITY, 0.0)
			# Shelves of wooden patterns.
			for r in 3:
				_kit.box(Vector3(mid.x, 0.85 + r * 0.58, mid.z + way * 0.62), Vector3(2.4, 0.06, 0.2), SAND_DARK, Basis.IDENTITY, 0.0)
				for k in 5:
					var x := mid.x - 0.95 + k * 0.475
					if (k + r) % 3 == 0:
						_kit.tube(Vector3(x, 1.08 + r * 0.58, mid.z + way * 0.58), Vector3(x, 1.08 + r * 0.58, mid.z + way * 0.70), 0.17, RUST_LIT, 10)
					else:
						_kit.box(Vector3(x, 1.02 + r * 0.58, mid.z + way * 0.63), Vector3(0.3, 0.26, 0.14), [HAZARD, PIPE, SAND][(k + r) % 3], Basis.IDENTITY, 0.0)
			_kit.batch = "glow"
			_kit.box(Vector3(mid.x, 2.75, mid.z + way * 0.58), Vector3(2.9, 0.12, 0.05), mark, Basis.IDENTITY, 0.0)
	# The big sliding door they came in by.
	_kit.batch = "main"
	_kit.box(Vector3(-0.4, 1.9, s * (END - 0.12)), Vector3(5.4, 3.8, 0.24), IRON_DARK, Basis.IDENTITY, 0.0)
	for k in 8:
		_kit.box(Vector3(-0.4 - 2.4 + k * 0.686, 1.85, s * (END - 0.26)), Vector3(0.58, 3.6, 0.08), RUST if k % 2 else RUST.darkened(0.14), Basis.IDENTITY, 0.0)
	for y: float in [0.6, 1.9, 3.2]:
		_kit.box(Vector3(-0.4, y, s * (END - 0.32)), Vector3(5.4, 0.18, 0.08), IRON_LIT, Basis.IDENTITY, 0.0)
	_kit.tube(Vector3(-4.4, 3.95, s * (END - 0.3)), Vector3(3.6, 3.95, s * (END - 0.3)), 0.09, IRON_LIT, 8)
	# Ingot stacks at the sides.
	_ingots(Vector3(-11.4, 0, s * 17.8), 3)
	_ingots(Vector3(11.0, 0, s * 18.0), 2)
	_barrel(Vector3(6.4, 0, s * 18.9), PIPE)
	_barrel(Vector3(7.2, 0, s * 18.6), RUST)
	_barrel(Vector3(-7.7, 0, s * 19.0), PIPE)


func _ingots(at: Vector3, rows: int) -> void:
	_solid(at + Vector3.UP * rows * 0.21, Vector3(2.2, rows * 0.42, 1.8))
	_kit.batch = "props"
	for r in rows:
		for k in 4:
			var tint := IRON_LIT if (r + k) % 2 else PLATE
			if r % 2:
				_kit.box(at + Vector3(-0.81 + k * 0.54, 0.21 + r * 0.42, 0), Vector3(0.46, 0.38, 1.78), tint, Basis.IDENTITY, 0.07)
			elif k < 3:
				_kit.box(at + Vector3(0, 0.21 + r * 0.42, -0.6 + k * 0.6), Vector3(2.18, 0.38, 0.52), tint, Basis.IDENTITY, 0.07)


func _barrel(at: Vector3, tint: Color) -> void:
	_pillar(at, 0.38, 1.05)
	_kit.batch = "props"
	_kit.tube(at, at + Vector3.UP * 1.05, 0.36, tint, 14)
	for y: float in [0.05, 0.36, 0.70, 1.0]:
		_kit.tube(at + Vector3.UP * (y - 0.03), at + Vector3.UP * (y + 0.03), 0.39, tint.darkened(0.25), 14)


# --- West: the furnace platform side -------------------------------------------------------------------------------

func _west_side(s: float) -> void:
	# Coke bunker: sloped steel hopper over a wall of coke.
	var low := Vector3(WEST, 0, s * 12.0 - 1.7)
	var high := Vector3(-14.0, 3.4, s * 12.0 + 1.7)
	_block(low, high)
	_brick(low, Vector3(high.x, 1.0, high.z), BRICK, 0.05)
	_brick(Vector3(low.x, 1.0, low.z), high, IRON, 0.05)
	_brick(Vector3(low.x, 3.35, low.z - 0.1), high + Vector3(0.12, 0.16, 0.1), IRON_DARK, 0.03)
	for k in 5:
		_brick(Vector3(high.x - 0.02, 1.0, s * 12.0 - 1.62 + k * 0.76), Vector3(high.x + 0.12, 3.4, s * 12.0 - 1.42 + k * 0.76), IRON_LIT, 0.0)
	_words("COKE", Vector3(high.x + 0.13, 2.2, s * 12.0), 90.0, 150, HAZARD)
	_kit.batch = "props"
	for i in 34:
		var dice := RandomNumberGenerator.new()
		dice.seed = 500 + i
		var size := dice.randf_range(0.16, 0.36)
		_kit.box(Vector3(dice.randf_range(-13.9, -13.2), size * 0.35, s * 12.0 + dice.randf_range(-1.6, 1.6)), Vector3.ONE * size, SOOT if i % 3 else SOOT_LIT, Basis(Vector3(dice.randf(), 1, dice.randf()).normalized(), dice.randf() * 3.0), 0.05)
	# Valve bench and pipes between bunker and furnace.
	_block(Vector3(WEST, 0, s * 6.4 - 1.1), Vector3(-15.4, 1.25, s * 6.4 + 1.1))
	_kit.batch = "main"
	for y: float in [0.35, 0.95]:
		_kit.tube(Vector3(-15.9, y, s * 3.4), Vector3(-15.9, y, s * 10.2), 0.30, PIPE, 10)
	for z: float in [5.2, 7.6]:
		_kit.box(Vector3(-15.9, 0.65, s * z), Vector3(0.9, 1.3, 0.24), IRON_DARK, Basis.IDENTITY, 0.03)
	for z: float in [4.7, 6.4, 8.1]:
		_wheel(Vector3(-15.42, 1.0, s * z), 0.34)
	# A slag tub on its bogie in the open floor.
	_tub(Vector3(-10.3, 0, s * 12.7))


func _wheel(at: Vector3, radius: float) -> void:
	for i in 10:
		var a := TAU * i / 10.0
		var b := TAU * (i + 1) / 10.0
		_kit.tube(at + Vector3(0, cos(a), sin(a)) * radius, at + Vector3(0, cos(b), sin(b)) * radius, 0.045, EMBER, 5, -1.0, false)
	for i in 3:
		var a := PI * i / 3.0
		_kit.tube(at - Vector3(0, cos(a), sin(a)) * radius, at + Vector3(0, cos(a), sin(a)) * radius, 0.03, EMBER, 5, -1.0, false)


func _tub(at: Vector3) -> void:
	_solid(at + Vector3.UP * 0.75, Vector3(2.0, 1.5, 1.5))
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.42, Vector3(2.1, 0.22, 1.2), IRON_DARK, Basis.IDENTITY, 0.04)
	for x: float in [-0.65, 0.65]:
		for z: float in [-0.55, 0.55]:
			_kit.tube(at + Vector3(x, 0.24, z - 0.06), at + Vector3(x, 0.24, z + 0.06), 0.24, IRON_LIT, 12)
	# Flared sides.
	var low := [Vector3(-0.7, 0.52, -0.45), Vector3(0.7, 0.52, -0.45), Vector3(0.7, 0.52, 0.45), Vector3(-0.7, 0.52, 0.45)]
	var high := [Vector3(-1.0, 1.45, -0.75), Vector3(1.0, 1.45, -0.75), Vector3(1.0, 1.45, 0.75), Vector3(-1.0, 1.45, 0.75)]
	for i in 4:
		var j := (i + 1) % 4
		var out: Vector3 = (low[i] + low[j]) * 0.5
		_kit.quad(at + low[i], at + low[j], at + high[j], at + high[i], Vector3(out.x, -0.1, out.z), RUST_LIT if i % 2 else RUST)
	_kit.box(at + Vector3.UP * 1.47, Vector3(2.06, 0.10, 1.56), IRON_LIT, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * 1.50, Vector3(1.8, 0.10, 1.3), SOOT, Basis.IDENTITY, 0.0)
	_kit.batch = "glow"
	for k in 3:
		_kit.box(at + Vector3(-0.5 + k * 0.5, 1.56, 0.1 - 0.1 * k), Vector3(0.34, 0.02, 0.10), EMBER, Basis(Vector3.UP, k * 1.1), 0.0)


# --- East: charge lane, gallery and stairs ------------------------------------------------------------------------------

func _stair(s: float) -> void:
	var foot := Vector3(GALLERY_X, 0, s * STAIR_FOOT)
	var head := Vector3(GALLERY_X, DECK, s * STAIR_HEAD)
	_wedge(foot, head, Vector3(1.15, 0, 0))
	_kit.batch = "main"
	const COUNT := 13
	var rise := DECK / COUNT
	var run := (STAIR_FOOT - STAIR_HEAD) / COUNT
	for i in COUNT:
		var z := s * (STAIR_FOOT - (i + 0.5) * run)
		_kit.box(Vector3(GALLERY_X, (i + 0.62) * rise, z), Vector3(2.3, 0.10, run + 0.02), PLATE if i % 2 else PLATE.darkened(0.1), Basis.IDENTITY, 0.0)
		_kit.box(Vector3(GALLERY_X, (i + 0.62) * rise - 0.02, z + s * run * 0.5), Vector3(2.3, 0.08, 0.05), HAZARD, Basis.IDENTITY, 0.0)
	# Closed sides in riveted plate, so the wedge below reads as solid.
	for e: float in [-1.0, 1.0]:
		var x := GALLERY_X + e * 1.17
		_kit.quad(Vector3(x, 0, foot.z), Vector3(x, 0, head.z), Vector3(x, DECK, head.z), Vector3(x, 0.02, foot.z), Vector3(e, 0, 0), RUST)
		var a := Vector3(x, 0.14, foot.z)
		var b := Vector3(x, DECK + 0.10, head.z)
		_kit.tube(a, b, 0.13, IRON_LIT, 4, -1.0, false)
		_hull(PackedVector3Array([a - Vector3(0.06, 0.2, 0), a + Vector3(0.06, -0.2, 0), b - Vector3(0.06, 0.2, 0), b + Vector3(0.06, -0.2, 0),
			a + Vector3(-0.06, 0.9, 0), a + Vector3(0.06, 0.9, 0), b + Vector3(-0.06, 0.9, 0), b + Vector3(0.06, 0.9, 0)]))
		_kit.quad(a + Vector3(0, 0.1, 0), b + Vector3(0, 0.1, 0), b + Vector3(0, 0.75, 0), a + Vector3(0, 0.75, 0), Vector3(e, 0, 0), IRON)
		_kit.quad(a + Vector3(0, 0.1, 0), b + Vector3(0, 0.1, 0), b + Vector3(0, 0.75, 0), a + Vector3(0, 0.75, 0), Vector3(-e, 0, 0), IRON)
		_kit.tube(a + Vector3.UP * 0.86, b + Vector3.UP * 0.86, 0.06, HAZARD, 7)
		for k in 5:
			var p := a.lerp(b, k / 4.0)
			_kit.tube(p, p + Vector3.UP * 0.86, 0.045, HAZARD.darkened(0.2), 6)


func _gallery() -> void:
	var x0 := GALLERY_X - GALLERY_HALF
	var x1 := EAST
	_block(Vector3(x0, DECK - 0.24, -STAIR_HEAD), Vector3(x1, DECK, STAIR_HEAD))
	_kit.batch = "main"
	_kit.ground_shade = false
	_kit.box(Vector3((x0 + x1) * 0.5, DECK - 0.13, 0), Vector3(x1 - x0, 0.22, STAIR_HEAD * 2), IRON, Basis.IDENTITY, 0.0)
	_kit.batch = "floor"
	for i in 12:
		var z := -STAIR_HEAD + i * STAIR_HEAD / 6.0
		_flat(x0 + 0.03, z + 0.03, x1 - 0.03, z + STAIR_HEAD / 6.0 - 0.03, DECK + 0.004, PLATE if i % 2 else PLATE.darkened(0.08))
	_kit.batch = "main"
	# Rail on the open edge: heavy plate you can duck behind, with a gap in the middle bay.
	for part: Array in [[-STAIR_HEAD, -1.6], [1.6, STAIR_HEAD]]:
		_plate_rail(Vector3(x0 + 0.07, DECK, part[0]), Vector3(x0 + 0.07, DECK, part[1]), true)
	_plate_rail(Vector3(x0 + 0.07, DECK, -1.6), Vector3(x0 + 0.07, DECK, 1.6), false)
	for s: float in [1.0, -1.0]:
		_plate_rail(Vector3(GALLERY_X + 1.3, DECK, s * (STAIR_HEAD - 0.07)), Vector3(x1, DECK, s * (STAIR_HEAD - 0.07)), true)
	# Legs and brackets.
	for s: float in [1.0, -1.0]:
		for z: float in [2.6, 6.9]:
			var at := Vector3(x0 + 0.25, 0, s * z)
			_block(at - Vector3(0.18, 0, 0.18), at + Vector3(0.18, DECK, 0.18))
			_kit.box(at + Vector3.UP * DECK * 0.5, Vector3(0.12, DECK, 0.36), IRON_LIT, Basis.IDENTITY, 0.0)
			for e: float in [-1.0, 1.0]:
				_kit.box(at + Vector3(0, DECK * 0.5, e * 0.17), Vector3(0.36, DECK, 0.06), IRON_LIT, Basis.IDENTITY, 0.0)
			_kit.box(at + Vector3.UP * 0.12, Vector3(0.6, 0.24, 0.6), SOOT_LIT, Basis.IDENTITY, 0.03)
	_kit.box(Vector3(x0 + 0.02, DECK - 0.26, 0), Vector3(0.10, 0.44, STAIR_HEAD * 2), HAZARD, Basis.IDENTITY, 0.0)
	for i in 15:
		_kit.box(Vector3(x0 - 0.035, DECK - 0.26, -7.0 + i), Vector3(0.02, 0.46, 0.5), SOOT, Basis(Vector3.RIGHT, 0.5), 0.0)
	_kit.ground_shade = true
	# Under the gallery: ore bins against the wall, split by a clear middle.
	for s: float in [1.0, -1.0]:
		var low := Vector3(14.3, 0, s * 4.4 - 1.5)
		var high := Vector3(EAST, 1.9, s * 4.4 + 1.5)
		_block(low, high)
		_brick(low, high, IRON, 0.06)
		_brick(low - Vector3(0.08, -1.0, 0.08), Vector3(high.x, 1.16, high.z + 0.08), HAZARD.darkened(0.1), 0.0)
		for k in 4:
			_brick(Vector3(low.x - 0.07, 0, low.z + 0.12 + k * 0.86), Vector3(low.x + 0.05, 1.9, low.z + 0.30 + k * 0.86), IRON_LIT, 0.0)
	# Control board on the gallery wall.
	_kit.batch = "main"
	_kit.box(Vector3(EAST - 0.12, DECK + 1.35, 0), Vector3(0.24, 1.7, 3.6), IRON_DARK, Basis.IDENTITY, 0.0)
	for k in 5:
		_kit.tube(Vector3(EAST - 0.26, DECK + 1.72, -1.36 + k * 0.68), Vector3(EAST - 0.22, DECK + 1.72, -1.36 + k * 0.68), 0.25, Color("D9CBA6"), 16)
		_kit.box(Vector3(EAST - 0.28, DECK + 1.78, -1.36 + k * 0.68), Vector3(0.02, 0.2, 0.035), EMBER, Basis(Vector3.RIGHT, -0.8 + k * 0.45), 0.0)
		_kit.box(Vector3(EAST - 0.34, DECK + 1.0, -1.36 + k * 0.68), Vector3(0.3, 0.08, 0.08), HAZARD, Basis(Vector3.BACK, 0.5 if k % 2 else -0.5), 0.0)


func _plate_rail(a: Vector3, b: Vector3, closed: bool) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var mid := (a + b) * 0.5
	_kit.batch = "main"
	if closed:
		_solid(mid + Vector3.UP * 0.52, Vector3(along.length(), 1.04, 0.14), turn)
		_kit.box(mid + Vector3.UP * 0.46, Vector3(along.length(), 0.80, 0.08), RUST, turn, 0.0)
	else:
		# Two bars only. A low lip keeps feet on the deck.
		_solid(mid + Vector3.UP * 0.52, Vector3(along.length(), 1.04, 0.14), turn)
		_kit.box(mid + Vector3.UP * 0.46, Vector3(along.length(), 0.80, 0.06), IRON_DARK, turn, 0.0)
		for k in 6:
			_kit.box(mid + turn * Vector3(-along.length() * 0.5 + (k + 0.5) * along.length() / 6.0, 0.46, 0), Vector3(0.24, 0.72, 0.10), HAZARD, turn * Basis(Vector3.BACK, 0.35), 0.0)
	_kit.tube(a + Vector3.UP * 1.0, b + Vector3.UP * 1.0, 0.06, HAZARD, 7)
	var count := maxi(1, roundi(along.length() / 1.45))
	for i in count + 1:
		_kit.box(a.lerp(b, float(i) / count) + Vector3.UP * 0.5, Vector3(0.09, 1.0, 0.13), IRON_LIT, turn, 0.0)


func _lane_side(s: float) -> void:
	# A charge car on the rails breaks the long lane.
	var at := Vector3(9.4, 0, s * 8.0)
	_solid(at + Vector3.UP * 0.95, Vector3(1.9, 1.9, 1.7))
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.42, Vector3(1.7, 0.26, 1.8), IRON_DARK, Basis.IDENTITY, 0.04)
	for x: float in [-0.7, 0.7]:
		for z: float in [-0.55, 0.55]:
			_kit.tube(at + Vector3(x - 0.06, 0.26, z), at + Vector3(x + 0.06, 0.26, z), 0.26, IRON_LIT, 12)
	_kit.box(at + Vector3.UP * 1.18, Vector3(1.9, 1.30, 1.7), PIPE, Basis.IDENTITY, 0.08)
	_kit.box(at + Vector3.UP * 1.86, Vector3(2.0, 0.12, 1.8), PIPE.darkened(0.3), Basis.IDENTITY, 0.0)
	for k: float in [-0.6, 0.0, 0.6]:
		_kit.box(at + Vector3(k, 1.18, 0), Vector3(0.12, 1.28, 1.8), PIPE.darkened(0.2), Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * 1.95, Vector3(1.5, 0.2, 1.3), RUST_LIT, Basis.IDENTITY, 0.08)
	# Pig iron piles and a chain rack at the start of the lane.
	_ingots(Vector3(6.4, 0, s * 10.3), 3)
	_ingots(Vector3(15.3, 0, s * 15.8), 2)


# --- Overhead crane --------------------------------------------------------------------------------------------------------

func _crane() -> void:
	_kit.batch = "main"
	_kit.ground_shade = false
	# Runway beams along both walls and a double bridge across the hall.
	for x: float in [WEST + 0.9, EAST - 0.9]:
		_kit.box(Vector3(x, 8.0, 0), Vector3(0.34, 0.6, END * 2), RUST, Basis.IDENTITY, 0.0)
		_kit.box(Vector3(x, 8.36, 0), Vector3(0.5, 0.12, END * 2), IRON_DARK, Basis.IDENTITY, 0.0)
	for z: float in [-3.6, -2.0]:
		_kit.box(Vector3(-0.25, 8.05, z), Vector3(31.4, 0.8, 0.3), HAZARD, Basis.IDENTITY, 0.0)
		for i in 24:
			_kit.box(Vector3(-15.2 + i * 1.3, 8.05, z), Vector3(0.08, 0.72, 0.36), HAZARD.darkened(0.3), Basis.IDENTITY, 0.0)
	_kit.box(Vector3(-1.7, 8.55, -2.8), Vector3(2.4, 0.7, 2.4), IRON, Basis.IDENTITY, 0.05)
	_kit.box(Vector3(7.0, 7.2, -2.8), Vector3(1.8, 1.5, 1.5), PIPE, Basis.IDENTITY, 0.06)
	_kit.batch = "glow"
	_kit.box(Vector3(7.0, 7.35, -2.03), Vector3(1.4, 0.7, 0.04), WHITE_HOT, Basis.IDENTITY, 0.0)
	_kit.batch = "main"
	# The pouring ladle hangs over the run, tipped, its stream caught mid-pour.
	var hook := Vector3(-1.7, 0, -2.8)
	for e: float in [-1.0, 1.0]:
		_kit.tube(hook + Vector3(e * 0.35, 8.2, 0), hook + Vector3(e * 0.35, 6.2, 0), 0.05, IRON_LIT, 5)
		_kit.tube(hook + Vector3(e * 0.35, 6.2, 0), hook + Vector3(e * 1.25, 5.9, 0), 0.10, IRON_LIT, 6)
		_kit.box(hook + Vector3(e * 1.25, 5.1, 0), Vector3(0.14, 1.9, 0.3), IRON_LIT, Basis.IDENTITY, 0.0)
	var tilt := Basis(Vector3.RIGHT, 0.42)
	var pot := hook + Vector3(0, 4.55, 0.1)
	_kit.tube(pot + tilt * Vector3(0, -0.9, 0), pot + tilt * Vector3(0, 0.85, 0), 0.82, IRON, 18, 1.12)
	_kit.tube(pot + tilt * Vector3(0, -0.15, 0), pot + tilt * Vector3(0, 0.12, 0), 1.06, RUST_LIT, 18)
	_kit.tube(pot + tilt * Vector3(0, 0.78, 0), pot + tilt * Vector3(0, 0.96, 0), 1.18, IRON_LIT, 18)
	_kit.batch = "glow"
	_kit.tube(pot + tilt * Vector3(0, 0.95, 0), pot + tilt * Vector3(0, 0.98, 0), 0.98, HOT, 18)
	_kit.tube(pot + tilt * Vector3(0, 0.98, 0), pot + tilt * Vector3(0, 1.0, 0), 0.6, WHITE_HOT, 14)
	_kit.ground_shade = true
