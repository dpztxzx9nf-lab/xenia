extends Node
## Takes the lobby's wallpapers: real screenshots of places in the live open world and of the
## Gun Range, each with the sky behind it and how near everything in it is (see lobby_view.gd):
## godot --path godot res://tools/capture_wallpapers.tscn -- --no-signin --out=<folder>
##   [--only=harbor_docks,gun_range] [--draft]   small pictures without the sky and the depth
##
## Everything seen is what the game itself draws. Only words that float over things to use, the
## rings of the extraction points and the people are left out, and the clock is stopped.

const SIZE := Vector2i(2560, 1066)
const SHARP := 2  # Drawn this much larger, then made smaller.
const SKY_WIDER := 1.10
const NEAR := 2.5  # Metres at which the depth picture is full red.
## `at` and `look` are metres from the middle of the place, with y over the ground there.
const SHOTS: Array[Dictionary] = [
	{"id": "highway_dusk", "pad": &"main_street", "at": Vector3(6, 3, 72), "look": Vector3(-27, 5, 41), "hour": 17.6},
	{"id": "golden_overpass", "at": Vector3(352, 13.4, -65), "look": Vector3(290, 14.5, -86), "hour": 17.5},
	{"id": "harbor_docks", "pad": &"kelp_bay_port", "at": Vector3(36, 6, 352), "look": Vector3(-31.5, 14, 304), "hour": 17.6, "water": true},
	{"id": "desert_airfield", "pad": &"airfield", "at": Vector3(30, 5, -112), "look": Vector3(-42, 12, -57), "hour": 17.7},
	{"id": "mountain_pass", "pad": &"timber_lodge", "at": Vector3(20, 12, 60), "look": Vector3(-38, 13, 2), "hour": 17.2},
	{"id": "pine_overlook", "pad": &"fire_lookout", "at": Vector3(2, 4, 21), "look": Vector3(8, 7.5, -20), "hour": 18.2},
	{"id": "night_outpost", "pad": &"camp", "at": Vector3(-16, 3, 26), "look": Vector3(8, 4.4, 2), "hour": 19.2,
		"flares": [Vector2(-8, 13), Vector2(-3, 18), Vector2(5, 12)]},
	{"id": "gun_range", "at": Vector3(1.5, 3.2, -7.5), "look": Vector3(5.0, 5.2, -40)},
]
const DEPTH := """
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never, depth_test_disabled, cull_disabled;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float sea = -100000.0;
uniform float nearest = 2.5;
const float NEAR_SIDE = 0.05;
const float FAR_SIDE = 20000.0;
void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
void fragment() {
	// Nothing at all is 0 here, and the near side is 1.
	float z = texture(depth, SCREEN_UV).r;
	float ahead = NEAR_SIDE * FAR_SIDE / (z * (FAR_SIDE - NEAR_SIDE) + NEAR_SIDE);
	vec2 aside = (SCREEN_UV * 2.0 - 1.0) * ahead / vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	vec3 seen = vec3(aside, -ahead);
	float open = ahead > 0.9 * FAR_SIDE ? 1.0 : 0.0;
	vec3 world = (INV_VIEW_MATRIX * vec4(seen, 1.0)).xyz;
	// Dark values come out of the renderer a little darker, so nearness is sent as something light.
	float near = clamp(nearest / length(seen), 0.0, 1.0) * (1.0 - open);
	ALBEDO = vec3(0.25 + 0.75 * sqrt(near), world.y < sea && open < 0.5 ? 1.0 : 0.0, open);
}
"""

var out := ""
var only := PackedStringArray()
var draft := false
var world: Node3D
var _eye: Camera3D  # What streaming and the lamps go by.
var _view: SubViewport
var _camera: Camera3D
var _gauge: MeshInstance3D
var _plain := Environment.new()


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var part := arg.split("=")
		match part[0]:
			"--out": out = part[1]
			"--only": only = part[1].split(",")
			"--draft": draft = true
	if out == "" or DisplayServer.get_name() == "headless":
		push_error("Give --out=<folder> and run it with a display.")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_plain.background_mode = Environment.BG_COLOR
	_plain.background_color = Color.BLACK
	_build_view()
	var range_wanted := false
	for shot in SHOTS:
		if not only.is_empty() and shot["id"] not in only:
			continue
		if shot["id"] == "gun_range":
			range_wanted = true
			continue
		if world == null:
			_open_world()
		await _in_world(shot)
		await _take(shot)
	if range_wanted:
		await _in_range()
	get_tree().quit()


func _build_view() -> void:
	_eye = Camera3D.new()
	_eye.far = 20000.0
	add_child(_eye)
	_view = SubViewport.new()
	_view.size = Vector2i(960, 400) if draft else SIZE * SHARP
	_view.msaa_3d = Viewport.MSAA_2X
	_view.positional_shadow_atlas_size = 4096
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera = Camera3D.new()
	_camera.far = 20000.0
	_view.add_child(_camera)
	_gauge = MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(2, 2)
	_gauge.mesh = sheet
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = DEPTH
	paint.set_shader_parameter("nearest", NEAR)
	paint.render_priority = Material.RENDER_PRIORITY_MAX
	_gauge.material_override = paint
	_gauge.extra_cull_margin = 16000.0
	_gauge.position.z = -1.0
	_gauge.hide()
	_camera.add_child(_gauge)


func _open_world() -> void:
	world = load("res://scenes/play.tscn").instantiate()
	add_child(world)
	for i in world._packs.size():
		world._send_to_sleep(i)
		world._packs[i]["rest"] = 99999.0
	world.player.set_physics_process(false)
	world.player.hide()
	world.extract_beacons.hide()
	world._waypoints.hide()
	world.zone.atmosphere.paused = true


func _in_world(shot: Dictionary) -> void:
	var zone: Node3D = world.zone
	var middle := Vector3.ZERO
	if shot.has("pad"):
		var pad: Dictionary = zone.field.poi(shot["pad"])
		middle = Vector3(pad["x"], 0, pad["z"])
	var at: Vector3 = shot["at"] + middle
	var look: Vector3 = shot["look"] + middle
	at.y += maxf(zone.height_at(at.x, at.z), WorldField.SEA)
	look.y += maxf(zone.height_at(look.x, look.z), WorldField.SEA)
	zone.atmosphere.sync_clock(300.0)
	zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	zone.atmosphere.set_time_of_day(shot["hour"])
	var stand := Vector3(at.x, maxf(zone.height_at(at.x, at.z), WorldField.SEA) + 0.1, at.z)
	world.player.global_position = zone.to_global(stand)
	zone.look_from(at.x, at.z)
	zone.load_all()
	for spot: Vector2 in shot.get("flares", []):
		var on := Vector2(middle.x, middle.z) + spot
		world.field_kit.put_flare(zone.to_global(Vector3(on.x, zone.height_at(on.x, on.y) + 0.6, on.y)), Vector3(0.1, 0.4, 0.1))
	for i in 40 if shot.has("flares") else 12:
		world.player.global_position = zone.to_global(stand)
		_aim(zone.to_global(at), zone.to_global(look))
		await get_tree().process_frame
	world.night_lights.refresh()
	var ahead := (-_eye.global_basis.z).slide(Vector3.UP).normalized()
	print("%s  toward the sun from the lobby: %s" % [shot["id"], Basis.looking_at(ahead).inverse() * WorldAtmosphere.sun_direction(shot["hour"])])
	(_gauge.material_override as ShaderMaterial).set_shader_parameter("sea", zone.to_global(Vector3(0, WorldField.SEA + 0.1, 0)).y if shot.get("water", false) else -100000.0)


func _in_range() -> void:
	if world:
		world.queue_free()
		await get_tree().process_frame
	Boot.range_mode = "free"
	world = load("res://scenes/gun_range.tscn").instantiate()
	add_child(world)
	world.player.set_physics_process(false)
	world.player.hide()
	(_gauge.material_override as ShaderMaterial).set_shader_parameter("sea", -100000.0)
	var shot: Dictionary = SHOTS.filter(func(row: Dictionary) -> bool: return row["id"] == "gun_range")[0]
	var floor_at := Vector3(0, world.FLOOR_Y, 0)
	for i in 12:
		_aim(floor_at + shot["at"], floor_at + shot["look"])
		await get_tree().process_frame
	await _take(shot)


## The lobby camera's own lens, so the ground agrees with the deck the character stands on.
func _aim(at: Vector3, look: Vector3) -> void:
	for camera: Camera3D in [_eye, _camera]:
		camera.fov = 50.0
		camera.look_at_from_position(at, look)
	_eye.make_current()


func _draw() -> Image:
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	return image


func _take(shot: Dictionary) -> void:
	for label: Label3D in world.find_children("*", "Label3D", true, false):
		if label.billboard != BaseMaterial3D.BILLBOARD_DISABLED or label.no_depth_test:
			label.layers = 0
	var path := out.path_join(shot["id"])
	var seen := 1 | (0xFFFFF & ~2)  # Everything but the pins of the corner map.
	_camera.cull_mask = seen
	var plate: Image = await _draw()
	if draft:
		plate.save_png(path + ".png")
		return
	_view.size = Vector2i(roundi(SIZE.x * SKY_WIDER), SIZE.y) * SHARP
	_camera.cull_mask = 0
	var sky: Image = await _draw()
	_view.size = SIZE * SHARP
	_camera.cull_mask = seen
	_gauge.show()
	_camera.environment = _plain
	_view.msaa_3d = Viewport.MSAA_DISABLED
	var gauge: Image = await _draw()
	_view.msaa_3d = Viewport.MSAA_2X
	_camera.environment = null
	_gauge.hide()

	plate.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
	sky.resize(sky.get_width() / SHARP, SIZE.y, Image.INTERPOLATE_LANCZOS)
	gauge.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	plate.save_png(path + "_full.png")
	_cut_out(plate, sky, gauge)
	plate.save_webp(path + ".webp", true, 0.92)
	sky.get_region(Rect2i(0, 0, sky.get_width(), SIZE.y / 2)).save_webp(path + "_sky.webp", true, 0.92)
	gauge.resize(SIZE.x / 2, SIZE.y / 2, Image.INTERPOLATE_BILINEAR)
	_keep_two(gauge)
	gauge.save_webp(path + "_depth.webp", true, 0.95)
	var thumb := Image.load_from_file(path + "_full.png")
	var wide := roundi(SIZE.y * 424.0 / 238.0)
	thumb = thumb.get_region(Rect2i((SIZE.x - wide) / 2, 0, wide, SIZE.y))
	thumb.resize(424, 238, Image.INTERPOLATE_LANCZOS)
	thumb.save_webp(path + "_thumb.webp", true, 0.9)
	print("WROTE ", shot["id"])


## See-through where there is only sky. Halos and smoke in front of it leave no depth, but do
## not look like the bare sky either.
func _cut_out(plate: Image, sky: Image, gauge: Image) -> void:
	plate.convert(Image.FORMAT_RGBA8)
	var bare := sky.get_region(Rect2i((sky.get_width() - SIZE.x) / 2, 0, SIZE.x, SIZE.y)).get_data()
	var seen := plate.get_data()
	var told := gauge.get_data()
	for i in SIZE.x * SIZE.y:
		var open := told[i * 3 + 2]
		if open == 0:
			continue
		var apart := maxi(absi(seen[i * 4] - bare[i * 3]), maxi(absi(seen[i * 4 + 1] - bare[i * 3 + 1]), absi(seen[i * 4 + 2] - bare[i * 3 + 2])))
		seen[i * 4 + 3] = maxi(255 - open, clampi((apart - 6) * 16, 0, 255))
	plate.set_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8, seen)


## Nearness as lobby_view.gd reads it, and the water.
func _keep_two(gauge: Image) -> void:
	var told := gauge.get_data()
	for i in range(0, told.size(), 3):
		var near := maxf((told[i] / 255.0 - 0.25) / 0.75, 0.0)
		told[i] = roundi(near * near * 255.0)
		told[i + 2] = 0
	gauge.set_data(gauge.get_width(), gauge.get_height(), false, Image.FORMAT_RGB8, told)
