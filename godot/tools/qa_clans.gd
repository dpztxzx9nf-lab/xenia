extends "res://tools/qa_open_world.gd"
## Clans: create, invite, join, ranks, the tag over a name, the roster, the stash and chat.
## godot --headless --path godot res://tools/qa_clans.tscn -- --no-signin

const Rules := preload("res://scripts/clans/clan_rules.gd")
const Save := preload("res://scripts/clans/clan_save.gd")
const Desk := preload("res://scripts/clans/clan_desk.gd")
const ClanPass := preload("res://scripts/coop/clan_pass.gd")
const ACCOUNT := "qa_clans"
const FILES: Array[String] = ["user://qa_clans.json", "user://qa_clans_pass.json"]

var heard: Dictionary = {}  # peer -> last words


func _ready() -> void:
	Engine.max_fps = 0
	Save.path = FILES[0]
	ClanPass.path = FILES[1]
	_clean_up()
	Save.path = FILES[0]
	ClanPass.path = FILES[1]
	Career.use_qa_account(ACCOUNT)
	_check_rules()
	_check_desk()
	_check_save()
	p = load("res://scenes/play.tscn").instantiate()
	add_child(p)
	await ticks(24)
	await _check_world()
	p.queue_free()
	await ticks(3)
	_clean_up()
	ok("nothing of the check is left on disk", FILES.all(func(path: String) -> bool: return not FileAccess.file_exists(path)))
	print("%s  qa_clans  DONE fails=%d" % ["PASS" if fails == 0 else "FAIL", fails])
	get_tree().quit(mini(fails, 1))


func _clean_up() -> void:
	Save.wipe()
	if FileAccess.file_exists(FILES[1]):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILES[1]))
	Save.path = Save.DEFAULT
	ClanPass.path = ClanPass.DEFAULT
	ClanPass._secret = ""
	ClanPass._from = ""


func _check_rules() -> void:
	ok("a tag is letters in capitals", Rules.tagged("wolf", "Bo") == "[WOLF] Bo")
	ok("a short name is refused", Rules.clean_name("Al") == "")
	ok("a clan name is kept", Rules.clean_name("Night Watch") == "Night Watch")
	ok("only a leader sets ranks", Rules.may_rank("leader") and not Rules.may_rank("officer"))
	ok("an officer may invite", Rules.may_invite("officer") and not Rules.may_invite("member"))
	ok("chat is trimmed", Rules.clean_chat("  hi  ") == "hi")


func _desk() -> Desk:
	heard.clear()
	var desk := Desk.new()
	desk.tell = func(peer: int, words: Dictionary) -> void: heard[peer] = words
	desk.name_of = func(peer: int) -> String: return "Ann" if peer == 1 else "Bo"
	desk.uid_of = func(peer: int) -> String: return ClanPass.uid_of(("a" if peer == 1 else "b").repeat(32))
	return desk


func _uid(letter: String) -> String:
	return ClanPass.uid_of(letter.repeat(32))


func _check_desk() -> void:
	var desk := _desk()
	var ann := _uid("a")
	var bo := _uid("b")
	desk.hear(1, ann, "Ann", {"do": "hello"})
	desk.hear(2, bo, "Bo", {"do": "hello"})
	desk.hear(1, ann, "Ann", {"do": "create", "tag": "wolf", "name": "Night Watch"})
	ok("create makes a clan", desk.clans.has(ann) and desk.clans[ann]["tag"] == "WOLF", desk.clans)
	ok("the leader is on the roster", Rules.member_rank(desk.clans[ann], ann) == "leader")
	desk.hear(1, ann, "Ann", {"do": "invite", "to": 2})
	ok("an invite reaches the second player", desk.invites.has(bo) and desk.invites[bo][0]["tag"] == "WOLF", desk.invites)
	desk.hear(2, bo, "Bo", {"do": "accept", "id": ann})
	ok("join puts them on the roster", desk.of_uid.get(bo) == ann and desk.clans[ann]["members"].has(bo))
	desk.hear(1, ann, "Ann", {"do": "rank", "uid": bo, "rank": "officer"})
	ok("the leader can make an officer", Rules.member_rank(desk.clans[ann], bo) == "officer")
	desk.hear(2, bo, "Bo", {"do": "chat", "text": "On my way"})
	ok("clan chat is kept", desk.chat[ann].size() == 1 and desk.chat[ann][0]["text"] == "On my way")
	desk.hear(1, ann, "Ann", {"do": "put", "hardware": 5, "scrap": 10})
	ok("the stash takes hardware and scrap", desk.clans[ann]["stash_hardware"] == 5 and desk.clans[ann]["stash_scrap"] == 10)
	desk.left(2)
	desk.hear(2, bo, "Bo", {"do": "hello", "clan": desk.clans[ann]})
	ok("a reconnect still finds the clan", desk.of_uid.get(bo) == ann and desk.clans[ann]["members"].has(bo), desk.of_uid)
	var again := _desk()
	again.hear(2, bo, "Bo", {"do": "hello", "clan": desk.clans[ann]})
	ok("a member who returns first still holds the clan", again.of_uid.get(bo) == ann and again.clans.has(ann), again.of_uid)
	again.hear(1, ann, "Ann", {"do": "hello", "clan": desk.clans[ann]})
	ok("the leader finds that same clan", again.of_uid.get(ann) == ann and again.clans[ann]["members"].has(bo), again.clans)
	var lost := _desk()
	var said: Array = []
	lost.tell = func(peer: int, words: Dictionary) -> void:
		heard[peer] = words
		if peer == 2:
			said.append(words)
	lost.hear(2, bo, "Bo", {"do": "hello"})
	ok("a member with no saved clan is not left waiting", lost.of_uid.get(bo, "") == "" and said.any(func(words: Dictionary) -> bool: return words.get("do") == "state" and words.get("waiting") != true), said)
	desk.hear(2, bo, "Bo", {"do": "leave"})
	ok("leave takes them off the roster", not desk.clans[ann]["members"].has(bo))
	desk.hear(1, ann, "Ann", {"do": "leave"})
	ok("the leader leaving ends the clan", not desk.clans.has(ann))


func _check_save() -> void:
	var clan := Rules.clean({"id": _uid("c"), "tag": "HAWK", "name": "Red Hawk", "members": {_uid("c"): {"name": "Cy", "rank": "leader"}}, "stash_hardware": 3, "stash_scrap": 4})
	ok("a clan can be written", Save.write(clan, [], [{"name": "Cy", "text": "Here", "tag": "HAWK"}]))
	var kept := Save.read()
	ok("the save comes back", kept["clan"]["tag"] == "HAWK" and kept["clan"]["stash_hardware"] == 3 and kept["chat"].size() == 1, kept)


func _check_world() -> void:
	var clans: Node = p.get_node_or_null(^"Clans")
	ok("the open world has clans", clans != null)
	if clans == null:
		return
	clans.create("dusk", "Dusk Watch")
	await ticks(4)
	ok("the roster has the new clan", clans.tag() == "DUSK" and clans.clan.get("name") == "Dusk Watch", clans.clan)
	ok("the tag sits over the name", clans.tagged_name(Net.local_id, "You") == "[DUSK] You")
	clans.open_roster()
	await ticks(2)
	ok("the clan roster opens", clans.ui_open())
	clans.say("Hold the gate")
	await ticks(2)
	ok("clan chat is on the roster", clans.chat.size() >= 1 and clans.chat[-1]["text"] == "Hold the gate", clans.chat)
	p.trading.hardware = 20
	p.trading.scrap = 40
	clans.put_stash(5, 10)
	await ticks(2)
	ok("hardware and scrap go into the clan stash", int(clans.clan.get("stash_hardware", 0)) == 5 and int(p.trading.hardware) == 15, [clans.clan, p.trading.hardware])
	clans.take_stash(5, 0)
	await ticks(2)
	ok("hardware comes back out of the stash", int(clans.clan.get("stash_hardware", 0)) == 0 and int(p.trading.hardware) == 20, [clans.clan, p.trading.hardware])
	clans.ui.close()
	var kept := Save.read()
	ok("the clan is still there after a save", kept.get("clan", {}).get("tag") == "DUSK", kept)
