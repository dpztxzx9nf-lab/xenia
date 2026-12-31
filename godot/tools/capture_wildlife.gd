extends "res://tools/qa_wild_world.gd"
## Stills of the wildlife where it lives, with the player among it.
## godot --path godot --resolution 1920x1080 --fixed-fps 60 res://tools/capture_wildlife.tscn -- --no-signin --out=<folder> [--only=elk,bison]

## What is shown: the sort whose ground it stands on, who, how far the player stands, what they do, the hour.
const SHOTS := {
	"elk": [7, ["elk_bull", "elk_cow", "elk_cow", "elk_calf", "elk_cow", "elk_cow"], 24.0, "graze", 8.0],
	"bison": [11, ["bison_bull", "bison_cow", "bison_calf", "bison_cow", "bison_cow", "bison_bull", "bison_cow", "bison_cow"], 26.0, "graze", 17.6],
	"horses": [10, ["bay", "pinto", "buckskin", "grey", "bay"], 20.0, "run", 10.0],
	"cattle": [13, ["hereford", "angus", "holstein", "hereford", "holstein"], 14.0, "graze", 11.0],
	"wolves": [7, ["wolf", "wolf_black", "wolf"], 17.0, "meal", 9.0],
	"stag": [24, ["blight_stag", "blight_stag"], 11.0, "hunt", 19.0],
	"bear": [26, ["blight_bear"], 11.0, "hunt", 15.0],
	"ducks": [22, ["mallard", "mallard_hen", "mallard_hen", "mallard", "mallard_hen"], 31.0, "graze", 9.0],
	"turkeys": [19, ["turkey", "turkey_hen", "turkey_hen", "turkey_hen"], 9.0, "strut", 9.0],
	"moose": [12, ["moose_bull", "moose_cow"], 18.0, "graze", 8.0],
	"bighorn": [9, ["ram", "ewe", "ewe", "ram", "ewe"], 16.0, "graze", 10.0],
	"cougar": [16, ["cougar"], 9.0, "hunt", 16.0],
}


func _ready() -> void:
	var out := "user://"
	var only: PackedStringArray = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	Career.use_qa_account("qa_capture_wildlife")
	Save.path = "user://qa_capture_wildlife.json"
	# Nothing is drawn until there is something to see. Needs --fixed-fps 60.
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(10)
	w = p.get_node("Wildlife")
	p.zone.atmosphere.day_length_seconds = 1.0e9
	p.zone.atmosphere.climate.force_state(WorldWeather.State.CLEAR, 0.0)
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.top_level = true
	camera.fov = 40.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.cull_mask = p.player.camera_rig.camera.cull_mask
	add_child(camera)
	for shot: String in SHOTS:
		if only.is_empty() or shot in only:
			await _shoot(shot, camera, out)
	get_tree().quit()


func _shoot(shot: String, camera: Camera3D, out: String) -> void:
	var how: Array = SHOTS[shot]
	RenderingServer.render_loop_enabled = false
	await empty()
	clear_all()
	p.zone.atmosphere.set_time_of_day(how[4])
	var homes: Array[Dictionary] = Spawns.sort_near(how[0], Vector2(0, -600), 4200.0)
	var spot2: Vector2 = homes[homes.size() / 3]["spot"]
	var spot := Vector3(spot2.x, 0, spot2.y)
	spot.y = maxf(Places.height_at(spot.x, spot.z), Spawns.water_at(spot.x, spot.z) if is_finite(Spawns.water_at(spot.x, spot.z)) else -50.0)
	var way := Vector3.FORWARD
	for i in 16:
		# From the higher side, dry.
		var to := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 16.0)
		var at := spot + to * float(how[2])
		var best := spot + way * float(how[2])
		if not is_finite(Spawns.water_at(at.x, at.z)) and (is_finite(Spawns.water_at(best.x, best.z)) or Places.height_at(at.x, at.z) > Places.height_at(best.x, best.z)):
			way = to
	var stand := spot + way * float(how[2])
	await stand_at(stand, spot)
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await both(8)
	var all := herd(how[1], spot - Vector3(5, 0, 4), how[0])
	for one: Node3D in all:
		one.rotation.y = w.dice.randf() * TAU
		one.heading = one.forward()
		if one is Wildlife.Fowl:
			one.position += Vector3(w.dice.randf_range(-2, 2), 0, w.dice.randf_range(-2, 2))
	if &"bleeding" in p.player:
		p.player.bleeding = 0.0
	p.player.dying = how[3] != "hunt"  # Nobody they would mind.
	match how[3]:
		"run":
			all[0].raise_alarm(stand)
			live(1.6)
		"meal":
			var elk: Node3D = w.add_wild("elk_cow", spot, 1.0)
			elk.take_hit(50.0)
			for i in all.size():
				all[i].position = spot + Vector3(1.6, 0, 0).rotated(Vector3.UP, i * 2.0)
				all[i]._dine(elk)
			for i in 3:
				w._send_up("vulture", spot, 12.0 + i * 5.0, 15.0 + i * 4.0)
			live(4.0)
		"hunt":
			live(1.1)
		_:
			live(6.0)
			if how[3] == "strut":
				all[0].bird.strut = 1.0
				live(1.0)
	quiet()
	p.player.dying = false
	var back := (stand - spot).normalized()
	var side := back.cross(Vector3.UP)
	camera.global_position = p.zone.to_global(on_land(stand + back * 3.2 + side * 1.3) + Vector3.UP * 2.1)
	var middle: Vector3 = all.reduce(func(sum: Vector3, one: Node3D) -> Vector3: return sum + one.position, Vector3.ZERO) / all.size()
	camera.look_at(p.zone.to_global(middle) + Vector3.UP * 0.9)
	camera.make_current()
	w.process_mode = Node.PROCESS_MODE_DISABLED
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await get_tree().process_frame
		camera.make_current()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(shot + ".png"))
	w.process_mode = Node.PROCESS_MODE_INHERIT
	print("WROTE ", shot, " ", spot)
