extends CanvasLayer
## The strip at the top of the screen: a compass, the name of where you are and the hour.
## The compass reads the bearing in degrees. Landmarks near enough to head for hang under it
## with their distance, and so does the player's own waypoint, which waits at the end of the
## strip while it is out of view. A place says so the first time anyone reaches it.

const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const Raiders := preload("res://scripts/raiders/raider_manager.gd")
const Signs := preload("res://scripts/vehicles/highway_map.gd")
const SAVE := "user://world_progress.cfg"
## How far down the screen this reaches at the normal size. The objective line starts under it.
const BELOW := 120.0
const WIDE := 560.0
const TALL := 66.0
const TICKS := 28.0  # The part of the strip with the degrees. The markers hang under it.
const EDGE := 14.0
const BOX := 84.0  # The bearing, in the middle.
const SIGN_Y := 40.0
const FOOT_Y := 61.0
const SPAN := deg_to_rad(130.0)  # Of the horizon, from one end of the strip to the other.
const SIGHT := 4500.0
const FOUND_FOR := 5.0
const INK := Color("FFF4D6")
const NORTH := Color("FF8A4D")
const GOLD := Color("F7B317")
const POINTS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const FINE := 5  # Degrees from one tick to the next.

var found: Dictionary[StringName, bool] = {}
var drop_at := Vector2.INF
var air_drop_at := Vector2.INF
var convoy_at := Vector2.INF
var boss_at := Vector2.INF
var hotspots: Array[Vector2] = []
var event_at := Vector2.INF
var extracts: Array[Vector2] = []
var raids: Array[Vector2] = []
## The clan bases that somebody holds, as clan_bases.gd describes them.
var bases: Array[Dictionary] = []:
	set(rows):
		bases = rows
		if _strip:
			_strip.queue_redraw()
var trade_at := Vector2.INF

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
var _back := StyleBoxFlat.new()
var _box := StyleBoxFlat.new()
var _names: Array[Array] = []  # [text, size, width] every 15 degrees, from north.
var _spots: Array[Array] = []  # [x and z, icon, tint] of every landmark.
var _near: Array[Array] = []  # [distance, bearing, landmark], nearest first.
var _taken: Array[Vector2] = []  # The stretches of the bottom line that hold a distance.
var _drawn := Vector4.INF  # Heading, place and waypoint as last drawn.
var _drawn_mark := Vector3.INF
var _drawn_age := 0.0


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
	TopBanners.join(_group, TopBanners.Row.COMPASS, false)
	_strip = Control.new()
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.position = Vector2(-WIDE * 0.5, 0)
	_strip.size = Vector2(WIDE, TALL)
	_strip.draw.connect(_draw_strip)
	_group.add_child(_strip)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.position = Vector2(-WIDE, TALL + 3.0)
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
	_back.set_corner_radius_all(7)
	_back.border_width_bottom = 2
	_back.border_color = Color(Pins.TEAL, 0.9)
	_box.set_corner_radius_all(4)
	_box.bg_color = Color(Pins.SLATE, 0.96)
	_box.set_border_width_all(1)
	_box.border_color = Color(INK, 0.55)
	var font := _strip.get_theme_default_font()
	for step in 24:
		var text := POINTS[step / 3] if step % 3 == 0 else str(step * 15)
		var size := 12 if step % 3 else (20 if text.length() == 1 else 16)
		_names.append([text, size, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x])
	for id: StringName in Places.PLACES:
		var pad: Dictionary = _zone.field.poi(id)
		_spots.append([Vector2(pad["x"], pad["z"]), Places.PLACES[id]["icon"], Places.PLACES[id]["tint"]])
	_apply_settings()
	Settings.changed.connect(_apply_settings)
	_read_place()
	preload("res://scripts/world_gen/weekly_modifiers.gd").show_join_badge(self)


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
	_back.bg_color = Color(Pins.SLATE, 0.9 if Settings.get_value("high_contrast") else 0.76)
	_strip.queue_redraw()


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
	# Standing still costs nothing.
	var now := Vector4(_heading, _here.x, _here.z, float(Pins.has_waypoint()) + (0.5 if event_at.is_finite() else 0.0) + 0.25 * float(extracts.size()) + (0.12 if trade_at.is_finite() else 0.0))
	var mark := Pins.waypoint() if Pins.has_waypoint() else Vector3.ZERO
	_drawn_age += delta
	# The events set their own marks, so it is also drawn afresh now and then.
	if _drawn_age > 0.2 or absf(now.x - _drawn.x) > 0.0005 or absf(now.y - _drawn.y) + absf(now.z - _drawn.z) > 0.2 or now.w != _drawn.w or mark != _drawn_mark:
		_drawn = now
		_drawn_mark = mark
		_drawn_age = 0.0
		_strip.queue_redraw()
	elif not _ping_rows().is_empty():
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


## "047° NE" for a heading in radians.
static func bearing_text(heading: float) -> String:
	var degrees := roundi(rad_to_deg(fposmod(heading, TAU))) % 360
	return "%03d° %s" % [degrees, POINTS[roundi(degrees / 45.0) % 8]]


func _across(bearing: float) -> float:
	return WIDE * 0.5 + angle_difference(_heading, bearing) / SPAN * WIDE


## 1 over most of the strip, down to 0 at its ends.
static func _fade(x: float) -> float:
	return 1.0 - smoothstep(WIDE * 0.38, WIDE * 0.5 - EDGE * 0.5, absf(x - WIDE * 0.5))


func _draw_strip() -> void:
	var font := _strip.get_theme_default_font()
	var middle := WIDE * 0.5
	_strip.draw_style_box(_back, Rect2(0, 0, WIDE, TALL))
	var first := ceili(rad_to_deg(_heading - SPAN * 0.5) / FINE)
	for step in range(first, first + ceili(rad_to_deg(SPAN) / FINE)):
		var degrees := posmod(step * FINE, 360)
		var x := _across(deg_to_rad(degrees))
		var fade := _fade(x)
		if fade <= 0.0 or absf(x - middle) < BOX * 0.5:
			continue
		if degrees % 15:
			_strip.draw_line(Vector2(x, 0), Vector2(x, 5), Color(INK, 0.5 * fade), 1.5)
			continue
		var named := _names[degrees / 15]
		var main := degrees % 45 == 0
		_strip.draw_line(Vector2(x, 0), Vector2(x, 8), Color(INK, 0.9 * fade), 2.0)
		# Only whole, clear of the bearing.
		if absf(x - middle) < BOX * 0.5 + named[2] * 0.5 + 6.0:
			continue
		var tint := NORTH if degrees == 0 else (INK if main else Color(INK, 0.72))
		_strip.draw_string(font, Vector2(x - named[2] * 0.5, 25.0 if main else 22.0), named[0], HORIZONTAL_ALIGNMENT_LEFT, -1, named[1], Color(tint, tint.a * fade))
	_strip.draw_style_box(_box, Rect2(middle - BOX * 0.5, 1, BOX, TICKS - 3.0))
	var bearing := bearing_text(_heading)
	var wide := font.get_string_size(bearing, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
	_strip.draw_string(font, Vector2(middle - wide * 0.5, 20), bearing, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, INK)
	# Straight ahead.
	_strip.draw_colored_polygon(PackedVector2Array([Vector2(middle - 6, -5), Vector2(middle + 6, -5), Vector2(middle, 2)]), GOLD)
	_draw_markers(font)


## The waypoint has the first claim to the room for its distance, then whatever is nearest.
func _draw_markers(font: Font) -> void:
	_taken.clear()
	var here := Vector2(_here.x, _here.z)
	var mark_x := 0.0
	if Pins.has_waypoint():
		var gap := Vector2(Pins.waypoint().x, Pins.waypoint().z) - here
		var turn := angle_difference(_heading, heading_of(Vector3(gap.x, 0, gap.y)))
		mark_x = clampf(WIDE * 0.5 + turn / SPAN * WIDE, EDGE + 12.0, WIDE - EDGE - 12.0)
		_foot(font, mark_x, Pins.metres(gap.length()), 14, GOLD)
		if absf(turn) > SPAN * 0.5 - deg_to_rad(5.0):
			var out := Vector2(signf(turn), 0)
			Pins.chevron(_strip, Vector2(mark_x + out.x * 15.0, SIGN_Y), out, 4.5, GOLD)
	_near.clear()
	for spot in _spots:
		var gap: Vector2 = spot[0] - here
		var far := gap.length()
		if far >= 130.0 and far <= SIGHT:
			_near.append([far, heading_of(Vector3(gap.x, 0, gap.y)), spot])
	_near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for row in _near:
		var x := _across(row[1])
		var fade := _fade(x)
		if fade > 0.3:
			_foot(font, x, Pins.metres(row[0]), 13, Color(INK, fade))
	# The nearest and then the waypoint go on top.
	for i in range(_near.size() - 1, -1, -1):
		var x := _across(_near[i][1])
		var fade := _fade(x)
		if fade > 0.05:
			_strip.draw_set_transform(Vector2(x, SIGN_Y), 0.0, Vector2.ONE * 0.78 * fade)
			Signs.badge(_strip, _near[i][2][1], Vector2.ZERO, _near[i][2][2])
	_strip.draw_set_transform(Vector2.ZERO)
	# Supply drops and zombie hotspots, as the events set them.
	if drop_at.is_finite():
		var drop_gap := drop_at - here
		if drop_gap.length() > 8.0:
			var x := _across(heading_of(Vector3(drop_gap.x, 0, drop_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.0, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 5.5, Color(Pins.DROP, fade), true, -1.0, true)
				if fade > 0.3:
					_foot(font, x, Pins.metres(drop_gap.length()), 13, Color(Pins.DROP, fade))
	if air_drop_at.is_finite():
		var air_gap := air_drop_at - here
		if air_gap.length() > 8.0:
			var x := _across(heading_of(Vector3(air_gap.x, 0, air_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.2, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 5.6, Color(Pins.DROP, fade), true, -1.0, true)
				if fade > 0.3:
					_foot(font, x, Pins.metres(air_gap.length()), 13, Color(Pins.DROP, fade))
	if convoy_at.is_finite():
		var convoy_gap := convoy_at - here
		if convoy_gap.length() > 8.0:
			var x := _across(heading_of(Vector3(convoy_gap.x, 0, convoy_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.2, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 5.6, Color("E23A3A", fade), true, -1.0, true)
				if fade > 0.3:
					_foot(font, x, Pins.metres(convoy_gap.length()), 13, Color("E23A3A", fade))
	if boss_at.is_finite():
		var boss_gap := boss_at - here
		if boss_gap.length() > 8.0:
			var x := _across(heading_of(Vector3(boss_gap.x, 0, boss_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.2, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 5.6, Color("FF6A2A", fade), true, -1.0, true)
				if fade > 0.3:
					_foot(font, x, Pins.metres(boss_gap.length()), 13, Color("FF6A2A", fade))
	if event_at.is_finite():
		var event_gap := event_at - here
		if event_gap.length() > 8.0:
			var x := _across(heading_of(Vector3(event_gap.x, 0, event_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.5, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 5.8, Color("FFB03A", fade), true, -1.0, true)
				if fade > 0.3:
					_foot(font, x, Pins.metres(event_gap.length()), 13, Color("FFB03A", fade))
	for row in bases:
		var base_gap: Vector2 = row["at"] - here
		var base_far := base_gap.length()
		if base_far > 20.0 and base_far < SIGHT:
			var x := _across(heading_of(Vector3(base_gap.x, 0, base_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				Pins.base_sign(_strip, Vector2(x, SIGN_Y), 6.5, row, fade)
				if fade > 0.3:
					_foot(font, x, "%s %s" % [row["tag"], Pins.metres(base_far)], 13, Color((row["tint"] as Color).lightened(0.25), fade))
	if trade_at.is_finite():
		var trade_gap := trade_at - here
		var trade_far := trade_gap.length()
		if trade_far > 6.0 and trade_far < SIGHT:
			var x := _across(heading_of(Vector3(trade_gap.x, 0, trade_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.5, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 5.8, Color(Pins.TRADE, fade), true, -1.0, true)
				if fade > 0.3:
					_foot(font, x, Pins.metres(trade_far), 13, Color(Pins.TRADE, fade))
	for spot: Vector2 in raids:
		var raid_gap := spot - here
		var raid_far := raid_gap.length()
		if raid_far > 8.0 and raid_far < SIGHT:
			var x := _across(heading_of(Vector3(raid_gap.x, 0, raid_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.5, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 5.8, Color(Pins.RAID, fade), true, -1.0, true)
				if fade > 0.3:
					_foot(font, x, Pins.metres(raid_far), 13, Color(Pins.RAID, fade))
	for spot: Vector2 in extracts:
		var lift_gap := spot - here
		var lift_far := lift_gap.length()
		if lift_far > 8.0 and lift_far < SIGHT:
			var x := _across(heading_of(Vector3(lift_gap.x, 0, lift_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.5, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 5.8, Color(Pins.EXTRACT, fade), true, -1.0, true)
				if fade > 0.3:
					_foot(font, x, Pins.metres(lift_far), 13, Color(Pins.EXTRACT, fade))
	for spot: Vector2 in hotspots:
		var hot_gap := spot - here
		var hot_far := hot_gap.length()
		if hot_far > 40.0 and hot_far < SIGHT:
			var x := _across(heading_of(Vector3(hot_gap.x, 0, hot_gap.y)))
			var fade := _fade(x)
			if fade > 0.05:
				_strip.draw_circle(Vector2(x, SIGN_Y), 7.5, Color(Pins.SLATE, fade), true, -1.0, true)
				_strip.draw_circle(Vector2(x, SIGN_Y), 6.0, Color(Pins.HOTSPOT, fade), false, 2.2, true)
	if Pins.has_waypoint():
		Pins.diamond(_strip, Vector2(mark_x, SIGN_Y), 7.0, GOLD)
	_draw_pings()


func _ping_rows() -> Array:
	var host := get_parent()
	if host == null:
		return []
	var pings: Variant = host.get("live_pings")
	if pings == null or not pings.has_method("listed_marks"):
		return []
	return pings.listed_marks() + Raiders.marks(host)


func _draw_pings() -> void:
	if _zone == null:
		return
	var here := Vector2(_here.x, _here.z)
	for row in _ping_rows():
		var at: Vector3 = _zone.to_local(row["at"])
		var gap := Vector2(at.x, at.z) - here
		var far := gap.length()
		if far < 2.0:
			continue
		var x := _across(heading_of(Vector3(gap.x, 0, gap.y)))
		var fade := _fade(x)
		if fade <= 0.05:
			continue
		var kind := String(row.get("kind", "move"))
		var tint := Color("F4F7FA")
		match kind:
			"hostile", "danger":
				tint = Color("FF3B3B")
			"loot":
				tint = Color("F7B317")
			"vehicle":
				tint = Color("3FD6FF")
			"objective":
				tint = Color("5CDB6A")
		if row.get("tint") is Color:
			tint = row["tint"]
		if kind == "hostile" or kind == "danger":
			Pins.diamond(_strip, Vector2(x, SIGN_Y), 6.0, Color(tint, fade))
		else:
			_strip.draw_circle(Vector2(x, SIGN_Y), 5.4, Color(tint, fade), true, -1.0, true)


## A distance under its marker, or a little to one side if another is there already. With no
## room for it there either, the marker goes without.
func _foot(font: Font, x: float, text: String, size: int, tint: Color) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var from := clampf(x - wide * 0.5, 6.0, WIDE - 6.0 - wide)
	for other in _taken:
		if from < other.y + 6.0 and from + wide > other.x - 6.0:
			from = other.x - 7.0 - wide if x < (other.x + other.y) * 0.5 else other.y + 7.0
	if absf(from + wide * 0.5 - x) > wide * 0.5 + 12.0 or from < 6.0 or from + wide > WIDE - 6.0:
		return
	for other in _taken:
		if from < other.y + 6.0 and from + wide > other.x - 6.0:
			return
	_taken.append(Vector2(from, from + wide))
	_strip.draw_string(font, Vector2(from, FOOT_Y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, tint)
