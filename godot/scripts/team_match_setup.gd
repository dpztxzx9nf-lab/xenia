extends Control

const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")

signal start_requested(rules: Dictionary)
signal back_requested

const ROTATION := preload("res://scripts/map_rotation.gd")
const SAVE_PATH := "user://team_match_setup.cfg"
const META := {
	"team_deathmatch": ["Team Deathmatch", "Eliminate opponents. Every team elimination counts.", "Eliminations to win", [25, 50, 75], 50],
	"domination": ["Domination", "Capture three zones and hold them to grow your team score.", "Points to win", [50, 100, 150, 200], 100],
	"hardpoint": ["Hardpoint", "Control the active zone. Follow it when it moves.", "Points to win", [50, 100, 150, 200], 100],
	"kill_confirmed": ["Kill Confirmed", "Collect enemy tags to score. Recover friendly tags to deny points.", "Confirms to win", [25, 50, 75], 50],
	"search_destroy": ["Search & Destroy", "Take turns attacking and defending. One life per round.", "Rounds to win", [3, 5, 7], 5],
	"capture_flag": ["Capture the Flag", "Carry the enemy flag home while protecting your own.", "Captures to win", [2, 3, 5], 3],
}
const TIMES := [180.0, 300.0, 480.0, 600.0]
const ROUND_TIMES := [60.0, 90.0, 120.0]
const LEVELS := ["Easy", "Normal", "Hard", "Expert"]
const WEAPONS := ["m4", "glock", "random"]
const ACCENT := Color("FFBA73")
const INK := Color("FFF3E0")
const MUTED := Color("D1BEC3")

var _fonts: Dictionary = {}
var mode_id := "team_deathmatch"
var _title: Label
var _description: Label
var _target_caption: Label
var _time_caption: Label
var _target: OptionButton
var _time: OptionButton
var _difficulty: OptionButton
var _loadout: OptionButton
var _preview: TextureRect
var _map_title:Label
var _map_detail:Label


func configure(id: String) -> void:
	mode_id = id if META.has(id) else "team_deathmatch"
	if is_node_ready():
		_apply_mode()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var background := ColorRect.new()
	background.color = Color("211A26")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := MarginContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fit := func() -> void:
		var side := maxi(20, int((size.x - 1280.0) * 0.5))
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
	hero.add_theme_constant_override("separation", 3)
	page.add_child(hero)
	hero.add_child(_label("XENIA   /   LOCAL GAMES   /   MATCH SETUP", 14, ACCENT, 700))
	_title = _label("", 44, INK, 800)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero.add_child(_title)
	_description = _label("", 18, MUTED)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero.add_child(_description)
	hero.add_child(_label("OFFLINE   /   4 VS 4   /   YOU + 3 ALLIES", 14, ACCENT, 700))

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
	_preview = TextureRect.new()
	_preview.name = "SelectedMapPreview"
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(_preview)
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_map_title = _label("", 28, INK, 750)
	_map_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_content.add_child(_map_title)
	_map_detail = _label("", 17, MUTED)
	_map_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_content.add_child(_map_detail)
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
	rows.add_theme_constant_override("separation", 9)
	scroll.add_child(rows)
	var target_row := _row(rows, "", "First team to reach this target wins.", "WinTarget", [])
	_target_caption = target_row[0]
	_target = target_row[1]
	var time_row := _row(rows, "", "How long the teams have to score.", "TimeLimit", [])
	_time_caption = time_row[0]
	_time = time_row[1]
	_difficulty = _row(rows, "Bot difficulty", "Changes bot reactions and accuracy.", "BotDifficulty", LEVELS)[1]
	_loadout = _row(rows, "Mirrored loadout", "Both teams use the same weapon. Random Mirror picks M4 or Glock.", "Loadout", ["M4", "Glock", "Random Mirror"])[1]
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
	var chain: Array[Control] = [_target, _time, _difficulty, _loadout, start]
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
	_apply_mode()
	MENU_FEEDBACK.install(self)
	start.grab_focus.call_deferred()


func _apply_mode() -> void:
	var info: Array = META[mode_id]
	var rounds := mode_id == "search_destroy"
	var times := ROUND_TIMES if rounds else TIMES
	_title.text = info[0]
	var picked_map := ROTATION.selected("team")
	_map_title.text=ROTATION.map_title(picked_map)
	_map_detail.text=ROTATION.map_description(picked_map)
	var preview_path := ROTATION.preview_path(picked_map)
	if _preview and ResourceLoader.exists(preview_path):
		_preview.texture=load(preview_path)
	_description.text = info[1]
	_target_caption.text = info[2]
	_time_caption.text = "Round timer" if rounds else "Match timer"
	_target.accessibility_name = _target_caption.text
	_time.accessibility_name = _time_caption.text
	var saved := ConfigFile.new()
	saved.load(SAVE_PATH)
	_target.clear()
	var goals: Array = info[3]
	for goal in goals:
		_target.add_item(str(goal))
	var picked := goals.find(int(saved.get_value(mode_id, "target", info[4])))
	_target.select(picked if picked >= 0 else goals.find(info[4]))
	_time.clear()
	for value in times:
		_time.add_item("%d seconds" % int(value) if rounds else "%d minutes" % int(value / 60.0))
	var standard := 90.0 if rounds else 300.0
	picked = times.find(float(saved.get_value(mode_id, "seconds", standard)))
	_time.select(picked if picked >= 0 else times.find(standard))
	_difficulty.select(clampi(int(saved.get_value(mode_id, "difficulty", 1)), 0, 3))
	picked = WEAPONS.find(Weapons.resolve(str(saved.get_value(mode_id, "loadout", "m4"))))
	_loadout.select(picked if picked >= 0 else 0)


func get_rules() -> Dictionary:
	var goals: Array = META[mode_id][3]
	var times := ROUND_TIMES if mode_id == "search_destroy" else TIMES
	return {
		"target": int(goals[maxi(0, _target.selected)]),
		"seconds": float(times[maxi(0, _time.selected)]),
		"difficulty": maxi(0, _difficulty.selected),
		"loadout": String(WEAPONS[maxi(0, _loadout.selected)]),
	}


func _start() -> void:
	var rules := get_rules()
	var saved := ConfigFile.new()
	saved.load(SAVE_PATH)
	for key: String in rules:
		saved.set_value(mode_id, key, rules[key])
	if saved.save(SAVE_PATH) != OK:
		push_warning("Team Match could not save the last match setup.")
	start_requested.emit(rules)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		for option: OptionButton in [_target, _time, _difficulty, _loadout]:
			if option.get_popup().visible:
				return
		get_viewport().set_input_as_handled()
		back_requested.emit()


func _row(parent: VBoxContainer, title: String, body: String, id: String, options: Array) -> Array:
	var card := PanelContainer.new()
	var skin := _box(Color("302530"), Color("76535D"), 1)
	skin.content_margin_left = 16
	skin.content_margin_right = 16
	skin.content_margin_top = 12
	skin.content_margin_bottom = 12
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
	option.name = id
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
	return [caption, option]


func _button(title: String, id: String, primary: bool) -> Button:
	var b := Button.new()
	b.name = id
	b.text = title
	b.custom_minimum_size = Vector2(210 if primary else 142, 54)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_button_theme(b, primary)
	return b


func _button_theme(b: Button, primary: bool) -> void:
	var fill := Color("FFBA73") if primary else Color("251D28")
	var ink := Color("271A22") if primary else INK
	for state: String in ["normal", "hover", "pressed"]:
		var variation := 0.0 if state == "normal" else (0.05 if state == "hover" else -0.08)
		var skin := _box(fill.lightened(variation), Color("EAC18F") if primary else Color("825B65"), 1)
		skin.content_margin_left = 10
		skin.content_margin_right = 10
		b.add_theme_stylebox_override(state, skin)
	var focus := _box(Color.TRANSPARENT, Color("FFF3E0"), 2)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)
	for state: String in ["font_color", "font_focus_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, ink)
	b.add_theme_font_override("font", _font(650))
	b.add_theme_font_size_override("font_size", 18)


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


func _box(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(width)
	style.set_corner_radius_all(8)
	return style


func _label(value: String, height: int, color: Color, weight := 500) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", height)
	label.add_theme_color_override("font_color", color)
	return label

