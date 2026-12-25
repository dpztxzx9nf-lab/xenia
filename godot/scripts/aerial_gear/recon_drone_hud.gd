extends CanvasLayer
## The picture from the drone, with what its pilot has to know: battery, range, height, damage,
## zoom, and which keys do what.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const STATIC := preload("res://scripts/aerial_gear/signal_static.gdshader")
const Drone := preload("res://scripts/aerial_gear/recon_drone.gd")

const INK := Color("FFF4D6")
const MUTED := Color("AEBBC9")
const CYAN := Color("35D6FF")
const GREEN := Color("7BD66B")
const GOLD := Color("F7B317")
const RED := Color("FF4B3E")
const PLATE := Color(0.045, 0.07, 0.10, 0.72)
const PANEL := Vector2(212.0, 156.0)
const KEYS := "[LMB / F] Spot & Tag    [Scroll / RMB] Zoom    [Space / Ctrl] Height    [X] Recall"
const PAD_KEYS := "RT Spot & Tag    LT Zoom    A / B Height    D-pad Left Recall"

var drone: Drone
var alarm := ""  # Something about the pilot's own body.
var over_target := false
var with_pad := false

var _snow := ColorRect.new()
var _board := Control.new()
var _paint := ShaderMaterial.new()


func _ready() -> void:
	name = "ReconHud"
	layer = 6
	_paint.shader = STATIC
	_snow.material = _paint
	_snow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_snow)
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.draw.connect(_draw_board)
	add_child(_board)
	visible = false


func begin(with: Drone) -> void:
	drone = with
	visible = true


func end() -> void:
	drone = null
	visible = false


func _process(_delta: float) -> void:
	if not is_instance_valid(drone):
		visible = false
		return
	visible = not Boot.map_open
	var weak := 1.0 - drone.signal_left()
	_snow.visible = weak > 0.0
	_paint.set_shader_parameter("strength", lerpf(0.25, 1.0, weak))
	_paint.set_shader_parameter("still", 1.0 if HUD_PREFS.reduced_flashes() else 0.0)
	_board.queue_redraw()


## The lines on the two plates, in words.
func readouts() -> Dictionary:
	return {
		"battery": "%d%%" % ceili(drone.battery * 100.0),
		"time": "%d s" % ceili(drone.seconds_left()),
		"frame": "%d%%" % ceili(drone.health / Drone.HEALTH * 100.0),
		"altitude": "%d m" % roundi(drone.above_ground),
		"range": "%d / %d m" % [roundi(drone.range_out()), roundi(Drone.TETHER)],
		"speed": "%d m/s" % roundi(drone.velocity.length()),
		"zoom": "%.1fx" % drone.magnification(),
	}


func warning() -> String:
	if alarm != "":
		return alarm
	if drone.is_weak():
		return "WEAK SIGNAL  -  TURN BACK"
	if drone.battery < 0.2:
		return "LOW BATTERY"
	return ""


func _draw_board() -> void:
	if not is_instance_valid(drone):
		return
	var font := _board.get_theme_default_font()
	var whole := _board.size
	var middle := whole * 0.5
	var big := HUD_PREFS.hud_scale()
	_corners(whole, big)
	_reticle(middle, big)
	var said := readouts()
	# Left and right of the middle, clear of the health, the ammo and the map.
	_board.draw_set_transform(Vector2(48.0 * big, middle.y - PANEL.y * 0.5 * big), 0.0, Vector2.ONE * big)
	_plate(PANEL)
	_text(font, Vector2(16, 28), "RECON DRONE", 15, CYAN)
	var charge := GREEN if drone.battery > 0.4 else (GOLD if drone.battery > 0.2 else RED)
	_row(font, 54, "Battery", "%s   %s" % [said["battery"], said["time"]])
	_bar(Vector2(16, 62), drone.battery, charge)
	_row(font, 98, "Chassis", said["frame"])
	_bar(Vector2(16, 106), drone.health / Drone.HEALTH, CYAN if drone.health > Drone.HEALTH * 0.4 else RED)
	_row(font, 140, "Speed", said["speed"])
	_board.draw_set_transform(Vector2(whole.x - (48.0 + PANEL.x) * big, middle.y - PANEL.y * 0.5 * big), 0.0, Vector2.ONE * big)
	_plate(PANEL)
	_text(font, Vector2(16, 28), "TELEMETRY", 15, CYAN)
	_row(font, 54, "Altitude", said["altitude"])
	_row(font, 80, "Range", said["range"], GOLD if drone.is_weak() else INK)
	_bar(Vector2(16, 88), drone.range_out() / Drone.TETHER, RED if drone.is_weak() else GREEN)
	_row(font, 124, "Zoom", said["zoom"])
	_board.draw_set_transform(Vector2.ZERO)
	var keys := PAD_KEYS if with_pad else KEYS
	_middle_line(font, whole.y - 24.0 * big, keys, int(15 * big), INK)
	var worry := warning()
	if worry != "":
		_middle_line(font, middle.y - 104.0 * big, worry, int(22 * big), RED)


func _corners(whole: Vector2, big: float) -> void:
	var inset := Vector2(whole.x * 0.22, whole.y * 0.18)
	var arm := 34.0 * big
	for side: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at := inset + (whole - inset * 2.0) * side
		var into := Vector2.ONE - side * 2.0
		_board.draw_line(at, at + Vector2(arm * into.x, 0), Color(INK, 0.8), 3.0 * big)
		_board.draw_line(at, at + Vector2(0, arm * into.y), Color(INK, 0.8), 3.0 * big)


func _reticle(at: Vector2, big: float) -> void:
	var tint := GOLD if over_target else INK
	var gap := 14.0 * big
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_board.draw_line(at + way * gap, at + way * (gap + 13.0 * big), tint, 3.0 * big)
	_board.draw_circle(at, 2.5 * big, tint)
	if over_target:
		_board.draw_arc(at, gap - 3.0 * big, 0.0, TAU, 32, tint, 2.0 * big, true)


func _plate(area: Vector2) -> void:
	var back := StyleBoxFlat.new()
	back.bg_color = PLATE
	back.set_corner_radius_all(12)
	_board.draw_style_box(back, Rect2(Vector2.ZERO, area))


func _text(font: Font, at: Vector2, words: String, tall: int, tint: Color) -> void:
	_board.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, tint)


func _row(font: Font, y: float, title: String, value: String, tint := INK) -> void:
	_text(font, Vector2(16, y), title, 15, MUTED)
	_board.draw_string(font, Vector2(16, y), value, HORIZONTAL_ALIGNMENT_RIGHT, PANEL.x - 32.0, 16, tint)


func _bar(at: Vector2, share: float, tint: Color) -> void:
	var wide := PANEL.x - 32.0
	_board.draw_rect(Rect2(at, Vector2(wide, 7)), Color(INK, 0.14))
	_board.draw_rect(Rect2(at, Vector2(wide * clampf(share, 0.0, 1.0), 7)), tint)


func _middle_line(font: Font, y: float, words: String, tall: int, tint: Color) -> void:
	var at := Vector2(0, y)
	_board.draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_CENTER, _board.size.x, tall, 6, Color("16141A"))
	_board.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_CENTER, _board.size.x, tall, tint)
