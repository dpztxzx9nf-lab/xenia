extends Control

# Local corner minimap. No interaction. Follows the player and shows a nearby radius.

const VIEW := 220.0
const LOCAL_SIZE := 90.0
const MARK_LAYER := 2

var play_root: Node3D
var _cam: Camera3D
var _mark_nodes: Array[MeshInstance3D] = []
var _player_pin: MeshInstance3D
var _zombie_pins: Array[MeshInstance3D] = []


func _ready() -> void:
	custom_minimum_size = Vector2(VIEW, VIEW)
	size = Vector2(VIEW, VIEW)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var frame := ColorRect.new()
	frame.color = Color(0.08, 0.05, 0.06, 0.72)
	frame.size = Vector2(VIEW, VIEW)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	var vp_box := SubViewportContainer.new()
	vp_box.stretch = true
	vp_box.size = Vector2(VIEW, VIEW)
	vp_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vp_box)

	var vp := SubViewport.new()
	vp.own_world_3d = false
	vp.transparent_bg = false
	vp.size = Vector2i(int(VIEW), int(VIEW))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp_box.add_child(vp)

	_cam = Camera3D.new()
	_cam.current = true
	_cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = LOCAL_SIZE
	_cam.near = 0.2
	_cam.far = 42.0
	_cam.cull_mask = 0xFFFFF
	vp.add_child(_cam)

	_player_pin = _pin(Color("1AA6B8"), 3.2)


func _process(_delta: float) -> void:
	if play_root == null or _cam == null:
		return
	var player := play_root.find_child("Player", true, false) as Node3D
	if player == null:
		return
	var up := player.global_position.normalized()
	var look_up := -player.global_transform.basis.z
	look_up = look_up - up * look_up.dot(up)
	if look_up.length() < 0.001:
		look_up = up.cross(Vector3.RIGHT)
	_cam.global_position = player.global_position + up * 28.0
	_cam.look_at(player.global_position, look_up.normalized())
	_player_pin.global_position = player.global_position + up * 4.0
	_sync_zombies(player)
	_sync_marks()


func _pin(color: Color, radius: float) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	inst.mesh = mesh
	inst.material_override = Boot.unshaded(color)
	inst.layers = MARK_LAYER
	play_root.add_child(inst)
	return inst


func _sync_zombies(player: Node3D) -> void:
	var zombies := get_tree().get_nodes_in_group("zombies")
	while _zombie_pins.size() < zombies.size():
		_zombie_pins.append(_pin(Color("8FA36A"), 2.2))
	for i in _zombie_pins.size():
		if i < zombies.size() and is_instance_valid(zombies[i]):
			var near: bool = player.global_position.distance_to(zombies[i].global_position) < LOCAL_SIZE
			_zombie_pins[i].visible = near
			_zombie_pins[i].global_position = zombies[i].global_position + zombies[i].global_position.normalized() * 3.0
		else:
			_zombie_pins[i].visible = false


func _sync_marks() -> void:
	while _mark_nodes.size() < Boot.location_marks.size():
		var inst := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 2.4
		mesh.height = 4.8
		inst.mesh = mesh
		inst.material_override = Boot.unshaded(Color("F7B317"))
		inst.layers = MARK_LAYER
		play_root.add_child(inst)
		_mark_nodes.append(inst)
	var player := play_root.find_child("Player", true, false) as Node3D
	for i in _mark_nodes.size():
		if i >= Boot.location_marks.size():
			_mark_nodes[i].visible = false
			continue
		var dir: Vector3 = Boot.location_marks[i]
		_mark_nodes[i].global_position = dir * (Boot.PLANET_RADIUS + 2.0)
		var near := player != null and player.global_position.distance_to(_mark_nodes[i].global_position) < LOCAL_SIZE
		_mark_nodes[i].visible = near
