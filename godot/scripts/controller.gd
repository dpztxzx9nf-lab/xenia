extends Node
## Map standard SDL/ Godot controller inputs without altering mouse or keyboard bindings.

const BUTTONS := {
	&"jump": JOY_BUTTON_A, &"crouch": JOY_BUTTON_B, &"reload": JOY_BUTTON_X,
	&"weapon_next": JOY_BUTTON_Y, &"weapon_prev": JOY_BUTTON_LEFT_SHOULDER,
	&"sprint": JOY_BUTTON_LEFT_STICK, &"pad_context": JOY_BUTTON_BACK,
	&"pad_back": JOY_BUTTON_B, &"toggle_camera_view": JOY_BUTTON_RIGHT_STICK,
	&"swap_camera_shoulder": JOY_BUTTON_RIGHT_SHOULDER,
	# The same button: it kicks, and swaps shoulders while aiming.
	&"kick": JOY_BUTTON_RIGHT_SHOULDER,
	&"interact": JOY_BUTTON_DPAD_UP,
}
const UI_BUTTONS := {
	&"ui_accept": JOY_BUTTON_A, &"ui_cancel": JOY_BUTTON_START,
	&"ui_up": JOY_BUTTON_DPAD_UP, &"ui_down": JOY_BUTTON_DPAD_DOWN,
	&"ui_left": JOY_BUTTON_DPAD_LEFT, &"ui_right": JOY_BUTTON_DPAD_RIGHT,
}
const AXES := {
	&"move_left": [JOY_AXIS_LEFT_X, -1.0], &"move_right": [JOY_AXIS_LEFT_X, 1.0],
	&"move_forward": [JOY_AXIS_LEFT_Y, -1.0], &"move_back": [JOY_AXIS_LEFT_Y, 1.0],
	&"pad_look_left": [JOY_AXIS_RIGHT_X, -1.0], &"pad_look_right": [JOY_AXIS_RIGHT_X, 1.0],
	&"pad_look_up": [JOY_AXIS_RIGHT_Y, -1.0], &"pad_look_down": [JOY_AXIS_RIGHT_Y, 1.0],
	&"weapon_aim": [JOY_AXIS_TRIGGER_LEFT, 1.0], &"attack": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
}

const STICK := 0.5  # How far a stick or trigger goes before it counts as used. They drift.
const MOUSE := 4.0  # And how far the mouse, which shakes on a table.

## Somebody has changed from one to the other.
signal hand_changed

var _pad := false
var _used := false


## Whether the player has a controller in hand: the last thing used, or before anything was, whether
## one is plugged in. Whatever names a key asks this.
func in_hand() -> bool:
	return _pad if _used else not Input.get_connected_joypads().is_empty()


## What a hint calls a key, for whichever of the two is in hand.
func either(key: String, pad: String) -> String:
	return pad if in_hand() else key


## Before any screen can take it.
func _note(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed or event is InputEventJoypadMotion and absf(event.axis_value) > STICK:
		_take(true)
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion and event.relative.length() > MOUSE:
		_take(false)


func _take(pad: bool) -> void:
	var was := in_hand()
	_used = true
	_pad = pad
	if was != pad:
		hand_changed.emit()


## The last one is unplugged.
func _on_plugged(_device: int, _connected: bool) -> void:
	if _pad and Input.get_connected_joypads().is_empty():
		_take(false)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_on_plugged)
	get_window().window_input.connect(_note)
	for action: StringName in BUTTONS:
		_set_button(action, BUTTONS[action])
	for action: StringName in UI_BUTTONS:
		if InputMap.has_action(action):
			for prior: InputEvent in InputMap.action_get_events(action):
				if prior is InputEventJoypadButton or prior is InputEventJoypadMotion:
					InputMap.action_erase_event(action, prior)
		_set_button(action, UI_BUTTONS[action])
	for action: StringName in AXES:
		var axis: Array = AXES[action]
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.0)
		var event := InputEventJoypadMotion.new()
		event.device = -1
		event.axis = axis[0]
		event.axis_value = axis[1]
		InputMap.action_add_event(action, event)


func _set_button(action: StringName, button: JoyButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var event := InputEventJoypadButton.new()
	event.device = -1
	event.button_index = button
	InputMap.action_add_event(action, event)




func consume_gameplay_button(event: InputEvent) -> void:
	if not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	for action in ["jump", "crouch", "reload", "weapon_next", "weapon_prev", "sprint", "weapon_aim", "attack", "toggle_camera_view", "swap_camera_shoulder", "kick"]:
		if event.is_action_pressed(action):
			Input.action_release(action)
