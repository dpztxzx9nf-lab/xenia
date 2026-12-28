extends CanvasLayer
## A short live-event toast when a POI generator comes up or goes dark.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := UiKit.INK
const GOLD := UiKit.AMBER
const GREEN := UiKit.GOOD
const RED := UiKit.BAD

var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween


func _ready() -> void:
	name = "PoiGeneratorHud"
	layer = 6
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 118.0
	_banner.modulate.a = 0.0
	add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.POWER)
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
	Settings.changed.connect(_apply_settings)


func announce(big: String, small: String, kind := "on") -> void:
	_big.text = big
	_small.text = small
	_big.add_theme_color_override("font_color", GREEN if kind == "on" else (RED if kind == "off" else GOLD))
	if _fade:
		_fade.kill()
	_banner.modulate.a = 1.0 if HUD_PREFS.reduced_flashes() else 0.0
	_fade = create_tween()
	_fade.tween_property(_banner, "modulate:a", 1.0, 0.15)
	_fade.tween_interval(3.2)
	_fade.tween_property(_banner, "modulate:a", 0.0, 0.5)


func _apply_settings() -> void:
	if _banner:
		_banner.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	HUD_PREFS.contrast_label(_big)
	HUD_PREFS.contrast_label(_small)


func _process(_delta: float) -> void:
	visible = not Boot.map_open
