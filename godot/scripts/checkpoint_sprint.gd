extends Node
## Standalone, offline checkpoint course on the standard range floor.
const SPOTS: Array[Vector3] = [
	Vector3(0.0, 0.0, -3.0),
	Vector3(5.6, 0.0, -7.0),
	Vector3(-5.5, 0.0, -11.7),
	Vector3(-5.0, 0.0, -17.0),
	Vector3(5.3, 0.0, -21.3),
	Vector3(0.0, 0.0, -26.1),
]
const TOTAL := 6
const GATE_HALF_WIDTH := 1.46
const GATE_HALF_DEPTH := 1.10
const ACTIVE := Color("76E9BA")
const WAITING := Color("526978")
const CLEARED := Color("476458")
const FRAME := Color("27353C")

var reached := 0
var _paused_for_plate := false
var _forwards: Array[Vector3] = []
var _lamps: Array[Array] = []
var _labels: Array[Label3D] = []
var _live_material: StandardMaterial3D
var _idle_material: StandardMaterial3D
var _done_material: StandardMaterial3D


func build(arena: Node3D) -> void:
	assert(SPOTS.size() == TOTAL)
	_live_material = Boot.unshaded(ACTIVE)
	_idle_material = Boot.matte(WAITING)
	_done_material = Boot.matte(CLEARED)
	var frame := Boot.matte(FRAME)
	var route := Boot.matte(Color("879691"))
	var previous := Vector3(0, 0, 1)
	for i in TOTAL:
		var point := SPOTS[i]
		var forward := (point - previous).normalized()
		var right := Vector3(-forward.z, 0, forward.x)
		var yaw := right.signed_angle_to(Vector3.RIGHT, Vector3.DOWN)
		_forwards.append(forward)

		# Broken floor marks connect the gates without obscuring the range floor.
		var length := previous.distance_to(point)
		for stripe in range(2, int(length), 2):
			var mark := previous + forward * float(stripe)
			_paint(arena, mark + Vector3.UP * 0.017, Vector3(0.15, 0.018, 0.58), route, yaw)

		var lamps: Array[MeshInstance3D] = []
		for side: float in [-1.0, 1.0]:
			var edge := point + right * side * 1.60
			_paint(arena, edge + Vector3.UP * 1.36, Vector3(0.18, 2.72, 0.19), frame, yaw)
			lamps.append(_paint(arena, edge + Vector3.UP * 1.43 - forward * 0.105, Vector3(0.075, 2.43, 0.025), _idle_material, yaw))
		_paint(arena, point + Vector3.UP * 2.68, Vector3(3.35, 0.20, 0.20), frame, yaw)
		lamps.append(_paint(arena, point + Vector3.UP * 0.023, Vector3(3.18, 0.019, 0.22), _idle_material, yaw))
		_lamps.append(lamps)

		var title := "FINISH" if i == TOTAL - 1 else str(i + 1).pad_zeros(2)
		arena.call("_world_label", title, point + Vector3.UP * 3.03, WAITING, 68, 0.009)
		var label := arena.get_child(-1) as Label3D
		# Keep the number legible as the runner approaches from an angle.
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_labels.append(label)
		previous = point
	_refresh()


func update_runner(local_position: Vector3) -> bool:
	if reached >= TOTAL or _forwards.size() != TOTAL:
		return false
	var offset := local_position - SPOTS[reached]
	# Foot position at the course floor, plus room for a normal running jump.
	if offset.y < -0.25 or offset.y > 2.50:
		return false
	var forward := _forwards[reached]
	var right := Vector3(-forward.z, 0, forward.x)
	if absf(offset.dot(forward)) > GATE_HALF_DEPTH or absf(offset.dot(right)) > GATE_HALF_WIDTH:
		return false
	reached += 1
	_refresh()
	return reached == TOTAL


func set_plate_pending(pending: bool) -> void:
	_paused_for_plate = pending
	_refresh()


func _refresh() -> void:
	for i in TOTAL:
		var active := i == reached and not _paused_for_plate
		var tint := ACTIVE if active else (CLEARED if i < reached else WAITING)
		var material := _live_material if active else (_done_material if i < reached else _idle_material)
		for lamp: MeshInstance3D in _lamps[i]:
			lamp.material_override = material
		_labels[i].modulate = tint


func _paint(arena: Node3D, at: Vector3, size: Vector3, material: Material, yaw: float) -> MeshInstance3D:
	# Range box helper takes floor-relative coordinates; checkpoint graphics do not collide.
	arena.call("_box", at, size, material, false)
	var node := arena.get_child(-1) as MeshInstance3D
	node.rotation.y = yaw
	return node

