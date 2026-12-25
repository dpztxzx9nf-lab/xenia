extends CanvasLayer
## The Garage Console: service the vehicle on the pad, buy permanent fittings, and raise the bay.

signal closed

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const AMBER := Color("E2B02A")
const INK := Color("FFF4D6")
const DIM := Color("9AA7B8")
const PLATE := Color(0.045, 0.07, 0.10, 0.94)

var garage: Node
var base := -1

var _player: CharacterBody3D
var _panel: PanelContainer
var _title: Label
var _note: Label
var _scrap: Label
var _rows: VBoxContainer
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func setup(player: CharacterBody3D, keeper: Node) -> void:
	_player = player
	garage = keeper


func _ready() -> void:
	name = "GarageConsoleUi"
	layer = 12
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
	skin.border_color = AMBER
	skin.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	_title = _label(column, 24, AMBER)
	_note = _label(column, 14, DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scrap = _label(column, 16, INK)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	column.add_child(_rows)
	_label(column, 13, DIM).text = "Esc closes the console"


func open_for(which: int) -> void:
	base = which
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _player:
		_player.overlay_locked = true
	visible = true
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	refresh()


func close() -> void:
	if not visible:
		return
	visible = false
	if _player:
		_player.overlay_locked = false
	Input.mouse_mode = _was_mouse
	closed.emit()


func is_open() -> bool:
	return visible


func refresh() -> void:
	if not visible or garage == null:
		return
	_title.text = garage.base_title(base)
	_note.text = garage.console_note(base)
	_scrap.text = "SCRAP  %d" % garage.scrap()
	for child in _rows.get_children():
		child.queue_free()
	for row: Dictionary in garage.console_rows(base):
		var button := Button.new()
		button.text = String(row["label"])
		button.disabled = not bool(row["ok"])
		_paint(button)
		var act := String(row["act"])
		button.pressed.connect(func() -> void: garage.choose(base, act); refresh())
		_rows.add_child(button)
	if _rows.get_child_count() > 0:
		(_rows.get_child(0) as Button).grab_focus()


func _process(_delta: float) -> void:
	if visible and (Boot.map_open or (_player and _player.dying)):
		close()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


static func _label(into: Control, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	into.add_child(label)
	return label


static func _paint(button: Button) -> void:
	for state: Array in [["normal", 0.16], ["hover", 0.3], ["pressed", 0.42], ["focus", 0.3], ["disabled", 0.08]]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color(AMBER, state[1])
		skin.set_corner_radius_all(6)
		skin.set_border_width_all(2 if state[0] == "focus" else 0)
		skin.border_color = AMBER
		skin.content_margin_left = 12
		skin.content_margin_right = 12
		skin.content_margin_top = 6
		skin.content_margin_bottom = 6
		button.add_theme_stylebox_override(state[0], skin)
