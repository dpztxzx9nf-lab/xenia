extends Node

var _notice: Label
var _notice_box: PanelContainer
var _world: Node3D
var _body: Node3D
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
var _signout_btn: Button
var _signin_skip := false  # builder checks that drive the lobby from the command line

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
	if _signin_box and _signin_box.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		if _private_box and _private_box.visible:
			_close_private()
		elif _online_box and _online_box.visible:
			_close_online()
		elif _loadout.visible:
			_loadout.hide()
		elif _customize_box and _customize_box.visible:
			_close_customize()
		elif _notice_box.visible:
			_notice_box.visible = false
		else:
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

	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.current = true
	cam.position = Vector3(1.4, 1.55, 4.4)
	world_root.add_child(cam)
	cam.look_at(Vector3(1.4, 1.05, 0.0), Vector3.UP)


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	_root = root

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

	stack.add_child(_menu_button("PLAY", Vector2(300, 76), 30, true, _on_play))
	stack.add_child(_menu_button("PRIVATE MATCH", Vector2(300, 58), 18, false, _on_private))
	stack.add_child(_menu_button("GUN RANGE", Vector2(300, 58), 18, false, _on_gun_range))
	stack.add_child(_menu_button("Customize", Vector2(300, 58), 18, false, _open_customize))
	stack.add_child(_menu_button("SETTINGS", Vector2(300, 58), 18, false, _on_settings))
	stack.add_child(_menu_button("QUIT", Vector2(300, 58), 18, false, _on_quit))

	var invite_col := VBoxContainer.new()
	invite_col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	invite_col.offset_left = -180
	invite_col.offset_top = -250
	invite_col.offset_right = -96
	invite_col.offset_bottom = -150
	invite_col.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(invite_col)

	var invite := Button.new()
	invite.text = "+"
	invite.custom_minimum_size = Vector2(84, 84)
	invite.add_theme_font_size_override("font_size", 44)
	_style_invite(invite)
	invite.pressed.connect(_on_invite)
	invite_col.add_child(invite)

	var invite_label := Label.new()
	invite_label.text = "INVITE"
	invite_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	invite_label.add_theme_font_size_override("font_size", 15)
	invite_label.add_theme_color_override("font_color", Color.WHITE)
	invite_col.add_child(invite_label)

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

	var back := _menu_button("BACK", Vector2(160, 46), 16, false, _hide_notice)
	notice_col.add_child(back)
	_build_customize(root)
	root.add_child(_loadout)
	_loadout.visibility_changed.connect(_restore_loadout_focus)
	for arg in OS.get_cmdline_user_args():
		if arg == "customize-open":
			_open_customize()
	_build_online(root)
	_build_private(root)
	_build_account_badge(root)
	_build_signin(root)
	if not _signin_skip:
		_start_signin()
	# Coming back from an online game ends the session.
	if Net.is_online() and Net.auto_action == "":
		Net.leave()
	if Net.auto_action == "play":
		_on_play()
	elif Net.auto_action == "lobby":
		_open_online()
	elif Net.auto_action in ["private_host", "private_join", "private_solo"]:
		_auto_private.call_deferred()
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


func _hide_notice() -> void:
	_notice_box.visible = false


func _show_body(world_root: Node3D) -> void:
	if _body:
		_body.queue_free()
		_body = null
	_body = Node3D.new()
	_body.set_script(load("res://scripts/mockup_human.gd"))
	_body.position = Vector3(1.4, 0.0, 0.0)
	_body.rotation_degrees.y = 200.0
	world_root.add_child(_body)
	_body.setup(Boot.player_female)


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


func _close_customize() -> void:
	_customize_box.visible = false
	_loadout.hide()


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
	_close_private()
	# PLAY is the shared online globe world. If the online server is not reachable,
	# the same globe still opens, solo.
	if _online_busy:
		return
	_online_busy = true
	if _online_status:
		_online_status.text = "Joining the online world..."
	Net.entered.connect(_on_entered)
	Net.enter_shared()


func _on_gun_range() -> void:
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")


func _on_private() -> void:
	_open_private()


func _open_private() -> void:
	if _online_busy:
		return
	_hide_notice()
	_close_customize()
	_close_online()
	_private_box.show()
	_private_host.grab_focus()


func _close_private() -> void:
	if _private_box == null or not _private_box.visible:
		return
	if Net.entered.is_connected(_on_private_entered):
		Net.entered.disconnect(_on_private_entered)
		Net.leave()
		_private_set_busy(false)
	_private_box.hide()
	_private_status.text = "Host for a room code, or enter a friend's code."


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
	title.text = "PRIVATE MATCH  /  ZOMBIE ROUNDS"
	title.add_theme_font_size_override("font_size", 24)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	_private_status = Label.new()
	_private_status.text = "Host for a room code, or enter a friend's code."
	_private_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_private_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_private_status)
	_private_host = _menu_button("HOST PRIVATE MATCH", Vector2(0, 53), 18, true, _host_private)
	col.add_child(_private_host)
	_private_code = LineEdit.new()
	_private_code.placeholder_text = "ROOM CODE"
	_private_code.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_private_code.max_length = 8
	_private_code.custom_minimum_size.y = 44
	_private_code.text_submitted.connect(func(_code: String) -> void: _join_private())
	col.add_child(_private_code)
	_private_join = _menu_button("JOIN PRIVATE MATCH", Vector2(0, 45), 17, false, _join_private)
	col.add_child(_private_join)
	_private_solo = _menu_button("PLAY SOLO", Vector2(0, 45), 17, false, _solo_private)
	col.add_child(_private_solo)
	col.add_child(_menu_button("BACK", Vector2(0, 43), 16, false, _close_private))


func _private_set_busy(busy: bool) -> void:
	_online_busy = busy
	_private_host.disabled = busy
	_private_join.disabled = busy
	_private_solo.disabled = busy
	_private_code.editable = not busy


func _auto_private() -> void:
	_on_private()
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
	_show_notice("SETTINGS is a placeholder in this skeleton.")


func _on_invite() -> void:
	_open_online()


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
	_online_status.text = "Link copied! Send it to your friend. They download Xenia, press PLAY, and you both meet in the same world."
	col.add_child(_online_status)

	var link := Label.new()
	link.text = INVITE_LINK
	link.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	link.add_theme_font_size_override("font_size", 19)
	link.add_theme_color_override("font_color", Color("F2CF7A"))
	col.add_child(link)

	var copy_btn := _menu_button("COPY LINK", Vector2(260, 50), 18, false, _copy_invite_link)
	copy_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(copy_btn)

	var play := _menu_button("PLAY ONLINE", Vector2(260, 56), 20, true, _on_play)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(play)

	var back := _menu_button("BACK", Vector2(160, 44), 16, false, _close_online)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(back)


func _copy_invite_link() -> void:
	DisplayServer.clipboard_set(INVITE_LINK)
	_online_status.text = "Link copied! Send it to your friend. They download Xenia, press PLAY, and you both meet in the same world."


func _open_online() -> void:
	_hide_notice()
	_close_customize()
	_copy_invite_link()
	_online_box.visible = true


func _close_online() -> void:
	_online_box.visible = false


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


func _build_account_badge(root: Control) -> void:
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	col.offset_left = -320
	col.offset_top = 36
	col.offset_right = -48
	col.offset_bottom = 120
	col.alignment = BoxContainer.ALIGNMENT_BEGIN
	root.add_child(col)
	_account_label = Label.new()
	_account_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_account_label.add_theme_font_size_override("font_size", 18)
	_account_label.add_theme_color_override("font_color", Color.WHITE)
	col.add_child(_account_label)
	_signout_btn = _menu_button("SIGN OUT", Vector2(130, 36), 14, false, _on_sign_out)
	_signout_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	col.add_child(_signout_btn)
	_refresh_account_badge()
	Account.changed.connect(_refresh_account_badge)


func _refresh_account_badge() -> void:
	var show := Account.signed_in and not _signin_skip
	_account_label.visible = show
	_signout_btn.visible = show
	_account_label.text = Account.player_name


func _start_signin() -> void:
	_show_signin_step("checking")
	var ok: bool = await Account.restore()
	if ok:
		_signin_box.hide()
		_signin_dim.hide()
		_refresh_account_badge()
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


func _on_sign_out() -> void:
	await Account.sign_out()
	_show_signin_step("email")
