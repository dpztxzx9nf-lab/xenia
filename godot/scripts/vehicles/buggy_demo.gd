extends Node3D
## A small test track for the buggy, played with the real player and cameras. Open it with
##   godot --path godot res://scripts/vehicles/buggy_demo.tscn -- --no-signin
## Climb in with the use key. It sits as far from the middle of the world as the open world does,
## so anything that shakes at that size shakes here too.

const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const Kit := preload("res://scripts/vehicles/vehicle_mesh.gd")
const GROUND := Boot.PLANET_RADIUS
const ASPHALT := Color("4B4F5C")
const GRASS := Color("4C7A3A")
const LINE := Color("FFF4D6")
const HALF_ROAD := 6.0
## The oval: two straights this long, joined by half circles of this radius.
const STRAIGHT := 620.0
const BEND := 90.0

var player: CharacterBody3D
var rig: Node3D
var buggy: Buggy
var keyless: Buggy
var night := false
var _sun := DirectionalLight3D.new()
var _air := WorldEnvironment.new()


func _ready() -> void:
	_build_sky()
	_build_ground()
	_build_props()
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	add_child(player)
	rig = Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var lens := Camera3D.new()
	lens.name = "Camera3D"
	lens.far = 4000.0
	lens.cull_mask = 1
	lens.current = true
	rig.add_child(lens)
	rig.target = player
	player.camera_rig = rig
	add_child(rig)
	player.global_position = Vector3(BEND - 3.4, GROUND + 0.05, 2.0)
	player.spawn_point = player.global_position
	buggy = _park(Vector3(BEND, GROUND, 0), true)
	keyless = _park(Vector3(BEND + 9.5, GROUND, 4), false)


func set_night(on: bool) -> void:
	night = on
	_sun.light_energy = 0.12 if on else 0.80
	_air.environment.background_color = Color("141A33") if on else Color("8FD3EE")
	_air.environment.ambient_light_color = Color("5B6BA8") if on else Color("D9E6FF")
	_air.environment.ambient_light_energy = 0.45 if on else 0.62
	_air.environment.fog_light_color = _air.environment.background_color


func _park(at: Vector3, key: bool) -> Buggy:
	var made := Buggy.new()
	made.flat_ground = true
	made.has_key = key
	made.local_player = player
	made.is_paved = on_road
	made.is_dark = func() -> bool: return night
	add_child(made)
	made.global_position = at
	made.settle()
	return made


## Distance from the middle of the track, for the oval and the short cut across it.
func on_road(at: Vector3) -> bool:
	var z := absf(at.z) - STRAIGHT * 0.5
	var out := absf(at.x) if z <= 0.0 else Vector2(at.x, z).length()
	return absf(out - BEND) < HALF_ROAD + 0.4 or (absf(at.z) < HALF_ROAD and absf(at.x) < BEND) or (at.x > BEND and at.x < BEND + 16.0 and absf(at.z) < 14.0)


func _build_sky() -> void:
	var air := Environment.new()
	air.background_mode = Environment.BG_COLOR
	air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	air.fog_enabled = true
	air.fog_density = 0.0011
	WorldGrade.apply(air)
	_air.environment = air
	add_child(_air)
	_sun.rotation_degrees = Vector3(-48, 140, 0)
	_sun.light_color = Color("FFF1D6")
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 90.0
	add_child(_sun)
	set_night(false)


func _build_ground() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.position.y = GROUND
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	slab.size = Vector3(1200, 2, 1600)
	shape.shape = slab
	shape.position.y = -1
	floor_body.add_child(shape)
	add_child(floor_body)
	var kit := Kit.new()
	kit.quad(Vector3(-600, 0, -800), Vector3(600, 0, -800), Vector3(600, 0, 800), Vector3(-600, 0, 800), Vector3.UP, GRASS)
	_strip(kit, -HALF_ROAD, HALF_ROAD, 0.012, ASPHALT, 1)
	_strip(kit, -HALF_ROAD + 0.25, -HALF_ROAD + 0.45, 0.024, LINE, 1)
	_strip(kit, HALF_ROAD - 0.45, HALF_ROAD - 0.25, 0.024, LINE, 1)
	_strip(kit, -0.08, 0.08, 0.024, Color("F7B317"), 2)
	kit.quad(Vector3(-BEND, 0.010, -HALF_ROAD), Vector3(BEND, 0.010, -HALF_ROAD), Vector3(BEND, 0.010, HALF_ROAD), Vector3(-BEND, 0.010, HALF_ROAD), Vector3.UP, ASPHALT)
	kit.quad(Vector3(BEND, 0.010, -14), Vector3(BEND + 16, 0.010, -14), Vector3(BEND + 16, 0.010, 14), Vector3(BEND, 0.010, 14), Vector3.UP, ASPHALT)
	kit.single(floor_body, Kit.painted(), "Track")


## A band around the oval. Every so many pieces are drawn, for dashed lines.
func _strip(kit: Kit, inner: float, outer: float, height: float, color: Color, every: int) -> void:
	var points: Array[Vector2] = []
	var outs: Array[Vector2] = []
	for i in 156:
		points.append(Vector2(BEND, lerpf(STRAIGHT * 0.5, -STRAIGHT * 0.5, i / 155.0)))
		outs.append(Vector2.RIGHT)
	for i in range(1, 72):
		var turn := PI * i / 72.0
		outs.append(Vector2(cos(turn), -sin(turn)))
		points.append(Vector2(0, -STRAIGHT * 0.5) + outs[-1] * BEND)
	for i in range(points.size()):
		points.append(-points[i])
		outs.append(-outs[i])
	for i in range(0, points.size(), every):
		var k := (i + 1) % points.size()
		var ring: Array[Vector3] = []
		for spot: Array in [[i, inner], [i, outer], [k, outer], [k, inner]]:
			var at: Vector2 = points[spot[0]] + outs[spot[0]] * spot[1]
			ring.append(Vector3(at.x, height, at.y))
		kit.quad(ring[0], ring[1], ring[2], ring[3], Vector3.UP, color)


func _build_props() -> void:
	var kit := Kit.new()
	kit.ground_shade = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var solid := StaticBody3D.new()
	solid.position.y = GROUND
	add_child(solid)
	for i in 420:
		var at := Vector3(rng.randf_range(-260, 260), 0, rng.randf_range(-560, 560))
		if on_road(at + Vector3(7, 0, 0)) or on_road(at - Vector3(7, 0, 0)) or on_road(at + Vector3(0, 0, 7)) or on_road(at - Vector3(0, 0, 7)):
			continue
		var tall := rng.randf_range(4.5, 8.0)
		kit.tube(at, at + Vector3(0, tall * 0.4, 0), 0.22, Color("8A5A3C"), 7)
		for k in 3:
			var low := tall * (0.28 + k * 0.2)
			kit.tube(at + Vector3(0, low, 0), at + Vector3(0, low + tall * 0.34, 0), tall * (0.25 - k * 0.055), [Color("2F8F5B"), Color("37A568"), Color("46BC78")][k], 9, 0.05)
		_block(solid, at + Vector3(0, 1.5, 0), Vector3(0.5, 3, 0.5))
	for i in 34:
		for side: float in [-1.0, 1.0]:
			var at := Vector3(BEND + side * (HALF_ROAD + 1.6), 0, 290 - i * 18)
			if absf(at.z) < 16:
				continue
			kit.box(at + Vector3(0, 0.45, 0), Vector3(0.14, 0.9, 0.14), LINE)
			kit.box(at + Vector3(0, 0.78, 0), Vector3(0.16, 0.14, 0.16), Color("E11851"))
	# A wall to hit and a ramp to jump, inside the oval on the grass and the short cut.
	kit.box(Vector3(20, 0.6, -40), Vector3(14, 1.2, 0.8), Color("E9E3D2"))
	for i in 7:
		kit.box(Vector3(14 + i * 2, 0.6, -40), Vector3(1.0, 1.22, 0.82), Color("E11851"))
	_block(solid, Vector3(20, 0.6, -40), Vector3(14, 1.2, 0.8))
	var lean := Basis(Vector3.BACK, -0.13)
	kit.box(Vector3(-20, 0.32, 0), Vector3(9, 0.24, 5), Color("F7B317"), lean)
	_block(solid, Vector3(-20, 0.32, 0), Vector3(9, 0.24, 5), lean)
	var made := kit.single(solid, Kit.painted(), "Props")
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _block(root: Node3D, at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.transform = Transform3D(turn, at)
	root.add_child(shape)
