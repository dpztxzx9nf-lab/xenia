extends CanvasLayer
## The thin strip at the top of the screen: a compass that rolls with the camera, and under it
## the name of where you are, and the hour when night is near. Small signs sit on the ticks for what is worth
## heading for: pod stations, the player's camp and hideouts and live events. Only
## the player's own waypoint, or else whatever lies straight ahead, says how far it is. Shots,
## crashes and flares near by blink on it for a few seconds. A place says so the first time
## anyone reaches it.
##
## What hangs there is looked over a few times a second and kept in a list that is used again
## and again. The strip is only drawn when that list or the heading has changed.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const TopBanners := preload("res://scripts/hud/top_banners.gd")
const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Worth := preload("res://scripts/world_gen/place_worth.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const Raiders := preload("res://scripts/raiders/raider_manager.gd")
const Signs := preload("res://scripts/vehicles/highway_map.gd")
const Vaults := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Transit := preload("res://scripts/tunnel_transit/transit_sites.gd")
const BodyHeat := preload("res://scripts/survival/body_heat.gd")
const COLD := Color("A9D3F5")
const SAVE := "user://world_progress.cfg"
## How far down the screen this reaches at the normal size. The objective line starts under it.
const BELOW := 90.0
const WIDE := 520.0
const TALL := 48.0
const EDGE := 14.0
const SHADE := 150.0  # How far down the sky is a little darker.
const SIGN_Y := 18.0  # The signs sit on the ticks, and the letters stand under those.
const TICK_FOOT := 29.0
const LETTER_Y := 46.0
const FOOT_Y := 7.0
const ZOMBIES := 6  # The nearest of them.
const ZOMBIE_SIGHT := 45.0
const FRIEND_SIGHT := 400.0
const SPAN := deg_to_rad(130.0)  # Of the horizon, from one end of the strip to the other.
const SIGHT := 4500.0
const STATION_SIGHT := 1500.0  # Further off, the landmark that it belongs to stands for it.
const AHEAD := 13.0  # How near the middle a sign has to be to say how far it is.
const LOOK_EVERY := 0.2
const DUSK := 17.5
const DAWN := 6.5
const FOUND_FOR := 5.0
const INK := Glass.INK
const GOLD := Glass.GOLD
const POINTS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
const FINE := 5  # Degrees from one tick to the next.
const HEARD_FROM := 6.0  # Nearer than this it is the player's own noise.
const SHOT := UiKit.BAD
const CRASH := UiKit.AMBER
const FLARE := Color("FF7BA8")

enum Sign { PLACE, DOT, RING, DIAMOND, BASE, STATION, CAMP, BLIP, HOSTILE, FRIEND }


## One sign on the strip. They are never thrown away, only filled in again.
class Mark:
	var sign := Sign.DOT
	var at := Vector2.INF
	var tint := Color.WHITE
	var icon := ""
	var row: Dictionary = {}
	var share := 1.0


var found: Dictionary[StringName, bool] = {}
var drop_at := Vector2.INF
var air_drop_at := Vector2.INF
var convoy_at := Vector2.INF
var flare_at := Vector2.INF
var boss_at := Vector2.INF
var hotspots: Array[Vector2] = []
var news: Array[Dictionary] = []  # What goes on in the world, as world_news.gd has it.
var extracts: Array[Vector2] = []
var raids: Array[Vector2] = []
## The hideouts that this player holds, as hideouts.gd describes them.
var bases: Array[Dictionary] = []
## Where the pod goes that this player is under way in, which tunnel_transit.gd sets.
var riding_to := ""
## The stations of the pod network, which tunnel_transit.gd sets, and where this player wakes up.
var stations: Array[Vector2] = []
var camp_at := Vector2.INF

var _zone: Node3D
var _player: Node3D
var _group: Control
var _strip: Control
var _place: Label
var _time: Label
var _air: Label
var _heading := 0.0
var _here := Vector3.ZERO
var _look_wait := 0.0
var _found_left := 0.0
var _behind: StyleBoxFlat  # Glass behind the name of a new place, or it is lost on a bright cloud.
var _line_shown := 1.0
var _names: Array[Array] = []  # [text, size, width] every 15 degrees, from north.
var _spots: Array[Array] = []  # [x and z, icon, tint] of every landmark.
var _marks: Array[Mark] = []
var _used := 0
var _near: Array[Array] = []
var _stale := true  # A sign has changed since the strip was drawn.
var _alarms: Array[WorldStimuli.Stimulus] = []
var _drawn_heading := INF
var _drawn_here := Vector2.INF
var _drawn_mark := Vector3.INF
var _far_shown := -1
var _far_words := ""


func setup(zone: Node3D, player: Node3D) -> void:
	name = "FieldHud"
	layer = 3
	_zone = zone
	_player = player


func _ready() -> void:
	add_child(_top_shade())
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
	line.position = Vector2(-WIDE, TALL + 8.0)
	line.size = Vector2(WIDE * 2.0, 18)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 14)
	_group.add_child(line)
	_place = _words(line, 18, INK)
	_time = _words(line, 18, Glass.SOFT)
	_air = _words(line, 18, Glass.SOFT)
	for label: Label in [_place, _time, _air]:
		Glass.soften(label)
	_behind = Glass.pane(Glass.PANE, 13, Vector2.ZERO)
	_behind.expand_margin_left = 14.0  # Around the words, without moving them.
	_behind.expand_margin_right = 14.0
	_behind.expand_margin_top = 2.0
	_behind.expand_margin_bottom = 3.0
	var saved := ConfigFile.new()
	if saved.load(SAVE) == OK:
		for id: String in saved.get_value("places", "found", PackedStringArray()):
			found[StringName(id)] = true
	var font := Glass.font(700)
	for step in 24:
		var text := POINTS[step / 3] if step % 3 == 0 else str(step * 15)
		var size := 10 if step % 3 else 18
		_names.append([text, size, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x])
	for id: StringName in Places.PLACES:
		var pad: Dictionary = _zone.field.poi(id)
		_spots.append([Vector2(pad["x"], pad["z"]), Places.PLACES[id]["icon"], Places.PLACES[id]["tint"]])
	_apply_settings()
	Settings.changed.connect(_apply_settings)
	_read_place()
	preload("res://scripts/world_gen/weekly_modifiers.gd").show_join_badge(self)


## A little dusk along the top edge, so that thin white lines can be read on a bright sky.
static func _top_shade() -> TextureRect:
	var fall := Gradient.new()
	fall.colors = PackedColorArray([Color(0.03, 0.024, 0.047, 0.52), Color(0.03, 0.024, 0.047, 0.3), Color(0.03, 0.024, 0.047, 0.0)])
	fall.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var ramp := GradientTexture2D.new()
	ramp.gradient = fall
	ramp.fill_to = Vector2(0, 1)
	ramp.width = 4
	ramp.height = 64
	var shade := TextureRect.new()
	shade.texture = ramp
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_TOP_WIDE)
	shade.offset_bottom = SHADE
	return shade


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
		HUD_PREFS.contrast_label(label, 0)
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
		_look_wait = LOOK_EVERY
		_read_place()
		_gather()
	if _found_left > 0.0:
		_found_left = maxf(0.0, _found_left - delta)
		var fresh := minf(_found_left, 1.0)
		_place.modulate = INK.lerp(GOLD, fresh)
		_behind.bg_color.a = Glass.PANE.a * fresh
		if fresh <= 0.0:
			_place.remove_theme_stylebox_override("normal")
		elif not _place.has_theme_stylebox_override("normal"):
			_place.add_theme_stylebox_override("normal", _behind)
	# One line of words up there at a time: the place makes way for a message.
	var quiet := not TopBanners.speaking() or _found_left > 0.0 and not TopBanners.pressing()
	_line_shown = move_toward(_line_shown, 1.0 if quiet else 0.0, delta * 6.0)
	_place.get_parent().modulate.a = _line_shown
	_place.get_parent().visible = _line_shown > 0.0
	# Standing still costs nothing.
	var mark := Pins.waypoint() if Pins.has_waypoint() else Vector3.INF
	if _stale or absf(angle_difference(_heading, _drawn_heading)) > 0.0008 or mark != _drawn_mark or Vector2(_here.x, _here.z).distance_squared_to(_drawn_here) > 0.25:
		_stale = false
		_drawn_heading = _heading
		_drawn_mark = mark
		_drawn_here = Vector2(_here.x, _here.z)
		_strip.queue_redraw()


func _read_place() -> void:
	_here = _zone.to_local(_player.global_position)
	# The hour only matters around the night. The rest of the day the sky says enough.
	var hour := fposmod(_zone.atmosphere.time_of_day, 24.0)
	_time.text = clock_text(hour).trim_prefix("0") if hour >= DUSK or hour < DAWN else ""
	_time.visible = _time.text != ""
	_read_air()
	if riding_to != "":
		_place.text = riding_to  # Nothing is found by passing far below it.
		return
	if Vaults.inside(_here):
		_place.text = "Vault Hub  ·  Pod Network"
		return
	var below := Transit.inside(_here)
	if below >= 0:
		_place.text = "%s Station  ·  Pod Network" % Transit.name_of(below)
		return
	var title := Places.title_at(_here.x, _here.z)
	var id := Places.place_at(_here.x, _here.z)
	if id != &"" and not found.has(id):
		found[id] = true
		_found_left = FOUND_FOR
		_save()
	_place.text = title if _found_left <= 0.0 else "Discovered  %s   ·   %s" % [title, Worth.words(Worth.level(_here))]


## How warm it is outside. Blue once it is cold enough to matter and amber once it is hot enough.
func _read_air() -> void:
	_air.visible = riding_to == "" and _found_left <= 0.0 and not _zone.is_underground(_here)
	if not _air.visible:
		return
	var degrees := Climate.temperature(_here.x, _here.z)
	_air.text = Climate.words(degrees)
	var tint: Color = COLD if degrees < BodyHeat.COLD_FROM else UiKit.AMBER if degrees > BodyHeat.HOT_FROM else Glass.SOFT
	if _air.get_theme_color("font_color") != tint:
		_air.add_theme_color_override("font_color", tint)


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
	var font := Glass.font(700)
	var middle := WIDE * 0.5
	var first := ceili(rad_to_deg(_heading - SPAN * 0.5) / FINE)
	for step in range(first, first + ceili(rad_to_deg(SPAN) / FINE)):
		var degrees := posmod(step * FINE, 360)
		var x := _across(deg_to_rad(degrees))
		var fade := _fade(x)
		if fade <= 0.0:
			continue
		var main := degrees % 45 == 0
		var top := TICK_FOOT - (11.0 if main else (8.0 if degrees % 15 == 0 else 6.0))
		_strip.draw_line(Vector2(x + 0.6, top + 1.0), Vector2(x + 0.6, TICK_FOOT + 1.0), Color(0, 0, 0, 0.4 * fade), 2.4)
		_strip.draw_line(Vector2(x, top), Vector2(x, TICK_FOOT), Color(INK, (0.95 if main else 0.6) * fade), 1.7)
		if main:
			var named := _names[degrees / 15]
			Glass.write(_strip, Vector2(x - named[2] * 0.5, LETTER_Y), named[0], named[1], Color(INK, fade), 0.0, 700)
	# Straight ahead.
	_strip.draw_line(Vector2(middle, TICK_FOOT - 14.0), Vector2(middle, TICK_FOOT + 1.0), Color(0, 0, 0, 0.45), 5.0)
	_strip.draw_line(Vector2(middle, TICK_FOOT - 13.0), Vector2(middle, TICK_FOOT), INK, 3.2)
	_draw_marks(font)


# What hangs from it

func _gather() -> void:
	var before := _used
	_used = 0
	# Nothing up there is of any use in the tunnels.
	if not Vaults.inside(_here) and Transit.inside(_here) < 0:
		_gather_marks()
	_stale = _stale or _used != before


## The least first, as the last ones are drawn on top.
func _gather_marks() -> void:
	for spot in _spots:
		_put(Sign.PLACE, spot[0], spot[2], STATION_SIGHT if _has_station(spot[0]) else 130.0, SIGHT, spot[1])
	for spot in hotspots:
		_put(Sign.RING, spot, Pins.HOTSPOT, 40.0)
	for spot in extracts:
		_put(Sign.DOT, spot, Pins.EXTRACT)
	for spot in raids:
		_put(Sign.DOT, spot, Pins.RAID)
	_put(Sign.DOT, drop_at, Pins.DROP)
	_put(Sign.DOT, air_drop_at, Pins.DROP)
	_put(Sign.DOT, convoy_at, Color("E23A3A"))
	_put(Sign.DOT, flare_at, Color("FF3A1A"))
	_put(Sign.DOT, boss_at, Color("FF6A2A"))
	for row in news:
		_put(Sign.DOT, Vector2(row["at"].x, row["at"].z), row["tint"])
	for row in bases:
		_put(Sign.BASE, row["at"], row["tint"], 20.0, SIGHT, "", row)
	for spot in stations:
		_put(Sign.STATION, spot, Pins.VAULT, 6.0, STATION_SIGHT)
	_put(Sign.CAMP, camp_at, Color("8FD18A"), 6.0)
	for row in _ping_rows():
		var at: Vector3 = _zone.to_local(row["at"])
		var kind := String(row.get("kind", "move"))
		_put(Sign.DIAMOND if kind == "hostile" or kind == "danger" else Sign.DOT, Vector2(at.x, at.z), _ping_tint(kind, row), 2.0)
	_put_people()
	WorldStimuli.recent_alarms(_alarms)
	var time := WorldStimuli.now()
	for noise in _alarms:
		var at: Vector3 = _zone.to_local(noise.position)
		var gap := Vector2(at.x - _here.x, at.z - _here.z).length()
		if noise.source == _player.get_instance_id() or gap < HEARD_FROM or gap > noise.radius * 2.0:
			continue
		var flare := noise.kind == WorldStimuli.Kind.FLARE
		var tint := FLARE if flare else (SHOT if noise.kind == WorldStimuli.Kind.GUNSHOT else CRASH)
		# In steps, so that a fading blip is not drawn afresh for nothing.
		_put(Sign.BLIP, Vector2(at.x, at.z), tint, HEARD_FROM, SIGHT, "", {}, snappedf(clampf((noise.until - time) / 2.5, 0.0, 1.0), 0.125))


## The nearest of the infected that are up, and everyone else in this world.
func _put_people() -> void:
	_near.clear()
	for body: Node in get_tree().get_nodes_in_group("zombies"):
		var zombie := body as Node3D
		# Nobody can tell a sleeper from a body, and raiders only show when they shoot.
		if zombie == null or zombie.get("asleep") == true or zombie.is_in_group("raiders"):
			continue
		var far := _player.global_position.distance_squared_to(zombie.global_position)
		if far < ZOMBIE_SIGHT * ZOMBIE_SIGHT:
			_near.append([far, zombie])
	_near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in mini(ZOMBIES, _near.size()):
		var at := _zone.to_local((_near[i][1] as Node3D).global_position)
		_put(Sign.HOSTILE, Vector2(at.x, at.z), Glass.RED, 1.0)
	var friends: Variant = get_parent().get("remotes") if get_parent() else null
	if friends is not Dictionary:
		return
	for friend: Variant in friends.values():
		if is_instance_valid(friend) and friend.get("got_state") == true and friend.get("tag_hidden") != true:
			var at := _zone.to_local((friend as Node3D).global_position)
			_put(Sign.FRIEND, Vector2(at.x, at.z), Glass.RED if friend.is_down() else Glass.BLUE, 2.0, FRIEND_SIGHT)


func _has_station(spot: Vector2) -> bool:
	for station in stations:
		if station.distance_squared_to(spot) < 10000.0:
			return true
	return false


func _put(sign: Sign, at: Vector2, tint: Color, near := 8.0, far := SIGHT, icon := "", row: Dictionary = {}, share := 1.0) -> void:
	if not at.is_finite():
		return
	var gap := at.distance_to(Vector2(_here.x, _here.z))
	if gap < near or gap > far:
		return
	if _used == _marks.size():
		_marks.append(Mark.new())
	var mark := _marks[_used]
	_used += 1
	if mark.sign == sign and mark.at.is_equal_approx(at) and mark.tint == tint and mark.share == share and mark.icon == icon and is_same(mark.row, row):
		return
	_stale = true
	mark.sign = sign
	mark.at = at
	mark.tint = tint
	mark.icon = icon
	mark.row = row
	mark.share = share


func _draw_marks(font: Font) -> void:
	var here := Vector2(_here.x, _here.z)
	var middle := WIDE * 0.5
	var ahead := -1
	var least := AHEAD
	for i in _used:
		var mark := _marks[i]
		var x := _across(_bearing(mark.at - here))
		var fade := _fade(x) * mark.share
		if fade <= 0.05:
			continue
		_draw_sign(mark, Vector2(x, SIGN_Y), fade)
		if mark.sign not in [Sign.BLIP, Sign.HOSTILE] and absf(x - middle) <= least:
			least = absf(x - middle)
			ahead = i
	# The waypoint waits at the end of the strip while it is out of view.
	if Pins.has_waypoint():
		var gap := Vector2(Pins.waypoint().x, Pins.waypoint().z) - here
		var turn := angle_difference(_heading, _bearing(gap))
		var x := clampf(middle + turn / SPAN * WIDE, EDGE, WIDE - EDGE)
		if absf(turn) > SPAN * 0.5 - deg_to_rad(5.0):
			Pins.chevron(_strip, Vector2(x + signf(turn) * 13.0, SIGN_Y), Vector2(signf(turn), 0), 3.5, GOLD)
		_diamond(Vector2(x, SIGN_Y), 6.5, GOLD)
		_foot(font, x, gap.length(), GOLD)
	elif ahead >= 0:
		_foot(font, _across(_bearing(_marks[ahead].at - here)), here.distance_to(_marks[ahead].at), _marks[ahead].tint.lightened(0.25))


static func _bearing(gap: Vector2) -> float:
	return fposmod(atan2(gap.x, -gap.y), TAU)


func _draw_sign(mark: Mark, at: Vector2, fade: float) -> void:
	var tint := Color(mark.tint, fade)
	match mark.sign:
		Sign.PLACE:
			_strip.draw_set_transform(at, 0.0, Vector2.ONE * 0.48 * fade)
			Signs.badge(_strip, mark.icon, Vector2.ZERO, mark.tint)
			_strip.draw_set_transform(Vector2.ZERO)
		Sign.DOT:
			_diamond(at, 6.0, tint)
		Sign.RING:
			_strip.draw_circle(at, 5.4, Color(Pins.SLATE, fade), true, -1.0, true)
			_strip.draw_circle(at, 4.2, tint, false, 1.8, true)
		Sign.DIAMOND:
			_diamond(at, 5.5, tint)
		Sign.BASE:
			Pins.base_sign(_strip, at, 5.0, mark.row, fade)
		Sign.STATION:
			Pins.station(_strip, at, 5.2, tint)
		Sign.CAMP:
			Pins.tent(_strip, at, 5.6, tint)
		Sign.HOSTILE:
			_diamond(at, 5.5, tint)
		Sign.FRIEND:
			_strip.draw_circle(at, 5.4, Color(Pins.SLATE, 0.8 * fade), true, -1.0, true)
			_strip.draw_circle(at, 4.0, tint, true, -1.0, true)
		Sign.BLIP:
			# Three short strokes, like a needle that jumps, on the ticks.
			for k in 3:
				var tall := 7.0 if k == 1 else 4.0
				_strip.draw_line(Vector2(at.x + (k - 1) * 3.0, SIGN_Y - tall * 0.5), Vector2(at.x + (k - 1) * 3.0, SIGN_Y + tall * 0.5), tint, 1.6)


func _ping_rows() -> Array:
	var host := get_parent()
	if host == null:
		return []
	var pings: Variant = host.get("live_pings")
	if pings == null or not pings.has_method("listed_marks"):
		return []
	return pings.listed_marks() + Raiders.marks(host)


static func _ping_tint(kind: String, row: Dictionary) -> Color:
	if row.get("tint") is Color:
		return row["tint"]
	match kind:
		"hostile", "danger":
			return Color("FF3B3B")
		"loot":
			return UiKit.AMBER
		"vehicle":
			return Color("3FD6FF")
		"objective":
			return Color("5CDB6A")
	return Color("F4F7FA")


## The one distance on the strip, under its sign.
func _foot(font: Font, x: float, gap: float, tint: Color) -> void:
	if roundi(gap) != _far_shown:
		_far_shown = roundi(gap)
		_far_words = Pins.metres(gap)
	var half := font.get_string_size(_far_words, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x * 0.5
	Glass.write(_strip, Vector2(clampf(x, half, WIDE - half), FOOT_Y), _far_words, 15, tint, 0.5, 700)


func _diamond(at: Vector2, half: float, tint: Color) -> void:
	_strip.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -half - 3.0), at + Vector2(half + 2.0, 0), at + Vector2(0, half + 3.0), at + Vector2(-half - 2.0, 0)]), Color(Glass.DARK, 0.85 * tint.a))
	_strip.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -half - 0.8), at + Vector2(half, 0), at + Vector2(0, half + 0.8), at + Vector2(-half, 0)]), tint)
