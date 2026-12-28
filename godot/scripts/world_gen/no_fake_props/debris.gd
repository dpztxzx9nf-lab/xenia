extends Node3D
## Planks, door scraps and glass that fly off something broken: real bodies that tumble, come
## to rest and shrink away. They land on the world and nothing ever lands on them, so they
## cannot trip anyone. There is a most, and past it the oldest goes.

const BlastWave := preload("res://scripts/blast_wave.gd")
const Meshes := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")

const MOST := 56
const LASTS := 6.5
const GLASS_LASTS := 4.2
const FASTEST := 16.0
const BLAST_THROW := 9.5
const SHRINK := 0.6

var _pieces: Array[RigidBody3D] = []

static var _boxes: Dictionary[Vector3, BoxMesh] = {}
static var _coats: Dictionary[Color, Material] = {}


func _enter_tree() -> void:
	add_to_group(&"debris_pools")


## A blast nearby throws what still lies here, see blast_wave.gd.
func shove(at: Vector3, radius: float) -> void:
	for piece in _pieces:
		if not is_instance_valid(piece):
			continue
		var push := BlastWave.speed_at(piece.global_position, at, radius, BLAST_THROW)
		if push.is_zero_approx():
			continue
		piece.sleeping = false
		piece.linear_velocity = (piece.linear_velocity + push).limit_length(FASTEST)
		piece.angular_velocity += _tumble(push)


## End over end along the way it goes, and a little of every other way.
static func _tumble(velocity: Vector3) -> Vector3:
	return Vector3.UP.cross(velocity).limit_length(10.0) * randf_range(0.6, 1.4) + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 5.0


## Throw one piece. `at` and `velocity` are the scene's.
func toss(at: Transform3D, size: Vector3, tint: Color, velocity: Vector3, clear := false) -> RigidBody3D:
	while _pieces.size() >= MOST:
		var oldest: RigidBody3D = _pieces.pop_front()
		if is_instance_valid(oldest):
			oldest.queue_free()
	var piece := RigidBody3D.new()
	piece.collision_layer = 0
	piece.collision_mask = 1
	piece.mass = 2.0
	piece.angular_damp = 0.6
	piece.can_sleep = true
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	# Never thinner than the floor can hold up.
	block.size = size.max(Vector3.ONE * 0.05)
	shape.shape = block
	piece.add_child(shape)
	var shown := MeshInstance3D.new()
	shown.mesh = _box(size)
	shown.material_override = _coat(tint, clear)
	shown.visibility_range_end = 90.0
	if clear:
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	piece.add_child(shown)
	add_child(piece)
	piece.global_transform = at
	piece.reset_physics_interpolation()  # Or it is seen coming from the middle of the world.
	piece.linear_velocity = velocity.limit_length(FASTEST)
	piece.angular_velocity = _tumble(piece.linear_velocity)
	_pieces.append(piece)
	var fade := piece.create_tween()
	fade.tween_interval((GLASS_LASTS if clear else LASTS) * randf_range(0.8, 1.1))
	fade.tween_property(shown, "scale", Vector3.ONE * 0.02, SHRINK)
	fade.tween_callback(func() -> void:
		_pieces.erase(piece)
		piece.queue_free())
	return piece


func count() -> int:
	_pieces = _pieces.filter(func(piece: Variant) -> bool: return is_instance_valid(piece))
	return _pieces.size()


## Everything to draw once before the first break, see no_fake_props.gd.
static func _coat(tint: Color, clear: bool) -> Material:
	if not _coats.has(tint) and not clear:
		_coats[tint] = WorldStyle.prop(0.8, 0.0, tint)
	elif not _coats.has(tint):
		var coat: StandardMaterial3D = Meshes.glass().duplicate()
		coat.vertex_color_use_as_albedo = false
		coat.albedo_color = tint
		_coats[tint] = coat
	return _coats[tint]


## Sizes are few: whoever breaks picks from a short list.
static func _box(size: Vector3) -> BoxMesh:
	if not _boxes.has(size):
		var made := BoxMesh.new()
		made.size = size
		_boxes[size] = made
	return _boxes[size]
