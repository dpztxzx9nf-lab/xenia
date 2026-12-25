extends StaticBody3D
## One reinforced wall in a perimeter slot. Unbuilt, it is only a row of stakes. Built, it
## stops everyone until siege blows open a hole that bodies can walk through.

signal battered(wall: StaticBody3D)
signal breached(wall: StaticBody3D)

const Look := preload("res://scripts/world_gen/base_fortifications/fort_mesh.gd")
const Kit := preload("res://scripts/world_gen/poi_generator_mesh.gd")

const HP := [0.0, 96.0, 180.0, 300.0]
const REACH := 1.9

var slot := &""
var long := 4.8
var tier := 0
var hp := 0.0
var max_hp := 0.0

var _shown: Node3D
var _shape: CollisionShape3D
var _spark: MeshInstance3D


func setup(id: StringName, length: float) -> void:
	name = "FortWall_%s" % String(id)
	slot = id
	long = length
	collision_layer = 0
	collision_mask = 0
	_shape = CollisionShape3D.new()
	var block := BoxShape3D.new()
	block.size = Vector3(long, 2.4, 0.34)
	_shape.shape = block
	_shape.position.y = 1.2
	add_child(_shape)
	_shown = Node3D.new()
	_shown.name = "Look"
	add_child(_shown)
	_spark = Kit.box(self, Vector3(0, 1.2, 0.22), Vector3(0.18, 0.18, 0.18), Color("FFE08A"), true)
	_spark.visible = false
	_paint()


func built() -> bool:
	return tier > 0


func wear() -> int:
	if not built() or hp <= 0.0:
		return 2 if built() else 0
	if hp < max_hp * 0.6:
		return 1
	return 0


func breached_open() -> bool:
	return built() and hp <= 0.0


func solid() -> bool:
	return built() and hp > 0.0


func raise_to(next: int) -> void:
	tier = clampi(next, 0, 3)
	max_hp = HP[tier] * SkillTrees.modifier("fort_hp_mult")
	hp = max_hp
	_paint()


func hurt(amount: float, _way := Vector3.ZERO, _at := Vector3.INF) -> void:
	if not solid() or not is_finite(amount) or amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	_flash()
	WorldSfx.play_3d("melee_hit_wood_bat" if tier <= 1 else "melee_hit_metal_crowbar", global_position, -4.0, 36.0, 8.0)
	WorldStimuli.sound(WorldStimuli.Kind.CRASH, global_position, 18.0, self)
	_paint()
	if hp <= 0.0:
		breached.emit(self)
	elif wear() == 1:
		battered.emit(self)


func strike(at: Vector3, way: Vector3, amount: float, blow: StringName) -> void:
	hurt(amount * (3.0 if blow == &"melee" else 8.0), way, at)


func repair() -> void:
	if not built():
		return
	hp = max_hp
	_paint()
	WorldSfx.play_3d("gunsmith_snap", global_position, -6.0, 22.0, 6.0)


func gap_to(at: Vector3) -> float:
	var here := to_local(at)
	if absf(here.y) > 2.0:
		return INF
	return Vector2(maxf(absf(here.x) - long * 0.5, 0.0), here.z).length()


func aim_center() -> Vector3:
	return global_transform * Vector3(0, 1.2, 0)


func _paint() -> void:
	for child in _shown.get_children():
		child.queue_free()
	if not built():
		Look.stake_row(_shown, long)
		_stand(false)
		return
	Look.wall(_shown, long, tier, wear())
	_stand(solid())


func _stand(up: bool) -> void:
	collision_layer = 1 if up else 0
	if up:
		add_to_group(&"breakable")
		add_to_group(&"fortifications")
	else:
		remove_from_group(&"breakable")
		if built():
			add_to_group(&"fortifications")
		else:
			remove_from_group(&"fortifications")


func _flash() -> void:
	_spark.visible = true
	get_tree().create_timer(0.12).timeout.connect(func() -> void:
		if is_instance_valid(_spark):
			_spark.visible = false
	)
