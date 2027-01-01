extends "res://scripts/world_gen/poi_interiors/poi_container.gd"
## The pack of whoever hid in a building until it filled up with infected. It lies at the far end of
## it for as long as it is full of them, and until somebody has been there. It opens, empties and is
## shared as any other container indoors. It burns with the house.

const Camp := preload("res://scripts/world_gen/props/camp_shapes.gd")
const PLAN := {"title": "Survivor's Pack", "size": Vector3(0.74, 0.30, 0.40), "mouth": Vector3(0, 0.34, 0), "hinge": Vector3.ZERO, "turn": Vector3.ZERO, "cue": "knock"}

var shown: MeshInstance3D


## `at` is a place in the parent's space.
func lay(place: StringName, at: Vector3, facing: float) -> void:
	style = &"survivor_pack"
	_plan = PLAN
	kind = Kind.TOOLBOX
	name = "SurvivorPack"
	pad = place
	spot = at
	yaw = facing
	rotation.y = facing
	set_meta(&"surface", "cloth")
	add_to_group("loot")
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = PLAN["size"]
	shape.shape = block
	shape.position.y = block.size.y * 0.5
	add_child(shape)
	_hinge = Node3D.new()
	add_child(_hinge)
	shown = Camp.duffel()
	add_child(shown)
	ground(at)


func search() -> bool:
	var was := looted
	var done := super()
	if done and not was:
		_sag(0.5)
	return done


func shut() -> void:
	super()
	_sag(1.0)


## An empty one lies flat.
func _sag(high: float) -> void:
	shown.scale.y = high
	(get_child(0) as CollisionShape3D).scale.y = high


## Nothing of it is left.
func burn() -> void:
	looted = true
	visible = false
	collision_layer = 0
