extends Node
## The referee of the duels and The Pit, on its own: every game from the first round to the last.
## godot --headless --path godot res://tools/qa_match_rules.tscn

const Games := preload("res://scripts/matches/match_games.gd")
const Rules := preload("res://scripts/matches/match_rules.gd")
const Site := preload("res://scripts/matches/pit_site.gd")
const Book := preload("res://scripts/matches/rival_book.gd")
const Phase := Games.Phase
const Game := Games.Game
const STEP := 1.0 / 30.0

var fails := 0
var rules: Rules
var at := {}
var told := {}
var shouted: Array[Dictionary] = []


func ok(what: String, good: bool, extra: Variant = "") -> void:
	print("PASS " if good else "FAIL ", what, "  ", extra)
	fails += 0 if good else 1


func _ready() -> void:
	_duel()
	_refusals()
	_board()
	_teams()
	_free_for_all()
	_gun_game()
	_hunt()
	_moving_house()
	_book()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func uid(id: int) -> String:
	return ("%d" % id).sha256_text().left(ClanPass.LENGTH)


func fresh(people: Array) -> void:
	at.clear()
	told.clear()
	shouted.clear()
	rules = Rules.new()
	rules.where = func(id: int) -> Vector3: return at.get(id, Vector3.INF)
	rules.moved = func(id: int, spot: Vector3) -> void: at[id] = spot
	rules.tell = func(id: int, words: Dictionary) -> void: told[id] = told.get(id, []) + [words]
	rules.shout = func(words: Dictionary) -> void: shouted.append(words)
	for id: int in people:
		at[id] = Vector3(100.0 + id, 0, 0)
		rules.handle(id, {"do": "hello", "u": uid(id)})


func run(seconds: float) -> void:
	for i in ceili(seconds / STEP):
		rules.tick(STEP)


func ask(from: int, to: int) -> void:
	var mid: Vector3 = (at[from] + at[to]) * 0.5
	rules.handle(from, {"do": "ask", "to": to, "at": WorldNet.pack_vec3(mid), "a": WorldNet.pack_vec3(mid + Vector3(9, 0, 0)), "b": WorldNet.pack_vec3(mid - Vector3(9, 0, 0))})


func hit(from: int, to: int, amount := 9.0) -> void:
	rules.handle(from, {"do": "hit", "to": to, "d": amount, "z": 0})


## Put somebody down for sure, whatever the limits on a single hit.
func finish(from: int, to: int) -> void:
	for i in 12:
		if not rules.bout_of(to)["who"][to]["up"]:
			return
		hit(from, to)
		run(0.4)


func last_no(id: int) -> String:
	var said: Array = told.get(id, []).filter(func(words: Dictionary) -> bool: return words.get("do") == "no")
	return said[-1]["why"] if not said.is_empty() else ""


func _duel() -> void:
	fresh([1, 2, 3])
	ask(1, 2)
	ok("a challenge waits for an answer", rules.bouts.size() == 1 and not rules.fighting(1) and not rules.fighting(2))
	rules.handle(3, {"do": "answer", "ok": true})
	rules.handle(1, {"do": "answer", "ok": true})
	ok("and only the one who was asked can give it", not rules.fighting(1))
	rules.handle(2, {"do": "answer", "ok": true})
	var bout: Dictionary = rules.bout_of(1)
	ok("then both stand on their marks, eighteen metres apart", bout["phase"] == Phase.COUNT and is_equal_approx(at[1].distance_to(at[2]), 18.0))
	hit(1, 2)
	ok("nobody is hurt before the count is over", bout["who"][2]["hp"] == Games.FULL)
	run(3.1)
	hit(1, 2, 0.95)
	ok("a rifle takes a sixth of it", bout["phase"] == Phase.LIVE and is_equal_approx(bout["who"][2]["hp"], 82.9), bout["who"][2]["hp"])
	ok("and whoever was hit hears from whom", told[2][-1]["do"] == "hurt" and told[2][-1]["by"] == 1)
	hit(1, 2, 9999.0)
	hit(1, 2, NAN)
	hit(1, 2, -5.0)
	hit(3, 1)
	ok("one made-up hit is no more than a hard one, and a bystander has none", bout["who"][2]["hp"] == 0.0 and bout["who"][1]["hp"] == Games.FULL)
	ok("the round is over", bout["phase"] == Phase.POINT and bout["who"][1]["score"] == 1 and bout["won"] == [1])
	run(2.7)
	ok("and the next one begins with both whole", bout["phase"] == Phase.COUNT and bout["round"] == 2 and bout["who"][2]["hp"] == Games.FULL and bout["who"][2]["up"])
	run(3.1)
	at[1] = bout["at"] + Vector3(20, 0, 0)
	run(2.0)
	ok("outside the ring the clock runs", bout["who"][1]["out"] > 1.5 and bout["who"][1]["up"], bout["who"][1]["out"])
	at[1] = bout["at"]
	run(0.2)
	ok("and stops when they are back", bout["who"][1]["out"] == 0.0)
	at[1] = bout["at"] + Vector3(20, 0, 0)
	run(4.2)
	ok("four seconds cost the round", bout["who"][2]["score"] == 1 and shouted[-1]["do"] == "fell" and shouted[-1]["by"] == 0)
	for i in 2:
		run(5.8)
		finish(1, 2)
	ok("three rounds win it", bout["phase"] == Phase.DONE and bout["won"] == [1] and bout["who"][1]["score"] == 3)
	run(6.1)
	ok("and then it is gone", rules.bouts.is_empty() and not rules.fighting(1))
	fresh([1, 2])
	ask(1, 2)
	rules.handle(2, {"do": "answer", "ok": true})
	run(3.1)
	run(91.0)
	bout = rules.bout_of(1)
	ok("time runs out with both whole: nobody's round", bout["who"][1]["score"] == 0 and bout["who"][2]["score"] == 0 and bout["round"] >= 1)
	run(6.0)
	hit(1, 2, 1.0)
	run(91.0)
	ok("otherwise it goes to whoever has more left", bout["who"][1]["score"] == 1, bout["round"])
	at.erase(2)
	run(0.1)
	ok("whoever leaves the world hands it over", bout["phase"] == Phase.DONE and bout["won"] == [1])


func _refusals() -> void:
	fresh([1, 2])
	ask(1, 2)
	at.erase(1)
	rules.handle(2, {"do": "answer", "ok": true})
	ok("nobody is taken out of a pod for a duel", rules.bouts.is_empty() and last_no(2) == "far", rules.bouts)
	fresh([1, 2, 3])
	at[2] = at[1] + Vector3(12, 0, 0)
	ask(1, 2)
	ok("nobody is challenged from afar", rules.bouts.is_empty() and last_no(1) == "far")
	at[2] = at[1] + Vector3(2, 0, 0)
	rules.handle(1, {"do": "ask", "to": 2, "at": WorldNet.pack_vec3(at[1]), "a": WorldNet.pack_vec3(at[1] + Vector3(200, 0, 0)), "b": WorldNet.pack_vec3(at[1])})
	ok("nor sent across the map", rules.bouts.is_empty() and last_no(1) == "ground")
	rules.handle(1, {"do": "ask", "to": 2, "at": "here", "a": [1], "b": null})
	rules.handle(1, {"do": "ask", "to": {}, "at": []})
	rules.handle(1, {"do": "hit", "to": 2, "d": 4})
	ok("nonsense does nothing", rules.bouts.is_empty())
	ask(1, 2)
	ask(3, 1)
	ok("one challenge at a time", rules.bouts.size() == 1 and last_no(3) == "busy")
	run(12.2)
	ok("no answer is a no", rules.bouts.is_empty() and last_no(1) == "declined")
	ask(1, 2)
	ok("and they are left alone for a while", rules.bouts.is_empty() and last_no(1) == "wait")
	run(16.0)
	ask(1, 2)
	at[2] = at[1] + Vector3(40, 0, 0)
	run(0.1)
	ok("walking away is a no as well", rules.bouts.is_empty())


func to_board(ids: Array) -> void:
	for id: int in ids:
		at[id] = Site.middle() + Vector3(4, 0, 10)
		rules.handle(id, {"do": "join"})


func _board() -> void:
	fresh([1, 2, 3])
	rules.handle(1, {"do": "join"})
	ok("the board is only for those who are there", rules.lobby["who"].is_empty())
	to_board([1, 2, 3])
	ok("zombies leave everybody in the building alone", rules.spared(1) and not rules.fighting(1))
	at[3] = Site.middle() + Vector3(4, 0, 20)
	ok("but nobody in front of it", not rules.spared(3))
	to_board([3])
	rules.handle(2, {"do": "set", "game": Game.FREE})
	rules.handle(2, {"do": "start"})
	ok("whoever was first has the say", rules.lobby["game"] == Game.DUEL and rules.bouts.is_empty())
	rules.handle(1, {"do": "set", "guns": 4, "goal": 5})
	rules.handle(1, {"do": "set", "goal": 4000})
	ok("and picks the guns and the goal, from what there is", rules.lobby["guns"] == 4 and rules.lobby["goal"] == 5)
	at[3] = Site.spot(Vector2.ZERO)
	rules.handle(1, {"do": "start"})
	var bout: Dictionary = rules.pit_bout()
	ok("one against one is the first two", bout["who"].keys() == [1, 2] and Site.on_floor(at[1]) and Site.on_floor(at[2]))
	ok("who else is on the floor gets a seat", not Site.on_floor(at[3]) and told[3][-1]["do"] == "seat" and at[3].y > Site.middle().y + 3.0)
	rules.handle(1, {"do": "set", "game": Game.FREE})
	ok("nothing is changed while it is on", rules.lobby["game"] == Game.DUEL)
	var first: Vector3 = at[1]
	run(3.1)
	at[1] = Site.spot(Vector2(0, 11))
	run(4.2)
	ok("leaving the floor costs the round", bout["who"][2]["score"] == 1)
	run(2.7)
	ok("they change ends", at[1].distance_to(first) > 15.0)
	rules.handle(2, {"do": "leave"})
	ok("giving up ends it", bout["phase"] == Phase.DONE and bout["won"] == [1])
	run(6.2)
	ok("the board still has everybody for another", rules.lobby["who"].size() == 3 and rules.bouts.is_empty(), rules.lobby)
	at[1] = Vector3.ZERO
	run(0.1)
	ok("and the say passes on", rules.lobby["who"].keys()[0] == 2)
	rules.gone(2)
	ok("also when somebody leaves the world", rules.lobby["who"].keys() == [3] and not rules.uids.has(2))


func _teams() -> void:
	fresh([1, 2, 3, 4])
	to_board([1, 2, 3, 4])
	rules.handle(1, {"do": "set", "game": Game.TEAMS})
	ok("sides fill up evenly", rules.lobby["who"].values().count(0) == 2)
	rules.handle(1, {"do": "side"})
	rules.handle(3, {"do": "side"})
	rules.handle(1, {"do": "start"})
	ok("both sides need somebody", rules.bouts.is_empty() and last_no(1) == "sides")
	rules.handle(1, {"do": "side"})
	rules.handle(3, {"do": "side"})
	rules.handle(1, {"do": "start"})
	var bout: Dictionary = rules.pit_bout()
	run(3.1)
	hit(1, 3)
	ok("friends cannot hurt each other", bout["who"][3]["hp"] == Games.FULL)
	finish(1, 2)
	ok("with one of two down it goes on", bout["phase"] == Phase.LIVE)
	hit(2, 1)
	ok("and the fallen do no harm", bout["who"][1]["hp"] == Games.FULL)
	finish(3, 4)
	ok("then the whole side has the round", bout["who"][1]["score"] == 1 and bout["who"][3]["score"] == 1 and bout["who"][4]["score"] == 0)
	rules.handle(4, {"do": "leave"})
	ok("two against one can still be played", bout["phase"] == Phase.POINT and bout["who"].size() == 3)


func _free_for_all() -> void:
	fresh([1, 2, 3])
	to_board([1, 2, 3])
	rules.handle(1, {"do": "set", "game": Game.FREE})
	rules.handle(1, {"do": "set", "goal": 5})
	rules.handle(1, {"do": "start"})
	var bout: Dictionary = rules.pit_bout()
	run(3.1)
	finish(1, 2)
	ok("a takedown is a point", bout["who"][1]["score"] == 1 and bout["phase"] == Phase.LIVE)
	run(2.6)
	ok("the fallen are back, far from the rest", bout["who"][2]["up"] and at[2].distance_to(at[1]) > 6.0 and at[2].distance_to(at[3]) > 6.0)
	hit(1, 2)
	ok("and safe for a moment", bout["who"][2]["hp"] == Games.FULL)
	for i in 4:
		run(4.0)
		finish(1, 2)
	ok("five win it", bout["phase"] == Phase.DONE and bout["won"] == [1])


func _gun_game() -> void:
	fresh([1, 2])
	to_board([1, 2])
	rules.handle(1, {"do": "set", "game": Game.GUNS})
	rules.handle(1, {"do": "start"})
	var bout: Dictionary = rules.pit_bout()
	run(3.1)
	finish(1, 2)
	ok("a takedown is the next gun", bout["who"][1]["step"] == 1 and bout["who"][2]["step"] == 0)
	for i in Games.LADDER.size() - 1:
		run(4.0)
		finish(1, 2)
	ok("the last gun wins it", bout["phase"] == Phase.DONE and bout["won"] == [1], bout["who"][1]["step"])


func _hunt() -> void:
	fresh([1, 2, 3])
	to_board([1, 2, 3])
	rules.handle(1, {"do": "set", "game": Game.HUNT})
	rules.handle(1, {"do": "start"})
	var bout: Dictionary = rules.pit_bout()
	ok("one hunts, and takes more", bout["hunter"] == 1 and bout["who"][1]["hp"] == Games.HUNTER_FULL)
	ok("far from the others", at[1].distance_to(at[2]) > 15.0 and at[2].distance_to(at[3]) < 6.0)
	run(3.1)
	hit(2, 3)
	ok("the hunted are on one side", bout["who"][3]["hp"] == Games.FULL)
	finish(1, 2)
	ok("a catch is a point", bout["who"][1]["score"] == 1 and bout["phase"] == Phase.LIVE)
	finish(1, 3)
	ok("catching all ends the round", bout["phase"] == Phase.POINT and bout["who"][1]["score"] == 2)
	run(2.7)
	ok("the next one hunts", bout["hunter"] == 2)
	run(3.1)
	finish(1, 2)
	ok("bringing the hunter down saves everybody left", bout["who"][1]["score"] == 3 and bout["who"][3]["score"] == 1)
	run(5.8)
	run(90.1)
	ok("and so does the clock", bout["phase"] == Phase.DONE and bout["who"][1]["score"] == 4 and bout["who"][2]["score"] == 1 and bout["won"] == [1], bout["who"])


## The game that kept the world leaves in the middle of a round.
func _moving_house() -> void:
	fresh([1, 2, 3, 4, 5, 6, 7, 8])
	to_board([1, 2, 3, 4, 5, 6, 7, 8])
	rules.handle(1, {"do": "set", "game": Game.TEAMS})
	rules.handle(1, {"do": "start"})
	run(3.1)
	hit(1, 2, 1.0)
	var rows: Array = JSON.parse_string(JSON.stringify(rules.pack()))
	ok("eight fighters fit in one message", JSON.stringify(rules.pack()).length() < 2600, JSON.stringify(rules.pack()).length())
	var state: Dictionary = Rules.checked(rows)
	ok("and come out as they went in", state["bouts"].size() == 1 and state["bouts"].values()[0]["who"][2]["hp"] == 82.0 and state["uids"][3] == uid(3))
	for bad: Variant in [null, [], [1, 2, 3], [[[1]], [0, 0, 0, []], []], [[], [0, 0, 0, "x"], []], {"a": 1}]:
		ok("nonsense is nothing", Rules.checked(bad).is_empty(), bad)
	var where := at.duplicate()
	fresh([])
	at.merge(where)
	rules.adopt(state)
	ok("the next one carries on with the round", rules.pit_bout()["phase"] == Phase.LIVE and rules.pit_bout()["who"][2]["hp"] == 82.0)
	rules.handle(1, {"do": "hit", "to": 2, "d": 9.0, "z": 1})
	ok("to its end", not rules.pit_bout()["who"][2]["up"])
	var last: int = rules.pit_bout()["id"]
	rules._next = 1  # As one who was asleep through every match so far.
	rules.adopt({"bouts": {}, "lobby": state["lobby"], "uids": {}})
	ok("and gives out no number that was used before", rules._next > last or rules._next >= Rules._fresh_id() - 1, [last, rules._next])


func _book() -> void:
	Book.path = "user://qa_rivals.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Book.path))
	var book := Book.new()
	ok("somebody new has no score", book.words(uid(5)) == "")
	book.note(uid(5), "Sam", true)
	book.note(uid(5), "Sam", true)
	book.note(uid(5), "Sam", false)
	book.note("", "Nobody", true)
	ok("wins and losses add up", book.words(uid(5)) == "YOU LEAD 2 TO 1" and book.rows.size() == 1)
	var again := Book.new()
	again.note(uid(5), "Sam", false)
	ok("and are still there the next time", again.words(uid(5)) == "EVEN AT 2 EACH")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Book.path))
