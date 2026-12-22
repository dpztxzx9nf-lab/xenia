extends StaticBody3D

# A fuel drum. Shooting it sets off a blast that the match host resolves.

const RADIUS := 0.31
const HEIGHT := 0.92

var index := 0
var dead := false


func _ready() -> void:
	add_to_group("barrels")
	var shape := CollisionShape3D.new()
	var can := CylinderShape3D.new()
	can.radius = RADIUS
	can.height = HEIGHT
	shape.shape = can
	shape.position.y = HEIGHT * 0.5
	add_child(shape)
	_drum(RADIUS, HEIGHT, HEIGHT * 0.5, Color("B3261E"))
	for y: float in [0.03, 0.31, 0.61, 0.90]:
		_drum(RADIUS + 0.018, 0.035, y, Color("7E1914"))
	_drum(RADIUS + 0.004, 0.15, 0.46, Color("E8C23A"))


func _drum(radius: float, height: float, y: float, color: Color) -> void:
	var mesh := MeshInstance3D.new()
	var can := CylinderMesh.new()
	can.top_radius = radius
	can.bottom_radius = radius
	can.height = height
	can.radial_segments = 20
	mesh.mesh = can
	mesh.material_override = Boot.matte(color)
	mesh.position.y = y
	add_child(mesh)


func aim_center() -> Vector3:
	return global_position + Vector3.UP * HEIGHT * 0.5


func zone_on_ray(from: Vector3, dir: Vector3, _radius: float) -> int:
	var to := aim_center() - from
	var miss := to - dir * to.dot(dir)
	return 0 if absf(miss.y) < HEIGHT * 0.55 and Vector2(miss.x, miss.z).length() < RADIUS + 0.05 else -1


# Only zombie rounds place barrels, and those send hits through the match host.
func take_hit(_amount: float, _zone: int = 0) -> bool:
	return false


func remove() -> void:
	dead = true
	remove_from_group("barrels")
	queue_free()
