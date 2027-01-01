extends Node3D

## Green aiming laser. The beam and the projected dot follow world geometry.

const RANGE := 48.0
const MASK := 1 | 2

var beam: MeshInstance3D
var dot: MeshInstance3D
## Its dot is a lighter shade of it.
var tint := Color("39FF6A")
var _beam_mesh: CylinderMesh


func _ready() -> void:
	_beam_mesh = CylinderMesh.new()
	_beam_mesh.top_radius = 0.0048
	_beam_mesh.bottom_radius = 0.0048
	_beam_mesh.height = 1.0
	_beam_mesh.radial_segments = 8
	beam = MeshInstance3D.new()
	beam.mesh = _beam_mesh
	beam.material_override = Boot.unshaded(tint)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.top_level = true
	add_child(beam)
	var spark := SphereMesh.new()
	spark.radius = 0.038
	spark.height = 0.076
	spark.radial_segments = 10
	spark.rings = 6
	dot = MeshInstance3D.new()
	dot.mesh = spark
	dot.material_override = Boot.unshaded(tint.lerp(Color.WHITE, 0.3))
	dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dot.top_level = true
	add_child(dot)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var origin := global_position
	var along := global_transform.basis.x.normalized()
	if along.length() < 0.001:
		along = Vector3.RIGHT
	var finish := origin + along * RANGE
	var hit_normal := Vector3.ZERO
	var space := get_world_3d().direct_space_state if get_world_3d() else null
	if space:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, finish, MASK))
		if not hit.is_empty():
			finish = hit["position"]
			hit_normal = hit["normal"]
	var length := origin.distance_to(finish)
	beam.visible = length > 0.04
	dot.visible = length > 0.04
	if length <= 0.04:
		return
	var mid := origin.lerp(finish, 0.5)
	var up := Vector3.UP
	if absf(along.dot(up)) > 0.96:
		up = Vector3.RIGHT
	beam.global_transform = Transform3D(Basis.looking_at(along, up) * Basis(Vector3.RIGHT, PI * 0.5), mid)
	beam.scale = Vector3(1.0, length, 1.0)
	dot.global_position = finish + along * -0.02
	if not hit_normal.is_equal_approx(Vector3.ZERO):
		dot.global_position += hit_normal * 0.02
