extends Node3D

# Preview scene only. The lobby and play scene do not load this.
# 1 = Quaternius Superhero Male, 2 = Quaternius Superhero Female.

var option := 1
var _play: Node3D
var _mock: Node3D
var _shot := ""
var _shot_frames := 0


func _ready() -> void:
	_play = load("res://scenes/play.tscn").instantiate()
	add_child(_play)
	for arg in OS.get_cmdline_user_args():
		if arg == "mockup-shots":
			_shot = "pending"
	show_option(1)


func show_option(which: int) -> void:
	option = which
	if _mock:
		_mock.queue_free()
		_mock = null
	if which <= 0:
		return
	var player := _play.get_node("Player") as CharacterBody3D
	_mock = Node3D.new()
	_mock.set_script(load("res://scripts/mockup_human.gd"))
	_mock.name = "Mockup"
	player.add_child(_mock)
	_mock.setup(which == 2)
	_mock.position = Vector3(1.35, 0.0, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_1:
			show_option(1)
		elif event.physical_keycode == KEY_2:
			show_option(2)


func _process(delta: float) -> void:
	if _mock and _play:
		var player := _play.get_node_or_null("Player") as CharacterBody3D
		if player:
			var planar := player.velocity - player.global_position.normalized() * player.velocity.dot(player.global_position.normalized())
			_mock.animate(delta, planar.length(), planar.length() > 5.0, player.is_on_floor())
	if _shot == "":
		return
	_shot_frames += 1
	_run_shots()


func _rig() -> Node:
	for child in _play.get_children():
		if child.get("yaw") != null and child.get("target") != null:
			return child
	return null


func _run_shots() -> void:
	var rig := _rig()
	if rig == null or _mock == null:
		return
	# Hold the orbit yaw so front captures show the face.
	if _shot == "pending" and _shot_frames > 20:
		_shot = "male-behind"
		_shot_frames = 0
		show_option(1)
	match _shot:
		"male-behind":
			rig.yaw = 0.0
			_mock.force_clip("Idle_Loop", 0.2)
			if _shot_frames == 8:
				_save("male_behind")
				_shot = "male-front"
				_shot_frames = 0
		"male-front":
			rig.yaw = PI
			_mock.force_clip("Idle_Loop", 0.2)
			if _shot_frames == 8:
				_save("male_front")
				_shot = "male-walk"
				_shot_frames = 0
		"male-walk":
			rig.yaw = 0.7
			_mock.force_clip("Walk_Loop", 0.42)
			if _shot_frames == 8:
				_save("male_walk")
				_shot = "female-behind"
				_shot_frames = 0
				show_option(2)
		"female-behind":
			rig.yaw = 0.0
			_mock.force_clip("Idle_Loop", 0.2)
			if _shot_frames == 10:
				_save("female_behind")
				_shot = "female-front"
				_shot_frames = 0
		"female-front":
			rig.yaw = PI
			_mock.force_clip("Idle_Loop", 0.2)
			if _shot_frames == 8:
				_save("female_front")
				_shot = "female-walk"
				_shot_frames = 0
		"female-walk":
			rig.yaw = 0.7
			_mock.force_clip("Walk_Loop", 0.42)
			if _shot_frames == 8:
				_save("female_walk")
				get_tree().quit()
				_shot = ""


func _save(label: String) -> void:
	var path := "/opt/cursor/artifacts/xenia_mockup_%s.png" % label
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
