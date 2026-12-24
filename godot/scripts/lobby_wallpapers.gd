extends PanelContainer
## The lobby's wallpapers: the list of them, which one is showing, and the drawer that picks them.
## lobby_view.gd draws whatever `wanted` asks for. Choices are kept in settings.gd.

signal wanted(id: String)
signal closed

const SINGLE := "single"
const ROTATE := "rotate_favorites"
const DEFAULT := "highway_dusk"
const TIMERS := [0, 45, 60]
const FOLDER := "res://assets/wallpapers/"

const WARM := Color("FFBA73")
const CREAM := Color("FFF3E0")
const MUTED := Color("D1BEC3")
const TILE := Vector2(212, 119)

## `sun` points from the character toward the light. Positions are in the lobby's own metres.
static var LIST: Array[Dictionary] = [
	{
		"id": "highway_dusk", "name": "Open Highway Dusk", "sky": true,
		"mist": 0.25, "mist_color": Color("C9705E"),
		"ambient": Color("8A6A8E"), "ambient_energy": 0.62, "fill": Color("FFD9C4"), "fill_energy": 0.80,
		"sun": Vector3(0.62, 0.36, -0.75), "sun_color": Color("FF9A5C"), "sun_energy": 1.5, "shadow": 0.42,
		"motes": Color(1.0, 0.72, 0.45, 0.30),
		"traffic": [
			{"color": Color(1.0, 0.90, 0.74, 0.95), "size": 0.013, "count": 3, "seconds": 58.0, "path": PackedVector3Array([Vector3(319.1, 9.4, -1300), Vector3(267.2, 9.4, -1100), Vector3(220.5, 9.4, -920), Vector3(184.3, 5.9, -780), Vector3(148.1, 0.7, -640), Vector3(117.1, -2.9, -520), Vector3(94.0, -4.8, -430)])},
			{"color": Color(1.0, 0.16, 0.08, 0.85), "size": 0.009, "count": 2, "seconds": 66.0, "path": PackedVector3Array([Vector3(97.8, -4.7, -430), Vector3(120.9, -2.8, -520), Vector3(151.9, 0.8, -640), Vector3(188.1, 6.0, -780), Vector3(224.3, 9.5, -920), Vector3(271.0, 9.5, -1100), Vector3(322.9, 9.5, -1300)])},
		],
	},
	{
		"id": "mountain_pass", "name": "Rocky Mountain Pass", "sky": true,
		"mist": 0.50, "mist_color": Color("C6D6E6"),
		"ambient": Color("AFC4DE"), "ambient_energy": 0.62, "fill": Color("F4F6FF"), "fill_energy": 0.60,
		"sun": Vector3(-0.75, 0.62, -0.10), "sun_color": Color("FFF1DC"), "sun_energy": 1.25, "shadow": 0.55,
	},
	{
		"id": "desert_airfield", "name": "Red-Rock Desert Airfield", "sky": true,
		"mist": 0.22, "mist_color": Color("D9B496"),
		"ambient": Color("CDB6A6"), "ambient_energy": 0.60, "fill": Color("FFF0DE"), "fill_energy": 0.62,
		"sun": Vector3(-0.95, 0.46, 0.05), "sun_color": Color("FFDDB0"), "sun_energy": 1.30, "shadow": 0.52,
		"motes": Color(1.0, 0.80, 0.58, 0.30),
	},
	{
		"id": "harbor_docks", "name": "Coastal Harbor Docks", "sky": true,
		"mist": 0.42, "mist_color": Color("CDCBC8"), "water": 1.0,
		"ambient": Color("A9B2BE"), "ambient_energy": 0.66, "fill": Color("F3F4FF"), "fill_energy": 0.72,
		"sun": Vector3(0.30, 0.40, -0.90), "sun_color": Color("FFE0BC"), "sun_energy": 0.95, "shadow": 0.38,
		"lamps": [
			{"at": Vector3(4.7, 48.2, -70), "color": Color(1.0, 0.16, 0.08, 0.9), "size": 2.6, "blink": true},
			{"at": Vector3(6.5, 48.2, -112), "color": Color(1.0, 0.16, 0.08, 0.9), "size": 3.4, "blink": true, "phase": 2.0},
			{"at": Vector3(8.9, 48.2, -165), "color": Color(1.0, 0.16, 0.08, 0.9), "size": 4.4, "blink": true, "phase": 4.0},
		],
	},
	{
		"id": "night_outpost", "name": "Night Outpost", "sky": true,
		"mist": 0.35, "mist_color": Color("2A3C5A"),
		"ambient": Color("5D7098"), "ambient_energy": 0.52, "fill": Color("FFDDB8"), "fill_energy": 0.58,
		"sun": Vector3(0.62, 0.50, -0.80), "sun_color": Color("FFC078"), "sun_energy": 0.80, "shadow": 0.34,
		"lamps": [
			{"at": Vector3(9.15, 2.45, -13.76), "color": Color(1.0, 0.66, 0.32, 0.55), "size": 1.7},
			{"at": Vector3(-3.0, 8.5, -24.4), "color": Color(1.0, 0.66, 0.32, 0.50), "size": 2.0},
			{"at": Vector3(-1.55, 7.35, -22.95), "color": Color(1.0, 0.93, 0.80, 0.65), "size": 2.6},
			{"at": Vector3(5.66, 8.35, -17.43), "color": Color(1.0, 0.14, 0.08, 0.95), "size": 0.55, "blink": true},
		],
		"motes": Color(1.0, 0.76, 0.46, 0.34),
	},
	{
		"id": "gun_range", "name": "Gun Range Tactical Bay", "sky": false,
		"ambient": Color("B9B6B2"), "ambient_energy": 0.62, "fill": Color("FFF8EE"), "fill_energy": 0.72,
		"sun": Vector3(0.12, 1.0, -0.42), "sun_color": Color("FFF6E8"), "sun_energy": 0.85, "shadow": 0.40,
		"motes": Color(1.0, 0.97, 0.90, 0.20),
	},
	{
		"id": "pine_overlook", "name": "Overcast Pine Overlook", "sky": true,
		"mist": 0.95, "mist_color": Color("B9C3C8"),
		"ambient": Color("B4BFC6"), "ambient_energy": 0.80, "fill": Color("EEF4FA"), "fill_energy": 0.62,
		"sun": Vector3(0.30, 1.0, 0.25), "sun_color": Color("E6EEF4"), "sun_energy": 0.50, "shadow": 0.22,
	},
	{
		"id": "golden_overpass", "name": "Golden Hour Overpass", "sky": true,
		"mist": 0.25, "mist_color": Color("F0B070"),
		"ambient": Color("AE8E8C"), "ambient_energy": 0.60, "fill": Color("FFE2C2"), "fill_energy": 0.72,
		"sun": Vector3(0.44, 0.34, -0.95), "sun_color": Color("FFB765"), "sun_energy": 1.6, "shadow": 0.46,
		"motes": Color(1.0, 0.82, 0.50, 0.34),
		"traffic": [
			{"color": Color(1.0, 0.94, 0.80, 0.85), "size": 0.011, "count": 4, "seconds": 48.0, "path": PackedVector3Array([Vector3(509.3, -4.4, -1150), Vector3(346.5, -6.2, -900), Vector3(236.1, -6.6, -700), Vector3(169.3, -6.6, -560), Vector3(111.1, -6.6, -420), Vector3(68.1, -6.6, -300), Vector3(34.2, -6.6, -190)])},
			{"color": Color(1.0, 0.94, 0.80, 0.85), "size": 0.011, "count": 3, "seconds": 41.0, "path": PackedVector3Array([Vector3(516.7, -4.4, -1150), Vector3(353.9, -6.2, -900), Vector3(243.5, -6.6, -700), Vector3(176.7, -6.6, -560), Vector3(118.5, -6.6, -420), Vector3(75.5, -6.6, -300), Vector3(41.6, -6.6, -190)])},
			{"color": Color(1.0, 0.18, 0.08, 0.80), "size": 0.008, "count": 4, "seconds": 45.0, "path": PackedVector3Array([Vector3(56.2, -6.5, -190), Vector3(90.1, -6.5, -300), Vector3(133.1, -6.5, -420), Vector3(191.3, -6.5, -560), Vector3(258.1, -6.5, -700), Vector3(368.5, -6.1, -900), Vector3(531.2, -4.2, -1150)])},
		],
	},
]

var active := DEFAULT
var _tiles: Dictionary = {}
var _stars: Dictionary = {}
var _single_btn: Button
var _rotate_btn: Button
var _status: Label
var _rotation_row: HBoxContainer
var _timer_btn: Button
var _random_btn: Button
var _next_btn: Button
var _done_btn: Button
var _fonts: Dictionary = {}
var _heart_on: Texture2D
var _heart_off: Texture2D
var _showing_for := 0.0
## Set by the lobby while something covers the backdrop, so nobody misses a change.
var hold := false


static func entry(id: String) -> Dictionary:
	for item in LIST:
		if item["id"] == id:
			return item
	return LIST[0]


static func known(id: String) -> bool:
	return LIST.any(func(item: Dictionary) -> bool: return item["id"] == id)


static func favorites() -> Array[String]:
	var kept: Array[String] = []
	for id: Variant in Settings.get_value("lobby_wallpaper_favorites"):
		if known(str(id)):
			kept.append(str(id))
	return kept


static func rotating() -> bool:
	return Settings.get_value("lobby_wallpaper_mode") == ROTATE


## The wallpaper for this visit to the lobby. Rotation moves on once per launch or return.
static func for_this_visit() -> String:
	var id := str(Settings.get_value("lobby_wallpaper"))
	if not known(id):
		id = DEFAULT
	if rotating():
		var following := _after(id)
		if following != id:
			id = following
			Settings.remember({"lobby_wallpaper": id})
	return id


static func _after(id: String) -> String:
	var kept := favorites()
	if kept.is_empty():
		return id
	return kept[(kept.find(id) + 1) % kept.size()]


func _ready() -> void:
	hide()
	_heart_on = _heart(true)
	_heart_off = _heart(false)
	_build()
	_refresh()


func _process(delta: float) -> void:
	var seconds := int(Settings.get_value("lobby_wallpaper_timer"))
	if not rotating() or seconds <= 0 or hold or visible or favorites().size() < 2:
		_showing_for = 0.0
		return
	_showing_for += delta
	if _showing_for >= seconds:
		next()


func open() -> void:
	_refresh()
	show()
	(_tiles[active] as Button).grab_focus()


func close() -> void:
	if visible:
		hide()
		closed.emit()


func next() -> void:
	_show(_after(active))


func randomize_favorite() -> void:
	var others := favorites().filter(func(id: String) -> bool: return id != active)
	if not others.is_empty():
		_show(others.pick_random())


func _show(id: String) -> void:
	_showing_for = 0.0
	if id == active:
		return
	active = id
	Settings.remember({"lobby_wallpaper": id})
	wanted.emit(id)
	_refresh()


func _set_mode(mode: String) -> void:
	var changes := {"lobby_wallpaper_mode": mode}
	# Rotation needs something to start from.
	if mode == ROTATE and favorites().is_empty():
		changes["lobby_wallpaper_favorites"] = [active]
	Settings.remember(changes)
	_showing_for = 0.0
	_refresh()


func _toggle_favorite(id: String) -> void:
	var kept := favorites()
	if id in kept:
		kept.erase(id)
	else:
		kept.append(id)
	# Keep the rotation in the order of the gallery, whatever order they were picked in.
	var ordered: Array = LIST.map(func(item: Dictionary) -> String: return item["id"]).filter(func(item: String) -> bool: return item in kept)
	Settings.remember({"lobby_wallpaper_favorites": ordered})
	_showing_for = 0.0
	_refresh()


func _cycle_timer() -> void:
	var now := TIMERS.find(int(Settings.get_value("lobby_wallpaper_timer")))
	Settings.remember({"lobby_wallpaper_timer": TIMERS[(now + 1) % TIMERS.size()]})
	_showing_for = 0.0
	_refresh()


func _refresh() -> void:
	if _tiles.is_empty():
		return
	var turning := rotating()
	var kept := favorites()
	_style_choice(_single_btn, not turning)
	_style_choice(_rotate_btn, turning)
	for id: String in _tiles:
		var tile: Button = _tiles[id]
		var here := id == active
		var loved := id in kept
		tile.add_theme_stylebox_override("normal", _frame(WARM if here else Color("76545F"), 3 if here else 1))
		tile.add_theme_stylebox_override("hover", _frame(Color("FFE0B8"), 3 if here else 2))
		tile.add_theme_stylebox_override("pressed", _frame(CREAM, 3))
		tile.accessibility_name = "%s%s" % [entry(id)["name"], ", showing" if here else ""]
		var badge: Control = tile.get_node("Badge")
		badge.visible = here
		(badge.get_child(0) as Label).text = "SHOWING" if turning else "LOCKED"
		(tile.get_node("Picture") as TextureRect).modulate = Color.WHITE if here or not turning or loved else Color(0.62, 0.62, 0.66)
		var star: Button = _stars[id]
		star.icon = _heart_on if loved else _heart_off
		star.tooltip_text = "Remove from favorites" if loved else "Add to favorites"
		star.accessibility_name = "%s: %s" % [star.tooltip_text, entry(id)["name"]]
	_rotation_row.visible = turning
	var seconds := int(Settings.get_value("lobby_wallpaper_timer"))
	_timer_btn.text = "EACH VISIT ONLY" if seconds == 0 else "EVERY %d SEC" % seconds
	var enough := kept.size() >= 2
	_next_btn.disabled = kept.is_empty() or (kept.size() == 1 and kept[0] == active)
	_random_btn.disabled = _next_btn.disabled
	if not turning:
		_status.text = "This wallpaper stays until you pick another."
	elif enough:
		_status.text = "%d favorites take turns each time you return%s." % [kept.size(), "" if seconds == 0 else " and every %d seconds" % seconds]
	else:
		_status.text = "Heart at least two wallpapers to rotate them."
	_wire_focus()
	reset_size.call_deferred()


func _build() -> void:
	name = "WallpaperPicker"
	set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	offset_left = -540
	offset_right = -48
	offset_top = 0
	offset_bottom = 0
	grow_vertical = Control.GROW_DIRECTION_BOTH
	var shell := StyleBoxFlat.new()
	shell.bg_color = Color(0.10, 0.08, 0.11, 0.95)
	shell.border_color = Color("98675E")
	shell.set_border_width_all(1)
	shell.set_corner_radius_all(12)
	shell.set_content_margin_all(22)
	add_theme_stylebox_override("panel", shell)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	column.add_child(_label("WALLPAPERS", 27, Color.WHITE, 750))

	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 8)
	column.add_child(modes)
	_single_btn = _button("LOCK ONE", _set_mode.bind(SINGLE))
	_rotate_btn = _button("ROTATE FAVORITES", _set_mode.bind(ROTATE))
	modes.add_child(_single_btn)
	modes.add_child(_rotate_btn)
	_status = _label("", 14, MUTED, 500)
	column.add_child(_status)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	column.add_child(grid)
	for item in LIST:
		grid.add_child(_tile(item))

	_rotation_row = HBoxContainer.new()
	_rotation_row.add_theme_constant_override("separation", 8)
	column.add_child(_rotation_row)
	_timer_btn = _button("", _cycle_timer)
	_timer_btn.tooltip_text = "How often the wallpaper changes while you stay in the lobby"
	_random_btn = _button("RANDOMIZE", randomize_favorite)
	_next_btn = _button("NEXT", next)
	for button: Button in [_timer_btn, _random_btn, _next_btn]:
		_style_choice(button, false)
		_rotation_row.add_child(button)
	_timer_btn.size_flags_stretch_ratio = 1.4

	_done_btn = _button("DONE", close)
	_style_choice(_done_btn, true)
	column.add_child(_done_btn)


func _tile(item: Dictionary) -> Button:
	var id := String(item["id"])
	var tile := Button.new()
	tile.custom_minimum_size = TILE
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tile.add_theme_stylebox_override("focus", _focus_frame())
	tile.pressed.connect(_show.bind(id))
	_tiles[id] = tile

	var picture := TextureRect.new()
	picture.name = "Picture"
	picture.texture = load(FOLDER + id + "_thumb.webp")
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.show_behind_parent = true
	tile.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 2)

	var strip := ColorRect.new()
	strip.color = Color(0.05, 0.04, 0.07, 0.78)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -27
	var title := _label(String(item["name"]), 13, CREAM, 650)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.clip_text = true
	strip.add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.offset_left = 9

	var badge := PanelContainer.new()
	badge.name = "Badge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.position = Vector2(9, 9)
	var pill := StyleBoxFlat.new()
	pill.bg_color = WARM
	pill.set_corner_radius_all(4)
	pill.content_margin_left = 7
	pill.content_margin_right = 7
	pill.content_margin_top = 1
	pill.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", pill)
	badge.add_child(_label("", 11, Color("33202A"), 750))
	tile.add_child(badge)

	var star := Button.new()
	star.custom_minimum_size = Vector2(34, 34)
	star.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	star.expand_icon = true
	star.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state: String in ["normal", "hover", "pressed"]:
		var disc := StyleBoxFlat.new()
		disc.bg_color = Color(0.05, 0.04, 0.07, 0.72 if state == "normal" else 0.95)
		disc.set_corner_radius_all(17)
		disc.set_content_margin_all(8)
		star.add_theme_stylebox_override(state, disc)
	var ring := _focus_frame()
	ring.set_corner_radius_all(19)
	star.add_theme_stylebox_override("focus", ring)
	star.pressed.connect(_toggle_favorite.bind(id))
	tile.add_child(star)
	star.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	star.offset_left = -41
	star.offset_right = -7
	star.offset_top = 7
	star.offset_bottom = 41
	_stars[id] = star
	return tile


## Hearts sit on top of their tiles, so directional focus needs telling which way to go.
func _wire_focus() -> void:
	var ids: Array = _tiles.keys()
	var above: Array[Button] = [_single_btn, _rotate_btn]
	var below: Array[Button] = [_done_btn, _done_btn]
	if _rotation_row.visible:
		below = [_timer_btn, _timer_btn if _next_btn.disabled else _next_btn]
	for i in ids.size():
		var tile: Button = _tiles[ids[i]]
		var star: Button = _stars[ids[i]]
		var left: Button = _stars[ids[i - 1]] if i % 2 == 1 else tile
		var right: Button = _tiles[ids[i + 1]] if i % 2 == 0 and i + 1 < ids.size() else star
		_link(tile, left, star, _tiles[ids[i - 2]] if i >= 2 else above[i % 2], _tiles[ids[i + 2]] if i + 2 < ids.size() else below[i % 2])
		_link(star, tile, right, _stars[ids[i - 2]] if i >= 2 else above[i % 2], _stars[ids[i + 2]] if i + 2 < ids.size() else below[i % 2])
	var last: Button = _tiles[ids[ids.size() - 2]]
	_link(_single_btn, _single_btn, _rotate_btn, _single_btn, _tiles[ids[0]])
	_link(_rotate_btn, _single_btn, _rotate_btn, _rotate_btn, _tiles[ids[1]])
	_link(_timer_btn, _timer_btn, _random_btn if not _random_btn.disabled else _timer_btn, last, _done_btn)
	_link(_random_btn, _timer_btn, _next_btn, last, _done_btn)
	_link(_next_btn, _random_btn, _next_btn, _tiles[ids[ids.size() - 1]], _done_btn)
	_link(_done_btn, _done_btn, _done_btn, _timer_btn if _rotation_row.visible else last, _done_btn)


func _link(from: Button, left: Button, right: Button, up: Button, down: Button) -> void:
	from.focus_neighbor_left = from.get_path_to(left)
	from.focus_neighbor_right = from.get_path_to(right)
	from.focus_neighbor_top = from.get_path_to(up)
	from.focus_neighbor_bottom = from.get_path_to(down)


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 42
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _font(650))
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_stylebox_override("focus", _focus_frame())
	button.pressed.connect(action)
	return button


func _style_choice(button: Button, chosen: bool) -> void:
	var ink := Color("382129") if chosen else CREAM
	for key: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, ink)
	button.add_theme_color_override("font_disabled_color", Color("8C7C86"))
	var fills := {"normal": WARM if chosen else Color("2B202A"), "hover": Color("FFD095") if chosen else Color("49303D"),
		"pressed": Color("F3A367") if chosen else Color("573843"), "disabled": Color("231B23")}
	for state: String in fills:
		var face := StyleBoxFlat.new()
		face.bg_color = fills[state]
		face.border_color = Color("FFD9A5") if chosen else Color("4C3A44") if state == "disabled" else Color("78505B")
		face.set_border_width_all(1)
		face.set_corner_radius_all(8)
		button.add_theme_stylebox_override(state, face)


func _frame(edge: Color, width: int) -> StyleBoxFlat:
	var frame := StyleBoxFlat.new()
	frame.draw_center = false
	frame.border_color = edge
	frame.set_border_width_all(width)
	frame.set_corner_radius_all(6)
	return frame


func _focus_frame() -> StyleBoxFlat:
	var frame := _frame(Color("FFF4D8"), 2)
	frame.set_corner_radius_all(9)
	frame.set_expand_margin_all(3)
	return frame


func _heart(filled: bool) -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M12 20.5C5 15.6 2.5 12.2 2.5 8.6 2.5 5.7 4.7 3.6 7.4 3.6c1.8 0 3.5 1 4.6 2.7 1.1-1.7 2.8-2.7 4.6-2.7 2.7 0 4.9 2.1 4.9 5 0 3.6-2.5 7-9.5 11.9z" fill="%s" stroke="%s" stroke-width="2" stroke-linejoin="round"/></svg>' % (["#FF6B5E", "#FF6B5E"] if filled else ["none", "#FFF3E0"])
	var image := Image.new()
	if image.load_svg_from_string(svg, 2.0) != OK:
		return null
	return ImageTexture.create_from_image(image)


func _font(weight: int) -> Font:
	if not _fonts.has(weight):
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
		font.font_weight = weight
		_fonts[weight] = font
	return _fonts[weight] as Font


func _label(text: String, size: int, color: Color, weight: int) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
