extends Node
## A real world server with two guests who go underground together: one down a ladder and along the
## storm main on foot, the other in at the far end. Nobody is moved by anything but their own feet.
## godot --headless --path godot res://tools/qa_storm_drains_net.tscn -- --insecure --port=7798

const Enet := preload("res://scripts/enet_link.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/storm_drains/drain_sites.gd")
const PACE := 5.0

var fails := 0
var _server: Node
var _guests: Array[Guest] = [Guest.new(), Guest.new()]


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		for guest in _guests:
			guest.link.poll()
			if guest.id > 0 and i % 3 == 0:
				guest.pose()


func spot(guest: Guest) -> Vector3:
	return _server.zone.to_local(guest.at)


## Where the server has them.
func known(guest: Guest) -> Vector3:
	return _server.zone.to_local(_server._by_id[guest.id]["body"].global_position)


func stand(guest: Guest, at: Vector3) -> void:
	guest.at = _server.zone.to_global(at)
	_server._by_id[guest.id]["body"].global_position = guest.at
	_server._by_id[guest.id]["last_pose"] = guest.at


func walk(guest: Guest, to: Vector3) -> void:
	for t in 1200:
		if spot(guest).distance_to(to) < 0.1:
			return
		guest.at = _server.zone.to_global(spot(guest).move_toward(to, PACE / 60.0))
		await ticks(1)


func _ready() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7798
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	for guest in _guests:
		guest.open(_server.port)
		for i in 240:
			await ticks(1)
			if guest.id > 0:
				break
	ok("both are welcomed", _guests.all(func(guest: Guest) -> bool: return guest.id > 0))
	var one := _guests[0]
	var two := _guests[1]
	var lid: Dictionary = Sites.ways().filter(func(way: Dictionary) -> bool: return way["id"] == "kelp_bay_city_0")[0]
	var street: Vector3 = lid["street"].origin
	var origin: Vector3 = Sites.areas()[&"kelp_bay_city"]["origin"]
	var foot: Vector3 = origin + lid["frame"] * Vector3(0, 0.03, -Sites.SHAFT.z * 0.5)
	stand(one, street + Vector3.UP * 0.2)
	stand(two, Sites.stand_in(&"kc_n") + Vector3.UP * 0.03)
	await ticks(30)
	for guest in _guests:
		guest.corrected = 0
		guest.moved = 0
	# What a game from before this asks for. Nothing answers it any more.
	var was := known(one)
	one.link.send({"op": "ow_drain", "to": "kelp_bay_city_3", "way": 3, "down": true}, true)
	await ticks(20)
	ok("asking to be taken somewhere moves nobody", known(one).distance_to(was) < 0.5 and one.moved == 0, known(one) - was)
	await walk(one, foot)
	ok("down the ladder, the server is right behind", known(one).distance_to(foot) < 1.0 and Sites.inside(known(one)), known(one) - foot)
	var middle := Sites.stand_in(&"kc_mid") + Vector3.UP * 0.03
	var half: float = Sites.Plan.ROOMS[&"kc_mid"]["half"]
	await walk(one, foot + lid["frame"].basis.z * 1.6)
	await walk(one, middle)
	var steps := 0
	# They walk towards each other through the valve chamber, along the edge of the water.
	var goal := Sites.stand_in(&"kc_valves") + Vector3.UP * 0.03
	var aside := Vector3(1.9, 0, 0)
	await walk(one, middle + aside + Vector3(0, 0, -half))
	await walk(two, Sites.stand_in(&"kc_n") + aside + Vector3.UP * 0.03)
	while steps < 1500 and (spot(one).distance_to(goal + aside) > 0.1 or spot(two).distance_to(goal + aside - Vector3(0, 0, 2)) > 0.1):
		one.at = _server.zone.to_global(spot(one).move_toward(goal + aside, PACE / 60.0))
		two.at = _server.zone.to_global(spot(two).move_toward(goal + aside - Vector3(0, 0, 2), PACE / 60.0))
		steps += 1
		await ticks(1)
	await ticks(20)
	ok("they meet halfway on foot", known(one).distance_to(goal + aside) < 0.6 and known(two).distance_to(goal + aside - Vector3(0, 0, 2)) < 0.6, [known(one) - goal, known(two) - goal])
	ok("nobody was pulled back or carried on the way", _guests.all(func(guest: Guest) -> bool: return guest.corrected == 0 and guest.moved == 0), _guests.map(func(guest: Guest) -> Array: return [guest.corrected, guest.moved]))
	for pair: Array in [[one, two], [two, one]]:
		var seen := {}
		for row: Dictionary in pair[0].players:
			if int(row.get("id", 0)) == pair[1].id:
				seen = row
		ok("one sees the other down there", not seen.is_empty() and WorldNet.vec3(seen["p"]).distance_to(pair[1].at) < 1.0, seen.get("p"))
	ok("the infected of the storm main are the server's", not _server.drains.infected.held.is_empty(), _server.drains.infected.held.size())
	for guest in _guests:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


class Guest:
	var link := Enet.new()
	var id := 0
	var at := Vector3.ZERO
	var welcome: Dictionary = {}
	var corrected := 0
	var moved := 0
	var zombies := {}
	var players: Array = []

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			var hello := {"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}}
			hello["vaults"] = 1
			link.send(hello, true))
		link.received.connect(_on_packet)
		link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe())

	func pose() -> void:
		link.send({"op": "pose", "p": [at.x, at.y, at.z], "q": [0, 0, 0, 1], "s": 0.0}, false)

	func close() -> void:
		if link.peer:
			link.peer.peer_disconnect_now()
		for i in 6:
			link.poll()
		link.close()

	func _on_packet(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
		if data.get("players") is Array:
			players = data["players"]
		match String(data.get("op", "")):
			"welcome":
				welcome = data
				id = int(data.get("id", 0))
				at = WorldNet.vec3(data.get("spawn"))
			"travel":
				if int(data["id"]) == id:
					moved += 1
					at = WorldNet.vec3(data["p"])
			"respawn":
				at = WorldNet.vec3(data["p"])
				moved += 1
			"correct":
				corrected += 1
				at = WorldNet.vec3(data["p"])
