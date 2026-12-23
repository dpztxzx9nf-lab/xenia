extends Control
## A separate gallery destination, leaving existing mode cards and launch paths alone.
const ROTATION := preload("res://scripts/map_rotation.gd")
const FEEDBACK := preload("res://scripts/menu_feedback.gd")
const GOLD := Color("FFBA73")
const INK := Color("FFF3E0")
const MUTED := Color("D1BEC3")
var _mode: OptionButton
var _map: OptionButton
var _metric: Label
var _local: Label
var _status: Label
var _rows: VBoxContainer
var _share: Button
var _refresh: Button
var _generation := 0
var _font := SystemFont.new()
var _busy := false

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_font.font_names = PackedStringArray(["Segoe UI","Noto Sans"])
	_build()
	FEEDBACK.install(self)
	FriendsRecords.changed.connect(_update_local)
	Account.changed.connect(_load_board)
	_mode.select(0)
	_mode_changed(0)
	_mode.grab_focus()

func _label(value: String, size_px: int, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font",_font)
	label.add_theme_font_size_override("font_size",size_px)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _box(color: Color, border: Color = Color("76535D")) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style

func _button(value: String) -> Button:
	var b := Button.new()
	b.text = value
	b.custom_minimum_size.y = 44
	b.add_theme_font_override("font",_font)
	b.add_theme_font_size_override("font_size",18)
	b.add_theme_stylebox_override("normal",_box(Color("302530")))
	b.add_theme_stylebox_override("hover",_box(Color("4A303E"),GOLD))
	b.add_theme_stylebox_override("pressed",_box(Color("63413B"),GOLD))
	b.add_theme_stylebox_override("focus",_box(Color.TRANSPARENT,GOLD))
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color("211923")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right"]:
		margin.add_theme_constant_override("margin_"+side,56)
	for side in ["top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,25)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation",14)
	margin.add_child(page)
	page.add_child(_label("XENIA   /   LOCAL GAMES",16,GOLD))
	page.add_child(_label("FRIENDS LEADERBOARDS",44))
	page.add_child(_label("Beat your friends’ personal bests, even when they’re offline.",21,MUTED))
	var filters := HBoxContainer.new()
	filters.add_theme_constant_override("separation",12)
	page.add_child(filters)
	_mode = OptionButton.new()
	_mode.name = "Mode"
	_mode.accessibility_name = "Game mode"
	_mode.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode.add_theme_font_size_override("font_size",20)
	_mode.custom_minimum_size.y = 48
	for entry in FriendsRecords.MODE_TITLES:
		_mode.add_item(entry[1])
		_mode.set_item_metadata(_mode.item_count-1,entry[0])
	filters.add_child(_mode)
	_mode.item_selected.connect(_mode_changed)
	_map = OptionButton.new()
	_map.name = "Map"
	_map.accessibility_name = "Map"
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.add_theme_font_size_override("font_size",20)
	filters.add_child(_map)
	_map.item_selected.connect(func(_i:int)->void: _load_board())
	_refresh = _button("Refresh")
	_refresh.pressed.connect(_load_board)
	filters.add_child(_refresh)
	_metric = _label("",18,GOLD)
	_metric.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_metric)
	var personal := PanelContainer.new()
	personal.add_theme_stylebox_override("panel",_box(Color("563B36"),GOLD))
	page.add_child(personal)
	_local = _label("",24)
	personal.add_child(_local)
	var top := HBoxContainer.new()
	page.add_child(top)
	top.add_child(_label("RANK   /   FRIEND",16,MUTED))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(fill)
	top.add_child(_label("PERSONAL BEST",16,MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.name = "RankRows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation",8)
	scroll.add_child(_rows)
	_status = _label("",17,MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_status)
	var privacy := _label("Friends-only • Scores are reported by local games, not verified competitive rankings. No rewards.",15,MUTED)
	privacy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(privacy)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation",10)
	page.add_child(footer)
	var back := _button("<  Local Games")
	back.pressed.connect(_back)
	footer.add_child(back)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	_share = _button("Share my recorded bests")
	_share.pressed.connect(_toggle_sharing)
	footer.add_child(_share)

func _id() -> String:
	if _mode.selected < 0 or _map.selected < 0:
		return ""
	return FriendsRecords.board(str(_mode.get_item_metadata(_mode.selected)),str(_map.get_item_metadata(_map.selected)))

func _mode_changed(_i:int) -> void:
	_map.clear()
	var mode := str(_mode.get_item_metadata(_mode.selected))
	var family := ROTATION.family_for(mode)
	if family.is_empty():
		_map.add_item("Standard course")
		_map.set_item_metadata(0,"fixed")
	else:
		for entry in ROTATION.maps_for(family):
			_map.add_item(entry.title)
			_map.set_item_metadata(_map.item_count-1,entry.id)
	_map.select(0)
	_map.disabled = family.is_empty()
	_load_board()

func _update_local() -> void:
	var id := _id()
	if id.is_empty():
		return
	_metric.text = FriendsRecords.metric(id)
	_local.text = "YOUR BEST  /  " + FriendsRecords.format_record(id,FriendsRecords.best(id))
	_share.disabled = _busy or FriendsRecords.account().is_empty() or (FriendsRecords.clear_pending() and not FriendsRecords.sharing())
	_share.text = "Stop sharing & remove shared scores" if FriendsRecords.sharing() else "Share my recorded bests"
	if FriendsRecords.clear_pending():
		_share.text = "Removal pending • retry refresh" if not FriendsRecords.sharing() else _share.text

func _toggle_sharing() -> void:
	if _busy:
		return
	_busy = true
	_update_local()
	await FriendsRecords.set_sharing(not FriendsRecords.sharing())
	if not is_inside_tree():
		return
	_busy = false
	_update_local()
	_load_board()

func _load_board() -> void:
	_generation += 1
	var request := _generation
	var id := _id()
	_update_local()
	for row in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	if FriendsRecords.account().is_empty():
		_status.text = "Sign in to see friends' bests. Device-only records are not shared."
		return
	_status.text = "Loading friends’ records…"
	await get_tree().create_timer(0.15).timeout
	if not is_inside_tree() or request != _generation:
		return
	var result := await FriendsRecords.fetch_board(id)
	if not is_inside_tree() or request != _generation:
		return
	if not result.get("ok",false):
		_status.text = "Friends scores aren’t available yet. Your personal best is saved locally."
		if FriendsRecords.clear_pending():
			_status.text += " Removal will retry when connected."
		return
	var payload: Variant = result.get("body",{})
	var received: Variant = payload.get("rows",[]) if payload is Dictionary else []
	if not received is Array:
		_status.text = "Could not read this leaderboard."
		return
	var place := 0
	var previous := -1
	var position := 0
	for item in received:
		if not item is Dictionary or not item.get("name") is String or not (item.get("value") is float or item.get("value") is int):
			continue
		var value := int(item.value)
		if not FriendsRecords.valid(id,value):
			continue
		position += 1
		if previous != value:
			place = position
			previous = value
		var own: bool = item.get("self",false) == true
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel",_box(Color("493433") if own else Color("302530"),GOLD if own else Color("76535D")))
		_rows.add_child(row)
		var line := HBoxContainer.new()
		row.add_child(line)
		var rank := _label("%02d" % place,22,GOLD)
		rank.custom_minimum_size.x = 62
		line.add_child(rank)
		var name_label := _label(str(item.name).left(16) + ("  (YOU)" if own else ""),22)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		line.add_child(_label(FriendsRecords.format_record(id,value),22,GOLD))
	_status.text = "No shared personal bests yet. Play a game and invite friends to compete!" if position == 0 else "%d shared personal best%s  •  Updated just now" % [position,"" if position == 1 else "s"]
	if FriendsRecords.clear_pending():
		_status.text += "  •  Removal pending"

func _back() -> void:
	get_tree().change_scene_to_file("res://scenes/range_select.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		if _mode.get_popup().visible or _map.get_popup().visible:
			return
		get_viewport().set_input_as_handled()
		_back()
