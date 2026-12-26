extends Node3D
## Headless body actions: throw, loot, consume, wrap and hit, on the live Drift player and on
## another player's body fed with the first one's state.
##   HOME=$(mktemp -d) godot --headless --path godot --fixed-fps 60 res://tools/qa_action_mocap.tscn -- --no-signin

const Actions := preload("res://scripts/anim_action_mocap.gd")
const Decoys := preload("res://scripts/stealth/stealth_decoys.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const LEGS: Array[String] = ["pelvis", "thigh_l", "calf_l", "foot_l", "thigh_r", "calf_r", "foot_r"]
const HELD_KEYS: Array[String] = ["move_forward", "move_left", "sprint", "weapon_aim", "attack"]


## The parts of the open world that the search signals are read from.
class FakeProps extends Node:
	var containers: Array = []


class FakeWrecks extends Node:
	signal search_done(wreck: Dictionary)


class FakeWorld extends Node3D:
	var no_fake := FakeProps.new()
	var wrecks := FakeWrecks.new()


var player: CharacterBody3D
var human: Node3D
var fails := 0


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 1.0, 200.0)
	hit.shape = box
	floor_body.add_child(hit)
	floor_body.position.y = -0.5
	add_child(floor_body)
	Boot.player_skin = "drift"
	player = load("res://scenes/player.tscn").instantiate()
	player.flat_ground = true
	player.position.y = 0.05
	add_child(player)
	human = player.humanoid
	ok("the body is the live Drift character", human._has_skin_mesh)
	await ticks(20)
	await _check_shows()
	await _check_moving_throw()
	await _check_grip()
	await _check_stance()
	await _check_interrupts()
	await _check_refused()
	await _check_hits()
	await _check_triggers()
	await _check_net()
	print("QA action mocap: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(int(fails > 0))


func _calm(weapon := "") -> void:
	for key in HELD_KEYS:
		Input.action_release(key)
	player.equip_weapon(weapon)
	player.health = player.max_health
	player.velocity = Vector3.ZERO
	await ticks(50)
	human.actions.reset()
	await ticks(1)


func _bone(title: String) -> Vector3:
	return human.to_local(human._bone_pos(title))


## The furthest the wrist gets up, ahead and from where it began, during an action.
func _reach_of(kind: String, wrist: String, count: int) -> Dictionary:
	var from := _bone(wrist)
	var best := {"up": -INF, "ahead": -INF, "gone": 0.0, "mouth": INF}
	player.act(kind)
	for i in count:
		await ticks(1)
		var at := _bone(wrist)
		best["up"] = maxf(best["up"], at.y)
		best["ahead"] = maxf(best["ahead"], -at.z)
		best["gone"] = maxf(best["gone"], at.distance_to(from))
		best["mouth"] = minf(best["mouth"], at.distance_to(_bone("Head")))
	return best


func _check_shows() -> void:
	await _calm()
	var before := _bone("hand_r")
	var throw := await _reach_of("throw", "hand_r", 24)
	ok("a throw comes over the shoulder and out in front", throw["up"] > 1.4 and throw["ahead"] > 0.55, throw)
	await ticks(45)
	ok("and lets go of the body", human.actions.kind == "" and _bone("hand_r").distance_to(before) < 0.06, _bone("hand_r").distance_to(before))
	await _calm()
	var loot := await _reach_of("loot", "hand_l", 40)
	ok("a search reaches out", loot["ahead"] > 0.35 and loot["gone"] > 0.3, loot)
	await _calm()
	var eat := await _reach_of("consume", "hand_l", 50)
	ok("food goes to the mouth", eat["mouth"] < 0.26, eat)
	await _calm()
	player.act("wrap", 2.5)
	await ticks(120)
	ok("a bandage takes as long as it takes", human.actions.kind == "wrap" and human.actions.weight > 0.9)
	await ticks(60)
	ok("and then ends", human.actions.kind == "")


func _check_moving_throw() -> void:
	await _calm("m4")
	Input.action_press("move_left")
	await ticks(40)
	player.act("throw")
	var worst := 0.0
	var pace := 0.0
	var arm := 0.0
	for i in 20:
		await ticks(1)
		var shown := {}
		for title in LEGS + ["upperarm_r"]:
			shown[title] = human._dst.get_bone_pose_rotation(human._dst.find_bone(title))
		# The same frame without the throw.
		var weight: float = human.actions.weight
		human.actions.weight = 0.0
		human.actions._frame = Engine.get_process_frames()  # Leave its clock alone.
		human._process(0.0)
		for title in LEGS:
			worst = maxf(worst, shown[title].angle_to(human._dst.get_bone_pose_rotation(human._dst.find_bone(title))))
		arm = maxf(arm, shown["upperarm_r"].angle_to(human._dst.get_bone_pose_rotation(human._dst.find_bone("upperarm_r"))))
		human.actions.weight = weight
		human.actions._frame = -1
		pace = player.net_speed
	ok("a throw on the move leaves the legs to the strafe", worst < 0.03 and human.get_locomotion_weight() > 0.9, worst)
	ok("while the arm throws", arm > 0.8, arm)
	ok("and does not slow the player", pace > 3.4, pace)
	Input.action_release("move_left")


func _grip_gap(side: String) -> float:
	var points: Array = human.LONG_GUNS[human._weapon]
	var gun: Transform3D = human._rifle.global_transform
	return (gun * human._on_gun(points[1 if side == "r" else 2])).distance_to(human._bone_pos("hand_" + side))


func _check_grip() -> void:
	for weapon: String in ["m4", "mossberg", "lmg_tan"]:
		for row: Array in [["throw", "l"], ["loot", "r"], ["consume", "r"], ["wrap", "r"]]:
			await _calm(weapon)
			var before := _grip_gap(row[1])
			var worst := 0.0
			player.act(row[0])
			for i in 70:
				await ticks(1)
				worst = maxf(worst, absf(_grip_gap(row[1]) - before))
			ok("%s stays in the other hand through a %s" % [weapon, row[0]], worst < 0.035, worst)
	for row: Array in [["throw", "hand_l"], ["loot", "hand_r"], ["consume", "hand_r"]]:
		await _calm("glock")
		player.act(row[0])
		await ticks(16)
		var gap: float = (human._bone_xf_world("hand_r") * human._rifle.transform).origin.distance_to(human._bone_pos(row[1]))
		ok("the pistol is in the %s for a %s" % [row[1], row[0]], gap < 0.13, gap)
	await _calm("glock")
	ok("and back in both hands after", human._l_ik.influence > 0.99 and human._l_ik.active, [human._l_ik.influence, human._l_ik.active, human._tac, human._hit_left, human._weapon])


func _butt_gap() -> float:
	return (human._rifle.global_transform * human._on_gun(human.LONG_GUNS["m4"][0])).distance_to(human._bone_pos("Head"))


func _check_stance() -> void:
	for kind: String in ["throw", "loot", "consume"]:
		await _calm("m4")
		var float_by := 0.0
		var butt := INF
		var rest := _butt_gap()
		player.act(kind)
		for i in 60:
			await ticks(1)
			float_by = maxf(float_by, absf(human._sole_height()))
			butt = minf(butt, _butt_gap())
		ok("the feet stay on the ground through a %s" % kind, float_by < 0.035, float_by)
		ok("and the stock clear of the face", butt > rest - 0.02, [butt, rest])


func _check_interrupts() -> void:
	for kind: String in ["loot", "consume", "wrap"]:
		await _calm("m4")
		player.act(kind)
		await ticks(20)
		Input.action_press("weapon_aim")
		await ticks(9)
		ok("aiming ends a %s" % kind, human.actions.kind == "", human.actions.weight)
	await _calm("m4")
	Input.action_press("weapon_aim")
	await ticks(20)
	player.act("throw")
	await ticks(7)
	ok("aiming does not swallow a throw before it leaves the hand", human.actions.kind == "throw" and human.actions.weight > 0.9)
	await ticks(14)
	ok("and has the gun back right after", human.actions.kind == "", human.actions.weight)
	await _calm("m4")
	player.act("consume")
	await ticks(20)
	Input.action_press("attack")
	await ticks(9)
	ok("firing ends a meal", human.actions.kind == "" and player.shots_fired > 0)
	await _calm("m4")
	player.act("throw")
	await ticks(12)
	player.equip_weapon("glock")
	await ticks(9)
	ok("changing weapons ends a throw", human.actions.kind == "")
	await _calm("m4")
	player.act("wrap", 2.5)
	await ticks(20)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await ticks(12)
	ok("sprinting ends a bandage", human.actions.kind == "" and player.net_sprinting)
	await _calm()


func _check_refused() -> void:
	await _calm("m4")
	human.pose_clip = "Driving_Loop"
	ok("not in a seat", not player.act("throw") and not player.act("hit"))
	human.pose_clip = ""
	var seat := Node3D.new()
	add_child(seat)
	player.ride_vehicle = seat
	ok("not as a passenger", not player.act("loot"))
	player.ride_vehicle = null
	seat.queue_free()
	player.set_physics_process(false)
	ok("not at the wheel", not player.act("throw"))
	player.set_physics_process(true)
	for tech: String in ["slide", "vault", "mantle", "prone"]:
		human.set_move_tech_pose(tech, 0.5)
		ok("not in a %s" % tech, not human.actions.begin("throw") and not human.actions.begin("hit"))
	human.set_move_tech_pose("", 0.0)
	player.act("throw")
	await ticks(6)
	human.set_downed(true)
	await ticks(1)
	ok("going down drops it at once", human.actions.kind == "" and not human.actions.begin("hit"))
	human.set_downed(false)
	await ticks(120)


func _check_hits() -> void:
	await _calm("m4")
	player.take_damage(8.0)
	ok("a light hit only flinches", not human.actions.is_hit() and human._hit_left > 0.0)
	await _calm("m4")
	var gap := _grip_gap("r")
	var head := _bone("Head")
	player.take_damage(24.0)
	ok("a brute's fist jolts the body", human.actions.is_hit())
	var back := 0.0
	var loose := 0.0
	var low := INF
	Input.action_press("move_forward")
	for i in 14:
		await ticks(1)
		back = maxf(back, _bone("Head").z - head.z)
		low = minf(low, _bone("Head").y)
		loose = maxf(loose, absf(_grip_gap("r") - gap))
	ok("the head snaps back but the body stays up", back > 0.05 and low > 1.2, [back, low])
	ok("the gun stays in hand", loose < 0.03, loose)
	ok("the player already walks", player.net_speed > 3.0, player.net_speed)
	await ticks(30)
	ok("it is over quickly", not human.actions.is_hit())
	await _calm("m4")
	player.shove(Vector3(0.0, 2.6, 7.0))
	ok("so does a slam", human.actions.is_hit() and player.velocity.z > 6.0)
	var number: int = human.actions._seq
	player.take_damage(24.0)
	ok("a slam that also hurts is one hit", human.actions._seq == number)
	await _calm()


func _check_triggers() -> void:
	var world := FakeWorld.new()
	world.add_child(world.no_fake)
	world.add_child(world.wrecks)
	add_child(world)
	var locker := Searchable.new()
	locker.setup(Searchable.Kind.LOCKER, &"qa", Vector3(3, 0, 3), 0.0)
	world.add_child(locker)
	locker.ground(Vector3(3, 0, 3))
	world.no_fake.containers.append(locker)
	Actions.follow_searches(world, player)
	await _calm("m4")
	locker.search()
	ok("a searched locker shows", human.actions.kind == "loot")
	await _calm("m4")
	locker.search()
	ok("an empty one does not", human.actions.kind == "")
	world.wrecks.search_done.emit({})
	ok("a searched wreck shows", human.actions.kind == "loot")
	await _calm("m4")
	var decoys := Decoys.new()
	decoys.setup(self, null, player)
	add_child(decoys)
	decoys.give("rock")
	decoys.throw_now("rock")
	ok("a decoy is thrown", human.actions.kind == "throw")
	await _calm("m4")
	player.drink_tonic(5.0)
	ok("a tonic is drunk", human.actions.kind == "consume")
	decoys.queue_free()
	world.queue_free()
	await _calm()


## What arrives at the other end, as it would over the wire.
func _sent() -> Dictionary:
	return JSON.parse_string(JSON.stringify(player.net_state()))


## A friend's body waits by the real clock, and this check runs faster than that.
func _push(friend: Node3D, state: Dictionary) -> void:
	friend.push_state(state)
	state["_t"] -= 1.0


func _check_net() -> void:
	await _calm("m4")
	ok("nothing extra is sent at rest", not player.net_state().has("ac") and not player.net_state().has("an"))
	var friend: Node3D = load("res://scripts/remote_player.gd").new()
	add_child(friend)
	friend.apply_look({"skin": "drift", "female": true})
	var there: RefCounted = friend.humanoid.actions
	var starts := 0
	var before := ""
	var arm := 0.0
	for i in 110:
		if i in [20, 65]:
			player.act("throw")
		if i % 4 == 0:
			_push(friend, _sent())
		await ticks(1)
		if there.kind == "throw" and before == "":
			starts += 1
		before = there.kind
		arm = maxf(arm, friend.to_local(friend.humanoid._bone_pos("hand_r")).y)
	ok("a friend sees both throws, once each", starts == 2 and there.kind == "", starts)
	ok("and the arm that throws them", arm > 1.4, arm)
	for kind: String in ["loot", "consume", "wrap", "hit"]:
		await _calm("m4")
		player.act(kind, 2.0 if kind == "wrap" else 0.0)
		var seen := false
		for i in 60:
			if i == 40:
				human.actions.cancel()
			if i % 4 == 0:
				_push(friend, _sent())
			await ticks(1)
			seen = seen or (there.is_hit() if kind == "hit" else there.kind == kind)
		ok("a friend sees a %s, and sees it stop" % kind, seen and there.kind == "" and not there.is_hit(), there.kind)
	await _calm("m4")
	for junk: Array in [[7, 3], ["dance", 3], ["throw", "x"], ["throw", null], [null, 4]]:
		var state := _sent()
		state["ac"] = junk[0]
		state["an"] = junk[1]
		_push(friend, state)
		await ticks(12)
		ok("nonsense is ignored %s" % [junk], there.kind == "")
	friend.queue_free()
