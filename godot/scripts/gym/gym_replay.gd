extends Node
## Keeps the last seconds of the player's body as it was drawn, and plays them back slowly or one
## frame at a time from any side. The world stands still meanwhile.

## Asked to stop, with a key or a button of the controller.
signal done

const KEEP := 6.0  # Seconds.
const ARM: Array[String] = ["upperarm_l", "lowerarm_l", "hand_l"]
const PACES: Array[float] = [1.0, 0.5, 0.25, 0.1]

var player: CharacterBody3D
var open := false
var playing := true
var pace := 0.25
var at := 0.0  # Seconds from the oldest frame kept.
var shown := 0

var _frames: Array[Dictionary] = []
var _clock := 0.0
var _camera: Camera3D
var _before: Camera3D
var _was := {}  # How the body stood when the world stopped.
var _was_seen := true
var _was_layers: Dictionary[GeometryInstance3D, int] = {}
var _was_paused := false
var _arms: Node3D  # The arms and gun of first person, put out of the way.
var _solver: SkeletonModifier3D
var _model := 0  # Which gun model the kept frames are of.
var _yaw := 1.2
var _pitch := 0.12
var _far := 3.4


func _ready() -> void:
	process_priority = 200  # After everything that poses the body.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_camera = Camera3D.new()
	_camera.fov = 45.0
	_camera.near = 0.04
	_camera.far = 400.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_camera)


func _process(delta: float) -> void:
	if not open:
		if not get_tree().paused:
			_record(delta)
		return
	if playing:
		# Real seconds: slow motion is for the world, and this has a pace of its own.
		at += delta / maxf(Engine.time_scale, 0.001) * pace
		if at > length():
			at = 0.0
		_show(_index_at(at))
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.2:
		turn(stick * 2.4 * delta / maxf(Engine.time_scale, 0.001))
	_aim()


func length() -> float:
	return float(_frames[-1]["time"]) - float(_frames[0]["time"]) if _frames.size() > 1 else 0.0


func frames() -> int:
	return _frames.size()


func _record(delta: float) -> void:
	var body: Node3D = player.humanoid
	if body == null or body._dst == null:
		return
	_clock += delta
	_watch_arm(body)
	# The old gun is gone from the scene for good, so frames that held it cannot be shown again.
	var model := _model_of(body)
	if model != _model:
		_model = model
		_frames.clear()
	_frames.append(_pose(body))
	while _frames.size() > 2 and _clock - float(_frames[0]["time"]) > KEEP:
		_frames.pop_front()


func _model_of(body: Node3D) -> int:
	var gun: Node3D = body.get("_rifle")
	var model: Node = gun.get_node_or_null(^"Model") if is_instance_valid(gun) else null
	return model.get_instance_id() if model else 0


# A pistol's left hand is put on after everything else, so its bones are read when that is done.
func _watch_arm(body: Node3D) -> void:
	var solver: SkeletonModifier3D = body._l_ik
	if solver == null or solver == _solver:
		return
	_solver = solver
	solver.modification_processed.connect(_read_arm)


func _read_arm() -> void:
	if open or _frames.is_empty() or player.humanoid == null:
		return
	var rig: Skeleton3D = player.humanoid._dst
	var arm: Array[Quaternion] = []
	for bone in ARM:
		arm.append(rig.get_bone_pose_rotation(rig.find_bone(bone)))
	_frames[-1]["arm"] = arm


func _pose(body: Node3D) -> Dictionary:
	var rig: Skeleton3D = body._dst
	var turns: Array[Quaternion] = []
	var places := PackedVector3Array()
	for bone in rig.get_bone_count():
		turns.append(rig.get_bone_pose_rotation(bone))
		places.append(rig.get_bone_pose_position(bone))
	var made := {
		"time": _clock, "body": body.global_transform, "rig": rig.transform, "turns": turns, "places": places,
		"speed": player.net_speed, "feet": player.global_position, "parts": [],
	}
	# The gun, with its slide, bolt and magazine.
	var gun: Node3D = body.get("_rifle")
	if is_instance_valid(gun):
		made["gun"] = gun
		made["held_by"] = gun.get_parent()
		made["gun_at"] = gun.transform  # In the body, or in the hand that carries it.
		made["gun_seen"] = gun.visible
		for part: Node in gun.find_children("*", "Node3D", true, false):
			made["parts"].append([part, part.transform, part.visible])
	return made


func _put(kept: Dictionary) -> void:
	var body: Node3D = player.humanoid
	var rig: Skeleton3D = body._dst
	body.global_transform = kept["body"]
	rig.transform = kept["rig"]
	for bone in mini(rig.get_bone_count(), (kept["turns"] as Array).size()):
		rig.set_bone_pose_rotation(bone, kept["turns"][bone])
		rig.set_bone_pose_position(bone, kept["places"][bone])
	if kept.has("arm"):
		for i in ARM.size():
			rig.set_bone_pose_rotation(rig.find_bone(ARM[i]), kept["arm"][i])
	if is_instance_valid(kept.get("gun")):
		var gun: Node3D = kept["gun"]
		for row: Array in kept["parts"]:
			if is_instance_valid(row[0]):
				row[0].transform = row[1]
				row[0].visible = row[2]
		if gun.get_parent() == kept["held_by"]:
			gun.transform = kept["gun_at"]
		elif is_instance_valid(kept["held_by"]):
			gun.global_transform = kept["held_by"].global_transform * kept["gun_at"]
		gun.visible = kept["gun_seen"]


func start() -> bool:
	if open or _frames.size() < 3:
		return false
	open = true
	_was_paused = get_tree().paused
	get_tree().paused = true
	var body: Node3D = player.humanoid
	_was = _pose(body)
	_was_seen = body.visible
	body.visible = true
	# In first person, and close to a wall, the body is on a layer that the game's camera leaves out.
	_was_layers.clear()
	for each: Node in body.find_children("*", "GeometryInstance3D", true, false):
		var mesh := each as GeometryInstance3D
		_was_layers[mesh] = mesh.layers
		mesh.layers = 1
	_arms = player.camera_rig._view_preview
	if is_instance_valid(_arms) and _arms.visible:
		_arms.visible = false
	else:
		_arms = null
	if _solver:
		_solver.active = false
	_before = get_viewport().get_camera_3d()
	_camera.make_current()
	var back: Vector3 = player.global_basis.z
	_yaw = atan2(back.x, back.z) + 1.2
	playing = true
	at = maxf(length() - 3.0, 0.0)
	_show(_index_at(at))
	_aim()
	return true


func stop() -> void:
	if not open:
		return
	open = false
	_put(_was)
	var body: Node3D = player.humanoid
	body.visible = _was_seen
	for mesh in _was_layers:
		if is_instance_valid(mesh):
			mesh.layers = _was_layers[mesh]
	if is_instance_valid(_arms):
		_arms.visible = true
	if is_instance_valid(_before):
		_before.make_current()
	get_tree().paused = _was_paused
	# The body sets the solver again by itself in its next frame.
	_frames.clear()


func step(by: int) -> void:
	playing = false
	seek(shown + by)


func seek(index: int) -> void:
	_show(clampi(index, 0, _frames.size() - 1))
	at = float(_frames[shown]["time"]) - float(_frames[0]["time"])


func _index_at(seconds: float) -> int:
	var goal := float(_frames[0]["time"]) + seconds
	var low := 0
	var high := _frames.size() - 1
	while low < high:
		var middle := (low + high) / 2
		if float(_frames[middle]["time"]) < goal:
			low = middle + 1
		else:
			high = middle
	return low


func _show(index: int) -> void:
	shown = index
	_put(_frames[index])


func speed() -> float:
	return float(_frames[shown]["speed"]) if shown < _frames.size() else 0.0


func _aim() -> void:
	var middle: Vector3 = (_frames[shown]["body"] as Transform3D).origin + Vector3.UP * 0.9
	var out := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_camera.global_position = middle + out * _far
	_camera.global_position.y = maxf(_camera.global_position.y, 0.08)
	_camera.look_at(middle)


# The rest of the gym hears no keys while the world stands still.
func _input(event: InputEvent) -> void:
	if not open:
		return
	var used := true
	if event is InputEventKey and event.pressed:
		match event.physical_keycode:
			KEY_LEFT:
				step(-1)
			KEY_RIGHT:
				step(1)
			KEY_SPACE:
				playing = not playing
			KEY_B, KEY_ESCAPE:
				done.emit()
			_:
				used = false
	elif event.is_action_pressed("pad_back"):
		done.emit()
	else:
		used = false
	if used:
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if open and look(event):
		get_viewport().set_input_as_handled()


## Drag to look from another side, and the wheel to come closer.
func look(event: InputEvent) -> bool:
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT):
		turn(event.relative * 0.006)
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_far = clampf(_far * (0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 0.8, 9.0)
		return true
	return false


func turn(by: Vector2) -> void:
	_yaw -= by.x
	_pitch = clampf(_pitch + by.y, -0.3, 1.5)


func _exit_tree() -> void:
	if open:
		get_tree().paused = _was_paused
