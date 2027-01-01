extends Node3D
## Pictures of the car parts on every class of vehicle, and of each part lying about.
## xvfb-run -a godot --path godot res://tools/capture_car_parts.tscn -- --out=DIR [--only=muscle_car]

const Parts := preload("res://scripts/vehicle_gear/car_parts.gd")
const Meshes := preload("res://scripts/vehicle_gear/car_part_meshes.gd")
const MODELS := {
	"pickup_truck": preload("res://scripts/vehicles/pickup_model.gd"),
	"muscle_car": preload("res://scripts/vehicles/muscle_model.gd"),
	"dune_buggy": preload("res://scripts/vehicles/buggy_model.gd"),
	"dirt_bike": preload("res://scripts/vehicles/dirt_bike_model.gd"),
}
const SETS := {
	"scrap": ["push_bar", "scrap_plates", "jerry_rack", "roof_rack", "mud_tires"],
	"found": ["bull_bar", "steel_plates", "long_tank", "cargo_box", "intake", "chains", "muffler"],
	"heavy": ["ram_plow", "heavy_plates", "jerry_rack", "roof_rack", "supercharger", "run_flats"],
	"bike_a": ["crash_bars", "scrap_plates", "jerry_rack", "roof_rack", "intake", "mud_tires"],
	"bike_b": ["crash_bars", "steel_plates", "long_tank", "chains", "muffler"],
}


class Craft extends Node3D:
	var vehicle_class := ""
	var model: Node3D


func _ready() -> void:
	var out := "/tmp/shots"
	var only := ""
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--out="):
			out = word.trim_prefix("--out=")
		if word.begins_with("--only="):
			only = word.trim_prefix("--only=")
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.7, 0)
	sun.shadow_enabled = true
	sun.light_energy = 0.55
	add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(-0.5, -2.2, 0)
	fill.light_energy = 0.2
	add_child(fill)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("9FB4C4")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.35
	add_child(sky)
	var camera := Camera3D.new()
	camera.fov = 40.0
	add_child(camera)
	for kind: String in MODELS:
		if only != "" and only != kind:
			continue
		for title: String in SETS:
			if title.begins_with("bike") != (kind == "dirt_bike"):
				continue
			var craft := Craft.new()
			craft.vehicle_class = kind
			craft.model = MODELS[kind].new()
			craft.model.kind = kind
			craft.add_child(craft.model)
			add_child(craft)
			craft.model.dress(craft.model.REGIONS[0])
			var build := 0
			for id: String in SETS[title]:
				build = Parts.with(build, id)
			Meshes.wear(craft, build)
			var far := 0.5 if kind == "dirt_bike" else 1.0
			for look: Array in [["front", Vector3(-4.2, 2.7, -5.2)], ["rear", Vector3(4.4, 3.0, 5.0)]]:
				camera.global_position = look[1] * far
				camera.look_at(Vector3(0, 0.85 if far == 1.0 else 0.65, 0))
				await _shoot("%s/%s_%s_%s.jpg" % [out, kind, title, look[0]])
			craft.free()
	if only == "" or only == "loose":
		var i := 0
		var row := Node3D.new()
		add_child(row)
		for id: String in Parts.PARTS:
			var part := Meshes.make(id)
			part.position = Vector3((i % 6 - 2.5) * 1.25, 0.0, (i / 6) * 1.25 - 1.2)
			part.rotation.y = 0.35
			row.add_child(part)
			prints(id, part.mesh.get_aabb(), part.mesh.surface_get_array_len(0))
			i += 1
		camera.global_position = Vector3(0, 3.6, 5.0)
		camera.look_at(Vector3(0, 0.1, 0.1))
		await _shoot(out + "/loose.jpg")
	get_tree().quit()


func _shoot(path: String) -> void:
	for f in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path)
