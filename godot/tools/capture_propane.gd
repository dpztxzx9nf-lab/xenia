extends "res://tools/qa_flamethrower.gd"
## A picture of every grill, rack and tank where it stands, by day.
## godot --path godot res://tools/capture_propane.tscn --fixed-fps 60 -- --no-signin --out=/some/folder [--only=1,5,case]


func _ready() -> void:
	var out := "user://"
	var only := PackedStringArray()
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			out = word.trim_prefix("--out=")
		elif word.begins_with("--only="):
			only = word.get_slice("=", 1).split(",")
	RenderingServer.render_loop_enabled = false  # Only the pictures are drawn. Needs --fixed-fps.
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	for pack in p._packs:
		pack["rest"] = 99999.0
	clear_all()
	brawl = p.player.brawl
	await field()
	var eye := Camera3D.new()
	eye.fov = 55.0
	eye.far = 90.0
	for sun: Node in p.find_children("*", "DirectionalLight3D", true, false):
		(sun as Light3D).shadow_enabled = false
	add_child(eye)
	var all: Node = p.propane
	for i: int in all.stands.size():
		if only and str(i) not in only and String(all.stands[i]["what"]) not in only:
			continue
		var one: Dictionary = all.stands[i]
		var began := Time.get_ticks_msec()
		var turn := Basis(Vector3.UP, one["yaw"])
		put(one["spot"] + turn * Vector3(-1.6, 0.4, 2.2))
		await until(func() -> bool: return one["node"] != null, 12.0)
		await ticks(20)
		if one["node"] == null:
			print("NOT THERE ", i, " ", one)
			continue
		var at: Vector3 = one["node"].global_position
		var from := at + turn * Vector3(2.4, 1.9, 4.6)
		var wall := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, from, 1))
		if wall:
			from = (wall["position"] as Vector3).lerp(at + Vector3.UP * 1.5, 0.1)
		eye.look_at_from_position(from, at + Vector3.UP * 0.6)
		eye.make_current()
		RenderingServer.render_loop_enabled = true
		for frame in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/site-%02d.jpg" % [out, i], 0.85)
		print("site ", i, " ", one["what"], " ", one["spot"], " took ", Time.get_ticks_msec() - began)
		RenderingServer.render_loop_enabled = false
	print("DONE")
	get_tree().quit()
