extends Node3D
## Solo movement time trial. Existing Xenia player, local profile only.
const PLAYER := preload("res://scenes/player.tscn")
const CAMERA := preload("res://scripts/orbit_camera.gd")
const HUD := preload("res://scripts/hud_preferences.gd")
const CANYON := preload("res://scripts/parkour_canyon.gd")
const FLOOR := Boot.PLANET_RADIUS
const RECORD := "user://parkour_rush.cfg"
const FALL_PENALTY := 3.0
const ROUTE: Array[Vector3] = [
	Vector3(0, 0, 3), Vector3(-1.3, 0.15, -4.2),
	Vector3(1.1, 0.31, -9.2), Vector3(0, 0.55, -14.3),
	Vector3(-0.85, 0.32, -19.2), Vector3(-1.95, 0.58, -24.7),
	Vector3(1.15, 0.80, -29.4), Vector3(0.15, 0.79, -35.2),
]
const SIZES: Array[Vector2] = [
	Vector2(8, 7.9), Vector2(5.0, 4.3), Vector2(5.3, 4.2),
	Vector2(3.65, 3.7), Vector2(5.2, 4.3), Vector2(4.5, 3.75),
	Vector2(4.65, 3.65), Vector2(6.8, 5.6),
]
const ACCENT := Color("7FDFCE")
const GOLD := Color("FFD685")
const TEXT := Color("FAF2E3")

var runner: CharacterBody3D
var moving_deck: AnimatableBody3D
var _rig: Node3D
var _time := 0.0
var _clock := 0.0
var _best := 0.0
var _count_in := 3.0
var _falls := 0
var _checkpoint := 0
var _done := false
var _new_best := false
var _status_left := 0.0
var _time_label: Label
var _route_label: Label
var _best_label: Label
var _notice: Label
var _finish_panel: CenterContainer
var _result: Label
var _retry_button: Button
var _hud_group: Control
var _markers: Dictionary = {}
var _active: StandardMaterial3D
var _dim: StandardMaterial3D
var _previous_map := false


func _ready() -> void:
	_previous_map = Boot.map_open
	Boot.map_open = true
	_load_record()
	_build_course()
	var rig := Node3D.new()
	rig.set_script(CAMERA)
	rig.pitch = -0.18
	var camera := Camera3D.new()
	camera.name = "Camera3D"
	camera.current = true
	rig.add_child(camera)
	runner = PLAYER.instantiate()
	runner.name = "Runner"
	runner.flat_ground = true
	runner.safe_margin = 0.012
	runner.practice_movement_only = true
	runner.position = _world(ROUTE[0] + Vector3.UP * 0.05)
	runner.platform_floor_layers = 1
	runner.platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	add_child(runner)
	rig.target = runner
	runner.camera_rig = rig
	_rig = rig
	add_child(rig)
	_build_hud()
	_refresh_markers()
	_update_hud()


func _exit_tree() -> void:
	Boot.map_open = _previous_map
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _physics_process(delta: float) -> void:
	if _done:
		return
	if _count_in > 0.0:
		_count_in = maxf(0.0, _count_in - delta)
		_notice.text = str(ceili(_count_in)) if _count_in > 0.0 else "GO"
		if _count_in <= 0.0:
			_status_left = 0.65
			Boot.map_open = false
		return
	_clock += delta
	_time += delta
	moving_deck.position.x = sin(_clock * 1.3) * 2.15
	var foot := runner.global_position - Vector3.UP * FLOOR
	if foot.y < -4.2 or absf(foot.x) > 24.0 or foot.z < -49.0 or foot.z > 16.0:
		_reset_fall()
	elif runner.is_on_floor() or absf(runner.velocity.y) <= 0.32:
		if _checkpoint == 0 and _inside(2, foot):
			_checkpoint = 2
			_checkpoint_notice()
		elif _checkpoint == 2 and _inside(4, foot):
			_checkpoint = 4
			_checkpoint_notice()
		elif _checkpoint == 4 and _inside(7, foot):
			_finish()
	if _status_left > 0.0:
		_status_left = maxf(0.0, _status_left - delta)
		if _status_left == 0.0 and not _done:
			_notice.text = ""
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		get_viewport().set_input_as_handled()
		_back()


func _input(event: InputEvent) -> void:
	if _done:
		Controller.consume_gameplay_button(event)


func _inside(index: int, foot: Vector3) -> bool:
	var diff := foot - ROUTE[index]
	var h := SIZES[index] * 0.48
	return absf(diff.x) < h.x and absf(diff.z) < h.y and diff.y >= -0.05 and diff.y < 0.08


func _checkpoint_notice() -> void:
	_refresh_markers()
	_notice.text = "CHECKPOINT %d / 2" % (1 if _checkpoint == 2 else 2)
	_status_left = 1.1


func _reset_fall() -> void:
	_time += FALL_PENALTY
	_falls += 1
	runner.spawn_point = _world(ROUTE[_checkpoint] + Vector3.UP * 0.07)
	runner.respawn()
	runner.reset_physics_interpolation()
	_rig.set("_follow", runner.global_position)
	_notice.text = "FALL  +3.00s"
	_status_left = 1.15


func _finish() -> void:
	if _done:
		return
	_done = true
	Boot.map_open = true
	_notice.text = ""
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	FriendsRecords.record(FriendsRecords.board("parkour_rush"), roundi(_time * 1000.0))
	_new_best = _best <= 0.0 or _time < _best
	if _new_best:
		_best = _time
		var data := ConfigFile.new()
		data.set_value("parkour_rush", "best_seconds", _best)
		data.save(RECORD)
	_result.text = "%s   /   %d FALL%s\n%s %s" % [
		_fmt(_time), _falls, "" if _falls == 1 else "S",
		"NEW BEST" if _new_best else "BEST", _fmt(_best),
	]
	_finish_panel.show()
	_retry_button.grab_focus()


func _load_record() -> void:
	var data := ConfigFile.new()
	if data.load(RECORD) == OK:
		var elapsed := float(data.get_value("parkour_rush", "best_seconds", 0.0))
		if is_finite(elapsed) and elapsed > 0.0:
			_best = elapsed


func _fmt(seconds: float) -> String:
	return "%05.2fs" % seconds


func _world(local_at: Vector3) -> Vector3:
	return local_at + Vector3.UP * FLOOR


func _build_course() -> void:
	# canyon draws the course; the decks here are what the runner stands on.
	var canyon := CANYON.new()
	canyon.route = ROUTE
	canyon.sizes = SIZES
	add_child(canyon)
	_active = Boot.unshaded(ACCENT)
	_dim = Boot.unshaded(Color("8A5A44"))
	var timber := Boot.matte(Color("7A4A32"))
	for index in ROUTE.size():
		var size := SIZES[index]
		var platform: PhysicsBody3D
		if index == 3:
			moving_deck = AnimatableBody3D.new()
			moving_deck.sync_to_physics = true
			platform = moving_deck
		else:
			platform = StaticBody3D.new()
		platform.name = "Deck%02d" % index
		platform.collision_layer = 1
		platform.collision_mask = 0
		platform.position = _world(ROUTE[index])
		var hit := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, 0.48, size.y)
		hit.shape = box
		hit.position.y = -0.24
		platform.add_child(hit)
		add_child(platform)
		if index in [0, 2, 4, 7]:
			_gate(platform, index, size.x, timber)
		if index == 3:
			CANYON.dress_basket(platform, size)


func _gate(platform: Node3D, index: int, width: float, support: Material) -> void:
	var cross := minf(2.38, width * 0.43)
	var gate_z := -0.4 if index > 0 else -2.0
	for side: float in [-1.0, 1.0]:
		_visual(platform, Vector3(side * cross, 1.31, gate_z), Vector3(0.17, 2.62, 0.25), support)
	_visual(platform, Vector3(0, 2.67, gate_z), Vector3(cross * 2.0 + 0.18, 0.28, 0.30), support)
	var bar := _visual(platform, Vector3(0, 2.64, gate_z + 0.164), Vector3(cross * 2.0, 0.074, 0.03), _active)
	var text := "START" if index == 0 else ("FINISH" if index == 7 else ("CHECKPOINT 01" if index == 2 else "CHECKPOINT 02"))
	_visual(platform, Vector3(0, 3.09, gate_z - 0.05), Vector3(text.length() * 0.27 + 0.4, 0.56, 0.07), support)
	var label := _sign(text, platform, Vector3(0, 3.10, gate_z), ACCENT, 56, 0.008)
	_markers[index] = [bar, label]


func _refresh_markers() -> void:
	var next := 2 if _checkpoint == 0 else (4 if _checkpoint == 2 else 7)
	for idx in _markers:
		var nodes: Array = _markers[idx]
		var bar := nodes[0] as MeshInstance3D
		var label := nodes[1] as Label3D
		bar.material_override = _active if idx == next else _dim
		label.modulate = ACCENT if idx == next else Color("F3DCC4")


func _visual(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


func _sign(value: String, parent: Node3D, at: Vector3, color: Color, fs: int, px: float) -> Label3D:
	var label := Label3D.new()
	label.position = at
	label.text = value
	label.modulate = color
	label.outline_size = 0
	label.font_size = fs
	label.pixel_size = px
	parent.add_child(label)
	return label


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	_hud_group = HUD.anchored_group(canvas, Control.PRESET_TOP_LEFT, Vector2(36.0, 26.0))
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_group.add_child(stack)
	stack.add_theme_constant_override("separation", 3)
	stack.add_child(_label("LOCAL GAMES   /   MOVEMENT", 14, ACCENT))
	stack.add_child(_label("PARKOUR RUSH", 34, TEXT))
	_time_label = _label("", 29, TEXT)
	stack.add_child(_time_label)
	_route_label = _label("", 17, GOLD)
	stack.add_child(_route_label)
	_best_label = _label("", 17, TEXT)
	stack.add_child(_best_label)
	stack.add_child(_label("SPRINT • JUMP    /    FALL +3s", 15, TEXT))

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_notice = _label("3", 54, GOLD)
	_notice.position = Vector2.ZERO
	center.add_child(_notice)

	_finish_panel = CenterContainer.new()
	canvas.add_child(_finish_panel)
	_finish_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color("202D39")
	box.border_color = ACCENT
	box.set_border_width_all(1)
	box.set_corner_radius_all(9)
	box.set_content_margin_all(28)
	panel.add_theme_stylebox_override("panel", box)
	_finish_panel.add_child(panel)
	var buttons := VBoxContainer.new()
	buttons.custom_minimum_size.x = 350
	buttons.add_theme_constant_override("separation", 12)
	panel.add_child(buttons)
	buttons.add_child(_label("COURSE COMPLETE", 28, TEXT))
	_result = _label("", 19, GOLD)
	buttons.add_child(_result)
	_retry_button = _button(buttons, "RACE AGAIN", _retry)
	_button(buttons, "BACK TO LOCAL GAMES", _back)
	_finish_panel.hide()
	Settings.changed.connect(_apply_hud_settings)
	_apply_hud_settings()


func _apply_hud_settings() -> void:
	_hud_group.scale = Vector2.ONE * HUD.hud_scale()
	for child in _hud_group.get_child(0).get_children():
		if child is Label:
			HUD.contrast_label(child)


func _update_hud() -> void:
	_time_label.text = _fmt(_time)
	_route_label.text = "%s  /  %d FALL%s" % [
		"CHECKPOINT 01" if _checkpoint == 0 else ("CHECKPOINT 02" if _checkpoint == 2 else "FINISH"),
		_falls, "" if _falls == 1 else "S",
	]
	_best_label.text = "BEST  " + (_fmt(_best) if _best > 0.0 else "—")


func _label(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color("10191F"))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	return label


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 45
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _retry() -> void:
	get_tree().reload_current_scene()


func _back() -> void:
	_previous_map = false
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")

