extends Node3D

# Chunky V1 zombie bodies. Each variant is built from boxes and tubes, then posed
# by joint nodes so walk, sprint, lunge, hit and death stay cheap on a full horde.

enum Look { SHAMBLER, RUNNER, BRUTE, BOSS }

const MeshKit := preload("res://scripts/zombie_mesh.gd")

const SKIN := Color("8FA36A")
const SKIN_DARK := Color("6E8454")
const PANTS := Color("3A4038")
const BOOTS := Color("2A2E28")
const SHAMBLER_COAT := Color("3F6A52")
const SHAMBLER_SHIRT := Color("C4B48A")
const RUNNER_HOOD := Color("D44E12")
const RUNNER_VEST := Color("2A1C2D")
const BRUTE_VEST := Color("7B4742")
const BRUTE_PLATE := Color("8A6A3A")
const BOSS_PLATE := Color("F7B317")
const EYE := Color("E8FF9A")
const TOOTH := Color("FFF4D6")

var look := Look.SHAMBLER
var crawling := false
var dead := false
var pose_every := 1:
	set(value):
		pose_every = maxi(value, 1)

var _camera_fade := false
var _clock := 0.0
var _speed := 0.0
var _sprinting := false
var _hit_left := 0.0
var _attack_left := 0.0
var _attack_len := 0.62
var _stagger := 0.0
var _stagger_dir := 1.0
var _die_t := 0.0
var _crawl := 0.0
var _flash_left := 0.0
var _head_gone := false
var _attack_side := 1.0
var _tilt := 0.0
var _seed := 0
var _frame := 0
var _unposed := 0.0
var _meshes: Array[MeshInstance3D] = []
var _flash_restore: Array = []
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _fore_l: Node3D
var _fore_r: Node3D
var _thigh_l: Node3D
var _thigh_r: Node3D
var _shin_l: Node3D
var _shin_r: Node3D
var _head_mesh: MeshInstance3D
var _eye_l: MeshInstance3D
var _eye_r: MeshInstance3D
var _stump: MeshInstance3D
var _scale := 1.0
var _hip_y := 0.92
var _palette := {}


func setup(which: int, seed_value: int = 0, camera_fade: bool = false) -> void:
	_camera_fade = camera_fade
	look = clampi(which, 0, Look.BOSS) as Look
	_seed = seed_value
	process_priority = 80
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(seed_value * 7919 + which)
	_clock = dice.randf() * 20.0
	_attack_side = -1.0 if dice.randf() < 0.5 else 1.0
	_tilt = dice.randf_range(0.08, 0.22) * (-1.0 if dice.randf() < 0.5 else 1.0)
	_palette = _colors(dice)
	_build()
	_apply_pose(0.0)


func react_hit(head: bool = false) -> bool:
	if dead:
		return true
	_hit_left = 0.28 if head else 0.18
	_stagger = 0.34 if head else 0.16
	_stagger_dir = -_stagger_dir
	flash(0.12 if head else 0.08)
	return true


func stagger(away: Vector3, heavy: bool) -> void:
	if dead:
		return
	var local := global_basis.inverse() * away
	_stagger_dir = 1.0 if local.x >= 0.0 else -1.0
	_stagger = 0.42 if heavy else 0.18
	_hit_left = maxf(_hit_left, 0.22 if heavy else 0.12)


func flash(seconds: float) -> void:
	if bool(Settings.get_value("reduced_flashes")):
		return
	_flash_left = maxf(_flash_left, seconds)
	if _flash_restore.is_empty():
		var glow := Boot.matte(Color("FFF4D6"))
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for mesh in _meshes:
			if not is_instance_valid(mesh) or not mesh.visible:
				continue
			_flash_restore.append([mesh, mesh.material_override])
			mesh.material_override = glow


func animate(delta: float, speed: float, sprinting: bool, _on_floor: bool) -> void:
	if dead:
		return
	_speed = speed
	_sprinting = sprinting
	_hit_left = maxf(_hit_left - delta, 0.0)
	_attack_left = maxf(_attack_left - delta, 0.0)
	_stagger = maxf(_stagger - delta, 0.0)


func attack() -> void:
	if dead:
		return
	_hit_left = 0.0
	_attack_len = 0.78 if look >= Look.BRUTE else (0.52 if look == Look.RUNNER else 0.62)
	_attack_left = _attack_len
	_attack_side = -_attack_side


func die() -> void:
	dead = true
	_hit_left = 0.0
	_attack_left = 0.0
	_stagger = 0.0
	_die_t = 0.0
	flash(0.1)


func lose_head() -> void:
	if _head_gone:
		return
	_head_gone = true
	if _head_mesh:
		_head_mesh.hide()
	if _eye_l:
		_eye_l.hide()
	if _eye_r:
		_eye_r.hide()
	if _stump:
		_stump.show()


func head_position() -> Vector3:
	if _head == null:
		return global_position + global_basis.y * 1.6 * _scale
	return _head.global_position + _head.global_basis.y * 0.08 * _scale


func intersect_skin(from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for mesh in _meshes:
		if not is_instance_valid(mesh) or not mesh.visible:
			continue
		var inverse := mesh.global_transform.affine_inverse()
		var a: Vector3 = inverse * from
		var b: Vector3 = inverse * to
		var hit: Variant = mesh.get_aabb().grow(0.025).intersects_segment(a, b)
		if hit == null:
			continue
		var world: Vector3 = mesh.global_transform * (hit as Vector3)
		var dist := from.distance_squared_to(world)
		if dist < best_d:
			best_d = dist
			best = {"position": world, "surface": mesh.name}
	return best


func _process(delta: float) -> void:
	if pose_every > 1:
		_unposed += delta
		_frame += 1
		if _frame % pose_every != 0:
			return
		delta = _unposed
	_unposed = 0.0
	_clock += delta
	_crawl = move_toward(_crawl, 1.0 if crawling else 0.0, delta / 0.4)
	if dead:
		_die_t += delta
	_tick_flash(delta)
	_tick_fade()
	_apply_pose(delta)


func _tick_flash(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	if _flash_left > 0.0:
		return
	for pair in _flash_restore:
		if is_instance_valid(pair[0]):
			pair[0].material_override = pair[1]
	_flash_restore.clear()


func _tick_fade() -> void:
	if not _camera_fade:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var close := cam.global_position.distance_to(head_position()) < 0.72
	for mesh in _meshes:
		if is_instance_valid(mesh):
			mesh.transparency = 0.78 if close else 0.0


func _colors(dice: RandomNumberGenerator) -> Dictionary:
	var skin := SKIN.lerp(SKIN_DARK, dice.randf() * 0.35)
	match look:
		Look.RUNNER:
			return {
				"skin": skin, "coat": RUNNER_HOOD.lerp(Color("F56B1A"), dice.randf() * 0.25),
				"shirt": RUNNER_VEST, "pants": Color("2A2430"), "boots": BOOTS, "plate": RUNNER_VEST,
			}
		Look.BRUTE:
			return {
				"skin": skin.darkened(0.08), "coat": BRUTE_VEST, "shirt": Color("5C4038"),
				"pants": Color("2C2A28"), "boots": Color("1E201C"), "plate": BRUTE_PLATE,
			}
		Look.BOSS:
			return {
				"skin": skin.darkened(0.12), "coat": Color("5A2E28"), "shirt": Color("3A2420"),
				"pants": Color("241C1A"), "boots": Color("161412"), "plate": BOSS_PLATE,
			}
		_:
			return {
				"skin": skin, "coat": SHAMBLER_COAT.lerp(Color("5C6658"), dice.randf() * 0.4),
				"shirt": SHAMBLER_SHIRT, "pants": PANTS, "boots": BOOTS, "plate": SHAMBLER_COAT,
			}


func _build() -> void:
	_scale = 1.18 if look == Look.BOSS else (1.12 if look == Look.BRUTE else (0.96 if look == Look.RUNNER else 1.0))
	_hip_y = 0.90 * _scale if look != Look.RUNNER else 0.94
	_hips = _joint("Hips", self, Vector3(0.0, _hip_y, 0.0))
	_torso = _joint("Torso", _hips, Vector3(0.0, 0.10 * _scale, 0.0))
	_head = _joint("HeadJoint", _torso, Vector3(0.0, 0.48 * _scale, -0.02 * _scale))
	_arm_l = _joint("ArmL", _torso, Vector3(0.26 * _shoulder(), 0.38 * _scale, 0.0))
	_arm_r = _joint("ArmR", _torso, Vector3(-0.26 * _shoulder(), 0.38 * _scale, 0.0))
	_fore_l = _joint("ForeL", _arm_l, Vector3(0.0, -0.30 * _scale, 0.0))
	_fore_r = _joint("ForeR", _arm_r, Vector3(0.0, -0.30 * _scale, 0.0))
	_thigh_l = _joint("ThighL", _hips, Vector3(0.12 * _scale, -0.04 * _scale, 0.0))
	_thigh_r = _joint("ThighR", _hips, Vector3(-0.12 * _scale, -0.04 * _scale, 0.0))
	_shin_l = _joint("ShinL", _thigh_l, Vector3(0.0, -0.40 * _scale, 0.0))
	_shin_r = _joint("ShinR", _thigh_r, Vector3(0.0, -0.40 * _scale, 0.0))
	_dress_hips()
	_dress_torso()
	_dress_head()
	_dress_arm(_arm_l, _fore_l, 1.0)
	_dress_arm(_arm_r, _fore_r, -1.0)
	_dress_leg(_thigh_l, _shin_l)
	_dress_leg(_thigh_r, _shin_r)


func _shoulder() -> float:
	return 1.28 if look >= Look.BRUTE else (0.90 if look == Look.RUNNER else 1.0)


func _joint(title: String, parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = title
	node.position = at
	parent.add_child(node)
	return node


func _mesh(parent: Node3D, title: String, mesh: ArrayMesh, glow_mat: Material = null) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	node.material_override = glow_mat if glow_mat else MeshKit.painted()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(node)
	_meshes.append(node)
	return node


func _dress_hips() -> void:
	var tool := MeshKit.begin()
	var wide := 0.34 * _scale * _shoulder()
	MeshKit.box(tool, Vector3.ZERO, Vector3(wide, 0.18 * _scale, 0.22 * _scale), _palette["pants"])
	_mesh(_hips, "Pelvis", MeshKit.commit(tool))


func _dress_torso() -> void:
	var tool := MeshKit.begin()
	var chest := Vector3(0.40 * _scale * _shoulder(), 0.46 * _scale, 0.24 * _scale)
	if look == Look.RUNNER:
		chest = Vector3(0.32 * _scale, 0.44 * _scale, 0.20 * _scale)
	MeshKit.box(tool, Vector3(0.0, 0.22 * _scale, 0.0), chest, _palette["shirt"])
	MeshKit.box(tool, Vector3(0.0, 0.46 * _scale, 0.0), Vector3(0.12 * _scale, 0.10 * _scale, 0.12 * _scale), _palette["skin"])
	match look:
		Look.RUNNER:
			# Torn hoodie and a short vest, with the hood sitting behind the neck.
			MeshKit.box(tool, Vector3(0.0, 0.24 * _scale, -0.01), Vector3(chest.x + 0.06, 0.40 * _scale, chest.z + 0.05), _palette["coat"])
			MeshKit.box(tool, Vector3(0.0, 0.46 * _scale, 0.12 * _scale), Vector3(0.30 * _scale, 0.18 * _scale, 0.18 * _scale), _palette["coat"])
			MeshKit.box(tool, Vector3(0.12 * _scale, 0.10 * _scale, -0.12 * _scale), Vector3(0.10 * _scale, 0.18 * _scale, 0.04 * _scale), _palette["shirt"])
			MeshKit.box(tool, Vector3(-0.10 * _scale, 0.30 * _scale, -0.12 * _scale), Vector3(0.08 * _scale, 0.10 * _scale, 0.03 * _scale), _palette["skin"])
		Look.BRUTE, Look.BOSS:
			MeshKit.box(tool, Vector3(0.0, 0.24 * _scale, -0.02), Vector3(chest.x + 0.12, 0.40 * _scale, chest.z + 0.10), _palette["coat"])
			MeshKit.box(tool, Vector3(0.0, 0.28 * _scale, -0.16 * _scale), Vector3(0.40 * _scale, 0.30 * _scale, 0.08 * _scale), _palette["plate"])
			MeshKit.box(tool, Vector3(0.30 * _scale, 0.40 * _scale, 0.0), Vector3(0.18 * _scale, 0.14 * _scale, 0.30 * _scale), _palette["plate"])
			MeshKit.box(tool, Vector3(-0.28 * _scale, 0.38 * _scale, 0.0), Vector3(0.16 * _scale, 0.12 * _scale, 0.26 * _scale), _palette["coat"])
			if look == Look.BOSS:
				MeshKit.box(tool, Vector3(0.0, 0.52 * _scale, 0.0), Vector3(0.46 * _scale, 0.08 * _scale, 0.32 * _scale), _palette["plate"])
		_:
			# Tattered jacket over a pale shirt, with hanging flaps.
			MeshKit.box(tool, Vector3(0.0, 0.22 * _scale, -0.01), Vector3(chest.x + 0.08, 0.48 * _scale, chest.z + 0.06), _palette["coat"])
			MeshKit.box(tool, Vector3(0.0, 0.18 * _scale, -0.13 * _scale), Vector3(0.16 * _scale, 0.28 * _scale, 0.04 * _scale), _palette["shirt"])
			MeshKit.box(tool, Vector3(0.16 * _scale, 0.02 * _scale, -0.04), Vector3(0.10 * _scale, 0.16 * _scale, 0.18 * _scale), _palette["coat"])
			MeshKit.box(tool, Vector3(-0.18 * _scale, 0.00, -0.02), Vector3(0.08 * _scale, 0.20 * _scale, 0.16 * _scale), _palette["coat"])
			MeshKit.box(tool, Vector3(0.08 * _scale, 0.34 * _scale, -0.14 * _scale), Vector3(0.10 * _scale, 0.08 * _scale, 0.03 * _scale), _palette["skin"])
	_mesh(_torso, "TorsoMesh", MeshKit.commit(tool))


func _dress_head() -> void:
	var tool := MeshKit.begin()
	var head := 0.24 * _scale if look < Look.BRUTE else 0.28 * _scale
	MeshKit.box(tool, Vector3(0.0, 0.10 * _scale, -0.01), Vector3(head, head * 1.05, head * 0.95), _palette["skin"])
	MeshKit.box(tool, Vector3(0.0, 0.02 * _scale, -0.11 * _scale), Vector3(head * 0.72, 0.08 * _scale, 0.08 * _scale), _palette["skin"].darkened(0.08))
	MeshKit.box(tool, Vector3(0.0, 0.00, -0.13 * _scale), Vector3(0.10 * _scale, 0.03 * _scale, 0.03 * _scale), TOOTH)
	if look == Look.RUNNER:
		MeshKit.box(tool, Vector3(0.0, 0.14 * _scale, 0.14 * _scale), Vector3(head + 0.10, 0.26 * _scale, 0.18 * _scale), _palette["coat"])
	elif look == Look.BOSS:
		MeshKit.box(tool, Vector3(0.0, 0.22 * _scale, 0.0), Vector3(head + 0.08, 0.08 * _scale, head + 0.06), _palette["plate"])
	_head_mesh = _mesh(_head, "HeadMesh", MeshKit.commit(tool))
	_eye_l = _glow_box(_head, "EyeL", Vector3(0.055 * _scale, 0.12 * _scale, -0.13 * _scale), Vector3(0.055, 0.04, 0.03) * _scale)
	_eye_r = _glow_box(_head, "EyeR", Vector3(-0.055 * _scale, 0.12 * _scale, -0.13 * _scale), Vector3(0.055, 0.04, 0.03) * _scale)
	var stump := MeshKit.begin()
	MeshKit.tube(stump, Vector3(0.0, -0.02, 0.0), Vector3(0.0, 0.06 * _scale, 0.0), 0.07 * _scale, Color("3A0E0B"), 7)
	_stump = _mesh(_head, "Stump", MeshKit.commit(stump))
	_stump.hide()


func _glow_box(parent: Node3D, title: String, at: Vector3, size: Vector3) -> MeshInstance3D:
	var tool := MeshKit.begin()
	MeshKit.box(tool, at, size, EYE)
	return _mesh(parent, title, MeshKit.commit(tool), MeshKit.glow(EYE))


func _dress_arm(upper: Node3D, fore: Node3D, side: float) -> void:
	var thick := 0.11 * _scale * (1.25 if look >= Look.BRUTE else (0.86 if look == Look.RUNNER else 1.0))
	var sleeve: Color = _palette["coat"] if look != Look.RUNNER or side > 0.0 else _palette["skin"]
	var tool := MeshKit.begin()
	MeshKit.box(tool, Vector3(0.0, -0.14 * _scale, 0.0), Vector3(thick, 0.30 * _scale, thick), sleeve)
	if look == Look.SHAMBLER and side < 0.0:
		MeshKit.box(tool, Vector3(0.0, -0.26 * _scale, 0.02), Vector3(thick + 0.03, 0.08 * _scale, thick + 0.02), _palette["coat"])
	_mesh(upper, "Upper", MeshKit.commit(tool))
	var lower := MeshKit.begin()
	MeshKit.box(lower, Vector3(0.0, -0.13 * _scale, 0.0), Vector3(thick * 0.88, 0.26 * _scale, thick * 0.88), _palette["skin"])
	MeshKit.box(lower, Vector3(0.0, -0.28 * _scale, -0.03 * _scale), Vector3(thick * 0.95, 0.08 * _scale, thick * 1.15), _palette["skin"])
	if look >= Look.BRUTE:
		MeshKit.box(lower, Vector3(0.0, -0.08 * _scale, 0.0), Vector3(thick + 0.04, 0.10 * _scale, thick + 0.04), _palette["plate"])
	_mesh(fore, "Fore", MeshKit.commit(lower))


func _dress_leg(thigh: Node3D, shin: Node3D) -> void:
	var thick := 0.13 * _scale * (1.22 if look >= Look.BRUTE else (0.88 if look == Look.RUNNER else 1.0))
	var tool := MeshKit.begin()
	MeshKit.box(tool, Vector3(0.0, -0.18 * _scale, 0.0), Vector3(thick, 0.38 * _scale, thick), _palette["pants"])
	_mesh(thigh, "Thigh", MeshKit.commit(tool))
	var lower := MeshKit.begin()
	MeshKit.box(lower, Vector3(0.0, -0.16 * _scale, 0.0), Vector3(thick * 0.9, 0.32 * _scale, thick * 0.9), _palette["pants"].darkened(0.08))
	MeshKit.box(lower, Vector3(0.0, -0.36 * _scale, -0.05 * _scale), Vector3(thick * 1.05, 0.10 * _scale, thick * 1.45), _palette["boots"])
	_mesh(shin, "Shin", MeshKit.commit(lower))


func _apply_pose(_delta: float) -> void:
	if _hips == null:
		return
	var gait := _gait()
	var walk := clampf(_speed / 1.6, 0.0, 1.0)
	var sprint := 1.0 if _sprinting else 0.0
	var stride := sin(_clock * gait)
	var bob := absf(sin(_clock * gait)) * (0.035 + 0.03 * sprint) * walk
	var hunch := _hunch()
	var lean := _lean() + 0.10 * sprint
	if look == Look.RUNNER:
		lean += 0.16 + 0.10 * walk
	var stagger := _stagger / 0.42
	var hit := _hit_left / 0.28
	var crawl := smoothstep(0.0, 1.0, _crawl)
	var collapse := 0.0
	if dead:
		collapse = smoothstep(0.0, 1.0, clampf(_die_t / (0.85 if look >= Look.BRUTE else 0.62), 0.0, 1.0))
	rotation.x = collapse * 1.42
	# Tip around the feet, then lift so the fallen body rests on the floor.
	position.y = collapse * 0.38 * _scale

	_hips.position = Vector3(0.0, lerpf(_hip_y + bob, 0.22 * _scale, crawl), lerpf(0.0, 0.35, crawl))
	_hips.rotation = Vector3(
		lerpf(0.0, 1.35, crawl),
		0.0,
		_tilt * 0.25 + stagger * 0.28 * _stagger_dir
	)
	_torso.rotation = Vector3(hunch + lean + hit * 0.18, stride * 0.08 * walk, _tilt * 0.4 + stagger * 0.2 * _stagger_dir)
	_head.rotation = Vector3(-0.18 - 0.12 * hunch + 0.08 * sin(_clock * 1.7), sin(_clock * 0.9) * 0.08, _tilt)

	var arm_swing := (0.55 + 0.35 * sprint) * walk
	var lunge := _attack_pose()
	_pose_arm(_arm_l, _fore_l, 1.0, stride, arm_swing, lunge, crawl, collapse)
	_pose_arm(_arm_r, _fore_r, -1.0, -stride, arm_swing, lunge, crawl, collapse)
	_pose_leg(_thigh_l, _shin_l, 1.0, -stride, walk, sprint, crawl, collapse)
	_pose_leg(_thigh_r, _shin_r, -1.0, stride, walk, sprint, crawl, collapse)


func _gait() -> float:
	match look:
		Look.RUNNER:
			return 7.4 + _speed * 1.15
		Look.BRUTE, Look.BOSS:
			return 3.1 + _speed * 0.85
		_:
			return 4.2 + _speed * 0.95


func _hunch() -> float:
	match look:
		Look.RUNNER:
			return 0.22
		Look.BRUTE, Look.BOSS:
			return 0.16
		_:
			return 0.42


func _lean() -> float:
	return 0.08 if look == Look.SHAMBLER else 0.04


func _attack_pose() -> float:
	if _attack_left <= 0.0:
		return 0.0
	var t := 1.0 - _attack_left / _attack_len
	return t


func _pose_arm(upper: Node3D, fore: Node3D, side: float, swing: float, amp: float, lunge: float, crawl: float, collapse: float) -> void:
	var reach := 0.85 if look != Look.RUNNER else 1.05
	var pitch := -0.55 * reach + swing * amp
	var yaw := side * 0.12
	var roll := side * 0.18
	var elbow := 0.55 + 0.15 * absf(swing)
	if look == Look.SHAMBLER:
		pitch = -0.95 + swing * amp * 0.7
		elbow = 0.35
	if lunge > 0.0:
		var wind := smoothstep(0.0, 0.38, lunge) * (1.0 - smoothstep(0.42, 0.58, lunge))
		var strike := smoothstep(0.42, 0.62, lunge) * (1.0 - smoothstep(0.82, 1.0, lunge))
		if look >= Look.BRUTE:
			pitch = lerpf(pitch, -2.35, wind)
			pitch = lerpf(pitch, 0.55, strike)
			elbow = lerpf(elbow, 0.15, wind + strike)
		elif look == Look.RUNNER:
			pitch = lerpf(pitch, -1.55, wind)
			pitch = lerpf(pitch, -0.15, strike)
			elbow = lerpf(elbow, 0.2, strike)
			yaw = lerpf(yaw, -side * 0.35, strike)
		else:
			var power := 1.0 if side == _attack_side else 0.45
			pitch = lerpf(pitch, -2.05, wind * power)
			pitch = lerpf(pitch, 0.35, strike * power)
			elbow = lerpf(elbow, 0.25, (wind + strike) * power)
	if crawl > 0.0:
		pitch = lerpf(pitch, -1.35 + swing * 0.45, crawl)
		elbow = lerpf(elbow, 0.4, crawl)
	if collapse > 0.0:
		pitch = lerpf(pitch, -0.15, collapse)
		elbow = lerpf(elbow, 0.35, collapse)
	upper.rotation = Vector3(pitch, yaw, roll)
	fore.rotation = Vector3(elbow, 0.0, 0.0)


func _pose_leg(thigh: Node3D, shin: Node3D, side: float, swing: float, walk: float, sprint: float, crawl: float, collapse: float) -> void:
	var amp := (0.55 + 0.28 * sprint) * walk
	if look >= Look.BRUTE:
		amp *= 0.78
	if look == Look.RUNNER:
		amp *= 1.18
	var pitch := swing * amp
	var knee := maxf(0.08, -swing) * (0.7 + 0.3 * sprint) * walk
	if look >= Look.BRUTE:
		knee *= 0.7
		pitch *= 0.9
	if crawl > 0.0:
		pitch = lerpf(pitch, 1.25, crawl)
		knee = lerpf(knee, 0.15, crawl)
	if collapse > 0.0:
		pitch = lerpf(pitch, 0.18 + side * 0.08, collapse)
		knee = lerpf(knee, 0.22, collapse)
	thigh.rotation = Vector3(pitch, 0.0, side * 0.04)
	shin.rotation = Vector3(knee, 0.0, 0.0)
