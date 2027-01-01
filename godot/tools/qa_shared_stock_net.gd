extends Node
## A real world server, the whole game as one player and a bare connection as another: one opens what
## the other then finds empty, and what fell out is there for both.
## godot --headless --path godot res://tools/qa_shared_stock_net.tscn -- --insecure --no-signin

const PORT := 7951
const BOOK := "user://qa_shared_stock_net.json"
const Enet := preload("res://scripts/enet_link.gd")
const Rules := preload("res://scripts/world_gen/stock/world_stock.gd")
const Keeper := preload("res://scripts/world_gen/stock/stock_keeper.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var fails := 0
var _server: Node
var _apart: SubViewport
var _link := Enet.new()  # The other player.
var _id := 0
var _at := Vector3.ZERO
var _log: Array[Dictionary] = []


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func _ready() -> void:
	Engine.max_fps = 60
	_run.call_deferred()


func _run() -> void:
	Career.use_qa_account("qa_shared_stock_net")
	get_tree().current_scene = null  # Scenes come and go under it.
	await _serve()
	Net.play_host = "127.0.0.1"
	Net.play_port = PORT
	Net.play_insecure = true
	Net.relay_url = "ws://127.0.0.1:9/ws"
	Net.enter_shared()
	await wait_for(Net.is_online)
	get_tree().change_scene_to_file(Net.rejoin.PLAY)
	await wait_for(func() -> bool: return world() != null)
	await ticks(60)
	_link.connected.connect(func(_who: ENetPacketPeer) -> void:
		_link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}, "vaults": 1}, true))
	_link.received.connect(func(_from: ENetPacketPeer, data: Dictionary, _sure: bool) -> void:
		if data.get("op") == "welcome":
			_id = int(data["id"])
		_log.append(data))
	_link.connect_to("127.0.0.1", PORT, "localhost", TLSOptions.client_unsafe())
	await wait_for(func() -> bool: return _id > 0)
	ok("both are in", _id > 0 and Net.using_dedicated and world() != null)
	await _check_boxes()
	await _check_kinds()
	await _check_restart()
	if FileAccess.file_exists(BOOK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BOOK))
	_link.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _serve() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = PORT
	_apart = SubViewport.new()  # So that its walls are not in this game's way.
	_apart.own_world_3d = true
	add_child(_apart)
	_apart.add_child(_server)
	_server.shared.stock.path = BOOK
	_server.shared.stock.load_all(Time.get_unix_time_from_system())
	await ticks(6)


func world() -> Node:
	var scene := get_tree().current_scene
	return scene if is_instance_valid(scene) and scene.scene_file_path == Net.rejoin.PLAY and scene.get("player") != null and scene.get("hud") != null else null


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		_link.poll()
		if _id > 0 and i % 3 == 0:
			_link.send({"op": "pose", "p": [_at.x, _at.y, _at.z], "q": [0, 0, 0, 1], "s": 0.0}, false)
		for rec: Dictionary in _server._by_id.values():
			rec["health"] = 100.0
			rec["downed"] = false
		if world():
			world().player.health = 100.0


func wait_for(what: Callable, seconds := 40.0) -> bool:
	for i in int(seconds * 60.0):
		if what.call():
			return true
		await ticks(1)
	return false


## Stand both of them at a place in world metres.
func gather(spot: Vector3) -> void:
	var p := world()
	for id: int in _server._by_id:
		var rec: Dictionary = _server._by_id[id]
		rec["body"].global_position = _server.zone.to_global(spot)
		rec["last_pose"] = rec["body"].global_position
		rec["travel_grace"] = Time.get_ticks_msec() + 8000
	_at = _server.zone.to_global(spot)
	p.player.global_position = p.zone.to_global(spot)
	p.player.velocity = Vector3.ZERO


func lying() -> Dictionary:
	return _server.shared.drops.loot.things


func heard(what: String) -> Array:
	return _log.filter(func(data: Dictionary) -> bool: return data.get("op") == "ow_box" and data.get("do") == what)


func _check_boxes() -> void:
	var p := world()
	var stock: Keeper = p.stock
	await wait_for(func() -> bool: return stock._knows, 5.0)
	ok("the server says what is empty", stock._knows and not stock._is_mine())
	var pads: Array = p.loot.crates.filter(func(one: Node3D) -> bool: return one.kind == 0)
	var crate: Node3D = pads[0]
	gather(crate.spot + Vector3(0, 0.3, 1.6))
	await wait_for(func() -> bool: return crate.grounded, 15.0)
	await ticks(20)
	gather(crate.spot + Vector3(0, 0.3, 1.6))
	await ticks(10)
	p.loot.open(crate)
	ok("the lid goes up at once", crate.is_open)
	await wait_for(func() -> bool: return not lying().is_empty(), 3.0)
	await ticks(20)
	var key := stock.key_of(crate)
	ok("the server has it as empty", _server.shared.stock.is_empty(key))
	ok("the other player hears of it", heard("empty").any(func(data: Dictionary) -> bool: return (data["keys"] as Array).any(func(k: Variant) -> bool: return int(k) == key)))
	ok("one lot of loot lies there for both", lying().size() >= 4 and p.supply_drops._things.keys() == lying().keys(), lying().values().map(func(one: Dictionary) -> Array: return one["row"]))
	await ticks(60)
	ok("it is there to be seen", p.supply_drops._things.values().all(func(one: Dictionary) -> bool: return is_instance_valid(one["node"])))
	var count := lying().size()
	_link.send({"op": "ow_box", "do": "open", "key": key, "rows": [["swap", 500]], "from": WorldNet.pack_vec3(crate.spot)}, true)
	await ticks(20)
	ok("nobody opens it a second time", lying().size() <= count and heard("no").size() == 1, [count, lying().size()])
	# Now the other way round.
	var other: Node3D = pads[1]
	gather(other.spot + Vector3(0, 0.3, 1.6))
	await wait_for(func() -> bool: return other.grounded, 15.0)
	await ticks(20)
	gather(other.spot + Vector3(0, 0.3, 1.6))
	await ticks(10)
	var before := lying().keys()
	var looted: int = Career.loot_crates
	_link.send({"op": "ow_box", "do": "open", "key": stock.key_of(other), "rows": [["gun", 1, "ak", 2], ["swap", 90], ["nonsense", 4], ["swap", -5], 7], "from": WorldNet.pack_vec3(other.spot + Vector3.UP * 0.5)}, true)
	await wait_for(func() -> bool: return other.is_open, 5.0)
	await ticks(30)
	var fresh := lying().keys().filter(func(id: int) -> bool: return not id in before)
	ok("what somebody else opens is seen to open", other.is_open and stock.is_empty(other))
	ok("what makes no sense does not come out", fresh.size() == 3 or fresh.size() == 4, fresh.map(func(id: int) -> Array: return lying()[id]["row"]))
	ok("it is not counted as this player's find", Career.loot_crates == looted, [looted, Career.loot_crates])
	var gun: int = fresh.filter(func(id: int) -> bool: return lying()[id]["row"][0] == "gun")[0]
	await ticks(60)
	p.loot.take(p.supply_drops._things[gun]["node"])
	await ticks(20)
	ok("but this player may take what fell out", not lying().has(gun) and p.player.loot_rarity_of("ak") == 2, p.player.owned_weapons)
	# A race: the other one's word gets there first.
	var third: Node3D = pads[2]
	gather(third.spot + Vector3(0, 0.3, 1.6))
	await wait_for(func() -> bool: return third.grounded, 15.0)
	gather(third.spot + Vector3(0, 0.3, 1.6))
	await ticks(10)
	before = lying().keys()
	_server.shared.stock.open(stock.key_of(third), [], third.spot)
	p.loot.open(third)
	await ticks(40)
	ok("who comes second gets nothing", lying().keys().all(func(id: int) -> bool: return id in before) and "Somebody got here first" in str(p.loot.hud.toasts()), p.loot.hud.toasts())
	_server.shared.stock._put(stock.key_of(third), 0.5)
	_server.shared.stock._filled.append(stock.key_of(third))
	await ticks(300)
	ok("what is filled again is shut again", not third.is_open and stock.is_empty(crate) and crate.is_open)


## Everything that can fall out of something goes to whoever takes it, and to nobody else.
func _check_kinds() -> void:
	var p := world()
	var spot: Vector3 = p.zone.to_local(p.player.global_position)
	p.trading.hardware = 0
	p.trading.goods.clear()
	p.logistics.pack.slots.clear()
	for id: String in p.throwables.counts:
		p.throwables.counts[id] = 0
	var mods := p.get_node(^"WeaponMods")
	var known: int = mods.unlocked.size()
	var food: int = p.survival.satchel.food.get("canned_food", 0)
	var medicine: int = p.survival.satchel.antibiotics
	_server.shared.drops.loot.forget()
	for id: int in p.supply_drops._things.keys():
		p.supply_drops._forget_thing(id)
	_server.shared.drops.loot.spill([["swap", 60], ["food", 2, "canned_food"], ["fuel_can", 1], ["salvage", 3], ["frag", 1], ["blueprint", 1, ""], ["bandage", 1], ["antibiotics", 1]], spot + Vector3.UP * 0.8, spot + Vector3(0, 0, 1))
	await ticks(90)
	var things: Dictionary = p.supply_drops._things
	ok("all of it lies there", things.size() == 8 and things.values().all(func(one: Dictionary) -> bool: return is_instance_valid(one["node"])), things.values().map(func(one: Dictionary) -> Array: return [one["row"], one["node"]]))
	ok("and nobody has any of it yet", p.trading.hardware == 0 and p.logistics.pack.used() == 0 and p.throwables.total() == 0 and mods.unlocked.size() == known)
	for id: int in things.keys():
		if not things.has(id):
			continue
		var node: Node3D = things[id]["node"]
		gather(p.zone.to_local(node.global_position) + Vector3.UP * 0.1)
		await ticks(8)
		if not is_instance_valid(node):
			pass  # Walked over.
		elif "item" in node:
			p.logistics.collect(node)
		elif "kind" in node and node.is_ready():
			p.loot.take(node)
		await ticks(30)
	ok("whoever takes it has it", p.trading.all_worth() > 0 and p.logistics.pack.count("fuel_can") == 1 and p.logistics.pack.count("salvage") == 3 and p.throwables.counts["frag"] == 1 \
			and mods.unlocked.size() == known + 1 and int(p.survival.satchel.food.get("canned_food", 0)) == food + 2, [food, p.trading.hardware, p.logistics.pack.slots, p.throwables.counts, mods.unlocked.size() - known, p.survival.satchel.food])
	ok("medicine too", p.survival.satchel.antibiotics == medicine + 1, p.survival.satchel.antibiotics)
	ok("and it is gone for all", lying().is_empty() and things.is_empty(), [lying(), things])
	# A can that somebody else took a moment ago, which this game has not heard of.
	var can: Node3D = p.logistics.supplies.supplies.filter(func(one: Node3D) -> bool: return not one.once)[0]
	gather(can.spot + Vector3(0, 0.3, 0.8))
	ok("a standing can or kit is there", await wait_for(can.waiting))
	await ticks(30)
	p.logistics.pack.slots.clear()
	_server.shared.stock._put(p.stock.key_of(can), 0.0)
	ok("it is in hand at once", p.logistics.collect(can) and p.logistics.pack.count(can.item) == 1)
	ok("and goes back when somebody else was first", await wait_for(func() -> bool: return p.logistics.pack.count(can.item) == 0, 5.0))


func _check_restart() -> void:
	var p := world()
	var empty: Array = _server.shared.stock.empties()
	_server.shared.stock.save()
	_apart.free()
	_server = null
	_id = 0
	var again := Rules.new()
	again.path = BOOK
	again.load_all(Time.get_unix_time_from_system())
	ok("a new start of the server fills nothing", empty.size() >= 2 and again.empties().size() == empty.size(), [empty.size(), again.empties().size()])
	for i in 600:
		await get_tree().physics_frame
		if not Net.is_online():
			break
	for i in 30:
		await get_tree().physics_frame
	ok("on their own again, it is this player's own world", p.stock._is_mine() and p.stock.rules.path == "")
