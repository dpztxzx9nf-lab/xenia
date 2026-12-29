extends "res://tools/qa_coop_shared_net.gd"
## The bases of players against the zombies of a real world server, with three guests on one machine:
## the same solids as in a player's own game, a gate that is open or shut, bases that come and go
## with their owners, two on the same ground, and what all of it costs.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_walls_net.tscn -- --insecure --port=7796

const Compound := preload("res://scripts/player_bases/player_base_compound.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Zombie := preload("res://scripts/zombie.gd")

const HUNT := 900  # Ticks.
const BAYS := {"0": {"kind": "vault", "tier": 1}, "1": {"kind": "garage", "tier": 2}, "2": {"kind": "generator", "tier": 1}, "4": {"kind": "turret", "tier": 3}, "6": {"kind": "gunsmith", "tier": 1}}

var _site := Vector3.ZERO


func _ready() -> void:
	Engine.max_fps = 0
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7796
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	Engine.max_fps = 0
	for pack in _server._packs:
		pack["rest"] = 1e9
	await ticks(8)
	for guest: Guest in [_owner, _friend, _stranger]:
		await _join(guest)
	ok("all three are welcomed", _owner.id > 0 and _friend.id > 0 and _stranger.id > 0)
	_site = Places.stand([&"camp", 160.0, 120.0])
	await _same_solids()
	await _shut()
	await _gate()
	await _packs_stay_out()
	await _moved()
	await _come_and_go()
	await _neighbours()
	await _cost()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _join(guest: Guest) -> void:
	guest.id = 0
	guest.open(_server.port)
	for i in 4000:
		OS.delay_msec(1)  # The frames would outrun the network.
		await ticks(1)
		if guest.id > 0:
			break
	guest.say("ow_base", {"do": "hello", "k": guest.secret})
	await settle(20)


## Long enough for the network, and for the server to have put up what it heard of.
func settle(count := 12) -> void:
	for i in count:
		OS.delay_msec(2)
		await ticks(1)


func tell(guest: Guest, at: Vector3, locked := true, tier := 2, yaw := 0.0) -> void:
	guest.say("ow_base", {"do": "row", "row": {"uid": guest.uid(), "owner": "Ann", "walls": tier, "gate_locked": locked, "at": WorldNet.pack_vec3(at), "yaw": yaw, "bays": BAYS}})
	await settle()


func walls() -> Dictionary:
	return _server.shared.walls.standing


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, Places.height_at(x, z), z)


func zombie(spot: Vector3, kind := Zombie.Kind.RUNNER) -> CharacterBody3D:
	var made: CharacterBody3D = _server.raise_held(ground(spot.x, spot.z) + Vector3.UP * 0.1, kind, 0)
	made.notice_range = 60.0
	made.wits = null  # These know where everybody is, and try the walls for it.
	return made


func clear() -> void:
	for each: Node in _server._zombies.values():
		each.free()
	_server._zombies.clear()


func inside(each: Node3D) -> bool:
	return _server.shared.walls.inside(_server.zone.to_local(each.global_position))


## Everybody hunts for a while. Nobody dies of it.
func hunt(count: int, done := Callable()) -> void:
	for i in count:
		for guest: Guest in [_owner, _friend, _stranger]:
			if guest.id > 0 and _server._by_id.has(guest.id):
				rec(guest)["health"] = 100.0
				rec(guest)["downed"] = false
		await ticks(1)
		if done.is_valid() and done.call():
			return


static func solids(base: Node3D) -> Array[String]:
	var found: Array[String] = []
	for shape: CollisionShape3D in base.find_children("*", "CollisionShape3D", true, false):
		var kind := shape.shape
		var size: Variant = kind.size if kind is BoxShape3D else [kind.radius, kind.height] if kind is CylinderShape3D else kind.points
		found.append("%s %s %s" % [kind.get_class(), size, shape.global_transform])
	found.sort()
	return found


func _same_solids() -> void:
	for tier in [1, 3]:
		for locked: bool in [true, false]:
			await tell(_owner, _site, locked, tier, 0.7)
			var game := Compound.new()
			game._zone = _server.zone
			game._planted = true
			_server.zone.add_child(game)
			game.read_row(rec(_owner)["base"])
			game._raise()
			var here := solids(walls()[_owner.id]) if walls().has(_owner.id) else []
			ok("the server's base is as solid as the one people see, walls %d, gate %s" % [tier, "shut" if locked else "open"], here.size() > 40 and here == solids(game), here.size())
			game.free()
	ok("and it draws nothing", walls()[_owner.id].find_children("*", "GeometryInstance3D", true, false).is_empty())


func _shut() -> void:
	await tell(_owner, _site)
	put(_owner, _site + Vector3(2.5, 0.1, 2.5))
	put(_friend, _site + Vector3(300, 0, 0))
	put(_stranger, _site + Vector3(300, 0, 0))
	await settle(30)
	for i in 12:
		zombie(_site + Vector3(-6 + (i % 3) * 6, 0, 20).rotated(Vector3.UP, (i / 3) * PI * 0.5), Zombie.Kind.values()[i % 3])
	var got_in := false
	rec(_owner)["hurt_age"] = 99.0
	for i in HUNT:
		await hunt(1)
		got_in = got_in or _server._zombies.values().any(inside)
	ok("nobody gets through shut walls from any side", not got_in)
	ok("or hurts anybody behind them", rec(_owner)["hurt_age"] > 90.0)
	ok("though they are right outside", _server._zombies.values().filter(func(each: Node3D) -> bool: return each.global_position.distance_to(rec(_owner)["body"].global_position) < 26.0).size() >= 10)
	clear()


func _gate() -> void:
	var out: Array[Node3D] = []
	for i in 4:
		out.append(zombie(_site + Vector3(-3 + i * 2, 0, 19)))
	await hunt(240)
	ok("they wait at the shut gate", not out.any(inside))
	await tell(_owner, _site, false)
	await hunt(HUNT, func() -> bool: return out.all(inside))
	ok("they come in once it opens", out.filter(inside).size() >= 3, out.map(inside))
	rec(_owner)["hurt_age"] = 99.0
	await hunt(HUNT, func() -> bool: return rec(_owner)["hurt_age"] < 1.0)
	ok("and then they do hurt", rec(_owner)["hurt_age"] < 1.0)
	clear()
	# One stands right in the gateway as it shuts.
	put(_owner, _site + Vector3(0, 0.1, 2.5))
	var caught := zombie(_site + Vector3(0, 0, Catalog.COMPOUND))
	caught.home_range = 0.5
	caught.chase_speed = 0.0
	await tell(_owner, _site, true)
	await hunt(60)
	var off: Vector3 = _server.zone.to_local(caught.global_position) - _site
	ok("one in the gateway is pushed out of it, not up or through the ground", absf(off.z - Catalog.COMPOUND) > 0.35 and absf(off.z - Catalog.COMPOUND) < 2.5 and absf(caught.global_position.y - _server.zone.to_global(ground(_site.x, _site.z + 14.0)).y) < 0.8, off)
	clear()


func _packs_stay_out() -> void:
	put(_owner, _site + Vector3(60, 0.1, 0))
	await settle(30)
	var pack: Dictionary = _server._packs[0]
	var was := [pack["at"], pack["spread"]]
	pack["at"] = _site
	pack["spread"] = 24.0
	for i in 30:
		_server._spawn_from(0)
	var born: Array = _server._zombies.values()
	ok("a pack that lives here rises outside the walls", born.size() >= 15 and not born.any(inside), born.size())
	clear()
	pack["at"] = was[0]
	pack["spread"] = was[1]
	pack["left"] = 0


## Its owner takes the base to another place while infected are after it.
func _moved() -> void:
	put(_owner, _site + Vector3(2.5, 0.1, 2.5))
	await tell(_owner, _site)
	var there := ground(_site.x + 60.0, _site.z)
	var hunting := zombie(_site + Vector3(0, 0, 20))
	var attacks: RefCounted = _server.shared.attacks
	attacks.rows[_owner.id] = attacks._row(0, 0.0, 20.0)
	attacks.rows[_owner.id]["held"][hunting.arena_id] = hunting
	attacks._brief(walls()[_owner.id], hunting)
	attacks.draw.groups.append({"whose": _owner.id, "pack": 1, "cause": 0, "n": 3, "took": 3, "gap": 150.0, "side": 0.0, "lost": 0.0})
	await settle(30)
	ok("an attack is on", attacks.rows.has(_owner.id) and hunting.siege != null)
	var roaming := zombie(there + Vector3(3, 0, 4))
	roaming.set_physics_process(false)
	var pad: Vector3 = walls()[_owner.id]._garage_pad()
	var parked: Dictionary = _server._buggies.values()[0]
	var was: Array = parked["state"]["p"]
	parked["state"]["p"] = WorldNet.pack_vec3(_server.zone.to_global(pad + Vector3.UP * 0.5))
	await tell(_owner, there, true, 2, 0.4)
	await settle(30)
	ok("a base that moves has its walls at the new place, and only there", walls().size() == 1 and walls()[_owner.id].core_at().distance_to(there) < 0.1 and _server.shared.walls.inside(there + Vector3(3, 0, 3)) and not _server.shared.walls.inside(_site), walls().size())
	var stands: Vector3 = _server.zone.to_local(WorldNet.vec3(parked["state"]["p"]))
	ok("a vehicle left in the old garage is let down to the ground", absf(stands.y - Places.height_at(stands.x, stands.z) - 0.5) < 0.06 and pad.y - Places.height_at(pad.x, pad.z) > 0.1, [stands, pad])
	parked["state"]["p"] = was
	ok("and everything in it", walls()[_owner.id]._bays == Rules.clean({"uid": _owner.uid(), "at": WorldNet.pack_vec3(there), "yaw": 0.4, "bays": BAYS})["bays"])
	ok("nobody is shut in there", not inside(roaming))
	ok("those who were after it give up", not attacks.rows.has(_owner.id) and hunting.siege == null and attacks.draw.coming(_owner.id) == 0)
	clear()
	await tell(_owner, _site)


func _come_and_go() -> void:
	_owner.close()
	for i in 4000:
		OS.delay_msec(1)
		await ticks(1)
		if not _server._by_id.has(_owner.id):
			break
	await settle()
	ok("the walls go when their owner does", walls().is_empty() and _server.zone.find_children("Compound*", "", true, false).is_empty())
	put(_friend, _site + Vector3(6, 0.1, 5))
	await settle(30)
	var here: Array[Node3D] = [zombie(_site + Vector3(9, 0, -3)), zombie(_site + Vector3(-4, 0, 11)), zombie(_site + Vector3(0, 0, 0))]
	for each in here:
		each.set_physics_process(false)
	_owner.link = Enet.new()
	await _join(_owner)
	await tell(_owner, _site)
	ok("a saved base stands again once they are back", walls().has(_owner.id))
	ok("without shutting anybody in", not here.any(inside), here.map(func(each: Node3D) -> Vector3: return _server.zone.to_local(each.global_position) - _site))
	for each in here:
		each.set_physics_process(true)
	await hunt(300)
	ok("and they stay out", not here.any(inside))
	clear()
	_owner.say("ow_base", {"do": "gone"})
	await settle()
	ok("a base that is given up is gone here too", walls().is_empty())


func _neighbours() -> void:
	# The friend came before the owner, who has just joined again.
	await tell(_owner, _site)
	await tell(_friend, _site + Vector3(10, 0, 0))
	await tell(_stranger, ground(_site.x, _site.z - Catalog.MIN_GAP))
	ok("of two on the same ground the first comer's stands, and one next door as well", walls().keys().size() == 2 and walls().has(_friend.id) and walls().has(_stranger.id), walls().keys())
	put(_stranger, ground(_site.x, _site.z - Catalog.MIN_GAP) + Vector3(2.5, 0.1, 2.5))
	put(_friend, _site + Vector3(12.5, 0.1, 2.5))
	put(_owner, _site + Vector3(300, 0, 0))
	await settle(30)
	var between: Array[Node3D] = []
	for i in 6:
		between.append(zombie(_site + Vector3(-6 + i * 3, 0, -21)))
	await hunt(HUNT / 2)
	ok("those between two bases get into neither", not between.any(inside))
	clear()
	_friend.say("ow_base", {"do": "gone"})
	await settle()
	ok("the other one stands as soon as the ground is free", walls().has(_owner.id) and walls().size() == 2)
	for guest: Guest in [_owner, _stranger]:
		guest.say("ow_base", {"do": "gone"})
	await settle()


## Eight walled bases and as many zombies as the world ever has, all of them at the walls.
func _cost() -> void:
	put(_owner, _site + Vector3(2.5, 0.1, 2.5))
	put(_friend, _site + Vector3(300, 0, 0))
	put(_stranger, _site + Vector3(300, 0, 0))
	await settle(30)
	var alone := await _busy(false)
	var walled := await _busy(true)
	print("COST per tick, median: %.2f ms with no base, %.2f ms with eight" % [alone, walled])
	ok("which leaves time in a tick", walled < 1000.0 / WorldNet.TICK_HZ)


func _busy(built: bool) -> float:
	var raised := 0
	if built:
		for i in 8:
			var spot := _site if i == 0 else ground(_site.x + (i % 3) * 45.0, _site.z + (i / 3) * 45.0)
			var row := Rules.clean({"uid": _owner.uid(), "walls": 3, "gate_locked": true, "at": WorldNet.pack_vec3(spot), "yaw": 0.0, "bays": BAYS})
			var base := preload("res://scripts/player_bases/server_base.gd").new()
			base._zone = _server.zone
			_server.zone.add_child(base)
			var from := Time.get_ticks_usec()
			base.follow(row)
			raised = maxi(raised, Time.get_ticks_usec() - from)
			_server.shared.walls.standing[9001 + i] = base
		print("COST of putting one up: %.1f ms at most" % (raised / 1000.0))
	_server.shared.walls._wait = 1e9 if built else 0.0
	for i in 34:
		zombie(_site + Vector3(-12 + (i % 9) * 3, 0, 19).rotated(Vector3.UP, (i % 4) * PI * 0.5), Zombie.Kind.WALKER)
	await hunt(180)
	var took: Array[int] = []
	for i in 300:
		var from := Time.get_ticks_usec()
		await hunt(1)
		took.append(Time.get_ticks_usec() - from)
	took.sort()
	clear()
	if built:
		for id: int in _server.shared.walls.standing.keys():
			_server.shared.walls.standing[id].free()
		_server.shared.walls.standing.clear()
		_server.shared.walls._wait = 0.0
	return took[took.size() / 2] / 1000.0
