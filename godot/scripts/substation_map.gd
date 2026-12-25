extends "res://scripts/arena_depot.gd"
## Substation: an open storm-lit electrical yard. The start area is a ring around one
## huge transformer; the capacitor yard lies north, the raised control house east.
## North is -z. The fence encloses an uneven octagon about 40 by 36 m.

const Kit := preload("res://scripts/map_kit.gd")

const GRAVEL := Color("5F6664")
const GRAVEL_DARK := Color("454E4F")
const PATH := Color("7C8785")
const SLAB := Color("8C9794")
const SLAB_DARK := Color("566265")
const GALVANISED := Color("86A3A8")
const FRAME := Color("3E555D")
const TANK := Color("1F8A83")
const TANK_DARK := Color("14625F")
const PORCELAIN := Color("B9502F")
const COPPER := Color("E08A3C")
const HAZARD := Color("F4C22E")
const INK := Color("1B2A30")
const GLOW := Color("A6FFE6")
const FAR_STEEL := Color("2C4650")

const FENCE_TOP := 4.2
const WALL_TOP := 6.8
const BLAST_TOP := 5.8
const BLAST_Z := -8.5
const DECK_Y := 3.0
## The big transformer, the middle of the ring.
const CORE := Vector3(-3.0, 0.0, -1.0)
## Fence corners in order, and whether the side that starts there is a tall wall.
const EDGE := [
	[Vector2(-12, 18), false], [Vector2(12, 18), false], [Vector2(20, 10), true], [Vector2(20, -10), false],
	[Vector2(13, -18), false], [Vector2(-11, -18), false], [Vector2(-20, -10), false], [Vector2(-20, 9), false],
]
## Same prices and areas as the Depot; index 0 opens both gates.
const YARD_DOORS := [
	{"name": "CAPACITOR YARD", "cost": 1000, "area": Area.BAY, "at": [Vector3(-14.5, 0, BLAST_Z), Vector3(7.5, 0, BLAST_Z)]},
	{"name": "CONTROL HOUSE", "cost": 1500, "area": Area.DECK, "at": [Vector3(11.5, 0, 10.2)]},
]
const YARD_DRUMS := [
	Vector3(4.9, 0, -6.7), Vector3(-13.6, 0, 3.0), Vector3(-9.4, 0, 16.0), Vector3(9.2, 0, -0.2),
	Vector3(-0.2, 0, -15.8), Vector3(11.6, 0, -11.2), Vector3(13.7, DECK_Y, 6.1),
]

var map_id := "substation"

var _kit: Kit
var _arcs: Array[MeshInstance3D] = []
var _arc_light: OmniLight3D
var _arc_wait := 1.5
var _thunder: AudioStreamPlayer
var _thunder_wait := 14.0
var _pools: Array = []


func _init() -> void:
	doors = YARD_DOORS
	drum_spots = YARD_DRUMS
	supply_at = Vector3(-18.5, 0, 3.6)
	spawns = [
		_entrance(Area.DOCK, 6, 0.316), _entrance(Area.DOCK, 7, 0.5), _entrance(Area.DOCK, 0, 0.67), _entrance(Area.DOCK, 1, 0.5),
		[Area.DOCK, Vector3(-1.6, 0, BLAST_Z + 0.93), 0.0],
		_entrance(Area.BAY, 5, 0.5), _entrance(Area.BAY, 4, 0.8), _entrance(Area.BAY, 3, 0.5),
		_entrance(Area.DECK, 2, 0.72, DECK_Y), _entrance(Area.DECK, 2, 0.24, DECK_Y),
	]
	mode_spots = {
		"players": [
			Vector2(-3.0, 11.0), Vector2(0.2, 11.6), Vector2(-6.0, 11.6), Vector2(3.0, 11.0),
			Vector2(-3.0, 14.0), Vector2(0.4, 14.4), Vector2(-6.0, 14.4), Vector2(3.2, 14.0),
		],
		"relay": Vector3(-3.0, 0, 9.0), "relay_start": Vector3(-4.35, 0, 14.0),
		"exit": Vector3(-3.0, 0, 14.4), "exit_start": Vector3(-2.9, 0, 11.6),
		"loot": [
			Vector3(-9.4, 0, 6.0), Vector3(1.6, 0, -6.4), Vector3(-17.4, 0, -6.6),
			Vector3(3.2, 0, -10.4), Vector3(-14.4, 0, -12.2), Vector3(17.4, DECK_Y, -5.6),
		],
	}


## A zombie entrance partway along one side of the fence, facing into the yard.
static func _entrance(area: int, side: int, along: float, height := 0.0) -> Array:
	var a: Vector2 = EDGE[side][0]
	var b: Vector2 = EDGE[(side + 1) % EDGE.size()][0]
	var inward := (b - a).normalized().orthogonal()
	if inward.dot(-(a + b)) < 0.0:
		inward = -inward
	var at := a.lerp(b, along) + inward * 0.93
	return [area, Vector3(at.x, height, at.y), rad_to_deg(atan2(inward.x, inward.y))]


func build(with_navigation: bool) -> void:
	_kit = Kit.new()
	super.build(with_navigation)
	var made := _kit.commit(self, Kit.painted(), ["ground", "far", "wires", "hills", "water", "small"])
	made["hills"].material_override = _backdrop()
	var pool := ShaderMaterial.new()
	pool.shader = load("res://shaders/rain_pool.gdshader")
	made["water"].material_override = pool


# --- Light and weather ---------------------------------------------------------

func _lights() -> void:
	var env := WorldEnvironment.new()
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.background_color = Color("6FA39C")
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.ambient_light_color = Color("8DB4C8")
	air.ambient_light_energy = 0.72
	air.fog_enabled = true
	air.fog_light_color = Color("5F918F")
	air.fog_density = 0.0045
	air.fog_sky_affect = 0.0
	WorldGrade.apply(air)
	env.environment = air
	add_child(env)
	var key := DirectionalLight3D.new()
	key.light_color = Color("DDF2EC")
	key.light_energy = 0.78
	key.rotation_degrees = Vector3(-47, 128, 0)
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
	sky.shader = load("res://shaders/storm_sky.gdshader")
	dome.material_override = sky
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dome)
	_rain()
	Kit.ambience(self, "res://audio/maps/storm_rain.wav", -23.0)
	_thunder = Kit.ambience(self, "res://audio/maps/storm_thunder.wav", -16.0, false)


func _rain() -> void:
	var streak := QuadMesh.new()
	streak.size = Vector2(0.014, 0.62)
	var look := ShaderMaterial.new()
	look.shader = load("res://shaders/rain.gdshader")
	streak.material = look
	var drops := MultiMesh.new()
	drops.transform_format = MultiMesh.TRANSFORM_3D
	drops.use_custom_data = true
	drops.mesh = streak
	var dice := RandomNumberGenerator.new()
	dice.seed = 41
	var spots: Array[Vector3] = []
	while spots.size() < 850:
		var at := Vector3(dice.randf_range(-24, 24), 0.0, dice.randf_range(-22, 22))
		# Dry under the control house roof.
		if at.x > 12.0 and at.x < 21.0 and at.z > -9.5 and at.z < -1.0:
			continue
		spots.append(at)
	drops.instance_count = spots.size()
	for i in spots.size():
		drops.set_instance_transform(i, Transform3D(Basis(Vector3.UP, dice.randf() * PI), spots[i]))
		drops.set_instance_custom_data(i, Color(dice.randf(), 0, 0, 0))
	var rain := MultiMeshInstance3D.new()
	rain.multimesh = drops
	rain.custom_aabb = AABB(Vector3(-26, 0, -24), Vector3(52, 16, 48))
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain)


func _process(delta: float) -> void:
	_thunder_wait -= delta
	if _thunder_wait <= 0.0:
		_thunder_wait = randf_range(26.0, 55.0)
		_thunder.pitch_scale = randf_range(0.8, 1.05)
		_thunder.play()
	# A small arc now and then between the transformer's bushings.
	_arc_wait -= delta
	if _arc_wait > 0.0 or _arcs.is_empty():
		return
	var lit := _arc_light.visible
	for arc in _arcs:
		arc.visible = false
	_arc_light.visible = not lit
	if lit:
		_arc_wait = randf_range(1.6, 4.5)
	else:
		_arcs.pick_random().visible = true
		_arc_wait = randf_range(0.14, 0.26)


func _lamp(at: Vector3, tint: Color, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	add_child(lamp)
	return lamp


# --- Ground, fence and horizon ---------------------------------------------------

func _shell() -> void:
	var outline := PackedVector2Array()
	for corner: Array in EDGE:
		outline.append(corner[0])
	_solid(Vector3(0, -0.5, 0), Vector3(44, 1, 40), Basis.IDENTITY, self)
	_kit.batch = "ground"
	_kit.ground_shade = false
	_kit.plate(outline, -0.4, 0.0, GRAVEL, false)
	_paving()
	_kit.ground_shade = true
	for i in EDGE.size():
		var a: Vector2 = EDGE[i][0]
		var b: Vector2 = EDGE[(i + 1) % EDGE.size()][0]
		if EDGE[i][1]:
			_wall_side(a, b)
		else:
			_fence_side(a, b)
	_floodlights()
	_horizon()


func _paving() -> void:
	# A pale service road shows the ring; short spurs lead to each gate and the ramp.
	var inner := [Vector2(-9.6, -5.4), Vector2(3.6, -5.4), Vector2(3.6, 3.6), Vector2(-9.6, 3.6)]
	var outer := [Vector2(-11.9, -7.5), Vector2(5.9, -7.5), Vector2(5.9, 6.1), Vector2(-11.9, 6.1)]
	for i in 4:
		var k := (i + 1) % 4
		_kit.plate(PackedVector2Array([inner[i], outer[i], outer[k], inner[k]]), 0.0, 0.02, PATH, false)
	# Expansion joints break the road into cast slabs.
	for i in 7:
		var x := -9.6 + i * 2.2
		for z: float in [-6.45, 4.85]:
			_kit.box(Vector3(x, 0.021, z), Vector3(0.05, 0.006, 2.1 if z < 0.0 else 2.5), GRAVEL_DARK, Basis.IDENTITY, 0.0)
	for i in 5:
		var z := -5.4 + i * 2.25
		for x: float in [-10.75, 4.75]:
			_kit.box(Vector3(x, 0.021, z), Vector3(2.3, 0.006, 0.05), GRAVEL_DARK, Basis.IDENTITY, 0.0)
	_road(Vector2(-14.5, -8.7), Vector2(-14.5, -6.1), 3.0)
	_road(Vector2(-14.5, -6.6), Vector2(-11.6, -6.6), 1.9)
	_road(Vector2(7.5, -8.7), Vector2(7.5, -6.1), 3.0)
	_road(Vector2(5.7, -6.6), Vector2(7.6, -6.6), 1.9)
	_road(Vector2(11.5, 10.1), Vector2(11.5, 13.4), 2.8)
	_road(Vector2(4.6, 12.0), Vector2(11.5, 12.0), 2.4)
	_road(Vector2(4.75, 6.0), Vector2(4.75, 12.6), 2.3)
	_road(Vector2(-17.6, 3.6), Vector2(-11.7, 3.6), 2.2)
	_road(Vector2(-16.0, -10.4), Vector2(9.0, -10.4), 2.4)
	# Oil-catch pit: dark grating with a bright edge, flush with the ground.
	var pit := [Vector2(-9.2, -5.0), Vector2(3.2, -5.0), Vector2(3.2, 3.2), Vector2(-9.2, 3.2)]
	_kit.plate(PackedVector2Array(pit), 0.0, 0.03, GRAVEL_DARK, false)
	for x in range(0, 25):
		_kit.box(Vector3(-8.96 + x * 0.5, 0.034, -0.9), Vector3(0.09, 0.02, 7.9), FRAME, Basis.IDENTITY, 0.0)
	for z: float in [-4.95, 3.15]:
		_kit.box(Vector3(-3.0, 0.04, z), Vector3(12.5, 0.04, 0.16), HAZARD, Basis.IDENTITY, 0.0)
	for x: float in [-9.15, 3.15]:
		_kit.box(Vector3(x, 0.04, -0.9), Vector3(0.16, 0.04, 8.2), HAZARD, Basis.IDENTITY, 0.0)
	# Covered cable trench across the south yard.
	for i in 21:
		_kit.box(Vector3(-13.0 + i * 1.12, 0.02, 7.6), Vector3(1.06, 0.05, 0.72), SLAB if i % 3 else SLAB_DARK, Basis.IDENTITY, 0.0)
	# Rain pools and loose stone.
	var dice := RandomNumberGenerator.new()
	dice.seed = 7
	for at: Vector2 in [Vector2(-15.6, 8.2), Vector2(8.6, -3.4), Vector2(-7.5, 12.2), Vector2(1.8, 15.6), Vector2(-9.5, -15.4), Vector2(8.4, -14.6), Vector2(-16.6, -2.0)]:
		var key := dice.randi() % 999
		var reach := Vector2(dice.randf_range(1.2, 2.0), dice.randf_range(0.7, 1.1))
		_pools.append([at, reach, key])
		# Soaked gravel spreads past the water, so it sits in the ground.
		_kit.batch = "ground"
		_kit.blob(Vector3(at.x, 0.006, at.y), reach, key, GRAVEL.darkened(0.22), 1.34)
		_kit.blob(Vector3(at.x, 0.010, at.y), reach, key, GRAVEL_DARK.darkened(0.28), 1.12)
		_kit.batch = "water"
		_kit.blob(Vector3(at.x, 0.014, at.y), reach, key, Color.WHITE)
		_kit.batch = "ground"
	# Four-sided chips: small enough that a rounder shape would never be seen.
	var chip := Kit.new()
	chip.ground_shade = false
	chip.tube(Vector3(0, -0.01, 0), Vector3(0, 0.032, 0), 0.046, Color.WHITE, 5, 0.024, false)
	chip.plate(PackedVector2Array([Vector2(0.026, 0), Vector2(0.008, 0.025), Vector2(-0.021, 0.015), Vector2(-0.021, -0.015), Vector2(0.008, -0.025)]), 0.0, 0.032, Color.WHITE, false)
	var holder := Node3D.new()
	var pebble: Mesh = (chip.commit(holder, null)["main"] as MeshInstance3D).mesh
	holder.free()
	pebble.surface_set_material(0, Kit.painted())
	var stones := MultiMesh.new()
	stones.transform_format = MultiMesh.TRANSFORM_3D
	stones.use_colors = true
	stones.mesh = pebble
	var chips: Array[Transform3D] = []
	for i in 7000:
		var at := Vector3(dice.randf_range(-19.6, 19.6), 0.012, dice.randf_range(-17.6, 17.6))
		var on_road := absf(at.x + 3.0) < 9.1 and at.z > -7.7 and at.z < 6.3
		if on_road or not _inside_fence(at) or _in_pool(at):
			continue
		var size: float = (dice.randf_range(0.5, 1.1) if i % 9 else dice.randf_range(1.3, 2.0))
		chips.append(Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3.ONE * size), at))
	stones.instance_count = chips.size()
	for i in chips.size():
		stones.set_instance_transform(i, chips[i])
		stones.set_instance_color(i, [GRAVEL_DARK, GRAVEL.lightened(0.10), GRAVEL.darkened(0.14), GRAVEL_DARK.lightened(0.1)][i % 4])
	var gravel := MultiMeshInstance3D.new()
	gravel.multimesh = stones
	gravel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gravel)


func _in_pool(at: Vector3) -> bool:
	for pool: Array in _pools:
		var off := Vector2(at.x, at.z) - (pool[0] as Vector2)
		if off.length() < maxf(pool[1].x, pool[1].y) * 0.8:
			return true
	return false


func _inside_fence(at: Vector3) -> bool:
	var spot := Vector2(at.x, at.z)
	for i in EDGE.size():
		var a: Vector2 = EDGE[i][0]
		var b: Vector2 = EDGE[(i + 1) % EDGE.size()][0]
		var inward := (b - a).normalized().orthogonal()
		if inward.dot(-(a + b)) < 0.0:
			inward = -inward
		if (spot - a).dot(inward) < 0.35:
			return false
	return true


func _road(a: Vector2, b: Vector2, width: float) -> void:
	var side := (b - a).normalized().orthogonal() * width * 0.5
	_kit.plate(PackedVector2Array([a - side, b - side, b + side, a + side]), 0.0, 0.016, PATH, false)


func _side_frame(a: Vector2, b: Vector2) -> Array:
	var along := (b - a).normalized()
	return [Vector3((a.x + b.x) * 0.5, 0, (a.y + b.y) * 0.5), Basis(Vector3.UP, atan2(-along.y, along.x)), a.distance_to(b)]


var _mesh_look: ShaderMaterial

func _mesh_paint() -> ShaderMaterial:
	if _mesh_look == null:
		_mesh_look = ShaderMaterial.new()
		_mesh_look.shader = load("res://shaders/dense_mesh.gdshader")
	return _mesh_look


## Dense anti-climb mesh on a high concrete footing.
func _fence_side(a: Vector2, b: Vector2) -> void:
	var frame := _side_frame(a, b)
	var middle: Vector3 = frame[0]
	var turn: Basis = frame[1]
	var length: float = frame[2]
	_solid(middle + Vector3.UP * FENCE_TOP * 0.5, Vector3(length + 0.2, FENCE_TOP, 0.5), turn, self)
	_kit.batch = "fence"
	var blocks := maxi(1, roundi(length / 3.0))
	var step := length / blocks
	for i in blocks:
		var x := (i + 0.5) * step - length * 0.5
		_kit.box(middle + turn * Vector3(x, 0.9, 0), Vector3(step - 0.05, 1.8, 0.5), SLAB, turn, 0.07)
		_kit.box(middle + turn * Vector3(x, 1.86, 0), Vector3(step - 0.02, 0.14, 0.58), SLAB_DARK, turn, 0.03)
	for i in blocks + 1:
		var x := i * step - length * 0.5
		_kit.box(middle + turn * Vector3(x, 3.05, 0), Vector3(0.18, 2.3, 0.2), FRAME, turn, 0.03)
		_kit.box(middle + turn * Vector3(x, 4.22, 0), Vector3(0.26, 0.1, 0.28), HAZARD, turn, 0.0)
	for y: float in [2.0, 3.05, 4.12]:
		_kit.box(middle + turn * Vector3(0, y, 0.05), Vector3(length, 0.1, 0.08), FRAME, turn, 0.0)
	# Tight mesh above the concrete: you see the storm through it, but shots stop here.
	var screen := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(length, 2.2)
	screen.mesh = sheet
	screen.material_override = _mesh_paint()
	screen.transform = Transform3D(turn, middle + Vector3.UP * 3.05)
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(screen)


## Tall precast wall between steel columns, behind the control house.
func _wall_side(a: Vector2, b: Vector2) -> void:
	var frame := _side_frame(a, b)
	var middle: Vector3 = frame[0]
	var turn: Basis = frame[1]
	var length: float = frame[2]
	_solid(middle + Vector3.UP * WALL_TOP * 0.5, Vector3(length + 0.2, WALL_TOP, 0.5), turn, self)
	_precast(middle, turn, length, WALL_TOP, 4.0)


func _precast(middle: Vector3, turn: Basis, length: float, top: float, bay: float) -> void:
	_kit.batch = "walls"
	var bays := maxi(1, roundi(length / bay))
	var step := length / bays
	var rows := maxi(2, roundi(top / 1.3))
	# A solid core keeps light from leaking through the panel joints.
	_kit.box(middle + turn * Vector3(0, top * 0.5, 0), Vector3(length - 0.02, top, 0.36), FRAME, turn, 0.0)
	for i in bays:
		var x := (i + 0.5) * step - length * 0.5
		for row in rows:
			var tall := top / rows
			_kit.box(middle + turn * Vector3(x, (row + 0.5) * tall, 0), Vector3(step - 0.03, tall - 0.025, 0.46), SLAB if (row + i) % 4 else SLAB.darkened(0.09), turn, 0.045)
	for i in bays + 1:
		var x := clampf(i * step - length * 0.5, -length * 0.5 + 0.12, length * 0.5 - 0.12)
		_kit.box(middle + turn * Vector3(x, top * 0.5, 0), Vector3(0.24, top + 0.06, 0.6), FRAME, turn, 0.03)
	_kit.box(middle + turn * Vector3(0, top + 0.07, 0), Vector3(length, 0.16, 0.64), SLAB_DARK, turn, 0.04)


func _floodlights() -> void:
	for at: Vector3 in [Vector3(-18.9, 0, 12.0), Vector3(13.2, 0, 18.4), Vector3(-16.8, 0, -14.1), Vector3(14.6, 0, -17.8)]:
		var turn := Basis(Vector3.UP, atan2(at.x, at.z))
		_kit.batch = "steel"
		_kit.lattice(at, at + Vector3.UP * 9.4, 0.62, 0.4, 0.045, GALVANISED)
		_kit.box(at + Vector3.UP * 9.5, Vector3(2.3, 0.14, 0.5), FRAME, turn)
		for x: float in [-0.75, 0.0, 0.75]:
			var head := at + Vector3.UP * 9.85 + turn * Vector3(x, 0, -0.18)
			var tilt := turn * Basis(Vector3.RIGHT, -0.6)
			_kit.box(head, Vector3(0.62, 0.5, 0.24), FRAME, tilt)
			_box(head + tilt * Vector3(0, 0, -0.135), Vector3(0.5, 0.38, 0.03), Color("E9FFF6"), false, true).basis = tilt
	_lamp(Vector3(-13.5, 6.0, 10.5), Color("C9FFF0"), 0.9, 14.0)
	_lamp(Vector3(7.0, 6.0, 13.5), Color("C9FFF0"), 0.85, 13.0)
	_lamp(Vector3(-13.0, 6.0, -12.6), Color("BFF4FF"), 0.8, 13.0)
	_lamp(Vector3(7.5, 6.0, -13.4), Color("BFF4FF"), 0.8, 13.0)


## Everything outside the fence: ground, hills and the pylon line that crosses the yard.
func _horizon() -> void:
	_kit.batch = "far"
	_kit.ground_shade = false
	var ring := PackedVector2Array()
	for i in 24:
		ring.append(Vector2.from_angle(TAU * i / 24.0) * 420.0)
	_kit.plate(ring, 0.0, -0.45, Color("3B5358"), false)
	var dice := RandomNumberGenerator.new()
	dice.seed = 19
	for layer: Array in [[250.0, 24.0, Color("41656A")], [170.0, 12.0, Color("33525A")]]:
		_kit.batch = "hills"
		var count := 30
		var tops: Array[float] = []
		for i in count:
			tops.append(float(layer[1]) * dice.randf_range(0.35, 1.0))
		for i in count:
			var a := Vector2.from_angle(TAU * i / count) * float(layer[0])
			var b := Vector2.from_angle(TAU * (i + 1) / count) * float(layer[0])
			_kit.quad(Vector3(a.x, -1, a.y), Vector3(b.x, -1, b.y), Vector3(b.x, tops[(i + 1) % count], b.y), Vector3(a.x, tops[i], a.y), Vector3(-a.x, 0, -a.y), layer[2])
	_pines()
	_kit.batch = "far"
	_scrub()
	_kit.batch = "far"
	var line := [Vector3(34, 0, -118), Vector3(6, 0, -44), Vector3(-34, 0, 38), Vector3(-70, 0, 112)]
	var branch := [Vector3(6, 0, -44), Vector3(74, 0, -58), Vector3(150, 0, -64)]
	for at: Vector3 in line:
		_pylon(at, atan2(-28.0, 74.0) * -1.0)
	for at: Vector3 in branch.slice(1):
		_pylon(at, PI * 0.5)
	_kit.batch = "wires"
	for k in 3:
		_string_line(line[k], line[k + 1], atan2(28.0, 74.0))
	_string_line(branch[1], branch[2], PI * 0.5)
	_kit.ground_shade = true


## Distant hills keep one flat tone instead of catching the yard's light.
func _backdrop() -> StandardMaterial3D:
	var flat := Kit.painted()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return flat


## Tracks, bare earth, boulders and tufts so the land outside is not one flat colour.
func _scrub() -> void:
	_kit.batch = "far"
	var dice := RandomNumberGenerator.new()
	dice.seed = 301
	for i in 46:
		var way := dice.randf() * TAU
		var out := dice.randf_range(24.0, 95.0)
		var wide := dice.randf_range(3.0, 11.0)
		_kit.blob(Vector3(cos(way) * out, -0.44 + i * 0.0012, sin(way) * out), Vector2(wide, wide * dice.randf_range(0.4, 0.8)), i, [Color("33494B"), Color("48605C"), Color("2F4447"), Color("52675F")][i % 4], 1.0, 14)
	# The maintenance track comes in from the south and runs round the fence.
	var track: Array[Vector2] = [Vector2(-60, 150), Vector2(-24, 88), Vector2(2, 52), Vector2(8, 34), Vector2(22, 24), Vector2(29, 8), Vector2(29, -12), Vector2(20, -25), Vector2(2, -27), Vector2(-20, -26)]
	for i in track.size() - 1:
		var side := (track[i + 1] - track[i]).normalized().orthogonal() * 1.9
		var last := side if i == 0 else (track[i + 1] - track[i - 1]).normalized().orthogonal() * 1.9
		var next := side if i == track.size() - 2 else (track[i + 2] - track[i]).normalized().orthogonal() * 1.9
		_kit.plate(PackedVector2Array([track[i] - last, track[i + 1] - next, track[i + 1] + next, track[i] + last]), 0.0, -0.375, Color("6A7672"), false)
		for rut: float in [-0.45, 0.45]:
			_kit.plate(PackedVector2Array([track[i] + last * (rut - 0.1), track[i + 1] + next * (rut - 0.1), track[i + 1] + next * (rut + 0.1), track[i] + last * (rut + 0.1)]), 0.0, -0.37, Color("4B5A5A"), false)
	for i in 34:
		var way := dice.randf() * TAU
		var at := Vector3(cos(way), 0, sin(way)) * dice.randf_range(25.0, 60.0)
		var size := dice.randf_range(0.4, 1.3)
		_kit.tube(at + Vector3(0, -0.6, 0), at + Vector3(size * 0.2, size * 0.55, 0), size, Color("586B6C"), 6, size * 0.45)
	var tuft := Kit.new()
	tuft.ground_shade = false
	for i in 3:
		var lean := Vector3(cos(i * 2.1), 0, sin(i * 2.1)) * 0.24
		tuft.tube(lean * 0.4, lean + Vector3(0, 0.62 + i * 0.12, 0), 0.10, Color("3F6257"), 3, 0.0, false)
	var holder := Node3D.new()
	var shape: Mesh = (tuft.commit(holder, null)["main"] as MeshInstance3D).mesh
	holder.free()
	shape.surface_set_material(0, Kit.painted())
	var grass := MultiMesh.new()
	grass.transform_format = MultiMesh.TRANSFORM_3D
	grass.mesh = shape
	grass.instance_count = 900
	for i in grass.instance_count:
		var way := dice.randf() * TAU
		var out := 22.5 + 55.0 * pow(dice.randf(), 1.7)
		grass.set_instance_transform(i, Transform3D(Basis(Vector3.UP, way * 7.0).scaled(Vector3.ONE * dice.randf_range(0.7, 1.7)), Vector3(cos(way) * out, -0.47, sin(way) * out)))
	var field := MultiMeshInstance3D.new()
	field.multimesh = grass
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(field)


## Dark pines outside the fence give the open ground some depth.
func _pines() -> void:
	var tree := Kit.new()
	tree.ground_shade = false
	tree.tube(Vector3.ZERO, Vector3(0, 1.2, 0), 0.22, Color("2E3B38"), 5, -1.0, false)
	for tier in 3:
		tree.tube(Vector3(0, 1.0 + tier * 1.7, 0), Vector3(0, 3.9 + tier * 1.75, 0), 1.75 - tier * 0.42, Color("234B4A").lightened(tier * 0.035), 7, 0.05)
	var holder := Node3D.new()
	var shape: Mesh = (tree.commit(holder, null)["main"] as MeshInstance3D).mesh
	holder.free()
	var dice := RandomNumberGenerator.new()
	dice.seed = 88
	var spots: Array[Transform3D] = []
	while spots.size() < 210:
		var way := dice.randf() * TAU
		var at := Vector3(cos(way), 0, sin(way)) * dice.randf_range(31.0, 120.0)
		# Leave the strip under the power line clear.
		var line := Vector3(6, 0, -44).direction_to(Vector3(-34, 0, 38))
		var off := at - Vector3(6, 0, -44)
		if (off - line * off.dot(line)).length() < 9.0 or (at.x > 0.0 and absf(at.z + 52.0) < 8.0):
			continue
		var size := dice.randf_range(0.8, 1.7)
		spots.append(Transform3D(Basis(Vector3.UP, way).scaled(Vector3(size, size * dice.randf_range(0.9, 1.3), size)), at + Vector3.DOWN * 0.5))
	var grove := MultiMesh.new()
	grove.transform_format = MultiMesh.TRANSFORM_3D
	grove.mesh = shape
	grove.instance_count = spots.size()
	for i in spots.size():
		grove.set_instance_transform(i, spots[i])
	var trees := MultiMeshInstance3D.new()
	trees.multimesh = grove
	trees.material_override = Kit.painted()
	trees.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(trees)


func _pylon(at: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	_kit.batch = "far"
	_kit.lattice(at, at + Vector3.UP * 17.0, 6.2, 2.2, 0.17, FAR_STEEL, 5)
	_kit.lattice(at + Vector3.UP * 17.0, at + Vector3.UP * 32.0, 2.2, 0.9, 0.13, FAR_STEEL, 6)
	for arm: Array in [[19.0, 6.4], [23.8, 7.6], [28.6, 5.4]]:
		for side: float in [-1.0, 1.0]:
			var tip := at + Vector3.UP * float(arm[0]) + turn * Vector3(side * float(arm[1]), 0, 0)
			for z: float in [-0.7, 0.7]:
				_kit.tube(at + Vector3.UP * float(arm[0]) + turn * Vector3(0, 0, z), tip, 0.12, FAR_STEEL, 4, -1.0, false)
			_kit.tube(at + Vector3.UP * (float(arm[0]) + 1.7), tip, 0.11, FAR_STEEL, 4, -1.0, false)
			_kit.tube(tip, tip + Vector3.DOWN * 1.9, 0.17, PORCELAIN.darkened(0.35), 5)


func _string_line(a: Vector3, b: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	for arm: Array in [[17.1, 6.4], [21.9, 7.6], [26.7, 5.4]]:
		for side: float in [-1.0, 1.0]:
			var out := turn * Vector3(side * float(arm[1]), 0, 0) + Vector3.UP * float(arm[0])
			_wire(a + out, b + out, 4.5, 0.055, 12)


func _wire(a: Vector3, b: Vector3, sag: float, radius: float, pieces := 8, tint := INK) -> void:
	var last := a
	for i in range(1, pieces + 1):
		var t := float(i) / pieces
		var next := a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
		_kit.tube(last, next, radius, tint, 4, -1.0, false)
		last = next


# --- The ring -------------------------------------------------------------------

func _dock() -> void:
	_great_transformer()
	_blast_walls()
	_breakers(Vector3(-12.0, 0, 10.9))
	_spare_transformer(Vector3(7.6, 0, 8.2))
	_reel(Vector3(7.4, 0, 15.6), 0.0)
	_reel(Vector3(9.3, 0, 15.2), 0.5)


## A stack of ribbed porcelain discs with a metal cap.
func _insulator(a: Vector3, b: Vector3, discs: int, radius: float, tint := PORCELAIN) -> void:
	_kit.tube(a, b, radius * 0.5, tint.darkened(0.2), 8)
	for i in discs:
		var at := a.lerp(b, (i + 0.5) / discs)
		var thick := (b - a) / discs * 0.3
		_kit.tube(at - thick, at + thick, radius * (1.0 - 0.25 * float(i) / discs), tint, 10, radius * 0.62 * (1.0 - 0.25 * float(i) / discs))
	_kit.tube(b, b + (b - a).normalized() * 0.22, radius * 0.6, GALVANISED, 8)


func _great_transformer() -> void:
	# Tank, cooling banks and cabinet make one clean block to run around.
	_solid(CORE + Vector3(0, 1.95, 0), Vector3(9.4, 3.9, 6.6), Basis.IDENTITY, self)
	_kit.batch = "core"
	_kit.box(CORE + Vector3(0, 0.2, 0), Vector3(9.8, 0.4, 7.0), SLAB_DARK, Basis.IDENTITY, 0.08)
	_solid(CORE + Vector3(0, 0.2, 0), Vector3(9.8, 0.4, 7.0), Basis.IDENTITY, self)
	_kit.box(CORE + Vector3(0, 2.15, 0), Vector3(8.6, 3.5, 3.6), TANK, Basis.IDENTITY, 0.14)
	_kit.box(CORE + Vector3(0, 3.98, 0), Vector3(9.0, 0.22, 4.0), TANK_DARK, Basis.IDENTITY, 0.06)
	for x: float in [-3.6, -1.2, 1.2, 3.6]:
		for z: float in [-1.0, 1.0]:
			_kit.box(CORE + Vector3(x, 2.1, z * 1.86), Vector3(0.24, 3.3, 0.16), TANK_DARK, Basis.IDENTITY, 0.03)
	# Cooling banks: headers, thin fins and round fans along both long sides.
	for side: float in [-1.0, 1.0]:
		for bank: float in [-1.0, 1.0]:
			var at := CORE + Vector3(bank * 2.3, 0, side * 2.62)
			for y: float in [0.72, 3.5]:
				_kit.tube(at + Vector3(-1.95, y, 0), at + Vector3(1.95, y, 0), 0.15, TANK_DARK, 8)
				for x: float in [-1.2, 1.2]:
					_kit.tube(at + Vector3(x, y, 0), at + Vector3(x, y, -side * 0.9), 0.12, TANK_DARK, 6)
			for i in 17:
				_kit.box(at + Vector3(-1.84 + i * 0.23, 2.1, 0), Vector3(0.09, 2.6, 1.2), TANK.lightened(0.10), Basis.IDENTITY, 0.0)
			for x: float in [-1.0, 1.0]:
				var hub := at + Vector3(x, 1.9, side * 0.62)
				_kit.tube(hub, hub + Vector3(0, 0, side * 0.13), 0.74, FRAME, 16)
				_kit.tube(hub + Vector3(0, 0, side * 0.13), hub + Vector3(0, 0, side * 0.15), 0.63, INK, 16)
				for blade in 5:
					var spin := Basis(Vector3.BACK, TAU * blade / 5.0 + x)
					_kit.box(hub + Vector3(0, 0, side * 0.165) + spin * Vector3(0, 0.33, 0), Vector3(0.2, 0.5, 0.03), GALVANISED, spin, 0.0)
				_kit.tube(hub + Vector3(0, 0, side * 0.13), hub + Vector3(0, 0, side * 0.22), 0.13, HAZARD, 8)
	# Ends: control cabinet to the west, ladder and pipework to the east.
	_kit.box(CORE + Vector3(-4.45, 1.75, 0.5), Vector3(0.5, 2.3, 1.7), GALVANISED, Basis.IDENTITY, 0.05)
	for z: float in [0.08, 0.92]:
		_kit.box(CORE + Vector3(-4.71, 1.75, z), Vector3(0.05, 2.0, 0.74), SLAB, Basis.IDENTITY, 0.0)
		_kit.box(CORE + Vector3(-4.75, 1.75, z + 0.24), Vector3(0.06, 0.3, 0.06), INK, Basis.IDENTITY, 0.0)
	for z: float in [-0.95, -0.45]:
		_kit.tube(CORE + Vector3(4.6, 0.4, z), CORE + Vector3(4.6, 4.6, z), 0.045, HAZARD, 6)
	for i in 11:
		_kit.tube(CORE + Vector3(4.6, 0.7 + i * 0.33, -0.95), CORE + Vector3(4.6, 0.7 + i * 0.33, -0.45), 0.03, HAZARD, 5)
	_kit.tube(CORE + Vector3(4.55, 0.4, 0.9), CORE + Vector3(4.55, 5.0, 0.9), 0.13, COPPER, 8)
	_kit.tube(CORE + Vector3(4.55, 5.0, 0.9), CORE + Vector3(2.9, 5.4, 0.9), 0.13, COPPER, 8)
	# Oil conservator on legs: the long drum that gives the machine its outline.
	_kit.tube(CORE + Vector3(-2.9, 5.55, 1.15), CORE + Vector3(2.9, 5.55, 1.15), 0.72, TANK, 18)
	for x: float in [-2.95, 2.95]:
		_kit.tube(CORE + Vector3(x - 0.06, 5.55, 1.15), CORE + Vector3(x + 0.06, 5.55, 1.15), 0.8, TANK_DARK, 18)
	for x: float in [-1.9, 1.9]:
		_kit.box(CORE + Vector3(x, 4.6, 1.15), Vector3(0.22, 1.1, 1.0), TANK_DARK, Basis.IDENTITY, 0.03)
		_kit.tube(CORE + Vector3(x - 0.1, 5.55, 1.15), CORE + Vector3(x + 0.1, 5.55, 1.15), 0.755, HAZARD, 18)
	# Three great bushings lean apart and feed the line overhead.
	var tips: Array[Vector3] = []
	for k in 3:
		var foot := CORE + Vector3((k - 1) * 2.7, 4.05, -0.75)
		var lean := Vector3((k - 1) * 0.30, 1.0, -0.22).normalized()
		_kit.tube(foot, foot + lean * 0.55, 0.52, TANK_DARK, 12, 0.42)
		_insulator(foot + lean * 0.5, foot + lean * 3.7, 10, 0.46)
		var tip := foot + lean * 4.05
		_kit.tube(tip - lean * 0.05, tip + lean * 0.08, 0.3, GALVANISED, 12)
		tips.append(tip)
	for k in 3:
		_wire(tips[k], Vector3(-7.0 + k * 3.2, 8.35, -13.4), 0.55, 0.05, 8, COPPER.darkened(0.25))
	for side: float in [-1.0, 1.0]:
		_kit.box(CORE + Vector3(0, 2.95, side * 3.3), Vector3(1.5, 1.05, 0.08), HAZARD, Basis.IDENTITY, 0.03)
		_kit.box(CORE + Vector3(0, 2.05, side * 3.05), Vector3(0.5, 3.4, 0.4), TANK_DARK, Basis.IDENTITY, 0.04)
		_sign("T1", CORE + Vector3(0, 2.97, side * 3.36), 0.0 if side > 0.0 else 180.0, 140, INK)
	_sign("DANGER  400 kV", CORE + Vector3(-4.31, 3.35, 0.4), -90.0, 60, HAZARD)
	_kit.batch = "core"
	_arc_light = _lamp(tips[1] + Vector3(0, 0.6, 0.4), Color("9FF6FF"), 3.2, 12.0)
	_arc_light.visible = false
	# Bulkhead lamps on the ramp wall light the narrow east lane.
	_kit.batch = "house"
	for z: float in [2.6, 5.0, 7.4]:
		_kit.box(Vector3(9.66, 2.62, z), Vector3(0.2, 0.3, 0.62), FRAME, Basis.IDENTITY, 0.03)
		_box(Vector3(9.55, 2.6, z), Vector3(0.05, 0.2, 0.5), Color("FFF3CF"), false, true)
	_box(Vector3(12.8, 2.72, -5.2), Vector3(0.08, 0.2, 2.4), Color("FFF3CF"), false, true)
	_lamp(Vector3(7.2, 2.9, -0.4), Color("FFE2B0"), 2.1, 11.0)
	_lamp(CORE + Vector3(0, 3.6, 6.4), GLOW, 0.9, 9.0)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for pair: Array in [[0, 1], [1, 2], [0, 1]]:
		var bolt := Kit.new()
		bolt.ground_shade = false
		var last := tips[pair[0]]
		for i in range(1, 10):
			var t := i / 9.0
			var next := tips[pair[0]].lerp(tips[pair[1]], t) + Vector3.UP * sin(PI * t) * 0.7
			if i < 9:
				next += Vector3(dice.randf_range(-0.12, 0.12), dice.randf_range(-0.28, 0.28), dice.randf_range(-0.2, 0.2))
			bolt.tube(last, next, 0.035, Color.WHITE, 4, -1.0, false)
			last = next
		var holder := Node3D.new()
		add_child(holder)
		var arc: MeshInstance3D = bolt.commit(holder, _paint(Color("E4FFFF"), true), ["main"])["main"]
		arc.visible = false
		_arcs.append(arc)


## Concrete screens: the wall that closes the capacitor yard, and one that splits the west lane.
func _blast_walls() -> void:
	for piece: Array in [[-19.75, -16.0], [-13.0, 6.0], [9.0, 13.0]]:
		var length: float = piece[1] - piece[0]
		var middle := Vector3(piece[0] + length * 0.5, 0, BLAST_Z)
		_solid(middle + Vector3.UP * BLAST_TOP * 0.5, Vector3(length, BLAST_TOP, 0.5), Basis.IDENTITY, self)
		_precast(middle, Basis.IDENTITY, length, BLAST_TOP, 3.2)
	for x: float in [-14.5, 7.5]:
		_portal_beam(Vector3(x, 0, BLAST_Z), 0.0, 3.0, BLAST_TOP)
		_gate_marker(Vector3(x, BLAST_TOP + 0.1, BLAST_Z), "YARD")
	var screen := Vector3(-13.6, 0, -2.0)
	_solid(screen + Vector3.UP * 1.7, Vector3(0.6, 3.4, 5.6), Basis.IDENTITY, self)
	_precast(screen, Basis(Vector3.UP, PI * 0.5), 5.6, 3.4, 2.8)
	for z: float in [-1.0, 1.0]:
		for i in 5:
			_kit.box(screen + Vector3(0, 0.35 + i * 0.5, z * 2.83), Vector3(0.62, 0.24, 0.05), HAZARD if i % 2 == 0 else INK, Basis.IDENTITY, 0.0)


## A lit board on posts above a gate, tall enough to see over the machines.
func _gate_marker(at: Vector3, words: String) -> void:
	_kit.batch = "walls"
	for x: float in [-1.3, 1.3]:
		_kit.tube(at + Vector3(x, 0, 0), at + Vector3(x, 2.5, 0), 0.07, FRAME, 6)
	_kit.box(at + Vector3(0, 1.95, 0), Vector3(3.3, 1.15, 0.22), INK, Basis.IDENTITY, 0.04)
	_box(at + Vector3(0, 1.95, 0), Vector3(3.08, 0.95, 0.26), Color("FFC93A"), false, true)
	for side: float in [-1.0, 1.0]:
		_sign(words, at + Vector3(0, 1.95, side * 0.15), 0.0 if side > 0.0 else 180.0, 118 if words.length() < 6 else 92, INK)
	# An arrow of light points down at the opening.
	for x: float in [-0.42, 0.42]:
		_box(at + Vector3(x, 0.95, 0), Vector3(1.15, 0.2, 0.2), Color("FFC93A"), false, true).rotation.z = 0.6 if x > 0.0 else -0.6


## The heavy lintel over a gate, with hazard stripes and a light bar.
func _portal_beam(at: Vector3, yaw: float, width: float, top: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	_kit.batch = "walls"
	_solid(at + Vector3.UP * (2.8 + top) * 0.5, Vector3(width, top - 2.8, 0.5), turn, self)
	_kit.box(at + Vector3.UP * (2.8 + top) * 0.5, Vector3(width, top - 2.8, 0.5), SLAB_DARK, turn, 0.06)
	for side: float in [-1.0, 1.0]:
		_kit.box(at + turn * Vector3(side * (width * 0.5 + 0.14), top * 0.5, 0), Vector3(0.3, top + 0.2, 0.74), FRAME, turn, 0.05)
		_kit.box(at + turn * Vector3(0, 3.0, side * 0.27), Vector3(width - 0.1, 0.3, 0.06), HAZARD, turn, 0.0)
		for i in 6:
			_kit.box(at + turn * Vector3((i - 2.5) * width / 6.0, 3.0, side * 0.305), Vector3(0.16, 0.42, 0.02), INK, turn * Basis(Vector3.BACK, 0.7), 0.0)


func _breakers(at: Vector3) -> void:
	# Three circuit breakers on one skid: chest-high cover with tall horns above.
	_solid(at + Vector3.UP * 0.65, Vector3(5.6, 1.3, 1.3), Basis.IDENTITY, self)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.16, Vector3(5.6, 0.32, 1.3), SLAB_DARK)
	for k in 3:
		var spot := at + Vector3((k - 1) * 1.85, 0, 0)
		_kit.tube(spot + Vector3(-0.72, 0.84, 0), spot + Vector3(0.72, 0.84, 0), 0.45, GALVANISED, 14)
		for x: float in [-0.74, 0.74]:
			_kit.tube(spot + Vector3(x - 0.05, 0.84, 0), spot + Vector3(x + 0.05, 0.84, 0), 0.52, FRAME, 14)
		for x: float in [-0.5, 0.5]:
			_kit.box(spot + Vector3(x, 0.42, 0), Vector3(0.14, 0.4, 0.9), FRAME, Basis.IDENTITY, 0.02)
			var lean := Vector3(signf(x) * 0.13, 1, 0).normalized()
			_insulator(spot + Vector3(x * 0.8, 1.2, 0), spot + Vector3(x * 0.8, 1.2, 0) + lean * 1.35, 6, 0.21)
		_kit.box(spot + Vector3(0, 0.62, 0.56), Vector3(0.6, 0.62, 0.16), HAZARD, Basis.IDENTITY, 0.03)
		_kit.box(spot + Vector3(0, 0.7, 0.645), Vector3(0.42, 0.16, 0.02), INK, Basis.IDENTITY, 0.0)
	_kit.box(at + Vector3(0, 0.62, -0.58), Vector3(5.4, 0.5, 0.1), FRAME, Basis.IDENTITY, 0.02)


func _spare_transformer(at: Vector3) -> void:
	_solid(at + Vector3.UP * 1.1, Vector3(2.4, 2.2, 2.7), Basis.IDENTITY, self)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.14, Vector3(2.4, 0.28, 2.7), SLAB_DARK)
	_kit.box(at + Vector3.UP * 1.18, Vector3(1.5, 1.9, 2.3), COPPER, Basis.IDENTITY, 0.09)
	_kit.box(at + Vector3.UP * 2.16, Vector3(1.75, 0.12, 2.5), COPPER.darkened(0.35), Basis.IDENTITY, 0.03)
	for side: float in [-1.0, 1.0]:
		for i in 10:
			_kit.box(at + Vector3(side * 0.95, 1.15, -1.04 + i * 0.23), Vector3(0.44, 1.5, 0.08), COPPER.darkened(0.2), Basis.IDENTITY, 0.0)
	for z: float in [-0.75, 0.0, 0.75]:
		_insulator(at + Vector3(0, 2.2, z), at + Vector3(0, 3.1, z), 5, 0.2, Color("D8E6DF"))
	_sign("T2", at + Vector3(0, 1.45, 1.17), 0.0, 110, INK)


## A cable drum standing on its rims.
func _reel(at: Vector3, yaw: float) -> void:
	var turn := Basis(Vector3.UP, yaw)
	_solid(at + Vector3.UP * 1.0, Vector3(1.15, 2.0, 1.8), turn, self)
	_kit.batch = "props"
	var wood := Color("C98B4A")
	for side: float in [-1.0, 1.0]:
		var rim := at + turn * Vector3(side * 0.5, 1.0, 0)
		_kit.tube(rim - turn.x * 0.06, rim + turn.x * 0.06, 1.0, wood, 20)
		_kit.tube(rim + turn.x * side * 0.06, rim + turn.x * side * 0.09, 0.24, FRAME, 10)
		for i in 4:
			var spin := turn * Basis(Vector3.RIGHT, PI * i / 4.0)
			_kit.box(rim + turn.x * side * 0.075, Vector3(0.05, 1.8, 0.14), wood.darkened(0.25), spin, 0.0)
	_kit.tube(at + turn * Vector3(-0.44, 1, 0), at + turn * Vector3(0.44, 1, 0), 0.7, INK.lightened(0.08), 18)
	for i in 6:
		var x := -0.36 + i * 0.145
		_kit.tube(at + turn * Vector3(x - 0.05, 1, 0), at + turn * Vector3(x + 0.05, 1, 0), 0.74, INK.lightened(0.16), 18)


# --- Capacitor yard ----------------------------------------------------------------

func _bay() -> void:
	_capacitors(Vector3(-7.4, 0, -13.5), 5)
	_capacitors(Vector3(4.0, 0, -13.3), 4)
	# The line gantry stands over both banks and carries the wires to the transformer.
	_kit.batch = "steel"
	for x: float in [-12.2, 8.9]:
		_solid(Vector3(x, 2.0, -13.4), Vector3(0.9, 4.0, 0.9), Basis.IDENTITY, self)
		_kit.box(Vector3(x, 0.25, -13.4), Vector3(1.0, 0.5, 1.0), SLAB_DARK)
		_kit.lattice(Vector3(x, 0.5, -13.4), Vector3(x, 9.8, -13.4), 0.84, 0.7, 0.06, GALVANISED)
	_kit.lattice(Vector3(-13.2, 9.7, -13.4), Vector3(9.9, 9.7, -13.4), 0.8, 0.8, 0.06, GALVANISED)
	for k in 3:
		var hook := Vector3(-7.0 + k * 3.2, 9.25, -13.4)
		_insulator(hook, hook + Vector3.DOWN * 0.8, 5, 0.22)
	_kit.batch = "wires"
	for k in 3:
		_wire(Vector3(-7.0 + k * 3.2, 9.9, -13.4), Vector3(0.5 + k * 3.4, 17.5, -43.0), 1.6, 0.05, 8)
	# Each sign sits inside one wall panel, beside the gate it names.
	_kit.batch = "walls"
	for plaque: Array in [["RING ROAD", 4.42, -1.0], ["RING ROAD", -11.42, -1.0]]:
		var face := Vector3(plaque[1], 5.0, BLAST_Z + float(plaque[2]) * 0.27)
		_kit.box(face, Vector3(2.5, 0.62, 0.08), HAZARD, Basis.IDENTITY, 0.02)
		_sign(plaque[0], face + Vector3(0, 0.01, float(plaque[2]) * 0.05), 0.0 if plaque[2] > 0.0 else 180.0, 62, INK)


## Shelves of capacitor cans in a steel rack; too tall to climb.
func _capacitors(at: Vector3, bays: int) -> void:
	var length := bays * 1.16 + 0.3
	_solid(at + Vector3.UP * 1.7, Vector3(length, 3.4, 1.5), Basis.IDENTITY, self)
	_kit.batch = "props"
	_kit.box(at + Vector3.UP * 0.18, Vector3(length, 0.36, 1.5), SLAB_DARK)
	for i in bays + 1:
		for z: float in [-0.66, 0.66]:
			_kit.box(at + Vector3((i - bays * 0.5) * 1.16, 1.85, z), Vector3(0.12, 3.1, 0.12), FRAME, Basis.IDENTITY, 0.0)
	for row in 3:
		var y := 0.62 + row * 1.0
		_kit.box(at + Vector3(0, y, 0), Vector3(length - 0.1, 0.12, 1.42), FRAME, Basis.IDENTITY, 0.02)
		for i in bays * 2:
			var x := (i - bays + 0.5) * 0.58
			for z: float in [-0.36, 0.36]:
				_kit.box(at + Vector3(x, y + 0.42, z), Vector3(0.44, 0.7, 0.5), [Color("D9E7DF"), Color("BFD5D0")][(i + row) % 2], Basis.IDENTITY, 0.03)
				_kit.tube(at + Vector3(x, y + 0.77, z), at + Vector3(x, y + 0.9, z), 0.06, PORCELAIN, 6)
	_kit.box(at + Vector3(0, 3.42, 0), Vector3(length, 0.1, 1.5), HAZARD, Basis.IDENTITY, 0.02)
	for x: float in [-0.5, 0.5]:
		_insulator(at + Vector3(x * (length - 0.8), 3.46, 0), at + Vector3(x * (length - 0.8), 4.5, 0), 5, 0.2)
	_kit.tube(at + Vector3(-0.5 * (length - 0.8), 4.72, 0), at + Vector3(0.5 * (length - 0.8), 4.72, 0), 0.07, COPPER, 8)


# --- Control house ----------------------------------------------------------------

func _deck() -> void:
	# A solid plinth carries the terrace; the ramp climbs its west side.
	_mass(Vector3(16.4, DECK_Y * 0.5, -0.75), Vector3(6.8, DECK_Y, 15.5))
	_mass(Vector3(11.5, DECK_Y * 0.5, -0.5), Vector3(3.0, DECK_Y, 3.0))
	_kit.batch = "house"
	_kit.ground_shade = false
	for z in 5:
		_kit.box(Vector3(16.4, DECK_Y + 0.012, -0.1 + z * 1.6), Vector3(6.7, 0.03, 1.5), SLAB if z % 2 else SLAB.darkened(0.05), Basis.IDENTITY, 0.0)
	_kit.box(Vector3(13.03, DECK_Y - 0.12, 4.0), Vector3(0.16, 0.26, 6.0), HAZARD, Basis.IDENTITY, 0.02)
	_kit.box(Vector3(9.97, DECK_Y - 0.12, -0.5), Vector3(0.16, 0.26, 3.1), HAZARD, Basis.IDENTITY, 0.02)
	_kit.ground_shade = true
	var run := 9.0
	var angle := atan2(DECK_Y, run)
	var tilt := Basis(Vector3.RIGHT, angle)
	var length := sqrt(run * run + DECK_Y * DECK_Y)
	var middle := Vector3(11.5, DECK_Y * 0.5, 5.5)
	_solid(middle - tilt.y * 0.15, Vector3(2.9, 0.3, length), tilt, self)
	_kit.box(middle - tilt.y * 0.15, Vector3(2.9, 0.3, length), GALVANISED, tilt, 0.0)
	for i in 14:
		_kit.box(middle + tilt * Vector3(0, 0.008, (i - 6.5) * 0.66), Vector3(2.4, 0.024, 0.09), FRAME, tilt, 0.0)
	# Ramp walls carry a mesh guard to 6 m: the gate cannot be skipped by jumping,
	# and nobody can stand on top out of reach.
	for x: float in [9.9, 13.1]:
		var south := 10.45
		var north := 1.0 if x < 12.0 else 7.0
		var at := Vector3(x, 2.1, (south + north) * 0.5)
		_solid(at + Vector3.UP * 0.9, Vector3(0.3, 6.0, south - north), Basis.IDENTITY, self)
		_guard(Vector3(x, 4.2, south), Vector3(x, 4.2, north), 1.8)
		var parts := maxi(1, roundi((south - north) / 2.4))
		for i in parts:
			var deep := (south - north) / parts
			_kit.box(Vector3(x, 2.05, north + (i + 0.5) * deep), Vector3(0.3, 4.1, deep - 0.03), SLAB, Basis.IDENTITY, 0.05)
		_kit.box(at + Vector3.UP * 2.1, Vector3(0.4, 0.14, south - north), HAZARD, Basis.IDENTITY, 0.03)
	_wall_services()
	_portal_beam(Vector3(11.5, 0, 10.2), 0.0, 2.9, 4.2)
	_solid(Vector3(11.5, 5.1, 10.2), Vector3(3.2, 1.8, 0.3), Basis.IDENTITY, self)
	_guard(Vector3(9.9, 4.2, 10.2), Vector3(13.1, 4.2, 10.2), 1.8)
	_gate_marker(Vector3(11.5, 5.6, 10.2), "CONTROL")
	_handrail(Vector3(9.97, DECK_Y, -2.0), Vector3(9.97, DECK_Y, 1.0))
	_handrail(Vector3(9.97, DECK_Y, -2.0), Vector3(13.0, DECK_Y, -2.0))
	_handrail(Vector3(13.03, DECK_Y, 1.0), Vector3(13.03, DECK_Y, 7.0))
	# Louvred screen at the south end keeps jumps inside the fence.
	_solid(Vector3(16.4, DECK_Y + 1.5, 6.9), Vector3(6.8, 3.0, 0.2), Basis.IDENTITY, self)
	for i in 5:
		_kit.box(Vector3(13.1 + i * 1.65, DECK_Y + 1.5, 6.9), Vector3(0.16, 3.0, 0.26), FRAME, Basis.IDENTITY, 0.03)
	for i in 10:
		_kit.box(Vector3(16.4, DECK_Y + 0.28 + i * 0.3, 6.9), Vector3(6.6, 0.2, 0.06), GALVANISED, Basis(Vector3.RIGHT, 0.55), 0.0)
	_house()


## Mesh between posts along a straight line, starting at the given height.
func _guard(a: Vector3, b: Vector3, tall: float) -> void:
	var along := b - a
	var turn := Basis(Vector3.UP, atan2(-along.z, along.x))
	var length := along.length()
	_kit.batch = "house"
	var posts := maxi(1, roundi(length / 2.4))
	for i in posts + 1:
		_kit.box(a.lerp(b, float(i) / posts) + Vector3.UP * tall * 0.5, Vector3(0.1, tall, 0.1), FRAME, turn, 0.0)
	_kit.box((a + b) * 0.5 + Vector3.UP * tall, Vector3(length + 0.1, 0.09, 0.12), HAZARD, turn, 0.0)
	var screen := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(length, tall)
	screen.mesh = sheet
	screen.material_override = _mesh_paint()
	screen.transform = Transform3D(turn, (a + b) * 0.5 + Vector3.UP * tall * 0.5)
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(screen)


## Closes the slot between the spare transformer and the ramp wall.
func _slot_cabinet() -> void:
	_solid(Vector3(9.45, 1.1, 8.2), Vector3(0.8, 2.2, 2.2), Basis.IDENTITY, self)
	_kit.batch = "house"
	_kit.box(Vector3(9.45, 1.1, 8.2), Vector3(0.8, 2.2, 2.2), GALVANISED.darkened(0.2), Basis.IDENTITY, 0.05)
	for z: float in [7.65, 8.75]:
		_kit.box(Vector3(9.45, 1.15, z), Vector3(0.84, 1.8, 0.95), GALVANISED.darkened(0.08), Basis.IDENTITY, 0.03)


## Pipes, cable trays and junction boxes break up the long concrete faces. All sit
## within a hand's width of the wall, so nothing catches a runner.
func _wall_services() -> void:
	_slot_cabinet()
	_kit.batch = "house"
	for row: Array in [[2.95, COPPER], [3.2, TANK], [3.45, GALVANISED]]:
		_kit.tube(Vector3(9.69, row[0], 1.2), Vector3(9.69, row[0], 10.3), 0.07, row[1], 8)
	for i in 4:
		_kit.box(Vector3(9.7, 3.2, 1.9 + i * 2.6), Vector3(0.12, 0.8, 0.14), FRAME, Basis.IDENTITY, 0.0)
	for z: float in [3.7, 6.3]:
		_kit.box(Vector3(9.7, 1.65, z), Vector3(0.14, 0.95, 0.7), GALVANISED, Basis.IDENTITY, 0.03)
		_kit.box(Vector3(9.62, 1.85, z), Vector3(0.03, 0.24, 0.42), HAZARD, Basis.IDENTITY, 0.0)
		_kit.tube(Vector3(9.69, 2.1, z), Vector3(9.69, 2.95, z), 0.05, COPPER, 6)
	# West face of the house plinth, seen from the east lane.
	_kit.tube(Vector3(12.86, 2.35, -8.2), Vector3(12.86, 2.35, -2.1), 0.08, COPPER, 8)
	for z: float in [-7.2, -5.2, -3.2]:
		_kit.box(Vector3(12.88, 2.35, z), Vector3(0.12, 0.34, 0.12), FRAME, Basis.IDENTITY, 0.0)
	# The tunnel housing behind the dividing wall is a real block in the capacitor yard.
	_solid(Vector3(-1.6, 1.58, BLAST_Z - 1.0), Vector3(3.04, 3.16, 2.0), Basis.IDENTITY, self)
	_kit.box(Vector3(-1.6, 1.3, BLAST_Z - 1.85), Vector3(2.1, 2.6, 0.08), SLAB_DARK, Basis.IDENTITY, 0.0)
	for i in 7:
		_kit.box(Vector3(-2.86 + i * 0.42, 2.93, BLAST_Z - 1.99), Vector3(0.22, 0.4, 0.03), HAZARD if i % 2 else INK, Basis(Vector3.BACK, 0.5), 0.0)
	for y: float in [0.7, 1.35, 2.0]:
		_kit.box(Vector3(-1.6, y, BLAST_Z - 1.93), Vector3(1.9, 0.5, 0.12), GALVANISED.darkened(0.1), Basis.IDENTITY, 0.03)


## A solid block faced with precast panels.
func _mass(at: Vector3, size: Vector3) -> void:
	_solid(at, size, Basis.IDENTITY, self)
	_kit.batch = "house"
	_kit.box(at, size - Vector3(0.06, 0, 0.06), SLAB_DARK, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		for axis in 2:
			var length := size.z if axis == 0 else size.x
			var parts := maxi(1, roundi(length / 2.5))
			for i in parts:
				var along := ((i + 0.5) / parts - 0.5) * length
				var spot := at + (Vector3(side * (size.x * 0.5 - 0.06), 0.1, along) if axis == 0 else Vector3(along, 0.1, side * (size.z * 0.5 - 0.06)))
				var tile := Vector3(0.14, size.y - 0.7, length / parts - 0.12) if axis == 0 else Vector3(length / parts - 0.12, size.y - 0.7, 0.14)
				_kit.box(spot, tile, SLAB if i % 2 else SLAB.darkened(0.06), Basis.IDENTITY, 0.05)


func _handrail(a: Vector3, b: Vector3) -> void:
	var middle := (a + b) * 0.5
	var turned := absf(b.z - a.z) > absf(b.x - a.x)
	var length := a.distance_to(b)
	_solid(middle + Vector3.UP * 0.55, Vector3(0.1, 1.1, length) if turned else Vector3(length, 1.1, 0.1), Basis.IDENTITY, self)
	for y: float in [0.55, 1.08]:
		_kit.tube(a + Vector3.UP * y, b + Vector3.UP * y, 0.045, HAZARD, 6)
	var posts := maxi(1, roundi(length / 1.5))
	for i in posts + 1:
		var foot := a.lerp(b, float(i) / posts)
		_kit.tube(foot, foot + Vector3.UP * 1.08, 0.04, HAZARD, 6)


func _house() -> void:
	const X0 := 13.0
	const X1 := 19.75
	const Z0 := -8.5
	const Z1 := -2.3
	const TOP := 6.1
	var white := Color("DCEBE3")
	_kit.batch = "house"
	_kit.ground_shade = false
	_kit.box(Vector3((X0 + X1) * 0.5, DECK_Y + 0.02, (Z0 + Z1) * 0.5), Vector3(X1 - X0, 0.05, Z1 - Z0), Color("34545B"), Basis.IDENTITY, 0.0)
	# Back wall is full height, so the locked yard cannot be reached from here.
	_solid(Vector3(16.4, 4.9, Z0), Vector3(6.8, 3.8, 0.3), Basis.IDENTITY, self)
	_kit.box(Vector3(16.4, 4.9, Z0), Vector3(6.8, 3.8, 0.3), white, Basis.IDENTITY, 0.04)
	# West wall: sill, long window, head.
	_house_wall(Vector3(X0 + 0.15, 0, (Z0 + Z1) * 0.5), Vector3(0.3, 0, Z1 - Z0), white, TOP)
	# South wall with an open doorway between two windows.
	_house_wall(Vector3(X0 + 0.95, 0, Z1), Vector3(1.9, 0, 0.3), white, TOP)
	_house_wall(Vector3(18.6, 0, Z1), Vector3(2.3, 0, 0.3), white, TOP)
	_solid(Vector3(16.17, 5.75, Z1), Vector3(2.55, 0.7, 0.3), Basis.IDENTITY, self)
	_kit.box(Vector3(16.17, 5.75, Z1), Vector3(2.55, 0.7, 0.3), white, Basis.IDENTITY, 0.03)
	for x: float in [14.95, 17.4]:
		_kit.box(Vector3(x, 4.25, Z1), Vector3(0.14, 2.5, 0.42), FRAME, Basis.IDENTITY, 0.02)
	# Roof with a deep eave, a teal band and rooftop kit.
	_solid(Vector3(16.3, TOP + 0.17, -5.35), Vector3(7.5, 0.34, 7.3), Basis.IDENTITY, self)
	_kit.box(Vector3(16.3, TOP + 0.17, -5.35), Vector3(7.5, 0.34, 7.3), TANK_DARK, Basis.IDENTITY, 0.06)
	_kit.box(Vector3(16.3, TOP + 0.42, -5.35), Vector3(6.9, 0.18, 6.7), SLAB_DARK, Basis.IDENTITY, 0.04)
	_kit.box(Vector3(15.0, TOP + 0.95, -6.4), Vector3(1.7, 0.9, 1.3), GALVANISED)
	for i in 5:
		_kit.box(Vector3(15.0, TOP + 0.65 + i * 0.15, -5.73), Vector3(1.4, 0.06, 0.05), FRAME, Basis.IDENTITY, 0.0)
	_kit.lattice(Vector3(18.3, TOP + 0.5, -6.6), Vector3(18.3, TOP + 5.2, -6.6), 0.4, 0.2, 0.03, GALVANISED)
	_kit.tube(Vector3(18.3, TOP + 3.6, -6.4), Vector3(18.3, TOP + 3.6, -6.15), 0.5, white, 14, 0.42)
	_box(Vector3(18.3, TOP + 5.3, -6.6), Vector3(0.16, 0.16, 0.16), Color("FF5A44"), false, true)
	# Desk and mimic board against the back wall.
	_solid(Vector3(15.6, DECK_Y + 0.5, -7.9), Vector3(4.4, 1.0, 0.8), Basis.IDENTITY, self)
	_kit.box(Vector3(15.6, DECK_Y + 0.5, -7.9), Vector3(4.4, 1.0, 0.8), FRAME)
	_kit.box(Vector3(15.6, DECK_Y + 1.02, -7.9), Vector3(4.5, 0.08, 0.9), white, Basis.IDENTITY, 0.02)
	_kit.box(Vector3(15.9, 5.0, -8.3), Vector3(4.9, 1.7, 0.1), INK, Basis.IDENTITY, 0.03)
	for i in 4:
		_box(Vector3(14.1 + i * 1.2, 5.45 - 0.42 * (i % 2), -8.24), Vector3(1.24, 0.05, 0.03), GLOW, false, true)
		_box(Vector3(14.7 + i * 1.2, 5.03, -8.235), Vector3(0.05, 0.86, 0.03), GLOW if i % 2 else HAZARD, false, true)
	for x: float in [14.4, 15.6, 16.8]:
		_kit.box(Vector3(x, DECK_Y + 1.35, -7.95), Vector3(0.7, 0.46, 0.08), INK, Basis(Vector3.RIGHT, -0.15), 0.02)
		_box(Vector3(x, DECK_Y + 1.36, -7.9), Vector3(0.6, 0.36, 0.02), Color("6CE8D2"), false, true).basis = Basis(Vector3.RIGHT, -0.15)
	_kit.ground_shade = true
	_lamp(Vector3(16.3, 5.6, -5.2), Color("D9FFE8"), 1.6, 9.0)
	_box(Vector3(16.3, 6.06, -5.2), Vector3(2.6, 0.06, 0.3), Color("F1FFF7"), false, true)


func _house_wall(at: Vector3, size: Vector3, tint: Color, top: float) -> void:
	# Bullets and zombies meet the glass as wall, so the whole panel is solid.
	_solid(at + Vector3.UP * (DECK_Y + top) * 0.5, Vector3(size.x, top - DECK_Y, size.z), Basis.IDENTITY, self)
	_kit.box(at + Vector3.UP * (DECK_Y + 0.55), Vector3(size.x, 1.1, size.z), tint, Basis.IDENTITY, 0.03)
	_kit.box(at + Vector3.UP * (top - 0.3), Vector3(size.x, 0.6, size.z), tint, Basis.IDENTITY, 0.03)
	var wide := maxf(size.x, size.z)
	var along := Vector3.RIGHT if size.x > size.z else Vector3.BACK
	var thin := minf(size.x, size.z)
	var pane := Vector3.ONE * (thin * 0.35)
	_box(at + Vector3.UP * (DECK_Y + 1.8), pane * (Vector3.ONE - along - Vector3.UP) + along * (wide - 0.1) + Vector3.UP * 1.42, Color("79CDBE"), false, true)
	_kit.box(at + Vector3.UP * (DECK_Y + 2.05), Vector3.ONE * thin * 0.7 * (Vector3.ONE - along - Vector3.UP) + along * (wide - 0.1) + Vector3.UP * 0.07, tint, Basis.IDENTITY, 0.0)
	var parts := maxi(1, roundi(wide / 1.3))
	for i in parts + 1:
		var spot := at + along * ((float(i) / parts - 0.5) * (wide - 0.14)) + Vector3.UP * (DECK_Y + 1.8)
		_kit.box(spot, Vector3.ONE * thin * (Vector3.ONE - along - Vector3.UP) + along * 0.14 + Vector3.UP * 1.44, tint, Basis.IDENTITY, 0.0)


# --- Shop, gates and zombie entrances -------------------------------------------------

func _supply() -> void:
	# A line crew's container, open along the side that faces the yard.
	var turn := Basis(Vector3.UP, PI * 0.5)
	var at := supply_at
	var body := Color("E2703A")
	_kit.batch = "props"
	_solid(at + Vector3(0.1, 0.5, 0), Vector3(0.9, 1.0, 3.6), Basis.IDENTITY, self)
	_kit.box(at + Vector3(0.1, 0.48, 0), Vector3(0.86, 0.96, 3.6), body)
	_kit.box(at + Vector3(0.12, 1.02, 0), Vector3(1.0, 0.09, 3.7), SLAB, Basis.IDENTITY, 0.03)
	_kit.box(at + Vector3(-1.02, 1.55, 0), Vector3(0.1, 3.1, 4.2), body.darkened(0.3))
	for z: float in [-2.05, 2.05]:
		_solid(at + Vector3(-0.35, 1.55, z), Vector3(1.5, 3.1, 0.14), Basis.IDENTITY, self)
		_kit.box(at + Vector3(-0.35, 1.55, z), Vector3(1.5, 3.1, 0.14), body)
	# A mesh screen above the counter: goods stay visible, nobody can hide behind it.
	_solid(at + Vector3(-0.45, 1.6, 0), Vector3(1.0, 3.2, 4.0), Basis.IDENTITY, self)
	_kit.box(at + Vector3(-0.2, 3.16, 0), Vector3(1.9, 0.16, 4.4), body)
	for i in 7:
		_kit.box(at + Vector3(0.78, 3.0, -1.86 + i * 0.62), Vector3(0.1, 0.34, 0.6), Color.WHITE if i % 2 else HAZARD, Basis.IDENTITY, 0.0)
	for row in 3:
		_kit.box(at + Vector3(-0.72, 1.3 + row * 0.56, 0), Vector3(0.5, 0.06, 3.9), FRAME, Basis.IDENTITY, 0.0)
		for i in 7:
			_kit.box(at + Vector3(-0.7, 1.5 + row * 0.56, -1.65 + i * 0.55), Vector3(0.34, 0.32, 0.38), [TANK, HAZARD, SLAB, PORCELAIN][(i * 2 + row) % 4], turn, 0.03)
	_kit.box(at + Vector3(0.7, 3.62, 0), Vector3(0.12, 0.78, 3.7), INK, Basis.IDENTITY, 0.03)
	_sign("SUPPLIES", at + Vector3(0.775, 3.63, 0), 90.0, 105, HAZARD)
	_lamp(at + Vector3(1.6, 2.7, 0), Color("FFD9A0"), 1.5, 6.0)
	_box(at + Vector3(0.4, 3.04, 0), Vector3(0.18, 0.05, 3.2), Color("FFEFD2"), false, true)


func _opening(at: Vector3, yaw: float) -> void:
	# A concrete cable tunnel mouth with a bent grille; zombies step out of the dark.
	var turn := Basis(Vector3.UP, deg_to_rad(yaw))
	var raised := at.y > 1.0
	_kit.batch = "walls"
	_kit.ground_shade = not raised
	for side: float in [-1.0, 1.0]:
		_kit.box(at + turn * Vector3(side * 1.27, 1.45, -1.72), Vector3(0.5, 2.9, 2.36), SLAB_DARK, turn, 0.07)
		_kit.box(at + turn * Vector3(side * 1.0, 1.3, -0.53), Vector3(0.09, 2.6, 0.09), HAZARD, turn, 0.0)
		_solid(at + turn * Vector3(side * 1.27, 1.45, -0.62), Vector3(0.5, 2.9, 0.18), turn, self)
	_kit.box(at + turn * Vector3(0, 2.88, -1.72), Vector3(3.04, 0.56, 2.42), SLAB_DARK, turn, 0.08)
	_box(at + turn * Vector3(0, 1.3, -0.6), Vector3(2.06, 2.6, 0.04), Color("050A0C"), false, true).basis = turn
	for i in 6:
		_kit.box(at + turn * Vector3(-0.85 + i * 0.34, 2.88, -0.49), Vector3(0.16, 0.44, 0.02), HAZARD if i % 2 else INK, turn * Basis(Vector3.BACK, 0.5), 0.0)
	# What is left of the grille.
	_kit.tube(at + turn * Vector3(-0.75, 2.6, -0.52), at + turn * Vector3(-0.62, 1.2, -0.46), 0.035, GALVANISED, 6)
	_kit.tube(at + turn * Vector3(-0.4, 2.6, -0.52), at + turn * Vector3(-0.34, 1.75, -0.44), 0.035, GALVANISED, 6)
	_kit.tube(at + turn * Vector3(0.78, 2.6, -0.52), at + turn * Vector3(0.72, 0.9, -0.46), 0.035, GALVANISED, 6)
	_kit.ground_shade = true


func _shutter(at: Vector3, index: int) -> Node3D:
	var door: Dictionary = doors[index]
	var root := Node3D.new()
	root.position = at
	add_child(root)
	_solid(Vector3(0, 1.4, 0), Vector3(3.0, 2.8, 0.24), Basis.IDENTITY, root)
	var panel := Kit.new()
	for i in 7:
		panel.box(Vector3(0, 0.2 + i * 0.4, 0), Vector3(2.94, 0.37, 0.2), GALVANISED if i % 2 else GALVANISED.darkened(0.08), Basis.IDENTITY, 0.04)
	for side: float in [-1.0, 1.0]:
		panel.box(Vector3(0, 1.72, side * 0.12), Vector3(2.3, 0.98, 0.06), INK, Basis.IDENTITY, 0.02)
	panel.commit(root, Kit.painted())
	for face: float in [-1.0, 1.0]:
		var yaw := 0.0 if face > 0.0 else 180.0
		_sign(String(door["name"]), Vector3(0, 1.93, face * 0.17), yaw, 46, Color.WHITE, root)
		_sign("%d POINTS" % door["cost"], Vector3(0, 1.55, face * 0.17), yaw, 46, HAZARD, root)
	return root
