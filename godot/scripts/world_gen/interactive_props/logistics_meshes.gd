extends RefCounted
## The red fuel can and the repair kit, each one merged mesh in satin paint, made once and shared.
## They stand on y = 0 with their broad front to +z.

const Kit := preload("res://scripts/map_kit.gd")

const RED := Color("C22A1F")
const RED_LIGHT := Color("D9402F")
const RED_DARK := Color("8E1A13")
const INK := Color("23262D")
const STEEL := Color("9AA5B1")
const CREAM := Color("F2E6C8")
const TEAL := Color("1E6F78")
const TEAL_DARK := Color("154E56")
const YELLOW := Color("E2A91F")

const SIZES := {"fuel_can": Vector3(0.36, 0.52, 0.19), "repair_kit": Vector3(0.50, 0.34, 0.26)}

static var _meshes: Dictionary[String, Mesh] = {}
static var _coat: StandardMaterial3D


## Painted pressed steel: a soft sheen, no mirror and no light of its own.
static func paint() -> StandardMaterial3D:
	if _coat == null:
		_coat = Kit.painted()
		_coat.roughness = 0.46
		_coat.metallic = 0.12
		_coat.metallic_specular = 0.42
	return _coat


static func mesh_of(item: String) -> Mesh:
	if not _meshes.has(item):
		var kit := Kit.new()
		kit.ground_shade = false
		if item == "fuel_can":
			_draw_can(kit)
		else:
			_draw_kit(kit)
		var holder := Node3D.new()
		_meshes[item] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _meshes[item]


static func make(item: String) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh_of(item)
	shown.material_override = paint()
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
