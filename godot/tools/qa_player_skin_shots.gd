extends Node3D
## Where a shot meets a player or raider: as exact as working out the whole body, and much quicker.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_player_skin_shots.tscn

const Human := preload("res://scripts/mockup_human.gd")
const Query := preload("res://scripts/skin_surface_query.gd")
const SKINS: Array[Array] = [["pace", ""], ["drift", ""], ["drift", "bone"], ["drift", "field"]]
const SHOTS := 10
const ROUNDS := 6

var passed := 0
var failed := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	passed += int(good)
	failed += int(not good)
	print("%s  %s  %s" % ["PASS" if good else "FAIL", what, note])


func _ready() -> void:
	seed(9)
	var all: Array[Node3D] = []
	for i in SKINS.size():
		var one := Node3D.new()
		one.set_script(Human)
		one.position = Vector3(i * 4.0, 0, 0)
		add_child(one)
		one.setup(i == 2, false, SKINS[i][0], SKINS[i][1])
		if one._has_skin_mesh:
			all.append(one)
	for i in 20:
		await get_tree().process_frame
	for one in all:
		one.intersect_skin(one.global_position + Vector3(0, 1, 3), one.global_position + Vector3(0, 1, -3))
	var hits := 0
	var wrong := 0
	var furthest := 0.0
	var first := 0.0
	var later := 0.0
	var passing := 0.0
	var whole_ms := 0.0
	for round in ROUNDS:
		for one in all:
			one.rotation.y = randf() * TAU
			for i in 3:
				await get_tree().process_frame
			var from: Vector3 = one.global_position + Vector3(0, 1.5, 0) + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.8, 60.0)
			var side := Vector3.UP.cross(one.global_position - from).normalized() * 0.8
			var began := Time.get_ticks_usec()
			one.intersect_skin(from + side, from + side + (one.global_position + Vector3.UP * 1.2 - from) * 1.6)
			passing += (Time.get_ticks_usec() - began) / 1000.0
			for shot in SHOTS:
				var to := from + (one.global_position + Vector3(randf_range(-0.35, 0.35), randf_range(0.0, 1.9), randf_range(-0.35, 0.35)) - from) * 1.6
				began = Time.get_ticks_usec()
				var got: Dictionary = one.intersect_skin(from, to)
				var took := (Time.get_ticks_usec() - began) / 1000.0
				if shot == 0:
					first += took
				else:
					later += took
				if shot % 3 > 0:
					continue
				began = Time.get_ticks_usec()
				var best := _nearest(one._skin_surface_query, from, to)
				whole_ms += (Time.get_ticks_usec() - began) / 1000.0
				var here := INF if got.is_empty() else from.distance_to(got["position"])
				hits += int(best < INF)
				if (best == INF) != (here == INF):
					wrong += 1
				elif best < INF:
					furthest = maxf(furthest, absf(best - here))
					wrong += int(absf(best - here) > 0.002)
	var turns := ROUNDS * all.size()
	ok("several bodies are shot at", all.size() == SKINS.size(), all.size())
	ok("enough of the shots meet a body", hits > turns, hits)
	ok("they meet it where the whole body does", wrong == 0, "%d wrong, at most %.4f m" % [wrong, furthest])
	print("ms: one that passes %.2f, first %.2f, later %.2f, whole %.2f" % [passing / turns, first / turns, later / turns / (SHOTS - 1), whole_ms / turns / 4])
	ok("and it is much quicker", first < whole_ms / 4 / 4, "")
	print("PLAYER SKIN: %d passed, %d failed, %d checks" % [passed, failed, passed + failed])
	get_tree().quit(1 if failed > 0 or passed == 0 else 0)


func _nearest(query: RefCounted, from: Vector3, to: Vector3) -> float:
	var best := INF
	for entry: Dictionary in query._parts:
		var place: Transform3D = entry["part"].global_transform
		var a := place.affine_inverse() * from
		var b := place.affine_inverse() * to
		for group: Dictionary in entry["groups"]:
			for patch: Dictionary in group["patches"]:
				var corners: PackedVector3Array = Query._pose(patch, entry["moves"])
				for i in range(0, corners.size(), 3):
					var hit: Variant = Geometry3D.ray_intersects_triangle(a, (b - a).normalized() * 100.0, corners[i], corners[i + 1], corners[i + 2])
					if hit != null and a.distance_to(hit) <= a.distance_to(b):
						best = minf(best, from.distance_to(place * (hit as Vector3)))
	return best
