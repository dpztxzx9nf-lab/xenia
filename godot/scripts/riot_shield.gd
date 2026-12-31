extends RefCounted
## The riot shield, held up in front with the aim button. Whatever the infected and animals do from
## ahead stops at it, for as long as the arm behind it lasts. Bullets go through.
##
## The player's own game says that it is up, with everything else about how they stand. Whoever runs
## the infected asks covers() and leaves out the harm, and the one behind it pays for that in stamina.

const KIND := "riot_shield"
const COVERS := 72.0  # Degrees to either side of where they face.
const PACE := 0.62  # Of a walk.
const LEAST := 6.0  # Stamina a blow costs, and what each point of harm adds.
const EACH := 0.75
const RAISE_FROM := 12.0  # An arm that gave way needs this much back.
const PUSHED := 3.2  # Metres a second that what ran into it goes back,
const DAZED := 0.35  # and seconds that it is stopped for.
const FRESH_MS := 300


static func covers(facing: Vector3, at: Vector3, from: Vector3, up := Vector3.UP) -> bool:
	var way := (from - at).slide(up)
	var ahead := facing.slide(up)
	return way.length() < 0.05 or ahead.length() > 0.001 and ahead.angle_to(way) <= deg_to_rad(COVERS)


static func cost(harm: float) -> float:
	return LEAST + EACH * harm


## The infected whose blow is landing in this very moment, or null.
static var striker: Node3D


## Whether the shield of whoever stands there takes this blow. `held` is what they last said of it.
## `turn` is how they are turned.
static func takes(held: bool, body: Node3D, turn: Basis) -> bool:
	if not held or not is_instance_valid(striker) or not is_instance_valid(body):
		return false
	if not covers(-turn.z, body.global_position, striker.global_position, turn.y):
		return false
	if striker.has_method("bounce"):
		striker.bounce(PUSHED, DAZED)
	return true
