extends RefCounted
## Velocity-driven 8-way rifle strafe & locomotion mocap controller using Godot's
## AnimationTree + AnimationNodeBlendSpace2D.
##
## Sources CC0 1.0 Universal humanoid mocap clips from Mesh2Motion (1-to-1 bone match
## with Xenia's 65-bone Quaternius rig) and blends Forward Walk/Run, Strafe Left/Right,
## Backpedal, and Diagonals smoothly by aim-relative local velocity. Layers cleanly
## underneath upper-body weapon IK, aim pitch, recoil, turn-in-place, UAL2 move-tech,
## and slope/stair Foot IK.

const LOCO_DIR := "res://mockup_assets/locomotion/"
const CLIPS := {
	"Rifle_Idle": "rifle-idle.glb",
	"Rifle_Walk": "rifle-walk.glb",
	"Rifle_Run": "rifle-run.glb",
	"Strafe_left": "strafe-left.glb",
	"Strafe_right": "strafe-right.glb",
	"Walk_Backwards": "walk-backwards.glb",
}

const STAND_REF_SPEED := 4.1
const CROUCH_REF_SPEED := 2.3
const STRAFE_REF_SPEED := 3.4
const BACK_REF_SPEED := 2.9
const BLEND_IN_TIME := 0.12
const BLEND_OUT_TIME := 0.10
const POS_SMOOTH := 14.0
const CROUCH_PELVIS_DROP := 0.27
const CROUCH_SPINE_LEAN := 0.15

var h: Node3D
var _dst: Skeleton3D
var _src_root: Node
var _src_skel: Skeleton3D
var _anim_player: AnimationPlayer
var _tree: AnimationTree
var _pairs: Array = []  # [src_idx, dst_idx, dst_name]
var _hip_scale := 1.0
var _ready := false

var weight := 0.0
var blend_pos := Vector2.ZERO
var _time_scale := 1.0
var _step_phase := 0.0
var _step_cooldown := 0.0
var _pending_step := -1  # -1 = none, 0 = left, 1 = right


func _init(human: Node3D) -> void:
	h = human
	_dst = human.get("_dst")
	if _dst == null:
		return
	_setup()


func _setup() -> void:
	var base_root: Node = h._load_gltf(LOCO_DIR + CLIPS["Rifle_Idle"])
	if base_root == null:
		return
	h.add_child(base_root)
	for mesh in base_root.find_children("*", "MeshInstance3D", true, false):
		mesh.visible = false
	_src_root = base_root
	_src_skel = h._find_skel(base_root)
	_anim_player = h._find_anim(base_root)
	if _src_skel == null or _anim_player == null:
		base_root.queue_free()
		_src_root = null
		return

	var lib := AnimationLibrary.new()
	var loaded := 0
	for clip_name in CLIPS:
		var anim: Animation = null
		if clip_name == "Rifle_Idle":
			if _anim_player.has_animation(clip_name):
				anim = _anim_player.get_animation(clip_name).duplicate()
			else:
				var list := _anim_player.get_animation_list()
				if list.size() > 0:
					anim = _anim_player.get_animation(list[0]).duplicate()
		else:
			var extra_root: Node = h._load_gltf(LOCO_DIR + String(CLIPS[clip_name]))
			if extra_root != null:
				var extra_ap: AnimationPlayer = h._find_anim(extra_root)
				if extra_ap != null:
					if extra_ap.has_animation(clip_name):
						anim = extra_ap.get_animation(clip_name).duplicate()
					else:
						var list := extra_ap.get_animation_list()
						if list.size() > 0:
							anim = extra_ap.get_animation(list[0]).duplicate()
				extra_root.free()
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR
			lib.add_animation(clip_name, anim)
			loaded += 1

	if loaded < 4:
		base_root.queue_free()
		_src_root = null
		return

	if _anim_player.has_animation_library(""):
		_anim_player.remove_animation_library("")
	_anim_player.add_animation_library("", lib)

	# Build real AnimationTree with 2D BlendSpace + TimeScale for velocity-driven 8-way locomotion.
	_tree = AnimationTree.new()
	_tree.name = "LocomotionBlendTree"
	base_root.add_child(_tree)
	_tree.root_node = _tree.get_path_to(base_root)
	_tree.anim_player = _tree.get_path_to(_anim_player)
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	var bs := AnimationNodeBlendSpace2D.new()
	bs.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	bs.sync = true
	bs.auto_triangles = true
	bs.min_space = Vector2(-1.15, -1.15)
	bs.max_space = Vector2(1.15, 1.15)

	_add_point(bs, "Rifle_Idle", Vector2(0.0, 0.0), lib)
	_add_point(bs, "Rifle_Walk", Vector2(0.0, 0.45), lib)
	_add_point(bs, "Rifle_Run", Vector2(0.0, 1.0), lib)
	_add_point(bs, "Walk_Backwards", Vector2(0.0, -1.0), lib)
	_add_point(bs, "Strafe_left", Vector2(-1.0, 0.0), lib)
	_add_point(bs, "Strafe_right", Vector2(1.0, 0.0), lib)

	var bt := AnimationNodeBlendTree.new()
	bt.add_node(&"locomotion", bs, Vector2(-240, 0))
	var ts := AnimationNodeTimeScale.new()
	bt.add_node(&"rate", ts, Vector2(40, 0))
	bt.connect_node(&"rate", 0, &"locomotion")
	bt.connect_node(&"output", 0, &"rate")

	_tree.tree_root = bt
	_tree.active = true
	_tree.set(&"parameters/locomotion/blend_position", Vector2.ZERO)
	_tree.set(&"parameters/rate/scale", 1.0)
	_tree.advance(0.0)

	# 1-to-1 bone mapping onto Xenia's 65-bone skeleton (handles Head/head casing).
	_pairs.clear()
	for d in _dst.get_bone_count():
		var dst_name := _dst.get_bone_name(d)
		var s := _src_skel.find_bone(dst_name)
		if s < 0:
			s = _src_skel.find_bone(dst_name.to_lower())
		if s >= 0:
			_pairs.append([s, d, dst_name])

	var src_hip_idx := _src_skel.find_bone("pelvis")
	var dst_hip_idx := _dst.find_bone("pelvis")
	if src_hip_idx >= 0 and dst_hip_idx >= 0:
		var src_hip: float = h._global_rest(_src_skel, src_hip_idx).origin.y
		var dst_hip: float = h._global_rest(_dst, dst_hip_idx).origin.y
		_hip_scale = dst_hip / maxf(src_hip, 0.001)

	_ready = _pairs.size() >= 20


func _add_point(bs: AnimationNodeBlendSpace2D, clip_name: String, pos: Vector2, lib: AnimationLibrary) -> void:
	if not lib.has_animation(clip_name):
		return
	var node := AnimationNodeAnimation.new()
	node.animation = StringName(clip_name)
	bs.add_blend_point(node, pos, -1, StringName(clip_name))


func is_ready() -> bool:
	return _ready and _tree != null and _src_skel != null


func tick(
	delta: float,
	local_move: Vector2,
	speed: float,
	grounded: bool,
	sprinting: bool,
	crouching: bool,
	has_long_gun: bool,
	blocked: bool
) -> void:
	_pending_step = -1
	_step_cooldown = maxf(0.0, _step_cooldown - delta)
	if not is_ready():
		weight = 0.0
		return

	var ref_speed := CROUCH_REF_SPEED if crouching else STAND_REF_SPEED
	var norm := Vector2(local_move.x / ref_speed, local_move.y / ref_speed)
	if norm.length() > 1.0:
		norm = norm.normalized()
	var moving := speed > 0.22
	var lateral_or_back := moving and (absf(norm.x) > 0.20 or norm.y < -0.15)
	var want_active := grounded and not sprinting and not blocked and (has_long_gun or lateral_or_back)
	# Keep crouched pure-idle on UAL1's grounded Crouch_Idle_Loop; engage BlendSpace2D for
	# any crouched movement (forward, strafe, diagonal, backpedal) or standing combat locomotion.
	if crouching and not moving:
		want_active = false

	var target_w := 1.0 if want_active else 0.0
	var ramp := delta / (BLEND_IN_TIME if target_w > weight else BLEND_OUT_TIME)
	weight = move_toward(weight, target_w, maxf(ramp, 0.0))

	if weight <= 0.001:
		blend_pos = Vector2.ZERO
		return

	var target_pos := norm if moving else Vector2.ZERO
	if delta > 0.0:
		blend_pos = blend_pos.lerp(target_pos, 1.0 - exp(-POS_SMOOTH * delta))
	else:
		blend_pos = target_pos

	# Direction-matched cadence so feet match ground travel across forward, strafe, and backpedal.
	var dir_ref := STAND_REF_SPEED
	if moving:
		var dir_n := norm.normalized()
		var lat := absf(dir_n.x)
		var back := maxf(-dir_n.y, 0.0)
		var fwd := maxf(dir_n.y, 0.0)
		var sum := maxf(lat + back + fwd, 0.001)
		dir_ref = (fwd * STAND_REF_SPEED + lat * STRAFE_REF_SPEED + back * BACK_REF_SPEED) / sum
		if crouching:
			dir_ref *= 0.72
		_time_scale = clampf(speed / maxf(dir_ref, 0.5), 0.65, 1.60)
	else:
		_time_scale = 1.0

	_tree.set(&"parameters/locomotion/blend_position", blend_pos)
	_tree.set(&"parameters/rate/scale", _time_scale)
	_tree.advance(maxf(delta, 0.0))

	# Synchronized footstep trigger for directional mocap (two contacts per ~0.92s cycle).
	if moving and grounded:
		var prev_phase := _step_phase
		_step_phase = fposmod(_step_phase + delta * _time_scale / 0.90, 1.0)
		if _step_cooldown <= 0.0:
			if prev_phase < 0.25 and _step_phase >= 0.25:
				_pending_step = 0
				_step_cooldown = 0.14
			elif prev_phase < 0.75 and _step_phase >= 0.75:
				_pending_step = 1
				_step_cooldown = 0.14
	else:
		_step_phase = 0.0


func consume_step() -> int:
	var s := _pending_step
	_pending_step = -1
	return s


func apply_pose(shown_rot: Dictionary, shown_pos: Vector3) -> Vector3:
	if not is_ready() or weight <= 0.001:
		return shown_pos
	var w := smoothstep(0.0, 1.0, weight)
	var out_pos := shown_pos
	for pair in _pairs:
		var s: int = pair[0]
		var d: int = pair[1]
		var bone_name: String = pair[2]
		var src_rest: Transform3D = h._global_rest(_src_skel, s)
		var dst_rest: Transform3D = h._global_rest(_dst, d)
		var src_pose: Transform3D = _src_skel.get_bone_global_pose(s)
		var delta_q := src_pose.basis.get_rotation_quaternion() * src_rest.basis.get_rotation_quaternion().inverse()
		var want_global := Basis(delta_q) * dst_rest.basis
		var parent := _dst.get_bone_parent(d)
		var local_basis := want_global
		if parent >= 0:
			local_basis = _dst.get_bone_global_pose(parent).basis.inverse() * want_global
		var loco_rot := local_basis.get_rotation_quaternion()
		var final_rot := loco_rot
		if w < 0.999:
			final_rot = _dst.get_bone_pose_rotation(d).slerp(loco_rot, w)
		_dst.set_bone_pose_rotation(d, final_rot)
		shown_rot[d] = final_rot
		if bone_name == "pelvis":
			var want_origin := dst_rest.origin + (src_pose.origin - src_rest.origin) * _hip_scale
			var local_origin := want_origin
			if parent >= 0:
				local_origin = _dst.get_bone_global_pose(parent).affine_inverse() * want_origin
			var final_pos := local_origin
			if w < 0.999:
				final_pos = _dst.get_bone_pose_position(d).lerp(local_origin, w)
			_dst.set_bone_pose_position(d, final_pos)
			out_pos = final_pos
	return out_pos


## Layers a compact combat crouch posture onto directional strafe/backpedal mocap so
## crouch-strafing keeps natural directional footwork with forward-bending knees.
func apply_crouch_overlay(crouch_blend: float) -> void:
	var c := clampf(crouch_blend * smoothstep(0.0, 1.0, weight), 0.0, 1.0)
	if c <= 0.001 or _dst == null:
		return
	var pelvis := _dst.find_bone("pelvis")
	var l_ankle := _dst.find_bone("foot_l")
	var r_ankle := _dst.find_bone("foot_r")
	if mini(pelvis, mini(l_ankle, r_ankle)) < 0:
		return
	var parent := _dst.get_bone_parent(pelvis)
	if parent < 0:
		return
	var l_pose := _dst.get_bone_global_pose(l_ankle)
	var r_pose := _dst.get_bone_global_pose(r_ankle)
	var up := h.global_basis.y.normalized()
	var drop := CROUCH_PELVIS_DROP * c
	var down_rig := _dst.global_basis.inverse() * (-up * drop)
	var local_down := _dst.get_bone_global_pose(parent).basis.inverse() * down_rig
	_dst.set_bone_pose_position(pelvis, _dst.get_bone_pose_position(pelvis) + local_down)

	# Keep both feet at their natural ground stride height with forward-pointing knee poles.
	var fwd := (-h.global_basis.z).slide(up).normalized()
	_bend_crouch_leg("l", l_ankle, l_pose, fwd)
	_bend_crouch_leg("r", r_ankle, r_pose, fwd)

	# Slight tactical forward torso lean so upper-body rifle hold stays balanced.
	var s1 := _dst.find_bone("spine_01")
	if s1 >= 0:
		var rig_right := (_dst.global_basis.orthonormalized().inverse() * h.global_basis.x).normalized()
		h._rotate_bone_global(s1, Quaternion(rig_right, -CROUCH_SPINE_LEAN * c))


func _bend_crouch_leg(side: String, ankle: int, pose: Transform3D, fwd: Vector3) -> void:
	var thigh := _dst.find_bone("thigh_" + side)
	var knee := _dst.find_bone("calf_" + side)
	if thigh < 0 or knee < 0:
		return
	var foot_world := _dst.global_transform * pose.origin
	var knee_world := _dst.global_transform * _dst.get_bone_global_pose(knee).origin
	var pole_world := knee_world + fwd * 0.36
	h._reach_limb(thigh, knee, ankle, foot_world, pole_world)
	var cur := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
	h._rotate_bone_global(ankle, pose.basis.get_rotation_quaternion() * cur.inverse())
