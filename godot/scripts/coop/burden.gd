extends Node
## Something heavy in this player's two hands. The gun goes away and there is no running. Reaching
## for a gun, pulling the trigger or anything else that needs hands puts it down. A tool that is held
## the same way, such as a fishing rod, has the trigger for itself.

signal put_down

const CarryPose := preload("res://scripts/coop/carry_pose.gd")

var player: CharacterBody3D
var swimmer: Object
var thing: Node3D  # In the world, in the hands of the body.
var apart := 0.2
var works := false  # It is a tool, and the trigger is for that.
var _held := ""  # The gun that was in them before.
var _in_view: Node3D  # The same in first person.
var _looks: Callable
var _pose: Callable  # How a body holds it, and
var _eye_pose: Callable  # how first person does, if not by two handles.


func setup(who: CharacterBody3D) -> void:
	name = "Burden"
	player = who
	process_priority = 79  # Before the body is posed.


func busy() -> bool:
	return thing != null


## `looks` makes another one of it for first person, standing on its own foot. `pose` takes the body
## and `eye_pose` the first person view, for what is not held by a handle at each end.
func take(what: Node3D, handles: float, pace: float, looks: Callable, pose := Callable(), eye_pose := Callable()) -> void:
	if busy():
		return
	thing = what
	apart = handles
	_looks = looks
	_pose = pose
	_eye_pose = eye_pose
	_held = player.weapon
	player.hands_full = true
	player.burden_pace = pace
	player._set_weapon("")
	if player.humanoid:
		player.humanoid.put_away()
	player.act("loot")


## The hands are free again, and so is the gun.
func leave() -> void:
	if not busy():
		return
	thing = null
	player.hands_full = false
	player.burden_pace = 1.0
	if is_instance_valid(player.humanoid):
		player.humanoid.burden = Callable()
	var view: Node3D = _view()
	if view:
		view.burden = null
		view.burden_pose = Callable()
	if is_instance_valid(_in_view):
		_in_view.queue_free()
	_in_view = null
	if player.weapon == "" and _held != "" and not player.dying:
		player._set_weapon(_held)
	_held = ""


func _view() -> Node3D:
	var rig: Node3D = player.camera_rig
	return rig._view_preview if is_instance_valid(rig) and is_instance_valid(rig._view_preview) else null


func _process(_delta: float) -> void:
	if not busy():
		return
	if not is_instance_valid(thing) or _needs_hands():
		put_down.emit()
		return
	var body: Node3D = player.humanoid
	if is_instance_valid(body) and not body.burden.is_valid():
		body.burden = _pose if _pose.is_valid() else CarryPose.hold.bind(thing, apart)
	var eyes: bool = is_instance_valid(player.camera_rig) and player.camera_rig.in_eye_view()
	thing.visible = not eyes or not _looks.is_valid()
	var view := _view()
	if eyes and view and view.burden == null and _looks.is_valid():
		_in_view = Node3D.new()
		var look: Node3D = _looks.call()
		look.position.y = 0.0 if _eye_pose.is_valid() else -CarryPose.HANDLES
		_in_view.add_child(look)
		view.add_child(_in_view)
		view.burden = _in_view
		view.burden_apart = apart
		view.burden_pose = _eye_pose


func _needs_hands() -> bool:
	if player.dying or player.weapon != "" or player.traversal != null or is_instance_valid(player.ride_vehicle) or not player.is_physics_processing():
		return true
	if player.movement_tech and player.movement_tech.climbing() or swimmer and swimmer.swimming():
		return true
	return not works and Input.is_action_just_pressed("attack") and not player.chat_controls_locked and not player.overlay_locked and not Boot.map_open
