extends Node3D
## A blueprint lying in the world, in an open ring of light: a rolled tube for a hand weapon, a
## folder for a gun. It goes to whoever walks up to it.

const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Meshes := preload("res://scripts/weapon_mods/weapon_mod_meshes.gd")
const Kit := preload("res://scripts/map_kit.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const HOVER := 0.62
const TRIM_GLOW := 1.6
## The models are drawn large. A folder is really about as big as a sheet of paper.
const LIFE := 0.78
const RING := 0.8

const PAPER := Color("1F5FC4")
const PAPER_LIGHT := Color("3D86E8")
const LINES := Color("DCEBFF")
const CARD := Color("D9A441")
const CARD_DARK := Color("A87422")
const CAP := Color("2A3038")

static var _made: Dictionary[String, Mesh] = {}

var id := ""
var age := 0.0
var waits_for := Vector3.INF  # See loot_pickup.gd, walked_up().
var met := false
var ask: Callable  # In a shared world, to be asked before anybody has it.

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _model := Node3D.new()
var _ring := MeshInstance3D.new()


## Both places are in the parent's space, and `to` is on the floor.
func setup(what: String, from: Vector3, to: Vector3) -> void:
	id = what
	name = "Blueprint_" + what
	add_to_group("loot")
	_from = from
	_to = to + Vector3.UP * HOVER
	position = from
	var rolled: bool = Registry.SPECS[id]["melee"]
	var body := MeshInstance3D.new()
	body.name = "Tube" if rolled else "Folder"
	body.mesh = _mesh("tube" if rolled else "folder")
	body.material_override = Kit.painted()
	_model.scale = Vector3.ONE * LIFE
	_model.add_child(body)
	var trim := MeshInstance3D.new()
	trim.name = "Trim"
	trim.mesh = _mesh("tube_trim" if rolled else "folder_trim")
	trim.material_override = Meshes.glow(Registry.tint_of(id), TRIM_GLOW, 1)
	trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_model.add_child(trim)
	add_child(_model)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * RING
	_ring.mesh = sheet
	_ring.material_override = Pickup.ring_of(Registry.tint_of(id))
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position.y = 0.05 - HOVER
	_ring.visible = false
	add_child(_ring)


func is_ready() -> bool:
	return age >= Pickup.READY_AFTER


func _process(delta: float) -> void:
	age += delta
	var part := clampf(age / Pickup.POP_TIME, 0.0, 1.0)
	position = _from.lerp(_to, 1.0 - pow(1.0 - part, 2.0)) + Vector3.UP * sin(part * PI) * 0.4
	_model.position.y = 0.04 * sin(age * 2.1) * part
	_model.rotation = Vector3(0.35, age * 0.9, 0.30)
	_ring.visible = part >= 1.0


static func _mesh(what: String) -> Mesh:
	if not _made.has(what):
		var kit := Kit.new()
		kit.ground_shade = false
		match what:
			"tube": _tube(kit)
			"tube_trim": _tube_trim(kit)
			"folder": _folder(kit)
			_: _folder_trim(kit)
		var holder := Node3D.new()
		_made[what] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _made[what]


## A tight roll of blue paper with a loose end, capped like a drawing tube.
static func _tube(kit: Kit) -> void:
	kit.tube(Vector3(-0.29, 0, 0), Vector3(0.29, 0, 0), 0.050, PAPER, 16)
	kit.box(Vector3(0, 0.030, 0.052), Vector3(0.56, 0.075, 0.006), PAPER_LIGHT, Basis(Vector3.RIGHT, 0.35), 0.0)
	for i in 4:
		kit.box(Vector3(-0.18 + 0.12 * i, 0.032, 0.0565), Vector3(0.07 if i % 2 else 0.09, 0.006, 0.003), LINES, Basis(Vector3.RIGHT, 0.35), 0.0)
	for way: float in [-1.0, 1.0]:
		kit.tube(Vector3(0.285 * way, 0, 0), Vector3(0.325 * way, 0, 0), 0.060, CAP, 16)
		kit.tube(Vector3(0.291 * way, 0, 0), Vector3(0.293 * way, 0, 0), 0.030, LINES, 12)


static func _tube_trim(kit: Kit) -> void:
	for x: float in [-0.13, 0.13]:
		kit.tube(Vector3(x - 0.012, 0, 0), Vector3(x + 0.012, 0, 0), 0.0605, Color.WHITE, 16)


## A card folder with the drawing sticking out of it.
static func _folder(kit: Kit) -> void:
	kit.box(Vector3(0, 0, -0.012), Vector3(0.40, 0.30, 0.008), CARD_DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(-0.12, 0.162, -0.012), Vector3(0.13, 0.030, 0.008), CARD_DARK, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0.012, 0.022, 0.0), Vector3(0.37, 0.30, 0.012), PAPER, Basis.IDENTITY, 0.0)
	for i in 3:
		kit.box(Vector3(0.03 + 0.02 * i, 0.160 - 0.012 * i, 0.0062), Vector3(0.22 - 0.04 * i, 0.004, 0.002), LINES, Basis.IDENTITY, 0.0)
	kit.box(Vector3(0, -0.012, 0.016), Vector3(0.40, 0.276, 0.008), CARD, Basis(Vector3.RIGHT, 0.04), 0.0)
	kit.box(Vector3(0, 0.0, 0.022), Vector3(0.17, 0.10, 0.005), PAPER_LIGHT, Basis(Vector3.RIGHT, 0.04), 0.0)
	kit.tube(Vector3(-0.045, 0.0, 0.026), Vector3(0.050, 0.0, 0.026), 0.007, LINES, 6)


static func _folder_trim(kit: Kit) -> void:
	kit.box(Vector3(0.150, -0.012, 0.002), Vector3(0.018, 0.292, 0.044), Color.WHITE, Basis.IDENTITY, 0.0)
