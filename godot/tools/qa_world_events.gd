extends Node
## Field supply drops and POI hotspots: rules, a solo PLAY claim, and a local dedicated server.
## godot --headless --path godot res://tools/qa_world_events.tscn -- --no-signin --insecure --port=7794

const Ground := preload("res://tools/loot_on_ground.gd")
const Look := preload("res://tools/qa_look.gd")
const Events := preload("res://scripts/world_gen/world_events.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Enet := preload("res://scripts/enet_link.gd")

var fails := 0
var p
var _server: Node
var _guest_link := Enet.new()
var _guest_id := 0
var _heard: Dictionary = {}


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		if _guest_link:
			_guest_link.poll()


func _ready() -> void:
	_rules()
	await _solo()
	await _dedicated()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _rules() -> void:
	ok("fourteen landmarks have field sites", Places.poi_ids().size() == 14 and Places.FIELD_SITES.size() == 14)
	var events := Events.new()
	ok("the first drop waits about 45 seconds", is_equal_approx(events.drop_left, Events.FIRST_WAIT) and events.drop_phase == Events.DropPhase.IDLE, events.drop_left)
	ok("two hotspots start on different landmarks", events.hot_poi[0] != events.hot_poi[1], events.hot_poi)
	events.tick_drop(Events.FIRST_WAIT)
	ok("the first drop comes in after that wait", events.drop_phase == Events.DropPhase.INCOMING and events.drop_id == 1, events.drop_phase)
	ok("the crate starts high above the ground", events.crate_height() > events.drop_at.y + 100.0, events.crate_height())
	events.tick_drop(Events.FALL_TIME)
	ok("and lands on the field site", events.drop_phase == Events.DropPhase.LANDED and is_equal_approx(events.drop_fall, 1.0), events.crate_spot())
	ok("a far claim is refused", not events.claim(1, events.drop_at + Vector3(20, 0, 0), "Ann"))
	ok("a close claim is accepted", events.claim(1, events.drop_at, "Ann") and events.drop_phase == Events.DropPhase.CLAIMED)
	ok("the packed drop unpacks", Events.unpack_drop(events.pack_drop()).get("phase") == Events.DropPhase.CLAIMED)
	var packs: Array = []
	events.append_hotspot_packs(packs)
	ok("hotspot packs sit on the active landmarks", packs.size() == 2 and packs[0]["hotspot"] == true, packs[0]["at"])
	packs[0]["met"] = true
	packs[0]["left"] = 0
	packs[0]["due"] = 0
	ok("clearing a hotspot starts its cooldown", events.note_hotspot_cleared(0, packs) and events.hot_cool[0] > 0.0)
	var was: int = events.hot_poi[0]
	events.tick_hotspots(Events.HOTSPOT_COOL, packs)
	ok("after the cooldown a fresh landmark is chosen", events.hot_cool[0] <= 0.0 and events.hot_poi[0] != events.hot_poi[1], [was, events.hot_poi])
	ok("the wait between later drops is three to four minutes", Events.WAIT_MIN >= 180.0 and Events.WAIT_MAX <= 240.0)


func _solo() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("PLAY starts with drop and hotspot rules", p._events != null and p._drop_view != null)
	ok("PLAY keeps two hotspot packs", p._packs.size() >= 2 and p._packs[-1].get("hotspot", false), p._packs.size())
	p.player.health = 40.0
	p._events.force_drop(0)
	p._events.skip_to_landed()
	p._tick_events(0.0)
	await ticks(4)
	ok("the crate is drawn once the drop has landed", p._drop_view.visible and p._drop_view.state.get("phase") == Events.DropPhase.LANDED, p._drop_view.state)
	ok("the full map can read the drop", p._drop_view.drop_map_spot().is_finite())
	var at: Vector3 = p._events.drop_at
	p.player.global_position = p.zone.to_global(at + Vector3(0, 0.12, 1.3))
	p.player.velocity = Vector3.ZERO
	await ticks(6)
	await Look.at(p, p._drop_view._crate)
	ok("looking at the crate from beside it offers it", "Supply" in Look.said(p) or "SUPPLY" in Look.said(p).to_upper(), Look.said(p))
	p._handle_claim(Net.local_id, p.zone.to_local(p.player.global_position), true)
	await ticks(3)
	ok("claiming throws out two guns, ammunition, medkits and a plate", Ground.all(p, "gun").size() == 2 and ["ammo", "medkit", "armor"].all(func(what: String) -> bool: return not Ground.all(p, what).is_empty()))
	ok("and fills nothing by itself", p.player.health < p.player.max_health and p.player.world_shield == 0.0, [p.player.health, p.player.world_shield])
	ok("the crate is marked claimed", p._events.drop_phase == Events.DropPhase.CLAIMED)
	p.player.world_shield = Events.SHIELD
	var health: float = p.player.health
	p.player.take_damage(20.0)
	ok("the shield soaks a hit before health", is_equal_approx(p.player.health, health) and p.player.world_shield < Events.SHIELD, [p.player.health, p.player.world_shield])
	remove_child(p)
	p.queue_free()
	await ticks(3)


func _dedicated() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7794
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	ok("the dedicated server keeps drop rules", _server._events != null and _server._packs[-1].get("hotspot", false))
	_guest_link.connected.connect(func(_who: ENetPacketPeer) -> void:
		_guest_link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}}, true))
	_guest_link.received.connect(_on_guest)
	var err := _guest_link.connect_to("127.0.0.1", _server.port, "localhost", TLSOptions.client_unsafe())
	ok("a local guest can open the world socket", err == OK, err)
	for i in 240:
		await ticks(1)
		if _guest_id > 0:
			break
	ok("the guest is welcomed", _guest_id > 0, _guest_id)
	_server._events.force_drop(2)
	_server._events.skip_to_landed()
	await ticks(12)
	var drop: Dictionary = Events.unpack_drop(_heard.get("drop", []))
	ok("the snapshot carries the landed drop", drop.get("phase") == Events.DropPhase.LANDED, drop)
	var rec: Dictionary = _server._by_id[_guest_id]
	rec["body"].global_position = _server.zone.to_global(_server._events.drop_at + Vector3.UP * 0.12)
	rec["last_pose"] = rec["body"].global_position
	rec["health"] = 35.0
	_guest_link.send({"op": "ow_claim", "id": _server._events.drop_id}, true)
	await ticks(12)
	ok("the server grants the claim", _server._events.drop_phase == Events.DropPhase.CLAIMED and _server.shared.drops.loot.things.size() >= 7 and float(rec["health"]) < 99.0, [rec["health"], _server.shared.drops.loot.things.size()])
	ok("hotspots are in the snapshot", Events.unpack_hot(_heard.get("hot", [])).size() == 2, _heard.get("hot"))
	_guest_link.close()


func _on_guest(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
	var op := String(data.get("op", ""))
	if op == "welcome":
		_guest_id = int(data.get("id", 0))
		_guest_link.send({"op": "hello", "look": {"name": "QA"}}, true)
	elif op == "snap":
		var ow = data.get("ow", {})
		if typeof(ow) == TYPE_DICTIONARY:
			_heard = ow
		if _guest_id > 0 and _server and _server._by_id.has(_guest_id):
			var body: Node3D = _server._by_id[_guest_id]["body"]
			_guest_link.send({"op": "pose", "p": [body.global_position.x, body.global_position.y, body.global_position.z], "q": [0, 0, 0, 1], "s": 0.0}, false)
