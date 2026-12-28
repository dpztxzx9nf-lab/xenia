extends CanvasLayer
## Compact frame rate, frame time and ping readout. Settings adds it and turns it on or off.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const REFRESH_USEC := 250000
const PANEL := UiKit.PLATE
const TEXT := UiKit.INK
const MUTED := UiKit.MUTED
const GOOD := Color("3FD6C2")
const FAIR := UiKit.AMBER
const POOR := Color("FF7A66")

var _pill: PanelContainer
var _fps: Label
var _time: Label
var _ping: Label
var _ping_group: Control
var _frames := 0
var _since := 0


func _ready() -> void:
	name = "PerfOverlay"
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pill = PanelContainer.new()
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(PANEL, 0.92)
	skin.set_corner_radius_all(11)
	skin.content_margin_left = 13
	skin.content_margin_right = 13
	skin.content_margin_top = 0
	skin.content_margin_bottom = 0
	_pill.add_theme_stylebox_override("panel", skin)
	add_child(_pill)
	_pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pill.offset_left = -10
	_pill.offset_right = -10
	_pill.offset_top = 2
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	_pill.add_child(row)
	_fps = _reading(row, "FPS", 28)
	_time = _reading(row, "MS", 34)
	_ping = _reading(row, "PING", 28)
	_ping_group = _ping.get_parent()
	set_shown(false)


func set_shown(on: bool) -> void:
	visible = on
	set_process(on)
	_frames = 0
	_since = Time.get_ticks_usec()


func _process(_delta: float) -> void:
	_frames += 1
	var now := Time.get_ticks_usec()
	var spent := now - _since
	if spent < REFRESH_USEC:
		return
	var rate := _frames * 1000000.0 / spent
	_fps.text = str(roundi(rate))
	_fps.add_theme_color_override("font_color", GOOD if rate >= 55.0 else (FAIR if rate >= 30.0 else POOR))
	_time.text = "%.1f" % (spent / 1000.0 / _frames)
	_ping_group.visible = Net.is_online()
	if _ping_group.visible:
		var ping := _round_trip()
		_ping.text = str(ping) if ping >= 0 else "--"
		_ping.add_theme_color_override("font_color", TEXT if ping < 0 else (GOOD if ping < 80 else (FAIR if ping < 160 else POOR)))
	_frames = 0
	_since = now


## Milliseconds to the world server and back, or -1. The fallback relay does not measure it.
func _round_trip() -> int:
	var link: EnetLink = Net.get("_link")
	if not Net.using_dedicated or link == null or not link.ready or link.peer == null:
		return -1
	return roundi(link.peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))


func _reading(row: HBoxContainer, unit: String, width: float) -> Label:
	var group := HBoxContainer.new()
	group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	group.add_theme_constant_override("separation", 5)
	row.add_child(group)
	var number := _label(group, "--", 14, TEXT, 750)
	number.custom_minimum_size.x = width
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_label(group, unit, 11, MUTED, 650)
	return number


func _label(parent: Control, text: String, size: int, color: Color, weight: int) -> Label:
	var label := Label.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
	font.font_weight = weight
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label
