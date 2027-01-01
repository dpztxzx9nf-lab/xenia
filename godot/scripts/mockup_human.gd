extends Node3D

# Playable Quaternius Superhero body.

const Melee := preload("res://scripts/melee.gd")
const RailSwitch := preload("res://scripts/weapon_mods/rail_switch.gd")
const BodyFrame := preload("res://scripts/body_frame.gd")
const FootPlant := preload("res://scripts/foot_plant.gd")
const AnimTurnEquip := preload("res://scripts/anim_turn_equip.gd")
const AnimFootIK := preload("res://scripts/anim_foot_ik.gd")
const AnimActionMocap := preload("res://scripts/anim_action_mocap.gd")
const UAL_PATH := "res://mockup_assets/ual/AnimationLibrary_Godot_Standard.gltf"
const UAL2_PATH := "res://mockup_assets/ual/UAL2_Standard.glb"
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
var actions: AnimActionMocap  # Throws, searching, healing and heavy hits.
var _src: Skeleton3D
var _src2: Skeleton3D
var _hold_src: Skeleton3D
var _dst: Skeleton3D
var _anim: AnimationPlayer
var _anim2: AnimationPlayer
var _hold_anim: AnimationPlayer
var _pairs: Array = []
var _pairs2: Array = []
var _hold_pairs: Dictionary = {}
var _rows: Array[Array] = []  # What _apply_pose() has to know of each of _pairs, see _row_of().
var _rows2: Array[Array] = []
var _finger_bones: Dictionary[String, Array] = {}  # Side -> [bone, how it rests] for each joint.
var _hip_scale := 1.0
var _hip_scale2 := 1.0
var _use_ual2 := false
const FALL_SPEED := 1.35
var _limp := {}  # The arms of a body lying where it fell.
var _climb_clip := false
var _getup_left := 0.0
var _clip := ""
var _downed := false
var _swing_left := 0.0
var _hit_left := 0.0
static var PLAYER_LAND_TIME := 0.25
var _land_left := 0.0
var _land_depth := 0.0
var _air_time := 0.0
var _off_floor := 0.0
const HIT_RIM := preload("res://shaders/hit_rim.gdshader")
const FLASH_TIME := 0.32
const FLASH_POWER := 0.6
var _flash_left := 0.0
var _flash_power := 0.0
var _flash_paint: ShaderMaterial
var _flash_meshes: Array[MeshInstance3D] = []
var _skin_root: Node
var _kick := 0.0
var _saw_running := false
var _weapon := ""
var _holding := false
var _sprinting := false
var _rifle: Node3D
var _blend := 1.0
var _blend_rot: Dictionary = {}
var _blend_pos := Vector3.ZERO
var _clip_rot: Dictionary[int, Quaternion] = {}
var _overlaid := false
var _blend_new := false  # Those two are still a pose, and not yet how far it is from the new clip.
var _shown_rot: Dictionary = {}
var _shown_pos := Vector3.ZERO
static var BLEND_TIME := 0.16
const SETTLE_TIME := 0.24
static var CROUCH_TIME := 0.26  # The hips have half a meter to go.
var _blend_time := BLEND_TIME
# How fast the ground passes under the planted foot of each clip at its normal rate.
const GAIT_SPEED := {"Walk_Loop": 1.15, "Jog_Fwd_Loop": 4.2, "Sprint_Loop": 6.5, "Crouch_Fwd_Loop": 0.75}
# How much longer or shorter a stride may get, so that steps are neither rushed nor slow.
const STRIDE := {"Walk_Loop": Vector2(0.7, 1.25), "Jog_Fwd_Loop": Vector2(0.6, 1.0), "Sprint_Loop": Vector2(0.7, 1.15), "Crouch_Fwd_Loop": Vector2(0.8, 1.35)}
# Normalized left/right contact phases sampled from the existing leg clips.
# When traversed backwards, the forward clip's toe-off becomes touchdown.
const STEP_CONTACTS := {
	"Walk_Loop": [Vector2(0.98, 0.48), Vector2(0.26, 0.76)],
	"Jog_Fwd_Loop": [Vector2(0.02, 0.55), Vector2(0.18, 0.68)],
	"Sprint_Loop": [Vector2(0.01, 0.51), Vector2(0.18, 0.69)],
	"Crouch_Fwd_Loop": [Vector2(0.98, 0.49), Vector2(0.36, 0.81)],
}
signal foot_contact(left: bool)
var _step_sample_clip := ""
var _step_sample_phase := 0.0
var _step_cooldown := 0.0
const GAIT_START := 0.35
const GAIT_STOP := 0.16
# Above a brisk walk the legs change to a jog. The gap keeps them from flickering between the two.
const JOG_START := 2.10
const JOG_STOP := 1.80
# 0 = ready hold, 1 = sprint carry. Eased so the gun lowers into the carry instead of popping.
var _carry := 0.0
var _carry_want := 0.0
var _tac := 0.0
var _tac_want := 0.0
var _tactical := false
var _raise_gun := false
static var CARRY_TIME := 0.22
const SPRINT_LEAN := -0.06  # radians, forward
const TAC_LEAN := -0.11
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


## The middle of the head, wherever this body is posed.
func head_position() -> Vector3:
	var bone := _dst.find_bone("Head") if _dst else -1
	if bone < 0:
		return global_position + global_basis.y * 1.6
	var pose := _dst.get_bone_global_pose(bone)
	return _dst.global_transform * (pose.origin + pose.basis.y.normalized() * 0.09)


func setup(use_female: bool, range_look: bool = false, skin_id: String = "", tint: String = "") -> void:
	female = use_female or skin_id == "pace"
	if skin_id == "drift":
		female = preload("res://scripts/crew_skin.gd").member(tint)["female"]
	process_priority = 80
	var body := _load_gltf(FEMALE_PATH if female else MALE_PATH)
	var anim_root := _load_gltf(UAL_PATH)
	var ual2_root := _load_gltf(UAL2_PATH)
	var hold_root := _load_gltf(UAL_PATH)
	if body == null or anim_root == null or hold_root == null:
		push_error("Mockup humanoid failed to load")
		return
	add_child(anim_root)
	if ual2_root:
		add_child(ual2_root)
	add_child(hold_root)
	add_child(body)
	_skin_root = body
	# The Quaternius rest pose faces the opposite way from the player.
	body.rotation.y = PI
	_src = _find_skel(anim_root)
	_src2 = _find_skel(ual2_root) if ual2_root else null
	_hold_src = _find_skel(hold_root)
	_dst = _find_skel(body)
	_anim = _find_anim(anim_root)
	_anim2 = _find_anim(ual2_root) if ual2_root else null
	_hold_anim = _find_anim(hold_root)
	for mesh in anim_root.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = false
	if ual2_root:
		for mesh in ual2_root.find_children("*", "MeshInstance3D", true, false):
			mesh.visible = false
	for mesh in hold_root.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = false
	_dress(body, skin_id != "drift")
	if skin_id == "drift":
		_has_skin_mesh = preload("res://scripts/crew_skin.gd").apply(body, tint)
		if not _has_skin_mesh:
			_dress(body)
	elif skin_id == "pace":
		_has_skin_mesh = preload("res://scripts/pace_skin.gd").apply(body, _dst)
	if range_look and not _has_skin_mesh:
		_using_range_mesh = preload("res://scripts/range_character_look.gd").apply(body, _dst, female)
	for node in body.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		# No wider: a camera within the margin gets the finest level of the mesh, however small it is drawn.
		mi.extra_cull_margin = maxf(mi.extra_cull_margin, 0.6)
		if _has_skin_mesh and mi.is_in_group(&"skin_visible_surface"):
			preload("res://scripts/shadow_double.gd").give(mi)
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
	_pairs2.clear()
	if _src2:
		for dst_name in BONE_MAP.values():
			var s2 := _src2.find_bone(dst_name)
			var d2 := _dst.find_bone(dst_name)
			if s2 >= 0 and d2 >= 0:
				_pairs2.append([s2, d2])
	_rows.assign(_pairs.map(func(pair: Array) -> Array: return _row_of(_src, pair[0], pair[1])))
	_rows2.assign(_pairs2.map(func(pair: Array) -> Array: return _row_of(_src2, pair[0], pair[1])))
	_finger_bones.clear()
	var src_hip := _global_rest(_src, _src.find_bone("DEF-hips")).origin.y
	var dst_hip := _global_rest(_dst, _dst.find_bone("pelvis")).origin.y
	_hip_scale = dst_hip / maxf(src_hip, 0.001)
	if _src2:
		var src2_hip := _global_rest(_src2, _src2.find_bone("pelvis")).origin.y
		_hip_scale2 = dst_hip / maxf(src2_hip, 0.001)
	actions = AnimActionMocap.new(self)
	_attach_rifle()
	_play_hold_clip()
	_play_clip("Idle_Loop")
	_apply_pose(0.0)


func refresh_weapon() -> void:
	if _rifle and _holding:
		_rifle.show_kind(_weapon)
		_apply_weapon_scale()


func set_weapon(kind: String) -> void:
	kind = Weapons.resolve(kind)
	if _turn_equip and _turn_equip.pending and kind == _swap_queued:
		return  # Already on its way into the hands.
	if kind == _weapon:
		if _turn_equip and _turn_equip.pending and kind != _turn_equip.swap_to:
			_turn_equip.cancel_swap()
			_swap_queued = ""
		return
	if _turn_equip == null:
		_turn_equip = AnimTurnEquip.new()
	if _dst and _turn_equip.begin_swap(_swap_queued if _turn_equip.pending else _weapon, kind) and _hit_left <= 0.0 and not _downed:
		# Keep the old weapon in hand while it dips toward the hip; the new one comes up after.
		_swap_queued = kind
		return
	_swap_queued = ""
	_commit_weapon(kind)


## Out of the hands at once, for when they are needed on something else.
func put_away() -> void:
	if _turn_equip and _turn_equip.pending and _swap_queued == "":
		_turn_equip.cancel_swap()
		_swap_queued = ""
		_commit_weapon("")


## A swing does not wait for the hand weapon to have been drawn: it is in hand from here on.
func _take_melee_now() -> void:
	if _turn_equip and _turn_equip.pending and Melee.has(_swap_queued):
		var queued := _swap_queued
		_turn_equip.cancel_swap()
		_swap_queued = ""
		_commit_weapon(queued)


func _commit_weapon(kind: String) -> void:
	_begin_blend()
	if _dst and not _shown_rot.is_empty():
		_fade_from_here(SWAP_FADE, true)
		_fade_hands.clear()  # The new gun starts where the hand is, not where the old one was.
	_reload_phase = -1.0
	if _l_ik:
		_l_ik.active = false
	if _rifle and _rifle.get_parent() != self:
		_rifle.reparent(self, true)
	_weapon = kind
	_melee_at = -1.0
	_winding = false
	_melee_drawn = -1.0
	_melee_ease = 1.0
	_holding = Weapons.DEFS.has(kind)
	_weapon_samples.erase(kind)
	_weapon_clumps.erase(kind)
	if _rifle:
		_rifle.show_kind(kind if _holding else "")
		_apply_weapon_scale()
	_play_hold_clip()


# Real-world lengths against the ~1.84 m character. The meshes are modelled close to
# real size for rifles, but pistols came out about twice life size, and the RPG, shotguns
# and some long guns were too big. Scale is uniform about the grip (the node origin), so
# the silhouette stays the same and the grip/support metas scale with it.
const WEAPON_SCALE := {
	"glock": 0.50, "m18": 0.50, "m1911": 0.50, "staccato": 0.50, "deagle": 0.52, "revolver": 1.0,
	"uzi": 0.85, "mpx": 0.82, "tavor": 0.80,
	"scar": 0.94,
	"rpg": 0.80,
	"mossberg": 0.88, "mac1014": 0.88, "spas12": 0.88, "ksg": 0.88, "sawed_off": 0.75,
	"cal50": 0.96,
	"lmg_tan": 0.92,
}
var _hand_attach: BoneAttachment3D
var _told := ""
## Lays both arms round something heavy once everything else is posed, see coop/carry_pose.gd.
var burden: Callable
## Somebody carries this body, and poses it too. See coop/lift_pose.gd.
var lifted := false
const PISTOL_SUPPORT_WIDTH := {"glock": 0.044, "m18": 0.044, "m1911": 0.042, "staccato": 0.046, "deagle": 0.052, "revolver": 0.048}

func _apply_weapon_scale() -> void:
	var f: float = WEAPON_SCALE.get(_weapon, 1.0)
	_rifle.scale = Vector3.ONE * f


func swing() -> void:
	_hit_left = 0.0
	_take_melee_now()
	if Melee.has(_weapon):
		# The next one comes back the other way, unless there was a pause.
		_winding = false
		_melee_side = _melee_side + 1 if _melee_rest < 0.45 else 0
		_melee_at = 0.0
		_melee_caught = 0.0
		_melee_drawn = -1.0
		_melee_ease = 1.0
		return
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
		_getup_left = 0.0
		_watch_posture()
		_fall()
	else:
		_begin_blend()
		if _anim2 and _anim2.has_animation("LayToIdle"):
			_getup_left = _clip_hold("LayToIdle", 1.2) * 0.72
			_play_clip("LayToIdle", false)
		else:
			_play_clip("Idle_Loop")
	if _rifle:
		_rifle.visible = not on


# The clip falls with its fists up. The arms go limp instead, on their way to how they end up lying.
func _fall() -> void:
	_play_clip("Death01", false)
	if _anim.assigned_animation != "Death01":
		return
	_anim.speed_scale = FALL_SPEED
	if _limp.is_empty():
		var was: Array[Quaternion] = []
		for i in _dst.get_bone_count():
			was.append(_dst.get_bone_pose_rotation(i))
		_blend = 1.0
		_anim.seek(_anim.current_animation_length, true)
		_apply_pose()
		for i in _dst.get_bone_count():
			if HOLD_BONES.has(_dst.get_bone_name(i)):
				_limp[i] = _dst.get_bone_pose_rotation(i)
		for i in was.size():
			_dst.set_bone_pose_rotation(i, was[i])
		_anim.play("Death01")
		_anim.seek(0.0, true)


func _go_limp() -> void:
	if _clip == "Death01":
		for i: int in _limp:
			_dst.set_bone_pose_rotation(i, _limp[i])


func react_hit() -> bool:
	if _downed:
		return true
	# The clip has empty hands. With a gun or a tool in them it would leave that hanging in the air.
	if _armed() and actions:
		return actions.begin("hit")
	var clip := _first_clip(["Hit_Chest", "Hit_Head"])
	if clip.is_empty():
		return false
	_swing_left = 0.0
	_hit_left = _clip_hold(clip, 0.42)
	_play_clip(clip, false)
	return true


func _armed() -> bool:
	return _rifle != null and _rifle.visible and (_has_long_gun_pose() or is_pistol() or Melee.has(_weapon))


func is_reacting() -> bool:
	return _hit_left > 0.0 or (actions != null and actions.is_hit())


func clear_landing() -> void:
	_off_floor = 0.0
	_air_time = 0.0
	_land_left = 0.0


func land(weight: float, crouching: bool = false) -> void:
	var w := clampf(weight, 0.0, 1.0)
	if _player_stance:
		_land_left = lerpf(PLAYER_LAND_TIME * 0.85, PLAYER_LAND_TIME * 1.35, w)
		_land_depth = lerpf(0.06, 0.19, w) * (0.62 if crouching else 1.0)
	else:
		_land_left = 0.28


## Swimming, or sitting in a boat: a loop that takes the place of standing and walking.
var pose_clip := ""
var pose_once := false  # It ends, and stays at its last moment.
var pose_clip_rate := 1.0
## What this body stands in while that drives, such as a pod. Its feet are planted in there, and the
## way that it covers does not count as walked.
var carrier: Node3D:
	set(value):
		if value == carrier:
			return
		carrier = value
		if _turn_equip:
			_turn_equip.reset_turn()
		if _feet:
			_feet.carrier = value
		if _tail == null and _dst:
			_tail = _dst.find_child("Ponytail", true, false)
		if _tail:
			_tail.carrier = value
		if value == null:
			sway = Vector2.ZERO
			rotation.z = 0.0
## How a body on its feet leans against the pull of what carries it: over x and over z, in radians.
var sway := Vector2.ZERO
var _tail: Node3D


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
	_getup_left = maxf(_getup_left - delta, 0.0)
	if _getup_left > 0.0 and speed > 0.5:
		_getup_left = 0.0
	var off_floor_before := _off_floor
	# Someone climbing holds on to something. They don't fall underneath it, or land after it.
	var climbing := _move_tech_kind in ["vault", "mantle"] and _move_tech_weight > 0.01
	_off_floor = 0.0 if on_floor or climbing else _off_floor + delta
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
	if _getup_left > 0.0:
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
		want = "Jog_Fwd_Loop" if _jogs(speed) else "Walk_Loop"
	elif _holding and not Melee.has(_weapon):
		want = _first_clip(["Pistol_Idle_Loop", "Pistol_Aim_Neutral", "Sword_Idle"])
		if want.is_empty():
			want = "Idle_Loop"
	if pose_clip != "":
		want = pose_clip
		loop = not pose_once
	if want != _clip:
		_play_clip(want, loop)


func _jogs(speed: float) -> bool:
	return _player_stance and limp < 0.7 and speed > (JOG_STOP if _clip == "Jog_Fwd_Loop" else JOG_START)


func _play_attack() -> void:
	if _holding:
		var shot := _first_clip(["Pistol_Shoot", "Sword_Attack"])
		if not shot.is_empty():
			_swing_left = _clip_hold(shot, 0.28)
			_play_clip(shot, false)
			return
	_play_punch()


var punch_side := 0  # Of the next one.


func _play_punch() -> void:
	# Left, then right.
	var clip := _first_clip(["Punch_Jab", "Punch_Cross"] if punch_side == 0 else ["Punch_Cross", "Punch_Jab"])
	if clip.is_empty():
		clip = "Punch_Jab"
	punch_side = 1 - punch_side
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
	"rattler": [Vector2(-0.355, 0.095), Vector2(0.000, 0.005), Vector2(0.185, 0.064), 0.72],
	"uzi": [Vector2(-0.262, 0.045), Vector2(-0.008, 0.030), Vector2(0.140, 0.064), 0.55],
	"mpx": [Vector2(-0.340, 0.140), Vector2(0.010, 0.045), Vector2(0.235, 0.118), 0.60],
	"mp5": [Vector2(-0.300, 0.125), Vector2(-0.006, 0.055), Vector2(0.225, 0.139), 0.60],
	"aug": [Vector2(-0.320, 0.110), Vector2(0.012, 0.045), Vector2(0.235, 0.109), 0.60],
	"tavor": [Vector2(-0.410, 0.085), Vector2(0.004, 0.004), Vector2(0.195, 0.058), 0.60],
	"mp7": [Vector2(-0.318, 0.055), Vector2(0.002, 0.012), Vector2(0.088, 0.018), 0.52],
	"m79": [Vector2(-0.275, 0.044), Vector2(-0.020, 0.004), Vector2(0.240, -0.010), 0.66],
	"pipe_shotgun": [Vector2(-0.275, 0.040), Vector2(-0.020, 0.004), Vector2(0.240, -0.010), 0.66],
	"mgl": [Vector2(-0.220, 0.130), Vector2(-0.004, 0.060), Vector2(0.405, 0.085), 0.60],
	"flamethrower": [Vector2(-0.312, 0.050), Vector2(-0.010, 0.000), Vector2(0.255, 0.030), 0.64],
	"bow": [Vector2(-0.200, -0.020), Vector2(0.297, 0.060), Vector2(0.445, -0.020), 0.95],
	"crossbow": [Vector2(-0.312, 0.055), Vector2(-0.010, 0.018), Vector2(0.250, 0.040), 0.62],
	"svch": [Vector2(-0.243, 0.070), Vector2(-0.010, 0.018), Vector2(0.250, 0.040), 0.62],
	"bolt": [Vector2(-0.348, -0.025), Vector2(-0.055, -0.005), Vector2(0.170, -0.023), 0.70],
	"ruger22": [Vector2(-0.342, -0.032), Vector2(-0.050, -0.004), Vector2(0.255, -0.008), 0.68],
	"mini14": [Vector2(-0.328, -0.036), Vector2(-0.052, -0.006), Vector2(0.255, -0.008), 0.68],
	"lever3030": [Vector2(-0.328, -0.038), Vector2(-0.046, -0.004), Vector2(0.245, 0.006), 0.68],
	"honeybadger": [Vector2(-0.266, 0.130), Vector2(-0.012, 0.055), Vector2(0.235, 0.122), 0.62],
	"galil": [Vector2(-0.322, -0.010), Vector2(-0.040, -0.025), Vector2(0.240, 0.010), 0.70],
	"mp9": [Vector2(-0.330, 0.030), Vector2(-0.018, -0.030), Vector2(0.125, -0.030), 0.50],
	"mcx_spear": [Vector2(-0.272, 0.120), Vector2(-0.012, 0.055), Vector2(0.285, 0.146), 0.66],
	"vss": [Vector2(-0.376, -0.005), Vector2(-0.074, -0.022), Vector2(0.240, 0.032), 0.70],
	"ksg": [Vector2(-0.370, 0.080), Vector2(-0.024, 0.006), Vector2(0.235, 0.052), 0.60],
	"lmg_tan": [Vector2(-0.345, 0.090), Vector2(0.000, 0.000), Vector2(0.270, 0.050), 0.90],
	"cal50": [Vector2(-0.272, 0.060), Vector2(-0.005, 0.012), Vector2(0.235, 0.018), 0.66],
	"mossberg": [Vector2(-0.415, -0.065), Vector2(-0.120, -0.018), Vector2(0.200, -0.036), 0.72],
	"mac1014": [Vector2(-0.335, 0.025), Vector2(-0.005, 0.020), Vector2(0.255, 0.042), 0.68],
	"spas12": [Vector2(-0.322, 0.055), Vector2(-0.006, 0.006), Vector2(0.345, 0.050), 0.72],
	# No stock. It is braced as if it had one, so it stays out in front of the chest.
	"sawed_off": [Vector2(-0.300, -0.070), Vector2(-0.005, 0.015), Vector2(0.310, -0.034), 0.62],
	# The tube lies on top of the shoulder and both hands take a pistol grip.
	"rpg": [Vector2(-0.300, 0.020), Vector2(0.000, 0.000), Vector2(-0.120, 0.020), 0.25],
	# Carried at the waist by its two handles.
	"chainsaw": [Vector2(0.0, 0.0), Vector2(0.015, 0.040), Vector2(0.255, 0.193), 0.30],
}
const BLADE := 0.65  # How much of that turn the chest makes. More puts the neck behind the shoulder.
# From the middle of a grip to the wrist, in metres.
const GRIP_TO_WRIST := Vector3(-0.063, -0.043, -0.039)
const SUPPORT_SIDE := 0.046
# From an angled grip in the palm to the wrist of the hand cradling it.
const CRADLE_TO_WRIST := Vector3(-0.075, -0.030, 0.0)


func _has_long_gun_pose() -> bool:
	return LONG_GUNS.has(_weapon)


func _pose_long_gun(delta: float) -> void:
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
	var change := WeaponHandling.reload_weight(_reload_phase, _rifle.reload_seconds() if _rifle else 2.0)
	var tilt := _reload_tilt() * change
	# Spread a modest turn up the torso, then share the gaze correction
	# with the head so the collar and neck are not twisted in opposite directions.
	# Each part turns about its own length, so a bent back stays bent forward and not sideways.
	var yaw := -float(points[3]) * BLADE * steady
	_twist_bone("spine_01", "spine_02", yaw * 0.20)
	_twist_bone("spine_02", "spine_03", yaw * 0.35)
	_twist_bone("spine_03", "neck_01", yaw * 0.45)
	_twist_bone("neck_01", "Head", -yaw * 0.40)
	_twist_bone("Head", "", -yaw * 0.60)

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
	pad -= forward * shove.x * 0.50
	pad -= forward * change * float(WeaponHandling.DEFS[_weapon].get("back", 0.0))
	var angle := lerpf(lerpf(-0.055, _aim_pitch, aim), 0.0, change) + shove.y * 0.7 + tilt.z * 0.60
	var barrel := (forward * cos(angle) + up * sin(angle)).rotated(up, tilt.y * 0.45)
	var top := (up - barrel * up.dot(barrel)).normalized()
	top = top.rotated(barrel, tilt.x * 0.85 + shove.z)
	var basis := Basis(barrel, top, top.cross(barrel))
	var origin := pad - basis * stock * size
	if saw:
		var swing_angle := -0.10 + _kick * 0.5
		barrel = (forward * cos(swing_angle) + up * sin(swing_angle) - side * 0.16).normalized()
		top = (up - barrel * up.dot(barrel)).normalized()
		basis = Basis(barrel, top, top.cross(barrel))
		origin = shoulder_r - up * 0.42 + forward * 0.16 - side * 0.02
	if aim > 0.0 and WeaponSights.has(_weapon):
		# Up to the eye and in towards the cheek. The head comes the rest of the way (_carry_head).
		var off := axes.inverse() * (_eye_at(_neck_wanted()) - (origin + basis * _rear_sight() * size))
		origin += (up * clampf(off.y - 0.025, -0.02, SIGHT_RISE) + side * clampf(off.x * 0.6, -SIGHT_IN, 0.0) - forward * STOCK_BACK) * aim * (1.0 - change)
	if carry > 0.0:
		var pose := _carry_pose(body, up, forward, side)
		origin = origin.lerp(pose[0], carry)
		basis = _blend_gun_basis(basis, pose[1], carry)
	if tac > 0.0:
		var pose := _tac_pose(body, up, forward, side)
		origin = origin.lerp(pose[0], tac)
		basis = _blend_gun_basis(basis, pose[1], tac)
	_rifle.global_transform = Transform3D(basis.scaled(Vector3.ONE * size), origin)
	# Clear of the body, but eased, because the way out can change from one frame to the next.
	var push := Vector3.ZERO
	if steady < 1.0 or saw:
		_resolve_weapon_collision(body, up)
		push = axes.inverse() * (_rifle.global_position - origin)
	_gun_push = _gun_push.lerp(push, 1.0 - exp(-delta / 0.07))
	_rifle.global_position = origin + axes * _gun_push
	if not saw:
		_bring_in_reach(points, size, up, smoothstep(0.0, 1.0, steady), 1.0 - smoothstep(0.0, 0.72, tac))
		shoulder_r = _bone_pos("upperarm_r")
		shoulder_l = _bone_pos("upperarm_l")
	_shape_long_gun(forward, up, side, saw)
	var gun := _rifle.global_transform

	var right_wrist := gun * (_on_gun(points[1]) + GRIP_TO_WRIST / size)
	var support := _support_wrist(points, size)
	var left_wrist := gun * (support - Vector3(_hand_back(support, size), 0.0, 0.0))
	var right_basis := Basis(-basis.z, basis.x, basis.y)
	var left_basis := Basis(basis.y, basis.x, basis.z) * Basis(Vector3.RIGHT, -0.55)
	# A fitted foregrip is held like the launcher's front grip.
	var foregrip: bool = _rifle.has_meta("grip_hold")
	if launcher or foregrip:
		left_basis = right_basis
	elif saw:
		# Palm down over the front handle.
		left_wrist = gun * (_on_gun(points[2]) + Vector3(-0.075, 0.030, 0.02))
		left_basis = Basis(-basis.y, basis.x, -basis.z)
	var fingers_r := HandPose.from_curls(PISTOL_FINGERS_R)
	var fingers_l := HandPose.from_curls(PISTOL_FINGERS_L if launcher or foregrip or saw else CRADLE_FINGERS)
	var reaching: float = _rifle.bolt_reach()
	var levered: Transform3D = _rifle.lever_swing()
	if _weapon in ["bow", "mp9"]:  # A fist around the riser, or the grip at the front of the frame.
		var held := _gun_frame()
		var fist := ReloadMotion.grip(_weapon, "support")
		left_wrist = held * fist.at.origin
		left_basis = held.basis * fist.at.basis
		fingers_l = fist.fingers
	if _weapon == "bow":  # Three fingers on the string.
		var held := _gun_frame()
		var hooked := ReloadMotion.grip(_weapon, "grip")
		right_wrist = held * hooked.at.origin
		right_basis = held.basis * hooked.at.basis
		fingers_r = hooked.fingers
	if _reload_phase >= 0.0 or reaching > 0.0 or levered != Transform3D.IDENTITY:
		var frame := _gun_frame()
		var firing := _grip_from(frame, right_basis, right_wrist, fingers_r)
		firing.at = levered * firing.at
		if _reload_phase >= 0.0:
			var now := _work_reload(frame, _grip_from(frame, left_basis, left_wrist, fingers_l), firing)
			left_wrist = frame * now.left.origin
			left_basis = frame.basis * now.left.basis
			fingers_l = now.left_fingers
			firing.at = now.right
			firing.fingers = now.right_fingers
		elif reaching > 0.0:
			var bolt := ReloadMotion.grip(_weapon, "bolt")
			firing.at = firing.at.interpolate_with(_rifle.part_places()["action"] * bolt.at, reaching)
			firing.fingers = HandPose.mix(firing.fingers, bolt.fingers, reaching)
		right_wrist = frame * firing.at.origin
		right_basis = frame.basis * firing.at.basis
		fingers_r = firing.fingers
	_lead_shoulder("r", right_wrist)
	shoulder_r = _bone_pos("upperarm_r")
	_reach_arm("upperarm_r", "lowerarm_r", "hand_r", right_wrist, shoulder_r - up * 0.28 + side * 0.14 + forward * 0.045)
	var left_pole := (shoulder_l - up * 0.28 - side * 0.16).lerp(_working_elbow(left_wrist), change)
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
	_pose_fingers("r", fingers_r)
	_pose_fingers("l", fingers_l)


# --- Reloads (reload_motion.gd) ----------------------------------------------------------

## The gun's own place in metres, without its scale and the mirroring of the rig.
func _gun_frame() -> Transform3D:
	var gun := _rifle.global_transform
	var barrel := gun.basis.x.normalized()
	var top := gun.basis.y.normalized()
	return Transform3D(Basis(barrel, top, barrel.cross(top)), gun.origin)


func _grip_from(frame: Transform3D, palm: Basis, wrist: Vector3, fingers: PackedFloat32Array) -> ReloadMotion.Grip:
	var made := ReloadMotion.Grip.new()
	made.at = frame.affine_inverse() * Transform3D(palm.orthonormalized(), wrist)
	made.fingers = fingers
	return made


## How the reload tips the gun: over to the right, muzzle to the left, and muzzle up.
func _reload_tilt() -> Vector3:
	if _reload_phase < 0.0:
		return Vector3.ZERO
	return ReloadMotion.held_up(_rifle.plan(), _reload_phase)[1]


## Both hands and what they carry at this moment, with the pouch on this body's own belt.
func _work_reload(frame: Transform3D, left: ReloadMotion.Grip, right: ReloadMotion.Grip) -> ReloadMotion.Moment:
	var stand := Transform3D(global_basis.orthonormalized(), global_position).affine_inverse()
	var hips := stand * _bone_pos("pelvis")
	var palm := Basis(Vector3(0.96, 0.0, 0.28), Vector3(0.0, -1.0, 0.0), Vector3(0.28, 0.0, -0.96))
	var belt := Transform3D(palm, hips + Vector3(-0.215, 0.10, -0.075))
	var now := ReloadMotion.at(_rifle.plan(), _reload_phase, left, right, _rifle.part_places(), stand * frame, belt, stand * _bone_pos("upperarm_l"))
	_rifle.hold_load(now)
	return now


## Which way the left elbow is led while that hand works: down and out for a hand held up in front,
## and carried around with the arm from there, so that it never flips over on the way to the belt.
func _working_elbow(wrist: Vector3) -> Vector3:
	var shoulder := _bone_pos("upperarm_l")
	var axes := global_basis.orthonormalized()
	var way := (axes.inverse() * (wrist - shoulder)).normalized()
	return shoulder + axes * (Quaternion(Vector3.FORWARD, way) * Vector3(-0.24, -0.42, 0.0))


func _pose_fingers(side: String, pose: PackedFloat32Array, weight := 1.0) -> void:
	if not _finger_bones.has(side):
		var found := []
		for finger: String in HandPose.FINGERS:
			for joint: String in ["01", "02", "03"]:
				var bone := _dst.find_bone("%s_%s_%s" % [finger, joint, side])
				found.append([bone, _dst.get_bone_rest(bone).basis.get_rotation_quaternion() if bone >= 0 else Quaternion.IDENTITY])
		_finger_bones[side] = found
	var bones := _finger_bones[side]
	for f in 5:
		var bent := HandPose.turns(pose, f)
		for k in 3:
			var bone: int = bones[f * 3 + k][0]
			if bone >= 0:
				var rest: Quaternion = bones[f * 3 + k][1]
				_dst.set_bone_pose_rotation(bone, _dst.get_bone_pose_rotation(bone).slerp(rest * bent[k], weight))


# Where the left wrist belongs on a long gun at rest, in the gun's own space.
func _support_wrist(points: Array, size: float) -> Vector3:
	if _weapon == "rpg" or _rifle.has_meta("grip_hold"):
		var front: Vector3 = _rifle.get_meta("grip_hold", _on_gun(points[2]))
		return front + Vector3(GRIP_TO_WRIST.x, GRIP_TO_WRIST.y, -GRIP_TO_WRIST.z) / size
	if _rifle.has_meta("grip_rest"):
		return (_rifle.get_meta("grip_rest") as Vector3) + (CRADLE_TO_WRIST + Vector3(0.0, 0.0, SUPPORT_SIDE)) / size
	return _on_gun(points[2]) + _rifle.pump_offset() + Vector3(0.0, 0.0, SUPPORT_SIDE / size)


# How far back along the gun, in the gun's own space, the left hand has to come for a bent elbow.
# A hand on a grip stays where it is, and one on a pump is on it by the first few centimetres.
const HAND_BACK := 0.10
func _hand_back(wrist: Vector3, size: float) -> float:
	if _weapon == "rpg" or _rifle.has_meta("grip_hold") or _rifle.has_meta("grip_rest"):
		return 0.0
	var gun := _rifle.global_transform
	var way := gun * wrist - _bone_pos("upperarm_l")
	var along := gun.basis.x.normalized()
	var arm := _arm_length("l") * 0.93
	var ahead := way.dot(along)
	var across := (way - along * ahead).length()
	var pumped := clampf(_rifle.pump_offset().length() * size / 0.045, 0.0, 1.0)
	return clampf(ahead - sqrt(maxf(arm * arm - across * across, 0.0)), 0.0, HAND_BACK) / size * (1.0 - pumped)


# The running clips swing the left shoulder away from the gun. Shouldered, the chest turns
# until that hand reaches again, with the stock still on its pad. Carried, the gun comes in.
func _bring_in_reach(points: Array, size: float, up: Vector3, shouldered: float, weight: float) -> void:
	if weight <= 0.0:
		return
	var wrist := _support_wrist(points, size)
	wrist.x -= _hand_back(wrist, size)
	var chest := _dst.find_bone("spine_03")
	var rig_up := (_dst.global_basis.orthonormalized().inverse() * up).normalized()
	var arm := _arm_length("l")
	for attempt in 4:
		var shoulder := _bone_pos("upperarm_l")
		var way := shoulder - _rifle.global_transform * wrist
		var short := way.length() - arm
		if short < 0.001:
			return
		var pad := _bone_pos("upperarm_r")
		_rotate_bone_global(chest, Quaternion(rig_up, -clampf(short / 0.34, 0.0, 0.30) * shouldered * weight))
		_rifle.global_position += (_bone_pos("upperarm_r") - pad) + way.normalized() * short * (1.0 - shouldered) * weight


# The collarbone goes along when an arm reaches in front of the chest. Left behind, the shoulder
# blade sticks out as a corner.
func _lead_shoulder(side: String, wrist: Vector3) -> void:
	var from := _bone_pos("clavicle_" + side)
	var rig := _dst.global_basis.orthonormalized().inverse()
	var now := (rig * (_bone_pos("upperarm_" + side) - from)).normalized()
	var way := (rig * (wrist - from)).normalized()
	var angle := now.angle_to(way)
	if angle > 0.01:
		_rotate_bone_global(_dst.find_bone("clavicle_" + side), Quaternion(now.cross(way).normalized(), minf(angle * 0.4, SHOULDER_LEAD)))


const SHOULDER_LEAD := 0.42


func _arm_length(side: String) -> float:
	var elbow := _bone_pos("lowerarm_" + side)
	return (_bone_pos("upperarm_" + side).distance_to(elbow) + elbow.distance_to(_bone_pos("hand_" + side))) * 0.985


func _on_gun(point: Vector2) -> Vector3:
	return Vector3(point.x, point.y, 0.0)


func is_pistol() -> bool:
	return PISTOL_GRIP_R.has(_weapon)


# Sprinting: the gun lies across the chest in both hands, muzzle low and to the left.
func _carry_pose(_body: Node3D, up: Vector3, forward: Vector3, right: Vector3) -> Array:
	var barrel := (forward * 0.62 - right * 0.66 - up * 0.30).normalized()
	var top := (up * 0.90 + forward * 0.34 - right * 0.10).normalized()
	var beat := sin(_stride_phase())
	barrel = barrel.rotated(up, beat * 0.10)
	var hold := Vector3(0.015 + beat * 0.018, -0.225 + sin(_stride_phase() * 2.0) * 0.016, 0.275)
	return _carried_gun(barrel, top, hold, up, forward, right)


# How far through a pair of steps the running clip is, as an angle.
func _stride_phase() -> float:
	return wrapf(_running_phase() + _phase_left * _phase_off, 0.0, TAU)


func _running_phase() -> float:
	if _anim == null or _clip != "Sprint_Loop":
		return 0.0
	return _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01) * TAU


## Arms that swing with a sprint come out of it from where they are in their swing.
func _ease_phase(delta: float) -> void:
	_phase_left = move_toward(_phase_left, 0.0, delta / 0.20)
	if _phase_clip != _clip:
		_phase_clip = _clip
		_phase_off = angle_difference(_running_phase(), _phase_shown)
		_phase_left = 1.0
	_phase_shown = _stride_phase()


var _phase_clip := ""
var _phase_shown := 0.0
var _phase_off := 0.0
var _phase_left := 0.0


# Place a gun by its grip, measured from the right shoulder (right, up, forward), so the
# firing hand can always reach it however far the body leans.
func _carried_gun(barrel: Vector3, top: Vector3, hold: Vector3, up: Vector3, forward: Vector3, right: Vector3) -> Array:
	top = (top - barrel * top.dot(barrel)).normalized()
	var made := Basis(barrel, top, top.cross(barrel).normalized())
	var grip := _bone_pos("upperarm_r") + right * hold.x + up * hold.y + forward * hold.z
	var points: Array = LONG_GUNS[_weapon]
	return [grip - made * _on_gun(points[1]) * float(WEAPON_SCALE.get(_weapon, 1.0)), made]


func set_sprint_style(tactical: bool, raising: bool) -> void:
	_tactical = tactical
	_raise_gun = raising


# Tactical sprint: the gun stands upright in the firing hand and pumps with each step.
func _tac_pose(_body: Node3D, up: Vector3, forward: Vector3, right: Vector3) -> Array:
	var phase := _stride_phase()
	var pump := sin(phase * 2.0)
	var barrel := (up * 0.93 + forward * (0.32 + pump * 0.06) + right * (0.06 - sin(phase) * 0.05)).normalized()
	var top := (-forward * 0.92 + up * 0.32).normalized()
	var hold := Vector3(0.115, -0.185 + pump * 0.030, 0.300 + cos(phase) * 0.035)
	return _carried_gun(barrel, top, hold, up, forward, right)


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


## How worn the gun in the hands looks, see gun_wear.gd.
func set_worn(much: float) -> void:
	if _rifle:
		_rifle.worn = much


## The parts, the paint and the wear of somebody else's gun, in the letters their game sent.
func set_told_build(kind: String, words: String) -> void:
	if _rifle == null or _told == kind + words:
		return
	_told = kind + words
	_rifle.told_of = kind
	_rifle.told = WeaponBuild.heard(kind, words) if words != "" else {}
	_rifle.worn = WeaponBuild.wear_heard(words)
	if kind == _weapon:
		refresh_weapon()


## Whether the laser of somebody else's gun is on, as their game said.
func set_told_laser(on: bool) -> void:
	if _rifle and _rifle.told_laser != on:
		_rifle.told_laser = on
		_rifle.follow_told_laser()


func laser_on() -> bool:
	return _rifle != null and _rifle.has_laser() and RailSwitch.on


## What is on the side of the gun in the hands, such as "laser", or "none".
func told_side() -> String:
	return String(_rifle.told.get("side", "none")) if _rifle and _rifle.told_of == _weapon else "none"


## Keep the bolt, slide or rocket in step with the ammunition.
## `rounds` is how many are going in, for a gun loaded one at a time.
func set_empty(empty: bool, rounds: int = 0) -> void:
	if _rifle:
		_rifle.rounds = rounds
		_rifle.dry = empty
		_rifle.loaded = not empty


## Which reload it is doing, for somebody whose ammunition is not known here.
func set_reload(dry: bool, rounds: int = 0) -> void:
	if _rifle:
		_rifle.dry = dry
		_rifle.rounds = rounds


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

# Closed round a tool handle, with every finger and the thumb wrapped.
const FIST_FINGERS := {
	"index": [1.22, 1.16, 0.70],
	"middle": [1.27, 1.14, 0.70],
	"ring": [1.30, 1.12, 0.70],
	"pinky": [1.30, 1.10, 0.70],
	"thumb": [0.10, 0.45, 0.55],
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
	if Melee.has(_weapon):
		return false
	if is_pistol() and _holding and _hit_left <= 0.0:
		return true
	return _holding and not _sprinting and _swing_left <= 0.0 and _hit_left <= 0.0 and _clip != "Pistol_Idle_Loop" and _clip != "Pistol_Aim_Neutral" and _clip != "Sword_Idle" and _clip != "Pistol_Shoot"


func _begin_blend() -> void:
	# What came of the clips alone. The rest is put on top again in every pose, and some of it is
	# fading by itself just then.
	_blend_rot = _clip_rot.duplicate()
	_blend_pos = _shown_pos
	_blend = 0.0
	_blend_new = true
	_blend_time = BLEND_TIME


func _first_clip(names: Array) -> String:
	for clip in names:
		var name := String(clip)
		if (_anim and _anim.has_animation(name)) or (_anim2 and _anim2.has_animation(name)):
			return name
	return ""


func _clip_hold(clip: String, fallback: float) -> float:
	var player := _anim2 if (_anim2 and _anim2.has_animation(clip) and not (_anim and _anim.has_animation(clip))) else _anim
	if player and player.has_animation(clip):
		var animation := player.get_animation(clip)
		if animation:
			return maxf(animation.length, 0.2)
	return fallback


func force_clip(clip: String, at: float) -> void:
	if _dst and _posed and not _shown_rot.is_empty():
		_fade_from_here(float(POSTURE_TIME[""]))  # How it was drawn, before the new clip is put on.
	_play_clip(clip, clip.ends_with("_Loop"))
	var player := _anim2 if _use_ual2 else _anim
	if player:
		player.seek(at, true)
	_apply_pose(0.0)


## The outline of the body warms for a moment after a hit. Its own colours and the gun stay.
func flash(power := FLASH_POWER) -> void:
	if _flash_paint == null:
		_flash_paint = ShaderMaterial.new()
		_flash_paint.shader = HIT_RIM
	_flash_left = FLASH_TIME
	_flash_power = power
	_flash_paint.set_shader_parameter("strength", power)
	if not _flash_meshes.is_empty():
		return
	for mesh: MeshInstance3D in _skin_root.find_children("*", "MeshInstance3D", true, false):
		if mesh.visible and mesh.material_overlay == null and mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			mesh.material_overlay = _flash_paint
			_flash_meshes.append(mesh)


var _reload_phase := -1.0
var _turn_equip: RefCounted
var _swap_queued := ""
var _turn_twist := 0.0
var _turn_frame := -1
var _swap_was_raising := false
var _aim_pitch := 0.0
# Used by the local player and replicated avatars, not NPC animation.
var _player_stance := false
var _player_crouch := false
var _move_tech_kind := ""
var _move_tech_weight := 0.0
var _step_yaw := 0.0
var _step_yaw_blend := 0.0
var _step_backwards := false
var _player_pace := 0.0
var _player_grounded := false
var _gait_rate := 0.0
var _feet: FootPlant
var _gun_push := Vector3.ZERO
var _stride := 1.0
var _travel_yaw := 0.0  # The way travelled, on the same side of the body as `_step_yaw`.
var _travel_yaw_blend := 0.0
var _local_move := Vector2.ZERO  # Aim-relative horizontal velocity: x = right, y = forward (m/s).
const SideStep := preload("res://scripts/side_step.gd")
const HIPS_FOLLOW := 0.55
const SIDE_FROM := 0.92  # Radians off straight ahead or back at which a stride starts to become a shuffle,
const SIDE_FULL := 1.25  # and at which it is one.
var _side_step := SideStep.new()
static var HIP_BOB := 0.45  # The clips bounce more than a person does.


func set_move_tech_pose(kind: String, weight: float) -> void:
	if kind == "" or weight <= 0.001:
		_move_tech_kind = ""
		_move_tech_weight = 0.0
		return
	if kind in ["prone", "slide"]:
		# Either is held in full or not at all. The way down and up again is a fade.
		weight = roundf(weight)
	elif kind == "dive":
		weight = 1.0  # It comes in steps, one for each physics tick. The fade is even.
	_move_tech_kind = kind if weight > 0.0 else ""
	_move_tech_weight = clampf(weight, 0.0, 1.0)


func set_player_stance(crouching: bool, stride: Vector3, steer_stride: bool) -> void:
	_player_stance = true
	_player_crouch = crouching
	var up := global_basis.y.normalized()
	var facing := (-global_basis.z).slide(up).normalized()
	var right_axis := global_basis.x.slide(up).normalized()
	var travel := stride.slide(up)
	if travel.length() > 0.08:
		_local_move = Vector2(travel.dot(right_axis), travel.dot(facing))
	else:
		_local_move = Vector2.ZERO
	if not steer_stride:
		_step_yaw = 0.0
		_travel_yaw = 0.0
		_step_backwards = false
		return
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
		_travel_yaw = facing.signed_angle_to(travel, up)
		_step_yaw = clampf(_travel_yaw, deg_to_rad(-55.0), deg_to_rad(55.0))
	elif _player_pace < GAIT_STOP or _sprinting:
		_step_yaw = 0.0
		_travel_yaw = 0.0
		_step_backwards = false


func supports_aim_pose() -> bool:
	return is_pistol() or _has_long_gun_pose()


## Whoever this body belongs to. The local player's is drawn through a frame of its own.
func bearer() -> Node3D:
	var over := get_parent_node_3d()
	return over.get_parent() as Node3D if over is BodyFrame else over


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


## Far off, a pose every other frame looks the same. The time in between is not lost.
var pose_every := 1
## The most poses a second, or 0 for one in every frame. A game that runs slower than this skips none.
var pose_rate := 0.0
var _pose_wait := randf() * 0.03  # Not all of a crowd in the same frame.
var _unposed := 0.0
var _posed := false  # The first pose never waits.


func _process(delta: float) -> void:
	if lifted:
		return
	_unposed += delta
	if _posed and pose_every > 1 and (Engine.get_process_frames() + get_instance_id()) % pose_every != 0:
		return
	if _posed and pose_every <= 1 and pose_rate > 0.0:
		_pose_wait -= delta
		if _pose_wait > 0.0:
			return
		_pose_wait = maxf(_pose_wait + 1.0 / pose_rate, 0.0)
	_posed = true
	delta = _unposed
	_unposed = 0.0
	if _reload_phase >= 0.0:
		var player := bearer()
		if player and player.has_method("shown_reload_phase"):
			_reload_phase = player.shown_reload_phase()
	_tick_flash(delta)
	_blend = minf(_blend + delta / _blend_time, 1.0)
	var sprint_carry := _holding and _sprinting and _hit_left <= 0.0 and not _raise_gun and _reload_phase < 0.0
	# The launcher and the saw are too unwieldy to run with in one hand.
	var upright := _tactical and _weapon not in ["rpg", "chainsaw"]
	_carry_want = 1.0 if (sprint_carry and not upright) else 0.0
	_tac_want = 1.0 if (sprint_carry and upright) else 0.0
	# Firing brings the gun back up quickly; otherwise ease into and out of the sprint poses.
	var rate := delta / (0.10 if _raise_gun else CARRY_TIME)
	_carry = move_toward(_carry, _carry_want, rate)
	_tac = move_toward(_tac, _tac_want, rate)
	_pose_aim_weight = move_toward(_pose_aim_weight, 1.0 if _raise_gun else 0.0, delta / 0.14)
	_kick = maxf(_kick - delta, 0.0)
	_tick_swing(delta)
	_follow_climb_steps()
	_tick_mocap_move_tech()
	if actions:
		actions.tick(delta)
	_tick_turn_equip(delta)
	_watch_posture()
	_apply_pose(delta)
	_ease_phase(delta)
	if _downed:
		_go_limp()
		_ease_from_last(delta)
		_gun_drawn = false
		return
	var mocap_tech := _is_mocap_move_tech()
	_step_yaw_blend = lerpf(_step_yaw_blend, _step_yaw, 1.0 - exp(-17.0 * delta))
	_travel_yaw_blend = lerpf(_travel_yaw_blend, _travel_yaw, 1.0 - exp(-17.0 * delta))
	if _dst and not mocap_tech and absf(_step_yaw_blend) > 0.001 and _hit_left <= 0.0:
		var rig_up := (_dst.global_basis.orthonormalized().inverse() * global_basis.y).normalized()
		# The hips go part of the way with the legs, and the back turns the chest to face ahead again.
		var hips := _step_yaw_blend * HIPS_FOLLOW * (1.0 - _side_step.weight) if _player_stance else 0.0
		_rotate_bone_global(_dst.find_bone("pelvis"), Quaternion(rig_up, hips))
		for name in ["spine_01", "spine_02", "spine_03"]:
			_rotate_bone_global(_dst.find_bone(name), Quaternion(rig_up, -hips / 3.0))
		for name in ["thigh_l", "thigh_r"]:
			var bone := _dst.find_bone(name)
			if bone >= 0:
				_rotate_bone_global(bone, Quaternion(rig_up, _step_yaw_blend - hips))
	_ease_posture(delta)
	_shape_flight(delta)
	_step_sideways(delta)
	_plant_feet(delta)
	if _player_stance and _player_grounded and _land_left > 0.0 and _hit_left <= 0.0:
		_apply_landing_compression()
	_apply_limp(delta)
	if _using_range_mesh or _has_skin_mesh:
		_fit_range_neck()
	if actions:
		actions.apply_hit()
	if _rifle and _rifle.visible:
		_rifle.animate(delta, _reload_phase if _hit_left <= 0.0 else -1.0, _saw_running)
	if is_pistol() and _rifle and _rifle.visible:
		if not mocap_tech:
			_stand_armed_sprint(0.48, 0.64)
		_pistol_hand_attach()
	elif _has_long_gun_pose() and _rifle and _rifle.visible:
		if not mocap_tech:
			_stand_armed_sprint(0.30, 0.45)
		_pose_long_gun(delta)
	elif Melee.has(_weapon) and _rifle and _rifle.visible:
		if not mocap_tech:
			_stand_armed_sprint(0.30, 0.45)
		_pose_melee()
	_apply_sprint_lean(delta)
	if actions:
		actions.apply_action()
	if _hold_kind == "":
		_carry_head(delta)
	_apply_move_tech_pose()
	_apply_turn_in_place()
	_apply_foot_ik(delta)
	if _hold_kind != "":
		Climb.hold(self, _hold_kind, _hold_phase, _hold_top)
		_carry_head(delta)
		_hold_kind = ""
	_pose_kick(delta)
	if burden.is_valid():
		burden.call(self)
	_ease_from_last(delta)
	_last_asides = _asides.duplicate()
	_last_ways = _ways.duplicate()
	_steady_joints(delta)
	_gun_drawn = _rifle != null and _rifle.visible and _rifle.is_inside_tree()
	_sample_foot_contacts(delta)
	_update_gait(delta)


# --- Posture --------------------------------------------------------------------------
# The clips stand in a wide fighting stance with raised shoulders and closed fists. These
# steps settle that into an ordinary, balanced one before the weapon and vehicle poses.
static var STAND_TIME := 0.24
const SHOULDER_DROP := 0.085  # radians
const FOOT_OUT := {false: 0.118, true: 0.158}  # From the middle, empty-handed and armed.
const FOOT_STAGGER := {false: 0.045, true: 0.120}
const TOE_OUT := 0.16
const STAND_UPRIGHT := 0.07
const RUN_UPRIGHT := 0.24
const JOG_STRIDE := 0.70  # The clip bounds along at a run; this much of its stride is a jog.
const AIM_BEND := 0.18  # How much of the aim pitch the upper back takes on.
const RELAXED_FINGERS := {
	"thumb": [0.0, 0.10, 0.10],
	"index": [0.14, 0.20, 0.14],
	"middle": [0.19, 0.25, 0.16],
	"ring": [0.24, 0.30, 0.18],
	"pinky": [0.27, 0.33, 0.20],
}
var _stand := 0.0  # 0 = the clip's own legs, 1 = the settled stance
var _loose := 0.0  # 0 = the clip's own arms, 1 = hanging at the sides
var _run := 0.0
var _jog := 0.0
var _low := 0.0
const CROUCH_BACK := [0.40, 0.38, 0.40]  # How far each part of the back leans in a crouch, from the hips up.


func _ease_posture(delta: float) -> void:
	if _dst == null:
		return
	var free := _hit_left <= 0.0 and _swing_left <= 0.0 and not _is_mocap_move_tech()
	var standing := free and _clip in ["Idle_Loop", "Pistol_Idle_Loop", "Pistol_Aim_Neutral"]
	var empty := free and not _holding and _weapon.is_empty()
	_stand = move_toward(_stand, 1.0 if standing else 0.0, delta / STAND_TIME)
	_loose = move_toward(_loose, 1.0 if standing and empty else 0.0, delta / STAND_TIME)
	_run = move_toward(_run, 1.0 if empty and _clip == "Sprint_Loop" else 0.0, delta / STAND_TIME)
	_low = move_toward(_low, 1.0 if _clip.begins_with("Crouch") else 0.0, delta / CROUCH_TIME)
	_jog = move_toward(_jog, 1.0 if _clip == "Jog_Fwd_Loop" else 0.0, delta / BLEND_TIME)
	if not free or not (_clip.ends_with("Idle_Loop") or _clip == "Pistol_Aim_Neutral" or GAIT_SPEED.has(_clip)):
		return
	var rig := _dst.global_basis.orthonormalized().inverse()
	var body := global_basis.orthonormalized()
	var ahead := (rig * -body.z).normalized()
	var side := (rig * body.x).normalized()
	if _run > 0.0:
		# Drive forward from the hips, but carry the chest and the eyes up.
		for bone: String in ["spine_01", "spine_02", "spine_03"]:
			_rotate_bone_global(_dst.find_bone(bone), Quaternion(side, RUN_UPRIGHT * _run / 3.0))
		_rotate_bone_global(_dst.find_bone("neck_01"), Quaternion(side, -RUN_UPRIGHT * _run * 0.6))
	if _jog > 0.0:
		_shorten_jog(_jog)
	if _stand > 0.0:
		_rotate_bone_global(_dst.find_bone("spine_01"), Quaternion(side, STAND_UPRIGHT * _stand))
		_rotate_bone_global(_dst.find_bone("neck_01"), Quaternion(side, -STAND_UPRIGHT * _stand * 0.7))
		_settle_legs(smoothstep(0.0, 1.0, _stand))
	var aim := _pose_aim_weight * clampf(_aim_pitch, -0.7, 0.7) * AIM_BEND if supports_aim_pose() else 0.0
	if absf(aim) > 0.001:
		# Lean the upper back a little with the sights. The neck then straightens back
		# over the shoulders, so aiming down no longer cranes the head forward toward
		# the gun, and the head tips with the sights from there.
		for bone: String in ["spine_01", "spine_02", "spine_03"]:
			_rotate_bone_global(_dst.find_bone(bone), Quaternion(side, aim / 3.0))
		_rotate_bone_global(_dst.find_bone("neck_01"), Quaternion(side, -aim))
		_rotate_bone_global(_dst.find_bone("Head"), Quaternion(side, aim * 0.5))
	for bone: String in ["clavicle_l", "clavicle_r"]:
		# The crouching clips carry the shoulders hunched together.
		var i := _dst.find_bone(bone)
		_dst.set_bone_pose_rotation(i, _dst.get_bone_pose_rotation(i).slerp(_dst.get_bone_rest(i).basis.get_rotation_quaternion(), 0.85 * _low))
	_rotate_bone_global(_dst.find_bone("clavicle_l"), Quaternion(ahead, -SHOULDER_DROP))
	_rotate_bone_global(_dst.find_bone("clavicle_r"), Quaternion(ahead, SHOULDER_DROP))
	if _loose > 0.0:
		_hang_arms(smoothstep(0.0, 1.0, _loose))
	if _low > 0.0:
		_raise_chest(side, smoothstep(0.0, 1.0, _low))
	if empty:
		for hand: String in ["l", "r"]:
			_pose_pistol_fingers(hand, RELAXED_FINGERS, 0.85)


# Off the ground the one jumping pose becomes three: long legs on the way up, knees tucked at the
# top, and the feet reaching down for the landing.
const RISES := 3.4  # Meters a second at which the legs are all the way there.
const FALLS := 4.5
var _aloft := 0.0
var _climb_rate := 0.0
var _was_at := Vector3.ZERO


func _shape_flight(delta: float) -> void:
	var up := global_basis.y.normalized()
	var moved := (global_position - _was_at).dot(up)
	_was_at = global_position
	_aloft = move_toward(_aloft, 1.0 if _clip == "Jump_Loop" and _player_stance else 0.0, delta / 0.14)
	if _aloft <= 0.0 or delta <= 0.0:
		_climb_rate = 0.0
		return
	if absf(moved) < 1.0:  # More is a new place, not a fall.
		_climb_rate = lerpf(_climb_rate, moved / delta, 1.0 - exp(-delta / 0.05))
	var rises := smoothstep(0.4, RISES, _climb_rate) * _aloft
	var falls := smoothstep(0.4, FALLS, -_climb_rate) * _aloft
	var side := (_dst.global_basis.orthonormalized().inverse() * global_basis.x).normalized()
	for leg: String in ["l", "r"]:
		var lead := 1.0 if leg == "l" else -1.0
		for part: String in ["thigh_", "calf_", "foot_"]:
			var bone := _dst.find_bone(part + leg)
			_dst.set_bone_pose_rotation(bone, _dst.get_bone_pose_rotation(bone).slerp(_dst.get_bone_rest(bone).basis.get_rotation_quaternion(), 0.80 * maxf(rises, falls)))
		_rotate_bone_global(_dst.find_bone("thigh_" + leg), Quaternion(side, rises * (-0.16 + 0.20 * lead) + falls * (0.34 + 0.12 * lead)))
		_rotate_bone_global(_dst.find_bone("calf_" + leg), Quaternion(side, -rises * 0.14 - falls * 0.52))
		_rotate_bone_global(_dst.find_bone("foot_" + leg), Quaternion(side, -rises * 0.55 + falls * 0.10))
	for part: String in ["spine_01", "spine_02"]:
		_rotate_bone_global(_dst.find_bone(part), Quaternion(side, rises * 0.05 - falls * 0.07))


## The way from one joint to the next, as radians forward and to the right of straight up.
func _lean_of(from: String, to: String) -> Vector2:
	var way := global_basis.orthonormalized().inverse() * (_bone_pos(to) - _bone_pos(from))
	return Vector2(atan2(-way.z, way.y), atan2(way.x, way.y))


func _twist_bone(from: String, to: String, angle: float) -> void:
	var bone := _dst.find_bone(from)
	var here := _dst.get_bone_global_pose(bone)
	var axis := _dst.get_bone_global_pose(_dst.find_bone(to)).origin - here.origin if to != "" else here.basis * (_dst.get_bone_global_rest(bone).basis.inverse() * Vector3.UP)
	_rotate_bone_global(bone, Quaternion(axis.normalized(), angle))


# Bend at the hips with a long back. The clips round the shoulders until the neck lies level.
func _raise_chest(side: Vector3, weight: float) -> void:
	for i in 3:
		var from: String = ["spine_01", "spine_02", "spine_03"][i]
		var over := _lean_of(from, ["spine_02", "spine_03", "neck_01"][i]).x - float(CROUCH_BACK[i])
		_rotate_bone_global(_dst.find_bone(from), Quaternion(side, over * weight))


# The last word on the neck. It follows the back part of the way and stays within what a neck
# does, and the face looks where the player looks instead of wherever the back has pointed it.
const NECK_FOLLOWS := 0.45  # Of the lean of the chest.
const NECK_AHEAD := Vector2(0.10, 0.34)  # Radians forward of that, least and most.
const NECK_ASIDE := 0.14
const FACE_ASIDE := 0.10  # How far the head tips towards a shoulder.
const SIGHT_RISE := 0.09  # How far the gun comes up to the eye, and in from the shoulder.
const SIGHT_IN := 0.06
const STOCK_BACK := 0.075  # Into the hollow beside the collarbone, once it is in from the shoulder.
const CHEEK_ASIDE := 0.34
const CHEEK_TIP := 0.16
var _carried := 0.0


func _neck_wanted() -> Vector2:
	var lean := _lean_of("neck_01", "Head")
	var middle := _lean_of("spine_01", "spine_03").x * NECK_FOLLOWS
	return Vector2(clampf(lean.x, middle + NECK_AHEAD.x, middle + NECK_AHEAD.y), clampf(lean.y, -NECK_ASIDE, NECK_ASIDE))


## The right eye, with the neck leaning that far and the face to the front.
func _eye_at(lean: Vector2) -> Vector3:
	var neck := _bone_pos("neck_01")
	var way := Vector3(tan(lean.y), 1.0, -tan(lean.x)).normalized() * neck.distance_to(_bone_pos("Head"))
	return neck + global_basis.orthonormalized() * (way + Vector3(0.032, 0.075, -0.09))


## The rear sight, in the gun's own space.
func _rear_sight() -> Vector3:
	return _on_gun(WeaponSights.gun(_weapon)["rear"])


func _carry_head(delta: float) -> void:
	if _dst == null or not _player_stance:
		return
	var held := 1.0 if _hit_left <= 0.0 and _move_tech_weight <= 0.001 and not (actions and actions.is_hit()) else 0.0
	if actions and actions.weight > 0.0:
		held *= 0.35  # Mostly the recording's own, but not craned down onto the gun.
	_carried = move_toward(_carried, held, delta / 0.16)
	if _carried <= 0.0:
		return
	var weight := smoothstep(0.0, 1.0, _carried)
	var body := global_basis.orthonormalized()
	var rig := _dst.global_basis.orthonormalized().inverse() * body
	var want := _neck_wanted()
	var tip := 0.0
	var aim := smoothstep(0.0, 1.0, _pose_aim_weight) * (1.0 - WeaponHandling.reload_weight(_reload_phase, _rifle.reload_seconds() if _rifle else 2.0)) * (1.0 - _carry) * (1.0 - _tac)
	if aim > 0.0 and _has_long_gun_pose() and WeaponSights.has(_weapon) and _rifle.visible:
		# Cheek down on the stock.
		var off := body.inverse() * (_rifle.global_transform * _rear_sight() - _eye_at(want))
		want += Vector2(clampf(-off.y * 2.0, 0.0, 0.20), clampf(off.x / 0.17, 0.0, CHEEK_ASIDE)) * aim
		tip = -CHEEK_TIP * aim
	var neck := _dst.find_bone("neck_01")
	var head := _dst.find_bone("Head")
	var now := (_dst.get_bone_global_pose(head).origin - _dst.get_bone_global_pose(neck).origin).normalized()
	var then := (rig * Vector3(tan(want.y), 1.0, -tan(want.x))).normalized()
	_rotate_bone_global(neck, Quaternion.IDENTITY.slerp(Quaternion(now, then), weight))
	# The rest pose faces +Z in the rig.
	var turned := rig.inverse() * _dst.get_bone_global_pose(head).basis.orthonormalized() * _dst.get_bone_global_rest(head).basis.orthonormalized().inverse() * Basis(Vector3.UP, PI)
	var angles := turned.get_euler(EULER_ORDER_YXZ)
	var gaze := clampf(_aim_pitch * 0.85, -0.75, 0.75)
	var facing := Basis.from_euler(Vector3(clampf(angles.x, gaze - 0.10, gaze + 0.06), angles.y, clampf(angles.z, -FACE_ASIDE, FACE_ASIDE) + tip), EULER_ORDER_YXZ)
	var turn := (rig * facing * turned.inverse() * rig.inverse()).get_rotation_quaternion()
	_rotate_bone_global(head, Quaternion.IDENTITY.slerp(turn, weight))


# Bring the feet under the hips, lift the pelvis to suit, and keep both soles flat.
func _settle_legs(weight: float) -> void:
	var armed := _holding or not _weapon.is_empty()
	var up := global_basis.y.normalized()
	var feet := {}
	for leg: String in ["l", "r"]:
		var spot := to_local(_bone_pos("foot_" + leg))
		var left := leg == "l"
		var goal := Vector3(-FOOT_OUT[armed] if left else FOOT_OUT[armed], spot.y, -FOOT_STAGGER[armed] if left else FOOT_STAGGER[armed])
		feet[leg] = to_global(spot.lerp(goal, weight))
	var lift := (0.018 if armed else 0.034) * weight
	_lift_pelvis(lift)
	for leg: String in ["l", "r"]:
		var ankle := _dst.find_bone("foot_" + leg)
		var thigh := _dst.find_bone("thigh_" + leg)
		var turn := TOE_OUT if leg == "l" else -TOE_OUT
		var knee := _bone_pos("thigh_" + leg).lerp(feet[leg], 0.5) - global_basis.z.normalized().rotated(up, turn) * 0.4
		var sole := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
		# From the way the knee faces now, or stopping mid-stride would flick it round.
		var hip := _bone_pos("thigh_" + leg)
		var bent := (_bone_pos("calf_" + leg) - hip).slide((_bone_pos("foot_" + leg) - hip).normalized())
		bent += (knee - hip) * 0.02
		knee = hip + bent.normalized().slerp((knee - hip).normalized(), weight) * 0.4
		_reach_limb(thigh, _dst.find_bone("calf_" + leg), ankle, feet[leg], knee)
		var rig_up := (_dst.global_basis.orthonormalized().inverse() * up).normalized()
		var flat := Quaternion(rig_up, turn) * _global_rest(_dst, ankle).basis.get_rotation_quaternion()
		var now := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
		_rotate_bone_global(ankle, sole.slerp(flat, weight) * now.inverse())


func _lift_pelvis(height: float) -> void:
	var pelvis := _dst.find_bone("pelvis")
	var parent := _dst.get_bone_parent(pelvis)
	var rise := _dst.global_basis.inverse() * (global_basis.y.normalized() * height)
	if parent >= 0:
		rise = _dst.get_bone_global_pose(parent).basis.inverse() * rise
	_dst.set_bone_pose_position(pelvis, _dst.get_bone_pose_position(pelvis) + rise)


# Swing the thighs through less of an arc, then settle the hips so the lower sole meets the
# ground where it did, and leaves it by less between steps.
func _shorten_jog(weight: float) -> void:
	var before := _sole_height()
	for bone: String in ["thigh_l", "thigh_r"]:
		var thigh := _dst.find_bone(bone)
		var now := _dst.get_bone_global_pose(thigh).basis.get_rotation_quaternion()
		var still := _global_rest(_dst, thigh).basis.get_rotation_quaternion()
		_rotate_bone_global(thigh, now.slerp(still, (1.0 - JOG_STRIDE) * weight) * now.inverse())
	_lift_pelvis(lerpf(before, minf(before, 0.0) + maxf(before, 0.0) * 0.45, weight) - _sole_height())


# How far the lower foot is off the ground the body stands on.
func _sole_height() -> float:
	var lowest := INF
	for bone: String in ["foot_l", "foot_r", "ball_l", "ball_r"]:
		lowest = minf(lowest, to_local(_bone_pos(bone)).y - _global_rest(_dst, _dst.find_bone(bone)).origin.y)
	return lowest


func _hang_arms(weight: float) -> void:
	var body := global_basis.orthonormalized()
	for arm: String in ["l", "r"]:
		var out := -body.x if arm == "l" else body.x
		var shoulder := _bone_pos("upperarm_" + arm)
		var reach := shoulder.distance_to(_bone_pos("lowerarm_" + arm)) + _bone_pos("lowerarm_" + arm).distance_to(_bone_pos("hand_" + arm))
		var hand := shoulder + (out * (0.17 if female else 0.15) - body.y - body.z * 0.14).normalized() * reach * 0.975
		_reach_arm("upperarm_" + arm, "lowerarm_" + arm, "hand_" + arm, _bone_pos("hand_" + arm).lerp(hand, weight), shoulder + out * 0.16 + body.z * 0.35 - body.y * 0.25)
		# Palms to the thighs, thumbs forward and a touch inward.
		var down := (-body.y - body.z * 0.16 - out * 0.06).normalized()
		var thumb := (-body.z - out * 0.30).slide(down).normalized()
		_set_wrist_basis("hand_" + arm, Basis(down.cross(thumb), down, thumb), weight)


func _tick_flash(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	_flash_paint.set_shader_parameter("strength", _flash_power * _flash_left / FLASH_TIME)
	if _flash_left <= 0.0:
		for mesh in _flash_meshes:
			if is_instance_valid(mesh):
				mesh.material_overlay = null
		_flash_meshes.clear()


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
	# The gallery people were modelled with a shorter neck and need less.
	var share := 1.0 if _using_range_mesh else 0.5
	_offset_range_joint(neck, (down * 0.010 + back * 0.017) * share)
	_offset_range_joint(head, (down * 0.032 + back * 0.024) * share)


func _offset_range_joint(bone: int, offset: Vector3) -> void:
	var parent := _dst.get_bone_parent(bone)
	if parent >= 0:
		var pose := _dst.get_bone_global_pose(parent)
		_dst.set_bone_pose_position(bone, _dst.get_bone_rest(bone).origin + pose.basis.inverse() * offset)

func _play_clip(clip: String, loop: bool = true) -> void:
	if _anim == null:
		return
	var use2 := false
	if not _anim.has_animation(clip):
		if _anim2 and _anim2.has_animation(clip):
			use2 = true
		else:
			clip = "Idle_Loop"
			loop = true
	if clip != _clip or use2 != _use_ual2:
		_begin_blend()
		if _player_stance and _clip == "Jump_Loop" and _land_left > 0.0:
			_blend_time = 0.095
		elif _player_stance and GAIT_SPEED.has(_clip) and clip.ends_with("Idle_Loop"):
			_blend_time = SETTLE_TIME
		if _player_stance and clip.begins_with("Crouch") != _clip.begins_with("Crouch"):
			_blend_time = CROUCH_TIME
	var phase := -1.0
	if not use2 and not _use_ual2 and _player_stance and GAIT_SPEED.has(_clip) and GAIT_SPEED.has(clip):
		phase = _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01)
	_clip = clip
	_use_ual2 = use2
	var player := _anim2 if use2 else _anim
	var animation := player.get_animation(clip)
	if animation:
		animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	if _player_stance and not GAIT_SPEED.has(clip):
		player.speed_scale = 1.0
	player.play(clip)
	if phase >= 0.0 and animation:
		player.seek(phase * animation.length, true)


func _rotate_bone_global(bone: int, q: Quaternion) -> void:
	var cur := _dst.get_bone_global_pose(bone).basis.orthonormalized().get_rotation_quaternion()
	var want := (q * cur).normalized()
	var parent := _dst.get_bone_parent(bone)
	var local := want
	if parent >= 0:
		local = (_dst.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion().inverse() * want).normalized()
	_dst.set_bone_pose_rotation(bone, local)



const MoveTech := preload("res://scripts/anim_move_tech.gd")
var _move_tech_phase := 0.5
var _climb_steps: Array[Vector2] = []
var _move_tech_poser: RefCounted


## Optional progress through a vault or mantle, 0 at take-off to 1 at landing.
func set_move_tech_phase(value: float) -> void:
	_move_tech_phase = clampf(value, 0.0, 1.0)
	_climb_steps.clear()


## How far a climb is and how much it shows, once for each physics step. Every frame drawn
## between two steps gets its own share, or the climb would jerk on a fast screen.
func step_climb(progress: float, weight: float) -> void:
	var before: Vector2 = _climb_steps[1] if _climb_steps.size() == 2 and progress >= (_climb_steps[1] as Vector2).x else Vector2(progress, 0.0)
	_climb_steps = [before, Vector2(progress, weight)]


func _follow_climb_steps() -> void:
	if _climb_steps.is_empty():
		return
	if _move_tech_kind not in ["vault", "mantle"]:
		_climb_steps.clear()
		return
	var now := (_climb_steps[0] as Vector2).lerp(_climb_steps[1], Engine.get_physics_interpolation_fraction())
	_move_tech_phase = clampf(now.x, 0.0, 1.0)
	_move_tech_weight = clampf(now.y, 0.002, 1.0)


## Fit the climb that is being shown to a real ledge. Called once the body has been posed.
func warp_climb(ledge: Dictionary, progress: float) -> void:
	if _dst == null or _move_tech_kind not in ["vault", "mantle"] or _hit_left > 0.0 or _downed:
		return
	if _move_tech_poser == null:
		_move_tech_poser = MoveTech.new(self)
	_move_tech_poser.warp(ledge, progress)
	# The ledge has moved the knees and elbows since they were steadied. They go on from the last frame.
	if _last_asides.is_empty():
		return
	_asides = _last_asides.duplicate()
	_ways = _last_ways.duplicate()
	_steady_joints(get_process_delta_time())


func _is_mocap_move_tech() -> bool:
	# Only a mantle. The UAL2 slide clip drops the pelvis onto the floor, and its climb is far too
	# slow and deep a fold for going over a wall in one stride.
	return _src2 != null and _anim2 != null and _move_tech_weight > 0.001 and _move_tech_kind == "mantle" and _hit_left <= 0.0 and not _downed


func _tick_mocap_move_tech() -> void:
	if not _is_mocap_move_tech():
		if _climb_clip:
			_climb_clip = false
			_anim2.speed_scale = 1.0
		return
	if not _anim2.has_animation("ClimbUp_1m"):
		return
	_climb_clip = true
	var climb := _anim2.get_animation("ClimbUp_1m")
	climb.loop_mode = Animation.LOOP_NONE
	if _anim2.assigned_animation != "ClimbUp_1m":
		_anim2.play("ClimbUp_1m")
	_anim2.speed_scale = 0.0
	_anim2.seek(lerpf(0.02, 0.98, clampf(_move_tech_phase, 0.0, 1.0)) * climb.length, true)


func _apply_move_tech_pose() -> void:
	if _move_tech_weight <= 0.001 or _dst == null:
		return
	if _is_mocap_move_tech():
		return
	if _move_tech_kind in ["slide", "dive", "prone", "vault", "mantle"] and _hit_left <= 0.0 and not _downed:
		if _move_tech_poser == null:
			_move_tech_poser = MoveTech.new(self)
		var hand := _bone_xf_world("hand_r")
		_move_tech_poser.apply(_move_tech_kind, _move_tech_weight, _move_tech_phase)
		if Melee.has(_weapon):
			_keep_in_hand(hand)
		return
	var w := _move_tech_weight
	var up := global_basis.y.normalized()
	var side := global_basis.x.normalized()
	var rig_side := (_dst.global_basis.orthonormalized().inverse() * side).normalized()
	var rig_up := (_dst.global_basis.orthonormalized().inverse() * up).normalized()
	match _move_tech_kind:
		"slide":
			rotation.x = lerpf(rotation.x, -0.38 * w, 0.55)
			_turn_tech_bone("spine_01", Quaternion(rig_side, -0.18 * w))
			_turn_tech_bone("thigh_l", Quaternion(rig_side, 0.42 * w))
			_turn_tech_bone("thigh_r", Quaternion(rig_side, 0.18 * w))
		"dive", "prone":
			rotation.x = lerpf(rotation.x, 1.05 * w, 0.62)
			_turn_tech_bone("spine_02", Quaternion(rig_side, 0.22 * w))
			_turn_tech_bone("upperarm_l", Quaternion(rig_up, -0.35 * w))
			_turn_tech_bone("upperarm_r", Quaternion(rig_up, 0.35 * w))
		"vault", "mantle":
			rotation.x = lerpf(rotation.x, -0.16 * w, 0.45)  # Into the wall.
			_turn_tech_bone("upperarm_l", Quaternion(rig_side, -0.85 * w))
			_turn_tech_bone("upperarm_r", Quaternion(rig_side, -0.85 * w))
			_turn_tech_bone("spine_01", Quaternion(rig_side, 0.12 * w))
		_:
			pass


# --- From one posture to the next -------------------------------------------------------
# Lying down, climbing, falling and getting up each have a pose of their own. Whenever one takes
# over from another, the body is led there from exactly how it was last drawn, gun and all.
const POSTURE_TIME := {"belly": 0.40, "climb": 0.11, "hold": 0.20, "hang": 0.20, "slide": 0.20, "down": 0.34, "getup": 0.34, "air": 0.14, "ride": 0.30, "": 0.24}
const NEAR_STRETCH := 0.88  # Of a limb's length.
const LAND_FADE := 0.12  # The legs meet the ground sooner than that.
const DIVE_TIME := 0.20
static var SWAP_FADE := 0.18  # The upper body, from one weapon to the next.
const RISE_TIME := 0.34  # Off the belly and back onto the feet.
var _posture := ""
var _fade := 1.0
var _fade_time := 0.2
var _fade_upper := false
var _fade_pistol := false  # Both hands were on a pistol, and stay on it.
var _fade_rot: Array[Quaternion] = []
var _fade_hips := Vector3.ZERO
var _fade_new := false  # Not yet turned into how far each is from the new pose.
const LIMBS := [["thigh_l", "calf_l", "foot_l"], ["thigh_r", "calf_r", "foot_r"], ["upperarm_l", "lowerarm_l", "hand_l"], ["upperarm_r", "lowerarm_r", "hand_r"]]
var _fade_limbs: Array = [[], [], [], []]  # Where each knee or elbow and foot or hand was.
var _gun_drawn := false  # In the hands in the last frame, so this one starts from there.
var _fade_gun := Transform3D.IDENTITY
var _fade_hands: Array[Transform3D] = []  # Left and right, in the gun's space.


const Climb := preload("res://scripts/anim_climb.gd")
var _hold_kind := ""
var _hold_phase := 0.0
var _hold_top := Climb.NO_TOP


## Hands and feet on a ladder, a rope or a zipline (anim_climb.gd) in the next pose. Whoever is
## held says so again every frame.
func hold_on(kind: String, phase: float, top := Climb.NO_TOP) -> void:
	_hold_kind = kind
	_hold_phase = phase
	_hold_top = top


func _posture_now() -> String:
	if _downed:
		return "down"
	if _getup_left > 0.0:
		return "getup"
	if _move_tech_weight > 0.001:
		match _move_tech_kind:
			"dive", "prone":
				return "belly"
			"vault", "mantle":
				return "climb"
			"slide":
				return "slide"
	if _hold_kind != "":
		return "hang" if _clip == "Jump_Loop" else "hold"
	if _player_stance and _clip == "Jump_Loop":
		return "air"
	return "ride" if _clip == "Driving_Loop" else ""


func _watch_posture() -> void:
	var now := _posture_now()
	if now == _posture or _dst == null:
		return
	var time := float(POSTURE_TIME[now])
	if _posture == "belly" and now == "":
		time = RISE_TIME
	elif _posture == "air" and now == "":
		time = LAND_FADE
	elif _move_tech_kind == "dive":
		time = DIVE_TIME
	_posture = now
	_fade_from_here(time)


func _fade_from_here(time: float, upper := false) -> void:
	if _fade < 1.0:
		upper = upper and _fade_upper
	if _fade_new:
		# A second change before the next frame. What was last drawn is already held.
		_fade_time = maxf(_fade_time, time)
		_fade_upper = upper
		return
	_fade_time = time
	_fade_upper = upper
	_fade = 0.0
	_fade_new = true
	_fade_rot.resize(_dst.get_bone_count())
	for i in _fade_rot.size():
		_fade_rot[i] = _dst.get_bone_pose_rotation(i)
	_fade_hips = _dst.get_bone_pose_position(_dst.find_bone("pelvis"))
	for i in LIMBS.size():
		_fade_limbs[i] = [_bend_of(i), to_local(_bone_pos(LIMBS[i][2])), _end_turn(i)]
	_fade_pistol = _gun_drawn and is_pistol()
	_fade_hands.clear()
	if _gun_drawn and _carries_long_gun():
		_fade_gun = _rifle.transform
		_fade_hands = _hands_on_gun()


## Which way a limb goes and which way its knee or elbow points off that, seen from the body.
func _bend_of(limb: int) -> Array:
	var start := _bone_pos(LIMBS[limb][0])
	var way := (_bone_pos(LIMBS[limb][2]) - start).normalized()
	var out := (_bone_pos(LIMBS[limb][1]) - start).slide(way)
	if limb < 2:
		# A straight leg hardly shows it. The kneecap does.
		var thigh := _dst.find_bone(LIMBS[limb][0])
		out += (_dst.global_basis * (_dst.get_bone_global_pose(thigh).basis * (_dst.get_bone_global_rest(thigh).basis.inverse() * Vector3.BACK))).slide(way) * 0.05
	var home := global_basis.orthonormalized().inverse()
	return [home * way, home * out.normalized()]


## A limb that comes to full stretch on its way snaps straight. This keeps it short of that.
func _within_reach(limb: int, span: Vector3, share: float) -> Vector3:
	var long := _bone_pos(LIMBS[limb][0]).distance_to(_bone_pos(LIMBS[limb][1])) + _bone_pos(LIMBS[limb][1]).distance_to(_bone_pos(LIMBS[limb][2]))
	var far := span.length() / maxf(long, 0.01)
	if far <= NEAR_STRETCH:
		return span
	var rest := 1.0 - NEAR_STRETCH
	return span * lerpf(1.0, (1.0 - rest * exp((NEAR_STRETCH - far) / rest)) / far, share)


## Between two such bends, for a limb that goes `way` by now. The knee or the elbow is taken round
## the limb. Led straight across it would pass through the middle, and flip.
func _bend_between(from: Array, to: Array, w: float, way: Vector3) -> Vector3:
	var home := global_basis.orthonormalized()
	var sides: Array[Vector3] = []
	for bend: Array in [from, to]:
		var along: Vector3 = home * (bend[0] as Vector3)
		var out: Vector3 = home * (bend[1] as Vector3)
		if along.dot(way) > -0.99 and along != Vector3.ZERO:
			out = Quaternion(along.normalized(), way) * out
		sides.append(out.slide(way).normalized())
	var angle := sides[0].signed_angle_to(sides[1], way) if sides[0] != Vector3.ZERO and sides[1] != Vector3.ZERO else 0.0
	return sides[0].rotated(way, angle * w) if sides[0] != Vector3.ZERO else sides[1]


## How a foot or a hand is turned, seen from the body.
func _end_turn(limb: int) -> Quaternion:
	return _dst.get_bone_global_pose(_dst.find_bone(LIMBS[limb][2])).basis.get_rotation_quaternion()


func _carries_long_gun() -> bool:
	return _rifle != null and _rifle.visible and _rifle.get_parent() == self and _has_long_gun_pose()


func _hands_on_gun() -> Array[Transform3D]:
	var inverse := _rifle.global_transform.affine_inverse()
	return [inverse * _bone_xf_world("hand_l"), inverse * _bone_xf_world("hand_r")]


func _ease_from_last(delta: float) -> void:
	if _fade >= 1.0 or _dst == null:
		return
	_fade = minf(_fade + delta / _fade_time, 1.0)
	var w := smoothstep(0.0, 1.0, _fade)
	var armed := _carries_long_gun()
	var hand := _bone_xf_world("hand_r")
	var hands: Array[Transform3D] = []
	if armed:
		hands = _hands_on_gun()
	var limbs := []
	for limb: Array in LIMBS:
		limbs.append([_bend_of(limbs.size()), to_local(_bone_pos(limb[2])), _end_turn(limbs.size())])
	# As in _apply_pose, the new pose moves on underneath while the difference fades.
	var pelvis := _dst.find_bone("pelvis")
	if _fade_new:
		_fade_new = false
		for i in _fade_rot.size():
			_fade_rot[i] = (_fade_rot[i].normalized() * _dst.get_bone_pose_rotation(i).normalized().inverse()).normalized()
		_fade_hips -= _dst.get_bone_pose_position(pelvis)
		for i in LIMBS.size():
			_fade_limbs[i][1] -= limbs[i][1]
			_fade_limbs[i][2] = ((_fade_limbs[i][2] as Quaternion) * (limbs[i][2] as Quaternion).inverse()).normalized()
	for i in _fade_rot.size():
		if not _fade_upper or not _is_leg(i):
			_dst.set_bone_pose_rotation(i, Quaternion.IDENTITY.slerp(_fade_rot[i], 1.0 - w) * _dst.get_bone_pose_rotation(i).normalized())
	if not _fade_upper:
		_dst.set_bone_pose_position(pelvis, _dst.get_bone_pose_position(pelvis) + _fade_hips * (1.0 - w))
	if is_pistol() and _l_ik and not _fade_pistol:
		_l_ik.influence *= w
	# Feet and hands go straight to their new places. Turned joint by joint they would swing wide.
	for i in range(2 if _fade_upper else 0, LIMBS.size()):
		var end := to_global(limbs[i][1] + (_fade_limbs[i][1] as Vector3) * (1.0 - w))
		var start := _bone_pos(LIMBS[i][0])
		end = start + _within_reach(i, end - start, 4.0 * w * (1.0 - w))
		_ease_limb(i, end, start + (end - start) * 0.5 + _bend_between(_fade_limbs[i][0], limbs[i][0], w, (end - start).normalized()) * 0.4, true)
		var turned_to := Quaternion.IDENTITY.slerp(_fade_limbs[i][2], 1.0 - w) * (limbs[i][2] as Quaternion)
		_rotate_bone_global(_dst.find_bone(LIMBS[i][2]), turned_to * _end_turn(i).inverse())
	if not armed:
		_keep_in_hand(hand)
		return
	if _fade_hands.is_empty() and (_fade_upper or _posture == "getup"):
		# A new gun, or one picked back up. It comes with the hand, already pointing its own way.
		_rifle.global_position += _bone_pos("hand_r") - _rifle.global_transform * hands[1].origin
		_ease_limb(2, _bone_pos("hand_l").lerp(_rifle.global_transform * hands[0].origin, w), _bone_pos("lowerarm_l"))
		return
	if _fade_hands.is_empty():
		# It was put away. It comes back in the hand that fires it.
		_rifle.global_transform = _bone_xf_world("hand_r") * hands[1].affine_inverse()
		var fore := _bone_pos("hand_l").lerp(_rifle.global_transform * hands[0].origin, w)
		_ease_limb(2, fore, _bone_pos("lowerarm_l"))
		return
	var size := absf(_rifle.scale.x)
	var turned := _blend_gun_basis(_fade_gun.basis, _rifle.transform.basis, w)
	_rifle.transform = Transform3D(turned.scaled(Vector3.ONE * size), _fade_gun.origin.lerp(_rifle.position, w))
	for i in 2:
		_ease_limb(2 + i, _rifle.global_transform * _fade_hands[i].origin.lerp(hands[i].origin, w), _bone_pos("lowerarm_" + ("l" if i == 0 else "r")))


# What sits in the right hand goes where that hand has gone, and so does the hand held around it.
func _keep_in_hand(hand_was: Transform3D) -> void:
	if _rifle == null or not _rifle.visible:
		return
	var moved := _bone_xf_world("hand_r") * hand_was.affine_inverse()
	if Melee.has(_weapon):
		_rifle.global_transform = moved * _rifle.global_transform
	elif is_pistol() and _l_target:
		_l_target.global_position = moved * _l_target.global_position
		var rig := _dst.global_basis.orthonormalized()
		_support_rotation = (rig.inverse() * moved.basis.orthonormalized() * rig).get_rotation_quaternion() * _support_rotation


func _is_leg(bone: int) -> bool:
	return _dst.get_bone_name(bone).get_slice("_", 0) in ["root", "pelvis", "thigh", "calf", "foot", "ball"]


func _ease_limb(limb: int, end: Vector3, middle: Vector3, certain := false) -> void:
	# A middle joint in line with the ends says nothing about which way to bend. Ask the joint itself.
	var start := _bone_pos(LIMBS[limb][0])
	var way := (end - start).normalized()
	var aside := (middle - start).slide(way)
	if not certain:
		aside += (_bone_pos(LIMBS[limb][1]) - start).slide(way) * 0.25
	if limb < 2 and not certain:
		var thigh := _dst.find_bone(LIMBS[limb][0])
		var kneecap := _dst.get_bone_global_pose(thigh).basis * (_dst.get_bone_global_rest(thigh).basis.inverse() * Vector3.BACK)
		aside += (_dst.global_basis * kneecap).slide(way) * 0.12
	var last := _dst.find_bone(LIMBS[limb][2])
	var held := _dst.get_bone_global_pose(last).basis.get_rotation_quaternion()
	_reach_arm(LIMBS[limb][0], LIMBS[limb][1], LIMBS[limb][2], end, start + aside.normalized() * 0.5)
	_rotate_bone_global(last, held * _dst.get_bone_global_pose(last).basis.get_rotation_quaternion().inverse())


# An elbow or a knee can go all the way round its limb without the hand or the foot moving at all,
# and a small change of either can ask for that in a single frame. It takes a moment to get there.
const JOINT_LAG := [0.05, 0.05, 0.045, 0.045]  # Seconds, in the order of LIMBS.
const JOINT_NEAR := 0.9998  # The cosine of about one degree: near enough to leave alone.
var _asides: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _ways: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _last_asides: Array[Vector3] = []  # As the last frame was drawn.
var _last_ways: Array[Vector3] = []


func _steady_joints(delta: float) -> void:
	if not _player_stance:
		return
	var home := global_basis.orthonormalized()
	for i in LIMBS.size():
		if i == 2 and is_pistol() and _l_ik and _l_ik.active:
			_asides[i] = Vector3.ZERO  # That arm is put on after this.
			continue
		var start := _bone_pos(LIMBS[i][0])
		var middle := _bone_pos(LIMBS[i][1])
		var end := _bone_pos(LIMBS[i][2])
		var way := (end - start).normalized()
		var out := (middle - start).slide(way)
		if out.length() < 0.004:
			continue
		out = out.normalized()
		# The side it was on goes round with the limb, or a leg that swings through it would flip.
		var before := home * _ways[i]
		_ways[i] = home.inverse() * way
		var was := home * _asides[i]
		if before.dot(way) > -0.99 and before != Vector3.ZERO:
			was = Quaternion(before.normalized(), way) * was
		was = was.slide(way)
		if _asides[i] == Vector3.ZERO or was.length() < 0.2:
			_asides[i] = home.inverse() * out
			continue
		was = was.normalized()
		var near := was.dot(out)
		if near > JOINT_NEAR:
			_asides[i] = home.inverse() * out
			continue
		var turn := was.signed_angle_to(out, way) * (1.0 - exp(-delta / float(JOINT_LAG[i])))
		out = was.rotated(way, turn)
		_asides[i] = home.inverse() * out
		var last := _dst.find_bone(LIMBS[i][2])
		var held := _dst.get_bone_global_pose(last).basis.get_rotation_quaternion()
		_reach_arm(LIMBS[i][0], LIMBS[i][1], LIMBS[i][2], end, start + out * 0.5)
		_rotate_bone_global(last, held * _dst.get_bone_global_pose(last).basis.get_rotation_quaternion().inverse())


func _turn_tech_bone(bone_name: String, turn: Quaternion) -> void:
	var bone := _dst.find_bone(bone_name)
	if bone >= 0:
		_rotate_bone_global(bone, turn)


static var HILL_LEAN := 0.24  # Radians for each meter climbed over a meter ahead.
const HILL_SHORTER := 0.36


func _apply_sprint_lean(delta: float) -> void:
	# Long guns are run with the whole body pitched into it, more so in a tactical sprint.
	# Pistols: no whole-body lean; tactical sprint runs upright like the COD references.
	var want := 0.0
	if _sprinting and not is_pistol():
		want = TAC_LEAN if _tactical else (SPRINT_LEAN if _has_long_gun_pose() else 0.0)
	# People lean into a hill, and back a little on the way down.
	if _foot_ik != null and _player_grounded and GAIT_SPEED.has(_clip):
		want = clampf(want - clampf(_foot_ik.climb, -0.4, 0.7) * HILL_LEAN, -0.19, 0.08)
	if carrier:
		want += sway.x
		rotation.z = lerpf(rotation.z, sway.y, 1.0 - exp(-9.75 * delta))
	rotation.x = lerpf(rotation.x, want, 1.0 - exp(-9.75 * delta))


func _update_gait(delta: float) -> void:
	if _anim == null:
		return
	if _player_stance and GAIT_SPEED.has(_clip):
		# Quicker steps and longer ones share the work.
		var want := _player_pace / float(GAIT_SPEED[_clip])
		var limits: Vector2 = STRIDE[_clip]
		var stride := clampf(sqrt(want), limits.x, limits.y)
		if _foot_ik != null:
			# Uphill the steps are shorter and quicker.
			stride *= 1.0 - clampf(_foot_ik.climb, 0.0, 0.7) * HILL_SHORTER
		_stride = lerpf(_stride, stride, 1.0 - exp(-12.0 * delta))
		want = clampf(want / stride, 0.0, 2.2)
		if _step_backwards and not _sprinting:
			want = -want
		_gait_rate = move_toward(_gait_rate, want, delta * 17.0)
		_anim.speed_scale = _gait_rate * _limp_pace()
	else:
		_gait_rate = 0.0
		_anim.speed_scale = pose_clip_rate if pose_clip != "" else (1.25 if (_tactical and _sprinting) else 1.0)


func _sample_foot_contacts(delta: float) -> void:
	# Only the local player subscribes. Other actors do not emit local boot sounds.
	if not foot_contact.has_connections():
		return
	_step_cooldown = maxf(0.0, _step_cooldown - delta)
	if _side_step.weight > 0.5:
		_step_sample_clip = ""
		for i in 2:
			if _side_step.landed[i] and _step_cooldown <= 0.0 and _player_grounded and _land_left <= PLAYER_LAND_TIME - 0.11:
				_step_cooldown = 0.12
				foot_contact.emit(i == 0)
		return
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


static var LIMP_DROP := 0.075  # Metres that the hips sink as the bad leg takes the weight,
static var LIMP_LEAN := 0.32  # and how far the back leans over it.
const LIMP_STANDS := 0.45  # Standing still, the weight is on the other leg by this much of it.
const LIMP_HURRY := 0.38  # The step on the bad leg is so much shorter in time.
## How far this body limps, on its left leg: 0 is not at all.
var limp := 0.0
var _limp_shown := 0.0
var _limp_side := 0.0  # 1 with the weight on the bad leg, -1 on the good one.


## Where a step is: 1 in the middle of standing on the left leg, -1 on the right one.
func _on_left() -> float:
	if _anim == null or not STEP_CONTACTS.has(_clip) or _player_pace < 0.3:
		return -1.0
	var contacts: Vector2 = STEP_CONTACTS[_clip][1 if _gait_rate < 0.0 else 0]
	var phase := _anim.current_animation_position / maxf(_anim.current_animation_length, 0.01)
	return sin((phase - contacts.x) * TAU * signf(_gait_rate if _gait_rate != 0.0 else 1.0))


func _limp_pace() -> float:
	return 1.0 + LIMP_HURRY * _limp_shown * _on_left() if _limp_shown > 0.01 and STEP_CONTACTS.has(_clip) else 1.0


func _apply_limp(delta: float) -> void:
	var shows := limp if _player_grounded and _hit_left <= 0.0 and not _is_mocap_move_tech() else 0.0
	_limp_shown = move_toward(_limp_shown, shows, delta / 0.25)
	if _limp_shown < 0.01 or _dst == null:
		return
	_limp_side = lerpf(_limp_side, _on_left(), 1.0 - exp(-14.0 * delta))
	var walks := _player_pace >= 0.3
	var left := _dst.find_bone("foot_l")
	var right := _dst.find_bone("foot_r")
	var feet := [_dst.get_bone_global_pose(left), _dst.get_bone_global_pose(right)]
	var sinks := (maxf(_limp_side, 0.0) if walks else LIMP_STANDS * 0.5) * LIMP_DROP * _limp_shown
	_lift_pelvis(-sinks)
	_land_leg("l", left, feet[0])
	_land_leg("r", right, feet[1])
	# Over the bad leg while it carries, and off it when standing.
	var lean := (maxf(_limp_side, 0.0) if walks else -LIMP_STANDS * 0.5) * LIMP_LEAN * _limp_shown
	var ahead := (_dst.global_basis.orthonormalized().inverse() * -global_basis.z).normalized()
	for bone: String in ["spine_01", "spine_02"]:
		_rotate_bone_global(_dst.find_bone(bone), Quaternion(ahead, -lean * 0.5))


# Hold each foot where it came down, whatever way the body goes over it.
func _plant_feet(delta: float) -> void:
	if not _player_stance or _dst == null:
		return
	if _feet == null:
		_feet = FootPlant.new(_dst, self)
		_feet.carrier = carrier
	if _hit_left > 0.0 or _swing_left > 0.0 or _is_mocap_move_tech() or pose_clip != "":
		_feet.reset()
		return
	_feet.grip = move_toward(_feet.grip, 1.0, delta / 0.12)
	var gait: bool = GAIT_SPEED.has(_clip)
	var ahead := 1.0 - _side_step.weight
	var turn := angle_difference(_step_yaw_blend, _travel_yaw_blend) * ahead
	_feet.look()
	_feet.solve(delta, _player_pace, _player_grounded, gait, turn, lerpf(1.0, _stride, ahead), lerpf(1.0, HIP_BOB, ahead), _clip in ["Jog_Fwd_Loop", "Sprint_Loop"] or ahead < 0.5)


# Travelling across the way the body faces is a shuffle, not a forward stride turned aside.
func _step_sideways(delta: float) -> void:
	if not _player_stance or _dst == null:
		return
	var free := _hit_left <= 0.0 and _swing_left <= 0.0 and not _is_mocap_move_tech() and _move_tech_weight <= 0.0 and pose_clip == ""
	var steps := free and _player_grounded and not _sprinting and GAIT_SPEED.has(_clip) and _local_move != Vector2.ZERO
	var aside := absf(atan2(_local_move.x, absf(_local_move.y)))
	_side_step.tick(delta, _local_move.normalized() * _player_pace, smoothstep(SIDE_FROM, SIDE_FULL, aside) if steps else 0.0)
	if free:
		_side_step.pose(_dst, self)


## None of this changes while a body lives, and a pose asks for it bone by bone:
## [bone of the clip, bone of the body, its parent, whether it is the pelvis, whether it is on the left,
## how the clip's bone rests turned back, where that is, how the body's bone rests, and the same of the
## bone that holds a gun: bone or -1, how it rests turned back, where that is].
func _row_of(skel: Skeleton3D, s: int, d: int) -> Array:
	var bone_name := _dst.get_bone_name(d)
	var src_rest := _global_rest(skel, s)
	var row := [s, d, _dst.get_bone_parent(d), bone_name == "pelvis", bone_name.ends_with("_l"), src_rest.basis.get_rotation_quaternion().inverse(), src_rest.origin, _global_rest(_dst, d), -1, Quaternion.IDENTITY, Vector3.ZERO]
	if HOLD_BONES.has(bone_name) and _hold_pairs.has(d) and _hold_src:
		var hold_rest := _global_rest(_hold_src, int(_hold_pairs[d]))
		row[8] = int(_hold_pairs[d])
		row[9] = hold_rest.basis.get_rotation_quaternion().inverse()
		row[10] = hold_rest.origin
	return row


func _apply_pose(_delta: float = 0.0) -> void:
	if _src == null or _dst == null:
		return
	var use2 := _use_ual2 and _src2 != null
	var active_src := _src2 if use2 else _src
	var active_hip_scale := _hip_scale2 if use2 else _hip_scale
	var overlay := _overlay_hold() and not use2
	if overlay != _overlaid:
		_overlaid = overlay
		if not _blend_new and not _clip_rot.is_empty() and _player_stance:
			_begin_blend()  # The arms change to another clip even when the legs keep theirs.
	# The new clip runs at once, and what the old pose was off by fades away on top of it.
	# Fading from the pose itself would hold the legs still for a moment and then rush them.
	var left := 1.0 - smoothstep(0.0, 1.0, _blend)
	# Both animation players use the same source rig. Release the left
	# arm into the running clip as the support solver fades out.
	var lets_go := is_pistol() and _tac > 0.0
	for row in _rows2 if use2 else _rows:
		var d: int = row[1]
		var held := overlay and int(row[8]) >= 0
		var src_pose := _hold_src.get_bone_global_pose(row[8]) if held else active_src.get_bone_global_pose(row[0])
		if held and lets_go and row[4]:
			var stride := _src.get_bone_global_pose(row[0])
			src_pose = src_pose.interpolate_with(stride, smoothstep(0.0, 1.0, _tac))
		var delta := src_pose.basis.get_rotation_quaternion() * (row[9] if held else row[5]) as Quaternion
		var dst_rest: Transform3D = row[7]
		var parent: int = row[2]
		var local_basis := Basis(delta) * dst_rest.basis
		if parent >= 0:
			local_basis = _dst.get_bone_global_pose(parent).basis.inverse() * local_basis
		var want_rot := local_basis.get_rotation_quaternion()
		if _blend < 1.0 and _blend_rot.has(d):
			if _blend_new:
				_blend_rot[d] = (_blend_rot[d] as Quaternion) * want_rot.inverse()
			want_rot = Quaternion.IDENTITY.slerp(_blend_rot[d], left) * want_rot
		_dst.set_bone_pose_rotation(d, want_rot)
		_shown_rot[d] = want_rot
		_clip_rot[d] = want_rot
		if row[3]:
			var want_origin := dst_rest.origin + (src_pose.origin - (row[10] if held else row[6]) as Vector3) * active_hip_scale
			var local_origin := want_origin
			if parent >= 0:
				local_origin = _dst.get_bone_global_pose(parent).affine_inverse() * want_origin
			if _blend < 1.0:
				if _blend_new:
					_blend_pos -= local_origin
				local_origin += _blend_pos * left
			_dst.set_bone_pose_position(d, local_origin)
			_shown_pos = local_origin
	_blend_new = false
	if _is_mocap_move_tech():
		var mw := smoothstep(0.0, 1.0, _move_tech_weight)
		for pair in _pairs2:
			var s2: int = pair[0]
			var d: int = pair[1]
			var bone_name := _dst.get_bone_name(d)
			var src_rest := _global_rest(_src2, s2)
			var dst_rest := _global_rest(_dst, d)
			var src_pose := _src2.get_bone_global_pose(s2)
			var delta := src_pose.basis.get_rotation_quaternion() * src_rest.basis.get_rotation_quaternion().inverse()
			var want_global := Basis(delta) * dst_rest.basis
			var parent := _dst.get_bone_parent(d)
			var local_basis := want_global
			if parent >= 0:
				local_basis = _dst.get_bone_global_pose(parent).basis.inverse() * want_global
			var mocap_rot := local_basis.get_rotation_quaternion()
			var cur_rot := _dst.get_bone_pose_rotation(d)
			var blended_rot := cur_rot.slerp(mocap_rot, mw)
			_dst.set_bone_pose_rotation(d, blended_rot)
			_shown_rot[d] = blended_rot
			if bone_name == "pelvis":
				var want_origin := dst_rest.origin + (src_pose.origin - src_rest.origin) * _hip_scale2
				var local_origin := want_origin
				if parent >= 0:
					local_origin = _dst.get_bone_global_pose(parent).affine_inverse() * want_origin
				var blended_pos := _dst.get_bone_pose_position(d).lerp(local_origin, mw)
				_dst.set_bone_pose_position(d, blended_pos)


## `clothed` is false for a body whose mesh is about to be swapped for one with its own clothes.
func _dress(body: Node, clothed := true) -> void:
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
		if clothed:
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


## The skeletons and clips are the same for everybody, and reading one takes tens of milliseconds.
## So each file is read once, and whoever walks in later gets a copy.
static var _read: Dictionary[String, PackedScene] = {}


func _load_gltf(path: String) -> Node:
	var packed: PackedScene = _read.get(path)
	if packed == null:
		if FileAccess.file_exists(path):
			var made := _read_gltf(path)
			if made == null:
				return null
			packed = PackedScene.new()
			if packed.pack(made) != OK:
				return made
			made.free()
		else:
			# Exports keep Godot's imported scene, not the original glTF file.
			packed = ResourceLoader.load(path, "PackedScene") as PackedScene
		if packed == null:
			return null
		_read[path] = packed
	return packed.instantiate()


func _read_gltf(path: String) -> Node:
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
	return skel.get_bone_global_rest(idx)

# --- Weapon vs character collision -------------------------------------------------
# The weapon gets sample points taken from its own mesh (one set per weapon, cached).
# The body is a set of capsules built from the skeleton every frame: torso, neck, head,
# upper arms, and legs. Any weapon sample inside a capsule pushes the whole weapon out
# along the capsule normal, so the right hand (which is moved to the grip afterwards)
# stays on the grip. Samples close to either hand are skipped because the hands are
# supposed to touch the weapon there.
var _weapon_samples := {}
static var _sampled: Dictionary[String, PackedVector3Array] = {}  # By the meshes of a gun and where they sit on it: the same for everybody with that gun.

func _samples_for(kind: String) -> PackedVector3Array:
	if _weapon_samples.has(kind):
		return _weapon_samples[kind]
	var parts: Array[Array] = []
	var key := ""
	for mi: MeshInstance3D in _rifle.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.name == &"LooseRound":
			continue
		# Take a magazine where it sits, even if this runs halfway through a reload.
		var local: Transform3D = _rifle.global_transform.affine_inverse() * (mi.get_parent() as Node3D).global_transform
		parts.append([mi.mesh, local])
		key += "%d %s %s %s|" % [mi.mesh.get_instance_id(), Vector3i((local.origin * 1000.0).round()), Vector3i((local.basis.x * 100.0).round()), Vector3i((local.basis.y * 100.0).round())]
	if not _sampled.has(key):
		var pts := PackedVector3Array()
		var seen := {}
		for part in parts:
			var mesh: Mesh = part[0]
			var local: Transform3D = part[1]
			for s in mesh.get_surface_count():
				var vs: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
				for v in vs:
					var p: Vector3 = local * v
					var cell := Vector3i(roundi(p.x / 0.025), roundi(p.y / 0.025), roundi(p.z / 0.025))
					if seen.has(cell):
						continue
					seen[cell] = true
					pts.append(p)
		if _sampled.size() > 80:
			_sampled.clear()
		_sampled[key] = pts
	_weapon_samples[kind] = _sampled[key]
	return _sampled[key]


const CLUMP := 0.12
var _weapon_clumps := {}

## The same points in clumps, as [middle, how far the furthest is from it, points]. Most clumps are nowhere
## near the body, and one look at each tells that for all of its points.
func _clumps_for(kind: String) -> Array:
	if _weapon_clumps.has(kind):
		return _weapon_clumps[kind]
	var cells: Dictionary[Vector3i, PackedVector3Array] = {}
	for p in _samples_for(kind):
		var key := Vector3i((p / CLUMP).floor())
		if not cells.has(key):
			cells[key] = PackedVector3Array()
		cells[key].append(p)
	var clumps := []
	for points: PackedVector3Array in cells.values():
		var box := AABB(points[0], Vector3.ZERO)
		for p in points:
			box = box.expand(p)
		var wide := 0.0
		for p in points:
			wide = maxf(wide, box.get_center().distance_to(p))
		clumps.append([box.get_center(), wide, points])
	_weapon_clumps[kind] = clumps
	return clumps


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
	var clumps := _clumps_for(_weapon)
	if clumps.is_empty():
		return false
	var caps := _body_capsules(up)
	var hand_r := _bone_pos("hand_r")
	var hand_l := _bone_pos("hand_l")
	var moved := false
	for it in 4:
		var xf := _rifle.global_transform
		var push := Vector3.ZERO
		var deepest := 0.0
		var scale_of := xf.basis.get_scale().abs()
		var size := maxf(scale_of.x, maxf(scale_of.y, scale_of.z))
		for clump: Array in clumps:
			var middle: Vector3 = xf * (clump[0] as Vector3)
			var wide: float = clump[1] * size + 0.0001
			var close := []
			for c: Array in caps:
				var within: float = c[2] + wide
				if middle.distance_squared_to(Geometry3D.get_closest_point_to_segment(middle, c[0], c[1])) < within * within:
					close.append(c)
			if close.is_empty():
				continue
			for p: Vector3 in clump[2]:
				var w: Vector3 = xf * p
				if w.distance_to(hand_r) < 0.07 or w.distance_to(hand_l) < 0.07:
					continue
				for c: Array in close:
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
	"m18": Vector3(-0.029, 0.090, 0.010),
	"staccato": Vector3(-0.029, 0.090, 0.010),
	"m1911": Vector3(-0.029, 0.090, 0.010),
	"deagle": Vector3(-0.032, 0.094, 0.012),
	"revolver": Vector3(-0.031, 0.093, 0.010),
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
	var exchange := WeaponHandling.reload_weight(_reload_phase, _rifle.reload_seconds() if _rifle else 2.0)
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
	var fingers := HandPose.from_curls(PISTOL_FINGERS_L)
	if _reload_phase >= 0.0:
		var frame := Transform3D(Basis(axes.y, axes.z, axes.x), grip)
		var firing := _grip_from(frame, axes, hand.origin, HandPose.from_curls(PISTOL_FINGERS_R))
		var now := _work_reload(frame, _grip_from(frame, hand_basis, wrap, fingers), firing)
		wrap = frame * now.left.origin
		hand_basis = frame.basis * now.left.basis
		fingers = now.left_fingers
		_pose_fingers("r", now.right_fingers)
	_l_target.global_position = wrap
	_l_pole.global_position = _bone_pos("upperarm_l") + global_basis * Vector3(-0.22, -0.34, 0.13)
	_l_pole.global_position = _l_pole.global_position.lerp(_working_elbow(wrap), exchange)
	_support_rotation = (_dst.global_basis.orthonormalized().inverse() * hand_basis).get_rotation_quaternion()
	_pose_fingers("l", fingers, 1.0 - release)
	_shape_pistol()


## Dips a pistol toward the hip during a weapon swap.
func _shape_pistol() -> void:
	if _dst == null or _turn_equip == null:
		return
	if _hit_left > 0.0:
		return
	var up := global_basis.y.normalized()
	var side := global_basis.x.normalized()
	var forward := -global_basis.z.normalized()
	var dip: float = _turn_equip.dip()
	if dip > 0.001:
		var wrist := _bone_pos("hand_r")
		var shoulder := _bone_pos("upperarm_r")
		var low := shoulder - up * 0.40 + side * 0.06 + forward * 0.06
		_reach_arm("upperarm_r", "lowerarm_r", "hand_r", wrist.lerp(low, dip), shoulder + side * 0.20 - up * 0.29 - forward * 0.18)
		var hand := _dst.find_bone("hand_r")
		var rig_side := (_dst.global_basis.orthonormalized().inverse() * side).normalized()
		_rotate_bone_global(hand, Quaternion(rig_side, -0.9 * dip))
		if _l_ik and _l_ik.active:
			_l_target.global_position = _l_target.global_position.lerp(low - side * 0.08, dip)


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
	var reload := shoulder - side * 0.02 - up * 0.13 + forward * 0.31
	var ready := idle.lerp(aim, _pose_aim_weight).lerp(carry, _carry).lerp(reload, exchange)
	# Keep a little of the source motion, but constrain the reach so both hands
	# can meet across the chest on either body rig.
	var clip_weight := lerpf(0.13, 0.0, exchange)
	ready = ready.lerp(wrist, clip_weight)
	ready -= forward * _rifle.recoil().x * 0.8
	var pole := shoulder + side * 0.20 - up * 0.29 - forward * 0.18
	# Hold it no further out than the support hand can follow.
	var support := ready - side * 0.075 - up * 0.03 + forward * 0.045
	var way := _bone_pos("upperarm_l") - support
	ready += way.normalized() * maxf(way.length() - _arm_length("l"), 0.0) * (1.0 - exchange) * (1.0 - _tac)
	_reach_arm("upperarm_r", "lowerarm_r", "hand_r", ready, pole)
	var pitch := lerpf(-0.23, _aim_pitch, _pose_aim_weight)
	pitch = lerpf(pitch, -0.52 + stride * 0.055, _carry)
	var tilt := _reload_tilt()
	pitch = lerpf(pitch, tilt.z * 0.80, exchange) + _rifle.recoil().y
	var cant := lerpf(-0.07, tilt.x, exchange) - _carry * 0.08
	var gun := axes * Basis(Vector3.UP, tilt.y * 0.7 * exchange) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, cant)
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
	var up := body.global_basis.y.normalized()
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


# --- Hand weapons -------------------------------------------------------------------
# One clock drives the body, the first-person view and the sound of the swing.
var _melee_at := -1.0  # seconds into the swing, or below zero at rest
var _melee_side := 0
var _melee_rest := 1.0  # seconds since the last swing ended
var _melee_caught := 0.0  # seconds the blade is still held by what it hit
var _winding := false  # Held back for a smash.
var _eased_wind := false  # A smash that a drawn back swing has turned into.
var _melee_drawn := -1.0  # Seconds into the swing at which it waits for the button, or below zero.
var _melee_ease := 1.0  # From one place to another that it does not lead to by itself, 0 to 1.
var _ease_from := Transform3D.IDENTITY
## Whether the riot shield is held up, and how far it is, from 0 to 1.
var blocking := false
var _raised := 0.0
var _jarred := 0.0
const RAISE_TIME := 0.16
const EASE_TIME := 0.12
const KICK_TIME := 0.42
var _kick_at := -1.0


## How far through a swing the held hand weapon is, from 0 to 1, or below zero at rest.
func swing_phase() -> float:
	return _melee_at / Melee.cycle(_weapon, _melee_side) if _melee_at >= 0.0 else -1.0


func swing_side() -> int:
	return _melee_side


## Where the held hand weapon is, from the eye. The player's own view has a new one in hand before
## the body does, so it says which.
func swing_place(run: float, kind := _weapon) -> Transform3D:
	var tool := Melee.place(kind, swing_phase(), _melee_side, run)
	if _raised > 0.0 and Melee.of(kind).has("block"):
		tool = tool.interpolate_with(Melee.raised(kind), smoothstep(0.0, 1.0, _raised))
		tool.origin += Vector3(0.0, -0.012, 0.075) * sin(_jarred * PI)
	if _melee_ease >= 1.0:
		return tool
	return _ease_from.interpolate_with(tool, smoothstep(0.0, 1.0, _melee_ease))


## The point on the handle the right fist is on.
func swing_grip(tool: Transform3D, kind := _weapon) -> Vector3:
	return Melee.grip(kind, tool, swing_phase(), _melee_side)


## The button is down: the next swing starts, and waits drawn back until it is let go or becomes a smash.
func draw_back() -> void:
	swing()
	if not Melee.has(_weapon):
		return
	_melee_drawn = Melee.drawn_back(_weapon, _melee_side)


## Let it go from as far back as it got.
func swing_through() -> void:
	_melee_drawn = -1.0


## Draw the weapon back for a smash and hold it there. `charge` runs from 0 to 1.
func wind_up(charge: float) -> void:
	_take_melee_now()
	if _melee_drawn >= 0.0:
		# From one way of being drawn back into the other, not by way of the rest.
		_ease_from = swing_place(0.0)
		_melee_ease = 0.0
		_eased_wind = true
	elif not _winding:
		_eased_wind = false
	_melee_drawn = -1.0
	_winding = true
	_melee_side = Melee.HEAVY
	_melee_caught = 0.0
	# Most of the way back at once, then the last of it slowly.
	_melee_at = Melee.COCKED * Melee.cycle(_weapon, Melee.HEAVY) * lerpf(0.85 if _eased_wind else 0.0, 1.0, 1.0 - pow(1.0 - clampf(charge, 0.0, 1.0), 3.0))


func is_winding() -> bool:
	return _winding


## Something has run into the raised shield.
func jar_shield() -> void:
	_jarred = 1.0


## Think better of it.
func unwind() -> void:
	if _winding or _melee_drawn >= 0.0:
		_ease_from = swing_place(0.0)
		_melee_ease = 0.0
		_winding = false
		_melee_drawn = -1.0
		_melee_at = -1.0
		_melee_side = 0


## Let the smash go from where it is held.
func smash() -> void:
	_hit_left = 0.0
	_winding = false
	_melee_side = Melee.HEAVY
	_melee_caught = 0.0
	_melee_at = Melee.COCKED * Melee.cycle(_weapon, Melee.HEAVY)


## Drive the right boot out in front.
func kick_out() -> void:
	_kick_at = 0.0


func _pose_kick(delta: float) -> void:
	if _kick_at < 0.0:
		return
	_kick_at += delta
	var t := _kick_at / KICK_TIME
	if t >= 1.0 or _downed or _dst == null:
		_kick_at = -1.0
		return
	# The knee comes up bent, the shin drives out, and the foot goes back down.
	var up := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.58, 1.0, t))
	var out := smoothstep(0.14, 0.32, t)
	var rig_side := (_dst.global_basis.orthonormalized().inverse() * global_basis.x.normalized()).normalized()
	_turn_tech_bone("spine_01", Quaternion(rig_side, 0.16 * up))
	_turn_tech_bone("thigh_r", Quaternion(rig_side, 1.42 * up))
	_turn_tech_bone("calf_r", Quaternion(rig_side, -lerpf(1.45, 0.06, out) * up))


## The swing has bitten into something and drags for a moment.
func catch_swing(seconds: float) -> void:
	_melee_caught = seconds


func _tick_swing(delta: float) -> void:
	_melee_rest += delta
	_melee_ease = minf(1.0, _melee_ease + delta / EASE_TIME)
	_raised = move_toward(_raised, 1.0 if blocking and _melee_at < 0.0 else 0.0, delta / RAISE_TIME)
	_jarred = move_toward(_jarred, 0.0, delta / 0.22)
	if _melee_at < 0.0 or _winding:
		return
	if _melee_caught > 0.0:
		_melee_caught -= delta
		return
	var before := _melee_at
	_melee_at += delta
	if _melee_drawn >= 0.0:
		_melee_at = minf(_melee_at, _melee_drawn)
		return
	# The rush of air peaks just as the swing comes through.
	var heavy := _melee_side == Melee.HEAVY
	var loud := maxf(Melee.contact(_weapon, _melee_side) - 0.09, Melee.COCKED * Melee.cycle(_weapon, _melee_side) if heavy else 0.0)
	if before <= loud and _melee_at > loud:
		WorldSfx.play_melee_swing(_weapon, global_position + global_basis.y.normalized() * 1.35)
	if _melee_at >= Melee.cycle(_weapon, _melee_side):
		_melee_at = -1.0
		_melee_rest = 0.0


func _pose_melee() -> void:
	if _dst == null:
		return
	var gun := Melee.of(_weapon)
	var at := swing_phase()
	var run := smoothstep(0.0, 1.0, maxf(_carry, _tac)) if at < 0.0 else 0.0
	var tool := swing_place(run)
	var held := swing_grip(tool)
	var body := global_basis.orthonormalized()
	if _hit_left <= 0.0:
		# Turn the chest with the arms: back for the windup, then through with the swing.
		var effort := Melee.effort(_weapon, at, _melee_side)
		var turn := clampf(((gun["hold"][0] as Vector3).x - held.x) * 2.4, -0.60, 0.75)
		var bend := clampf(((gun["hold"][0] as Vector3).y - held.y) * 1.2, -0.30, 0.24) if at >= 0.0 else 0.0
		_drive_hips(turn * 0.45, effort)
		bend += effort.y * (0.26 if Melee.two_handed(gun) else 0.12)
		turn *= 0.7
		var rig := _dst.global_basis.orthonormalized().inverse()
		var rig_up := (rig * body.y).normalized()
		var rig_side := (rig * body.x).normalized()
		for bone: String in ["spine_01", "spine_02", "spine_03"]:
			_rotate_bone_global(_dst.find_bone(bone), Quaternion(rig_up, turn / 3.0) * Quaternion(rig_side, -bend / 3.0))
		_rotate_bone_global(_dst.find_bone("neck_01"), Quaternion(rig_up, -turn * 0.4))
		_rotate_bone_global(_dst.find_bone("Head"), Quaternion(rig_up, -turn * 0.6) * Quaternion(rig_side, bend))
		var eye := Transform3D(body * Basis(Vector3.RIGHT, _aim_pitch * (0.7 if at >= 0.0 else 0.25)), _bone_pos("Head") + body.y * 0.05 - body.z * 0.04)
		var shoulder_r := _bone_pos("upperarm_r")
		# Between swings the elbows are bent, not out at arm's length as they are for the view.
		eye.origin += body * (MELEE_REST * (1.0 - smoothstep(0.0, 0.5, effort.x + effort.y)) * (1.0 - run))
		var fist := eye * Melee.fist(tool, held)
		_reach_arm("upperarm_r", "lowerarm_r", "hand_r", fist.origin, shoulder_r - body.y * 0.30 + body.x * 0.22 + body.z * 0.06)
		_set_wrist_basis("hand_r", fist.basis)
		var shoulder_l := _bone_pos("upperarm_l")
		var elbow_l := shoulder_l - body.y * 0.30 - body.x * 0.18
		if Melee.two_handed(gun):
			# Follow the handle from where the right hand really ended up.
			var grip := _held_tool(tool, held)
			var other := Melee.fist(grip, grip * Melee.left_place(gun, tool), true)
			_reach_arm("upperarm_l", "lowerarm_l", "hand_l", other.origin, elbow_l)
			_set_wrist_basis("hand_l", other.basis)
			_pose_pistol_fingers("l", FIST_FINGERS)
		elif gun.has("guard") and run < 1.0:
			var up_front := eye * Transform3D(Melee.GUARD_TURN, gun["guard"])
			_reach_arm("upperarm_l", "lowerarm_l", "hand_l", _bone_pos("hand_l").lerp(up_front.origin, 1.0 - run), elbow_l)
			_set_wrist_basis("hand_l", up_front.basis, 1.0 - run)
			_pose_pistol_fingers("l", FIST_FINGERS, 1.0 - run)
	_pose_pistol_fingers("r", FIST_FINGERS)
	var shown := _held_tool(tool, held)
	# The body's weapon node is mirrored.
	_rifle.global_transform = Transform3D(Basis(shown.basis.x, shown.basis.y, -shown.basis.z), shown.origin)


const MELEE_REST := Vector3(0.0, -0.09, 0.15)

## The hips open for the windup and drive through behind the blow, over feet that stay put.
func _drive_hips(turn: float, effort: Vector2) -> void:
	if effort == Vector2.ZERO or not _player_grounded:
		return
	var pelvis := _dst.find_bone("pelvis")
	var ankles := [_dst.find_bone("foot_l"), _dst.find_bone("foot_r")]
	var feet := ankles.map(func(ankle: int) -> Transform3D: return _dst.get_bone_global_pose(ankle))
	var standing := 1.0 - 0.6 * smoothstep(0.5, 2.5, _player_pace)
	var body := global_basis.orthonormalized()
	var push := body * Vector3(0.0, -0.03 * effort.x - 0.06 * effort.y, 0.06 * effort.x - 0.14 * effort.y) * standing
	var parent := _dst.get_bone_parent(pelvis)
	var rig := _dst.global_basis.inverse()
	if parent >= 0:
		rig = _dst.get_bone_global_pose(parent).basis.inverse() * rig
	_dst.set_bone_pose_position(pelvis, _dst.get_bone_pose_position(pelvis) + rig * push)
	_rotate_bone_global(pelvis, Quaternion((_dst.global_basis.orthonormalized().inverse() * body.y).normalized(), turn * standing))
	_land_leg("l", ankles[0], feet[0])
	_land_leg("r", ankles[1], feet[1])


## Where the tool is when it sits in the right hand as the arm has really been posed.
func _held_tool(tool: Transform3D, held: Vector3) -> Transform3D:
	var hand := _bone_xf_world("hand_r")
	hand.basis = hand.basis.orthonormalized()
	return hand * Melee.fist(tool, held).affine_inverse() * tool


# The left hand on its own running swing, kept clear of the hip.
func _swinging_hand(shoulder: Vector3, up: Vector3, forward: Vector3, side: Vector3) -> Transform3D:
	var clip := _bone_xf_world("hand_l")
	var swing := clampf((clip.origin - shoulder).dot(forward) / 0.36, -1.0, 1.0)
	var at := shoulder - up * (0.35 + 0.06 * (1.0 - absf(swing))) - side * 0.13 + forward * (swing * 0.32 - 0.12)
	return Transform3D(clip.basis.orthonormalized(), at)


const CRADLE_FINGERS := {
	"thumb": [0.18, 0.28, 0.16],
	"index": [0.28, 0.32, 0.18],
	"middle": [0.30, 0.38, 0.20],
	"ring": [0.34, 0.40, 0.25],
	"pinky": [0.36, 0.40, 0.25],
}


# --- Turn in place, weapon swaps and reload readability (anim_turn_equip.gd) ------------

func _tick_turn_equip(delta: float) -> void:
	if _dst == null:
		return
	# Other players' bodies are posed twice in one frame; advance the clocks only once.
	var frame := Engine.get_process_frames()
	if frame == _turn_frame:
		return
	_turn_frame = frame
	if _turn_equip == null:
		_turn_equip = AnimTurnEquip.new()
	var up := global_basis.y.normalized()
	var forward := (-global_basis.z).slide(up)
	forward = forward.normalized() if forward.length_squared() > 0.0001 else Vector3.ZERO
	if is_instance_valid(carrier):
		var into := carrier.get_global_transform_interpolated().basis.orthonormalized().inverse()
		forward = into * forward
		up = into * up
	var allowed: bool = not _downed and _hit_left <= 0.0 and _swing_left <= 0.0 and pose_clip == "" \
		and not _player_crouch and _move_tech_weight <= 0.01 and rotation.x > -0.05
	_turn_twist = _turn_equip.update_turn(delta, forward, up, _player_pace, _player_grounded, allowed)
	# Aiming down sights or firing during a swap blends it straight back to the ready pose.
	var interrupt: bool = (_raise_gun and not _swap_was_raising) or _kick > 0.0 or _hit_left > 0.0 or _downed
	_swap_was_raising = _raise_gun
	if _turn_equip.update_swap(delta, interrupt) or (_turn_equip.pending and interrupt):
		var queued := _swap_queued
		_swap_queued = ""
		_turn_equip.pending = false
		_commit_weapon(queued)


## Lower body stays planted while the torso faces the aim; the feet step around past the limit.
func _apply_turn_in_place() -> void:
	if _dst == null or absf(_turn_twist) < 0.002:
		return
	var up := global_basis.y.normalized()
	var rig_up := (_dst.global_basis.orthonormalized().inverse() * up).normalized()
	var pelvis := _dst.find_bone("pelvis")
	if pelvis < 0:
		return
	_rotate_bone_global(pelvis, Quaternion(rig_up, _turn_twist))
	# Take the twist back out up the spine so the chest, arms and gun still face the aim.
	for part in [["spine_01", 0.55], ["spine_02", 0.30], ["spine_03", 0.15]]:
		var bone := _dst.find_bone(part[0])
		if bone >= 0:
			_rotate_bone_global(bone, Quaternion(rig_up, -_turn_twist * float(part[1])))
	var dip: float = _turn_equip.step_dip()
	if dip > 0.0:
		_lift_pelvis(-dip)
	var lifts: Array = _turn_equip.step_lifts()
	var sides := ["l", "r"]
	for i in 2:
		var lift: float = float(lifts[i]) * AnimTurnEquip.STEP_LIFT
		if lift < 0.002:
			continue
		var side: String = sides[i]
		var ankle := _dst.find_bone("foot_" + side)
		var thigh := _dst.find_bone("thigh_" + side)
		if ankle < 0 or thigh < 0:
			continue
		var sole := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
		var target := _bone_pos("foot_" + side) + up * lift
		var knee := _bone_pos("thigh_" + side).lerp(target, 0.5) - global_basis.z.normalized() * 0.4
		_reach_limb(thigh, _dst.find_bone("calf_" + side), ankle, target, knee)
		# Toe down a little as the foot swings around.
		var rig_side := (_dst.global_basis.orthonormalized().inverse() * global_basis.x).normalized()
		_rotate_bone_global(ankle, Quaternion(rig_side, -0.35 * float(lifts[i])))
		var now := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
		_rotate_bone_global(ankle, sole * now.inverse() * Quaternion(rig_side, -0.25 * float(lifts[i])))


## Swing a long gun down to the hip during a weapon swap.
func _shape_long_gun(forward: Vector3, up: Vector3, side: Vector3, saw: bool) -> void:
	if _rifle == null or saw:
		return
	var xf := _rifle.global_transform
	var basis := xf.basis
	var origin := xf.origin
	if _turn_equip and _hit_left <= 0.0:
		var dip: float = _turn_equip.dip()
		if dip > 0.001:
			basis = basis.rotated(side, -1.05 * dip)
			basis = basis.rotated(up, -0.35 * dip)
			origin += -up * 0.34 * dip + side * 0.10 * dip - forward * 0.10 * dip
		var settle: float = _turn_equip.settle()
		if settle > 0.001:
			origin += up * 0.025 * settle
	_rifle.global_transform = Transform3D(basis, origin)


# --- Slope & stair Foot IK (anim_foot_ik.gd) -------------------------------------------
var _foot_ik: AnimFootIK


func _apply_foot_ik(delta: float) -> void:
	if _dst == null:
		return
	if _foot_ik == null:
		_foot_ik = AnimFootIK.new(self)
	_foot_ik.apply(delta)
