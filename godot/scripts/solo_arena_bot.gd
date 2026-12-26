extends CharacterBody3D
## Local-only sparring partner, using the shared avatar and weapon tuning.

signal eliminated
signal fired(hit: bool)

const HUMAN := preload("res://scripts/mockup_human.gd")
const AUDIO := preload("res://scripts/gun_audio.gd")
const FX := preload("res://scripts/combat_fx.gd")
const REACTION: Array[float] = [0.78, 0.54, 0.39, 0.28]
const AIM_NOISE: Array[float] = [0.072, 0.055, 0.040, 0.029]
const BURST_SIZE: Array[int] = [2, 3, 4, 5]
const BURST_GAP: Array[float] = [0.62, 0.49, 0.40, 0.33]

var humanoid: Node3D
var target: CharacterBody3D
var health := 100.0
var max_health := 100.0
var damage_scale := 1.0
var dead := false
var enabled := false
var weapon_id := "m4"
var rounds_in_magazine := 0
var reserve_ammo := 0
var shots_fired := 0
var _audio: Node
var _gun: Dictionary
var _level := 1
var _visible_for := 0.0
var _shot_wait := 0.0
var _reload_left := 0.0
var _burst_left := 0
var _move_timer := 0.0
var _side := 1.0
var _last_seen := Vector3.ZERO
var _remember := 0.0
const VISUAL_SHOTS:=preload("res://scripts/visual_shot_fx.gd")
var _visual_shots:VISUAL_SHOTS


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.35
	safe_margin = 0.012
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	var shape := CollisionShape3D.new()
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	add_to_group("zombies") # Only the common player hit trace is reused in this offline scene.
	humanoid = Node3D.new()
	humanoid.set_script(HUMAN)
	add_child(humanoid)
	humanoid.setup(true, true, "imani", "")
	_audio = AUDIO.new()
	add_child(_audio)
	_make_shot_fx()


func reset_for_round(at: Vector3, kind: String, difficulty: int) -> void:
	global_position = at
	velocity = Vector3.ZERO
	health = max_health
	dead = false
	enabled = false
	weapon_id = kind if kind in ["m4", "glock"] else "m4"
	_gun = Weapons.spec(weapon_id)
	_level = clampi(difficulty, 0, REACTION.size() - 1)
	rounds_in_magazine = int(_gun["mag"])
	reserve_ammo = int(_gun["reserve"])
	shots_fired = 0
	_reload_left = 0.0
	_shot_wait = 0.0
	_burst_left = 0
	_visible_for = 0.0
	_remember = 0.0
	_move_timer = 0.0
	_side = -1.0 if randf() < 0.5 else 1.0
	if _visual_shots:
		_visual_shots.clear()
	humanoid.set_downed(false)
	humanoid.set_weapon(weapon_id)
	humanoid.set_sprint_style(false, false)
	humanoid.set_weapon_pose(-1.0, 0.0)
	Boot.face_direction(self, Vector3.UP, Vector3.BACK if at.z < 0.0 else Vector3.FORWARD)


func aim_center() -> Vector3:
	return global_position + Vector3.UP * 1.18


func zone_on_ray(from: Vector3, direction: Vector3, _radius: float) -> int:
	# Common player hit trace first checks the visible skin. Use the head height
	# only to classify the confirmed hit, not as a separate collision volume.
	var d := aim_center() - from
	var y := (from + direction * maxf(d.dot(direction), 0.0)).y - global_position.y
	return 1 if y > 1.49 else 0


func take_hit(amount: float, _zone: int = 0) -> bool:
	if not enabled or dead or not is_finite(amount) or amount <= 0.0:
		return false
	health = maxf(health - amount, 0.0)
	if health > 0.0:
		humanoid.react_hit()
		return false
	enabled = false
	dead = true
	velocity = Vector3.ZERO
	if _visual_shots:
		_visual_shots.clear()
	humanoid.set_downed(true)
	eliminated.emit()
	return true


func _physics_process(delta: float) -> void:
	if not enabled or dead or not is_instance_valid(target) or _gun.is_empty():
		return

	var eye := global_position + Vector3.UP * 1.49
	var point := _target_chest()
	var visible_target: bool = not target.dying and eye.distance_to(point) < 35.0 and _level_hit(eye, point).is_empty()
	if visible_target:
		_visible_for += delta
		_last_seen = point
		_remember = 1.1
	else:
		_visible_for = 0.0
		_remember = maxf(0.0, _remember - delta)

	_move_timer -= delta
	if _move_timer <= 0.0:
		_move_timer = randf_range(0.80, 1.35)
		_side *= -1.0
	var look := point if visible_target else (_last_seen if _remember > 0.0 else Vector3(0, global_position.y + 1.2, 0))
	var toward := (look - global_position).slide(Vector3.UP)
	var gap := toward.length()
	var forward := toward.normalized() if gap > 0.01 else -global_basis.z
	var side := Vector3.UP.cross(forward) * _side
	var move := forward
	if visible_target:
		var desired := 8.5 if weapon_id == "m4" else 6.5
		move = side * 0.78 + forward * clampf((gap - desired) * 0.32, -0.70, 0.85)
	elif gap < 2.4 or get_slide_collision_count() > 0 and get_real_velocity().slide(Vector3.UP).length() < 0.55:
		move = side * 0.9 + forward * 0.35
	var next := global_position + move * 0.65
	if absf(next.x) > 9.25:
		move.x = -signf(next.x) * 0.8
	if absf(next.z) > 12.25:
		move.z = -signf(next.z) * 0.8
	var planar := velocity.slide(Vector3.UP).move_toward(move.limit_length(1.0) * 3.25, 16.0 * delta)
	velocity = planar + Vector3.UP * (minf(0.0, velocity.y) if is_on_floor() else velocity.y - 18.0 * delta)
	move_and_slide()
	var old_forward := -global_basis.z
	var yaw := old_forward.signed_angle_to(forward, Vector3.UP)
	Boot.face_direction(self, Vector3.UP, old_forward.rotated(Vector3.UP, clampf(yaw, -9.0 * delta, 9.0 * delta)))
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

	humanoid.set_sprint_style(false, visible_target and _reload_left <= 0.0)
	var pitch := atan2(look.y - eye.y, maxf(gap, 0.1))
	var reload_fraction := 1.0 - _reload_left / float(_gun["reload"]) if _reload_left > 0.0 else -1.0
	var stride := get_real_velocity().slide(Vector3.UP)
	humanoid.set_player_stance(false, stride, true)
	humanoid.set_weapon_pose(reload_fraction, pitch)
	humanoid.animate(delta, stride.length(), false, is_on_floor(), false, true)


func _target_chest() -> Vector3:
	var crouching := bool(target.get("net_crouching"))
	return target.global_position + Vector3.UP * (0.93 if crouching else 1.29)


func _level_hit(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid(), target.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)


func _fire(point: Vector3) -> void:
	# Read a fresh chest sightline from the rendered gun muzzle as well as the
	# eye. The actual shot is separately traced with spread and cover collision.
	var muzzle: Vector3 = humanoid.muzzle_position()
	if not _level_hit(muzzle, point).is_empty():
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
	var contact: Dictionary = target.humanoid.intersect_skin(muzzle, end)
	var hit := not contact.is_empty()
	if hit:
		end = contact["position"]
		target.note_attacker(global_position)
		target.take_damage(float(_gun["damage"]) * damage_scale)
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
	fired.emit(hit)


func _visual_anchor()->Dictionary:
	if dead or not is_instance_valid(humanoid):
		return {}
	return VISUAL_SHOTS.model_anchor(humanoid._rifle,weapon_id)


func _make_shot_fx()->void:
	_visual_shots=VISUAL_SHOTS.new()
	_visual_shots.provider=_visual_anchor
	add_child(_visual_shots)


func _draw_shot(_from:Vector3,to:Vector3)->void:
	humanoid.fire()
	if _visual_shots:
		_visual_shots.enqueue([to],WeaponHandling.flash_size(weapon_id),weapon_id)
