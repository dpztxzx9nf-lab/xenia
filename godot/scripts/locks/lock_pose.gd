extends RefCounted
## Two hands at a lock, on a body and in first person: the right one holds the pick, the left one the
## wrench that turns the core. The body's own pose carries on underneath. One Hold describes it for
## everybody who has to know, and for other players it is filled from what they send.

const Melee := preload("res://scripts/melee.gd")
const Kit := preload("res://scripts/world_gen/props/prop_kit.gd")

const LONG := 0.17
const ARM := 0.56  # As far as a hand goes from between the shoulders.
const EYE_ARM := 0.52


class Hold extends RefCounted:
	var face := Transform3D.IDENTITY  # The keyhole in the scene, +z towards the player.
	var angle := 0.0  # Of the pick, in radians from straight up.
	var turned := 0.0  # Of the core.
	var shake := 0.0


## A flat pick with a handle, and the bent wrench. Both lie along -z with the tip at nought.
static func tools() -> Node3D:
	var made := Node3D.new()
	made.name = "Picks"
	var pick := Kit.piece(&"lock_pick", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.rod([Vector3(0, 0.004, 0), Vector3(0, 0, 0.012), Vector3(0, 0, 0.09)], 0.0016, Kit.PALE, 6)
		kit.worked(Vector3(0, 0, 0.145), Vector3(0.011, 0.006, 0.115), Kit.IRON, 0.002), 30.0)
	pick.name = "Pick"
	made.add_child(pick)
	var wrench := Kit.piece(&"lock_wrench", func(kit: Kit) -> void:
		kit.ground_shade = false
		kit.rod([Vector3(0, 0, 0), Vector3(0, 0, 0.022), Vector3(0, -0.16, 0.03)], 0.002, Kit.STEEL, 6), 30.0)
	wrench.name = "Wrench"
	made.add_child(wrench)
	return made


## Where the tools and both fists are, right one first, in the scene. `from` is between the shoulders,
## or the eye. What is too far off to reach is still pointed at.
static func along(from: Transform3D, hold: Hold, most: float) -> Array[Transform3D]:
	var out := hold.face.basis.z.normalized()
	var up := (Vector3.UP - out * out.y).normalized()
	var right := up.cross(out)
	var hole := hold.face.origin
	var off := hole - from.origin
	var spot := from.origin + off.limit_length(most)
	var jitter := right * sin(Time.get_ticks_msec() * 0.09) * 0.003 * hold.shake
	# The pick comes out of the hole to the right and the wrench to the left, so that the lock can be
	# seen between the hands. Both lean the way they are turned.
	var side_way := PI * 0.53 + hold.angle * 0.42
	var lean := (right * sin(side_way) + up * cos(side_way)) * 1.25
	var way := -(out + lean).normalized()
	var pick := Transform3D(Basis(right, up, out), spot)
	pick.basis = _along(way, up)
	pick.origin += jitter
	var wrench := Transform3D(Basis(right, up, out) * Basis(Vector3.BACK, -PI * 0.36 - hold.turned * 0.5), spot)
	var grip := spot - way * LONG + jitter
	var low := wrench * Vector3(0, -0.14, 0.045)
	# Both fists point at the lock, and the arms come from behind them. They lean with the tools.
	return [pick, _fist_at(grip, (out - up * 0.2 + right * 0.35).normalized(), up - right * 0.5, false), _fist_at(low, (out - up * 0.2).normalized(), up + right * 0.5, true), wrench]


## A fist with its wrist on the side of `back` and its thumb on the side of `thumb`.
static func _fist_at(at: Vector3, back: Vector3, thumb: Vector3, left: bool) -> Transform3D:
	var bar := (thumb - back * thumb.dot(back)).normalized()
	return Melee.fist(Transform3D(Basis(bar, back, bar.cross(back)), at), at, left)


static func _along(way: Vector3, up: Vector3) -> Basis:
	return Basis.looking_at(way, up)


static func _lay(tools_in: Node3D, at: Array[Transform3D]) -> void:
	tools_in.global_transform = Transform3D.IDENTITY
	(tools_in.get_child(0) as Node3D).global_transform = at[0]
	(tools_in.get_child(1) as Node3D).global_transform = at[3]


## `h` is a mockup_human.gd that has just been posed.
static func hold_it(h: Node3D, tools_in: Node3D, hold: Hold) -> void:
	if h.get("_dst") == null or not is_instance_valid(tools_in) or not tools_in.is_inside_tree():
		return
	var body := h.global_basis.orthonormalized()
	var shoulders: Array[Vector3] = [h._bone_pos("upperarm_r"), h._bone_pos("upperarm_l")]
	var at := along(Transform3D(body, (shoulders[0] + shoulders[1]) * 0.5), hold, ARM)
	_lay(tools_in, at)
	for i in 2:
		var side: String = ["r", "l"][i]
		h._reach_arm("upperarm_" + side, "lowerarm_" + side, "hand_" + side, at[i + 1].origin, shoulders[i] - body.y * 0.35 + body.x * (0.28 - 0.56 * i) + body.z * 0.2)
		h._set_wrist_basis("hand_" + side, at[i + 1].basis)
		h._pose_pistol_fingers(side, h.FIST_FINGERS)


## The same for first_person_preview.gd, in the space of the view.
static func in_view(view: Node3D, tools_in: Node3D, hold: Hold) -> Array[Transform3D]:
	var at := along(view.global_transform, hold, EYE_ARM)
	if is_instance_valid(tools_in) and tools_in.is_inside_tree():
		_lay(tools_in, at)
	var into := view.global_transform.affine_inverse()
	return [Transform3D.IDENTITY, into * at[1], into * at[2]]
