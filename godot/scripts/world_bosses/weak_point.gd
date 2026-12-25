extends StaticBody3D
## A shootable weak point on a convoy rig or a regional boss.
##
## It sits in the "barrels" group so every gun already knows how to meet it. Damage is
## handed to the owner, which applies the part multiplier.

var part := ""
var hit_radius := 0.42
var dead := false
var owner_node: Node


func setup(named: String, radius: float, host: Node) -> void:
	name = named
	part = named
	hit_radius = radius
	owner_node = host
	dead = false
	add_to_group("barrels")
	set_meta(&"surface", "metal")
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = radius
	shape.shape = ball
	add_child(shape)


func aim_center() -> Vector3:
	return global_position


func zone_on_ray(from: Vector3, dir: Vector3, radius: float) -> int:
	if dead:
		return -1
	var way := dir.normalized()
	var to := aim_center() - from
	var along := to.dot(way)
	if along < 0.0:
		return -1
	var closest := from + way * along
	if closest.distance_to(aim_center()) > hit_radius + maxf(radius, 0.04):
		return -1
	return 0


func take_hit(amount: float, zone: int = 0) -> bool:
	if dead or owner_node == null or not is_instance_valid(owner_node):
		return false
	if owner_node.has_method("hit_part"):
		return bool(owner_node.hit_part(part, amount, zone))
	return false


func hush() -> void:
	dead = true
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = true
