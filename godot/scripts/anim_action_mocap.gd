extends RefCounted
## Throws, searching, healing, eating and heavy hits on the player body (mockup_human.gd), from the
## UAL2 mocap clips. Cosmetic only: nothing here moves the player, locks a control or times a rule.
##
## Everything is laid over the finished pose of the frame and never written back to the body's own
## blend state, so locomotion, FootPlant and the weapon poses carry on underneath and are simply
## there again when an action lets go. Foot IK runs afterwards, on top.
##
## Two layers. An action (throw, loot, consume, wrap) takes one arm and part of the torso, and the
## legs too when standing still. The other hand keeps the gun, lowered. A hit only jolts the torso,
## before the weapon pose, so the gun stays in both hands and keeps pointing where it did.

const KINDS: Array[String] = ["throw", "loot", "consume", "wrap", "hit", "pet"]
const HIT_CLIP := "Hit_Knockback"

## `keys` are [seconds into the action, seconds into the clip]. Only the useful part of a clip is
## played: a throw leaves the hand as the key goes down, so the wind-up is cut short, and the deep
## bow at the end is left out. `free` is the hand the clip needs; the other one holds the gun.
const PLANS := {
	"throw": {"clip": "OverhandThrow", "free": "r", "in": 0.07, "out": 0.24, "torso": 0.60, "torso_moving": 0.42, "head": 0.45,
		"keys": [[0.0, 0.14], [0.09, 0.29], [0.16, 0.37], [0.26, 0.43], [0.62, 0.50]]},
	"loot": {"clip": "Chest_Open", "free": "l", "in": 0.14, "out": 0.20, "torso": 0.90, "torso_moving": 0.50, "head": 0.80,
		"keys": [[0.0, 0.24], [0.30, 0.55], [0.92, 1.25]]},
	"consume": {"clip": "Consume", "free": "l", "in": 0.14, "out": 0.22, "torso": 0.50, "torso_moving": 0.25, "head": 0.60,
		"keys": [[0.0, 0.08], [0.34, 0.48], [0.92, 0.90], [1.25, 1.24]]},
	# The same reach, but across to the other forearm, for as long as the bandage takes.
	"wrap": {"clip": "Consume", "free": "l", "in": 0.16, "out": 0.20, "torso": 0.50, "torso_moving": 0.25, "head": 0.60,
		"keys": [[0.0, 0.10], [0.30, 0.48], [1.20, 0.86]]},
	# Down to a dog, for as long as the hand is on it. `touch` says where that is.
	"pet": {"clip": "Chest_Open", "free": "l", "in": 0.22, "out": 0.24, "torso": 0.70, "torso_moving": 0.55, "head": 0.55,
		"keys": [[0.0, 0.24], [0.40, 0.58], [600.0, 0.60]]},
}
const RELEASED := 0.16  # Seconds into a throw at which the hand is empty.
const DRAWN := 0.09  # ...and at which the arm is all the way back, where it waits while the key is held.
const CANCEL_TIME := 0.10
const CHANGE_TIME := 0.06  # One action giving way to the next.
const LEG_TIME := 0.14
const STILL_PACE := 0.35  # Slower than this the clip may have the legs.
const LOOT_PACE := 1.6  # Walking off ends a search.
const SETTLE := 0.25  # ...but not in the first moment, while the player is still coming to a stop.
const REMOTE_WRAP := 4.0  # Another player's bandage ends when they say so, or after this.

## The clip throws the body flat on its back. Only the first snap of the torso is used.
const HIT_TIME := 0.44
const HIT_IN := 0.05
const HIT_FROM := 0.05
const HIT_TO := 0.15
const HIT_SNAP := 0.09
const HIT_AGAIN := 0.25  # A slam shoves and hurts at once. That is one hit.
const HIT_LEAST := 0.4  # Of a heavy hit, for the lightest one.
const HIT_SHOWS := 0.62
const HIT_SHOWS_AIMING := 0.28
const HIT_KNEES := 0.07
const STANCE := 0.65  # How far the legs follow a clip. All the way down is a pitcher, not a fighter.
const GUN_TURNS := 0.3  # How much of the chest's turn a long gun takes along.

enum Part { LEGS, TORSO, HEAD, LEFT, RIGHT }

var h: Node3D
var kind := ""
var weight := 0.0  # How much of the action shows, before easing.
var legs := 0.0  # How much of the lower body the clip has.
## The arm of a throw stays drawn back until this is false again.
var holding := false

## Where the free hand goes in "pet", in the scene, or INF.
var touch := Vector3.INF

var _dst: Skeleton3D
var _src: Skeleton3D
var _anim: AnimationPlayer
var _bones: Array = []  # [source, target, target's parent, part, inverse source rest, target rest]
var _turns: Array[Quaternion] = []  # The last pose sampled, one turn from rest for each bone.
var _hips := Vector3.ZERO
var _age := 0.0
var _length := 0.0
var _leaving := false
var _leave_time := CANCEL_TIME
var _next := ""
var _next_length := 0.0
var _gun := ""
var _was_reloading := false
var _frame := -1

var _hit_age := -1.0
var _hit_force := 1.0
var _hit_turns: Array[Quaternion] = []

var _seq := 0
var _sent := ""
var _heard := -1
var _following := false


func _init(human: Node3D) -> void:
	h = human
	_dst = human.get("_dst")
	_src = human.get("_src2")
	_anim = human.get("_anim2")
	# A body that is built again must not repeat its last number. The clock, so no seeded dice are disturbed.
	_seq = int(Time.get_ticks_usec() % 1000)


# Starting and stopping

## Show an action. `seconds` stretches one that takes as long as something else does. False if the
## body is busy with something that must not be disturbed.
func begin(what: String, seconds := 0.0) -> bool:
	if what not in KINDS or not _can_show(what):
		return false
	if what == "hit":
		if _hit_age < 0.0 or _hit_age >= HIT_AGAIN:
			_start_hit()
		return true
	if (what != "throw") and (h.get("_raise_gun") or h.get("_sprinting")):
		return false
	_seq = (_seq + 1) % 100000
	_sent = what
	if weight > 0.05:
		_next = what
		_next_length = seconds
		_leave(CHANGE_TIME)
	else:
		_start(what, seconds)
	return true


## Struck. A light blow only shakes the shoulders and leaves the hands at what they were doing.
func jolt(force: float) -> void:
	if force >= 1.0:
		begin("hit")
	elif _can_show("hit") and (_hit_age < 0.0 or _hit_age >= HIT_AGAIN):
		_hit_age = 0.0
		_hit_force = clampf(force, HIT_LEAST, 1.0)


## Let go of an action, or of whichever one is showing.
func cancel(what := "") -> void:
	if what != "" and what != kind and what != _next:
		return
	_next = ""
	if kind != "":
		_leave(CANCEL_TIME)


func reset() -> void:
	kind = ""
	weight = 0.0
	legs = 0.0
	_next = ""
	_leaving = false
	holding = false
	_hit_age = -1.0


func is_leaving() -> bool:
	return _leaving


## Whether this one starts as soon as another has let go.
func waits_for(what: String) -> bool:
	return _next == what


func is_hit() -> bool:
	return _hit_age >= 0.0


func _start(what: String, seconds: float) -> void:
	kind = what
	_age = 0.0
	_length = maxf(seconds, _last_key(what)) if what == "wrap" else _last_key(what)
	_leaving = false
	weight = 0.0
	legs = 0.0
	_gun = _gun_wanted()
	_was_reloading = float(h.get("_reload_phase")) >= 0.0


func _start_hit() -> void:
	_hit_force = 1.0
	_seq = (_seq + 1) % 100000
	_sent = "hit"
	cancel()
	_hit_age = 0.0
	h.set("_hit_left", 0.0)
	if h.get("_player_stance") and h.get("_player_grounded") and not h.get("_player_crouch"):
		# The knees give a little, over whatever the feet are doing.
		h.set("_land_left", h.PLAYER_LAND_TIME)
		h.set("_land_depth", HIT_KNEES)


func _leave(seconds: float) -> void:
	_leaving = true
	_leave_time = seconds


## Down, seated, swimming, sliding, climbing, prone or in the middle of a blow.
func _can_show(what: String) -> bool:
	if _dst == null or _src == null or _anim == null:
		return false
	if h.get("_downed") or float(h.get("_getup_left")) > 0.0 or h.get("_use_ual2") or String(h.get("pose_clip")) != "":
		return false
	if float(h.get("_move_tech_weight")) > 0.01:
		return false
	var body: Node3D = h.bearer()
	if body != null:
		var ride: Variant = body.get("ride_vehicle")
		if ride != null and is_instance_valid(ride) or body.get("_seated") == true:
			return false
	if what == "hit":
		return true
	return float(h.get("_hit_left")) <= 0.0 and float(h.get("_swing_left")) <= 0.0 and float(h.get("_kick_at")) < 0.0 \
			and float(h.get("_melee_at")) < 0.0 and not h.get("_winding")


## What the player does that matters more than finishing the gesture.
func _interrupted() -> bool:
	if float(h.get("_kick")) > 0.0:
		return true  # Fired.
	if _gun_wanted() != _gun:
		if _age > 0.1 or holding:
			return true
		_gun = _gun_wanted()  # What was found has just been put in the hands.
	var reloading := float(h.get("_reload_phase")) >= 0.0
	if reloading and not _was_reloading:
		return true
	_was_reloading = reloading
	if kind == "throw":
		return h.get("_raise_gun") and _age >= RELEASED
	if h.get("_raise_gun") or h.get("_sprinting"):
		return true
	return kind in ["loot", "pet"] and _age > SETTLE and float(h.get("_player_pace")) > LOOT_PACE


func _gun_wanted() -> String:
	var queued := String(h.get("_swap_queued"))
	return queued if queued != "" else String(h.get("_weapon"))


# Searching the open world

## Everything that says when this player has searched it: lockers, toolboxes and dumpsters, the
## containers in rooms, wrecked cars and marine salvage. The rest calls player.act() itself.
static func follow_searches(world: Node, player: Node) -> void:
	var look := func(_a: Variant = null, _b: Variant = null) -> void:
		if is_instance_valid(player):
			player.act("loot")
	var boxes: Array = []
	var fake: Variant = world.get("no_fake")
	if is_instance_valid(fake):
		boxes.append_array(fake.containers)
	var rooms := world.get_node_or_null(^"PoiInteriors")
	if rooms:
		boxes.append_array(rooms.boxes())
	for box: Node in boxes:
		box.connect(&"searched", look)
	var wrecks: Variant = world.get("wrecks")
	if is_instance_valid(wrecks):
		wrecks.search_done.connect(look)
	var water: Variant = world.get("water")
	if is_instance_valid(water) and is_instance_valid(water.get("salvage")):
		water.salvage.searched.connect(look)


# Other players

## For the pose sent to others. Left out while there is nothing to show, and ignored by older games.
func net() -> Dictionary:
	var showing := (_hit_age >= 0.0) if _sent == "hit" else (_next != "" or kind != "" and not _leaving)
	# Others see the arm go back once it is let go, or they would see it throw too soon.
	return {"ac": _sent, "an": _seq} if showing and not (holding and _sent == "throw") else {}


## Follow what another player's game sends. The number tells one throw from the next.
func follow(state: Dictionary) -> void:
	var what: Variant = state.get("ac")
	var number: Variant = state.get("an")
	if typeof(what) != TYPE_STRING or typeof(number) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(number)) or what not in KINDS:
		if _following:
			_following = false
			cancel()
		return
	if state.get("dn", false) == true or int(number) == _heard:
		return
	_heard = int(number)
	_following = what != "hit"
	begin(what, REMOTE_WRAP if what == "wrap" else 0.0)


# Every frame

## Once a frame, however often the body is posed in it.
func tick(delta: float) -> void:
	if kind == "" and _hit_age < 0.0:
		return
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return
	_frame = frame
	if h.get("_downed"):
		reset()
		return
	if _hit_age >= 0.0:
		_tick_hit(delta)
	if kind == "":
		return
	_age += delta
	if holding and kind == "throw":
		_age = minf(_age, DRAWN)
	var held := not _can_show(kind)
	if not _leaving:
		if held or _interrupted():
			_leave(CANCEL_TIME)
		elif _age >= _length - float(PLANS[kind]["out"]):
			_leave(float(PLANS[kind]["out"]))
	elif held:
		_next = ""
	weight = move_toward(weight, 0.0 if _leaving else 1.0, delta / (_leave_time if _leaving else float(PLANS[kind]["in"])))
	var still: bool = h.get("_player_grounded") and float(h.get("_player_pace")) < STILL_PACE and not h.get("_player_crouch")
	legs = move_toward(legs, 1.0 if still else 0.0, delta / LEG_TIME)
	if _leaving and weight <= 0.0:
		var then := _next
		_next = ""
		kind = ""
		if then != "" and _can_show(then):
			_start(then, _next_length)
		return
	# Something else may own the clip player by now. Then the last pose is let go of as it was.
	if not held or _turns.is_empty():
		_sample(String(PLANS[kind]["clip"]), _clip_time(), _turns)


func _tick_hit(delta: float) -> void:
	_hit_age += delta
	if _hit_age >= HIT_TIME or not _can_show("hit"):
		_hit_age = -1.0
		return
	_sample(HIT_CLIP, lerpf(HIT_FROM, HIT_TO, smoothstep(0.0, HIT_SNAP, _hit_age)), _hit_turns)


func _last_key(what: String) -> float:
	return PLANS[what]["keys"][-1][0]


func _clip_time() -> float:
	var keys: Array = PLANS[kind]["keys"]
	for i in range(1, keys.size()):
		if _age < float(keys[i][0]):
			return remap(_age, keys[i - 1][0], keys[i][0], keys[i - 1][1], keys[i][1])
	return keys[-1][1]


func _sample(clip: String, at: float, into: Array[Quaternion]) -> void:
	if not _anim.has_animation(clip):
		return
	if _bones.is_empty():
		_map_bones()
	if _anim.assigned_animation != clip:
		_anim.play(clip)
	_anim.speed_scale = 0.0
	_anim.seek(at, true)
	into.resize(_bones.size())
	for i in _bones.size():
		into[i] = _src.get_bone_global_pose(_bones[i][0]).basis.get_rotation_quaternion() * (_bones[i][4] as Quaternion)
	_anim.speed_scale = 1.0
	if clip != HIT_CLIP:
		var pelvis := _src.find_bone("pelvis")
		_hips = (_src.get_bone_global_pose(pelvis).origin - _src.get_bone_global_rest(pelvis).origin) * float(h.get("_hip_scale2"))


func _map_bones() -> void:
	for pair: Array in h.get("_pairs2"):
		var title := _dst.get_bone_name(pair[1])
		var part := Part.LEGS
		if title.begins_with("spine"):
			part = Part.TORSO
		elif title in ["neck_01", "Head"]:
			part = Part.HEAD
		elif h.HOLD_BONES.has(title):
			part = Part.LEFT if title.ends_with("_l") else Part.RIGHT
		_bones.append([pair[0], pair[1], _dst.get_bone_parent(pair[1]), part,
			_src.get_bone_global_rest(pair[0]).basis.get_rotation_quaternion().inverse(), _dst.get_bone_global_rest(pair[1]).basis])


## Turn the bones toward a sampled pose. `shares` says how far for each part of the body.
func _lay(turns: Array[Quaternion], shares: Array[float]) -> void:
	for i in _bones.size():
		var share := shares[_bones[i][3]]
		if share <= 0.001:
			continue
		var bone: int = _bones[i][1]
		var parent: int = _bones[i][2]
		var want := Basis(turns[i]) * (_bones[i][5] as Basis)
		if parent >= 0:
			want = _dst.get_bone_global_pose(parent).basis.inverse() * want
		_dst.set_bone_pose_rotation(bone, _dst.get_bone_pose_rotation(bone).slerp(want.get_rotation_quaternion(), share))


# Hits, before the weapon pose

func apply_hit() -> void:
	if _hit_age < 0.0 or _hit_turns.is_empty():
		return
	var shows := smoothstep(0.0, HIT_IN, _hit_age) * (1.0 - smoothstep(HIT_SNAP + 0.03, HIT_TIME, _hit_age))
	shows *= (HIT_SHOWS_AIMING if h.get("_raise_gun") else HIT_SHOWS) * _hit_force
	var arms := shows if String(h.get("_weapon")) == "" else 0.0
	_lay(_hit_turns, [0.0, shows, shows * 0.7, arms * 0.6, arms * 0.6])


# Actions, after the weapon pose

func apply_action() -> void:
	if kind == "" or weight <= 0.001 or _turns.is_empty():
		return
	var plan: Dictionary = PLANS[kind]
	var w := smoothstep(0.0, 1.0, weight)
	var rifle: Node3D = h.get("_rifle")
	var armed: bool = rifle != null and rifle.visible and (h._has_long_gun_pose() or h.is_pistol() or h.Melee.has(h.get("_weapon")))
	var long: bool = armed and h._has_long_gun_pose()
	var throwing: bool = plan["free"] == "r"
	var chest := _world("spine_03")
	var hand_r := _world("hand_r")
	var hand_l := _world("hand_l")
	var gun := rifle.global_transform if armed else Transform3D.IDENTITY
	if armed and h.is_pistol():
		gun = hand_r * rifle.transform  # Its holder only catches up with the hand later.

	var stand := smoothstep(0.0, 1.0, legs) * w
	var sole: float = h._sole_height() if stand > 0.001 else 0.0
	var left := w if not throwing or not long else 0.0
	var right := w if throwing or not armed else 0.0
	_lay(_turns, [stand * STANCE, w * lerpf(plan["torso_moving"], plan["torso"], stand), w * float(plan["head"]), left, right])
	if stand > 0.001:
		_shift_hips(stand * STANCE)
		# Down to where the lower foot stands.
		h._lift_pelvis(sole * (1.0 - stand) - float(h._sole_height()))
	if not throwing and kind != "loot":
		_guide_hand(w)
	if not armed:
		return
	if long:
		_carry_long(rifle, gun, chest, hand_l if throwing else hand_r, "l" if throwing else "r", w)
	elif throwing:
		_pass_over(rifle, gun, hand_r, w)
	else:
		_lower_right(rifle, gun, hand_r, w)
	# The pistol's support hand is locked on by a solver that runs after this.
	var support: Variant = h.get("_l_ik")
	if support != null:
		support.influence *= 1.0 - w


func _world(bone: String) -> Transform3D:
	return h._bone_xf_world(bone)


func _shift_hips(share: float) -> void:
	var pelvis := _dst.find_bone("pelvis")
	var parent := _dst.get_bone_parent(pelvis)
	var want := _dst.get_bone_global_rest(pelvis).origin + _hips
	if parent >= 0:
		want = _dst.get_bone_global_pose(parent).affine_inverse() * want
	_dst.set_bone_pose_position(pelvis, _dst.get_bone_pose_position(pelvis).lerp(want, share))


## The clip holds its hand well out in front. Food goes to the mouth, a bandage round the forearm.
func _guide_hand(w: float) -> void:
	var axes := h.global_basis.orthonormalized()
	var there := smoothstep(0.08, 0.36, _age) * w
	var shoulder: Vector3 = h._bone_pos("upperarm_l")
	var target: Vector3
	if kind == "pet":
		if touch.is_finite():
			# The wrist stays a little above and behind the palm.
			target = touch + axes.y * 0.05 + axes.z * 0.07
			h._reach_arm("upperarm_l", "lowerarm_l", "hand_l", (h._bone_pos("hand_l") as Vector3).lerp(target, w), shoulder - axes.y * 0.25 - axes.x * 0.25)
			h._set_wrist_basis("hand_l", Basis(-axes.y, -axes.z, axes.x), w * 0.8)
			h._pose_pistol_fingers("l", h.RELAXED_FINGERS, w)
		return
	if kind == "consume":
		var bite := sin(maxf(_age - 0.36, 0.0) * 13.0) * 0.012
		target = h._bone_pos("Head") - axes.z * (0.165 + bite) - axes.y * (0.115 + bite) - axes.x * 0.05
	else:
		var turn := _age * 9.0
		target = (h._bone_pos("lowerarm_r") as Vector3).lerp(h._bone_pos("hand_r"), 0.62) - axes.x * (0.10 + 0.02 * cos(turn)) \
				+ axes.y * (0.055 + 0.03 * sin(turn)) - axes.z * 0.03
	h._reach_arm("upperarm_l", "lowerarm_l", "hand_l", (h._bone_pos("hand_l") as Vector3).lerp(target, there), shoulder - axes.y * 0.30 - axes.x * 0.20)
	if kind == "wrap":
		# Palm down across the arm.
		h._set_wrist_basis("hand_l", Basis(-axes.y, axes.x, axes.z), there * 0.85)
	h._pose_pistol_fingers("l", h.CRADLE_FINGERS, there)


## A long gun moves with the chest, and the hand that is left on it goes along. By its grip it hangs
## muzzle down. By the fore-end the stock is what hangs, down at the hip and clear of the throw.
func _carry_long(rifle: Node3D, gun: Transform3D, chest: Transform3D, hand: Transform3D, side: String, w: float) -> void:
	var axes := h.global_basis.orthonormalized()
	var grip := gun.affine_inverse() * hand
	var now := _world("spine_03")
	var turn := Quaternion.IDENTITY.slerp((now.basis.orthonormalized() * chest.basis.orthonormalized().inverse()).get_rotation_quaternion(), GUN_TURNS)
	var moved := Transform3D(Basis(turn), now.origin) * Transform3D(gun.basis, gun.origin - chest.origin)
	var at: Vector3 = moved * grip.origin
	var fore := side == "l"
	var low := Basis(axes.y, (0.75 if fore else 0.55) * w) * Basis(axes.x, (0.45 if fore else -0.60) * w)
	var drop := (-axes.y * 0.24 - axes.x * 0.05 if fore else -axes.y * 0.13 - axes.z * 0.03) * w
	moved = Transform3D(low * moved.basis, at + drop + low * (moved.origin - at))
	var target := moved * grip
	var shoulder: Vector3 = h._bone_pos("upperarm_" + side)
	var out := axes.x * (0.14 if side == "r" else -0.16)
	h._reach_arm("upperarm_" + side, "lowerarm_" + side, "hand_" + side, target.origin, shoulder - axes.y * 0.28 + out)
	h._set_wrist_basis("hand_" + side, target.basis.orthonormalized())
	moved.origin += (h._bone_pos("hand_" + side) as Vector3) - target.origin
	rifle.global_transform = moved


## A pistol or a hand weapon changes hands for a throw.
func _pass_over(rifle: Node3D, gun: Transform3D, hand: Transform3D, w: float) -> void:
	var held := _square(hand).affine_inverse() * gun
	held.origin.x = -held.origin.x
	_put(rifle, _between(gun, _square(_world("hand_l")) * held, smoothstep(0.0, 0.6, w)))
	h._pose_pistol_fingers("l", h.FIST_FINGERS, w)


## ...and otherwise it is lowered in the hand it is in.
func _lower_right(rifle: Node3D, gun: Transform3D, hand: Transform3D, w: float) -> void:
	var axes := h.global_basis.orthonormalized()
	var held := _square(hand).affine_inverse() * gun
	var shoulder: Vector3 = h._bone_pos("upperarm_r")
	var low := shoulder - axes.y * 0.36 + axes.x * 0.07 - axes.z * 0.20
	h._reach_arm("upperarm_r", "lowerarm_r", "hand_r", (h._bone_pos("hand_r") as Vector3).lerp(low, w), shoulder - axes.y * 0.28 + axes.x * 0.20 + axes.z * 0.16)
	h._set_wrist_basis("hand_r", Basis(axes.x, -0.55 * w) * hand.basis.orthonormalized())
	_put(rifle, _square(_world("hand_r")) * held)


## A pistol hangs from the hand bone and has to be placed in its space.
func _put(rifle: Node3D, at: Transform3D) -> void:
	if h.is_pistol():
		rifle.transform = _world("hand_r").affine_inverse() * at
	else:
		rifle.global_transform = at


func _square(from: Transform3D) -> Transform3D:
	return Transform3D(from.basis.orthonormalized(), from.origin)


## Held weapons are mirrored, so their axes are blended rather than turned.
func _between(from: Transform3D, to: Transform3D, share: float) -> Transform3D:
	var size := from.basis.get_scale().abs()
	return Transform3D((h._blend_gun_basis(from.basis, to.basis, share) as Basis) * Basis.from_scale(size), from.origin.lerp(to.origin, share))
