extends Node3D
## One stall: a table under a tarp, crates, a rack with three real weapons, a warm lantern and a
## neon sign. All of it is one painted mesh, one glowing one, and three solid boxes.
## +z looks at whoever is buying, and the floor is at y = 0.

const Kit := preload("res://scripts/map_kit.gd")
const Display := preload("res://scripts/weapon_display.gd")

const SEEN_FROM := 85.0
const GUNS_SEEN_FROM := 34.0
## Where somebody stands to trade.
const FRONT := Vector3(0.0, 0.0, 1.5)
const GUNS: Array[Array] = [["ak", 1.84], ["mossberg", 1.53], ["m4", 1.12]]

const BOARD_AT := Vector3(-2.15, 0.0, 1.25)
const LEAN := 0.2

const WOOD := Color("93663F")
const WOOD_DARK := Color("60432E")
const PLANK := Color("B5834F")
const AWNING := Color("6A4A9C")  # Near the color of the Black Market's own pod line.
const CREAM := Color("EADDC0")
const CLOTH := Color("55397F")
const STEEL := Color("7E8891")
const STEEL_DARK := Color("343A41")
const OLIVE := Color("66753F")
const BRASS := Color("DDAE4C")
const LEATHER := Color("8A5230")
const STRAW := Color("DDBB6A")
const PAPER := Color("F0E6CC")
const FLAME := Color("FFB45A")
const NEON := Color("FF3D6E")

var title := ""

static var _wood: Mesh
static var _easel: Mesh
static var _glow: Mesh
static var _paint: Material
static var _shine: Material


func setup(called: String, at: Transform3D, covered: bool) -> void:
	title = called
	name = "Stall_" + called.replace(" ", "")
	transform = at
	_build(covered)


static func clear() -> void:
	_wood = null
	_easel = null
	_glow = null
	_paint = null
	_shine = null


## A chalk board on the ground beside the stall while something is sold for less. "" takes it in.
func chalk(words: String) -> void:
	var board := get_node_or_null(^"Board") as Node3D
	if board and (words == "" or (board.get_node(^"Chalk") as Label3D).text != words):
		board.free()
		board = null
	if words == "" or board:
		return
	if _easel == null:
		_easel = _made(_draw_easel)
	board = _show(_easel, _paint, SEEN_FROM)
	board.name = "Board"
	board.transform = Transform3D(Basis(Vector3.UP, 0.32), BOARD_AT)
	var chalk_line := Label3D.new()
	chalk_line.name = "Chalk"
	chalk_line.text = words
	chalk_line.font = preload("res://scripts/hud/ui_kit.gd").far_font()
	chalk_line.font_size = 56
	chalk_line.pixel_size = 0.00155
	chalk_line.outline_size = 0
	chalk_line.modulate = CREAM
	chalk_line.shaded = true
	chalk_line.double_sided = false
	chalk_line.position = Vector3(0, 0.53, 0.158)
	chalk_line.rotation.x = -LEAN
	chalk_line.visibility_range_end = GUNS_SEEN_FROM
	board.add_child(chalk_line)
	var body := StaticBody3D.new()
	board.add_child(body)
	_solid(body, Vector3(0, 0.48, 0), Vector3(0.66, 0.96, 0.44))


## Two boards that lean on each other, painted black, with a cord between their feet.
static func _draw_easel(kit: Kit) -> void:
	for way: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.UP, 0.0 if way > 0.0 else PI) * Basis(Vector3.RIGHT, -LEAN)
		var middle := turn * Vector3(0, 0.49, 0) + Vector3(0, 0, way * 0.235)
		kit.box(middle, Vector3(0.6, 0.86, 0.018), STEEL_DARK.darkened(0.35), turn, 0.0)
		for x: float in [-0.3, 0.3]:
			kit.box(middle + turn * Vector3(x, -0.02, 0.004), Vector3(0.05, 0.98, 0.034), WOOD, turn, 0.004)
		for y: float in [-0.42, 0.44]:
			kit.box(middle + turn * Vector3(0, y, 0.004), Vector3(0.6, 0.05, 0.034), WOOD, turn, 0.004)
	for x: float in [-0.27, 0.27]:
		kit.tube(Vector3(x, 0.16, -0.19), Vector3(x, 0.16, 0.19), 0.006, STRAW, 5)


func front() -> Vector3:
	return to_global(FRONT)


func _build(covered: bool) -> void:
	if _wood == null:
		_paint = WorldStyle.loose()
		_shine = Kit.glowing(1.5)
		_wood = _made(_draw_stall)
		_glow = _made(_draw_lights)
	_show(_wood, _paint, SEEN_FROM).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if covered else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_show(_glow, _shine, SEEN_FROM).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for row in GUNS:
		_hang(row[0], row[1])
	var sign := Label3D.new()
	sign.name = "Sign"
	sign.text = "BLACK MARKET"
	sign.font_size = 72
	sign.pixel_size = 0.0036
	sign.outline_size = 10
	sign.outline_modulate = Color(0.18, 0.0, 0.05)
	sign.modulate = WorldGrade.hot(NEON, 1.5)
	sign.position = Vector3(0.0, 2.29, 1.17)
	sign.visibility_range_end = SEEN_FROM
	add_child(sign)
	# world_perf_culler.gd puts it out when nobody is near.
	var lamp := OmniLight3D.new()
	lamp.name = "Lantern"
	lamp.light_color = FLAME
	lamp.light_energy = 1.7
	lamp.omni_range = 6.5
	lamp.omni_attenuation = 1.2
	lamp.shadow_enabled = false
	lamp.position = Vector3(0.62, 1.72, 0.62)
	add_child(lamp)
	var body := StaticBody3D.new()
	body.name = "Solid"
	add_child(body)
	_solid(body, Vector3(-0.05, 0.50, 0.03), Vector3(3.1, 1.0, 1.50))
	_solid(body, Vector3(0.0, 1.20, -0.62), Vector3(3.0, 2.4, 0.22))
	for way: float in [-1.0, 1.0]:
		_solid(body, Vector3(1.50 * way, 1.15, 0.96), Vector3(0.10, 2.3, 0.10))


static func _made(draw: Callable) -> Mesh:
	var kit := Kit.new()
	kit.ground_shade = false
	draw.call(kit)
	var root := Node3D.new()
	kit.commit(root, null)
	var mesh := (root.get_child(0) as MeshInstance3D).mesh
	root.free()
	return mesh


func _show(mesh: Mesh, material: Material, seen: float) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.visibility_range_end = seen
	add_child(piece)
	return piece


static func _solid(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)


## A weapon on two pegs, side on.
func _hang(kind: String, high: float) -> void:
	var gun := Display.model(kind)
	gun.name = "Rack_" + kind
	add_child(gun)
	var room := Display.bounds(gun, Transform3D(gun.basis, Vector3.ZERO))
	gun.position = Vector3(-room.get_center().x, high, -0.47)
	for piece: GeometryInstance3D in gun.find_children("*", "GeometryInstance3D", true, false):
		piece.visibility_range_end = GUNS_SEEN_FROM
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _draw_stall(kit: Kit) -> void:
	_draw_table(kit)
	_draw_crates(kit)
	_draw_rack(kit)
	_draw_awning(kit)
	_draw_goods(kit)
	# The lantern's frame.
	kit.tube(Vector3(0.62, 0.925, 0.62), Vector3(0.62, 0.965, 0.62), 0.075, STEEL_DARK, 12)
	kit.tube(Vector3(0.62, 1.135, 0.62), Vector3(0.62, 1.190, 0.62), 0.072, STEEL_DARK, 12, 0.020)
	for i in 4:
		var turn := Vector3(0.066, 0, 0).rotated(Vector3.UP, TAU * i / 4.0 + 0.4)
		kit.tube(Vector3(0.62, 0.96, 0.62) + turn, Vector3(0.62, 1.14, 0.62) + turn, 0.005, STEEL_DARK, 5)
	for i in 6:
		var a := PI * i / 6.0
		var b := PI * (i + 1) / 6.0
		kit.tube(Vector3(0.62 + cos(a) * 0.06, 1.18 + sin(a) * 0.08, 0.62), Vector3(0.62 + cos(b) * 0.06, 1.18 + sin(b) * 0.08, 0.62), 0.005, STEEL_DARK, 5)


# Planks on trestles, and a cloth that hangs over the front in folds.
static func _draw_table(kit: Kit) -> void:
	for i in 3:
		kit.box(Vector3(0.20, 0.90, 0.18 + 0.255 * i), Vector3(2.40, 0.05, 0.245), PLANK if i != 1 else PLANK.darkened(0.08))
	for x: float in [-0.88, 1.28]:
		for z: float in [0.14, 0.72]:
			kit.box(Vector3(x, 0.44, z), Vector3(0.08, 0.88, 0.08), WOOD_DARK)
		kit.box(Vector3(x, 0.30, 0.43), Vector3(0.06, 0.07, 0.56), WOOD_DARK)
	var folds := 26
	var line: Array[Vector3] = []
	for i in folds + 1:
		line.append(Vector3(-0.98 + 2.36 * i / folds, 0, 0.822 + (0.028 if i % 2 == 0 else 0.0)))
	for i in folds:
		var tint := CLOTH if i % 2 == 0 else CLOTH.darkened(0.13)
		for band: Array in [[0.22, 0.34, CREAM], [0.34, 0.40, BRASS], [0.40, 0.93, tint]]:
			kit.quad(line[i] + Vector3.UP * float(band[0]), line[i + 1] + Vector3.UP * float(band[0]), line[i + 1] + Vector3.UP * float(band[1]), line[i] + Vector3.UP * float(band[1]), Vector3.BACK, band[2] if i % 2 == 0 else (band[2] as Color).darkened(0.08))
			kit.quad(line[i] + Vector3.UP * float(band[0]), line[i + 1] + Vector3.UP * float(band[0]), line[i + 1] + Vector3.UP * float(band[1]), line[i] + Vector3.UP * float(band[1]), Vector3.FORWARD, CLOTH.darkened(0.3))
		kit.box(line[i] + Vector3(0.045, 0.195, 0), Vector3(0.02, 0.05, 0.012), BRASS)
	# A runner across the top.
	kit.box(Vector3(0.20, 0.928, 0.60), Vector3(2.36, 0.008, 0.46), CLOTH)
	for z: float in [0.40, 0.80]:
		kit.box(Vector3(0.20, 0.930, z), Vector3(2.36, 0.010, 0.03), BRASS)


static func _draw_crates(kit: Kit) -> void:
	_crate(kit, Vector3(-1.26, 0.25, 0.46), Vector3(0.56, 0.50, 0.56), 0.06, WOOD)
	_crate(kit, Vector3(-1.28, 0.68, 0.44), Vector3(0.46, 0.34, 0.46), -0.14, PLANK, true)
	_crate(kit, Vector3(-0.62, 0.24, -0.26), Vector3(0.80, 0.48, 0.44), 0.0, OLIVE)
	_crate(kit, Vector3(0.62, 0.20, -0.26), Vector3(0.96, 0.40, 0.42), 0.0, WOOD)
	# Bottles lying in straw in the open one.
	var facing := Basis(Vector3.UP, -0.14)
	var top := Vector3(-1.28, 0.80, 0.44)
	for i in 16:
		var a := i * 2.4
		kit.box(top + facing * Vector3(cos(a) * 0.15, 0.012 * (i % 3), sin(a * 1.7) * 0.15), Vector3(0.2, 0.014, 0.018), STRAW.darkened(0.1 * (i % 3)), Basis(Vector3.UP, a))
	for i in 3:
		var foot := top + facing * Vector3(-0.12 + i * 0.12, 0.045, -0.15)
		var neck := foot + facing * Vector3(0, 0.02, 0.19)
		var glass: Color = [Color("3E8E63"), Color("B5702C"), Color("3E8E63")][i]
		kit.tube(foot, neck, 0.043, glass, 10)
		kit.tube(neck, neck + facing * Vector3(0, 0.005, 0.05), 0.043, glass, 10, 0.016)
		kit.tube(neck + facing * Vector3(0, 0.005, 0.05), neck + facing * Vector3(0, 0.01, 0.12), 0.016, glass, 8)
		kit.tube(neck + facing * Vector3(0, 0.01, 0.10), neck + facing * Vector3(0, 0.012, 0.13), 0.019, CREAM, 8)
		kit.tube(foot + facing * Vector3(0, 0.006, 0.05), foot + facing * Vector3(0, 0.016, 0.14), 0.0445, CREAM, 10, -1.0, false)
	# A coil of rope and a jerry can on the crates behind.
	for i in 3:
		for n in 10:
			var a := TAU * n / 10.0
			var b := TAU * (n + 1) / 10.0
			var r := 0.13 - 0.008 * i
			kit.tube(Vector3(-0.78 + cos(a) * r, 0.50 + i * 0.034, -0.25 + sin(a) * r), Vector3(-0.78 + cos(b) * r, 0.50 + i * 0.034, -0.25 + sin(b) * r), 0.018, STRAW.darkened(0.08), 5, -1.0, false)
	kit.box(Vector3(0.78, 0.58, -0.27), Vector3(0.36, 0.34, 0.17), Color("B5402F"), Basis.IDENTITY, 0.03)
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(0.78, 0.58, -0.182), Vector3(0.36, 0.03, 0.012), Color("8E2F22"), Basis(Vector3.BACK, 0.72 * way))
	kit.tube(Vector3(0.68, 0.79, -0.27), Vector3(0.88, 0.79, -0.27), 0.014, Color("8E2F22"), 7)
	for x: float in [0.68, 0.88]:
		kit.tube(Vector3(x, 0.74, -0.27), Vector3(x, 0.79, -0.27), 0.014, Color("8E2F22"), 7)


# A board of slats between two posts, with pegs for the weapons and what hangs beside them.
static func _draw_rack(kit: Kit) -> void:
	for x: float in [-1.42, 1.42]:
		kit.box(Vector3(x, 1.18, -0.62), Vector3(0.09, 2.36, 0.09), WOOD_DARK)
		for i in 5:
			kit.tube(Vector3(x * 0.95, 0.98 + 0.26 * i, -0.605), Vector3(x * 0.95, 0.98 + 0.26 * i, -0.594), 0.012, STEEL, 6)
	for i in 5:
		kit.box(Vector3(0.0, 0.98 + 0.26 * i, -0.62), Vector3(2.76, 0.21, 0.035), PLANK if i % 2 == 0 else PLANK.darkened(0.1))
	for row in GUNS:
		for x: float in [-0.10, 0.24]:
			kit.box(Vector3(x, float(row[1]) - 0.02, -0.545), Vector3(0.022, 0.022, 0.15), STEEL_DARK)
		# A price on a tag.
		kit.box(Vector3(0.56, float(row[1]) - 0.10, -0.598), Vector3(0.12, 0.07, 0.004), PAPER, Basis(Vector3.BACK, 0.1))
	# A canvas pack on the left.
	kit.box(Vector3(-1.02, 1.42, -0.52), Vector3(0.36, 0.44, 0.16), OLIVE, Basis.IDENTITY, 0.05)
	kit.box(Vector3(-1.02, 1.58, -0.50), Vector3(0.38, 0.16, 0.18), OLIVE.darkened(0.12), Basis.IDENTITY, 0.05)
	kit.box(Vector3(-1.02, 1.33, -0.43), Vector3(0.26, 0.20, 0.08), OLIVE.darkened(0.08), Basis.IDENTITY, 0.03)
	for x: float in [-1.11, -0.93]:
		kit.box(Vector3(x, 1.47, -0.405), Vector3(0.03, 0.22, 0.014), LEATHER)
		kit.box(Vector3(x, 1.42, -0.396), Vector3(0.042, 0.03, 0.012), BRASS)
	kit.tube(Vector3(-1.02, 1.66, -0.55), Vector3(-1.02, 1.74, -0.59), 0.012, LEATHER, 6)
	# A gas mask on the right: the face, two lenses and the filter.
	var mask := Vector3(1.02, 1.60, -0.53)
	kit.pillow(mask, Vector3(0.22, 0.28, 0.17), STEEL_DARK)
	for way: float in [-1.0, 1.0]:
		var eye := mask + Vector3(way * 0.052, 0.035, 0.066)
		kit.tube(eye, eye + Vector3(way * 0.008, 0, 0.02), 0.042, STEEL, 12)
		kit.tube(eye + Vector3(way * 0.008, 0, 0.018), eye + Vector3(way * 0.009, 0, 0.024), 0.033, Color("7FB9C4"), 12)
		kit.box(mask + Vector3(way * 0.11, 0.06, -0.03), Vector3(0.1, 0.025, 0.012), STEEL_DARK, Basis(Vector3.BACK, way * 0.4))
	kit.tube(mask + Vector3(0, -0.07, 0.06), mask + Vector3(0, -0.10, 0.15), 0.045, OLIVE, 14)
	kit.tube(mask + Vector3(0, -0.10, 0.15), mask + Vector3(0, -0.105, 0.165), 0.036, STEEL, 14)
	# Magazines in a row under it.
	for i in 4:
		var at := Vector3(0.86 + 0.11 * i, 1.27, -0.575)
		kit.box(at, Vector3(0.07, 0.20, 0.032), STEEL_DARK if i % 2 == 0 else OLIVE, Basis(Vector3.BACK, 0.08))
		kit.box(at + Vector3(0.008, -0.105, 0), Vector3(0.08, 0.018, 0.04), STEEL, Basis(Vector3.BACK, 0.08))
		kit.tube(at + Vector3(-0.026, 0.108, 0), at + Vector3(0.018, 0.112, 0), 0.010, BRASS, 7)


# Two poles in front, and striped canvas that sags between them with a scalloped edge.
static func _draw_awning(kit: Kit) -> void:
	for x: float in [-1.50, 1.50]:
		kit.tube(Vector3(x, 0.0, 0.96), Vector3(x, 2.34, 0.96), 0.035, WOOD_DARK, 10)
		kit.tube(Vector3(x, 2.33, 0.96), Vector3(x, 2.38, 0.96), 0.05, BRASS, 10, 0.02)
		kit.tube(Vector3(x, 0.0, 0.96), Vector3(x, 0.06, 0.96), 0.055, STEEL_DARK, 10)
	kit.tube(Vector3(-1.62, 2.30, 0.99), Vector3(1.62, 2.30, 0.99), 0.022, WOOD_DARK, 8)
	var stripes := 12
	var at := func(i: float, line: Array) -> Vector3:
		return Vector3(-1.66 + 3.32 * i / stripes, float(line[1]) - 0.08 * sin(PI * i / stripes), line[0])
	var lines := [[-0.76, 2.45], [-0.30, 2.50], [0.40, 2.45], [1.12, 2.34]]
	for i in stripes:
		var tint := AWNING if i % 2 == 0 else CREAM
		for r in 3:
			var a: Vector3 = at.call(i, lines[r])
			var b: Vector3 = at.call(i + 1, lines[r])
			var c: Vector3 = at.call(i + 1, lines[r + 1])
			var d: Vector3 = at.call(i, lines[r + 1])
			kit.quad(a, b, c, d, Vector3.UP, tint)
			kit.quad(a - Vector3.UP * 0.006, b - Vector3.UP * 0.006, c - Vector3.UP * 0.006, d - Vector3.UP * 0.006, Vector3.DOWN, tint.darkened(0.12))
		# The edge that hangs down, rounded at the bottom of each stripe.
		for end in [0, 3]:
			var from: Vector3 = at.call(i, lines[end])
			var to: Vector3 = at.call(i + 1, lines[end])
			for n in 4:
				var p := from.lerp(to, n / 4.0)
				var q := from.lerp(to, (n + 1) / 4.0)
				var low_p := p - Vector3.UP * (0.10 + 0.07 * sin(PI * n / 4.0))
				var low_q := q - Vector3.UP * (0.10 + 0.07 * sin(PI * (n + 1) / 4.0))
				for way: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
					kit.quad(p, q, low_q, low_p, way, tint)
	# The board that the sign is on, hung in front of the canvas.
	kit.box(Vector3(0.0, 2.29, 1.145), Vector3(2.30, 0.28, 0.03), STEEL_DARK)
	for x: float in [-0.9, 0.9]:
		kit.box(Vector3(x, 2.40, 1.10), Vector3(0.05, 0.03, 0.12), STEEL)


# On the table, from left to right.
static func _draw_goods(kit: Kit) -> void:
	# Ammunition cans, one with its lid up and full.
	_ammo_can(kit, Vector3(-0.80, 0.925, 0.26), 0.05, OLIVE, false)
	_ammo_can(kit, Vector3(-0.52, 0.925, 0.27), -0.12, OLIVE.darkened(0.1), true)
	for i in 5:
		for n in 2:
			var foot := Vector3(-0.82 + 0.045 * i, 0.934, 0.62 + n * 0.05)
			kit.tube(foot, foot + Vector3.UP * 0.045, 0.011, BRASS, 8)
			kit.tube(foot + Vector3.UP * 0.045, foot + Vector3.UP * 0.068, 0.009, Color("B87445"), 8, 0.002)
	# Knives in an open leather roll.
	kit.box(Vector3(-0.28, 0.938, 0.60), Vector3(0.40, 0.012, 0.28), LEATHER, Basis(Vector3.UP, 0.12))
	for i in 4:
		var turn := Basis(Vector3.UP, 0.12)
		var at := Vector3(-0.28, 0.952, 0.60) + turn * Vector3(-0.14 + 0.093 * i, 0, 0)
		kit.box(at + turn * Vector3(0, 0, 0.065), Vector3(0.024, 0.018, 0.10), [WOOD_DARK, STEEL_DARK, CREAM, WOOD][i], turn)
		kit.box(at + turn * Vector3(0, 0, 0.010), Vector3(0.040, 0.012, 0.012), BRASS, turn)
		kit.box(at + turn * Vector3(0, -0.003, -0.055), Vector3(0.022, 0.004, 0.12), Color("C9D2D8"), turn)
	kit.box(Vector3(-0.28, 0.952, 0.60) + Basis(Vector3.UP, 0.12) * Vector3(0, 0, -0.10), Vector3(0.38, 0.012, 0.03), LEATHER.darkened(0.2), Basis(Vector3.UP, 0.12))
	# Scales, and what they weigh.
	var post := Vector3(0.12, 0.925, 0.30)
	kit.tube(post, post + Vector3.UP * 0.02, 0.08, WOOD_DARK, 14)
	kit.tube(post + Vector3.UP * 0.02, post + Vector3.UP * 0.30, 0.009, BRASS, 8)
	kit.tube(post + Vector3(-0.16, 0.315, 0), post + Vector3(0.16, 0.275, 0), 0.007, BRASS, 7)
	for way: float in [-1.0, 1.0]:
		var hang := post + Vector3(0.155 * way, 0.295 - 0.02 * way, 0)
		var pan := hang - Vector3.UP * 0.17
		kit.tube(pan - Vector3.UP * 0.012, pan, 0.045, BRASS, 14, 0.062)
		for n in 3:
			var edge := Vector3(0.055, 0, 0).rotated(Vector3.UP, TAU * n / 3.0)
			kit.tube(hang, pan + edge, 0.0025, BRASS, 4, -1.0, false)
	kit.box(post + Vector3(0.155, 0.125, 0), Vector3(0.035, 0.028, 0.035), STEEL_DARK)
	# A map held down by a pair of field glasses.
	kit.box(Vector3(0.24, 0.936, 0.63), Vector3(0.34, 0.005, 0.26), PAPER, Basis(Vector3.UP, -0.18))
	kit.box(Vector3(0.27, 0.940, 0.60), Vector3(0.16, 0.003, 0.10), PAPER, Basis(Vector3.UP, -0.18))
	kit.box(Vector3(0.17, 0.940, 0.69), Vector3(0.10, 0.003, 0.07), Color("7FB9C4"), Basis(Vector3.UP, -0.18))
	for way: float in [-1.0, 1.0]:
		var glass := Vector3(0.32 + 0.042 * way, 0.975, 0.66)
		kit.tube(glass, glass + Vector3(0, 0, -0.07), 0.030, STEEL_DARK, 12, 0.036)
		kit.tube(glass + Vector3(0, 0, -0.07), glass + Vector3(0, 0, -0.074), 0.030, Color("7FB9C4"), 12)
		kit.tube(glass, glass + Vector3(0, 0, 0.05), 0.022, STEEL_DARK, 12)
	kit.box(Vector3(0.32, 0.985, 0.655), Vector3(0.05, 0.016, 0.05), STEEL_DARK)
	# Jars with something in them.
	for i in 3:
		var foot := Vector3(0.52 + 0.125 * i, 0.925, 0.27 + 0.03 * (i % 2))
		kit.tube(foot, foot + Vector3.UP * 0.12, 0.05, [Color("C65A3E"), Color("E1B24B"), Color("6FA36A")][i], 12)
		kit.tube(foot + Vector3.UP * 0.12, foot + Vector3.UP * 0.15, 0.053, STEEL, 12)
		kit.box(foot + Vector3(0, 0.06, 0.046), Vector3(0.05, 0.045, 0.012), PAPER)
	# The box that they are paid into, open: packs of cigarettes, tins and rounds.
	var box := Vector3(1.10, 0.925, 0.42)
	kit.box(box + Vector3(0, 0.01, 0), Vector3(0.36, 0.02, 0.24), STEEL)
	for way: float in [-1.0, 1.0]:
		kit.box(box + Vector3(0.175 * way, 0.05, 0), Vector3(0.012, 0.09, 0.24), STEEL)
		kit.box(box + Vector3(0, 0.05, 0.115 * way), Vector3(0.36, 0.09, 0.012), STEEL)
	kit.box(box + Vector3(0, 0.17, -0.155), Vector3(0.36, 0.20, 0.014), STEEL.lightened(0.08), Basis(Vector3.RIGHT, -0.32))
	for i in 2:
		kit.box(box + Vector3(-0.12 + 0.075 * i, 0.06 + 0.012 * i, 0), Vector3(0.065, 0.075, 0.1), PAPER, Basis(Vector3.UP, 0.15 * i))
		kit.box(box + Vector3(-0.12 + 0.075 * i, 0.085 + 0.012 * i, 0), Vector3(0.067, 0.03, 0.102), Color("9C3B45"), Basis(Vector3.UP, 0.15 * i))
	kit.tube(box + Vector3(0.05, 0.02, -0.02), box + Vector3(0.05, 0.13, -0.02), 0.042, Color("A8552F"), 14)
	kit.tube(box + Vector3(0.05, 0.13, -0.02), box + Vector3(0.05, 0.142, -0.02), 0.044, STEEL, 14)
	for i in 5:
		kit.tube(box + Vector3(0.115 + 0.022 * (i % 2), 0.02, -0.07 + 0.033 * i), box + Vector3(0.115 + 0.022 * (i % 2), 0.085, -0.07 + 0.033 * i), 0.009, BRASS, 8)
	for i in 4:
		kit.tube(Vector3(0.93, 0.934 + 0.008 * i, 0.70), Vector3(0.93, 0.941 + 0.008 * i, 0.70), 0.020, BRASS, 10)
	kit.box(Vector3(1.14, 0.938, 0.70), Vector3(0.26, 0.010, 0.16), Color("9C3B45"), Basis(Vector3.UP, 0.2))
	kit.box(Vector3(1.14, 0.945, 0.70), Vector3(0.23, 0.006, 0.14), PAPER, Basis(Vector3.UP, 0.2))


static func _ammo_can(kit: Kit, foot: Vector3, turn: float, tint: Color, open: bool) -> void:
	var facing := Basis(Vector3.UP, turn)
	kit.box(foot + Vector3.UP * 0.08, Vector3(0.22, 0.16, 0.12), tint, facing, 0.012)
	kit.box(foot + facing * Vector3(0, 0.08, 0.062), Vector3(0.13, 0.05, 0.004), BRASS, facing)
	if open:
		kit.box(foot + facing * Vector3(0, 0.23, -0.07), Vector3(0.23, 0.13, 0.02), tint.lightened(0.06), facing * Basis(Vector3.RIGHT, -0.25))
		kit.box(foot + Vector3.UP * 0.1605, Vector3(0.20, 0.004, 0.10), STEEL_DARK, facing)
		for i in 7:
			for n in 3:
				var at := foot + facing * Vector3(-0.084 + 0.028 * i, 0.158, -0.03 + 0.03 * n)
				kit.tube(at, at + Vector3.UP * 0.018, 0.010, BRASS, 6)
		return
	kit.box(foot + Vector3.UP * 0.17, Vector3(0.24, 0.024, 0.135), tint.lightened(0.06), facing)
	for x: float in [-0.07, 0.07]:
		kit.tube(foot + facing * Vector3(x, 0.18, 0), foot + facing * Vector3(x, 0.215, 0), 0.006, STEEL, 6)
	kit.tube(foot + facing * Vector3(-0.07, 0.215, 0), foot + facing * Vector3(0.07, 0.215, 0), 0.009, STEEL, 7)


## Boards nailed round four corner posts. An open one has no lid.
static func _crate(kit: Kit, at: Vector3, size: Vector3, turn: float, tint: Color, open := false) -> void:
	var facing := Basis(Vector3.UP, turn)
	kit.box(at - Vector3.UP * (size.y * 0.12 if open else 0.01), Vector3(size.x - 0.05, size.y * (0.72 if open else 0.96), size.z - 0.05), tint.darkened(0.42), facing)
	var rows := maxi(roundi(size.y / 0.13), 2)
	var each := size.y / rows
	for i in rows:
		var y := -size.y * 0.5 + (i + 0.5) * each
		var shade := tint.darkened(0.07 * ((i * 2 + int(size.x * 10.0)) % 3))
		for way: float in [-1.0, 1.0]:
			kit.box(at + facing * Vector3(0, y, way * (size.z * 0.5 - 0.012)), Vector3(size.x, each - 0.014, 0.022), shade, facing)
			kit.box(at + facing * Vector3(way * (size.x * 0.5 - 0.012), y, 0), Vector3(0.022, each - 0.014, size.z - 0.04), shade, facing)
	for x: float in [-1.0, 1.0]:
		for way: float in [-1.0, 1.0]:
			kit.box(at + facing * Vector3(x * (size.x * 0.5 - 0.035), 0, way * (size.z * 0.5 + 0.008)), Vector3(0.07, size.y, 0.022), tint.lightened(0.08), facing)
	if open:
		return
	var boards := maxi(roundi(size.z / 0.14), 2)
	for i in boards:
		kit.box(at + facing * Vector3(0, size.y * 0.5 - 0.008, -size.z * 0.5 + (i + 0.5) * size.z / boards), Vector3(size.x + 0.02, 0.022, size.z / boards - 0.012), tint.lightened(0.04 * (i % 2)), facing)


static func _draw_lights(kit: Kit) -> void:
	kit.tube(Vector3(0.62, 0.968, 0.62), Vector3(0.62, 1.132, 0.62), 0.046, FLAME, 12)
	# Neon tubing round the sign.
	for high: float in [2.165, 2.415]:
		kit.tube(Vector3(-1.13, high, 1.17), Vector3(1.13, high, 1.17), 0.010, NEON, 6)
	for x: float in [-1.13, 1.13]:
		kit.tube(Vector3(x, 2.165, 1.17), Vector3(x, 2.415, 1.17), 0.010, NEON, 6)
