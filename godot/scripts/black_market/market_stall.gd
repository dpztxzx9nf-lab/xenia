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

const WOOD := Color("6B4A30")
const WOOD_DARK := Color("4A3323")
const PLANK := Color("7D5A3B")
const TARP := Color("2C3530")
const TARP_EDGE := Color("222925")
const CLOTH := Color("3A1F24")
const STEEL := Color("565C63")
const STEEL_DARK := Color("2B2F34")
const OLIVE := Color("4B5136")
const BRASS := Color("C79A45")
const FLAME := Color("FFB45A")
const NEON := Color("FF3D6E")

var title := ""

static var _wood: Mesh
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
	_glow = null
	_paint = null
	_shine = null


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
	sign.position = Vector3(0.0, 2.29, 1.075)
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
	# The table: three planks on trestles, with a dark cloth over the front.
	for i in 3:
		kit.box(Vector3(0.20, 0.90, 0.18 + 0.255 * i), Vector3(2.40, 0.05, 0.245), PLANK if i != 1 else PLANK.darkened(0.08))
	for x: float in [-0.88, 1.28]:
		for z: float in [0.14, 0.72]:
			kit.box(Vector3(x, 0.44, z), Vector3(0.08, 0.88, 0.08), WOOD_DARK)
		kit.box(Vector3(x, 0.30, 0.43), Vector3(0.06, 0.07, 0.56), WOOD_DARK)
	kit.box(Vector3(0.20, 0.62, 0.825), Vector3(2.34, 0.58, 0.02), CLOTH)
	for i in 6:
		kit.box(Vector3(-0.80 + 0.40 * i, 0.60, 0.838), Vector3(0.05, 0.54, 0.02), CLOTH.darkened(0.22))
	# Crates at the end of it, and more under the rack.
	_crate(kit, Vector3(-1.26, 0.25, 0.46), Vector3(0.56, 0.50, 0.56), 0.06, WOOD)
	_crate(kit, Vector3(-1.28, 0.70, 0.44), Vector3(0.46, 0.40, 0.46), -0.14, PLANK)
	_crate(kit, Vector3(-0.62, 0.24, -0.26), Vector3(0.80, 0.48, 0.44), 0.0, OLIVE)
	_crate(kit, Vector3(0.62, 0.20, -0.26), Vector3(0.96, 0.40, 0.42), 0.0, WOOD)
	# The rack: a board of slats between two posts, with pegs.
	for x: float in [-1.42, 1.42]:
		kit.box(Vector3(x, 1.18, -0.62), Vector3(0.09, 2.36, 0.09), WOOD_DARK)
	for i in 5:
		kit.box(Vector3(0.0, 0.98 + 0.26 * i, -0.62), Vector3(2.76, 0.21, 0.035), WOOD if i % 2 == 0 else WOOD.darkened(0.12))
	for row in GUNS:
		for x: float in [-0.10, 0.24]:
			kit.box(Vector3(x, float(row[1]) - 0.02, -0.545), Vector3(0.022, 0.022, 0.15), STEEL_DARK)
	# Loose wares hung beside the weapons.
	for i in 3:
		kit.tube(Vector3(0.80 + 0.13 * i, 1.42, -0.57), Vector3(0.80 + 0.13 * i, 1.65, -0.57), 0.024, [STEEL_DARK, STEEL, OLIVE][i], 10)
		kit.box(Vector3(-0.80 - 0.13 * i, 1.53, -0.57), Vector3(0.07, 0.24, 0.035), [STEEL_DARK, OLIVE, STEEL_DARK][i])
	# Two poles in front and a tarp that sags between them.
	for x: float in [-1.50, 1.50]:
		kit.tube(Vector3(x, 0.0, 0.96), Vector3(x, 2.30, 0.96), 0.035, WOOD_DARK, 8)
	var rows: Array[Array] = []
	for line: Array in [[-0.72, 2.44], [0.10, 2.46], [1.06, 2.32]]:
		var row: Array[Vector3] = []
		for i in 7:
			var x := -1.62 + 0.54 * i
			row.append(Vector3(x, float(line[1]) - 0.09 * sin(PI * i / 6.0), line[0]))
		rows.append(row)
	for r in 2:
		for i in 6:
			var tint := TARP if (i + r) % 2 == 0 else TARP.darkened(0.07)
			kit.quad(rows[r][i], rows[r][i + 1], rows[r + 1][i + 1], rows[r + 1][i], Vector3.UP, tint)
			kit.quad(rows[r][i], rows[r][i + 1], rows[r + 1][i + 1], rows[r + 1][i], Vector3.DOWN, TARP_EDGE)
	# The board that the sign is on.
	kit.box(Vector3(0.0, 2.29, 1.05), Vector3(2.30, 0.28, 0.03), STEEL_DARK)
	# On the table: ammunition, a cash tin, a scale and a few parts laid out.
	for i in 3:
		kit.box(Vector3(-0.72 + 0.20 * i, 0.985, 0.30), Vector3(0.16, 0.12, 0.10), OLIVE if i != 1 else BRASS.darkened(0.35))
	kit.box(Vector3(1.10, 0.98, 0.32), Vector3(0.30, 0.11, 0.20), STEEL)
	kit.box(Vector3(1.10, 1.045, 0.32), Vector3(0.08, 0.02, 0.03), STEEL_DARK)
	kit.tube(Vector3(-0.30, 0.950, 0.58), Vector3(-0.08, 0.950, 0.62), 0.022, STEEL_DARK, 10)
	kit.tube(Vector3(0.06, 0.955, 0.60), Vector3(0.24, 0.955, 0.56), 0.028, STEEL, 10)
	for i in 4:
		kit.tube(Vector3(-0.68 + 0.05 * i, 0.925, 0.62), Vector3(-0.68 + 0.05 * i, 0.985, 0.62), 0.012, BRASS, 7)
	# The lantern's frame.
	kit.tube(Vector3(0.62, 0.925, 0.62), Vector3(0.62, 0.965, 0.62), 0.075, STEEL_DARK, 12)
	kit.tube(Vector3(0.62, 1.135, 0.62), Vector3(0.62, 1.190, 0.62), 0.072, STEEL_DARK, 12, 0.020)
	for i in 4:
		var turn := Vector3(0.066, 0, 0).rotated(Vector3.UP, TAU * i / 4.0 + 0.4)
		kit.tube(Vector3(0.62, 0.96, 0.62) + turn, Vector3(0.62, 1.14, 0.62) + turn, 0.005, STEEL_DARK, 5)


static func _crate(kit: Kit, at: Vector3, size: Vector3, turn: float, tint: Color) -> void:
	var facing := Basis(Vector3.UP, turn)
	kit.box(at, size, tint, facing)
	for high: float in [-0.36, 0.36]:
		kit.box(at + Vector3(0, size.y * high, 0), Vector3(size.x + 0.03, size.y * 0.16, size.z + 0.03), tint.darkened(0.2), facing)


static func _draw_lights(kit: Kit) -> void:
	kit.tube(Vector3(0.62, 0.968, 0.62), Vector3(0.62, 1.132, 0.62), 0.046, FLAME, 12)
	# Neon tubing round the sign.
	for high: float in [2.165, 2.415]:
		kit.tube(Vector3(-1.13, high, 1.075), Vector3(1.13, high, 1.075), 0.010, NEON, 6)
	for x: float in [-1.13, 1.13]:
		kit.tube(Vector3(x, 2.165, 1.075), Vector3(x, 2.415, 1.075), 0.010, NEON, 6)
