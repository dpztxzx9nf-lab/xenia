extends "res://scripts/arena_depot.gd"
## The Depot's look: a night rail shed of brick and iron under sodium lamps.
## Everything solid, and every gameplay position, still comes from arena_depot.gd, whose
## builders run here with their drawing switched off. Online co-op relies on that, so
## change the layout there and only the looks here. North is -z.

const Kit := preload("res://scripts/map_kit.gd")

const BRICK := Color("A4523C")
const BRICK_DARK := Color("7A3A32")
const TILE := Color("2F5A3C")
const STONE := Color("D8BE93")
const IRON := Color("40304F")
const IRON_DARK := Color("241C30")
const LOCO := Color("2F7D46")
const CREAM := Color("F2DDAE")
const BRASS := Color("E0A63A")
const SIGNAL_RED := Color("C8402C")
const PLUM := Color("6A3550")
const TIMBER := Color("9A6B42")
const TIMBER_DARK := Color("5C3E2E")
const FLAG := Color("77675C")
const RAIL := Color("B9A79A")
const SODIUM := Color("FFB04A")
const PANE := Color("F7A440")
const SLATE := Color("4B3D57")
const TANK := Color("E3BE62")

## Solid for players only: shots, zombies, their routes and the camera pass through.
const PLAYER_ONLY := 1 << 5
const WALL_X := 19.0
const WALL_Z := 17.0
const EAVES := 7.2
## Each roof span: left edge, right edge, ridge height.
const ROOFS := [[-19.6, 7.0, 12.4], [7.0, 19.6, 10.0]]

var _kit: Kit
## While true, the original builders make their solid shapes but draw nothing.
var _hush := false
var _blank: MeshInstance3D


func build(with_navigation: bool) -> void:
	_kit = Kit.new()
	_blank = MeshInstance3D.new()
	super.build(with_navigation)
	var made := _kit.commit(self, Kit.painted(), ["floor", "small", "city", "glow", "glazing"])
	made["glow"].material_override = Kit.glowing(1.25)
	made["city"].material_override = Kit.glowing()


func _exit_tree() -> void:
	if is_instance_valid(_blank):
		_blank.free()


func _box(at: Vector3, size: Vector3, tint: Color, solid := false, glow := false, root: Node3D = self) -> MeshInstance3D:
	if not _hush:
		return super._box(at, size, tint, solid, glow, root)
	if solid:
		_solid(at, size, Basis.IDENTITY, root)
	return _blank


func _sign(text: String, at: Vector3, yaw: float, font_size: int, color: Color, root: Node3D = self) -> void:
	if not _hush:
		super._sign(text, at, yaw, font_size, color, root)


func _brick(low: Vector3, high: Vector3, color: Color, bevel := 0.04) -> void:
	_kit.box((low + high) * 0.5, high - low, color, Basis.IDENTITY, bevel)


func _use(batch: String, shaded := false) -> void:
	_kit.batch = batch
	_kit.ground_shade = shaded


# --- Light ----------------------------------------------------------------------------

func _lights() -> void:
	var env := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("3A2348")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("A58FC4")
	air.ambient_light_energy = 0.82
	WorldGrade.apply(air)
	env.environment = air
	add_child(env)
	# The yard's floodlight mast, shining in through the roof glass.
	var key := DirectionalLight3D.new()
	key.light_color = Color("FFB869")
	key.light_energy = 0.95
	key.rotation_degrees = Vector3(-58, -32, 0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 58.0
	Kit.smooth_shadows(self, key, 3.0)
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
	sky.shader = load("res://shaders/shed_sky.gdshader")
	dome.material_override = sky
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	for at: Vector3 in [Vector3(-12, 5.2, 7.5), Vector3(1, 5.2, 2), Vector3(13, 5.2, 7.5), Vector3(13, 5.2, -11), Vector3(-12, 2.3, -14)]:
		var lamp := OmniLight3D.new()
		lamp.position = at
		lamp.light_color = SODIUM
		lamp.light_energy = 1.7
		lamp.omni_range = 10.5 if at.y > 3.0 else 7.5
		add_child(lamp)
		if at.y > 3.0:
			_pendant(at + Vector3.UP * 0.75)


## An enamel shade hanging from the roof, clear above everyone's head.
func _pendant(at: Vector3) -> void:
	_use("small")
	_kit.tube(at + Vector3.UP * 0.5, Vector3(at.x, 8.2, at.z), 0.025, IRON_DARK, 5)
	_kit.tube(at, at + Vector3.UP * 0.42, 0.62, TILE, 14, 0.14)
	_kit.tube(at + Vector3.UP * 0.4, at + Vector3.UP * 0.58, 0.15, BRASS, 8)
	_use("glow")
	_kit.tube(at + Vector3.UP * 0.02, at + Vector3.UP * 0.05, 0.52, Color("FFE2A8"), 14)


# --- Shed: floor, walls, roof ------------------------------------------------------------

func _shell() -> void:
	_hush = true
	super._shell()
	_hush = false
	_floor()
	for side: float in [-1.0, 1.0]:
		_long_wall(side)
		_end_wall(side)
	_roof()
	_city()


func _floor() -> void:
	_use("floor")
	var dice := RandomNumberGenerator.new()
	dice.seed = 12
	# Stone flags in staggered rows.
	var z := -WALL_Z
	var row := 0
	while z < WALL_Z - 0.01:
		var deep := 1.7
		var x := -WALL_X - (1.2 if row % 2 else 0.0)
		while x < WALL_X:
			var a := maxf(x, -WALL_X)
			var b := minf(x + 2.4, WALL_X)
			var tone := FLAG.lerp(Color("8A7768"), dice.randf() * 0.5).darkened(dice.randf() * 0.10)
			_kit.quad(Vector3(a, 0, z), Vector3(b, 0, z), Vector3(b, 0, z + deep), Vector3(a, 0, z + deep), Vector3.UP, tone)
			_kit.quad(Vector3(a, 0.004, z), Vector3(a + 0.035, 0.004, z), Vector3(a + 0.035, 0.004, z + deep), Vector3(a, 0.004, z + deep), Vector3.UP, FLAG.darkened(0.42))
			x += 2.4
		_kit.quad(Vector3(-WALL_X, 0.004, z), Vector3(WALL_X, 0.004, z), Vector3(WALL_X, 0.004, z + 0.035), Vector3(-WALL_X, 0.004, z + 0.035), Vector3.UP, FLAG.darkened(0.42))
		z += deep
		row += 1
	_track(Vector3(-4.95, 0, -7.6), Vector3(6.7, 0, -7.6))
	_track(Vector3(-11.4, 0, -10.2), Vector3(-11.4, 0, 16.9))
	for spill: Array in [[Vector3(-2.9, 0, -4.9), Vector2(0.8, 0.5), 3], [Vector3(-8.6, 0, 6.4), Vector2(0.6, 1.0), 8], [Vector3(9.8, 0, -1.5), Vector2(1.0, 0.7), 11], [Vector3(-0.6, 0, 5.2), Vector2(0.5, 0.4), 17], [Vector3(16.6, 0, 8.6), Vector2(0.9, 0.6), 21]]:
		_kit.blob(spill[0] + Vector3.UP * 0.026, spill[1], spill[2], FLAG.darkened(0.45))
	# Worn yellow standing line along the platform side of the main road.
	for i in range(-8, 9):
		_kit.quad(Vector3(4.93, 0.012, i * 1.9 - 0.7), Vector3(5.07, 0.012, i * 1.9 - 0.7), Vector3(5.07, 0.012, i * 1.9 + 0.7), Vector3(4.93, 0.012, i * 1.9 + 0.7), Vector3.UP, BRASS)


## Rails set flush in the floor, with timber between them.
func _track(a: Vector3, b: Vector3) -> void:
	var along := (b - a).normalized()
	var across := Vector3(along.z, 0, along.x).abs()
	var length := a.distance_to(b)
	for i in floori(length / 0.62):
		var at := a + along * (i + 0.5) * 0.62
		var size := (along * 0.5 + across * 2.3)
		_flat(at, size, 0.010, TIMBER_DARK.lightened(0.05 * (i % 3)))
	for side: float in [-0.72, 0.72]:
		var middle := (a + b) * 0.5 + across * side
		_flat(middle, along * length + across * 0.26, 0.015, IRON_DARK)
		_flat(middle, along * length + across * 0.09, 0.022, RAIL)


func _flat(at: Vector3, size: Vector3, high: float, tint: Color) -> void:
	var h := size * 0.5
	_kit.quad(Vector3(at.x - h.x, high, at.z - h.z), Vector3(at.x + h.x, high, at.z - h.z), Vector3(at.x + h.x, high, at.z + h.z), Vector3(at.x - h.x, high, at.z + h.z), Vector3.UP, tint)


## Wall surfaces along a line: glazed tiles below, brick above. The face sits on the solid wall.
func _masonry(a: Vector3, b: Vector3, out: Vector3, low: float, high: float, seed_value: int) -> void:
	var along := (b - a).normalized()
	var length := a.distance_to(b)
	var up := Vector3.UP
	_use("walls", true)
	var bands := [[0.0, 1.3, TILE], [1.3, high, BRICK]]
	for band: Array in bands:
		var y0 := maxf(band[0], low)
		var y1 := minf(band[1], high)
		if y1 > y0:
			_kit.quad(a + up * y0, b + up * y0, b + up * y1, a + up * y1, out, band[2])
	if low < 0.1:
		_trim_strip(a, b, out, 0.0, 0.22, 0.05, IRON_DARK)
	if low < 1.3:
		_trim_strip(a, b, out, 1.24, 1.38, 0.05, STONE)
		for i in floori(length / 0.6):
			_kit.quad(a + along * (i * 0.6 + 0.6) + up * 0.24 + out * 0.006, a + along * (i * 0.6 + 0.63) + up * 0.24 + out * 0.006, a + along * (i * 0.6 + 0.63) + up * 1.24 + out * 0.006, a + along * (i * 0.6 + 0.6) + up * 1.24 + out * 0.006, out, TILE.darkened(0.28))
		_kit.quad(a + up * 0.72 + out * 0.006, b + up * 0.72 + out * 0.006, b + up * 0.75 + out * 0.006, a + up * 0.75 + out * 0.006, out, TILE.darkened(0.28))
	# A scatter of odd bricks reads as brickwork without drawing every joint.
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_value
	var used := {}
	for i in roundi(length * maxf(0.0, high - maxf(low, 1.4)) * 1.5):
		var cell := Vector2i(dice.randi_range(0, floori(length / 0.6) - 1), roundi(dice.randf_range(maxf(low, 1.45) - 1.45, high - 1.7) / 0.2))
		if used.has(cell):
			continue
		used[cell] = true
		var at := a + along * (cell.x * 0.6 + (0.02 if cell.y % 2 else 0.0))
		var y := 1.45 + cell.y * 0.2
		var wide := dice.randf_range(0.28, 0.56)
		var tone := BRICK_DARK if dice.randf() < 0.6 else BRICK.lightened(0.13)
		_kit.quad(at + up * y + out * 0.006, at + along * wide + up * y + out * 0.006, at + along * wide + up * (y + 0.16) + out * 0.006, at + up * (y + 0.16) + out * 0.006, out, tone)


func _trim_strip(a: Vector3, b: Vector3, out: Vector3, y0: float, y1: float, deep: float, tint: Color) -> void:
	var size := (b - a).abs() + out.abs() * deep
	size.y = y1 - y0
	_kit.box((a + b) * 0.5 + out * deep * 0.5 + Vector3.UP * (y0 + y1) * 0.5, size, tint, Basis.IDENTITY, 0.0)


## A round-headed window full of sodium light from the yard. The wall behind it is solid.
func _arch_window(at: Vector3, out: Vector3, wide: float, sill: float, spring: float) -> void:
	var side := Vector3(out.z, 0, -out.x)
	var half := wide * 0.5
	var dice := RandomNumberGenerator.new()
	dice.seed = int(at.x * 31.0 + at.z * 7.0) + 900
	var steps := 8
	_use("glow")
	for column in 4:
		var x0 := -half + wide * column / 4.0
		var x1 := x0 + wide / 4.0
		for row in 3:
			var y0 := sill + (spring - sill) * row / 3.0
			var y1 := sill + (spring - sill) * (row + 1) / 3.0
			var tone := PANE.darkened(0.12 + dice.randf() * 0.25) if dice.randf() < 0.72 else IRON.lightened(0.05)
			_kit.quad(at + side * x0 + Vector3.UP * y0 + out * 0.03, at + side * x1 + Vector3.UP * y0 + out * 0.03, at + side * x1 + Vector3.UP * y1 + out * 0.03, at + side * x0 + Vector3.UP * y1 + out * 0.03, out, tone)
	for i in steps:
		var p := _arc_point(PI * i / steps, half)
		var q := _arc_point(PI * (i + 1) / steps, half)
		var centre := at + Vector3.UP * spring + out * 0.03
		_kit._tri(centre, centre + side * p.x + Vector3.UP * p.y, centre + side * q.x + Vector3.UP * q.y, out, PANE.darkened(0.1 + 0.1 * (i % 3)))
	_use("small")
	for column in 5:
		var x := -half + wide * column / 4.0
		_kit.box(at + side * x + Vector3.UP * (sill + spring) * 0.5 + out * 0.05, side.abs() * 0.06 + out.abs() * 0.05 + Vector3.UP * (spring - sill), IRON_DARK, Basis.IDENTITY, 0.0)
	for row in 4:
		_kit.box(at + Vector3.UP * lerpf(sill, spring, row / 3.0) + out * 0.05, side.abs() * wide + out.abs() * 0.05 + Vector3.UP * 0.06, IRON_DARK, Basis.IDENTITY, 0.0)
	_use("walls")
	for i in steps:
		var p := _arc_point(PI * i / steps, half + 0.02)
		var q := _arc_point(PI * (i + 1) / steps, half + 0.02)
		var p2 := _arc_point(PI * i / steps, half + 0.30)
		var q2 := _arc_point(PI * (i + 1) / steps, half + 0.30)
		var base := at + Vector3.UP * spring + out * 0.07
		var tone := STONE if i % 2 else STONE.darkened(0.12)
		_kit.quad(base + side * p.x + Vector3.UP * p.y, base + side * q.x + Vector3.UP * q.y, base + side * q2.x + Vector3.UP * q2.y, base + side * p2.x + Vector3.UP * p2.y, out, tone)
	for x: float in [-half - 0.15, half + 0.15]:
		_kit.box(at + side * x + Vector3.UP * (sill + spring) * 0.5 + out * 0.035, side.abs() * 0.28 + out.abs() * 0.07 + Vector3.UP * (spring - sill), STONE, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3.UP * (sill - 0.09) + out * 0.07, side.abs() * (wide + 0.8) + out.abs() * 0.14 + Vector3.UP * 0.18, STONE, Basis.IDENTITY, 0.03)


func _arc_point(way: float, reach: float) -> Vector2:
	return Vector2(-cos(way) * reach, sin(way) * reach)


## Iron wall column with a stone foot. Above an entrance it starts from a bracket instead.
func _pier(at: Vector3, out: Vector3, from: float) -> void:
	var side := Vector3(out.z, 0, -out.x).abs()
	_use("frame", true)
	_kit.box(at + out * 0.13 + Vector3.UP * (from + EAVES) * 0.5, side * 0.34 + out.abs() * 0.26 + Vector3.UP * (EAVES - from), IRON, Basis.IDENTITY, 0.04)
	_kit.box(at + out * 0.15 + Vector3.UP * (from + 0.18), side * 0.46 + out.abs() * 0.30 + Vector3.UP * 0.36, STONE, Basis.IDENTITY, 0.04)
	_kit.box(at + out * 0.15 + Vector3.UP * 5.86, side * 0.46 + out.abs() * 0.30 + Vector3.UP * 0.2, BRASS.darkened(0.2), Basis.IDENTITY, 0.03)


func _long_wall(side: float) -> void:
	var out := Vector3(-side, 0, 0)
	_masonry(Vector3(side * WALL_X, 0, -WALL_Z), Vector3(side * WALL_X, 0, WALL_Z), out, 0.0, 6.0, 40 + int(side))
	_use("walls")
	# Wall head and outside face, seen only from above.
	_brick(Vector3(side * 19.5 - 0.5, 5.9, -18), Vector3(side * 19.5 + 0.5, EAVES, 18), BRICK, 0.0)
	_brick(Vector3(side * 19.5 - 0.54, 5.98, -18), Vector3(side * 19.5 + 0.54, 6.2, 18), STONE, 0.0)
	_kit.quad(Vector3(side * 20, -0.4, -18), Vector3(side * 20, -0.4, 18), Vector3(side * 20, 6, 18), Vector3(side * 20, 6, -18), -out, BRICK_DARK)
	for z in range(-15, 16, 6):
		_pier(Vector3(side * WALL_X, 0, z), out, 0.0)
	for z: float in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		if side < 0.0 and z < -9.0:
			continue # The upper deck's entrance is here.
		_arch_window(Vector3(side * WALL_X, 0, z), out, 2.7, 3.35, 4.15)
	# Pipe run at head height, broken by nothing.
	_use("small")
	for y: float in [2.92, 3.06]:
		if side > 0.0:
			_kit.tube(Vector3(side * 18.92, y, -16.9), Vector3(side * 18.92, y, 16.9), 0.045, PLUM if y < 3.0 else BRASS.darkened(0.25), 6)


func _end_wall(side: float) -> void:
	var out := Vector3(0, 0, -side)
	_masonry(Vector3(-WALL_X, 0, side * WALL_Z), Vector3(WALL_X, 0, side * WALL_Z), out, 0.0, 6.0, 60 + int(side))
	_use("walls")
	_brick(Vector3(-20, 5.9, side * 17.5 - 0.5), Vector3(20, EAVES, side * 17.5 + 0.5), BRICK, 0.0)
	_brick(Vector3(-20, 5.98, side * 17.5 - 0.54), Vector3(20, 6.2, side * 17.5 + 0.54), STONE, 0.0)
	_kit.quad(Vector3(-20, -0.4, side * 18), Vector3(20, -0.4, side * 18), Vector3(20, 6, side * 18), Vector3(-20, 6, side * 18), -out, BRICK_DARK)
	for x in range(-15, 16, 6):
		_pier(Vector3(x, 0, side * WALL_Z), out, 2.85 if x == 3 else 0.0)
	if side > 0.0:
		_shed_door(Vector3(-11.4, 0, WALL_Z), out, "2")
		for x: float in [-6.0, 0.0, 12.0]:
			_arch_window(Vector3(x, 0, WALL_Z), out, 2.4, 3.45, 4.3)
	else:
		for x: float in [-6.0, 0.0, 12.0]:
			_arch_window(Vector3(x, 0, -WALL_Z), out, 2.4, 3.45, 4.3)


## Tall engine doors, shut. They are painted boards on a solid wall.
func _shed_door(at: Vector3, out: Vector3, number: String) -> void:
	var side := Vector3(out.z, 0, -out.x)
	var flat := side.abs()
	_use("walls", true)
	_kit.box(at + out * 0.03 + Vector3.UP * 2.3, flat * 2.7 + out.abs() * 0.06 + Vector3.UP * 4.6, IRON_DARK, Basis.IDENTITY, 0.0)
	for leaf: float in [-1.0, 1.0]:
		for i in 5:
			_kit.box(at + side * leaf * (0.14 + i * 0.245) + out * 0.06 + Vector3.UP * 2.22, flat * 0.225 + out.abs() * 0.08 + Vector3.UP * 4.3, PLUM.lightened(0.07 * (i % 2)), Basis.IDENTITY, 0.0)
		for y: float in [0.6, 2.3, 4.0]:
			_kit.box(at + side * leaf * 0.63 + out * 0.11 + Vector3.UP * y, flat * 1.2 + out.abs() * 0.05 + Vector3.UP * 0.18, IRON, Basis.IDENTITY, 0.0)
	_kit.box(at + out * 0.08 + Vector3.UP * 4.68, flat * 3.1 + out.abs() * 0.16 + Vector3.UP * 0.34, STONE, Basis.IDENTITY, 0.04)
	for x: float in [-1.45, 1.45]:
		_kit.box(at + side * x + out * 0.06 + Vector3.UP * 2.3, flat * 0.26 + out.abs() * 0.12 + Vector3.UP * 4.6, STONE, Basis.IDENTITY, 0.03)
	_kit.tube(at + Vector3.UP * 3.1 + out * 0.10, at + Vector3.UP * 3.1 + out * 0.15, 0.46, CREAM, 18)
	_sign(number, at + out * 0.17 + Vector3.UP * 3.08, rad_to_deg(atan2(out.x, out.z)), 120, IRON_DARK)


func _roof() -> void:
	for roof: Array in ROOFS:
		var left: float = roof[0]
		var right: float = roof[1]
		var ridge: float = roof[2]
		var middle := (left + right) * 0.5
		var half := (right - left) * 0.5
		for z in range(-15, 16, 6):
			_rib(middle, half, ridge, z)
		for side: float in [-1.0, 1.0]:
			var foot := Vector3(middle + side * half, EAVES, 0)
			var peak := Vector3(middle, ridge, 0)
			var lean := (peak - foot).normalized()
			var normal := Vector3(side * lean.y, absf(lean.x), 0)
			# Slate at the foot, open glazing bars, slate again under the ridge.
			_use("roof")
			for part: Array in [[0.0, 0.26], [0.74, 0.97]]:
				var p := foot.lerp(peak, part[0])
				var q := foot.lerp(peak, part[1])
				for face: float in [0.0, 0.12]:
					_kit.quad(p + normal * face + Vector3(0, 0, -18.2), p + normal * face + Vector3(0, 0, 18.2), q + normal * face + Vector3(0, 0, 18.2), q + normal * face + Vector3(0, 0, -18.2), normal if face > 0.0 else -normal, SLATE if face > 0.0 else TIMBER_DARK.lightened(0.04))
				for i in 24:
					var z := -18.0 + i * 1.5
					_kit.quad(p - normal * 0.02 + Vector3(0, 0, z), p - normal * 0.02 + Vector3(0, 0, z + 0.05), q - normal * 0.02 + Vector3(0, 0, z + 0.05), q - normal * 0.02 + Vector3(0, 0, z), -normal, TIMBER_DARK.darkened(0.3))
			_use("glazing")
			var turn := Basis(Vector3.BACK, atan2(lean.y, lean.x))
			var g0 := foot.lerp(peak, 0.26)
			var g1 := foot.lerp(peak, 0.74)
			for i in 49:
				_kit.box((g0 + g1) * 0.5 + Vector3(0, 0, -18.0 + i * 0.75), Vector3(g0.distance_to(g1), 0.07, 0.045), IRON_DARK, turn, 0.0)
			_use("roof")
			for t: float in [0.02, 0.26, 0.5, 0.74, 0.97]:
				_kit.box(foot.lerp(peak, t) - normal * 0.08, Vector3(0.12, 0.2, 36.4), IRON, turn, 0.0)
		# Smoke louvre along the ridge.
		_kit.box(Vector3(middle, ridge + 0.32, 0), Vector3(1.5, 0.12, 36.4), SLATE, Basis.IDENTITY, 0.0)
		for i in 13:
			for side: float in [-1.0, 1.0]:
				_kit.box(Vector3(middle + side * 0.6, ridge + 0.08, -18.0 + i * 3.0), Vector3(0.1, 0.5, 0.1), IRON, Basis.IDENTITY, 0.0)
		for side: float in [-1.0, 1.0]:
			_gable(middle, half, ridge, side * 17.5)
	# The two roofs meet on a lattice girder over the dividing wall.
	_use("roof")
	for y: float in [6.12, 7.1]:
		_kit.box(Vector3(7.0, y, 0), Vector3(0.4, 0.16, 34.0), IRON, Basis.IDENTITY, 0.0)
	for i in 28:
		var z := -16.8 + i * 1.2
		_kit.box(Vector3(7.0, 6.6, z + 0.6), Vector3(0.12, 0.12, 1.5), IRON, Basis(Vector3.RIGHT, 0.68 if i % 2 else -0.68), 0.0)


## One arched iron rib with its rafters, the shape repeated down the shed.
func _rib(middle: float, half: float, ridge: float, z: float) -> void:
	_use("roof")
	var steps := 12
	var lower: Array[Vector3] = []
	var upper: Array[Vector3] = []
	for i in steps + 1:
		var t := float(i) / steps * 2.0 - 1.0
		lower.append(Vector3(middle + t * (half - 0.35), 6.15 + (ridge - 7.75) * sqrt(maxf(0.0, 1.0 - t * t * 0.98)), z))
		upper.append(Vector3(middle + t * half, lerpf(ridge, EAVES, absf(t)) - 0.2, z))
	for i in steps:
		_bar(lower[i], lower[i + 1], 0.2, 0.26, IRON)
		_bar(upper[i], upper[i + 1], 0.16, 0.22, IRON)
		if i % 2 == 0:
			_bar(lower[i], upper[i + 1], 0.07, 0.07, IRON.lightened(0.08))
		else:
			_bar(upper[i], lower[i + 1], 0.07, 0.07, IRON.lightened(0.08))
		if i > 0:
			_bar(lower[i], upper[i], 0.09, 0.09, IRON.lightened(0.08))
	_use("small")
	for i in range(1, steps):
		_kit.box(lower[i], Vector3(0.24, 0.24, 0.32), BRASS.darkened(0.3), Basis.IDENTITY, 0.0)


func _bar(a: Vector3, b: Vector3, wide: float, tall: float, tint: Color) -> void:
	var along := b - a
	_kit.box((a + b) * 0.5, Vector3(along.length() + 0.04, tall, wide), tint, Basis(Vector3.BACK, atan2(along.y, along.x)), 0.0)


## Fan of glazing bars filling the end of a roof span, open to the night behind.
func _gable(middle: float, half: float, ridge: float, z: float) -> void:
	_use("roof")
	for side: float in [-1.0, 1.0]:
		var foot := Vector3(middle + side * half, EAVES - 0.1, z)
		var peak := Vector3(middle, ridge - 0.1, z)
		var along := peak - foot
		_kit.box((foot + peak) * 0.5 + Vector3.DOWN * 0.28, Vector3(along.length(), 0.62, 0.9), BRICK, Basis(Vector3.BACK, atan2(along.y, along.x)), 0.0)
	_use("glazing")
	var columns := roundi(half * 2.0 / 1.2)
	for i in range(1, columns):
		var x := middle - half + half * 2.0 * i / columns
		var top := lerpf(ridge, EAVES, absf(x - middle) / half) - 0.5
		if top > EAVES + 0.1:
			_kit.box(Vector3(x, (EAVES + top) * 0.5, z), Vector3(0.09 if i % 3 else 0.2, top - EAVES, 0.1), IRON_DARK, Basis.IDENTITY, 0.0)
	var y := EAVES + 1.1
	while y < ridge - 0.7:
		var reach := half * (1.0 - (y - EAVES) / (ridge - EAVES))
		_kit.box(Vector3(middle, y, z), Vector3(reach * 2.0, 0.09, 0.1), IRON_DARK, Basis.IDENTITY, 0.0)
		y += 1.1
	# A few panes still hold their glass and catch the yard lights.
	_use("glow")
	var dice := RandomNumberGenerator.new()
	dice.seed = int(z * 3.0 + half * 10.0) + 400
	for i in columns - 1:
		for row in 4:
			var x0 := middle - half + half * 2.0 * i / columns
			var x1 := x0 + half * 2.0 / columns
			var y0 := EAVES + row * 1.1
			var clear := lerpf(ridge, EAVES, maxf(absf(x0 - middle), absf(x1 - middle)) / half) - 0.6
			if y0 + 1.1 < clear and dice.randf() < 0.34:
				for face: float in [-1.0, 1.0]:
					_kit.quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y0 + 1.1, z), Vector3(x0, y0 + 1.1, z), Vector3(0, 0, face), PANE.darkened(0.25 + dice.randf() * 0.3))


## Chimneys, gasholders and signals beyond the glass, tall enough to show over the walls.
func _city() -> void:
	_use("city")
	var far := Color("4A2745")
	var near := Color("2E1A33")
	_kit.plate(PackedVector2Array([Vector2(-160, -160), Vector2(160, -160), Vector2(160, 160), Vector2(-160, 160)]), -1.0, -0.42, Color("2A1C2E"), false)
	for stack: Array in [[-46, -62, 44], [-30, -78, 52], [12, -66, 40], [44, -58, 48], [70, -20, 46], [64, 34, 40], [22, 66, 46], [-20, 74, 42], [-58, 52, 50], [-74, 4, 44], [-68, -34, 38]]:
		var foot := Vector3(stack[0], 0, stack[1])
		_kit.tube(foot, foot + Vector3.UP * stack[2], 2.3, far, 10, 1.4)
		_kit.tube(foot + Vector3.UP * (stack[2] - 2.0), foot + Vector3.UP * (stack[2] - 0.6), 1.9, near, 10)
		_kit.box(foot + Vector3(4, 7, 3), Vector3(20, 14, 12), near)
		for i in 5:
			_kit.box(foot + Vector3(-3.0 + i * 3.2, 9.0, 3.0 - signf(stack[1]) * 6.05), Vector3(1.3, 2.0, 0.1), PANE.darkened(0.2), Basis.IDENTITY, 0.0)
	for holder: Array in [[-8, -84, 15.0], [82, 8, 13.0], [2, 92, 14.0]]:
		var foot := Vector3(holder[0], 0, holder[1])
		_kit.tube(foot, foot + Vector3.UP * 24.0, holder[2], far.lightened(0.05), 18)
		for i in 9:
			var post: Vector3 = foot + Vector3(cos(TAU * i / 9), 0, sin(TAU * i / 9)) * (holder[2] + 0.8)
			_kit.tube(post, post + Vector3.UP * 32.0, 0.35, near, 5)
	# Yard floodlight masts, the shed's own light.
	for mast: Array in [[-26, -44], [34, -40], [-40, 26], [40, 30]]:
		var foot := Vector3(mast[0], 0, mast[1])
		_kit.lattice(foot, foot + Vector3.UP * 25.0, 1.6, 0.9, 0.09, near, 9)
		_kit.box(foot + Vector3.UP * 25.6, Vector3(4.2, 1.4, 0.5), near, Basis(Vector3.UP, atan2(-foot.x, -foot.z)))
		for i in 4:
			_kit.box(foot + Vector3.UP * 25.6 + Basis(Vector3.UP, atan2(-foot.x, -foot.z)) * Vector3(-1.5 + i, 0, 0.3), Vector3(0.75, 1.0, 0.1), Color("FFE3A6"), Basis(Vector3.UP, atan2(-foot.x, -foot.z)), 0.0)


# --- Dock side ------------------------------------------------------------------------------

func _dock() -> void:
	_hush = true
	super._dock()
	_hush = false
	_locomotive(Vector3(1.6, 0, -7.6))
	_mail_van(Vector3(-11.4, 0, 8.2))
	_buffer_stop(Vector3(2.0, 0, 7.6), false)
	_buffer_stop(Vector3(-2.6, 0, 10.8), true)
	_buffer_stop(Vector3(-12.6, 0, 0.6), false)
	_trunks(Vector3(-16.4, 0, 9.0))
	_trunks(Vector3(4.9, 0, 13.4))
	_mail_sacks(Vector3(-1.2, 0, -13.2))


## A tall boxcab shunter that fills its block: 6.0 long, 5.2 high, 2.4 wide.
func _locomotive(at: Vector3) -> void:
	_use("engine", true)
	_brick(at + Vector3(-2.9, 0.12, -1.02), at + Vector3(2.9, 1.2, 1.02), IRON_DARK, 0.0)
	for side: float in [-1.0, 1.0]:
		var face := at + Vector3(0, 0, side * 1.04)
		for i in 4:
			var hub := face + Vector3(-2.1 + i * 1.4, 0.56, 0)
			_kit.tube(hub, hub + Vector3(0, 0, side * 0.1), 0.55, SIGNAL_RED.darkened(0.2), 18)
			_kit.tube(hub + Vector3(0, 0, side * 0.1), hub + Vector3(0, 0, side * 0.115), 0.43, IRON_DARK, 18)
			for k in 4:
				_kit.box(hub + Vector3(0, 0, side * 0.115), Vector3(0.86, 0.09, 0.03), SIGNAL_RED, Basis(Vector3.BACK, PI * k / 4.0 + 0.3), 0.0)
			_kit.tube(hub + Vector3(0, 0, side * 0.1), hub + Vector3(0, 0, side * 0.15), 0.13, BRASS, 10)
		_kit.box(face + Vector3(0, 0.40, side * 0.135), Vector3(4.5, 0.13, 0.04), CREAM.darkened(0.15), Basis.IDENTITY, 0.0)
	# Buffer beams and buffers at each end.
	for nose: float in [-1.0, 1.0]:
		_kit.box(at + Vector3(nose * 2.72, 1.12, 0), Vector3(0.22, 0.5, 2.36), SIGNAL_RED, Basis.IDENTITY, 0.04)
		for z: float in [-0.75, 0.75]:
			_kit.tube(at + Vector3(nose * 2.8, 1.12, z), at + Vector3(nose * 2.95, 1.12, z), 0.12, IRON_DARK, 10)
			_kit.tube(at + Vector3(nose * 2.93, 1.12, z), at + Vector3(nose * 3.0, 1.12, z), 0.24, IRON, 14)
		_kit.box(at + Vector3(nose * 2.86, 1.05, 0), Vector3(0.12, 0.3, 0.2), IRON_DARK, Basis.IDENTITY, 0.0)
	_kit.ground_shade = false
	_brick(at + Vector3(-2.86, 1.18, -1.18), at + Vector3(2.86, 1.34, 1.18), IRON, 0.03)
	# Body with chamfered cab ends.
	var plan := PackedVector2Array([Vector2(-2.86, -0.72), Vector2(-2.45, -1.13), Vector2(2.45, -1.13), Vector2(2.86, -0.72), Vector2(2.86, 0.72), Vector2(2.45, 1.13), Vector2(-2.45, 1.13), Vector2(-2.86, 0.72)])
	_ring_wall(at, plan, 1.34, 2.25, LOCO)
	_ring_wall(at, plan, 2.25, 2.42, CREAM, 0.025)
	_ring_wall(at, plan, 2.42, 4.15, LOCO.lightened(0.04))
	_ring_wall(at, plan, 4.15, 4.32, CREAM, 0.03)
	# Rounded roof with radiator house, fans, stacks and horns up to the full height.
	var arch := PackedVector3Array()
	for i in 9:
		var way := PI * i / 8.0
		arch.append(Vector3(0, 4.32 + sin(way) * 0.36, -cos(way) * 1.16))
	var first := PackedVector3Array()
	var last := PackedVector3Array()
	for p in arch:
		first.append(at + p + Vector3(-2.86, 0, 0))
		last.append(at + p + Vector3(2.86, 0, 0))
	_kit.skin(first, last, at + Vector3(0, 3.8, 0), [IRON, IRON, IRON.lightened(0.05), IRON.lightened(0.08), IRON.lightened(0.08), IRON.lightened(0.05), IRON, IRON])
	for nose: Array in [[first, -1.0], [last, 1.0]]:
		for i in 8:
			_kit._tri(at + Vector3(nose[1] * 2.86, 4.32, 0), nose[0][i], nose[0][i + 1], Vector3(nose[1], 0, 0), IRON)
	_brick(at + Vector3(-1.9, 4.6, -0.78), at + Vector3(1.9, 5.02, 0.78), IRON, 0.05)
	for i in 3:
		var fan := at + Vector3(-1.2 + i * 1.2, 5.02, 0)
		_kit.tube(fan, fan + Vector3.UP * 0.12, 0.5, IRON_DARK, 16)
		_kit.tube(fan + Vector3.UP * 0.1, fan + Vector3.UP * 0.18, 0.12, BRASS, 8)
	for side: float in [-1.0, 1.0]:
		for i in 9:
			_kit.box(at + Vector3(-1.6 + i * 0.4, 4.81, side * 0.79), Vector3(0.26, 0.3, 0.04), IRON_DARK, Basis.IDENTITY, 0.0)
	for x: float in [-2.35, 2.35]:
		_kit.tube(at + Vector3(x, 4.6, 0.42), at + Vector3(x, 5.18, 0.42), 0.17, IRON_DARK, 10, 0.21)
		_kit.tube(at + Vector3(x - 0.25, 4.86, -0.4), at + Vector3(x + 0.25, 4.86, -0.4), 0.05, BRASS, 8, 0.12)
	for side: float in [-1.0, 1.0]:
		var face := at + Vector3(0, 0, side * 1.13)
		var out := Vector3(0, 0, side)
		for x: float in [-2.02, 2.02]:
			_pane(face + Vector3(x, 3.3, 0), out, Vector2(0.62, 0.8))
			_use("engine")
			_kit.box(face + Vector3(x - signf(x) * 0.62, 2.75, side * 0.012), Vector3(0.5, 2.5, 0.03), LOCO.darkened(0.16), Basis.IDENTITY, 0.0)
			for dx: float in [-0.32, 0.32]:
				_kit.tube(face + Vector3(x - signf(x) * 0.62 + dx, 1.6, side * 0.045), face + Vector3(x - signf(x) * 0.62 + dx, 3.3, side * 0.045), 0.022, BRASS, 5)
		# Engine-room louvres and the name.
		for i in 6:
			_kit.box(face + Vector3(0, 2.72 + i * 0.2, side * 0.02), Vector3(1.75, 0.11, 0.05), LOCO.darkened(0.28), Basis(Vector3.RIGHT, side * 0.35), 0.0)
		_kit.box(face + Vector3(0, 1.8, side * 0.02), Vector3(2.3, 0.46, 0.04), BRASS, Basis.IDENTITY, 0.0)
		_kit.box(face + Vector3(0, 1.8, side * 0.035), Vector3(2.2, 0.36, 0.03), IRON_DARK, Basis.IDENTITY, 0.0)
		_sign("EMBERLINE", face + Vector3(0, 1.79, side * 0.06), 0.0 if side > 0.0 else 180.0, 52, BRASS.lightened(0.2))
	for nose: float in [-1.0, 1.0]:
		var face := at + Vector3(nose * 2.86, 0, 0)
		var out := Vector3(nose, 0, 0)
		for z: float in [-0.36, 0.36]:
			_pane(face + Vector3(0, 3.3, z), out, Vector2(0.56, 0.8))
		_use("engine")
		_kit.tube(face + Vector3(0, 1.86, 0), face + Vector3(nose * 0.1, 1.86, 0), 0.27, BRASS, 16)
		_kit.box(face + Vector3(nose * 0.012, 2.62, 0), Vector3(0.03, 0.3, 0.7), CREAM, Basis.IDENTITY, 0.0)
		_sign("No.7", face + Vector3(nose * 0.035, 2.61, 0), nose * 90.0, 44, IRON_DARK)
		_use("glow")
		_kit.tube(face + Vector3(nose * 0.1, 1.86, 0), face + Vector3(nose * 0.115, 1.86, 0), 0.21, Color("FFF0C4"), 16)
		for z: float in [-0.75, 0.75]:
			_kit.tube(face + Vector3(-nose * 0.02, 1.52, z * 0.8), face + Vector3(nose * 0.04, 1.52, z * 0.8), 0.08, SIGNAL_RED.lightened(0.2), 10)


func _ring_wall(at: Vector3, plan: PackedVector2Array, y0: float, y1: float, tint: Color, proud := 0.0) -> void:
	for i in plan.size():
		var a := plan[i]
		var b := plan[(i + 1) % plan.size()]
		var out := ((a + b) * 0.5).normalized()
		if absf(a.y - b.y) < 0.01:
			out = Vector2(0, signf(a.y))
		elif absf(a.x - b.x) < 0.01:
			out = Vector2(signf(a.x), 0)
		a += out * proud
		b += out * proud
		_kit.quad(at + Vector3(a.x, y0, a.y), at + Vector3(b.x, y0, b.y), at + Vector3(b.x, y1, b.y), at + Vector3(a.x, y1, a.y), Vector3(out.x, 0, out.y), tint)


## A lit window with a dark frame, flat on a face.
func _pane(at: Vector3, out: Vector3, size: Vector2) -> void:
	var side := Vector3(out.z, 0, -out.x).abs()
	_use("small")
	_kit.box(at + out * 0.015, side * (size.x + 0.12) + Vector3.UP * (size.y + 0.12) + out.abs() * 0.03, IRON_DARK, Basis.IDENTITY, 0.0)
	_use("glow")
	_kit.box(at + out * 0.03, side * size.x + Vector3.UP * size.y + out.abs() * 0.03, Color("FFCB73"), Basis.IDENTITY, 0.0)


## Covered mail van standing on the second road; same block turned the other way.
func _mail_van(at: Vector3) -> void:
	_use("engine", true)
	_brick(at + Vector3(-1.0, 0.12, -2.9), at + Vector3(1.0, 1.05, 2.9), IRON_DARK, 0.0)
	for side: float in [-1.0, 1.0]:
		for z: float in [-2.1, -1.0, 1.0, 2.1]:
			var hub := at + Vector3(side * 1.02, 0.5, z)
			_kit.tube(hub, hub + Vector3(side * 0.1, 0, 0), 0.48, IRON, 16)
			_kit.tube(hub + Vector3(side * 0.1, 0, 0), hub + Vector3(side * 0.13, 0, 0), 0.3, IRON_DARK, 12)
			_kit.tube(hub + Vector3(side * 0.12, 0, 0), hub + Vector3(side * 0.16, 0, 0), 0.12, BRASS.darkened(0.2), 8)
		for z: float in [-1.55, 1.55]:
			_kit.box(at + Vector3(side * 1.12, 0.72, z), Vector3(0.1, 0.24, 2.3), IRON, Basis.IDENTITY, 0.03)
	for end: float in [-1.0, 1.0]:
		_kit.box(at + Vector3(0, 1.05, end * 2.78), Vector3(2.3, 0.4, 0.2), IRON, Basis.IDENTITY, 0.04)
		for x: float in [-0.75, 0.75]:
			_kit.tube(at + Vector3(x, 1.05, end * 2.88), at + Vector3(x, 1.05, end * 3.0), 0.22, IRON_DARK, 14)
	_kit.ground_shade = false
	_brick(at + Vector3(-1.1, 1.05, -2.84), at + Vector3(1.1, 4.3, 2.84), PLUM.darkened(0.3), 0.0)
	for side: float in [-1.0, 1.0]:
		for i in 14:
			var tone := Color("D9A24A").darkened(0.05 * ((i * 5) % 3))
			_kit.box(at + Vector3(side * 1.12, 2.72, -2.64 + i * 0.406), Vector3(0.08, 3.1, 0.385), tone, Basis.IDENTITY, 0.0)
		for z: float in [-2.8, -1.02, 1.02, 2.8]:
			_kit.box(at + Vector3(side * 1.155, 2.7, z), Vector3(0.08, 3.2, 0.12), PLUM, Basis.IDENTITY, 0.0)
		for y: float in [1.2, 4.22]:
			_kit.box(at + Vector3(side * 1.155, y, 0), Vector3(0.08, 0.16, 5.7), PLUM, Basis.IDENTITY, 0.0)
		for turn: float in [-0.93, 0.93]:
			_kit.box(at + Vector3(side * 1.16, 2.7, 0), Vector3(0.05, 0.12, 3.3), PLUM, Basis(Vector3.RIGHT, turn), 0.0)
		_kit.box(at + Vector3(side * 1.165, 3.35, side * 1.9), Vector3(0.05, 0.56, 1.5), CREAM, Basis.IDENTITY, 0.0)
		_sign("NIGHT\nMAIL", at + Vector3(side * 1.2, 3.35, side * 1.9), side * 90.0, 40, PLUM)
	for end: float in [-1.0, 1.0]:
		for i in 6:
			_kit.box(at + Vector3(-0.92 + i * 0.368, 2.72, end * 2.86), Vector3(0.345, 3.1, 0.08), Color("D9A24A").darkened(0.06 * (i % 2)), Basis.IDENTITY, 0.0)
		for x: float in [-1.08, 1.08]:
			_kit.box(at + Vector3(x, 2.7, end * 2.88), Vector3(0.14, 3.2, 0.12), PLUM, Basis.IDENTITY, 0.0)
		_kit.box(at + Vector3(0, 3.0, end * 2.91), Vector3(2.2, 0.14, 0.08), PLUM, Basis.IDENTITY, 0.0)
	# Barrel roof with walkway boards and vents.
	var first := PackedVector3Array()
	var last := PackedVector3Array()
	for i in 9:
		var way := PI * i / 8.0
		var p := Vector3(-cos(way) * 1.18, 4.3 + sin(way) * 0.62, 0)
		first.append(at + p + Vector3(0, 0, -2.95))
		last.append(at + p + Vector3(0, 0, 2.95))
	_kit.skin(first, last, at + Vector3(0, 3.8, 0), [SLATE, SLATE, SLATE.lightened(0.05), SLATE.lightened(0.08), SLATE.lightened(0.08), SLATE.lightened(0.05), SLATE, SLATE])
	for end: Array in [[first, -1.0], [last, 1.0]]:
		for i in 8:
			_kit._tri(at + Vector3(0, 4.3, end[1] * 2.95), end[0][i], end[0][i + 1], Vector3(0, 0, end[1]), PLUM)
	_brick(at + Vector3(-0.32, 4.92, -2.9), at + Vector3(0.32, 5.0, 2.9), TIMBER, 0.0)
	for z: float in [-1.7, 0.0, 1.7]:
		_kit.tube(at + Vector3(0.62, 4.7, z), at + Vector3(0.62, 5.16, z), 0.15, IRON, 10, 0.2)
		_kit.tube(at + Vector3(-0.62, 4.7, z), at + Vector3(-0.62, 5.16, z), 0.15, IRON, 10, 0.2)


## Old track-end barrier: sleepers below, a painted beam above, filling the low wall's shape.
func _buffer_stop(at: Vector3, turned: bool) -> void:
	var turn := Basis(Vector3.UP, PI * 0.5) if turned else Basis.IDENTITY
	_use("props", true)
	_kit.box(at + Vector3.UP * 0.12, Vector3(2.8, 0.24, 0.66), TIMBER_DARK, turn, 0.04)
	for x: float in [-1.0, 0.0, 1.0]:
		_kit.box(at + turn * Vector3(x, 0.13, 0), Vector3(0.12, 0.25, 0.67), IRON, turn, 0.0)
	_kit.box(at + Vector3.UP * 0.42, Vector3(2.76, 0.40, 0.3), TIMBER, turn, 0.03)
	_kit.box(at + Vector3.UP * 0.8, Vector3(2.8, 0.40, 0.36), CREAM, turn, 0.04)
	for i in 4:
		_kit.box(at + turn * Vector3(-1.05 + i * 0.7, 0.8, 0), Vector3(0.35, 0.405, 0.37), SIGNAL_RED, turn, 0.0)
	for x: float in [-1.22, 1.22]:
		_kit.box(at + turn * Vector3(x, 0.525, 0), Vector3(0.16, 0.99, 0.39), IRON, turn, 0.0)
	for x: float in [-1.22, 1.22]:
		for side: float in [-1.0, 1.0]:
			_kit.tube(at + turn * Vector3(x, 0.8, side * 0.18), at + turn * Vector3(x, 0.8, side * 0.21), 0.05, BRASS, 6)


## Travelling trunks and a parcel, one to each solid crate.
func _trunks(at: Vector3, count := 3) -> void:
	_use("props", at.y < 1.0)
	for i in count:
		var spot := at + Vector3(0.0, 0.55, (i - 0.5) * 1.25)
		var size := Vector3.ONE * 1.1
		if i == 2:
			spot = at + Vector3(0.1, 1.45, 0.05)
			size = Vector3(0.9, 0.7, 0.9)
		var skin: Color = [PLUM.lightened(0.08), TIMBER, Color("C98A4B")][i]
		_kit.box(spot, size - Vector3.ONE * 0.05, skin, Basis.IDENTITY, 0.05)
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				_kit.box(spot + Vector3(x * (size.x - 0.1), 0, z * (size.z - 0.1)), Vector3(0.13, size.y + 0.01, 0.13), BRASS.darkened(0.15) if i == 0 else TIMBER_DARK, Basis.IDENTITY, 0.02)
		for y: float in [-0.5, 0.5]:
			_kit.box(spot + Vector3(0, y * (size.y - 0.12), 0), Vector3(size.x + 0.02, 0.1, size.z + 0.02), TIMBER_DARK if i else PLUM.darkened(0.35), Basis.IDENTITY, 0.0)
		if i < 2:
			for z: float in [-0.25, 0.25]:
				_kit.box(spot + Vector3(0, 0, z), Vector3(size.x + 0.03, size.y + 0.03, 0.09), TIMBER_DARK if i == 0 else CREAM.darkened(0.2), Basis.IDENTITY, 0.0)


func _mail_sacks(at: Vector3) -> void:
	_use("props", true)
	for i in 4:
		_kit.box(at + Vector3(-0.53 + i * 0.353, 0.13, 0), Vector3(0.3, 0.06, 1.2), TIMBER, Basis.IDENTITY, 0.0)
	for z: float in [-0.5, 0.0, 0.5]:
		_kit.box(at + Vector3(0, 0.05, z), Vector3(1.4, 0.1, 0.14), TIMBER_DARK, Basis.IDENTITY, 0.0)
	for layer in 3:
		for i in 2:
			var tone := Color("D9C39A").darkened(0.09 * ((layer + i) % 3))
			_kit.box(at + Vector3((i - 0.5) * 0.64, 0.28 + layer * 0.25, 0), Vector3(0.63, 0.26, 1.04), tone, Basis.IDENTITY, 0.12)
			_kit.box(at + Vector3((i - 0.5) * 0.64, 0.28 + layer * 0.25, 0.3), Vector3(0.64, 0.2, 0.05), SIGNAL_RED, Basis.IDENTITY, 0.0)


# --- Loading bay -------------------------------------------------------------------------------

func _bay() -> void:
	_hush = true
	super._bay()
	_hush = false
	for piece: Array in [[-17.0, -12.0], [-9.0, 2.0], [5.0, 17.0]]:
		for side: float in [-1.0, 1.0]:
			_masonry(Vector3(7.0 + side * 0.25, 0, piece[0]), Vector3(7.0 + side * 0.25, 0, piece[1]), Vector3(side, 0, 0), 0.0, 6.0, int(piece[0] * 3.0 + side) + 200)
		_use("frame", true)
		for z: float in piece:
			if absf(z) < 16.0:
				_kit.box(Vector3(7.0, 1.4, z), Vector3(0.62, 2.8, 0.3), STONE, Basis.IDENTITY, 0.05)
	_use("walls")
	_brick(Vector3(6.72, 5.9, -17), Vector3(7.28, 6.06, 17), STONE, 0.0)
	for z: float in [-10.5, 3.5]:
		for side: float in [-1.0, 1.0]:
			_masonry(Vector3(7.0 + side * 0.25, 0, z - 1.5), Vector3(7.0 + side * 0.25, 0, z + 1.5), Vector3(side, 0, 0), 2.8, 6.0, int(z * 5.0 + side) + 300)
		_use("frame")
		_kit.box(Vector3(7.0, 3.02, z), Vector3(0.62, 0.44, 3.5), IRON, Basis.IDENTITY, 0.04)
		_kit.quad(Vector3(6.75, 2.8, z - 1.5), Vector3(7.25, 2.8, z - 1.5), Vector3(7.25, 2.8, z + 1.5), Vector3(6.75, 2.8, z + 1.5), Vector3.DOWN, IRON_DARK)
		for side: float in [-1.0, 1.0]:
			for i in 7:
				_kit.tube(Vector3(7.0 + side * 0.31, 3.02, z - 1.5 + i * 0.5), Vector3(7.0 + side * 0.34, 3.02, z - 1.5 + i * 0.5), 0.05, BRASS, 6)
			_plaque(Vector3(7.0 + side * 0.25, 3.75, z), Vector3(side, 0, 0), "GOODS" if side < 0.0 else "ENGINES", 2.0)
	_shed_door(Vector3(6.75, 0, -7.6), Vector3(-1, 0, 0), "1")
	_sign("NIGHT FREIGHT", Vector3(6.735, 4.55, 10.9), -90.0, 260, CREAM)
	_sign("COAL  ·  MAIL  ·  PARCELS", Vector3(6.735, 3.4, 10.9), -90.0, 120, CREAM.darkened(0.15))
	_station_clock(Vector3(7.25, 4.3, -3.0))
	_water_tower(Vector3(13.2, 0, -4.6))
	_shed_office(Vector3(14.4, 0, 14.6))
	_buffer_stop(Vector3(11.6, 0, 6.6), true)
	_buffer_stop(Vector3(10.4, 0, -13.0), false)
	_trunks(Vector3(17.2, 0, 3.6))
	_mail_sacks(Vector3(16.4, 0, -10.6))


func _plaque(at: Vector3, out: Vector3, words: String, wide: float) -> void:
	var side := Vector3(out.z, 0, -out.x).abs()
	_use("small")
	_kit.box(at + out * 0.03, side * wide + Vector3.UP * 0.62 + out.abs() * 0.06, CREAM, Basis.IDENTITY, 0.02)
	_kit.box(at + out * 0.045, side * (wide - 0.12) + Vector3.UP * 0.5 + out.abs() * 0.06, TILE.darkened(0.2), Basis.IDENTITY, 0.0)
	_sign(words, at + out * 0.085, rad_to_deg(atan2(out.x, out.z)), 58, CREAM)


func _station_clock(at: Vector3) -> void:
	_use("small")
	_kit.tube(at, at + Vector3(0.12, 0, 0), 0.82, IRON_DARK, 24)
	_kit.tube(at + Vector3(0.1, 0, 0), at + Vector3(0.14, 0, 0), 0.76, BRASS, 24)
	_use("glow")
	_kit.tube(at + Vector3(0.12, 0, 0), at + Vector3(0.15, 0, 0), 0.68, Color("FFE9BD"), 24)
	_use("small")
	for i in 12:
		var way := TAU * i / 12.0
		_kit.box(at + Vector3(0.155, cos(way) * 0.57, sin(way) * 0.57), Vector3(0.02, 0.14, 0.045), IRON_DARK, Basis(Vector3.RIGHT, way), 0.0)
	_kit.box(at + Vector3(0.165, 0.2, 0.05), Vector3(0.02, 0.46, 0.06), IRON_DARK, Basis(Vector3.RIGHT, 0.24), 0.0)
	_kit.box(at + Vector3(0.17, -0.09, -0.12), Vector3(0.02, 0.34, 0.08), IRON_DARK, Basis(Vector3.RIGHT, 0.9), 0.0)


## Engine water tank on a brick base: 2.4 wide, 5.2 high, 6.0 long.
func _water_tower(at: Vector3) -> void:
	_use("engine", true)
	_brick(at + Vector3(-1.18, 0, -2.98), at + Vector3(1.18, 2.5, 2.98), BRICK, 0.03)
	_brick(at + Vector3(-1.2, 0, -3.0), at + Vector3(1.2, 0.3, 3.0), IRON_DARK, 0.03)
	for side: float in [-1.0, 1.0]:
		for z: float in [-1.9, 0.0, 1.9]:
			var foot := at + Vector3(side * 1.185, 0.3, z)
			_kit.box(foot + Vector3(0, 0.75, 0), Vector3(0.03, 1.5, 1.2), BRICK_DARK.darkened(0.3), Basis.IDENTITY, 0.0)
			for i in 6:
				var p := _arc_point(PI * i / 6, 0.6)
				var q := _arc_point(PI * (i + 1) / 6, 0.6)
				var p2 := p * 1.28
				var q2 := q * 1.28
				var base := foot + Vector3(side * 0.018, 1.5, 0)
				_kit._tri(base - Vector3(side * 0.004, 0, 0), base + Vector3(0, p.y, p.x), base + Vector3(0, q.y, q.x), Vector3(side, 0, 0), BRICK_DARK.darkened(0.3))
				_kit.quad(base + Vector3(0, p.y, p.x), base + Vector3(0, q.y, q.x), base + Vector3(0, q2.y, q2.x), base + Vector3(0, p2.y, p2.x), Vector3(side, 0, 0), STONE.darkened(0.1 * (i % 2)))
	_kit.ground_shade = false
	_brick(at + Vector3(-1.22, 2.42, -3.02), at + Vector3(1.22, 2.6, 3.02), STONE, 0.03)
	# Bolted tank plates.
	_brick(at + Vector3(-1.12, 2.6, -2.92), at + Vector3(1.12, 5.06, 2.92), TANK.darkened(0.25), 0.0)
	for side: float in [-1.0, 1.0]:
		for row in 2:
			for i in 5:
				var plate := at + Vector3(side * 1.13, 3.21 + row * 1.2, -2.32 + i * 1.16)
				_kit.box(plate, Vector3(0.07, 1.08, 1.04), TANK.darkened(0.06 * ((i + row) % 2)), Basis.IDENTITY, 0.03)
				for turn: float in [-0.8, 0.8]:
					_kit.box(plate + Vector3(side * 0.03, 0, 0), Vector3(0.04, 0.07, 1.2), TANK.darkened(0.3), Basis(Vector3.RIGHT, turn), 0.0)
	for end: float in [-1.0, 1.0]:
		for row in 2:
			for i in 2:
				var plate := at + Vector3(-0.56 + i * 1.12, 3.21 + row * 1.2, end * 2.93)
				_kit.box(plate, Vector3(1.02, 1.08, 0.07), TANK.darkened(0.06 * ((i + row) % 2)), Basis.IDENTITY, 0.03)
				for turn: float in [-0.8, 0.8]:
					_kit.box(plate + Vector3(0, 0, end * 0.03), Vector3(1.2, 0.07, 0.04), TANK.darkened(0.3), Basis(Vector3.BACK, turn), 0.0)
	_brick(at + Vector3(-1.2, 5.02, -3.0), at + Vector3(1.2, 5.2, 3.0), IRON, 0.03)
	_use("small")
	for z: float in [-2.65, 2.65]:
		_kit.tube(at + Vector3(-1.17, 0.3, z), at + Vector3(-1.17, 2.6, z), 0.07, BRASS.darkened(0.2), 8)
	# Depth gauge.
	_kit.box(at + Vector3(-1.19, 3.8, 0), Vector3(0.04, 2.1, 0.34), CREAM, Basis.IDENTITY, 0.0)
	for i in 9:
		_kit.box(at + Vector3(-1.215, 2.95 + i * 0.21, 0.05 if i % 2 else 0.0), Vector3(0.02, 0.035, 0.14 if i % 2 else 0.26), IRON_DARK, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(-1.22, 4.2, -0.1), Vector3(0.03, 0.12, 0.2), SIGNAL_RED, Basis.IDENTITY, 0.0)


## Two-storey timber office: 6.0 wide, 5.2 high, 2.4 deep, facing north.
func _shed_office(at: Vector3) -> void:
	_use("engine", true)
	_brick(at + Vector3(-2.9, 0, -1.12), at + Vector3(2.9, 2.6, 1.15), TILE, 0.0)
	_brick(at + Vector3(-2.98, 0, -1.19), at + Vector3(2.98, 0.34, 1.19), IRON_DARK, 0.03)
	for i in 15:
		_kit.box(at + Vector3(-2.8 + i * 0.4, 1.3, -1.13), Vector3(0.37, 2.2, 0.05), TILE.lightened(0.06 * (i % 2)), Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			_kit.box(at + Vector3(side * 2.91, 1.3, -0.95 + i * 0.38), Vector3(0.05, 2.2, 0.35), TILE.lightened(0.06 * (i % 2)), Basis.IDENTITY, 0.0)
	_kit.ground_shade = false
	_brick(at + Vector3(-3.0, 2.5, -1.2), at + Vector3(3.0, 2.72, 1.2), CREAM, 0.03)
	_brick(at + Vector3(-2.92, 2.72, -1.13), at + Vector3(2.92, 4.7, 1.16), CREAM.darkened(0.12), 0.0)
	for x: float in [-2.9, -1.45, 0.0, 1.45, 2.9]:
		_kit.box(at + Vector3(x, 3.7, -1.14), Vector3(0.16, 2.0, 0.08), PLUM, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		for z: float in [-1.1, 0.0, 1.1]:
			_kit.box(at + Vector3(side * 2.94, 3.7, z), Vector3(0.08, 2.0, 0.16), PLUM, Basis.IDENTITY, 0.0)
		_pane(at + Vector3(side * 2.92, 3.75, -0.55), Vector3(side, 0, 0), Vector2(0.7, 0.9))
		_use("engine")
	_brick(at + Vector3(-3.0, 4.66, -1.2), at + Vector3(3.0, 4.84, 1.2), PLUM, 0.03)
	_brick(at + Vector3(-2.96, 4.84, -1.16), at + Vector3(2.96, 5.2, 1.16), SLATE, 0.08)
	for x: float in [-2.17, -0.72, 0.72, 2.17]:
		_pane(at + Vector3(x, 3.78, -1.13), Vector3(0, 0, -1), Vector2(1.0, 1.05))
	_pane(at + Vector3(-1.9, 1.55, -1.155), Vector3(0, 0, -1), Vector2(1.2, 0.9))
	_pane(at + Vector3(1.9, 1.55, -1.155), Vector3(0, 0, -1), Vector2(1.2, 0.9))
	_use("small")
	for x: float in [-2.17, -0.72, 0.72, 2.17]:
		_kit.box(at + Vector3(x, 3.78, -1.18), Vector3(0.05, 1.05, 0.03), PLUM, Basis.IDENTITY, 0.0)
		_kit.box(at + Vector3(x, 3.95, -1.18), Vector3(1.0, 0.05, 0.03), PLUM, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(0, 1.2, -1.185), Vector3(1.15, 2.3, 0.06), CREAM, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(0, 1.17, -1.205), Vector3(0.95, 2.15, 0.05), PLUM, Basis.IDENTITY, 0.0)
	_kit.tube(at + Vector3(0.34, 1.1, -1.22), at + Vector3(0.34, 1.1, -1.27), 0.05, BRASS, 8)
	_sign("SHEDMASTER", at + Vector3(0, 2.61, -1.215), 180.0, 34, IRON_DARK)


# --- Upper deck ----------------------------------------------------------------------------------

func _deck() -> void:
	_hush = true
	super._deck()
	_hush = false
	_use("frame")
	_brick(Vector3(-19, 2.72, -17), Vector3(-5, 2.94, -10.5), IRON.darkened(0.1), 0.0)
	for i in 19:
		var tone := TIMBER.darkened(0.07 * ((i * 3) % 4))
		_brick(Vector3(-19, 2.94, -17.0 + i * 0.342), Vector3(-5, 3.0, -16.68 + i * 0.342), tone, 0.0)
	for i in 10:
		_brick(Vector3(-18.6 + i * 1.45, 2.70, -16.9), Vector3(-18.44 + i * 1.45, 2.74, -10.6), IRON_DARK, 0.0)
	_brick(Vector3(-19, 2.68, -10.52), Vector3(-5, 3.02, -10.42), CREAM, 0.0)
	_brick(Vector3(-5.06, 2.68, -17), Vector3(-4.96, 3.02, -10.5), CREAM, 0.0)
	for i in 14:
		_brick(Vector3(-18.7 + i * 1.0, 2.72, -10.44), Vector3(-18.25 + i * 1.0, 2.98, -10.40), SIGNAL_RED, 0.0)
	_use("frame", true)
	for x: float in [-15.5, -10.0, -5.3]:
		var foot := Vector3(x, 0, -10.8)
		_kit.box(foot + Vector3.UP * 0.2, Vector3(0.36, 0.4, 0.36), STONE, Basis.IDENTITY, 0.04)
		_kit.tube(foot + Vector3.UP * 0.4, foot + Vector3.UP * 2.42, 0.18, IRON, 10, 0.15)
		_kit.box(foot + Vector3.UP * 0.62, Vector3(0.38, 0.08, 0.38), BRASS.darkened(0.2), Basis.IDENTITY, 0.02)
		_kit.box(foot + Vector3.UP * 2.56, Vector3(0.4, 0.28, 0.4), BRASS.darkened(0.2), Basis.IDENTITY, 0.05)
	_railing(Vector3(-13.5, 3, -10.6), 11.0, false)
	_railing(Vector3(-5.1, 3, -13.8), 6.4, true)
	# Ramp between riveted plate girders.
	var tilt := Basis(Vector3.RIGHT, atan2(3.0, 9.0))
	var length := sqrt(90.0)
	var middle := Vector3(-6.6, 1.5, -6.0)
	_use("frame")
	_kit.box(middle - tilt.y * 0.17, Vector3(2.8, 0.26, length), IRON.darkened(0.1), tilt, 0.0)
	for i in 23:
		_kit.box(middle + tilt * Vector3(0, -0.02, (i - 11) * 0.412), Vector3(2.8, 0.04, 0.38), TIMBER.darkened(0.06 * (i % 3)), tilt, 0.0)
	for x: float in [-8.1, -5.1]:
		var centre := Vector3(x, 1.5, -6.0) + tilt.y * 1.05
		_kit.box(centre, Vector3(0.12, 2.68, length), IRON.lightened(0.06), tilt, 0.0)
		for side: float in [-1.0, 1.0]:
			for i in 9:
				_kit.box(centre + tilt * Vector3(side * 0.08, 0, (i - 4) * 1.14), Vector3(0.06, 2.62, 0.12), IRON, tilt, 0.0)
			for y: float in [-1.22, 1.22]:
				_kit.box(centre + tilt * Vector3(side * 0.08, y, 0), Vector3(0.07, 0.2, length), IRON, tilt, 0.0)
		_kit.box(Vector3(x, 1.5, -6.0) + tilt.y * 2.42, Vector3(0.28, 0.12, length), CREAM, tilt, 0.0)
		_cresting(Vector3(x, 1.5, -6.0) + tilt.y * 2.46, length, tilt)
	_pockets()
	# Nobody climbs from the deck rail onto the locomotive, and from there onto the other roofs.
	_keep_off(Vector3(1.6, 6.6, -7.6), Vector3(6.1, 2.9, 2.5), Basis.IDENTITY)
	_trunks(Vector3(-17.0, 3, -15.6), 1)


## Narrow gaps where a player could stand with no zombie able to follow or reach in.
func _pockets() -> void:
	# Behind the coal wagon: stacked sleepers shut both ends.
	_keep_off(Vector3(14.4, 1.35, 16.4), Vector3(6.0, 2.7, 1.2), Basis.IDENTITY)
	for x: float in [11.52, 17.28]:
		_sleepers(Vector3(x, 0, 16.4), 9, 1.2, true)
	# The low end under the ramp.
	_keep_off(Vector3(-6.6, 0.9, -7.7), Vector3(2.8, 1.8, 1.6), Basis.IDENTITY)
	_sleepers(Vector3(-6.6, 0, -8.36), 6, 2.76, false)
	# Behind the shop counter, and the slot between the bay crates and the wall.
	_keep_off(SUPPLY + Vector3(0, 0.5, 0.7), Vector3(3.6, 1.0, 0.6), Basis.IDENTITY)
	_keep_off(Vector3(18.3, 1.95, 3.6), Vector3(1.5, 3.9, 1.7), Basis.IDENTITY)
	for z: float in [2.87, 3.24, 3.6, 3.97, 4.33]:
		_sleepers(Vector3(18.4, 0, z), 3 if z < 3.0 or z > 4.0 else 4, 1.16, false)


func _sleepers(at: Vector3, rows: int, length: float, turned: bool) -> void:
	_use("props", true)
	for i in rows:
		var size := Vector3(length - 0.06 * (i % 2), 0.28, 0.24)
		_kit.box(at + Vector3(0, 0.15 + i * 0.3, 0), Vector3(size.z, size.y, size.x) if turned else size, TIMBER.darkened(0.08 * ((i * 2) % 3)), Basis.IDENTITY, 0.02)
	_use("frame")


## Spear railing along the top of a ramp wall. Zombies cannot reach a player up there.
func _cresting(at: Vector3, length: float, tilt: Basis) -> void:
	for i in 9:
		var foot := at + tilt * Vector3(0, 0, (i - 4) * 1.14)
		_kit.box(foot + tilt.y * 0.95, Vector3(0.08, 1.9, 0.08), IRON, tilt, 0.0)
		_kit.box(foot + tilt.y * 1.94, Vector3(0.13, 0.13, 0.13), BRASS.darkened(0.2), tilt, 0.03)
	for i in 33:
		if i % 4:
			_kit.box(at + tilt * Vector3(0, 0.86, (i - 16) * 0.285), Vector3(0.028, 1.72, 0.028), IRON, tilt, 0.0)
	for y: float in [0.3, 1.5]:
		_kit.box(at + tilt.y * y, Vector3(0.05, 0.06, length - 0.3), IRON, tilt, 0.0)
	_keep_off(at + tilt.y * 0.95, Vector3(0.2, 2.0, length), tilt)


func _keep_off(at: Vector3, size: Vector3, turn: Basis) -> void:
	_solid(at, size, turn, self)
	(get_child(-1) as StaticBody3D).collision_layer = PLAYER_ONLY


func _railing(at: Vector3, length: float, turned: bool) -> void:
	var turn := Basis(Vector3.UP, PI * 0.5) if turned else Basis.IDENTITY
	_use("frame")
	_kit.box(at + Vector3.UP * 0.98, Vector3(length, 0.07, 0.1), CREAM, turn, 0.0)
	for y: float in [0.12, 0.55]:
		_kit.box(at + Vector3.UP * y, Vector3(length, 0.05, 0.05), IRON, turn, 0.0)
	for i in roundi(length / 0.32) + 1:
		var x := -length * 0.5 + length * i / roundf(length / 0.32)
		var stout := i % 5 == 0
		_kit.box(at + turn * Vector3(x, 0.49, 0), Vector3(0.09, 0.98, 0.09) if stout else Vector3(0.028, 0.92, 0.028), IRON, turn, 0.0)


# --- Shop, entrances and gates ---------------------------------------------------------------------

func _supply() -> void:
	var at := SUPPLY
	_solid(at + Vector3(0, 0.5, 0), Vector3(3.2, 1.0, 0.8), Basis.IDENTITY, self)
	_use("props", true)
	_brick(at + Vector3(-1.6, 0, -0.38), at + Vector3(1.6, 0.98, 0.4), TILE, 0.0)
	for i in 4:
		_kit.box(at + Vector3(-1.2 + i * 0.8, 0.52, -0.39), Vector3(0.62, 0.62, 0.04), CREAM, Basis.IDENTITY, 0.0)
		_kit.box(at + Vector3(-1.2 + i * 0.8, 0.52, -0.40), Vector3(0.48, 0.48, 0.04), TILE.lightened(0.08), Basis.IDENTITY, 0.0)
	_brick(at + Vector3(-1.7, 0.98, -0.47), at + Vector3(1.7, 1.07, 0.47), TIMBER, 0.02)
	_kit.ground_shade = false
	_brick(at + Vector3(-1.8, 0.3, 0.62), at + Vector3(1.8, 3.5, 0.86), PLUM.darkened(0.25), 0.0)
	for x: float in [-1.75, 1.75]:
		_brick(at + Vector3(x - 0.09, 0, 0.42), at + Vector3(x + 0.09, 3.54, 0.9), TILE, 0.03)
	var goods := [SIGNAL_RED, CREAM, BRASS, LOCO, Color("C98A4B"), PLUM.lightened(0.15)]
	for row in 3:
		var y := 1.3 + row * 0.5
		_brick(at + Vector3(-1.66, y - 0.04, 0.3), at + Vector3(1.66, y, 0.66), TIMBER, 0.0)
		for i in 7:
			var spot := at + Vector3(-1.38 + i * 0.46, y, 0.46)
			var tint: Color = goods[(i * 2 + row * 3) % goods.size()]
			if (i + row) % 3 == 1:
				_kit.tube(spot, spot + Vector3.UP * 0.3, 0.12, tint, 10)
			else:
				_kit.box(spot + Vector3.UP * 0.15, Vector3(0.34, 0.3, 0.28), tint, Basis.IDENTITY, 0.02)
				_kit.box(spot + Vector3.UP * 0.15, Vector3(0.05, 0.31, 0.29), CREAM.darkened(0.25), Basis.IDENTITY, 0.0)
	# Scalloped canopy over the counter, above head height.
	for i in 9:
		var x := -1.8 + i * 0.4
		var tint := CREAM if i % 2 else SIGNAL_RED
		var y0 := 3.62
		_kit.quad(at + Vector3(x, y0, 0.86), at + Vector3(x + 0.4, y0, 0.86), at + Vector3(x + 0.4, 3.26, -0.5), at + Vector3(x, 3.26, -0.5), Vector3(0, 1, -0.3), tint)
		_kit.quad(at + Vector3(x, y0 - 0.02, 0.86), at + Vector3(x + 0.4, y0 - 0.02, 0.86), at + Vector3(x + 0.4, 3.24, -0.5), at + Vector3(x, 3.24, -0.5), Vector3(0, -1, 0.3), tint.darkened(0.2))
	_brick(at + Vector3(-1.84, 2.98, -0.56), at + Vector3(1.84, 3.48, -0.48), TILE.darkened(0.2), 0.02)
	_brick(at + Vector3(-1.88, 3.46, -0.58), at + Vector3(1.88, 3.53, -0.46), BRASS, 0.0)
	_sign("SUPPLIES", at + Vector3(0, 3.22, -0.575), 180.0, 74, CREAM)
	var lamp := OmniLight3D.new()
	lamp.position = at + Vector3(0, 2.3, -1.0)
	lamp.light_color = Color("FFE0A8")
	lamp.light_energy = 1.5
	lamp.omni_range = 5.0
	add_child(lamp)


## A bricked-up service arch the dead have broken open.
func _opening(at: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	var back := -0.62
	_use("ports")
	_kit.box(at + turn * Vector3(0, 1.25, back), Vector3(1.9, 2.5, 0.06), Color("0B0710"), turn, 0.0)
	for side: float in [-1.0, 1.0]:
		for i in 6:
			_kit.box(at + turn * Vector3(side * (1.08 + 0.05 * (i % 2)), 0.21 + i * 0.42, back + 0.08), Vector3(0.34 + 0.1 * (i % 2), 0.4, 0.2), STONE.darkened(0.12 * ((i + int(side)) % 2)), turn, 0.03)
	_kit.box(at + turn * Vector3(0, 2.62, back + 0.09), Vector3(2.7, 0.3, 0.22), STONE, turn, 0.04)
	_kit.box(at + turn * Vector3(0, 2.62, back + 0.12), Vector3(0.36, 0.42, 0.24), STONE.lightened(0.1), turn, 0.04)
	# Ragged brick left round the hole.
	for lump: Array in [[-0.78, 2.28, 0.36], [-0.86, 1.95, 0.2], [0.7, 2.34, 0.5], [0.86, 2.08, 0.2], [0.84, 0.14, 0.24], [-0.8, 0.12, 0.34], [-0.88, 0.36, 0.18]]:
		_kit.box(at + turn * Vector3(lump[0], lump[1], back + 0.05), Vector3(lump[2], 0.24, 0.1), BRICK if lump[1] > 1.0 else BRICK_DARK, turn, 0.0)
	_kit.box(at + turn * Vector3(-0.35, 2.05, back + 0.12), Vector3(1.3, 0.16, 0.05), TIMBER, turn * Basis(Vector3.BACK, 0.22), 0.0)


func _shutter(at: Vector3, index: int) -> Node3D:
	_hush = true
	var root := super._shutter(at, index)
	_hush = false
	var door: Dictionary = doors[index]
	var across := index == 0
	var turn := Basis(Vector3.UP, PI * 0.5) if across else Basis.IDENTITY
	var wide := 3.0 if across else 2.8
	var panel := Kit.new()
	panel.ground_shade = false
	for i in 14:
		panel.box(Vector3(0, 0.1 + i * 0.2, 0), Vector3(wide, 0.19, 0.18 if i % 2 else 0.21), LOCO.darkened(0.12) if i % 2 else LOCO.darkened(0.02), turn, 0.0)
	panel.box(Vector3(0, 0.09, 0), Vector3(wide, 0.18, 0.26), IRON_DARK, turn, 0.0)
	panel.box(Vector3(0, 1.56, 0), Vector3(wide - 0.5, 0.96, 0.25), IRON_DARK, turn, 0.0)
	for y: float in [1.06, 2.06]:
		panel.box(Vector3(0, y, 0), Vector3(wide - 0.4, 0.07, 0.27), BRASS, turn, 0.0)
	panel.commit(root, Kit.painted())
	for face: float in [-1.0, 1.0]:
		var out := turn * Vector3(0, 0, face * 0.135)
		var yaw := rad_to_deg(atan2(out.x, out.z))
		_sign(String(door["name"]), out + Vector3.UP * 1.76, yaw, 56, Color.WHITE, root)
		_sign("%d POINTS" % door["cost"], out + Vector3.UP * 1.36, yaw, 50, SODIUM, root)
	return root
