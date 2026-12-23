extends CharacterBody3D
## Local movement-only Crown Chase rival; the round owns the crown and tags.
const HUMAN := preload("res://scripts/mockup_human.gd")
const CHASE_SPEED: Array[float] = [5.30, 6.75, 7.30, 7.70]
const EVADE_SPEED: Array[float] = [5.80, 7.20, 7.65, 7.80]
const PLAN_PERIOD: Array[float] = [0.39, 0.25, 0.19, 0.15]
var humanoid: Node3D
var route_points: Array[Vector3] = []
var route_edges: Array[Vector2i] = []
var goal := Vector3.ZERO
var evading := false
var enabled := false
var index := 0
var difficulty := 1
var skin_id := "imani"
var skin_female := true
var _waypoint := Vector3.ZERO
var _planned_goal := Vector3.INF
var _plan_in := 0.0
var _stuck := 0.0
var _jump_in := 0.0
var _avoid_in := 0.0
var _avoid_sign := 1.0

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 # World only; never crowd-block a racer.
	floor_snap_length = 0.40
	safe_margin = 0.012
	floor_max_angle = deg_to_rad(53)
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.30
	capsule.height = 1.78
	var body := CollisionShape3D.new()
	body.position.y = capsule.height * 0.5
	body.shape = capsule
	add_child(body)
	humanoid = Node3D.new()
	humanoid.set_script(HUMAN)
	add_child(humanoid)
	humanoid.setup(skin_female, true, skin_id, "")
	humanoid.set_weapon("")

func reset_for_round(at: Vector3, skill: int) -> void:
	global_position = at
	if has_meta("pillar_traverse_until"):
		remove_meta("pillar_traverse_until")
	goal = at
	_waypoint = at
	_planned_goal = Vector3.INF
	evading = false
	enabled = false
	difficulty = clampi(skill, 0, CHASE_SPEED.size() - 1)
	velocity = Vector3.ZERO
	_plan_in = float(index % 8) * 0.027
	_stuck = 0.0
	_jump_in = 0.0
	_avoid_in = 0.0
	_avoid_sign = 1.0 if index % 2 == 0 else -1.0

func _physics_process(delta: float) -> void:
	if int(get_meta("pillar_traverse_until", 0)) > Time.get_ticks_msec():
		return
	var wish := Vector3.ZERO
	var jump := false
	if enabled and goal.is_finite():
		_plan_in -= delta
		_jump_in = maxf(0.0, _jump_in - delta)
		_avoid_in = maxf(0.0, _avoid_in - delta)
		var to_waypoint := _waypoint - global_position
		if _plan_in <= 0.0 or (_planned_goal != goal and goal.distance_squared_to(_planned_goal) > 9.0) or (_waypoint != goal and to_waypoint.slide(Vector3.UP).length_squared() < 0.52 and absf(to_waypoint.y) < 0.9):
			_waypoint = _choose_waypoint(global_position, goal)
			_planned_goal = goal
			_plan_in = PLAN_PERIOD[difficulty] + float(index % 4) * 0.015
			to_waypoint = _waypoint - global_position
		var planar_gap := to_waypoint.slide(Vector3.UP)
		if planar_gap.length_squared() > 0.075:
			wish = planar_gap.normalized()
			if is_on_floor() and get_real_velocity().slide(Vector3.UP).length_squared() < 0.65 and planar_gap.length_squared() > 0.35:
				_stuck += delta
			else:
				_stuck = maxf(0.0, _stuck - delta * 2.0)
			if is_on_floor() and _jump_in <= 0.0 and _stuck > 0.24:
				var ahead := global_position + wish * 0.85
				var low := _query(global_position + Vector3.UP * 0.35, ahead + Vector3.UP * 0.35)
				var high := _query(global_position + Vector3.UP * 1.76, ahead + Vector3.UP * 1.76)
				if not low.is_empty() and high.is_empty():
					jump = true
					_jump_in = 0.85
					_stuck = 0.0
				elif _stuck > 0.55:
					_avoid_in = 0.40
					_avoid_sign *= -1.0
					_jump_in = 0.42
					_stuck = 0.0
					_plan_in = 0.0
			if _avoid_in > 0.0:
				wish = wish.rotated(Vector3.UP, _avoid_sign * 0.78)
	var speed := EVADE_SPEED[difficulty] if evading else CHASE_SPEED[difficulty]
	var planar := velocity.slide(Vector3.UP).move_toward(wish * speed, (27.0 if is_on_floor() else 9.0) * delta)
	var radial := velocity.y
	if jump:
		radial = 7.6
	elif is_on_floor():
		radial = minf(0.0, radial)
	else:
		radial -= 18.13 * delta
	velocity = planar + Vector3.UP * radial
	move_and_slide()
	# Move-and-slide is authoritative: animate only actual travel.
	var travel := get_real_velocity().slide(Vector3.UP)
	if travel.length_squared() > 0.12:
		var facing := -global_basis.z
		var yaw := facing.signed_angle_to(travel.normalized(), Vector3.UP)
		Boot.face_direction(self, Vector3.UP, facing.rotated(Vector3.UP, clampf(yaw, -12.0 * delta, 12.0 * delta)))
	humanoid.set_player_stance(false, travel, true)
	humanoid.animate(delta, travel.length(), travel.length() > 5.3, is_on_floor(), false, false)

func _query(a: Vector3, b: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(a, b, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray)

func _direct(a: Vector3, b: Vector3, height_limit: float) -> bool:
	if absf(a.y - b.y) > height_limit:
		return false
	var flat := (b - a).slide(Vector3.UP)
	var length := flat.length()
	if length < 0.10:
		return true
	var side := Vector3.UP.cross(flat.normalized()) * 0.28
	for shift in [-side, Vector3.ZERO, side]:
		if not _query(a + Vector3.UP * 0.90 + shift, b + Vector3.UP * 0.90 + shift).is_empty():
			return false
	# Avoid taking a direct segment over a gap even if the chest ray is clear.
	var samples := clampi(ceili(length / 1.8), 2, 16)
	for step in range(1, samples):
		var sample := a.lerp(b, float(step) / float(samples))
		if _query(sample + Vector3.UP * 0.55, sample - Vector3.UP * 1.10).is_empty():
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


