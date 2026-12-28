extends CanvasLayer
## Driving readouts, the seat card and the dashboard menu, for the player on this computer.
## Everything is drawn by one control, so there is nothing to lay out and little to pay for.

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const Stations := preload("res://scripts/radio/radio_stations.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const PLATE := Color(UiKit.PLATE, 0.72)  # As in hud_backing.gd.
const PLATE_DARK := Color(UiKit.PLATE, 0.90)
const CREAM := UiKit.INK
const DIM := Color(1, 1, 1, 0.38)
const YELLOW := UiKit.AMBER
const RED := Color("FF4A5E")
const TEAL := Color("1AA6B8")
const INK := Color("1D1622")
const AMBER := Color("FFA51F")
const ORANGE := Color("FF7A2E")
const TRACK := Color(1, 1, 1, 0.16)
const CARD := Vector2(400, 222)
## The rev counter: an arc from lower left over the top to lower right.
const DIAL := 49.0
const DIAL_FROM := 0.75 * PI
const DIAL_SWEEP := 1.5 * PI
const DIAL_NOTCHES := 18
const GROUND_NAMES := {"asphalt": "ASPHALT", "dirt": "DIRT", "sand": "SAND", "grass": "GRASS", "rock": "ROCK"}
const TITLE := 26.0  # The strip across the card with the name of the vehicle.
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
var _fuel_seen := -1
var _fuel_text := ""
var _seat_text := ""
var _card_list: Array = []
var _card_size := 13
var _card_wide := 0.0
var _hint_list: Array = []
var _dash_list: Array = []
var _prompt_list: Array = []
var _prompt_seen := -1


func _ready() -> void:
	layer = 6
	_bold = _font(750)
	_plain = _font(600)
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
	_seat_text = "Seat %d" % (seat + 1)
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
	row = 0 if _seat == 0 else 1
	WorldSfx.play_2d("ui_click", -14.0)


func close() -> void:
	is_open = false
	WorldSfx.play_2d("ui_hover", -14.0)


func step(by: int) -> void:
	row = posmod(row + by, buggy.dash_options(_seat).size())
	WorldSfx.play_2d("ui_hover", -14.0)


func choose() -> void:
	var option: Array = buggy.dash_options(_seat)[row]
	if not option[3]:
		if _seat != 0:
			note("ONLY THE DRIVER CAN DO THAT")
		return
	WorldSfx.play_2d("ui_click", -12.0)
	var said: String = buggy.use_dash(option[0], buggy.occupant(_seat))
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
	_card_list = [["RIGHT" if _with_pad else "L", "Lights"]]
	if _seat == 0:
		_card_list.append(["LEFT" if _with_pad else "H", "Horn"])
		_card_list.append([_short("jump"), "Drift"])
		_card_list.append(["RB" if _with_pad else _short("sprint"), "Boost"])
	_card_list.append([_short("interact"), "Exit"])
	# Long names shrink them all to fit.
	_card_size = 14
	_card_wide = INF
	while _card_wide > CARD.x - 32.0 and _card_size > 8:
		_card_size -= 1
		_card_wide = -12.0
		for item: Array in _card_list:
			_card_wide += _wide(item[0], _card_size, _bold) + 10 + 5 + _wide(item[1], _card_size, _plain) + 12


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
	var text := ("DRIVE" if seat == 0 else "RIDE") if ready else "LOCKED"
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


## Bottom right: revs and gear, speed, boost, health, dashboard lights, fuel and the keys.
func _draw_card(screen: Vector2) -> void:
	var slide := (1.0 - smoothstep(0.0, 1.0, _shown)) * 60.0
	var box := Rect2((screen - CARD - Vector2(24.0 - slide, 20.0)).round(), CARD)
	_plate(box, PLATE)
	var x := box.position.x + 16
	var right := box.end.x - 16
	_plate(Rect2(box.position, Vector2(CARD.x, TITLE)), Color(UiKit.PLATE, 0.85))
	_plate(Rect2(x, box.position.y + 7, 4, 13), YELLOW, 2)
	_text(Vector2(x + 12, box.position.y + 19), buggy.class_title(), 17, YELLOW)
	var y := box.position.y + TITLE
	var pulse := 1.0 if Prefs.reduced_flashes() else 0.55 + 0.45 * sin(_clock * 12.0)
	# What is wrong with the engine, or else what the road is made of.
	var trouble: String = buggy.status_label()
	if trouble == "":
		_text(Vector2(right, box.position.y + 18), GROUND_NAMES.get(buggy.body.surface, "ROAD"), 13, CREAM, 1, _plain)
	else:
		var bad: bool = buggy.is_fuel_empty() or buggy.health < Condition.BURNS
		_text(Vector2(right, box.position.y + 18), trouble, 13, RED if bad else AMBER, 1)
	_draw_dial(Vector2(x + 54, y + 63), pulse)
	var left := x + 126
	# Speed.
	var mph := roundi(absf(buggy.speed) * buggy.MPH)
	if mph != _speed_seen:
		_speed_seen = mph
		_speed_text = str(mph)
	_text(Vector2(left + 84, y + 52), _speed_text, 50, Color.WHITE, 1)
	_text(Vector2(left + 92, y + 51), "MPH", 17, CREAM)
	# Whether the tail is out.
	var sliding: bool = buggy.drifting()
	_plate(Rect2(right - 84, y + 20, 84, 32), TEAL if sliding else Color(1, 1, 1, 0.08), 6)
	_text(Vector2(right - 42, y + 42), "DRIFT", 17, Color.WHITE if sliding else DIM, 2)
	_draw_boost(left, right, y + 64, pulse)
	_draw_health(left, right, y + 98, pulse)
	# Lights on the dashboard.
	var running: bool = buggy.engine == 3
	var busy: bool = buggy.engine == 1 or buggy.engine == 2
	var middle := y + 145
	_engine_icon(Vector2(x + 13, middle), RED if buggy.is_fuel_empty() else (Color(YELLOW, pulse) if busy else (YELLOW if running else DIM)))
	var beam := (Color("7FC4FF") if buggy.high_beam else YELLOW) if buggy.lights_on else DIM
	_lamp_icon(Vector2(x + 54, middle), beam)
	_text(Vector2(x + 72, middle + 5), ("HIGH" if buggy.high_beam else "ON") if buggy.lights_on else "OFF", 13, beam)
	_lock_icon(Vector2(x + 127, middle), YELLOW if buggy.locked else DIM, buggy.locked)
	_radio_icon(Vector2(x + 163, middle), YELLOW if buggy.radio_on else DIM)
	# Fuel.
	var tone := fuel_tone(buggy.fuel / maxf(buggy.fuel_max, 1.0) * 100.0)
	if buggy.is_fuel_low():
		tone.a = maxf(pulse, 0.72)
	_pump_icon(Vector2(right - 134, middle), tone)
	_bar(Rect2(right - 114, middle - 5, 62, 10), buggy.fuel / maxf(buggy.fuel_max, 1.0), tone)
	var percent := ceili(buggy.fuel)
	if percent != _fuel_seen:
		_fuel_seen = percent
		_fuel_text = "%d%%" % percent if percent > 0 else "EMPTY"
	_text(Vector2(right, middle + 6), _fuel_text, 16 if percent > 0 else 13, tone, 1)
	# Keys.
	_face.draw_rect(Rect2(x, y + 165, right - x, 1), TRACK)
	_card_keys(Rect2(x, y + 166, right - x, CARD.y - TITLE - 166))


## Over the driving card: the station, the song and who made it.
func _draw_song(screen: Vector2) -> void:
	var fade := minf(1.0, minf(_song_left, SONG_TIME - _song_left + 0.2) * 3.0)
	var box := Rect2((screen - Vector2(CARD.x + 24.0, CARD.y + 20.0 + 64.0)).round(), Vector2(CARD.x, 56))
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


## The revs round the gear, with the redline marked in red. It turns red as they reach it.
func _draw_dial(at: Vector2, pulse: float) -> void:
	var red: float = float(buggy.profile["redline"]) * 0.93 / _dial_top()
	var revs := clampf(_revs, 0.0, 1.0)
	var hot := revs >= red
	var mark := DIAL_FROM + DIAL_SWEEP * red
	_face.draw_arc(at, DIAL, DIAL_FROM, mark, 40, TRACK, 11.0, true)
	_face.draw_arc(at, DIAL, mark, DIAL_FROM + DIAL_SWEEP, 10, Color(RED, 0.45), 11.0, true)
	if revs > 0.01:
		_face.draw_arc(at, DIAL, DIAL_FROM, DIAL_FROM + DIAL_SWEEP * minf(revs, red), 40, ORANGE if buggy.boosting else YELLOW, 11.0, true)
	if hot:
		_face.draw_arc(at, DIAL, mark, DIAL_FROM + DIAL_SWEEP * revs, 10, RED, 11.0, true)
	# Notches cut the arc into blocks.
	for i in range(1, DIAL_NOTCHES):
		var way := Vector2.from_angle(DIAL_FROM + DIAL_SWEEP * i / DIAL_NOTCHES)
		_face.draw_line(at + way * (DIAL - 7.0), at + way * (DIAL + 7.0), PLATE_DARK, 2.0, true)
	_text(at + Vector2(0, 16), gear_label(), 46, Color(RED, maxf(pulse, 0.6)) if hot else Color.WHITE, 2)
	_text(at + Vector2(0, 46), "RPM", 12, RED if hot else DIM, 2)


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


## What the boost is doing, in one word.
func boost_label() -> String:
	if buggy.boosting:
		return "ACTIVE"
	if buggy.boost_wait > 0.0:
		return "COOLDOWN"
	return "READY" if buggy.boost_ready() else "CHARGING"


func _draw_boost(left: float, right: float, y: float, pulse: float) -> void:
	var tone := TEAL
	if buggy.boosting:
		tone = Color(ORANGE, maxf(pulse, 0.75))
	elif buggy.boost_wait > 0.0:
		tone = RED
	elif not buggy.boost_ready():
		tone = Color(TEAL, 0.55)
	_text(Vector2(left, y + 11), "BOOST", 14, CREAM)
	_text(Vector2(right, y + 11), boost_label(), 14, DIM if tone.a < 0.6 else tone.lightened(0.25), 1)
	var track := Rect2(left, y + 16, right - left, 11)
	_bar(track, buggy.boost, tone)
	# It needs this much to start.
	_face.draw_rect(Rect2(track.position.x + track.size.x * float(buggy.BOOST_LEAST), track.position.y, 2, track.size.y), PLATE_DARK)


func _draw_health(left: float, right: float, y: float, pulse: float) -> void:
	var tone := health_tone(buggy.health)
	if buggy.health < Condition.BURNS:
		tone.a = maxf(pulse, 0.6)
	if _hurt > 0.0 and not Prefs.reduced_flashes():
		tone = tone.lerp(Color.WHITE, _hurt)
	_text(Vector2(left, y + 13), "ENGINE", 14, CREAM)
	_bar(Rect2(left + 66, y + 3, right - left - 66, 10), buggy.health / 100.0, tone)


func _bar(track: Rect2, share: float, tone: Color) -> void:
	_plate(track, TRACK, 4)
	if share > 0.01:
		track.size.x = maxf(8.0, track.size.x * share)
		_plate(track, tone, 4)


## The first of the keys an action has.
func _short(action: String) -> String:
	return _key(action).get_slice(" / ", 0)


## Small keys across the card.
func _card_keys(box: Rect2) -> void:
	var size := _card_size
	var x := box.position.x + maxf(0.0, (box.size.x - _card_wide) * 0.5)
	var y := box.position.y + box.size.y * 0.5
	for item: Array in _card_list:
		var cap := _wide(item[0], size, _bold) + 10
		_plate(Rect2(x, y - 9, cap, 18), CREAM, 4)
		_text(Vector2(x + cap * 0.5, y + size * 0.36), item[0], size, INK, 2, _bold)
		_text(Vector2(x + cap + 5, y + size * 0.36), item[1], size, Color.WHITE, 0, _plain)
		x += cap + 5 + _wide(item[1], size, _plain) + 12


func _draw_seat_card(screen: Vector2) -> void:
	var box := Rect2(Vector2(screen.x - 24 - 146, buggy.seat_card_top).round(), Vector2(146, 44))
	_plate(box, PLATE)
	var seats: int = buggy.seat_count()
	for i in seats:
		var at := box.position + Vector2((14 if seats > 1 else 25) + i * 22, 11)
		var mine := i == _seat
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
	_text(box.position + Vector2(18, 30), "DASHBOARD", 17, Color(YELLOW, grown))
	var rows: Array = buggy.dash_options(_seat)
	for i in rows.size():
		var line := Rect2(box.position + Vector2(10, 42 + i * 38), Vector2(MENU.x - 20, 34))
		var here := i == row
		if here:
			_plate(line, Color(YELLOW, grown), 6)
		if i == 0 and buggy.hotwire_progress() > 0.0:
			_plate(Rect2(line.position + Vector2(0, 28), Vector2(maxf(8.0, line.size.x * buggy.hotwire_progress()), 6)), RED, 3)
		var ink := INK if here else Color.WHITE
		var usable: bool = rows[i][3]
		_text(line.position + Vector2(12, 24), rows[i][1], 19, Color(ink, grown))
		_text(line.position + Vector2(line.size.x - 12, 24), rows[i][2], 18, Color(ink if here else CREAM, grown * (1.0 if usable else 0.55)), 1)
	var help := "D-PAD  CHOOSE     A  USE     B  CLOSE" if _with_pad else "WHEEL  CHOOSE     CLICK  USE     F  CLOSE"
	_text(box.position + Vector2(MENU.x * 0.5, MENU.y - 14), help, 13, Color(1, 1, 1, 0.62 * grown), 2)


func _key(action: String) -> String:
	var label := Settings.pad_binding_label(action, Settings.values) if _with_pad else Settings.binding_label(action, Settings.values)
	return label.to_upper()


## A row of keys with what they do, centred on a point.
func _keys(at: Vector2, list: Array, fade: float) -> void:
	var width := -22.0
	for item: Array in list:
		width += _wide(item[0], 15, _bold) + 16 + 8 + _wide(item[1], 15, _plain) + 22
	var x := roundf(at.x - width * 0.5)
	_plate(Rect2(x - 14, at.y - 18, width + 28, 36), Color(PLATE, PLATE.a * fade))
	for item: Array in list:
		var wide := _wide(item[0], 15, _bold) + 16
		_plate(Rect2(x, at.y - 11, wide, 22), Color(CREAM, fade), 5)
		_text(Vector2(x + wide * 0.5, at.y + 5.5), item[0], 15, Color("1D1622", fade), 2, _bold)
		_text(Vector2(x + wide + 8, at.y + 5.5), item[1], 15, Color(1, 1, 1, fade), 0, _plain)
		x += wide + 8 + _wide(item[1], 15, _plain) + 22


func _tag(at: Vector2, text: String, tone: Color, fade: float) -> void:
	var width := _wide(text, 20, _bold) + 32
	_plate(Rect2((at - Vector2(width * 0.5, 19)).round(), Vector2(width, 38)), Color(PLATE, PLATE.a * fade))
	_text(at + Vector2(0, 7), text, 20, Color(tone, fade), 2)


func _plate(box: Rect2, color: Color, corner := 8) -> void:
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


func _font(weight: int) -> Font:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
	font.font_weight = weight
	return font


# Icons, each about 26 pixels wide around its middle

func _shape(at: Vector2, points: Array, color: Color) -> void:
	var outline := PackedVector2Array()
	for p: Vector2 in points:
		outline.append(at + p)
	_face.draw_colored_polygon(outline, color)


func _engine_icon(at: Vector2, color: Color) -> void:
	_shape(at, [Vector2(-9, -5), Vector2(-4, -5), Vector2(-4, -5.1), Vector2(5, -5), Vector2(8, -2), Vector2(8, 8), Vector2(-3, 8), Vector2(-6, 5), Vector2(-9, 5)], color)
	_face.draw_rect(Rect2(at + Vector2(-5, -10), Vector2(9, 2.5)), color)
	_face.draw_rect(Rect2(at + Vector2(-2, -8), Vector2(3, 4)), color)
	_face.draw_rect(Rect2(at + Vector2(-13, -4), Vector2(2.5, 8)), color)
	_face.draw_rect(Rect2(at + Vector2(-11, -1.2), Vector2(3, 2.5)), color)
	_face.draw_rect(Rect2(at + Vector2(9.5, -2), Vector2(3, 9)), color)


func _lamp_icon(at: Vector2, color: Color) -> void:
	var bowl: Array[Vector2] = [Vector2(1, -9)]
	for i in 9:
		var turn := -PI * 0.5 + PI * i / 8.0
		bowl.append(Vector2(2 + cos(turn) * 10, sin(turn) * 9))
	bowl.append(Vector2(1, 9))
	_shape(at, bowl, color)
	for i in 4:
		_face.draw_line(at + Vector2(-3, -7 + i * 4.6), at + Vector2(-12, -5 + i * 4.6), color, 2.0, true)


func _lock_icon(at: Vector2, color: Color, shut: bool) -> void:
	_plate(Rect2(at + Vector2(-8, -1), Vector2(16, 12)), color, 3)
	var hang := Vector2(0, -2) if shut else Vector2(0, -5)
	_face.draw_arc(at + hang, 5.5, PI, TAU, 14, color, 2.4, true)
	_face.draw_line(at + hang + Vector2(-5.5, 0), at + Vector2(-5.5, 0), color, 2.4)
	if shut:
		_face.draw_line(at + hang + Vector2(5.5, 0), at + Vector2(5.5, 0), color, 2.4)


func _radio_icon(at: Vector2, color: Color) -> void:
	# A note.
	_face.draw_circle(at + Vector2(-5, 7), 3.8, color, true, -1.0, true)
	_face.draw_circle(at + Vector2(6, 5), 3.8, color, true, -1.0, true)
	_shape(at, [Vector2(-3, -7), Vector2(9.8, -10), Vector2(9.8, -5.5), Vector2(-3, -2.5)], color)
	_face.draw_line(at + Vector2(-2.2, 7), at + Vector2(-2.2, -6), color, 2.0)
	_face.draw_line(at + Vector2(8.8, 5), at + Vector2(8.8, -8), color, 2.0)


func _pump_icon(at: Vector2, color: Color) -> void:
	_plate(Rect2(at + Vector2(-10, -11), Vector2(13, 21)), color, 2)
	_face.draw_rect(Rect2(at + Vector2(-7.5, -8), Vector2(8, 6)), Color(UiKit.PLATE, 0.95))
	_face.draw_rect(Rect2(at + Vector2(-12, 9), Vector2(17, 2.5)), color)
	_face.draw_polyline(PackedVector2Array([at + Vector2(3, 0), at + Vector2(6, 1), at + Vector2(6, 7), at + Vector2(9.5, 7), at + Vector2(9.5, -4), at + Vector2(5.5, -9)]), color, 1.8, true)
