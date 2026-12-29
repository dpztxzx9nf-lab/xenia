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
		var said := int(row[8])
		if barks >= 0 and said != barks:
			rig.lunge = maxf(rig.lunge, 0.16)
			voice("bark")
		barks = said

	func step(delta: float, out: Vector3, view: Vector3) -> void:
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
			dog.step(delta, dog.position - life.here, life.player_view())
	_wait -= delta
	if _wait <= 0.0:
		_wait = SAY_EVERY
		_say()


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
	if rows.is_empty() and not _told_any:
		return
	_told_any = not rows.is_empty()
	Net.send({"op": "ow_dogs", "t": "ow_dogs", "d": rows})


func rows_of_mine() -> Array:
	var near: Array = life.pack.filter(func(dog: Variant) -> bool: return is_instance_valid(dog) and dog.position.distance_to(life.here) < SEEN_FROM * 0.8)
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.position.distance_squared_to(life.here) < b.position.distance_squared_to(life.here))
	return near.slice(0, DogNet.MOST_EACH).map(func(dog: Dog) -> Array:
		var bits := (1 if dog.rig.pant > 0.3 else 0) | (2 if dog.rig.limp > 0.5 else 0) | (4 if dog.rig.shiver > 0.5 else 0) | (8 if dog.rig.shake > 0.6 else 0)
		return ["%s:%s" % [dog.coat, dog.fur], snappedf(dog.position.x, 0.01), snappedf(dog.position.y, 0.01), snappedf(dog.position.z, 0.01), snappedf(dog.rotation.y, 0.01), snappedf(dog.speed, 0.1), int(dog.pose), bits, dog.barks % 1000])


func accept(from: int, data: Dictionary) -> void:
	if from == Net.local_id or not life.world.remotes.has(from):
		return
	var owner: Node3D = life.world.remotes[from]
	var by: Vector3 = life.to_local(owner.global_position)
	var rows := DogNet.clean(data.get("d")).filter(func(row: Array) -> bool: return Vector3(row[1], row[2], row[3]).distance_to(by) < REACH)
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
			mine.position = at
			mine.rotation.y = row[4]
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
	_heard.erase(peer)
