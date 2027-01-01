extends PanelContainer
## The parts that fit one place, as a grid of pictures, with a line on the one being looked at
## under them. Like part_slots.gd it knows nothing of guns.

signal picked(part: String)
## The pointer or the focus is on this part, or on none of them ("").
signal looked(part: String)
signal turned(position: int)

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Slots := preload("res://scripts/part_slots.gd")

const COLUMNS := 3
const CARD := Vector2(108.0, 92.0)

var _title: Label
var _turns: HBoxContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _empty: Label
var _name: Label
var _about: Label
var _said := {}
var _fitted := ""


func _init() -> void:
	name = "Shelf"
	visible = false


func _ready() -> void:
	add_theme_stylebox_override("panel", UiKit.box(Color(UiKit.PLATE, 0.94), UiKit.LINE, 1, 10, Vector2(14, 12)))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var top := HBoxContainer.new()
	top.custom_minimum_size.y = 30
	column.add_child(top)
	_title = _words(14, UiKit.AMBER)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_turns = HBoxContainer.new()
	_turns.add_theme_constant_override("separation", 6)
	top.add_child(_turns)
	_empty = _words(14, UiKit.MUTED)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_empty)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_grid = GridContainer.new()
	_grid.name = "Cards"
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 7)
	_grid.add_theme_constant_override("v_separation", 7)
	_scroll.add_child(_grid)
	_name = _words(15, UiKit.INK)
	column.add_child(_name)
	_about = _words(13, UiKit.MUTED)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size.y = 54
	_about.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	column.add_child(_about)


## `parts` are rows of {"id", "label", "about", "picture", "count"}. `turns` is how many places
## along the thing this part can stand in, and `turn` is the one it stands in.
func deal(title: String, parts: Array, fitted: String, note := "", turns := 1, turn := 0) -> void:
	var held := get_viewport().gui_get_focus_owner()
	var was := String(held.name) if held and is_ancestor_of(held) else ""
	var inside := was != ""
	for box: Node in [_grid, _turns]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	_title.text = title
	_empty.text = note
	_empty.visible = note != ""
	_said.clear()
	_fitted = fitted
	if turns > 1:
		for i in turns:
			var pick := Button.new()
			pick.name = "Turn%d" % i
			pick.text = str(i + 1)
			pick.custom_minimum_size = Vector2(36, 28)
			pick.tooltip_text = "Place %d on the rail" % (i + 1)
			pick.pressed.connect(func() -> void: turned.emit(i))
			UiKit.choose(pick, i == turn)
			_turns.add_child(pick)
	for part: Dictionary in parts:
		_grid.add_child(_card(part, String(part["id"]) == fitted))
	tell("")
	visible = true
	_reveal.call_deferred()
	if inside:
		var again := find_child(was, true, false) as Button
		if again == null and _grid.get_child_count() > 0:
			again = _grid.get_child(0)
		if again:
			again.grab_focus()


## Looked up when it runs, as the cards may have been changed again by then.
func _reveal() -> void:
	var on := card(_fitted)
	if on:
		_scroll.ensure_control_visible(on)


func card(part: String) -> Button:
	return _grid.get_node_or_null(part) as Button


func cards() -> Array[Button]:
	var made: Array[Button] = []
	made.assign(_grid.get_children())
	return made


func turns() -> Array[Button]:
	var made: Array[Button] = []
	made.assign(_turns.get_children())
	return made


## What is said of a part while it is looked at, or of the one that is fitted.
func tell(part: String) -> void:
	var said: Array = _said.get(part, _said.get(_fitted, ["", ""]))
	_name.text = said[0]
	_about.text = said[1]


func _card(part: Dictionary, on: bool) -> Button:
	var id := String(part["id"])
	var made := Button.new()
	made.name = id
	made.custom_minimum_size = CARD
	made.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	UiKit.choose(made, on)
	if not on:
		made.add_theme_stylebox_override("normal", UiKit.box(UiKit.WELL, UiKit.LINE, 1))
	var shown := TextureRect.new()
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shown.texture = part.get("picture")
	shown.position = Vector2(8, 8)
	shown.size = Vector2(CARD.x - 16, 54)
	made.add_child(shown)
	if shown.texture == null:
		Slots.words_on(made, "—", 24, UiKit.FAINT, Rect2(8, 8, CARD.x - 16, 54), HORIZONTAL_ALIGNMENT_CENTER)
	if int(part.get("count", 0)) > 0:
		Slots.words_on(made, "×%d" % int(part["count"]), 12, UiKit.GOOD, Rect2(CARD.x - 40, 4, 34, 16), HORIZONTAL_ALIGNMENT_RIGHT)
	Slots.words_on(made, String(part["label"]), 12, UiKit.INK, Rect2(5, CARD.y - 24, CARD.x - 10, 18), HORIZONTAL_ALIGNMENT_CENTER)
	_said[id] = [String(part["label"]), String(part["about"])]
	made.pressed.connect(func() -> void: picked.emit(id))
	for begun: Signal in [made.mouse_entered, made.focus_entered]:
		begun.connect(_look.bind(id))
	made.mouse_exited.connect(_look.bind(""))
	made.focus_exited.connect(_look.bind(""))
	return made


func _look(part: String) -> void:
	if is_inside_tree():
		tell(part)
		looked.emit(part)


func _words(size: int, tint: Color) -> Label:
	var made := Label.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_override("font", UiKit.font(650))
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	return made
