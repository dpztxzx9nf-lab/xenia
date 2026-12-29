extends RefCounted
## Sheets of dark glass with buttons on them, in the look of glass.gd: no lines around things,
## words as anyone would write them, and one white button for what the sheet is there to do.

const Glass := preload("res://scripts/hud/glass.gd")

const ROUND := 30.0


## Puts frosted glass under a panel. It follows the panel when that grows, moves or is scaled.
static func frost(panel: PanelContainer, pad := Vector2(28, 24)) -> void:
	var clear := StyleBoxEmpty.new()
	clear.content_margin_left = pad.x
	clear.content_margin_right = pad.x
	clear.content_margin_top = pad.y
	clear.content_margin_bottom = pad.y
	panel.add_theme_stylebox_override("panel", clear)
	var under := ColorRect.new()
	under.name = "Glass"
	under.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paint := Glass.frost(Color(Glass.SHEET, 0.82), ROUND)
	under.material = paint
	panel.get_parent().add_child(under)
	panel.get_parent().move_child(under, panel.get_index())
	var follow := func() -> void:
		under.position = panel.position
		under.size = panel.size
		under.scale = panel.scale
		under.pivot_offset = panel.pivot_offset
		paint.set_shader_parameter("size", panel.size)
	panel.item_rect_changed.connect(follow)
	follow.call()


static func words(said: String, size: int, tint := Glass.INK, weight := 600) -> Label:
	var made := Label.new()
	made.text = said
	made.add_theme_font_override("font", Glass.font(weight))
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	return made


static func button(said: String, deed: Callable) -> Button:
	var made := Button.new()
	made.text = said
	made.add_theme_font_override("font", Glass.font(600))
	made.add_theme_font_size_override("font_size", 16)
	made.custom_minimum_size.y = 40.0
	if deed.is_valid():
		made.pressed.connect(deed)
	dress(made)
	return made


## `on` is for the one of several that is chosen.
static func dress(made: Button, on := false, corner := 14) -> void:
	var rest := Glass.CELL_ON if on else Glass.CELL
	_paint(made, {"normal": rest, "hover": Color(1, 1, 1, rest.a + 0.07), "pressed": Glass.CELL_ON, "hover_pressed": Color(1, 1, 1, 0.27), "disabled": Glass.CELL_EMPTY}, corner)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		made.add_theme_color_override(state, Glass.INK)
	made.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))


## The white one.
static func main(made: Button, corner := 14) -> void:
	_paint(made, {"normal": Color(1, 1, 1, 0.94), "hover": Color.WHITE, "pressed": Color(1, 1, 1, 0.75), "hover_pressed": Color(1, 1, 1, 0.75), "disabled": Glass.CELL_EMPTY}, corner)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		made.add_theme_color_override(state, Glass.DARK)
	made.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))


static func _paint(made: Button, fills: Dictionary, corner: int) -> void:
	for state: String in fills:
		made.add_theme_stylebox_override(state, Glass.pane(fills[state], corner, Vector2(14, 6)))
	# Where a controller is. It stands a little off, so that it shows on the white button too.
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = Glass.INK
	ring.set_border_width_all(2)
	ring.set_corner_radius_all(corner + 3)
	ring.set_expand_margin_all(3.0)
	made.add_theme_stylebox_override("focus", ring)
