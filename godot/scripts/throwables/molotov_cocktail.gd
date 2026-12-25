extends "res://scripts/throwables/thrown_body.gd"
## A bottle of petrol with a burning rag. It breaks on the first thing it meets.

## Where it broke, which way that surface faces, and what it was.
signal shattered(at: Vector3, normal: Vector3, on: Object)

const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")

const SPEED := 14.0
const LIFT := 3.8

var _rag: MeshInstance3D
var _light: OmniLight3D
var _clock := 0.0


func _init() -> void:
	super._init()
	name = "MolotovCocktail"
	thick = 0.06


func _ready() -> void:
	add_child(Meshes.shown("molotov"))
	_rag = MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(0.16, 0.3)
	sheet.center_offset = Vector3(0, 0.12, 0)
	_rag.mesh = sheet
	_rag.material_override = Meshes.flame()
	_rag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rag.position.y = 0.2
	add_child(_rag)
	_light = OmniLight3D.new()
	_light.light_color = Color("FF9A3C")
	_light.light_energy = 1.6
	_light.omni_range = 5.0
	_light.shadow_enabled = false
	_light.position.y = 0.25
	add_child(_light)


func _physics_process(delta: float) -> void:
	fly(delta)


func _process(delta: float) -> void:
	_clock += delta
	_rag.scale = Vector3.ONE * (1.0 + 0.18 * sin(_clock * 31.0))


func met(hit: Dictionary) -> void:
	flying = false
	set_physics_process(false)
	shattered.emit(hit["position"], hit["normal"], hit.get("collider"))
	queue_free()
