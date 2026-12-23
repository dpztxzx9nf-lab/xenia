extends Control

const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")
## Local settings: editing is staged; risky display changes require confirmation.

signal dismissed

const CATEGORIES := [
	["01", "Controls", "Choose an input to tune sensitivity and change your bindings."],
	["02", "Camera", "Tune how much of the world you see and how the camera moves."],
	["03", "Display", "Balance clarity and smoothness for the screen you're playing on."],
	["04", "Audio", "Keep the sounds you need clear without turning everything up."],
	["05", "HUD & Accessibility", "Make important feedback easier to see and easier on the eyes."],
	["06", "Social", "Choose what appears in chat and how the lobby notifies you."]
]

const SECTIONS := [
	[
		["bind_jump", "Edit keyboard & mouse bindings"],
		["header", "MOUSE"],
		["range", "look_sens", "Look sensitivity", "Mouse turn speed when you're not aiming.", 0.1, 3.0, 0.05, "percent"],
		["range", "aim_sens", "Aim sensitivity", "Mouse speed while aiming, relative to look sensitivity.", 0.1, 2.0, 0.05, "percent"],
		["toggle", "invert_y", "Invert vertical look", "Moving the mouse up looks down."],
		["header", "KEYBOARD & MOUSE BINDINGS"]
	],
	[
		["header", "FRAMING"],
		["toggle", "start_first_person", "Starting perspective", "Choose the default view. Switch anytime with the binding in Controls.", "Third person", "First person"],
		["toggle", "aim_down_sights", "Aiming from third person", "Look down the weapon's own sights, or stay over the shoulder.", "Over the shoulder", "Down the sights"],
		["range", "fov_first", "First-person field of view", "Higher values show more in first person.", 60.0, 108.0, 1.0, "degrees"],
		["range", "fov_third", "Third-person field of view", "Higher values show more around your character.", 60.0, 108.0, 1.0, "degrees"],
		["toggle", "shoulder_left", "Starting shoulder", "Choose the default shoulder. Swap during play with the binding in Controls.", "Right", "Left"],
		["header", "MOTION"],
		["range", "shake", "Camera shake", "Reduce impact and action shake without changing weapon recoil.", 0.0, 1.0, 0.05, "percent"],
		["range", "bob", "Landing motion", "Adjust how much the camera settles after landing.", 0.0, 1.0, 0.05, "percent"]
	],
	[
		["header", "SCREEN"],
		["choice", "window_mode", "Window mode", "Use the desktop mode or choose how Xenia occupies the screen.", ["Default", "Windowed", "Borderless", "Fullscreen"]],
		["choice", "resolution", "Resolution", "Applies in Windowed mode. Fullscreen and borderless follow the desktop.", ["Default", "1280x720", "1600x900", "1920x1080", "2560x1440"]],
		["header", "PERFORMANCE"],
		["choice", "fps_cap", "Frame rate limit", "Cap rendering to reduce load. Unlimited uses all available headroom.", [0, 30, 60, 120, 144, 165, 240]],
		["toggle", "vsync", "Vertical sync", "Match screen refresh to reduce tearing."],
		["range", "brightness", "Brightness", "Use the sunset sample to keep shadows visible without washing out highlights.", 0.55, 1.45, 0.05, "percent"]
	],
	[
		["header", "VOLUME"],
		["range", "master", "Master volume", "Adjust the overall output level.", 0.0, 1.0, 0.05, "percent"],
		["range", "effects", "Effects volume", "Adjust the level of world and gameplay audio.", 0.0, 1.0, 0.05, "percent"],
		["range", "music", "Music volume", "No music track is included in this Playtest build.", 0.0, 1.0, 0.05, "percent"],
		["range", "ui", "Interface volume", "Adjust menu and interface sounds.", 0.0, 1.0, 0.05, "percent"],
		["header", "DYNAMIC RANGE"],
		["toggle", "night_mix", "Night Mix", "Reduce the gap between loud and quiet sounds."]
	],
	[
		["header", "INTERFACE"],
		["range", "hud_scale", "HUD scale", "Scale the gameplay HUD for readability.", 0.8, 1.3, 0.05, "percent"],
		["choice", "reticle_color", "Crosshair color", "Pick a color that stays visible against the range and sunset.", ["White", "Cyan", "Amber", "Magenta", "Green"]],
		["range", "reticle_size", "Crosshair size", "Adjust the center reticle without changing your aim.", 0.65, 1.65, 0.05, "percent"],
		["header", "VISUAL COMFORT"],
		["toggle", "high_contrast", "High-contrast HUD", "Strengthen the contrast around important HUD text."],
		["toggle", "reduced_flashes", "Reduced flashes", "Tone down bright flashes and full-screen hit feedback."]
	],
	[
		["header", "CHAT & NOTIFICATIONS"],
		["toggle", "global_chat", "Show Global Chat", "Show the shared chat tab. Your private Party chat remains available."],
		["toggle", "party_notifications", "Party notifications", "Show lobby notifications for party activity."]
	]
]

const SHARED_CONTROL_ROWS := [
	["header", "SHARED INPUT BEHAVIORS"],
	["toggle", "toggle_aim", "Aim", "Choose whether to hold the aim input or press it to switch.", "Hold", "Toggle"],
	["toggle", "toggle_crouch", "Crouch", "Choose whether to hold crouch or press it to switch.", "Hold", "Toggle"],
	["toggle", "toggle_sprint", "Sprint", "Choose whether to hold sprint or press it to switch.", "Hold", "Toggle"],
]

const CONTROLLER_ROWS := [
	["bind_jump", "Edit controller button bindings"],
	["sticks"],
	["header", "RIGHT STICK"],
	["range", "pad_horizontal", "Horizontal look speed", "Right-stick turn speed, left and right.", 0.15, 2.5, 0.05, "percent"],
	["range", "pad_vertical", "Vertical look speed", "Right-stick turn speed, up and down.", 0.15, 2.5, 0.05, "percent"],
	["range", "pad_aim", "Aim sensitivity", "Right-stick speed while aiming, relative to normal look speed.", 0.15, 1.5, 0.05, "percent"],
	["choice", "pad_curve", "Look response curve", "Standard gives finer control near center. Linear scales directly with stick travel.", ["Standard", "Linear"]],
	["toggle", "pad_invert_y", "Invert vertical look", "Push the right stick up to look down. Mouse input is unaffected."],
	["header", "DEADZONES"],
	["range", "pad_deadzone_min", "Inner deadzone", "Ignore small movement near center. Increase this if the camera drifts.", 0.03, 0.35, 0.01, "percent"],
	["range", "pad_deadzone_max", "Outer threshold", "Right-stick travel needed to reach full look speed.", 0.65, 1.0, 0.01, "percent"],
	["header", "CONTROLLER BUTTON BINDINGS"]
]

const DISPLAY_KEYS := ["window_mode", "resolution"]
const VERIFY_SECONDS := 12.0
const INK := Color("241C26")
const SURFACE := Color("30252F")
const ROW := Color("362A36")
const SOFT := Color("503C49")
const TEXT := Color("FFF3E6")
const MUTED := Color("D4C0C5")
const AMBER := Color("FFD0A3")
const ACCENT := Color("FFBA73")

var _prefs: Node
var _draft: Dictionary
var _section := 0
var _is_controller_tab := false
var _input_tabs: HBoxContainer
var _input_tab_buttons: Array[Button] = []
var _shell: PanelContainer
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _rail: Array[Button] = []
var _title: Label
var _subtitle: Label
var _status: Label
var _apply: Button
var _discard_button: Button
var _reset: Button
var _back: Button
var _footer: HBoxContainer
var _preview_colors: Array[ColorRect] = []
var _reticle_preview: Label
var _window_before_apply: Dictionary = {}
var _dialog: PanelContainer
var _dialog_title: Label
var _dialog_text: Label
var _dialog_confirm: Button
var _dialog_cancel: Button
var _dialog_kind := ""
var _deadline_ms := 0
var _resolution_control: OptionButton
var _capturing := ""
var _capture_button: Button
var _capture_is_pad := false
var _binding_buttons: Dictionary = {}
var _pending_pad_swap: Dictionary = {}
var _pending_pad_action := ""
var _first_bind_button: Button
var _binding_header: Label
var _bind_jump_button: Button
var _stick_plots: Array[Control] = []
var _stick_readings: Array[Label] = []
var _pad_status: Label
var _pad_device := -1
var _pad_axes: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _pad_tick := 0.0
var _fonts: Dictionary = {}


func _ready() -> void:
	_prefs = get_node_or_null("/root/Settings")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.075, 0.038, 0.074, 0.76)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_build_shell()
	_build_dialog()
	hide()
	MENU_FEEDBACK.install(self)


func open() -> void:
	if not _prefs:
		return
	_draft = _prefs.values.duplicate(true)
	show()
	_close_dialog()
	_switch_section(_section)
	_rail[_section].grab_focus()


func _build_shell() -> void:
	_shell = PanelContainer.new()
	_shell.set_anchor(SIDE_LEFT, 0.046)
	_shell.set_anchor(SIDE_TOP, 0.046)
	_shell.set_anchor(SIDE_RIGHT, 0.954)
	_shell.set_anchor(SIDE_BOTTOM, 0.954)
	var shell_style := _surface(INK, 18, 26)
	shell_style.border_color = Color("90606A")
	shell_style.set_border_width_all(1)
	shell_style.shadow_color = Color(0.08, 0.03, 0.06, 0.4)
	shell_style.shadow_size = 16
	_shell.add_theme_stylebox_override("panel", shell_style)
	add_child(_shell)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_shell.add_child(root)
	var heading := HBoxContainer.new()
	root.add_child(heading)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(identity)
	identity.add_child(_label("XENIA  /  PREFERENCES", 14, AMBER, 650))
	identity.add_child(_label("SETTINGS", 40, TEXT, 800))
	_back = _button("Back", request_close)
	_back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	heading.add_child(_back)
	root.add_child(_divider())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 22)
	root.add_child(body)
	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 8)
	rail.custom_minimum_size.x = 258
	body.add_child(rail)
	rail.add_child(_label("CATEGORIES", 14, AMBER, 650))
	var group := ButtonGroup.new()
	for index in CATEGORIES.size():
		var category: Array = CATEGORIES[index]
		var tab := _button(category[1], _switch_section.bind(index))
		tab.icon = _category_icon(index)
		tab.add_theme_constant_override("icon_max_width", 24)
		tab.add_theme_constant_override("h_separation", 13)
		tab.custom_minimum_size.y = 53
		tab.toggle_mode = true
		tab.button_group = group
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.accessibility_name = category[1]
		rail.add_child(tab)
		_rail.append(tab)

	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 7)
	body.add_child(content)
	_title = _label("", 32, TEXT, 750)
	content.add_child(_title)
	_subtitle = _label("", 16, MUTED)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_subtitle)
	_build_input_tabs(content)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	var scrollbar := _scroll.get_v_scroll_bar()
	scrollbar.add_theme_stylebox_override("scroll", _surface(Color("251D27"), 4, 4))
	scrollbar.add_theme_stylebox_override("grabber", _surface(Color("926B73"), 4, 4))
	scrollbar.add_theme_stylebox_override("grabber_highlight", _surface(AMBER, 4, 4))
	scrollbar.add_theme_stylebox_override("grabber_pressed", _surface(ACCENT, 4, 4))
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 6)
	_scroll.add_child(_rows)

	root.add_child(_divider())
	var footer := HBoxContainer.new()
	_footer = footer
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)
	_status = _label("", 16, AMBER, 600)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(_status)
	_reset = _button("Reset section", _reset_section)
	footer.add_child(_reset)
	_discard_button = _button("Discard", _discard)
	footer.add_child(_discard_button)
	_apply = _button("Apply changes", _apply_changes, true)
	footer.add_child(_apply)


func _build_dialog() -> void:
	_dialog = PanelContainer.new()
	_dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_dialog.offset_left = -275
	_dialog.offset_top = -129
	_dialog.offset_right = 275
	_dialog.offset_bottom = 129
	_dialog.add_theme_stylebox_override("panel", _surface(SURFACE, 16, 24))
	add_child(_dialog)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	_dialog.add_child(col)
	_dialog_title = _label("", 29, TEXT)
	col.add_child(_dialog_title)
	_dialog_text = _label("", 17, MUTED)
	_dialog_text.custom_minimum_size = Vector2(456, 78)
	_dialog_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_dialog_text)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 12)
	col.add_child(buttons)
	_dialog_cancel = _button("", _cancel_dialog)
	buttons.add_child(_dialog_cancel)
	_dialog_confirm = _button("", _confirm_dialog, true)
	buttons.add_child(_dialog_confirm)
	_dialog.hide()


func _build_input_tabs(content: VBoxContainer) -> void:
	_input_tabs = HBoxContainer.new()
	_input_tabs.name = "InputDeviceTabs"
	_input_tabs.add_theme_constant_override("separation", 8)
	content.add_child(_input_tabs)
	var group := ButtonGroup.new()
	for index in 2:
		var is_pad := index == 1
		var tab := _button("Controller" if is_pad else "Keyboard & Mouse", _switch_input_tab.bind(is_pad))
		tab.icon = _input_device_icon(is_pad)
		tab.add_theme_constant_override("h_separation", 9)
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.accessibility_name = tab.text
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.button_group = group
		var selected := _surface(Color("63413B"), 8, 15)
		selected.border_color = ACCENT
		selected.set_border_width_all(1)
		tab.add_theme_stylebox_override("pressed", selected)
		tab.add_theme_stylebox_override("hover_pressed", selected)
		_input_tabs.add_child(tab)
		_input_tab_buttons.append(tab)


func _input_device_icon(is_pad: bool) -> ImageTexture:
	var paths := '<path d="M7.5 7.5h9c2.2 0 3.2 1.3 3.7 3.2l1.2 4.4c.7 2.7-1.8 4.1-3.6 2.3L15 14.6H9l-2.8 2.8c-1.8 1.8-4.3.4-3.6-2.3l1.2-4.4c.5-1.9 1.5-3.2 3.7-3.2Z"/><path d="M7.6 9.8v4m-2-2h4m6.5-.8h.1m2 2h.1"/>' if is_pad else '<rect x="2.5" y="6.5" width="19" height="12" rx="2"/><path d="M6 10h.4m3.5 0h.4m3.4 0h.4m3.5 0h.4M6 13h.4m3.5 0h.4m3.4 0h.4m3.5 0h.4M9 16h6"/>'
	var image := Image.new()
	image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="none" stroke="#FFD0A3" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round">' + paths + '</g></svg>')
	return ImageTexture.create_from_image(image)


func _switch_input_tab(is_pad: bool) -> void:
	if _section != 0 or is_pad == _is_controller_tab or not _dialog_kind.is_empty():
		return
	_play_ui()
	_is_controller_tab = is_pad
	_switch_section(0)
	_input_tab_buttons[int(is_pad)].grab_focus()


func _showing_controller() -> bool:
	return _section == 0 and _is_controller_tab


func _visible_rows() -> Array:
	var rows: Array = CONTROLLER_ROWS if _showing_controller() else SECTIONS[_section]
	if _section == 0:
		# Append the shared behavior controls above the active device's bindings.
		return rows.slice(0, rows.size() - 1) + SHARED_CONTROL_ROWS + [rows.back()]
	return rows


func _switch_section(index: int) -> void:
	if index != _section:
		_play_ui()
	_cancel_capture()
	_section = index
	for tab_index in _rail.size():
		_rail[tab_index].set_pressed_no_signal(tab_index == index)
	_input_tabs.visible = index == 0
	for tab_index in _input_tab_buttons.size():
		_input_tab_buttons[tab_index].set_pressed_no_signal(tab_index == int(_is_controller_tab))
	_title.text = CATEGORIES[index][1]
	_subtitle.text = CATEGORIES[index][2]
	_preview_colors.clear()
	_reticle_preview = null
	_stick_plots.clear()
	_stick_readings.clear()
	_pad_status = null
	_first_bind_button = null
	_binding_header = null
	_bind_jump_button = null
	_binding_buttons.clear()
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for row: Array in _visible_rows():
		match row[0]:
			"header":
				_add_section_header(row[1])
			"range":
				_add_slider(row)
			"toggle":
				_add_toggle(row)
			"choice":
				_add_choice(row)
			"sticks":
				_build_stick_test()
			"bind_jump":
				_bind_jump_button = _button(row[1], _jump_to_bindings)
				_bind_jump_button.icon = _input_device_icon(_is_controller_tab)
				_bind_jump_button.add_theme_constant_override("icon_max_width", 24)
				_bind_jump_button.add_theme_constant_override("h_separation", 9)
				_bind_jump_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
				_bind_jump_button.custom_minimum_size.y = 45
				_rows.add_child(_bind_jump_button)
	if index == 0:
		if _is_controller_tab:
			_add_bindings(_prefs.PAD_BIND_ACTIONS, true)
			_build_pad_legend()
		else:
			_add_bindings(_prefs.BIND_ACTIONS, false)
	_resolution_control = null if index != 2 else _resolution_control
	_scroll.scroll_vertical = 0
	_refresh()


func _add_section_header(text: String) -> void:
	var label := _label(text, 14, AMBER, 700)
	label.custom_minimum_size.y = 27
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rows.add_child(label)
	if text.ends_with("BINDINGS"):
		_binding_header = label


func _row(label: String, info: String) -> HBoxContainer:
	var panel := PanelContainer.new()
	var style := _surface(ROW, 8, 7 if info.is_empty() else 10)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.border_color = Color("4D3A46")
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", style)
	_rows.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 17)
	panel.add_child(row)
	var copy := VBoxContainer.new()
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	copy.add_child(_label(label, 18, TEXT, 600))
	if not info.is_empty():
		var sub := _label(info, 15, MUTED)
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		copy.add_child(sub)
	return row


func _add_slider(spec: Array) -> void:
	var key: String = spec[1]
	var row := _row(spec[2], spec[3])
	if key == "brightness":
		var sample := HBoxContainer.new()
		sample.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sample.add_theme_constant_override("separation", 2)
		row.add_child(sample)
		for color in [Boot.SKY_TOP, Boot.SKY_CORAL, Boot.SKY_HORIZON, Boot.SUN, Boot.PANTS]:
			var swatch := ColorRect.new()
			swatch.set_meta("sample", color)
			swatch.custom_minimum_size = Vector2(15, 19)
			swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_preview_colors.append(swatch)
			sample.add_child(swatch)
	elif key == "reticle_size":
		_reticle_preview = _label("+", 26, Color.WHITE)
		_reticle_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_reticle_preview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_reticle_preview.custom_minimum_size.x = 36
		row.add_child(_reticle_preview)
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 218
	_style_slider(slider)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var limits: Vector2 = _prefs.LIMITS.get(key, Vector2(spec[4], spec[5]))
	slider.min_value = limits.x
	slider.max_value = limits.y
	slider.step = spec[6]
	slider.set_value_no_signal(float(_draft[key]))
	slider.accessibility_name = spec[2]
	if key == "music":
		slider.editable = false
		slider.focus_mode = Control.FOCUS_NONE
	var reading := _label(_unit(slider.value, spec[7]), 17, AMBER, 700)
	reading.custom_minimum_size.x = 55
	reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(slider)
	row.add_child(reading)
	slider.value_changed.connect(func(value: float) -> void:
		reading.text = _unit(value, spec[7])
		_set_value(key, value)
	)


func _unit(value: float, unit: String) -> String:
	if unit == "degrees":
		return "%d%s" % [roundi(value), String.chr(176)]
	return "%d%%" % roundi(value * 100.0)


func _add_toggle(spec: Array) -> void:
	var key: String = spec[1]
	var row := _row(spec[2], spec[3])
	var toggle := _button("", Callable())
	toggle.toggle_mode = true
	toggle.custom_minimum_size.x = 154
	toggle.accessibility_name = spec[2]
	var off := String(spec[4]) if spec.size() > 4 else "Off"
	var on := String(spec[5]) if spec.size() > 5 else "On"
	toggle.set_pressed_no_signal(bool(_draft[key]))
	toggle.text = on if toggle.button_pressed else off
	row.add_child(toggle)
	toggle.toggled.connect(func(enabled: bool) -> void:
		toggle.text = on if enabled else off
		_set_value(key, enabled)
	)


func _add_choice(spec: Array) -> void:
	var key: String = spec[1]
	var row := _row(spec[2], spec[3])
	var dropdown := OptionButton.new()
	_style_button(dropdown, false)
	dropdown.custom_minimum_size.x = 188
	dropdown.accessibility_name = spec[2]
	var choices: Array = spec[4]
	var selected := choices.find(_draft[key])
	if selected < 0:
		choices = choices.duplicate()
		choices.push_front(_draft[key])
		selected = 0
	for entry in choices:
		dropdown.add_item("Unlimited" if entry is int and int(entry) == 0 else str(entry))
	row.add_child(dropdown)
	dropdown.select(selected)
	if key == "resolution":
		_resolution_control = dropdown
	dropdown.item_selected.connect(func(index: int) -> void: _set_value(key, choices[index]))
	var popup := dropdown.get_popup()
	popup.add_theme_font_override("font", _font(550))
	popup.add_theme_font_size_override("font_size", 17)
	popup.add_theme_color_override("font_color", TEXT)
	popup.add_theme_color_override("font_hover_color", TEXT)
	popup.add_theme_stylebox_override("panel", _control_surface(SURFACE, Color("90606A"), 9, 10))
	popup.add_theme_stylebox_override("hover", _surface(SOFT, 6, 8))
	popup.window_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("pad_back"):
			popup.hide()
			popup.set_input_as_handled()
			dropdown.grab_focus()
	)


func _add_bindings(actions: Dictionary, using_pad: bool) -> void:
	var help := "Select an action, then press a button or squeeze a trigger. Menu or Esc cancels." if using_pad else "Select an action, then press a key or mouse button. Esc cancels."
	var instructions := _row("Change a binding", help)
	var back_to_input := _button("Input settings", _jump_to_input_settings)
	instructions.add_child(back_to_input)
	for action: String in actions:
		var label: String = actions[action]
		var row := _row(label, "")
		var button := _button(_binding_label(action, using_pad), Callable())
		button.custom_minimum_size.x = 204
		_style_keycap(button, false)
		button.accessibility_name = "Rebind " + label
		_binding_buttons[action] = button
		row.add_child(button)
		if not is_instance_valid(_first_bind_button):
			_first_bind_button = button
		button.pressed.connect(func() -> void:
			_cancel_capture()
			_capturing = action
			_capture_is_pad = using_pad
			_capture_button = button
			button.text = "Press button or trigger" if using_pad else "Press key or mouse"
			_style_keycap(button, true)
			_status.text = "Menu or Escape cancels." if using_pad else "Escape cancels."
		)


func _binding_label(action: String, using_pad: bool) -> String:
	if using_pad:
		return String(_prefs.pad_binding_label(action, _draft))
	return String(_prefs.binding_label(action, _draft))


func _jump_to_bindings() -> void:
	_cancel_capture()
	_refresh()
	if is_instance_valid(_first_bind_button):
		_first_bind_button.grab_focus()
		# Show the section header and multiple binding rows rather than
		# stopping as soon as the first button reaches the bottom edge.
		if is_instance_valid(_binding_header):
			_scroll.scroll_vertical = roundi(_binding_header.position.y)


func _jump_to_input_settings() -> void:
	_cancel_capture()
	_refresh()
	if is_instance_valid(_bind_jump_button):
		_bind_jump_button.grab_focus()
	_scroll.scroll_vertical = 0


func _set_value(key: String, value: Variant) -> void:
	_draft[key] = value
	_refresh()


func _refresh() -> void:
	var dirty: bool = _draft != _prefs.values
	_apply.disabled = not dirty
	_discard_button.disabled = not dirty
	if is_instance_valid(_resolution_control):
		_resolution_control.disabled = _draft["window_mode"] != "Windowed"
	_status.text = "Unsaved changes" if dirty else "All changes saved on this PC"
	_status.add_theme_color_override("font_color", AMBER if dirty else MUTED)
	for swatch in _preview_colors:
		var base: Color = swatch.get_meta("sample")
		var gamma := 1.0 / float(_draft["brightness"])
		swatch.color = Color(pow(base.r, gamma), pow(base.g, gamma), pow(base.b, gamma))
	if is_instance_valid(_reticle_preview):
		var palette := {"Cyan": Color("59E8FF"), "Amber": Color("FFD072"), "Magenta": Color("FF79C6"), "Green": Color("A1FF79")}
		_reticle_preview.add_theme_color_override("font_color", palette.get(_draft["reticle_color"], Color.WHITE))
		_reticle_preview.add_theme_font_size_override("font_size", roundi(24.0 * float(_draft["reticle_size"])))


func _reset_section() -> void:
	_cancel_capture()
	for row: Array in _visible_rows():
		if row.size() > 2 and row[0] != "header":
			var key: String = row[1]
			_draft[key] = _prefs.defaults[key]
	if _section == 0:
		var bindings_key := "pad_binds" if _is_controller_tab else "binds"
		var base_bindings: Dictionary = _prefs.defaults[bindings_key]
		_draft[bindings_key] = base_bindings.duplicate(true)
	_switch_section(_section)
	_status.text = "Section reset to defaults. Apply to save."
	_reset.grab_focus()


func _discard() -> void:
	_prefs.restore()
	_draft = _prefs.values.duplicate(true)
	_switch_section(_section)
	_status.text = "Changes discarded."
	_back.grab_focus()


func _apply_changes() -> void:
	_cancel_capture()
	if _draft == _prefs.values:
		return
	for key: String in DISPLAY_KEYS:
		if _draft[key] != _prefs.values[key]:
			_window_before_apply = _prefs.values.duplicate(true)
			_prefs.preview(_draft)
			_deadline_ms = Time.get_ticks_msec() + roundi(VERIFY_SECONDS * 1000.0)
			_show_dialog("display", "Keep these display settings?", "", "Revert", "Keep")
			_update_countdown()
			return
	_save()


func _save() -> void:
	if bool(_prefs.commit(_draft)):
		_draft = _prefs.values.duplicate(true)
		_refresh()
		_play_ui()
	else:
		_prefs.restore()
		_status.text = "Could not save settings. Your previous settings are still in effect."


func request_close() -> void:
	if not visible:
		return
	_cancel_capture()
	if _draft != _prefs.values:
		_show_dialog("discard", "Discard unsaved changes?", "Your saved settings will remain in effect.", "Keep editing", "Discard changes")
	else:
		_exit_settings()


func _exit_settings() -> void:
	_close_dialog()
	hide()
	dismissed.emit()


func _show_dialog(kind: String, title: String, detail: String, cancel_text: String, confirm_text: String) -> void:
	_dialog_kind = kind
	_dialog_title.text = title
	_dialog_text.text = detail
	_dialog_cancel.text = cancel_text
	_dialog_confirm.text = confirm_text
	_shell.hide()
	_dialog.show()
	_dialog_cancel.grab_focus()


func _close_dialog() -> void:
	_dialog_kind = ""
	_dialog.hide()
	_shell.show()


func _cancel_dialog() -> void:
	if _dialog_kind == "pad_swap":
		_close_dialog()
		_finish_pad_swap(false)
		return
	var reverted := _dialog_kind == "display"
	if reverted:
		_prefs.restore()
		for key: String in DISPLAY_KEYS:
			_draft[key] = _window_before_apply[key]
		_window_before_apply.clear()
	_close_dialog()
	_switch_section(_section)
	if reverted:
		_status.text = "Display settings reverted. Other pending edits are still in the draft."
	_back.grab_focus()


func _confirm_dialog() -> void:
	var kind := _dialog_kind
	_close_dialog()
	if kind == "pad_swap":
		_finish_pad_swap(true)
	elif kind == "display":
		_window_before_apply.clear()
		_save()
		_back.grab_focus()
	elif kind == "discard":
		_prefs.restore()
		_exit_settings()


func _update_countdown() -> void:
	_dialog_text.text = "If you can't see the screen clearly, wait. Your previous display settings will return in %d seconds." % ceili(maxf(0.0, float(_deadline_ms - Time.get_ticks_msec()) / 1000.0))


func _process(delta: float) -> void:
	if visible and _showing_controller() and _dialog_kind.is_empty():
		_pad_tick += delta
		if _pad_tick >= 0.025:
			_pad_tick = 0.0
			_sample_sticks()
	if visible and _dialog_kind == "display":
		if Time.get_ticks_msec() >= _deadline_ms:
			_cancel_dialog()
		else:
			_update_countdown()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if not _capturing.is_empty():
		if _section == 0 and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var other_tab := _input_tab_buttons[int(not _is_controller_tab)]
			if other_tab.get_global_rect().has_point(event.position):
				_switch_input_tab(not _is_controller_tab)
				get_viewport().set_input_as_handled()
				return
		_binding_input(event)
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		if not _dialog_kind.is_empty():
			_cancel_dialog()
		else:
			request_close()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion and _showing_controller():
		# Live stick testing should never move focus or edit a value.
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and _pad_move_focus(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		_cycle_focus(-1 if event.is_action_pressed("ui_focus_prev") else 1)
		get_viewport().set_input_as_handled()


func _binding_input(event: InputEvent) -> void:
	if (event is InputEventKey and event.is_action_pressed("ui_cancel")) \
			or (_capture_is_pad and event is InputEventJoypadButton and event.is_action_pressed("ui_cancel")):
		_cancel_capture()
		_refresh()
		get_viewport().set_input_as_handled()
		return
	var candidate := false
	if _capture_is_pad:
		if event is InputEventJoypadMotion:
			candidate = event.axis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT] and event.axis_value >= 0.65
		elif event is InputEventJoypadButton:
			candidate = event.pressed
	elif event is InputEventKey or event is InputEventMouseButton:
		candidate = event.is_pressed() and not event.is_echo()
	if candidate:
		var error := String(_prefs.capture_pad_binding(_capturing, event, _draft)) if _capture_is_pad else String(_prefs.capture_binding(_capturing, event, _draft))
		if error.is_empty():
			_cancel_capture()
			_refresh()
		elif _capture_is_pad and error.begins_with("Already used"):
			var plan: Dictionary = _prefs.plan_pad_binding_swap(_capturing, event, _draft)
			if plan.has("bindings"):
				_confirm_pad_swap(plan)
			else:
				_status.text = String(plan.get("issue", error))
		else:
			_status.text = error
	# No event should change the menu until capture succeeds or is canceled.
	get_viewport().set_input_as_handled()


func _confirm_pad_swap(plan: Dictionary) -> void:
	_pending_pad_action = _capturing
	_pending_pad_swap = plan["bindings"]
	var other: String = plan["other"]
	var first_label: String = _prefs.PAD_BIND_ACTIONS[_pending_pad_action]
	var other_label: String = _prefs.PAD_BIND_ACTIONS[other]
	var detail := "%s uses %s. Swap it with %s (%s)? Changes won't take effect until you apply." % [
		other_label, _binding_label(other, true), first_label, _binding_label(_pending_pad_action, true)]
	_cancel_capture()
	_show_dialog("pad_swap", "Swap controller bindings?", detail, "Cancel", "Swap")


func _finish_pad_swap(accepted: bool) -> void:
	if accepted:
		_draft["pad_binds"] = _pending_pad_swap
		for action: String in _binding_buttons:
			_binding_buttons[action].text = _binding_label(action, true)
	var button: Button = _binding_buttons.get(_pending_pad_action)
	if is_instance_valid(button):
		button.grab_focus()
	_pending_pad_swap = {}
	_pending_pad_action = ""
	_refresh()


func _build_stick_test() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _surface(SURFACE, 10, 13))
	_rows.add_child(panel)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 22)
	panel.add_child(body)
	var lead := VBoxContainer.new()
	lead.alignment = BoxContainer.ALIGNMENT_CENTER
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(lead)
	lead.add_child(_label("LIVE STICK TEST", 15, AMBER))
	_pad_status = _label("", 17, TEXT)
	_pad_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lead.add_child(_pad_status)
	var hint := _label("Raw stick position. The right ring shows the current deadzone draft.", 14, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lead.add_child(hint)
	for stick in 2:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		body.add_child(box)
		var name := _label("LEFT / MOVE" if stick == 0 else "RIGHT / LOOK", 13, MUTED)
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(name)
		var plot := Control.new()
		plot.custom_minimum_size = Vector2(130, 82)
		plot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plot.draw.connect(_draw_stick.bind(plot, stick))
		box.add_child(plot)
		_stick_plots.append(plot)
		var reading := _label("", 13, TEXT)
		reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(reading)
		_stick_readings.append(reading)
	_sample_sticks()


func _sample_sticks() -> void:
	if not is_instance_valid(_pad_status):
		return
	var devices := Input.get_connected_joypads()
	if not devices.has(_pad_device):
		_pad_device = -1 if devices.is_empty() else devices[0]
	for id in devices:
		var stick_strength := maxf(
			Vector2(Input.get_joy_axis(id, JOY_AXIS_LEFT_X), Input.get_joy_axis(id, JOY_AXIS_LEFT_Y)).length(),
			Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y)).length()
		)
		if stick_strength > 0.4:
			_pad_device = id
			break
	_pad_status.text = "No controller detected" if _pad_device < 0 else "Connected: " + Input.get_joy_name(_pad_device)
	if _pad_device >= 0:
		_pad_axes[0] = Vector2(Input.get_joy_axis(_pad_device, JOY_AXIS_LEFT_X), Input.get_joy_axis(_pad_device, JOY_AXIS_LEFT_Y))
		_pad_axes[1] = Vector2(Input.get_joy_axis(_pad_device, JOY_AXIS_RIGHT_X), Input.get_joy_axis(_pad_device, JOY_AXIS_RIGHT_Y))
	else:
		_pad_axes.fill(Vector2.ZERO)
	for index in _stick_plots.size():
		var v := _pad_axes[index]
		_stick_readings[index].text = "X %+.2f   Y %+.2f" % [v.x, v.y] if _pad_device >= 0 else "X --    Y --"
		_stick_plots[index].queue_redraw()


func _draw_stick(plot: Control, stick: int) -> void:
	var center := plot.size * 0.5
	var radius := minf(plot.size.x, plot.size.y) * 0.5 - 5.0
	plot.draw_circle(center, radius, INK, true, -1, true)
	plot.draw_circle(center, radius, SOFT.lightened(0.24), false, 1.5, true)
	plot.draw_line(center + Vector2.LEFT * radius, center + Vector2.RIGHT * radius, SOFT, 1.0, true)
	plot.draw_line(center + Vector2.UP * radius, center + Vector2.DOWN * radius, SOFT, 1.0, true)
	if stick == 1:
		plot.draw_circle(center, radius * float(_draft["pad_deadzone_min"]), AMBER.darkened(0.25), false, 1.5, true)
		plot.draw_circle(center, radius * float(_draft["pad_deadzone_max"]), AMBER.darkened(0.42), false, 1.0, true)
	plot.draw_circle(center + _pad_axes[stick].limit_length(1.0) * radius, 4.0, ACCENT if _pad_device >= 0 else MUTED, true, -1, true)


func _build_pad_legend() -> void:
	_add_section_header("DEFAULT BUTTONS")
	for entry: Array in [
		["Movement & camera", "Left stick: Move   /   Right stick: Look   /   L3: Sprint"],
		["Actions", "A: Jump   /   B: Crouch   /   X: Reload   /   Y: Next slot"],
		["Shoulders & triggers", "LB: Previous slot   /   LT: Aim   /   RT: Primary action"],
		["Menus", "D-pad: Navigate   /   A: Confirm   /   B: Back   /   Menu: Menu or exit"],
		["View", "Open-world map or Gun Range loadout."],
		["R3", "Switch between first and third person."],
		["RB / R1", "Swap which shoulder the third-person camera looks over."],
		["PlayStation equivalents", "A: Cross   /   B: Circle   /   X: Square   /   Y: Triangle   /   LB, LT, RT: L1, L2, R2   /   View: Create or Share"]
	]:
		_row(entry[0], entry[1])


func _pad_move_focus(event: InputEventJoypadButton) -> bool:
	var key := event.button_index
	if key not in [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN]:
		return false
	if not _capturing.is_empty():
		_cancel_capture()
		_refresh()
	var focus := get_viewport().gui_get_focus_owner()
	if focus == null:
		(_dialog_cancel if not _dialog_kind.is_empty() else _rail[_section]).grab_focus()
		return true
	var horizontal := key == JOY_BUTTON_DPAD_LEFT or key == JOY_BUTTON_DPAD_RIGHT
	var direction := -1 if key == JOY_BUTTON_DPAD_LEFT or key == JOY_BUTTON_DPAD_UP else 1
	if not _dialog_kind.is_empty():
		_cycle_focus(direction)
		return true
	var rail_index := _rail.find(focus) if focus is Button else -1
	if rail_index >= 0:
		if not horizontal:
			_rail[posmod(rail_index + direction, _rail.size())].grab_focus()
		elif direction > 0 and _section == 0:
			_input_tab_buttons[int(_is_controller_tab)].grab_focus()
		elif direction > 0:
			var rows: Array[Control] = []
			_focus_candidates(_rows, rows)
			if not rows.is_empty():
				rows[0].grab_focus()
		return true
	var input_tab_index := _input_tab_buttons.find(focus) if focus is Button else -1
	if _section == 0 and input_tab_index >= 0:
		if horizontal:
			var other_index := input_tab_index + direction
			if other_index >= 0 and other_index < _input_tab_buttons.size():
				_input_tab_buttons[other_index].grab_focus()
			elif direction < 0:
				_rail[_section].grab_focus()
		elif direction > 0:
			var rows: Array[Control] = []
			_focus_candidates(_rows, rows)
			if not rows.is_empty():
				rows[0].grab_focus()
		else:
			_rail[_section].grab_focus()
		return true
	if _rows.is_ancestor_of(focus):
		if horizontal and focus is HSlider:
			focus.value += direction * focus.step
		elif horizontal and direction < 0:
			_rail[_section].grab_focus()
		elif not horizontal:
			var rows: Array[Control] = []
			_focus_candidates(_rows, rows)
			var target := rows.find(focus) + direction
			if target >= 0 and target < rows.size():
				rows[target].grab_focus()
			elif target < 0:
				(_input_tab_buttons[int(_is_controller_tab)] if _section == 0 else _rail[_section]).grab_focus()
			else:
				_reset.grab_focus()
		return true
	if _footer.is_ancestor_of(focus):
		if horizontal:
			var buttons: Array[Control] = []
			_focus_candidates(_footer, buttons)
			buttons[posmod(buttons.find(focus) + direction, buttons.size())].grab_focus()
		elif direction < 0:
			var rows: Array[Control] = []
			_focus_candidates(_rows, rows)
			if not rows.is_empty():
				rows.back().grab_focus()
			else:
				_rail[_section].grab_focus()
		else:
			_back.grab_focus()
		return true
	if focus == _back:
		if not horizontal and direction > 0:
			_rail[_section].grab_focus()
		elif not horizontal:
			_reset.grab_focus()
		else:
			_rail[_section].grab_focus()
		return true
	_cycle_focus(direction)
	return true


func _cycle_focus(direction: int) -> void:
	var items: Array[Control] = []
	_focus_candidates(_shell if _dialog_kind.is_empty() else _dialog, items)
	if items.is_empty():
		return
	var index := items.find(get_viewport().gui_get_focus_owner())
	var next := posmod(index + direction, items.size()) if index >= 0 else (0 if direction > 0 else items.size() - 1)
	items[next].grab_focus()


func _focus_candidates(parent: Node, targets: Array[Control]) -> void:
	for child: Node in parent.get_children():
		if child is not Control or not child.is_visible_in_tree():
			continue
		if child.focus_mode == Control.FOCUS_ALL and not (child is BaseButton and child.disabled):
			targets.append(child)
		_focus_candidates(child, targets)


func _cancel_capture() -> void:
	if not _capturing.is_empty() and is_instance_valid(_capture_button):
		_capture_button.text = _binding_label(_capturing, _capture_is_pad)
		_style_keycap(_capture_button, false)
	_capturing = ""
	_capture_is_pad = false
	_capture_button = null


func _play_ui() -> void:
	if _prefs.has_method("play_ui"):
		_prefs.play_ui()


func _button(text: String, pressed: Callable, primary := false) -> Button:
	var button := Button.new()
	button.text = text
	_style_button(button, primary)
	if pressed.is_valid():
		button.pressed.connect(pressed)
	return button


func _font(weight: int) -> Font:
	if not _fonts.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_fonts[weight] = font
	return _fonts[weight] as Font


func _control_surface(color: Color, border: Color, radius: int, inset: int) -> StyleBoxFlat:
	var style := _surface(color, radius, inset)
	style.border_color = border
	style.set_border_width_all(1)
	return style


func _divider() -> HSeparator:
	var node := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color("654952")
	line.thickness = 1
	node.add_theme_stylebox_override("separator", line)
	return node


func _category_icon(index: int) -> Texture2D:
	var paths := [
		'<rect x="2" y="5" width="20" height="14" rx="2"/><path d="M5 9h1m3 0h1m3 0h1m3 0h1M5 13h1m3 0h1m3 0h1m3 0h1M8 16h8"/>',
		'<rect x="3" y="6" width="13" height="12" rx="2"/><path d="M16 10l5-3v10l-5-3"/><circle cx="9.5" cy="12" r="2.5"/>',
		'<rect x="2" y="3" width="20" height="14" rx="2"/><path d="M8 21h8m-4-4v4"/>',
		'<path d="M3 9h4l5-4v14l-5-4H3zM15 8c3 2 3 6 0 8M18 5c5 4 5 10 0 14"/>',
		'<circle cx="12" cy="12" r="9"/><circle cx="12" cy="7" r="1.5"/><path d="M6 10l6 2 6-2m-6 2v3l-3 4m3-4 3 4"/>',
		'<path d="M3 5h15a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H9l-5 4v-4H3a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z"/><path d="M6 10h9M6 13h5"/>']
	var img := Image.new()
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g stroke="#FFD0A3" fill="none" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">%s</g></svg>' % paths[index]
	if img.load_svg_from_string(svg, 2.0) != OK:
		return null
	return ImageTexture.create_from_image(img)


func _slider_icon(color: Color) -> Texture2D:
	var img := Image.new()
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20"><circle cx="10" cy="10" r="8" fill="#%s" stroke="#FFF3E6" stroke-width="1.5"/></svg>' % color.to_html(false)
	if img.load_svg_from_string(svg) != OK:
		return null
	return ImageTexture.create_from_image(img)


func _style_slider(slider: HSlider) -> void:
	var track := _surface(Color("201822"), 4, 0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = ACCENT
	var highlight := fill.duplicate() as StyleBoxFlat
	highlight.bg_color = AMBER
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", highlight)
	slider.add_theme_icon_override("grabber", _slider_icon(ACCENT))
	slider.add_theme_icon_override("grabber_highlight", _slider_icon(AMBER))
	slider.add_theme_icon_override("grabber_disabled", _slider_icon(SOFT))
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _style_keycap(button: Button, capturing: bool) -> void:
	var edge := AMBER if capturing else Color("94666E")
	var fill := Color("664237") if capturing else Color("211923")
	button.add_theme_stylebox_override("normal", _control_surface(fill, edge, 7, 10))
	button.add_theme_stylebox_override("hover", _control_surface(Color("543744"), AMBER, 7, 10))
	button.add_theme_stylebox_override("pressed", _control_surface(Color("664237"), AMBER, 7, 10))
	button.custom_minimum_size.y = 37
	button.add_theme_color_override("font_color", AMBER if capturing else TEXT)


func _style_button(button: BaseButton, primary: bool) -> void:
	button.custom_minimum_size.y = 44
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font(650))
	button.add_theme_font_size_override("font_size", 17)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, INK if primary else TEXT)
	button.add_theme_color_override("font_disabled_color", Color("A78F98"))
	button.add_theme_stylebox_override("normal", _control_surface(ACCENT if primary else Color("291F2A"), Color("FFD8A9") if primary else Color("74545F"), 8, 13))
	button.add_theme_stylebox_override("hover", _control_surface(AMBER if primary else SOFT, AMBER, 8, 13))
	button.add_theme_stylebox_override("pressed", _control_surface(Color("F1A36D") if primary else Color("654139"), AMBER, 8, 13))
	button.add_theme_stylebox_override("disabled", _surface(SURFACE, 8, 13))
	var focus := _surface(Color.TRANSPARENT, 9, 0)
	focus.draw_center = false
	focus.border_color = Color("FFF3E0")
	focus.set_border_width_all(2)
	focus.set_expand_margin_all(2)
	button.add_theme_stylebox_override("focus", focus)


func _label(text: String, size: int, color: Color, weight := 500) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _surface(color: Color, radius: int, inset: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, inset)
	return style

