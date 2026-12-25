extends RefCounted
## The three loot crates of the open world, sculpted from bevelled parts: a military supply
## crate, a med case and an ammo box. Each is a hollow body and a lid of its own.
##
## A body stands on y = 0 with its front to +z. A lid is drawn from its hinge, lying shut
## over +z, so turning it back about x opens it. Meshes are made once and shared.

const Kit := preload("res://scripts/map_kit.gd")

enum Kind { SUPPLY, MED, AMMO }

const TITLES: Array[String] = ["Supply Crate", "Med Case", "Ammo Box"]
## Width, height when shut and depth, handles included: what is solid.
const SIZES: Array[Vector3] = [Vector3(1.36, 0.72, 0.80), Vector3(0.96, 0.54, 0.64), Vector3(0.80, 0.62, 0.48)]
## The hinge line, over the middle of the crate's footprint.
const HINGES: Array[Vector3] = [Vector3(0, 0.55, -0.36), Vector3(0, 0.37, -0.28), Vector3(0, 0.47, -0.19)]
## The light that comes out of each when it opens, and how wide its mouth is.
const GLOWS: Array[Color] = [Color("FFC44D"), Color("7DF0E0"), Color("FFB13D")]
const MOUTHS: Array[Vector2] = [Vector2(1.0, 0.54), Vector2(0.70, 0.40), Vector2(0.54, 0.26)]

const OLIVE := Color("6F8238")
const OLIVE_LIGHT := Color("8A9E48")
const SLATE := Color("3C4A5E")
const AMBER := Color("FFB02E")
const LINER := Color("262D3A")
const CREAM := Color("FFF1D0")
const WHITE := Color("F7F5EF")
const RED := Color("DB2B3B")
const SILVER := Color("B4C0CC")
const ARMY := Color("55692F")
const ARMY_LIGHT := Color("6D8440")
const BRASS := Color("E0A030")
const COPPER := Color("C9652E")

static var _bodies: Dictionary[int, Mesh] = {}
static var _lids: Dictionary[int, Mesh] = {}
static var _paint: StandardMaterial3D


static func body(kind: Kind) -> Mesh:
	if not _bodies.has(kind):
		_bodies[kind] = _made([_supply_body, _med_body, _ammo_body][kind])
	return _bodies[kind]


static func lid(kind: Kind) -> Mesh:
	if not _lids.has(kind):
		_lids[kind] = _made([_supply_lid, _med_lid, _ammo_lid][kind])
	return _lids[kind]


## A clean satin coat over the colours of the mesh.
static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = Kit.painted()
		_paint.roughness = 0.62
		_paint.metallic_specular = 0.35
	return _paint


static func _made(draw: Callable) -> Mesh:
	var kit := Kit.new()
	kit.ground_shade = false
	draw.call(kit)
	var holder := Node3D.new()
	var mesh: Mesh = kit.commit(holder, null)["main"].mesh
	holder.free()
	return mesh


## An open box: a floor and four walls, `thick` through, with a dark lining.
static func _tub(kit: Kit, wide: float, deep: float, low: float, high: float, thick: float, tint: Color, lining: Color) -> void:
	var middle := (low + high) * 0.5
	kit.box(Vector3(0, low + 0.03, 0), Vector3(wide - 0.02, 0.06, deep - 0.02), lining)
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(0, middle, way * (deep - thick) * 0.5), Vector3(wide, high - low, thick), tint)
		kit.box(Vector3(way * (wide - thick) * 0.5, middle, 0), Vector3(thick, high - low, deep - thick * 2.0), tint)
		kit.box(Vector3(0, middle, way * (deep * 0.5 - thick - 0.008)), Vector3(wide - thick * 2.0, high - low - 0.02, 0.016), lining)
		kit.box(Vector3(way * (wide * 0.5 - thick - 0.008), middle, 0), Vector3(0.016, high - low - 0.02, deep - thick * 2.0), lining)


# The supply crate

static func _supply_body(kit: Kit) -> void:
	for x: float in [-0.38, 0.38]:
		kit.box(Vector3(x, 0.045, 0), Vector3(0.18, 0.09, 0.72), SLATE, Basis.IDENTITY, 0.0)
	_tub(kit, 1.16, 0.68, 0.07, 0.54, 0.07, OLIVE, LINER)
	# A padded tray to lay things in.
	kit.box(Vector3(0, 0.2, 0), Vector3(1.0, 0.14, 0.5), SLATE.darkened(0.25))
	for x: float in [-0.17, 0.17]:
		kit.box(Vector3(x, 0.3, 0), Vector3(0.035, 0.1, 0.5), AMBER.darkened(0.12))
	for way: float in [-1.0, 1.0]:
		# Rails round the foot and the mouth.
		kit.box(Vector3(0, 0.12, way * 0.345), Vector3(1.18, 0.09, 0.05), SLATE)
		kit.box(Vector3(0, 0.505, way * 0.345), Vector3(1.18, 0.07, 0.05), OLIVE_LIGHT)
		kit.box(Vector3(way * 0.585, 0.12, 0), Vector3(0.05, 0.09, 0.7), SLATE)
		kit.box(Vector3(way * 0.585, 0.505, 0), Vector3(0.05, 0.07, 0.7), OLIVE_LIGHT)
		for x: float in [-1.0, 1.0]:
			kit.box(Vector3(x * 0.555, 0.3, way * 0.315), Vector3(0.13, 0.49, 0.13), SLATE, Basis.IDENTITY, 0.028)
			kit.box(Vector3(x * 0.33, 0.31, way * 0.36), Vector3(0.12, 0.47, 0.04), SLATE)
			for y: float in [0.14, 0.4]:
				kit.tube(Vector3(x * 0.555, y, way * 0.375), Vector3(x * 0.555, y, way * 0.394), 0.022, SILVER, 8)
		# Pressed ribs between the straps.
		for x: float in [-0.445, 0.445]:
			kit.box(Vector3(x, 0.31, way * 0.35), Vector3(0.05, 0.27, 0.03), OLIVE_LIGHT)
		# A folding handle on each end.
		for z: float in [-0.13, 0.13]:
			kit.box(Vector3(way * 0.61, 0.35, z), Vector3(0.06, 0.1, 0.06), SLATE.lightened(0.12))
			kit.tube(Vector3(way * 0.625, 0.35, z), Vector3(way * 0.662, 0.29, z), 0.018, AMBER, 8)
		kit.tube(Vector3(way * 0.662, 0.29, -0.145), Vector3(way * 0.662, 0.29, 0.145), 0.022, AMBER, 8)
		for y: float in [0.2, 0.42]:
			kit.box(Vector3(way * 0.585, y, 0), Vector3(0.03, 0.035, 0.44), OLIVE_LIGHT)
	# The front: a cream plate with two chevrons, and the catches the latches close on.
	kit.box(Vector3(0, 0.31, 0.348), Vector3(0.46, 0.24, 0.03), CREAM)
	for x: float in [-0.07, 0.07]:
		for up: float in [-1.0, 1.0]:
			kit.box(Vector3(x, 0.31 + up * 0.037, 0.368), Vector3(0.042, 0.105, 0.016), OLIVE.darkened(0.28), Basis(Vector3.BACK, up * 0.7))
	for x: float in [-0.33, 0.33]:
		kit.box(Vector3(x, 0.43, 0.388), Vector3(0.14, 0.11, 0.03), AMBER)
		kit.box(Vector3(x, 0.43, 0.408), Vector3(0.07, 0.05, 0.02), AMBER.darkened(0.35))


static func _supply_lid(kit: Kit) -> void:
	var z := 0.36
	kit.box(Vector3(0, 0.055, z), Vector3(1.2, 0.11, 0.72), OLIVE, Basis.IDENTITY, 0.032)
	kit.box(Vector3(0, 0.12, z), Vector3(0.52, 0.045, 0.52), OLIVE_LIGHT)
	kit.box(Vector3(0, 0.146, z), Vector3(0.4, 0.014, 0.4), OLIVE)
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * 0.33, 0.075, z), Vector3(0.12, 0.125, 0.765), SLATE, Basis.IDENTITY, 0.02)
		kit.box(Vector3(x * 0.475, 0.115, z), Vector3(0.07, 0.03, 0.5), OLIVE_LIGHT)
		for far: float in [-1.0, 1.0]:
			kit.box(Vector3(x * 0.555, 0.06, z + far * 0.315), Vector3(0.14, 0.135, 0.14), SLATE, Basis.IDENTITY, 0.028)
		# Latches over the lip, and the hinge knuckles behind.
		kit.box(Vector3(x * 0.33, 0.05, z + 0.398), Vector3(0.12, 0.09, 0.034), AMBER)
		kit.box(Vector3(x * 0.33, -0.025, z + 0.408), Vector3(0.085, 0.1, 0.03), AMBER.lightened(0.18))
		kit.tube(Vector3(x * 0.33 - 0.09, 0.0, 0.0), Vector3(x * 0.33 + 0.09, 0.0, 0.0), 0.034, SILVER, 10)
	# The lining, seen when it stands open.
	kit.box(Vector3(0, -0.006, z), Vector3(1.02, 0.02, 0.54), LINER)
	for x: float in [-0.3, 0.3]:
		kit.box(Vector3(x, -0.02, z), Vector3(0.05, 0.018, 0.5), AMBER.darkened(0.12))
	kit.box(Vector3(0, -0.02, z), Vector3(0.3, 0.018, 0.2), CREAM)


# The med case

static func _cross(kit: Kit, at: Vector3, turn: Basis, reach: float, bar: float, deep: float, tint: Color) -> void:
	kit.box(at, Vector3(reach, bar, deep), tint, turn, 0.0)
	kit.box(at, Vector3(bar, reach, deep), tint, turn, 0.0)


static func _med_body(kit: Kit) -> void:
	for x: float in [-0.3, 0.3]:
		kit.box(Vector3(x, 0.03, 0), Vector3(0.14, 0.06, 0.5), SLATE)
	_tub(kit, 0.86, 0.54, 0.04, 0.365, 0.07, WHITE, Color("9FE3DC"))
	kit.box(Vector3(0, 0.13, 0), Vector3(0.7, 0.1, 0.38), Color("DDF5F1"))
	for x: float in [-0.22, 0.0, 0.22]:
		kit.box(Vector3(x, 0.2, -0.05), Vector3(0.16, 0.1, 0.2), [RED, WHITE, Color("3FB8AE")][roundi(x / 0.22) + 1])
	for way: float in [-1.0, 1.0]:
		kit.box(Vector3(0, 0.09, way * 0.27), Vector3(0.84, 0.07, 0.024), RED)
		kit.box(Vector3(way * 0.43, 0.09, 0), Vector3(0.024, 0.07, 0.5), RED)
		kit.box(Vector3(0, 0.345, way * 0.272), Vector3(0.84, 0.045, 0.03), SILVER)
		kit.box(Vector3(way * 0.432, 0.345, 0), Vector3(0.03, 0.045, 0.52), SILVER)
		for x: float in [-1.0, 1.0]:
			kit.box(Vector3(x * 0.4, 0.205, way * 0.24), Vector3(0.115, 0.33, 0.115), RED, Basis.IDENTITY, 0.034)
	# A cross sunk in a round plate on the front, over a folding handle.
	kit.tube(Vector3(0, 0.235, 0.262), Vector3(0, 0.235, 0.284), 0.098, RED, 24)
	_cross(kit, Vector3(0, 0.235, 0.287), Basis.IDENTITY, 0.125, 0.042, 0.012, WHITE)
	for x: float in [-0.25, 0.25]:
		kit.box(Vector3(x, 0.3, 0.29), Vector3(0.085, 0.07, 0.03), SILVER)
	for way: float in [-1.0, 1.0]:
		for z: float in [-0.09, 0.09]:
			kit.tube(Vector3(way * 0.435, 0.25, z), Vector3(way * 0.472, 0.22, z), 0.015, SLATE, 8)
		kit.tube(Vector3(way * 0.472, 0.22, -0.1), Vector3(way * 0.472, 0.22, 0.1), 0.02, SLATE, 8)


static func _med_lid(kit: Kit) -> void:
	var z := 0.28
	kit.box(Vector3(0, 0.065, z), Vector3(0.88, 0.13, 0.56), WHITE, Basis.IDENTITY, 0.045)
	for x: float in [-1.0, 1.0]:
		for far: float in [-1.0, 1.0]:
			kit.box(Vector3(x * 0.4, 0.06, z + far * 0.24), Vector3(0.12, 0.13, 0.12), RED, Basis.IDENTITY, 0.034)
		kit.box(Vector3(x * 0.25, 0.03, z + 0.294), Vector3(0.075, 0.1, 0.03), SILVER.lightened(0.2))
		kit.tube(Vector3(x * 0.25 - 0.06, 0, 0), Vector3(x * 0.25 + 0.06, 0, 0), 0.026, SILVER, 10)
	# The emblem: a red dish with a raised rim, and a white cross down inside it.
	var flat := Basis(Vector3.RIGHT, PI * 0.5)
	for i in 24:
		var turn := Basis(Vector3.UP, TAU * i / 24.0)
		kit.box(Vector3(0, 0.142, z) + turn * Vector3(0, 0, 0.205), Vector3(0.056, 0.03, 0.03), WHITE, turn, 0.0)
	kit.tube(Vector3(0, 0.12, z), Vector3(0, 0.134, z), 0.195, RED, 24)
	_cross(kit, Vector3(0, 0.137, z), flat, 0.27, 0.09, 0.012, WHITE)
	kit.box(Vector3(0, -0.006, z), Vector3(0.72, 0.02, 0.4), Color("9FE3DC"))
	_cross(kit, Vector3(0, -0.02, z), flat, 0.2, 0.066, 0.016, RED)


# The ammo box

static func _ammo_body(kit: Kit) -> void:
	_tub(kit, 0.68, 0.38, 0.0, 0.465, 0.05, ARMY, LINER)
	kit.box(Vector3(0, 0.035, 0), Vector3(0.72, 0.07, 0.42), SLATE)
	# Belts of rounds, noses up.
	kit.box(Vector3(0, 0.2, 0), Vector3(0.56, 0.2, 0.26), SLATE.darkened(0.3))
	for i in 7:
		for z: float in [-0.075, 0.0, 0.075]:
			var foot := Vector3(-0.225 + i * 0.075, 0.28, z)
			kit.tube(foot, foot + Vector3(0, 0.07, 0), 0.028, BRASS, 8)
			kit.tube(foot + Vector3(0, 0.07, 0), foot + Vector3(0, 0.125, 0), 0.024, COPPER, 8, 0.005)
	for way: float in [-1.0, 1.0]:
		# Stamped ribs: one frame pressed out of each side.
		kit.box(Vector3(0, 0.43, way * 0.195), Vector3(0.7, 0.045, 0.026), BRASS)
		kit.box(Vector3(way * 0.345, 0.43, 0), Vector3(0.026, 0.045, 0.4), BRASS)
		for y: float in [0.115, 0.375]:
			kit.box(Vector3(0, y, way * 0.196), Vector3(0.58, 0.03, 0.022), ARMY_LIGHT)
		for x: float in [-1.0, 1.0]:
			kit.box(Vector3(x * 0.275, 0.245, way * 0.196), Vector3(0.03, 0.25, 0.022), ARMY_LIGHT)
			kit.box(Vector3(x * 0.32, 0.24, way * 0.17), Vector3(0.1, 0.38, 0.1), ARMY.darkened(0.16), Basis.IDENTITY, 0.026)
		kit.box(Vector3(way * 0.345, 0.17, 0), Vector3(0.022, 0.03, 0.24), ARMY_LIGHT)
		kit.box(Vector3(way * 0.345, 0.32, 0), Vector3(0.022, 0.03, 0.24), ARMY_LIGHT)
	# Three rounds in relief on the front, either side of the clasp's plate.
	for x: float in [-0.19, -0.13, 0.13, 0.19]:
		var foot := Vector3(x, 0.16, 0.2)
		kit.tube(foot, foot + Vector3(0, 0.1, 0), 0.022, BRASS, 8)
		kit.tube(foot + Vector3(0, 0.1, 0), foot + Vector3(0, 0.16, 0), 0.019, CREAM, 8, 0.004)
	kit.box(Vector3(0, 0.3, 0.205), Vector3(0.13, 0.18, 0.03), SLATE)
	kit.box(Vector3(0, 0.25, 0.225), Vector3(0.075, 0.04, 0.03), SILVER)


static func _ammo_lid(kit: Kit) -> void:
	var z := 0.19
	kit.box(Vector3(0, 0.045, z), Vector3(0.74, 0.1, 0.44), ARMY_LIGHT, Basis.IDENTITY, 0.03)
	kit.box(Vector3(0, 0.1, z), Vector3(0.52, 0.02, 0.26), ARMY)
	kit.box(Vector3(0, 0.005, z), Vector3(0.75, 0.03, 0.45), BRASS)
	# The carrying handle, standing over the lid.
	for x: float in [-1.0, 1.0]:
		kit.box(Vector3(x * 0.17, 0.115, z), Vector3(0.05, 0.05, 0.09), SLATE)
		kit.tube(Vector3(x * 0.17, 0.12, z), Vector3(x * 0.13, 0.185, z), 0.016, SILVER, 8)
	kit.tube(Vector3(-0.135, 0.185, z), Vector3(0.135, 0.185, z), 0.026, SLATE, 10)
	# The clasp hangs over the front.
	kit.box(Vector3(0, 0.03, z + 0.228), Vector3(0.12, 0.07, 0.03), SILVER)
	kit.box(Vector3(0, -0.075, z + 0.236), Vector3(0.07, 0.19, 0.026), SILVER.lightened(0.2))
	kit.tube(Vector3(-0.28, 0, 0), Vector3(0.28, 0, 0), 0.024, SLATE, 10)
	kit.box(Vector3(0, -0.012, z), Vector3(0.56, 0.02, 0.27), LINER)
	kit.box(Vector3(0, -0.026, z), Vector3(0.3, 0.014, 0.05), BRASS)


static func clear() -> void:
	_bodies.clear()
	_lids.clear()
	_paint = null
