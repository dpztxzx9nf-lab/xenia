extends RefCounted

## Builds solid parts in code for the shared weapon material: bevelled boxes, turned
## pieces, cut plates and lofted grips. Everything ends up in one mesh.
##
## `paint` is the vertex colour the weapon shader reads: the finish in rgb and the kind of
## surface in alpha. `place` is applied to whatever is added next.

const COAT := Color(0.161, 0.165, 0.180, 1.5 / 16.0)
const SLATE := Color(0.255, 0.265, 0.285, 1.5 / 16.0)
const POLYMER := Color(0.149, 0.161, 0.165, 0.5 / 16.0)
const STEEL := Color(0.325, 0.329, 0.341, 2.5 / 16.0)
const STIPPLE := Color(0.160, 0.170, 0.178, 3.5 / 16.0)
const RUBBER := Color(0.137, 0.141, 0.145, 5.5 / 16.0)
const LENS := Color(0.06, 0.13, 0.17, 6.5 / 16.0)
const BRASS := Color(0.725, 0.569, 0.290, 2.5 / 16.0)
const COPPER := Color(0.640, 0.390, 0.250, 2.5 / 16.0)
const DARK := Color(0.030, 0.031, 0.034, 0.5 / 16.0)
const GREEN := Color(0.10, 0.95, 0.30, 0.5 / 16.0)
const LAMP := Color(1.0, 0.97, 0.80, 0.5 / 16.0)
const RED := Color(0.76, 0.10, 0.06, 0.5 / 16.0)

const FACE_WEAR := 0.13
const EDGE_WEAR := 0.40
# Texture repeats per metre on the second UV set, the same as the modelled weapons.
const DETAIL := 8.0

var place := Transform3D.IDENTITY
var paint := COAT

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _wear := PackedVector2Array()
var _detail := PackedVector2Array()


func count() -> int:
	return _points.size()


func commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _wear
	arrays[Mesh.ARRAY_TEX_UV2] = _detail
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## One triangle. The winding is worked out from the normals, so corners can come in any order.
func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, wear := FACE_WEAR) -> void:
	var across := (c - a).cross(b - a)
	if across.length_squared() < 1e-16:
		return
	if across.dot(na + nb + nc) < 0.0:
		var p := b
		b = c
		c = p
		var n := nb
		nb = nc
		nc = n
	var corners: Array[Vector3] = [a, b, c]
	var facing: Array[Vector3] = [na, nb, nc]
	var flat := across.abs()
	for i in 3:
		var at := corners[i]
		_points.append(place * at)
		_normals.append((place.basis * facing[i]).normalized())
		_colors.append(paint)
		# The weapon mask is read here: wear across, soft shading down. The corners sit a hair
		# apart, because some drivers read black where a texture coordinate never changes.
		_wear.append(Vector2(wear + 0.004 * float(i == 1), 0.74 + 0.004 * float(i == 2)))
		var spot := Vector2(at.x, at.y)
		if flat.x > flat.y and flat.x > flat.z:
			spot = Vector2(at.z, at.y)
		elif flat.y > flat.z:
			spot = Vector2(at.x, at.z)
		_detail.append(spot * DETAIL)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, wear := FACE_WEAR) -> void:
	tri(a, b, c, n, n, n, wear)
	tri(a, c, d, n, n, n, wear)


## A box with its edges cut off.
func box(at: Vector3, size: Vector3, cut := 0.0012) -> void:
	var h := size * 0.5
	cut = minf(cut, minf(h.x, minf(h.y, h.z)) * 0.8)
	var inner := h - Vector3.ONE * cut
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for way: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = way
			var corner: Array[Vector3] = []
			for turn: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[axis] = h[axis] * way
				p[u] = inner[u] * turn.x
				p[v] = inner[v] * turn.y
				corner.append(at + p)
			quad(corner[0], corner[1], corner[2], corner[3], n)
			# The bevel between this face and the next one round.
			for side: float in [-1.0, 1.0]:
				var a := Vector3.ZERO
				a[axis] = h[axis] * way
				a[u] = inner[u] * side
				a[v] = inner[v]
				var b := Vector3.ZERO
				b[axis] = inner[axis] * way
				b[u] = h[u] * side
				b[v] = inner[v]
				var down := Vector3.ZERO
				down[v] = -2.0 * inner[v]
				var lean := Vector3.ZERO
				lean[axis] = way
				lean[u] = side
				quad(at + a, at + b, at + b + down, at + a + down, lean.normalized(), EDGE_WEAR)
	for i in 8:
		var s := Vector3(1.0 if i & 1 else -1.0, 1.0 if i & 2 else -1.0, 1.0 if i & 4 else -1.0)
		var n := s.normalized()
		tri(at + Vector3(h.x, inner.y, inner.z) * s, at + Vector3(inner.x, h.y, inner.z) * s, at + Vector3(inner.x, inner.y, h.z) * s, n, n, n, EDGE_WEAR)


## A part turned on a lathe about X. Each point is (x, radius), from back to front. Running
## back at a smaller radius cuts a bore.
func lathe(profile: Array, sides := 24) -> void:
	for i in profile.size() - 1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		var along := b - a
		if along.length_squared() < 1e-12:
			continue
		var lean := Vector2(-along.y, along.x).normalized()
		var wear := EDGE_WEAR if absf(along.x) > 1e-5 and absf(along.y) > 1e-5 and along.length() < 0.007 else FACE_WEAR
		for s in sides:
			var u := Vector3(0.0, cos(TAU * s / sides), sin(TAU * s / sides))
			var v := Vector3(0.0, cos(TAU * (s + 1) / sides), sin(TAU * (s + 1) / sides))
			var nu := u * lean.y + Vector3.RIGHT * lean.x
			var nv := v * lean.y + Vector3.RIGHT * lean.x
			var a0 := Vector3.RIGHT * a.x + u * a.y
			var a1 := Vector3.RIGHT * a.x + v * a.y
			var b0 := Vector3.RIGHT * b.x + u * b.y
			var b1 := Vector3.RIGHT * b.x + v * b.y
			tri(a0, b0, b1, nu, nu, nv, wear)
			tri(a0, b1, a1, nu, nv, nv, wear)


## A plate cut to an outline in X and Y, with bevelled faces. `half` is half its thickness.
func plate(outline: PackedVector2Array, half: float, cut := 0.0015, middle := 0.0) -> void:
	var n := outline.size()
	if Geometry2D.is_polygon_clockwise(outline):
		outline = outline.duplicate()
		outline.reverse()
	var out := PackedVector2Array()  # the outward direction of each edge
	for i in n:
		var edge := (outline[(i + 1) % n] - outline[i]).normalized()
		out.append(Vector2(edge.y, -edge.x))
	var inset := PackedVector2Array()
	var round_to := PackedVector2Array()
	for i in n:
		var before := out[(i + n - 1) % n]
		var mid := (before + out[i]).normalized()
		inset.append(outline[i] - mid * cut / maxf(0.35, mid.dot(out[i])))
		round_to.append(mid if before.dot(out[i]) > 0.75 else Vector2.ZERO)
	var faces := Geometry2D.triangulate_polygon(inset)
	for way: float in [-1.0, 1.0]:
		var top := Vector3(0.0, 0.0, middle + half * way)
		var low := Vector3(0.0, 0.0, middle + (half - cut) * way)
		var up := Vector3(0.0, 0.0, way)
		for i in range(0, faces.size(), 3):
			tri(_flat(inset[faces[i]]) + top, _flat(inset[faces[i + 1]]) + top, _flat(inset[faces[i + 2]]) + top, up, up, up)
		for i in n:
			var j := (i + 1) % n
			var lean := (_flat(out[i]) + up).normalized()
			quad(_flat(inset[i]) + top, _flat(inset[j]) + top, _flat(outline[j]) + low, _flat(outline[i]) + low, lean, EDGE_WEAR)
	var deep := Vector3(0.0, 0.0, half - cut)
	var center := Vector3(0.0, 0.0, middle)
	for i in n:
		var j := (i + 1) % n
		var ni := _flat(round_to[i] if round_to[i] != Vector2.ZERO else out[i])
		var nj := _flat(round_to[j] if round_to[j] != Vector2.ZERO else out[i])
		var a := _flat(outline[i]) + center
		var b := _flat(outline[j]) + center
		tri(a - deep, b - deep, b + deep, ni, nj, nj)
		tri(a - deep, b + deep, a + deep, ni, nj, ni)


func _flat(at: Vector2) -> Vector3:
	return Vector3(at.x, at.y, 0.0)


## A skin stretched over rings that all have the same number of points.
func loft(rings: Array[PackedVector3Array], ends := true) -> void:
	var n := rings[0].size()
	var last := rings.size() - 1
	var centers: Array[Vector3] = []
	for ring in rings:
		var sum := Vector3.ZERO
		for p in ring:
			sum += p
		centers.append(sum / n)
	var normals: Array[PackedVector3Array] = []
	for r in rings.size():
		var line := PackedVector3Array()
		for i in n:
			var round_way := rings[r][(i + 1) % n] - rings[r][(i + n - 1) % n]
			var long_way := rings[mini(r + 1, last)][i] - rings[maxi(r - 1, 0)][i]
			var normal := round_way.cross(long_way).normalized()
			line.append(normal if normal.dot(rings[r][i] - centers[r]) >= 0.0 else -normal)
		normals.append(line)
	for r in last:
		for i in n:
			var j := (i + 1) % n
			tri(rings[r][i], rings[r + 1][i], rings[r + 1][j], normals[r][i], normals[r + 1][i], normals[r + 1][j])
			tri(rings[r][i], rings[r + 1][j], rings[r][j], normals[r][i], normals[r + 1][j], normals[r][j])
	if not ends:
		return
	for r: int in [0, last]:
		var away := (centers[r] - centers[1 if r == 0 else last - 1]).normalized()
		for i in n:
			tri(centers[r], rings[r][i], rings[r][(i + 1) % n], away, away, away)


## A level ring for `loft`: a rectangle with rounded corners, `from` to `to` along X.
static func ring(y: float, from: float, to: float, half: float, corner: float, steps := 4) -> PackedVector3Array:
	var made := PackedVector3Array()
	var mid := (from + to) * 0.5
	var long := (to - from) * 0.5
	corner = minf(corner, minf(long, half) * 0.98)
	for quarter in 4:
		var side := Vector2(1.0 if quarter in [0, 3] else -1.0, 1.0 if quarter < 2 else -1.0)
		for s in steps + 1:
			var turn := (quarter + float(s) / steps) * PI * 0.5
			made.append(Vector3(mid + side.x * (long - corner) + cos(turn) * corner, y, side.y * (half - corner) + sin(turn) * corner))
	return made


## A socket-head screw standing on a surface, facing `out`.
func screw(at: Vector3, out: Vector3, radius := 0.0026) -> void:
	var before := place
	var ink := paint
	var side := Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT
	var z := out.cross(side).normalized()
	place = before * Transform3D(Basis(out, z.cross(out), z), at)
	paint = STEEL
	lathe([Vector2(-0.001, radius), Vector2(0.0010, radius), Vector2(0.0016, radius * 0.8), Vector2(0.0016, radius * 0.5), Vector2(0.0004, radius * 0.5)], 12)
	paint = DARK
	lathe([Vector2(0.0004, radius * 0.5), Vector2(0.0004, 0.0)], 6)
	paint = ink
	place = before


## A slotted accessory rail, with the tops of its teeth at `top`.
func rail(from: float, to: float, top: float, deep := 0.006) -> void:
	box(Vector3((from + to) * 0.5, top - 0.0030 - (deep - 0.003) * 0.5, 0.0), Vector3(to - from, deep - 0.003, 0.0165), 0.0006)
	var teeth := maxi(2, roundi((to - from) / 0.0100))
	var pitch := (to - from) / teeth
	for i in teeth:
		box(Vector3(from + pitch * (i + 0.5), top - 0.0017, 0.0), Vector3(pitch * 0.55, 0.0034, 0.0212), 0.0009)
