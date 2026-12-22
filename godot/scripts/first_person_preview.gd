extends Node3D
## Camera-only display of the already equipped game asset. Owns no input or gameplay state.

const WeaponModel = preload("res://scripts/rifle_mockup.gd")
const Avatar = preload("res://scripts/mockup_human.gd")
const PISTOLS := ["glock", "m18", "deagle"]

var _model := WeaponModel.new()
var _kind := ""
var _clock := 0.0
var _facing := PI * 0.5
var _steady := 0.0
var _arms: Array[MeshInstance3D] = []
var _cuffs: Array[MeshInstance3D] = []
var _cuff_mat: StandardMaterial3D
var _glock_top := 0.19
var _glock_centerline := 0.0
var _glock_marks: Node3D
var _glock_aim := 0.0
var _glock_run := 0.0
var _glock_reload := 0.0
var _show_sight := false
var _hands: Array[MeshInstance3D] = []


func _ready() -> void:
	add_child(_model)
	_model.hide()
	# Low-poly framing, using the same palette as the existing character.
	var skin := Boot.matte(Boot.SKIN.darkened(0.20))
	_cuff_mat = Boot.matte(Boot.player_shirt)
	for i in 2:
		var arm := CylinderMesh.new()
		arm.top_radius = 0.034
		arm.bottom_radius = 0.049
		arm.height = 1.0
		arm.radial_segments = 8
		_arms.append(_new_piece(arm, skin))
		var hand := CapsuleMesh.new()
		hand.radius = 0.037
		hand.height = 0.094
		hand.radial_segments = 8
		hand.rings = 3
		_hands.append(_new_piece(hand, skin))
		var cuff := CylinderMesh.new()
		cuff.top_radius = 0.048
		cuff.bottom_radius = 0.052
		cuff.height = 1.0
		cuff.radial_segments = 8
		_cuffs.append(_new_piece(cuff, _cuff_mat))


func _new_piece(mesh: Mesh, material: Material) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.material_override = material
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(piece)
	piece.hide()
	return piece


func _place_arm(index: int, wrist: Vector3, edge: Vector3) -> void:
	var length := wrist.distance_to(edge)
	var direction := (wrist - edge).normalized()
	var orient := Basis(Quaternion(Vector3.UP, direction))
	_arms[index].transform = Transform3D(orient * Basis.from_scale(Vector3(1.0, length, 1.0)), (wrist + edge) * 0.5)
	_hands[index].transform = Transform3D(orient, wrist + direction * 0.015)
	var cut := 0.38 * length
	_cuffs[index].transform = Transform3D(orient * Basis.from_scale(Vector3(1.0, cut, 1.0)), edge + direction * cut * 0.5)


func is_sight_picture_active() -> bool:
	return is_visible_in_tree() and _show_sight


func _decorate_glock() -> void:
	# These are high-contrast marks for this stylized game mesh, not gameplay hit markers.
	var shell := _model.get_child(0) as MeshInstance3D
	if shell == null or shell.mesh == null:
		return
	var box := shell.mesh.get_aabb()
	_glock_centerline = box.get_center().z
	_glock_top = box.end.y + 0.029
	var back := box.position.x + 0.035
	var front := box.end.x - 0.040
	_glock_marks = Node3D.new()
	_model.add_child(_glock_marks)
	var dark := Boot.matte(Color("30343D"))
	# The traced game asset reads paper-thin from behind. Give only this
	# camera model a simple solid silhouette through the alignment transition.
	_add_mark(Vector3(back + 0.018, box.end.y - 0.018, _glock_centerline), Vector3(0.105, 0.049, 0.078), dark)
	var ink := Boot.matte(Color("D9EDAD"))
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for side in [-1.0, 1.0]:
		_add_mark(Vector3(back, _glock_top - 0.020, _glock_centerline + side * 0.030), Vector3(0.031, 0.034, 0.017), dark)
		_add_mark(Vector3(back - 0.016, _glock_top - 0.014, _glock_centerline + side * 0.031), Vector3(0.003, 0.007, 0.010), ink)
	_add_mark(Vector3(front, _glock_top - 0.013, _glock_centerline), Vector3(0.025, 0.031, 0.019), dark)
	_add_mark(Vector3(front - 0.013, _glock_top, _glock_centerline), Vector3(0.003, 0.010, 0.011), ink)


func _add_mark(at: Vector3, size: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var piece := _new_piece(mesh, material)
	piece.reparent(_glock_marks, false)
	piece.position = at
	piece.show()


func _present_glock(player: CharacterBody3D, aim: bool, tactical: bool, movement: float, delta: float) -> void:
	var reloading := bool(player.get("_reloading"))
	var running := (bool(player.get("net_sprinting")) or tactical) and not aim and not reloading
	var blend := 1.0 - exp(-21.0 * delta)
	_glock_aim = lerpf(_glock_aim, 1.0 if aim and not reloading else 0.0, blend)
	_glock_run = lerpf(_glock_run, 1.0 if running else 0.0, blend)
	var reload_goal := 0.0
	if reloading:
		var duration := float(Weapons.spec(_kind).get("reload", 1.0))
		var phase := clampf(1.0 - float(player.get("_reload_left")) / maxf(duration, 0.01), 0.0, 1.0)
		reload_goal = smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.68, 1.0, phase))
	_glock_reload = lerpf(_glock_reload, reload_goal, blend)
	var size := _model.scale.x
	var hip := Vector3(0.205, -0.285, -0.50)
	var sight := Vector3(-_glock_centerline * _model.scale.z, -_glock_top * size, -0.46)
	var amount := (1.0 - _glock_aim) * (0.002 + 0.008 * movement)
	var sway := Vector3(sin(_clock) * amount, sin(_clock * 1.7) * amount * 0.65, 0.0)
	_model.position = hip.lerp(sight, _glock_aim) + sway + Vector3(0.095, -0.10, 0.050) * _glock_run + Vector3(0.075, -0.27, 0.09) * _glock_reload
	_model.rotation = Vector3(-0.04 * (1.0 - _glock_aim) - 0.28 * _glock_run, _facing + 0.14 * _glock_run, -0.10 * (1.0 - _glock_aim) - 0.22 * _glock_run + 0.45 * _glock_reload)
	_show_sight = _glock_aim >= 0.985 and not reloading and _glock_reload < 0.01


func present(player: CharacterBody3D, aim: bool, tactical: bool, delta: float) -> void:
	var equipped := String(player.get("weapon"))
	if equipped != _kind:
		_kind = equipped
		_glock_marks = null
		_glock_aim = 0.0
		_glock_run = 0.0
		_glock_reload = 0.0
		_model.show_kind(_kind)
		if _kind == "glock":
			_decorate_glock()
		_model.scale = Vector3.ONE * float(Avatar.WEAPON_SCALE.get(_kind, 1.0))
		if _kind == "glock":
			_model.scale.z *= 1.4
		var tip: Vector3 = _model.get_meta("muzzle_local", Vector3.RIGHT)
		_facing = PI * 0.5 if tip.x >= 0.0 else -PI * 0.5
		for mesh: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_show_sight = false
	_model.visible = not _kind.is_empty() and not bool(player.get("dying"))
	# Pace wears short sleeves, so the forearm stays bare.
	_cuff_mat.albedo_color = Boot.SKIN.darkened(0.20) if Boot.player_skin == "pace" else Boot.player_shirt.darkened(0.22)
	for i in 2:
		_arms[i].visible = _model.visible
		_hands[i].visible = _model.visible
		_cuffs[i].visible = _model.visible
	if not _model.visible:
		return
	_steady = lerpf(_steady, 1.0 if aim else 0.0, 1.0 - exp(-18.0 * delta))
	var pistol := _kind in PISTOLS
	var movement := clampf(float(player.get("net_speed")) * 0.14, 0.0, 1.0)
	_clock += delta * (2.5 + movement * 8.0)
	if _kind == "glock":
		_present_glock(player, aim, tactical, movement, delta)
	else:
		var move_amount := lerpf(0.0025, 0.015, movement) * (1.0 - _steady * 0.85)
		var sway := Vector3(sin(_clock) * move_amount, sin(_clock * 2.0) * move_amount * 0.6, 0.0)
		var position_base := Vector3(0.22, -0.28, -0.48 if pistol else -0.63)
		# Keep the display asset below the reticle. Existing game aiming remains independent.
		position_base = position_base.lerp(Vector3(0.055, -0.16, position_base.z), _steady)
		_model.position = position_base + sway + (Vector3(0.035, -0.07, 0.0) if tactical else Vector3.ZERO)
		_model.rotation = Vector3(0.0, _facing, -0.06 + _steady * 0.06)
	var grip := _model.transform * (_model.get_meta("grip_hand_local", Vector3.ZERO) as Vector3)
	var support_offset := Vector3(0.035, -0.026, 0.025) if pistol else (_model.get_meta("support_local", Vector3(0.30, 0.08, 0.0)) as Vector3)
	if _kind == "glock":
		support_offset = Vector3(0.055, 0.005, -0.052)
		support_offset += Vector3(0.0, -0.07, -0.11) * _glock_reload
	var support := _model.transform * support_offset
	_place_arm(0, grip, Vector3(0.28, -0.43, -0.11))
	_place_arm(1, support, Vector3(-0.03, -0.47, -0.22))
