extends RefCounted
## The one look of every menu, panel and prompt: warm cream words on dark violet plates, and amber
## for whatever can be done. A screen takes its colours from here instead of picking its own, and
## its plain buttons, fields and bars get theirs from `dress_everything`.

const NIGHT := Color("0D0913")  # Behind an open screen, mostly see-through.
const PLATE := Color("1F1828")
const WELL := Color("17111E")  # What is sunk into a plate: fields, tracks, empty slots.
const CARD := Color("30263A")
const CARD_HOT := Color("49384F")
const LINE := Color("5F4D66")
const INK := Color("FFF3E0")
const MUTED := Color("CBBDC8")
const FAINT := Color("8C7D8C")  # What cannot be had now.
const AMBER := Color("FFB45E")
const AMBER_DEEP := Color("6B452F")  # Under cream words, for what is chosen.
const ON_AMBER := Color("33202A")
const GOOD := Color("8FD98B")
const BAD := Color("FF6B57")
const BLUE := Color("7CC3DE")

const ROUND := 8
const PLATE_ROUND := 12
const INTER := "res://assets/fonts/Inter.ttf"

static var _weights: Dictionary[int, Font] = {}
static var _far: FontVariation


## Inter, from 400 to 700. Its numbers are all as wide as each other, so a count does not shiver.
static func font(weight := 600) -> Font:
	if not _weights.has(weight):
		var made := FontVariation.new()
		made.base_font = load(INTER)
		made.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
		made.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
		_weights[weight] = made
	return _weights[weight]


## The same letters for words that float in the world, whole at any distance.
static func far_font() -> Font:
	if _far == null:
		var letters: FontFile = load(INTER).duplicate()
		letters.generate_mipmaps = true
		_far = font(650).duplicate()
		_far.base_font = letters
	return _far


static func box(fill: Color, edge := Color.TRANSPARENT, border := 0, corner := ROUND, pad := Vector2(14, 7)) -> StyleBoxFlat:
	var made := StyleBoxFlat.new()
	made.bg_color = fill
	made.border_color = edge
	made.set_border_width_all(border)
	made.set_corner_radius_all(corner)
	made.content_margin_left = pad.x
	made.content_margin_right = pad.x
	made.content_margin_top = pad.y
	made.content_margin_bottom = pad.y
	return made


## What a screen stands on.
static func plate(pad := 20.0, alpha := 0.96) -> StyleBoxFlat:
	return box(Color(PLATE, alpha), LINE, 1, PLATE_ROUND, Vector2(pad, pad))


## A part of a screen with a border of its own.
static func card(edge := LINE, pad := 12.0) -> StyleBoxFlat:
	return box(CARD, edge, 1, ROUND, Vector2(pad, pad * 0.75))


## A button that is the chosen one of several.
static func choose(button: Button, chosen: bool) -> void:
	if chosen:
		button.add_theme_stylebox_override("normal", box(AMBER_DEEP, AMBER, 1))
		button.add_theme_color_override("font_color", INK)
	else:
		button.remove_theme_stylebox_override("normal")
		button.remove_theme_color_override("font_color")


## The one thing a screen is for.
static func main_action(button: Button) -> void:
	button.add_theme_stylebox_override("normal", box(AMBER))
	button.add_theme_stylebox_override("hover", box(AMBER.lightened(0.25)))
	button.add_theme_stylebox_override("pressed", box(AMBER.darkened(0.12)))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, ON_AMBER)


## Every control that is not told otherwise looks like this. Boot calls it once.
static func dress_everything() -> void:
	var look := ThemeDB.get_default_theme()
	# Signs in the world keep the letters they were painted with.
	var painted := look.default_font if look.default_font else ThemeDB.fallback_font
	# With smaller copies of themselves, or they break into dots a few metres away.
	if painted is FontFile:
		painted.generate_mipmaps = true
	for kind: String in ["Label3D", "TextMesh"]:
		look.set_font("font", kind, painted)
	look.default_font = font(500)
	for kind: String in ["Button", "OptionButton", "MenuButton"]:
		look.set_stylebox("normal", kind, box(CARD, LINE, 1))
		look.set_stylebox("hover", kind, box(CARD_HOT, AMBER, 1))
		look.set_stylebox("pressed", kind, box(AMBER_DEEP, AMBER, 1))
		look.set_stylebox("hover_pressed", kind, box(AMBER_DEEP.lightened(0.08), AMBER, 1))
		look.set_stylebox("disabled", kind, box(Color(CARD, 0.35), Color(LINE, 0.4), 1))
		look.set_stylebox("focus", kind, _ring())
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			look.set_color(state, kind, INK)
		look.set_color("font_disabled_color", kind, FAINT)
	look.set_stylebox("normal", "LineEdit", box(WELL, LINE, 1))
	look.set_stylebox("read_only", "LineEdit", box(WELL, Color(LINE, 0.4), 1))
	look.set_stylebox("focus", "LineEdit", _ring())
	look.set_color("font_color", "LineEdit", INK)
	look.set_color("font_placeholder_color", "LineEdit", FAINT)
	look.set_color("caret_color", "LineEdit", AMBER)
	look.set_stylebox("background", "ProgressBar", box(WELL, Color.TRANSPARENT, 0, 4, Vector2.ZERO))
	look.set_stylebox("fill", "ProgressBar", box(AMBER, Color.TRANSPARENT, 0, 4, Vector2.ZERO))
	look.set_stylebox("panel", "TooltipPanel", box(PLATE, LINE, 1, 6, Vector2(10, 6)))
	look.set_color("font_color", "TooltipLabel", INK)
	for bar: String in ["VScrollBar", "HScrollBar"]:
		look.set_stylebox("scroll", bar, box(Color(WELL, 0.7), Color.TRANSPARENT, 0, 4, Vector2(4, 4)))
		look.set_stylebox("scroll_focus", bar, box(Color(WELL, 0.7), Color.TRANSPARENT, 0, 4, Vector2(4, 4)))
		look.set_stylebox("grabber", bar, box(LINE, Color.TRANSPARENT, 0, 4, Vector2(4, 4)))
		look.set_stylebox("grabber_highlight", bar, box(AMBER, Color.TRANSPARENT, 0, 4, Vector2(4, 4)))
		look.set_stylebox("grabber_pressed", bar, box(AMBER, Color.TRANSPARENT, 0, 4, Vector2(4, 4)))


static func _ring() -> StyleBoxFlat:
	var ring := box(Color.TRANSPARENT, INK, 2)
	ring.draw_center = false
	return ring
