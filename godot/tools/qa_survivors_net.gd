extends "res://tools/qa_coop_shared_net.gd"
## Survivors on a real world server: everybody hears who is trapped, only somebody who stands there
## gets them out, a friend sees who walks along, and the server's infected go for them too.
## godot --headless --path godot res://tools/qa_survivors_net.tscn -- --insecure --port=7813

const Spots := preload("res://scripts/survivors/hiding_spots.gd")
const PERSON := 4711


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
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.open(_server.port)
		for i in 240:
			await ticks(1)
			if guest.id > 0:
				break
	ok("all three are welcomed", _owner.id > 0 and _friend.id > 0 and _stranger.id > 0)
	var rules: RefCounted = _server.shared.rescues
	rules.forget()
	var number: int = rules.put(PERSON, 0)
	rules._fresh = false
	rules.wait = 1e9
	var row: Array = Spots.ROWS[0]
	put(_owner, row[3] + Vector3(16, 0.4, 4))
	put(_friend, row[3] + Vector3(24, 0.4, 6))
	put(_stranger, Places.stand([&"camp", 900.0, 30.0]))
	await ticks(200)
	var news: Array = heard(_friend, "ow_folk")
	ok("everybody is told who is trapped", not news.is_empty() and int(news[-1]["rows"][0][0]) == number, news.slice(-1))
	ok("with infected at the door", rules.rows[number]["out"].size() >= 3, rules.rows[number])
	_owner.say("ow_folk", {"do": "free", "id": number})
	_owner.say("ow_folk", {"do": "free", "id": "x"})
	_owner.say("ow_folk", {"do": 5})
	await ticks(14)
	ok("nobody gets them out from the street", rules.rows.has(number))

	# Somebody walks behind the owner, and the infected are nearer to them than to anybody else.
	var out: Vector3 = row[3]
	var words := func(at: Vector3, how: int) -> void: _owner.say("ow_walk", {"d": [[PERSON, at.x, at.y, at.z, 0.5, 2.0, how, 3], ["wyrm", 0, 0, 0, 0, 0, 0, 0]]})
	words.call(out + Vector3(5, 0, 1), 0)
	await ticks(14)
	var seen := heard(_friend, "ow_walk")
	ok("a friend sees who walks along", seen.size() == 1 and int(seen[0]["id"]) == _owner.id and seen[0]["d"].size() == 1 and int(seen[0]["d"][0][0]) == PERSON, seen)
	ok("somebody far away does not", heard(_stranger, "ow_walk").is_empty())
	var bites: Array = []
	for i in 40:
		words.call(out + Vector3(5, 0, 1), 0)
		await ticks(20)
		bites = _owner.heard("ow_folk", "bit")
		if not bites.is_empty():
			break
	ok("the server's infected bite them, and their guide is told", not bites.is_empty() and int(bites[0]["who"]) == PERSON and float(bites[0]["d"]) > 0.0, bites.slice(0, 1))
	ok("nobody else is", _friend.heard("ow_folk", "bit").is_empty())
	words.call(out + Vector3(5, 0, 1), 2)
	await ticks(30)
	var many := _owner.heard("ow_folk", "bit").size()
	for i in 6:
		words.call(out + Vector3(5, 0, 1), 2)
		await ticks(20)
	ok("one who lies on the ground is let be", _owner.heard("ow_folk", "bit").size() == many)

	put(_owner, row[1] + Vector3(0.6, 0.2, -1.4))
	await ticks(20)
	_owner.say("ow_folk", {"do": "free", "id": number})
	await ticks(20)
	news = heard(_friend, "ow_folk")
	var freed := news.filter(func(data: Dictionary) -> bool: return not data["freed"].is_empty())
	ok("whoever stands beside them gets them out", not rules.rows.has(number) and freed.size() == 1 and int(freed[0]["freed"][0][0]) == number and int(freed[0]["freed"][0][1]) == _owner.id, freed)
	_friend.say("ow_folk", {"do": "free", "id": number})
	await ticks(14)
	ok("and only once", heard(_friend, "ow_folk").filter(func(data: Dictionary) -> bool: return not data["freed"].is_empty()).size() == 1)

	# Somebody a mission is about: there for as long as somebody is after them.
	var leg: int = _server.shared.stories.Plan.REYES
	var doctor: int = _server.shared.stories.REYES
	put(_owner, Spots.ROWS[Spots.CHURCH][1] + Vector3(0.6, 0.2, -1.2))
	await ticks(40)
	ok("the doctor is not there without the mission", not rules.rows.has(doctor))
	_owner.say("ow_story", {"do": "legs", "held": [leg]})
	await ticks(60)
	ok("with it she is", rules.rows.has(doctor), rules.rows.keys())
	_owner.say("ow_folk", {"do": "free", "id": doctor})
	await ticks(90)
	var ends := heard(_owner, "ow_story").filter(func(data: Dictionary) -> bool: return not data["did"].is_empty())
	ok("getting her out ends the mission", ends.size() == 1 and int(ends[0]["did"][0][0]) == leg and ends[0]["did"][0][1].map(func(id: Variant) -> int: return int(id)) == [_owner.id] and not rules.rows.has(doctor), ends)
	_owner.close()
	await ticks(60)
	ok("nothing is left of a guide who goes", _server.zone.get_children().filter(func(node: Node) -> bool: return node is StandInType).is_empty())
	for guest: Guest in [_friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


const StandInType := preload("res://scripts/survivors/walk_net.gd").StandIn


func heard(guest: Guest, op: String) -> Array:
	return guest.log.filter(func(data: Dictionary) -> bool: return data["op"] == op)
