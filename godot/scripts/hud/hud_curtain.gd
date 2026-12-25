extends Node
## Hides the gameplay HUD while something else owns the screen: photo mode, the full map or the
## pause menu. It never touches `visible`, which many widgets write every frame. It takes their
## canvas items out of the drawn layers instead, so lifting the curtain shows exactly what each
## widget wants shown by then, and what was hidden before stays hidden.

## Layers and items in this group are never covered.
const KEEP := &"over_the_hud"

var _world: Node
var _holds: Dictionary[StringName, Array] = {}  # Reason -> layers outside the world that go too.
var _covered: Dictionary[int, Array] = {}  # Instance id -> [visibility layer, mouse, focus] before.


## The one curtain of this world, made on first use.
static func of(world: Node) -> Node:
	var found := world.get_node_or_null("HudCurtain")
	if found == null:
		found = new()
		found.name = "HudCurtain"
		found._world = world
		world.add_child(found)
	return found


## True when it is really on screen: visible, and not behind a curtain.
static func is_shown(item: CanvasItem) -> bool:
	if not item.is_visible_in_tree():
		return false
	var at: Node = item
	while at is CanvasItem:
		if (at as CanvasItem).visibility_layer == 0:
			return false
		at = at.get_parent()
	return true


func hold(reason: StringName, others: Array = []) -> void:
	_holds[reason] = others
	for layer: CanvasLayer in _world.find_children("*", "CanvasLayer", true, false):
		_cover_layer(layer)
	for layer: Variant in others:
		if is_instance_valid(layer):
			_cover_layer(layer)
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)


func release(reason: StringName) -> void:
	if not _holds.erase(reason):
		return
	var wanted: Array = []
	for others: Array in _holds.values():
		wanted.append_array(others)
	for id: int in _covered.keys():
		var item := instance_from_id(id) as CanvasItem
		if item == null:
			_covered.erase(id)
		elif _holds.is_empty() or not (_world.is_ancestor_of(item) or item.get_parent() in wanted):
			_uncover(item)
	if _holds.is_empty() and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func holding(reason: StringName) -> bool:
	return _holds.has(reason)


## A widget made while the curtain is down belongs behind it as well.
func _on_node_added(node: Node) -> void:
	if node is CanvasItem and node.get_parent() is CanvasLayer and _world.is_ancestor_of(node):
		var layer: CanvasLayer = node.get_parent()
		if not layer.is_in_group(KEEP) and layer.get_viewport() == _world.get_viewport():
			_cover(node)


func _cover_layer(layer: CanvasLayer) -> void:
	if layer.is_in_group(KEEP) or layer.get_viewport() != _world.get_viewport():
		return
	for child in layer.get_children():
		if child is CanvasItem:
			_cover(child)


func _cover(item: CanvasItem) -> void:
	if _covered.has(item.get_instance_id()) or item.is_in_group(KEEP):
		return
	var control := item as Control
	_covered[item.get_instance_id()] = [item.visibility_layer] if control == null else \
			[item.visibility_layer, control.mouse_behavior_recursive, control.focus_behavior_recursive]
	item.visibility_layer = 0
	if control:
		# Out of sight, so out of reach of clicks and focus.
		control.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
		control.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED


func _uncover(item: CanvasItem) -> void:
	var before: Array = _covered[item.get_instance_id()]
	_covered.erase(item.get_instance_id())
	item.visibility_layer = before[0]
	if item is Control:
		item.mouse_behavior_recursive = before[1]
		item.focus_behavior_recursive = before[2]
