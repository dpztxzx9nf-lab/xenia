extends RefCounted
## The legs of someone walking or running sideways while they face ahead: a shuffle. The leading
## foot reaches out, the body passes over it, and the other foot closes up under the hips. The
## feet never cross. Checked against recordings of people strafing with a rifle.
## Played backwards it is the same shuffle the other way, so a change of direction never jumps.

const FootPlant := preload("res://scripts/foot_plant.gd")
const EASE := 0.16  # Seconds to go from a forward stride to this and back.
const NEAR := 0.075  # How close each foot comes to the middle,
const REACH := 0.50  # and how far out from there it goes at full speed.
const SOON := 0.95  # The speed at which most of that reach is used.
const DOWN := Vector2(0.64, 0.33)  # The share of a stride each foot is down, slow and fast.
const BOTH := 0.4  # The share of that during which the feet are both down, wide apart.
const LIFT := Vector2(0.06, 0.12)
const FAST := 3.6
const TOES := 0.20  # Radians the toes turn out.
const STAGGER := 0.055  # The left foot is this far ahead of the hips and the right behind.
const UNDER := 0.75
const STRAIGHT := 0.955  # How far a leg stretches at the widest.
const BOB := 0.055
const TALLEST := 0.95  # Of the height at rest: the knees stay bent.
const HIP_TURN := 0.16  # Radians the hips turn into the way travelled.
const HIP_TIP := 0.12

var weight := 0.0
var phase := 0.08  # Of the shuffle to the left. To the right it runs down.
## Set for the one frame in which that foot comes down.
var landed: Array[bool] = [false, false]
var _speed := 0.0
var _pace := 0.0  # The speed the stride is fitted to. It lags, so that a quick turn back keeps its width.
var _ahead := 0.0
var _turned := 0.0


static func reach(speed: float) -> float:
	return REACH * (1.0 - exp(-speed / SOON))


static func down(speed: float) -> float:
	return lerpf(DOWN.x, DOWN.y, clampf((speed - 0.5) / (FAST - 0.5), 0.0, 1.0))


## The part of a stride at which each foot is, as (how far out from 0 to 1, how high from 0 to 1).
static func foot_at(at: float, share: float, left: bool) -> Vector2:
	var t := fposmod(at if left else share * BOTH - at, 1.0)
	if t < share:
		return Vector2(1.0 - t / share, 0.0)
	var swing := (t - share) / (1.0 - share)
	# It leaves and lands at the speed of the ground under it.
	var slope := -(1.0 - share) / share
	var s2 := swing * swing
	var s3 := s2 * swing
	var out := (s3 - 2.0 * s2 + swing) * slope * 0.5 + (3.0 * s2 - 2.0 * s3) + (s3 - s2) * slope * 0.5
	return Vector2(out, sin(PI * swing))


## `move` is the way travelled in meters a second, to the right and ahead.
func tick(delta: float, move: Vector2, wanted: float) -> void:
	weight = move_toward(weight, wanted, delta / EASE)
	landed = [false, false]
	if weight <= 0.0:
		_speed = 0.0
		_pace = absf(move.x)
		return
	var ease := 1.0 - exp(-delta / 0.02)
	_speed = lerpf(_speed, -move.x, ease)
	_ahead = lerpf(_ahead, move.y, ease)
	_turned = lerpf(_turned, clampf(-move.x / 1.5, -1.0, 1.0), 1.0 - exp(-delta / 0.12))
	_pace = lerpf(_pace, absf(_speed), 1.0 - exp(-delta / (0.10 if absf(_speed) > _pace else 0.40)))
	if absf(_speed) < 0.05:
		return
	var share := down(_pace)
	var before := [foot_at(phase, share, true).y, foot_at(phase, share, false).y]
	phase = fposmod(phase + _speed * delta * share / reach(_pace), 1.0)
	landed = [before[0] > 0.0 and foot_at(phase, share, true).y <= 0.0, before[1] > 0.0 and foot_at(phase, share, false).y <= 0.0]


func pose(skeleton: Skeleton3D, body: Node3D) -> void:
	var w := smoothstep(0.0, 1.0, weight)
	if w <= 0.0:
		return
	var rig := skeleton.global_transform
	var into := rig.affine_inverse()
	var size := rig.basis.x.length()
	var stands: Node3D = body.get_parent_node_3d() if body.get_parent_node_3d() else body
	var up := stands.global_basis.y.normalized()
	var ahead := (-body.global_basis.z).slide(up).normalized()
	var right := ahead.cross(up)
	var base := body.global_position
	var share := down(_pace)
	var far := reach(_pace)
	var quick := clampf(_pace / FAST, 0.0, 1.0)

	# The hips stay low and level, and turn a little the way they go.
	var pelvis := skeleton.find_bone("pelvis")
	var spine := skeleton.find_bone("spine_01")
	var spine_turn := skeleton.get_bone_global_pose(spine).basis.get_rotation_quaternion()
	var above := skeleton.get_bone_global_pose(skeleton.get_bone_parent(pelvis)).basis.get_rotation_quaternion()
	var rig_up := (into.basis * up).normalized()
	var rig_right := (into.basis * right).normalized()
	var turned := Quaternion(rig_up, HIP_TURN * _turned) * Quaternion(rig_right, -HIP_TIP) * skeleton.get_bone_global_rest(pelvis).basis.get_rotation_quaternion()
	var now := skeleton.get_bone_global_pose(pelvis).basis.get_rotation_quaternion()
	var hips := now.slerp(turned, 0.85 * w).normalized()
	skeleton.set_bone_pose_rotation(pelvis, (above.inverse() * hips).normalized())
	skeleton.set_bone_pose_rotation(spine, (hips.inverse() * spine_turn).normalized())

	var thigh := skeleton.find_bone("thigh_l")
	var calf := skeleton.find_bone("calf_l")
	var foot := skeleton.find_bone("foot_l")
	var leg := (skeleton.get_bone_pose_position(calf).length() + skeleton.get_bone_pose_position(foot).length()) * size
	var ankle := skeleton.get_bone_global_rest(foot).origin.y * size
	var joint := rig * skeleton.get_bone_global_pose(thigh).origin
	var hip := rig * skeleton.get_bone_global_pose(pelvis).origin
	var wide := NEAR + far - absf((joint - hip).dot(right))
	var low := sqrt(maxf(leg * leg * STRAIGHT * STRAIGHT - wide * wide, 0.04)) + ankle + (hip - joint).dot(up)
	var tall := skeleton.get_bone_global_rest(pelvis).origin.y * size * TALLEST
	var bob := 0.5 - 0.5 * cos(TAU * (phase - share * BOTH * 0.5))
	var height := minf(minf(low, tall) + BOB * quick * bob, tall)
	var stood := (hip - base).dot(up)
	var parent := skeleton.get_bone_parent(pelvis)
	var rise := skeleton.get_bone_global_pose(parent).basis.inverse() * (into.basis * (up * (minf(height, stood) - stood) * w))
	# Someone crouching sits back, and keeps the feet under the seat with the right one further behind.
	var seat := (hip - base).dot(ahead) * UNDER
	var bent := clampf((tall - stood) / 0.30, 0.0, 1.0)
	var feet: Array[Transform3D] = []
	var knees: Array[Vector3] = []
	for tag: String in ["l", "r"]:
		feet.append(skeleton.get_bone_global_pose(skeleton.find_bone("foot_" + tag)))
		var top := skeleton.get_bone_global_pose(skeleton.find_bone("thigh_" + tag)).origin
		var bends := skeleton.get_bone_global_pose(skeleton.find_bone("calf_" + tag)).origin - top
		# A leg close to straight says little about where its knee points, so lean on straight ahead.
		knees.append((bends.slide((feet[-1].origin - top).normalized()) * size + (into.basis * ahead).normalized() * 0.08).normalized())
	skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_pose_position(pelvis) + rise)

	var slant := clampf(_ahead / _speed, -0.7, 0.7) if absf(_speed) > 0.3 else 0.0
	for i in 2:
		var tag: String = ["l", "r"][i]
		var out := -right if i == 0 else right
		var at := foot_at(phase, share, i == 0)
		var spread := NEAR + far * at.x
		var along := (spread - NEAR - far * 0.5) * (1.0 if i == 0 else -1.0) * slant
		var goal := base + out * spread + ahead * (along + seat + (STAGGER if i == 0 else -STAGGER - 0.10 * bent)) + up * (ankle + at.y * lerpf(LIFT.x, LIFT.y, quick))
		foot = skeleton.find_bone("foot_" + tag)
		var toes := Quaternion(rig_up, (TOES if i == 0 else -TOES) + HIP_TURN * _turned * 0.5)
		var flat := toes * Quaternion(rig_right, -0.35 * at.y * quick) * skeleton.get_bone_global_rest(foot).basis.get_rotation_quaternion()
		goal = (rig * feet[i].origin).lerp(goal, w)
		var knee := (into.basis * (ahead + out * 0.30)).normalized()
		FootPlant.bend(skeleton, skeleton.find_bone("thigh_" + tag), skeleton.find_bone("calf_" + tag), foot, into * goal, hips, knees[i].slerp(knee, w))
		var shin := skeleton.get_bone_global_pose(skeleton.get_bone_parent(foot)).basis.get_rotation_quaternion()
		skeleton.set_bone_pose_rotation(foot, (shin.inverse() * feet[i].basis.get_rotation_quaternion().slerp(flat, w)).normalized())
		var ball := skeleton.find_bone("ball_" + tag)
		skeleton.set_bone_pose_rotation(ball, skeleton.get_bone_pose_rotation(ball).slerp(skeleton.get_bone_rest(ball).basis.get_rotation_quaternion(), w))
