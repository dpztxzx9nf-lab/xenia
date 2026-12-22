extends Node3D

# Visible RPG rocket. Flies with a smoke trail, then a bright blast.

const SPEED := 16.0
const HIT_RADIUS := 0.85
const TRAIL_GAP := 0.32
const ARM_DISTANCE := 4.0
const GROUND_CLEARANCE := 0.45
const BLAST_RADIUS := 15.0

var shooter: Node
var witness: Node
var damage := 6.0
var splash := 4.6
var max_range := 90.0
var _dir := Vector3.FORWARD
var _traveled := 0.0
var _alive := true
var _trail_wait := 0.0
var _visual: Node3D
var _flames: Array[ShaderMaterial] = []


func launch(from: Vector3, dir: Vector3, owner_player: Node, rocket_damage: float, rocket_splash: float, rocket_range: float) -> void:
	_dir = dir.normalized()
	# Start ahead of the muzzle so the rocket leaves the launcher instead of sitting in the shoulder.
	global_position = from + _dir * 1.15
	shooter = owner_player
	damage = rocket_damage
	splash = rocket_splash
	max_range = rocket_range
	_build()
	_face()


# Another player's rocket: it flies and bursts the same, but the damage is settled in their game.
func launch_remote(from: Vector3, dir: Vector3, watching: Node) -> void:
	witness = watching
	var gun: Dictionary = Weapons.spec("rpg")
	launch(from, dir, null, 0.0, float(gun["splash"]), float(gun["range"]))


func _build() -> void:
	# The same rocket that sits in the launcher, with its motor burning behind it.
	_visual = Node3D.new()
	add_child(_visual)
	var body := MeshInstance3D.new()
	body.mesh = load("res://mockup_assets/weapons/rpg_round.res")
	body.material_override = preload("res://scripts/rifle_mockup.gd").material_for("rpg")
	# The mesh lies along X, ahead of the launcher's origin. Turn it to Y and centre it.
	body.transform = Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(-0.346, -0.097, 0.0))
	_visual.add_child(body)
	for i in 3:
		var fire := MeshInstance3D.new()
		var sheet := QuadMesh.new()
		sheet.size = Vector2.ONE
		fire.mesh = sheet
		fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fire.extra_cull_margin = 0.5
		var burning := ShaderMaterial.new()
		burning.shader = preload("res://shaders/muzzle_flash.gdshader")
		burning.set_shader_parameter("facing", i == 2)
		fire.material_override = burning
		if i == 2:
			fire.position = Vector3(0.0, -0.20, 0.0)
			fire.scale = Vector3.ONE * 0.34
		else:
			fire.transform = Transform3D(Basis(Vector3.UP, PI * 0.5 * i) * Basis(Vector3.BACK, -PI * 0.5) * Basis.from_scale(Vector3(0.95, 0.20, 1.0)), Vector3(0.0, -0.64, 0.0))
		_visual.add_child(fire)
		_flames.append(burning)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.62, 0.30)
	glow.light_energy = 1.4
	glow.omni_range = 5.0
	glow.position = Vector3(0.0, -0.35, 0.0)
	_visual.add_child(glow)


func _face() -> void:
	var up := _dir
	var side := up.cross(Vector3.UP)
	if side.length() < 0.001:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var other := side.cross(up).normalized()
	global_transform.basis = Basis(side, up, other)
	_aim_visual()


func _aim_visual() -> void:
	if _visual == null:
		return
	# Grow it a little with distance, so it can still be followed downrange.
	var cam := get_viewport().get_camera_3d()
	var dist := 8.0
	if cam:
		dist = cam.global_position.distance_to(global_position)
	var draw_scale := clampf(0.80 + dist * 0.05, 0.85, 4.0)
	_visual.global_transform = Transform3D(global_transform.basis.scaled(Vector3.ONE * draw_scale), global_position)


func _physics_process(delta: float) -> void:
	if not _alive:
		return
	var step := SPEED * delta
	var next := global_position + _dir * step
	_traveled += step
	_trail_wait -= step
	if _trail_wait <= 0.0 and _traveled > 2.0:
		_drop_trail()
		_trail_wait = TRAIL_GAP
	var wall := _wall_ahead(next)
	if not wall.is_empty():
		global_position = wall["position"] - _dir * 0.2
		_explode()
		return
	var armed := _traveled >= ARM_DISTANCE
	if armed and (_hits_target(next) or _hits_ground(next) or _traveled >= max_range):
		global_position = next
		_explode()
		return
	if _traveled >= max_range:
		global_position = next
		_explode()
		return
	global_position = next
	_face()
	for burning in _flames:
		burning.set_shader_parameter("seed", randf() * 10.0)


func _hits_ground(at: Vector3) -> bool:
	# Only the planet sphere. A level shot stays above the surface and flies to max range.
	return at.length() <= Boot.PLANET_RADIUS + GROUND_CLEARANCE


# The player in this game whose targets the rocket meets: its shooter, or the one watching it.
func _local_player() -> Node:
	if is_instance_valid(shooter):
		return shooter
	return witness if is_instance_valid(witness) else null


func _wall_ahead(next: Vector3) -> Dictionary:
	var local := _local_player()
	if local == null or local.practice_range:
		return {}
	var query := PhysicsRayQueryParameters3D.create(global_position, next, 1)
	query.exclude = [local.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


func _drop_trail() -> void:
	var host := get_parent()
	if host == null:
		return
	var puff := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2.ONE * 0.36
	puff.mesh = sheet
	var smoke := StandardMaterial3D.new()
	smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke.billboard_keep_scale = true
	smoke.albedo_texture = _smoke_texture()
	smoke.albedo_color = Color(0.66, 0.65, 0.63, 0.5)
	puff.material_override = smoke
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(puff)
	puff.global_position = global_position - _dir * 0.7 + Vector3(randf_range(-0.04, 0.04), randf_range(-0.04, 0.04), randf_range(-0.04, 0.04))
	var tween := puff.create_tween()
	tween.tween_property(puff, "scale", Vector3.ONE * 3.2, 0.9)
	tween.parallel().tween_property(smoke, "albedo_color:a", 0.0, 0.9)
	tween.tween_callback(puff.queue_free)


func _hits_target(at: Vector3) -> bool:
	var local := _local_player()
	if local == null:
		return false
	for node in local.combat_targets():
		if not is_instance_valid(node) or (not local.practice_range and node.get("dead")):
			continue
		var aim: Vector3 = local.combat_target_center(node)
		if aim.distance_to(at) <= HIT_RADIUS:
			return true
	return false


func _explode() -> void:
	_alive = false
	_burst()
	if is_instance_valid(shooter) and shooter.has_method("rocket_exploded"):
		shooter.rocket_exploded(global_position, damage, splash)
	else:
		_remote_boom()
	queue_free()


# Someone else's blast is heard from where it went off.
func _remote_boom() -> void:
	var local := _local_player()
	if local == null or get_parent() == null:
		return
	var boom := AudioStreamPlayer3D.new()
	boom.stream = local._audio.blast_clip()
	boom.unit_size = 14.0
	boom.max_distance = 220.0
	boom.attenuation_filter_cutoff_hz = 4200.0
	boom.bus = "Effects"
	get_parent().add_child(boom)
	boom.global_position = global_position
	boom.finished.connect(boom.queue_free)
	boom.play()


func _burst() -> void:
	var host := get_parent()
	if host == null:
		return
	var local := _local_player()
	if local and local.match_hit.is_valid():
		# The open-world fireball is larger than the whole depot.
		preload("res://scripts/combat_fx.gd").explosion(host, global_position, splash * 1.3)
		return
	var up := Boot.surface_up(global_position)
	var height := global_position.length() - Boot.PLANET_RADIUS
	# Keep the fireball above the ground. A center near the surface buries most of the sphere.
	var lift := maxf(1.2, 8.5 - height)
	var center := global_position + up * lift
	_blast_ball(host, center, 11.0, Color("E23B12"), 1.25, 0.7)
	# Inner fire sits on the camera side so the outer shell does not hide it.
	var toward_cam := -_dir
	_blast_ball(host, center + toward_cam * 7.2, 6.4, Color("F7B317"), 1.2, 0.58)
	_blast_ball(host, center + toward_cam * 9.0, 3.2, Color("FFF4D6"), 1.1, 0.4)
	for i in 8:
		_blast_smoke(host, center, i)
	for i in 10:
		_blast_chunk(host, center, i)


func _blast_ball(host: Node, center: Vector3, radius: float, color: Color, grow: float, seconds: float) -> void:
	var flash := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = radius * 2.0
	flash.mesh = ball
	flash.material_override = Boot.unshaded(color)
	host.add_child(flash)
	flash.global_position = center
	var tween := flash.create_tween()
	flash.scale = Vector3.ONE * 0.35
	tween.tween_property(flash, "scale", Vector3(grow, grow, grow), 0.14)
	tween.tween_interval(0.28)
	tween.tween_property(flash, "scale", Vector3(0.15, 0.15, 0.15), seconds)
	tween.tween_callback(flash.queue_free)


func _blast_smoke(host: Node, center: Vector3, index: int) -> void:
	var puff := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.6
	ball.height = 3.2
	puff.mesh = ball
	puff.material_override = Boot.unshaded(Color("4A342C") if index % 2 == 0 else Color("6E5144"))
	host.add_child(puff)
	var up := Boot.surface_up(center)
	var side := up.cross(_dir)
	if side.length() < 0.001:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var fwd := side.cross(up).normalized()
	var yaw := float(index) * TAU / 8.0 + 0.3
	var outward := (side * cos(yaw) + fwd * sin(yaw) + up * 0.25).normalized()
	puff.global_position = center + outward * 6.5
	var tween := puff.create_tween()
	tween.tween_property(puff, "global_position", center + outward * 13.0 + up * 2.2, 0.6)
	tween.parallel().tween_property(puff, "scale", Vector3(1.8, 1.8, 1.8), 0.55)
	tween.tween_callback(puff.queue_free)


func _blast_chunk(host: Node, center: Vector3, index: int) -> void:
	var chunk := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.7, 0.45, 1.1)
	chunk.mesh = box
	chunk.material_override = Boot.unshaded(Color("2E2420") if index % 2 == 0 else Color("E23B12"))
	host.add_child(chunk)
	var up := Boot.surface_up(center)
	var side := up.cross(_dir)
	if side.length() < 0.001:
		side = up.cross(Vector3.RIGHT)
	side = side.normalized()
	var fwd := side.cross(up).normalized()
	var yaw := float(index) * TAU / 10.0
	var lift := 0.35 + 0.25 * float(index % 3)
	var outward := (side * cos(yaw) + fwd * sin(yaw) + up * lift).normalized()
	chunk.global_position = center + outward * 1.6
	var tween := chunk.create_tween()
	tween.tween_property(chunk, "global_position", center + outward * 11.0, 0.48)
	tween.parallel().tween_property(chunk, "scale", Vector3(0.35, 0.35, 0.35), 0.48)
	tween.tween_callback(chunk.queue_free)


static var _smoke: GradientTexture2D


static func _smoke_texture() -> GradientTexture2D:
	if _smoke == null:
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
		fade.colors = PackedColorArray([Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0.0)])
		_smoke = GradientTexture2D.new()
		_smoke.gradient = fade
		_smoke.width = 64
		_smoke.height = 64
		_smoke.fill = GradientTexture2D.FILL_RADIAL
		_smoke.fill_from = Vector2(0.5, 0.5)
		_smoke.fill_to = Vector2(1.0, 0.5)
	return _smoke
