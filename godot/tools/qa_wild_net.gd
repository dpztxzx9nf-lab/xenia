extends "res://tools/qa_raids_play.gd"
## One real game on a real world server, and a friend who only sends what another game would: both see
## the same herd, whoever is nearer thinks for it, shots and bites reach the other, and nonsense does not.
## godot --headless --path godot res://tools/qa_wild_net.tscn -- --no-signin

const WildNet := preload("res://scripts/wildlife/wild_net.gd")
const Spawns := preload("res://scripts/wildlife/wildlife_spawns.gd")
const Zombie := preload("res://scripts/zombie.gd")

var w: Node3D


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	await _join_server()
	for pack in _server._packs:
		pack["rest"] = 1e9
	w = p.get_node("Wildlife")
	w._loose = false
	await _share()
	friend = null
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_wild_net  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func heard(op: String) -> Array:
	return friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == op)


func say(op: String, words: Dictionary) -> void:
	words["op"] = op
	words["t"] = op
	friend.link.send(words, op != WildNet.STATE)


func herd(sort: int, coats: Array, at: Vector3) -> Array:
	var key := Vector3i(7000 + sort, 1, sort)
	w._groups[key] = []
	for i in coats.size():
		var spot := at + Vector3(i * 4.0, 0, 0)
		spot.y = Spawns.Places.height_at(spot.x, spot.z)
		w._groups[key].append(w.raise_one(key, i, coats[i], spot, 0.0))
	return w._groups[key]


func row(slot: int, at: Vector3, coat: String, health := 9.0, holds := 0, pace := 0.0) -> Array:
	return [slot, at.x, at.y, at.z, 0.0, pace, holds, health, 65, 0, coat]


func _share() -> void:
	var spot := Vector3.ZERO
	for one in Spawns.herds_near(Vector2(700, -900), 1500.0):
		if Spawns.Places.field().slope_at(one["spot"].x, one["spot"].y) < 0.12:
			spot = Vector3(one["spot"].x, 0, one["spot"].y)
			break
	spot.y = Spawns.Places.height_at(spot.x, spot.z)
	place(spot + Vector3.UP * 0.2)
	friend.at = spot + Vector3(12, 0.2, 0)
	friend.at.y = Spawns.Places.height_at(friend.at.x, friend.at.z) + 0.2
	await ticks(90)
	ok("the friend stands here", not p.remotes.is_empty() and w.to_local(p.remotes.values()[0].global_position).distance_to(w.here) < 20.0)
	# What this game thinks for, the friend hears of.
	var mine := herd(7, ["elk_bull", "elk_cow", "elk_cow"], spot + Vector3(0, 0, -60))
	await wait_for(func() -> bool: return heard(WildNet.STATE).size() > 6, 4.0)
	var told := heard(WildNet.STATE)
	ok("a herd that this game raised is told of", told.size() > 6 and told[-1]["g"][0][4].size() == 3 and told[-1]["g"][0][4][0][10] == "elk_bull", told.size())
	say(WildNet.DEED, {"h": [[7007, 1, 7, 1, 1.0, spot.x, spot.y, spot.z]], "d": [], "b": []})
	await ticks(20)
	ok("a friend's shot counts, and the herd runs from it", mine[1].health < 3.5 and mine[0].mood == 2, [mine[1].health, mine[0].mood])
	say(WildNet.DEED, {"h": [[7007, 1, 7, 1, 9.0, spot.x, spot.y, spot.z]], "d": [], "b": []})
	await ticks(30)
	ok("and can kill", mine[1].dead)
	ok("which the friend is told", heard(WildNet.STATE).any(func(data: Dictionary) -> bool: return data["g"].any(func(group: Array) -> bool: return group[2] == 7 and group[4].any(func(one: Array) -> bool: return int(one[0]) == 1 and one[7] <= 0.0))))
	# A friend's shot through the lungs: it bleeds here, and that is told as well.
	mine[0].health = mine[0].full_health
	friend.log.clear()
	say(WildNet.DEED, {"h": [[7007, 1, 7, 0, 1.0, spot.x, spot.y, spot.z, 1]], "d": [], "b": []})
	await ticks(20)
	ok("where a friend's shot went in counts here", mine[0].bleed > mine[0].full_health * 0.05, mine[0].bleed)
	ok("and the friend hears that it bleeds", heard(WildNet.STATE).any(func(data: Dictionary) -> bool: return data["g"].any(func(group: Array) -> bool: return group[2] == 7 and group[4].any(func(one: Array) -> bool: return int(one[0]) == 0 and one[7] > 0.0 and int(one[6]) & 1024))))
	var flow: float = mine[0].bleed
	var twin: Node3D = w.add_deer(spot)
	twin.full_health = mine[0].full_health
	twin.told([0, spot.x, spot.y, spot.z, 0.0, 0.0, mine[0].holding(), 1.0, 0, 0, "elk_bull"])
	ok("what is told of the bleeding is near the truth", absf(twin.bleed - flow) < flow * 0.25, [twin.bleed, flow])
	twin.free()
	var torn: float = mine[0].torn
	say(WildNet.DEED, {"h": [[7007, 1, 7, 0, 0.1, spot.x, spot.y, spot.z, 4]], "d": [], "b": []})
	await ticks(20)
	ok("a friend's blast spoils the hide here", mine[0].torn > torn + 0.8, mine[0].torn)
	mine[0].torn = 1.5
	await wait_for(func() -> bool: return mine[0].dead, 20.0)
	await ticks(40)
	ok("it bleeds to death, and they are told how shot up it is", mine[0].dead and heard(WildNet.STATE).any(func(data: Dictionary) -> bool: return data["g"].any(func(group: Array) -> bool: return group[2] == 7 and group[4].any(func(one: Array) -> bool: return int(one[0]) == 0 and one[7] <= 0.0 and one[8] >= 150))), mine[0].health)
	for one: Node3D in mine:
		if is_instance_valid(one):
			one.queue_free()
	w._groups.clear()
	await ticks(3)
	# What the friend thinks for, this game follows.
	var at := spot + Vector3(-30, 0, 0)
	at.y = Spawns.Places.height_at(at.x, at.z)
	var key := Vector3i(8000, 2, 11)
	for i in 40:
		say(WildNet.STATE, {"g": [[8000, 2, 11, 0, [row(0, at + Vector3(0, 0, i * 0.3), "bison_bull", 9.0, 0, 3.0), row(1, at + Vector3(5, 0, 0), "bison_cow", 9.0, 1), row(2, at, "wyrm")]]]})
		await ticks(6)
	var theirs: Array = w._groups.get(key, [])
	ok("their herd is here too, without what does not exist", theirs.size() == 2 and theirs[0].coat == "bison_bull" and theirs[0].led_by == friend.id, theirs.size())
	if theirs.size() != 2:
		return
	ok("it walks where they say", theirs[0].position.distance_to(at + Vector3(0, 0, 11.7)) < 2.5, theirs[0].position - at)
	ok("and grazes as they say", theirs[1].wild.graze > 0.5)
	friend.log.clear()
	w.strike(theirs[1], 1.5, Zombie.Zone.BODY)
	await ticks(20)
	var hits := heard(WildNet.DEED)
	ok("a shot at it is passed on", hits.size() == 1 and is_equal_approx(hits[0]["h"][0][4], 1.5) and hits[0]["h"][0][3] == 1 and theirs[1].health < 7.6, hits)
	ok("with where it went in", hits[0]["h"][0].size() == 9 and hits[0]["h"][0][8] == -1, hits)
	say(WildNet.STATE, {"g": [[8000, 2, 11, 0, [row(0, at + Vector3(0, 0, 11.7), "bison_bull", 8.0, 1024 | 11 << 11 | 14 << 15, 3.0), row(1, at + Vector3(5, 0, 0), "bison_cow", 7.0)]]]})
	await ticks(10)
	ok("one of theirs that bleeds does so here", theirs[0].is_bleeding() and not theirs[1].is_bleeding(), [theirs[0].bleed, theirs[1].bleed])
	ok("as fast as there, and as shot up, for when this game goes on with it", absf(theirs[0].bleed / theirs[0].full_health - 0.1076) < 0.001 and is_equal_approx(theirs[0].torn, 1.4), [theirs[0].bleed / theirs[0].full_health, theirs[0].torn])
	friend.log.clear()
	w.strike(theirs[1], 0.2, Zombie.Zone.BLAST)
	await ticks(20)
	ok("a blast is passed on as one", heard(WildNet.DEED).any(func(data: Dictionary) -> bool: return data["h"][0][8] == 4), heard(WildNet.DEED))
	# A bite, where the server keeps health.
	place(w.to_local(theirs[0].global_position) + Vector3(2, 0.2, 0))
	await ticks(30)
	var rec: Dictionary = _server._by_id[Net.local_id]
	rec["health"] = 100.0
	rec["armor"] = 0.0
	rec["shield"] = 0.0
	say(WildNet.STATE, {"g": [[8000, 2, 11, 0, [row(0, at + Vector3(0, 0, 11.7), "bison_bull"), row(1, at + Vector3(5, 0, 0), "bison_cow")]]]})
	await ticks(6)
	say(WildNet.DEED, {"h": [], "d": [], "b": [[Net.local_id, 30.0, w.here.x, w.here.y, w.here.z]]})
	await ticks(40)
	ok("one of their animals can hurt this player, and the server knows", rec["health"] < 80.0 and rec["health"] > 60.0 and p.player.health < 80.0, [rec["health"], p.player.health])
	say(WildNet.DEED, {"h": [], "d": [], "b": [[Net.local_id, 60.0, w.here.x + 300.0, w.here.y, w.here.z]]})
	await ticks(20)
	ok("but not from where there is none", rec["health"] > 60.0, rec["health"])
	# They are gone, or silent.
	await wait_for(func() -> bool: return theirs[0].led_by == 0, 6.0)
	ok("once they are silent, this game takes the herd over", theirs.all(func(one: Variant) -> bool: return is_instance_valid(one) and one.led_by == 0))
	friend.log.clear()
	await ticks(60)
	ok("and says so", heard(WildNet.STATE).any(func(data: Dictionary) -> bool: return data["g"].any(func(group: Array) -> bool: return group[0] == 8000)))
	# Dressed by the friend.
	theirs[1].hit_from = w.to_global(w.here)
	theirs[1].take_hit(50.0)
	say(WildNet.DEED, {"h": [], "d": [[8000, 2, 11, 1]], "b": []})
	await ticks(20)
	ok("what a friend has dressed is gone here too", not is_instance_valid(theirs[1]) or theirs[1].is_queued_for_deletion())
	say(WildNet.STATE, {"g": [[8000, 2, 11, 0, [row(0, theirs[0].position, "bison_bull"), row(1, at, "bison_cow", 0.0)]]]})
	await ticks(10)
	ok("and word from before does not bring it back", w._groups[key].filter(func(one: Variant) -> bool: return is_instance_valid(one) and one.slot == 1 and not one.is_queued_for_deletion()).is_empty())
	# The last one of a herd, dead for a while.
	var lone: Node3D = herd(4, ["bear"], w.here + Vector3(14, 0, 0))[0]
	lone.hit_from = w.to_global(w.here)
	lone.take_hit(90.0)
	await ticks(90)
	say(WildNet.DEED, {"h": [], "d": [[7004, 1, 4, 0]], "b": []})
	await ticks(20)
	ok("a lone bear that died a while ago can be dressed by a friend too", not is_instance_valid(lone) or lone.is_queued_for_deletion())
	# The first of their herd is dead when they leave.
	var third := Vector3i(8001, 2, 7)
	for i in 6:
		say(WildNet.STATE, {"g": [[8001, 2, 7, 0, [row(0, at, "elk_bull", 0.0 if i > 2 else 5.0), row(1, at + Vector3(5, 0, 0), "elk_cow", 4.0)]]]})
		await ticks(8)
	await wait_for(func() -> bool: return w._groups[third][1].led_by == 0, 6.0)
	friend.log.clear()
	await ticks(60)
	ok("a herd whose first is dead is still told of after it changed hands", heard(WildNet.STATE).any(func(data: Dictionary) -> bool: return data["g"].any(func(group: Array) -> bool: return group[0] == 8001)))
	# What is eaten, and what the infected bit to death, on both sides.
	var buck: Node3D = herd(1, ["buck"], w.here + Vector3(20, 0, 0))[0]
	buck.hit_from = w.to_global(w.here)
	buck.take_hit(90.0)
	say(WildNet.DEED, {"m": [[7001, 1, 1, 0, 0.4, 1, 0, 0, 0, 0]]})
	await ticks(20)
	ok("a friend's wolves eat of a body here, and it will turn if their infected killed it", is_equal_approx(buck.eaten, 0.4) and buck.has_meta(&"turns_at"), buck.eaten)
	friend.log.clear()
	await ticks(30)
	ok("which the others hear", heard(WildNet.STATE).any(func(data: Dictionary) -> bool: return data["g"].any(func(group: Array) -> bool: return group[0] == 7001 and is_equal_approx(group[4][0][5], 0.4) and group[4][0][6] > 5.0)))
	for i in 5:
		say(WildNet.STATE, {"g": [[8002, 2, 1, 0, [row(0, at, "buck", 0.0 if i > 2 else 2.0, 0, 0.3 if i > 2 else 0.0)]]]})
		await ticks(8)
	var far: Node3D = w._groups[Vector3i(8002, 2, 1)][0]
	ok("and so with a body of theirs", far.dead and is_equal_approx(far.eaten, 0.3), far.eaten)
	friend.log.clear()
	far.eaten = 0.5
	w.will_turn(far)
	await wait_for(func() -> bool: return heard(WildNet.DEED).any(func(data: Dictionary) -> bool: return data["m"].any(func(mark: Array) -> bool: return is_equal_approx(mark[4], 0.5) and mark[5] == 1)), 3.0)
	ok("they are told what happened to it here", heard(WildNet.DEED).any(func(data: Dictionary) -> bool: return data["m"].any(func(mark: Array) -> bool: return mark[0] == 8002 and mark[5] == 1)), heard(WildNet.DEED))
	friend.log.clear()
	say(WildNet.DEED, {"m": [[8002, 2, 1, 0, 0.9, 1, 0, 0, 0, 0]]})
	await ticks(60)
	ok("word of a body that somebody else looks after is not passed around in circles", heard(WildNet.DEED).is_empty() and is_equal_approx(far.eaten, 0.5) and not far.has_meta(&"turns_at"), heard(WildNet.DEED))
	await wait_for(func() -> bool: return far.led_by == 0, 6.0)
	friend.log.clear()
	await ticks(60)
	ok("once they are silent, this game looks after a herd that is all dead too", far.led_by == 0 and heard(WildNet.STATE).any(func(data: Dictionary) -> bool: return data["g"].any(func(group: Array) -> bool: return group[0] == 8002)), far.led_by)
	# Bitten to death, and whoever looked after it leaves.
	for i in 5:
		say(WildNet.STATE, {"g": [[8004, 2, 1, 0, [row(0, at + Vector3(9, 0, 0), "buck", 0.0 if i > 2 else 2.0, 4 if i > 2 else 0)]]]})
		await ticks(8)
	var bitten: Node3D = w._groups[Vector3i(8004, 2, 1)][0]
	ok("a body that will get up is known here", bitten.dead and bitten.has_meta(&"turns_at"))
	await wait_for(func() -> bool: return bitten.led_by == 0, 6.0)
	bitten.set_meta(&"turns_at", 0.0)
	var crowd: Array = herd(8, range(64).map(func(_i: int) -> String: return "doe"), w.here + Vector3(0, 0, 90))
	bitten.set_meta(&"turns_at", 0.0)
	await ticks(30)
	ok("it waits while there are too many animals about", is_instance_valid(bitten) and not bitten.dressed and w.carcasses.has(bitten))
	for one: Variant in crowd:
		if is_instance_valid(one):
			one.queue_free()
	w._groups.erase(Vector3i(7008, 1, 8))
	await wait_for(func() -> bool: return w._groups.keys().any(func(name: Vector3i) -> bool: return name.z == 99), 9.0)
	ok("and gets up here when they are gone", w._groups.keys().any(func(name: Vector3i) -> bool: return name.z == 99))
	# What a dog carries away, on both sides.
	var hare: Node3D = herd(6, ["rabbit"], w.here + Vector3(12, 0, 0))[0]
	hare.hit_from = w.to_global(w.here)
	hare.take_hit(90.0)
	await wait_for(func() -> bool: return hare._gone_for > 2.2, 5.0)
	var there: Vector3 = hare.position + Vector3(-6, 0, 3)
	there.y = Spawns.Places.height_at(there.x, there.z)
	say(WildNet.DEED, {"m": [[7006, 1, 6, 0, 0.0, 2, there.x, there.y + 0.4, there.z, 1.0]]})
	await wait_for(func() -> bool: return hare.position.distance_to(there) < 0.35 and not hare._laid.is_finite(), 4.0)
	ok("a friend's dog can carry a rabbit away here", hare.position.distance_to(there) < 0.35, hare.position - there)
	for i in 34:
		say(WildNet.STATE, {"g": [[8003, 2, 6, 0, [row(0, at if i < 24 else at + Vector3(5, 0, 0), "rabbit", 1.0 if i < 3 else 0.0)]]]})
		await ticks(8)
	var theirs_too: Node3D = w._groups[Vector3i(8003, 2, 6)][0]
	ok("and theirs lies where their dog put it", theirs_too.dead and Vector2(theirs_too.position.x - at.x - 5.0, theirs_too.position.z - at.z).length() < 0.4, theirs_too.position - at)
	friend.log.clear()
	theirs_too.held_by = p
	theirs_too.position += Vector3(0, 0, 4)
	await ticks(60)
	theirs_too.held_by = null
	ok("they are told where a dog of this game takes it", heard(WildNet.DEED).any(func(data: Dictionary) -> bool: return data["m"].any(func(mark: Array) -> bool: return mark[0] == 8003 and mark[5] == 2 and absf(mark[8] - theirs_too.position.z) < 0.1)), heard(WildNet.DEED))
	# A flood.
	var other := {"id": 5}
	var passed := 0
	for i in 200:
		passed += 1 if not WildNet.server_accept(other, {"op": WildNet.STATE, "g": [[1, 1, 7, 0, [row(0, at, "doe")]]]}, 1000 + i * 5).is_empty() else 0
	ok("a flood of it is held back", passed < 25, passed)
	ok("and so are bites", WildNet.server_bite(other, {"d": 900.0}, 5000) == WildNet.HARDEST_BITE and WildNet.server_bite(other, {"d": 20.0}, 5100) == 0.0 and WildNet.server_bite(other, {"d": NAN}, 9000) == 0.0 and WildNet.server_bite(other, {"d": -40.0}, 9900) == 0.0)
