extends MeshInstance3D

# Brass shell that pops out, tumbles, bounces off the floor and falls toward the planet.

const GRAVITY := 14.0
const BRASS := Color("D9A03A")

var vel := Vector3.ZERO
var life := 1.5
var _clinked := false
var _bounces := 0
var _resting := false
var _spin := Vector3(randf_range(11.0, 19.0), randf_range(-3.0, 3.0), randf_range(6.0, 13.0))


## Brass for bullets. A shotgun shell is a red plastic tube on a short brass base.
func shape(radius: float, length: float, shotgun: bool) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = radius if shotgun else radius * 0.80
	tube.bottom_radius = radius
	tube.height = length
	tube.radial_segments = 10
	tube.rings = 1
	mesh = tube
	material_override = Boot.matte(Color("C4211B") if shotgun else BRASS)
	# A deep brass head on a shotgun shell, or the thin rim at the foot of a cartridge.
	var base := MeshInstance3D.new()
	var cup := CylinderMesh.new()
	cup.top_radius = radius * (1.06 if shotgun else 1.14)
	cup.bottom_radius = radius * (1.10 if shotgun else 1.14)
	cup.height = length * (0.26 if shotgun else 0.07)
	cup.radial_segments = 10
	cup.rings = 1
	base.mesh = cup
	base.material_override = Boot.matte(BRASS)
	base.position.y = -length * (0.38 if shotgun else 0.47)
	add_child(base)


func _physics_process(delta: float) -> void:
	life -= delta
	if not _resting:
		var up := Boot.surface_up(global_position)
		vel -= up * GRAVITY * delta
		global_position += vel * delta
		rotate_object_local(Vector3.RIGHT, delta * _spin.x)
		rotate_object_local(Vector3.UP, delta * _spin.y)
		rotate_object_local(Vector3.FORWARD, delta * _spin.z)
		_try_floor(up)
	if life <= 0.0 or global_position.length() < Boot.PLANET_RADIUS + 0.02:
		queue_free()


func _try_floor(up: Vector3) -> void:
	var falling := -vel.dot(up)
	if falling < -0.15:
		return
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	if space == null:
		return
	var query := PhysicsRayQueryParameters3D.create(global_position + up * 0.06, global_position - up * 0.14, 1)
	var hit := space.intersect_ray(query)
	var near_flat := up.is_equal_approx(Vector3.UP) and global_position.y <= 0.08
	if hit.is_empty() and not near_flat:
		return
	if not _clinked:
		_clinked = true
		WorldSfx.play_shell(hit["position"] if not hit.is_empty() else global_position)
	# Two short hops, then it lies where it stopped.
	var floor_at: Vector3 = hit["position"] if not hit.is_empty() else global_position - up * global_position.dot(up)
	global_position = floor_at + up * 0.008
	_bounces += 1
	_resting = _bounces > 2 or falling < 0.7
	vel = (vel + up * falling) * 0.55 + up * falling * 0.38
	_spin *= Vector3(-0.7, 1.4, -0.6)
