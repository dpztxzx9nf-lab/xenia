extends "res://scripts/range_target.gd"
## A heavy steel gong on chains. Every hit pushes it, and it swings until it settles.

const Kit := preload("res://scripts/map_kit.gd")
const FACE := Color("F5C542")
const CENTRE := Color("E2553A")
const FRAME := Color("37536B")
const PULL := 11.0
const DRAG := 1.15

var size := 0.8
var _pivot: Node3D
var _speed := 0.0


func _build_shape() -> void:
	plain_zone = "STEEL"
	var collision := CollisionShape3D.new()
	var face := CylinderShape3D.new()
	face.radius = size
	face.height = 0.10
	collision.shape = face
	collision.rotation.x = PI * 0.5
	add_child(collision)


func _build_face() -> void:
	var hang := size + 0.45
	var ground := position.y - Boot.PLANET_RADIUS
	var wide := size + 0.45
	var bar := 0.05 + size * 0.05
	var kit := Kit.new()
	kit.shade_floor = -ground
	for s: float in [-1.0, 1.0]:
		for f: float in [-1.0, 1.0]:
			kit.tube(Vector3(s * wide, hang, 0), Vector3(s * (wide + 0.2), -ground, f * (0.35 + size * 0.5)), bar, FRAME, 8)
	kit.tube(Vector3(-wide - 0.15, hang, 0), Vector3(wide + 0.15, hang, 0), bar * 1.15, FRAME, 8)
	kit.commit(self, Kit.painted())

	_pivot = Node3D.new()
	_pivot.position.y = hang
	add_child(_pivot)
	_plate = Node3D.new()
	_plate.position.y = -hang
	_pivot.add_child(_plate)
	kit = Kit.new()
	kit.ground_shade = false
	for s: float in [-1.0, 1.0]:
		kit.tube(Vector3(s * size * 0.62, size * 0.72, 0), Vector3(s * size * 0.62, hang, 0), 0.022 + size * 0.012, FRAME, 6)
	kit.tube(Vector3(0, 0, -0.05), Vector3(0, 0, 0.05), size, FACE, 36)
	kit.tube(Vector3(0, 0, 0.05), Vector3(0, 0, 0.06), size * 0.38, CENTRE, 28)
	var paint := Kit.painted()
	paint.emission_enabled = true
	paint.emission = Color("FFF3D0")
	paint.emission_energy_multiplier = 0.0
	_face_materials.append(paint)
	kit.commit(_plate, paint)
	set_physics_process(false)


func zone_at(at: Vector3) -> String:
	var spot := to_local(at)
	return "BULLSEYE" if Vector2(spot.x, spot.y).length() <= size * 0.38 else "STEEL"


func place_impact(mark: MeshInstance3D, at: Vector3, normal: Vector3) -> void:
	# A larger mark, so it can still be seen from the firing line.
	_stick(mark, at, normal, 0.02)
	mark.scale = Vector3.ONE * (1.0 + size)


func _react() -> void:
	_light_up()
	_speed = maxf(_speed - 1.5, -2.6)
	set_physics_process(true)


func _physics_process(delta: float) -> void:
	_speed += (-PULL * _pivot.rotation.x - DRAG * _speed) * delta
	_pivot.rotation.x += _speed * delta
	if absf(_speed) < 0.01 and absf(_pivot.rotation.x) < 0.002:
		_speed = 0.0
		_pivot.rotation.x = 0.0
		set_physics_process(false)
