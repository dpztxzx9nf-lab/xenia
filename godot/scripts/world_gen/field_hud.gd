extends CanvasLayer
## The strip at the top of the screen: a compass, the name of where you are and the hour.
## Landmarks show on the compass once they are near enough to head for, and a place says so
## the first time anyone reaches it.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const SAVE := "user://world_progress.cfg"
## How far down the screen this reaches. The objective line starts under it.
const BELOW := 92.0
const WIDE := 460.0
const SPAN := deg_to_rad(130.0)  # Of the horizon, from one end of the strip to the other.
const SIGHT := 4500.0
const FOUND_FOR := 5.0
const INK := Color("FFF4D6")
const NORTH := Color("FF8A4D")
const GOLD := Color("F7B317")
const POINTS := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

var found: Dictionary[StringName, bool] = {}
var drop_at := Vector2.INF
var hotspots: Array[Vector2] = []

var _zone: Node3D
var _player: Node3D
var _group: Control
var _strip: Control
var _place: Label
var _time: Label
var _heading := 0.0
var _here := Vector3.ZERO
var _look_wait := 0.0
var _found_left := 0.0


func setup(zone: Node3D, player: Node3D) -> void:
	name = "FieldHud"
	layer = 3
	_zone = zone
	_player = player


func _ready() -> void:
	_group = Control.new()
	_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_group.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_group.offset_top = 14.0
	_group.offset_bottom = 14.0
	add_child(_group)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.position = Vector2(-WIDE * 0.5, 0)
	_strip.size = Vector2(WIDE, 34)
	_strip.draw.connect(_draw_strip)
	_group.add_child(_strip)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.position = Vector2(-WIDE, 38)
	line.size = Vector2(WIDE * 2.0, 26)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 22)
	_group.add_child(line)
	_place = _words(line, 19, INK)
	_time = _words(line, 19, Color("BFE3EA"))
	var saved := ConfigFile.new()
	if saved.load(SAVE) == OK:
		for id: String in saved.get_value("places", "found", PackedStringArray()):
			found[StringName(id)] = true
	_apply_settings()
	Settings.changed.connect(_apply_settings)
	_read_place()


static func _words(into: Control, size: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tint)
	into.add_child(label)
	return label


func _apply_settings() -> void:
	_group.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	for label: Label in [_place, _time]:
		HUD_PREFS.contrast_label(label)


func _process(delta: float) -> void:
	visible = not Boot.map_open
	if not visible or not is_instance_valid(_player):
		return
	_here = _zone.to_local(_player.global_position)
	var camera := get_viewport().get_camera_3d()
	if camera:
		_heading = heading_of(-camera.global_basis.z)
	_look_wait -= delta
	if _look_wait <= 0.0:
		_look_wait = 0.25
		_read_place()
	_found_left = maxf(0.0, _found_left - delta)
	_place.modulate = INK.lerp(GOLD, minf(_found_left, 1.0))
	_strip.queue_redraw()


func _read_place() -> void:
	_here = _zone.to_local(_player.global_position)
	_time.text = clock_text(_zone.atmosphere.time_of_day)
	var title := Places.title_at(_here.x, _here.z)
	var id := Places.place_at(_here.x, _here.z)
	if id != &"" and not found.has(id):
		found[id] = true
		_found_left = FOUND_FOR
		_save()
	_place.text = title if _found_left <= 0.0 else "Discovered  " + title


func _save() -> void:
	var file := ConfigFile.new()
	file.load(SAVE)
	var ids := PackedStringArray()
	for id in found:
		ids.append(String(id))
	file.set_value("places", "found", ids)
	if file.save(SAVE) != OK:
		push_warning("Could not save the places found")


## Radians clockwise from north, which is -z.
static func heading_of(way: Vector3) -> float:
	return fposmod(atan2(way.x, -way.z), TAU)


## 8.5 is "08:30 AM".
static func clock_text(hour: float) -> String:
	var minutes := floori(fposmod(hour, 24.0) * 60.0 + 0.0001) % 1440
	var on_dial := floori(minutes / 60.0) % 12
	return "%02d:%02d %s" % [12 if on_dial == 0 else on_dial, minutes % 60, "AM" if minutes < 720 else "PM"]


func _across(bearing: float) -> float:
	return WIDE * 0.5 + angle_difference(_heading, bearing) / SPAN * WIDE


func _draw_strip() -> void:
	var font := _strip.get_theme_default_font()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.06, 0.08, 0.42)
	back.set_corner_radius_all(8)
	_strip.draw_style_box(back, Rect2(0, 0, WIDE, 34))
	for step in 24:
		var degrees := step * 15
		var x := _across(deg_to_rad(degrees))
		if x < 10.0 or x > WIDE - 10.0:
			continue
		var fade := 1.0 - smoothstep(WIDE * 0.34, WIDE * 0.5, absf(x - WIDE * 0.5))
		if POINTS.has(degrees):
			var text: String = POINTS[degrees]
			var size := 19 if text.length() == 1 else 14
			var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			_strip.draw_string(font, Vector2(x - wide * 0.5, 23), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(NORTH if degrees == 0 else INK, fade))
		else:
			_strip.draw_line(Vector2(x, 12), Vector2(x, 21), Color(INK, 0.55 * fade), 1.5)
	for id: StringName in Places.PLACES:
		var pad: Dictionary = _zone.field.poi(id)
		var gap := Vector2(pad["x"] - _here.x, pad["z"] - _here.z)
		if gap.length() < 130.0 or gap.length() > SIGHT:
			continue
		_diamond(_across(heading_of(Vector3(gap.x, 0, gap.y))), Places.PLACES[id]["tint"])
	for mark in Boot.location_marks:
		_diamond(_across(heading_of(mark - _here)), GOLD)
	if drop_at.is_finite():
		var drop_gap := Vector2(drop_at.x - _here.x, drop_at.y - _here.z)
		if drop_gap.length() > 8.0:
			_diamond(_across(heading_of(Vector3(drop_gap.x, 0, drop_gap.y))), Color("FF8A2A"))
	for spot in hotspots:
		var hot_gap := Vector2(spot.x - _here.x, spot.y - _here.z)
		if hot_gap.length() > 40.0 and hot_gap.length() < SIGHT:
			_diamond(_across(heading_of(Vector3(hot_gap.x, 0, hot_gap.y))), Color("C4453A"))
	# Straight ahead.
	var middle := WIDE * 0.5
	_strip.draw_colored_polygon(PackedVector2Array([Vector2(middle - 5, -3), Vector2(middle + 5, -3), Vector2(middle, 5)]), INK)


func _diamond(x: float, tint: Color) -> void:
	if x < 10.0 or x > WIDE - 10.0:
		return
	var at := Vector2(x, 31)
	_strip.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -5), at + Vector2(5, 0), at + Vector2(0, 5), at + Vector2(-5, 0)]), tint)
