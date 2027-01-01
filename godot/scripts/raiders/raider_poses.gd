extends RefCounted
## How a raider looks who is not on their feet, and the one who helps them: crawling, on their back
## in a friend's hands, on their knees with their hands up, and bent over somebody.

const State := {"UP": 0, "DOWN": 1, "HELD": 2, "YIELDS": 3}  # As in raider_npc.gd.
const FEET_AHEAD := 1.0  # Which way the lying body has its feet: 1 is the way it faces.
const ARMS_LENGTH := 1.42  # From the one who pulls to the one on the ground.

const LEANS := 0.62  # Radians.


static func change(h: Node3D, was: int, next: int, gun: String) -> void:
	h.burden = Callable()
	h.set_weapon(gun)
	if was == State.HELD:
		h.set_downed(false)
	match next:
		State.DOWN:
			h.set_move_tech_pose("prone", 1.0)
		State.HELD:
			h.set_move_tech_pose("", 0.0)
			lay(h)
		State.YIELDS:
			h.set_move_tech_pose("", 0.0)
			h.burden = _hands_up
		_:
			h.set_move_tech_pose("", 0.0)


## On the back, as one who has fallen lies, without the fall.
static func lay(h: Node3D) -> void:
	h.set_downed(true)
	if h._anim.assigned_animation == "Death01":
		h._anim.seek(h._anim.current_animation_length, true)


static func lie_dead(h: Node3D, lay_already: bool) -> void:
	h.burden = Callable()
	h.limp = 0.0
	if lay_already:
		h.lifted = true  # As they are.
	else:
		h.set_move_tech_pose("", 0.0)
		h.set_downed(true)


static func hold(who: Node3D, delta: float, stride: Vector3) -> void:
	var h: Node3D = who.humanoid
	var pace := stride.slide(Vector3.UP).length()
	match who.state:
		State.DOWN:
			h.set_player_stance(true, stride, true)
			h.set_move_tech_pose("prone", 1.0)
			h.animate(delta, pace, false, true, true, false)
		State.YIELDS:
			h.set_player_stance(true, Vector3.ZERO, false)
			h.animate(delta, 0.0, false, true, true, false)


## Both hands on whoever lies before them.
static func help(who: Node3D) -> void:
	var h: Node3D = who.humanoid
	var friend: Node3D = null
	if who.hands:
		for other: Node3D in who.manager.raiders:
			if other != who and other.state == State.HELD and not other.dead and other.global_position.distance_to(who.global_position) < 2.6:
				friend = other
	if friend == null:
		if h.burden.is_valid():
			h.burden = Callable()
			h.set_weapon("" if who.unarmed else who._weapon)
		return
	if not h.burden.is_valid():
		h.set_weapon("")
	h.burden = _grip.bind(friend)


static func _grip(h: Node3D, friend: Variant) -> void:
	if not is_instance_valid(friend) or friend.humanoid == null:
		return
	var body := h.global_basis.orthonormalized()
	# Bent over them, looking at what the hands do.
	var aside: Vector3 = (h._dst.global_basis.orthonormalized().inverse() * body.x).normalized()
	for bone: String in ["spine_01", "spine_02", "spine_03"]:
		h._rotate_bone_global(h._dst.find_bone(bone), Quaternion(aside, -LEANS / 3.0))
	for side: String in ["l", "r"]:
		var shoulder: Vector3 = h._bone_pos("upperarm_" + side)
		var other := "r" if (friend.humanoid._bone_pos("upperarm_r") - shoulder).length() < (friend.humanoid._bone_pos("upperarm_l") - shoulder).length() else "l"
		var grip: Vector3 = friend.humanoid._bone_pos("upperarm_" + other) + Vector3.UP * 0.08
		h._reach_arm("upperarm_" + side, "lowerarm_" + side, "hand_" + side, grip, shoulder + body * Vector3(-0.3 if side == "l" else 0.3, -0.3, 0.2))


static func _hands_up(h: Node3D) -> void:
	var body := h.global_basis.orthonormalized()
	var head: Vector3 = h._bone_pos("Head")
	for side: String in ["l", "r"]:
		var out := -1.0 if side == "l" else 1.0
		var shoulder: Vector3 = h._bone_pos("upperarm_" + side)
		h._reach_arm("upperarm_" + side, "lowerarm_" + side, "hand_" + side, head + body * Vector3(0.36 * out, 0.22, -0.06), shoulder + body * Vector3(0.5 * out, -0.1, -0.1))
