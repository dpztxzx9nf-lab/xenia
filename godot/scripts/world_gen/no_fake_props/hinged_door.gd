extends StaticBody3D
## A door in one of the open doorways that the building kits leave: one leaf, or two in a wide
## frame. Shut, it stops everyone and everything. It gives way to enough blows, from either
## side. Its own space has the way out of the building along +z and the floor at y = 0.
##
## While it is shut it is in the group "breakable", which is where shots, blows and zombies
## look, and in "hinged_doors", which is where a zombie beside one finds it.

signal opened(door: StaticBody3D)
signal shut(door: StaticBody3D)
signal bashed(door: StaticBody3D, at: Vector3)
signal burst(door: StaticBody3D, way: Vector3)

const Meshes := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")

enum State { SHUT, OPEN, BROKEN }

const HEALTH := 120.0  # Ten blows from a walker, five from a brute.
## Weapons count damage in zombie health, about 1 for a rifle round.
const PER_SHOT := 18.0
const PER_BLOW := 40.0
const TWO_LEAVES_FROM := 1.5
const SWING := deg_to_rad(102.0)
const SWING_SECONDS := 0.38
const SEEN_FROM := 190.0
const REACH := 1.9

var pad := &""
var size := Vector2(1.2, 2.2)
var tint := Color.WHITE
var steel := false
var vault := false  # A single thick leaf that only swings out.
var state := State.SHUT
var health := HEALTH
var most := HEALTH  # A stout one takes more.
var went := 0.0  # Which way it swung open last: 1 for out, -1 for in.
## Seconds until a broken one may be hung again.
var left := 0.0

var _shape: CollisionShape3D
var _hinges: Array[Node3D] = []
var _leaves: Array[MeshInstance3D] = []
var _whole: Array[Mesh] = []
var _stubs: Array[Mesh] = []
var _moving: Tween


func setup(place: StringName, row: Dictionary, of_steel: bool) -> void:
	name = "HingedDoor"
	pad = place
	size = row["size"]
	tint = row["tint"]
	steel = of_steel
	vault = row.get("look", &"") == &"vault"
	most = HEALTH * float(row.get("stout", 1.0))
	health = most
	set_meta(&"surface", "metal" if steel or row.get("look", &"") == &"vault" else "wood")
	_shape = CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(size.x, size.y, 0.3 if vault else 0.12)
	_shape.shape = block
	_shape.position.y = size.y * 0.5
	add_child(_shape)
	var sides: Array[float] = [1.0]
	if size.x >= TWO_LEAVES_FROM and not vault:
		sides.append(-1.0)
	var wide := size.x / sides.size() - 0.012
	for side in sides:
		var hinge := Node3D.new()
		hinge.position = Vector3(-side * (size.x * 0.5 - 0.005), 0.015, 0)
		add_child(hinge)
		var leaf := MeshInstance3D.new()
		_whole.append(Meshes.vault_leaf(wide, size.y - 0.03, tint) if vault else Meshes.leaf(wide, size.y - 0.03, side, tint, steel))
		_stubs.append(Meshes.leaf_stub(size.y - 0.03, side, tint))
		leaf.mesh = _whole[-1]
		leaf.material_override = Meshes.metal() if steel or vault else Meshes.wood()
		leaf.visibility_range_end = SEEN_FROM
		hinge.add_child(leaf)
		_hinges.append(hinge)
		_leaves.append(leaf)
	_stand(true)


## Solid and in the way, or neither.
func _stand(up: bool) -> void:
	collision_layer = 1 if up else 0
	if up:
		add_to_group(&"breakable")
		add_to_group(&"hinged_doors")
	else:
		remove_from_group(&"breakable")
		remove_from_group(&"hinged_doors")


func aim_center() -> Vector3:
	return global_transform * Vector3(0, size.y * 0.5, 0)


## Metres on the floor from the frame, or INF for someone on another floor.
func gap_to(at: Vector3) -> float:
	var here := to_local(at)
	if absf(here.y) > 1.6:
		return INF
	return Vector2(maxf(absf(here.x) - size.x * 0.5, 0.0), here.z).length()


## For aim_use.gd: a shut door is all of its frame, and an open one is its leaves where they stand.
func weigh(look: RefCounted) -> void:
	if state == State.SHUT:
		look.area(self, global_transform, AABB(Vector3(-size.x * 0.5, 0.0, -0.06), Vector3(size.x, size.y, 0.12)), look.REACH, self)
		return
	for leaf in _leaves:
		look.area(self, leaf.global_transform, leaf.mesh.get_aabb(), look.REACH, self)


## Someone here would be caught by the closing leaves.
func is_under(at: Vector3) -> bool:
	var here := to_local(at)
	return absf(here.y) < 2.0 and absf(here.z) < 0.6 and absf(here.x) < size.x * 0.5 + 0.35


## True if someone at `from`, close by, has this shut door between them and `to`.
func stands_between(from: Vector3, to: Vector3) -> bool:
	var a := to_local(from)
	if absf(a.z) > 1.4 or absf(a.x) > size.x * 0.5 + 0.7 or absf(a.y) > 1.5:
		return false
	var b := to_local(to)
	return a.z * b.z < 0.0 and absf(b.z) < 14.0 and absf(b.x) < 12.0 and absf(b.y) < 3.0


## Swing it away from whoever is at `from`.
func open(from: Vector3) -> void:
	if state != State.SHUT:
		return
	state = State.OPEN
	_stand(false)
	went = -1.0 if to_local(from).z >= 0.0 and not vault else 1.0
	_swing(went)
	opened.emit(self)


func close() -> void:
	if state != State.OPEN:
		return
	state = State.SHUT
	_stand(true)
	_swing(0.0)
	shut.emit(self)


## `way` is 1 for out, -1 for in and 0 for shut.
func _swing(way: float) -> void:
	if _moving:
		_moving.kill()
	_moving = create_tween().set_parallel()
	for i in _hinges.size():
		var side := 1.0 if i == 0 else -1.0
		var step := _moving.tween_property(_hinges[i], "rotation:y", -side * way * SWING, SWING_SECONDS)
		step.set_trans(Tween.TRANS_BACK if way != 0.0 else Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if way != 0.0 else Tween.EASE_IN)


func is_moving() -> bool:
	return _moving != null and _moving.is_running()


## How far the first leaf is open, in radians.
func swung() -> float:
	return absf(_hinges[0].rotation.y)


## A shot or a blow of the player's, in the weapons' own damage.
func strike(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	hurt(amount * (PER_BLOW if blow == &"melee" else PER_SHOT), way, at)


## What a zombie calls, as it does for a barricade. In door health.
func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
	if state != State.SHUT or not is_finite(amount) or amount <= 0.0:
		return
	health -= amount
	if health <= 0.0:
		_break(way)
		return
	bashed.emit(self, at if at.is_finite() else aim_center())
	# It jumps against its latch and falls back.
	if _moving:
		_moving.kill()
	_moving = create_tween()
	_moving.set_parallel()
	for i in _hinges.size():
		var side := 1.0 if i == 0 else -1.0
		_hinges[i].rotation.y = side * 0.09
		_moving.tween_property(_hinges[i], "rotation:y", 0.0, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _break(way: Vector3) -> void:
	state = State.BROKEN
	health = 0.0
	_stand(false)
	if _moving:
		_moving.kill()
	for i in _leaves.size():
		_hinges[i].rotation.y = 0.0
		_leaves[i].mesh = _stubs[i]
	burst.emit(self, way)


func mend() -> void:
	state = State.SHUT
	health = most
	left = 0.0
	for i in _leaves.size():
		_hinges[i].rotation.y = 0.0
		_leaves[i].mesh = _whole[i]
	_stand(true)
