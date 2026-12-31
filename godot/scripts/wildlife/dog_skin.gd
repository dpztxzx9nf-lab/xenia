extends RefCounted
## Draws the skin of a dog for dog_body.gd: rounded lofts over rows of rings, leaves of skin for
## the ears, balls and paws, all in one indexed surface with four bones to a point.

var shag := 0.0  # How rough the fur stands, as a share of a ring.

var _spots := PackedVector3Array()
var _normals := PackedVector3Array()
var _tints := PackedColorArray()
var _bones := PackedInt32Array()
var _weights := PackedFloat32Array()
var _faces := PackedInt32Array()


func commit() -> ArrayMesh:
	return of(arrays())


static func of(rows: Array) -> ArrayMesh:
	var made := ArrayMesh.new()
	made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rows)
	return made


## What it is made of, for a thread, which must not make a mesh itself.
func arrays() -> Array:
	var rows := []
	rows.resize(Mesh.ARRAY_MAX)
	rows[Mesh.ARRAY_VERTEX] = _spots
	rows[Mesh.ARRAY_NORMAL] = _normals
	rows[Mesh.ARRAY_COLOR] = _tints
	rows[Mesh.ARRAY_BONES] = _bones
	rows[Mesh.ARRAY_WEIGHTS] = _weights
	rows[Mesh.ARRAY_INDEX] = _faces
	return rows


## Round the rings, one after the other, with `between` more rings in every gap so that the back
## curves instead of bending. `tint` is asked for each point: place, along, how high on the ring.
func loft(rings: Array[Dictionary], sides: int, between: int, tint: Callable) -> void:
	var fine := _smooth(rings, between)
	var first := _spots.size()
	var rows := fine.size()
	var grid := PackedVector3Array()
	var before := Vector3.ZERO
	for i in rows:
		var ring := fine[i]
		var way: Vector3 = ((fine[mini(i + 1, rows - 1)]["at"] as Vector3) - fine[maxi(i - 1, 0)]["at"]).normalized()
		var up: Vector3 = ring["up"]
		if up == Vector3.ZERO:
			up = before if before != Vector3.ZERO else Vector3.UP
		up = (up - way * up.dot(way)).normalized()
		before = up
		var side := up.cross(way).normalized()
		if side.x < 0.0:
			side = -side
		var soft: float = 1.0 - float(ring.get("square", 0.0)) * 0.6
		var rough: float = shag * float(ring.get("shag", 0.0))
		for k in sides:
			var turn := TAU * (k + 0.5) / sides
			var x := cos(turn)
			var y := sin(turn)
			x = signf(x) * pow(absf(x), soft)
			var tall := signf(y) * pow(absf(y), soft)
			x *= 1.0 - float(ring["egg"]) * y
			var out := 1.0
			if rough > 0.0:
				out += rough * (0.55 if (i + k) % 2 == 0 else -0.35)
			grid.append((ring["at"] as Vector3) + (side * x * float(ring["wide"]) + up * tall * float(ring["high"])) * out)
	for i in rows:
		var ring := fine[i]
		for k in sides:
			var at := grid[i * sides + k]
			var round_it := grid[i * sides + (k + 1) % sides] - grid[i * sides + (k + sides - 1) % sides]
			var along := grid[mini(i + 1, rows - 1) * sides + k] - grid[maxi(i - 1, 0) * sides + k]
			var normal := round_it.cross(along).normalized()
			if normal.dot(at - ring["at"]) < 0.0:
				normal = -normal
			_point(at, normal, tint.call(at, float(i) / (rows - 1), sin(TAU * (k + 0.5) / sides)), ring)
	for i in rows - 1:
		for k in sides:
			var a := first + i * sides + k
			var b := first + i * sides + (k + 1) % sides
			_face(a, a + sides, b + sides)
			_face(a, b + sides, b)
	for end: int in [0, rows - 1]:
		var ring := fine[end]
		var out: Vector3 = ((ring["at"] as Vector3) - fine[1 if end == 0 else rows - 2]["at"]).normalized()
		var tip: Vector3 = ring["at"] + out * minf(ring["wide"], ring["high"]) * 0.35
		_point(tip, out, tint.call(tip, 0.0 if end == 0 else 1.0, 0.0), ring)
		var middle := _spots.size() - 1
		for k in sides:
			_face(middle, first + end * sides + k, first + end * sides + (k + 1) % sides)


## Catmull and Rom's curve through every measure of the rings.
static func _smooth(rings: Array[Dictionary], between: int) -> Array[Dictionary]:
	if between <= 0:
		return rings
	var fine: Array[Dictionary] = []
	for i in rings.size() - 1:
		var b := rings[i]
		var c := rings[i + 1]
		var a := rings[maxi(i - 1, 0)]
		var d := rings[mini(i + 2, rings.size() - 1)]
		for step in between + 1:
			var part := float(step) / (between + 1)
			if step == 0:
				fine.append(b)
				continue
			var ring := b.duplicate()
			ring["at"] = (b["at"] as Vector3).cubic_interpolate(c["at"], a["at"], d["at"], part)
			for key: String in ["wide", "high"]:
				ring[key] = maxf(0.0005, cubic_interpolate(b[key], c[key], a[key], d[key], part))
			ring["egg"] = lerpf(b["egg"], c["egg"], part)
			if b.has("square"):
				ring["square"] = lerpf(b["square"], c["square"], part)
			if b.has("shag") and c.has("shag"):
				ring["shag"] = lerpf(b["shag"], c["shag"], part)
			_blend(ring, b, c, part)
			fine.append(ring)
	fine.append(rings[-1])
	return fine


## The two bones between two rings, whichever carry the most.
static func _blend(ring: Dictionary, b: Dictionary, c: Dictionary, part: float) -> void:
	var loads: Dictionary[int, float] = {}
	for row: Array in [[b, 1.0 - part], [c, part]]:
		var share: float = row[0].get("share", 0.0)
		var bone: int = row[0]["bone"]
		var other: int = row[0].get("other", bone)
		loads[bone] = float(loads.get(bone, 0.0)) + (1.0 - share) * row[1]
		loads[other] = float(loads.get(other, 0.0)) + share * row[1]
	var order: Array = loads.keys()
	order.sort_custom(func(one: int, two: int) -> bool: return loads[one] > loads[two])
	ring["bone"] = order[0]
	ring["other"] = order[1] if order.size() > 1 else order[0]
	var sum: float = loads[order[0]] + (loads[order[1]] if order.size() > 1 else 0.0)
	ring["share"] = (loads[order[1]] / sum) if order.size() > 1 and sum > 0.0 else 0.0


func _point(at: Vector3, normal: Vector3, tint: Color, ring: Dictionary) -> void:
	_spots.append(at)
	_normals.append(normal)
	_tints.append(tint)
	var share: float = ring.get("share", 0.0)
	_bones.append_array([int(ring["bone"]), int(ring.get("other", ring["bone"])), 0, 0])
	_weights.append_array([1.0 - share, share, 0.0, 0.0])


## Whichever way round the corners come, the face looks the way its normals do.
func _face(a: int, b: int, c: int) -> void:
	var turns := (_spots[b] - _spots[a]).cross(_spots[c] - _spots[a])
	if turns.dot(_normals[a] + _normals[b] + _normals[c]) > 0.0:
		_faces.append_array([a, c, b])
	else:
		_faces.append_array([a, b, c])


## A round thing. With `looks`, its poles lie that way, so that an iris can be drawn round one.
func ball(at: Vector3, size: Vector3, bone: int, tint: Callable, sides := 8, rows := 5, looks := Vector3.FORWARD) -> void:
	var first := _spots.size()
	var ring := {"bone": bone}
	var side := looks.cross(Vector3.UP).normalized()
	var up := side.cross(looks).normalized()
	for i in rows:
		var fall := PI * float(i) / (rows - 1)
		for k in sides:
			var turn := TAU * k / sides
			var way := looks * cos(fall) + (side * cos(turn) + up * sin(turn)) * sin(fall)
			_point(at + way * size, (way / size).normalized(), tint.call(way), ring)
	for i in rows - 1:
		for k in sides:
			var a := first + i * sides + k
			var b := first + i * sides + (k + 1) % sides
			if i > 0:
				_face(a, a + sides, b)
			if i < rows - 2:
				_face(b, a + sides, b + sides)
			elif i == rows - 2:
				_face(a, a + sides, b)


## A thin flap along a path, hollowed on the inside by `cup`.
func leaf(path: Array[Vector3], widths: Array[float], wide: float, across: Vector3, side: float, bone: int, tint: Callable, cup: float) -> void:
	const OVER := 5
	var rows := path.size()
	var ring := {"bone": bone}
	for inner: bool in [false, true]:
		var first := _spots.size()
		var grid := PackedVector3Array()
		var outs := PackedVector3Array()
		for i in rows:
			var way: Vector3 = (path[mini(i + 1, rows - 1)] - path[maxi(i - 1, 0)]).normalized()
			var over := (across - way * across.dot(way)).normalized()
			var out := over.cross(way).normalized()
			# Outside is away from the middle of the head, or up.
			if out.dot(Vector3(side, 0.25, 0.5 if absf(across.x) > 0.6 else 0.0)) < 0.0:
				out = -out
			for k in OVER:
				var u := (float(k) / (OVER - 1) - 0.5) * 2.0
				var bend := (1.0 - u * u) * wide * widths[i] * cup * 2.0
				var thin := (1.0 - u * u) * wide * 0.16 + 0.0008
				grid.append(path[i] + over * u * wide * widths[i] + out * (bend + (-thin if inner else thin)))
				outs.append(out)
		for i in rows:
			for k in OVER:
				var a := grid[i * OVER + mini(k + 1, OVER - 1)] - grid[i * OVER + maxi(k - 1, 0)]
				var b := grid[mini(i + 1, rows - 1) * OVER + k] - grid[maxi(i - 1, 0) * OVER + k]
				var normal := a.cross(b).normalized()
				if (normal.dot(outs[i * OVER + k]) < 0.0) != inner:
					normal = -normal
				_point(grid[i * OVER + k], normal, tint.call(grid[i * OVER + k], float(i) / (rows - 1), inner), ring)
		for i in rows - 1:
			for k in OVER - 1:
				var a := first + i * OVER + k
				_face(a, a + OVER, a + OVER + 1)
				_face(a, a + OVER + 1, a + 1)


## Four toes and what they stand on. `at` is the middle of the foot, on the ground.
func paw(at: Vector3, wide: float, long: float, tall: float, bone: int, tint: Color, pad: Color) -> void:
	const ROUND := 14
	var first := _spots.size()
	var ring := {"bone": bone}
	var levels := [[0.0, 0.88, 0.0], [0.30, 1.0, 0.0], [0.68, 0.86, 0.10], [1.0, 0.50, 0.34]]
	for level: Array in levels:
		for k in ROUND:
			var turn := TAU * k / ROUND
			var x := cos(turn)
			var z := -sin(turn)
			var toe := 1.0
			if z < 0.0:
				toe += 0.10 * (1.0 if k % 2 == 1 else -1.0) * (1.0 - level[2])
			var spot := Vector3(x * wide * level[1] * toe, tall * level[0], z * long * level[1] * toe + level[2] * long * 0.8)
			var normal := Vector3(x / wide, (level[0] - 0.25) * 1.2 / tall, z / long).normalized()
			_point(at + spot, normal, pad if level[0] == 0.0 else (tint.darkened(0.28) if z < 0.0 and k % 2 == 0 and level[0] < 0.7 else tint), ring)
	for i in levels.size() - 1:
		for k in ROUND:
			var a := first + i * ROUND + k
			var b := first + i * ROUND + (k + 1) % ROUND
			_face(a, a + ROUND, b + ROUND)
			_face(a, b + ROUND, b)
	_point(at + Vector3(0, tall * 1.04, long * 0.27), Vector3.UP, tint, ring)
	var top := _spots.size() - 1
	for k in ROUND:
		_face(top, first + 3 * ROUND + k, first + 3 * ROUND + (k + 1) % ROUND)
