extends Node3D
## Something thrown: it falls, and meets walls, people and the ground on the way. A ray along each
## step finds them, so it is never too fast to hit a thin wall.

const GRAVITY := 14.0
const LONGEST_FLIGHT := 12.0

var flying := false
var velocity := Vector3.ZERO
## How far its middle stays off whatever it meets.
var thick := 0.05
## Optional. Called with a scene position, returns the height of the ground under it. It catches
## what is thrown to where the ground has no collision yet.
var ground: Callable
var aloft := 0.0

var _tumble := Vector3.RIGHT
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	_ray.collision_mask = 1 | 2


## `skip` is the thrower's own body.
func launch(from: Vector3, push: Vector3, ground_at := Callable(), skip: Array[RID] = []) -> void:
	ground = ground_at
	_ray.exclude = skip
	global_position = from
	velocity = push
	aloft = 0.0
	flying = true
	var side := push.cross(Vector3.UP)
	_tumble = side.normalized() if side.length() > 0.01 else Vector3.RIGHT


func fly(delta: float) -> void:
	if not flying:
		return
	aloft += delta
	velocity += Vector3.DOWN * GRAVITY * delta
	var way := velocity * delta
	_ray.from = global_position
	_ray.to = global_position + way + way.normalized() * thick
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	if hit.is_empty() or (hit["normal"] as Vector3).length() < 0.5:
		var next := global_position + way
		var floor_y := float(ground.call(next)) if ground.is_valid() else -INF
		if next.y >= floor_y + thick:
			global_position = next
			basis = Basis(_tumble, -8.0 * minf(1.0, velocity.length() / 7.0) * delta) * basis.orthonormalized()
			if aloft > LONGEST_FLIGHT:
				lost()
			return
		hit = {"position": Vector3(next.x, floor_y, next.z), "normal": Vector3.UP, "collider": null}
	global_position = hit["position"] + hit["normal"] * thick
	met(hit)


## It touched something. What happens then is up to each of them.
func met(_hit: Dictionary) -> void:
	flying = false


## It fell out of the world.
func lost() -> void:
	queue_free()
