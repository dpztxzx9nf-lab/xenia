extends CanvasLayer
## Wave banners, short holdout notes, and the wave and the infected left for as long as it lasts.
## Drawn in the shared top column.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const INK := UiKit.INK
const GOLD := UiKit.AMBER
const GREEN := UiKit.GOOD
const RED := UiKit.BAD

var prompt: LootHud
var last_banner := ""
var news := TopBanners.Row.RUN  # Where its banner goes. Set it before this enters the tree.

var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween
var _goal: Control
var _goal_title: Label
var _goal_line: Label


func _ready() -> void:
	name = "PoiHoldoutHud"
	layer = 6
	prompt = LootHud.new()
	prompt.name = "HoldoutPrompt"
	add_child(prompt)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 118.0
	_banner.modulate.a = 0.0
	add_child(_banner)
	TopBanners.join(_banner, news)
	_big = _line(_banner, 0, 22, GOLD)
	_small = _line(_banner, 27, 16, INK)
	_goal = Control.new()
	_goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_goal.offset_top = 60.0
	_goal.visible = false
	add_child(_goal)
	_goal_title = _line(_goal, 0, 14, GOLD)
	_goal_line = _line(_goal, 18, 19, INK)
	TopBanners.join(_goal, TopBanners.Row.HOLDOUT)
	_apply_settings()
	if Settings:
		Settings.changed.connect(_apply_settings)


static func _line(into: Control, top: float, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = Vector2(-360, top)
	label.size = Vector2(720, size + 6)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	HUD_PREFS.contrast_label(label)
	into.add_child(label)
	return label


## How the holdout stands. No words put it away.
func follow(title: String, words: String, urgent := false) -> void:
	_goal.visible = words != "" and not Boot.map_open
	if words == "":
		return
	if _goal_title.text != title:
		_goal_title.text = title
	if _goal_line.text != words:
		_goal_line.text = words
	var tint := RED if urgent else INK
	if _goal_line.get_theme_color("font_color") != tint:
		_goal_line.add_theme_color_override("font_color", tint)


## What it says now, or "".
func standing() -> String:
	return _goal_line.text if _goal.visible else ""


func offered() -> String:
	return prompt.offered() if prompt else ""


func offer(key: String, words: String, more := "") -> void:
	if prompt:
		prompt.offer(key, words, GOLD, more)


func announce(big: String, small: String, kind := "wave", stay := 2.4) -> void:
	last_banner = big
	_big.text = big
	_small.text = small
	_big.add_theme_color_override("font_color", GREEN if kind == "clear" else (RED if kind == "reset" else GOLD))
	_banner.modulate.a = 1.0
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_interval(stay)
	_fade.tween_property(_banner, "modulate:a", 0.0, 0.45)


func _apply_settings() -> void:
	var scale := HUD_PREFS.hud_scale()
	_banner.scale = Vector2.ONE * scale
	_goal.scale = _banner.scale
