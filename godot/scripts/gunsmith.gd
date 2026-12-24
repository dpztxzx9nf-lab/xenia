extends Node3D

## Dark 3D workbench for modular rifle builds. Save writes the local loadout,
## then the player can jump straight back to the Gun Range.

const WeaponModel := preload("res://scripts/rifle_mockup.gd")
const Attachments := preload("res://scripts/weapon_attachments.gd")
const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")

const YAW_DEFAULT := -0.72
const PITCH_DEFAULT := -0.18
const ZOOM_MIN := 0.78
const ZOOM_MAX := 1.85

var _model: Node3D
var _rig: Node3D
var _camera: Camera3D
var _yaw := YAW_DEFAULT
var _pitch := PITCH_DEFAULT
var _zoom := 1.0
var _dragging := false
var _category := "optic"
var _status: Label
var _cards: HBoxContainer
var _slot_row: HBoxContainer
var _category_buttons: Array[Button] = []
var _save_button: Button
var _frame_goal := Vector3(0.16, 0.12, 0.0)
var _look := Vector3(0.16, 0.12, 0.0)
var _fonts: Dictionary = {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Boot.map_open = true
	WeaponBuild.reset_draft()
	_build_world()
	_build_ui()
	_refresh_weapon(true)
	_select_category("optic")
	MENU_FEEDBACK.install($HUD/Root)
	_save_button.grab_focus()
	if "--gunsmith-shot" in OS.get_cmdline_user_args():
		_demo_capture()


func _process(delta: float) -> void:
	_look = _look.lerp(_frame_goal, 1.0 - exp(-8.0 * delta))
	_apply_orbit()
	var pad_x := Input.get_action_strength("pad_look_right") - Input.get_action_strength("pad_look_left")
	var pad_y := Input.get_action_strength("pad_look_down") - Input.get_action_strength("pad_look_up")
	if absf(pad_x) > 0.18 or absf(pad_y) > 0.18:
		_yaw = wrapf(_yaw + pad_x * delta * 1.8, -PI, PI)
		_pitch = clampf(_pitch + pad_y * delta * 1.4, -0.42, 0.48)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		get_viewport().set_input_as_handled()
		_leave()
		return
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				var hovered := get_viewport().gui_get_hovered_control()
				_dragging = hovered == null or not (hovered is BaseButton)
			else:
				_dragging = false
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom * 1.08, ZOOM_MIN, ZOOM_MAX)
		elif mouse.pressed and mouse.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom / 1.08, ZOOM_MIN, ZOOM_MAX)
	elif event is InputEventMouseMotion and _dragging:
		var motion := event as InputEventMouseMotion
		_yaw = wrapf(_yaw - motion.relative.x * 0.007, -PI, PI)
		_pitch = clampf(_pitch - motion.relative.y * 0.007, -0.42, 0.48)


func _build_world() -> void:
	var env := WorldEnvironment.new()
	var look := Environment.new()
	look.background_mode = Environment.BG_COLOR
	look.background_color = Color("0B0D10")
	look.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	look.ambient_light_color = Color("8A9098")
	look.ambient_light_energy = 0.42
	env.environment = look
	add_child(env)

	_add_light(Vector3(-42, -28, 0), Color("FFF1E2"), 1.15)
	_add_light(Vector3(-18, 150, 0), Color("C9D4E4"), 0.55)
	_add_light(Vector3(28, 40, 0), Color("E8EEF4"), 0.28)

	_box(Vector3(0.0, -0.04, 0.0), Vector3(2.4, 0.08, 1.15), Color("2A241C"))
	_box(Vector3(0.0, -0.42, 0.0), Vector3(2.2, 0.68, 0.92), Color("1A1612"))
	_box(Vector3(0.0, 0.012, 0.0), Vector3(1.55, 0.018, 0.42), Color("3A3328"))
	_box(Vector3(-0.92, 0.18, -0.38), Vector3(0.18, 0.36, 0.18), Color("242A30"))
	_box(Vector3(0.92, 0.18, -0.38), Vector3(0.18, 0.36, 0.18), Color("242A30"))
	_box(Vector3(0.0, 1.35, -0.72), Vector3(2.6, 2.4, 0.08), Color("12151A"))

	_rig = Node3D.new()
	_rig.position = Vector3(0.18, 0.128, 0.0)
	add_child(_rig)
	_model = WeaponModel.new()
	_model.use_saved_build = true
	_model.preview_build = true
	_rig.add_child(_model)

	_camera = Camera3D.new()
	_camera.current = true
	_camera.fov = 38.0
	add_child(_camera)
	_apply_orbit()


func _build_ui() -> void:
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)
	var root := Control.new()
	root.name = "Root"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.add_child(root)

	_save_button = _button("SAVE", _save)
	_save_button.name = "SaveBuild"
	_save_button.position = Vector2(28, 24)
	_save_button.custom_minimum_size = Vector2(132, 46)
	root.add_child(_save_button)

	var title := _label("GUNSMITH", 34, Color("F4F7FA"), 800)
	title.position = Vector2(176, 26)
	root.add_child(title)
	var sub := _label("M4  ·  MODULAR BUILD", 15, Color("9BE7B0"), 650)
	sub.position = Vector2(178, 64)
	root.add_child(sub)

	var leave := _button("BACK TO RANGE" if WeaponBuild.gunsmith_return == "range" else "BACK", _leave)
	leave.name = "LeaveGunsmith"
	leave.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	leave.offset_left = -214
	leave.offset_right = -28
	leave.offset_top = 24
	leave.offset_bottom = 70
	root.add_child(leave)

	_status = _label("Select a part. Drag to orbit. Wheel to zoom.", 16, Color("D5DCE3"), 550)
	_status.position = Vector2(28, 86)
	root.add_child(_status)

	var tray := PanelContainer.new()
	tray.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	tray.offset_left = 20
	tray.offset_right = -20
	tray.offset_top = -214
	tray.offset_bottom = -18
	tray.add_theme_stylebox_override("panel", _panel(Color(0.05, 0.06, 0.08, 0.94), Color("2E3842"), 10, 12))
	root.add_child(tray)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	tray.add_child(column)

	var cats := HBoxContainer.new()
	cats.add_theme_constant_override("separation", 8)
	column.add_child(cats)
	for spec: Dictionary in WeaponBuild.CATEGORIES:
		var button := _button(String(spec["label"]), _select_category.bind(String(spec["id"])))
		button.custom_minimum_size = Vector2(118, 38)
		cats.add_child(button)
		_category_buttons.append(button)

	_slot_row = HBoxContainer.new()
	_slot_row.add_theme_constant_override("separation", 8)
	column.add_child(_slot_row)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 92
	column.add_child(scroll)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 10)
	scroll.add_child(_cards)


func _select_category(category: String) -> void:
	_category = category
	_frame_goal = _focus_for(category)
	_rebuild_cards()
	_refresh_weapon(false)
	_status.text = "%s  ·  %s" % [_category_label(category), _part_label(category, WeaponBuild.part_id(category, WeaponBuild.working()))]


func _rebuild_cards() -> void:
	for child in _cards.get_children():
		child.queue_free()
	for child in _slot_row.get_children():
		child.queue_free()
	_slot_row.visible = _category == "side"
	if _category == "side":
		_slot_row.add_child(_label("RAIL SLOT", 13, Color("9BE7B0"), 700))
		for i in WeaponBuild.SIDE_SLOTS:
			var slot := _button("SLOT %d" % (i + 1), _pick_slot.bind(i))
			slot.custom_minimum_size = Vector2(88, 32)
			if i == WeaponBuild.side_slot(WeaponBuild.working()):
				slot.modulate = Color("B8FFC8")
			_slot_row.add_child(slot)
	var chosen := WeaponBuild.part_id(_category, WeaponBuild.working())
	for part: Dictionary in WeaponBuild.PARTS[_category]:
		var card := _button("%s\n%s" % [part["label"], part["blurb"]], _pick_part.bind(String(part["id"])))
		card.custom_minimum_size = Vector2(188, 84)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if String(part["id"]) == chosen:
			card.modulate = Color("C9FFD6")
		_cards.add_child(card)
	for i in _category_buttons.size():
		_category_buttons[i].modulate = Color("C9FFD6") if String(WeaponBuild.CATEGORIES[i]["id"]) == _category else Color.WHITE


func _pick_part(part: String) -> void:
	WeaponBuild.set_draft(_category, part)
	_rebuild_cards()
	_refresh_weapon(false)
	_frame_goal = _focus_for(_category)
	_status.text = "FITTED  %s" % _part_label(_category, part)


func _pick_slot(slot: int) -> void:
	WeaponBuild.set_draft_slot(slot)
	_rebuild_cards()
	_refresh_weapon(false)
	_status.text = "LASER / LIGHT SLOT %d" % (slot + 1)


func _refresh_weapon(reset_view: bool) -> void:
	_model.preview_spec = WeaponBuild.working()
	_model.preview_active = _category
	_model.show_kind(WeaponBuild.PRIMARY)
	_model.position = Vector3(-0.18, 0.0, 0.0)
	_model.rotation = Vector3(0.0, 0.18, 0.0)
	if reset_view:
		_yaw = YAW_DEFAULT
		_pitch = PITCH_DEFAULT
		_zoom = 1.0
		_look = _frame_goal


func _save() -> void:
	if WeaponBuild.save_draft():
		_status.text = "SAVED  ·  BUILD READY ON THE RANGE"
		_save_button.text = "SAVED"
	else:
		_status.text = "SAVE FAILED"
	_refresh_weapon(false)


func _leave() -> void:
	Boot.map_open = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if WeaponBuild.gunsmith_return == "range":
		Boot.range_mode = "free"
		get_tree().change_scene_to_file("res://scenes/gun_range.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _focus_for(category: String) -> Vector3:
	match category:
		"muzzle":
			return Vector3(0.62, 0.18, 0.0)
		"underbarrel":
			return Vector3(0.33, 0.08, 0.0)
		"side":
			return Vector3(0.34, 0.16, 0.02)
		"magazine":
			return Vector3(0.15, 0.02, 0.0)
		"stock":
			return Vector3(-0.18, 0.12, 0.0)
		_:
			return Vector3(0.16, 0.18, 0.0)


func _apply_orbit() -> void:
	if _camera == null:
		return
	var radius := 1.22 / _zoom
	var offset := Vector3(
		sin(_yaw) * cos(_pitch),
		sin(_pitch) + 0.12,
		cos(_yaw) * cos(_pitch)
	) * radius
	_camera.position = _look + offset
	_camera.position.y = maxf(_camera.position.y, 0.22)
	_camera.look_at(_look, Vector3.UP)


func _add_light(angles: Vector3, tint: Color, strength: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = strength
	add_child(light)


func _box(at: Vector3, size: Vector3, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = Boot.matte(color)
	mesh.position = at
	add_child(mesh)


func _category_label(category: String) -> String:
	for spec: Dictionary in WeaponBuild.CATEGORIES:
		if String(spec["id"]) == category:
			return String(spec["label"])
	return category.to_upper()


func _part_label(category: String, part: String) -> String:
	for spec: Dictionary in WeaponBuild.PARTS.get(category, []):
		if String(spec["id"]) == part:
			return String(spec["label"])
	return part.to_upper()


func _demo_capture() -> void:
	await get_tree().create_timer(0.45).timeout
	WeaponBuild.set_draft("optic", "scope")
	WeaponBuild.set_draft("muzzle", "suppressor")
	WeaponBuild.set_draft("underbarrel", "vertical")
	WeaponBuild.set_draft("side", "laser")
	WeaponBuild.set_draft_slot(2)
	WeaponBuild.set_draft("magazine", "window")
	WeaponBuild.set_draft("stock", "tactical")
	_select_category("side")
	await get_tree().process_frame
	await get_tree().process_frame


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 40
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font(700))
	button.add_theme_font_size_override("font_size", 15)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Color("F4F7FA"))
	button.add_theme_stylebox_override("normal", _panel(Color("171C22"), Color("3A4652"), 8, 10))
	button.add_theme_stylebox_override("hover", _panel(Color("22303A"), Color("7CFF9A"), 8, 10))
	button.add_theme_stylebox_override("pressed", _panel(Color("1C3A2A"), Color("B8FFC8"), 8, 10))
	button.add_theme_stylebox_override("focus", _panel(Color("1C2830"), Color("F4F7FA"), 8, 10))
	button.pressed.connect(action)
	return button


func _label(text: String, size: int, color: Color, weight: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label


func _panel(fill: Color, edge: Color, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, margin)
	return style


func _font(weight: int) -> Font:
	if not _fonts.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_fonts[weight] = font
	return _fonts[weight] as Font
