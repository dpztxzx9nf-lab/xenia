extends Node3D
## Stylized Pillars inventory effects. All distances and impulses are game units.

const TEAM_COLOR := Color("78E4F2")
const SMOKE_COLOR := Color(0.58, 0.66, 0.73, 0.30)
const SUPPORT_MASK := 1
const ARMOR_CAP := 45.0

var _smokes: Array[Dictionary] = []
var _motions: Dictionary = {}


func use_item(kind: String, actor: CharacterBody3D, aim: Vector3, actors: Array, centers: Array[Vector3]) -> bool:
	if not is_instance_valid(actor) or not is_inside_tree():
		return false
	var id := actor.get_instance_id()
	if _motions.has(id):
		# Allow gliding out of the descending part of a launch or grapple.
		if kind.to_lower() not in ["glider", "glide"] or actor.velocity.y > 0.1 or actor.is_on_floor():
			return false
		cancel_traversal(actor)
		actor.velocity.y = -0.05
	var at := actor.global_position
	match kind.to_lower().replace("-", "_").replace(" ", "_"):
		"medkit", "med_kit", "med":
			var hp: Variant = actor.get("health")
			var limit: Variant = actor.get("max_health")
			if hp == null or limit == null or float(hp) <= 0.0 or float(hp) >= float(limit):
				return false
			actor.set("health", minf(float(limit), float(hp) + 40.0))
			_pulse(at + Vector3.UP * 0.1, 1.05, Color("79F1AD"), 0.44)
			return true
		"armor", "armour", "shield":
			var old := float(actor.get_meta("pillar_armor", 0.0))
			if old >= ARMOR_CAP:
				return false
			actor.set_meta("pillar_armor", minf(ARMOR_CAP, old + 32.0))
			_pulse(at + Vector3.UP * 0.15, 1.1, TEAM_COLOR, 0.48)
			return true
		"cover", "portable_cover", "barricade":
			return _cover(actor, aim)
		"smoke", "smoke_grenade", "fog":
			var where := _bounded_aim(at, aim, 13.0)
			_add_smoke(where)
			return true
		"flash", "flashbang", "flash_grenade", "concussion", "concuss", "stun", "concussion_grenade":
			var flash := kind.to_lower().begins_with("flash")
			var where := _bounded_aim(at, aim, 13.0)
			_apply_disrupt(where, actor, actors, flash)
			return true
		"glider", "glide":
			return _glide(actor, aim)
		"grapple", "grappling_hook", "zipline", "zip_line", "launch", "launch_pad", "launchpad":
			var clean := kind.to_lower().replace("_", "").replace(" ", "").replace("-", "")
			var mode := "launch" if clean.begins_with("launch") else ("zipline" if clean == "zipline" else "grapple")
			return _traverse(actor, aim, centers, mode)
	return false


func cancel_traversal(actor: CharacterBody3D) -> void:
	if not is_instance_valid(actor):
		return
	var id := actor.get_instance_id()
	if _motions.has(id):
		_end_motion(id, actor, _motions[id])


func obscures(from: Vector3, to: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	var line := to - from
	var length_sq := line.length_squared()
	for cloud in _smokes:
		if now >= int(cloud["expires"]):
			continue
		var center: Vector3 = cloud["center"]
		var ratio := clampf((center - from).dot(line) / maxf(length_sq, 0.001), 0.0, 1.0)
		if (from + line * ratio).distance_squared_to(center) <= float(cloud["radius"]) ** 2:
			return true
	return false


func _cover(actor: CharacterBody3D, aim: Vector3) -> bool:
	var at := actor.global_position
	var toward := (aim - at).slide(Vector3.UP).normalized()
	if toward.length_squared() < 0.01:
		toward = -actor.global_basis.z.slide(Vector3.UP).normalized()
	if toward.length_squared() < 0.01:
		return false
	var check := at + toward * 2.2
	var right := toward.cross(Vector3.UP).normalized()
	var support := Vector3.ZERO
	var space := get_world_3d().direct_space_state
	for edge in [-0.91, 0.0, 0.91]:
		var spot := check + right * float(edge)
		var query := PhysicsRayQueryParameters3D.create(spot + Vector3.UP * 0.7, spot - Vector3.UP * 2.4, SUPPORT_MASK, [actor.get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty() or Vector3(hit["normal"]).y < 0.70 or (hit["collider"] as Node).is_in_group("pillar_cover"):
			return false
		if edge == 0.0:
			support = hit["position"]
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(2.0, 1.18, 0.25)
	var basis := Basis.looking_at(toward)
	var overlap := PhysicsShapeQueryParameters3D.new()
	overlap.shape = bounds
	overlap.collision_mask = 0xFFFFFF
	overlap.exclude = [actor.get_rid()]
	overlap.transform = Transform3D(basis, support + Vector3.UP * 0.64)
	if not space.intersect_shape(overlap, 1).is_empty():
		return false
	var root := StaticBody3D.new()
	root.name = "PillarCover"
	root.collision_layer = 1 | 2
	root.collision_mask = 0
	add_child(root)
	root.global_transform = overlap.transform
	root.add_to_group("pillar_cover")
	root.set_meta("pillar_cover_hp", 60.0)
	var body := CollisionShape3D.new()
	body.shape = bounds
	root.add_child(body)
	_box(root, Vector3(2.0, 1.18, 0.25), Vector3.ZERO, Color("3F5564"))
	_box(root, Vector3(2.03, 0.11, 0.28), Vector3.UP * 0.54, TEAM_COLOR)
	for x in [-0.84, 0.84]:
		_box(root, Vector3(0.14, 1.15, 0.29), Vector3(x, 0.0, 0.0), Color("7C8D97"))
	_pulse(support + Vector3.UP * 0.04, 1.08, TEAM_COLOR, 0.36)
	get_tree().create_timer(15.0, false).timeout.connect(_free.bind(root))
	return true


func hurt_cover(cover: Node, damage: float) -> bool:
	if not is_instance_valid(cover) or not cover.is_in_group("pillar_cover") or cover.is_queued_for_deletion():
		return false
	var hp := maxf(0.0, float(cover.get_meta("pillar_cover_hp", 0.0)) - maxf(damage, 0.0))
	cover.set_meta("pillar_cover_hp", hp)
	if hp <= 0.0:
		_pulse((cover as Node3D).global_position, 0.75, Color("EDD397"), 0.35)
		_free(cover)
	return true


func _bounded_aim(from: Vector3, to: Vector3, reach: float) -> Vector3:
	var delta := to - (from + Vector3.UP * 0.75)
	return from + Vector3.UP * 0.75 + delta.limit_length(reach)


func _add_smoke(at: Vector3) -> void:
	var cloud := Node3D.new()
	add_child(cloud)
	cloud.global_position = at
	var offsets := [Vector3(0, 0.06, 0), Vector3(0.67, 0.28, 0.22), Vector3(-0.74, -0.18, -0.30), Vector3(0.16, 0.44, -0.58), Vector3(0.19, -0.14, 0.61)]
	for i in offsets.size():
		var body := _sphere(cloud, offsets[i], 1.58 if i == 0 else 1.19, SMOKE_COLOR)
		body.scale.y = 0.76
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lifespan := 5.5
	_smokes.append({"center": at, "radius": 2.35, "expires": Time.get_ticks_msec() + roundi(lifespan * 1000.0)})
	get_tree().create_timer(lifespan, false).timeout.connect(_free.bind(cloud))


func _apply_disrupt(at: Vector3, thrower: CharacterBody3D, actors: Array, flash: bool) -> void:
	var now := Time.get_ticks_msec()
	var key := "pillar_flash_until" if flash else "pillar_slow_until"
	var radius := 4.0 if flash else 3.6
	for raw in actors:
		var actor := raw as CharacterBody3D
		if not is_instance_valid(actor) or actor == thrower:
			continue
		if actor.global_position.distance_squared_to(at) > radius * radius:
			continue
		var space := get_world_3d().direct_space_state
		var cast := PhysicsRayQueryParameters3D.create(at, actor.global_position + Vector3.UP * 0.9, SUPPORT_MASK, [thrower.get_rid(), actor.get_rid()])
		if not space.intersect_ray(cast).is_empty():
			continue
		var until := now + (1150 if flash else 2300)
		actor.set_meta(key, maxi(until, int(actor.get_meta(key, 0))))
	# One gentle ring only, no screen-wide white flash.
	_pulse(at, radius, Color("E4CA8D") if flash else Color("B79BF0"), 0.52)


func _traverse(actor: CharacterBody3D, aim: Vector3, centers: Array[Vector3], mode: String) -> bool:
	var from := actor.global_position
	var choice := Vector3.INF
	var best := INF
	var reach := 28.0 if mode == "grapple" else (38.0 if mode == "zipline" else 24.0)
	var direction := (aim - from).normalized()
	for center in centers:
		var delta := center - from
		var d := delta.length()
		if d < 3.0 or d > reach:
			continue
		var off := (center - aim).length()
		var alignment := delta.normalized().dot(direction)
		if off > 6.2 and alignment < 0.81:
			continue
		if mode == "launch" and delta.y > 8.0:
			continue
		var score := minf(off, 7.0) + (1.0 - alignment) * 13.0 + d * 0.06
		if score < best:
			best = score
			choice = center
	if not choice.is_finite():
		return false
	var finish := _support_point(choice)
	var duration := clampf(from.distance_to(finish) / (20.0 if mode == "launch" else 22.0), 0.48, 2.05)
	var lift := 3.6 if mode == "launch" else (2.5 if mode == "grapple" else 1.25)
	var visual := _motion_art(mode, from, finish)
	_start_motion(actor, from, finish, duration, lift, visual)
	return true


func _support_point(center: Vector3) -> Vector3:
	var ray := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 4.8, center - Vector3.UP * 4.5, SUPPORT_MASK)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return Vector3(hit["position"]) + Vector3.UP * 0.20 if not hit.is_empty() else center + Vector3.UP * 0.36


func _glide(actor: CharacterBody3D, aim: Vector3) -> bool:
	if actor.is_on_floor() or actor.velocity.y > 0.1:
		return false
	var from := actor.global_position
	var wish := (aim - from).slide(Vector3.UP).normalized()
	if wish.length_squared() < 0.1:
		wish = -actor.global_basis.z.slide(Vector3.UP).normalized()
	var wing := Node3D.new()
	actor.add_child(wing)
	wing.position = Vector3.UP * 2.22
	var canopy := _sphere(wing, Vector3.ZERO, 0.64, Color(0.4, 0.85, 0.95, 0.7))
	canopy.scale = Vector3(2.0, 0.19, 0.70)
	_start_motion(actor, from, from + wish * 9.5 - Vector3.UP * 2.15, 1.65, 0.0, wing)
	return true


func _start_motion(actor: CharacterBody3D, from: Vector3, to: Vector3, duration: float, lift: float, fx: Node3D) -> void:
	var id := actor.get_instance_id()
	actor.set_meta("pillar_traverse_until", Time.get_ticks_msec() + roundi((duration + 0.32) * 1000.0))
	_motions[id] = {"actor": weakref(actor), "from": from, "to": to, "t": 0.0, "duration": duration, "lift": lift, "fx": fx, "blocked": 0.0}


func _physics_process(delta: float) -> void:
	var now := Time.get_ticks_msec()
	for i in range(_smokes.size() - 1, -1, -1):
		if now >= int(_smokes[i]["expires"]):
			_smokes.remove_at(i)
	for id in _motions.keys():
		var flight: Dictionary = _motions[id]
		var actor := (flight["actor"] as WeakRef).get_ref() as CharacterBody3D
		if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion():
			_end_motion(id, actor, flight)
			continue
		# Refresh the expiry while in controlled motion (also survives a paused match).
		actor.set_meta("pillar_traverse_until", maxi(now + 100, int(actor.get_meta("pillar_traverse_until", 0))))
		flight["t"] = float(flight["t"]) + delta
		var ratio := clampf(float(flight["t"]) / float(flight["duration"]), 0.0, 1.0)
		var seek := Vector3(flight["from"]).lerp(Vector3(flight["to"]), ratio)
		seek.y += sin(ratio * PI) * float(flight["lift"])
		var requested := seek - actor.global_position
		actor.velocity = requested.limit_length(44.0 * delta) / maxf(delta, 0.001)
		var before := actor.global_position
		actor.move_and_slide()
		if requested.length_squared() > 0.04 and before.distance_squared_to(actor.global_position) < 0.0006:
			flight["blocked"] = float(flight["blocked"]) + delta
		else:
			flight["blocked"] = 0.0
		if ratio >= 1.0 or float(flight["blocked"]) > 0.22:
			_end_motion(id, actor, flight)


func _end_motion(id: Variant, actor: CharacterBody3D, flight: Dictionary) -> void:
	if is_instance_valid(actor):
		actor.remove_meta("pillar_traverse_until")
		actor.velocity = actor.velocity.slide(Vector3.UP).limit_length(6.5)
	_free(flight["fx"])
	_motions.erase(id)


func _motion_art(mode: String, from: Vector3, to: Vector3) -> Node3D:
	var effect := Node3D.new()
	add_child(effect)
	effect.global_position = from
	if mode == "launch":
		_pulse(from + Vector3.UP * 0.05, 1.6, Color("E6AF77"), 0.65)
		_box(effect, Vector3(1.15, 0.09, 1.15), Vector3.UP * 0.02, Color("D89067"))
	else:
		var shape := CylinderMesh.new()
		shape.top_radius = 0.022
		shape.bottom_radius = 0.022
		shape.height = from.distance_to(to)
		shape.radial_segments = 6
		var beam := _mesh(effect, shape, (to - from) * 0.5 + Vector3.UP * 1.1, TEAM_COLOR)
		beam.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	return effect


func _pulse(at: Vector3, radius: float, color: Color, life: float) -> void:
	var shape := TorusMesh.new()
	shape.inner_radius = 0.79
	shape.outer_radius = 0.85
	shape.rings = 28
	shape.ring_segments = 5
	var circle := _mesh(self, shape, Vector3.ZERO, Color(color, 0.58))
	circle.global_position = at
	circle.scale = Vector3(0.26, 0.045, 0.26)
	circle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var finish := Vector3(radius, 0.025, radius)
	var tween := create_tween()
	tween.tween_property(circle, "scale", finish, life)
	tween.tween_callback(_free.bind(circle))


func _mesh(parent: Node3D, shape: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var ink := StandardMaterial3D.new()
	ink.albedo_color = color
	ink.roughness = 0.92
	if color.a < 1.0:
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	item.mesh = shape
	item.material_override = ink
	item.position = at
	parent.add_child(item)
	return item


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return _mesh(parent, shape, at, color)


func _sphere(parent: Node3D, at: Vector3, size: float, color: Color) -> MeshInstance3D:
	var shape := SphereMesh.new()
	shape.radius = size
	shape.height = size * 2.0
	shape.radial_segments = 14
	shape.rings = 7
	return _mesh(parent, shape, at, color)


func _free(node: Variant) -> void:
	if is_instance_valid(node) and not node.is_queued_for_deletion():
		node.queue_free()



func refresh_motion_locks() -> void:
	for flight: Dictionary in _motions.values():
		var actor := (flight["actor"] as WeakRef).get_ref() as CharacterBody3D
		if is_instance_valid(actor):
			actor.set_meta("pillar_traverse_until", Time.get_ticks_msec() + 250)
