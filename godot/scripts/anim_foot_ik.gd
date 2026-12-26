extends RefCounted
## Grounded slope and stair Foot IK for player and humanoid characters (mockup_human.gd).
## Raycasts downward under each foot against world ground geometry (layer 1), smoothly drops
## the pelvis to the lower foot so the downhill leg never stretches or floats, bends the
## uphill knee with an anatomical forward knee pole (preventing backward hyper-extension),
## and subtly aligns each ankle's pitch and roll to the ground normal.

const GROUND_MASK := 1
const RAY_UP := 0.55
const RAY_DOWN := 0.65
const MAX_DROP := 0.45
const MAX_RISE := 0.45
const MAX_PELVIS_DROP := 0.44
const MAX_PELVIS_RISE := 0.06
const MIN_NORMAL_DOT := 0.615  # ~52 deg max walkable slope normal
const MAX_ANKLE_PITCH := deg_to_rad(28.0)
const MAX_ANKLE_ROLL := deg_to_rad(16.0)
const TAN_MAX_PITCH := tan(MAX_ANKLE_PITCH)
const TAN_MAX_ROLL := tan(MAX_ANKLE_ROLL)

const OFFSET_SMOOTH := 18.0
const NORMAL_SMOOTH := 14.0
const PELVIS_SMOOTH := 16.0
const BLEND_IN_TIME := 0.12
const BLEND_OUT_TIME := 0.10
const MAX_IK_DIST := 28.0
const TELEPORT_DIST := 1.5
const ACTIVE_MOVE_CUTOFF_SPEED := 1.35
const LOCO_CUTOFF_WEIGHT := 0.25

const SIDES: Array[String] = ["l", "r"]

var h: Node3D
var sk: Skeleton3D
var _thigh: Array[int] = [-1, -1]
var _calf: Array[int] = [-1, -1]
var _foot: Array[int] = [-1, -1]
var _ball: Array[int] = [-1, -1]
var _foot_rest_y: Array[float] = [0.095, 0.095]

var _weight := 0.0
var _offsets: Array[float] = [0.0, 0.0]
var _normals: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _pelvis_drop := 0.0
var _last_origin := Vector3.ZERO
var _has_origin := false
var _last_frame := -1


func _init(human: Node3D) -> void:
	h = human
	sk = human.get("_dst")
	if sk == null:
		return
	for i in 2:
		var side: String = SIDES[i]
		_thigh[i] = sk.find_bone("thigh_" + side)
		_calf[i] = sk.find_bone("calf_" + side)
		_foot[i] = sk.find_bone("foot_" + side)
		_ball[i] = sk.find_bone("ball_" + side)
		if _foot[i] >= 0:
			var rest_xf: Transform3D = sk.get_bone_global_rest(_foot[i])
			_foot_rest_y[i] = maxf(rest_xf.origin.y, 0.04)


func reset() -> void:
	_weight = 0.0
	_offsets = [0.0, 0.0]
	_normals = [Vector3.UP, Vector3.UP]
	_pelvis_drop = 0.0
	_has_origin = false


func apply(delta: float) -> void:
	if sk == null or h == null or not h.is_inside_tree():
		return
	if _thigh[0] < 0 or _thigh[1] < 0 or _calf[0] < 0 or _calf[1] < 0 or _foot[0] < 0 or _foot[1] < 0:
		return
	var basis := h.global_basis.orthonormalized()
	var up := basis.y
	var body_fwd := (-basis.z).slide(up)
	if body_fwd.length_squared() < 0.0004:
		body_fwd = -basis.z
	else:
		body_fwd = body_fwd.normalized()
	var body_right := body_fwd.cross(up).normalized()
	var origin := h.global_position

	# Advance sampling and smoothing only once per process frame (remote players may be posed twice).
	var frame := Engine.get_process_frames()
	if frame != _last_frame:
		_last_frame = frame
		_sample_and_smooth(delta, origin, up)

	# Lying or flying, the feet point backwards and so would the knees. Let go at once.
	if float(h.get("_move_tech_weight")) > 0.01 and str(h.get("_move_tech_kind")) in ["dive", "prone"]:
		_weight = 0.0

	if _weight <= 0.001:
		return

	# Skip bone writes when standing on completely flat ground with zero offset.
	if absf(_pelvis_drop) < 0.002 and absf(_offsets[0]) < 0.002 and absf(_offsets[1]) < 0.002 		and _normals[0].dot(up) > 0.999 and _normals[1].dot(up) > 0.999:
		return

	var pre_foot_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var pre_ball_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var pre_foot_rot: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
	for i in 2:
		pre_foot_pos[i] = _bone_world(_foot[i])
		pre_ball_pos[i] = _bone_world(_ball[i]) if _ball[i] >= 0 else (pre_foot_pos[i] + body_fwd * 0.14)
		pre_foot_rot[i] = sk.get_bone_global_pose(_foot[i]).basis.get_rotation_quaternion()

	var applied_drop: float = _pelvis_drop * _weight
	if absf(applied_drop) > 0.0005:
		h._lift_pelvis(applied_drop)
		var rifle: Node3D = h.get("_rifle")
		if rifle != null and rifle.visible:
			rifle.global_position += up * applied_drop

	var rig_inv := sk.global_basis.orthonormalized().inverse()
	var rig_up := (rig_inv * up).normalized()

	for i in 2:
		var target: Vector3 = pre_foot_pos[i] + up * (_offsets[i] * _weight)
		var thigh_pos := _bone_world(_thigh[i])

		# Anatomical knee pole strictly in front of the leg so knees never hyper-extend backward.
		var foot_fwd := (pre_ball_pos[i] - pre_foot_pos[i]).slide(up)
		if foot_fwd.length_squared() > 0.0004:
			foot_fwd = foot_fwd.normalized()
		else:
			foot_fwd = body_fwd
		var knee_fwd := foot_fwd.lerp(body_fwd, 0.30).slide(up)
		if knee_fwd.length_squared() < 0.0004:
			knee_fwd = body_fwd
		else:
			knee_fwd = knee_fwd.normalized()
		var side_sign := -1.0 if i == 0 else 1.0
		var pole := thigh_pos.lerp(target, 0.5) + knee_fwd * 0.65 + body_right * (side_sign * 0.06)

		h._reach_limb(_thigh[i], _calf[i], _foot[i], target, pole)

		# Keep the foot's animation orientation, then subtly align sole pitch/roll to ground normal.
		var cur_q := sk.get_bone_global_pose(_foot[i]).basis.get_rotation_quaternion()
		h._rotate_bone_global(_foot[i], pre_foot_rot[i] * cur_q.inverse())

		var anim_lift: float = (pre_foot_pos[i] - origin).dot(up) - _foot_rest_y[i]
		var contact_w := 1.0 - smoothstep(0.03, 0.11, anim_lift)
		var align_w := _weight * contact_w
		if align_w > 0.001:
			var n: Vector3 = _normals[i]
			var foot_right := foot_fwd.cross(up).normalized()
			var n_up := maxf(n.dot(up), 0.15)
			var tan_pitch := clampf(n.dot(foot_fwd) / n_up, -TAN_MAX_PITCH, TAN_MAX_PITCH)
			var tan_roll := clampf(n.dot(foot_right) / n_up, -TAN_MAX_ROLL, TAN_MAX_ROLL)
			var clamped_n := (up + foot_fwd * tan_pitch + foot_right * tan_roll).normalized()
			var rig_n := (rig_inv * clamped_n).normalized()
			var rig_tilt := Quaternion(rig_up, rig_n)
			h._rotate_bone_global(_foot[i], Quaternion.IDENTITY.slerp(rig_tilt, align_w))


func _sample_and_smooth(delta: float, origin: Vector3, up: Vector3) -> void:
	if _has_origin and origin.distance_to(_last_origin) > TELEPORT_DIST:
		_offsets = [0.0, 0.0]
		_normals = [up, up]
		_pelvis_drop = 0.0
	_last_origin = origin
	_has_origin = true

	var active := _should_run(origin)
	var rate := delta / (BLEND_IN_TIME if active else BLEND_OUT_TIME)
	_weight = move_toward(_weight, 1.0 if active else 0.0, rate)

	var dt := maxf(delta, 0.0001)
	var off_alpha := 1.0 - exp(-OFFSET_SMOOTH * dt)
	var norm_alpha := 1.0 - exp(-NORMAL_SMOOTH * dt)
	var pelv_alpha := 1.0 - exp(-PELVIS_SMOOTH * dt)

	if not active:
		for i in 2:
			_offsets[i] = lerpf(_offsets[i], 0.0, off_alpha)
			_normals[i] = _normals[i].lerp(up, norm_alpha).normalized()
		_pelvis_drop = lerpf(_pelvis_drop, 0.0, pelv_alpha)
		return

	var world := h.get_world_3d()
	if world == null or world.direct_space_state == null:
		return
	var space := world.direct_space_state
	var exclude := _exclude_rids()

	var raw_offsets: Array[float] = [0.0, 0.0]
	var raw_normals: Array[Vector3] = [up, up]
	var any_hit := false

	for i in 2:
		var foot_pos := _bone_world(_foot[i])
		var probe := foot_pos
		if _ball[i] >= 0:
			probe = foot_pos.lerp(_bone_world(_ball[i]), 0.35)
		var from := probe + up * RAY_UP
		var to := probe - up * RAY_DOWN
		var query := PhysicsRayQueryParameters3D.create(from, to, GROUND_MASK, exclude)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			var hit_normal: Vector3 = hit["normal"]
			if hit_normal.dot(up) >= MIN_NORMAL_DOT:
				var hit_pos: Vector3 = hit["position"]
				raw_offsets[i] = clampf((hit_pos - origin).dot(up), -MAX_DROP, MAX_RISE)
				raw_normals[i] = hit_normal.normalized()
				any_hit = true

	if not any_hit:
		for i in 2:
			_offsets[i] = lerpf(_offsets[i], 0.0, off_alpha)
			_normals[i] = _normals[i].lerp(up, norm_alpha).normalized()
		_pelvis_drop = lerpf(_pelvis_drop, 0.0, pelv_alpha)
		return

	for i in 2:
		_offsets[i] = lerpf(_offsets[i], raw_offsets[i], off_alpha)
		_normals[i] = _normals[i].lerp(raw_normals[i], norm_alpha).normalized()

	var want_pelvis := clampf(minf(_offsets[0], _offsets[1]), -MAX_PELVIS_DROP, MAX_PELVIS_RISE)
	_pelvis_drop = lerpf(_pelvis_drop, want_pelvis, pelv_alpha)


func _should_run(origin: Vector3) -> bool:
	if h.get("_downed") == true or float(h.get("_getup_left")) > 0.0:
		return false
	if h.get("_player_grounded") != true:
		return false
	if float(h.get("_move_tech_weight")) > 0.01 or h._is_mocap_move_tech():
		return false
	if str(h.get("pose_clip")) != "" or h.rotation.x < -0.05:
		return false
	if float(h.get("_hit_left")) > 0.0 or float(h.get("_kick_at")) >= 0.0:
		return false
	if float(h.get("_player_pace")) > ACTIVE_MOVE_CUTOFF_SPEED:
		return false
	if h.has_method("get_locomotion_weight") and float(h.call("get_locomotion_weight")) > LOCO_CUTOFF_WEIGHT:
		return false
	if str(h.get("_clip")) in ["Sprint_Loop", "Driving_Loop", "Sitting_Idle_Loop"]:
		return false
	var parent := h.get_parent()
	if parent != null:
		var ride: Variant = parent.get("ride_vehicle")
		if ride != null and is_instance_valid(ride):
			return false
		if parent.get("_seated") == true:
			return false
	# Skip raycasts for distant remote players and NPCs.
	var vp := h.get_viewport()
	if vp != null:
		var cam := vp.get_camera_3d()
		if cam != null and cam.global_position.distance_squared_to(origin) > MAX_IK_DIST * MAX_IK_DIST:
			return false
	return true


func _exclude_rids() -> Array[RID]:
	var out: Array[RID] = []
	if h is CollisionObject3D:
		out.append((h as CollisionObject3D).get_rid())
	var parent := h.get_parent()
	if parent is CollisionObject3D:
		out.append((parent as CollisionObject3D).get_rid())
	return out


func _bone_world(idx: int) -> Vector3:
	return sk.to_global(sk.get_bone_global_pose(idx).origin)
