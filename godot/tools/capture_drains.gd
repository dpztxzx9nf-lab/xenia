extends Node
## Stills of the undergrounds with the player's own character in them, through their own camera.
## godot --path godot --resolution 1600x900 --fixed-fps 60 res://tools/capture_drains.tscn -- --no-signin --out=<folder> <shot>...
## A shot is room:<id>:<degrees>[:first] or way:<id>[:degrees][:first]. 0 degrees looks north, and at a way straight at it.

const Flood := preload("res://scripts/world_gen/storm_drains/flood.gd")
const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")

var p: Node3D


func _ready() -> void:
	var out := "user://"
	var shots: Array[String] = []
	var rough := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("room:") or arg.begins_with("way:"):
			shots.append(arg)
		elif arg.begins_with("--flood="):  # How full of water, 0 to 1.
			Flood.hold(float(arg.trim_prefix("--flood=")))
		elif arg == "--rough":  # Quick stills to look a place over, at half size and without shadows.
			rough = true
	# Nothing is drawn until a still is due. This needs --fixed-fps 60, or physics falls behind.
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for i in 12:
		await get_tree().physics_frame
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	p.zone.atmosphere.set_time_of_day(13.0)
	p.zone.atmosphere.snap()
	if rough:
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		get_viewport().scaling_3d_scale = 0.6
		for light: DirectionalLight3D in p.find_children("*", "DirectionalLight3D", true, false):
			light.shadow_enabled = false
	for shot in shots:
		var began := Time.get_ticks_msec()
		var parts := shot.split(":")
		var first := parts[-1] == "first"
		var turn := float(parts[2]) if parts.size() > 2 and parts[2].is_valid_float() else 0.0
		var spot: Vector3
		var yaw := deg_to_rad(turn)
		if parts[0] == "room":
			var back := Vector2(0, Sites.Plan.ROOMS[StringName(parts[1])]["half"] - 1.4).rotated(-yaw)
			spot = Sites.stand_in(StringName(parts[1]), back)
		else:
			var way: Dictionary = Sites.ways().filter(func(row: Dictionary) -> bool: return row["id"] == parts[1])[0]
			var street: Transform3D = way["street"]
			yaw += street.basis.get_euler().y
			var off := Vector3(0, 0.2, 5.0 if way["kind"] == &"mouth" else 3.2).rotated(Vector3.UP, deg_to_rad(turn))
			spot = street * off
			spot.y = maxf(spot.y, p.zone.field.height_at(spot.x, spot.z) + 0.1)
		var far: bool = p.player.global_position.distance_to(p.zone.to_global(spot)) > 150.0
		p.water.swimmer.leave()
		p.player.traversal = null
		p.player.global_position = p.zone.to_global(spot + Vector3.UP * 0.15)
		p.player.velocity = Vector3.ZERO
		p.zone.terrain.flush()
		p.zone.pois.flush()
		if p.player.camera_rig.get("first_person") != null:
			p.player.camera_rig.first_person = first
		for i in (150 if far else 45):
			p.player.health = 100.0
			p.player.look_yaw = yaw
			p.player.camera_rig.yaw = yaw
			p.player.camera_rig.pitch = -0.06 if parts[0] == "room" else -0.28
			await get_tree().physics_frame
			OS.delay_msec(40)  # What is drawn is made on another thread.
		var ready_in := Time.get_ticks_msec() - began
		RenderingServer.render_loop_enabled = true
		for i in (2 if rough else 4):
			await RenderingServer.frame_post_draw
		var file := shot.replace(":", "_") + ".jpg"
		get_viewport().get_texture().get_image().save_jpg(out.path_join(file), 0.9)
		RenderingServer.render_loop_enabled = false
		print("WROTE ", file, " at ", p.zone.to_local(p.player.global_position), " ready %d ms, drawn %d ms" % [ready_in, Time.get_ticks_msec() - began - ready_in], " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
