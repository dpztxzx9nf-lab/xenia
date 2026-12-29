extends Node
## POI power generators: grounded hubs, E to start, floodlights, bench, fuel, refuel, and sync.
## godot --headless --path godot res://tools/qa_poi_generators.tscn -- --no-signin --insecure --port=7796

const Facing := preload("res://tools/qa_look.gd")
const Gens := preload("res://scripts/world_gen/poi_generators.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")
const Enet := preload("res://scripts/enet_link.gd")

var fails := 0
var p
var _server: Node
var _guest_link := Enet.new()
var _guest_id := 0
var _heard: Dictionary = {}
var _welcome_gen: Variant = []
var _late_link := Enet.new()
var _late_id := 0
var _late_gen: Variant = []


func ok(what: String, good: bool, note: Variant = "") -> void:
	fails += 0 if good else 1
	print("%s  %s  %s" % ["ok  " if good else "FAIL", what, note])


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		if _guest_link:
			_guest_link.poll()


func tap() -> void:
	Input.action_press("interact")
	await ticks(2)
	Input.action_release("interact")
	await ticks(2)


func _ready() -> void:
	_rules()
	await _solo()
	await _dedicated()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _rules() -> void:
	var gens := Gens.new()
	gens.boot_rules()
	ok("four POI generators are planned", gens.site_count() == 4 and Gens.SITES.size() == 4)
	ok("they start offline with empty tanks", not gens.powered(0) and gens.fuel_of(0) == 0.0)
	ok("Main Town, airfield, motel and harbor are the four sites",
		gens.rows[0]["id"] == &"main_street" and gens.rows[1]["id"] == &"airfield"
		and gens.rows[2]["id"] == &"desert_rose_motel" and gens.rows[3]["id"] == &"kelp_bay_port")
	for i in 4:
		ok("%s generator sits on the ground" % gens.rows[i]["name"], gens.grounded(i), gens.generator_at(i))
	var packed := gens.pack()
	ok("offline state packs and unpacks", Gens.unpack(packed).size() == 4 and Gens.unpack(packed)[0]["on"] == false)
	gens.fuel_full = 2.4
	ok("a far start is refused", not gens.start(1, gens.generator_at(1) + Vector3(20, 0, 0)))
	ok("standing at Red Mesa starts the generator", gens.start(1, gens.generator_at(1)) and gens.powered(1), gens.fuel_of(1))
	ok("the bench is live while the POI is powered", gens.can_resupply(1, gens.bench_at(1), 0.0))
	var roundtrip := Gens.unpack(gens.pack())
	ok("powered state round-trips", roundtrip[1]["on"] == true and roundtrip[1]["fuel"] > 2.0, roundtrip[1])
	gens.tick_fuel(1.0)
	ok("fuel burns while the set is running", gens.powered(1) and gens.fuel_of(1) < 1.5, gens.fuel_of(1))
	ok("a low tank can be refuelled", gens.refuel(1, gens.generator_at(1)) and gens.fuel_of(1) >= 2.3, gens.fuel_of(1))
	gens.tick_fuel(3.0)
	ok("an empty tank goes offline", not gens.powered(1) and gens.fuel_of(1) == 0.0)
	ok("the bench goes dark with the power", not gens.can_resupply(1, gens.bench_at(1), 0.0))
	gens.free()


func _solo() -> void:
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(40)
	ok("PLAY raises the four POI hubs", p.poi_gens != null and p.poi_gens.views.size() == 4, p.poi_gens.views.size() if p.poi_gens else 0)
	for i in 4:
		var at: Vector3 = p.poi_gens.generator_at(i)
		p._open_ground(at + Vector3.UP * 0.12)
		await ticks(4)
		var view: Node3D = p.poi_gens.views[i]
		var gap := absf(view.global_position.y - p.zone.to_global(at).y)
		ok("%s hub is grounded in PLAY" % p.poi_gens.rows[i]["name"], gap < 0.12 and p.poi_gens.grounded(i), [view.global_position, gap])
		ok("%s starts offline with dark floods" % p.poi_gens.rows[i]["name"], not p.poi_gens.powered(i) and not p.poi_gens.flood_lit(i))
	p.poi_gens.fuel_full = 2.2
	var air: Vector3 = p.poi_gens.generator_at(1)
	p.player.global_position = p._open_ground(air + Vector3(0.4, 0.12, 0.2))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	await Facing.about(p, "Start POI Generator")
	ok("walking up shows Start POI Generator", "Start POI Generator" in p._prompt.text, p._prompt.text)
	await tap()
	await ticks(4)
	ok("[E] powers Red Mesa Airfield", p.poi_gens.powered(1), p.poi_gens.fuel_of(1))
	ok("the floodlights come on", p.poi_gens.flood_lit(1))
	ok("the HUD names the restored outpost", p.poi_gens.hud != null and "Power Restored" in p.poi_gens.hud._big.text, p.poi_gens.hud._big.text if p.poi_gens.hud else "")
	p.player.health = 40.0
	p.player.equip_weapon("m4")
	var bench: Vector3 = p.poi_gens.bench_at(1)
	p.player.global_position = p._open_ground(bench + Vector3(0.3, 0.12, 0.2))
	p.player.velocity = Vector3.ZERO
	await ticks(8)
	await Facing.about(p, "Resupply Ammo")
	ok("the powered bench offers resupply", "Resupply Ammo" in p._prompt.text, p._prompt.text)
	await tap()
	await ticks(3)
	ok("the bench restores health", p.player.health >= p.player.max_health - 0.1, p.player.health)
	p.player.global_position = p._open_ground(air + Vector3(0.4, 0.12, 0.2))
	await ticks(6)
	await Facing.at(p, p.poi_gens.views[1].get_node(^"Generator"))
	p.poi_gens.tick_fuel(maxf(p.poi_gens.fuel_of(1) - 0.7, 0.0))
	p.poi_gens.present(0.0)
	await ticks(4)
	ok("a low tank asks to be refuelled", "Refuel Generator" in p._prompt.text, p._prompt.text)
	await tap()
	await ticks(3)
	ok("refuelling extends the runtime", p.poi_gens.powered(1) and p.poi_gens.fuel_of(1) > 2.0, p.poi_gens.fuel_of(1))
	p.poi_gens.tick_fuel(3.0)
	p.poi_gens.present(0.0)
	await ticks(2)
	ok("fuel drains to offline cleanly", not p.poi_gens.powered(1) and not p.poi_gens.flood_lit(1), p.poi_gens.fuel_of(1))
	await _far_breaker()
	remove_child(p)
	p.queue_free()
	await ticks(3)


## Whatever the key offers it also does, from as far as it is offered.
func _far_breaker() -> void:
	var gens: Node = p.poi_gens
	var box: Node3D = gens.box_views[0]
	var front: Vector3 = p.zone.to_local(box.global_position + box.global_basis.z)
	var away: Vector3 = (front - gens.box_at(0)) * Vector3(1, 0, 1)
	var gap := 3.4
	while gap > 2.0:
		p.player.global_position = p._open_ground(gens.box_at(0) + away.normalized() * gap + Vector3.UP * 0.12)
		p.player.velocity = Vector3.ZERO
		await ticks(4)
		await Facing.at(p, box)
		await ticks(2)
		if "Main Breaker" in p._prompt.text:
			break
		gap -= 0.1
	var was: bool = gens.is_cut(0)
	await tap()
	await ticks(3)
	ok("a breaker at the end of an arm's reach is thrown", gap > 2.2 and gens.is_cut(0) != was, [gap, p._prompt.text])


func _dedicated() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7796
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	ok("the dedicated server keeps generator rules", _server._gens != null and _server._gens.site_count() == 4)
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
	ok("welcome carries the generator payload", Gens.unpack(_welcome_gen).size() == 4, _welcome_gen)
	var rec: Dictionary = _server._by_id[_guest_id]
	var air: Vector3 = _server._gens.generator_at(1)
	rec["body"].global_position = _server.zone.to_global(air + Vector3.UP * 0.12)
	rec["last_pose"] = rec["body"].global_position
	_guest_link.send({"op": "poi_gen", "do": "start", "i": 1}, true)
	await ticks(12)
	ok("the server starts the generator", _server._gens.powered(1), _server._gens.pack())
	var snap := Gens.unpack(_heard.get("gen", []))
	ok("the snapshot carries the powered outpost", snap.size() == 4 and snap[1]["on"] == true, snap)
	_server._gens.fuel_full = 8.0
	_server._gens.rows[1]["fuel"] = 1.2
	_guest_link.send({"op": "poi_gen", "do": "refuel", "i": 1}, true)
	await ticks(10)
	ok("the server refuels a low tank", _server._gens.fuel_of(1) > 7.0, _server._gens.fuel_of(1))
	_guest_link.close()
	await ticks(4)
	# A later arrival must see the same powered outpost.
	_late_link = Enet.new()
	_late_id = 0
	_late_gen = []
	_late_link.connected.connect(func(_who: ENetPacketPeer) -> void:
		_late_link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": "LATE", "ticket": "", "look": {}}, true))
	_late_link.received.connect(_on_late)
	ok("a late guest can open the world socket", _late_link.connect_to("127.0.0.1", _server.port, "localhost", TLSOptions.client_unsafe()) == OK)
	for i in 240:
		await ticks(1)
		_late_link.poll()
		if _late_id > 0:
			break
	var late_rows := Gens.unpack(_late_gen)
	ok("a late joiner sees Red Mesa still powered", _late_id > 0 and late_rows.size() == 4 and late_rows[1]["on"] == true, [_late_gen, late_rows])
	_late_link.close()


func _on_guest(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
	var op := String(data.get("op", ""))
	if op == "welcome":
		_guest_id = int(data.get("id", 0))
		_welcome_gen = data.get("gen", [])
		_guest_link.send({"op": "hello", "look": {"name": "QA"}}, true)
	elif op == "snap":
		var ow = data.get("ow", {})
		if typeof(ow) == TYPE_DICTIONARY:
			_heard = ow
		if _guest_id > 0 and _server and _server._by_id.has(_guest_id):
			var body: Node3D = _server._by_id[_guest_id]["body"]
			_guest_link.send({"op": "pose", "p": [body.global_position.x, body.global_position.y, body.global_position.z], "q": [0, 0, 0, 1], "s": 0.0}, false)


func _on_late(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
	if String(data.get("op", "")) == "welcome":
		_late_id = int(data.get("id", 0))
		_late_gen = data.get("gen", [])
		_late_link.send({"op": "hello", "look": {"name": "LATE"}}, true)
