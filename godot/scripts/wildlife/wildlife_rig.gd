extends Node3D
## The skeleton of a four-legged animal and how it moves: a walk, a trot and a gallop with feet
## that stay where they are put down, and the poses in between. The mind of an animal only says
## how fast it goes and how it holds itself; everything eases towards that.

const Builder := preload("res://scripts/wildlife/wildlife_mesh_builder.gd")
const Bone := Builder.Bone

## When in the stride each leg comes forward, in the order of Builder.LEGS.
const WALK: Array[float] = [0.25, 0.75, 0.0, 0.5]
const TROT: Array[float] = [0.0, 0.5, 0.5, 0.0]
const GALLOP: Array[float] = [0.55, 0.68, 0.0, 0.12]
const DUTY := Vector3(0.62, 0.48, 0.30)  # The share of a stride that a foot is down.
const EASE := 7.0

var plan: Dictionary
var skeleton := Skeleton3D.new()
var shown := MeshInstance3D.new()

# What the mind asks for. Angles in radians.
var pace := 0.0  # Metres a second over the ground.
var neck := 0.0  # Up is positive, down to the grass about -2.25.
var head := 0.0
var look := 0.0  # To the left is positive.
var ears := 0.0  # 1 pricked forward, -1 laid back.
var tail := 0.0  # 1 up, -1 tucked.
var wag := 0.0
var crouch := 0.0
var sit := 0.0
var flat := 0.0  # Lying on its side.
## Seconds left of a snap forward with the jaws.
var lunge := 0.0

var _phase := randf()
var _clock := randf() * 20.0
var _now := {"pace": 0.0, "neck": 0.0, "head": 0.0, "look": 0.0, "ears": 0.0, "tail": 0.0, "wag": 0.0, "crouch": 0.0, "sit": 0.0, "flat": 0.0}
var _rest: Array[Vector3] = []
var _rest_turns: Array = []
var _collar: MeshInstance3D


func setup(coat: String) -> void:
	name = "Rig"
	plan = Builder.plan(coat)
	_rest = Builder.joints(plan)
	for bone in Builder.BONES:
		skeleton.add_bone(String(Bone.keys()[bone]))
	for bone in Builder.BONES:
		var parent := Builder.parent_of(bone)
		if parent >= 0:
			skeleton.set_bone_parent(bone, parent)
		skeleton.set_bone_rest(bone, Transform3D(Basis.IDENTITY, _rest[bone] - (_rest[parent] if parent >= 0 else Vector3.ZERO)))
	skeleton.reset_bone_poses()
	add_child(skeleton)
	shown.mesh = Builder.mesh(coat)
	skeleton.add_child(shown)
	shown.skin = skeleton.create_skin_from_rest_transforms()
	shown.skeleton = NodePath("..")
	# Its bones carry it a little out of the box that the mesh was measured by.
	shown.extra_cull_margin = 1.0
	for i in 4:
		var limb := Builder.leg(plan, i)
		var hip := _rest[Builder.LEGS[i]]
		_rest_turns.append(Builder.reach(limb, Vector2(hip.z, hip.y), Vector2(limb["foot"], 0.0), limb["tilt"], i >= 2))
	pose(0.0)


## A band round the neck, for one that belongs to somebody.
func wear_collar(tint: Color) -> void:
	if _collar:
		return
	var holder := BoneAttachment3D.new()
	holder.bone_name = "NECK"
	skeleton.add_child(holder)
	var band := TorusMesh.new()
	band.inner_radius = 0.070
	band.outer_radius = 0.090
	band.rings = 16
	band.ring_segments = 6
	_collar = MeshInstance3D.new()
	_collar.mesh = band
	_collar.material_override = Boot.matte(tint)
	var middle: Vector3 = (plan["neck_at"] as Vector3).lerp(plan["head_at"], 0.70)
	var along: Vector3 = (plan["head_at"] - plan["neck_at"] as Vector3).normalized()
	_collar.transform = Transform3D(Basis(Vector3.RIGHT, along, Vector3.RIGHT.cross(along)), middle - _rest[Bone.NECK])
	_collar.scale = Vector3(1.0, 1.1, 1.16) * float(plan["thick"])
	holder.add_child(_collar)


func collared() -> bool:
	return _collar != null


## Where the jaws are, in the space of whatever holds the rig.
func mouth() -> Vector3:
	return transform * (skeleton.transform * (skeleton.get_bone_global_pose(Bone.HEAD) * ((plan["nose"] as Vector3) - _rest[Bone.HEAD])))


func skull() -> Vector3:
	return transform * (skeleton.transform * (skeleton.get_bone_global_pose(Bone.HEAD) * Vector3(0, 0.03, -0.08)))


## How far down a foot is, for a check on the gait.
func foot_height(which: int) -> float:
	var limb := Builder.leg(plan, which)
	var bone := Builder.LEGS[which] + 2
	var hip := _rest[Builder.LEGS[which]]
	return (skeleton.get_bone_global_pose(bone) * (Vector3(hip.x, 0.0, limb["foot"]) - _rest[bone])).y


## Go straight to what was asked for, without easing.
func snap() -> void:
	for key: String in _now:
		_now[key] = get(key)
	pose(0.0)


func pose(delta: float) -> void:
	_clock += delta
	lunge = maxf(0.0, lunge - delta)
	for key: String in _now:
		var quick := 3.4 if key == "flat" or key == "sit" else (12.0 if key == "pace" else EASE)
		_now[key] = lerpf(_now[key], get(key), 1.0 - exp(-quick * delta))
	var tall: float = (plan["fore"]["hip"] as Vector3).y
	var going: float = _now["pace"]
	var trot := smoothstep(1.7, 2.6, going) * (1.0 - smoothstep(5.0, 7.0, going))
	var gallop := smoothstep(5.0, 7.0, going)
	var walk := 1.0 - trot - gallop
	var stride := clampf(0.95 * tall + 0.36 * going, 0.5, maxf(0.5, 4.6 * tall * float(plan["stride"])))
	_phase = fposmod(_phase + going * delta / stride, 1.0)
	var moving := smoothstep(0.04, 0.35, going)
	var down := DUTY.dot(Vector3(walk, trot, gallop))
	var swing := minf(stride * down, 0.95 * tall) * moving
	var lift := tall * Vector3(0.12, 0.19, 0.27).dot(Vector3(walk, trot, gallop)) * moving

	var sitting: float = _now["sit"]
	var lying: float = _now["flat"]
	var low: float = _now["crouch"]
	var snapping := sin(PI * clampf(lunge / 0.35, 0.0, 1.0)) if lunge > 0.0 else 0.0

	# The body: it breathes, bobs with the step and rocks in a gallop.
	var span: float = plan["hind"]["hip"].z - plan["fore"]["hip"].z
	var pitch := 0.66 * sitting + sin(TAU * _phase) * 0.085 * gallop * moving - 0.05 * low
	var grazing := clampf(-(_now["neck"] as float) - 1.0, 0.0, 1.0)
	pitch -= 0.17 * grazing
	pitch += 0.12 * snapping
	var rise := absf(sin(TAU * _phase)) * 0.022 * tall * (walk + trot * 1.6) * moving + sin(TAU * _phase + 1.2) * 0.07 * tall * gallop * moving
	rise += sin(_clock * 1.9) * 0.0035
	rise -= low * tall * 0.17 + swing * 0.09 + grazing * 0.045
	rise += float(plan["fore"]["hip"].z) * sin(pitch) * sitting
	var root_at: Vector3 = _rest[Bone.ROOT] + Vector3(0, rise, -0.10 * snapping)
	skeleton.set_bone_pose_position(Bone.ROOT, root_at)
	skeleton.set_bone_pose_rotation(Bone.ROOT, Quaternion(Vector3.RIGHT, pitch))

	for i in 4:
		var hind := i >= 2
		var limb := Builder.leg(plan, i)
		var hip := root_at + Basis(Vector3.RIGHT, pitch) * (_rest[Builder.LEGS[i]] - _rest[Bone.ROOT])
		var turn := fposmod(_phase + WALK[i] * walk + TROT[i] * trot + GALLOP[i] * gallop, 1.0)
		var ahead := 0.0
		var up := 0.0
		if turn < down:
			ahead = lerpf(-0.5, 0.5, turn / down)
		else:
			var through := (turn - down) / (1.0 - down)
			ahead = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, through))
			up = sin(PI * through)
		var foot := Vector2(float(limb["foot"]) + ahead * swing, up * lift)
		var tilt: float = limb["tilt"] - up * moving * (0.6 if hind else 0.8)
		if hind:
			foot.x = lerpf(foot.x, hip.z - 0.12 * tall, sitting)
			tilt = lerpf(tilt, 1.42, sitting)
		if lying > 0.0:
			# Slack legs, drawn up a little.
			foot = foot.lerp(Vector2(float(limb["foot"]) - (0.10 if hind else 0.16) * tall, (0.16 if i % 2 else 0.08) * tall), lying)
			tilt = lerpf(tilt, 0.5 if hind else -0.35, lying)
		var turns := Builder.reach(limb, Vector2(hip.z, hip.y), foot, tilt, hind)
		var rest: Array = _rest_turns[i]
		var upper := turns[0] - float(rest[0])
		var lower := turns[1] - float(rest[1])
		var cannon := turns[2] - float(rest[2])
		var bone: int = Builder.LEGS[i]
		skeleton.set_bone_pose_rotation(bone, Quaternion(Vector3.RIGHT, upper - pitch))
		skeleton.set_bone_pose_rotation(bone + 1, Quaternion(Vector3.RIGHT, lower - upper))
		skeleton.set_bone_pose_rotation(bone + 2, Quaternion(Vector3.RIGHT, cannon - lower))

	# The head keeps level while the body rocks under it.
	var nod := sin(TAU * _phase * 2.0) * 0.035 * walk * moving + sin(_clock * 1.3) * 0.012
	var neck_turn: float = _now["neck"] + nod - pitch * 0.75 - 0.35 * snapping
	var head_turn: float = _now["head"] - nod - (_now["neck"] as float) * 0.55 + 0.3 * snapping
	var aside: float = _now["look"]
	skeleton.set_bone_pose_rotation(Bone.NECK, Quaternion.from_euler(Vector3(neck_turn, aside * 0.5, 0)))
	skeleton.set_bone_pose_rotation(Bone.HEAD, Quaternion.from_euler(Vector3(head_turn, aside * 0.5, 0)))
	var flick := maxf(0.0, sin(_clock * 0.9) - 0.96) * 6.0 * sin(_clock * 31.0)
	for way: int in [0, 1]:
		var bone: int = Bone.EAR_L + way
		var out := -1.0 if way == 0 else 1.0
		var back: float = clampf(-(_now["ears"] as float), 0.0, 1.0)
		skeleton.set_bone_pose_rotation(bone, Quaternion.from_euler(Vector3(0.9 * back + 0.15 * (_now["ears"] as float) * -1.0, 0, out * (0.18 * back + flick * 0.25 * float(way == int(_clock * 0.2) % 2)))))
	var beat: float = _now["wag"]
	var swish := sin(_clock * (6.0 + 9.0 * beat)) * (0.05 + 0.62 * beat)
	skeleton.set_bone_pose_rotation(Bone.TAIL, Quaternion.from_euler(Vector3(-1.45 * maxf(_now["tail"], 0.0) - 0.7 * minf(_now["tail"], 0.0) - pitch * 0.4, swish, 0)))

	# On its side, the middle of the body stays over the same spot.
	var roll := lying * 1.48
	var middle: float = _rest[Bone.ROOT].y
	rotation.z = roll
	position = Vector3(sin(roll) * middle, lerpf(middle, float(plan["half"]) * 1.02, lying) - cos(roll) * middle, 0)
