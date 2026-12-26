extends RefCounted
## Collects the small shapes of a map and hands them to the renderer as one list of triangles.
## Every circle, line and polygon that a CanvasItem draws is a draw of its own, and the corner map
## has hundreds. It is spoken to like the CanvasItem itself, so the signs in map_pins.gd can be
## drawn on either. Lettering goes to the CanvasItem, in its turn.

const SOFT := 1.0  # Pixels over which an edge fades out.
const MOST_KEPT := 256

static var _discs: Dictionary[Vector2, PackedVector2Array] = {}  # By radius and width; 0 is filled.
static var _tints: Dictionary[Array, PackedColorArray] = {}
static var _fades: Dictionary[int, PackedByteArray] = {}

var _item: CanvasItem
var _lay := Transform2D.IDENTITY
var _points := PackedVector2Array()
var _colors := PackedColorArray()


func _init(item: CanvasItem) -> void:
	_item = item


## Everything so far goes on the sheet, under what is still to come.
func flush() -> void:
	if not _points.is_empty():
		RenderingServer.canvas_item_add_set_transform(_item.get_canvas_item(), Transform2D.IDENTITY)
		RenderingServer.canvas_item_add_triangle_array(_item.get_canvas_item(), PackedInt32Array(), _points, _colors)
	_points = PackedVector2Array()
	_colors = PackedColorArray()


func draw_set_transform(at: Vector2, turn := 0.0, size := Vector2.ONE) -> void:
	_lay = Transform2D(turn, size, 0.0, at)


func draw_circle(at: Vector2, radius: float, tint: Color, filled := true, width := -1.0, _soft := false) -> void:
	var key := Vector2(snappedf(radius, 0.1), 0.0 if filled else maxf(width, 0.1))
	var shape: PackedVector2Array = _discs.get(key, PackedVector2Array())
	if shape.is_empty():
		if _discs.size() > MOST_KEPT:
			_discs.clear()
			_tints.clear()
			_fades.clear()
		shape = _ring(key.x, key.y)
		_discs[key] = shape
	var paint_key := [shape.size(), filled, tint]
	var paint: PackedColorArray = _tints.get(paint_key, PackedColorArray())
	if paint.is_empty():
		var clear := Color(tint, 0.0)
		paint.resize(shape.size())
		var fade := _fades[_fade_key(shape.size(), filled)]
		for i in shape.size():
			paint[i] = tint if fade[i] else clear
		if _tints.size() > MOST_KEPT:
			_tints.clear()
		_tints[paint_key] = paint
	_points.append_array(_lay.translated_local(at) * shape)
	_colors.append_array(paint)


func draw_rect(box: Rect2, tint: Color, filled := true, width := -1.0) -> void:
	var corners: PackedVector2Array = [box.position, Vector2(box.end.x, box.position.y), box.end, Vector2(box.position.x, box.end.y)]
	if filled:
		_quad(corners[0], corners[1], corners[2], corners[3], tint, tint)
		return
	for i in 4:
		draw_line(corners[i], corners[(i + 1) % 4], tint, maxf(width, 1.0))


func draw_line(from: Vector2, to: Vector2, tint: Color, width := -1.0, soft := false) -> void:
	var side := (to - from).orthogonal().normalized()
	var half := side * maxf(width, 1.0) * 0.5
	_quad(from - half, to - half, to + half, from + half, tint, tint)
	if soft:
		var out := half + side * SOFT
		var clear := Color(tint, 0.0)
		_quad(from + half, to + half, to + out, from + out, tint, clear)
		_quad(from - half, to - half, to - out, from - out, tint, clear)


func draw_polyline(line: PackedVector2Array, tint: Color, width := -1.0, soft := false) -> void:
	for i in line.size() - 1:
		draw_line(line[i], line[i + 1], tint, width, soft)


func draw_arc(at: Vector2, radius: float, from: float, to: float, steps: int, tint: Color, width := -1.0, soft := false) -> void:
	var line := PackedVector2Array()
	for i in steps:
		line.append(at + Vector2.from_angle(lerpf(from, to, float(i) / (steps - 1))) * radius)
	draw_polyline(line, tint, width, soft)


func draw_colored_polygon(shape: PackedVector2Array, tint: Color) -> void:
	var order := Geometry2D.triangulate_polygon(shape) if shape.size() > 3 else PackedInt32Array([0, 1, 2])
	var laid := _lay * shape
	for i in order:
		_points.append(laid[i])
		_colors.append(tint)


func draw_string(font: Font, at: Vector2, text: String, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, size := 16, tint := Color.WHITE) -> void:
	flush()
	_item.draw_set_transform_matrix(_lay)
	_item.draw_string(font, at, text, align, width, size, tint)
	_item.draw_set_transform_matrix(Transform2D.IDENTITY)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, near: Color, far: Color) -> void:
	_points.append_array(_lay * PackedVector2Array([a, b, c, a, c, d]))
	_colors.append_array(PackedColorArray([near, near, far, near, far, far]))


static func _fade_key(size: int, filled: bool) -> int:
	return size * 2 + int(filled)


## The triangles of a disc, or of a ring where `width` is above 0, with soft edges.
static func _ring(radius: float, width: float) -> PackedVector2Array:
	var filled := width <= 0.0
	var steps := clampi(ceili(sqrt(radius) * 7.0), 10, 64)
	var edges: Array[Vector2] = []  # [radius, 1 where it is solid], from the middle out.
	if filled:
		edges = [Vector2(maxf(radius - SOFT * 0.5, 0.0), 1.0), Vector2(radius + SOFT * 0.5, 0.0)]
	else:
		edges = [Vector2(maxf(radius - width * 0.5 - SOFT, 0.0), 0.0), Vector2(maxf(radius - width * 0.5, 0.0), 1.0), Vector2(radius + width * 0.5, 1.0), Vector2(radius + width * 0.5 + SOFT, 0.0)]
	var shape := PackedVector2Array()
	var solid := PackedByteArray()
	for i in steps:
		var a := Vector2.from_angle(TAU * i / steps)
		var b := Vector2.from_angle(TAU * (i + 1) / steps)
		if filled:
			shape.append_array([Vector2.ZERO, a * edges[0].x, b * edges[0].x])
			solid.append_array([1, 1, 1])
		for k in edges.size() - 1:
			var near := edges[k]
			var far := edges[k + 1]
			shape.append_array([a * near.x, a * far.x, b * far.x, a * near.x, b * far.x, b * near.x])
			solid.append_array([int(near.y), int(far.y), int(far.y), int(near.y), int(far.y), int(near.y)])
	_fades[_fade_key(shape.size(), filled)] = solid
	return shape
