extends CanvasLayer
## The fish log: every kind there is, what the player has landed of each and the best of them, and
## for what is still missing where and when to look for it.

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const Creel := preload("res://scripts/fishing/fish_creel.gd")
const Picture := preload("res://scripts/fishing/fish_picture.gd")

const SIZE := Vector2(980.0, 640.0)

var buttons: Dictionary[String, Button] = {}
var shown := ""  # The kind, or the legend, that is looked at.

var _player: CharacterBody3D
var _creel: Creel
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _count: Label
var _rows: VBoxContainer
var _picture: Picture
var _name: Label
var _facts: Label
var _tip: Label
var _bag: Label


func setup(player: CharacterBody3D, creel: Creel) -> void:
	name = "FishLog"
	layer = 12
	visible = false
	_player = player
	_creel = creel


func is_open() -> bool:
	return _open


func open() -> void:
	if _open:
		return
	if _panel == null:
		_build()
		Settings.changed.connect(_scale)
		_scale()
	_open = true
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_player.overlay_locked = true
	_fill()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	_picture.rest()
	if is_instance_valid(_player):
		_player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(_delta: float) -> void:
	if _open and (_player.dying or _player.health <= 0.0):
		close()


func _input(event: InputEvent) -> void:
	if _open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back") or event.is_action_pressed("kick") and not event is InputEventJoypadButton):
		close()
		get_viewport().set_input_as_handled()


func _fill() -> void:
	buttons.clear()
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	_count.text = "%d of %d kinds  ·  line holds %d%%" % [_creel.log.size(), Catalog.FISH.size(), roundi(_creel.line_grade() * 100.0)]
	_rows.add_child(Sheet.words("Legends", 15, Glass.GOLD))
	_grid(Catalog.LEGENDS.keys(), true)
	var listed: Dictionary[String, bool] = {}
	for water: int in Catalog.Water.values():
		var here: Array = Catalog.FISH.keys().filter(func(id: String) -> bool: return not listed.has(id) and Catalog.FISH[id]["in"][0] == water)
		for id: String in here:
			listed[id] = true
		if not here.is_empty():
			_rows.add_child(Sheet.words(Catalog.WATER_NAMES[water].capitalize(), 15, Glass.SOFT))
			_grid(here, false)
	var bag := PackedStringArray()
	for i in _creel.fish.size():
		bag.append("%s %s" % [_creel.title(i), Catalog.weight_words(_creel.fish[i]["kg"])])
	_bag.text = "In your creel, %d of %d\n%s" % [_creel.fish.size(), Creel.ROOM, ", ".join(bag) if not bag.is_empty() else "Nothing yet"]
	var first: String = shown if buttons.has(shown) else String(buttons.keys()[0])
	buttons[first].grab_focus()
	_show(first)


func _grid(ids: Array, legends: bool) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	_rows.add_child(grid)
	for id: String in ids:
		var had: bool = _creel.legends.has(id) if legends else _creel.log.has(id)
		var title: String = Catalog.LEGENDS[id]["name"] if legends else Catalog.FISH[id]["name"]
		var button := Sheet.button(title if had or legends else "Not caught yet", func() -> void: _show(id))
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(238, 36)
		if not had:
			button.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
		button.focus_entered.connect(_show.bind(id))
		grid.add_child(button)
		buttons[id] = button


func _show(id: String) -> void:
	shown = id
	for each in buttons:
		Sheet.dress(buttons[each], each == id)
		if not (_creel.log.has(each) or _creel.legends.has(each)):
			buttons[each].add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	if Catalog.LEGENDS.has(id):
		var row: Dictionary = Catalog.LEGENDS[id]
		var had := _creel.legends.has(id)
		_picture.show_fish(row["fish"], row.get("infected", false), had)
		_name.text = row["name"]
		_facts.text = Catalog.size_words(row["fish"], row["kg"]) if had else "Still out there"
		_tip.text = row["tip"]
		return
	var had := _creel.log.has(id)
	_picture.show_fish(id, false, had)
	_name.text = Catalog.FISH[id]["name"] if had else "Not caught yet"
	_facts.text = "%d landed. Best %s" % [_creel.log[id]["n"], Catalog.size_words(id, _creel.log[id]["best"])] if had else ", ".join((Catalog.FISH[id]["in"] as Array).map(func(water: int) -> String: return Catalog.WATER_NAMES[water])).capitalize()
	_tip.text = Catalog.FISH[id]["tip"]


func _scale() -> void:
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.024, 0.047, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -SIZE.x * 0.5
	_panel.offset_right = SIZE.x * 0.5
	_panel.offset_top = -SIZE.y * 0.5
	_panel.offset_bottom = SIZE.y * 0.5
	_panel.pivot_offset = SIZE * 0.5
	add_child(_panel)
	Sheet.frost(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	_panel.add_child(stack)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	stack.add_child(top)
	var title := Sheet.words("Fish log", 26, Glass.INK, 700)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_count = Sheet.words("", 16, Glass.SOFT)
	top.add_child(_count)
	top.add_child(Sheet.button("Close", close))
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 24)
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(halves)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 500.0
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	halves.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	scroll.add_child(_rows)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 10)
	halves.add_child(page)
	_picture = Picture.new()
	page.add_child(_picture)
	_name = Sheet.words("", 26, Glass.INK, 700)
	page.add_child(_name)
	_facts = Sheet.words("", 17)
	page.add_child(_facts)
	_tip = Sheet.words("", 17, Glass.SOFT, 500)
	page.add_child(_tip)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(gap)
	_bag = Sheet.words("", 15, Glass.SOFT, 500)
	page.add_child(_bag)
	for long: Label in [_facts, _tip, _bag]:
		long.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
