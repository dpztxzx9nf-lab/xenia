extends StaticBody3D
## One length of wooden fence between two spots on the ground. A vehicle, a heavy round, any
## swing that lands or a few lighter shots splinter it. The next length stands on its own.

signal knocked(fence: StaticBody3D, at: Vector3)
signal splintered(fence: StaticBody3D, at: Vector3, way: Vector3)

const Meshes := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")
const Still := preload("res://scripts/world_gen/still_batches.gd")

## In the weapons' own damage, about 1 for a rifle round.
const HEALTH := 2.6
const HEAVY := 1.5  # One round as strong as this goes straight through the planks.
const PER_BLOW := 3.0
const PER_BITE := 0.09  # A zombie's blow counts in player health.
const SEEN_FROM := 170.0

var pad := &""
var style := &"picket"
var tint := Color.WHITE
## Its two ends, in world metres.
var ends: Array[Vector3] = []
var spot := Vector3.ZERO
var long := 2.4
var grounded := false
var broken := false
var broken_by := &""  # What did it, see no_fake_props.gd.
var health := HEALTH
var left := 0.0

var _shape: CollisionShape3D
var _shown: MeshInstance3D
var _last := false


func setup(place: StringName, kind: StringName, paint: Color, from: Vector3, to: Vector3, last: bool) -> void:
	name = "WoodFence"
	pad = place
	style = kind
	tint = paint
	ends = [from, to]
	spot = (from + to) * 0.5
	position = spot
	_last = last
	collision_layer = 0
	visible = false
	set_meta(&"surface", "wood")
	_shape = CollisionShape3D.new()
	_shape.shape = BoxShape3D.new()
	add_child(_shape)
	_shown = MeshInstance3D.new()
	_shown.visibility_range_end = SEEN_FROM
	_shown.material_override = Meshes.wood()
	add_child(_shown)


## Stand it on the floor found under each end.
func ground(from: Vector3, to: Vector3) -> void:
	ends = [from, to]
	spot = (from + to) * 0.5
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	long = snappedf(flat.length(), 0.01)
	var way := flat.normalized()
	# The body stays square; only the planks follow the slope, each one upright.
	transform = Transform3D(Basis(way, Vector3.UP, way.cross(Vector3.UP)), spot)
	var tilt := (to.y - from.y) / long
	_shown.transform = Transform3D(Basis(Vector3(1, tilt, 0), Vector3.UP, Vector3.BACK), Vector3.ZERO)
	var block := _shape.shape as BoxShape3D
	block.size = Vector3(long, tall() + absf(to.y - from.y), 0.14)
	_shape.position.y = tall() * 0.5
	_shown.mesh = whole_mesh()
	grounded = true
	visible = true
	Still.arrived(self)
	_stand(true)


## Whether its own planks are drawn, or somebody else draws them until it breaks.
func draw(on: bool) -> void:
	_shown.visible = on


func tall() -> float:
	return Meshes.FENCE_TALL[style]


func whole_mesh() -> Mesh:
	return Meshes.fence(style, long, tint, _last)


## What is left of it once it has given way.
func stub_mesh() -> Mesh:
	return Meshes.fence_stub(style, long, tint, _last)


func _stand(up: bool) -> void:
	collision_layer = 1 if up else 0
	collision_mask = 1 if up else 0
	if _shape:
		_shape.disabled = not up
	if up:
		add_to_group(&"breakable")
	else:
		remove_from_group(&"breakable")


func aim_center() -> Vector3:
	return global_transform * Vector3(0, tall() * 0.5, 0)


func strike(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	if broken or not grounded or not is_finite(amount) or amount <= 0.0:
		return
	health -= amount * (PER_BLOW if blow == &"melee" else 1.0)
	if blow == &"ram" or amount >= HEAVY:
		health = 0.0
	if health > 0.0:
		knocked.emit(self, at)
		return
	broken = true
	broken_by = blow
	_stand(false)
	Still.let_go(_shown)
	_shown.mesh = stub_mesh()
	splintered.emit(self, at, way)


func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
	strike(at if at.is_finite() else aim_center(), way, amount * PER_BITE, &"bite")


func mend() -> void:
	broken = false
	health = HEALTH
	left = 0.0
	_shown.mesh = whole_mesh()
	_stand(true)
