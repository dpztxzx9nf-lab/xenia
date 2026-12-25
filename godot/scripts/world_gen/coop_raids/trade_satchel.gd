extends Node3D
## A physical Trade Satchel / Exchange Crate left on the ground for a squadmate.

const MeshKit := preload("res://scripts/world_gen/coop_raids/raid_mesh.gd")

const REACH := 2.4

var owner_id := 0
var offer: Dictionary = {}
var taken := false


func setup(who: int, goods: Dictionary, at: Vector3) -> void:
	name = "TradeSatchel"
	owner_id = who
	offer = goods.duplicate(true)
	position = at
	_raise()


func near(spot: Vector3, reach := REACH) -> bool:
	var here := global_position if is_inside_tree() else position
	return not taken and here.distance_to(spot) <= reach


func _raise() -> void:
	MeshKit.box(self, Vector3(0, 0.22, 0), Vector3(0.72, 0.44, 0.5), MeshKit.WOOD)
	MeshKit.box(self, Vector3(0, 0.46, 0), Vector3(0.78, 0.08, 0.56), MeshKit.WOOD_DARK)
	MeshKit.box(self, Vector3(0, 0.3, 0.26), Vector3(0.18, 0.12, 0.04), MeshKit.CASH, true, MeshKit.CRATE_GLOW).name = "Lamp"
	MeshKit.solid(self, Vector3(0, 0.24, 0), Vector3(0.72, 0.48, 0.5))
	MeshKit.tag(self, Vector3(0, 0.86, 0), "TRADE", MeshKit.CASH)
