extends CanvasLayer
## A sheet with what was written on a note, or the journal: every mission this player has started,
## what is to be done now, and everything that they have found to read. It shuts by itself when
## whoever reads it is hurt or goes down. stories.gd says what there is.

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const NOTE := Vector2(620.0, 0.0)
const PICTURE := 300.0
const JOURNAL := Vector2(760.0, 560.0)

var showing := ""  # "note", "journal" or "".

var _owner: Node3D
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _title: Label
var _close: Button
var _scroll: ScrollContainer
var _rows: VBoxContainer


func setup(stories: Node3D) -> void:
	name = "StoryUi"
	layer = 12
	visible = false
	_owner = stories


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.024, 0.047, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	_panel = PanelContainer.new()
	add_child(_panel)
	Sheet.frost(_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 14)
	_panel.add_child(stack)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	stack.add_child(top)
	_title = Sheet.words("", 24, Glass.INK, 700)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_close = Sheet.button("Close", close)
	_close.custom_minimum_size = Vector2(96.0, 38.0)
	top.add_child(_close)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	stack.add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 10)
	_scroll.add_child(_rows)


func is_open() -> bool:
	return showing != ""


## [where it was, what it says, and the picture on its other side if there is one]
func read(note: Array) -> void:
	_begin("note", note[0])
	_show_picture(_rows, note)
	var words := Sheet.words(note[1], 18, Glass.INK, 500)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rows.add_child(words)
	_close.grab_focus()
	_place.call_deferred()


func open_journal() -> void:
	_begin("journal", "Journal")
	refresh()
	_close.grab_focus()
	_place.call_deferred()


## {title, line, done, follows, id, notes: [[where, words]]}
func refresh() -> void:
	if showing != "journal":
		return
	_empty()
	var rows: Array[Dictionary] = _owner.journal_rows()
	if rows.is_empty():
		_rows.add_child(Sheet.words("Nothing yet. Listen to the radio, and look at what people left behind", 17, Glass.SOFT, 500))
	for row in rows:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", Glass.pane(Glass.CELL, 16, Vector2(18, 14)))
		_rows.add_child(card)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 6)
		card.add_child(stack)
		var top := HBoxContainer.new()
		stack.add_child(top)
		var head := Sheet.words(row["title"], 20, Glass.INK, 700)
		head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(head)
		if row["done"]:
			top.add_child(Sheet.words("Done", 16, Glass.SOFT))
		else:
			var id: int = row["id"]
			var follow := Sheet.button("Hide from map" if row["follows"] else "Show on map", func() -> void:
				_owner.follow(id, not row["follows"])
				refresh.call_deferred())
			top.add_child(follow)
			_long(stack, row["line"], Color("8FE3C8"), 17)
		for note: Array in row["notes"]:
			stack.add_child(HSeparator.new())
			stack.add_child(Sheet.words(note[0], 15, Glass.SOFT))
			_show_picture(stack, note)
			_long(stack, note[1], Glass.INK, 16)


## Some notes are on the back of a picture.
func _show_picture(into: Control, note: Array) -> void:
	if note.size() < 3:
		return
	var print_ := TextureRect.new()
	print_.texture = load(note[2])
	print_.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	print_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	print_.custom_minimum_size.y = PICTURE
	into.add_child(print_)


func _long(into: Control, said: String, tint: Color, size: int) -> void:
	var words := Sheet.words(said, size, tint, 500)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	into.add_child(words)


func close() -> void:
	if showing == "":
		return
	showing = ""
	visible = false
	if is_instance_valid(_owner.player):
		_owner.player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _begin(what: String, title: String) -> void:
	if showing == "":
		_was_mouse = Input.mouse_mode
	showing = what
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_owner.player.overlay_locked = true
	_title.text = title
	_empty()


func _empty() -> void:
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()


## In the middle, and no taller than what is written.
func _place() -> void:
	if showing == "":
		return
	var view := get_viewport().get_visible_rect().size
	var wide := NOTE.x if showing == "note" else JOURNAL.x
	_panel.custom_minimum_size.x = wide
	_panel.size = Vector2(wide, 0)
	await get_tree().process_frame
	var tall := minf(_rows.get_combined_minimum_size().y + 104.0, minf(view.y * 0.8, 640.0))
	if showing == "journal":
		tall = minf(JOURNAL.y, view.y * 0.85)
	_panel.size = Vector2(wide, tall)
	_panel.pivot_offset = _panel.size * 0.5
	_panel.position = (view - _panel.size) * 0.5
	_panel.scale = Vector2.ONE * minf(HUD_PREFS.hud_scale(), view.x * 0.94 / wide)


## There is nothing to move to between long notes, so the stick moves the page.
func _process(delta: float) -> void:
	if showing == "":
		return
	var push := Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	if absf(push) < 0.25:
		push = Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)
	if absf(push) >= 0.25:
		_scroll.scroll_vertical += roundi(push * 900.0 * delta)


func _input(event: InputEvent) -> void:
	if showing != "" and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		Controller.consume_gameplay_button(event)
		close()
		get_viewport().set_input_as_handled()
