extends Panel

## Dark plate behind score and status text, in the Team Deathmatch scoreboard style.
## It follows the text it is given and never moves it.
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const FILL := Color(UiKit.PLATE, 0.90)
const LIGHT_FILL := Color(UiKit.PLATE, 0.72)
const STEP := 8.0 # widths move in steps, so a ticking clock does not make the edge shiver

var _items: Array[Control] = []
var _pad := Vector2(10, 5)
var _least := 0.0


static func behind(items: Array[Control], light := true, pad := Vector2(10, 5), least_width := 0.0) -> Panel:
	var plate := new()
	plate._items = items
	plate._pad = pad
	plate._least = least_width
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := StyleBoxFlat.new()
	skin.bg_color = LIGHT_FILL if light else FILL
	skin.set_corner_radius_all(8)
	plate.add_theme_stylebox_override("panel", skin)
	# First in the canvas layer of the first item, so it draws under all text there.
	var home: Node = items[0].get_parent()
	while not home is CanvasLayer:
		home = home.get_parent()
	home.add_child(plate)
	home.move_child(plate, 0)
	return plate


func _process(_delta: float) -> void:
	var area := Rect2()
	var found := false
	for item in _items:
		if not is_instance_valid(item) or not item.is_visible_in_tree():
			continue
		if item is Label and (item as Label).text.is_empty():
			continue
		var part := _drawn(item)
		area = area.merge(part) if found else part
		found = true
	visible = found
	if not found:
		return
	var wide := maxf(ceilf(area.size.x / STEP) * STEP, _least * _items[0].get_global_transform().get_scale().x)
	var extra := wide - area.size.x
	match _side():
		HORIZONTAL_ALIGNMENT_CENTER: area.position.x -= extra * 0.5
		HORIZONTAL_ALIGNMENT_RIGHT: area.position.x -= extra
	area.size.x = wide
	position = area.position - _pad
	size = area.size + _pad * 2.0


func _side() -> HorizontalAlignment:
	return (_items[0] as Label).horizontal_alignment if _items[0] is Label else HORIZONTAL_ALIGNMENT_LEFT


## The text itself, not the wide box some labels are laid out in.
func _drawn(item: Control) -> Rect2:
	var box := Rect2(Vector2.ZERO, item.size)
	if item is Label:
		var label := item as Label
		var text_size := label.get_minimum_size()
		if label.autowrap_mode != TextServer.AUTOWRAP_OFF:  # Its smallest size says nothing about its lines.
			var one := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
			text_size = Vector2(minf(one, label.size.x), label.size.y)
		match (item as Label).horizontal_alignment:
			HORIZONTAL_ALIGNMENT_CENTER: box.position.x = (item.size.x - text_size.x) * 0.5
			HORIZONTAL_ALIGNMENT_RIGHT: box.position.x = item.size.x - text_size.x
		match label.vertical_alignment:
			VERTICAL_ALIGNMENT_CENTER: box.position.y = (item.size.y - text_size.y) * 0.5
			VERTICAL_ALIGNMENT_BOTTOM: box.position.y = item.size.y - text_size.y
		box.size = text_size
	return item.get_global_transform() * box
