extends RefCounted
## Somebody who is down, over the left shoulder of somebody who carries them. The carrier's legs and
## back keep their own pose; one arm holds the legs that hang down in front, the other is free to swing.
## The one who is carried hangs limp, head down behind.

## Where their hips are from the carrier's left shoulder, right, up and back, in metres.
const HIPS := Vector3(0.03, 0.155, 0.0)
## Which way each part hangs, in the carrier's space (-z is ahead), and how much it swings.
const HANGS: Array[Array] = [
	["thigh_l", "calf_l", Vector3(-0.06, -0.46, -0.88), 0.0],
	["thigh_r", "calf_r", Vector3(0.05, -0.42, -0.90), 0.0],
	["calf_l", "foot_l", Vector3(-0.02, -1.0, -0.02), 0.10],
	["calf_r", "foot_r", Vector3(0.03, -1.0, 0.06), 0.12],
	["upperarm_l", "lowerarm_l", Vector3(0.10, -1.0, -0.02), 0.14],
	["upperarm_r", "lowerarm_r", Vector3(-0.10, -1.0, -0.06), 0.14],
	["lowerarm_l", "hand_l", Vector3(0.03, -1.0, -0.10), 0.20],
	["lowerarm_r", "hand_r", Vector3(-0.03, -1.0, -0.12), 0.20],
]
const TRUNK := Vector3(0.0, -0.62, 0.78)  # From the hips to the neck.


## `h` is a mockup_human.gd that has just been posed, `limp` that of whoever they carry.
static func hold(h: Node3D, limp: Node3D) -> void:
	if h.get("_dst") == null or not is_instance_valid(limp) or limp.get("_dst") == null:
		return
	var body := h.global_basis.orthonormalized()
	_hang(limp, body, h._bone_pos("upperarm_l") + body * HIPS)
	# Round the back of both knees.
	var knees: Vector3 = (limp._bone_pos("calf_l") + limp._bone_pos("calf_r")) * 0.5
	var hips: Vector3 = limp._bone_pos("pelvis")
	var grip := knees.lerp(hips, 0.22) + body * Vector3(0.05, 0.02, -0.09)
	var shoulder: Vector3 = h._bone_pos("upperarm_l")
	h._reach_arm("upperarm_l", "lowerarm_l", "hand_l", grip, shoulder + body * Vector3(-0.45, -0.35, 0.0))
	h._pose_pistol_fingers("l", h.FIST_FINGERS)


static func _hang(limp: Node3D, body: Basis, hips: Vector3) -> void:
	var rig: Skeleton3D = limp._dst
	rig.reset_bone_poses()
	# Belly down over the shoulder: their back is to the sky and their head behind.
	var up := (body * TRUNK).normalized()
	var ahead := (body * Vector3(0, -TRUNK.z, TRUNK.y)).normalized()
	var turn := Basis(ahead.cross(up).normalized(), up, -ahead)
	limp.global_transform = Transform3D(turn, hips)
	limp.global_position += hips - limp._bone_pos("pelvis")
	var into := rig.global_basis.orthonormalized().inverse()
	var beat := sin(Time.get_ticks_msec() * 0.0042)
	for each in HANGS:
		var from := rig.find_bone(each[0])
		var to := rig.find_bone(each[1])
		if from < 0 or to < 0:
			continue
		var way: Vector3 = body * (each[2] + Vector3(0, 0, beat * each[3]))
		limp._aim_bone(from, rig.get_bone_global_pose(to).origin - rig.get_bone_global_pose(from).origin, into * way)


## Takes a body out of the hands of its own game, or gives it back.
static func take_over(limp: Node3D, on: bool) -> void:
	limp.lifted = on
	limp.top_level = on
	limp.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if on else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	if not on:
		limp.transform = Transform3D.IDENTITY
		limp.reset_physics_interpolation()
