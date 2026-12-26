extends RigidBody3D
## A bucket that is knocked about, or a sofa that is good cover and shows what it has stopped.
## It stands frozen, and costs nothing, until something sends it flying; when it has come to
## rest it is frozen again where it lies. Front to +z.
##
## Any blow sends the bucket off. The sofa is too heavy for that: shots and swings leave holes
## with the stuffing coming out, and in time tear its cushions off. A vehicle or a blast throws it.

signal knocked(thing: Node3D, at: Vector3)
## A cushion came off at this place in the scene.
signal shed(thing: Node3D, at: Vector3, way: Vector3)

const Models := preload("res://scripts/world_gen/simready/simready_models.gd")

const PLANS: Dictionary[StringName, Dictionary] = {
	&"bucket": {"size": Vector3(0.32, 0.26, 0.32), "mass": 1.2, "throw": {&"shot": 4.2, &"melee": 5.5, &"bite": 2.0, &"ram": 9.0, &"blast": 9.0}},
	&"sofa": {"size": Vector3(1.52, 0.73, 0.7), "mass": 45.0, "throw": {&"ram": 5.5, &"blast": 4.6}},
}
const TEARS := 8  # Holes in one sofa. Past that the oldest moves.
const CUSHION_EVERY := 3.0  # Damage, in the weapons' own.
const CUSHIONS: Array[Vector3] = [Vector3(-0.35, 0.49, 0.08), Vector3(0.35, 0.49, 0.08)]
const LONGEST := 6.0
const FOAM := Color("e9ddb8")
const LEATHER := Color("7d7b79")

var id := &"bucket"
var pad := &""
var spot := Vector3.ZERO
var yaw := 0.0
var size := Vector3.ONE
var grounded := false
## Out of its place or torn, so it is put right again later.
var broken := false
var harm := 0.0
var left := 0.0
var loose := false

var _loose_for := 0.0
var _still_for := 0.0
var _tears: Array[MeshInstance3D] = []
var _torn := 0
var _bare: Array[MeshInstance3D] = []

static var _foam: StandardMaterial3D
static var _tuft: SphereMesh
static var _slab: BoxMesh


func setup(what: StringName, place: StringName, at: Vector3, facing: float) -> void:
	id = what
	var plan := PLANS[what]
	name = "SimReady" + String(what).to_pascal_case()
	pad = place
	spot = at
	yaw = facing
	size = plan["size"]
	mass = plan["mass"]
	position = at
	rotation.y = facing
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	angular_damp = 1.2
	linear_damp = 0.2
	collision_layer = 0
	collision_mask = 1
	visible = false
	set_meta(&"surface", "wood")
	set_physics_process(false)
	var shape := CollisionShape3D.new()
	if what == &"bucket":
		var can := CylinderShape3D.new()
		can.radius = size.x * 0.5
		can.height = size.y
		shape.shape = can
	else:
		var block := BoxShape3D.new()
		block.size = size
		shape.shape = block
	shape.position.y = size.y * 0.5
	add_child(shape)
	Models.show_all(self, what)
	if what == &"sofa":
		_pad_out()


func _pad_out() -> void:
	if _foam == null:
		_foam = StandardMaterial3D.new()
		_foam.albedo_color = FOAM
		_foam.roughness = 1.0
		_tuft = SphereMesh.new()
		_tuft.radius = 0.055
		_tuft.height = 0.06
		_tuft.radial_segments = 8
		_tuft.rings = 4
		_slab = BoxMesh.new()
		_slab.size = Vector3(0.6, 0.06, 0.46)
	for at in CUSHIONS:
		_bare.append(_patch(_slab, at))


func _patch(mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var shown := MeshInstance3D.new()
	shown.name = "Stuffing"
	shown.mesh = mesh
	shown.material_override = _foam
	shown.position = at
	shown.visible = false
	shown.visibility_range_end = Models.MODELS[id]["sight"]
	shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shown)
	return shown


func ground(at: Vector3) -> void:
	spot = at
	grounded = true
	visible = true
	_put_back()


func aim_center() -> Vector3:
	return global_transform * Vector3(0, size.y * 0.5, 0)


func strike(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	if not grounded or not is_finite(amount) or amount <= 0.0:
		return
	broken = true
	knocked.emit(self, at)
	if id == &"sofa" and blow != &"bite":
		_tear(at, way, amount, blow)
	var throw: Dictionary = PLANS[id]["throw"]
	if throw.has(blow):
		_fly(at, way, throw[blow], blow)


func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
	strike(at if at.is_finite() else aim_center(), way, amount, &"bite")


func _tear(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	if blow == &"shot" or blow == &"melee":
		var tuft: MeshInstance3D
		if _tears.size() < TEARS:
			tuft = _patch(_tuft, Vector3.ZERO)
		else:
			tuft = _tears.pop_front()
		_tears.append(tuft)
		tuft.visible = true
		tuft.position = to_local(at)
		tuft.rotation = Vector3(randf() * TAU, randf() * TAU, 0)
		tuft.scale = Vector3.ONE * randf_range(0.8, 1.4)
	harm += amount
	while _torn < CUSHIONS.size() and harm >= CUSHION_EVERY * (_torn + 1):
		_bare[_torn].visible = true
		shed.emit(self, global_transform * (CUSHIONS[_torn] + Vector3.UP * 0.15), way)
		_torn += 1


func _fly(at: Vector3, way: Vector3, speed: float, blow: StringName) -> void:
	var flat := way.slide(Vector3.UP)
	flat = flat.normalized() if flat.length() > 0.05 else global_basis.z
	freeze = false
	loose = true
	_loose_for = 0.0
	_still_for = 0.0
	set_physics_process(true)
	if blow == &"ram":
		# Out of the way at once, or the vehicle would have hit a wall.
		collision_layer = 0
		remove_from_group(&"breakable")
		speed = maxf(speed, way.length() * 0.7)
	sleeping = false
	linear_velocity = (flat + Vector3.UP * randf_range(0.35, 0.55)) * minf(speed, 13.0)
	var arm := at - aim_center()
	var spin := 1.0 if id == &"sofa" else 7.0
	angular_velocity = (Vector3.UP.cross(flat) * randf_range(0.7, 1.3) + arm.cross(flat) * 2.0) * spin


func _physics_process(delta: float) -> void:
	_loose_for += delta
	_still_for = _still_for + delta if linear_velocity.length() < 0.12 and angular_velocity.length() < 0.3 else 0.0
	if position.y < spot.y - 8.0:
		mend()
		return
	if _still_for < 0.3 and _loose_for < LONGEST:
		return
	if collision_layer == 0 and _under_someone():
		return
	_settle_down()


func _under_someone() -> bool:
	for body: Node in get_tree().get_nodes_in_group(&"vehicles"):
		if body is Node3D and (body as Node3D).global_position.distance_to(global_position) < 4.0:
			return true
	return false


func _settle_down() -> void:
	loose = false
	set_physics_process(false)
	freeze = true
	collision_layer = 1
	add_to_group(&"breakable")


func _put_back() -> void:
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_settle_down()
	transform = Transform3D(Basis(Vector3.UP, yaw), spot)
	reset_physics_interpolation()


func mend() -> void:
	broken = false
	harm = 0.0
	left = 0.0
	_torn = 0
	for patch: MeshInstance3D in _tears + _bare:
		patch.visible = false
	for tuft in _tears:
		tuft.queue_free()
	_tears.clear()
	_put_back()
