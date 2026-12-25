extends "res://scripts/solo_arena_bot.gd"
## Local-only rival using existing avatar, feedback and gun tuning.
var home_center := Vector3.ZERO
var gear: Node3D
var supported_radius := 3.5
var _steer_lock := 0.0

func _ready() -> void:
	super._ready()
	weapon_id = "glock"

func reset_for_round(at: Vector3, kind: String, difficulty: int) -> void:
	super.reset_for_round(at, kind, difficulty)
	home_center = at
	_steer_lock = 0.0
	for key in ["pillar_armor", "pillar_flash_until", "pillar_slow_until", "pillar_traverse_until"]:
		if has_meta(key):
			remove_meta(key)
	add_to_group("pillars_fighters")

func apply_arena_impulse(impulse: Vector3, steer_lock := 0.45) -> void:
	if not dead:
		velocity += impulse
		_steer_lock = maxf(_steer_lock, steer_lock)

func take_hit(amount: float, zone: int = 0) -> bool:
	if not enabled or dead or not is_finite(amount) or amount <= 0.0:
		return false
	var absorbed := minf(amount, maxf(0.0, float(get_meta("pillar_armor", 0.0))))
	if absorbed > 0.0:
		set_meta("pillar_armor", float(get_meta("pillar_armor", 0.0)) - absorbed)
	if amount <= absorbed:
		humanoid.react_hit()
		return false
	return super.take_hit(amount - absorbed, zone)

func take_damage(amount: float) -> void:
	take_hit(amount)

func _target_alive() -> bool:
	if not is_instance_valid(target):
		return false
	if target is CharacterBody3D and target.has_method("take_hit"):
		return not bool(target.get("dead"))
	return not bool(target.get("dying"))

func _timed(key: StringName) -> bool:
	return float(get_meta(key, 0.0)) > Time.get_ticks_msec()

func _target_chest() -> Vector3:
	if target.has_method("aim_center"):
		return target.call("aim_center")
	return super._target_chest()

func _level_hit(from: Vector3, to: Vector3) -> Dictionary:
	var exclusions: Array[RID] = [get_rid()]
	if is_instance_valid(target):
		exclusions.append(target.get_rid())
	for actor in get_tree().get_nodes_in_group("pillars_fighters"):
		if actor is CollisionObject3D and actor != target and actor != self:
			exclusions.append(actor.get_rid())
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, exclusions)
	return get_world_3d().direct_space_state.intersect_ray(q)

func _obscured(from: Vector3, to: Vector3) -> bool:
	return is_instance_valid(gear) and gear.has_method("obscures") and bool(gear.call("obscures", from, to))

func _physics_process(delta: float) -> void:
	if dead or _gun.is_empty():
		return
	_steer_lock = maxf(0.0, _steer_lock - delta)
	if _timed(&"pillar_traverse_until"):
		_visible_for = 0.0
		return
	var eye := global_position + Vector3.UP * 1.49
	var has_target := enabled and _target_alive()
	var point := _target_chest() if has_target else eye - global_basis.z
	var visible_target := has_target and not _timed(&"pillar_flash_until") and eye.distance_to(point) < 36.0 and not _obscured(eye, point) and _level_hit(eye, point).is_empty()
	_visible_for = _visible_for + delta if visible_target else 0.0

	_move_timer -= delta
	if _move_timer <= 0.0:
		_move_timer = randf_range(0.72, 1.35)
		_side *= -1.0
	var toward := (point - global_position).slide(Vector3.UP)
	var forward := toward.normalized() if toward.length_squared() > 0.01 else -global_basis.z
	var yaw := (-global_basis.z).signed_angle_to(forward, Vector3.UP)
	if has_target:
		var heading := (-global_basis.z).rotated(Vector3.UP, clampf(yaw, -9.0 * delta, 9.0 * delta))
		Boot.face_direction(self, Vector3.UP, heading)

	if not dead:
		var planar := velocity.slide(Vector3.UP)
		if _steer_lock <= 0.0 and is_on_floor():
			var radial := (global_position - home_center).slide(Vector3.UP)
			var move := Vector3.ZERO
			if enabled:
				var sidestep := Vector3.UP.cross(forward) * _side
				move = sidestep * (0.77 if visible_target else 0.43)
				if not visible_target:
					move += forward * 0.28
				var outward := radial.normalized()
				var safe_radius := maxf(0.35, supported_radius - 0.70)
				var projected := radial + (planar * 0.14 + move * 0.80)
				if projected.length() > safe_radius:
					# Preserve the tangent component but counter radial drift.
					move -= outward * (maxf(0.0, move.dot(outward)) + clampf((projected.length() - safe_radius) * 1.4, 0.22, 1.0))
			var speed := 1.8 if _timed(&"pillar_slow_until") else 3.25
			planar = planar.move_toward(move.limit_length(1.0) * speed, 19.0 * delta)
		velocity = planar + Vector3.UP * (minf(0.0, velocity.y) if is_on_floor() and velocity.y <= 0.0 else velocity.y - 18.0 * delta)
		move_and_slide()

	if enabled:
		_shot_wait = maxf(0.0, _shot_wait - delta)
		if _reload_left > 0.0:
			var before := 1.0 - _reload_left / float(_gun["reload"])
			_reload_left = maxf(0.0, _reload_left - delta)
			_audio.follow_reload(weapon_id, before, 1.0 - _reload_left / float(_gun["reload"]), true)
			if _reload_left <= 0.0:
				var loaded := mini(int(_gun["mag"]) - rounds_in_magazine, reserve_ammo)
				rounds_in_magazine += loaded
				reserve_ammo -= loaded
		elif rounds_in_magazine <= 0 and reserve_ammo > 0:
			_reload_left = float(_gun["reload"])
			_audio.follow_reload(weapon_id, -0.01, 0.0, true)
		elif rounds_in_magazine > 0 and visible_target and _shot_wait == 0.0 and _visible_for >= REACTION[_level] and absf(yaw) < 0.18:
			_fire(point)

	var stride := get_real_velocity().slide(Vector3.UP)
	var pitch := atan2(point.y - eye.y, maxf(toward.length(), 0.1))
	var reload_fraction := 1.0 - _reload_left / float(_gun["reload"]) if _reload_left > 0.0 else -1.0
	humanoid.set_sprint_style(false, visible_target and _reload_left <= 0.0)
	humanoid.set_player_stance(false, stride, true)
	humanoid.set_weapon_pose(reload_fraction, pitch)
	humanoid.animate(delta, stride.length(), false, is_on_floor(), false, true)

func _fire(point: Vector3) -> void:
	if not _target_alive():
		return
	var muzzle: Vector3 = humanoid.muzzle_position()
	if _obscured(muzzle, point) or not _level_hit(muzzle, point).is_empty():
		return
	var heading := (point - muzzle).normalized()
	var spread := AIM_NOISE[_level] + float(_gun["spread"])
	var tangent := heading.cross(Vector3.UP).normalized()
	var bitangent := tangent.cross(heading).normalized()
	var shot := (heading + tangent * randfn(0.0, spread * 0.56) + bitangent * randfn(0.0, spread * 0.46)).normalized()
	var end := muzzle + shot * float(_gun["range"])
	var wall := _level_hit(muzzle, end)
	if not wall.is_empty():
		end = wall["position"]
	var selected: CharacterBody3D = null
	var near := muzzle.distance_squared_to(end)
	var bodies: Array[Node] = get_tree().get_nodes_in_group("pillars_fighters")
	if not bodies.has(target):
		bodies.append(target)
	for body in bodies:
		if body == self or not body is CharacterBody3D or not is_instance_valid(body):
			continue
		if body.has_method("take_hit"):
			if bool(body.get("dead")):
				continue
		elif bool(body.get("dying")):
			continue
		var model: Node3D = body.get("humanoid")
		if not is_instance_valid(model):
			continue
		var contact: Dictionary = model.intersect_skin(muzzle, end)
		if contact.is_empty():
			continue
		var at: Vector3 = contact["position"]
		var d := muzzle.distance_squared_to(at)
		if d <= near:
			selected = body
			near = d
			end = at
	if selected != null:
		if selected.has_method("note_attacker"):
			selected.note_attacker(global_position)
		selected.take_damage(float(_gun["damage"]) * damage_scale)
	elif not wall.is_empty():
		FX.impact(get_parent(), end, wall["normal"], wall["collider"], shot)
	rounds_in_magazine -= 1
	shots_fired += 1
	if _burst_left <= 0:
		_burst_left = 1 if weapon_id == "glock" else BURST_SIZE[_level]
	_burst_left -= 1
	_shot_wait = Weapons.cycle_time(weapon_id)
	if _burst_left == 0:
		_shot_wait = maxf(_shot_wait, BURST_GAP[_level] * (0.63 if weapon_id == "glock" else 1.0))
	_audio.play_shot(weapon_id)
	humanoid.kick(float(_gun["kick"]))
	_draw_shot(muzzle, end)
	fired.emit(selected != null)



