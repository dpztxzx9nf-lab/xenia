extends Control

## Inspection of the existing game models. Weapon skins save with the Gunsmith finish.
const WeaponModel = preload("res://scripts/rifle_mockup.gd")
const Finish := preload("res://scripts/weapon_finish.gd")
const SKINS: Array[String] = ["standard", "ember_pulse", "cobalt_arc", "verdant_volt"]
const DEFAULT_YAW := -0.30
const DEFAULT_PITCH := -0.16
const ZOOM_MIN := 0.72
const ZOOM_MAX := 1.75

var _catalog: Array[String] = []
var _catalog_buttons: Array[Button] = []
var _catalog_scroll: ScrollContainer
var _selected_index := -1
var _preview_ready_index := -1
var _selection_ticket := 0
var _preview_status: Label
var _preview_pending := false
var _selected_title: Label
var _position_label: Label
var _zoom_label: Label
var _view_buttons: Array[Button] = []
var _back_button: Button
var _fonts: Dictionary = {}
var _display_bounds := AABB()
var _preview: TextureRect
var _viewport: SubViewport
var _rig: Node3D
var _model: Node3D
var _camera: Camera3D
var _radius := 0.5
var _yaw := DEFAULT_YAW
var _pitch := DEFAULT_PITCH
var _zoom := 1.0
var _dragging := false
var _opening_pointer := false
var _skin_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

	var backdrop := TextureRect.new()
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color("422936"), Color("1B1620")])
	var wash := GradientTexture2D.new()
	wash.gradient = fade
	wash.width = 64
	wash.height = 64
	wash.fill_from = Vector2.ZERO
	wash.fill_to = Vector2.ONE
	backdrop.texture = wash
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 30)
	add_child(margins)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margins.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	header.add_child(titles)
	titles.add_child(_label("XENIA  /  CUSTOMIZE", 14, Color("FFBA73"), 650))
	titles.add_child(_label("LOADOUT", 48, Color("FFF3E0"), 850))
	_back_button = _button("‹  Back to characters", hide)
	_back_button.name = "BackToCustomize"
	_back_button.custom_minimum_size = Vector2(186, 44)
	_back_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_back_button)
	var gunsmith := _button("Gunsmith", _open_gunsmith)
	gunsmith.name = "OpenGunsmith"
	gunsmith.custom_minimum_size = Vector2(132, 44)
	gunsmith.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(gunsmith)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	column.add_child(body)

	var library := PanelContainer.new()
	library.custom_minimum_size.x = 280
	library.add_theme_stylebox_override("panel", _panel(Color("2A202B"), Color("76545F"), 12, 12))
	body.add_child(library)
	var listing := VBoxContainer.new()
	listing.add_theme_constant_override("separation", 10)
	library.add_child(listing)
	var catalog_header := HBoxContainer.new()
	listing.add_child(catalog_header)
	var catalog_title := _label("CATALOG", 15, Color("FFD0A3"), 700)
	catalog_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catalog_header.add_child(catalog_title)
	var catalog_count := _label("", 14, Color("D4BEC5"), 650)
	catalog_header.add_child(catalog_count)
	_catalog_scroll = ScrollContainer.new()
	_catalog_scroll.name = "CatalogScroll"
	_catalog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_catalog_scroll.follow_focus = true
	_catalog_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	listing.add_child(_catalog_scroll)
	var entries := VBoxContainer.new()
	entries.name = "CatalogEntries"
	entries.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	entries.add_theme_constant_override("separation", 6)
	_catalog_scroll.add_child(entries)
	var group := ButtonGroup.new()
	for kind in Weapons.ORDER:
		if kind.is_empty():
			continue
		var index := _catalog.size()
		_catalog.append(kind)
		var entry := _button(str(Weapons.spec(kind).get("label", kind.to_upper())), _queue_selection.bind(index))
		entry.name = "Catalog_" + kind
		entry.toggle_mode = true
		entry.button_group = group
		entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
		entry.custom_minimum_size.y = 42
		entries.add_child(entry)
		_catalog_buttons.append(entry)
		entry.focus_entered.connect(_reveal_catalog.bind(entry))
	catalog_count.text = "%02d MODELS" % _catalog.size()

	var showcase := VBoxContainer.new()
	showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase.add_theme_constant_override("separation", 10)
	body.add_child(showcase)
	var heading := HBoxContainer.new()
	showcase.add_child(heading)
	_selected_title = _label("", 32, Color("FFF3E0"), 750)
	_selected_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(_selected_title)
	_position_label = _label("", 15, Color("FFBA73"), 650)
	_position_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(_position_label)

	var stage := Control.new()
	stage.name = "InspectionStage"
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	showcase.add_child(stage)
	var studio := TextureRect.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("81716F"), Color("302630")])
	var studio_wash := GradientTexture2D.new()
	studio_wash.gradient = gradient
	studio_wash.fill = GradientTexture2D.FILL_RADIAL
	studio_wash.fill_from = Vector2(0.5, 0.48)
	studio_wash.fill_to = Vector2(1.0, 0.98)
	studio.texture = studio_wash
	studio.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	studio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(studio)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_preview = TextureRect.new()
	_preview.texture = _viewport.get_texture()
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(_preview)
	_preview.gui_input.connect(_preview_input)
	_preview.resized.connect(_resize_preview)

	var outline := Panel.new()
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border := _panel(Color.TRANSPARENT, Color("926B72"), 10, 0)
	border.draw_center = false
	outline.add_theme_stylebox_override("panel", border)
	outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(outline)
	_preview_status = _label("Preparing 3D preview...", 19, Color("FFF3E0"), 650)
	_preview_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_preview_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preview_status.hide()
	stage.add_child(_preview_status)
	_preview_status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stamp := _label("3D PREVIEW  /  READ-ONLY", 13, Color("F4D6BF"), 650)
	stamp.position = Vector2(16, 15)
	stage.add_child(stamp)

	var toolbar := HBoxContainer.new()
	toolbar.name = "PreviewControls"
	toolbar.add_theme_constant_override("separation", 8)
	showcase.add_child(toolbar)
	toolbar.add_child(_label("ORBIT", 13, Color("FFD0A3"), 700))
	_add_view_button(toolbar, "‹", "RotateLeft", "Rotate left", _nudge_orbit.bind(-0.22, 0.0))
	_add_view_button(toolbar, "›", "RotateRight", "Rotate right", _nudge_orbit.bind(0.22, 0.0))
	_add_view_button(toolbar, "↑", "TiltUp", "Tilt up", _nudge_orbit.bind(0.0, -0.17))
	_add_view_button(toolbar, "↓", "TiltDown", "Tilt down", _nudge_orbit.bind(0.0, 0.17))
	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(space)
	toolbar.add_child(_label("ZOOM", 13, Color("FFD0A3"), 700))
	_add_view_button(toolbar, "−", "ZoomOut", "Zoom out", _change_zoom.bind(1.0 / 1.13))
	_zoom_label = _label("100%", 15, Color("FFF3E0"), 650)
	_zoom_label.custom_minimum_size.x = 58
	_zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toolbar.add_child(_zoom_label)
	_add_view_button(toolbar, "+", "ZoomIn", "Zoom in", _change_zoom.bind(1.13))
	_add_view_button(toolbar, "Reset view", "ResetView", "Reset view", _reset_view)
	var hint := _label("Drag or use the orbit buttons  •  Scroll or use + / − to zoom", 14, Color("D4BEC5"))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	showcase.add_child(hint)
	var skins := HBoxContainer.new()
	skins.name = "SkinRow"
	skins.add_theme_constant_override("separation", 8)
	showcase.add_child(skins)
	skins.add_child(_label("SKIN", 13, Color("FFD0A3"), 700))
	var skin_group := ButtonGroup.new()
	for finish: String in SKINS:
		var chip := _button(_skin_label(finish), _pick_skin.bind(finish))
		chip.name = "Skin_" + finish
		chip.toggle_mode = true
		chip.button_group = skin_group
		chip.custom_minimum_size = Vector2(148, 36)
		chip.icon = Finish.chip(finish, Vector2i(28, 28))
		skins.add_child(chip)
		_skin_buttons.append(chip)
	_build_studio()
	_wire_focus()
	visibility_changed.connect(_sync_visibility)


func _open_gunsmith() -> void:
	WeaponBuild.open_from("lobby", _catalog[_selected_index] if _selected_index >= 0 else "")
	get_tree().change_scene_to_file("res://scenes/gunsmith.tscn")


func open() -> void:
	if _selected_index < 0:
		_selected_index = maxi(0, _catalog.find("glock"))
	show()
	if _model == null or _preview_ready_index != _selected_index:
		_queue_selection(_selected_index)
	else:
		_preview.show()
	_opening_pointer = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_catalog_buttons[_selected_index].grab_focus()
	_reveal_catalog(_catalog_buttons[_selected_index])


func _set_selection(index: int) -> void:
	_selected_index = index
	_selected_title.text = _catalog_buttons[index].text
	_position_label.text = "%02d / %02d" % [index + 1, _catalog.size()]
	for i in _catalog_buttons.size():
		_catalog_buttons[i].set_pressed_no_signal(i == index)
	_mark_skins()
	_wire_focus()


func _queue_selection(index: int) -> void:
	if index < 0 or index >= _catalog.size():
		return
	if not _preview_pending and _preview_ready_index == index and is_instance_valid(_model):
		_reset_view()
		return
	_selection_ticket += 1
	var ticket := _selection_ticket
	_preview_pending = true
	_set_selection(index)
	_preview.hide()
	_preview_status.show()
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	# Paint the actual menu and selection immediately. The first render of
	# a 3D asset can compile graphics resources; do not keep the previous
	# screen frozen while that work happens. Coalesce rapid selections.
	await RenderingServer.frame_post_draw
	if ticket != _selection_ticket or not is_visible_in_tree():
		return
	_select_weapon(index)
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	if ticket != _selection_ticket or not is_visible_in_tree():
		return
	_preview_ready_index = index
	_preview_pending = false
	_preview_status.hide()
	_preview.show()


func _add_view_button(parent: HBoxContainer, text: String, id: String, accessible: String, action: Callable) -> void:
	var button := _button(text, action)
	button.name = id
	button.accessibility_name = accessible
	button.tooltip_text = accessible
	button.custom_minimum_size.x = 44 if text.length() < 3 else 120
	parent.add_child(button)
	_view_buttons.append(button)


func _wire_focus() -> void:
	if _catalog_buttons.is_empty() or _view_buttons.is_empty():
		return
	for i in _catalog_buttons.size():
		var button := _catalog_buttons[i]
		button.focus_neighbor_top = button.get_path_to(_catalog_buttons[i - 1] if i > 0 else _back_button)
		button.focus_neighbor_bottom = button.get_path_to(_catalog_buttons[mini(i + 1, _catalog_buttons.size() - 1)])
		button.focus_neighbor_right = button.get_path_to(_view_buttons[0])
	for i in _view_buttons.size():
		var button := _view_buttons[i]
		button.focus_neighbor_top = button.get_path_to(_back_button)
		button.focus_neighbor_left = button.get_path_to(_view_buttons[i - 1] if i > 0 else _catalog_buttons[maxi(0, _selected_index)])
		button.focus_neighbor_right = button.get_path_to(_view_buttons[i + 1] if i + 1 < _view_buttons.size() else _back_button)
	_back_button.focus_neighbor_bottom = _back_button.get_path_to(_catalog_buttons[maxi(0, _selected_index)])
	var focus_order: Array[Control] = []
	focus_order.append_array(_catalog_buttons)
	focus_order.append_array(_view_buttons)
	focus_order.append(_back_button)
	for i in focus_order.size():
		var current := focus_order[i]
		current.focus_next = current.get_path_to(focus_order[(i + 1) % focus_order.size()])
		current.focus_previous = current.get_path_to(focus_order[posmod(i - 1, focus_order.size())])


func _reveal_catalog(entry: Button) -> void:
	await get_tree().process_frame
	if visible and is_instance_valid(entry) and entry.has_focus():
		_catalog_scroll.ensure_control_visible(entry)


func _nudge_orbit(yaw_delta: float, pitch_delta: float) -> void:
	_yaw = wrapf(_yaw + yaw_delta, -PI, PI)
	_pitch = clampf(_pitch + pitch_delta, -1.15, 1.15)
	_apply_orbit()


func _change_zoom(multiplier: float) -> void:
	_zoom = clampf(_zoom * multiplier, ZOOM_MIN, ZOOM_MAX)
	_frame_model()


func _build_studio() -> void:
	var light_world := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("E4DFD8")
	env.ambient_light_energy = 1.08
	# Pale paint and bare steel roll off here instead of clipping to white.
	env.tonemap_mode = Environment.TONE_MAPPER_REINHARDT
	env.tonemap_white = 4.0
	light_world.environment = env
	_viewport.add_child(light_world)

	_add_light(Vector3(-36, -30, 0), Color("FFF1E2"), 0.46)
	_add_light(Vector3(-21, 149, -16), Color("DDE5F3"), 0.46)
	_add_light(Vector3(35, 34, 0), Color("E8EBF0"), 0.31)

	_rig = Node3D.new()
	_viewport.add_child(_rig)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position.z = 3.0
	_viewport.add_child(_camera)
	_camera.make_current()


func _add_light(angles: Vector3, tint: Color, strength: float) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_color = tint
	light.light_energy = strength
	_viewport.add_child(light)


func _select_weapon(index: int) -> void:
	if index < 0 or index >= _catalog.size():
		return
	if is_instance_valid(_model):
		_model.free()
	var model := WeaponModel.new()
	_model = model
	_rig.add_child(model)
	model.use_saved_build = true
	model.show_kind(_catalog[index])
	_mark_skins()
	var bounds := _mesh_bounds(model, Transform3D.IDENTITY)
	model.position = -bounds.get_center()
	_display_bounds = AABB(-bounds.size * 0.5, bounds.size)
	_radius = maxf(bounds.size.length() * 0.5, 0.045)
	_set_selection(index)
	_reset_view()
	if not _preview_pending:
		_preview_ready_index = index


func _mesh_bounds(node: Node3D, pose: Transform3D) -> AABB:
	var result := AABB()
	if node is MeshInstance3D and node.mesh != null:
		result = pose * node.get_aabb()
	for child in node.get_children():
		if child is Node3D and child.visible:
			var part := _mesh_bounds(child, pose * child.transform)
			if part.has_surface():
				result = result.merge(part) if result.has_surface() else part
	return result


func _preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if _opening_pointer and not event.pressed:
					_opening_pointer = false
				_dragging = event.pressed and not _opening_pointer
				_preview.mouse_default_cursor_shape = Control.CURSOR_MOVE if _dragging else Control.CURSOR_DRAG
				_preview.accept_event()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var step := 1.13 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.13
					_change_zoom(step)
				_preview.accept_event()
	elif event is InputEventMouseMotion and not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_opening_pointer = false
		_dragging = false
		_preview.mouse_default_cursor_shape = Control.CURSOR_DRAG
	elif event is InputEventMouseMotion and _dragging:
		_yaw = wrapf(_yaw + event.relative.x * 0.008, -PI, PI)
		_pitch = clampf(_pitch + event.relative.y * 0.008, -1.15, 1.15)
		_apply_orbit()
		_preview.accept_event()


func _reset_view() -> void:
	_yaw = DEFAULT_YAW
	_pitch = DEFAULT_PITCH
	_zoom = 1.0
	_apply_orbit()
	_frame_model()


func _apply_orbit() -> void:
	_rig.rotation = Vector3(_pitch, _yaw, 0.0)
	_frame_model()


func _resize_preview() -> void:
	var pixels := _preview.get_global_rect().size * get_viewport_transform().get_scale().abs()
	if pixels.x < 1.0 or pixels.y < 1.0:
		return
	var cap := minf(1.0, 2560.0 / maxf(pixels.x, pixels.y))
	_viewport.size = Vector2i((pixels * cap).round())
	_frame_model()


func _frame_model() -> void:
	if not is_instance_valid(_camera):
		return
	var aspect := maxf(0.01, _preview.size.x / maxf(1.0, _preview.size.y))
	# Generic orbit-stage framing: fit each rendered model's display bounds,
	# without modifying the model or any in-game values.
	var initial := _fit_extent(Basis.from_euler(Vector3(DEFAULT_PITCH, DEFAULT_YAW, 0.0)), aspect)
	var current := _fit_extent(_rig.basis, aspect)
	_camera.size = maxf(initial, current) * 1.22 / _zoom
	_camera.position.z = maxf(3.0, _radius * 3.0)
	if is_instance_valid(_zoom_label):
		_zoom_label.text = "%d%%" % roundi(_zoom * 100.0)
	_request_frame()


func _fit_extent(basis: Basis, aspect: float) -> float:
	var extent := Vector2.ZERO
	for i in 8:
		var point := basis * _display_bounds.get_endpoint(i)
		extent.x = maxf(extent.x, absf(point.x))
		extent.y = maxf(extent.y, absf(point.y))
	return maxf(0.09, 2.0 * maxf(extent.y, extent.x / aspect))


func _sync_visibility() -> void:
	_dragging = false
	_preview.mouse_default_cursor_shape = Control.CURSOR_DRAG
	if is_visible_in_tree():
		if _preview_ready_index == _selected_index and is_instance_valid(_model):
			_request_frame()
	else:
		_selection_ticket += 1
		_preview_pending = false
		_preview_status.hide()
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _request_frame() -> void:
	if is_visible_in_tree() and is_instance_valid(_model) and not _preview_pending:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _font(weight: int) -> Font:
	if not _fonts.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_fonts[weight] = font
	return _fonts[weight] as Font


func _panel(fill: Color, edge: Color, radius: int, margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_RIGHT, SIDE_TOP, SIDE_BOTTOM]:
		style.set_content_margin(side, margin)
	return style


func _button(value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 44
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font(650))
	button.add_theme_font_size_override("font_size", 17)
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, Color("FFF3E0"))
	button.add_theme_stylebox_override("normal", _panel(Color("30242F"), Color("76545F"), 8, 11))
	button.add_theme_stylebox_override("hover", _panel(Color("4A303E"), Color("F4B68E"), 8, 11))
	button.add_theme_stylebox_override("pressed", _panel(Color("654139"), Color("FFBA73"), 8, 11))
	button.add_theme_stylebox_override("hover_pressed", _panel(Color("704838"), Color("FFD0A3"), 8, 11))
	var focus := _panel(Color.TRANSPARENT, Color("FFF3E0"), 9, 0)
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.set_expand_margin_all(2)
	button.add_theme_stylebox_override("focus", focus)
	button.pressed.connect(action)
	return button


func _skin_label(finish: String) -> String:
	match finish:
		"ember_pulse":
			return "EMBER PULSE"
		"cobalt_arc":
			return "COBALT ARC"
		"verdant_volt":
			return "VERDANT VOLT"
	return "DEFAULT TACTICAL"


func _pick_skin(finish: String) -> void:
	if _selected_index < 0:
		return
	var kind := _catalog[_selected_index]
	if Career.is_mastery_finish(finish) and not Career.finish_unlocked(kind, finish):
		_mark_skins()
		return
	WeaponBuild.apply_finish(kind, finish)
	if is_instance_valid(_model):
		_model.show_kind(kind)
	_mark_skins()
	_request_frame()


func _mark_skins() -> void:
	if _selected_index < 0:
		return
	var kind := _catalog[_selected_index]
	var worn := WeaponBuild.finish_of(kind)
	for chip: Button in _skin_buttons:
		var finish := chip.name.trim_prefix("Skin_")
		var locked: bool = Career.is_mastery_finish(finish) and not Career.finish_unlocked(kind, finish)
		chip.disabled = locked
		chip.set_pressed_no_signal(finish == worn and not locked)


func _label(value: String, font_size: int, tint: Color, weight := 500) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label
