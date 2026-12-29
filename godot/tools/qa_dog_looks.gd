extends Node3D
## Pictures of every breed, coat and pose, to be looked at by a person. Needs a screen:
## godot --path godot res://tools/qa_dog_looks.tscn -- --shots=DIR [--only=breeds|coats|poses|gaits] [--breed=lab]

const Rig := preload("res://scripts/wildlife/dog_rig.gd")
const Body := preload("res://scripts/wildlife/dog_body.gd")

const POSES := {
	"stand": {}, "sit": {"sit": 1.0}, "lie": {"lie": 1.0}, "curl up": {"lie": 1.0, "curl": 1.0}, "bow": {"bow": 1.0, "tail": 0.7, "wag": 1.0}, "point": {"point": 1.0, "tail": 0.3, "ears": 1.0},
	"track": {"nosing": 1.0, "pace": 1.2}, "scratch": {"sit": 1.0, "scratch": 1.0}, "howl": {"sit": 1.0, "neck": 0.55, "head": 0.55, "jaw": 0.28, "ears": -0.6}, "guard": {"crouch": 0.4, "tail": 0.75, "ears": 1.0, "jaw": 0.18, "neck": -0.2},
	"pant": {"pant": 1.0}, "hurt": {"flat": 1.0},
}
const GAITS := {"walk": 1.0, "trot": 3.2, "gallop": 9.0}

var _dir := "user://"
var _only := ""
var _breed := "shepherd"
var _heads := false
var _camera := Camera3D.new()


func _ready() -> void:
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--shots="):
			_dir = word.trim_prefix("--shots=")
		elif word.begins_with("--only="):
			_only = word.trim_prefix("--only=")
		elif word.begins_with("--breed="):
			_breed = word.trim_prefix("--breed=")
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
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	(floor_mesh.mesh as PlaneMesh).size = Vector2(40, 40)
	floor_mesh.material_override = Boot.matte(Color("8E9A74"))
	add_child(floor_mesh)
	add_child(_camera)
	_camera.fov = 26
	if _only in ["", "breeds"]:
		await _sheet("breeds", Body.SHAPES.keys().map(func(breed: String) -> Array: return [breed, {}, 1.0]), 5, 1.45)
	if _only in ["", "coats"]:
		var rows := []
		for breed: String in Body.COATS:
			for fur: String in Body.COATS[breed]:
				rows.append(["%s:%s" % [breed, fur], {}, 1.0])
		await _sheet("coats", rows, 7, 1.45)
	if _only in ["", "heads"]:
		_heads = true
		await _sheet("heads", Body.SHAPES.keys().map(func(breed: String) -> Array: return [breed, {}, 1.0]), 5, 0.62)
		_heads = false
	if _only in ["", "poses"]:
		await _sheet("poses_" + _breed, POSES.keys().map(func(pose: String) -> Array: return [_breed, POSES[pose], 1.0, pose]), 4, 1.6)
	if _only in ["", "gaits"]:
		var rows := []
		for gait: String in GAITS:
			for part in 6:
				rows.append([_breed, {"pace": GAITS[gait]}, 1.0 + part / 6.0, gait])
		await _sheet("gaits_" + _breed, rows, 6, 1.6)
	get_tree().quit()


func _sheet(title: String, rows: Array, across: int, gap: float) -> void:
	var made: Array[Node] = []
	var deep := ceili(float(rows.size()) / across)
	for i in rows.size():
		var row: Array = rows[i]
		var rig := Rig.new()
		var holder := Node3D.new()
		add_child(holder)
		holder.add_child(rig)
		rig.setup(row[0])
		holder.position = Vector3((i % across - (across - 1) * 0.5) * gap, 0, (i / across - (deep - 1) * 0.5) * gap * 1.55)
		holder.rotation_degrees.y = 68
		for key: String in row[1]:
			rig.set(key, row[1][key])
		rig.snap()
		rig._phase = fposmod(float(row[2]), 1.0)
		rig._clock = 3.0
		rig.pose(0.0)
		var label := Label3D.new()
		label.text = String(row[3]) if row.size() > 3 else String(row[0])
		label.pixel_size = 0.0028
		label.modulate = Color("20242B")
		label.outline_size = 0
		label.position = Vector3(0, 0.01, 0.40)
		label.rotation_degrees.x = -90
		holder.add_child(label)
		label.global_rotation_degrees = Vector3(-90, 0, 0)
		label.global_position = holder.global_position + Vector3(0, 0.01, gap * 0.50)
		made.append(holder)
		if _heads:
			# Only the head is looked at, all of them at one height.
			var skull: Vector3 = holder.basis * rig.skull()
			holder.position += Vector3(-skull.x, 0.75 - skull.y, -skull.z)
			label.global_position = Vector3((i % across - (across - 1) * 0.5) * gap, 0.75 - 0.25, holder.position.z)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = maxf(across * gap / 1.78, deep * gap * 0.80)
	_camera.position = Vector3(0, 7.0, 14.0)
	_camera.look_at(Vector3(0, 0.30, 0))
	if _heads:
		_camera.position = Vector3(0, 5.0, 14.0)
		_camera.look_at(Vector3(0, 0.72, 0))
		_camera.size = 1.9
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [_dir, title])
	for node in made:
		node.queue_free()
	await get_tree().process_frame
