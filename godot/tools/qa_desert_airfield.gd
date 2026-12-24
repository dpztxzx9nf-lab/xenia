extends Node3D
## The red-rock desert and airfield on its own, with the real player, cameras and buggy.
##
##   Walk and drive around it:
##     godot --path godot res://tools/qa_desert_airfield.tscn -- --no-signin
##   Check it, and leave with exit code 1 if anything fails (always so without a screen):
##     godot --headless --fixed-fps 60 --path godot res://tools/qa_desert_airfield.tscn -- --no-signin
##     godot --path godot res://tools/qa_desert_airfield.tscn -- --no-signin --check
##   Take the still pictures, or play the camera walkthrough for --write-movie:
##     godot --path godot --resolution 1920x1080 res://tools/qa_desert_airfield.tscn -- --no-signin --shots=<folder>
##     godot --path godot --resolution 1920x1080 --fixed-fps 30 --write-movie <file.avi> res://tools/qa_desert_airfield.tscn -- --no-signin --film

const Region := preload("res://scripts/regions/desert_airfield/desert_airfield_region.gd")
const Land := preload("res://scripts/regions/desert_airfield/desert_land.gd")
const Atmosphere := preload("res://scripts/regions/desert_airfield/desert_atmosphere.gd")
const Buggy := preload("res://scripts/vehicles/drivable_buggy.gd")
const TOP := Vector3(0, Boot.PLANET_RADIUS, 0)
const BUILD_LIMIT := 12000  # Milliseconds. Only there to catch a build that has run away.

var info: Dictionary
var land: Land
var air: WorldEnvironment
var region: Node3D
var player: CharacterBody3D
var rig: Node3D
var buggy: Buggy
var build_ms := 0
var fails := 0


func _ready() -> void:
	var headless := DisplayServer.get_name() == "headless"
	var before := Time.get_ticks_msec()
	info = Region.build_region(self, TOP)
	build_ms = Time.get_ticks_msec() - before
	region = info["node"]
	land = region.land
	if not headless:
		_surroundings()
	_people()
	var shots := ""
	var film := false
	var check := headless
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--shots="):
			shots = argument.trim_prefix("--shots=")
		film = film or argument == "--film"
		check = check or argument == "--check"
	if shots != "":
		await _take_shots(shots)
		get_tree().quit()
	elif film:
		await _play_film()
		get_tree().quit()
	elif check:
		await _check_all()
		print("DONE fails=", fails)
		get_tree().quit(mini(fails, 1))


# The world around it, for the preview only

func _surroundings() -> void:
	add_child(Atmosphere.make_sun(150.0))
	air = WorldEnvironment.new()
	air.environment = Atmosphere.make_environment()
	add_child(air)
	# Open desert to the horizon with the highway running on across it, and far mesas.
	var sand := PlaneMesh.new()
	sand.size = Vector2(9000, 9000)
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("7E5844")
	paint.roughness = 1.0
	_backdrop(sand, paint, Vector3(0, -1.2, 0))
	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color("6B5F58")
	asphalt.roughness = 1.0
	for side: float in [-1.0, 1.0]:
		var strip := PlaneMesh.new()
		strip.size = Vector2(3500, Land.HIGHWAY * 2.0)
		_backdrop(strip, asphalt, Vector3(side * (Land.HALF.x + 1750.0), Land.DECK, 0))
		var bank := PlaneMesh.new()
		bank.size = Vector2(3500, 40)
		_backdrop(bank, paint, Vector3(side * (Land.HALF.x + 1750.0), -0.5, 0))
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color("8F4C36")
	rock.roughness = 1.0
	for i in 26:
		var way := TAU * i / 26.0 + dice.randf() * 0.15
		var block := CylinderMesh.new()
		var wide := dice.randf_range(90, 330)
		block.top_radius = wide
		block.bottom_radius = wide * 1.35
		block.height = dice.randf_range(70, 190)
		block.radial_segments = 14
		block.rings = 1
		_backdrop(block, rock, Vector3(cos(way), 0, sin(way)) * dice.randf_range(1700, 3300) + Vector3(0, block.height * 0.5 - 4.0, 0))


func _backdrop(mesh: Mesh, paint: Material, spot: Vector3) -> void:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = paint
	piece.position = TOP + spot
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)


func _people() -> void:
	player = load("res://scenes/player.tscn").instantiate()
	# As in open_world.gd: the usual margin is less than one position step this far out.
	player.safe_margin = 0.006
	add_child(player)
	rig = Node3D.new()
	rig.set_script(load("res://scripts/orbit_camera.gd"))
	var lens := Camera3D.new()
	lens.name = "Camera3D"
	lens.far = 9000.0
	lens.cull_mask = 1
	lens.current = true
	rig.add_child(lens)
	rig.target = player
	player.camera_rig = rig
	add_child(rig)
	buggy = Buggy.new()
	buggy.has_key = true
	buggy.local_player = player
	buggy.is_paved = info["is_paved"]
	add_child(buggy)
	park(info["vehicle_spawns"][0]["transform"])
	stand(_road_spot(186.0, 1.5))


func park(where: Transform3D) -> void:
	buggy.autopilot = []
	buggy.global_transform = Transform3D(where.basis, where.origin + Vector3(0, 0.05, 0))
	buggy.velocity = Vector3.ZERO
	buggy.speed = 0.0
	buggy.settle()


func stand(at: Vector3) -> void:
	player.global_position = at + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	player.spawn_point = player.global_position


## A spot in the region, on the ground or the deck, in the world.
func spot(x: float, z: float, lift := 0.0) -> Vector3:
	return region.to_global(Vector3(x, land.height_at(x, z) + lift, z))


func _road_spot(s: float, out := 0.0, lift := 0.0) -> Vector3:
	var where := land.highway.at(s)
	var at := where.origin + where.y * out
	return region.to_global(Vector3(at.x, land.highway.height(s) + Land.DECK + lift, at.y))


# Checks

func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _check_all() -> void:
	Engine.max_fps = 0
	await ticks(6)
	ok("the region builds", build_ms < BUILD_LIMIT, "%d ms, %d nodes" % [build_ms, region.find_children("*", "", true, false).size()])
	_check_solids()
	_check_same_on_a_server()
	_check_connectors()
	_check_road()
	_check_places()
	_check_containment()
	await _check_drive()
	await _check_hangar_drive()
	await _check_walks()
	if DisplayServer.get_name() != "headless":
		await _check_frames()


func _shapes(root: Node) -> Array[Node]:
	return root.find_children("*", "CollisionShape3D", true, false)


func _check_solids() -> void:
	var bad: Array[String] = []
	var kinds: Dictionary = {}
	for node: CollisionShape3D in _shapes(region):
		var form := node.shape
		var good := form != null and node.global_transform.is_finite() and node.get_parent() is StaticBody3D
		good = good and node.global_basis.get_scale().is_equal_approx(Vector3.ONE) and node.global_basis.determinant() > 0.0
		if form is BoxShape3D:
			good = good and form.size[form.size.min_axis_index()] > 0.0
		elif form is CylinderShape3D:
			good = good and form.radius > 0.0 and form.height > 0.0
		elif form is ConvexPolygonShape3D:
			good = good and form.points.size() >= 4
		elif form is ConcavePolygonShape3D:
			var faces: PackedVector3Array = form.get_faces()
			good = good and faces.size() >= 3 and faces.size() % 3 == 0
			for corner in faces:
				good = good and corner.is_finite()
		if form:
			kinds[form.get_class()] = kinds.get(form.get_class(), 0) + 1
		if not good:
			bad.append(str(node.get_path()))
	ok("every collider is valid", bad.is_empty() and not kinds.is_empty(), kinds if bad.is_empty() else bad.slice(0, 5))
	var off_layer := 0
	for body: Node in region.find_children("*", "StaticBody3D", true, false):
		off_layer += 0 if body.collision_layer & 1 and body.is_in_group(Region.NAV_GROUP) else 1
	ok("every body is on the world layer and in the navigation group", off_layer == 0, off_layer)


## A dedicated server builds without pictures. What anyone can touch has to be the same.
func _check_same_on_a_server() -> void:
	var other := Node3D.new()
	var bare: Node3D = Region.build_region_with(other, TOP, false)["node"]
	var drawn: Node3D = region
	var full := Node3D.new()
	if DisplayServer.get_name() == "headless":
		drawn = Region.build_region_with(full, TOP, true)["node"]
	var a := _shapes(bare)
	var b := _shapes(drawn)
	var same := a.size() == b.size()
	for i in mini(a.size(), b.size()):
		same = same and a[i].transform.is_equal_approx(b[i].transform) and a[i].shape.get_class() == b[i].shape.get_class()
		if a[i].shape is BoxShape3D and b[i].shape is BoxShape3D:
			same = same and a[i].shape.size.is_equal_approx(b[i].shape.size)
		elif a[i].shape is ConcavePolygonShape3D and b[i].shape is ConcavePolygonShape3D:
			same = same and a[i].shape.get_faces() == b[i].shape.get_faces()
	ok("solids are the same with and without pictures", same, "%d and %d" % [a.size(), b.size()])
	ok("a server draws nothing", bare.find_children("*", "GeometryInstance3D", true, false).is_empty())
	other.free()
	full.free()


## What a straight-down look finds below a point in the region, as (hit, height in the region).
func _drop(x: float, z: float, from := 140.0, to := -12.0) -> Vector2:
	var ray := PhysicsRayQueryParameters3D.create(region.to_global(Vector3(x, from, z)), region.to_global(Vector3(x, to, z)), 1)
	ray.exclude = [player.get_rid(), buggy.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return Vector2(1.0, region.to_local(hit["position"]).y) if hit else Vector2(0.0, -INF)


func _check_connectors() -> void:
	var ends: Array = info["connectors"]
	ok("the highway has two ends", ends.size() == 2)
	for end: Dictionary in ends:
		var frame: Transform3D = end["transform"]
		var at := region.to_local(frame.origin)
		var out := -frame.basis.z
		var side := signf(at.x)
		ok("%s connector is on the border, at deck height" % end["id"], absf(absf(at.x) - Land.HALF.x) < 0.01 and absf(at.z) < 0.01 and absf(at.y - Land.DECK) < 0.001, at)
		ok("%s connector leads straight out and level" % end["id"], out.distance_to(Vector3(side, 0, 0)) < 0.002 and absf(end["grade"]) < 0.002 and frame.basis.is_conformal(), out)
		var worst := 0.0
		for across: float in [-5.1, -2.5, 0.0, 2.5, 5.1]:
			for back: float in [0.3, 6.0, 12.0]:
				worst = maxf(worst, absf(_drop(at.x - side * back, across).y - Land.DECK))
		ok("%s connector meets a level deck %.1f m wide" % [end["id"], end["half_width"] * 2.0], worst < 0.01 and is_equal_approx(end["half_width"], 5.3), "off by %.4f m" % worst)


func _check_road() -> void:
	var road := land.highway
	var steepest := road.steepest()
	ok("highway grades are gentle", steepest < 0.075, "%.1f%% at most over %.0f m" % [steepest * 100.0, road.length])
	var worst := 0.0
	var kink := 0.0
	var unpaved := 0
	var blocked: Array[int] = []
	var space := get_world_3d().direct_space_state
	var room := BoxShape3D.new()
	room.size = Vector3(9.6, 3.6, 3.0)
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = room
	ask.collision_mask = 1
	ask.exclude = [player.get_rid(), buggy.get_rid()]
	var last := [NAN, NAN]
	var s := 1.0
	while s < road.length - 1.0:
		var where := road.at(s)
		for out: float in [-4.9, -1.9, 0.0, 1.9, 4.9]:
			var at := where.origin + where.y * out
			var hit := _drop(at.x, at.y, land.highway.height(s) + 3.0)
			worst = maxf(worst, absf(hit.y - road.height(s) - Land.DECK))
			unpaved += 0 if region.is_paved(region.to_global(Vector3(at.x, 0, at.y))) else 1
		var high := _drop(where.origin.x, where.origin.y, road.height(s) + 3.0).y
		if not is_nan(last[1]):
			kink = maxf(kink, absf(high - 2.0 * last[1] + last[0]))
		last = [last[1], high]
		ask.transform = region.global_transform * road.frame(s, Land.DECK + 2.1)
		if not space.intersect_shape(ask, 1).is_empty():
			blocked.append(int(s))
		s += 1.0
	ok("the deck is where the road says it is", worst < 0.03, "off by %.3f m at most" % worst)
	ok("nothing juts up from one metre to the next", kink < 0.02, "%.4f m" % kink)
	ok("both lanes are clear up to 3.9 m", blocked.is_empty(), blocked)
	ok("every lane counts as paved", unpaved == 0, unpaved)
	ok("open sand does not", not region.is_paved(spot(-10, -90)))
	var line: PackedVector3Array = info["roads"][0]["points"]
	ok("the map line runs from one end to the other", line[0].distance_to(info["connectors"][0]["transform"].origin) < 0.01 and line[-1].distance_to(info["connectors"][1]["transform"].origin) < 0.01, line.size())


func _clear(at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> bool:
	var room := BoxShape3D.new()
	room.size = size
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = room
	ask.collision_mask = 1
	ask.transform = Transform3D(turn, at)
	ask.exclude = [player.get_rid(), buggy.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(ask, 1).is_empty()


func _check_places() -> void:
	var box: AABB = info["bounds"]["aabb"]
	var play: Rect2 = info["bounds"]["playable"]
	var seen: Dictionary = {}
	var stray: Array[String] = []
	for poi: Dictionary in info["pois"]:
		var at: Vector3 = poi["position"]
		if seen.has(poi["id"]) or not box.has_point(at) or not play.has_point(Vector2(at.x, at.z)) or poi["radius"] <= 0.0 or not poi["color"] is Color:
			stray.append(poi["id"])
		seen[poi["id"]] = true
	ok("map markers are unique and inside the region", stray.is_empty() and seen.size() >= 8, stray if stray else seen.size())
	for ride: Dictionary in info["vehicle_spawns"]:
		var where: Transform3D = ride["transform"]
		var at := region.to_local(where.origin)
		var ground := _drop(at.x, at.z, at.y + 2.5)
		var free := _clear(where * Vector3(0, 1.15, 0), Vector3(2.0, 1.7, 3.8), where.basis) and _clear(where * Vector3(0, 1.25, -5.0), Vector3(2.0, 1.7, 7.0), where.basis)
		ok("%s has room for a buggy" % ride["id"], free and ground.x > 0.0 and absf(ground.y - at.y) < 0.12, at)
	for pack: Dictionary in info["zombie_spawns"]:
		var at: Vector3 = region.to_local(pack["position"])
		var good := 0
		for i in 12:
			var turn := TAU * i / 12.0
			var way := Vector2(cos(turn), sin(turn)) * float(pack["radius"]) * (0.35 if i % 3 == 0 else 0.85)
			var x := at.x + way.x
			var z := at.z + way.y
			var ground := _drop(x, z, at.y + 3.0)
			if ground.x > 0.0 and absf(ground.y - land.height_at(x, z)) < 0.15 and _clear(region.to_global(Vector3(x, ground.y + 1.15, z)), Vector3(0.7, 1.7, 0.7)):
				good += 1
		ok("%s has room for %d" % [pack["id"], pack["count"]], good >= 10 and seen.has(pack["poi"]), "%d of 12 spots" % good)


## Spreads out over the ground from both ends of the highway, the way someone on foot could,
## and makes sure the cliffs stop it everywhere but at the two connectors.
func _check_containment() -> void:
	const CELL := 2.0
	# Over one square: the 45 degrees a player can walk, which is also more than one can jump.
	const CLIMB := 2.05
	var wide := int(Land.HALF.x * 2.0 / CELL)
	var deep := int(Land.HALF.y * 2.0 / CELL)
	var heights := PackedFloat32Array()
	heights.resize(wide * deep)
	for j in deep:
		for i in wide:
			heights[j * wide + i] = _drop((i + 0.5) * CELL - Land.HALF.x, (j + 0.5) * CELL - Land.HALF.y).y
	var reached := PackedByteArray()
	reached.resize(wide * deep)
	var start := (deep / 2) * wide + 1
	var queue := PackedInt32Array([start])
	reached[start] = 1
	var head := 0
	var leaks: Array[Vector2] = []
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var i := cell % wide
		var j := cell / wide
		var at := Vector2((i + 0.5) * CELL - Land.HALF.x, (j + 0.5) * CELL - Land.HALF.y)
		if (i == 0 or i == wide - 1 or j == 0 or j == deep - 1) and not (absf(at.x) > Land.HALF.x - CELL and absf(at.y) < 36.0):
			leaks.append(at)
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var x := i + step.x
			var y := j + step.y
			if x < 0 or y < 0 or x >= wide or y >= deep:
				continue
			var next := y * wide + x
			if reached[next] == 0 and heights[next] - heights[cell] < CLIMB:
				reached[next] = 1
				queue.append(next)
	var over := (deep / 2) * wide + wide - 2
	ok("the road joins both ends", reached[over] == 1, "%d m2 can be reached" % int(queue.size() * CELL * CELL))
	ok("cliffs close every other way out", leaks.is_empty(), leaks.slice(0, 6))
	var holes := 0
	for high in heights:
		holes += 1 if high == -INF else 0
	ok("there is ground under every square", holes == 0, holes)


func _start_engine() -> void:
	buggy.autopilot = [0.0, 0.0, 0.0, false]
	if buggy.engine != Buggy.Engine_.ON:
		buggy.work("ignition", buggy.sync.my_id())
		await ticks(90)


## Steers towards a point on the road ahead and holds a speed, like a careful driver.
func _steer_along(ahead: Vector3, top: float) -> void:
	var local := buggy.global_transform.affine_inverse() * ahead
	# The turn that carries it through that point, as a share of what the buggy can do.
	var pace := maxf(buggy.speed, 1.0)
	var turn := 2.0 * pace * local.x / maxf(local.length_squared(), 1.0)
	var most := minf(pace / Buggy.Model.WHEELBASE * tan(Buggy.LOCK_ANGLE), Buggy.TURN_GRIP / pace)
	var steer := clampf(turn / most, -1.0, 1.0)
	buggy.autopilot = [1.0 if buggy.speed < top else 0.0, 1.0 if buggy.speed > top + 4.0 else 0.0, steer, false]


func _check_drive() -> void:
	var road := land.highway
	stand(spot(60, 20))
	for way: float in [1.0, -1.0]:
		var s := 6.0 if way > 0.0 else road.length - 6.0
		var from := road.frame(s, Land.DECK)
		from.origin = _road_spot(s, way * 1.9)
		if way < 0.0:
			from.basis = from.basis * Basis(Vector3.UP, PI)
		park(from)
		await _start_engine()
		var top := 0.0
		var stray := 0.0
		var jolt := 0.0
		var in_air := 0
		var was := buggy.velocity.y
		var count := 0
		while count < 4200:
			var at := region.to_local(buggy.global_position)
			var near := road.nearest(Vector2(at.x, at.z))
			if (way > 0.0 and near.y > road.length - 12.0) or (way < 0.0 and near.y < 12.0):
				break
			stray = maxf(stray, near.x)
			_steer_along(_road_spot(clampf(near.y + way * (7.0 + absf(buggy.speed) * 0.55), 0.0, road.length), way * 1.9), 25.0)
			await get_tree().physics_frame
			count += 1
			top = maxf(top, buggy.speed)
			jolt = maxf(jolt, absf(buggy.velocity.y - was))
			was = buggy.velocity.y
			in_air += 1 if buggy.wheels_down == 0 else 0
		var name_of := "west to east" if way > 0.0 else "east to west"
		ok("a buggy drives the highway %s" % name_of, count < 4200 and stray < 4.4 and in_air == 0, "%.0f s, %.0f mph top, %.1f m from the middle at most, %d ticks in the air" % [count / 60.0, top * 2.237, stray, in_air])
		ok("and the ride is smooth", jolt < 0.8, "%.2f m/s jolt at most" % jolt)


## From the highway through the gate, across the apron and in at one end of the hangar and
## out at the other.
func _check_hangar_drive() -> void:
	var line: Array[Vector2] = [Vector2(60, -44), Vector2(60, -16), Vector2(60, 30), Vector2(64, 66), Vector2(82, 82), Vector2(108, 82), Vector2(119, 66), Vector2(120, 45), Vector2(120, 25), Vector2(120, 6)]
	park(Transform3D(Basis(Vector3.UP, PI), spot(line[0].x, line[0].y)))
	await _start_engine()
	var next := 1
	var count := 0
	while next < line.size() and count < 3600:
		var at := region.to_local(buggy.global_position)
		if Vector2(at.x, at.z).distance_to(line[next]) < 5.0:
			next += 1
			continue
		_steer_along(spot(line[next].x, line[next].y), 8.5)
		await get_tree().physics_frame
		count += 1
	ok("a buggy drives in at the gate and right through the hangar", next == line.size(), "reached %d of %d, %s" % [next, line.size(), region.to_local(buggy.global_position)])
	buggy.autopilot = []


## Walks the real player from point to point. Each one is (x, height above the deck, z).
func _walk(points: Array, limit := 1500) -> String:
	stand(region.to_global(points[0]))
	await ticks(20)
	Input.action_press("move_forward")
	var next := 1
	var count := 0
	while next < points.size() and count < limit:
		var goal: Vector3 = points[next]
		var at := region.to_local(player.global_position)
		var gap := Vector2(goal.x - at.x, goal.z - at.z)
		if gap.length() < 0.35 and absf(goal.y - at.y) < 0.6:
			next += 1
			continue
		rig.yaw = atan2(-gap.x, -gap.y)
		player.look_yaw = rig.yaw
		await get_tree().physics_frame
		count += 1
	Input.action_release("move_forward")
	await ticks(4)
	return "" if next == points.size() else "stuck at %s on the way to %s" % [region.to_local(player.global_position), points[next]]


func _check_walks() -> void:
	park(info["vehicle_spawns"][0]["transform"])
	const D := Land.DECK
	var walks := {
		"walks into the diner and along the counter": [Vector3(44, D, -106), Vector3(44, D, -111), Vector3(44, 0.1, -114.5), Vector3(38, 0.1, -114.7)],
		"walks into the motel office": [Vector3(118, D, -92.4), Vector3(123.6, D, -92.5), Vector3(127, 0.1, -92.5), Vector3(129.4, 0.1, -96.0)],
		"walks into a motel room": [Vector3(78.3, D, -129.0), Vector3(78.3, D, -132.2), Vector3(78.3, D, -135.5), Vector3(78.6, D, -138.5)],
		"climbs to the motel's upper walkway": [Vector3(61.5, D, -131.98), Vector3(63.0, D, -131.98), Vector3(68.0, 3.0, -131.98), Vector3(70.0, 3.08, -131.9), Vector3(100.0, 3.08, -131.9), Vector3(122.0, 3.08, -131.9)],
		"walks out of the empty pool": [Vector3(88.0, -1.9, -117.5), Vector3(80.0, -1.1, -117.5), Vector3(73.0, 0.1, -117.5), Vector3(71.0, D, -117.5)],
		"climbs the control tower into the cab": [
			Vector3(24.9, D, 43.0), Vector3(24.9, D, 41.2), Vector3(24.9, 3.3, 35.4), Vector3(26.25, 3.3, 35.4), Vector3(26.25, 6.5, 41.6), Vector3(24.9, 6.5, 41.6),
			Vector3(24.9, 9.8, 35.4), Vector3(26.25, 9.8, 35.4), Vector3(26.25, 13.0, 41.75), Vector3(29.8, 13.0, 41.75), Vector3(29.8, 13.0, 39.0)],
		"walks round the lookout": [Vector3(30, 13.1, 41.8), Vector3(33.8, 13.0, 41.8), Vector3(33.8, 13.0, 34.2), Vector3(28.0, 13.0, 34.2)],
		"walks through the hangar": [Vector3(116, D, 62), Vector3(116, D, 40), Vector3(119, D, 14), Vector3(119, D, 7)],
	}
	for title: String in walks:
		var trouble: String = await _walk(walks[title])
		ok("someone " + title, trouble == "", trouble)


func _check_frames() -> void:
	for view: Array in _views():
		var lens := _look(view)
		for i in 8:
			await get_tree().process_frame
		var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		var triangles := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		var physics := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		ok("%s is cheap to draw" % view[0], calls < 900 and triangles < 1600000, "%d draw calls, %d triangles, %.2f ms physics, %.0f fps on %s" % [calls, triangles, physics, Performance.get_monitor(Performance.TIME_FPS), RenderingServer.get_video_adapter_name()])
		lens.queue_free()


# Pictures

## [name, camera (x, metres above the ground, z), looking at the same way, field of view]
func _views() -> Array:
	return [
		["01_canyon_highway", Vector3(-262, 3.1, 33.5), Vector3(-196, 6.5, 40), 62.0],
		["02_route66_motel_diner", Vector3(47, 3.2, -50), Vector3(61.5, 6.0, -100), 40.0],
		["03_desert_airfield_hangar", Vector3(16, 10.0, 172), Vector3(75, 2.5, 60), 43.0],
		["04_desert_overview", Vector3(-270, 440, 480), Vector3(-42, -10, 5), 47.0],
	]


func _look(view: Array) -> Camera3D:
	var lens := Camera3D.new()
	lens.far = 9000.0
	lens.fov = view[3]
	add_child(lens)
	var from: Vector3 = view[1]
	var to: Vector3 = view[2]
	lens.global_position = spot(from.x, from.z, from.y)
	lens.look_at(spot(to.x, to.z, to.y))
	lens.current = true
	return lens


func _pose_for(name_of: String) -> void:
	player.show()
	match name_of:
		"01_canyon_highway":
			park(Transform3D(land.highway.frame(178.0).basis, _road_spot(178.0, 1.9)))
			stand(_road_spot(174.5, 4.6))
			player.look_yaw = PI
		"02_route66_motel_diner":
			park(Transform3D(Basis(Vector3.UP, deg_to_rad(-38.0)), spot(54.5, -74)))
			stand(spot(52.0, -73.5))
		"03_desert_airfield_hangar":
			park(Transform3D(Basis(Vector3.UP, deg_to_rad(-48.0)), spot(42, 141)))
			stand(spot(39.2, 141.5))
		"04_desert_overview":
			# From a kilometre up the haze would be all there is to see.
			air.environment.fog_density = 0.0001
			_name_places()


## Labels for the aerial picture, straight from what the region returns.
func _name_places() -> void:
	for poi: Dictionary in info["pois"]:
		if poi["id"] in ["desert_canyon", "desert_motel", "desert_hangar", "desert_tower", "desert_runway", "desert_radar"]:
			_label(poi["title"], poi["position"], 30.0)
	for end: Dictionary in info["connectors"]:
		_label("%s connector" % String(end["id"]).capitalize(), end["transform"].origin, 62.0)


func _label(text: String, at: Vector3, high: float) -> void:
	var tag := Label3D.new()
	tag.text = text
	tag.font_size = 36
	tag.outline_size = 14
	tag.fixed_size = true
	tag.pixel_size = 0.00075
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.position = at + Vector3(0, high, 0)
	add_child(tag)
	var pole := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.5
	rod.bottom_radius = 0.5
	rod.height = high - 6.0
	pole.mesh = rod
	pole.position = at + Vector3(0, rod.height * 0.5, 0)
	add_child(pole)


func _hide_hud() -> void:
	for layer in find_children("*", "CanvasLayer", true, false):
		layer.hide()
	if buggy.hud:
		buggy.hud.hide()


func _take_shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	for view: Array in _views():
		_pose_for(view[0])
		var lens := _look(view)
		await ticks(50)
		_hide_hud()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var file := folder.path_join(view[0] + ".png")
		get_viewport().get_texture().get_image().save_png(file)
		print("saved ", view[0], "  ", int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), " draw calls, ", int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), " triangles")
		lens.queue_free()


## About fourteen seconds: down the canyon behind a buggy, past the motel, into the hangar and
## up over all of it.
func _play_film() -> void:
	var lens := Camera3D.new()
	lens.far = 9000.0
	add_child(lens)
	lens.current = true
	stand(_road_spot(262.0, 6.6))
	park(Transform3D(land.highway.frame(150.0).basis, _road_spot(150.0, 1.9)))
	await _start_engine()
	lens.fov = 66.0
	await _film_drive(lens, 4.4)
	stand(spot(66.5, -88))
	park(Transform3D(Basis(Vector3.UP, deg_to_rad(-30.0)), spot(70, -91)))
	await _film_glide(lens, 3.2, [Vector3(45, 2.6, -76), Vector3(60, 3.4, -84), Vector3(74, 4.0, -95)], [Vector3(66, 5.5, -92), Vector3(84, 4.0, -122), Vector3(104, 3.6, -133)], 68.0)
	park(Transform3D(Basis.IDENTITY, spot(120, 92)))
	stand(spot(112, 60))
	await _start_engine()
	await _film_hangar(lens, 3.4)
	await _film_glide(lens, 3.4, [Vector3(-90, 60, 190), Vector3(-190, 150, 280), Vector3(-310, 250, 370)], [Vector3(70, 0, 20), Vector3(50, 0, 0), Vector3(20, 0, -10)], 56.0)


func _film_drive(lens: Camera3D, seconds: float) -> void:
	for i in int(seconds * 60.0):
		var at := region.to_local(buggy.global_position)
		var near := land.highway.nearest(Vector2(at.x, at.z))
		_steer_along(_road_spot(near.y + 8.0 + buggy.speed * 0.5, 1.9), 24.0)
		var swing := lerpf(4.0, -1.2, smoothstep(0.0, 1.0, i / (seconds * 60.0)))
		var want := _road_spot(maxf(near.y - 8.5, 0.0), swing, 2.4)
		lens.global_position = want if i == 0 else lens.global_position.lerp(want, 0.14)
		lens.look_at(_road_spot(near.y + 14.0, 0.8, 2.2))
		await get_tree().physics_frame


func _film_hangar(lens: Camera3D, seconds: float) -> void:
	for i in int(seconds * 60.0):
		_steer_along(spot(120, region.to_local(buggy.global_position).z - 12.0), 13.0)
		var at := region.to_local(buggy.global_position)
		var t := smoothstep(0.0, 1.0, i / (seconds * 60.0))
		lens.global_position = spot(lerpf(110.0, 117.5, t), maxf(at.z + 9.5, 30.0), lerpf(3.4, 2.5, t))
		lens.look_at(region.to_global(Vector3(lerpf(121.0, 120.0, t), lerpf(4.2, 2.4, t), at.z - 8.0)))
		await get_tree().physics_frame


func _film_glide(lens: Camera3D, seconds: float, path: Array, looks: Array, wide: float) -> void:
	lens.fov = wide
	for i in int(seconds * 60.0):
		var t := smoothstep(-0.12, 1.12, i / (seconds * 60.0))
		var from: Vector3 = (path[0] as Vector3).lerp(path[1], t).lerp((path[1] as Vector3).lerp(path[2], t), t)
		var to: Vector3 = (looks[0] as Vector3).lerp(looks[1], t).lerp((looks[1] as Vector3).lerp(looks[2], t), t)
		lens.global_position = region.to_global(from)
		lens.look_at(region.to_global(to))
		await get_tree().physics_frame
