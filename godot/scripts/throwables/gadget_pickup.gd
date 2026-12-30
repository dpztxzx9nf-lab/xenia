extends Node3D
## A gadget out of a container, as big as when it is thrown. It jumps out, hovers over a ring of light, and goes to whoever
## walks up to it with room for one more.

const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Meshes := preload("res://scripts/throwables/throwables_meshes.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const HOVER := 0.75
const STAYS := 300.0
const RING := 0.7

var id := ""
var age := 0.0
## Told once already that there is no room for it.
var refused := false
var waits_for := Vector3.INF  # See loot_pickup.gd, walked_up().
var met := false
var ask: Callable  # In a shared world, to be asked before anybody has it.

var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _model: MeshInstance3D
var _ring: MeshInstance3D


## Both places are in the parent's space, and `to` is on the floor.
func setup(what: String, from: Vector3, to: Vector3) -> void:
	id = what
	name = "GadgetPickup"
	add_to_group("loot")
	_from = from
	_to = to + Vector3.UP * HOVER
	position = from
	_model = Meshes.shown(id)
	add_child(_model)
	_ring = MeshInstance3D.new()
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE * RING
	_ring.mesh = sheet
	_ring.material_override = Pickup.ring_of(Gadgets.tint_of(id))
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position.y = 0.05 - HOVER
	_ring.visible = false
	add_child(_ring)


func is_ready() -> bool:
	return age >= Pickup.READY_AFTER


func _process(delta: float) -> void:
	age += delta
	var part := clampf(age / Pickup.POP_TIME, 0.0, 1.0)
	position = _from.lerp(_to, 1.0 - pow(1.0 - part, 2.0)) + Vector3.UP * sin(part * PI) * 0.5
	_model.position.y = 0.05 * sin(age * 2.3) * part
	_model.rotation = Vector3(0.0, age * 1.2, 0.25)
	_ring.visible = part >= 1.0
	if age > STAYS:
		queue_free()
