extends MeshInstance3D
## Swings the ponytail with a small spring at its tip. Looks only, no gameplay.

const SHADER := preload("res://shaders/pace_ponytail.gdshader")
const TIE := Vector3(0.0, 1.735, -0.105)
const TIP := Vector3(0.0, 1.40, -0.20)
const STIFFNESS := 90.0
const DAMPING := 9.0
const MAX_BEND := 0.13

var _skeleton: Skeleton3D
var _tip := Vector3.ZERO
var _speed := Vector3.ZERO
var _goal := Vector3.ZERO
var _started := false


func setup(tail: Mesh, albedo: Texture2D, normal: Texture2D, skeleton: Skeleton3D) -> void:
	name = "Ponytail"
	mesh = tail
	_skeleton = skeleton
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("albedo_map", albedo)
	material.set_shader_parameter("normal_map", normal)
	material_override = material
	# After the humanoid has posed its bones for this frame.
	process_priority = 90


func _process(delta: float) -> void:
	if delta <= 0.0 or not is_visible_in_tree():
		_started = false
		return
	# Half follows the head, half hangs toward the ground below the skeleton.
	var frame := global_transform.orthonormalized()
	var hang := (_skeleton.global_basis.orthonormalized() * (TIP - TIE)).lerp(frame.basis * (TIP - TIE), 0.5)
	var goal := frame * TIE + hang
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
	material_override.set_shader_parameter("bend", bend)
