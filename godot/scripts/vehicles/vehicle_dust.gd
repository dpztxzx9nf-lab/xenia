extends Node3D
## What the tyres throw up, for each rear wheel by the ground that wheel is on: white smoke from a
## tyre sliding on pavement, and dust and clods from anything softer. Every emitter is made once,
## with the vehicle, and only switched on and steered. One material serves them all.

## The dust of each surface: tint, puff size, lift, and how it falls.
const GROUND := {
	"dirt": {"tint": Color("A08257"), "clod": Color("6B4E33"), "size": 1.0, "rise": 1.2, "fall": -1.2},
	"sand": {"tint": Color("CF9C66"), "clod": Color("A9743F"), "size": 1.35, "rise": 1.0, "fall": 0.2},
	"grass": {"tint": Color("9A8F62"), "clod": Color("4F7A35"), "size": 0.8, "rise": 0.8, "fall": -1.4},
	"rock": {"tint": Color("A39A8F"), "clod": Color("77706A"), "size": 0.75, "rise": 1.0, "fall": -1.8},
	"gravel": {"tint": Color("AE9670"), "clod": Color("7D6A50"), "size": 0.9, "rise": 1.1, "fall": -1.0},
	"packed": {"tint": Color("E4EAF2"), "clod": Color("DCE4EE"), "size": 0.7, "rise": 0.8, "fall": -1.6},
	"snow": {"tint": Color("EEF2F8"), "clod": Color("E6ECF4"), "size": 1.1, "rise": 1.3, "fall": -1.6},
}
const SPRAY := {"tint": Color("C9D3DA"), "clod": Color("C9D3DA"), "size": 0.75, "rise": 1.3, "fall": -3.0}
const SOAKED := 0.4  # From this wet on a road throws up spray, and no tyre smokes on it.
const HARBOR := {"tint": Color("B9C7CC"), "clod": Color("8B9698"), "size": 0.8, "rise": 1.5, "fall": -3.4}
const SMOKE := {"tint": Color("F0F1F4"), "size": 1.45, "rise": 0.8, "fall": 0.9}
const SMOKE_PUFFS := 44  # For each wheel.
const DUST_PUFFS := 34
const CLODS := 12
const ROLLING := 7.0  # Metres a second before a rolling wheel raises dust.
const SLIDING := 2.6
const FAR := 95.0
const DRAGGED := 0.45  # How much of the vehicle's speed the dust is carried along at.

static var _puff: ArrayMesh
static var _clod: BoxMesh

var _smoke: Array[CPUParticles3D] = []
var _dust: Array[CPUParticles3D] = []
var _clods: Array[CPUParticles3D] = []
var _landed := 0.0  # What is left of the puff from a landing.
var _looks: Array[Dictionary] = [{}, {}]  # What each wheel's dust is tinted for.


func _ready() -> void:
	if DisplayServer.get_name() == "headless" or not _smoke.is_empty():
		return
	if _puff == null:
		_make_meshes()
	var swell := Curve.new()
	swell.max_value = 1.6
	swell.add_point(Vector2(0.0, 0.40))
	swell.add_point(Vector2(0.28, 1.0))
	swell.add_point(Vector2(1.0, 1.55))
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.7, 0.9))
	shrink.add_point(Vector2(1.0, 0.0))
	var thin := Gradient.new()
	thin.set_color(0, Color(1, 1, 1, 0.42))
	thin.set_color(1, Color(1, 1, 1, 0.0))
	for i in 2:
		var smoke := _emitter(_puff, SMOKE_PUFFS, 0.85, swell, thin)
		smoke.color = SMOKE["tint"]
		_smoke.append(smoke)
		_dust.append(_emitter(_puff, DUST_PUFFS, 0.70, swell, thin))
		var clods := _emitter(_clod, CLODS, 0.55, shrink, null)
		clods.spread = 22.0
		clods.particle_flag_rotate_y = true
		clods.angle_max = 360.0
		clods.scale_amount_min = 0.5
		clods.scale_amount_max = 1.3
		_clods.append(clods)


static func _make_meshes() -> void:
	var soft := Boot.matte(Color.WHITE)
	soft.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	soft.vertex_color_use_as_albedo = true
	soft.vertex_color_is_srgb = true
	var ball := SphereMesh.new()
	ball.radius = 0.24
	ball.height = 0.42
	ball.radial_segments = 12
	ball.rings = 6
	# Lit almost evenly from above, so puffs melt into one flat cloud and do not look like balls.
	var parts := ball.get_mesh_arrays()
	var normals: PackedVector3Array = parts[Mesh.ARRAY_NORMAL]
	for i in normals.size():
		normals[i] = (normals[i] * 0.22 + Vector3.UP).normalized()
	parts[Mesh.ARRAY_NORMAL] = normals
	parts[Mesh.ARRAY_TANGENT] = null
	_puff = ArrayMesh.new()
	_puff.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, parts)
	_puff.surface_set_material(0, soft)
	var hard := Boot.matte(Color.WHITE)
	hard.vertex_color_use_as_albedo = true
	hard.vertex_color_is_srgb = true
	_clod = BoxMesh.new()
	_clod.size = Vector3(0.07, 0.05, 0.06)
	_clod.material = hard


func _emitter(mesh: Mesh, amount: int, lifetime: float, size: Curve, fade: Gradient) -> CPUParticles3D:
	var made := CPUParticles3D.new()
	made.emitting = false
	made.mesh = mesh
	made.amount = amount
	made.lifetime = lifetime
	made.spread = 13.0
	made.scale_amount_curve = size
	made.color_ramp = fade
	made.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	made.emission_sphere_radius = 0.14
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(made)
	return made


## Wheels that come down hard throw up a puff of whatever they land on.
func land(speed: float) -> void:
	_landed = clampf(speed / 9.0, 0.2, 1.0)


func follow(buggy: Node3D) -> void:
	if _smoke.is_empty():
		return
	_landed = maxf(0.0, _landed - get_process_delta_time() * 4.0)
	var pace := absf(buggy.speed)
	var slide: float = maxf(smoothstep(SLIDING, SLIDING + 5.0, absf(buggy.slip)), buggy.drift_amount() * 0.8 if buggy.drifting() else 0.0)
	slide = maxf(slide, _landed)
	# The driven tyres also slip when they pull harder than they grip, and when the handbrake holds them.
	var spinning: bool = buggy.throttle > 0.7 and pace < 16.0 and (buggy.boosting or buggy.body.skid > 0.25) and pace > 0.8
	var locked: bool = buggy.handbrake and pace > 4.0
	var near := false
	if pace > 0.8 and buggy.grounded() and (slide > 0.0 or spinning or locked or pace > ROLLING):
		var eye := get_viewport().get_camera_3d()
		near = eye != null and eye.global_position.distance_squared_to(global_position) < FAR * FAR
	var wheels: Array[Vector3] = buggy.model.wheels
	for i in 2:
		# A bike has one rear wheel for both.
		var wheel := wheels.size() - 2 + i
		var there := near and wheel * 2 >= wheels.size() and bool(buggy.body.contacts[wheel].hit)
		var on_road: bool = there and buggy.body.contacts[wheel].surface == "asphalt"
		var soaked: bool = on_road and buggy.road_wet.is_valid() and float(buggy.road_wet.call()) > SOAKED
		var hard := on_road and not soaked
		var smoking := hard and (slide > 0.0 or spinning or locked)
		var dusty := there and not hard and (slide > 0.0 or spinning or locked or pace > ROLLING)
		var digging: bool = dusty and not soaked and (slide > 0.15 or spinning or locked or (buggy.throttle > 0.7 and pace > ROLLING))
		_switch(_smoke[i], smoking)
		_switch(_dust[i], dusty)
		_switch(_clods[i], digging)
		if not smoking and not dusty:
			continue
		var at := Vector3(wheels[wheel].x, buggy.wheel_heights[wheel] + 0.08, wheels[wheel].z + 0.30)
		var up: Vector3 = buggy.up_way()
		var force := maxf(slide, 0.7 if spinning or locked else 0.0)
		if smoking:
			# Smoke hangs where it was made.
			_aim(_smoke[i], at, SMOKE, 0.65 + 0.5 * force, Vector3(buggy.slip * 0.2, 1.1, 1.2 - pace * 0.2), up)
			continue
		var surface: String = buggy.body.contacts[wheel].surface
		var look: Dictionary = SPRAY if soaked else HARBOR if surface == "sand" and buggy.ground_kind() == "harbor_utility" else GROUND.get(surface, GROUND["dirt"])
		if not is_same(look, _looks[i]):
			_looks[i] = look
			_dust[i].color = look["tint"]
			_clods[i].color = look["clod"]
		var thick := lerpf(0.55, 0.85, clampf(pace / 25.0, 0.0, 1.0)) + 0.4 * force
		_aim(_dust[i], at, look, thick, Vector3(buggy.slip * DRAGGED, float(look["rise"]) * 1.6, 1.6 - pace * DRAGGED), up)
		if digging:
			var clods := _clods[i]
			clods.position = at
			var throw := Vector3(buggy.slip * 0.5, 2.6 + force, 3.0 - pace * 0.55)
			clods.direction = throw.normalized()
			clods.initial_velocity_min = throw.length() * 0.7
			clods.initial_velocity_max = throw.length() * 1.2
			clods.gravity = up * -14.0


static func _switch(emitter: CPUParticles3D, on: bool) -> void:
	if emitter.emitting != on:
		emitter.emitting = on


## Directions are in the vehicle's own space; the pull is in the world's.
static func _aim(emitter: CPUParticles3D, at: Vector3, look: Dictionary, thick: float, throw: Vector3, up: Vector3) -> void:
	var size: float = look["size"] * thick
	emitter.position = at
	emitter.direction = throw.normalized()
	emitter.initial_velocity_min = throw.length() * 0.75
	emitter.initial_velocity_max = throw.length() * 1.15
	emitter.scale_amount_min = size * 0.6
	emitter.scale_amount_max = size * 1.4
	emitter.gravity = up * float(look["fall"])
