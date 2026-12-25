extends "res://tools/qa_open_world.gd"
## Checks the roads and the places along them: godot --headless --path godot
## res://tools/qa_highway.tscn -- --no-signin

const Run := preload("res://scripts/supply_run.gd")
const LANE_MIDDLE := 1.9


func _ready() -> void:
	Engine.max_fps = 0
	seed(3)
	p = load("res://tools/classic_world.tscn").instantiate()
	add_child(p)
	await ticks(40)
	clear_all()
	for i in 600:
		if way(Vector3(-30, 0, 0), Vector3(0, 0, 0)).size() > 1:
			break
		await get_tree().physics_frame
	_check_roads()
	_check_sites()
	_check_packs()
	_check_ways_in()
	await _check_walks()
	await _check_chase()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func way(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(p.zone.nav_map, p.zone.to_global(from), p.zone.to_global(to), true)


## What a straight look down finds: nothing, or the hit in the zone's space.
func below(spot: Vector2, only_ground := false) -> Dictionary:
	var skip: Array[RID] = []
	while true:
		var ray := PhysicsRayQueryParameters3D.create(p.zone.to_global(Vector3(spot.x, 30, spot.y)), p.zone.to_global(Vector3(spot.x, -30, spot.y)), 1)
		ray.exclude = skip
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return hit
		if only_ground and hit["collider"] != p.zone.ground_body:
			skip.append(hit["rid"])
			continue
		hit["y"] = p.zone.to_local(hit["position"]).y
		return hit
	return {}


func blocked(at: Transform3D, block: Shape3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = block
	query.transform = p.zone.global_transform * at
	query.collision_mask = 1
	query.exclude = [p.zone.ground_body.get_rid(), p.player.get_rid()]
	return not p.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _check_roads() -> void:
	var car := BoxShape3D.new()
	car.size = Vector3(2.0, 1.5, 2.1)
	for road in p.zone.roads:
		var rough := 0.0
		var shut: Array = []
		var s := 0.0
		while s < road.length:
			var frame: Transform2D = road.at(s)
			for u: float in [-road.half + 0.2, -LANE_MIDDLE, LANE_MIDDLE, road.half - 0.2]:
				var hit := below(frame.origin + frame.y * u, true)
				rough = maxf(rough, absf(hit.get("y", 99.0) - p.zone.DECK) + 1.0 - hit.get("normal", Vector3.ZERO).y)
			var open := false
			for u: float in [-LANE_MIDDLE, LANE_MIDDLE]:
				var spot := frame.origin + frame.y * u
				open = open or not blocked(Transform3D(Basis(Vector3.UP, -frame.x.angle()), Vector3(spot.x, 1.0, spot.y)), car)
			if not open:
				shut.append(frame.origin.round())
			s += 1.5
		ok("%s is one flat surface" % road.label, rough < 0.006, "%.0f m, worst %.4f" % [road.length, rough])
		ok("%s always has a lane open" % road.label, shut.is_empty(), shut)


func _check_sites() -> void:
	var room := CylinderShape3D.new()
	room.radius = 4.5
	room.height = 2.2
	for site in Run.SITES:
		var clear := not blocked(Transform3D(Basis.IDENTITY, site + Vector3(0, 1.4, 0)), room)
		var level := true
		for i in 12:
			var spot := Vector2(site.x, site.z) + Vector2.from_angle(TAU * i / 12.0) * 4.5
			level = level and absf(p.zone.height_at(spot.x, spot.y)) < 0.1
		var far := Vector2(site.x - Run.CAMP.x, site.z - Run.CAMP.z).length()
		ok("supply site is clear, level and far enough", clear and level and far > 100.0 and Vector2(site.x, site.z).length() < Run.MAX_OUT, "%s, %.0f m from camp" % [site, far])
		ok("  and can be walked home from", way(site, Run.GATE)[-1].distance_to(p.zone.to_global(Run.GATE)) < 1.5)


func _check_packs() -> void:
	var worst := 1.0
	for spot: Array in p.Zone.PACKS:
		var open := 0
		for i in 60:
			var at := Vector2(spot[0], spot[1]) + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * float(spot[2])
			open += int(below(at).get("y", 99.0) < p.zone.height_at(at.x, at.y) + 0.3)
		worst = minf(worst, open / 60.0)
		var level: float = absf(p.zone.height_at(spot[0], spot[1]))
		var camp := Vector2(spot[0] - p.Zone.CAMP.x, spot[1] - p.Zone.CAMP.z).length() - float(spot[2])
		if open < 30 or level > 0.1 or camp < p.Zone.CAMP_SIZE + 8.0:
			ok("pack has room to rise", false, [spot, open, level, camp])
	ok("every pack has open ground, away from the camp", worst >= 0.5, "%d packs, worst %.0f%% open" % [p.Zone.PACKS.size(), worst * 100.0])


## From the road into every building, on the mesh zombies follow.
func _check_ways_in() -> void:
	var rooms := {"gas station store": [Vector3(-44, 0, 128), Vector3(-9, 0.1, 128)], "barn": [Vector3(-56, 0, -140), Vector3(-98, 0.1, -140)]}
	for i in p.zone.HOUSES.size():
		var home: Array = p.zone.HOUSES[i]
		var road = p.zone.roads[home[1]]
		var frame: Transform2D = road.at(road.along(home[0]))
		var from: Vector2 = frame.origin + frame.y * home[2] * 6.0
		var to: Vector2 = frame.origin + frame.y * home[2] * (p.zone.YARD + 4.0)
		rooms["house %d" % i] = [Vector3(from.x, 0, from.y), Vector3(to.x, 0.1, to.y)]
	var missed := []
	for name: String in rooms:
		var path := way(rooms[name][0], rooms[name][1])
		if path.is_empty() or path[-1].distance_to(p.zone.to_global(rooms[name][1])) > 1.0:
			missed.append(name)
	ok("zombies can get into every building", missed.is_empty(), "%d buildings, missed %s" % [rooms.size(), missed])


## Walk in a line and say where it ended and how far the feet strayed in height.
func walk(from: Vector3, to: Vector3, most: int, run := false) -> Array:
	put(from)
	await ticks(12)
	face((to - from).normalized())
	Input.action_press("move_forward")
	if run:
		Input.action_press("sprint")
	var low := INF
	var high := -INF
	for i in most:
		await get_tree().physics_frame
		low = minf(low, here().y)
		high = maxf(high, here().y)
		if (to - here()).slide(Vector3.UP).dot(to - from) < 0.0:
			break
	Input.action_release("move_forward")
	Input.action_release("sprint")
	return [(to - here()).slide(Vector3.UP).length(), high - low]


func _check_walks() -> void:
	var trip: Array = await walk(Vector3(-51.9, 0.2, 20), Vector3(-51.9, 0.2, 92), 1000, true)
	ok("sprints down the highway without a bump", trip[0] < 1.0 and trip[1] < 0.02, trip)
	trip = await walk(Vector3(-22, 0.3, 128), Vector3(-6, 0.3, 128), 400)
	ok("walks from the pumps into the store", trip[0] < 1.0, trip)
	trip = await walk(Vector3(-76, 0.3, -140), Vector3(-116, 0.3, -140), 800)
	ok("walks right through the barn", trip[0] < 1.0, trip)
	trip = await walk(Vector3(-37, 0.3, -68), Vector3(-26, 0.3, -68), 300)
	ok("walks over the porch into a house", trip[0] < 1.0, trip)
	trip = await walk(Vector3(-51.9, 0.2, 60), Vector3(-75, 0.2, 60), 500)
	ok("walks off the road onto the grass", trip[0] < 1.0, trip)


func _check_chase() -> void:
	put(Vector3(-24.6, 0.3, -70.5))
	await ticks(5)
	var z: CharacterBody3D = p._make_zombie(9001, p.zone.to_global(Vector3(-38, 0.1, -66)), false, 0, false, 7)
	z._chasing = true
	var hp: float = p.player.health
	var t := 0
	while p.player.health >= hp and t < 1200:
		t += 1
		await get_tree().physics_frame
	ok("a zombie follows someone into a house", p.player.health < hp, "%.1f s" % (t / 60.0))
