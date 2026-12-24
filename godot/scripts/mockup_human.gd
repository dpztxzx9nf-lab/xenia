extends Node3D

# Playable Quaternius Superhero body.

const UAL_PATH := "res://mockup_assets/ual/AnimationLibrary_Godot_Standard.gltf"
const MALE_PATH := "res://mockup_assets/quaternius_superhero_male.glb"
const FEMALE_PATH := "res://mockup_assets/quaternius_superhero_female.gltf"

const BONE_MAP := {
	"DEF-hips": "pelvis", "DEF-spine.001": "spine_01", "DEF-spine.002": "spine_02", "DEF-spine.003": "spine_03",
	"DEF-neck": "neck_01", "DEF-head": "Head",
	"DEF-shoulder.L": "clavicle_l", "DEF-upper_arm.L": "upperarm_l", "DEF-forearm.L": "lowerarm_l", "DEF-hand.L": "hand_l",
	"DEF-shoulder.R": "clavicle_r", "DEF-upper_arm.R": "upperarm_r", "DEF-forearm.R": "lowerarm_r", "DEF-hand.R": "hand_r",
	"DEF-thigh.L": "thigh_l", "DEF-shin.L": "calf_l", "DEF-foot.L": "foot_l", "DEF-toe.L": "ball_l",
	"DEF-thigh.R": "thigh_r", "DEF-shin.R": "calf_r", "DEF-foot.R": "foot_r", "DEF-toe.R": "ball_r",
	"DEF-thumb.01.L": "thumb_01_l", "DEF-thumb.02.L": "thumb_02_l", "DEF-thumb.03.L": "thumb_03_l",
	"DEF-f_index.01.L": "index_01_l", "DEF-f_index.02.L": "index_02_l", "DEF-f_index.03.L": "index_03_l",
	"DEF-f_middle.01.L": "middle_01_l", "DEF-f_middle.02.L": "middle_02_l", "DEF-f_middle.03.L": "middle_03_l",
	"DEF-f_ring.01.L": "ring_01_l", "DEF-f_ring.02.L": "ring_02_l", "DEF-f_ring.03.L": "ring_03_l",
	"DEF-f_pinky.01.L": "pinky_01_l", "DEF-f_pinky.02.L": "pinky_02_l", "DEF-f_pinky.03.L": "pinky_03_l",
	"DEF-thumb.01.R": "thumb_01_r", "DEF-thumb.02.R": "thumb_02_r", "DEF-thumb.03.R": "thumb_03_r",
	"DEF-f_index.01.R": "index_01_r", "DEF-f_index.02.R": "index_02_r", "DEF-f_index.03.R": "index_03_r",
	"DEF-f_middle.01.R": "middle_01_r", "DEF-f_middle.02.R": "middle_02_r", "DEF-f_middle.03.R": "middle_03_r",
	"DEF-f_ring.01.R": "ring_01_r", "DEF-f_ring.02.R": "ring_02_r", "DEF-f_ring.03.R": "ring_03_r",
	"DEF-f_pinky.01.R": "pinky_01_r", "DEF-f_pinky.02.R": "pinky_02_r", "DEF-f_pinky.03.R": "pinky_03_r",
}

var female := false
var _src: Skeleton3D
var _hold_src: Skeleton3D
var _dst: Skeleton3D
var _anim: AnimationPlayer
var _hold_anim: AnimationPlayer
var _pairs: Array = []
var _hold_pairs: Dictionary = {}
var _hip_scale := 1.0
var _clip := ""
var _downed := false
var _swing_left := 0.0
var _hit_left := 0.0
const PLAYER_LAND_TIME := 0.25
var _land_left := 0.0
var _land_depth := 0.0
var _air_time := 0.0
var _off_floor := 0.0
var _flash_left := 0.0
var _flash_mats: Array = []
var _kick := 0.0
var _saw_running := false
var _weapon := ""
var _holding := false
var _sprinting := false
var _rifle: Node3D
var _blend := 1.0
var _blend_rot: Dictionary = {}
var _blend_pos := Vector3.ZERO
var _shown_rot: Dictionary = {}
var _shown_pos := Vector3.ZERO
const BLEND_TIME := 0.16
const SETTLE_TIME := 0.24
var _blend_time := BLEND_TIME
const GAIT_SPEED := {"Walk_Loop": 2.5, "Sprint_Loop": 6.5, "Crouch_Fwd_Loop": 1.15}
# Normalized left/right contact phases sampled from the existing leg clips.
# When traversed backwards, the forward clip's toe-off becomes touchdown.
const STEP_CONTACTS := {
	"Walk_Loop": [Vector2(0.98, 0.48), Vector2(0.26, 0.76)],
	"Sprint_Loop": [Vector2(0.01, 0.51), Vector2(0.18, 0.69)],
	"Crouch_Fwd_Loop": [Vector2(0.98, 0.49), Vector2(0.36, 0.81)],
}
signal foot_contact(left: bool)
var _step_sample_clip := ""
var _step_sample_phase := 0.0
var _step_cooldown := 0.0
const GAIT_START := 0.35
const GAIT_STOP := 0.16
# 0 = ready hold, 1 = sprint carry. Eased so the gun lowers into the carry instead of popping.
var _carry := 0.0
var _carry_want := 0.0
var _tac := 0.0
var _tac_want := 0.0
var _tactical := false
var _raise_gun := false
const CARRY_TIME := 0.22
const HOLD_BONES := {
	"clavicle_l": true, "upperarm_l": true, "lowerarm_l": true, "hand_l": true,
	"clavicle_r": true, "upperarm_r": true, "lowerarm_r": true, "hand_r": true,
	"thumb_01_l": true, "thumb_02_l": true, "thumb_03_l": true,
	"index_01_l": true, "index_02_l": true, "index_03_l": true,
	"middle_01_l": true, "middle_02_l": true, "middle_03_l": true,
	"ring_01_l": true, "ring_02_l": true, "ring_03_l": true,
	"pinky_01_l": true, "pinky_02_l": true, "pinky_03_l": true,
	"thumb_01_r": true, "thumb_02_r": true, "thumb_03_r": true,
	"index_01_r": true, "index_02_r": true, "index_03_r": true,
	"middle_01_r": true, "middle_02_r": true, "middle_03_r": true,
	"ring_01_r": true, "ring_02_r": true, "ring_03_r": true,
	"pinky_01_r": true, "pinky_02_r": true, "pinky_03_r": true,
}


var _using_range_mesh := false
var _has_skin_mesh := false
var _skin_surface_query: RefCounted


func intersect_skin(from: Vector3, to: Vector3) -> Dictionary:
	if not _has_skin_mesh:
		return {}
	if _skin_surface_query == null:
		_skin_surface_query = preload("res://scripts/skin_surface_query.gd").new()
	return _skin_surface_query.intersect(self, from, to, &"skin_visible_surface")


func setup(use_female: bool, range_look: bool = false, skin_id: String = "", tint: String = "") -> void:
	female = use_female or skin_id == "pace"
	if skin_id == "drift":
		female = preload("res://scripts/crew_skin.gd").member(tint)["female"]
	process_priority = 80
	var body := _load_gltf(FEMALE_PATH if female else MALE_PATH)
	var anim_root := _load_gltf(UAL_PATH)
	var hold_root := _load_gltf(UAL_PATH)
	if body == null or anim_root == null or hold_root == null:
		push_error("Mockup humanoid failed to load")
		return
	add_child(anim_root)
	add_child(hold_root)
	add_child(body)
	# The Quaternius rest pose faces the opposite way from the player.
	body.rotation.y = PI
	_src = _find_skel(anim_root)
	_hold_src = _find_skel(hold_root)
	_dst = _find_skel(body)
	_anim = _find_anim(anim_root)
	_hold_anim = _find_anim(hold_root)
	for mesh in anim_root.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = false
	for mesh in hold_root.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = false
	_dress(body)
	if skin_id == "drift":
		_has_skin_mesh = preload("res://scripts/crew_skin.gd").apply(body, tint)
	elif skin_id == "pace":
		_has_skin_mesh = preload("res://scripts/pace_skin.gd").apply(body, _dst)
	if range_look and not _has_skin_mesh:
		_using_range_mesh = preload("res://scripts/range_character_look.gd").apply(body, _dst, female)
	_pairs.clear()
	_hold_pairs.clear()
	for src_name in BONE_MAP:
		var s := _src.find_bone(src_name)
		var d := _dst.find_bone(BONE_MAP[src_name])
		if s >= 0 and d >= 0:
			_pairs.append([s, d])
		var hs := _hold_src.find_bone(src_name)
		if hs >= 0 and d >= 0:
			_hold_pairs[d] = hs
	var src_hip := _global_rest(_src, _src.find_bone("DEF-hips")).origin.y
	var dst_hip := _global_rest(_dst, _dst.find_bone("pelvis")).origin.y
	_hip_scale = dst_hip / maxf(src_hip, 0.001)
	_attach_rifle()
	_play_hold_clip()
	_play_clip("Idle_Loop")
	_apply_pose(0.0)


func set_weapon(kind: String) -> void:
	if kind == _weapon:
		return
	_begin_blend()
	_reload_phase = -1.0
	if _l_ik:
		_l_ik.active = false
	if _rifle and _rifle.get_parent() != self:
		_rifle.reparent(self, true)
	_weapon = kind
	_holding = Weapons.DEFS.has(kind)
	_weapon_samples.erase(kind)
	if _rifle:
		_rifle.show_kind(kind if _holding else "")
		_apply_weapon_scale()
	_play_hold_clip()


# Real-world lengths against the ~1.84 m character. The meshes are modelled close to
# real size for rifles, but pistols came out about twice life size, and the RPG, shotguns
# and some long guns were too big. Scale is uniform about the grip (the node origin), so
# the silhouette stays the same and the grip/support metas scale with it.
const WEAPON_SCALE := {
	"glock": 0.50, "m18": 0.55, "deagle": 0.52, "deagle_silver": 0.52,
	"uzi": 0.85, "mpx": 0.82,
	"scar": 0.94,
	"rpg": 0.80,
	"mossberg": 0.88, "gauge12": 0.89, "mac1014": 0.88, "sawed_off": 0.75,
	"m99": 0.92, "cal50": 0.96, "bolt_tan": 0.90, "cal50_tan": 0.96,
	"lmg_tan": 0.92, "lmg_black": 0.92,
}
var _hand_attach: BoneAttachment3D
const PISTOL_SUPPORT_WIDTH := {"glock": 0.044, "m18": 0.047, "deagle": 0.052, "deagle_silver": 0.052}

func _apply_weapon_scale() -> void:
	var f: float = WEAPON_SCALE.get(_weapon, 1.0)
	_rifle.scale = Vector3.ONE * f


func swing() -> void:
	_hit_left = 0.0
	_play_attack()


func connect_swing() -> void:
	_hit_left = 0.0
	_play_attack()


## Drop to the ground and stay there until picked up.
func set_downed(on: bool) -> void:
	if on == _downed:
		return
	_downed = on
	_hit_left = 0.0
	_swing_left = 0.0
	if on:
		_play_clip("Death01", false)
	else:
		_begin_blend()
		_play_clip("Idle_Loop")
	if _rifle:
		_rifle.visible = not on


func react_hit() -> bool:
	if _downed:
		return true
	var clip := _first_clip(["Hit_Chest", "Hit_Head"])
	if clip.is_empty():
		return false
	_swing_left = 0.0
	_hit_left = _clip_hold(clip, 0.42)
	_play_clip(clip, false)
	return true


func is_reacting() -> bool:
	return _hit_left > 0.0


func clear_landing() -> void:
	_off_floor = 0.0
	_air_time = 0.0
	_land_left = 0.0


func animate(delta: float, speed: float, sprinting: bool, on_floor: bool, crouching: bool = false, holding: bool = false) -> void:
	if _downed:
		return
	_holding = holding or _weapon != ""
	_sprinting = sprinting
	_player_grounded = on_floor
	_player_pace = speed
	_swing_left = maxf(_swing_left - delta, 0.0)
	_hit_left = maxf(_hit_left - delta, 0.0)
	_land_left = maxf(_land_left - delta, 0.0)
	var off_floor_before := _off_floor
	_off_floor = 0.0 if on_floor else _off_floor + delta
	# Keep the grounded pose across brief gaps in contact on the sphere.
	var grounded := on_floor or _off_floor < (0.09 if _player_stance else 0.14)
	if grounded:
		if _player_stance and on_floor and off_floor_before >= 0.14:
			_land_left = PLAYER_LAND_TIME
			var weight := smoothstep(0.14, 0.85, off_floor_before)
			_land_depth = lerpf(0.04, 0.12, weight) * (0.62 if crouching else 1.0)
		elif not _player_stance and _air_time > 0.12:
			_land_left = 0.28
		_air_time = 0.0
	else:
		_air_time += delta
		_land_left = 0.0
	if _hit_left > 0.0:
		return
	if _swing_left > 0.0:
		return
	var want := "Idle_Loop"
	var loop := true
	var threshold := 0.2 if crouching else 0.25
	if _player_stance:
		threshold = GAIT_STOP if GAIT_SPEED.has(_clip) else GAIT_START
	var moving := speed > threshold
	if not grounded:
		want = "Jump_Loop"
	elif not _player_stance and _land_left > 0.0:
		want = "Jump_Land"
		loop = false
	elif crouching and grounded:
		want = "Crouch_Fwd_Loop" if moving else "Crouch_Idle_Loop"
	elif moving and sprinting:
		want = "Sprint_Loop"
	elif moving:
		want = "Walk_Loop"
	elif _holding:
		want = _first_clip(["Pistol_Idle_Loop", "Pistol_Aim_Neutral", "Sword_Idle"])
		if want.is_empty():
			want = "Idle_Loop"
	if want != _clip:
		_play_clip(want, loop)


func _play_attack() -> void:
	if _holding:
		var shot := _first_clip(["Pistol_Shoot", "Sword_Attack"])
		if not shot.is_empty():
			_swing_left = _clip_hold(shot, 0.28)
			_play_clip(shot, false)
			return
	_play_punch()


func _play_punch() -> void:
	var clip := _first_clip(["Punch_Jab", "Punch_Cross"])
	if clip.is_empty():
		clip = "Punch_Jab"
	_swing_left = _clip_hold(clip, 0.42)
	_play_clip(clip, false)


func _play_hold_clip(name: String = "Pistol_Idle_Loop") -> void:
	if _hold_anim == null:
		return
	if not _hold_anim.has_animation(name):
		name = "Pistol_Idle_Loop"
	if not _hold_anim.has_animation(name):
		name = "Sword_Idle"
	if not _hold_anim.has_animation(name):
		return
	var animation := _hold_anim.get_animation(name)
	if animation:
		animation.loop_mode = Animation.LOOP_NONE if name == "Pistol_Reload" else Animation.LOOP_LINEAR
	_hold_anim.play(name, 0.0 if name == "Pistol_Reload" else 0.10)
	# Reload time comes from the ammo timer, including when sprint speed changes.
	_hold_anim.speed_scale = 0.0 if name == "Pistol_Reload" else 1.0


# Built-in Godot arm IK (approved 11:08 AM MT): the left support hand of the pistols is locked on
# the pistol grip by a TwoBoneIK3D. It runs as a skeleton modifier after this node's _process, so the
# target is set here from the placed weapon and the solver follows the weapon as the body animates.
var _l_ik: TwoBoneIK3D
var _l_target: Marker3D
var _l_pole: Marker3D
var _support_rotation := Quaternion.IDENTITY
var _pose_aim_weight := 0.0


func _setup_left_ik() -> void:
	if _dst == null or _l_ik != null:
		return
	_l_target = Marker3D.new()
	_l_target.name = "LeftHandTarget"
	add_child(_l_target)
	_l_pole = Marker3D.new()
	_l_pole.name = "LeftElbowPole"
	add_child(_l_pole)
	_l_ik = TwoBoneIK3D.new()
	_l_ik.name = "LeftArmIK"
	_dst.add_child(_l_ik)
	_l_ik.set_setting_count(1)
	_l_ik.set_root_bone_name(0, "upperarm_l")
	_l_ik.set_middle_bone_name(0, "lowerarm_l")
	_l_ik.set_end_bone_name(0, "hand_l")
	_l_ik.set_target_node(0, _l_ik.get_path_to(_l_target))
	_l_ik.set_pole_node(0, _l_ik.get_path_to(_l_pole))
	_l_ik.active = false
	_l_ik.modification_processed.connect(_align_support_hand)


func _attach_rifle() -> void:
	if _dst == null:
		return
	_hand_attach = BoneAttachment3D.new()
	_hand_attach.bone_name = "hand_r"
	_dst.add_child(_hand_attach)
	_rifle = Node3D.new()
	_rifle.set_script(load("res://scripts/rifle_mockup.gd"))
	# Long guns are positioned on the body. Only pistols follow the wrist.
	add_child(_rifle)
	_rifle.mirrored = true
	_rifle.show_kind("")


# Where the body meets each long gun, in the model's own space: the middle of the
# butt, the middle of the grip, and the left wrist.
# The last number is how far the chest turns so the left arm can reach.
const LONG_GUNS := {
	"m4": [Vector2(-0.266, 0.119), Vector2(-0.012, 0.055), Vector2(0.239, 0.124), 0.61],
	"ak": [Vector2(-0.325, -0.020), Vector2(-0.047, -0.025), Vector2(0.190, 0.012), 0.70],
	"scar": [Vector2(-0.300, 0.105), Vector2(-0.005, 0.060), Vector2(0.245, 0.122), 0.66],
	"tavor": [Vector2(-0.410, 0.085), Vector2(-0.008, 0.000), Vector2(0.120, 0.040), 0.72],
	"rattler": [Vector2(-0.355, 0.095), Vector2(0.000, 0.005), Vector2(0.185, 0.064), 0.72],
	"uzi": [Vector2(-0.262, 0.045), Vector2(-0.008, 0.030), Vector2(0.140, 0.064), 0.55],
	"mpx": [Vector2(-0.340, 0.140), Vector2(0.010, 0.045), Vector2(0.235, 0.118), 0.60],
	"xm500": [Vector2(-0.320, 0.090), Vector2(0.000, 0.025), Vector2(0.175, 0.034), 0.68],
	"svch": [Vector2(-0.243, 0.070), Vector2(-0.010, 0.018), Vector2(0.250, 0.040), 0.62],
	"ballista": [Vector2(-0.262, 0.080), Vector2(0.000, 0.020), Vector2(0.240, 0.044), 0.66],
	"bolt": [Vector2(-0.348, -0.025), Vector2(-0.055, -0.005), Vector2(0.170, -0.023), 0.70],
	"lmg_tan": [Vector2(-0.345, 0.090), Vector2(0.000, 0.000), Vector2(0.270, 0.050), 0.90],
	"lmg_black": [Vector2(-0.370, 0.050), Vector2(0.005, 0.008), Vector2(0.250, 0.045), 0.90],
	"cal50": [Vector2(-0.272, 0.060), Vector2(-0.005, 0.012), Vector2(0.235, 0.018), 0.66],
	"bolt_tan": [Vector2(-0.274, 0.070), Vector2(-0.002, 0.018), Vector2(0.265, 0.054), 0.68],
	"cal50_tan": [Vector2(-0.281, 0.060), Vector2(-0.003, 0.012), Vector2(0.245, 0.016), 0.66],
	"mossberg": [Vector2(-0.415, -0.065), Vector2(-0.120, -0.018), Vector2(0.200, -0.036), 0.72],
	"gauge12": [Vector2(-0.325, -0.050), Vector2(-0.030, 0.005), Vector2(0.360, 0.008), 0.90],
	"mac1014": [Vector2(-0.335, 0.025), Vector2(-0.005, 0.020), Vector2(0.255, 0.042), 0.68],
	# No stock. It is braced as if it had one, so it stays out in front of the chest.
	"sawed_off": [Vector2(-0.300, -0.070), Vector2(-0.005, 0.015), Vector2(0.310, -0.034), 0.62],
	# The tube lies on top of the shoulder and both hands take a pistol grip.
	"rpg": [Vector2(-0.300, 0.020), Vector2(0.000, 0.000), Vector2(-0.120, 0.020), 0.25],
	# Carried at the waist by its two handles.
	"chainsaw": [Vector2(0.0, 0.0), Vector2(0.015, 0.040), Vector2(0.255, 0.193), 0.30],
}
# From the middle of a grip to the wrist, in metres.
const GRIP_TO_WRIST := Vector3(-0.063, -0.043, -0.039)
const SUPPORT_SIDE := 0.046


func _has_long_gun_pose() -> bool:
	return LONG_GUNS.has(_weapon)


func _pose_long_gun() -> void:
	if _dst == null or _hit_left > 0.0:
		return
	var body := get_parent() as Node3D
	if body == null:
		return
	var points: Array = LONG_GUNS[_weapon]
	# The node's own scale reads back negative, because the gun basis is mirrored.
	var size: float = WEAPON_SCALE.get(_weapon, 1.0)
	var saw := _weapon == "chainsaw"
	var launcher := _weapon == "rpg"
	var stock := _on_gun(points[0])
	var axes := body.global_basis.orthonormalized()
	var forward := -axes.z
	var up := axes.y
	var side := axes.x
	var aim := smoothstep(0.0, 1.0, _pose_aim_weight)
	var carry := smoothstep(0.0, 1.0, _carry)
	var tac := smoothstep(0.0, 1.0, _tac)
	var steady := 1.0 - maxf(carry, tac)
	var reload := clampf(_reload_phase, 0.0, 1.0)
	var change := WeaponHandling.reload_weight(_reload_phase)
	# Spread a modest turn up the torso, then share the gaze correction
	# with the head so the collar and neck are not twisted in opposite directions.
	var rig_up := (_dst.global_basis.orthonormalized().inverse() * up).normalized()
	var yaw := -float(points[3]) * steady
	_rotate_bone_global(_dst.find_bone("spine_01"), Quaternion(rig_up, yaw * 0.20))
	_rotate_bone_global(_dst.find_bone("spine_02"), Quaternion(rig_up, yaw * 0.35))
	_rotate_bone_global(_dst.find_bone("spine_03"), Quaternion(rig_up, yaw * 0.45))
	_rotate_bone_global(_dst.find_bone("neck_01"), Quaternion(rig_up, -yaw * 0.40))
	_rotate_bone_global(_dst.find_bone("Head"), Quaternion(rig_up, -yaw * 0.60))

	var shoulder_r := _bone_pos("upperarm_r")
	var shoulder_l := _bone_pos("upperarm_l")
	var chest_front := up.cross(shoulder_r - shoulder_l).normalized()
	var pad := shoulder_r.lerp(_bone_pos("clavicle_r"), 0.40)
	pad += chest_front * (0.142 if not female else 0.119) + forward * 0.040
	pad += up * lerpf(-0.014, 0.018, aim)
	if launcher:
		pad = shoulder_r + up * 0.075 + forward * 0.02 + side * 0.005
	# Recoil is mostly a pivot against the pad. The stock gives only a little.
	var shove: Vector3 = _rifle.recoil()
	pad -= forward * shove.x * 0.35
	pad -= forward * change * float(WeaponHandling.DEFS[_weapon].get("back", 0.0))
	var angle := lerpf(-0.055, _aim_pitch, aim) + shove.y * 0.7 - change * 0.18
	var barrel := forward * cos(angle) + up * sin(angle)
	var top := (up - barrel * up.dot(barrel)).normalized()
	top = top.rotated(barrel, change * 0.28 + shove.z)
	var basis := Basis(barrel, top, top.cross(barrel))
	var origin := pad - basis * stock * size
	if saw:
		var swing_angle := -0.10 + _kick * 0.5
		barrel = (forward * cos(swing_angle) + up * sin(swing_angle) - side * 0.16).normalized()
		top = (up - barrel * up.dot(barrel)).normalized()
		basis = Basis(barrel, top, top.cross(barrel))
		origin = shoulder_r - up * 0.42 + forward * 0.16 - side * 0.02
	if carry > 0.0:
		var pose := _carry_pose(body, up, forward, side)
		origin = origin.lerp(pose[0], carry)
		basis = _blend_gun_basis(basis, pose[1], carry)
	if tac > 0.0:
		var pose := _tac_pose(body, up, forward, side)
		origin = origin.lerp(pose[0], tac)
		basis = _blend_gun_basis(basis, pose[1], tac)
	_rifle.global_transform = Transform3D(basis.scaled(Vector3.ONE * size), origin)
	if steady < 1.0 or saw:
		_resolve_weapon_collision(body, up)
	var gun := _rifle.global_transform

	var right_wrist := gun * (_on_gun(points[1]) + GRIP_TO_WRIST / size)
	right_wrist = _right_reach(right_wrist, gun, size)
	var left_wrist: Vector3 = gun * (_on_gun(points[2]) + _rifle.pump_offset() + Vector3(0.0, 0.0, SUPPORT_SIDE / size))
	var right_basis := Basis(-basis.z, basis.x, basis.y)
	var left_basis := Basis(basis.y, basis.x, basis.z) * Basis(Vector3.RIGHT, -0.55)
	if launcher:
		left_wrist = gun * (_on_gun(points[2]) + Vector3(GRIP_TO_WRIST.x, GRIP_TO_WRIST.y, -GRIP_TO_WRIST.z) / size)
		left_basis = right_basis
	elif saw:
		# Palm down over the front handle.
		left_wrist = gun * (_on_gun(points[2]) + Vector3(-0.075, 0.030, 0.02))
		left_basis = Basis(-basis.y, basis.x, -basis.z)
	if _reload_phase >= 0.0:
		var belt := body.global_position - side * 0.20 + up * 0.98 + forward * 0.10
		var move: Array = _rifle.left_hand()
		var resting: Vector3 = left_wrist
		var resting_palm := left_basis
		left_wrist = _left_reach(move[0], resting, belt, gun, size).lerp(_left_reach(move[1], resting, belt, gun, size), move[2])
		left_basis = _left_palm(move[0], resting_palm, basis).slerp(_left_palm(move[1], resting_palm, basis), move[2])
	_reach_arm("upperarm_r", "lowerarm_r", "hand_r", right_wrist, shoulder_r - up * 0.28 + side * 0.14 + forward * 0.045)
	var left_pole := shoulder_l - up * 0.28 - side * 0.16
	# In a tactical sprint the right hand carries the gun and the left arm swings free.
	var release := smoothstep(0.0, 0.72, tac) * (1.0 - change)
	if release > 0.0:
		var free := _swinging_hand(shoulder_l, up, forward, side)
		left_wrist = left_wrist.lerp(free.origin, release)
		left_basis = left_basis.slerp(free.basis, release)
		left_pole = left_pole.lerp(shoulder_l - forward * 0.31 - up * 0.16 - side * 0.20, release)
	_reach_arm("upperarm_l", "lowerarm_l", "hand_l", left_wrist, left_pole)
	_set_wrist_basis("hand_r", right_basis)
	_set_wrist_basis("hand_l", left_basis)
	_pose_pistol_fingers("r", PISTOL_FINGERS_R)
	_pose_pistol_fingers("l", PISTOL_FINGERS_L if launcher or saw else M99_CRADLE_FINGERS)
	if _reload_phase >= 0.0:
		# Close the hand around whatever it is carrying.
		var held: Array = _rifle.left_hand()
		var grasp := lerpf(1.0 if held[0] is Vector3 else 0.0, 1.0 if held[1] is Vector3 else 0.0, held[2])
		_pose_pistol_fingers("l", HTI_SUPPORT_FINGERS, grasp)


func _on_gun(point: Vector2) -> Vector3:
	return Vector3(point.x, point.y, 0.0)


func is_pistol() -> bool:
	return PISTOL_GRIP_R.has(_weapon)


func _carry_pose(body: Node3D, up: Vector3, forward: Vector3, right: Vector3) -> Array:
	var barrel: Vector3
	var top: Vector3
	var grip: Vector3
	barrel = (forward * 0.86 - right * 0.22 - up * 0.46).normalized()
	top = (up * 0.88 - right * 0.20 + forward * 0.40).normalized()
	grip = body.global_position + up * 1.24 + forward * 0.34 + right * 0.20
	if _anim and _clip == "Sprint_Loop":
		var phase := _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01) * TAU
		grip += up * (sin(phase * 2.0) * 0.025) + forward * (sin(phase) * 0.015)
	top = (top - barrel * top.dot(barrel)).normalized()
	var side := top.cross(barrel).normalized()
	return [grip, Basis(barrel, top, side)]


func set_sprint_style(tactical: bool, raising: bool) -> void:
	_tactical = tactical
	_raise_gun = raising


# Tactical sprint: gun pulled up in front of the chest, barrel nearly vertical.
func _tac_pose(body: Node3D, up: Vector3, forward: Vector3, right: Vector3) -> Array:
	var barrel := (up * 0.92 + forward * 0.30 - right * 0.22).normalized()
	var top := (forward * 0.92 - up * 0.30).normalized()
	var grip := body.global_position + up * 1.22 + forward * 0.30 + right * 0.16
	if _anim and _clip == "Sprint_Loop":
		var phase := _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01) * TAU
		grip += up * (sin(phase * 2.0) * 0.03)
	top = (top - barrel * top.dot(barrel)).normalized()
	var side := top.cross(barrel).normalized()
	return [grip, Basis(barrel, top, side)]


# Both gun bases are mirrored (det -1), so blend the axes directly instead of quaternions.
func _blend_gun_basis(from_basis: Basis, to_basis: Basis, w: float) -> Basis:
	var bx := from_basis.x.normalized().lerp(to_basis.x.normalized(), w).normalized()
	var by := from_basis.y.normalized().lerp(to_basis.y.normalized(), w)
	by = (by - bx * by.dot(bx)).normalized()
	var bz := by.cross(bx).normalized()
	return Basis(bx, by, bz)


func muzzle_position() -> Vector3:
	if _rifle == null or not _rifle.visible:
		return global_position
	var local := Vector3(0.7, 0.02, 0.0)
	if _rifle.has_meta("muzzle_local"):
		local = _rifle.get_meta("muzzle_local")
	return _rifle.global_transform * local


func kick(amount: float = 0.12) -> void:
	_kick = amount


## The held gun has gone off: cycle its action and start its recoil.
func fire() -> void:
	if _rifle:
		_rifle.fire()


## Keep the bolt, slide or rocket in step with the ammunition.
func set_empty(empty: bool) -> void:
	if _rifle:
		_rifle.dry = empty
		_rifle.loaded = not empty


func set_saw_running(running: bool) -> void:
	_saw_running = running


## A point on the held gun, given in the model's own space.
func gun_point(point: Vector3) -> Vector3:
	return _rifle.global_transform * _to_rig(point) if _rifle else global_position


func muzzle_local() -> Vector3:
	return _rifle.get_meta("muzzle_local", Vector3(0.7, 0.02, 0.0)) if _rifle else Vector3.ZERO


# The body holds the gun in a mirrored frame, where +Z is the character's left.
func _to_rig(point: Vector3) -> Vector3:
	return Vector3(point.x, point.y, -point.z)


# Where the left wrist goes to take hold of something on the gun. Low things are
# cupped from underneath, high things are taken from the side.
func _left_reach(spot: Variant, rest: Vector3, belt: Vector3, gun: Transform3D, size: float) -> Vector3:
	if not spot is Vector3:
		return belt if spot == "belt" else rest
	var side := smoothstep(-0.02, 0.10, (spot as Vector3).y)
	return gun * (_to_rig(spot) + Vector3(-0.060, -0.048, 0.030).lerp(Vector3(-0.085, -0.004, 0.036), side) / size)


func _left_palm(spot: Variant, rest: Basis, axes: Basis) -> Basis:
	if not spot is Vector3:
		return rest if spot != "belt" else Basis(-axes.z, axes.x, axes.y)
	var cup := Basis(axes.y, axes.x, axes.z)
	return cup.slerp(Basis(-axes.z, axes.x, axes.y), smoothstep(-0.02, 0.10, (spot as Vector3).y))


# The right wrist leaves the grip only to work a bolt.
func _right_reach(grip: Vector3, gun: Transform3D, size: float) -> Vector3:
	var move: Array = _rifle.right_hand()
	var ends: Array[Vector3] = [grip, grip]
	for i in 2:
		if move[i] is Vector3:
			ends[i] = gun * (_to_rig(move[i]) + Vector3(-0.088, -0.020, -0.030) / size)
	return ends[0].lerp(ends[1], move[2])


func _reach_arm(upper_name: String, lower_name: String, hand_name: String, target_world: Vector3, pole_world: Vector3) -> void:
	var upper := _dst.find_bone(upper_name)
	var lower := _dst.find_bone(lower_name)
	var hand := _dst.find_bone(hand_name)
	_reach_limb(upper, lower, hand, target_world, pole_world)


func _reach_limb(upper: int, lower: int, end: int, target_world: Vector3, pole_world: Vector3) -> void:
	if upper < 0 or lower < 0 or end < 0:
		return
	var inv := _dst.global_transform.affine_inverse()
	var target := inv * target_world
	var pole := inv * pole_world
	var a := _dst.get_bone_global_pose(upper).origin
	var b := _dst.get_bone_global_pose(lower).origin
	var c := _dst.get_bone_global_pose(end).origin
	var lab := a.distance_to(b)
	var lcb := b.distance_to(c)
	if lab < 0.001 or lcb < 0.001:
		return
	var to_target := target - a
	var lat := clampf(to_target.length(), 0.02, lab + lcb - 0.01)
	if to_target.length() < 0.001:
		return
	var dir := to_target.normalized()
	var cos_a := clampf((lab * lab + lat * lat - lcb * lcb) / (2.0 * lab * lat), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var pole_dir := pole - a
	pole_dir -= dir * pole_dir.dot(dir)
	if pole_dir.length() < 0.001:
		pole_dir = dir.cross(Vector3.UP)
	if pole_dir.length() < 0.001:
		pole_dir = dir.cross(Vector3.RIGHT)
	pole_dir = pole_dir.normalized()
	var elbow := a + dir * (cos_a * lab) + pole_dir * (sin_a * lab)
	_aim_bone(upper, b - a, elbow - a)
	b = _dst.get_bone_global_pose(lower).origin
	c = _dst.get_bone_global_pose(end).origin
	_aim_bone(lower, c - b, target - b)


func _aim_bone(bone: int, from_dir: Vector3, to_dir: Vector3) -> void:
	if from_dir.length() < 0.0001 or to_dir.length() < 0.0001:
		return
	var swing := Quaternion(from_dir.normalized(), to_dir.normalized())
	var current := _dst.get_bone_global_pose(bone).basis.get_rotation_quaternion()
	var want := (swing * current).normalized()
	var parent := _dst.get_bone_parent(bone)
	var local := want
	if parent >= 0:
		local = (_dst.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse() * want).normalized()
	_dst.set_bone_pose_rotation(bone, local)
	_shown_rot[bone] = local


# Curl about each joint's rest-local X axis.
const PISTOL_FINGERS_R := {
	"index": [0.32, 0.88, 0.48],
	"middle": [1.25, 1.05, 0.65],
	"ring": [1.25, 1.05, 0.65],
	"pinky": [1.15, 1.05, 0.65],
	"thumb": [0.0, 0.2, 0.2],
}
const PISTOL_FINGERS_L := {
	"index": [1.03, 0.93, 0.63],
	"middle": [1.03, 0.93, 0.63],
	"ring": [1.03, 0.93, 0.63],
	"pinky": [1.03, 0.93, 0.63],
	"thumb": [0.0, 0.3, 0.3],
}


func _pose_pistol_fingers(side: String, table: Dictionary, weight: float = 1.0) -> void:
	for finger in table:
		var curls: Array = table[finger]
		for k in 3:
			var idx := _dst.find_bone("%s_%s_%s" % [finger, ["01", "02", "03"][k], side])
			if idx < 0:
				continue
			var c: float = curls[k]
			var q := Quaternion(Vector3.RIGHT, c)
			var base := _dst.get_bone_rest(idx).basis.get_rotation_quaternion()
			_dst.set_bone_pose_rotation(idx, _dst.get_bone_pose_rotation(idx).slerp(base * q, weight))


func _overlay_hold() -> bool:
	if is_pistol() and _holding and _hit_left <= 0.0:
		return true
	return _holding and not _sprinting and _swing_left <= 0.0 and _hit_left <= 0.0 and _clip != "Pistol_Idle_Loop" and _clip != "Pistol_Aim_Neutral" and _clip != "Sword_Idle" and _clip != "Pistol_Shoot"


func _begin_blend() -> void:
	_blend_rot = _shown_rot.duplicate()
	_blend_pos = _shown_pos
	_blend = 0.0
	_blend_time = BLEND_TIME


func _first_clip(names: Array) -> String:
	if _anim == null:
		return ""
	for clip in names:
		if _anim.has_animation(String(clip)):
			return String(clip)
	return ""


func _clip_hold(clip: String, fallback: float) -> float:
	if _anim and _anim.has_animation(clip):
		var animation := _anim.get_animation(clip)
		if animation:
			return maxf(animation.length, 0.2)
	return fallback


func force_clip(clip: String, at: float) -> void:
	_play_clip(clip, clip.ends_with("_Loop"))
	if _anim:
		_anim.seek(at, true)
	_apply_pose(0.0)


func flash(seconds: float) -> void:
	if _flash_left > 0.0:
		_flash_left = seconds
		return
	_flash_left = seconds
	_flash_mats.clear()
	var glow := Boot.matte(Color("FFF4D6"))
	glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if not mesh.visible:
			continue
		_flash_mats.append([mesh, mesh.material_override])
		mesh.material_override = glow


var _reload_phase := -1.0
var _aim_pitch := 0.0
# Used by the local player and replicated avatars, not NPC animation.
var _player_stance := false
var _player_crouch := false
var _player_crouch_blend := 0.0
var _step_yaw := 0.0
var _step_yaw_blend := 0.0
var _step_backwards := false
var _player_pace := 0.0
var _player_grounded := false
var _gait_rate := 0.0
var _contact_side := ""
var _contact_ankle := Vector3.ZERO
var _contact_age := 0.0


func set_player_stance(crouching: bool, stride: Vector3, steer_stride: bool) -> void:
	_player_stance = true
	_player_crouch = crouching
	if not steer_stride:
		_step_yaw = 0.0
		_step_backwards = false
		return
	var up := global_basis.y.normalized()
	var facing := (-global_basis.z).slide(up).normalized()
	var travel := stride.slide(up)
	if travel.length_squared() > 0.04:
		travel = travel.normalized()
		var forward_dot := facing.dot(travel)
		var turn := facing.signed_angle_to(travel, up)
		# Prefer the same stride axis near sideways. Reversing should play the
		# gait backwards, not twist the knees from one side to the other.
		_step_backwards = forward_dot < 0.0
		if absf(forward_dot) < 0.20 and absf(_step_yaw_blend) > 0.22:
			_step_backwards = absf(angle_difference(_step_yaw_blend, turn)) > PI * 0.5
		if _step_backwards:
			travel = -travel
		_step_yaw = clampf(facing.signed_angle_to(travel, up), deg_to_rad(-55.0), deg_to_rad(55.0))
	elif _player_pace < GAIT_STOP or _sprinting:
		_step_yaw = 0.0
		_step_backwards = false


func supports_aim_pose() -> bool:
	return is_pistol() or _weapon in ["hti", "m99"] or _has_long_gun_pose()


func set_weapon_pose(reload_phase: float, pitch: float) -> void:
	_aim_pitch = pitch
	if not supports_aim_pose():
		return
	_reload_phase = reload_phase
	if not is_pistol():
		return
	var clip := "Pistol_Aim_Neutral" if _raise_gun else "Pistol_Idle_Loop"
	if reload_phase >= 0.0:
		clip = "Pistol_Reload"
	if _hold_anim.assigned_animation != clip:
		_play_hold_clip(clip)
	if reload_phase >= 0.0 and _hold_anim.assigned_animation == clip:
		_hold_anim.seek(reload_phase * _hold_anim.current_animation_length, true)


func _process(delta: float) -> void:
	_tick_flash(delta)
	_blend = minf(_blend + delta / _blend_time, 1.0)
	var sprint_carry := _holding and _sprinting and _hit_left <= 0.0 and not _raise_gun and _reload_phase < 0.0
	_carry_want = 1.0 if (sprint_carry and not _tactical) else 0.0
	_tac_want = 1.0 if (sprint_carry and _tactical) else 0.0
	# Firing brings the gun back up quickly; otherwise ease into and out of the sprint poses.
	var rate := delta / (0.10 if _raise_gun else CARRY_TIME)
	_carry = move_toward(_carry, _carry_want, rate)
	_tac = move_toward(_tac, _tac_want, rate)
	_pose_aim_weight = move_toward(_pose_aim_weight, 1.0 if _raise_gun else 0.0, delta / 0.14)
	_kick = maxf(_kick - delta, 0.0)
	_apply_pose(delta)
	if _downed:
		return
	_player_crouch_blend = move_toward(_player_crouch_blend, 1.0 if _player_crouch else 0.0, delta / 0.14)
	_step_yaw_blend = lerpf(_step_yaw_blend, _step_yaw, 1.0 - exp(-17.0 * delta))
	if _dst and absf(_step_yaw_blend) > 0.001 and _hit_left <= 0.0:
		var rig_up := (_dst.global_basis.orthonormalized().inverse() * global_basis.y).normalized()
		for name in ["thigh_l", "thigh_r"]:
			var bone := _dst.find_bone(name)
			if bone >= 0:
				_rotate_bone_global(bone, Quaternion(rig_up, _step_yaw_blend))
	if _player_stance and _player_grounded and _land_left > 0.0 and _hit_left <= 0.0:
		_apply_landing_compression()
	if _using_range_mesh:
		_fit_range_neck()
	if _rifle and _rifle.visible:
		_rifle.animate(delta, _reload_phase if _hit_left <= 0.0 else -1.0, _saw_running)
	if is_pistol() and _rifle and _rifle.visible:
		_stand_armed_sprint(0.48, 0.64)
		_pistol_hand_attach()
	elif _weapon in ["hti", "m99"] and _rifle and _rifle.visible:
		_stand_armed_sprint(0.30, 0.45)
		_pose_sniper_hold()
	elif _has_long_gun_pose() and _rifle and _rifle.visible:
		_stand_armed_sprint(0.30, 0.45)
		_pose_long_gun()
	_apply_sprint_lean()
	_sample_foot_contacts(delta)
	_update_gait(delta)
	_plant_stopping_foot(delta)


func _tick_flash(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	if _flash_left <= 0.0:
		for pair in _flash_mats:
			var mesh = pair[0]  # May be freed after a weapon change.
			if is_instance_valid(mesh):
				mesh.material_override = pair[1]
		_flash_mats.clear()


# The larger original neck proportions look stretched in the shoulder camera.
# Move the joints from their rest positions so the weighted mesh and hair follow
# together. This is cosmetic and leaves the collision rig and other models alone.
func _fit_range_neck() -> void:
	var neck := _dst.find_bone("neck_01")
	var head := _dst.find_bone("Head")
	if neck < 0 or head < 0:
		return
	var down := -Vector3.UP
	var back := Vector3.FORWARD
	# Use each joint's parent frame to apply an offset in model space.
	_offset_range_joint(neck, down * 0.010 + back * 0.017)
	_offset_range_joint(head, down * 0.032 + back * 0.024)


func _offset_range_joint(bone: int, offset: Vector3) -> void:
	var parent := _dst.get_bone_parent(bone)
	if parent >= 0:
		var pose := _dst.get_bone_global_pose(parent)
		_dst.set_bone_pose_position(bone, _dst.get_bone_rest(bone).origin + pose.basis.inverse() * offset)

func _play_clip(clip: String, loop: bool = true) -> void:
	if _anim == null:
		return
	if not _anim.has_animation(clip):
		clip = "Idle_Loop"
		loop = true
	if clip != _clip:
		_begin_blend()
		if _player_stance and _clip == "Jump_Loop" and _land_left > 0.0:
			_blend_time = 0.095
		elif _player_stance and GAIT_SPEED.has(_clip) and clip.ends_with("Idle_Loop"):
			_blend_time = SETTLE_TIME
	var phase := -1.0
	if _player_stance and GAIT_SPEED.has(_clip) and GAIT_SPEED.has(clip):
		phase = _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01)
	_clip = clip
	var animation := _anim.get_animation(clip)
	if animation:
		animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if _player_stance and not GAIT_SPEED.has(clip):
		_anim.speed_scale = 1.0
	_anim.play(clip)
	if phase >= 0.0 and animation:
		_anim.seek(phase * animation.length, true)


func _rotate_bone_global(bone: int, q: Quaternion) -> void:
	var cur := _dst.get_bone_global_pose(bone).basis.orthonormalized().get_rotation_quaternion()
	var want := (q * cur).normalized()
	var parent := _dst.get_bone_parent(bone)
	var local := want
	if parent >= 0:
		local = (_dst.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion().inverse() * want).normalized()
	_dst.set_bone_pose_rotation(bone, local)



func _apply_sprint_lean() -> void:
	# Tactical sprint leans the whole body forward; unarmed and armed alike.
	# Pistols: no whole-body lean; tactical sprint runs upright like the COD references.
	var want := (0.10 if _weapon in ["hti", "m99"] else 0.30) if (_tactical and _sprinting and not is_pistol()) else 0.0
	rotation.x = lerpf(rotation.x, want, 0.15)


func _update_gait(delta: float) -> void:
	if _anim == null:
		return
	if _player_stance and GAIT_SPEED.has(_clip):
		var native_speed: float = GAIT_SPEED[_clip]
		var want := clampf(_player_pace / native_speed, 0.0, 1.65)
		if _step_backwards and not _sprinting:
			want = -want
		_gait_rate = move_toward(_gait_rate, want, delta * 17.0)
		_anim.speed_scale = _gait_rate
	else:
		_gait_rate = 0.0
		_anim.speed_scale = 1.25 if (_tactical and _sprinting) else 1.0


func _sample_foot_contacts(delta: float) -> void:
	# Only the local player subscribes. Other actors do not emit local boot sounds.
	if not foot_contact.has_connections():
		return
	_step_cooldown = maxf(0.0, _step_cooldown - delta)
	if _anim == null or not STEP_CONTACTS.has(_clip) or not _player_grounded or _player_pace < 0.55:
		_step_sample_clip = ""
		return
	var phase := _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01)
	var last := _step_sample_phase
	_step_sample_phase = phase
	if _step_sample_clip != _clip:
		_step_sample_clip = _clip
		return # A change of clip is not a foot contact.
	var signed_step := wrapf(phase - last, -0.5, 0.5)
	var advance := absf(signed_step)
	if advance < 0.0001 or advance > 0.22 or _step_cooldown > 0.0:
		return
	if _land_left > PLAYER_LAND_TIME - 0.11:
		return # The jump has already made its own impact sound.
	var direction := signf(signed_step)
	var contacts: Vector2 = STEP_CONTACTS[_clip][1 if direction < 0.0 else 0]
	for i in 2:
		var distance := fposmod((contacts[i] - last) * direction, 1.0)
		if distance <= advance:
			_step_cooldown = 0.12
			foot_contact.emit(i == 0)
			return


func _apply_landing_compression() -> void:
	if _dst == null:
		return
	var age := PLAYER_LAND_TIME - _land_left
	var depth := _land_depth * smoothstep(0.0, 0.065, age) * (1.0 - smoothstep(0.065, PLAYER_LAND_TIME, age))
	if depth < 0.001:
		return
	var pelvis := _dst.find_bone("pelvis")
	var l_ankle := _dst.find_bone("foot_l")
	var r_ankle := _dst.find_bone("foot_r")
	if mini(pelvis, mini(l_ankle, r_ankle)) < 0:
		return
	var parent := _dst.get_bone_parent(pelvis)
	if parent < 0:
		return
	var left := _dst.get_bone_global_pose(l_ankle)
	var right := _dst.get_bone_global_pose(r_ankle)
	var up := global_basis.y.normalized()
	var down := _dst.global_basis.inverse() * (-up * depth)
	var local_down := _dst.get_bone_global_pose(parent).basis.inverse() * down
	_dst.set_bone_pose_position(pelvis, _dst.get_bone_pose_position(pelvis) + local_down)
	# Bend into impact over the live gait so contact doesn't stop a running stride.
	_land_leg("l", l_ankle, left)
	_land_leg("r", r_ankle, right)


func _land_leg(side: String, ankle: int, pose: Transform3D) -> void:
	var knee := _dst.find_bone("calf_" + side)
	var foot := _dst.global_transform * pose.origin
	var pole := _dst.global_transform * _dst.get_bone_global_pose(knee).origin - global_basis.z * 0.14
	_reach_limb(_dst.find_bone("thigh_" + side), knee, ankle, foot, pole)
	var current := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
	_rotate_bone_global(ankle, pose.basis.get_rotation_quaternion() * current.inverse())


func _plant_stopping_foot(delta: float) -> void:
	if not _player_stance or _dst == null:
		return
	if not _player_grounded or _hit_left > 0.0 or _swing_left > 0.0 or _land_left > 0.0:
		_contact_side = ""
		return
	var up := global_basis.y.normalized()
	if GAIT_SPEED.has(_clip) and _player_pace > GAIT_START:
		var left := _bone_pos("foot_l")
		var right := _bone_pos("foot_r")
		_contact_side = "l" if (left - right).dot(up) < 0.0 else "r"
		_contact_ankle = left if _contact_side == "l" else right
		_contact_age = 0.0
		return
	if _contact_side.is_empty() or GAIT_SPEED.has(_clip):
		return
	_contact_age += delta
	var foot := _bone_pos("foot_" + _contact_side)
	var shift := (_contact_ankle - foot).slide(up)
	if _contact_age >= 0.24 or _player_pace > GAIT_START:
		_contact_side = ""
		return
	# Briefly keep the last support ankle in place as the idle pose blends.
	# Bound the correction so the leg can never reach across a large step.
	var weight := (1.0 - smoothstep(0.08, 0.32, shift.length())) * (1.0 - smoothstep(0.04, 0.24, _contact_age))
	if weight <= 0.001 or shift.length_squared() < 0.000001:
		return
	var ankle := _dst.find_bone("foot_" + _contact_side)
	var ankle_rotation := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
	var knee := _dst.find_bone("calf_" + _contact_side)
	_reach_limb(_dst.find_bone("thigh_" + _contact_side), knee, ankle,
		foot + shift.limit_length(0.10) * weight, _dst.global_transform * _dst.get_bone_global_pose(knee).origin)
	var corrected := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
	_rotate_bone_global(ankle, ankle_rotation * corrected.inverse())


func _apply_pose(_delta: float = 0.0) -> void:
	if _src == null or _dst == null:
		return
	var overlay := _overlay_hold()
	var blend_weight := smoothstep(0.0, 1.0, _blend) if _blend_time == SETTLE_TIME else _blend
	for pair in _pairs:
		var s: int = pair[0]
		var d: int = pair[1]
		var src_skel := _src
		var src_index := s
		var bone_name := _dst.get_bone_name(d)
		if overlay and HOLD_BONES.has(bone_name) and _hold_pairs.has(d) and _hold_src:
			src_skel = _hold_src
			src_index = int(_hold_pairs[d])
		var src_rest := _global_rest(src_skel, src_index)
		var dst_rest := _global_rest(_dst, d)
		var src_pose := src_skel.get_bone_global_pose(src_index)
		# Both animation players use the same source rig. Release the left
		# arm into the running clip as the support solver fades out.
		if src_skel == _hold_src and is_pistol() and bone_name.ends_with("_l") and _tac > 0.0:
			var stride := _src.get_bone_global_pose(s)
			src_pose = src_pose.interpolate_with(stride, smoothstep(0.0, 1.0, _tac))
		var delta := src_pose.basis.get_rotation_quaternion() * src_rest.basis.get_rotation_quaternion().inverse()
		var want_global := Basis(delta) * dst_rest.basis
		var parent := _dst.get_bone_parent(d)
		var local_basis := want_global
		if parent >= 0:
			local_basis = _dst.get_bone_global_pose(parent).basis.inverse() * want_global
		var want_rot := local_basis.get_rotation_quaternion()
		if _blend < 1.0 and _blend_rot.has(d):
			want_rot = (_blend_rot[d] as Quaternion).slerp(want_rot, blend_weight)
		_dst.set_bone_pose_rotation(d, want_rot)
		_shown_rot[d] = want_rot
		if bone_name == "pelvis":
			var want_origin := dst_rest.origin + (src_pose.origin - src_rest.origin) * _hip_scale
			var local_origin := want_origin
			if parent >= 0:
				local_origin = _dst.get_bone_global_pose(parent).affine_inverse() * want_origin
			if _blend < 1.0:
				local_origin = _blend_pos.lerp(local_origin, blend_weight)
			_dst.set_bone_pose_position(d, local_origin)
			_shown_pos = local_origin


func _dress(body: Node) -> void:
	var hair := Color("3A2418")
	var eyes := Color("1A1210")
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := node as MeshInstance3D
		var label := String(mesh_inst.name).to_lower()
		if label.contains("eye") and not label.contains("brow"):
			mesh_inst.material_override = _matte(eyes)
			continue
		if label.contains("brow") or label.contains("face") or label.contains("hair"):
			mesh_inst.material_override = _matte(hair)
			continue
		_split_outfit(mesh_inst)


func _split_outfit(mesh_inst: MeshInstance3D) -> void:
	var src_mesh := mesh_inst.mesh as ArrayMesh
	if src_mesh == null or mesh_inst.skin == null:
		mesh_inst.material_override = _matte(Boot.SKIN)
		return
	var arrays := src_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices.resize(verts.size())
		for i in verts.size():
			indices[i] = i
	var influences := 4
	if verts.size() > 0 and bones.size() >= verts.size() * 8:
		influences = 8
	var bind_region: PackedStringArray = []
	for bind in mesh_inst.skin.get_bind_count():
		var bone_name := String(mesh_inst.skin.get_bind_name(bind))
		if bone_name.is_empty():
			var bone_idx := mesh_inst.skin.get_bind_bone(bind)
			if _dst and bone_idx >= 0 and bone_idx < _dst.get_bone_count():
				bone_name = _dst.get_bone_name(bone_idx)
		bind_region.append(_region_for(bone_name))
	var vert_region: PackedStringArray = []
	vert_region.resize(verts.size())
	for v in verts.size():
		var best := 0.0
		var chosen := "shirt"
		for k in influences:
			var slot := v * influences + k
			if slot >= weights.size() or slot >= bones.size():
				break
			var w := weights[slot]
			if w > best:
				best = w
				var bone_i := bones[slot]
				if bone_i >= 0 and bone_i < bind_region.size():
					chosen = bind_region[bone_i]
		vert_region[v] = chosen
	var buckets := {"shirt": PackedInt32Array(), "pants": PackedInt32Array(), "skin": PackedInt32Array(), "boots": PackedInt32Array()}
	var t := 0
	while t + 2 < indices.size():
		var a := indices[t]
		var b := indices[t + 1]
		var c := indices[t + 2]
		var region := vert_region[a]
		if vert_region[b] == vert_region[c]:
			region = vert_region[b]
		buckets[region].append(a)
		buckets[region].append(b)
		buckets[region].append(c)
		t += 3
	var dressed := ArrayMesh.new()
	var colors := {"shirt": Boot.player_shirt, "pants": Boot.player_pants, "skin": Boot.SKIN, "boots": Boot.BOOTS}
	for region in ["shirt", "pants", "skin", "boots"]:
		var region_indices: PackedInt32Array = buckets[region]
		if region_indices.is_empty():
			continue
		var surface := []
		surface.resize(Mesh.ARRAY_MAX)
		surface[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
		surface[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
		if arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
			surface[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		surface[Mesh.ARRAY_TEX_UV] = arrays[Mesh.ARRAY_TEX_UV]
		surface[Mesh.ARRAY_BONES] = arrays[Mesh.ARRAY_BONES]
		surface[Mesh.ARRAY_WEIGHTS] = arrays[Mesh.ARRAY_WEIGHTS]
		surface[Mesh.ARRAY_INDEX] = region_indices
		var before := dressed.get_surface_count()
		dressed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surface)
		if dressed.get_surface_count() > before:
			dressed.surface_set_material(before, _matte(colors[region]))
	if dressed.get_surface_count() == 0:
		mesh_inst.material_override = _matte(Boot.SKIN)
		return
	mesh_inst.mesh = dressed
	mesh_inst.material_override = null


func _region_for(bone_name: String) -> String:
	var n := bone_name.to_lower()
	if n.begins_with("foot") or n.begins_with("ball"):
		return "boots"
	if n == "pelvis" or n.begins_with("thigh") or n.begins_with("calf"):
		return "pants"
	if n.begins_with("neck") or n == "head" or n.begins_with("lowerarm") or n.begins_with("hand"):
		return "skin"
	if n.contains("thumb") or n.contains("index") or n.contains("middle") or n.contains("ring") or n.contains("pinky"):
		return "skin"
	return "shirt"


func _matte(color: Color) -> StandardMaterial3D:
	var m := Boot.matte(color)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _load_gltf(path: String) -> Node:
	# Exports keep Godot's imported scene, not the original glTF file.
	if not FileAccess.file_exists(path):
		var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
		return packed.instantiate() if packed != null else null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	if err != OK:
		push_error("Could not load %s (%s)" % [path, err])
		return null
	return doc.generate_scene(state)


func _find_skel(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skel(child)
		if found:
			return found
	return null


func _find_anim(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim(child)
		if found:
			return found
	return null


func _global_rest(skel: Skeleton3D, idx: int) -> Transform3D:
	var xf := skel.get_bone_rest(idx)
	var parent := skel.get_bone_parent(idx)
	while parent >= 0:
		xf = skel.get_bone_rest(parent) * xf
		parent = skel.get_bone_parent(parent)
	return xf

# --- Weapon vs character collision -------------------------------------------------
# The weapon gets sample points taken from its own mesh (one set per weapon, cached).
# The body is a set of capsules built from the skeleton every frame: torso, neck, head,
# upper arms, and legs. Any weapon sample inside a capsule pushes the whole weapon out
# along the capsule normal, so the right hand (which is moved to the grip afterwards)
# stays on the grip. Samples close to either hand are skipped because the hands are
# supposed to touch the weapon there.
var _weapon_samples := {}

func _samples_for(kind: String) -> PackedVector3Array:
	if _weapon_samples.has(kind):
		return _weapon_samples[kind]
	var pts := PackedVector3Array()
	var seen := {}
	for mi in _rifle.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		if mesh == null or mi.name == &"LooseRound":
			continue
		# Take a magazine where it sits, even if this runs halfway through a reload.
		var local: Transform3D = _rifle.global_transform.affine_inverse() * (mi.get_parent() as Node3D).global_transform
		for s in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for v in vs:
				var p: Vector3 = local * v
				var key := Vector3i(roundi(p.x / 0.025), roundi(p.y / 0.025), roundi(p.z / 0.025))
				if seen.has(key):
					continue
				seen[key] = true
				pts.append(p)
	_weapon_samples[kind] = pts
	return pts


func _bone_pos(name: String) -> Vector3:
	var i := _dst.find_bone(name)
	if i < 0:
		return _dst.global_position
	return _dst.to_global(_dst.get_bone_global_pose(i).origin)


func _body_capsules(up: Vector3) -> Array:
	var pelvis := _bone_pos("pelvis")
	var s1 := _bone_pos("spine_01")
	var s3 := _bone_pos("spine_03")
	var neck := _bone_pos("neck_01")
	var head := _bone_pos("Head")
	var caps := []
	# [a, b, radius]
	caps.append([pelvis - up * 0.04, s1, 0.15])
	caps.append([s1, s3, 0.16])
	caps.append([s3, neck, 0.16])
	caps.append([neck, head + up * 0.12, 0.115])
	for side in ["l", "r"]:
		caps.append([_bone_pos("upperarm_" + side), _bone_pos("lowerarm_" + side), 0.065])
		caps.append([_bone_pos("thigh_" + side), _bone_pos("calf_" + side), 0.095])
		caps.append([_bone_pos("calf_" + side), _bone_pos("foot_" + side), 0.07])
	return caps


func _resolve_weapon_collision(body: Node3D, up: Vector3) -> bool:
	if _rifle == null or not _rifle.visible or _dst == null:
		return false
	var pts := _samples_for(_weapon)
	if pts.is_empty():
		return false
	var caps := _body_capsules(up)
	var hand_r := _bone_pos("hand_r")
	var hand_l := _bone_pos("hand_l")
	var moved := false
	for it in 4:
		var xf := _rifle.global_transform
		var push := Vector3.ZERO
		var deepest := 0.0
		for p in pts:
			var w: Vector3 = xf * p
			if w.distance_to(hand_r) < 0.07 or w.distance_to(hand_l) < 0.07:
				continue
			for c in caps:
				var a: Vector3 = c[0]
				var b: Vector3 = c[1]
				var r: float = c[2]
				var ab := b - a
				var tt := clampf((w - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var q := a + ab * tt
				var d := w - q
				var dist := d.length()
				if dist < r:
					var depth := r - dist
					var n := d / dist if dist > 0.0001 else up
					if depth > deepest:
						deepest = depth
						push = n * depth
		if deepest < 0.003:
			break
		_rifle.global_position += push
		moved = true
	return moved


# --- Pistols driven by the animation clips (approved 11:35 AM MT) ---
# The pistol is a child of the right-hand BoneAttachment3D with one fixed local transform, so
# the right hand always holds the grip wherever the clip puts the hand.
# Hand-bone local frame on this rig (measured from Pistol_Idle_Loop): +Y points along the fingers
# (forward), +Z points out of the back of the hand (up), +X points to the thumb side.
# Gun local frame: +X barrel, +Y slide top. det -1 to match the mirrored gun bases used elsewhere.
const PISTOL_HAND_BASIS := Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0))
# Grip centre in the right hand, metres, hand-local (x thumb side, y toward fingers, z back of hand).
const PISTOL_GRIP_R := {
	"glock": Vector3(-0.029, 0.090, 0.010),
	"m18": Vector3(-0.030, 0.092, 0.011),
	"deagle": Vector3(-0.032, 0.094, 0.012),
	"deagle_silver": Vector3(-0.032, 0.094, 0.012),
}



func _bone_xf_world(bn: String) -> Transform3D:
	return _dst.global_transform * _dst.get_bone_global_pose(_dst.find_bone(bn))


func _pistol_hand_attach() -> void:
	if _hand_attach == null or _dst == null:
		return
	if _rifle.get_parent() != _hand_attach:
		_rifle.reparent(_hand_attach, false)
	var f: float = WEAPON_SCALE[_weapon]
	var scale_inv := Vector3.ONE / _bone_xf_world("hand_r").basis.get_scale().abs()
	_rifle.transform = Transform3D(PISTOL_HAND_BASIS.scaled(scale_inv * f), PISTOL_GRIP_R[_weapon] * scale_inv)
	_setup_left_ik()
	var posing := _hit_left <= 0.0
	var reload := clampf(_reload_phase, 0.0, 1.0)
	var exchange := smoothstep(0.0, 0.18, reload) * (1.0 - smoothstep(0.82, 1.0, reload))
	if posing:
		_pistol_ready_arm(exchange)
		_pistol_tac_arm()
	_pose_pistol_fingers("r", PISTOL_FINGERS_R)
	var release := smoothstep(0.08, 0.92, _tac)
	_l_ik.influence = 1.0 - release
	_l_ik.active = posing and release < 1.0
	if not _l_ik.active:
		return

	var hand := _bone_xf_world("hand_r")
	var grip := hand * _rifle.position
	var axes := hand.basis.orthonormalized()
	var width: float = PISTOL_SUPPORT_WIDTH[_weapon]
	var wrap := grip - axes.y * 0.046 - axes.x * width - axes.z * 0.025
	var hand_basis := axes * Basis(Vector3.RIGHT, -0.26) * Basis(Vector3.UP, -0.86) * Basis(Vector3.BACK, -0.35)
	if exchange > 0.0:
		var gun := Transform3D(hand.basis * _rifle.basis, grip)
		var socket: Vector3 = _rifle.get_meta("pistol_mag_socket")
		var mag: Vector3 = gun * (socket + _rifle.pistol_mag_offset(reload))
		# Both magazines pass through the same visual beat below the grip.
		# Between them, follow the reload clip toward the belt and return.
		var belt := global_position - global_basis.x * 0.22 + global_basis.y * 0.99 - global_basis.z * 0.12
		var to_belt := smoothstep(0.32, 0.47, reload) * (1.0 - smoothstep(0.49, 0.59, reload))
		var insertion := smoothstep(0.45, 0.59, reload) * (1.0 - smoothstep(0.79, 0.88, reload))
		# Bring the fresh magazine up from below. The hand supports its base
		# instead of covering the gap the player needs to see.
		var palm := mag - axes.x * lerpf(0.055, 0.027, insertion) - axes.y * lerpf(0.024, 0.035, insertion) - axes.z * lerpf(0.020, 0.084, insertion)
		wrap = wrap.lerp(palm.lerp(belt, to_belt), exchange)
		if WeaponHandling.DEFS[_weapon].has("rack"):
			# Over the top of the slide, back with it, then let go.
			var racking := smoothstep(0.80, 0.86, reload) * (1.0 - smoothstep(0.93, 0.99, reload))
			var top_of_slide: Vector3 = gun * _to_rig(_rifle.slide_point())
			wrap = wrap.lerp(top_of_slide - axes.y * 0.070 - axes.x * 0.045 - axes.z * 0.045, racking)
		hand_basis = hand_basis.slerp(axes * Basis(Vector3.UP, -0.75) * Basis(Vector3.BACK, -0.95), exchange)
	_l_target.global_position = wrap
	_l_pole.global_position = _bone_pos("upperarm_l") - global_basis.y * 0.34 - global_basis.x * 0.22 + global_basis.z * 0.13
	_support_rotation = (_dst.global_basis.orthonormalized().inverse() * hand_basis).get_rotation_quaternion()
	_pose_pistol_fingers("l", PISTOL_FINGERS_L, 1.0 - release)


# The solver positions the wrist, then this orients the palm around the firing hand.
# SkeletonModifier3D itself applies influence after modification_processed.
func _align_support_hand() -> void:
	var wrist := _dst.find_bone("hand_l")
	var parent := _dst.get_bone_parent(wrist)
	var parent_basis := _dst.get_bone_global_pose(parent).basis.orthonormalized()
	_dst.set_bone_pose_rotation(wrist, parent_basis.get_rotation_quaternion().inverse() * _support_rotation)


func _pistol_ready_arm(exchange: float) -> void:
	var axes := global_basis.orthonormalized()
	var up := axes.y
	var side := axes.x
	var forward := -axes.z
	var shoulder := _bone_pos("upperarm_r")
	var head := _bone_pos("Head")
	var wrist := _bone_pos("hand_r")
	var stride := 0.0
	if _anim.current_animation == "Sprint_Loop":
		stride = sin(TAU * _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01))
	var idle := shoulder - side * 0.085 - up * 0.18 + forward * 0.35
	var aim := head + side * 0.035 - up * 0.13 + forward * 0.42 + up * (sin(_aim_pitch) * 0.31)
	var carry := shoulder - side * 0.13 - up * (0.28 + stride * 0.018) + forward * 0.29
	var reload := shoulder - side * 0.01 - up * 0.10 + forward * 0.29
	if _weapon == "glock":
		reload = shoulder + side * 0.09 - up * 0.20 + forward * 0.30
	var ready := idle.lerp(aim, _pose_aim_weight).lerp(carry, _carry).lerp(reload, exchange)
	# Keep a little of the source motion, but constrain the reach so both hands
	# can meet across the chest on either body rig.
	var clip_weight := lerpf(0.13, 0.04, exchange) if _weapon == "glock" else 0.13
	ready = ready.lerp(wrist, clip_weight)
	ready -= forward * _rifle.recoil().x * 0.8
	var pole := shoulder + side * 0.20 - up * 0.29 - forward * 0.18
	_reach_arm("upperarm_r", "lowerarm_r", "hand_r", ready, pole)
	var pitch := lerpf(-0.23, _aim_pitch, _pose_aim_weight)
	pitch = lerpf(pitch, -0.52 + stride * 0.055, _carry)
	var reload_pitch := -0.14 if _weapon == "glock" else 0.22
	var reload_cant := -0.43 if _weapon == "glock" else -0.30
	pitch = lerpf(pitch, reload_pitch, exchange) + _rifle.recoil().y
	var cant := lerpf(-0.07, reload_cant, exchange) - _carry * 0.08
	var gun := axes * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, cant)
	_set_wrist_basis("hand_r", Basis(gun.x, -gun.z, gun.y))


func _set_wrist_basis(bone: String, world: Basis, weight: float = 1.0) -> void:
	var wrist := _dst.find_bone(bone)
	var parent := _dst.get_bone_parent(wrist)
	var global_want := _dst.global_basis.orthonormalized().inverse() * world
	var local := _dst.get_bone_global_pose(parent).basis.orthonormalized().inverse() * global_want
	var current := _dst.get_bone_pose_rotation(wrist)
	_dst.set_bone_pose_rotation(wrist, current.slerp(local.get_rotation_quaternion(), weight))


# Tactical sprint: right hand upright beside the head, left arm on the stride clip.
# Keep the left stride behind the chest rather than reusing the two-handed carry.
const PISTOL_TAC_WRIST := Vector3(0.40, -0.15, 0.085)

func _pistol_tac_arm() -> void:
	if _tac <= 0.001:
		return
	var axes := global_basis.orthonormalized()
	var up := axes.y
	var right := axes.x
	var forward := -axes.z
	var w := smoothstep(0.0, 1.0, _tac)
	var o := PISTOL_TAC_WRIST
	var head := _bone_pos("Head")
	var shoulder := _bone_pos("upperarm_r")
	var wrist := head + right * o.x + up * o.y + forward * o.z
	var pole := shoulder - up * 0.30 + right * 0.30 - forward * 0.20
	_reach_arm("upperarm_r", "lowerarm_r", "hand_r", _bone_pos("hand_r").lerp(wrist, w), pole)
	var barrel := (up + forward * 0.05 + right * 0.19).normalized()
	var thumb_axis := (right - barrel * right.dot(barrel)).normalized()
	_set_wrist_basis("hand_r", Basis(thumb_axis, barrel, thumb_axis.cross(barrel)), w)

	var left_shoulder := _bone_pos("upperarm_l")
	var left_wrist := _bone_pos("hand_l")
	var stride := clampf((left_wrist - left_shoulder).dot(forward) / 0.36, -1.0, 1.0)
	var arm_swing := left_shoulder - up * (0.32 + 0.045 * (1.0 - absf(stride))) - right * 0.15 + forward * (stride * 0.31 - 0.10)
	var left_pole := left_shoulder - forward * 0.32 - right * 0.20 - up * 0.17
	_reach_arm("upperarm_l", "lowerarm_l", "hand_l", left_wrist.lerp(arm_swing, w), left_pole)


# Armed sprint: Sprint_Loop folds the torso ~38 degrees forward. Stand the torso back up
# (legs stay on the clip) so the run reads upright. Also applied to tactical sprint.

func _stand_armed_sprint(normal_weight: float, tac_weight: float) -> void:
	if _dst == null or (_carry <= 0.001 and _tac <= 0.001):
		return
	var body := get_parent() as Node3D
	var up := body.global_position.normalized()
	var forward := -body.global_transform.basis.z
	forward = (forward - up * forward.dot(up)).normalized()
	var right := forward.cross(up).normalized()
	var rs := (_dst.global_transform.basis.inverse() * right).normalized()
	var amt := normal_weight * _carry + tac_weight * _tac
	for bn in ["spine_01", "spine_02", "spine_03"]:
		var b := _dst.find_bone(bn)
		if b >= 0:
			_rotate_bone_global(b, Quaternion(rs, amt / 3.0))
	# Keep the gaze forward as the chest rises.
	_rotate_bone_global(_dst.find_bone("neck_01"), Quaternion(rs, -amt * 0.67))
	# Keep the pistol hold pointing where the clip aims it: undo the spine stand-up on both arms.
	for bn in (["clavicle_r"] if _tac > 0.001 else ["clavicle_l", "clavicle_r"]):
		var cb := _dst.find_bone(bn)
		if cb >= 0:
			_rotate_bone_global(cb, Quaternion(rs, -amt))
	_dst.force_update_all_bone_transforms()


# HTI preview mesh is not centered on the grip. All anchors are in that mesh's local space.
const HTI_GRIP := Vector3(-0.535, -0.040, 0.0)
const HTI_WRIST_R := Vector3(-0.594, -0.043, -0.037)
const HTI_WRIST_L := Vector3(-0.441, -0.027, 0.059)


const M99_STOCK_PAD := Vector3(-0.298, 0.105, 0.0)
const M99_GRIP := Vector3(0.012, 0.030, 0.0)
const M99_WRIST_R := Vector3(-0.047, 0.027, -0.037)
const M99_READY_WRIST_L := Vector3(0.277, 0.073, 0.042)
const M99_WRIST_L := Vector3(0.126, 0.061, 0.048)


func _pose_sniper_hold() -> void:
	if _dst == null or not _rifle.visible:
		return
	var single_load := _weapon == "m99"
	if _hit_left > 0.0:
		return
	var axes := global_basis.orthonormalized()
	var side := axes.x
	var up := axes.y
	var forward := -axes.z
	var feet := global_position
	var stride := 0.0
	if _clip == "Sprint_Loop":
		stride = sin(TAU * _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01))

	var aim := smoothstep(0.0, 1.0, _pose_aim_weight)
	var ordinary := smoothstep(0.0, 1.0, _carry)
	var tactical := smoothstep(0.0, 1.0, _tac)
	var reload := clampf(_reload_phase, 0.0, 1.0)
	var exchange := smoothstep(0.0, 0.14, reload) * (1.0 - smoothstep(0.81, 1.0, reload))

	var palm_weight := 1.0 - maxf(maxf(ordinary, tactical), exchange) if single_load else 0.0
	if palm_weight > 0.0:
		# Turn the chest so the support shoulder can reach without losing stock contact.
		var rig_up := (_dst.global_basis.orthonormalized().inverse() * up).normalized()
		var yaw := -0.90 * palm_weight
		_rotate_bone_global(_dst.find_bone("spine_02"), Quaternion(rig_up, yaw * 0.45))
		_rotate_bone_global(_dst.find_bone("spine_03"), Quaternion(rig_up, yaw * 0.55))
		_rotate_bone_global(_dst.find_bone("neck_01"), Quaternion(rig_up, -yaw))
	var head := _bone_pos("Head")
	var shoulder := _bone_pos("upperarm_r")
	var ready_grip := shoulder - up * 0.25 + forward * 0.20 + side * 0.01
	var aim_grip := head - up * 0.16 + forward * 0.19 + side * 0.16 + up * (sin(_aim_pitch) * 0.15)
	var carry_grip := feet + up * (1.24 + 0.018 * stride) + forward * 0.30 + side * 0.27
	var tac_grip := head - up * (0.13 - 0.015 * stride) + forward * 0.19 + side * 0.16
	var reload_grip := shoulder - up * 0.26 + forward * 0.32 - side * 0.04
	var grip := ready_grip.lerp(aim_grip, aim).lerp(carry_grip, ordinary).lerp(tac_grip, tactical)
	if single_load:
		reload_grip += up * 0.08 - forward * 0.045 - side * 0.04
	var shove: Vector3 = _rifle.recoil()
	grip = grip.lerp(reload_grip, exchange) - forward * (shove.x * 0.5)

	var aim_line := forward * cos(_aim_pitch) + up * sin(_aim_pitch)
	var barrel := (forward - up * 0.23).lerp(aim_line, aim)
	barrel = barrel.lerp(forward * 0.71 - side * 0.61 - up * 0.37, ordinary)
	barrel = barrel.lerp(up + forward * 0.06 + side * (0.025 + 0.035 * stride), tactical)
	barrel = barrel.lerp(forward - side * 0.05 + up * 0.18, exchange)
	barrel = (barrel + up * shove.y * 0.8).normalized()
	var top := up.lerp(up * 0.77 + side * 0.61, ordinary)
	top = top.lerp(side * 0.86 + forward * 0.48, tactical)
	var reload_top := up * 0.74 + side * 0.67 if single_load else up * 0.88 + side * 0.48
	top = top.lerp(reload_top, exchange)
	top = (top - barrel * top.dot(barrel)).normalized()
	# Roll around the barrel rather than changing its direction. The magazine faces forward.
	top = top.rotated(barrel, -PI * 0.5 * tactical * (1.0 - exchange))
	var orientation := Basis(barrel, top, top.cross(barrel))
	_rifle.global_transform = Transform3D(orientation, grip - orientation * (M99_GRIP if single_load else HTI_GRIP))

	# Keep the free carries clear of the body. The ready pose instead has a dedicated
	# shoulder contact: pushing the stock sideways would lose that anchor.
	if palm_weight < 1.0:
		_resolve_weapon_collision(get_parent() as Node3D, up)
	if palm_weight > 0.0:
		var shoulder_contact := shoulder.lerp(_bone_pos("clavicle_r"), 0.39)
		var chest_front := up.cross(shoulder - _bone_pos("upperarm_l")).normalized()
		shoulder_contact += chest_front * 0.145 + forward * 0.045 + up * lerpf(-0.018, 0.008, aim)
		var seated_origin := shoulder_contact - orientation * M99_STOCK_PAD
		_rifle.global_position = _rifle.global_position.lerp(seated_origin, palm_weight)
	var target := _rifle.global_transform
	var right_wrist := target * (M99_WRIST_R if single_load else HTI_WRIST_R)
	var support := HTI_WRIST_L.lerp(Vector3(-0.370, -0.016, 0.050), ordinary)
	if single_load:
		# Seat the palm beneath the fore-end in idle and aim.
		support = M99_WRIST_L.lerp(M99_READY_WRIST_L, palm_weight)
	var left_wrist := target * support
	var right_basis := Basis(-orientation.z, orientation.x, orientation.y)
	var left_basis := Basis(orientation.z, orientation.x, -orientation.y)
	left_basis *= Basis(Vector3.BACK, -0.24)
	if palm_weight > 0.0:
		# This rig's left palm normal is +X, with the thumb on +Z.
		var cradle := Basis(orientation.y, orientation.x, orientation.z)
		left_basis = left_basis.slerp(cradle * Basis(Vector3.RIGHT, -0.56), palm_weight)
	if single_load:
		if exchange > 0.0:
			# Bring one cartridge from the belt to the open breech.
			var belt := feet - side * 0.22 + up * 0.99 + forward * 0.08
			var move: Array = _rifle.left_hand()
			var resting := left_wrist
			var resting_palm := left_basis
			left_wrist = _left_reach(move[0], resting, belt, target, 1.0).lerp(_left_reach(move[1], resting, belt, target, 1.0), move[2])
			left_basis = _left_palm(move[0], resting_palm, orientation).slerp(_left_palm(move[1], resting_palm, orientation), move[2])
	if not single_load and exchange > 0.0:
		var mag: Vector3 = target * _rifle.hti_mag_hand(reload)
		var belt := feet - side * 0.20 + up * 0.98 + forward * 0.10
		var fetch := smoothstep(0.33, 0.46, reload) * (1.0 - smoothstep(0.49, 0.60, reload))
		var swap := smoothstep(0.04, 0.19, reload) * (1.0 - smoothstep(0.76, 0.99, reload))
		left_wrist = left_wrist.lerp(mag.lerp(belt, fetch), swap)
		left_basis = left_basis.slerp(right_basis * Basis(Vector3.UP, -1.04) * Basis(Vector3.BACK, -0.64), swap)

	right_wrist = _right_reach(right_wrist, target, 1.0)
	var right_pole := shoulder - up * 0.24 + side * 0.23 - forward * 0.18
	var tac_pole := right_wrist - up * 0.29 + side * 0.23 - forward * 0.03
	_reach_arm("upperarm_r", "lowerarm_r", "hand_r", right_wrist, right_pole.lerp(tac_pole, tactical * (1.0 - exchange)))
	# Ease the wrist toward the forearm without rolling the rifle off its grip.
	var wrist_weight := tactical * (1.0 - exchange)
	if wrist_weight > 0.0:
		var forearm := (_bone_pos("hand_r") - _bone_pos("lowerarm_r")).normalized()
		var bend := right_basis.y.angle_to(forearm)
		if bend > 0.001 and right_basis.y.cross(forearm).length_squared() > 0.0001:
			var follow := minf(bend * 0.48, deg_to_rad(24.0)) * wrist_weight
			right_basis = Basis(right_basis.y.cross(forearm).normalized(), follow) * right_basis
	var left_shoulder := _bone_pos("upperarm_l")
	var left_pole := left_shoulder - up * 0.30 - side * 0.26
	# Keep the rifle outside the right shoulder, and free the left arm to swing.
	var release := smoothstep(0.0, 0.72, tactical) * (1.0 - exchange)
	if release > 0.0:
		var free := _swinging_hand(left_shoulder, up, forward, side)
		left_wrist = left_wrist.lerp(free.origin, release)
		left_basis = left_basis.slerp(free.basis, release)
		left_pole = left_pole.lerp(left_shoulder - forward * 0.31 - up * 0.16 - side * 0.20, release)
	_reach_arm("upperarm_l", "lowerarm_l", "hand_l", left_wrist, left_pole)
	_set_wrist_basis("hand_r", right_basis)
	_set_wrist_basis("hand_l", left_basis)
	_pose_pistol_fingers("r", PISTOL_FINGERS_R)
	_pose_pistol_fingers("l", HTI_SUPPORT_FINGERS, 1.0 - release)
	if palm_weight > 0.0:
		_pose_pistol_fingers("l", M99_CRADLE_FINGERS, palm_weight * (1.0 - release))


# The left hand on its own running swing, kept clear of the hip.
func _swinging_hand(shoulder: Vector3, up: Vector3, forward: Vector3, side: Vector3) -> Transform3D:
	var clip := _bone_xf_world("hand_l")
	var swing := clampf((clip.origin - shoulder).dot(forward) / 0.36, -1.0, 1.0)
	var at := shoulder - up * (0.35 + 0.06 * (1.0 - absf(swing))) - side * 0.13 + forward * (swing * 0.32 - 0.12)
	return Transform3D(clip.basis.orthonormalized(), at)


const M99_CRADLE_FINGERS := {
	"thumb": [0.18, 0.28, 0.16],
	"index": [0.28, 0.32, 0.18],
	"middle": [0.30, 0.38, 0.20],
	"ring": [0.34, 0.40, 0.25],
	"pinky": [0.36, 0.40, 0.25],
}


const HTI_SUPPORT_FINGERS := {
	"thumb": [0.12, 0.24, 0.25],
	"index": [0.60, 0.43, 0.30],
	"middle": [0.70, 0.48, 0.34],
	"ring": [0.74, 0.50, 0.37],
	"pinky": [0.75, 0.50, 0.37],
}
