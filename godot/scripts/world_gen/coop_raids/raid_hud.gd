extends CanvasLayer
## Stage tracker for a live POI raid: perimeter, lock hold, vault claim.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const UiKit := preload("res://scripts/hud/ui_kit.gd")

const INK := UiKit.INK
const GOLD := UiKit.AMBER
const GREEN := UiKit.GOOD
const RED := UiKit.BAD

var _panel: Control
var _title: Label
var _stage: Label
var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween
var _live := false
var _said: Array[String] = ["", ""]  # The stage, and what is left of it.


func _ready() -> void:
	name = "RaidHud"
	layer = 7
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_top = 60.0
	add_child(_panel)
	_title = _line(_panel, 0.0, 14, GOLD)
	_stage = _line(_panel, 18.0, 19, INK)
	TopBanners.join(_panel, TopBanners.Row.RAID)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 86.0
	_banner.modulate.a = 0.0
	add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.RAID_NEWS)
	_big = _line(_banner, 0.0, 22, GOLD)
	_small = _line(_banner, 27.0, 16, INK)
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func show_run(title: String, stage: String, note: String, alert := false) -> void:
	_live = true
	_panel.visible = not Boot.map_open
	_said = [stage, note]
	_title.text = title
	_stage.text = "%s  ·  %s" % [stage, note]
	_stage.add_theme_color_override("font_color", RED if alert else INK)


func hide_run() -> void:
	_live = false
	if _panel:
		_panel.visible = false


func announce(big: String, small: String, kind := "ok") -> void:
	_big.text = big
	_small.text = small
	_big.add_theme_color_override("font_color", GREEN if kind == "ok" else (RED if kind == "bad" else GOLD))
	if _fade:
		_fade.kill()
	_banner.modulate.a = 1.0 if HUD_PREFS.reduced_flashes() else 0.0
	_fade = create_tween()
	_fade.tween_property(_banner, "modulate:a", 1.0, 0.15)
	_fade.tween_interval(3.4)
	_fade.tween_property(_banner, "modulate:a", 0.0, 0.5)


func showing() -> bool:
	return _live and _panel != null and _panel.visible


func stage_text() -> String:
	return _said[0]


func note_text() -> String:
	return _said[1]


func banner_text() -> String:
	return _big.text if _big else ""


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


func _apply_settings() -> void:
	if _panel:
		_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	if _banner:
		_banner.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	HUD_PREFS.contrast_label(_title)
	HUD_PREFS.contrast_label(_stage)
	HUD_PREFS.contrast_label(_big)
	HUD_PREFS.contrast_label(_small)


func _process(_delta: float) -> void:
	visible = not Boot.map_open
