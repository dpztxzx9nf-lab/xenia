extends Control

const ZombieProgress := preload("res://scripts/zombie_progress.gd")
const GAMES := [
	["zombies", "Zombie Rounds", "Endless rounds. Play solo offline or use an online co-op room code."],
	["flick", "Flick Switch", "30 seconds to hit as many relocating targets as you can."],
	["track", "Moving Targets", "30 seconds to score hits on a continuously moving target."],
]
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const RANGE_SCENE := "res://scenes/gun_range.tscn"
const MUTED := Color("B9B2B0")


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_page()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_camera_view") and not event.is_echo():
		Boot.toggle_camera_perspective()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("swap_camera_shoulder") and not event.is_echo():
		Boot.toggle_camera_shoulder()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		get_viewport().set_input_as_handled()
		_back()


func _build_page() -> void:
	ZombieProgress.load_saved()
	var backdrop := ColorRect.new()
	backdrop.color = Color("16171D")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 32)
	center.add_child(page)

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	page.add_child(header)
	header.add_child(_label("XENIA   /   PLAY", 16, Boot.PLAY_ORANGE))
	header.add_child(_label("LOCAL GAMES", 66))
	header.add_child(_label("Take on a round or a timed challenge. Free practice is in Gun Range.", 21, MUTED))

	var games := VBoxContainer.new()
	games.custom_minimum_size.x = 620
	games.add_theme_constant_override("separation", 12)
	page.add_child(games)
	var first: Button
	for entry in GAMES:
		var detail: String = entry[2]
		if entry[0] == "zombies" and ZombieProgress.best_round > 0:
			detail = "Best round %d.  %d zombies killed.  Solo or online co-op." % [ZombieProgress.best_round, ZombieProgress.kills]
		var tile := _range_button(entry[0], entry[1], detail)
		games.add_child(tile)
		if first == null:
			first = tile

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	page.add_child(footer)
	var back := Button.new()
	back.name = "BackToLobby"
	back.text = "BACK TO LOBBY"
	back.custom_minimum_size = Vector2(170, 48)
	back.add_theme_font_size_override("font_size", 16)
	_style_button(back)
	back.pressed.connect(_back)
	footer.add_child(back)
	var shortcut := _label("B / MENU" if not Input.get_connected_joypads().is_empty() else "ESC", 15, MUTED)
	shortcut.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(shortcut)
	first.grab_focus()


func _range_button(mode: String, title: String, detail: String) -> Button:
	var button := Button.new()
	button.name = mode
	button.accessibility_name = title
	button.accessibility_description = detail
	button.custom_minimum_size.y = 82
	_style_button(button)
	button.pressed.connect(_open_range.bind(mode))

	var content := HBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 16)
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 20
	content.offset_right = -20
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 2)
	content.add_child(words)
	words.add_child(_label(title, 22))
	words.add_child(_label(detail, 16, MUTED))
	var arrow := _label("›", 29, Color("FF9459"))
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	content.add_child(arrow)
	return button


func _style_button(button: Button) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", _box(Color("242730")))
	button.add_theme_stylebox_override("hover", _box(Color("353A46")))
	button.add_theme_stylebox_override("pressed", _box(Color("49352E")))
	button.add_theme_stylebox_override("focus", _box(Color("39313A")))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Boot.TEXT)


func _box(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(8)
	return style


func _label(value: String, font_size: int, color: Color = Boot.TEXT) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _open_range(mode: String) -> void:
	if mode == "zombies":
		Boot.local_zombie_menu_pending = true
		get_tree().change_scene_to_file(LOBBY_SCENE)
		return
	Boot.range_mode = mode
	get_tree().change_scene_to_file(RANGE_SCENE)


func _back() -> void:
	get_tree().change_scene_to_file(LOBBY_SCENE)
