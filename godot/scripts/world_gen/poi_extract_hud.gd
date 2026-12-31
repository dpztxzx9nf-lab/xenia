extends CanvasLayer
## Extraction countdown, progress ring, pause/abort copy and the airlift banner.

const Glass := preload("res://scripts/hud/glass.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const INK := Glass.INK
const GOLD := Glass.GOLD
const GREEN := Glass.GREEN
const RED := Glass.RED

var _panel: PanelContainer
var _ring: Control
var _title: Label
var _timer: Label
var _note: Label
var _banner: Control
var _big: Label
var _small: Label
var _fade: Tween
var _ratio := 0.0
var _live := false
var _said := ""  # What the note says, as it was given.


func _ready() -> void:
	name = "PoiExtractHud"
	layer = 7
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_left = -140
	_panel.offset_right = 140
	_panel.offset_top = 128
	_panel.offset_bottom = 204
	_panel.add_theme_stylebox_override("panel", Glass.pane(Glass.PANE, 24, Vector2(12, 9)))
	add_child(_panel)
	TopBanners.join(_panel, TopBanners.Row.EXTRACT, false)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	_panel.add_child(row)
	_ring = Control.new()
	_ring.custom_minimum_size = Vector2(58, 58)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	row.add_child(_ring)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(lines)
	_title = _label(14, GOLD, 600)
	_timer = _label(24, INK, 700)
	_note = _label(14, Glass.SOFT, 500)
	lines.add_child(_title)
	lines.add_child(_timer)
	lines.add_child(_note)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 86.0
	_banner.modulate.a = 0.0
	add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.EXTRACT_NEWS)
	_big = _label(26, GOLD, 700)
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.position = Vector2(-360, 0)
	_big.size = Vector2(720, 32)
	_banner.add_child(_big)
	_small = _label(16, INK, 600)
	_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_small.position = Vector2(-360, 30)
	_small.size = Vector2(720, 24)
	_banner.add_child(_small)
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func show_run(title: String, left: float, hold: float, note: String, paused: bool) -> void:
	_live = true
	_panel.visible = not Boot.map_open
	_title.text = Glass.calm(title)
	_title.add_theme_color_override("font_color", RED if paused else GOLD)
	var seconds := maxi(0, ceili(left))
	_timer.text = "%d:%02d" % [int(seconds / 60.0), seconds % 60]
	_said = note
	_note.text = Glass.calm(note)
	_ratio = 0.0 if hold <= 0.0 else clampf(1.0 - left / hold, 0.0, 1.0)
	_ring.queue_redraw()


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


func timer_text() -> String:
	return _timer.text if _timer else ""


func note_text() -> String:
	return _said


func banner_text() -> String:
	return _big.text if _big else ""


func _draw_ring() -> void:
	var mid := _ring.size * 0.5
	var radius := minf(mid.x, mid.y) - 4.0
	_ring.draw_arc(mid, radius, 0.0, TAU, 48, Glass.FAINT, 4.0, true)
	if _ratio > 0.0:
		_ring.draw_arc(mid, radius, -PI * 0.5, -PI * 0.5 + TAU * _ratio, 48, GOLD, 4.0, true)
	Glass.write(_ring, mid + Vector2(0, 5), "%d%%" % roundi(_ratio * 100.0), 14, INK, 0.5, 700)


func _label(size: int, color: Color, weight: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_font_override("font", Glass.font(weight))
	label.add_theme_color_override("font_color", color)
	Glass.soften(label)
	HUD_PREFS.contrast_label(label)
	return label


func _apply_settings() -> void:
	if _panel:
		_panel.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	if _banner:
		_banner.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	HUD_PREFS.contrast_label(_title)
	HUD_PREFS.contrast_label(_timer)
	HUD_PREFS.contrast_label(_note)
	HUD_PREFS.contrast_label(_big)
	HUD_PREFS.contrast_label(_small)


func _process(_delta: float) -> void:
	visible = not Boot.map_open
	if _panel and _live:
		_panel.visible = visible
