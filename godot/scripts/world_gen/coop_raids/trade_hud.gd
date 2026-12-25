extends CanvasLayer
## Direct Trade overlay: both offers, Ready and Confirm, or a satchel inspect.

signal ready_pressed
signal confirm_pressed
signal cancel_pressed
signal drop_pressed
signal offer_changed(kind: String, amount: int)

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const CASH := Color("3DDC97")
const SCRAP := Color("D4A054")
const DIM := Color("9AA7B8")
const PLATE := Color(0.045, 0.07, 0.10, 0.94)
const KINDS: Array[String] = ["cash", "scrap", "ammo", "medkit"]

var _panel: PanelContainer
var _title: Label
var _mine: Label
var _theirs: Label
var _status: Label
var _ready_btn: Button
var _confirm_btn: Button
var _cancel_btn: Button
var _drop_btn: Button
var _spins: Dictionary = {}
var _open := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _filling := false


func _ready() -> void:
	name = "TradeHud"
	add_to_group(&"pointer_panels")  # See world_hud.gd.
	layer = 12
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -280
	_panel.offset_right = 280
	_panel.offset_top = -210
	_panel.offset_bottom = 210
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.set_corner_radius_all(10)
	skin.border_width_left = 5
	skin.border_color = GOLD
	skin.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	_title = _label(column, 24, GOLD)
	_title.text = "DIRECT TRADE"
	_mine = _label(column, 15, INK)
	_theirs = _label(column, 15, CASH)
	for kind in KINDS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		column.add_child(row)
		_label(row, 16, SCRAP if kind == "scrap" else INK).text = kind.to_upper()
		var spin := SpinBox.new()
		spin.min_value = 0
		spin.max_value = 9999
		spin.step = 1
		spin.custom_minimum_size = Vector2(120, 28)
		spin.value_changed.connect(func(value: float) -> void: _offer(kind, int(value)))
		row.add_child(spin)
		_spins[kind] = spin
	_status = _label(column, 14, DIM)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	column.add_child(buttons)
	_ready_btn = _button(buttons, "READY", func() -> void: ready_pressed.emit())
	_confirm_btn = _button(buttons, "CONFIRM", func() -> void: confirm_pressed.emit())
	_drop_btn = _button(buttons, "DROP SATCHEL", func() -> void: drop_pressed.emit())
	_cancel_btn = _button(buttons, "CANCEL", func() -> void: cancel_pressed.emit())
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func open_trade(partner: String, mine: Dictionary, theirs: Dictionary, inspect := false) -> void:
	_open = true
	visible = true
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_title.text = "INSPECT SATCHEL" if inspect else "DIRECT TRADE"
	_drop_btn.visible = not inspect
	_fill_spins(mine, not inspect)
	refresh(partner, mine, theirs, false, false, false, false)


func refresh(partner: String, mine: Dictionary, theirs: Dictionary, my_ready: bool, their_ready: bool, my_confirm: bool, their_confirm: bool) -> void:
	_mine.text = "YOU    %s" % _line(mine)
	_theirs.text = "%s    %s" % [partner.to_upper(), _line(theirs)]
	_status.text = "READY  %s / %s     CONFIRM  %s / %s" % [
		"YES" if my_ready else "NO",
		"YES" if their_ready else "NO",
		"YES" if my_confirm else "NO",
		"YES" if their_confirm else "NO",
	]
	_confirm_btn.disabled = not (my_ready and their_ready)
	_fill_spins(mine, not my_ready)


func close_trade() -> void:
	_open = false
	visible = false
	Input.mouse_mode = _was_mouse


func ui_open() -> bool:
	return _open


func offer_line(bag: Dictionary) -> String:
	return _line(bag)


func _fill_spins(bag: Dictionary, editable: bool) -> void:
	_filling = true
	for kind in KINDS:
		var spin: SpinBox = _spins[kind]
		spin.editable = editable
		spin.value = int(bag.get(kind, 0))
	_filling = false


func _offer(kind: String, amount: int) -> void:
	if _filling:
		return
	offer_changed.emit(kind, amount)


func _line(bag: Dictionary) -> String:
	return "$ %d    SCRAP %d    AMMO %d    MEDKIT %d" % [
		int(bag.get("cash", 0)), int(bag.get("scrap", 0)), int(bag.get("ammo", 0)), int(bag.get("medkit", 0)),
	]


func _button(into: Node, words: String, tap: Callable) -> Button:
	var button := Button.new()
	button.text = words
	button.pressed.connect(tap)
	into.add_child(button)
	return button


func _label(into: Node, size: int, color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	HUD_PREFS.contrast_label(label)
	into.add_child(label)
	return label


func _apply_settings() -> void:
	if _panel:
		_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	HUD_PREFS.contrast_label(_title)
	HUD_PREFS.contrast_label(_mine)
	HUD_PREFS.contrast_label(_theirs)
	HUD_PREFS.contrast_label(_status)


func _process(_delta: float) -> void:
	if _open and Input.is_action_just_pressed("ui_cancel"):
		cancel_pressed.emit()
