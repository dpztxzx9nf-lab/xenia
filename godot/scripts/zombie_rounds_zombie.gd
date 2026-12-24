extends "res://scripts/zombie.gd"
## A zombie in Zombie Rounds. The six variants keep their open-world tactics here, and a
## howl drives on the ones around the howler.

const RALLY_TIME := 8.0
const RALLY_RANGE := 16.0
const RALLY_PACE := 1.3

var _rally_left := 0.0


func _in_open_world() -> bool:
	return variant != Variants.PLAIN or super._in_open_world()


func rallied() -> bool:
	return _rally_left > 0.0


func hear_howl(by: Node3D) -> void:
	super.hear_howl(by)
	for other in get_tree().get_nodes_in_group("zombies"):
		if other != self and other.variant == Variants.HOWLER and other._howl_left > 0.0 and other.global_position.distance_to(global_position) <= RALLY_RANGE:
			_rally_left = RALLY_TIME
			return


func _physics_process(delta: float) -> void:
	var usual := arena_speed
	if _rally_left > 0.0:
		_rally_left -= delta
		arena_speed *= RALLY_PACE
	super._physics_process(delta)
	arena_speed = usual
