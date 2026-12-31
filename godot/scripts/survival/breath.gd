extends CPUParticles3D
## The breath of somebody standing in cold air: a small cloud every few seconds, more often when they
## run. The player has one, in front of their own eyes in first person, and so has everybody else
## online. How cold it is each game knows for itself, so nothing is sent.

const SHOWS_UNDER := 5.0
const RESTS := 3.1
const RUNS := 1.25
const SEEN := 28.0
const LOOK_EVERY := 1.5

var _who: Node3D
var _zone: Node3D
var _wait := randf() * RESTS
var _look := 0.0
var _cold := 0.0
var _was := Vector3.ZERO
var _pace := 0.0

static var _paint: StandardMaterial3D


func setup(who: Node3D, zone: Node3D) -> void:
	_who = who
	_zone = zone
	name = "Breath"
	top_level = true
	emitting = false
	one_shot = true
	amount = 7
	lifetime = 1.25
	explosiveness = 0.72
	local_coords = false
	emission_shape = EMISSION_SHAPE_SPHERE
	emission_sphere_radius = 0.02
	direction = Vector3.FORWARD
	spread = 13.0
	gravity = Vector3(0, 0.16, 0)
	initial_velocity_min = 0.25
	initial_velocity_max = 0.55
	damping_min = 0.4
	damping_max = 0.7
	scale_amount_min = 0.7
	scale_amount_max = 1.2
	var grows := Curve.new()
	grows.add_point(Vector2(0.0, 0.25))
	grows.add_point(Vector2(1.0, 1.0))
	scale_amount_curve = grows
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	color_ramp = fade
	var puff := QuadMesh.new()
	puff.size = Vector2.ONE * 0.26
	puff.material = paint()
	mesh = puff
	cast_shadow = SHADOW_CASTING_SETTING_OFF


static func paint() -> StandardMaterial3D:
	if _paint == null:
		var soft := GradientTexture2D.new()
		soft.gradient = Gradient.new()
		soft.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		soft.gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(0.5, 0.5)
		soft.fill_to = Vector2(1.0, 0.5)
		soft.width = 32
		soft.height = 32
		_paint = StandardMaterial3D.new()
		_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_paint.vertex_color_use_as_albedo = true
		_paint.albedo_texture = soft
	return _paint


static func clear() -> void:
	_paint = null


func _process(delta: float) -> void:
	if not is_instance_valid(_who) or not is_instance_valid(_zone) or not _who.is_inside_tree():
		return
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY
		_cold = _how_cold()
	if _cold <= 0.0 or not _who.is_visible_in_tree():
		return
	var here := _who.global_position
	if delta > 0.0:
		_pace = lerpf(_pace, minf(here.distance_to(_was) / delta, 12.0), 1.0 - exp(-3.0 * delta))
	_was = here
	_wait -= delta
	if _wait > 0.0:
		return
	var eyes := get_viewport().get_camera_3d()
	# Not visibility_range_end: particles that keep to the world count as lying in the middle of the planet.
	if eyes == null or eyes.global_position.distance_to(here) > SEEN:
		_wait = LOOK_EVERY
		return
	_wait = lerpf(RESTS, RUNS, clampf(_pace / 6.0, 0.0, 1.0)) * randf_range(0.85, 1.15)
	_exhale()


func _how_cold() -> float:
	var spot := _zone.to_local(_who.global_position)
	if _zone.is_underground(spot):
		return 0.0
	var kit: Variant = _who.get("survival")
	if is_instance_valid(kit) and not is_nan(kit._around.room):
		return 0.0
	return clampf((SHOWS_UNDER - Climate.temperature(spot.x, spot.z)) / 12.0, 0.0, 1.0)


func _exhale() -> void:
	var rig: Variant = _who.get("camera_rig")
	var eye: Camera3D = rig.camera if rig is Node and rig.in_eye_view() else null
	if eye:
		if rig.has_method("is_first_person_sight_active") and rig.is_first_person_sight_active():
			return  # Not in front of the sights.
		global_transform = Transform3D(eye.global_basis.orthonormalized(), eye.global_position + eye.global_basis * Vector3(0.0, -0.17, -0.42))
	else:
		var body: Variant = _who.get("humanoid")
		var way := -_who.global_basis.z
		if body is Node3D and is_instance_valid(body):
			way = -(body as Node3D).global_basis.z
		var mouth: Vector3 = body.head_position() if body is Node3D and body.has_method("head_position") else _who.global_position + Vector3.UP * 1.56
		global_transform = Transform3D(Basis.looking_at(way.normalized() if way.length() > 0.1 else Vector3.FORWARD, Vector3.UP), mouth + way * 0.13 - Vector3.UP * 0.07)
	modulate_alpha(lerpf(0.35, 1.0, _cold) * (0.55 if eye else 1.0))
	restart()


func modulate_alpha(share: float) -> void:
	# It gives no light of its own: grey by night.
	var lit := lerpf(1.0, 0.72, float(WorldAtmosphere.light_trigger_at(_zone.atmosphere.time_of_day)))
	color = Color(lit, lit, lit * 1.03, share)
