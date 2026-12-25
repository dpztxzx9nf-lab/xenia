extends "res://scripts/world_gen/no_fake_props/wood_fence.gd"
## Rough boards across a gap, or a wooden rack of goods, inside a place. It gives way as a
## length of fence does: to one good swing, a heavy round, a few light ones, or a zombie that
## wants through. no_fake_props.gd throws the planks and makes the noise.

const Shapes := preload("res://scripts/world_gen/poi_interiors/interior_meshes.gd")

const FAR := 80.0

var size := Vector3(2.0, 1.2, 0.14)


## `at` is the middle of its foot, in the parent's space.
func stand_in(what: StringName, place: StringName, at: Vector3, facing: float, room: Vector3, paint: Color) -> void:
	name = "WoodBarrier"
	style = what
	pad = place
	tint = paint
	size = room
	long = room.x
	position = at
	rotation.y = facing
	spot = at
	set_meta(&"surface", "wood")
	_shape = CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = room
	_shape.shape = block
	_shape.position.y = room.y * 0.5
	add_child(_shape)
	_shown = MeshInstance3D.new()
	_shown.mesh = whole_mesh()
	_shown.material_override = Meshes.wood()
	_shown.set_meta(&"lod", &"detail")
	_shown.visibility_range_end = FAR
	add_child(_shown)
	grounded = true
	_stand(true)


func tall() -> float:
	return size.y


func whole_mesh() -> Mesh:
	return Shapes.barrier(style, size, tint, false)


func stub_mesh() -> Mesh:
	return Shapes.barrier(style, size, tint, true)
