extends Node3D
## Photographs the dressing of the open world on the live zone itself, day or night.
##   xvfb-run -a godot --path godot res://tools/qa_world_props.tscn -- --capture=<dir>
##   ... --only=town_night                          one of SHOTS
##   ... --signs or --signs=night                  the first sign of each place, from the road
##   ... --eye=x,up,z,look x,look up,look z,fov,hour   from anywhere; heights are over the ground

const LiveZone := preload("res://scripts/world_gen/live_zone.gd")
const NightLights := preload("res://scripts/world_gen/night_lights.gd")
const SIZE := Vector2i(1600, 900)
## [name, eye, look, field of view, hour].
const SHOTS: Array[Array] = [
	["01_town_entrance_sign", Vector3(10.5, 2.2, -201), Vector3(5.5, 3.0, -160), 50.0, 10.5],
	["02_desert_roadside", Vector3(4164, 2.3, -14), Vector3(4185, 1.6, -11), 52.0, 10.0],
	["03_town_lamps_at_night", Vector3(197, 2.4, 22), Vector3(140, 4.2, 12), 48.0, 22.5],
]


func _ready() -> void:
	var folder := ""
	var signs := -1.0
	var eyes := false
	var shots := SHOTS.duplicate()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			folder = arg.trim_prefix("--capture=")
		elif arg.begins_with("--only="):
			shots = shots.filter(func(shot: Array) -> bool: return shot[0] == arg.trim_prefix("--only="))
		elif arg.begins_with("--signs"):
			signs = 22.5 if arg == "--signs=night" else 11.0
		elif arg.begins_with("--eye="):
			var n := arg.trim_prefix("--eye=").split_floats(",")
			if not eyes:
				shots.clear()
			eyes = true
			shots.append(["eye_%d" % shots.size(), Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5]), n[6], n[7]])
	if folder == "" or DisplayServer.get_name() == "headless":
		push_error("Needs --capture=<dir> and a display; use xvfb-run on a server.")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(folder)
	get_window().size = SIZE
	get_window().content_scale_size = SIZE
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var camera := Camera3D.new()
	camera.near = 0.2
	camera.far = 20000.0
	add_child(camera)
	camera.make_current()
	var zone := LiveZone.new()
	add_child(zone)
	zone.build()
	zone.atmosphere.paused = true
	var lamps := NightLights.new()
	add_child(lamps)
	lamps.setup(zone, camera)
	var props := zone.get_node(^"Stage/Props") as WorldFieldProps
	props.flush()
	if signs >= 0.0:
		shots.clear()
		for id in props._layout.signs:
			var sign: Transform3D = props._layout.signs[id][0]
			var from := sign * Vector3(-7.5, 0, 22.0)
			shots.append(["sign_%s" % id, Vector3(from.x, 2.0, from.z), Vector3(sign.origin.x, 3.0, sign.origin.z), 52.0, signs])
	for shot in shots:
		var eye := _over(zone.field, shot[1])
		zone.recentre(eye.x, eye.z)
		camera.global_position = zone.to_global(eye)
		camera.look_at(zone.to_global(_over(zone.field, shot[2])))
		camera.fov = shot[3]
		zone.look_from(eye.x, eye.z)
		zone.atmosphere.set_time_of_day(shot[4])
		zone.load_all()
		props.flush()
		lamps.refresh()
		for k in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := folder.path_join("%s.png" % shot[0])
		get_viewport().get_texture().get_image().save_png(path)
		print("captured %s, %d draws, %d triangles" % [path, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	zone.queue_free()
	lamps.queue_free()
	await get_tree().process_frame
	WorldShapes.clear()
	PoiMaterials.clear()
	get_tree().quit()


static func _over(field: WorldField, spot: Vector3) -> Vector3:
	return Vector3(spot.x, maxf(field.height_at(spot.x, spot.z), 0.0) + spot.y, spot.z)
