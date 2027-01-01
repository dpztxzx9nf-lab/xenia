extends RefCounted
## The shapes of everything that has to do with propane: the green camping bottle, the white
## twenty pound tank, the grill that one belongs to, and the rack of bottles at a filling station.
## Each is one merged mesh in the paint of prop_meshes.gd, made once. All stand on y = 0, fronts to +z.

const Kit := preload("res://scripts/map_kit.gd")
const Props := preload("res://scripts/world_gen/interactive_props/prop_meshes.gd")

const TANK := Vector2(0.155, 0.46)  # Half the width, and the height with its collar.
const GRIPS := 0.115  # Of the collar, from its middle.
const GRILL := Vector3(1.36, 1.16, 0.60)
const RACK := Vector3(1.10, 1.62, 0.52)

const CASE := Vector3(1.34, 0.50, 0.46)

const GREEN := Color("2F6B3A")
const WHITE := Color("CFCBC0")
const GREY := Color("8E9499")
const BRASS := Color("B08A42")
const INK := Color("22262E")
const ENAMEL := Color("2C2F33")
const STEEL := Color("A3AAB0")
const RED := Color("B23A2C")
const BLUE := Color("3B5F7C")
const FLAME := Color("E08A34")

static var _made: Dictionary[StringName, Mesh] = {}


static func tank(spent := false) -> Mesh:
	return _mesh(&"spent" if spent else &"tank", _draw_tank.bind(spent))


## `open` with its lid up and the cupboard under it ajar.
static func grill(open: bool) -> Mesh:
	return _mesh(&"grill_open" if open else &"grill", _draw_grill.bind(open))


## `open` with its door swung out and the shelves bare.
static func rack(open: bool) -> Mesh:
	return _mesh(&"rack_open" if open else &"rack", _draw_rack.bind(open))


## The white case that swears it holds no flamethrower.
static func case(open: bool) -> Mesh:
	return _mesh(&"case_open" if open else &"case", _draw_case.bind(open))


static func stand_of(what: StringName, open: bool) -> Mesh:
	match what:
		&"grill":
			return grill(open)
		&"rack":
			return rack(open)
	return case(open)


static func _mesh(key: StringName, draw: Callable) -> Mesh:
	if not _made.has(key):
		var kit := Kit.new()
		kit.ground_shade = false
		draw.call(kit)
		var holder := Node3D.new()
		_made[key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _made[key]


static func small_bottle(kit: Kit, at: Vector3, sides := 18) -> void:
	Props._turned(kit, [Vector2(0.0, 0.004), Vector2(0.036, 0.004), Vector2(0.046, 0.010), Vector2(0.047, 0.045), Vector2(0.0475, 0.046), Vector2(0.0475, 0.108), Vector2(0.047, 0.109), Vector2(0.047, 0.142), Vector2(0.041, 0.162), Vector2(0.022, 0.176), Vector2(0.014, 0.178), Vector2(0.014, 0.196), Vector2(0.0, 0.196)] as Array[Vector2],
		[GREEN, GREEN, GREEN, GREEN, WHITE, GREEN, GREEN, GREEN, GREEN.lightened(0.06), BRASS, BRASS, BRASS] as Array[Color], sides, at)


static func _draw_tank(kit: Kit, spent: bool) -> void:
	var r := TANK.x
	var coat := GREY if spent else WHITE
	# The foot ring, the belly with its weld, and the shoulder.
	Props._turned(kit, [Vector2(r * 0.70, 0.0), Vector2(r * 0.70, 0.035), Vector2(r * 0.86, 0.045), Vector2(r * 0.97, 0.075), Vector2(r, 0.11), Vector2(r, 0.185), Vector2(r + 0.004, 0.188), Vector2(r + 0.004, 0.198), Vector2(r, 0.201), Vector2(r, 0.275), Vector2(r * 0.96, 0.312), Vector2(r * 0.80, 0.342), Vector2(r * 0.50, 0.360), Vector2(0.0, 0.364)] as Array[Vector2],
		[GREY.darkened(0.25), GREY.darkened(0.25), coat, coat, coat, coat.darkened(0.12), coat.darkened(0.12), coat.darkened(0.12), coat, coat, coat, coat, coat] as Array[Color], 32)
	# The label goes a third of the way round.
	if not spent:
		for k in 9:
			var way := deg_to_rad(-48.0 + 12.0 * k)
			kit.box(Vector3(sin(way) * (r + 0.001), 0.238, cos(way) * (r + 0.001)), Vector3(0.035, 0.066, 0.006), RED, Basis(Vector3.UP, way), 0.0)
		for k in 3:
			var way := deg_to_rad(-9.0 + 9.0 * k)
			var tall := 0.046 if k == 1 else 0.028
			kit.box(Vector3(sin(way) * (r + 0.004), 0.217 + tall * 0.5, cos(way) * (r + 0.004)), Vector3(0.018, tall, 0.006), FLAME, Basis(Vector3.UP, way), 0.0)
	# The collar is open in front, for the hose, and has a grip cut out on either side.
	const SIDES := 22
	for k in SIDES:
		var way := TAU * (k + 0.5) / SIDES
		if cos(way) > 0.80:
			continue
		var grip := absf(sin(way)) > 0.80
		var out := Vector3(sin(way), 0, cos(way)) * 0.112
		var turn := Basis(Vector3.UP, way)
		var wide := TAU * 0.112 / SIDES + 0.003
		if grip:
			kit.box(out + Vector3.UP * 0.366, Vector3(wide, 0.030, 0.007), coat.darkened(0.08), turn, 0.0)
			kit.box(out + Vector3.UP * 0.446, Vector3(wide, 0.028, 0.011), coat.darkened(0.08), turn, 0.0)
		else:
			kit.box(out + Vector3.UP * 0.405, Vector3(wide, 0.108, 0.007), coat.darkened(0.08), turn, 0.0)
	kit.tube(Vector3(0, 0.36, 0), Vector3(0, 0.415, 0), 0.019, BRASS, 10)
	kit.tube(Vector3(0, 0.392, 0), Vector3(0, 0.392, 0.056), 0.014, BRASS, 10)
	if not spent:
		kit.tube(Vector3(0, 0.392, 0.05), Vector3(0, 0.392, 0.066), 0.019, INK, 10)
	kit.tube(Vector3(0, 0.415, 0), Vector3(0, 0.436, 0), 0.028, INK, 8)


static func _draw_grill(kit: Kit, open: bool) -> void:
	# A cupboard on wheels.
	var body := Vector3(0.66, 0.60, 0.46)
	var low := 0.10
	kit.box(Vector3(0, low + 0.02, 0), Vector3(body.x, 0.04, body.z), ENAMEL, Basis.IDENTITY, 0.006)
	kit.box(Vector3(0, low + body.y * 0.5, -body.z * 0.5 + 0.012), Vector3(body.x, body.y, 0.024), ENAMEL, Basis.IDENTITY, 0.004)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * (body.x * 0.5 - 0.012), low + body.y * 0.5, 0), Vector3(0.024, body.y, body.z), ENAMEL.lightened(0.05), Basis.IDENTITY, 0.004)
		# A door each side, and one of them ajar.
		var hinge := Vector3(side * (body.x * 0.5 - 0.006), low + body.y * 0.5 - 0.01, body.z * 0.5)
		var swing := Basis(Vector3.UP, side * (1.9 if open and side > 0.0 else 0.0))
		kit.box(hinge + swing * Vector3(-side * 0.161, 0, 0.012), Vector3(0.316, body.y - 0.03, 0.022), STEEL.darkened(0.12), swing, 0.005)
		kit.tube(hinge + swing * Vector3(-side * 0.282, -0.10, 0.040), hinge + swing * Vector3(-side * 0.282, 0.12, 0.040), 0.008, STEEL.lightened(0.1), 8)
		# Side shelves with a rail for the tongs.
		kit.box(Vector3(side * 0.515, 0.775, 0), Vector3(0.32, 0.03, 0.44), STEEL.darkened(0.05), Basis.IDENTITY, 0.008)
		kit.tube(Vector3(side * 0.40, 0.762, 0.245), Vector3(side * 0.655, 0.762, 0.245), 0.008, STEEL, 8)
		kit.box(Vector3(side * 0.42, 0.72, 0.0), Vector3(0.20, 0.018, 0.03), INK, Basis(Vector3.BACK, side * 0.5), 0.0)
		kit.tube(Vector3(side * 0.30, 0.065, -0.17), Vector3(side * 0.345, 0.065, -0.17), 0.065, INK, 16)
		kit.box(Vector3(side * 0.30, 0.05, 0.19), Vector3(0.045, 0.10, 0.045), ENAMEL, Basis.IDENTITY, 0.004)
	# The fire box, with its knobs.
	kit.box(Vector3(0, 0.775, 0), Vector3(0.70, 0.15, 0.50), ENAMEL.lightened(0.04), Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.77, 0.256), Vector3(0.66, 0.095, 0.018), STEEL, Basis.IDENTITY, 0.004)
	for k in 3:
		var knob := Vector3(-0.19 + 0.19 * k, 0.77, 0.264)
		kit.tube(knob, knob + Vector3(0, 0, 0.030), 0.024, INK, 12)
		kit.box(knob + Vector3(0, 0.010, 0.032), Vector3(0.006, 0.022, 0.006), RED, Basis.IDENTITY, 0.0)
	# The grate, seen once the lid is up.
	kit.box(Vector3(0, 0.852, 0), Vector3(0.62, 0.006, 0.42), INK, Basis.IDENTITY, 0.0)
	if open:
		for k in 15:
			kit.tube(Vector3(-0.294 + 0.042 * k, 0.862, -0.20), Vector3(-0.294 + 0.042 * k, 0.862, 0.20), 0.005, STEEL.darkened(0.25), 6)
	# The lid is a barrel vault, hinged at the back.
	var turn := Basis(Vector3.RIGHT, -1.25 if open else 0.0)
	var pin := Vector3(0, 0.86, -0.235)
	const STEPS := 9
	for k in STEPS:
		var way := PI * (k + 0.5) / STEPS
		var at := Vector3(0, sin(way) * 0.215, 0.235 - cos(way) * 0.235)
		var lean := turn * Basis(Vector3.RIGHT, way - PI * 0.5)
		kit.box(pin + turn * at, Vector3(0.70, 0.022, PI * 0.225 / STEPS + 0.012), ENAMEL.lightened(0.02 * (k % 2)), lean, 0.0)
		for side: float in [-1.0, 1.0]:
			# The ends of the vault, closed strip by strip.
			var tall := sin(way) * 0.215
			kit.box(pin + turn * Vector3(side * 0.343, tall * 0.5, at.z), Vector3(0.014, tall, 0.47 / STEPS + 0.002), ENAMEL.lightened(0.05), turn, 0.0)
	var bar := turn * Vector3(0, 0.085, 0.485)
	kit.tube(pin + bar + Vector3(-0.22, 0, 0), pin + bar + Vector3(0.22, 0, 0), 0.012, STEEL.lightened(0.12), 10)
	for side: float in [-1.0, 1.0]:
		kit.tube(pin + bar + Vector3(side * 0.18, 0, 0), pin + turn * Vector3(side * 0.18, 0.09, 0.44), 0.008, STEEL, 8)
	kit.tube(pin + turn * Vector3(0, 0.17, 0.39), pin + turn * Vector3(0, 0.185, 0.41), 0.036, CREAM_DIAL, 14)


const CREAM_DIAL := Color("C9BFA4")


static func _draw_rack(kit: Kit, open: bool) -> void:
	var w := RACK.x
	var h := RACK.y
	var d := RACK.z
	# Corner posts, a solid back and floor, and a sign along the top.
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (w * 0.5 - 0.02), h * 0.5, z * (d * 0.5 - 0.02)), Vector3(0.04, h, 0.04), STEEL.darkened(0.1), Basis.IDENTITY, 0.004)
	kit.box(Vector3(0, h * 0.5, -d * 0.5 + 0.012), Vector3(w - 0.06, h - 0.06, 0.014), BLUE.darkened(0.25), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, h - 0.13, 0), Vector3(w, 0.26, d), BLUE, Basis.IDENTITY, 0.012)
	Props._words(kit, "PROPANE", Vector3(0, h - 0.13, d * 0.5 + 0.004), 0.13, WHITE)
	const SHELVES: Array[float] = [0.10, 0.53, 0.94]
	for y in SHELVES:
		kit.box(Vector3(0, y, 0), Vector3(w - 0.05, 0.025, d - 0.05), STEEL.darkened(0.2), Basis.IDENTITY, 0.0)
	# The sides are wire.
	for x: float in [-1.0, 1.0]:
		_wire(kit, Vector3(x * (w * 0.5 - 0.02), 0, 0), Basis(Vector3.UP, PI * 0.5), d - 0.08, h - 0.30)
	if not open:
		for y in SHELVES:
			for k in 7:
				for row in 2:
					# Some have been sold.
					if (k * 5 + row * 3 + int(y * 100.0)) % 7 != 3:
						small_bottle(kit, Vector3(-0.42 + 0.14 * k, y + 0.012, 0.12 - 0.16 * row), 9)
	var turn := Basis(Vector3.UP, -1.95 if open else 0.0)
	var hinge := Transform3D(turn, Vector3(-w * 0.5 + 0.02, 0, d * 0.5 + 0.004))
	_wire(kit, hinge * Vector3(w * 0.5 - 0.02, 0, 0), turn, w - 0.05, h - 0.30)
	for x: float in [0.015, w - 0.055]:
		kit.box(hinge * Vector3(x, (h - 0.24) * 0.5 + 0.03, 0), Vector3(0.03, h - 0.30, 0.03), STEEL, turn, 0.004)
	for y: float in [0.05, h - 0.29]:
		kit.box(hinge * Vector3(w * 0.5 - 0.02, y, 0), Vector3(w - 0.05, 0.03, 0.03), STEEL, turn, 0.004)
	kit.box(hinge * Vector3(w - 0.10, 0.78, 0.022), Vector3(0.05, 0.12, 0.03), INK, turn, 0.006)


static func _draw_case(kit: Kit, open: bool) -> void:
	var w := CASE.x
	var d := CASE.z
	const LOW := 0.34
	kit.box(Vector3(0, 0.03, 0), Vector3(w - 0.04, 0.06, d - 0.04), INK, Basis.IDENTITY, 0.0)
	for z: float in [-1.0, 1.0]:
		kit.box(Vector3(0, LOW * 0.5 + 0.02, z * (d * 0.5 - 0.0125)), Vector3(w, LOW - 0.04, 0.025), WHITE, Basis.IDENTITY, 0.006)
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * (w * 0.5 - 0.0125), LOW * 0.5 + 0.02, 0), Vector3(0.025, LOW - 0.04, d), WHITE, Basis.IDENTITY, 0.006)
		for z: float in [-1.0, 1.0]:
			kit.box(Vector3(x * (w * 0.5 - 0.03), LOW * 0.5 + 0.02, z * (d * 0.5 - 0.03)), Vector3(0.075, LOW - 0.02, 0.075), INK, Basis.IDENTITY, 0.008)
		kit.box(Vector3(x * 0.36, LOW - 0.02, d * 0.5 + 0.012), Vector3(0.06, 0.09, 0.022), STEEL.darkened(0.15), Basis.IDENTITY, 0.004)
		kit.tube(Vector3(x * (w * 0.5 + 0.03), 0.22, -0.09), Vector3(x * (w * 0.5 + 0.03), 0.22, 0.09), 0.011, STEEL.darkened(0.15), 8)
		for z: float in [-0.09, 0.09]:
			kit.tube(Vector3(x * (w * 0.5 - 0.01), 0.22, z), Vector3(x * (w * 0.5 + 0.03), 0.22, z), 0.009, STEEL.darkened(0.15), 6)
	Props._words(kit, "NOT A", Vector3(0, 0.235, d * 0.5 + 0.002), 0.062, INK)
	Props._words(kit, "FLAMETHROWER", Vector3(0, 0.125, d * 0.5 + 0.002), 0.112, INK)
	# Dark foam, with the shape of what was in it.
	kit.box(Vector3(0, 0.25, 0), Vector3(w - 0.05, 0.02, d - 0.05), INK.lightened(0.06), Basis.IDENTITY, 0.0)
	if open:
		kit.box(Vector3(-0.05, 0.262, 0.02), Vector3(0.98, 0.006, 0.09), INK.darkened(0.55), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0.18, 0.262, -0.06), Vector3(0.11, 0.006, 0.18), INK.darkened(0.55), Basis.IDENTITY, 0.0)
	var turn := Basis(Vector3.RIGHT, -1.75 if open else 0.0)
	var pin := Vector3(0, LOW, -d * 0.5 + 0.01)
	kit.box(pin + turn * Vector3(0, 0.08, d * 0.5 - 0.01), Vector3(w + 0.01, 0.14, d + 0.01), WHITE.lightened(0.04), turn, 0.012)
	for x: float in [-1.0, 1.0]:
		kit.box(pin + turn * Vector3(x * (w * 0.5 - 0.03), 0.08, d * 0.5 - 0.01), Vector3(0.085, 0.15, d + 0.02), INK, turn, 0.008)
	if open:
		# Under the lid.
		Props._words(kit, "SERIOUSLY", pin + turn * Vector3(0, 0.006, d * 0.5 - 0.01), 0.10, INK, turn * Basis(Vector3.RIGHT, PI * 0.5))


## A panel of bars from the floor up, `wide` along its own x.
static func _wire(kit: Kit, at: Vector3, turn: Basis, wide: float, tall: float) -> void:
	var count := roundi(wide / 0.11)
	for k in range(1, count):
		var x := -wide * 0.5 + wide * k / count
		kit.tube(at + turn * Vector3(x, 0.05, 0), at + turn * Vector3(x, tall + 0.02, 0), 0.0055, STEEL, 5)
	for k in 4:
		var y := 0.05 + tall * (k + 0.5) / 4.0
		kit.tube(at + turn * Vector3(-wide * 0.5, y, 0), at + turn * Vector3(wide * 0.5, y, 0), 0.0055, STEEL, 5)


## A tank as carry_pose.gd takes it: by the collar, with its handles where the hands are.
static func in_hands(spent := false) -> Node3D:
	var held := Node3D.new()
	var shown := MeshInstance3D.new()
	shown.mesh = tank(spent)
	shown.material_override = Props.paint()
	shown.position.y = 0.185 - 0.446
	held.add_child(shown)
	return held
