extends CanvasLayer
## What the water puts on the screen: two thin bars for a swimmer, a strip of dials for whoever is
## aboard a skiff, short notes, and the colour of the sea while the eyes are under it.

const Prefs := preload("res://scripts/hud_preferences.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Gauges := preload("res://scripts/vehicles/vehicle_hud.gd")  # For the colours of its fuel bar.
const PLATE := Color(0.045, 0.07, 0.10, 0.78)  # As in vehicle_hud.gd.
const CREAM := Color("FFF4D6")
const DIM := Color(1, 1, 1, 0.55)
const TRACK := Color(1, 1, 1, 0.16)
const YELLOW := Color("F4D35E")
const AIR := Color("63D4F0")
const RED := Color("FF4A5E")
const DEEP := Color(0.04, 0.34, 0.46, 0.58)
const BAR := Vector2(220.0, 7.0)
const STRIP := Vector2(470.0, 60.0)
const NOTE_TIME := 1.8
const KNOTS := 1.94384

var swimmer: Node3D
var boat: Node3D
## Said over the dials in place of a warning, while something is going on.
var status := ""
var _face := Control.new()
var _tint := ColorRect.new()
var _skin := StyleBoxFlat.new()
var _font: Font
var _shown := 0.0
var _note := ""
var _note_left := 0.0


func _init() -> void:
	name = "WaterHud"
	layer = 5


func _ready() -> void:
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Segoe UI", "Noto Sans"])
	face.font_weight = 700
	_font = face
	# The sea lies under every other part of the screen's display, the bars over it.
	var under := CanvasLayer.new()
	under.layer = 0
	add_child(under)
	for part: Control in [_tint, _face]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.set_anchors_preset(Control.PRESET_FULL_RECT)
		(under if part == _tint else self).add_child(part)
	_tint.color = DEEP
	_tint.visible = false
	_face.draw.connect(_draw_all)


func note(words: String) -> void:
	_note = words
	_note_left = NOTE_TIME


func noted() -> String:
	return _note if _note_left > 0.0 else ""


func bars_shown() -> bool:
	return visible and _shown > 0.0


func strip_shown() -> bool:
	return visible and boat != null


## Once a frame. `eyes_under` is about the camera, not the swimmer.
func refresh(delta: float, eyes_under: bool) -> void:
	_note_left = maxf(0.0, _note_left - delta)
	var spent: bool = swimmer.stamina < swimmer.STAMINA_MOST - 0.5 or swimmer.breath < swimmer.BREATH_MOST - 0.5
	var want: bool = boat == null and (swimmer.swimming() or spent)
	_shown = move_toward(_shown, 1.0 if want else 0.0, delta * (7.0 if want else 2.5))
	visible = not Boot.map_open
	_tint.visible = eyes_under
	_face.visible = _shown > 0.0 or boat != null or _note_left > 0.0
	if _face.visible:
		_face.queue_redraw()


func _draw_all() -> void:
	var size := Prefs.hud_scale()
	var screen := _face.size / size
	_face.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * size)
	if _shown > 0.0:
		_draw_bars(screen)
	if boat != null:
		_draw_strip(screen)
	if _note_left > 0.0:
		var fade := minf(1.0, _note_left * 3.0)
		var wide := _wide(_note, 19) + 32.0
		_plate(Rect2(((screen.x - wide) * 0.5), screen.y * 0.66 - 19.0, wide, 38.0), Color(PLATE, PLATE.a * fade))
		_text(Vector2(screen.x * 0.5, screen.y * 0.66 + 7.0), _note, 19, Color(YELLOW, fade), true)


func _draw_bars(screen: Vector2) -> void:
	var box := Rect2((screen.x - BAR.x) * 0.5 - 96.0, screen.y - 128.0, BAR.x + 112.0, 50.0)
	_plate(box, Color(PLATE, PLATE.a * _shown))
	var stamina: float = swimmer.stamina / swimmer.STAMINA_MOST
	var breath: float = swimmer.breath / swimmer.BREATH_MOST
	_bar(box.position + Vector2(14, 13), "STAMINA", stamina, RED if swimmer.winded else YELLOW)
	_bar(box.position + Vector2(14, 32), "BREATH", breath, RED if breath < 0.3 else AIR)


func _bar(at: Vector2, title: String, share: float, tint: Color) -> void:
	_text(at + Vector2(0, 8), title, 12, Color(CREAM, 0.8 * _shown))
	var bar := Rect2(at + Vector2(82, 0), BAR)
	_face.draw_rect(bar, Color(TRACK, TRACK.a * _shown))
	_face.draw_rect(Rect2(bar.position, Vector2(BAR.x * clampf(share, 0.0, 1.0), BAR.y)), Color(tint, _shown))


func _draw_strip(screen: Vector2) -> void:
	var box := Rect2(((screen.x - STRIP.x) * 0.5), screen.y - STRIP.y - 48.0, STRIP.x, STRIP.y)
	_plate(box, PLATE)
	var fuel: float = boat.fuel
	var gear := "OFF"
	if boat.engine_on:
		gear = "AHEAD" if boat.throttle > 0.05 else ("ASTERN" if boat.throttle < -0.05 else "IDLE")
	var rows := [["SPEED", "%d kn" % roundi(absf(boat.speed) * KNOTS), CREAM], ["ENGINE", gear, CREAM if boat.engine_on else DIM],
		["LIGHTS", "ON" if boat.lights_on else "OFF", CREAM if boat.lights_on else DIM], ["FUEL", "%d%%" % ceili(fuel) if fuel > 0.0 else "EMPTY", Gauges.fuel_tone(fuel)]]
	var wide := STRIP.x / rows.size()
	for i in rows.size():
		var x := box.position.x + wide * i + 18.0
		_text(Vector2(x, box.position.y + 19.0), rows[i][0], 12, DIM)
		_text(Vector2(x, box.position.y + 43.0), rows[i][1], 22, rows[i][2])
	var gauge := Rect2(box.position.x + wide * 3.0 + 18.0, box.end.y - 9.0, wide - 36.0, 3.0)
	_face.draw_rect(gauge, TRACK)
	_face.draw_rect(Rect2(gauge.position, Vector2(gauge.size.x * clampf(fuel / 100.0, 0.0, 1.0), 3.0)), Gauges.fuel_tone(fuel))
	var trouble := "AGROUND  ·  BACK OFF" if boat.aground else String(boat.condition.status(fuel, 100.0))
	if status != "":
		trouble = status
	if trouble != "":
		var span := _wide(trouble, 16) + 28.0
		_plate(Rect2((screen.x - span) * 0.5, box.position.y - 34.0, span, 27.0), PLATE)
		_text(Vector2(screen.x * 0.5, box.position.y - 15.0), trouble, 16, RED if fuel <= 0.0 and status == "" else YELLOW, true)
	var line := hint()
	var long := _wide(line, 14) + 26.0
	_plate(Rect2((screen.x - long) * 0.5, box.end.y + 7.0, long, 25.0), Color(PLATE, 0.62))
	_text(Vector2(screen.x * 0.5, box.end.y + 24.0), line, 14, CREAM, true)


func hint() -> String:
	var leave := _key("interact")
	var seat := "%s View · L Lights · %s Get Out" % [_key("toggle_camera_view"), leave]
	if boat == null:
		return ""
	if boat.my_seat() != 0:
		return ("C Take the Helm · " if boat.seat_free(0) else "") + seat
	return "%s/%s Throttle · %s/%s Steer · " % [_key("move_forward"), _key("move_back"), _key("move_left"), _key("move_right")] + seat


static func _key(action: String) -> String:
	if not Input.get_connected_joypads().is_empty():
		return Settings.pad_binding_label(action, Settings.values)
	return Settings.binding_label(action, Settings.values).get_slice(" / ", 0)


func _plate(box: Rect2, color: Color) -> void:
	_skin.bg_color = color
	_skin.set_corner_radius_all(8)
	_face.draw_style_box(_skin, Rect2(box.position.round(), box.size))


func _text(at: Vector2, text: String, size: int, color: Color, centred := false) -> void:
	if centred:
		at.x -= _wide(text, size) * 0.5
	if Settings.get_value("high_contrast"):
		_face.draw_string_outline(_font, at.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0.08, 0.07, 0.1, color.a))
	_face.draw_string(_font, at.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _wide(text: String, size: int) -> float:
	return _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
