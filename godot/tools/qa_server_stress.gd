extends "res://tools/qa_open_world.gd"
## Seeded stress of two things a shared world must never get wrong: nobody goes through the
## concrete of the tunnel vaults or sticks in a hatch, and nothing is ever looted twice.
##   HOME=$(mktemp -d) godot --headless --path godot --fixed-fps 60 res://tools/qa_server_stress.tscn -- --no-signin --seed=1
## Add --part=server, tunnels or loot to run one part. Any failure prints the seed that repeats it.
##
## `server` is the real dedicated server with two guests on this machine. `tunnels` and `loot` are
## the real open world with its own player. Lockers, crates, dumpsters and wrecks are kept by each
## player's own game and the server has no word for them (see world_loot_crates.gd), so two people
## race for one of those inside one game. What the server does hand out are the supply drop and
## the supply run's crate, and those are raced for over the network.

const Enet := preload("res://scripts/enet_link.gd")
const Sites := preload("res://scripts/world_gen/tunnel_vaults/vault_sites.gd")
const Player := preload("res://scripts/player.gd")
const Pickup := preload("res://scripts/world_gen/loot_pickup.gd")
const SupplyRun := preload("res://scripts/supply_run.gd")
const PORT := 7798
const BODY := 0.32
const SUNK := 0.12  # Metres into a floor or a wall that still counts as touching it.
const RAMS := 6  # Per gate and per headhouse.

var run_seed := 1
var dice := RandomNumberGenerator.new()
var _server: Node
var _guests: Array[Guest] = []


func ok(what: String, good: bool, extra: Variant = "") -> void:
	if good:
		print("PASS ", what)
	else:
		print("FAIL %s  %s  (repeat with --seed=%d)" % [what, extra, run_seed])
		fails += 1


func _part(which: String) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--part="):
			return arg == "--part=" + which
	return true


func _ready() -> void:
	Engine.max_fps = 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			run_seed = int(arg.trim_prefix("--seed="))
	print("SEED ", run_seed)
	if _part("server"):
		_reseed(1)
		await _check_server()
	if _part("tunnels") or _part("loot"):
		p = load("res://scenes/play.tscn").instantiate()
		add_child(p)
		await ticks(30)
		clear_all()
	if _part("tunnels"):
		_reseed(2)
		await _check_tunnels()
	if _part("loot"):
		_reseed(3)
		await _check_loot()
	print("DONE fails=%d seed=%d" % [fails, run_seed])
	get_tree().quit(mini(fails, 1))


# Every part rolls the same whether or not the others ran.
func _reseed(part: int) -> void:
	dice.seed = hash([run_seed, part])
	seed(dice.randi())


func _any_way() -> Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP, dice.randf() * TAU)


# The dedicated server

func _check_server() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = PORT
	add_child(_server)
	Engine.max_fps = 0
	# Nobody comes for the guests, however long the network takes.
	for pack in _server._packs:
		pack["rest"] = 1e9
	await ticks(8)
	for k in 2:
		var guest := Guest.new()
		_guests.append(guest)
		guest.open(PORT)
	ok("two guests are welcomed", await _until(func() -> bool: return _guests.all(func(guest: Guest) -> bool: return guest.id > 0)))
	if fails == 0:
		await _race_drops()
		await _race_run()
		await _ask_hatches()
	for guest in _guests:
		guest.close()
	_guests.clear()
	_server.free()
	await ticks(2)


## By the clock: packets take the time they take, however fast the frames go.
func _until(what: Callable, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not what.call() and Time.get_ticks_msec() < end:
		for guest in _guests:
			guest.link.poll()
		OS.delay_msec(1)  # The frames would outrun the network.
		await get_tree().physics_frame
	return what.call()


## Until the server has read everything both have sent. Reliable packets keep their order, so an
## answer to the last one says that all before it were handled.
func _settle() -> void:
	var marks := _guests.map(func(guest: Guest) -> int: return guest.looks)
	for guest in _guests:
		guest.link.send({"op": "look", "look": {}}, true)
	var heard := await _until(func() -> bool: return _guests[0].looks > marks[0] and _guests[1].looks > marks[1])
	if not heard:
		ok("the server still answers", false)
	# One may hear of the other's word a step before their own answer is in.
	var end := Time.get_ticks_msec() + 12
	await _until(func() -> bool: return Time.get_ticks_msec() > end)


func _stand_guest(guest: Guest, spot: Vector3) -> void:
	var rec: Dictionary = _server._by_id[guest.id]
	rec["body"].global_position = _server.zone.to_global(spot)
	rec["last_pose"] = rec["body"].global_position
	rec["downed"] = false
	rec["health"] = 100.0


func _both(data: Dictionary) -> void:
	var first := dice.randi() % 2
	for k in 2:
		# Somebody who hammers the key sends it more than once.
		for again in dice.randi_range(1, 3):
			_guests[(first + k) % 2].link.send(data, true)


func _race_drops() -> void:
	var events: RefCounted = _server._events
	for poi in Places.poi_ids().size():
		events.force_drop(poi)
		events.skip_to_landed()
		var near: Array[bool] = []
		for guest in _guests:
			guest.claims = 0
			guest.told = 0
			near.append(dice.randf() < 0.85)
			_stand_guest(guest, events.drop_at + _any_way() * (dice.randf_range(0.0, 3.2) if near[-1] else dice.randf_range(6.0, 30.0)))
		var before: Array = _guests.map(func(guest: Guest) -> int: return int(_server._by_id[guest.id]["drops"]))
		_both({"op": "ow_claim", "id": events.drop_id})
		await _settle()
		var paid := 0
		for k in 2:
			paid += int(_server._by_id[_guests[k].id]["drops"]) - int(before[k])
			ok("supply drop %d: guest %d is told what they got" % [poi, k], _guests[k].claims == int(_server._by_id[_guests[k].id]["drops"]) - int(before[k]), _guests[k].claims)
			ok("supply drop %d: nobody claims from out of reach" % poi, near[k] or _guests[k].claims == 0)
			ok("supply drop %d: guest %d sees it claimed once" % [poi, k], _guests[k].told == int(near.has(true)), _guests[k].told)
		ok("supply drop %d is handed out once" % poi, paid == int(near.has(true)), [paid, near])
		ok("supply drop %d stays claimed" % poi, (events.drop_phase == events.DropPhase.CLAIMED) == near.has(true))


func _race_run() -> void:
	var supplies: RefCounted = _server._run
	for lap in 8:
		supplies._start({0: [SupplyRun.drop_spot(dice.randi() % SupplyRun.drop_count()), true]})
		if supplies.phase != SupplyRun.Phase.FIND:
			supplies._start({0: [SupplyRun.camp(), true]})  # The only place there was the last one.
		for guest in _guests:
			_stand_guest(guest, supplies.at + _any_way() * dice.randf_range(0.0, 2.4))
		_both({"op": "ow_run", "do": "take"})
		await _settle()
		var holder: int = supplies.carrier
		ok("supply crate %d has one carrier" % lap, supplies.phase == SupplyRun.Phase.CARRY and _guests.any(func(guest: Guest) -> bool: return guest.id == holder), holder)
		for guest in _guests:
			if guest.id != holder:
				guest.link.send({"op": "ow_run", "do": "drop"}, true)
				guest.link.send({"op": "ow_run", "do": "take"}, true)
		await _settle()
		ok("supply crate %d stays with them" % lap, supplies.phase == SupplyRun.Phase.CARRY and supplies.carrier == holder, supplies.carrier)
	supplies.phase = SupplyRun.Phase.REST


## Both ends of every hatch, asked for from a rolled place in reach, and the same from out of it.
func _ask_hatches() -> void:
	for i in Sites.STATIONS.size():
		var title: String = Sites.STATIONS[i]["name"]
		for down: bool in [true, false]:
			for guest in _guests:
				guest.climbs = 0
				_stand_guest(guest, Sites.doorstep_of(i) + _any_way() * dice.randf_range(0.0, 2.2) if down else Sites.HUB + Vector3(dice.randf_range(-3, 3), 0.03, dice.randf_range(-25, 25)))
			_both({"op": "ow_vault", "i": i, "down": down})
			await _settle()
			_server._hold_ground()
			_server.zone.load_solid()
			await ticks(3)
			for guest in _guests:
				var at: Vector3 = _server.zone.to_local(_server._by_id[guest.id]["body"].global_position)
				ok("%s, %s: the server lets them climb" % [title, "down" if down else "up"], guest.climbs > 0 and at.distance_to(Sites.landing_of(i) if down else Sites.exit_of(i)) < 0.05, [guest.climbs, at])
				ok("%s, %s: room to stand, on a floor" % [title, "down" if down else "up"], _has_room(_server.zone, at), at)
		for guest in _guests:
			guest.climbs = 0
			_stand_guest(guest, Sites.doorstep_of(i) + _any_way() * dice.randf_range(6.0, 40.0))
		_both({"op": "ow_vault", "i": i, "down": true})
		await _settle()
		ok("%s: and not from out of reach" % title, _guests.all(func(guest: Guest) -> bool: return guest.climbs == 0))


func _has_room(zone: Node3D, spot: Vector3) -> bool:
	var space := zone.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY
	capsule.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	query.transform = Transform3D(Basis.IDENTITY, zone.to_global(spot + Vector3.UP * 0.97))
	var ray := PhysicsRayQueryParameters3D.create(zone.to_global(spot + Vector3.UP * 0.5), zone.to_global(spot + Vector3.DOWN * 0.5), 1)
	return space.intersect_shape(query, 1).is_empty() and not space.intersect_ray(ray).is_empty()


# The tunnels, on foot

func _check_tunnels() -> void:
	var vaults: Node3D = p.vaults
	for slot in Sites.ARRIVALS.size():
		await _ram_inside("hub, arrival %d" % slot, Sites.arrival(slot))
	for z in Sites.TERMINALS:
		await _ram_inside("hub, terminal %d" % z, Sites.HUB + Vector3(dice.randf_range(0.9, 3.0) * (1.0 if dice.randf() < 0.5 else -1.0), 0.05, z))
	for i in Sites.STATIONS.size():
		var title: String = Sites.STATIONS[i]["name"]
		put(Sites.doorstep_of(i) + Vector3.UP * 0.1)
		await ticks(6)
		vaults.use(i, true)
		await _climbed(vaults)
		ok("%s: down onto the hub's floor" % title, here().distance_to(Sites.landing_of(i)) < 0.6 and p.player.is_on_floor(), here() - Sites.landing_of(i))
		for k in RAMS:
			var z := dice.randf_range(1.0, Sites.GATE_LONG - 0.8)
			await _ram_inside("%s gate, ram %d" % [title, k], Sites.HUB + Sites.gate_of(i) * Vector3(dice.randf_range(-1.5, 1.5), 0.05, z))
		vaults.use(i, false)
		await _climbed(vaults)
		ok("%s: up onto the ground outside" % title, here().distance_to(Sites.exit_of(i)) < 0.8 and p.player.is_on_floor(), here() - Sites.exit_of(i))
		clear_all()
		for k in RAMS:
			await _ram_house(i, k)


func _climbed(vaults: Node3D) -> void:
	var end := Time.get_ticks_msec() + 20000
	while vaults.busy and Time.get_ticks_msec() < end:
		await get_tree().physics_frame
	ok("the hatch lets go of them", not vaults.busy)
	await ticks(12)


## Thrown one way while running it, at anything from a walk to a blast.
func _throw(from: Vector3, way: Vector3, watch: Callable) -> Dictionary:
	put(from)
	face(way)
	await ticks(3)
	var pace := dice.randf_range(3.0, 22.0)
	p.player.velocity = way * pace + Vector3.UP * dice.randf_range(0.0, 4.0)
	Input.action_press("move_forward")
	if dice.randf() < 0.6:
		Input.action_press("sprint")
	var bad := {}
	for t in 40:
		if t == 12 and dice.randf() < 0.4:
			Input.action_press("jump")
		await get_tree().physics_frame
		Input.action_release("jump")
		if bad.is_empty() and not watch.call(here()):
			bad = {"at": here(), "from": from, "way": way, "pace": pace, "tick": t}
	Input.action_release("sprint")
	Input.action_release("move_forward")
	await ticks(4)
	return bad


## Whether they can walk away from where they ended up, some way or other.
func _walks_off() -> bool:
	var start := here()
	for k in 8:
		face(Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0))
		Input.action_press("move_forward")
		await ticks(20)
		Input.action_release("move_forward")
		if Vector2(here().x - start.x, here().z - start.z).length() > 0.7:
			return true
	return false


func _ram_inside(what: String, from: Vector3) -> void:
	var bad := await _throw(from, _any_way(), _in_the_open)
	ok("%s: held by the walls and the floor" % what, bad.is_empty(), bad)
	ok("%s: and not stuck" % what, await _walks_off(), here() - Sites.HUB)


## The middle of somebody's feet is inside the hub or a gate's bore, clear of the lining.
func _in_the_open(spot: Vector3) -> bool:
	var at := spot - Sites.HUB
	if at.y < -SUNK or at.y > Sites.RADIUS + Sites.RISE - 1.8 + SUNK:
		return false
	var room := BODY - SUNK
	if absf(at.x) <= Sites.RADIUS - room and absf(at.z) <= Sites.LONG - room:
		return true
	for i in Sites.STATIONS.size():
		var bore := Sites.gate_of(i).affine_inverse() * at
		if absf(bore.x) <= Sites.GATE_RADIUS - room and bore.z >= -1.0 and bore.z <= Sites.GATE_LONG - room:
			return true
	return false


func _ram_house(i: int, k: int) -> void:
	var house := Sites.hatch_of(i)
	# Its solid block, from vault_hatch.gd, less what a body may press into it.
	var block := AABB(Vector3(-1.65, -1.0, -1.9), Vector3(3.3, 4.1, 3.2)).grow(BODY - SUNK)
	var out := _any_way()
	var from := house.origin + out * dice.randf_range(3.4, 5.0)
	from.y = Places.height_at(from.x, from.z) + 0.1
	var way := (house * Vector3(dice.randf_range(-1.2, 1.2), 0, dice.randf_range(-1.5, 1.0)) - from).slide(Vector3.UP).normalized()
	var bad := await _throw(from, way, func(spot: Vector3) -> bool:
		return not block.has_point(house.affine_inverse() * spot) and spot.y > Places.height_at(spot.x, spot.z) - 0.35)
	ok("%s headhouse, ram %d: solid" % [Sites.STATIONS[i]["name"], k], bad.is_empty(), bad)
	ok("%s headhouse, ram %d: and not stuck" % [Sites.STATIONS[i]["name"], k], await _walks_off(), here() - house.origin)


# Two people at one container

var _rival: CharacterBody3D


func _check_loot() -> void:
	_rival = Player.new()
	_rival.flat_ground = true
	p.add_child(_rival)
	_rival.process_mode = Node.PROCESS_MODE_DISABLED
	_rival.collision_layer = 0
	p.player.camera_rig.camera.current = true
	for list: RandomNumberGenerator in [p.loot.dice, p.loot.rarity_dice, p.no_fake.dice, p.wrecks.dice, p.wrecks.rarity_dice, p.get_node("PoiInteriors").dice, p.get_node("StormDrains").dice]:
		list.seed = dice.randi()
	var drains: Node3D = p.get_node("StormDrains")
	var rooms: Node3D = p.get_node("PoiInteriors")
	var chosen: Array[Dictionary] = []
	for kind: int in p.loot.Meshes.Kind.values():
		chosen.append_array(_some(p.loot, p.loot.crates.filter(func(crate: Node3D) -> bool: return crate.kind == kind), 2))
	var styles := {}
	for box: Node3D in p.no_fake.containers + rooms.boxes():
		styles.get_or_add([box.get_parent() == p.no_fake, box.title()], []).append(box)
	for style: Array in styles:
		chosen.append_array(_some(p.no_fake if style[0] else rooms, styles[style], 2))
	chosen.append_array(_some(p.wrecks, p.wrecks.wrecks, 4))
	chosen.append_array(_some(drains, drains.view.caches, 3))
	for row in chosen:
		await _race(row)
	# Long after, whoever walks past still sees that they are empty.
	for row in chosen:
		if row["raced"]:
			ok("%s is still open" % row["title"], _is_open(row["thing"]))
	_rival.free()


func _some(keeper: Node3D, all: Array, count: int) -> Array[Dictionary]:
	var left := all.duplicate()
	var rows: Array[Dictionary] = []
	while rows.size() < count and not left.is_empty():
		var thing: Variant = left.pop_at(dice.randi() % left.size())
		var node: Node3D = thing["node"] if thing is Dictionary else thing
		rows.append({"keeper": keeper, "thing": thing, "node": node, "raced": false,
			"title": "%s %s" % [thing.title() if thing is Node else "Wreck", p.zone.to_local(node.global_position).snappedf(1.0)]})
	return rows


static func _is_empty(thing: Variant) -> bool:
	if thing is Dictionary:
		return thing["searched"]
	return thing.is_open if "is_open" in thing else thing.looted


static func _is_open(thing: Variant) -> bool:
	if not _is_empty(thing):
		return false
	if thing is Dictionary:
		return thing["hood"].rotation.x < deg_to_rad(-55.0) and thing["trunk"].rotation.x > deg_to_rad(40.0)
	return (thing.lid_angle() if thing.has_method("lid_angle") else thing.swung()) > 0.25


## One press of the key by one of them, through the prompt that the game itself asks.
func _press(keeper: Node3D, who: CharacterBody3D, key := true) -> void:
	var own: CharacterBody3D = keeper._player
	keeper._player = who
	keeper.tick(true, "E", false)
	if key:
		keeper.tick(true, "E", true)
	keeper._player = own


## Everything that somebody owns and can be given, and what lies about for anybody.
func _worth(who: CharacterBody3D) -> Array:
	var rounds := {}
	for gun: String in who._ammo:
		rounds[gun] = [who._ammo[gun]["reserve"], who._ammo[gun]["mag"]]
	return [who.weapon, who.health, who.armor, rounds]


func _shared() -> Array:
	return [p.trading.scrap, p.trading.cash, p.loot._all_pickups().size(), p.logistics.pack.slots.duplicate(true), p.survival.satchel.food.duplicate(), p.survival.satchel.bandages]


func _needy(who: CharacterBody3D, holds := "m4") -> void:
	who.equip_weapon(holds)
	who._ammo[holds]["reserve"] = 10
	who.health = 30.0
	who.armor = 0.0


func _race(row: Dictionary) -> void:
	var title: String = row["title"]
	var keeper: Node3D = row["keeper"]
	var thing: Variant = row["thing"]
	var node: Node3D = row["node"]
	var spot: Vector3 = p.zone.to_local(node.global_position)
	put(spot + Vector3.UP * 0.4)
	for t in 60:
		if thing is not Object or not "grounded" in thing or thing.grounded:
			if thing is not Dictionary or thing["grounded"]:
				break
		await get_tree().physics_frame
	await ticks(3)
	var pair: Array[CharacterBody3D] = [p.player, _rival]
	if dice.randf() < 0.5:
		pair.reverse()
	# Each from a rolled side that the prompt itself offers it from.
	var spots: Array[Vector3] = []
	for who in pair:
		var at := _place_by(keeper, thing, node, who)
		if at.is_finite():
			spots.append(at)
	ok("%s can be reached" % title, spots.size() == 2, spots)
	if spots.size() < 2:
		return
	for k in 2:
		pair[k].global_position = spots[k]
		_needy(pair[k])
		_look_at(pair[k], node)
	var before := [_worth(pair[0]), _worth(pair[1]), _shared()]
	_press(keeper, pair[0])
	ok("%s opens for whoever is first" % title, _is_empty(thing))
	ok("%s gives something" % title, _worth(pair[0]) != before[0] or _shared() != before[2])
	ok("%s gives the other nothing yet" % title, _worth(pair[1]) == before[1])
	before = [_worth(pair[0]), _worth(pair[1]), _shared()]
	for again in dice.randi_range(1, 3):
		for who: CharacterBody3D in [pair[1], pair[0]]:
			# With this one empty, the key may be for one that stands next to it.
			if _offered(keeper, who) in [null, thing]:
				_press(keeper, who)
	if keeper.has_method("search"):
		keeper.search(thing)
	else:
		keeper.open(thing)
	ok("%s gives nothing twice" % title, [_worth(pair[0]), _worth(pair[1]), _shared()] == before, [before, _worth(pair[0]), _worth(pair[1]), _shared()])
	_race_pickups(title, pair)
	row["raced"] = true
	await ticks(45)
	ok("%s stands open" % title, _is_open(thing))
	before = _shared()
	p.trading._watch_loot()  # The wallet pays for every container that it sees opened.
	ok("%s is paid for once" % title, _shared() == before, [before, _shared()])


## Both walk over everything that fell out, in the same step.
func _race_pickups(title: String, pair: Array[CharacterBody3D]) -> void:
	for pickup: Pickup in p.loot._all_pickups():
		pickup.age = 5.0  # The others have only just come out, and nobody can take those yet.
		pickup._pose()
		# Weapons are taken with the key, the rest by walking up. A key there could open a neighbour.
		var gun := pickup.kind == Pickup.Kind.WEAPON
		for who in pair:
			_needy(who, "glock" if pickup.weapon == "m4" else "m4")
			who.global_position = pickup.global_position + Vector3.DOWN * Pickup.HOVER
		var before := [_worth(pair[0]), _worth(pair[1])]
		_press(p.loot, pair[0], gun)
		var first := _worth(pair[0])
		_press(p.loot, pair[1], gun and _offered(p.loot, pair[1]) == null)
		ok("%s: one of them gets the %s" % [title, Pickup.Kind.keys()[pickup.kind].to_lower()], first != before[0] and _worth(pair[1]) == before[1] and not pickup.is_ready(), [before, first, _worth(pair[1])])


func _look_at(who: CharacterBody3D, node: Node3D) -> void:
	var way := (node.global_position - who.global_position).slide(Vector3.UP)
	who.look_yaw = atan2(-way.x, -way.z)


func _place_by(keeper: Node3D, thing: Variant, node: Node3D, who: CharacterBody3D) -> Vector3:
	var own: CharacterBody3D = keeper._player
	keeper._player = who
	var found := Vector3.INF
	for t in 40:
		who.global_position = node.global_position + _any_way() * dice.randf_range(0.7, 2.0)
		_look_at(who, node)
		if _target(keeper) == thing:
			found = who.global_position
			break
	keeper._player = own
	return found


func _offered(keeper: Node3D, who: CharacterBody3D) -> Variant:
	var own: CharacterBody3D = keeper._player
	keeper._player = who
	var thing: Variant = _target(keeper)
	keeper._player = own
	return thing


# What the key would open for whoever the keeper is asked about.
func _target(keeper: Node3D) -> Variant:
	if keeper == p.loot:
		return null if keeper._weapon_near() else keeper._crate_near()
	if keeper == p.wrecks:
		return keeper._near()
	if keeper.has_method("_in_reach"):
		return keeper._in_reach()
	var spot: Vector3 = p.zone.to_local(keeper._player.global_position)
	return keeper._cache_near(keeper.Sites.into(spot)) if keeper.Sites.inside(spot) else null


class Guest:
	var link := Enet.new()
	var id := 0
	var claims := 0
	var told := 0
	var climbs := 0
	var looks := 0

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": "QA", "ticket": "", "look": {}, "vaults": 1}, true))
		link.received.connect(_on_packet)
		link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe())

	func close() -> void:
		if link.peer:
			link.peer.peer_disconnect_now()
		link.poll()
		link.close()

	func _on_packet(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
		match String(data.get("op", "")):
			"welcome":
				id = int(data.get("id", 0))
			"look":
				looks += 1
			"drop_claim":
				claims += 1
			"drop":
				told += int(data.get("phase") == "claimed")
			"ow_vault":
				climbs += 1
