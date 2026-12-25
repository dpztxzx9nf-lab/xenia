extends "res://scripts/range_target.gd"
## A paddle to shoot: beside a rack it stands every plate back up, beside a board it clears the numbers.

const Kit := preload("res://scripts/map_kit.gd")
const SIZE := 0.24
const GO := Color("3FB56B")

var label := "RESET"
var tint := GO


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
	kit.box(Vector3.ZERO, Vector3(SIZE * 2.0, SIZE * 2.0, 0.06), tint, Basis.IDENTITY, 0.0)
	var paint := Kit.painted()
	paint.emission_enabled = true
	paint.emission = Color("B8FFD0")
	paint.emission_energy_multiplier = 0.0
	_face_materials.append(paint)
	kit.commit(_plate, paint)
	var word := Label3D.new()
	word.text = label
	word.font_size = 64
	word.pixel_size = 0.0021
	word.outline_size = 0
	word.position.z = 0.036
	_plate.add_child(word)


func zone_at(_at: Vector3) -> String:
	return "RESET"


func place_impact(mark: MeshInstance3D, at: Vector3, normal: Vector3) -> void:
	_stick(mark, at, normal, 0.012)
