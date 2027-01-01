extends RefCounted
## The red fuel can, the repair kit and a bundle of raw salvage, each one merged mesh in satin paint, made once and shared.
## They stand on y = 0 with their broad front to +z.

const Kit := preload("res://scripts/map_kit.gd")
const CarParts := preload("res://scripts/vehicle_gear/car_parts.gd")
const CarMeshes := preload("res://scripts/vehicle_gear/car_part_meshes.gd")
const Gadgets := preload("res://scripts/field_gear/gear_meshes.gd")

const RED := Color("C22A1F")
const RED_LIGHT := Color("D9402F")
const RED_DARK := Color("8E1A13")
const INK := Color("23262D")
const STEEL := Color("9AA5B1")
const CREAM := Color("F2E6C8")
const TEAL := Color("1E6F78")
const TEAL_DARK := Color("154E56")
const YELLOW := Color("E2A91F")
const RUST := Color("A9502C")
const WOOD := Color("A87B48")
const CANVAS := Color("7C7A52")
const RUST_DARK := Color("6E3420")

const SIZES := {"fuel_can": Vector3(0.36, 0.52, 0.19), "repair_kit": Vector3(0.50, 0.34, 0.26), "salvage": Vector3(0.66, 0.34, 0.5), "bundle": Vector3(0.39, 0.2, 0.24)}

static var _meshes: Dictionary[String, Mesh] = {}
static var _coat: ShaderMaterial


## Painted pressed steel: a soft sheen, no mirror and no light of its own.
static func paint() -> ShaderMaterial:
	if _coat == null:
		_coat = WorldStyle.loose(0.46, 0.12)
	return _coat


static func mesh_of(item: String) -> Mesh:
	if CarParts.is_item(item):
		return CarMeshes.loose(CarParts.of_item(item))
	if GunParts.is_item(item):
		return WeaponBuild.Attachments.loose(GunParts.part_of(item))
	if AmmoTypes.is_item(item):
		item = AmmoTypes.look_of(item)
	if not _meshes.has(item):
		var kit := Kit.new()
		kit.ground_shade = false
		if item == "fuel_can":
			_draw_can(kit)
		elif item == "salvage":
			_draw_salvage(kit)
		elif item in ["barricade", "roadblock"]:
			_draw_planks(kit, item == "roadblock")
		elif item in ["steel", "ingot"]:
			_draw_bars(kit, YELLOW if item == "ingot" else STEEL)
		elif item == "bundle":
			_draw_bundle(kit)
		elif item == "marine_part":
			_draw_propeller(kit)
		elif item == "parcel":
			_draw_parcel(kit)
		elif item == "town_corn":
			_draw_sack(kit)
		elif item == "town_fish":
			_draw_fish_box(kit)
		elif item == "town_water":
			_draw_milk_can(kit)
		elif item == "medicine":
			_draw_medicine(kit)
		elif item == "keepsake":
			_draw_keepsake(kit)
		elif item.begins_with(AmmoTypes.PREFIX):
			_draw_rounds(kit, item)
		elif item.begins_with("book_"):
			_draw_book(kit, item)
		elif item in Gadgets.IDS:
			Gadgets.draw(kit, item)
		elif item == "envelopes":
			preload("res://scripts/missions/town_props.gd").draw_box(kit)
		elif item == "horn_reed":
			preload("res://scripts/missions/coast_props.gd").draw_reed(kit)
		elif item == "marble":
			preload("res://scripts/missions/den_props.gd").draw_envelope(kit)
		elif item == "dog_tags":
			preload("res://scripts/missions/gate_props.gd").draw_tags(kit)
		elif item == "vet_kit":
			preload("res://scripts/missions/gate_props.gd").draw_bag(kit)
		elif item == "headset":
			preload("res://scripts/missions/vigil_props.gd").draw_headset(kit)
		else:
			_draw_kit(kit)
		var holder := Node3D.new()
		_meshes[item] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[item]


static func make(item: String) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh_of(item)
	if not GunParts.is_item(item):  # Those have their paint with them.
		shown.material_override = CarMeshes.coat() if CarParts.is_item(item) else paint()
	return shown


## A jerry can: a slab with rounded edges, a cross pressed into each side, three bars to carry
## it by, and the spout at one shoulder.
static func _draw_can(kit: Kit) -> void:
	kit.box(Vector3(0, 0.205, 0), Vector3(0.34, 0.39, 0.165), RED, Basis.IDENTITY, 0.035)
	# The welded seam round the middle, and the foot.
	kit.box(Vector3(0, 0.205, 0), Vector3(0.356, 0.36, 0.014), RED_DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.012, 0), Vector3(0.29, 0.024, 0.13), RED_DARK, Basis.IDENTITY, 0.0)
	for face: float in [-1.0, 1.0]:
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(0, 0.205, face * 0.083), Vector3(0.36, 0.03, 0.014), RED_LIGHT, Basis(Vector3.BACK, way * 0.86), 0.0)
		kit.box(Vector3(0, 0.205, face * 0.088), Vector3(0.105, 0.105, 0.012), CREAM, Basis(Vector3.BACK, PI * 0.25), 0.0)
		# A drop of fuel on the plate.
		kit.box(Vector3(0, 0.196, face * 0.095), Vector3(0.036, 0.036, 0.006), INK, Basis(Vector3.BACK, PI * 0.25), 0.0)
		kit.box(Vector3(0, 0.222, face * 0.095), Vector3(0.012, 0.034, 0.006), INK, Basis.IDENTITY, 0.0)
	# The shoulder slopes up to the spout.
	kit.box(Vector3(-0.02, 0.405, 0), Vector3(0.24, 0.035, 0.125), RED_DARK, Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 0.0, 1.0]:
		var z := side * 0.047
		kit.tube(Vector3(-0.105, 0.475, z), Vector3(0.055, 0.475, z), 0.0115, RED_LIGHT, 8)
		kit.tube(Vector3(-0.115, 0.4, z), Vector3(-0.105, 0.475, z), 0.0115, RED_LIGHT, 8)
		kit.tube(Vector3(0.065, 0.4, z), Vector3(0.055, 0.475, z), 0.0115, RED_LIGHT, 8)
	var neck := Vector3(0.115, 0.375, 0)
	var lean := Vector3(0.42, 1.0, 0).normalized()
	kit.tube(neck, neck + lean * 0.075, 0.036, RED_DARK, 14)
	kit.tube(neck + lean * 0.075, neck + lean * 0.118, 0.041, INK, 14)
	kit.box(neck + lean * 0.126, Vector3(0.075, 0.012, 0.022), STEEL, Basis(Vector3.BACK, -0.4), 0.0)
	kit.tube(neck + lean * 0.05 + Vector3(-0.045, 0, -0.03), neck + lean * 0.05 + Vector3(-0.045, 0, 0.03), 0.008, STEEL, 6)


## Boards for a barricade, or rails for a roadblock, tied up in a bundle.
static func _draw_planks(kit: Kit, metal: bool) -> void:
	for i in 6:
		var tint := (STEEL if metal else WOOD).darkened(0.09 * (i % 3))
		var at := Vector3(0.012 * sin(i * 2.1), 0.028 + 0.05 * (i / 2), -0.075 + 0.15 * (i % 2))
		kit.box(at, Vector3(0.92, 0.044, 0.138), tint, Basis(Vector3.UP, 0.02 * sin(i * 1.7)), 0.004)
	for x: float in [-0.27, 0.27]:
		kit.box(Vector3(x, 0.079, 0), Vector3(0.036, 0.164, 0.305), INK, Basis.IDENTITY, 0.0)
	for x: float in [-0.4, 0.4]:
		for z: float in [-0.075, 0.075]:
			kit.tube(Vector3(x, 0.15, z), Vector3(x, 0.156, z), 0.01, INK, 6)


## Three cast bars, two below and one across them.
static func _draw_bars(kit: Kit, tint: Color) -> void:
	for row: Array in [[Vector3(0, 0.032, -0.055), 0.0], [Vector3(0, 0.032, 0.055), 0.03], [Vector3(0, 0.092, 0), 0.35]]:
		var turn := Basis(Vector3.UP, row[1])
		kit.box(row[0], Vector3(0.3, 0.058, 0.092), tint, turn, 0.014)
		kit.box((row[0] as Vector3) + Vector3.UP * 0.03, Vector3(0.12, 0.004, 0.04), tint.darkened(0.25), turn, 0.0)


## A canvas roll strapped round two magazines, with a dressing tied on top.
static func _draw_bundle(kit: Kit) -> void:
	kit.box(Vector3(0, 0.075, 0), Vector3(0.36, 0.13, 0.22), CANVAS, Basis.IDENTITY, 0.045)
	kit.box(Vector3(0, 0.142, 0), Vector3(0.30, 0.016, 0.18), CANVAS.lightened(0.1), Basis.IDENTITY, 0.006)
	for side: float in [-1.0, 1.0]:
		# The rolled ends, and a strap with its buckle.
		kit.tube(Vector3(side * 0.165, 0.075, 0), Vector3(side * 0.19, 0.075, 0), 0.056, CANVAS.darkened(0.18), 14)
		kit.tube(Vector3(side * 0.186, 0.075, 0), Vector3(side * 0.194, 0.075, 0), 0.03, CANVAS.darkened(0.35), 12)
		kit.box(Vector3(side * 0.095, 0.075, 0), Vector3(0.032, 0.142, 0.232), INK, Basis.IDENTITY, 0.02)
		kit.box(Vector3(side * 0.095, 0.1, 0.119), Vector3(0.046, 0.04, 0.012), STEEL, Basis.IDENTITY, 0.004)
		# A magazine under each strap, its top round showing.
		var lean := Basis(Vector3.UP, side * 0.09)
		kit.box(Vector3(side * 0.045, 0.165, -0.045), Vector3(0.15, 0.03, 0.062), INK, lean, 0.006)
		kit.tube(Vector3(side * 0.045, 0.168, -0.045) + lean * Vector3(side * 0.07, 0, 0), Vector3(side * 0.045, 0.168, -0.045) + lean * Vector3(side * 0.1, 0, 0), 0.009, YELLOW, 8, 0.004)
	kit.box(Vector3(0, 0.172, 0.05), Vector3(0.12, 0.045, 0.085), CREAM, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.196, 0.05), Vector3(0.05, 0.004, 0.016), RED, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.196, 0.05), Vector3(0.016, 0.004, 0.05), RED, Basis.IDENTITY, 0.0)


## A book lying on its back cover, a little askew in its boards. Each has its own look from a few steps away.
static func _draw_book(kit: Kit, item: String) -> void:
	var cover: Color = {"book_guns": Color("7A2E22"), "book_cars": Color("2F5C77"), "book_locks": Color("2B2A2E")}[item]
	var tall := 0.05 if item == "book_guns" else 0.034
	var size := Vector2(0.2, 0.28) if item != "book_locks" else Vector2(0.15, 0.22)
	kit.box(Vector3(0, 0.004, 0), Vector3(size.x, 0.008, size.y), cover, Basis.IDENTITY, 0.003)
	kit.box(Vector3(0.004, tall * 0.5 + 0.004, 0), Vector3(size.x - 0.016, tall - 0.004, size.y - 0.014), CREAM.darkened(0.06), Basis.IDENTITY, 0.002)
	var lid := Basis(Vector3.BACK, 0.03)
	kit.box(Vector3(0, tall + 0.008, 0), Vector3(size.x, 0.008, size.y), cover.lightened(0.05), lid, 0.003)
	kit.box(Vector3(-size.x * 0.5, tall * 0.5 + 0.005, 0), Vector3(0.012, tall + 0.008, size.y), cover.darkened(0.2), Basis.IDENTITY, 0.005)
	var top := tall + 0.0125
	match item:
		"book_guns":
			for z: float in [-0.085, 0.085]:
				kit.box(Vector3(0.0, top, z), Vector3(0.15, 0.002, 0.008), YELLOW, lid, 0.0)
			kit.box(Vector3(0.0, top, -0.03), Vector3(0.12, 0.002, 0.03), YELLOW, lid, 0.0)
			kit.box(Vector3(0.0, top, 0.03), Vector3(0.05, 0.002, 0.05), YELLOW.darkened(0.2), lid, 0.0)
		"book_cars":
			kit.box(Vector3(0.0, top, -0.07), Vector3(0.15, 0.002, 0.06), CREAM, lid, 0.0)
			kit.box(Vector3(0.0, top, 0.05), Vector3(0.13, 0.002, 0.035), RED_LIGHT, lid, 0.0)
			kit.box(Vector3(0.01, top, 0.022), Vector3(0.07, 0.002, 0.022), RED_LIGHT, lid, 0.0)
			for x: float in [-0.04, 0.04]:
				kit.tube(Vector3(x, top - 0.001, 0.072), Vector3(x, top + 0.002, 0.072), 0.014, INK, 12)
		_:
			# A pencil under a rubber band.
			kit.box(Vector3(0.045, top - 0.002, 0), Vector3(0.007, 0.006, size.y + 0.004), RED_DARK, lid, 0.0)
			kit.tube(Vector3(-0.02, top + 0.004, -0.08), Vector3(0.0, top + 0.005, 0.07), 0.004, YELLOW, 6)
			kit.box(Vector3(-0.01, top, 0.0), Vector3(0.07, 0.002, 0.045), CREAM, lid, 0.0)


## A ship's propeller of bronze lying on its hub.
static func _draw_propeller(kit: Kit) -> void:
	const BRONZE := Color("B98A3E")
	kit.tube(Vector3.ZERO, Vector3(0, 0.13, 0), 0.055, BRONZE, 16, 0.036)
	kit.tube(Vector3(0, 0.13, 0), Vector3(0, 0.15, 0), 0.026, STEEL, 6)
	for i in 3:
		var turn := Basis(Vector3.UP, i * TAU / 3.0)
		kit.pillow(turn * Vector3(0.135, 0.065, 0.02), Vector3(0.19, 0.022, 0.15), BRONZE.lightened(0.06 * i), turn * Basis(Vector3.RIGHT, 0.5))


## A steel toolbox with a wrench strapped across the lid.
static func _draw_kit(kit: Kit) -> void:
	kit.box(Vector3(0, 0.105, 0), Vector3(0.48, 0.19, 0.235), TEAL, Basis.IDENTITY, 0.025)
	kit.box(Vector3(0, 0.012, 0), Vector3(0.44, 0.024, 0.2), INK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.205, 0), Vector3(0.5, 0.018, 0.25), INK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.236, 0), Vector3(0.48, 0.05, 0.235), TEAL_DARK, Basis.IDENTITY, 0.02)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.15, 0.2, 0.122), Vector3(0.045, 0.07, 0.016), STEEL, Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 0.115, 0.285, 0), Vector3(0.022, 0.07, 0.03), STEEL, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(-0.13, 0.32, 0), Vector3(0.13, 0.32, 0), 0.014, INK, 10)
	kit.box(Vector3(0, 0.105, 0.119), Vector3(0.12, 0.075, 0.01), YELLOW, Basis.IDENTITY, 0.0)
	# A wrench, drawn on the plate.
	kit.box(Vector3(0, 0.105, 0.126), Vector3(0.07, 0.014, 0.006), INK, Basis(Vector3.BACK, 0.6), 0.0)
	for side: float in [-1.0, 1.0]:
		var end := Basis(Vector3.BACK, 0.6) * Vector3(side * 0.036, 0, 0) + Vector3(0, 0.105, 0.126)
		kit.box(end, Vector3(0.022, 0.028, 0.006), INK, Basis(Vector3.BACK, 0.6), 0.0)
	kit.tube(Vector3(-0.17, 0.27, -0.075), Vector3(0.17, 0.27, -0.075), 0.011, STEEL, 8)
	kit.box(Vector3(0.18, 0.27, -0.075), Vector3(0.05, 0.018, 0.045), STEEL, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.18, 0.27, -0.075), Vector3(0.05, 0.018, 0.045), STEEL, Basis.IDENTITY, 0.0)


const BRASS := Color("C79A45")
const COPPER := Color("B86B3C")
## The tip and the label of each kind of round, as makers colour them.
const TIPS := {"hp": Color("C2382E"), "ap": Color("22252A"), "sub": Color("3F7FC4"), "slug": Color("2F7A4C")}


## An open carton with rows of cartridges standing in it, and one laid in front. `item` is the look
## of ammo_types.gd, such as "rounds_rifle_ap".
static func _draw_rounds(kit: Kit, item: String) -> void:
	var look := item.get_slice("_", 1)
	var kind := item.get_slice("_", 2)
	var card := Color("B59A6E")
	var label: Color = TIPS[kind]
	var tall: float = {"pistol": 0.085, "rifle": 0.13, "shell": 0.12}[look]
	kit.box(Vector3(0, tall * 0.5, 0), Vector3(0.27, tall, 0.17), card, Basis.IDENTITY, 0.006)
	kit.box(Vector3(0, tall * 0.5, 0.001), Vector3(0.274, tall * 0.5, 0.172), label, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.055, tall * 0.5, 0.0875), Vector3(0.09, tall * 0.22, 0.002), Color("F1EBDC"), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, tall + 0.001, 0), Vector3(0.245, 0.004, 0.145), card.darkened(0.55), Basis.IDENTITY, 0.0)
	# The lid, folded back.
	kit.box(Vector3(0, tall + 0.035, -0.105), Vector3(0.27, 0.006, 0.09), card.lightened(0.08), Basis(Vector3.RIGHT, 1.05), 0.0)
	var across := 4 if look == "shell" else 6
	var deep := 2 if look == "shell" else 3
	for i in across:
		for k in deep:
			var at := Vector3(lerpf(-0.1, 0.1, float(i) / (across - 1)), tall - 0.01, lerpf(-0.048, 0.048, float(k) / (deep - 1)))
			_draw_one(kit, look, kind, at, Vector3.UP)
	_draw_one(kit, look, kind, Vector3(-0.1, 0.02, 0.135), Vector3(0.97, 0.0, 0.24).normalized(), true)


# One cartridge, from its foot. Those in a carton only show the upper half.
static func _draw_one(kit: Kit, look: String, kind: String, foot: Vector3, way: Vector3, whole := false) -> void:
	var tip: Color = TIPS[kind]
	if look == "shell":
		var wide := 0.024
		kit.tube(foot, foot + way * 0.03, wide * 1.06, BRASS, 12)
		kit.tube(foot + way * 0.03, foot + way * (0.11 if whole else 0.05), wide, tip, 12)
		return
	var wide := 0.0135 if look == "pistol" else 0.0145
	var case := (0.05 if look == "pistol" else 0.085) if whole else 0.022
	var nose := 0.028 if look == "pistol" else 0.045
	kit.tube(foot, foot + way * case, wide, BRASS, 10)
	if whole:
		kit.tube(foot, foot + way * 0.006, wide * 1.12, BRASS.darkened(0.2), 10)
	var neck := foot + way * case
	var ball := wide * (0.86 if look == "pistol" else 0.66)
	if look == "rifle":
		kit.tube(neck, neck + way * 0.01, wide, BRASS, 10, ball)
		neck += way * 0.01
	# A hollow point is cut off flat with a hole in it; the others run out to a tip in their colour.
	kit.tube(neck, neck + way * nose * 0.55, ball, COPPER, 10, ball * (0.86 if kind == "hp" else 0.74))
	if kind == "hp":
		kit.tube(neck + way * nose * 0.55, neck + way * nose * 0.72, ball * 0.86, tip, 10, ball * 0.62)
		kit.tube(neck + way * nose * 0.70, neck + way * nose * 0.725, ball * 0.36, INK, 8)
	else:
		kit.tube(neck + way * nose * 0.55, neck + way * nose, ball * 0.74, tip, 10, ball * 0.16)


## Cut plate, a beam, pipes and a gear, strapped together to be carried.
static func _draw_salvage(kit: Kit) -> void:
	kit.box(Vector3(0, 0.03, 0), Vector3(0.6, 0.05, 0.42), RUST_DARK, Basis(Vector3.UP, 0.08), 0.0)
	kit.box(Vector3(0.02, 0.075, 0.01), Vector3(0.52, 0.035, 0.36), STEEL, Basis(Vector3.UP, -0.12), 0.0)
	kit.box(Vector3(-0.02, 0.11, 0), Vector3(0.48, 0.03, 0.34), RUST, Basis(Vector3.UP, 0.2), 0.0)
	for y: float in [0.135, 0.215]:
		kit.box(Vector3(0, y, -0.09), Vector3(0.64, 0.02, 0.11), RUST, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.175, -0.09), Vector3(0.64, 0.07, 0.025), RUST_DARK, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(-0.31, 0.165, 0.04), Vector3(0.29, 0.165, 0.05), 0.035, STEEL, 10)
	kit.tube(Vector3(-0.27, 0.16, 0.12), Vector3(0.32, 0.16, 0.11), 0.03, RUST, 10)
	kit.tube(Vector3(-0.29, 0.225, 0.08), Vector3(0.25, 0.225, 0.08), 0.026, INK, 10)
	kit.tube(Vector3(0.08, 0.235, -0.06), Vector3(0.08, 0.28, -0.05), 0.1, STEEL, 12)
	kit.tube(Vector3(0.08, 0.275, -0.05), Vector3(0.08, 0.292, -0.047), 0.04, INK, 10)
	for k in 8:
		var turn := Basis(Vector3.UP, TAU * k / 8.0)
		kit.box(Vector3(0.08, 0.257, -0.055) + turn * Vector3(0.108, 0, 0), Vector3(0.035, 0.04, 0.035), STEEL, turn, 0.0)
	for x: float in [-0.17, 0.2]:
		kit.box(Vector3(x, 0.15, 0.0), Vector3(0.03, 0.28, 0.4), YELLOW, Basis.IDENTITY, 0.0)


## A box in brown paper, tied with cord and closed with a dab of red wax.
static func _draw_parcel(kit: Kit) -> void:
	var paper := Color("8A5E38")
	var cord := Color("EADDC0")
	kit.box(Vector3(0, 0.11, 0), Vector3(0.38, 0.22, 0.26), paper, Basis.IDENTITY, 0.012)
	for way: float in [-1.0, 1.0]:
		# The folded ends.
		kit.box(Vector3(way * 0.191, 0.11, 0), Vector3(0.004, 0.13, 0.15), paper.darkened(0.12), Basis(Vector3.RIGHT, PI * 0.25), 0.0)
	kit.box(Vector3(0.04, 0.11, 0), Vector3(0.012, 0.23, 0.27), cord, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.11, 0.02), Vector3(0.39, 0.23, 0.012), cord, Basis.IDENTITY, 0.0)
	kit.tube(Vector3(0.04, 0.224, 0.02), Vector3(0.04, 0.234, 0.02), 0.026, Color("A8322A"), 12)
	kit.box(Vector3(-0.1, 0.222, -0.06), Vector3(0.11, 0.004, 0.07), Color("F0E6CC"), Basis(Vector3.UP, 0.15), 0.0)


## A flat tobacco tin with rounded corners and a band of string.
static func _draw_keepsake(kit: Kit) -> void:
	var red := Color("8C3B2E")
	kit.box(Vector3(0, 0.03, 0), Vector3(0.24, 0.06, 0.16), red.darkened(0.15), Basis.IDENTITY, 0.014)
	kit.box(Vector3(0, 0.066, 0), Vector3(0.25, 0.024, 0.17), red, Basis.IDENTITY, 0.012)
	kit.box(Vector3(0, 0.079, 0), Vector3(0.16, 0.003, 0.09), Color("D9C48F"), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.05, 0.042, 0), Vector3(0.008, 0.083, 0.176), Color("CDBE98"), Basis.IDENTITY, 0.0)


## A burlap sack tied at the neck, with a few ears that did not fit.
static func _draw_sack(kit: Kit) -> void:
	var burlap := Color("B59A6A")
	kit.tube(Vector3(0, 0.0, 0), Vector3(0, 0.07, 0), 0.15, burlap.darkened(0.12), 14)
	kit.tube(Vector3(0, 0.05, 0), Vector3(0, 0.27, 0), 0.165, burlap, 14)
	kit.tube(Vector3(0, 0.26, 0), Vector3(0, 0.33, 0), 0.125, burlap.darkened(0.06), 14)
	kit.tube(Vector3(0, 0.32, 0), Vector3(0, 0.36, 0), 0.075, Color("6E4A2C"), 12)
	kit.tube(Vector3(0, 0.35, 0), Vector3(0, 0.4, 0), 0.105, burlap.lightened(0.05), 12)
	for k in 4:
		var way := Vector3(cos(k * 1.6), 0, sin(k * 1.6))
		var foot := way * 0.04 + Vector3.UP * 0.38
		kit.tube(foot, foot + way * 0.05 + Vector3.UP * 0.07, 0.03, Color("6E8F45"), 8)
		kit.tube(foot + way * 0.03 + Vector3.UP * 0.05, foot + way * 0.075 + Vector3.UP * 0.13, 0.024, Color("E0B940"), 8)


## One of the crew's blue boxes, with what they caught on top.
static func _draw_fish_box(kit: Kit) -> void:
	var blue := Color("5B7F93")
	kit.box(Vector3(0, 0.015, 0), Vector3(0.5, 0.03, 0.32), blue.darkened(0.1), Basis.IDENTITY, 0.0)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.24, 0.1, 0), Vector3(0.02, 0.2, 0.32), blue, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 0.1, side * 0.15), Vector3(0.5, 0.2, 0.02), blue, Basis.IDENTITY, 0.0)
		kit.box(Vector3(0, 0.2, side * 0.155), Vector3(0.53, 0.025, 0.035), blue.lightened(0.1), Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 0.25, 0.2, 0), Vector3(0.035, 0.025, 0.3), blue.lightened(0.1), Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.13, 0), Vector3(0.45, 0.02, 0.27), Color("DCE6E8"), Basis.IDENTITY, 0.0)
	for k in 4:
		var z := -0.09 + 0.06 * k
		var tint := [Color("8FA3A8"), Color("A7B4B2"), Color("7C9299"), Color("B2A894")][k] as Color
		var way := 1.0 if k % 2 else -1.0
		kit.tube(Vector3(-0.1 * way, 0.17, z), Vector3(0.09 * way, 0.17, z), 0.028, tint, 8)
		kit.tube(Vector3(0.09 * way, 0.17, z), Vector3(0.15 * way, 0.17, z), 0.02, tint.darkened(0.12), 8)
		kit.box(Vector3(-0.145 * way, 0.17, z), Vector3(0.05, 0.012, 0.055), tint.darkened(0.2), Basis(Vector3.UP, PI * 0.25), 0.0)


## A milk can, which is what there was for carrying water.
static func _draw_milk_can(kit: Kit) -> void:
	var tin := Color("AEB6B8")
	kit.tube(Vector3(0, 0, 0), Vector3(0, 0.03, 0), 0.135, tin.darkened(0.25), 16)
	kit.tube(Vector3(0, 0.02, 0), Vector3(0, 0.28, 0), 0.13, tin, 16)
	kit.tube(Vector3(0, 0.27, 0), Vector3(0, 0.33, 0), 0.105, tin.darkened(0.08), 16)
	kit.tube(Vector3(0, 0.32, 0), Vector3(0, 0.38, 0), 0.075, tin, 16)
	kit.tube(Vector3(0, 0.375, 0), Vector3(0, 0.41, 0), 0.092, tin.lightened(0.12), 16)
	kit.tube(Vector3(0, 0.14, 0), Vector3(0, 0.17, 0), 0.1325, Color("3D5F86"), 16)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.13, 0.29, 0), Vector3(0.05, 0.016, 0.05), tin.darkened(0.3), Basis.IDENTITY, 0.0)
		kit.box(Vector3(side * 0.152, 0.25, 0), Vector3(0.014, 0.09, 0.05), tin.darkened(0.3), Basis.IDENTITY, 0.0)


## A hard cold box with a lid, two catches and a green cross.
static func _draw_medicine(kit: Kit) -> void:
	var shell := Color("D3D0C2")
	var green := Color("2F6B4F")
	kit.box(Vector3(0, 0.12, 0), Vector3(0.54, 0.22, 0.34), shell, Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.265, 0), Vector3(0.56, 0.07, 0.36), green, Basis.IDENTITY, 0.018)
	kit.box(Vector3(0, 0.02, 0), Vector3(0.55, 0.04, 0.35), green.darkened(0.2), Basis.IDENTITY, 0.01)
	for x: float in [-0.17, 0.17]:
		kit.box(Vector3(x, 0.235, 0.182), Vector3(0.05, 0.08, 0.014), STEEL, Basis.IDENTITY, 0.004)
	for side: float in [-1.0, 1.0]:
		kit.box(Vector3(side * 0.29, 0.17, 0), Vector3(0.024, 0.03, 0.15), INK, Basis.IDENTITY, 0.006)
	kit.box(Vector3(0, 0.12, 0.171), Vector3(0.12, 0.036, 0.004), green, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, 0.12, 0.172), Vector3(0.036, 0.12, 0.004), green, Basis.IDENTITY, 0.0)
