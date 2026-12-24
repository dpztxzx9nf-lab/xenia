extends RefCounted

## Short-lived combat effects shared by zombies, barrels and rockets.

static var _spark_mesh: BoxMesh

const BLOOD := Color("86121A")


static func blood(host: Node, at: Vector3, away: Vector3, amount: int, speed: float = 2.6) -> void:
	_spray(host, at, away, amount, speed, BLOOD, 0.021, 0.6)


## A flat stain that spreads under a body, then fades with it.
static func stain(host: Node, at: Vector3, width: float, seconds: float) -> void:
	var up := Boot.surface_up(at)
	for i in 4:
		var pool := MeshInstance3D.new()
		var shape := CylinderMesh.new()
		var size := width * randf_range(0.3, 0.6) if i > 0 else width
		shape.top_radius = size
		shape.bottom_radius = size
		shape.height = 0.004
		shape.radial_segments = 14
		shape.rings = 1
		pool.mesh = shape
		pool.material_override = Boot.matte(BLOOD.darkened(0.3))
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(pool)
		var side := up.cross(Vector3.FORWARD).normalized().rotated(up, randf() * TAU)
		pool.global_position = at + up * (0.012 + 0.003 * i) + side * (width * 0.9 if i > 0 else 0.0)
		pool.scale = Vector3(0.05, 1.0, 0.05)
		var spread := pool.create_tween()
		spread.tween_property(pool, "scale", Vector3.ONE, 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		spread.tween_interval(maxf(0.0, seconds - 1.7))
		spread.tween_property(pool, "scale", Vector3(0.05, 1.0, 0.05), 0.8)
		spread.tween_callback(pool.queue_free)


static func impact(host: Node, at: Vector3, normal: Vector3) -> void:
	if bool(Settings.get_value("reduced_flashes")):
		_spray(host, at, normal, 4, 1.9, Color("B9AD9A"), 0.014, 0.24)
		return
	if _spark_mesh == null:
		_spark_mesh = BoxMesh.new()
		_spark_mesh.size = Vector3(0.012, 0.085, 0.012)
		var metal := StandardMaterial3D.new()
		metal.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		metal.albedo_color = Color("FFCE74")
		_spark_mesh.material = metal
	_spray(host, at + normal * 0.02, normal, 6, 4.8, Color.WHITE, 0.0, 0.14, _spark_mesh)


## A bullet caught by a vest or a heavy coat: a tuft of torn cloth and a little dust.
static func armor_puff(host: Node, at: Vector3, away: Vector3, cloth: Color) -> void:
	_spray(host, at, away, 7, 2.4, cloth.lightened(0.12), 0.012, 0.4)
	_spray(host, at, away, 6, 1.3, Color("8E8574"), 0.017, 0.3)


## A bullet that glances off a helmet.
static func armor_spark(host: Node, at: Vector3, away: Vector3) -> void:
	impact(host, at, away.normalized())
	_spray(host, at, away, 4, 2.6, Color("2B2D30"), 0.009, 0.4)


const DUST := Color("B7A27C")
static var _dust_mesh: SphereMesh
static var _ring_mesh: TorusMesh


## A low puff of dirt from a heavy foot or a falling body.
static func dust(host: Node, at: Vector3, size: float) -> void:
	_kick_up(host, at, 5 + int(size * 6.0), 0.9 + size * 1.6, size)


## Dirt thrown out in a ring where two fists hit the ground.
static func slam(host: Node, at: Vector3, radius: float) -> void:
	if host == null:
		return
	_kick_up(host, at, 22, radius * 1.5, 1.25)
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.90
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 32
		_ring_mesh.ring_segments = 6
	var ring := MeshInstance3D.new()
	ring.mesh = _ring_mesh
	ring.material_override = Boot.matte(DUST)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(ring)
	var up := Boot.surface_up(at)
	ring.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * 0.3), at)
	var grow := ring.create_tween()
	grow.tween_property(ring, "scale", Vector3(radius, 0.5, radius), 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	grow.tween_property(ring, "scale", Vector3(radius * 1.06, 0.01, radius * 1.06), 0.14)
	grow.tween_callback(ring.queue_free)


static func _kick_up(host: Node, at: Vector3, amount: int, speed: float, size: float) -> void:
	if host == null:
		return
	if _dust_mesh == null:
		_dust_mesh = SphereMesh.new()
		_dust_mesh.radius = 0.055
		_dust_mesh.height = 0.11
		_dust_mesh.radial_segments = 8
		_dust_mesh.rings = 4
		_dust_mesh.material = Boot.matte(DUST)
	var up := Boot.surface_up(at)
	var puff := CPUParticles3D.new()
	puff.mesh = _dust_mesh
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	puff.emitting = false
	puff.one_shot = true
	puff.explosiveness = 1.0
	puff.amount = amount
	puff.lifetime = 0.55
	puff.direction = up
	puff.spread = 82.0
	puff.initial_velocity_min = speed * 0.4
	puff.initial_velocity_max = speed
	puff.scale_amount_min = 0.5 * size
	puff.scale_amount_max = 1.4 * size
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	puff.scale_amount_curve = shrink
	puff.gravity = up * -3.2
	host.add_child(puff)
	puff.global_position = at + up * 0.05
	puff.emitting = true
	puff.finished.connect(puff.queue_free)


static func explosion(host: Node, at: Vector3, radius: float) -> void:
	var up := Boot.surface_up(at)
	var center := at + up * 0.6
	if not Settings.get_value("reduced_flashes"):
		_ball(host, center, radius * 0.30, Color("FFF0CC"), 0.12)
	# Many small bursts of fire read as one rolling fireball.
	for i in 22:
		var side := Vector3(randf_range(-1, 1), randf_range(-0.35, 1.1), randf_range(-1, 1)).normalized()
		var out := randf_range(0.05, 0.34) * radius
		var hot: Color = [Color("FFD267"), Color("FF9A2B"), Color("EE6A1C"), Color("B23A14")][mini(3, int(out / radius * 11.0))]
		_ball(host, center + side * out, radius * randf_range(0.09, 0.17), hot, randf_range(0.22, 0.5))
	_spray(host, center, up, 30, radius * 2.0, Color("2C2623"), 0.07, 1.1)
	_spray(host, center, up, 24, radius * 2.6, Color("FFB347"), 0.03, 0.7)
	for i in 14:
		var side := Vector3.RIGHT.rotated(up, TAU * float(i) / 14.0 + randf() * 0.4)
		_smoke(host, center + side * radius * randf_range(0.05, 0.26), side * radius * 0.2 + up * randf_range(0.9, 3.0), radius * randf_range(0.09, 0.17))
	if not Settings.get_value("reduced_flashes"):
		var glow := OmniLight3D.new()
		glow.light_color = Color("FFB055")
		glow.light_energy = 5.0
		glow.omni_range = radius * 2.4
		host.add_child(glow)
		glow.global_position = center + up
		var fade := glow.create_tween()
		fade.tween_property(glow, "light_energy", 0.0, 0.35)
		fade.tween_callback(glow.queue_free)


static func _spray(host: Node, at: Vector3, away: Vector3, amount: int, speed: float, color: Color, size: float, life: float, spark: Mesh = null) -> void:
	if host == null or amount <= 0:
		return
	var puff := CPUParticles3D.new()
	if spark:
		puff.mesh = spark
		puff.particle_flag_align_y = true
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		var bit := SphereMesh.new()
		bit.radius = size
		bit.height = size * 2.0
		bit.radial_segments = 8
		bit.rings = 4
		bit.material = Boot.matte(color)
		puff.mesh = bit
	puff.emitting = false
	puff.one_shot = true
	puff.explosiveness = 1.0
	puff.amount = amount
	puff.lifetime = life
	puff.direction = away.normalized() if away.length() > 0.01 else Vector3.UP
	puff.spread = 38.0
	puff.initial_velocity_min = speed * 0.4
	puff.initial_velocity_max = speed
	puff.scale_amount_min = 0.5
	puff.scale_amount_max = 1.5
	puff.gravity = -Boot.surface_up(at) * 9.8
	host.add_child(puff)
	puff.global_position = at
	puff.emitting = true
	puff.finished.connect(puff.queue_free)


static func _ball(host: Node, at: Vector3, radius: float, color: Color, seconds: float) -> void:
	var ball := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	ball.mesh = shape
	ball.material_override = Boot.unshaded(color)
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(ball)
	ball.global_position = at
	ball.scale = Vector3.ONE * 0.3
	var grow := ball.create_tween()
	grow.tween_property(ball, "scale", Vector3.ONE, seconds * 0.35).set_ease(Tween.EASE_OUT)
	grow.tween_property(ball, "scale", Vector3.ONE * 0.05, seconds * 0.65)
	grow.tween_callback(ball.queue_free)


static func _smoke(host: Node, at: Vector3, drift: Vector3, radius: float) -> void:
	var puff := MeshInstance3D.new()
	var shape := SphereMesh.new()
	shape.radius = radius
	shape.height = radius * 2.0
	shape.radial_segments = 12
	shape.rings = 6
	puff.mesh = shape
	var ink := Boot.matte(Color("3B332F"))
	ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ink.albedo_color.a = 0.8
	puff.material_override = ink
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(puff)
	puff.global_position = at
	puff.scale = Vector3.ONE * 0.4
	var rise := puff.create_tween().set_parallel()
	rise.tween_property(puff, "global_position", at + drift, 1.1).set_ease(Tween.EASE_OUT)
	rise.tween_property(puff, "scale", Vector3.ONE * 1.5, 1.1)
	rise.tween_property(ink, "albedo_color:a", 0.0, 1.1)
	rise.chain().tween_callback(puff.queue_free)
