extends RefCounted
## What stands at the places of "One Marble": the boy's note on the board in Main Town, his envelope,
## the slip under the door of the vault, his arrows of chalk and the corner where he lives.
## story_props.gd asks for them. `on` is its node, with +z in front and y = 0 for the floor.

const Kit := preload("res://scripts/map_kit.gd")

const PAPER := Color("E2D8BE")
const PENCIL := Color("4A4A4E")
const MANILA := Color("C9A877")
const DARK := Color("262A2D")
const STEEL := Color("8B9498")
const CARD := Color("9A7B55")
const TIMBER := Color("7A5A3C")
const WOOL := Color("3E5C7A")
const RED := Color("B23A2C")
const BLUE := Color("2E6FB5")
const CHALK := Color("E9E6DC")
const WAX := Color("E8DFC6")

static var _arrows: Dictionary[float, ArrayMesh] = {}
static var _chalk: StandardMaterial3D


## Torn from a school book and pinned as high as he could reach.
static func pin_scrawl(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		var turn := Basis(Vector3.BACK, 0.07)
		var at := Vector3(0, 1.0, 0.032)
		kit.box(at, Vector3(0.25, 0.32, 0.003), PAPER.lightened(0.25), turn, 0.0)
		for i in 9:
			kit.box(at + turn * Vector3(0, 0.125 - 0.032 * i, 0.002), Vector3(0.25, 0.0015, 0.001), Color("9FB7CC"), turn, 0.0)
		_letters(kit, at + turn * Vector3(0, 0, 0.0025), turn, 5)
		kit.tube(at + turn * Vector3(0, 0.145, 0), at + turn * Vector3(0, 0.145, 0.014), 0.009, RED, 8))
	on.targets.append([0, on, AABB(Vector3(-0.15, 0.82, -0.02), Vector3(0.3, 0.37, 0.1))])


## Rows of letters that are all strokes, as somebody writes who has not done it for long.
static func _letters(kit: Kit, at: Vector3, turn: Basis, rows: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 8
	for row in rows:
		var x := -0.1
		while x < 0.09:
			var tall := dice.randf_range(0.018, 0.027)
			if dice.randf() < 0.82:
				kit.box(at + turn * Vector3(x, 0.1 - row * 0.05, 0), Vector3(0.003, tall, 0.0008), PENCIL, turn * Basis(Vector3.BACK, dice.randf_range(-0.3, 0.3)), 0.0)
				kit.box(at + turn * Vector3(x + 0.006, 0.1 - row * 0.05 + tall * dice.randf_range(-0.4, 0.4), 0), Vector3(0.012, 0.003, 0.0008), PENCIL, turn * Basis(Vector3.BACK, dice.randf_range(-0.4, 0.4)), 0.0)
			x += 0.018


## A small brown envelope with something round in it.
static func draw_envelope(kit: Kit) -> void:
	kit.box(Vector3(0, 0.06, 0), Vector3(0.19, 0.12, 0.007), MANILA, Basis.IDENTITY, 0.002)
	kit.pillow(Vector3(0.03, 0.04, 0.004), Vector3(0.05, 0.05, 0.022), MANILA.lightened(0.05), Basis.IDENTITY, 12, 6)
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(way * 0.046, 0.094, -0.005), Vector3(0.105, 0.003, 0.002), MANILA.darkened(0.25), Basis(Vector3.BACK, way * 0.5), 0.0)
	# The number, in the guard's hand.
	for row: Array in [[-0.05, 0.083, 0.02, 0.6], [-0.05, 0.075, 0.026, PI * 0.5], [-0.042, 0.078, 0.034, 0.0], [-0.022, 0.078, 0.034, 0.0]]:
		kit.box(Vector3(row[0], row[1], 0.0042), Vector3(0.004, row[2], 0.001), DARK, Basis(Vector3.BACK, -float(row[3])), 0.0)


static func stand_envelope(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		kit.frame = Transform3D(Basis(Vector3.UP, 0.15) * Basis(Vector3.RIGHT, -0.2), Vector3(0, 0.682, 0.3))
		draw_envelope(kit))
	on.targets.append([0, on, AABB(Vector3(-0.14, 0.66, 0.2), Vector3(0.28, 0.2, 0.2))])


static func drop_slip(on: Node3D) -> void:
	on._piece(func(kit: Kit) -> void:
		var turn := Basis(Vector3.UP, 0.4) * Basis(Vector3.RIGHT, -PI * 0.5)
		kit.box(Vector3(0, 0.024, 0), Vector3(0.21, 0.28, 0.003), PAPER.lightened(0.25), turn, 0.0)
		_letters(kit, Vector3(0, 0.0265, 0), turn, 5))
	on.targets.append([0, on, AABB(Vector3(-0.2, -0.03, -0.2), Vector3(0.4, 0.14, 0.4))])


## An arrow with his number under it, drawn with the flat of the chalk. +z looks out of the wall,
## and `way` is -1 for an arrow to the left of whoever looks at it.
static func chalk_arrow(way: float) -> MeshInstance3D:
	if not _arrows.has(way):
		var kit := Kit.new()
		kit.ground_shade = false
		var dice := RandomNumberGenerator.new()
		dice.seed = 41
		var line := func(from: Vector2, to: Vector2) -> void:
			# Two strokes, never quite on each other.
			for k in 2:
				var a := from + Vector2(dice.randf_range(-0.012, 0.012), dice.randf_range(-0.012, 0.012))
				var b := to + Vector2(dice.randf_range(-0.012, 0.012), dice.randf_range(-0.012, 0.012))
				var mid := (a + b) * 0.5
				kit.box(Vector3(mid.x, mid.y, 0.004 + k * 0.001), Vector3(a.distance_to(b), 0.03, 0.002), CHALK.darkened(0.08 * k), Basis(Vector3.BACK, (b - a).angle()), 0.0)
		line.call(Vector2(-0.34 * way, 0.0), Vector2(0.34 * way, 0.02))
		line.call(Vector2(0.35 * way, 0.02), Vector2(0.18 * way, 0.15))
		line.call(Vector2(0.35 * way, 0.02), Vector2(0.2 * way, -0.12))
		for stroke: Array in [[Vector2(-0.07, -0.16), Vector2(-0.11, -0.25)], [Vector2(-0.11, -0.25), Vector2(-0.01, -0.25)], [Vector2(-0.035, -0.19), Vector2(-0.035, -0.32)], [Vector2(0.06, -0.16), Vector2(0.06, -0.32)]]:
			line.call(stroke[0], stroke[1])
		var holder := Node3D.new()
		_arrows[way] = kit.commit(holder, null)["main"].mesh
		holder.free()
	if _chalk == null:
		_chalk = StandardMaterial3D.new()
		_chalk.vertex_color_use_as_albedo = true
		_chalk.roughness = 1.0
		_chalk.emission_enabled = true  # So that it is found by the little light there is.
		_chalk.emission = Color(0.26, 0.26, 0.245)
	var made := MeshInstance3D.new()
	made.mesh = _arrows[way]
	made.scale = Vector3(1.45, 1.45, 1.0)
	made.material_override = _chalk
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return made


static func clear() -> void:
	_arrows.clear()
	_chalk = null


## A corner made dry with cardboard, a blanket, a crate for a table and a wall of drawings. Returns
## the marble on its saucer, which is not there yet.
static func make_den(on: Node3D) -> Node3D:
	on._piece(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0.012, 0.25), Vector3(1.9, 0.02, 1.3), CARD, Basis(Vector3.UP, 0.05), 0.0)
		kit.box(Vector3(-0.5, 0.034, 0.3), Vector3(1.0, 0.02, 1.2), CARD.lightened(0.07), Basis(Vector3.UP, -0.08), 0.0)
		# His bed, much too small for anybody else.
		kit.pillow(Vector3(-0.5, 0.09, 0.28), Vector3(0.72, 0.13, 1.16), WOOL.darkened(0.2), Basis(Vector3.UP, -0.08), 18, 6)
		kit.pillow(Vector3(-0.44, 0.17, 0.5), Vector3(0.66, 0.13, 0.62), WOOL, Basis(Vector3.UP, 0.25), 16, 6)
		kit.pillow(Vector3(-0.53, 0.18, -0.16), Vector3(0.42, 0.12, 0.26), PAPER, Basis(Vector3.UP, -0.1), 14, 6)
		# A bear with one ear.
		kit.pillow(Vector3(-0.28, 0.24, 0.0), Vector3(0.13, 0.15, 0.1), CARD.darkened(0.2), Basis(Vector3.RIGHT, -0.5), 10, 6)
		kit.pillow(Vector3(-0.28, 0.33, -0.06), Vector3(0.11, 0.1, 0.1), CARD.darkened(0.15), Basis.IDENTITY, 10, 6)
		kit.pillow(Vector3(-0.32, 0.385, -0.06), Vector3(0.04, 0.04, 0.025), CARD.darkened(0.2), Basis.IDENTITY, 8, 4)
		# The boards behind, and what he has drawn.
		for i in 5:
			kit.box(Vector3(-0.72 + 0.36 * i, 0.62, -0.42), Vector3(0.345, 1.24, 0.024), TIMBER.darkened(0.07 * (i % 3)), Basis(Vector3.RIGHT, -0.05), 0.004)
		kit.box(Vector3(0, 1.12, -0.42), Vector3(1.8, 0.07, 0.03), TIMBER.lightened(0.05), Basis(Vector3.RIGHT, -0.05), 0.004)
		for row: Array in [[-0.55, 0.88, 0.05, 0], [-0.18, 0.78, -0.08, 1], [0.2, 0.9, 0.06, 2], [0.56, 0.8, -0.04, 3]]:
			_drawing(kit, Vector3(row[0], row[1], -0.388), Basis(Vector3.RIGHT, -0.05) * Basis(Vector3.BACK, row[2]), row[3])
		# The crate: a toy radio, a candle in a jar and a saucer.
		for y: float in [0.06, 0.19, 0.32]:
			kit.box(Vector3(0.5, y, 0.0), Vector3(0.56, 0.11, 0.42), TIMBER.lightened(0.06 * (y * 3.0)), Basis.IDENTITY, 0.005)
		kit.box(Vector3(0.5, 0.385, 0.0), Vector3(0.6, 0.02, 0.46), TIMBER.lightened(0.15), Basis.IDENTITY, 0.004)
		kit.box(Vector3(0.67, 0.475, -0.1), Vector3(0.19, 0.15, 0.06), RED, Basis(Vector3.UP, -0.25), 0.014)
		kit.tube(Vector3(0.64, 0.47, -0.065), Vector3(0.638, 0.47, -0.058), 0.04, PAPER, 14)
		kit.tube(Vector3(0.72, 0.5, -0.05), Vector3(0.716, 0.5, -0.036), 0.016, Color("D9B23C"), 10)
		kit.tube(Vector3(0.75, 0.55, -0.11), Vector3(0.79, 0.86, -0.12), 0.004, STEEL, 5)
		kit.tube(Vector3(0.34, 0.395, -0.1), Vector3(0.34, 0.45, -0.1), 0.03, WAX, 12)
		kit.tube(Vector3(0.34, 0.45, -0.1), Vector3(0.34, 0.462, -0.1), 0.003, DARK, 5)
		kit.tube(Vector3(0.5, 0.395, 0.1), Vector3(0.5, 0.407, 0.1), 0.05, PAPER.lightened(0.3), 18, 0.085)
		# Tins he has eaten from, in a row by size, and a pair of small shoes.
		for i in 5:
			kit.tube(Vector3(0.02 + 0.13 * i, 0.02, 0.78 - 0.03 * i), Vector3(0.02 + 0.13 * i, 0.12 - 0.014 * i, 0.78 - 0.03 * i), 0.042 - 0.004 * i, [STEEL, RED, STEEL, BLUE, STEEL][i], 12)
		for x: float in [-0.75, -0.64]:
			kit.pillow(Vector3(x, 0.07, 0.93), Vector3(0.075, 0.07, 0.17), RED.darkened(0.15), Basis(Vector3.UP, x * 0.4), 10, 5)
			kit.box(Vector3(x, 0.035, 0.935), Vector3(0.075, 0.02, 0.175), PAPER, Basis(Vector3.UP, x * 0.4), 0.006))
	on._solid(Vector3(0.5, 0.2, 0.0), Vector3(0.58, 0.4, 0.44), "wood")
	on._solid(Vector3(0, 0.62, -0.42), Vector3(1.85, 1.25, 0.08), "wood")
	var flame := StandardMaterial3D.new()
	flame.albedo_color = Color("FFC46B")
	flame.emission_enabled = true
	flame.emission = Color("FFB347")
	flame.emission_energy_multiplier = 5.0
	var ball := SphereMesh.new()
	ball.radius = 0.008
	ball.height = 0.034
	ball.radial_segments = 8
	ball.rings = 4
	var burning := MeshInstance3D.new()
	burning.mesh = ball
	burning.material_override = flame
	burning.position = Vector3(0.34, 0.478, -0.1)
	burning.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	on.add_child(burning)
	var glow := OmniLight3D.new()
	glow.light_color = Color("FFB766")
	glow.light_energy = 1.3
	glow.omni_range = 3.6
	glow.shadow_enabled = false
	glow.position = Vector3(0.3, 0.75, 0.25)
	on.add_child(glow)
	on.targets.append([0, on, AABB(Vector3(0.2, 0.3, -0.24), Vector3(0.62, 0.36, 0.5))])
	var marble := Node3D.new()
	marble.position = Vector3(0.5, 0.418, 0.1)
	marble.visible = false
	on.add_child(marble)
	on._piece(func(kit: Kit) -> void:
		kit.pillow(Vector3.ZERO, Vector3(0.03, 0.03, 0.03), BLUE, Basis.IDENTITY, 14, 8)
		kit.frame = Transform3D(Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(-0.13, -0.02, 0.1))
		draw_envelope(kit), marble)
	return marble


## A house, a man with a cap and a big door, a boat, and somebody asleep.
static func _drawing(kit: Kit, at: Vector3, turn: Basis, what: int) -> void:
	kit.box(at, Vector3(0.25, 0.2, 0.002), PAPER.lightened(0.2), turn, 0.0)
	var line := func(from: Vector2, to: Vector2, tint: Color) -> void:
		var mid := (from + to) * 0.5
		kit.box(at + turn * Vector3(mid.x, mid.y, 0.002), Vector3(from.distance_to(to), 0.006, 0.001), tint, turn * Basis(Vector3.BACK, (to - from).angle()), 0.0)
	var shape := func(points: Array, tint: Color) -> void:
		for i in points.size() - 1:
			line.call(points[i], points[i + 1], tint)
	match what:
		0:
			shape.call([Vector2(-0.06, -0.06), Vector2(-0.06, 0.02), Vector2(0.0, 0.07), Vector2(0.06, 0.02), Vector2(0.06, -0.06), Vector2(-0.06, -0.06)], RED)
			shape.call([Vector2(-0.015, -0.06), Vector2(-0.015, -0.01), Vector2(0.015, -0.01), Vector2(0.015, -0.06)], BLUE)
		1:
			shape.call([Vector2(0.0, -0.07), Vector2(0.0, 0.06), Vector2(0.09, 0.06), Vector2(0.09, -0.07), Vector2(0.0, -0.07)], PENCIL)
			shape.call([Vector2(-0.085, -0.07), Vector2(-0.06, -0.02), Vector2(-0.035, -0.07)], BLUE)
			shape.call([Vector2(-0.06, -0.02), Vector2(-0.06, 0.03)], BLUE)
			shape.call([Vector2(-0.085, 0.01), Vector2(-0.035, 0.01)], BLUE)
			shape.call([Vector2(-0.08, 0.045), Vector2(-0.04, 0.045), Vector2(-0.04, 0.065), Vector2(-0.08, 0.065), Vector2(-0.08, 0.03), Vector2(-0.04, 0.03)], PENCIL)
		2:
			shape.call([Vector2(-0.09, -0.02), Vector2(-0.06, -0.06), Vector2(0.06, -0.06), Vector2(0.09, -0.02), Vector2(-0.09, -0.02)], BLUE)
			shape.call([Vector2(0.0, -0.02), Vector2(0.0, 0.07), Vector2(0.05, 0.01), Vector2(0.0, 0.01)], RED)
		3:
			shape.call([Vector2(-0.09, -0.05), Vector2(0.09, -0.05), Vector2(0.09, -0.01), Vector2(-0.05, -0.01), Vector2(-0.05, -0.05)], PENCIL)
			for i in 3:
				var z := Vector2(-0.02 + 0.035 * i, 0.02 + 0.02 * i)
				shape.call([z, z + Vector2(0.02, 0), z - Vector2(0, 0.016), z + Vector2(0.02, -0.016)], RED)
