extends StaticBody3D
## A smuggler's hiding place: a supply crate in the corner of a chamber or a locker in a
## niche. Once searched, its lid or door stays open until somebody has hidden something there again.

const Meshes := preload("res://scripts/world_gen/no_fake_props/break_meshes.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const Kit := preload("res://scripts/map_kit.gd")

const CRATE := Vector3(1.05, 0.68, 0.66)
const GREEN := Color("3F6B58")
const BAND := Color("E2A92A")
const INSIDE := Color("2A2F2C")

var kind := &"crate"
var number := 0
var looted := false
## Whether it is here at all just now.
var there := true

var _hinge: Node3D
var _goods: Node3D
var _open := Vector3.ZERO

static var _crate_body: ArrayMesh
static var _crate_lid: ArrayMesh
static var _crate_goods: ArrayMesh


func setup(k: int, what: StringName, at: Transform3D) -> void:
	number = k
	kind = what
	name = "SmugglerCrate" if kind == &"crate" else "SmugglerLocker"
	transform = at
	collision_layer = 1
	collision_mask = 0
	add_to_group(&"loot")
	set_meta(&"surface", "metal")
	var size := CRATE if kind == &"crate" else Meshes.LOCKER
	var block := BoxShape3D.new()
	block.size = size
	var shape := CollisionShape3D.new()
	shape.shape = block
	shape.position.y = size.y * 0.5
	add_child(shape)
	_hinge = Node3D.new()
	_hinge.name = "Hinge"
	add_child(_hinge)
	if kind == &"crate":
		_make_crate()
		_piece(self, _crate_body, null)
		_hinge.position = Vector3(0, CRATE.y - 0.12, -CRATE.z * 0.5)
		_piece(_hinge, _crate_lid, null)
		_goods = Node3D.new()
		add_child(_goods)
		_piece(_goods, _crate_goods, null)
		_open = Vector3(-1.9, 0, 0)
	else:
		_piece(self, Meshes.locker_body(), Meshes.metal())
		_hinge.position = Searchable.HINGES[Searchable.Kind.LOCKER]
		_piece(_hinge, Meshes.locker_door(), Meshes.metal())
		_open = Searchable.SWINGS[Searchable.Kind.LOCKER]


func _piece(into: Node3D, mesh: Mesh, coat: Material) -> void:
	var shown := MeshInstance3D.new()
	shown.mesh = mesh
	shown.material_override = coat
	shown.visibility_range_end = 95.0
	into.add_child(shown)


static func _make_crate() -> void:
	if _crate_body:
		return
	var s := CRATE
	var low := s.y - 0.12
	_crate_body = _bake(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0.05, 0), Vector3(s.x, 0.1, s.z), GREEN.darkened(0.2))
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * (s.x * 0.5 - 0.03), low * 0.5, 0), Vector3(0.06, low, s.z), GREEN)
			kit.box(Vector3(0, low * 0.5, side * (s.z * 0.5 - 0.03)), Vector3(s.x, low, 0.06), GREEN)
			kit.box(Vector3(side * 0.32, low * 0.5, s.z * 0.5 + 0.005), Vector3(0.08, low, 0.03), BAND)
			kit.box(Vector3(side * (s.x * 0.5 + 0.02), 0.34, 0), Vector3(0.05, 0.05, 0.26), INSIDE)
		kit.box(Vector3(0, 0.3, 0), Vector3(s.x - 0.13, 0.02, s.z - 0.13), INSIDE))
	_crate_lid = _bake(func(kit: Kit) -> void:
		kit.box(Vector3(0, 0.06, s.z * 0.5), Vector3(s.x + 0.04, 0.12, s.z + 0.04), GREEN.lightened(0.08))
		for side: float in [-1.0, 1.0]:
			kit.box(Vector3(side * 0.32, 0.065, s.z * 0.5), Vector3(0.08, 0.13, s.z + 0.06), BAND)
		kit.box(Vector3(0, 0.02, s.z + 0.03), Vector3(0.14, 0.12, 0.03), INSIDE))
	_crate_goods = _bake(func(kit: Kit) -> void:
		for k in 3:
			kit.box(Vector3(-0.3 + k * 0.28, 0.4, 0.04 * (k - 1)), Vector3(0.22, 0.16, 0.34), [Color("C8A15A"), Color("D9D2C0"), Color("8A5A3A")][k])
		kit.box(Vector3(-0.02, 0.485, -0.04), Vector3(0.12, 0.012, 0.04), Color("C8372D"))
		kit.box(Vector3(-0.02, 0.485, -0.04), Vector3(0.04, 0.012, 0.12), Color("C8372D")))


static func _bake(draw: Callable) -> ArrayMesh:
	var kit := Kit.new()
	kit.ground_shade = false
	draw.call(kit)
	var holder := Node3D.new()
	var made: MeshInstance3D = kit.commit(holder, Kit.painted())["main"]
	var mesh := made.mesh as ArrayMesh
	if mesh.surface_get_material(0) == null:
		mesh.surface_set_material(0, made.get_active_material(0))
	holder.free()
	return mesh


func title() -> String:
	return "Smuggler Crate" if kind == &"crate" else "Smuggler Locker"


## In the parent's space.
func mouth() -> Vector3:
	return transform * (Vector3(0, CRATE.y, 0) if kind == &"crate" else Searchable.MOUTHS[Searchable.Kind.LOCKER])


## How far the lid or the door is open, in radians.
func swung() -> float:
	return _hinge.rotation.length()


## False if there was nothing left to search.
func search() -> bool:
	if looted:
		return false
	looted = true
	set_meta(&"looted", true)
	var swing := create_tween()
	swing.tween_property(_hinge, "rotation", _open, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _goods:
		swing.tween_callback(_goods.hide)
	return true


func shut() -> void:
	looted = false
	remove_meta(&"looted")
	_hinge.rotation = Vector3.ZERO
	if _goods:
		_goods.show()


## Let go of the shared meshes.
static func clear() -> void:
	_crate_body = null
	_crate_lid = null
	_crate_goods = null
