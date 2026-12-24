extends Node3D
## The Coastal Harbor region on its own.
##
##   Play it, with the real player and buggies (use key to climb in, F6 to hop between places):
##     godot --path godot res://tools/qa_coastal_harbor.tscn -- --no-signin
##   Check it. This is what a headless run does, and it exits with 1 if anything fails:
##     godot --headless --path godot res://tools/qa_coastal_harbor.tscn -- --no-signin
##   Bake where zombies can walk. Run this after any change to the region's solids:
##     godot --headless --path godot res://tools/qa_coastal_harbor.tscn -- --bake-nav
##   Take the four stills, or play the camera move for --write-movie, in a window:
##     ... -- --no-signin --stills=/some/folder
##     ... --fixed-fps 30 --write-movie /some/film.avi -- --no-signin --film

const Region := preload("res://scripts/regions/coastal_harbor/coastal_harbor_region.gd")
const Layout := preload("res://scripts/regions/coastal_harbor/coastal_layout.gd")
const Headland := preload("res://scripts/regions/coastal_harbor/coastal_headland.gd")
const Atmosphere := preload("res://scripts/regions/coastal_harbor/coastal_atmosphere.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")

const MPH := 2.23694
const NAV_TILE := 100.0
const NAV_CELL := 0.25
## The checks run away from the world's origin, because that is how a streamer will place it.
## The shared world and every flat map sit on top of the planet, where straight up is +Y, and the
## game's camera counts on it. The checks move off centre so nothing can depend on the origin.
const HOME := Vector3(0, Boot.PLANET_RADIUS, 0)
const TEST_AT := HOME + Vector3(400, 25, -900)

var fails := 0
var passes := 0
var details: Dictionary = {}
var region: Node3D
var player: CharacterBody3D
var rig: Node3D
var buggies: Array[Buggy] = []
var _stop := -1
var _crashes := 0
var _crash_at := Vector3.ZERO


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--bake-nav" in args:
		await _bake()
	elif "--test" in args or DisplayServer.get_name() == "headless":
		await _test()
	else:
		_dress()
		for arg in args:
			if arg.begins_with("--stills="):
				await _stills(arg.trim_prefix("--stills="))
				return
		if "--film" in args:
			await _film()
			return
		_play()


func _build(at: Vector3) -> void:
	details = Region.build_region(self, at)
	region = details["root"]


# Playing it

func _dress() -> void:
	_build(HOME)
	var air := WorldEnvironment.new()
	air.environment = Atmosphere.environment()
	add_child(air)
	add_child(Atmosphere.sun())
	Atmosphere.backdrop(region, region.land)
	get_viewport().msaa_3d = Viewport.MSAA_4X


func _play() -> void:
	_add_player()
	_add_rig()
	for spot: Dictionary in details["vehicle_spawns"]:
		_park(spot["transform"])
	_hop()


func _add_rig() -> void:
	rig = Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var lens := Camera3D.new()
	lens.name = "Camera3D"
	lens.far = 4000.0
	lens.cull_mask = 1
	lens.current = true
	rig.add_child(lens)
	rig.target = player
	player.camera_rig = rig
	add_child(rig)


func _add_player() -> void:
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.safe_margin = 0.006
	add_child(player)


func _park(place: Transform3D) -> Buggy:
	var buggy := Buggy.new()
	buggy.flat_ground = true
	buggy.local_player = player
	add_child(buggy)
	buggy.global_transform = place
	buggy.settle()
	buggy.crashed.connect(func(_speed: float) -> void:
		_crashes += 1
		_crash_at = buggy.global_position - region.global_position)
	buggies.append(buggy)
	return buggy


func _hop() -> void:
	var spots: Array = details["player_spawns"]
	_stop = (_stop + 1) % spots.size()
	var place: Transform3D = spots[_stop]["transform"]
	player.global_position = place.origin
	player.velocity = Vector3.ZERO
	player.spawn_point = place.origin
	player.look_yaw = place.basis.get_euler().y
	if rig:
		rig.yaw = player.look_yaw
	print("At ", spots[_stop]["id"])


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and event.keycode == KEY_F6 and rig and not player.match_controls_locked:
		_hop()


# Checking it

func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	passes += 1 if good else 0
	fails += 0 if good else 1


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _test() -> void:
	# Eight times as fast, with the same 1/60 s steps the game takes.
	Engine.physics_ticks_per_second = 480
	Engine.max_physics_steps_per_frame = 64
	Engine.time_scale = 8.0
	Engine.max_fps = 0
	_check_same_solids()
	_build(TEST_AT)
	await _ticks(3)
	print("Built: ", region.stats)
	_check_result()
	_check_solids()
	_check_connectors()
	_check_roads()
	_check_floor()
	_check_spawns()
	_check_walks()
	_check_edges()
	await _check_nav()
	await _check_drives()
	print("DONE passes=%d fails=%d" % [passes, fails])
	for child in get_children():
		child.queue_free()
	await get_tree().create_timer(1.0, true, false, true).timeout  # Lets the last sounds end.
	get_tree().quit(mini(fails, 1))


## A server without visuals must have exactly the solids that players see.
func _check_same_solids() -> void:
	var marks: Array[int] = []
	var counts: Array[int] = []
	for visuals: bool in [false, true, false]:
		var holder := Node3D.new()
		var made := Region.build_region(holder, Vector3.ZERO, {"visuals": visuals})
		var shapes: Array[Node] = made["root"].find_children("*", "CollisionShape3D", true, false)
		var sum := PackedInt64Array()
		for shape: CollisionShape3D in shapes:
			sum.append(hash([shape.get_parent().name, shape.transform, _shape_data(shape.shape)]))
		marks.append(hash(sum))
		counts.append(shapes.size())
		if not visuals:
			var looks := made["root"].find_children("*", "GeometryInstance3D", true, false) as Array
			ok("a server build draws nothing", looks.is_empty(), looks.size())
		holder.free()
	ok("server, client and repeat builds have the same solids", marks[0] == marks[1] and marks[0] == marks[2], "%s of %s shapes" % [marks, counts])


static func _shape_data(shape: Shape3D) -> Variant:
	if shape is BoxShape3D:
		return shape.size
	if shape is CylinderShape3D:
		return Vector2(shape.radius, shape.height)
	if shape is ConvexPolygonShape3D:
		return shape.points
	if shape is ConcavePolygonShape3D:
		return shape.get_faces()
	return shape.get_class()


func _check_result() -> void:
	var missing: Array[String] = []
	for key: String in ["id", "version", "root", "entry", "exit", "connectors", "atmosphere", "roads", "pois", "vehicle_spawns", "zombie_spawns", "player_spawns", "bounds", "map_rect", "shoreline", "sea_level", "nav"]:
		if not details.has(key):
			missing.append(key)
	ok("the result has everything a streamer needs", missing.is_empty(), missing)
	var box: AABB = details["bounds"]
	var outside: Array[String] = []
	for list: String in ["pois", "vehicle_spawns", "zombie_spawns"]:
		for item: Dictionary in details[list]:
			if not box.has_point(item["position"]):
				outside.append(item["id"])
	ok("every marker and spawn is inside the bounds", outside.is_empty(), outside)
	ok("both hero places are on the map", details["pois"].filter(func(poi: Dictionary) -> bool: return poi["hero"]).size() >= 2)
	ok("the region sits where it was put", region.global_position.is_equal_approx(TEST_AT), region.global_position)
	var sky: Dictionary = details["atmosphere"]
	ok("the atmosphere's sky shader loads", load(sky["sky_shader"]) is Shader)


func _check_solids() -> void:
	var broken: Array[String] = []
	var count := 0
	for shape: CollisionShape3D in region.find_children("*", "CollisionShape3D", true, false):
		count += 1
		var good := shape.shape != null and shape.global_transform.is_finite() and absf(shape.global_basis.determinant() - 1.0) < 0.001
		if good and shape.shape is BoxShape3D:
			good = shape.shape.size[shape.shape.size.min_axis_index()] > 0.005
		elif good and shape.shape is ConvexPolygonShape3D:
			good = shape.shape.points.size() >= 4
		elif good and shape.shape is ConcavePolygonShape3D:
			good = shape.shape.get_faces().size() >= 3
		if not good:
			broken.append(str(region.get_path_to(shape)))
	ok("every collider is sound", broken.is_empty() and count > 1000, "%d colliders %s" % [count, broken.slice(0, 5)])


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


## Bodies touched by a box or capsule standing at a place in the world.
func _touching(shape: Shape3D, place: Transform3D) -> Array[String]:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = place
	query.collision_mask = 1
	var names: Array[String] = []
	for hit in get_world_3d().direct_space_state.intersect_shape(query, 4):
		names.append(str(hit["collider"].name))
	return names


func _check_connectors() -> void:
	ok("there is a way in and a way out", details["connectors"].size() == 2 and details["entry"] is Transform3D and details["exit"] is Transform3D)
	for joint: Dictionary in details["connectors"]:
		var place: Transform3D = joint["transform"]
		var local := place.origin - TEST_AT
		var ahead := -place.basis.z
		var inward: Vector3 = ahead if joint["id"] == "north" else -ahead
		ok("%s connector is on its edge and level" % joint["id"], is_equal_approx(absf(local.z), Layout.HALF) and absf(local.y - Layout.DECK) < 0.003 and ahead.is_equal_approx(Vector3.BACK), local)
		var worst := 0.0
		for step in 30:
			for side in range(-5, 6):
				var spot := place.origin + inward * (0.2 + step) + place.basis.x * side
				var hit := _ray(spot + Vector3.UP * 3.0, spot + Vector3.DOWN * 3.0)
				worst = maxf(worst, absf(hit["position"].y - place.origin.y) if hit else 9.0)
		ok("%s connector has 30 m of straight, flat road" % joint["id"], worst < 0.02, "worst %.3f m" % worst)
		# Nothing may stand in the opening, not even the region's own walls.
		var gate := BoxShape3D.new()
		gate.size = Vector3(joint["half_width"] * 2.0 + 2.0, 4.0, 6.0)
		var found := _touching(gate, Transform3D(place.basis, place.origin + Vector3.UP * 2.2 + inward * 2.0))
		ok("%s connector is open" % joint["id"], found.is_empty(), found)
	var gap: Vector3 = details["exit"].origin - details["entry"].origin
	ok("the two ends line up, so copies can be chained", gap.is_equal_approx(Vector3(0, 0, Layout.HALF * 2.0)), gap)


## Every metre of road, across its whole width, is smooth and has room for a car.
func _check_roads() -> void:
	var car := BoxShape3D.new()
	car.size = Vector3(2.2, 1.6, 4.0)
	for route: Layout.Route in region.land.routes:
		var steep := 0.0
		var off := 0.0
		var bump := 0.0
		var blocked: Array[String] = []
		var before: Array = []
		# The lighthouse road starts underneath the highway.
		for s in range(2 if route == region.land.highway else 14, int(route.length) - 2):
			var place: Transform3D = region.global_transform * route.at(s)
			steep = maxf(steep, absf(place.basis.z.y) / Vector2(place.basis.z.x, place.basis.z.z).length())
			var now: Array = []
			for side: float in [-0.92, -0.5, 0.0, 0.5, 0.92]:
				var spot := place.origin + place.basis.x * (side * route.half)
				var hit := _ray(spot + Vector3.UP * 2.5, spot + Vector3.DOWN * 2.5)
				var y: float = hit["position"].y if hit else INF
				off = maxf(off, absf(y - spot.y))
				now.append(y)
			if not before.is_empty():
				for i in now.size():
					bump = maxf(bump, absf(now[i] - before[i]))
			before = now
			if s % 2 == 0:
				for lane: float in [-0.5, 0.5]:
					var found := _touching(car, place.translated_local(Vector3(lane * route.half, 1.15, 0)))
					if not found.is_empty():
						blocked.append("%d m: %s" % [s, found])
		ok("%s keeps an easy grade" % route.label, steep < 0.08, "steepest %.1f%% over %d m" % [steep * 100.0, route.length])
		ok("%s is as smooth as its own line" % route.label, off < 0.05 and bump < 0.14, "off by %.3f m, largest step in a metre %.3f m" % [off, bump])
		ok("%s is clear in both lanes" % route.label, blocked.is_empty(), blocked.slice(0, 4))


## There is ground under everywhere a player can reach, and the layout knows its height.
func _check_floor() -> void:
	var holes: Array[Vector2] = []
	var wrong: Array[String] = []
	var count := 0
	var deepest := INF
	for x in range(int(Layout.WEST) + 6, int(Layout.EAST) - 5, 9):
		for z in range(-int(Layout.HALF) + 6, int(Layout.HALF) - 5, 9):
			if region.land.shore_at(x, z) < -14.0:
				continue
			count += 1
			var hit := _ray(TEST_AT + Vector3(x, 140, z), TEST_AT + Vector3(x, -60, z))
			if hit.is_empty():
				holes.append(Vector2(x, z))
				continue
			var y: float = hit["position"].y - TEST_AT.y
			deepest = minf(deepest, y)
			if y < region.height_at(x, z) - 0.35 and y < Layout.WADE - 0.05:
				wrong.append("(%d, %d) is %.2f, not %.2f" % [x, z, y, region.height_at(x, z)])
	ok("there is a floor everywhere", holes.is_empty(), "%d places tried %s" % [count, holes.slice(0, 5)])
	ok("nobody can sink below wading depth", deepest > Layout.WADE - 0.1, "deepest %.2f, sea level %.2f" % [deepest, Layout.SEA])
	ok("height_at() agrees with the solids", wrong.is_empty(), wrong.slice(0, 5))


func _check_spawns() -> void:
	var car := BoxShape3D.new()
	car.size = Vector3(2.2, 1.7, 4.0)
	for spot: Dictionary in details["vehicle_spawns"]:
		var place: Transform3D = spot["transform"]
		var under := _ray(place.origin + Vector3.UP * 0.5, place.origin + Vector3.DOWN * 0.5)
		var found := _touching(car, place.translated_local(Vector3(0, 1.2, 0)))
		ok("a car fits at %s" % spot["id"], not under.is_empty() and found.is_empty(), found)
	var body := CapsuleShape3D.new()
	body.radius = 0.36
	body.height = 1.8
	var total := 0
	for pack: Dictionary in details["zombie_spawns"]:
		var bad: Array[String] = []
		for point: Vector3 in pack["points"]:
			total += 1
			var found := _touching(body, Transform3D(Basis.IDENTITY, point + Vector3(0, 1.1, 0)))
			var under := _ray(point + Vector3.UP * 0.6, point + Vector3.DOWN * 0.6)
			if not found.is_empty() or under.is_empty():
				bad.append("%s %s" % [point - TEST_AT, found])
		ok("pack %s has room to stand" % pack["id"], bad.is_empty() and pack["points"].size() == pack["count"], bad)
	for spot: Dictionary in details["player_spawns"]:
		var found := _touching(body, Transform3D(Basis.IDENTITY, spot["transform"].origin + Vector3(0, 1.1, 0)))
		ok("a player can arrive at %s" % spot["id"], found.is_empty(), found)
	print("Zombie places: ", total)


# Walking. The walker has the player's capsule and cannot jump.

func _walker() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.32
	shape.shape.height = 1.8
	shape.position.y = 0.9
	body.add_child(shape)
	body.floor_snap_length = 0.35
	body.safe_margin = 0.006  # As in the open world: up here a float step is 2 mm.
	body.collision_layer = 0
	add_child(body)
	return body


## Walks through points in the world. Returns "" or where it got stuck.
func _walk(points: Array[Vector3]) -> String:
	var body := _walker()
	body.global_position = points[0] + Vector3.UP * 0.1
	var trouble := ""
	for i in range(1, points.size()):
		var goal := points[i]
		var limit := int(body.global_position.distance_to(goal) / 4.5 * 60.0 * 1.6) + 60
		var there := false
		for n in limit:
			var way := goal - body.global_position
			way.y = 0.0
			if way.length() < 0.08:
				there = absf(body.global_position.y - goal.y) < 0.6
				if there or n > 40:
					break
			body.velocity = way.normalized() * minf(4.5, way.length() * 20.0) + Vector3(0, -0.5 if body.is_on_floor() else body.velocity.y - 14.0 / 60.0, 0)
			body.move_and_slide()
		if not there:
			var block := body.get_last_slide_collision()
			trouble = "stuck on leg %d at %s, going to %s, against %s" % [i, body.global_position - TEST_AT, goal - TEST_AT, block.get_collider_shape().shape.get("size") if block else "nothing"]
			break
	body.free()
	return trouble


func _check_walks() -> void:
	const Y := Layout.PORT
	var ship := Layout.ship_place()
	var aboard: Array[Vector3] = [ship * Vector3(34, 0, -6.6), ship * Vector3(33.4, 0, 0), ship * Vector3(33.4, 0, 4.2)]
	var ramp := _ramp_ends()
	var to_deck: Array[Vector3] = [ramp[0] + (ramp[0] - ramp[1]).normalized() * 0.8, ramp[0], ramp[1]]
	to_deck.append_array(aboard)
	var to_bridge: Array[Vector3] = [ship * Vector3(33.4, 0, 0), ship * Vector3(33.0, 0, 7.0), ship * Vector3(-29.5, 0, 7.0), ship * Vector3(-29.5, 0, -7.6)]
	for i in 4:
		var foot: float = Headland.FLIGHTS[i][0]
		var head: float = Headland.FLIGHTS[i][1]
		var side: float = Headland.FLIGHTS[i][2]
		var way := signf(head - foot)
		var edge: float = side * ([6.6, 5.9, 5.3, 4.9][i] + Headland.STAIR_OUT)
		to_bridge.append(ship * Vector3(foot - way * 0.45, i * 2.75, edge))
		to_bridge.append(ship * Vector3(head + way * 0.1, (i + 1) * 2.75, edge))
		to_bridge.append(ship * Vector3(head + way * 0.5, (i + 1) * 2.75, edge - side * 0.2))
		if i == 1:
			# Round the stern to the other side.
			for spot: Vector2 in [Vector2(-46.4, -6.9), Vector2(-47.6, -5.4), Vector2(-47.6, 6.0)]:
				to_bridge.append(ship * Vector3(spot.x, 5.5, spot.y))
	to_bridge.append(ship * Vector3(-36.3, 11.0, 3.0))
	to_bridge.append(ship * Vector3(-40.6, 11.0, 0))
	var routes := {
		"through Shed 4 and up to its office": [Vector3(20, Y, -56), Vector3(31, Y, -56), Vector3(34, Y, -36), Vector3(41, Y, -34), Vector3(47, Y, -53.6), Vector3(50.4, Y, -53.6), Vector3(50.4, Y + 3.6, -60.4), Vector3(43, Y + 3.6, -60.6), Vector3(28.0, Y + 3.6, -60.6), Vector3(28.0, Y + 3.6, -63.5)],
		"out of Shed 4's south door": [Vector3(41, Y, -34), Vector3(41, Y, -20)],
		"up onto the containers and over the bridge": [Vector3(5.6, Y, 33), Vector3(5.6, Y + 2.6, 26.9), Vector3(6.84, Y + 2.6, 26.9), Vector3(6.84, Y + 5.2, 31.6), Vector3(5.4, Y + 5.2, 31.7), Vector3(1, Y + 5.2, 33.8), Vector3(-7.6, Y + 5.2, 33.8), Vector3(-16, Y + 5.2, 33.8)],
		"out along the quay under the cranes": [Vector3(-41, Y, 70), Vector3(-41, Y, 0), Vector3(-41, Y, -63)],
		"from the gate to the quay": [Vector3(92, Y, 7), Vector3(66, Y, 8), Vector3(30, Y, 8.4), Vector3(8, Y, 8), Vector3(-46, Y, 8)],
		"into the keeper's cottage": [Vector3(-80, Layout.BLUFF, 284), Vector3(-81.6, Layout.BLUFF, 265.4), Vector3(-87, Layout.BLUFF, 265.4), Vector3(-87, Layout.BLUFF + 0.33, 268.6), Vector3(-87, Layout.BLUFF + 0.33, 275)],
		"up the salvage ramp to the freighter's deck": to_deck,
		"up the forecastle stairs": [ship * Vector3(33.4, 0, 4.2), ship * Vector3(39.4, 2.5, 4.2), ship * Vector3(41.2, 2.5, 3.4), ship * Vector3(45.0, 2.5, 2.8)],
		"along the deck and up to the bridge roof": to_bridge,
	}
	for crane_z: float in _crane_places():
		var at := Vector3(-61 + 11.0, Y, crane_z + 5.2)
		var climb: Array[Vector3] = [at + Vector3(0, 0, 1.2)]
		for i in 5:
			var back := i % 2 == 1
			var top := (i + 1) * 2.992
			climb.append(at + Vector3(1.19 if back else 0.0, top, 0.62 if back else -4.12))
			if i < 4:
				climb.append(at + Vector3(0.0 if back else 1.19, top, 0.62 if back else -4.12))
		for z: float in [1.0, 6.6, -6.6]:
			climb.append(Vector3(-52, Y + 14.96, crane_z + z))
		routes["up the crane at z = %d" % crane_z] = climb
	for title: String in routes:
		var points: Array[Vector3] = []
		for point: Vector3 in routes[title]:
			points.append(TEST_AT + point)
		var trouble := _walk(points)
		ok("a player can walk " + title, trouble == "", trouble)


func _ramp_ends() -> Array[Vector3]:
	# The ramp is found from its solids rather than from the numbers that made it.
	for body: Node in region.find_children("Solid_wood*", "StaticBody3D", true, false):
		for shape: CollisionShape3D in body.find_children("*", "CollisionShape3D", true, false):
			if shape.shape is BoxShape3D and is_equal_approx(shape.shape.size.x, 2.4) and shape.shape.size.z > 8.0:
				var a := shape.global_transform * Vector3(0, 0.1, shape.shape.size.z * 0.5) - TEST_AT
				var b := shape.global_transform * Vector3(0, 0.1, -shape.shape.size.z * 0.5) - TEST_AT
				var ends: Array[Vector3] = [a, b]
				if a.y > b.y:
					ends.reverse()
				return ends
	return [Vector3.ZERO, Vector3.ZERO]


func _crane_places() -> Array[float]:
	return [-44.0, 8.0, 62.0]


## Walks and drops at the region's edges must end inside it.
func _check_edges() -> void:
	var escaped: Array[String] = []
	var stranded: Array[String] = []
	var line: PackedVector2Array = region.land.sea_wall()
	for i in range(4, line.size() - 4, 6):
		var spot := line[i]
		if absf(spot.y) > Layout.HALF - 20.0:
			continue
		var from := Vector3(spot.x + 6.0, 0, spot.y)
		var hit := _ray(TEST_AT + Vector3(from.x, -4, from.z), TEST_AT + Vector3(from.x, -40, from.z))
		if hit.is_empty():
			continue
		var body := _walker()
		body.global_position = hit["position"] + Vector3.UP * 0.2
		for n in 240:
			body.velocity = Vector3(-6, -0.5 if body.is_on_floor() else body.velocity.y - 14.0 / 60.0, 0)
			body.move_and_slide()
		var local := body.global_position - TEST_AT
		if local.y < Layout.WADE - 0.4 or local.x < Layout.WEST:
			escaped.append(str(local))
		body.free()
	ok("the sea holds swimmers in", escaped.is_empty(), escaped.slice(0, 4))
	for pair: Array in [["east", Vector3(290, 0, 0), Vector3.RIGHT], ["north, off the road", Vector3(150, 0, -490), Vector3.FORWARD], ["south, off the road", Vector3(150, 0, 490), Vector3.BACK]]:
		var from: Vector3 = TEST_AT + pair[1]
		from.y = TEST_AT.y + region.height_at(pair[1].x, pair[1].z) + 1.0
		var hit := _ray(from, from + pair[2] * 30.0)
		ok("the %s edge is closed" % pair[0], not hit.is_empty())
	for spot: Vector3 in [Vector3(-85, -19, 0), Vector3(20, -19, 184), Vector3(200, 60, 300)]:
		var back: Vector3 = region.rescue_spot(TEST_AT + spot) - TEST_AT
		if not region.on_deck(Vector2(back.x, back.z)):
			stranded.append(str(back))
	ok("anyone lost can be put back on a road", stranded.is_empty(), stranded)


func _check_nav() -> void:
	ok("the walking map is baked", details["nav"]["ready"])
	if not details["nav"]["ready"]:
		return
	var map := get_world_3d().navigation_map
	# The map is put together on another thread.
	for i in 200:
		if NavigationServer3D.map_get_iteration_id(map) > 0 and NavigationServer3D.map_get_closest_point(map, TEST_AT).distance_to(TEST_AT) < 60.0:
			break
		await get_tree().create_timer(0.1, true, false, true).timeout
	var lost: Array[String] = []
	for pack: Dictionary in details["zombie_spawns"]:
		for point: Vector3 in pack["points"]:
			var near := NavigationServer3D.map_get_closest_point(map, point)
			if Vector2(near.x - point.x, near.z - point.z).length() > 1.0 or absf(near.y - point.y) > 2.0:
				lost.append("%s %s nearest %s" % [pack["id"], point - TEST_AT, near - TEST_AT])
	ok("every zombie starts on the walking map", lost.is_empty(), lost.slice(0, 4))
	for pair: Array in [["port_gate", "stacks_west"], ["port_gate", "shed_4"], ["salvage_beach", "freighter"], ["overlook", "north_woods"], ["port_gate", "truck_park"], ["port_gate", "salvage_beach"], ["lighthouse", "south_woods"], ["port_gate", "overlook"]]:
		var from := _pack_at(pair[0])
		var to := _pack_at(pair[1])
		var path := NavigationServer3D.map_get_path(map, from, to, true)
		var gap := path[-1].distance_to(to) if path.size() else INF
		ok("zombies can get from %s to %s" % pair, gap < 1.6, "%d corners, ends %.1f m away" % [path.size(), gap])


func _pack_at(id: String) -> Vector3:
	for pack: Dictionary in details["zombie_spawns"]:
		if pack["id"] == id:
			return pack["points"][0]
	return Vector3.ZERO


# Driving, with the real buggy and nobody at the keys

func _check_drives() -> void:
	_add_player()
	var land: Layout = region.land
	var buggy := _park(details["entry"].translated_local(Vector3(1.9, 0.05, -8.0)))
	player.global_position = buggy.global_position + Vector3.UP * 0.3
	await _ticks(10)
	ok("the player takes the wheel", buggy.enter_seat(player, 0))
	buggy.work("ignition", buggy.sync.my_id())
	await _ticks(80)
	ok("the engine starts", buggy.engine == buggy.Engine_.ON)
	await _drive(buggy, "south down the coast highway", _lane(land.highway, false), 24.0)
	await _drive(buggy, "back north at speed", _lane(land.highway, true), 30.0)
	await _drive(buggy, "out to the lighthouse", _lane(land.spur, false), 15.0)
	await _drive(buggy, "from the gate to the quay", PackedVector3Array([Vector3(94, 0, 13), Vector3(84, 0, 8.6), Vector3(64, 0, 8.6), Vector3(40, 0, 8.4), Vector3(10, 0, 8.0), Vector3(-32, 0, 8.0), Vector3(-41, 0, 12), Vector3(-44.5, 0, 21), Vector3(-45.6, 0, 40), Vector3(-46.0, 0, 52)]), 8.0)
	await _drive(buggy, "into Shed 4", PackedVector3Array([Vector3(14, 0, -20), Vector3(14, 0, -30), Vector3(17, 0, -36.6), Vector3(24, 0, -37), Vector3(33, 0, -36.8)]), 5.0)
	await _drive(buggy, "down the beach track", PackedVector3Array(Layout.TRACK), 7.0)
	await _ram(buggy)
	buggy.exit_vehicle(player)


## The right-hand lane as points in region space.
func _lane(route: Layout.Route, backwards: bool) -> PackedVector3Array:
	var line := PackedVector3Array()
	for s in range(8, int(route.length) - 8, 3):
		line.append(route.at(s) * Vector3(-1.9 if backwards else 1.9, 0, 0))
	if backwards:
		line.reverse()
	return line


func _drive(buggy: Buggy, title: String, line: PackedVector3Array, pace: float) -> void:
	var ahead := line[1] - line[0]
	var start := Vector3(line[0].x, region.height_at(line[0].x, line[0].z) + 0.06, line[0].z)
	buggy.global_transform = Transform3D(Basis(Vector3.UP, atan2(-ahead.x, -ahead.z)), TEST_AT + start)
	buggy.settle()
	buggy.handbrake = false
	_crashes = 0
	var next := 1
	var top := 0.0
	var wide := 0.0
	var airborne := 0
	var tilt := 1.0
	var still := 0
	var clock := 0
	while next < line.size() and clock < 60 * 150 and still < 240:
		var local := buggy.global_position - TEST_AT
		var flat := Vector2(local.x, local.z)
		var reach := clampf(absf(buggy.speed) * 0.55, 3.5, 15.0)
		while next < line.size() and flat.distance_to(Vector2(line[next].x, line[next].z)) < reach:
			next += 1
		if next >= line.size():
			break
		var b := Vector2(line[next].x, line[next].z)
		if line.size() > 20:
			var near := INF
			for i in range(maxi(next - 9, 0), next):
				near = minf(near, flat.distance_to(Geometry2D.get_closest_point_to_segment(flat, Vector2(line[i].x, line[i].z), Vector2(line[i + 1].x, line[i + 1].z))))
			wide = maxf(wide, near)
		_steer(buggy, Vector2(b.x - flat.x, b.y - flat.y), pace)
		await get_tree().physics_frame
		clock += 1
		top = maxf(top, buggy.speed)
		tilt = minf(tilt, buggy.global_basis.y.y)
		airborne += 1 if buggy.wheels_down < 2 else 0
		still = still + 1 if absf(buggy.speed) < 0.4 else 0
	var ended := buggy.global_position - TEST_AT
	buggy.autopilot = [0.0, 1.0, 0.0, false]
	await _ticks(90)
	ok("a buggy drives " + title, next >= line.size() and _crashes == 0 and tilt > 0.9 and wide < 1.9 and airborne < 20, "%.0f s, %.0f mph top, %.1f m off line, %d ticks off its wheels, leaned %d degrees, %d crashes%s, ends %s" % [clock / 60.0, top * MPH, wide, airborne, rad_to_deg(acos(clampf(tilt, -1.0, 1.0))), _crashes, " at %s" % _crash_at if _crashes else "", ended])


## Sets the pedals and wheel for a point this far away on the map.
func _steer(buggy: Buggy, away: Vector2, pace: float) -> void:
	var way := buggy.global_basis.inverse() * Vector3(away.x, 0, away.y)
	var turn := atan2(way.x, -way.z)
	var target := pace * clampf(1.15 - absf(turn) * 1.1, 0.35, 1.0)
	buggy.autopilot = [clampf((target - buggy.speed) * 0.5, 0.0, 1.0), clampf((buggy.speed - target - 1.0) * 0.3, 0.0, 1.0), _wheel(turn, way.length(), buggy.speed), false]


## How far to turn the wheel for the arc that passes through a point ahead.
static func _wheel(turn: float, away: float, speed: float) -> float:
	var pace := maxf(absf(speed), 2.0)
	var most := minf(pace * tan(Buggy.LOCK_ANGLE) / Buggy.Model.WHEELBASE, Buggy.TURN_GRIP / pace)
	return clampf(2.0 * pace * sin(turn) / maxf(away, 2.0) / most, -1.0, 1.0)


## Aims at the drop on the outside of the cliff road, at speed.
func _ram(buggy: Buggy) -> void:
	var route: Layout.Route = region.land.highway
	var through: Array[String] = []
	var tried := 0
	for s in range(40, int(route.length) - 40, 60):
		var place := route.at(s)
		var aim := (-place.basis.z + place.basis.x * 0.75).normalized()
		buggy.global_transform = Transform3D(Basis.looking_at(aim, Vector3.UP), TEST_AT + place.origin + Vector3.UP * 0.06)
		buggy.settle()
		buggy.speed = 20.0
		buggy.velocity = aim * 20.0
		var low := place.origin.y
		for n in 200:
			buggy.autopilot = [0.8, 0.0, 0.0, false]
			await get_tree().physics_frame
			low = minf(low, buggy.global_position.y - TEST_AT.y)
		tried += 1
		if low < Layout.WADE - 0.6:
			through.append("%d m, down to %.1f" % [s, low])
	buggy.autopilot = [0.0, 1.0, 0.0, false]
	ok("ramming the seaward side never leaves the world", through.is_empty(), "%d tries %s" % [tried, through])


# Baking where zombies can walk

func _bake() -> void:
	_build(Vector3.ZERO)
	region.add_to_group("region_solid")
	# Zombies slide round a trunk well enough. Cutting each one out would make the mesh huge.
	for trunks in get_tree().get_nodes_in_group("region_trunks"):
		trunks.free()
	await get_tree().physics_frame
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(_blank(), source, region)
	var tiles := Node3D.new()
	tiles.name = "CoastalNav"
	var count := 0
	var low := Layout.SEA - 0.9
	for j in ceili(Layout.HALF * 2.0 / NAV_TILE):
		for i in ceili((Layout.EAST - Layout.WEST) / NAV_TILE):
			var mesh := _blank()
			mesh.border_size = NAV_CELL * 6.0
			var corner := Vector3(Layout.WEST + i * NAV_TILE, low, -Layout.HALF + j * NAV_TILE)
			var size := Vector3(minf(NAV_TILE, Layout.EAST - corner.x), 70.0, NAV_TILE)
			mesh.filter_baking_aabb = AABB(corner - Vector3(mesh.border_size, 0, mesh.border_size), size + Vector3(mesh.border_size, 0, mesh.border_size) * 2.0)
			NavigationServer3D.bake_from_source_geometry_data(mesh, source)
			if mesh.get_polygon_count() == 0:
				continue
			count += mesh.get_polygon_count()
			var tile := NavigationRegion3D.new()
			tile.name = "Tile_%d_%d" % [i, j]
			tile.navigation_mesh = mesh
			tiles.add_child(tile)
			tile.owner = tiles
	print("Navigation tiles: ", tiles.get_child_count(), ", polygons: ", count)
	var packed := PackedScene.new()
	packed.pack(tiles)
	print("Saved: ", error_string(ResourceSaver.save(packed, Region.NAV, ResourceSaver.FLAG_COMPRESS)))
	tiles.free()
	get_tree().quit()


func _blank() -> NavigationMesh:
	var mesh := NavigationMesh.new()
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = 1
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	mesh.geometry_source_group_name = &"region_solid"
	mesh.cell_size = NAV_CELL
	mesh.agent_radius = 0.5
	mesh.agent_height = 2.0
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 40.0
	mesh.region_min_size = 12.0
	mesh.detail_sample_distance = 16.0
	mesh.detail_sample_max_error = 16.0
	return mesh


# Pictures

## Each still: file name, camera, what it looks at and the field of view.
const STILLS: Array = [
	["01_coastal_highway", Vector3(30.6, 7.0, -377.0), Vector3(12.0, 2.0, -318.0), 55.0],
	["02_container_port", Vector3(74.0, 4.0, 86.0), Vector3(-10.0, -1.0, -6.0), 50.0],
	["03_lighthouse_and_freighter", Vector3(26.0, 13.0, 92.0), Vector3(-14.0, 2.0, 240.0), 58.0],
	["04_harbor_overview", Vector3(-290.0, 190.0, 350.0), Vector3(40.0, -34.0, -20.0), 64.0],
]


func _lens(wide := 60.0) -> Camera3D:
	var lens := Camera3D.new()
	lens.far = 4000.0
	lens.fov = wide
	add_child(lens)
	lens.current = true
	return lens


## People and cars for scale.
func _cast() -> void:
	var land: Layout = region.land
	_add_player()
	player.global_position = HOME + Vector3(23.4, 4.1, -362.5)
	player.look_yaw = deg_to_rad(170.0)
	_park(region.global_transform * land.highway.at(land.highway.nearest(Vector2(24, -350)) * land.highway.spacing()).translated_local(Vector3(1.9, 0.03, 0)))
	for spot: Dictionary in details["vehicle_spawns"]:
		_park(spot["transform"])


func _stills(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	_cast()
	var lens := _lens()
	await _ticks(30)
	for shot: Array in STILLS:
		lens.fov = shot[3]
		lens.look_at_from_position(HOME + shot[1], HOME + shot[2])
		if shot[0].begins_with("04"):
			# The haze is thinned to see a kilometre of coast from the air.
			for air: WorldEnvironment in find_children("*", "WorldEnvironment", false, false):
				air.environment.fog_density *= 0.5
		for i in 5:
			await get_tree().process_frame
		var shown := get_viewport().get_texture().get_image()
		print(shot[0], " ", error_string(shown.save_png(folder.path_join(shot[0] + ".png"))), " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()


## Three shots for --write-movie at 30 frames a second: driving the coast road and running down
## a container lane, both through the game's own cameras, then a slide past the freighter.
## Prints the frames each shot starts and ends on, for cutting.
func _film() -> void:
	_cast()
	_add_rig()
	var buggy := buggies[0]
	await _ticks(20)
	buggy.enter_seat(player, 0)
	buggy.work("ignition", buggy.sync.my_id())
	await _ticks(90)
	var coast := _lane(region.land.highway, false).slice(24)
	_put(buggy, coast, 21.0)
	buggy.hud.visible = false
	await _ticks(20)
	print("drive from ", Engine.get_frames_drawn())
	await _follow(buggy, coast, 24.0, 5.0)
	print("drive to ", Engine.get_frames_drawn())
	buggy.autopilot = [0.0, 1.0, 0.0, true]
	buggy.speed = 0.0
	buggy.velocity = Vector3.ZERO
	await _ticks(2)
	buggy.exit_vehicle(player)
	_stand(Vector3(2, 0, 8), 90.0)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _ticks(40)
	print("run from ", Engine.get_frames_drawn())
	await _ticks(260)
	print("run to ", Engine.get_frames_drawn())
	Input.action_release("move_forward")
	Input.action_release("sprint")
	var lens := _lens(60.0)
	print("slide from ", Engine.get_frames_drawn() + 2)
	for tick in 300:
		var done := smoothstep(0.0, 1.0, tick / 300.0)
		lens.look_at_from_position(HOME + Vector3(62, 7, 100).lerp(Vector3(8, 13, 100), done), HOME + Vector3(4, -4, 184).lerp(Vector3(-34, 5, 240), done))
		await get_tree().physics_frame
	print("slide to ", Engine.get_frames_drawn())
	get_tree().quit()


func _stand(spot: Vector3, heading: float) -> void:
	player.global_position = HOME + Vector3(spot.x, region.height_at(spot.x, spot.z) + 0.05, spot.z)
	player.velocity = Vector3.ZERO
	player.look_yaw = deg_to_rad(heading)
	rig.yaw = player.look_yaw


func _put(buggy: Buggy, line: PackedVector3Array, pace: float) -> void:
	var ahead := (line[1] - line[0]).normalized()
	buggy.global_transform = Transform3D(Basis.looking_at(Vector3(ahead.x, 0, ahead.z), Vector3.UP), HOME + Vector3(line[0].x, region.height_at(line[0].x, line[0].z) + 0.06, line[0].z))
	buggy.settle()
	buggy.handbrake = false
	buggy.speed = pace
	buggy.velocity = ahead * pace


func _follow(buggy: Buggy, line: PackedVector3Array, pace: float, seconds: float) -> void:
	var next := 1
	for tick in int(seconds * 60.0):
		var flat := Vector2(buggy.global_position.x, buggy.global_position.z)
		while next < line.size() - 1 and flat.distance_to(Vector2(line[next].x, line[next].z)) < clampf(buggy.speed * 0.55, 3.5, 15.0):
			next += 1
		_steer(buggy, Vector2(line[next].x, line[next].z) - flat, pace)
		await get_tree().physics_frame
