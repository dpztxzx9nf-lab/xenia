extends "res://scripts/solo_arena_bot.gd"
## Objective-driven teammate/rival for the local team modes.
const BRAIN := preload("res://scripts/human_bot_brain.gd")
var humanized := false
var brain: BRAIN
var _scan_left:=0.0
var _motion_sprinting:=false
var _air_time:=0.0
var motion_steps:=0
var motion_landings:=0
var team := 0
var index := 0
var skin_id := "imani"
var skin_female := true
var route_points: Array[Vector3] = []
var route_edges: Array[Vector2i] = []
var goal := Vector3.ZERO
var objective_runner := false
var actors: Array[CharacterBody3D] = []
var damage_callback: Callable
var _waypoint := Vector3.ZERO
var _plan_in := 0.0
var _planned_goal := Vector3.INF
var _stuck := 0.0
var _avoid_in := 0.0
var _avoid_sign := 1.0
var _jump_in := 0.0
var _last_target: CharacterBody3D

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
	add_to_group("zombies") # Common player skin trace; match owns credit and teams.
	humanoid = Node3D.new()
	humanoid.set_script(HUMAN)
	add_child(humanoid)
	humanoid.setup(skin_female, true, skin_id, "")
	# A place in the world, or everything it plays would come from the middle of the map.
	_audio = Node3D.new()
	_audio.set_script(AUDIO)
	_audio.position = Vector3(0.0, 1.35, 0.0)
	if humanized:
		_audio.spatial=true
		_audio.spatial_movement=true
		humanoid.foot_contact.connect(_on_bot_foot_contact)
	add_child(_audio)
	_make_shot_fx()

func reset_for_round(at: Vector3, kind: String, difficulty: int) -> void:
	kind = Weapons.resolve(kind)
	super.reset_for_round(at, kind, difficulty)
	if kind != "" and Weapons.DEFS.has(kind):
		weapon_id = kind
		_gun = Weapons.spec(weapon_id)
		rounds_in_magazine = int(_gun["mag"])
		reserve_ammo = int(_gun["reserve"])
		humanoid.set_weapon(kind)
	goal = at
	objective_runner = false
	_waypoint = at
	_plan_in = 0.025 * _turn()
	_planned_goal = Vector3.INF
	_stuck = 0.0
	_avoid_in = 0.0
	_avoid_sign = 1.0 if index % 2 == 0 else -1.0
	_jump_in = 0.0
	_last_target = null
	if humanized:
		if brain==null:
			brain=BRAIN.new()
		brain.reset(index,at,randi())
		_scan_left=0.0
		target=null
	_motion_sprinting=false
	_air_time=0.0
	motion_steps=0
	motion_landings=0

func _team_of(body: CharacterBody3D) -> int:
	if body.has_meta("team"):
		return int(body.get_meta("team"))
	if body.has_method("_team_of"):
		return int(body.get("team"))
	return 0

func _alive(body: CharacterBody3D) -> bool:
	if not is_instance_valid(body):
		return false
	if body.has_method("take_hit"):
		return not bool(body.get("dead"))
	return not bool(body.get("dying"))

func _world_hit(from: Vector3, to: Vector3) -> Dictionary:
	var exclusions: Array[RID] = [get_rid()]
	for body in actors:
		if is_instance_valid(body) and body != self:
			exclusions.append(body.get_rid())
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1, exclusions)
	return get_world_3d().direct_space_state.intersect_ray(ray)

func _chest(body: CharacterBody3D) -> Vector3:
	if body.has_method("aim_center"):
		return body.call("aim_center")
	return body.global_position + Vector3.UP * (0.93 if bool(body.get("net_crouching")) else 1.29)

func _can_notice(from:Vector3,other:CharacterBody3D)->bool:
	if other==self or not _alive(other) or _team_of(other)==team:
		return false
	var offset:=_chest(other)-from
	if offset.length_squared()>900.0:
		return false
	var planar:=offset.slide(Vector3.UP)
	# A bot sees a forward field of view, not the whole arena.
	if planar.length_squared()>0.01 and (-global_basis.z).dot(planar.normalized())<0.30:
		return false
	return _world_hit(from,_chest(other)).is_empty()

func _find_visible(from: Vector3) -> CharacterBody3D:
	if humanized:
		if _can_notice(from,target):
			return target
		if _scan_left>0.0:
			return null
		_scan_left=0.12+0.025*float(posmod(index,4))
		var visible:CharacterBody3D=null
		var nearest:=INF
		for other in actors:
			if _can_notice(from,other):
				var distance:=from.distance_squared_to(_chest(other))
				if distance<nearest:
					nearest=distance
					visible=other
		return visible
	if _alive(target) and _team_of(target) != team and from.distance_squared_to(_chest(target)) < 900.0 and _world_hit(from, _chest(target)).is_empty():
		return target
	var best: CharacterBody3D = null
	var nearest := 900.0
	for other in actors:
		if other == self or not _alive(other) or _team_of(other) == team:
			continue
		var chest := _chest(other)
		var distance := from.distance_squared_to(chest)
		if distance < nearest and _world_hit(from, chest).is_empty():
			nearest = distance
			best = other
	return best

func _on_bot_foot_contact(left:bool)->void:
	if not humanized or not enabled or dead or not is_on_floor():
		return
	var pace:=get_real_velocity().slide(Vector3.UP).length()
	if pace>=0.55:
		motion_steps+=1
		_audio.play_footstep(left,pace,false,_motion_sprinting)


## Spreads the bots' re-planning over several frames. Both teams wait the same time on average:
## blue has bots 1 to 3 (1, 2, 3), orange 4 to 7 (0.5, 1.5, 2.5, 3.5).
func _turn() -> float:
	return float(posmod(index, 4)) + (0.5 if team == 1 else 0.0)


func _physics_process(delta: float) -> void:
	if dead or _gun.is_empty():
		return
	var eye := global_position + Vector3.UP * 1.49
	_scan_left=maxf(0.0,_scan_left-delta)
	var rival := _find_visible(eye) if enabled else null
	if humanized and enabled and brain!=null:
		target=rival
		var observed:Vector3=rival.global_position if is_instance_valid(rival) else Vector3.INF
		brain.tick(delta,global_position,-global_basis.z,observed,route_points,_level,_reload_left>0.0)
		goal=brain.goal
	# Flag runners traverse the route rather than getting drawn into every
	# midfield duel. They still defend themselves at close range.
	if objective_runner and global_position.distance_to(goal)>2.8 and is_instance_valid(rival) and eye.distance_to(_chest(rival))>4.5:
		rival=null
	var visible_target := is_instance_valid(rival)
	_visible_for = _visible_for + delta if visible_target and _last_target == rival else 0.0
	_last_target = rival
	var wish := Vector3.ZERO
	var jump := false
	if enabled and goal.is_finite():
		_plan_in -= delta
		_jump_in = maxf(0.0, _jump_in - delta)
		_avoid_in = maxf(0.0, _avoid_in - delta)
		var gap := _waypoint - global_position
		if _plan_in <= 0.0 or (_planned_goal != goal and goal.distance_squared_to(_planned_goal) > 9.0) or (_waypoint != goal and gap.slide(Vector3.UP).length_squared() < 0.52 and absf(gap.y) < 0.9):
			_waypoint = _choose_waypoint(global_position, goal)
			_planned_goal = goal
			_plan_in = 0.22 + _turn() * 0.014
			gap = _waypoint - global_position
		var planar_gap := gap.slide(Vector3.UP)
		if planar_gap.length_squared() > 0.25:
			wish = planar_gap.normalized()
		for ally in actors:
			if ally == self or not _alive(ally) or _team_of(ally) != team:
				continue
			var diff := global_position - ally.global_position
			var lateral := diff.slide(Vector3.UP)
			var d := lateral.length()
			if d < 1.36 and absf(diff.y) < 0.90:
				wish += (lateral / d if d > 0.01 else Vector3.RIGHT * _avoid_sign) * (1.36 - d) * 0.76
		if is_on_floor() and get_real_velocity().slide(Vector3.UP).length_squared() < 0.55 and planar_gap.length_squared() > 0.75:
			_stuck += delta
		else:
			_stuck = maxf(0.0, _stuck - delta * 2.0)
		if is_on_floor() and _jump_in <= 0.0 and _stuck > 0.30:
			var ahead := global_position + wish.normalized() * 0.83
			var low := _world_hit(global_position + Vector3.UP * 0.35, ahead + Vector3.UP * 0.35)
			var high := _world_hit(global_position + Vector3.UP * 1.74, ahead + Vector3.UP * 1.74)
			if not low.is_empty() and high.is_empty():
				jump = true
				_jump_in = 0.80
				_stuck = 0.0
			elif _stuck > 0.55:
				_avoid_in = 0.40
				_avoid_sign *= -1.0
				_jump_in = 0.40
				_stuck = 0.0
				_plan_in = 0.0
		if _avoid_in > 0.0:
			wish = wish.rotated(Vector3.UP, _avoid_sign * 0.74)

	var speed := (3.50 if visible_target else (7.20 if objective_runner else 5.30)) + float(_level) * 0.24
	if humanized and brain!=null:
		speed*=brain.pace()
		# Brief idle/looking motion and individual walking cadence, all within
		# the existing virtual movement and physics limits.
		if brain.state=="PAUSE":
			wish=Vector3.ZERO
		elif not visible_target:
			var remaining:=global_position.distance_to(goal)
			speed*=lerpf(0.42,1.0,smoothstep(0.7,2.8,remaining))
	var acceleration:=25.0 if is_on_floor() else 10.0
	if humanized and is_on_floor() and not visible_target:
		acceleration=19.0 if wish.length_squared()>0.1 else 23.0
	var planar := velocity.slide(Vector3.UP).move_toward(wish.limit_length(1.0) * speed, acceleration * delta)
	var radial := velocity.y
	if jump:
		radial = 7.6
	elif is_on_floor():
		radial = minf(radial, 0.0)
	else:
		radial -= 18.13 * delta
	velocity = planar + Vector3.UP * radial
	move_and_slide()
	if humanized:
		if not is_on_floor():
			_air_time+=delta
		else:
			if _air_time>=0.12 and radial < -3.0:
				motion_landings+=1
				_audio.play_landing(smoothstep(3.0,8.5,-radial))
			_air_time=0.0
	var stride := get_real_velocity().slide(Vector3.UP)
	var point := _chest(rival) if visible_target else eye - global_basis.z
	var direction := (point - global_position).slide(Vector3.UP) if visible_target else stride
	if humanized and brain!=null:
		if visible_target and _visible_for<REACTION[_level]*brain.reaction_scale()*0.44:
			direction=stride if stride.length_squared()>0.06 else -global_basis.z
		elif not visible_target and brain.state=="PAUSE":
			direction=brain.idle_direction()
	var yaw := 0.0
	if direction.length_squared() > 0.06:
		var prev := -global_basis.z
		yaw = prev.signed_angle_to(direction.normalized(), Vector3.UP)
		var turn_rate:=7.6 if humanized and not visible_target else 10.5
		Boot.face_direction(self, Vector3.UP, prev.rotated(Vector3.UP, clampf(yaw, -turn_rate * delta, turn_rate * delta)))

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
		elif rounds_in_magazine > 0 and visible_target and _shot_wait == 0.0 and _visible_for >= REACTION[_level]*(brain.reaction_scale() if humanized and brain!=null else 1.0) and absf(yaw) < 0.20:
			_fire_at(rival, point)
	var pitch := atan2(point.y - eye.y, maxf(direction.length(), 0.1)) if visible_target else 0.0
	var reload_fraction := 1.0 - _reload_left / float(_gun["reload"]) if _reload_left > 0.0 else -1.0
	var sprint := not visible_target and stride.length() > 5.2
	if humanized:
		_motion_sprinting=not visible_target and stride.length()>(4.85 if _motion_sprinting else 5.42)
		sprint=_motion_sprinting
	humanoid.set_sprint_style(false, visible_target and _reload_left <= 0.0)
	humanoid.set_player_stance(false, stride, true)
	humanoid.set_weapon_pose(reload_fraction, pitch)
	humanoid.animate(delta, stride.length(), sprint, is_on_floor(), false, true)

func _fire_at(rival: CharacterBody3D, point: Vector3) -> void:
	if not _alive(rival) or _team_of(rival) == team:
		return
	var muzzle: Vector3 = humanoid.muzzle_position()
	if not _world_hit(muzzle, point).is_empty():
		return
	var heading := (point - muzzle).normalized()
	var spread := AIM_NOISE[_level] + float(_gun["spread"])
	var tangent := heading.cross(Vector3.UP).normalized()
	var bitangent := tangent.cross(heading).normalized()
	var shot := (heading + tangent * randfn(0.0, spread * 0.56) + bitangent * randfn(0.0, spread * 0.46)).normalized()
	var ray_end := muzzle + shot * float(_gun["range"])
	var wall := _world_hit(muzzle, ray_end)
	if not wall.is_empty():
		ray_end = wall["position"]
	var end := ray_end
	var hit_body: CharacterBody3D = null
	var closest := INF
	var hit_zone := 0
	for body in actors:
		if body == self or not _alive(body):
			continue
		var model: Node3D = body.get("humanoid")
		if not is_instance_valid(model):
			continue
		var contact: Dictionary = model.intersect_skin(muzzle, ray_end)
		if contact.is_empty():
			continue
		var at: Vector3 = contact["position"]
		var distance := muzzle.distance_squared_to(at)
		if distance < closest:
			hit_body = body
			closest = distance
			end = at
			var head_y := 1.49 if body.has_method("aim_center") or not bool(body.get("net_crouching")) else 1.12
			hit_zone = 1 if at.y - body.global_position.y >= head_y else 0
	var enemy_hit := hit_body != null and _team_of(hit_body) != team
	if enemy_hit and damage_callback.is_valid():
		if hit_body.has_method("note_attacker"):
			hit_body.note_attacker(global_position)
		damage_callback.call(self, hit_body, float(_gun["damage"]) * damage_scale, hit_zone)
	elif hit_body == null and not wall.is_empty():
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
	fired.emit(enemy_hit)

func _direct(a: Vector3, b: Vector3, height_limit: float) -> bool:
	if absf(a.y - b.y) > height_limit:
		return false
	var flat := (b - a).slide(Vector3.UP)
	var length := flat.length()
	if length < 0.10:
		return true
	var side := Vector3.UP.cross(flat.normalized()) * 0.28
	for shift in [-side, Vector3.ZERO, side]:
		if not _world_hit(a + Vector3.UP * 0.90 + shift, b + Vector3.UP * 0.90 + shift).is_empty():
			return false
	# Avoid taking a direct segment over a gap even if the chest ray is clear.
	var samples := clampi(ceili(length / 1.8), 2, 16)
	for step in range(1, samples):
		var sample := a.lerp(b, float(step) / float(samples))
		if _world_hit(sample + Vector3.UP * 0.55, sample - Vector3.UP * 1.10).is_empty():
			return false
	return true

func _choose_waypoint(a: Vector3, b: Vector3) -> Vector3:
	if _direct(a, b, 0.86) or route_points.is_empty():
		return b
	var n := route_points.size()
	var costs: Array[float] = []
	var first: Array[int] = []
	var visited: Array[bool] = []
	costs.resize(n)
	first.resize(n)
	visited.resize(n)
	costs.fill(INF)
	first.fill(-1)
	visited.fill(false)
	var fallback := -1
	var nearest := INF
	for i in range(n):
		var offset := route_points[i] - a
		var cost := offset.length() + absf(offset.y) * 2.3
		if cost < nearest:
			nearest = cost
			fallback = i
		if cost <= 15.0 and _direct(a, route_points[i], 3.20):
			costs[i] = maxf(cost, 0.05)
			first[i] = i
	if not costs.any(func(value: float) -> bool: return value < INF) and fallback >= 0:
		costs[fallback] = nearest
		first[fallback] = fallback
	for step in range(n):
		var node := -1
		var low := INF
		for i in range(n):
			if not visited[i] and costs[i] < low:
				low = costs[i]
				node = i
		if node < 0:
			break
		visited[node] = true
		for edge in route_edges:
			var other := edge.y if edge.x == node else (edge.x if edge.y == node else -1)
			if other < 0 or other >= n or visited[other]:
				continue
			var edge_cost := route_points[node].distance_to(route_points[other])
			if costs[other] > low + edge_cost:
				costs[other] = low + edge_cost
				var initial := route_points[first[node]] - a
				first[other] = other if initial.slide(Vector3.UP).length_squared() < 0.57 and absf(initial.y) < 0.9 else first[node]
	var result := fallback
	var score := INF
	for i in range(n):
		if first[i] < 0:
			continue
		var end := route_points[i]
		var tail := end.distance_to(b) + absf(end.y - b.y) * 2.7
		var reachable := tail < 15.0 and _direct(end, b, 1.5)
		var candidate := costs[i] + tail * (1.0 if reachable else 2.25) + (0.0 if reachable else 18.0)
		if candidate < score:
			result = first[i]
			score = candidate
	if result < 0:
		return b
	var waypoint := route_points[result]
	var gap := waypoint - a
	if gap.slide(Vector3.UP).length_squared() < 0.32 and absf(gap.y) < 0.8:
		# Graph connects the ramp shelf; a moving goal may be a little off it.
		return b
	return waypoint



