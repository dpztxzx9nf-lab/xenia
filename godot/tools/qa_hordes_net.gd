extends "res://tools/qa_base_walls_net.gd"
## Hordes in the world of a real server, with three guests on one machine: they walk while nobody is
## there, everybody is told where, a shot turns one, and near somebody they are the server's zombies.
## godot --headless --path godot res://tools/qa_hordes_net.tscn -- --insecure --port=7794

const Hordes := preload("res://scripts/world_gen/hordes/hordes.gd")

const Houses := preload("res://scripts/world_gen/hordes/packed_houses.gd")

var _told: Dictionary[int, Array] = {}


func _ready() -> void:
	Engine.max_fps = 0
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7794
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	Engine.max_fps = 0
	for pack: Dictionary in _server._packs:
		if not pack.get("horde", false):
			pack["rest"] = 1e9
	await ticks(60)
	var hordes: Hordes = _server.hordes
	ok("hordes walk before anybody comes", hordes.bands.size() == 4 and hordes._walking() == 2, hordes.bands.keys())
	for slot: int in hordes.bands.keys():
		hordes.end(slot)
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.link.received.connect(func(_from: ENetPacketPeer, data: Dictionary, _reliable: bool) -> void:
			if data.get("op") == "snap":
				_told[guest.id] = data["ow"]["hordes"])
		await _join(guest)
	var roads := Places.field().roads
	var road := roads.line(&"bay_highway")
	var at := roads.point(road["first"] + 214)
	put(_owner, at + Vector3(400, 0, 0))
	put(_friend, at + Vector3(410, 0, 0))
	put(_stranger, at + Vector3(420, 0, 0))
	var slot := hordes.start(at, 22, {"road": roads.lines.find(road), "i": road["first"] + 214, "dir": -1})
	await settle(60)
	ok("everybody is told of one", _told.size() == 3 and _told.values().all(func(rows: Array) -> bool: return Hordes.checked(rows).size() == 1 and int(rows[0][4]) == 22), _told)
	ok("from where it is", Vector2(_told[_owner.id][0][1], _told[_owner.id][0][2]).distance_to(Hordes._flat(hordes.row(slot)["at"])) < 3.0)
	ok("while none of them is up", up().is_empty())
	put(_owner, Vector3(at.x + 200, at.y, at.z))
	await settle(10)
	rec(_owner).get_or_add("pose", {})["w"] = "m4"
	_server._hear_shot(rec(_owner), false)
	await settle(40)
	ok("a shot by one of them turns it", hordes.bands[slot]["why"] == Hordes.Why.SHOTS and int(_told[_friend.id][0][10]) == Hordes.Why.SHOTS, hordes.bands[slot])
	put(_owner, hordes.row(slot)["at"] + Vector3(75, 0, 0))
	await hunt(1500, func() -> bool: return up().size() >= Hordes.BODIES)
	ok("near them they are the server's zombies", up().size() >= Hordes.BODIES and up().size() <= Hordes.BODIES + 8, up().size())
	ok("and the rest is still told", int(_told[_owner.id][0][4]) == hordes.size_of(slot) and hordes.size_of(slot) == 22, _told[_owner.id])
	await hunt(3000, func() -> bool:
		for zombie: Node3D in up():
			for n in 4:
				_server._land_hit(rec(_owner), zombie.arena_id, 6.0, Zombie.Zone.BODY)
		return not hordes.bands.has(slot))
	await settle(40)
	ok("killed to the last, it is gone for everybody", not hordes.bands.has(slot) and _told.values().all(func(rows: Array) -> bool: return rows.is_empty()), _told)
	var spot := Hordes._flat(at) + Vector2(500, 300)
	slot = hordes.start(Vector3(spot.x, 0, spot.y), 20, {"goal": spot, "why": Hordes.Why.NOISE})
	hordes._stand(slot)
	await settle(40)
	ok("everybody is told of the same crowd", hordes.is_crowd(slot) and _told.values().all(func(rows: Array) -> bool: return rows.size() == 1 and int(rows[0][4]) == hordes.size_of(slot) and int(rows[0][10]) == Hordes.Why.CROWD and int(rows[0][6]) == 0), _told)
	hordes.end(slot)
	var house: Houses.House = Houses.all()[Houses.all().find_custom(func(one: Houses.House) -> bool: return one.pad == &"desert_rose_motel" and one.what == &"lodging")]
	var key: int = _server.shared.stock.key_of(house.bag)
	_server.shared.stock._put(key, 0.0)
	slot = hordes.fill(house, 0.7)
	ok("a building that fills up has a pack in it again", not _server.shared.stock.is_empty(key))
	await settle(40)
	ok("everybody is told which building is full", _told.values().all(func(rows: Array) -> bool: return rows.size() == 1 and Houses.at(Vector2(rows[0][1], rows[0][2])) == house), _told)
	put(_owner, house.doors[0] + house.way_out(house.doors[0]) * 30.0)
	await hunt(1500, func() -> bool: return up().size() >= Hordes.BODIES)
	var inside := up().filter(func(each: Node3D) -> bool: return house.has(_server.zone.to_local(each.global_position), 0.5)).size()
	ok("the server's infected stand in its rooms", up().size() >= Hordes.BODIES and inside >= Hordes.BODIES - 3, [up().size(), inside])
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func up() -> Array:
	return _server._zombies.values().filter(func(each: Node3D) -> bool: return _server.hordes.owns(int(each.get_meta("pack"))) and not each.dead)
