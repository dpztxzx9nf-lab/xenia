extends Node
## Takes the canvas layers that show nothing out of the picture.
##
## Every part of the world brings a layer for its own prompt, and most of them are blank at any one
## time. The Compatibility renderer still goes through each of them on every frame, hidden or not,
## with a buffer of its own for each frame under way. A blank layer is therefore moved to a viewport
## that is never drawn. It is back on the screen in time for the first frame in which anything on it
## is shown, written or added.

const REST := 1500  # Milliseconds a layer stays after it was last needed.
const LOOKS_EACH_FRAME := 2
## These draw nothing by themselves. Anything else counts as something to see.
const PLAIN: Array[StringName] = [
	&"Control", &"Container", &"MarginContainer", &"VBoxContainer", &"HBoxContainer", &"BoxContainer", &"CenterContainer",
	&"GridContainer", &"AspectRatioContainer", &"Node2D",
]

var asleep: Dictionary[CanvasLayer, Array] = {}  # layer -> [[signal, what hears it], ...]
var _layers: Array[CanvasLayer] = []
var _woken: Dictionary[int, int] = {}  # layer id -> msec
var _next := 0
var _shelf := SubViewport.new()


func _ready() -> void:
	name = "IdleLayers"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shelf.size = Vector2i(2, 2)
	_shelf.disable_3d = true
	_shelf.gui_disable_input = true
	_shelf.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_shelf)
	for layer: CanvasLayer in get_tree().root.find_children("*", "CanvasLayer", true, false):
		_layers.append(layer)
	get_tree().node_added.connect(_on_added)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_added)
	for layer: CanvasLayer in asleep.keys():
		_wake(layer)


func _on_added(node: Node) -> void:
	if node is CanvasLayer:
		_layers.append(node)


func _process(_delta: float) -> void:
	for i in mini(LOOKS_EACH_FRAME, _layers.size()):
		_next = (_next + 1) % _layers.size()
		var layer: Variant = _layers[_next]
		if not is_instance_valid(layer):
			_layers.remove_at(_next)
			if _layers.is_empty():
				return
			continue
		if asleep.has(layer) or not layer.is_inside_tree() or layer.get_viewport() != get_viewport() or layer.follow_viewport_enabled:
			continue
		if layer.custom_viewport != null and layer.custom_viewport != get_viewport():
			continue
		if Time.get_ticks_msec() - int(_woken.get(layer.get_instance_id(), -REST)) < REST:
			continue
		var ears: Array[Signal] = [layer.visibility_changed, layer.child_entered_tree]
		if not layer.visible or not _shows(layer, ears):
			_sleep(layer, ears)


## Whether anything under `node` may be seen. Fills `ears` with whatever would change that.
func _shows(node: Node, ears: Array[Signal]) -> bool:
	for child in node.get_children():
		if child is CanvasLayer or child is Viewport:
			continue  # Those have a canvas of their own.
		if child is CanvasItem:
			ears.append(child.visibility_changed)
			if not child.visible:
				continue
			if not _blank(child):
				return true
			ears.append(child.draw)
		ears.append(child.child_entered_tree)
		if _shows(child, ears):
			return true
	return false


static func _blank(item: CanvasItem) -> bool:
	if item.has_method(&"_draw") or item.has_connections(&"draw"):
		return false
	if item is Label:
		return item.text.is_empty() and item.get_theme_stylebox(&"normal") is StyleBoxEmpty
	return StringName(item.get_class()) in PLAIN


func _sleep(layer: CanvasLayer, ears: Array[Signal]) -> void:
	var held: Array = []
	for ear in ears:
		# What is said with some of these signals is of no interest here.
		var heard := _wake.bind(layer).unbind(1) if ear.get_name() == &"child_entered_tree" else _wake.bind(layer)
		ear.connect(heard)
		held.append([ear, heard])
	var gone := _forget.bind(layer)
	layer.tree_exiting.connect(gone)
	held.append([layer.tree_exiting, gone])
	asleep[layer] = held
	layer.custom_viewport = _shelf


func _wake(layer: CanvasLayer) -> void:
	if not asleep.has(layer):
		return
	_forget(layer)
	_woken[layer.get_instance_id()] = Time.get_ticks_msec()


func _forget(layer: CanvasLayer) -> void:
	for row: Array in asleep[layer]:
		var ear: Signal = row[0]
		if is_instance_valid(ear.get_object()) and ear.is_connected(row[1]):
			ear.disconnect(row[1])
	asleep.erase(layer)
	layer.custom_viewport = get_tree().root  # It cannot be set back to none.
