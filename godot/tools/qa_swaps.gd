extends "res://tools/qa_matches_play.gd"
## Two players trade: one is asked with a held key, both lay something down, and nothing changes
## hands before both have agreed to the same two piles. Played with real input in the real game
## against somebody who only sends what another game would.
##
##   godot --headless --path godot res://tools/qa_swaps.tscn -- --no-signin
##       this game keeps the world, as on the relay
##   godot --headless --path godot res://tools/qa_swaps.tscn -- --no-signin --server
##       a real world server decides, and both are its guests

const OP := "ow_swap"
const Swaps := preload("res://scripts/trade/swaps.gd")
const Rules := Swaps.Rules
const Table := Swaps.Table
const Bag := Swaps.Bag

var s: Node


func _wanted(part: String) -> bool:
	return part == "duel"


func say(words: Dictionary) -> void:
	friend.say(words, OP)


func rules() -> RefCounted:
	return _server.shared.swaps if _server else s.rules


func number() -> int:
	return rules().table_of(friend.id)


func rev() -> int:
	return rules().tables[number()]["rev"]


func told(what: String) -> Array:
	return friend.log.filter(func(data: Dictionary) -> bool: return data["op"] == OP and data.get("do") == what)


func open_up() -> bool:
	say({"do": "ask", "to": Net.local_id})
	if not await wait_for(func() -> bool: return s.wants_me(friend.id)):
		return false
	await aim_at(friend.at + Vector3.UP * 1.1)
	await key(KEY_E)
	return await wait_for(func() -> bool: return s.ui.is_open() and number() != 0)


func agree() -> void:
	await wait_for(func() -> bool: return s.table.wait <= 0.0)
	await ticks(3)
	s.ui._strike.pressed.emit()
	await ticks(12)


## The whole of it stands where the parent plays its first duel.
func _duel() -> void:
	s = p.swaps
	_check_rules()
	var spot := _surface()
	place(spot + Vector3.UP * 0.1)
	friend.at = spot + Vector3(0, 0, -2.0)
	face(Vector3.FORWARD)
	await ticks(90)
	var pl: Node = p.player
	var bag := Bag.new(p, pl)
	pl.drop_weapon("ak")  # From a run before this one.
	p.trading.hardware = 20
	p.trading.goods["coffee"] = 6
	ok("this world has tables", await wait_for(func() -> bool: return s.can_ask()))
	await aim_at(friend.at + Vector3.UP * 1.1)
	ok("the offer says how to trade", offers().size() == 1 and "Challenge" in offers()[0] and "Hold to trade" in m.asks.detail, [offers(), m.asks.detail])
	Input.action_press("interact")
	ok("the key held asks for a trade", await wait_for(func() -> bool: return not rules().asked.is_empty()))
	Input.action_release("interact")
	await ticks(20)
	ok("and for no fight", m._asked_me().is_empty() and m._state["bouts"].is_empty(), m._state)
	ok("nothing is open yet", not s.ui.is_open())
	say({"do": "ask", "to": Net.local_id})
	ok("they want to as well, and both are at the table", await wait_for(func() -> bool: return s.ui.is_open()) and number() != 0)
	ok("with no yes to nothing", s.ui._strike.disabled)
	s.table.put("good:coffee", 4)
	s.table.put("hardware", 3)
	await ticks(15)
	ok("what is laid down is there for both", rules().tables[number()]["piles"].any(func(pile: Array) -> bool: return pile.size() == 2), rules().tables)
	say({"do": "lay", "n": number(), "rows": [["food:canned_food", 2], ["gun:ak", 1, {"tier": 2, "dirt": 0.3, "mag": 11, "spare": 40, "parts": ["red_dot", "nonsense"]}], ["fish:3", 1, {"fish": "pike", "kg": 5.0}]]})
	await ticks(15)
	ok("and so is theirs", s.table.theirs.size() == 3 and s.ui.buttons.has("get gun:ak"), s.table.theirs)
	ok("nobody can agree in the moment it changes", s.ui._strike.disabled and s.table.wait > 0.0)
	await wait_for(func() -> bool: return s.table.wait <= 0.0)
	await ticks(3)
	ok("it is said who gives more", s.ui._verdict.text.begins_with("Good deal") or s.ui._verdict.text.begins_with("Lopsided"), s.ui._verdict.text)
	say({"do": "yes", "n": number(), "rev": rev()})
	await ticks(15)
	ok("their yes is shown", "agrees" in s.ui._verdict.text, s.ui._verdict.text)
	s.table.put("good:coffee", 1)
	await ticks(15)
	ok("and gone once my pile changes", not s.table.they_yes and rules().tables[number()]["yes"] == [false, false])
	# A trick: they change theirs just before I agree.
	var old := rev()
	say({"do": "lay", "n": number(), "rows": [["food:canned_food", 1]]})
	s._ask({"do": "yes", "n": number(), "rev": old})
	await ticks(15)
	ok("a yes to what lay there before counts for nothing", not s.table.yes and rules().tables[number()]["yes"] == [false, false], rules().tables)
	say({"do": "lay", "n": number(), "rows": [["food:canned_food", 2], ["gun:ak", 1, {"tier": 2, "dirt": 0.3, "mag": 11, "spare": 40, "parts": ["red_dot", "nonsense"]}], ["fish:3", 1, {"fish": "pike", "kg": 5.0}]]})
	await ticks(15)
	await agree()
	ok("my yes is waiting for theirs", s.table.yes and s.ui._strike.text == "Take It Back", s.ui._verdict.text)
	ok("nothing has changed hands", bag.have("good:coffee") == 6 and "ak" not in pl.owned_weapons)
	# I change my mind and say yes again before anybody has heard of it.
	var said: Dictionary = s._said.duplicate(true)
	s.table.put("good:coffee", 1)
	s.agree()
	s.agree()
	ok("a yes counts for the pile it was said to", not _server or s._said == said and not s.table.yes, [s._said, said])
	await ticks(12)
	s.table.back("good:coffee", 1)
	await ticks(12)
	await agree()
	s.ui._strike.pressed.emit()
	await ticks(12)
	ok("it can be taken back", not s.table.yes)
	await agree()
	var cans := bag.have("food:canned_food")
	var fish: int = p.fishing.creel.fish.size()
	var metal := bag.have("hardware")
	say({"do": "yes", "n": number(), "rev": rev()})
	ok("both agree, and it is done", await wait_for(func() -> bool: return not s.ui.is_open()) and number() == 0)
	ok("mine is gone", bag.have("good:coffee") == 1 and bag.have("hardware") == metal - 3, [bag.have("good:coffee"), bag.have("hardware")])
	ok("theirs is here", bag.have("food:canned_food") == cans + 2 and p.fishing.creel.fish.size() == fish + 1 and "ak" in pl.owned_weapons)
	ok("the gun is as it was", pl.loot_rarity_of("ak") == 2 and absf(pl.wear.of("ak") - 0.3) < 0.01 and int(pl._ammo["ak"]["mag"]) == 11 and bag.have("ammo:ak") == 40, [pl.loot_rarity_of("ak"), pl.wear.of("ak"), pl._ammo["ak"]])
	ok("and only real parts are on it", GunParts.on("ak") == GunParts.clean("ak", ["red_dot"]), GunParts.on("ak"))
	ok("the keys are free again", not pl.overlay_locked)
	if _server:
		ok("they were told as well", told("done").size() == 1)
	await ticks(30)

	ok("another table, asked by them", await open_up())
	s.table.put("gun:ak", 1)
	await ticks(10)
	var sent: Array = rules().tables[number()]["piles"].filter(func(pile: Array) -> bool: return not pile.is_empty())[0][0]
	ok("the gun goes with its rounds", int(sent[2]["mag"]) == 11 and int(sent[2]["spare"]) == 40 and int(sent[2]["tier"]) == 2, sent)
	s.table.put("ammo:ak", 30)
	await ticks(10)
	ok("but not with those that lie there by themselves", s.table.more_of("gun:ak")["spare"] == 10, s.table.more_of("gun:ak"))
	say({"do": "lay", "n": number(), "rows": [["good:dragon_eggs", 2], ["good:soap", 1]]})
	await ticks(10)
	await wait_for(func() -> bool: return s.table.wait <= 0.0)
	await ticks(3)
	ok("what this game does not know is not traded for", s.ui._strike.disabled and "Update" in s.ui._verdict.text, s.ui._verdict.text)
	s.table.lie([])
	var pile: Dictionary[String, int] = s.table.mine.duplicate()
	for i in Rules.MOST_ROWS + 1:
		s.table.mine["fish:%d" % i] = 1
	ok("nobody gives more kinds of things than are passed on", "too much" in s.table.hitch(), s.table.hitch())
	s.table.mine.assign(pile)
	pl.drop_weapon("m79")
	pl.take_weapon("mgl", 0)
	pl._ensure_ammo("mgl")
	var most: int = SkillTrees.most_reserve("mgl")
	Table._set_spare(pl, "mgl", most)
	s.table.lie(Rules.clean([["gun:m79", 1, {"mag": 1, "spare": 4}]]))
	ok("nor rounds that would be lost on the way", "rounds" in s.table.hitch(), s.table.hitch())
	Table._set_spare(pl, "mgl", most - 4)
	ok("with room for them they come along", s.table.hitch() == "", s.table.hitch())
	Table.settle(bag, {}, {"gun:m79": 1}, {"gun:m79": {"mag": 1, "spare": 4}})
	ok("every one", bag.have("ammo:m79") == most and bag.have("ammo:mgl") == most, [bag.have("ammo:m79"), bag.have("ammo:mgl"), most])
	pl.drop_weapon("m79")
	Table._set_spare(pl, "mgl", 0)
	Table.settle(bag, {}, {"gun:m79": 1}, {"gun:m79": {"mag": 3, "spare": 2}})
	ok("what the magazine here does not hold is loose", int(pl._ammo["m79"]["mag"]) + bag.have("ammo:m79") == 5, pl._ammo["m79"])
	pl.drop_weapon("mp5")
	s.table.lie(Rules.clean([["ammo:mp5", 10]]))
	var loaded: int = bag.have("ammo:mp5")
	var fires: bool = pl.owned_weapons.any(func(kind: String) -> bool: return kind != "" and Table._caliber(kind) == Table._caliber("mp5"))
	ok("rounds need a gun that fires them", fires or "no gun" in s.table.hitch(), [s.table.hitch(), loaded])
	Table._set_spare(pl, "ak", 40)
	Table.settle(bag, {}, {"ammo:ak": 10}, {})
	ok("and ten are ten", bag.have("ammo:ak") == 50, bag.have("ammo:ak"))
	Table._set_spare(pl, "ak", 40)
	say({"do": "lay", "n": number(), "rows": [["pack:parachute", 60]]})
	await ticks(10)
	await wait_for(func() -> bool: return s.table.wait <= 0.0)
	await ticks(3)
	ok("nor what there is no room for", s.ui._strike.disabled and "full" in s.ui._verdict.text, s.ui._verdict.text)
	s.ui.close()
	ok("walking off ends it for both", await wait_for(func() -> bool: return number() == 0))
	await ticks(10)
	ok("and nothing is lost", "ak" in pl.owned_weapons and bag.have("ammo:ak") == 40)
	if _server:
		ok("they hear that", told("shut").size() == 1)
	say({"do": "ask", "to": Net.local_id})
	await ticks(30)
	ok("a third one", await open_up())
	if _server:
		_server._by_id[Net.local_id]["health"] -= 8.0
	else:
		pl.health -= 5.0
	ok("whoever is hurt is up at once", await wait_for(func() -> bool: return not s.ui.is_open() and number() == 0))
	await ticks(30)
	ok("a fourth", await open_up())
	friend.at += Vector3(0, 0, -14.0)
	ok("and too far away is the end of it", await wait_for(func() -> bool: return not s.ui.is_open() and number() == 0))
	s._hear({"do": "done", "n": 5, "rev": 2})
	ok("nobody is done with what they never agreed to", bag.have("good:coffee") == 1)
	await _old_money()


## Banknotes still lie in the tills. They buy nothing, and burn well.
func _old_money() -> void:
	var found := 0
	for till: Variant in p.trading.registers.slice(0, 30):
		found += 1 if p.trading._rows_of(till).any(func(row: Array) -> bool: return row[0] == "banknotes") else 0
	ok("some tills have old money in them", found > 5 and found < 30, found)
	var pack: RefCounted = p.logistics.pack
	pack.add("banknotes", 3)
	ok("it is worth nothing to anybody", Bag.describe("pack:banknotes")["worth"] == 0.0)
	p.survival.forced_rain = 1.0
	p.survival._around.roof = false
	ok("it will not burn in the rain", p.survival.quick.refusal("banknotes") != "")
	p.survival.forced_rain = 0.0
	var fires: int = p.forts.qa_count(Net.local_id, true)
	ok("a wad is lit", p.survival.quick.use("banknotes", pack), p.survival.quick.refusal("banknotes"))
	ok("and a fire burns in front of you", await wait_for(func() -> bool: return p.forts.qa_count(Net.local_id, true) == fires + 1) and pack.count("banknotes") == 2 and p.survival._near_campfire(), pack.count("banknotes"))
	ok("one is enough", not p.survival.quick.use("banknotes", pack) and pack.count("banknotes") == 2)


## The one between them, without a game.
func _check_rules() -> void:
	var r := Rules.new()
	var spots := {1: Vector3.ZERO, 2: Vector3(2, 0, 0), 3: Vector3(3, 0, 0), 4: Vector3(40, 0, 0)}
	var heard: Array = []
	r.where = func(id: int) -> Vector3: return spots.get(id, Vector3.INF)
	r.tell = func(id: int, words: Dictionary) -> void: heard.append([id, words["do"]])
	r.handle(1, {"do": "ask", "to": 4})
	r.handle(1, {"do": "ask", "to": 1})
	r.handle(1, {"do": "ask", "to": "x"})
	ok("nobody asks from afar, or themselves", r.asked.is_empty() and heard == [[1, "no"], [1, "no"], [1, "no"]], heard)
	r.handle(1, {"do": "ask", "to": 2})
	r.handle(3, {"do": "ask", "to": 2})
	r.handle(2, {"do": "ask", "to": 1})
	ok("two who ask each other sit down", r.table_of(1) != 0 and r.table_of(1) == r.table_of(2) and r.asked.is_empty())
	var n := r.table_of(1)
	r.handle(3, {"do": "ask", "to": 2})
	ok("and a third waits", heard[-1] == [3, "no"] and r.asked.is_empty())
	r.handle(3, {"do": "lay", "n": n, "rows": [["scrap", 5]]})
	r.handle(3, {"do": "off", "n": n})
	ok("nobody else touches their table", r.tables[n]["piles"] == [[], []])
	r.handle(1, {"do": "yes", "n": n, "rev": 0})
	r.handle(2, {"do": "yes", "n": n, "rev": 0})
	ok("nothing for nothing is no trade", r.tables.has(n))
	r.handle(1, {"do": "lay", "n": n, "rows": [["scrap", 5], ["scrap", 5], ["hardware", -3], ["hardware", 1e12], ["x".repeat(99), 1], [4, 1], "no"]})
	ok("only what makes sense is passed on", r.tables[n]["piles"].has([["scrap", 5, {}]]), r.tables[n]["piles"])
	r.handle(1, {"do": "yes", "n": n, "rev": 1})
	heard.clear()
	r.handle(2, {"do": "yes", "n": n, "rev": 1})
	ok("two times yes, and both hear that it is done", heard.size() == 2 and heard.all(func(row: Array) -> bool: return row[1] == "done") and r.tables.is_empty(), heard)
	r.handle(1, {"do": "ask", "to": 2})
	for i in 200:
		r.tick(0.1)
	ok("a question does not stand for ever", r.asked.is_empty())
	r.handle(1, {"do": "ask", "to": 2})
	r.handle(2, {"do": "ask", "to": 1})
	heard.clear()
	r.gone(2)
	ok("who leaves the world leaves the table", r.tables.is_empty() and heard.has([1, "shut"]), heard)
