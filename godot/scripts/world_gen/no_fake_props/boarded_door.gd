extends StaticBody3D
## A door that was never meant to open: planks nailed across it, or a steel plate welded to
## the frame. It stays shut until it is pried, shot or bashed down. Then the way is clear.
##
## Its own space has the way out of the building along +z and the floor at y = 0.

signal bashed(door: StaticBody3D, at: Vector3)
signal burst(door: StaticBody3D, way: Vector3)

const Meshes := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")

const HEALTH_BOARDS := 80.0
const HEALTH_STEEL := 160.0
const PER_SHOT := 18.0
const PER_BLOW := 40.0
const PRY := 48.0
const SEEN_FROM := 190.0
const REACH := 1.9

var pad := &""
var size := Vector2(1.1, 2.2)
var tint := Color.WHITE
var steel := false
var sealed := true
var health := HEALTH_BOARDS
## Seconds until a broken one may be boarded again.
var left := 0.0

var _shape: CollisionShape3D
var _bits: Array[MeshInstance3D] = []


func setup(place: StringName, row: Dictionary) -> void:
	name = "BoardedDoor"
	pad = place
	size = row["size"]
	tint = row["tint"]
	steel = row.get("seal", &"boards") == &"steel"
	health = HEALTH_STEEL if steel else HEALTH_BOARDS
	set_meta(&"surface", "metal" if steel else "wood")
	_shape = CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(size.x, size.y, 0.14)
	_shape.shape = block
	_shape.position.y = size.y * 0.5
	add_child(_shape)
	_draw()
	_stand(true)


func _draw() -> void:
	for part: Array in [[Meshes.leaf(size.x, size.y, 1.0, tint, steel), Vector3(-size.x * 0.5, 0, -0.02)], [Meshes.seal(size.x, size.y, steel), Vector3.ZERO]]:
		var bit := MeshInstance3D.new()
		bit.mesh = part[0]
		bit.material_override = Meshes.metal() if steel else Meshes.wood()
		bit.position = part[1]
		bit.visibility_range_end = SEEN_FROM
		add_child(bit)
		_bits.append(bit)


func _stand(up: bool) -> void:
	collision_layer = 1 if up else 0
	if up:
		add_to_group(&"breakable")
	else:
		remove_from_group(&"breakable")
	for bit in _bits:
		bit.visible = up


func aim_center() -> Vector3:
	return global_transform * Vector3(0, size.y * 0.5, 0)


func gap_to(at: Vector3) -> float:
	var here := to_local(at)
	if absf(here.y) > 1.6:
		return INF
	return Vector2(maxf(absf(here.x) - size.x * 0.5, 0.0), here.z).length()


func words() -> String:
	return "Break Welded Door" if steel else "Pry Boarded Door"


## A press of the key, from close by: one hard pry.
func pry() -> void:
	hurt(PRY, global_basis.z, aim_center())


func strike(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	hurt(amount * (PER_BLOW if blow == &"melee" else PER_SHOT), way, at)


func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
	if not sealed or not is_finite(amount) or amount <= 0.0:
		return
	health -= amount
	if health <= 0.0:
		_break(way)
		return
	bashed.emit(self, at if at.is_finite() else aim_center())


func _break(way: Vector3) -> void:
	sealed = false
	health = 0.0
	_stand(false)
	burst.emit(self, way)


func mend() -> void:
	sealed = true
	health = HEALTH_STEEL if steel else HEALTH_BOARDS
	left = 0.0
	_stand(true)
