extends CanvasLayer
## The screen of a Clan Terminal: a tag, a colour, and whether the base is the clan's or not.

signal confirmed(base: int, tag: String, colour: int)
signal released(base: int)
signal homed(base: int)

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Look := preload("res://scripts/world_gen/clan_base_mesh.gd")

const AMBER := Color("E2B02A")
const INK := Color("FFF4D6")
const DIM := Color("9AA7B8")
const PLATE := Color(0.045, 0.07, 0.10, 0.94)
const LONGEST := 5
const SHORTEST := 2
const DEFAULT_TAG := "CLAN"
## For a controller, which has no keys to type a tag with.
const READY_MADE: Array[String] = ["CLAN", "WOLF", "HAWK", "IRON", "DUSK", "NOVA", "RUST", "ONYX", "BOLT", "ECHO"]

## Says whether a base is where the player wakes up. tunnel_vaults.gd sets it.
var main_home: Callable
var base := -1
var colour := 0

var _player: CharacterBody3D
var _panel: PanelContainer
var _title: Label
var _note: Label
var _tag: LineEdit
var _go: Button
var _leave: Button
var _home: Button
var _swatches: Array[Button] = []
var _sure := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED


## Letters and digits only, in capitals, and "" if too few of them are left.
static func clean_tag(text: String) -> String:
	var kept := ""
	for letter in text.to_upper():
		if letter >= "A" and letter <= "Z" or letter >= "0" and letter <= "9":
			kept += letter
	kept = kept.left(LONGEST)
	return kept if kept.length() >= SHORTEST else ""


func setup(player: CharacterBody3D) -> void:
	_player = player


func _ready() -> void:
	name = "ClanTerminalUi"
	layer = 12
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -270
	_panel.offset_right = 270
	_panel.offset_top = -140
	_panel.offset_bottom = 140
	_panel.pivot_offset = Vector2(270, 140)
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.set_corner_radius_all(10)
	skin.border_width_left = 5
	skin.border_color = AMBER
	skin.set_content_margin_all(18)
	_panel.add_theme_stylebox_override("panel", skin)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_panel.add_child(column)
	_title = _label(column, 26, AMBER)
	_note = _label(column, 15, DIM)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var naming := _row(column)
	_label(naming, 18, INK).text = "Clan tag"
	_tag = LineEdit.new()
	_tag.max_length = LONGEST
	_tag.custom_minimum_size = Vector2(130, 0)
	_tag.text_submitted.connect(func(_words: String) -> void: confirm())
	naming.add_child(_tag)
	_button(naming, "Next Name", func() -> void: _tag.text = READY_MADE[(READY_MADE.find(_tag.text) + 1) % READY_MADE.size()])
	var painting := _row(column)
	_label(painting, 18, INK).text = "Colours"
	for i in Look.TINTS.size():
		var swatch := _button(painting, "", choose.bind(i))
		swatch.custom_minimum_size = Vector2(44, 34)
		_swatches.append(swatch)
	var ending := _row(column)
	_go = _button(ending, "", confirm)
	_leave = _button(ending, "", _let_go)
	_home = _button(ending, "", _make_home)
	_button(ending, "Close", close)
	_label(column, 13, DIM).text = "Esc closes the terminal"


func open_for(which: int, title: String, tag: String, tint: int, claimed: bool) -> void:
	base = which
	_title.text = title.to_upper()
	_note.text = "Your clan holds this base. Throw the breaker beside this terminal for full power." if claimed \
			else "Nobody holds this base. Claim it to raise your banner, unlock the breaker and wake up here."
	_tag.text = tag if tag != "" else DEFAULT_TAG
	_go.text = "Save" if claimed else "Claim Base"
	_leave.visible = claimed
	_leave.text = "Give Up Base"
	var main: bool = claimed and main_home.is_valid() and main_home.call(which)
	_home.visible = claimed and main_home.is_valid()
	_home.disabled = main
	_home.text = "Main Home" if main else "Make Main Home"
	_sure = false
	choose(tint)
	_was_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _player:
		_player.overlay_locked = true
	visible = true
	_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	_go.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	_tag.release_focus()
	if _player:
		_player.overlay_locked = false
	Input.mouse_mode = _was_mouse


func is_open() -> bool:
	return visible


## True while the keys go into the tag, so that an E in it does not close the screen.
func is_typing() -> bool:
	return visible and _tag.has_focus()


func type(words: String) -> void:
	_tag.text = words


func choose(tint: int) -> void:
	colour = clampi(tint, 0, Look.TINTS.size() - 1)
	for i in _swatches.size():
		for state: String in ["normal", "hover", "pressed", "focus"]:
			var skin := StyleBoxFlat.new()
			skin.bg_color = Look.TINTS[i]
			skin.set_corner_radius_all(6)
			skin.set_border_width_all(3 if i == colour or state == "focus" else 0)
			skin.border_color = INK if i == colour else AMBER
			_swatches[i].add_theme_stylebox_override(state, skin)


func confirm() -> void:
	var tag := clean_tag(_tag.text)
	if tag == "":
		_note.text = "A tag needs %d to %d letters or digits." % [SHORTEST, LONGEST]
		return
	close()
	confirmed.emit(base, tag, colour)


func _make_home() -> void:
	close()
	homed.emit(base)


## Asked twice, as the banner comes down for good.
func _let_go() -> void:
	if not _sure:
		_sure = true
		_leave.text = "Sure? Press Again"
		return
	close()
	released.emit(base)


func _process(_delta: float) -> void:
	if visible and (Boot.map_open or (_player and _player.dying)):
		close()


## Before the pause menu gets to hear of it.
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


static func _row(into: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	into.add_child(row)
	return row


static func _label(into: Control, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	into.add_child(label)
	return label


static func _button(into: Control, words: String, call: Callable) -> Button:
	var button := Button.new()
	button.text = words
	for state: Array in [["normal", 0.16], ["disabled", 0.06], ["hover", 0.3], ["pressed", 0.42], ["focus", 0.3]]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = Color(AMBER, state[1])
		skin.set_corner_radius_all(6)
		skin.set_border_width_all(2 if state[0] == "focus" else 0)
		skin.border_color = AMBER
		skin.content_margin_left = 14
		skin.content_margin_right = 14
		skin.content_margin_top = 6
		skin.content_margin_bottom = 6
		button.add_theme_stylebox_override(state[0], skin)
	button.pressed.connect(call)
	into.add_child(button)
	return button
