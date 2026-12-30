extends RefCounted
## Both arms round something that is carried in front, on a body and in first person. The body's own
## pose carries on underneath: legs, back and head stay as they are.

const Melee := preload("res://scripts/melee.gd")

const HOLD := Vector3(0.0, -0.34, -0.33)  # From between the shoulders to the handles.
const EYE_HOLD := Vector3(0.0, -0.36, -0.52)  # From the eye, in first person.
const HANDLES := 0.185  # How high up the thing they are.
const SAG := 0.012


## Where a hand closes on a handle that runs front to back at `at`, in a space whose -z is ahead.
static func fist_at(at: Vector3, left: bool) -> Transform3D:
	return Melee.fist(Transform3D(Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT), at), at, left)


## `h` is a mockup_human.gd that has just been posed. Puts `thing` into its hands, `apart` being how
## far each handle is from the middle of it.
static func hold(h: Node3D, thing: Node3D, apart: float) -> void:
	if h.get("_dst") == null or not is_instance_valid(thing):
		return
	var body := h.global_basis.orthonormalized()
	var left: Vector3 = h._bone_pos("upperarm_l")
	var right: Vector3 = h._bone_pos("upperarm_r")
	var middle := Transform3D(body, (left + right) * 0.5) * Transform3D(Basis(Vector3.RIGHT, -0.06), HOLD)
	thing.global_transform = middle * Transform3D(Basis.IDENTITY, Vector3(0, -HANDLES, 0))
	for side: String in ["l", "r"]:
		var way := -1.0 if side == "l" else 1.0
		var fist := middle * fist_at(Vector3(way * apart, 0.0, 0.0), side == "l")
		var shoulder: Vector3 = left if side == "l" else right
		h._reach_arm("upperarm_" + side, "lowerarm_" + side, "hand_" + side, fist.origin, shoulder - body.y * 0.3 + body.x * way * 0.2 + body.z * 0.25)
		h._set_wrist_basis("hand_" + side, fist.basis)
		h._pose_pistol_fingers(side, h.FIST_FINGERS)
