extends MeshInstance3D

# Cheap brass shell that pops out and falls toward the planet.

var vel := Vector3.ZERO
var life := 1.5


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
	if life <= 0.0 or global_position.length() < Boot.PLANET_RADIUS + 0.02:
		queue_free()
