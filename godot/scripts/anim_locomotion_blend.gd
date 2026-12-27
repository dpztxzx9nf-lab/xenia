extends RefCounted
## Velocity-driven 8-way rifle strafe & locomotion mocap controller using Godot's
## AnimationTree + AnimationNodeBlendSpace2D.
##
## Sources CC0 1.0 Universal humanoid mocap clips from Mesh2Motion (1-to-1 bone match
## with Xenia's 65-bone Quaternius rig), aligns all directional clips to a common
## stride phase with direction-accurate BlendSpace2D placement, uses a neutral 0-deg
## center stance for glitch-free rapid A-D reversals, and guards against grapevine
## leg crossover and inward knee collapse.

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
const MOVE_START_SPEED := 0.18
const MOVE_STOP_SPEED := 0.10
const MOVE_HOLD_TIME := 0.16
const BLEND_IN_TIME := 0.08
const BLEND_OUT_TIME := 0.14
const POS_SMOOTH := 13.0
const MAX_POS_RATE := 8.4
const RATE_SMOOTH := 14.0
const RATE_MIN := 0.38
const RATE_MAX := 1.55
const CROUCH_PELVIS_DROP := 0.26
const CROUCH_SPINE_LEAN := 0.15
const MIN_FOOT_CLEARANCE_X := 0.045  # Keep L foot on +X side and R foot on -X side (no crossover).

var h: Node3D
var _dst: Skeleton3D
var _src_root: Node
var _src_skel: Skeleton3D
var _anim_player: AnimationPlayer
var _tree: AnimationTree
# Cached per-bone retarget records:
# [src_idx, dst_idx, dst_parent, src_rest_inv_q, dst_rest_basis, is_pelvis, src_rest_orig, dst_rest_orig]
var _pairs: Array = []
var _dst_covered: Dictionary = {}
var _hip_scale := 1.0
var _ready := false

# Cached destination bone indices for zero-allocation per-frame guard & crouch overlay.
var _pelvis_idx := -1
var _pelvis_parent := -1
var _spine1_idx := -1
var _thigh_l := -1
var _calf_l := -1
var _foot_l := -1
var _thigh_r := -1
var _calf_r := -1
var _foot_r := -1

var weight := 0.0
var blend_pos := Vector2.ZERO
var _time_scale := 1.0
var _moving := false
var _move_hold := 0.0
var _step_phase := 0.0
var _step_cooldown := 0.0
var _pending_step := -1  # -1 = none, 0 = left, 1 = right


func _init(human: Node3D) -> void:
	h = human
	_dst = human.get("_dst")
	if _dst == null:
		return
	_setup()


static var _lib: AnimationLibrary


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

	# The clips are only ever played, so everybody shares one set.
	var lib := _lib if _lib else AnimationLibrary.new()
	var loaded := lib.get_animation_list().size()
	for clip_name: String in CLIPS if _lib == null else {}:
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
			# Align all directional clips to a single stride phase:
			# p=0.25 -> Left foot planted, Right foot swinging; p=0.75 -> Right planted, Left swinging.
			# Mesh2Motion's Strafe_right and Walk_Backwards are 180 deg out of phase with
			# Rifle_Walk, Rifle_Run, and Strafe_left, so shift them by half a cycle.
			if clip_name == "Strafe_right" or clip_name == "Walk_Backwards":
				anim = _shift_animation_phase(anim, 0.5)
			anim.loop_mode = Animation.LOOP_LINEAR
			lib.add_animation(clip_name, anim)
			loaded += 1

	if loaded < 4:
		base_root.queue_free()
		_src_root = null
		return

	# Build a neutral 0-deg forward-facing center stance for BlendSpace2D (0,0) from Rifle_Walk's
	# symmetric mid-stance average so rapid A-D reversals crossing center never whip the hips -38 deg.
	if lib.has_animation("Rifle_Walk") and _lib == null:
		var center_anim := _build_neutral_center(lib.get_animation("Rifle_Walk"))
		if center_anim != null:
			lib.add_animation("Combat_Center", center_anim)
	_lib = lib

	if _anim_player.has_animation_library(""):
		_anim_player.remove_animation_library("")
	_anim_player.add_animation_library("", lib)

	# Build AnimationTree with 2D BlendSpace + TimeScale for velocity-driven 8-way locomotion.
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

	var center_clip := "Combat_Center" if lib.has_animation("Combat_Center") else "Rifle_Idle"
	_add_point(bs, center_clip, Vector2(0.0, 0.0), lib)
	_add_point(bs, "Rifle_Walk", Vector2(0.0, 0.48), lib)
	_add_point(bs, "Rifle_Run", Vector2(0.0, 1.0), lib)
	_add_point(bs, "Walk_Backwards", Vector2(0.0, -1.0), lib)
	# Mesh2Motion ground-motion directions:
	# Strafe_left slides the planted foot toward +X (char left) -> body travels RIGHT (+1, 0).
	# Strafe_right slides the planted foot toward -X (char right) -> body travels LEFT (-1, 0).
	_add_point(bs, "Strafe_right", Vector2(-1.0, 0.0), lib)
	_add_point(bs, "Strafe_left", Vector2(1.0, 0.0), lib)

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

	# Pre-cache 1-to-1 bone mapping and rest transforms for zero parent-walk overhead per frame.
	_pairs.clear()
	_dst_covered.clear()
	for d in _dst.get_bone_count():
		var dst_name := _dst.get_bone_name(d)
		var s := _src_skel.find_bone(dst_name)
		if s < 0:
			s = _src_skel.find_bone(dst_name.to_lower())
		if s >= 0:
			var src_rest := _src_skel.get_bone_global_rest(s)
			var dst_rest := _dst.get_bone_global_rest(d)
			var dst_parent := _dst.get_bone_parent(d)
			var src_rest_inv_q := src_rest.basis.get_rotation_quaternion().inverse()
			var is_pelvis := dst_name == "pelvis"
			_pairs.append([s, d, dst_parent, src_rest_inv_q, dst_rest.basis, is_pelvis, src_rest.origin, dst_rest.origin])
			_dst_covered[d] = true

	var src_hip_idx := _src_skel.find_bone("pelvis")
	_pelvis_idx = _dst.find_bone("pelvis")
	if src_hip_idx >= 0 and _pelvis_idx >= 0:
		var src_hip := _src_skel.get_bone_global_rest(src_hip_idx).origin.y
		var dst_hip := _dst.get_bone_global_rest(_pelvis_idx).origin.y
		_hip_scale = dst_hip / maxf(src_hip, 0.001)
		_pelvis_parent = _dst.get_bone_parent(_pelvis_idx)

	_spine1_idx = _dst.find_bone("spine_01")
	_thigh_l = _dst.find_bone("thigh_l")
	_calf_l = _dst.find_bone("calf_l")
	_foot_l = _dst.find_bone("foot_l")
	_thigh_r = _dst.find_bone("thigh_r")
	_calf_r = _dst.find_bone("calf_r")
	_foot_r = _dst.find_bone("foot_r")

	_ready = _pairs.size() >= 20


## Returns a phase-shifted copy of a looping Animation by `phase_offset` in [0, 1).
static func _shift_animation_phase(src: Animation, phase_offset: float) -> Animation:
	var length := src.length
	if length <= 0.001:
		return src
	var shift := fposmod(phase_offset, 1.0) * length
	var out := Animation.new()
	out.length = length
	out.step = src.step
	out.loop_mode = Animation.LOOP_LINEAR
	for ti in src.get_track_count():
		var ttype := src.track_get_type(ti)
		var out_ti := out.add_track(ttype)
		out.track_set_path(out_ti, src.track_get_path(ti))
		out.track_set_interpolation_type(out_ti, src.track_get_interpolation_type(ti))
		out.track_set_interpolation_loop_wrap(out_ti, true)
		var count := src.track_get_key_count(ti)
		if count <= 0:
			continue
		# Sample uniformly at original key density so wrap-around at t=0 / t=length is seamless.
		var samples := maxi(count, 16)
		for k in samples + 1:
			var t_out := length * (float(k) / float(samples))
			var t_src := fposmod(t_out + shift, length)
			match ttype:
				Animation.TYPE_POSITION_3D:
					out.position_track_insert_key(out_ti, t_out, src.position_track_interpolate(ti, t_src))
				Animation.TYPE_ROTATION_3D:
					out.rotation_track_insert_key(out_ti, t_out, src.rotation_track_interpolate(ti, t_src))
				Animation.TYPE_SCALE_3D:
					out.scale_track_insert_key(out_ti, t_out, src.scale_track_interpolate(ti, t_src))
				_:
					out.track_insert_key(out_ti, t_out, src.track_get_key_value(ti, k % count))
	return out


## Synthesizes a symmetric, 0-deg pelvis-yaw standing center pose by averaging the two
## opposite mid-stance frames (p=0.25 and p=0.75) of Rifle_Walk.
static func _build_neutral_center(walk: Animation) -> Animation:
	var length := walk.length
	if length <= 0.001:
		return null
	var t_a := length * 0.25
	var t_b := length * 0.75
	var out := Animation.new()
	out.length = 1.0
	out.loop_mode = Animation.LOOP_LINEAR
	for ti in walk.get_track_count():
		var ttype := walk.track_get_type(ti)
		if ttype != Animation.TYPE_POSITION_3D and ttype != Animation.TYPE_ROTATION_3D and ttype != Animation.TYPE_SCALE_3D:
			continue
		var out_ti := out.add_track(ttype)
		out.track_set_path(out_ti, walk.track_get_path(ti))
		out.track_set_interpolation_type(out_ti, Animation.INTERPOLATION_LINEAR)
		match ttype:
			Animation.TYPE_POSITION_3D:
				var p := walk.position_track_interpolate(ti, t_a).lerp(walk.position_track_interpolate(ti, t_b), 0.5)
				out.position_track_insert_key(out_ti, 0.0, p)
				out.position_track_insert_key(out_ti, 1.0, p)
			Animation.TYPE_ROTATION_3D:
				var qa := walk.rotation_track_interpolate(ti, t_a)
				var qb := walk.rotation_track_interpolate(ti, t_b)
				if qa.dot(qb) < 0.0:
					qb = -qb
				var q := qa.slerp(qb, 0.5).normalized()
				out.rotation_track_insert_key(out_ti, 0.0, q)
				out.rotation_track_insert_key(out_ti, 1.0, q)
			Animation.TYPE_SCALE_3D:
				var s := walk.scale_track_interpolate(ti, t_a).lerp(walk.scale_track_interpolate(ti, t_b), 0.5)
				out.scale_track_insert_key(out_ti, 0.0, s)
				out.scale_track_insert_key(out_ti, 1.0, s)
	return out


func _add_point(bs: AnimationNodeBlendSpace2D, clip_name: String, pos: Vector2, lib: AnimationLibrary) -> void:
	if not lib.has_animation(clip_name):
		return
	var node := AnimationNodeAnimation.new()
	node.animation = StringName(clip_name)
	bs.add_blend_point(node, pos, -1, StringName(clip_name))


func is_ready() -> bool:
	return _ready and _tree != null and _src_skel != null


func covers_bone(dst_idx: int) -> bool:
	return _dst_covered.has(dst_idx)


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
		_moving = false
		_move_hold = 0.0
		return

	# Clean movement hysteresis + brief reversal hold so rapid A-D pro jiggle-strafes
	# never drop out to Idle_Loop mid-reversal.
	var move_thresh := MOVE_STOP_SPEED if _moving else MOVE_START_SPEED
	if speed > move_thresh:
		_moving = true
		_move_hold = MOVE_HOLD_TIME
	else:
		_move_hold = maxf(0.0, _move_hold - delta)
		if _move_hold <= 0.0:
			_moving = false

	var ref_speed := CROUCH_REF_SPEED if crouching else STAND_REF_SPEED
	var norm := Vector2(local_move.x / ref_speed, local_move.y / ref_speed)
	if norm.length() > 1.0:
		norm = norm.normalized()

	var active_move := _moving and grounded and not sprinting and not blocked
	var lateral_or_back := active_move and (absf(norm.x) > 0.16 or norm.y < -0.12)
	# Engage BlendSpace2D for all grounded moving rifle locomotion, any strafe/backpedal,
	# or crouched movement. When standing still, hand back cleanly to Idle_Loop + Foot IK + Turn-in-Place.
	var want_active := active_move and (has_long_gun or lateral_or_back or crouching)

	var target_w := 1.0 if want_active else 0.0
	var ramp := delta / (BLEND_IN_TIME if target_w > weight else BLEND_OUT_TIME)
	weight = move_toward(weight, target_w, maxf(ramp, 0.0))

	if weight <= 0.001:
		blend_pos = blend_pos.lerp(Vector2.ZERO, 1.0 - exp(-POS_SMOOTH * maxf(delta, 0.0)))
		if blend_pos.length_squared() < 0.0004:
			blend_pos = Vector2.ZERO
		return

	var target_pos := norm if speed > MOVE_STOP_SPEED else Vector2.ZERO
	if delta > 0.0:
		# Exponential smoothing + velocity cap keeps rapid A-D flips snappy without 1-frame pose pops.
		var exp_pos := blend_pos.lerp(target_pos, 1.0 - exp(-POS_SMOOTH * delta))
		var step_vec := exp_pos - blend_pos
		var max_step := MAX_POS_RATE * delta
		if step_vec.length() > max_step:
			exp_pos = blend_pos + step_vec.normalized() * max_step
		blend_pos = exp_pos
	else:
		blend_pos = target_pos

	# Direction-matched cadence so feet match ground travel across forward, strafe, and backpedal.
	var want_rate := 0.85
	if speed > MOVE_STOP_SPEED and norm.length_squared() > 0.0004:
		var dir_n := norm.normalized()
		var lat := absf(dir_n.x)
		var back := maxf(-dir_n.y, 0.0)
		var fwd := maxf(dir_n.y, 0.0)
		var sum := maxf(lat + back + fwd, 0.001)
		var dir_ref := (fwd * STAND_REF_SPEED + lat * STRAFE_REF_SPEED + back * BACK_REF_SPEED) / sum
		if crouching:
			dir_ref *= 0.72
		want_rate = clampf(speed / maxf(dir_ref, 0.5), RATE_MIN, RATE_MAX)
	if delta > 0.0:
		_time_scale = lerpf(_time_scale, want_rate, 1.0 - exp(-RATE_SMOOTH * delta))
	else:
		_time_scale = want_rate

	_tree.set(&"parameters/locomotion/blend_position", blend_pos)
	_tree.set(&"parameters/rate/scale", _time_scale)
	_tree.advance(maxf(delta, 0.0))

	# Synchronized footstep trigger for directional mocap (two contacts per ~0.92s cycle).
	if speed > MOVE_STOP_SPEED and grounded:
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
		var parent: int = pair[2]
		var src_rest_inv_q: Quaternion = pair[3]
		var dst_rest_basis: Basis = pair[4]
		var is_pelvis: bool = pair[5]
		var src_pose: Transform3D = _src_skel.get_bone_global_pose(s)
		var delta_q := src_pose.basis.get_rotation_quaternion() * src_rest_inv_q
		var want_global := Basis(delta_q) * dst_rest_basis
		var local_basis := want_global
		if parent >= 0:
			local_basis = _dst.get_bone_global_pose(parent).basis.inverse() * want_global
		var loco_rot := local_basis.get_rotation_quaternion()
		var final_rot := loco_rot
		if w < 0.999:
			final_rot = _dst.get_bone_pose_rotation(d).slerp(loco_rot, w)
		_dst.set_bone_pose_rotation(d, final_rot)
		shown_rot[d] = final_rot
		if is_pelvis:
			var src_rest_orig: Vector3 = pair[6]
			var dst_rest_orig: Vector3 = pair[7]
			var want_origin := dst_rest_orig + (src_pose.origin - src_rest_orig) * _hip_scale
			var local_origin := want_origin
			if parent >= 0:
				local_origin = _dst.get_bone_global_pose(parent).affine_inverse() * want_origin
			var final_pos := local_origin
			if w < 0.999:
				final_pos = _dst.get_bone_pose_position(d).lerp(local_origin, w)
			_dst.set_bone_pose_position(d, final_pos)
			out_pos = final_pos

	# Prevent grapevine leg crossover & inward/backward knee collapse during lateral/diagonal strafes.
	if w > 0.05:
		_guard_strafe_legs(w)
	return out_pos


## Keeps each foot on its own side of the pelvis centerline during sideways/diagonal strafes
## and ensures both knees bend anatomically forward/outward rather than scissoring or twisting.
func _guard_strafe_legs(w: float) -> void:
	if _thigh_l < 0 or _calf_l < 0 or _foot_l < 0 or _thigh_r < 0 or _calf_r < 0 or _foot_r < 0:
		return
	var pel_x := _dst.get_bone_global_pose(_pelvis_idx).origin.x if _pelvis_idx >= 0 else 0.0
	var sk_xf := _dst.global_transform
	var body_up := h.global_basis.y.normalized()
	var body_fwd := (-h.global_basis.z).slide(body_up).normalized()
	var body_right := h.global_basis.x.slide(body_up).normalized()

	# Left leg: skeleton +X is character's left. Keep foot_l.x >= pel_x + MIN_FOOT_CLEARANCE_X.
	_guard_single_leg(_thigh_l, _calf_l, _foot_l, pel_x + MIN_FOOT_CLEARANCE_X, 1.0, sk_xf, body_fwd, -body_right, w)
	# Right leg: skeleton -X is character's right. Keep foot_r.x <= pel_x - MIN_FOOT_CLEARANCE_X.
	_guard_single_leg(_thigh_r, _calf_r, _foot_r, pel_x - MIN_FOOT_CLEARANCE_X, -1.0, sk_xf, body_fwd, body_right, w)


func _guard_single_leg(
	thigh: int,
	calf: int,
	foot: int,
	min_x_bound: float,
	side_sign: float,
	sk_xf: Transform3D,
	body_fwd: Vector3,
	outward_world: Vector3,
	w: float
) -> void:
	var t_pos := _dst.get_bone_global_pose(thigh).origin
	var c_pos := _dst.get_bone_global_pose(calf).origin
	var f_xf := _dst.get_bone_global_pose(foot)
	var f_pos := f_xf.origin

	# Smooth continuous blend weight so the guard never snaps on/off across frames.
	var cross_depth := (min_x_bound - f_pos.x) if side_sign > 0.0 else (f_pos.x - min_x_bound)
	var cross_w := smoothstep(-0.04, 0.04, cross_depth)
	var mid := t_pos.lerp(f_pos, 0.5)
	var knee_off := c_pos - mid
	# In skeleton space +Z is character forward. Guard smoothly against backward or inward knee collapse.
	var back_w := 1.0 - smoothstep(0.01, 0.05, knee_off.z)
	var inward_depth := (-knee_off.x) if side_sign > 0.0 else knee_off.x
	var inward_w := smoothstep(0.025, 0.065, inward_depth)
	var fix_w := maxf(cross_w, maxf(back_w, inward_w)) * w
	if fix_w <= 0.001:
		return

	var pre_thigh_q := _dst.get_bone_pose_rotation(thigh)
	var pre_calf_q := _dst.get_bone_pose_rotation(calf)
	var pre_foot_q := f_xf.basis.get_rotation_quaternion()

	var target_skel := f_pos
	if cross_depth > 0.0:
		target_skel.x = lerpf(f_pos.x, min_x_bound, w)
	var target_world := sk_xf * target_skel
	var thigh_world := sk_xf * t_pos
	var pole_world := thigh_world.lerp(target_world, 0.5) + body_fwd * 0.58 + outward_world * 0.05
	h._reach_limb(thigh, calf, foot, target_world, pole_world)
	if fix_w < 0.999:
		_dst.set_bone_pose_rotation(thigh, pre_thigh_q.slerp(_dst.get_bone_pose_rotation(thigh), fix_w))
		_dst.set_bone_pose_rotation(calf, pre_calf_q.slerp(_dst.get_bone_pose_rotation(calf), fix_w))
	var cur_foot_q := _dst.get_bone_global_pose(foot).basis.get_rotation_quaternion()
	h._rotate_bone_global(foot, pre_foot_q * cur_foot_q.inverse())


## Layers a compact combat crouch posture onto directional strafe/backpedal mocap so
## crouch-strafing keeps natural directional footwork with outward-forward knees (no knock-knee pinch).
func apply_crouch_overlay(crouch_blend: float) -> void:
	var c := clampf(crouch_blend * smoothstep(0.0, 1.0, weight), 0.0, 1.0)
	if c <= 0.001 or _dst == null:
		return
	if _pelvis_idx < 0 or _pelvis_parent < 0 or _foot_l < 0 or _foot_r < 0:
		return
	var l_pose := _dst.get_bone_global_pose(_foot_l)
	var r_pose := _dst.get_bone_global_pose(_foot_r)
	var up := h.global_basis.y.normalized()
	var drop := CROUCH_PELVIS_DROP * c
	var down_rig := _dst.global_basis.inverse() * (-up * drop)
	var local_down := _dst.get_bone_global_pose(_pelvis_parent).basis.inverse() * down_rig
	_dst.set_bone_pose_position(_pelvis_idx, _dst.get_bone_pose_position(_pelvis_idx) + local_down)

	var fwd := (-h.global_basis.z).slide(up).normalized()
	var right := h.global_basis.x.slide(up).normalized()
	_bend_crouch_leg(_thigh_l, _calf_l, _foot_l, l_pose, fwd, -right)
	_bend_crouch_leg(_thigh_r, _calf_r, _foot_r, r_pose, fwd, right)

	if _spine1_idx >= 0:
		var rig_right := (_dst.global_basis.orthonormalized().inverse() * right).normalized()
		h._rotate_bone_global(_spine1_idx, Quaternion(rig_right, -CROUCH_SPINE_LEAN * c))


func _bend_crouch_leg(thigh: int, knee: int, ankle: int, pose: Transform3D, fwd: Vector3, outward: Vector3) -> void:
	if thigh < 0 or knee < 0:
		return
	var sk_xf := _dst.global_transform
	var foot_world := sk_xf * pose.origin
	var thigh_world := sk_xf * _dst.get_bone_global_pose(thigh).origin
	var pole_world := thigh_world.lerp(foot_world, 0.5) + fwd * 0.55 + outward * 0.04
	h._reach_limb(thigh, knee, ankle, foot_world, pole_world)
	var cur := _dst.get_bone_global_pose(ankle).basis.get_rotation_quaternion()
	h._rotate_bone_global(ankle, pose.basis.get_rotation_quaternion() * cur.inverse())
