extends Node3D
## Standalone look at the procedural open world. Not part of the game.
##
##   godot --path godot res://scenes/world_field_qa.tscn
##   godot --path godot res://scenes/world_field_qa.tscn -- --capture-worldfield=<folder> [--view=1]
##   godot --headless --path godot res://scenes/world_field_qa.tscn -- --check-worldfield[=field|places|roads|ground]
##
## By hand: WASD or the left stick flies, the mouse or the right stick looks, Shift goes
## faster, Q and E (or the triggers) go down and up, 1 to 4 jump to the viewpoints.

const CAPTURE := "--capture-worldfield="
const CHECK := "--check-worldfield"
const VIEW := "--view="
const WALK := 45.0

## From, to and lens are the camera. "up" is above the ground there, unless "level" is set.
const VIEWS: Array[Dictionary] = [
	{"file": "01_aerial_overview", "at": Vector2(-420, 2500), "level": 1700.0, "to": Vector3(170, 0, -120), "lens": 58.0, "aerial": true},
	{"file": "02_valley_to_mountain_road", "road": &"valley_highway", "along": 292.0, "ahead": 190.0, "aside": 3.0, "up": 4.6, "lift": 11.0, "lens": 66.0},
	{"file": "03_red_mesa_canyon", "road": &"canyon_highway", "along": 165.0, "ahead": 170.0, "aside": 4.0, "up": 5.0, "lift": 11.0, "lens": 68.0},
	{"file": "04_coastal_harbor_bluff", "at": Vector2(545, 1160), "up": 17.0, "to": Vector3(-60, 6, 1035), "lens": 52.0},
]

var field: WorldField
var streamer: WorldTerrainStreamer
var _eye := Camera3D.new()
var _focus := Node3D.new()  # What the world streams around: the camera, or the middle when aerial.
var _environment: Environment
var _aerial := false
var _look := Vector2.ZERO


func _ready() -> void:
	var folder := ""
	var checking := false
	var views := VIEWS
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(CAPTURE):
			folder = argument.trim_prefix(CAPTURE)
		if argument.begins_with(VIEW):
			views = [VIEWS[clampi(argument.trim_prefix(VIEW).to_int() - 1, 0, VIEWS.size() - 1)]]
		if argument.begins_with(CHECK):
			checking = true
			_part = argument.trim_prefix(CHECK).trim_prefix("=")
	var started := Time.get_ticks_msec()
	field = WorldField.create_default()
	print("World field ready in %d ms" % (Time.get_ticks_msec() - started))
	_eye.near = 0.25
	_eye.far = 7000.0
	add_child(_eye)
	add_child(_focus)
	if checking:
		await _check()
		return
	_add_sky()
	_add_pads()
	streamer = WorldTerrainStreamer.new()
	streamer.name = "Terrain"
	streamer.force_visuals = true
	streamer.setup(field, WorldWilderness.new())
	streamer.set_target(_focus)
	if folder:
		await _capture(folder, views)
		return
	add_child(streamer)
	_stand(VIEWS[1])


func _add_sky() -> void:
	var sky_paint := ProceduralSkyMaterial.new()
	sky_paint.sky_top_color = Color("2C7BD0")
	sky_paint.sky_horizon_color = Color("C6E3F2")
	sky_paint.ground_horizon_color = Color("C6E3F2")
	sky_paint.ground_bottom_color = Color("9FC3D6")
	sky_paint.sun_angle_max = 6.0
	var sky := Sky.new()
	sky.sky_material = sky_paint
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color("BCD2EE")
	_environment.ambient_light_energy = 0.3
	_environment.fog_enabled = true
	_environment.fog_light_color = Color("BBD9EA")
	_environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -52, 0)
	sun.light_color = Color("FFF1D6")
	sun.light_energy = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)


## A thin ring round each graded pad and a post in its middle.
func _add_pads() -> void:
	var brush := WorldMeshBrush.new()
	for stamp in field.get_poi_stamps():
		var center: Vector2 = stamp["center"]
		var sides := 48
		for i in sides:
			var corners: Array[Vector3] = []
			for edge: Array in [[i, 0.0], [i, 2.2], [i + 1, 2.2], [i + 1, 0.0]]:
				var out: Vector2 = center + Vector2.from_angle(TAU * edge[0] / sides) * (stamp["radius"] - edge[1])
				corners.append(Vector3(out.x, field.height_at(out.x, out.y) + 0.3, out.y))
			brush.quad(corners[0], corners[3], corners[2], corners[1], Color("FFF4D6"))
		brush.cone(Transform3D(Basis(), Vector3(center.x, stamp["target_height"], center.y)), 0.5, 0.5, 10.0, 8, Color("1AA6B8"))
	var node := MeshInstance3D.new()
	node.name = "PadMarkers"
	node.mesh = brush.commit()
	node.mesh.surface_set_material(0, WorldMeshBrush.paint())
	add_child(node)


# Viewpoints

func _stand(view: Dictionary) -> void:
	_aerial = view.get("aerial", false)
	var to: Vector3
	var at: Vector2
	if view.has("road"):
		var road := field.get_roads().route(view["road"])
		var i := roundi(view["along"] / road.step)
		var j := mini(i + roundi(view["ahead"] / road.step), road.points.size() - 1)
		at = road.points[i] + road.right(i) * view["aside"]
		to = Vector3(road.points[j].x, road.heights[j] + view["lift"], road.points[j].y)
	else:
		at = view["at"]
		to = view["to"]
	_eye.position = Vector3(at.x, view.get("level", field.height_at(at.x, at.y) + view.get("up", 0.0)), at.y)
	_eye.fov = view["lens"]
	_eye.look_at(to)
	_look = Vector2(_eye.rotation.y, _eye.rotation.x)
	_focus.position = Vector3(0, 0, -250) if _aerial else _eye.position
	_environment.fog_density = 0.00005 if _aerial else 0.00022
	_eye.make_current()


func _capture(folder: String, views: Array[Dictionary]) -> void:
	var failed := DirAccess.make_dir_recursive_absolute(folder) != OK
	for view in views:
		_stand(view)
		if streamer.is_inside_tree():
			remove_child(streamer)
			streamer.queue_free()
			streamer = WorldTerrainStreamer.new()
			streamer.force_visuals = true
			streamer.setup(field, WorldWilderness.new())
			streamer.set_target(_focus)
		# From high above, detail is needed over the whole map instead of round the camera.
		streamer.view_radius = 21 if _aerial else 9
		streamer.middle_radius = 7 if _aerial else 5
		streamer.handover_usec = 50000
		streamer.far_distance = 4300.0 if _aerial else 3200.0
		var started := Time.get_ticks_msec()
		# Nothing is worth drawing until it is all there.
		RenderingServer.render_loop_enabled = false
		add_child(streamer)
		await get_tree().process_frame
		while not streamer.is_settled():
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := folder.path_join(String(view["file"]) + ".png")
		var error := get_viewport().get_texture().get_image().save_png(path)
		failed = failed or error != OK
		print("%s: %d chunks in %d ms, %s" % [view["file"], streamer.loaded_chunks().size(), Time.get_ticks_msec() - started, error_string(error)])
	get_tree().quit(int(failed))


# By hand

func _process(delta: float) -> void:
	if not streamer or not streamer.is_inside_tree() or not _eye.is_inside_tree() or OS.get_cmdline_user_args().size() > 0:
		return
	var go := Vector3.ZERO
	go.x = float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)) + _stick(JOY_AXIS_LEFT_X)
	go.z = float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)) + _stick(JOY_AXIS_LEFT_Y)
	go.y = float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)) + _stick(JOY_AXIS_TRIGGER_RIGHT) - _stick(JOY_AXIS_TRIGGER_LEFT)
	_look -= Vector2(_stick(JOY_AXIS_RIGHT_X), _stick(JOY_AXIS_RIGHT_Y)) * 2.2 * delta
	_look.y = clampf(_look.y, -1.5, 1.5)
	_eye.rotation = Vector3(_look.y, _look.x, 0)
	var speed := WALK * (6.0 if Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_STICK) else 1.0)
	_eye.position += _eye.basis * go.limit_length(1.0) * speed * delta
	_eye.position.y = maxf(_eye.position.y, field.height_at(_eye.position.x, _eye.position.z) + 1.7)
	if not _aerial or go != Vector3.ZERO:
		_focus.position = _eye.position


static func _stick(axis: JoyAxis) -> float:
	var push := Input.get_joy_axis(0, axis)
	return push if absf(push) > 0.18 else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look -= event.relative * 0.003
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var number: int = event.physical_keycode - KEY_1
		if number >= 0 and number < VIEWS.size():
			_stand(VIEWS[number])


# Checks, for a headless run

var _failures := 0
var _part := ""  # One group of checks, or empty for all. They do not depend on each other.


func _expect(ok: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if ok else "FAIL", what])
	_failures += int(not ok)


func _check() -> void:
	if _part in ["", "field"]:
		_check_field()
	if _part in ["", "places"]:
		_check_places()
	if _part in ["", "roads"]:
		_check_roads()
	if _part in ["", "ground"]:
		await _check_ground()
	print("World field check: %d failed" % _failures)
	get_tree().quit(int(_failures > 0))


func _check_field() -> void:
	var twin := WorldField.create_default()
	var same := true
	var sums := 0.0
	var smooth := 0.0
	var spots := 0
	var started := Time.get_ticks_usec()
	for z in range(-2000, 2001, 40):
		for x in range(-2000, 2001, 40):
			sums = maxf(sums, absf(field.biome_weights(x, z).values().reduce(func(a: float, b: float) -> float: return a + b) - 1.0))
			field.height_at(x + 0.3, z)
			spots += 1
	print("height and weights: %.1f us a spot" % (float(Time.get_ticks_usec() - started) / spots))
	started = Time.get_ticks_usec()
	for z in range(-2000, 2001, 40):
		for x in range(-2000, 2001, 40):
			field.height_at(x, z)
	print("height alone: %.1f us" % (float(Time.get_ticks_usec() - started) / spots))
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var steepest := Vector2.ZERO
	for z in range(-2000, 2001, 40):
		var row := PackedFloat32Array()
		for x in range(-2000, 2001, 40):
			var y := field.height_at(x, z)
			row.append(y)
			same = same and y == twin.height_at(x, z)
			var jump := absf(field.height_at(x + 0.05, z + 0.05) - y)
			if jump > smooth:
				smooth = jump
				steepest = Vector2(x, z)
		digest.update(row.to_byte_array())
	print("height digest: ", digest.finish().hex_encode().left(16))
	_expect(same, "two fields agree exactly")
	_expect(sums < 0.0001, "biome weights add up to 1")
	_expect(smooth < 0.5, "no cliffs in the maths: %.2f m within 7 cm at %s" % [smooth, steepest])


func _check_places() -> void:
	var stamps := field.get_poi_stamps()
	for stamp in stamps:
		var center: Vector2 = stamp["center"]
		var nearest := INF
		for other in stamps:
			if other["id"] != stamp["id"]:
				nearest = minf(nearest, center.distance_to(other["center"]))
		var off := 0.0
		for i in 24:
			for part: float in [0.0, 0.5, 0.95]:
				var spot: Vector2 = center + Vector2.from_angle(TAU * i / 24) * stamp["radius"] * part
				off = maxf(off, absf(field.height_at(spot.x, spot.y) - stamp["target_height"]))
		_expect(nearest >= 500.0 and nearest <= 900.0, "%s is %d m from its neighbour" % [stamp["id"], nearest])
		_expect(off < 0.35, "%s pad is level within %.2f m" % [stamp["id"], off])
	for expected: Array in [[Vector2(0, 0), WorldField.RURAL], [Vector2(0, -1500), WorldField.MOUNTAIN], [Vector2(1500, 0), WorldField.MESA], [Vector2(200, 1100), WorldField.COAST]]:
		_expect(field.dominant_biome(expected[0].x, expected[0].y) == expected[1], "%s is where it should be" % expected[1])
	# How wide each border is, walked straight across.
	for walk: Array in [["north", Vector2(0, 0), Vector2(0, -1), 1], ["east", Vector2(0, 0), Vector2(1, 0), 2], ["south", Vector2(0, 0), Vector2(0, 1), 3], ["mountain to mesa", Vector2(700, -1700), Vector2(0.7071, 0.7071), 2]]:
		var from := INF
		var to := 0.0
		for s in range(0, 1500, 5):
			var here: Vector2 = walk[1] + walk[2] * s
			var part := field.weights_at(here.x, here.y)[walk[3]]
			if part > 0.01:
				from = minf(from, s)
			if part < 0.99:
				to = s
		_expect(to - from >= 250.0 and to - from <= 420.0, "%s border is %d m wide" % [walk[0], to - from])


func _check_roads() -> void:
	for road in field.get_roads().routes:
		var steep := 0.0
		var work := 0.0
		var deep := Vector2.ZERO
		var wet := 0
		var off := 0.0
		for i in road.points.size():
			var spot := road.points[i]
			var moved := absf(road.heights[i] - field.ungraded_height_at(spot.x, spot.y))
			if moved > work:
				work = moved
				deep = spot
			wet += int(road.heights[i] < field.water_level_at(spot.x, spot.y) + 1.0)
			off = maxf(off, absf(field.height_at(spot.x, spot.y) - road.heights[i]))
			if i:
				steep = maxf(steep, absf(road.heights[i] - road.heights[i - 1]) / road.step)
		var most := 0.105 if road.type == WorldRoadSplines.HIGHWAY else 0.19
		_expect(steep <= most and wet == 0 and off < 1.2, "%s: %d m, %.1f%% at most, %.1f m of earthwork by %s, %d wet, %.2f m off" % [road.id, road.points.size() * road.step, steep * 100.0, work, deep.round(), wet, off])


## Drop rays on the streamed collision and compare it with the maths.
func _check_ground() -> void:
	var server := WorldTerrainStreamer.new()
	var growth := WorldWilderness.new()
	server.setup(field, growth)
	var agreed := true
	var solids := 0
	for chunk: Vector2i in [Vector2i(0, -6), Vector2i(11, 1), Vector2i(-6, 11), Vector2i(2, -13)]:
		var drawn := growth.plan_chunk(chunk, field, field.get_roads())
		var unseen := growth.plan_chunk(chunk, field, field.get_roads(), 0, true, false)
		solids += drawn["solids"].size() / 6
		agreed = agreed and drawn["solids"] == unseen["solids"]
		var boxes: Array = field.get_roads().build_chunk(chunk, field)["solids"]
		agreed = agreed and boxes == field.get_roads().build_chunk(chunk, field, false)["solids"]
	_expect(agreed and solids > 40, "server and client agree on %d trees and rocks" % solids)
	server.set_target(_focus)
	add_child(server)
	_expect(server.headless_collision_only, "a headless streamer builds only collision")
	for at: Vector2 in [Vector2(20, -430), Vector2(1100, 20), Vector2(-420, 1120), Vector2(60, -1450)]:
		_focus.position = Vector3(at.x, 0, at.y)
		var started := Time.get_ticks_msec()
		await get_tree().process_frame
		while not server.is_settled():
			await get_tree().process_frame
		var took := Time.get_ticks_msec() - started
		await get_tree().physics_frame
		await get_tree().physics_frame
		var worst := 0.0
		var missed := 0
		var compared := 0
		for i in 400:
			var x := at.x + fmod(i * 37.7, 200.0) - 100.0
			var z := at.y + fmod(i * 61.3, 200.0) - 100.0
			var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 900, z), Vector3(x, -100, z))
			var hit := get_world_3d().direct_space_state.intersect_ray(ray)
			if hit.is_empty():
				missed += 1
			elif hit["shape"] == 0:
				compared += 1
				worst = maxf(worst, absf(hit["position"].y - _drawn_height(x, z)))
		_expect(missed == 0 and compared > 200 and worst < 0.02, "collision at %s: %d missed, %d within %.3f m of the drawn triangles, %d chunks in %d ms" % [at, missed, compared, worst, server.loaded_chunks().size(), took])
	_expect(server.find_children("*", "VisualInstance3D", true, false).is_empty(), "nothing to draw on a server")


## The height of the finest drawn triangle at a spot.
func _drawn_height(x: float, z: float) -> float:
	var cell := WorldTerrainStreamer.CELLS[0]
	var i := floorf(x / cell) * cell
	var j := floorf(z / cell) * cell
	var u := (x - i) / cell
	var v := (z - j) / cell
	var east := field.height_at(i + cell, j)
	var south := field.height_at(i, j + cell)
	if u + v < 1.0:
		var corner := field.height_at(i, j)
		return corner + (east - corner) * u + (south - corner) * v
	var far := field.height_at(i + cell, j + cell)
	return far + (south - far) * (1.0 - u) + (east - far) * (1.0 - v)
