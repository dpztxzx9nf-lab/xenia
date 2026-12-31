extends Node3D
## A freighter that came down: the same aircraft that brings the supply drops, broken behind the wing.
## The front half has dug itself in, the tail lies on its side further back along the furrow, and one
## engine has torn off and smoulders. Its cargo stands in the gap between the two halves.
##
## The nose is at +z. Each piece stands on the ground under it.

const Meshes := preload("res://scripts/world_gen/supply_drops/supply_drop_meshes.gd")
const SignalSmoke := preload("res://scripts/world_gen/supply_drops/signal_smoke.gd")

const CRATES: Array[Vector3] = [Vector3(-1.5, 0, -5.4), Vector3(1.7, 0, -6.6)]
const CRATE_TURNS: Array[float] = [0.5, -0.9]
const FRONT_AT := Vector3(0, 0, 3.4)
const TAIL_AT := Vector3(-1.6, 0, -12.6)
const ENGINE_AT := Vector3(7.6, 0, -1.2)
const SOOT := Color("26272A")
const EARTH := Color("5B4632")
const INSIDE := Color("4B5A4C")
const RIB := Color("8D9A86")
const RED := Color("B5482F")
const SEEN := 420.0
const SCRAPS := 7

var crates: Array[Node3D] = []
var _smoke: SignalSmoke
var _embers: OmniLight3D
var _time := 0.0


## `ground` gives the height of the ground in this node's own space.
func build(ground: Callable, wind: Vector3) -> void:
	name = "CrashWreck"
	var front := _stand(&"wreck_front", _draw_front, FRONT_AT, ground, Basis.from_euler(Vector3(0.09, 0.0, 0.12)))
	_solid(front, Vector3(0, 1.0, 1.6), Vector3(3.6, 3.4, 9.6))
	_solid(front, Vector3(-5.4, 2.55, 0.9), Vector3(8.0, 0.5, 3.0), Basis(Vector3.BACK, 0.0))
	var tail := _stand(&"wreck_tail", _draw_tail, TAIL_AT, ground, Basis.from_euler(Vector3(0.0, 0.7, 0.95)))
	_solid(tail, Vector3(0, 1.0, -1.6), Vector3(2.6, 2.4, 6.4))
	var engine := _stand(&"wreck_engine", _draw_engine, ENGINE_AT, ground, Basis.from_euler(Vector3(0.0, 1.1, 0.0)))
	_solid(engine, Vector3(0, 0.5, 0), Vector3(1.1, 1.0, 3.4))
	for i in SCRAPS:
		var spot := Vector3(3.2 * sin(i * 2.3), 0, -5.2 - i * 1.7)
		if absf(spot.x) < 2.3 and spot.z > -9.0:
			spot.x = 3.1 if spot.x > 0.0 else -3.1
		var turn := Basis.from_euler(Vector3(0.05 * sin(i * 1.7), i * 1.4, 0.07 * cos(i * 2.1)))
		_stand(&"wreck_panel_%d" % (i % 2), _draw_panel.bind(SOOT if i % 2 else Meshes.PLANE.darkened(0.15)), spot, ground, turn * Basis.from_scale(Vector3(0.7 + 0.5 * absf(sin(i * 3.1)), 1.0, 0.8 + 0.5 * absf(cos(i * 1.3)))))
	for i in CRATES.size():
		var crate := Meshes.crate()
		crate.name = "Cargo%d" % i
		crate.position = CRATES[i] + Vector3.UP * float(ground.call(CRATES[i]))
		crate.rotation.y = CRATE_TURNS[i]
		add_child(crate)
		_solid(crate, Vector3(0, Meshes.CRATE_SIZE.y * 0.5, 0), Meshes.CRATE_SIZE)
		crates.append(crate)
	_smoke = SignalSmoke.new()
	_smoke.setup(Color("33353A"), 92.0, 3.2, wind, false)
	_smoke.position = ENGINE_AT + Vector3(0, float(ground.call(ENGINE_AT)) + 0.6, -0.4)
	add_child(_smoke)
	_embers = OmniLight3D.new()
	_embers.light_color = Color("FF7A2E")
	_embers.omni_range = 9.0
	_embers.shadow_enabled = false
	_embers.position = _smoke.position + Vector3(0, 0.7, 1.4)
	add_child(_embers)


func tick(delta: float) -> void:
	_time += delta
	_smoke.tick(delta)
	_embers.visible = WorldStimuli.darkness > 0.2
	_embers.light_energy = 2.2 * WorldStimuli.darkness * (0.85 + 0.1 * sin(_time * 7.0) + 0.05 * sin(_time * 17.0))


func open(part: int) -> void:
	Meshes.open_lid(crates[part])


func _stand(named: StringName, draw: Callable, at: Vector3, ground: Callable, turn: Basis) -> MeshInstance3D:
	var piece := Meshes._shape(named, draw)
	piece.transform = Transform3D(turn, at + Vector3.UP * float(ground.call(at)))
	piece.visibility_range_end = SEEN
	add_child(piece)
	return piece


static func _solid(on: Node3D, at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	body.add_child(shape)
	body.transform = Transform3D(turn, at)
	on.add_child(body)


## Skin round the axis, in panels, open at both ends, with its lining and ribs. `torn` is how far each
## strip of it is ripped back at the end that broke.
static func _barrel(kit: Variant, rings: Array[Vector3], torn: float) -> void:
	const SIDES := 18
	for i in rings.size() - 1:
		for n in SIDES:
			var ripped := torn * (0.25 + 0.75 * absf(sin(n * 2.7 + 1.0))) if i == 0 else 0.0
			var a := _on(rings[i], n, SIDES) - Vector3(0, 0, ripped)
			var b := _on(rings[i], n + 1, SIDES) - Vector3(0, 0, ripped * 0.7)
			var c := _on(rings[i + 1], n + 1, SIDES)
			var d := _on(rings[i + 1], n, SIDES)
			var out := ((a + c) * 0.5 - Vector3(0, rings[i].y, (a.z + c.z) * 0.5)).normalized()
			var tint: Color = Meshes.PLANE.darkened(0.05 * (n % 2))
			if i == 0:
				tint = tint.lerp(SOOT, 0.55 + 0.3 * sin(n * 1.9))
			elif n in [4, 5, 13, 14]:
				tint = RED if i == rings.size() - 2 else tint
			kit.quad(a, b, c, d, out, tint)
			kit.quad(a - out * 0.05, b - out * 0.05, c - out * 0.05, d - out * 0.05, -out, INSIDE.darkened(0.12 * (n % 2)))
	for i in range(1, rings.size() - 1):
		for n in SIDES:
			var a := _on(rings[i] - Vector3(0.09, 0, 0), n, SIDES)
			var b := _on(rings[i] - Vector3(0.09, 0, 0), n + 1, SIDES)
			kit.tube(a, b, 0.05, RIB, 5, -1.0, false)


static func _on(ring: Vector3, n: int, sides: int) -> Vector3:
	var turn := TAU * n / sides
	return Vector3(cos(turn) * ring.x, ring.y + sin(turn) * ring.x, ring.z)


## Its broken end is at -z. The belly is under ground.
static func _draw_front(kit: Variant) -> void:
	kit.ground_shade = false
	var rings: Array[Vector3] = [Vector3(1.75, 0.95, -3.4), Vector3(1.75, 0.95, -1.2), Vector3(1.75, 0.95, 1.4), Vector3(1.75, 0.95, 3.6), Vector3(1.55, 0.95, 5.0), Vector3(1.2, 0.98, 6.0), Vector3(0.5, 1.05, 7.0)]
	_barrel(kit, rings, 1.3)
	kit.tube(Vector3(0, 1.05, 6.98), Vector3(0, 1.0, 7.15), 0.5, SOOT, 14, 0.3)
	kit.box(Vector3(0, 1.85, 5.35), Vector3(1.7, 0.62, 1.2), Meshes.GLASS, Basis(Vector3.RIGHT, 0.5))
	for x: float in [-0.42, 0.0, 0.42]:
		kit.box(Vector3(x, 1.92, 5.44), Vector3(0.06, 0.64, 1.22), Meshes.PLANE_DARK, Basis(Vector3.RIGHT, 0.5), 0.0)
	# The floor of the hold, with its rollers, runs out into the open.
	kit.box(Vector3(0, 0.12, -0.6), Vector3(2.7, 0.1, 7.0), Meshes.CHARCOAL, Basis.IDENTITY, 0.0)
	for i in 9:
		kit.tube(Vector3(-0.9, 0.2, -3.7 + i * 0.7), Vector3(0.9, 0.2, -3.7 + i * 0.7), 0.035, Meshes.STEEL, 6)
	# One wing is still on, and has bent. Of the other there is a stump.
	var wing: Array[Vector3] = [Vector3(-0.4, 2.72, 2.2), Vector3(-9.6, 2.5, 1.5), Vector3(-9.2, 2.5, 0.2), Vector3(-0.4, 2.72, -1.0)]
	Meshes._slab(kit, wing, 0.32, Meshes.PLANE_DARK)
	var tip: Array[Vector3] = [Vector3(-9.5, 2.52, 1.5), Vector3(-12.9, 1.1, 1.5), Vector3(-12.4, 1.2, 0.3), Vector3(-9.1, 2.52, 0.2)]
	Meshes._slab(kit, tip, 0.26, Meshes.PLANE_DARK.darkened(0.12))
	var stump: Array[Vector3] = [Vector3(0.4, 2.72, 2.2), Vector3(2.9, 2.86, 2.0), Vector3(2.1, 2.84, -0.2), Vector3(0.4, 2.72, -1.0)]
	Meshes._slab(kit, stump, 0.32, SOOT)
	for z: float in [1.6, 0.9, 0.2]:
		kit.tube(Vector3(2.3, 2.84, z), Vector3(3.3, 2.7 + z * 0.08, z + 0.1), 0.05, Meshes.STEEL, 6)
	for x: float in [-3.7, -7.2]:
		kit.tube(Vector3(x, 2.22, -0.9), Vector3(x, 2.22, 2.6), 0.3, Meshes.PLANE_DARK, 12, 0.46)
		for i in 4:
			# The blades have folded back where they met the ground.
			var turn := Basis(Vector3.BACK, TAU * i / 4.0 + 0.4)
			kit.box(Vector3(x, 2.22, 2.75) + turn * Vector3(0, 0.62, -0.12), Vector3(0.2, 1.0, 0.05), SOOT, turn * Basis(Vector3.RIGHT, -0.5), 0.0)
	# The earth that it has pushed up in front of itself.
	for i in 9:
		var part := i / 8.0 - 0.5
		kit.pillow(Vector3(part * 5.6, -0.25, 6.6 - absf(part) * 5.0), Vector3(1.9, 1.5 - absf(part), 1.7), EARTH.darkened(0.08 * (i % 3)), Basis(Vector3.UP, i * 0.9), 9, 4)


## Its broken end is at +z.
static func _draw_tail(kit: Variant) -> void:
	kit.ground_shade = false
	var rings: Array[Vector3] = [Vector3(1.5, 1.05, -2.2), Vector3(1.2, 1.2, -0.4), Vector3(0.8, 1.45, 1.8), Vector3(0.35, 1.75, 4.2)]
	# Drawn towards +z like the front, and then turned about.
	var turned: Array[Vector3] = []
	turned.assign(rings)
	_barrel(_Turned.new(kit), turned, 1.1)
	kit.tube(Vector3(0, 1.75, -4.18), Vector3(0, 1.78, -4.5), 0.35, Meshes.PLANE_DARK, 12, 0.12)
	for side: float in [-1.0, 1.0]:
		var plane: Array[Vector3] = [Vector3(side * 0.1, 1.95, -1.9), Vector3(side * (4.6 if side < 0.0 else 2.6), 2.05, -2.7), Vector3(side * (4.6 if side < 0.0 else 2.2), 2.05, -3.7), Vector3(side * 0.1, 1.95, -4.0)]
		Meshes._slab(kit, plane, 0.2, Meshes.PLANE_DARK)
	var fin: Array[Vector3] = [Vector3(0, 1.9, -0.6), Vector3(0, 5.6, -3.2), Vector3(0, 5.6, -4.5), Vector3(0, 1.9, -4.1)]
	Meshes._slab(kit, fin, 0.22, Meshes.PLANE_DARK, Vector3.RIGHT)
	var band: Array[Vector3] = [Vector3(0, 4.3, -2.26), Vector3(0, 5.0, -2.75), Vector3(0, 5.0, -4.42), Vector3(0, 4.3, -4.36)]
	Meshes._slab(kit, band, 0.25, RED, Vector3.RIGHT)


static func _draw_engine(kit: Variant) -> void:
	kit.ground_shade = false
	kit.tube(Vector3(0, 0.34, -1.7), Vector3(0, 0.42, 1.5), 0.34, SOOT, 14, 0.52)
	kit.tube(Vector3(0, 0.42, 1.5), Vector3(0, 0.43, 1.62), 0.52, Meshes.STEEL, 14, 0.46)
	kit.tube(Vector3(0, 0.43, 1.6), Vector3(0, 0.44, 2.0), 0.24, Meshes.CHARCOAL, 10, 0.06)
	for i in 3:
		var turn := Basis(Vector3.BACK, TAU * i / 4.0 - 1.4)
		kit.box(Vector3(0, 0.43, 1.75) + turn * Vector3(0, 0.75, -0.1 * i), Vector3(0.22, 1.2, 0.05), Meshes.CHARCOAL, turn * Basis(Vector3.RIGHT, -0.35 * i), 0.0)
	for i in 5:
		kit.box(Vector3(0.36 * cos(i * 1.3), 0.45 + 0.3 * sin(i * 1.3), -1.0 + i * 0.5), Vector3(0.3, 0.05, 0.4), Meshes.PLANE_DARK.lerp(SOOT, 0.5), Basis(Vector3.BACK, i * 1.3), 0.0)
	kit.pillow(Vector3(0, -0.2, 0.3), Vector3(2.4, 0.56, 4.4), Color("2F2A24"), Basis.IDENTITY, 12, 4)


## One sheet of its skin, with a bent edge.
static func _draw_panel(kit: Variant, tint: Color) -> void:
	kit.ground_shade = false
	kit.box(Vector3(0, 0.02, 0), Vector3(0.7, 0.035, 0.9), tint, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.42, 0.07, 0.05), Vector3(0.22, 0.03, 0.78), tint.darkened(0.1), Basis(Vector3.BACK, 0.5), 0.0)
	kit.tube(Vector3(-0.3, 0.045, -0.2), Vector3(0.3, 0.045, -0.2), 0.02, RIB.darkened(0.3), 5)


## Draws everything the other way round, front to back.
class _Turned:
	var _kit: Variant

	func _init(kit: Variant) -> void:
		_kit = kit

	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, facing: Vector3, color: Color) -> void:
		_kit.quad(_t(a), _t(b), _t(c), _t(d), _t(facing), color)

	func tube(a: Vector3, b: Vector3, radius: float, color: Color, sides := 8, end := -1.0, caps := true) -> void:
		_kit.tube(_t(a), _t(b), radius, color, sides, end, caps)

	static func _t(at: Vector3) -> Vector3:
		return Vector3(-at.x, at.y, -at.z)
