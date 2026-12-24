extends "res://scripts/range_target.gd"
## The green paddle beside a rack. Shoot it to stand every plate back up.

const Kit := preload("res://scripts/map_kit.gd")
const SIZE := 0.24
const GO := Color("3FB56B")


func _build_shape() -> void:
	plain_zone = "RESET"
	var collision := CollisionShape3D.new()
	var face := BoxShape3D.new()
	face.size = Vector3(SIZE * 2.0, SIZE * 2.0, 0.06)
	collision.shape = face
	add_child(collision)


func _build_face() -> void:
	_plate = Node3D.new()
	add_child(_plate)
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3.ZERO, Vector3(SIZE * 2.0, SIZE * 2.0, 0.06), GO, Basis.IDENTITY, 0.0)
	var paint := Kit.painted()
	paint.emission_enabled = true
	paint.emission = Color("B8FFD0")
	paint.emission_energy_multiplier = 0.0
	_face_materials.append(paint)
	kit.commit(_plate, paint)
	var word := Label3D.new()
	word.text = "RESET"
	word.font_size = 64
	word.pixel_size = 0.0021
	word.outline_size = 0
	word.position.z = 0.036
	_plate.add_child(word)


func zone_at(_at: Vector3) -> String:
	return "RESET"


func place_impact(mark: MeshInstance3D, at: Vector3, normal: Vector3) -> void:
	_stick(mark, at, normal, 0.012)
