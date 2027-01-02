extends Node
## Stills of each compound rank, with the player standing in the yard.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_base_ranks.tscn -- --no-signin --out=<folder>

const Save := preload("res://scripts/player_bases/player_base_save.gd")
const Tiers := preload("res://scripts/player_bases/base_tiers.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D


func _ready() -> void:
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	Save.path = "user://capture_base_ranks.json"
	Save.wipe()
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	var bases: Node3D = p.player_bases
	var spot := Vector3.INF
	for guess: Vector3 in [Places.stand([&"camp", 48.0, 36.0]), Places.stand([&"main_street", 70.0, 55.0]), Vector3(90, 0, 70)]:
		if bases.valid_surface(guess)["ok"]:
			spot = guess
			break
	p.player.global_position = p._open_ground(spot + Vector3(1.6, 0.2, 4.2))
	p.zone.terrain.flush()
	p.zone.pois.flush()
	for i in 20:
		await get_tree().physics_frame
	if not bases.plant_core(spot):
		print("no place: ", bases.last_error)
	bases._yaw = 0.0
	bases.gate_locked = false
	var camera := Camera3D.new()
	camera.far = 20000.0
	camera.fov = 68.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.top_level = true
	camera.cull_mask = p.player.camera_rig.camera.cull_mask & ~2
	add_child(camera)
	p.zone.atmosphere.set_time_of_day(13.0)
	p.zone.atmosphere.snap()
	for rank in range(Tiers.FIRST, Tiers.LAST + 1):
		bases.rank = rank
		bases.walls_tier = Tiers.walls_of(rank)
		bases._raise()
		var stand: Vector3 = bases.core_at() + Vector3(1.8, 0.15, 5.4)
		stand.y = Places.height_at(stand.x, stand.z) + 0.15
		p.player.global_position = p._open_ground(stand)
		p.player.look_yaw = PI
		for i in 24:
			p.player.health = 100.0
			await get_tree().physics_frame
		var at: Vector3 = bases.core_at()
		var from: Vector3 = at + (Vector3(6.4, 3.4, 11.2) if rank <= Tiers.CAMP else Vector3(9.2, 5.6, 17.4) if rank >= Tiers.STRONGHOLD else Vector3(8.5, 4.4, 16.5))
		from.y = maxf(from.y, Places.height_at(from.x, from.z) + 1.4)
		camera.global_position = p.zone.to_global(from)
		camera.look_at(p.zone.to_global(at + Vector3(0, 1.6 if rank >= Tiers.STRONGHOLD else 1.3, 0)))
		camera.make_current()
		for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
			layer.offset.x = 9999.0
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await RenderingServer.frame_post_draw
		var name := Tiers.id_of(rank)
		get_viewport().get_texture().get_image().save_jpg(out.path_join(name + ".jpg"), 0.9)
		print("WROTE ", name)
		RenderingServer.render_loop_enabled = false
	# The core UI for Camp, so the rank board is in the stills too.
	bases.rank = Tiers.CAMP
	bases.walls_tier = 0
	bases._raise()
	bases.builder.show_builder(bases)
	camera.current = false
	p.player.camera_rig.camera.make_current()
	for layer: CanvasLayer in p.find_children("*", "CanvasLayer", true, false):
		layer.offset.x = 0.0
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(out.path_join("core_ui.jpg"), 0.9)
	print("WROTE core_ui")
	Save.wipe()
	get_tree().quit()
