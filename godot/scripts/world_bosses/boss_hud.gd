extends CanvasLayer
## Boss and convoy health, phase, and a short event banner.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const INK := Color("FFF4D6")
const GOLD := Color("F7B317")
const RED := Color("FF5A4A")
const AMBER := Color("FFB03A")
const SLATE := Color(0.06, 0.08, 0.11, 0.92)

var showing := false
var title := ""
var phase := ""
var share := 1.0

var _panel: PanelContainer
var _title: Label
var _phase: Label
var _bar: ColorRect
var _fill: ColorRect
var _banner: Control
var _big: Label
var _small: Label
var _toast := 0.0


func _ready() -> void:
	name = "WorldBossHud"
	layer = 8
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_left = -210
	_panel.offset_right = 210
	_panel.offset_top = 132
	_panel.offset_bottom = 214
	var style := StyleBoxFlat.new()
	style.bg_color = SLATE
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)
	TopBanners.join(_panel, TopBanners.Row.BOSS, false)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(lines)
	_title = _label(16, AMBER)
	_phase = _label(14, INK)
	lines.add_child(_title)
	lines.add_child(_phase)
	_bar = ColorRect.new()
	_bar.color = Color(0.12, 0.14, 0.16, 0.95)
	_bar.custom_minimum_size = Vector2(380, 10)
	lines.add_child(_bar)
	_fill = ColorRect.new()
	_fill.color = RED
	_fill.position = Vector2.ZERO
	_fill.size = Vector2(380, 10)
	_bar.add_child(_fill)
	_banner = Control.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_top = 86.0
	_banner.modulate.a = 0.0
	add_child(_banner)
	TopBanners.join(_banner, TopBanners.Row.BOSS_NEWS)
	_big = _label(26, GOLD)
	_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_big.position = Vector2(-360, 0)
	_big.size = Vector2(720, 32)
	_banner.add_child(_big)
	_small = _label(15, INK)
	_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_small.position = Vector2(-360, 32)
	_small.size = Vector2(720, 22)
	_banner.add_child(_small)


func show_bar(named: String, phase_name: String, health_share: float) -> void:
	showing = named != ""
	title = named
	phase = phase_name
	share = clampf(health_share, 0.0, 1.0)
	if _panel == null:
		return
	_panel.visible = showing and not Boot.map_open
	if not showing:
		return
	_title.text = named
	_phase.text = phase_name
	_fill.size.x = 380.0 * share
	_fill.color = RED if share < 0.34 else (AMBER if share < 0.66 else GOLD)


func announce(big: String, small: String) -> void:
	if _big == null:
		return
	_big.text = big
	_small.text = small
	_banner.modulate.a = 1.0
	_toast = 4.0


func tick(delta: float) -> void:
	if _toast <= 0.0:
		return
	_toast -= delta
	if _banner:
		_banner.modulate.a = clampf(_toast / 0.6, 0.0, 1.0) if _toast < 0.6 else 1.0


func _label(size: int, tint: Color) -> Label:
	var line := Label.new()
	line.add_theme_font_size_override("font_size", size)
	line.add_theme_color_override("font_color", tint)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line
