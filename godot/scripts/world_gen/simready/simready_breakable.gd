extends StaticBody3D
## A wooden pallet leaning on a wall, or a coffee table. A vehicle, a heavy round, a swing that
## lands, a blast, a zombie or a few lighter shots break it, as they do a length of fence. What
## is left lies there and stops nobody, until it is put back. Front to +z, and a pallet leans to -z.

signal knocked(thing: Node3D, at: Vector3)
signal splintered(thing: Node3D, at: Vector3, way: Vector3)

const Models := preload("res://scripts/world_gen/simready/simready_models.gd")
const Fence := preload("res://scripts/world_gen/no_fake_props/wood_fence.gd")

## `planks` are the sizes of what flies off.
const PLANS: Dictionary[StringName, Dictionary] = {
	&"pallet": {"size": Vector3(1.19, 0.9, 0.3), "middle": Vector3(0, 0.45, 0.06), "tint": Color("c09a68"), "health": 2.6,
		"planks": [Vector3(0.95, 0.1, 0.03), Vector3(0.6, 0.1, 0.03), Vector3(0.14, 0.09, 0.09)]},
	&"table": {"size": Vector3(1.2, 0.44, 0.6), "middle": Vector3(0, 0.22, 0), "tint": Color("7a4f2b"), "health": 2.0,
		"planks": [Vector3(0.6, 0.03, 0.3), Vector3(0.4, 0.03, 0.2), Vector3(0.5, 0.03, 0.12)]},
}
const LEAN := 1.36  # Radians a pallet is stood up from lying flat.

var id := &"pallet"
var pad := &""
var spot := Vector3.ZERO
var yaw := 0.0
var size := Vector3.ONE
var tint := Color.WHITE
var grounded := false
var broken := false
var broken_by := &""
var health := 1.0
var left := 0.0

var _look: Node3D
var _rest: Node3D


func setup(what: StringName, place: StringName, at: Vector3, facing: float) -> void:
	id = what
	var plan := PLANS[what]
	name = "SimReady" + String(what).to_pascal_case()
	pad = place
	spot = at
	yaw = facing
	size = plan["size"]
	tint = plan["tint"]
	health = plan["health"]
	position = at
	rotation.y = facing
	collision_layer = 0
	visible = false
	set_meta(&"surface", "wood")
	var shape := CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = size
	shape.shape = block
	shape.position = plan["middle"]
	add_child(shape)
	_look = Node3D.new()
	add_child(_look)
	Models.show_all(_look, what)
	if what == &"pallet":
		_look.transform = Transform3D(Basis(Vector3.RIGHT, LEAN), Vector3(0, 0.444, 0))
	_rest = _remains()
	_rest.visible = false
	add_child(_rest)


## A pallet leaves a few boards, and a table its two steel ends, lying flat.
func _remains() -> Node3D:
	var rest := Node3D.new()
	if id == &"pallet":
		var board := BoxMesh.new()
		board.size = Vector3(1.1, 0.03, 0.1)
		for row: Array in [[Vector3(-0.1, 0.016, 0.1), 0.2], [Vector3(0.15, 0.016, 0.35), -0.35], [Vector3(0.05, 0.046, 0.24), 0.75]]:
			var shown := MeshInstance3D.new()
			shown.name = "Board"
			shown.mesh = board
			shown.material_override = _board_coat()
			shown.transform = Transform3D(Basis(Vector3.UP, row[1]), row[0])
			shown.visibility_range_end = 60.0
			shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rest.add_child(shown)
		return rest
	var ends := Models.table_ends()
	for k in 2:
		var side := k * 2.0 - 1.0
		var fallen := Node3D.new()
		fallen.transform = Transform3D(Basis(Vector3.UP, 0.35 * side) * Basis(Vector3.BACK, -side * PI * 0.5), Vector3(0.34 * side, 0.02, 0.06 * side))
		rest.add_child(fallen)
		Models.show_part(fallen, id, {"mesh": ends[k], "at": Models.parts(id)[0]["at"]}, Vector3(0.59 * side, 0.22, 0))
	return rest


static var _board: StandardMaterial3D


static func _board_coat() -> StandardMaterial3D:
	if _board == null:
		_board = StandardMaterial3D.new()
		_board.albedo_color = PLANS[&"pallet"]["tint"]
		_board.roughness = 0.85
	return _board


func ground(at: Vector3) -> void:
	position = at
	spot = at
	grounded = true
	visible = true
	_stand(true)


func _stand(up: bool) -> void:
	collision_layer = 1 if up else 0
	for group: StringName in [&"breakable", &"low_cover"]:
		if up:
			add_to_group(group)
		else:
			remove_from_group(group)


func aim_center() -> Vector3:
	return global_transform * (PLANS[id]["middle"] as Vector3)


func planks() -> Array:
	return PLANS[id]["planks"]


func strike(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	if broken or not grounded or not is_finite(amount) or amount <= 0.0:
		return
	health -= amount * (Fence.PER_BLOW if blow == &"melee" else 1.0)
	if blow == &"ram" or amount >= Fence.HEAVY:
		health = 0.0
	if health > 0.0:
		knocked.emit(self, at)
		return
	broken = true
	broken_by = blow
	_stand(false)
	_look.visible = false
	_rest.visible = true
	splintered.emit(self, at, way)


func hurt(amount: float, way := Vector3.ZERO, at := Vector3.INF) -> void:
	strike(at if at.is_finite() else aim_center(), way, amount * Fence.PER_BITE, &"bite")


func mend() -> void:
	broken = false
	health = PLANS[id]["health"]
	left = 0.0
	_look.visible = true
	_rest.visible = false
	_stand(true)
