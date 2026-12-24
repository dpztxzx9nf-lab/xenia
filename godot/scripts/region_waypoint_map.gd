extends Control

## Waypoint icons on the full world map. Drawn over the road map so a click can travel.

const Regions := preload("res://scripts/world_regions.gd")
const MARGIN := 28.0
const TOP := 100.0
const LAND := Rect2(-360, -1220, 1600, 2640)
const OPEN := Color("7BD6FF")
const SHUT := Color("8A9094")
const INK := Color("FFF4D6")
const HIT := 16.0

var zone: Node3D
var unlocked: Dictionary = {}
var _panel := Rect2()
var _scale := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func hit_id(screen: Vector2) -> String:
	_fit()
	if not _panel.grow(8).has_point(screen):
		return ""
	var best := ""
	var gap := HIT
	for point in Regions.waypoints():
		var at := _map(point["at"])
		var away := at.distance_to(screen)
		if away < gap:
			gap = away
			best = String(point["id"])
	return best


func _draw() -> void:
	_fit()
	for point in Regions.waypoints():
		var at := _map(point["at"])
		var open: bool = unlocked.get(String(point["id"]), false) == true
		var tint := OPEN if open else SHUT
		draw_circle(at, 13.0, Color(0.05, 0.07, 0.08, 0.85), true, -1.0, true)
		draw_circle(at, 11.0, tint, false, 2.2, true)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7), at + Vector2(6, 5), at + Vector2(-6, 5)]), tint)
		var label := String(point["name"])
		var font := get_theme_default_font()
		var wide := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var right := at.x + 16.0 + wide < _panel.end.x - 4.0
		var text_at := at + Vector2(16.0 if right else -16.0 - wide, 16.0)
		draw_string_outline(font, text_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0.03, 0.05, 0.05, 0.9))
		draw_string(font, text_at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint.lightened(0.2))


func _fit() -> void:
	var room := get_viewport_rect().size
	_scale = (room.y - TOP - MARGIN * 2.0) / LAND.size.y
	_panel = Rect2(MARGIN, TOP + MARGIN - 6.0, LAND.size.x * _scale, LAND.size.y * _scale)


func _map(spot: Vector2) -> Vector2:
	return _panel.position + (spot - LAND.position) * _scale
