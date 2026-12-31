extends CanvasLayer
## What a driver needs, the seat card and the dashboard menu, for the player on this computer.
## Everything is drawn by one control, so there is nothing to lay out and little to pay for.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const Stations := preload("res://scripts/radio/radio_stations.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const PLATE := Glass.PANE
const PLATE_DARK := Color(Glass.PANE, 0.86)
const CREAM := UiKit.INK
const DIM := Color(1, 1, 1, 0.38)
const YELLOW := UiKit.AMBER
const RED := Color("FF4A5E")
const TEAL := Color("1AA6B8")
const INK := Color("1D1622")
const AMBER := Color("FFA51F")
const ORANGE := Color("FF7A2E")
const TRACK := Color(1, 1, 1, 0.16)
const CARD := Vector2(260, 176)
const EDGE := Vector2(42, 40)  # From the corner of the screen, as in hud/corner_hud.gd.
const GAUGE := 208.0
const SONG := 340.0
const MENU := Vector2(360, 274)
const HINT_TIME := 7.0
const NOTE_TIME := 1.8
const SONG_TIME := 8.0

var buggy: Node3D
var is_open := false  # The dashboard menu.
var row := 0
var _face := Control.new()
var _skin := StyleBoxFlat.new()
var _bold: Font
var _plain: Font
var _seat := -1
var _hints := 0.0
var _note := ""
var _note_left := 0.0
var _song: Array[String] = []  # What the radio plays, shown for a moment when it changes.
var _song_left := 0.0
var _seat_flash := 0.0
var _menu_at := Vector2.INF
var _menu_grow := 0.0
var _with_pad := false
var _clock := 0.0
var _shown := 0.0  # The cluster slides in when someone gets on board.
var _revs := 0.0
var _hurt := 0.0  # A flash on the health bar after a knock.
var _last_health := 100.0
## Words and key lists, kept until what they say changes.
var _speed_seen := -1
var _speed_text := "0"
var _seat_text := ""
var _hint_list: Array = []
var _dash_list: Array = []
var _prompt_list: Array = []
var _prompt_seen := -1


func _ready() -> void:
	layer = 6
	_bold = Glass.font(700)
	_plain = Glass.font(600)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_all)
	add_child(_face)
	Settings.changed.connect(_word_keys)
	_word_keys()


func begin(seat: int) -> void:
	_seat = seat
	_hints = HINT_TIME
	_seat_flash = 1.0
	is_open = false
	row = 0
	_seat_text = "Seat %d" % (seat + 1) if seat < 2 else "Gun"
	_word_keys()
	_last_health = buggy.health


func end() -> void:
	_seat = -1
	_note_left = 0.0
	is_open = false
	_shown = 0.0
	_revs = 0.0
	_hurt = 0.0


func show_seat(seat: int) -> void:
	begin(seat)


func note(text: String) -> void:
	_note = text
	_note_left = NOTE_TIME


# The dashboard menu

func open() -> void:
	is_open = true
	_menu_at = Vector2.INF
	_menu_grow = 0.0
	row = 0 if _seat == 0 else 1  # A rider cannot work the ignition.
	WorldSfx.play_2d("ui_click", -14.0)


func close() -> void:
	is_open = false
	WorldSfx.play_2d("ui_hover", -14.0)


func step(by: int) -> void:
	row = posmod(row + by, buggy.dash_options(mini(_seat, 1)).size())
	WorldSfx.play_2d("ui_hover", -14.0)


func choose() -> void:
	var option: Array = buggy.dash_options(mini(_seat, 1))[row]
	if not option[3]:
		if _seat != 0:
			note("ONLY THE DRIVER CAN DO THAT")
		return
	WorldSfx.play_2d("ui_click", -12.0)
	var said: String = buggy.use_dash(option[0], buggy.occupant(mini(_seat, 1)))
	if said != "":
		note(said)


func _input(event: InputEvent) -> void:
	var before := _with_pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_with_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_with_pad = false
	if _with_pad != before:
		_word_keys()


func _process(delta: float) -> void:
	_clock += delta
	_hints = maxf(0.0, _hints - delta)
	_note_left = maxf(0.0, _note_left - delta)
	var playing: Array[String] = []
	if _seat >= 0:
		playing = buggy.now_playing()
	if playing != _song:
		_song = playing
		_song_left = SONG_TIME if buggy.radio_on else 0.0
	_song_left = maxf(0.0, _song_left - delta)
	_seat_flash = maxf(0.0, _seat_flash - delta * 1.6)
	_menu_grow = move_toward(_menu_grow, 1.0 if is_open else 0.0, delta * 9.0)
	if _seat >= 0:
		_shown = move_toward(_shown, 1.0, delta * 5.0)
		_revs = lerpf(_revs, buggy.rpm / _dial_top(), 1.0 - exp(-delta * 18.0))
		if buggy.health < _last_health - 0.5:
			_hurt = 1.0
		_last_health = buggy.health
		_hurt = maxf(0.0, _hurt - delta * 2.0)
	_face.queue_redraw()


## The dial ends a little past the redline.
func _dial_top() -> float:
	return float(buggy.profile["redline"]) * 1.06


## Writes out every list of keys again, for the seat, the controller or the bindings.
func _word_keys() -> void:
	_prompt_seen = -1
	var dash := ["X" if _with_pad else "F", "DASHBOARD"]
	_dash_list = [dash]
	_hint_list = [dash, [_key("toggle_camera_view"), "VIEW"]]
	_hint_list.append(["DOWN" if _with_pad else "N", "RADIO"])
	if buggy.seat_count() > 1:
		_hint_list.push_front(["Y" if _with_pad else "1  2", "SEATS"])
		if buggy.model.mount and _seat != 2:
			_hint_list.insert(1, ["Y" if _with_pad else "3", "GUN"])
	if _seat == 2:
		_hint_list = [[_short("attack"), "FIRE"], [_short("reload"), "NEW BELT"], ["Y" if _with_pad else "1  2", "SEATS"], [_key("toggle_camera_view"), "VIEW"]]
	if _seat == 0:
		_hint_list.append([_short("jump"), "DRIFT"])
		_hint_list.append(["RB" if _with_pad else _short("sprint"), "BOOST"])
	_hint_list.append([_short("interact"), "EXIT"])


# Drawing

func _draw_all() -> void:
	if Boot.map_open:
		return
	var size := Prefs.hud_scale()
	var screen := _face.size / size
	_face.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * size)
	if _seat < 0:
		_draw_prompt(screen)
	else:
		_draw_card(screen)
		_draw_seat_card(screen)
		if _song_left > 0.0 and _menu_grow <= 0.0 and not _song.is_empty():
			_draw_song(screen)
		if _menu_grow > 0.0:
			_draw_menu(screen, size)
		else:
			_draw_hints(screen)
	if _note_left > 0.0:
		var fade := minf(1.0, _note_left * 3.0)
		var above_menu := _menu_at + Vector2(MENU.x * 0.5, -34)
		_tag(above_menu if _menu_grow > 0.0 else Vector2(screen.x * 0.5, screen.y * 0.66), _note, YELLOW, fade)


func _draw_prompt(screen: Vector2) -> void:
	if not is_instance_valid(buggy.local_player):
		return
	var player: Node3D = buggy.local_player
	var seat: int = buggy.seat_in_reach(player)
	if seat < 0 or player.get("dying") == true or player.get("match_controls_locked") == true:
		return
	var ready: bool = buggy.can_enter(player, seat)
	var text: String = ["DRIVE", "RIDE", "MAN THE GUN ON"][seat] if ready else "LOCKED"
	if _prompt_seen != seat * 2 + int(ready):
		_prompt_seen = seat * 2 + int(ready)
		_prompt_list = [[_key("interact"), text + "  " + buggy.class_title()]]
	_keys(Vector2(screen.x * 0.5, screen.y * 0.72), _prompt_list, 1.0)


func _draw_hints(screen: Vector2) -> void:
	var at := Vector2(screen.x * 0.5, screen.y - 44)
	if buggy.view.looking_at_dash():
		_keys(at, _dash_list, 1.0)
		return
	if _hints <= 0.0:
		return
	_keys(at, _hint_list, minf(1.0, _hints))


## Bottom right: the speed, how much fuel and engine are left, and what is wrong.
func _draw_card(screen: Vector2) -> void:
	var fade := smoothstep(0.0, 1.0, _shown)
	var right := screen.x - EDGE.x + (1.0 - fade) * 40.0
	var y := screen.y - EDGE.y
	var pulse := 1.0 if Prefs.reduced_flashes() else 0.55 + 0.45 * sin(_clock * 12.0)
	var trouble: String = buggy.status_label()
	var worn: bool = buggy.health < Condition.SMOKES
	if trouble != "" or worn:
		var bad: bool = buggy.is_fuel_empty() or buggy.health < Condition.BURNS
		var said := Glass.calm(trouble) if trouble != "" else "Needs a repair kit"
		Glass.write(_face, Vector2(right, y), said, 18, Color(Glass.RED if bad else Glass.GOLD, fade), 1.0)
		y -= 28.0
	var tone := health_tone(buggy.health)
	if buggy.health < Condition.BURNS:
		tone.a = maxf(pulse, 0.6)
	if _hurt > 0.0 and not Prefs.reduced_flashes():
		tone = tone.lerp(Color.WHITE, _hurt)
	_gauge(right, y - 5.0, "engine", buggy.health / 100.0, tone, fade)
	y -= 25.0
	var fuel: float = buggy.fuel / maxf(buggy.fuel_max, 1.0)
	tone = fuel_tone(fuel * 100.0)
	if buggy.is_fuel_low():
		tone.a = maxf(pulse, 0.72)
	_gauge(right, y - 5.0, "fuel", fuel, tone, fade)
	y -= 25.0
	# The boost is only there while there is something to say about it.
	if _seat == 0 and (buggy.boosting or buggy.boost_wait > 0.0 or buggy.boost < 0.995):
		_gauge(right, y - 5.0, "boost", buggy.boost, Color(ORANGE, maxf(pulse, 0.75)) if buggy.boosting else (Glass.SOFT if buggy.boost_wait > 0.0 or not buggy.boost_ready() else Glass.BLUE), fade)
		y -= 25.0
	if _seat == 2:
		_draw_belt(right, y - 8.0, fade)
		return
	var mph := roundi(absf(buggy.speed) * buggy.MPH)
	if mph != _speed_seen:
		_speed_seen = mph
		_speed_text = str(mph)
	var unit := Glass.write(_face, Vector2(right, y - 4.0), "mph", 21, Color(Glass.SOFT, Glass.SOFT.a * fade), 1.0)
	var red := float(buggy.profile["redline"]) * 0.93 / _dial_top()
	Glass.write(_face, Vector2(right - unit - 8.0, y - 4.0), _speed_text, 62, Color(Glass.INK, fade), 1.0)
	Glass.write(_face, Vector2(right, y - 32.0), gear_label(), 19, Color(Glass.RED if _revs >= red else Glass.SOFT, fade), 1.0, 700)


## The gunner has the rounds there where the driver has the speed.
func _draw_belt(right: float, y: float, fade: float) -> void:
	var mount: Node3D = buggy.model.mount
	if not is_instance_valid(mount.user):
		return
	var rounds: Dictionary = mount.bag()
	var spare := Glass.write(_face, Vector2(right, y), "/ %d" % int(rounds["reserve"]), 24, Color(Glass.SOFT, Glass.SOFT.a * fade), 1.0)
	var few: bool = int(rounds["mag"]) <= int(mount.gun["belt"]) / 5
	Glass.write(_face, Vector2(right - spare - 10.0, y), str(int(rounds["mag"])), 62, Color(Glass.RED if few else Glass.INK, fade), 1.0)
	Glass.write(_face, Vector2(right, y - 62.0), "New belt" if mount.reloading > 0.0 else String(mount.gun["title"]), 19, Color(Glass.SOFT, fade), 1.0, 700)
	if mount.reloading > 0.0:
		Glass.bar(_face, Rect2(right - GAUGE, y - 54.0 + 62.0, GAUGE, 5.0), 1.0 - mount.reloading / float(mount.gun["reload"]), Glass.INK, 1, fade)


func _gauge(right: float, y: float, id: String, share: float, tone: Color, fade: float) -> void:
	Glass.bar(_face, Rect2(right - GAUGE, y - 2.5, GAUGE, 5.0), share, tone, 1, fade)
	var spot := Rect2(right - GAUGE - 32.0, y - 11.0, 22, 22)
	_face.draw_texture_rect(Glass.icon(id), Rect2(spot.position + Vector2(0, 1.5), spot.size), false, Color(0, 0, 0, 0.45 * fade))
	_face.draw_texture_rect(Glass.icon(id), spot, false, Color(1, 1, 1, fade))


## Over the driving card: the station, the song and who made it.
func _draw_song(screen: Vector2) -> void:
	var fade := minf(1.0, minf(_song_left, SONG_TIME - _song_left + 0.2) * 3.0)
	var box := Rect2((screen - Vector2(SONG + EDGE.x, CARD.y + EDGE.y + 64.0)).round(), Vector2(SONG, 56))
	_plate(box, Color(PLATE, PLATE.a * fade))
	var tone: Color = Stations.LIST[buggy.station]["tone"]
	_plate(Rect2(box.position + Vector2(12, 10), Vector2(4, 36)), Color(tone, fade), 2)
	_text(box.position + Vector2(26, 23), Stations.label(buggy.station), 13, Color(tone, fade))
	# While the host talks there is no song, only the station's own name.
	var line := _song[1] if _song[0] == Stations.LIST[buggy.station]["name"] else _song[0] + "  -  " + _song[1]
	var size := 17
	while size > 11 and _wide(line, size, _bold) > box.size.x - 40:
		size -= 1
	_text(box.position + Vector2(26, 45), line.left(64), size, Color(CREAM, fade))


## Plain, then amber when it is low, then red when it is gone.
static func fuel_tone(percent: float) -> Color:
	if percent <= 0.0:
		return RED
	return AMBER if percent < Condition.LOW else CREAM


static func health_tone(percent: float) -> Color:
	if percent < Condition.BURNS:
		return RED
	return AMBER if percent < Condition.SMOKES else Color("63C46B")


## R, N or the gear. Standing still in park or in drive is neutral.
func gear_label() -> String:
	return "N" if buggy.gear == "P" or buggy.gear == "D" else buggy.gear


## The first of the keys an action has.
func _short(action: String) -> String:
	return _key(action).get_slice(" / ", 0)


func _draw_seat_card(screen: Vector2) -> void:
	var box := Rect2(Vector2(screen.x - EDGE.x - 146, buggy.seat_card_top).round(), Vector2(146, 44))
	_plate(box, PLATE)
	var seats: int = buggy.seat_count()
	for i in seats:
		var at := box.position + Vector2((14 if seats > 1 else 25) + i * 22, 11)
		var mine := i == mini(_seat, 1)
		var taken: bool = not buggy.seat_free(i)
		var tone := YELLOW if mine else (TEAL if taken else Color(1, 1, 1, 0.22))
		_plate(Rect2(at + Vector2(3, 0), Vector2(12, 13)), tone, 4)
		_plate(Rect2(at + Vector2(0, 13), Vector2(18, 8)), tone, 3)
	_text(box.position + Vector2(66, 29), _seat_text, 21, Color.WHITE.lerp(YELLOW, _seat_flash))


func _draw_menu(screen: Vector2, size: float) -> void:
	var goal := Vector2(screen.x * 0.5 + 120, screen.y * 0.52)
	var camera: Camera3D = buggy.view.camera
	var dash: Vector3 = buggy.view.dash_point()
	if not camera.is_position_behind(dash):
		goal = camera.unproject_position(dash) / size + Vector2(-MENU.x * 0.5, -MENU.y - 40)
	goal = goal.clamp(Vector2(24, 60), Vector2(screen.x - MENU.x - 24, maxf(60.0, screen.y - MENU.y - CARD.y - 40)))
	_menu_at = goal if not _menu_at.is_finite() else _menu_at.lerp(goal, 0.25)
	var grown := smoothstep(0.0, 1.0, _menu_grow)
	var box := Rect2((_menu_at + Vector2(0, 14 * (1.0 - grown))).round(), MENU)
	_face.modulate.a = 1.0
	_plate(box, Color(PLATE_DARK, PLATE_DARK.a * grown))
	_text(box.position + Vector2(18, 30), "Dashboard", 18, Color(Glass.SOFT, grown))
	var rows: Array = buggy.dash_options(mini(_seat, 1))
	for i in rows.size():
		var line := Rect2(box.position + Vector2(10, 42 + i * 38), Vector2(MENU.x - 20, 34))
		var here := i == row
		if here:
			_plate(line, Color(1, 1, 1, 0.94 * grown), 12)
		if i == 0 and buggy.hotwire_progress() > 0.0:
			_plate(Rect2(line.position + Vector2(0, 28), Vector2(maxf(8.0, line.size.x * buggy.hotwire_progress()), 6)), RED, 3)
		var ink := INK if here else Color.WHITE
		var usable: bool = rows[i][3]
		_text(line.position + Vector2(12, 24), Glass.calm(rows[i][1]), 18, Color(ink, grown))
		_text(line.position + Vector2(line.size.x - 12, 24), Glass.calm(rows[i][2]), 17, Color(ink if here else CREAM, grown * (1.0 if usable else 0.55)), 1)
	var help := "D-pad to choose, A to use, B to close" if _with_pad else "Wheel to choose, click to use, F to close"
	_text(box.position + Vector2(MENU.x * 0.5, MENU.y - 14), help, 13, Color(1, 1, 1, 0.62 * grown), 2, _plain)


func _key(action: String) -> String:
	var label := Settings.pad_binding_label(action, Settings.values) if _with_pad else Settings.binding_label(action, Settings.values)
	return label.to_upper()


## A row of keys with what they do, centred on a point.
func _keys(at: Vector2, list: Array, fade: float) -> void:
	var width := -22.0
	for item: Array in list:
		width += Glass.key_wide(item[0], 15) + 8.0 + Glass.wide(Glass.calm(item[1]), 17) + 22.0
	var x := roundf(at.x - width * 0.5)
	_plate(Rect2(x - 18, at.y - 20, width + 36, 40), Color(PLATE, PLATE.a * fade), 20)
	for item: Array in list:
		x += Glass.key(_face, Vector2(x, at.y), item[0], 15, fade) + 8.0
		x += Glass.write(_face, Vector2(x, at.y + 6.0), Glass.calm(item[1]), 17, Color(1, 1, 1, fade), 0.0, 600, false) + 22.0


func _tag(at: Vector2, text: String, tone: Color, fade: float) -> void:
	text = Glass.calm(text)
	var width := Glass.wide(text, 19) + 40.0
	_plate(Rect2((at - Vector2(width * 0.5, 20)).round(), Vector2(width, 40)), Color(PLATE, PLATE.a * fade), 20)
	Glass.write(_face, at + Vector2(0, 7), text, 19, Color(tone, fade), 0.5, 600, false)


func _plate(box: Rect2, color: Color, corner := 18) -> void:
	_skin.bg_color = color
	_skin.set_corner_radius_all(corner)
	_face.draw_style_box(_skin, box)


## Sides: 0 starts at the point, 1 ends there and 2 is centred on it.
func _text(at: Vector2, text: String, size: int, color: Color, side := 0, font: Font = null) -> void:
	font = font if font else _bold
	if side > 0:
		at.x -= _wide(text, size, font) * (1.0 if side == 1 else 0.5)
	at = at.round()
	if Settings.get_value("high_contrast") and color.get_luminance() > 0.4:
		_face.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0.08, 0.07, 0.1, color.a))
	_face.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _wide(text: String, size: int, font: Font) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
