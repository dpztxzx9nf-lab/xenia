extends RefCounted
## The way round whatever an infected is stuck at: out of a room by its door, round a counter, about
## the corner of a house. The world has no map of ways, so it feels one out over the ground from
## where it stands, a few steps in each frame and only once it has got stuck. What it can break
## counts as open, though it would rather walk some way round that.
##
## All places are in world metres. `up` is always up there, as in zombie.gd.

const CELL := 0.4  # Less than a body is wide, so no thin wall slips between two steps.
const RADIUS := 0.3
const LOW := 0.34  # What is lower it steps over.
const TALL := 1.3
const RISES := 0.4  # From one step to the next.
const DROPS := 0.9
const BREAKS := 5.0  # Metres it would go round, rather than break something.
const FURTHER := 12.0  # Than the straight way: no longer round than that.
const MOST := 1600  # Steps tried, then there is no way.
const EACH_FRAME := 40  # For all of them together.
const STALE := 40  # Physics frames.
const THERE := 0.35
const MOVED := 2.5  # Metres somebody has gone from where the way leads.
const LOOK_EVERY := 0.4
const AGAIN := 1.0  # Seconds from one search to the next.
const NO_WAY := 5.0  # The same, once there was none.
const NEXT: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

static var _frame := -1
static var _left := 0
static var _shape: CapsuleShape3D

var points := PackedVector3Array()
var _at := 0
var _to := Vector3.INF
var _body: CharacterBody3D
var _wait := 0.0
var _asked := 0
var _look := 0.0
var _seeking := false
var _from := Vector3.ZERO
var _open: Array = []  # A heap of [cost, cell].
var _known: Dictionary = {}  # Cell -> [way so far, the cell before, its height, done, what it costs].


func _init(body: CharacterBody3D) -> void:
	_body = body
	if _shape == null:
		_shape = CapsuleShape3D.new()
		_shape.radius = RADIUS
		_shape.height = TALL


func leads() -> bool:
	return _at < points.size()


func at() -> int:
	return _at


func shift(by: Vector3) -> void:
	_to += by
	_from += by
	for i in points.size():
		points[i] += by
	for cell: Vector2i in _known:
		_known[cell][2] += by.y


func forget() -> void:
	points.clear()
	_at = 0
	_seeking = false
	_open.clear()
	_known.clear()


## It is stuck on its way to `goal`.
func seek(goal: Vector3) -> void:
	if _seeking:
		return
	forget()  # Where that led it is stuck as well.
	if _wait > 0.0 or not goal.is_finite():
		return
	_wait = AGAIN
	_asked = Engine.get_physics_frames()
	_from = _body.global_position
	_to = goal
	if _flat(_from, goal) > 40.0:
		return
	_seeking = true
	_known[Vector2i.ZERO] = [0.0, Vector2i.ZERO, _from.y, false, 0.0]
	_push([_flat(_from, goal), Vector2i.ZERO])


## Where to go next for `goal`: along the way it has found, or else straight there.
func next(goal: Vector3, delta: float) -> Vector3:
	_wait = maxf(_wait - delta, 0.0)
	var now := Engine.get_physics_frames()
	if now - _asked > STALE:
		forget()  # It has been about something else since.
	_asked = now
	if _seeking:
		_search()
	if not leads():
		return goal
	_look -= delta
	if _look <= 0.0:
		_look = LOOK_EVERY * randf_range(0.9, 1.1)
		if _flat(_body.global_position, goal) < 12.0 and _clear(_body.global_position, goal):
			forget()
			return goal
		if goal.distance_to(_to) > MOVED and _wait <= 0.0 and not _seeking:
			var old := points
			var at := _at
			seek(goal)
			if _seeking:
				points = old  # Until it knows better.
				_at = at
	while leads() and _flat(points[_at], _body.global_position) < THERE:
		_at += 1
	return points[_at] if leads() else goal


func _search() -> void:
	var now := Engine.get_physics_frames()
	if now != _frame:
		_frame = now
		_left = EACH_FRAME
	while _left > 0:
		if _open.is_empty() or _known.size() > MOST:
			forget()
			_wait = NO_WAY
			return
		_left -= 1
		var cell: Vector2i = _pop()[1]
		var row: Array = _known[cell]
		if row[3]:
			continue
		row[3] = true
		var here := _place(cell, row[2])
		if absf(here.y - _to.y) < 1.2 and (_flat(here, _to) < CELL or _flat(here, _to) < 1.3 and _sees(here, _to)):
			_found(cell)
			return
		for step in NEXT:
			var other := cell + step
			var way: float = row[0] + CELL * (1.0 if step.x == 0 or step.y == 0 else 1.414)
			var was: Array = _known.get(other, [])
			if not was.is_empty() and (was[3] or was[0] <= way):
				continue
			var stand: Vector2
			if was.is_empty():
				_left -= 1
				stand = _stands(_place(other, row[2]))
			else:
				stand = Vector2(was[2], was[4])
			if is_inf(stand.y):
				_known[other] = [-INF, cell, row[2], true, INF]
				continue
			way += stand.y
			var ahead := _flat(_place(other, 0.0), _to)
			if way + ahead > _flat(_from, _to) + FURTHER + BREAKS * 2.0:
				continue
			_known[other] = [way, cell, stand.x, false, stand.y]
			_push([way + ahead, other])


## The height of the ground there, and what it costs to stand on it: INF where nobody can.
func _stands(at: Vector3) -> Vector2:
	var space := _body.get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * (LOW + 0.2), at - Vector3.UP * DROPS, 1)
	ray.exclude = _apart()
	var ground := space.intersect_ray(ray)
	if ground.is_empty() or ground["position"].y - at.y > RISES:
		return Vector2(0.0, INF)
	var spot: Vector3 = ground["position"]
	var cost := 0.0
	for hit in space.intersect_shape(_query(spot), 6):
		var thing: Object = hit["collider"]
		if not _gives_way(thing):
			return Vector2(0.0, INF)
		cost = BREAKS * 0.25  # It is about four steps through a door.
	return Vector2(spot.y, cost)


static func _gives_way(thing: Object) -> bool:
	if not thing is Node:
		return false
	# A wall of a player's base is only for those who came for the base.
	if "breached" in thing:
		return false  # A whole wall takes it for ever.
	return (thing.is_in_group("breakable") or thing.is_in_group("barricades")) and not thing.has_method(&"broken") and thing.has_method(&"hurt")


func _found(cell: Vector2i) -> void:
	var way: Array[Vector3] = []
	while true:
		way.push_front(_place(cell, _known[cell][2]))
		if cell == Vector2i.ZERO:
			break
		cell = _known[cell][1]
	forget()
	# Straight wherever that is open, and from where it stands by now.
	var here := _body.global_position
	var k := 0
	while k < way.size():
		var far := k
		while far + 1 < way.size() and _clear(here, way[far + 1]):
			far += 1
		points.append(way[far])
		here = way[far]
		k = far + 1
	_look = LOOK_EVERY


func _clear(a: Vector3, b: Vector3) -> bool:
	if absf(a.y - b.y) > maxf(0.35, _flat(a, b) * 0.6):
		return false
	var query := _query(a)
	query.motion = b - a
	# Not all the way: whoever is there may stand against a wall.
	var long := maxf(_flat(a, b), 0.01)
	return _body.get_world_3d().direct_space_state.cast_motion(query)[0] * long > long - 0.1


func _sees(a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a + Vector3.UP * 0.9, b + Vector3.UP * 0.9, 1)
	ray.exclude = _apart()
	return _body.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _query(at: Vector3) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.collision_mask = 1
	query.exclude = _apart()
	query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (LOW + TALL * 0.5))
	return query


func _apart() -> Array[RID]:
	var out: Array[RID] = [_body.get_rid()]
	var prey: Variant = _body.get("player")
	if is_instance_valid(prey) and prey is CollisionObject3D:
		out.append(prey.get_rid())
	return out


func _place(cell: Vector2i, y: float) -> Vector3:
	return Vector3(_from.x + cell.x * CELL, y, _from.z + cell.y * CELL)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _push(entry: Array) -> void:
	_open.append(entry)
	var i := _open.size() - 1
	while i > 0:
		var over := (i - 1) >> 1
		if _open[over][0] <= entry[0]:
			break
		_open[i] = _open[over]
		i = over
	_open[i] = entry


func _pop() -> Array:
	var top: Array = _open[0]
	var last: Array = _open.pop_back()
	if _open.is_empty():
		return top
	var i := 0
	while true:
		var under := i * 2 + 1
		if under >= _open.size():
			break
		if under + 1 < _open.size() and _open[under + 1][0] < _open[under][0]:
			under += 1
		if _open[under][0] >= last[0]:
			break
		_open[i] = _open[under]
		i = under
	_open[i] = last
	return top
