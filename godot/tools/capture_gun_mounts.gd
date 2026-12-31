extends Node3D
## Pictures of the pickup and the buggy with their guns, away from the world.
## godot --path godot res://tools/capture_gun_mounts.tscn -- --out=DIR

const Buggy := preload("res://scripts/vehicles/buggy_model.gd")
const Pickup := preload("res://scripts/vehicles/pickup_model.gd")


func _ready() -> void:
	var out := "/tmp/shots"
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			out = word.trim_prefix("--out=")
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.7, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("9FB4C4")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.6
	add_child(sky)
	var camera := Camera3D.new()
	camera.fov = 45.0
	add_child(camera)
	for kind in 2:
		for i in 4:
			var model: Node3D = [Pickup, Buggy][kind].new()
			model.kind = ["pickup_truck", "dune_buggy"][kind]
			add_child(model)
			model.dress(model.REGIONS[i])
			for look: Array in [["rear", Vector3(3.2, 3.2, 4.2)], ["top", Vector3(1.6, 4.4, -2.6)]]:
				camera.global_position = look[1]
				camera.look_at(Vector3(0, 1.4, 0.5))
				for f in 4:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg("%s/mount_%s_%d_%s.jpg" % [out, ["truck", "buggy"][kind], i, look[0]])
			model.free()
	get_tree().quit()
