extends Node
## A real world server with two guests on one machine, one who knows the Vault Hub and one
## from before it: where each arrives, how each may travel, and where each wakes up.
## godot --headless --path godot res://tools/qa_tunnel_vaults_net.tscn -- --insecure --port=7797

const Enet := preload("res://scripts/enet_link.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Pods := preload("res://scripts/tunnel_transit/transit_sites.gd")

var fails := 0
var _server: Node
var _new := Guest.new()
var _old := Guest.new()


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		for guest: Guest in [_new, _old]:
			guest.link.poll()
			if guest.id > 0 and i % 3 == 0:
				guest.pose()


func spot(guest: Guest) -> Vector3:
	return _server.zone.to_local(guest.at)


## Where the server has them.
func known(guest: Guest) -> Vector3:
	return _server.zone.to_local(_server._by_id[guest.id]["body"].global_position)


func _ready() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7797
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	_new.vaults = true
	for guest: Guest in [_new, _old]:
		guest.open(_server.port)
		for i in 240:
			await ticks(1)
			if guest.id > 0:
				break
	ok("both are welcomed", _new.id > 0 and _old.id > 0)
	ok("the server says that it has tunnels", _new.welcome.has("vaults"))
	ok("the new game arrives in the hub", Sites.inside(spot(_new)), spot(_new))
	ok("the old one in the plaza", spot(_old).distance_to(Places.arrival(1)) < 0.2, spot(_old))
	# A walk along the hub, at a run.
	for i in 60:
		_new.at += Vector3(0, 0, 0.1)
		await ticks(1)
	await ticks(6)
	ok("poses down there are believed", _new.corrected == 0 and known(_new).distance_to(spot(_new)) < 0.6, [_new.corrected, known(_new), spot(_new)])
	var mesa := Pods.by_id("red_mesa_airfield")
	var there := Pods.arrival_of(mesa, false)
	_new.at = _server.zone.to_global(Pods.bay_of(mesa, true) * Vector3(0, 0.05, -0.4))
	_server._by_id[_new.id]["body"].global_position = _new.at
	_server._by_id[_new.id]["last_pose"] = _new.at
	await ticks(6)
	_new.link.send({"op": "ow_transit", "to": "red_mesa_airfield"}, true)
	await ticks(12)
	ok("the server lets them ride to Red Mesa", _new.rides == 1 and known(_new).distance_to(there) < 0.5, known(_new))
	await ticks(180)
	ok("and still believes them after the grace", _new.corrected == 0 and known(_new).distance_to(there) < 0.5, _new.corrected)
	# Out of the pod and up the stairs, at a run.
	var way: Array[Vector3] = [Pods.bay_of(mesa, false) * Vector3(0, 0.05, -1.0), Pods.frame_of(mesa) * Vector3(0, 0.05 - Pods.DEPTH, Pods.RUN), Pods.street_of(mesa)]
	for goal in way:
		var to: Vector3 = _server.zone.to_global(goal)
		for i in 400:
			_new.at = _new.at.move_toward(to, 0.09)
			await ticks(1)
			if _new.at.distance_to(to) < 0.05:
				break
	await ticks(6)
	ok("the stairs up to the street are believed", _new.corrected == 0 and known(_new).distance_to(Pods.street_of(mesa)) < 0.6, [_new.corrected, known(_new)])
	_new.link.send({"op": "ow_travel", "id": "town_hub"}, true)
	_new.link.send({"op": "ow_transit", "to": "vault_hub"}, true)
	await ticks(12)
	ok("no jump from up here, by the map or by a pod out of reach", known(_new).distance_to(Pods.street_of(mesa)) < 0.6, known(_new))
	_old.link.send({"op": "ow_travel", "id": "desert_pad"}, true)
	await ticks(12)
	var point: Vector2 = load("res://scripts/world_regions.gd").waypoint_by_id("desert_pad")["at"]
	ok("the old game still travels by map", Vector2(known(_old).x, known(_old).z).distance_to(point) < 3.0, known(_old))
	await _wake(_new, {}, func(at: Vector3) -> bool: return Sites.inside(at), "in the hub")
	await _wake(_new, {"op": "ow_home", "kind": "base", "i": 1, "of": 3}, func(at: Vector3) -> bool: return at.distance_to(Sites.yard_of(1, 0)) < 0.5, "in the yard they named")
	var camp := Places.stand([&"camp", 24.0, 0.0])
	await _wake(_new, {"op": "ow_home", "kind": "camp", "i": 0, "of": 2, "p": WorldNet.pack_vec3(camp)}, func(at: Vector3) -> bool: return at.distance_to(camp) < 2.0, "beside their camp")
	await _wake(_old, {}, func(at: Vector3) -> bool: return at.distance_to(Places.arrival(1)) < 0.5, "in the plaza, as an old game always did")
	_new.close()
	_old.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _wake(guest: Guest, wish: Dictionary, there: Callable, words: String) -> void:
	guest.woke = false
	var rec: Dictionary = _server._by_id[guest.id]
	rec["health"] = 0.0
	rec["downed"] = true
	rec["down_left"] = WorldNet.DOWNED_RESPAWN if not wish.is_empty() else 2.0
	if not wish.is_empty():
		guest.link.send(wish, true)
		await ticks(12)
		ok("there is time to choose", float(rec["down_left"]) > 4.0, rec["down_left"])
		rec["down_left"] = 0.1
	for i in 240:
		await ticks(1)
		if guest.woke:
			break
	await ticks(12)
	ok("wakes up %s" % words, guest.woke and there.call(spot(guest)) and there.call(known(guest)), [spot(guest), known(guest)])


class Guest:
	var link := Enet.new()
	var vaults := false
	var id := 0
	var at := Vector3.ZERO
	var welcome: Dictionary = {}
	var rides := 0
	var corrected := 0
	var woke := false

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			var hello := {"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}}
			if vaults:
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
		match String(data.get("op", "")):
			"welcome":
				welcome = data
				id = int(data.get("id", 0))
				at = WorldNet.vec3(data.get("spawn"))
			"ow_transit":
				rides += 1
				at = Pods.arrival_of(Pods.by_id(data["to"]), false, int(data["seat"])) + Vector3.UP * Boot.PLANET_RADIUS
			"travel":
				if int(data["id"]) == id:
					at = WorldNet.vec3(data["p"])
			"respawn":
				at = WorldNet.vec3(data["p"])
				woke = true
			"correct":
				corrected += 1
				at = WorldNet.vec3(data["p"])
