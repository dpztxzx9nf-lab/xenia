extends Node3D
## Looks after the day, the night and the weather without the game around them.
##
##   -- --check-atmosphere            measure everything and exit 0 or 1
##   -- --screenshot-dir=<dir>        render the four views and exit
##      --view=<1 to 4>               only that one of them
##   (nothing)                        fly around: WASD, Q/E, mouse, Shift. Z/X turn the
##                                    clock, 1-4 go to a view, R changes the coastal rain

const Pickup := preload("res://scripts/vehicles/pickup_model.gd")

const VIEWS: Array[Dictionary] = [
	{"file": "01_golden_hour_valley.png", "hour": 17.2, "road": &"valley_highway", "along": 0.2, "side": 3.0, "up": 4.0,
		"look": Vector3(-2900, 380, -5200), "fov": 58.0},
	{"file": "02_moonlit_night_highway.png", "hour": 19.8, "road": &"scrubland_highway", "along": 0.6, "side": -1.5, "up": 4.2,
		"ahead": 60.0, "rise": 9.0, "fov": 58.0, "truck": 17.0, "lamps": 42.0},
	{"file": "03_mountain_snow_pass.png", "hour": 11.0, "at": Vector3(1560, 14, -4560), "look": Vector3(1340, 150, -3700), "fov": 54.0},
	{"file": "04_coastal_rain_mist.png", "hour": 14.5, "road": &"coast_highway", "along": 0.8, "side": 12.0, "up": 15.0,
		"look": Vector3(-100, -60, 3900), "fov": 60.0, "rain": true, "truck": -52.0},
]
const CHECKS := 32
## The paint from dusk to dawn as the night work left it: zenith, middle, horizon, light and its
## energy, ambient and its energy. Retouching the day must not move any of it.
const NIGHT_KEPT: Dictionary[float, Array] = {
	0.0: ["070d38", "122458", "2c549c", "a8c6ff", 0.46, "6e90ea", 0.40],
	4.5: ["091240", "16285c", "345898", "a8c6ff", 0.44, "6e90ea", 0.40],
	5.3: ["24409a", "7a68c0", "ee8fa0", "cdb4ea", 0.26, "9f9ce0", 0.47],
	6.2: ["2f68c8", "c79cd0", "ffb08c", "ffa672", 0.80, "b0a4e0", 0.44],
	17.4: ["2c55b8", "d088b4", "ff9f62", "ff983e", 1.08, "ac9ee2", 0.50],
	18.1: ["2c3f98", "a25ca8", "ff7862", "ff7c4c", 0.56, "a296e0", 0.50],
	18.8: ["121c62", "3c3488", "9a5494", "9aa4f2", 0.32, "8490e0", 0.42],
	19.6: ["091240", "16285c", "345898", "a8c6ff", 0.44, "6e90ea", 0.40],
	24.0: ["070d38", "122458", "2c549c", "a8c6ff", 0.46, "6e90ea", 0.40],
}
## Noon before it was retouched.
const PALE_NOON := {"zenith": Color("0f60d4"), "middle": Color("3a98f0"), "horizon": Color("aee0fb"), "key": 0.72 / 0.46}
const LAMP_LIGHT := Color("ffc46b")

var field: WorldField
var origin := WorldOrigin.new()
var streamer: WorldTerrainStreamer
var atmosphere: WorldAtmosphere
var camera: Camera3D
var _props: Node3D
var _lamps: Array[SpotLight3D] = []
var _bulb := StandardMaterial3D.new()
var _halo := StandardMaterial3D.new()
var _truck: Pickup
var _wash: SpotLight3D
var _hud: Label
var _failed := 0
var _measured := 0


func _ready() -> void:
	var check := false
	var folder := ""
	var only := 0
	var args := OS.get_cmdline_user_args()
	for i in args.size():
		if args[i] == "--check-atmosphere":
			check = true
		elif args[i].begins_with("--screenshot-dir="):
			folder = args[i].trim_prefix("--screenshot-dir=")
		elif args[i] == "--screenshot-dir" and i + 1 < args.size():
			folder = args[i + 1]
		elif args[i].begins_with("--view="):
			only = args[i].trim_prefix("--view=").to_int()
	set_process(false)
	set_process_unhandled_input(false)
	field = WorldField.new()
	if check:
		await _check()
		# A check that stops on a script error reports nothing, which must not pass.
		if _measured != CHECKS:
			_verify("every check ran", false, "%d of %d" % [_measured, CHECKS])
		print("ATMOSPHERE CHECK %s" % ("passed" if _failed == 0 else "FAILED: %d" % _failed))
		get_tree().quit(int(_failed > 0))
		return
	streamer = WorldTerrainStreamer.new()
	add_child(streamer)
	streamer.setup(field, origin)
	atmosphere = WorldAtmosphere.new()
	add_child(atmosphere)
	atmosphere.setup(field)
	for paint in streamer.daylit_paints():
		atmosphere.add_daylit(paint)
	camera = Camera3D.new()
	camera.near = 0.5
	camera.far = 20000.0
	add_child(camera)
	camera.make_current()
	if folder != "":
		await _leave(await _capture(folder, only))
		return
	origin.recentered.connect(func(shift: Vector3) -> void:
		if _props:
			_props.position += shift)
	_hud = Label.new()
	_hud.position = Vector2(16, 12)
	add_child(_hud)
	_look_from(VIEWS[0])
	set_process(true)
	set_process_unhandled_input(true)


func _leave(code: int) -> void:
	streamer.queue_free()
	atmosphere.queue_free()
	if _props:
		_props.queue_free()
	await get_tree().process_frame
	WorldShapes.clear()
	get_tree().quit(code)


# Looking

## Stand beside a road, or `at` a place with y measured from the ground.
func _look_from(view: Dictionary) -> void:
	var i := 0
	var at: Vector3 = view.get("at", Vector3.ZERO)
	if view.has("road"):
		var road := field.roads.line(view["road"])
		i = road["first"] + int((road["count"] - 1) * view["along"])
		at = field.roads.point(i) + field.roads.side(i) * view["side"]
		at.y = view["up"]
	var x := at.x
	var z := at.z
	var y := field.height_at(x, z) + at.y
	origin.maybe_recenter_at(x, z)
	camera.position = origin.to_local(x, y, z)
	camera.fov = view["fov"]
	if view.has("look"):
		camera.look_at(origin.world_to_local(view["look"]))
	else:
		var ahead := _on_road(i, view["ahead"], 0.0)
		camera.look_at(ahead.origin + Vector3.UP * view["rise"])
	streamer.set_view(x, z)
	if _props:
		_props.free()
	_props = Node3D.new()
	add_child(_props)
	_lamps.clear()
	_truck = null
	if view.has("truck"):
		_truck = Pickup.new()
		_truck.kind = "pickup_truck"
		_props.add_child(_truck)
		_truck.transform = _on_road(i, view["truck"], 2.5)
		# The glow of its headlights on the road ahead, a little stronger than the game's.
		_wash = SpotLight3D.new()
		_wash.position = Vector3(0, 1.7, -2.2)
		_wash.rotation.x = -0.2
		_wash.light_color = Color("ffe9b0")
		_wash.spot_range = 42.0
		_wash.spot_angle = 30.0
		_wash.spot_attenuation = 0.5
		_truck.add_child(_wash)
	if view.has("lamps"):
		for k in 9:
			_add_lamp(_on_road(i, view["lamps"] + k * 34.0, 6.6 if k % 2 == 0 else -6.6), k % 2 == 0)
	atmosphere.set_time_of_day(view["hour"])
	atmosphere.weather.shower_mode = RegionalWeather.Shower.ON if view.has("rain") else RegionalWeather.Shower.AUTO
	atmosphere.set_focus(x, z)
	atmosphere.snap()


## A place on the road this far past point i, facing along it with -z.
func _on_road(i: int, metres: float, aside: float) -> Transform3D:
	var at := i + floori(metres / WorldRoadSplines.STEP)
	var part := fposmod(metres, WorldRoadSplines.STEP) / WorldRoadSplines.STEP
	var way := field.roads.point(at + 1) - field.roads.point(at)
	var spot := field.roads.point(at) + way * part + field.roads.side(at) * aside
	return Transform3D(Basis.looking_at(way), origin.world_to_local(spot))


## A roadside lamp: a post, an arm over the road, a bulb with a halo and a pool of light.
func _add_lamp(at: Transform3D, on_right: bool) -> void:
	var over := -1.0 if on_right else 1.0
	var lamp := Node3D.new()
	_props.add_child(lamp)
	lamp.transform = at
	for part: Array in [[Vector3(0.18, 7.4, 0.18), Vector3(0, 3.7, 0)], [Vector3(2.3, 0.14, 0.14), Vector3(over * 1.1, 7.3, 0)]]:
		var box := BoxMesh.new()
		box.size = part[0]
		var post := MeshInstance3D.new()
		post.mesh = box
		post.position = part[1]
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color("5a6472")
		steel.roughness = 1.0
		post.material_override = steel
		lamp.add_child(post)
	var head := Vector3(over * 2.1, 7.18, 0)
	var bulb := MeshInstance3D.new()
	var shade := BoxMesh.new()
	shade.size = Vector3(0.8, 0.12, 0.34)
	bulb.mesh = shade
	bulb.position = head
	_bulb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb.material_override = _bulb
	lamp.add_child(bulb)
	var halo := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 3.2
	halo.mesh = quad
	halo.position = head
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _halo.albedo_texture == null:
		var fall := Gradient.new()
		fall.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
		fall.colors = PackedColorArray([Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.22), Color(1, 1, 1, 0.0)])
		var round_glow := GradientTexture2D.new()
		round_glow.gradient = fall
		round_glow.fill = GradientTexture2D.FILL_RADIAL
		round_glow.fill_from = Vector2(0.5, 0.5)
		round_glow.fill_to = Vector2(1.0, 0.5)
		_halo.albedo_texture = round_glow
		_halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_halo.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_halo.disable_fog = true
	halo.material_override = _halo
	lamp.add_child(halo)
	var pool := SpotLight3D.new()
	pool.position = head
	pool.rotation.x = -PI / 2.0
	pool.light_color = LAMP_LIGHT
	pool.spot_range = 17.0
	pool.spot_angle = 58.0
	pool.spot_attenuation = 0.6
	lamp.add_child(pool)
	_lamps.append(pool)


## Everything that shines follows the atmosphere, as it would in the game.
func _light_props() -> void:
	var lit := atmosphere.get_light_trigger_factor()
	for lamp in _lamps:
		lamp.light_energy = 6.0 * lit
		lamp.visible = lit > 0.01
	_bulb.albedo_color = Color("8d949c").lerp(Color("ffe9b8"), lit)
	_halo.albedo_color = Color(LAMP_LIGHT, lit)
	if _truck:
		# Drivers put their lights on for rain as well.
		var dim := maxf(lit, atmosphere.weather.part(RegionalWeather.Part.RAIN))
		_truck.show_lights(dim > 0.3, false, lit > 0.9)
		_wash.light_energy = 36.0 * lit
		_wash.visible = lit > 0.01


func _capture(folder: String, only: int) -> int:
	if DisplayServer.get_name() == "headless":
		push_error("Screenshots need a display; use xvfb-run on a server.")
		return 1
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Could not make the screenshot folder.")
		return 1
	get_window().size = Vector2i(1280, 720)
	get_window().content_scale_size = Vector2i(1280, 720)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	atmosphere.paused = true
	for view in VIEWS if only == 0 else VIEWS.slice(only - 1, only):
		var from := Time.get_ticks_msec()
		_look_from(view)
		_light_props()
		streamer.flush()
		# The terrain is all there now; let the sky, shadows and particles run a little.
		for i in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image.get_size() != Vector2i(1280, 720):
			image.resize(1280, 720, Image.INTERPOLATE_LANCZOS)
		var seen := {}
		for k in 2000:
			seen[image.get_pixel(k * 37 % 1280, k * 101 % 720).to_rgba32()] = true
		if seen.size() < 100 or not streamer.is_settled():
			push_error("%s is not a finished picture" % view["file"])
			return 1
		if image.save_png(folder.path_join(view["file"])) != OK:
			push_error("Could not save %s" % view["file"])
			return 1
		print("captured %s at %s in %d ms, %d tiles, snow %.2f, rain %.2f" % [view["file"], atmosphere.get_time_string(),
			Time.get_ticks_msec() - from, streamer.get_child_count(), atmosphere.weather.part(RegionalWeather.Part.SNOW),
			atmosphere.weather.part(RegionalWeather.Part.RAIN)])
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
	var turn := float(Input.is_physical_key_pressed(KEY_X)) - float(Input.is_physical_key_pressed(KEY_Z))
	if turn != 0.0:
		atmosphere.set_time_of_day(atmosphere.time_of_day + turn * delta)
	atmosphere.set_focus(x, z)
	_light_props()
	_hud.text = "%s  %s\nZ/X clock   1-4 views   R coastal rain: %s" % [atmosphere.get_time_string(),
		_phase_name(atmosphere.get_phase()), RegionalWeather.Shower.find_key(atmosphere.weather.shower_mode).to_lower()]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask != 0:
		camera.rotation.y -= event.relative.x * 0.004
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * 0.004, -1.5, 1.5)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_4:
			_look_from(VIEWS[event.physical_keycode - KEY_1])
		elif event.physical_keycode == KEY_R:
			atmosphere.weather.shower_mode = ((atmosphere.weather.shower_mode + 1) % 3) as RegionalWeather.Shower


static func _phase_name(phase: WorldAtmosphere.Phase) -> String:
	return String(WorldAtmosphere.Phase.find_key(phase)).to_lower().replace("_", " ")


# Checking

func _verify(what: String, good: bool, detail := "") -> void:
	_measured += 1
	if not good:
		_failed += 1
	print("%s  %s%s" % ["ok  " if good else "FAIL", what, "  (%s)" % detail if detail != "" else ""])


func _check() -> void:
	_check_orbits()
	_check_clock()
	_check_lamps()
	_check_signals()
	_check_paint()
	_check_daylight()
	_check_regions()
	_check_journey()
	await _check_server()


func _check_orbits() -> void:
	var off := 0.0
	var jump := 0.0
	var opposite := true
	var unit := true
	var before := WorldAtmosphere.sun_direction(0.0)
	for minute in range(1, 1441):
		var hour := minute / 60.0
		var sun := WorldAtmosphere.sun_direction(hour)
		var moon := WorldAtmosphere.moon_direction(hour)
		var want := sin((hour - 6.0) / 12.0 * PI) * cos(deg_to_rad(35.0))
		off = maxf(off, maxf(absf(sun.y - want), absf(sin(deg_to_rad(WorldAtmosphere.sun_elevation(hour))) - want)))
		opposite = opposite and absf(sun.y + moon.y) < 0.0001
		unit = unit and absf(sun.length() - 1.0) < 0.0001 and absf(moon.length() - 1.0) < 0.0001
		jump = maxf(jump, sun.angle_to(before))
		before = sun
	_verify("the sun follows its arc for 24 hours", off < 0.0001 and unit and jump < deg_to_rad(0.4), "off by %.6f, %.2f degrees a minute at most" % [off, rad_to_deg(jump)])
	var noon := WorldAtmosphere.sun_elevation(12.0)
	_verify("noon is highest, 06:00 and 18:00 are the horizon", absf(noon - 55.0) < 0.01 and absf(WorldAtmosphere.sun_elevation(6.0)) < 0.01
		and absf(WorldAtmosphere.sun_elevation(18.0)) < 0.01 and absf(WorldAtmosphere.sun_elevation(0.0) + 55.0) < 0.01, "%.1f degrees at noon" % noon)
	var rise := WorldAtmosphere.sun_direction(6.0)
	var fall := WorldAtmosphere.sun_direction(18.0)
	_verify("it rises east and sets west behind the mountains", rise.x > 0.8 and fall.x < -0.8 and fall.z < -0.3)
	_verify("the moon is up exactly when the sun is down", opposite)


func _check_clock() -> void:
	var good := true
	for sample: Array in [[0.0, 0.0], [600.0, 6.0], [1200.0, 12.0], [2399.0, 23.99], [2400.0, 0.0], [-600.0, 18.0], [2400.0 * 700000.0 + 900.0, 9.0]]:
		good = good and absf(WorldAtmosphere.compute_time_of_day_from_clock(sample[0], 2400.0) - sample[1]) < 0.0001
	for tiny: float in [-1e-18, -1e-9, 86399.9999999]:
		var hour := WorldAtmosphere.compute_time_of_day_from_clock(tiny, 2400.0)
		good = good and hour >= 0.0 and hour < 24.0
	good = good and WorldAtmosphere.compute_time_of_day_from_clock(5.0, 0.0) == 0.0
	_verify("server seconds give the hour, for any clock", good)
	var here := WorldAtmosphere.new()
	var there := WorldAtmosphere.new()
	here.setup(field, true)
	there.setup(field, true)
	here.day_length_seconds = 2400.0
	there.day_length_seconds = 2400.0
	here.sync_clock(1000.0)
	for i in 6000:
		here.advance(1.0 / 60.0)
	there.sync_clock(1100.0)
	_verify("a client that counts along agrees with the server", absf(here.time_of_day - there.time_of_day) < 0.00001, here.get_time_string())
	here.set_time_of_day(21.75)
	here.day_length_seconds = 900.0
	_verify("a set hour stays when the day's length changes", here.get_time_string() == "21:45" and here.is_night())
	var every := true
	for minute in 1440:
		here.set_time_of_day(minute / 60.0)
		every = every and here.get_time_string() == "%02d:%02d" % [floori(minute / 60.0), minute % 60]
	_verify("every minute reads right", every and WorldAtmosphere.time_string_at(6.5) == "06:30" and WorldAtmosphere.time_string_at(24.0) == "00:00")
	here.free()
	there.free()


func _check_lamps() -> void:
	var steepest := 0.0
	var ordered := true
	var agree := true
	var before := WorldAtmosphere.light_trigger_at(0.0)
	for minute in range(1, 1441):
		var hour := minute / 60.0
		var now := WorldAtmosphere.light_trigger_at(hour)
		steepest = maxf(steepest, absf(now - before))
		ordered = ordered and (now <= before if hour <= 12.0 else now >= before)
		if WorldAtmosphere.phase_at(hour) == WorldAtmosphere.Phase.NIGHT:
			agree = agree and now == 1.0
		if WorldAtmosphere.phase_at(hour) == WorldAtmosphere.Phase.MIDDAY:
			agree = agree and now == 0.0
		before = now
	_verify("lamps ramp up once at dusk and down once at dawn", ordered and steepest < 0.04, "%.3f a minute at most" % steepest)
	_verify("they are off all day and full all night", agree and WorldAtmosphere.light_trigger_at(12.0) == 0.0 and WorldAtmosphere.light_trigger_at(0.0) == 1.0
		and absf(WorldAtmosphere.light_trigger_at(18.4) - 0.5) < 0.2)


func _check_signals() -> void:
	var day := WorldAtmosphere.new()
	day.day_length_seconds = 1440.0
	day.set_time_of_day(0.0)
	var phases: Array[int] = []
	var nights: Array[bool] = []
	day.phase_changed.connect(func(phase: WorldAtmosphere.Phase) -> void: phases.append(phase))
	day.night_changed.connect(func(night: bool) -> void: nights.append(night and day.is_night()))
	for i in 1440 * 4:
		day.advance(0.25)
	_verify("dawn, midday, golden hour, dusk and night are each told once", phases == ([1, 2, 3, 4, 0] as Array[int]), str(phases))
	_verify("night ends once and begins once", nights == ([false, true] as Array[bool]))
	day.free()


func _check_paint() -> void:
	var jump := 0.0
	var spark := 0.0
	var black := INF
	var before := _numbers(WorldAtmosphere.look_at_hour(0.0))
	for step in range(1, 24 * 240 + 1):
		var hour := step / 240.0
		var look := WorldAtmosphere.look_at_hour(hour)
		var now := _numbers(look)
		for i in now.size():
			jump = maxf(jump, absf(now[i] - before[i]))
		before = now
		if absf(WorldAtmosphere.sun_elevation(hour)) < 0.2:
			spark = maxf(spark, look.light_energy)
		black = minf(black, look.ambient.srgb_to_linear().get_luminance() * look.ambient_energy)
	_verify("no colour or light jumps in a whole day, midnight included", jump < 0.02, "%.4f in 15 game seconds at most" % jump)
	_verify("the sun hands over to the moon in the dark between them", spark < 0.02, "%.4f" % spark)
	var night := WorldAtmosphere.look_at_hour(0.0)
	var noon := WorldAtmosphere.look_at_hour(12.0)
	_verify("night is blue, moonlit and never black", black > 0.08 and night.light_energy > 0.25 and night.light.b > night.light.r
		and night.horizon.get_luminance() < noon.horizon.get_luminance() * 0.5, "darkest ambient %.3f" % black)
	var golden := WorldAtmosphere.look_at_hour(17.2)
	_verify("golden hour is amber with long shadows", golden.light.r > golden.light.b * 1.8 and golden.light_way.y < 0.2 and golden.light_way.y > 0.1, "shadows %.1f times as long as things are tall" % (1.0 / tan(asin(golden.light_way.y))))


## The painterly day: richer than it was, gone before the lamps come on, and no dearer to draw.
func _check_daylight() -> void:
	var noon := WorldAtmosphere.look_at_hour(12.0)
	_verify("the noon sky is deeper and cleaner than it was", noon.zenith.get_luminance() < PALE_NOON["zenith"].get_luminance()
		and noon.middle.s > PALE_NOON["middle"].s and noon.horizon.s > PALE_NOON["horizon"].s
		and noon.zenith.get_luminance() < noon.middle.get_luminance() and noon.middle.get_luminance() < noon.horizon.get_luminance())
	_verify("a warm sun stands out from a cool sky fill", noon.light_energy / noon.ambient_energy > PALE_NOON["key"] * 1.05
		and noon.light.r > noon.light.b and noon.ambient.b > noon.ambient.r and noon.ambient_energy > 0.4,
		"%.2f to 1" % (noon.light_energy / noon.ambient_energy))
	var kept := WorldAtmosphere.PAINT.filter(func(row: Array) -> bool: return row[0] <= 6.2 or row[0] >= 17.4)
	var same := kept.size() == NIGHT_KEPT.size()
	for row: Array in kept:
		var want: Array = NIGHT_KEPT.get(row[0], [])
		same = same and want.size() == 7 and row[1] == Color(want[0]) and row[2] == Color(want[1]) and row[3] == Color(want[2]) \
			and row[5] == Color(want[3]) and row[6] == want[4] and row[7] == Color(want[5]) and row[8] == want[6]
	_verify("dusk, night and dawn keep their paint", same and WorldGrade.NIGHT_EXPOSURE == 1.14 and WorldGrade.NIGHT_CONTRAST == 1.32
		and WorldGrade.NIGHT_SATURATION == 1.16)
	var apart := true
	for minute in 1440:
		var hour := minute / 60.0
		apart = apart and (WorldAtmosphere.daylight_at(hour) == 0.0 or WorldAtmosphere.light_trigger_at(hour) == 0.0)
	_verify("daylight colours never meet the lamps", apart and WorldAtmosphere.daylight_at(12.0) == 1.0 and WorldAtmosphere.daylight_at(0.0) == 0.0)
	# The land's own shaders: no texture to read, and as they were until told of the day.
	var plain := true
	for path: String in ["res://scripts/world_gen/world_ground.gdshader", "res://scripts/world_gen/world_foliage.gdshader"]:
		var shader: Shader = load(path)
		var names := shader.get_shader_uniform_list().map(func(row: Dictionary) -> String: return row["name"])
		plain = plain and "day" in names and not shader.code.contains("sampler") and not shader.code.contains("for (") \
			and shader.code.contains("uniform float day = 0.0;")
	_verify("land and leaves use no texture and start out as at night", plain)
	var green := WorldShapes.LEAVES.map(func(leaf: Color) -> int: return leaf.to_rgba32())
	var leaves := true
	for id in WorldShapes.KINDS:
		var before: PackedColorArray = WorldShapes.arrays(id)[Mesh.ARRAY_COLOR]
		for tone in WorldShapes.TONES:
			var after := WorldShapes.toned(id, tone)
			leaves = leaves and after.size() == before.size()
			for i in after.size():
				# Only alpha may differ, and only on leaves: opaque paint does not draw it.
				leaves = leaves and Color(after[i], 1.0) == before[i] and (after[i].a == 1.0) != (before[i].to_rgba32() in green)
	_verify("plants gain a tone and not one more corner", leaves)
	var sky := WorldAtmosphere.new()
	add_child(sky)
	sky.setup(field, true)
	sky.set_process(false)
	sky._make_light()
	var paint := ShaderMaterial.new()
	paint.shader = load("res://scripts/world_gen/world_foliage.gdshader")
	sky.add_daylit(paint)
	sky.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	var told: Array[float] = []
	for hour: float in [12.0, 0.0]:
		sky.set_time_of_day(hour)
		sky.snap()
		told.append(paint.get_shader_parameter("day"))
	_verify("the sun drives the land, with the shadows it always had", told[0] > 0.6 and told[1] == 0.0
		and sky.key_light.directional_shadow_max_distance == 96.0 and not sky.rim_light.shadow_enabled
		and sky.key_light.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, str(told))
	sky.free()


static func _numbers(look: WorldAtmosphere.Look) -> PackedFloat32Array:
	var all := PackedFloat32Array([look.light_energy, look.ambient_energy])
	for paint: Color in [look.zenith, look.middle, look.horizon, look.glow, look.light, look.ambient, look.cloud_lit, look.cloud_shade]:
		all.append_array([paint.r, paint.g, paint.b])
	return all


func _place_weather(weather: RegionalWeather, id: StringName, seconds: float) -> void:
	var pad := field.poi(id)
	weather.set_focus(pad["x"], pad["z"])
	weather.snap(seconds)


## The first moment from here on when a spell is at least, or at most, this strong.
static func _when(spell: Callable, wanted: float) -> float:
	for seconds in range(0, 40000, 5):
		if absf(spell.call(float(seconds)) - wanted) < 0.001:
			return seconds
	return -1.0


func _check_regions() -> void:
	const P := RegionalWeather.Part
	var weather := RegionalWeather.new()
	weather.setup(field, false)
	var dry := _when(func(s: float) -> float: return RegionalWeather.shower_at(s) + RegionalWeather.breeze_at(s), 0.0)
	var wet := _when(RegionalWeather.shower_at, 1.0)
	var dull := _when(RegionalWeather.breeze_at, 1.0)
	_place_weather(weather, &"main_street", dry)
	var crisp := weather.part(P.GLOOM) < 0.02 and weather.part(P.SNOW) + weather.part(P.RAIN) + weather.part(P.DUST) < 0.01
	_place_weather(weather, &"main_street", dull)
	_verify("the town is crisp and sunny with a passing overcast", dry >= 0.0 and dull >= 0.0 and crisp and weather.part(P.GLOOM) > 0.25, "first overcast at %d s" % dull)
	_place_weather(weather, &"fire_lookout", dry)
	var flurries := weather.part(P.SNOW)
	var low := weather.blend(Vector4(0, 1, 0, 0), 80.0, dry)
	_verify("flurries fall on the high pass, not on low ground", flurries > 0.7 and low[P.SNOW] == 0.0 and weather.part(P.RAIN) == 0.0, "%.2f at the lookout" % flurries)
	_place_weather(weather, &"airfield", dry)
	_verify("Red Mesa is clear, warm and dusty", weather.part(P.DUST) > 0.6 and weather.part(P.WARMTH) > 0.8 and weather.part(P.GLOOM) < 0.05 and weather.part(P.SNOW) == 0.0)
	_place_weather(weather, &"lighthouse", dry)
	var mist := weather.part(P.MIST) > 0.35 and weather.part(P.RAIN) < 0.01
	_place_weather(weather, &"lighthouse", wet)
	var showers := weather.part(P.RAIN) > 0.9 and weather.part(P.GLOOM) > 0.7
	weather.shower_mode = RegionalWeather.Shower.OFF
	_place_weather(weather, &"lighthouse", wet)
	var stopped := weather.part(P.RAIN) == 0.0
	weather.shower_mode = RegionalWeather.Shower.ON
	_place_weather(weather, &"lighthouse", dry)
	_verify("Kelp Bay has sea mist, and showers by the clock or on demand", dry >= 0.0 and wet >= 0.0 and mist and showers and stopped and weather.part(P.RAIN) > 0.9, "first shower at %d s" % wet)
	var far := INF
	for pad in field.pads:
		var here := weather.blend(field.biome_weights(pad["x"], pad["z"]), pad["height"], dry)
		if pad["id"] not in [&"kelp_bay_port", &"lighthouse"]:
			far = minf(far, here[P.HAZE_END])
	weather.shower_mode = RegionalWeather.Shower.OFF
	far = minf(far, weather.blend(Vector4(0, 0, 0, 1), 10.0, dry)[P.HAZE_END])
	_verify("dry weather keeps the 8 to 10 km views", far >= 8000.0, "haze closes at %d m" % far)
	weather.free()


## Drive at 40 m/s from the summit through the town and the desert to the sea, and switch
## the rain on and off. Nothing may change by more than a sliver of its range in a frame.
func _check_journey() -> void:
	const FRAME := 1.0 / 60.0
	const RANGE: Array[float] = [1, 1, 1, 1, 1, 1, 1, 9, 1500, 10000]
	var weather := RegionalWeather.new()
	weather.setup(field, false)
	var stops: Array[StringName] = [&"fire_lookout", &"timber_lodge", &"main_street", &"desert_rose_motel", &"airfield", &"main_street", &"kelp_bay_port", &"lighthouse"]
	var worst := 0.0
	var seconds := 0.0
	var seen := {}
	var before := PackedFloat32Array()
	for i in stops.size() - 1:
		var a := field.poi(stops[i])
		var b := field.poi(stops[i + 1])
		var from := Vector2(a["x"], a["z"])
		var to := Vector2(b["x"], b["z"])
		var frames := int(from.distance_to(to) / 40.0 / FRAME)
		for k in frames:
			var at := from.lerp(to, k / float(frames))
			weather.set_focus(at.x, at.y)
			weather.advance(FRAME, seconds)
			seconds += FRAME
			if k % 60 == 0:
				seen[field.primary_biome(at.x, at.y)] = true
			if not before.is_empty():
				for part in RegionalWeather.PARTS:
					worst = maxf(worst, absf(weather.part(part) - before[part]) / RANGE[part])
			before = weather._now.duplicate()
	_verify("weather blends smoothly through all four regions", seen.size() == 4 and worst < 0.006, "%.4f of a range in a frame at most" % worst)
	worst = 0.0
	for k in 3000:
		weather.shower_mode = RegionalWeather.Shower.ON if k % 1500 < 750 else RegionalWeather.Shower.OFF
		weather.advance(FRAME, seconds)
		for part in RegionalWeather.PARTS:
			worst = maxf(worst, absf(weather.part(part) - before[part]) / RANGE[part])
		before = weather._now.duplicate()
	_verify("switching the rain is never a cut", worst < 0.006, "%.4f" % worst)
	weather.free()


func _check_server() -> void:
	var server := WorldAtmosphere.new()
	add_child(server)
	server.setup(field, true)
	server.sync_clock(5000.0)
	server.set_focus(2500.0, 5150.0)
	var from := server.time_of_day
	for i in 5:
		await get_tree().process_frame
	var drawn := 0
	for node in server.find_children("*", "", true, false):
		drawn += int(node is VisualInstance3D or node is WorldEnvironment)
	_verify("a server keeps time and weather with nothing to draw", drawn == 0 and server.key_light == null and server.environment == null
		and server.time_of_day > from and server.weather.part(RegionalWeather.Part.MIST) > 0.3)
	server.queue_free()
	await get_tree().process_frame
	var fits := true
	for make in WeatherParticles.MAKE:
		fits = fits and fposmod(WorldOrigin.SNAP, make["box"]) == 0.0 and make["count"] <= 2500
	_verify("particles are few and do not move when the origin does", fits)
