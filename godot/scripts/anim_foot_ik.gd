extends RefCounted
## Grounded slope and stair Foot IK for player and humanoid characters (mockup_human.gd).
## Raycasts downward under each foot against world ground geometry (layer 1), smoothly drops
## the pelvis to the lower foot so the downhill leg never stretches or floats, bends the
## uphill knee with an anatomical forward knee pole (preventing backward hyper-extension),
## and subtly aligns each ankle's pitch and roll to the ground normal. On the move the feet
## follow the slope the body stands on instead, which needs no rays for the local player.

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
const FOLLOW_TIME := 0.15  # Seconds to change between the ground under each foot and the slope.
# People running uphill set each foot down further ahead of the hips and leave it sooner, and
# downhill the other way round. Meters for each unit of slope, and the most of it.
const HILL_STEP := 0.42
const HILL_STEP_MOST := 0.24
const HILL_DROP := 0.10  # Meters the hips sink for each unit of slope, to keep the knees bent.
const DROP_TIME := 0.045
const STRIDE_DROP := 0.34  # The most they sink to reach a foot left behind.

const FootPlant := preload("res://scripts/foot_plant.gd")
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
var _hill := Vector3.ZERO  # How far the steps are moved up the slope.
var _along := 0.0  # 1 while travelling straight up or down the slope, 0 across it.
var climb := 0.0  # The slope the body runs up, or below 0 down: meters of height for each ahead.
var _follow := 0.0  # 1 while the feet follow the slope.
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
	_hill = Vector3.ZERO
	climb = 0.0
	_has_origin = false


func apply(delta: float) -> void:
	if sk == null or h == null or not h.is_inside_tree():
		return
	if _thigh[0] < 0 or _thigh[1] < 0 or _calf[0] < 0 or _calf[1] < 0 or _foot[0] < 0 or _foot[1] < 0:
		return
	# A sprint leans the body. The ground under it does not lean.
	var stands: Node3D = h.bearer()
	var basis := (stands if stands else h).global_basis.orthonormalized()
	var up := basis.y
	var body_fwd := (-basis.z).slide(up)
	if body_fwd.length_squared() < 0.0004:
		body_fwd = -basis.z
	else:
		body_fwd = body_fwd.normalized()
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
	if absf(_pelvis_drop) < 0.002 and _hill.length() < 0.002 and absf(_offsets[0]) < 0.002 and absf(_offsets[1]) < 0.002 		and _normals[0].dot(up) > 0.999 and _normals[1].dot(up) > 0.999:
		return

	var pre_foot_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var pre_ball_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for i in 2:
		pre_foot_pos[i] = _bone_world(_foot[i])
		pre_ball_pos[i] = _bone_world(_ball[i]) if _ball[i] >= 0 else (pre_foot_pos[i] + body_fwd * 0.14)

	var applied_drop: float = _pelvis_drop * _weight
	if absf(applied_drop) > 0.0005:
		h._lift_pelvis(applied_drop)
		var rifle: Node3D = h.get("_rifle")
		if rifle != null and rifle.visible:
			rifle.global_position += up * applied_drop

	var rig_inv := sk.global_basis.orthonormalized().inverse()
	var rig_up := (rig_inv * up).normalized()

	for i in 2:
		var target: Vector3 = pre_foot_pos[i] + up * (_offsets[i] * _weight) + _hill * _weight
		# The knee keeps facing the way it does, and so does the sole.
		var above := sk.get_bone_global_pose(sk.get_bone_parent(_thigh[i])).basis.get_rotation_quaternion()
		FootPlant.bend(sk, _thigh[i], _calf[i], _foot[i], sk.to_local(target), above, Vector3.ZERO, 1.0, lerpf(FootPlant.FULL_REACH, FootPlant.RUN_REACH, _follow))
		var foot_fwd := (pre_ball_pos[i] - pre_foot_pos[i]).slide(up)
		foot_fwd = foot_fwd.normalized() if foot_fwd.length_squared() > 0.0004 else body_fwd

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
	var travelled := origin - _last_origin if _has_origin else Vector3.ZERO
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
		_rest_hill(off_alpha)
		for i in 2:
			_offsets[i] = lerpf(_offsets[i], 0.0, off_alpha)
			_normals[i] = _normals[i].lerp(up, norm_alpha).normalized()
		_pelvis_drop = lerpf(_pelvis_drop, 0.0, pelv_alpha)
		return

	var walker := h.bearer() as CharacterBody3D
	var moving := _strides()
	_follow = move_toward(_follow, 1.0 if moving else 0.0, dt / FOLLOW_TIME)
	if moving:
		var slope := up
		if walker == null:
			slope = _ground_normal(origin, up)
		elif walker.is_on_floor():
			slope = walker.get_floor_normal()
		if slope.dot(up) < MIN_NORMAL_DOT:
			slope = up
		for i in 2:
			_normals[i] = _normals[i].lerp(slope, norm_alpha).normalized()
		var lie := (_normals[0] + _normals[1]).normalized()
		# Someone crossing the slope steps along it on the level.
		var going := (walker.velocity if walker else travelled).slide(up).normalized().dot(lie.slide(up).normalized())
		_along = lerpf(_along, going * going, off_alpha)
		_hill = (-lie.slide(up) / lie.dot(up) * HILL_STEP).limit_length(HILL_STEP_MOST) * _follow * _along
		var facing := (-h.global_basis.z).slide(up).normalized()
		climb = -lie.dot(facing) / lie.dot(up) * _follow
		var steep := lie.slide(up).length() / lie.dot(up)
		var drop := steep * HILL_DROP * _along
		for i in 2:
			var out := (_bone_world(_foot[i]) - origin).slide(up) + _hill
			_offsets[i] = lerpf(_offsets[i], -out.dot(_normals[i]) / _normals[i].dot(up), lerpf(off_alpha, 1.0, _follow))
			drop = maxf(drop, _needed_drop(i, up))
		_pelvis_drop = lerpf(_pelvis_drop, -minf(drop, STRIDE_DROP), 1.0 - exp(-dt / DROP_TIME))
		return
	_rest_hill(off_alpha)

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


## The slope another player stands on. Their body is only drawn here, so nothing else has felt it.
func _ground_normal(origin: Vector3, up: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(origin + up * RAY_UP, origin - up * RAY_DOWN, GROUND_MASK, _exclude_rids())
	var hit := h.get_world_3d().direct_space_state.intersect_ray(query)
	return hit["normal"] if not hit.is_empty() else up


func _rest_hill(share: float) -> void:
	_hill = _hill.lerp(Vector3.ZERO, share)
	climb = lerpf(climb, 0.0, share)


## How far the hips must sink for this leg to reach the ground with its knee still bent.
func _needed_drop(i: int, up: Vector3) -> float:
	var hip := _bone_world(_thigh[i])
	var goal := _bone_world(_foot[i]) + up * _offsets[i] + _hill
	var room := (_bone_world(_calf[i]) - hip).length() + (_bone_world(_foot[i]) - _bone_world(_calf[i])).length()
	room *= FootPlant.RUN_REACH
	var flat := (goal - hip).slide(up).length()
	return (hip - goal).dot(up) - sqrt(maxf(room * room - flat * flat, 0.0))


func _should_run(origin: Vector3) -> bool:
	if h.get("_downed") == true or float(h.get("_getup_left")) > 0.0:
		return false
	if h.get("_player_grounded") != true:
		return false
	if h.get("carrier") != null:
		return false  # Its floor is flat, and gone before a ray finds it.
	if float(h.get("_move_tech_weight")) > 0.01 or h._is_mocap_move_tech():
		return false
	if str(h.get("pose_clip")) != "" or h.rotation.x < (-0.2 if _strides() else -0.05):
		return false
	if float(h.get("_hit_left")) > 0.0 or float(h.get("_kick_at")) >= 0.0:
		return false
	if str(h.get("_clip")) in ["Driving_Loop", "Sitting_Idle_Loop"]:
		return false
	var parent: Node3D = h.bearer()
	if _strides() and not parent is CharacterBody3D and h.get("_player_stance") != true:
		return false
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


func _strides() -> bool:
	return float(h.get("_player_pace")) > ACTIVE_MOVE_CUTOFF_SPEED


func _exclude_rids() -> Array[RID]:
	var out: Array[RID] = []
	if h is CollisionObject3D:
		out.append((h as CollisionObject3D).get_rid())
	var parent: Node3D = h.bearer()
	if parent is CollisionObject3D:
		out.append((parent as CollisionObject3D).get_rid())
	return out


func _bone_world(idx: int) -> Vector3:
	return sk.to_global(sk.get_bone_global_pose(idx).origin)
