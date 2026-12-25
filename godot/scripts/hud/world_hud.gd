extends Node
## Looks after the open world's HUD as a whole: what stacks in the top-left corner, what hides
## behind the full map, the pause menu, and the click that brings the player back to the window.

const HudCurtain := preload("res://scripts/hud/hud_curtain.gd")
const HudDock := preload("res://scripts/hud/hud_dock.gd")
const PauseMenu := preload("res://scripts/hud/pause_menu.gd")
const FocusClickGuard := preload("res://scripts/hud/focus_click_guard.gd")
## A panel that frees the pointer without locking the player's controls joins this.
const POINTER_PANELS := &"pointer_panels"

var dock: HudDock
var pause: PauseMenu
var guard: FocusClickGuard

var _world: Node
var _map: Control


## Once the world has made all of its widgets.
static func boot(world: Node) -> Node:
	var made := new()
	made.name = "WorldHud"
	made._world = world
	world.add_child(made)
	return made


func _ready() -> void:
	dock = HudDock.new()
	add_child(dock)
	_fill_dock()
	guard = FocusClickGuard.new()
	guard.setup(_world, _world.player)
	guard.pointer_in_use = _panel_open
	_world.add_child.call_deferred(guard)
	pause = PauseMenu.new()
	pause.setup(_world)
	_world.add_child.call_deferred(pause)
	_world.player.camera_rig.on_escape = _on_escape
	_map = _world._full_map
	_map.add_to_group(HudCurtain.KEEP)
	_map.visibility_changed.connect(_on_map_changed)


func paused() -> bool:
	return pause != null and pause.is_open


func in_photo_mode() -> bool:
	var photo := _world.get_node_or_null("PhotoMode")
	return photo != null and photo.active


func _fill_dock() -> void:
	var trade: CanvasLayer = _world.trading.hud
	dock.add_row([_world.get_node_or_null("DevModeBadge/DevModeLabel")])
	dock.add_row(trade.money_chips())
	_world._net_label.add_theme_font_size_override("font_size", 16)  # One line at the normal size.
	dock.add_row([_world._net_label])
	dock.add_row([_world.field_hud.get_node_or_null("WeeklyJoinBadge")])
	dock.add_row([_world.stealth.decoys.hud_label()])


func _on_map_changed() -> void:
	if not is_inside_tree():
		return
	if _map.is_visible_in_tree():
		HudCurtain.of(_world).hold(&"map")
	else:
		HudCurtain.of(_world).release(&"map")


## An open panel closes on the same key by itself, and may not have heard it yet.
func _on_escape() -> bool:
	if _panel_open() or in_photo_mode():
		return false
	pause.open()
	return pause.is_open


func _panel_open() -> bool:
	if _world.player.overlay_locked and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		return true
	return get_tree().get_nodes_in_group(POINTER_PANELS).any(func(panel: CanvasLayer) -> bool: return panel.visible)
