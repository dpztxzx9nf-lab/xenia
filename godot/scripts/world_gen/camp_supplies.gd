extends Node3D
## The supply table in Main Town Plaza, where ammo and health are topped up.

const TOP := Color("a8713f")
const LEG := Color("714a2e")
const AMMO := Color("4b6b3c")
const MEDS := Color("e9e4d6")
const CROSS := Color("d93a2f")


func _ready() -> void:
	name = "CampSupplies"
	_box(Vector3(0, 0.82, 0), Vector3(2.3, 0.1, 0.95), TOP)
	for x: float in [-1.0, 1.0]:
		_box(Vector3(x, 0.4, 0), Vector3(0.12, 0.8, 0.8), LEG)
	for x: float in [-0.75, -0.1]:
		_box(Vector3(x, 1.04, 0.0), Vector3(0.55, 0.34, 0.6), AMMO)
		_box(Vector3(x, 1.22, 0.0), Vector3(0.59, 0.05, 0.64), AMMO.darkened(0.25))
	_box(Vector3(0.68, 1.04, 0.0), Vector3(0.6, 0.34, 0.5), MEDS)
	_box(Vector3(0.68, 1.04, 0.0), Vector3(0.1, 0.24, 0.52), CROSS)
	_box(Vector3(0.68, 1.04, 0.0), Vector3(0.28, 0.09, 0.52), CROSS)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(2.3, 1.2, 0.95)
	shape.shape = block
	shape.position.y = 0.6
	body.add_child(shape)
	add_child(body)
	var sign_text := Label3D.new()
	sign_text.text = "SUPPLIES"
	sign_text.font_size = 44
	sign_text.pixel_size = 0.007
	sign_text.position.y = 1.85
	sign_text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign_text.modulate = Color("FFF4D6")
	sign_text.outline_modulate = Color(0, 0, 0, 0.8)
	sign_text.outline_size = 8
	sign_text.visibility_range_end = 40.0
	add_child(sign_text)


func _box(at: Vector3, size: Vector3, tint: Color) -> void:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.position = at
	piece.material_override = Boot.matte(tint)
	add_child(piece)
