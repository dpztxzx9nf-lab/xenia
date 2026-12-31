extends Node3D
## The supply table in Main Town Plaza, where ammo and health are topped up.

const WorldTag := preload("res://scripts/hud/world_tag.gd")
const Shapes := preload("res://scripts/world_gen/props/machine_shapes.gd")


func _ready() -> void:
	name = "CampSupplies"
	add_child(Shapes.supply_table(2.3, 0.95))
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(2.3, 1.2, 0.95)
	shape.shape = block
	shape.position.y = 0.6
	body.add_child(shape)
	add_child(body)
	WorldTag.over(self, "SUPPLIES", Vector3(0, 1.85, 0))
