extends Control
## Local road map on the full map. The globe is too small to show a buggy, so this panel
## draws the highway, the three pull-offs, the player and every buggy.

const Highway := preload("res://scripts/vehicles/highway_buggies.gd")
const PANEL := Rect2(28, 86, 292, 292)
const SPAN := 340.0

var zone: Node3D
var buggies: Dictionary = {}
var play_root: Node3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _draw() -> void:
	draw_rect(PANEL, Color(0.05, 0.06, 0.08, 0.82))
	draw_rect(PANEL, Color("FFF4D6"), false, 1.5)
	var font := get_theme_default_font()
	draw_string(font, PANEL.position + Vector2(12, 22), "HIGHWAY", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("FFF4D6"))
	_road(Vector2(-50, -250), Vector2(-50, 250), Color("C6CCD0"))
	_road(Vector2(-66, 0), Vector2(250, 0), Color("C6CCD0"))
	_road(Vector2(-190, -235), Vector2(60, -285), Color("8E8C86"))
	_road(Vector2(265, -160), Vector2(265, 130), Color("8E8C86"))
	_road(Vector2(130, 275), Vector2(-160, 250), Color("8E8C86"))
	_road(Vector2(-285, 90), Vector2(-285, -110), Color("8E8C86"))
	_place(Vector2(-96, 6), Color("1AA6B8"), "CAMP")
	_place(Vector2(-28, 128), Color("F7B317"), "GAS")
	_place(Vector2(-90, -140), Color("E11851"), "BARN")
	_place(Vector2(-50, 0), Color("FFF4D6"), "")
	for id: Variant in buggies:
		var buggy: Node3D = buggies[id]
		if is_instance_valid(buggy) and zone:
			var local: Vector3 = zone.to_local(buggy.global_position)
			_buggy(_map(Vector2(local.x, local.z)), -buggy.global_transform.basis.z)
	if play_root and zone:
		var player := play_root.find_child("Player", true, false) as Node3D
		if player:
			var local: Vector3 = zone.to_local(player.global_position)
			draw_circle(_map(Vector2(local.x, local.z)), 4.0, Color("1AA6B8"))


func _road(a: Vector2, b: Vector2, tint: Color) -> void:
	draw_line(_map(a), _map(b), tint, 2.0)


func _place(spot: Vector2, tint: Color, title: String) -> void:
	var at := _map(spot)
	draw_circle(at, 3.2, tint)
	if title != "":
		draw_string(get_theme_default_font(), at + Vector2(6, -4), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, tint)


func _buggy(at: Vector2, nose: Vector3) -> void:
	var heading := Vector2(nose.x, nose.z)
	if heading.length() < 0.001:
		heading = Vector2(0, -1)
	heading = heading.normalized()
	var side := Vector2(-heading.y, heading.x)
	draw_colored_polygon(PackedVector2Array([
		at + heading * 7.0,
		at - heading * 5.0 + side * 4.0,
		at - heading * 5.0 - side * 4.0,
	]), Color("F56B1A"))


func _map(spot: Vector2) -> Vector2:
	var mid := PANEL.get_center() + Vector2(0, 10)
	return mid + spot / SPAN * (PANEL.size.x - 36.0)
