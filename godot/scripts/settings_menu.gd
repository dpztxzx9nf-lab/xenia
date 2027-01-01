extends Control

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")
## Local settings: editing is staged; risky display changes require confirmation.

signal dismissed

const CATEGORIES := [
	["01", "Controls", "Choose an input to tune sensitivity and change your bindings."],
	["02", "Video & Performance", "Balance clarity and smoothness for the screen you're playing on."],
	["03", "Audio", "Keep the sounds you need clear without turning everything up."],
	["04", "Camera", "Tune how the camera frames the action and how much it moves."],
	["05", "HUD & Accessibility", "Make important feedback easier to see and easier on the eyes."],
	["06", "Crosshair", "Make it yours. It always opens up as you move and fire, unless you hold it still."],
	["07", "Social", "Choose what appears in chat and how the lobby notifies you."]
]

const SECTIONS := [
	[
		["header", "MOUSE"],
		["range", "look_sens", "Mouse sensitivity", "Turn speed when you're not aiming.", 0.05, 4.0, 0.05, "times"],
		["range", "aim_sens", "ADS sensitivity multiplier", "Mouse speed while aiming, relative to mouse sensitivity.", 0.05, 2.0, 0.05, "times"],
		["toggle", "invert_y", "Invert Y-axis", "Moving the mouse up looks down."],
		["header", "KEYBOARD & MOUSE BINDINGS"]
	],
	[
		["header", "VIEW & SCREEN"],
		["fov", "fov_first", "Field of view", "Sets both perspectives. Fine-tune each one under Camera."],
		["segments", "window_mode", "Display mode", "Default keeps the window Xenia started with.", ["Default", "Windowed", "Borderless", "Fullscreen"]],
		["choice", "resolution", "Resolution", "Applies in Windowed mode. Other modes follow the desktop.", ["Default", "1280x720", "1600x900", "1920x1080", "2560x1440"]],
		["header", "PERFORMANCE"],
		["segments", "quality", "Graphics quality", "Changes shadows, render scale and how far away small details are drawn.", ["Low", "Medium", "High"]],
		["toggle", "vsync", "VSync", "Match the screen's refresh rate to stop tearing."],
		["choice", "fps_cap", "Frame rate limit", "Cap rendering to reduce load and heat.", [0, 30, 60, 120, 144, 165, 240]],
		["toggle", "show_perf", "Show FPS & ping overlay", "A small readout in the top-right corner. Ping appears when you're online."],
		["range", "brightness", "Brightness", "Use the sunset sample to keep shadows visible without washing out highlights.", 0.55, 1.45, 0.05, "percent"]
	],
	[
		["header", "VOLUME"],
		["volume", "master", "Master", "Everything you hear."],
		["volume", "effects", "SFX", "Weapons, movement, vehicles and zombies."],
		["volume", "ui", "UI", "Menu and interface sounds."],
		["volume", "ambient", "Ambient", "Wind, water, rain and other background sound."],
		["volume", "music", "Music", "Car and handheld radios."],
		["link", "Who made the music on the radio", "https://github.com/dpztxzx9nf-lab/xenia/blob/main/radio/CREDITS.md"],
		["header", "DYNAMIC RANGE"],
		["toggle", "night_mix", "Night Mix", "Reduce the gap between loud and quiet sounds."]
	],
	[
		["header", "FRAMING"],
		["segments", "start_first_person", "Starting perspective", "Switch anytime with the binding in Controls.", [false, true], ["Third person", "First person"]],
		["segments", "aim_down_sights", "Aiming from third person", "Down the sights is the same as Auto First-Person ADS in Controls.", [false, true], ["Over the shoulder", "Down the sights"]],
		["range", "fov_first", "First-person field of view", "Higher values show more in first person.", 60.0, 110.0, 1.0, "degrees"],
		["range", "fov_third", "Third-person field of view", "Higher values show more around your character.", 60.0, 110.0, 1.0, "degrees"],
		["segments", "shoulder_left", "Starting shoulder", "Swap during play with the binding in Controls.", [false, true], ["Right", "Left"]],
		["header", "MOTION"],
		["range", "shake", "Camera shake", "Reduce impact and action shake without changing weapon recoil.", 0.0, 1.0, 0.05, "percent"],
		["range", "bob", "Landing motion", "Adjust how much the camera settles after landing.", 0.0, 1.0, 0.05, "percent"]
	],
	[
		["header", "INTERFACE"],
		["range", "hud_scale", "HUD scale", "Scale the gameplay HUD for readability.", 0.8, 1.3, 0.05, "percent"],
		["toggle", "hud_always", "Always show health and ammo", "Off, they appear when you fight, get hurt or switch weapons."],
		["header", "VISUAL COMFORT"],
		["toggle", "high_contrast", "High-contrast HUD", "Strengthen the contrast around important HUD text."],
		["toggle", "reduced_flashes", "Reduced flashes", "Tone down bright flashes and full-screen hit feedback."]
	],
	[
		["presets"],
		["segments", "reticle_shape", "Shape", "", ["Cross", "T", "Circle", "Dot"]],
		["swatches", "reticle_color", "Color", ""],
		["range", "reticle_size", "Overall size", "", 0.6, 1.6, 0.05, "percent"],
		["range", "reticle_length", "Line length", "", 1.0, 20.0, 0.5, "pixels"],
		["range", "reticle_thickness", "Line thickness", "", 1.0, 6.0, 0.5, "pixels"],
		["range", "reticle_gap", "Extra gap", "", 0.0, 12.0, 0.5, "pixels"],
		["range", "reticle_dot", "Center dot", "", 0.0, 8.0, 0.5, "pixels"],
		["range", "reticle_opacity", "Opacity", "", 0.2, 1.0, 0.05, "percent"],
		["toggle", "reticle_outline", "Dark outline", "Keeps it visible on snow and sky."],
		["segments", "reticle_motion", "Movement", "How far it opens when you move, jump and fire. Still never opens.", ["Full", "Subtle", "Still"]],
		["header", "WHEN YOU HIT"],
		["segments", "damage_numbers", "Damage numbers", "Add up shows one growing total on each target.", ["Add up", "Each hit", "Off"]],
		["toggle", "hit_sounds", "Hit sounds", "A click on every hit. Off, you hear only the hit itself."],
		["header", "SHARE"],
		["crosshair_code"]
	],
	[
		["header", "CHAT & NOTIFICATIONS"],
		["toggle", "global_chat", "Show Global Chat", "Show the shared chat tab. Your private Party chat remains available."],
		["toggle", "party_notifications", "Party notifications", "Show lobby notifications for party activity."]
	]
]

const SHARED_CONTROL_ROWS := [
	["header", "AIMING"],
	# The Camera tab's "Aiming from third person" is this same setting.
	["toggle", "aim_down_sights", "Auto First-Person ADS (from 3rd Person)", "Aiming moves to first person. Letting go returns to third."],
	["header", "HOLD OR TOGGLE"],
	["segments", "toggle_aim", "Aim down sights", "", [false, true], ["Hold", "Toggle"]],
	["segments", "toggle_sprint", "Sprint", "", [false, true], ["Hold", "Toggle"]],
	["segments", "toggle_crouch", "Crouch", "", [false, true], ["Hold", "Toggle"]],
]

## What the keybinds card lists: a label, the bindings it follows, and any fixed keys.
const REFERENCE := [
	["Move", ["move_forward", "move_left", "move_back", "move_right"], []],
	["Sprint", ["sprint"], []],
	["Crouch", ["crouch"], []],
	["Jump", ["jump"], []],
	["Interact / Vehicle", ["interact"], []],
	["Reload", ["reload"], []],
	["Next weapon (tap) / all weapons (hold)", [], ["1", "2", "3"]],
	["Full map", [], ["M"]],
	["Chat", [], ["T"]],
	["Menu", [], ["Tab", "Esc"]],
	["Settings in game", [], ["F10"]],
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
const INK := UiKit.PLATE
const SURFACE := Color("281F32")
const ROW := UiKit.CARD
const SOFT := UiKit.LINE
const WELL := UiKit.WELL
const TEXT := UiKit.INK
const MUTED := UiKit.MUTED
const AMBER := UiKit.AMBER
const ACCENT := UiKit.AMBER
const CORAL := Color("F0705E")
const CROSSHAIR := 5
const SOCIAL := 6
const Crosshair := preload("res://scripts/hud/crosshair_style.gd")
const CrosshairPreview := preload("res://scripts/hud/crosshair_preview.gd")
const SPEAKER := '<path d="M2 9h4l6-5v16l-6-5H2Z"/>'
const FOV_RANGE := Vector2(70, 110)
const SCROLL_FADE := 48  # how much of the list softens at an edge with more beyond it

## Set when the settings open over a running game instead of the lobby.
var in_game := false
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
var _crosshair_preview: Control
var _crosshair_code: Label
var _crosshair_wide: Array[Control] = []  # Lines and gap, which a dot does not have.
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
var _reference_card: PanelContainer
var _reference_rows: VBoxContainer
var _reference_binds := -1
var _reference_jump: Button
var _switch_icons: Dictionary = {}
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
	dim.color = Color(UiKit.NIGHT, 0.74)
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
	identity.add_child(_label("XENIA", 14, AMBER, 750))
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
		_style_tab(tab)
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
	_crosshair_preview = CrosshairPreview.new()
	content.add_child(_crosshair_preview)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_TOP_AND_BOTTOM
	_scroll.add_theme_icon_override("scroll_hint_vertical", _scroll_fade())
	_scroll.add_theme_color_override("scroll_hint_vertical_color", INK)
	get_viewport().gui_focus_changed.connect(_clear_scroll_fade)
	var scrollbar := _scroll.get_v_scroll_bar()
	scrollbar.add_theme_stylebox_override("scroll", _surface(WELL, 4, 4))
	scrollbar.add_theme_stylebox_override("grabber", _surface(SOFT, 4, 4))
	scrollbar.add_theme_stylebox_override("grabber_highlight", _surface(AMBER, 4, 4))
	scrollbar.add_theme_stylebox_override("grabber_pressed", _surface(ACCENT, 4, 4))
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 18)
	content.add_child(columns)
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(_scroll)
	_build_reference(columns)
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
	footer.add_child(_button("Reset to defaults", _ask_defaults))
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
		tab.add_theme_constant_override("icon_max_width", 26)
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.accessibility_name = tab.text
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.button_group = group
		_style_tab(tab)
		_input_tabs.add_child(tab)
		_input_tab_buttons.append(tab)


func _input_device_icon(is_pad: bool) -> ImageTexture:
	return _icon('<path d="M7 6h10c3 0 4.300 1.900 4.900 4.600l.9 4.400c.6 3.100-2.600 4.500-4.500 2.500L15.800 15H8.200l-2.500 2.500c-1.900 2-5.100.6-4.500-2.500l.9-4.400C2.700 7.900 4 6 7 6Z"/>' if is_pad \
		else '<path fill-rule="evenodd" d="M4 5h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2ZM5 8v2h2V8Zm4 0v2h2V8Zm4 0v2h2V8Zm4 0v2h2V8ZM5 11.500v2h2v-2Zm4 0v2h2v-2Zm4 0v2h2v-2Zm4 0v2h2v-2ZM8 15v2h8v-2Z"/>')


## Solid at the edge of the list, clear further in. The scroll area flips it for the bottom.
func _scroll_fade() -> Texture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	var fade := GradientTexture2D.new()
	fade.gradient = ramp
	fade.width = 4
	fade.height = SCROLL_FADE
	fade.fill_to = Vector2(0, 1)
	return fade


## Moving to a row with the keyboard or a controller brings all of it out of the faded edge.
func _clear_scroll_fade(focus: Control) -> void:
	# A click must not slide the row out from under the pointer.
	if not visible or not _rows.is_ancestor_of(focus) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	var row: Node = focus
	while row.get_parent() != _rows:
		row = row.get_parent()
	var top: float = row.position.y - SCROLL_FADE
	var bottom: float = row.position.y + row.size.y + SCROLL_FADE
	_scroll.scroll_vertical = roundi(clampf(_scroll.scroll_vertical, bottom - _scroll.size.y, top))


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
	if _section == SOCIAL and DevMode.can_show():
		rows = rows.duplicate()
		rows.append(["header", "DEVELOPER"])
		rows.append(["toggle", "dev_mode", "Dev Mode", "Unlock every weapon, ammo, armor, shield and skin for testing. Off returns to the starter kit and anything you have looted."])
		rows.append(["choice", "dev_weather", "Weather", "With Dev Mode on, hold the open world's weather. Only this game sees it. Auto follows the world clock.", DevMode.weather_choices()])
		rows.append(["choice", "dev_season", "Season", "With Dev Mode on, hold a season in the open world. Only this game sees it. Auto follows the calendar.", DevMode.season_choices()])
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
	_crosshair_code = null
	_crosshair_wide.clear()
	_crosshair_preview.visible = index == CROSSHAIR
	_stick_plots.clear()
	_stick_readings.clear()
	_pad_status = null
	_first_bind_button = null
	_binding_header = null
	_bind_jump_button = _reference_jump
	_binding_buttons.clear()
	_resolution_control = null
	_reference_card.visible = index == 0 and not _is_controller_tab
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
			"segments":
				_add_segments(row)
			"volume":
				_add_volume(row)
			"fov":
				_add_fov(row)
			"sticks":
				_build_stick_test()
			"presets":
				_add_crosshair_presets()
			"swatches":
				_add_swatches(row)
			"crosshair_code":
				_add_crosshair_code()
			"link":
				var link := _button(row[1], OS.shell_open.bind(row[2]))
				link.alignment = HORIZONTAL_ALIGNMENT_LEFT
				_rows.add_child(link)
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
	_scroll.scroll_vertical = 0
	_refresh()


func _add_section_header(text: String) -> void:
	var label := _label(text, 14, AMBER, 750)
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
	elif key in ["reticle_length", "reticle_thickness", "reticle_gap"]:
		_crosshair_wide.append(row)
	var limits: Vector2 = _prefs.LIMITS.get(key, Vector2(spec[4], spec[5]))
	var slider := _slider(row, limits, spec[6], float(_draft[key]), spec[2])
	var reading := _reading(row, _unit(slider.value, spec[7]))
	slider.value_changed.connect(func(value: float) -> void:
		reading.text = _unit(value, spec[7])
		_set_value(key, value)
	)


func _slider(row: HBoxContainer, limits: Vector2, step: float, value: float, title: String) -> HSlider:
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 232
	_style_slider(slider)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = limits.x
	slider.max_value = limits.y
	slider.step = step
	slider.set_value_no_signal(value)
	slider.accessibility_name = title
	row.add_child(slider)
	return slider


func _reading(row: HBoxContainer, text: String) -> Label:
	var reading := _label(text, 18, AMBER, 750)
	reading.custom_minimum_size.x = 58
	reading.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(reading)
	return reading


## One slider for both perspectives. If they were tuned apart, both values are shown until it moves.
func _add_fov(spec: Array) -> void:
	var row := _row(spec[2], spec[3])
	var slider := _slider(row, FOV_RANGE, 1.0, float(_draft["fov_first"]), spec[2])
	var reading := _reading(row, _unit(_draft["fov_first"], "degrees"))
	if not is_equal_approx(_draft["fov_first"], _draft["fov_third"]):
		reading.text += " / " + _unit(_draft["fov_third"], "degrees")
	slider.value_changed.connect(func(value: float) -> void:
		reading.text = _unit(value, "degrees")
		_draft["fov_third"] = value
		_set_value("fov_first", value)
	)
	if in_game:
		# See the view change while dragging.
		slider.drag_started.connect(func() -> void: _shell.modulate.a = 0.4)
		slider.drag_ended.connect(func(_moved: bool) -> void: _shell.modulate.a = 1.0)


func _add_volume(spec: Array) -> void:
	var key: String = spec[1]
	var mute_key := "mute_" + key
	var row := _row(spec[2], spec[3])
	var slider := _slider(row, _prefs.LIMITS[key], 0.05, float(_draft[key]), spec[2] + " volume")
	var reading := _reading(row, "")
	var mute := _button("", Callable())
	mute.toggle_mode = true
	mute.custom_minimum_size = Vector2(112, 40)
	mute.accessibility_name = "Mute " + spec[2]
	mute.add_theme_stylebox_override("pressed", _surface(CORAL, 8, 12))
	mute.add_theme_stylebox_override("hover_pressed", _surface(CORAL.lightened(0.12), 8, 12))
	for state in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		mute.add_theme_color_override(state, WELL)
	mute.add_theme_constant_override("icon_max_width", 20)
	row.add_child(mute)
	var show_state := func() -> void:
		var muted := bool(_draft[mute_key])
		mute.set_pressed_no_signal(muted)
		mute.text = "Muted" if muted else "Mute"
		mute.icon = _speaker_icon(muted)
		reading.text = _unit(float(_draft[key]), "percent")
		reading.add_theme_color_override("font_color", MUTED if muted else AMBER)
		slider.modulate.a = 0.45 if muted else 1.0
	show_state.call()
	mute.toggled.connect(func(muted: bool) -> void:
		_set_value(mute_key, muted)
		show_state.call()
	)
	slider.value_changed.connect(func(value: float) -> void:
		# Moving a muted slider means the player wants to hear it.
		_draft[mute_key] = false
		_set_value(key, value)
		show_state.call()
	)


## A row of joined choices. The selected one is teal.
func _add_segments(spec: Array) -> void:
	var key: String = spec[1]
	var choices: Array = spec[4]
	var titles: Array = spec[5] if spec.size() > 5 else choices
	var row := _row(spec[2], spec[3])
	var tray := PanelContainer.new()
	tray.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tray.add_theme_stylebox_override("panel", _surface(WELL, 9, 3))
	row.add_child(tray)
	var bar := HBoxContainer.new()
	bar.set_meta(&"segments", true)
	bar.add_theme_constant_override("separation", 3)
	tray.add_child(bar)
	var group := ButtonGroup.new()
	for index in choices.size():
		var segment := _button(str(titles[index]), Callable())
		_style_tab(segment, Color.TRANSPARENT, 7)
		segment.toggle_mode = true
		segment.button_group = group
		segment.custom_minimum_size = Vector2(94, 36)
		segment.accessibility_name = "%s: %s" % [spec[2], titles[index]]
		segment.set_pressed_no_signal(_draft[key] == choices[index])
		bar.add_child(segment)
		segment.toggled.connect(func(on: bool) -> void:
			if on:
				_set_value(key, choices[index])
		)


func _unit(value: float, unit: String) -> String:
	if unit == "times":
		return "%.2f%s" % [value, String.chr(215)]
	if unit == "pixels":
		return "Off" if value <= 0.0 else String.num(value, 1).trim_suffix(".0")
	if unit == "degrees":
		return "%d%s" % [roundi(value), String.chr(176)]
	return "%d%%" % roundi(value * 100.0)


func _add_crosshair_presets() -> void:
	var row := _row("Start from", "")
	var bar := HBoxContainer.new()
	bar.set_meta(&"segments", true)
	bar.add_theme_constant_override("separation", 6)
	row.add_child(bar)
	var chosen: String = Crosshair.preset_of(Crosshair.of(_draft))
	var group := ButtonGroup.new()
	group.allow_unpress = true
	for named: String in Crosshair.PRESETS:
		var button := _button(named, Callable())
		_style_tab(button, WELL, 7)
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(84, 36)
		button.accessibility_name = "Crosshair: " + named
		button.set_pressed_no_signal(named == chosen)
		bar.add_child(button)
		button.toggled.connect(func(on: bool) -> void:
			if on:
				_take_crosshair(Crosshair.PRESETS[named])
		)


## The changed rows are built again, with the list and the focus where they were.
func _take_crosshair(style: Dictionary) -> void:
	for key: String in style:
		_draft[Crosshair.KEYS[key]] = style[key]
	# Settings brings anything out of range back in.
	_prefs.preview_live(_draft)
	for key: String in Crosshair.KEYS.values():
		_draft[key] = _prefs.get_value(key)
	var focus := get_viewport().gui_get_focus_owner()
	var named: String = focus.accessibility_name if focus and _rows.is_ancestor_of(focus) else ""
	var down := _scroll.scroll_vertical
	_switch_section.call_deferred(CROSSHAIR)
	(func() -> void:
		var stops: Array[Control] = []
		_focus_candidates(_rows, stops)
		for stop in stops:
			if named != "" and stop.accessibility_name == named:
				stop.grab_focus()
		_scroll.set_deferred(&"scroll_vertical", down)
	).call_deferred()


func _add_swatches(spec: Array) -> void:
	var key: String = spec[1]
	var row := _row(spec[2], spec[3])
	var bar := HBoxContainer.new()
	bar.set_meta(&"segments", true)
	bar.add_theme_constant_override("separation", 6)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var group := ButtonGroup.new()
	group.allow_unpress = true
	for named: String in Crosshair.COLORS:
		var swatch := Button.new()
		swatch.toggle_mode = true
		swatch.button_group = group
		swatch.custom_minimum_size = Vector2(34, 34)
		swatch.accessibility_name = "Crosshair color: " + named
		swatch.tooltip_text = named
		var tint: Color = Crosshair.COLORS[named]
		for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var ring: Color = AMBER if state == "focus" else (TEXT if "pressed" in state else Color.TRANSPARENT)
			var box := _control_surface(Color.TRANSPARENT if state == "focus" else tint, ring, 17, 0)
			if state != "focus" and ring.a > 0.0:
				# A dark ring inside the light one, so it shows around white too.
				box.border_color = WELL
				box.set_border_width_all(4)
				box.shadow_color = TEXT
				box.shadow_size = 2
			swatch.add_theme_stylebox_override(state, box)
		swatch.set_pressed_no_signal(_draft[key] == named)
		bar.add_child(swatch)
		swatch.toggled.connect(func(on: bool) -> void:
			if on:
				_set_value(key, named)
		)
	var hue := _slider(row, Vector2(0.0, 359.0), 3.0, Crosshair.color_of(_draft[key]).h * 360.0, "Any other crosshair color")
	hue.custom_minimum_size.x = 170
	var rainbow := StyleBoxTexture.new()
	rainbow.texture = _hues()
	rainbow.content_margin_top = 5
	rainbow.content_margin_bottom = 5
	hue.add_theme_stylebox_override("slider", rainbow)
	hue.add_theme_stylebox_override("grabber_area", StyleBoxEmpty.new())
	hue.add_theme_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	hue.value_changed.connect(func(value: float) -> void:
		for swatch: Button in bar.get_children():
			swatch.set_pressed_no_signal(false)
		_set_value(key, "#" + Color.from_hsv(value / 360.0, 0.75, 1.0).to_html(false).to_upper())
	)


func _hues() -> Texture2D:
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array(range(7).map(func(i: int) -> float: return i / 6.0))
	ramp.colors = PackedColorArray(range(7).map(func(i: int) -> Color: return Color.from_hsv(fmod(i / 6.0, 1.0), 0.75, 1.0)))
	var strip := GradientTexture2D.new()
	strip.gradient = ramp
	strip.width = 128
	strip.height = 4
	return strip


## Codes go through the clipboard, so a controller and the game underneath need no typing.
func _add_crosshair_code() -> void:
	var row := _row("Crosshair code", "Send it to a friend, or paste one of theirs.")
	_crosshair_code = _label("", 16, AMBER, 600)
	_crosshair_code.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_crosshair_code)
	var copy := _button("Copy", func() -> void:
		DisplayServer.clipboard_set(_crosshair_code.text)
		_status.text = "Code copied."
	)
	copy.accessibility_name = "Copy crosshair code"
	row.add_child(copy)
	var paste := _button("Paste", _paste_crosshair)
	paste.accessibility_name = "Paste crosshair code"
	row.add_child(paste)


func _paste_crosshair() -> void:
	var style: Dictionary = Crosshair.from_code(DisplayServer.clipboard_get())
	if style.is_empty():
		_status.text = "No crosshair code on the clipboard. They start with %s." % Crosshair.MARK
		_status.add_theme_color_override("font_color", CORAL)
		return
	_take_crosshair(style)
	(func() -> void: _status.text = "Crosshair pasted. Apply to keep it.").call_deferred()


func _add_toggle(spec: Array) -> void:
	var key: String = spec[1]
	var row := _row(spec[2], spec[3])
	var toggle := CheckButton.new()
	_style_button(toggle, false)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		toggle.add_theme_stylebox_override(state, _surface(Color.TRANSPARENT, 8, 6))
	toggle.add_theme_icon_override("unchecked", _switch_icon(false))
	toggle.add_theme_icon_override("checked", _switch_icon(true))
	toggle.add_theme_constant_override("h_separation", 12)
	toggle.custom_minimum_size.x = 116
	toggle.accessibility_name = spec[2]
	toggle.set_pressed_no_signal(bool(_draft[key]))
	toggle.text = "On" if toggle.button_pressed else "Off"
	row.add_child(toggle)
	toggle.toggled.connect(func(enabled: bool) -> void:
		toggle.text = "On" if enabled else "Off"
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
	popup.add_theme_stylebox_override("panel", _surface(WELL, 9, 10))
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
	_prefs.preview_live(_draft)
	_refresh()


func _refresh() -> void:
	var dirty: bool = _draft != _prefs.values
	_apply.disabled = not dirty
	_discard_button.disabled = not dirty
	if is_instance_valid(_resolution_control):
		_resolution_control.disabled = _draft["window_mode"] != "Windowed"
	if _reference_binds != _draft["binds"].hash():
		_fill_reference()
	_status.text = "Previewing unsaved changes" if dirty else "All changes saved on this PC"
	_status.add_theme_color_override("font_color", AMBER if dirty else MUTED)
	for swatch in _preview_colors:
		var base: Color = swatch.get_meta("sample")
		var gamma := 1.0 / float(_draft["brightness"])
		swatch.color = Color(pow(base.r, gamma), pow(base.g, gamma), pow(base.b, gamma))
	if _section == CROSSHAIR:
		var style := Crosshair.of(_draft)
		_crosshair_preview.style = style
		_crosshair_preview.numbers = _draft["damage_numbers"]
		if is_instance_valid(_crosshair_code):
			_crosshair_code.text = Crosshair.code_of(style)
		for row in _crosshair_wide:
			row.modulate.a = 0.4 if style["shape"] == "Dot" else 1.0


func _reset_section() -> void:
	_cancel_capture()
	for row: Array in _visible_rows():
		if row.size() > 2 and row[0] != "header":
			var keys: Array = [row[1]]
			if row[0] == "volume":
				keys.append("mute_" + row[1])
			elif row[0] == "fov":
				keys.append("fov_third")
			for key: String in keys:
				_draft[key] = _prefs.defaults[key]
	if _section == 0:
		var bindings_key := "pad_binds" if _is_controller_tab else "binds"
		var base_bindings: Dictionary = _prefs.defaults[bindings_key]
		_draft[bindings_key] = base_bindings.duplicate(true)
	_prefs.preview_live(_draft)
	_switch_section(_section)
	_status.text = "Section reset to defaults. Apply to save."
	_reset.grab_focus()


func _ask_defaults() -> void:
	_cancel_capture()
	_show_dialog("defaults", "Reset everything to defaults?", "This restores every setting in every tab, including your key and controller bindings, and saves right away.", "Cancel", "Reset to defaults")


func _restore_defaults() -> void:
	var saved: bool = _prefs.restore_defaults()
	_draft = _prefs.values.duplicate(true)
	_switch_section(_section)
	_status.text = "Everything is back to defaults and saved." if saved else "Could not save the defaults. Your previous settings are still in effect."
	_status.add_theme_color_override("font_color", AMBER if saved else CORAL)
	_play_ui()
	_back.grab_focus()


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
		_prefs.preview_live(_draft)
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
	elif kind == "defaults":
		_restore_defaults()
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
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back") or (in_game and _is_f10(event)):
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
		return
	if in_game and _is_game_input(event):
		get_viewport().set_input_as_handled()


func _is_f10(event: InputEvent) -> bool:
	return event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F10


## Keys and buttons that menus do not use would otherwise reach the game underneath.
func _is_game_input(event: InputEvent) -> bool:
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return false
	for action in ["ui_accept", "ui_left", "ui_right", "ui_up", "ui_down", "ui_home", "ui_end"]:
		if event.is_action(action):
			return false
	return true


func _exit_tree() -> void:
	# The match can end with the settings still open. Unsaved previews end with it.
	if in_game and visible and _prefs and _draft != _prefs.values:
		_prefs.restore()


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
		["View", "Open-world map."],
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
			var rows := _row_stops()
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
			var rows := _row_stops()
			if not rows.is_empty():
				rows[0].grab_focus()
		else:
			_rail[_section].grab_focus()
		return true
	if _rows.is_ancestor_of(focus):
		var segments: bool = focus.get_parent().has_meta(&"segments")
		var beside := focus.get_index() + direction
		if horizontal and focus is HSlider:
			focus.value += direction * focus.step
		elif horizontal and segments and beside >= 0 and beside < focus.get_parent().get_child_count():
			var next: Button = focus.get_parent().get_child(beside)
			next.grab_focus()
			next.button_pressed = true
		elif horizontal and direction < 0:
			_rail[_section].grab_focus()
		elif not horizontal:
			var rows := _row_stops()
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
			var rows := _row_stops()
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


## Where the D-pad stops in the rows. Joined choices count as one stop, on the selected one.
func _row_stops() -> Array[Control]:
	var all: Array[Control] = []
	_focus_candidates(_rows, all)
	return all.filter(func(stop: Control) -> bool:
		if not stop.get_parent().has_meta(&"segments") or stop.button_pressed:
			return true
		# None of them may be the chosen one, as with a crosshair of the player's own making.
		var bar := stop.get_parent().get_children()
		return stop == bar[0] and not bar.any(func(other: Control) -> bool: return other is BaseButton and other.button_pressed))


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
	if border.a > 0.0:
		style.border_color = border
		style.set_border_width_all(2)
	return style


func _divider() -> HSeparator:
	var node := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = SOFT
	line.thickness = 1
	node.add_theme_stylebox_override("separator", line)
	return node


func _category_icon(index: int) -> Texture2D:
	var shapes := [
		'<path d="M7 6h10c3 0 4.300 1.900 4.900 4.600l.9 4.400c.6 3.100-2.600 4.500-4.500 2.500L15.800 15H8.200l-2.500 2.500c-1.900 2-5.100.6-4.500-2.500l.9-4.400C2.700 7.900 4 6 7 6Z"/>',
		'<path d="M4 3h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2h-6v2h3v2H7v-2h3v-2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2Z"/>',
		SPEAKER + '<path d="M16 7c3 2 3 8 0 10Zm3-3c5.500 3.500 5.500 12.500 0 16v-3c3-2.500 3-7.500 0-10Z"/>',
		'<path d="M4 6h10a2 2 0 0 1 2 2v2l6-4v12l-6-4v2a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2Z"/>',
		'<circle cx="12" cy="4.500" r="2.500"/><path d="M4 8l6 1.200h4L20 8v2.500l-5 1.200V15l2 6.500h-2.700L12 16.500 9.700 21.500H7L9 15v-3.300L4 10.500Z"/>',
		'<path d="M11 2h2v7h-2ZM11 15h2v7h-2ZM2 11h7v2H2ZM15 11h7v2h-7ZM11 11h2v2h-2Z"/>',
		'<path d="M4 4h16a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-9l-5 4.500V17H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Z"/>']
	return _icon(shapes[index])


func _speaker_icon(muted: bool) -> Texture2D:
	return _icon(SPEAKER + ('<path d="M15 9l1.500-1.500L19 10l2.500-2.500L23 9l-2.500 2.500L23 14l-1.500 1.500L19 13l-2.500 2.500L15 14l2.500-2.500Z"/>' if muted \
		else '<path d="M15.500 7.500c3.500 2 3.500 7 0 9Z"/>'))


## Flat white shapes; each button tints its icon to match its text.
func _icon(shapes: String) -> Texture2D:
	return _svg('<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="#FFFFFF">%s</g></svg>' % shapes)


func _switch_icon(on: bool) -> Texture2D:
	if not _switch_icons.has(on):
		_switch_icons[on] = _svg('<svg xmlns="http://www.w3.org/2000/svg" width="48" height="26"><rect width="48" height="26" rx="13" fill="#%s"/><circle cx="%d" cy="13" r="9" fill="#FFF3E6"/></svg>' % [(AMBER if on else SOFT).to_html(false), 35 if on else 13], 1.0)
	return _switch_icons[on]


func _svg(source: String, scale_by := 2.0) -> Texture2D:
	var img := Image.new()
	if img.load_svg_from_string(source, scale_by) != OK:
		return null
	return ImageTexture.create_from_image(img)


func _slider_icon(color: Color) -> Texture2D:
	return _svg('<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20"><circle cx="10" cy="10" r="9" fill="#%s"/></svg>' % color.to_html(false), 1.0)


func _style_slider(slider: HSlider) -> void:
	var track := _surface(WELL, 4, 0)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = ACCENT
	var highlight := fill.duplicate() as StyleBoxFlat
	highlight.bg_color = AMBER.lightened(0.2)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", fill)
	slider.add_theme_stylebox_override("grabber_area_highlight", highlight)
	slider.add_theme_icon_override("grabber", _slider_icon(TEXT))
	slider.add_theme_icon_override("grabber_highlight", _slider_icon(Color.WHITE))
	slider.add_theme_icon_override("grabber_disabled", _slider_icon(SOFT))
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _style_keycap(button: Button, capturing: bool) -> void:
	var fill := Color("5A4634") if capturing else WELL
	button.add_theme_stylebox_override("normal", _control_surface(fill, AMBER if capturing else Color.TRANSPARENT, 7, 10))
	button.add_theme_stylebox_override("hover", _surface(SOFT, 7, 10))
	button.add_theme_stylebox_override("pressed", _surface(Color("5A4634"), 7, 10))
	button.custom_minimum_size.y = 37
	button.add_theme_color_override("font_color", AMBER if capturing else TEXT)


func _style_button(button: BaseButton, primary: bool) -> void:
	button.custom_minimum_size.y = 44
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font(650))
	button.add_theme_font_size_override("font_size", 17)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, INK if primary else TEXT)
	button.add_theme_color_override("font_disabled_color", UiKit.FAINT)
	button.add_theme_stylebox_override("normal", _button_surface(ACCENT if primary else SOFT.darkened(0.12), 8, 13))
	button.add_theme_stylebox_override("hover", _button_surface(AMBER.lightened(0.2) if primary else SOFT.lightened(0.1), 8, 13))
	button.add_theme_stylebox_override("pressed", _button_surface(ACCENT.darkened(0.1) if primary else SOFT.darkened(0.3), 8, 13))
	button.add_theme_stylebox_override("disabled", _button_surface(SURFACE, 8, 13))
	var focus := _surface(Color.TRANSPARENT, 9, 0)
	focus.draw_center = false
	focus.border_color = UiKit.INK
	focus.set_border_width_all(2)
	focus.set_expand_margin_all(2)
	button.add_theme_stylebox_override("focus", focus)


## Tabs and joined choices: amber with dark text when selected.
func _style_tab(button: Button, rest := SURFACE, radius := 9) -> void:
	button.add_theme_stylebox_override("normal", _button_surface(rest, radius, 14))
	button.add_theme_stylebox_override("hover", _button_surface(SOFT, radius, 14))
	button.add_theme_stylebox_override("pressed", _button_surface(AMBER, radius, 14))
	button.add_theme_stylebox_override("hover_pressed", _button_surface(AMBER.lightened(0.15), radius, 14))
	for state in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		button.add_theme_color_override(state, WELL)
	button.add_theme_color_override("icon_normal_color", ACCENT)


func _build_reference(columns: HBoxContainer) -> void:
	_reference_card = PanelContainer.new()
	_reference_card.custom_minimum_size.x = 322
	_reference_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_reference_card.add_theme_stylebox_override("panel", _surface(SURFACE, 12, 16))
	columns.add_child(_reference_card)
	_reference_rows = VBoxContainer.new()
	_reference_rows.add_theme_constant_override("separation", 4)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	_reference_card.add_child(stack)
	stack.add_child(_reference_rows)
	_reference_jump = _button("Edit bindings", _jump_to_bindings)
	stack.add_child(_reference_jump)


## Follows the player's own bindings, so the card is never out of date.
func _fill_reference() -> void:
	_reference_binds = _draft["binds"].hash()
	for child in _reference_rows.get_children():
		_reference_rows.remove_child(child)
		child.queue_free()
	_reference_rows.add_child(_label("KEYBINDS", 14, AMBER, 750))
	for entry: Array in REFERENCE:
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 30
		row.add_theme_constant_override("separation", 5)
		_reference_rows.add_child(row)
		var title := _label(entry[0], 16, TEXT, 600)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(title)
		var keys: Array = entry[2].duplicate()
		for action: String in entry[1]:
			for key in String(_prefs.binding_label(action, _draft)).split(" / ", false):
				if key not in keys:
					keys.append(key)
		for key: String in keys:
			var cap := _label(key, 15, AMBER, 700)
			cap.custom_minimum_size.x = 32
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var skin := _surface(WELL, 6, 3)
			skin.content_margin_left = 9
			skin.content_margin_right = 9
			cap.add_theme_stylebox_override("normal", skin)
			cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(cap)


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


## Buttons keep their side padding but sit lower than a panel would.
func _button_surface(color: Color, radius: int, inset: int) -> StyleBoxFlat:
	var style := _surface(color, radius, inset)
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style

