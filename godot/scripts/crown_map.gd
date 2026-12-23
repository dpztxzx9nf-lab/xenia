extends Node3D
## Crown Chase castle roof: routes, spawns and everything solid. crown_keep.gd draws it.
const FLOOR := Boot.PLANET_RADIUS
const EDGE := 21.0
const RISE := 1.80

const ROUTE: Array[Vector3] = [
	Vector3(0,0,0), # 0 crown loop
	Vector3(0,0,13.5), Vector3(10,0,13.5), Vector3(16,0,13.5), Vector3(16,0,0),
	Vector3(16,0,-13.5), Vector3(10,0,-13.5), Vector3(0,0,-13.5),
	Vector3(-10,0,-13.5), Vector3(-16,0,-13.5), Vector3(-16,0,0),
	Vector3(-16,0,13.5), Vector3(-10,0,13.5),
	Vector3(10,RISE,7), Vector3(10,RISE,0), Vector3(10,RISE,-7),
	Vector3(-10,RISE,-7), Vector3(-10,RISE,0), Vector3(-10,RISE,7),
]
const LINK: Array[Vector2i] = [
	Vector2i(0,1),Vector2i(0,7),Vector2i(1,2),Vector2i(2,3),Vector2i(3,4),
	Vector2i(4,5),Vector2i(5,6),Vector2i(6,7),Vector2i(7,8),Vector2i(8,9),
	Vector2i(9,10),Vector2i(10,11),Vector2i(11,12),Vector2i(12,1),
	Vector2i(2,13),Vector2i(13,14),Vector2i(14,15),Vector2i(15,6),
	Vector2i(8,16),Vector2i(16,17),Vector2i(17,18),Vector2i(18,12),
]


static func _world(point: Vector3) -> Vector3:
	return point + Vector3.UP * FLOOR


static func spawn_points() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for point in [Vector3(0,0,15.5), Vector3(-15,0,14), Vector3(15,0,14), Vector3(16,0,0),
			Vector3(14,0,-14), Vector3(0,0,-15.5), Vector3(-14,0,-14), Vector3(-16,0,0)]:
		positions.append(_world(point + Vector3.UP * 0.06))
	return positions


static func crown_position() -> Vector3:
	return _world(Vector3(0.0, 0.07, 0.0))


static func route_points() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for point in ROUTE:
		positions.append(_world(point + Vector3.UP * 0.06))
	return positions


static func route_edges() -> Array[Vector2i]:
	return LINK.duplicate()


static func grapple_points() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for index: int in [1, 7, 4, 10, 13, 14, 15, 16, 17, 18]:
		positions.append(_world(ROUTE[index] + Vector3.UP * 0.06))
	return positions


func _ready() -> void:
	_solid(Vector3(0, -0.55, 0), Vector3(EDGE * 2.0, 1.1, EDGE * 2.0))
	for side: float in [-1.0, 1.0]:
		_solid(Vector3(side * 20.76, 0.64, 0), Vector3(0.48, 1.28, 41.0))
		_solid(Vector3(0, 0.64, side * 20.76), Vector3(42.0, 1.28, 0.48))
		_solid(Vector3(side * 10.0, RISE - 0.185, 0), Vector3(4.80, 0.37, 14.08))
		for post: float in [-5, 0, 5]:
			for a: float in [-1, 1]:
				_solid(Vector3(side * 10.0 + a * 1.91, 0.68, post), Vector3(0.43, 1.36, 0.80))
		for end: float in [-1.0, 1.0]:
			_ramp(side * 10.0, end)
			_solid(Vector3(side * 4.95, 0.42, end * 7.15), Vector3(2.1, 0.84, 2.8))
	add_child(preload("res://scripts/crown_keep.gd").new())


func _ramp(x: float, end: float) -> void:
	# One prism. Its upper end meets the walk, its lower end meets the roof.
	var upper: float = end * 7.0
	var lower: float = end * 12.60
	var points := PackedVector3Array()
	for w: float in [-2.40, 2.40]:
		points.append_array([Vector3(w, RISE - 0.03, upper), Vector3(w, -0.03, lower), Vector3(w, -0.18, upper), Vector3(w, -0.18, lower)])
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	_body(Vector3(x, 0.03, 0), shape)


func _solid(at: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	_body(at, shape)


func _body(at: Vector3, shape: Shape3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 3
	body.collision_mask = 0
	body.position = _world(at)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
