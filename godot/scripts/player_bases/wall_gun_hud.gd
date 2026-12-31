extends CanvasLayer
## What whoever works the gun on a wall sees of it: the rounds, and the keys.

const Glass := preload("res://scripts/hud/glass.gd")
const EDGE := Vector2(34.0, 40.0)
const GAUGE := 150.0
const SAID_FOR := 2.5

var gun: Node3D
var _face := Control.new()
var _said := ""
var _said_left := 0.0
var _grow := 0.0


func _ready() -> void:
	layer = 6
	_face.set_anchors_preset(Control.PRESET_FULL_RECT)
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.draw.connect(_draw_face)
	add_child(_face)


func say(what: String) -> void:
	_said = what
	_said_left = SAID_FOR


func _process(delta: float) -> void:
	visible = not Boot.map_open
	_grow = move_toward(_grow, 1.0, delta * 5.0)
	_said_left -= delta
	_face.queue_redraw()


func _draw_face() -> void:
	var mount: Node3D = gun.mount
	if not is_instance_valid(mount.user):
		return
	var right := _face.size.x - EDGE.x
	var y := _face.size.y - EDGE.y
	var rounds: Dictionary = mount.bag()
	var left := int(rounds["mag"])
	var spare := Glass.write(_face, Vector2(right, y), "/ %d" % int(rounds["reserve"]), 24, Color(Glass.SOFT, Glass.SOFT.a * _grow), 1.0)
	Glass.write(_face, Vector2(right - spare - 10.0, y), str(left), 62, Color(Glass.RED if left <= int(mount.gun["belt"]) / 5 else Glass.INK, _grow), 1.0)
	var words := String(mount.gun["title"])
	if _said_left > 0.0:
		words = _said
	elif mount.reloading > 0.0:
		words = "New belt"
		Glass.bar(_face, Rect2(right - GAUGE, y + 10.0, GAUGE, 5.0), 1.0 - mount.reloading / float(mount.gun["reload"]), Glass.INK, 1, _grow)
	elif int(rounds["reserve"]) == 0 and left < int(mount.gun["belt"]):
		words = "%s  Belt for %d scrap" % [_name_of("reload"), gun.BELT_SCRAP]
	Glass.write(_face, Vector2(right, y - 62.0), words, 19, Color(Glass.SOFT, _grow), 1.0, 700)
	Glass.write(_face, Vector2(right, y - 90.0), "%s  Step away" % _name_of("interact"), 17, Color(Glass.SOFT, _grow * 0.8), 1.0, 600)


func _name_of(action: String) -> String:
	return Settings.pad_binding_label(action, Settings.values) if Controller.in_hand() else Settings.binding_label(action, Settings.values)
