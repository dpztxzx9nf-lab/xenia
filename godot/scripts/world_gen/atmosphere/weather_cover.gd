class_name WeatherCover
extends RefCounted
## The height of whatever stands over each square metre around the camera: roofs, awnings,
## bridges, or just the ground. Rain, snow and dust are left out below it, so a room stays dry
## from inside and from the street, while the rain goes on past its windows.
## The map repeats every 32 metres, as the weather's own box does.

const WIDE := 32
const OVER := 60.0
const UNDER := 40.0
## Rays each frame while new ground comes in, and afterwards, to notice what was built.
const NEW_EACH := 48
const AGAIN_EACH := 6
const OPEN := -100000.0

var map: ImageTexture

var _heights := PackedFloat32Array()
var _cells: Array[Vector2i] = []  # Which metre of the world each place in the map holds.
var _new: Array[int] = []
var _middle := Vector2i(1 << 30, 0)
var _next := 0
var _ray := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	_heights.resize(WIDE * WIDE)
	_heights.fill(OPEN)
	_cells.resize(WIDE * WIDE)
	_cells.fill(Vector2i(1 << 30, 0))
	_ray.collision_mask = 1
	map = ImageTexture.create_from_image(_image())


func follow(eye: Vector3, space: PhysicsDirectSpaceState3D) -> void:
	var middle := Vector2i(floori(eye.x), floori(eye.z))
	var changed := middle != _middle and _move(middle)
	for k in mini(NEW_EACH, _new.size()):
		changed = _look(_new.pop_back(), eye.y, space) or changed
	if _new.is_empty():
		for k in AGAIN_EACH:
			_next = (_next + 1) % _cells.size()
			changed = _look(_next, eye.y, space) or changed
	if changed:
		map.update(_image())


## The cover over this place, in the scene's metres.
func height(x: float, z: float) -> float:
	return _heights[posmod(floori(z), WIDE) * WIDE + posmod(floori(x), WIDE)]


# Forget the metres that are left behind, and queue the ones that took their place.
func _move(middle: Vector2i) -> bool:
	_middle = middle
	_new.clear()
	var corner := middle - Vector2i.ONE * (WIDE / 2)
	var moved := false
	for z in range(corner.y, corner.y + WIDE):
		for x in range(corner.x, corner.x + WIDE):
			var at := posmod(z, WIDE) * WIDE + posmod(x, WIDE)
			var cell := Vector2i(x, z)
			if _cells[at] != cell:
				_cells[at] = cell
				_heights[at] = OPEN
				moved = true
			if _heights[at] == OPEN:
				_new.append(at)
	return moved


func _look(at: int, eye: float, space: PhysicsDirectSpaceState3D) -> bool:
	var over := Vector3(_cells[at].x + 0.5, eye + OVER, _cells[at].y + 0.5)
	_ray.from = over
	_ray.to = over + Vector3.DOWN * (OVER + UNDER)
	var hit := space.intersect_ray(_ray)
	var high: float = hit["position"].y if hit else OPEN + 1.0
	var changed := absf(high - _heights[at]) > 0.02
	_heights[at] = high
	return changed


func _image() -> Image:
	return Image.create_from_data(WIDE, WIDE, false, Image.FORMAT_RF, _heights.to_byte_array())
