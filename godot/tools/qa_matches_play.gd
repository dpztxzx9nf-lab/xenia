extends "res://tools/qa_core_loop.gd"
## A duel in the open and a match in The Pit, played with real input in the real game against
## somebody who only sends what another game would.
##
##   godot --headless --path godot res://tools/qa_matches_play.tscn -- --no-signin
##       this game keeps the world, as on the relay
##   godot --headless --path godot res://tools/qa_matches_play.tscn -- --no-signin --server
##       a real world server decides, and both are its guests

const Enet := preload("res://scripts/enet_link.gd")
const Games := preload("res://scripts/matches/match_games.gd")
const Site := preload("res://scripts/matches/pit_site.gd")
const Book := preload("res://scripts/matches/rival_book.gd")
const Phase := Games.Phase
const PORT := 7841
const RIVALS := "user://qa_core_loop_rivals.json"

var m: Node3D
var friend: Friend
var _server: Node


func _files() -> Array[String]:
	return super._files() + ([RIVALS] as Array[String])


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
	if "--server" in OS.get_cmdline_user_args():
		await _join_server()
	else:
		# There is no socket behind this, only somebody saying what another game would.
		Net.set_process(false)
		Net.connected = true
		Net.local_id = 1
		Net.peers = {2: true}
		await _start()
		_keep_world()
	m = p.matches
	await ticks(30)
	if _wanted("duel"):
		await _duel()
	if _wanted("pit"):
		await _pit()
	if _wanted("hunt"):
		await _hunt()
	if _wanted("guest") and not _server:
		await _guest()
	if _wanted("building") and not _server:  # Whose zombies would be in the way.
		await _building()
	if _wanted("seated") and not _server:
		await _seated()
	if _wanted("begun") and not _server:
		await _begun()
	if _wanted("lost"):
		await _lost()
	friend = null
	p.queue_free()
	await ticks(3)
	_clean_up()
	print("%s  qa_matches_play  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _wanted(part: String) -> bool:
	var only := Array(OS.get_cmdline_user_args()).filter(func(arg: String) -> bool: return arg.begins_with("--part="))
	return only.is_empty() or "--part=" + part in only


func _keep_world() -> void:
	p._become_keeper()
	friend = Friend.new()
	friend.id = 2
	friend.play = p
	friend.say({"do": "hello"})


## The server in a world of its own, so that its walls are not in this game's way.
func _join_server() -> void:
	var apart := SubViewport.new()
	apart.own_world_3d = true
	apart.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(apart)
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = PORT
	apart.add_child(_server)
	await ticks(8)
	Net.play_host = "127.0.0.1"
	Net.play_port = PORT
	Net.play_insecure = true
	Net.enter_shared()
	for i in 600:
		await ticks(1)
		if Net.connected:
			break
	ok("joins the world server", Net.using_dedicated and Net.local_id > 0, Net.status)
	await _start()
	Net.world_ready()
	friend = Friend.new()
	friend.play = p
	friend.server = _server
	friend.open(PORT)
	for i in 600:
		await ticks(1)
		if friend.id > 0:
			break
	ok("so does the friend", friend.id > 0)
	friend.say({"do": "hello"})


func ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame
		if friend:
			friend.tick(i)


func wait_for(what: Callable, most := 6.0) -> bool:
	for i in ceili(most * 60.0):
		if what.call():
			return true
		await ticks(1)
	return false


func place(at: Vector3) -> void:
	if _server:
		var rec: Dictionary = _server._by_id[Net.local_id]
		rec["travel_grace"] = Time.get_ticks_msec() + 3000
	put(at)


func mine() -> Dictionary:
	return m._bout


func me() -> Dictionary:
	return mine()["who"].get(Net.local_id, {}) if not mine().is_empty() else {}


func them() -> Dictionary:
	return mine()["who"].get(friend.id, {}) if not mine().is_empty() else {}


## The camera stands at a shoulder and looks a little inward, so it is turned by what is missing.
func aim_at(spot: Vector3) -> void:
	var rig: Node3D = p.player.camera_rig
	for i in 8:
		var way: Vector3 = (p.zone.to_global(spot) - rig.camera.global_position).normalized()
		var looks: Vector3 = -rig.camera.global_basis.z
		rig.yaw += wrapf(atan2(-way.x, -way.z) - atan2(-looks.x, -looks.z), -PI, PI)
		p.player.look_yaw = rig.yaw
		rig.pitch += asin(way.y) - asin(looks.y)
		await ticks(2)


func gear() -> Array:
	var pl: Node = p.player
	return [pl.owned_weapons.duplicate(), pl._ammo.duplicate(true), pl.loot_rarity.duplicate(), pl.weapon, snappedf(pl.health, 1.0), pl.armor, pl.collect_weapons]


func _duel() -> void:
	var spot := _surface()
	place(spot + Vector3.UP * 0.1)
	friend.at = spot + Vector3(0, 0, -2.0)
	var common := {"mag": p.player.mag_capacity("m4")}
	p.player.loot_rarity["m4"] = 3
	p.player.armor = 40.0
	p.player._ammo["m4"]["reserve"] = 17
	face(Vector3.FORWARD)
	await ticks(80)
	if not _server:
		p.player.health = 61.0
	await ticks(10)
	var before := gear()
	await aim_at(friend.at + Vector3.UP * 1.1)
	ok("looking at a friend offers a duel", offers().size() == 1 and "Challenge" in offers()[0], offers())
	var id: int = p._next_id
	p._next_id += 1
	var zombie: CharacterBody3D = p._make_zombie(id, p.zone.to_global(spot + Vector3(6, 0.1, 6)), false, 0, false, 0)
	p._packs[0]["left"] += 1
	await ticks(4)
	ok("but not with infected at their throats", offers().is_empty(), offers())
	p._zombies.erase(id)
	p._retire(zombie)
	await ticks(4)
	ok("and again once those are gone", offers().size() == 1, offers())
	face(Vector3.BACK)
	await ticks(10)
	ok("looking away does not", offers().is_empty(), offers())
	face(Vector3.FORWARD)
	await ticks(10)
	await aim_at(friend.at + Vector3.UP * 1.1)
	await key(KEY_E)
	ok("they are asked", await wait_for(func() -> bool: return friend.sees_ask()), m._state)
	ok("and nothing has begun", mine().is_empty() and not p.player.in_match)
	p.hud.kit._open_pack()
	friend.say({"do": "answer", "ok": true})
	ok("they say yes, and it counts down", await wait_for(func() -> bool: return not mine().is_empty() and mine()["phase"] == Phase.COUNT))
	await ticks(30)
	var middle: Vector3 = mine()["at"]
	ok("this player stands on their mark, looking at the other", here().distance_to(me()["mark"]) < 0.6 and p.player.cam_forward.dot((middle - here()).normalized()) > 0.9, [here(), me()["mark"], p.player.cam_forward])
	ok("with the backpack shut", not p.hud.kit.is_open() and not p.player.overlay_locked)
	ok("eighteen metres from them", absf(me()["mark"].distance_to(them()["mark"]) - 18.0) < 1.5, me()["mark"].distance_to(them()["mark"]))
	ok("a ring lies around them", m._rings.size() == 1)
	Input.action_press("move_forward")
	await ticks(30)
	Input.action_release("move_forward")
	ok("nobody leaves their mark early", here().distance_to(me()["mark"]) < 0.6, here())
	await click()
	ok("or shoots", them()["hp"] == 100.0)
	friend.at = them()["mark"]
	ok("then it is on", await wait_for(func() -> bool: return mine()["phase"] == Phase.LIVE))
	await ticks(20)
	ok("a rare gun holds and handles like any other", p.player._ammo["m4"]["mag"] == common["mag"] and p.player.loot_reload_scale() == 1.0 and p.player.loot_recoil_scale() == 1.0 and p.player.loot_spread_scale() == 1.0, [common, p.player._ammo["m4"]])
	await aim_at(friend.at + Vector3.UP * 1.1)
	var had: int = p.player._ammo["m4"]["mag"]
	await click()
	var shots: int = had - int(p.player._ammo["m4"]["mag"])
	ok("shots land on the other's body", await wait_for(func() -> bool: return them()["hp"] < 90.0, 1.0), them()["hp"])
	ok("and are marked", p.player.hits_marked > 0)
	await ticks(20)
	var each: float = (100.0 - them()["hp"]) / maxi(shots, 1)
	ok("a better find does not hit harder", each > 10.0 and each < 26.0, [shots, each])
	var hp: float = me()["hp"]
	p.player.take_damage(500.0)
	p.player.go_down()
	await ticks(10)
	ok("nothing in the world hurts somebody in a duel", me()["hp"] == hp and not p.player.dying)
	friend.say({"do": "hit", "to": Net.local_id, "d": 2.0, "z": 0})
	await ticks(20)
	ok("the other's shots do", is_equal_approx(me()["hp"], 64.0) and absf(p.player.health - p.player.max_health * 0.64) < 1.0, [me()["hp"], p.player.health])
	var pack: RefCounted = p.logistics.pack
	pack.add("armor")
	var plates: int = pack.count("armor")
	ok("a plate does not either, and stays in the pack", p.player.add_armor(50.0) == 0.0 and not p.logistics.use_item(pack, pack.find("armor")) and pack.count("armor") == plates and plates > 0, pack.slots)
	var target: Node3D = m._targets[friend.id]
	m._hits.clear()
	p.player._hurt_combat_target(target, 10.0, m.Target.Zombie.Zone.MELEE)
	var plain: float = m._hits[friend.id][0]
	SkillTrees.current._mods["melee_damage_mult"] = 1.25  # The Heavy Hitter skill.
	m._hits.clear()
	p.player._hurt_combat_target(target, 10.0, m.Target.Zombie.Zone.MELEE)
	ok("skills do not make a blade hit harder", SkillTrees.current.get_modifier("melee_damage_mult") > 1.0 and is_equal_approx(m._hits[friend.id][0], plain), [plain, m._hits])
	m._hits.clear()
	SkillTrees.current._mods.erase("melee_damage_mult")
	ok("healing does not help", p.player.heal(50.0) == 0.0)
	for round_number in 3:
		await wait_for(func() -> bool: return mine()["phase"] == Phase.LIVE)
		for i in 2:
			friend.say({"do": "hit", "to": Net.local_id, "d": 5.0, "z": 0})
			await ticks(14)
		if round_number == 0:
			ok("down is lying there, not dying", p.player.match_controls_locked and not p.player.dying and not me()["up"], me())
			ok("nothing was dropped", p.dropped_kits.active_own().is_empty())
			ok("and it is said who has the round", "THEIR ROUND" in m.hud.announced(), m.hud.announced())
			await wait_for(func() -> bool: return mine()["phase"] == Phase.COUNT)
			await ticks(10)
			ok("up again for the next one", not p.player.match_controls_locked and me()["up"] and here().distance_to(me()["mark"]) < 0.6)
			friend.at = them()["mark"]
	ok("three rounds and it is over", mine()["phase"] == Phase.DONE, mine())
	ok("they are told how they stand", "1 to 0" in m.hud._small.text, m.hud._small.text)
	ok("this player gets up", await wait_for(func() -> bool: return not p.player.in_match))
	await ticks(20)
	var after := gear()
	if _server:
		before[4] = after[4]  # Health out there is the server's.
	ok("with everything they had before", str(before) == str(after), [before, after])
	ok("and can move", not p.player.match_controls_locked and not p.player.match_hold)
	ok("the ring goes", await wait_for(func() -> bool: return m._rings.is_empty(), 8.0))
	ok("the score is kept", m.book.of(friend.uid()) == Vector2i(0, 1), m.book.rows)


func _pit() -> void:
	place(Site.middle() + Vector3(Site.BOARD.x, 0.2, 10.4))
	friend.at = Site.middle() + Vector3(1.0, 0.05, 11.0)
	face(Vector3.FORWARD)
	await ticks(90)
	await aim_at(Site.middle() + Site.BOARD)
	ok("the board in The Pit wants the key", offers().size() == 1 and "Ringside board" in offers()[0], offers())
	var before := gear()
	var lost: int = m.book.of(friend.uid()).y
	await key(KEY_E)
	await ticks(20)
	ok("it opens, and they are on it", m.board.is_open() and m.lobby()["who"].has(Net.local_id), m.lobby())
	ok("nobody can start alone", m.board.buttons["start"].disabled)
	friend.say({"do": "join"})
	await ticks(20)
	ok("a friend joins", m.lobby()["who"].size() == 2)
	m.board.buttons["game%d" % Games.Game.GUNS].pressed.emit()
	await ticks(20)
	ok("a game is picked", m.lobby()["game"] == Games.Game.GUNS and m.boards._board["game"].text == "GUN GAME", m.boards._board["game"].text)
	Input.action_press("interact")
	m.board.buttons["start"].pressed.emit()
	ok("and begins", await wait_for(func() -> bool: return not mine().is_empty()))
	await ticks(150)
	ok("a key held since before it began does not give up", p.player.in_match)
	Input.action_release("interact")
	await ticks(2)
	ok("the board is shut, and both stand on the floor", not m.board.is_open() and Site.on_floor(here()) and p.player.is_on_floor(), here())
	ok("with the first gun and no other", p.player.owned_weapons == ["glock"] and p.player.weapon == "glock", p.player.owned_weapons)
	friend.at = Site.spot(Vector2(-11.0, -6.0))
	await wait_for(func() -> bool: return mine()["phase"] == Phase.LIVE)
	m._ask({"do": "hit", "to": friend.id, "d": 7.0, "z": 1})
	await ticks(20)
	ok("a takedown brings the next gun", p.player.weapon == "revolver" and p.player.owned_weapons == ["revolver"], p.player.owned_weapons)
	Input.action_press("interact")
	ok("holding the key gives up", await wait_for(func() -> bool: return not p.player.in_match, 8.0))
	Input.action_release("interact")
	await ticks(20)
	var after := gear()
	if _server:
		before[4] = after[4]
	ok("and gives everything back", str(before) == str(after), [before, after])
	ok("without saving a lent gun", not DevMode.carried().has("revolver"))
	ok("that counts against them", m.book.of(friend.uid()).y == lost + 1, m.book.rows)


## Whoever has hunted has their own gun in hand again for the next round.
func _hunt() -> void:
	place(Site.middle() + Vector3(Site.BOARD.x, 0.2, 10.4))
	friend.at = Site.middle() + Vector3(1.0, 0.05, 11.0)
	await ticks(90)
	p.player.equip_weapon("m4")
	await wait_for(func() -> bool: return m._state["bouts"].is_empty(), 12.0)  # The last one is still on the boards.
	m.ask_board("join")
	await ticks(20)
	friend.say({"do": "join"})
	await ticks(20)
	for more: Dictionary in [{"game": Games.Game.HUNT}, {"guns": 0}]:
		m.ask_board("set", more)
		await ticks(20)
	m.ask_board("start")
	ok("the hunt begins", await wait_for(func() -> bool: return not mine().is_empty() and mine()["game"] == Games.Game.HUNT), m.lobby())
	var turns := {}
	for i in 2:
		if not await wait_for(func() -> bool: return not mine().is_empty() and mine()["round"] == i + 1 and mine()["phase"] == Phase.LIVE, 12.0):
			break
		await ticks(5)
		var hunts: bool = mine()["hunter"] == Net.local_id
		turns[hunts] = p.player.weapon
		friend.at = them()["mark"]
		for k in 60:
			if mine()["phase"] != Phase.LIVE:
				break
			if hunts:
				m._ask({"do": "hit", "to": friend.id, "d": 5.0, "z": 0})
			else:
				friend.say({"do": "hit", "to": Net.local_id, "d": 5.0, "z": 0})
			await ticks(15)
	ok("the hunter has a blade, and everybody else what they came with", turns.get(true) == Games.HUNTER_GUNS[0] and turns.get(false) == "m4" and p.player.owned_weapons.has("m4"), [turns, mine().get("round")])
	m._ask({"do": "leave"})
	await wait_for(func() -> bool: return not p.player.in_match)
	await ticks(20)


## Whoever sat down in something while they waited for an answer is out of it for the duel.
func _seated() -> void:
	var spot := _surface()
	var boat: Node3D = p.water.boats.values()[0]
	var heli: Node3D = p.aircraft.helicopters.values()[0]
	var buggy: Node3D = p.buggies.values()[0]
	for ride: Array in [
		["a buggy", func() -> bool: return buggy.enter_seat(p.player, 0)],
		["a boat", func() -> bool: return boat.board(Net.local_id, 0)],
		["a helicopter", func() -> bool: return heli.board_pilot(p.player)],
	]:
		await wait_for(func() -> bool: return m._state["bouts"].is_empty(), 12.0)
		place(spot + Vector3.UP * 0.1)
		friend.at = spot + Vector3(0, 0, -2.0)
		face(Vector3.FORWARD)
		await ticks(90)
		await aim_at(friend.at + Vector3.UP * 1.1)
		var before := gear()
		await key(KEY_E)
		await wait_for(func() -> bool: return friend.sees_ask())
		var sat: bool = ride[1].call()
		friend.say({"do": "answer", "ok": true})
		await wait_for(func() -> bool: return p.player.in_match)
		await ticks(40)
		ok("out of %s and on the mark" % ride[0], sat and not p._riding() and p.player.is_physics_processing() and not p.player.match_controls_locked
				and not me().is_empty() and here().distance_to(me()["mark"]) < 0.8, [sat, p._riding(), here(), me()])
		m._ask({"do": "leave"})
		await wait_for(func() -> bool: return not p.player.in_match)
		await ticks(20)
		var after := gear()
		before[4] = after[4]
		ok("with everything they had after it", str(before) == str(after), [before, after])


## Whatever they had begun is over when the duel begins, and costs them nothing.
func _begun() -> void:
	var spot := _surface()
	var kit: Node = p.survival
	var gear_box: Node = p.get_node("AerialGear")
	kit.satchel.bandages = 2
	for thing: Array in [
		["a bandage", func() -> bool:
			kit.bleeding = true
			return kit.start_wrap(), func() -> bool: return kit.wrap_left == 0.0],
		["the skill screen", func() -> bool:
			p.skill_panel.show_skills()
			return p.skill_panel.ui_open(), func() -> bool: return not p.skill_panel.ui_open()],
		["the drone", func() -> bool: return preload("res://scripts/field_gear/field_gear.gd").give(p, "drone") > 0 and gear_box.deploy() and gear_box.piloting(), func() -> bool: return not gear_box.piloting() and not p.player.chat_controls_locked],
	]:
		await wait_for(func() -> bool: return m._state["bouts"].is_empty(), 12.0)
		place(spot + Vector3.UP * 0.1)
		friend.at = spot + Vector3(0, 0, -2.0)
		face(Vector3.FORWARD)
		await ticks(90)
		await aim_at(friend.at + Vector3.UP * 1.1)
		var before := gear()
		await key(KEY_E)
		await wait_for(func() -> bool: return friend.sees_ask())
		var begun: bool = thing[1].call()
		friend.say({"do": "answer", "ok": true})
		await wait_for(func() -> bool: return p.player.in_match)
		await ticks(200)
		ok("%s is over when the duel begins" % thing[0], begun and thing[2].call() and p.player.in_match, begun)
		ok("and they are whole", me()["hp"] == Games.FULL and p.player.health == p.player.max_health and kit.satchel.bandages == 2, [me(), p.player.health, kit.satchel.bandages])
		m._ask({"do": "leave"})
		await wait_for(func() -> bool: return not p.player.in_match)
		kit.bleeding = false
		await ticks(20)
		var after := gear()
		before[4] = after[4]
		ok("with everything they had after it", str(before) == str(after), [before, after])


## The line drops in the middle of a match. Nobody is left to end it, so it ends here.
func _lost() -> void:
	var spot := _surface()
	place(spot + Vector3.UP * 0.1)
	friend.at = spot + Vector3(0, 0, -2.0)
	face(Vector3.FORWARD)
	await wait_for(func() -> bool: return m._state["bouts"].is_empty(), 12.0)
	await ticks(90)
	await aim_at(friend.at + Vector3.UP * 1.1)
	var before := gear()
	await key(KEY_E)
	await wait_for(func() -> bool: return friend.sees_ask())
	friend.say({"do": "answer", "ok": true})
	ok("one more duel begins", await wait_for(func() -> bool: return p.player.in_match), m._state)
	await ticks(20)
	if _server:
		Net._on_dedicated_lost(null)
	else:
		Net.connected = false
		Net.peers = {}
	ok("the line drops, and so does the match", await wait_for(func() -> bool: return not p.player.in_match and mine().is_empty(), 3.0), m._state)
	await ticks(20)
	var after := gear()
	before[4] = after[4]
	ok("with everything they had, and free to move", str(before) == str(after) and not p.player.match_controls_locked and not p.player.match_hold, [before, after])
	ok("and no ring is left", await wait_for(func() -> bool: return m._rings.is_empty(), 8.0))


## The other game keeps the world, and this one has only its word for what goes on.
func _guest() -> void:
	p.is_keeper = false
	p._keeper = friend.id
	place(Site.middle() + Vector3(Site.BOARD.x, 0.2, 10.4))
	face(Vector3.FORWARD)
	var says := {"game": Games.Game.HUNT, "guns": 1, "goal": 3, "who": {friend.id: 0}}
	var knew := str(m.lobby())
	Net.message.emit(3, {"t": "ow_duel", "rows": [[], says, []]})
	await ticks(5)
	ok("somebody else's word is not taken", str(m.lobby()) == knew, m.lobby())
	var rules: RefCounted = preload("res://scripts/matches/match_rules.gd").new()
	rules.lobby = says
	friend.say({"rows": rules.pack()})
	await ticks(5)
	ok("the one who keeps the world is believed", m.lobby()["game"] == Games.Game.HUNT and m.lobby()["who"].has(friend.id), m.lobby())
	p.is_keeper = true
	m.take_over()
	await ticks(5)
	ok("and whoever takes over knows it all", m.rules.lobby["game"] == Games.Game.HUNT, m.rules.lobby)


## Every part of The Pit is reached on foot.
func _building() -> void:
	friend.at = Site.middle() + Vector3(0, 0, 60)
	place(Site.middle() + Vector3(0, 0.3, 14.4))
	face(Vector3.FORWARD)
	await ticks(60)
	await Facing.about(p, "oor")
	ok("the door is a real one", offers().size() == 1 and "DOOR" in offers()[0].to_upper(), offers())
	await key(KEY_E)
	await ticks(50)
	await _walk(Vector3(0, 0, 10.4))
	ok("into the lobby", _in_pit().z < 11.0, _in_pit())
	await _walk(Vector3(0, 0, 4.0))
	ok("through the gate onto the floor", Site.on_floor(here()), _in_pit())
	await _walk(Vector3(0, 0, 10.0))
	await _walk(Vector3(8.6, 0, 11.7))
	await _walk(Vector3(15.7, 0, 11.7))
	ok("up the stairs to the stands", _in_pit().y > Site.STANDS - 0.2, _in_pit())
	await _walk(Vector3(15.9, 0, -11.9))
	await _walk(Vector3(-15.9, 0, -11.9))
	await _walk(Vector3(-15.9, 0, 9.0))
	ok("and all the way round them", _in_pit().y > Site.STANDS - 0.2 and _in_pit().x < -15.0 and _in_pit().z > 8.0, _in_pit())
	for seat in Site.SEATS:
		place(Site.spot(seat, Site.STANDS + 0.05))
		await ticks(12)
		if _in_pit().distance_to(Vector3(seat.x, Site.STANDS, seat.y)) > 0.4:
			ok("a seat in the stands is free", false, [seat, _in_pit()])
	var spots: Array[Vector2] = Site.ALL + Site.HOME + Site.AWAY
	ok("everybody hunted has a mark of their own", Site.HOME.size() >= Games.MOST[Games.Game.HUNT] - 1, Site.HOME.size())
	var bad := spots.filter(func(at: Vector2) -> bool: return not _free(Site.spot(at, 0.05)))
	ok("nothing stands on a mark", bad.is_empty(), bad)
	var tight: Array = []
	for spot in spots:
		place(Site.spot(spot, 0.05))
		face(-_in_pit())
		await ticks(40)
		var reach: float = p.player.camera_rig._camera_reach
		if reach < 0.95:
			tight.append([spot, snappedf(reach, 0.01)])
	ok("the camera has room behind every mark", tight.is_empty(), tight)


func _free(at: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var body := CapsuleShape3D.new()
	body.radius = 0.36
	body.height = 1.75
	query.shape = body
	query.transform.origin = p.zone.to_global(at) + Vector3.UP * 0.95
	query.exclude = [p.player.get_rid()]
	query.collision_mask = 1
	return p.player.get_world_3d().direct_space_state.intersect_shape(query).is_empty()


func _in_pit() -> Vector3:
	return here() - Site.middle()


func _walk(to: Vector3) -> void:
	Input.action_press("move_forward")
	for i in 900:
		var way := to - _in_pit()
		way.y = 0.0
		if way.length() < 0.5:
			break
		face(way)
		await ticks(1)
	Input.action_release("move_forward")
	await ticks(8)


## Somebody else's game, as far as this one can tell.
class Friend:
	var play: Node3D
	var server: Node
	var link := Enet.new()
	var id := 0
	var at := Vector3.ZERO
	var speed := 0.0  # Metres a second, for how their legs move.
	var faces := 0.0  # Radians.
	var log: Array[Dictionary] = []
	var shows := {}  # What else their game says of them.

	func uid() -> String:
		return ClanPass.uid_of("f".repeat(48))

	func open(port: int) -> void:
		link.connected.connect(func(_who: ENetPacketPeer) -> void:
			link.send({"op": "auth", "world": Net.SHARED_WORLD, "name": "Sam", "ticket": "", "look": {}, "vaults": 1}, true))
		link.received.connect(func(_from: ENetPacketPeer, data: Dictionary, _sure: bool) -> void:
			if data.get("op") == "welcome":
				id = int(data["id"])
			elif data.get("op") in ["ow_duel", "ow_wild", "ow_wild_do", "ow_treat", "ow_swap"]:
				log.append(data))
		link.connect_to("127.0.0.1", port, "localhost", TLSOptions.client_unsafe())

	func say(words: Dictionary, op := "ow_duel") -> void:
		words["u"] = uid()
		words["op"] = op
		words["t"] = op
		if server:
			link.send(words, true)
		else:
			Net.message.emit(id, words)

	func sees_ask() -> bool:
		if not server:
			return not play.matches._asked_me().is_empty()
		return log.any(func(data: Dictionary) -> bool: return data["op"] == "ow_duel" and data.has("rows") and not data["rows"][0].is_empty())

	func tick(i: int) -> void:
		if server:
			link.poll()
		if i % 3 != 0 or id == 0 or at == Vector3.ZERO:
			return
		var spot: Vector3 = play.zone.to_global(at) + play._frame
		var pose := {"p": WorldNet.pack_vec3(spot), "q": [0, sin(faces * 0.5), 0, cos(faces * 0.5)], "s": speed, "w": "m4", "hp": 100.0, "dn": false, "fl": true}
		pose.merge(shows, true)
		if server:
			# It is only told where to stand, so it is let get there at once.
			server._by_id[id]["travel_grace"] = Time.get_ticks_msec() + 500
			pose["op"] = "pose"
			link.send(pose, false)
		else:
			pose["t"] = "state"
			Net.message.emit(id, pose)
