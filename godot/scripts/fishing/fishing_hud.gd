extends CanvasLayer
## What a rod says on the screen: the keys while nothing bites, how taut the line is while something
## does, and the card with the fish once it is landed. Everything else shows in the water.

const Glass := preload("res://scripts/hud/glass.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const Trade := preload("res://scripts/trade/goods.gd")
const Catalog := preload("res://scripts/fishing/fish_catalog.gd")
const Picture := preload("res://scripts/fishing/fish_picture.gd")
const Fight := preload("res://scripts/fishing/fish_fight.gd")

const CARD := Vector2(430.0, 296.0)
const GOOD := Color("9BE096")

var keys: Array[Array] = []  # [key, words]
var note := ""  # One line over the keys, for a while.
var bite := 0.0  # Goes from 1 to 0 while there is time to set the hook.
var hook_key := ""
var fight: Fight  # While there is one.
var about := ""  # What little is known of the fish.
var teaches := false  # Whether the way to lean is still written out.
var lean_keys: Array[String] = ["A", "D"]

var _note_left := 0.0
var _face := Control.new()
var _card := Control.new()
var _picture: Picture
var _lines: Array[Array] = []  # [words, size, tint]
var _card_in := 0.0
var _taut := 0.0
var _said: Array = []


func _init() -> void:
	name = "FishingHud"
	layer = 6
	for one: Control in [_face, _card]:
		one.mouse_filter = Control.MOUSE_FILTER_IGNORE
		one.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(one)
	_face.draw.connect(_draw_face)
	_card.draw.connect(_draw_card)
	_card.visible = false
	visible = false


func tell(words: String, seconds := 3.5) -> void:
	note = words
	_note_left = seconds


## Puts the card up. `told` is what the creel said.
func show_catch(id: String, kilos: float, sick: bool, legend: String, told: Dictionary) -> void:
	if _picture == null:
		_picture = Picture.new()
		_card.add_child(_picture)
	_picture.show_fish(id, sick, true)
	var trophy := legend == "" and Catalog.is_trophy(id, kilos)
	_lines.clear()
	if legend != "":
		_lines.append(["A legend", 16, Glass.GOLD])
	elif told.get("first", false):
		_lines.append(["New in your log", 16, Glass.GOLD])
	elif trophy:
		_lines.append(["Trophy", 16, Glass.GOLD])
	elif told.get("record", false):
		_lines.append(["Your biggest yet", 16, Glass.GOLD])
	_lines.append([Catalog.name_of(id, sick, legend), 26, Glass.INK])
	_lines.append([Catalog.size_words(id, kilos), 18, Glass.INK])
	var use := "Not fit to eat. Trades for %s" % Trade.in_magazines(Catalog.worth(id, kilos, true))
	if not sick:
		var meals := Catalog.meals(kilos)
		use = "Trades for %s" % Trade.in_magazines(Catalog.worth(id, kilos, false, legend))
		if legend == "":
			use = "%s, or %s" % ["1 meal" if meals == 1 else "%d meals" % meals, use.to_lower()]
	_lines.append([use, 16, Glass.SOFT])
	if told.get("let_go", "") != "":
		_lines.append(["Creel full. You let the %s go" % told["let_go"], 15, Glass.SOFT])
	_card.visible = true
	_card_in = 0.0


func hide_catch() -> void:
	_card.visible = false
	if _picture:
		_picture.rest()


func catch_shown() -> bool:
	return _card.visible


func _process(delta: float) -> void:
	if not visible:
		return
	_note_left = maxf(_note_left - delta, 0.0)
	if _card.visible:
		_card_in = move_toward(_card_in, 1.0, delta * 5.0)
		_card.queue_redraw()
	_taut = move_toward(_taut, 1.0 if fight else 0.0, delta * 6.0)
	# Words that stay as they are need no new drawing.
	var now := [keys.duplicate(), note if _note_left > 0.0 else "", _face.size]
	if fight or bite > 0.0 or _taut > 0.0 or now != _said or _note_left > 0.0:
		_said = now
		_face.queue_redraw()


func _by() -> float:
	return Prefs.hud_scale() * minf(1.0, _face.size.y / 620.0)


func _draw_face() -> void:
	var by := _by()
	_face.draw_set_transform(Vector2(_face.size.x * 0.5, _face.size.y), 0.0, Vector2.ONE * by)
	if _note_left > 0.0 and not fight:
		var clear := clampf(_note_left * 2.0, 0.0, 1.0)
		var across := Glass.wide(note, 18) + 36.0
		Glass.fill(_face, Rect2(-across * 0.5, -150.0, across, 36.0), Color(Glass.PANE, Glass.PANE.a * clear))
		Glass.write(_face, Vector2(0, -126), note, 18, Color(1, 1, 1, clear), 0.5)
	if not fight:
		_draw_keys(-88.0)
	_face.draw_set_transform(_face.size * 0.5, 0.0, Vector2.ONE * by)
	if bite > 0.0 and not fight:
		var words := "Set the hook" if about == "" else about
		var wide := Glass.key_wide(hook_key, 18) + 10.0 + Glass.wide(words, 24, 700)
		var x := -wide * 0.5
		x += Glass.key(_face, Vector2(x, 92), hook_key, 18) + 10.0
		Glass.write(_face, Vector2(x, 100), words, 24, Glass.GOLD, 0.0, 700)
		Glass.bar(_face, Rect2(-70, 122, 140, 4), bite, Glass.GOLD)
	if _taut > 0.0 and fight:
		_draw_fight(_taut)


func _draw_keys(y: float) -> void:
	var wide := -26.0
	for row in keys:
		wide += Glass.key_wide(row[0], 15) + 8.0 + Glass.wide(row[1], 16) + 26.0
	if keys.is_empty():
		return
	var x := -wide * 0.5
	Glass.fill(_face, Rect2(x - 18.0, y - 20.0, wide + 36.0, 40.0), Glass.PANE)  # Snow and bright water are as light as the words.
	for row in keys:
		x += Glass.key(_face, Vector2(x, y), row[0], 15) + 8.0
		x += Glass.write(_face, Vector2(x, y + 6.0), row[1], 16) + 26.0


## How taut the line is, how fresh the fish still is, and which way to lean.
func _draw_fight(fade: float) -> void:
	var y := 118.0
	var taut := clampf(fight.tension, 0.0, 1.0)
	var tint := Glass.INK.lerp(Glass.GOLD, smoothstep(0.55, 0.75, taut)).lerp(Glass.RED, smoothstep(0.80, 0.94, taut))
	var shake := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 2.5 * fight.strain
	Glass.write(_face, Vector2(0, y - 14) + shake, _advice(), 18, Color(tint, fade), 0.5, 700)
	Glass.bar(_face, Rect2(Vector2(-150, y) + shake, Vector2(300, 9)), taut, tint, 1, fade)
	var limit := -150.0 + 300.0 * Fight.WARNING
	_face.draw_line(Vector2(limit, y - 3) + shake, Vector2(limit, y + 12) + shake, Color(1, 1, 1, 0.75 * fade), 2.0)
	Glass.bar(_face, Rect2(-150, y + 18, 300, 4), fight.strength, Glass.BLUE, 1, fade)
	Glass.write(_face, Vector2(-150, y + 44), about, 15, Color(1, 1, 1, 0.8 * fade))
	Glass.write(_face, Vector2(150, y + 44), "%d ft of line" % roundi(fight.line * 3.281), 15, Color(1, 1, 1, 0.8 * fade), 1.0)
	if fight.mood == Fight.Mood.REST or fight.pull_side == 0.0 or fight.tired():
		return
	# The rod goes to the other side of where it swims.
	var way := -fight.pull_side
	var lit := Glass.GREEN if fight.against else Glass.INK
	var push := 0.0 if fight.against else 5.0 * absf(sin(Time.get_ticks_msec() * 0.007))
	for k in 3:
		var x := way * (176.0 + k * 13.0 + push)
		_face.draw_polyline(PackedVector2Array([Vector2(x, y - 5), Vector2(x + way * 9.0, y + 5), Vector2(x, y + 15)]), Color(lit, fade * (1.0 - k * 0.25)), 3.5, true)
	if teaches:
		var name_ := lean_keys[0 if way < 0.0 else 1]
		Glass.key(_face, Vector2(way * 240.0 - Glass.key_wide(name_, 16) * 0.5, y + 5.0), name_, 16, fade)


func _advice() -> String:
	if fight.mood == Fight.Mood.LEAP:
		return "It jumps, let go"
	if fight.tension > Fight.WARNING:
		return "Too tight, let go"
	if fight.tired():
		return "Bring it in"
	match fight.mood:
		Fight.Mood.REST:
			return "It rests, reel"
		Fight.Mood.DIVE:
			return "It dives"
		Fight.Mood.SHAKE:
			return "It shakes its head"
		Fight.Mood.SULK:
			return "It holds the bottom"
	return "It runs"


func _draw_card() -> void:
	var by := _by()
	var eased := 1.0 - pow(1.0 - _card_in, 3.0)
	var at := Vector2(_card.size.x * 0.75 - CARD.x * 0.5 * by, _card.size.y * 0.5 - CARD.y * 0.5 * by + (1.0 - eased) * 40.0)
	_card.modulate.a = eased
	_card.draw_set_transform(at, 0.0, Vector2.ONE * by)
	Glass.fill(_card, Rect2(Vector2.ZERO, CARD), Glass.SHEET, 24.0)
	_picture.position = at + Vector2(15, 10) * by
	_picture.scale = Vector2.ONE * by
	var y := 176.0
	if _lines.size() > 4:
		y -= 12.0
	for row in _lines:
		y += float(row[1]) * 0.86
		Glass.write(_card, Vector2(CARD.x * 0.5, y), row[0], row[1], row[2], 0.5, 700 if row[1] > 20 else 600)
		y += 9.0
