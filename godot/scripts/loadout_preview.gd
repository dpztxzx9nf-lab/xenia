extends Control

## Read-only inspection of the existing game models. No equipped loadout is changed.
const WeaponModel = preload("res://scripts/rifle_mockup.gd")
const DEFAULT_YAW := -0.30
const DEFAULT_PITCH := -0.16
const ZOOM_MIN := 0.72
const ZOOM_MAX := 1.75

var _catalog: Array[String] = []
var _picker: OptionButton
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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

	var backdrop := ColorRect.new()
	backdrop.color = Color("151215")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)

	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margins.add_theme_constant_override("margin_" + edge, 38)
	add_child(margins)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margins.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(_label("CUSTOMIZE  /  LOADOUT", 16, Color("FFA363")))
	titles.add_child(_label("Weapon inspection", 40, Color("FFF4E8")))

	var back := Button.new()
	back.text = "Back to Customize"
	back.custom_minimum_size = Vector2(174, 48)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(hide)
	back.add_theme_font_size_override("font_size", 17)
	header.add_child(back)

	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.clip_contents = true
	column.add_child(stage)

	var studio := TextureRect.new()
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([Color("786258"), Color("29242A")])
	var wash := GradientTexture2D.new()
	wash.gradient = gradient
	wash.fill = GradientTexture2D.FILL_RADIAL
	wash.fill_from = Vector2(0.47, 0.43)
	wash.fill_to = Vector2(0.98, 0.94)
	studio.texture = wash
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

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 14)
	column.add_child(footer)
	_picker = OptionButton.new()
	_picker.custom_minimum_size = Vector2(250, 48)
	_picker.add_theme_font_size_override("font_size", 20)
	for kind in Weapons.ORDER:
		if kind.is_empty():
			continue
		_catalog.append(kind)
		_picker.add_item(str(Weapons.spec(kind).get("label", kind.to_upper())))
	_picker.get_popup().max_size = Vector2i(0, 430)
	_picker.item_selected.connect(_select_weapon)
	footer.add_child(_picker)

	var hint := _label("Drag to rotate   ·   Scroll to zoom", 18, Color("DCCBC3"))
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	footer.add_child(hint)
	var reset := Button.new()
	reset.text = "Reset View"
	reset.custom_minimum_size = Vector2(138, 48)
	reset.pressed.connect(_reset_view)
	reset.add_theme_font_size_override("font_size", 17)
	footer.add_child(reset)
	var focus_order: Array[Control] = [_picker, reset, back]
	for i in focus_order.size():
		var current := focus_order[i]
		current.focus_next = current.get_path_to(focus_order[(i + 1) % focus_order.size()])
		current.focus_previous = current.get_path_to(focus_order[posmod(i - 1, focus_order.size())])

	_build_studio()
	visibility_changed.connect(_sync_visibility)


func open() -> void:
	if _model == null:
		_picker.select(maxi(0, _catalog.find("glock")))
		_select_weapon(_picker.selected)
	show()
	_opening_pointer = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_picker.grab_focus()


func _build_studio() -> void:
	var light_world := WorldEnvironment.new()
	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("E4DFD8")
	env.ambient_light_energy = 0.68
	light_world.environment = env
	_viewport.add_child(light_world)

	_add_light(Vector3(-36, -30, 0), Color("FFF1E2"), 1.10)
	_add_light(Vector3(-21, 149, -16), Color("DDE5F3"), 0.80)
	_add_light(Vector3(35, 34, 0), Color("E8EBF0"), 0.34)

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
	model.show_kind(_catalog[index])
	_light_preview_materials(model, _catalog[index], {})
	var bounds := _mesh_bounds(model, Transform3D.IDENTITY)
	model.position = -bounds.get_center()
	_radius = maxf(bounds.size.length() * 0.5, 0.045)
	_reset_view()


# The gameplay mockups intentionally use flat shading in the world. Copy their
# matte materials so the studio lights reveal depth without changing gameplay.
func _light_preview_materials(node: Node3D, kind: String, copies: Dictionary) -> void:
	if node is MeshInstance3D and node.mesh != null:
		var mesh_node := node as MeshInstance3D
		if mesh_node.material_override != null:
			mesh_node.material_override = _studio_material(mesh_node.material_override, kind, copies)
		else:
			for surface in mesh_node.mesh.get_surface_count():
				var material := mesh_node.get_active_material(surface)
				if material != null:
					mesh_node.set_surface_override_material(surface, _studio_material(material, kind, copies))
	for child in node.get_children():
		if child is Node3D and child.visible:
			_light_preview_materials(child, kind, copies)


func _studio_material(source: Material, kind: String, copies: Dictionary) -> Material:
	if copies.has(source):
		return copies[source]
	var lit: BaseMaterial3D
	if kind == "hti" and source is ShaderMaterial:
		# The inspection model is static, so it doesn't need the reload mask.
		lit = Boot.matte(source.get_shader_parameter("tint"))
		lit.cull_mode = BaseMaterial3D.CULL_DISABLED
	elif source is BaseMaterial3D:
		lit = source.duplicate() as BaseMaterial3D
		lit.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	else:
		return source
	lit.albedo_color = _inspection_color(kind, lit.albedo_color)
	copies[source] = lit
	return lit


func _inspection_color(kind: String, original: Color) -> Color:
	# Keep each reference family's material separation without making
	# dark metal blue or turning painted surfaces into shiny highlights.
	if kind == "ak" and original.is_equal_approx(WeaponModel.AK_WOOD):
		return Color("A45C33")
	if kind == "m18" and original.is_equal_approx(WeaponModel.M18_TAN):
		return Color("AB8A5B")
	if kind == "scar" and original.is_equal_approx(WeaponModel.SCAR_TAN):
		return Color("BE904F")
	if kind == "mac1014" and original.is_equal_approx(WeaponModel.MAC1014_SILVER):
		return Color("AAAFAA")
	if kind == "chainsaw" and original.is_equal_approx(WeaponModel.CHAINSAW_WHITE):
		return Color("D1D0C6")
	return original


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
					_zoom = clampf(_zoom * step, ZOOM_MIN, ZOOM_MAX)
					_frame_model()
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
	_request_frame()


func _resize_preview() -> void:
	var pixels := _preview.get_global_rect().size * get_viewport_transform().get_scale().abs()
	if pixels.x < 1.0 or pixels.y < 1.0:
		return
	var cap := minf(1.0, 2560.0 / maxf(pixels.x, pixels.y))
	_viewport.size = Vector2i((pixels * cap).round())
	_frame_model()


func _frame_model() -> void:
	var aspect := maxf(0.01, _preview.size.x / maxf(1.0, _preview.size.y))
	_camera.size = (2.0 * _radius * maxf(0.70, 1.32 / aspect)) / _zoom
	_camera.position.z = maxf(3.0, _radius * 3.0)
	_request_frame()


func _sync_visibility() -> void:
	_dragging = false
	_preview.mouse_default_cursor_shape = Control.CURSOR_DRAG
	if is_visible_in_tree():
		_request_frame()
	else:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _request_frame() -> void:
	if is_visible_in_tree():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label
