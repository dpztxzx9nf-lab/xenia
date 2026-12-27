extends RefCounted
## The line of the Red Mesa rally: out along the highway, round, and home over the open dirt
## beside it. Worked out from WorldField alone and safe on any thread, because density_plan.gd
## asks for it to keep rocks and cactus off the lane.

const ROAD := &"red_mesa_highway"
const ALONG := 0.42  # Where the start arch stands, as a share of the road.
const OUT := 44  # Road points to the far turn, 8 m each.
const BACK := -5  # And to the near one, behind the start.
const WIDE := 19.0  # Radius of both turns; the dirt lane lies twice this off the road.
const LANE_CLEAR := 8.0
const ROAD_HALF := 7.6
const DIRT_HALF := 6.4


static func start_point(field: WorldField) -> int:
	if field == null or field.roads == null:
		return -1
	var line: Dictionary = field.roads.line(ROAD)
	return -1 if line.is_empty() else int(line["first"]) + int(int(line["count"]) * ALONG)


static func _side(field: WorldField, i: int) -> Vector2:
	var way := field.roads.side(i)
	return Vector2(way.x, way.z)


## World x and z of a spot `off` metres to the right of a road point and `ahead` metres on.
static func _spot(field: WorldField, i: int, off: float, ahead := 0.0) -> Vector2:
	var side := _side(field, i)
	return Vector2(field.roads.px[i], field.roads.pz[i]) + side * off + Vector2(side.y, -side.x) * ahead


## {at, way, half} in world metres: the start, then every checkpoint, then the start again as the finish.
static func gates(field: WorldField) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var i := start_point(field)
	if i < 0:
		return found
	for row: Array in [[0, 0.0, 0.0, 0], [22, 0.0, 0.0, 0], [OUT, WIDE, WIDE, 1], [33, WIDE * 2.0, 0.0, 2], [11, WIDE * 2.0, 0.0, 2], [BACK, WIDE, -WIDE, 3], [0, 0.0, 0.0, 0]]:
		var side := _side(field, i + int(row[0]))
		var on := Vector2(side.y, -side.x)
		found.append({"at": _spot(field, i + int(row[0]), row[1], row[2]), "way": [on, side, -on, -side][row[3]], "half": ROAD_HALF if row[1] == 0.0 else DIRT_HALF})
	return found


## The middle of the dirt lane, from the paving at the far turn back to the paving at the near one.
static func lane(field: WorldField) -> PackedVector2Array:
	var line := PackedVector2Array()
	var i := start_point(field)
	if i < 0:
		return line
	for k in range(1, 9):
		var turn := PI * k / 8.0
		line.append(_spot(field, i + OUT, WIDE - WIDE * cos(turn), WIDE * sin(turn)))
	for k in range(OUT - 1, BACK, -1):
		line.append(_spot(field, i + k, WIDE * 2.0))
	for k in 8:
		var turn := PI * k / 8.0
		line.append(_spot(field, i + BACK, WIDE + WIDE * cos(turn), -WIDE * sin(turn)))
	return line
