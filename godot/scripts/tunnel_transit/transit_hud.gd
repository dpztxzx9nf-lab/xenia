extends "res://scripts/world_gen/loot_hud.gd"
## Prompt, public station board, and the lit tube that covers a ride.

const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")

const CYAN := Color("7FE0E6")
const DIM := Color(0.04, 0.07, 0.09, 0.92)

var board_open := false
var pick := 0
var from_i := 0

var _board: ColorRect
var _title: Label
var _lines: Array[Label] = []
var _ride: ColorRect
var _ride_label: Label
var _strips: Array[ColorRect] = []
var _ride_t := 0.0


func _init() -> void:
	super._init()
	name = "TunnelTransitHud"
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_board = ColorRect.new()
	_board.color = DIM
	_board.visible = false
	_board.set_anchors_preset(Control.PRESET_CENTER)
	_board.offset_left = -280
	_board.offset_right = 280
	_board.offset_top = -210
	_board.offset_bottom = 210
	layer.add_child(_board)
	_title = Label.new()
	_title.position = Vector2(24, 16)
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", GOLD)
	_board.add_child(_title)
	for i in Sites.STATIONS.size():
		var line := Label.new()
		line.position = Vector2(28, 58 + i * 28)
		line.add_theme_font_size_override("font_size", 18)
		_board.add_child(line)
		_lines.append(line)
	_ride = ColorRect.new()
	_ride.color = Color(0.02, 0.03, 0.035, 1)
	_ride.visible = false
	_ride.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ride.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ride)
	for i in 8:
		var strip := ColorRect.new()
		strip.color = Color(0.45, 0.85, 0.9, 0.55)
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ride.add_child(strip)
		_strips.append(strip)
	_ride_label = Label.new()
	_ride_label.set_anchors_preset(Control.PRESET_CENTER)
	_ride_label.offset_left = -220
	_ride_label.offset_right = 220
	_ride_label.offset_top = 80
	_ride_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ride_label.add_theme_font_size_override("font_size", 22)
	_ride_label.add_theme_color_override("font_color", CYAN)
	_ride.add_child(_ride_label)


func show_board(here: int) -> void:
	from_i = here
	pick = 0 if here != 0 else 1
	board_open = true
	_board.visible = true
	_paint()


func hide_board() -> void:
	board_open = false
	_board.visible = false


func move_pick(step: int) -> void:
	if not board_open:
		return
	pick = posmod(pick + step, Sites.STATIONS.size())
	if pick == from_i:
		pick = posmod(pick + step, Sites.STATIONS.size())
	_paint()


func chosen() -> int:
	return pick


func show_ride(dest: String) -> void:
	_ride.visible = true
	_ride_label.text = "POD  ·  %s" % dest.to_upper()
	_ride_t = 0.0


func hide_ride() -> void:
	_ride.visible = false


func _process(delta: float) -> void:
	if not _ride.visible:
		return
	_ride_t += delta
	var size := _ride.size
	if size.x < 8.0:
		size = Vector2(1600, 900)
	for i in _strips.size():
		var y := fposmod(_ride_t * 420.0 + i * (size.y / 8.0), size.y + 40.0) - 20.0
		_strips[i].position = Vector2(size.x * 0.18, y)
		_strips[i].size = Vector2(size.x * 0.64, 6.0)


func _paint() -> void:
	_title.text = "PUBLIC TUNNEL  ·  %s" % Sites.name_of(from_i).to_upper()
	for i in _lines.size():
		var here := i == from_i
		var mark := "▸ " if i == pick else "   "
		var extra := "   (here)" if here else ""
		_lines[i].text = "%s%s%s" % [mark, Sites.name_of(i), extra]
		_lines[i].add_theme_color_override("font_color", GOLD if i == pick else (CYAN if here else INK))
