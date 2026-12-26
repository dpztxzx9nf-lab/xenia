extends CanvasLayer
## Stage tracker for a live POI raid: perimeter, lock hold, vault claim.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const GREEN := Color("6FE07F")
const RED := Color("FF5A4A")
const AMBER := Color("FFB03A")
const SLATE := Color(0.06, 0.08, 0.11, 0.92)

var _panel: PanelContainer
var _title: Label
var _stage: Label
var _note: Label
var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween
var _live := false


func _ready() -> void:
	name = "RaidHud"
	layer = 7
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_left = -188
	_panel.offset_right = 188
	_panel.offset_top = 128
	_panel.offset_bottom = 236
	var style := StyleBoxFlat.new()
	style.bg_color = SLATE
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	TopBanners.join(_panel, TopBanners.Row.RAID, false)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(lines)
	_title = _label(15, AMBER)
	_stage = _label(22, INK)
	_note = _label(13, INK)
	lines.add_child(_title)
	lines.add_child(_stage)
	lines.add_child(_note)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 86.0
	_banner.modulate.a = 0.0
	add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.RAID_NEWS)
	_big = _label(26, GOLD)
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.position = Vector2(-360, 0)
	_big.size = Vector2(720, 32)
	_banner.add_child(_big)
	_small = _label(16, INK)
	_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_small.position = Vector2(-360, 30)
	_small.size = Vector2(720, 24)
	_banner.add_child(_small)
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func show_run(title: String, stage: String, note: String, alert := false) -> void:
	_live = true
	_panel.visible = not Boot.map_open
	_title.text = title
	_title.add_theme_color_override("font_color", RED if alert else AMBER)
	_stage.text = stage
	_note.text = note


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
	return _stage.text if _stage else ""


func note_text() -> String:
	return _note.text if _note else ""


func banner_text() -> String:
	return _big.text if _big else ""


func _label(size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	HUD_PREFS.contrast_label(label)
	return label


func _apply_settings() -> void:
	if _panel:
		_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	if _banner:
		_banner.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	HUD_PREFS.contrast_label(_title)
	HUD_PREFS.contrast_label(_stage)
	HUD_PREFS.contrast_label(_note)
	HUD_PREFS.contrast_label(_big)
	HUD_PREFS.contrast_label(_small)


func _process(_delta: float) -> void:
	visible = not Boot.map_open
