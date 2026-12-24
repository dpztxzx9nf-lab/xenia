extends MeshInstance3D

# Cheap brass shell that pops out and falls toward the planet.

var vel := Vector3.ZERO
var life := 1.5
var _clinked := false


## Brass for bullets. A shotgun shell is a red plastic tube on a short brass base.
func shape(radius: float, length: float, shotgun: bool) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = radius if shotgun else radius * 0.86
	tube.bottom_radius = radius
	tube.height = length
	tube.radial_segments = 10
	tube.rings = 1
	mesh = tube
	material_override = Boot.matte(Color("8E1F1B") if shotgun else Color("B98A45"))
	if shotgun:
		var base := MeshInstance3D.new()
		var cup := CylinderMesh.new()
		cup.top_radius = radius * 1.06
		cup.bottom_radius = radius * 1.10
		cup.height = length * 0.26
		cup.radial_segments = 10
		cup.rings = 1
		base.mesh = cup
		base.material_override = Boot.matte(Color("B98A45"))
		base.position.y = -length * 0.38
		add_child(base)


func _physics_process(delta: float) -> void:
	var up := Boot.surface_up(global_position)
	vel -= up * 16.0 * delta
	global_position += vel * delta
	rotate_object_local(Vector3.RIGHT, delta * 14.0)
	rotate_object_local(Vector3.FORWARD, delta * 9.0)
	life -= delta
	_try_floor_clink(up)
	if life <= 0.0 or global_position.length() < Boot.PLANET_RADIUS + 0.02:
		queue_free()


func _try_floor_clink(up: Vector3) -> void:
	if _clinked or vel.dot(up) > 0.15:
		return
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	if space == null:
		return
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 0.06, global_position - up * 0.14, 1)
	var hit := space.intersect_ray(query)
	var near_flat := up.is_equal_approx(Vector3.UP) and global_position.y <= 0.08
	if hit.is_empty() and not near_flat:
		return
	_clinked = true
	WorldSfx.play_shell(hit["position"] if not hit.is_empty() else global_position)
