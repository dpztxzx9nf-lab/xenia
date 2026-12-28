extends RefCounted
class_name HandPose
## How the fingers of one hand are bent, as 25 angles that can be mixed freely. Both views use
## it: the first-person hands through their shader, and the body through its skeleton.
##
## Each finger has five: curl, spread and twist at its first joint, then the curl of the other two.

const FINGERS: Array[String] = ["thumb", "index", "middle", "ring", "pinky"]
const PER := 5
const SIZE := 25


static func turns(pose: PackedFloat32Array, finger: int) -> Array[Quaternion]:
	var i := finger * PER
	return [
		Quaternion(Vector3.RIGHT, pose[i]) * Quaternion(Vector3.BACK, pose[i + 1]) * Quaternion(Vector3.UP, pose[i + 2]),
		Quaternion(Vector3.RIGHT, pose[i + 3]),
		Quaternion(Vector3.RIGHT, pose[i + 4]),
	]


static func mix(from: PackedFloat32Array, to: PackedFloat32Array, share: float) -> PackedFloat32Array:
	var made := from.duplicate()
	for i in SIZE:
		made[i] = lerpf(from[i], to[i], share)
	return made


## From the older tables: three curls for each finger, by name.
static func from_curls(table: Dictionary) -> PackedFloat32Array:
	var made := PackedFloat32Array()
	made.resize(SIZE)
	for f in 5:
		var curls: Array = table[FINGERS[f]]
		made[f * PER] = curls[0]
		made[f * PER + 3] = curls[1]
		made[f * PER + 4] = curls[2]
	return made


## What the shader needs for each joint: how it has moved from the straight hand. `rests` is
## the list that comes with the baked mesh, the wrist first and then four for each finger.
static func skin(rests: Array, pose: PackedFloat32Array) -> Array[Projection]:
	var made: Array[Projection] = [Projection.IDENTITY]
	for f in 5:
		var bent := turns(pose, f)
		var at := Transform3D.IDENTITY
		var above := Transform3D.IDENTITY
		for k in 3:
			var rest: Transform3D = rests[1 + f * 4 + k]
			at = at * (above.affine_inverse() * rest) * Transform3D(Basis(bent[k]))
			above = rest
			made.append(Projection(at * rest.affine_inverse()))
		made.append(Projection.IDENTITY)  # The fingertip moves with the joint before it.
	return made
