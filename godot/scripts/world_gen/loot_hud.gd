extends CanvasLayer
## What the loot crates say on the screen: the key to press at a crate or a weapon, and a
## short stack of notes for what was just picked up.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const PLATE := Color(0.045, 0.07, 0.10, 0.80)
## Under the crosshair, and under the crate itself for someone standing at it.
const OFFER_AT := 214.0
const HOLD := 2.6
const MOST := 3

var _offer: PanelContainer
var _key: Label
var _words: Label
var _detail: Label
var _hold_bar: ColorRect
var _hold_fill: ColorRect
var _notes: VBoxContainer
var _place: Control
var _offer_skin: StyleBoxFlat


func _init() -> void:
	name = "LootHud"
	layer = 7
	_place = _anchor(Control.PRESET_CENTER)
	_offer = _plate(GOLD)
	_offer_skin = _offer.get_theme_stylebox("panel") as StyleBoxFlat
	_offer.visible = false
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 2)
	_offer.add_child(stack)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	stack.add_child(line)
	_key = _label(line, 22, GOLD)
	_words = _label(line, 22, INK)
	_detail = _label(stack, 15, Color("B4BDC8"))
	_detail.visible = false
	_hold_bar = ColorRect.new()
	_hold_bar.color = Color(1, 1, 1, 0.16)
	_hold_bar.custom_minimum_size = Vector2(220, 8)
	_hold_bar.visible = false
	_hold_fill = ColorRect.new()
	_hold_fill.color = GOLD
	_hold_fill.size = Vector2(0, 8)
	_hold_bar.add_child(_hold_fill)
	stack.add_child(_hold_bar)
	_place.add_child(_offer)
	_centre(_offer, OFFER_AT)
	_notes = VBoxContainer.new()
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.alignment = BoxContainer.ALIGNMENT_END
	_notes.add_theme_constant_override("separation", 6)
	var low := _anchor(Control.PRESET_CENTER_BOTTOM)
	low.add_child(_notes)
	_notes.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notes.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notes.position = Vector2(0, -120)


func _ready() -> void:
	_apply_settings()
	Settings.changed.connect(_apply_settings)


## There are dozens of these, one for each kind of thing with a prompt. Only those that are
## saying something are awake.
func _process(_delta: float) -> void:
	visible = not Boot.map_open
	if not _offer.visible and _notes.get_child_count() == 0:
		set_process(false)


func _wake() -> void:
	visible = not Boot.map_open
	set_process(true)


## "" for the key puts the prompt away. `detail` is the rarity stat line on a pickup card.
func offer(key: String, words: String, tint := GOLD, detail := "") -> void:
	if key != "":
		_wake()
	_offer.visible = key != ""
	if key == "":
		_detail.visible = false
		_hold_bar.visible = false
		return
	_key.text = "[%s]" % key
	_words.text = words
	_tint(_key, tint)
	_tint(_words, tint if detail != "" else INK)
	if _offer_skin and _offer_skin.border_color != tint:
		_offer_skin.border_color = tint
	_detail.text = detail
	_detail.visible = detail != ""
	_tint(_detail, tint)
	if _hold_bar:
		_hold_bar.visible = false


## Setting a theme colour lays the label out again, even when it is the one it has.
static func _tint(label: Label, tint: Color) -> void:
	if label.get_theme_color("font_color") != tint:
		label.add_theme_color_override("font_color", tint)


## A hold-to-work bar under the prompt, from 0 to 1. Negative hides it.
func progress(share: float) -> void:
	if _hold_bar == null:
		return
	_hold_bar.visible = share >= 0.0 and _offer.visible
	_hold_fill.size = Vector2(220.0 * clampf(share, 0.0, 1.0), 8.0)
	if share >= 0.0:
		_wake()


func offered() -> String:
	return "%s %s" % [_key.text, _words.text] if _offer.visible else ""


func offered_detail() -> String:
	return _detail.text if _offer.visible and _detail.visible else ""


func toast(words: String, tint: Color) -> void:
	while _notes.get_child_count() >= MOST:
		var oldest := _notes.get_child(0)
		_notes.remove_child(oldest)
		oldest.queue_free()
	var note := _plate(tint)
	note.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var label := _label(note, 24, INK)
	label.text = words
	HUD_PREFS.contrast_label(label)
	_notes.add_child(note)
	_wake()
	note.modulate.a = 0.0
	var fade := note.create_tween()
	fade.tween_property(note, "modulate:a", 1.0, 0.12)
	fade.tween_interval(HOLD)
	fade.tween_property(note, "modulate:a", 0.0, 0.35)
	fade.tween_callback(note.queue_free)


## What the notes say now, oldest first.
func toasts() -> PackedStringArray:
	var said := PackedStringArray()
	for note in _notes.get_children():
		if not note.is_queued_for_deletion():
			said.append((note.get_child(0) as Label).text)
	return said


func _anchor(preset: Control.LayoutPreset) -> Control:
	var group := Control.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.set_anchors_preset(preset)
	add_child(group)
	return group


func _centre(what: Control, down: float) -> void:
	what.grow_horizontal = Control.GROW_DIRECTION_BOTH
	what.position = Vector2(0, down)


## A dark plate with a bar of colour down its left side.
static func _plate(tint: Color) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.set_corner_radius_all(8)
	skin.border_width_left = 5
	skin.border_color = tint
	skin.content_margin_left = 18
	skin.content_margin_right = 16
	skin.content_margin_top = 5
	skin.content_margin_bottom = 6
	plate.add_theme_stylebox_override("panel", skin)
	return plate


static func _label(into: Control, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	into.add_child(label)
	return label


func _apply_settings() -> void:
	for group: Control in [_place, _notes.get_parent()]:
		group.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	for label: Label in [_key, _words, _detail]:
		HUD_PREFS.contrast_label(label)
