extends Area3D
## A barbed-wire strip. Attackers who cross it are slowed and cut; it is never a fake coil.

const Look := preload("res://scripts/world_gen/base_fortifications/fort_mesh.gd")

const SLOW := 0.42  # Share of walking pace left while caught in the wire.
const BITE := 0.45  # Health a second while a body is in the wire.
const REACH := 1.7

var slot := &""
var long := 4.6
var laid := false

var _shown: Node3D
var _shape: CollisionShape3D


func setup(id: StringName, length: float) -> void:
	name = "FortWire_%s" % String(id)
	slot = id
	long = length
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = 2  # Zombies.
	_shape = CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(long, 1.1, 0.7)
	_shape.shape = block
	_shape.position.y = 0.55
	add_child(_shape)
	_shown = Node3D.new()
	add_child(_shown)
	set_laid(false)


func set_laid(want: bool) -> void:
	laid = want
	visible = want
	monitoring = want
	for child in _shown.get_children():
		child.queue_free()
	if want:
		Look.wire_strip(_shown, long)


func covers(at: Vector3) -> bool:
	if not laid:
		return false
	var here := to_local(at)
	return absf(here.y) < 1.6 and absf(here.x) <= long * 0.5 + 0.2 and absf(here.z) < 0.7


## True if that was the end of it.
func bite(body: Node3D, delta: float) -> bool:
	if not laid or body == null:
		return false
	if body is CharacterBody3D:
		var mover := body as CharacterBody3D
		var flat := Vector3(mover.velocity.x, 0.0, mover.velocity.z)
		var pace := flat.length()
		if pace > 0.05:
			flat = flat * SLOW
			mover.velocity.x = flat.x
			mover.velocity.z = flat.z
		mover.set_meta(&"wire_slow", SLOW)
	# The health of one that another game runs is not ours to take. It would lie dead here only.
	if body.get("replica") == true or not body.has_method("take_hit"):
		return false
	return body.take_hit(BITE * delta)


func gap_to(at: Vector3) -> float:
	var here := to_local(at)
	if absf(here.y) > 2.0:
		return INF
	return Vector2(maxf(absf(here.x) - long * 0.5, 0.0), here.z).length()
