extends "res://scripts/part_mesh.gd"

## Shapes for whole weapons built in code, on top of the Gunsmith's part builder: bars swept
## along a line, ground blades, axe heads and turned handles.

const INK := {
	"steel": Color(0.300, 0.310, 0.330, 2.5 / 16.0),
	"dark_steel": Color(0.085, 0.090, 0.100, 2.5 / 16.0),
	"edge": Color(0.640, 0.660, 0.700, 2.5 / 16.0),
	"chrome": Color(0.500, 0.520, 0.560, 2.5 / 16.0),
	"red": Color(0.760, 0.030, 0.022, 1.5 / 16.0),
	"ash": Color(0.620, 0.370, 0.130, 4.5 / 16.0),
	"hickory": Color(0.500, 0.225, 0.060, 4.5 / 16.0),
	"walnut": Color(0.290, 0.090, 0.028, 4.5 / 16.0),
	"black": Color(0.022, 0.023, 0.027, 0.5 / 16.0),
	"rubber": Color(0.030, 0.031, 0.036, 5.5 / 16.0),
	"olive": Color(0.130, 0.185, 0.045, 5.5 / 16.0),
	"blue": Color(0.018, 0.090, 0.420, 5.5 / 16.0),
	"orange": Color(0.780, 0.190, 0.012, 0.5 / 16.0),
	"white": Color(0.700, 0.700, 0.670, 0.5 / 16.0),
}


func ink(title: String) -> void:
	paint = INK[title]


## A skin over rings of equal length. `crisp` keeps every face flat.
func skin(rings: Array[PackedVector3Array], crisp := false, ends := true) -> void:
	if not crisp:
		loft(rings, ends)
		return
	var n := rings[0].size()
	var last := rings.size() - 1
	var centers: Array[Vector3] = []
	for ring_points in rings:
		var sum := Vector3.ZERO
		for p in ring_points:
			sum += p
		centers.append(sum / n)
	for r in last:
		var middle := (centers[r] + centers[r + 1]) * 0.5
		for i in n:
			var j := (i + 1) % n
			var a := rings[r][i]
			var b := rings[r + 1][i]
			var c := rings[r + 1][j]
			var d := rings[r][j]
			var out := (c - a).cross(d - b).normalized()
			if out.dot((a + b + c + d) * 0.25 - middle) < 0.0:
				out = -out
			quad(a, b, c, d, out)
	if ends:
		for r: int in [0, last]:
			var away := (centers[r] - centers[1 if r == 0 else last - 1]).normalized()
			for i in n:
				tri(centers[r], rings[r][i], rings[r][(i + 1) % n], away, away, away)


## A bar along a line in the X-Y plane. Each stop is [x, y, half height, half width] and an
## optional offset in Z. `square` runs from 2 (an ellipse) up to about 6 (a rounded box).
func bar(line: Array, sides := 16, square := 2.0, crisp := false, ends := true) -> void:
	var rings: Array[PackedVector3Array] = []
	for i in line.size():
		var here := Vector2(line[i][0], line[i][1])
		var back := Vector2(line[maxi(i - 1, 0)][0], line[maxi(i - 1, 0)][1])
		var next := Vector2(line[mini(i + 1, line.size() - 1)][0], line[mini(i + 1, line.size() - 1)][1])
		var along := (next - back).normalized()
		var up := Vector3(-along.y, along.x, 0.0)
		var made := PackedVector3Array()
		var side := float(line[i][4]) if line[i].size() > 4 else 0.0
		for s in sides:
			var turn := TAU * (s + 0.5) / sides
			var c := cos(turn)
			var z := sin(turn)
			var far := pow(pow(absf(c), square) + pow(absf(z), square), -1.0 / square)
			made.append(Vector3(here.x, here.y, side) + up * c * far * float(line[i][2]) + Vector3(0.0, 0.0, z * far * float(line[i][3])))
		rings.append(made)
	skin(rings, crisp, ends)


## The same stops with extra ones between them on a smooth curve.
static func eased(line: Array, steps := 4) -> Array:
	var made := []
	for i in line.size() - 1:
		for s in steps:
			var stop := []
			for k in line[i].size():
				stop.append(cubic_interpolate(line[i][k], line[i + 1][k], line[maxi(i - 1, 0)][k], line[mini(i + 2, line.size() - 1)][k], float(s) / steps))
			made.append(stop)
	made.append(line[-1])
	return made


## A handle wound with cord or tape: a bar with a ridge for every turn.
func wound(line: Array, pitch: float, ridge: float, sides := 16) -> void:
	var from := float(line[0][0])
	var to := float(line[-1][0])
	var turns := maxi(2, roundi((to - from) / pitch))
	var made := []
	var at := 0
	for i in turns:
		for part: Array in [[0.0, 0.0], [0.22, 1.0], [0.72, 1.0], [0.94, 0.0]]:
			var x := lerpf(from, to, (i + float(part[0])) / turns)
			while at < line.size() - 2 and float(line[at + 1][0]) < x:
				at += 1
			var t := (x - float(line[at][0])) / (float(line[at + 1][0]) - float(line[at][0]))
			var more := ridge * float(part[1])
			made.append([x, lerpf(line[at][1], line[at + 1][1], t), lerpf(line[at][2], line[at + 1][2], t) + more, lerpf(line[at][3], line[at + 1][3], t) + more])
	bar(made, sides)


## A flat-faced skin made of matching half sections, mirrored to both sides. Each row runs from
## the spine to the edge with Z above zero between them. `inks` colours either the strips
## between points or, with `by_row`, the strips between rows.
func shell(rows: Array[PackedVector3Array], inks: Array, by_row := false) -> void:
	var facing := 0.0
	var faces := []
	for r in rows.size() - 1:
		var center := Vector3.ZERO
		for p in rows[r]:
			center += p / rows[r].size()
		center.z = 0.0
		for i in rows[r].size() - 1:
			var a := rows[r][i]
			var b := rows[r + 1][i]
			var c := rows[r + 1][i + 1]
			var d := rows[r][i + 1]
			var out := (c - a).cross(d - b)
			facing += out.dot((a + b + c + d) * 0.25 - center)
			faces.append([a, b, c, d, out.normalized(), inks[r if by_row else i]])
	for face: Array in faces:
		paint = face[5]
		var out: Vector3 = face[4] * signf(facing)
		quad(face[0], face[1], face[2], face[3], out)
		quad(_over(face[0]), _over(face[1]), _over(face[2]), _over(face[3]), _over(out))
	for r: int in [0, rows.size() - 1]:
		var away := (rows[r][0] - rows[1 if r == 0 else r - 1][0]).normalized()
		paint = inks[0] if not by_row or r == 0 else inks[-1]
		for i in rows[r].size() - 1:
			quad(rows[r][i], rows[r][i + 1], _over(rows[r][i + 1]), _over(rows[r][i]), away)


static func _over(at: Vector3) -> Vector3:
	return Vector3(at.x, at.y, -at.z)


## A ground blade. Each stop is [x, spine, groove top, groove foot, bevel, edge, half thickness,
## groove depth], all heights in Y.
func blade(stops: Array, flat: Color, groove: Color, edge: Color) -> void:
	var rows: Array[PackedVector3Array] = []
	for s: Array in stops:
		var half := float(s[6])
		rows.append(PackedVector3Array([
			Vector3(s[0], s[1], 0.0), Vector3(s[0], s[1], half * 0.75), Vector3(s[0], lerpf(s[1], s[2], 0.35), half),
			Vector3(s[0], s[2], half), Vector3(s[0], (float(s[2]) + float(s[3])) * 0.5, half - float(s[7])), Vector3(s[0], s[3], half),
			Vector3(s[0], s[4], half), Vector3(s[0], s[5], 0.0)]))
	shell(rows, [flat, flat, flat, groove, groove, flat, edge])


## An axe head across the handle. Each stop is [y, back, front, half thickness, bow], and the
## bow pushes the middle of the row further from the handle.
func axe(stops: Array, inks: Array) -> void:
	var rows: Array[PackedVector3Array] = []
	for s: Array in stops:
		var half := float(s[3])
		var cut := minf(0.0022, half * 0.7)
		var line := [[0.0, 0.0], [0.0, half - cut], [cut, half]]
		var wide := float(s[2]) - float(s[1])
		for i in range(1, 8):
			line.append([wide * i / 8.0, half])
		line.append_array([[wide - cut, half], [wide, half - cut], [wide, 0.0]])
		var row := PackedVector3Array()
		for p: Array in line:
			var u := 2.0 * float(p[0]) / maxf(wide, 1e-5) - 1.0
			row.append(Vector3(float(s[1]) + float(p[0]), float(s[0]) + float(s[4]) * (1.0 - u * u), p[1]))
		rows.append(row)
	shell(rows, inks, true)


## A rivet or pin through the handle, showing on both sides.
func rivet(x: float, y: float, half: float, radius: float) -> void:
	var before := place
	place = before * Transform3D(Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT), Vector3(x, y, 0.0))
	lathe([Vector2(-half, 0.0), Vector2(-half, radius * 0.75), Vector2(-half + 0.0008, radius), Vector2(half - 0.0008, radius), Vector2(half, radius * 0.75), Vector2(half, 0.0)], 14)
	place = before
