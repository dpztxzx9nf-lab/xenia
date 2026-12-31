extends "res://tools/qa_raids_play.gd"
## Two players and their dogs on a real world server: this game pets the dog of the other and throws
## its stick, the other pets a dog of this game, and each sees what the other's dogs carry.
## godot --headless --path godot res://tools/qa_dog_ties_net.tscn -- --no-signin --server

const Dog := preload("res://scripts/wildlife/companion_dog.gd")
const DogNet := preload("res://scripts/wildlife/dog_net.gd")
const Poses := preload("res://scripts/wildlife/dog_poses.gd")
const WildSave := preload("res://scripts/wildlife/wildlife_save.gd")
const WILD := "user://qa_dog_ties_net.json"

var w: Node3D
var heard: Array[Dictionary] = []
var hand := {}  # What the friend's body does, besides standing there.


func _files() -> Array[String]:
	return super._files() + ([WILD] as Array[String])


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Climate.hold(1.4)  # A mild day, whatever the date.
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	Book.path = RIVALS
	WildSave.path = WILD
	await _join_server()
	for pack in _server._packs:
		pack["rest"] = 1e9
	friend.link.received.connect(func(_from: ENetPacketPeer, data: Dictionary, _sure: bool) -> void:
		if data.get("op") in ["ow_dogs", "pose", "state", "snap"] or data.get("t") in ["ow_dogs", "state"]:
			heard.append(data))
	w = p.wildlife
	w.load_state({})
	for one: Node3D in w.strays:
		one.queue_free()
	w.strays.clear()
	w._loose = false
	var spot: Vector3 = Places.stand([&"camp", 0.0, 45.0])
	place(spot)
	await ticks(60)
	friend.at = land(w.here + Vector3(3.2, 0, 0))
	ok("each sees the other", await wait_for(func() -> bool: return p.remotes.has(friend.id) and w.guests._anybody_near()))
	await _their_dog()
	await _my_dog()
	await _their_stick()
	await _my_stick()
	friend = null
	p.queue_free()
	await get_tree().physics_frame
	_clean_up()
	print("%s  qa_dog_ties_net  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func land(at: Vector3) -> Vector3:
	return Vector3(at.x, Places.height_at(at.x, at.z), at.z)


func say_dogs(rows: Array, more := {}) -> void:
	friend.link.send({"op": "ow_dogs", "t": "ow_dogs", "d": rows}.merged(more), false)


## Let the friend's game say this of its dogs again and again, as it does.
func keep_telling(seconds: float, rows: Array, more := {}, until := Callable()) -> bool:
	for i in ceili(seconds * 60.0):
		if i % 8 == 0:
			say_dogs(rows, more)
		await ticks(1)
		if until.is_valid() and until.call():
			return true
	return not until.is_valid()


func row(at: Vector3, bits := 0) -> Array:
	return ["lab:yellow", at.x, at.y, at.z, 0.0, 0.0, int(Poses.Pose.STAND), bits, 0]


func asks() -> Array:
	return heard.filter(func(data: Dictionary) -> bool: return data.has("ask")).map(func(data: Dictionary) -> Array: return data["ask"])


func _their_dog() -> void:
	var at := land(w.here + Vector3(1.2, 0, 0.2))
	await keep_telling(1.0, [row(at, (4 + 1) << DogNet.LOAD_SHIFT)])
	var dogs: Array = w.guests.shown.get(friend.id, [])
	ok("the dog of a friend is there, with something in its mouth", dogs.size() == 1 and dogs[0]._mouth != null, dogs)
	if dogs.is_empty():
		return
	await Facing.at(p, dogs[0].global_transform * dogs[0].bulk().get_center())
	await keep_telling(0.4, [row(at)])
	ok("it can be petted, and is known to be theirs", "Pet the" in w.offered(), w.offered())
	Input.action_press("interact")
	await keep_telling(2.0, [row(at)])
	ok("the player is down beside it", w.crew.hands.busy() and p.player.net_crouching and p.player.humanoid.actions.kind == "pet", [w.crew.hands.busy(), p.player.humanoid.actions.kind])
	var asked := asks()
	Input.action_release("interact")
	ok("the friend's game is asked, by way of the server", not asked.is_empty() and int(asked[-1][0]) == friend.id and int(asked[-1][1]) == DogNet.Ask.PET, asked.slice(-1))
	await keep_telling(1.2, [row(at)])
	ok("letting go ends it", not w.crew.hands.busy() and not p.player.kneeling)
	# Its person leaves while the hand is on it.
	await Facing.at(p, dogs[0].global_transform * dogs[0].bulk().get_center())
	Input.action_press("interact")
	var down := await keep_telling(2.0, [row(at)], {}, func() -> bool: return p.player.kneeling)
	w.guests._forget(friend.id)
	await ticks(20)
	ok("a dog that is gone all at once leaves nobody on their knees", down and not p.player.kneeling and not w.crew.hands.busy() and not p.player.humanoid.actions.touch.is_finite(), [down, p.player.kneeling])
	Input.action_release("interact")
	say_dogs([])
	await ticks(20)


func _my_dog() -> void:
	var dog := Dog.new()
	dog.soul = 7
	dog.order = Dog.Order.STAY
	dog.setup(w, "shepherd", land(w.here + Vector3(2.2, 0, 0.6)), 0.0)
	dog.bond = 0.6
	w.add_child(dog)
	w._take_on(dog)
	var ask := func(n: int) -> Dictionary: return {"ask": [Net.local_id, int(DogNet.Ask.PET), dog.position.x, dog.position.y, dog.position.z, 0.0, n]}
	var glad := await keep_telling(3.0, [], ask.call(1), func() -> bool: return dog.pose == Dog.Pose.HAPPY)
	ok("a friend's hand gladdens a dog of ours", glad, dog.pose)
	ok("and they are shown so", await wait_for(func() -> bool: return heard.any(func(data: Dictionary) -> bool: return data.get("d", []) is Array and not data.get("d", []).is_empty() and data["d"][0] is Array and int(data["d"][0][6]) == Dog.Pose.HAPPY), 3.0))
	await ticks(90)
	ok("it goes on for no longer than the hand is there", dog.pose != Dog.Pose.HAPPY, dog.pose)
	# From too far off there is no hand.
	friend.at = land(w.here + Vector3(16, 0, 0))
	await ticks(60)
	ok("nobody pets it from afar", not await keep_telling(1.0, [], ask.call(2), func() -> bool: return dog.pose == Dog.Pose.HAPPY), dog.pose)
	friend.at = land(w.here + Vector3(3.2, 0, 0))
	await ticks(60)
	# How the friend is seen while they do it.
	var body: Node3D = p.remotes[friend.id]
	var spot: Vector3 = p.zone.to_global(friend.at) + p._frame
	var seen := false
	for i in 90:
		friend.link.send({"op": "pose", "p": WorldNet.pack_vec3(spot), "q": [0, 0, 0, 1], "s": 0.0, "w": "m4", "hp": 100.0, "dn": false, "fl": true, "ac": "pet", "an": 5, "cr": true}, false)
		await get_tree().physics_frame
		friend.link.poll()
		if body.humanoid.actions.kind == "pet" and body.humanoid.actions.touch.is_finite():
			seen = true
	ok("they are seen reaching down to it", seen, [body.humanoid.actions.kind, body.humanoid.actions.touch])
	dog.queue_free()
	w.load_state({})
	await ticks(10)


func _their_stick() -> void:
	var at := land(w.here + Vector3(1.0, 0, 0))
	var lies := {"st": [at.x, at.y + 0.03, at.z, 0.4]}
	var dog := row(land(w.here + Vector3(2.4, 0, 1.0)))
	await keep_telling(0.6, [dog], lies)
	ok("the stick of a friend's dog lies there", w.guests._sticks.has(friend.id))
	if not w.guests._sticks.has(friend.id):
		return
	await Facing.at(p, w.guests._sticks[friend.id].global_position)
	await keep_telling(0.4, [dog], lies)
	ok("and may be thrown", "Throw the Stick" in w.offered(), w.offered())
	heard.clear()
	Input.action_press("interact")
	await keep_telling(0.1, [dog], lies)
	Input.action_release("interact")
	await keep_telling(0.8, [dog], lies)
	ok("which its owner's game is told", asks().any(func(one: Array) -> bool: return int(one[1]) == DogNet.Ask.THROW), asks())
	say_dogs([])
	await ticks(20)


func _my_stick() -> void:
	var dog := Dog.new()
	dog.soul = 7
	dog.order = Dog.Order.FOLLOW
	dog.setup(w, "lab", land(w.here + Vector3(1.6, 0, 0.6)), 0.0)
	w.add_child(dog)
	w._take_on(dog)
	w.crew.take_stick(dog)
	w.crew.stick.put_down(land(w.here + Vector3(1.6, 0, 0)))
	heard.clear()
	ok("ours is told to friends", await wait_for(func() -> bool: return heard.any(func(data: Dictionary) -> bool: return data.has("st")), 3.0))
	var from: Vector3 = w.crew.stick.position
	await keep_telling(0.8, [], {"ask": [Net.local_id, int(DogNet.Ask.THROW), from.x, from.y, from.z, 0.0, 9]})
	ok("a friend throws it, once", is_instance_valid(w.crew.stick) and w.crew.stick.thrown == 1, w.crew.stick.thrown if is_instance_valid(w.crew.stick) else -1)
	ok("a good way", await wait_for(func() -> bool: return is_instance_valid(w.crew.stick) and w.crew.stick.position.distance_to(from) > 6.0, 4.0))
