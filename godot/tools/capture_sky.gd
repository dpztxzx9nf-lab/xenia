extends Node3D
## Stills of the live open world's sky at any hour, with its landmarks and lamps and nobody in it:
## godot --path godot res://tools/capture_sky.tscn -- --out=<folder> [--only=midday,night]
##   [--hour=20.5,5.5] [--size=640x360] [--eye=x,up,z,look x,y,z,fov]
##   [--weather=300]   seconds on the weather's own clock: 300 is clear, 1130 a passing overcast
##   [--state=3]       one of WorldWeather.State, held; [--flash=0.03] seconds into a lightning flash
##
## `at` is a world place with y measured from the ground; `look` is a plain world place.

const Zone := preload("res://scripts/world_gen/live_zone.gd")
const Lamps := preload("res://scripts/world_gen/night_lights.gd")
const SHOTS: Array[Dictionary] = [
	{"name": "01_sky_midday", "hour": 12.0, "at": Vector3(75, 13, 180), "look": Vector3(-900, 420, -2000), "fov": 62.0},
	{"name": "02_sky_golden_sunset", "hour": 17.6, "at": Vector3(150, 14, 58), "look": Vector3(-900, 240, -420), "fov": 62.0},
	{"name": "03_sky_moonlit_night", "hour": 20.0, "at": Vector3(-125, 9, -45), "look": Vector3(800, 330, 520), "fov": 62.0},
]

var zone: Zone
var camera: Camera3D
var _flash := -1.0


func _ready() -> void:
	var out := ""
	var only := PackedStringArray()
	var hours := PackedFloat64Array()
	var size := Vector2i(1280, 720)
	var weather := 300.0
	var eye := PackedFloat64Array()
	var held := -1
	var flash := -1.0
	for arg in OS.get_cmdline_user_args():
		var part := arg.split("=")
		match part[0]:
			"--out": out = part[1]
			"--only": only = part[1].split(",")
			"--hour": hours = part[1].split_floats(",")
			"--size": size = Vector2i(int(part[1].get_slice("x", 0)), int(part[1].get_slice("x", 1)))
			"--weather": weather = float(part[1])
			"--state": held = int(part[1])
			"--flash": flash = float(part[1])
			"--eye": eye = part[1].split_floats(",")
	if out == "" or DisplayServer.get_name() == "headless":
		push_error("Give --out=<folder> and run it with a display.")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(out)
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	get_window().size = size
	get_viewport().msaa_3d = Viewport.MSAA_4X
	zone = Zone.new()
	add_child(zone)
	zone.build()
	zone.atmosphere.paused = true
	zone.atmosphere.sync_clock(weather)
	if held >= 0:
		zone.atmosphere.climate.force_state(held as WorldWeather.State, 0.0)
	_flash = flash
	camera = Camera3D.new()
	camera.near = 0.3
	camera.far = 20000.0
	add_child(camera)
	camera.make_current()
	var lamps := Lamps.new()
	add_child(lamps)
	lamps.setup(zone, camera)
	var failed := 0
	for shot in SHOTS:
		if not only.is_empty() and not Array(only).any(func(want: String) -> bool: return want in shot["name"]):
			continue
		var view := shot.duplicate()
		if eye.size() == 7:
			view.merge({"at": Vector3(eye[0], eye[1], eye[2]), "look": Vector3(eye[3], eye[4], eye[5]), "fov": eye[6]}, true)
		if hours.is_empty():
			failed += int(not await _still(view, lamps, size, out))
		for hour in hours:
			view["hour"] = hour
			view["name"] = "%s_%05.2f" % [shot["name"], hour]
			failed += int(not await _still(view, lamps, size, out))
	get_tree().quit(mini(failed, 1))


func _still(view: Dictionary, lamps: Node3D, size: Vector2i, out: String) -> bool:
	var at: Vector3 = view["at"]
	zone.recentre(at.x, at.z)
	zone.look_from(at.x, at.z)
	zone.atmosphere.set_time_of_day(view["hour"])
	zone.load_all()
	at.y += maxf(zone.height_at(at.x, at.z), WorldField.SEA)
	camera.fov = view["fov"]
	camera.look_at_from_position(zone.to_global(at), zone.to_global(view["look"]))
	lamps.refresh()
	for i in 6:
		await get_tree().process_frame
	if _flash >= 0.0:
		var sky: WorldAtmosphere = zone.atmosphere
		sky.set_process(false)
		sky.climate.strike(400.0)
		sky.climate.flash_way = ((view["look"] - at) * Vector3(1, 0, 1)).normalized()
		sky.advance(_flash)
		await get_tree().process_frame
		sky.set_process(true)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var file := out.path_join(view["name"] + ".png")
	var good := image.get_size() == size and zone.terrain.is_settled() and zone.pois.is_settled() and image.save_png(file) == OK
	print("%s  %s at %s, %s" % ["ok  " if good else "FAIL", view["name"], zone.atmosphere.get_time_string(), image.get_size()])
	return good
