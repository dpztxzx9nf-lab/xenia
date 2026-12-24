extends "res://scripts/map_kit.gd"
## The map kit, plus the smooth shapes a vehicle needs: rounded panels, bent pipes and wheels.


func _init() -> void:
	ground_shade = false


## A rounded outline around a point. A power of 2 is an ellipse; higher is closer to a box.
static func outline(at: Vector3, across: Vector3, up: Vector3, half: Vector2, power := 4.0, sides := 24) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for i in sides:
		var turn := TAU * i / sides
		var x := signf(cos(turn)) * pow(absf(cos(turn)), 2.0 / power)
		var y := signf(sin(turn)) * pow(absf(sin(turn)), 2.0 / power)
		ring.append(at + across * (x * half.x) + up * (y * half.y))
	return ring


## Joins matching outlines into one smooth skin. Looped skins close back on the first outline.
func loft(rows: Array[PackedVector3Array], color: Color, capped := true, looped := false) -> void:
	var sides := rows[0].size()
	var last := rows.size() if looped else rows.size() - 1
	var normals: Array[PackedVector3Array] = []
	for row in rows:
		var blank := PackedVector3Array()
		blank.resize(sides)
		normals.append(blank)
	var outward := 0.0
	for j in last:
		var k := (j + 1) % rows.size()
		var middle := _middle(rows[j])
		for i in sides:
			var n := (i + 1) % sides
			var face := (rows[k][n] - rows[j][i]).cross(rows[k][i] - rows[j][n])
			outward += face.dot(rows[j][i] - middle)
			for spot: Array in [[j, i], [j, n], [k, i], [k, n]]:
				normals[spot[0]][spot[1]] += face
	var way := 1.0 if outward >= 0.0 else -1.0
	for j in last:
		var k := (j + 1) % rows.size()
		for i in sides:
			var n := (i + 1) % sides
			_smooth([rows[j][i], rows[j][n], rows[k][n]], [normals[j][i], normals[j][n], normals[k][n]], way, color)
			_smooth([rows[j][i], rows[k][n], rows[k][i]], [normals[j][i], normals[k][n], normals[k][i]], way, color)
	if capped and not looped:
		for end: Array in [[rows[0], rows[1]], [rows[-1], rows[-2]]]:
			var middle := _middle(end[0])
			var facing := (middle - _middle(end[1])).normalized()
			for i in sides:
				_tri(middle, end[0][i], end[0][(i + 1) % sides], facing, color)


## A rounded block along an axis. Each stop is [distance, half width, half height, rise].
func shell(at: Transform3D, stops: Array, color: Color, power := 4.0, sides := 24) -> void:
	var rows: Array[PackedVector3Array] = []
	for stop: Array in stops:
		var rise: float = stop[3] if stop.size() > 3 else 0.0
		rows.append(outline(at * Vector3(0, rise, stop[0]), at.basis.x, at.basis.y, Vector2(stop[1], stop[2]), power, sides))
	loft(rows, color)


## A pipe through a list of points, with rounded bends.
func pipe(points: Array[Vector3], radius: float, color: Color, looped := false, sides := 10) -> void:
	var path := _bend(points, radius * 2.6, looped)
	var rows: Array[PackedVector3Array] = []
	var side := Vector3.ZERO
	for i in path.size():
		var before := path[posmod(i - 1, path.size())] if looped or i > 0 else path[i]
		var after := path[(i + 1) % path.size()] if looped or i < path.size() - 1 else path[i]
		var along := (after - before).normalized()
		# Carry the same side along the pipe, so it never twists.
		side = side.slide(along) if side != Vector3.ZERO else along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP)
		side = side.normalized()
		rows.append(outline(path[i], side, along.cross(side), Vector2.ONE * radius, 2.0, sides))
	loft(rows, color, true, looped)


## A shape turned around the X axis. The profile lists [x, radius] from one side to the other.
func turned(at: Vector3, profile: Array, color: Color, sides := 24) -> void:
	var rows: Array[PackedVector3Array] = []
	for stop: Array in profile:
		rows.append(outline(at + Vector3(stop[0], 0, 0), Vector3.UP, Vector3.BACK, Vector2.ONE * stop[1], 2.0, sides))
	loft(rows, color)


func disc(at: Vector3, facing: Vector3, radius: float, color: Color, sides := 24) -> void:
	var u := facing.cross(Vector3.RIGHT if absf(facing.x) < 0.8 else Vector3.UP).normalized()
	var ring := outline(at, u, facing.cross(u), Vector2.ONE * radius, 2.0, sides)
	for i in sides:
		_tri(at, ring[i], ring[(i + 1) % sides], facing, color)


## Turns everything drawn so far into one mesh.
func single(root: Node3D, material: Material, title: String) -> MeshInstance3D:
	var made: MeshInstance3D = commit(root, material).values()[0]
	made.name = title
	return made


## The same, for a mesh that several places share.
func mesh() -> Mesh:
	var holder := Node3D.new()
	var made := single(holder, null, "Part").mesh
	holder.free()
	return made


func _smooth(at: Array[Vector3], normals: Array[Vector3], way: float, color: Color) -> void:
	var face := (at[1] - at[0]).cross(at[2] - at[0])
	if face.length_squared() < 1e-14:
		return
	var order := [0, 2, 1] if face.dot(normals[0] + normals[1] + normals[2]) * way > 0.0 else [0, 1, 2]
	for i: int in order:
		_point(at[i], (normals[i] * way).normalized(), color)


static func _middle(ring: PackedVector3Array) -> Vector3:
	var sum := Vector3.ZERO
	for p in ring:
		sum += p
	return sum / ring.size()


static func _bend(points: Array[Vector3], reach: float, looped: bool) -> PackedVector3Array:
	var path := PackedVector3Array()
	for i in points.size():
		if not looped and (i == 0 or i == points.size() - 1):
			path.append(points[i])
			continue
		var corner := points[i]
		var back := points[posmod(i - 1, points.size())] - corner
		var on := points[(i + 1) % points.size()] - corner
		var a := corner + back.limit_length(minf(reach, back.length() * 0.45))
		var b := corner + on.limit_length(minf(reach, on.length() * 0.45))
		for step in 5:
			var t := step / 4.0
			path.append(a.lerp(corner, t).lerp(corner.lerp(b, t), t))
	return path


func is_empty() -> bool:
	return _verts.is_empty()


## Places along a panel from one z to another, closer together round the wheel arches. Each arch is
## Vector3(z, y, radius).
static func stops(from: float, to: float, arches: Array = [], spacing := 0.09) -> Array[float]:
	var list: Array[float] = []
	var pieces := maxi(1, ceili((to - from) / spacing))
	for i in pieces + 1:
		list.append(lerpf(from, to, float(i) / pieces))
	for arch: Vector3 in arches:
		for i in 19:
			var z := arch.x - cos(PI * i / 18.0) * arch.z
			if z > from and z < to:
				list.append(z)
	list.sort()
	var kept: Array[float] = [list[0]]
	for z in list:
		if z - kept[-1] > 0.004:
			kept.append(z)
	return kept


## The lower edge of a panel, lifted over its wheel arches.
static func over_arches(z: float, low: float, arches: Array) -> float:
	for arch: Vector3 in arches:
		var off := absf(z - arch.x)
		if off < arch.z:
			low = maxf(low, arch.y + sqrt(arch.z * arch.z - off * off))
	return low


## A pressed side panel. For every z, low and high give its edges and out(z, y) how far it stands
## from the middle. It has a real thickness, so it can be seen from inside too.
func side(way: float, along: Array[float], low: Callable, high: Callable, out: Callable, thick: float, color: Color) -> void:
	var across: Array[float] = [0.0, 0.03, 0.12, 0.26, 0.40, 0.54, 0.68, 0.80, 0.90, 0.97, 1.0]
	var rows: Array[PackedVector3Array] = []
	for z in along:
		var ring := PackedVector3Array()
		var bottom: float = low.call(z)
		var top: float = high.call(z)
		for t in across:
			var y := lerpf(bottom, top, t)
			ring.append(Vector3(way * float(out.call(z, y)), y, z))
		for k in across.size():
			var y := lerpf(bottom, top, across[-1 - k])
			ring.append(Vector3(way * (float(out.call(z, y)) - thick), y, z))
		rows.append(ring)
	loft(rows, color)


## A panel seen from above, such as a hood or a roof. Each stop is [z, half width, height at the
## edge, crown in the middle, thickness].
func deck(along: Array, color: Color, shift := 0.0) -> void:
	var across: Array[float] = [0.0, 0.02, 0.08, 0.2, 0.35, 0.5, 0.65, 0.8, 0.92, 0.98, 1.0]
	var rows: Array[PackedVector3Array] = []
	for stop: Array in along:
		var ring := PackedVector3Array()
		for k in across.size() * 2:
			var over := k < across.size()
			var t: float = across[k] if over else across[across.size() * 2 - 1 - k]
			var bow := 1.0 - pow(absf(t * 2.0 - 1.0), 2.4)
			ring.append(Vector3(shift + lerpf(-stop[1], stop[1], t), stop[2] + stop[3] * bow - (0.0 if over else stop[4]), stop[0]))
		rows.append(ring)
	loft(rows, color)


## One sheet of glass.
func pane(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	quad(a, b, c, d, (b - a).cross(c - a), Color.WHITE)
