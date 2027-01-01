extends "res://tools/qa_bounties_net.gd"
## The missions with a story on a real world server with three guests: two who go together, so that
## what one does counts for both, and one who is somewhere else.
## godot --headless --path godot res://tools/qa_missions_net.tscn -- --insecure --port=7813

const Story := preload("res://scripts/missions/story_plan.gd")
const AIR := 2 * Story.STEPS
const LOW := 3 * Story.STEPS
const TAPE := 4 * Story.STEPS
const NIGHT := 5 * Story.STEPS
const NAMES := 6 * Story.STEPS
const CLEAN := 7 * Story.STEPS
const HORN := 8 * Story.STEPS
const MARBLE := 9 * Story.STEPS
const GATE := 10 * Story.STEPS
const LISTENED := 11 * Story.STEPS
const Shared := preload("res://scripts/missions/story_rules.gd")

var _heard: Dictionary[int, Array] = {}  # Guest -> what the server last said of it all.
var _steps: Dictionary[int, Array] = {}  # Guest -> the steps that were done with them there.
var _hurt: Dictionary[int, int] = {}


func _ready() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = 7813
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_server.port = int(arg.trim_prefix("--port="))
	add_child(_server)
	await ticks(8)
	for guest in all():
		guest.open(_server.port)
		guest.link.received.connect(_on_story.bind(guest))
		for i in 240:
			await ticks(1)
			if guest.id > 0:
				break
	await ticks(12)
	ok("all three are welcomed", all().all(func(guest: Guest) -> bool: return guest.id > 0))
	await _find()
	await _air()
	await _board()
	await _guards()
	await _bring()
	await _bearings()
	await _lamp()
	await _tape()
	await _night()
	await _names()
	await _clean()
	await _horn()
	await _marble()
	await _gate()
	await _listened()
	await _gone()
	for guest in all():
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _on_story(_from: ENetPacketPeer, data: Dictionary, _reliable: bool, guest: Guest) -> void:
	if data.get("op") == "hurt":
		_hurt[guest.id] = int(_hurt.get(guest.id, 0)) + 1
	if data.get("op") != "ow_story":
		return
	var told := Shared.checked(data["legs"])
	if not told.is_empty():
		_heard[guest.id] = told
	for row: Array in Shared.checked_done(data.get("did")):
		if guest.id in row[1]:
			_steps.get_or_add(guest.id, []).append(row[0])
			guest.link.send({"op": "ow_story", "do": "legs", "held": [row[0] + 1]}, true)


func tell(guest: Guest, words: Dictionary) -> void:
	guest.link.send(words.merged({"op": "ow_story"}), true)


func at_leg(guest: Guest, leg: int, off := Vector3(0, 0.1, 1.2)) -> void:
	put(guest, Story.at_of(leg) * off)


func did(guest: Guest) -> Array:
	return _steps.get(guest.id, [])


func _find() -> void:
	tell(_one, {"do": "legs", "held": [0]})
	tell(_other, {"do": "legs", "held": ["x", -3, 99999999999, null, 77]})
	at_leg(_one, 0, Vector3(30, 0.1, 0))
	at_leg(_two, 0, Vector3(20, 0.1, 0))
	await ticks(20)
	tell(_one, {"do": "leg", "leg": 0, "part": 0})
	await ticks(20)
	ok("not from afar", did(_one).is_empty(), did(_one))
	at_leg(_one, 0)
	await ticks(4)
	tell(_one, {"do": "leg", "leg": 0, "part": 0})
	tell(_one, {"do": "leg", "leg": "zero", "part": []})
	await ticks(20)
	ok("one reads the note, and it counts for who is with them", did(_one) == [0] and did(_two) == [0] and did(_other).is_empty(), _steps)
	ok("everybody hears who is where", _heard[_other.id][2] == [[1, [_one.id, _two.id]]] or _heard[_other.id][2] == [[1, [_two.id, _one.id]]], _heard[_other.id][2])
	at_leg(_two, 1, Vector3(0, -0.7, 0.8))
	await ticks(4)
	tell(_two, {"do": "leg", "leg": 1, "part": 0})
	await ticks(20)
	ok("far apart, each finds their own", did(_two) == [0, 1] and did(_one) == [0], _steps)
	at_leg(_one, 1, Vector3(0, -0.7, 0.8))
	await ticks(4)
	tell(_one, {"do": "leg", "leg": 1, "part": 0})
	await ticks(20)


func _air() -> void:
	at_leg(_one, 3)
	at_leg(_other, 3)
	for i in 80:
		await ticks(3)
		put_keep(_one, Story.at_of(3).origin)
		put_keep(_other, Story.at_of(3).origin)
	ok("bad air hurts whoever is on the mission, and says so", int(_hurt.get(_one.id, 0)) >= 1 and float(_server._by_id[_one.id]["health"]) < 100.0, [_hurt, _server._by_id[_one.id]["health"]])


## Stays there without being healed.
func put_keep(guest: Guest, spot: Vector3) -> void:
	guest.at = _server.zone.to_global(spot + Vector3.UP * 0.1)


func pull(guest: Guest, part: int) -> void:
	tell(guest, {"do": "leg", "leg": 2, "part": part})
	await ticks(14)


func _board() -> void:
	at_leg(_one, 2)
	at_leg(_two, 2, Vector3(6, 0.1, 5))
	at_leg(_other, 0, Vector3(300, 0.1, 0))
	await ticks(30)
	await pull(_one, 2)
	ok("everybody sees a lever go over", _heard[_two.id][0].size() == 1 and _heard[_two.id][0][0][1] == [2], _heard[_two.id][0])
	await pull(_one, 0)
	ok("and all of them fly back", _heard[_two.id][0][0][1] == [] and _heard[_two.id][0][0][3] == 1, _heard[_two.id][0])
	at_leg(_two, 2, Vector3(0.6, 0.1, 1.2))
	await ticks(6)
	for part: int in [2, 3, 1, 0]:
		await pull(_one if part % 2 else _two, part)
	ok("two can share the work", _heard[_one.id][0][0][2] > 60.0, _heard[_one.id][0])
	var rules: Shared = _server.shared.stories
	var most := 0
	rules.boards[2]["left"] = 34.0
	for i in 2600:
		await ticks(1)
		if i % 20 == 0:
			at_leg(_one, 2)
			at_leg(_two, 2, Vector3(0.6, 0.1, 1.2))
		if not rules.boards.has(2):
			break
		most = maxi(most, rules.boards[2]["sent"].size())
	await ticks(20)
	ok("infected came for it", most >= 2, most)
	ok("the air is clear for both", did(_one).has(2) and did(_two).has(2) and not did(_other).has(2), _steps)


func _guards() -> void:
	var rules: Shared = _server.shared.stories
	at_leg(_one, 3, Vector3(0, 0.1, 25))
	at_leg(_two, 3, Vector3(0, 0.1, 24))
	for i in 400:
		await ticks(1)
		if i % 20 == 0:
			at_leg(_one, 3, Vector3(0, 0.1, 25))
			at_leg(_two, 3, Vector3(0, 0.1, 24))
		if rules.guards.has(3) and rules.guards[3].all(func(row: Dictionary) -> bool: return row["id"] != 0):
			break
	await ticks(20)
	var rows: Array = _heard[_other.id][1]
	ok("everybody hears who of the infected is Vega", rows.size() == 1 and rows[0][1].size() == 4 and _server._zombies.has(rows[0][1][0][0]), rows)
	if rows.is_empty():
		return
	for i in 200:
		for row: Dictionary in rules.guards.get(3, []):
			if _server._zombies.has(row["id"]):
				_server._land_hit(_server._by_id[_two.id], row["id"], 99.0, 0)
		await ticks(4)
		at_leg(_one, 3, Vector3(0, 0.1, 25))
		at_leg(_two, 3, Vector3(0, 0.1, 24))
		if not rules.guards.has(3):
			break
	await ticks(20)
	ok("whoever puts them down, it is done for both", did(_one).has(3) and did(_two).has(3), _steps)


func _bring() -> void:
	at_leg(_one, 4)
	at_leg(_two, 4, Vector3(0.6, 0.1, 2))
	await ticks(6)
	tell(_other, {"do": "leg", "leg": 4, "part": 0})
	tell(_one, {"do": "leg", "leg": 4, "part": 0})
	await ticks(20)
	ok("one takes the medicine for both", did(_one).has(4) and did(_two).has(4) and not did(_other).has(4), _steps)
	for guest in all():
		guest.lying.clear()
	at_leg(_one, 5)
	at_leg(_other, 5, Vector3(1, 0.1, 2))
	await ticks(6)
	tell(_other, {"do": "leg", "leg": 5, "part": 0})
	await ticks(12)
	ok("nobody ends it who is not that far", did(_other) == [], did(_other))
	tell(_one, {"do": "leg", "leg": 5, "part": 0})
	tell(_one, {"do": "leg", "leg": 5, "part": 0})
	await ticks(30)
	ok("it ends at the hospital, once", did(_one).count(5) == 1 and not did(_two).has(5), _steps)
	ok("one lot of loot for all", _other.lying.values().filter(func(thing: Dictionary) -> bool: return thing["row"][0] == "gun").size() == 1, _other.lying.size())
	ok("and whoever stood by has seen the end of it", did(_other) == [5], did(_other))


## Dead Air: a line that one draws is drawn for both, and the one who has not begun gets nothing for it.
func _bearings() -> void:
	tell(_one, {"do": "legs", "held": [AIR + 1]})
	tell(_two, {"do": "legs", "held": [AIR + 1]})
	tell(_other, {"do": "legs", "held": []})
	at_leg(_one, AIR + 1)
	at_leg(_two, AIR + 1, Vector3(6, 0.1, 3))
	at_leg(_other, AIR + 1, Vector3(1, 0.1, 1.4))
	await ticks(8)
	tell(_other, {"do": "leg", "leg": AIR + 1, "part": 0})
	await ticks(12)
	ok("who is not after the voice draws no line", not did(_other).has(AIR + 1) and not did(_one).has(AIR + 1), _steps)
	tell(_one, {"do": "leg", "leg": AIR + 1, "part": 0})
	await ticks(12)
	ok("one bearing counts for both", did(_one).has(AIR + 1) and did(_two).has(AIR + 1), _steps)
	tell(_other, {"do": "legs", "held": []})
	at_leg(_other, AIR + 4)
	for guest in all():
		guest.lying.clear()
	await ticks(8)
	tell(_other, {"do": "leg", "leg": AIR + 4, "part": 0})
	await ticks(12)
	ok("the trailer pays nobody who is not at it", _other.lying.is_empty() and not did(_other).has(AIR + 4), did(_other))
	tell(_other, {"do": "legs", "held": [AIR + 4]})
	tell(_other, {"do": "leg", "leg": AIR + 4, "part": 0})
	tell(_other, {"do": "leg", "leg": AIR + 4, "part": 0})
	await ticks(30)
	ok("and whoever is, once", did(_other).count(AIR + 4) == 1 and _other.lying.size() > 3, [did(_other), _other.lying.size()])


## Low Water: one works the shutter, the other sees what was sent, and both hold the light.
func _lamp() -> void:
	tell(_one, {"do": "legs", "held": [LOW + 1]})
	tell(_two, {"do": "legs", "held": [LOW + 1]})
	tell(_other, {"do": "legs", "held": []})
	at_leg(_one, LOW + 1)
	at_leg(_two, LOW + 1, Vector3(1.2, 0.1, 1.6))
	at_leg(_other, LOW + 1, Vector3(200, 0.1, 0))
	await ticks(20)
	var sent := func(guest: Guest) -> Array:
		for row: Array in _heard[guest.id][0]:
			if row[0] == LOW + 1:
				return row
		return []
	for mark: int in [1, 0, 0]:
		tell(_one, {"do": "leg", "leg": LOW + 1, "part": mark})
		await ticks(14)
	ok("the other sees three flashes, two of them the same", sent.call(_two)[1] == [1, 0, 0], sent.call(_two))
	tell(_two, {"do": "leg", "leg": LOW + 1, "part": 7})
	tell(_two, {"do": "leg", "leg": LOW + 1, "part": 1})
	await ticks(14)
	ok("nonsense is no flash, and the last one can be theirs", sent.call(_one)[2] > 30.0, sent.call(_one))
	var rules: Shared = _server.shared.stories
	rules.boards[LOW + 1]["left"] = 22.0
	var most := 0
	for i in 1800:
		await ticks(1)
		if i % 20 == 0:
			at_leg(_one, LOW + 1)
			at_leg(_two, LOW + 1, Vector3(1.2, 0.1, 1.6))
		if not rules.boards.has(LOW + 1):
			break
		most = maxi(most, rules.boards[LOW + 1]["sent"].size())
	await ticks(20)
	ok("infected come for the light", most >= 1, most)
	ok("and the boat answers both", did(_one).has(LOW + 1) and did(_two).has(LOW + 1) and not did(_other).has(LOW + 1), _steps)


## Orange Tape: one lights the fire, and it counts for both who hold on beside it.
func _tape() -> void:
	tell(_one, {"do": "legs", "held": [TAPE + 2]})
	tell(_two, {"do": "legs", "held": [TAPE + 2]})
	tell(_other, {"do": "legs", "held": []})
	at_leg(_one, TAPE + 2, Vector3(0, 0.1, 2.6))
	at_leg(_two, TAPE + 2, Vector3(3, 0.1, 4))
	at_leg(_other, TAPE + 2, Vector3(300, 0.1, 0))
	await ticks(20)
	tell(_one, {"do": "leg", "leg": TAPE + 2, "part": 1})
	await ticks(12)
	var rules: Shared = _server.shared.stories
	ok("nonsense lights nothing", not rules.boards.has(TAPE + 2) or rules.boards[TAPE + 2]["left"] == 0.0)
	tell(_one, {"do": "leg", "leg": TAPE + 2, "part": 0})
	await ticks(14)
	ok("the other sees it burn", _heard[_two.id][0].any(func(row: Array) -> bool: return row[0] == TAPE + 2 and row[2] > 60.0), _heard[_two.id][0])
	rules.boards[TAPE + 2]["left"] = 12.0
	for i in 1000:
		await ticks(1)
		if i % 20 == 0:
			at_leg(_one, TAPE + 2, Vector3(0, 0.1, 2.6))
			at_leg(_two, TAPE + 2, Vector3(3, 0.1, 4))
		if not rules.boards.has(TAPE + 2):
			break
	await ticks(20)
	ok("and it counts for both", did(_one).has(TAPE + 2) and did(_two).has(TAPE + 2) and not did(_other).has(TAPE + 2), _steps)


## Forty-One Names: two dig at one hole, and a stranger has no business there.
func _names() -> void:
	tell(_one, {"do": "legs", "held": [NAMES + 2]})
	tell(_two, {"do": "legs", "held": [NAMES + 2]})
	tell(_other, {"do": "legs", "held": []})
	at_leg(_one, NAMES + 2, Vector3(0, 0.1, 1.7))
	at_leg(_two, NAMES + 2, Vector3(0.8, 0.1, 1.5))
	at_leg(_other, NAMES + 2, Vector3(-0.8, 0.1, 1.5))
	await ticks(20)
	var rules: Shared = _server.shared.stories
	tell(_other, {"do": "leg", "leg": NAMES + 2, "part": 0})
	await ticks(12)
	ok("a stranger digs nothing up", not rules.boards.has(NAMES + 2), rules.boards)
	for guest: Guest in [_one, _two, _one]:
		tell(guest, {"do": "leg", "leg": NAMES + 2, "part": 0})
		await ticks(4)
	await ticks(12)
	ok("both see what each of them has dug", _heard[_two.id][0].any(func(row: Array) -> bool: return row[0] == NAMES + 2 and row[1].size() == 3), _heard[_two.id][0])
	for guest: Guest in [_two, _one]:
		tell(guest, {"do": "leg", "leg": NAMES + 2, "part": 0})
		await ticks(4)
	await ticks(14)
	ok("and the box is there for both", did(_one).has(NAMES + 2) and did(_two).has(NAMES + 2), _steps)


## Clean Water: each at a wheel.
func _clean() -> void:
	tell(_one, {"do": "legs", "held": [CLEAN + 1]})
	tell(_two, {"do": "legs", "held": [CLEAN + 1]})
	at_leg(_one, CLEAN + 1, Vector3(0, 0.1, 1.3))
	at_leg(_two, CLEAN + 1, Vector3(0.6, 0.1, 1.3))
	at_leg(_other, CLEAN + 1, Vector3(300, 0.1, 0))
	await ticks(20)
	var rules: Shared = _server.shared.stories
	tell(_one, {"do": "leg", "leg": CLEAN + 1, "part": 7})
	tell(_one, {"do": "leg", "leg": CLEAN + 1, "part": -2})
	for row: Array in [[_one, 0, 2], [_two, 1, 3], [_two, 2, 1]]:
		for k: int in row[2]:
			ok("it does not run yet", not rules.boards.has(CLEAN + 1) or rules.boards[CLEAN + 1]["left"] == 0.0)
			tell(row[0], {"do": "leg", "leg": CLEAN + 1, "part": row[1]})
			await ticks(5)
	await ticks(14)
	ok("both hear it run", _heard[_one.id][0].any(func(row: Array) -> bool: return row[0] == CLEAN + 1 and row[2] > 60.0) and _heard[_two.id][0].any(func(row: Array) -> bool: return row[0] == CLEAN + 1 and row[2] > 60.0), _heard[_two.id][0])
	rules.boards[CLEAN + 1]["left"] = 1.0
	await ticks(90)
	ok("and the mains are clean for both", did(_one).has(CLEAN + 1) and did(_two).has(CLEAN + 1), _steps)
	for guest in all():
		guest.lying.clear()
	at_leg(_one, CLEAN + 2, Vector3(0, 0.1, 1.2))
	at_leg(_two, CLEAN + 2, Vector3(1, 0.1, 2.0))
	await ticks(12)
	tell(_one, {"do": "leg", "leg": CLEAN + 2, "part": 0})
	await ticks(30)
	ok("the hydrant pays", did(_one).has(CLEAN + 2) and did(_two).has(CLEAN + 2) and _one.lying.size() > 3, [_steps, _one.lying.size()])


## Night Watch: the server knows the number too, and who is not that far opens nothing.
func _night() -> void:
	tell(_one, {"do": "legs", "held": [NIGHT]})
	tell(_two, {"do": "legs", "held": [NIGHT]})
	at_leg(_one, NIGHT, Vector3(-0.7, 0.1, 0.9))
	at_leg(_two, NIGHT, Vector3(0.7, 0.1, 0.9))
	await ticks(12)
	tell(_one, {"do": "leg", "leg": NIGHT, "part": 0})
	await ticks(14)
	ok("whoever is in the tower hears the voice", did(_one).has(NIGHT) and did(_two).has(NIGHT), _steps)
	at_leg(_one, NIGHT + 1, Vector3(0, -0.75, 1.0))
	at_leg(_two, NIGHT + 1, Vector3(1, -0.75, 3.0))
	at_leg(_other, NIGHT + 1, Vector3(0, -0.75, 1.2))
	await ticks(12)
	tell(_other, {"do": "leg", "leg": NIGHT + 1, "part": 468})
	tell(_one, {"do": "leg", "leg": NIGHT + 1, "part": 123})
	await ticks(14)
	ok("not with a wrong number, and not by a stranger", not did(_one).has(NIGHT + 1) and not did(_other).has(NIGHT + 1), _steps)
	tell(_one, {"do": "leg", "leg": NIGHT + 1, "part": 468})
	await ticks(14)
	ok("the right one opens it for both", did(_one).has(NIGHT + 1) and did(_two).has(NIGHT + 1), _steps)
	for guest in all():
		guest.lying.clear()
	at_leg(_one, NIGHT + 2, Vector3(1.2, 0.1, 0))
	await ticks(12)
	tell(_one, {"do": "leg", "leg": NIGHT + 2, "part": 0})
	await ticks(30)
	ok("and the boat pays for the tin", did(_one).has(NIGHT + 2) and _one.lying.size() > 3, [did(_one), _one.lying.size()])


## The Horn and One Marble: the reed of one is in the case for both, one throws the levers, and what
## is in the drains is gone for both.
func _horn() -> void:
	tell(_one, {"do": "legs", "held": [HORN + 3]})
	tell(_two, {"do": "legs", "held": [HORN + 3]})
	tell(_other, {"do": "legs", "held": []})
	at_leg(_one, HORN + 3, Vector3(0, 0.1, 1.3))
	at_leg(_two, HORN + 3, Vector3(1.5, 0.1, 2.0))
	at_leg(_other, HORN + 3, Vector3(0.4, 0.1, 1.4))
	await ticks(20)
	tell(_other, {"do": "leg", "leg": HORN + 3, "part": 0})
	await ticks(12)
	ok("a stranger puts nothing in", not did(_one).has(HORN + 3), _steps)
	tell(_one, {"do": "leg", "leg": HORN + 3, "part": 0})
	await ticks(14)
	ok("the reed is in for both", did(_one).has(HORN + 3) and did(_two).has(HORN + 3), _steps)
	tell(_one, {"do": "legs", "held": [HORN + 4]})
	tell(_two, {"do": "legs", "held": [HORN + 4]})
	at_leg(_one, HORN + 4, Vector3(0, 0.1, 1.4))
	at_leg(_two, HORN + 4, Vector3(0.9, 0.1, 1.6))
	await ticks(20)
	for row: Array in [[_one, 2], [_two, 3], [_one, 1], [_two, 0]]:
		tell(row[0], {"do": "leg", "leg": HORN + 4, "part": row[1]})
		await ticks(6)
	await ticks(14)
	ok("both hear it sound", [_one, _two].all(func(guest: Guest) -> bool: return _heard[guest.id][0].any(func(row: Array) -> bool: return row[0] == HORN + 4 and row[2] > 70.0)), _heard[_two.id][0])
	for guest in all():
		guest.lying.clear()
	_server.shared.stories.boards[HORN + 4]["left"] = 1.0
	await ticks(90)
	ok("and the boat is past the rocks for both", did(_one).has(HORN + 4) and did(_two).has(HORN + 4) and _one.lying.size() > 3, [_steps, _one.lying.size()])


func _marble() -> void:
	tell(_one, {"do": "legs", "held": [MARBLE + 4]})
	tell(_two, {"do": "legs", "held": [MARBLE + 4]})
	at_leg(_one, MARBLE + 4, Vector3(0, 0.1, -3))
	at_leg(_two, MARBLE + 4, Vector3(1, 0.1, -3))
	at_leg(_other, MARBLE + 4, Vector3(400, 0.1, 0))
	var rules: Shared = _server.shared.stories
	for i in 400:
		await ticks(1)
		if rules.guards.has(MARBLE + 4) and rules.guards[MARBLE + 4].all(func(row: Dictionary) -> bool: return row["id"] != 0):
			break
	ok("four wait in the drain", rules.guards.has(MARBLE + 4) and rules.guards[MARBLE + 4].size() == 4, rules.guards)
	for row: Dictionary in rules.guards.get(MARBLE + 4, []):
		if row["id"] != 0:
			rules.Held.put_away(rules.host, [row["id"]])
	await ticks(40)
	ok("and when they are gone it is safe for both", did(_one).has(MARBLE + 4) and did(_two).has(MARBLE + 4), _steps)


func _gone() -> void:
	tell(_two, {"do": "legs", "held": [2]})
	await ticks(20)
	_two.close()
	await ticks(60)
	ok("who leaves is nowhere any more", not _server.shared.stories.everyone().has(_two.id) and _server.shared.stories.holders.get(2, {}).is_empty(), _server.shared.stories.holders)


func _gate() -> void:
	tell(_one, {"do": "legs", "held": [GATE]})
	tell(_two, {"do": "legs", "held": [GATE]})
	tell(_other, {"do": "legs", "held": []})
	at_leg(_one, GATE, Vector3(-4.2, 0.1, 1.2))
	at_leg(_two, GATE, Vector3(0, 0.1, 25.0))
	at_leg(_other, GATE, Vector3(1.0, 0.1, 1.0))
	await ticks(20)
	tell(_two, {"do": "leg", "leg": GATE, "part": 0})
	tell(_other, {"do": "leg", "leg": GATE, "part": 0})
	await ticks(12)
	ok("nobody talks to her from the road, or for somebody else", not did(_one).has(GATE) and not did(_two).has(GATE), _steps)
	tell(_one, {"do": "leg", "leg": GATE, "part": 0})
	await ticks(14)
	ok("across the barn is near enough, and it counts for both", did(_one).has(GATE) and did(_two).has(GATE), _steps)
	tell(_one, {"do": "legs", "held": [GATE + 3]})
	tell(_two, {"do": "legs", "held": [GATE + 3]})
	at_leg(_one, GATE + 3, Vector3(0, 0.1, 1.4))
	at_leg(_two, GATE + 3, Vector3(1.0, 0.1, 1.4))
	await ticks(20)
	for i in 5:
		tell([_one, _two][i % 2], {"do": "leg", "leg": GATE + 3, "part": 0})
		await ticks(5)
	await ticks(14)
	ok("both dig at the same hole", did(_one).has(GATE + 3) and did(_two).has(GATE + 3), _steps)
	for guest in all():
		guest.lying.clear()
	tell(_one, {"do": "legs", "held": [GATE + 5]})
	at_leg(_one, GATE + 5, Vector3(0, 0.1, 1.4))
	await ticks(20)
	tell(_one, {"do": "leg", "leg": GATE + 5, "part": 0})
	await ticks(60)
	ok("what the family can spare is thrown out for everybody", did(_one).has(GATE + 5) and _one.lying.size() > 3, _one.lying.size())


func _listened() -> void:
	tell(_one, {"do": "legs", "held": [LISTENED + 3]})
	tell(_two, {"do": "legs", "held": [LISTENED + 3]})
	tell(_other, {"do": "legs", "held": []})
	at_leg(_one, LISTENED + 3, Vector3(0.5, 0.1, 1.4))
	at_leg(_two, LISTENED + 2, Vector3(1.0, 0.1, 2.0))
	at_leg(_other, LISTENED + 3, Vector3(0.0, 0.1, 1.5))
	await ticks(20)
	tell(_other, {"do": "leg", "leg": LISTENED + 3, "part": 0})
	await ticks(12)
	ok("a stranger buries nobody", not did(_one).has(LISTENED + 3), _steps)
	tell(_one, {"do": "leg", "leg": LISTENED + 3, "part": 0})
	await ticks(14)
	ok("he is buried for both, also for the one at the grave", did(_one).has(LISTENED + 3) and did(_two).has(LISTENED + 3), _steps)
	tell(_one, {"do": "legs", "held": [LISTENED + 5]})
	tell(_two, {"do": "legs", "held": [LISTENED + 5]})
	at_leg(_one, LISTENED + 5, Vector3(0, 0.1, 1.4))
	at_leg(_two, LISTENED + 5, Vector3(0.9, 0.1, 1.6))
	await ticks(20)
	for row: Array in [[_one, 3], [_two, 2], [_one, 0], [_two, 1]]:
		tell(row[0], {"do": "leg", "leg": LISTENED + 5, "part": row[1]})
		await ticks(6)
	await ticks(14)
	ok("both hear the callers", [_one, _two].all(func(guest: Guest) -> bool: return _heard[guest.id][0].any(func(row: Array) -> bool: return row[0] == LISTENED + 5 and row[2] > 65.0)), _heard[_two.id][0])
	await ticks(480)
	ok("and the dead do too, out in the open", not _server.shared.stories.boards[LISTENED + 5]["sent"].is_empty(), _server.shared.stories.boards)
	for guest in all():
		guest.lying.clear()
	_server.shared.stories.boards[LISTENED + 5]["left"] = 1.0
	await ticks(90)
	ok("everybody has an answer", did(_one).has(LISTENED + 5) and did(_two).has(LISTENED + 5) and _one.lying.size() > 3, [_steps, _one.lying.size()])
