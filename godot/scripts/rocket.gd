extends Node3D

# Visible RPG rocket. Flies with a smoke trail, then a bright blast.

const SPEED := 16.0
const HIT_RADIUS := 0.85
const TRAIL_GAP := 0.32
const ARM_DISTANCE := 4.0
const GROUND_CLEARANCE := 0.45
const BLAST_RADIUS := 15.0

var shooter: Node
var damage := 6.0
var splash := 4.6
var max_range := 90.0
var _dir := Vector3.FORWARD
var _traveled := 0.0
var _alive := true
var _trail_wait := 0.0
var _visual: Node3D
var _mesh: MeshInstance3D
var _tip: MeshInstance3D
var _flame: MeshInstance3D
var _exhaust: MeshInstance3D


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


func _build() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	_mesh = MeshInstance3D.new()
	var body := CylinderMesh.new()
	body.top_radius = 0.28
	body.bottom_radius = 0.32
	body.height = 1.85
	_mesh.mesh = body
	_mesh.material_override = Boot.unshaded(Color("FFF4D6"))
	_visual.add_child(_mesh)
	var band := MeshInstance3D.new()
	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = 0.33
	band_mesh.bottom_radius = 0.33
	band_mesh.height = 0.22
	band.mesh = band_mesh
	band.material_override = Boot.unshaded(Color("F56B1A"))
	band.position = Vector3(0.0, 0.42, 0.0)
	_visual.add_child(band)
	_tip = MeshInstance3D.new()
	var nose := CylinderMesh.new()
	nose.top_radius = 0.02
	nose.bottom_radius = 0.30
	nose.height = 0.72
	_tip.mesh = nose
	_tip.material_override = Boot.unshaded(Color("F56B1A"))
	_tip.position = Vector3(0.0, 1.26, 0.0)
	_visual.add_child(_tip)
	for i in 4:
		var fin := MeshInstance3D.new()
		var plate := BoxMesh.new()
		# Wide across the body so the fins read as a cross from behind.
		plate.size = Vector3(0.16, 0.72, 1.15)
		fin.mesh = plate
		fin.material_override = Boot.unshaded(Color("E23B12"))
		var ang := float(i) * TAU * 0.25
		fin.position = Vector3(cos(ang) * 0.62, -0.58, sin(ang) * 0.62)
		fin.rotation = Vector3(0.0, -ang, 0.0)
		_visual.add_child(fin)
	_flame = MeshInstance3D.new()
	var glow := SphereMesh.new()
	glow.radius = 0.34
	glow.height = 0.68
	_flame.mesh = glow
	_flame.material_override = Boot.unshaded(Color("FFF4D6"))
	_flame.position = Vector3(0.0, -1.08, 0.0)
	_visual.add_child(_flame)
	_exhaust = MeshInstance3D.new()
	var plume := CylinderMesh.new()
	plume.top_radius = 0.16
	plume.bottom_radius = 0.38
	plume.height = 2.4
	_exhaust.mesh = plume
	_exhaust.material_override = Boot.unshaded(Color("F7B317"))
	_exhaust.position = Vector3(0.0, -2.35, 0.0)
	_visual.add_child(_exhaust)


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
	# Nose stays along the flight direction. From behind, the fins and tail flame carry the shape.
	var cam := get_viewport().get_camera_3d()
	var dist := 8.0
	if cam:
		dist = cam.global_position.distance_to(global_position)
	var draw_scale := clampf(1.05 + dist * 0.018, 1.15, 2.3)
	_visual.global_transform = Transform3D(global_transform.basis.scaled(Vector3.ONE * draw_scale), global_position)


func _physics_process(delta: float) -> void:
	if not _alive:
		return
	var step := SPEED * delta
	var next := global_position + _dir * step
	_traveled += step
	_trail_wait -= step
	if _trail_wait <= 0.0 and _traveled > 8.0:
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
	if _flame:
		var pulse := 0.9 + 0.2 * sin(Time.get_ticks_msec() * 0.04)
		_flame.scale = Vector3.ONE * pulse


func _hits_ground(at: Vector3) -> bool:
	# Only the planet sphere. A level shot stays above the surface and flies to max range.
	return at.length() <= Boot.PLANET_RADIUS + GROUND_CLEARANCE


func _wall_ahead(next: Vector3) -> Dictionary:
	if not is_instance_valid(shooter) or shooter.practice_range:
		return {}
	var query := PhysicsRayQueryParameters3D.create(global_position, next, 1)
	query.exclude = [shooter.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query)


func _drop_trail() -> void:
	var host := get_parent()
	if host == null:
		return
	var puff := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.16
	ball.height = 0.32
	puff.mesh = ball
	var smoke := Color("5C463C") if int(_traveled * 2.0) % 2 == 0 else Color("8A6A58")
	puff.material_override = Boot.unshaded(smoke)
	host.add_child(puff)
	puff.global_position = global_position - _dir * 1.35
	var tween := puff.create_tween()
	tween.tween_property(puff, "scale", Vector3(1.45, 1.45, 1.45), 0.45)
	tween.tween_callback(puff.queue_free)


func _hits_target(at: Vector3) -> bool:
	if not is_instance_valid(shooter):
		return false
	for node in shooter.combat_targets():
		if not is_instance_valid(node) or (not shooter.practice_range and node.get("dead")):
			continue
		var aim: Vector3 = shooter.combat_target_center(node)
		if aim.distance_to(at) <= HIT_RADIUS:
			return true
	return false


func _explode() -> void:
	_alive = false
	_burst()
	if shooter and shooter.has_method("rocket_exploded"):
		shooter.rocket_exploded(global_position, damage, splash)
	queue_free()


func _burst() -> void:
	var host := get_parent()
	if host == null:
		return
	if is_instance_valid(shooter) and shooter.match_hit.is_valid():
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
