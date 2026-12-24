extends CharacterBody3D

# Zombies: wander, notice the player when close, and chase. In zombie rounds they
# follow the arena's navigation mesh instead of walking in a straight line.

signal swung

const FX := preload("res://scripts/combat_fx.gd")
const Melee := preload("res://scripts/melee.gd")
const Humanoid := preload("res://scripts/zombie_human.gd")
enum Kind { WALKER, RUNNER, BRUTE, BOSS }
enum Zone { BODY, HEAD, LEGS, MELEE, BLAST }

const WANDER_SPEED := 1.15
const CHASE_SPEED := 2.15
const CRAWL_SPEED := 1.05
const NOTICE_RANGE := 11.0
const LOSE_RANGE := 16.0
const GRAVITY := 9.8 * 1.85
const ACCEL := 18.0
const MAX_HEALTH := 3.0
const HIT_RANGE := 1.55
const HIT_REACH := 2.0
const HIT_HEIGHT := 2.1
# Each kind strikes in its own way. A runner springs from further out and covers the gap
# while it swings. The heavy kinds raise their fists long enough for a player to get clear.
const STRIKE_RANGE := {Kind.WALKER: HIT_RANGE, Kind.RUNNER: 2.9, Kind.BRUTE: 1.75, Kind.BOSS: 1.75}
const HIT_COOLDOWN := {Kind.WALKER: 1.05, Kind.RUNNER: 1.25, Kind.BRUTE: 2.1, Kind.BOSS: 1.9}
const LUNGE_SPEED := 7.4
const LUNGE_STARTS := 0.20  # Seconds before the blow lands that the runner leaves the ground.
const SLAM_RADIUS := 2.7
const SLAM_SHOVE := 7.0
const PATH_EVERY := 0.35
const CORPSE_TIME := 5.0
const DAMAGE := {Kind.WALKER: 12.0, Kind.RUNNER: 10.0, Kind.BRUTE: 24.0, Kind.BOSS: 34.0}
# Each body is modelled at its real height and never scaled: the women are 1.68 m and
# 1.70 m, the shambler 1.76 m, the runner 1.77 m, the office worker 1.80 m, the brute
# 1.90 m and the boss 1.94 m with the helmet. These are the sizes of what can be hit and
# bumped into, against a person of 1.8 m.
const BUILD := {
	Kind.WALKER: Vector3.ONE, Kind.RUNNER: Vector3(0.97, 1.0, 0.97),
	Kind.BRUTE: Vector3(1.14, 1.06, 1.14), Kind.BOSS: Vector3(1.16, 1.08, 1.16),
}
# Who may turn up as each kind. Anyone in the crowd can shamble or run. The two orders are
# offset, so zombies that spawn one after another are never the same person.
const LOOKS := {
	Kind.WALKER: [Humanoid.Look.SHAMBLER, Humanoid.Look.WOMAN, Humanoid.Look.OFFICE, Humanoid.Look.JOGGER],
	Kind.RUNNER: [Humanoid.Look.OFFICE, Humanoid.Look.JOGGER, Humanoid.Look.RUNNER, Humanoid.Look.WOMAN],
	Kind.BRUTE: [Humanoid.Look.BRUTE], Kind.BOSS: [Humanoid.Look.BOSS],
}

var player: Node3D
var kind := Kind.WALKER
var arena_speed := 0.0
# Open world: how fast this one runs, how far it sees, and the area it wanders in.
var chase_speed := CHASE_SPEED
var notice_range := NOTICE_RANGE
var lose_range := LOSE_RANGE
var home := Vector3.ZERO
var home_range := 0.0
var arena_id := -1
var replica := false
var arena_attack: Callable
var nav_map := RID()
var nav_area := Rect2()  # Where the navigation mesh reaches. Empty means everywhere.
var target_position := Vector3.ZERO
var target_yaw := 0.0
var target_speed := 0.0
var humanoid: Node3D
var health := MAX_HEALTH
var full_health := MAX_HEALTH
var dead := false
var crawling := false
var hit_from := Vector3.ZERO
## The weapon that landed the last hit. Hand weapons shove and stop harder than bullets do.
var hit_by := ""
var _stunned := 0.0
var died_hard := false
var _enter_from := Vector3.ZERO
var _enter_left := 0.0
var _leg_damage := 0.0
var _wander_dir := Vector3.FORWARD
var _wander_t := 0.0
var _chasing := false
var _hit_cd := 0.0
var _swing_in := -1.0
var _die_t := 0.0
var _flinch_t := 0.0
var _path := PackedVector3Array()
var _path_at := 0
var _path_t := 0.0
var _corpse_velocity := Vector3.ZERO
var _corpse_spin := 0.0
var _corpse_floor := 0.0
var _stained := false
var _groan_wait := 0.0
var _aggro_wait := 0.0
var _was_chasing := false


## Which body a zombie wears. It follows from the shared number alone.
static func look_for(which: int, number: int) -> int:
	var crowd: Array = LOOKS[which]
	return crowd[posmod(number, crowd.size())]


func _movement_up() -> Vector3:
	return Vector3.UP if arena_id >= 0 else Boot.surface_up(global_position)


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32 if kind < Kind.BRUTE else 0.37
	capsule.height = 1.8 * BUILD[kind].y
	shape.shape = capsule
	shape.position = Vector3(0.0, capsule.height * 0.5, 0.0)
	add_child(shape)

	humanoid = Node3D.new()
	humanoid.set_script(Humanoid)
	add_child(humanoid)
	# The arena number is shared online, so everyone sees the same person in the same clothes.
	var number := arena_id if arena_id >= 0 else int(get_instance_id() % 9973)
	humanoid.setup(look_for(kind, number), number, arena_id >= 0, kind)
	humanoid.slammed.connect(_on_slam)
	humanoid.stomped.connect(_on_stomp)

	floor_snap_length = 0.35
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = _movement_up()
	Boot.align_to_up(self, up_direction)
	add_to_group("zombies")
	_pick_wander()
	_groan_wait = randf_range(1.2, 4.8)
	_path_t = randf() * PATH_EVERY
	if arena_id >= 0:
		collision_layer = 2 if not replica else 0
		collision_mask = 1 if not replica else 0
	if crawling:
		set_crawling()


## Walk in from this far away, drawn only, so arena zombies step out of the dark.
func enter_from(offset: Vector3) -> void:
	_enter_from = offset
	_enter_left = 1.0 if offset != Vector3.ZERO else 0.0


func _tick_entrance(delta: float) -> void:
	if _enter_left <= 0.0:
		return
	_enter_left = maxf(0.0, _enter_left - delta / 0.8)
	humanoid.position = global_basis.inverse() * _enter_from * _enter_left


func set_crawling() -> void:
	crawling = true
	if humanoid:
		humanoid.crawling = true


## Middle of the body, used for aiming.
func aim_center() -> Vector3:
	return global_position + _movement_up() * (0.28 if crawling else 1.0 * BUILD[kind].y)


## Which part a shot along this line touches, or -1 for a miss.
func zone_on_ray(from: Vector3, dir: Vector3, radius: float) -> int:
	var head: Vector3 = humanoid.head_position()
	var to_head := head - from
	if (to_head - dir * to_head.dot(dir)).length() <= 0.17 * BUILD[kind].x + radius * 0.06:
		return Zone.HEAD
	var up := _movement_up()
	var low := global_position
	var high := head
	if crawling:
		low = global_position + global_basis.z * 1.0 + up * 0.2
	else:
		low += up * 0.12
		high = global_position + up * 1.45 * BUILD[kind].y
	# Closest approach between the shot and the line through the body.
	var span := high - low
	var gap := from - low
	var across := span.dot(dir)
	var size := span.length_squared() - across * across
	var t := 0.5 if size < 0.0001 else clampf((span.dot(gap) - across * dir.dot(gap)) / size, 0.0, 1.0)
	var spot := low + span * t
	var to_spot := spot - from
	if (to_spot - dir * to_spot.dot(dir)).length() > radius * 0.58 * BUILD[kind].x:
		return -1
	return Zone.LEGS if not crawling and t < 0.40 else Zone.BODY


func take_hit(amount: float, zone: int = Zone.BODY) -> bool:
	if dead:
		return false
	health -= amount
	if health <= 0.0:
		_die(zone, health <= -0.45 * amount or zone == Zone.BLAST)
		return true
	if not crawling and kind < Kind.BRUTE and (zone == Zone.LEGS or zone == Zone.BLAST):
		_leg_damage += amount
		if zone == Zone.BLAST or _leg_damage >= full_health * 0.45:
			set_crawling()
	_flinch(zone)
	return false


## Blood and a stagger. Also used by guests, who learn the real damage from the host.
func show_hit(zone: int) -> void:
	var up := _movement_up()
	var away := _away()
	var at: Vector3 = humanoid.head_position() if zone == Zone.HEAD else aim_center()
	if zone == Zone.LEGS:
		at = global_position + up * 0.45
	FX.blood(get_parent(), at - away * 0.18, (away * -0.5 + up * 0.35), 12 if zone == Zone.HEAD else 7)
	WorldSfx.play_impact("headshot" if zone == Zone.HEAD else "flesh", at)
	humanoid.react_hit(zone == Zone.HEAD, away, 1.5 if zone == Zone.MELEE or zone == Zone.BLAST else 1.0)


func _away() -> Vector3:
	var up := _movement_up()
	var from := hit_from
	if from == Vector3.ZERO:
		from = player.global_position if player else global_position + global_basis.z
	var away := (global_position - from).slide(up)
	return away.normalized() if away.length() > 0.001 else global_basis.z


func _flinch(zone: int) -> void:
	_flinch_t = 0.24
	show_hit(zone)
	var blow := _blow(zone)
	if not blow.is_empty():
		_take_blow(blow)
		return
	# Heavy zombies push through gunfire.
	velocity += _away() * (3.0 if kind < Kind.BRUTE else 0.5)


# Hand weapons each shove and stop by their own amount.
func _take_blow(blow: Dictionary) -> void:
	var size := 1.0 if kind < Kind.BRUTE else 0.3
	var stop := float(blow["stagger"]) * size
	velocity += _away() * float(blow["knock"]) * size
	_stunned = maxf(_stunned, stop)
	# A blow lands before their own does.
	if size == 1.0 or float(blow["stagger"]) >= 0.8:
		_swing_in = -1.0
		_hit_cd = maxf(_hit_cd, _stunned)


# How hard the hand weapon that landed this hit shoves, or nothing for anything else.
func _blow(zone: int) -> Dictionary:
	return Melee.of(hit_by) if zone == Zone.MELEE or zone == Zone.HEAD else {}


## style is the hit zone that killed it. Hard hits throw the body and can take the head.
func _die(zone: int = Zone.BODY, hard: bool = false) -> void:
	if dead:
		return
	dead = true
	died_hard = hard
	_chasing = false
	remove_from_group("zombies")
	collision_layer = 0
	collision_mask = 0
	_die_t = CORPSE_TIME
	var up := _movement_up()
	var away := _away()
	var push := 1.5
	var lift := 0.0
	if zone == Zone.BLAST:
		push = 6.0
		lift = 5.2
		_corpse_spin = randf_range(4.5, 7.0) * (1.0 if randf() < 0.5 else -1.0)
	elif hard:
		push = 3.6
		lift = 1.4
	else:
		push = maxf(push, 0.8 + 0.55 * float(_blow(zone).get("knock", 0.0)))
	if kind >= Kind.BRUTE:
		push *= 0.5
		lift *= 0.5
		_corpse_spin = 0.0
	_corpse_velocity = away * push + up * lift
	_corpse_floor = global_position.dot(up)
	if arena_id >= 0:
		var down := PhysicsRayQueryParameters3D.create(global_position + up * 0.4, global_position - up * 5.0, 1)
		var ground := get_world_3d().direct_space_state.intersect_ray(down)
		if not ground.is_empty():
			_corpse_floor = ground["position"].dot(up)
	var head: Vector3 = humanoid.head_position()
	if zone == Zone.HEAD:
		FX.blood(get_parent(), head, away + up * 0.7, 34 if hard else 18, 4.4)
		if hard:
			humanoid.lose_head()
	else:
		FX.blood(get_parent(), aim_center(), away + up * 0.4, 24 if hard else 12, 3.6)
	velocity = Vector3.ZERO
	humanoid.position = Vector3.ZERO
	humanoid.rotation.x = 0.0
	humanoid.die(away)
	WorldSfx.play_impact("headshot" if zone == Zone.HEAD else "flesh", aim_center())
	WorldSfx.zombie_death(global_position + up * 1.1)


func _tick_corpse(delta: float) -> void:
	_die_t -= delta
	var up := _movement_up()
	var height := global_position.dot(up) - _corpse_floor
	var flying := height > 0.01 or _corpse_velocity.dot(up) > 0.0
	if flying:
		_corpse_velocity -= up * GRAVITY * delta
		humanoid.rotation.y += _corpse_spin * delta
	else:
		_corpse_velocity = _corpse_velocity.slide(up).move_toward(Vector3.ZERO, 9.0 * delta)
	var step := _corpse_velocity * delta
	if arena_id >= 0 and step.slide(up).length() > 0.001:
		# Bodies stop at walls rather than sliding through them.
		var chest := global_position + up * 0.5
		var ahead := PhysicsRayQueryParameters3D.create(chest, chest + step.slide(up).normalized() * 0.55, 1)
		if not get_world_3d().direct_space_state.intersect_ray(ahead).is_empty():
			_corpse_velocity = up * _corpse_velocity.dot(up)
			step = _corpse_velocity * delta
	global_position += step
	height = global_position.dot(up) - _corpse_floor
	if height < 0.0:
		global_position -= up * height
		height = 0.0
	if not _stained and height < 0.02 and _corpse_velocity.length() < 0.6 and _die_t < CORPSE_TIME - 0.7:
		_stained = true
		if kind >= Kind.BRUTE:
			FX.dust(get_parent(), global_position, 0.9)
			WorldSfx.play_3d("impact_dirt", global_position, -6.0, 40.0, 8.0)
		FX.stain(get_parent(), aim_center() - up * (aim_center() - global_position).dot(up), randf_range(0.34, 0.5) * BUILD[kind].x, _die_t)
	if _die_t < 1.0:
		humanoid.position.y -= delta * 0.5
	if _die_t <= 0.0:
		queue_free()


func _physics_process(delta: float) -> void:
	if dead:
		_tick_corpse(delta)
		return
	_tick_entrance(delta)
	if replica:
		global_position = global_position.lerp(target_position, 1.0 - exp(-14.0 * delta))
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-14.0 * delta))
		humanoid.animate(delta, target_speed, kind == Kind.RUNNER or target_speed > 4.2, true)
		_tick_voice(delta, target_speed)
		return
	_hit_cd = maxf(_hit_cd - delta, 0.0)
	_flinch_t = maxf(_flinch_t - delta, 0.0)
	_stunned = maxf(_stunned - delta, 0.0)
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
		wish = (_next_waypoint(delta) - global_position).slide(up)
		speed = arena_speed if arena_speed > 0.0 else chase_speed
		if crawling:
			speed = minf(speed, CRAWL_SPEED + (0.6 if kind == Kind.RUNNER else 0.0))
		if _swing_in >= 0.0:
			# Heavy kinds plant their feet for the slam.
			speed *= 0.35 if kind < Kind.BRUTE else 0.0
			if _lunging():
				speed = LUNGE_SPEED
		if (player.global_position - global_position).slide(up).length() < 0.75:
			speed = 0.0
	else:
		wish = _wander_dir.slide(up)
	if _stunned > 0.0:
		speed = 0.0
	wish = wish.normalized() if wish.length() > 0.001 else Vector3.ZERO
	if arena_id >= 0 and (_chasing or home_range <= 0.0):
		wish = (wish + _spacing(up) * 0.9).limit_length(1.0)

	tangent = tangent.move_toward(wish * speed, ACCEL * (4.0 if _lunging() else 1.0) * delta)
	velocity = tangent + up * radial
	move_and_slide()

	up = _movement_up()
	var planar := velocity - up * velocity.dot(up)
	if _swing_in >= 0.0 and player:
		Boot.face_direction(self, up, player.global_position - global_position)
	elif planar.length() > 0.15:
		Boot.face_direction(self, up, planar)
	else:
		Boot.align_to_up(self, up)
	var pace := get_real_velocity().slide(up).length() if arena_id >= 0 else planar.length()
	humanoid.animate(delta, pace, kind == Kind.RUNNER or pace > 4.2, is_on_floor())
	_tick_voice(delta, pace)
	_try_hit_player(delta)


func _next_waypoint(delta: float) -> Vector3:
	if not nav_map.is_valid() or not (_on_nav(global_position) and _on_nav(player.global_position)):
		return player.global_position
	_path_t -= delta
	if _path_t <= 0.0 or _path_at >= _path.size():
		_path_t = PATH_EVERY + randf() * 0.1
		_path = NavigationServer3D.map_get_path(nav_map, global_position, player.global_position, true)
		_path_at = 1
	while _path_at < _path.size() - 1 and (_path[_path_at] - global_position).slide(Vector3.UP).length() < 0.35:
		_path_at += 1
	if _path_at >= _path.size():
		return player.global_position
	return _path[_path_at]


func _on_nav(at: Vector3) -> bool:
	return not nav_area.has_area() or nav_area.has_point(Vector2(at.x, at.z))


# Keep the horde from walking inside each other.
func _spacing(up: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for other in get_tree().get_nodes_in_group("zombies"):
		if other == self:
			continue
		var gap: Vector3 = (global_position - other.global_position)
		if gap.length_squared() > 0.72:
			continue
		gap = gap.slide(up)
		var dist := maxf(gap.length(), 0.05)
		push += gap / dist * (1.0 - dist / 0.85)
	return push


func _can_reach(reach: float) -> bool:
	var up := _movement_up()
	var gap := player.global_position - global_position
	if absf(gap.dot(up)) > HIT_HEIGHT:
		return false
	return gap.slide(up).length() <= reach * (1.0 if kind < Kind.BRUTE else 1.25)


func _lunging() -> bool:
	return kind == Kind.RUNNER and not crawling and _swing_in >= 0.0 and _swing_in < LUNGE_STARTS


func _try_hit_player(delta: float) -> void:
	if player == null:
		_swing_in = -1.0
		return
	if _swing_in >= 0.0:
		_swing_in -= delta
		if _swing_in < 0.0 and _can_reach(HIT_REACH) and _clear_reach():
			if arena_attack.is_valid():
				arena_attack.call(player, DAMAGE[kind])
			elif player.has_method("take_damage"):
				player.take_damage(DAMAGE[kind])
		return
	if _hit_cd > 0.0 or not _can_reach(STRIKE_RANGE[kind] if not crawling else HIT_RANGE):
		return
	if not arena_attack.is_valid() and player.get("health") != null and float(player.health) <= 0.0:
		return
	_hit_cd = HIT_COOLDOWN[kind]
	_swing_in = Humanoid.ATTACK_LANDS[kind]
	humanoid.attack()
	_play_aggro()
	swung.emit()


## The fists of a slam reach the ground. Every game shows this for itself, and each one
## only ever moves its own player, so nothing about it has to be sent.
func _on_slam() -> void:
	if dead:
		return
	var up := _movement_up()
	var at: Vector3 = global_position - global_basis.z * 0.85 * BUILD[kind].x
	FX.slam(get_parent(), at + up * 0.03, SLAM_RADIUS)
	WorldSfx.play_3d("impact_dirt", at, 0.0, 48.0, 10.0)
	WorldSfx.play_3d("melee_swing_heavy", at, -8.0, 30.0, 8.0)
	var host := get_parent()
	var me: Variant = host.get("player") if host else null
	if not is_instance_valid(me) or not me is Node3D or not me.has_method("shove"):
		return
	var gap: Vector3 = me.global_position - at
	if absf(gap.dot(up)) > 1.4:
		return
	var near := 1.0 - gap.slide(up).length() / SLAM_RADIUS
	if near > 0.0 and _open_to(me):
		var out: Vector3 = (me.global_position - global_position).slide(up).normalized()
		me.shove((out * SLAM_SHOVE + up * 2.6) * lerpf(0.6, 1.0, near))


func _on_stomp() -> void:
	if not dead:
		FX.dust(get_parent(), global_position, 0.35)
		WorldSfx.play_3d("step_dirt", global_position, -5.0, 26.0, 7.0)


# Nothing solid stands between the slam and this body.
func _open_to(body: Node3D) -> bool:
	var up := _movement_up()
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 0.9, body.global_position + up * 0.9, 1)
	query.exclude = [get_rid(), body.get_rid()] if body is CollisionObject3D else [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _clear_reach() -> bool:
	if arena_id < 0:
		return true
	var up := _movement_up()
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 1.5, player.global_position + up * 1.5, 1)
	if player is CollisionObject3D:
		query.exclude = [player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _update_mood() -> void:
	if player == null:
		_chasing = false
		return
	if arena_speed > 0.0:
		_chasing = true
		return
	var dist := global_position.distance_to(player.global_position)
	if _chasing:
		_chasing = dist <= lose_range
	else:
		_chasing = dist <= notice_range


## Shot from afar: go after whoever did it.
func provoke(by: Node3D) -> void:
	player = by
	if not dead and global_position.distance_to(by.global_position) <= lose_range:
		if not _chasing:
			_play_aggro()
		_chasing = true


func _tick_voice(delta: float, pace: float) -> void:
	_groan_wait = maxf(_groan_wait - delta, 0.0)
	_aggro_wait = maxf(_aggro_wait - delta, 0.0)
	if _chasing and not _was_chasing and arena_speed <= 0.0:
		_play_aggro()
	_was_chasing = _chasing
	if dead or pace < 0.2 or _groan_wait > 0.0:
		return
	if WorldSfx.zombie_groan(global_position + _movement_up() * 1.35):
		_groan_wait = randf_range(3.4, 7.2) if _chasing else randf_range(4.6, 9.0)
	else:
		_groan_wait = randf_range(0.35, 0.9)


func _play_aggro() -> void:
	if dead or _aggro_wait > 0.0:
		return
	_aggro_wait = 1.6
	WorldSfx.zombie_aggro(global_position + _movement_up() * 1.4)


func _pick_wander() -> void:
	var up := _movement_up()
	var raw := Vector3(randf() * 2.0 - 1.0, randf() * 2.0 - 1.0, randf() * 2.0 - 1.0)
	_wander_dir = raw - up * raw.dot(up)
	if _wander_dir.length() < 0.001:
		_wander_dir = up.cross(Vector3.RIGHT)
	_wander_dir = _wander_dir.normalized()
	if home_range > 0.0 and global_position.distance_to(home) > home_range:
		# Roughly homewards, so nobody walks into the same obstacle forever.
		_wander_dir = (home - global_position).slide(up).normalized().rotated(up, randf_range(-1.4, 1.4))
	_wander_t = 1.6 + randf() * 2.2
