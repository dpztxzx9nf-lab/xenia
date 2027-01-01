extends CanvasLayer
## What a pilot reads: height over the ground, speed, rotor speed, the searchlight and the keys,
## in one strip. On foot beside a helicopter it is only the key to press. One control draws it all.

const Glass := preload("res://scripts/hud/glass.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Gauges := preload("res://scripts/vehicles/vehicle_hud.gd")  # For the colours of its bars.
const PLATE := Glass.PANE
const CREAM := Glass.INK
const DIM := Color(1, 1, 1, 0.55)
const YELLOW := Glass.GOLD
const RED := Glass.RED
const TEAL := Color("63E0C8")
const TRACK := Color(1, 1, 1, 0.16)
const STRIP := Vector2(800, 64)
const NOTE_TIME := 1.8
const KMH := 3.6

var craft: Node3D  # The helicopter being flown here, or null.
var _face := Control.new()
var _skin := StyleBoxFlat.new()
var _bold: Font
var _plain: Font
var _offer := ""
var _note := ""
var _note_left := 0.0
var _with_pad := false
var _hint := ""
var _seat_hint := ""  # For whoever rides along.


func _init() -> void:
	name = "HelicopterHud"
	layer = 6


func _ready() -> void:
	_bold = _font(750)
	_plain = _font(600)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_all)
	add_child(_face)
	Settings.changed.connect(_word_keys)
	_word_keys()


func begin(what: Node3D) -> void:
	craft = what
	_offer = ""
	_note_left = 0.0


func end() -> void:
	craft = null


## "" puts the prompt away.
func offer(words: String) -> void:
	_offer = words


func offered() -> String:
	return "[%s] %s" % [_key("interact"), _offer] if _offer != "" and craft == null else ""


func note(words: String) -> void:
	_note = words
	_note_left = NOTE_TIME


func piloting() -> bool:
	return craft != null and visible


## The numbers as they are written, left to right.
func readings() -> Array:
	return [
		["ALT", "%d" % roundi(craft.altitude), "m"],
		["SPD", "%d" % roundi(craft.velocity.length() * KMH), "km/h"],
		["RPM", "%d" % roundi(craft.rpm * 100.0), "%"],
		["LIGHT", "ON" if craft.searchlight_on else "OFF", ""],
		["FUEL", "%d" % ceili(craft.fuel) if craft.fuel > 0.0 else "EMPTY", "%" if craft.fuel > 0.0 else ""],
		["ENGINE", "%d" % roundi(craft.health), "%"],
	]


## What the pilot should know most of all just now, or "".
func warning() -> String:
	if craft == null:
		return ""
	return "NO FUEL  ·  GLIDING DOWN" if craft.gliding() else craft.status_label()


func hint() -> String:
	return _seat_hint if craft and craft.pilot == null else _hint


func _input(event: InputEvent) -> void:
	var before := _with_pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_with_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		_with_pad = false
	if before != _with_pad:
		_word_keys()


func _process(delta: float) -> void:
	_note_left = maxf(0.0, _note_left - delta)
	visible = not Boot.map_open and (craft != null or _offer != "" or _note_left > 0.0)
	if visible:
		_face.queue_redraw()


func _key(action: String) -> String:
	var label: String = Settings.pad_binding_label(action, Settings.values) if _with_pad else Settings.binding_label(action, Settings.values)
	return label.get_slice(" / ", 0).to_upper()


func _word_keys() -> void:
	if _with_pad:
		_hint = "RT/LT Lift · L STICK Fly · D-PAD RIGHT Light · D-PAD LEFT Rope · X Cargo · Y Seat · %s Exit" % _key("interact")
		_seat_hint = "D-PAD LEFT Rope · D-PAD DOWN Slide down · D-PAD RIGHT Seat · %s Exit" % _key("interact")
		return
	var moves := _key("move_forward") + _key("move_left") + _key("move_back") + _key("move_right")
	_hint = "%s/%s Lift · %s Fly · L Searchlight · G Rope · B Cargo · %s Exit" % [_key("jump"), _key("crouch"), moves, _key("interact")]
	_seat_hint = "G Rope · F Slide down · 1 to 4 Seat · %s Exit" % _key("interact")


func _draw_all() -> void:
	var size := Prefs.hud_scale()
	var screen := _face.size / size
	_face.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * size)
	if craft:
		_draw_strip(screen)
	elif _offer != "":
		_draw_offer(Vector2(screen.x * 0.5, screen.y * 0.72))
	if _note_left > 0.0:
		var fade := minf(1.0, _note_left * 3.0)
		var wide := _wide(_note, 20, _bold) + 32
		var at := Vector2(screen.x * 0.5, screen.y * 0.66)
		_plate(Rect2((at - Vector2(wide * 0.5, 19)).round(), Vector2(wide, 38)), Color(PLATE, PLATE.a * fade))
		_text(at + Vector2(0, 7), _note, 20, Color(YELLOW, fade), 2)


func _draw_offer(at: Vector2) -> void:
	var key := "[%s]" % _key("interact")
	var wide := _wide(key, 22, _bold) + 10 + _wide(_offer, 22, _plain)
	var x := roundf(at.x - wide * 0.5)
	_plate(Rect2(x - 20, at.y - 21, wide + 38, 42), PLATE)
	_text(Vector2(x, at.y + 8), key, 22, YELLOW)
	_text(Vector2(x + wide, at.y + 8), _offer, 22, CREAM, 1, _plain)


func _draw_strip(screen: Vector2) -> void:
	var box := Rect2(Vector2((screen.x - STRIP.x) * 0.5, screen.y - STRIP.y - 46).round(), STRIP)
	_plate(box, PLATE)
	var rows := readings()
	var wide := STRIP.x / rows.size()
	for i in rows.size():
		var x := box.position.x + wide * i + 20
		var row: Array = rows[i]
		if i > 0:
			_face.draw_rect(Rect2(x - 20, box.position.y + 14, 1, STRIP.y - 26), TRACK)
		_text(Vector2(x, box.position.y + 21), row[0], 13, DIM, 0, _plain)
		var tint := CREAM
		if row[0] == "RPM" and craft.rpm < craft.LIFT_RPM:
			tint = YELLOW
		elif row[0] == "LIGHT":
			tint = TEAL if craft.searchlight_on else DIM
		elif row[0] == "FUEL":
			tint = Gauges.fuel_tone(craft.fuel / maxf(craft.fuel_max, 1.0) * 100.0)
			_gauge(x, box.end.y - 8, wide - 40, craft.fuel / maxf(craft.fuel_max, 1.0) * 100.0, tint)
		elif row[0] == "ENGINE":
			var tone := Gauges.health_tone(craft.health)
			tint = tone if craft.health < Condition.SMOKES else CREAM
			_gauge(x, box.end.y - 8, wide - 40, craft.health, tone)
		_text(Vector2(x, box.position.y + 49), row[1], 27, tint)
		_text(Vector2(x + _wide(row[1], 27, _bold) + 5, box.position.y + 49), row[2], 13, DIM, 0, _plain)
	var share: float = clampf(craft.rpm, 0.0, 1.0)
	var bar := Rect2(box.position.x + wide * 2 + 20, box.end.y - 8, wide - 40, 3)
	_face.draw_rect(bar, TRACK)
	_face.draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, 3)), TEAL if share >= craft.LIFT_RPM else YELLOW)
	var trouble := Glass.calm(warning())
	if trouble != "":
		var span := _wide(trouble, 16, _bold) + 28
		_plate(Rect2(roundf((screen.x - span) * 0.5), box.position.y - 34, span, 27), PLATE, 13)
		_text(Vector2(screen.x * 0.5, box.position.y - 15), trouble, 16, RED if craft.is_fuel_empty() or craft.health < Condition.BURNS else Gauges.AMBER, 2)
	var line := _wide(hint(), 15, _plain) + 28
	_plate(Rect2(roundf((screen.x - line) * 0.5), box.end.y + 7, line, 26), PLATE, 13)
	_text(Vector2(screen.x * 0.5, box.end.y + 25), hint(), 15, CREAM, 2, _plain)


func _gauge(x: float, y: float, wide: float, percent: float, tone: Color) -> void:
	_face.draw_rect(Rect2(x, y, wide, 3), TRACK)
	_face.draw_rect(Rect2(x, y, wide * clampf(percent / 100.0, 0.0, 1.0), 3), tone)


func _plate(box: Rect2, color: Color, corner := 19) -> void:
	_skin.bg_color = color
	_skin.set_corner_radius_all(corner)
	_face.draw_style_box(_skin, box)


## Sides: 0 starts at the point, 1 ends there and 2 is centred on it.
func _text(at: Vector2, text: String, size: int, color: Color, side := 0, font: Font = null) -> void:
	font = font if font else _bold
	if side > 0:
		at.x -= _wide(text, size, font) * (1.0 if side == 1 else 0.5)
	at = at.round()
	if Settings.get_value("high_contrast"):
		_face.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0.08, 0.07, 0.1, color.a))
	_face.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _wide(text: String, size: int, font: Font) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func _font(weight: int) -> Font:
	return Glass.font(weight)
