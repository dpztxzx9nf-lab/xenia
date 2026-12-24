extends "res://scripts/range_target.gd"
## One plate of a knockdown rack: tips back on its hinge when hit and stays down until reset.

const Kit := preload("res://scripts/map_kit.gd")
const SIZE := 0.30
const FACE := Color("F7EAD2")
const CENTRE := Color("E2553A")
const DOWN := deg_to_rad(-86.0)

var is_down := false
var _hinge: Node3D


func _build_shape() -> void:
	plain_zone = "STEEL"
	var collision := CollisionShape3D.new()
	var face := CylinderShape3D.new()
	face.radius = SIZE
	face.height = 0.06
	collision.shape = face
	collision.rotation.x = PI * 0.5
	add_child(collision)


func _build_face() -> void:
	_hinge = Node3D.new()
	_hinge.position.y = -SIZE - 0.10
	add_child(_hinge)
	_plate = Node3D.new()
	_plate.position.y = SIZE + 0.10
	_hinge.add_child(_plate)
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3(0, -SIZE - 0.02, -0.012), Vector3(0.14, 0.18, 0.024), FACE, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0, 0, -0.03), Vector3(0, 0, 0.03), SIZE, FACE, 28)
	kit.tube(Vector3(0, 0, 0.03), Vector3(0, 0, 0.036), 0.12, CENTRE, 20)
	var paint := Kit.painted()
	paint.emission_enabled = true
	paint.emission = Color("FFB450")
	paint.emission_energy_multiplier = 0.0
	_face_materials.append(paint)
	kit.commit(_plate, paint)


func zone_at(_at: Vector3) -> String:
	return "STEEL"


func place_impact(mark: MeshInstance3D, at: Vector3, normal: Vector3) -> void:
	_stick(mark, at, normal, 0.012)


func _react() -> void:
	_light_up()
	is_down = true
	# Out of the line of fire, and nothing for a blade or a rocket to find.
	collision_layer = 0
	remove_from_group("range_targets")
	_swing()
	_motion.tween_property(_hinge, "rotation:x", DOWN, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.tween_property(_hinge, "rotation:x", DOWN + 0.20, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_hinge, "rotation:x", DOWN, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func stand_up(wait: float) -> void:
	if not is_down:
		return
	is_down = false
	_swing()
	_motion.tween_interval(maxf(wait, 0.001))
	_motion.tween_property(_hinge, "rotation:x", 0.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_motion.tween_callback(func() -> void:
		collision_layer = 2
		add_to_group("range_targets"))


func _swing() -> void:
	if _motion and _motion.is_running():
		_motion.kill()
	_motion = create_tween()
