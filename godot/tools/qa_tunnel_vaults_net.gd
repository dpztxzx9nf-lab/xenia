extends Node
## A real world server with two guests on one machine, one who knows the Vault Hub and one
## from before it: where each arrives, how each may travel, and where each wakes up.
## godot --headless --path godot res://tools/qa_tunnel_vaults_net.tscn -- --insecure --port=7797

const Hideouts := preload("res://scripts/hideouts/hideout_sites.gd")
const Enet := preload("res://scripts/enet_link.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Pods := preload("res://scripts/tunnel_transit/transit_sites.gd")
const Route := preload("res://scripts/tunnel_transit/transit_route.gd")
const Cabin := preload("res://scripts/tunnel_transit/transit_cabin.gd")
const Desk := preload("res://scripts/tunnel_transit/transit_desk.gd")

var fails := 0
var _server: Node
var _new := Guest.new()
var _old := Guest.new()
var _more: Array[Guest] = []


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		for guest: Guest in [_new, _old] + _more:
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
	await _share_a_pod()
	await _crowd()
	await _wake(_new, {}, func(at: Vector3) -> bool: return Sites.inside(at), "in the hub")
	var camp := Places.stand([&"camp", 24.0, 0.0])
	await _wake(_new, {"op": "ow_home", "kind": "camp", "i": 0, "of": 2, "p": WorldNet.pack_vec3(camp)}, func(at: Vector3) -> bool: return at.distance_to(camp) < 2.0, "beside their camp")
	await _wake(_new, {"op": "ow_home", "kind": "hideout", "i": 0, "of": 2}, func(at: Vector3) -> bool: return at.distance_to(Hideouts.wake_of(0)) < 0.6, "in their hideout")
	await _wake(_old, {}, func(at: Vector3) -> bool: return at.distance_to(Places.arrival(1)) < 0.5, "in the plaza, as an old game always did")
	_new.close()
	_old.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _put(guest: Guest, at: Vector3) -> void:
	guest.at = _server.zone.to_global(at)
	_server._by_id[guest.id]["body"].global_position = guest.at
	_server._by_id[guest.id]["last_pose"] = guest.at


## Two board the same pod, both games are told so, both are taken the whole way by the server, and
## both step out at the other end.
func _share_a_pod() -> void:
	var i := Pods.by_id("main_town")
	ok("the server says that its pods are shared", _new.welcome.has("pods"))
	for k in 2:
		_put([_new, _old][k], Pods.bay_of(i, true) * Vector3(0.6 * k, 0.05, -0.4))
	await ticks(6)
	for guest: Guest in [_new, _old]:
		guest.link.send({"op": "ow_pod", "i": i, "hub": true}, true)
		await ticks(4)
	await ticks(12)
	for guest: Guest in [_new, _old]:
		var told := Desk.read(guest.pods)
		ok("a game is told of both riders", told.has(i) and told[i]["hub"].has(_new.id) and told[i]["hub"].has(_old.id) and told[i]["hub"][_new.id] != told[i]["hub"][_old.id], guest.pods)
	var under := 0
	var together := 0.0
	var ridden := 0
	var inside := 0.0
	_new.cab = [0.6, 1.82, 1.57, 2]  # Sits at the far end. The other one is from before that could be done.
	for step in 1200:
		await ticks(1)
		for guest: Guest in [_new, _old]:
			guest.at = _server._by_id[guest.id]["body"].global_position  # As the pod shows them in their own game.
		if _server.tunnel_transit.desk.runs.is_empty():
			break
		if _server._by_id[_new.id].get("in_pod", false):
			ridden += 1
			together = maxf(together, known(_new).distance_to(known(_old)))
			var run: Dictionary = _server.tunnel_transit.desk.runs[i]
			if ridden > 20:
				inside = maxf(inside, (Route.at(i, true, Desk.metres(i, run["age"])).affine_inverse() * known(_new)).distance_to(Cabin.place(Vector2(0.6, 1.82))))
			under += int(Sites.inside(known(_new)) or Pods.inside(known(_new)) >= 0)
	ok("they ride side by side the whole way", ridden > 300 and together < 3.5, [ridden, together])
	ok("one of them on a bench, and the server knows where", inside < 0.05, inside)
	ok("and tells the other", _old.players.any(func(row: Dictionary) -> bool: return int(row["id"]) == _new.id and Cabin.read(row.get("cab")).get("sit") == Cabin.Sit.SITS))
	ok("through the land between the two", under < ridden * 0.7, [under, ridden])
	await ticks(12)
	for guest: Guest in [_new, _old]:
		ok("and steps out at the station", Pods.in_pod(i, false, known(guest)), known(guest))
	ok("each where they were in the pod", (Pods.docked(i, false).affine_inverse() * known(_new)).distance_to(Cabin.place(Vector2(0.6, 1.82))) < 0.3, Pods.docked(i, false).affine_inverse() * known(_new))
	_new.cab = []
	# A slow game still shows its player far down the tunnel when the pod has come in.
	_new.link.send({"op": "ow_pod", "i": i, "hub": false}, true)
	var behind := _server.zone.to_global(Route.at(i, true, 700.0).origin) as Vector3
	var rode := false
	for step in 1200:
		await ticks(1)
		if _server._by_id[_new.id].get("in_pod", false):
			rode = true
			_new.at = behind
			_old.at = _server._by_id[_old.id]["body"].global_position
		elif rode:
			break
	await ticks(200)  # Past the grace for a jump.
	ok("a slow game does not leave its player in the tunnel", rode and Pods.in_pod(i, true, known(_new)) and _new.corrected == 0, [known(_new), _new.corrected])
	var shown := Vector3.INF
	for row: Dictionary in _old.players:
		if int(row["id"]) == _new.id:
			shown = _server.zone.to_local(WorldNet.vec3(row["p"]))
	ok("nor show them there to anybody else", Pods.in_pod(i, true, shown), shown)
	_new.at = _server.zone.to_global(Pods.arrival_of(i, true))
	await ticks(12)
	_new.at += Vector3(0, 0, 0.5)
	await ticks(12)
	ok("and believes it again once it is there", known(_new).distance_to(spot(_new)) < 0.3 and _new.corrected == 0, known(_new))
	_put(_new, Pods.bay_of(i, false) * Vector3(0, 0.05, -0.4))
	await ticks(6)
	# The next one leaves without somebody who got off again.
	_new.link.send({"op": "ow_pod", "i": i, "hub": false}, true)
	await ticks(6)
	_new.link.send({"op": "ow_pod", "off": 1}, true)
	await ticks(30)
	ok("whoever gets off in time stays", _server.tunnel_transit.desk.ride_of(_new.id).is_empty())
	for bad: Dictionary in [{}, {"i": 99, "hub": true}, {"i": "x", "hub": 1}, {"i": -1}, {"i": i + 1, "hub": false}]:
		var row := bad.duplicate()
		row["op"] = "ow_pod"
		_new.link.send(row, true)
	await ticks(12)
	ok("nonsense boards nobody", _server.tunnel_transit.desk.runs.is_empty(), _server.tunnel_transit.desk.runs)


## Nine at one end and one at the other, all in the same moment. Then two groups that meet, one
## player who drops out on the way, and one who goes down.
func _crowd() -> void:
	var i := Pods.by_id("main_town")
	var desk: RefCounted = _server.tunnel_transit.desk
	for k in 8:
		var guest := Guest.new()
		_more.append(guest)
		guest.vaults = true
		guest.open(_server.port)
	for step in 600:
		await ticks(1)
		if _more.all(func(guest: Guest) -> bool: return guest.id > 0):
			break
	var all: Array[Guest] = [_new]
	all.append_array(_more)
	ok("ten are in the world", _server._by_id.size() == 10, _server._by_id.size())
	for k in all.size():
		_put(all[k], Pods.bay_of(i, true) * Vector3(0.1 * k, 0.05, -0.4))
	_put(_old, Pods.bay_of(i, false) * Vector3(0, 0.05, -0.4))
	await ticks(6)
	var fixes := {}
	for guest: Guest in all + [_old]:
		fixes[guest] = guest.corrected
		guest.link.send({"op": "ow_pod", "i": i, "hub": guest != _old}, true)
	await ticks(12)
	var on := all.filter(func(guest: Guest) -> bool: return not desk.ride_of(guest.id).is_empty())
	var off := all.filter(func(guest: Guest) -> bool: return desk.ride_of(guest.id).is_empty())
	ok("seven of the nine get in", on.size() == 7 and off.size() == 2, on.size())
	ok("and the one at the other end, in the other pod", desk.runs[i]["stop"].keys() == [_old.id], desk.runs)
	await ticks(60)
	ok("both pods leave together", desk.runs[i]["phase"] == Desk.Phase.RUN)
	var stays := off.all(func(guest: Guest) -> bool: return not _server._by_id[guest.id].get("in_pod", false) and known(guest).distance_to(spot(guest)) < 0.3)
	ok("the two who did not fit stay where they are", stays)
	# One loses the connection, one goes down.
	var lost: Guest = on[1]
	var hurt: Guest = on[2]
	lost.close()
	_more.erase(lost)
	on.erase(lost)
	_server._by_id[hurt.id]["downed"] = true
	_server._by_id[hurt.id]["down_left"] = 999.0
	await ticks(30)
	hurt.at = _server._by_id[hurt.id]["body"].global_position
	on.erase(hurt)
	ok("whoever drops out leaves their place", not desk.runs[i]["hub"].has(lost.id) and not _server._by_id.has(lost.id), desk.runs)
	ok("whoever goes down lies on the platform ahead", known(hurt).distance_to(Pods.platform_of(i, false, hurt.id)) < 0.6, known(hurt))
	var riders: Array[Guest] = [_old]
	riders.append_array(on)
	while desk.runs.has(i):
		await ticks(1)
		for guest in riders:
			guest.at = _server._by_id[guest.id]["body"].global_position
	await ticks(6)
	ok("the other five come in at the station, the one from there in the hub", on.all(func(guest: Guest) -> bool: return Pods.in_pod(i, false, known(guest))) and Pods.in_pod(i, true, known(_old)))
	var riding: Array[Guest] = [_old]
	riding.append_array(on + off)
	ok("nobody was put right by the server on the way", riding.all(func(guest: Guest) -> bool: return guest.corrected == fixes[guest]), riding.map(func(guest: Guest) -> int: return guest.corrected - fixes[guest]))
	# The two in the hub take the next one. Nobody at either end has stepped out yet.
	for guest: Guest in off:
		guest.link.send({"op": "ow_pod", "i": i, "hub": true}, true)
	await ticks(90)
	ok("the next pod waits until they are out", desk.runs[i]["phase"] == Desk.Phase.BOARDING and desk.runs[i]["hub"].size() == 2, desk.runs)
	for k in on.size():
		on[k].at = _server.zone.to_global(Pods.bay_of(i, false) * Vector3(0.7 * k - 1.4, 0.05, -8.0))
	_old.at = _server.zone.to_global(Pods.bay_of(i, true) * Vector3(0, 0.05, 1.6))
	await ticks(60 * 5)
	ok("it leaves with those two, and takes nobody back", desk.runs[i]["phase"] == Desk.Phase.RUN and desk.runs[i]["hub"].size() == 2 and desk.runs[i]["stop"].is_empty(), desk.runs)
	# A zombie that stands where the pods drive.
	var beast := CharacterBody3D.new()
	_server.zone.add_child(beast)
	beast.global_position = _server.zone.to_global(Pods.arrival_of(i, false))
	_server.tunnel_transit._clear_tracks([beast])
	ok("nothing stands in their way", not Pods.on_track(i, false, _server.zone.to_local(beast.global_position)))
	beast.queue_free()
	riders.assign(off)
	while desk.runs.has(i):
		await ticks(1)
		for guest in riders:
			guest.at = _server._by_id[guest.id]["body"].global_position
	await ticks(12)
	ok("and they come in too", riders.all(func(guest: Guest) -> bool: return Pods.in_pod(i, false, known(guest))))
	for guest in _more:
		guest.close()
	_more.clear()
	_put(_new, Pods.bay_of(i, true) * Vector3(0, 0.05, -2.0))
	await ticks(30)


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
	var pods: Variant = []
	var players: Array = []
	var cab: Array = []  # Where they have walked to in their pod.

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			var hello := {"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}}
			if vaults:
				hello["vaults"] = 1
			link.send(hello, true))
		link.received.connect(_on_packet)
		link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe())

	func pose() -> void:
		link.send({"op": "pose", "p": [at.x, at.y, at.z], "q": [0, 0, 0, 1], "s": 0.0}.merged({} if cab.is_empty() else {"cab": cab}), false)

	func close() -> void:
		if link.peer:
			link.peer.peer_disconnect_now()
		for i in 6:
			link.poll()
		link.close()

	func _on_packet(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
		if data.get("ow") is Dictionary and data["ow"].has("pods"):
			pods = data["ow"]["pods"]
			players = data["players"]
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
