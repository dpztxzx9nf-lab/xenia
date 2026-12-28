extends CanvasLayer
## What a match says on screen: how it stands under the compass, the count, and who took the round.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HoldoutHud := preload("res://scripts/poi_holdouts/holdout_hud.gd")
const Backing := preload("res://scripts/hud_backing.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := HoldoutHud.INK
const GOLD := HoldoutHud.GOLD
const GREEN := HoldoutHud.GREEN
const RED := HoldoutHud.RED
const MUTED := UiKit.MUTED
const FEED := 4
const FEED_STAYS := 5.0

var _line: Control
var _title: Label
var _stand: Label
var _call: Control
var _big: Label
var _small: Label
var _fade: Tween
var _low: Label
var _feed: VBoxContainer
var _feed_plate: Panel


func _ready() -> void:
	name = "MatchHud"
	layer = 6
	_line = _anchor(Control.PRESET_CENTER_TOP)
	_line.offset_top = 60.0
	_line.visible = false
	_title = HoldoutHud._line(_line, 0, 15, GOLD)
	_stand = HoldoutHud._line(_line, 19, 24, INK)
	TopBanners.join(_line, TopBanners.Row.MATCH)
	_call = _anchor(Control.PRESET_CENTER)
	_call.offset_top = -190.0
	_call.modulate.a = 0.0
	_big = HoldoutHud._line(_call, 0, 64, GOLD)
	_small = HoldoutHud._line(_call, 76, 20, INK)
	var foot := _anchor(Control.PRESET_CENTER_BOTTOM)
	foot.offset_top = -150.0
	_low = HoldoutHud._line(foot, 0, 15, MUTED)
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_feed.offset_left = 28.0
	_feed.offset_top = -40.0
	_feed.visible = false
	add_child(_feed)
	_feed_plate = Backing.behind([_feed])
	Backing.behind([_low])
	_scale()
	Settings.changed.connect(_scale)


func _anchor(where: Control.LayoutPreset) -> Control:
	var made := Control.new()
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.set_anchors_preset(where)
	add_child(made)
	return made


func _scale() -> void:
	for part: Control in [_line, _call, _feed]:
		part.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func _process(_delta: float) -> void:
	visible = not Boot.map_open
	_feed.visible = _feed.get_child_count() > 0
	if _feed.visible:
		_feed.reset_size()  # It never narrows by itself once a long line has gone.
		_feed_plate.modulate.a = _feed.get_children().reduce(func(most: float, line: Label) -> float: return maxf(most, line.modulate.a), 0.0)


## How it stands. No words put it away.
func follow(title: String, words: String, urgent := false) -> void:
	_line.visible = words != ""
	_title.text = title
	_stand.text = words
	_stand.add_theme_color_override("font_color", RED if urgent else INK)


func standing() -> String:
	return _stand.text if _line.visible else ""


## Large words in the middle, for `stay` seconds.
func announce(big: String, small := "", tint := GOLD, stay := 1.6) -> void:
	_big.text = big
	_small.text = small
	_big.add_theme_color_override("font_color", tint)
	_call.modulate.a = 1.0
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_interval(stay)
	_fade.tween_property(_call, "modulate:a", 0.0, 0.35)


func announced() -> String:
	return _big.text if _call.modulate.a > 0.01 else ""


## A quiet line at the foot of the screen. "" puts it away.
func hint(words: String) -> void:
	if _low.text != words:
		_low.text = words


## Who took whom down.
func tell(words: String, tint := INK) -> void:
	while _feed.get_child_count() >= FEED:
		var oldest := _feed.get_child(0)
		_feed.remove_child(oldest)
		oldest.queue_free()
	var label := Label.new()
	label.text = words
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", tint)
	HUD_PREFS.contrast_label(label)
	_feed.add_child(label)
	var gone := label.create_tween()
	gone.tween_interval(FEED_STAYS)
	gone.tween_property(label, "modulate:a", 0.0, 0.4)
	gone.tween_callback(label.queue_free)


func clear() -> void:
	follow("", "")
	hint("")
