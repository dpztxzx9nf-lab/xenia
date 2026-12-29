extends Node
## Lets a controller, or the arrow keys, use a screen that is made of buttons. Put it into one:
##
##   PadFocus.new().attach(_panel, close)
##
## It gives the first button the focus when something is needed to start from, and B shuts the
## screen. A mouse never sees any of it.

const WAYS: Array[StringName] = [&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_accept"]

var _panel: Control
var _shut: Callable


func attach(panel: Control, shut: Callable) -> void:
	name = "PadFocus"
	_panel = panel
	_shut = shut
	panel.add_child(self, false, Node.INTERNAL_MODE_BACK)


func _input(event: InputEvent) -> void:
	if not _panel.is_visible_in_tree():
		return
	if event.is_action_pressed("pad_back"):
		_shut.call()
		get_viewport().set_input_as_handled()
	elif focused() == null and WAYS.any(func(way: StringName) -> bool: return event.is_action_pressed(way)):
		first()
		get_viewport().set_input_as_handled()


## The button of this screen that has the focus.
func focused() -> Control:
	var now := get_viewport().gui_get_focus_owner()
	return now if now and _panel.is_ancestor_of(now) and now.is_visible_in_tree() and not now.is_queued_for_deletion() else null


func first() -> void:
	for each: Button in _panel.find_children("*", "Button", true, false):
		if each.is_visible_in_tree() and not each.disabled and not each.is_queued_for_deletion():
			each.grab_focus()
			return
