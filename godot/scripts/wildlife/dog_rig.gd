extends "res://scripts/wildlife/wildlife_rig.gd"
## How a dog moves. It has a back that bends and folds, jaws, a tongue and a tail in two parts, and
## poses that only a dog has: down on its elbows, bowing to play, one paw up at game, nose to the
## ground, scratching, shaking off the rain. As with the other animals its mind only says what it
## wants, and all of it eases together.
##
## Gaits change with the length of the leg, so a terrier is trotting where a greyhound still walks.

const Body := preload("res://scripts/wildlife/dog_body.gd")
const D := Body.Bone

const TROT_AT := 2.05  # Metres a second for a dog of 0.6 m, by the root of its height.
const GALLOP_AT := 5.1
const SHAKES := 1.15

# What the mind asks for, beside what every animal has.
var lie := 0.0  # Down on its elbows.
var curl := 0.0  # Round, with the nose at the tail. Only when it lies.
var bow := 0.0
var point := 0.0  # Still, with one paw up.
var nosing := 0.0  # The nose along the ground, from side to side.
var pant := 0.0
var jaw := 0.0
var tilt_head := 0.0
var turning := 0.0  # Radians a second, to the left.
var scratch := 0.0
var limp := 0.0
var shiver := 0.0
var belly := 0.0  # On its back, for a hand on its belly.
var leans := 0.0  # Into a hand or a leg.
## Seconds left of shaking the wet off.
var shake := 0.0

var heavy := 0.0  # Rolls as it walks.
var spring := 1.0  # How high it steps.

var _more := {"lie": 0.0, "curl": 0.0, "bow": 0.0, "point": 0.0, "nosing": 0.0, "pant": 0.0, "jaw": 0.0, "tilt_head": 0.0, "turning": 0.0, "scratch": 0.0, "limp": 0.0, "shiver": 0.0, "belly": 0.0, "leans": 0.0}
var _size := 1.0  # By the root of its height, against a dog of 0.6 m.
var _tall := 0.4  # Of the foreleg.
var _breed := ""


## `coat` is "breed" or "breed:fur".
func setup(coat: String) -> void:
	name = "Rig"
	_breed = coat.get_slice(":", 0)
	plan = Body.plan(_breed)
	_rest = Body.joints(plan)
	_size = sqrt(float(plan["tall"]) / 0.6)
	_tall = (plan["fore"]["hip"] as Vector3).y
	heavy = clampf(float(plan["bone"]) - 0.95, 0.0, 0.35) * 3.0
	spring = 1.25 if plan["tall"] < 0.4 else (1.08 if plan["bone"] < 0.95 else 1.0)
	for bone in Body.BONES:
		skeleton.add_bone(String(D.keys()[bone]))
	for bone in Body.BONES:
		var parent := Body.parent_of(bone)
		if parent >= 0:
			skeleton.set_bone_parent(bone, parent)
		skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, _rest[bone] - (_rest[parent] if parent >= 0 else Vector3.ZERO)))
	skeleton.reset_bone_poses()
	add_child(skeleton)
	shown.mesh = Body.mesh(_breed, coat.get_slice(":", 1) if ":" in coat else "")
	shown.material_override = Builder.paint()
	skeleton.add_child(shown)
	shown.skin = skeleton.create_skin_from_rest_transforms()
	shown.skeleton = NodePath("..")
	shown.extra_cull_margin = 0.8
	for i in 4:
		var limb := Builder.leg(plan, i)
		var hip := _rest[Body.LEGS[i]]
		_rest_turns.append(Body.reach(limb, Vector2(hip.z, hip.y), Vector2(limb["foot"], 0.0), limb["tilt"], i >= 2))
	pose(0.0)


func wear_collar(tint: Color) -> void:
	if _collar:
		return
	var holder := BoneAttachment3D.new()
	holder.bone_name = "NECK"
	skeleton.add_child(holder)
	var h: float = plan["tall"]
	var from: Vector3 = plan["neck_at"]
	var to: Vector3 = plan["head_at"]
	var along := (to - from).normalized()
	var wide := (lerpf(plan["throat"], plan["neck_wide"], 0.45) * (1.0 + float(plan["ruff"]) * 0.75) + 0.012) * h
	var band := TorusMesh.new()
	band.inner_radius = wide * 0.92
	band.outer_radius = wide * 0.92 + 0.013 + 0.012 * h
	band.rings = 18
	band.ring_segments = 6
	_collar = MeshInstance3D.new()
	_collar.mesh = band
	_collar.material_override = Boot.matte(tint)
	var over := Vector3.RIGHT.cross(along)
	_collar.transform = Transform3D(Basis(Vector3.RIGHT, along, over), from.lerp(to, 0.68) - _rest[D.NECK])
	_collar.scale = Vector3(1.0, 1.0, 1.10)
	holder.add_child(_collar)


## Somewhere under a hand that strokes it, in the space of whatever holds the rig: 0 is the crown of
## its head and 1 between the shoulders, or along its belly when it is on its back.
func coat_at(part: float) -> Vector3:
	var h: float = plan["tall"]
	var chest := skeleton.get_bone_global_pose(D.CHEST)
	if float(_more["belly"]) > 0.5:
		var from := chest * Vector3(0, -float(plan["half"]) * 1.1, 0.02 * h)
		var hips := skeleton.get_bone_global_pose(D.ROOT) * Vector3(0, -float(plan["half"]) * 0.9, 0.0)
		return transform * (skeleton.transform * from.lerp(hips, part * 0.8))
	var crown := skeleton.get_bone_global_pose(D.HEAD) * Vector3(0, 0.09 * h, -0.05 * h)
	var withers := chest * Vector3(0, float(plan["half"]) * 1.05, 0.0)
	return transform * (skeleton.transform * crown.lerp(withers, part))


func skull() -> Vector3:
	return transform * (skeleton.transform * (skeleton.get_bone_global_pose(D.HEAD) * Vector3(0, 0.0, -float(plan["skull_long"]) * float(plan["tall"]) * 0.5)))


func snap() -> void:
	for key: String in _more:
		_more[key] = get(key)
	super()


func shake_off() -> void:
	shake = SHAKES


func pose(delta: float) -> void:
	_clock += delta
	lunge = maxf(0.0, lunge - delta)
	shake = maxf(0.0, shake - delta)
	for key: String in _now:
		var quick := 4.2 if key == "flat" or key == "sit" else (12.0 if key == "pace" else EASE)
		_now[key] = lerpf(_now[key], get(key), 1.0 - exp(-quick * delta))
	var soft := 1.0 - exp(-4.0 * delta)
	var brisk := 1.0 - exp(-9.0 * delta)
	for key: String in _more:
		_more[key] = lerpf(_more[key], get(key), soft if key in ["lie", "curl", "bow", "nosing", "belly", "leans"] else brisk)
	var h: float = plan["tall"]
	var going: float = _now["pace"]
	var spin: float = _more["turning"]
	# Turning on the spot it steps round, too.
	var stepping := maxf(going, minf(absf(spin) * 0.30, 0.8) * _size)
	var trot_at := TROT_AT * _size
	var gallop_at := GALLOP_AT * _size
	var gallop := smoothstep(gallop_at * 0.88, gallop_at * 1.18, stepping)
	var trot := smoothstep(trot_at * 0.85, trot_at * 1.2, stepping) * (1.0 - gallop)
	var walk := 1.0 - trot - gallop
	var stride := clampf(0.95 * _tall + 0.36 * stepping / _size, 0.6 * h, float(plan["reach"]) * h)
	_phase = fposmod(_phase + stepping * delta / stride, 1.0)
	var moving := smoothstep(0.04, 0.35, stepping)
	var down := walk * 0.62 + trot * 0.46 + gallop * 0.25
	var swing := minf(stride * down, 1.05 * _tall) * moving
	var lift := _tall * (walk * 0.13 + trot * 0.21 + gallop * 0.30) * moving * spring

	var sitting: float = _now["sit"]
	var upside: float = _more["belly"]
	var side_on: float = maxf(_now["flat"], upside)
	var leaning: float = _more["leans"] * (1.0 - side_on)
	var low: float = _now["crouch"]
	var lying: float = _more["lie"] * (1.0 - side_on)
	var bowing: float = _more["bow"]
	var pointing: float = _more["point"]
	var nose_down: float = _more["nosing"]
	var scratching: float = _more["scratch"]
	var limping: float = _more["limp"] * moving
	var snapping := sin(PI * clampf(lunge / 0.35, 0.0, 1.0)) if lunge > 0.0 else 0.0
	var wet := 0.0
	if shake > 0.0:
		wet = sin(PI * clampf(shake / SHAKES, 0.0, 1.0))
	var beat := TAU * _phase

	# The back: it folds and stretches in a gallop, sways at a walk and bends into a turn.
	var fold := sin(beat + 0.6) * 0.26 * gallop * moving * (1.5 if _breed == "greyhound" else 1.0)
	var pitch := 0.62 * sitting - fold * 0.5 - 0.05 * low - 0.40 * bowing - 0.10 * nose_down + 0.10 * snapping
	pitch += sin(beat) * 0.05 * gallop * moving
	var bend := fold - 0.12 * bowing + sin(_clock * 1.7) * 0.004
	var grazing := clampf(-(_now["neck"] as float) - 0.9, 0.0, 1.0)
	pitch -= 0.13 * grazing
	var sway := sin(beat) * (0.022 + 0.05 * heavy) * (walk + trot * 0.4) * moving
	var into := clampf(spin * 0.16, -0.42, 0.42) * (1.0 - lying)
	var curled: float = _more["curl"] * lying
	var shudder := sin(_clock * 52.0) * 0.36 * wet

	# How far the body comes down: on its elbows, or on its side.
	var belly := (1.005 - float(plan["deep"])) * h
	var rise := absf(sin(beat)) * 0.020 * _tall * (walk + trot * 2.2) * moving + sin(beat + 1.2) * 0.085 * _tall * gallop * moving
	rise += sin(_clock * 1.9) * 0.0035 * (1.0 + 1.6 * _more["pant"])
	rise -= low * _tall * 0.17 + swing * 0.07 + grazing * 0.05 * h + nose_down * 0.06 * h
	rise -= limping * 0.02 * h * (1.0 + sin(beat))
	rise -= lying * (belly - 0.015 * h)
	rise -= bowing * 0.09 * h
	rise += (_rest[D.ROOT].z - float(plan["fore"]["hip"].z)) * -0.5 * sin(pitch) * sitting
	rise -= sitting * 0.17 * h
	var root_at: Vector3 = _rest[D.ROOT] + Vector3(0, rise, -0.09 * h * snapping - 0.05 * h * pointing)
	var root_turn := Basis.from_euler(Vector3(pitch, -into * 0.5 + 0.30 * curled, sway + shudder * 0.6 + 0.10 * scratching + 0.16 * curled))
	var chest_turn := Basis.from_euler(Vector3(bend, into + 0.62 * curled, -sway * 1.6 + sin(_clock * 52.0 - 0.9) * 0.36 * wet - 0.14 * scratching - 0.10 * curled))
	skeleton.set_bone_pose_position(D.ROOT, root_at)
	skeleton.set_bone_pose_rotation(D.ROOT, root_turn.get_rotation_quaternion())
	skeleton.set_bone_pose_rotation(D.CHEST, chest_turn.get_rotation_quaternion())
	var chest_at := root_at + root_turn * (_rest[D.CHEST] - _rest[D.ROOT])
	var chest_all := root_turn * chest_turn

	for i in 4:
		var hind := i >= 2
		var limb := Builder.leg(plan, i)
		var carrier := root_turn if hind else chest_all
		var hip := (root_at + root_turn * (_rest[Body.LEGS[i]] - _rest[D.ROOT])) if hind else (chest_at + chest_all * (_rest[Body.LEGS[i]] - _rest[D.CHEST]))
		var turn := fposmod(_phase + WALK[i] * walk + TROT[i] * trot + GALLOP[i] * gallop, 1.0)
		var ahead := 0.0
		var up := 0.0
		if turn < down:
			ahead = lerpf(-0.5, 0.5, turn / down)
		else:
			var through := (turn - down) / (1.0 - down)
			ahead = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, through))
			up = sin(PI * through)
		var short := 0.45 if limping > 0.0 and i == 0 else 1.0
		var foot := Vector2(float(limb["foot"]) + ahead * swing * lerpf(1.0, short, limping), up * lift)
		var tilt: float = float(limb["tilt"]) - up * moving * (0.55 if hind else 0.9) - ahead * moving * 0.45 * (trot + gallop)
		if hind:
			foot.x = lerpf(foot.x, hip.z - 0.10 * h, sitting)
			tilt = lerpf(tilt, 1.45, sitting)
			foot.x = lerpf(foot.x, hip.z + 0.02 * h, lying)
			tilt = lerpf(tilt, 1.50, lying)
			foot.x -= 0.10 * h * pointing * (1.0 if i == 2 else -0.6)
			if i == 3 and scratching > 0.01:
				# Up behind the ear, and quick.
				var quick := sin(_clock * 38.0)
				foot = foot.lerp(Vector2(hip.z - 0.42 * h, 0.52 * h + 0.045 * h * quick), scratching)
				tilt = lerpf(tilt, 2.2 + 0.2 * quick, scratching)
		else:
			foot.x -= (0.30 * bowing + 0.33 * lying) * h
			tilt = lerpf(tilt, 1.46, maxf(lying, bowing * 0.92))
			foot.y += lying * 0.012 * h
			if i == 1:
				foot = foot.lerp(Vector2(hip.z - 0.02 * h, 0.27 * h), pointing)
				tilt = lerpf(tilt, -1.25, pointing)
			foot.x -= 0.05 * h * sitting
		if side_on > 0.0:
			foot = foot.lerp(Vector2(float(limb["foot"]) - (0.10 if hind else 0.16) * _tall, (0.16 if i % 2 else 0.08) * _tall), side_on)
			# On its back the paws are drawn up and hang.
			foot = foot.lerp(Vector2(hip.z + (0.10 if hind else -0.12) * _tall, hip.y - (0.52 + 0.03 * sin(_clock * 2.1 + i)) * _tall), upside)
			tilt = lerpf(lerpf(tilt, 0.5 if hind else -0.35, side_on), 0.9 if hind else -1.1, upside)
		var turns := Body.reach(limb, Vector2(hip.z, hip.y), foot, tilt, hind)
		var rest: Array = _rest_turns[i]
		var upper := turns[0] - float(rest[0])
		var lower := turns[1] - float(rest[1])
		var cannon := turns[2] - float(rest[2])
		# The leg hangs from a back that leans, and still stands straight.
		var bone: int = Body.LEGS[i]
		var square := carrier.inverse() * Basis(Vector3.RIGHT, upper)
		if curled > 0.0:
			square = square.slerp(Basis(Vector3.RIGHT, upper - carrier.get_euler().x), curled)
		skeleton.set_bone_pose_rotation(bone, square.get_rotation_quaternion())
		skeleton.set_bone_pose_rotation(bone + 1, Quaternion(Vector3.RIGHT, lower - upper))
		skeleton.set_bone_pose_rotation(bone + 2, Quaternion(Vector3.RIGHT, cannon - lower))

	# The head keeps level while the body rocks under it.
	var tall_pitch := pitch + bend
	var nod := sin(beat * 2.0) * (0.045 + 0.03 * heavy) * walk * moving + sin(_clock * 1.3) * 0.012 + limping * sin(beat) * 0.12
	var reach_down := nose_down * (1.62 + 0.05 * sin(_clock * 3.1))
	var stretched := gallop * moving * 0.30
	var neck_turn: float = _now["neck"] + nod - tall_pitch * 0.75 - 0.35 * snapping - reach_down - stretched - 0.10 * pointing - 0.55 * curled + 0.25 * bowing - 0.22 * lying * (1.0 - curled)
	var head_turn: float = _now["head"] - nod - (_now["neck"] as float) * 0.55 + 0.30 * snapping + reach_down * 0.42 + stretched * 0.9 + 0.22 * lying * (1.0 - curled) + 0.10 * pointing
	var aside: float = _now["look"] * (1.0 - curled) + into * 0.8 + 0.75 * curled + sin(_clock * 2.3) * 0.30 * nose_down - 0.35 * scratching
	skeleton.set_bone_pose_rotation(D.NECK, Quaternion.from_euler(Vector3(neck_turn, aside * 0.5, sin(_clock * 52.0 - 1.7) * 0.30 * wet)))
	skeleton.set_bone_pose_rotation(D.HEAD, Quaternion.from_euler(Vector3(head_turn, aside * 0.5, float(_more["tilt_head"]) + sin(_clock * 52.0 - 2.4) * 0.55 * wet + 0.30 * scratching)))
	var panting: float = _more["pant"]
	var breath := sin(_clock * 15.0)
	var gape := maxf(maxf(float(_more["jaw"]), panting * (0.30 + 0.05 * breath)), 0.55 * snapping)
	skeleton.set_bone_pose_rotation(D.JAW, Quaternion(Vector3.RIGHT, -gape))
	var out := panting * (0.055 + 0.008 * breath) * h
	skeleton.set_bone_pose_position(D.TONGUE, Vector3(0, -0.004 * h * panting, -out))
	skeleton.set_bone_pose_rotation(D.TONGUE, Quaternion(Vector3.RIGHT, -0.16 * panting))

	var flick := maxf(0.0, sin(_clock * 0.9) - 0.96) * 6.0 * sin(_clock * 31.0)
	var loose: bool = plan["ear"] in [&"drop", &"long", &"button"]
	for way: int in [0, 1]:
		var bone: int = D.EAR_L + way
		var outward := -1.0 if way == 0 else 1.0
		var said: float = _now["ears"]
		var back := clampf(-said, 0.0, 1.0)
		var swings := 0.0
		if loose:
			# They hang, so they swing with the step and lag behind the head.
			swings = sin(beat * 2.0 + 0.8) * (0.10 * walk + 0.22 * trot + 0.45 * gallop) * moving
		var spun := sin(_clock * 52.0 - 3.0) * 1.1 * wet
		if loose:
			skeleton.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(0.28 * back - 0.14 * maxf(said, 0.0) - (_now["neck"] as float) * 0.35 + reach_down * 0.4, 0, outward * (0.16 * maxf(said, 0.0) + maxf(0.0, swings) + flick * 0.12 * float(way == int(_clock * 0.2) % 2)) + spun)))
		else:
			skeleton.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(1.05 * back - 0.10 * maxf(said, 0.0), outward * -0.5 * back, outward * (0.10 * back + flick * 0.25 * float(way == int(_clock * 0.2) % 2)) + spun * 0.4)))

	var wagging: float = _now["wag"]
	var swish := sin(_clock * (6.0 + 9.0 * wagging)) * (0.04 + 0.52 * wagging)
	var held: float = _now["tail"]
	# What it can do depends on how the tail is set: a curled one drops, a hanging one rises.
	var hangs := 1.0 if plan["tail"] in [&"sabre", &"whip"] else 0.35
	var raise := held * (1.35 * hangs if held > 0.0 else (0.75 if hangs > 0.9 else 1.35))
	raise += pointing * (0.9 if hangs > 0.9 else 0.0) + bowing * 0.5 * hangs
	skeleton.set_bone_pose_rotation(D.TAIL, Quaternion.from_euler(Vector3(raise - pitch * 0.4 - sitting * 0.35 - lying * 0.25, swish - into * 0.7 + curled * -0.9, 0)))
	skeleton.set_bone_pose_rotation(D.TAIL2, Quaternion.from_euler(Vector3(raise * 0.35 - gallop * 0.25 * moving, sin(_clock * (6.0 + 9.0 * wagging) - 0.9) * (0.03 + 0.45 * wagging) - into * 0.6 - curled * 1.1, 0)))

	var roll := side_on * 1.48 + upside * 1.22 + leaning * 0.13 + sin(_clock * 47.0) * 0.012 * float(_more["shiver"])
	var middle: float = _rest[D.ROOT].y
	rotation.z = roll
	position = Vector3(sin(roll) * middle, lerpf(middle, float(plan["half"]) * 1.02, side_on) - cos(roll) * middle, 0)
