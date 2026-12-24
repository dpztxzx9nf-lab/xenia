class_name WorldPolylineGrid
extends RefCounted
## Fast "what is the nearest point on this line" for long road and river polylines.
##
## Every line is indexed into square cells by which of its segments come within `reach`.
## A query far from every line costs one dictionary lookup. Read only once the lines are
## added, so any number of worker threads can query it at the same time.

const CELL := 48.0
const STRIDE := 4  # Coarse search step along a line, in points.
const HIT := 4  # Values per hit: line, segment, how far along the segment, distance.
const NOTHING: PackedFloat64Array = []

var reach := 80.0
var _lines: Array[PackedVector2Array] = []
var _cells: Dictionary[Vector2i, PackedInt32Array] = {}  # Runs of [line, first, last].


func _init(how_far: float) -> void:
	reach = how_far


## Add a line of evenly spaced points. Returns its index.
func add_line(points: PackedVector2Array) -> int:
	var line := _lines.size()
	_lines.append(points)
	for i in points.size() - 1:
		var low := (points[i].min(points[i + 1]) - Vector2.ONE * reach) / CELL
		var high := (points[i].max(points[i + 1]) + Vector2.ONE * reach) / CELL
		for cz in range(floori(low.y), floori(high.y) + 1):
			for cx in range(floori(low.x), floori(high.x) + 1):
				var key := Vector2i(cx, cz)
				var runs: PackedInt32Array = _cells.get(key, PackedInt32Array())
				var end := runs.size()
				if end > 0 and runs[end - 3] == line and runs[end - 1] == i - 1:
					runs[end - 1] = i
				else:
					runs.append_array([line, i, i])
				_cells[key] = runs
	return line


## The nearest point of each line within reach, HIT values apiece.
func query(x: float, z: float) -> PackedFloat64Array:
	var runs: PackedInt32Array = _cells.get(Vector2i(floori(x / CELL), floori(z / CELL)), PackedInt32Array())
	if runs.is_empty():
		return NOTHING
	var hits := PackedFloat64Array()
	var spot := Vector2(x, z)
	for r in range(0, runs.size(), 3):
		var points := _lines[runs[r]]
		var first := runs[r + 1]
		var last := runs[r + 2]
		var near := first
		var best := INF
		for i in range(first, last + 2, STRIDE):
			var gap := spot.distance_squared_to(points[i])
			if gap < best:
				best = gap
				near = i
		if spot.distance_squared_to(points[last + 1]) < best:
			near = last + 1
		best = INF
		var segment := first
		var part := 0.0
		for i in range(maxi(first, near - STRIDE), mini(last, near + STRIDE - 1) + 1):
			var a := points[i]
			var along := points[i + 1] - a
			var on := clampf((spot - a).dot(along) / along.length_squared(), 0.0, 1.0)
			var gap := spot.distance_squared_to(a + along * on)
			if gap < best:
				best = gap
				segment = i
				part = on
		if best < reach * reach:
			hits.append_array([runs[r], segment, part, sqrt(best)])
	return hits


## A centripetal Catmull-Rom curve through the corners, as points about `spacing` apart.
static func smooth(corners: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var dense := PackedVector2Array()
	var count := corners.size()
	for i in count - 1:
		var p1 := corners[i]
		var p2 := corners[i + 1]
		var p0 := corners[i - 1] if i > 0 else p1 * 2.0 - p2
		var p3 := corners[i + 2] if i + 2 < count else p2 * 2.0 - p1
		var t1 := sqrt(p0.distance_to(p1))
		var t2 := t1 + sqrt(p1.distance_to(p2))
		var t3 := t2 + sqrt(p2.distance_to(p3))
		for step in 24:
			var t := lerpf(t1, t2, step / 24.0)
			var a1 := p0.lerp(p1, t / t1)
			var a2 := p1.lerp(p2, (t - t1) / (t2 - t1))
			var a3 := p2.lerp(p3, (t - t2) / (t3 - t2))
			dense.append(a1.lerp(a2, t / t2).lerp(a2.lerp(a3, (t - t1) / (t3 - t1)), (t - t1) / (t2 - t1)))
	dense.append(corners[count - 1])
	return _even(dense, spacing)


static func _even(line: PackedVector2Array, spacing: float) -> PackedVector2Array:
	var total := 0.0
	for i in line.size() - 1:
		total += line[i].distance_to(line[i + 1])
	var steps := maxi(1, roundi(total / spacing))
	var step := total / steps
	var out := PackedVector2Array([line[0]])
	var walked := 0.0
	for i in line.size() - 1:
		var part := line[i].distance_to(line[i + 1])
		while out.size() < steps and walked + part >= step * out.size():
			out.append(line[i].lerp(line[i + 1], (step * out.size() - walked) / part))
		walked += part
	out.append(line[line.size() - 1])
	return out
