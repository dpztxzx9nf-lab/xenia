extends Node3D
## Pictures of the wild animals, to be looked at by a person. Needs a screen:
## godot --path godot res://tools/qa_wild_looks.tscn -- --shots=DIR [--only=all|poses|gaits|birds] [--coats=doe,elk_bull] [--far]

const Rig := preload("res://scripts/wildlife/wild_rig.gd")
const Body := preload("res://scripts/wildlife/wild_body.gd")
const Shapes := preload("res://scripts/wildlife/wild_shapes.gd")

const Birds := preload("res://scripts/wildlife/bird_body.gd")
const BirdRig := preload("res://scripts/wildlife/bird_rig.gd")

const POSES := {
	"stand": {}, "graze": {"graze": 1.0}, "alert": {"neck": 0.2, "ears": 1.0}, "bed": {"bed": 1.0}, "crouch": {"crouch": 1.0, "neck": -0.4, "ears": -0.7}, "threat": {"neck": -0.6, "jaw": 0.35, "ears": -1.0},
	"walk": {"pace": 1.2}, "run": {"pace": 11.0}, "sick": {"droop": 1.0}, "dead": {"flat": 1.0},
}

var _dir := "user://"
var _only := "all"
var _coats: Array = []
var _camera := Camera3D.new()
var _plain := false


func _ready() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--shots="):
			_dir = word.trim_prefix("--shots=")
		elif word.begins_with("--only="):
			_only = word.trim_prefix("--only=")
		elif word.begins_with("--coats="):
			_coats = Array(word.trim_prefix("--coats=").split(","))
		elif word == "--far":
			_plain = true
	DisplayServer.window_set_size(Vector2i(1600, 1000))
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color("AFC3CE")
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("BFD0E0")
	world.environment.ambient_light_energy = 0.35
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, 38, 0)
	sun.light_energy = 0.75
	sun.light_color = Color("FFF0DA")
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(120, 120)
	ground.material_override = Boot.matte(Color("8E9A74"))
	add_child(ground)
	add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	if _coats.is_empty():
		_coats = Shapes.COATS.keys()
	var took := Time.get_ticks_usec()
	var tris := {}
	for coat: String in _coats:
		tris[coat] = [Body.mesh(coat).surface_get_array_index_len(0) / 3, Body.mesh(coat, false).surface_get_array_index_len(0) / 3]
	print("drawn in %.1f ms each: %s" % [(Time.get_ticks_usec() - took) / 2000.0 / _coats.size(), tris])
	if _only == "birds":
		var birds: Array = Birds.BIRDS.keys()
		await _sheet("birds_ground", birds.map(func(bird: String) -> Array: return [bird, {}, 0.0, bird]), 4)
		await _sheet("birds_air", birds.map(func(bird: String) -> Array: return [bird, {"fly": 1.0, "beat": 0.0, "flat": 0.0}, 0.0, bird]), 4)
	elif _only == "all":
		for page in range(0, _coats.size(), 6):
			await _sheet("page_%d" % (page / 6), _coats.slice(page, page + 6).map(func(coat: String) -> Array: return [coat, {}, 0.0, coat]), 3)
	else:
		for coat: String in _coats:
			await _sheet("%s_%s" % [_only, coat], POSES.keys().map(func(pose: String) -> Array: return [coat, POSES[pose], 0.3, pose]), 4)
	get_tree().quit()


## Every one is drawn as large as its cell allows, whatever its size.
func _sheet(title: String, rows: Array, across: int) -> void:
	var made: Array[Node] = []
	var deep := ceili(float(rows.size()) / across)
	for i in rows.size():
		var row: Array = rows[i]
		var holder := Node3D.new()
		add_child(holder)
		var rig: Node3D = BirdRig.new() if Birds.known(row[0]) else Rig.new()
		holder.add_child(rig)
		rig.setup(row[0])
		if _plain:
			rig.shown.mesh = Body.mesh(row[0], false)
		for key: String in row[1]:
			rig.set(key, row[1][key])
		rig.snap()
		rig.set(&"_phase", row[2])
		rig.set(&"_clock", 3.0)
		rig.pose(0.0)
		var size := 1.0 / (float(rig.plan["length"]) + float(rig.plan["tall"]) * 0.5) if rig is not BirdRig else 1.0 / (float(rig.plan["span"]) * 1.7 if rig.fly > 0.5 else float(rig.plan["long"]) + float(rig.plan["tail"]) * 0.7 + float(rig.plan["neck"]) * 0.5)
		holder.scale = Vector3.ONE * size
		holder.position = Vector3((i % across - (across - 1) * 0.5) * 1.35, 0, (i / across - (deep - 1) * 0.5) * 3.4)
		holder.rotation_degrees.y = 62
		var label := Label3D.new()
		label.text = row[3]
		label.pixel_size = 0.0022
		label.modulate = Color("20242B")
		label.outline_size = 0
		add_child(label)
		label.global_rotation_degrees = Vector3(-90, 0, 0)
		label.global_position = holder.global_position + Vector3(0, 0.01, 0.55)
		made.append_array([holder, label])
	_camera.size = maxf(across * 1.35 / 1.6, deep * 1.25)
	_camera.position = Vector3(0, 5.6, 14.0)
	_camera.look_at(Vector3(0, 0.42, 0))
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dir, title])
	for node in made:
		node.queue_free()
	await get_tree().process_frame
