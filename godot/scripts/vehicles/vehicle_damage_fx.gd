extends Node3D
## Smoke from a hurt engine, the odd spark from a failing one, and the cough of one that is short
## of fuel. It hangs on a vehicle's model where the engine is. Nothing is made until it is first
## needed, and one emitter of each kind is only switched on, tinted and steered after that.

const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Dust := preload("res://scripts/vehicles/vehicle_dust.gd")  # For its puffs.
const Sounds := preload("res://scripts/vehicles/logistics_sounds.gd")
const Pool := preload("res://scripts/combat_vfx_pool.gd")

const FAR := 110.0
const LOOKS := {
	Condition.Smoke.LIGHT: {"tint": Color(0.70, 0.71, 0.73, 0.55), "size": Vector2(0.45, 0.85), "rise": Vector2(0.7, 1.3)},
	Condition.Smoke.HEAVY: {"tint": Color(0.13, 0.125, 0.13, 0.95), "size": Vector2(0.8, 1.45), "rise": Vector2(1.1, 2.0)},
}
const STEAM := {"tint": Color(0.86, 0.88, 0.90, 0.42), "size": Vector2(0.32, 0.62), "rise": Vector2(0.55, 1.05)}
const PUFFS := 26
const SPARKS := 7
const SPARK := Color("FFB648")
const FUEL := Color("6B4A1E")

var level := Condition.Smoke.CLEAR
var steaming := false
var sparked := 0  # How many times it has thrown sparks. Tests read it.
var coughs := 0

var _smoke: CPUParticles3D
var _sparks: CPUParticles3D
var _voice: AudioStreamPlayer3D
var _next_spark := 0.6
var _next_drop := 0.0
var _seen := 0.0

static var _speck: BoxMesh


func smoking() -> bool:
	return level != Condition.Smoke.CLEAR


## Once a frame. Mending clears it in the same frame, puffs in the air included.
func follow(health: float, up: Vector3, delta: float) -> void:
	var now := Condition.smoke_of(health)
	var steam := Condition.steaming(health)
	if now != level or steam != steaming:
		level = now
		steaming = steam
		_show_level()
	if level == Condition.Smoke.CLEAR and not steaming:
		return
	_seen -= delta
	if _seen <= 0.0:
		_seen = 0.25
		var eye := get_viewport().get_camera_3d()
		_smoke.emitting = eye == null or eye.global_position.distance_squared_to(global_position) < FAR * FAR
	_smoke.gravity = up * 0.9
	_smoke.direction = global_basis.inverse() * up
	if level != Condition.Smoke.HEAVY:
		return
	_next_spark -= delta
	if _next_spark <= 0.0:
		_next_spark = 1.1 + 1.9 * absf(sin(sparked * 2.4 + 0.7))
		sparked += 1
		_sparks.gravity = up * -9.0
		if _smoke.emitting:
			_sparks.restart()


## Fuel runs out of a cracked tank, drop by drop, onto the road.
func leak(delta: float) -> void:
	_next_drop -= delta
	if _next_drop > 0.0 or not is_inside_tree():
		return
	_next_drop = 0.22
	var pool := Pool.of(self)
	if pool:
		pool.piece(Pool.Kind.DROP, global_position - global_basis.y.normalized() * 0.35, Vector3.ZERO, FUEL, 0.016, 0.6, 9.8, 0.4, 0.6)


## The engine missed a beat.
func cough() -> void:
	coughs += 1
	if WorldSfx.silent or not is_inside_tree():
		return
	if _voice == null:
		_voice = AudioStreamPlayer3D.new()
		_voice.bus = WorldSfx.effects_bus()
		_voice.stream = Sounds.cue("sputter")
		_voice.unit_size = 7.0
		_voice.max_distance = 60.0
		_voice.volume_db = -4.0
		add_child(_voice)
	_voice.pitch_scale = 0.94 + 0.12 * absf(sin(coughs * 1.9))
	_voice.play()


func _show_level() -> void:
	if level == Condition.Smoke.CLEAR and not steaming:
		if _smoke:
			_smoke.emitting = false
			_smoke.visible = false
		if _sparks:
			_sparks.emitting = false
			_sparks.visible = false
		return
	if _smoke == null:
		_build()
	var look: Dictionary = STEAM if steaming and level == Condition.Smoke.CLEAR else LOOKS[level]
	_smoke.color = look["tint"]
	_smoke.scale_amount_min = look["size"].x
	_smoke.scale_amount_max = look["size"].y
	_smoke.initial_velocity_min = look["rise"].x
	_smoke.initial_velocity_max = look["rise"].y
	_seen = 0.0
	# Puffs from before it was mended must not come back.
	if not _smoke.visible:
		_smoke.restart()
	_smoke.visible = true
	_smoke.emitting = true
	_sparks.visible = level == Condition.Smoke.HEAVY
	_smoke.emitting = true


func _build() -> void:
	if Dust._puff == null:
		Dust._make_meshes()
	_smoke = CPUParticles3D.new()
	_smoke.mesh = Dust._puff
	_smoke.amount = PUFFS
	_smoke.lifetime = 1.7
	_smoke.spread = 16.0
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 0.16
	_smoke.damping_min = 0.2
	_smoke.damping_max = 0.5
	var swell := Curve.new()
	swell.max_value = 2.0
	swell.add_point(Vector2(0.0, 0.35))
	swell.add_point(Vector2(0.4, 1.0))
	swell.add_point(Vector2(1.0, 1.8))
	_smoke.scale_amount_curve = swell
	var thin := Gradient.new()
	thin.set_color(0, Color(1, 1, 1, 0.0))
	thin.set_color(1, Color(1, 1, 1, 0.0))
	thin.add_point(0.12, Color(1, 1, 1, 0.55))
	thin.add_point(0.5, Color(1, 1, 1, 0.3))
	_smoke.color_ramp = thin
	if _speck == null:
		_speck = BoxMesh.new()
		_speck.size = Vector3(0.022, 0.022, 0.05)
		var hot := StandardMaterial3D.new()
		hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		# Just over white, so a spark glows without a flash.
		hot.albedo_color = WorldGrade.hot(SPARK, 1.2)
		_speck.material = hot
	_sparks = CPUParticles3D.new()
	_sparks.mesh = _speck
	_sparks.amount = SPARKS
	_sparks.lifetime = 0.45
	_sparks.one_shot = true
	_sparks.explosiveness = 0.9
	_sparks.direction = Vector3.UP
	_sparks.spread = 62.0
	_sparks.initial_velocity_min = 1.4
	_sparks.initial_velocity_max = 3.2
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	_sparks.scale_amount_curve = shrink
	for made: CPUParticles3D in [_smoke, _sparks]:
		made.emitting = false
		made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(made)
