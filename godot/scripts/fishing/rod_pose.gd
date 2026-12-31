extends RefCounted
## How a rod is held, on a body and in first person: the right hand round the cork, the left one on
## the crank. The body's own pose carries on underneath. One Hold describes it for everybody who has
## to know, and for other players it is filled from what they send.

const Melee := preload("res://scripts/melee.gd")

const HOLD := Vector3(0.10, -0.36, -0.30)  # The right hand, from between the shoulders,
const EYE_HOLD := Vector3(0.20, -0.30, -0.44)  # and from the eye.
const CRANK := Vector3(-0.075, -0.062, -0.085)  # The middle of the crank, on the rod,
const ARM := 0.042  # and how long its arm is.


class Hold extends RefCounted:
	var lift := 0.55  # Radians over the level.
	var lean := 0.0  # -1 to the left, 1 to the right.
	var swing := 0.0  # -1 is drawn back over the shoulder, 1 is thrown forward.
	var turn := 0.0  # Of the crank.
	var strain := 0.0  # How hard something pulls.

	## Goes over to another way of holding it, and never jumps there.
	func ease_to(up: float, side: float, thrown: float, pulls: float, delta: float) -> void:
		var part := 1.0 - exp(-delta * 9.0)
		lift = lerpf(lift, up, part)
		lean = lerpf(lean, side, part)
		swing = lerpf(swing, thrown, 1.0 - exp(-delta * (26.0 if thrown > 0.0 else 10.0)))
		strain = lerpf(strain, pulls, part)


## Where the rod and both fists are, right one first, in the space of `middle`, whose -z is ahead.
static func along(at: Vector3, hold: Hold, eyes := false) -> Array[Transform3D]:
	var back := maxf(-hold.swing, 0.0)
	var thrown := maxf(hold.swing, 0.0)
	var up := lerpf(hold.lift, 1.95 if eyes else 2.25, back)
	up = lerpf(up, 0.12, thrown)
	var spot := at + (Vector3(0.10, 0.04, 0.02) if eyes else Vector3(0.04, 0.30, 0.20)) * back + Vector3(-0.02, 0.05, -0.16) * thrown
	spot += Vector3(hold.lean * 0.10, hold.strain * 0.05, hold.strain * 0.08)
	# A little to the left at rest, so that the tip is in the middle of the picture.
	var turned := Basis(Vector3.UP, 0.13 * (1.0 - back) - hold.lean * 0.85) * Basis(Vector3.RIGHT, up)
	turned = turned * Basis(Vector3.BACK, -hold.lean * 0.45)
	var rod := Transform3D(turned, spot)
	var way := -turned.z
	var tool := Basis(way, turned.y, way.cross(turned.y))
	var knob := rod * (CRANK + Vector3(0, cos(hold.turn), sin(hold.turn)) * ARM)
	var side := Basis(-turned.x, turned.y, (-turned.x).cross(turned.y))
	return [rod, Melee.fist(Transform3D(tool, spot), spot, false), Melee.fist(Transform3D(side, knob), knob, true)]


## `h` is a mockup_human.gd that has just been posed. `after` is called once the rod is in its place.
static func hold_it(h: Node3D, rod: Node3D, hold: Hold, after := Callable()) -> void:
	if h.get("_dst") == null or not is_instance_valid(rod):
		return
	var body := h.global_basis.orthonormalized()
	var shoulders: Array[Vector3] = [h._bone_pos("upperarm_r"), h._bone_pos("upperarm_l")]
	var middle := Transform3D(body, (shoulders[0] + shoulders[1]) * 0.5)
	var at := along(HOLD, hold)
	rod.global_transform = middle * at[0]
	for i in 2:
		var side: String = ["r", "l"][i]
		var fist := middle * at[i + 1]
		h._reach_arm("upperarm_" + side, "lowerarm_" + side, "hand_" + side, fist.origin, shoulders[i] - body.y * 0.35 + body.x * (0.28 - 0.56 * i) + body.z * 0.2)
		h._set_wrist_basis("hand_" + side, fist.basis)
		h._pose_pistol_fingers(side, h.FIST_FINGERS)
	if after.is_valid():
		after.call()


## The same for first_person_preview.gd.
static func in_view(_view: Node3D, hold: Hold) -> Array[Transform3D]:
	return along(EYE_HOLD, hold, true)
