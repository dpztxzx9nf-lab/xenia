extends Node

var _notice: Label
var _notice_box: PanelContainer
var _world: Node3D
var _body: Node3D
var _customize_box: PanelContainer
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

const INVITE_LINK := "https://dl.thinkcore.io/xenia/"

const SHIRT_CHOICES := [Color("1AA6B8"), Color("F56B1A"), Color("E11851"), Color("F7B317"), Color("3DDC84")]
const PANTS_CHOICES := [Color("2A1C2D"), Color("1C2A44"), Color("3A2418"), Color("243028")]


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_world()
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if _private_box and _private_box.visible:
			_close_private()
		elif _online_box and _online_box.visible:
			_close_online()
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
	for arg in OS.get_cmdline_user_args():
		if arg == "customize-open":
			_open_customize()
	_build_online(root)
	_build_private(root)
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
