extends "res://scripts/world_gen/interactive_props/prop_blast.gd"
## The flash, the fireball and the splinters of a grenade or a charge: a fuel barrel's, burning
## hotter, with a spray of metal through it.

const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")

const TINTS: Array[Color] = [Color("FF7A1E"), Color("FFF0C0"), Color("FFC98A")]
const POWERS: Array[float] = [Meshes.FLAME_GLOW, Meshes.FLASH_GLOW, 1.6]
const SPLINTERS := 34


func _init() -> void:
	super._init()
	name = "GadgetBlast"
	for i in _coats.size():
		_coats[i].shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		_coats[i].albedo_color = Color(0, 0, 0, 1)
		_coats[i].metallic_specular = 0.0
		_coats[i].emission_enabled = true
		_coats[i].emission = TINTS[i]
		_coats[i].emission_energy_multiplier = POWERS[i]


func flash_power() -> float:
	return _coats[1].emission_energy_multiplier


func _throw(at: Vector3, radius: float, quiet: bool) -> void:
	super._throw(at, radius, quiet)
	var pool := Pool.of(get_parent())
	if pool == null:
		return
	for i in SPLINTERS:
		pool.piece(Kind.SPARK if i % 2 else Kind.CHIP, at, _out(0.6) * randf_range(16.0, 34.0), Color("FFE2A8") if i % 2 else Color("3A3D42"), 0.018 if i % 2 else 0.035, randf_range(0.25, 0.5), 6.0, 0.7, 2.4)
	for i in 8:
		pool.smoke(at + _out(0.5) * radius * 0.12, _out(1.2) * randf_range(1.5, 4.0), Color("6B625A"), randf_range(0.7, 1.2), randf_range(1.4, 2.2), 0.45)
