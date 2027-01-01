extends "res://tools/qa_dog_ties_net.gd"
## The dogs of a friend on a pod, on a real world server. First both ride in one pod, and the friend's
## game says of its dogs what this one says of its own. Then the friend rides off alone.
## godot --headless --path godot res://tools/qa_dog_pods_net.tscn -- --no-signin --server

const Rails := preload("res://scripts/tunnel_transit/tunnel_transit.gd")
const Sites := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Desk := preload("res://scripts/tunnel_transit/transit_desk.gd")
const SKIP := 0.45

var net: Rails
var _echoes := false
var _watched := false
var _was: Dictionary[int, Vector3] = {}
var _by: Node3D
var _own_said := 0
var seen := {}


func _ready() -> void:
	process_priority = 1000
	await super()


func _their_dog() -> void:
	net = p.tunnel_transit
	friend.link.received.connect(func(_from: ENetPacketPeer, data: Dictionary, _sure: bool) -> void:
		if data.get("op") == "ow_dogs" and data.get("d", []) is Array and not data["d"].is_empty():
			if int(data["d"][0][7]) & DogNet.CAB_BIT:
				_own_said += 1
			if _echoes:
				say_dogs(data["d"]))
	await _together()
	await _alone()


func _my_dog() -> void:
	pass


func _their_stick() -> void:
	pass


func _my_stick() -> void:
	pass


func begin() -> void:
	_was.clear()
	_watched = true
	seen = {"frames": 0, "rides": 0, "skips": 0, "worst": 0.0, "outside": 0, "hidden": 0}


# On every drawn frame, after everybody has moved.
func _process(delta: float) -> void:
	if not _watched:
		return
	var dogs: Array = w.guests.shown.get(friend.id, [])
	var body: Node3D = p.remotes.get(friend.id)
	seen["frames"] += 1
	for dog: Node3D in dogs:
		var pod: Node3D = dog.pod
		if pod != _by:
			_was.clear()
			_by = pod
		var at: Vector3 = pod.get_global_transform_interpolated().affine_inverse() * dog.global_position if pod else p.zone.to_local(dog.global_position)
		var who := dog.get_instance_id()
		if _was.has(who):
			var step := at.distance_to(_was[who])
			seen["worst"] = maxf(seen["worst"], step)
			seen["skips"] += int(step > maxf(SKIP, delta * 14.0))
		_was[who] = at
		seen["hidden"] += int(not dog.visible)
		if body and body.pod and net.open_end(body.pod) == 0.0:
			var spot: Vector3 = body.pod.get_global_transform_interpolated().affine_inverse() * dog.global_position
			seen["rides"] += 1
			seen["outside"] += int(absf(spot.x) > 1.15 or absf(spot.z) > 3.0 or absf(spot.y) > 0.3)


func _own(breed: String, at: Vector3, soul: int) -> Dog:
	var dog := Dog.new()
	dog.soul = soul
	dog.order = Dog.Order.FOLLOW
	dog.setup(w, breed, at, 0.0)
	w.add_child(dog)
	w._take_on(dog)
	return dog


func _together() -> void:
	var i := Sites.by_id("trail_camp")
	var bay := Sites.bay_of(i, true)
	place(bay * Vector3(0, 0.05, -0.4))
	friend.at = bay * Vector3(0.7, 0.05, -0.6)
	await ticks(90)
	_own("lab", bay * Vector3(-1.0, 0.03, -1.6), 7)
	_own("terrier", bay * Vector3(1.0, 0.03, -1.8), 8)
	_echoes = true
	ok("the friend's dogs are there", await wait_for(func() -> bool: return w.guests.shown.get(friend.id, []).size() == 2))
	await ticks(40)
	begin()
	friend.link.send({"op": "ow_pod", "i": i, "hub": true}, true)
	await ticks(4)
	ok("both board", net.board(i, true))
	ok("and ride", await wait_for(func() -> bool: return net.leg == Rails.Leg.RIDING, 12.0))
	await wait_for(func() -> bool:
		if p.remotes.has(friend.id) and p.remotes[friend.id].pod:
			friend.at = _server.zone.to_local(_server._by_id[friend.id]["body"].global_position)
		return net.leg == Rails.Leg.NONE, 25.0)
	await ticks(90)
	_watched = false
	ok("this game says where in the pod its dogs are", _own_said > 10, _own_said)
	ok("the friend's dogs are in the pod for the whole ride", seen["rides"] > 100 and seen["outside"] == 0 and seen["hidden"] == 0, seen)
	ok("without a skip, in and out as well", seen["skips"] == 0, seen)
	_echoes = false
	w.load_state({})
	say_dogs([])
	await ticks(30)


func _alone() -> void:
	var i := Sites.by_id("trail_camp")
	var bay := Sites.bay_of(i, false)
	place(bay * Vector3(1.6, 0.05, -2.5))
	friend.at = bay * Vector3(0, 0.05, -0.4)
	await ticks(200)
	var rest := Vector3(0.34, 0.03, 0.4)
	var docked := Sites.docked(i, false)
	var there := row(docked * rest)
	await keep_telling(1.0, [there])
	begin()
	friend.link.send({"op": "ow_pod", "i": i, "hub": false}, true)
	var left := await keep_telling(12.0, [there], {}, func() -> bool: return net.runs.has(i) and net.runs[i]["phase"] == Desk.Phase.RUN and net.runs[i]["steps"] >= 2)
	ok("the friend rides off", left, net.runs)
	# Their own game is a little later with it than this one.
	await keep_telling(0.25, [there])
	var inside := row(rest, DogNet.CAB_BIT)
	await keep_telling(25.0, [inside], {}, func() -> bool: return not net.runs.has(i))
	await keep_telling(0.3, [inside])
	friend.at = Sites.arrival_of(i, true, 0)
	await keep_telling(1.0, [row(Sites.docked(i, true) * rest)])
	_watched = false
	ok("their dog goes off with the pod", seen["rides"] > 100 and seen["outside"] == 0, seen)
	ok("without a skip", seen["skips"] == 0, seen)
	# A game that has the dog ride in nothing at all.
	say_dogs([])
	friend.at = Sites.bay_of(i, false) * Vector3(0.6, 0.05, -2.0)
	await ticks(90)
	await keep_telling(0.6, [inside])
	ok("one that rides in no pod is not drawn", w.guests.shown.get(friend.id, []).all(func(dog: Node3D) -> bool: return not dog.visible) and not w.guests.shown.get(friend.id, []).is_empty(), w.guests.shown)
	var beside := Sites.bay_of(i, false) * Vector3(0.8, 0.03, -1.5)
	await keep_telling(0.6, [row(beside)])
	ok("and is there again on the platform", w.guests.shown.get(friend.id, []).any(func(dog: Node3D) -> bool: return dog.visible and dog.position.distance_to(beside) < 0.3), w.guests.shown)
