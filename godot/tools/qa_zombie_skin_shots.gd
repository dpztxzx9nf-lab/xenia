extends Node3D
## Where a shot meets a zombie: as exact as working out its whole body, and much quicker.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_zombie_skin_shots.tscn

const Zombie := preload("res://scripts/zombie.gd")
const SHOTS := 12
const ROUNDS := 10

var passed := 0
var failed := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	passed += int(good)
	failed += int(not good)
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func _ready() -> void:
	seed(4)
	var ground := StaticBody3D.new()
	var hull := CollisionShape3D.new()
	hull.shape = WorldBoundaryShape3D.new()
	ground.add_child(hull)
	add_child(ground)
	var all: Array[Node3D] = []
	for i in 6:
		var one := CharacterBody3D.new()
		one.set_script(Zombie)
		one.arena_id = 900 + i
		one.kind = [0, 1, 2, 0, 1, 0][i]
		one.crawling = i == 3
		one.position = Vector3(i * 4.0, 0, 0)
		one.target_position = one.position
		one.home_range = 0.01
		add_child(one)
		all.append(one)
	for i in 30:
		await get_tree().physics_frame
	for one in all:  # The mesh is cut up the first time.
		one.humanoid._shot_surface.intersect(one.global_position + Vector3(0, 1, 3), one.global_position + Vector3(0, 1, -3))
	var hits := 0
	var wrong := 0
	var furthest := 0.0
	var outside := 0
	var whole_ms := 0.0
	var ms := 0.0
	for round in ROUNDS:
		for one in all:
			await get_tree().process_frame
			var skin: RefCounted = one.humanoid._shot_surface
			skin.ends = Vector4(1.3, 9.0, 9.0, 0.8) if round % 4 == 3 else Vector4.ONE * 9.0
			var from: Vector3 = one.global_position + Vector3(0, 1.5, 0) + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.8, 60.0)
			var shots: Array[Vector3] = []
			for shot in SHOTS:
				shots.append(from + (one.humanoid.chest_position() + Vector3(randf_range(-0.3, 0.3), randf_range(-0.9, 0.5), randf_range(-0.3, 0.3)) - from) * 1.6)
			var began := Time.get_ticks_usec()
			var got: Array = shots.map(func(to: Vector3) -> Dictionary: return skin.intersect(from, to))
			ms += (Time.get_ticks_usec() - began) / 1000.0
			began = Time.get_ticks_usec()
			var body := _whole(skin)
			outside += body["outside"]
			for shot in SHOTS:
				var best := _nearest(skin, body["corners"], from, shots[shot])
				var here := INF if got[shot].is_empty() else from.distance_to(got[shot]["position"])
				hits += int(best < INF)
				if (best == INF) != (here == INF):
					wrong += 1
				elif best < INF:
					furthest = maxf(furthest, absf(best - here))
					wrong += int(absf(best - here) > 0.002)
			whole_ms += (Time.get_ticks_usec() - began) / 1000.0
	ok("enough of the shots meet a body", hits > ROUNDS * all.size() * SHOTS / 4, hits)
	ok("they meet it where the whole body does", wrong == 0, "%d wrong, at most %.4f m" % [wrong, furthest])
	ok("no part of it is outside what is looked at", outside == 0, outside)
	await _check_outline()
	ok("and it is much quicker", ms < whole_ms / 8.0, "%.2f ms a shot against %.2f" % [ms / ROUNDS / all.size() / SHOTS, whole_ms / ROUNDS / all.size() / SHOTS])
	print("ZOMBIE SKIN: %d passed, %d failed, %d checks" % [passed, failed, passed + failed])
	get_tree().quit(1 if failed > 0 or passed == 0 else 0)


## Every kind of body, standing, striking and crawling: all its skin is near the lines through its limbs.
func _check_outline() -> void:
	var bodies: Array[Node3D] = []
	for look in Zombie.Humanoid.Look.size():
		var body := Node3D.new()
		body.set_script(Zombie.Humanoid)
		body.position = Vector3(look * 3.0, 0, 20)
		add_child(body)
		body.setup(look, look * 31 + 5, true)
		bodies.append(body)
	var most := 0.0
	for pose in 3:
		for body in bodies:
			if pose == 1:
				body.attack()
			elif pose == 2:
				body.crawling = true
				body._crawl = 1.0
		for i in 15:
			await get_tree().process_frame
		for body in bodies:
			var skin: RefCounted = body._shot_surface
			var at := body.global_position
			skin.intersect(at + Vector3(0, 0.6, 3), at + Vector3(0, 0.6, -3))
			skin._near_limbs(at, at)
			skin._follow_pose()
			for group: Dictionary in skin._groups:
				for patch: Dictionary in group["patches"]:
					# One point in six is enough, a patch is small.
					var posed: PackedVector3Array = skin._pose(patch)
					for i in range(0, posed.size(), 6):
						var near := INF
						for k in range(0, skin._lines.size(), 2):
							near = minf(near, posed[i].distance_squared_to(Geometry3D.get_closest_point_to_segment(posed[i], skin._lines[k], skin._lines[k + 1])))
						most = maxf(most, sqrt(near))
	ok("all of every body is near its limbs", most > 0.1 and most < skin_limit() - 0.03, "at most %.3f m of %.2f" % [most, skin_limit()])


func skin_limit() -> float:
	return preload("res://scripts/zombie_shot_surface.gd").AROUND


## Every triangle of the body as it stands now, and how many corners are outside the ball of their patch.
func _whole(skin: RefCounted) -> Dictionary:
	var corners := PackedVector3Array()
	var outside := 0
	skin._follow_pose()
	for g in skin._groups.size():
		for n in skin._groups[g]["patches"].size():
			var patch: Dictionary = skin._groups[g]["patches"][n]
			var ball: Vector4 = skin._ball_of(g * 1000 + n, patch)
			var posed: PackedVector3Array = skin._pose(patch)
			for i in posed.size():
				outside += int(posed[i].distance_to(Vector3(ball.x, ball.y, ball.z)) > ball.w)
				if i % 3 == 0 and skin._is_gone(skin._along(patch, i, Vector3.ONE / 3.0)):
					posed[i] = Vector3.INF
			corners.append_array(posed)
	return {"corners": corners, "outside": outside}


func _nearest(skin: RefCounted, corners: PackedVector3Array, from: Vector3, to: Vector3) -> float:
	var inverse: Transform3D = skin._part.global_transform.affine_inverse()
	var a := inverse * from
	var b := inverse * to
	var best := INF
	for i in range(0, corners.size(), 3):
		if not corners[i].is_finite():
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(a, a.direction_to(b) * 100.0, corners[i], corners[i + 1], corners[i + 2])
		if hit != null and a.distance_to(hit) <= a.distance_to(b):
			best = minf(best, a.distance_to(hit))
	return best * skin._part.global_transform.basis.x.length() if best < INF else INF
