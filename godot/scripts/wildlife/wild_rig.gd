extends "res://scripts/wildlife/wildlife_rig.gd"
## How a wild animal moves. Its back folds in a gallop and sways at a walk, it puts its nose to the
## ground wherever its neck lets it, folds its legs under to lie down, opens its jaws, and a sick one
## hangs its head and reels. As with the other animals, its mind only says what it wants, and all of
## it eases together.

const Wild := preload("res://scripts/wildlife/wild_body.gd")
const W := Wild.Bone

const FINE_TO := 42.0  # Metres. Further off, a plain body does.
const TROT_AT := 2.5  # Metres a second for an animal a metre tall, by the root of its height.
const GALLOP_AT := 6.0

var graze := 0.0  # 1 has the nose on the ground.
var bed := 0.0  # Lying with its legs under it.
var jaw := 0.0
var droop := 0.0  # Sick: the head hangs, and it reels.
var toss := 0.0  # Seconds left of a swing of the horns.
var turning := 0.0
var chew := 0.0

var _more := {"graze": 0.0, "bed": 0.0, "jaw": 0.0, "droop": 0.0, "turning": 0.0, "chew": 0.0}
var _coat_name := ""
var _is_fine := true
var _size := 1.0
var _tall := 0.7
var _deer_like := true
var _down_neck := -1.6  # The turns of neck and head that put its nose to the ground.
var _down_head := 0.4
var _down_pitch := -0.10


func setup(coat: String) -> void:
	name = "Rig"
	_coat_name = coat
	plan = Wild.plan(coat)
	_rest = Wild.joints(plan)
	_size = sqrt(float(plan["tall"]))
	_tall = (plan["fore"]["hip"] as Vector3).y
	_deer_like = plan["foot"] == &"hoof"
	for bone in Wild.BONES:
		skeleton.add_bone(String(W.keys()[bone]))
	for bone in Wild.BONES:
		var parent := Wild.parent_of(bone)
		if parent >= 0:
			skeleton.set_bone_parent(bone, parent)
		skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, _rest[bone] - (_rest[parent] if parent >= 0 else Vector3.ZERO)))
	skeleton.reset_bone_poses()
	add_child(skeleton)
	shown.mesh = Wild.mesh(coat)
	shown.material_override = Builder.paint()
	skeleton.add_child(shown)
	shown.skin = skeleton.create_skin_from_rest_transforms()
	shown.skeleton = NodePath("..")
	shown.extra_cull_margin = float(plan["tall"])
	for i in 4:
		var limb: Dictionary = plan["fore"] if i < 2 else plan["hind"]
		var hip := _rest[Wild.LEGS[i]]
		_rest_turns.append(Wild.reach(limb, Vector2(hip.z, hip.y), Vector2(limb["foot"], 0.0), limb["tilt"], i >= 2))
	_find_ground()
	pose(0.0)


## Tried once for each body: how far the neck has to go down, and when that is not enough, the shoulders.
func _find_ground() -> void:
	if plan.has("down"):
		_down_neck = plan["down"].x
		_down_head = plan["down"].y
		_down_pitch = plan["down"].z
		return
	var neck_at := _rest[W.NECK]
	var to_head := _rest[W.HEAD] - neck_at
	var to_nose := (plan["nose"] as Vector3) - _rest[W.HEAD]
	var steep := atan2(-to_nose.y, -to_nose.z)  # How far the face points down as it stands.
	var best := INF
	for tip: float in [-0.06, -0.12, -0.18, -0.26, -0.34]:
		var shoulder := _rest[W.ROOT] + (neck_at - _rest[W.ROOT]).rotated(Vector3.RIGHT, tip)
		for step in 26:
			var turn := -0.1 * step
			var face := maxf(steep - turn - tip, 0.0)
			var lifts := maxf(face - 1.20, 0.0)  # The face stops at 70 degrees and the nose goes on ahead.
			var nose := shoulder + (to_head + to_nose.rotated(Vector3.RIGHT, lifts)).rotated(Vector3.RIGHT, turn + tip)
			var miss := absf(nose.y - 0.02 * float(plan["tall"])) + absf(tip) * 0.12
			if miss < best:
				best = miss
				_down_neck = turn
				_down_head = lifts
				_down_pitch = tip
	plan["down"] = Vector3(_down_neck, _down_head, _down_pitch)


## Which of the two bodies is shown, by how far off it is.
func show_for(away: float) -> void:
	var fine := away < (FINE_TO if _is_fine else FINE_TO - 5.0) * maxf(1.0, float(plan["tall"]))
	if fine != _is_fine:
		_is_fine = fine
		shown.mesh = Wild.mesh(_coat_name, fine)
		shown.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if fine or plan["tall"] > 0.7 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func skull() -> Vector3:
	return transform * (skeleton.transform * (skeleton.get_bone_global_pose(W.HEAD) * ((plan["head_along"] as Vector3) * float(plan["skull_size"]) * 0.35)))


func mouth() -> Vector3:
	return transform * (skeleton.transform * (skeleton.get_bone_global_pose(W.HEAD) * ((plan["nose"] as Vector3) - _rest[W.HEAD])))


func foot_height(which: int) -> float:
	var limb: Dictionary = plan["fore"] if which < 2 else plan["hind"]
	var bone := Wild.LEGS[which] + 2
	var hip := _rest[Wild.LEGS[which]]
	return (skeleton.get_bone_global_pose(bone) * (Vector3(hip.x, 0.0, limb["foot"]) - _rest[bone])).y


func snap() -> void:
	for key: String in _more:
		_more[key] = get(key)
	super()


func pose(delta: float) -> void:
	_clock += delta
	lunge = maxf(0.0, lunge - delta)
	toss = maxf(0.0, toss - delta)
	for key: String in _now:
		var quick := 3.6 if key == "flat" or key == "sit" else (12.0 if key == "pace" else EASE)
		_now[key] = lerpf(_now[key], get(key), 1.0 - exp(-quick * delta))
	var soft := 1.0 - exp(-2.6 * delta)
	var brisk := 1.0 - exp(-9.0 * delta)
	for key: String in _more:
		_more[key] = lerpf(_more[key], get(key), soft if key in ["bed", "graze", "droop"] else brisk)
	var h: float = plan["tall"]
	var going: float = _now["pace"]
	var spin: float = _more["turning"]
	var stepping := maxf(going, minf(absf(spin) * 0.35, 0.9) * _size)
	var gallop_at := GALLOP_AT * _size
	var trot_at := TROT_AT * _size
	var gallop := smoothstep(gallop_at * 0.85, gallop_at * 1.15, stepping)
	var trot := smoothstep(trot_at * 0.85, trot_at * 1.2, stepping) * (1.0 - gallop)
	var walk := 1.0 - trot - gallop
	var stride := clampf(0.95 * _tall + 0.36 * stepping / _size, 0.6 * h, float(plan["reach"]) * h)
	_phase = fposmod(_phase + stepping * delta / stride, 1.0)
	var moving := smoothstep(0.04, 0.35, stepping)
	var down := walk * 0.62 + trot * 0.46 + gallop * 0.26
	var swing := minf(stride * down, 1.05 * _tall) * moving
	var lift := _tall * (walk * 0.13 + trot * 0.20 + gallop * 0.28) * moving
	var beat := TAU * _phase

	var lying: float = _now["flat"]
	var bedded: float = _more["bed"] * (1.0 - lying)
	var low: float = _now["crouch"]
	var sick: float = _more["droop"]
	var eating: float = _more["graze"] * (1.0 - bedded * 0.6)
	var snapping := sin(PI * clampf(lunge / 0.35, 0.0, 1.0)) if lunge > 0.0 else 0.0
	var hooking := sin(TAU * clampf(toss / 0.55, 0.0, 1.0)) if toss > 0.0 else 0.0
	var reel := sick * (sin(_clock * 1.3) * 0.09 + sin(_clock * 2.9) * 0.035)

	# The back folds and stretches in a gallop. A hoofed one is stiffer than a cat.
	var supple := 0.12 if _deer_like else 0.26
	var fold := sin(beat + 0.6) * supple * gallop * moving
	var pitch := sin(beat) * 0.07 * gallop * moving - fold * 0.5 - 0.05 * low + 0.10 * snapping + _down_pitch * eating * (1.0 - bedded)
	var bend := fold + sin(_clock * 1.7) * 0.003
	var sway := sin(beat) * 0.030 * (walk + trot * 0.4) * moving + reel
	var into := clampf(spin * 0.13, -0.30, 0.30) * (1.0 - bedded)
	var belly: float = plan["belly"]
	var rise := absf(sin(beat)) * 0.020 * _tall * (walk + trot * 2.0) * moving + sin(beat + 1.2) * 0.080 * _tall * gallop * moving
	rise += sin(_clock * 1.6) * 0.0035 * h
	rise -= low * _tall * 0.22 + swing * 0.07 + eating * 0.02 * h + sick * 0.03 * h
	rise -= bedded * (belly - 0.02 * h)
	var root_at: Vector3 = _rest[W.ROOT] + Vector3(reel * 0.35 * h, rise, -0.10 * h * snapping)
	var root_turn := Basis.from_euler(Vector3(pitch, -into * 0.5, sway + 0.12 * bedded))
	var chest_turn := Basis.from_euler(Vector3(bend, into, -sway * 1.5 - 0.06 * bedded))
	skeleton.set_bone_pose_position(W.ROOT, root_at)
	skeleton.set_bone_pose_rotation(W.ROOT, root_turn.get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(W.CHEST, chest_turn.get_rotation_quaternion())
	var chest_at := root_at + root_turn * (_rest[W.CHEST] - _rest[W.ROOT])
	var chest_all := root_turn * chest_turn

	for i in 4:
		var hind := i >= 2
		var limb: Dictionary = plan["hind"] if hind else plan["fore"]
		var bone: int = Wild.LEGS[i]
		var carrier := root_turn if hind else chest_all
		var hip := (root_at + root_turn * (_rest[bone] - _rest[W.ROOT])) if hind else (chest_at + chest_all * (_rest[bone] - _rest[W.CHEST]))
		var turn := fposmod(_phase + WALK[i] * walk + TROT[i] * trot + GALLOP[i] * gallop, 1.0)
		var ahead := 0.0
		var up := 0.0
		if turn < down:
			ahead = lerpf(-0.5, 0.5, turn / down)
		else:
			var through := (turn - down) / (1.0 - down)
			ahead = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, through))
			up = sin(PI * through)
		var foot := Vector2(float(limb["foot"]) + ahead * swing, up * lift * (1.0 - 0.6 * sick))
		var tilt: float = float(limb["tilt"]) - up * moving * (0.60 if hind else 1.0) - ahead * moving * 0.45 * (trot + gallop)
		# With its nose down it stands with one foreleg ahead of the other.
		if not hind:
			foot.x += eating * (1.0 - moving) * h * (0.07 if i == 0 else -0.05)
		if bedded > 0.0:
			if hind:
				foot = foot.lerp(Vector2(hip.z - 0.06 * h, 0.03 * h), bedded)
				tilt = lerpf(tilt, 1.50, bedded)
			elif _deer_like:
				foot = foot.lerp(Vector2(hip.z + 0.05 * h, 0.05 * h), bedded)
				tilt = lerpf(tilt, -1.45, bedded)
			else:
				foot = foot.lerp(Vector2(hip.z - 0.34 * h, 0.02 * h), bedded)
				tilt = lerpf(tilt, 1.46, bedded)
		if lying > 0.0:
			foot = foot.lerp(Vector2(float(limb["foot"]) - (0.08 if hind else 0.14) * _tall, (0.14 if i % 2 else 0.06) * _tall), lying)
			tilt = lerpf(tilt, 0.40 if hind else -0.30, lying)
		var turns := Wild.reach(limb, Vector2(hip.z, hip.y), foot, tilt, hind)
		var rest: Array = _rest_turns[i]
		var upper := turns[0] - float(rest[0])
		var lower := turns[1] - float(rest[1])
		var cannon := turns[2] - float(rest[2])
		skeleton.set_bone_pose_rotation(bone, (carrier.inverse() * Basis(Vector3.RIGHT, upper)).get_rotation_quaternion())
		skeleton.set_bone_pose_rotation(bone + 1, Quaternion(Vector3.RIGHT, lower - upper))
		skeleton.set_bone_pose_rotation(bone + 2, Quaternion(Vector3.RIGHT, cannon - lower))

	# The head keeps level while the body rocks under it.
	var nod := sin(beat * 2.0) * 0.045 * walk * moving + sin(_clock * 1.3) * 0.012
	var tall_pitch := pitch + bend
	var stretched := gallop * moving * (0.26 if _deer_like else 0.20)
	var tear := sin(_clock * 4.6) * 0.05 * eating * (1.0 - moving)
	var hangs := sick * 0.42
	var neck_turn: float = lerpf(_now["neck"] + nod - tall_pitch * 0.75 - stretched, _down_neck + nod * 0.5, eating) - 0.35 * snapping - hangs - 0.28 * hooking
	var head_turn: float = lerpf(_now["head"] - nod - (_now["neck"] as float) * 0.45 + stretched * 0.8, _down_head + tear, eating) + 0.30 * snapping - hangs * 0.25 + 0.45 * hooking
	var aside: float = _now["look"] * (1.0 - eating * 0.7) + into * 0.8 + sin(_clock * 0.55) * 0.16 * eating + reel * 1.5
	skeleton.set_bone_pose_rotation(W.NECK, Quaternion.from_euler(Vector3(neck_turn, aside * 0.55, hooking * 0.25)))
	skeleton.set_bone_pose_rotation(W.HEAD, Quaternion.from_euler(Vector3(head_turn, aside * 0.45, reel * 2.0 + hooking * 0.3)))
	var gape := maxf(float(_more["jaw"]), 0.60 * snapping) + sick * (0.10 + 0.04 * sin(_clock * 3.0)) + 0.10 * eating * maxf(0.0, sin(_clock * 9.0)) + float(_more["chew"]) * 0.10 * (0.5 + 0.5 * sin(_clock * 7.0))
	skeleton.set_bone_pose_rotation(W.JAW, Quaternion(Vector3.RIGHT, 0.12 - gape))

	var flick := maxf(0.0, sin(_clock * 0.9) - 0.96) * 6.0 * sin(_clock * 31.0)
	var said: float = _now["ears"]
	var back := clampf(-said, 0.0, 1.0)
	for way: int in [0, 1]:
		var out := -1.0 if way == 0 else 1.0
		skeleton.set_bone_pose_rotation(W.EAR_L + way, Quaternion.from_euler(Vector3(0.85 * back - 0.12 * maxf(said, 0.0), out * (0.30 * maxf(said, 0.0) - 0.4 * back), out * (0.10 * back + flick * 0.25 * float(way == int(_clock * 0.2) % 2)))))

	var beating: float = _now["wag"]
	var swish := sin(_clock * (5.0 + 9.0 * beating)) * (0.05 + 0.55 * beating)
	if _deer_like and beating <= 0.01:
		# It switches at flies now and then.
		swish += maxf(0.0, sin(_clock * 0.7 + float(plan["tall"]) * 9.0) - 0.8) * 4.0 * sin(_clock * 9.0) * 0.5
	var held: float = _now["tail"]
	skeleton.set_bone_pose_rotation(W.TAIL, Quaternion.from_euler(Vector3((1.9 if _deer_like else 1.0) * maxf(held, 0.0) + 0.5 * minf(held, 0.0) - pitch * 0.4 + gallop * moving * 0.5, swish - into * 0.7 + 0.5 * bedded, 0)))
	skeleton.set_bone_pose_rotation(W.TAIL2, Quaternion.from_euler(Vector3(held * 0.25 + gallop * moving * 0.35, sin(_clock * (5.0 + 9.0 * beating) - 0.9) * (0.04 + 0.4 * beating) - into * 0.6 + 0.8 * bedded, 0)))

	var roll := lying * 1.48
	var middle: float = _rest[W.ROOT].y
	rotation.z = roll
	position = Vector3(sin(roll) * middle, lerpf(middle, float(plan["half"]) * 1.02, lying) - cos(roll) * middle, 0)
