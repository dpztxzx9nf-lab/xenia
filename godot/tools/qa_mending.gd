extends "res://tools/qa_matches_play.gd"
## Healing and armor in the shared world: the real game and a second player on a real world server.
##
##   godot --headless --path godot res://tools/qa_mending.tscn -- --no-signin

const Mends := preload("res://scripts/coop/mends.gd")

var entry: Dictionary


func _ready() -> void:
	Engine.max_fps = 0
	_clean_up()
	Career.use_qa_account(CAREER)
	WeaponBuild._path = BUILDS
	WeaponBuild._load()
	for id: String in SAVES:
		SAVES[id].path = _file(id)
	SkillTrees.save_override = SKILLS
	Book.path = RIVALS
	await _join_server()
	for pack in _server._packs:
		pack["rest"] = 1e9
	m = p.matches
	entry = _server._by_id[Net.local_id]
	await ticks(60)
	await _heals()
	await _plates()
	await _pack()
	await _stew()
	await _limits()
	await _blood()
	await _bite()
	await _friend()
	await _quick()
	await _down()
	friend = null
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_mending  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


## Like a timer, but the friend's link goes on being read. One that nobody reads for seconds loses packets,
## and what is sent for sure then waits behind them for about as long again.
func rest(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await ticks(1)


func hurt(amount: float) -> void:
	_server.hurt_player(entry, amount)
	for n in 30:
		p.survival.bleeding = false  # That has a check of its own.
		await ticks(1)


func _heals() -> void:
	await hurt(60.0)
	ok("a hit counts here and there", absf(p.player.health - 40.0) < 0.6 and entry["health"] == 40.0, [p.player.health, entry["health"]])
	var hits := [0]
	var count := func(_amount: float, _stopped: bool) -> void: hits[0] += 1
	p.player.hurt.connect(count)
	var gave: float = p.player.heal(35.0)
	var least: float = p.player.health
	for i in 40:
		await ticks(1)
		least = minf(least, p.player.health)
	ok("a medkit heals for good", gave > 30.0 and absf(p.player.health - 40.0 - gave) < 0.6, [gave, p.player.health])
	ok("on the server too", absf(float(entry["health"]) - 40.0 - gave) < 0.6, entry["health"])
	ok("without a dip on the way", least > 74.0 and hits[0] == 0, [least, hits[0]])
	p.player.hurt.disconnect(count)


func _plates() -> void:
	entry["health"] = 100.0
	await ticks(30)
	p.player.armor = 0.0
	p.player.add_armor(50.0)
	await ticks(30)
	await hurt(30.0)
	ok("found armor takes a hit", p.player.armor == 20.0 and absf(p.player.health - 100.0) < 0.6 and entry["health"] == 100.0, [p.player.armor, p.player.health, entry["health"]])
	await hurt(40.0)
	ok("and what it cannot take goes through", p.player.armor == 0.0 and entry["health"] == 80.0 and absf(p.player.health - 80.0) < 0.6, [p.player.armor, p.player.health, entry["health"]])


## Out of the pack, with the key for it.
func _pack() -> void:
	var goods: Node = p.logistics
	await hurt(30.0)
	var before: float = p.player.health
	goods.pack.add("medkit")
	goods.pack.add("armor")
	for thing: String in ["medkit", "armor"]:
		for i in goods.pack.slots.size():
			if String(goods.pack.slots[i].get("id", "")) == thing:
				ok("the %s in the pack can be used" % thing, goods.use_item(goods.pack, i), goods.hud)
				break
	await ticks(30)
	ok("both hold", p.player.health > before + 10.0 and absf(p.player.health - entry["health"]) < 0.6 and entry["armor"] > 0.0 and absf(p.player.armor - entry["armor"]) < 0.2, [p.player.health, entry["health"], p.player.armor, entry["armor"]])
	var worn: float = p.player.armor
	p.player.give_up(0.0, 10.0)
	await ticks(30)
	ok("armor put away is off on the server too", absf(entry["armor"] - worn + 10.0) < 0.2 and absf(p.player.armor - entry["armor"]) < 0.2, [worn, entry["armor"], p.player.armor])
	ok("there are med crates in the shared world", p.loot.crates.any(func(crate: Node) -> bool: return crate.kind == p.loot.Meshes.Kind.MED))


## More room for health counts there as well.
func _stew() -> void:
	p.player.heal(200.0)
	await ticks(30)
	p.survival.grant("hearty_stew")
	p.survival.eat("hearty_stew")
	await ticks(40)
	ok("a stew makes room for more", p.player.max_health == 125.0 and absf(p.player.health - 125.0) < 0.6 and entry["health"] == 125.0, [p.player.max_health, p.player.health, entry["health"]])
	entry["armor"] = 0.0
	await hurt(25.0)
	ok("and a hit comes off that", entry["health"] == 100.0 and absf(p.player.health - 100.0) < 0.6, [p.player.health, entry["health"]])


## A game that only says that it healed gets no more than anybody could find.
func _limits() -> void:
	var rec := {"health": 10.0}
	var gave := 0.0
	for i in 100:
		rec["health"] = 10.0
		Mends.count(rec, {"n": i + 1, "hp": 100.0, "ar": 0.0, "most": 100.0}, 0.0)
		gave += rec["health"] - 10.0
	ok("nobody heals without end", gave <= 300.0, gave)
	rec = {"health": 50.0, "downed": true}
	Mends.count(rec, {"n": 1, "hp": 50.0, "ar": 50.0, "most": 9999.0}, 0.0)
	ok("nor when down, nor past what a body holds", rec["health"] == 50.0 and rec["most"] == 145.0 and not rec.has("armor"), rec)
	Mends.count(rec, {"n": 2, "hp": "x", "ar": NAN, "most": 1}, 0.0)
	ok("and nonsense counts for nothing", rec["mends"] == 1)


## An open wound costs the same there as here, and can put somebody down.
func _blood() -> void:
	p.survival.bleeding = false
	entry["health"] = 100.0
	await ticks(60)
	p.survival.bleeding = true
	var from: float = entry["health"]
	await rest(5.0)
	await ticks(10)
	var cost: float = from - float(entry["health"])
	ok("a wound bleeds on the server as well", cost > 5.5 and cost < 10.5 and absf(p.player.health - float(entry["health"])) < 1.2, [cost, p.player.health, entry["health"]])
	p.survival.satchel.add_bandages(1)
	p.survival.start_wrap()
	await rest(3.5)
	from = float(entry["health"])
	await rest(2.0)
	ok("a bandage ends it there too", not p.survival.bleeding and entry["health"] == from and absf(p.player.health - from) < 0.6, [from, p.player.health, entry["health"]])
	entry["health"] = 4.0
	await ticks(30)
	p.survival.bleeding = true
	ok("left open, it puts the player down", await wait_for(func() -> bool: return p.player.dying and entry["downed"], 8.0), [p.player.health, entry["health"]])
	_server._respawn_player(entry)
	await ticks(60)
	ok("and is closed after that", not p.player.dying and not p.survival.bleeding and p.player.health > 99.0, p.player.health)
	var rec := {"health": 50.0}
	Mends.count(rec, {"n": 1, "hp": 0.0, "ar": 0.0, "most": 100.0, "bled": -40.0}, 0.0)
	ok("nobody bleeds themselves healthy", rec["health"] == 50.0, rec)


## One of the infected that the server moves gets hold of the player.
func _bite() -> void:
	var kit: Node = p.survival
	kit.played = kit.EASY_FOR + 1.0
	kit.wounds.clear()
	kit.wounds.spared = 0.0
	kit.bite_chance = 1.0
	await hurt(5.0)
	ok("harm without anybody near is no bite", kit.wounds.bite == 0.0)
	var spot := _surface()  # Nobody is hurt in the Vault, nor in the camp.
	place(spot + Vector3.UP * 0.1)
	await ticks(90)
	spot = _server.zone.to_local(entry["body"].global_position)
	var foe: Node3D = _server.raise_held(spot + Vector3(1.3, 0.2, 0), 0, 0)
	foe.wits = null
	foe.notice_range = 200.0
	foe.lose_range = 400.0
	var got: bool = await wait_for(func() -> bool:
		entry["health"] = maxf(entry["health"], 60.0)
		entry["armor"] = 0.0
		return kit.wounds.bite > 0.0, 25.0)
	ok("one that the server moves bites", got, [entry["health"], foe.global_position.distance_to(entry["body"].global_position) if is_instance_valid(foe) else -1.0, spot])
	kit.break_leg()
	await ticks(60)
	ok("a broken leg costs the same there", absf(p.player.health - float(entry["health"])) < 25.0 and kit.blocks_sprint(), [p.player.health, entry["health"]])
	kit.bleeding = true
	await rest(1.5)
	ok("the infected there smell an open wound", Mends.is_bleeding(entry, Time.get_ticks_msec() / 1000.0))
	kit.bite_chance = 0.0
	if is_instance_valid(foe):
		_server._zombies.erase(foe.arena_id)
		foe.queue_free()
	entry["health"] = 100.0
	entry["downed"] = false
	kit.bleeding = false
	await ticks(60)


func said(what: String) -> Array:
	return friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == "ow_treat" and data.get("what") == what)


## Each treats the other, over the server.
func _friend() -> void:
	var kit: Node = p.survival
	var bag: RefCounted = kit.satchel
	kit.bite_chance = 0.0
	kit.wounds.clear()
	kit.bleeding = false
	entry["health"] = 100.0
	var spot := _surface()
	place(spot + Vector3.UP * 0.1)
	friend.at = spot + Vector3(0, 0, -1.7)
	friend.shows = {"wd": 3}
	face(Vector3.FORWARD)
	await ticks(90)
	bag.take_bandage()
	while bag.bandages > 0:
		bag.take_bandage()
	await aim_at(friend.at + Vector3.UP * 1.1)
	await ticks(8)
	var body: Node3D = p.remotes[friend.id]
	ok("others see a friend limp", body.humanoid.limp == 1.0, body.wounds_seen())
	ok("without a bandage it says what is missing", p.friend_aid.prompt.asking() and p.friend_aid.prompt.key == "" or "Challenge" in str(offers()), offers())
	bag.add_bandages(2)
	await ticks(8)
	ok("with one it offers to bandage", "to bandage" in p.friend_aid.offered() and offers().size() == 1, offers())
	Input.action_press("interact")
	await rest(0.8)
	await ticks(1)
	ok("the bar runs while the key is held", p.friend_aid.working(), p.friend_aid._done)
	Input.action_release("interact")
	await ticks(4)
	ok("letting go stops it, for free", not p.friend_aid.working() and bag.bandages == 2 and said("bleeding").is_empty())
	Input.action_press("interact")
	ok("held to the end, the friend hears of it", await wait_for(func() -> bool: return not said("bleeding").is_empty(), 6.0), friend.log)
	Input.action_release("interact")
	ok("and it cost one bandage", bag.bandages == 1, bag.bandages)
	ok("from the right one", not said("bleeding").is_empty() and int(said("bleeding")[0]["id"]) == Net.local_id)
	friend.link.send({"op": "ow_treat", "id": Net.local_id, "what": "bleeding", "no": true}, true)
	await ticks(20)
	ok("if they had no use for it, it comes back", bag.bandages == 2, bag.bandages)
	friend.link.send({"op": "ow_treat", "id": Net.local_id, "what": "bleeding", "no": true}, true)
	await ticks(20)
	ok("but only once", bag.bandages == 2, bag.bandages)
	# Now the other way round.
	friend.log.clear()
	friend.shows = {}
	kit.break_leg()
	kit.bleeding = true
	await ticks(20)
	var row: Dictionary = entry["pose"]
	ok("the wounds are told", int(row.get("wd", 0)) == 3, row.get("wd"))
	entry["health"] = 50.0
	await ticks(20)
	friend.link.send({"op": "ow_treat", "id": Net.local_id, "what": "bleeding"}, true)
	await ticks(30)
	ok("a friend's bandage closes the wound and heals", not kit.bleeding and float(entry["health"]) > 68.0 and absf(p.player.health - float(entry["health"])) < 1.0, [kit.bleeding, entry["health"], p.player.health])
	await rest(0.8)
	friend.link.send({"op": "ow_treat", "id": Net.local_id, "what": "leg"}, true)
	await ticks(30)
	ok("and splints the leg", kit.wounds.splint and not kit.blocks_sprint())
	await rest(0.8)
	friend.link.send({"op": "ow_treat", "id": Net.local_id, "what": "bite"}, true)
	await ticks(30)
	ok("what is not there is turned down", said("bite").size() == 1 and said("bite")[0].get("no") == true, friend.log)
	friend.at = spot + Vector3(0, 0, -30.0)
	await ticks(60)
	friend.log.clear()
	kit.bleeding = true
	friend.link.send({"op": "ow_treat", "id": Net.local_id, "what": "bleeding"}, true)
	await ticks(30)
	ok("nobody is treated from afar", kit.bleeding and said("bleeding").size() == 1 and said("bleeding")[0].get("no") == true, friend.log)
	kit.bleeding = false
	kit.wounds.clear()
	bag.add_bandages(1)
	var hud: Node = p.hud.wheel
	kit.bleeding = true
	hud.open(KEY_X)
	hud.at = hud.items.find("aid")
	ok("the wheel can bandage", hud._states["aid"] == ["Let go to bandage", true], hud._states["aid"])
	hud.close(true)
	ok("and does", kit.wrap_left > 0.0 and kit.aid == "bandage")
	kit.cancel_wrap()
	kit.bleeding = false
	entry["health"] = 100.0
	await ticks(60)


## The gut poncho and the pills, as the server and a friend have them.
func _quick() -> void:
	const Wounds := preload("res://scripts/survival/wounds.gd")
	var quick: RefCounted = p.survival.quick
	var pack: RefCounted = p.logistics.pack
	var spot := _surface()
	place(spot + Vector3.UP * 0.1)
	friend.at = spot + Vector3(0, 0, -3.0)
	friend.shows = {"wd": Wounds.MASKED}
	await ticks(90)
	ok("a friend's poncho is seen", p.remotes[friend.id].humanoid.has_meta(&"gut_poncho") and p.remotes[friend.id].get_meta(&"masked", false))
	friend.shows = {}
	await ticks(30)
	ok("and gone when it is off", not p.remotes[friend.id].humanoid.has_meta(&"gut_poncho"))
	pack.add("poncho")
	var slot := func(id: String) -> int:
		for i in pack.slots.size():
			if String(pack.slots[i].get("id", "")) == id:
				return i
		return -1
	ok("without a body near it stays clean", not p.logistics.use_item(pack, slot.call("poncho")) and not quick.masked())
	spot = _server.zone.to_local(entry["body"].global_position)
	var foe: Node3D = _server.raise_held(spot + Vector3(1.2, 0.2, 0), 0, 0)
	await ticks(40)
	_server.wound(foe, 9999.0)
	ok("its body can be reached", await wait_for(func() -> bool: return quick.body_near() != null, 6.0))
	ok("so the poncho is smeared", p.logistics.use_item(pack, slot.call("poncho")) and await wait_for(func() -> bool: return quick.masked(), 9.0), p.survival.aid)
	await ticks(30)
	ok("and the infected of the server take them for one of their own", entry["body"].get_meta(&"masked", false) == true)
	# A wall pushes the camera close while it is put on: then it is hidden with the rest of the body.
	var rig: Node3D = p.player.camera_rig
	var body: Node3D = p.player.humanoid
	const Poncho := preload("res://scripts/survival/gut_poncho.gd")
	Poncho.wear(body, false)
	rig._camera_reach = 0.0
	rig._refresh_avatar_framing()
	Poncho.wear(body, true)
	rig._refresh_avatar_framing()
	var coat: MeshInstance3D = body.get_meta(&"gut_poncho")
	ok("a close camera does not look into it", rig._avatar_occluded and coat.layers == 1 << (rig.LOCAL_AVATAR_OCCLUDED_LAYER - 1), coat.layers)
	quick.take_off("")
	await ticks(30)
	ok("until it is off", entry["body"].get_meta(&"masked", false) == false)
	entry["health"] = 100.0
	entry["downed"] = false
	await ticks(60)


func _down() -> void:
	p.player.add_armor(40.0)
	await ticks(20)
	await hurt(400.0)
	ok("goes down", p.player.dying and entry["downed"])
	_server._respawn_player(entry)
	await ticks(60)
	ok("with no wound left", p.survival.injuries().is_empty(), p.survival.injuries())
	ok("and wakes up whole, with nothing on", not p.player.dying and p.player.armor == 0.0 and entry["armor"] == 0.0 and absf(p.player.health - entry["health"]) < 0.6, [p.player.health, entry["health"], p.player.armor])
