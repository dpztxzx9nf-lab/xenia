extends CanvasLayer
## Flagpole screen: pick an emblem and the primary and secondary V1 colours.

signal confirmed(base: int, emblem: String, primary: int, secondary: int)

const Glass := preload("res://scripts/hud/glass.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const PadFocus := preload("res://scripts/hud/pad_focus.gd")
const Look := preload("res://scripts/world_gen/clan_base_props/flag_mesh.gd")

const AMBER := Glass.GOLD
const INK := Glass.INK
const DIM := Glass.SOFT
const PLATE := Color(Glass.PANE, 0.94)

var base := -1
var emblem := "shield"
var primary := 0
var secondary := 2

var _player: CharacterBody3D
var _panel: PanelContainer
var _title: Label
var _note: Label
var _emblems: Array[Button] = []
var _first: Array[Button] = []
var _second: Array[Button] = []
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func setup(player: CharacterBody3D) -> void:
	_player = player


func _ready() -> void:
	name = "ClanFlagUi"
	layer = 12
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -310
	_panel.offset_right = 310
	_panel.offset_top = -210
	_panel.offset_bottom = 210
	_panel.add_theme_stylebox_override("panel", Glass.pane(PLATE, 28, Vector2(24, 20)))
	add_child(_panel)
	PadFocus.new().attach(_panel, close)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)
	_title = _label(column, 26, INK)
	_note = _label(column, 15, DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label(column, 16, INK).text = "Emblem"
	var emblems := _row(column)
	for id in Look.EMBLEMS:
		var pick := _button(emblems, Look.emblem_name(id), choose_emblem.bind(id))
		pick.custom_minimum_size = Vector2(88, 34)
		_emblems.append(pick)
	_label(column, 16, INK).text = "Primary"
	var first := _row(column)
	for i in Look.COLORS.size():
		var swatch := _button(first, "", choose_primary.bind(i))
		swatch.custom_minimum_size = Vector2(36, 30)
		_first.append(swatch)
	_label(column, 16, INK).text = "Secondary"
	var second := _row(column)
	for i in Look.COLORS.size():
		var swatch := _button(second, "", choose_secondary.bind(i))
		swatch.custom_minimum_size = Vector2(36, 30)
		_second.append(swatch)
	var ending := _row(column)
	_button(ending, "Save flag", confirm)
	_button(ending, "Close", close)
	_label(column, 13, DIM).text = "Esc or E closes the flagpole"


func open_for(which: int, title: String, mark: String, one: int, two: int) -> void:
	base = which
	_title.text = Glass.calm(title)
	_note.text = "The compound flag, wall banners and map pin take these colours."
	choose_emblem(mark)
	choose_primary(one)
	choose_secondary(two)
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _player:
		_player.overlay_locked = true
	visible = true
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func close() -> void:
	if not visible:
		return
	visible = false
	if _player:
		_player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(_delta: float) -> void:
	if visible and _player and _player.in_match:
		close()


func is_open() -> bool:
	return visible


func choose_emblem(id: String) -> void:
	emblem = id if Look.emblem_ok(id) else "shield"
	for i in _emblems.size():
		_paint(_emblems[i], Look.EMBLEMS[i] == emblem, Color(1, 1, 1, 0.1))


func choose_primary(i: int) -> void:
	primary = clampi(i, 0, Look.COLORS.size() - 1)
	_swatches(_first, primary)


func choose_secondary(i: int) -> void:
	secondary = clampi(i, 0, Look.COLORS.size() - 1)
	_swatches(_second, secondary)


func confirm() -> void:
	close()
	confirmed.emit(base, emblem, primary, secondary)


func _swatches(row: Array[Button], chosen: int) -> void:
	for i in row.size():
		_paint(row[i], i == chosen, Look.COLORS[i])


func _paint(button: Button, on: bool, fill: Color) -> void:
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = fill
		skin.set_corner_radius_all(10)
		skin.set_border_width_all(3 if on or state == "focus" else 0)
		skin.border_color = INK if on else AMBER
		button.add_theme_stylebox_override(state, skin)


func _row(into: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	into.add_child(row)
	return row


func _label(into: Node, size: int, tint: Color) -> Label:
	var words := Label.new()
	words.add_theme_font_override("font", Glass.font(700 if size > 20 else 600))
	words.add_theme_font_size_override("font_size", size)
	words.add_theme_color_override("font_color", tint)
	into.add_child(words)
	return words


func _button(into: Node, text: String, call: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_override("font", Glass.font(600))
	for state: String in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, Glass.pane(Color(1, 1, 1, 0.1 if state == "normal" else 0.2), 12, Vector2(16, 6)))
	button.pressed.connect(call)
	into.add_child(button)
	return button
