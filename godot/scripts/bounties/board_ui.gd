extends CanvasLayer
## What a bounty board has, to be read and settled. It only opens at one, and it shuts by itself when
## whoever reads it walks off, is hurt or goes down. bounties.gd says what there is.

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const SIZE := Vector2(820.0, 600.0)

var buttons: Dictionary[String, Button] = {}  # By the id of the row.

var _owner: Node3D
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _panel: PanelContainer
var _title: Label
var _clock: Label
var _hint: Label
var _rows: VBoxContainer


func setup(bounties: Node3D) -> void:
	name = "BoardUi"
	layer = 12
	visible = false
	_owner = bounties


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
	_owner.player.overlay_locked = true
	_title.text = "Bounties  ·  %s" % place
	refresh()
	_focus("")


func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if is_instance_valid(_owner.player):
		_owner.player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func _process(_delta: float) -> void:
	if _open:
		var left := int(_owner.seconds_left())
		_clock.text = "New papers in %d:%02d" % [left / 60, left % 60]


func _input(event: InputEvent) -> void:
	if _open and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()


func refresh() -> void:
	if not _open:
		return
	var held := ""
	for id in buttons:
		if buttons[id].has_focus():
			held = id
	_hint.text = _owner.hint()
	buttons.clear()
	for old in _rows.get_children():
		_rows.remove_child(old)
		old.queue_free()
	for row: Dictionary in _owner.board_rows():
		_deal(row)
	if held != "":
		_focus(held)


func _focus(id: String) -> void:
	if buttons.has(id) and not buttons[id].disabled:
		buttons[id].grab_focus()
		return
	for each in buttons:
		if not buttons[each].disabled:
			buttons[each].grab_focus()
			return


## {id, label, detail, tint, button, can, main}
func _deal(row: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Glass.pane(Glass.CELL, 16, Vector2(18, 12)))
	_rows.add_child(card)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	card.add_child(line)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	line.add_child(words)
	words.add_child(Sheet.words(Glass.calm(row["label"]), 18, row["tint"]))
	for said: String in [row["detail"], row["pays"]]:
		var detail := Sheet.words(said, 14, Glass.SOFT if said != row["pays"] else Glass.INK, 500)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.add_child(detail)
	var id: String = row["id"]
	var button := Sheet.button(row["button"], func() -> void: _press(id))
	button.custom_minimum_size = Vector2(150.0, 42.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if row["can"] and row["main"]:
		Sheet.main(button, 21)
	button.disabled = not row["can"]
	line.add_child(button)
	buttons[id] = button


func _press(id: String) -> void:
	_owner.settle(id)
	refresh()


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
	_title = Sheet.words("", 26, Glass.INK, 700)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_clock = Sheet.words("", 16, Glass.SOFT, 600)
	top.add_child(_clock)
	var leave := Sheet.button("Close", close)
	leave.custom_minimum_size.y = 38.0
	top.add_child(leave)
	_hint = Sheet.words("", 15, Glass.SOFT, 500)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
