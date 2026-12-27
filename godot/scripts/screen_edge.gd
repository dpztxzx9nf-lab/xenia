extends CanvasLayer
## A tint around the edge of the screen: a hit, bleeding or the cold. The middle, where the fight
## is, stays as it was. It lies under the whole HUD, and nothing is drawn while there is nothing
## to show.

const SHADER := preload("res://shaders/screen_edge.gdshader")
const UNDER_HUD := 0
const WARM_FRAMES := 3  # Drawn unseen this long, so that the first hit does not wait for the shader.

var strength := 0.0

var _rect: ColorRect
var _paint: ShaderMaterial
var _warm := WARM_FRAMES
var _tint := Color.TRANSPARENT
var _toward := Vector2.INF


func _init(inner := 0.62) -> void:
	layer = UNDER_HUD
	_paint = ShaderMaterial.new()
	_paint.shader = SHADER
	_paint.set_shader_parameter("inner", inner)
	_rect = ColorRect.new()
	_rect.material = _paint
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)


func _process(_delta: float) -> void:
	_warm -= 1
	if _warm <= 0:
		set_process(false)
		_rect.visible = strength > 0.0


## `toward` is where on the screen it is strongest, y down. Zero is all round.
func show_edge(tint: Color, how: float, toward := Vector2.ZERO) -> void:
	how = clampf(how, 0.0, 1.0)
	if how == strength and (how == 0.0 or tint == _tint and toward == _toward):
		return
	strength = how
	_rect.visible = how > 0.0 or _warm > 0
	_paint.set_shader_parameter("strength", how)
	if how <= 0.0:
		return
	if tint != _tint:
		_tint = tint
		_paint.set_shader_parameter("tint", tint)
	if toward != _toward:
		_toward = toward
		_paint.set_shader_parameter("toward", toward)
