extends CanvasLayer
## What the aerial gear shows on foot: a pill for the drone, the parachute's prompt, short notes,
## and the marks of whatever the drone has tagged, over the thing itself for as long as they last.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const GearPills := preload("res://scripts/hud/gear_pills.gd")

const INK := Color("FFF4D6")
const MUTED := Color("AEBBC9")
const PLATE := Color(0.11, 0.102, 0.133, 0.62)  # As in hud/glass.gd.
const PILL := Vector2(236.0, 30.0)
const TINTS := {"zombie": Color("FF4B3E"), "raider": Color("FF8A22"), "vehicle": Color("35D6FF"), "loot": Color("F7B317")}
const NOTE_FOR := 2.6

var tags: Array[Dictionary] = []
var prompt := ""
var pill := ""
var pill_tint := MUTED
var pill_stays := false
var pill_news := ""
var note := ""

var _note_left := 0.0
var _marks := Control.new()
var _group: Control
var _pill := Control.new()
var _drawn := ""


func _ready() -> void:
	name = "GearHud"
	layer = 7
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	_group = HUD_PREFS.anchored_group(self, Control.PRESET_BOTTOM_LEFT, Vector2(42, 0))
	_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill.position = Vector2(0, GearPills.LOWEST)
	_pill.size = PILL
	_pill.draw.connect(_draw_pill)
	_group.add_child(_pill)
	_pill.add_to_group(&"above_health")  # The squad plates start over it.
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _apply_settings() -> void:
	_group.scale = Vector2.ONE * HUD_PREFS.hud_scale()


func say(words: String) -> void:
	note = words
	_note_left = NOTE_FOR


func _process(delta: float) -> void:
	visible = not Boot.map_open
	_note_left -= delta
	if _note_left <= 0.0:
		note = ""
	_marks.visible = not tags.is_empty() or prompt != "" or note != ""
	if _marks.visible:
		_marks.queue_redraw()
	# Up for a moment when the drone is lost, rebuilt or ready again, and while it flies home.
	GearPills.present(_pill, 2, pill != "" and pill_stays, pill_news if pill != "" else "")
	if pill != _drawn:
		_drawn = pill
		_pill.queue_redraw()


func _draw_pill() -> void:
	var font := _pill.get_theme_default_font()
	var back := StyleBoxFlat.new()
	back.bg_color = PLATE
	back.set_corner_radius_all(15)
	_pill.draw_style_box(back, Rect2(Vector2.ZERO, PILL))
	_pill.draw_string(font, Vector2(12, 20), pill, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, INK)
	_pill.draw_circle(Vector2(PILL.x - 16, 15), 3.5, pill_tint)


func _draw_marks() -> void:
	var font := _marks.get_theme_default_font()
	var big := HUD_PREFS.hud_scale()
	var camera := get_viewport().get_camera_3d()
	if camera:
		for tag in tags:
			_draw_tag(font, camera, tag, big)
	var middle := _marks.size.y * 0.5
	if prompt != "":
		_line(middle + 150.0 * big, prompt, 18, big)
	if note != "":
		_line(middle + 190.0 * big, note, 16, big)


## On glass with its keys drawn as keys, as every other prompt.
func _line(y: float, words: String, tall: int, big: float) -> void:
	words = Glass.calm(words)
	var wide := Glass.line(null, Vector2.ZERO, words, tall, Glass.INK)
	_marks.draw_set_transform(Vector2(_marks.size.x * 0.5, y), 0.0, Vector2.ONE * big)
	_marks.draw_style_box(Glass.pane(), Rect2(-wide * 0.5 - 14.0, -tall * 0.36 - 17.0, wide + 28.0, 34.0))
	Glass.line(_marks, Vector2(-wide * 0.5, 0), words, tall, Glass.INK)
	_marks.draw_set_transform(Vector2.ZERO)


func _draw_tag(font: Font, camera: Camera3D, tag: Dictionary, big: float) -> void:
	var at: Vector3 = tag["at"]
	if camera.is_position_behind(at):
		return
	var spot := camera.unproject_position(at) - Vector2(0, 20.0 * big)
	if not Rect2(Vector2.ZERO, _marks.size).grow(30.0).has_point(spot):
		return
	var tint: Color = TINTS[tag["kind"]]
	var share := clampf(float(tag["left"]) / float(tag["whole"]), 0.0, 1.0)
	var r := 13.0 * big
	_marks.draw_circle(spot, r, PLATE)
	# The ring runs out with the twelve seconds.
	_marks.draw_arc(spot, r, -PI * 0.5, -PI * 0.5 + TAU * share, 40, tint, 3.0 * big, true)
	_draw_icon(spot, tag["kind"], tint, big)
	_marks.draw_colored_polygon([spot + Vector2(-5, 15.5) * big, spot + Vector2(5, 15.5) * big, spot + Vector2(0, 21) * big], tint)
	var words := "%s  %d m" % [tag["title"], roundi(camera.global_position.distance_to(at))]
	var tall := int(14 * big)
	var from := Vector2(spot.x - 100.0, spot.y - r - 7.0 * big)
	_marks.draw_string_outline(font, from, words, HORIZONTAL_ALIGNMENT_CENTER, 200.0, tall, 5, Color("16141A"))
	_marks.draw_string(font, from, words, HORIZONTAL_ALIGNMENT_CENTER, 200.0, tall, tint)


func _draw_icon(at: Vector2, kind: String, tint: Color, big: float) -> void:
	match kind:
		"zombie":  # A skull.
			_marks.draw_circle(at + Vector2(0, -1.5) * big, 6.0 * big, tint)
			_marks.draw_rect(Rect2(at + Vector2(-3.5, 2) * big, Vector2(7, 5) * big), tint)
			for side: float in [-1.0, 1.0]:
				_marks.draw_circle(at + Vector2(side * 2.4, -1.5) * big, 1.7 * big, Color("16141A"))
		"raider":  # Cross hairs.
			_marks.draw_arc(at, 5.0 * big, 0.0, TAU, 24, tint, 2.0 * big, true)
			for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				_marks.draw_line(at + way * 3.0 * big, at + way * 8.0 * big, tint, 2.0 * big)
		"vehicle":  # A car from the side.
			_marks.draw_rect(Rect2(at + Vector2(-8, -1) * big, Vector2(16, 5) * big), tint)
			_marks.draw_rect(Rect2(at + Vector2(-4.5, -5) * big, Vector2(9, 4) * big), tint)
			for side: float in [-1.0, 1.0]:
				_marks.draw_circle(at + Vector2(side * 4.5, 4.5) * big, 2.4 * big, tint)
		_:  # A crate with its band.
			_marks.draw_rect(Rect2(at + Vector2(-6.5, -5) * big, Vector2(13, 11) * big), tint)
			_marks.draw_rect(Rect2(at + Vector2(-6.5, -1.5) * big, Vector2(13, 2) * big), Color("16141A"))
			_marks.draw_rect(Rect2(at + Vector2(-1.5, -2) * big, Vector2(3, 4) * big), Color("16141A"))
