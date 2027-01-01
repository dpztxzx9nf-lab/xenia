extends Node3D
## Duels anywhere and private matches in The Pit, in the world and without a menu or a lobby.
##
## Walk up to another player and the use key challenges them. Say yes, and a ring marks out the
## ground around the two of you. In The Pit friends meet at the ringside board, pick a game and
## fight on its floor, while everybody else watches from the stands.
##
## Health, rounds and scores are the referee's, see match_rules.gd: the dedicated server, or the
## game that keeps a relay world. This player's own game says whom they hit, moves them to their
## mark, and shows how it goes. What they had before, their guns, ammo and health, is put away
## when it begins and given back when it ends, so nothing in here can cost anybody anything.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Aim := preload("res://scripts/aim_use.gd")
const Rules := preload("res://scripts/matches/match_rules.gd")
const Games := preload("res://scripts/matches/match_games.gd")
const Site := preload("res://scripts/matches/pit_site.gd")
const Ring := preload("res://scripts/matches/duel_ring.gd")
const Target := preload("res://scripts/matches/rival_target.gd")
const Hud := preload("res://scripts/matches/match_hud.gd")
const Voice := preload("res://scripts/matches/match_voice.gd")
const Book := preload("res://scripts/matches/rival_book.gd")
const Boards := preload("res://scripts/matches/pit_boards.gd")
const BoardUi := preload("res://scripts/matches/pit_board_ui.gd")
const Phase := Games.Phase
const Game := Games.Game

const TROUBLE := 14.0  # Metres to somebody infected and awake.
const REACH := 2.8
const PATIENCE := 2.5  # Seconds. A world from before this never answers.
const HITS_EVERY := 0.05
const HOLD := 1.4  # To give up.
const AFTER := 2.6  # On the floor, or cheering, once it is over.
const MARK_OUT := 9.0  # How far from the middle each of the two starts.
const MARK_LEAST := 2.5
const EYE := 1.1

const NO := {
	"far": "Too far away", "ground": "No room for a duel here", "busy": "They are busy", "wait": "They said no just now", "full": "Too many matches at once",
	"declined": "No duel this time", "few": "It takes one more", "sides": "Both sides need somebody",
}

var host: Node
var zone: Node3D
var player: Node3D
var rules := Rules.new()
var book := Book.new()
var hud: Hud
var board: BoardUi
var answers: Voice
var asks: Voice
var swaps: Node  # trade/swaps.gd, which shares the key with a challenge.
var boards: Boards

var _state := {}  # What the referee says, as Rules.checked() has it.
var _knows := false
var _me := 0
var _teller := 0
var _hush := 0.0
var _world_hit: Callable
var _bout := {}  # The one this player is in.
var _over := 0  # The number of the last one that they are done with.
var _kit := {}
var _puts := -1
var _step := -1
var _down := false
var _phase := -1
var _round := 0
var _count := 0
var _met := {}  # Everybody seen in it, by number: [uid, name].
var _done_left := 0.0
var _hits := {}
var _hit_wait := 0.0
var _held := 0.0
var _press := []  # Who the key is held at, and since when.
var _clock := 0.0
var _rings: Dictionary[int, Ring] = {}
var _targets: Dictionary[int, Target] = {}
var _tinted := {}


static func boot(owner_play: Node, world: Node3D, who: Node3D) -> Node3D:
	var made := new()
	made.setup(owner_play, world, who)
	return made


func setup(owner_play: Node, world: Node3D, who: Node3D) -> void:
	name = "Matches"
	host = owner_play
	zone = world
	player = who
	process_priority = 95  # After the other players have been posed.
	rules.where = _spot_of
	rules.tell = _tell
	rules.shout = _shout
	rules.moved = func(_id: int, _spot: Vector3) -> void: pass  # Each game moves its own player.
	# The world asks for these two before this has entered the tree.
	answers = Voice.new()
	answers.name = "MatchAnswers"
	answers.speak = _speak_answer
	add_child(answers)
	asks = Voice.new()
	asks.name = "MatchAsks"
	asks.speak = _speak_ask
	asks.screen = func() -> bool: return board != null and board.is_open()
	add_child(asks)


func _ready() -> void:
	global_transform = zone.global_transform
	hud = Hud.new()
	add_child(hud)
	board = BoardUi.new()
	board.setup(self)
	add_child(board)
	boards = Boards.new()
	add_child(boards)
	_world_hit = player.match_hit
	player.match_hit = _on_player_hit
	_hear([[], [rules.lobby["game"], rules.lobby["guns"], rules.lobby["goal"], []], []])


func _exit_tree() -> void:
	if not _bout.is_empty():
		_give_back(true)
	if is_instance_valid(player) and player.match_hit == _on_player_hit:
		player.match_hit = _world_hit


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func lobby() -> Dictionary:
	return _state.get("lobby", {})


func title_of(id: int) -> String:
	return host._local_title() if id == Net.local_id else host._survivor_name(id)


## Whether somebody is in a match or in The Pit, and so of no use to a zombie.
func busy(body: Node3D) -> bool:
	if body == player:
		return player.in_match or rules.spared(Net.local_id)
	for id: int in host.remotes:
		if host.remotes[id] == body:
			return rules.spared(id)
	return false


# Who decides

func _runs_world() -> bool:
	return not Net.is_online() or not Net.using_dedicated and host.get("is_keeper") == true


## This game has just become the one that runs the zombies.
func take_over() -> void:
	if Net.is_online():
		rules.adopt(_state)


func _spot_of(id: int) -> Vector3:
	if id == Net.local_id:
		return Vector3.INF if player.dying or host.tunnel_transit and host.tunnel_transit.under_way() else zone.to_local(player.global_position)
	var friend: Variant = host.remotes.get(id)
	return zone.to_local(friend.global_position) if is_instance_valid(friend) and friend.got_state and friend.pod == null and not friend.is_down() and Net.peers.has(id) else Vector3.INF


func _tell(id: int, words: Dictionary) -> void:
	if id == Net.local_id:
		_hear_words(words)
	else:
		_send(words, id)


func _shout(words: Dictionary) -> void:
	_hear_words(words)
	_send(words)


func _send(words: Dictionary, to := 0) -> void:
	if not Net.is_online() or Net.peers.is_empty() and not Net.using_dedicated:
		return
	words = words.merged({"t": "ow_duel", "op": "ow_duel"})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


## To whoever decides, which may be this game.
func _ask(words: Dictionary) -> void:
	words["u"] = ClanPass.uid()
	if _runs_world():
		rules.handle(Net.local_id, words)
	elif Net.using_dedicated:
		_send(words)
	elif _teller != 0:
		_send(words, _teller)


func ask_board(what: String, more := {}) -> void:
	_ask({"do": what}.merged(more))


func accept(from: int, data: Dictionary) -> void:
	if data.get("do") in ["hello", "ask", "answer", "hit", "leave", "join", "off", "side", "set", "start"]:
		if Net.is_online() and _runs_world():
			rules.handle(from, data)
		return
	# Only the referee is believed.
	if not Net.using_dedicated and (_runs_world() or not int(host._keeper) in [0, from]):
		return
	_knows = true
	if data.has("rows"):
		_hear(data["rows"])
	else:
		_hear_words(data)


func _process(delta: float) -> void:
	_clock += delta
	if global_transform != zone.global_transform:
		global_transform = zone.global_transform
	_tick_shared(delta)
	_tick_match(delta)
	_send_hits(delta)
	board.refresh()
	if board.is_open() and (player.dying or player.in_match or zone.to_local(player.global_position).distance_to(Site.middle() + Site.BOARD) > Site.BOARD_REACH + 2.0):
		board.close()


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller: int = int(host.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me or teller != _teller:
		var fresh := me != _me
		_me = me
		_teller = teller
		_knows = false
		_hush = PATIENCE
		if fresh:
			rules.forget()
			# Whoever was running a match is out of reach, and nobody else will say that it is over.
			_state["bouts"] = {}
			_state["lobby"]["who"] = {}
			_follow_state()
		if me != 0:
			_ask({"do": "hello"})
	if _runs_world():
		_knows = true
		for id: int in rules.uids.keys():
			if id != Net.local_id and not Net.peers.has(id):
				rules.gone(id)
		if rules.tick(delta):
			var rows := rules.pack()
			_hear(rows)
			_send({"rows": rows})
	elif not _knows:
		_hush -= delta
		if _hush <= 0.0 and not _state["bouts"].is_empty():
			_state["bouts"] = {}
			_follow_state()


func _hear(rows: Variant) -> void:
	var told := Rules.checked(rows)
	if told.is_empty():
		return
	_state = told
	_follow_state()


# What the referee says

func _follow_state() -> void:
	var mine := {}
	var in_pit := {}
	for bout: Dictionary in _state["bouts"].values():
		if bout["pit"]:
			in_pit = bout
		if bout["who"].has(Net.local_id) and bout["phase"] != Phase.ASK and bout["id"] != _over:
			mine = bout
	if mine.is_empty():
		if not _bout.is_empty():
			_leave_match()
	else:
		if not _bout.is_empty() and _bout["id"] != mine["id"]:
			_leave_match()
		if _bout.is_empty() and mine["phase"] != Phase.DONE:
			_enter(mine)
		if not _bout.is_empty():
			_bout = mine
			_follow_bout()
	_show_rings()
	_dress_others()
	if boards:
		boards.show_state(lobby(), in_pit, title_of)


func _enter(bout: Dictionary) -> void:
	_bout = bout
	_puts = -1
	_step = -1
	_phase = -1
	_round = 0
	_down = false
	_done_left = 0.0
	_held = -INF  # The key that began it may still be down, and must come up first.
	_met.clear()
	_hits.clear()
	board.close()
	var pack: Variant = host.hud.get("kit") if host.get("hud") else null
	if is_instance_valid(pack) and pack.is_open():
		pack._close_pack()
	var drone: Node = host.get_node_or_null(^"AerialGear")
	if drone and drone.piloting():
		drone.recall()  # Their gun is away while they fly it.
	_get_out()
	_put_away()
	hud.tell("Nobody loses anything in here. Hold %s to give up." % host._key_name(), Hud.MUTED)


## Out of whatever they sat down in while they waited, before their gun is looked at: a driver has it away.
func _get_out() -> void:
	var buggy: Node3D = host._ridden()
	if buggy:
		buggy.exit_vehicle(player)
	if host.aircraft:
		host.aircraft.put_down()
	var boat: Node3D = host.water.aboard() if host.water else null
	if boat:
		boat.release(boat.way_out())  # Even at speed, when leave() would refuse.


## Everything they had, for afterwards.
func _put_away() -> void:
	var bag: Variant = _bag()
	_kit = {
		"health": player.health, "armor": player.armor, "shield": player.world_shield, "weapon": player.weapon, "kills": player.kills,
		"owned": player.owned_weapons.duplicate(), "rarity": player.loot_rarity.duplicate(), "ammo": player._ammo.duplicate(true), "collects": player.collect_weapons,
		"hands": [bag.primary, bag.secondary, bag.melee, bag.active] if bag else [],
	}
	player.in_match = true
	WeaponBuild.in_field = false  # Everybody fights with what the menu's Gunsmith gives them.
	SkillTrees.even_fight = true
	player.collect_weapons = false
	player.armor = 0.0
	player.world_shield = 0.0


func _give_back(closing := false) -> void:
	_bout = {}
	SkillTrees.even_fight = false
	if not is_instance_valid(player) or _kit.is_empty():
		return
	if _down:
		_down = false
		player.lie_down(false)
	player.in_match = false
	WeaponBuild.in_field = true
	player.match_hold = false
	player.match_pace = 1.0
	player.collect_weapons = _kit["collects"]
	player.owned_weapons.assign(_kit["owned"])
	player.loot_rarity = _kit["rarity"]
	player._set_weapon(_kit["weapon"])
	player._ammo = _kit["ammo"]
	player._reloading = false
	player.health = _kit["health"]
	player.armor = _kit["armor"]
	player.world_shield = _kit["shield"]
	var bag: Variant = _bag()
	if bag and not _kit["hands"].is_empty():
		bag.primary = _kit["hands"][0]
		bag.secondary = _kit["hands"][1]
		bag.melee = _kit["hands"][2]
		bag.active = _kit["hands"][3]
		bag._seen_weapon = player.weapon
	_kit = {}
	if not closing:
		DevMode.apply_player.call_deferred(player)  # In case the settings changed meanwhile.


func _bag() -> Variant:
	var kit: Variant = host.hud.get("kit") if host.get("hud") else null
	return kit.bag if is_instance_valid(kit) else null


func _leave_match() -> void:
	_over = _bout.get("id", _over)
	_give_back()
	hud.clear()
	for id in _targets.keys():
		if is_instance_valid(_targets[id]):
			_targets[id].dead = true


func _follow_bout() -> void:
	var me: Dictionary = _bout["who"][Net.local_id]
	for id: int in _bout["who"]:
		_met[id] = [uid_of(id), title_of(id)]
	if me["puts"] != _puts:
		_puts = me["puts"]
		_go_to_mark(me)
	elif me["step"] != _step:
		_arm(me)
	if me["up"] == _down:
		_fall(not me["up"])
	var turned: bool = _bout["phase"] != _phase or _bout["round"] != _round
	_phase = _bout["phase"]
	_round = _bout["round"]
	if turned:
		_say_phase(me)
	_say_stand(me)


func _go_to_mark(me: Dictionary) -> void:
	if _down:
		_fall(false)
	if player.traversal:
		player.let_go(Vector3.ZERO)
	_arm(me)
	_draw_main_gun()
	player.resupply_match_ammo()
	player.global_position = zone.to_global(me["mark"])
	player.velocity = Vector3.ZERO
	player.look_yaw = me["yaw"]
	if player.camera_rig:
		player.camera_rig.yaw = me["yaw"]
	player.reset_physics_interpolation()
	if player.camera_rig:
		player.camera_rig.reset_physics_interpolation()
	host._snap_footing()


func _hunts(id: int) -> bool:
	return _bout["game"] == Game.HUNT and id == _bout["hunter"]


## The guns of this game, or of this step in it.
func _arm(me: Dictionary) -> void:
	_step = me["step"]
	var guns: Array = Games.SETS[_bout["guns"]][1]
	if _bout["game"] == Game.GUNS:
		guns = [Games.LADDER[clampi(_step, 0, Games.LADDER.size() - 1)]]
	elif _hunts(Net.local_id):
		guns = Games.HUNTER_GUNS
	player.match_pace = Games.HUNTER_PACE if _hunts(Net.local_id) else 1.0
	if guns.is_empty():
		player.owned_weapons.assign(_kit["owned"])
		player.loot_rarity = _kit["rarity"].duplicate()
		# After a turn as the hunter it is still the hunter's blade that they hold.
		if player.weapon == "" or player.weapon not in player.owned_weapons:
			player._set_weapon(_kit["weapon"] if _kit["weapon"] != "" or player.owned_weapons.is_empty() else player.owned_weapons[0])
		return
	if player.owned_weapons != guns:
		player.owned_weapons.assign(guns)
		player.loot_rarity = {}
	if player.weapon not in guns:
		player._set_weapon(guns[0])


## With guns from the board, every round begins with the one that was picked in hand.
func _draw_main_gun() -> void:
	var guns: Array = Games.SETS[_bout["guns"]][1]
	if Games.picks_guns(_bout["game"]) and not _hunts(Net.local_id) and not guns.is_empty() and player.weapon != guns[0]:
		player._set_weapon(guns[0])


func _fall(down: bool) -> void:
	_down = down
	if down:
		# Nobody hangs in the air, whatever they were doing.
		var from := player.global_position + Vector3.UP * 0.4
		var under := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 12.0, player.collision_mask, [player.get_rid()]))
		if not under.is_empty():
			player.global_position = under["position"]
			player.reset_physics_interpolation()
	player.lie_down(down)


func _say_phase(me: Dictionary) -> void:
	match _phase:
		Phase.COUNT:
			_count = 0
			var words := ""
			if _bout["game"] == Game.HUNT:
				words = "You are the hunter. Get them all." if _hunts(Net.local_id) else "%s hunts. Stay alive." % title_of(_bout["hunter"])
			elif _bout["game"] == Game.GUNS:
				words = "Every takedown hands you the next gun."
			elif not _bout["pit"]:
				words = "Stay in the ring."
			hud.announce("ROUND %d" % _round if not Games.returns(_bout["game"]) else Games.NAMES[_bout["game"]], words, Hud.GOLD, 1.2)
		Phase.LIVE:
			hud.announce("FIGHT", "", Hud.RED, 0.7)
			player._audio.play_cue("buy")
		Phase.POINT:
			var won: bool = Net.local_id in _bout["won"]
			hud.announce("NOBODY'S ROUND" if _bout["won"].is_empty() else ("YOUR ROUND" if won else "THEIR ROUND"), _score_words(), Hud.GREEN if won else Hud.RED, 1.8)
		Phase.DONE:
			_done_left = AFTER
			_settle()


## It is over. Note who beat whom.
func _settle() -> void:
	var won: Array = _bout["won"]
	var mine: bool = Net.local_id in won
	var words := _score_words()
	for id: int in _met:
		var uid: String = _met[id][0]
		if id == Net.local_id or mine == (id in won):
			continue
		if _bout["who"].has(id) and not Rules.foes(_bout, Net.local_id, id) and _bout["game"] != Game.HUNT:
			continue
		book.note(uid, _met[id][1], mine)
		if _met.size() == 2 and book.words(uid) != "":
			words = "%s  ·  %s" % [_met[id][1], book.words(uid).to_lower()]
	hud.announce("YOU WON" if mine else ("%s WON" % title_of(won[0]).to_upper() if won.size() == 1 else "THEY WON"), words, Hud.GREEN if mine else Hud.RED, 4.5)


func _score_words() -> String:
	if _bout["game"] in [Game.DUEL, Game.TEAMS]:
		var sums := _sides()
		return "%d to %d" % [sums[0], sums[1]]
	return ""


## The score of this player's side, and of the best other one.
func _sides() -> Array[int]:
	var mine: int = _bout["who"][Net.local_id]["side"]
	var found: Array[int] = [_bout["who"][Net.local_id]["score"], 0]
	for who: Dictionary in _bout["who"].values():
		if who["side"] != mine:
			found[1] = maxi(found[1], who["score"])
	return found


func _say_stand(me: Dictionary) -> void:
	var game: int = _bout["game"]
	var title := "%s  ·  %s" % ["DUEL" if not _bout["pit"] else Games.NAMES[game], Games.goal_words(game, _bout["goal"])]
	var words := ""
	if float(me["out"]) > 0.0 and me["up"]:
		hud.follow("GET BACK IN" if _bout["pit"] else "GET BACK IN THE RING", "%d" % maxi(1, ceili(Rules.OUT_TIME - float(me["out"]))), true)
		return
	var sums := _sides()
	match game:
		Game.DUEL, Game.TEAMS:
			var others: Array = _bout["who"].keys().filter(func(id: int) -> bool: return Rules.foes(_bout, Net.local_id, id))
			words = "YOU  %d : %d  %s" % [sums[0], sums[1], title_of(others[0]).to_upper() if others.size() == 1 else "THEM"]
		Game.GUNS:
			words = "GUN %d OF %d   ·   BEST %d" % [mini(int(me["step"]) + 1, Games.LADDER.size()), Games.LADDER.size(), mini(maxi(sums[0], sums[1]) + 1, Games.LADDER.size())]
		Game.HUNT:
			var left: int = _bout["who"].keys().filter(func(id: int) -> bool: return _bout["who"][id]["up"] and not _hunts(id)).size()
			words = "%d LEFT TO CATCH" % left if _hunts(Net.local_id) else "%s HUNTS   ·   %d LEFT" % [title_of(_bout["hunter"]).to_upper(), left]
		_:
			words = "YOU  %d   ·   BEST  %d" % [sums[0], maxi(sums[0], sums[1])]
	if _phase == Phase.LIVE:
		words += "   ·   " + Boards.clock_of(_bout)
	hud.follow(title, words)


func _hear_words(data: Dictionary) -> void:
	match data.get("do"):
		"no":
			asks.toast(NO.get(data.get("why"), "Not now"), Hud.MUTED)
		"seat":
			var at := ClanPass.place(data.get("p"))
			if at.is_finite() and Site.inside(at) and not player.in_match and not player.dying and Site.on_floor(zone.to_local(player.global_position)):
				player.global_position = zone.to_global(at)
				player.velocity = Vector3.ZERO
				player.reset_physics_interpolation()
				asks.toast("The floor is for the fight. Best view is up here.", Hud.INK)
		"hurt":
			_feel(data)
		"fell":
			_hear_fall(data)
		"quit":
			if not _bout.is_empty() and ClanPass.number(data.get("b")) and int(data["b"]) == _bout["id"] and ClanPass.number(data.get("id")):
				hud.tell("%s gave up" % ("You" if int(data["id"]) == Net.local_id else title_of(int(data["id"]))), Hud.MUTED)
				if int(data["id"]) == Net.local_id:
					# Those who stay count it as a win, and this is the other end of that.
					for id: int in _met:
						if id != Net.local_id and _bout["who"].has(id) and Rules.foes(_bout, Net.local_id, id) and _bout["who"].size() == 2:
							book.note(_met[id][0], _met[id][1], false)


func _feel(data: Dictionary) -> void:
	if _bout.is_empty() or not ClanPass.number(data.get("d")) or not ClanPass.number(data.get("b")) or int(data["b"]) != _bout["id"]:
		return
	var by: Variant = host.remotes.get(int(data["by"])) if ClanPass.number(data.get("by")) else null
	if is_instance_valid(by):
		player.note_attacker(by.global_position)
	if ClanPass.number(data.get("hp")):
		_bout["who"][Net.local_id]["hp"] = float(data["hp"])
	player.feel_hit(float(data["d"]), float(data["d"]) * 0.4)


func _hear_fall(data: Dictionary) -> void:
	if not ClanPass.number(data.get("b")) or not ClanPass.number(data.get("id")) or not ClanPass.number(data.get("by")):
		return
	var bout: Dictionary = _state["bouts"].get(int(data["b"]), {})
	var id := int(data["id"])
	var by := int(data["by"])
	var here: bool = not _bout.is_empty() and _bout["id"] == int(data["b"])
	if not here and (bout.is_empty() or not bout["pit"] or not Site.inside(zone.to_local(player.global_position))):
		return
	if here and by == Net.local_id and id != by:
		player.confirm_kill()
	var who := "You" if id == Net.local_id else title_of(id)
	if by == 0:
		hud.tell("%s ran out of the %s" % [who, "pit" if bout.get("pit", false) else "ring"], Hud.MUTED)
	else:
		hud.tell("%s  took down  %s" % ["You" if by == Net.local_id else title_of(by), who.to_lower() if id == Net.local_id else who], Hud.GREEN if by == Net.local_id else (Hud.RED if id == Net.local_id else Hud.INK))


# In a match

func _tick_match(delta: float) -> void:
	if _bout.is_empty() or not _bout["who"].has(Net.local_id):
		return
	var me: Dictionary = _bout["who"][Net.local_id]
	_bout["left"] -= delta
	player.match_hold = _phase == Phase.COUNT
	player.health = maxf(1.0, player.max_health * float(me["hp"]) / Games.full_of(_bout["game"], _hunts(Net.local_id)))
	player.world_shield = 0.0
	if _phase == Phase.COUNT:
		var count := ceili(_bout["left"])
		if count != _count and count in [1, 2] :
			hud.announce(str(count), "", Hud.GOLD, 0.6)
		_count = count
	if _phase == Phase.DONE:
		_done_left -= delta
		if _done_left <= 0.0:
			_leave_match()
			return
	_tick_give_up(delta)


func _tick_give_up(delta: float) -> void:
	var holds: bool = Input.is_action_pressed("interact") and _phase != Phase.DONE and not Boot.map_open and not player.chat_controls_locked and not player.overlay_locked
	_held = _held + delta if holds else 0.0
	hud.hint("GIVING UP  %d%%" % mini(100, roundi(_held / HOLD * 100.0)) if _held > 0.3 else "")
	if _held >= HOLD:
		_held = -INF
		_ask({"do": "leave"})
		hud.hint("")


## The other fighters: who can be hit, who lies there, and how much each has left.
func _dress_others() -> void:
	var rows := {}
	for bout: Dictionary in _state["bouts"].values():
		if bout["phase"] != Phase.ASK:
			for id: int in bout["who"]:
				rows[id] = bout
	for id: int in host.remotes:
		var friend: Node3D = host.remotes[id]
		var bout: Dictionary = rows.get(id, {})
		var foe: bool = not _bout.is_empty() and not bout.is_empty() and bout["id"] == _bout["id"] and Rules.foes(_bout, Net.local_id, id)
		friend.fallen = not bout.is_empty() and not bout["who"][id]["up"] and bout["phase"] != Phase.DONE
		friend.match_health = 100.0 * bout["who"][id]["hp"] / Games.full_of(bout["game"], bout["game"] == Game.HUNT and id == bout["hunter"]) if not bout.is_empty() else -1.0
		friend.tag_hidden = foe and _bout["phase"] == Phase.LIVE and not _hunts(id)
		var target: Target = _targets.get(id) if is_instance_valid(_targets.get(id)) else null
		if foe and (target == null or target.get_parent() != friend):
			target = Target.new()
			target.id = id
			friend.add_child(target)
			_targets[id] = target
		if target:
			target.dead = not (foe and _bout["phase"] == Phase.LIVE and bout["who"][id]["up"])


## What colour somebody's name is, for open_world.gd.
func tint_of(id: int) -> Color:
	if not _bout.is_empty() and _bout["who"].has(id):
		return Color("FF8A70") if Rules.foes(_bout, Net.local_id, id) else Color("8FE0C8")
	return Color("FFF4D6")


func _on_player_hit(node: Node, amount: float, part: int) -> bool:
	if node is not Target:
		return _world_hit.is_valid() and _world_hit.call(node, amount, part)
	if _bout.is_empty() or node.dead or _down or _phase != Phase.LIVE:
		return false
	# Rarity and skills are for the world. In here a gun is a gun.
	amount /= maxf(0.01, player.damage_scale * player.loot_damage_scale())
	var row: Array = _hits.get(node.id, [0.0, 0])
	_hits[node.id] = [row[0] + amount, 1 if part == Target.Zombie.Zone.HEAD else row[1]]
	return true


func _send_hits(delta: float) -> void:
	_hit_wait -= delta
	if _hits.is_empty() or _hit_wait > 0.0:
		return
	_hit_wait = HITS_EVERY
	for id: int in _hits:
		_ask({"do": "hit", "to": id, "d": snappedf(_hits[id][0], 0.001), "z": _hits[id][1]})
	_hits.clear()


# Rings

func _show_rings() -> void:
	for id: int in _rings.keys():
		if not _state["bouts"].has(id):
			if is_instance_valid(_rings[id]):
				_rings[id].fade()
			_rings.erase(id)
	for bout: Dictionary in _state["bouts"].values():
		if bout["pit"] or bout["phase"] == Phase.ASK:
			continue
		if not _rings.has(bout["id"]) and zone.to_local(player.global_position).distance_to(bout["at"]) < 160.0:
			var ring := Ring.new()
			add_child(ring)
			ring.lay(bout["at"], bout["r"], _bodies())
			_rings[bout["id"]] = ring
		if _rings.has(bout["id"]) and is_instance_valid(_rings[bout["id"]]):
			_rings[bout["id"]].warn(bout["who"].has(Net.local_id) and float(bout["who"][Net.local_id]["out"]) > 0.0)


func _bodies() -> Array[RID]:
	var found: Array[RID] = [player.get_rid()]
	for zombie: Node in host._zombies.values():
		if zombie is CollisionObject3D:
			found.append(zombie.get_rid())
	return found


# The use key

func _asked_me() -> Dictionary:
	for bout: Dictionary in _state.get("bouts", {}).values():
		if bout["phase"] == Phase.ASK and bout["who"].has(Net.local_id):
			return bout
	return {}


func _speak_answer(free: bool, key: String, pressed: bool) -> void:
	var bout := _asked_me() if free else {}
	if bout.is_empty() or bout["who"][Net.local_id]["side"] != 1:
		answers.offer("", "")
		return
	var other: int = bout["who"].keys()[0]
	answers.offer(key, "Accept %s's duel" % title_of(other), Hud.RED, _against(uid_of(other)))
	if pressed:
		_ask({"do": "answer", "ok": true})


func _against(uid: String) -> String:
	var words := book.line(uid)
	return words if words != "" else "First to %d. Nobody loses gear" % Rules.DUEL_GOAL


func _speak_ask(free: bool, key: String, pressed: bool) -> void:
	var held := _press
	_press = []  # Whoever looks away has let go.
	if board.is_open():
		asks.offer("", "")
		if pressed:
			board.close()
		return
	if not free:
		asks.offer("", "")
		return
	var asked := _asked_me()
	if not asked.is_empty() and asked["who"][Net.local_id]["side"] == 0:
		asks.say("Waiting for %s" % title_of(asked["who"].keys()[1]))
		return
	var here := zone.to_local(player.global_position)
	var look := Aim.new(player)
	look.area(0, zone.global_transform.translated_local(Site.middle() + Site.BOARD), AABB(Vector3(-Site.BOARD_SIZE.x * 0.5, -Site.BOARD_SIZE.y * 0.5, -0.25), Vector3(Site.BOARD_SIZE.x, Site.BOARD_SIZE.y, 0.5)))
	if not host._carrying() and not Site.inside(here) and _quiet():  # In The Pit the board is what fights start at.
		# Whoever stands before a crate is not in the way of it.
		look.exact = true
		look.later = Aim.REACH
		for id: int in host.remotes:
			var friend: Node3D = host.remotes[id]
			if friend.got_state and not friend.is_down() and friend.match_health < 0.0:
				look.area(id, friend.global_transform, AABB(Vector3(-0.35, 0.0, -0.35), Vector3(0.7, 1.8, 0.7)), REACH, friend)
	var other: int = -1 if look.take() == null else int(look.best)
	if other == 0:
		asks.offer(key, "Ringside board", Hud.GOLD, "Pick a game" if lobby().get("who", {}).is_empty() else "%d at the board" % lobby()["who"].size())
		if pressed:
			_open_board()
		return
	if other < 0:
		asks.offer("", "")
		return
	if swaps and swaps.wants_me(other):
		asks.offer(key, "Trade with %s" % title_of(other), Hud.GOLD, "You both lay something down, and both agree")
		if pressed:
			swaps.ask(other)
		return
	var trades: bool = swaps != null and swaps.can_ask()
	asks.offer(key, "Challenge %s" % title_of(other), Hud.GOLD, _against(uid_of(other)) + (". Hold to trade instead" if trades else ""))
	if not trades:
		if pressed:
			_challenge(other)
		return
	# A tap is for a fight, and to hold it is for a trade.
	if pressed:
		_press = [other, _clock]
	elif not held.is_empty() and held[0] == other:
		_press = held
	if _press.is_empty():
		return
	var share: float = (_clock - _press[1]) / swaps.HOLD
	if share < 1.0 and Input.is_action_pressed("interact"):
		asks.progress(share)
		return
	_press = []
	asks.progress(-1.0)
	if share < 1.0:
		_challenge(other)
	else:
		swaps.ask(other)


## Nobody means to challenge the friend beside them while infected are at both their throats.
func _quiet() -> bool:
	for zombie: Variant in host._zombies.values():
		if is_instance_valid(zombie) and not zombie.dead and not zombie.asleep and zombie.global_position.distance_to(player.global_position) < TROUBLE:
			return false
	return true


func _open_board() -> void:
	if not _knows:
		asks.toast("This world cannot host matches yet", Hud.MUTED)
		return
	ask_board("join")
	board.open()


func uid_of(id: int) -> String:
	return _state.get("uids", {}).get(id, "")


func _challenge(other: int) -> void:
	if not _knows:
		asks.toast("This world cannot host matches yet", Hud.MUTED)
		return
	var ground := _lay_out(player.global_position, host.remotes[other].global_position)
	if ground.is_empty():
		asks.toast(NO["ground"], Hud.MUTED)
		return
	_ask({"do": "ask", "to": other, "at": WorldNet.pack_vec3(ground[0]), "a": WorldNet.pack_vec3(ground[1]), "b": WorldNet.pack_vec3(ground[2])})


## The middle of a ring around the two, and where each of them starts: as far apart as the
## place allows, on opposite sides. In world metres, or nothing where there is no room.
func _lay_out(one: Vector3, two: Vector3) -> Array[Vector3]:
	var middle := (one + two) * 0.5
	middle.y = one.y
	var line := (one - two).slide(Vector3.UP)
	line = line.normalized() if line.length() > 0.1 else Vector3.RIGHT
	var best: Array[Vector3] = []
	var most := MARK_LEAST
	for i in 8:
		# The way they face each other already is the first choice.
		var way := line.rotated(Vector3.UP, PI / 8.0 * [0, 1, -1, 2, -2, 3, -3, 4][i])
		var a := _reach_out(middle, way)
		var b := _reach_out(middle, -way)
		if not a.is_finite() or not b.is_finite():
			continue
		var far := minf(a.distance_to(middle), b.distance_to(middle))
		if far > most + 0.5:
			most = far
			best = [zone.to_local(middle), zone.to_local(a), zone.to_local(b)]
	return best


## Walk out from the middle until something is in the way, and stand on the floor there.
func _reach_out(from: Vector3, way: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var skip := _bodies()
	var at := from
	var found := Vector3.INF
	for step in roundi(MARK_OUT / 1.5):
		var next := at + way * 1.5
		var ahead := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * EYE, next + way * 0.6 + Vector3.UP * EYE, 1, skip))
		if not ahead.is_empty():
			break
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(next + Vector3.UP * EYE, next + Vector3.DOWN * 1.6, 1, skip))
		if under.is_empty() or under["normal"].y < 0.6:
			break
		var over := space.intersect_ray(PhysicsRayQueryParameters3D.create(under["position"] + Vector3.UP * 0.2, under["position"] + Vector3.UP * 1.95, 1, skip))
		if not over.is_empty():
			break
		at = under["position"]
		found = at + Vector3.UP * 0.05
	return found
