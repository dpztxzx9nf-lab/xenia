extends CanvasLayer
## What a hideout has the player look at up close: a note on the wall, the ring of the lookout's
## firefinder, and the dial of a padlock. One at a time. It is all drawn by hand, and works the same
## with keys, the mouse and a controller.

signal tried(number: int)  # The shackle of the lock was pulled at this number.
signal spelled(word: String)  # The same for a lock with letters.
signal dialled(numbers: Array[int])  # The wheel of a strongroom was tried after these.
signal closed

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const Pins := preload("res://scripts/world_gen/map_pins.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Flags := preload("res://scripts/hideouts/signal_flags.gd")
const Box := preload("res://scripts/audio/sound_box.gd")

enum Mode { SHUT, NOTE, RING, DIAL, SAFE, BOARD, FLAGS, WORD }

const PAPER := Color("e8dfc6")
const PENCIL := Color("3a3a40")
const BRASS := Color("c9a24c")
const STEEL := Color("8a939c")
const MAP_LAND := Color("dfe3c2")
const RANGE := 5700.0  # Metres from the middle of the ring's map to its rim.
const TURN := 38.0  # Degrees a second with the keys,
const TURN_FAST := 110.0  # and once they have been held a while.
const REPEAT := 0.17
const MARKS := 100  # Round the dial of a strongroom.
const BACKLASH := 2.0  # Marks that it has to go back before that counts as turning the other way.

var mode := Mode.SHUT
var bearing := 0.0  # Where the sight points, in degrees from north.
var digits: Array[int] = [0, 0, 0]
var letters: Array[int] = [0, 0, 0, 0]  # On a lock with letters, from A.
var wheel := 0
## The strongroom's dial: where it stands, and the numbers at which it was turned back.
var stand := 0.0
var caught: Array[int] = []

var _player: CharacterBody3D
var _page: Control
var _title := ""
var _lines := PackedStringArray()
var _rows: Array[Array] = []
var _middle := Vector2.ZERO  # Of the ring's map, in world metres.
var _roads: Array[PackedVector2Array] = []
var _mouse_before := Input.MOUSE_MODE_CAPTURED
var _fresh := false  # The press that opened this is over.
var _wait := 0.0
var _turning := 0.0
var _slack := 0.0  # The shackle jumps and falls back.
var _voice: AudioStreamPlayer
var _dragging := false
var _way := 0.0  # Which way the dial goes, and
var _furthest := 0.0  # how far it got that way.
var _gone := 0.0


func setup(player: CharacterBody3D) -> void:
	name = "HideoutPanel"
	layer = 30
	visible = false
	_player = player


func _ready() -> void:
	_page = Control.new()
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_STOP
	_page.draw.connect(_draw_page)
	_page.gui_input.connect(_on_mouse)
	add_child(_page)
	if not WorldSfx.silent:
		_voice = AudioStreamPlayer.new()
		_voice.bus = WorldSfx.effects_bus()
		_voice.volume_db = -9.0
		add_child(_voice)
	set_process(false)


func is_open() -> bool:
	return mode != Mode.SHUT


func show_note(title: String, lines: PackedStringArray) -> void:
	_title = title
	_lines = lines
	_open(Mode.NOTE)
	_sound("wrap")


## `middle` is where the instrument stands, in world metres.
func show_ring(middle: Vector2) -> void:
	_middle = middle
	if _roads.is_empty():
		_trace_roads()
	_open(Mode.RING)
	_sound("click")


## Strips on a rack: `rows` of a flight's number, its hangar, when it was due and when it left.
func show_board(title: String, rows: Array[Array]) -> void:
	_title = title
	_rows = rows
	_open(Mode.BOARD)
	_sound("wrap")


func show_dial() -> void:
	_open(Mode.DIAL)
	_sound("clink")


## A lock like it, with four letters.
func show_word() -> void:
	wheel = 0
	_open(Mode.WORD)
	_sound("clink")


## The card of the signal flags, all of them.
func show_flags(title: String) -> void:
	_title = title
	_open(Mode.FLAGS)
	_sound("wrap")


func show_safe() -> void:
	clear_safe()
	stand = 0.0
	_open(Mode.SAFE)
	_sound("click")


func clear_safe() -> void:
	caught.clear()
	_way = 0.0
	_gone = 0.0
	_furthest = 0.0


## So many marks, up if it is more than none: that is the dial turned to the left. Turning back catches the number it stood at.
func roll(marks: float) -> void:
	var was := roundi(stand)
	stand = fposmod(stand + marks, MARKS)
	_gone += marks
	if roundi(stand) != was:
		_sound("tick", -16.0)
	if _way == 0.0:
		if absf(_gone) >= BACKLASH:
			_way = signf(_gone)
			_furthest = _gone
	elif (_gone - _furthest) * _way >= 0.0:
		_furthest = _gone
	elif absf(_gone - _furthest) >= BACKLASH:
		if caught.size() >= 2:
			caught.clear()  # Once too often. It starts from the beginning.
		else:
			caught.append(posmod(roundi(stand - (_gone - _furthest)), MARKS))
			_sound("latch", -12.0)
		_way = -_way
		_furthest = _gone
	_page.queue_redraw()


## The numbers so far, with the one that it stands at last.
func numbers() -> Array[int]:
	var all := caught.duplicate()
	all.append(roundi(stand) % MARKS)
	return all


func _open(as_what: Mode) -> void:
	if mode == Mode.SHUT:
		_mouse_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_player.overlay_locked = true
	mode = as_what
	visible = true
	_fresh = false
	_wait = 0.0
	_slack = 0.0
	_dragging = false
	set_process(true)
	_page.queue_redraw()


func close() -> void:
	if mode == Mode.SHUT:
		return
	mode = Mode.SHUT
	visible = false
	set_process(false)
	if is_instance_valid(_player):
		_player.overlay_locked = false
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not Boot.map_open:
		Input.mouse_mode = _mouse_before
	closed.emit()


func _exit_tree() -> void:
	close()


## The use key, while this is open: it pulls the lock, and puts the rest away. On a controller that is A,
## as the button for use is D-pad up, which turns the wheels.
func press() -> void:
	if not _fresh:
		return
	if mode in [Mode.DIAL, Mode.WORD]:
		pull()
	elif mode == Mode.SAFE:
		_slack = 1.0
		_sound("can")
		dialled.emit(numbers())
	else:
		close()


func number() -> int:
	return digits[0] * 100 + digits[1] * 10 + digits[2]


func pull() -> void:
	_slack = 1.0
	_sound("can")
	if mode == Mode.WORD:
		spelled.emit(word())
	else:
		tried.emit(number())


func word() -> String:
	return "".join(letters.map(func(k: int) -> String: return char(65 + k)))


## The wheels of the lock that is shown.
func _wheels() -> Array[int]:
	return letters if mode == Mode.WORD else digits


func spin(which: int, step: int) -> void:
	var wheels := _wheels()
	wheel = clampi(which, 0, wheels.size() - 1)
	wheels[wheel] = posmod(wheels[wheel] + step, 26 if mode == Mode.WORD else 10)
	_sound("tick")
	_page.queue_redraw()


func _input(event: InputEvent) -> void:
	if mode != Mode.SHUT and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pad_back")):
		close()
		get_viewport().set_input_as_handled()
	elif mode != Mode.SHUT and event is InputEventJoypadButton and event.is_action_pressed("ui_accept"):
		press()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _player.dying or _player.health <= 0.0 or _player.in_match or Boot.map_open:
		close()
		return
	_fresh = _fresh or not Input.is_action_pressed("interact")
	var way := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	if way.length() < 0.35:
		way = Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_down", "ui_up"))
	match mode:
		Mode.RING:
			if absf(way.x) > 0.3:
				_turning += delta
				turn(way.x * delta * lerpf(TURN * 0.25, TURN_FAST, clampf(_turning / 1.6, 0.0, 1.0)))
			else:
				_turning = 0.0
		Mode.SAFE:
			if absf(way.x) > 0.3:
				_turning += delta
				roll(-way.x * delta * lerpf(5.0, 45.0, clampf((_turning - 0.2) / 1.6, 0.0, 1.0)))
			elif _turning > 0.0:
				_turning = 0.0
				roll(roundf(stand) - stand)  # It comes to rest on a mark.
		Mode.DIAL, Mode.WORD:
			_wait -= delta
			if way.length() < 0.35:
				_wait = 0.0
			elif _wait <= 0.0:
				_wait = (REPEAT * 0.6 if mode == Mode.WORD else REPEAT) if _turning > 0.0 else REPEAT * 2.0
				_turning = 1.0
				if absf(way.x) > absf(way.y):
					wheel = clampi(wheel + signi(roundi(signf(way.x))), 0, _wheels().size() - 1)
					_sound("ui_hover")
				else:
					spin(wheel, 1 if way.y > 0.0 else -1)
			if way.length() < 0.35:
				_turning = 0.0
	if _slack > 0.0:
		_slack = maxf(_slack - delta * 4.0, 0.0)
	_page.queue_redraw()


func turn(degrees: float) -> void:
	var was := roundi(bearing)
	bearing = fposmod(bearing + degrees, 360.0)
	if roundi(bearing) != was:
		_sound("tick", -20.0)
	_page.queue_redraw()


func _on_mouse(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed and mode in [Mode.RING, Mode.SAFE]
		if not event.pressed and mode == Mode.SAFE:
			roll(roundf(stand) - stand)
	if mode == Mode.SAFE:
		if event is InputEventMouseMotion and _dragging:
			var now: Vector2 = event.position - _heart()
			var before: Vector2 = now - event.relative
			if now.length() > 20.0 and before.length() > 20.0:
				roll(now.angle_to(before) / TAU * MARKS)
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			roll(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
		return
	if mode == Mode.RING:
		var from: Vector2 = event.position - _heart() if event is InputEventMouse else Vector2.ZERO
		if (_dragging and event is InputEventMouse) and from.length() > 20.0:
			var to := fposmod(rad_to_deg(atan2(from.x, -from.y)), 360.0)
			turn(wrapf(to - bearing, -180.0, 180.0))
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			turn(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
		return
	if not event is InputEventMouseButton or not event.pressed:
		return
	if mode in [Mode.DIAL, Mode.WORD]:
		for k in _wheels().size():
			var area := _wheel_area(k)
			if area.grow(6.0).has_point(event.position):
				match event.button_index:
					MOUSE_BUTTON_LEFT:
						spin(k, 1 if event.position.y < area.get_center().y else -1)
					MOUSE_BUTTON_WHEEL_UP:
						spin(k, 1)
					MOUSE_BUTTON_WHEEL_DOWN:
						spin(k, -1)
				return
		if event.button_index == MOUSE_BUTTON_LEFT and _shackle_area().has_point(event.position):
			pull()


func _sound(title: String, level := -9.0) -> void:
	if _voice:
		_voice.stream = Box.take(title)
		_voice.volume_db = level
		_voice.play()


# Drawing

func _size() -> float:
	return clampf(minf(_page.size.x * 0.62, _page.size.y) / 720.0, 0.6, 2.6)


func _heart() -> Vector2:
	return _page.size * Vector2(0.5, 0.47)


func _draw_page() -> void:
	_page.draw_rect(Rect2(Vector2.ZERO, _page.size), Color(UiKit.NIGHT, 0.55))
	match mode:
		Mode.NOTE:
			_draw_note()
		Mode.RING:
			_draw_ring()
		Mode.DIAL, Mode.WORD:
			_draw_dial()
		Mode.SAFE:
			_draw_safe()
		Mode.BOARD:
			_draw_board()
		Mode.FLAGS:
			_draw_flags()


func _hint(words: String) -> void:
	var s := _size()
	Glass.write(_page, Vector2(_page.size.x * 0.5, _page.size.y - 34.0 * s), words, roundi(17 * s), UiKit.INK, 0.5)


func _use_key() -> String:
	return "A" if Controller.in_hand() else Settings.binding_label("interact", Settings.values)


func _back_key() -> String:
	return "B" if Controller.in_hand() else "Esc"


func _draw_note() -> void:
	var s := _size()
	var size := Vector2(470, 108 + 31 * _lines.size()) * s
	_page.draw_set_transform(_heart(), -0.018)
	var area := Rect2(-size * 0.5, size)
	_page.draw_rect(Rect2(area.position + Vector2(5, 7) * s, size), Color(0, 0, 0, 0.35))
	_page.draw_rect(area, PAPER)
	for k in _lines.size() + 1:
		var y := area.position.y + (74 + 31 * k) * s
		_page.draw_line(Vector2(area.position.x + 22 * s, y), Vector2(area.end.x - 22 * s, y), Color(0.35, 0.5, 0.65, 0.22), s)
	_page.draw_circle(Vector2(0, area.position.y + 14 * s), 6 * s, Color("8f2f28"), true, -1.0, true)
	var at := area.position + Vector2(28, 58) * s
	_page.draw_string(UiKit.font(700), at, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(20 * s), PENCIL)
	for line in _lines:
		at.y += 31 * s
		_page.draw_string(UiKit.font(500), at, line, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(18 * s), PENCIL)
	_page.draw_set_transform(Vector2.ZERO)
	_hint("%s or %s puts it back" % [_use_key(), _back_key()])


func _draw_board() -> void:
	var s := _size()
	var size := Vector2(610, 122 + 54 * _rows.size()) * s
	var area := Rect2(_heart() - size * 0.5, size)
	Glass.fill(_page, Rect2(area.position + Vector2(5, 7) * s, size), Color(0, 0, 0, 0.35), 8 * s)
	Glass.fill(_page, area, Color("262a2e"), 8 * s)
	var columns: Array[float] = [34.0, 178.0, 322.0, 452.0]
	_page.draw_string(UiKit.font(700), area.position + Vector2(24, 42) * s, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(22 * s), PAPER)
	for k in 4:
		_page.draw_string(UiKit.font(600), area.position + Vector2(columns[k], 80) * s, ["Flight", "Hangar", "Due", "Left"][k], HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(16 * s), BRASS)
	for i in _rows.size():
		var strip := Rect2(area.position + Vector2(18, 94 + 54 * i) * s, Vector2(574, 44) * s)
		_page.draw_rect(strip, PAPER if i % 2 == 0 else PAPER.darkened(0.06))
		_page.draw_rect(Rect2(strip.position, Vector2(6 * s, strip.size.y)), [Color("4f8fb0"), Color("d9a531")][i % 2])
		for k in 4:
			var words := str(_rows[i][k])
			_page.draw_line(strip.position + Vector2(columns[k] - 30, 0) * s, strip.position + Vector2(columns[k] - 30, 44) * s, Color(0.2, 0.2, 0.25, 0.25), s)
			_page.draw_string(UiKit.font(700 if k == 0 else 500), strip.position + Vector2(columns[k] - 18, 30) * s, words, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(21 * s), PENCIL)
	_hint("%s or %s puts it back" % [_use_key(), _back_key()])


func _draw_flags() -> void:
	var s := _size()
	var size := Vector2(742, 560) * s
	var area := Rect2(_heart() - size * 0.5, size)
	_page.draw_rect(Rect2(area.position + Vector2(5, 7) * s, size), Color(0, 0, 0, 0.35))
	_page.draw_rect(area, PAPER)
	_page.draw_rect(area.grow(-9 * s), Color(PENCIL, 0.35), false, 1.5 * s)
	_page.draw_string(UiKit.font(700), area.position + Vector2(30, 48) * s, _title, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(22 * s), PENCIL)
	var flag := Vector2(70, 52) * s
	for k in 26:
		var at := area.position + Vector2(32 + k % 7 * 99, 72 + k / 7 * 117) * s
		for part: Array in Flags.parts(char(65 + k)):
			_page.draw_colored_polygon(Transform2D(0.0, flag, 0.0, at) * (part[1] as PackedVector2Array), part[0])
		if k != 0 and k != 1:
			_page.draw_rect(Rect2(at, flag), Color(PENCIL, 0.3), false, s)
		_write_on(at + Vector2(35, 72) * s, char(65 + k), 22, PENCIL)
	_hint("%s or %s puts it back" % [_use_key(), _back_key()])


func _draw_ring() -> void:
	var s := _size()
	var c := _heart()
	var r := 232.0 * s
	_page.draw_circle(c + Vector2(4, 7) * s, r + 58 * s, Color(0, 0, 0, 0.35), true, -1.0, true)
	_page.draw_circle(c, r + 56 * s, Color("2b2f33"), true, -1.0, true)
	_page.draw_circle(c, r + 50 * s, BRASS, true, -1.0, true)
	_page.draw_circle(c, r + 4 * s, Color("5b4a22"), true, -1.0, true)
	_page.draw_circle(c, r, MAP_LAND, true, -1.0, true)
	for k in range(1, 3):
		_page.draw_arc(c, r * k / 3.0, 0, TAU, 72, Color(PENCIL, 0.16), s, true)
	for road in _roads:
		_page.draw_set_transform(c, 0.0, Vector2.ONE * r)
		_page.draw_polyline(road, Color(0.55, 0.42, 0.28, 0.55), 0.006, true)
	_page.draw_set_transform(Vector2.ZERO)
	for degree in range(0, 360, 5):
		var out := Vector2.from_angle(deg_to_rad(degree - 90.0))
		var long := 16.0 if degree % 30 == 0 else 10.0 if degree % 10 == 0 else 6.0
		_page.draw_line(c + out * (r + 7 * s), c + out * (r + (7 + long) * s), Color("33290f"), 1.6 * s, true)
		if degree % 30 == 0:
			var words: String = ["N", "E", "S", "W"][degree / 90] if degree % 90 == 0 else str(degree)
			_write_on(c + out * (r + 35 * s), words, 16 if degree % 90 else 20, Color("2a210b"))
	var taken: Array[Rect2] = []
	for id in Places.PLACES:
		var pad: Dictionary = Places.field().poi(id)
		if pad.is_empty():
			continue
		var off := (Vector2(pad["x"], pad["z"]) - _middle) / RANGE
		if off.length() > 0.9 or off.length() < 0.02:
			continue
		var spot := c + off * r
		_page.draw_circle(spot, 5 * s, Color("9c3b2a"), true, -1.0, true)
		var words := Places.map_name(id).get_slice("  ·", 0)
		var wide := UiKit.font(700).get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(15 * s)).x
		var best := Rect2()
		# Beside it, or else over or under it, where nothing is written yet.
		for corner: Vector2 in [Vector2(10, -9), Vector2(-10 - wide / s, -9), Vector2(-wide / s * 0.5, -27), Vector2(-wide / s * 0.5, 9), Vector2(10, -24), Vector2(10, 6)]:
			best = Rect2(spot + corner * s, Vector2(wide, 18 * s))
			var ends := [best.position, best.end, Vector2(best.end.x, best.position.y), Vector2(best.position.x, best.end.y)]
			if ends.all(func(end: Vector2) -> bool: return end.distance_to(c) < r - 3 * s) and not taken.any(func(other: Rect2) -> bool: return other.intersects(best)):
				break
		taken.append(best)
		_page.draw_string(UiKit.font(700), best.position + Vector2(0, 14 * s), words, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(15 * s), PENCIL)
	# The sight: a hair from one side of the ring to the other, over the middle.
	var ahead := Vector2.from_angle(deg_to_rad(bearing - 90.0))
	_page.draw_line(c - ahead * r, c + ahead * r, Color("1d1d20", 0.9), 1.6 * s, true)
	for way: float in [-1.0, 1.0]:
		var side := ahead.orthogonal() * 7 * s
		var root := c + ahead * way * (r - 2 * s)
		var tip := c + ahead * way * (r + 27 * s)
		_page.draw_colored_polygon(PackedVector2Array([root - side, root + side, tip + side * (0.25 if way > 0 else 1.0), tip - side * (0.25 if way > 0 else 1.0)]), Color("7c2d22") if way > 0 else Color("4a3c1a"))
	_page.draw_circle(c, 6 * s, Color("4a3c1a"), true, -1.0, true)
	var plate := Rect2(c + Vector2(r / s + 78, -24) * s, Vector2(124, 48) * s)
	Glass.fill(_page, plate, Color("1f2326"), 8 * s)
	_write_on(plate.get_center(), "%03d°" % (roundi(bearing) % 360), 25, Color("f2e6c0"))
	_hint("%s turns the sight    %s steps back" % ["Left stick" if Controller.in_hand() else "%s and %s, or the mouse," % [Settings.binding_label("move_left", Settings.values), Settings.binding_label("move_right", Settings.values)], _back_key()])


func _wheel_area(k: int) -> Rect2:
	var s := _size()
	return Rect2(_heart() + Vector2(4 - _wheels().size() * 41 + k * 82, -52) * s, Vector2(74, 160) * s)


func _shackle_area() -> Rect2:
	var s := _size()
	return Rect2(_heart() + Vector2(-120, -230) * s, Vector2(240, 140) * s)


func _draw_dial() -> void:
	var s := _size()
	var c := _heart()
	var up := sin(_slack * PI) * 9 * s
	_page.draw_arc(c + Vector2(0, -120 * s - up), 78 * s, PI, TAU, 40, STEEL.darkened(0.25), 28 * s, true)
	_page.draw_arc(c + Vector2(-3 * s, -122 * s - up), 82 * s, PI, TAU, 40, STEEL.lightened(0.2), 7 * s, true)
	for side: float in [-1.0, 1.0]:
		_page.draw_line(c + Vector2(side * 78, -122) * s - Vector2(0, up), c + Vector2(side * 78, -80) * s, STEEL.darkened(0.25), 28 * s)
	var wheels := _wheels()
	var half := wheels.size() * 41.0 + 23.0
	var body := Color("4d6a78") if mode == Mode.WORD else BRASS
	Glass.fill(_page, Rect2(c + Vector2(-half - 6, -86) * s, Vector2(half * 2 + 12, 232) * s), body.darkened(0.45), 26 * s)
	Glass.fill(_page, Rect2(c + Vector2(-half, -86) * s, Vector2(half * 2, 222) * s), body, 24 * s)
	for k in wheels.size():
		var area := _wheel_area(k)
		Glass.fill(_page, area.grow(4 * s), body.darkened(0.7), 8 * s)
		Glass.fill(_page, area, Color("23262a"), 6 * s)
		for off: int in [-1, 0, 1]:
			_write_on(area.get_center() + Vector2(0, off * -50 * s), char(65 + posmod(wheels[k] + off, 26)) if mode == Mode.WORD else str(posmod(wheels[k] + off, 10)), 40 if off == 0 else 24, UiKit.INK if off == 0 else Color(UiKit.INK, 0.3))
		if k == wheel:
			_page.draw_rect(Rect2(area.position + Vector2(0, 54 * s), Vector2(area.size.x, 52 * s)), UiKit.AMBER, false, 2.5 * s)
	for side: float in [-1.0, 1.0]:
		var tip := c + Vector2(side * (half - 18), 28) * s
		_page.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(side * 13, -8) * s, tip + Vector2(side * 13, 8) * s]), body.darkened(0.7))
	_hint("%s pulls the lock    %s lets go of it" % [_use_key(), _back_key()])


func _draw_safe() -> void:
	var s := _size()
	var c := _heart()
	var r := 205.0 * s
	_page.draw_circle(c + Vector2(4, 8) * s, r + 46 * s, Color(0, 0, 0, 0.4), true, -1.0, true)
	_page.draw_circle(c, r + 44 * s, STEEL.darkened(0.45), true, -1.0, true)
	_page.draw_circle(c, r + 36 * s, STEEL.darkened(0.15), true, -1.0, true)
	_page.draw_circle(c, r, Color("191b1e"), true, -1.0, true)
	# Turned to the right, the numbers under the mark go down.
	for k in MARKS:
		var out := Vector2.from_angle((k - stand) / MARKS * TAU - PI * 0.5)
		var long := 24.0 if k % 10 == 0 else 17.0 if k % 5 == 0 else 10.0
		_page.draw_line(c + out * (r - 5 * s), c + out * (r - (5 + long) * s), PAPER, (2.4 if k % 10 == 0 else 1.4) * s, true)
		if k % 10 == 0:
			_write_on(c + out * (r - 48 * s), str(k), 22, PAPER)
	_page.draw_circle(c, 112 * s, STEEL.darkened(0.3), true, -1.0, true)
	for k in 30:
		var out := Vector2.from_angle((k / 30.0 - stand / MARKS) * TAU)
		_page.draw_line(c + out * 98 * s, c + out * 112 * s, STEEL.darkened(0.6), 5 * s, true)
	_page.draw_circle(c, 96 * s, STEEL.lightened(0.08), true, -1.0, true)
	_page.draw_circle(c, 88 * s, STEEL.darkened(0.12), true, -1.0, true)
	_page.draw_colored_polygon(PackedVector2Array([c + Vector2(-13, -r / s - 34) * s, c + Vector2(13, -r / s - 34) * s, c + Vector2(0, -r / s - 4) * s]), Color("d7452f"))
	_write_on(c, str(roundi(stand) % MARKS), 46, UiKit.INK)
	# What it has caught, beside it.
	for k in 3:
		var area := Rect2(c + Vector2(r / s + 80, -92 + k * 64) * s, Vector2(92, 54) * s)
		Glass.fill(_page, area, Color("1f2326"), 8 * s)
		var known := k < caught.size()
		_write_on(area.get_center(), "%02d" % caught[k] if known else "–", 26, UiKit.AMBER if known else UiKit.FAINT)
	_hint("%s    Turning back keeps a number    %s tries the wheel    %s steps away" % ["Left stick turns it" if Controller.in_hand() else "%s and %s, or the mouse, turn it" % [Settings.binding_label("move_left", Settings.values), Settings.binding_label("move_right", Settings.values)], _use_key(), _back_key()])


func _write_on(middle: Vector2, words: String, size: int, tint: Color) -> void:
	var tall := roundi(size * _size())
	var font := UiKit.font(700)
	var wide := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall)
	_page.draw_string(font, middle + Vector2(-wide.x * 0.5, (font.get_ascent(tall) - font.get_descent(tall)) * 0.5), words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, tint)


## The roads on the ring's map, once: from the middle in parts of its half.
func _trace_roads() -> void:
	var roads: Variant = Places.field().roads
	for line: Dictionary in roads.lines:
		var part := PackedVector2Array()
		for i in range(int(line["first"]), int(line["first"]) + int(line["count"]), 12):
			var off := (Vector2(roads.px[i], roads.pz[i]) - _middle) / RANGE
			if off.length() < 0.97:
				part.append(off)
			elif part.size() > 1:
				_roads.append(part)
				part = PackedVector2Array()
			else:
				part.clear()
		if part.size() > 1:
			_roads.append(part)
