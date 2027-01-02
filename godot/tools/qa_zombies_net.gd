extends Node
## A real 60 Hz world server and two guests on one machine: everything that sets a zombie
## apart must reach both, in the same message zombies have always been sent in.
## godot --headless --path godot res://tools/qa_zombies_net.tscn -- --insecure --port=7790

const Zombie := preload("res://scripts/zombie.gd")
const Variants := preload("res://scripts/zombie_variants.gd")
const Gear := preload("res://scripts/zombie_gear.gd")
const Places := preload("res://scripts/world_gen/live_places.gd")

var fails := 0
var _server: Node
var _a := Guest.new()
var _b := Guest.new()
var _next := 600
var _strip := Vector3.ZERO  # The runway: flat, open and away from every pack.


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		for guest: Guest in [_a, _b]:
			guest.link.poll()
			if guest.id > 0 and i % 3 == 0:
				guest.pose()


## Snapshots leave every third tick, so this is long enough for the news to arrive.
func news() -> void:
	await ticks(9)


func add(variant: int, gap: float, outfit := -1, aside := 0.0) -> CharacterBody3D:
	_next += 1
	while outfit >= 0 and Gear.outfit_for(_next) != outfit:
		_next += 1
	var kind := Zombie.Kind.RUNNER if variant == Variants.FRESH else Zombie.Kind.WALKER
	return _server._make_zombie(_next, _server.zone.to_global(_strip + Vector3(gap, 0, aside)), kind, variant == Variants.CRAWLER, 0, Variants.first_state(variant), PI * 0.5)


func clear() -> void:
	for id: int in _server._zombies.keys():
		_server._zombies[id].free()
		_server._zombies.erase(id)
	for guest: Guest in [_a, _b]:
		guest.forget()


func stand(guest: Guest, spot: Vector3, creeping := false) -> void:
	guest.at = _server.zone.to_global(spot)
	guest.creeping = creeping
	var rec: Dictionary = _server._by_id[guest.id]
	rec["last_pose"] = guest.at
	rec["body"].global_position = guest.at
	rec["health"] = 100.0
	rec["downed"] = false


## Both guests' own copies agree with the server's zombie.
func agree(z: CharacterBody3D) -> bool:
	var right := true
	for guest: Guest in [_a, _b]:
		var copy: CharacterBody3D = guest.shown.get(z.arena_id)
		right = right and copy != null and copy.variant == z.variant and copy.crawling == z.crawling and copy.posted == z.posted and copy.armor_stage == z.armor_stage and copy.kind == z.kind and copy.humanoid.look == z.humanoid.look
	return right


func _ready() -> void:
	seed(5)
	_strip = Places.stand([&"airfield", -80.0, -170.0]) + Vector3.UP * 0.1
	_server = load("res://scripts/dedicated_server.gd").new()
	add_child(_server)
	_a.title = "Ann"
	_b.title = "Ben"
	for guest: Guest in [_a, _b]:
		guest.host = self
		guest.zone = _server.zone
		guest.open(_server.port)
	for i in 300:
		await ticks(1)
		if _a.id > 0 and _b.id > 0:
			break
	ok("two guests are in", _a.id > 0 and _b.id > 0)
	for pack in _server._packs:
		pack["awake"] = false
		pack["rest"] = 9999.0
	clear()
	stand(_a, _strip)
	stand(_b, _strip + Vector3(-3, 0, 1))

	var z := add(Variants.ARMORED, 30.0, Gear.Outfit.RIOT)
	z.notice_range = 0.0
	await news()
	ok("both see the riot gear", agree(z) and _a.shown[z.arena_id].humanoid.gear.has(Gear.Part.HELMET))
	var full: float = z.health
	_a.hit(z.arena_id, 1.0, Zombie.Zone.VEST)
	await news()
	ok("the server takes the armor off a hit", absf(full - z.health - Gear.THROUGH[Gear.Outfit.RIOT][0]) < 0.01, "%.2f of 1.00" % (full - z.health))
	_b.hit(z.arena_id, 2.5, Zombie.Zone.VEST)
	await news()
	ok("both see the vest crack", z.armor_stage[0] == Gear.Stage.CRACKED and agree(z), _a.flags(z))
	z.health = 50.0
	_a.hit(z.arena_id, 6.0, Zombie.Zone.VEST)
	_b.hit(z.arena_id, 4.0, Zombie.Zone.HELMET)
	await news()
	ok("both see vest and helmet gone", z.armor_stage == ([Gear.Stage.GONE, Gear.Stage.GONE] as Array[int]) and agree(z) and not _b.shown[z.arena_id].humanoid.gear.worn[1].visible, _b.flags(z))

	z = add(Variants.PLAIN, 1.2)
	z.wits = null
	z.player = _server._by_id[_a.id]["body"]
	z._take_hold()
	await news()
	var told := [_a.held.duplicate(), _b.held.duplicate()]
	ok("both hear who is held", z.grips() and told == [[z.arena_id, _a.id], [z.arena_id, _a.id]] and _b.flags(z) & Variants.GRIPS != 0, told)
	z.let_go()
	await news()
	ok("and that it is over", _a.held.is_empty() and _a.flags(z) & Variants.GRIPS == 0)
	clear()
	stand(_a, _strip)
	await news()
	z = add(Variants.PLAIN, 34.0)
	z.notice_range = 0.0
	await news()
	ok("a plain zombie is sent as before", _a.flags(z) == 0)
	_a.hit(z.arena_id, 4.6, Zombie.Zone.LEGS)
	await news()
	ok("both see a leg shot turn it into a crawler", z.crawling and not z.dead and agree(z) and _a.flags(z) & ~Variants.FLOORED == 1, "%.2f health" % z.health)
	_b.hit(z.arena_id, 4.6, Zombie.Zone.HEAD)
	await news()
	ok("both see it die", not _server._zombies.has(z.arena_id) and _a.died.has(z.arena_id) and _b.died.has(z.arena_id))

	clear()
	stand(_a, _strip, true)
	stand(_b, _strip + Vector3(-3, 0, 1), true)
	await news()
	z = add(Variants.LURKER, 22.0)
	var close := add(Variants.LURKER, 3.4)
	await ticks(30)
	z.notice_range = 4.0
	close.notice_range = 2.0
	ok("both see the idle ones stand while two people creep by", z.posted and close.posted and agree(z) and agree(close), _a.flags(z))
	_a.shoot(true)
	await news()
	ok("a suppressed shot stirs only the near one", z.posted and not close.posted and agree(z) and agree(close))
	_b.shoot(false)
	await news()
	ok("a loud one stirs the other, for everyone", not z.posted and agree(z), _b.flags(z))
	ok("shots reach the other players again", _a.shots == 1 and _b.shots == 1, [_a.shots, _b.shots])

	clear()
	stand(_a, _strip)
	stand(_b, _strip + Vector3(-3, 0, 1))
	z = add(Variants.HOWLER, 18.0)
	var other := add(Variants.PLAIN, 46.0)
	other.notice_range = 4.0
	var idle := add(Variants.LURKER, 36.0, -1, 1.0)
	var saw := [0, 0]
	for i in 200:
		await ticks(1)
		saw[0] += int(_a.shown.has(z.arena_id) and _a.shown[z.arena_id]._howl_heard)
		saw[1] += int(_b.shown.has(z.arena_id) and _b.shown[z.arena_id]._howl_heard)
	ok("both hear the howl", saw[0] > 0 and saw[1] > 0 and _a.howls == 1 and _b.howls == 1, [_a.howls, _b.howls])
	ok("it brings the others, idle or not", other.is_called() and other._chasing and not idle.posted and agree(idle))

	clear()
	z = add(Variants.FRESH, 22.0)
	var flank := add(Variants.FLANKER, 24.0)
	var burst := false
	var spent := false
	var dodged := 0
	for i in 420:
		await ticks(1)
		if _a.shown.has(z.arena_id):
			burst = burst or _a.shown[z.arena_id].humanoid.frantic
			spent = spent or _a.shown[z.arena_id].humanoid.winded
		if z._swing_in > 0.0 and z._swing_in < 0.1 and i > dodged:
			# Out of the way at the last moment.
			dodged = i + 30
			var away := _strip + Vector3(0, 0, 9.0 if _a.at.distance_to(_server.zone.to_global(_strip)) < 3.0 else 0.0)
			stand(_a, away)
			stand(_b, away + Vector3(-3, 0, 1))
	ok("a guest sees the sprint and the stumble", burst and spent, [burst, spent])
	ok("the server knows which way people look", Variants.facing(_server._by_id[_a.id]["body"], _server).is_equal_approx(Vector3.FORWARD))
	ok("a flanker is the same one everywhere", agree(flank) and _a.shown[flank.arena_id].humanoid.sneaking)
	var worst := 0.0
	for guest: Guest in [_a, _b]:
		for id: int in guest.shown:
			worst = maxf(worst, guest.shown[id].global_position.distance_to(_server._zombies[id].global_position))
	ok("copies stay where the server has them", worst < 1.6, "%.2f m at most" % worst)

	# Nobody has a body on the server that would stop a leap.
	clear()
	stand(_a, _strip)
	stand(_b, _strip + Vector3(-30, 0, 1))
	z = add(Variants.PLAIN, 7.0)
	z.kind = Zombie.Kind.RUNNER
	z.provoke(_server._by_id[_a.id]["body"])
	var nearest := INF
	var struck := false
	for i in 300:
		await ticks(1)
		nearest = minf(nearest, (z.global_position - _a.at).slide(Vector3.UP).length())
		struck = struck or float(_server._by_id[_a.id]["health"]) < 100.0
	ok("a leap ends in front of whoever it was at, and still hurts", nearest > 0.6 and struck, "%.2f m, hurt %s" % [nearest, struck])
	stand(_a, _server.zone.to_local(z.global_position) + Vector3(0.2, 0, 0))
	await ticks(45)
	ok("and it gives way when they walk into it", (z.global_position - _a.at).slide(Vector3.UP).length() > 0.6, "%.2f m" % (z.global_position - _a.at).slide(Vector3.UP).length())

	# What was in the gun goes along with a hit, see ammo_types.gd.
	clear()
	var lost := {}
	for round: String in ["", "hp", "ap"]:
		z = add(Variants.ARMORED, 30.0, Gear.Outfit.POLICE)
		z.health = 50.0
		await ticks(4)
		_a.link.send({"op": "ow_hits", "h": [[z.arena_id, 1.0, Zombie.Zone.VEST] + ([0, AmmoTypes.code(round)] if round != "" else [])]}, true)
		await ticks(20)
		lost[round] = 50.0 - z.health
	ok("armor-piercing goes through a vest on the server too, hollow points hardly", lost["hp"] > 0.0 and lost["hp"] < lost[""] and lost["ap"] > lost[""] * 1.5, lost)

	# A full world still fits in one packet.
	clear()
	for i in _server.MAX_ACTIVE:
		z = add([Variants.ARMORED, Variants.HOWLER, Variants.FRESH][i % 3], 12.0 + i, -1, float(i % 5) - 2.0)
		if i % 3 == 0:
			z.take_hit(20.0, Zombie.Zone.HELMET)
		z._howl_left = 1.0 if i % 3 == 1 else 0.0
	_a.largest = 0
	await news()
	ok("a full world fits in a packet", _a.shown.size() == _server.MAX_ACTIVE and _a.largest < WorldNet.MAX_PACKET, "%d zombies, %d of %d bytes" % [_a.shown.size(), _a.largest, WorldNet.MAX_PACKET])
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## A guest's game, cut down to what it does with zombies.
class Guest:
	var title := ""
	var host: Node
	var zone: Node3D
	var link := EnetLink.new()
	var id := 0
	var at := Vector3.ZERO
	var creeping := false
	var held: Array = []
	var shown := {}
	var rows := {}
	var died := {}
	var shots := 0
	var howls := 0
	var largest := 0

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": title, "ticket": "", "look": {}}, true))
		link.received.connect(_heard)
		link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe())

	func pose() -> void:
		link.send({"op": "pose", "p": WorldNet.pack_vec3(at), "q": [0, 0, 0, 1], "s": 0.0, "cr": creeping, "w": "ak47"}, false)

	func hit(zombie: int, amount: float, where: int) -> void:
		link.send({"op": "ow_hits", "h": [[zombie, amount, where]]}, true)

	func shoot(quiet: bool) -> void:
		var shot := {"t": "shot", "from": WorldNet.pack_vec3(at), "ends": [WorldNet.pack_vec3(at + Vector3(9, 0, 0))]}
		if quiet:
			shot["q"] = 1
		link.send(shot, true)

	func flags(zombie: Node) -> int:
		# Whether it looks at somebody comes and goes.
		var got := int(rows.get(zombie.arena_id, [0, 0, 0, 0, 0, 0, 0, 0, -1])[8])
		return got if got < 0 else got & ~Variants.WATCHES

	func forget() -> void:
		for copy: Node in shown.values():
			copy.free()
		shown.clear()
		rows.clear()

	func _heard(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
		match String(data.get("op", "")):
			"welcome":
				id = int(data["id"])
				at = WorldNet.vec3(data["spawn"])
			"shot":
				shots += 1
			"snap":
				largest = maxi(largest, JSON.stringify(data).to_utf8_buffer().size())
				_show(data["ow"])

	func _show(state: Dictionary) -> void:
		held = state["held"].map(func(n: float) -> int: return int(n))
		for row: Array in state["dead"]:
			died[int(row[0])] = true
			if shown.has(int(row[0])):
				shown[int(row[0])].free()
				shown.erase(int(row[0]))
		for row: Array in state["z"]:
			var number := int(row[0])
			var bits := int(row[8])
			if died.has(number):
				continue
			rows[number] = row
			var copy: CharacterBody3D = shown.get(number)
			if copy == null:
				copy = CharacterBody3D.new()
				copy.set_script(Zombie)
				copy.arena_id = number
				copy.kind = int(row[7])
				copy.crawling = bits & 1 == 1
				copy.variant = Variants.of(bits)
				copy.start_state = bits
				copy.replica = true
				copy.position = zone.to_global(Vector3(row[1], row[2], row[3]))
				host.add_child(copy)
				copy.remove_from_group("zombies")
				shown[number] = copy
			var was: float = copy._howl_left
			copy.target_position = zone.to_global(Vector3(row[1], row[2], row[3]))
			copy.target_yaw = float(row[4])
			copy.target_speed = float(row[5])
			copy.show_state(bits)
			howls += int(was <= 0.0 and copy._howl_left > 0.0)
