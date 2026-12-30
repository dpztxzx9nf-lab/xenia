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

class Leg:
	var thigh := -1
	var calf := -1
	var foot := -1
	var ball := -1
	var foot_rest := 0.0
	var ball_rest := 0.0
	var side := 1.0
	var held := false
	var on_ball := false
	var swing := 0.0  # 1 while the clip brings this foot forwards.
	var offset := Vector3.ZERO  # From where the clip puts the foot to where it stays.
	var last_foot := Vector3.ZERO
	var last_ball := Vector3.ZERO
	var stepping := -1.0  # Seconds into a step taken to catch up.
	var step_from := Vector3.ZERO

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
var _legs: Array[Leg] = []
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
		var leg := Leg.new()
		leg.thigh = skeleton.find_bone("thigh_" + tag)
		leg.calf = skeleton.find_bone("calf_" + tag)
		leg.foot = skeleton.find_bone("foot_" + tag)
		leg.ball = skeleton.find_bone("ball_" + tag)
		leg.foot_rest = skeleton.get_bone_global_rest(leg.foot).origin.y
		leg.ball_rest = skeleton.get_bone_global_rest(leg.ball).origin.y
		leg.side = -1.0 if tag == "l" else 1.0
		_legs.append(leg)


## Forget where the feet were, for a body that was moved or posed by something else.
func reset() -> void:
	_ready_to_hold = false
	_hip_usual = -1.0
	_grounded = 0.0
	for leg in _legs:
		leg.held = false
		leg.offset = Vector3.ZERO
		leg.stepping = -1.0


## `turn` is how much further the stride must turn to point along the way travelled, and
## `stretch` how much longer it must be. `bob` is the share of the clip's own hip movement
## that is kept. `flight` lets both feet leave the ground, as they do in a run.
func solve(delta: float, pace: float, grounded: bool, moving: bool, turn: float, stretch: float, bob: float, flight: bool) -> void:
	if is_instance_valid(carrier):
		_go_along()
	var rig := _skeleton.global_transform
	var inverse := rig.affine_inverse()
	var base := _root.global_position
	# The body leans into a run. The ground it runs on does not.
	var stands: Node3D = _root.get_parent_node_3d() if _root.get_parent_node_3d() else _root
	var up := stands.global_basis.y.normalized()
	var upright := stands.global_basis.orthonormalized() * _root.global_basis.orthonormalized().inverse()
	_grounded = move_toward(_grounded, 1.0 if grounded else 0.0, delta / 0.12)
	# Carried by a vehicle, moved to another place, or the world's origin was shifted. The
	# feet come along.
	var carried := jump(base - _last_root, _way, pace, delta)
	var moved := (base - _last_root - carried).slide(up) if _ready_to_hold else Vector3.ZERO
	if moved.length() > 0.002:
		_way = moved.normalized()
	_last_root = base

	var pelvis := _skeleton.get_bone_global_pose(_pelvis)
	var hip := (rig * pelvis.origin - base).dot(up)
	var lowest := INF
	var feet: Array[Vector3] = []
	var clears := PackedFloat32Array()
	for leg in _legs:
		var thigh := base + upright * (rig * _skeleton.get_bone_global_pose(leg.thigh).origin - base)
		var foot := base + upright * (rig * _skeleton.get_bone_global_pose(leg.foot).origin - base)
		var ball := base + upright * (rig * _skeleton.get_bone_global_pose(leg.ball).origin - base)
		var foot_clear := (foot - base).dot(up) - leg.foot_rest
		var ball_clear := (ball - base).dot(up) - leg.ball_rest
		# Swing the stride round under the hip, and lengthen it.
		var out := (foot - thigh).slide(up)
		var bent := (out.rotated(up, turn) if turn != 0.0 else out) * stretch
		# Sideways, one foot passes in front of the other.
		bent += (-_root.global_basis.z).slide(up).normalized() * leg.side * 0.09 * absf(sin(turn))
		var shift := bent - out
		feet.append(foot + shift)
		lowest = minf(lowest, minf(foot_clear, ball_clear))
		clears.append(minf(foot_clear, ball_clear))
		var on_ball := ball_clear < foot_clear
		foot += shift
		ball += shift
		if _ready_to_hold:
			var at := ball if on_ball else foot
			var was := (leg.last_ball if on_ball else leg.last_foot) + carried
			var step := (at - was).slide(up)
			if leg.held:
				leg.offset -= step
			# Against the body, not the ground, because the body moves in physics steps.
			var forwards := moving and (step - moved).dot(_way) > pace * delta * 0.12
			leg.swing = move_toward(leg.swing, 1.0 if forwards else 0.0, delta / (0.07 if forwards else 0.035))
		leg.on_ball = on_ball
		leg.last_foot = foot
		leg.last_ball = ball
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
		var leg := _legs[i]
		_hold(leg, _legs[1 - i], delta, grounded, moving, clears[i] - sink)
		if not leg.held:
			continue
		# Dip far enough for this leg to reach the foot it left behind.
		var thigh := rig * _skeleton.get_bone_global_pose(leg.thigh).origin
		var goal := feet[i] + leg.offset - up * sink
		var room := _length(leg) * rig.basis.x.length() * _reach
		var needed := sqrt(maxf(room * room - (goal - thigh).slide(up).length_squared(), 0.0)) + (goal - base).dot(up) - (thigh - base).dot(up) + hip + sink
		dip = maxf(dip, clampf(level - needed, 0.0, HIP_GIVE))
	_dip = lerpf(_dip, dip, 1.0 - exp(-delta / 0.05))
	level -= _dip
	_hip_shown = lerpf(_hip_shown, level, 1.0 - exp(-delta / HIP_LAG))
	var drop := (_hip_shown - hip - sink) * grip
	_lift_pelvis(inverse.basis * (up * drop))
	if grip <= 0.0:
		return
	var parent_turn := pelvis.basis.get_rotation_quaternion()
	for i in 2:
		var leg := _legs[i]
		var lift := 0.0
		if leg.stepping >= 0.0:
			lift = STEP_LIFT * sin(clampf(leg.stepping / STEP_TIME, 0.0, 1.0) * PI)
		lift = maxf(lift, (SWING_LIFT - clears[i] + sink) * smoothstep(0.0, 1.0, leg.swing) * _grounded)
		var goal := feet[i] + leg.offset + up * (lift - sink)
		if grip < 1.0:
			goal = (rig * _skeleton.get_bone_global_pose(leg.foot).origin).lerp(goal, grip)
		if not bend(_skeleton, leg.thigh, leg.calf, leg.foot, inverse * goal, parent_turn, Vector3.ZERO, 1.0, _reach) and leg.held and moving:
			# The leg is at full stretch, so this foot has pushed off.
			_step(leg)


# All that is remembered from the last time goes with the floor of what carries them.
func _go_along() -> void:
	var now := carrier.get_global_transform_interpolated()
	if _rides:
		var by := now * _carried_at.affine_inverse()
		_last_root = by * _last_root
		_way = by.basis * _way
		for leg in _legs:
			leg.last_foot = by * leg.last_foot
			leg.last_ball = by * leg.last_ball
			leg.offset = by.basis * leg.offset
			leg.step_from = by.basis * leg.step_from
	_carried_at = now
	_rides = true


## The part of a move that was not walked: a ride, a new place, or a shift of the world's
## origin. Bodies move in physics steps, so this allows for more than one frame's worth.
static func jump(move: Vector3, way: Vector3, pace: float, delta: float) -> Vector3:
	return Vector3.ZERO if move.length() < pace * (delta + 0.034) + 0.08 else move - way * pace * delta


func _hold(leg: Leg, other: Leg, delta: float, grounded: bool, moving: bool, clear: float) -> void:
	if not grounded:
		leg.held = false
		leg.stepping = -1.0
	if leg.stepping >= 0.0:
		leg.stepping += delta
		leg.offset = leg.step_from * (1.0 - smoothstep(0.0, 1.0, leg.stepping / STEP_TIME))
		if leg.stepping < STEP_TIME:
			return
		leg.stepping = -1.0
	if leg.held:
		if moving and (clear > UP or leg.swing > 0.4):
			leg.held = false
		elif leg.offset.length() > (MOST_HELD if moving else STEP_AT) and (other.held or moving):
			_step(leg)
	elif grounded and clear < DOWN and leg.swing < 0.4:
		leg.held = true
	if not leg.held and leg.stepping < 0.0:
		leg.offset *= exp(-delta / LET_GO)


func _step(leg: Leg) -> void:
	leg.held = false
	leg.stepping = 0.0
	leg.step_from = leg.offset


func _lift_pelvis(rise: Vector3) -> void:
	var parent := _skeleton.get_bone_parent(_pelvis)
	if parent >= 0:
		rise = _skeleton.get_bone_global_pose(parent).basis.inverse() * rise
	_skeleton.set_bone_pose_position(_pelvis, _skeleton.get_bone_pose_position(_pelvis) + rise)


func _length(leg: Leg) -> float:
	return _skeleton.get_bone_pose_position(leg.calf).length() + _skeleton.get_bone_pose_position(leg.foot).length()


## Bend a leg or an arm so that its end comes to `goal`, in the skeleton's space. The knee
## keeps facing as it was unless `elbow` says where to, and so does the
## sole. `firm` is how strongly. `above` is how the bone over it is turned. False
## when the limb does not reach.
static func bend(skeleton: Skeleton3D, first: int, second: int, end: int, goal: Vector3, above: Quaternion, elbow := Vector3.ZERO, firm := 1.0, reach := FULL_REACH) -> bool:
	var thigh := skeleton.get_bone_global_pose(first)
	var calf := skeleton.get_bone_global_pose(second)
	var foot := skeleton.get_bone_global_pose(end)
	var upper := (calf.origin - thigh.origin).length()
	var lower := (foot.origin - calf.origin).length()
	var way := goal - thigh.origin
	var far := way.length()
	if far < 0.01 or upper < 0.01 or lower < 0.01:
		return true
	way /= far
	var most := (upper + lower) * reach
	var reaches := far <= most
	far = clampf(far, absf(upper - lower) + 0.01, most)
	var along := (upper * upper + far * far - lower * lower) / (2.0 * far)
	var knee_way := (calf.origin - thigh.origin).slide(way)
	if elbow != Vector3.ZERO:
		knee_way = knee_way.normalized().slerp(elbow.slide(way).normalized(), firm)
	else:
		# Swing the whole leg round to the goal first. Measured against the new line instead, a
		# foot set well ahead of the hip, as on a hill, leaves the knee behind it and it folds
		# the wrong way. A knee only hinges forwards about the thigh's own axis, and a leg close
		# to straight hardly shows which way that is, so tell it.
		var was := (foot.origin - thigh.origin).normalized()
		var round := Quaternion(was, way) if was.dot(way) > -0.999 else Quaternion.IDENTITY
		knee_way = round * (calf.origin - thigh.origin).slide(was)
		var hinge := thigh.basis * (skeleton.get_bone_global_rest(first).basis.inverse() * Vector3.RIGHT)
		var front := way.cross(round * hinge).normalized()
		var ahead := knee_way.dot(front)
		knee_way += front * (maxf(absf(ahead), 0.05) - ahead)
	if knee_way.length_squared() < 0.000001:
		return reaches
	var knee := thigh.origin + way * along + knee_way.normalized() * sqrt(maxf(upper * upper - along * along, 0.0))
	var swing := Quaternion((calf.origin - thigh.origin).normalized(), (knee - thigh.origin).normalized())
	var shin := swing * (foot.origin - calf.origin)
	var fold := Quaternion(shin.normalized(), (thigh.origin + way * far - knee).normalized())
	var thigh_turn := swing * thigh.basis.get_rotation_quaternion()
	var calf_turn := fold * swing * calf.basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(first, (above.inverse() * thigh_turn).normalized())
	skeleton.set_bone_pose_rotation(second, (thigh_turn.inverse() * calf_turn).normalized())
	skeleton.set_bone_pose_rotation(end, (calf_turn.inverse() * foot.basis.get_rotation_quaternion()).normalized())
	return reaches
