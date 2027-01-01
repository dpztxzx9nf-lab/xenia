extends CanvasLayer
## The screen goes dark over something that is not shown, and comes back once it is done. A blow ends it.

const CLOSES := 1.1
const STAYS := 1.6
const OPENS := 1.4

var player: CharacterBody3D
var _dark := ColorRect.new()
var _now := -1.0
var _meanwhile: Callable
var _health := 0.0


func _ready() -> void:
	name = "StoryVeil"
	layer = 40
	visible = false
	_dark.color = Color(0, 0, 0, 0)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dark)


## True until it is as dark as it gets, so that what changes can wait for that.
func is_closing() -> bool:
	return _now >= 0.0 and _meanwhile.is_valid()


func is_down() -> bool:
	return _now >= 0.0


func drop(meanwhile: Callable) -> void:
	if _now >= 0.0:
		return
	_now = 0.0
	_meanwhile = meanwhile
	_health = player.health
	player.overlay_locked = true
	visible = true


func _process(delta: float) -> void:
	if _now < 0.0:
		return
	_now += delta
	if player.dying or player.health < _health - 0.5:
		lift()
		return
	_health = player.health
	if _now >= CLOSES:
		_do_it()
	_dark.color.a = smoothstep(0.0, CLOSES, _now) if _now < CLOSES else 1.0 - smoothstep(0.0, OPENS, _now - CLOSES - STAYS)
	if _now >= CLOSES + STAYS + OPENS:
		lift()


func _do_it() -> void:
	if _meanwhile.is_valid():
		var work := _meanwhile
		_meanwhile = Callable()
		work.call()


## Back to the game at once. What was to happen has happened all the same.
func lift() -> void:
	if _now < 0.0:
		return
	_now = -1.0
	_dark.color.a = 0.0
	visible = false
	player.overlay_locked = false
	_do_it()
