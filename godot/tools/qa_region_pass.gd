extends "res://tools/qa_open_world.gd"
## Rocky Mountain Pass and the streaming that brings it in:
## godot --headless --path godot res://tools/qa_region_pass.tscn -- --no-signin

const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const Regions := preload("res://scripts/world_regions.gd")
const LANE_MIDDLE := 1.9

var hills: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	seed(3)
	p = load("res://tools/classic_world.tscn").instantiate()
	add_child(p)
	await ticks(40)
	clear_all()
	hills = p.zone.streamer.regions[0]
	_check_registry()
	_check_border()
	_check_road()
	_check_places()
	_check_planting()
	await _check_streaming()
	await _check_look()
	await _check_walks()
	await _check_drive(Vector2(-50, -246), hills.line.size() - 12, "from the rural highway to the lodge")
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func below(spot: Vector2, from := 160.0, only: Array = []) -> Dictionary:
	var skip: Array[RID] = [p.player.get_rid()]
	while true:
		var ray := PhysicsRayQueryParameters3D.create(p.zone.to_global(Vector3(spot.x, from, spot.y)), p.zone.to_global(Vector3(spot.x, -40, spot.y)), 1)
		ray.exclude = skip
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return hit
		if not only.is_empty() and hit["collider"] not in only:
			skip.append(hit["rid"])
			continue
		hit["y"] = p.zone.to_local(hit["position"]).y
		return hit
	return {}


func _check_registry() -> void:
	ok("the home and pass regions stay registered", Regions.by_id("rural_highway").get("name") == "Rural Highway" and Regions.by_id("rocky_mountain_pass").get("name") == "Rocky Mountain Pass")
	var area: Rect2 = Regions.by_id("rocky_mountain_pass")["bounds"]
	ok("the registry, the region and the home zone agree on the border", area == Rect2(hills.WEST, hills.NORTH, hills.EAST - hills.WEST, hills.SOUTH - hills.NORTH) and area == p.zone.NORTH_BORDER, area)
	ok("the lodge buggy is still parked", p.buggies.has("lodge") and p.buggies.size() == Highway.IDS.size(), p.buggies.keys())
	var lodge: Vector3 = p.zone.to_local(p.buggies["lodge"].global_position)
	ok("the lodge buggy stands on the lot", Vector2(lodge.x, lodge.z).distance_to(Highway.spot("lodge")) < 0.5 and absf(lodge.y - 50.0) < 0.3, lodge)


## The two regions share one line of ground: no step, no gap and nothing standing on it.
func _check_border() -> void:
	var step := 0.0
	var holes := 0
	var x := -236.0
	while x < 237.0:
		var south := below(Vector2(x, hills.SOUTH + 0.02), 160.0, [p.zone.ground_body])
		var north := below(Vector2(x, hills.SOUTH - 0.02), 160.0, hills.grounds)
		if south.is_empty():
			holes += 1
		elif not north.is_empty():
			step = maxf(step, absf(south["y"] - north["y"]))
		x += 1.7
	ok("the ground has no hole along the border", holes == 0, holes)
	ok("the ground has no step along the border", step < 0.05, "%.3f m" % step)


func _blocked(at: Transform3D, size: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var block := BoxShape3D.new()
	block.size = size
	query.shape = block
	query.transform = p.zone.global_transform * at
	query.collision_mask = 1
	query.exclude = [p.player.get_rid(), p.zone.ground_body.get_rid()] + hills.grounds.map(func(body: Node) -> RID: return body.get_rid())
	return not p.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _check_road() -> void:
	p.zone.streamer.dedicated = false
	hills.load_all()
	var line: Array = hills.line
	var length := 0.0
	var steepest := 0.0
	var tightest := INF
	var bumps: Array = []
	var shut: Array = []
	for i in line.size() - 1:
		var each: float = Vector2(line[i].x, line[i].z).distance_to(Vector2(line[i + 1].x, line[i + 1].z))
		length += each
		steepest = maxf(steepest, absf(line[i + 1].y - line[i].y) / each)
		var side: Vector3 = hills._side(i)
		if i > 1:
			tightest = minf(tightest, each / maxf(side.angle_to(hills._side(i + 1)), 0.0001))
		var open := false
		for u: float in [-5.0, -LANE_MIDDLE, 0.3, LANE_MIDDLE, 5.0]:
			var middle: Vector3 = line[i].lerp(line[i + 1], 0.4)
			var spot: Vector3 = middle + side * u
			var slack := 0.1 if absf(u) > 4.0 else 0.05  # A level lot meets the edge of a sloping road.
			var hit := below(Vector2(spot.x, spot.z), middle.y + 6.0, [p.zone.ground_body] + hills.grounds)
			if hit.is_empty() or absf(hit["y"] - middle.y) > slack or absf(p.zone.height_at(spot.x, spot.z) - middle.y) > slack:
				bumps.append([i, u, hit.get("y"), middle.y])
			if absf(u) == LANE_MIDDLE:
				open = open or not _blocked(Transform3D(Basis.looking_at(line[i + 1] - line[i]), spot + Vector3(0, 1.1, 0)), Vector3(2.0, 1.4, 3.2))
		if not open:
			shut.append(line[i].round())
	ok("the paving is what you drive on, all the way up", bumps.is_empty(), "%.0f m, %d bad %s" % [length, bumps.size(), bumps.slice(0, 3)])
	ok("a lane is always open", shut.is_empty(), shut)
	ok("a buggy can take the grade and the bends", steepest < 0.075 and tightest > 20.0, "steepest %.1f%%, tightest %.0f m" % [steepest * 100.0, tightest])
	ok("the road climbs to the lodge", line[-1].y > 45.0, line[-1])
	var hairpins := 0
	for i in range(1, hills.CORNERS.size() - 2):
		var a: Vector2 = hills._corner(i) - hills._corner(i - 1)
		var b: Vector2 = hills._corner(i + 2) - hills._corner(i + 1)
		hairpins += int(absf(a.angle_to(b)) > 2.7)
	ok("it doubles back on itself", hairpins >= 3, hairpins)
	# From the border out to the edge, the only way on is the road and the slopes give out.
	var low: Array = []
	for j in range(14, hills.ROWS):
		for side: float in [-1.0, 1.0]:
			var out := Vector2(side * 236.0, hills.SOUTH - j * hills.GRID + 1.0)
			var into := Vector2(side * 186.0, out.y)
			var steep := 0.0
			for k in 10:
				steep = maxf(steep, rad_to_deg(acos(hills.soil_plane(lerpf(into.x, out.x, k / 9.0), out.y).normal.y)))
			if steep < 44.0:
				low.append([out, snappedf(steep, 0.1)])
	ok("the ridges on both sides are too steep to climb", low.is_empty(), "%d open %s" % [low.size(), low.slice(0, 3)])


func _check_places() -> void:
	for poi: Dictionary in Regions.by_id("rocky_mountain_pass")["pois"]:
		ok("%s is inside its region" % poi["name"], Regions.region_at(poi["at"])["id"] == "rocky_mountain_pass")
	ok("the bridge stands clear over the gorge", hills.height_over_gorge() > 18.0, "%.1f m" % hills.height_over_gorge())
	ok("the bridge deck is the road, and the creek bed is below it", p.zone.height_at(20, -718) > 12.9 and p.zone._on_plane(p.zone.footing(Vector3(20, -6, -718)), 20, -718) < -5.0)
	# Out of the gorge again without the bridge.
	for end: float in [-1.0, 1.0]:
		var worst := 0.0
		for i in 40:
			var z: float = hills._gorge_middle(-118.0) + end * i * 1.8
			worst = maxf(worst, rad_to_deg(acos(hills.soil_plane(-118.0, z).normal.y)))
		ok("there is a walk up out of the gorge to the %s" % ("north" if end < 0.0 else "south"), worst < 42.0, "%.0f degrees" % worst)


## Every tree and rock stands on the ground that is drawn under it, and none on a cliff.
func _check_planting() -> void:
	var adrift: Array = []
	var perched: Array = []
	var undrawn: Array = []
	var count := 0
	var shown: Array = hills.get_children().filter(func(node: Node) -> bool: return node is MeshInstance3D and node.is_visible_in_tree()).map(func(node: Node) -> Mesh: return node.mesh)
	for key: Vector2i in hills._chunks:
		var mesh: Mesh = hills._chunks[key]["ground"]
		if shown.count(mesh) != 1:
			undrawn.append(key)
		var ground := mesh.generate_triangle_mesh()
		var plan: Dictionary = hills._planting(key)
		for kind: String in plan:
			for place: Transform3D in plan[kind]:
				count += 1
				_check_plant(kind, place, ground, 0.79 if kind == "rock" else 0.71, adrift, perched)
	var peaks: Mesh = hills.get_node("Peaks").mesh
	var faces := peaks.generate_triangle_mesh()
	for place: Transform3D in hills.peak_trees:
		count += 1
		_check_plant("peak pine", place, faces, 0.79, adrift, perched)
	ok("each chunk draws one ground, near or far", undrawn.is_empty(), undrawn)
	ok("trees and rocks stand on the ground that is drawn", count > 1500 and adrift.is_empty(), "%d planted, %d adrift %s" % [count, adrift.size(), adrift.slice(0, 3)])
	ok("nothing hangs on a cliff", perched.is_empty(), "%d %s" % [perched.size(), perched.slice(0, 3)])


func _check_plant(kind: String, place: Transform3D, ground: TriangleMesh, least: float, adrift: Array, perched: Array) -> void:
	var hit := ground.intersect_ray(place.origin + Vector3.UP * 300.0, Vector3.DOWN)
	if hit.is_empty():
		adrift.append([kind, place.origin.round(), "no ground"])
		return
	# A trunk starts below the ground. A rock is a ball with its middle just above it.
	var over: float = place.origin.y - hit["position"].y
	var most := 0.25 * place.basis.get_scale().x if kind == "rock" else 0.0
	if over > most or over < -0.8:
		adrift.append([kind, place.origin.round(), snappedf(over, 0.01)])
	if absf(hit["normal"].y) < least:
		perched.append([kind, place.origin.round(), snappedf(absf(hit["normal"].y), 0.01)])


func _check_streaming() -> void:
	var streamer: Node = p.zone.streamer
	put(Vector3(-50, 0.2, 0))
	streamer.flush()
	var home: int = hills.loaded().size()
	put(Vector3(-50, 0.2, -390))
	streamer.flush()
	var near: Array = hills.loaded()
	ok("detail stays near the player and the buggies", home < hills.chunk_count() and near.size() < hills.chunk_count(), "%d at the crossroads, %d at the border, of %d" % [home, near.size(), hills.chunk_count()])
	var lodge: Transform3D = p.buggies["lodge"].global_transform
	p.buggies["lodge"].global_position = p.zone.to_global(Vector3(-50, 0.3, 40))
	put(Vector3(-50, 0.2, 200))
	streamer.flush()
	ok("everything unloads when nobody is near", hills.loaded().is_empty(), hills.loaded())
	ok("the region keeps no ground bodies for unloaded chunks", hills.grounds.map(func(body: Node) -> String: return body.name) == ["PassDeck"], hills.grounds)
	p.buggies["lodge"].global_transform = lodge
	streamer.flush()
	await ticks(2)
	ok("a parked buggy keeps the ground under it", hills.loaded().size() > 0 and not below(Vector2(50, -1070), 90.0, hills.grounds).is_empty())
	put(Vector3(-50, 0.3, -390))
	hills.stream([Vector2(-50, -500)] as Array[Vector2], [] as Array[Vector2])
	var most := 0
	while true:
		var began := Time.get_ticks_usec()
		if not hills.work():
			break
		most = maxi(most, Time.get_ticks_usec() - began)
	print("     longest single piece of streaming work: %.1f ms" % (most / 1000.0))


func _check_look() -> void:
	var streamer: Node = p.zone.streamer
	var seen: Array = []
	for z: float in [-100.0, -396.0, -700.0]:
		put(Vector3(-50 if z > -500 else 20, p.zone.height_at(-50 if z > -500 else 20, z) + 0.2, z))
		for i in 3:
			await get_tree().process_frame
		seen.append([snappedf(streamer.blend, 0.01), streamer.current_name, streamer._env.fog_density])
	ok("the sky and haze ease over at the border", seen[0][0] == 0.0 and seen[1][0] > 0.05 and seen[1][0] < 0.6 and seen[2][0] == 1.0 and seen[2][2] > seen[0][2], seen)
	put(Vector3(-50, 0.2, -100))
	for i in 3:
		await get_tree().process_frame
	ok("and back again at home", is_equal_approx(streamer._env.fog_density, seen[0][2]) and streamer.current_name == "Rural Highway")
	var map := preload("res://scripts/vehicles/highway_map.gd").new()
	ok("every region and place has a map label", map.labels().size() >= 20, map.labels())
	map.free()


func walk(points: Array, most: int) -> Vector3:
	put(points[0])
	p.zone.streamer.flush()
	await ticks(14)
	for i in range(1, points.size()):
		var to: Vector3 = points[i]
		for t in most:
			if t == most - 1:
				_say_what_blocks()
			var gap := (to - here()).slide(Vector3.UP)
			if gap.length() < 0.35:
				break
			face(gap.normalized())
			Input.action_press("move_forward")
			await get_tree().physics_frame
	Input.action_release("move_forward")
	await ticks(10)
	return here()


func _say_what_blocks() -> void:
	for i in p.player.get_slide_collision_count():
		var hit: KinematicCollision3D = p.player.get_slide_collision(i)
		print("     stopped at ", here(), " by ", hit.get_collider().get_path(), " ", hit.get_normal())


func _check_walks() -> void:
	var over: Vector3 = await walk([Vector3(-46, 0.2, -380), Vector3(-46, 0, -412)], 900)
	ok("walk across the border on the road", over.z < -411.0 and absf(over.y - 0.03) < 0.2, over)
	var meadow: Vector3 = await walk([Vector3(-20, p.zone.height_at(-20, -386) + 0.2, -386), Vector3(-20, 0, -408)], 900)
	ok("walk across the border beside the road", meadow.z < -407.0, meadow)
	var inside: Vector3 = await walk([Vector3(62, 50.2, -1030), Vector3(62, 50, -1036), Vector3(62, 50, -1046)], 600)
	ok("walk in through the lodge door", inside.z < -1045.0 and absf(inside.y - 50.1) < 0.25, inside)
	var trail: Array = [Vector3(82, 50.2, -1031)]
	for spot: Vector2 in hills.TRAIL:
		trail.append(Vector3(spot.x, 0, spot.y))
	var top: Vector3 = await walk(trail, 1500)
	ok("walk the trail to the lookout", top.y > 72.0, top)
	var at: Vector3 = hills.LOOKOUT
	var cab: Vector3 = await walk([at + Vector3(4.4, 0.3, 5.95), at + Vector3(2.4, 0, 5.95), at + Vector3(-5.2, 0, 5.95), at + Vector3(-5.2, 0, 4.5), at + Vector3(2.95, 0, 4.5), at + Vector3(2.95, 0, 3.0), at + Vector3(0, 0, 3.0), at + Vector3(0, 0, 1.2)], 900)
	ok("climb both flights and stand in the lookout cab", absf(cab.y - (at.y + 8.91)) < 0.3 and Vector2(cab.x - at.x, cab.z - at.z).length() < 2.0, cab - at)
	put(Vector3(-90, 0.2, 6))
	await ticks(20)
	ok("respawning at camp from up there lands on the ground", absf(here().y) < 0.3, here())
	var gorge: Vector3 = await walk([Vector3(34, hills.soil_at(Vector2(34, -718)) + 0.4, -718), Vector3(6, 0, -718)], 1500)
	ok("walk under the bridge without being lifted onto it", gorge.y < 0.0 and gorge.x < 8.0, gorge)


## Follow the road like a driver would, looking a little way ahead.
func _check_drive(from: Vector2, until: int, what: String) -> void:
	var buggy: Node3D = p.buggies["crossroads"]
	put(p.zone.to_local(buggy.global_position + buggy.global_transform.basis.x * -1.6 + Vector3.UP * 0.2))
	await ticks(8)
	ok("take the wheel at the crossroads", buggy.enter_seat(p.player, 0))
	buggy.work("ignition", buggy.sync.my_id())
	await ticks(70)
	var path: Array[Vector2] = []
	var z := from.y - 4.0
	while z > hills.SOUTH:
		path.append(Vector2(-50, z))
		z -= 3.0
	var joined := path.size()
	for spot: Vector3 in hills.line:
		path.append(Vector2(spot.x, spot.z))
	buggy.global_transform = Transform3D(Basis.IDENTITY, p.zone.to_global(Vector3(from.x + LANE_MIDDLE, 0.12, from.y)))
	buggy.settle()
	buggy.handbrake = false
	await ticks(8)
	var next := 0
	var began := Time.get_ticks_msec()
	var clock := 0.0
	var upright := 1.0
	var off := 0.0
	var stalled := 0
	var longest := 0
	var jolt := 0.0
	var last_y: float = p.zone.to_local(buggy.global_position).y
	while next < joined + until and clock < 240.0:
		var at: Vector3 = p.zone.to_local(buggy.global_position)
		var flat := Vector2(at.x, at.z)
		while next < path.size() - 6 and flat.distance_to(path[next]) > flat.distance_to(path[next + 1]):
			next += 1
		var speed: float = buggy.velocity.length()
		var ahead := path[mini(next + 3 + int(speed * 0.18), path.size() - 1)]
		var way: Vector2 = (ahead - path[next]).normalized()
		# Keep right, and swing out round whatever was left in the lane.
		var lane := LANE_MIDDLE if not _car_ahead(at, way) else -LANE_MIDDLE
		var aim := ahead + way.orthogonal() * -lane - flat
		var nose: Vector3 = -buggy.global_transform.basis.z
		var steer := clampf(Vector2(nose.x, nose.z).angle_to(aim) * 2.2, -1.0, 1.0)
		var bend := absf((path[mini(next + 14, path.size() - 1)] - path[mini(next + 10, path.size() - 1)]).angle_to(way))
		var most := lerpf(21.0, 9.5, smoothstep(0.1, 0.7, bend))
		buggy.autopilot = [1.0 if speed < most else 0.0, 0.7 if speed > most + 2.0 else 0.0, steer, false]
		await get_tree().physics_frame
		clock += 1.0 / 60.0
		upright = minf(upright, buggy.global_transform.basis.y.dot(p.zone.global_transform.basis.y))
		off = maxf(off, flat.distance_to(path[next]))
		stalled = stalled + 1 if speed < 0.8 and clock > 3.0 else 0
		longest = maxi(longest, stalled)
		var y: float = p.zone.to_local(buggy.global_position).y
		jolt = maxf(jolt, absf(y - last_y))
		last_y = y
	buggy.autopilot = [0.0, 1.0, 0.0, true]
	var ended: Vector3 = p.zone.to_local(buggy.global_position)
	ok("drive a buggy %s" % what, next >= joined + until, "%s after %.0f s, widest %.1f m from the middle" % [ended.round(), clock, off])
	ok("without stopping, tipping or jolting", longest < 60 and upright > 0.9 and jolt < 0.35, "stuck %d ticks, lean %.2f, step %.2f m, %.1f ms a tick" % [longest, upright, jolt, (Time.get_ticks_msec() - began) / (clock * 60.0)])
	ok("the driver came along", p.player.global_position.distance_to(buggy.global_position) < 3.0)


func _car_ahead(at: Vector3, way: Vector2) -> bool:
	for wreck: Vector3 in hills.WRECKS + [Vector3(-48, 0, -300)]:
		var off := Vector2(wreck.x - at.x, wreck.z - at.z)
		if wreck.x > 21.0 and off.dot(way) > -4.0 and off.dot(way) < 26.0:
			return absf(off.dot(way.orthogonal())) < 8.0
	return false
