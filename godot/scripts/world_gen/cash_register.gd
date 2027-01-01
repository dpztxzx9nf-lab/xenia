extends StaticBody3D
## A cash register on a shop counter, or a wall safe in an office. [E] cracks it once: the
## drawer pops out or the door swings open and stays that way, so anyone can see it is empty.

signal cracked(till: StaticBody3D)

const Shapes := preload("res://scripts/world_gen/props/machine_shapes.gd")

enum Kind { REGISTER, SAFE }

const TITLES: Array[String] = ["Cash Register", "Wall Safe"]
const CUES: Array[String] = ["cash_drawer", "safe_crack"]
const SIZES: Array[Vector3] = [Vector3(0.42, 0.28, 0.36), Vector3(0.46, 0.52, 0.28)]
const SEEN_FROM: Array[float] = [70.0, 90.0]
const DRAWER_OUT := 0.22
const DRAWER_IN := 0.02
const DOOR_SWING := -1.85
const FORCED := 9.0  # Seconds of leaning on a bar, and all of them loud.
const KEYHOLE := Vector3(0.2, -0.155, 0.032)

var kind := Kind.REGISTER
var pad := &""
var building := &""
var spot := Vector3.ZERO
var yaw := 0.0
var lift := 1.07
var grounded := false
var looted := false
var payout := 0
var lock: SafeLock

var _drawer: Node3D
var _door: Node3D


func setup(what: Kind, place: StringName, house: StringName, at: Vector3, facing: float, over: float, cash: int) -> void:
	kind = what
	name = TITLES[what]
	pad = place
	building = house
	spot = at
	yaw = facing
	lift = over
	payout = cash
	position = at
	rotation.y = facing
	collision_layer = 0
	visible = false
	add_to_group("loot")
	set_meta(&"surface", "metal")
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = SIZES[kind]
	shape.shape = block
	shape.position.y = SIZES[kind].y * 0.5
	add_child(shape)
	if kind == Kind.REGISTER:
		_raise_register()
	else:
		_raise_safe()


func ground(at: Vector3) -> void:
	position = at
	grounded = true
	visible = true
	collision_layer = 1


func title() -> String:
	return TITLES[kind]


## The lock of a safe, for locks/lock_work.gd. A register has none.
class SafeLock extends RefCounted:
	var door: Node3D

	func grade() -> int:
		return 3

	## The keyhole in the plate under the handle, +z out of it.
	func face() -> Transform3D:
		return Transform3D(door.global_basis.orthonormalized(), door.global_transform * KEYHOLE)

	func force_time() -> float:
		return FORCED


func locked() -> bool:
	return lock != null and not looted


func cue() -> String:
	return CUES[kind]


## Where the drawer or the door sits, in this body's space.
func mouth() -> Vector3:
	if kind == Kind.REGISTER:
		return Vector3(0, SIZES[kind].y * 0.45, SIZES[kind].z * 0.55)
	return Vector3(0, SIZES[kind].y * 0.5, SIZES[kind].z * 0.55)


## How far the drawer is out, in metres, or how far the safe door has swung, in radians.
func popped() -> float:
	if kind == Kind.REGISTER:
		return _drawer.position.z if _drawer else 0.0
	return absf(_door.rotation.y) if _door else 0.0


## False if there was nothing left to crack.
func crack() -> bool:
	if looted or not grounded:
		return false
	looted = true
	var swing := create_tween()
	if kind == Kind.REGISTER:
		swing.tween_property(_drawer, "position:z", DRAWER_OUT, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		swing.tween_property(_door, "rotation:y", DOOR_SWING, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	cracked.emit(self)
	return true


## Shut again, with money in it. Only for one that nobody is looking at; see trip.gd.
func shut() -> void:
	looted = false
	if _drawer:
		_drawer.position.z = DRAWER_IN
	if _door:
		_door.rotation.y = 0.0


func _raise_register() -> void:
	_show(self, Shapes.till())
	_drawer = Node3D.new()
	_drawer.name = "Drawer"
	_drawer.position = Vector3(0, 0.08, DRAWER_IN)
	add_child(_drawer)
	_show(_drawer, Shapes.till_drawer())


func _raise_safe() -> void:
	_show(self, Shapes.safe())
	_door = Node3D.new()
	_door.name = "Door"
	_door.position = Vector3(-0.2, 0.26, 0.12)
	add_child(_door)
	_show(_door, Shapes.safe_door())
	lock = SafeLock.new()
	lock.door = _door


func _show(into: Node3D, shape: MeshInstance3D) -> void:
	shape.visibility_range_end = SEEN_FROM[kind]
	into.add_child(shape)
