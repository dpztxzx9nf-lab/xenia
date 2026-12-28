extends CanvasLayer
## The one place on the screen where the world asks for a key and says what was just picked up.
##
## Every system keeps a voice of its own (world_gen/loot_hud.gd) and speaks through that. This
## layer shows what the voices say: at most two prompts under the crosshair, the older one first,
## and one short stack of notes. It is made by the first voice of a world and goes with it.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := UiKit.INK
const GOLD := UiKit.AMBER
const PLATE := Color(UiKit.PLATE, 0.80)
## Under the crosshair, and under the thing itself for someone standing at it.
const OFFER_AT := 214.0
const ROWS := 2
const NOTES := 4
const NOTES_AT := -120.0  # Their foot, from the bottom of the screen.
const NOTE_GAP := 6
const ROOM := 8.0  # Between the prompts and the notes.
const HURRY := 2.0  # How much sooner a note goes while others wait for its place.
const FADE_IN := 0.12
const HOLD := 2.6
const FADE_OUT := 0.35
const BAR := Vector2(220, 8)
## The world joins this, so that its prompts hang under it and hide with the rest of its HUD.
const HOST := &"prompt_host"
const META := &"interact_prompt"

var _voices: Array[Node] = []  # Those asking for the key now, in the order they began.
var _rows: Array[Dictionary] = []
var _place: Control
var _low: Control
var _column: VBoxContainer
var _crowded := false  # Some notes wait.
var _notes: VBoxContainer


## The layer that the voice `who` speaks through.
static func of(who: Node) -> CanvasLayer:
	var host := who
	while host.get_parent() and host.get_parent() != who.get_tree().root and not host.is_in_group(HOST):
		host = host.get_parent()
	if host.has_meta(META):
		return host.get_meta(META)
	var made := new()
	host.set_meta(META, made)
	host.add_child.call_deferred(made)  # The host may still be setting up its children.
	return made


func _init() -> void:
	name = "InteractPrompt"
	layer = 7
	process_priority = 100  # After everyone has said what they want this frame.
	_place = _anchor(Control.PRESET_CENTER)
	var column := VBoxContainer.new()
	_column = column
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	column.position = Vector2(0, OFFER_AT)
	_place.add_child(column)
	for i in ROWS:
		_rows.append(_make_row(column))
	_low = _anchor(Control.PRESET_CENTER_BOTTOM)
	_notes = VBoxContainer.new()
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.alignment = BoxContainer.ALIGNMENT_END
	_notes.add_theme_constant_override("separation", NOTE_GAP)
	_notes.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notes.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notes.position = Vector2(0, NOTES_AT)
	_low.add_child(_notes)


func _ready() -> void:
	_apply_settings()
	Settings.changed.connect(_apply_settings)


## Asleep while nobody has anything to say.
func _process(delta: float) -> void:
	visible = not Boot.map_open
	for i in ROWS:
		_fill(_rows[i], _voices[i] if i < _voices.size() else null)
	_make_room()
	for note: Control in _notes.get_children():
		if not note.visible:
			continue
		var age: float = note.get_meta(&"age") + delta * (HURRY if _crowded else 1.0)
		note.set_meta(&"age", age)
		note.modulate.a = minf(age / FADE_IN, 1.0) * clampf((FADE_IN + HOLD + FADE_OUT - age) / FADE_OUT, 0.0, 1.0)
		if age >= FADE_IN + HOLD + FADE_OUT:
			_notes.remove_child(note)
			note.queue_free()
	if _voices.is_empty() and _notes.get_child_count() == 0:
		set_process(false)


## The notes grow up towards the prompts. What has no room below those waits its turn, and the
## prompts move up when not even one note has.
func _make_room() -> void:
	var cards := _notes.get_children()
	var free := INF
	_column.position.y = OFFER_AT
	if not cards.is_empty() and _rows.any(func(row: Dictionary) -> bool: return row["card"].visible):
		var scale_now := _low.scale.y
		free = (_low.global_position.y - _place.global_position.y) / scale_now + NOTES_AT - OFFER_AT - _column.get_combined_minimum_size().y - ROOM
		var least: float = cards[0].get_combined_minimum_size().y
		if free < least:
			_column.position.y -= least - free
			free = least
	_crowded = false
	for card: Control in cards:
		free -= card.get_combined_minimum_size().y
		card.visible = not _crowded and free >= 0.0 or card == cards[0]
		_crowded = _crowded or not card.visible
		free -= NOTE_GAP


## `voice` began, changed or ended its prompt.
func heed(voice: Node) -> void:
	if voice.asking() and voice not in _voices:
		_voices.append(voice)
	elif not voice.asking():
		_voices.erase(voice)
	set_process(true)


## Somebody other than `voice` has this key in a prompt.
func wants(button: String, voice: Node) -> bool:
	return _voices.any(func(each: Node) -> bool: return each != voice and each.key == button)


func note(voice: Node, words: String, tint: Color) -> void:
	while _notes.get_child_count() >= NOTES:
		var oldest := _notes.get_child(0)
		_notes.remove_child(oldest)
		oldest.queue_free()
	var card := plate(tint)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.modulate.a = 0.0
	card.set_meta(&"age", 0.0)
	card.set_meta(&"voice", voice.get_instance_id())
	var words_label := label(card, 24, INK)
	words_label.text = words
	HUD_PREFS.contrast_label(words_label)
	_notes.add_child(card)
	set_process(true)


## What this voice's notes say now, oldest first.
func notes_of(voice: Node) -> PackedStringArray:
	var said := PackedStringArray()
	for card in _notes.get_children():
		if card.get_meta(&"voice") == voice.get_instance_id():
			said.append((card.get_child(0) as Label).text)
	return said


## The prompts on the screen, top to bottom.
func shown() -> PackedStringArray:
	var said := PackedStringArray()
	for voice in _voices.slice(0, ROWS):
		said.append(voice.offered())
	return said


func _fill(row: Dictionary, voice: Node) -> void:
	var card: PanelContainer = row["card"]
	card.visible = voice != null
	if voice == null:
		return
	var tint: Color = voice.tint
	_say(row["key"], "[%s]" % voice.key if voice.key != "" else "", tint)
	_say(row["words"], voice.words, tint if voice.detail != "" else INK)
	_say(row["detail"], voice.detail, tint)
	if (row["skin"] as StyleBoxFlat).border_color != tint:
		(row["skin"] as StyleBoxFlat).border_color = tint
	(row["bar"] as Control).visible = voice.share >= 0.0
	(row["fill"] as Control).size = Vector2(BAR.x * clampf(voice.share, 0.0, 1.0), BAR.y)


## Setting a theme colour lays the label out again, even when it is the one it has.
static func _say(into: Label, words: String, tint: Color) -> void:
	into.visible = words != ""
	into.text = words
	if into.get_theme_color("font_color") != tint:
		into.add_theme_color_override("font_color", tint)


static func _make_row(column: Control) -> Dictionary:
	var card := plate(GOLD)
	card.visible = false
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(card)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 2)
	card.add_child(stack)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 10)
	stack.add_child(line)
	var row := {"card": card, "skin": card.get_theme_stylebox("panel"), "key": label(line, 22, GOLD), "words": label(line, 22, INK), "detail": label(stack, 15, INK)}
	var bar := ColorRect.new()
	bar.color = Color(1, 1, 1, 0.16)
	bar.custom_minimum_size = BAR
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.visible = false
	var fill := ColorRect.new()
	fill.color = GOLD
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(fill)
	stack.add_child(bar)
	row["bar"] = bar
	row["fill"] = fill
	return row


func _anchor(preset: Control.LayoutPreset) -> Control:
	var group := Control.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.set_anchors_preset(preset)
	add_child(group)
	return group


## A dark plate with a bar of colour down its left side.
static func plate(tint: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := StyleBoxFlat.new()
	skin.bg_color = PLATE
	skin.set_corner_radius_all(8)
	skin.border_width_left = 5
	skin.border_color = tint
	skin.content_margin_left = 18
	skin.content_margin_right = 16
	skin.content_margin_top = 5
	skin.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", skin)
	return card


static func label(into: Control, size: int, tint: Color) -> Label:
	var made := Label.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	into.add_child(made)
	return made


func _apply_settings() -> void:
	for group: Control in [_place, _low]:
		group.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	for row in _rows:
		for what: String in ["key", "words", "detail"]:
			HUD_PREFS.contrast_label(row[what])
