extends CanvasLayer
## The trade screen of a stall. It only ever opens at one, and it shuts by itself when whoever is
## trading walks off, is hurt or goes down. black_market.gd says what there is and settles it.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Look := preload("res://scripts/weapon_mods/weapon_mod_bench_ui.gd")
const Catalog := preload("res://scripts/black_market/market_catalog.gd")

const INK := Look.INK
const MUTED := Look.MUTED
const CASH := UiKit.GOOD
const SIZE := Vector2(820.0, 600.0)

var tab := Catalog.RARE
## The buttons of the rows on show, by the id of what they trade.
var buttons: Dictionary[String, Button] = {}

var _market: Node3D
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _title: Label
var _purse: Label
var _note: Label
var _hint: Label
var _rows: VBoxContainer
var _tabs: Dictionary[String, Button] = {}


func setup(market: Node3D) -> void:
	name = "MarketUi"
	layer = 12
	visible = false
	_market = market


func _ready() -> void:
	_build()
	Settings.changed.connect(_scale)
	_scale()


func is_open() -> bool:
	return _open


func open(place: String) -> void:
	if _open:
		return
	_open = true
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_market.player.overlay_locked = true
	_title.text = "BLACK MARKET  ·  %s" % place.to_upper()
	_note.text = _market.elsewhere(place)
	show_tab(tab)


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if is_instance_valid(_market.player):
		_market.player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back"):
		close()
		get_viewport().set_input_as_handled()


func show_tab(id: String) -> void:
	tab = id
	for each in _tabs:
		_tabs[each].set_pressed_no_signal(each == id)
	refresh()
	_focus("")


func refresh() -> void:
	if not _open:
		return
	var held := ""
	for id in buttons:
		if buttons[id].has_focus():
			held = id
	_purse.text = "ON YOU  $%d" % _market.cash()
	_hint.text = _market.hint(tab)
	buttons.clear()
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for row: Dictionary in _market.goods(tab):
		_deal(row)
	if held != "":
		_focus(held)


## Back to the row that had it, or else to the first that can be pressed.
func _focus(id: String) -> void:
	if buttons.has(id) and not buttons[id].disabled:
		buttons[id].grab_focus()
		return
	for each in buttons:
		if not buttons[each].disabled:
			buttons[each].grab_focus()
			return
	_tabs[tab].grab_focus()


func _deal(row: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Look._skin(Look.CARD, Color(row["tint"], 0.75), 10))
	_rows.add_child(card)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	card.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	line.add_child(words)
	words.add_child(Look._label(row["label"], 18, row["tint"]))
	var detail := Look._label(row["detail"], 14, MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.add_child(detail)
	var id: String = row["id"]
	var button := Look._button(row["button"], func() -> void: _press(id))
	button.custom_minimum_size = Vector2(210.0, 42.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.disabled = not row["can"]
	line.add_child(button)
	buttons[id] = button


func _press(id: String) -> void:
	_market.trade(id)
	refresh()


func _scale() -> void:
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NIGHT, 0.55)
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
	_panel.add_theme_stylebox_override("panel", UiKit.plate())
	add_child(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	_panel.add_child(stack)
	var top := HBoxContainer.new()
	stack.add_child(top)
	_title = Look._label("", 25, UiKit.AMBER)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_purse = Look._label("", 25, CASH)
	top.add_child(_purse)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 6)
	stack.add_child(strip)
	for row in Catalog.TABS:
		var id: String = row[0]
		var button := Look._button(row[1], func() -> void: show_tab(id))
		button.toggle_mode = true
		strip.add_child(button)
		_tabs[id] = button
	_hint = Look._label("", 15, INK)
	stack.add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	stack.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 8)
	scroll.add_child(_rows)
	_note = Look._label("", 13, MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(_note)
	stack.add_child(Look._button("LEAVE", close))
