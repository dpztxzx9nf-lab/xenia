extends "res://scripts/world_gen/climbable_ladder.gd"
## The rungs in a storm drain's shaft, from its floor to the lid in the street. It is climbed like
## any other ladder, every step of the way, and the lid swings open over whoever comes up. In the
## street nothing stands over the ground, so they get on and off beside the lid.
##
## It stands against the far wall of the shaft with the climber's side towards the room.

const LID_AT := 1.7  # The climber's feet are this far under the street when the lid opens.
const FROM_STREET := 1.9
const BESIDE := 1.35  # From the middle of the lid to where they stand beside it.
const ROOM := Vector2(0.32, 1.6)  # A person: half as wide, and as tall.

## Its number in drain_sites.gd.
var number := -1
## The body in the street that holds the lid.
var lid: Node3D


func _build() -> void:
	var b := PoiBuilder.new(null, {"x": 0.0, "z": 0.0, "height": 0.0})
	for way: float in [-1.0, 1.0]:
		b.box(Vector3(way * HALF_WIDE, height * 0.5 - 0.1, 0), Vector3(0.05, height - 0.2, 0.05), STEEL)
		for k in maxi(roundi(height / 2.0), 1):
			b.box(Vector3(way * HALF_WIDE, minf(0.6 + k * 2.0, height - 0.4), -0.1), Vector3(0.05, 0.06, 0.2), STEEL.darkened(0.2))
	for k in range(1, floori((height - 0.15) / RUNG) + 1):
		b.box(Vector3(0, k * RUNG, 0), Vector3(HALF_WIDE * 2.0, 0.035, 0.035), STEEL.lightened(0.1))
	var drawn := PoiStreamer._make_tier(b, PoiBuilder.DRAW_SHELL)
	for piece: MeshInstance3D in drawn.get_children():
		piece.visibility_range_end = 40.0
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(drawn)


## From its foot, or from beside the lid.
func gap_to(player: Node3D) -> float:
	var spot := global_transform.affine_inverse() * player.global_position
	if absf(spot.y - height) < 1.2:
		var off := Vector2(spot.x, spot.z - STAND_OFF).length()
		return off if off < FROM_STREET else INF
	if spot.z > -0.2 and spot.y > -1.0 and spot.y < height - 1.2:
		var off := Vector2(spot.x, spot.z - STAND_OFF).length()
		return off if off < REACH else INF
	return INF


func try_walk_up(player: CharacterBody3D) -> bool:
	if (global_transform.affine_inverse() * player.global_position).y > height - 1.2:
		return false  # Nobody falls in by walking over it.
	return super.try_walk_up(player)


func attach(player: CharacterBody3D) -> bool:
	if not super.attach(player):
		return false
	if _from.y > height - 1.2:
		landing = Vector3(_from.x, _from.y, _from.z)
		phase = Phase.STEP_OVER
		climbed = -1.0
	return true


## Whether somebody is on their way through the lid.
func opens() -> bool:
	if phase == Phase.IDLE or not is_instance_valid(_player):
		return false
	return (global_transform.affine_inverse() * _player.global_position).y > height - LID_AT - 0.6


func _climb(delta: float, push: float) -> void:
	if push > 0.0 and climbed > height - LID_AT:
		landing = _beside()
	super._climb(delta, push)


# The place beside the lid that has room for a person: behind the ladder first, then round it.
func _beside() -> Vector3:
	var space := get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = ROOM.x
	shape.height = ROOM.y
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	var first := Vector3(0, height, STAND_OFF - BESIDE)
	for k: int in [0, 1, -1, 2, -2, 3, -3, 4]:
		var spot := Vector3(0, height, STAND_OFF) + Basis(Vector3.UP, k * PI * 0.25) * Vector3(0, 0, -BESIDE)
		query.transform = global_transform * Transform3D(Basis.IDENTITY, spot + Vector3.UP * (ROOM.y * 0.5 + 0.25))
		if space.intersect_shape(query, 1).is_empty():
			return spot
	return first


func _finish(push: Vector3) -> void:
	# There is a wall in front of whoever lets go inside the shaft.
	super._finish(push if climbed < 1.0 else Vector3.ZERO)
