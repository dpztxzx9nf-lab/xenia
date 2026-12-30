extends RefCounted
## Third-person poses for the tactical moves: slide, dolphin dive, prone, vault and mantle.
## Called from mockup_human.gd after the weapon pose, so the gun can follow the moved body.
## Bones are only turned and the pelvis only moved, so every bone keeps its length.

# Slide: pelvis low, hips rolled back so the seat slides, torso leaned back.
const SLIDE_PELVIS_Y := 0.34  # Height of the pelvis over the feet while sliding.
const SLIDE_BACK := 0.16  # Metres the pelvis is behind the feet's middle.
const SLIDE_ARMS_DOWN := 0.8
const SLIDE_HIP_ROLL := 0.46  # Radians the pelvis turns back (negative leans the chest back).
const SLIDE_SPINE_BACK := -0.06

# Dive / prone: belly down, body level, legs back.
const PRONE_PELVIS_Y := 0.155
const PRONE_PITCH := -1.54  # Pelvis turned forward until the chest faces the ground.
const DIVE_PITCH := -1.30
const DIVE_PELVIS_Y := 0.36
const LAND_TIME := 0.24  # From the flying pose down onto the belly.
const LEG_REACH := 0.988  # Of the leg's length: long, with a soft knee.
const STIR_TIME := 0.22
const CRAWL_STRIDE := 1.12  # Metres of travel per full elbow-knee cycle.
# The army crawl, keyed by hand and checked against recordings of people crawling on their elbows. One
# full cycle of the left elbow, the right knee and the right ankle: how far out to its side, how high,
# and how far ahead of the hips. It starts with that elbow and knee furthest forward. Both then
# push the body on, and the other pair follows half a cycle later.
const CRAWL_BEATS: Array[float] = [0.0, 0.16, 0.32, 0.55, 0.76, 0.89]
const CRAWL_ELBOW: Array[Vector3] = [Vector3(0.31, 0.0, 0.67), Vector3(0.28, 0.0, 0.53), Vector3(0.27, 0.0, 0.40), Vector3(0.32, 0.01, 0.22), Vector3(0.38, 0.08, 0.45), Vector3(0.35, 0.06, 0.64)]
const CRAWL_KNEE: Array[Vector3] = [Vector3(0.44, 0.06, 0.02), Vector3(0.38, 0.06, -0.18), Vector3(0.20, 0.07, -0.40), Vector3(0.15, 0.07, -0.42), Vector3(0.17, 0.08, -0.40), Vector3(0.35, 0.10, -0.20)]
const CRAWL_ANKLE: Array[Vector3] = [Vector3(0.22, 0.07, -0.38), Vector3(0.21, 0.07, -0.60), Vector3(0.18, 0.09, -0.84), Vector3(0.15, 0.10, -0.86), Vector3(0.17, 0.10, -0.82), Vector3(0.23, 0.11, -0.57)]
const CRAWL_MOST := 1.6  # Meters a second.
const CRAWL_RISE := 0.045  # The hips lift as the knee pushes past.
const CRAWL_ROLL := 0.56  # Radians: the hip of the drawn-up knee comes up,
const CRAWL_REACH := 0.26  # and the shoulder of the reaching elbow goes ahead.
const BED_TIME := 0.09  # Seconds to settle onto ground that slopes another way.
const BED_SEEN := 28.0  # Further from the camera than this, the ground is taken as level.
const GROUND_MASK := 1
const LEAST_LEVEL := 0.68  # Steeper than about 47 degrees nobody lies on it.
const CRADLE_TIME := 0.24
# How far the back arches, up on the elbows with a gun and lower without, from the hips up.
const PROPPED := [0.12, 0.20, 0.20]
const LOW := [0.05, 0.10, 0.12]

var h: Node3D
var sk: Skeleton3D
var up := Vector3.UP
const LOW_GRIP := 0.16  # The lowest a gripping hand is off the ground, lying down.
var fwd := Vector3.FORWARD
var right := Vector3.RIGHT
var origin := Vector3.ZERO
var phase := 0.5
var _flat := 0.0  # 0 flying, 1 lying down
var _bed := Vector3.ZERO  # Straight up from the ground lain on.
var _bed_at := -10
var _tilt := Quaternion.IDENTITY  # From the body's own upright to that.
var _touched := {}
var _held := {}  # How firmly each hand holds the ledge.
var _climbed := 1.0
var _leaned := 0.0
var _dipped := 0.0
var _shown_at := -10  # The frame a dive or prone pose was last shown.
var _leg_long := {}
var _crawl := 0.0
var _stir := 0.0  # 0 lying still, 1 crawling
var _crawl_sideways := false
var _cradle := 0.0  # 1 with the gun lying over the forearms, as it is carried along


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
	_lie_on_ground(kind)
	var gun_before := bone("upperarm_r") if kind in ["dive", "prone"] else _shoulder_mid()
	var w := smoothstep(0.0, 1.0, weight)
	match kind:
		"slide":
			_slide(w)
		"dive":
			_prone(w, true)
		"prone":
			_prone(w, false)
		"vault", "mantle":
			_vault(w)
		_:
			return
	_follow_gun(gun_before, kind, w)


## Whoever lies or slides lies along the ground, whichever way it slopes.
func _lie_on_ground(kind: String) -> void:
	var frame := Engine.get_process_frames()
	if frame != _bed_at:
		var goal := _ground_under() if kind in ["prone", "slide"] else up
		_bed = goal if frame - _bed_at > 8 or _bed == Vector3.ZERO else _bed.slerp(goal, 1.0 - exp(-h.get_process_delta_time() / BED_TIME)).normalized()
		_bed_at = frame
	_tilt = Quaternion(up, _bed) if up.dot(_bed) < 0.99999 else Quaternion.IDENTITY
	up = _tilt * up
	fwd = _tilt * fwd
	right = _tilt * right


## Which way is up from the ground, between what is under the chest and under the shins.
func _ground_under() -> Vector3:
	var world: World3D = h.get_world_3d()
	var camera: Camera3D = h.get_viewport().get_camera_3d()
	if camera == null or camera.global_position.distance_squared_to(origin) > BED_SEEN * BED_SEEN or not h.get("_player_grounded"):
		return up
	var skip: Array[RID] = []
	var body: Node = h.bearer()
	if body is CollisionObject3D:
		skip.append((body as CollisionObject3D).get_rid())
	var ends: Array[Vector3] = []
	for ahead: float in [0.45, -0.75]:
		var spot := origin + fwd * ahead
		var ray := PhysicsRayQueryParameters3D.create(spot + up * 0.7, spot - up * 0.7, GROUND_MASK, skip)
		var hit := world.direct_space_state.intersect_ray(ray)
		if hit.is_empty() or (hit["normal"] as Vector3).dot(up) < LEAST_LEVEL:
			return up
		ends.append(hit["position"])
		ends.append(hit["normal"])
	var along := (ends[0] - ends[2]).normalized()
	var lie := (ends[1] + ends[3]).slide(along).normalized()
	return lie if lie.dot(up) > LEAST_LEVEL else up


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
	h._reach_limb(sk.find_bone(upper), sk.find_bone(lower), sk.find_bone(end), bone(end).lerp(target, w), pole)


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
	# Nothing is left of the stride or crouch underneath, which changes while the slide lasts.
	_square_up(w)
	for side: String in ["l", "r"]:
		_straighten(["thigh_" + side, "calf_" + side, "foot_" + side, "ball_" + side], w)
	move_pelvis_to(at(0.0, SLIDE_PELVIS_Y, -SLIDE_BACK), w)
	turn("pelvis", right, SLIDE_HIP_ROLL * w)
	turn("spine_01", right, SLIDE_SPINE_BACK * w)
	turn("spine_02", right, SLIDE_SPINE_BACK * w)
	if h._has_long_gun_pose():
		# The support arm comes forward, as it does standing.
		var across := -float(h.LONG_GUNS[h.get("_weapon")][3]) * 0.8 * w
		turn("spine_03", up, across)
		turn("neck_01", up, -across)
	elif not h.is_pistol():
		# Arms with nothing to aim, or something to swing, don't go back with the body.
		for side: String in ["l", "r"]:
			turn("upperarm_" + side, right, -SLIDE_ARMS_DOWN * w)
	# Head stays level and looks ahead.
	var back := SLIDE_HIP_ROLL + SLIDE_SPINE_BACK * 2.0
	turn("neck_01", right, -back * 0.5 * w)
	turn("Head", right, -back * 0.4 * w)
	# Lead leg (left) stretched out ahead, knee a little bent, heel on the ground.
	leg("l", at(-0.11, 0.09, 0.70), at(-0.16, 0.9, 1.3), w)
	# Trailing leg folded under: knee down in front of the hip, shin tucked back.
	leg("r", at(0.16, 0.09, -0.22), at(0.28, 0.02, 0.50), w)
	point_foot("l", fwd * 0.45 + up * 0.8, w)
	point_foot("r", -fwd * 0.6 - up * 0.5, w)


func _prone(w: float, diving: bool) -> void:
	_settle(diving)
	_advance_crawl(diving)
	# Where the clip underneath stands and holds its hands, before the hips carry them off.
	var before := {}
	for side: String in ["l", "r"]:
		before[side] = [bone("foot_" + side), bone("hand_" + side)]
	var armed := String(h.get("_weapon")) != ""
	var aiming := _aiming() and not diving and _flat > 0.55
	var local: Vector2 = h.get("_local_move") if h.get("_local_move") is Vector2 else Vector2.ZERO
	# Sliding out of a dive is no crawl yet.
	var crawling := not diving and _flat > 0.7 and local.length() > 0.08 and float(h.get("_player_pace")) < CRAWL_MOST
	_stir = move_toward(_stir, 1.0 if crawling else 0.0, h.get_process_delta_time() / STIR_TIME)
	if crawling:
		# Keep to the last way through a shallow diagonal, so the limbs never snap sideways.
		_crawl_sideways = absf(local.x) > absf(local.y) + (-0.10 if _crawl_sideways else 0.10)
	var carrying := crawling and not aiming and float(h.get("_reload_phase")) < 0.0
	_cradle = move_toward(_cradle, 1.0 if carrying else 0.0, h.get_process_delta_time() / CRADLE_TIME)
	# The clip underneath may stand, crouch or run. Lying down starts from a straight back.
	_square_up(w)
	var pitch := lerpf(DIVE_PITCH, PRONE_PITCH, _flat)
	var beat := cos(_crawl * TAU) * smoothstep(0.0, 1.0, _stir)
	var pelvis := bone("pelvis")
	var rise := CRAWL_RISE * (0.5 - 0.5 * cos(_crawl * TAU * 2.0)) * _stir
	move_pelvis_to(pelvis + up * (lerpf(DIVE_PELVIS_Y, PRONE_PELVIS_Y, _flat) + rise - height_of(pelvis)), w)
	turn("pelvis", right, pitch * w)
	turn("pelvis", fwd, -beat * CRAWL_ROLL * w)
	turn("pelvis", up, beat * 0.17 * w)
	# Facing uphill the ground already lifts the chest, and downhill the head comes up further.
	var bent := pitch + asin(clampf(fwd.dot(_tilt.inverse() * up), -1.0, 1.0)) * 0.8
	for part in 3:
		# Up on the elbows with a gun in hand, and lower to crawl with it.
		var arch := lerpf(float(PROPPED[part]), float(LOW[part]), _cradle if armed else 1.0)
		var share := lerpf(0.05, arch, _flat)
		bent += share
		turn("spine_0%d" % (part + 1), right, share * w)
		# The chest rolls back towards level and turns its reaching shoulder ahead.
		turn("spine_0%d" % (part + 1), fwd, beat * CRAWL_ROLL * 0.27 * w)
		turn("spine_0%d" % (part + 1), up, -beat * (CRAWL_REACH + 0.17) / 3.0 * w)
	# Eyes ahead, with the bend shared between neck and head.
	turn("neck_01", right, -bent * 0.42 * w)
	turn("Head", right, -bent * 0.52 * w)
	turn("neck_01", up, beat * CRAWL_REACH * 0.5 * w)
	turn("Head", up, beat * CRAWL_REACH * 0.5 * w)
	turn("Head", fwd, beat * CRAWL_ROLL * 0.17 * w)
	# The way the front of the hips faces. Knees only ever bend that way, down or getting up.
	var front := fwd.rotated(right, pitch * w)
	for i in 2:
		var side := "l" if i == 0 else "r"
		var pull := maxf(sin((_crawl + 0.5 * i) * TAU), 0.0) * (0.55 if aiming else 1.0) * _stir
		_lying_leg(side, before[side][0], front, w, pull, local.x)
		if not armed or aiming:
			_lying_arm(side, before[side][1], w, pull, local, aiming)
		if _cradle > 0.0 and not h._has_long_gun_pose():
			var elbow := crawl_point(CRAWL_ELBOW, side)
			var share := smoothstep(0.0, 1.0, _cradle) * w
			arm(side, elbow + fwd * 0.23 - right * out(side) * 0.11 + up * 0.03, bone("lowerarm_" + side).lerp(elbow, share), share)
			if not armed or side == "l":
				_palm_down(side, w)


## Where that elbow, knee or ankle is in the crawl right now. The left elbow and right knee lead.
func crawl_point(path: Array[Vector3], side: String) -> Vector3:
	var t := fposmod(_crawl + (0.5 if (side == "r") == (path == CRAWL_ELBOW) else 0.0), 1.0)
	var i := CRAWL_BEATS.size() - 1
	while CRAWL_BEATS[i] > t:
		i -= 1
	var n := CRAWL_BEATS.size()
	var next := (i + 1) % n
	var from := CRAWL_BEATS[i]
	var to := CRAWL_BEATS[next] if next > 0 else 1.0
	var p := path[i].cubic_interpolate(path[next], path[(i + n - 1) % n], path[(i + 2) % n], (t - from) / (to - from))
	return at(p.x * out(side), maxf(p.y, 0.0), p.z + (bone("pelvis") - origin).dot(fwd))


func _aiming() -> bool:
	return bool(h.get("_raise_gun")) or float(h.get("_pose_aim_weight")) > 0.35


func _advance_crawl(diving: bool) -> void:
	var pace: float = float(h.get("_player_pace"))
	if not diving and pace > 0.05 and _flat > 0.55:
		var back: Variant = h.get("_local_move")
		if back is Vector2 and not _crawl_sideways and (back as Vector2).y < 0.0:
			pace = -pace
		_crawl = fposmod(_crawl + pace * h.get_process_delta_time() / CRAWL_STRIDE, 1.0)


## One leg stretched out behind its own hip. Crawling, one knee after the other is drawn up along
## the ground, out to its side.
func _lying_leg(side: String, before: Vector3, front: Vector3, w: float, pull: float, sideways: float) -> void:
	_straighten(["thigh_" + side, "calf_" + side, "foot_" + side, "ball_" + side], w)
	var hip := bone("thigh_" + side)
	var way := right * out(side)
	var lift := lerpf(0.31 + 0.03 * out(side), 0.08, _flat)
	var drop := height_of(hip) - lift
	var long := _leg_length(side) * (LEG_REACH - (0.02 * (1.0 - _flat) if side == "r" else 0.0))
	var back := lerpf(sqrt(maxf(long * long - drop * drop, 0.01)), 0.68 if _crawl_sideways else 0.50, pull)
	var aside := lerpf(0.12, 0.17, _flat) + (0.11 * signf(sideways) * out(side) if _crawl_sideways else 0.09) * pull
	var target := before.lerp(at(aside * out(side), lift, (hip - origin).dot(fwd) - back), w)
	var knee := hip.lerp(target, 0.5) + front.slerp((way - up * 0.15).normalized(), _stir) * 0.6
	var toes := -fwd + way * 0.45 * pull - up * lerpf(0.45, 0.17, _flat)
	if not _crawl_sideways and _stir > 0.0:
		var share := smoothstep(0.0, 1.0, _stir) * w
		target = target.lerp(crawl_point(CRAWL_ANKLE, side), share)
		knee = knee.lerp(crawl_point(CRAWL_KNEE, side), share)
		# The toes dig in behind and lie out to the side under the drawn-up knee.
		toes = toes.lerp(-fwd * 0.8 + way * 0.5 - up * 0.45, share)
	leg(side, target, knee, 1.0)
	_roll_thigh(side, w)
	# Toes pointed back, tops of the feet to the ground.
	point_foot(side, toes, w)


## Turn the thigh about its own length until the knee folds the way a knee does. Drawn up beside
## the body, a leg rolls outwards at the hip.
func _roll_thigh(side: String, w: float) -> void:
	var thigh := sk.find_bone("thigh_" + side)
	var calf := sk.find_bone("calf_" + side)
	var hip := sk.get_bone_global_pose(thigh)
	var shin := sk.get_bone_global_pose(calf)
	var ankle := sk.get_bone_global_pose(sk.find_bone("foot_" + side)).origin
	var along := (shin.origin - hip.origin).normalized()
	var folds := along.cross((ankle - shin.origin).normalized())
	# Next to nothing shows which way a straight leg folds.
	var share := smoothstep(0.10, 0.45, folds.length()) * w
	if share <= 0.0:
		return
	var hinge := hip.basis * (sk.get_bone_global_rest(thigh).basis.inverse() * Vector3.RIGHT)
	var roll := Quaternion(along, hinge.slide(along).signed_angle_to(folds, along) * share)
	h._rotate_bone_global(thigh, roll)
	# The shin rolls with it and still points where it did.
	var down := (ankle - shin.origin).normalized()
	h._rotate_bone_global(calf, Quaternion(roll * down, down))


## Empty hands reach ahead in the air, lie beside the shoulders on the ground, and pull along it.
func _lying_arm(side: String, before: Vector3, w: float, pull: float, local: Vector2, aiming: bool) -> void:
	_straighten(["upperarm_" + side, "lowerarm_" + side, "hand_" + side], w)
	var shoulder := bone("upperarm_" + side)
	var way := right * out(side)
	var flying := shoulder + fwd * 0.44 + way * 0.05 + up * 0.02
	var reach := (0.16 if aiming else 0.20) + (0.10 if aiming else 0.26) * pull * (0.0 if _crawl_sideways else (1.0 if local.y >= 0.0 else -0.4))
	var lying := shoulder + fwd * reach + way * (0.08 if aiming else 0.12)
	if _crawl_sideways:
		lying += right * signf(local.x) * 0.12 * pull
	lying += up * ((0.07 if aiming else 0.05) - height_of(lying) + 0.03 * pull)
	arm(side, before.lerp(flying.lerp(lying, _flat), w), shoulder + way * 0.55 - up * 0.12, 1.0)
	_palm_down(side, w)


func _palm_down(side: String, w: float) -> void:
	var fingers := (fwd - right * out(side) * 0.15).normalized()
	var thumb := (-right * out(side)).slide(fingers).normalized()
	h._set_wrist_basis("hand_" + side, Basis(fingers.cross(thumb), fingers, thumb), w)


func _leg_length(side: String) -> float:
	if not _leg_long.has(side):
		_leg_long[side] = bone("thigh_" + side).distance_to(bone("calf_" + side)) + bone("calf_" + side).distance_to(bone("foot_" + side))
	return _leg_long[side]


## The hips level and facing ahead, and a straight back and neck.
func _square_up(w: float) -> void:
	var pelvis := sk.find_bone("pelvis")
	var now := sk.get_bone_global_pose(pelvis).basis.get_rotation_quaternion()
	var still: Quaternion = h._global_rest(sk, pelvis).basis.get_rotation_quaternion()
	var rig := sk.global_basis.orthonormalized().get_rotation_quaternion()
	still = rig.inverse() * _tilt * rig * still
	h._rotate_bone_global(pelvis, now.slerp(still, w) * now.inverse())
	_straighten(["spine_01", "spine_02", "spine_03", "neck_01", "Head"], w)


## Ease from flying to lying. A pose that has only just begun starts where it belongs.
func _settle(diving: bool) -> void:
	var frame := Engine.get_process_frames()
	var goal := 0.0 if diving else 1.0
	if frame - _shown_at > 8:
		_flat = goal
		_stir = 0.0
	else:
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


# A speed vault. The hips skim the top, the chest tips over the planted left hand, the right leg
# goes ahead and the left one follows folded up. Each foot has a path of its own, since the stride
# underneath runs on at full speed and would whip the legs round.
# Metres aside, up and ahead, at take-off, half way and landing.
const VAULT_LEAD: Array[Vector3] = [Vector3(0.13, 0.30, 0.24), Vector3(0.24, 0.44, 0.62), Vector3(0.12, 0.12, 0.34)]
const VAULT_TRAIL: Array[Vector3] = [Vector3(-0.11, 0.14, -0.44), Vector3(0.02, 0.26, -0.34), Vector3(-0.10, 0.30, -0.16)]
const VAULT_HIPS := 0.44
const VAULT_TIP := 0.62  # Radians to the side.
const VAULT_BOW := 0.42


func _along(path: Array[Vector3], t: float) -> Vector3:
	var spot := path[0].lerp(path[1], smoothstep(0.0, 0.5, t)).lerp(path[2], smoothstep(0.62, 1.0, t))
	return at(spot.x, spot.y, spot.z)


func _vault(w: float) -> void:
	var t := clampf(phase, 0.0, 1.0)
	var over := smoothstep(0.0, 0.42, t) * (1.0 - smoothstep(0.50, 1.0, t)) * w  # 1 with the hips over the ledge.
	_square_up(w)
	for side: String in ["l", "r"]:
		_straighten(["thigh_" + side, "calf_" + side, "foot_" + side, "ball_" + side], w)
	var hips := bone("pelvis")
	move_pelvis_to(at(0.0, lerpf(height_of(hips), VAULT_HIPS, over), 0.0), w)
	for part: Array in [["pelvis", 0.5], ["spine_01", 0.25], ["spine_02", 0.25]]:
		turn(part[0], fwd, -VAULT_TIP * over * float(part[1]))
		turn(part[0], right, -VAULT_BOW * over * float(part[1]))
	# The head stays level and looks ahead.
	for part: String in ["neck_01", "Head"]:
		turn(part, fwd, VAULT_TIP * 0.4 * over)
		turn(part, right, VAULT_BOW * 0.45 * over)
	var lead := _along(VAULT_LEAD, t)
	var trail := _along(VAULT_TRAIL, t)
	leg("r", lead, bone("thigh_r").lerp(lead, 0.5) + up * 0.5 + fwd * 0.2, w)
	leg("l", trail, bone("thigh_l").lerp(trail, 0.5) + fwd * 0.5 - right * 0.2 * over, w)
	point_foot("r", fwd * 0.9 + up * 0.5 * over, w)
	point_foot("l", fwd * 0.4 - up * 0.8, w)


# --- Climbs fitted to the ledge -------------------------------------------------------
# The clip climbs one height of ledge. This bends the body until the palms lie on the lip that is
# really there, and leads the feet clear of it and down onto the top. Everything is worked out
# from the ledge and how far the move has come, so it comes out the same for other players' bodies.

const HOIST := 0.55  # HOIST_PART of parkour_mantle.gd: until then the arms do the work.
const GRIP := Vector3(0.21, 0.06, 0.035)  # Of a wrist from the middle of the lip: aside, in, up.
const ARM_REACH := 0.97
const BEND := 1.05  # The furthest the chest leans down to a low lip, in radians.
const MOST_BOWED := 1.0  # From upright.
const BOWED_TO_KNEES := 1.25  # For a lip as low as the knees.
const SINK := 0.42  # And the hips come down.
const HIPS_LEAST := 0.42
const TAKE_OFF := 0.24  # Of a climb's time, for the feet to leave the stride.
const GRAB := 0.05  # Seconds in which a hand gets to the ledge, however fast the run-up,
const BOW_RATE := 14.0  # radians a second the back bows on the way there,
const DIP_RATE := 6.0  # and meters a second the hips go down.
const SETTLE := 0.03  # Seconds to slow down in.
const RISE_RATE := 3.0  # Coming up again behind a vault.
const LET_GO := 0.16  # Seconds in which a hand comes off the ledge.
const STEP_SINK := 0.24  # A deep step up, so the leading foot reaches the top.
const LEG_SOFT := 0.88  # Of its length, from where a leg gives way.
const FOOT_ASIDE := 0.12
const NECK_SHARE := 0.55  # The neck leans this much of what the chest does,
const LOOK_DOWN := 0.35  # and the face no further down than this.
const LEDGE_FAR := 4.0
const ARMS_DOWN := 0.95  # ARMS_UP of parkour_mantle.gd: a lower lip is stepped up to from the ground.

var _upright := 0.0  # 1 with a long gun carried upright in one hand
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
	if t < _climbed:
		_held.clear()
		_touched.clear()
		_leaned = 0.0
		_dipped = 0.0
	_climbed = t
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
	_reach_down(hold, sink, hands, over)
	if not over:
		# The feet are on the top before the hips are over them. Bend until both legs reach.
		var short := 0.0
		for side: String in ["l", "r"]:
			var hip := _on_lip(bone("thigh_" + side))
			var stand := _standing(side, ledge)
			var long: float = (h._global_rest(sk, sk.find_bone("thigh_" + side)).origin.y - stand.z) * 0.985
			var away := minf(Vector2(hip.x - stand.x, hip.y - stand.y).length(), long)
			# The right foot is there first, and the hips rise off it.
			var down := smoothstep(0.2, 0.5, step) if side == "r" else smoothstep(0.55, 0.85, step)
			short = maxf(short, minf(hip.z - stand.z - sqrt(long * long - away * away), 0.25) * down)
		shift_pelvis(-up * short)
	if not over and hands.size() == 1:
		# The hand on the weapon goes where the shoulders do. Keep it out of the wall.
		var held := _on_lip(bone("hand_r") + _shoulder_mid() - gun_before)
		shift_pelvis(-_in * maxf(minf(held.y, -held.z) + 0.03, 0.0))
	var planted := 0.0
	for side in hands:
		planted = _grip(side, hold, not over)
	for side: String in ["l", "r"]:
		if over:
			_clear_foot(side, clear[side], float(ledge["deep"]))
		else:
			_climb_foot(side, clear[side], t, ledge)
	var climbing := smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.72, 1.0, t))
	_look_up(climbing)
	_upright = climbing
	_follow_gun(gun_before, "mantle", 1.0)
	if h.is_pistol() and h.get("_l_ik"):
		# Off the pistol and onto the lip.
		var hand := sk.get_bone_global_pose(sk.find_bone("hand_l"))
		h._l_target.global_position = h._l_target.global_position.lerp(sk.to_global(hand.origin), planted)
		h._support_rotation = h._support_rotation.slerp(hand.basis.get_rotation_quaternion(), planted)
		h._l_ik.influence = maxf(h._l_ik.influence, planted)


## However far the back is bowed, the neck rises out of it and the eyes look where the climb goes.
func _look_up(w: float) -> void:
	var chest := bone("neck_01") - bone("spine_02")
	var neck := bone("Head") - bone("neck_01")
	var bowed := atan2(chest.dot(_in), chest.dot(up))
	var over := atan2(neck.dot(_in), neck.dot(up)) - bowed * NECK_SHARE
	if over > 0.0:
		turn("neck_01", right, over * w)
	var head := sk.find_bone("Head")
	var face: Vector3 = sk.global_basis.orthonormalized() * (sk.get_bone_global_pose(head).basis.orthonormalized() * (sk.get_bone_global_rest(head).basis.orthonormalized().inverse() * Vector3.BACK))
	var down := -asin(clampf(face.dot(up), -1.0, 1.0)) - LOOK_DOWN
	if down > 0.0:
		turn("Head", right, down * w)


## One hand carries a long gun upright by the shoulder, not pointed ahead under the nose.
func _muzzle_up(rifle: Node3D, points: Array, w: float) -> void:
	var size: float = rifle.global_basis.get_scale().abs().x
	var now := rifle.global_basis.orthonormalized()
	var barrel := (up * 0.85 + _in * 0.45 + _aside * 0.12).normalized()
	var top := (-_in * 0.85 + up * 0.45).slide(barrel).normalized()
	var basis: Basis = h._blend_gun_basis(now, Basis(barrel, top, top.cross(barrel)), w)
	var hold: Vector3 = h._on_gun(points[1])
	var held := bone("upperarm_r") + _in * 0.27 + _aside * 0.12 - up * 0.16
	# Clear of the wall and the top.
	var near := _on_lip(held)
	held -= _in * maxf(minf(near.y, -near.z) + 0.16, 0.0)
	rifle.global_transform = Transform3D(basis.scaled(Vector3.ONE * size), (rifle.global_transform * hold).lerp(held, w) - basis * hold * size)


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
func _reach_down(hold: float, sink: float, hands: Array[String], over: bool) -> void:
	var long := _arm_long("l") * ARM_REACH
	# Not before the lip is near enough to touch.
	hold *= 1.0 - smoothstep(long * 0.7, long * 1.45, (_palm("l") - bone("upperarm_l")).slide(up).length())
	var over_lip := _on_lip(_shoulder_mid() if hands.size() > 1 else bone("upperarm_l")).z - GRIP.z
	var lean := smoothstep(0.0, 1.0, (over_lip - long * 0.75) / 0.5) * BEND * hold
	var tick: float = h.get_process_delta_time()
	_leaned = _settle_to(_leaned, lean, BOW_RATE, tick)
	lean = _leaned
	turn("pelvis", right, -lean * 0.55)
	turn("spine_01", right, -lean * 0.25)
	turn("spine_02", right, -lean * 0.20)
	turn("neck_01", right, lean * 0.40)
	turn("Head", right, lean * 0.30)
	# The clip may already be bowing. Never fold over further than a back does.
	var spine := bone("neck_01") - bone("pelvis")
	var bowed := atan2(spine.dot(_in), spine.dot(up))
	var most := lerpf(BOWED_TO_KNEES, MOST_BOWED, smoothstep(0.5, 0.8, -_on_lip(origin).z))
	if bowed > most:
		turn("pelvis", right, bowed - most)
		turn("neck_01", right, (most - bowed) * 0.5)
	var down := sink
	for side in hands:
		var gap := _palm(side) - bone("upperarm_" + side)
		var level := minf(gap.slide(up).length(), long)
		down = maxf(down, clampf(-gap.dot(up) - sqrt(long * long - level * level), 0.0, SINK) * hold)
	_dipped = _settle_to(_dipped, down, DIP_RATE if down > _dipped or not over else RISE_RATE, tick)
	down = minf(_dipped, maxf(height_of(bone("pelvis")) - HIPS_LEAST, 0.0))
	shift_pelvis(-up * down)


## No faster than `rate`, and slowing down on the way in.
static func _settle_to(now: float, want: float, rate: float, tick: float) -> float:
	return move_toward(now, lerpf(now, want, 1.0 - exp(-tick / SETTLE)), rate * tick)


## Returns how firmly it holds in the end.
func _grip(side: String, hold: float, near := true) -> float:
	var shoulder := bone("upperarm_" + side)
	var palm := _palm(side)
	var long := _arm_long(side)
	# Let go of what is out of reach.
	# On the way in, the arm is out for it before it gets there.
	var last := float(_held.get(side, 0.0))
	var coming := near and not _touched.has(side)
	hold *= 1.0 - smoothstep(long * (1.25 if coming else 1.02), long * (1.9 if coming else 1.3), shoulder.distance_to(palm))
	if last > 0.9:
		_touched[side] = true
	if hold < last:
		hold = maxf(hold, last - h.get_process_delta_time() / LET_GO)
	elif near:
		hold = minf(hold, last + h.get_process_delta_time() / GRAB)
	_held[side] = hold
	hold = smoothstep(0.0, 1.0, hold)  # Shown the same whether it is growing, going or waiting.
	# Up in front of the face, not through it.
	var at_lip := _on_lip(bone("hand_" + side).lerp(palm, hold))
	var inside := at_lip.z < 0.0 and _on_lip(origin).y < 0.0
	if inside:
		at_lip.y = minf(at_lip.y, lerpf(-0.05, GRIP.y, smoothstep(-0.10, 0.0, at_lip.z)))
	elif hold <= 0.001:
		return 0.0
	# From where the elbow was, or it would flick round as the hand lets go.
	var elbow := bone("lowerarm_" + side).lerp(shoulder.lerp(palm, 0.5) + _aside * out(side) * 0.45 - _in * 0.25, smoothstep(0.0, 0.5, hold))
	var bones: Array[int] = []
	var free: Array[Quaternion] = []
	for part: String in ["upperarm_", "lowerarm_", "hand_"]:
		bones.append(sk.find_bone(part + side))
		free.append(sk.get_bone_pose_rotation(bones[-1]))
	_straighten(["upperarm_" + side, "lowerarm_" + side], hold)
	arm(side, _from_lip(at_lip), elbow, 1.0)
	# The palm flat on the top, the fingers over the lip and in.
	var hand := sk.find_bone("hand_" + side)
	var knuckle := bone("middle_01_" + side) - bone("hand_" + side)
	var rig := sk.global_basis.orthonormalized().inverse()
	h._aim_bone(hand, rig * knuckle, rig * knuckle.normalized().slerp((_in - up * 0.12).normalized(), hold))
	# As it lets go, the turn of the forearm goes back too.
	for i in bones.size():
		sk.set_bone_pose_rotation(bones[i], free[i].normalized().slerp(sk.get_bone_pose_rotation(bones[i]).normalized(), smoothstep(0.0, 0.35, hold)))
	return hold


## Going over in one stride: tucked up as far as it takes to clear the lip and the far edge.
func _clear_foot(side: String, from: Vector3, deep: float) -> void:
	var sole := _sole(side)
	var near := smoothstep(-1.15, -0.25, from.y) * (1.0 - smoothstep(deep + 0.12, deep + 0.45, from.y))
	var least := lerpf(_on_lip(origin).z, 0.05, near) + sole
	_put_foot(side, Vector3(from.x, from.y, maxf(from.z, least)), _in * 0.6 + up * 0.25, 1.0)


## Up onto the top: braced on the face while the arms pull, then the right foot over the lip and
## down where it will stand, and the left one after it.
func _climb_foot(side: String, from: Vector3, t: float, ledge: Dictionary) -> void:
	var sole := _sole(side)
	var feet := _on_lip(origin)
	var leads := side == "r"
	var off_ground := smoothstep(0.02, 0.30, float(ledge["top"]) - ARMS_DOWN)
	var brace := Vector3(out(side) * 0.15, minf(feet.y + 0.10, -0.24), feet.z + sole)
	brace = brace.lerp(Vector3(out(side) * 0.17, -0.17, minf(feet.z + (0.40 if leads else 0.16), -0.16)), off_ground)
	var stand := _standing(side, ledge)
	# A foot that hangs waits for the arms. One that stands on the ground steps up along with them.
	var low := 1.0 - off_ground
	var part := smoothstep(lerpf(0.48, 0.10, low), lerpf(0.82, 0.74, low), t) if leads else smoothstep(lerpf(0.64, 0.42, low), 1.0, t)
	# Up first, then in, then down.
	var goal := Vector3(lerpf(brace.x, stand.x, part), lerpf(brace.y, stand.y, smoothstep(0.42, 1.0, part)), lerpf(brace.z, stand.z, smoothstep(0.0, 0.62, part)) + 0.10 * sin(part * PI))
	var knee := (_in * 0.25 + _aside * out(side) * 0.45).lerp(_in * 0.6 + up * 0.3, part)
	var share := smoothstep(0.0, TAKE_OFF, t)
	# The knee too comes round from how it was.
	var hip := bone("thigh_" + side)
	var line := bone("foot_" + side) - hip
	var bent := (bone("calf_" + side) - hip).slide(line.normalized())
	knee = (bent.normalized() * 0.5).lerp(knee, share) if bent.length() > 0.01 else knee
	var foot := from.lerp(goal, share)
	# A leg that comes to full stretch on the way snaps straight. Standing on the top it may.
	var far := (foot - _on_lip(hip)).length() / maxf(_leg_length(side), 0.01)
	if far > LEG_SOFT:
		var soft := LEG_SOFT + (1.0 - LEG_SOFT) * (1.0 - exp((LEG_SOFT - far) / (1.0 - LEG_SOFT)))
		foot = _on_lip(hip) + (foot - _on_lip(hip)) * lerpf(1.0, soft / far, share * (1.0 - smoothstep(0.75, 1.0, t)))
	_put_foot(side, foot, knee, 1.0)
	var toes := (_in * 0.35 + up).lerp(_toes_flat(side), 1.0 - off_ground * (1.0 - part))
	point_foot(side, toes, share)


## Where an ankle ends up on the top.
func _standing(side: String, ledge: Dictionary) -> Vector3:
	return Vector3(out(side) * FOOT_ASIDE, float(ledge["deep"]) + (-0.06 if side == "r" else 0.04), _sole(side))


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
	var moved := (bone("upperarm_r") if kind in ["dive", "prone"] else _shoulder_mid()) - shoulder_before
	rifle.global_position += moved
	var points: Array = h.LONG_GUNS.get(weapon, [])
	if points.is_empty():
		return
	var lying := smoothstep(0.0, 1.0, _cradle) * w if kind == "prone" else 0.0
	if lying > 0.0:
		_lay_over_arms(rifle, points, lying)
	if kind == "mantle" and _upright > 0.0:
		_muzzle_up(rifle, points, _upright)
	var gun := rifle.global_transform
	var size := gun.basis.get_scale().abs().x
	var right_wrist: Vector3 = gun * (h._on_gun(points[1]) + h.GRIP_TO_WRIST / size)
	var left_wrist: Vector3 = gun * h._support_wrist(points, size)
	if kind in ["dive", "prone"]:
		# What hangs from the arms when standing, like the saw, is held out in front instead.
		var under := maxf(LOW_GRIP - height_of(right_wrist), 0.0) * w
		var clear := up * under + fwd * under * 0.6
		rifle.global_position += clear
		right_wrist += clear
		left_wrist += clear
	var sr := bone("upperarm_r")
	var sl := bone("upperarm_l")
	var pole_r := (sr - up * 0.28 + right * 0.14).lerp(crawl_point(CRAWL_ELBOW, "r"), lying)
	var pole_l := (sl - up * 0.28 - right * 0.16).lerp(crawl_point(CRAWL_ELBOW, "l"), lying)
	if kind == "mantle":
		# The clip throws this arm overhead. Start from beside the body, or it wrings round.
		_straighten(["upperarm_r", "lowerarm_r"], _upright)
	h._reach_arm("upperarm_r", "lowerarm_r", "hand_r", right_wrist, pole_r)
	if kind == "mantle":
		var held := gun.basis.orthonormalized()
		h._set_wrist_basis("hand_r", Basis(-held.z, held.x, held.y), _upright)
		return  # The support hand is planted on the ledge.
	# Too far to reach, it takes hold further back along the gun.
	# Lying down it is nearer still, with the elbow on the ground.
	var long := _arm_long("l") * lerpf(ARM_REACH, 0.80, w * _flat if kind in ["dive", "prone"] else 0.0)
	var barrel := gun.basis.x.normalized()
	var ahead := (left_wrist - sl).dot(barrel)
	var off := ((left_wrist - sl) - barrel * ahead).length()
	left_wrist -= barrel * maxf(ahead - sqrt(maxf(long * long - off * off, 0.0)), 0.0)
	h._reach_arm("upperarm_l", "lowerarm_l", "hand_l", left_wrist, pole_l)
	if lying > 0.0:
		var axes := gun.basis.orthonormalized()
		h._set_wrist_basis("hand_r", Basis(-axes.z, axes.x, axes.y), lying)
		h._set_wrist_basis("hand_l", Basis(axes.y, axes.x, axes.z) * Basis(Vector3.RIGHT, -0.55), lying)


## Crawling, the gun lies across in front in both hands and goes back and forth with the elbows.
func _lay_over_arms(rifle: Node3D, points: Array, w: float) -> void:
	var size: float = rifle.global_basis.get_scale().abs().x
	var right_elbow := crawl_point(CRAWL_ELBOW, "r")
	var left_elbow := crawl_point(CRAWL_ELBOW, "l")
	var lead := (left_elbow - right_elbow).dot(fwd)
	var middle := (left_elbow + right_elbow) * 0.5 + fwd * 0.22 + up * (0.115 - height_of((left_elbow + right_elbow) * 0.5))
	var barrel := (-right * 0.90 + fwd * (0.34 + 0.7 * lead) + up * 0.10).normalized()
	var grip := middle - barrel * 0.13
	# The magazine points ahead, clear of the ground.
	var top := (up * 0.65 - fwd * 0.75).slide(barrel).normalized()
	var axes := Basis(barrel, top, top.cross(barrel))
	var basis: Basis = h._blend_gun_basis(rifle.global_basis.orthonormalized(), axes, w)
	var hold: Vector3 = h._on_gun(points[1])
	var now := rifle.global_transform * hold
	rifle.global_transform = Transform3D(basis.scaled(Vector3.ONE * size), now.lerp(grip, w) - basis * hold * size)
