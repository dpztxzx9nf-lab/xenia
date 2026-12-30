extends StaticBody3D
## A placed wood barricade or metal roadblock. Solid cover that zombies and bullets meet,
## with health, hit shake, damage tilt, and a shatter into flying scrap.

const Camp := preload("res://scripts/world_gen/props/camp_shapes.gd")

const WOOD_HP := 250.0
const METAL_HP := 500.0
const WOOD := Color("8A5A32")
const STEEL := Color("6E767C")

var kind := "wood"
var hp := WOOD_HP
var max_hp := WOOD_HP
var owner_id := 0
var fort_id := 0
var ghost := false
var yaw := 0.0

var _visual: Node3D
var _shake := 0.0
var _base_yaw := 0.0
var _cracks: Array[MeshInstance3D] = []
var _gone := false


func setup(what: String, id: int, who: int, as_ghost := false) -> void:
	kind = "metal" if what == "metal" else "wood"
	fort_id = id
	owner_id = who
	ghost = as_ghost
	max_hp = (METAL_HP if kind == "metal" else WOOD_HP) * SkillTrees.modifier("fort_hp_mult")
	hp = max_hp
	name = "Barricade%d" % id if not ghost else "GhostBarricade"
	collision_layer = 0 if ghost else 1
	collision_mask = 0
	add_to_group("fortifications")
	if not ghost:
		add_to_group("barricades")
	_build()


func footprint() -> Vector3:
	return Vector3(2.35, 1.42, 0.52) if kind == "metal" else Vector3(2.2, 1.32, 0.5)


func shot_hit(amount: float) -> void:
	hurt(maxf(amount, 0.0) * 16.0)


func take_hit(amount: float, _zone: int = 0) -> bool:
	hurt(amount)
	return hp <= 0.0


func hurt(amount: float) -> void:
	if ghost or _gone or amount <= 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	_shake = 0.18
	_show_wear()
	WorldSfx.play_3d("melee_hit_metal_crowbar" if kind == "metal" else "melee_hit_wood_bat", global_position, -4.0, 36.0, 8.0)
	var host := get_parent()
	if host and host.has_method("barricade_hurt"):
		host.barricade_hurt(self)
	if hp <= 0.0:
		shatter()


func repair() -> void:
	if ghost or _gone:
		return
	hp = max_hp
	_show_wear()
	WorldSfx.play_3d("hammer", global_position, -4.0, 22.0, 6.0)


func set_hp(left: float) -> void:
	if ghost or _gone:
		return
	hp = clampf(left, 0.0, max_hp)
	_show_wear()
	if hp <= 0.0:
		shatter()


func shatter() -> void:
	if ghost or _gone:
		return
	_gone = true
	collision_layer = 0
	WorldSfx.play_3d("clang" if kind == "metal" else "splinter", global_position, -2.0, 48.0, 10.0)
	_throw_scrap()
	if _visual:
		_visual.visible = false
	var host := get_parent()
	if host and host.has_method("barricade_broke"):
		host.barricade_broke(self)
	queue_free()


func paint_ghost(ok: bool) -> void:
	if not ghost:
		return
	var tint := Color(0.28, 0.86, 0.38, 0.42) if ok else Color(0.9, 0.22, 0.18, 0.42)
	_paint_tree(self, tint)


func _physics_process(delta: float) -> void:
	if ghost or _gone:
		return
	_shake = maxf(_shake - delta, 0.0)
	if _visual == null:
		return
	var wear := 1.0 - hp / maxf(max_hp, 1.0)
	var tilt := wear * 0.11
	var wobble := sin(Time.get_ticks_msec() * 0.04) * _shake * 0.08
	_visual.rotation = Vector3(tilt + wobble, 0.0, wobble * 0.6)
	_visual.position.x = wobble * 0.04


func _build() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	var metal := kind == "metal"
	_show(Camp.metal_barricade() if metal else Camp.wood_barricade())
	for i in 3:
		_cracks.append(_show(Camp.barricade_wear(metal, i)))
		_cracks[i].visible = false
	if ghost:
		return
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = footprint()
	shape.shape = box
	shape.position.y = box.size.y * 0.5
	add_child(shape)


func _show(piece: MeshInstance3D) -> MeshInstance3D:
	if ghost:
		piece.material_override = _paint()
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(piece)
	return piece


func _show_wear() -> void:
	var wear := 1.0 - hp / maxf(max_hp, 1.0)
	for i in _cracks.size():
		_cracks[i].visible = wear > 0.22 * float(i + 1)


func _throw_scrap() -> void:
	var host := get_parent()
	if host == null:
		return
	var bits := 7 if kind == "metal" else 8
	var tint := STEEL if kind == "metal" else WOOD
	for i in bits:
		var bit := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(randf_range(0.12, 0.38), randf_range(0.04, 0.1), randf_range(0.08, 0.22))
		bit.mesh = mesh
		bit.material_override = Boot.matte(tint.darkened(randf() * 0.2))
		host.add_child(bit)
		bit.global_position = global_position + Vector3(randf_range(-0.6, 0.6), randf_range(0.3, 1.1), randf_range(-0.3, 0.3))
		bit.set_meta("scrap_vel", Vector3(randf_range(-3.2, 3.2), randf_range(2.4, 5.2), randf_range(-3.2, 3.2)))
		bit.set_meta("scrap_life", 1.15)
		bit.add_to_group("fort_scrap")


func _paint() -> StandardMaterial3D:
	var mat := Boot.matte(Color.WHITE)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.28, 0.86, 0.38, 0.42)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _paint_tree(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mat := (node as MeshInstance3D).material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = tint
	for child in node.get_children():
		_paint_tree(child, tint)
