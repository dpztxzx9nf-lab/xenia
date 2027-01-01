extends RefCounted
## The small things that fall out of whatever is opened: hardware, goods, scrap metal, bandages, food, and the
## can of paint that a weapon skin comes in. Each is one merged mesh, made once and shared, a little
## over life size so that it can be seen in grass. They stand on y = 0.

const Kit := preload("res://scripts/map_kit.gd")
const Food := preload("res://scripts/survival/food_catalog.gd")

const COFFEE := Color("A8552F")
const WHISKEY := Color("B8691F")
const AMBER := Color("D98E2B")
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


## `what` as in loot_spill.gd, and `which` food it is. A lot of it is a bigger heap.
static func mesh_of(what: String, which := "", count := 1) -> Mesh:
	var size := clampi(count / 5, 0, 1) if what == "hardware" else (clampi(count / 14, 0, 1) if what == "scrap" else 0)
	var key := "%s/%s/%d" % [what, which, size]
	if not _meshes.has(key):
		var kit := Kit.new()
		kit.ground_shade = false
		match what:
			"hardware": _hardware(kit, size)
			"coffee": _coffee(kit)
			"smokes": _smokes(kit)
			"whiskey": _whiskey(kit)
			"batteries": _batteries(kit)
			"soap": _soap(kit)
			"scrap": _scrap(kit, size)
			"bandage": _bandage(kit)
			"antibiotics": _pills(kit)
			"skin": _spray(kit)
			_: _food(kit, which)
		var holder := Node3D.new()
		_meshes[key] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[key]


## Bolts with their nuts, a hinge and a coil of wire. A lot of it has a motor with it.
static func _hardware(kit: Kit, more: int) -> void:
	for row: Array in [[Vector3(-0.07, 0.016, 0.05), 0.4], [Vector3(0.02, 0.016, 0.09), -0.5], [Vector3(-0.02, 0.04, 0.04), 1.3]]:
		var along := Vector3.RIGHT.rotated(Vector3.UP, row[1])
		var at: Vector3 = row[0]
		kit.tube(at, at + along * 0.11, 0.011, STEEL, 8)
		kit.tube(at - along * 0.014, at, 0.024, STEEL_DARK, 6)
		kit.tube(at + along * 0.07, at + along * 0.086, 0.022, COPPER, 6)
	var turn := Basis(Vector3.UP, -0.35)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(0.1, 0.006, -0.04) + turn * Vector3(side * 0.037, 0, 0), Vector3(0.066, 0.008, 0.12), STEEL, turn, 0.0)
		for z: float in [-0.036, 0.036]:
			kit.tube(Vector3(0.1, 0.01, -0.04) + turn * Vector3(side * 0.042, 0, z), Vector3(0.1, 0.0115, -0.04) + turn * Vector3(side * 0.042, 0, z), 0.009, INK, 8)
	kit.tube(Vector3(0.1, 0.014, -0.04) - turn.z * 0.062, Vector3(0.1, 0.014, -0.04) + turn.z * 0.062, 0.011, STEEL_DARK, 8)
	for i in 3:
		kit.tube(Vector3(-0.09, 0.008 + i * 0.016, -0.06), Vector3(-0.09, 0.022 + i * 0.016, -0.06), 0.06 - 0.003 * i, COPPER.darkened(0.12 * (i % 2)), 18)
	kit.tube(Vector3(-0.09, 0.05, -0.06), Vector3(-0.09, 0.055, -0.06), 0.028, INK, 14)
	if more > 0:
		kit.tube(Vector3(0.0, 0.055, -0.15), Vector3(0.15, 0.055, -0.15), 0.055, STEEL_DARK, 16)
		kit.tube(Vector3(0.15, 0.055, -0.15), Vector3(0.155, 0.055, -0.15), 0.048, STEEL, 16)
		kit.tube(Vector3(0.155, 0.055, -0.15), Vector3(0.2, 0.055, -0.15), 0.011, STEEL, 8)
		kit.box(Vector3(0.07, 0.01, -0.15), Vector3(0.12, 0.02, 0.13), STEEL_DARK, Basis.IDENTITY, 0.0)


## A tin of coffee with its lid on.
static func _coffee(kit: Kit) -> void:
	kit.tube(Vector3.ZERO, Vector3(0, 0.15, 0), 0.06, COFFEE, 20)
	kit.tube(Vector3(0, 0.035, 0), Vector3(0, 0.115, 0), 0.0612, PAPER, 20)
	kit.tube(Vector3(0, 0.05, 0), Vector3(0, 0.1, 0), 0.062, COFFEE.darkened(0.45), 20)
	kit.tube(Vector3(0, 0.15, 0), Vector3(0, 0.168, 0), 0.063, INK, 20)
	kit.tube(Vector3(0, 0.0, 0), Vector3(0, 0.008, 0), 0.062, STEEL, 20)


## Two packs, one on the other, and the upper one is open.
static func _smokes(kit: Kit) -> void:
	for i in 2:
		var turn := Basis(Vector3.UP, [0.3, -0.35][i])
		var at := Vector3(0.0, 0.019 + i * 0.037, 0.0)
		kit.box(at, Vector3(0.1, 0.036, 0.15), CLOTH, turn, 0.003)
		kit.box(at + turn * Vector3(0, 0, -0.045), Vector3(0.102, 0.038, 0.062), RED, turn, 0.003)
		kit.box(at + turn * Vector3(0, 0.0187, 0.03), Vector3(0.05, 0.001, 0.03), COFFEE, turn, 0.0)
		if i == 1:
			for j in 3:
				var from := at + turn * Vector3(-0.027 + j * 0.027, 0, -0.07)
				kit.tube(from, from + turn * Vector3(0, 0, -0.035 - 0.012 * (j % 2)), 0.01, Color("D99A55"), 8)


## A square bottle, two thirds full, with a paper label.
static func _whiskey(kit: Kit) -> void:
	kit.box(Vector3(0, 0.075, 0), Vector3(0.095, 0.15, 0.06), WHISKEY, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.168, 0), Vector3(0.092, 0.04, 0.057), WHISKEY.lightened(0.5), Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.082, 0.031), Vector3(0.07, 0.075, 0.003), PAPER, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.094, 0.033), Vector3(0.05, 0.02, 0.002), INK, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0, 0.185, 0), Vector3(0, 0.225, 0), 0.016, WHISKEY.lightened(0.5), 12)
	kit.tube(Vector3(0, 0.222, 0), Vector3(0, 0.25, 0), 0.02, INK, 12)


## Four big cells, one of them rolled away.
static func _batteries(kit: Kit) -> void:
	for row: Array in [[Vector3(-0.045, 0.03, 0), 0.0], [Vector3(0.018, 0.03, 0), 0.0], [Vector3(-0.013, 0.082, 0), 0.0], [Vector3(0.1, 0.03, 0.02), 0.6]]:
		var along := Vector3.BACK.rotated(Vector3.UP, row[1])
		var at: Vector3 = row[0]
		kit.tube(at - along * 0.06, at + along * 0.025, 0.029, INK, 16)
		kit.tube(at + along * 0.025, at + along * 0.06, 0.029, AMBER, 16)
		kit.tube(at + along * 0.06, at + along * 0.069, 0.011, STEEL, 10)


## Two bars in their paper, and one without.
static func _soap(kit: Kit) -> void:
	kit.box(Vector3(-0.035, 0.022, 0.0), Vector3(0.12, 0.044, 0.08), Color("E9EFEA"), Basis(Vector3.UP, 0.2), 0.008)
	kit.box(Vector3(-0.035, 0.022, 0.0), Vector3(0.045, 0.046, 0.082), Color("5E9C8C"), Basis(Vector3.UP, 0.2), 0.0)
	kit.box(Vector3(-0.02, 0.066, 0.0), Vector3(0.12, 0.044, 0.08), Color("E9EFEA"), Basis(Vector3.UP, -0.25), 0.008)
	kit.box(Vector3(-0.02, 0.066, 0.0), Vector3(0.045, 0.046, 0.082), Color("5E9C8C"), Basis(Vector3.UP, -0.25), 0.0)
	kit.pillow(Vector3(0.1, 0.018, 0.045), Vector3(0.1, 0.036, 0.065), Color("DCE6C8"))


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
