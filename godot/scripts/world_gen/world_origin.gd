class_name WorldOrigin
extends RefCounted
## Floating origin. The world is addressed in 64-bit metres; the scene is drawn and
## simulated around a movable origin, so single-precision transforms stay near zero.
##
## Only x and z move. Heights are already small, so y is the same in both spaces.
## A Vector3 holds 32-bit numbers: use the `_x` / `_z` helpers for exact distant places.

## Everything in local space has to move by `shift` (local, y is always 0).
signal recentered(shift: Vector3)

const THRESHOLD := 2000.0
## The origin only sits on whole multiples of this, which single precision holds exactly.
const SNAP := 1024.0

var origin_x := 0.0
var origin_z := 0.0
var threshold := THRESHOLD


func local_x(world_x: float) -> float:
	return world_x - origin_x


func local_z(world_z: float) -> float:
	return world_z - origin_z


func world_x(from_local_x: float) -> float:
	return from_local_x + origin_x


func world_z(from_local_z: float) -> float:
	return from_local_z + origin_z


func to_local(x: float, y: float, z: float) -> Vector3:
	return Vector3(x - origin_x, y, z - origin_z)


func world_to_local(world_pos: Vector3) -> Vector3:
	return to_local(world_pos.x, world_pos.y, world_pos.z)


func local_to_world(local_pos: Vector3) -> Vector3:
	return Vector3(world_x(local_pos.x), local_pos.y, world_z(local_pos.z))


## Move the origin if this place is too far from it. Returns true when it moved.
func maybe_recenter(world_pos: Vector3) -> bool:
	return maybe_recenter_at(world_pos.x, world_pos.z)


func maybe_recenter_at(x: float, z: float) -> bool:
	var dx := x - origin_x
	var dz := z - origin_z
	if dx * dx + dz * dz <= threshold * threshold:
		return false
	var next_x := snappedf(x, SNAP)
	var next_z := snappedf(z, SNAP)
	var shift := Vector3(origin_x - next_x, 0.0, origin_z - next_z)
	origin_x = next_x
	origin_z = next_z
	recentered.emit(shift)
	return true
