extends "res://tools/qa_base_walls_net.gd"
## The horde of the night in the world of a real server, with three guests on one machine: everybody
## hears of it and sees it walk, a second player from the same clan makes it bigger, the crate after
## it is one crate for all, and it goes on when its owner leaves.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_siege_net.tscn -- --insecure --port=7797

const Siege := preload("res://scripts/player_bases/base_attack.gd").Siege

var _wear := {}
var _clock := 0.0

var _night := 0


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
	await _burns()
	await _sets_out()
	await _held()
	await _crate()
	await _leaves()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


## The first night from that one on that brings a horde, and no truck.
func _horde_night(core: Vector3, from: int) -> int:
	_night = from
	while Siege.Crew.comes(core, _night, 2):
		_night += 1
	return _night


func siege() -> Siege:
	return _server.shared.attacks.siege


## The server has the same planks on the wall as everybody's game, and its own zombies burn in the trench.
func _burns() -> void:
	await say_base({"works": {"walk": 1, "floods": 1, "trench": 1}, "ditch": 1})
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, _site + Vector3(2.5, 0.1, 5))
	await settle(30)
	var base: Node3D = walls()[_owner.id]
	ok("the server knows which side burns", base.burning_side() == 1)
	var core: Vector3 = base.core_at()
	var plank := core + Catalog.section_offset(10) * (13.3 / Catalog.COMPOUND)
	var deck: float = base.deck_top(10)
	var down := PhysicsRayQueryParameters3D.create(_server.zone.to_global(Vector3(plank.x, deck + 0.6, plank.z)), _server.zone.to_global(Vector3(plank.x, deck - 1.0, plank.z)))
	var met: Dictionary = base.get_world_3d().direct_space_state.intersect_ray(down)
	ok("and has the planks", not met.is_empty() and absf(_server.zone.to_local(met["position"]).y - deck) < 0.06, [met, deck])
	var attacks: RefCounted = _server.shared.attacks
	attacks.rows[_owner.id] = attacks._row(0, 0.0, 20.0)
	var health: Array[float] = []
	var here: Array = []
	for side in [1, 2]:
		var one := zombie(_site + Catalog.section_out(side * 7) * 19.0, Zombie.Kind.WALKER)
		one.set_physics_process(false)
		attacks.rows[_owner.id]["held"][one.arena_id] = one
		attacks._brief(base, one)
		here.append(one)
		health.append(one.health)
	await hunt(120)
	ok("a zombie in the fire is hurt, and one on another side is not", (not is_instance_valid(here[0]) or here[0].health < health[0] - 0.5) and here[1].health == health[1], here.map(func(one: Variant) -> Variant: return one.health if is_instance_valid(one) else null))
	attacks.rows.erase(_owner.id)
	clear()
	# Whoever stands at the gun on the wall fires that gun.
	await say_base({"works": {"walk": 1, "gun": 1}})
	base = walls()[_owner.id]
	var at: Array = preload("res://scripts/player_bases/base_works.gd").guns(base._ground, base.walls_tier, 1, {})[0]
	var spot: Vector3 = (Transform3D(Basis(Vector3.UP, base._yaw), base._at) * (at[1] as Transform3D)).origin
	var who := rec(_friend)
	who["pose"] = {"w": "", "mg": [0.0, 0.0, 0.0]}
	who["body"].global_position = _server.zone.to_global(spot)
	ok("the server knows the gun on the wall", _server._gun_of(who) == "cal50", _server._gun_of(who))
	who["body"].global_position = _server.zone.to_global(core)
	ok("and that nobody has it in the yard", _server._gun_of(who) == "", _server._gun_of(who))


func say_base(more := {}) -> void:
	_owner.say("ow_base", {"do": "row", "row": {"uid": _owner.uid(), "owner": "Ann", "walls": 1, "gate_locked": true, "at": WorldNet.pack_vec3(_site), "yaw": 0.0, "bays": BAYS, "wear": _wear, "held": 2, "works": {"wire": 1}}.merged(more, true)})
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
	_clock = Siege.arrives(core, _horde_night(core, 3), day) - Siege.LEAD - 5.0
	await settle(30)
	ok("nobody comes too early", siege().rows.is_empty())
	_clock += 6.0
	await hunt(600, func() -> bool: return siege().rows.has(_owner.id) and siege().rows[_owner.id]["slot"] >= 0)
	await settle(20)
	ok("one sets out for the base of whoever is in the world", siege().rows.keys() == [_owner.id], siege().rows)
	for guest: Guest in [_owner, _friend, _stranger]:
		var told := heard(guest)
		ok("everybody hears of it, and of the same", not told.is_empty() and told[-1]["rows"].size() == 1 and int(told[-1]["rows"][0][0]) == _owner.id and int(told[-1]["rows"][0][1]) == Siege.Phase.COMING and int(told[-1]["rows"][0][5]) > 200, told[-1]["rows"] if not told.is_empty() else [])
	ok("what is sent passes the check of the game that gets it", Siege.checked(heard(_friend)[-1]["rows"]).size() == 1)
	var base: Node3D = walls()[_owner.id]
	ok("a second one of the clan brings more of them", Siege.size_for(base, 2, _server._packs, 400.0) > Siege.size_for(base, 1, _server._packs, 400.0), Siege.size_for(base, 1, _server._packs, 400.0))
	ok("everybody hears how many the next one brings", heard(_friend)[-1].get("due") is Array, heard(_friend)[-1].get("due"))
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
	ok("what was in it lies there once, for everybody", _owner.lying.size() >= crate["rows"].size() and _owner.lying.keys() == _stranger.lying.keys(), _owner.lying.size())
	ok("rubbish asks for nothing", await _rubbish())


func _rubbish() -> bool:
	for odd: Variant in ["x", null, 1e30, -4, [1]]:
		_stranger.say("ow_base", {"do": "relief", "id": odd})
	await settle(20)
	return _server._by_id.has(_stranger.id)


func _leaves() -> void:
	await hunt(HUNT, func() -> bool: return siege().rows.is_empty())
	_clock = Siege.arrives(walls()[_owner.id].core_at(), _horde_night(walls()[_owner.id].core_at(), _night + 1), siege().day.call()) - Siege.LEAD + 1.0
	await hunt(600, func() -> bool: return siege().rows.has(_owner.id) and siege().rows[_owner.id]["slot"] >= 0)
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
