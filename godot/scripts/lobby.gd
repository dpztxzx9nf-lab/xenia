extends Node

var _notice: Label
var _notice_box: PanelContainer
var _settings_menu: Control
var _settings_btn: Button
var _play_btn: Button
var _private_btn: Button
var _notice_back: Button
var _online_copy: Button
var _world: Node3D
var _body: Node3D
var _preview_camera: Camera3D
var _preview_fill: OmniLight3D
var _preview_hit: Control
var _preview_hover := false
var _preview_pressed := false
var _preview_drag := false
var _preview_pointer_delta := Vector2.ZERO
var _preview_yaw := deg_to_rad(200.0)
var _customize_box: PanelContainer
var _loadout := preload("res://scripts/loadout_preview.gd").new()
var _loadout_button: Button
var _body_btns: Array[Button] = []
var _shirt_btns: Array[Button] = []
var _pants_btns: Array[Button] = []

var _online_box: PanelContainer
var _online_status: Label
var _online_busy := false
var _private_box: PanelContainer
var _private_code: LineEdit
var _private_status: Label
var _private_host: Button
var _private_join: Button
var _private_solo: Button
var _private_pending_host := false
var _private_from_local_games := false

var _root: Control
var _signin_box: PanelContainer
var _signin_dim: ColorRect
var _signin_title: Label
var _signin_hint: Label
var _signin_input: LineEdit
var _signin_go: Button
var _signin_again: Button
var _signin_back: Button
var _signin_status: Label
var _signin_step := "email"  # email, code, name
var _signin_email := ""
var _signin_code := ""
var _account_label: Label
var _party_panel: Control
var _invite_btn: Button
var _chat_btn: Button
var _invite_caption: Label
var _profile_btn: Button
var _profile_box: PanelContainer
var _profile_dismiss: Control
var _profile_name: Label
var _profile_done: Button
var _profile_summary: VBoxContainer
var _profile_message: Label
var _rename_btn: Button
var _rename_box: VBoxContainer
var _rename_input: LineEdit
var _rename_message: Label
var _rename_save: Button
var _rename_cancel: Button
var _signout_btn: Button
var _profile_busy := false
var _signin_skip := false  # builder checks that drive the lobby from the command line

const PREVIEW_LIGHT_LAYER := 1 << 19
const PREVIEW_TOP := 1.82
const PREVIEW_DRAG_SPEED := 0.012
const PREVIEW_DRAG_THRESHOLD := 6.0
const PREVIEW_LIGHT_IDLE := 0.35
const PREVIEW_LIGHT_HOVER := 1.25

const INVITE_LINK := "https://dl.thinkcore.io/xenia/"

const SHIRT_CHOICES := [Color("1AA6B8"), Color("F56B1A"), Color("E11851"), Color("F7B317"), Color("3DDC84")]
const PANTS_CHOICES := [Color("2A1C2D"), Color("1C2A44"), Color("3A2418"), Color("243028")]


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for arg in OS.get_cmdline_user_args():
		if arg == "--no-signin" or arg.begins_with("--online-") or arg.begins_with("--private-") or arg.begins_with("--shot-dir="):
			_signin_skip = true
	_build_world()
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if _settings_menu and _settings_menu.visible:
		return
	if _signin_box and _signin_box.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
		if _can_open_chat():
			_on_chat()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_camera_view") and not event.is_echo() and _controller_focus_scope() == _root:
		Boot.toggle_camera_perspective()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("swap_camera_shoulder") and not event.is_echo() and _controller_focus_scope() == _root:
		Boot.toggle_camera_shoulder()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		_handle_lobby_back(event is InputEventKey)


func _handle_lobby_back(allow_quit: bool) -> void:
	if _private_box and _private_box.visible:
		_close_private()
	elif _online_box and _online_box.visible:
		_close_online()
	elif _loadout.visible:
		_loadout.hide()
	elif _customize_box and _customize_box.visible:
		_close_customize()
	elif _notice_box.visible:
		_hide_notice()
	elif allow_quit:
		get_tree().quit()


func _build_world() -> void:
	var world_root := Node3D.new()
	world_root.name = "World"
	add_child(world_root)
	_world = world_root

	var look := Node3D.new()
	look.set_script(load("res://scripts/world_look.gd"))
	world_root.add_child(look)

	_show_body(world_root)

	_preview_camera = Camera3D.new()
	_preview_camera.fov = 50.0
	_preview_camera.current = true
	_preview_camera.position = Vector3(0.86, 1.28, 3.30)
	world_root.add_child(_preview_camera)
	_preview_camera.look_at(Vector3(0.86, 1.02, 0.0), Vector3.UP)

	# A separate soft light brightens just the character, not the sunset or ground.
	_preview_fill = OmniLight3D.new()
	_preview_fill.position = Vector3(0.85, 2.0, 2.0)
	_preview_fill.light_color = Color("EEE8FF")
	_preview_fill.omni_range = 5.0
	_preview_fill.light_cull_mask = PREVIEW_LIGHT_LAYER
	_preview_fill.light_energy = PREVIEW_LIGHT_IDLE
	world_root.add_child(_preview_fill)


func _build_character_preview(root: Control) -> void:
	_preview_hit = Control.new()
	_preview_hit.name = "CharacterCustomize"
	_preview_hit.accessibility_name = "Customize character"
	_preview_hit.focus_mode = Control.FOCUS_ALL
	_preview_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_preview_hit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_preview_hit.mouse_entered.connect(func() -> void: _preview_hover = true)
	_preview_hit.mouse_exited.connect(func() -> void: _preview_hover = false)
	_preview_hit.gui_input.connect(_on_character_input)
	root.add_child(_preview_hit)

	_account_label = Label.new()
	_account_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_account_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_account_label.add_theme_font_size_override("font_size", 26)
	_account_label.add_theme_color_override("font_color", Color.WHITE)
	_account_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.08, 0.9))
	_account_label.add_theme_constant_override("shadow_offset_y", 2)
	_account_label.hide()
	root.add_child(_account_label)


func _on_character_input(event: InputEvent) -> void:
	if _controller_focus_scope() not in [_root, _customize_box]:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_preview_pressed = true
		_preview_pointer_delta = Vector2.ZERO
		_preview_hit.accept_event()
	elif event.is_action_pressed("ui_accept") and not event.is_echo() and _preview_hit.has_focus():
		_preview_hit.accept_event()
		if not _customize_box.visible:
			_open_customize()


func _input(event: InputEvent) -> void:
	if _settings_menu and _settings_menu.visible:
		return
	var back := event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")
	if _party_panel and _party_panel.visible and back:
		_party_panel.dismiss()
		get_viewport().set_input_as_handled()
		return
	if _profile_box and _profile_box.visible and back:
		if _rename_box.visible:
			_cancel_rename()
		else:
			_close_profile()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and _play_btn:
		if back:
			get_viewport().set_input_as_handled()
			if not _signin_box.visible:
				_handle_lobby_back(false)
			return
		if _move_controller_focus(event):
			get_viewport().set_input_as_handled()
			return
	if not _preview_pressed:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		var activate := not _preview_drag and _preview_hit.get_global_rect().has_point(event.position) \
				and _controller_focus_scope() == _root
		_end_preview_drag()
		get_viewport().set_input_as_handled()
		if activate:
			_open_customize()
	elif event is InputEventMouseMotion:
		_preview_pointer_delta += event.relative
		if not _preview_drag and _preview_pointer_delta.length_squared() >= PREVIEW_DRAG_THRESHOLD * PREVIEW_DRAG_THRESHOLD:
			_preview_drag = true
			_preview_hit.mouse_default_cursor_shape = Control.CURSOR_MOVE
		if _preview_drag:
			_preview_yaw = wrapf(_preview_yaw + event.relative.x * PREVIEW_DRAG_SPEED, -PI, PI)
		get_viewport().set_input_as_handled()


# Keep gamepad focus inside the active sheet. LineEdit otherwise consumes
# directional events as caret movement, which makes the buttons below unreachable.
func _move_controller_focus(event: InputEvent) -> bool:
	var direction := -1
	if event.is_action_pressed("ui_left"):
		direction = SIDE_LEFT
	elif event.is_action_pressed("ui_up"):
		direction = SIDE_TOP
	elif event.is_action_pressed("ui_right"):
		direction = SIDE_RIGHT
	elif event.is_action_pressed("ui_down"):
		direction = SIDE_BOTTOM
	var scope := _controller_focus_scope()
	var focused := get_viewport().gui_get_focus_owner()
	if not is_instance_valid(focused) or not scope.is_ancestor_of(focused):
		var entry := _play_btn if scope == _root else _first_controller_focus(scope)
		if entry and entry.is_visible_in_tree():
			entry.grab_focus()
		return direction >= 0 or event.is_action_pressed("ui_accept")
	if direction < 0:
		return false
	var next := focused.find_valid_focus_neighbor(direction)
	if next and next != focused and scope.is_ancestor_of(next):
		_grab_direction_focus(next, scope)
	elif scope != _root:
		var controls := _controller_focusables(scope)
		var index := controls.find(focused)
		var step := 1 if direction in [SIDE_RIGHT, SIDE_BOTTOM] else -1
		var fallback := index + step
		if index >= 0 and fallback >= 0 and fallback < controls.size():
			_grab_direction_focus(controls[fallback], scope)
	return true


func _grab_direction_focus(control: Control, scope: Control) -> void:
	control.grab_focus()
	var node := control.get_parent()
	while node != null and node != scope:
		if node is ScrollContainer:
			node.ensure_control_visible(control)
		node = node.get_parent()


func _controller_focus_scope() -> Control:
	for panel: Control in [_signin_box, _party_panel, _profile_box, _notice_box, _private_box, _online_box, _loadout, _customize_box]:
		if is_instance_valid(panel) and panel.visible:
			return panel
	return _root


func _controller_focusables(scope: Control) -> Array[Control]:
	var controls: Array[Control] = []
	for child: Control in scope.find_children("*", "Control", true, false):
		if child.focus_mode == Control.FOCUS_ALL and child.is_visible_in_tree() and (not child is BaseButton or not child.disabled):
			controls.append(child)
	return controls


func _first_controller_focus(scope: Control) -> Control:
	var controls := _controller_focusables(scope)
	return controls[0] if not controls.is_empty() else null


func _end_preview_drag() -> void:
	_preview_pressed = false
	_preview_drag = false
	_preview_pointer_delta = Vector2.ZERO
	_preview_hit.mouse_default_cursor_shape = Control.CURSOR_DRAG if _customize_box.visible else Control.CURSOR_POINTING_HAND


func _process(delta: float) -> void:
	if not is_instance_valid(_body) or not is_instance_valid(_preview_hit):
		return
	var clear_view := not (_signin_box.visible or _private_box.visible or _online_box.visible
			or _notice_box.visible or _loadout.visible or (_settings_menu != null and _settings_menu.visible))
	_profile_btn.visible = clear_view and Account.signed_in and not _signin_skip
	if not _profile_btn.visible and _profile_box.visible and not _profile_busy:
		_close_profile(false)
	_party_panel.active = _profile_btn.visible
	_chat_btn.visible = _party_panel.active and not _customize_box.visible and not _profile_box.visible
	var preview_interactive := clear_view and not _profile_box.visible and not _party_panel.visible
	if _preview_hit.visible != preview_interactive:
		_preview_hit.visible = preview_interactive
		_preview_hover = false
		_end_preview_drag()
	if _preview_pressed and not get_window().has_focus():
		_end_preview_drag()
	_body.rotation.y = lerp_angle(_body.rotation.y, _preview_yaw, 1.0 - exp(-24.0 * delta))

	var foot := _preview_camera.unproject_position(_body.global_position)
	var head := _preview_camera.unproject_position(_body.global_position + Vector3.UP * PREVIEW_TOP)
	var shoulder := _preview_camera.unproject_position(_body.global_position + Vector3(0.38, 1.30, 0.0))
	var half_width := absf(shoulder.x - foot.x)
	var top := minf(foot.y, head.y)
	_preview_hit.position = Vector2(foot.x - half_width, top)
	_preview_hit.size = Vector2(half_width * 2.0, absf(foot.y - head.y))
	_account_label.visible = clear_view and Account.signed_in and not _signin_skip
	_account_label.position = Vector2(head.x - _account_label.size.x * 0.5, head.y - _account_label.size.y - 5.0)

	var highlight := preview_interactive and get_window().has_focus() and (_preview_hover or _preview_drag or _preview_hit.has_focus())
	var fade := 1.0 - exp(-13.0 * delta)
	_preview_fill.light_energy = lerpf(_preview_fill.light_energy, PREVIEW_LIGHT_HOVER if highlight else PREVIEW_LIGHT_IDLE, fade)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_root = root
	_build_character_preview(root)

	var title := Label.new()
	title.text = "XENIA"
	title.position = Vector2(64, 36)
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 1)
	root.add_child(title)

	var stack := VBoxContainer.new()
	stack.position = Vector2(64, 280)
	stack.add_theme_constant_override("separation", 14)
	root.add_child(stack)

	_play_btn = _menu_button("ONLINE MMO", Vector2(300, 76), 27, true, _on_play)
	stack.add_child(_play_btn)
	_private_btn = _menu_button("LOCAL GAMES", Vector2(300, 58), 18, false, _on_private)
	stack.add_child(_private_btn)
	stack.add_child(_menu_button("GUN RANGE", Vector2(300, 58), 18, false, _on_gun_range))
	_settings_btn = _menu_button("SETTINGS", Vector2(300, 58), 18, false, _on_settings)
	stack.add_child(_settings_btn)
	stack.add_child(_menu_button("QUIT", Vector2(300, 58), 18, false, _on_quit))
	for menu_button: Button in stack.get_children():
		menu_button.focus_neighbor_right = menu_button.get_path_to(_preview_hit)
	_preview_hit.focus_neighbor_left = _preview_hit.get_path_to(_play_btn)

	var invite_col := VBoxContainer.new()
	invite_col.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	invite_col.offset_left = -132
	invite_col.offset_top = -54
	invite_col.offset_right = -48
	invite_col.offset_bottom = 54
	invite_col.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(invite_col)

	var invite := Button.new()
	invite.text = "+"
	invite.custom_minimum_size = Vector2(84, 84)
	invite.add_theme_font_size_override("font_size", 44)
	_style_invite(invite)
	invite.pressed.connect(_on_invite)
	_invite_btn = invite
	invite_col.add_child(invite)

	var invite_label := Label.new()
	invite_label.text = "INVITE"
	_invite_caption = invite_label
	invite_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	invite_label.add_theme_font_size_override("font_size", 15)
	invite_label.add_theme_color_override("font_color", Color.WHITE)
	invite_col.add_child(invite_label)

	_chat_btn = _menu_button("Chat (T)", Vector2(130, 44), 17, false, _on_chat)
	_chat_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_chat_btn.offset_left = -178
	_chat_btn.offset_top = -88
	_chat_btn.offset_right = -48
	_chat_btn.offset_bottom = -44
	_chat_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chat_btn.hide()
	root.add_child(_chat_btn)

	_notice_box = PanelContainer.new()
	_notice_box.visible = false
	_notice_box.set_anchors_preset(Control.PRESET_CENTER)
	_notice_box.offset_left = -220
	_notice_box.offset_top = -90
	_notice_box.offset_right = 220
	_notice_box.offset_bottom = 90
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Boot.PANEL
	panel_style.corner_radius_top_left = 12
	panel_style.corner_radius_top_right = 12
	panel_style.corner_radius_bottom_left = 12
	panel_style.corner_radius_bottom_right = 12
	panel_style.content_margin_left = 24
	panel_style.content_margin_right = 24
	panel_style.content_margin_top = 20
	panel_style.content_margin_bottom = 20
	_notice_box.add_theme_stylebox_override("panel", panel_style)
	root.add_child(_notice_box)

	var notice_col := VBoxContainer.new()
	notice_col.add_theme_constant_override("separation", 16)
	_notice_box.add_child(notice_col)

	_notice = Label.new()
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_theme_font_size_override("font_size", 18)
	_notice.add_theme_color_override("font_color", Boot.TEXT)
	notice_col.add_child(_notice)

	_notice_back = _menu_button("BACK", Vector2(160, 46), 16, false, _hide_notice)
	notice_col.add_child(_notice_back)
	_build_customize(root)
	root.add_child(_loadout)
	_loadout.visibility_changed.connect(_restore_loadout_focus)
	for arg in OS.get_cmdline_user_args():
		if arg == "customize-open":
			_open_customize()
	_build_online(root)
	_build_private(root)
	_build_account_badge(root)
	_build_party_panel(root)
	_build_signin(root)
	_settings_menu = preload("res://scripts/settings_menu.gd").new()
	root.add_child(_settings_menu)
	_settings_menu.dismissed.connect(func() -> void: _settings_btn.grab_focus())
	if not _signin_skip and not Account.signed_in:
		_start_signin()
	elif not Input.get_connected_joypads().is_empty() and _controller_focus_scope() == _root:
		_play_btn.grab_focus()
	# Coming back from an online game ends the session.
	if Net.is_online() and Net.auto_action == "":
		Net.leave()
	if Net.auto_action == "play":
		_on_play()
	elif Net.auto_action == "lobby":
		_open_online()
	elif Net.auto_action in ["private_host", "private_join", "private_solo"]:
		_auto_private.call_deferred()
	elif Boot.local_zombie_menu_pending:
		Boot.local_zombie_menu_pending = false
		if _signin_skip or Account.signed_in:
			_private_from_local_games = true
			_open_private()
	if Net.auto_action in ["play", "lobby"] and Net.shot_dir != "":
		_lobby_shot()


func _menu_button(text: String, size: Vector2, font_size: int, play: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color.WHITE)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Boot.PLAY_ORANGE if play else Boot.PANEL
	normal.corner_radius_top_left = 8
	normal.corner_radius_top_right = 8
	normal.corner_radius_bottom_left = 8
	normal.corner_radius_bottom_right = 8
	var hover := normal.duplicate()
	hover.bg_color = Color("FF8530") if play else Color(0.09, 0.14, 0.19, 0.96)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.pressed.connect(cb)
	return b


func _style_invite(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("FFF4D6")
	normal.corner_radius_top_left = 42
	normal.corner_radius_top_right = 42
	normal.corner_radius_bottom_left = 42
	normal.corner_radius_bottom_right = 42
	var hover := normal.duplicate()
	hover.bg_color = Color("F7B317")
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", Color("2A1C2D"))
	b.add_theme_color_override("font_hover_color", Color("2A1C2D"))
	b.add_theme_color_override("font_pressed_color", Color("2A1C2D"))


func _show_notice(text: String) -> void:
	_notice.text = text
	_notice_box.visible = true
	_notice_back.grab_focus()


func _hide_notice() -> void:
	if _notice_box.visible:
		_notice_box.hide()
		_play_btn.grab_focus()


func _show_body(world_root: Node3D) -> void:
	if _body:
		_body.queue_free()
		_body = null
	_body = Node3D.new()
	_body.set_script(load("res://scripts/mockup_human.gd"))
	_body.position = Vector3(1.4, 0.0, 0.0)
	_body.rotation.y = _preview_yaw
	world_root.add_child(_body)
	_body.setup(Boot.player_female)
	for mesh in _body.find_children("*", "MeshInstance3D", true, false):
		mesh.layers |= PREVIEW_LIGHT_LAYER


func _build_customize(root: Control) -> void:
	_customize_box = PanelContainer.new()
	_customize_box.visible = false
	# Sit on the right so the lobby character stays fully visible beside the panel.
	_customize_box.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_customize_box.offset_left = -448
	_customize_box.offset_top = -300
	_customize_box.offset_right = -56
	_customize_box.offset_bottom = 140
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Boot.PANEL
	panel_style.corner_radius_top_left = 12
	panel_style.corner_radius_top_right = 12
	panel_style.corner_radius_bottom_left = 12
	panel_style.corner_radius_bottom_right = 12
	panel_style.content_margin_left = 24
	panel_style.content_margin_right = 24
	panel_style.content_margin_top = 20
	panel_style.content_margin_bottom = 20
	_customize_box.add_theme_stylebox_override("panel", panel_style)
	root.add_child(_customize_box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_customize_box.add_child(col)

	var title := Label.new()
	title.text = "CUSTOMIZE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color.WHITE)
	col.add_child(title)

	col.add_child(_section_label("BODY"))
	var bodies := HBoxContainer.new()
	bodies.add_theme_constant_override("separation", 12)
	bodies.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(bodies)
	_body_btns.clear()
	for i in 2:
		var body_btn := _menu_button("Body %d" % (i + 1), Vector2(140, 48), 18, false, _pick_body.bind(i == 1))
		bodies.add_child(body_btn)
		_body_btns.append(body_btn)

	col.add_child(_section_label("SHIRT"))
	var shirts := HBoxContainer.new()
	shirts.add_theme_constant_override("separation", 12)
	shirts.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(shirts)
	_shirt_btns.clear()
	for color in SHIRT_CHOICES:
		var shirt_btn := _swatch(color, _pick_shirt.bind(color))
		shirts.add_child(shirt_btn)
		_shirt_btns.append(shirt_btn)

	col.add_child(_section_label("PANTS"))
	var pants := HBoxContainer.new()
	pants.add_theme_constant_override("separation", 12)
	pants.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(pants)
	_pants_btns.clear()
	for color in PANTS_CHOICES:
		var pants_btn := _swatch(color, _pick_pants.bind(color))
		pants.add_child(pants_btn)
		_pants_btns.append(pants_btn)

	_loadout_button = _menu_button("LOADOUT", Vector2(160, 46), 16, false, _loadout.open)
	col.add_child(_loadout_button)

	var done := _menu_button("DONE", Vector2(160, 46), 16, true, _close_customize)
	done.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(done)
	_refresh_customize()


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Boot.TEXT)
	return label


func _swatch(color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(52, 52)
	b.pressed.connect(cb)
	_paint_swatch(b, color, false)
	return b


func _paint_swatch(button: Button, color: Color, selected: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = color
	normal.corner_radius_top_left = 8
	normal.corner_radius_top_right = 8
	normal.corner_radius_bottom_left = 8
	normal.corner_radius_bottom_right = 8
	normal.border_width_left = 3 if selected else 0
	normal.border_width_right = 3 if selected else 0
	normal.border_width_top = 3 if selected else 0
	normal.border_width_bottom = 3 if selected else 0
	normal.border_color = Color.WHITE
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", normal)
	button.add_theme_stylebox_override("pressed", normal)


func _refresh_customize() -> void:
	for i in _body_btns.size():
		_style_pick(_body_btns[i], Boot.player_female == (i == 1))
	for i in _shirt_btns.size():
		_paint_swatch(_shirt_btns[i], SHIRT_CHOICES[i], Boot.player_shirt.is_equal_approx(SHIRT_CHOICES[i]))
	for i in _pants_btns.size():
		_paint_swatch(_pants_btns[i], PANTS_CHOICES[i], Boot.player_pants.is_equal_approx(PANTS_CHOICES[i]))


func _style_pick(button: Button, selected: bool) -> void:
	if button == null:
		return
	var normal := StyleBoxFlat.new()
	normal.bg_color = Boot.PLAY_ORANGE if selected else Boot.PANEL
	normal.corner_radius_top_left = 8
	normal.corner_radius_top_right = 8
	normal.corner_radius_bottom_left = 8
	normal.corner_radius_bottom_right = 8
	var hover := normal.duplicate()
	hover.bg_color = Color("FF8530") if selected else Color(0.09, 0.14, 0.19, 0.96)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)


func _open_customize() -> void:
	_hide_notice()
	_refresh_customize()
	_customize_box.visible = true
	_invite_btn.get_parent().hide()
	_preview_hit.focus_mode = Control.FOCUS_NONE
	_end_preview_drag()
	if not _body_btns.is_empty():
		_body_btns[int(Boot.player_female)].grab_focus()


func _close_customize() -> void:
	var was_visible := _customize_box.visible or _loadout.visible
	_customize_box.visible = false
	_loadout.hide()
	if was_visible:
		_invite_btn.get_parent().show()
		_preview_hit.focus_mode = Control.FOCUS_ALL
		_end_preview_drag()
		_preview_hit.grab_focus()


func _restore_loadout_focus() -> void:
	if not _loadout.visible and _customize_box.visible:
		_loadout_button.grab_focus()


func _pick_body(female: bool) -> void:
	Boot.player_female = female
	_refresh_customize()
	if _world:
		_show_body(_world)


func _pick_shirt(color: Color) -> void:
	Boot.player_shirt = color
	Boot.range_shirt_chosen = true
	_refresh_customize()
	if _world:
		_show_body(_world)


func _pick_pants(color: Color) -> void:
	Boot.player_pants = color
	Boot.range_pants_chosen = true
	_refresh_customize()
	if _world:
		_show_body(_world)


func _on_play() -> void:
	if _private_from_local_games and _private_box.visible:
		return
	_close_private()
	# ONLINE MMO is the shared online globe world. If the online server is not reachable,
	# the same globe still opens, solo.
	if _online_busy:
		return
	_online_busy = true
	if _online_status:
		_online_status.text = "Joining the online world..."
	Net.entered.connect(_on_entered)
	Net.enter_shared()


func _on_gun_range() -> void:
	if _online_busy:
		return
	Boot.range_mode = "free"
	get_tree().change_scene_to_file("res://scenes/gun_range.tscn")


func _on_private() -> void:
	if not _online_busy:
		get_tree().change_scene_to_file("res://scenes/range_select.tscn")


func _open_private() -> void:
	if _online_busy:
		return
	_hide_notice()
	_close_customize()
	_close_online()
	_private_box.show()
	(_private_solo if _private_from_local_games else _private_host).grab_focus()


func _close_private() -> void:
	if _private_box == null or not _private_box.visible:
		return
	if Net.entered.is_connected(_on_private_entered):
		Net.entered.disconnect(_on_private_entered)
		Net.leave()
		_private_set_busy(false)
	_private_box.hide()
	_private_status.text = "Play solo offline, or use an online room code for co-op."
	if _private_from_local_games:
		_private_from_local_games = false
		get_tree().change_scene_to_file("res://scenes/range_select.tscn")
	else:
		_private_btn.grab_focus()


func _build_private(root: Control) -> void:
	_private_box = PanelContainer.new()
	_private_box.set_anchors_preset(Control.PRESET_CENTER)
	_private_box.offset_left = -260
	_private_box.offset_top = -214
	_private_box.offset_right = 260
	_private_box.offset_bottom = 214
	_private_box.hide()
	var style := StyleBoxFlat.new()
	style.bg_color = Boot.PANEL
	style.set_corner_radius_all(12)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	_private_box.add_theme_stylebox_override("panel", style)
	root.add_child(_private_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_private_box.add_child(col)
	var title := Label.new()
	title.text = "ZOMBIE ROUNDS"
	title.add_theme_font_size_override("font_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	_private_status = Label.new()
	_private_status.text = "Play solo offline, or use an online room code for co-op."
	_private_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_private_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_private_status)
	_private_solo = _menu_button("PLAY SOLO", Vector2(0, 53), 18, true, _solo_private)
	col.add_child(_private_solo)
	_private_host = _menu_button("HOST ONLINE CO-OP", Vector2(0, 45), 17, false, _host_private)
	col.add_child(_private_host)
	_private_code = LineEdit.new()
	_private_code.placeholder_text = "ROOM CODE"
	_private_code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_private_code.max_length = 8
	_private_code.custom_minimum_size.y = 44
	_private_code.text_submitted.connect(func(_code: String) -> void: _join_private())
	col.add_child(_private_code)
	_private_join = _menu_button("JOIN ONLINE CO-OP", Vector2(0, 45), 17, false, _join_private)
	col.add_child(_private_join)
	col.add_child(_menu_button("BACK", Vector2(0, 43), 16, false, _close_private))


func _private_set_busy(busy: bool) -> void:
	_online_busy = busy
	_private_host.disabled = busy
	_private_join.disabled = busy
	_private_solo.disabled = busy
	_private_code.editable = not busy


func _auto_private() -> void:
	_open_private()
	if Net.auto_action == "private_solo":
		_solo_private()
	else:
		var valid := RegEx.new()
		valid.compile("^[A-Z0-9]{8}$")
		if valid.search(Net.auto_room) != null:
			_start_private(Net.auto_room, Net.auto_action == "private_host")


func _host_private() -> void:
	const ALPHABET := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
	var code := ""
	for byte in Crypto.new().generate_random_bytes(8):
		code += ALPHABET[int(byte) & 31]
	_start_private(code, true)


func _join_private() -> void:
	var code := _private_code.text.strip_edges().to_upper()
	var valid := RegEx.new()
	valid.compile("^[A-Z0-9]{8}$")
	if valid.search(code) == null:
		_private_status.text = "Enter the 8-character private room code."
		return
	_start_private(code, false)


func _start_private(code: String, host: bool) -> void:
	if _online_busy:
		return
	_private_pending_host = host
	_private_set_busy(true)
	_private_status.text = "Connecting to private match..."
	Net.entered.connect(_on_private_entered)
	Net.enter_private(code, host)


func _on_private_entered(online: bool) -> void:
	Net.entered.disconnect(_on_private_entered)
	_private_set_busy(false)
	if not online:
		_private_status.text = Net.status
		Net.leave()
		return
	if _private_pending_host != Net.peers.is_empty():
		if _private_pending_host:
			_private_status.text = "That code is in use. Try hosting again."
		else:
			_private_status.text = "No host found. Check the code and try again."
		Net.leave()
		return
	get_tree().change_scene_to_file("res://scenes/private_match.tscn")


func _solo_private() -> void:
	if _online_busy:
		return
	Net.leave()
	get_tree().change_scene_to_file("res://scenes/private_match.tscn")


func _on_settings() -> void:
	if _signin_box.visible or _settings_menu.visible:
		return
	_end_preview_drag()
	Settings.play_ui()
	_settings_menu.open()


func _on_invite() -> void:
	if _party_panel and _party_panel.active:
		_close_customize()
		_end_preview_drag()
		_party_panel.open()
	else:
		_open_online()


func _can_open_chat() -> bool:
	return _chat_btn.visible and not (_party_panel.visible or _signin_box.visible
			or _customize_box.visible or _profile_box.visible or _private_box.visible
			or _online_box.visible or _loadout.visible or _notice_box.visible)


func _on_chat() -> void:
	if not _can_open_chat():
		return
	_end_preview_drag()
	_party_panel.open_chat()


func _build_online(root: Control) -> void:
	_online_box = PanelContainer.new()
	_online_box.visible = false
	_online_box.set_anchors_preset(Control.PRESET_CENTER)
	_online_box.offset_left = -260
	_online_box.offset_top = -190
	_online_box.offset_right = 260
	_online_box.offset_bottom = 190
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Boot.PANEL
	for c in ["top_left", "top_right", "bottom_left", "bottom_right"]:
		panel_style.set("corner_radius_" + c, 12)
	panel_style.content_margin_left = 28
	panel_style.content_margin_right = 28
	panel_style.content_margin_top = 22
	panel_style.content_margin_bottom = 22
	_online_box.add_theme_stylebox_override("panel", panel_style)
	root.add_child(_online_box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_online_box.add_child(col)

	var title := Label.new()
	title.text = "INVITE FRIEND"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color.WHITE)
	col.add_child(title)

	_online_status = Label.new()
	_online_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_online_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_online_status.add_theme_font_size_override("font_size", 17)
	_online_status.add_theme_color_override("font_color", Boot.TEXT)
	_online_status.text = "Link copied! Send it to your friend. They download Xenia, choose ONLINE MMO, and you both meet in the same world."
	col.add_child(_online_status)

	var link := Label.new()
	link.text = INVITE_LINK
	link.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	link.add_theme_font_size_override("font_size", 19)
	link.add_theme_color_override("font_color", Color("F2CF7A"))
	col.add_child(link)

	_online_copy = _menu_button("COPY LINK", Vector2(260, 50), 18, false, _copy_invite_link)
	_online_copy.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(_online_copy)

	var play := _menu_button("ONLINE MMO", Vector2(260, 56), 20, true, _on_play)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(play)

	var back := _menu_button("BACK", Vector2(160, 44), 16, false, _close_online)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(back)


func _copy_invite_link() -> void:
	DisplayServer.clipboard_set(INVITE_LINK)
	_online_status.text = "Link copied! Send it to your friend. They download Xenia, choose ONLINE MMO, and you both meet in the same world."


func _open_online() -> void:
	_hide_notice()
	_close_customize()
	_copy_invite_link()
	_online_box.visible = true
	_online_copy.grab_focus()


func _close_online() -> void:
	if _online_box.visible:
		_online_box.hide()
		_invite_btn.grab_focus()


func _on_entered(online: bool) -> void:
	if Net.entered.is_connected(_on_entered):
		Net.entered.disconnect(_on_entered)
	get_tree().change_scene_to_file("res://scenes/play.tscn")


func _lobby_shot() -> void:
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(Net.shot_dir.path_join("lobby-%s.png" % (Net.label if Net.label != "" else Net.auto_action)))
	if Net.auto_action == "lobby":
		get_tree().quit()


func _on_quit() -> void:
	get_tree().quit()


# ---- Account sign-in: email, 6-digit code, name for a new account ----

func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Boot.PANEL
	style.set_corner_radius_all(12)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	return style


func _build_signin(root: Control) -> void:
	_signin_dim = ColorRect.new()
	_signin_dim.color = Color(0.02, 0.02, 0.04, 0.55)
	_signin_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_signin_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_signin_dim.hide()
	root.add_child(_signin_dim)
	_signin_box = PanelContainer.new()
	_signin_box.set_anchors_preset(Control.PRESET_CENTER)
	_signin_box.offset_left = -250
	_signin_box.offset_top = -170
	_signin_box.offset_right = 250
	_signin_box.offset_bottom = 170
	_signin_box.add_theme_stylebox_override("panel", _panel_style())
	_signin_box.hide()
	root.add_child(_signin_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_signin_box.add_child(col)
	_signin_title = Label.new()
	_signin_title.add_theme_font_size_override("font_size", 26)
	_signin_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(_signin_title)
	_signin_hint = Label.new()
	_signin_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_signin_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_signin_hint.add_theme_font_size_override("font_size", 16)
	_signin_hint.add_theme_color_override("font_color", Boot.TEXT)
	col.add_child(_signin_hint)
	_signin_input = LineEdit.new()
	_signin_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_signin_input.custom_minimum_size.y = 46
	_signin_input.add_theme_font_size_override("font_size", 20)
	_signin_input.text_submitted.connect(func(_t: String) -> void: _signin_submit())
	col.add_child(_signin_input)
	_signin_status = Label.new()
	_signin_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_signin_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_signin_status.add_theme_font_size_override("font_size", 15)
	_signin_status.add_theme_color_override("font_color", Color("F2CF7A"))
	col.add_child(_signin_status)
	_signin_go = _menu_button("CONTINUE", Vector2(0, 52), 19, true, _signin_submit)
	col.add_child(_signin_go)
	_signin_again = _menu_button("SEND A NEW CODE", Vector2(0, 42), 15, false, _signin_resend)
	col.add_child(_signin_again)
	_signin_back = _menu_button("USE A DIFFERENT EMAIL", Vector2(0, 42), 15, false, _signin_change_email)
	col.add_child(_signin_back)


func _build_party_panel(root: Control) -> void:
	_party_panel = preload("res://scripts/lobby_party.gd").new()
	root.add_child(_party_panel)
	_party_panel.badge_changed.connect(func(count: int) -> void:
		_invite_caption.text = "INVITE · %d" % count if count > 0 else "INVITE"
	)
	_party_panel.dismissed.connect(func(was_chat: bool) -> void:
		if was_chat and _chat_btn.visible:
			_chat_btn.grab_focus()
		elif not was_chat:
			_invite_btn.grab_focus()
	)


func _build_account_badge(root: Control) -> void:
	_profile_dismiss = Control.new()
	_profile_dismiss.set_anchors_preset(Control.PRESET_FULL_RECT)
	_profile_dismiss.mouse_filter = Control.MOUSE_FILTER_STOP
	_profile_dismiss.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_close_profile()
			_profile_dismiss.accept_event()
	)
	_profile_dismiss.hide()
	root.add_child(_profile_dismiss)

	_profile_btn = _make_profile_button()
	root.add_child(_profile_btn)

	_profile_box = PanelContainer.new()
	_profile_box.custom_minimum_size.x = 320.0
	_profile_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_profile_box.offset_left = -368
	_profile_box.offset_right = -48
	_profile_box.offset_top = 96
	var style := _panel_style()
	style.border_color = Color(1.0, 1.0, 1.0, 0.2)
	style.set_border_width_all(1)
	_profile_box.add_theme_stylebox_override("panel", style)
	_profile_box.hide()
	root.add_child(_profile_box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_profile_box.add_child(col)
	_profile_summary = VBoxContainer.new()
	_profile_summary.add_theme_constant_override("separation", 10)
	col.add_child(_profile_summary)
	_profile_summary.add_child(_section_label("XENIA ACCOUNT"))
	_profile_name = Label.new()
	_profile_name.add_theme_font_size_override("font_size", 27)
	_profile_name.add_theme_color_override("font_color", Color.WHITE)
	_profile_name.clip_text = true
	_profile_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_profile_summary.add_child(_profile_name)
	_profile_message = _profile_feedback()
	_profile_summary.add_child(_profile_message)
	_profile_summary.add_child(HSeparator.new())
	_rename_btn = _menu_button("CHANGE USERNAME", Vector2(0, 42), 15, false, _open_rename)
	_profile_summary.add_child(_rename_btn)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_profile_summary.add_child(row)
	_signout_btn = _menu_button("SIGN OUT", Vector2(0, 42), 15, false, _on_sign_out)
	_signout_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_signout_btn)
	_profile_done = _menu_button("DONE", Vector2(0, 42), 15, false, _close_profile)
	_profile_done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_profile_done)
	_profile_focus_loop([_rename_btn, _signout_btn, _profile_done])
	_build_rename_panel(col)
	_refresh_account_badge()
	Account.changed.connect(_refresh_account_badge)


func _profile_feedback() -> Label:
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color("F2CF7A"))
	label.hide()
	return label


func _profile_focus_loop(items: Array[Control]) -> void:
	for i in items.size():
		var item := items[i]
		var next := item.get_path_to(items[(i + 1) % items.size()])
		var previous := item.get_path_to(items[posmod(i - 1, items.size())])
		item.focus_next = next
		item.focus_previous = previous
		item.focus_neighbor_left = previous
		item.focus_neighbor_right = next
		item.focus_neighbor_top = previous
		item.focus_neighbor_bottom = next


func _build_rename_panel(parent: Control) -> void:
	_rename_box = VBoxContainer.new()
	_rename_box.add_theme_constant_override("separation", 10)
	_rename_box.hide()
	parent.add_child(_rename_box)
	_rename_box.add_child(_section_label("CHANGE USERNAME"))
	_rename_input = LineEdit.new()
	_rename_input.accessibility_name = "New username"
	_rename_input.placeholder_text = "NEW USERNAME"
	_rename_input.max_length = 16
	_rename_input.custom_minimum_size.y = 44
	_rename_input.add_theme_font_size_override("font_size", 19)
	_rename_input.text_submitted.connect(func(_value: String) -> void: _submit_rename())
	_rename_box.add_child(_rename_input)
	var hint := Label.new()
	hint.text = "3–16 characters. Start and end with a letter or number."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Boot.TEXT)
	_rename_box.add_child(hint)
	_rename_message = _profile_feedback()
	_rename_box.add_child(_rename_message)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_rename_box.add_child(row)
	_rename_cancel = _menu_button("CANCEL", Vector2(0, 42), 15, false, _cancel_rename)
	_rename_save = _menu_button("SAVE", Vector2(0, 42), 15, true, _submit_rename)
	for button in [_rename_cancel, _rename_save]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
	_profile_focus_loop([_rename_input, _rename_cancel, _rename_save])


func _open_rename() -> void:
	_profile_summary.hide()
	_rename_box.show()
	_rename_message.hide()
	_rename_input.text = Account.player_name
	_rename_input.grab_focus()
	_rename_input.select_all()
	_profile_box.reset_size.call_deferred()


func _cancel_rename() -> void:
	if _profile_busy:
		return
	_rename_box.hide()
	_profile_summary.show()
	_rename_btn.grab_focus()
	_profile_box.reset_size.call_deferred()


func _submit_rename() -> void:
	if _profile_busy or not _rename_box.is_visible_in_tree():
		return
	_profile_busy = true
	_rename_input.editable = false
	_rename_save.disabled = true
	_rename_cancel.disabled = true
	_rename_message.text = "Saving username…"
	_rename_message.show()
	var result: Dictionary = await Account.rename_player(_rename_input.text)
	_profile_busy = false
	_rename_input.editable = true
	_rename_save.disabled = false
	_rename_cancel.disabled = false
	if result["ok"]:
		_profile_message.text = result["message"]
		_profile_message.visible = not _profile_message.text.is_empty()
		_cancel_rename()
	else:
		_rename_message.text = result["message"]
		_rename_input.grab_focus()
		_rename_input.select_all()
		_profile_box.reset_size.call_deferred()


func _make_profile_button() -> Button:
	var button := Button.new()
	button.accessibility_name = "Profile"
	button.custom_minimum_size = Vector2(58, 58)
	button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	button.offset_left = -106
	button.offset_right = -48
	button.offset_top = 28
	button.offset_bottom = 86
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var glyph := Image.new()
	var svg := """
		<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" viewBox="0 0 28 28">
			<circle cx="14" cy="8.5" r="4.5" fill="#fff1d7"/>
			<path d="M5 23c0-4.2 4-7.6 9-7.6s9 3.4 9 7.6v1H5z" fill="#fff1d7"/>
		</svg>"""
	if glyph.load_svg_from_string(svg) == OK:
		button.icon = ImageTexture.create_from_image(glyph)
	else:
		button.text = "Profile"

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("211A24")
	normal.border_color = Color("9B655E")
	normal.set_corner_radius_all(29)
	normal.set_border_width_all(1)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("3B2832")
	hover.border_color = Color("FFD49C")
	hover.set_border_width_all(2)
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color("533031")
	var focus := hover.duplicate() as StyleBoxFlat
	focus.draw_center = false
	focus.set_expand_margin_all(3)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(_toggle_profile)
	button.hide()
	return button


func _refresh_account_badge() -> void:
	_account_label.text = Account.player_name
	_profile_name.text = Account.player_name


func _toggle_profile() -> void:
	if _profile_box.visible:
		_close_profile()
	elif _profile_btn.visible:
		_end_preview_drag()
		_profile_message.hide()
		_rename_box.hide()
		_profile_summary.show()
		_profile_dismiss.show()
		_profile_box.show()
		_profile_box.reset_size.call_deferred()
		_profile_done.grab_focus()


func _close_profile(restore_focus: bool = true) -> void:
	if _profile_busy:
		return
	_profile_box.hide()
	_profile_dismiss.hide()
	if restore_focus and _profile_btn.visible:
		_profile_btn.grab_focus()


func _start_signin() -> void:
	_show_signin_step("checking")
	var ok: bool = await Account.restore()
	if ok:
		_signin_box.hide()
		_signin_dim.hide()
		_refresh_account_badge()
		_play_btn.grab_focus()
	else:
		_show_signin_step("email")


func _show_signin_step(step: String) -> void:
	_signin_step = step
	_signin_box.show()
	_signin_dim.show()
	_signin_status.text = ""
	_signin_input.text = ""
	_signin_go.disabled = false
	_signin_input.editable = true
	_signin_again.hide()
	_signin_back.hide()
	_signin_go.show()
	_signin_input.show()
	match step:
		"checking":
			_signin_title.text = "SIGNING IN"
			_signin_hint.text = "Checking this PC..."
			_signin_input.hide()
			_signin_go.hide()
		"email":
			_signin_title.text = "SIGN IN"
			_signin_hint.text = "Enter your email. We will send you a 6-digit code."
			_signin_input.placeholder_text = "EMAIL"
			_signin_input.max_length = 254
			_signin_input.secret = false
			_signin_go.text = "SEND CODE"
		"code":
			_signin_title.text = "ENTER YOUR CODE"
			_signin_hint.text = "We sent a 6-digit code to %s. It works for 10 minutes." % _signin_email
			_signin_input.placeholder_text = "6-DIGIT CODE"
			_signin_input.max_length = 6
			_signin_go.text = "SIGN IN"
			_signin_again.show()
			_signin_back.show()
		"name":
			_signin_title.text = "PICK YOUR NAME"
			_signin_hint.text = "This is the name other players see. 3 to 16 characters."
			_signin_input.placeholder_text = "NAME"
			_signin_input.max_length = 16
			_signin_go.text = "PLAY"
	if _signin_input.visible:
		_signin_input.grab_focus()


func _signin_busy(on: bool, text: String = "") -> void:
	_signin_go.disabled = on
	_signin_again.disabled = on
	_signin_input.editable = not on
	if text != "":
		_signin_status.text = text


func _signin_submit() -> void:
	if _signin_go.disabled or not _signin_box.visible:
		return
	var value := _signin_input.text.strip_edges()
	match _signin_step:
		"email":
			if not value.contains("@") or not value.contains("."):
				_signin_status.text = "Enter your email address."
				return
			_signin_busy(true, "Sending your code...")
			var res: Dictionary = await Account.request_code(value)
			_signin_busy(false)
			if res["ok"]:
				_signin_email = value.to_lower()
				_show_signin_step("code")
			else:
				_signin_status.text = res["message"]
		"code":
			if value.length() != 6 or not value.is_valid_int():
				_signin_status.text = "Type the 6-digit code from the email."
				return
			_signin_code = value
			_signin_busy(true, "Checking your code...")
			var res: Dictionary = await Account.verify(_signin_email, _signin_code)
			_signin_busy(false)
			if res["ok"]:
				_finish_signin()
			elif res["need_name"]:
				_show_signin_step("name")
			else:
				_signin_status.text = res["message"]
		"name":
			if value.length() < 3:
				_signin_status.text = "Use 3 to 16 letters, numbers, spaces, _ or -."
				return
			_signin_busy(true, "Saving your name...")
			var res: Dictionary = await Account.verify(_signin_email, _signin_code, value)
			_signin_busy(false)
			if res["ok"]:
				_finish_signin()
			else:
				_signin_status.text = res["message"]
				if String(res["message"]).begins_with("That code"):
					_show_signin_step("code")
					_signin_status.text = res["message"]


func _signin_resend() -> void:
	_signin_busy(true, "Sending a new code...")
	var res: Dictionary = await Account.request_code(_signin_email)
	_signin_busy(false)
	_signin_input.text = ""
	_signin_status.text = "New code sent." if res["ok"] else res["message"]


func _signin_change_email() -> void:
	_signin_code = ""
	_show_signin_step("email")


func _finish_signin() -> void:
	_signin_code = ""
	_signin_box.hide()
	_signin_dim.hide()
	_refresh_account_badge()
	_play_btn.grab_focus()


func _on_sign_out() -> void:
	if _profile_busy:
		return
	_profile_busy = true
	_signout_btn.disabled = true
	_profile_done.disabled = true
	_signout_btn.text = "SIGNING OUT..."
	await Account.sign_out()
	_profile_busy = false
	_signout_btn.disabled = false
	_profile_done.disabled = false
	_signout_btn.text = "SIGN OUT"
	_close_profile(false)
	_show_signin_step("email")
