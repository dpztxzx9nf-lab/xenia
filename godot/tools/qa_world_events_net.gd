extends Node
## The world's events on a real world server with three guests: one of everything, for all of them.
## godot --headless --path godot res://tools/qa_world_events_net.tscn -- --insecure --port=7811

const Events := preload("res://scripts/world_gen/public_world_events.gd")
const Enet := preload("res://scripts/enet_link.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const EventRules := preload("res://scripts/world_gen/event_rules.gd")

var fails := 0
var _server: Node
var _owner := Guest.new()
var _friend := Guest.new()
var _stranger := Guest.new()
var _told := {}  # Who -> what they last heard of the event.


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		for guest: Guest in [_owner, _friend, _stranger]:
			guest.link.poll()
			if guest.id > 0 and i % 3 == 0:
				guest.pose()


func rec(guest: Guest) -> Dictionary:
	return _server._by_id[guest.id]


func put(guest: Guest, spot: Vector3) -> void:
	guest.at = _server.zone.to_global(spot)
	rec(guest)["body"].global_position = guest.at
	rec(guest)["last_pose"] = guest.at


func _ready() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7811
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.link.received.connect(func(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
			if data.get("op") == "ow_job" and data.has("event"):
				_told[guest] = EventRules.checked(data.get("event")))
		guest.open(_server.port)
		for i in 240:
			await ticks(1)
			if guest.id > 0:
				break
	await ticks(12)
	ok("all three are welcomed", _owner.id > 0 and _friend.id > 0 and _stranger.id > 0)
	await _open_drop()
	await _open_wreck()
	await _put_horde_down()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func go_to(kind: int, age: float) -> int:
	var which: int = range(200, 400).filter(func(each: int) -> bool: return Events.kind_of_slot(each) == kind).front()
	_server._tick = roundi((which * Events.SLOT_SECONDS + age - Places.FIRST_CLOCK) * WorldNet.TICK_HZ)
	return which


func _open_drop() -> void:
	var rules: EventRules = _server.shared.events
	var which := go_to(Events.Kind.NIGHT_DROP, 60.0)
	await ticks(40)
	ok("everybody hears which event it is", [_owner, _friend, _stranger].all(func(guest: Guest) -> bool: return _told.get(guest, [0])[0] == which), _told.values())
	var at := Events.site_of_slot(which, Events.Kind.NIGHT_DROP)
	put(_friend, at + Vector3(0, 0, 2))
	await ticks(6)
	_friend.say("ow_job", {"do": "open", "part": 0})
	await ticks(12)
	ok("nobody opens it before it is down", rules.open == 0)
	go_to(Events.Kind.NIGHT_DROP, Events.LEAD + 5.0)
	put(_owner, at + Vector3(30, 0, 0))
	_owner.say("ow_job", {"do": "open", "part": 0})
	await ticks(12)
	ok("nor from afar", rules.open == 0)
	put(_owner, at + Vector3(2, 0, 0))
	rec(_friend)["health"] = 100.0
	rec(_friend)["downed"] = false
	await ticks(3)
	var before: int = _server.shared.drops.loot.things.size()
	for guest: Guest in [_owner, _friend]:
		guest.say("ow_job", {"do": "open", "part": 0})
	await ticks(16)
	ok("it opens once, and everybody sees it", rules.open == 1 and _told[_stranger][1] == 1 and _told[_owner][1] == 1, _told.values())
	var things: Array = _server.shared.drops.loot.things.values().slice(before)
	ok("with one lot of loot for all", things.filter(func(thing: Dictionary) -> bool: return thing["row"][0] == "gun").size() == 2 and _owner.lying.size() == _stranger.lying.size(), things.size())
	_stranger.say("ow_job", {"do": "hello"})
	_told.erase(_stranger)
	await ticks(12)
	ok("who asks later hears the same", _told.get(_stranger, []) == [which, 1, -1, 0], _told.get(_stranger))


func _open_wreck() -> void:
	var rules: EventRules = _server.shared.events
	var which := go_to(Events.Kind.CRASH_SITE, 30.0)
	await ticks(40)
	for part in 2:
		put(_owner, Events.crate_spot(which, Events.Kind.CRASH_SITE, part) + Vector3(0, 0, 1.6))
		rec(_owner)["health"] = 100.0
		rec(_owner)["downed"] = false
		await ticks(3)
		_owner.say("ow_job", {"do": "open", "part": part})
		await ticks(12)
	_owner.say("ow_job", {"do": "open", "part": 7})
	_owner.say("ow_job", {"do": "open", "part": "x"})
	await ticks(12)
	ok("both crates of the wreck open for all", rules.open == 3 and _told[_friend] == [which, 3, -1, 0], _told[_friend])


func _put_horde_down() -> void:
	var rules: EventRules = _server.shared.events
	var which := go_to(Events.Kind.MIGRATION, 1.0)
	await ticks(60)
	var slot := rules.band
	ok("the server sends one horde", slot >= 0 and _told[_friend] == [which, 0, slot, EventRules.Fate.COMING] and _server.hordes.size_of(slot) == EventRules.MANY, _told[_friend])
	if slot < 0:
		return
	var at: Vector3 = _server.hordes.row(slot)["at"]
	put(_owner, at + Vector3(70, 0, 0))
	for i in 900:
		await ticks(1)
		rec(_owner)["health"] = 100.0
		if _server.hordes._members(_server.hordes.first + slot).size() >= 3:
			break
	await ticks(40)
	var up: Array = _server.hordes._members(_server.hordes.first + slot)
	ok("they are real ones once somebody is near", up.size() >= 3, up.size())
	var before: int = _server.shared.drops.loot.things.size()
	for i in 900:
		await ticks(1)
		rec(_owner)["health"] = 100.0
		for body: Node3D in _server.hordes._members(_server.hordes.first + slot):
			_server._land_hit(rec(_owner), body.arena_id, 99.0, 0)
		if rules.fate != EventRules.Fate.COMING:
			break
	await ticks(16)
	ok("when the last one falls, everybody hears it", rules.fate == EventRules.Fate.FELL and _told[_stranger][3] == EventRules.Fate.FELL, _told[_stranger])
	ok("and what they carried is there for all", _server.shared.drops.loot.things.size() > before + 5, [before, _server.shared.drops.loot.things.size()])


class Guest:
	var link := Enet.new()
	var id := 0
	var at := Vector3.ZERO
	var lying: Dictionary[int, Dictionary] = {}  # What this guest knows to lie on the ground.

	func say(op: String, words: Dictionary) -> void:
		link.send(words.merged({"op": op}), true)

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}, "vaults": 1}, true))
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
		match data.get("op"):
			"welcome":
				id = int(data["id"])
				at = WorldNet.vec3(data["spawn"])
			"respawn", "correct":
				at = WorldNet.vec3(data["p"])
			"ow_air":
				lying.merge(Loot.checked(data.get("things")))
