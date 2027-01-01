extends CanvasLayer
## The Gunsmith at a bench out in the open world: the same studio as in the main menu, laid over
## the game, with only the guns and the loose parts that the player carries. The world goes on
## behind it, so a hit closes it.

## Someone wants the blueprint mods instead. Only the benches that have them listen.
signal mods_wanted

const Studio := preload("res://scripts/gunsmith.gd")

var player: Node
## The weapon that lies on the bench.
var kind: String:
	get:
		return studio._kind if studio else ""
var studio: Studio

var _was_mouse := Input.MOUSE_MODE_CAPTURED
var _frame: SubViewportContainer
var _leaving := false


func _init() -> void:
	name = "GunsmithField"
	layer = 12
	visible = false


func is_open() -> bool:
	return studio != null


## The guns on this player that take parts, the one in hand first.
static func guns_of(who: Node) -> Array:
	if who == null:
		return []
	var made: Array = who.owned_weapons.filter(func(one: String) -> bool: return WeaponBuild.supports(one))
	var held := String(who.get("weapon"))
	if held in made:
		made.erase(held)
		made.push_front(held)
	return made


## With the gun in hand, or with another one that is carried.
func open_for(who: Node, gun := "") -> bool:
	var guns := guns_of(who)
	if gun in guns:
		guns.erase(gun)
		guns.push_front(gun)
	var world: Node = GunParts.world.get_ref() if GunParts.world else null
	var logistics: Node = world.get("logistics") if world else null
	if is_open() or guns.is_empty() or logistics == null:
		return false
	player = who
	_was_mouse = Input.mouse_mode
	player.overlay_locked = true
	if not player.hurt.is_connected(_hit):
		player.hurt.connect(_hit)
	_frame = SubViewportContainer.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_frame)
	var view := SubViewport.new()
	view.name = "Stage"
	view.own_world_3d = true
	view.handle_input_locally = false
	view.gui_disable_input = true
	view.audio_listener_enable_3d = true
	view.msaa_3d = get_viewport().msaa_3d
	view.size_2d_override_stretch = true
	_frame.add_child(view)
	get_viewport().size_changed.connect(_fit)
	_fit()
	studio = Studio.new()
	studio.name = "Studio"
	studio.pack = logistics.pack
	studio.carried = guns
	studio.stage = view
	studio.left.connect(func() -> void: _leaving = true)
	studio.mods_wanted.connect(func() -> void: mods_wanted.emit())
	add_child(studio)
	(studio.get_node("HUD") as CanvasLayer).layer = layer + 1
	(studio.get_node("HUD/Root") as Control).find_child("Mods", true, false).visible = not mods_wanted.get_connections().is_empty()
	visible = true
	return true


func close() -> void:
	_leaving = false
	if not is_open():
		return
	get_viewport().size_changed.disconnect(_fit)
	visible = false
	for child in get_children():
		remove_child(child)
		child.queue_free()
	studio = null
	_frame = null
	if is_instance_valid(player):
		player.overlay_locked = false
		if player.hurt.is_connected(_hit):
			player.hurt.disconnect(_hit)
	Input.mouse_mode = _was_mouse


func _hit(_amount: float, _stopped: bool) -> void:
	_leaving = true


## Drawn with every pixel of the window, and measured like the rest of the screen.
func _fit() -> void:
	var stage := _frame.get_child(0) as SubViewport
	stage.size = get_window().size
	stage.size_2d_override = Vector2i(get_viewport().get_visible_rect().size)
	_frame.scale = get_viewport().get_visible_rect().size / Vector2(stage.size)


## Closed here and not where it is asked for, so that the key that closes it does nothing else.
func _process(_delta: float) -> void:
	if is_open() and (_leaving or Boot.map_open or player.get("dying") == true or player.get("in_match") == true):
		close()
