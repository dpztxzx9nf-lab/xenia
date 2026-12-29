extends CanvasLayer
## The screen of a base Power Upgrade Panel: spend Scrap on solar, wind and battery tiers.

signal bought(base: int, kind: StringName)

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const PadFocus := preload("res://scripts/hud/pad_focus.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const AMBER := UiKit.AMBER
const INK := UiKit.INK
const DIM := UiKit.MUTED
const GREEN := UiKit.GOOD

var base := -1

var _player: CharacterBody3D
var _host: Node
var _panel: PanelContainer
var _title: Label
var _note: Label
var _scrap: Label
var _rows: Dictionary = {}
var _was_mouse := Input.MOUSE_MODE_CAPTURED


func setup(player: CharacterBody3D, host: Node) -> void:
	_player = player
	_host = host


func _ready() -> void:
	name = "CleanPowerPanel"
	layer = 12
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(UiKit.NIGHT, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -300
	_panel.offset_right = 300
	_panel.offset_top = -190
	_panel.offset_bottom = 190
	_panel.pivot_offset = Vector2(300, 190)
	_panel.add_theme_stylebox_override("panel", UiKit.plate())
	add_child(_panel)
	PadFocus.new().attach(_panel, close)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	_title = _label(column, 24, AMBER)
	_note = _label(column, 14, DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scrap = _label(column, 16, GREEN)
	for kind: StringName in [&"solar", &"wind", &"battery"]:
		_rows[kind] = _upgrade_row(column, kind)
	var ending := HBoxContainer.new()
	ending.add_theme_constant_override("separation", 10)
	column.add_child(ending)
	_button(ending, "Close", close)
	_label(column, 13, DIM).text = "Esc closes the panel"


func open_for(which: int) -> void:
	base = which
	_refresh()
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


func is_open() -> bool:
	return visible


func refresh() -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	if _host == null or base < 0:
		return
	_title.text = String(_host.clan.bases[base]["name"]).to_upper()
	_note.text = "Spend Scrap to raise rooftop solar, a spinning wind mast and a battery bank. Quiet Power keeps the stash, bench and lamps alive after dark without the gas generator."
	_scrap.text = "SCRAP  %d     BATTERY  %d%%     %s" % [_host.scrap(), roundi(_host.charge_of(base) * 100.0), _host.mode_words(base)]
	for kind: StringName in _rows:
		var row: Dictionary = _rows[kind]
		var tier: int = _host.tier_of(base, kind)
		var cost: int = _host.cost_of(kind, tier)
		(row["label"] as Label).text = "%s   TIER %d / 3" % [_host.title_of(kind), tier]
		var buy := row["buy"] as Button
		if tier >= 3:
			buy.text = "Fitted"
			buy.disabled = true
		else:
			buy.text = "Install  %d Scrap" % cost
			buy.disabled = _host.scrap() < cost


func _buy(kind: StringName) -> void:
	if _host and _host.buy(base, kind):
		bought.emit(base, kind)
		_refresh()


func _process(_delta: float) -> void:
	if visible and (Boot.map_open or (_player and (_player.dying or _player.in_match))):
		close()
	elif visible:
		_refresh()


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _upgrade_row(into: Control, kind: StringName) -> Dictionary:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	into.add_child(line)
	var label := _label(line, 16, INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var buy := _button(line, "", _buy.bind(kind))
	return {"label": label, "buy": buy}


static func _label(into: Control, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	into.add_child(label)
	return label


static func _button(into: Control, words: String, call: Callable) -> Button:
	var button := Button.new()
	button.text = words
	button.pressed.connect(call)
	into.add_child(button)
	return button
