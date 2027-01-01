extends "res://tools/qa_coop_shared_net.gd"
## The ranch family on a real world server: everybody hears how they are doing, only somebody at the
## table can give, a hurt one is hurt for all, and the server's infected come at night.
## godot --headless --path godot res://tools/qa_settlements_net.tscn -- --insecure --port=7821

const Town := preload("res://scripts/settlements/settlement_plan.gd")
const OP := "ow_town"


func _ready() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7821
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	for guest: Guest in [_owner, _friend]:
		guest.open(_server.port)
		for i in 240:
			await ticks(1)
			if guest.id > 0:
				break
	ok("both are welcomed", _owner.id > 0 and _friend.id > 0)
	var rules: RefCounted = _server.shared.settled
	var row: Dictionary = rules.rows[0]
	row["rest"] = 1e9
	row["stores"] = [20.0, 20.0, 20.0]
	var frame := Town.frame_of(0)
	put(_owner, frame * Vector3(2.6, 0.2, 9.0))
	put(_friend, frame * Vector3(4.0, 0.2, 12.0))
	await ticks(60)
	_friend.say(OP, {"do": "hello"})
	await ticks(14)
	ok("who asks is told how they are", not heard(_friend).is_empty() and heard(_friend)[-1]["rows"].size() == Town.GROUPS.size(), heard(_friend).slice(-1))
	_owner.say(OP, {"do": "give", "i": 0, "store": 0, "what": "bandage"})
	_owner.say(OP, {"do": "give", "i": 7, "store": "x", "what": 3})
	_owner.say(OP, {"do": 5})
	await ticks(14)
	ok("nobody gives from across the yard", row["stores"][0] < 21.0, row["stores"])
	put(_owner, frame * Vector3(2.6, 0.2, 3.5))
	await ticks(20)
	_owner.say(OP, {"do": "give", "n": 4, "i": 0, "store": 0, "what": "bandage"})
	_owner.say(OP, {"do": "give", "i": 0, "store": 0, "what": "scrap"})
	await ticks(20)
	ok("at the table it counts", absf(row["stores"][0] - 32.0) < 1.0, row["stores"])
	ok("who gave is told so, and what is no gift is turned down", answers(_owner) == ["no", "no", "took", "no"], answers(_owner))
	ok("with the number of the gift", _owner.log.filter(func(data: Dictionary) -> bool: return data["op"] == OP and data.get("do") == "took").map(func(data: Dictionary) -> int: return int(data["n"])) == [4])
	ok("nobody else hears that", answers(_friend).is_empty(), answers(_friend))
	ok("and the friend sees it", int(heard(_friend)[-1]["rows"][0][0][0]) == 32, heard(_friend)[-1]["rows"])
	_owner.say(OP, {"do": "stock", "i": 0, "store": 0, "what": "bandage", "count": 2})
	_owner.say(OP, {"do": "stock", "i": 0, "store": 0, "what": "bandage", "count": -5})
	_owner.say(OP, {"do": "stock", "i": 0, "store": 0, "what": "bandage"})
	_friend.say(OP, {"do": "stock", "i": 0, "store": 0, "what": "bandage", "count": 3})
	await ticks(20)
	ok("what was traded at the table goes into the store, for everybody", absf(row["stores"][0] - 56.0) < 1.0 and int(heard(_friend)[-1]["rows"][0][0][0]) == 56, row["stores"])
	_owner.say(OP, {"do": "hurt", "i": 0, "k": 1})
	await ticks(40)
	ok("one who was shot lies there for everybody", int(heard(_friend)[-1]["rows"][0][6][1]) == 1, heard(_friend)[-1]["rows"])
	row["downs"][1] = 0.0
	put(_friend, frame * Vector3(-3.4, 0.2, 0.6))
	await ticks(20)
	rules.start(0, 2)
	var least := 100.0
	var most := 0
	for i in 60 * 100:
		await ticks(1)
		_server._by_id[_owner.id]["health"] = 100.0
		_server._by_id[_friend.id]["health"] = 100.0
		least = minf(least, row["wall"])
		most = maxi(most, row["out"].size())
		if not row["trouble"]:
			break
		if i == 2400:
			print("      after 40 s: ", row["wall"], " ", row["foes"].map(func(each: Variant) -> Array: return [snappedf(each.health, 0.1), (frame.affine_inverse() * _server.zone.to_local(each.global_position)).snapped(Vector3.ONE * 0.1)]))
	ok("the server's infected come for them", most >= 4 and least < 90.0, [most, least, row["won"], row["lost"]])
	ok("and everybody hears of it", heard(_friend).any(func(data: Dictionary) -> bool: return int(data["rows"][0][1]) == 1))
	print("      most ", most, " wall ", least, " won ", row["won"], " lost ", row["lost"], " left ", row["out"].size(), " ", row["out"].filter(func(id: int) -> bool: return _server._zombies.has(id)).map(func(id: int) -> Array: return [snappedf(_server._zombies[id].health, 0.1), (frame.affine_inverse() * _server.zone.to_local(_server._zombies[id].global_position)).snapped(Vector3.ONE * 0.1)]))
	for guest: Guest in [_owner, _friend]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func heard(guest: Guest) -> Array:
	return guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == OP and data.has("rows"))


func answers(guest: Guest) -> Array:
	return guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == OP and data.has("do")).map(func(data: Dictionary) -> String: return data["do"])
