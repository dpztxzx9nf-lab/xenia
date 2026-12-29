extends Node3D
## Looks after the WorldField without the game around it.
##
##   -- --check-worldfield            measure everything and exit 0 or 1
##   -- --capture-worldfield=<dir>    render the four macro views and exit
##   (nothing)                        fly around: WASD, Q/E, mouse, Shift

const VIEWS: Array[Dictionary] = [
	{"file": "01_macro_valley_vista.png", "road": &"valley_highway", "along": 0.2, "side": -2.4, "up": 2.6,
		"look": Vector3(300, 330, -5200), "fov": 33.0},
	{"file": "02_mountain_switchback_summit.png", "at": Vector3(1400, 30, -4600), "look": Vector3(1290, -230, -2500), "fov": 60.0},
	{"file": "03_red_mesa_expanse.png", "road": &"red_mesa_highway", "along": 0.3, "side": 3.0, "up": 9.0,
		"look": Vector3(7200, 110, 0), "fov": 60.0},
	{"file": "04_coastal_headland_bay.png", "road": &"coast_highway", "along": 0.8, "side": 16.0, "up": 32.0,
		"look": Vector3(-400, -120, 3900), "fov": 62.0},
]
const CHECKS := 37
const SKY_TOP := Color("2f7fd0")
const SKY_LOW := Color("b9dcef")
## Every kind of thing a tile may hold, and nothing taller than a tree. A backdrop would
## have to be on this list.
const TILE_PARTS: Array[StringName] = [&"pine", &"pine_far", &"oak", &"oak_far", &"cactus", &"bush", &"sage", &"rock",
	&"red_rock", &"tuft", &"pole", &"rail", &"fence", &"sign", &"wires"]

var field: WorldField
var origin := WorldOrigin.new()
var streamer: WorldTerrainStreamer
var camera: Camera3D
var _failed := 0
var _measured := 0


func _ready() -> void:
	var check := false
	var folder := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--check-worldfield":
			check = true
		elif arg.begins_with("--capture-worldfield="):
			folder = arg.trim_prefix("--capture-worldfield=")
	set_process(false)
	set_process_unhandled_input(false)
	field = WorldField.new()
	if check:
		await _check()
		# A check that stops on a script error reports nothing, which must not pass.
		if _measured != CHECKS:
			_verify("every check ran", false, "%d of %d" % [_measured, CHECKS])
		print("WORLDFIELD CHECK %s" % ("passed" if _failed == 0 else "FAILED: %d" % _failed))
		await _leave(int(_failed > 0))
		return
	_light()
	streamer = WorldTerrainStreamer.new()
	add_child(streamer)
	streamer.setup(field, origin)
	if folder != "":
		await _leave(await _capture(folder))
		return
	_look_from({"road": &"valley_highway", "along": 0.05, "side": 0.0, "up": 6.0, "look": Vector3(400, 150, -5000), "fov": 65.0})
	set_process(true)
	set_process_unhandled_input(true)


func _leave(code: int) -> void:
	if streamer:
		streamer.queue_free()
		await get_tree().process_frame
	WorldShapes.clear()
	get_tree().quit(code)


# Looking

func _light() -> void:
	var paint := ProceduralSkyMaterial.new()
	paint.sky_top_color = SKY_TOP
	paint.sky_horizon_color = SKY_LOW
	paint.sky_curve = 0.12
	paint.ground_horizon_color = SKY_LOW
	paint.ground_bottom_color = SKY_LOW
	var sky := Sky.new()
	sky.sky_material = paint
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a9c4e6")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	# Haze that closes just inside the last ring, so terrain ends in air and not at an edge.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = SKY_LOW
	env.fog_light_energy = 1.0
	env.fog_sky_affect = 0.0
	env.fog_density = 1.0
	env.fog_depth_begin = 1500.0
	env.fog_depth_end = WorldTerrainStreamer.SIGHT
	env.fog_depth_curve = 1.25
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("fff1d2")
	sun.light_energy = 0.62
	sun.rotation_degrees = Vector3(-38.0, 62.0, 0.0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 420.0
	add_child(sun)
	camera = Camera3D.new()
	# The far clip needs a near one that leaves the depth buffer some precision out there.
	camera.near = 0.5
	camera.far = 20000.0
	add_child(camera)
	camera.make_current()


## Stand somewhere: beside a road, or `at` a place with y measured from the ground.
func _look_from(view: Dictionary) -> void:
	var x := 0.0
	var z := 0.0
	var y := 0.0
	if view.has("road"):
		var road := field.roads.line(view["road"])
		var i: int = road["first"] + int((road["count"] - 1) * view["along"])
		var out := field.roads.side(i)
		x = field.roads.px[i] + out.x * view["side"]
		z = field.roads.pz[i] + out.z * view["side"]
		y = field.height_at(x, z) + view["up"]
	else:
		var at: Vector3 = view["at"]
		x = at.x
		z = at.z
		y = field.height_at(x, z) + at.y
	origin.maybe_recenter_at(x, z)
	camera.position = origin.to_local(x, y, z)
	camera.fov = view["fov"]
	camera.look_at(origin.world_to_local(view["look"]))
	streamer.set_view(x, z)


func _capture(folder: String) -> int:
	if DisplayServer.get_name() == "headless":
		push_error("Capturing needs a display; use xvfb-run on a server.")
		return 1
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Could not make the capture folder.")
		return 1
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	for view in VIEWS:
		var from := Time.get_ticks_msec()
		_look_from(view)
		streamer.flush()
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image.get_size() != Vector2i(1280, 720):
			image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		if image.save_png(folder.path_join(view["file"])) != OK:
			push_error("Could not save %s" % view["file"])
			return 1
		print("captured %s in %d ms, %d tiles" % [view["file"], Time.get_ticks_msec() - from, streamer.get_child_count()])
	return 0


func _process(delta: float) -> void:
	var push := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var speed := 400.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 40.0
	camera.position += camera.basis * push * speed * delta
	var x := origin.world_x(camera.position.x)
	var z := origin.world_z(camera.position.z)
	camera.position.y = maxf(camera.position.y, maxf(field.height_at(x, z), WorldField.SEA) + 1.7)
	if origin.maybe_recenter_at(x, z):
		camera.position = origin.to_local(x, camera.position.y, z)
	streamer.set_view(x, z)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask != 0:
		camera.rotation.y -= event.relative.x * 0.004
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.004, -1.5, 1.5)


# Checking

func _verify(what: String, good: bool, detail := "") -> void:
	_measured += 1
	if not good:
		_failed += 1
	print("%s  %s%s" % ["ok  " if good else "FAIL", what, "  (%s)" % detail if detail != "" else ""])


func _check() -> void:
	_check_same()
	_check_seamless()
	_check_biomes()
	_check_places()
	_check_roads()
	_check_climbs()
	_check_rings()
	_check_origin()
	await _check_solid()


func _check_same() -> void:
	var other := WorldField.new()
	var spots: Array[Vector2] = []
	for reach: float in [500.0, 4000.0, 8000.0, 12000.0, 22000.0, 60000.0]:
		for k in 60:
			spots.append(Vector2(cos(k * 0.7) * reach + k * 3.7, sin(k * 1.1) * reach - k * 5.3))
		spots.append_array([Vector2(reach, reach), Vector2(-reach, reach), Vector2(reach, -reach), Vector2(-reach, -reach)] as Array[Vector2])
	var here := PackedFloat64Array()
	var there := PackedFloat64Array()
	there.resize(spots.size())
	for spot in spots:
		here.append(field.height_at(spot.x, spot.y))
	# The other copy answers in another order and on worker threads, as the streamer does.
	var ask := func(k: int) -> void:
		var i := spots.size() - 1 - k
		there[i] = other.height_at(spots[i].x, spots[i].y)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(ask, spots.size()))
	var same := here.size() == there.size()
	for i in here.size():
		same = same and here[i] == there[i] and is_finite(here[i])
	_verify("two worlds agree to the last bit out to 60 km", same, "%d places, digest %d" % [spots.size(), hash(here)])


func _check_seamless() -> void:
	# No step, wall or edge: walk out through the core's border and far beyond it.
	# A cliff is steep but keeps shrinking as you look closer; a tear does not.
	var worst := 0.0
	var torn := 0
	var level := 0
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2(0.7, 0.7), Vector2(-0.7, -0.7)]:
		var before := field.height_at(way.x * 6500.0, way.y * 6500.0)
		var flat := 0
		for k in range(1, 8000):
			var far := 6500.0 + k * 2.0
			var h := field.height_at(way.x * far, way.y * far)
			worst = maxf(worst, absf(h - before))
			if absf(h - before) > 2.0:
				for part in 100:
					var at := far - 2.0 + part * 0.02
					torn += int(absf(field.height_at(way.x * at, way.y * at) - field.height_at(way.x * (at + 0.02), way.y * (at + 0.02))) > 0.3)
			flat = flat + 1 if absf(h - before) < 0.00001 and h > 0.0 else 0
			level = maxi(level, flat)
			before = h
	_verify("the land runs on unbroken from 6.5 to 22.5 km", torn == 0 and worst < 14.0 and level < 20, "largest rise %.2f m in 2 m" % worst)


func _check_biomes() -> void:
	var share := {}
	var sums := true
	for j in 65:
		for i in 65:
			var x := -8000.0 + i * 250.0
			var z := -8000.0 + j * 250.0
			var weights := field.biome_weights(x, z)
			sums = sums and absf(weights.x + weights.y + weights.z + weights.w - 1.0) < 0.0001
			var biome := field.primary_biome(x, z)
			share[biome] = share.get(biome, 0) + 1
	_verify("four biomes, each over 20 square km", sums and share.size() == 4 and share.values().min() * 0.0625 > 20.0, str(share))
	# The town must not see everything at once.
	var pure := true
	for k in 64:
		for far: float in [200.0, 900.0, 1500.0]:
			pure = pure and field.primary_biome(cos(k * TAU / 64) * far, sin(k * TAU / 64) * far) == WorldField.Biome.VALLEY
	var alpine := INF
	for k in 200:
		if field.primary_biome(0.0, -k * 40.0) == WorldField.Biome.ALPINE:
			alpine = k * 40.0
			break
	_verify("the town is countryside for 1.5 km around", pure and alpine > 2300.0, "mountains begin %d m north" % alpine)


func _check_places() -> void:
	var least := INF
	var most := 0.0
	var level := true
	for a in field.pads:
		var nearest := INF
		for b in field.pads:
			if a["id"] != b["id"]:
				nearest = minf(nearest, Vector2(a["x"] - b["x"], a["z"] - b["z"]).length())
		least = minf(least, nearest)
		most = maxf(most, nearest)
		for k in 12:
			var out: Vector2 = Vector2.from_angle(k * TAU / 12.0) * a["inner"] * 0.9
			level = level and absf(field.graded_at(a["x"] + out.x, a["z"] + out.y) - a["height"]) < 0.01
	_verify("12 places, each 0.8 to 3.5 km from the next", field.pads.size() == 12 and least >= 800.0 and most <= 3500.0, "%d to %d m" % [least, most])
	_verify("every pad is level", level)


func _check_roads() -> void:
	var roads := field.roads
	for road in roads.lines:
		var steepest := 0.0
		var off := 0.0
		var first: int = road["first"]
		var length := 0.0
		var before := field.height_at(roads.px[first], roads.pz[first])
		# Measure the finished ground itself, four times a step, not the survey.
		for k in range(1, (road["count"] - 1) * 4 + 1):
			var i := mini(first + floori(k / 4.0), first + road["count"] - 2)
			var part := k / 4.0 - (i - first)
			var a := roads.point(i)
			var b := roads.point(i + 1)
			var h := field.height_at(lerpf(roads.px[i], roads.px[i + 1], part), lerpf(roads.pz[i], roads.pz[i + 1], part))
			var run := Vector2(b.x - a.x, b.z - a.z).length() / 4.0
			steepest = maxf(steepest, absf(h - before) / run)
			off = maxf(off, absf(h - lerpf(roads.py[i], roads.py[i + 1], part)))
			length += run
			before = h
		var limit := 0.08 if road["kind"] == WorldRoadSplines.Kind.HIGHWAY else 0.13
		var good := steepest < limit and off < 0.05
		if road["kind"] != WorldRoadSplines.Kind.FIRE_ROAD:
			good = good and length > 600.0 and length < 3700.0
		_verify("%s stays under %d%%" % [road["id"], roundi(limit * 100)], good, "%.1f%% over %d m" % [steepest * 100, length])
	var climb := roads.line(&"lookout_fire_road")
	var top: int = climb["first"] + climb["count"] - 1
	var lookout := field.poi(&"fire_lookout")
	var rise: float = roads.py[top] - field.poi(&"main_street")["height"]
	var there := Vector2(roads.px[top] - lookout["x"], roads.pz[top] - lookout["z"]).length() < 1.0
	_verify("the fire road reaches the lookout summit", there and rise > 320.0 and roads.py[top] > WorldField.SNOWLINE, "%d m above the town" % rise)
	# Pave the hairpins for real: across the full width there is no camber or step.
	var tilt := 0.0
	for i in range(climb["first"], top):
		var out := roads.side(i) * roads.half[i] * 0.95
		tilt = maxf(tilt, absf(field.height_at(roads.px[i] + out.x, roads.pz[i] + out.z) - field.height_at(roads.px[i] - out.x, roads.pz[i] - out.z)))
	_verify("its hairpins are level from edge to edge", tilt < 1.0, "%.2f m at worst" % tilt)


## Walk outwards from the town over every slope a person can stand on, and see which of
## the mountain range's summits that reaches.
func _check_climbs() -> void:
	const EACH := 16.0
	const WIDE := 720
	const DEEP := 520
	const LEFT := -5760.0
	const TOP := -7600.0
	var heights := PackedFloat32Array()
	heights.resize(WIDE * DEEP)
	var survey := func(j: int) -> void:
		for i in WIDE:
			heights[j * WIDE + i] = field.height_at(LEFT + i * EACH, TOP + j * EACH)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(survey, DEEP))
	var reached := PackedByteArray()
	reached.resize(WIDE * DEEP)
	var start := roundi(-TOP / EACH) * WIDE + roundi(-LEFT / EACH)
	var open := PackedInt32Array([start])
	reached[start] = 1
	while not open.is_empty():
		var at := open[-1]
		open.remove_at(open.size() - 1)
		var i := at % WIDE
		var j := floori(at / float(WIDE))
		for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
			if i + way.x < 0 or i + way.x >= WIDE or j + way.y < 0 or j + way.y >= DEEP:
				continue
			var next := (j + way.y) * WIDE + i + way.x
			# 40 degrees; a character can stand on 45.
			if reached[next] == 0 and absf(heights[next] - heights[at]) < 0.84 * EACH * Vector2(way).length():
				reached[next] = 1
				open.append(next)
	var peaks := 0
	var climbed := 0
	var tallest := 0.0
	for j in range(16, DEEP - 16):
		for i in range(16, WIDE - 16):
			var h := heights[j * WIDE + i]
			if h < 330.0:
				continue
			var top := h >= heights[j * WIDE + i + 1] and h >= heights[j * WIDE + i - 1]
			for b in range(-16, 17, 2) if top else []:
				for a in range(-16, 17, 2):
					if heights[(j + b) * WIDE + i + a] > h:
						top = false
						break
				if not top:
					break
			if top:
				peaks += 1
				climbed += reached[j * WIDE + i]
				if reached[j * WIDE + i] == 0:
					print("      cut off: %d, %d at %d m" % [LEFT + i * EACH, TOP + j * EACH, h])
				tallest = maxf(tallest, h)
	var above: float = tallest - field.poi(&"main_street")["height"]
	_verify("every summit in the range can be climbed on foot", peaks > 12 and climbed == peaks, "%d of %d" % [climbed, peaks])
	_verify("the range is tall", above > 320.0 and above < 540.0, "%d m above the town" % above)


## The rings around several places: no hole, no overlap, no crack deeper than a skirt,
## and every vertex to the horizon is the ground height_at() describes.
func _check_rings() -> void:
	var covered := true
	var cracks := 0.0
	var room := INF
	var honest := 0.0
	var parts := true
	var rings := {}
	var seams := 0
	for spot: Vector2 in [Vector2(200, -400), Vector2(1500, -4700), Vector2(4300, 100), Vector2(2300, 4700), Vector2(-14000, 21000)]:
		var plan := WorldTerrainStreamer.new()
		plan.field = field
		plan.origin = origin
		plan.collision_only = true
		plan._view_x = spot.x
		plan._view_z = spot.y
		plan._choose()
		var keys: Array[Vector3i] = []
		keys.assign(plan._wanted.keys())
		var tiles: Dictionary[Vector3i, WorldTile] = {}
		for key in keys:
			tiles[key] = WorldTile.new(key.x, key.y, key.z)
			rings[key.x] = rings.get(key.x, 0) + 1
		var measure := func(k: int) -> void: tiles[keys[k]]._sample(field, false)
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(measure, keys.size()))
		for k in 600:
			var out := Vector2.from_angle(k * 2.39996) * WorldTerrainStreamer.VIEW * sqrt(k / 600.0)
			covered = covered and _tiles_over(plan, spot.x + out.x, spot.y + out.y) == 1
		for key in keys:
			var tile := tiles[key]
			for at: Vector2i in [Vector2i(0, 0), Vector2i(tile.cells, 3), Vector2i(floori(tile.cells / 2.0), tile.cells)]:
				honest = maxf(honest, absf(tile.corner(at.x, at.y) - field.soil_at(tile.x + at.x * tile.step, tile.z + at.y * tile.step, tile.step * 1.45)))
			for side in 4:
				var other := _across_edge(plan, tile, side)
				if not tiles.has(other) or other.x < key.x:
					continue
				seams += 1
				for k in tile.cells * 2 + 1:
					var along := k * tile.step * 0.5
					var x := tile.x + ([0.0, tile.size, along, along][side] as float)
					var z := tile.z + ([along, along, 0.0, tile.size][side] as float)
					var gap := absf(tile.ground(x, z).x - tiles[other].ground(x, z).x)
					cracks = maxf(cracks, gap)
					room = minf(room, minf(WorldTile.SKIRT[key.x], WorldTile.SKIRT[other.x]) - gap)
		plan.free()
	_verify("Ring 0 to 3 cover the ground exactly once out to %.1f km" % (WorldTerrainStreamer.VIEW / 1000), covered and rings.size() == 4 and WorldTerrainStreamer.VIEW >= 8000.0, "tiles by ring %s" % rings)
	_verify("skirts are deeper than every seam between tiles", room > 0.0 and seams > 500, "%d seams, widest gap %.1f m, %.1f m to spare" % [seams, cracks, room])
	_verify("the horizon is real ground in every ring", honest < 0.001, "off by %.5f m" % honest)
	# Draw a tile of each kind of country and look at what is in it.
	var skirted := true
	for place: Vector3i in [Vector3i(0, 0, -5), Vector3i(0, 15, -46), Vector3i(1, 3, -12), Vector3i(1, 10, 0), Vector3i(1, 4, 10), Vector3i(2, 0, -4), Vector3i(3, 2, -3)]:
		var tile := WorldTile.new(place.x, place.y, place.z)
		tile.measure(field, false, true)
		for id in tile.props:
			parts = parts and TILE_PARTS.has(id)
			if id != &"wires":
				for spot: Transform3D in tile.props[id]:
					parts = parts and spot.basis.y.length() < 2.6 and spot.origin.y < field.soil_at(tile.middle_x + spot.origin.x, tile.middle_z + spot.origin.z) + 12.0
		var spots: PackedVector3Array = tile.land[Mesh.ARRAY_VERTEX]
		skirted = skirted and spots.size() == (tile.cells + 1) * (tile.cells + 1) + tile.cells * 4
	_verify("no backdrop: a tile holds only ground, water, road and roadside or plant pieces", parts)
	_verify("every tile hangs a skirt on all four edges", skirted)


static func _tiles_over(plan: WorldTerrainStreamer, x: float, z: float) -> int:
	var found := 0
	for ring in 4:
		var size := WorldTile.SIZE[ring]
		found += int(plan._wanted.has(Vector3i(ring, floori(x / size), floori(z / size))))
	return found


## The wanted tile past the west, east, north or south edge, of this ring or a coarser one.
static func _across_edge(plan: WorldTerrainStreamer, tile: WorldTile, side: int) -> Vector3i:
	var step: Vector2i = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)][side]
	var key := Vector3i(tile.level, tile.ix + step.x, tile.iz + step.y)
	while not plan._wanted.has(key) and key.x < 3:
		key = WorldTerrainStreamer.parent_of(key)
	return key


func _check_origin() -> void:
	var floating := WorldOrigin.new()
	var shifts: Array[Vector3] = []
	floating.recentered.connect(func(shift: Vector3) -> void: shifts.append(shift))
	var worst := 0.0
	var farthest := 0.0
	var x := 0.0
	var marker := floating.to_local(300.0, 5.0, -200.0)
	while x < 24000.0:
		x += 37.123
		var z := -x * 0.83
		if floating.maybe_recenter_at(x, z):
			marker += shifts[-1]
		var local := floating.to_local(x, 12.5, z)
		farthest = maxf(farthest, local.length())
		worst = maxf(worst, maxf(absf(floating.world_x(local.x) - x), absf(floating.world_z(local.z) - z)))
	var exact := marker.is_equal_approx(floating.to_local(300.0, 5.0, -200.0))
	var vectors := floating.local_to_world(floating.world_to_local(Vector3(20480.5, 3.0, -17408.25))).is_equal_approx(Vector3(20480.5, 3.0, -17408.25))
	_verify("the floating origin holds under 0.2 mm at 31 km", worst < 0.0002 and exact and vectors and shifts.size() > 8 and farthest < 2100.0, "%.6f m, %d moves" % [worst, shifts.size()])


## The solid world a dedicated server keeps, felt with rays.
func _check_solid() -> void:
	var floating := WorldOrigin.new()
	var server := WorldTerrainStreamer.new()
	add_child(server)
	server.setup(field, floating, true)
	var fire := field.roads.line(&"lookout_fire_road")
	var hairpin: int = fire["first"] + int(fire["count"] * 0.6)
	var focuses: Array[Vector2] = [Vector2(30, -300), Vector2(field.roads.px[hairpin], field.roads.pz[hairpin]), Vector2(1480, -4730), Vector2(4300, 60), Vector2(2400, 5080)]
	server.set_solid_focuses(focuses)
	server.flush()
	await _settle_physics()
	var felt := _feel(floating, focuses)
	_verify("collision matches height_at", felt[0] == 0 and felt[1] < 0.75 and felt[2] < 0.06, "%d misses, worst %.2f m, mean %.3f m of %d rays" % [felt[0], felt[1], felt[2], felt[3]])
	var apart := 0.0
	for spot in focuses:
		var tile := WorldTile.new(0, floori(spot.x / 96.0), floori(spot.y / 96.0))
		tile.measure(field, false, true)
		for k in 200:
			var x := tile.x + 96.0 * fposmod(k * 0.618034, 1.0)
			var z := tile.z + 96.0 * (k + 0.5) / 200.0
			if field.roads.gap_at(x, z) > WorldRoadSplines.SHOULDER + 0.1:
				apart = maxf(apart, absf(_ray(floating, x, z) - tile.ground(x, z).x))
	_verify("a client draws exactly the ground a server stands on", apart < 0.005, "%.4f m apart" % apart)
	var paved := _feel_road(floating, hairpin)
	_verify("the paving is solid where height_at says", paved < 0.1, "worst %.3f m on the switchbacks" % paved)
	var drawn := 0
	for node in server.find_children("*", "", true, false):
		drawn += int(node is VisualInstance3D)
	_verify("a collision-only world has nothing to draw", drawn == 0 and server._land_paint == null and server._tiles.is_empty(), "%d solid tiles" % server.get_child_count())
	# A long trip: the origin moves and the ground is still where it should be.
	var far: Array[Vector2] = [Vector2(20490, -17400)]
	floating.maybe_recenter_at(far[0].x, far[0].y)
	server.set_solid_focuses(far)
	server.flush()
	await _settle_physics()
	felt = _feel(floating, far)
	_verify("the ground is just as solid 26 km out", felt[0] == 0 and felt[1] < 0.75 and floating.to_local(far[0].x, 0, far[0].y).length() < 2000.0, "worst %.2f m" % felt[1])
	# Everything already standing moves with the origin.
	floating.maybe_recenter_at(far[0].x + 2300.0, far[0].y)
	await _settle_physics()
	felt = _feel(floating, far)
	_verify("standing ground follows a recentring", felt[0] == 0 and felt[1] < 0.75, "worst %.2f m" % felt[1])
	server.set_solid_focuses([] as Array[Vector2])
	await _settle_physics()
	_verify("ground nobody stands on is let go", server.get_child_count() == 0)
	server.queue_free()
	await get_tree().process_frame


func _settle_physics() -> void:
	for i in 3:
		await get_tree().physics_frame


func _ray(floating: WorldOrigin, x: float, z: float) -> float:
	var top := floating.to_local(x, 900.0, z)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 1200.0))
	return hit["position"].y if hit else NAN


## [misses, worst, mean, rays] against height_at around these places.
func _feel(floating: WorldOrigin, spots: Array[Vector2]) -> Array:
	var misses := 0
	var worst := 0.0
	var sum := 0.0
	var count := 0
	for spot in spots:
		for k in 220:
			var at := spot + Vector2.from_angle(k * 2.39996) * 120.0 * sqrt(k / 220.0)
			var y := _ray(floating, at.x, at.y)
			count += 1
			if is_nan(y):
				misses += 1
				continue
			var off := absf(y - field.height_at(at.x, at.y))
			if off > 0.75:
				print("      %.2f m off at %.1f, %.1f" % [off, at.x, at.y])
			worst = maxf(worst, off)
			sum += off
	return [misses, worst, sum / count, count]


func _feel_road(floating: WorldOrigin, middle: int) -> float:
	var worst := 0.0
	for i in range(middle - 12, middle + 12):
		var out := field.roads.side(i)
		for off: float in [-2.5, 0.0, 2.5]:
			var x := field.roads.px[i] + out.x * off
			var z := field.roads.pz[i] + out.z * off
			var y := _ray(floating, x, z)
			worst = maxf(worst, INF if is_nan(y) else absf(y - field.height_at(x, z)))
	return worst
