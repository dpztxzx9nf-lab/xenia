extends Control
## Six-slice tactical radial. The pointer or the right stick picks a slice; release confirms.

const SLICES: Array[Dictionary] = [
	{"id": "enemy", "label": "ENEMY SPOTTED", "tint": Color("FF3B3B")},
	{"id": "loot", "label": "LOOT HERE", "tint": Color("F7B317")},
	{"id": "regroup", "label": "REGROUP", "tint": Color("5CDB6A")},
	{"id": "ammo", "label": "NEED AMMO", "tint": Color("3FD6FF")},
	{"id": "quiet", "label": "HOLD FIRE", "tint": Color("C9B8FF")},
	{"id": "move", "label": "MOVING HERE", "tint": Color("F4F7FA")},
]
const INNER := 46.0
const OUTER := 132.0
const DEAD := 28.0

var hover := -1
var open := false

var _font: Font


func _ready() -> void:
	name = "CalloutWheel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	_font = get_theme_default_font()


func show_wheel() -> void:
	open = true
	visible = true
	hover = slice_at(_pointer())
	queue_redraw()


func hide_wheel() -> void:
	open = false
	visible = false
	hover = -1
	queue_redraw()


func tick() -> void:
	if not open:
		return
	hover = slice_at(_pointer())
	queue_redraw()


func chosen() -> String:
	if hover < 0 or hover >= SLICES.size():
		return ""
	return String(SLICES[hover]["id"])


func slice_at(offset: Vector2) -> int:
	if offset.length() < DEAD:
		return -1
	var turn := fposmod(atan2(offset.x, -offset.y), TAU)
	return int(floor(turn / (TAU / 6.0))) % 6


func _pointer() -> Vector2:
	var centre := get_viewport_rect().size * 0.5
	var mouse := get_viewport().get_mouse_position() if get_viewport() else centre
	var stick := Vector2(
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)
	)
	if stick.length() > 0.35:
		return stick * OUTER
	return mouse - centre


func _draw() -> void:
	if not open:
		return
	var centre := size * 0.5
	draw_circle(centre, OUTER + 10.0, Color(0.04, 0.05, 0.07, 0.55))
	for i in SLICES.size():
		var row: Dictionary = SLICES[i]
		var tint: Color = row["tint"]
		var lit := i == hover
		_slice(centre, i, Color(tint, 0.82 if lit else 0.38), Color(tint, 0.95 if lit else 0.55))
		var mid := -PI * 0.5 + (float(i) + 0.5) * (TAU / 6.0)
		var label_at := centre + Vector2(cos(mid), sin(mid)) * ((INNER + OUTER) * 0.52)
		var text := String(row["label"])
		var font := _font if _font else get_theme_default_font()
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, label_at + Vector2(-wide * 0.5, 4.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("FFF4D6") if lit else Color(0.86, 0.88, 0.9, 0.88))
	draw_circle(centre, INNER - 4.0, Color(0.07, 0.08, 0.1, 0.92))
	var hint := "CALLOUT"
	var font := _font if _font else get_theme_default_font()
	var wide := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	draw_string(font, centre + Vector2(-wide * 0.5, 4.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("FFF4D6"))


func _slice(centre: Vector2, index: int, fill: Color, edge: Color) -> void:
	var start := -PI * 0.5 + float(index) * (TAU / 6.0)
	var stop := start + TAU / 6.0
	var points := PackedVector2Array()
	points.append(centre + Vector2(cos(start), sin(start)) * INNER)
	var steps := 10
	for s in steps + 1:
		var a := lerpf(start, stop, float(s) / float(steps))
		points.append(centre + Vector2(cos(a), sin(a)) * OUTER)
	points.append(centre + Vector2(cos(stop), sin(stop)) * INNER)
	draw_colored_polygon(points, fill)
	draw_arc(centre, OUTER, start, stop, 12, edge, 2.0, true)
