extends "res://tools/qa_base_siege_net.gd"
## People with guns in the world of a real server, with three guests on one machine: a squad on the
## road and a crew that comes for a base. Everybody who is near hears of the same ones, they hurt and
## can be hurt, and what happens to the base and to the bag happens to all.
## godot --headless --path godot --fixed-fps 60 res://tools/qa_base_crew_net.tscn -- --insecure --port=7795

const Crew := preload("res://scripts/player_bases/base_crew.gd")
const Desk := preload("res://scripts/coop/raider_desk.gd")

var m: Desk


func _ready() -> void:
	Engine.max_fps = 0
	seed(4)
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7795
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	Engine.max_fps = 0
	m = _server.raiders
	for squad in m.squads:
		squad.roles.clear()
		squad.rest = 1e9
	for pack in _server._packs:
		pack["rest"] = 1e9
	await ticks(8)
	siege().clock = func() -> float: return _clock
	for guest: Guest in [_owner, _friend, _stranger]:
		await _join(guest)
	_site = Places.stand([&"camp", 160.0, 120.0])
	await _road()
	if not await _comes():
		print("DONE fails=", fails)
		get_tree().quit(1)
		return
	await _breaks_in()
	await _bag_and_truck()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func rows(guest: Guest) -> Array:
	var told := guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_raid" and data.has("r"))
	return told[-1]["r"] if not told.is_empty() else []


func news(guest: Guest, part: String) -> Array:
	var found: Array = []
	for data in guest.log:
		if data["op"] == "ow_raid" and data.has(part):
			found.append_array(data[part])
	return found


func forget() -> void:
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.log.clear()


## The same with a little real time for every step, which what they hear and see goes by.
func slow_hunt(count: int, done: Callable) -> void:
	for i in count / 4:
		OS.delay_msec(8)
		await hunt(4)
		if done.call():
			return


## A squad on its way along the road, as in a game played alone.
func _road() -> void:
	var squad: RefCounted = m.squads[2]
	var spot := Places.stand([&"desert_rose_motel", -40.0, 30.0])
	WorldStimuli.darkness = 0.0
	squad.roles.assign([1, 0])
	squad.numbers.assign([0, 1])
	squad.spot = Vector2(spot.x, spot.z)
	put(_owner, ground(spot.x, spot.z + 90.0) + Vector3.UP * 0.1)
	put(_friend, ground(spot.x + 4.0, spot.z + 100.0) + Vector3.UP * 0.1)
	put(_stranger, ground(spot.x + 900.0, spot.z) + Vector3.UP * 0.1)
	await hunt(400, func() -> bool: return not rows(_owner).is_empty() and not rows(_friend).is_empty())
	ok("whoever comes near a squad on the road is told where each of them is", rows(_owner).size() == 2 and rows(_friend).size() == 2, [rows(_owner), squad.spot, m.raiders.size()])
	ok("and whoever is far away is not", rows(_stranger).is_empty())
	var lead: Node3D = squad.leader()
	var had: Vector3 = m.shared(lead.global_position)
	put(_owner, had + lead._look.slide(Vector3.UP).normalized() * 18.0 + Vector3.UP * 0.2)
	forget()
	await slow_hunt(1500, func() -> bool: return not _owner.log.filter(func(data: Dictionary) -> bool: return data["op"] == "hurt").is_empty())
	await settle(12)
	var hurts := _owner.log.filter(func(data: Dictionary) -> bool: return data["op"] == "hurt")
	ok("they shoot at whoever they see", not news(_owner, "s").is_empty() and not hurts.is_empty(), [news(_owner, "s").size(), hurts.size()])
	ok("who is told from where", not hurts.is_empty() and hurts[0].has("at"))
	ok("and they shout about it, once for everybody", not news(_owner, "b").is_empty() and news(_friend, "b") == news(_owner, "b"), news(_owner, "b"))
	var id: int = lead.raider_id
	var kills := int(rec(_friend).get("kills", 0))
	_friend.say("ow_raid_hit", {"h": [[id, 1.0, 0], ["x"], [id, -4.0, 0], [9999999, 5.0, 0]]})
	await settle(10)
	ok("a second player's shot counts, and rubbish does not", is_equal_approx(lead.health, lead.max_health - 1.0), lead.health)
	# A round that goes by, and then two in the legs with what was in the gun.
	var nerve: float = lead.nerve.left
	var by: Vector3 = lead.aim_center() + Vector3(0.6, 0.1, 0.0)
	_friend.say("shot", {"from": 4, "ends": "x"})
	_friend.say("shot", {"from": WorldNet.pack_vec3(rec(_friend)["body"].global_position), "ends": [WorldNet.pack_vec3(m.shared(by)), ["x"]], "q": 1})
	await settle(6)
	ok("a round that passes close by is felt, and a muffled one is known as that", lead.nerve.left < nerve and rec(_friend)["body"].get_meta(&"quiet_gun"), [nerve, lead.nerve.left])
	for i in 2:
		_friend.say("ow_raid_hit", {"h": [[id, 1.7, 2, 2]]})
	await settle(20)
	var shown := rows(_owner).filter(func(row: Array) -> bool: return int(row[0]) == id)
	ok("one shot in the legs lies there for everybody, alive", lead.can_be_helped() and shown.size() == 1 and (int(shown[0][9]) >> 5) & 3 in [1, 2] and news(_owner, "d").is_empty(), shown)
	for i in 3:
		_friend.say("ow_raid_hit", {"h": [[id, 40.0, 1]]})
	await settle(20)
	var dead := news(_owner, "d")
	ok("who falls, falls for everybody, and is one person's", dead.size() == 1 and int(dead[0][0]) == id and int(dead[0][1]) == _friend.id and int(rec(_friend)["kills"]) == kills + 1, dead)
	await _infected()
	for one in m.raiders.duplicate():
		m.hurt_raider(one, 40.0, 0)
	put(_owner, _site + Vector3(2.5, 0.1, 5))
	await settle(20)


func _infected() -> void:
	if m.raiders.filter(func(one: Node3D) -> bool: return not one.dead).is_empty():
		return
	var one: Node3D = m.raiders.filter(func(each: Node3D) -> bool: return not each.dead)[0]
	put(_owner, m.shared(one.global_position) + Vector3(0, 0.1, 120))
	put(_friend, m.shared(one.global_position) + Vector3(4, 0.1, 120))
	var prey: CharacterBody3D = _server.raise_held(ground(m.shared(one.global_position).x + 9.0, m.shared(one.global_position).z) + Vector3.UP * 0.1, Zombie.Kind.WALKER, 0)
	await hunt(900, func() -> bool: return not is_instance_valid(prey) or prey.dead)
	ok("they shoot infected too", not is_instance_valid(prey) or prey.dead or prey.health < prey.full_health)
	clear()


func crews(guest: Guest) -> Array:
	var told := heard(guest)
	return Crew.checked(told[-1].get("crews")) if not told.is_empty() else []


func crew() -> Crew:
	return siege().crews[0] if not siege().crews.is_empty() else null


## The owner's game keeps how worn the base is, and says so.
func hold_on(seconds: float, done: Callable) -> bool:
	var had := crew() != null
	for i in int(seconds * 60.0):
		for guest: Guest in [_owner, _friend, _stranger]:
			rec(guest)["health"] = 100.0
			rec(guest)["downed"] = false
		await ticks(1)
		if i % 10 == 0:
			OS.delay_msec(2)
		for data in _owner.log.filter(func(each: Dictionary) -> bool: return each.get("do") == "bites" and not each.has("seen")):
			data["seen"] = true
			for row: Array in data["rows"]:
				_wear[row[0]] = minf(100.0, float(_wear.get(row[0], 0.0)) + row[1] * Catalog.BITE / 180.0 * 100.0)
			await say_base({"held": 5, "works": {}})
		if i % 300 == 0 and crew() != null:
			print("    %5.1f %s up=%d fuse=%.1f blasts=%d carrier=%d loot=%s" % [i / 60.0, Crew.Stage.find_key(crew().stage), crew().living().size(), crew().fuse, crew().blasts, crew().carrier, crew().loot], _where())
		if crew() != null and crew().carrier > 0 and i > 1200 and i < 1800 and i % 15 == 0:
			for one: Node3D in crew().living():
				if one.raider_id == crew().carrier:
					var core: Vector3 = walls()[_owner.id].core_at()
					print("TRACE ", (m.shared(one.global_position) - core).snappedf(0.01), " go ", (m.shared(one._go) - core).snappedf(0.01) if one._go.is_finite() else null, " v ", one.velocity.snappedf(0.1), " det %.2f here %.1f stuck %.1f led %s seeking %s wait %.1f" % [one._detour, one._here_for, one._stuck, one._way != null and one._way.leads(), one._way != null and one._way._seeking, one._way._wait if one._way else 0.0], one.has_target(), base_hits(one))
		if had and crew() == null:
			return false
		if done.call():
			return true
	return false


func base_hits(one: Node3D) -> Array:
	return range(one.get_slide_collision_count()).map(func(i: int) -> Array:
		var hit: KinematicCollision3D = one.get_slide_collision(i)
		return [(hit.get_position() - one.global_position).snappedf(0.01), hit.get_normal().snappedf(0.01)])


## Where whoever has the bag is, and what is in the way.
func _where() -> Array:
	for one: Node3D in crew().living():
		if one.raider_id == crew().carrier:
			var core: Vector3 = walls()[_owner.id].core_at()
			var near: Array = []
			for n in 8 if one._stuck > 3.0 else 0:
				var hit: KinematicCollision3D = one.move_and_collide(Vector3.RIGHT.rotated(Vector3.UP, n * PI / 4.0) * 0.5 + Vector3.UP * 0.02, true)
				if hit:
					var shape: Object = hit.get_collider_shape()
					near.append([n, hit.get_collider().name, hit.get_travel().length(), hit.get_position() - one.global_position, shape.shape if shape is CollisionShape3D else null, shape.shape.get("size") if shape is CollisionShape3D else null, m.shared(shape.global_position) - core if shape is CollisionShape3D else null])
			return [m.shared(one.global_position) - core, m.shared(one._go) - core if one._go.is_finite() else null, crew().stop - core, "stuck %.1f" % one._stuck, one._way != null and one._way.leads(), one._way._known.size() if one._way else -1, near]
	return []


func _comes() -> bool:
	forget()
	await say_base({"held": 5, "works": {}})
	for guest: Guest in [_owner, _friend, _stranger]:
		put(guest, _site + Vector3(-100, 0.1, -20))
	await settle(20)
	var core: Vector3 = walls()[_owner.id].core_at()
	var night := 3
	while not Crew.comes(core, night, 5):
		night += 1
	_clock = Siege.arrives(core, night, siege().day.call()) - Siege.LEAD + 1.0
	ok("on their night a crew sets out", await hold_on(10.0, func() -> bool: return crew() != null), siege().rows)
	if crew() == null:
		return false
	await settle(30)
	ok("as many as for one person, who is in no clan", crew().size == Crew.size_for(5, 1), crew().size)
	for guest: Guest in [_owner, _friend, _stranger]:
		ok("everybody hears that it is people", not heard(guest).is_empty() and Siege.by_road(Siege.checked(heard(guest)[-1]["rows"])[0]) and crews(guest).size() == 1)
	siege().rows[_owner.id]["eta"] = 15.0
	ok("they park", await hold_on(25.0, func() -> bool: return crew().stage == Crew.Stage.WORK and crew().living().size() == crew().size), crew().stage)
	await settle(20)
	ok("each of them is there for all three", rows(_stranger).size() == crew().size and rows(_owner).size() == crew().size, rows(_stranger).size())
	ok("so is the truck, also to stand behind", int(crews(_stranger)[0][2]) == Crew.Stage.WORK and is_instance_valid(crew()._solid))
	await _cost()
	var bytes := JSON.stringify(rows(_owner)).length()
	print("TIME one word of where they are is %d letters" % bytes)
	return true


## What a server tick costs with all of them at the base, and with none of them doing anything.
func _cost() -> void:
	var took: Array = [[], []]
	for i in 240:
		var rests := i / 30 % 2 == 1
		m.set_physics_process(not rests)
		for one in m.raiders:
			one.set_physics_process(not rests)
		var from := Time.get_ticks_usec()
		await hunt(1)
		took[int(rests)].append(Time.get_ticks_usec() - from)
	for each: Array in took:
		each.sort()
	m.set_physics_process(true)
	for one in m.raiders:
		one.set_physics_process(true)
	print("TIME a tick, median: %.2f ms with a crew of %d, %.2f ms without" % [took[0][took[0].size() / 2] / 1000.0, crew().size, took[1][took[1].size() / 2] / 1000.0])


func _breaks_in() -> void:
	ok("a charge goes on the wall", await hold_on(90.0, func() -> bool: return crew().fuse > 0.0))
	await settle(70)
	ok("which all of them can see", int(crews(_stranger)[0][8]) == crew().section, crews(_stranger))
	var base: Node3D = walls()[_owner.id]
	var sect := crew().section
	var spot := Crew.charge_at(base, sect, 1.3)
	_stranger.say("ow_base", {"do": "meddle", "id": crew().id, "what": "pull"})
	await settle(10)
	ok("nobody pulls it from far away", crew().fuse > 0.0)
	put(_stranger, spot + Vector3.UP * 0.1)
	_stranger.say("ow_base", {"do": "meddle", "id": crew().id, "what": "pull"})
	await settle(20)
	ok("a second player does", crew().fuse <= 0.0 and int(crews(_owner)[0][8]) == -1)
	ok("and it lies there for whoever wants it", not _owner.lying.is_empty() and _owner.lying.keys() == _friend.lying.keys(), _owner.lying)
	put(_stranger, _site + Vector3(-100, 0.1, -20))
	ok("the next one goes off", await hold_on(120.0, func() -> bool: return crew().blasts > 0))
	await hold_on(3.0, func() -> bool: return false)
	ok("and the owner's game hears what it broke", _wear.values().any(func(worn: float) -> bool: return worn >= 100.0), _wear)


func _bag_and_truck() -> void:
	ok("one of them has the bag", await hold_on(120.0, func() -> bool: return crew() != null and crew().carrier != 0), crew().living().map(func(one: Node3D) -> Vector3: return m.shared(one.global_position) - _site))
	await settle(70)
	ok("and everybody sees who", int(crews(_friend)[0][11]) == crew().carrier)
	var who := crew()
	ok("they get away with it", await hold_on(120.0, func() -> bool: return who.stage == Crew.Stage.OFF) and who.loot)
	await settle(20)
	ok("which all three hear", heard(_stranger).any(func(data: Dictionary) -> bool: return data["rows"].any(func(row: Array) -> bool: return int(row[1]) == Siege.Phase.LOST)))
	ok("and then the road is empty", await hold_on(40.0, func() -> bool: return siege().rows.is_empty()) or siege().crews.is_empty())
	await settle(70)
	ok("for them as well", rows(_owner).is_empty(), rows(_owner))
	# Once more, and this time they are stopped. The truck is there for whoever comes first.
	_wear.clear()
	await say_base({"held": 5, "works": {}})
	siege().begin_crew(_owner.id, 40)
	siege().rows[_owner.id]["eta"] = 1.0
	await hold_on(20.0, func() -> bool: return crew().stage == Crew.Stage.WORK and crew().living().size() == crew().size)
	for one: Node3D in crew().living():
		m.hurt_raider(one, 40.0, 0)
	ok("with all of them down the night is held", await hold_on(5.0, func() -> bool: return siege().rows[_owner.id]["phase"] == Siege.Phase.HELD))
	var lay := _owner.lying.size()
	put(_friend, crew().stop + Vector3(cos(crew().side), 0, sin(crew().side)) * 2.4 + Vector3.UP * 0.1)
	_friend.say("ow_base", {"do": "meddle", "id": crew().id, "what": "search"})
	await settle(20)
	ok("what was in the truck lies there once, for everybody", _owner.lying.size() >= lay + 6 and _owner.lying.keys() == _stranger.lying.keys(), [lay, _owner.lying.size()])
	for odd: Variant in ["x", null, 1e30, -4, [1]]:
		_stranger.say("ow_base", {"do": "meddle", "id": odd, "what": odd})
		_stranger.say("ow_raid_hit", {"h": odd})
	await settle(20)
	ok("rubbish asks for nothing", _server._by_id.has(_stranger.id))
