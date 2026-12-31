extends RefCounted
## The small things that fall out of whatever is opened: money, scrap metal, bandages, food, and the
## can of paint that a weapon skin comes in. Each is one merged mesh, made once and shared, a little
## over life size so that it can be seen in grass. They stand on y = 0.

const Kit := preload("res://scripts/map_kit.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")

const NOTE := Color("7FAE7C")
const NOTE_DARK := Color("4E7A54")
const NOTE_PALE := Color("C9DDBF")
const BAND := Color("E8D9A8")
const STEEL := Color("98A2AC")
const STEEL_DARK := Color("565F69")
const RUST := Color("A9582F")
const COPPER := Color("C0713C")
const CLOTH := Color("F2EFE6")
const CLOTH_SHADE := Color("D8D2C2")
const RED := Color("D0303A")
const INK := Color("23262D")
const PILL_GLASS := Color("C8641E")
const PAPER := Color("EFE6D2")

const DRINKS: Array[String] = ["bottled_water", "canteen"]
const TINS: Array[String] = ["canned_food", "hearty_stew", "vegetable_soup", "herbal_tea", "meat_potatoes"]
const BAGS: Array[String] = ["spiced_jerky", "roast_corn", "baked_potato"]

static var _meshes: Dictionary[String, Mesh] = {}


## `what` as in loot_spill.gd, and `which` food it is. A lot of money is a bigger heap.
static func mesh_of(what: String, which := "", count := 1) -> Mesh:
	var size := clampi(count / 45, 0, 2) if what == "cash" else (clampi(count / 14, 0, 1) if what == "scrap" else 0)
	var key := "%s/%s/%d" % [what, which, size]
	if not _meshes.has(key):
		var kit := Kit.new()
		kit.ground_shade = false
		match what:
			"cash": _cash(kit, size + 1)
			"scrap": _scrap(kit, size)
			"bandage": _bandage(kit)
			"antibiotics": _pills(kit)
			"skin": _spray(kit)
			_: _food(kit, which)
		var holder := Node3D.new()
		_meshes[key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[key]


## Straps of banknotes, thrown on top of each other.
static func _cash(kit: Kit, straps: int) -> void:
	const PLACES: Array[Array] = [
		[Vector3(0, 0, 0), 0.2], [Vector3(0.13, 0, 0.07), -0.7], [Vector3(0.05, 0.034, 0.02), 0.95],
		[Vector3(-0.12, 0, 0.08), 1.3], [Vector3(-0.03, 0.034, 0.07), -0.25],
	]
	for i in [1, 3, 5][straps - 1]:
		var turn := Basis(Vector3.UP, PLACES[i][1])
		var at: Vector3 = PLACES[i][0] + Vector3.UP * 0.017
		kit.box(at, Vector3(0.21, 0.032, 0.092), NOTE_PALE, turn, 0.002)
		kit.box(at + Vector3.UP * 0.0165, Vector3(0.208, 0.002, 0.09), NOTE, turn, 0.0)
		kit.box(at + Vector3.UP * 0.0177, Vector3(0.05, 0.001, 0.056), NOTE_DARK, turn, 0.0)
		for side: float in [-1.0, 1.0]:
			kit.box(at + turn * Vector3(side * 0.083, 0.0177, 0), Vector3(0.018, 0.001, 0.066), NOTE_DARK, turn, 0.0)
		kit.box(at, Vector3(0.036, 0.037, 0.096), BAND, turn, 0.0)


## A cog, a length of pipe, a bent plate and a bolt or two.
static func _scrap(kit: Kit, more: int) -> void:
	_cog(kit, Vector3(-0.05, 0.018, 0.02), 0.075, STEEL)
	kit.tube(Vector3(-0.02, 0.03, -0.09), Vector3(0.17, 0.03, -0.02), 0.022, RUST, 10)
	kit.box(Vector3(0.09, 0.012, 0.075), Vector3(0.15, 0.012, 0.1), STEEL_DARK, Basis(Vector3.UP, 0.5), 0.0)
	kit.box(Vector3(0.12, 0.034, 0.105), Vector3(0.15, 0.012, 0.05), STEEL_DARK, Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, -0.9), 0.0)
	for at: Vector3 in [Vector3(-0.14, 0.012, -0.05), Vector3(0.0, 0.012, 0.13)]:
		kit.tube(at, at + Vector3(0.05, 0, 0.02), 0.009, STEEL, 6)
		kit.tube(at, at + Vector3(-0.014, 0, -0.005), 0.018, STEEL, 6)
	if more > 0:
		_cog(kit, Vector3(-0.15, 0.022, 0.1), 0.055, COPPER)
		kit.tube(Vector3(-0.2, 0.06, 0.0), Vector3(0.06, 0.062, 0.06), 0.016, COPPER, 10)
		kit.box(Vector3(0.0, 0.05, -0.06), Vector3(0.12, 0.05, 0.07), RUST, Basis(Vector3.UP, -0.4), 0.006)


static func _cog(kit: Kit, at: Vector3, wide: float, tint: Color) -> void:
	kit.tube(at - Vector3.UP * 0.014, at + Vector3.UP * 0.014, wide * 0.8, tint, 16)
	for i in 9:
		var turn := Basis(Vector3.UP, i * TAU / 9.0)
		kit.box(at + turn * Vector3(wide * 0.88, 0, 0), Vector3(wide * 0.3, 0.026, wide * 0.3), tint, turn, 0.0)
	kit.tube(at + Vector3.UP * 0.014, at + Vector3.UP * 0.017, wide * 0.3, INK, 12)


## A roll of gauze on its side, with its end hanging loose, by a flat packet with the cross on it.
static func _bandage(kit: Kit) -> void:
	kit.tube(Vector3(-0.05, 0.05, 0), Vector3(0.05, 0.05, 0), 0.05, CLOTH, 18)
	for side: float in [-1.0, 1.0]:
		kit.tube(Vector3(side * 0.05, 0.05, 0), Vector3(side * 0.052, 0.05, 0), 0.033, CLOTH_SHADE, 16)
		kit.tube(Vector3(side * 0.052, 0.05, 0), Vector3(side * 0.053, 0.05, 0), 0.014, INK, 10)
	kit.box(Vector3(0, 0.006, 0.07), Vector3(0.098, 0.006, 0.11), CLOTH, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.12, 0.014, 0.03), Vector3(0.12, 0.028, 0.12), CLOTH, Basis(Vector3.UP, 0.35), 0.006)
	kit.box(Vector3(0.12, 0.029, 0.03), Vector3(0.07, 0.003, 0.024), RED, Basis(Vector3.UP, 0.35), 0.0)
	kit.box(Vector3(0.12, 0.029, 0.03), Vector3(0.024, 0.003, 0.07), RED, Basis(Vector3.UP, 0.35), 0.0)


## An amber bottle with a white cap and a label, and a strip of tablets that lies against it.
static func _pills(kit: Kit) -> void:
	kit.tube(Vector3.ZERO, Vector3(0, 0.115, 0), 0.042, PILL_GLASS, 18)
	kit.tube(Vector3(0, 0.022, 0), Vector3(0, 0.086, 0), 0.0435, CLOTH, 18)
	kit.tube(Vector3(0, 0.062, 0), Vector3(0, 0.076, 0), 0.0442, RED, 18)
	kit.tube(Vector3(0, 0.115, 0), Vector3(0, 0.15, 0), 0.046, CLOTH, 18)
	kit.tube(Vector3(0, 0.15, 0), Vector3(0, 0.152, 0), 0.036, CLOTH_SHADE, 18)
	var turn := Basis(Vector3.UP, 0.5)
	kit.box(Vector3(0.11, 0.005, 0.03), Vector3(0.12, 0.006, 0.075), STEEL, turn, 0.0)
	for i in 8:
		var at := Vector3(0.11, 0.008, 0.03) + turn * Vector3((i % 4 - 1.5) * 0.027, 0, (i / 4 - 0.5) * 0.034)
		kit.tube(at, at + Vector3.UP * 0.007, 0.0095, CLOTH, 10)


static func _food(kit: Kit, which: String) -> void:
	var tint := Food.tint(which)
	if which in DRINKS:
		kit.tube(Vector3(0, 0, 0), Vector3(0, 0.15, 0), 0.036, tint, 14)
		kit.tube(Vector3(0, 0.15, 0), Vector3(0, 0.185, 0), 0.036, tint, 14, 0.014)
		kit.tube(Vector3(0, 0.185, 0), Vector3(0, 0.21, 0), 0.016, Color("F4F6F8"), 10)
		kit.tube(Vector3(0, 0.06, 0), Vector3(0, 0.115, 0), 0.0375, Color("F4F6F8"), 14)
	elif which in TINS:
		kit.tube(Vector3.ZERO, Vector3(0, 0.13, 0), 0.048, STEEL, 18)
		kit.tube(Vector3(0, 0.014, 0), Vector3(0, 0.116, 0), 0.0495, tint, 18)
		kit.tube(Vector3(0, 0.05, 0), Vector3(0, 0.084, 0), 0.0505, PAPER, 18)
		kit.tube(Vector3(0, 0.13, 0), Vector3(0, 0.131, 0), 0.04, STEEL_DARK, 18)
	elif which in BAGS:
		kit.pillow(Vector3(0, 0.03, 0), Vector3(0.17, 0.055, 0.13), tint)
		kit.box(Vector3(0, 0.03, -0.066), Vector3(0.15, 0.006, 0.022), tint.darkened(0.3), Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 0.054, 0.008), Vector3(0.08, 0.008, 0.055), PAPER, Basis.IDENTITY, 0.0)
	else:
		# Whatever grows: a few of them in a heap.
		for at: Vector3 in [Vector3(-0.045, 0.035, 0.0), Vector3(0.045, 0.035, 0.02), Vector3(0.0, 0.035, -0.055), Vector3(0.0, 0.085, 0.0)]:
			kit.pillow(at, Vector3(0.085, 0.07, 0.078), tint.darkened(absf(at.x) * 2.0), Basis(Vector3.UP, at.x * 20.0))


## A spray can with a cap in the colour of what is in it.
static func _spray(kit: Kit) -> void:
	kit.tube(Vector3.ZERO, Vector3(0, 0.17, 0), 0.04, Color("DDE2E8"), 18)
	for band: Array in [[0.03, Color("FF6A2A")], [0.065, Color("3D8BFF")], [0.1, Color("3DDC72")]]:
		kit.tube(Vector3(0, band[0], 0), Vector3(0, float(band[0]) + 0.032, 0), 0.0412, band[1], 18)
	kit.tube(Vector3(0, 0.17, 0), Vector3(0, 0.188, 0), 0.04, STEEL, 18, 0.028)
	kit.tube(Vector3(0, 0.188, 0), Vector3(0, 0.235, 0), 0.029, Color("FF6A2A"), 16)


static func clear() -> void:
	_meshes.clear()
