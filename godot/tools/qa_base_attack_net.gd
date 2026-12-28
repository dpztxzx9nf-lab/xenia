extends "res://tools/qa_base_walls_net.gd"
## An attack on somebody's base in the world of a real server, with three guests on one machine:
## who may ask for one, that everybody hears of it, that only the owner is told of the damage, and
## that a section which their game says is broken lets the infected in here as well.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_attack_net.tscn -- --insecure --port=7795

const Attacks := preload("res://scripts/player_bases/base_attack.gd")

var _wear := {}


func _ready() -> void:
	Engine.max_fps = 0
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7795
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
	_site = Places.stand([&"camp", 160.0, 120.0])
	_server.shared.attacks.warning = 0.5
	_server.shared.attacks.between = 0.5
	await _ask()
	await _bitten()
	await _gone()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func say_base() -> void:
	_owner.say("ow_base", {"do": "row", "row": {"uid": _owner.uid(), "owner": "Ann", "walls": 1, "gate_locked": true, "at": WorldNet.pack_vec3(_site), "yaw": 0.0, "bays": BAYS, "wear": _wear}})
	await settle()


func attacks() -> Attacks:
	return _server.shared.attacks


func _ask() -> void:
	await say_base()
	put(_owner, _site + Vector3(300, 0, 0))
	put(_friend, _site + Vector3(310, 0, 0))
	put(_stranger, _site + Vector3(320, 0, 0))
	await settle(20)
	_owner.say("ow_base", {"do": "due"})
	await settle()
	ok("nobody comes while the owner is away", attacks().rows.is_empty())
	put(_owner, _site + Vector3(2.5, 0.1, 5))
	put(_stranger, _site + Vector3(5, 0.1, 5))
	await settle(20)
	_stranger.say("ow_base", {"do": "due"})
	await settle()
	ok("nobody can call them to somebody else's base", attacks().rows.is_empty())
	put(_stranger, _site + Vector3(320, 0, 0))
	_owner.say("ow_base", {"do": "due"})
	await settle()
	var heard := _friend.heard("ow_base", "attacks").filter(func(told: Dictionary) -> bool: return not told["rows"].is_empty())
	ok("everybody hears of an attack", attacks().rows.has(_owner.id) and heard.size() >= 1 and int(heard[-1]["rows"][0][0]) == _owner.id, heard.size())


func _bitten() -> void:
	await hunt(HUNT, func() -> bool: return attacks().rows[_owner.id]["held"].size() >= 5)
	ok("the wave is the world's own zombies", attacks().rows[_owner.id]["held"].keys().all(func(id: int) -> bool: return _server._zombies.has(id)), attacks().rows[_owner.id]["held"].size())
	await hunt(HUNT * 2, func() -> bool: return _owner.heard("ow_base", "bites").size() >= 3)
	var bites := _owner.heard("ow_base", "bites")
	ok("the owner is told what they bite", bites.size() >= 3 and Catalog.is_part(bites[0]["rows"][0][0]) and float(bites[0]["rows"][0][1]) > 0.0, bites.slice(0, 1))
	ok("and nobody else", _friend.heard("ow_base", "bites").is_empty() and _stranger.heard("ow_base", "bites").is_empty())
	ok("nobody is inside yet", not _server._zombies.values().any(inside))
	for bite: Dictionary in bites:
		for row: Array in bite["rows"]:
			_wear[row[0]] = 100
	await say_base()
	ok("what is broken is open here too", not walls()[_owner.id].gaps().is_empty(), _wear)
	await hunt(HUNT, func() -> bool: return _server._zombies.values().any(inside))
	ok("and they come in", _server._zombies.values().any(inside))
	rec(_owner)["hurt_age"] = 99.0
	put(_owner, _site + Vector3(2.5, 0.1, 5))
	await hunt(HUNT * 2, func() -> bool: return rec(_owner)["hurt_age"] < 1.0 or _owner.heard("ow_base", "bites").any(func(told: Dictionary) -> bool: return str(told["rows"]).contains("b")))
	ok("to hurt people or machines", rec(_owner)["hurt_age"] < 1.0 or _owner.heard("ow_base", "bites").any(func(told: Dictionary) -> bool: return str(told["rows"]).contains("b")))
	await _waves()


func _waves() -> void:
	var clear_now := func() -> bool:
		for id: int in _server._zombies.keys():
			for n in 4:
				_server._land_hit(rec(_owner), id, 6.0, Zombie.Zone.BODY)
		return not attacks().rows.has(_owner.id)
	await hunt(HUNT * 3, clear_now)
	var last := _friend.heard("ow_base", "attacks").filter(func(told: Dictionary) -> bool: return not told["rows"].is_empty())
	ok("once every wave is dead it is held", int(last[-1]["rows"][0][1]) == Attacks.Phase.HELD and _friend.heard("ow_base", "attacks")[-1]["rows"].is_empty(), last[-1])


func _gone() -> void:
	attacks()._rested.clear()
	_owner.say("ow_base", {"do": "due"})
	await hunt(HUNT, func() -> bool: return attacks().left_of(_owner.id) > 0 and attacks().rows[_owner.id]["held"].size() >= 3)
	ok("another one is on its way", attacks().rows.has(_owner.id) and attacks().rows[_owner.id]["held"].size() >= 3)
	_owner.close()
	for i in 4000:
		OS.delay_msec(1)
		await ticks(1)
		if not _server._by_id.has(_owner.id):
			break
	await settle()
	ok("it ends with the owner's visit, and leaves nobody behind", attacks().rows.is_empty() and _server._zombies.is_empty(), _server._zombies.size())
