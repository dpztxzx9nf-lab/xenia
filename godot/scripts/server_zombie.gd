extends CharacterBody3D
class_name ServerZombie

# Lightweight dedicated-server zombie. No drawn body: the clients show the horde.

const WANDER_SPEED := 1.15
const CHASE_SPEED := 2.15
const NOTICE_RANGE := 11.0
const LOSE_RANGE := 16.0
const GRAVITY := 9.8 * 1.85
const ACCEL := 18.0
const MAX_HEALTH := 3.0
const HIT_RANGE := 1.55
const HIT_REACH := 2.0
const HIT_HEIGHT := 2.1
const HIT_COOLDOWN := 1.05
const HIT_WINDUP := 0.30
const DAMAGE := 12.0
const RESPAWN_WAIT := 8.0

var zombie_id := 0
var health := MAX_HEALTH
var dead := false
var crawling := false
var chasing := false
var target: Node3D
var home := Vector3.ZERO
var _wander_dir := Vector3.FORWARD
var _wander_t := 0.0
var _hit_cd := 0.0
var _swing_in := -1.0
var _respawn_left := 0.0
var _leg_damage := 0.0
var swing_started := false


func setup(id: int, at: Vector3) -> void:
	zombie_id = id
	home = at
	position = at
	name = "Zombie%d" % id


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(shape)
	floor_snap_length = 0.35
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = Boot.surface_up(global_position)
	Boot.align_to_up(self, up_direction)
	collision_layer = 2
	collision_mask = 1
	add_to_group("server_zombies")
	_pick_wander()


func snapshot() -> Dictionary:
	var q := global_transform.basis.orthonormalized().get_rotation_quaternion()
	var planar := velocity.slide(up_direction).length()
	return {
		"id": zombie_id,
		"p": WorldNet.pack_vec3(global_position),
		"q": [snappedf(q.x, 0.001), snappedf(q.y, 0.001), snappedf(q.z, 0.001), snappedf(q.w, 0.001)],
		"s": snappedf(planar, 0.1),
		"h": snappedf(health, 0.01),
		"dead": dead,
		"cr": crawling,
		"ch": chasing,
	}


func aim_center() -> Vector3:
	return global_position + Boot.surface_up(global_position) * (0.28 if crawling else 1.0)


func zone_on_ray(from: Vector3, dir: Vector3, radius: float) -> int:
	var up := Boot.surface_up(global_position)
	var head := global_position + up * (0.42 if crawling else 1.62)
	var to_head := head - from
	if (to_head - dir * to_head.dot(dir)).length() <= 0.17 + radius * 0.06:
		return 1  # head
	var low := global_position + up * 0.12
	var high := head
	if crawling:
		low = global_position + global_basis.z * 1.0 + up * 0.2
		high = global_position + up * 0.45
	var span := high - low
	var gap := from - low
	var across := span.dot(dir)
	var size := span.length_squared() - across * across
	var t := 0.5 if size < 0.0001 else clampf((span.dot(gap) - across * dir.dot(gap)) / size, 0.0, 1.0)
	var spot := low + span * t
	var to_spot := spot - from
	if (to_spot - dir * to_spot.dot(dir)).length() > radius * 0.58:
		return -1
	return 2 if not crawling and t < 0.40 else 0  # legs or body


func take_hit(amount: float, zone: int) -> bool:
	if dead:
		return false
	health -= amount
	if health <= 0.0:
		_die()
		return true
	if not crawling and (zone == 2):
		_leg_damage += amount
		if _leg_damage >= MAX_HEALTH * 0.45:
			crawling = true
	return false


func _die() -> void:
	dead = true
	chasing = false
	health = 0.0
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_respawn_left = RESPAWN_WAIT
	remove_from_group("server_zombies")


func respawn_if_ready(delta: float) -> void:
	if not dead:
		return
	_respawn_left -= delta
	if _respawn_left > 0.0:
		return
	dead = false
	crawling = false
	health = MAX_HEALTH
	_leg_damage = 0.0
	global_position = home
	velocity = Vector3.ZERO
	collision_layer = 2
	collision_mask = 1
	up_direction = Boot.surface_up(global_position)
	Boot.align_to_up(self, up_direction)
	add_to_group("server_zombies")
	_pick_wander()


func tick(delta: float, players: Array[Node3D]) -> Node3D:
	swing_started = false
	if dead:
		respawn_if_ready(delta)
		return null
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	target = _nearest_player(players)
	var up := Boot.surface_up(global_position)
	up_direction = up
	Boot.align_to_up(self, up)
	var radial := velocity.dot(up)
	var tangent := velocity - up * radial
	if not is_on_floor():
		radial -= GRAVITY * delta
	else:
		radial = minf(radial, 0.0)
	_update_mood()
	_wander_t -= delta
	if not chasing and _wander_t <= 0.0:
		_pick_wander()
	var wish := Vector3.ZERO
	var speed := WANDER_SPEED
	if chasing and target:
		wish = (target.global_position - global_position).slide(up)
		speed = CHASE_SPEED
		if crawling:
			speed = 1.05
		if _swing_in >= 0.0:
			speed *= 0.35
		if WorldNet.surface_gap(global_position, target.global_position) < 0.75:
			speed = 0.0
	else:
		wish = _wander_dir.slide(up)
	wish = wish.normalized() if wish.length() > 0.001 else Vector3.ZERO
	# Keep the horde out of camp and Main Street.
	var next := global_position + wish * speed * delta
	if WorldNet.in_safe_zone(next) or WorldNet.in_safe_zone(global_position):
		var away := (global_position - WorldNet.spawn_point(0)).slide(up)
		wish = away.normalized() if away.length() > 0.001 else up.cross(Vector3.RIGHT).normalized()
		chasing = false
	tangent = tangent.move_toward(wish * speed, ACCEL * delta)
	velocity = tangent + up * radial
	move_and_slide()
	if WorldNet.in_safe_zone(global_position):
		global_position = home
		velocity = Vector3.ZERO
	up = Boot.surface_up(global_position)
	var planar := velocity - up * velocity.dot(up)
	if planar.length() > 0.15:
		Boot.face_direction(self, up, planar)
	return _try_hit(delta)


func _nearest_player(players: Array[Node3D]) -> Node3D:
	var best: Node3D = null
	var best_d := 1.0e9
	for p in players:
		if p == null or not is_instance_valid(p):
			continue
		if bool(p.get_meta("downed", false)):
			continue
		if WorldNet.in_safe_zone(p.global_position):
			continue
		var d: float = global_position.distance_to(p.global_position)
		if d < best_d:
			best_d = d
			best = p
	return best


func _update_mood() -> void:
	if target == null:
		chasing = false
		return
	var dist := global_position.distance_to(target.global_position)
	if chasing:
		chasing = dist <= LOSE_RANGE
	else:
		chasing = dist <= NOTICE_RANGE


func _try_hit(delta: float) -> Node3D:
	if target == null or WorldNet.in_safe_zone(target.global_position):
		_swing_in = -1.0
		return null
	if _swing_in >= 0.0:
		_swing_in -= delta
		if _swing_in < 0.0 and _can_reach(HIT_REACH):
			return target
		return null
	if _hit_cd > 0.0 or not _can_reach(HIT_RANGE):
		return null
	_hit_cd = HIT_COOLDOWN
	_swing_in = HIT_WINDUP
	swing_started = true
	return null


func _can_reach(reach: float) -> bool:
	if target == null:
		return false
	var up := Boot.surface_up(global_position)
	var gap := target.global_position - global_position
	if absf(gap.dot(up)) > HIT_HEIGHT:
		return false
	return gap.slide(up).length() <= reach


func _pick_wander() -> void:
	var up := Boot.surface_up(global_position)
	var raw := Vector3(randf() * 2.0 - 1.0, randf() * 2.0 - 1.0, randf() * 2.0 - 1.0)
	_wander_dir = raw - up * raw.dot(up)
	if _wander_dir.length() < 0.001:
		_wander_dir = up.cross(Vector3.RIGHT)
	_wander_dir = _wander_dir.normalized()
	_wander_t = 1.6 + randf() * 2.2
