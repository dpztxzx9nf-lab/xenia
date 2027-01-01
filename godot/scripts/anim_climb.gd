extends RefCounted
## How a body holds on to a ladder, a rope or a zipline. Everything is measured from the body, so
## other players' bodies hold on just as this one does, wherever their game says that they are.

const Melee := preload("res://scripts/melee.gd")

const KINDS: Array[String] = ["ladder", "steps", "rope", "zip", "fastrope"]
const RUNG := 0.3
const RUNG_AHEAD := 0.37
const GRIP_WIDE := 0.17
const RAIL := Vector3(0.40, 1.0, -0.48)  # Beside and ahead, and how far they go on over the top.
const STEPS_LEAN := 0.361  # Radians that the front of the stepladder leans.
## How high its steps are, along the rails.
const STEPS: Array[float] = [0.0, 0.22, 0.47, 0.68, 1.12, 1.53]
const NO_TOP := 100.0  # Not known, or nowhere near.
const FAST_ROPE_AHEAD := 0.24  # Where the thick rope under a helicopter runs, before the chest.
const ROPE_CLIMB := 2.2 / PI  # Steps up the wall for each metre of rope.


## `phase` runs from 0 to 1 over a pair of rungs or up the
## whole stepladder, or is how fast a zipline goes. `top` is how high
## over the feet the last rung is.
static func hold(human: Node3D, kind: String, phase: float, top := NO_TOP) -> void:
	match kind:
		"ladder":
			_ladder(human, phase, top)
		"steps":
			_steps(human, phase)
		"rope":
			_rope(human, phase)
		"zip":
			_zip(human, phase)
		"fastrope":
			_fast_rope(human)


## From what was last sent and what came before it.
static func between(before: Variant, after: Variant, w: float, kind: String) -> float:
	var b := float(after) if typeof(after) in [TYPE_INT, TYPE_FLOAT] else 0.0
	var a := float(before) if typeof(before) in [TYPE_INT, TYPE_FLOAT] else b
	if kind in ["zip", "steps"]:
		return lerpf(a, b, w)
	return fposmod(a + (fposmod(b - a + 0.5, 1.0) - 0.5) * w, 1.0)


# Hands and feet go up by turns, each two rungs at a time. Over the last rung a ladder has rails.
static func _ladder(human: Node3D, phase: float, top: float) -> void:
	var at := phase * RUNG * 2.0
	var lean := sin(phase * TAU)
	_shift(human, Vector3(lean * 0.025, 0.0, -0.03))
	_turn(human, "spine_01", Vector3.BACK, lean * 0.07)
	_turn(human, "spine_03", Vector3.UP, lean * 0.09)
	_turn(human, "neck_01", Vector3.RIGHT, 0.12)
	for side in 2:
		var out := -1.0 if side == 0 else 1.0
		var hand := Vector3(out * GRIP_WIDE, _rung_near(at + 1.42, side) - at, -RUNG_AHEAD)
		var rail := smoothstep(top, top + RUNG, hand.y)
		hand = hand.lerp(Vector3(out * RAIL.x, minf(hand.y, top + RAIL.y), RAIL.z), rail)
		var foot := Vector3(out * 0.12, _rung_near(at + 0.22, 1 - side) - at + 0.09, -RUNG_AHEAD + 0.06)
		_hand(human, side, hand, Vector3(out * 0.5, 1.0, 0.05), Vector3(-out, 0, 0).slerp(Vector3.UP, rail), Vector3.FORWARD)
		_foot(human, side, foot, Vector3(out * 0.27, 0.8, -0.64))


# Up the sloping front of a stepladder. Its steps are not evenly spaced.
static func _steps(human: Node3D, share: float) -> void:
	var tilt := Basis(Vector3.RIGHT, -STEPS_LEAN)
	var at := share * STEPS[-1]
	var top := STEPS[-1] - at
	for side in 2:
		var out := -1.0 if side == 0 else 1.0
		if top > 0.75:  # Nothing to hold on to above the top.
			var hand := Vector3(out * GRIP_WIDE, minf(_rung_near(at + 1.42, side) - at, top), -RUNG_AHEAD)
			_hand(human, side, tilt * hand, Vector3(out * 0.5, 1.0, 0.05), Vector3(-out, 0, 0), Vector3.FORWARD)
		var foot := Vector3(out * 0.12, _step_near(at + (0.16 if side == 0 else 0.02)) - at + 0.09, -RUNG_AHEAD + 0.06)
		_foot(human, side, tilt * foot, Vector3(out * 0.27, 0.8, -0.64))


static func _step_near(at: float) -> float:
	var i := 0
	while i < STEPS.size() - 2 and at > STEPS[i + 1]:
		i += 1
	return lerpf(STEPS[i], STEPS[i + 1], smoothstep(0.3, 0.7, (at - STEPS[i]) / (STEPS[i + 1] - STEPS[i])))


# Leaning out from the wall, walking up it.
static func _rope(human: Node3D, phase: float) -> void:
	_shift(human, Vector3(0, -0.06, 0.05))
	_turn(human, "pelvis", Vector3.RIGHT, 0.30)
	_turn(human, "neck_01", Vector3.RIGHT, -0.18)
	for side in 2:
		var out := -1.0 if side == 0 else 1.0
		var hand := Vector3(0.0, 1.57 if side == 0 else 1.33, -0.26)
		var foot := Vector3(out * 0.16, 0.32 + 0.2 * absf(sin(phase * PI + side * PI * 0.5)), -0.36)
		_hand(human, side, hand, Vector3(out * 0.4, 0.95, 0.06), Vector3.UP, Vector3.FORWARD)
		_foot(human, side, foot, foot + Vector3(out * 0.16, 0.45, 0.45))


# Down the thick rope under a helicopter: it runs through both hands and between the boots.
static func _fast_rope(human: Node3D) -> void:
	var sway := sin(Time.get_ticks_msec() * 0.0034) * 0.03
	_turn(human, "pelvis", Vector3.RIGHT, 0.10)
	_turn(human, "pelvis", Vector3.BACK, sway)
	_turn(human, "neck_01", Vector3.RIGHT, 0.22)  # They watch the ground.
	for side in 2:
		var out := -1.0 if side == 0 else 1.0
		_hand(human, side, Vector3(0.0, 1.66 if side == 0 else 1.44, -FAST_ROPE_AHEAD), Vector3(out * 0.42, 1.0, 0.0), Vector3.UP, Vector3.FORWARD)
		var foot := Vector3(out * 0.055, 0.20 + 0.05 * side, -FAST_ROPE_AHEAD)
		_foot(human, side, foot, foot + Vector3(out * 0.22, 0.42, -0.30))


# Hanging from the bar, with the legs carried behind by the wind.
static func _zip(human: Node3D, fast: float) -> void:
	var time := Time.get_ticks_msec() * 0.001
	_shift(human, Vector3(0, 0.24, 0.02))
	var sway := sin(time * 2.3) * 0.05
	_turn(human, "pelvis", Vector3.RIGHT, -0.10 - 0.42 * fast + sin(time * 3.1) * 0.03)
	_turn(human, "pelvis", Vector3.BACK, sway)
	_turn(human, "spine_02", Vector3.RIGHT, 0.06 + 0.22 * fast)
	_turn(human, "neck_01", Vector3.RIGHT, 0.20 * fast)
	for side in 2:
		var tag := "_l" if side == 0 else "_r"
		_turn(human, "thigh" + tag, Vector3.RIGHT, 0.34 if side == 0 else 0.62)
		_turn(human, "calf" + tag, Vector3.RIGHT, -0.62 if side == 0 else -0.95)
		_turn(human, "foot" + tag, Vector3.RIGHT, -0.45)
		var out := -1.0 if side == 0 else 1.0
		_hand(human, side, Vector3(out * 0.22, 2.02, -0.02), Vector3(out * 0.66, 1.6, 0.1), Vector3(-out, 0, 0), Vector3.FORWARD)


## The even or the odd rungs around this height, with a short swing from one to the next.
static func _rung_near(at: float, odd: int) -> float:
	var steps := at / (RUNG * 2.0) + odd * 0.5
	var whole := floorf(steps)
	return (whole - odd * 0.5 + smoothstep(0.5, 1.0, steps - whole)) * RUNG * 2.0


## A fist round a bar at `at`, with the thumb's side toward `thumb` and the knuckles to `front`.
static func _hand(human: Node3D, side: int, at: Vector3, elbow: Vector3, thumb: Vector3, front: Vector3) -> void:
	var tag := "l" if side == 0 else "r"
	var frame: Transform3D = human.global_transform.orthonormalized()
	var bar := Transform3D(Basis(thumb, -front, thumb.cross(-front)), at)
	var fist := frame * Melee.fist(bar, at, side == 0)
	human._reach_arm("upperarm_" + tag, "lowerarm_" + tag, "hand_" + tag, fist.origin, frame * elbow)
	human._set_wrist_basis("hand_" + tag, fist.basis)
	human._pose_pistol_fingers(tag, human.FIST_FINGERS)


static func _foot(human: Node3D, side: int, at: Vector3, knee: Vector3) -> void:
	var tag := "l" if side == 0 else "r"
	var frame: Transform3D = human.global_transform.orthonormalized()
	human._reach_arm("thigh_" + tag, "calf_" + tag, "foot_" + tag, frame * at, frame * knee)


static func _turn(human: Node3D, bone: String, axis: Vector3, angle: float) -> void:
	var rig: Basis = human._dst.global_basis.orthonormalized().inverse() * human.global_basis.orthonormalized()
	human._turn_tech_bone(bone, Quaternion((rig * axis).normalized(), angle))


static func _shift(human: Node3D, by: Vector3) -> void:
	var skeleton: Skeleton3D = human._dst
	var pelvis := skeleton.find_bone("pelvis")
	var over := skeleton.get_bone_parent(pelvis)
	var move: Vector3 = skeleton.global_basis.inverse() * (human.global_basis.orthonormalized() * by)
	if over >= 0:
		move = skeleton.get_bone_global_pose(over).basis.inverse() * move
	skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_pose_position(pelvis) + move)
