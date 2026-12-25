extends StaticBody3D
## The compound gate. It swings open and shut for players and vehicles, locks with a lit
## indicator, and takes siege blows while it is shut.

signal swung(gate: StaticBody3D)

const Look := preload("res://scripts/world_gen/base_fortifications/fort_mesh.gd")
const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")
const Slots := preload("res://scripts/world_gen/base_fortifications/fort_slots.gd")

const HP := 140.0
const SWING := deg_to_rad(98.0)
const SWING_SECONDS := 0.42
const REACH := 2.2

var open := true
var locked := false
var hp := HP
var max_hp := HP

var _shape: CollisionShape3D
var _left: Node3D
var _right: Node3D
var _lamp: MeshInstance3D
var _moving: Tween
var _spark: MeshInstance3D


func setup() -> void:
	name = "CompoundGate"
	collision_layer = 0
	collision_mask = 0
	_shape = CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(Slots.GATE_WIDE, Slots.GATE_TALL, 0.16)
	_shape.shape = block
	_shape.position.y = Slots.GATE_TALL * 0.5
	add_child(_shape)
	_left = Node3D.new()
	_left.position = Vector3(-Slots.GATE_WIDE * 0.5, 0, 0)
	add_child(_left)
	var left_leaf := Node3D.new()
	left_leaf.position = Vector3(Slots.GATE_WIDE * 0.25, 0, 0)
	_left.add_child(left_leaf)
	Look.gate_leaf(left_leaf, Slots.GATE_WIDE * 0.5 - 0.04, Slots.GATE_TALL, false)
	_right = Node3D.new()
	_right.position = Vector3(Slots.GATE_WIDE * 0.5, 0, 0)
	add_child(_right)
	var right_leaf := Node3D.new()
	right_leaf.position = Vector3(-Slots.GATE_WIDE * 0.25, 0, 0)
	_right.add_child(right_leaf)
	Look.gate_leaf(right_leaf, Slots.GATE_WIDE * 0.5 - 0.04, Slots.GATE_TALL, false)
	Kit.box(self, Vector3(-Slots.GATE_WIDE * 0.5 - 0.12, 1.4, 0), Vector3(0.22, 2.8, 0.22), Look.TIMBER_DARK)
	Kit.box(self, Vector3(Slots.GATE_WIDE * 0.5 + 0.12, 1.4, 0), Vector3(0.22, 2.8, 0.22), Look.TIMBER_DARK)
	_lamp = Kit.box(self, Vector3(Slots.GATE_WIDE * 0.5 + 0.12, 2.55, 0.16), Vector3(0.16, 0.16, 0.08), Look.LOCK_GREEN)
	_lamp.name = "LockLamp"
	_spark = Kit.box(self, Vector3(0, 1.3, 0.2), Vector3(0.2, 0.2, 0.2), Color("FFE08A"), true)
	_spark.visible = false
	max_hp = HP * SkillTrees.modifier("fort_hp_mult")
	hp = max_hp
	set_open(true, true)
	_paint_lock()


func shut() -> bool:
	return not open and hp > 0.0


func wear() -> int:
	if hp <= 0.0:
		return 2
	if hp < max_hp * 0.6:
		return 1
	return 0


func set_open(want: bool, instant := false) -> void:
	if locked and want:
		return
	if hp <= 0.0 and not want:
		return
	open = want
	_stand(shut())
	_swing(instant)
	_paint_lock()
	swung.emit(self)


func set_locked(want: bool) -> void:
	if want and open:
		set_open(false)
	locked = want and not open
	_paint_lock()


func toggle() -> void:
	if locked:
		return
	set_open(not open)


func hurt(amount: float, _way := Vector3.ZERO, _at := Vector3.INF) -> void:
	if not shut() or not is_finite(amount) or amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	_spark.visible = true
	get_tree().create_timer(0.12).timeout.connect(func() -> void:
		if is_instance_valid(_spark):
			_spark.visible = false
	)
	WorldSfx.play_3d("melee_hit_wood_bat", global_position, -4.0, 36.0, 8.0)
	WorldStimuli.sound(WorldStimuli.Kind.CRASH, global_position, 20.0, self)
	if hp <= 0.0:
		locked = false
		open = true
		_stand(false)
		_swing(false)
		_paint_lock()


func strike(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	hurt(amount * (3.0 if blow == &"melee" else 8.0), way, at)


func repair() -> void:
	hp = max_hp
	_paint_lock()
	WorldSfx.play_3d("gunsmith_snap", global_position, -6.0, 22.0, 6.0)


func gap_to(at: Vector3) -> float:
	var here := to_local(at)
	if absf(here.y) > 2.2:
		return INF
	return Vector2(maxf(absf(here.x) - Slots.GATE_WIDE * 0.5, 0.0), here.z).length()


func aim_center() -> Vector3:
	return global_transform * Vector3(0, Slots.GATE_TALL * 0.5, 0)


## True if someone at `from`, close by, has this shut gate between them and `to`.
func stands_between(from: Vector3, to: Vector3) -> bool:
	if not shut():
		return false
	var a := to_local(from)
	if absf(a.z) > 1.6 or absf(a.x) > Slots.GATE_WIDE * 0.5 + 0.7 or absf(a.y) > 1.6:
		return false
	var b := to_local(to)
	return a.z * b.z < 0.0 and absf(b.z) < 16.0


func lamp_on() -> bool:
	return locked or not open


func _stand(up: bool) -> void:
	collision_layer = 1 if up else 0
	if up:
		add_to_group(&"breakable")
		add_to_group(&"hinged_doors")
	else:
		remove_from_group(&"breakable")
		remove_from_group(&"hinged_doors")


func _swing(instant: bool) -> void:
	var yaw := 0.0 if not open else SWING
	if instant:
		_left.rotation.y = yaw
		_right.rotation.y = -yaw
		return
	if _moving:
		_moving.kill()
	_moving = create_tween().set_parallel()
	_moving.tween_property(_left, "rotation:y", yaw, SWING_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_moving.tween_property(_right, "rotation:y", -yaw, SWING_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _paint_lock() -> void:
	var on := locked
	_lamp.material_override = Look.glow_paint(Look.LOCK_RED if on else Look.LOCK_GREEN, true)
