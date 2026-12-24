extends Control

const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")

signal start_requested(rules: Dictionary)
signal back_requested

const ROTATION := preload("res://scripts/map_rotation.gd")
const SAVE_PATH := "user://solo_arena_setup.cfg"
const MODES := ["rounds", "respawn"]
const GOALS := [3, 5, 10, 15]
const ROUND_TIMES := [30.0, 45.0, 60.0, 0.0]
const MATCH_TIMES := [120.0, 180.0, 300.0, 0.0]
const LEVELS := ["Easy", "Normal", "Hard", "Expert"]
const WEAPONS := ["m4", "glock", "random"]
const ACCENT := Color("FFBA73")
const INK := Color("FFF3E0")
const MUTED := Color("D1BEC3")

var _fonts: Dictionary = {}
var _style: OptionButton
var _target: OptionButton
var _time: OptionButton
var _difficulty: OptionButton
var _loadout: OptionButton
var _target_title: Label
var _target_help: Label
var _time_title: Label
var _time_help: Label
var _mode_help: Label
var _round_time := 45.0
var _match_time := 180.0
var _current_style := "rounds"
var _controls: Array[Control] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	backdrop.color = Color("211A26")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var frame := MarginContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fit := func() -> void:
		var side := maxi(22, int((size.x - 1280.0) * 0.5))
		frame.add_theme_constant_override("margin_left", side)
		frame.add_theme_constant_override("margin_right", side)
		frame.add_theme_constant_override("margin_top", 24 if size.y < 700.0 else 40)
		frame.add_theme_constant_override("margin_bottom", 22 if size.y < 700.0 else 32)
	resized.connect(fit)
	fit.call()

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	frame.add_child(page)
	var hero := VBoxContainer.new()
	hero.add_theme_constant_override("separation", 2)
	page.add_child(hero)
	hero.add_child(_label("XENIA   /   LOCAL GAMES   /   MATCH SETUP", 14, ACCENT, 700))
	hero.add_child(_label("Solo Arena", 44, INK, 800))
	var sub := _label("One opponent. Pick the rules for your duel.", 18, MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero.add_child(sub)
	hero.add_child(_label("OFFLINE   /   1 VS 1   /   YOU + 1 RIVAL", 14, ACCENT, 700))

	var divider := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color("694A55")
	line.thickness = 1
	divider.add_theme_stylebox_override("separator", line)
	page.add_child(divider)
	var main := HBoxContainer.new()
	main.add_theme_constant_override("separation", 24)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(main)

	var side := PanelContainer.new()
	side.custom_minimum_size.x = 452
	side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var skin := _box(Color("302530"), Color("76535D"), 1)
	skin.set_content_margin_all(16)
	side.add_theme_stylebox_override("panel", skin)
	main.add_child(side)
	var map_content := VBoxContainer.new()
	map_content.add_theme_constant_override("separation", 12)
	side.add_child(map_content)
	map_content.add_child(_label("SELECTED MAP", 14, ACCENT, 700))
	var art := Panel.new()
	art.custom_minimum_size = Vector2(420, 236)
	art.clip_contents = true
	art.add_theme_stylebox_override("panel", _box(Color("211A26"), Color("684A54"), 1))
	map_content.add_child(art)
	var map_id := ROTATION.selected("duel")
	var preview := TextureRect.new()
	preview.name = "SelectedMapPreview"
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path := ROTATION.preview_path(map_id)
	if ResourceLoader.exists(path):
		preview.texture = load(path)
	var map_title := _label(ROTATION.map_title(map_id), 28, INK, 750)
	map_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_content.add_child(map_title)
	var map_detail := _label(ROTATION.map_description(map_id), 17, MUTED)
	map_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_content.add_child(map_detail)
	map_content.add_child(HSeparator.new())
	map_content.add_child(_label("LOCAL MATCH", 13, ACCENT, 700))
	var map_note := _label("Your selected location is ready. Choose your match rules on the right.", 16, MUTED)
	map_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_content.add_child(map_note)

	var rules_area := VBoxContainer.new()
	rules_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rules_area.add_theme_constant_override("separation", 10)
	main.add_child(rules_area)
	rules_area.add_child(_label("Match rules", 26, INK, 750))
	rules_area.add_child(_label("Your choices are remembered when you start a match.", 16, MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_area.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)

	var style_row := _row(rows, "Match style", "One life each round; timeout compares remaining health.", "MatchStyle", ["One life per round", "Instant respawns"])
	_style = style_row[2]
	_mode_help = style_row[1]
	var target_row := _row(rows, "Round wins to finish", "First to this many round wins takes the match.", "WinTarget", ["3", "5", "10", "15"])
	_target_title = target_row[0]
	_target_help = target_row[1]
	_target = target_row[2]
	var time_row := _row(rows, "Round timer", "Time allowed for each round.", "TimeLimit", [])
	_time_title = time_row[0]
	_time_help = time_row[1]
	_time = time_row[2]
	_difficulty = _row(rows, "Bot difficulty", "Changes reaction time and accuracy, not health or damage.", "BotDifficulty", LEVELS)[2]
	_loadout = _row(rows, "Mirrored loadout", "Both sides get the same weapon. Random picks from M4 and Glock.", "Loadout", ["M4", "Glock", "Random Mirror"])[2]

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	page.add_child(footer)
	var back := _button("<  Back", "Back", false)
	footer.add_child(back)
	back.pressed.connect(func() -> void: back_requested.emit())
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	var start := _button("Start match", "StartMatch", true)
	footer.add_child(start)
	start.pressed.connect(_start)

	_load_saved()
	_style.item_selected.connect(_change_style)
	var chain: Array[Control] = [_style, _target, _time, _difficulty, _loadout, start]
	for i in chain.size():
		chain[i].focus_neighbor_top = chain[i].get_path_to(chain[maxi(0, i - 1)])
		chain[i].focus_neighbor_bottom = chain[i].get_path_to(chain[mini(chain.size() - 1, i + 1)])
	back.focus_neighbor_right = back.get_path_to(start)
	back.focus_neighbor_top = back.get_path_to(_loadout)
	start.focus_neighbor_left = start.get_path_to(back)
	var tab_chain := chain.duplicate()
	tab_chain.append(back)
	for i in tab_chain.size():
		var item: Control = tab_chain[i]
		item.focus_next = item.get_path_to(tab_chain[(i + 1) % tab_chain.size()])
		item.focus_previous = item.get_path_to(tab_chain[posmod(i - 1, tab_chain.size())])
	MENU_FEEDBACK.install(self)
	start.grab_focus.call_deferred()


func _row(parent: VBoxContainer, title: String, body: String, node_name: String, options: Array) -> Array:
	var card := PanelContainer.new()
	var skin := _box(Color("302530"), Color("76535D"), 1)
	skin.content_margin_left = 16
	skin.content_margin_right = 16
	skin.content_margin_top = 11
	skin.content_margin_bottom = 11
	card.add_theme_stylebox_override("panel", skin)
	parent.add_child(card)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	var caption := _label(title, 20, INK, 700)
	words.add_child(caption)
	var help := _label(body, 16, MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(help)
	var option := OptionButton.new()
	option.name = node_name
	option.custom_minimum_size = Vector2(236, 48)
	option.fit_to_longest_item = false
	option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	option.accessibility_name = title
	option.accessibility_description = body
	for value in options:
		option.add_item(str(value))
	_button_theme(option, false)
	_popup_theme(option)
	row.add_child(option)
	_controls.append(option)
	return [caption, help, option]


func _load_saved() -> void:
	var saved := ConfigFile.new()
	saved.load(SAVE_PATH)
	var loaded_style := MODES.find(str(saved.get_value("match", "style", "rounds")))
	_style.select(loaded_style if loaded_style >= 0 else 0)
	var goal := GOALS.find(int(saved.get_value("match", "target", 5)))
	_target.select(goal if goal >= 0 else 1)
	_difficulty.select(clampi(int(saved.get_value("match", "difficulty", 1)), 0, 3))
	var weapon := WEAPONS.find(Weapons.resolve(str(saved.get_value("match", "loadout", "m4"))))
	_loadout.select(weapon if weapon >= 0 else 0)
	_round_time = float(saved.get_value("match", "round_time", 45.0))
	_match_time = float(saved.get_value("match", "match_time", 180.0))
	if not ROUND_TIMES.has(_round_time):
		_round_time = 45.0
	if not MATCH_TIMES.has(_match_time):
		_match_time = 180.0
	_current_style = MODES[_style.selected]
	_refresh_style()


func _change_style(index: int) -> void:
	_remember_time()
	_current_style = MODES[index]
	_refresh_style()


func _remember_time() -> void:
	if _time.selected < 0:
		return
	if _current_style == "rounds":
		_round_time = ROUND_TIMES[_time.selected]
	else:
		_match_time = MATCH_TIMES[_time.selected]


func _refresh_style() -> void:
	var rounds := _current_style == "rounds"
	var labels := ["30 seconds", "45 seconds", "60 seconds", "Untimed"] if rounds else ["2 minutes", "3 minutes", "5 minutes", "Untimed"]
	var values := ROUND_TIMES if rounds else MATCH_TIMES
	_time.clear()
	for label in labels:
		_time.add_item(label)
	_time.select(values.find(_round_time if rounds else _match_time))
	_target_title.text = "Round wins to finish" if rounds else "Eliminations to finish"
	_target_help.text = "First to this many round wins takes the match." if rounds else "First to this many eliminations takes the match."
	_time_title.text = "Round timer" if rounds else "Match timer"
	_time_help.text = "Time allowed for each round." if rounds else "Time allowed for the whole match."
	_mode_help.text = "One life each round; timeout compares remaining health." if rounds else "Respawn after an elimination; timeout compares total eliminations."
	_target.accessibility_name = _target_title.text
	_target.accessibility_description = _target_help.text
	_time.accessibility_name = _time_title.text
	_time.accessibility_description = _time_help.text
	_style.accessibility_description = _mode_help.text


func get_rules() -> Dictionary:
	var chosen_style: String = MODES[maxi(0, _style.selected)]
	var values := ROUND_TIMES if chosen_style == "rounds" else MATCH_TIMES
	return {
		"style": chosen_style,
		"target": GOALS[maxi(0, _target.selected)],
		"seconds": values[maxi(0, _time.selected)],
		"difficulty": maxi(0, _difficulty.selected),
		"loadout": WEAPONS[maxi(0, _loadout.selected)],
	}


func _start() -> void:
	var rules := get_rules()
	if rules["style"] == "rounds":
		_round_time = rules["seconds"]
	else:
		_match_time = rules["seconds"]
	var saved := ConfigFile.new()
	for key: String in ["style", "target", "difficulty", "loadout"]:
		saved.set_value("match", key, rules[key])
	saved.set_value("match", "round_time", _round_time)
	saved.set_value("match", "match_time", _match_time)
	var error := saved.save(SAVE_PATH)
	if error != OK:
		push_warning("Solo Arena could not save the last match setup.")
	start_requested.emit(rules)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		for option: Control in _controls:
			if (option as OptionButton).get_popup().visible:
				return
		get_viewport().set_input_as_handled()
		back_requested.emit()


func _button(title: String, node_name: String, primary: bool) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = title
	button.custom_minimum_size = Vector2(210 if primary else 142, 54)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button_theme(button, primary)
	return button


func _button_theme(button: Button, primary: bool) -> void:
	var fill := Color("FFBA73") if primary else Color("251D28")
	var font := Color("271A22") if primary else INK
	for state: String in ["normal", "hover", "pressed"]:
		var variation := 0.0 if state == "normal" else (0.05 if state == "hover" else -0.08)
		var skin := _box(fill.lightened(variation), Color("EAC18F") if primary else Color("825B65"), 1)
		skin.content_margin_left = 10
		skin.content_margin_right = 10
		button.add_theme_stylebox_override(state, skin)
	var focus := _box(Color.TRANSPARENT, Color("FFF3E0"), 2)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	for state: String in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		button.add_theme_color_override(state, font)
	button.add_theme_font_override("font", _font(650))
	button.add_theme_font_size_override("font_size", 18)


func _font(weight: int) -> Font:
	if not _fonts.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_fonts[weight] = font
	return _fonts[weight] as Font


func _popup_theme(option: OptionButton) -> void:
	var popup := option.get_popup()
	var panel := _box(Color("2B202D"), Color("9A6872"), 1)
	panel.set_content_margin_all(8)
	popup.add_theme_stylebox_override("panel", panel)
	popup.add_theme_stylebox_override("hover", _box(Color("65414D"), Color("FFBA73"), 1))
	popup.add_theme_font_override("font", _font(600))
	popup.add_theme_font_size_override("font_size", 18)
	popup.add_theme_color_override("font_color", INK)
	popup.add_theme_color_override("font_hover_color", INK)
	popup.add_theme_constant_override("v_separation", 9)


func _box(fill: Color, outline: Color, width: int) -> StyleBoxFlat:
	var result := StyleBoxFlat.new()
	result.bg_color = fill
	result.border_color = outline
	result.set_border_width_all(width)
	result.set_corner_radius_all(8)
	return result


func _label(value: String, height: int, ink: Color, weight := 500) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", height)
	label.add_theme_color_override("font_color", ink)
	return label

