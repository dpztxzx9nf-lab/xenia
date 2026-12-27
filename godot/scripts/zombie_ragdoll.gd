extends Node

## Client-side PhysicalBoneSimulator3D ragdoll for dead zombies.
## Builds a lightweight 11-bone capsule ragdoll matched to the skeleton's rest
## proportions, applies directional killing-blow impulses, caps concurrent active
## simulations, and freezes settled corpses back onto the skeleton so ongoing
## physics cost drops to zero.

const BlastWave := preload("res://scripts/blast_wave.gd")
const Melee := preload("res://scripts/melee.gd")

const MAX_ACTIVE := 12
const MIN_SIM_TIME := 0.45
const SETTLE_HOLD := 0.18
const MAX_SIM_TIME := 1.50
const MAX_BLAST_SIM_TIME := 2.60
const SETTLE_LINEAR := 0.35
const SETTLE_ANGULAR := 0.65
const LINEAR_DAMP := 1.15
const ANGULAR_DAMP := 2.80
## A body thrown by a vehicle or a blast. No bone ever goes faster than this, whatever it met.
const MOST_SPEED := 17.0
const MOST_RISE := 7.5
const FLIGHT_DAMP := 0.25
const MAX_FLIGHT := 3.6  # Seconds, for one that is still in the air when its time is up.
const BLAST_THROW := 11.5
## One that is simply shot or struck down drops as fast as everything else here falls, so it has
## weight. A thrown body keeps the ordinary pull, which its flight was measured against.
const FALL_PULL := 1.35
const FALL_DAMP := 0.85
## By then it is on the ground. What still slides or rolls comes to rest instead of stopping dead.
const EASE_AFTER := 0.70
const EASE_DAMP := Vector2(3.2, 6.0)  # Straight on, and turning.
const ROLL_DAMP := 2.2  # Turning, while it still has to roll over.
const LIMP_PULL := 3.4
const PROPPED := 0.38  # Meters a shin or a forearm is over the lowest part when it has not come down.
const DRAW_OVER := 10.0  # Meters per second squared, on those.
## One that balances on its knees is not down yet. It goes on over, the way it was falling.
const UPRIGHT := 0.48  # Meters the chest is over the lowest part.
const TOPPLE_AFTER := 0.35
const TOPPLE_PACE := 1.3  # It only needs help while its chest is slower than this.
const TOPPLE := 9.0  # Meters per second squared.
const LATE := 0.10  # Seconds more for one that is still on its way down when its time is up.
## The share of a running body's own speed it keeps along the blow, and against it.
const CARRY_WITH := 0.55
const CARRY_AGAINST := 0.12
## How far off the middle of a part a shot can push it round, and how much of the shot does.
const LEVER := 0.10
const LEVER_SHARE := 0.30

# Parent bones always precede children so pose capture and joint binding stay in order.
# Each entry: bone name, child bone used to measure length ("" for leaf), capsule radius,
# base mass (kg), and 6DOF angular limits in degrees [x_lo, x_hi, y_lo, y_hi, z_lo, z_hi].
const BONE_SPECS: Array[Dictionary] = [
	{"name": "pelvis", "child": "spine_01", "radius": 0.125, "mass": 18.0, "root": true},
	{"name": "spine_02", "child": "neck_01", "radius": 0.135, "mass": 24.0, "limits": [-28.0, 36.0, -22.0, 22.0, -20.0, 20.0]},
	{"name": "Head", "child": "", "length": 0.20, "radius": 0.105, "mass": 5.0, "limits": [-42.0, 38.0, -40.0, 40.0, -25.0, 25.0]},
	{"name": "upperarm_l", "child": "lowerarm_l", "radius": 0.060, "mass": 3.5, "damp": 1.35, "limits": [-110.0, 110.0, -90.0, 90.0, -115.0, 110.0]},
	{"name": "lowerarm_l", "child": "hand_l", "radius": 0.054, "mass": 2.5, "damp": 1.35, "limits": [0.0, 118.0, -35.0, 35.0, -8.0, 8.0]},
	{"name": "upperarm_r", "child": "lowerarm_r", "radius": 0.060, "mass": 3.5, "damp": 1.35, "limits": [-110.0, 110.0, -90.0, 90.0, -110.0, 115.0]},
	{"name": "lowerarm_r", "child": "hand_r", "radius": 0.054, "mass": 2.5, "damp": 1.35, "limits": [0.0, 118.0, -35.0, 35.0, -8.0, 8.0]},
	{"name": "thigh_l", "child": "calf_l", "radius": 0.084, "mass": 9.0, "limits": [-85.0, 25.0, -22.0, 22.0, -25.0, 25.0]},
	{"name": "calf_l", "child": "foot_l", "radius": 0.068, "mass": 5.0, "limits": [0.0, 115.0, -8.0, 8.0, -5.0, 5.0]},
	{"name": "thigh_r", "child": "calf_r", "radius": 0.084, "mass": 9.0, "limits": [-85.0, 25.0, -22.0, 22.0, -25.0, 25.0]},
	{"name": "calf_r", "child": "foot_r", "radius": 0.068, "mass": 5.0, "limits": [0.0, 115.0, -8.0, 8.0, -5.0, 5.0]},
]

static var _active: Array = []

var _skeleton: Skeleton3D
var _owner_root: Node3D
var _sim: PhysicalBoneSimulator3D
var _bones: Dictionary = {}  # bone_name -> PhysicalBone3D
var _simulating := false
var _frozen := false
var _head_gone := false
var _up := Vector3.UP
var _sim_time := 0.0
var _max_sim_time := MAX_SIM_TIME
var _still_time := 0.0
var _pending_impulse: Dictionary = {}
var _impulse_applied := false
var _thrown := false
var _eased := false
var _rolling := false
var _ground := Vector3.UP
var _topple_way := Vector3.ZERO  # Along the ground.
var _low := false  # On the ground already, so its knees have nothing left to give.


## The speed at which a vehicle going this fast throws whoever it hits: its own way, up over the
## hood, and never faster than MOST_SPEED.
static func launch_of(vehicle: Vector3, up := Vector3.UP) -> Vector3:
	var flat := vehicle.slide(up)
	var pace := flat.length()
	if not vehicle.is_finite() or pace < 0.5:
		return Vector3.ZERO
	var rise := clampf(1.4 + pace * 0.24, 1.6, MOST_RISE)
	return (flat / pace * minf(pace * 0.85, 15.0) + up * rise).limit_length(MOST_SPEED)


static func can_simulate() -> bool:
	return not OS.has_feature("dedicated_server") and not ("--dedicated" in OS.get_cmdline_user_args())


static func active_count() -> int:
	_prune_active()
	return _active.size()


static func _prune_active() -> void:
	for i in range(_active.size() - 1, -1, -1):
		if not is_instance_valid(_active[i]) or not _active[i]._simulating:
			_active.remove_at(i)


static func activate(skeleton: Skeleton3D, params: Dictionary = {}) -> Node:
	if not can_simulate() or skeleton == null or not skeleton.is_inside_tree():
		return null
	_prune_active()
	while _active.size() >= MAX_ACTIVE:
		var oldest: Node = _active.pop_front()
		if is_instance_valid(oldest):
			oldest.freeze()
	var ragdoll: Node = (load("res://scripts/zombie_ragdoll.gd") as GDScript).new()
	ragdoll.name = "ZombieRagdoll"
	skeleton.add_child(ragdoll)
	if not ragdoll._setup(skeleton, params):
		ragdoll.queue_free()
		return null
	_active.append(ragdoll)
	return ragdoll


func is_simulating() -> bool:
	return _simulating and not _frozen


func is_settled() -> bool:
	return _frozen or (_sim_time >= MIN_SIM_TIME and _still_time >= 0.10)


func pelvis_world_position() -> Vector3:
	if _simulating and _bones.has("pelvis") and is_instance_valid(_bones["pelvis"]):
		return (_bones["pelvis"] as PhysicalBone3D).global_position
	if is_instance_valid(_skeleton):
		var idx := _skeleton.find_bone("pelvis")
		if idx >= 0:
			var gp := _skeleton.get_bone_global_pose_no_override(idx) if _simulating else _skeleton.get_bone_global_pose(idx)
			return _skeleton.global_transform * gp.origin
	return Vector3.ZERO


func _setup(skeleton: Skeleton3D, params: Dictionary) -> bool:
	_skeleton = skeleton
	_owner_root = params.get("owner_root", null) as Node3D
	_head_gone = bool(params.get("head_gone", false))
	var up: Vector3 = params.get("up", Vector3.UP)
	_up = up.normalized() if up.length_squared() > 0.01 else Vector3.UP
	_ground = _up
	var zone: int = int(params.get("zone", 0))
	_low = bool(params.get("low", false))
	_max_sim_time = MAX_BLAST_SIM_TIME if zone == 4 else MAX_SIM_TIME
	_thrown = (params.get("launch", Vector3.ZERO) as Vector3).length_squared() > 0.01
	if _thrown:
		_max_sim_time = MAX_BLAST_SIM_TIME
	var heavy: bool = bool(params.get("heavy", false))
	var mass_scale := 1.45 if heavy else 1.0
	var width_scale := 1.12 if heavy else 1.0

	_sim = PhysicalBoneSimulator3D.new()
	_sim.name = "RagdollSimulator"
	_skeleton.add_child(_sim)

	for spec in BONE_SPECS:
		var bname: String = spec["name"]
		if bname == "Head" and _head_gone:
			continue
		var idx := _skeleton.find_bone(bname)
		if idx < 0:
			continue
		var grest := _skeleton.get_bone_global_rest(idx)
		var child_name: String = spec.get("child", "")
		var length: float = float(spec.get("length", 0.20))
		var local_dir := Vector3.UP
		if not child_name.is_empty():
			var cidx := _skeleton.find_bone(child_name)
			if cidx >= 0:
				var cgrest := _skeleton.get_bone_global_rest(cidx)
				var delta_local := grest.affine_inverse() * cgrest.origin
				if delta_local.length() > 0.04:
					length = delta_local.length()
					local_dir = delta_local.normalized()

		var radius := float(spec["radius"]) * width_scale
		var cap_height := maxf(length, radius * 2.05)
		var align := Basis(Quaternion(Vector3.UP, local_dir))
		var body_offset := Transform3D(align, local_dir * (length * 0.5))

		var pb := PhysicalBone3D.new()
		pb.name = "PB_" + bname
		pb.bone_name = bname
		pb.mass = float(spec["mass"]) * mass_scale
		pb.linear_damp = FLIGHT_DAMP if _thrown else (LINEAR_DAMP if zone == 4 else FALL_DAMP)
		pb.gravity_scale = 1.0 if _thrown or zone == 4 else FALL_PULL
		pb.angular_damp = float(spec.get("damp", ANGULAR_DAMP))
		pb.friction = 0.95
		pb.bounce = 0.02
		pb.can_sleep = true
		# Collide with world geometry on layer 1; live players, zombies and bullets pass cleanly.
		pb.collision_layer = 0
		pb.collision_mask = 1
		pb.body_offset = body_offset
		pb.joint_offset = body_offset.affine_inverse()

		if bool(spec.get("root", false)):
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		else:
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_6DOF
			var lim: Array = spec["limits"]
			_apply_6dof_limits(pb, lim)

		var shape_node := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = radius
		capsule.height = cap_height
		shape_node.shape = capsule
		pb.add_child(shape_node)

		_sim.add_child(pb)
		_bones[bname] = pb

	if _bones.is_empty():
		_sim.queue_free()
		_sim = null
		return false

	_pending_impulse = params.duplicate()
	_sim.physical_bones_start_simulation()
	_simulating = true
	_apply_impulse_now()
	return true


func _apply_6dof_limits(pb: PhysicalBone3D, lim: Array) -> void:
	var axes := ["x", "y", "z"]
	for i in 3:
		var a: String = axes[i]
		pb.set("joint_constraints/%s/linear_limit_enabled" % a, true)
		pb.set("joint_constraints/%s/linear_limit_lower" % a, 0.0)
		pb.set("joint_constraints/%s/linear_limit_upper" % a, 0.0)
		pb.set("joint_constraints/%s/angular_limit_enabled" % a, true)
		pb.set("joint_constraints/%s/angular_limit_lower" % a, deg_to_rad(float(lim[i * 2])))
		pb.set("joint_constraints/%s/angular_limit_upper" % a, deg_to_rad(float(lim[i * 2 + 1])))


func _apply_impulse_now() -> void:
	if _impulse_applied or not _simulating:
		return
	_impulse_applied = true
	var params := _pending_impulse
	var up := _up
	var away: Vector3 = params.get("away", Vector3.ZERO)
	if away.length_squared() < 0.001:
		away = -_skeleton.global_basis.z
	away = away.slide(up)
	away = away.normalized() if away.length_squared() > 0.001 else Vector3.FORWARD
	# With its legs swept from under it, it comes down the other way.
	_topple_way = -away if int(params.get("zone", 0)) == 2 else away

	var zone: int = int(params.get("zone", 0))
	var hard: bool = bool(params.get("hard", false))
	var heavy: bool = bool(params.get("heavy", false))
	var weapon_class: String = String(params.get("weapon_class", "rifle"))
	var melee_knock: float = float(params.get("melee_knock", 0.0))
	var hit_at: Vector3 = params.get("hit_at", Vector3.ZERO)
	var pre_vel: Vector3 = params.get("pre_velocity", Vector3.ZERO)

	if bool(params.get("resting", false)):
		return  # It already lies there. Whoever woke it gives the shove.
	if _thrown:
		_launch((params["launch"] as Vector3) * (0.62 if heavy else 1.0), String(params.get("launch_by", "")) == "vehicle")
		return

	# A running body keeps some of its own speed, but goes down the way it was hit and not on past
	# whoever hit it.
	var carry := pre_vel.limit_length(6.0)
	var along := carry.dot(away)
	carry = (carry - away * along) * CARRY_WITH + away * along * (CARRY_WITH if along > 0.0 else CARRY_AGAINST)
	if carry.length_squared() > 0.01:
		for bname in _bones:
			_kick(bname, carry)

	# Heavy zombies resist being launched while still dropping with real weight.
	var scale := 0.60 if heavy else 1.0
	# A shot from a roof drives it down, and one from below lifts it a little.
	var dive := clampf(float(params.get("dive", 0.0)), -0.7, 0.3)
	# The skeleton faces +Z.
	var ahead := _skeleton.global_basis.z.slide(up).normalized()

	# Zone enum values match Zombie.Zone: BODY=0, HEAD=1, LEGS=2, MELEE=3, BLAST=4
	if zone == 4:
		# Explosion: strong radial launch + upward arc + slight torso tumble.
		var launch := (away * 8.2 + up * 4.8) * scale
		_kick("pelvis", launch * 1.0)
		_kick("spine_02", launch * 1.15)
		_kick("Head", launch * 1.25)
		_kick("thigh_l", launch * 0.65)
		_kick("thigh_r", launch * 0.65)
		_kick("upperarm_l", (launch + away.cross(up) * 1.8) * 0.8)
		_kick("upperarm_r", (launch - away.cross(up) * 1.8) * 0.8)
	elif zone == 1:
		# Headshot: the skull snaps back, the chest is dragged after it, and the legs just quit.
		var snap := (6.8 if hard else 5.6) * scale
		_kick("Head", away * snap * 1.85 + up * (1.6 + dive * 2.0) * scale)
		_kick("spine_02", away * snap * 0.95 + up * (0.35 + dive * 2.0) * scale)
		_kick("pelvis", away * snap * 0.38 - up * 0.9 * scale)
		_fold(ahead, 1.3 * scale)
	elif zone == 2:
		# Leg shot: the leg is swept from under it, so the hips drop and the rest comes down on top,
		# along the line of the shot.
		var left_dist := _bone_dist("thigh_l", hit_at)
		var right_dist := _bone_dist("thigh_r", hit_at)
		var side := "l" if left_dist <= right_dist else "r"
		var other := "r" if side == "l" else "l"
		var sweep := 5.0 * scale
		_kick("thigh_" + side, away * sweep)
		_kick("calf_" + side, away * sweep * 1.2)
		_kick("thigh_" + other, away * sweep * 0.45)
		_kick("calf_" + other, away * sweep * 0.30)
		_kick("pelvis", (away * 3.3 - up * 2.4) * scale)
		_kick("spine_02", (away * 2.9 - up * 1.6) * scale)
		_kick("Head", (away * 2.2 - up * 1.0) * scale)
		_fold(ahead, 0.9 * scale)
	elif zone == 3:
		# Melee / kick: weighty shove along the swing, launching the killing blow cleanly. One from
		# overhead beats it into the ground, and a boot takes the middle and leaves the head behind.
		var shove := clampf(4.0 + melee_knock * 0.7, 4.2, 8.4) * scale
		var lift := (0.80 if hard or melee_knock >= 4.0 else 0.40) * scale
		var how := int(params.get("struck_how", Melee.How.SWING))
		var kicked := how == Melee.How.KICK
		if how == Melee.How.SMASH or how == Melee.How.SLAM:
			lift = -2.4 * scale
			shove *= 0.80
			_fold(ahead, 1.6 * scale)
		_kick("spine_02", away * shove * 1.10 + up * lift)
		_kick("Head", away * shove * (0.70 if kicked else 1.15) + up * lift * 0.9)
		_kick("pelvis", away * shove * (1.20 if kicked else 0.90) + up * lift * 0.50)
		_kick("thigh_l", away * shove * 0.55)
		_kick("thigh_r", away * shove * 0.55)
		_push_round(hit_at, away * shove)
	else:
		# Gunfire body kill: scaled by weapon class (shotgun/marksman blast harder than pistol).
		var push := 3.2
		var lift := 0.15
		match weapon_class:
			"shotgun":
				push = 8.4
				lift = 1.75
			"marksman":
				push = 6.6
				lift = 1.20
			"rifle":
				push = 4.2
				lift = 0.22
			"light":
				push = 3.1
				lift = 0.12
		if hard:
			push = maxf(push * 1.2, 5.2)
			lift = maxf(lift, 0.95)
		push *= scale
		lift = (lift + dive * push * 0.5) * scale
		var side_vec := away.cross(up).normalized()
		var twist := 0.0
		if hit_at != Vector3.ZERO and _bones.has("spine_02"):
			var torso_pos := (_bones["spine_02"] as PhysicalBone3D).global_position
			twist = clampf((hit_at - torso_pos).dot(side_vec) * 4.5, -1.0, 1.0)
		_kick("spine_02", away * push * 1.25 + up * lift + side_vec * twist * push * 0.30)
		_kick("pelvis", away * push * 0.85 + up * lift * 0.50)
		# The head is dragged along after the chest, so it lags for a moment.
		_kick("Head", away * push * 0.80 + up * lift * 0.40)
		_push_round(hit_at, away * push)
		if weapon_class in ["light", "rifle"] and not hard:
			# Nothing throws it off its feet, so its knees go first.
			_fold(ahead, 1.2 * scale)


# The knees give way: thighs forwards, shins back, and the hips straight down between them.
func _fold(ahead: Vector3, speed: float) -> void:
	if _low:
		return
	for side: String in ["l", "r"]:
		# Never quite both at once.
		var share := randf_range(0.7, 1.15)
		_kick("thigh_" + side, (ahead - _up * 0.5) * speed * share)
		_kick("calf_" + side, -ahead * speed * 0.9 * share)
	_kick("pelvis", -_up * speed)


# A shot off to one side of the part it met turns that part, and the body after it.
func _push_round(at: Vector3, speed: Vector3) -> void:
	if at == Vector3.ZERO:
		return
	var met := ""
	var gap := 0.6
	for bname: String in _bones:
		var far := _bone_dist(bname, at)
		if far < gap:
			gap = far
			met = bname
	if met.is_empty():
		return
	var pb: PhysicalBone3D = _bones[met]
	var arm := (at - pb.global_position).limit_length(LEVER)
	pb.apply_impulse(speed * pb.mass * LEVER_SHARE, arm)


## The whole body goes at once. A bumper takes the legs from under it, so the head comes down on
## the hood; a blast from the ground turns it over the other way.
func _launch(speed: Vector3, scooped: bool) -> void:
	var flat := speed.slide(_up)
	var side := _up.cross(flat).normalized() if flat.length() > 0.1 else Vector3.RIGHT
	var spin := side * clampf(flat.length() * 0.22, 0.6, 3.2) * (-1.0 if scooped else 1.0) + _up * randf_range(-0.9, 0.9)
	var middle := pelvis_world_position()
	for bname: String in _bones:
		var pb: PhysicalBone3D = _bones[bname]
		var loose := 1.0 if bname in ["pelvis", "spine_02", "Head"] else randf_range(0.85, 1.12)
		_kick(bname, (speed * loose + spin.cross(pb.global_position - middle)).limit_length(MOST_SPEED))


## A blast nearby, while it is still moving. `power` is 1 in the open and less behind a wall.
func shock(at: Vector3, radius: float, power: float) -> void:
	if not is_simulating():
		return
	_thrown = true
	_still_time = 0.0
	_max_sim_time = _sim_time + MAX_BLAST_SIM_TIME
	for bname: String in _bones:
		var pb: PhysicalBone3D = _bones[bname]
		pb.linear_damp = FLIGHT_DAMP
		pb.angular_damp = ANGULAR_DAMP
		pb.gravity_scale = 1.0
		# Each part by its own distance, which is what turns the body over.
		_kick(bname, BlastWave.speed_at(pb.global_position, at, radius, BLAST_THROW * power))


## A vehicle or a wall can squeeze a body out at any speed. Nothing leaves faster than this.
func _hold_back() -> void:
	for pb: PhysicalBone3D in _bones.values():
		var speed := pb.linear_velocity
		var rise := speed.dot(_up)
		if rise > MOST_RISE + 1.0:
			speed -= _up * (rise - MOST_RISE - 1.0)
		speed = speed.limit_length(MOST_SPEED)
		if speed != pb.linear_velocity:
			pb.linear_velocity = speed


func fastest() -> float:
	var most := 0.0
	for pb: PhysicalBone3D in _bones.values():
		most = maxf(most, pb.linear_velocity.length())
	return most


# On the ground by now: it stops sliding, and the limbs go limp, or a knee or an arm that is still
# up would never slump down.
func _ease() -> void:
	_eased = true
	_feel_ground()
	for bname: String in ["pelvis", "spine_02", "Head"]:
		var pb: PhysicalBone3D = _bones.get(bname)
		if pb == null:
			continue
		pb.linear_damp = EASE_DAMP.x
		pb.angular_damp = EASE_DAMP.y
	# An arm that still points up flops down.
	for bname: String in ["upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r"]:
		var pb: PhysicalBone3D = _bones.get(bname)
		if pb:
			pb.gravity_scale = LIMP_PULL
			pb.linear_damp = 0.1
			pb.angular_damp = ANGULAR_DAMP
			pb.friction = 0.3


# How far a part is over the lowest one, square to the ground.
func _over_ground(bname: String) -> float:
	if not _bones.has(bname):
		return 0.0
	var low := INF
	for pb: PhysicalBone3D in _bones.values():
		low = minf(low, pb.global_position.dot(_ground))
	return (_bones[bname] as PhysicalBone3D).global_position.dot(_ground) - low


# Which way the ground under it faces. It may have been killed on a ramp.
func _feel_ground() -> void:
	var at := pelvis_world_position()
	var ray := PhysicsRayQueryParameters3D.create(at + _up * 0.3, at - _up * 1.5, 1)
	var hit := _skeleton.get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and (hit["normal"] as Vector3).dot(_up) > 0.7:
		_ground = hit["normal"]


# See it down: over if it still kneels, and flat if it lies on its side with a limb in the air.
# True while there is something left to do.
func _see_down(delta: float) -> bool:
	if _over_ground("spine_02") > UPRIGHT:
		var chest: PhysicalBone3D = _bones["spine_02"]
		if chest.linear_velocity.length() < TOPPLE_PACE:
			for bname: String in ["spine_02", "Head"]:
				_kick(bname, _topple_way * TOPPLE * delta)
		return true
	if not _eased:
		return false
	var busy := false
	var front := Vector3.ZERO
	for bname: String in ["calf_l", "calf_r", "lowerarm_l", "lowerarm_r"]:
		if _over_ground(bname) > PROPPED:
			if not busy:
				front = _front()
			busy = true
			_kick(bname, front * DRAW_OVER * delta)
	if busy != _rolling:
		_rolling = busy
		for bname: String in _bones:
			var arm := bname.contains("arm")
			var firm := EASE_DAMP.y if not arm else ANGULAR_DAMP
			(_bones[bname] as PhysicalBone3D).angular_damp = (0.4 if arm else ROLL_DAMP) if busy else firm
	return busy


# Which way along the ground its chest faces, when it lies on its side.
func _front() -> Vector3:
	var chest: PhysicalBone3D = _bones.get("spine_02")
	if chest == null:
		return Vector3.ZERO
	var rest := _skeleton.get_bone_global_rest(_skeleton.find_bone("spine_02")).basis
	var turned := (chest.global_transform * chest.body_offset.affine_inverse()).basis * rest.inverse()
	return (turned * Vector3.BACK).slide(_up).normalized()


func _in_flight() -> bool:
	var pelvis: PhysicalBone3D = _bones.get("pelvis")
	return pelvis != null and pelvis.linear_velocity.length() > 1.6


func _kick(bname: String, velocity_delta: Vector3) -> void:
	if not _bones.has(bname):
		return
	var pb: PhysicalBone3D = _bones[bname]
	if is_instance_valid(pb):
		pb.apply_central_impulse(velocity_delta * pb.mass)


func _bone_dist(bname: String, point: Vector3) -> float:
	if point == Vector3.ZERO or not _bones.has(bname):
		return 0.0
	var pb: PhysicalBone3D = _bones[bname]
	return pb.global_position.distance_to(point) if is_instance_valid(pb) else 999.0


func _physics_process(delta: float) -> void:
	if not _simulating or _frozen:
		return
	_sim_time += delta
	var busy := false
	if _thrown:
		_hold_back()
	elif _max_sim_time <= MAX_SIM_TIME and _sim_time >= TOPPLE_AFTER:
		busy = _see_down(delta)
	if not _thrown and not _eased and not busy and _sim_time >= EASE_AFTER and _max_sim_time <= MAX_SIM_TIME:
		if not _in_flight():
			_ease()
	if _sim_time >= _max_sim_time and not (_sim_time < (MAX_FLIGHT if _thrown else _max_sim_time + LATE) and (_in_flight() or busy)):
		freeze()
		return
	if _sim_time >= MIN_SIM_TIME:
		var max_lin := 0.0
		var max_ang := 0.0
		# A limb that is still up keeps it busy. One that is down may tremble without keeping it awake.
		for bname: String in ["pelvis", "spine_02", "Head"]:
			if _bones.has(bname) and is_instance_valid(_bones[bname]):
				var pb: PhysicalBone3D = _bones[bname]
				max_lin = maxf(max_lin, pb.linear_velocity.length())
				max_ang = maxf(max_ang, pb.angular_velocity.length())
		if not busy and max_lin <= SETTLE_LINEAR and max_ang <= SETTLE_ANGULAR:
			_still_time += delta
			if not _eased and not _thrown:
				_ease()
				_still_time = 0.0
			if _still_time >= SETTLE_HOLD:
				freeze()
		else:
			_still_time = 0.0


## Capture the final simulated bone poses onto the Skeleton3D and free the physics simulator.
func freeze() -> void:
	if _frozen:
		return
	_frozen = true
	_simulating = false
	_active.erase(self)
	set_physics_process(false)
	if is_instance_valid(_skeleton) and is_instance_valid(_sim):
		# Capture world transforms of only the simulated bones (parent-before-child) so
		# unsimulated children (spine_03, hands, feet, fingers) inherit naturally from them.
		var sim_indices: PackedInt32Array = []
		var sim_world: Array[Transform3D] = []
		var pelvis_world := _skeleton.global_position
		for spec in BONE_SPECS:
			var bname: String = spec["name"]
			if _bones.has(bname) and is_instance_valid(_bones[bname]):
				var idx := _skeleton.find_bone(bname)
				if idx >= 0:
					var pb: PhysicalBone3D = _bones[bname]
					var w := pb.global_transform * pb.body_offset.affine_inverse()
					sim_indices.append(idx)
					sim_world.append(w)
					if bname == "pelvis":
						pelvis_world = w.origin
		_sim.physical_bones_stop_simulation()
		_sim.queue_free()
		_sim = null
		_bones.clear()
		# Shift the dead zombie root onto the ground beneath the resting pelvis so
		# frustum culling, blood stains and corpse throw distance match the settled body.
		if is_instance_valid(_owner_root):
			var target_pos := _owner_root.global_position + (pelvis_world - _owner_root.global_position).slide(_up)
			var space := _skeleton.get_world_3d().direct_space_state if _skeleton.get_world_3d() else null
			if space != null:
				var ray := PhysicsRayQueryParameters3D.create(pelvis_world + _up * 0.6, pelvis_world - _up * 3.0, 1)
				var hit := space.intersect_ray(ray)
				if not hit.is_empty():
					target_pos = hit["position"]
			_owner_root.global_position = target_pos
		var new_skel_inv := _skeleton.global_transform.affine_inverse()
		for j in sim_indices.size():
			_skeleton.set_bone_global_pose(sim_indices[j], new_skel_inv * sim_world[j])
		if _head_gone:
			var head_idx := _skeleton.find_bone("Head")
			if head_idx >= 0:
				_skeleton.set_bone_pose_scale(head_idx, Vector3.ONE * 0.001)
	elif is_instance_valid(_sim):
		_sim.physical_bones_stop_simulation()
		_sim.queue_free()
		_sim = null
		_bones.clear()


func _exit_tree() -> void:
	_simulating = false
	_active.erase(self)
