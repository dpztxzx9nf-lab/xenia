extends Node3D
## A stick that a dog has found. It lies at the player's feet until they throw it, and flies, bounces
## and lies there until some dog has it again. There is never more than one for each player.
##
## Its place is in world metres, as with everything of the wildlife node.

const GRAVITY := 11.0
const THROW := 12.5
const LOFT := 0.62  # Radians that it goes up at.
const LASTS := 90.0  # Seconds that it lies about before it is one stick among many.

var life: Node3D
var by: Node3D  # The dog that has it in its mouth.
var flying := false
var speed := Vector3.ZERO
var idle := 0.0
var thrown := 0
var live := true  # Somebody still cares about it.


static func model() -> MeshInstance3D:
	var stick := MeshInstance3D.new()
	var kit := SurfaceTool.new()
	var wood := CylinderMesh.new()
	wood.top_radius = 0.011
	wood.bottom_radius = 0.017
	wood.height = 0.46
	wood.radial_segments = 7
	wood.rings = 1
	var twig := CylinderMesh.new()
	twig.top_radius = 0.004
	twig.bottom_radius = 0.008
	twig.height = 0.13
	twig.radial_segments = 5
	twig.rings = 1
	# It lies along x, a little crooked, as it does between a dog's teeth.
	kit.append_from(wood, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO))
	kit.append_from(twig, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5 - 0.7), Vector3(-0.12, 0.045, 0.0)))
	stick.mesh = kit.commit()
	stick.material_override = Boot.matte(Color("6B4F36"))
	return stick


func _init(manager: Node3D) -> void:
	name = "DogStick"
	life = manager
	add_child(model())


## In the mouth of a dog, or out of it.
func held(dog: Node3D) -> void:
	by = dog
	flying = false
	idle = 0.0


func put_down(at: Vector3) -> void:
	by = null
	idle = 0.0
	position = Vector3(at.x, _floor(at) + 0.02, at.z)
	rotation = Vector3(0, rotation.y, 0)


## Out of the hand of somebody who stands at `from` and looks along `way`.
func throw(from: Vector3, way: Vector3) -> void:
	by = null
	flying = true
	idle = 0.0
	thrown += 1
	position = from
	var flat := (way * Vector3(1, 0, 1)).normalized()
	speed = (flat * cos(LOFT) + Vector3.UP * sin(LOFT)) * THROW


func free_to_take() -> bool:
	return by == null and not flying


func tick(delta: float) -> void:
	if by != null:
		if not is_instance_valid(by):
			by = null
			return
		position = by.position + Basis(Vector3.UP, by.rotation.y) * by.rig.mouth()
		rotation = Vector3(0, by.rotation.y, 0)
		return
	if not flying:
		idle += delta
		return
	speed.y -= GRAVITY * delta
	var to := position + speed * delta
	rotate_object_local(Vector3.UP, 9.0 * delta)
	var hit: Dictionary = life.ray(position, to)
	if hit.is_empty():
		position = to
		if position.y < _floor(position) - 0.05:
			_land()
		return
	var normal: Vector3 = hit["normal"]
	position = life.to_local(hit["position"]) + normal * 0.03
	speed = speed.bounce(normal) * (0.34 if normal.y > 0.5 else 0.25)
	if normal.y > 0.5:
		WorldSfx.play_impact("wood", global_position)
		if speed.length() < 1.6:
			_land()


func _land() -> void:
	flying = false
	speed = Vector3.ZERO
	put_down(position)


func _floor(at: Vector3) -> float:
	var hit: Dictionary = life.ray(at + Vector3.UP * 0.6, at + Vector3.DOWN * 3.0)
	return life.to_local(hit["position"]).y if not hit.is_empty() else life.Places.height_at(at.x, at.z)
