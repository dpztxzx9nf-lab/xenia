extends CanvasLayer
## The Base Trade Terminal screen: sell surplus, upgrade the dock, collect a supply payout,
## and switch the helipad beacons.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const GREEN := Color("6FE07F")
const AMBER := Color("FFB03A")
const MUTED := Color("B4BDC8")
const PLATE := Color(0.045, 0.07, 0.10, 0.94)

var keeper: Node
var _panel: PanelContainer
var _title: Label
var _note: Label
var _status: Label
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _player: CharacterBody3D
var _first: Button


func _init() -> void:
	name = "BaseMarketHud"
	layer = 12


func _ready() -> void:
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -300
	_panel.offset_right = 300
	_panel.offset_top = -210
	_panel.offset_bottom = 210
	_panel.pivot_offset = Vector2(300, 210)
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.set_corner_radius_all(10)
	skin.border_width_left = 5
	skin.border_color = GOLD
	skin.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	_title = _label(column, 24, GOLD)
	_status = _label(column, 15, INK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note = _label(column, 14, MUTED)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_first = _button(column, "Sell Clan Stash Supplies", func() -> void: keeper.sell_stash())
	_button(column, "Sell Pack Supplies", func() -> void: keeper.sell_pack())
	_button(column, "Upgrade Outpost Dock", func() -> void: keeper.upgrade())
	_button(column, "Collect Supply Payout", func() -> void: keeper.claim_payout())
	_button(column, "Toggle Helipad Beacons", func() -> void: keeper.toggle_beacons())
	_button(column, "Close", close)
	_label(column, 13, MUTED).text = "E or Esc closes the terminal"


func setup(player: CharacterBody3D) -> void:
	_player = player


func ui_open() -> bool:
	return _open


func open_for(base_name: String) -> void:
	_open = true
	_title.text = "BASE TRADE TERMINAL"
	_note.text = base_name
	refresh()
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _player:
		_player.overlay_locked = true
	visible = true
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	if _first:
		_first.grab_focus()


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if _player:
		_player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func refresh() -> void:
	if not _open or keeper == null:
		return
	_status.text = keeper.status_line()
	_note.text = keeper.note_line()


func note(words: String) -> void:
	_note.text = words


func _process(_delta: float) -> void:
	if _open and (Boot.map_open or (_player and _player.dying)):
		close()


func _input(event: InputEvent) -> void:
	if _open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


static func _label(into: Control, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	into.add_child(label)
	return label


static func _button(into: Control, words: String, call: Callable) -> Button:
	var button := Button.new()
	button.text = words
	for state: Array in [["normal", 0.16], ["hover", 0.3], ["pressed", 0.42], ["focus", 0.3]]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color(GOLD, state[1])
		skin.set_corner_radius_all(6)
		skin.set_border_width_all(2 if state[0] == "focus" else 0)
		skin.border_color = GOLD
		skin.content_margin_left = 14
		skin.content_margin_right = 14
		skin.content_margin_top = 6
		skin.content_margin_bottom = 6
		button.add_theme_stylebox_override(state[0], skin)
	button.pressed.connect(call)
	into.add_child(button)
	return button
