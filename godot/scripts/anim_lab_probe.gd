extends RefCounted
## Measures the posed skeleton on the Measure Court, one frame at a time. It reads only the
## bones that are drawn, never what the animation code meant to do.

const PLANT := 0.02  # A contact point lower than this over its resting height bears weight.
const HAND_PLANT := 0.045  # The wrist of a crawler, over the floor.
const SETTLE := 0.6  # Seconds after a change of state that count as the transition.
const TRACKED := [
	"pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head",
	"upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r",
	"thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r",
]

class Limb:
	var points: Array[Vector3] = []  # Where its contact points are: heel and ball, or the wrist.
	var clear := 0.0  # Meters over the resting height of the lowest of them.
	var planted := false
	var landed := false  # Came down this very frame.
	var lifted := false
	var contact := 0
	var from := Vector3.ZERO  # Where this plant began, and where its contact is now.
	var at := Vector3.ZERO
	var yaw := 0.0
	var slide := 0.0  # Meters dragged over the floor during this plant.
	var partial := false  # This plant began before the present state did.
	var reach := 0.0

var skeleton: Skeleton3D
var on_hands := false
var limbs := {"l": Limb.new(), "r": Limb.new()}
var speed := 0.0
var turn_rate := 0.0
var hip := 0.0
var hip_pop := 0.0  # Biggest change of hip height in one frame since the state changed.
var snap := 0.0  # Degrees by which the turning of any one bone changed from the last frame.
var worst_snap := 0.0  # The worst of those since the state changed.
var since := 0.0
## Finished plants of this state, in meters.
var slides: Array[float] = []

var _bones := PackedInt32Array()
var _rest := {}
var _last_at := Vector3.ZERO
var _last_forward := Vector3.FORWARD
var _turns: Array[Quaternion] = []
var _spins: Array[Quaternion] = []
var _frames := 0


func watch(body_skeleton: Skeleton3D) -> void:
	skeleton = body_skeleton
	_bones.clear()
	for bone: String in TRACKED:
		_bones.append(skeleton.find_bone(bone))
	for bone: String in ["foot_l", "ball_l", "foot_r", "ball_r"]:
		_rest[bone] = skeleton.get_bone_global_rest(skeleton.find_bone(bone)).origin.y
	limbs = {"l": Limb.new(), "r": Limb.new()}
	restart()
	_frames = 0


## Start the figures again for a new state.
func restart() -> void:
	since = 0.0
	hip_pop = 0.0
	worst_snap = 0.0
	slides.clear()
	for side: String in limbs:
		(limbs[side] as Limb).slide = 0.0
		(limbs[side] as Limb).partial = true


## The court was shifted under everyone.
func shift(by: Vector3) -> void:
	_last_at += by
	for side: String in limbs:
		var limb: Limb = limbs[side]
		limb.from += by
		limb.at += by
		for i in limb.points.size():
			limb.points[i] += by


func bone_at(bone: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin


func sample(actor: Node3D, delta: float) -> void:
	if delta <= 0.0:
		return
	since += delta
	var forward := -actor.global_basis.z
	var pelvis := bone_at("pelvis")
	if _frames > 0:
		speed = Vector2(actor.position.x - _last_at.x, actor.position.z - _last_at.z).length() / delta
		turn_rate = rad_to_deg(_last_forward.signed_angle_to(forward, Vector3.UP)) / delta
		hip_pop = maxf(hip_pop, absf(pelvis.y - actor.position.y - hip))
	hip = pelvis.y - actor.position.y
	_last_at = actor.position
	_last_forward = forward
	_measure_snap()
	for side: String in limbs:
		_measure_limb(limbs[side], side, pelvis, forward)
	_frames += 1


# The angle between how each bone turned in this frame and in the one before. An even
# movement scores close to nothing however fast it is, and a jump scores its whole size.
func _measure_snap() -> void:
	snap = 0.0
	var turns: Array[Quaternion] = []
	var spins: Array[Quaternion] = []
	for i in _bones.size():
		var now := skeleton.get_bone_pose_rotation(_bones[i]).normalized()
		turns.append(now)
		if _frames < 1:
			continue
		var spin := (now * _turns[i].inverse()).normalized()
		spins.append(spin)
		if _frames > 1:
			snap = maxf(snap, rad_to_deg(spin.angle_to(_spins[i])))
	_turns = turns
	_spins = spins
	worst_snap = maxf(worst_snap, snap)


func _measure_limb(limb: Limb, side: String, pelvis: Vector3, forward: Vector3) -> void:
	var points: Array[Vector3] = []
	var clears: Array[float] = []
	if on_hands:
		points.append(bone_at("hand_" + side))
		clears.append(points[0].y)
	else:
		for bone: String in ["foot_" + side, "ball_" + side]:
			points.append(bone_at(bone))
			clears.append(points[-1].y - float(_rest[bone]))
	var contact := 0 if clears.size() < 2 or clears[0] < clears[1] else 1
	var was := limb.planted
	limb.clear = clears[contact]
	limb.planted = limb.clear < (HAND_PLANT if on_hands else PLANT)
	limb.landed = limb.planted and not was
	limb.lifted = was and not limb.planted
	limb.reach = Vector2(points[0].x - pelvis.x, points[0].z - pelvis.z).length()
	if limb.landed:
		limb.slide = 0.0
		limb.partial = false
		limb.from = points[contact]
		var toe := points[-1] - points[0]
		if on_hands:
			toe = forward
		limb.yaw = atan2(-toe.x, -toe.z)
	elif limb.planted and limb.points.size() == points.size():
		var dragged := points[contact] - limb.points[contact]
		dragged.y = 0.0
		limb.slide += dragged.length()
		if contact != limb.contact:
			# Weight rolled from the heel to the ball. The drag goes on from there.
			limb.from += points[contact] - limb.at - dragged
	elif limb.lifted and not limb.partial:
		slides.append(limb.slide)
	limb.contact = contact
	limb.at = points[contact]
	limb.points = points


func average_slide() -> float:
	var total := 0.0
	for slide in slides:
		total += slide
	return total / maxf(slides.size(), 1.0)


func worst_slide() -> float:
	return 0.0 if slides.is_empty() else float(slides.max())
