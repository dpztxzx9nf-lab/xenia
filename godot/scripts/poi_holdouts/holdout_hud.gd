extends CanvasLayer
## Wave banners and short holdout notes. Drawn in the shared top column.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")

const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const GREEN := Color("6FE07F")
const RED := Color("FF5A4A")

var prompt: LootHud
var last_banner := ""

var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween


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
	TopBanners.join(_banner, TopBanners.Row.EVENT)
	_big = Label.new()
	_big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.position = Vector2(-360, 0)
	_big.size = Vector2(720, 32)
	_big.add_theme_font_size_override("font_size", 26)
	_big.add_theme_color_override("font_color", GOLD)
	_banner.add_child(_big)
	_small = Label.new()
	_small.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_small.position = Vector2(-360, 30)
	_small.size = Vector2(720, 24)
	_small.add_theme_font_size_override("font_size", 16)
	_small.add_theme_color_override("font_color", INK)
	_banner.add_child(_small)
	_apply_settings()
	if Settings:
		Settings.changed.connect(_apply_settings)


func offered() -> String:
	return prompt.offered() if prompt else ""


func offer(key: String, words: String) -> void:
	if prompt:
		prompt.offer(key, words)


func announce(big: String, small: String, kind := "wave") -> void:
	last_banner = big
	_big.text = big
	_small.text = small
	_big.add_theme_color_override("font_color", GREEN if kind == "clear" else (RED if kind == "reset" else GOLD))
	_banner.modulate.a = 1.0
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_interval(2.4)
	_fade.tween_property(_banner, "modulate:a", 0.0, 0.45)


func _apply_settings() -> void:
	var scale := HUD_PREFS.hud_scale()
	_banner.scale = Vector2.ONE * scale
