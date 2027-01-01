extends RefCounted
## What a wound does to a zombie that is still on its feet: a hand goes to the place that was
## hit, the body folds over it, and the more it has taken the worse it staggers. All of this is
## only drawn. How fast it walks, when it strikes and what a shot is worth stay with zombie.gd.

const FootPlant := preload("res://scripts/foot_plant.gd")

const REACHES := 0.16  # Seconds for a hand to come to the wound,
const LETS_GO := 0.45  # to sink away from it again,
const DROPS := 0.07  # and to leave it for a blow, which always comes first.
const HOLDS := 1.1  # Seconds it holds a graze, and how much longer a bad wound.
const HOLDS_MORE := 2.2
const SAME_PLACE := 0.22  # Closer to the wound it holds than this, the hand stays where it is.
const PALM := 0.075  # From the wrist to the middle of the hand.
const OFF_SKIN := 0.035
const FLANK := 0.13  # No arm reaches the middle of its own back, so the hand goes to the side.
const EACH := 0.2  # What one rifle round adds to how hurt it is.

enum Part { HEAD, CHEST, BELLY, ARM, LEG }

## 0 for one that nothing has hit, 1 for one that hardly stays up.
var hurt := 0.0
## How firmly it holds the wound, from 0 to 1.
var grip := 0.0
var part := Part.CHEST
## The side the wound is on: 1 for its left.
var side := 1.0
## The hand that goes there.
var hand := 1.0
## Whether the left and the right hand have come off.
var no_hand: Array[bool] = [false, false]
var _bone := -1
var _spot := Vector3.ZERO  # In the space of that bone.
var _left := 0.0
var _arms := PackedInt32Array()
var _chest_rest := Quaternion.IDENTITY
var _goal := Vector3.INF  # Where the palm is headed, so that it moves on to a new wound.


## `at` is where the shot struck in the space of the skeleton.
func take(skeleton: Skeleton3D, at: Vector3, power: float, head: bool, legs: bool, on_side: float) -> void:
	hurt = minf(hurt + EACH * power, 1.0)
	var lasts := HOLDS + HOLDS_MORE * hurt
	if _left > 0.0 and _bone >= 0 and at.distance_to(skeleton.get_bone_global_pose(_bone) * _spot) < SAME_PLACE:
		_left = lasts
		return
	if _left > 0.0 and power < 0.7 and grip > 0.5:
		return  # A graze does not take its mind off something worse.
	_left = lasts
	side = on_side
	hand = on_side
	var tag := "_l" if side > 0.0 else "_r"
	var title := "Head"
	if head:
		part = Part.HEAD
		at = _beside_head(skeleton)
	elif legs:
		part = Part.LEG
		title = "thigh" + tag
		var hip := skeleton.get_bone_global_pose(skeleton.find_bone(title)).origin
		var knee := skeleton.get_bone_global_pose(skeleton.find_bone("calf" + tag)).origin
		# A hand gets no further down than this without the body falling over.
		at = hip.lerp(knee, 0.3) + Vector3(side * 0.05, 0.0, 0.08)
	else:
		var shoulder := skeleton.get_bone_global_pose(skeleton.find_bone("upperarm" + tag)).origin
		var elbow := skeleton.get_bone_global_pose(skeleton.find_bone("lowerarm" + tag)).origin
		var chest := skeleton.get_bone_global_pose(skeleton.find_bone("spine_03")).origin
		var on_arm := Geometry3D.get_closest_point_to_segment(at, shoulder, elbow)
		if on_arm.distance_to(at) < 0.10 and absf(at.x - chest.x) > 0.13:
			part = Part.ARM
			title = "upperarm" + tag
			hand = -side
		else:
			var belly := skeleton.get_bone_global_pose(skeleton.find_bone("spine_02")).origin
			part = Part.CHEST if at.y > belly.y else Part.BELLY
			title = "spine_03" if part == Part.CHEST else "spine_01"
			if at.z < chest.z:
				at = Vector3(chest.x + side * FLANK, minf(at.y, belly.y), belly.z + 0.03)
			elif part == Part.CHEST:
				# No higher than the collar, or the hand would hide the face.
				var neck := skeleton.get_bone_global_pose(skeleton.find_bone("neck_01")).origin
				at.y = minf(at.y, lerpf(chest.y, neck.y, 0.5))
	if part != Part.LEG and part != Part.ARM and _handless(hand) and not _handless(-hand):
		hand = -hand
	_bone = skeleton.find_bone(title)
	_spot = skeleton.get_bone_global_pose(_bone).affine_inverse() * at


func _handless(which: float) -> bool:
	return no_hand[0 if which > 0.0 else 1]


## An arm came off on this side. The other hand goes to what is left of it.
func clutch(skeleton: Skeleton3D, on_side: float) -> void:
	part = Part.ARM
	side = on_side
	hand = -on_side
	_left = HOLDS + HOLDS_MORE
	_goal = Vector3.INF
	_bone = skeleton.find_bone("upperarm_l" if side > 0.0 else "upperarm_r")
	var elbow := skeleton.find_bone("lowerarm_l" if side > 0.0 else "lowerarm_r")
	_spot = skeleton.get_bone_rest(elbow).origin * 0.45


## It is on the ground: nothing to hold on to any more.
func forget() -> void:
	_left = 0.0
	grip = 0.0
	_goal = Vector3.INF


## `busy` while it needs its hands for something else.
func tick(delta: float, busy: bool) -> void:
	_left = maxf(_left - delta, 0.0)
	if busy:
		grip = move_toward(grip, 0.0, delta / DROPS)
	elif _left > 0.0:
		grip = move_toward(grip, 1.0, delta / REACHES)
	else:
		grip = move_toward(grip, 0.0, delta / LETS_GO)
	if grip <= 0.0:
		_goal = Vector3.INF


## Bring the hand to the wound on the posed body.
func hold(skeleton: Skeleton3D, delta: float) -> void:
	if grip <= 0.0 or _bone < 0 or _handless(hand):
		return
	if _arms.is_empty():
		# Looked up once. Words make the cores of zombie_crew.gd wait for each other.
		for title: String in ["upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r", "spine_03"]:
			_arms.append(skeleton.find_bone(title))
		_chest_rest = skeleton.get_bone_global_rest(_arms[6]).basis.get_rotation_quaternion().inverse()
	var first := 0 if hand > 0.0 else 3
	var upper := _arms[first]
	var lower := _arms[first + 1]
	var wrist := _arms[first + 2]
	var wound := skeleton.get_bone_global_pose(_bone) * _spot
	var out := skeleton.get_bone_global_pose(_arms[6]).basis.get_rotation_quaternion() * _chest_rest
	# The fingers point across the body and a little up, the palm lies on the wound.
	var fingers := (out * Vector3(-hand, 0.35, 0.15)).normalized()
	var off := out * Vector3(0.0, 0.0, 1.0)
	match part:
		Part.HEAD:
			fingers = (out * Vector3(-hand * 0.25, 1.0, -0.1)).normalized()
			off = out * Vector3(hand, 0.0, 0.2).normalized()
		Part.LEG:
			fingers = (out * Vector3(-hand * 0.35, -1.0, 0.1)).normalized()
		Part.ARM:
			fingers = (out * Vector3(-hand, 0.25, -0.35)).normalized()
	var want := wound + off * OFF_SKIN - fingers * PALM
	_goal = want if not _goal.is_finite() else _goal.lerp(want, 1.0 - exp(-delta / 0.06))
	var weight := smoothstep(0.0, 1.0, grip)
	var from := skeleton.get_bone_global_pose(wrist)
	var above := skeleton.get_bone_global_pose(skeleton.get_bone_parent(upper)).basis.get_rotation_quaternion()
	var elbow := out * Vector3(hand, -0.55, 0.25).normalized()
	FootPlant.bend(skeleton, upper, lower, wrist, from.origin.lerp(_goal, weight), above, elbow, weight)
	var turned := skeleton.get_bone_global_pose(wrist).basis.get_rotation_quaternion()
	var swing := Quaternion.IDENTITY.slerp(Quaternion((turned * Vector3.UP).normalized(), fingers), weight)
	var forearm := skeleton.get_bone_global_pose(lower).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(wrist, (forearm.inverse() * swing * turned).normalized())


# Over the ear and never across the face, which stays open to whoever aims at it.
func _beside_head(skeleton: Skeleton3D) -> Vector3:
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head"))
	return head * (skeleton.get_bone_global_rest(skeleton.find_bone("Head")).basis.inverse() * Vector3(side * 0.085, 0.09, 0.0))
