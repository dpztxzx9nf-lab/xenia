extends Node
## Looks after the open world's HUD as a whole: what stacks in the top-left corner, what hides
## behind the full map, the pause menu, and the click that brings the player back to the window.

const HudCurtain := preload("res://scripts/hud/hud_curtain.gd")
const Glass := preload("res://scripts/hud/glass.gd")
const MoneyCorner := preload("res://scripts/hud/money_corner.gd")
const HudDock := preload("res://scripts/hud/hud_dock.gd")
const PauseMenu := preload("res://scripts/hud/pause_menu.gd")
const FocusClickGuard := preload("res://scripts/hud/focus_click_guard.gd")
const GadgetWheel := preload("res://scripts/hud/gadget_wheel.gd")
const TacticalHud := preload("res://scripts/hud/tactical_hud.gd")
## A panel that frees the pointer without locking the player's controls joins this.
const POINTER_PANELS := &"pointer_panels"
const WEEKLY_FOR := 12.0  # Seconds. After that this week's rule is on the map and in the settings.

var dock: HudDock
var pause: PauseMenu
var guard: FocusClickGuard
var kit: TacticalHud
var wheel: GadgetWheel

var _world: Node
var _map: Control
var _weekly: Control
var _weekly_left := WEEKLY_FOR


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
	kit = TacticalHud.new()
	kit.setup(_world)
	_world.add_child.call_deferred(kit)
	wheel = GadgetWheel.new(_world)
	_world.add_child.call_deferred(wheel)
	_world.player.camera_rig.on_escape = _on_escape
	_map = _world._full_map
	_map.add_to_group(HudCurtain.KEEP)
	_map.visibility_changed.connect(_on_map_changed)


## The clock starts once the world can be seen.
func _process(delta: float) -> void:
	if _weekly == null:
		set_process(false)
		return
	if Boot.map_open or _world.player.get("joining_locked") == true:
		return
	_weekly_left -= minf(delta, 0.1)
	_weekly.modulate.a = clampf(_weekly_left, 0.0, 1.0)
	if _weekly_left <= 0.0:
		_weekly.visible = false
		set_process(false)


func paused() -> bool:
	return pause != null and pause.is_open


func _fill_dock() -> void:
	dock.add_row([_world.get_node_or_null("DevModeBadge/DevModeLabel")])
	add_child(MoneyCorner.new(_world))
	var away := Control.new()  # Its owner goes on writing into the old lines.
	away.visible = false
	add_child(away)
	for chip: Label in _world.trading.hud.money_chips():
		chip.reparent(away, false)
	_world._net_label.add_theme_font_size_override("font_size", 16)  # One line at the normal size.
	Glass.soften(_world._net_label)
	dock.add_row([_world._net_label])
	_weekly = _world.field_hud.get_node_or_null("WeeklyJoinBadge")
	if _weekly:
		_weekly.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN  # No wider than its words, or it touches the name of the place.
	dock.add_row([_weekly])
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
	if _panel_open():
		return false
	var bases: Variant = _world.get("player_bases")
	if is_instance_valid(bases) and bases.placing:
		bases.stop_placing()
		return true
	pause.open()
	return pause.is_open


func _panel_open() -> bool:
	if _world.player.overlay_locked and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		return true
	return get_tree().get_nodes_in_group(POINTER_PANELS).any(func(panel: CanvasLayer) -> bool: return panel.visible)
