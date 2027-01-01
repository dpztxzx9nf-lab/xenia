extends Node
## The gut poncho on a man and a woman, standing and running, from all sides.
## xvfb-run godot --path godot --resolution 1280x720 res://tools/capture_poncho.tscn -- --no-signin --out=<folder>

const Poncho := preload("res://scripts/survival/gut_poncho.gd")

var out := "user://"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
	RenderingServer.render_loop_enabled = false
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(400, 400)
	ground.add_child(floor_mesh)
	add_child(ground)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("8FA3B5")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color("B9C4D0")
	sky.environment.ambient_light_energy = 0.7
	add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.7, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var eye := Camera3D.new()
	eye.fov = 34.0
	add_child(eye)
	for who: String in ["", "field"]:
		Boot.player_skin = "drift"
		Boot.player_tint = who
		var body: CharacterBody3D = load("res://scenes/player.tscn").instantiate()
		body.flat_ground = true
		add_child(body)
		for i in 20:
			await get_tree().physics_frame
		Poncho.wear(body.humanoid, true)
		body.humanoid.visible = true
		for pose: Array in [["stand", []], ["run", ["move_forward", "sprint"]]]:
			for action: String in pose[1]:
				Input.action_press(action)
			for i in 75:
				await get_tree().physics_frame
			for view: Array in [["front", Vector3(0.5, 0.3, -3.2)], ["side", Vector3(-3.2, 0.3, -0.3)], ["back", Vector3(0.6, 0.5, 3.2)]]:
				var turned: Vector3 = body.global_basis * view[1]
				eye.look_at_from_position(body.global_position + Vector3(0, 0.95, 0) + turned, body.global_position + Vector3(0, 0.95, 0))
				eye.make_current()
				RenderingServer.render_loop_enabled = true
				get_tree().paused = true
				for k in 3:
					await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().get_region(Rect2i(370, 0, 540, 720)).save_png(out.path_join("%s-%s-%s.png" % ["woman" if who == "" else "man", pose[0], view[0]]))
				get_tree().paused = false
				RenderingServer.render_loop_enabled = false
			for action: String in pose[1]:
				Input.action_release(action)
		body.queue_free()
		await get_tree().physics_frame
	print("PASS  capture_poncho  DONE")
	get_tree().quit()
