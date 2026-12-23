extends Control

const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")

const Maps := preload("res://scripts/map_rotation.gd")
const WARM := Color("FFBA73")
const CREAM := Color("FFF3E0")
const SURFACE := Color("302530")
const MUTED := Color("D1BEC3")
const GAP := 16

var _frame: MarginContainer
var _scroll: ScrollContainer
var _grid: GridContainer
var _heading: Label
var _cards: Array[Button] = []
var _art: Array[Panel] = []
var _random: Button
var _back: Button
var _entries: Array = []
var _family := ""
var _committed := false
var _fonts: Dictionary = {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_family = Maps.family_for(Maps.pending_mode)
	_entries = Maps.maps_for(_family)
	_build()
	resized.connect(_fit)
	_fit()
	MENU_FEEDBACK.install(self)
	_focus_initial.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		get_viewport().set_input_as_handled()
		_go_back()


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color("211A26")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_frame = MarginContainer.new()
	_frame.name = "MapGalleryFrame"
	add_child(_frame)
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 15)
	_frame.add_child(page)

	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 1)
	page.add_child(header)
	var breadcrumb := _label("XENIA   /   LOCAL GAMES   /   %s" % Maps.title_for(Maps.pending_mode).to_upper(), 15, WARM, 700)
	header.add_child(breadcrumb)

	var headline := HBoxContainer.new()
	headline.add_theme_constant_override("separation", 12)
	header.add_child(headline)
	_heading = _label("Choose a map", 44, CREAM, 800)
	_heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	headline.add_child(_heading)
	var count := _label("%02d LOCATIONS" % _entries.size(), 15, WARM, 700)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	headline.add_child(count)
	header.add_child(_label("Pick a location for %s, or let Xenia choose." % Maps.title_for(Maps.pending_mode), 17, MUTED))
	var rule := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = Color("674950")
	line.thickness = 1
	rule.add_theme_stylebox_override("separator", line)
	page.add_child(rule)

	_scroll = ScrollContainer.new()
	_scroll.name = "MapGalleryScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = 100
	page.add_child(_scroll)

	_grid = GridContainer.new()
	_grid.name = "MapCards"
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_scroll.add_child(_grid)
	for item: Dictionary in _entries:
		var card := _map_card(item)
		_grid.add_child(card)
		_cards.append(card)
	if _entries.is_empty():
		_grid.add_child(_label("No maps available for this mode.", 20, MUTED))

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	page.add_child(footer)
	_back = _action("Back", "<  Back", _go_back)
	footer.add_child(_back)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(space)
	_random = _action("RandomMap", "Random map", _pick_random)
	_random.custom_minimum_size.x = 200
	_style_primary(_random)
	_random.disabled = _entries.is_empty()
	footer.add_child(_random)


func _map_card(entry: Dictionary) -> Button:
	var id := String(entry["id"])
	var title := String(entry["title"])
	var detail := String(entry.get("description", ""))
	var card := Button.new()
	card.name = id
	card.accessibility_name = title
	card.accessibility_description = detail
	card.pressed.connect(_pick.bind(id))
	_style_button(card)

	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 9)
	card.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 6
	content.offset_top = 6
	content.offset_right = -6
	content.offset_bottom = -6

	var frame := Panel.new()
	frame.name = "ThumbnailFrame"
	frame.clip_contents = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override("panel", _box(Color("241D29"), 5))
	content.add_child(frame)
	_art.append(frame)

	var preview := TextureRect.new()
	preview.name = "MapThumbnail"
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	frame.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var path := Maps.preview_path(id)
	if not path.is_empty() and ResourceLoader.exists(path, "Texture2D"):
		preview.texture = load(path) as Texture2D
	if preview.texture == null:
		var placeholder := _label(title, 24, MUTED)
		placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(placeholder)
		placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	if id == Maps.selected(_family):
		var chip := PanelContainer.new()
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var badge_style := _box(Color(0.13, 0.08, 0.12, 0.96), 6, WARM.darkened(0.35), 1)
		badge_style.content_margin_left = 9
		badge_style.content_margin_right = 9
		badge_style.content_margin_top = 4
		badge_style.content_margin_bottom = 4
		chip.add_theme_stylebox_override("panel", badge_style)
		chip.add_child(_label("CURRENT MAP", 12, WARM, 700))
		frame.add_child(chip)
		chip.position = Vector2(9, 9)

	var text_margin := MarginContainer.new()
	text_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_margin.add_theme_constant_override("margin_left", 9)
	text_margin.add_theme_constant_override("margin_right", 9)
	content.add_child(text_margin)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_theme_constant_override("separation", 3)
	text_margin.add_child(info)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(row)
	var name_label := _label(title, 23, CREAM, 750)
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	row.add_child(_label(">", 23, WARM, 700))
	var desc := _label(detail, 16, MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.max_lines_visible = 3
	info.add_child(desc)
	return card


func _fit() -> void:
	var maximum_width := 960.0 if _family == "duel" else 1500.0
	var outer := maxi(24, floori((size.x - maximum_width) * 0.5))
	for edge in ["left", "right"]:
		_frame.add_theme_constant_override("margin_" + edge, outer)
	for edge in ["top", "bottom"]:
		_frame.add_theme_constant_override("margin_" + edge, 18 if size.y < 760.0 else 26)
	var width := maxf(160.0, size.x - outer * 2.0)
	var columns := 1
	if width >= 1280.0 and _family == "team":
		columns = 4
	elif width >= 960.0 and _family != "duel":
		columns = 3
	elif width >= 640.0:
		columns = 2
	_grid.columns = columns
	_heading.add_theme_font_size_override("font_size", 32 if columns == 1 else 44)
	var card_width := floorf((width - 22.0 - GAP * (columns - 1)) / columns)
	var max_art_height := 208.0 if _family == "duel" else 270.0
	var art_height := roundf(clampf((card_width - 12.0) * 9.0 / 16.0, 110.0, max_art_height))
	if size.y < 790.0 and columns > 1:
		art_height = minf(art_height, 174.0)
	for i in _cards.size():
		_cards[i].custom_minimum_size = Vector2(card_width, art_height + 100)
		_art[i].custom_minimum_size.y = art_height
	_wire_focus(columns)


func _wire_focus(columns: int) -> void:
	_back.focus_neighbor_right = _back.get_path_to(_random if not _random.disabled else _back)
	_random.focus_neighbor_left = _random.get_path_to(_back)
	if _cards.is_empty():
		return
	for i in _cards.size():
		var card := _cards[i]
		var row_start := i - i % columns
		var row_end := mini(row_start + columns - 1, _cards.size() - 1)
		card.focus_neighbor_left = card.get_path_to(_cards[maxi(i - 1, row_start)])
		card.focus_neighbor_right = card.get_path_to(_cards[mini(i + 1, row_end)])
		card.focus_neighbor_top = card.get_path_to(_cards[i - columns] if i >= columns else card)
		var next_row := row_start + columns
		if next_row < _cards.size():
			card.focus_neighbor_bottom = card.get_path_to(_cards[mini(i + columns, _cards.size() - 1)])
		else:
			card.focus_neighbor_bottom = card.get_path_to(_back if i % columns == 0 else _random)
	var last_row := _cards.size() - 1 - (_cards.size() - 1) % columns
	_back.focus_neighbor_top = _back.get_path_to(_cards[last_row])
	_random.focus_neighbor_top = _random.get_path_to(_cards[_cards.size() - 1])


func _focus_initial() -> void:
	if not is_inside_tree() or _committed:
		return
	var selected := Maps.selected(_family)
	for card in _cards:
		if String(card.name) == selected:
			card.grab_focus()
			return
	if _cards.is_empty():
		_back.grab_focus()
	else:
		_cards[0].grab_focus()


func _pick(id: String) -> void:
	if _committed:
		return
	_committed = true
	Maps.choose(id)
	Maps.launch(get_tree())


func _pick_random() -> void:
	if not _entries.is_empty():
		_pick("random")


func _go_back() -> void:
	if _committed:
		return
	_committed = true
	Maps.back(get_tree())


func _action(key: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = key
	button.text = title
	button.custom_minimum_size = Vector2(150, 52)
	button.add_theme_font_override("font", _font(700))
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(action)
	_style_button(button)
	return button


func _style_button(button: Button) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", _box(SURFACE, 10, Color("76535D"), 1))
	button.add_theme_stylebox_override("hover", _box(Color("4A303E"), 10, WARM, 2))
	button.add_theme_stylebox_override("pressed", _box(Color("573843"), 10, WARM, 2))
	var focus := _box(Color.TRANSPARENT, 10, CREAM, 2)
	focus.set_expand_margin_all(0)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, CREAM)


func _style_primary(button: Button) -> void:
	button.add_theme_stylebox_override("normal", _box(WARM, 10))
	button.add_theme_stylebox_override("hover", _box(Color("FFD398"), 10))
	button.add_theme_stylebox_override("pressed", _box(Color("E9A35D"), 10))
	button.add_theme_stylebox_override("disabled", _box(Color("4D414B"), 10))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color("261823"))


func _box(color: Color, radius: int, border_color: Color = Color.TRANSPARENT, border: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.border_color = border_color
	style.set_border_width_all(border)
	return style


func _font(weight: int) -> Font:
	if not _fonts.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_fonts[weight] = font
	return _fonts[weight] as Font


func _label(value: String, font_size: int, color: Color = CREAM, weight := 500) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

