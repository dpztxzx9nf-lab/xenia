extends Node

const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")

const ZombieProgress := preload("res://scripts/zombie_progress.gd")
const Wallpapers := preload("res://scripts/lobby_wallpapers.gd")
const Stage := preload("res://scripts/lobby_stage.gd")
const CrewSkin := preload("res://scripts/crew_skin.gd")
const MilestoneCosmetics := preload("res://scripts/world_gen/clan_base_props/milestone_cosmetics.gd")
const TrophyLook := preload("res://scripts/world_gen/clan_base_props/trophy_mesh.gd")

var _font_cache: Dictionary = {}
var _notice: Label
var _notice_box: PanelContainer
var _settings_menu: Control
var _settings_btn: Button
var _play_btn: Button
var _private_btn: Button
static var _return_from_local_games := false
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
var _preview_yaw := PREVIEW_FRONT
var _preview_rest := 0.0  # seconds since the player last turned the character
var _preview_shown := ""  # the gallery id on the stage; a locked one can be looked at but not worn
var _preview_rims: Array[OmniLight3D] = []
var _stage: Stage
var _pivot: Node3D  # turns the character; weapon poses follow their body's parent
var _bodies: Dictionary = {}  # recently shown people by gallery id, newest last
var _framing := 0.0  # 0 = lobby view, 1 = gallery view
var _customize_box: PanelContainer
var _backdrop: Node3D
var _wallpapers: Wallpapers
var _wallpapers_btn: Button
var _loadout := preload("res://scripts/loadout_preview.gd").new()
var _loadout_button: Button
var _loadout_world_suspended := false
var _loadout_parent_viewport: Viewport
var _loadout_prior_disable_3d := false
var _loadout_prior_world_mode: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var _skin_buttons: Dictionary = {}
var _trim_buttons: Dictionary = {}
var _skins_btn: Button
var _nav_stack: VBoxContainer
var _customize_return: Control
var _skin_title: Label
var _skin_note: Label
var _skin_swatch: StyleBoxFlat
var _skin_state: Label
var _skin_state_box: StyleBoxFlat

var _online_box: PanelContainer
var _online_status: Label
var _online_busy := false
var _private_box: PanelContainer
var _private_status: Label
var _private_host: Button
var _private_invite: Button
var _private_back: Button
var _party_launch: Dictionary = {}
var _party_state: Dictionary = {}
var _party_badges := 0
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
var _signin_stage: Label
var _signin_field: Label
var _signin_progress: ProgressBar
var _signin_secondary: HBoxContainer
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
var _profile_initial: Label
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
const PREVIEW_LIGHT_IDLE := 1.85
const PREVIEW_LIGHT_HOVER := 2.30
const PREVIEW_FRONT := deg_to_rad(172.0)
const TURNTABLE_WAIT := 3.0
const TURNTABLE_SPEED := 0.42
const CAMERA_AT := Vector3(0.86, 1.28, 3.30)
const CAMERA_AIM := Vector3(0.86, 1.02, 0.0)
const GALLERY_DISTANCE := 2.95

const SWAP_TURN := 1.5
const BODIES_KEPT := 4
const GALLERY_COLUMNS := 4
const PACE_COLOR := Color("F0643C")
const NAV_FILL := Color(0.13, 0.09, 0.14, 0.90)

const INVITE_LINK := "https://dl.thinkcore.io/xenia/"



func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--dedicated":
			return
	ZombieProgress.load_saved()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for arg in OS.get_cmdline_user_args():
		if arg == "--no-signin" or arg.begins_with("--online-") or arg.begins_with("--private-") or arg.begins_with("--shot-dir="):
			_signin_skip = true
	_build_world()
	_build_ui()
	preload("res://scripts/world_gen/weekly_modifiers.gd").show_join_badge(self)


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
	elif _wallpapers and _wallpapers.visible:
		_wallpapers.close()
	elif _notice_box.visible:
		_hide_notice()
	elif Career.overlay_open():
		Career.close_overlay()
	elif allow_quit:
		get_tree().quit()


func _build_world() -> void:
	var world_root := Node3D.new()
	world_root.name = "World"
	add_child(world_root)
	_world = world_root

	_backdrop = preload("res://scripts/lobby_view.gd").new()
	world_root.add_child(_backdrop)
	_backdrop.show_wallpaper(Wallpapers.for_this_visit())
	Joining.close()  # In case the way into the world led back here.
	Joining.prepare(_backdrop.current)

	_stage = Stage.new()
	world_root.add_child(_stage)
	_pivot = Node3D.new()
	_pivot.position = Stage.STAND
	_pivot.rotation.y = _preview_yaw
	world_root.add_child(_pivot)
	_preview_shown = ZombieProgress.equipped()
	_show_body()
	_stage.show_outfit(_outfit_color(_preview_shown), false)

	_preview_camera = Camera3D.new()
	_preview_camera.fov = 50.0
	_preview_camera.current = true
	_preview_camera.position = CAMERA_AT
	world_root.add_child(_preview_camera)
	_preview_camera.look_at(CAMERA_AIM, Vector3.UP)

	# A separate soft light brightens just the character, not the wallpaper.
	_preview_fill = OmniLight3D.new()
	_preview_fill.position = Vector3(0.85, 2.0, 2.0)
	_preview_fill.light_color = Color("F3F4FF")
	_preview_fill.omni_range = 5.0
	_preview_fill.light_cull_mask = PREVIEW_LIGHT_LAYER
	_preview_fill.light_energy = PREVIEW_LIGHT_IDLE
	world_root.add_child(_preview_fill)

	# Two warm lights behind the shoulders separate the character from the backdrop.
	for spot: Vector3 in [Vector3(0.40, 1.95, -0.95), Vector3(2.40, 1.75, -0.90)]:
		var rim := OmniLight3D.new()
		rim.position = spot
		rim.omni_range = 3.2
		rim.light_energy = 6.5
		rim.light_cull_mask = PREVIEW_LIGHT_LAYER
		world_root.add_child(rim)
		_preview_rims.append(rim)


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
	_account_label.add_theme_font_size_override("font_size", 25)
	_account_label.add_theme_font_override("font", _lobby_font(650))
	_account_label.add_theme_color_override("font_color", Color.WHITE)
	_account_label.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.08, 0.9))
	_account_label.add_theme_constant_override("shadow_offset_y", 2)
	_account_label.add_theme_color_override("font_outline_color", Color(0.13, 0.07, 0.12, 0.80))
	_account_label.add_theme_constant_override("outline_size", 3)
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
			_preview_rest = 0.0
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
	for panel: Control in [_signin_box, _party_panel, _profile_box, _notice_box, _private_box, _online_box, _loadout, _customize_box, _wallpapers]:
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
	_party_panel.active = _profile_btn.visible or (_notice_box.visible and Account.signed_in and not _signin_skip)
	_chat_btn.visible = _profile_btn.visible and not _customize_box.visible and not _profile_box.visible and not _wallpapers.visible
	_wallpapers.hold = not clear_view
	_wallpapers_btn.visible = clear_view and not _customize_box.visible
	var preview_interactive := clear_view and not _profile_box.visible and not _party_panel.visible and not _wallpapers.visible
	if _preview_hit.visible != preview_interactive:
		_preview_hit.visible = preview_interactive
		_preview_hover = false
		_end_preview_drag()
	if _preview_pressed and not get_window().has_focus():
		_end_preview_drag()
	_account_label.visible = clear_view and Account.signed_in and not _signin_skip
	# The sign-in and inspection screens hide the lobby. Do not animate
	# or project the invisible lobby preview behind either screen.
	if _loadout_world_suspended:
		return
	_turn_preview(delta)
	_frame_preview(delta)

	var foot := _preview_camera.unproject_position(_body.global_position)
	var head := _preview_camera.unproject_position(_body.global_position + Vector3.UP * PREVIEW_TOP)
	var shoulder := _preview_camera.unproject_position(_body.global_position + Vector3(0.38, 1.30, 0.0))
	var half_width := absf(shoulder.x - foot.x)
	var top := minf(foot.y, head.y)
	_preview_hit.position = Vector2(foot.x - half_width, top)
	_preview_hit.size = Vector2(half_width * 2.0, absf(foot.y - head.y))
	_account_label.position = Vector2(head.x - _account_label.size.x * 0.5, head.y - _account_label.size.y - 5.0)

	var highlight := preview_interactive and get_window().has_focus() and (_preview_hover or _preview_drag or _preview_hit.has_focus())
	var fade := 1.0 - exp(-13.0 * delta)
	var inspecting := _customize_box.visible and not _loadout.visible
	var fill := 2.0 if inspecting else (PREVIEW_LIGHT_HOVER if highlight else PREVIEW_LIGHT_IDLE)
	var tint: Dictionary = _backdrop.fill_light()
	_preview_fill.light_color = tint["color"]
	_preview_fill.light_energy = lerpf(_preview_fill.light_energy, fill * float(tint["energy"]), fade)
	for rim in _preview_rims:
		rim.light_color = _backdrop.rim_light()


## The gallery turns the character slowly by itself until the player takes over.
func _turn_preview(delta: float) -> void:
	_preview_rest = 0.0 if _preview_pressed else _preview_rest + delta
	if _customize_box.visible and _preview_rest > TURNTABLE_WAIT:
		var ease_in := minf(_preview_rest - TURNTABLE_WAIT, 1.0)
		_preview_yaw = wrapf(_preview_yaw + TURNTABLE_SPEED * ease_in * delta, -PI, PI)
	_pivot.rotation.y = lerp_angle(_pivot.rotation.y, _preview_yaw, 1.0 - exp((-24.0 if _preview_drag else -8.0) * delta))
	_stage.face(_pivot.rotation.y)


## Drift a little with the backdrop, and slide the character into the open space beside the gallery.
func _frame_preview(delta: float) -> void:
	_framing = lerpf(_framing, 1.0 if _customize_box.visible else 0.0, 1.0 - exp(-7.0 * delta))
	var view := _root.size
	var away := lerpf(CAMERA_AT.z, GALLERY_DISTANCE, _framing)
	var metres := 2.0 * away * tan(deg_to_rad(_preview_camera.fov * 0.5)) / maxf(view.y, 1.0)
	var middle := (_nav_stack.position.x + _nav_stack.size.x + view.x + _customize_box.offset_left) * 0.5
	var beside := Stage.STAND.x + (view.x * 0.5 - middle) * metres
	var across := lerpf(CAMERA_AT.x, beside, _framing)
	var drift: Vector2 = _backdrop.camera_drift()
	_preview_camera.position = Vector3(across + drift.x, CAMERA_AT.y + drift.y, away)
	_preview_camera.look_at(Vector3(across, CAMERA_AIM.y, 0.0), Vector3.UP)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_root = root
	_build_lobby_scrim(root)
	_build_character_preview(root)

	var title := Label.new()
	title.text = "XENIA"
	title.position = Vector2(64, 40)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_override("font", _lobby_font(850))
	title.add_theme_font_size_override("font_size", 92)
	title.add_theme_color_override("font_color", Color("FFF3E0"))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	title.add_theme_constant_override("shadow_offset_x", 1)
	title.add_theme_constant_override("shadow_offset_y", 1)
	root.add_child(title)

	var version := Label.new()
	version.name = "BuildVersion"
	var release_id := preload("res://scripts/release_version.gd").ID
	version.text = "VERSION " + release_id if not release_id.is_empty() else "DEVELOPMENT"

	# Only a published build has a version worth showing.
	version.visible = not release_id.is_empty()
	version.position = Vector2(69, 148)
	version.mouse_filter = Control.MOUSE_FILTER_IGNORE
	version.add_theme_font_override("font", _lobby_font(550))
	version.add_theme_font_size_override("font_size", 13)
	version.add_theme_color_override("font_color", Color("#fff4dc"))
	version.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	version.add_theme_constant_override("shadow_offset_y", 1)
	root.add_child(version)

	var stack := VBoxContainer.new()
	stack.name = "MainNavigation"
	stack.position = Vector2(64, 206)
	stack.add_theme_constant_override("separation", 10)
	root.add_child(stack)
	_nav_stack = stack

	_play_btn = _nav_card("PLAY", "Online MMO  •  Explore together", "globe", true, _on_play)
	_private_btn = _nav_card("LOCAL GAMES", "Challenges, survival & bot matches", "grid", false, _on_private)
	var gun_range := _nav_card("GUN RANGE", "Practice at your own pace", "target", false, _on_gun_range)
	var gunsmith := _nav_card("GUNSMITH", "Build and finish your weapons", "wrench", false, _open_gunsmith)
	var career := _nav_card("CAREER", "Weapon mastery and service record", "target", false, _open_career)
	_skins_btn = _nav_card("SKINS", "Choose your character", "person", false, _toggle_skins)
	var nav: Array[Button] = [_play_btn, _private_btn, gun_range, gunsmith, career, _skins_btn]
	for card in nav:
		stack.add_child(card)
	var last_row := HBoxContainer.new()
	last_row.add_theme_constant_override("separation", 10)
	stack.add_child(last_row)
	_settings_btn = _nav_card("SETTINGS", "", "settings", false, _on_settings)
	var quit := _nav_card("QUIT", "", "exit", false, _on_quit)
	for small: Button in [_settings_btn, quit]:
		small.custom_minimum_size.x = 0
		small.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		last_row.add_child(small)
	nav.append(_settings_btn)
	for i in nav.size():
		var menu_button := nav[i]
		menu_button.focus_neighbor_right = menu_button.get_path_to(_preview_hit)
		if i > 0:
			menu_button.focus_neighbor_top = menu_button.get_path_to(nav[i - 1])
		if i < nav.size() - 1:
			menu_button.focus_neighbor_bottom = menu_button.get_path_to(nav[i + 1])
	_settings_btn.focus_neighbor_right = _settings_btn.get_path_to(quit)
	quit.focus_neighbor_left = quit.get_path_to(_settings_btn)
	quit.focus_neighbor_top = quit.get_path_to(_skins_btn)
	quit.focus_neighbor_right = quit.get_path_to(_preview_hit)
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
	invite.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	invite.accessibility_name = "Invite friends"
	invite.add_theme_font_override("font", _lobby_font(650))
	invite.add_theme_font_size_override("font_size", 42)
	_style_invite(invite)
	invite.pressed.connect(_on_invite)
	_invite_btn = invite
	invite_col.add_child(invite)

	var invite_label := Label.new()
	invite_label.text = "INVITE"
	_invite_caption = invite_label
	invite_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	invite_label.add_theme_font_override("font", _lobby_font(650))
	invite_label.add_theme_font_size_override("font_size", 14)
	invite_label.add_theme_color_override("font_color", Color("FFF3E0"))
	invite_label.add_theme_color_override("font_outline_color", Color(0.15, 0.07, 0.09, 0.55))
	invite_label.add_theme_constant_override("outline_size", 2)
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
	_build_wallpapers(root, _settings_btn)
	quit.focus_neighbor_bottom = quit.get_path_to(_wallpapers_btn)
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
	_signin_box.visibility_changed.connect(_sync_lobby_world)
	_settings_menu = preload("res://scripts/settings_menu.gd").new()
	root.add_child(_settings_menu)
	_settings_menu.dismissed.connect(func() -> void: _settings_btn.grab_focus())
	MENU_FEEDBACK.install(_root, [_customize_box, _wallpapers, _notice_box, _online_box, _private_box, _profile_box, _signin_box, _party_panel, _loadout])
	if not _signin_skip and not Account.signed_in:
		_start_signin()
	elif _return_from_local_games and not Boot.local_zombie_menu_pending and _controller_focus_scope() == _root:
		_return_from_local_games = false
		_private_btn.grab_focus()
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


func _lobby_font(weight: int) -> Font:
	if not _font_cache.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_font_cache[weight] = font
	return _font_cache[weight] as Font


func _lobby_text(value: String, font_size: int, color: Color, weight := 500) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _lobby_font(weight))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _build_lobby_scrim(root: Control) -> void:
	# A lightweight, transparent left-side fade gives type a clean backdrop
	# over any wallpaper, bright or dark.
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.42, 0.76, 1.0])
	fade.colors = PackedColorArray([
		Color(0.06, 0.05, 0.08, 0.80), Color(0.07, 0.05, 0.09, 0.62),
		Color(0.08, 0.06, 0.09, 0.20), Color(0.08, 0.06, 0.09, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = fade
	texture.width = 512
	texture.height = 4
	texture.fill_from = Vector2(0.0, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	var scrim := TextureRect.new()
	scrim.name = "LobbyNavigationScrim"
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.texture = texture
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	scrim.offset_right = 760


## A quiet button in the bottom left corner, and the drawer it opens on the right.
func _build_wallpapers(root: Control, above: Button) -> void:
	_wallpapers_btn = _menu_button("Wallpapers", Vector2(158, 44), 16, false, _open_wallpapers)
	_wallpapers_btn.icon = _nav_icon("picture", Color("FFB98B"))
	_wallpapers_btn.add_theme_constant_override("icon_max_width", 22)
	_wallpapers_btn.add_theme_constant_override("h_separation", 10)
	_wallpapers_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for state: String in ["normal", "hover", "pressed"]:
		_wallpapers_btn.get_theme_stylebox(state).content_margin_left = 16
	_wallpapers_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_wallpapers_btn.offset_left = 64
	_wallpapers_btn.offset_top = -88
	_wallpapers_btn.offset_right = 222
	_wallpapers_btn.offset_bottom = -44
	root.add_child(_wallpapers_btn)
	above.focus_neighbor_bottom = above.get_path_to(_wallpapers_btn)
	_wallpapers_btn.focus_neighbor_top = _wallpapers_btn.get_path_to(above)
	_wallpapers_btn.focus_neighbor_right = _wallpapers_btn.get_path_to(_preview_hit)
	_wallpapers = Wallpapers.new()
	_wallpapers.active = _backdrop.current
	root.add_child(_wallpapers)
	_wallpapers.wanted.connect(_backdrop.show_wallpaper)
	_wallpapers.closed.connect(func() -> void:
		_invite_btn.get_parent().show()
		_wallpapers_btn.grab_focus()
	)


func _open_wallpapers() -> void:
	if _wallpapers.visible:
		_wallpapers.close()
		return
	MENU_FEEDBACK.confirm(_root)
	_end_preview_drag()
	_invite_btn.get_parent().hide()
	_wallpapers.open()


func _nav_frame(fill: Color, edge: Color, tall: bool, primary: bool, bar := 0) -> StyleBoxFlat:
	var frame := StyleBoxFlat.new()
	frame.bg_color = fill
	frame.border_color = edge
	# The bar down the left marks the card that is hovered or open.
	frame.border_width_left = bar
	frame.set_corner_radius_all(8)
	frame.content_margin_left = 64 if tall else 50
	frame.content_margin_right = 44 if tall else 8
	frame.content_margin_top = 0
	frame.content_margin_bottom = 20 if tall else 0
	frame.shadow_color = Color(0.06, 0.02, 0.07, 0.24 if primary else 0.13)
	frame.shadow_size = 5
	frame.shadow_offset = Vector2(0, 3)
	return frame


func _nav_icon(kind: String, color: Color) -> Texture2D:
	var paths := {
		"globe": '<circle cx="16" cy="16" r="12"/><ellipse cx="16" cy="16" rx="5" ry="12"/><path d="M4 16h24M7 9h18M7 23h18"/>',
		"grid": '<rect x="5" y="5" width="9" height="9" rx="2"/><rect x="18" y="5" width="9" height="9" rx="2"/><rect x="5" y="18" width="9" height="9" rx="2"/><rect x="18" y="18" width="9" height="9" rx="2"/>',
		"target": '<circle cx="16" cy="16" r="11"/><circle cx="16" cy="16" r="5"/><path d="M16 1v5M16 26v5M1 16h5M26 16h5"/>',
		"settings": '<path d="M5 8h22M5 16h22M5 24h22"/><circle cx="12" cy="8" r="3" fill="COLOR"/><circle cx="21" cy="16" r="3" fill="COLOR"/><circle cx="10" cy="24" r="3" fill="COLOR"/>',
		"picture": '<rect x="4" y="6" width="24" height="20" rx="3"/><circle cx="11" cy="13" r="2.4"/><path d="M5 23l7-6 5 4 5-6 6 7"/>',
		"wrench": '<path d="M20 5a7 7 0 0 0-6.500 9.500L5 23l4 4 8.500-8.500A7 7 0 0 0 27 12l-4 3-4-1-1-4z"/>',
		"person": '<circle cx="16" cy="10" r="5"/><path d="M6 27c0-6 4-9 10-9s10 3 10 9z"/>',
		"exit": '<path d="M15 5H6v22h9M12 16h16M22 10l6 6-6 6"/>'
	}
	var shape: String = paths.get(kind, "")
	var hex := "#" + color.to_html(false)
	shape = shape.replace("COLOR", hex)
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 32 32"><g fill="none" stroke="%s" stroke-width="2" stroke-linejoin="round" stroke-linecap="round">%s</g></svg>' % [hex, shape]
	var img := Image.new()
	if img.load_svg_from_string(svg, 2.0) != OK:
		return null
	return ImageTexture.create_from_image(img)


func _nav_card(value: String, subtitle: String, icon: String, primary: bool, callback: Callable) -> Button:
	var tall := not subtitle.is_empty()
	var button := Button.new()
	button.text = value
	button.accessibility_name = value
	button.custom_minimum_size = Vector2(352, 84 if primary else (70 if tall else 52))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _lobby_font(750 if primary else 650))
	button.add_theme_font_size_override("font_size", 28 if primary else (20 if tall else 16))
	var ink := Color("33202A") if primary else Color("FFF4E9")
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, ink)
	var normal := _nav_frame(Color("FFB45E") if primary else NAV_FILL, Color("FFB45E"), tall, primary)
	var hover := _nav_frame(Color("FFCB85") if primary else Color("4A2F3D"), Color("FFF4D8") if primary else Color("FFB45E"), tall, primary, 6)
	var down := _nav_frame(Color("F39C4B") if primary else Color("633C46"), Color("FFF4D8"), tall, primary, 6)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("FFF4D8")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(11)
	focus.set_expand_margin_all(3)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", down)
	button.add_theme_stylebox_override("focus", focus)

	var pictogram := TextureRect.new()
	pictogram.texture = _nav_icon(icon, Color("5A2D29") if primary else Color("FFB98B"))
	pictogram.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pictogram.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pictogram.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	button.add_child(pictogram)
	pictogram.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	pictogram.offset_left = 20 if tall else 14
	pictogram.offset_right = 48 if tall else 38
	pictogram.offset_top = -14
	pictogram.offset_bottom = 14
	if tall:
		var description := _lobby_text(subtitle, 14, Color("694438") if primary else Color("D9BAC0"), 500)
		button.add_child(description)
		description.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		description.offset_left = 64
		description.offset_right = -40
		description.offset_top = 48 if primary else 37
		description.offset_bottom = description.offset_top + 22
		var arrow := _lobby_text("›", 29, Color("6A382F") if primary else Color("E5A886"), 600)
		arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		arrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.add_child(arrow)
		arrow.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		arrow.offset_left = -37
		arrow.offset_right = -10
		arrow.offset_top = -18
		arrow.offset_bottom = 18
	button.pressed.connect(callback)
	return button


## Keep a card lit while the panel it opened is showing.
func _mark_nav(card: Button, open: bool) -> void:
	card.add_theme_stylebox_override("normal", _nav_frame(Color("633C46") if open else NAV_FILL, Color("FFB45E"), true, false, 6 if open else 0))


func _menu_button(text: String, size: Vector2, font_size: int, play: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", _lobby_font(650))
	b.add_theme_font_size_override("font_size", font_size)
	var ink := Color("382129") if play else Color("FFF3E5")
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, ink)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("FFBA73") if play else Color("2B202A")
	normal.border_color = Color("FFD9A5") if play else Color("78505B")
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(8)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("FFD095") if play else Color("49303D")
	hover.border_color = Color("FFF0CB") if play else Color("F4B68E")
	var down := hover.duplicate() as StyleBoxFlat
	down.bg_color = Color("F3A367") if play else Color("573843")
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = Color("FFF4D8")
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(9)
	focus.set_expand_margin_all(2)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", down)
	b.add_theme_stylebox_override("focus", focus)
	b.pressed.connect(cb)
	return b


func _style_invite(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("FFF1D7")
	normal.border_color = Color("FFD6A1")
	normal.set_border_width_all(2)
	normal.shadow_color = Color(0.15, 0.04, 0.07, 0.30)
	normal.shadow_size = 8
	normal.shadow_offset = Vector2(0, 4)
	normal.corner_radius_top_left = 42
	normal.corner_radius_top_right = 42
	normal.corner_radius_bottom_left = 42
	normal.corner_radius_bottom_right = 42
	var hover := normal.duplicate()
	hover.bg_color = Color("FFD098")
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.set_corner_radius_all(47)
	focus.set_expand_margin_all(4)
	focus.set_border_width_all(2)
	focus.border_color = Color("FFF4D8")
	b.add_theme_stylebox_override("focus", focus)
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
	if _notice_back and _notice_back.disabled:
		return
	if _notice_box.visible:
		_notice_box.hide()
		_play_btn.grab_focus()


## Put the shown person on the turntable. The last few stay loaded, so going back is instant.
func _show_body() -> void:
	if _body:
		_body.hide()
		_body.process_mode = Node.PROCESS_MODE_DISABLED
	if _bodies.has(_preview_shown):
		_body = _bodies[_preview_shown]
		_bodies.erase(_preview_shown)
		_bodies[_preview_shown] = _body
		_body.process_mode = Node.PROCESS_MODE_INHERIT
		_body.show()
		_apply_trim(_body)
		return
	_body = Node3D.new()
	_bodies[_preview_shown] = _body
	if _bodies.size() > BODIES_KEPT:
		var oldest: String = _bodies.keys()[0]
		_bodies[oldest].queue_free()
		_bodies.erase(oldest)
	_body.set_script(load("res://scripts/mockup_human.gd"))
	_pivot.add_child(_body)
	var tint := "" if _preview_shown == "pace" else _preview_shown
	_body.setup(Boot.player_female, false, "pace" if _preview_shown == "pace" else "drift", tint)
	# The weapon last on the Gunsmith bench, with its saved parts and finish.
	_body.set_weapon(WeaponBuild.bench)
	_apply_trim(_body)
	# Standing with the weapon carried across the chest shows both off best.
	_body.animate(0.0, 0.0, true, true, false, true)
	for mesh in _body.find_children("*", "MeshInstance3D", true, false):
		mesh.layers |= PREVIEW_LIGHT_LAYER


func _build_customize(root: Control) -> void:
	_customize_box = PanelContainer.new()
	_customize_box.name = "SkinGallery"
	_customize_box.visible = false
	# Sit on the right so the lobby character stays fully visible beside the panel.
	_customize_box.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_customize_box.offset_left = -624
	_customize_box.offset_right = -48
	_customize_box.offset_top = 40
	_customize_box.offset_bottom = 40
	_customize_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	var shell := _portrait_frame(Color("211825"), Color("211825"), 0)
	shell.set_corner_radius_all(12)
	shell.set_content_margin_all(20)
	_customize_box.add_theme_stylebox_override("panel", shell)
	root.add_child(_customize_box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	_customize_box.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := _lobby_text("SKINS", 30, Color("FFF3E0"), 800)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var owned := ZombieProgress.SKINS.filter(func(skin: Dictionary) -> bool: return ZombieProgress.unlocked(skin["id"])).size()
	var count := _lobby_text("%d / %d UNLOCKED" % [owned, ZombieProgress.SKINS.size()], 14, Color("FFB45E"), 700)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.size_flags_vertical = Control.SIZE_FILL
	head.add_child(count)
	col.add_child(_build_skin_details())

	var gallery := GridContainer.new()
	gallery.columns = GALLERY_COLUMNS
	gallery.add_theme_constant_override("h_separation", 8)
	gallery.add_theme_constant_override("v_separation", 8)
	col.add_child(gallery)
	for skin in ZombieProgress.SKINS:
		var pick := _make_skin_card(skin)
		gallery.add_child(pick)
		_skin_buttons[skin["id"]] = pick
	col.add_child(_section_label("MILESTONE TRIMS"))
	var trims := HBoxContainer.new()
	trims.name = "MilestoneTrims"
	trims.add_theme_constant_override("separation", 8)
	col.add_child(trims)
	for row in MilestoneCosmetics.MILESTONES:
		var trim_id := String(row["trim"])
		var card := _menu_button(String(row["label"]), Vector2(0, 42), 12, false, _pick_trim.bind(trim_id))
		card.name = "Trim_" + trim_id
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		trims.add_child(card)
		_trim_buttons[trim_id] = card

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	col.add_child(foot)
	_loadout_button = _menu_button("LOADOUT", Vector2(0, 46), 16, false, _loadout.open)
	foot.add_child(_loadout_button)
	foot.add_child(_menu_button("GUNSMITH", Vector2(0, 46), 16, false, _open_gunsmith))
	foot.add_child(_menu_button("DONE", Vector2(0, 46), 16, true, _close_customize))
	for button: Button in foot.get_children():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_refresh_gallery()


## The strip above the cards: the name, outfit and color of whoever is on the turntable.
func _build_skin_details() -> Control:
	var strip := PanelContainer.new()
	var back := _portrait_frame(Color("33253A"), Color("33253A"), 0)
	back.set_content_margin_all(12)
	strip.add_theme_stylebox_override("panel", back)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	strip.add_child(row)
	var swatch := Panel.new()
	swatch.custom_minimum_size = Vector2(10, 44)
	_skin_swatch = _portrait_frame(Color.WHITE, Color.WHITE, 0)
	_skin_swatch.set_corner_radius_all(4)
	swatch.add_theme_stylebox_override("panel", _skin_swatch)
	row.add_child(swatch)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", -2)
	row.add_child(words)
	_skin_title = _lobby_text("", 22, Color("FFF3E0"), 750)
	words.add_child(_skin_title)
	_skin_note = _lobby_text("", 15, Color("D9C3CB"), 500)
	words.add_child(_skin_note)
	var pill := PanelContainer.new()
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_skin_state_box = _pill_style(Color.WHITE)
	_skin_state_box.content_margin_left = 12
	_skin_state_box.content_margin_right = 12
	_skin_state_box.content_margin_top = 4
	_skin_state_box.content_margin_bottom = 5
	pill.add_theme_stylebox_override("panel", _skin_state_box)
	_skin_state = _lobby_text("", 14, Color("33202A"), 750)
	pill.add_child(_skin_state)
	row.add_child(pill)
	return strip


func _section_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Boot.TEXT)
	return label


func _pill_style(fill: Color) -> StyleBoxFlat:
	var pill := StyleBoxFlat.new()
	pill.bg_color = fill
	pill.set_corner_radius_all(4)
	pill.content_margin_left = 6
	pill.content_margin_right = 6
	pill.content_margin_top = 1
	pill.content_margin_bottom = 2
	return pill


func _make_skin_card(skin: Dictionary) -> Button:
	var id := String(skin["id"])
	var card := _menu_button("", Vector2(128, 130), 15, false, _pick_skin.bind(id))
	card.name = "Skin_" + ("drift" if id.is_empty() else id)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	var path := "res://mockup_assets/portraits/crew_%s.png" % ("drift" if id.is_empty() else id)
	if ResourceLoader.exists(path):
		portrait.texture = load(path) as Texture2D
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
	portrait.offset_bottom = -32

	# The outfit's own color runs under its portrait.
	var stripe := ColorRect.new()
	stripe.color = _outfit_color(id)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(stripe)
	stripe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	stripe.offset_left = 3
	stripe.offset_right = -3
	stripe.offset_top = -32
	stripe.offset_bottom = -28

	var name_label := _lobby_text(String(skin["name"]), 14, Color("FFF3E0"), 700)
	name_label.name = "CharacterName"
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	card.add_child(name_label)
	name_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	name_label.offset_left = 10
	name_label.offset_top = -28
	name_label.offset_bottom = -3

	var badge := PanelContainer.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = Vector2(8, 8)
	badge.add_child(_lobby_text("", 11, Color("33202A"), 750))
	card.add_child(badge)
	return card


## A bright version of an outfit's main color, for the cards and the turntable.
func _outfit_color(id: String) -> Color:
	var color: Color = PACE_COLOR if id == "pace" else CrewSkin.member(id)["sleeve"]
	return Color.from_hsv(color.h, minf(color.s * 1.15, 1.0), maxf(color.v, 0.72))


func _portrait_frame(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var frame := StyleBoxFlat.new()
	frame.bg_color = fill
	frame.border_color = edge
	frame.set_border_width_all(width)
	frame.set_corner_radius_all(7)
	return frame


func _wearing(id: String) -> bool:
	return id == ZombieProgress.equipped()


func _unlock_need(skin: Dictionary) -> String:
	return "ROUND %d" % int(skin["round"]) if int(skin["round"]) > 0 else "%d KILLS" % int(skin["kills"])


func _refresh_gallery() -> void:
	for skin in ZombieProgress.SKINS:
		var id := String(skin["id"])
		var pick: Button = _skin_buttons[id]
		var open := ZombieProgress.unlocked(id)
		var equipped := _wearing(id)
		var shown := id == _preview_shown
		(pick.get_node("Portrait") as TextureRect).modulate = Color.WHITE if open else Color(0.58, 0.55, 0.62)
		var badge := pick.get_node("Badge") as PanelContainer
		badge.visible = equipped or not open
		badge.add_theme_stylebox_override("panel", _pill_style(Color("FFB45E") if equipped else Color("191320")))
		var words := badge.get_child(0) as Label
		words.text = "EQUIPPED" if equipped else "LOCKED"
		words.add_theme_color_override("font_color", Color("33202A") if equipped else Color("FFF3E0"))
		badge.reset_size()
		pick.accessibility_name = "%s, %s" % [skin["name"], "equipped" if equipped else ("unlocked" if open else "locked, " + _unlock_need(skin).to_lower())]
		var fill := Color("5A3A45") if shown else Color("33253A")
		var edge := Color("FFB45E") if equipped else (Color("FFF3E0") if shown else Color("33253A"))
		pick.add_theme_stylebox_override("normal", _portrait_frame(fill, edge, 3))
		pick.add_theme_stylebox_override("hover", _portrait_frame(fill.lightened(0.10), edge if equipped or shown else Color("9C7480"), 3))
		pick.add_theme_stylebox_override("pressed", _portrait_frame(fill.lightened(0.16), Color("FFB45E"), 3))
		if shown:
			_skin_title.text = String(skin["name"])
			_skin_note.text = String(skin["note"]) if open else "%s in Zombie Rounds to unlock" % ("Reach round %d" % int(skin["round"]) if int(skin["round"]) > 0 else "Get %d kills" % int(skin["kills"]))
			_skin_swatch.bg_color = _outfit_color(id)
			_skin_state.text = "EQUIPPED" if equipped else "LOCKED"
			_skin_state.add_theme_color_override("font_color", Color("33202A") if equipped else Color("FFF3E0"))
			_skin_state_box.bg_color = Color("FFB45E") if equipped else Color("191320")
	_refresh_trims()


func _refresh_trims() -> void:
	MilestoneCosmetics.load_saved()
	for trim_id: String in _trim_buttons:
		var card: Button = _trim_buttons[trim_id]
		var open := MilestoneCosmetics.trim_unlocked(trim_id)
		var worn := MilestoneCosmetics.equipped() == trim_id
		card.disabled = false
		card.modulate = Color.WHITE if open else Color(0.62, 0.58, 0.64)
		card.accessibility_name = "%s, %s" % [card.text, "equipped" if worn else ("unlocked" if open else "locked")]
		var fill := Color("5A3A45") if worn else Color("33253A")
		var edge := Color("FFB45E") if worn else Color("33253A")
		card.add_theme_stylebox_override("normal", _portrait_frame(fill, edge, 3))


func _pick_trim(trim_id: String) -> void:
	if not MilestoneCosmetics.trim_unlocked(trim_id):
		return
	MilestoneCosmetics.wear("" if MilestoneCosmetics.equipped() == trim_id else trim_id)
	_refresh_trims()
	_apply_trim(_body)


func _apply_trim(body: Node3D) -> void:
	if body == null:
		return
	var had := body.get_node_or_null(^"MilestoneTrim")
	if had:
		had.queue_free()
	var trim := MilestoneCosmetics.equipped()
	if trim == "":
		return
	var badge := TrophyLook.badge_mesh(MilestoneCosmetics.tint_of(trim))
	badge.position = Vector3(0.16, 1.28, 0.12)
	body.add_child(badge)


## Wear an unlocked skin, or just look at a locked one on the turntable.
func _pick_skin(id: String) -> void:
	if ZombieProgress.unlocked(id) and not _wearing(id):
		ZombieProgress.equip(id)
		ZombieProgress.save()
	_show_skin(id)


func _show_skin(id: String) -> void:
	if id == _preview_shown:
		_refresh_gallery()
		return
	_preview_shown = id
	_refresh_gallery()
	_stage.show_outfit(_outfit_color(id), true)
	if not _bodies.has(id):
		# Loading someone new takes a moment. Draw the card and the turntable's color first.
		await get_tree().process_frame
		await get_tree().process_frame
		if id != _preview_shown:
			return
	_show_body()
	# The new outfit arrives part-way round and swings to the front.
	_preview_yaw = PREVIEW_FRONT
	_preview_rest = 0.0
	_pivot.rotation.y = PREVIEW_FRONT - SWAP_TURN


func _toggle_skins() -> void:
	if _customize_box.visible:
		_close_customize()
	else:
		_open_customize()
		_customize_return = _skins_btn


func _open_customize() -> void:
	MENU_FEEDBACK.confirm(_root)
	_hide_notice()
	if _wallpapers:
		_wallpapers.close()
	_customize_return = _preview_hit
	_customize_box.visible = true
	_mark_nav(_skins_btn, true)
	_preview_rest = 0.0
	_invite_btn.get_parent().hide()
	_preview_hit.focus_mode = Control.FOCUS_NONE
	_end_preview_drag()
	(_skin_buttons[ZombieProgress.equipped()] as Button).grab_focus()


func _close_customize() -> void:
	var was_visible := _customize_box.visible or _loadout.visible
	_customize_box.visible = false
	_loadout.hide()
	if was_visible:
		_mark_nav(_skins_btn, false)
		_show_skin(ZombieProgress.equipped())
		_preview_yaw = PREVIEW_FRONT
		_invite_btn.get_parent().show()
		_preview_hit.focus_mode = Control.FOCUS_ALL
		_end_preview_drag()
		_customize_return.grab_focus()


func _restore_loadout_focus() -> void:
	_sync_lobby_world()
	if not _loadout.visible and _customize_box.visible:
		_loadout_button.grab_focus()


func _sync_lobby_world() -> void:
	# Both the inspection viewer and the opaque account screen cover the
	# lobby completely. Keep the separate inspection SubViewport independent.
	var covered := _loadout.visible or (is_instance_valid(_signin_box) and _signin_box.visible)
	if covered:
		if not _loadout_world_suspended:
			_loadout_parent_viewport = get_viewport()
			_loadout_prior_disable_3d = _loadout_parent_viewport.disable_3d
			_loadout_prior_world_mode = _world.process_mode
			_loadout_world_suspended = true
			_world.process_mode = Node.PROCESS_MODE_DISABLED
			_loadout_parent_viewport.disable_3d = true
	else:
		_resume_lobby_world()


func _resume_lobby_world() -> void:
	if not _loadout_world_suspended:
		return
	_loadout_world_suspended = false
	if is_instance_valid(_loadout_parent_viewport):
		_loadout_parent_viewport.disable_3d = _loadout_prior_disable_3d
	if is_instance_valid(_world):
		_world.process_mode = _loadout_prior_world_mode


func _exit_tree() -> void:
	# Never leave the shared viewport disabled when changing scenes.
	_resume_lobby_world()


func _on_play() -> void:
	if _private_from_local_games and _private_box.visible:
		return
	_close_private()
	# ONLINE MMO is the shared online globe world. If the online server is not reachable,
	# the same globe still opens, solo.
	if _online_busy:
		return
	_online_busy = true
	# The answer to the click comes first. Everything after this may take its time.
	Joining.open()
	await Joining.drawn()
	if not is_inside_tree():
		return
	if Account.signed_in and not Account.account_id.is_empty() and Net.auto_action != "play":
		var identity := Account.account_id
		var result := await Account.social_request("social", {"place":"menu", "partyLaunch":1})
		if not is_inside_tree() or identity != Account.account_id:
			_online_busy = false
			Joining.close()
			return
		if not result.get("ok",false) and not _party_state.is_empty():
			_online_busy = false
			Joining.close()
			_show_notice("Couldn't check your party. Try again, or use Local Games offline.")
			return
		var state: Variant = result.get("body",{}).get("party")
		if state is Dictionary and state.get("members",[]).size() > 1:
			_online_busy = false
			Joining.close()
			if str(state.get("leader","")) != identity:
				_show_notice("Your party leader chooses the game. Stay in the lobby to join together.")
			else:
				_launch_party("mmo")
			return
	Joining.tell(Joining.Stage.CONNECTING)
	if _online_status:
		_online_status.text = "Joining the online world..."
	if Net.auto_action == "play" and not Account.checked and Account.has_saved_session():
		# Started from the command line, so the sign-in box never asked. The dedicated world only
		# lets in a signed-in player.
		await Account.restore()
		if not is_inside_tree():
			return
	Net.entered.connect(_on_entered)
	Net.enter_shared()


func _on_gun_range() -> void:
	if _online_busy:
		return
	Boot.range_mode = "free"
	get_tree().change_scene_to_file("res://scenes/gun_range.tscn")


func _open_gunsmith() -> void:
	if _online_busy:
		return
	WeaponBuild.open_from("lobby")
	get_tree().change_scene_to_file("res://scenes/gunsmith.tscn")


func _open_career() -> void:
	var overlay := Career.ensure_overlay()
	if overlay.is_node_ready():
		overlay.show_career()
	else:
		overlay.ready.connect(overlay.show_career, CONNECT_ONE_SHOT)


func _on_private() -> void:
	if not _online_busy:
		_return_from_local_games = true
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
	if _private_box == null or not _private_box.visible or (_online_busy and _private_back.disabled):
		return
	if Net.entered.is_connected(_on_private_entered):
		Net.entered.disconnect(_on_private_entered)
		Net.leave()
		_private_set_busy(false)
	_private_box.hide()
	_private_status.text = _private_intro()
	if _private_from_local_games:
		_private_from_local_games = false
		get_tree().change_scene_to_file("res://scenes/range_select.tscn")
	else:
		_private_btn.grab_focus()


func _build_private(root: Control) -> void:
	_private_box = PanelContainer.new()
	_private_box.set_anchors_preset(Control.PRESET_CENTER)
	_private_box.offset_left = -260
	_private_box.offset_top = -180
	_private_box.offset_right = 260
	_private_box.offset_bottom = 180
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
	_private_status.text = _private_intro()
	_private_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_private_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_private_status)
	_private_solo = _menu_button("PLAY SOLO", Vector2(0, 53), 18, true, _solo_private)
	col.add_child(_private_solo)
	_private_host = _menu_button("PLAY WITH PARTY", Vector2(0, 48), 18, false, _host_private)
	col.add_child(_private_host)
	_private_invite = _menu_button("INVITE FRIENDS / PARTY", Vector2(0, 45), 16, false, _invite_from_private)
	col.add_child(_private_invite)
	_private_back = _menu_button("BACK", Vector2(0, 43), 16, false, _close_private)
	col.add_child(_private_back)


func _private_intro() -> String:
	var best := "Best round %d. " % ZombieProgress.best_round if ZombieProgress.best_round > 0 else ""
	return best + "Choose a solo map, or invite friends in the lobby and have your party leader launch co-op on Depot."


func _private_set_busy(busy: bool) -> void:
	_online_busy = busy
	_private_host.disabled = busy
	_private_invite.disabled = busy
	_private_solo.disabled = busy
	_private_back.disabled = busy


func _auto_private() -> void:
	_open_private()
	if Net.auto_action == "private_solo":
		_solo_private()
	else:
		var valid := RegEx.new()
		valid.compile("^[A-Z0-9]{8}$")
		if valid.search(Net.auto_room) != null:
			_start_private(Net.auto_room, Net.auto_action == "private_host")


func _invite_from_private() -> void:
	if _online_busy:
		return
	_private_from_local_games = false
	_private_box.hide()
	if Account.signed_in and not Account.account_id.is_empty():
		_party_panel.active = true
		_party_panel.open()
	else:
		_open_online()


func _host_private() -> void:
	_launch_party("zombies")


func _party_feedback(text: String) -> void:
	if _private_box.visible:
		_private_status.text = text
	else:
		_show_notice(text)


func _launch_party(mode: String) -> void:
	if _online_busy:
		return
	if not Account.signed_in or Account.account_id.is_empty():
		_party_feedback("Sign in and invite friends from the lobby first.")
		return
	var identity := Account.account_id
	_private_set_busy(true)
	_party_feedback("Preparing the party match...")
	if not _private_box.visible:
		_notice_back.disabled = true
	var response := await Account.social_request("party/launch", {"op":"start","mode":mode})
	if not is_inside_tree():
		return
	_notice_back.disabled = false
	if identity != Account.account_id:
		_private_set_busy(false)
		return
	if not response.get("ok",false):
		_private_set_busy(false)
		var reason := str(response.get("body",{}).get("error",""))
		match reason:
			"not_leader": _party_feedback("Invite a friend or let your party leader choose Play with Party.")
			"no_party": _party_feedback("Invite at least one friend into the lobby first.")
			"party_not_ready": _party_feedback("One of your party members is away or in a game. Wait for everyone to return to the lobby.")
			_: _party_feedback("Party matchmaking isn't available yet. Solo games still work.")
		return
	var launch: Variant = response.get("body",{}).get("launch")
	if launch is Dictionary and launch.get("host",false):
		_connect_party(launch)
	else:
		_private_set_busy(false)
		_party_feedback("Could not prepare the party. Try again.")


func _party_launch_received(launch: Dictionary) -> void:
	if _online_busy or _signin_box.visible or _settings_menu.visible or _customize_box.visible or _loadout.visible or _profile_box.visible or launch.get("host",true):
		return
	if not Account.signed_in or Net.party_attempts.has(str(launch.get("id",""))):
		return
	_connect_party(launch)


func _connect_party(launch: Dictionary) -> void:
	var id := str(launch.get("id",""))
	var mode := str(launch.get("mode",""))
	if id.length() != 32 or mode not in ["mmo","zombies"] or int(launch.get("expected",0)) < 2 or int(launch.get("expected",0)) > 4:
		_private_set_busy(false)
		_party_feedback("Invalid party match. Try again from the lobby.")
		return
	Net.remember_party_attempt(id)
	_party_launch = launch.duplicate()
	_private_set_busy(true)
	if _party_panel.visible:
		_party_panel.dismiss()
	_party_feedback("Joining your party...")
	if not _private_box.visible:
		_notice_back.disabled = true
	Net.entered.connect(_on_party_entered)
	if mode == "zombies":
		Net.enter_party(launch)
		return
	Joining.open(Joining.Stage.CONNECTING)
	await Joining.drawn()
	Net.enter_shared()


func _on_party_entered(online: bool) -> void:
	if Net.entered.is_connected(_on_party_entered):
		Net.entered.disconnect(_on_party_entered)
	var launch := _party_launch.duplicate()
	var mode := str(launch.get("mode",""))
	var identity := Account.account_id
	if online and mode == "mmo":
		var spawn_ready := await Net.prepare_mmo_spawn(str(launch.get("id","")))
		online = spawn_ready and Net.is_online() and identity == Account.account_id
	if online and launch.get("host",false):
		var response := await Account.social_request("party/launch", {"op":"ready","id":launch.get("id","")})
		online = response.get("ok",false) and identity == Account.account_id and Net.is_online()
	if not is_inside_tree():
		return
	_party_launch.clear()
	_notice_back.disabled = false
	_private_set_busy(false)
	if not online:
		Joining.close()
		Net.leave()
		if launch.get("host",false):
			Account.social_request("party/launch", {"op":"cancel","id":launch.get("id","")})
		_party_feedback("Could not join the party match. Have the leader try again.")
		return
	Net.party_launch_id = str(launch.get("id",""))
	if launch.get("host",false):
		Net.party_launch_owner = identity
	Account.social_request("social", {"place":"world"})
	if mode == "zombies":
		get_tree().change_scene_to_file("res://scenes/private_match.tscn")
	else:
		_enter_world()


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
			_private_status.text = "Could not open the private test session."
		else:
			_private_status.text = "No host found for the private test session."
		Net.leave()
		return
	get_tree().change_scene_to_file("res://scenes/private_match.tscn")


func _solo_private() -> void:
	if _online_busy:
		return
	Net.leave()
	var rotation := preload("res://scripts/map_rotation.gd")
	rotation.pending_mode="zombies"
	if Net.auto_action=="private_solo":
		rotation.choose("depot")
		get_tree().change_scene_to_file("res://scenes/private_match.tscn")
		return
	get_tree().change_scene_to_file("res://scenes/map_select.tscn")


func _on_settings() -> void:
	if _signin_box.visible or _settings_menu.visible:
		return
	_end_preview_drag()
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
	_online_status.text = "Link copied! Send it to your friend. They download Xenia, choose PLAY, and you both meet in the same world."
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
	_online_status.text = "Link copied! Send it to your friend. They download Xenia, choose PLAY, and you both meet in the same world."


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
	if online and not await Net.prepare_mmo_spawn():
		Net.leave()
		_online_busy = false
		Joining.close()
		_show_notice("Could not load your MMO spawn. Try again so you return to the right place.")
		return
	if not is_inside_tree():
		return
	_enter_world()


## Over to the online world, behind the loading screen. play.tscn takes the screen down itself.
func _enter_world() -> void:
	Joining.open(Joining.Stage.LOADING)
	await Joining.drawn()
	if not is_inside_tree():
		return
	if get_tree().change_scene_to_file("res://scenes/play.tscn") == OK:
		return
	Joining.close()
	Net.leave()
	_online_busy = false
	_show_notice("Could not open the online world. Try again.")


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


func _signin_surface(fill: Color, edge: Color, radius: int, padding: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	return style


func _build_signin(root: Control) -> void:
	_signin_dim = ColorRect.new()
	_signin_dim.color = Color("1B1421")
	_signin_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_signin_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_signin_dim.hide()
	root.add_child(_signin_dim)
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color("512B40"), Color("211823"), Color("17151F")])
	grad.offsets = PackedFloat32Array([0.0, 0.46, 1.0])
	var wash := GradientTexture2D.new()
	wash.gradient = grad
	wash.fill_from = Vector2(0.05, 0.02)
	wash.fill_to = Vector2(0.94, 0.92)
	var atmosphere := TextureRect.new()
	atmosphere.texture = wash
	atmosphere.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	atmosphere.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_signin_dim.add_child(atmosphere)
	atmosphere.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_signin_box = PanelContainer.new()
	_signin_box.name = "SignInPanel"
	_signin_box.set_anchors_preset(Control.PRESET_CENTER)
	_signin_box.offset_left = -540
	_signin_box.offset_top = -290
	_signin_box.offset_right = 540
	_signin_box.offset_bottom = 290
	var shell := _signin_surface(Color("281E29"), Color("76535D"), 16, 12)
	shell.shadow_color = Color(0, 0, 0, 0.30)
	shell.shadow_size = 20
	shell.shadow_offset = Vector2(0, 8)
	_signin_box.add_theme_stylebox_override("panel", shell)
	_signin_box.hide()
	root.add_child(_signin_box)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	_signin_box.add_child(row)
	var hero := PanelContainer.new()
	hero.custom_minimum_size.x = 390
	var art_style := _signin_surface(Color("442736"), Color("8E5861"), 12, 30)
	hero.add_theme_stylebox_override("panel", art_style)
	row.add_child(hero)
	var identity := VBoxContainer.new()
	identity.add_theme_constant_override("separation", 5)
	hero.add_child(identity)
	identity.add_child(_lobby_text("XENIA   /   PLAYER ACCESS", 14, Color("FFBA73"), 700))
	identity.add_child(_lobby_text("XENIA", 64, Color("FFF3E0"), 850))
	var emblem := TextureRect.new()
	emblem.custom_minimum_size = Vector2(290, 236)
	emblem.size_flags_vertical = Control.SIZE_EXPAND_FILL
	emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var svg := """<svg xmlns="http://www.w3.org/2000/svg" width="320" height="250" viewBox="0 0 320 250">
	<circle cx="160" cy="125" r="99" fill="#58303e" stroke="#b8746b" stroke-width="1.4"/>
	<circle cx="160" cy="125" r="83" fill="#482836" stroke="#ffba73" stroke-width="2"/>
	<ellipse cx="160" cy="125" rx="51" ry="83" fill="none" stroke="#b6756a" stroke-width="1.1"/>
	<ellipse cx="160" cy="125" rx="20" ry="83" fill="none" stroke="#b6756a" stroke-width="1"/>
	<ellipse cx="160" cy="125" rx="83" ry="35" fill="none" stroke="#b6756a" stroke-width="1.1"/>
	<path d="M80 105 H240 M80 145 H240 M160 42 V208" stroke="#b6756a" stroke-width="1" opacity=".7"/>
	<ellipse cx="160" cy="125" rx="140" ry="42" fill="none" stroke="#ffd49d" stroke-width="2.3" transform="rotate(-29 160 125)"/>
	<circle cx="271" cy="62" r="6" fill="#ffba73"/><circle cx="67" cy="188" r="3" fill="#ffe8c5"/>
	</svg>"""
	var art_image := Image.new()
	if art_image.load_svg_from_string(svg, 1.5) == OK:
		emblem.texture = ImageTexture.create_from_image(art_image)
	identity.add_child(emblem)
	identity.add_child(_lobby_text("Your world starts here.", 24, Color("FFF3E0"), 750))
	var promise := _lobby_text("Sign in to choose your character, explore the world and play with friends.", 17, Color("DCC1BE"))
	promise.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	identity.add_child(promise)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 25)
	row.add_child(margin)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 11)
	margin.add_child(col)
	_signin_stage = _lobby_text("", 14, Color("FFBA73"), 700)
	col.add_child(_signin_stage)
	_signin_title = _lobby_text("", 38, Color("FFF3E0"), 800)
	col.add_child(_signin_title)
	_signin_hint = _lobby_text("", 18, Color("D1BEC3"))
	_signin_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_signin_hint.custom_minimum_size.y = 50
	col.add_child(_signin_hint)

	_signin_field = _lobby_text("", 13, Color("E8CDD0"), 700)
	col.add_child(_signin_field)
	_signin_input = LineEdit.new()
	_signin_input.custom_minimum_size.y = 56
	_signin_input.add_theme_font_override("font", _lobby_font(550))
	_signin_input.add_theme_font_size_override("font_size", 21)
	_signin_input.add_theme_color_override("font_color", Color("FFF3E0"))
	_signin_input.add_theme_color_override("font_placeholder_color", Color("A99CA9"))
	_signin_input.add_theme_color_override("caret_color", Color("FFBA73"))
	_signin_input.add_theme_color_override("selection_color", Color("805260"))
	_signin_input.add_theme_stylebox_override("normal", _signin_surface(Color("1C1721"), Color("775861"), 8, 13))
	var focus := _signin_surface(Color.TRANSPARENT, Color("FFBA73"), 8)
	focus.draw_center = false
	focus.set_border_width_all(2)
	_signin_input.add_theme_stylebox_override("focus", focus)
	_signin_input.add_theme_stylebox_override("read_only", _signin_surface(Color("211B26"), Color("56434C"), 8, 13))
	_signin_input.text_submitted.connect(func(_t: String) -> void: _signin_submit())
	col.add_child(_signin_input)
	_signin_status = _lobby_text("", 16, Color("FFCD8C"), 650)
	_signin_status.custom_minimum_size.y = 44
	_signin_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_signin_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	col.add_child(_signin_status)
	_signin_progress = ProgressBar.new()
	_signin_progress.show_percentage = false
	_signin_progress.indeterminate = true
	_signin_progress.custom_minimum_size.y = 6
	_signin_progress.add_theme_stylebox_override("background", _signin_surface(Color("1B1720"), Color("4B3742"), 4))
	_signin_progress.add_theme_stylebox_override("fill", _signin_surface(Color("FFBA73"), Color("FFBA73"), 4))
	_signin_progress.hide()
	col.add_child(_signin_progress)

	_signin_go = _menu_button("Continue", Vector2(0, 56), 20, true, _signin_submit)
	col.add_child(_signin_go)
	_signin_secondary = HBoxContainer.new()
	_signin_secondary.add_theme_constant_override("separation", 12)
	col.add_child(_signin_secondary)
	_signin_again = _menu_button("Send a new code", Vector2(0, 44), 16, false, _signin_resend)
	_signin_again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_signin_secondary.add_child(_signin_again)
	_signin_back = _menu_button("Different email", Vector2(0, 44), 16, false, _signin_change_email)
	_signin_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_signin_secondary.add_child(_signin_back)
	for button: Button in [_signin_go, _signin_again, _signin_back]:
		button.add_theme_stylebox_override("disabled", _signin_surface(Color("463742"), Color("5B4853"), 8))
		button.add_theme_color_override("font_disabled_color", Color("B0A0AB"))
	col.add_child(_lobby_text("EMAIL SIGN-IN   /   NO PASSWORD REQUIRED", 12, Color("AC98A3"), 650))


func _signin_feedback(message: String, success: bool = false) -> void:
	_signin_status.text = message
	_signin_status.add_theme_color_override("font_color", Color("AFE2BF") if success else Color("FFCD8C"))


func _signin_focus() -> void:
	if _signin_step == "checking" or _signin_go.disabled:
		_signin_input.focus_mode = Control.FOCUS_NONE
		var current := get_viewport().gui_get_focus_owner()
		if current != null:
			current.release_focus()
		_signin_box.focus_mode = Control.FOCUS_ALL
		_signin_box.focus_next = NodePath(".")
		_signin_box.focus_previous = NodePath(".")
		for i in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			_signin_box.set_focus_neighbor(i, NodePath("."))
		_signin_box.grab_focus()
		return
	_signin_box.focus_mode = Control.FOCUS_NONE
	_signin_input.focus_mode = Control.FOCUS_ALL
	var items: Array[Control] = [_signin_input, _signin_go]
	if _signin_step == "code":
		items.append(_signin_again)
		items.append(_signin_back)
	_profile_focus_loop(items)
	_signin_input.grab_focus()


func _update_party_caption() -> void:
	var members: Array = _party_state.get("members",[])
	if members.size() > 1:
		_invite_caption.text = "PARTY %d/4\n%s" % [members.size(), "LEADER" if _party_state.get("leader","") == Account.account_id else "MEMBER"]
	else:
		_invite_caption.text = "INVITE  %d" % _party_badges if _party_badges > 0 else "INVITE"


func _build_party_panel(root: Control) -> void:
	_party_panel = preload("res://scripts/lobby_party.gd").new()
	root.add_child(_party_panel)
	_party_panel.badge_changed.connect(func(count: int) -> void:
		_party_badges = count
		_update_party_caption()
	)
	_party_panel.party_state_changed.connect(func(state: Dictionary) -> void:
		_party_state = state
		_update_party_caption()
	)
	_party_panel.party_launch_received.connect(func(launch: Dictionary) -> void: _party_launch_received.call_deferred(launch))
	# Party badge and party state share the persistent lobby caption.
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
	_profile_box.custom_minimum_size.x = 366.0
	_profile_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_profile_box.offset_left = -414
	_profile_box.offset_right = -48
	_profile_box.offset_top = 96
	var style := _panel_style()
	style.bg_color = Color("261C27")
	style.border_color = Color("98675E")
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
	_profile_summary.add_child(_lobby_text("XENIA  /  ACCOUNT", 13, Color("FFD0A3"), 650))
	var card := PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color("362A36")
	card_style.border_color = Color("76545F")
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(10)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		card_style.set_content_margin(side, 13)
	card.add_theme_stylebox_override("panel", card_style)
	_profile_summary.add_child(card)
	var identity := HBoxContainer.new()
	identity.add_theme_constant_override("separation", 12)
	card.add_child(identity)
	var avatar := PanelContainer.new()
	avatar.custom_minimum_size = Vector2(48, 48)
	var avatar_style := StyleBoxFlat.new()
	avatar_style.bg_color = Color("58404A")
	avatar_style.border_color = Color("FFBA73")
	avatar_style.set_border_width_all(1)
	avatar_style.set_corner_radius_all(24)
	avatar.add_theme_stylebox_override("panel", avatar_style)
	identity.add_child(avatar)
	_profile_initial = _lobby_text("", 23, Color("FFF3E0"), 750)
	_profile_initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_profile_initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.add_child(_profile_initial)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	identity.add_child(copy)
	_profile_name = _lobby_text("", 24, Color("FFF3E0"), 750)
	_profile_name.clip_text = true
	_profile_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	copy.add_child(_profile_name)
	copy.add_child(_lobby_text("SIGNED IN", 12, Color("AFE2BF"), 700))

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
	_profile_done = _menu_button("DONE", Vector2(0, 42), 15, true, _close_profile)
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
	_rename_input.add_theme_font_override("font", _lobby_font(650))
	_rename_input.add_theme_font_size_override("font_size", 18)
	_rename_input.add_theme_color_override("font_color", Color("FFF3E0"))
	_rename_input.add_theme_color_override("font_placeholder_color", Color("BBA3AE"))
	var entry_style := StyleBoxFlat.new()
	entry_style.bg_color = Color("1F1822")
	entry_style.border_color = Color("76545F")
	entry_style.set_border_width_all(1)
	entry_style.set_corner_radius_all(8)
	entry_style.content_margin_left = 12
	_rename_input.add_theme_stylebox_override("normal", entry_style)
	var focus_style := entry_style.duplicate() as StyleBoxFlat
	focus_style.border_color = Color("FFBA73")
	_rename_input.add_theme_stylebox_override("focus", focus_style)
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
	var worn := Career.equipped_title_label()
	_account_label.text = Account.player_name if worn == "" else "%s  ·  %s" % [Account.player_name, worn]
	_profile_name.text = Account.player_name
	_profile_initial.text = Account.player_name.substr(0, 1).to_upper() if not Account.player_name.is_empty() else "?"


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
	_signin_feedback("")
	_signin_input.text = ""
	_signin_go.disabled = false
	_signin_again.disabled = false
	_signin_back.disabled = false
	_signin_input.editable = true
	_signin_again.hide()
	_signin_back.hide()
	_signin_secondary.hide()
	_signin_progress.hide()
	_signin_go.show()
	_signin_input.show()
	_signin_field.show()
	_signin_input.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_signin_input.add_theme_font_size_override("font_size", 21)
	match step:
		"checking":
			_signin_stage.text = "WELCOME BACK"
			_signin_title.text = "Signing you in"
			_signin_hint.text = "Checking this device for a saved Xenia account."
			_signin_input.hide()
			_signin_field.hide()
			_signin_go.hide()
			_signin_progress.show()
			_signin_feedback("Restoring your session...")
		"email":
			_signin_stage.text = "01  /  EMAIL"
			_signin_title.text = "Welcome to Xenia"
			_signin_hint.text = "Enter your email. We will send you a 6-digit sign-in code."
			_signin_field.text = "EMAIL ADDRESS"
			_signin_input.placeholder_text = "you@example.com"
			_signin_input.max_length = 254
			_signin_input.secret = false
			_signin_go.text = "Send code"
		"code":
			_signin_stage.text = "02  /  VERIFY"
			_signin_title.text = "Check your inbox"
			var display_email := _signin_email if _signin_email.length() <= 72 else _signin_email.left(32) + "..." + _signin_email.right(32)
			_signin_hint.text = "We sent a 6-digit code to %s. It works for 10 minutes." % display_email
			_signin_field.text = "VERIFICATION CODE"
			_signin_input.placeholder_text = "000000"
			_signin_input.max_length = 6
			_signin_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
			_signin_input.add_theme_font_size_override("font_size", 27)
			_signin_go.text = "Sign in"
			_signin_secondary.show()
			_signin_again.show()
			_signin_back.show()
		"name":
			_signin_stage.text = "03  /  NEW PLAYER"
			_signin_title.text = "Choose your username"
			_signin_hint.text = "This is the name other players see. 3 to 16 characters."
			_signin_field.text = "USERNAME"
			_signin_input.placeholder_text = "Your player name"
			_signin_input.max_length = 16
			_signin_go.text = "Enter Xenia"
	_signin_focus()


func _signin_busy(on: bool, text: String = "") -> void:
	_signin_go.disabled = on
	_signin_again.disabled = on
	_signin_back.disabled = on
	_signin_input.editable = not on
	_signin_progress.visible = on
	if text != "":
		_signin_feedback(text)
	_signin_focus()


func _signin_submit() -> void:
	if _signin_go.disabled or not _signin_box.visible:
		return
	var value := _signin_input.text.strip_edges()
	match _signin_step:
		"email":
			if not value.contains("@") or not value.contains("."):
				_signin_feedback("Enter your email address.")
				return
			_signin_busy(true, "Sending your code...")
			var res: Dictionary = await Account.request_code(value)
			_signin_busy(false)
			if res["ok"]:
				_signin_email = value.to_lower()
				_show_signin_step("code")
			else:
				_signin_feedback(res["message"])
		"code":
			if value.length() != 6 or not value.is_valid_int():
				_signin_feedback("Type the 6-digit code from the email.")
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
				_signin_feedback(res["message"])
		"name":
			if value.length() < 3:
				_signin_feedback("Use 3 to 16 letters, numbers, spaces, _ or -.")
				return
			_signin_busy(true, "Saving your name...")
			var res: Dictionary = await Account.verify(_signin_email, _signin_code, value)
			_signin_busy(false)
			if res["ok"]:
				_finish_signin()
			else:
				_signin_feedback(res["message"])
				if String(res["message"]).begins_with("That code"):
					_show_signin_step("code")
					_signin_feedback(res["message"])


func _signin_resend() -> void:
	_signin_busy(true, "Sending a new code...")
	var res: Dictionary = await Account.request_code(_signin_email)
	_signin_busy(false)
	_signin_input.text = ""
	_signin_feedback("New code sent." if res["ok"] else res["message"], bool(res["ok"]))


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



