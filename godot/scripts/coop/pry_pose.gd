extends RefCounted
## Leaning on a bar that is wedged between two doors, on a body and in first person. Two people have
## their bars one over the other. The body's own pose carries on underneath.

const Melee := preload("res://scripts/melee.gd")
const Kit := preload("res://scripts/world_gen/props/prop_kit.gd")

const LONG := 1.05
const GRIP := 0.16  # From the middle of the hold to each hand.
const HOLD := Vector3(0.06, -0.30, -0.36)  # That middle, from between the shoulders.
const EYE_HOLD := Vector3(0.10, -0.27, -0.42)  # And from the eye.
const HEAVE := 0.10
const BEAT := 4.4


## A wrecking bar that lies along -z from its flat end, which is at its middle.
static func bar() -> MeshInstance3D:
	var made := Kit.piece(&"team_bar", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.rod([Vector3(0, 0, 0.05), Vector3(0, 0, LONG - 0.06), Vector3(0, 0.03, LONG - 0.01), Vector3(0, 0.085, LONG - 0.005)], 0.014, Color("B3372B"), 8)
		kit.worked(Vector3(0, 0, 0.03), Vector3(0.034, 0.012, 0.075), Kit.PALE, 0.003)
		kit.worked(Vector3(0, 0.10, LONG - 0.005), Vector3(0.03, 0.05, 0.012), Kit.PALE, 0.003), 60.0)
	made.name = "Bar"
	return made


## Where the bar and both fists are, right one first, in the space of `middle`: where the hold is
## before it is leaned on. `tip` is where the bar goes in.
static func along(middle: Transform3D, tip: Vector3) -> Array[Transform3D]:
	var push := sin(Time.get_ticks_msec() * 0.001 * BEAT) * HEAVE
	var at := middle.origin + middle.basis.x * push + middle.basis.z * absf(push) * 0.4
	var way := (tip - at).normalized()
	var tool := Basis(way, Vector3.UP, Vector3.RIGHT)
	tool.z = way.cross(middle.basis.y).normalized()
	tool.y = tool.z.cross(way)
	# Too far off to reach it, the bar still points there.
	var end := at + way * minf(at.distance_to(tip), LONG - GRIP - 0.08)
	return [
		Transform3D(Basis(tool.z, tool.y, -way), end),
		Melee.fist(Transform3D(tool, at), at - way * GRIP, false),
		Melee.fist(Transform3D(tool, at), at + way * GRIP, true),
	]


## `h` is a mockup_human.gd that has just been posed, `tip` a place in the scene.
static func hold(h: Node3D, thing: Node3D, tip: Vector3) -> void:
	if h.get("_dst") == null or not is_instance_valid(thing):
		return
	var body := h.global_basis.orthonormalized()
	var shoulders: Array[Vector3] = [h._bone_pos("upperarm_r"), h._bone_pos("upperarm_l")]
	var at := along(Transform3D(body, (shoulders[0] + shoulders[1]) * 0.5) * Transform3D(Basis.IDENTITY, HOLD), tip)
	thing.global_transform = at[0]
	for i in 2:
		var side: String = ["r", "l"][i]
		h._reach_arm("upperarm_" + side, "lowerarm_" + side, "hand_" + side, at[i + 1].origin, shoulders[i] - body.y * 0.3 + body.x * (0.25 - 0.5 * i) + body.z * 0.2)
		h._set_wrist_basis("hand_" + side, at[i + 1].basis)
		h._pose_pistol_fingers(side, h.FIST_FINGERS)


## The same for first_person_preview.gd.
static func in_view(view: Node3D, tip: Vector3) -> Array[Transform3D]:
	return along(Transform3D(Basis.IDENTITY, EYE_HOLD), view.global_transform.affine_inverse() * tip)
