extends CanvasLayer
## The top-left corner of the open world. The widgets that used to place themselves there each
## get a row in one column instead. Their owners keep writing to them as before.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const FieldHud := preload("res://scripts/world_gen/field_hud.gd")
const AT := Vector2(42, 32)
const GAP := 16.0  # Clear of the compass.
const WIDEST := 460.0
const NARROWEST := 200.0

var _column: VBoxContainer


func _init() -> void:
	name = "HudDock"
	layer = 8
	_column = VBoxContainer.new()
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.position = AT
	_column.add_theme_constant_override("separation", 14)
	add_child(_column)


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	Settings.changed.connect(_fit)
	_fit()


func _process(_delta: float) -> void:
	visible = not Boot.map_open


## Give these widgets the next row, side by side.
func add_row(items: Array) -> void:
	items = items.filter(func(item: Variant) -> bool: return is_instance_valid(item))
	if items.is_empty():
		return
	var into: Container = _column
	if items.size() > 1:
		into = HBoxContainer.new()
		into.mouse_filter = Control.MOUSE_FILTER_IGNORE
		into.add_theme_constant_override("separation", 20)
		_column.add_child(into)
	for item: Control in items:
		if item.get_parent():
			item.reparent(into, false)
		else:
			into.add_child(item)
		if items.size() == 1:
			_wrap(item)
	_fit()


func rows() -> Array[Node]:
	return _column.get_children()


## As wide as the room between the screen's edge and the compass, at any window or HUD size.
func _fit() -> void:
	var factor := HUD_PREFS.hud_scale()
	var room := get_viewport().get_visible_rect().size.x * 0.5 - FieldHud.WIDE * 0.5 * factor - AT.x - GAP
	_column.scale = Vector2.ONE * factor
	_column.custom_minimum_size.x = clampf(room / factor, NARROWEST, WIDEST)
	# One widget scales itself with the HUD. Here the column already does.
	for item: Control in _column.get_children():
		item.scale = Vector2.ONE
		if item.size_flags_horizontal == Control.SIZE_SHRINK_BEGIN:
			item.custom_minimum_size.x = minf(_words_of(item) + 38.0, _column.custom_minimum_size.x)
	_column.size = Vector2.ZERO


## How wide the longest line of this widget is, when it need not go on below.
func _words_of(item: Control) -> float:
	var widest := 0.0
	for label: Label in item.find_children("*", "Label", true, false):
		widest = maxf(widest, label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x)
	return widest


## A long line goes on below instead of out under the compass.
func _wrap(item: Control) -> void:
	var labels := item.find_children("*", "Label", true, false)
	if item is Label:
		labels.append(item)
	for label: Label in labels:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
