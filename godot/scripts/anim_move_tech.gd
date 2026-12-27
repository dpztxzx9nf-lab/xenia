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
const DIVE_PELVIS_Y := 0.36
const LAND_TIME := 0.24  # From the flying pose down onto the belly.
const LEG_REACH := 0.988  # Of the leg's length: long, with a soft knee.
const CRAWL_STRIDE := 0.62  # Metres of travel per full elbow-knee cycle.

var h: Node3D
var sk: Skeleton3D
var up := Vector3.UP
var fwd := Vector3.FORWARD
var right := Vector3.RIGHT
var origin := Vector3.ZERO
var phase := 0.5
var _flat := 0.0  # 0 flying, 1 lying down
var _shown_at := -10  # The frame a dive or prone pose was last shown.
var _leg_long := {}
var _crawl := 0.0
var _crawl_frame := -1
var _crawl_sideways := false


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


## Which way a side of the body lies along `right`.
static func out(side: String) -> float:
	return -1.0 if side == "l" else 1.0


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
	# _aim_bone works in the skeleton's own space. World directions would twist the ankle by
	# however far the body has turned.
	var rig := sk.global_basis.orthonormalized().inverse()
	h._aim_bone(f, rig * from, rig * want)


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
	leg("l", at(-0.11, 0.08, 0.78), at(-0.16, 0.9, 1.3), w)
	# Trailing leg folded under: knee down in front of the hip, shin tucked back.
	leg("r", at(0.16, 0.09, -0.22), at(0.28, 0.02, 0.50), w)


func _prone(w: float, diving: bool) -> void:
	_settle(diving)
	_advance_crawl()
	# Where the clip underneath stands and holds its hands, before the hips carry them off.
	var before := {}
	for side: String in ["l", "r"]:
		before[side] = [bone("foot_" + side), bone("hand_" + side)]
	var pelvis := bone("pelvis")
	var aiming := _aiming() and not diving and _flat > 0.55
	var local: Vector2 = h.get("_local_move") if h.get("_local_move") is Vector2 else Vector2.ZERO
	var pace: float = float(h.get("_player_pace"))
	var crawling := not diving and _flat > 0.7 and pace > 0.08
	var want := lerpf(DIVE_PELVIS_Y, PRONE_PELVIS_Y, _flat)
	var pitch := lerpf(DIVE_PITCH, PRONE_PITCH, _flat)
	if aiming:
		want += 0.035
		pitch = lerpf(pitch, -1.28, 0.55)
	# Getting up keeps the belly-down legs from the dive fix, and lifts the hips first.
	if not diving:
		want += (1.0 - w) * 0.16
		pitch = lerpf(pitch, -0.55, (1.0 - w) * 0.45)
	var sway := 0.0
	if crawling:
		sway = sin(_crawl * TAU) * (0.018 if aiming else 0.032)
	var target := pelvis + up * (want - height_of(pelvis)) + right * sway
	move_pelvis_to(target, w)
	turn("pelvis", right, pitch * w)
	turn("spine_01", right, (0.12 if aiming else 0.08) * w)
	turn("spine_02", right, (0.10 if aiming else 0.06) * w)
	# Lift the head to look forward, sharing the bend between neck and head.
	turn("neck_01", right, (0.78 if aiming else 0.62) * w)
	turn("Head", right, (0.70 if aiming else 0.55) * w)
	# The way the front of the hips faces. Knees only ever bend that way, down or getting up.
	var front := fwd.rotated(right, pitch * w)
	if crawling:
		_crawl_body(before, front, w, local, aiming)
	else:
		for side: String in ["l", "r"]:
			_trail_leg(side, before[side][0], front, w)
			if String(h.get("_weapon")) == "":
				_dive_arm(side, before[side][1], w)
			elif aiming:
				_prone_aim_arm(side, before[side][1], w)


func _aiming() -> bool:
	return bool(h.get("_raise_gun")) or float(h.get("_pose_aim_weight")) > 0.35


func _advance_crawl() -> void:
	var frame := Engine.get_process_frames()
	if frame == _crawl_frame:
		return
	_crawl_frame = frame
	var pace: float = float(h.get("_player_pace"))
	if pace < 0.05 or _flat < 0.55:
		return
	var dt: float = h.get_process_delta_time()
	_crawl = fposmod(_crawl + pace * dt / CRAWL_STRIDE, 1.0)


func _crawl_body(before: Dictionary, front: Vector3, w: float, local: Vector2, aiming: bool) -> void:
	var cycle := _crawl
	var amp := 0.55 if aiming else 1.0
	var forward := local.y
	var side := local.x
	# Hold the last crawl axis through a shallow diagonal so the limbs never snap sideways.
	if _crawl_sideways:
		_crawl_sideways = absf(side) + 0.10 >= absf(forward)
	else:
		_crawl_sideways = absf(side) > absf(forward) + 0.10
	var along := 0.0 if _crawl_sideways else 1.0
	var dir := signf(forward) if along > 0.5 else 0.0
	if along < 0.5:
		dir = 0.0
	for i in 2:
		var side_name := "l" if i == 0 else "r"
		var lead := 0.0 if i == 0 else 0.5
		var wave := sin((cycle + lead) * TAU)
		var pull := maxf(wave, 0.0) * amp
		if along > 0.5:
			_crawl_leg(side_name, before[side_name][0], front, w, pull, dir)
			if String(h.get("_weapon")) == "" or aiming:
				_crawl_arm(side_name, before[side_name][1], w, pull, dir, aiming)
		else:
			_strafe_leg(side_name, before[side_name][0], front, w, pull, signf(side), aiming)
			if String(h.get("_weapon")) == "" or aiming:
				_strafe_arm(side_name, before[side_name][1], w, pull, signf(side), aiming)


func _crawl_leg(side: String, before: Vector3, front: Vector3, w: float, pull: float, dir: float) -> void:
	_straighten(["thigh_" + side, "calf_" + side, "foot_" + side, "ball_" + side], w * 0.35)
	var hip := bone("thigh_" + side)
	var reach := 0.10 + 0.16 * pull
	var ahead := (-0.42 + reach) * (1.0 if dir >= 0.0 else -1.0)
	if dir < 0.0:
		ahead = -0.28 - 0.12 * pull
	var foot := at(0.16 * out(side), 0.07 + 0.05 * pull, (hip - origin).dot(fwd) + ahead)
	leg(side, before.lerp(foot, w), hip.lerp(foot, 0.45) + front * 0.55 + up * 0.08, 1.0)
	point_foot(side, -fwd * (1.0 if dir >= 0.0 else -0.4) - up * 0.16, w)


func _crawl_arm(side: String, before: Vector3, w: float, pull: float, dir: float, aiming: bool) -> void:
	_straighten(["upperarm_" + side, "lowerarm_" + side, "hand_" + side], w * 0.4)
	var shoulder := bone("upperarm_" + side)
	var way := right * out(side)
	var reach := (0.16 if aiming else 0.22) + (0.10 if aiming else 0.16) * pull * (1.0 if dir >= 0.0 else -0.7)
	var hand := shoulder + fwd * reach + way * (0.08 if aiming else 0.12)
	hand += up * ((0.07 if aiming else 0.05) - height_of(hand) + 0.02 * pull)
	var pole := shoulder + way * 0.55 - up * 0.22 + fwd * 0.08
	arm(side, before.lerp(hand, w), pole, 1.0)


func _strafe_leg(side: String, before: Vector3, front: Vector3, w: float, pull: float, dir: float, aiming: bool) -> void:
	var hip := bone("thigh_" + side)
	var outward := out(side) * dir
	var step := (0.06 if aiming else 0.11) * pull * outward
	var foot := at(0.18 * out(side) + step, 0.07 + 0.03 * pull, (hip - origin).dot(fwd) - 0.38)
	leg(side, before.lerp(foot, w), hip.lerp(foot, 0.5) + front * 0.5, 1.0)
	point_foot(side, -fwd - up * 0.14, w)


func _strafe_arm(side: String, before: Vector3, w: float, pull: float, dir: float, aiming: bool) -> void:
	var shoulder := bone("upperarm_" + side)
	var way := right * out(side)
	var step := (0.05 if aiming else 0.10) * pull * (out(side) * dir)
	var hand := shoulder + fwd * (0.14 if aiming else 0.18) + way * (0.10 + step)
	hand += up * ((0.06 if aiming else 0.05) - height_of(hand))
	arm(side, before.lerp(hand, w), shoulder + way * 0.5 - up * 0.2, 1.0)


func _prone_aim_arm(side: String, before: Vector3, w: float) -> void:
	_crawl_arm(side, before, w, 0.15, 1.0, true)


## Ease from flying to lying. A pose that has only just begun starts where it belongs.
func _settle(diving: bool) -> void:
	var frame := Engine.get_process_frames()
	var goal := 0.0 if diving else 1.0
	if frame - _shown_at > 8:
		_flat = goal
	elif frame != _shown_at:  # Other players' bodies are posed twice in one frame.
		_flat = move_toward(_flat, goal, h.get_process_delta_time() / LAND_TIME)
	_shown_at = frame


## Forget the running or jumping stride underneath. Aiming a bent, half-turned limb straight
## back would carry its twist along and wring the skin at the hip and knee.
func _straighten(bones: Array[String], w: float) -> void:
	for named in bones:
		var i := sk.find_bone(named)
		if i >= 0:
			var rest := sk.get_bone_rest(i).basis.get_rotation_quaternion()
			sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(rest, w))


## One leg stretched out behind its own hip.
func _trail_leg(side: String, before: Vector3, front: Vector3, w: float) -> void:
	_straighten(["thigh_" + side, "calf_" + side, "foot_" + side, "ball_" + side], w)
	var hip := bone("thigh_" + side)
	if not _leg_long.has(side):
		_leg_long[side] = hip.distance_to(bone("calf_" + side)) + bone("calf_" + side).distance_to(bone("foot_" + side))
	var lift := lerpf(0.31 + 0.03 * out(side), 0.085, _flat)
	var aside := lerpf(0.12, 0.17, _flat)
	var drop := height_of(hip) - lift
	var long: float = float(_leg_long[side]) * (LEG_REACH - (0.02 * (1.0 - _flat) if side == "r" else 0.0))
	var back := sqrt(maxf(long * long - drop * drop, 0.01))
	var foot := at(aside * out(side), lift, (hip - origin).dot(fwd) - back)
	var target := before.lerp(foot, w)
	reach("thigh_" + side, "calf_" + side, "foot_" + side, target, hip.lerp(target, 0.5) + front * 0.7, 1.0)
	# Toes pointed back, tops of the feet to the ground.
	point_foot(side, -fwd - up * lerpf(0.45, 0.18, _flat), w)


## Empty hands reach ahead in the air and lie beside the shoulders on the ground.
func _dive_arm(side: String, before: Vector3, w: float) -> void:
	_straighten(["upperarm_" + side, "lowerarm_" + side, "hand_" + side], w)
	var shoulder := bone("upperarm_" + side)
	var way := right * out(side)
	var flying := shoulder + fwd * 0.44 + way * 0.05 + up * 0.02
	var lying := shoulder + fwd * 0.20 + way * 0.10
	lying += up * (0.05 - height_of(lying))
	var pole := shoulder + way * 0.6 - up * 0.25
	reach("upperarm_" + side, "lowerarm_" + side, "hand_" + side, before.lerp(flying.lerp(lying, _flat), w), pole, 1.0)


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
	var lead := at(-0.12, 0.50 + 0.02 * over, 0.30 + 0.12 * over)
	leg("l", lead, at(-0.16, 1.0, 1.2), over * w)
	# Trailing leg (right): thigh angled down and back, knee bent backward so the heel
	# tucks up behind the thigh. Pole ahead of the knee keeps the bend anatomical.
	var trail := at(0.15, 0.86, -0.62)
	leg("r", trail, at(0.18, 0.55, 0.9), over * w)
	point_foot("r", -fwd - up * 0.6, over * w)
	# Support hand (left) reaches down and out to the left, clear of the lead shin, toward the ledge top.
	arm("l", at(-0.34, 0.50, 0.22), at(-0.9, 0.9, -0.2), over * w)


# --- Climbs fitted to the ledge -------------------------------------------------------
# The clip climbs one height of ledge. This bends the body until the palms lie on the lip that is
# really there, and leads the feet clear of it and down onto the top. Everything is worked out
# from the ledge and how far the move has come, so it comes out the same for other players' bodies.

const HOIST := 0.55  # HOIST_PART of parkour_mantle.gd: until then the arms do the work.
const GRIP := Vector3(0.21, 0.06, 0.035)  # Of a wrist from the middle of the lip: aside, in, up.
const ARM_REACH := 0.97
const BEND := 1.05  # The furthest the chest leans down to a low lip, in radians.
const SINK := 0.42  # And the hips come down.
const HIPS_LEAST := 0.42
const STEP_SINK := 0.24  # A deep step up, so the leading foot reaches the top.
const FOOT_ASIDE := 0.12
const LEDGE_FAR := 4.0
const ARMS_DOWN := 0.95  # ARMS_UP of parkour_mantle.gd: a lower lip is stepped up to from the ground.

var _lip := Vector3.ZERO
var _in := Vector3.FORWARD
var _aside := Vector3.RIGHT


func warp(ledge: Dictionary, t: float) -> void:
	up = h.global_basis.orthonormalized().y
	origin = h.global_position
	_lip = ledge["lip"]
	_in = (ledge["way"] as Vector3).slide(up).normalized()
	_aside = _in.cross(up)
	fwd = _in
	right = _aside
	var gun_before := _shoulder_mid()
	var over: bool = ledge["over"]
	var into := (origin - _lip).dot(_in)
	var step := clampf((t - HOIST) / (1.0 - HOIST), 0.0, 1.0)
	# How firmly the hands hold, and how deep the step up is.
	var hold := smoothstep(0.0, 0.10, t)
	var sink := 0.0
	if over:
		hold *= 1.0 - smoothstep(-0.10, 0.25, into)
	else:
		hold *= 1.0 - smoothstep(0.22, 0.55, step)
		sink = STEP_SINK * sin(clampf((step - 0.05) / 0.9, 0.0, 1.0) * PI)
	# The other one has the weapon, or on a vault is thrown wide for balance.
	var hands: Array[String] = ["l"]
	if not over and String(h.get("_weapon")) == "":
		hands.append("r")
	var clear := {}
	for side: String in ["l", "r"]:
		clear[side] = _on_lip(bone("foot_" + side))
	_reach_down(hold, sink, hands)
	if not over and hands.size() == 1:
		# The hand on the weapon goes where the shoulders do. Keep it out of the wall.
		var held := _on_lip(bone("hand_r") + _shoulder_mid() - gun_before)
		shift_pelvis(-_in * maxf(minf(held.y, -held.z), 0.0))
	for side in hands:
		_grip(side, hold)
	for side: String in ["l", "r"]:
		if over:
			_clear_foot(side, clear[side], float(ledge["deep"]))
		else:
			_climb_foot(side, clear[side], t, step, ledge)
	_follow_gun(gun_before, "mantle", 1.0)


## Metres aside, in past the face and over the top.
func _on_lip(p: Vector3) -> Vector3:
	return Vector3((p - _lip).dot(_aside), (p - _lip).dot(_in), (p - _lip).dot(up))


func _from_lip(p: Vector3) -> Vector3:
	return _lip + _aside * p.x + _in * p.y + up * p.z


func _palm(side: String) -> Vector3:
	return _from_lip(Vector3(out(side) * GRIP.x, GRIP.y, GRIP.z))


func _arm_long(side: String) -> float:
	return bone("upperarm_" + side).distance_to(bone("lowerarm_" + side)) + bone("lowerarm_" + side).distance_to(bone("hand_" + side))


## Lean and sink until the arms reach the lip. Does nothing for a lip already within reach.
func _reach_down(hold: float, sink: float, hands: Array[String]) -> void:
	var long := _arm_long("l") * ARM_REACH
	var over_lip := _on_lip(_shoulder_mid() if hands.size() > 1 else bone("upperarm_l")).z - GRIP.z
	var lean := smoothstep(0.0, 1.0, (over_lip - long * 0.75) / 0.5) * BEND * hold
	turn("pelvis", right, -lean * 0.55)
	turn("spine_01", right, -lean * 0.25)
	turn("spine_02", right, -lean * 0.20)
	turn("neck_01", right, lean * 0.40)
	turn("Head", right, lean * 0.30)
	var down := sink
	for side in hands:
		var gap := _palm(side) - bone("upperarm_" + side)
		var level := minf(gap.slide(up).length(), long)
		down = maxf(down, clampf(-gap.dot(up) - sqrt(long * long - level * level), 0.0, SINK) * hold)
	down = minf(down, maxf(height_of(bone("pelvis")) - HIPS_LEAST, 0.0))
	shift_pelvis(-up * down)


func _grip(side: String, hold: float) -> void:
	var shoulder := bone("upperarm_" + side)
	var palm := _palm(side)
	var long := _arm_long(side)
	# Let go of what is out of reach.
	hold *= 1.0 - smoothstep(long * 1.02, long * 1.3, shoulder.distance_to(palm))
	# Up in front of the face, not through it.
	var at_lip := _on_lip(bone("hand_" + side).lerp(palm, hold))
	var inside := at_lip.z < 0.0 and _on_lip(origin).y < 0.0
	if inside:
		at_lip.y = minf(at_lip.y, lerpf(-0.05, GRIP.y, smoothstep(-0.10, 0.0, at_lip.z)))
	elif hold <= 0.001:
		return
	arm(side, _from_lip(at_lip), shoulder.lerp(palm, 0.5) + _aside * out(side) * 0.45 - _in * 0.25, 1.0)
	# The palm flat on the top, the fingers over the lip and in.
	var hand := sk.find_bone("hand_" + side)
	var knuckle := bone("middle_01_" + side) - bone("hand_" + side)
	var rig := sk.global_basis.orthonormalized().inverse()
	h._aim_bone(hand, rig * knuckle, rig * knuckle.normalized().slerp((_in - up * 0.12).normalized(), hold))


## Going over in one stride: tucked up as far as it takes to clear the lip and the far edge.
func _clear_foot(side: String, from: Vector3, deep: float) -> void:
	var sole := _sole(side)
	var near := smoothstep(-0.55, -0.20, from.y) * (1.0 - smoothstep(deep + 0.12, deep + 0.45, from.y))
	var least := lerpf(_on_lip(origin).z, 0.05, near) + sole
	_put_foot(side, Vector3(from.x, from.y, maxf(from.z, least)), _in * 0.6 + up * 0.25, 1.0)


## Up onto the top: braced on the face while the arms pull, then the right foot over the lip and
## down where it will stand, and the left one after it.
func _climb_foot(side: String, from: Vector3, t: float, step: float, ledge: Dictionary) -> void:
	var sole := _sole(side)
	var feet := _on_lip(origin)
	var leads := side == "r"
	var off_ground := smoothstep(0.02, 0.30, float(ledge["top"]) - ARMS_DOWN)
	var brace := Vector3(out(side) * 0.15, minf(feet.y + 0.10, -0.24), feet.z + sole)
	brace = brace.lerp(Vector3(out(side) * 0.17, -0.17, minf(feet.z + (0.40 if leads else 0.16), -0.16)), off_ground)
	var stand := Vector3(out(side) * FOOT_ASIDE, float(ledge["deep"]) + (-0.06 if leads else 0.04), sole)
	var part := smoothstep(0.0, 0.52, step) if leads else smoothstep(0.38, 0.95, step)
	# Up first, then in, then down.
	var goal := Vector3(lerpf(brace.x, stand.x, part), lerpf(brace.y, stand.y, smoothstep(0.30, 1.0, part)), lerpf(brace.z, stand.z, smoothstep(0.0, 0.42, part)) + 0.10 * sin(part * PI))
	var knee := (_in * 0.25 + _aside * out(side) * 0.45).lerp(_in * 0.6 + up * 0.3, part)
	_put_foot(side, from.lerp(goal, smoothstep(0.0, 0.12, t)), knee, 1.0)
	var toes := (_in * 0.35 + up).lerp(_toes_flat(side), 1.0 - off_ground * (1.0 - part))
	point_foot(side, toes, smoothstep(0.0, 0.12, t))


func _put_foot(side: String, at_lip: Vector3, knee: Vector3, w: float) -> void:
	var foot := _from_lip(at_lip)
	leg(side, foot, bone("thigh_" + side).lerp(foot, 0.5) + knee, w)


## The height of an ankle over the ground when standing.
func _sole(side: String) -> float:
	return h._global_rest(sk, sk.find_bone("foot_" + side)).origin.y


## From the ankle to the ball of a foot standing flat.
func _toes_flat(side: String) -> Vector3:
	var gap: Vector3 = h._global_rest(sk, sk.find_bone("ball_" + side)).origin - h._global_rest(sk, sk.find_bone("foot_" + side)).origin
	return _in * Vector2(gap.x, gap.z).length() + up * gap.y


# Sharing it: [lip, way in, 1 for over, metres past the lip, height of the lip from the start].

static func pack_ledge(ledge: Dictionary) -> Array:
	var lip: Vector3 = ledge["lip"]
	var way: Vector3 = ledge["way"]
	var sent: Array = [lip.x, lip.y, lip.z, way.x, way.y, way.z, float(ledge["over"]), ledge["deep"], ledge["top"]]
	return sent.map(func(part: float) -> float: return snappedf(part, 0.01))


## Empty if it is nonsense, or not about a ledge right there.
static func read_ledge(sent: Variant, frame: Vector3, near: Vector3) -> Dictionary:
	if typeof(sent) != TYPE_ARRAY or sent.size() != 9 or sent.any(func(part: Variant) -> bool: return typeof(part) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(part)):
		return {}
	var lip := Vector3(sent[0], sent[1], sent[2]) - frame
	var way := Vector3(sent[3], sent[4], sent[5])
	if lip.distance_to(near) > LEDGE_FAR or absf(way.length() - 1.0) > 0.1:
		return {}
	return {"lip": lip, "way": way.normalized(), "over": float(sent[6]) > 0.5, "deep": clampf(sent[7], 0.0, LEDGE_FAR), "top": clampf(sent[8], 0.0, LEDGE_FAR)}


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
