extends RefCounted
## The thin walls inside the town houses and the boards over their back doors, which give way to a
## breaching charge. The games and the world server cut the same hole into the same wall.

const Parts := preload("res://scripts/siege_tactics/siege_parts.gd")
const Building := preload("res://scripts/world_gen/poi_interiors/multi_story_building.gd")
const Lod := preload("res://scripts/world_gen/poi_interiors/world_lod_streamer.gd")

const SOFT := &"soft_walls"
const BOARDS := &"soft_boards"
const SOFT_THICK := 0.15
const HOLE := Vector2(1.5, 2.25)
const LEAST_STRIP := 0.3  # Anything narrower comes down with the hole.
const OFF := 0.3  # Metres from a wall to a charge on it, in a game that has it a hair elsewhere.


static func mark(building: Building) -> void:
	for level: Node3D in [building.ground_floor, building.second_floor]:
		for holder in level.get_children():
			if holder is StaticBody3D:
				continue
			for body in holder.get_children():
				if body is StaticBody3D and box_of(body) != Vector3.ZERO and box_of(body).z <= SOFT_THICK:
					body.add_to_group(SOFT)
	if building.boarded:
		building.boarded.add_to_group(BOARDS)


static func box_of(body: Node) -> Vector3:
	for child in body.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			return (child.shape as BoxShape3D).size
	return Vector3.ZERO


## The one that a charge at this place is on, or null. `beside` is anything in the same world.
static func find(beside: Node3D, at: Vector3) -> Node3D:
	var best: Node3D = null
	var least := OFF
	for wall: Node3D in beside.get_tree().get_nodes_in_group(SOFT) + beside.get_tree().get_nodes_in_group(BOARDS):
		if wall.is_queued_for_deletion() or wall.get_world_3d() != beside.get_world_3d():
			continue
		var spot := wall.to_local(at)
		var half := box_of(wall) * 0.5
		if wall.is_in_group(BOARDS):
			spot.y -= 1.075
			half = Vector3(0.6, 1.1, 0.1)
		var off := (spot.abs() - half).max(Vector3.ZERO).length()
		if off < least:
			least = off
			best = wall
	return best


static func drop_boards(boards: Node3D) -> void:
	boards.remove_from_group(BOARDS)
	boards.visible = false
	for body: CollisionObject3D in [boards] + boards.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = 0


## Takes a man-high piece out of one length of thin wall, and stands what is left of it back up.
## Gives the colour that it was painted.
static func cut(wall: StaticBody3D, at: Vector3) -> Color:
	var whole := box_of(wall)
	var spot := wall.to_local(at)
	var full := Rect2(-whole.x * 0.5, -whole.y * 0.5, whole.x, whole.y)
	var half := minf(HOLE.x, whole.x) * 0.5
	var middle := clampf(spot.x, full.position.x + half, full.end.x - half)
	var hole := Rect2(middle - half, full.position.y, half * 2.0, minf(HOLE.y, whole.y))
	if hole.position.x - full.position.x < LEAST_STRIP:
		hole = hole.expand(full.position)
	if full.end.x - hole.end.x < LEAST_STRIP:
		hole = hole.expand(Vector2(full.end.x, full.position.y))
	var tint := Parts.WOOD
	var paint: Material = null
	for child in wall.get_children():
		if child is MeshInstance3D and child.material_override:
			paint = child.material_override
			if paint is StandardMaterial3D:
				tint = (paint as StandardMaterial3D).albedo_color
	var holder := wall.get_parent() as Node3D
	for left: Rect2 in Building._cut(full, hole):
		if left.size.x < 0.02 or left.size.y < 0.02:
			continue
		var strip := StaticBody3D.new()
		strip.collision_layer = 1
		strip.set_meta(&"surface", wall.get_meta(&"surface", "stone"))
		strip.transform = wall.transform * Transform3D(Basis.IDENTITY, Vector3(left.get_center().x, left.get_center().y, 0))
		Lod.mark_detail(Parts.box(strip, Vector3.ZERO, Vector3(left.size.x, left.size.y, whole.z), paint))
		Parts.solid(strip, Vector3.ZERO, Vector3(left.size.x, left.size.y, whole.z))
		strip.add_to_group(SOFT)
		holder.add_child(strip)
	# The studs, broken off round the edge.
	var stud := Boot.matte(Parts.WOOD_DARK)
	for i in 5:
		var x := lerpf(hole.position.x + 0.1, hole.end.x - 0.1, i / 4.0)
		var long: float = [0.22, 0.1, 0.16, 0.08, 0.2][i]
		for low in 2:
			var y := hole.position.y + long * 0.25 if low else hole.end.y - long * 0.5
			Lod.mark_detail(Parts.box(holder, wall.transform * Vector3(x, y, 0), Vector3(0.06, long * (0.5 if low else 1.0), whole.z * 0.6), stud))
	wall.collision_layer = 0
	wall.visible = false
	wall.remove_from_group(SOFT)
	wall.queue_free()
	return tint
