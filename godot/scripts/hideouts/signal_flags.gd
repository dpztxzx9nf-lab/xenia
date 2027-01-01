extends RefCounted
## The flags that ships spell with, one for each letter, as they are in the International Code of
## Signals. Each is a few flat shapes in a field from (0, 0), at the top of the pole's side, to (1, 1).
## The page that explains them and the cloth on a pole are both made from these.

const WHITE := Color("f1efe6")
const RED := Color("c8352c")
const BLUE := Color("2454a0")
const YELLOW := Color("f0c22e")
const BLACK := Color("23242a")


## [colour, outline] for each part, what lies under the others first.
static func parts(letter: String) -> Array[Array]:
	match letter:
		"A":
			return [_box(WHITE, 0, 0, 0.5, 1), [BLUE, PackedVector2Array([Vector2(0.5, 0), Vector2(1, 0), Vector2(0.75, 0.5), Vector2(0.5, 0.5)])],
				[BLUE, PackedVector2Array([Vector2(0.5, 0.5), Vector2(0.75, 0.5), Vector2(1, 1), Vector2(0.5, 1)])]]
		"B":
			return [[RED, PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0.75, 0.5), Vector2(0, 0.5)])],
				[RED, PackedVector2Array([Vector2(0, 0.5), Vector2(0.75, 0.5), Vector2(1, 1), Vector2(0, 1)])]]
		"C":
			return [_all(BLUE), _box(WHITE, 0, 0.2, 1, 0.6), _box(RED, 0, 0.4, 1, 0.2)]
		"D":
			return [_all(YELLOW), _box(BLUE, 0, 0.25, 1, 0.5)]
		"E":
			return [_box(BLUE, 0, 0, 1, 0.5), _box(RED, 0, 0.5, 1, 0.5)]
		"F":
			return [_all(WHITE), [RED, PackedVector2Array([Vector2(0.5, 0), Vector2(1, 0.5), Vector2(0.5, 1), Vector2(0, 0.5)])]]
		"G":
			return [_all(YELLOW), _box(BLUE, 1 / 6.0, 0, 1 / 6.0, 1), _box(BLUE, 0.5, 0, 1 / 6.0, 1), _box(BLUE, 5 / 6.0, 0, 1 / 6.0, 1)]
		"H":
			return [_box(WHITE, 0, 0, 0.5, 1), _box(RED, 0.5, 0, 0.5, 1)]
		"I":
			var disc := PackedVector2Array()
			for k in 20:
				disc.append(Vector2(0.5, 0.5) + Vector2.from_angle(TAU * k / 20.0) * Vector2(0.21, 0.26))
			return [_all(YELLOW), [BLACK, disc]]
		"J":
			return [_all(BLUE), _box(WHITE, 0, 1 / 3.0, 1, 1 / 3.0)]
		"K":
			return [_box(YELLOW, 0, 0, 0.5, 1), _box(BLUE, 0.5, 0, 0.5, 1)]
		"L":
			return [_all(YELLOW), _box(BLACK, 0.5, 0, 0.5, 0.5), _box(BLACK, 0, 0.5, 0.5, 0.5)]
		"M":
			return [_all(BLUE)] + _saltire(WHITE)
		"N":
			var squares: Array[Array] = [_all(WHITE)]
			for k in 16:
				if (k % 4 + k / 4) % 2 == 0:
					squares.append(_box(BLUE, k % 4 * 0.25, k / 4 * 0.25, 0.25, 0.25))
			return squares
		"O":
			return [_all(YELLOW), [RED, PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)])]]
		"P":
			return [_all(BLUE), _box(WHITE, 0.3, 0.3, 0.4, 0.4)]
		"Q":
			return [_all(YELLOW)]
		"R":
			return [_all(RED), _box(YELLOW, 0.4, 0, 0.2, 1), _box(YELLOW, 0, 0.39, 1, 0.22)]
		"S":
			return [_all(WHITE), _box(BLUE, 0.3, 0.3, 0.4, 0.4)]
		"T":
			return [_box(RED, 0, 0, 1 / 3.0, 1), _box(WHITE, 1 / 3.0, 0, 1 / 3.0, 1), _box(BLUE, 2 / 3.0, 0, 1 / 3.0, 1)]
		"U":
			return [_all(WHITE), _box(RED, 0, 0, 0.5, 0.5), _box(RED, 0.5, 0.5, 0.5, 0.5)]
		"V":
			return [_all(WHITE)] + _saltire(RED)
		"W":
			return [_all(BLUE), _box(WHITE, 0.2, 0.2, 0.6, 0.6), _box(RED, 0.37, 0.37, 0.26, 0.26)]
		"X":
			return [_all(WHITE), _box(BLUE, 0.4, 0, 0.2, 1), _box(BLUE, 0, 0.39, 1, 0.22)]
		"Y":
			# Each stripe lies between two lines x + y = so much.
			var stripes: Array[Array] = [_all(YELLOW)]
			for k in 5:
				stripes.append([RED, _band(0.2 + k * 0.4, 0.4 + k * 0.4)])
			return stripes
		"Z":
			var mid := Vector2(0.5, 0.5)
			return [[YELLOW, PackedVector2Array([Vector2(0, 0), Vector2(1, 0), mid])], [BLUE, PackedVector2Array([Vector2(1, 0), Vector2(1, 1), mid])],
				[RED, PackedVector2Array([Vector2(1, 1), Vector2(0, 1), mid])], [BLACK, PackedVector2Array([Vector2(0, 1), Vector2(0, 0), mid])]]
	return [_all(WHITE)]


static func _box(tint: Color, x: float, y: float, wide: float, tall: float) -> Array:
	return [tint, PackedVector2Array([Vector2(x, y), Vector2(x + wide, y), Vector2(x + wide, y + tall), Vector2(x, y + tall)])]


static func _all(tint: Color) -> Array:
	return _box(tint, 0, 0, 1, 1)


static func _saltire(tint: Color) -> Array[Array]:
	var thick := 0.14
	return [[tint, PackedVector2Array([Vector2(0, 0), Vector2(thick, 0), Vector2(1, 1 - thick), Vector2(1, 1), Vector2(1 - thick, 1), Vector2(0, thick)])],
		[tint, PackedVector2Array([Vector2(1, 0), Vector2(1, thick), Vector2(thick, 1), Vector2(0, 1), Vector2(0, 1 - thick), Vector2(1 - thick, 0)])]]


static func _band(from: float, to: float) -> PackedVector2Array:
	var ring := PackedVector2Array([Vector2(maxf(from - 1, 0), minf(from, 1)), Vector2(minf(from, 1), maxf(from - 1, 0))])
	if from < 1.0 and to > 1.0:
		ring.append(Vector2(1, 0))
	ring.append_array([Vector2(minf(to, 1), maxf(to - 1, 0)), Vector2(maxf(to - 1, 0), minf(to, 1))])
	if from < 1.0 and to > 1.0:
		ring.append(Vector2(0, 1))
	var clean := PackedVector2Array()
	for spot in ring:
		if clean.is_empty() or not (clean[-1].is_equal_approx(spot) or clean[0].is_equal_approx(spot)):
			clean.append(spot)
	return clean


## A flag as cloth, `wide` by `tall`, hanging from its upper corner at the pole. To be seen from both sides.
static func cloth(letter: String, wide: float, tall: float) -> ArrayMesh:
	var spots := PackedVector3Array()
	var tints := PackedColorArray()
	var normals := PackedVector3Array()
	var layer := 0
	for part: Array in parts(letter):
		var flat: PackedVector2Array = part[1]
		var order := Geometry2D.triangulate_polygon(flat)
		for side: float in [1.0, -1.0]:
			for k in range(0, order.size(), 3):
				var corners := [flat[order[k]], flat[order[k + 1]], flat[order[k + 2]]]
				# Godot's front faces go clockwise as they are seen.
				var clockwise: bool = (corners[1] - corners[0]).cross(corners[2] - corners[0]) > 0.0
				if clockwise != (side > 0.0):
					corners.reverse()
				for spot: Vector2 in corners:
					spots.append(Vector3(spot.x * wide, -spot.y * tall, side * (0.004 + layer * 0.006)))
					normals.append(Vector3(0, 0, side))
					tints.append(part[0])
		layer += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = tints
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
