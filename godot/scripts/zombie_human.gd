extends Node3D

# Zombie bodies. Each look is one skinned scene on the player's bone names, driven
# by the shared animation library and then bent into a dead, dragging posture.
# Everything heavy is loaded once and shared by the horde.

enum Look { MAN, OFFICE, WOMAN, RUNNER, HEAVY, FOREMAN }

const LIBRARY := preload("res://mockup_assets/ual/AnimationLibrary_Godot_Standard.gltf")
const SKIN_SHADER := preload("res://shaders/zombie_skin.gdshader")
const CLOTH_SHADER := preload("res://shaders/zombie_cloth.gdshader")
const BODIES := {
	Look.MAN: preload("res://mockup_assets/zombies/man.scn"),
	Look.OFFICE: preload("res://mockup_assets/zombies/office.scn"),
	Look.WOMAN: preload("res://mockup_assets/zombies/woman.scn"),
	Look.RUNNER: preload("res://mockup_assets/zombies/runner.scn"),
	Look.HEAVY: preload("res://mockup_assets/zombies/heavy.scn"),
	Look.FOREMAN: preload("res://mockup_assets/zombies/foreman.scn"),
}
const MAPS := {
	Look.MAN: [preload("res://mockup_assets/zombies/man_skin.webp"), preload("res://mockup_assets/zombies/man_skin_detail.webp"), preload("res://mockup_assets/zombies/man_cloth.webp"), preload("res://mockup_assets/zombies/man_cloth_detail.webp")],
	Look.OFFICE: [preload("res://mockup_assets/zombies/office_skin.webp"), preload("res://mockup_assets/zombies/office_skin_detail.webp"), preload("res://mockup_assets/zombies/office_cloth.webp"), preload("res://mockup_assets/zombies/office_cloth_detail.webp")],
	Look.WOMAN: [preload("res://mockup_assets/zombies/woman_skin.webp"), preload("res://mockup_assets/zombies/woman_skin_detail.webp"), preload("res://mockup_assets/zombies/woman_cloth.webp"), preload("res://mockup_assets/zombies/woman_cloth_detail.webp")],
	Look.RUNNER: [preload("res://mockup_assets/zombies/runner_skin.webp"), preload("res://mockup_assets/zombies/runner_skin_detail.webp"), preload("res://mockup_assets/zombies/runner_cloth.webp"), preload("res://mockup_assets/zombies/runner_cloth_detail.webp")],
	Look.HEAVY: [preload("res://mockup_assets/zombies/heavy_skin.webp"), preload("res://mockup_assets/zombies/heavy_skin_detail.webp"), preload("res://mockup_assets/zombies/heavy_cloth.webp"), preload("res://mockup_assets/zombies/heavy_cloth_detail.webp")],
	Look.FOREMAN: [preload("res://mockup_assets/zombies/foreman_skin.webp"), preload("res://mockup_assets/zombies/foreman_skin_detail.webp"), preload("res://mockup_assets/zombies/foreman_cloth.webp"), preload("res://mockup_assets/zombies/foreman_cloth_detail.webp")],
}
# Small shifts in cloth and skin color, so two zombies with one look differ.
const CLOTH_TINTS: Array[Vector3] = [Vector3(1.0, 1.0, 1.0), Vector3(0.80, 0.84, 0.92), Vector3(0.74, 0.72, 0.68)]
const SKIN_TINTS: Array[Vector3] = [Vector3(1.0, 1.0, 1.0), Vector3(0.90, 0.95, 0.90), Vector3(0.94, 0.88, 0.86)]

# Parents come before children. Fingers are posed once and then left alone.
const BONE_MAP := {
	"DEF-hips": "pelvis", "DEF-spine.001": "spine_01", "DEF-spine.002": "spine_02", "DEF-spine.003": "spine_03",
	"DEF-neck": "neck_01", "DEF-head": "Head",
	"DEF-shoulder.L": "clavicle_l", "DEF-upper_arm.L": "upperarm_l", "DEF-forearm.L": "lowerarm_l", "DEF-hand.L": "hand_l",
	"DEF-shoulder.R": "clavicle_r", "DEF-upper_arm.R": "upperarm_r", "DEF-forearm.R": "lowerarm_r", "DEF-hand.R": "hand_r",
	"DEF-thigh.L": "thigh_l", "DEF-shin.L": "calf_l", "DEF-foot.L": "foot_l", "DEF-toe.L": "ball_l",
	"DEF-thigh.R": "thigh_r", "DEF-shin.R": "calf_r", "DEF-foot.R": "foot_r", "DEF-toe.R": "ball_r",
}
const FINGERS := ["index", "middle", "ring", "pinky"]

static var _materials: Dictionary = {}
static var _stump: ArrayMesh

var _camera_fade := false
var look := Look.MAN
var crawling := false
var dead := false
var _src: Skeleton3D
var _dst: Skeleton3D
var _anim: AnimationPlayer
var _order: Array[String] = []
var _slot := {}  # bone name -> place in the arrays below
var _from := PackedInt32Array()
var _to := PackedInt32Array()
var _above := PackedInt32Array()  # place of the parent, or -1
var _fit: Array[Quaternion] = []  # turns a library pose into this body's pose
var _carry: Array[Quaternion] = []
var _final: Array[Quaternion] = []
var _turn: Array[Quaternion] = []
var _aim: Array[Vector3] = []
var _aim_weight := PackedFloat32Array()
var _hip_source := Vector3.ZERO
var _hip_rest := Transform3D.IDENTITY
var _hip_scale := 1.0
var _jaw := -1
var _jaw_rest := Quaternion.IDENTITY
var _clip := ""
var _hit_left := 0.0
var _attack_left := 0.0
var _attack_side := 1.0
var _crawl := 0.0
var _crawl_phase := 0.0
var _posture := 1.0
var _haste := 0.0
var _clock := 0.0
var _head_gone := false
# How this one was broken: which arm reaches, how the head hangs.
var _reach := Vector2(0.5, 0.5)
var _tilt := 0.0
var _stoop := 1.0
var _shot_surface := preload("res://scripts/zombie_shot_surface.gd").new()


## Where a shot first touches the posed body the player sees, or empty for a miss.
func intersect_skin(from: Vector3, to: Vector3) -> Dictionary:
	return _shot_surface.intersect(from, to)


func setup(which: int, seed_value: int = 0, camera_fade: bool = false) -> void:
	_camera_fade = camera_fade
	look = which as Look
	process_priority = 80
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(seed_value * 7919 + which)
	_clock = dice.randf() * 20.0
	_attack_side = -1.0 if dice.randf() < 0.5 else 1.0
	_reach = Vector2(dice.randf_range(0.15, 0.95), dice.randf_range(0.15, 0.95))
	_tilt = dice.randf_range(0.10, 0.34) * (-1.0 if dice.randf() < 0.5 else 1.0)
	_stoop = dice.randf_range(0.6, 1.1)
	var library := LIBRARY.instantiate()
	add_child(library)
	for mesh in library.find_children("*", "MeshInstance3D", true, false):
		mesh.free()
	var body := (BODIES[look] as PackedScene).instantiate() as Node3D
	body.rotation.y = PI
	add_child(body)
	_src = library.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_anim = library.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	_dst = body.get_node("Skeleton") as Skeleton3D
	var mesh_node := _dst.get_node("Body") as MeshInstance3D
	mesh_node.set_surface_override_material(0, _material(false, dice.randi() % SKIN_TINTS.size()))
	mesh_node.set_surface_override_material(1, _material(true, dice.randi() % CLOTH_TINTS.size()))
	_shot_surface.setup(mesh_node, _dst)
	_link_bones()
	_pose_fingers()
	_play_clip("Idle_Loop")
	_anim.seek(dice.randf() * _anim.get_animation("Idle_Loop").length, true)
	_apply_pose(0.0)


func react_hit(head: bool = false) -> bool:
	if dead or crawling or _attack_left > 0.0:
		return true
	var clip := "Hit_Head" if head else "Hit_Chest"
	if not _anim.has_animation(clip):
		return false
	_hit_left = minf(maxf(_anim.get_animation(clip).length, 0.2), 0.34)
	_play_clip(clip, false)
	return true


func animate(delta: float, speed: float, sprinting: bool, _on_floor: bool) -> void:
	if dead:
		return
	_hit_left = maxf(_hit_left - delta, 0.0)
	_attack_left = maxf(_attack_left - delta, 0.0)
	_crawl = move_toward(_crawl, 1.0 if crawling else 0.0, delta / 0.45)
	_crawl_phase = fmod(_crawl_phase + delta * (1.2 + speed * 3.4), TAU)
	_haste = move_toward(_haste, 1.0 if sprinting and speed > 0.15 else 0.0, delta / 0.3)
	if _hit_left > 0.0 or _attack_left > 0.0:
		return
	var want := "Idle_Loop"
	var pace := 1.0
	if speed > 0.15 and not crawling:
		want = "Sprint_Loop" if sprinting else "Walk_Loop"
		# Match the feet to the ground speed so faster zombies do not slide.
		pace = clampf(speed / (5.6 if sprinting else 1.9), 0.65, 1.9)
	if want != _clip:
		_play_clip(want)
	_anim.speed_scale = pace


func attack() -> void:
	if dead:
		return
	_hit_left = 0.0
	_attack_left = 0.62
	_attack_side = -_attack_side


## Play a death and hold the last frame. Crawlers simply go limp where they are.
func die() -> void:
	dead = true
	_hit_left = 0.0
	_attack_left = 0.0
	if not crawling:
		_play_clip("Death01", false)
		_anim.speed_scale = randf_range(1.25, 1.6)


func lose_head() -> void:
	if _head_gone or _dst == null:
		return
	_head_gone = true
	var head := _dst.find_bone("Head")
	_dst.set_bone_pose_scale(head, Vector3.ONE * 0.001)
	# What is left of the neck.
	var mount := BoneAttachment3D.new()
	mount.bone_name = "neck_01"
	_dst.add_child(mount)
	var flesh := MeshInstance3D.new()
	flesh.mesh = _stump_mesh()
	flesh.position = _dst.get_bone_rest(head).origin
	flesh.scale = Vector3.ONE * (1.25 if look >= Look.HEAVY else 1.0)
	mount.add_child(flesh)


func head_position() -> Vector3:
	if _dst == null:
		return global_position + global_basis.y * 1.6
	var pose := _dst.get_bone_global_pose(_dst.find_bone("Head"))
	return _dst.global_transform * (pose.origin + pose.basis.y.normalized() * 0.09)


## Far away, a new pose every few frames looks the same and costs much less.
var pose_every := 1:
	set(value):
		if value == pose_every:
			return
		pose_every = value
		_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE if value == 1 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
var _unposed := 0.0
var _frame := randi() % 12


func _process(delta: float) -> void:
	if pose_every > 1:
		_unposed += delta
		_frame += 1
		if _frame % pose_every != 0:
			return
		delta = _unposed
		_anim.advance(delta)
	_unposed = 0.0
	_clock += delta
	_apply_pose(delta)


func _link_bones() -> void:
	for source: String in BONE_MAP:
		var bone: String = BONE_MAP[source]
		var s := _src.find_bone(source)
		var d := _dst.find_bone(bone)
		var place := _order.size()
		_slot[bone] = place
		_order.append(bone)
		_from.append(s)
		_to.append(d)
		var parent := _dst.get_bone_parent(d)
		_above.append(_slot[_dst.get_bone_name(parent)] if parent >= 0 else -1)
		var source_rest := _src.get_bone_global_rest(s).basis.get_rotation_quaternion()
		_fit.append(source_rest.inverse() * _dst.get_bone_global_rest(d).basis.get_rotation_quaternion())
		_carry.append(Quaternion.IDENTITY)
		_final.append(Quaternion.IDENTITY)
		_turn.append(Quaternion.IDENTITY)
		_aim.append(Vector3.ZERO)
	_aim_weight.resize(_order.size())
	_hip_source = _src.get_bone_global_rest(_from[0]).origin
	_hip_rest = _dst.get_bone_global_rest(_to[0])
	_hip_scale = _hip_rest.origin.y / maxf(_hip_source.y, 0.001)
	_jaw = _dst.find_bone("jaw")
	_jaw_rest = _dst.get_bone_rest(_jaw).basis.get_rotation_quaternion()


# Stiff, half closed hands.
func _pose_fingers() -> void:
	for tag: String in ["_l", "_r"]:
		var hand := _dst.get_bone_global_rest(_dst.find_bone("hand" + tag))
		# Palms face down in the rest pose, so fingers close towards the floor.
		var axis := hand.basis.y.cross(Vector3.DOWN).normalized()
		for f in FINGERS.size():
			for joint in 3:
				var bone := _dst.find_bone("%s_0%d%s" % [FINGERS[f], joint + 1, tag])
				var rest := _dst.get_bone_global_rest(bone).basis.orthonormalized()
				var curl: float = [0.22, 0.52, 0.42][joint] * (0.8 + 0.18 * f + 0.25 * sin(_clock * 3.0 + f * 2.0))
				_dst.set_bone_pose_rotation(bone, _dst.get_bone_rest(bone).basis.get_rotation_quaternion() * Quaternion((rest.inverse() * axis).normalized(), curl))


func _apply_pose(delta: float) -> void:
	if _src == null or _dst == null:
		return
	_posture = move_toward(_posture, 0.0 if dead else 1.0, delta / 0.25)
	_turn.fill(Quaternion.IDENTITY)
	_aim_weight.fill(0.0)
	if _crawl < 1.0:
		_stagger(_posture * (1.0 - _crawl))
	if _crawl > 0.0:
		_drag(smoothstep(0.0, 1.0, _crawl))
	for i in _order.size():
		var base := _src.get_bone_global_pose(_from[i]).basis.get_rotation_quaternion() * _fit[i]
		var up := _above[i]
		var now := _turn[i] * (base if up < 0 else _carry[up] * base)
		if _aim_weight[i] > 0.0:
			var swing := Quaternion((now * Vector3.UP).normalized(), _aim[i].normalized())
			now = Quaternion.IDENTITY.slerp(swing, _aim_weight[i]) * now
		_final[i] = now
		_carry[i] = now * base.inverse()
		_dst.set_bone_pose_rotation(_to[i], (now if up < 0 else _final[up].inverse() * now).normalized())
	var hips := _hip_rest.origin + (_src.get_bone_global_pose(_from[0]).origin - _hip_source) * _hip_scale
	if _crawl > 0.0:
		hips = hips.lerp(Vector3(0.0, 0.15, -0.55), smoothstep(0.0, 1.0, _crawl))
	else:
		hips.y -= 0.03 * _posture * _stoop
	_dst.set_bone_pose_position(_to[0], hips)
	# A slack jaw that works slowly, and gapes during a swing.
	var gape := 0.05 + 0.07 * sin(_clock * 1.7) + 0.04 * sin(_clock * 4.3)
	if dead:
		gape = 0.16
	elif _attack_left > 0.0:
		gape = 0.30
	_dst.set_bone_pose_rotation(_jaw, _jaw_rest * Quaternion(Vector3.RIGHT, gape))


# Skeleton space: +X is the zombie's left, +Y is up and +Z is where it faces.
func _stagger(w: float) -> void:
	if w <= 0.0:
		return
	var lurch := sin(_clock * 1.3) * 0.05
	_bend("spine_01", Vector3(0.10 * _stoop + 0.06 * _haste, lurch, _tilt * 0.16), w)
	_bend("spine_02", Vector3(0.13 * _stoop + 0.04 * _haste, 0.0, -_tilt * 0.12), w)
	_bend("spine_03", Vector3(0.13 * _stoop, -lurch, _tilt * 0.14), w)
	_bend("neck_01", Vector3(0.06, lurch, _tilt * 0.5), w)
	_bend("Head", Vector3(-0.42 * _stoop - 0.10 * _haste + 0.04 * sin(_clock * 2.1), 0.0, _tilt * 0.6), w)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var reach := _reach.x if side < 0.0 else _reach.y
		reach = lerpf(reach, 0.55 + 0.45 * reach, _haste)
		var wave := 0.07 * sin(_clock * 2.3 + side * 1.4)
		var upper := Vector3(side * 0.22, -1.0, 0.12).lerp(Vector3(side * 0.24, -0.48, 0.95), reach) + Vector3(0.0, wave, 0.0)
		var lower := Vector3(side * 0.06, -1.0, 0.42).lerp(Vector3(-side * 0.10, -0.10 + wave, 1.0), reach)
		var hold := 0.78 - 0.30 * _haste
		if _attack_left > 0.0:
			# Rake down from above the shoulder.
			var t := 1.0 - _attack_left / 0.62
			var up := smoothstep(0.0, 0.35, t) * (1.0 - smoothstep(0.42, 0.62, t))
			var through := smoothstep(0.42, 0.62, t) * (1.0 - smoothstep(0.80, 1.0, t))
			var power := 1.0 if side == _attack_side else 0.45
			upper = upper.lerp(Vector3(side * 0.40, 0.62, 0.75), up * power).lerp(Vector3(-side * 0.25, -0.30, 1.0), through * power)
			lower = lower.lerp(Vector3(side * 0.05, 0.95, 0.35), up * power).lerp(Vector3(-side * 0.35, -0.55, 0.9), through * power)
			hold = 0.95
			if side == _attack_side:
				_bend("spine_03", Vector3(0.13 * _stoop - 0.18 * up + 0.24 * through, side * (0.30 * up - 0.42 * through), 0.0), w)
		_point("upperarm" + tag, upper, hold * w)
		_point("lowerarm" + tag, lower, hold * w)
		_point("hand" + tag, lower + Vector3(0.0, -0.55 + 0.3 * reach, 0.0), 0.7 * w)
	# One foot turns out and trails.
	var lame := "_l" if _tilt > 0.0 else "_r"
	var out := 0.30 if _tilt > 0.0 else -0.30
	_bend("thigh" + lame, Vector3(0.05, out * (1.0 - _haste), 0.0), w)


func _drag(w: float) -> void:
	# Face down with dead legs, dragging along on alternating arms.
	var sway := 0.0 if dead else sin(_crawl_phase)
	var flat := Quaternion(Vector3.UP, sway * 0.10) * Quaternion(Vector3.RIGHT, 1.45)
	_turn[0] = Quaternion.IDENTITY.slerp(flat, w)
	var lift := 0.0 if dead else 0.32
	_point("spine_02", Vector3(0.0, lift * 0.55, 1.0), w)
	_point("spine_03", Vector3(0.0, lift, 1.0), w)
	_point("neck_01", Vector3(0.0, lift * 1.5, 1.0), w)
	_point("Head", Vector3(_tilt * 0.6, 0.12 if dead else 1.0, 1.0), w)
	for side: float in [-1.0, 1.0]:
		var tag := "_r" if side < 0.0 else "_l"
		var pull := 0.4 if dead else sin(_crawl_phase + (0.0 if side < 0.0 else PI))
		var strike := 1.0 if _attack_left > 0.25 and side < 0.0 else 0.0
		_point("upperarm" + tag, Vector3(side * lerpf(0.75, 0.28, pull * 0.5 + 0.5), -0.30 + strike * 1.0, lerpf(0.15, 1.0, pull * 0.5 + 0.5)), w)
		_point("lowerarm" + tag, Vector3(-side * 0.10, -0.17 + strike * 0.65, 1.0), w)
		_point("hand" + tag, Vector3(-side * 0.05, -0.02 + strike * 0.3, 1.0), w)
		_point("thigh" + tag, Vector3(side * 0.16 + sway * 0.05, -0.05, -1.0), w)
		_point("calf" + tag, Vector3(side * 0.05 - sway * 0.05, -0.02, -1.0), w)
		_point("foot" + tag, Vector3(side * 0.35, -0.12, -1.0), w)


func _bend(bone: String, angles: Vector3, weight: float) -> void:
	_turn[_slot[bone]] = Quaternion.from_euler(angles * weight)


func _point(bone: String, want: Vector3, weight: float) -> void:
	var i: int = _slot[bone]
	_aim[i] = want
	_aim_weight[i] = weight


func _play_clip(clip: String, loop: bool = true) -> void:
	if not _anim.has_animation(clip):
		return
	_clip = clip
	_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	_anim.speed_scale = 1.0
	_anim.play(clip, 0.12)


func _material(cloth: bool, shade: int) -> ShaderMaterial:
	var key := [look, cloth, shade, _camera_fade]
	if not _materials.has(key):
		var maps: Array = MAPS[look]
		var made := ShaderMaterial.new()
		made.shader = CLOTH_SHADER if cloth else SKIN_SHADER
		made.set_shader_parameter("camera_fade", _camera_fade)
		made.set_shader_parameter("albedo_map", maps[2 if cloth else 0])
		made.set_shader_parameter("detail_map", maps[3 if cloth else 1])
		made.set_shader_parameter("tint", CLOTH_TINTS[shade] if cloth else SKIN_TINTS[shade])
		_materials[key] = made
	return _materials[key]


static func _stump_mesh() -> ArrayMesh:
	if _stump:
		return _stump
	var ragged := FastNoiseLite.new()
	ragged.frequency = 18.0
	var ball := SphereMesh.new()
	ball.radius = 0.056
	ball.height = 0.075
	ball.radial_segments = 24
	ball.rings = 12
	var arrays := ball.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i] *= 1.0 + ragged.get_noise_3dv(points[i]) * 0.7
	arrays[Mesh.ARRAY_VERTEX] = points
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color("3A0E0B")
	wet.roughness = 0.35
	tool.set_material(wet)
	_stump = tool.commit()
	return _stump
