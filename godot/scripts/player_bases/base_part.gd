extends StaticBody3D
## A section of a base's wall, its gate, or a machine in one of its bays: something that infected
## who came for the base can break. The compound keeps how worn each is, see
## player_base_compound.gd, and the catalog says what the keys mean.

var key := ""
var base: Node3D  # player_base_compound.gd


## A zombie's blow. Only the game that runs the zombies ever gets here.
func hurt(amount: float, _way := Vector3.ZERO) -> void:
	if is_instance_valid(base):
		base.take_bite(key, amount)


## A player's shot, blade or blast. The compound knows whether they may, see guest_base.gd.
func strike(_at: Vector3, _way: Vector3, amount: float, blow: StringName) -> void:
	if is_instance_valid(base) and not broken():
		base.struck(key, amount, blow)


func aim_center() -> Vector3:
	return base._zone.to_global(base.part_spot(key)) + Vector3.UP * 1.1 if is_instance_valid(base) else global_position


func _ready() -> void:
	add_to_group(&"breakable")


## A wreck still stands in the way, but there is nothing left of it to break.
func broken() -> bool:
	return is_instance_valid(base) and base.stage_of(key) == 2
