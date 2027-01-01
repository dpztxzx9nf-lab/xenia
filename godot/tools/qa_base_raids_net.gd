extends "res://tools/qa_coop_shared_net.gd"
## Raids and players against each other on a real world server, with three guests on one machine: a
## base that stands while its owner is away and through a restart, breaking in, what is taken, what
## the owner hears when they come back, and who can hurt whom.
## godot --headless --path godot res://tools/qa_base_raids_net.tscn -- --insecure --port=7794

const Book := preload("res://scripts/coop/base_book.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")
const Fights := preload("res://scripts/coop/open_fights.gd")
const BOOK := "user://qa_world_bases.json"
const BAYS := {"0": {"kind": "vault", "tier": 1}, "2": {"kind": "generator", "tier": 1}, "4": {"kind": "turret", "tier": 1}}

var _site := Vector3.ZERO
var _port := 7794


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_port = int(arg.trim_prefix("--port="))
	if FileAccess.file_exists(BOOK):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BOOK))
	_site = Places.stand([&"camp", 160.0, 120.0])
	await _serve()
	for guest: Guest in [_owner, _friend, _stranger]:
		await _join(guest)
	await _players()
	await _raid_at_home()
	await _raid_away()
	await _restart()
	await _back()
	await _ravaged()
	for guest: Guest in [_owner, _friend, _stranger]:
		guest.close()
	print("DONE fails=", fails)
	get_tree().quit(mini(fails, 1))


func _serve() -> void:
	_server = load("res://scripts/dedicated_server.gd").new()
	_server.insecure = true
	_server.auth_mode = "local"
	_server.port = _port
	add_child(_server)
	_server.shared.book.path = BOOK
	_server.shared.book.load_all(int(Time.get_unix_time_from_system()))
	for pack in _server._packs:
		pack["rest"] = 1e9
	await ticks(8)


func _join(guest: Guest) -> void:
	guest.id = 0
	guest.log.clear()
	guest.open(_port)
	for i in 600:
		await ticks(1)
		if guest.id > 0:
			break
	guest.say("ow_base", {"do": "hello", "k": guest.secret})
	await ticks(20)


func _leave(guest: Guest) -> void:
	guest.close()
	guest.id = 0
	for i in 600:
		await ticks(1)
		if not _server._by_id.values().any(func(each: Dictionary) -> bool: return each.get("uid", "") == guest.uid()):
			break


func row(more := {}) -> Dictionary:
	return {"uid": _owner.uid(), "owner": "Ann", "clan": "WOLF", "shared": true, "walls": 1, "gate_locked": true, "at": WorldNet.pack_vec3(_site), "yaw": 0.0, "bays": BAYS,
		"crew": {_friend.uid(): "Bo"}, "stash_hardware": 300, "stash_scrap": 40, "shut_down": true}.merged(more, true)


func book() -> Object:
	return _server.shared.book


func health(guest: Guest) -> float:
	return rec(guest)["health"]


func shoot(who: Guest, at: Guest, amount: float) -> void:
	who.say("ow_fight", {"to": at.id, "d": amount, "z": 0})
	await ticks(8)


## Keeps at it until it breaks or the time is up. Returns the ticks it took.
func batter(who: Guest, whose: int, part: String, most := 2400) -> int:
	for i in most / 6:
		var base: Node3D = _server.shared.walls.standing.get(whose)
		if base == null or base.stage_of(part) == 2:
			return i * 6
		who.say("ow_base", {"do": "strike", "to": whose, "rows": [[part, 50.0, 0]]})
		await ticks(6)
		rec(who)["health"] = 100.0
	return most


func _players() -> void:
	put(_friend, _site + Vector3(60, 0, 0))
	put(_stranger, _site + Vector3(66, 0, 0))
	await shoot(_stranger, _friend, 2.0)
	ok("nobody is hurt who has just arrived", health(_friend) == 100.0)
	_server.shared.raids._clock += Fights.LET_BE + 1.0
	await shoot(_stranger, _friend, 2.0)
	ok("then they are", is_equal_approx(health(_friend), 100.0 - 2.0 * Fights.PER_DAMAGE), health(_friend))
	ok("and hear from where", _friend.log.any(func(data: Dictionary) -> bool: return data["op"] == "hurt" and data.has("at")))
	await shoot(_stranger, _friend, NAN)
	await shoot(_stranger, _friend, -5.0)
	ok("nonsense does nothing", is_equal_approx(health(_friend), 64.0), health(_friend))
	put(_friend, _site + Vector3(900, 0, 0))
	await shoot(_stranger, _friend, 2.0)
	ok("nor does a hit from across the map", is_equal_approx(health(_friend), 64.0), health(_friend))
	put(_friend, _server.zone.to_local(_server.zone.to_global(Places.camp())) + Vector3(2, 0, 0))
	put(_stranger, Places.camp() + Vector3(6, 0, 0))
	await shoot(_stranger, _friend, 1.0)
	ok("there is no safe place, not even the plaza", is_equal_approx(health(_friend), 46.0), health(_friend))
	await shoot(_stranger, _friend, 50.0)
	ok("they go down", rec(_friend)["downed"] == true)
	ok("and everybody hears by whom", _owner.log.any(func(data: Dictionary) -> bool: return data["op"] == "feed" and data.get("kind") == "down" and data.get("by", "") != ""))
	await shoot(_friend, _stranger, 2.0)
	ok("whoever is down hurts nobody", health(_stranger) == 100.0)
	_server._respawn_player(rec(_friend))
	_server.shared.raids._clock += Fights.LET_BE + 1.0


func _raid_at_home() -> void:
	_owner.say("ow_base", {"do": "row", "row": row()})
	await ticks(20)
	ok("the base stands", _server.shared.walls.standing.has(_owner.id))
	put(_owner, _site + Vector3(3, 0, 3))
	put(_friend, _site + Vector3(5, 0, 3))
	await shoot(_owner, _friend, 2.0)
	ok("clan mates cannot hurt each other", health(_friend) == 100.0, health(_friend))
	_friend.say("ow_base", {"do": "strike", "to": _owner.id, "rows": [["w0", 50.0, 0]]})
	await ticks(12)
	ok("nor their base", _owner.heard("ow_base", "bites").is_empty())
	put(_stranger, _site + Vector3(0, 0, 40))
	_stranger.say("ow_base", {"do": "strike", "to": _owner.id, "rows": [["w0", 50.0, 0], ["b9", 5.0, 0], ["w1", "x", 0]]})
	await ticks(12)
	var bites := _owner.heard("ow_base", "bites")
	ok("the owner's game hears what a raider hit", bites.size() == 1 and bites[0]["rows"].size() == 1 and bites[0]["rows"][0][0] == "w0", bites)
	ok("no harder than one raider can", not bites.is_empty() and float(bites[0]["rows"][0][1]) * Catalog.BITE <= Rules.HITS["most"] + 0.1)
	ok("and that they are being raided", _owner.heard("ow_base", "raid").size() == 1)


func _raid_away() -> void:
	await _leave(_owner)
	var number: int = book().number_of(_owner.uid())
	ok("the base stands while its owner is away", number < 0 and _server.shared.walls.standing.has(number), number)
	ok("everybody hears that it does", _stranger.heard("ow_base", "row").any(func(data: Dictionary) -> bool: return int(data["id"]) == number))
	_stranger.log.clear()
	put(_stranger, _site + Vector3(0, 0, 9))
	_stranger.say("ow_base", {"do": "ask", "what": "loot", "n": 1, "to": number})
	await ticks(12)
	ok("a sound vault gives nothing", _stranger.heard("ow_base", "answer").size() == 1 and _stranger.heard("ow_base", "answer")[0]["ok"] == false)
	_stranger.say("ow_base", {"do": "ask", "what": "take", "n": 2, "to": number, "hardware": 50, "scrap": 5})
	await ticks(12)
	ok("nor may a stranger use it", _stranger.heard("ow_base", "answer")[-1]["ok"] == false and int(book().row_of(number)["stash_hardware"]) == 300)
	put(_stranger, _site + Vector3(0, 0, 30))
	var took := await batter(_stranger, number, "w3")
	ok("the gate can be broken down", _server.shared.walls.standing[number].stage_of("w3") == 2, "%.1f s" % (took / 60.0))
	ok("which takes a while", took / 60.0 > 8.0 and took / 60.0 < 20.0)
	put(_stranger, _site + Vector3(0, 0, 9))
	took = await batter(_stranger, number, "b0")
	ok("and so can the vault", _server.shared.walls.standing[number].stage_of("b0") == 2, "%.1f s" % (took / 60.0))
	ok("half of what is in it falls out", book().loose(number) == Vector2i(150, 20), book().loose(number))
	put(_stranger, _site + Vector3(0, 0, 60))
	_stranger.say("ow_base", {"do": "ask", "what": "loot", "n": 3, "to": number})
	await ticks(12)
	ok("nobody takes it from far away", book().loose(number) == Vector2i(150, 20))
	put(_stranger, _site + Vector3(0, 0, 9))
	for n in [4, 5]:
		_stranger.say("ow_base", {"do": "ask", "what": "loot", "n": n, "to": number})
		await ticks(12)
	var answers := _stranger.heard("ow_base", "answer")
	ok("whoever stands there does", answers[-2]["ok"] == true and int(answers[-2]["hardware"]) == 150 and int(answers[-2]["scrap"]) == 20, answers[-2])
	ok("once", answers[-1]["ok"] == false and int(book().row_of(number)["stash_hardware"]) == 150)
	put(_friend, _site + Vector3(3, 0, 3))
	put(_stranger, _site + Vector3(0, 0, 30))
	await batter(_stranger, number, "w1", 90)
	var worn := float(book().row_of(number)["wear"].get("w1", 0))
	for part: String in ["w1", "w3", "b0"]:
		_friend.say("ow_base", {"do": "ask", "what": "brace", "n": 7, "to": number, "part": part})
		await ticks(12)
	answers = _friend.heard("ow_base", "answer").slice(-3)
	ok("a clan mate can shore up a wall that still stands, and nothing else", answers.map(func(each: Dictionary) -> bool: return each["ok"]) == [true, false, false], answers)
	ok("which makes it stronger", worn > 0.0 and float(book().row_of(number)["wear"].get("w1", 0)) < worn, [worn, book().row_of(number)["wear"]])
	_friend.say("ow_base", {"do": "ask", "what": "mend", "n": 6, "to": number, "part": "w3"})
	await ticks(12)
	ok("a clan mate can repair while the owner is away", not book().row_of(number)["wear"].has("w3"))


func _restart() -> void:
	for guest: Guest in [_friend, _stranger]:
		await _leave(guest)
	remove_child(_server)
	_server.free()
	await get_tree().process_frame
	await _serve()
	await ticks(12)
	var number: int = book().number_of(_owner.uid())
	ok("it stands after a restart", number < 0 and _server.shared.walls.standing.has(number))
	ok("just as it was left", int(book().row_of(number).get("stash_hardware", 0)) == 150 and book().row_of(number)["wear"].get("b0", 0) == 100, book().row_of(number))


func _back() -> void:
	await _join(_stranger)
	await _join(_owner)
	var told := _owner.heard("ow_base", "away")
	ok("the owner hears what happened", told.size() == 1 and int(told[0]["hardware"]) == 150 and int(told[0]["scrap"]) == 20, told)
	if told.is_empty():
		return
	_owner.say("ow_base", {"do": "row", "row": row()})
	await ticks(12)
	ok("what their game says before it knows does not count", int(book().rows[_owner.uid()]["row"]["stash_hardware"]) == 150)
	var number: int = book().number_of(_owner.uid())
	var before: Dictionary = book().row_of(number)["wear"].duplicate()
	put(_stranger, _site + Vector3(0, 0, 30))
	_stranger.say("ow_base", {"do": "strike", "to": number, "rows": [["w5", 5.0, 0]]})
	await ticks(8)
	ok("nothing changes while the owner takes over", book().row_of(number)["wear"] == before, book().row_of(number)["wear"])
	_owner.say("ow_base", {"do": "heard", "n": told[0]["n"], "rev": int(told[0]["rev"]) - 1})
	await ticks(6)
	ok("an answer to older news settles nothing, and it is told again", not book().news_for(_owner.uid()).is_empty() and _owner.heard("ow_base", "away").size() == 2)
	_owner.say("ow_base", {"do": "heard", "n": told[0]["n"], "rev": told[0]["rev"]})
	await ticks(6)
	_owner.say("ow_base", {"do": "row", "row": row({"stash_hardware": 150, "stash_scrap": 20, "wear": told[0]["wear"]})})
	await ticks(12)
	ok("then their game has the say again", rec(_owner).has("base") and _server.shared.walls.standing.has(_owner.id) and _server.shared.walls.standing.size() == 1, _server.shared.walls.standing.keys())
	ok("and the others are told that it has", _stranger.heard("ow_base", "gone").size() == 1)
	_owner.say("ow_base", {"do": "hello", "k": _owner.secret})
	await ticks(12)
	ok("nothing is told once it was heard", _owner.heard("ow_base", "away").size() == 2)
	# A full book: somebody who has been gone for long makes way, and everybody hears of it.
	var old := Rules.clean(row({"uid": "0123456789abcdef"}))
	book().rows["0123456789abcdef"] = {"row": old, "seen": 1000, "id": 0, "away": {}}
	var gone: int = book()._leave(book().rows["0123456789abcdef"])
	ok("the longest gone makes way", book()._make_room(int(Time.get_unix_time_from_system())) and not book().rows.has("0123456789abcdef"))
	await ticks(8)
	ok("and everybody hears of it", _stranger.heard("ow_base", "gone").any(func(data: Dictionary) -> bool: return int(data["id"]) == gone))


## Infected at a base that nobody is near.
func _ravaged() -> void:
	_owner.say("ow_base", {"do": "row", "row": row({"shut_down": false, "bays": {"0": {"kind": "vault", "tier": 1}, "2": {"kind": "generator", "tier": 1}}})})
	await ticks(12)
	await _leave(_owner)
	put(_stranger, _site + Vector3(1500, 0, 0))
	var number: int = book().number_of(_owner.uid())
	await ticks(150)
	var attacks: Object = _server.shared.attacks
	var pack: int = attacks._pack_near(_site)
	for i in 4:
		attacks.draw.groups.append({"whose": number, "pack": pack, "cause": 0, "n": 8, "took": 8, "gap": 30.0, "side": 0.4, "lost": 0.0})
		await ticks(260)
	var wear: Dictionary = book().row_of(number)["wear"]
	ok("infected wear down a base that hums while nobody is there", not wear.is_empty(), wear)
	ok("without a body anywhere", attacks.rows.is_empty())
	ok("and take nothing", int(book().row_of(number)["stash_hardware"]) == 300)
