extends CanvasLayer
## The screen of a base Power Upgrade Panel: spend Scrap on solar, wind and battery tiers.

signal bought(base: int, kind: StringName)

const PadFocus := preload("res://scripts/hud/pad_focus.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const Glass := preload("res://scripts/hud/glass.gd")
const Sheet := preload("res://scripts/hud/sheet.gd")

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
	dim.color = Color(0.03, 0.024, 0.047, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -300
	_panel.offset_right = 300
	_panel.offset_top = -190
	_panel.offset_bottom = 190
	_panel.pivot_offset = Vector2(300, 190)
	add_child(_panel)
	Sheet.frost(_panel)
	PadFocus.new().attach(_panel, close)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_panel.add_child(column)
	_title = _label(column, 26, Glass.INK)
	_note = _label(column, 15, Glass.SOFT)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scrap = _label(column, 16, Glass.INK)
	for kind: StringName in [&"solar", &"wind", &"battery"]:
		_rows[kind] = _upgrade_row(column, kind)
	var ending := HBoxContainer.new()
	ending.add_theme_constant_override("separation", 10)
	column.add_child(ending)
	_button(ending, "Close", close)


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
	_title.text = String(_host.clan.bases[base]["name"])
	_note.text = "Quiet power for the stash, the bench and the lamps after dark, without the generator."
	_scrap.text = "%d scrap   ·   Battery %d%%   ·   %s" % [_host.scrap(), roundi(_host.charge_of(base) * 100.0), Glass.calm(_host.mode_words(base))]
	for kind: StringName in _rows:
		var row: Dictionary = _rows[kind]
		var tier: int = _host.tier_of(base, kind)
		var cost: int = _host.cost_of(kind, tier)
		(row["label"] as Label).text = "%s   ·   %d of 3" % [_host.title_of(kind), tier]
		var buy := row["buy"] as Button
		if tier >= 3:
			buy.text = "Fitted"
			buy.disabled = true
		else:
			buy.text = "Install   %d scrap" % cost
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
	var label := _label(line, 16, Glass.INK)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var buy := _button(line, "", _buy.bind(kind))
	return {"label": label, "buy": buy}


static func _label(into: Control, size: int, tint: Color) -> Label:
	var label := Sheet.words("", size, tint, 700 if size > 20 else 500)
	into.add_child(label)
	return label


static func _button(into: Control, words: String, call: Callable) -> Button:
	var button := Sheet.button(words, call)
	into.add_child(button)
	return button
