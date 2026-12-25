extends Control

const MENU_FEEDBACK := preload("res://scripts/menu_feedback.gd")

const MapRotation := preload("res://scripts/map_rotation.gd")
const ZombieProgress := preload("res://scripts/zombie_progress.gd")
const ChallengeRecords := preload("res://scripts/challenge_records.gd")
const GAMES := [
	["zombies", "Zombie Rounds", "Survive escalating zombie waves.", "SURVIVAL", "SOLO / ONLINE CO-OP", Color("FF9765")],
	["last_stand", "Last Stand", "Keep the relay alive through five waves.", "DEFENSE", "SOLO / 5 WAVES", Color("8DDDEB")],
	["solo_arena", "Solo Arena", "One rival. Your rules. Fast rematches.", "DUEL", "SOLO / CUSTOM", Color("FFD194")],
	["gun_game", "Gun Game", "Advance through the weapon ladder to win.", "ARCADE", "SOLO / BOT MATCH", Color("FFC879")],
	["extraction", "Extraction", "Grab supplies and make it out alive.", "EXTRACTION", "SOLO / SURVIVAL", Color("F8A576")],
	["parkour_rush", "Parkour Rush", "Jump obstacles and beat your best time.", "PARKOUR", "SOLO / TIME TRIAL", Color("8EE4B2")],
	["pillars", "Pillars", "Nine pillars. Last one standing wins.", "SURVIVAL", "SOLO / BOT MATCH", Color("FFC984")],
	["flick", "Flick Switch", "Snap to a new plate after every hit.", "FLICKING", "SOLO / 30 SEC", Color("F3B286")],
	["track", "Moving Targets", "Keep your aim on a constantly moving plate.", "TRACKING", "SOLO / 30 SEC", Color("83CCF4")],
	["steel", "Steel Clear", "Clear eight plates. Every miss adds a second.", "PRECISION", "SOLO / TIME TRIAL", Color("F1CA7B")],
	["crown_chase", "Crown Chase", "Steal the crown. Hold it for 45 seconds.", "CHASE", "SOLO / BOT MATCH", Color("F5D77F")],
	["runshot", "Shoot & Sprint", "Race the gates and clear five plates.", "AIM + MOVEMENT", "SOLO / TIME TRIAL", Color("CDACF8")],
	["team_deathmatch", "Team Deathmatch", "Race the rival team to the elimination target.", "TEAM COMBAT", "SOLO / 4v4 BOTS", Color("88CFFF")],
	["domination", "Domination", "Capture and hold three zones.", "CONTROL", "SOLO / 4v4 BOTS", Color("FBAA76")],
	["hardpoint", "Hardpoint", "Fight for the rotating scoring zone.", "CONTROL", "SOLO / 4v4 BOTS", Color("81E7C3")],
	["kill_confirmed", "Kill Confirmed", "Collect rival tags and deny theirs.", "TEAM COMBAT", "SOLO / 4v4 BOTS", Color("FAD873")],
	["search_destroy", "Search & Destroy", "One life per round. Secure the uplink.", "TACTICAL", "SOLO / 4v4 BOTS", Color("C7AEFF")],
	["capture_flag", "Capture the Flag", "Bring the rival flag back to your base.", "TEAM OBJECTIVE", "SOLO / 4v4 BOTS", Color("ED94AC")],
]
const LOBBY_SCENE := "res://scenes/lobby.tscn"
const RANGE_SCENE := "res://scenes/gun_range.tscn"
const COURSE_SCENE := "res://scenes/timed_challenge.tscn"
const ART_PATH := "res://mockup_assets/local_game_thumbnails/"
const MUTED := Color("D1BEC3")
const SURFACE := Color("302530")
const GOLD := Color("FFBA73")
const PAGE_SIZE := 6
const PAGE_NAMES := ["Survival & Arcade", "Skill & Challenges", "Team Games"]
const GAP := 16
static var _return_focus := "zombies"

var _frame: MarginContainer
var _scroll: ScrollContainer
var _grid: GridContainer
var _heading: Label
var _tiles: Array[Button] = []
var _art_slots: Array[Control] = []
var _back_button: Button
var _leaders: Button
var _page_tabs: Array[Button] = []
var _page_label: Label
var _previous: Button
var _next: Button
var _page_index := 0
var _columns := 3
var _fonts: Dictionary = {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_page()
	resized.connect(_fit)
	_fit()
	MENU_FEEDBACK.install(self)
	_focus_return_tile.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_camera_view") and not event.is_echo():
		Boot.toggle_camera_perspective()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("swap_camera_shoulder") and not event.is_echo():
		Boot.toggle_camera_shoulder()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
		_show_page(_page_index + (-1 if event.keycode == KEY_PAGEUP else 1), true)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		get_viewport().set_input_as_handled()
		_back()


func _build_page() -> void:
	ZombieProgress.load_saved()
	var backdrop := TextureRect.new()
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color("3B2431"), Color("1B1621")])
	var texture := GradientTexture2D.new()
	texture.gradient = grad
	texture.width = 64
	texture.height = 64
	texture.fill_from = Vector2.ZERO
	texture.fill_to = Vector2(0.8, 1.0)
	backdrop.texture = texture
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_frame = MarginContainer.new()
	_frame.name = "GalleryFrame"
	add_child(_frame)
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	_frame.add_child(page)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	page.add_child(header)
	var identity := VBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.add_theme_constant_override("separation", 0)
	header.add_child(identity)
	identity.add_child(_label("XENIA  /  PLAY", 14, GOLD, 650))
	_heading = _label("LOCAL GAMES", 47, Color("FFF3E0"), 850)
	identity.add_child(_heading)
	var count := _label("%02d MODES" % GAMES.size(), 15, GOLD, 700)
	count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(count)
	_leaders = _page_button("Friends Leaderboards")
	_leaders.name = "FriendsLeaderboards"
	_leaders.custom_minimum_size.x = 212
	_leaders.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_leaders.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/friends_leaderboards.tscn"))
	header.add_child(_leaders)
	if OS.is_debug_build() and ResourceLoader.exists("res://pvp_lab/entry.tscn"):
		var duel_test := _page_button("Duel Playtest")
		duel_test.name = "CompetitiveDuelTest"
		duel_test.tooltip_text = "Local competitive networking test; no public match"
		duel_test.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://pvp_lab/entry.tscn"))
		header.add_child(duel_test)

	var tabs := HBoxContainer.new()
	tabs.name = "GalleryPages"
	tabs.add_theme_constant_override("separation", 10)
	page.add_child(tabs)
	var group := ButtonGroup.new()
	for i in PAGE_NAMES.size():
		var tab := _page_button(PAGE_NAMES[i])
		tab.name = "Page%d" % (i + 1)
		tab.accessibility_name = "Page %d: %s" % [i + 1, PAGE_NAMES[i]]
		tab.toggle_mode = true
		tab.button_group = group
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = 41
		# The open page is a solid tab, so it reads at a glance.
		tab.add_theme_stylebox_override("pressed", _box(GOLD, 8, GOLD, 1))
		tab.add_theme_stylebox_override("hover_pressed", _box(Color("FFD095"), 8, GOLD, 1))
		for key: String in ["font_pressed_color", "font_hover_pressed_color"]:
			tab.add_theme_color_override(key, Color("33202A"))
		tab.pressed.connect(_show_page.bind(i, false))
		tabs.add_child(tab)
		_page_tabs.append(tab)

	_scroll = ScrollContainer.new()
	_scroll.name = "GalleryScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.y = 100
	page.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.name = "ModeCards"
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_scroll.add_child(_grid)
	for entry in GAMES:
		var tile := _mode_card(entry)
		_grid.add_child(tile)
		tile.focus_entered.connect(_reveal_tile.bind(tile))
		_tiles.append(tile)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	page.add_child(footer)
	_back_button = _page_button("‹  Back to lobby")
	_back_button.name = "BackToLobby"
	_back_button.custom_minimum_size.x = 165
	_back_button.pressed.connect(_back)
	footer.add_child(_back_button)
	var filler := Control.new()
	filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(filler)
	_previous = _page_button("‹  Previous")
	_previous.name = "PreviousPage"
	_previous.custom_minimum_size.x = 112
	_previous.pressed.connect(func() -> void: _show_page(_page_index - 1, true))
	footer.add_child(_previous)
	_page_label = _label("", 15, GOLD, 700)
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_page_label.custom_minimum_size.x = 60
	footer.add_child(_page_label)
	_next = _page_button("Next  ›")
	_next.name = "NextPage"
	_next.custom_minimum_size.x = 100
	_next.pressed.connect(func() -> void: _show_page(_page_index + 1, true))
	footer.add_child(_next)
	_show_page(0, false)


func _show_page(index: int, focus_card: bool = true) -> void:
	var target := clampi(index, 0, PAGE_NAMES.size() - 1)
	var focused := get_viewport().gui_get_focus_owner()
	var prior := _tiles.find(focused)
	_page_index = target
	var start := target * PAGE_SIZE
	for i in _tiles.size():
		var showing := i >= start and i < start + PAGE_SIZE
		_tiles[i].visible = showing
		_tiles[i].focus_mode = Control.FOCUS_ALL if showing else Control.FOCUS_NONE
	for i in _page_tabs.size():
		_page_tabs[i].set_pressed_no_signal(i == target)
	_page_label.text = "%d / %d" % [target + 1, PAGE_NAMES.size()]
	_previous.disabled = target == 0
	_next.disabled = target == PAGE_NAMES.size() - 1
	_scroll.scroll_vertical = 0
	_wire_navigation(_columns)
	if focus_card:
		var local := prior % PAGE_SIZE if prior >= 0 else 0
		_tiles[mini(start + local, _tiles.size() - 1)].grab_focus()


func _reveal_tile(tile: Button) -> void:
	# Wait for GridContainer to lay out newly visible page cards before
	# following focus; otherwise compact scroll can land on the old rect.
	await get_tree().process_frame
	if is_instance_valid(tile) and tile.visible and tile.has_focus():
		_scroll.ensure_control_visible(tile)


func _fit() -> void:
	if not is_instance_valid(_frame):
		return
	var outer := maxf(18.0, floorf((size.x - 1440.0) * 0.5))
	_frame.add_theme_constant_override("margin_left", int(outer))
	_frame.add_theme_constant_override("margin_right", int(outer))
	var vertical := 14 if size.y < 760.0 else 22
	_frame.add_theme_constant_override("margin_top", vertical)
	_frame.add_theme_constant_override("margin_bottom", vertical)
	var available := maxf(240.0, size.x - outer * 2.0)
	_columns = 3 if available >= 980.0 else (2 if available >= 610.0 else 1)
	_grid.columns = _columns
	_heading.add_theme_font_size_override("font_size", 36 if _columns == 1 else 47)
	for i in _page_tabs.size():
		_page_tabs[i].text = "%d" % (i + 1) if available < 610.0 else PAGE_NAMES[i]
	var tile_width := floorf((available - 10.0 - GAP * (_columns - 1)) / _columns)
	var row_budget := floorf((size.y - vertical * 2.0 - 206.0 - GAP) / 2.0)
	var art_height := roundf(clampf(minf((tile_width - 12.0) * 9.0 / 16.0, row_budget - 98.0), 116.0, 231.0)) if _columns == 3 else roundf(clampf((tile_width - 12.0) * 9.0 / 16.0, 115.0, 206.0))
	for i in _tiles.size():
		_tiles[i].custom_minimum_size = Vector2(tile_width, art_height + 101)
		_art_slots[i].custom_minimum_size.y = art_height
	_wire_navigation(_columns)


func _wire_navigation(columns: int) -> void:
	var start := _page_index * PAGE_SIZE
	_leaders.focus_neighbor_bottom = _leaders.get_path_to(_page_tabs[_page_index])
	var count := mini(PAGE_SIZE, _tiles.size() - start)
	var footer_target: Button = _next if not _next.disabled else _previous
	for i in count:
		var tile := _tiles[start + i]
		var row_start := i - (i % columns)
		var row_end := mini(row_start + columns - 1, count - 1)
		tile.focus_neighbor_left = tile.get_path_to(_tiles[start + maxi(i - 1, row_start)])
		tile.focus_neighbor_right = tile.get_path_to(_tiles[start + mini(i + 1, row_end)])
		tile.focus_neighbor_top = tile.get_path_to(_tiles[start + i - columns] if i >= columns else _page_tabs[_page_index])
		tile.focus_neighbor_bottom = tile.get_path_to(_tiles[start + i + columns] if i + columns < count else footer_target)
	for i in _page_tabs.size():
		var tab := _page_tabs[i]
		tab.focus_neighbor_top = tab.get_path_to(_leaders)
		tab.focus_neighbor_left = tab.get_path_to(_page_tabs[maxi(0, i - 1)])
		tab.focus_neighbor_right = tab.get_path_to(_page_tabs[mini(i + 1, _page_tabs.size() - 1)])
		tab.focus_neighbor_bottom = tab.get_path_to(_tiles[start + mini(i, columns - 1)])
	_back_button.focus_neighbor_top = _back_button.get_path_to(_tiles[start + maxi(0, count - columns)])
	_back_button.focus_neighbor_right = _back_button.get_path_to(footer_target)
	_previous.focus_neighbor_left = _previous.get_path_to(_back_button)
	_previous.focus_neighbor_right = _previous.get_path_to(_next if not _next.disabled else _back_button)
	_next.focus_neighbor_left = _next.get_path_to(_previous if not _previous.disabled else _back_button)
	_next.focus_neighbor_right = _next.get_path_to(_back_button)
	_previous.focus_neighbor_top = _previous.get_path_to(_tiles[start + count - 1])
	_next.focus_neighbor_top = _next.get_path_to(_tiles[start + count - 1])


func _focus_return_tile() -> void:
	for i in _tiles.size():
		if String(_tiles[i].name) == _return_focus:
			_show_page(floori(float(i) / PAGE_SIZE), false)
			_tiles[i].grab_focus()
			return
	_show_page(0, false)
	_tiles[0].grab_focus()


func _page_button(value: String) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 42
	button.add_theme_font_override("font", _font(650))
	button.add_theme_font_size_override("font_size", 16)
	_style_button(button, GOLD)
	button.add_theme_stylebox_override("pressed", _box(Color("63413B"), 8, GOLD, 1))
	button.add_theme_stylebox_override("hover_pressed", _box(Color("704838"), 8, GOLD, 2))
	button.add_theme_stylebox_override("disabled", _box(Color("261D28"), 8, Color("44313A"), 1))
	button.add_theme_color_override("font_disabled_color", Color("8F7781"))
	return button


func _mode_card(entry: Array) -> Button:
	var mode: String = entry[0]
	var title: String = entry[1]
	var detail: String = entry[2]
	var category: String = entry[3]
	var meta: String = entry[4]
	var accent: Color = entry[5]
	if mode == "zombies" and ZombieProgress.best_round > 0:
		meta = "BEST ROUND %d  /  SOLO & CO-OP" % ZombieProgress.best_round
	elif ChallengeRecords.COURSES.has(mode) and ChallengeRecords.best(mode) > 0:
		var best := ChallengeRecords.best(mode)
		var rank := ChallengeRecords.medal(mode, best)
		meta = "SOLO / BEST %s s" % ChallengeRecords.clock(best)
		if rank < ChallengeRecords.MEDALS.size():
			meta += " / %s MEDAL" % ChallengeRecords.MEDALS[rank]
	var button := Button.new()
	button.name = mode
	button.accessibility_name = title
	button.accessibility_description = detail + " " + meta
	_style_button(button, accent)
	button.pressed.connect(_open_range.bind(mode))

	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 5)
	button.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 6
	content.offset_top = 6
	content.offset_right = -6
	content.offset_bottom = -6

	var art := Panel.new()
	art.name = "ThumbnailFrame"
	art.clip_contents = true
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_theme_stylebox_override("panel", _box(accent.darkened(0.78), 5))
	content.add_child(art)
	_art_slots.append(art)
	var thumb := TextureRect.new()
	thumb.name = "ModeThumbnail"
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	art.add_child(thumb)
	thumb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var art_path := ART_PATH + mode + ".webp"
	if ResourceLoader.exists(art_path):
		thumb.texture = load(art_path) as Texture2D
	# Asset fallback is helpful for headless source-only smoke tests.
	if thumb.texture == null:
		var fallback := _label(title, 24, accent)
		fallback.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fallback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		art.add_child(fallback)
		fallback.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_style := _box(Color(0.11, 0.07, 0.11, 0.95), 6, accent.darkened(0.46), 1)
	badge_style.content_margin_left = 9
	badge_style.content_margin_right = 9
	badge_style.content_margin_top = 4
	badge_style.content_margin_bottom = 4
	chip.add_theme_stylebox_override("panel", badge_style)
	chip.add_child(_label(category, 12, accent, 700))
	art.add_child(chip)
	chip.position = Vector2(9, 9)

	var text_margin := MarginContainer.new()
	text_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_margin.add_theme_constant_override("margin_left", 8)
	text_margin.add_theme_constant_override("margin_right", 8)
	content.add_child(text_margin)
	var info := VBoxContainer.new()
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_theme_constant_override("separation", 3)
	text_margin.add_child(info)
	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info.add_child(title_row)
	var name_label := _label(title, 24, Color("FFF3E0"), 750)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(name_label)
	title_row.add_child(_label("›", 25, accent, 700))
	var description := _label(detail, 15, MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(description)
	info.add_child(_label(meta, 12, accent, 650))
	return button


func _style_button(button: Button, accent: Color) -> void:
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_stylebox_override("normal", _box(SURFACE, 10, Color("76535D"), 1))
	button.add_theme_stylebox_override("hover", _box(Color("4A303E"), 10, accent, 2))
	button.add_theme_stylebox_override("pressed", _box(Color("573843"), 10, accent, 2))
	var focus := _box(Color.TRANSPARENT, 10, Color("FFF2D9"), 2)
	focus.set_expand_margin_all(2)
	focus.draw_center = false
	button.add_theme_stylebox_override("focus", focus)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Boot.TEXT)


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


func _label(value: String, font_size: int, color: Color = Boot.TEXT, weight := 500) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font(weight))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _open_range(mode: String) -> void:
	_return_focus = mode
	if mode!="zombies" and not MapRotation.family_for(mode).is_empty():
		MapRotation.pending_mode=mode
		get_tree().change_scene_to_file("res://scenes/map_select.tscn")
		return
	if mode in ["team_deathmatch","domination","hardpoint","kill_confirmed","search_destroy","capture_flag"]:
		Boot.range_mode = mode
		get_tree().change_scene_to_file("res://scenes/team_match.tscn")
		return
	if ChallengeRecords.COURSES.has(mode):
		open_course(get_tree(), mode)
		return
	if mode in ["last_stand", "solo_arena", "gun_game", "extraction", "pillars", "crown_chase"]:
		get_tree().change_scene_to_file("res://scenes/" + mode + ".tscn")
		return
	if mode == "zombies":
		Boot.local_zombie_menu_pending = true
		get_tree().change_scene_to_file(LOBBY_SCENE)
		return
	Boot.range_mode = mode
	get_tree().change_scene_to_file(RANGE_SCENE)


## Opens a Timed Challenge, from its card or from the results of another one.
static func open_course(tree: SceneTree, course: String) -> void:
	_return_focus = course
	Boot.map_open = false
	if course == "parkour_rush":
		tree.change_scene_to_file("res://scenes/parkour_rush.tscn")
		return
	Boot.range_mode = course
	tree.change_scene_to_file(COURSE_SCENE)


func _back() -> void:
	get_tree().change_scene_to_file(LOBBY_SCENE)

