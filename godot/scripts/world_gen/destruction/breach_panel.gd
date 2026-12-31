extends StaticBody3D
## One breachable wall panel: cracked masonry, weathered plaster or bolted plywood, with
## crack lines and rebar so it reads as a way through before anyone spends a charge on it.

signal opened(panel: StaticBody3D)

const P := preload("res://scripts/world_gen/poi/poi_materials.gd")

enum Kind { MASONRY, PLASTER, PLYWOOD }

const HEALTH := {Kind.MASONRY: 28.0, Kind.PLASTER: 22.0, Kind.PLYWOOD: 18.0}
const WIDE := 1.28
const TALL := 2.22
const THICK := 0.16

var kind := Kind.MASONRY
var health := 28.0
var breached := false
var size := Vector2(WIDE, TALL)
## Extra bodies whose collision must go when this panel opens, such as a boarded door behind it.
var seals: Array[CollisionObject3D] = []
## Collision shapes on a shared POI body that fill this doorway.
var plugs: Array[CollisionShape3D] = []

var _shape: CollisionShape3D
var _shown: Node3D


func setup(what: Kind, wide := WIDE, tall := TALL) -> void:
	kind = what
	size = Vector2(wide, tall)
	health = float(HEALTH[kind])
	name = "BreachPanel"
	collision_layer = 1
	collision_mask = 0
	set_meta(&"surface", "stone" if kind != Kind.PLYWOOD else "wood")
	add_to_group("breakable")
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y, THICK)
	_shape.shape = box
	_shape.position.y = size.y * 0.5
	add_child(_shape)
	_shown = Node3D.new()
	_shown.name = "Look"
	add_child(_shown)
	_paint()


func aim_center() -> Vector3:
	return global_transform * Vector3(0, size.y * 0.5, 0)


func solid() -> bool:
	return not breached


func strike(_at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	var scale := 1.0
	match blow:
		&"blast":
			scale = 4.2
		&"ram":
			scale = 3.4
		&"melee":
			scale = 0.35
		_:
			scale = 0.2
	hurt(amount * scale, way)


func hurt(amount: float, _way := Vector3.ZERO) -> void:
	if breached or not is_finite(amount) or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	if health <= 0.0:
		open()


func open() -> void:
	if breached:
		return
	breached = true
	health = 0.0
	collision_layer = 0
	if _shape:
		_shape.disabled = true
	visible = false
	remove_from_group("breakable")
	for body in seals:
		if is_instance_valid(body):
			body.collision_layer = 0
			body.visible = false
	for plug in plugs:
		if is_instance_valid(plug):
			plug.disabled = true
	opened.emit(self)


## As it was built. In a shared world somebody has walled it up again in the meantime.
func mend() -> void:
	breached = false
	health = float(HEALTH[kind])
	collision_layer = 1
	_shape.disabled = false
	visible = true
	add_to_group("breakable")
	for body in seals:
		if is_instance_valid(body):
			body.collision_layer = 1
			body.visible = true
	for plug in plugs:
		if is_instance_valid(plug):
			plug.disabled = false


func _paint() -> void:
	var face := P.BRICK if kind == Kind.MASONRY else (P.CREAM.darkened(0.18) if kind == Kind.PLASTER else P.TIMBER)
	_box(Vector3(0, size.y * 0.5, 0), Vector3(size.x, size.y, THICK * 0.72), face)
	# Rebar frame, readable from the street.
	var iron := P.STEEL_DARK
	_box(Vector3(0, 0.06, THICK * 0.42), Vector3(size.x + 0.08, 0.08, 0.05), iron)
	_box(Vector3(0, size.y - 0.06, THICK * 0.42), Vector3(size.x + 0.08, 0.08, 0.05), iron)
	_box(Vector3(-size.x * 0.5, size.y * 0.5, THICK * 0.42), Vector3(0.08, size.y, 0.05), iron)
	_box(Vector3(size.x * 0.5, size.y * 0.5, THICK * 0.42), Vector3(0.08, size.y, 0.05), iron)
	_box(Vector3(0, size.y * 0.5, THICK * 0.42), Vector3(0.05, size.y - 0.1, 0.04), P.STEEL)
	_box(Vector3(0, size.y * 0.5, THICK * 0.42), Vector3(size.x - 0.1, 0.05, 0.04), P.STEEL)
	# Crack lines across the face.
	_box(Vector3(-0.12, size.y * 0.62, THICK * 0.5), Vector3(0.04, size.y * 0.55, 0.03), P.CHARCOAL, 0.35)
	_box(Vector3(0.18, size.y * 0.38, THICK * 0.5), Vector3(0.035, size.y * 0.42, 0.03), P.CHARCOAL, -0.42)
	_box(Vector3(0.02, size.y * 0.5, THICK * 0.5), Vector3(size.x * 0.55, 0.03, 0.03), P.CHARCOAL, 0.18)
	if kind == Kind.PLYWOOD:
		for y: float in [0.28, 0.72, 1.16, 1.6, 2.02]:
			_box(Vector3(0, y, THICK * 0.48), Vector3(size.x + 0.06, 0.07, 0.04), P.TIMBER_DARK)
		for x: float in [-0.48, 0.48]:
			for y: float in [0.22, 2.02]:
				_box(Vector3(x, y, THICK * 0.55), Vector3(0.08, 0.08, 0.05), P.STEEL)
	elif kind == Kind.PLASTER:
		_box(Vector3(0.22, size.y * 0.7, THICK * 0.46), Vector3(0.42, 0.28, 0.03), P.ADOBE.darkened(0.1))
		_box(Vector3(-0.28, size.y * 0.32, THICK * 0.46), Vector3(0.36, 0.22, 0.03), P.SAND.darkened(0.15))


func _box(at: Vector3, box_size: Vector3, tint: Color, lean := 0.0) -> void:
	var mesh := MeshInstance3D.new()
	var cube := BoxMesh.new()
	cube.size = box_size
	mesh.mesh = cube
	var coat := StandardMaterial3D.new()
	coat.albedo_color = tint
	coat.roughness = 0.92
	mesh.material_override = coat
	mesh.position = at
	mesh.rotation.z = lean
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_shown.add_child(mesh)
