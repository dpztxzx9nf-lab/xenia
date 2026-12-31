extends RefCounted
## Eyes get used to a room by day. The light of the sky is one flat colour for in and out of doors, so
## a shop at noon was as dim as the shadow side of a wall outside. While the camera is between walls
## and under a ceiling, what comes in by the windows fills the room. At night it stays dark in there.

const LOOK_EVERY := 0.25
const CEILING := 14.0
const WALLS := 16.0
const WAYS := 8
const NEEDS := 5  # Of those with a wall. A gas station has a roof and no walls.
const EASES := 1.6  # A share of the whole each second.
const FILL := 1.05  # So much more light at noon.
const WINDOW := Color("d9cfc6")

var inside := 0.0

var _target := 0.0
var _wait := 0.0
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	_ray.collision_mask = 1


func look(delta: float, camera: Camera3D) -> void:
	_wait -= delta
	if _wait <= 0.0 and camera:
		_wait = LOOK_EVERY
		_target = float(_between_walls(camera.global_position, camera.get_world_3d().direct_space_state))
	inside = move_toward(inside, _target, EASES * delta)


func _between_walls(eye: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	if not _hits(eye, Vector3.UP * CEILING, space):
		return false
	var walls := 0
	for k in WAYS:
		walls += int(_hits(eye, Basis(Vector3.UP, 0.4 + k * TAU / WAYS) * Vector3.FORWARD * WALLS, space))
	return walls >= NEEDS


func _hits(eye: Vector3, way: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	_ray.from = eye
	_ray.to = eye + way
	return not space.intersect_ray(_ray).is_empty()


## `day` is 1 in full daylight.
func fill(environment: Environment, day: float) -> void:
	var much := inside * day
	environment.ambient_light_color = environment.ambient_light_color.lerp(WINDOW, 0.6 * much)
	environment.ambient_light_energy *= 1.0 + FILL * much
