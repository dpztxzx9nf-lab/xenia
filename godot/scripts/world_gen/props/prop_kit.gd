extends "res://scripts/map_kit.gd"
## The tools for one prop that people walk right up to: worked edges on small parts as well,
## and the bits that machines and cases share. piece() draws each shape once and hands it out,
## so a prop is one draw however many parts it has. Fronts look along +z.

const Style := preload("res://scripts/world_gen/surfaces/world_style.gd")

const INK := Color("23272C")
const DARK := Color("363B41")
const IRON := Color("6B737B")
const STEEL := Color("98A1A8")
const PALE := Color("D3D5CF")
const RUBBER := Color("29292C")
const SIGNAL := Color("C8402F")
const HAZARD := Color("DDA22C")
const BRASS := Color("C79A45")
const WOOD := Color("A67C4E")
const WOOD_DARK := Color("7A5734")
const OLIVE := Color("65703F")
const OLIVE_DARK := Color("4A5330")
const CLOTH := Color("E8E0CF")

static var _made: Dictionary[StringName, Mesh] = {}
static var _coat: ShaderMaterial


## The shape called `named`, drawn by `draw` the first time it is asked for.
static func piece(named: StringName, draw: Callable, seen := 160.0) -> MeshInstance3D:
	if not _made.has(named):
		var kit = new()
		draw.call(kit)
		var holder := Node3D.new()
		_made[named] = (kit.commit(holder, null)["main"] as MeshInstance3D).mesh
		holder.free()
	if _coat == null:
		_coat = Style.loose(0.7)
	var shown := MeshInstance3D.new()
	shown.name = String(named).to_pascal_case()
	shown.mesh = _made[named]
	shown.material_override = _coat
	shown.visibility_range_end = seen
	return shown


## Turned on a lathe about y: each point is how far out and how high.
func turned(rings: Array[Vector2], tint: Color, at := Vector3.ZERO, turn := Basis.IDENTITY, sides := 14) -> void:
	for k in rings.size() - 1:
		var a := rings[k]
		var b := rings[k + 1]
		if a.is_equal_approx(b):
			continue
		var lean := Vector2(b.y - a.y, a.x - b.x).normalized()
		for i in sides:
			var d0 := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
			var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
			var p := [d0 * a.x + Vector3.UP * a.y, d1 * a.x + Vector3.UP * a.y, d1 * b.x + Vector3.UP * b.y, d0 * b.x + Vector3.UP * b.y]
			var n := [d0 * lean.x + Vector3.UP * lean.y, d1 * lean.x + Vector3.UP * lean.y]
			var order := [[0, 0], [1, 1], [2, 1], [0, 0], [2, 1], [3, 0]]
			var out: Vector3 = n[0] + n[1]
			for t in 2:
				var c: Array = order.slice(t * 3, t * 3 + 3)
				var face: Vector3 = (p[c[1][0]] - p[c[0][0]]).cross(p[c[2][0]] - p[c[0][0]])
				if face.length_squared() < 1e-14:
					continue
				if face.dot(out) > 0.0:
					c.reverse()
				for v: Array in c:
					_point(at + turn * (p[v[0]] as Vector3), turn * (n[v[1]] as Vector3), tint)


## A ring of round bar. Its hole looks along y before `turn`.
func hoop(at: Vector3, radius: float, thick: float, tint: Color, turn := Basis.IDENTITY, sides := 14) -> void:
	var ring: Array[Vector2] = []
	for k in 7:
		ring.append(Vector2(radius + cos(TAU * k / 6.0) * thick, sin(TAU * k / 6.0) * thick))
	turned(ring, tint, at, turn, sides)


## A bar bent through all of these.
func rod(line: Array[Vector3], radius: float, tint: Color, sides := 6) -> void:
	for k in line.size() - 1:
		tube(line[k], line[k + 1], radius, tint, sides)


func bolt(at: Vector3, out := Vector3.BACK, radius := 0.014, tint := STEEL) -> void:
	tube(at, at + out * radius * 0.7, radius, tint, 6)


func bolts(middle: Vector3, across: Vector3, up: Vector3, out := Vector3.BACK, radius := 0.014, tint := STEEL) -> void:
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			bolt(middle + across * x + up * y, out, radius, tint)


## Slats over a dark hole, in a face that looks along `turn`'s z.
func louvres(at: Vector3, face: Vector2, count: int, tint: Color, turn := Basis.IDENTITY) -> void:
	box(at, Vector3(face.x, face.y, 0.006), INK, turn, 0.0)
	for i in count:
		var y := ((i + 0.5) / count - 0.5) * face.y
		box(at + turn * Vector3(0, y, 0.01), Vector3(face.x, face.y / count * 0.62, 0.008), tint, turn * Basis(Vector3.RIGHT, 0.55), 0.0)


## Slanted warning stripes.
func stripes(at: Vector3, face: Vector2, count: int, turn := Basis.IDENTITY) -> void:
	box(at, Vector3(face.x, face.y, 0.006), HAZARD, turn, 0.0)
	var step := face.x / count
	var lean := minf(face.y, step * 0.5)
	for i in count:
		var x := -face.x * 0.5 + step * i
		var ends := [Vector3(x, -face.y * 0.5, 0.0045), Vector3(x + step * 0.5, -face.y * 0.5, 0.0045), Vector3(x + step * 0.5 + lean, face.y * 0.5, 0.0045), Vector3(x + lean, face.y * 0.5, 0.0045)]
		for k in 4:
			ends[k].x = minf(ends[k].x, face.x * 0.5)
			ends[k] = at + turn * ends[k]
		quad(ends[0], ends[1], ends[2], ends[3], turn.z, INK)


## A round dial with its needle.
func gauge(at: Vector3, radius: float, needle := 0.6, turn := Basis.IDENTITY) -> void:
	tube(at, at + turn.z * 0.016, radius, INK, 16)
	tube(at + turn.z * 0.016, at + turn.z * 0.018, radius * 0.82, PALE, 16)
	box(at + turn * Vector3(sin(needle) * radius * 0.3, cos(needle) * radius * 0.3, 0.02), Vector3(radius * 0.12, radius * 0.75, 0.003), SIGNAL, turn * Basis(Vector3.BACK, -needle), 0.0)


## A grip that stands off its face on two feet, `long` along x.
func grip(at: Vector3, long: float, out := 0.045, tint := IRON, turn := Basis.IDENTITY, thick := 0.011) -> void:
	rod([at + turn * Vector3(-long * 0.5, 0, 0), at + turn * Vector3(-long * 0.42, 0, out), at + turn * Vector3(long * 0.42, 0, out), at + turn * Vector3(long * 0.5, 0, 0)], thick, tint)


func hinge(at: Vector3, tall := 0.09, tint := IRON) -> void:
	tube(at - Vector3.UP * tall * 0.5, at + Vector3.UP * tall * 0.5, 0.013, tint, 6)


## A box of boards: each side is laid of planks, held by battens at the corners. It is hollow and
## open on top, and stands on y = 0.
func plank_crate(size: Vector3, rows: int, tint: Color, wall := 0.03) -> void:
	box(Vector3(0, 0.03, 0), Vector3(size.x - 0.02, 0.05, size.z - 0.02), tint.darkened(0.35), Basis.IDENTITY, 0.0)
	var high := size.y / rows
	for row in rows:
		var y := high * (row + 0.5)
		for side: float in [-1.0, 1.0]:
			var shade := 0.05 * ((row * 2 + int(side > 0.0)) % 3)
			worked(Vector3(0, y, side * (size.z - wall) * 0.5), Vector3(size.x - wall * 2.0, high - 0.012, wall), tint.darkened(shade), 0.006)
			worked(Vector3(side * (size.x - wall) * 0.5, y, 0), Vector3(wall, high - 0.012, size.z), tint.darkened(0.12 - shade), 0.006)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			worked(Vector3(x * (size.x * 0.5 - 0.045), size.y * 0.5, z * (size.z * 0.5 + 0.011)), Vector3(0.09, size.y, 0.024), tint.darkened(0.22), 0.006)
			for y: float in [0.5 / rows, 1.0 - 0.5 / rows]:
				bolt(Vector3(x * (size.x * 0.5 - 0.045), size.y * y, z * (size.z * 0.5 + 0.022)), Vector3(0, 0, z), 0.009, IRON)


## The lid that goes with it, middle at the origin.
func plank_lid(size: Vector2, boards: int, tint: Color, thick := 0.028) -> void:
	var deep := size.y / boards
	for i in boards:
		worked(Vector3(0, 0, (i + 0.5) * deep - size.y * 0.5), Vector3(size.x, thick, deep - 0.01), tint.darkened(0.06 * (i % 3)), 0.006)
	for x: float in [-1.0, 1.0]:
		worked(Vector3(x * (size.x * 0.5 - 0.1), thick * 0.9, 0), Vector3(0.09, 0.022, size.y - 0.03), tint.darkened(0.22), 0.005)
