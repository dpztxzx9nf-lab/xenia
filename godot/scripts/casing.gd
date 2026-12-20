extends MeshInstance3D

# Cheap brass shell that pops out and falls toward the planet.

var vel := Vector3.ZERO
var life := 1.5


func _physics_process(delta: float) -> void:
	var up := Boot.surface_up(global_position)
	vel -= up * 16.0 * delta
	global_position += vel * delta
	rotate_object_local(Vector3.RIGHT, delta * 14.0)
	rotate_object_local(Vector3.FORWARD, delta * 9.0)
	life -= delta
	if life <= 0.0 or global_position.length() < Boot.PLANET_RADIUS + 0.02:
		queue_free()
