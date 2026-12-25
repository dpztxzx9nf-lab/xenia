extends Node3D
## One loot crate standing in the world: a solid body, a lid on a hinge and the light inside.
## world_loot_crates.gd sets it down, opens it and shuts it again.

const Meshes := preload("res://scripts/world_gen/loot_crate_mesh.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const Kit := preload("res://scripts/map_kit.gd")

const OPEN_ANGLE := deg_to_rad(106.0)
const OPEN_TIME := 0.55
const SHUT_TIME := 0.4
const SEEN_FROM := 130.0

var kind := Meshes.Kind.SUPPLY
var pad := &""
## Where it goes, in world metres; y is roughly the height of the floor meant.
var spot := Vector3.ZERO
var yaw := 0.0
var grounded := false
var is_open := false
## Seconds until it shuts and is full again.
var left := 0.0
var pickups: Array[Pickup] = []
var body: StaticBody3D

var _hinge: Node3D
var _rim: MeshInstance3D
var _pool: MeshInstance3D
var _swing: Tween

static var _rims: Dictionary[int, Mesh] = {}


func setup(what: Meshes.Kind, place: StringName, at: Vector3, facing: float) -> void:
	kind = what
	pad = place
	spot = at
	yaw = facing
	position = at
	rotation.y = facing
	visible = false
	add_to_group("loot")
	add_child(_piece(Meshes.body(kind), Meshes.paint()))
	_hinge = Node3D.new()
	_hinge.name = "Lid"
	_hinge.position = Meshes.HINGES[kind]
	_hinge.add_child(_piece(Meshes.lid(kind), Meshes.paint()))
	add_child(_hinge)
	_rim = _piece(_rim_mesh(kind), Kit.glowing())
	_pool = _piece(_sheet(Meshes.MOUTHS[kind] * 1.25), Pickup.ring_of(Meshes.GLOWS[kind]))
	_pool.position.y = _hinge.position.y - 0.09
	for light: MeshInstance3D in [_rim, _pool]:
		light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		light.visible = false
		add_child(light)


static func _piece(mesh: Mesh, coat: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = coat
	piece.visibility_range_end = SEEN_FROM
	return piece


static func _sheet(size: Vector2) -> Mesh:
	var sheet := PlaneMesh.new()
	sheet.size = size
	return sheet


## A thin bright line round the inside of the mouth.
static func _rim_mesh(what: Meshes.Kind) -> Mesh:
	if not _rims.has(what):
		var kit := Kit.new()
		kit.ground_shade = false
		var mouth := Meshes.MOUTHS[what]
		var y := Meshes.HINGES[what].y - 0.012
		for way: float in [-1.0, 1.0]:
			kit.box(Vector3(0, y, way * mouth.y * 0.5), Vector3(mouth.x, 0.02, 0.02), Meshes.GLOWS[what])
			kit.box(Vector3(way * mouth.x * 0.5, y, 0), Vector3(0.02, 0.02, mouth.y), Meshes.GLOWS[what])
		var holder := Node3D.new()
		_rims[what] = kit.commit(holder, null)["main"].mesh
		holder.free()
	return _rims[what]


## Stand it on the floor found under it, square to that floor, and make it solid.
func ground(at: Vector3, up: Vector3) -> void:
	position = at
	var side := up.cross(Basis(Vector3.UP, yaw).z).normalized()
	basis = Basis(side, up, side.cross(up))
	grounded = true
	visible = true
	body = StaticBody3D.new()
	body.name = "Solid"
	var size := Meshes.SIZES[kind]
	var block := BoxShape3D.new()
	block.size = size
	var shape := CollisionShape3D.new()
	shape.shape = block
	shape.position.y = size.y * 0.5
	body.add_child(shape)
	add_child(body)


func title() -> String:
	return Meshes.TITLES[kind]


## The middle of the mouth, in the parent's space.
func mouth() -> Vector3:
	return transform * Vector3(0, _hinge.position.y, 0)


func lid_angle() -> float:
	return -_hinge.rotation.x


func open(cooldown: float) -> void:
	is_open = true
	left = cooldown
	_rim.visible = true
	_pool.visible = true
	_pool.scale = Vector3.ONE * 0.2
	var tween := _begin()
	tween.tween_property(_hinge, "rotation:x", -OPEN_ANGLE, OPEN_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_pool, "scale", Vector3.ONE, OPEN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func shut() -> void:
	is_open = false
	left = 0.0
	for pickup in pickups:
		if is_instance_valid(pickup):
			pickup.leave()
	pickups.clear()
	var tween := _begin()
	tween.tween_property(_hinge, "rotation:x", 0.0, SHUT_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(func() -> void:
		_rim.visible = false
		_pool.visible = false)


func _begin() -> Tween:
	if _swing:
		_swing.kill()
	_swing = create_tween().set_parallel()
	return _swing
