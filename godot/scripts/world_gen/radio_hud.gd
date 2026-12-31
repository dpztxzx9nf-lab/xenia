class_name RadioHud
extends CanvasLayer
## Compact handheld shortwave readout: frequency, channel, signal bars, static or live
## traffic, speaker or earpiece, and the last bulletin. Lower-right, out of the compass.

const Glass := preload("res://scripts/hud/glass.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const LINE := 36  # Letters of news that fit on the plate, also in capitals.
const PLATE := Vector2(292.0, 148.0)
const PAGE := 3.2
const INK := Glass.INK
const MUTED := Glass.SOFT
const GOLD := Glass.GOLD
const LIVE := Glass.GREEN
const AMBER := Glass.GOLD
const RED := Glass.RED

var radio: Node
var _root: Control
var _drawn := ""
var _page := 0
var _page_wait := PAGE


func setup(host: Node) -> void:
	radio = host
	name = "RadioHud"
	layer = 5


func _ready() -> void:
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_root.offset_left = -PLATE.x - 22.0
	_root.offset_top = -PLATE.y - 22.0
	_root.offset_right = -22.0
	_root.offset_bottom = -22.0
	_root.draw.connect(_draw_plate)
	add_child(_root)
	_apply_settings()
	if not Settings.changed.is_connected(_apply_settings):
		Settings.changed.connect(_apply_settings)


func _process(delta: float) -> void:
	visible = radio != null and bool(radio.get("powered")) and not Boot.map_open
	if not visible or _root == null:
		return
	_page_wait -= delta
	if _page_wait <= 0.0:
		_page_wait = PAGE
		_page += 1
		_root.queue_redraw()
	var stamp := readout()
	if stamp != _drawn:
		_drawn = stamp
		_root.queue_redraw()


func readout() -> String:
	if radio == null:
		return ""
	return "%s|%s|%s|%s|%s|%s|%s" % [
		radio.frequency_label(), radio.channel_label(), radio.signal_bars(),
		radio.traffic_label(), radio.mode_label(), radio.volume_label(), radio.bulletin,
	]


func _apply_settings() -> void:
	if _root:
		_root.scale = Vector2.ONE * HUD_PREFS.hud_scale()
		_root.pivot_offset = PLATE


func _draw_plate() -> void:
	if radio == null:
		return
	var font := Glass.font(600)
	_root.draw_style_box(Glass.pane(Glass.PANE, 22), Rect2(Vector2.ZERO, PLATE))
	_root.draw_string(font, Vector2(16, 22), "Radio" if radio.tuner.is_on() else "Shortwave", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, MUTED)
	_root.draw_string(font, Vector2(122, 22), radio.frequency_label(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, GOLD)
	_root.draw_string(font, Vector2(16, 42), Glass.calm(radio.channel_label()), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, INK)
	_draw_bars(Vector2(PLATE.x - 46.0, 9), int(radio.signal_bars()))
	var traffic: String = radio.traffic_label()
	var live := traffic != "STATIC" and traffic != "OFF"
	_root.draw_circle(Vector2(20, 56), 3.4, LIVE if live else MUTED)
	_root.draw_string(font, Vector2(30, 60), Glass.calm(traffic), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, LIVE if live else MUTED)
	_root.draw_string(font, Vector2(122, 60), Glass.calm(radio.mode_label()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER if radio.speaker else LIVE)
	_root.draw_string(font, Vector2(200, 60), Glass.calm(radio.volume_label()), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, INK)
	var pages := bulletin_pages()
	var start := 0 if pages.is_empty() else posmod(_page, pages.size())
	for i in mini(2, pages.size()):
		var line: String = pages[(start + i) % pages.size()]
		_root.draw_string(font, Vector2(16, 82 + i * 16), line, HORIZONTAL_ALIGNMENT_LEFT, PLATE.x - 28.0, 12, INK)
	_root.draw_string(font, Vector2(16, 133), radio.hint_label(), HORIZONTAL_ALIGNMENT_LEFT, PLATE.x - 24.0, 11, MUTED)


## Full bulletin, split so weather recon and later distress alerts stay readable.
func bulletin_pages() -> PackedStringArray:
	var text := String(radio.bulletin).strip_edges()
	var pages := PackedStringArray()
	if text == "":
		return pages
	var chunks: PackedStringArray = text.split(" | ")
	if chunks.size() == 1:
		chunks = text.split(". ")
	for chunk in chunks:
		var bit := chunk.strip_edges()
		if bit == "":
			continue
		if not bit.ends_with(".") and chunks.size() > 1 and " | " not in text:
			bit += "."
		while bit.length() > LINE:
			var cut := bit.rfind(" ", LINE)  # Between two words, where there is a gap.
			cut = cut if cut > 0 else LINE
			pages.append(bit.substr(0, cut).strip_edges())
			bit = bit.substr(cut).strip_edges()
		if bit != "":
			pages.append(bit)
	return pages


func _draw_bars(at: Vector2, bars: int) -> void:
	for i in 4:
		var tall := 5.0 + i * 3.0
		var lit := i < bars
		_root.draw_rect(Rect2(at.x + i * 8.0, at.y + 14.0 - tall, 5.0, tall), LIVE if lit else Color(MUTED, 0.35))
