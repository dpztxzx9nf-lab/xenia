extends CanvasLayer
## The one place on the screen where the world asks for a key and says what was just picked up.
##
## Every system keeps a voice of its own (world_gen/loot_hud.gd) and speaks through that. This
## layer shows what the voices say: at most two prompts under the crosshair, the older one first,
## and one short stack of notes. It is made by the first voice of a world and goes with it.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Rarity := preload("res://scripts/world_gen/loot_rarity.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Waypoint := preload("res://scripts/supply_run_view.gd").Waypoint

const INK := Glass.INK
const GOLD := UiKit.AMBER
## Under the crosshair, and under the thing itself for someone standing at it.
const OFFER_AT := 214.0
const ROWS := 2
const NOTES := 4
const NOTES_AT := -92.0  # Their foot, from the bottom of the screen.
const NOTE_GAP := 6
const ROOM := 8.0  # Between the prompts and the notes.
const HURRY := 2.0  # How much sooner a note goes while others wait for its place.
const READS_AT := 0.80  # How bright small words are at least.
const FADE_IN := 0.12
const HOLD := 2.6
const FADE_OUT := 0.35
const BAR := Vector2(220, 5)
const PART := Vector2(38, 26)
const FIND := Vector2(330, 0)  # How wide the card of a found weapon is. It is as tall as its lines.
const FIND_AT := Vector2(-560, 24)  # From the middle of the screen, beside the player.
const TIERS := "COMMON|UNCOMMON|RARE|EPIC|LEGENDARY"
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
var _find := Control.new()
var _found: Array = []  # The weapon on the card, and what it is held against.
var _find_key := ""
var _gains := RegEx.create_from_string("^\\+(\\d+) ([^%+·]+)$")
var _tiers := RegEx.create_from_string("\\[(" + TIERS + ")\\]")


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
	_find.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_find.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_find.position = FIND_AT
	_find.visible = false
	_find.draw.connect(_draw_find)
	_place.add_child(_find)
	_low = _anchor(Control.PRESET_CENTER_BOTTOM)
	_notes = VBoxContainer.new()
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.alignment = BoxContainer.ALIGNMENT_END
	_notes.add_theme_constant_override("separation", NOTE_GAP)
	_notes.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notes.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notes.position = Vector2(0, NOTES_AT)
	_low.add_child(_notes)
	# An arrow at the foot of the screen goes above them.
	_notes.set_meta(Waypoint.HUD_BLOCK, func() -> Rect2: return _notes.get_global_rect() if _notes.get_child_count() > 0 else Rect2())
	_notes.add_to_group(Waypoint.HUD_BLOCK)


func _ready() -> void:
	_apply_settings()
	Settings.changed.connect(_apply_settings)


## Asleep while nobody has anything to say.
func _process(delta: float) -> void:
	visible = not Boot.map_open
	var gun: Node = null
	for i in ROWS:
		var voice: Node = _voices[i] if i < _voices.size() else null
		if voice and gun == null and voice.gun.size() >= 2:
			gun = voice
			voice = null
		_fill(_rows[i], voice)
	_show_find(gun)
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


## How far down the screen is free above everything this layer shows now. Subtitles stay above it.
func top() -> float:
	var free := INF
	if not visible:
		return free
	if _rows.any(func(row: Dictionary) -> bool: return row["card"].visible):
		free = _column.global_position.y
	for card: Control in _notes.get_children():
		if card.visible:
			free = minf(free, card.global_position.y)
	return free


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


## More of the same thing adds up in the note that is already there.
func note(voice: Node, words: String, tint: Color) -> void:
	var gain := _gains.search(words)
	if gain:
		for card: Control in _notes.get_children():
			var told: Label = card.get_child(0)
			var before := _gains.search(String(told.get_meta(&"said")))
			if before and before.get_string(2) == gain.get_string(2) and card.get_meta(&"voice") == voice.get_instance_id():
				var sum := "+%d %s" % [int(before.get_string(1)) + int(gain.get_string(1)), gain.get_string(2)]
				told.set_meta(&"said", sum)
				told.text = _plain(sum)
				card.set_meta(&"age", minf(card.get_meta(&"age"), FADE_IN))
				return
	while _notes.get_child_count() >= NOTES:
		var oldest := _notes.get_child(0)
		_notes.remove_child(oldest)
		oldest.queue_free()
	var card := plate(tint)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.modulate.a = 0.0
	card.set_meta(&"age", 0.0)
	card.set_meta(&"voice", voice.get_instance_id())
	var words_label := label(card, 18, INK)
	words_label.add_theme_font_override("font", Glass.font(600))
	words_label.text = words
	words_label.set_meta(&"said", words)
	words_label.text = _plain(words)
	HUD_PREFS.contrast_label(words_label)
	_notes.add_child(card)
	set_process(true)


## What this voice's notes say now, oldest first.
func notes_of(voice: Node) -> PackedStringArray:
	var said := PackedStringArray()
	for card in _notes.get_children():
		if card.get_meta(&"voice") == voice.get_instance_id():
			said.append(String(card.get_child(0).get_meta(&"said")))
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
	var cap: PanelContainer = row["cap"]
	var key: String = voice.key
	var words: String = voice.words
	if key == "":
		# A line that starts with the key looks like any other prompt.
		var host := voice.get_parent()
		var use: String = host._key_name() if host and host.has_method("_key_name") else ""
		if use != "" and words.begins_with(use + "  "):
			key = use
			words = words.substr(use.length()).strip_edges()
	cap.visible = key != ""
	_say(row["key"], key, Glass.DARK)
	_say(row["words"], _plain(words), INK)
	_say(row["detail"], _plain(voice.detail), _pale(tint) if voice.detail != "" else INK)
	(row["bar"] as Control).visible = voice.share >= 0.0
	(row["fill"] as Control).size = Vector2(BAR.x * clampf(voice.share, 0.0, 1.0), BAR.y)


## As anyone would write it, and without brackets round what is no key.
func _plain(words: String) -> String:
	for hit in _tiers.search_all(words):
		words = words.replace(hit.get_string(), hit.get_string(1).capitalize())
	return Glass.calm(words)


## The colour it was given, but light enough for small words on glass with grass or snow behind it.
static func _pale(tint: Color) -> Color:
	var lit := tint.get_luminance()
	return tint if lit >= READS_AT else Color(tint.lerp(Color.WHITE, (READS_AT - lit) / (1.0 - lit)), tint.a)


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
	var cap := PanelContainer.new()
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cap.add_theme_stylebox_override("panel", Glass.pane(Color(1, 1, 1, 0.94), 6, Vector2(8, 1)))
	line.add_child(cap)
	var row := {"card": card, "cap": cap, "key": label(cap, 16, Glass.DARK), "words": label(line, 19, INK), "detail": label(stack, 15, INK)}
	row["key"].add_theme_font_override("font", Glass.font(700))
	row["words"].add_theme_font_override("font", Glass.font(600))
	var bar := ColorRect.new()
	bar.color = Color(1, 1, 1, 0.26)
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


## Dark glass behind words. The colour is for the owner of the words to use.
static func plate(_tint: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", Glass.pane(Glass.PANE, 20, Vector2(18, 8)))
	return card


# A weapon that was found

func _show_find(voice: Node) -> void:
	_find.visible = voice != null
	if voice == null:
		return
	var player: Variant = get_parent().get("player") if get_parent() else null
	var held := String(player.weapon) if is_instance_valid(player) else ""
	# One that is in the pack already is measured against that one, and no better one is only good for its rounds.
	var owns: bool = held != "" and voice.gun[0] in player.owned_weapons and not Weapons.is_melee(voice.gun[0])
	if owns:
		held = voice.gun[0]
	var now := [voice.gun[0], voice.gun[1], held, player.loot_rarity_of(held) if held != "" and player.has_method("loot_rarity_of") else 0, owns, voice.gun[2] if voice.gun.size() > 2 else [], ""]
	var carry: Variant = player.get("carry") if is_instance_valid(player) else null
	if carry and not carry.can_take(voice.gun[0]):
		now[6] = "Too heavy. You can lift %s lb more" % Carry.said(maxf(0.0, carry.left()))
	if now != _found or voice.key != _find_key:
		_found = now
		_find_key = voice.key
		_find.queue_redraw()


## Its name and rarity, its picture, whether it is better than what is in hand, and the key.
func _draw_find() -> void:
	if _found.is_empty():
		return
	var verdict := Glass.verdict(_found[0], _found[1], _found[2], _found[3])
	if _found[6] != "":
		verdict = [-1, _found[6]]
	var said: String = verdict[1]
	var tall := 142.0 if said != "" else 110.0
	Glass.fill(_find, Rect2(0, 0, FIND.x, tall), Glass.PANE, 22.0)
	var colour := Rarity.color_of(_found[1])
	Glass.shine(_find, Rect2(0, 0, FIND.x, tall), Color(colour, 0.55), 22.0, Vector2.RIGHT, 0.0)
	Glass.halo(_find, Rect2(FIND.x - 170.0, -4, 170, 90), Color(colour, 0.35))
	Glass.write(_find, Vector2(20, 38), Glass.title(_found[0]), 25, INK, 0.0, 700)
	var beside := 28.0 + Glass.write(_find, Vector2(20, 61), Rarity.tier_name(_found[1]).capitalize(), 17, colour)
	Glass.write(_find, Vector2(beside, 61), "%s lb" % Carry.said(Carry.weight_of(_found[0])), 17, Glass.SOFT, 0.0, 500)
	var shown := Glass.picture(_found[0])
	if shown:
		_find.draw_texture_rect(shown, Glass.fitted(shown, Rect2(FIND.x - 148.0, 14, 130, 54), 1.0), false, Color(1.4, 1.4, 1.4))
	if said != "":
		var x := 20.0
		var tint: Color = [Glass.RED, Glass.SOFT, Glass.GREEN][verdict[0] + 1]
		if verdict[0] != 0:
			_find.draw_texture_rect(Glass.icon("better" if verdict[0] > 0 else "worse"), Rect2(x, 77, 14, 14), false, tint)
			x += 21.0
		Glass.write(_find, Vector2(x, 90), said, 17, tint)
	if _found[6] != "":
		Glass.write(_find, Vector2(20, tall - 19.0), "Drop something first", 17, INK, 0.0, 500)
	else:
		Glass.write(_find, Vector2(20.0 + Glass.key(_find, Vector2(20, tall - 25.0), _find_key) + 9.0, tall - 19.0), "Take" if not _found[4] or _found[1] > _found[3] else ("Take the ammo" if _found[5].is_empty() else "Take ammo and parts"), 17, INK, 0.0, 500)
	# What is bolted to it, from the right.
	var right := FIND.x - 14.0
	for part: String in _found[5]:
		var picture := Glass.picture(GunParts.item_of(part))
		if picture:
			right -= PART.x
			_find.draw_texture_rect(picture, Glass.fitted(picture, Rect2(Vector2(right, tall - PART.y - 8.0), PART)), false, Color(1.3, 1.3, 1.3))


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
