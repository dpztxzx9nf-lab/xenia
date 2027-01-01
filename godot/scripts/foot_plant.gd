extends RefCounted
## Keeps the feet of a walking body where they came down. The clips move the feet at their
## own speed. This turns and stretches each stride to the ground actually covered, holds a
## foot in place while it bears weight, and evens out the hips. Works on any skeleton with
## the player's bone names, after its pose is set. Lengths are in meters.

const DOWN := 0.030  # A sole this close to the ground has landed,
const UP := 0.036  # and one this far from it has left.
const LET_GO := 0.07  # Seconds in which a lifted foot returns to its clip.
const MOST_HELD := 0.30  # A foot this far from where its clip wants it takes a step instead.
const STEP_AT := 0.07  # Someone standing still steps when a foot is this far out.
const STEP_TIME := 0.20
const STEP_LIFT := 0.045
const HIP_EASE := 0.22  # Seconds over which the hips find their usual height.
const HIP_LAG := 0.035  # A little give in the hips, so that no change of pose jolts them.
const SWING_LIFT := 0.050  # A foot on its way forwards clears the ground by this much.
const HIP_GIVE := 0.09  # How far the hips dip to let a planted foot stay down.
const FULL_REACH := 0.997
const RUN_REACH := 0.984  # A runner's knee never locks: it keeps about 20 degrees at push-off.
const RUN_PACE := Vector2(1.2, 2.6)  # Between these a walk becomes a run.

## How much of all this shows, from 0 for the pose as it was. For a body in the air.
var grip := 1.0
## What the body stands in while that drives, or null.
var carrier: Node3D:
	set(value):
		carrier = value
		_rides = false
var _rides := false
var _carried_at := Transform3D.IDENTITY
var _skeleton: Skeleton3D
var _root: Node3D
var _pelvis := -1
# The left leg comes first in all of these. They are lists in here and not an object for each leg,
# because reading what belongs to another object is slow, and cores wait for each other over it.
var _thigh := PackedInt32Array()
var _calf := PackedInt32Array()
var _foot := PackedInt32Array()
var _ball := PackedInt32Array()
var _foot_rest := PackedFloat32Array()
var _ball_rest := PackedFloat32Array()
var _hinge := PackedVector3Array()  # The thigh's own axis that the knee turns about.
var _held: Array[bool] = [false, false]
var _swing := PackedFloat32Array([0.0, 0.0])  # 1 while the clip brings this foot forwards.
var _offset := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])  # From where the clip puts the foot to where it stays.
var _last_foot := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _last_ball := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _stepping := PackedFloat32Array([-1.0, -1.0])  # Seconds into a step taken to catch up.
var _step_from := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _goal := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])  # Where the stride puts the foot, in the world.
var _clear := PackedFloat32Array([0.0, 0.0])
# Where the joints are and how they are turned, in the skeleton's space.
var _hips_at := Vector3.ZERO
var _hips_turn := Quaternion.IDENTITY
var _thigh_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _calf_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _foot_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _ball_at := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _thigh_turn: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _calf_turn: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _foot_turn: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
var _hip_usual := -1.0
var _hip_shown := 0.0
var _dip := 0.0
var _way := Vector3.ZERO  # Where the body is heading.
var _flight := 0.0
var _reach := FULL_REACH
var _grounded := 0.0
var _last_root := Vector3.ZERO
var _ready_to_hold := false


func _init(skeleton: Skeleton3D, root: Node3D) -> void:
	_skeleton = skeleton
	_root = root
	_pelvis = skeleton.find_bone("pelvis")
	for tag: String in ["l", "r"]:
		_thigh.append(skeleton.find_bone("thigh_" + tag))
		_calf.append(skeleton.find_bone("calf_" + tag))
		_foot.append(skeleton.find_bone("foot_" + tag))
		_ball.append(skeleton.find_bone("ball_" + tag))
		_foot_rest.append(skeleton.get_bone_global_rest(_foot[-1]).origin.y)
		_ball_rest.append(skeleton.get_bone_global_rest(_ball[-1]).origin.y)
		_hinge.append(skeleton.get_bone_global_rest(_thigh[-1]).basis.inverse() * Vector3.RIGHT)


## Asks the skeleton where everything is. Before every solve(), or else told().
func look() -> void:
	var hips := _skeleton.get_bone_global_pose(_pelvis)
	_hips_at = hips.origin
	_hips_turn = hips.basis.get_rotation_quaternion()
	for i in 2:
		var thigh := _skeleton.get_bone_global_pose(_thigh[i])
		var calf := _skeleton.get_bone_global_pose(_calf[i])
		var foot := _skeleton.get_bone_global_pose(_foot[i])
		_thigh_at[i] = thigh.origin
		_thigh_turn[i] = thigh.basis.get_rotation_quaternion()
		_calf_at[i] = calf.origin
		_calf_turn[i] = calf.basis.get_rotation_quaternion()
		_foot_at[i] = foot.origin
		_foot_turn[i] = foot.basis.get_rotation_quaternion()
		_ball_at[i] = _skeleton.get_bone_global_pose(_ball[i]).origin


## The same from who has just worked it out, which is quicker than asking. `turns` are how the bones
## stand and `joints` where each sits on the one above it. The hips are the first of them, the left
## leg starts at `first` and the right one four further on.
func told(hips: Vector3, turns: Array[Quaternion], joints: PackedVector3Array, first: int) -> void:
	_hips_at = hips
	_hips_turn = turns[0]
	for i in 2:
		var thigh := hips + _hips_turn * joints[first]
		var calf := thigh + turns[first] * joints[first + 1]
		var foot := calf + turns[first + 1] * joints[first + 2]
		_thigh_at[i] = thigh
		_calf_at[i] = calf
		_foot_at[i] = foot
		_ball_at[i] = foot + turns[first + 2] * joints[first + 3]
		_thigh_turn[i] = turns[first]
		_calf_turn[i] = turns[first + 1]
		_foot_turn[i] = turns[first + 2]
		first += 4


## Forget where the feet were, for a body that was moved or posed by something else.
func reset() -> void:
	_ready_to_hold = false
	_hip_usual = -1.0
	_grounded = 0.0
	for i in 2:
		_held[i] = false
		_offset[i] = Vector3.ZERO
		_stepping[i] = -1.0


## `turn` is how much further the stride must turn to point along the way travelled, and
## `stretch` how much longer it must be. `bob` is the share of the clip's own hip movement
## that is kept. Call look() or told() first. `flight` lets both feet leave the ground, as they do in a run.
func solve(delta: float, pace: float, grounded: bool, moving: bool, turn: float, stretch: float, bob: float, flight: bool) -> void:
	if is_instance_valid(carrier):
		_go_along()
	# Turns and places apart: every Transform3D or Basis that a script holds is fetched from a store
	# that all cores share.
	var rig := _skeleton.global_transform
	var rig_at := rig.origin
	var rig_turn := rig.basis.get_rotation_quaternion()
	var size := rig.basis.x.length()
	var base := _root.global_position
	# The body leans into a run. The ground it runs on does not.
	var stands: Node3D = _root.get_parent_node_3d() if _root.get_parent_node_3d() else _root
	var ground := stands.global_basis
	var body := _root.global_basis
	var up := ground.y.normalized()
	var upright := ground.get_rotation_quaternion() * body.get_rotation_quaternion().inverse()
	var aside := (-body.z).slide(up).normalized() * 0.09 * absf(sin(turn)) if turn != 0.0 else Vector3.ZERO
	_grounded = move_toward(_grounded, 1.0 if grounded else 0.0, delta / 0.12)
	# Carried by a vehicle, moved to another place, or the world's origin was shifted. The
	# feet come along.
	var carried := jump(base - _last_root, _way, pace, delta)
	var moved := (base - _last_root - carried).slide(up) if _ready_to_hold else Vector3.ZERO
	if moved.length() > 0.002:
		_way = moved.normalized()
	_last_root = base

	var hip := (rig_at + rig_turn * _hips_at * size - base).dot(up)
	var lowest := INF
	for i in 2:
		var thigh := base + upright * (rig_at + rig_turn * _thigh_at[i] * size - base)
		var foot := base + upright * (rig_at + rig_turn * _foot_at[i] * size - base)
		var ball := base + upright * (rig_at + rig_turn * _ball_at[i] * size - base)
		var foot_clear := (foot - base).dot(up) - _foot_rest[i]
		var ball_clear := (ball - base).dot(up) - _ball_rest[i]
		# Swing the stride round under the hip, and lengthen it.
		var out := (foot - thigh).slide(up)
		var bent := (out.rotated(up, turn) if turn != 0.0 else out) * stretch
		# Sideways, one foot passes in front of the other.
		bent += aside * (-1.0 if i == 0 else 1.0)
		var shift := bent - out
		_goal[i] = foot + shift
		_clear[i] = minf(foot_clear, ball_clear)
		lowest = minf(lowest, _clear[i])
		var on_ball := ball_clear < foot_clear
		foot += shift
		ball += shift
		if _ready_to_hold:
			var at := ball if on_ball else foot
			var was := (_last_ball[i] if on_ball else _last_foot[i]) + carried
			var step := (at - was).slide(up)
			if _held[i]:
				_offset[i] -= step
			# Against the body, not the ground, because the body moves in physics steps.
			var forwards := moving and (step - moved).dot(_way) > pace * delta * 0.12
			_swing[i] = move_toward(_swing[i], 1.0 if forwards else 0.0, delta / (0.07 if forwards else 0.035))
		_last_foot[i] = foot
		_last_ball[i] = ball
	_ready_to_hold = true

	# The lower sole meets the ground, unless both are off it in a run.
	_flight = move_toward(_flight, 1.0 if flight or not grounded else 0.0, delta / (0.16 if grounded else 0.05))
	var sink := lerpf(lowest, minf(lowest, 0.0), _flight)
	hip -= sink
	if _hip_usual < 0.0:
		_hip_usual = hip
		_hip_shown = hip
	_hip_usual = lerpf(_hip_usual, hip, 1.0 - exp(-delta / HIP_EASE))
	var reach := lerpf(FULL_REACH, RUN_REACH, smoothstep(RUN_PACE.x, RUN_PACE.y, pace)) if moving else FULL_REACH
	_reach = lerpf(_reach, reach, 1.0 - exp(-delta / 0.10))
	var dip := 0.0
	var level := lerpf(hip, _hip_usual + (hip - _hip_usual) * bob, _grounded)
	for i in 2:
		_hold(i, delta, grounded, moving, _clear[i] - sink)
		if not _held[i]:
			continue
		# Dip far enough for this leg to reach the foot it left behind.
		var thigh := rig_at + rig_turn * _thigh_at[i] * size
		var goal := _goal[i] + _offset[i] - up * sink
		var room := (_thigh_at[i].distance_to(_calf_at[i]) + _calf_at[i].distance_to(_foot_at[i])) * size * _reach
		var needed := sqrt(maxf(room * room - (goal - thigh).slide(up).length_squared(), 0.0)) + (goal - base).dot(up) - (thigh - base).dot(up) + hip + sink
		dip = maxf(dip, clampf(level - needed, 0.0, HIP_GIVE))
	_dip = lerpf(_dip, dip, 1.0 - exp(-delta / 0.05))
	level -= _dip
	_hip_shown = lerpf(_hip_shown, level, 1.0 - exp(-delta / HIP_LAG))
	var drop := (_hip_shown - hip - sink) * grip
	var back := rig_turn.inverse()
	var rise := back * up * (drop / size)
	_lift_pelvis(rise)
	if grip <= 0.0:
		return
	for i in 2:
		var lift := 0.0
		if _stepping[i] >= 0.0:
			lift = STEP_LIFT * sin(clampf(_stepping[i] / STEP_TIME, 0.0, 1.0) * PI)
		lift = maxf(lift, (SWING_LIFT - _clear[i] + sink) * smoothstep(0.0, 1.0, _swing[i]) * _grounded)
		var goal := _goal[i] + _offset[i] + up * (lift - sink)
		if grip < 1.0:
			goal = (rig_at + rig_turn * (_foot_at[i] + rise) * size).lerp(goal, grip)
		# The hips have just taken the whole leg up with them.
		if not fold(_skeleton, _thigh[i], _calf[i], _foot[i], _thigh_at[i], _calf_at[i], _foot_at[i], _thigh_turn[i], _calf_turn[i], _foot_turn[i],
				_hinge[i], back * (goal - rig_at) / size - rise, _hips_turn, Vector3.ZERO, 1.0, _reach) and _held[i] and moving:
			# The leg is at full stretch, so this foot has pushed off.
			_step(i)


# All that is remembered from the last time goes with the floor of what carries them.
func _go_along() -> void:
	var now := carrier.get_global_transform_interpolated()
	if _rides:
		var by := now * _carried_at.affine_inverse()
		_last_root = by * _last_root
		_way = by.basis * _way
		for i in 2:
			_last_foot[i] = by * _last_foot[i]
			_last_ball[i] = by * _last_ball[i]
			_offset[i] = by.basis * _offset[i]
			_step_from[i] = by.basis * _step_from[i]
	_carried_at = now
	_rides = true


## The part of a move that was not walked: a ride, a new place, or a shift of the world's
## origin. Bodies move in physics steps, so this allows for more than one frame's worth.
static func jump(move: Vector3, way: Vector3, pace: float, delta: float) -> Vector3:
	return Vector3.ZERO if move.length() < pace * (delta + 0.034) + 0.08 else move - way * pace * delta


func _hold(i: int, delta: float, grounded: bool, moving: bool, clear: float) -> void:
	if not grounded:
		_held[i] = false
		_stepping[i] = -1.0
	if _stepping[i] >= 0.0:
		_stepping[i] += delta
		_offset[i] = _step_from[i] * (1.0 - smoothstep(0.0, 1.0, _stepping[i] / STEP_TIME))
		if _stepping[i] < STEP_TIME:
			return
		_stepping[i] = -1.0
	if _held[i]:
		if moving and (clear > UP or _swing[i] > 0.4):
			_held[i] = false
		elif _offset[i].length() > (MOST_HELD if moving else STEP_AT) and (_held[1 - i] or moving):
			_step(i)
	elif grounded and clear < DOWN and _swing[i] < 0.4:
		_held[i] = true
	if not _held[i] and _stepping[i] < 0.0:
		_offset[i] *= exp(-delta / LET_GO)


func _step(i: int) -> void:
	_held[i] = false
	_stepping[i] = 0.0
	_step_from[i] = _offset[i]


func _lift_pelvis(rise: Vector3) -> void:
	var parent := _skeleton.get_bone_parent(_pelvis)
	if parent >= 0:
		rise = _skeleton.get_bone_global_pose(parent).basis.inverse() * rise
	_skeleton.set_bone_pose_position(_pelvis, _skeleton.get_bone_pose_position(_pelvis) + rise)


## Bend a leg or an arm so that its end comes to `goal`, in the skeleton's space. The knee
## keeps facing as it was unless `elbow` says where to, and so does the
## sole. `firm` is how strongly. `above` is how the bone over it is turned. False
## when the limb does not reach.
static func bend(skeleton: Skeleton3D, first: int, second: int, end: int, goal: Vector3, above: Quaternion, elbow := Vector3.ZERO, firm := 1.0, reach := FULL_REACH) -> bool:
	var thigh := skeleton.get_bone_global_pose(first)
	var calf := skeleton.get_bone_global_pose(second)
	var foot := skeleton.get_bone_global_pose(end)
	var hinge := skeleton.get_bone_global_rest(first).basis.inverse() * Vector3.RIGHT
	return fold(skeleton, first, second, end, thigh.origin, calf.origin, foot.origin, thigh.basis.get_rotation_quaternion(), calf.basis.get_rotation_quaternion(),
			foot.basis.get_rotation_quaternion(), hinge, goal, above, elbow, firm, reach)


## The same for who knows where the three joints are and how they are turned.
static func fold(skeleton: Skeleton3D, first: int, second: int, end: int, thigh: Vector3, calf: Vector3, foot: Vector3, thigh_was: Quaternion, calf_was: Quaternion,
		foot_was: Quaternion, hinge: Vector3, goal: Vector3, above: Quaternion, elbow: Vector3, firm: float, reach: float) -> bool:
	var upper := (calf - thigh).length()
	var lower := (foot - calf).length()
	var way := goal - thigh
	var far := way.length()
	if far < 0.01 or upper < 0.01 or lower < 0.01:
		return true
	way /= far
	var most := (upper + lower) * reach
	var reaches := far <= most
	far = clampf(far, absf(upper - lower) + 0.01, most)
	var along := (upper * upper + far * far - lower * lower) / (2.0 * far)
	var knee_way := (calf - thigh).slide(way)
	if elbow != Vector3.ZERO:
		knee_way = knee_way.normalized().slerp(elbow.slide(way).normalized(), firm)
	else:
		# Swing the whole leg round to the goal first. Measured against the new line instead, a
		# foot set well ahead of the hip, as on a hill, leaves the knee behind it and it folds
		# the wrong way. A knee only hinges forwards about the thigh's own axis, and a leg close
		# to straight hardly shows which way that is, so tell it.
		var was := (foot - thigh).normalized()
		var round := Quaternion(was, way) if was.dot(way) > -0.999 else Quaternion.IDENTITY
		knee_way = round * (calf - thigh).slide(was)
		var front := way.cross(round * (thigh_was * hinge)).normalized()
		var ahead := knee_way.dot(front)
		knee_way += front * (maxf(absf(ahead), 0.05) - ahead)
	if knee_way.length_squared() < 0.000001:
		return reaches
	var knee := thigh + way * along + knee_way.normalized() * sqrt(maxf(upper * upper - along * along, 0.0))
	var swing := Quaternion((calf - thigh).normalized(), (knee - thigh).normalized())
	var shin := swing * (foot - calf)
	var crook := Quaternion(shin.normalized(), (thigh + way * far - knee).normalized())
	var thigh_turn := swing * thigh_was
	var calf_turn := crook * swing * calf_was
	skeleton.set_bone_pose_rotation(first, (above.inverse() * thigh_turn).normalized())
	skeleton.set_bone_pose_rotation(second, (thigh_turn.inverse() * calf_turn).normalized())
	skeleton.set_bone_pose_rotation(end, (calf_turn.inverse() * foot_was).normalized())
	return reaches
