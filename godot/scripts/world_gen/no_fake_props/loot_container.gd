extends StaticBody3D
## A locker, a toolbox or a dumpster to search, once. Its door or lid swings open and stays
## open for good, so anyone can see from a distance that there is nothing left in it.

signal searched(container: StaticBody3D)

const Meshes := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")
const P := preload("res://scripts/world_gen/poi/poi_materials.gd")
const Padlock := preload("res://scripts/world_gen/no_fake_props/padlock.gd")

enum Kind { LOCKER, TOOLBOX, DUMPSTER }

const TITLES: Array[String] = ["Locker", "Toolbox", "Dumpster"]
const CUES: Array[String] = ["locker", "toolbox", "dumpster"]
const SIZES: Array[Vector3] = [Meshes.LOCKER, Meshes.TOOLBOX, Meshes.DUMPSTER]
## Where things come out, and where the hinge is.
const MOUTHS: Array[Vector3] = [Vector3(-0.23, 0.95, 0.3), Vector3(0, 0.36, 0), Vector3(0, 1.25, 0.1)]
const HINGES: Array[Vector3] = [Vector3(-0.445, 0.08, 0.23), Vector3(0, 0.211, -0.16), Vector3(0, 1.24, -0.55)]
const SWINGS: Array[Vector3] = [Vector3(0, -1.95, 0), Vector3(-1.85, 0, 0), Vector3(-1.85, 0, 0)]
const SWING_SECONDS: Array[float] = [0.45, 0.3, 0.5]
const SEEN_FROM: Array[float] = [120.0, 70.0, 190.0]

var kind := Kind.LOCKER
## A locker for a bedroom. It opens and holds the same. Set before setup().
var wardrobe := false
var pad := &""
var spot := Vector3.ZERO
var yaw := 0.0
var grounded := false
var looted := false:
	set(yes):
		looted = yes
		if lock:
			lock.visible = not yes
## The padlock on it, or null. It hangs there for as long as there is something in it.
var lock: Padlock
var _lock_known := false
## How likely there is anything in it at all.
var spare := 1.0

var _hinge: Node3D


func setup(what: Kind, place: StringName, at: Vector3, facing: float, tint := P.RED) -> void:
	kind = what
	name = title()
	pad = place
	spot = at
	yaw = facing
	position = at
	rotation.y = facing
	collision_layer = 0
	visible = false
	add_to_group("loot")
	set_meta(&"surface", "wood" if wardrobe else "metal")
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = SIZES[kind]
	shape.shape = block
	shape.position.y = SIZES[kind].y * 0.5
	add_child(shape)
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	_hinge.position = HINGES[kind]
	add_child(_hinge)
	match kind:
		Kind.LOCKER:
			_piece(self, Meshes.wardrobe_body() if wardrobe else Meshes.locker_body())
			_piece(_hinge, Meshes.wardrobe_door() if wardrobe else Meshes.locker_door())
		Kind.TOOLBOX:
			_piece(self, Meshes.toolbox_body(tint))
			_piece(_hinge, Meshes.toolbox_lid(tint))
		Kind.DUMPSTER:
			_piece(self, Meshes.dumpster_body())
			_piece(_hinge, Meshes.dumpster_lid())


func _piece(into: Node3D, mesh: Mesh) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = Meshes.wood() if wardrobe else Meshes.metal()
	shown.visibility_range_end = SEEN_FROM[kind]
	into.add_child(shown)


## Where a padlock hangs, from the hinge of the door. Vector3.INF for what has none.
func lock_spot() -> Vector3:
	return Vector3(SIZES[kind].x * 0.5 - 0.09, 0.79, 0.045) if kind == Kind.LOCKER and not wardrobe else Vector3.INF


## `key` is its number in the shared world, so it is locked for everybody or for nobody.
func mind_lock(key: int) -> void:
	if _lock_known:
		return
	_lock_known = true
	if lock_spot().is_finite() and Padlock.falls_on(key):
		lock = Padlock.new()
		lock.hard = Padlock.grade_of(key)
		lock.position = lock_spot()
		lock.visible = not looted
		lock.opens = func() -> void: get_tree().call_group(&"lock_keepers", &"force_open", self)
		_hinge.add_child(lock)


func locked() -> bool:
	return lock != null and not looted


func ground(at: Vector3) -> void:
	position = at
	grounded = true
	visible = true
	collision_layer = 1


func title() -> String:
	return "Wardrobe" if wardrobe else TITLES[kind]


func cue() -> String:
	return CUES[kind]


func size_of() -> Vector3:
	return SIZES[kind]


## In the parent's space.
func mouth() -> Vector3:
	return transform * MOUTHS[kind]


## How far the door or lid is open, in radians.
func swung() -> float:
	return _hinge.rotation.length()


## False if there was nothing left to search.
func search() -> bool:
	if looted or not grounded:
		return false
	looted = true
	var swing := create_tween()
	swing.tween_property(_hinge, "rotation", SWINGS[kind], SWING_SECONDS[kind]).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	searched.emit(self)
	return true


## Shut again, with something in it. Only for one that nobody is looking at; see trip.gd.
func shut() -> void:
	looted = false
	_hinge.rotation = Vector3.ZERO
