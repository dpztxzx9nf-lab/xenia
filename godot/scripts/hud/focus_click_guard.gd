extends Node
## The click that brings the player back to the game only does that. Until its button is let go
## the player's controls are held as they are for chat, so it cannot fire, aim or build.

const JUST_FOCUSED_MS := 250  # The click that focuses the window arrives right after the focus.
const WHEEL: Array[MouseButton] = [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]
const SETTLE := 2  # Physics frames after the release, for whatever still reads this press.

## Is a menu or panel using the pointer?
var pointer_in_use := Callable()

var _world: Node
var _player: Node
var _focused := true
var _focused_at := -JUST_FOCUSED_MS
var _down: Dictionary[int, bool] = {}
var _settle := 0


func setup(world: Node, player: Node) -> void:
	name = "FocusClickGuard"
	_world = world
	_player = player


func _ready() -> void:
	_focused = get_window().has_focus() or DisplayServer.get_name() == "headless"
	get_window().focus_exited.connect(_on_focus_exited)
	get_window().focus_entered.connect(_on_focus_entered)


func swallowing() -> bool:
	return _settle > 0


func _on_focus_exited() -> void:
	_focused = false
	_down.clear()  # The release goes to another window.


func _on_focus_entered() -> void:
	_focused = true
	_focused_at = Time.get_ticks_msec()


func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index in WHEEL:
		return
	if not swallowing():
		if not event.pressed or not _brings_back():
			return
		_player.chat_controls_locked = true
		Input.mouse_mode = Boot.gameplay_mouse_mode()
	_settle = SETTLE
	if event.pressed:
		_down[event.button_index] = true
	else:
		_down.erase(event.button_index)
	get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if _settle == 0 or not _down.is_empty():
		return
	_settle -= 1
	if _settle == 0 and not _chatting():
		_player.chat_controls_locked = false


func _brings_back() -> bool:
	if Boot.map_open or _player.chat_controls_locked or _player.overlay_locked or _player.match_controls_locked \
			or Settings.menu_open() or (pointer_in_use.is_valid() and pointer_in_use.call()):
		return false
	return not _focused or Time.get_ticks_msec() - _focused_at < JUST_FOCUSED_MS or _pointer_free()


func _pointer_free() -> bool:
	return DisplayServer.get_name() != "headless" and Input.mouse_mode != Boot.gameplay_mouse_mode()


func _chatting() -> bool:
	var chat: Control = _world.get("_world_chat")
	return chat != null and chat.visible
