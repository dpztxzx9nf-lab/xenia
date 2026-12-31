extends RefCounted
## Where somebody can walk in the yard of a base, and into its buildings. It is felt out over the
## ground a little in each frame, whenever something is built or torn down. All in world metres.

const CELL := 0.6
const HALF := 13.2
const RADIUS := 0.26
const RISE := 0.3  # A step, but no bench.
const EACH := 150  # Places felt in one frame.

var ready := false
var _side := int(HALF * 2.0 / CELL) + 1
var _net := AStar3D.new()
var _heights := PackedFloat32Array()
var _next := 0
var _zone: Node3D
var _at := Transform3D.IDENTITY
var _shape := CapsuleShape3D.new()
var _from := -1


func start(zone: Node3D, core: Vector3, yaw: float) -> void:
	_zone = zone
	_at = Transform3D(Basis(Vector3.UP, yaw), core)
	_shape.radius = RADIUS
	_shape.height = 1.25
	_net.clear()
	_heights.resize(_side * _side)
	_heights.fill(INF)
	_next = 0
	ready = false


## Feel out a few more. True once there is something new to go by.
func feel() -> bool:
	if ready:
		return false
	for k in EACH:
		if _next >= _side * _side:
			_close()
			return true
		_try(_next)
		_next += 1
	return false


func _try(i: int) -> void:
	var spot := _at * Vector3(i % _side * CELL - HALF, 0.0, i / _side * CELL - HALF)
	var space := _zone.get_world_3d().direct_space_state
	var top := _zone.to_global(spot)
	# From under the ceilings, so that a roof is no floor.
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top + Vector3.UP * 1.9, top + Vector3.DOWN * 3.0, 1))
	if hit.is_empty() or hit["normal"].y < 0.7:
		return
	var ask := PhysicsShapeQueryParameters3D.new()
	ask.shape = _shape
	ask.collision_mask = 1
	ask.transform = Transform3D(Basis.IDENTITY, hit["position"] + Vector3.UP * 1.02)
	if not space.intersect_shape(ask, 1).is_empty():
		return
	spot.y = _zone.to_local(hit["position"]).y
	_heights[i] = spot.y
	_net.add_point(i, spot)
	for back: int in [i - 1, i - _side, i - _side - 1, i - _side + 1]:
		if back >= 0 and absi(back % _side - i % _side) < 2 and _net.has_point(back) and absf(_heights[back] - spot.y) < RISE:
			_net.connect_points(i, back)


func _close() -> void:
	ready = true
	# Everybody has to be able to get to the gate, and what cannot be reached from there is left out.
	_from = _net.get_closest_point(_at * Vector3(0, 0, 9.0)) if _net.get_point_count() > 0 else -1


## The nearest place to stand by `spot` that can be walked to, or Vector3.INF.
func stand(spot: Vector3, reach := 2.0) -> Vector3:
	if _from < 0:
		return Vector3.INF
	var into := _at.affine_inverse() * spot
	var best := Vector3.INF
	var least := reach
	var wide := ceili(reach / CELL)
	var x := roundi((into.x + HALF) / CELL)
	var z := roundi((into.z + HALF) / CELL)
	for dz in range(-wide, wide + 1):
		for dx in range(-wide, wide + 1):
			var i := (z + dz) * _side + x + dx
			if x + dx < 0 or x + dx >= _side or z + dz < 0 or z + dz >= _side or not _net.has_point(i):
				continue
			var at := _net.get_point_position(i)
			var gap := at.distance_to(spot)
			if gap < least and not _net.get_id_path(_from, i).is_empty():
				least = gap
				best = at
	return best


func way(from: Vector3, to: Vector3) -> PackedVector3Array:
	if _from < 0:
		return PackedVector3Array()
	return _net.get_point_path(_net.get_closest_point(from), _net.get_closest_point(to))
