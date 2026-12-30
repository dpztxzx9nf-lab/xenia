extends "res://tools/qa_base_walls_net.gd"
## The horde of the night in the world of a real server, with three guests on one machine: everybody
## hears of it and sees it walk, a second player from the same clan makes it bigger, the crate after
## it is one crate for all, and it goes on when its owner leaves.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_siege_net.tscn -- --insecure --port=7797

const Siege := preload("res://scripts/player_bases/base_siege.gd")

var _wear := {}
var _clock := 0.0


func _ready() -> void:
	Engine.max_fps = 0
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7797
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	Engine.max_fps = 0
	for pack in _server._packs:
		pack["rest"] = 1e9
	await ticks(8)
	siege().clock = func() -> float: return _clock
	for guest: Guest in [_owner, _friend, _stranger]:
		await _join(guest)
	_site = Places.stand([&"camp", 160.0, 120.0])
	await _sets_out()
	await _held()
	await _crate()
	await _leaves()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func siege() -> Siege:
	return _server.shared.attacks.siege


func say_base() -> void:
	_owner.say("ow_base", {"do": "row", "row": {"uid": _owner.uid(), "owner": "Ann", "walls": 1, "gate_locked": true, "at": WorldNet.pack_vec3(_site), "yaw": 0.0, "bays": BAYS, "wear": _wear, "held": 2, "works": {"wire": 1}}})
	await settle()


func heard(guest: Guest) -> Array:
	return guest.heard("ow_base", "siege")


func bring() -> void:
	var pack: Dictionary = _server.hordes.row(siege().rows.values()[0]["slot"])
	var way: Vector3 = (pack["at"] - _site).slide(Vector3.UP).normalized()
	pack["at"] = ground(_site.x + way.x * 116.0, _site.z + way.z * 116.0)


func _sets_out() -> void:
	await say_base()
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, _site + Vector3(2.5, 0.1, 5))
	var core: Vector3 = walls()[_owner.id].core_at()
	var day: float = siege().day.call()
	_clock = Siege.arrives(core, 3, day) - Siege.LEAD - 5.0
	await settle(30)
	ok("nobody comes too early", siege().rows.is_empty())
	_clock += 6.0
	await hunt(120, func() -> bool: return siege().rows.has(_owner.id) and siege().rows[_owner.id]["slot"] >= 0)
	await settle(20)
	ok("one sets out for the base of whoever is in the world", siege().rows.keys() == [_owner.id], siege().rows)
	for guest: Guest in [_owner, _friend, _stranger]:
		var told := heard(guest)
		ok("everybody hears of it, and of the same", not told.is_empty() and told[-1]["rows"].size() == 1 and int(told[-1]["rows"][0][0]) == _owner.id and int(told[-1]["rows"][0][1]) == Siege.Phase.COMING and int(told[-1]["rows"][0][5]) > 200, told[-1]["rows"] if not told.is_empty() else [])
	ok("what is sent passes the check of the game that gets it", Siege.checked(heard(_friend)[-1]["rows"]).size() == 1)
	var base: Node3D = walls()[_owner.id]
	ok("a second one of the clan brings more of them", Siege.size_for(base, 2) == Siege.size_for(base, 1) + 4, Siege.size_for(base, 1))
	bring()


func _held() -> void:
	await hunt(HUNT * 3, func() -> bool: return siege().rows[_owner.id]["phase"] == Siege.Phase.HERE)
	ok("they come up to the walls as the world's own zombies", _server.shared.attacks.at_walls(_owner.id) > 0 and siege().rows[_owner.id]["phase"] == Siege.Phase.HERE, siege().rows)
	await hunt(HUNT * 8, func() -> bool:
		for id: int in _server._zombies.keys():
			for n in 4:
				_server._land_hit(rec(_owner), id, 6.0, Zombie.Zone.BODY)
		return siege().rows.get(_owner.id, {}).get("phase", -1) == Siege.Phase.HELD)
	await settle(20)
	ok("once they are all dead the night is held, and all hear it", int(heard(_stranger)[-1]["rows"][0][1]) == Siege.Phase.HELD and int(heard(_owner)[-1]["rows"][0][1]) == Siege.Phase.HELD, heard(_stranger)[-1])


func _crate() -> void:
	ok("a crate is on its way", siege().crates.size() == 1)
	if siege().crates.is_empty():
		return
	var crate: Dictionary = siege().crates[0]
	ok("everybody is told of the one crate", heard(_friend)[-1]["crates"].size() == 1 and heard(_friend)[-1]["crates"] == heard(_owner)[-1]["crates"])
	put(_friend, crate["at"] + Vector3(1.5, 0.1, 0))
	_friend.say("ow_base", {"do": "relief", "id": crate["id"]})
	await settle(20)
	ok("nobody opens it in the air", not crate["open"])
	crate["age"] = Siege.DOWN + 1.0
	put(_stranger, crate["at"] + Vector3(40, 0.1, 0))
	_stranger.say("ow_base", {"do": "relief", "id": crate["id"]})
	await settle(20)
	ok("nor from far away", not crate["open"])
	_friend.say("ow_base", {"do": "relief", "id": crate["id"]})
	_friend.say("ow_base", {"do": "relief", "id": crate["id"]})
	await settle(30)
	ok("a friend opens it, and all see it open", crate["open"] and int(heard(_owner)[-1]["crates"][0][6]) == 1, heard(_owner)[-1])
	var spilt := _owner.heard("ow_air", "spill")
	ok("what was in it lies there once, for everybody", spilt.size() == 1 and _stranger.heard("ow_air", "spill").size() == 1, spilt.size())
	ok("rubbish asks for nothing", await _rubbish())


func _rubbish() -> bool:
	for odd: Variant in ["x", null, 1e30, -4, [1]]:
		_stranger.say("ow_base", {"do": "relief", "id": odd})
	await settle(20)
	return _server._by_id.has(_stranger.id)


func _leaves() -> void:
	await hunt(HUNT, func() -> bool: return siege().rows.is_empty())
	_clock = Siege.arrives(walls()[_owner.id].core_at(), 4, siege().day.call()) - Siege.LEAD + 1.0
	await hunt(120, func() -> bool: return siege().rows.has(_owner.id) and siege().rows[_owner.id]["slot"] >= 0)
	ok("the next night another one", siege().on(_owner.id))
	_owner.close()
	for i in 4000:
		OS.delay_msec(1)
		await ticks(1)
		if not _server._by_id.has(_owner.id):
			break
	await settle()
	var number: int = _server.shared.book.number_of(_owner.uid())
	ok("it comes on although its owner left", number < 0 and siege().rows.keys() == [number] and siege()._band(number) != {}, siege().rows.keys())
	_clock += Siege.arrives(_site, 1, siege().day.call()) - Siege.arrives(_site, 0, siege().day.call())
	siege().call_off(number)
	await settle(40)
	ok("nobody is sent for the base of someone who is away", siege().rows.is_empty())
