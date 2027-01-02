extends "res://tools/qa_matches_play.gd"
## A fight in the open and a raid, played with real input in the real game against somebody who only
## sends what another game would.
##
##   godot --headless --path godot res://tools/qa_raids_play.tscn -- --no-signin
##       as on the relay, where each game answers for its own player and base
##   godot --headless --path godot res://tools/qa_raids_play.tscn -- --no-signin --server
##       a real world server decides, and the base is raided while its owner is away

const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const Fights := preload("res://scripts/coop/open_fights.gd")
const BAYS := {"0": {"kind": "vault", "tier": 1}, "2": {"kind": "generator", "tier": 1}}

var bases: Node3D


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
	var online := "--server" in OS.get_cmdline_user_args()
	if online:
		await _join_server()
		for pack in _server._packs:
			pack["rest"] = 1e9
	else:
		Net.set_process(false)
		Net.connected = true
		Net.local_id = 1
		Net.peers = {2: true}
		await _start()
		_keep_world()
	m = p.matches
	bases = p.player_bases
	await ticks(30)
	await _fight()
	if online:
		await _raid_away()
	else:
		await _raided()
		await _strike_guest()
	friend = null
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_raids_play  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func tell(op: String, words: Dictionary) -> void:
	words["op"] = op
	words["t"] = op
	if _server:
		friend.link.send(words, true)
	else:
		Net.message.emit(friend.id, words)


func their_row(at: Vector3) -> Dictionary:
	return {"uid": friend.uid(), "owner": "Sam", "clan": "", "shared": true, "walls": 1, "gate_locked": true, "at": WorldNet.pack_vec3(at), "yaw": 0.0, "bays": BAYS,
		"crew": {}, "stash_hardware": 300, "stash_scrap": 40, "shut_down": true}


func _fight() -> void:
	var spot := _surface()
	place(spot + Vector3.UP * 0.1)
	friend.at = spot + Vector3(0, 0, -10.0)
	await ticks(90)
	p.fights._let_be = Fights.LET_BE
	if _server:
		_server.shared.raids._clock += Fights.LET_BE + 1.0
	else:
		tell("ow_fight", {"d": 2.0, "z": 0})
		await ticks(4)
		ok("nobody hurts this player just after they arrive", p.player.health == p.player.max_health, p.player.health)
		p.fights._wait = 1e9  # Nobody reads what is sent here, so it is held back to look at.
	await aim_at(friend.at + Vector3.UP * 1.1)
	var marked: int = p.player.hits_marked
	await click()
	await ticks(20)
	ok("a shot in the open lands on another player", p.player.hits_marked > marked, p.player.hits_marked)
	if _server:
		var rec: Dictionary = _server._by_id[friend.id]
		ok("and the server takes it off their health", rec["health"] < 100.0 and rec["health"] > 20.0, rec["health"])
	else:
		ok("and they are told", p.fights._hits.has(friend.id) and p.fights._hits[friend.id][0] > 0.5, p.fights._hits)
		p.fights._wait = 0.0
	var before: float = p.player.health
	tell("ow_fight", {"to": Net.local_id, "d": 2.0, "z": 0})
	await ticks(20)
	ok("theirs hurt this player, who fired first", absf(before - p.player.health - 36.0) < 1.5, [before, p.player.health])
	ok("and does not end them", not p.player.dying)
	for i in 6:
		tell("ow_fight", {"to": Net.local_id, "d": 50.0, "z": 0})
		await ticks(12)
	ok("enough of them bring this player down", p.player.dying, p.player.health)
	await _get_up()


func _get_up() -> void:
	if _server:
		_server._respawn_player(_server._by_id[Net.local_id])
		await ticks(20)
	p.player.respawn()
	await wait_for(func() -> bool: return not p.player.dying, 12.0)
	ok("and up again", not p.player.dying)
	if _server:
		var mine: Dictionary = _server._by_id[Net.local_id]
		mine["armor"] = 100.0
		p.player.armor = 100.0
		_server.hurt_player(mine, 30.0)
		await ticks(20)
		ok("armor from the stand takes a hit here and on the server", is_equal_approx(p.player.armor, 70.0) and p.player.health == 100.0 and mine["health"] == 100.0, [p.player.armor, p.player.health])
		_server.hurt_player(mine, 90.0)
		await ticks(30)
		ok("and the rest goes through", p.player.armor == 0.0 and absf(p.player.health - mine["health"]) < 0.6 and mine["health"] < 100.0, [p.player.armor, p.player.health, mine["health"]])
	p.player.equip_weapon("m4")
	await ticks(10)


## This player's own base, hit by somebody else. There is no server to ask, so this game decides.
func _raided() -> void:
	p.trading.add_hardware(5000)
	p.trading.add_scrap(5000)
	place(_surface() + Vector3.UP * 0.1)
	friend.at = _surface() + Vector3(0, 0, 60)
	await ticks(60)
	ok("a base goes up", bases.plant_core(_surface()), bases.last_error)
	bases.rank = 5  # Older checks still fill every bay.
	tell("ow_base", {"do": "strike", "k": "f".repeat(48), "rows": [["w0", 5.0, 0]]})
	await ticks(4)
	ok("without a vault it cannot be raided", bases.wear.is_empty(), bases.wear)
	ok("a vault goes in", bases.place_or_upgrade("vault", 0), bases.last_error)
	bases.stash_hardware = 300
	bases.stash_scrap = 40
	bases.save_state()
	friend.at = bases.bay_spot(0) + Vector3(0, 0, -2.5)
	await ticks(30)
	for i in 120:
		tell("ow_base", {"do": "strike", "k": "f".repeat(48), "rows": [["b0", 50.0, 0]]})
		await ticks(12)
		if bases.stage_of("b0") == 2:
			break
	ok("a raider breaks the vault open", bases.stage_of("b0") == 2, bases.wear)
	ok("half of it falls out", bases.loose == Vector2i(150, 20), bases.loose)
	for n in 2:
		tell("ow_base", {"do": "ask", "what": "loot", "n": n + 1, "k": "f".repeat(48), "to": 1, "hardware": 0, "scrap": 0})
		await ticks(6)
	ok("the raider takes that, once", bases.stash_hardware == 150 and bases.stash_scrap == 20, [bases.stash_hardware, bases.stash_scrap])
	ok("everything that was built is still there", bases.tier_of("vault") == 1 and bases.planted(), bases._bays)
	var news := {"n": 77, "rev": 3, "hardware": 50, "scrap": 5, "news": [["took", "Sam", 0, 1]], "wear": {}, "loose": [0, 0], "gate": true}
	bases._hear_away(news)
	bases._hear_away(news)
	ok("what was lost while away is lost once", bases.stash_hardware == 100 and bases.stash_scrap == 15, [bases.stash_hardware, bases.stash_scrap])
	bases.save_state()
	bases.load_state()
	bases._hear_away(news.merged({"rev": 5, "hardware": 70, "scrap": 5}, true))
	ok("and if more has gone since, only that", bases.stash_hardware == 80 and bases.stash_scrap == 15, [bases.stash_hardware, bases.stash_scrap])
	var kept: Dictionary = SAVES["bases"].read()
	ok("the save knows of it", kept.has("loose") and kept.has("away"), kept.keys())


func _strike_guest() -> void:
	var at := Places.stand([&"camp", 160.0, 120.0])
	tell("ow_base", {"do": "row", "row": their_row(at)})
	await ticks(20)
	var base: Node3D = bases.guests.get(friend.id)
	ok("their base stands here", base != null and base._planted and base._near)
	if base == null:
		return
	place(base.part_spot("w3") * 1.0 + (base.part_spot("w3") - at).normalized() * 7.0 + Vector3.UP * 0.4)
	friend.at = at
	await ticks(40)
	bases._strike_wait = 1e9
	await aim_at(base.part_spot("w3") + Vector3.UP * 1.1)
	await click()
	ok("a shot at their gate is told to them", base._blows.has(["w3", 0]), base._blows)
	base._blows.clear()
	var gate: Vector3 = base.part_spot("w3")
	var out := (gate - at).slide(Vector3.UP).normalized()
	ok("a stray shot at infected who are at their gate is not", not _strikes(base, gate + out * 1.5))
	ok("nor one at infected beyond the wall, on the way it went", not _strikes(base, gate - out * 12.0))
	ok("infected somewhere else are no excuse", _strikes(base, gate + out.cross(Vector3.UP) * 25.0) and _strikes(base, gate - out * 60.0))
	ok("nor are dead ones", _strikes(base, gate + out * 1.5, true))
	ok("but one that this very blast killed is", not _strikes(base, gate + out * 1.5, true, true))


class Infected extends Node3D:
	var dead := false

	func just_fell() -> bool:
		return is_in_group(&"fallen_zombies")


## Whether a shot at the gate counts while one of the infected stands at `spot`.
func _strikes(base: Node3D, spot: Vector3, dead := false, now := false) -> bool:
	var one := Infected.new()
	one.dead = dead
	p.zone.add_child(one)
	one.position = spot
	if now:
		one.add_to_group(&"fallen_zombies")
	else:
		p._zombies[-7] = one
	base._blows.clear()
	base.struck("w3", 5.0, &"")
	var counts: bool = not base._blows.is_empty()
	base._blows.clear()
	p._zombies.erase(-7)
	one.free()
	return counts


## The owner leaves, and this player breaks in with a rifle.
func _raid_away() -> void:
	var at := _surface()
	friend.at = at
	tell("ow_base", {"do": "hello", "k": "f".repeat(48)})
	await ticks(20)
	tell("ow_base", {"do": "row", "row": their_row(at)})
	await ticks(40)
	ok("their base stands here", bases.guests.has(friend.id))
	friend.link.peer.peer_disconnect_now()
	for i in 6:
		friend.link.poll()
	friend.at = Vector3.ZERO
	await wait_for(func() -> bool: return bases.guests.keys().any(func(id: int) -> bool: return id < 0), 15.0)
	var away: Array = bases.guests.keys().filter(func(id: int) -> bool: return id < 0)
	ok("and still does once they have left", away.size() == 1, bases.guests.keys())
	if away.is_empty():
		return
	var base: Node3D = bases.guests[away[0]]
	place(base.part_spot("w3") + (base.part_spot("w3") - at).normalized() * 7.0 + Vector3.UP * 0.4)
	await ticks(60)
	var took := await _shoot_down(base, "w3")
	ok("rifle fire breaks the gate", base.stage_of("w3") == 2, "%.1f s" % took)
	place(base.bay_spot(0) + (at - base.bay_spot(0)).normalized() * 4.0 + Vector3.UP * 0.4)
	await ticks(60)
	took = await _shoot_down(base, "b0")
	ok("and the vault", base.stage_of("b0") == 2, "%.1f s" % took)
	await wait_for(func() -> bool: return base.loose != Vector2i.ZERO)
	ok("half of it falls out", base.loose == Vector2i(150, 20), base.loose)
	place(base.bay_spot(0) + (at - base.bay_spot(0)).normalized() * 1.8 + Vector3.UP * 0.4)
	await ticks(30)
	var had := Vector2i(p.trading.hardware, p.trading.scrap)
	ok("the game offers it", "Take 150 hardware" in ", ".join(offers()), offers())
	await hold_key(1.6)
	await ticks(40)
	ok("holding the key takes it", Vector2i(p.trading.hardware, p.trading.scrap) - had == Vector2i(150, 20), [had, p.trading.hardware, p.trading.scrap])
	ok("and then there is nothing left", base.loose == Vector2i.ZERO and not "Take $" in ", ".join(offers()), offers())


func _shoot_down(base: Node3D, part: String) -> float:
	await aim_at(base.part_spot(part) + Vector3.UP * 1.0)
	Input.action_press("attack")
	var spent := 0
	while spent < 1800 and base.stage_of(part) < 2:
		p.player._ammo["m4"]["mag"] = 30
		_server._by_id[Net.local_id]["health"] = 100.0
		if spent % 60 == 0:
			await aim_at(base.part_spot(part) + Vector3.UP * 1.0)
			spent += 16
		await ticks(4)
		spent += 4
	Input.action_release("attack")
	await ticks(10)
	return spent / 60.0
