class_name WorldMeshBrush
extends RefCounted
## Collects simple flat-shaded, vertex-coloured solids into one mesh. Holds plain arrays
## until commit(), so it can be filled on a worker thread.

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()


func is_empty() -> bool:
	return vertices.is_empty()


## One triangle, clockwise from the front.
func tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	vertices.append_array([a, b, c])
	normals.append_array([normal, normal, normal])
	colors.append_array([color, color, color])


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	tri(a, b, c, color)
	tri(a, c, d, color)


## A box around the origin of `place`.
func box(place: Transform3D, size: Vector3, color: Color) -> void:
	var x := place.basis.x * size.x * 0.5
	var y := place.basis.y * size.y * 0.5
	var z := place.basis.z * size.z * 0.5
	var o := place.origin
	_side(o + y, x, z, color)
	_side(o - y, x, -z, color.darkened(0.12))
	_side(o + z, x, -y, color)
	_side(o - z, x, y, color)
	_side(o + x, z, y, color)
	_side(o - x, z, -y, color)


func _side(middle: Vector3, across: Vector3, down: Vector3, color: Color) -> void:
	quad(middle - across - down, middle + across - down, middle + across + down, middle - across + down, color)


## A beam between two points.
func beam(from: Vector3, to: Vector3, width: float, height: float, color: Color) -> void:
	box(beam_place(from, to), Vector3(width, height, from.distance_to(to)), color)


## Midway between two points, with z along the line between them.
static func beam_place(from: Vector3, to: Vector3) -> Transform3D:
	var along := (to - from).normalized()
	var up := Vector3.UP if absf(along.y) < 0.99 else Vector3.RIGHT
	return Transform3D(Basis.looking_at(along, up), (from + to) * 0.5)


## A cone, cylinder or anything between, standing on the origin of `place`.
func cone(place: Transform3D, bottom: float, top: float, tall: float, sides: int, color: Color, top_color := Color.TRANSPARENT) -> void:
	var cap := color if top_color == Color.TRANSPARENT else top_color
	var low := place.origin
	var high := place * Vector3(0, tall, 0)
	for i in sides:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / sides)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / sides)
		var la := place * (a * bottom)
		var lb := place * (b * bottom)
		var ha := place * (a * top + Vector3(0, tall, 0))
		var hb := place * (b * top + Vector3(0, tall, 0))
		if top > 0.0:
			tri(la, ha, hb, cap)
			tri(high, hb, ha, cap)
		if bottom > 0.0:
			tri(la, hb, lb, color)
			tri(low, la, lb, color.darkened(0.25))


## A faceted lump. `rough` is how uneven it is, `sink` how much of the bottom is cut off.
func lump(place: Transform3D, size: Vector3, rough: float, number: int, color: Color, detail := 1, sink := 0.35) -> void:
	var gold := (1.0 + sqrt(5.0)) * 0.5
	var p: Array[Vector3] = []
	for v: Vector3 in [Vector3(-1, gold, 0), Vector3(1, gold, 0), Vector3(-1, -gold, 0), Vector3(1, -gold, 0),
			Vector3(0, -1, gold), Vector3(0, 1, gold), Vector3(0, -1, -gold), Vector3(0, 1, -gold),
			Vector3(gold, 0, -1), Vector3(gold, 0, 1), Vector3(-gold, 0, -1), Vector3(-gold, 0, 1)]:
		p.append(v.normalized())
	var faces: Array[Vector3] = []
	for i: int in [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
			3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]:
		faces.append(p[i])
	for level in detail:
		var finer: Array[Vector3] = []
		for i in range(0, faces.size(), 3):
			var ab := (faces[i] + faces[i + 1]).normalized()
			var bc := (faces[i + 1] + faces[i + 2]).normalized()
			var ca := (faces[i + 2] + faces[i]).normalized()
			finer.append_array([faces[i], ab, ca, ab, faces[i + 1], bc, ca, bc, faces[i + 2], ab, bc, ca])
		faces = finer
	var bumps := FastNoiseLite.new()
	bumps.seed = number
	bumps.frequency = 0.9
	bumps.fractal_octaves = 2
	var shaped: Array[Vector3] = []
	for v in faces:
		var out := v * (1.0 + rough * bumps.get_noise_3dv(v))
		out.y = maxf(out.y, sink - 1.0)
		shaped.append(place * (out * size))
	for i in range(0, shaped.size(), 3):
		tri(shaped[i], shaped[i + 2], shaped[i + 1], color)


func to_arrays() -> Array:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	return arrays


func commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if not is_empty():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, to_arrays())
	return mesh


## The one flat, unoutlined, vertex-coloured material that everything here uses.
static func paint() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 1.0
	material.metallic_specular = 0.0
	return material
