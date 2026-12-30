extends MeshInstance3D
## Swings the ponytail with a small spring at its tip. Looks only, no gameplay.

const SHADER := preload("res://shaders/pace_ponytail.gdshader")
const TIE := Vector3(0.0, 1.735, -0.105)
const TIP := Vector3(0.0, 1.40, -0.20)
const STIFFNESS := 90.0
const DAMPING := 9.0
const MAX_BEND := 0.13

var _skeleton: Skeleton3D
var _look: ShaderMaterial  # The hit flash swaps material_override for a moment.
var _tip := Vector3.ZERO
var _speed := Vector3.ZERO
var _goal := Vector3.ZERO
var _started := false


func setup(tail: Mesh, material: ShaderMaterial, skeleton: Skeleton3D) -> void:
	name = "Ponytail"
	mesh = tail
	_skeleton = skeleton
	_look = material
	material_override = material
	# After the humanoid has posed its bones for this frame.
	process_priority = 90


## What the head is carried along in, such as a pod, or null. Its speed is no wind.
var carrier: Node3D
var _rides := false
var _carried_at := Transform3D.IDENTITY


func _process(delta: float) -> void:
	if delta <= 0.0 or not is_visible_in_tree():
		_started = false
		return
	# Half follows the head, half hangs toward the ground below the skeleton.
	var frame := global_transform.orthonormalized()
	var hang := (_skeleton.global_basis.orthonormalized() * (TIP - TIE)).lerp(frame.basis * (TIP - TIE), 0.5)
	var goal := frame * TIE + hang
	if is_instance_valid(carrier):
		var now := carrier.get_global_transform_interpolated()
		if _rides:
			var by := now * _carried_at.affine_inverse()
			_goal = by * _goal
			_tip = by * _tip
			_speed = by.basis * _speed
		_carried_at = now
	_rides = is_instance_valid(carrier)
	if not _started or goal.distance_to(_goal) > 1.5:
		_tip = goal
		_speed = Vector3.ZERO
		_started = true
	else:
		# Damping is relative to the head, so a steady run does not drag the tail.
		var carried := (goal - _goal) / delta
		var left := minf(delta, 0.1)
		while left > 0.0:
			var step := minf(left, 0.0125)
			_speed += ((goal - _tip) * STIFFNESS + (carried * 0.9 - _speed) * DAMPING) * step
			_tip += _speed * step
			left -= step
	_goal = goal
	var bend := frame.affine_inverse() * _tip - TIP
	# Never swing forward through the neck and back.
	bend.z = minf(bend.z, 0.03)
	bend = bend.limit_length(MAX_BEND)
	if (frame * (TIP + bend)).distance_to(_tip) > MAX_BEND * 2.0:
		_tip = frame * (TIP + bend)
	_look.set_shader_parameter("bend", bend)
