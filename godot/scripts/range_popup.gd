extends "res://scripts/range_runner.gd"
## A steel silhouette on a sprung hinge. A hit knocks it flat behind its shield. Left alone it
## stands itself back up; a drill raises and drops it instead.

const STEEL := Color("37536B")
const HINGE := 0.60
const DOWN := deg_to_rad(-88.0)
const SHIELD := Vector3(0.96, 0.30, 0.07)

## Seconds on the ground before it stands up by itself. Zero leaves it to stand_up().
var returns := 1.6
var starts_down := false
## From the ground to the middle of the chest.
var height := 0.95
var tint := Color("F0A93A")
var is_up := true
var _hinge: Node3D
var _wait := 0.0


func _build_face() -> void:
	var ground := height
	var kit := Kit.new()
	kit.shade_floor = -ground
	# The shield covers the hinge, and angled feet carry it.
	kit.box(Vector3(0, -HINGE - 0.05, 0.13), SHIELD, tint, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, -HINGE + 0.115, 0.13), Vector3(1.0, 0.05, 0.11), STEEL, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(-0.42, -HINGE, 0), Vector3(0.42, -HINGE, 0), 0.04, STEEL, 10)
	for s: float in [-1.0, 1.0]:
		kit.box(Vector3(s * 0.44, -HINGE - 0.06, 0.02), Vector3(0.06, 0.24, 0.22), STEEL, Basis.IDENTITY, 0.0)
		kit.tube(Vector3(s * 0.40, -HINGE - 0.12, 0.05), Vector3(s * 0.50, 0.04 - ground, 0.32), 0.04, STEEL, 8)
		kit.tube(Vector3(s * 0.40, -HINGE - 0.12, 0.0), Vector3(s * 0.50, 0.04 - ground, -0.40), 0.04, STEEL, 8)
		kit.box(Vector3(s * 0.50, 0.03 - ground, -0.04), Vector3(0.13, 0.06, 0.94), STEEL, Basis.IDENTITY, 0.0)
	kit.commit(self, Kit.painted())

	_hinge = Node3D.new()
	_hinge.position.y = -HINGE
	add_child(_hinge)
	_plate = Node3D.new()
	_plate.position.y = HINGE
	_hinge.add_child(_plate)
	_part(TORSO, BODY, true, STEEL)
	_part(SKULL, HEAD, false)
	if starts_down:
		_lie_down()
		_hinge.rotation.x = DOWN


func _lie_down() -> void:
	is_up = false
	_wait = returns
	_shade(false)
	# Out of the line of fire, and nothing for a blade or a rocket to find.
	collision_layer = 0
	remove_from_group("range_targets")


# Flat on the ground its shadow is hidden anyway, so it is not worth drawing.
func _shade(on: bool) -> void:
	for piece: MeshInstance3D in _plate.find_children("*", "MeshInstance3D", false, false):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _react() -> void:
	_light_up()
	_fall()


func _fall() -> void:
	_lie_down()
	_swing()
	_motion.tween_property(_hinge, "rotation:x", DOWN, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.tween_property(_hinge, "rotation:x", DOWN + 0.16, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_motion.tween_property(_hinge, "rotation:x", DOWN, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


## Folds away without being hit.
func drop() -> void:
	if is_up:
		_fall()


func stand_up() -> void:
	if is_up:
		return
	is_up = true
	_shade(true)
	_swing()
	_motion.tween_property(_hinge, "rotation:x", 0.0, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_motion.parallel().tween_callback(_take_hits).set_delay(0.09)


# A drop may have followed at once, and then it must stay out of play.
func _take_hits() -> void:
	if is_up:
		collision_layer = 2
		add_to_group("range_targets")


func advance(delta: float) -> void:
	if is_up or returns <= 0.0:
		return
	_wait -= delta
	if _wait <= 0.0:
		stand_up()


func _swing() -> void:
	if _motion and _motion.is_running():
		_motion.kill()
	_motion = create_tween()
