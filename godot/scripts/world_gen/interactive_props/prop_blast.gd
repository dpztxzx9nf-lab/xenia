extends Node3D
## The fireball of a fuel barrel. A few are made with the world and used again; smoke and
## embers come out of the game's shared effect pool. So a blast adds no nodes.

const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Kind := Pool.Kind
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const SECONDS := 0.62

var busy := false
var light: OmniLight3D

var _balls: Array[MeshInstance3D] = []
var _coats: Array[StandardMaterial3D] = []
var _run: Tween


func _init() -> void:
	# The fire, its hot heart, and the ring of air pushed out along the ground.
	for tint: Color in [Color("FF7A1E"), Color("FFE9A8"), Color("FFC46B")]:
		var coat := StandardMaterial3D.new()
		coat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		coat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		coat.albedo_color = tint
		var ball := MeshInstance3D.new()
		if _balls.size() < 2:
			var round_one := SphereMesh.new()
			round_one.radial_segments = 24
			round_one.rings = 12
			round_one.radius = 1.0
			round_one.height = 2.0
			ball.mesh = round_one
		else:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.93
			ring.outer_radius = 1.0
			ring.rings = 36
			ring.ring_segments = 6
			ball.mesh = ring
		ball.material_override = coat
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.visible = false
		add_child(ball)
		_balls.append(ball)
		_coats.append(coat)
	light = OmniLight3D.new()
	light.light_color = Color("FFA448")
	light.omni_range = 15.0
	light.visible = false
	add_child(light)


## Set it off at a global spot. `radius` is how far the blast hurts.
func fire(at: Vector3, radius: float) -> void:
	busy = true
	global_position = at
	if _run:
		_run.kill()
	var quiet := HUD_PREFS.reduced_flashes()
	var sizes: Array[float] = [radius * 0.36, radius * 0.24, radius * 0.95]
	_run = create_tween().set_parallel()
	for i in 3:
		var ball := _balls[i]
		ball.visible = i != 1 or not quiet
		ball.position = Vector3.DOWN * 0.35 if i == 2 else Vector3.UP * 0.15 * i
		ball.scale = Vector3.ONE * sizes[i] * 0.25
		_coats[i].albedo_color.a = 0.96 if i < 2 else 0.6
		_run.tween_property(ball, "scale", Vector3(sizes[i], sizes[i] * (0.35 if i == 2 else 1.0), sizes[i]), SECONDS * (0.4 if i < 2 else 0.7)).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
		_run.tween_property(_coats[i], "albedo_color:a", 0.0, SECONDS * [0.62, 0.34, 0.5][i]).set_delay(SECONDS * [0.3, 0.1, 0.16][i])
	light.visible = not quiet
	if not quiet:
		light.position = Vector3.UP * 0.9
		light.light_energy = 7.0
		_run.tween_property(light, "light_energy", 0.0, SECONDS * 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_run.chain().tween_callback(_rest)
	_throw(at, radius, quiet)


func _rest() -> void:
	busy = false
	light.visible = false
	for ball in _balls:
		ball.visible = false


func _throw(at: Vector3, radius: float, quiet: bool) -> void:
	var pool := Pool.of(get_parent())
	if pool == null:
		return
	if not quiet:
		pool.piece(Kind.STAR, at, Vector3.ZERO, Color("FFF3CF"), radius * 0.34, 0.12, 0.0, 1.0)
	# Rolling fire, then smoke that climbs out of it.
	for i in 16:
		var out := _out(0.55)
		pool.piece(Kind.PUFF, at + out * radius * 0.1, out * randf_range(3.5, 8.5), [Color("FFC23D"), Color("FF8A22"), Color("E2501A")][i % 3], randf_range(0.34, 0.66), randf_range(0.3, 0.55), -1.5, 4.5)
	for i in 14:
		var out := _out(1.1)
		pool.piece(Kind.PUFF, at + out * radius * 0.16, out * randf_range(1.6, 3.6), [Color("3A3230"), Color("57493F"), Color("2A2524")][i % 3], randf_range(0.4, 0.8), randf_range(0.85, 1.5), -2.4, 2.4)
	for i in 26:
		pool.piece(Kind.SPARK, at, _out(0.8) * randf_range(6.0, 17.0), Color("FFB347") if i % 3 else Color("FFE9A0"), 0.026, randf_range(0.4, 0.95), 9.0, 1.1, 1.5)
	for i in 14:
		pool.piece(Kind.CHIP, at, _out(0.9) * randf_range(5.0, 12.0), Color("8E1712") if i % 2 else Color("2C2623"), randf_range(0.04, 0.09), randf_range(0.7, 1.15), 11.0, 0.6, 1.6)


static func _out(up: float) -> Vector3:
	return (Vector3(randfn(0.0, 1.0), absf(randfn(0.0, 1.0)) * up + 0.1, randfn(0.0, 1.0))).normalized()
