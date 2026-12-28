extends RefCounted
## The land under a compound, in the compound's own space: x and z from the Base Core, and heights
## over the place where the core was planted. Pads, walls and the yard all stand on this, so a base
## on a slope looks built there. It depends on the land alone, so everybody sees the same base.

const CELL := 3.0  # The near ring's own cells, see world_tile.gd.
const YARD_CELL := 1.5  # A whole part of CELL, so the yard lies on the very triangles of the land.
const YARD_LIFT := 0.035
const DIRT: Array[Color] = [Color("B09A76"), Color("9C8763"), Color("BCA984")]

var _field: WorldField
var _at := Vector3.ZERO
var _yaw := 0.0
var _corners: Dictionary[Vector2i, float] = {}


func _init(field: WorldField, at: Vector3, yaw: float) -> void:
	_field = field
	_at = at
	_yaw = yaw


func height(x: float, z: float) -> float:
	var spot := _at + Vector3(x, 0.0, z).rotated(Vector3.UP, _yaw)
	return _land(spot.x, spot.z) - _at.y


## The lowest and the highest ground under a rectangle that is turned by `turn`.
func span(middle: Vector3, half: Vector2, turn := 0.0) -> Vector2:
	var found := Vector2(INF, -INF)
	for i in 3:
		for j in 3:
			var spot := middle + Vector3((i - 1) * half.x, 0.0, (j - 1) * half.y).rotated(Vector3.UP, turn)
			var h := height(spot.x, spot.z)
			found = Vector2(minf(found.x, h), maxf(found.y, h))
	return found


func _land(x: float, z: float) -> float:
	var i := floori(x / CELL)
	var j := floori(z / CELL)
	var u := x / CELL - i
	var v := z / CELL - j
	var b := _corner(i + 1, j)
	var c := _corner(i, j + 1)
	if u + v < 1.0:
		var a := _corner(i, j)
		return a + (b - a) * u + (c - a) * v
	var d := _corner(i + 1, j + 1)
	return d - (d - c) * (1.0 - u) - (d - b) * (1.0 - v)


func _corner(i: int, j: int) -> float:
	var key := Vector2i(i, j)
	if not _corners.has(key):
		_corners[key] = _field.soil_at(i * CELL, j * CELL)
	return _corners[key]


## Trodden earth over the whole compound that runs out into the grass.
func yard(half: float) -> ArrayMesh:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var tints := PackedColorArray()
	var order := PackedInt32Array()
	var reach := ceili((half * sqrt(2.0) + 1.0) / YARD_CELL)
	var first := Vector2i(floori(_at.x / YARD_CELL) - reach, floori(_at.z / YARD_CELL) - reach)
	var side := reach * 2 + 2
	for j in side:
		for i in side:
			var x := (first.x + i) * YARD_CELL
			var z := (first.y + j) * YARD_CELL
			var spot := Vector3(x - _at.x, _land(x, z) - _at.y + YARD_LIFT, z - _at.z).rotated(Vector3.UP, -_yaw)
			spots.append(spot)
			normals.append(_field.normal_at(x, z).rotated(Vector3.UP, -_yaw))
			var dice := hash(Vector2i(first.x + i, first.y + j))
			var tint: Color = DIRT[0].lerp(DIRT[1 + (dice & 1)], ((dice >> 3) & 63) / 63.0)
			# Worn through between the gate, the core and the bays, and thin along the walls.
			var edge := maxf(absf(spot.x), absf(spot.z))
			var worn := 1.0 - smoothstep(half - 5.0, half - 0.4, edge + (((dice >> 9) & 63) / 63.0 - 0.5) * 3.0)
			if absf(spot.x) < 2.4 and spot.z > 0.0:
				worn = maxf(worn, 1.0 - smoothstep(half, half + 3.0, spot.z))
			tint.a = worn * 0.94
			tints.append(tint)
	for j in side - 1:
		for i in side - 1:
			var a := j * side + i
			if maxf(maxf(tints[a].a, tints[a + 1].a), maxf(tints[a + side].a, tints[a + side + 1].a)) > 0.01:
				order.append_array([a, a + 1, a + side, a + 1, a + side + 1, a + side])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
