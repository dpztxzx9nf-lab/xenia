extends Node3D
## What the rigs of the dogs, the wild animals and the birds have in common. The mind of an animal only
## says how fast it goes and how it holds itself; everything eases towards that.

const Builder := preload("res://scripts/wildlife/wildlife_mesh_builder.gd")
const Bone := Builder.Bone

## When in the stride each leg comes forward, in the order of Builder.LEGS.
const WALK: Array[float] = [0.25, 0.75, 0.0, 0.5]
const TROT: Array[float] = [0.0, 0.5, 0.5, 0.0]
const GALLOP: Array[float] = [0.55, 0.68, 0.0, 0.12]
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


## Each kind makes its own skeleton.
func setup(_coat: String) -> void:
	pass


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


func pose(_delta: float) -> void:
	pass
