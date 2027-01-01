extends Node

## The body of a zombie from the killing hit until it lies still. Nothing here is an animation: eleven
## weights hang together in human joints and fall, and what is drawn follows them.
##
## Joints are measured from the resting body, never from the pose it died in, so a knee that was bent
## can straighten and an arm that reached out drops. For a moment the muscles still hold that last
## pose. Then they give out, each at its own pace, by where it was hit: a headshot cuts them all at
## once, a leg shot only that leg, and anything else leaves it to sag at the knees and go over.
## Each player's own game works this out for itself.
##
## One that is knocked down alive falls the same way, only that its muscles never let go: it throws
## its arms out, and then it writhes until zombie_human.gd takes it back and gets it up.

const BlastWave := preload("res://scripts/blast_wave.gd")
const Melee := preload("res://scripts/melee.gd")

const MAX_ACTIVE := 20  # Beyond this the one that has all but come to rest stops early.
const MIN_SIM_TIME := 0.6
const SETTLE_HOLD := 0.30
const EASES_AFTER := 0.9  # By now it is down, and the hips ease open: no leg stays up in the air.
const EASED_HIP := 60.0
const TIRES_AFTER := 1.5  # From here on what still rocks or rolls is brought to rest, gently.
const MAX_SIM_TIME := 3.5
const SETTLE_LINEAR := 0.16
const SETTLE_ANGULAR := 0.55
const LINEAR_DAMP := 0.05
const ANGULAR_DAMP := 0.4
const TIRED_DAMP := Vector2(2.5, 5.0)  # Straight on, and turning.
## No part ever goes faster than this, whatever it met.
const MOST_SPEED := 17.0
const MOST_RISE := 7.5
const MOST_SPIN := 14.0
const BLAST_THROW := 11.5
## Everything here falls faster than on earth. A thrown body keeps the ordinary pull.
const FALL_PULL := 1.35
const FRICTION := 0.85
const HEELS := 0.45
const EASE_HANDS := 0.35  # Seconds in which hands and feet go slack.
## How far off the middle of a part a shot can push it round, and how much of the shot does.
const LEVER := 0.10
const LEVER_SHARE := 0.45

## Of the strength they have on their feet, what the living keep while they fall and lie there.
const LIVES_ON := {Group.TORSO: 0.16, Group.NECK: 0.9, Group.ARMS: 0.50, Group.LEGS: 0.17}
const BRACES_FOR := 0.55  # Seconds with its hands out, and the time between two of its moves after that.
const WRITHES := Vector2(0.09, 0.30)
## A body that only shows what another game says is drawn back to where that one has it.
const TETHER := 0.45
const TETHER_PULL := 3.2
const WORLD_MOVED := 5.0  # Metres in one step that nobody tumbles.

## The layer on which bodies lie on each other. Nothing else is on it, and no shot, view or foot asks for it.
const BODIES := 1 << 12
const PILES_ON: Array[String] = ["pelvis", "spine_02"]  # What holds others up,
const PILES_UP: Array[String] = ["pelvis", "spine_02", "Head", "thigh_l", "thigh_r"]  # and what comes to rest on it.

const DROPS := 1.6  # Metres a second a trunk comes down at before anyone hears it land.
const TRUNK: Array[String] = ["pelvis", "spine_02"]

enum Group { TORSO, NECK, ARMS, LEGS }

# Parents come before children. `at` is the bone that the joint turns on, which for the chest and the
# head is the one below: the drawn bend is shared between the two, as in a spine.
# `x` is the axis of the joint that a hinge turns on or a limb twists about and `y` the next one, both
# in the resting body, where +X is its left, +Y up and +Z ahead. `mid` turns the parent's side of it,
# so that the limits, in degrees for each axis, lie evenly about the middle of what the joint can do.
# `hold` is how hard the muscles hold in Nm per radian, `rub` what always slows the joint, and `lax`
# how faintly it is drawn to the middle once they are gone: a slack leg slides out from under a body.
const PARTS: Array[Dictionary] = [
	{"name": "pelvis", "mass": 18.0},
	{"name": "spine_02", "at": "spine_01", "on": "pelvis", "mass": 26.0, "group": Group.TORSO, "hold": 900.0, "rub": 9.0,
		"x": Vector3.UP, "y": Vector3.RIGHT, "mid": Vector3(14, 0, 0), "limits": [-26.0, 26.0, -44.0, 44.0, -26.0, 26.0]},
	{"name": "Head", "at": "neck_01", "on": "spine_02", "mass": 5.0, "group": Group.NECK, "hold": 70.0, "rub": 1.6,
		"x": Vector3.UP, "y": Vector3.RIGHT, "mid": Vector3.ZERO, "limits": [-60.0, 60.0, -52.0, 52.0, -52.0, 52.0]},
	{"name": "upperarm_l", "on": "spine_02", "mass": 2.6, "group": Group.ARMS, "hold": 90.0, "rub": 1.6,
		"x": Vector3.RIGHT, "y": Vector3.UP, "mid": Vector3(0, -30, -34), "limits": [-70.0, 70.0, -76.0, 76.0, -80.0, 80.0]},
	{"name": "lowerarm_l", "on": "upperarm_l", "mass": 2.0, "group": Group.ARMS, "hold": 40.0, "rub": 0.6,
		"x": Vector3.DOWN, "y": Vector3.RIGHT, "mid": Vector3.ZERO, "limits": [-2.0, 142.0, -60.0, 60.0, -6.0, 6.0]},
	{"name": "upperarm_r", "on": "spine_02", "mass": 2.6, "group": Group.ARMS, "hold": 90.0, "rub": 1.6,
		"x": Vector3.LEFT, "y": Vector3.UP, "mid": Vector3(0, 30, 34), "limits": [-70.0, 70.0, -76.0, 76.0, -80.0, 80.0]},
	{"name": "lowerarm_r", "on": "upperarm_r", "mass": 2.0, "group": Group.ARMS, "hold": 40.0, "rub": 0.6,
		"x": Vector3.UP, "y": Vector3.LEFT, "mid": Vector3.ZERO, "limits": [-2.0, 142.0, -60.0, 60.0, -6.0, 6.0]},
	{"name": "thigh_l", "on": "pelvis", "mass": 9.0, "group": Group.LEGS, "hold": 650.0, "rub": 3.5, "lax": 5.0,
		"x": Vector3.DOWN, "y": Vector3.RIGHT, "mid": Vector3(-45, 0, 8), "limits": [-28.0, 28.0, -60.0, 60.0, -24.0, 24.0]},
	{"name": "calf_l", "on": "thigh_l", "mass": 5.0, "group": Group.LEGS, "hold": 420.0, "rub": 1.8, "lax": 16.0,
		"x": Vector3.RIGHT, "y": Vector3.DOWN, "mid": Vector3.ZERO, "limits": [-1.0, 128.0, -8.0, 8.0, -4.0, 4.0]},
	{"name": "thigh_r", "on": "pelvis", "mass": 9.0, "group": Group.LEGS, "hold": 650.0, "rub": 3.5, "lax": 5.0,
		"x": Vector3.DOWN, "y": Vector3.RIGHT, "mid": Vector3(-45, 0, -8), "limits": [-28.0, 28.0, -60.0, 60.0, -24.0, 24.0]},
	{"name": "calf_r", "on": "thigh_r", "mass": 5.0, "group": Group.LEGS, "hold": 420.0, "rub": 1.8, "lax": 16.0,
		"x": Vector3.RIGHT, "y": Vector3.DOWN, "mid": Vector3.ZERO, "limits": [-1.0, 128.0, -8.0, 8.0, -4.0, 4.0]},
]
# These hang on, and go slack.
const SLACK: Array[String] = ["foot_l", "foot_r", "ball_l", "ball_r", "hand_l", "hand_r"]

# What a killing round of each class does: how fast it sends the chest off, how far up, and how much
# of its own speed a body that runs into it keeps.
const ROUNDS := {
	"light": [1.7, 0.0, 0.90], "rifle": [2.5, 0.05, 0.75], "marksman": [4.2, 0.5, 0.35], "shotgun": [5.4, 0.9, 0.15],
}

static var _active: Array = []
static var _shapes := {}  # The build of a body -> the shapes of its parts, shared by all who have it.


## One weight. It answers like a body of its own.
class Part:
	var rid: RID
	var joint: RID
	var bone := -1
	var on: Part
	var mass := 1.0
	var spec: Dictionary
	var hold := 0.0
	var limp := 0.0  # The share of its strength that is left.
	var slack := Quaternion.IDENTITY  # How it hangs on its parent once that is none.
	var state: PhysicsDirectBodyState3D
	var was: Transform3D
	var now: Transform3D
	var turn := Quaternion.IDENTITY  # As it is drawn, in the space of the skeleton.
	## From the parent part to the drawn bone this one's bone hangs on.
	var chain := Quaternion.IDENTITY
	var bend := -1  # The bone that shares its turn.
	var bend_rest := Quaternion.IDENTITY
	var rest_back := Quaternion.IDENTITY
	var bend_off := Quaternion.IDENTITY  # What its share was off by at death. That eases out.

	var linear_velocity: Vector3:
		get:
			return state.linear_velocity if state else Vector3.ZERO
	var angular_velocity: Vector3:
		get:
			return state.angular_velocity if state else Vector3.ZERO
	var global_position: Vector3:
		get:
			return state.transform * state.center_of_mass_local if state else now.origin


var _skeleton: Skeleton3D
var _owner_root: Node3D
var _bones: Dictionary[String, Part] = {}
var _parts: Array[Part] = []
var _simulating := false
var _eased := false
var _head_gone := false
var _up := Vector3.UP
var _sim_time := 0.0
var _until := MAX_SIM_TIME
var _tires := TIRES_AFTER
var _tired := false
var _still_time := 0.0
var _pace := 0.0  # Of what moves most, trunk and head.
var trunk_pace := 0.0  # Of its hips alone.
var _drop := 0.0  # The fastest the trunk came down since it last met something.
var _heavy := false
var _low := false  # On the ground already.
var _thrown := false
var _tone: Array[Vector2] = []  # By Group: seconds the muscles hold, and in which they give out.
var _hurt := ""  # The leg that was shot, "l" or "r". It gives way at once.
var _toned := true
var _stood := Vector3.ZERO  # Where the skeleton is. It only moves when the whole world does.
var _slack: Array[Array] = []  # [bone, turn at death, turn at rest]
var _slack_done := false
var _alive := false
var _lump: StaticBody3D  # What is left for others to lie on, once it has come to rest.
var _limp := false  # Alive, and it does not show.
var _moves_in := 0.0  # Until it tries something else.
## Where the one that runs it says it lies, or INF.
var tether := Vector3.INF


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
		# Never one in the middle of its fall while another hardly moves.
		var calmest: Node = _active[0]
		for other: Node in _active:
			if other.unrest() < calmest.unrest():
				calmest = other
		calmest.freeze()
	var ragdoll: Node = (load("res://scripts/zombie_ragdoll.gd") as GDScript).new()
	ragdoll.name = "ZombieRagdoll"
	skeleton.add_child(ragdoll)
	if not ragdoll._setup(skeleton, params):
		ragdoll.queue_free()
		return null
	_active.append(ragdoll)
	return ragdoll


func is_simulating() -> bool:
	return _simulating


func is_settled() -> bool:
	return not _simulating or (_sim_time >= MIN_SIM_TIME and _still_time >= 0.10)


## How far it is from lying still. One that has only just died is the furthest.
func unrest() -> float:
	return (50.0 if _alive else 0.0) + _pace + maxf(1.2 - _sim_time, 0.0) * 5.0


func pelvis_world_position() -> Vector3:
	if _simulating:
		return _parts[0].now.origin
	if is_instance_valid(_skeleton):
		return _skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone("pelvis")).origin
	return Vector3.ZERO


func _setup(skeleton: Skeleton3D, params: Dictionary) -> bool:
	_skeleton = skeleton
	process_priority = 81  # After the zombie has posed itself.
	_owner_root = params.get("owner_root", null) as Node3D
	_head_gone = bool(params.get("head_gone", false))
	var up: Vector3 = params.get("up", Vector3.UP)
	_up = up.normalized() if up.length_squared() > 0.01 else Vector3.UP
	_low = bool(params.get("low", false))
	_heavy = bool(params.get("heavy", false))
	_thrown = (params.get("launch", Vector3.ZERO) as Vector3).length_squared() > 0.01
	_stood = _skeleton.global_position
	for spec in PARTS:
		if _skeleton.find_bone(spec["name"]) < 0:
			return false
	var space := _skeleton.get_world_3d().space
	var shapes := _shapes_of(_skeleton)
	var place := _skeleton.global_transform.orthonormalized()
	for spec in PARTS:
		# A head that was shot off neither weighs anything nor props the neck up.
		if not (_head_gone and spec["name"] == "Head" or spec["name"] in _missing(int(params.get("lost", 0)))):
			_add_part(spec, space, shapes, place)
	for title in SLACK:
		var bone := _skeleton.find_bone(title)
		if bone >= 0:
			_slack.append([bone, _skeleton.get_bone_pose_rotation(bone), _skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()])
	_simulating = true
	_alive = bool(params.get("alive", false))
	if _alive:
		_throw_down(params)
	else:
		_strike(params)
	return true


func is_alive() -> bool:
	return _alive


# Off its feet, but not dead. Whatever sent it off takes the chest more than the hips, and the feet stay.
func _throw_down(params: Dictionary) -> void:
	_toned = false
	_limp = bool(params.get("limp", false))
	var going: Vector3 = (params.get("going", Vector3.ZERO) as Vector3).limit_length(8.0)
	var sweep: Vector3 = params.get("sweep", Vector3.ZERO)
	_thrown = false
	for title in _bones:
		var share := 1.0
		match title:
			"Head", "spine_02": share = 1.12
			"pelvis": share = 0.92
			"thigh_l", "thigh_r": share = 0.6
			"calf_l", "calf_r": share = 0.15
		_kick(title, going * share)
	for side: String in ["l", "r"]:
		if String(params.get("hurt", "")) in [side, "both"]:
			_kick("thigh_" + side, sweep)
			_kick("calf_" + side, sweep * 1.3)
	if going.length() < 2.0:
		_unlock_knees(1.0)
	var at: Vector3 = params.get("hit_at", Vector3.ZERO)
	_push_round(at, going.limit_length(3.0))
	for part in _parts:
		if part.on:
			_hold_at(part, LIVES_ON[part.spec["group"]] * (0.12 if _limp else 1.0))
	if not _limp:
		_brace()
	_moves_in = BRACES_FOR * randf_range(0.8, 1.2)


func _hold_at(part: Part, share: float) -> void:
	part.limp = share
	for axis in 3:
		PhysicsServer3D.generic_6dof_joint_set_param(part.joint, axis, PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_STIFFNESS, maxf(part.hold * share, 0.5))


# Swing this part so that the bone points that way, in the space of the resting body: +X is its left,
# +Y up and +Z ahead, all as seen from the part that it hangs on.
func _reach_for(title: String, along: Vector3) -> void:
	if not _bones.has(title) or _bones[title].on == null:
		return
	var part := _bones[title]
	var above := _skeleton.get_bone_global_rest(part.on.bone).basis.get_rotation_quaternion()
	var rest := _skeleton.get_bone_global_rest(part.bone).basis.get_rotation_quaternion()
	var turned := Quaternion((rest * Vector3.UP).normalized(), along.normalized()) * rest
	PhysicsServer3D.generic_6dof_joint_set_angular_target_rotation(part.joint, (above.inverse() * turned).normalized())


# A shin or a forearm, by how far it is folded.
func _fold(title: String, angle: float) -> void:
	if not _bones.has(title):
		return
	var part := _bones[title]
	var above := _skeleton.get_bone_global_rest(part.on.bone).basis.get_rotation_quaternion()
	var rest := _skeleton.get_bone_global_rest(part.bone).basis.get_rotation_quaternion()
	PhysicsServer3D.generic_6dof_joint_set_angular_target_rotation(part.joint, (above.inverse() * Quaternion((part.spec["x"] as Vector3), angle) * rest).normalized())


# The hands go out to where the ground comes from, the way anyone's do.
func _brace() -> void:
	for side: float in [1.0, -1.0]:
		var tag := "_l" if side > 0.0 else "_r"
		_reach_for("upperarm" + tag, Vector3(side * randf_range(0.45, 0.9), randf_range(-0.3, 0.3), randf_range(0.5, 1.0)))
		_fold("lowerarm" + tag, randf_range(0.35, 0.8))
		_reach_for("thigh" + tag, Vector3(side * 0.16, -1.0, randf_range(0.1, 0.5)))
		_fold("calf" + tag, randf_range(0.2, 0.8))


# One limb at a time, and never for long.
func _writhe() -> void:
	var side := 1.0 if randf() < 0.5 else -1.0
	var tag := "_l" if side > 0.0 else "_r"
	match randi() % 5:
		0, 1:
			_reach_for("upperarm" + tag, Vector3(side * randf_range(0.3, 1.0), randf_range(-0.9, 0.5), randf_range(-0.4, 0.55)))
			_fold("lowerarm" + tag, randf_range(0.1, 1.7))
		2, 3:
			_reach_for("thigh" + tag, Vector3(side * randf_range(0.05, 0.35), -1.0, randf_range(-0.1, 1.1)))
			_fold("calf" + tag, randf_range(0.1, 1.5))
		4:
			_reach_for("Head", Vector3(randf_range(-0.5, 0.5), 1.0, randf_range(-0.2, 0.5)))


func _live(delta: float) -> void:
	_moves_in -= delta
	if _moves_in <= 0.0 and not _limp:
		_moves_in = randf_range(WRITHES.x, WRITHES.y)
		_writhe()
	if not tether.is_finite():
		return
	var gap := (tether - _parts[0].now.origin).slide(_up)
	if gap.length() > TETHER:
		var along := (gap - gap.normalized() * TETHER) * TETHER_PULL * delta * 4.0
		for part in _parts:
			part.state.linear_velocity += along


## A living one that lies there, or is on its way down, was hit again.
func jerk(at: Vector3, speed: Vector3) -> void:
	if not _simulating or at == Vector3.ZERO:
		return
	var met := _parts[0]
	for part in _parts:
		if part.global_position.distance_squared_to(at) < met.global_position.distance_squared_to(at):
			met = part
	PhysicsServer3D.body_apply_impulse(met.rid, speed * minf(met.mass, 9.0), at - met.state.transform.origin)


## It was alive until now. Same body, same fall, and from here on nobody holds it up.
func let_die(params: Dictionary) -> void:
	_alive = false
	_low = true
	_still_time = 0.0
	_until = _sim_time + MAX_SIM_TIME
	_tires = _sim_time + TIRES_AFTER
	_thrown = (params.get("launch", Vector3.ZERO) as Vector3).length_squared() > 0.01
	_strike(params)
	_toned = false
	for part in _parts:
		if part.on:
			_tense(part, 0.0)


# A forearm or a shin that came off weighs nothing and props nothing up.
static func _missing(lost: int) -> Array[String]:
	var gone: Array[String] = []
	for limb in 4:
		if (lost >> limb * 2) & 3 >= 2:
			gone.append(["lowerarm_l", "lowerarm_r", "calf_l", "calf_r"][limb])
	return gone


func _add_part(spec: Dictionary, space: RID, shapes: Dictionary, place: Transform3D) -> void:
	var server := PhysicsServer3D
	var part := Part.new()
	part.spec = spec
	part.bone = _skeleton.find_bone(spec["name"])
	part.mass = float(spec["mass"]) * (1.45 if _heavy else 1.0)
	part.hold = float(spec.get("hold", 0.0)) * (1.6 if _heavy else 1.0)
	part.now = place * _skeleton.get_bone_global_pose(part.bone).orthonormalized()
	part.was = part.now
	part.rid = server.body_create()
	server.body_set_mode(part.rid, PhysicsServer3D.BODY_MODE_RIGID)
	for row: Array in shapes[spec["name"]]:
		server.body_add_shape(part.rid, (row[0] as Shape3D).get_rid(), row[1])
	server.body_set_state(part.rid, PhysicsServer3D.BODY_STATE_TRANSFORM, part.now)
	server.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_MASS, part.mass)
	server.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_FRICTION, HEELS if (spec["name"] as String).begins_with("calf") else FRICTION)
	server.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_BOUNCE, 0.0)
	server.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_GRAVITY_SCALE, 1.0 if _thrown else FALL_PULL)
	server.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP, LINEAR_DAMP)
	server.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_ANGULAR_DAMP, ANGULAR_DAMP)
	# It meets the world and other bodies that lie there: players, zombies and bullets pass through.
	server.body_set_collision_layer(part.rid, BODIES if spec["name"] in PILES_ON else 0)
	server.body_set_collision_mask(part.rid, 1 | (BODIES if spec["name"] in PILES_UP else 0))
	server.body_set_space(part.rid, space)
	part.state = server.body_get_direct_state(part.rid)
	_bones[spec["name"]] = part
	_parts.append(part)
	if not spec.has("on"):
		return
	part.on = _bones[spec["on"]]
	var pivot := part.bone
	if spec.has("at"):
		pivot = _skeleton.find_bone(spec["at"])
		part.bend = pivot
	var above := _skeleton.get_bone_parent(pivot)
	var turns_on := place * _skeleton.get_bone_global_pose(pivot).orthonormalized().origin
	part.chain = (part.on.now.basis.inverse() * place.basis * _skeleton.get_bone_global_pose(above).basis.orthonormalized()).get_rotation_quaternion()
	if part.bend >= 0:
		part.bend_rest = _skeleton.get_bone_rest(part.bend).basis.get_rotation_quaternion()
		part.rest_back = _skeleton.get_bone_rest(part.bone).basis.get_rotation_quaternion().inverse()
		var whole := _skeleton.get_bone_pose_rotation(part.bend) * _skeleton.get_bone_pose_rotation(part.bone)
		part.bend_off = _half_bend(part, whole).inverse() * _skeleton.get_bone_pose_rotation(part.bend)
	_add_joint(part, turns_on)
	if spec["name"] in ["thigh_l", "thigh_r"]:
		# Never in the way of its own chest, however it is folded.
		server.body_add_collision_exception(part.rid, _bones["spine_02"].rid)
	elif spec["name"] == "Head":
		server.body_add_collision_exception(part.rid, _bones["pelvis"].rid)



func _add_joint(part: Part, turns_on: Vector3) -> void:
	var server := PhysicsServer3D
	var spec := part.spec
	var axes := Basis(spec["x"], spec["y"], (spec["x"] as Vector3).cross(spec["y"]))
	var degrees: Vector3 = spec["mid"]
	var middle := Basis.from_euler(degrees * (PI / 180.0))
	# Both sides of the joint as they are in the resting body, carried over to how it is now.
	var upper := part.on.now.basis * _skeleton.get_bone_global_rest(part.on.bone).basis.orthonormalized().inverse() * middle * axes
	var lower := part.now.basis * _skeleton.get_bone_global_rest(part.bone).basis.orthonormalized().inverse() * axes
	part.joint = server.joint_create()
	server.joint_make_generic_6dof(part.joint, part.on.rid, part.on.now.affine_inverse() * Transform3D(upper, turns_on),
			part.rid, part.now.affine_inverse() * Transform3D(lower, turns_on))
	server.joint_disable_collisions_between_bodies(part.joint, true)
	var bent := (upper.inverse() * lower).get_rotation_quaternion()
	part.slack = ((part.on.now.basis.inverse() * upper) * (part.now.basis.inverse() * lower).inverse()).get_rotation_quaternion()
	var parts := Vector3(bent.x, bent.y, bent.z)
	var limits: Array = spec["limits"]
	for axis in 3:
		# A joint that is past its limit already keeps that much room, or it would snap back.
		var at := wrapf(2.0 * atan2(parts[axis], bent.w), -PI, PI)
		var least := minf(deg_to_rad(limits[axis * 2]), at - 0.02)
		var most := maxf(deg_to_rad(limits[axis * 2 + 1]), at + 0.02)
		for limit: int in [PhysicsServer3D.G6DOF_JOINT_LINEAR_LOWER_LIMIT, PhysicsServer3D.G6DOF_JOINT_LINEAR_UPPER_LIMIT]:
			server.generic_6dof_joint_set_param(part.joint, axis, limit, 0.0)
		server.generic_6dof_joint_set_flag(part.joint, axis, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_LINEAR_LIMIT, true)
		server.generic_6dof_joint_set_flag(part.joint, axis, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_LIMIT, true)
		# The engine counts these the other way round.
		server.generic_6dof_joint_set_param(part.joint, axis, PhysicsServer3D.G6DOF_JOINT_ANGULAR_LOWER_LIMIT, -most)
		server.generic_6dof_joint_set_param(part.joint, axis, PhysicsServer3D.G6DOF_JOINT_ANGULAR_UPPER_LIMIT, -least)
		server.generic_6dof_joint_set_param(part.joint, axis, PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_DAMPING, float(spec["rub"]) * (1.5 if _heavy else 1.0))
		server.generic_6dof_joint_set_flag(part.joint, axis, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_SPRING, true)
	server.generic_6dof_joint_set_angular_target_rotation(part.joint, (part.on.now.basis.inverse() * part.now.basis).get_rotation_quaternion())
	_tense(part, 1.0)


func _tense(part: Part, share: float) -> void:
	part.limp = share
	var strength := maxf(part.hold * share, 0.5)
	if share <= 0.0:
		strength = maxf(float(part.spec.get("lax", 0.0)) * randf_range(0.2, 0.9), 0.5)  # No two legs alike.
		PhysicsServer3D.generic_6dof_joint_set_angular_target_rotation(part.joint, part.slack)
	for axis in 3:
		PhysicsServer3D.generic_6dof_joint_set_param(part.joint, axis, PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_STIFFNESS, strength)


# What each part is made of, in the space of its bone.
static func _shapes_of(skeleton: Skeleton3D) -> Dictionary:
	var rest := func(bone: String) -> Transform3D: return skeleton.get_bone_global_rest(skeleton.find_bone(bone)).orthonormalized()
	var at := func(bone: String) -> Vector3: return (rest.call(bone) as Transform3D).origin
	var head: Vector3 = at.call("Head")
	var hand: Vector3 = at.call("hand_l")
	var hip: Vector3 = at.call("thigh_l")
	var build := (Vector3(hand.x, head.y, hip.x) * 1000.0).round()
	if _shapes.has(build):
		return _shapes[build]
	var made := {}
	var put := func(bone: String, from: Vector3, to: Vector3, radius: float) -> void:
		var shape: Shape3D
		var length := from.distance_to(to)
		if length < 0.02:
			shape = SphereShape3D.new()
			(shape as SphereShape3D).radius = radius
		else:
			shape = CapsuleShape3D.new()
			(shape as CapsuleShape3D).radius = radius
			(shape as CapsuleShape3D).height = length + radius * 2.0
		var turn := Basis(Quaternion(Vector3.UP, (to - from).normalized())) if length >= 0.02 else Basis.IDENTITY
		if not made.has(bone):
			made[bone] = []
		made[bone].append([shape, (rest.call(bone) as Transform3D).affine_inverse() * Transform3D(turn, (from + to) * 0.5)])
	var wide := hip.x / 0.11
	var pelvis: Vector3 = at.call("pelvis")
	put.call("pelvis", pelvis + Vector3(-0.075 * wide, 0.02, 0.02), pelvis + Vector3(0.075 * wide, 0.02, 0.02), 0.105 * wide)
	var chest: Vector3 = at.call("spine_03")
	put.call("spine_02", chest + Vector3(-0.075 * wide, 0.05, 0.0), chest + Vector3(0.075 * wide, 0.05, 0.0), 0.115 * wide)
	put.call("spine_02", chest + Vector3(0, -0.10, 0.01), chest + Vector3(0, -0.10, 0.01), 0.105 * wide)
	put.call("Head", head + Vector3(0, 0.09, 0.015), head + Vector3(0, 0.09, 0.015), 0.10)
	for tag: String in ["_l", "_r"]:
		var side := 1.0 if tag == "_l" else -1.0
		var shoulder: Vector3 = at.call("upperarm" + tag)
		var elbow: Vector3 = at.call("lowerarm" + tag)
		var wrist: Vector3 = at.call("hand" + tag)
		put.call("upperarm" + tag, shoulder, elbow, 0.045)
		put.call("lowerarm" + tag, elbow, wrist + Vector3(side * 0.09, 0, 0), 0.034)
		var top: Vector3 = at.call("thigh" + tag)
		var knee: Vector3 = at.call("calf" + tag)
		var ankle: Vector3 = at.call("foot" + tag)
		var toe: Vector3 = at.call("ball" + tag)
		put.call("thigh" + tag, top + Vector3(0, -0.04, 0), knee, 0.066 * wide)
		put.call("calf" + tag, knee, ankle + Vector3(0, 0.03, 0), 0.045)
		# The heel, and the ball of the foot.
		put.call("calf" + tag, Vector3(ankle.x, 0.042, ankle.z - 0.01), Vector3(ankle.x, 0.042, ankle.z - 0.01), 0.042)
		put.call("calf" + tag, Vector3(toe.x, 0.032, toe.z), Vector3(toe.x, 0.032, toe.z), 0.032)
	_shapes[build] = made
	return made


# The killing blow. Zone values match Zombie.Zone: BODY=0, HEAD=1, LEGS=2, MELEE=3, BLAST=4
func _strike(params: Dictionary) -> void:
	var zone := int(params.get("zone", 0))
	if bool(params.get("resting", false)):
		_give_out(0.0, 0.0, 0.0, 0.0)
		return  # It already lies there. Whoever woke it gives the shove.
	var away: Vector3 = params.get("away", Vector3.ZERO)
	if away.length_squared() < 0.001:
		away = -_skeleton.global_basis.z
	away = away.slide(_up)
	away = away.normalized() if away.length_squared() > 0.001 else Vector3.FORWARD
	var size := 0.55 if _heavy else 1.0
	if _thrown:
		_give_out(0.12, 0.05, 0.12, 0.10)
		_launch((params["launch"] as Vector3) * (0.62 if _heavy else 1.0), String(params.get("launch_by", "")) == "vehicle")
		return
	var hard := bool(params.get("hard", false))
	var at: Vector3 = params.get("hit_at", Vector3.ZERO)
	# A shot from a roof drives it down, and one from below lifts it a little.
	var dive := clampf(float(params.get("dive", 0.0)), -0.7, 0.3)
	var keeps := 0.85
	match zone:
		4:
			_give_out(0.12, 0.05, 0.12, 0.10)
			var throw := (away * 7.0 + _up * 4.4) * size
			for title in _bones:
				_kick(title, throw * randf_range(0.85, 1.12))
		1:
			# Everything goes dark at once. The skull snaps back and the rest drops where it stood.
			_give_out(0.0, 0.0, 0.0, 0.0)
			var snap := (5.2 if hard else 4.2) * size
			_kick("Head", away * snap + _up * (0.5 + dive * 2.0) * size)
			_kick("spine_02", away * snap * 0.32 + _up * dive * size)
			_kick("pelvis", away * snap * 0.10)
			_unlock_knees(0.9)
		2:
			# That leg is gone from under it. The other still stands for a moment, so it goes down
			# over the side that was hit.
			_hurt = "l" if _bone_dist("calf_l", at) + _bone_dist("thigh_l", at) <= _bone_dist("calf_r", at) + _bone_dist("thigh_r", at) else "r"
			_give_out(0.55, 0.40, 0.45, 0.50)
			var sweep := 3.4 * size
			_kick("calf_" + _hurt, away * sweep * 1.2)
			_kick("thigh_" + _hurt, away * sweep)
			_kick("pelvis", away * sweep * 0.30)
			_kick("spine_02", away * sweep * 0.35)
			_unlock_knees(0.7)
		3:
			# Along the swing. One from overhead beats it into the ground, and a boot takes the
			# middle and leaves the head behind.
			_give_out(0.30, 0.10, 0.25, 0.22)
			keeps = 0.25
			var knock := float(params.get("melee_knock", 0.0))
			var shove := clampf(3.2 + knock * 0.6, 3.4, 7.2) * size
			var lift := (0.7 if hard or knock >= 4.0 else 0.25) * size
			var how := int(params.get("struck_how", Melee.How.SWING))
			var kicked := how == Melee.How.KICK
			if how == Melee.How.SMASH or how == Melee.How.SLAM:
				lift = -3.2 * size
				shove *= 0.6
				_unlock_knees(1.6)
			_kick("spine_02", away * shove * (0.95 if kicked else 1.15) + _up * lift)
			_kick("Head", away * shove * (0.45 if kicked else 1.0) + _up * lift)
			_kick("pelvis", away * shove * (1.25 if kicked else 0.75) + _up * lift * 0.4)
			for title: String in ["thigh_l", "thigh_r", "upperarm_l", "upperarm_r"]:
				_kick(title, away * shove * 0.45)
			_push_round(at, away * shove)
		_:
			var row: Array = ROUNDS.get(String(params.get("weapon_class", "rifle")), ROUNDS["rifle"])
			var push := float(row[0]) * (1.25 if hard else 1.0) * size
			var lift := (float(row[1]) + dive * float(row[0]) * 0.6) * size
			keeps = row[2]
			# No two go down alike: the knees may fold first, or the whole of it at once, or it
			# stands a moment too long and goes over like a tree.
			var way := randf()
			if push > 3.0:
				_give_out(0.30, 0.10, 0.20, 0.18)
			elif way < 0.45 or _heavy:
				_give_out(0.70, 0.45, 0.40, 0.16)
				_unlock_knees(1.1)
			elif way < 0.75:
				_give_out(0.28, 0.15, 0.22, 0.20)
				_unlock_knees(0.8)
			else:
				_give_out(0.55, 0.30, 0.45, 0.42)
			_kick("spine_02", away * push * 1.25 + _up * lift)
			_kick("pelvis", away * push * 0.70 + _up * lift * 0.5)
			# The head and the arms are dragged along after the chest.
			_kick("Head", away * push * 0.45 + _up * lift * 0.4)
			for title: String in ["upperarm_l", "upperarm_r", "thigh_l", "thigh_r"]:
				_kick(title, away * push * 0.40)
			_push_round(at, away * push)
	# It was going somewhere, and still is.
	var going := (params.get("pre_velocity", Vector3.ZERO) as Vector3).limit_length(7.5)
	var into := minf(going.dot(away), 0.0)
	going -= away * into * (1.0 - keeps)
	if going.length() > 0.05:
		for title in _bones:
			# The feet catch, and the rest goes on over them.
			_kick(title, going * (0.45 if title.begins_with("calf") else (0.8 if title.begins_with("thigh") else 1.0)))


# How long the back, the neck, the arms and the legs go on holding, more or less.
func _give_out(torso: float, neck: float, arms: float, legs: float) -> void:
	_tone = []
	for seconds: float in [torso, neck, arms, legs]:
		var whole := seconds * randf_range(0.8, 1.25) * (1.25 if _heavy else 1.0)
		_tone.append(Vector2(whole * 0.3, whole * 0.7))


# The knees give way: thighs forwards, shins back. Never quite both at once.
func _unlock_knees(speed: float) -> void:
	if _low:
		return
	# The skeleton faces +Z.
	var ahead := _skeleton.global_basis.z.slide(_up).normalized()
	for side: String in ["l", "r"]:
		var share := speed * randf_range(0.5, 1.2)
		_kick("thigh_" + side, ahead * share)
		_kick("calf_" + side, ahead * share * 0.4)


# A shot off to one side of the part it met turns that part, and the body after it.
func _push_round(at: Vector3, speed: Vector3) -> void:
	if at == Vector3.ZERO:
		return
	var met: Part = null
	var gap := 0.6
	for title in _bones:
		var far := _bone_dist(title, at)
		if far < gap:
			gap = far
			met = _bones[title]
	if met:
		PhysicsServer3D.body_apply_impulse(met.rid, speed * minf(met.mass, 12.0) * LEVER_SHARE, met.global_position + (at - met.global_position).limit_length(LEVER) - met.state.transform.origin)


## The whole body goes at once. A bumper takes the legs from under it, so the head comes down on
## the hood; a blast from the ground turns it over the other way.
func _launch(speed: Vector3, scooped: bool) -> void:
	var flat := speed.slide(_up)
	var side := _up.cross(flat).normalized() if flat.length() > 0.1 else Vector3.RIGHT
	var spin := side * clampf(flat.length() * 0.22, 0.6, 3.2) * (-1.0 if scooped else 1.0) + _up * randf_range(-0.9, 0.9)
	var middle := pelvis_world_position()
	for title in _bones:
		var loose := 1.0 if title in ["pelvis", "spine_02", "Head"] else randf_range(0.85, 1.12)
		_kick(title, (speed * loose + spin.cross(_bones[title].global_position - middle)).limit_length(MOST_SPEED))


## A blast nearby, while it is still moving. `power` is 1 in the open and less behind a wall.
func shock(at: Vector3, radius: float, power: float) -> void:
	if not _simulating:
		return
	_thrown = true
	_still_time = 0.0
	_until = _sim_time + MAX_SIM_TIME
	_tires = _sim_time + TIRES_AFTER
	_tired = false
	for title in _bones:
		var part := _bones[title]
		PhysicsServer3D.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_GRAVITY_SCALE, 1.0)
		_damp(part, LINEAR_DAMP, ANGULAR_DAMP)
		# Each part by its own distance, which is what turns the body over.
		_kick(title, BlastWave.speed_at(part.global_position, at, radius, BLAST_THROW * power))


func fastest() -> float:
	var most := 0.0
	for part in _parts:
		most = maxf(most, part.linear_velocity.length())
	return most


func _damp(part: Part, straight: float, turning: float) -> void:
	PhysicsServer3D.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_LINEAR_DAMP, straight)
	PhysicsServer3D.body_set_param(part.rid, PhysicsServer3D.BODY_PARAM_ANGULAR_DAMP, turning)


func _kick(title: String, speed: Vector3) -> void:
	if not _bones.has(title):
		return
	var part := _bones[title]
	PhysicsServer3D.body_apply_central_impulse(part.rid, speed * part.mass)


func _bone_dist(title: String, point: Vector3) -> float:
	return _bones[title].global_position.distance_to(point) if point != Vector3.ZERO and _bones.has(title) else 0.0


func _physics_process(delta: float) -> void:
	if not _simulating:
		return
	_sim_time += delta
	var stands := _skeleton.global_position
	if stands != _stood:
		# A living one is followed by the zombie that it is. The dead stay, and only the world moves.
		if _alive and stands.distance_to(_stood) < WORLD_MOVED:
			_stood = stands
		else:
			_carry(stands - _stood)
	_pace = 0.0
	var spin := 0.0
	for part in _parts:
		var state := part.state
		part.was = part.now
		part.now = state.transform
		var speed := state.linear_velocity
		var turn := state.angular_velocity
		# A vehicle or a wall can squeeze a body out at any speed. Nothing leaves faster than this.
		var rise := speed.dot(_up)
		if rise > MOST_RISE + 1.0 or speed.length_squared() > MOST_SPEED * MOST_SPEED:
			state.linear_velocity = (speed - _up * maxf(rise - MOST_RISE - 1.0, 0.0)).limit_length(MOST_SPEED)
		if turn.length_squared() > MOST_SPIN * MOST_SPIN:
			state.angular_velocity = turn.limit_length(MOST_SPIN)
		_pace = maxf(_pace, speed.length())
		spin = maxf(spin, turn.length())
	trunk_pace = _parts[0].state.linear_velocity.length()
	_listen_for_ground()
	if _alive:
		_live(delta)
		return
	if _toned:
		_tire_muscles()
	if not _eased and _sim_time >= EASES_AFTER:
		_eased = true
		for title: String in ["thigh_l", "thigh_r"]:
			for axis in 3:
				PhysicsServer3D.generic_6dof_joint_set_param(_bones[title].joint, axis, PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_STIFFNESS, EASED_HIP)
	if not _tired and _sim_time >= _tires and _pace < 2.5:
		_tired = true
		for part in _parts:
			_damp(part, TIRED_DAMP.x, TIRED_DAMP.y)
	if _sim_time >= MIN_SIM_TIME and _pace < SETTLE_LINEAR and spin < SETTLE_ANGULAR:
		_still_time += delta
	else:
		_still_time = 0.0
	if _still_time >= SETTLE_HOLD or _sim_time >= _until:
		freeze()


# The muscles let go, a little more with every step.
## The trunk was coming down, and all at once it no longer is.
func _listen_for_ground() -> void:
	var down := 0.0
	for title in TRUNK:
		down = maxf(down, -_bones[title].state.linear_velocity.dot(_up))
	if down > _drop:
		_drop = down
	elif _drop > DROPS and down < _drop * 0.35:
		WorldSfx.body_fall(_bones[TRUNK[0]].now.origin, _drop, _heavy)
		_drop = 0.0


func _tire_muscles() -> void:
	_toned = false
	for part in _parts:
		if part.on == null or part.limp <= 0.0:
			continue
		var when := _tone[part.spec["group"]]
		var left := clampf(1.0 - (_sim_time - when.x) / maxf(when.y, 0.001), 0.0, 1.0)
		if not _hurt.is_empty() and part.spec["group"] == Group.LEGS and (part.spec["name"] as String).ends_with(_hurt):
			left = 0.0
		left *= left
		if left != part.limp:
			_tense(part, left)
		_toned = _toned or left > 0.0


# The world was moved under it.
func _carry(by: Vector3) -> void:
	_stood += by
	for part in _parts:
		part.now.origin += by
		part.was.origin += by
		var moved := part.state.transform
		moved.origin += by
		part.state.transform = moved


func _process(_delta: float) -> void:
	if _simulating:
		_draw(Engine.get_physics_interpolation_fraction() if is_physics_interpolated_and_enabled() else 1.0)


# Bones only ever turn. Just the hips move, so nothing stretches, however hard the joints are pulled.
func _draw(share: float) -> void:
	# One that moves along with its body is drawn between two steps, like the body.
	var back := (_skeleton.get_global_transform_interpolated() if _alive and share < 1.0 else _skeleton.global_transform).affine_inverse()
	var eased := smoothstep(0.0, EASE_HANDS, _sim_time)
	if not _slack_done:
		_slack_done = _sim_time > EASE_HANDS
		for row in _slack:
			_skeleton.set_bone_pose_rotation(row[0], (row[1] as Quaternion).slerp(row[2], eased))
	for part in _parts:
		var place := part.was.interpolate_with(part.now, share)
		var turn := (back.basis * place.basis).get_rotation_quaternion()
		part.turn = turn
		if part.on == null:
			_skeleton.set_bone_pose_position(part.bone, back * place.origin)
			_skeleton.set_bone_pose_rotation(part.bone, turn)
			continue
		var above := part.on.turn * part.chain
		if part.bend >= 0:
			# Half of the bend is in the bone below.
			var half := _half_bend(part, above.inverse() * turn) * part.bend_off.slerp(Quaternion.IDENTITY, eased)
			_skeleton.set_bone_pose_rotation(part.bend, half)
			above = above * half
		_skeleton.set_bone_pose_rotation(part.bone, (above.inverse() * turn).normalized())


func _half_bend(part: Part, whole: Quaternion) -> Quaternion:
	return part.bend_rest.slerp((whole * part.rest_back).normalized(), 0.5)


## Leave the body as it lies, and be done with the physics.
func freeze() -> void:
	if not _simulating:
		return
	_sim_time = maxf(_sim_time, EASE_HANDS + 0.01)
	_slack_done = false
	_draw(1.0)
	var hips := _parts[0].now
	var lies := {}
	if not _alive:
		for title in PILES_ON:
			lies[title] = _bones[title].now
	_let_go()
	if _alive or not is_instance_valid(_owner_root) or not _skeleton.is_inside_tree():
		return
	# The zombie itself comes to where its body lies, so that whoever looks for it finds it there.
	var spot := _owner_root.global_position + (hips.origin - _owner_root.global_position).slide(_up)
	var ray := PhysicsRayQueryParameters3D.create(hips.origin + _up * 0.6, hips.origin - _up * 3.0, 1)
	var ground := _skeleton.get_world_3d().direct_space_state.intersect_ray(ray)
	if not ground.is_empty():
		spot = ground["position"]
	_owner_root.global_position = spot
	_owner_root.reset_physics_interpolation()
	_skeleton.set_bone_pose_position(_skeleton.find_bone("pelvis"), _skeleton.global_transform.affine_inverse() * hips.origin)
	_leave_lump(lies)


# Physics is over for it, and others can still fall on it.
func _leave_lump(lies: Dictionary) -> void:
	_lump = StaticBody3D.new()
	_lump.collision_layer = BODIES
	_lump.collision_mask = 0
	var shapes := _shapes_of(_skeleton)
	_owner_root.add_child(_lump)
	_lump.global_transform = Transform3D.IDENTITY
	for title: String in lies:
		for row: Array in shapes[title]:
			var hull := CollisionShape3D.new()
			hull.shape = row[0]
			hull.transform = (lies[title] as Transform3D) * (row[1] as Transform3D)
			_lump.add_child(hull)


## It goes under, or gets up its physics again. True if there was something to lie on until now.
func clear_lump() -> bool:
	if not is_instance_valid(_lump):
		return false
	_lump.queue_free()
	_lump = null
	return true


func _let_go() -> void:
	_simulating = false
	_active.erase(self)
	set_physics_process(false)
	set_process(false)
	for part in _parts:
		part.state = null
		if part.joint.is_valid():
			PhysicsServer3D.free_rid(part.joint)
	for part in _parts:
		PhysicsServer3D.free_rid(part.rid)
	_parts.clear()
	_bones.clear()


func _exit_tree() -> void:
	clear_lump()
	if _simulating:
		_let_go()
