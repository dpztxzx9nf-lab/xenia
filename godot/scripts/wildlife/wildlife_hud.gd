extends CanvasLayer
## What a dog tells its owner without words: a small mark round the middle of the screen that
## points at what it is barking at, with how far off that is.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")
const RADIUS := 132.0
const HOLD := 2.2
const FADE := 0.5
const AMBER := Color("FFC23D")
const RED := Color("FF6A55")
const GREEN := Color("9BE096")

## In world metres.
var target := Vector3.ZERO
var words := ""
var tint := AMBER
var left := 0.0
## Clockwise from straight ahead, in radians.
var bearing := 0.0
var shown_times := 0

var _group: Control
var _dial: Control
var _label: Label


func _init() -> void:
	name = "DogCue"
	layer = 7
	_group = HUD_PREFS.anchored_group(self, Control.PRESET_CENTER, Vector2.ZERO)
	_dial = Control.new()
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.draw.connect(_draw_mark)
	_group.add_child(_dial)
	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 16)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.size = Vector2(260, 24)
	_group.add_child(_label)
	_group.visible = false


func _ready() -> void:
	_apply_settings()
	Settings.changed.connect(_apply_settings)


func _apply_settings() -> void:
	_group.scale = Vector2.ONE * HUD_PREFS.hud_scale()
	HUD_PREFS.contrast_label(_label)


func point_at(at: Vector3, text: String, colour: Color) -> void:
	target = at
	words = text
	tint = colour
	left = HOLD
	shown_times += 1


func showing() -> bool:
	return left > 0.0


## `here` is the player, in world metres, and `view` the way they look, flat.
func present(delta: float, here: Vector3, view: Vector3) -> void:
	left = maxf(0.0, left - delta)
	_group.visible = left > 0.0 and not Boot.map_open
	if left <= 0.0:
		return
	var out := (target - here) * Vector3(1, 0, 1)
	if out.length() > 0.05:
		bearing = -view.signed_angle_to(out, Vector3.UP)
	_group.modulate.a = clampf(left / FADE, 0.0, 1.0)
	_label.text = "%s  %d m" % [words, roundi(here.distance_to(target))]
	_label.add_theme_color_override("font_color", tint)
	_dial.queue_redraw()
	var spot := Vector2.UP.rotated(bearing) * (RADIUS + 30.0)
	_label.position = spot - _label.size * 0.5


func _draw_mark() -> void:
	var edge := Color(0.04, 0.05, 0.07, 0.75)
	var out := Vector2.UP.rotated(bearing)
	var side := out.orthogonal()
	var tip := out * (RADIUS + 10.0)
	var mark := PackedVector2Array([tip, out * (RADIUS - 6.0) + side * 11.0, out * (RADIUS - 1.0), out * (RADIUS - 6.0) - side * 11.0])
	var rim := PackedVector2Array(Array(mark).map(func(at: Vector2) -> Vector2: return out * RADIUS + (at - out * RADIUS) * 1.35))
	_dial.draw_colored_polygon(rim, edge)
	_dial.draw_colored_polygon(mark, tint)
	_dial.draw_arc(Vector2.ZERO, RADIUS - 12.0, out.angle() - 0.22, out.angle() + 0.22, 12, Color(tint, 0.55), 2.5, true)
