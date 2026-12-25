class_name ImpactFx
extends Node3D
## Pooled material bursts: glass shards, wood splinters, plaster dust, AgX metal sparks,
## concrete chips and a dirt plume. A ring of slots is reused, so rapid fire never grows.

const Pool := preload("res://scripts/combat_vfx_pool.gd")
const Kind := Pool.Kind

const CAP := 48
const SPARK_GLOW := 1.45
const LIFE := 0.42

const GLASS := Color("D7F3FF")
const WOOD_LIGHT := Color("E2A35A")
const WOOD_DARK := Color("8A5226")
const PLASTER := Color("EDE6DA")
const SPARK := Color("FFC14A")
const SPARK_HOT := Color("FFF4C8")
const CONCRETE := Color("8E8A84")
const DIRT := Color("7D4E2A")
const FLESH := Color("D3202C")

var spawned := 0
var _live := 0
var _next := 0
var _slots: Array[Dictionary] = []
var _spark_paint: StandardMaterial3D


func _init() -> void:
	name = "ImpactFx"
	_spark_paint = StandardMaterial3D.new()
	_spark_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_paint.albedo_color = SPARK_HOT
	_spark_paint.emission_enabled = true
	_spark_paint.emission = SPARK
	_spark_paint.emission_energy_multiplier = SPARK_GLOW
	_spark_paint.disable_receive_shadows = true


func live() -> int:
	return _live


func cap() -> int:
	return CAP


func spark_glow() -> float:
	return _spark_paint.emission_energy_multiplier


func burst(host: Node, at: Vector3, normal: Vector3, surface: int, incoming: Vector3 = Vector3.ZERO, ricochet: bool = false) -> void:
	if _slots.size() < CAP:
		_grow()
	var slot: Dictionary = _slots[_next]
	_next = (_next + 1) % CAP
	if not bool(slot["busy"]):
		_live += 1
	slot["busy"] = true
	slot["left"] = LIFE
	spawned += 1
	normal = normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var away := normal
	if incoming.length_squared() > 0.0001 and incoming.dot(normal) < 0.0:
		away = (normal * 0.65 + incoming.normalized().bounce(normal)).normalized()
	at += normal * 0.02
	_draw_pool(host, at, normal, away, surface, ricochet)
	_place_burst(slot, at, away, surface, ricochet)
	set_process(true)


func _grow() -> void:
	while _slots.size() < CAP:
		var root := Node3D.new()
		root.visible = false
		add_child(root)
		var chips: Array[MeshInstance3D] = []
		for i in 5:
			var chip := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			mesh.size = Vector3(0.035, 0.012, 0.018)
			chip.mesh = mesh
			chip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chip.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			root.add_child(chip)
			chips.append(chip)
		var spark := MeshInstance3D.new()
		var streak := BoxMesh.new()
		streak.size = Vector3(0.08, 0.012, 0.012)
		spark.mesh = streak
		spark.material_override = _spark_paint
		spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(spark)
		_slots.append({"root": root, "chips": chips, "spark": spark, "busy": false, "left": 0.0})


func _place_burst(slot: Dictionary, at: Vector3, away: Vector3, surface: int, ricochet: bool) -> void:
	var root: Node3D = slot["root"]
	root.global_position = at
	root.visible = true
	var chips: Array = slot["chips"]
	var tint := _tint(surface)
	for i in chips.size():
		var chip: MeshInstance3D = chips[i]
		chip.visible = surface != MaterialClassifier.Surface.FLESH or i < 2
		chip.position = away * 0.02 * float(i)
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
		paint.albedo_color = tint if i % 2 == 0 else tint.darkened(0.18)
		if surface in [MaterialClassifier.Surface.SHEET_METAL, MaterialClassifier.Surface.REINFORCED_STEEL] or ricochet:
			paint.metallic = 0.7
			paint.emission_enabled = true
			paint.emission = SPARK
			paint.emission_energy_multiplier = SPARK_GLOW
		chip.material_override = paint
	var spark: MeshInstance3D = slot["spark"]
	var metal := surface in [MaterialClassifier.Surface.SHEET_METAL, MaterialClassifier.Surface.REINFORCED_STEEL] or ricochet
	spark.visible = metal
	if metal:
		spark.look_at(at + away, Vector3.UP if absf(away.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT)


func _draw_pool(host: Node, at: Vector3, normal: Vector3, away: Vector3, surface: int, ricochet: bool) -> void:
	var pool := Pool.of(host if host else self)
	if pool == null:
		return
	match surface:
		MaterialClassifier.Surface.GLASS:
			_chips(pool, at, away, 8, 4.2, GLASS, 0.016)
			_puffs(pool, at, normal, 3, 1.8, Color("F4FBFF"), 0.05)
		MaterialClassifier.Surface.WOOD:
			_chips(pool, at, away, 8, 3.4, WOOD_LIGHT, 0.020)
			_chips(pool, at, away, 4, 2.6, WOOD_DARK, 0.022)
			_puffs(pool, at, normal, 4, 2.0, Color("E6C596"), 0.07)
		MaterialClassifier.Surface.DRYWALL:
			_puffs(pool, at, normal, 8, 2.6, PLASTER, 0.10)
			_chips(pool, at, away, 4, 2.2, Color("C8C0B4"), 0.016)
		MaterialClassifier.Surface.SHEET_METAL, MaterialClassifier.Surface.REINFORCED_STEEL:
			pool.piece(Kind.STAR, at, Vector3.ZERO, SPARK_HOT, 0.22, 0.10, 0.0, 1.0)
			_sparks(pool, at, away, 14 if ricochet else 10, 8.2)
			_chips(pool, at, away, 2, 2.4, Color("4A4F57"), 0.012)
		MaterialClassifier.Surface.CONCRETE:
			_puffs(pool, at, normal, 8, 3.0, Color("E4E0D6"), 0.11)
			_chips(pool, at, away, 7, 4.0, CONCRETE, 0.024)
		MaterialClassifier.Surface.DIRT:
			_puffs(pool, at, normal, 8, 2.8, Color("C98F52"), 0.11)
			_chips(pool, at, away, 6, 3.4, DIRT, 0.024)
		MaterialClassifier.Surface.FLESH:
			_chips(pool, at, away, 6, 2.6, FLESH, 0.016)
			_puffs(pool, at, away, 2, 1.4, FLESH, 0.05)
		_:
			_puffs(pool, at, normal, 6, 2.4, PLASTER, 0.08)


func _tint(surface: int) -> Color:
	match surface:
		MaterialClassifier.Surface.GLASS:
			return GLASS
		MaterialClassifier.Surface.WOOD:
			return WOOD_LIGHT
		MaterialClassifier.Surface.DRYWALL:
			return PLASTER
		MaterialClassifier.Surface.SHEET_METAL, MaterialClassifier.Surface.REINFORCED_STEEL:
			return SPARK
		MaterialClassifier.Surface.CONCRETE:
			return CONCRETE
		MaterialClassifier.Surface.DIRT:
			return DIRT
		MaterialClassifier.Surface.FLESH:
			return FLESH
		_:
			return PLASTER


func _sparks(pool: Node3D, at: Vector3, away: Vector3, amount: int, speed: float) -> void:
	for i in amount:
		pool.piece(Kind.SPARK, at, _cone(away, 0.62) * speed * randf_range(0.35, 1.15), SPARK_HOT if i % 2 == 0 else SPARK, 0.012, randf_range(0.14, 0.32), 13.0, 2.0, 1.0)


func _chips(pool: Node3D, at: Vector3, away: Vector3, amount: int, speed: float, color: Color, size: float) -> void:
	for i in amount:
		pool.piece(Kind.CHIP, at, _cone(away, 0.7) * speed * randf_range(0.4, 1.1), color, size, randf_range(0.28, 0.52), 9.8, 1.3, 1.4)


func _puffs(pool: Node3D, at: Vector3, away: Vector3, amount: int, speed: float, color: Color, size: float) -> void:
	for i in amount:
		pool.piece(Kind.PUFF, at, _cone(away, 0.75) * speed * randf_range(0.25, 0.7), color, size, randf_range(0.18, 0.32), 1.4, 4.5)


func _cone(away: Vector3, wide: float) -> Vector3:
	var axis := away.normalized() if away.length_squared() > 0.0001 else Vector3.UP
	var side := axis.cross(Vector3.UP)
	if side.length() < 0.05:
		side = axis.cross(Vector3.RIGHT)
	side = side.normalized()
	var lift := side.cross(axis).normalized()
	return (axis + side * randf_range(-wide, wide) + lift * randf_range(-wide, wide)).normalized()


func _process(delta: float) -> void:
	var any := false
	for slot in _slots:
		if not bool(slot["busy"]):
			continue
		slot["left"] = float(slot["left"]) - delta
		var root: Node3D = slot["root"]
		root.position += Vector3.UP * delta * 0.15
		if float(slot["left"]) <= 0.0:
			slot["busy"] = false
			root.visible = false
			_live = maxi(_live - 1, 0)
		else:
			any = true
	if not any:
		set_process(false)
