extends CanvasLayer
## A picture that the player holds up to compare with what is in front of them. It stands at the left
## edge of the screen, and makes way while they aim or look at the map.

const HUD_PREFS := preload("res://scripts/hud_preferences.gd")

const WIDE := 300.0
const EDGE := 26.0
const TURN := -0.035
const FADES := 0.25

var showing := ""

var _print := TextureRect.new()
var _seen := 0.0


func _ready() -> void:
	name = "StoryPicture"
	layer = 7
	_print.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_print.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_print.rotation = TURN
	add_child(_print)
	visible = false


## "" puts it away.
func hold(path: String) -> void:
	if path == showing:
		return
	showing = path
	if path != "":
		_print.texture = load(path)


func _process(delta: float) -> void:
	var up: bool = showing != "" and not Boot.map_open and not get_parent().player.is_aiming()
	_seen = move_toward(_seen, 1.0 if up else 0.0, delta / FADES)
	visible = _seen > 0.0 and _print.texture != null
	if not visible:
		return
	var view := get_viewport().get_visible_rect().size
	var wide := WIDE * HUD_PREFS.hud_scale()
	_print.size = Vector2(wide, wide * _print.texture.get_height() / _print.texture.get_width())
	_print.position = Vector2(EDGE - (1.0 - _seen) * 40.0, (view.y - _print.size.y) * 0.5)
	_print.modulate.a = _seen
