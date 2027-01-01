extends Node3D
## The player's part of the small groups of living people, see settlement_plan.gd: who is seen at
## their places, what the use key does there, and what they make of this player. What they have and
## what befalls them is shared by everybody in the world, see settlement_rules.gd. Trust is not: each
## player earns their own, see standing.gd.
##
## This node lies over the zone, so a place in here is a place in world metres.

const Aim := preload("res://scripts/aim_use.gd")
const Town := preload("res://scripts/settlements/settlement_plan.gd")
const Rules := preload("res://scripts/settlements/settlement_rules.gd")
const Life := preload("res://scripts/settlements/group_life.gd")
const Goods := preload("res://scripts/settlements/table_goods.gd")
const Trade := preload("res://scripts/settlements/group_trade.gd")
const Parcels := preload("res://scripts/settlements/parcels.gd")
const Standing := preload("res://scripts/settlements/standing.gd")
const News := preload("res://scripts/world_gen/world_news.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const Spill := preload("res://scripts/world_gen/loot_spill.gd")
const Sites := preload("res://scripts/hideouts/hideout_sites.gd")
const Searchable := preload("res://scripts/world_gen/no_fake_props/loot_container.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Level := Standing.Level

const OP := "ow_town"
const ANSWER := 5.0  # Seconds to wait for word on a gift.
const SHOWN := 90.0
const GONE := 110.0
const HEARD := 750.0  # Smoke can be seen from so far off, the first time.
const CARES := 17.0  # How near somebody with a gun out may come, from the front.
const HELPED_WITHIN := 70.0
const HOLD := 1.0
const TAP := 0.3  # Let go sooner than this, it was no hold.
const SLEEPS := 90  # As hideouts.gd counts what one sleeps in. Its own begin at 0.
const TIP_FOR := 1200.0
const TINT := Color("BFE8D2")
const WORTH := {"gave": 3.0, "stood": 8.0, "kill": 2.0, "most": 20.0, "watched": -4.0, "stole": -14.0, "shot": -60.0}
const LEVELS: Array[String] = ["They want you gone", "They don't know you", "They know you", "They trust you", "Family"]


var world: Node
var zone: Node3D
var player: CharacterBody3D
var rules := Rules.new()
var prompt := LootHud.new()
var parcels := Parcels.new()
var told: Array = []  # As the rules have it.
var lives: Dictionary[int, Life] = {}
var tables: Dictionary[int, Goods] = {}
var chats := 0

var _me := -1
var _teller := -1
var _slow := 0.0
var _held := -1.0
var _gifts := 0
var _asked: Dictionary = {}  # A gift that waits for its answer.
var _deal: Trade.Trader  # The trade that is open at one of their tables, and at whose.
var _deal_at := -1
var _foes: Dictionary[int, Array] = {}
var _halted: Dictionary[int, bool] = {}  # Where they have told this player to put the gun away.
var _halt_wait := 0.0
var _nights: Dictionary[int, int] = {}  # Group -> kills of this player when its night began.
var _ours: Dictionary[int, bool] = {}  # Containers that are listened to, by their instance.
var _full: Dictionary[int, int] = {}


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node3D:
	var made := new()
	made.name = "Settlements"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	global_transform = zone.global_transform
	rules.setup(world, zone, hour, func(zombie: Node3D, much: float) -> void:
		if world.player_bases:
			world.player_bases.shoot_for_base(zombie, much, false))
	add_child(prompt)
	parcels.setup(self)
	player.rounds_landed.connect(_on_shot)


func _exit_tree() -> void:
	rules.forget()
	parcels.forget()
	for i in Town.GROUPS.size():
		for what: String in ["folk", "night", "tip"]:
			News.forget(_news_id(what, i))


func shift_world(by: Vector3) -> void:
	global_position += by
	force_update_transform()


func here() -> Vector3:
	return to_local(player.global_position)


func clock() -> float:
	return float(zone.atmosphere._seconds) if zone.get("atmosphere") else 0.0


func hour() -> float:
	return float(zone.atmosphere.time_of_day) if zone.get("atmosphere") else 12.0


static func _news_id(what: String, i: int) -> StringName:
	return StringName("%s:%s" % [what, Town.GROUPS[i]["id"]])


static func who(i: int) -> StringName:
	return Town.GROUPS[i]["id"]


static func lines(i: int) -> Dictionary:
	return Town.LINES[Town.GROUPS[i]["id"]]


func _one_of(from: Array) -> String:
	chats += 1
	return from[posmod(chats * 7 + int(clock()), from.size())]


# Every frame

func _process(delta: float) -> void:
	_tick_shared(delta)
	_mind_trade()
	_halt_wait -= delta
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.4
		for i in Town.GROUPS.size():
			_mind_place(i)
		parcels.look()
	for i: int in lives:
		var at := _level(i)
		lives[i].tick(delta, told[i][6] if i < told.size() else [], _foes.get(i, []), at == Level.SHUT and _is_near(i), _halted.get(i, false))


func _level(i: int) -> Level:
	return Standing.level(who(i))


func _is_near(i: int, within := CARES) -> bool:
	return here().distance_to(Town.spot(i, "front")) < within


func _mind_place(i: int) -> void:
	var gap := here().distance_to(Town.spot(i, "table"))
	if gap < (GONE if lives.has(i) else SHOWN):
		if not lives.has(i):
			lives[i] = Life.new()
			lives[i].setup(i, self)
			add_child(lives[i])
			tables[i] = Goods.new()
			add_child(tables[i])
			tables[i].setup(i)
		if i < told.size():
			tables[i].show_all(told[i][0])
		_look_out(i)
		_mind_gun(i)
		_mind_lockers(i)
	elif lives.has(i):
		lives[i].queue_free()
		tables[i].queue_free()
		lives.erase(i)
		tables.erase(i)
		_foes.erase(i)
		_halted.erase(i)
	if not Standing.flag(who(i), "met"):
		if gap < HEARD:
			if not News.knows(_news_id("folk", i)):
				News.tell(_news_id("folk", i), {"title": Town.GROUPS[i]["words"]["seen"], "line": "Somebody is living at %s" % Town.GROUPS[i]["place"], "at": Town.spot(i, "board"), "tint": TINT, "waits": true})
		else:
			News.forget(_news_id("folk", i))


## The infected that are close, for those who stand at the gap.
func _look_out(i: int) -> void:
	var front := to_global(Town.spot(i, "front"))
	var found: Array = []
	for zombie: Variant in world._zombies.values():
		if is_instance_valid(zombie) and not zombie.dead and not zombie.asleep and zombie.global_position.distance_to(front) < Rules.SIGHT:
			found.append(zombie)
	found.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(front) < b.global_position.distance_squared_to(front))
	_foes[i] = found


## They have no patience with a stranger who comes up to them with a gun out.
func _mind_gun(i: int) -> void:
	var level := _level(i)
	var out: bool = player.weapon != "" and not player.dying
	var minds := level <= Level.STRANGER and out and _is_near(i) and (_foes.get(i, []) as Array).is_empty()
	if minds and not _halted.get(i, false):
		if _halt_wait <= 0.0:
			_halt_wait = 9.0
			lives[i].says(_one_of(lines(i)["shut" if level == Level.SHUT else "halt"]), _watch(i))
	elif not minds and _halted.get(i, false) and not out and level != Level.SHUT:
		lives[i].says(_one_of(lines(i)["eased"]), _watch(i))
	elif level == Level.SHUT and not out and _is_near(i) and _halt_wait <= 0.0:
		_halt_wait = 20.0
		lives[i].says(_one_of(lines(i)["shut"]), _watch(i))
	_halted[i] = minds


## Who speaks for them at the gap.
func _watch(i: int) -> int:
	return Town.GROUPS[i]["guns"][0]


# What this player does to them

func _change(i: int, deed: StringName, worth: float) -> void:
	var before := _level(i)
	var now := Standing.did(who(i), deed, worth)
	if now == before:
		return
	var said: Dictionary = lines(i)["rise" if now > before else "fall"]
	if said.has(int(now)) and lives.has(i):
		lives[i].says(said[int(now)], Town.GROUPS[i]["people"][0])
	prompt.toast("%s: %s" % [Town.GROUPS[i]["name"], LEVELS[now].to_lower()], TINT if now > before else UiKit.BAD)


## Everything that can be opened in their yard is theirs, save what was thrown away.
func _mind_lockers(i: int) -> void:
	if world.get("no_fake") == null:
		return
	var into := Town.frame_of(i).affine_inverse()
	for box: Variant in world.no_fake.containers:
		if not is_instance_valid(box) or _ours.has(box.get_instance_id()) or box.get("kind") == Searchable.Kind.DUMPSTER and box.get_script() == Searchable:
			continue
		var at: Vector3 = into * to_local(box.global_position)
		if (Town.GROUPS[i]["yard"] as Rect2).has_point(Vector2(at.x, at.z)) and box.has_signal(&"searched"):
			_ours[box.get_instance_id()] = true
			box.searched.connect(_on_taken.bind(i))


func _on_taken(_box: Node, i: int) -> void:
	if not lives.has(i) or _level(i) == Level.FAMILY:
		return
	lives[i].says(_one_of(lines(i)["stole"]))
	_change(i, &"stole", WORTH["stole"])


func _on_shot(from: Vector3, ends: Array) -> void:
	for i: int in lives:
		for end: Vector3 in ends:
			var k := lives[i].struck(Life.sight(player, end, from), end)
			if k < 0:
				k = lives[i].struck(from, end)
			if k >= 0:
				_hit(i, k)
				return


func _hit(i: int, k: int) -> void:
	lives[i].says(_one_of(lines(i)["hit"]))
	_change(i, &"shot", WORTH["shot"])
	if _decides():
		rules.hurt(i, k, here())
		_flush(true)
	else:
		_send({"do": "hurt", "i": i, "k": k}, _teller)


# The key

func offered() -> String:
	return prompt.offered()


func tick_key(free: bool, key: String, pressed: bool) -> void:
	var look := Aim.new(player)
	if free:
		for i: int in lives:
			var table := Town.frame_of(i) * Transform3D(Basis.IDENTITY, Town.GROUPS[i]["table"])
			look.area(["table", i], global_transform * table, AABB(Vector3(-1.0, 0.0, -0.45), Vector3(2.0, 1.1, 0.9)), Aim.REACH, tables[i])
			look.area(["board", i], global_transform * Town.frame_of(i) * Transform3D(Basis.IDENTITY, Town.GROUPS[i]["board"]), AABB(Vector3(-0.8, -0.5, -0.05), Vector3(1.6, 1.0, 0.1)), Aim.REACH, tables[i])
			if _level(i) >= Level.TRUSTED:
				look.area(["bed", i], global_transform * Town.frame_of(i) * Transform3D(Basis.IDENTITY, Town.GROUPS[i]["guest"]), AABB(Vector3(-0.45, 0.0, -1.0), Vector3(0.9, 0.35, 2.0)), Aim.REACH, tables[i])
		look.exact = true
		look.later = 0.3
		for i: int in lives:
			for each in lives[i].people:
				look.area(["talk", i, each], each.folk.global_transform, each.folk.bulk(), Aim.REACH + 0.6, each.folk)
	var found: Variant = look.take()
	if found == null:
		_held = -1.0
		prompt.offer("", "")
		return
	match found[0]:
		"table":
			_offer_table(found[1], key, pressed)
		"board":
			prompt.say(Town.GROUPS[found[1]]["name"], LootHud.GOLD, Town.GROUPS[found[1]]["words"]["way"])
		"bed":
			_offer_bed(found[1], key, pressed)
		"talk":
			_offer_talk(found[1], found[2], key, pressed)


## What this player can put down that they are shortest of: [store, thing], [-1, ""] if nothing is
## missing that they have, or [-2, ""] if it would only be more of what is there already.
func best_gift(i: int) -> Array:
	var best := [-1, ""]
	var least := INF
	var stores: Array = Town.GROUPS[i]["stores"]
	for k in stores.size():
		for what: String in stores[k]["takes"]:
			if not _has(what):
				continue
			var much: float = told[i][0][k] if i < told.size() else 50.0
			if much >= Town.FULL:
				if best[0] == -1:
					best = [-2, ""]
			elif much < least:
				least = much
				best = [k, what]
	return best


func _offer_table(i: int, key: String, pressed: bool) -> void:
	if parcels.offer_table(i, key, pressed):
		_held = -1.0
		return
	var gift := best_gift(i)
	var short := _short(i)
	var wants := "They need %s most" % String(Town.GROUPS[i]["stores"][short]["title"]).to_lower() if short >= 0 else "They have enough for now"
	var deals := may_trade(i)
	if gift[0] < 0 and deals:
		_held = -1.0
		prompt.offer(key, "Trade with %s" % Town.GROUPS[i]["name"], TINT, wants)
		if pressed:
			trade(i)
		return
	if gift[0] < 0:
		_held = -1.0
		prompt.say("Their Table", LootHud.GOLD, wants if gift[0] == -1 else "They have plenty of what you carry")
		return
	if not deals:
		prompt.offer(key, "Hold to Leave %s" % Town.THINGS[gift[1]], TINT, wants)
		if _held_down(pressed):
			leave(i, gift[0], gift[1])
		return
	prompt.offer(key, "Trade with %s" % Town.GROUPS[i]["name"], TINT, "Hold to give them %s. %s" % [Town.THINGS[gift[1]], wants])
	if pressed:
		_held = 0.0
	elif _held >= 0.0 and Input.is_action_pressed("interact"):
		var before := _held
		_held += get_process_delta_time()
		if _held >= TAP:
			if before < TAP:
				player.act("loot", HOLD - TAP)
			prompt.progress(_held / HOLD)
		if _held >= HOLD:
			_held = -1.0
			leave(i, gift[0], gift[1])
	elif _held >= 0.0:
		var short_press := _held < TAP
		_held = -1.0
		if short_press:
			trade(i)


## Not with somebody they want gone, not with infected at the gap, and only while one of them is on
## their feet.
func may_trade(i: int) -> bool:
	return lives.has(i) and i < told.size() and world.trading != null and is_instance_valid(world.trading.market) and _level(i) != Level.SHUT and not _halted.get(i, false) \
		and (_foes.get(i, []) as Array).is_empty() and not lives[i].people.all(func(each: Life.Person) -> bool: return each.folk.down)


func trade(i: int) -> bool:
	if not may_trade(i):
		return false
	var said := lines(i)
	var short := _short(i)
	var line: String = _one_of(said["full"]) if short < 0 else said["need"][Town.GROUPS[i]["stores"][short]["id"]]
	var guns: Array = player.owned_weapons.filter(func(kind: String) -> bool: return kind != "" and not Weapons.is_melee(kind))
	var trader := Trade.trader(i, told[i][0], line, guns, world.trading)
	trader.struck.connect(func(gave: Dictionary, _got: Dictionary, worth: float) -> void: _traded(i, gave, worth))
	prompt.offer("", "")
	_deal = trader
	_deal_at = i
	return world.trading.market.trade_with(trader, tables[i].middle())


func _is_trading() -> bool:
	return _deal != null and world.trading != null and is_instance_valid(world.trading.market) and world.trading.market.ui.is_open() and world.trading.market.ui.table.trader == _deal


## An open trade goes by what is so now: what they have left changes what they pay, and when infected
## come or nobody is on their feet any more it is off.
func _mind_trade(news := false) -> void:
	if _deal == null:
		return
	if not _is_trading():
		_deal = null
	elif not may_trade(_deal_at):
		world.trading.market.ui.close()
		_deal = null
	elif news:
		var wants := Trade.wants(_deal_at, told[_deal_at][0])
		if wants != _deal.wants:
			_deal.wants = wants
			world.trading.market.ui.refresh_soon()


## What they needed goes into the stores that everybody sees.
func _traded(i: int, gave: Dictionary, worth: float) -> void:
	var filled := Trade.for_stores(i, gave)
	fill(i, filled)
	if lives.has(i):
		lives[i].says(_one_of(lines(i)["traded"]))
	_meet(i)
	_change(i, &"traded", Trade.trust_for(i, filled, worth))


## [[store, what, how many], ...] that is theirs from now on.
func fill(i: int, filled: Array) -> void:
	for row: Array in filled:
		if not _decides():
			_send({"do": "stock", "i": i, "store": row[0], "what": row[1], "count": row[2]}, _teller)
		else:
			rules.stock(i, row[0], row[1], row[2], here(), 0.5)
	if _decides() and not filled.is_empty():
		_flush(true)


## Somebody else may fill the store in the same moment. So online the thing stays in the pack until
## whoever keeps the stores says that it was taken.
func leave(i: int, store: int, what: String) -> bool:
	if i >= told.size() or not _has(what) or not _asked.is_empty():
		return false
	var badly := store == _short(i)
	if not _decides():
		_gifts += 1
		_asked = {"n": _gifts, "i": i, "store": store, "what": what, "badly": badly, "left": ANSWER}
		_send({"do": "give", "n": _gifts, "i": i, "store": store, "what": what}, _teller)
		return true
	if not rules.give(i, store, what, here(), 0.5):
		return false
	_flush(true)
	return _left(i, store, what, badly)


## The answer to gift number `n`. One that comes too late is not for the gift that waits now.
func _answered(n: Variant, took: bool) -> void:
	if _asked.is_empty() or not ClanPass.number(n) or int(n) != _asked["n"]:
		return
	var asked := _asked
	_asked = {}
	if took:
		_left(asked["i"], asked["store"], asked["what"], asked["badly"])
	elif lives.has(asked["i"]):
		lives[asked["i"]].says(_one_of(lines(asked["i"])["full"]))


func _left(i: int, store: int, what: String, badly: bool) -> bool:
	if not lives.has(i) or not _has(what) or not _take(what):
		return false
	player.act("loot")
	var row: Dictionary = Town.GROUPS[i]["stores"][store]
	if _level(i) == Level.SHUT:
		lives[i].says(_one_of(lines(i)["shut_gift"]))
	else:
		lives[i].says(_one_of(lines(i)["took"]), Town.GROUPS[i]["people"][0])
		# What they can spare, in return.
		Spill.burst(world, to_global(Town.spot(i, "table")) + Vector3.UP * 1.0, [row["gives"][chats % row["gives"].size()]], "From %s" % Town.GROUPS[i]["name"])
	_meet(i)
	# What is needed badly is worth more to them, and some find it easier to forgive.
	_change(i, StringName("gave_%s" % row["id"]), WORTH["gave"] * (1.5 if badly else 1.0) * (float(Town.GROUPS[i].get("forgives", 1.0)) if Standing.of(who(i)) < 0.0 else 1.0) * float(row["takes"][what]) / 12.0)
	return true


func _short(i: int) -> int:
	if i >= told.size():
		return -1
	var least: int = told[i][0].min()
	return told[i][0].find(least) if least < Town.SHORT else -1


func _offer_bed(i: int, key: String, pressed: bool) -> void:
	if not (_foes.get(i, []) as Array).is_empty():
		prompt.say("Your Bedroll", LootHud.GOLD, "Not with infected this close")
		return
	prompt.offer(key, "Hold to Sleep", TINT, "They keep watch")
	if _held_down(pressed) and world.hideouts:
		lives[i].says(_one_of(lines(i)["sleep"]))
		world.hideouts.sleep(SLEEPS)


func _offer_talk(i: int, each: Life.Person, key: String, pressed: bool) -> void:
	var person: Dictionary = each.folk.person
	if each.folk.down:
		prompt.say("%s is hurt" % person["name"], UiKit.BAD, "The others will see to it")
		return
	if _halted.get(i, false):
		prompt.say(person["name"], UiKit.BAD, "Not while you hold a gun")
		return
	var word := _story_for(i, each)
	if each.spot == "bed" and word == "":
		prompt.say(person["name"], LootHud.GOLD, "Asleep")
		return
	if word != "":
		prompt.offer(key, "Wake %s" % person["name"] if each.spot == "bed" else word, TINT, "%s. %s" % [person["title"], LEVELS[_level(i)]])
		if pressed and world.stories.speak_with(each.number):
			each.talks = Life.TALKS
			_meet(i)
		return
	if parcels.offer(i, each, key, pressed) or _offer_lesson(i, each, key, pressed):
		return
	prompt.offer(key, "Talk to %s" % person["name"], TINT, "%s. %s" % [person["title"], LEVELS[_level(i)]])
	if pressed:
		talk(i, each)


## What they know they teach to somebody they know, see progression/teachers.gd.
func _offer_lesson(i: int, each: Life.Person, key: String, pressed: bool) -> bool:
	var teachers: Variant = world.skill_trees.teachers if world.get("skill_trees") else null
	if teachers == null or _level(i) < Level.KNOWN or not (_foes.get(i, []) as Array).is_empty():
		return false
	if teachers.is_with(each.folk):
		prompt.say("%s is Showing You" % each.folk.person["name"], TINT, "Stay close")
		prompt.progress(teachers.share())
		return true
	var lesson: Array = teachers.offer(each.number)
	# Every other time they talk of something else.
	if lesson.is_empty() or lesson[0] == "busy" and each.said % 2 == 1:
		return false
	prompt.offer(key, lesson[1], TINT, lesson[2])
	if pressed:
		each.said += 1
		each.talks = Life.TALKS
		_meet(i)
		match lesson[0]:
			"ask":
				teachers.ask(each.number, each.folk)
			"busy":
				teachers.busy(each.number, each.folk, each.said / 2)
			"show":
				teachers.begin(each.number, each.folk, func(seconds: float) -> void:
					each.talks = maxf(each.talks, seconds)
					if not (_foes.get(i, []) as Array).is_empty() or _level(i) < Level.KNOWN or _halted.get(i, false):
						teachers.stop())
	return true


## What a mission wants said to them, see missions/stories.gd. Not in a fight, and not by somebody
## they want gone.
func _story_for(i: int, each: Life.Person) -> String:
	if world.get("stories") == null or _level(i) == Level.SHUT or not (_foes.get(i, []) as Array).is_empty():
		return ""
	return world.stories.word_for(each.number)


## Somebody of any group who is there to be seen, or null.
func body_of(number: int) -> Node3D:
	for i: int in lives:
		var each := lives[i].find(number)
		if each:
			return each.folk
	return null


## A mission that this player did for them.
func owes(whom: StringName, deed: StringName, worth: float) -> void:
	_change(Town.find(whom), deed, worth)


func _meet(i: int) -> void:
	if not Standing.flag(who(i), "met"):
		Standing.set_flag(who(i), "met")
		News.forget(_news_id("folk", i))


## What somebody says depends on what goes on, what this player has done, and what is missing.
func talk(i: int, each: Life.Person) -> void:
	var said := lines(i)
	var level := _level(i)
	var turn := each.said
	each.said += 1
	each.talks = Life.TALKS
	if not (_foes.get(i, []) as Array).is_empty():
		each.folk.says(_one_of(said["alarm"]))
		return
	if level == Level.SHUT:
		each.folk.says(_one_of(said["shut"]))
		return
	var fresh := not Standing.flag(who(i), "met")
	_meet(i)
	if level == Level.FAMILY and each.number == _watch(i) and not Standing.flag(who(i), "rifle"):
		Standing.set_flag(who(i), "rifle")
		each.folk.says(_one_of(said["rifle"]))
		Spill.burst(world, each.folk.global_position + Vector3.UP * 1.0, [["gun", 1, Town.GROUPS[i]["gift"], 3]], "From %s" % each.folk.person["name"])
		return
	var hints: Array = world.stories.hints_from(each.number) if world.get("stories") else []
	if not hints.is_empty():
		each.folk.says(hints[turn % hints.size()])
		return
	if not fresh and turn % 4 == 0:
		var deeds := Standing.deeds(who(i))
		var known: Array = [] if deeds.is_empty() else said["recall"].get(deeds[-1][0], Parcels.recalls(i, deeds[-1][0]))
		if not known.is_empty():
			each.folk.says(_one_of(known))
			return
	if not fresh and turn % 4 == 1 and level >= Level.KNOWN and _tip(i, each):
		return
	if turn % 4 == 2:
		var short := _short(i)
		each.folk.says(_one_of(said["full"]) if short < 0 else String(said["need"][Town.GROUPS[i]["stores"][short]["id"]]))
		return
	if (hour() > 21.0 or hour() < 5.0) and turn % 2:
		each.folk.says(_one_of(said["night"][each.number]))
		return
	var all: Array = said["talk"][each.number].filter(_still_true)
	each.folk.says(all[(turn - turn / 4) % all.size()] if not fresh else all[0])


## Some of what they say is over once this player has done a certain mission.
func _still_true(line: String) -> bool:
	var stories: Variant = world.get("stories")
	return not Town.UNTIL.has(line) or stories == null or not stories.is_started(Town.UNTIL[line]) or not stories.is_done(Town.UNTIL[line])


## The nearest hideout that this player has not made their own yet, on the map for a while.
func _tip(i: int, each: Life.Person) -> bool:
	var rooms: Variant = world.get("hideouts")
	if rooms == null or News.knows(_news_id("tip", i)):
		return false
	var best := -1
	for n in Sites.count():
		if not rooms.mine(n) and (best < 0 or Sites.wake_of(n).distance_to(here()) < Sites.wake_of(best).distance_to(here())):
			best = n
	if best < 0:
		return false
	var site := Sites.SITES[best]
	each.folk.says(String(_one_of(lines(i)["tip"])).format({"p": String(site["name"]).to_lower(), "q": site["place"]}))
	News.tell(_news_id("tip", i), {"title": site["name"], "line": "%s says it is safe to sleep there" % each.folk.person["name"], "at": Sites.wake_of(best), "tint": TINT, "ends": TIP_FOR, "say": false, "waits": true})
	get_tree().create_timer(TIP_FOR).timeout.connect(func() -> void: News.forget(_news_id("tip", i)))
	return true


## True once the key has been held long enough.
func _held_down(pressed: bool) -> bool:
	if pressed:
		_held = 0.0
		player.act("loot", HOLD)
	elif _held >= 0.0 and Input.is_action_pressed("interact"):
		_held += get_process_delta_time()
		prompt.progress(_held / HOLD)
		if _held >= HOLD:
			_held = -1.0
			return true
	else:
		_held = -1.0
	return false


# What the player carries

func _has(what: String) -> bool:
	match what:
		"scrap":
			return world.trading != null and world.trading.scrap >= Town.LOT["scrap"]
		"bandage":
			return world.survival != null and world.survival.satchel.bandages > 0
		"antibiotics":
			return world.survival != null and world.survival.satchel.antibiotics > 0
		"batteries", "soap":
			return world.trading != null and world.trading.goods.get(what, 0) > 0
	return world.survival != null and world.survival.satchel.count(what) > 0


func _take(what: String) -> bool:
	match what:
		"scrap":
			world.trading.spend_scrap(Town.LOT["scrap"])
			return true
		"bandage":
			return world.survival.satchel.take_bandage()
		"antibiotics":
			return world.survival.satchel.take_antibiotics()
		"batteries", "soap":
			return world.trading.take_goods(what, 1)
	return world.survival.satchel.take(what)


# Their nights

## What is new since the last time it was told.
func _hear(rows: Array) -> void:
	var before := told
	told = rows
	for i in rows.size():
		var near := here().distance_to(Town.spot(i, "front")) < HEARD
		var was: Array = before[i] if i < before.size() else []
		if rows[i][1] == 1:
			if not _nights.has(i):
				_nights[i] = player.kills
				if near:
					News.tell(_news_id("night", i), {"title": Town.GROUPS[i]["words"]["night"], "line": "%s are shooting. They could use another gun" % Town.GROUPS[i]["name"], "at": Town.spot(i, "front"), "tint": UiKit.BAD, "urgent": true, "waits": false})
		elif _nights.has(i):
			var killed: int = player.kills - _nights[i]
			_nights.erase(i)
			if was.size() == 7 and near:
				_settle_night(i, rows[i][3] > was[3], rows[i][4] > was[4], killed)
			News.forget(_news_id("night", i))
	_mind_trade(true)


func _settle_night(i: int, held: bool, lost: bool, killed: int) -> void:
	if not held and not lost:
		return
	News.over(_news_id("night", i), Town.GROUPS[i]["words"]["held" if held else "lost"], "%s are all right" % Town.GROUPS[i]["name"] if held else "%s lost part of what they had" % Town.GROUPS[i]["name"])
	if not _is_near(i, HELPED_WITHIN):
		return
	if lives.has(i):
		lives[i].says(_one_of(lines(i)["held" if held else "lost"]))
	_meet(i)
	if killed > 0:
		_change(i, &"stood", minf(WORTH["most"], WORTH["stood"] + WORTH["kill"] * killed))
	else:
		_change(i, &"watched", WORTH["watched"])


# With everybody else in the world

func _runs_world() -> bool:
	return Net.is_online() and not Net.using_dedicated and world.get("is_keeper") == true


func _decides() -> bool:
	return _me == 0 or _runs_world()


func _tick_shared(delta: float) -> void:
	var me := Net.local_id if Net.is_online() else 0
	var teller := int(world.get("_keeper")) if me != 0 and not Net.using_dedicated else 0
	if me != _me or teller != _teller:
		_me = me
		_teller = teller
		_asked = {}
		if not _runs_world():
			rules.forget()
			told = []
			_nights.clear()
			if me != 0:
				_send({"do": "hello"}, _teller)
	if not _asked.is_empty():
		_asked["left"] -= delta
		if _asked["left"] <= 0.0:
			_asked = {}
	if me != 0 and not _runs_world():
		return
	var spots: Array = [here()]
	for friend: Node3D in world.remotes.values():
		spots.append(to_local(friend.global_position))
	_flush(rules.tick(delta, spots))


func _flush(news: bool) -> void:
	if news:
		_hear(rules.pack())
		if _runs_world():
			_send({"rows": rules.pack()})


func accept(from: int, data: Dictionary) -> void:
	var body: Variant = world.remotes.get(from)
	match data.get("do"):
		"hello":
			if _runs_world():
				_send({"rows": rules.pack()}, from)
		"give", "hurt", "stock":
			if not _runs_world():
				return
			var done: bool = is_instance_valid(body) and not body.is_down() and rules.asked(data, to_local(body.global_position), 1.4)
			if done:
				_flush(true)
			if data["do"] == "give":
				_send({"do": "took" if done else "no", "n": data.get("n")}, from)
		"took", "no":
			if Net.using_dedicated or from == _teller:
				_answered(data.get("n"), data["do"] == "took")
		_:
			if data.has("rows") and (Net.using_dedicated or not _runs_world() and int(world._keeper) in [0, from]):
				_hear(Rules.checked(data["rows"]))


func _send(words: Dictionary, to := 0) -> void:
	words.merge({"t": OP, "op": OP})
	if to != 0:
		Net.send_to(to, words)
	else:
		Net.send(words)


## This game has just become the one that runs the zombies.
func take_over() -> void:
	if not told.is_empty():
		rules.adopt(told)


func prey() -> Array[Node3D]:
	return rules.prey() if _decides() else [] as Array[Node3D]
