extends CanvasLayer
## Driving readouts, the seat card and the dashboard menu, for the player on this computer.
## Everything is drawn by one control, so there is nothing to lay out and little to pay for.

const Prefs := preload("res://scripts/hud_preferences.gd")
const PLATE := Color(0.045, 0.07, 0.10, 0.72)  # As in hud_backing.gd.
const PLATE_DARK := Color(0.045, 0.07, 0.10, 0.90)
const CREAM := Color("FFF4D6")
const DIM := Color(1, 1, 1, 0.38)
const YELLOW := Color("F7B317")
const RED := Color("FF4A5E")
const TEAL := Color("1AA6B8")
const INK := Color("1D1622")
const CARD := Vector2(400, 184)
const TITLE := 26.0  # The strip across the card with the name of the vehicle.
const MENU := Vector2(330, 236)
const HINT_TIME := 7.0
const NOTE_TIME := 1.8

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
var _seat_flash := 0.0
var _menu_at := Vector2.INF
var _menu_grow := 0.0
var _with_pad := false
var _clock := 0.0


func _ready() -> void:
	layer = 6
	_bold = _font(750)
	_plain = _font(600)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_all)
	add_child(_face)


func begin(seat: int) -> void:
	_seat = seat
	_hints = HINT_TIME
	_seat_flash = 1.0
	is_open = false
	row = 0


func end() -> void:
	_seat = -1
	_note_left = 0.0
	is_open = false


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
	row = posmod(row + by, 4)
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
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_with_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_with_pad = false


func _process(delta: float) -> void:
	_clock += delta
	_hints = maxf(0.0, _hints - delta)
	_note_left = maxf(0.0, _note_left - delta)
	_seat_flash = maxf(0.0, _seat_flash - delta * 1.6)
	_menu_grow = move_toward(_menu_grow, 1.0 if is_open else 0.0, delta * 9.0)
	_face.queue_redraw()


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
	_keys(Vector2(screen.x * 0.5, screen.y * 0.72), [[_key("interact"), text + "  " + buggy.class_title()]], 1.0)


func _draw_hints(screen: Vector2) -> void:
	var at := Vector2(screen.x * 0.5, screen.y - 44)
	if buggy.view.looking_at_dash():
		_keys(at, [["X" if _with_pad else "F", "DASHBOARD"]], 1.0)
		return
	if _hints <= 0.0:
		return
	var list := [["X" if _with_pad else "F", "DASHBOARD"], [_key("toggle_camera_view"), "VIEW"]]
	if buggy.seat_count() > 1:
		list.push_front(["Y" if _with_pad else "1  2", "SEATS"])
	_keys(at, list, minf(1.0, _hints))


## Bottom right: speed, gear, boost, dashboard lights, fuel and the keys.
func _draw_card(screen: Vector2) -> void:
	var driver := _seat == 0
	var box := Rect2((screen - CARD - Vector2(24, 20)).round(), CARD)
	_plate(box, PLATE)
	var x := box.position.x + 16
	var right := box.end.x - 16
	_plate(Rect2(box.position, Vector2(CARD.x, TITLE)), Color(0.045, 0.07, 0.10, 0.85))
	_plate(Rect2(x, box.position.y + 7, 4, 13), YELLOW, 2)
	_text(Vector2(x + 12, box.position.y + 19), buggy.class_title(), 17, YELLOW)
	_text(Vector2(right, box.position.y + 18), String(buggy.body.surface).to_upper(), 13, CREAM, 1, _plain)
	var y := box.position.y + TITLE
	# Speed.
	_text(Vector2(x + 84, y + 50), str(roundi(absf(buggy.speed) * buggy.MPH)), 48, Color.WHITE, 1)
	_text(Vector2(x + 92, y + 49), "MPH", 17, CREAM)
	# Gear, and whether the tail is out.
	var sliding: bool = buggy.drifting()
	_plate(Rect2(right - 150, y + 14, 96, 38), TEAL if sliding else Color(1, 1, 1, 0.08), 6)
	_text(Vector2(right - 102, y + 40), "DRIFT", 18, Color.WHITE if sliding else DIM, 2)
	_plate(Rect2(right - 44, y + 14, 44, 38), YELLOW, 6)
	_text(Vector2(right - 22, y + 42), buggy.gear, 25, INK, 2)
	# Boost.
	var ready: bool = buggy.boosting or buggy.boost >= buggy.BOOST_LEAST
	_text(Vector2(x, y + 77), "BOOST", 14, CREAM if ready else DIM)
	var track := Rect2(x + 62, y + 66, right - x - 62, 12)
	_plate(track, Color(1, 1, 1, 0.16), 5)
	if buggy.boost > 0.02:
		_plate(Rect2(track.position, Vector2(maxf(10.0, track.size.x * buggy.boost), track.size.y)), YELLOW if buggy.boosting else (TEAL if ready else RED), 5)
	# Lights on the dashboard.
	var running: bool = buggy.engine == 3
	var busy: bool = buggy.engine in [1, 2]
	var pulse := 1.0 if Prefs.reduced_flashes() else 0.55 + 0.45 * sin(_clock * 12.0)
	var middle := y + 101
	_engine_icon(Vector2(x + 13, middle), RED if buggy.fuel <= 0.0 else (Color(YELLOW, pulse) if busy else (YELLOW if running else DIM)))
	_lamp_icon(Vector2(x + 54, middle), (Color("7FC4FF") if buggy.high_beam else YELLOW) if buggy.lights_on else DIM)
	_lock_icon(Vector2(x + 91, middle), YELLOW if buggy.locked else DIM, buggy.locked)
	_radio_icon(Vector2(x + 127, middle), YELLOW if buggy.radio_on else DIM)
	# Fuel.
	var share: float = buggy.fuel / 100.0
	var low := share < 0.15
	var tone := (Color(RED, pulse) if low else CREAM)
	_pump_icon(Vector2(right - 134, middle), tone)
	_plate(Rect2(right - 114, middle - 5, 62, 10), Color(1, 1, 1, 0.16), 4)
	if share > 0.01:
		_plate(Rect2(right - 114, middle - 5, maxf(6.0, 62.0 * share), 10), RED if low else YELLOW, 4)
	_text(Vector2(right, middle + 6), "%d%%" % ceili(buggy.fuel), 16, tone, 1)
	# Keys.
	_face.draw_rect(Rect2(x, y + 121, right - x, 1), Color(1, 1, 1, 0.16))
	var list := [["RIGHT" if _with_pad else "L", "Lights"]]
	if driver:
		list.append(["LEFT" if _with_pad else "H", "Horn"])
		list.append([_short("jump"), "Drift"])
		list.append(["RB" if _with_pad else _short("sprint"), "Boost"])
	list.append([_short("interact"), "Exit"])
	_card_keys(Rect2(x, y + 122, right - x, CARD.y - TITLE - 122), list)


## The first of the keys an action has.
func _short(action: String) -> String:
	return _key(action).get_slice(" / ", 0)


## Small keys across the card. Long names shrink them all to fit.
func _card_keys(box: Rect2, list: Array) -> void:
	var size := 13
	var wide := INF
	while wide > box.size.x and size > 8:
		wide = -12.0
		for item: Array in list:
			wide += _wide(item[0], size, _bold) + 10 + 5 + _wide(item[1], size, _plain) + 12
		if wide > box.size.x:
			size -= 1
	var x := box.position.x + maxf(0.0, (box.size.x - wide) * 0.5)
	var y := box.position.y + box.size.y * 0.5
	for item: Array in list:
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
	_text(box.position + Vector2(66, 29), "Seat %d" % (_seat + 1), 21, Color.WHITE.lerp(YELLOW, _seat_flash))


func _draw_menu(screen: Vector2, size: float) -> void:
	var goal := Vector2(screen.x * 0.5 + 120, screen.y * 0.52)
	var camera: Camera3D = buggy.view.camera
	var dash: Vector3 = buggy.view.dash_point()
	if not camera.is_position_behind(dash):
		goal = camera.unproject_position(dash) / size + Vector2(-MENU.x * 0.5, -MENU.y - 40)
	goal = goal.clamp(Vector2(24, 60), Vector2(screen.x - MENU.x - 24, screen.y - MENU.y - CARD.y - 40))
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
	_face.draw_rect(Rect2(at + Vector2(-7.5, -8), Vector2(8, 6)), Color(0.045, 0.07, 0.10, 0.95))
	_face.draw_rect(Rect2(at + Vector2(-12, 9), Vector2(17, 2.5)), color)
	_face.draw_polyline(PackedVector2Array([at + Vector2(3, 0), at + Vector2(6, 1), at + Vector2(6, 7), at + Vector2(9.5, 7), at + Vector2(9.5, -4), at + Vector2(5.5, -9)]), color, 1.8, true)
