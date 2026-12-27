extends RefCounted
## Overhead room to stand up. Flat ground, terrain back-faces, and the player's own
## body never count as a ceiling.

const STAND_HEIGHT := 1.8


static func can_rise(body: CharacterBody3D, height: float) -> bool:
	if body == null or not body.is_inside_tree():
		return true
	var world := body.get_world_3d()
	if world == null or world.direct_space_state == null:
		return true
	var up: Vector3 = body.up_direction
	up = up.normalized() if up.length_squared() > 0.01 else Vector3.UP
	var space := world.direct_space_state
	var exclude := _exclude(body)
	var origin := body.global_position
	# Start at the current head, not down by the feet. A sunken origin or a terrain
	# back-face under the capsule must not look like a roof on open ground.
	var from_h := maxf(_capsule_top(body) - 0.08, 0.38)
	var to_h := height + 0.06
	if to_h <= from_h + 0.02:
		return true
	var side := body.global_basis.x.slide(up)
	side = side.normalized() if side.length_squared() > 0.01 else Vector3.RIGHT
	var ahead := (-body.global_basis.z).slide(up)
	ahead = ahead.normalized() if ahead.length_squared() > 0.01 else Vector3.FORWARD
	var shifts: Array[Vector3] = [Vector3.ZERO, side * 0.14, -side * 0.14, ahead * 0.10]
	for shift in shifts:
		var query := PhysicsRayQueryParameters3D.create(origin + up * from_h + shift, origin + up * to_h + shift, 1, exclude)
		query.hit_back_faces = false
		query.hit_from_inside = false
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var normal: Vector3 = hit.get("normal", Vector3.ZERO)
		# Floors, slopes and terrain tops point up. Only a downward face is a ceiling.
		if normal.dot(up) > 0.22:
			continue
		return false
	return true


static func _capsule_top(body: CharacterBody3D) -> float:
	for child in body.get_children():
		if child is CollisionShape3D and (child as CollisionShape3D).shape is CapsuleShape3D:
			return ((child as CollisionShape3D).shape as CapsuleShape3D).height
	return STAND_HEIGHT


static func _exclude(body: CharacterBody3D) -> Array[RID]:
	var skip: Array[RID] = [body.get_rid()]
	for node in body.find_children("*", "CollisionObject3D", true, false):
		skip.append((node as CollisionObject3D).get_rid())
	return skip
