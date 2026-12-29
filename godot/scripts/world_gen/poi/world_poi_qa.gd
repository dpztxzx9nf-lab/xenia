extends Node3D
## Looks after the landmarks on WorldField's pads without the game around them.
##
##   -- --check-poi                  check everything and exit 0 or 1
##   -- --check-poi=places           one part only: places, walks or stream
##   -- --capture-poi=<dir>          render the four preview views and exit
##   -- --capture-poi=<dir> --view=2 render one of them
##   -- --capture-poi=<dir> --eye=x,up,z,look x,y,z,fov   render from anywhere
##   (nothing)                       fly around: WASD, Q/E, mouse, Shift, 1 to 8 for a pad

const Density := preload("res://scripts/world_gen/density/density_plan.gd")

const SHOT := Vector2i(1600, 900)
## `at` is a world place with y measured from the ground; `look` is a plain world place.
const VIEWS: Array[Dictionary] = [
	{"file": "01_town_plaza.png", "at": Vector3(13, 8.5, 60), "look": Vector3(-27, 36, -6), "fov": 54.0},
	{"file": "02_mountain_lookout.png", "at": Vector3(1540, 15, -4785), "look": Vector3(1500, 398, -4742), "fov": 58.0},
	{"file": "03_mesa_airfield.png", "at": Vector3(5486, 11, -520), "look": Vector3(5385, 97, -574), "fov": 58.0},
	{"file": "04_kelp_harbor.png", "at": Vector3(566, 13, 3850), "look": Vector3(462, 8, 3742), "fov": 56.0},
]
const SKY_TOP := Color("2f7fd0")
const SKY_LOW := Color("b9dcef")
const PARTS: Array[StringName] = [&"places", &"walks", &"stream"]
## How many checks each part makes. One that stops on a script error makes fewer.
const CHECKS: Dictionary[StringName, int] = {&"places": 72, &"walks": 32, &"stream": 14}
## The game's own person, and the largest thing that should fit under a roof.
const PERSON := Vector2(0.32, 1.8)
const PACE := 4.5
const TRUCK := Vector3(2.4, 2.6, 5.6)

## Ways a person must be able to walk. `line` is in the frame of the building at `at`
## (x, z, yaw), measured from the pad; `end` is the height to finish at, over the pad.
const WALKS: Array[Dictionary] = [
	{"pad": &"main_street", "what": "off the street into the general store", "at": Vector3(-24.5, -31, 90), "line": [Vector2(0, 14), Vector2(0, 2.5)], "end": 0.1},
	{"pad": &"main_street", "what": "across the plaza into the town hall", "at": Vector3(-37, -2, 90), "line": [Vector2(6, 28), Vector2(6, 12.6), Vector2(0, 12.2), Vector2(0, 1)], "end": 0.1},
	{"pad": &"main_street", "what": "past the pumps into the gas station shop", "at": Vector3(-20, 43, 90), "line": [Vector2(8, 13), Vector2(8, -2), Vector2(0, -3), Vector2(0, -9)], "end": 0.1},
	{"pad": &"main_street", "what": "into the diner", "at": Vector3(30, 28, -90), "line": [Vector2(0, 16), Vector2(0, 1.5)], "end": 0.1},
	{"pad": &"main_street", "what": "up the motel stairs and along its gallery", "at": Vector3(40, 78, -90), "line": [Vector2(20, 4.45), Vector2(12, 4.5), Vector2(-12, 4.5)], "end": 3.3},
	{"pad": &"camp", "what": "into the camp store", "at": Vector3(24, -12, -90), "line": [Vector2(0, 13), Vector2(0, 0)], "end": NAN},
	{"pad": &"timber_lodge", "what": "over the deck into the timber lodge", "at": Vector3(-36, -6, 90), "line": [Vector2(0, 24), Vector2(0, 3)], "end": NAN},
	{"pad": &"fire_lookout", "what": "up four flights, round the lookout's deck and into its cab", "at": Vector3(5, -15, 90),
		"line": [Vector2(-5.5, 6.4), Vector2(2.95, 6.4), Vector2(2.95, 5.05), Vector2(-2.95, 5.05), Vector2(-2.95, 6.4), Vector2(2.95, 6.4), Vector2(2.95, 5.05), Vector2(-2.95, 5.05),
			Vector2(-2.95, 3.4), Vector2(-3.4, -3.4), Vector2(3.4, -3.4), Vector2(3.4, 3.4), Vector2(-0.95, 3.4), Vector2(-0.95, 1.2)], "end": 13.0},
	{"pad": &"fire_lookout", "what": "into the ranger lodge", "at": Vector3(27, 4, 135), "line": [Vector2(0, 14), Vector2(0, 2)], "end": NAN},
	{"pad": &"fire_lookout", "what": "onto the helipad", "at": Vector3(6, 24, 0), "line": [Vector2(-1, -12), Vector2(0, 0)], "end": 0.35, "hop": true},
	{"pad": &"desert_rose_motel", "what": "into the trading post", "at": Vector3(24, 30, 180), "line": [Vector2(0, 14), Vector2(0, 0)], "end": 0.1},
	{"pad": &"desert_rose_motel", "what": "into an open motel room and through to its bathroom", "at": Vector3(-26, -42, 0), "line": [Vector2(-9.9, 6), Vector2(-9.9, 2), Vector2(-9.9, -2.4)], "end": 0.1},
	{"pad": &"main_street", "what": "into an open room of the town motel", "at": Vector3(40, 78, -90), "line": [Vector2(-7.7, 6.4), Vector2(-7.7, 2), Vector2(-7.7, -2.4)], "end": 0.1},
	{"pad": &"millbrook", "what": "up the steps into the caboose", "at": Vector3(-90, -79, 0), "line": [Vector2(4.4, 4.05), Vector2(0, 4.05), Vector2(0, 0)], "end": 1.48},
	{"pad": &"millbrook", "what": "up the steps into the open box car", "at": Vector3(-90, -49, 0), "line": [Vector2(5, 0), Vector2(0, 0), Vector2(0, 3)], "end": 1.46},
	{"pad": &"desert_rose_motel", "what": "up to the desert motel's gallery", "at": Vector3(-26, -42, 0), "line": [Vector2(22, 4.45), Vector2(14.4, 4.5), Vector2(-14, 4.5)], "end": 3.3},
	{"pad": &"airfield", "what": "through a hangar from end to end", "at": Vector3(-68, -58, 0), "line": [Vector2(0, 26), Vector2(0, -28)], "end": 0.06},
	{"pad": &"airfield", "what": "into the flight office", "at": Vector3(-15.1, -52, 90), "line": [Vector2(-3.6, 7), Vector2(-3.6, 0.5)], "end": NAN},
	{"pad": &"airfield", "what": "up six flights to the control cab", "at": Vector3(8, -58, 0),
		"line": [Vector2(-5.5, 7.4), Vector2(2.9, 7.4), Vector2(2.9, 6.05), Vector2(-2.9, 6.05), Vector2(-2.9, 7.4), Vector2(2.9, 7.4), Vector2(2.9, 6.05), Vector2(-2.9, 6.05), Vector2(-2.9, 7.4), Vector2(2.9, 7.4), Vector2(2.9, 6.05), Vector2(-2.9, 6.05),
			Vector2(-2.9, 4.6), Vector2(0, 4.6), Vector2(0, 0.8)], "end": 19.2},
	{"pad": &"kelp_bay_port", "what": "down the harbour road and out to the pier head", "at": Vector3(0, 0, 0), "line": [Vector2(-4, 200), Vector2(-4, 262), Vector2(-20, 300), Vector2(-20, 440), Vector2(-20, 450)], "end": NAN, "sea": 3.5},
	{"pad": &"kelp_bay_port", "what": "up the ramp and through the warehouse", "at": Vector3(34, 282, 0), "line": [Vector2(-23, 10.2), Vector2(-14, 10.2), Vector2(0, 10.2), Vector2(0, -8), Vector2(0, -14)], "end": NAN, "sea": 3.5},
	{"pad": &"kelp_bay_port", "what": "down the slipway to the water", "at": Vector3(-88, 0, 0), "line": [Vector2(0, 234), Vector2(0, 300)], "end": NAN},
	{"pad": &"kelp_bay_port", "what": "along the breakwater to the harbour light", "at": Vector3(-114, 276, 0), "line": [Vector2(-5.9, -58), Vector2(-4.7, -46), Vector2(0.2, 2), Vector2(9.0, 87)], "end": NAN, "sea": 3.2},
	{"pad": &"lighthouse", "what": "into the keeper's cottage", "at": Vector3(30, 56, 210), "line": [Vector2(0, 13), Vector2(0, 0)], "end": NAN},
]
## Lanes a truck must fit down, in the same terms: from, to, and how high the lane is.
const LANES: Array[Dictionary] = [
	{"pad": &"main_street", "what": "both lanes of the gas station canopy", "at": Vector3(-20, 43, 90), "lines": [[Vector2(-11, 6.6), Vector2(11, 6.6)], [Vector2(-11, 1.4), Vector2(11, 1.4)]], "up": 0.1},
	{"pad": &"desert_rose_motel", "what": "both lanes of the desert gas station", "at": Vector3(-22, 27, 180), "lines": [[Vector2(-11, 6.6), Vector2(11, 6.6)], [Vector2(-11, 1.4), Vector2(11, 1.4)]], "up": 0.1},
	{"pad": &"airfield", "what": "two abreast through every hangar", "at": Vector3(0, -58, 0), "lines": [[Vector2(-108, 24), Vector2(-108, -24)], [Vector2(-100, 24), Vector2(-100, -24)], [Vector2(-72, 24), Vector2(-72, -24)], [Vector2(-64, 24), Vector2(-64, -24)], [Vector2(-36, 24), Vector2(-36, -24)], [Vector2(-28, 24), Vector2(-28, -24)]], "up": 0.06},
	{"pad": &"kelp_bay_port", "what": "down the main pier", "at": Vector3(-20, 0, 0), "lines": [[Vector2(0, 336), Vector2(0, 444)]], "sea": 3.5},
]

var field: WorldField
var origin := WorldOrigin.new()
var terrain: WorldTerrainStreamer
var places: PoiStreamer
var camera: Camera3D
var _failed := 0
var _measured := 0


func _ready() -> void:
	var check := ""
	var folder := ""
	var only := 0
	var eye := PackedFloat64Array()
	for arg in OS.get_cmdline_user_args():
		if arg == "--check-poi":
			check = "all"
		elif arg.begins_with("--check-poi="):
			check = arg.trim_prefix("--check-poi=")
		elif arg.begins_with("--capture-poi="):
			folder = arg.trim_prefix("--capture-poi=")
		elif arg.begins_with("--view="):
			only = arg.trim_prefix("--view=").to_int()
		elif arg.begins_with("--eye="):
			eye = arg.trim_prefix("--eye=").split_floats(",")
	set_process(false)
	set_process_unhandled_input(false)
	field = WorldField.new()
	if check != "":
		await _check(StringName(check))
		return
	_light()
	terrain = WorldTerrainStreamer.new()
	add_child(terrain)
	terrain.setup(field, origin)
	places = PoiStreamer.new()
	add_child(places)
	places.setup(field, origin)
	if folder != "":
		var views: Array[Dictionary] = VIEWS.duplicate()
		if eye.size() == 7:
			views = [{"file": "eye_%d.png" % only, "at": Vector3(eye[0], eye[1], eye[2]), "look": Vector3(eye[3], eye[4], eye[5]), "fov": eye[6]}]
			only = 0
		await _leave(await _capture(folder, views, only))
		return
	_look_from(VIEWS[0])
	set_process(true)
	set_process_unhandled_input(true)


func _leave(code: int) -> void:
	for node: Node in [places, terrain]:
		if node:
			node.queue_free()
	await get_tree().process_frame
	WorldShapes.clear()
	PoiMaterials.clear()
	get_tree().quit(code)


# Looking

## The same sky, haze and sun that world_field_qa uses.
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
	camera.near = 0.5
	camera.far = 20000.0
	add_child(camera)
	camera.make_current()


func _look_from(view: Dictionary) -> void:
	var at: Vector3 = view["at"]
	origin.maybe_recenter_at(at.x, at.z)
	camera.position = origin.to_local(at.x, maxf(field.height_at(at.x, at.z), WorldField.SEA) + at.y, at.z)
	camera.fov = view["fov"]
	camera.look_at(origin.world_to_local(view["look"]))
	terrain.set_view(at.x, at.z)
	places.set_view(at.x, at.z)


func _capture(folder: String, views: Array[Dictionary], only: int) -> int:
	if DisplayServer.get_name() == "headless":
		push_error("Capturing needs a display; use xvfb-run on a server.")
		return 1
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Could not make the capture folder.")
		return 1
	get_window().size = SHOT
	get_window().content_scale_size = SHOT
	get_viewport().msaa_3d = Viewport.MSAA_4X
	for i in views.size():
		if only > 0 and i != only - 1:
			continue
		var from := Time.get_ticks_msec()
		_look_from(views[i])
		terrain.flush()
		places.flush()
		for k in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image.get_size() != SHOT:
			image.resize(SHOT.x, SHOT.y, Image.INTERPOLATE_LANCZOS)
		if image.save_png(folder.path_join(views[i]["file"])) != OK:
			push_error("Could not save %s" % views[i]["file"])
			return 1
		print("captured %s in %d ms, %d draws, %d triangles" % [views[i]["file"], Time.get_ticks_msec() - from,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	return 0


func _process(delta: float) -> void:
	var push := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	camera.position += camera.basis * push * (300.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 25.0) * delta
	var x := origin.world_x(camera.position.x)
	var z := origin.world_z(camera.position.z)
	camera.position.y = maxf(camera.position.y, maxf(field.height_at(x, z), WorldField.SEA) + 1.0)
	if origin.maybe_recenter_at(x, z):
		camera.position = origin.to_local(x, camera.position.y, z)
	terrain.set_view(x, z)
	places.set_view(x, z)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask != 0:
		camera.rotation.y -= event.relative.x * 0.004
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.004, -1.5, 1.5)
	elif event is InputEventKey and event.pressed and event.physical_keycode >= KEY_1 and event.physical_keycode < KEY_1 + field.pads.size():
		var pad := field.pads[event.physical_keycode - KEY_1]
		_look_from({"at": Vector3(pad["x"] + 60.0, 14.0, pad["z"] + 70.0), "look": Vector3(pad["x"], pad["height"] + 6.0, pad["z"]), "fov": 65.0})


# Checking

func _check(which: StringName) -> void:
	for part in PARTS:
		if which != &"all" and which != part:
			continue
		_measured = 0
		match part:
			&"places": _check_places()
			&"walks": await _check_walks()
			&"stream": await _check_stream()
		# A check that stops on a script error reports nothing, which must not pass.
		if _measured != CHECKS[part]:
			_verify("every %s check ran" % part, false, "%d of %d" % [_measured, CHECKS[part]])
	if which != &"all" and not PARTS.has(which):
		_verify("there is a part called %s" % which, false)
	print("WORLD POI CHECK %s" % ("passed" if _failed == 0 else "FAILED: %d" % _failed))
	await _leave(int(_failed > 0))


func _verify(what: String, good: bool, detail := "") -> void:
	_measured += 1
	if not good:
		_failed += 1
	print("%s  %s%s" % ["ok  " if good else "FAIL", what, "  (%s)" % detail if detail != "" else ""])


# Every place, as it is worked out

func _check_places() -> void:
	var kits := {}
	for pad in field.pads:
		if PoiKits.SITES.has(pad["id"]):
			var kit: StringName = PoiKits.SITES[pad["id"]]["kit"]
			kits[kit] = kits.get(kit, 0) + 1
	_verify("all 14 pads have a place, two from each of the first 4 kits and one from each later one", field.pads.size() == 14 and PoiKits.SITES.size() == 14 and kits.size() == 10 and kits.values().count(2) == 4, str(kits))
	var built: Array[PoiBuilder] = []
	built.resize(field.pads.size())
	var results: Array[Dictionary] = []
	results.resize(field.pads.size())
	var work := func(i: int) -> void:
		built[i] = PoiKits.build(field, field.pads[i])
		results[i] = _inspect(field.pads[i], built[i])
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(work, field.pads.size()))
	var tallest := {}
	for i in field.pads.size():
		var id: StringName = field.pads[i]["id"]
		var r := results[i]
		_verify("%s: every tier is drawn, inside its reach" % id, r["tiers"] == 3 and r["far"] <= PoiKits.SITES[id]["reach"] and r["finite"], "%d triangles, %d solids, %.0f of %.0f m" % [r["triangles"], built[i].solids.size(), r["far"], PoiKits.SITES[id]["reach"]])
		_verify("%s: every foundation is seated in the ground" % id, r["seat"] >= 0.3 and r["proud"] <= 0.05 and built[i].footings.size() > 4, "%d footings, %.2f m deep at least, ground %.2f m under the floors, closest in %s" % [built[i].footings.size(), r["seat"], -r["proud"], r["worst"]])
		_verify("%s: nothing floats" % id, r["adrift"] == 0, "%d loose; %s" % [r["adrift"], r["loose"]] if r["adrift"] else "%d solids all carried" % built[i].solids.size())
		_verify("%s: roads and power poles are clear" % id, r["blocked"] == "", r["blocked"])
		_verify("%s: no tree or rock comes up through it" % id, r["overgrown"] == "", r["overgrown"])
		tallest[id] = r["skyline"]
	_verify("each landmark stands tall on the skyline", tallest.values().min() > 11.0 and tallest[&"main_street"] > 30.0 and tallest[&"lighthouse"] > 30.0 and tallest[&"airfield"] > 24.0 and tallest[&"fire_lookout"] > 18.0, str(tallest))


## Measure one place. Runs on a worker thread.
func _inspect(pad: Dictionary, b: PoiBuilder) -> Dictionary:
	var plan := PoiKits.SITES[pad["id"]]
	var middle: Vector2 = plan["middle"]
	var r := {"triangles": 0, "far": 0.0, "finite": true, "skyline": 0.0}
	var tiers := {}
	for key in b.bins:
		tiers[PoiBuilder.Tier.DETAIL if key == PoiBuilder.LEAVES else floori(key / 4.0)] = true
		r["triangles"] += floori(b.bins[key].order.size() / 3.0)
		for spot in b.bins[key].spots:
			r["far"] = maxf(r["far"], Vector2(spot.x, spot.z).distance_to(middle))
			r["finite"] = r["finite"] and spot.is_finite()
			if key < 4:
				r["skyline"] = maxf(r["skyline"], spot.y)
	r["tiers"] = tiers.size()
	# Against the ground itself, not what the builder thought it was.
	var seat := INF
	var proud := -INF
	for footing in b.footings:
		var spots: PackedFloat64Array = footing["spots"]
		for k in range(0, spots.size(), 2):
			var ground: float = field.height_at(spots[k], spots[k + 1])
			seat = minf(seat, ground - footing["foot"])
			if footing["floor"]:
				if ground - footing["top"] > proud:
					proud = ground - footing["top"]
					r["worst"] = footing["group"]
	r["seat"] = seat
	r["proud"] = proud
	_carried(pad, b, r)
	r["blocked"] = _roads_clear(pad, b, plan)
	r["overgrown"] = _clear_of_plants(pad, b, plan)
	return r


## Bounds of a solid, measured from the pad.
static func _bounds(solid: Dictionary) -> AABB:
	if solid.has("points"):
		var points: PackedVector3Array = solid["points"]
		var box := AABB(points[0], Vector3.ZERO)
		for spot in points:
			box = box.expand(spot)
		return box
	var size: Vector3 = solid["size"] if solid.has("size") else Vector3(solid["radius"] * 2.0, solid["height"], solid["radius"] * 2.0)
	return (solid["xf"] as Transform3D) * AABB(-size * 0.5, size)


## Follow what touches what up from the ground; whatever is not reached floats.
func _carried(pad: Dictionary, b: PoiBuilder, r: Dictionary) -> void:
	var boxes: Array[AABB] = []
	var held := PackedByteArray()
	held.resize(b.solids.size())
	var open := PackedInt32Array()
	for i in b.solids.size():
		var box := _bounds(b.solids[i])
		boxes.append(box.grow(0.06))
		var spot := box.get_center()
		var ground: float = maxf(field.height_at(pad["x"] + spot.x, pad["z"] + spot.z), WorldField.SEA) - pad["height"]
		if box.position.y < ground + 0.02:
			held[i] = 1
			open.append(i)
	while not open.is_empty():
		var i := open[-1]
		open.remove_at(open.size() - 1)
		for k in boxes.size():
			if held[k] == 0 and boxes[i].intersects(boxes[k]):
				held[k] = 1
				open.append(k)
	var loose := {}
	for i in held.size():
		if held[i] == 0:
			loose[b.solids[i]["group"]] = loose.get(b.solids[i]["group"], 0) + 1
	r["adrift"] = held.count(0)
	r["loose"] = str(loose)


## What stands in a road or in a power pole, or nothing.
func _roads_clear(pad: Dictionary, b: PoiBuilder, plan: Dictionary) -> String:
	var tall: Array[int] = []
	var boxes: Array[AABB] = []
	for i in b.solids.size():
		boxes.append(_bounds(b.solids[i]))
		# Paving that a wheel rolls over does not count.
		if boxes[i].end.y > 0.35 and boxes[i].position.y < 5.0:
			tall.append(i)
	var roads := field.roads
	for i in roads.px.size():
		var x: float = roads.px[i] - pad["x"]
		var z: float = roads.pz[i] - pad["z"]
		if Vector2(x, z).distance_to(plan["middle"]) > plan["reach"] + 20.0:
			continue
		for k in tall:
			var dx := maxf(maxf(boxes[k].position.x - x, x - boxes[k].end.x), 0.0)
			var dz := maxf(maxf(boxes[k].position.z - z, z - boxes[k].end.z), 0.0)
			if dx * dx + dz * dz < pow(roads.half[i] + 0.8, 2.0):
				return "%s stands in %s at %d, %d" % [b.solids[k]["group"], roads.lines[roads.road_of[i]]["id"], x, z]
	for row: Dictionary in Density.of(field).poles:
		var pole: Vector3 = row["at"] - Vector3(pad["x"], 0, pad["z"])
		if Vector2(pole.x, pole.z).distance_to(plan["middle"]) > plan["reach"] + 20.0:
			continue
		for k in tall:
			if boxes[k].grow(0.25).intersects(AABB(Vector3(pole.x, 0.2, pole.z), Vector3(0.01, 8.5, 0.01))):
				return "%s stands in the pole at %d, %d" % [b.solids[k]["group"], pole.x, pole.z]
	return ""


## The first plant that grows into a solid, asked of the same scatter the terrain draws.
func _clear_of_plants(pad: Dictionary, b: PoiBuilder, plan: Dictionary) -> String:
	const SIZE := 96.0
	var boxes: Array[AABB] = []
	for solid in b.solids:
		boxes.append(_bounds(solid))
	var ground := func(x: float, z: float) -> Vector2: return Vector2(field.soil_at(x, z), field.slope_at(x, z))
	var x: float = pad["x"] + plan["middle"].x
	var z: float = pad["z"] + plan["middle"].y
	var reach: float = plan["reach"]
	for iz in range(floori((z - reach) / SIZE), floori((z + reach) / SIZE) + 1):
		for ix in range(floori((x - reach) / SIZE), floori((x + reach) / SIZE) + 1):
			var grown := WorldWilderness.scatter(field, ix * SIZE, iz * SIZE, SIZE, ground, false)
			for id in grown:
				var girth := 2.0 if id == &"pine" or id == &"oak" else 0.7
				for plant: Transform3D in grown[id]:
					var spot := plant.origin + Vector3((ix + 0.5) * SIZE - pad["x"], -pad["height"], (iz + 0.5) * SIZE - pad["z"])
					for k in boxes.size():
						if boxes[k].grow(girth).intersects(AABB(spot, Vector3(0.1, 4.0, 0.1))):
							return "%s at %d, %d in %s" % [id, spot.x, spot.z, b.solids[k]["group"]]
	return ""


# On foot and by truck, over the real terrain

func _check_walks() -> void:
	terrain = WorldTerrainStreamer.new()
	add_child(terrain)
	terrain.setup(field, origin, true)
	places = PoiStreamer.new()
	add_child(places)
	places.setup(field, origin, true)
	var focuses: Array[Vector2] = []
	for pad in field.pads:
		focuses.append(Vector2(pad["x"], pad["z"]))
	var port := field.poi(&"kelp_bay_port")
	focuses.append(Vector2(port["x"] - 30.0, port["z"] + 230.0))
	focuses.append(Vector2(port["x"] - 30.0, port["z"] + 400.0))
	terrain.set_solid_focuses(focuses)
	places.set_solid_focuses(focuses)
	terrain.flush()
	places.flush()
	await _settle_physics()
	var bodies := 0
	var shapes := 0
	var drawn := 0
	for node in places.find_children("*", "", true, false):
		bodies += int(node is StaticBody3D)
		shapes += int(node is CollisionShape3D and node.shape != null)
		drawn += int(node is VisualInstance3D)
	_verify("a server has solid bodies at every pad and nothing to draw", places.get_child_count() == 14 and bodies > 60 and shapes > 2500 and drawn == 0, "%d bodies, %d shapes" % [bodies, shapes])
	_verify("the drawn ground and the solid ground agree under the pads", _pads_solid())
	for walk in WALKS:
		var told := _walk(walk)
		_verify("on foot: %s" % walk["what"], told[0], told[1])
	for lane in LANES:
		_verify("a truck fits: %s" % lane["what"], _drive(lane) == "", _drive(lane))
	_check_shelter()
	_check_rails()
	places.set_solid_focuses([] as Array[Vector2])


func _settle_physics() -> void:
	for i in 3:
		await get_tree().physics_frame


func _frame(pad: Dictionary, at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(at.z)), origin.to_local(pad["x"], 0, pad["z"]) + Vector3(at.x, 0, at.y))


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))


func _pads_solid() -> bool:
	for pad in field.pads:
		var x: float = pad["x"] - 15.0
		var z: float = pad["z"] + 24.0
		var top := origin.to_local(x, field.height_at(x, z) + 60.0, z)
		if _ray(top, top + Vector3.DOWN * 80.0).is_empty():
			return false
	return true


## Walk a person along a line with the game's own capsule, floor angle and snap.
func _walk(walk: Dictionary) -> Array:
	var pad := field.poi(walk["pad"])
	var frame := _frame(pad, walk["at"])
	var line: Array = walk["line"]
	var body := CharacterBody3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = PERSON.x
	capsule.height = PERSON.y
	var holder := CollisionShape3D.new()
	holder.shape = capsule
	holder.position.y = PERSON.y * 0.5
	body.add_child(holder)
	body.floor_snap_length = 0.35
	add_child(body)
	var start := frame * Vector3(line[0].x, 0, line[0].y)
	start.y = field.height_at(origin.world_x(start.x), origin.world_z(start.z)) + 0.6
	body.global_position = start
	var delta := get_physics_process_delta_time()
	var told := [true, ""]
	for k in range(1, line.size()):
		var goal := frame * Vector3(line[k].x, 0, line[k].y)
		var left := Vector2(goal.x - body.global_position.x, goal.z - body.global_position.z)
		var patience := ceili(left.length() / PACE / delta * 1.8) + 90
		while left.length() > 0.15 and patience > 0:
			var way := left.normalized() * minf(PACE, left.length() / delta)
			var fall := -0.5 if body.is_on_floor() else body.velocity.y - 24.0 * delta
			# A kerb too tall to walk over may be jumped where the route says so.
			if walk.get("hop", false) and body.is_on_wall() and body.is_on_floor():
				fall = 5.0
			body.velocity = Vector3(way.x, fall, way.y)
			body.move_and_slide()
			left = Vector2(goal.x - body.global_position.x, goal.z - body.global_position.z)
			patience -= 1
		if patience == 0:
			var here := frame.affine_inverse() * body.global_position
			told = [false, "stuck at %.1f, %.1f, %.2f up, on the way to stop %d" % [here.x, here.z, here.y - pad["height"], k]]
			break
	for k in 40:
		body.velocity = Vector3(0, body.velocity.y - 24.0 * delta, 0)
		body.move_and_slide()
	if told[0]:
		var y := body.global_position.y
		var want: float = pad["height"] + walk["end"]
		if walk.has("sea"):
			want = walk["sea"]
		told[1] = "%.2f m over the pad" % (y - pad["height"])
		if not body.is_on_floor() or not is_nan(want) and absf(y - want) > 0.12:
			told = [false, "ended at %.2f, not %.2f, over the sea" % [y, want]]
	body.free()
	return told


## Slide a truck-sized box down each line and say what it met.
func _drive(lane: Dictionary) -> String:
	var pad := field.poi(lane["pad"])
	var frame := _frame(pad, lane["at"])
	var up: float = lane["sea"] if lane.has("sea") else pad["height"] + lane["up"]
	var box := BoxShape3D.new()
	box.size = TRUCK
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	for line: Array in lane["lines"]:
		var from := frame * Vector3(line[0].x, 0, line[0].y)
		var to := frame * Vector3(line[1].x, 0, line[1].y)
		var steps := ceili(from.distance_to(to) / 1.0)
		for k in steps + 1:
			var spot := from.lerp(to, float(k) / steps)
			spot.y = up + 0.3 + TRUCK.y * 0.5
			query.transform = Transform3D(PoiBuilder.along(to - from), spot)
			var met := get_world_3d().direct_space_state.intersect_shape(query, 1)
			if not met.is_empty():
				var here := frame.affine_inverse() * spot
				return "met %s at %.1f, %.1f" % [met[0]["collider"].name, here.x, here.z]
	return ""


## Rays straight up from places that should have something overhead.
func _check_shelter() -> void:
	var roofs := 0
	var spots: Array[Array] = [[&"main_street", Vector3(-16, 1.0, 40)], [&"main_street", Vector3(-17.4, 1.0, -31)], [&"timber_lodge", Vector3(-25, 1.0, -8)],
		[&"airfield", Vector3(-68, 1.0, -58)], [&"kelp_bay_port", Vector3(34, 0.0, 282)], [&"fire_lookout", Vector3(5, 14.0, -15)]]
	for spot in spots:
		var pad := field.poi(spot[0])
		var at: Vector3 = spot[1]
		var from := origin.to_local(pad["x"] + at.x, pad["height"] + at.y, pad["z"] + at.z)
		roofs += int(not _ray(from, from + Vector3.UP * 14.0).is_empty())
	_verify("canopies, porches and roofs are solid overhead", roofs == spots.size(), "%d of %d" % [roofs, spots.size()])


## Lean on the rails of both towers from inside, at every metre.
func _check_rails() -> void:
	var held := 0
	var tried := 0
	for tower: Array in [[&"fire_lookout", Vector3(5, -15, 90), PoiKitMountain.LOOKOUT_DECK, 4.4], [&"airfield", Vector3(8, -58, 0), PoiKitMesa.ATC_DECK, 5.4]]:
		var pad := field.poi(tower[0])
		var frame := _frame(pad, tower[1])
		var y: float = pad["height"] + tower[2] + 0.75
		var half: float = tower[3]
		for side in 4:
			for k in 9:
				var across := lerpf(-half + 0.2, half - 0.2, k / 8.0)
				# The stairs come up here.
				if side == 0 and across < -1.9 and across > -3.9:
					continue
				var turn := Basis(Vector3.UP, side * PI * 0.5)
				var from := frame * (turn * Vector3(across, 0, half - 0.4))
				var to := frame * (turn * Vector3(across, 0, half + 0.4))
				tried += 1
				held += int(not _ray(Vector3(from.x, y, from.z), Vector3(to.x, y, to.z)).is_empty())
	_verify("the decks of both towers are railed all round", held == tried and tried > 60, "%d of %d" % [held, tried])


# Coming and going

func _check_stream() -> void:
	var floating := WorldOrigin.new()
	var stream := PoiStreamer.new()
	add_child(stream)
	stream.setup(field, floating)
	var heard: Array[Array] = []
	stream.lod_changed.connect(func(id: StringName, level: PoiStreamer.Lod) -> void: heard.append([id, level]))
	var lodge := PoiKits.SITES[&"lighthouse"]
	var pad := field.poi(&"lighthouse")
	var mx: float = pad["x"] + lodge["middle"].x
	var mz: float = pad["z"] + lodge["middle"].y
	var reach: float = lodge["reach"]
	# Walk away from the lighthouse out to sea, a level at a time, and back.
	var went: Array[int] = []
	var parts: Array[int] = []
	var weights: Array[int] = []
	for away: float in [0.0, 700.0, 4000.0, 9900.0]:
		stream.set_view(mx, mz + reach + away)
		stream.flush()
		went.append(stream.level_of(&"lighthouse"))
		parts.append(_parts_up(stream, &"lighthouse"))
		weights.append(_triangles(stream.node_of(&"lighthouse")))
		await get_tree().process_frame
	_verify("a place goes near, mid, far and away with distance", went == ([0, 1, 2, 3] as Array[int]), str(went))
	_verify("near has bodies and every tier, mid the shell, far the skyline alone", parts == ([15, 3, 1, 0] as Array[int]), str(parts))
	_verify("each level is lighter than the one before", weights[0] > weights[1] and weights[1] > weights[2] and weights[2] > 0 and weights[3] == 0 and weights[2] < 4000, "%s triangles" % str(weights))
	_verify("an unloaded place leaves no node behind", stream.node_of(&"lighthouse") == null)
	var before := heard.size()
	stream.set_view(mx, mz + reach + 20.0)
	stream.flush()
	_verify("it comes back whole, and says so", _parts_up(stream, &"lighthouse") == 15 and heard.size() > before and [&"lighthouse", PoiStreamer.Lod.NEAR] in heard)
	# To and fro over a border.
	var flips := 0
	var level := stream.level_of(&"lighthouse")
	for k in 12:
		stream.set_view(mx, mz + reach + PoiStreamer.ENDS[0] + (20.0 if k % 2 == 0 else -20.0))
		flips += int(stream.level_of(&"lighthouse") != level)
		level = stream.level_of(&"lighthouse")
	_verify("pacing a border does not flicker", flips == 0, "%d changes" % flips)
	# From the town, the far landmarks are on the horizon.
	stream.set_view(0, 0)
	stream.flush()
	var up := 0
	for each in field.pads:
		up += int(_parts_up(stream, each["id"]) & PoiBuilder.DRAW_SKYLINE != 0 and _triangles(stream.node_of(each["id"])) > 0)
	_verify("every landmark can be seen from the town", up == 14, "%d of 14" % up)
	await _check_smooth(stream)
	await _check_shift(stream, floating)
	stream.queue_free()
	await get_tree().process_frame
	# Changing one's mind while the work is still going on.
	var hasty := PoiStreamer.new()
	add_child(hasty)
	hasty.setup(field, floating)
	for k in 30:
		var there := field.pads[k % field.pads.size()]
		hasty.set_view(there["x"], there["z"])
		await get_tree().process_frame
	hasty.set_view(60000, 60000)
	hasty.flush()
	await get_tree().process_frame
	_verify("racing between pads ends with nothing left over", hasty.get_child_count() == 0 and hasty.is_settled())
	hasty.set_view(0, 0)
	await get_tree().process_frame
	hasty.queue_free()
	await get_tree().process_frame
	_verify("it can be freed in the middle of its work", true)


static func _parts_up(stream: PoiStreamer, id: StringName) -> int:
	var root := stream.node_of(id)
	if root == null:
		return 0
	var up := 0
	for child in root.get_children():
		if not child.is_queued_for_deletion():
			up |= {"Skyline": 1, "Shell": 2, "Detail": 4, "Solids": 8}[String(child.name)] as int
	return up


static func _triangles(root: Node) -> int:
	var sum := 0
	if root:
		for node in root.find_children("*", "MeshInstance3D", true, false):
			if node.mesh is ArrayMesh and not node.get_parent().is_queued_for_deletion():
				sum += floori(node.mesh.surface_get_array_index_len(0) / 3.0)
	return sum


## Let it run by itself, a frame at a time, and time what the main thread does.
func _check_smooth(stream: PoiStreamer) -> void:
	var port := field.poi(&"kelp_bay_port")
	stream.set_view(port["x"], port["z"])
	var worst := 0
	var frames := 0
	var most := 0
	while not stream.is_settled() and frames < 2000:
		var had := _parts_count(stream)
		var from := Time.get_ticks_usec()
		stream._process(0.016)
		worst = maxi(worst, Time.get_ticks_usec() - from)
		most = maxi(most, _parts_count(stream) - had)
		frames += 1
		OS.delay_msec(1)
	await get_tree().process_frame
	_verify("tiers arrive by themselves, one a frame at most", stream.is_settled() and most <= 1 and _parts_up(stream, &"kelp_bay_port") == 15, "longest step %.1f ms" % (worst / 1000.0))


static func _parts_count(stream: PoiStreamer) -> int:
	var count := 0
	for root in stream.get_children():
		if not root.is_queued_for_deletion():
			count += root.get_child_count()
	return count


## Move the origin under standing places and feel where they are.
func _check_shift(stream: PoiStreamer, floating: WorldOrigin) -> void:
	var worst := 0.0
	var moves := 0
	var far := 0.0
	for pad in field.pads:
		stream.set_view(pad["x"], pad["z"])
		stream.flush()
		moves += int(floating.maybe_recenter_at(pad["x"], pad["z"]))
		var root := stream.node_of(pad["id"])
		far = maxf(far, root.position.length())
		worst = maxf(worst, maxf(absf(floating.world_x(root.position.x) - pad["x"]), absf(floating.world_z(root.position.z) - pad["z"])))
		worst = maxf(worst, absf(root.position.y - pad["height"]))
	_verify("places follow the floating origin to the millimetre", worst < 0.0005 and moves >= 5, "%.5f m off after %d moves" % [worst, moves])
	_verify("a place near the player is near the scene's origin", far < WorldOrigin.THRESHOLD * 1.5, "%.0f m at most" % far)
	# Stand on the lookout's deck, before and after the origin moves away.
	var summit := field.poi(&"fire_lookout")
	stream.set_view(summit["x"], summit["z"])
	stream.flush()
	await _settle_physics()
	var first := _deck_height(floating, summit)
	floating.maybe_recenter_at(summit["x"] + 9000.0, summit["z"] - 7000.0)
	await _settle_physics()
	var second := _deck_height(floating, summit)
	_verify("its bodies move with it", absf(first - second) < 0.002 and absf(first - summit["height"] - PoiKitMountain.LOOKOUT_DECK) < 0.03, "deck at %.3f then %.3f" % [first, second])
	# The other seven at least still agree with where they should be.
	var astray := 0
	for each in field.pads:
		var root := stream.node_of(each["id"])
		if root and not root.position.is_equal_approx(floating.to_local(each["x"], each["height"], each["z"])):
			astray += 1
	_verify("and so does everything on the horizon", astray == 0)


func _deck_height(floating: WorldOrigin, summit: Dictionary) -> float:
	var top := floating.to_local(summit["x"] + 5.0 + 3.6, summit["height"] + PoiKitMountain.LOOKOUT_DECK + 1.5, summit["z"] - 15.0)
	var hit := _ray(top, top + Vector3.DOWN * 4.0)
	return hit["position"].y if hit else NAN
