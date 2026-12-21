extends CharacterBody3D

# Superhero-body zombie: wander, notice the player when close, chase slowly.

const WANDER_SPEED := 1.15
const CHASE_SPEED := 2.15
const NOTICE_RANGE := 11.0
const LOSE_RANGE := 16.0
const GRAVITY := 9.8 * 1.85
const ACCEL := 18.0
const MAX_HEALTH := 3.0
const HIT_RANGE := 1.55
const HIT_DAMAGE := 12.0
const HIT_COOLDOWN := 1.05

var player: Node3D
var arena_speed := 0.0
var arena_id := -1
var replica := false
var arena_attack: Callable
var target_position := Vector3.ZERO
var target_yaw := 0.0
var target_speed := 0.0
var humanoid: Node3D
var health := MAX_HEALTH
var dead := false
var _wander_dir := Vector3.FORWARD
var _wander_t := 0.0
var _chasing := false
var _hit_cd := 0.0
var _die_t := 0.0
var _flinch_t := 0.0


func _movement_up() -> Vector3:
	return Vector3.UP if arena_id >= 0 else Boot.surface_up(global_position)


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.9, 0.0)
	add_child(shape)

	humanoid = Node3D.new()
	humanoid.set_script(load("res://scripts/zombie_human.gd"))
	add_child(humanoid)
	var look := 1
	if name.begins_with("Zombie"):
		look = 2 if int(name.substr(6)) % 2 == 1 else 1
	elif get_instance_id() % 2 == 1:
		look = 2
	humanoid.setup(look)

	floor_snap_length = 0.35
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = _movement_up()
	Boot.align_to_up(self, up_direction)
	add_to_group("zombies")
	_pick_wander()
	if arena_id >= 0:
		collision_layer = 2 if not replica else 0
		collision_mask = 1 if not replica else 0


func take_hit(amount: float) -> bool:
	if dead:
		return false
	health -= amount
	if health <= 0.0:
		_die()
		return true
	_flinch()
	return false


func _flinch() -> void:
	_flinch_t = 0.28
	var up := _movement_up()
	var away := Vector3.ZERO
	if player:
		away = global_position - player.global_position
		away = away - up * away.dot(up)
	if away.length() < 0.001:
		away = global_transform.basis.z
	away = away.normalized()
	velocity += away * 3.4
	if humanoid:
		humanoid.rotation.x = -0.42
		if humanoid.has_method("react_hit"):
			humanoid.react_hit()
		if humanoid.has_method("flash"):
			humanoid.flash(0.36)


func _die() -> void:
	dead = true
	_chasing = false
	remove_from_group("zombies")
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	_die_t = 0.7


func _physics_process(delta: float) -> void:
	if dead:
		_die_t -= delta
		if humanoid:
			humanoid.rotation.z = lerp(humanoid.rotation.z, 1.35, 1.0 - exp(-10.0 * delta))
		if _die_t <= 0.0:
			queue_free()
		return
	if replica:
		global_position = global_position.lerp(target_position, 1.0 - exp(-14.0 * delta))
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))
		humanoid.animate(delta, target_speed, false, true)
		return
	_hit_cd = max(_hit_cd - delta, 0.0)
	_flinch_t = max(_flinch_t - delta, 0.0)
	if humanoid:
		var lean := -0.42 * (_flinch_t / 0.28) if _flinch_t > 0.0 else 0.0
		humanoid.rotation.x = lean
	var up := _movement_up()
	up_direction = up
	Boot.align_to_up(self, up)

	var radial := velocity.dot(up)
	var tangent := velocity - up * radial
	if not is_on_floor():
		radial -= GRAVITY * delta
	else:
		radial = min(radial, 0.0)

	_update_mood()
	_wander_t -= delta
	if not _chasing and _wander_t <= 0.0:
		_pick_wander()

	var wish := Vector3.ZERO
	var speed := WANDER_SPEED
	if _chasing and player:
		wish = player.global_position - global_position
		wish = wish - up * wish.dot(up)
		speed = arena_speed if arena_speed > 0.0 else CHASE_SPEED
	else:
		wish = _wander_dir - up * _wander_dir.dot(up)
	if wish.length() > 0.001:
		wish = wish.normalized()
	else:
		wish = Vector3.ZERO

	var target := wish * speed
	tangent = tangent.move_toward(target, ACCEL * delta)
	velocity = tangent + up * radial
	move_and_slide()

	up = _movement_up()
	var planar := velocity - up * velocity.dot(up)
	if planar.length() > 0.15:
		Boot.face_direction(self, up, planar)
	else:
		Boot.align_to_up(self, up)
	var pace := get_real_velocity().slide(up).length() if arena_id >= 0 else planar.length()
	humanoid.animate(delta, pace, false, is_on_floor())
	_try_hit_player()


func _try_hit_player() -> void:
	if player == null or _hit_cd > 0.0 or dead:
		return
	if not arena_attack.is_valid() and player.get("health") != null and float(player.health) <= 0.0:
		return
	if global_position.distance_to(player.global_position) > HIT_RANGE:
		return
	_hit_cd = HIT_COOLDOWN
	if arena_attack.is_valid():
		arena_attack.call(player, HIT_DAMAGE)
	elif player.has_method("take_damage"):
		player.take_damage(HIT_DAMAGE)


func _update_mood() -> void:
	if player == null:
		_chasing = false
		return
	if arena_speed > 0.0:
		_chasing = true
		return
	var dist := global_position.distance_to(player.global_position)
	if _chasing:
		_chasing = dist <= LOSE_RANGE
	else:
		_chasing = dist <= NOTICE_RANGE


func _pick_wander() -> void:
	var up := _movement_up()
	var raw := Vector3(randf() * 2.0 - 1.0, randf() * 2.0 - 1.0, randf() * 2.0 - 1.0)
	_wander_dir = raw - up * raw.dot(up)
	if _wander_dir.length() < 0.001:
		_wander_dir = up.cross(Vector3.RIGHT)
	_wander_dir = _wander_dir.normalized()
	_wander_t = 1.6 + randf() * 2.2
