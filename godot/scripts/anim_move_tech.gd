extends RefCounted
## Third-person poses for the tactical moves: slide, dolphin dive, prone, vault and mantle.
## Called from mockup_human.gd after the weapon pose, so the gun can follow the moved body.
## Bones are only turned and the pelvis only moved, so every bone keeps its length.

# Slide: pelvis low, hips rolled back so the seat slides, torso leaned back.
const SLIDE_PELVIS_Y := 0.40  # Height of the pelvis over the feet while sliding.
const SLIDE_BACK := 0.10  # Metres the pelvis goes back.
const SLIDE_HIP_ROLL := 0.55  # Radians the pelvis turns back (negative leans the chest back).
const SLIDE_SPINE_BACK := 0.10

# Dive / prone: belly down, body level, legs back.
const PRONE_PELVIS_Y := 0.24
const PRONE_PITCH := -1.50  # Pelvis turned forward until the chest faces the ground.
const DIVE_PITCH := -1.30

var h: Node3D
var sk: Skeleton3D
var up := Vector3.UP
var fwd := Vector3.FORWARD
var right := Vector3.RIGHT
var origin := Vector3.ZERO
var phase := 0.5


func _init(human: Node3D) -> void:
	h = human
	sk = human.get("_dst")


func apply(kind: String, weight: float, move_phase: float) -> void:
	if sk == null or weight <= 0.001:
		return
	var basis := h.global_basis.orthonormalized()
	up = basis.y
	fwd = -basis.z
	right = basis.x
	origin = h.global_position
	phase = move_phase
	var gun_before := _shoulder_mid()
	var w := smoothstep(0.0, 1.0, weight)
	match kind:
		"slide":
			_slide(w)
		"dive":
			_prone(w, true)
		"prone":
			_prone(w, false)
		"vault":
			_vault(w, false)
		"mantle":
			_vault(w, true)
		_:
			return
	_follow_gun(gun_before, kind, w)


# --- Helpers --------------------------------------------------------------------------

func bone(bone_name: String) -> Vector3:
	var i := sk.find_bone(bone_name)
	return sk.to_global(sk.get_bone_global_pose(i).origin)


## A point by metres right, up from the feet and ahead of the body's origin.
func at(side: float, height: float, ahead: float) -> Vector3:
	return origin + right * side + up * height + fwd * ahead


func _shoulder_mid() -> Vector3:
	return (bone("upperarm_l") + bone("upperarm_r")) * 0.5


func turn(bone_name: String, axis: Vector3, angle: float) -> void:
	var i := sk.find_bone(bone_name)
	if i < 0 or absf(angle) < 0.0001:
		return
	var rig_axis := (sk.global_basis.orthonormalized().inverse() * axis).normalized()
	h._rotate_bone_global(i, Quaternion(rig_axis, angle))


func shift_pelvis(delta_world: Vector3) -> void:
	var pelvis := sk.find_bone("pelvis")
	var parent := sk.get_bone_parent(pelvis)
	var move := sk.global_basis.inverse() * delta_world
	if parent >= 0:
		move = sk.get_bone_global_pose(parent).basis.inverse() * move
	sk.set_bone_pose_position(pelvis, sk.get_bone_pose_position(pelvis) + move)


func move_pelvis_to(target: Vector3, w: float) -> void:
	shift_pelvis((target - bone("pelvis")) * w)


func height_of(p: Vector3) -> float:
	return (p - origin).dot(up)


## Two-bone reach that keeps the limb's lengths. The target is blended in by weight.
func reach(upper: String, lower: String, end: String, target: Vector3, pole: Vector3, w: float) -> void:
	var now := bone(end)
	h._reach_limb(sk.find_bone(upper), sk.find_bone(lower), sk.find_bone(end), now.lerp(target, w), pole)


func leg(side: String, foot: Vector3, pole: Vector3, w: float) -> void:
	reach("thigh_" + side, "calf_" + side, "foot_" + side, foot, pole, w)


## Turn the foot so ankle -> toe follows `dir`.
func point_foot(side: String, dir: Vector3, w: float) -> void:
	var f := sk.find_bone("foot_" + side)
	var b := sk.find_bone("ball_" + side)
	if f < 0 or b < 0:
		return
	var from := bone("ball_" + side) - bone("foot_" + side)
	var want := from.normalized().slerp(dir.normalized(), w)
	h._aim_bone(f, from, want)


func arm(side: String, hand: Vector3, pole: Vector3, w: float) -> void:
	reach("upperarm_" + side, "lowerarm_" + side, "hand_" + side, hand, pole, w)


# --- Poses ----------------------------------------------------------------------------

func _slide(w: float) -> void:
	var pelvis := bone("pelvis")
	# An absolute height, so a crouch clip underneath does not sink the slide into the floor.
	var target := pelvis - fwd * SLIDE_BACK + up * (SLIDE_PELVIS_Y - height_of(pelvis))
	move_pelvis_to(target, w)
	turn("pelvis", right, SLIDE_HIP_ROLL * w)
	turn("spine_01", right, SLIDE_SPINE_BACK * w)
	turn("spine_02", right, SLIDE_SPINE_BACK * 0.6 * w)
	# Head stays level and looks ahead.
	turn("neck_01", right, -0.26 * w)
	turn("Head", right, -0.22 * w)
	# Lead leg (left) stretched out ahead, knee a little bent, heel on the ground.
	leg("l", at(0.11, 0.08, 0.78), at(0.16, 0.9, 1.3), w)
	# Trailing leg folded under: knee down in front of the hip, shin tucked back.
	leg("r", at(-0.16, 0.09, -0.22), at(-0.28, 0.02, 0.50), w)


func _prone(w: float, diving: bool) -> void:
	var pelvis := bone("pelvis")
	var want := PRONE_PELVIS_Y + (0.12 if diving else 0.0)
	var target := pelvis + up * (want - height_of(pelvis))
	move_pelvis_to(target, w)
	turn("pelvis", right, (DIVE_PITCH if diving else PRONE_PITCH) * w)
	turn("spine_01", right, 0.08 * w)
	turn("spine_02", right, 0.06 * w)
	# Lift the head to look forward, sharing the bend between neck and head.
	turn("neck_01", right, 0.62 * w)
	turn("Head", right, 0.55 * w)
	var kick := sin(phase * TAU) * 0.06 if diving else 0.0
	leg("l", at(0.13, 0.17 + kick, -0.84), at(0.16, -0.6, -0.5), w)
	leg("r", at(-0.13, 0.17 - kick, -0.80), at(-0.16, -0.6, -0.5), w)
	# Toes pointed back, tops of the feet up.
	point_foot("l", -fwd + up * 0.12, w)
	point_foot("r", -fwd + up * 0.12, w)


func _vault(w: float, mantle: bool) -> void:
	var t := clampf(phase, 0.0, 1.0)
	var over := sin(t * PI)  # 0 at take-off and landing, 1 over the ledge.
	# Athletic forward lean over the obstacle, about 35 degrees.
	var lean := -0.50 if not mantle else -0.38
	turn("pelvis", right, lean * over * w)
	turn("spine_01", right, -0.12 * over * w)
	turn("spine_02", right, -0.08 * over * w)
	# Head stays up and looks ahead over the landing zone.
	turn("neck_01", right, 0.34 * over * w)
	turn("Head", right, 0.26 * over * w)
	# Lead leg (left): hip flexed forward, knee bent backward so the shin hangs down and back,
	# ready to land past the ledge. The knee pole stays ahead, so the knee never bends forward.
	var lead := at(0.12, 0.50 + 0.02 * over, 0.30 + 0.12 * over)
	leg("l", lead, at(0.16, 1.0, 1.2), over * w)
	# Trailing leg (right): thigh angled down and back, knee bent backward so the heel
	# tucks up behind the thigh. Pole ahead of the knee keeps the bend anatomical.
	var trail := at(-0.15, 0.86, -0.62)
	leg("r", trail, at(-0.18, 0.55, 0.9), over * w)
	point_foot("r", -fwd - up * 0.6, over * w)
	# Support hand (left) reaches down and out to the left, clear of the lead shin, toward the ledge top.
	arm("l", at(-0.34, 0.50, 0.22), at(-0.9, 0.9, -0.2), over * w)


func _follow_gun(shoulder_before: Vector3, kind: String, w: float) -> void:
	var rifle: Node3D = h.get("_rifle")
	var weapon := String(h.get("_weapon"))
	if rifle == null or not rifle.visible or weapon == "":
		return
	if h.is_pistol():
		h._pistol_hand_attach()
		return
	if not h._has_long_gun_pose():
		return
	var moved := (_shoulder_mid() - shoulder_before) * 1.0
	rifle.global_position += moved
	var gun := rifle.global_transform
	var points: Array = h.LONG_GUNS.get(weapon, [])
	if points.is_empty():
		return
	var size := gun.basis.get_scale().abs().x
	var right_wrist: Vector3 = gun * (h._on_gun(points[1]) + h.GRIP_TO_WRIST / size)
	var left_wrist: Vector3 = gun * h._support_wrist(points, size)
	var sr := bone("upperarm_r")
	var sl := bone("upperarm_l")
	h._reach_arm("upperarm_r", "lowerarm_r", "hand_r", right_wrist, sr - up * 0.28 + right * 0.14)
	if kind in ["vault", "mantle"]:
		return  # The support hand is planted on the ledge.
	h._reach_arm("upperarm_l", "lowerarm_l", "hand_l", left_wrist, sl - up * 0.28 - right * 0.16)
