extends RefCounted
## What the crew of the Hester Ann has made of the quay at Gull Cove: fish boxes across the stones
## before the way down to the float, a sail over their beds, a table, and pots to mend. Their backs are
## to the sea. poi_kit_cove.gd puts it up, so it is solid on the world's server too. `b` stands at the
## edge of the quay, with +z to the village.

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Props := preload("res://scripts/world_gen/poi/poi_props.gd")
const Tier := PoiBuilder.Tier

const SAIL := Color("b9a482")
const RUST := Color("8f4a35")
const WOOD := Color("6f6252")
const PALE := Color("a2937a")
const BOXES: Array[Color] = [Color("5b7f93"), Color("a8643f"), Color("c4c3b6"), Color("6b8791")]

const WALL := 6.3


static func furnish(b: PoiBuilder) -> void:
	b.group(&"CrewWall")
	b.use(Tier.SHELL)
	_wall(b, Vector3(-9.3, 0, WALL), Vector3(4.9, 0, WALL))
	_wall(b, Vector3(-9.3, 0, 0.5), Vector3(-9.3, 0, WALL - 0.35))
	_wall(b, Vector3(4.6, 0, 0.3), Vector3(4.6, 0, 3.1))
	# Boat hooks and oars, out towards whoever comes, and a net over the boxes.
	for k in 7:
		var x := -7.9 + k * 1.75
		b.bar(Vector3(x, 0.15, WALL - 0.1), Vector3(x + 0.2 * (k % 3 - 1), 1.15, WALL + 1.15), 0.05, 0.05, WOOD.lightened(0.08 * (k % 2)))
		b.bar(Vector3(x + 0.2 * (k % 3 - 1), 1.15, WALL + 1.15), Vector3(x + 0.2 * (k % 3 - 1), 1.2, WALL + 1.36), 0.03, 0.03, P.STEEL_DARK)
	b.group(&"CrewCamp")
	_sail(b)
	# The table, where things are put down: a hatch on four fish boxes.
	b.solid_box(Vector3(2.6, 0.42, 2.6), Vector3(2.0, 0.84, 0.8))
	for k in 4:
		b.box(Vector3(2.6, 0.81, 2.3 + k * 0.2), Vector3(2.06, 0.05, 0.19), PALE.darkened(0.07 * (k % 2)))
	for x: float in [1.95, 3.25]:
		for n in 2:
			_box(b, Vector3(x, n * 0.39, 2.6), 0.0, BOXES[(n + (1 if x > 2.0 else 0)) % 4], Vector3(0.6, 0.38, 0.7))
	# A bench along the wall.
	b.solid_box(Vector3(4.05, 0.22, 1.3), Vector3(0.42, 0.44, 1.6))
	b.box(Vector3(4.05, 0.43, 1.3), Vector3(0.42, 0.06, 1.6), PALE)
	for z: float in [0.7, 1.9]:
		b.box(Vector3(4.05, 0.2, z), Vector3(0.36, 0.4, 0.07), WOOD)
	Props.lobster_pots(b, -1.2, 5.3, 0.0, 0.0)
	# The board, for whoever comes along the quay. What is on it changes, see table_goods.gd.
	b.box(Vector3(3.6, 1.55, WALL + 0.42), Vector3(1.62, 1.02, 0.05), Color("2f3b40"))
	for side: float in [-1.0, 1.0]:
		b.box(Vector3(3.6, 1.55 + side * 0.53, WALL + 0.43), Vector3(1.76, 0.07, 0.08), PALE)
		b.box(Vector3(3.6 + side * 0.845, 1.55, WALL + 0.43), Vector3(0.07, 1.0, 0.08), PALE)
		b.box(Vector3(3.6 + side * 0.7, 1.0, WALL + 0.37), Vector3(0.08, 2.0, 0.07), WOOD)


## Fish boxes three high from here to there, with planks along the top. Solid to the chest.
static func _wall(b: PoiBuilder, from: Vector3, to: Vector3) -> void:
	var way := to - from
	var long := way.length()
	var turn := atan2(-way.z, way.x)
	var mid := (from + to) * 0.5
	b.solid_box(mid + Vector3.UP * 0.6, Vector3(long, 1.2, 0.6), Basis(Vector3.UP, turn))
	var count := maxi(roundi(long / 0.94), 1)
	for k in count:
		for n in 3:
			var at := from + way * ((k + 0.5) / count) + Vector3.UP * n * 0.37
			_box(b, at, turn + 0.03 * ((k * 5 + n * 3) % 3 - 1), BOXES[(k * 3 + n * 2 + k / 3) % 4], Vector3(long / count * 0.96, 0.36, 0.58))
	for k in ceili(long / 3.0):
		var part := minf(3.0, long - k * 3.0)
		b.box(from + way.normalized() * (k * 3.0 + part * 0.5) + Vector3.UP * (1.145 + 0.008 * (k % 2)), Vector3(part + 0.1, 0.05, 0.3), PALE.darkened(0.08 * (k % 3)), Basis(Vector3.UP, turn + 0.012 * (k % 3 - 1)))


static func _box(b: PoiBuilder, foot: Vector3, turn: float, tint: Color, size: Vector3) -> void:
	var basis := Basis(Vector3.UP, turn)
	b.box(foot + Vector3.UP * size.y * 0.46, Vector3(size.x * 0.96, size.y * 0.9, size.z * 0.95), tint, basis)
	b.box(foot + Vector3.UP * size.y * 0.93, Vector3(size.x, size.y * 0.13, size.z), tint.darkened(0.16), basis)
	b.box(foot + Vector3.UP * size.y * 0.55, Vector3(size.x * 0.34, size.y * 0.16, size.z * 1.004), tint.darkened(0.5), basis)


## An old sail on spars, low towards the sea and open to the yard.
static func _sail(b: PoiBuilder) -> void:
	var left := -8.9
	var right := -2.5
	var back := Vector2(0.45, 1.15)  # z and height.
	var front := Vector2(3.95, 2.4)
	for x: float in [left, (left + right) * 0.5, right]:
		b.pipe(Vector3(x, 0, front.x), Vector3(x, front.y + 0.08, front.x), 0.05, WOOD)
		b.solid_box(Vector3(x, 1.1, front.x), Vector3(0.1, 2.2, 0.1))
		b.pipe(Vector3(x, 0, back.x), Vector3(x, back.y, back.x), 0.045, WOOD)
	b.pipe(Vector3(left - 0.2, front.y, front.x), Vector3(right + 0.2, front.y, front.x), 0.045, WOOD)
	b.pipe(Vector3(left - 0.2, back.y, back.x), Vector3(right + 0.2, back.y, back.x), 0.045, WOOD)
	var across := 8
	var deep := 5
	var at := func(i: int, j: int) -> Vector3:
		var u := float(i) / across
		var v := float(j) / deep
		var sag := 0.16 * sin(v * PI) * (0.4 + 0.6 * absf(sin(u * TAU)))
		return Vector3(lerpf(left, right, u), lerpf(back.y, front.y, v) + 0.06 - sag, lerpf(back.x, front.x + 0.12, v))
	for i in across:
		for j in deep:
			var spots: Array[Vector3] = [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
			var mid := (spots[0] + spots[2]) * 0.5
			var tint := RUST if i == 2 and j > 0 else SAIL.darkened(0.05 * ((i * 3 + j) % 3))
			b.face(spots, mid + Vector3.DOWN, tint)
			b.face(spots, mid + Vector3.UP, tint.darkened(0.25))
	# The rest of it hangs down at the back and keeps the wind off.
	for i in across:
		var a: Vector3 = at.call(i, 0)
		var c: Vector3 = at.call(i + 1, 0)
		var fall: Array[Vector3] = [Vector3(a.x, 0.02, a.z - 0.12 - 0.06 * (i % 2)), Vector3(c.x, 0.02, c.z - 0.12 - 0.06 * ((i + 1) % 2)), c, a]
		var mid := (fall[0] + fall[2]) * 0.5
		b.face(fall, mid + Vector3(0, 0, 1), SAIL.darkened(0.1))
		b.face(fall, mid + Vector3(0, 0, -1), SAIL.darkened(0.28))
	b.solid_box(Vector3((left + right) * 0.5, 0.55, back.x - 0.06), Vector3(right - left, 1.1, 0.12))
