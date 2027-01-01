extends Node3D
## The dogs of everybody else in the same world. Each player's game thinks for its own dogs and
## tells the others where they are and how they hold themselves. Here they are only drawn, and
## they step along between one message and the next.
##
## Nothing is said while nobody is near enough to see it.

const Breeds := preload("res://scripts/wildlife/dog_breeds.gd")
const DogNet := preload("res://scripts/wildlife/dog_net.gd")
const DogRig := preload("res://scripts/wildlife/dog_rig.gd")
const Poses := preload("res://scripts/wildlife/dog_poses.gd")
const Audio := preload("res://scripts/wildlife/wildlife_audio.gd")
const Dog := preload("res://scripts/wildlife/companion_dog.gd")
const Hands := preload("res://scripts/wildlife/dog_hands.gd")
const Stick := preload("res://scripts/wildlife/dog_stick.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")

const SAY_EVERY := 0.18
const SEEN_FROM := 200.0
const MOST := 12
const FORGET := 3.0
const REACH := 260.0  # A dog is never this far from its person and still told of.

var life: Node3D
## Peer -> its dogs that are drawn here.
var shown: Dictionary[int, Array] = {}

var _heard: Dictionary[int, float] = {}
var _wait := 0.0
var _told_any := false
var _ask: Array = []  # What is asked of a friend's dog, and
var _ask_left := 0.0  # for how long that is said.
var _asks := 0
var _answered: Dictionary[int, int] = {}  # Peer -> the last ask of theirs that was done.
var _sticks: Dictionary[int, Node3D] = {}  # Peer -> a stick of theirs that lies or flies about.


## One dog that somebody else's game thinks for.
class GuestDog extends Node3D:
	var rig := DogRig.new()
	var looks := ""
	var goal := Vector3.ZERO
	var yaw := 0.0
	var pace := 0.0
	var pose := 0
	var bits := 0
	var barks := -1
	var owner_id := 0
	var person: Node3D
	var rides := false  # By the word of its own game. `goal` is a place in the pod then.
	var pod: Node3D  # The one that it is in here.
	var _aboard := Vector3.ZERO
	var _yaw_aboard := 0.0
	var _mouth: MeshInstance3D
	var _bears := 0
	var _legs_left := randf() * 0.011

	func _init(what: String) -> void:
		looks = what

	func _ready() -> void:
		add_child(rig)
		rig.setup(looks)
		rig.wear_collar(Dog.COLLAR)
		rig.shown.visibility_range_end = SEEN_FROM

	func voice(what: String) -> void:
		Audio.play(what, global_position + Vector3.UP * 0.5, Breeds.BREEDS[looks.get_slice(":", 0)]["voice"])

	func follow(row: Array) -> void:
		goal = Vector3(row[1], row[2], row[3])
		yaw = row[4]
		pace = clampf(row[5], 0.0, 20.0)
		pose = clampi(int(row[6]), 0, Poses.Pose.size() - 1)
		bits = int(row[7])
		rides = bits & DogNet.CAB_BIT != 0
		var said := int(row[8])
		if barks >= 0 and said != barks:
			rig.lunge = maxf(rig.lunge, 0.16)
			voice("bark")
		barks = said
		_bear(1 if bits & DogNet.STICK_BIT else bits >> DogNet.LOAD_SHIFT << 1)

	func called() -> String:
		return Breeds.title(looks.get_slice(":", 0))

	func bulk() -> AABB:
		var girth: float = rig.plan["half"]
		var long: float = rig.plan["hind"]["hip"].z + girth + 0.12
		var wide := maxf(girth * 1.25, 0.2)
		return AABB(Vector3(-wide, 0.0, -long - 0.15), Vector3(wide * 2.0, (rig.plan["root"] as Vector3).y + girth + 0.12, long * 2.0 + 0.15))

	## Something in its mouth: 1 is a stick, and twice one more than its kind any loot.
	func _bear(what: int) -> void:
		if what == _bears:
			return
		_bears = what
		if _mouth:
			_mouth.queue_free()
			_mouth = null
		if what == 1:
			_mouth = Stick.model()
		elif what > 1 and what / 2 - 1 < Pickup.Kind.size() and what / 2 - 1 != Pickup.Kind.WEAPON:
			_mouth = MeshInstance3D.new()
			_mouth.mesh = Pickup.mesh_of((what / 2 - 1) as Pickup.Kind)
			_mouth.material_override = Pickup.paint_of((what / 2 - 1) as Pickup.Kind)
		if _mouth:
			add_child(_mouth)

	## Into the pod of its person, and out again. The two games are never quite as far along with a
	## ride, so it stays where it is until this one has the pod there as well.
	func _mind_the_pod(rails: Variant) -> void:
		if pod != null and not is_instance_valid(pod):
			_leave_pod()
		if rides and pod == null and is_instance_valid(person) and is_instance_valid(person.get("pod")):
			pod = person.pod
			physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			_aboard = pod.global_transform.orthonormalized().affine_inverse() * global_position
			_yaw_aboard = (pod.global_basis.orthonormalized().inverse() * global_basis.orthonormalized()).get_euler().y
			if not visible or _aboard.distance_to(goal) > 2.0:
				_aboard = goal
				_yaw_aboard = yaw
			show()
		elif not rides and pod and (rails == null or rails.open_end(pod) != 0.0):
			_leave_pod()
		elif not rides and not visible:
			# It was in a pod that this game never had it in.
			position = goal
			_leave_pod()

	func _leave_pod() -> void:
		pod = null
		show()
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		rotation = Vector3(0, rotation.y, 0)
		reset_physics_interpolation()

	func _step_aboard(delta: float) -> void:
		if rides:
			_aboard = _aboard.lerp(goal, 1.0 - exp(-9.0 * delta))
			_yaw_aboard = lerp_angle(_yaw_aboard, yaw, 1.0 - exp(-10.0 * delta))
		global_transform = pod.get_global_transform_interpolated().orthonormalized() * Transform3D(Basis(Vector3.UP, _yaw_aboard), _aboard)

	func step(delta: float, out: Vector3, view: Vector3) -> void:
		if pod:
			_step_aboard(delta)
		elif not rides:
			# On past where it was last seen, at the pace it had.
			goal += Basis(Vector3.UP, yaw) * Vector3.FORWARD * pace * delta
			if position.distance_to(goal) > 9.0:
				position = goal
			position = position.lerp(goal, 1.0 - exp(-9.0 * delta))
			rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-10.0 * delta))
		Poses.hold(rig, pose as Poses.Pose)
		rig.pace = pace
		rig.pant = 1.0 if bits & 1 else 0.0
		rig.limp = 1.0 if bits & 2 else 0.0
		rig.shiver = 1.0 if bits & 4 else 0.0
		if bits & 8 and rig.shake <= 0.0:
			rig.shake_off()
		_legs_left += delta
		if _legs_left >= Dog.pose_every(out.length(), out, view):
			rig.pose(_legs_left)
			_legs_left = 0.0
		if _mouth:
			_mouth.position = rig.mouth()


func _init(manager: Node3D) -> void:
	name = "DogGuests"
	life = manager


func _process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	for peer: int in shown.keys():
		_heard[peer] += delta
		if _heard[peer] > FORGET or not life.world.remotes.has(peer):
			_forget(peer)
			continue
		for dog: GuestDog in shown[peer]:
			dog._mind_the_pod(life.world.get("tunnel_transit"))
			dog.step(delta, dog.position - life.here, life.player_view())
	_reach_down()
	for peer: int in _sticks.keys():
		if not shown.has(peer):
			_drop_stick(peer)
			continue
		var stick := _sticks[peer]
		stick.position = stick.position.lerp(stick.get_meta(&"to"), 1.0 - exp(-12.0 * delta))
	_ask_left = maxf(0.0, _ask_left - delta)
	_wait -= delta
	if _wait <= 0.0:
		_wait = SAY_EVERY
		_say()


## Friends who stroke a dog have their hand on the one nearest to them.
func _reach_down() -> void:
	for friend: Variant in life.world.remotes.values():
		if not is_instance_valid(friend) or not is_instance_valid(friend.humanoid) or friend.humanoid.actions == null or friend.humanoid.actions.kind != "pet":
			continue
		var at: Vector3 = life.to_local(friend.global_position)
		var best: Node3D = null
		var gap := 1.8
		for dog: Node3D in everybodys():
			if dog.position.distance_to(at) < gap:
				gap = dog.position.distance_to(at)
				best = dog
		friend.humanoid.actions.touch = Hands.under_hand(best, WorldStimuli.now()) if best else Vector3.INF


func everybodys() -> Array[Node3D]:
	var found: Array[Node3D] = []
	for dogs: Array in shown.values():
		found.append_array(dogs)
	for dog: Variant in life.pack:
		if is_instance_valid(dog):
			found.append(dog)
	return found


## Ask the game of whoever has that dog. It is said a few times over, since any one of them may be lost.
func ask(what: DogNet.Ask, whose: int, at: Vector3, yaw := 0.0) -> void:
	if what == DogNet.Ask.THROW or _ask.is_empty() or _ask[1] != what or _ask_left <= 0.0:
		_asks = (_asks + 1) % 100000
	_ask = [whose, int(what), snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01), snappedf(yaw, 0.01), _asks]
	_ask_left = 0.7


func _answer(from: int, row: Array, by: Vector3) -> void:
	if int(row[0]) != Net.local_id:
		return
	var at := Vector3(row[2], row[3], row[4])
	if at.distance_to(by) > 5.0:
		return
	if int(row[1]) == DogNet.Ask.THROW:
		var stick: Node3D = life.crew.stick
		if _answered.get(from, -1) != int(row[6]) and is_instance_valid(stick) and stick.free_to_take() and stick.position.distance_to(by) < 5.0:
			_answered[from] = int(row[6])
			stick.throw(by + Vector3.UP * 1.5, Basis(Vector3.UP, row[5]) * Vector3.FORWARD)
		return
	for dog: Variant in life.pack:
		if is_instance_valid(dog) and not dog.downed and not is_instance_valid(dog.foe) and dog.position.distance_to(at) < 1.6:
			dog.petted_by(by)
			return


func _drop_stick(peer: int) -> void:
	if _sticks.has(peer):
		_sticks[peer].queue_free()
		_sticks.erase(peer)


## Whose stick lies at a place and may be thrown: [peer, the stick].
func sticks() -> Array[Array]:
	var found: Array[Array] = []
	for peer: int in _sticks:
		found.append([peer, _sticks[peer]])
	return found


func _anybody_near() -> bool:
	for friend: Variant in life.world.remotes.values():
		if is_instance_valid(friend) and friend.got_state and life.to_local(friend.global_position).distance_to(life.here) < SEEN_FROM:
			return true
	return false


func _say() -> void:
	if not Net.connected or life.world.remotes.is_empty() or not _anybody_near():
		_told_any = false
		return
	var rows := rows_of_mine()
	# That there are none is said once, for those who still draw one.
	if rows.is_empty() and not _told_any and _ask_left <= 0.0:
		return
	_told_any = not rows.is_empty()
	var packet := {"op": "ow_dogs", "t": "ow_dogs", "d": rows}
	var stick: Node3D = life.crew.stick
	if is_instance_valid(stick) and stick.by == null and stick.visible:
		packet["st"] = [snappedf(stick.position.x, 0.01), snappedf(stick.position.y, 0.01), snappedf(stick.position.z, 0.01), snappedf(stick.rotation.y, 0.01)]
	if _ask_left > 0.0:
		packet["ask"] = _ask
	Net.send(packet)


func rows_of_mine() -> Array:
	var near: Array = life.pack.filter(func(dog: Variant) -> bool: return is_instance_valid(dog) and dog.position.distance_to(life.here) < SEEN_FROM * 0.8)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.distance_squared_to(life.here) < b.position.distance_squared_to(life.here))
	return near.slice(0, DogNet.MOST_EACH).map(func(dog: Dog) -> Array:
		var bits := (1 if dog.rig.pant > 0.3 else 0) | (2 if dog.rig.limp > 0.5 else 0) | (4 if dog.rig.shiver > 0.5 else 0) | (8 if dog.rig.shake > 0.6 else 0) | (DogNet.STICK_BIT if dog.has_stick() else 0)
		if is_instance_valid(dog.cargo):
			bits |= (int(dog.cargo.kind) + 1) << DogNet.LOAD_SHIFT
		if dog.ride and life.crew.cabin.get("moving", false):
			var spot: Vector3 = dog.ride.at
			return ["%s:%s" % [dog.coat, dog.fur], snappedf(spot.x, 0.01), snappedf(spot.y, 0.01), snappedf(spot.z, 0.01), snappedf(wrapf(dog.ride.yaw, -PI, PI), 0.01), snappedf(dog.speed, 0.1), int(dog.pose), bits | DogNet.CAB_BIT, dog.barks % 1000]
		return ["%s:%s" % [dog.coat, dog.fur], snappedf(dog.position.x, 0.01), snappedf(dog.position.y, 0.01), snappedf(dog.position.z, 0.01), snappedf(dog.rotation.y, 0.01), snappedf(dog.speed, 0.1), int(dog.pose), bits, dog.barks % 1000])


static func _is_near(row: Array, by: Vector3) -> bool:
	var at := Vector3(row[1], row[2], row[3])
	return absf(at.x) < 1.3 and absf(at.y) < 1.0 and absf(at.z) < 3.2 if int(row[7]) & DogNet.CAB_BIT else at.distance_to(by) < REACH


func accept(from: int, data: Dictionary) -> void:
	if from == Net.local_id or not life.world.remotes.has(from):
		return
	var owner: Node3D = life.world.remotes[from]
	var by: Vector3 = life.to_local(owner.global_position)
	var rows := DogNet.clean(data.get("d")).filter(func(row: Array) -> bool: return _is_near(row, by))
	var asked := DogNet.numbers(data.get("ask"), 7)
	if not asked.is_empty():
		_answer(from, asked, by)
	var stick := DogNet.numbers(data.get("st"), 4)
	if stick.is_empty() or Vector3(stick[0], stick[1], stick[2]).distance_to(by) > REACH:
		_drop_stick(from)
	else:
		var to := Vector3(stick[0], stick[1], stick[2])
		if not _sticks.has(from):
			_sticks[from] = Stick.model()
			add_child(_sticks[from])
			_sticks[from].position = to
		_sticks[from].set_meta(&"to", to)
		_sticks[from].rotation.y = stick[3]
	var dogs: Array = shown.get_or_add(from, [])
	_heard[from] = 0.0
	# The same dogs keep their bodies, whichever place in the list they have now.
	var kept: Array = []
	for row: Array in rows:
		var at := Vector3(row[1], row[2], row[3])
		var mine: GuestDog = null
		for dog: GuestDog in dogs:
			if dog.looks == row[0] and dog not in kept and (mine == null or dog.goal.distance_squared_to(at) < mine.goal.distance_squared_to(at)):
				mine = dog
		if mine == null:
			if count() - dogs.size() + kept.size() >= MOST:
				continue
			mine = GuestDog.new(row[0])
			mine.position = by if int(row[7]) & DogNet.CAB_BIT else at
			mine.rotation.y = row[4]
			mine.visible = not int(row[7]) & DogNet.CAB_BIT
			mine.owner_id = from
			mine.person = owner
			add_child(mine)
		mine.follow(row)
		kept.append(mine)
	for dog: GuestDog in dogs:
		if dog not in kept:
			dog.queue_free()
	shown[from] = kept


func count() -> int:
	var all := 0
	for dogs: Array in shown.values():
		all += dogs.size()
	return all


func _forget(peer: int) -> void:
	for dog: GuestDog in shown.get(peer, []):
		dog.queue_free()
	shown.erase(peer)
	_drop_stick(peer)
	_heard.erase(peer)
