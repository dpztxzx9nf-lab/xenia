extends CanvasLayer
## The panels of the Measure Court: live figures at the top left, controls along the bottom.

const INK := Color("E8EDF4")
const DIM := Color("8E9AAB")
const GOOD := Color("7DE08A")
const BAD := Color("FF7A5C")
const PANEL := Color(0.035, 0.043, 0.055, 0.84)
const BUTTON := Color(0.13, 0.15, 0.18, 0.95)
const PICKED := Color("F7B317")

var lab: Node3D
var _values := {}
var _state_row: HBoxContainer
var _way_row: HBoxContainer
var _buttons := {}
var _rows_for := -1
var _mono := SystemFont.new()


func _ready() -> void:
	layer = 5
	_mono.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "DejaVu Sans Mono", "Liberation Mono", "monospace"])
	_build_figures()
	_build_controls()


func _panel(preset: Control.LayoutPreset) -> VBoxContainer:
	var panel := PanelContainer.new()
	var look := StyleBoxFlat.new()
	look.bg_color = PANEL
	look.set_corner_radius_all(6)
	look.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", look)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 14)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	panel.add_child(column)
	return column


func _word(text: String, size: int, tint: Color, width := 0.0, right := false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", _mono)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	label.custom_minimum_size.x = width
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if right:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return label


func _build_figures() -> void:
	var column := _panel(Control.PRESET_TOP_LEFT)
	column.get_parent().mouse_filter = Control.MOUSE_FILTER_IGNORE
	_values["status"] = _word("", 21, PICKED)
	_values["state"] = _word("", 17, INK, 400.0)
	column.add_child(_values["status"])
	column.add_child(_values["state"])
	column.add_child(HSeparator.new())
	for row: Array in [["frame", "Frame / cycle"], ["blend", "Blend"], ["speed", "Ground speed"], ["turn", "Turn rate"], ["hip", "Hip height"], ["pop", "Hip-pop max \u0394"], ["snap", "Pose snap"]]:
		var line := HBoxContainer.new()
		line.add_child(_word(row[1], 16, DIM, 160.0))
		_values[row[0]] = _word("", 16, INK, 240.0, true)
		line.add_child(_values[row[0]])
		column.add_child(line)
	column.add_child(HSeparator.new())
	var table := GridContainer.new()
	table.columns = 4
	table.add_theme_constant_override("h_separation", 0)
	column.add_child(table)
	_values["limb"] = _word("FOOT", 15, DIM, 100.0)
	table.add_child(_values["limb"])
	for title: String in ["height", "slide \u0394XZ", "hip reach"]:
		table.add_child(_word(title, 15, DIM, 100.0, true))
	for side: String in ["l", "r"]:
		var tint: Color = lab.LIME if side == "l" else lab.CYAN
		_values[side] = _word("", 16, tint, 100.0)
		table.add_child(_values[side])
		for figure: String in ["clear", "slide", "reach"]:
			_values[side + figure] = _word("", 16, INK, 100.0, true)
			table.add_child(_values[side + figure])
	_values["plants"] = _word("", 15, DIM)
	column.add_child(_values["plants"])
	column.add_child(HSeparator.new())
	_values["grip"] = _word("", 16, INK)
	column.add_child(_values["grip"])


func _row(column: VBoxContainer, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.add_child(_word(title, 14, DIM, 72.0))
	column.add_child(row)
	return row


func _button(row: HBoxContainer, id: String, text: String, press: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 15)
	for style: String in ["normal", "hover", "pressed"]:
		var look := StyleBoxFlat.new()
		look.bg_color = BUTTON if style == "normal" else BUTTON.lightened(0.12)
		look.set_corner_radius_all(4)
		look.content_margin_left = 10
		look.content_margin_right = 10
		look.content_margin_top = 4
		look.content_margin_bottom = 4
		button.add_theme_stylebox_override(style, look)
	button.pressed.connect(press)
	row.add_child(button)
	_buttons[id] = button


func _build_controls() -> void:
	var column := _panel(Control.PRESET_BOTTOM_LEFT)
	(column.get_parent() as Control).grow_vertical = Control.GROW_DIRECTION_BEGIN
	var actors := _row(column, "ACTOR")
	_button(actors, "player", "3rd-person player", func() -> void: lab.choose(false, "Walk"))
	_button(actors, "zombie", "Zombie", func() -> void: lab.choose(true, "Walk"))
	_button(actors, "weapon", "", lab.cycle_weapon)
	_button(actors, "same", "Blend on same body  B", func() -> void: lab.same_body = not lab.same_body)
	_state_row = _row(column, "STATE [ ]")
	_way_row = _row(column, "WAY , .")
	_button(_way_row, "cycle", "Cycle", func() -> void: lab.way_cycles = not lab.way_cycles)
	for i: int in lab.WAYS.size():
		_button(_way_row, "way%d" % i, lab.WAYS[i], lab.choose_way.bind(i))
	var play := _row(column, "PLAY")
	_button(play, "pause", "", lab.toggle_pause)
	_button(play, "back", "\u2212 Frame  PgUp", lab.step.bind(-1))
	_button(play, "next", "+ Frame  PgDn", lab.step.bind(1))
	_button(play, "pace", "", lab.cycle_pace)
	_button(play, "clear", "Clear prints  C", lab.clear_prints)
	var views := _row(column, "VIEW")
	for which: int in lab.VIEWS:
		_button(views, "view%d" % which, "%d  %s" % [which, lab.VIEWS[which][0]], lab.use_view.bind(which))
	views.add_child(_word("drag to orbit, scroll to zoom", 14, DIM))


func _fill_states() -> void:
	_rows_for = int(lab.zombies)
	for old in _state_row.get_children().slice(1):
		old.free()
	for id: String in _buttons.keys():
		if id.begins_with("state"):
			_buttons.erase(id)
	for name_of_state: String in lab.states():
		_button(_state_row, "state" + name_of_state, name_of_state, func() -> void: lab.choose(lab.zombies, name_of_state))


func _light(id: String, on: bool) -> void:
	(_buttons[id] as Button).add_theme_color_override("font_color", PICKED if on else INK)
	(_buttons[id] as Button).add_theme_color_override("font_hover_color", PICKED if on else Color.WHITE)


func refresh() -> void:
	var data: Dictionary = lab.telemetry()
	if data.is_empty():
		return
	if _rows_for != int(lab.zombies):
		_fill_states()
	var slow := "LIVE 100%" if lab.pace == 1.0 else "%d%% SLOW-MO" % roundi(lab.pace * 100.0)
	_values["status"].text = "PAUSED" if lab.paused else slow
	if lab.paused and lab.shown < lab.frame:
		_values["status"].text += "  %d frames back" % (lab.frame - lab.shown)
	var title: String = lab.state
	if title == "Strafe" and not lab.zombies:
		title += " " + lab.WAYS[data["way"]]
	_values["state"].text = "%s \u00b7 %s \u00b7 %s" % ["ZOMBIE" if lab.zombies else "PLAYER", title, data["clip"]]
	_values["frame"].text = "%d / %3d%%" % [lab.shown, roundi(data["cycle"] * 100.0)]
	_values["blend"].text = "%d ms  %3d%%" % [roundi(data["blend"].x), roundi(data["blend"].y * 100.0)]
	_values["speed"].text = "%.2f m/s" % data["speed"]
	_values["turn"].text = "%.0f deg/s" % data["turn"]
	_values["hip"].text = "%.1f cm" % (data["hip"] * 100.0)
	_values["pop"].text = "%.2f cm/frame" % (data["pop"] * 100.0)
	_values["snap"].text = "%.1f deg" % data["snap"]
	_values["limb"].text = "HAND" if data["hands"] else "FOOT"
	for side: String in ["l", "r"]:
		var limb: Dictionary = data[side]
		_values[side].text = ("L" if side == "l" else "R") + (" down" if limb["planted"] else " up")
		_values[side + "clear"].text = "%.1f cm" % (limb["clear"] * 100.0)
		_values[side + "slide"].text = "%.1f cm" % (limb["slide"] * 100.0) if limb["planted"] else "\u2013"
		_values[side + "slide"].add_theme_color_override("font_color", BAD if limb["planted"] and limb["slide"] > 0.03 else INK)
		_values[side + "reach"].text = "%.1f cm" % (limb["reach"] * 100.0)
	_values["plants"].text = "Slide per plant  avg %.1f  max %.1f cm" % [data["average"] * 100.0, data["worst"] * 100.0]
	var hold: Vector2 = data["grip"]
	_values["grip"].visible = not lab.zombies
	if hold.x < 0.0:
		_values["grip"].text = "Grip \u0394  no gun held" if lab.weapon == "" else "Grip \u0394  \u2013"
	else:
		_values["grip"].text = "Grip \u0394   L %s   R %.1f cm" % ["%.1f" % (hold.y * 100.0) if hold.y >= 0.0 else "\u2013", hold.x * 100.0]
		_values["grip"].add_theme_color_override("font_color", BAD if maxf(hold.x, hold.y) > 0.015 else GOOD)
	_light("player", not lab.zombies)
	_light("zombie", lab.zombies)
	_buttons["weapon"].visible = not lab.zombies
	_buttons["weapon"].text = "Gun: %s  G" % (lab.weapon if lab.weapon != "" else "none")
	_buttons["same"].visible = lab.zombies
	_light("same", lab.same_body)
	for name_of_state: String in lab.states():
		_light("state" + name_of_state, name_of_state == lab.state)
	_way_row.visible = not lab.zombies and lab.state == "Strafe"
	_light("cycle", lab.way_cycles)
	for i: int in lab.WAYS.size():
		_light("way%d" % i, i == data["way"])
	_buttons["pause"].text = "Play  Space" if lab.paused else "Pause  Space"
	_buttons["pace"].text = "Speed %d%%  F10" % roundi(lab.pace * 100.0)
