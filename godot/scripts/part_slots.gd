extends Control
## Tiles for the places of a thing that takes parts: a row above it and a row under it, each tile
## joined to its place by a thin line. It knows nothing of guns. Give it the places with `deal`,
## what is in them with `fill`, and every frame where they are on the screen with `follow`.

signal chosen(place: String)

const UiKit := preload("res://scripts/hud/ui_kit.gd")

const TILE := Vector2(148.0, 92.0)
const PICTURE := Rect2(10.0, 20.0, 128.0, 48.0)
const GAP := 14.0

## The part of the screen the rows may use. They stand along its top and its bottom.
var area := Rect2()
var active := ""
## Place -> {"tile", "picture", "words", "badge", "under", "spot"}.
var _places := {}
var _above: Array[String] = []
var _below: Array[String] = []


func _init() -> void:
	name = "Slots"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Both rows from left to right, as [place, title] pairs.
func deal(above: Array, below: Array) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_places.clear()
	_above.clear()
	_below.clear()
	for row: Array in above:
		_above.append(String(row[0]))
		_raise(String(row[0]), String(row[1]), false)
	for row: Array in below:
		_below.append(String(row[0]))
		_raise(String(row[0]), String(row[1]), true)


## No picture means that nothing is fitted there. The badge says how many parts could go in.
func fill(place: String, words: String, picture: Texture2D, badge := "") -> void:
	var it: Dictionary = _places[place]
	(it["picture"] as TextureRect).texture = picture
	(it["plus"] as Label).visible = picture == null
	(it["words"] as Label).text = words
	(it["words"] as Label).add_theme_color_override("font_color", UiKit.INK if picture else UiKit.MUTED)
	(it["badge"] as Label).text = badge


func mark(place: String) -> void:
	active = place
	for one: String in _places:
		UiKit.choose(_places[one]["tile"], one == place)
		if one != place:
			(_places[one]["tile"] as Button).add_theme_stylebox_override("normal", UiKit.box(Color(UiKit.PLATE, 0.90), UiKit.LINE, 1))


func tile(place: String) -> Button:
	return _places[place]["tile"] if _places.has(place) else null


## The tiles of one row, from left to right.
func row(under: bool) -> Array[Button]:
	var made: Array[Button] = []
	for place in (_below if under else _above):
		made.append(_places[place]["tile"])
	return made


func follow(spots: Dictionary) -> void:
	_lay(_above, area.position.y)
	_lay(_below, area.end.y - TILE.y)
	for place: String in _places:
		_places[place]["spot"] = spots.get(place, Vector2.INF)
	queue_redraw()


func _lay(places: Array[String], y: float) -> void:
	var step := (area.size.x - TILE.x) / maxf(places.size() - 1, 1.0)
	step = clampf(step, TILE.x + GAP, TILE.x * 2.1)
	var from := area.get_center().x - (step * (places.size() - 1) + TILE.x) * 0.5
	for i in places.size():
		(_places[places[i]]["tile"] as Button).position = Vector2(from + step * i, y).round()


func _draw() -> void:
	# A place that is off to the side or behind a tile gets no line.
	var open := area.grow_individual(0.0, -TILE.y, 0.0, -TILE.y)
	if not open.has_area():
		return
	for place: String in _places:
		var it: Dictionary = _places[place]
		var spot: Vector2 = it["spot"]
		if not open.has_point(spot):
			continue
		var at: Vector2 = (it["tile"] as Button).position
		var from := at + Vector2(TILE.x * 0.5, 0.0 if it["under"] else TILE.y)
		var on := place == active
		var tint := UiKit.AMBER if on else Color(UiKit.INK, 0.42)
		draw_line(from, spot, tint, 1.6 if on else 1.0, true)
		draw_circle(spot, 5.0, Color(UiKit.NIGHT, 0.9), true, -1.0, true)
		draw_circle(spot, 3.2, tint, true, -1.0, true)


func _raise(place: String, title: String, under: bool) -> void:
	var made := Button.new()
	made.name = place
	made.size = TILE
	made.custom_minimum_size = TILE
	made.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	made.pressed.connect(func() -> void: chosen.emit(place))
	add_child(made)
	var shown := TextureRect.new()
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shown.position = PICTURE.position
	shown.size = PICTURE.size
	made.add_child(shown)
	var plus := words_on(made, "+", 26, Color(UiKit.FAINT, 0.8), PICTURE, HORIZONTAL_ALIGNMENT_CENTER)
	words_on(made, title, 11, UiKit.AMBER, Rect2(10, 5, 90, 16))
	var badge := words_on(made, "", 11, UiKit.GOOD, Rect2(TILE.x - 90, 5, 80, 16), HORIZONTAL_ALIGNMENT_RIGHT)
	var words := words_on(made, "", 13, UiKit.INK, Rect2(8, TILE.y - 23, TILE.x - 16, 18), HORIZONTAL_ALIGNMENT_CENTER)
	_places[place] = {"tile": made, "picture": shown, "plus": plus, "words": words, "badge": badge, "under": under, "spot": Vector2.INF}


static func words_on(on: Control, said: String, size: int, tint: Color, where: Rect2, side := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var made := Label.new()
	made.text = said
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	made.add_theme_font_override("font", UiKit.font(650))
	made.add_theme_font_size_override("font_size", size)
	made.add_theme_color_override("font_color", tint)
	made.horizontal_alignment = side
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.clip_text = true
	made.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	made.position = where.position
	made.size = where.size
	on.add_child(made)
	return made
