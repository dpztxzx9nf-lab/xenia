extends "res://scripts/world_gen/loot_hud.gd"
## Prompt, public station board, and the screen that a ride is seen on.

const Ride := preload("res://scripts/tunnel_transit/transit_ride.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")

const CYAN := Color("7FE0E6")
const DIM := Color(0.04, 0.07, 0.09, 0.92)
const FADE := 0.18

var board_open := false
var _leaving := false
var pick := 0
var from_i := 0

var _board: ColorRect
var _title: Label
var _lines: Array[Label] = []
var _ride: ColorRect
var _pane: TextureRect
var _tube: Ride
var _fade: Tween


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
	_pane = TextureRect.new()
	_pane.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pane.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pane.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ride.add_child(_pane)


func show_board(here: int) -> void:
	from_i = here
	pick = 0 if here != 0 else 1
	board_open = true
	_board.visible = true
	_paint()


func hide_board() -> void:
	board_open = false
	_board.visible = false
	if _tube and not _ride.visible:
		_put_away.call_deferred()


func move_pick(step: int) -> void:
	if not board_open:
		return
	pick = posmod(pick + step, Sites.STATIONS.size())
	if pick == from_i:
		pick = posmod(pick + step, Sites.STATIONS.size())
	_paint()


func chosen() -> int:
	return pick


## Build the tube while somebody reads the board, so that leaving does not stall.
func ready_ride() -> void:
	if _tube == null:
		_tube = Ride.new()
		add_child(_tube)
		_pane.texture = _tube.get_texture()


## A ride is about to leave: keep the tube through the closing of the doors.
func hold_ride() -> void:
	_leaving = true
	ready_ride()


func show_ride(dest: String) -> void:
	ready_ride()
	_tube.leave_for(dest)
	_ride.visible = true
	_ride.modulate.a = 0.0
	_fade_to(1.0)


func hide_ride() -> void:
	_leaving = false
	if _ride.visible:
		_fade_to(0.0).tween_callback(func() -> void:
			_ride.visible = false
			_put_away())


func _put_away() -> void:
	if _tube and not _ride.visible and not board_open and not _leaving:
		_pane.texture = null
		_tube.queue_free()
		_tube = null


func _fade_to(shown: float) -> Tween:
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(_ride, ^"modulate:a", shown, FADE)
	return _fade


func _paint() -> void:
	_title.text = "PUBLIC TUNNEL  ·  %s" % Sites.name_of(from_i).to_upper()
	for i in _lines.size():
		var here := i == from_i
		var mark := "▸ " if i == pick else "   "
		var extra := "   (here)" if here else ""
		_lines[i].text = "%s%s%s" % [mark, Sites.name_of(i), extra]
		_lines[i].add_theme_color_override("font_color", GOLD if i == pick else (CYAN if here else INK))
