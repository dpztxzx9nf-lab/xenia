extends VBoxContainer
## How the run went, shown in the match menu once everyone is down.

const TILE := Color(1, 1, 1, 0.07)
const SOFT := Color("C9D3DE")
const GOLD := Color("FFC23D")
const ROWS := [["wave", "WAVE REACHED"], ["kills", "KILLS"], ["heads", "HEADSHOTS"], ["accuracy", "ACCURACY"], ["points", "POINTS EARNED"], ["best", "BEST WAVE"]]

var _values := {}
var _note: Label


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	add_child(grid)
	for row: Array in ROWS:
		var tile := PanelContainer.new()
		tile.custom_minimum_size = Vector2(198, 96)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var skin := StyleBoxFlat.new()
		skin.bg_color = TILE
		skin.set_corner_radius_all(9)
		skin.set_content_margin_all(12)
		tile.add_theme_stylebox_override("panel", skin)
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 0)
		tile.add_child(stack)
		stack.add_child(_text(row[1], 14, SOFT))
		_values[row[0]] = _text("", 38, GOLD if row[0] in ["wave", "points"] else Color.WHITE)
		stack.add_child(_values[row[0]])
		grid.add_child(tile)
	_note = _text("", 17, GOLD)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_note)
	hide()


## `run` has a value for each of ROWS. Accuracy goes from 0 to 1.
func fill(run: Dictionary, note: String) -> void:
	for key: String in _values:
		_values[key].text = "%d%%" % roundi(run[key] * 100.0) if key == "accuracy" else str(run[key])
	_note.text = note
	_note.visible = note != ""


func _text(words: String, points: int, tint: Color) -> Label:
	var made := Label.new()
	made.text = words
	made.add_theme_font_size_override("font_size", points)
	made.add_theme_color_override("font_color", tint)
	return made
