extends Node
## Stills of what comes out of a supply drop and a till when they are opened.
## godot --path godot --resolution 1280x720 --fixed-fps 60 res://tools/capture_loot_spill.tscn -- --no-signin --out=<folder>

const Places := preload("res://scripts/world_gen/live_places.gd")

var p: Node3D


func _ready() -> void:
	var out := "user://"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	RenderingServer.render_loop_enabled = false
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await _wait(12)
	for i in p._packs.size():
		p._send_to_sleep(i)
		p._packs[i]["rest"] = 1e9
	p.zone.atmosphere.set_time_of_day(13.0)
	p.zone.atmosphere.snap()
	var spot: Vector3 = Places.stand([&"main_street", 0.0, 6.0])
	spot.y = p.zone.field.height_at(spot.x, spot.z) + 0.2
	p.player.global_position = p.zone.to_global(spot)
	p.player.velocity = Vector3.ZERO
	p.zone.terrain.flush()
	p.zone.pois.flush()
	await _wait(60, 20)
	var events: Node3D = p.get_node("SupplyDrops")
	events.fast = true
	var at := spot + Vector3(0, 0, -3.4)
	at.y = p.zone.field.height_at(at.x, at.z)
	events.force_drop(at)
	events.drop.skip_to_landed()
	await _wait(120)
	events.drop.finish_unlock()
	for shot: Array in [["flying", 14], ["landed", 90]]:
		await _wait(shot[1])
		RenderingServer.render_loop_enabled = true
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(out.path_join("spill-%s.jpg" % shot[0]), 0.92)
		RenderingServer.render_loop_enabled = false
		print("WROTE ", shot[0])
	get_tree().quit()


func _wait(frames: int, pause := 0) -> void:
	for i in frames:
		p.player.health = 100.0
		p.player.look_yaw = 0.0
		p.player.camera_rig.yaw = 0.0
		p.player.camera_rig.pitch = -0.3
		await get_tree().physics_frame
		if pause:
			OS.delay_msec(pause)
