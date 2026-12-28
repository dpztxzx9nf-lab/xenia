extends CanvasLayer
## The dial: every station in a ring around what is on right now. It is up while the radio key is
## held. Mouse, mouse wheel, arrow keys or the right stick choose, and letting go tunes in.

signal chosen(what: String)

const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Stations := preload("res://scripts/radio/radio_stations.gd")
const Schedule := preload("res://scripts/radio/radio_schedule.gd")
const Songs := preload("res://scripts/radio/radio_songs.gd")
const Library := preload("res://scripts/radio/radio_library.gd")
const Prefs := preload("res://scripts/hud_preferences.gd")

const RING := 250.0
const CORE := 172.0
const DOT := 40.0
const PLATE := Color(UiKit.PLATE, 0.80)
const INK := UiKit.INK
const MUTED := UiKit.MUTED
const OFF_TONE := UiKit.FAINT

## True while a dial is up, so the view does not turn with the mouse.
static var is_open := false

## Rows of [what, number on the dot, name, line below it, colour]. A station's `what` is its number.
var rows: Array[Array] = []
var at := 0
var title := ""

var _face := Control.new()
var _pull := Vector2.ZERO
var _grow := 0.0
var _up := false
var _clock := 0.0
var _library: Node


func _ready() -> void:
	layer = 9
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.draw.connect(_draw_all)
	add_child(_face)
	_library = Library.of(get_tree())
	hide()


func _exit_tree() -> void:
	if _up:
		is_open = false


func open(heading: String, list: Array[Array], current: String) -> void:
	rows = list
	title = heading
	at = 0
	for i in rows.size():
		if rows[i][0] == current:
			at = i
	_pull = Vector2.ZERO
	_grow = 0.0
	_up = true
	is_open = true
	show()
	WorldSfx.play_2d("ui_click", -16.0)


func close(take: bool) -> void:
	if not _up:
		return
	_up = false
	is_open = false
	hide()
	if take and at < rows.size():
		chosen.emit(String(rows[at][0]))


static func station_rows() -> Array[Array]:
	var list: Array[Array] = []
	for i in Stations.LIST.size():
		var row := Stations.LIST[i]
		list.append([str(i), row["dial"], row["name"], row["kind"], row["tone"]])
	return list


func step(by: int) -> void:
	at = posmod(at + by, rows.size())
	_pull = Vector2.ZERO
	WorldSfx.play_2d("ui_hover", -18.0)


func point(way: Vector2) -> void:
	var share := fposmod(way.angle() + PI * 0.5, TAU) / TAU
	var goal := posmod(roundi(share * rows.size()), rows.size())
	if goal != at:
		at = goal
		WorldSfx.play_2d("ui_hover", -18.0)


func _input(event: InputEvent) -> void:
	if not _up:
		return
	if event is InputEventMouseMotion:
		_pull = (_pull + event.screen_relative).limit_length(90.0)
		if _pull.length() > 28.0:
			point(_pull)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		step(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	elif event is InputEventKey and event.pressed and event.physical_keycode in [KEY_LEFT, KEY_RIGHT]:
		step(-1 if event.physical_keycode == KEY_LEFT else 1)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _up:
		return
	_clock += delta
	_grow = move_toward(_grow, 1.0, delta * 8.0)
	for pad in Input.get_connected_joypads():
		var stick := Vector2(Input.get_joy_axis(pad, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad, JOY_AXIS_RIGHT_Y))
		if stick.length() > 0.55:
			point(stick)
	_face.queue_redraw()


func _draw_all() -> void:
	if rows.is_empty():
		return
	var size := Prefs.hud_scale() * minf(1.0, _face.size.y / 760.0)
	var middle := _face.size * 0.5
	var grown := smoothstep(0.0, 1.0, _grow)
	_face.draw_rect(Rect2(Vector2.ZERO, _face.size), Color(0, 0, 0, 0.28 * grown))
	_face.draw_set_transform(middle, 0.0, Vector2.ONE * size * lerpf(0.92, 1.0, grown))
	var here := rows[at]
	var tone: Color = here[4]
	_face.draw_circle(Vector2.ZERO, CORE, PLATE, true, -1.0, true)
	_face.draw_arc(Vector2.ZERO, CORE, 0.0, TAU, 96, Color(tone, 0.85), 3.0, true)
	for i in rows.size():
		var way := Vector2.from_angle(TAU * i / rows.size() - PI * 0.5)
		var spot := way * RING
		var mine := i == at
		var color: Color = rows[i][4]
		if mine:
			_face.draw_line(way * CORE, way * (RING - DOT - 4.0), color, 4.0, true)
		_face.draw_circle(spot, DOT + (6.0 if mine else 0.0), color if mine else PLATE, true, -1.0, true)
		_face.draw_arc(spot, DOT + (6.0 if mine else 0.0), 0.0, TAU, 48, Color(color, 1.0 if mine else 0.7), 2.0, true)
		_words(spot + Vector2(0, 6), String(rows[i][1]), 17, Color("1D1622") if mine else INK, DOT * 2.0 - 10.0)
	_words(Vector2(0, -112), title, 13, MUTED, CORE * 1.4)
	_words(Vector2(0, -70), String(here[2]), 25, tone, CORE * 1.8)
	_words(Vector2(0, -46), String(here[3]), 15, INK, CORE * 1.8)
	if String(here[0]).is_valid_int():
		_draw_live(int(here[0]), tone)
	_words(Vector2(0, 124), "LET GO TO TUNE IN", 12, MUTED, CORE * 1.3)


## What the station is playing this very second, before anyone tunes in.
func _draw_live(station: int, tone: Color) -> void:
	var now: float = _library.now()
	var slot := Schedule.now_on(station, now)
	var song: Array = Songs.ALL[slot["song"]]
	_words(Vector2(0, 0), "COMING UP" if slot["talking"] else "NOW PLAYING", 12, MUTED, CORE * 1.6)
	_words(Vector2(0, 26), String(song[0]), 20, INK, CORE * 1.86)
	_words(Vector2(0, 48), String(song[1]), 15, MUTED, CORE * 1.8)
	var share := clampf(inverse_lerp(slot["from"], slot["until"], now), 0.0, 1.0)
	_face.draw_rect(Rect2(-90, 66, 180, 4), Color(1, 1, 1, 0.16))
	_face.draw_rect(Rect2(-90, 66, 180.0 * share, 4), tone)
	if slot["talking"]:
		var host: String = Stations.LIST[station]["host"]
		_words(Vector2(0, 92), "ON AIR" + (": " + host.to_upper() if host != "" else ""), 12, tone, CORE * 1.6)


## Centred, and smaller where it would not fit.
func _words(spot: Vector2, text: String, size: int, color: Color, room: float) -> void:
	var font := _face.get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	while wide > room and size > 9:
		size -= 1
		wide = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if wide > room:
		while wide > room and text.length() > 4:
			text = text.left(-2).strip_edges() + "…"
			wide = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_face.draw_string(font, (spot - Vector2(wide * 0.5, 0)).round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
