extends Node
## Clans in the shared world: create, invite, join, ranks, the tag over names, the roster,
## the stash at a base, and clan chat. The dedicated server or the keeper of a relay world
## has the say. This game keeps its own clan on disk and says so again after a reconnect.

const Rules := preload("res://scripts/clans/clan_rules.gd")
const Save := preload("res://scripts/clans/clan_save.gd")
const Desk := preload("res://scripts/clans/clan_desk.gd")
const Ui := preload("res://scripts/clans/clan_ui.gd")
const ClanPass := preload("res://scripts/coop/clan_pass.gd")
const ClanTag := preload("res://scripts/player_bases/clan_tag.gd")
const LootHud := preload("res://scripts/world_gen/loot_hud.gd")
const UiKit := preload("res://scripts/hud/ui_kit.gd")
const Kit := preload("res://scripts/map_kit.gd")

const OP := "ow_clan"
const REACH := 2.4
const STASH_AT := Vector3(2.6, 0.0, 2.2)

var world: Node
var zone: Node3D
var player: CharacterBody3D
var ui := Ui.new()
var prompt := LootHud.new()
var desk := Desk.new()

var clan: Dictionary = {}
var invites: Array = []
var chat: Array = []
var stalls: Array = []
var tags: Dictionary = {}  # peer -> tag
var why := ""

var _crate: Node3D
var _hello_wait := 0.0
var _uids: Dictionary = {}  # peer -> uid, as hellos arrive on the relay
var _owed := Vector2i.ZERO  # Hardware and scrap paid into the stash, until the desk answers.
var _clan_miss := 0.0  # Seconds the desk has asked this game to wait for a clan that is not back yet.


static func boot(host: Node, live_zone: Node3D, who: CharacterBody3D) -> Node:
	var made := new()
	made.name = "Clans"
	made.world = host
	made.zone = live_zone
	made.player = who
	return made


func _ready() -> void:
	prompt.name = "ClanPrompt"
	add_child(prompt)
	ui.setup(self)
	add_child(ui)
	desk.tell = _desk_tell
	desk.name_of = _title_of
	desk.uid_of = _uid_of
	_load()
	_hello()
	Net.peer_joined.connect(_on_peer)
	Net.peer_left.connect(_on_peer)


func _exit_tree() -> void:
	ui.close()
	_save()


func uid() -> String:
	return ClanPass.uid()


func my_rank() -> String:
	return Rules.member_rank(clan, uid()) if not clan.is_empty() else ""


func tag() -> String:
	return String(clan.get("tag", ""))


func tagged_name(peer: int, title: String) -> String:
	var mark := String(tags.get(peer, ""))
	if mark == "" and peer == Net.local_id:
		mark = tag()
	return Rules.tagged(mark, title)


func ui_open() -> bool:
	return ui.is_open()


func offered() -> String:
	return "Clan" if ui.is_open() else prompt.offered()


func open_roster() -> void:
	why = ""
	ui.open()


func nearby() -> Array:
	var found: Array = []
	if world == null:
		return found
	var remotes: Dictionary = world.get("remotes") if world.get("remotes") is Dictionary else {}
	for peer: int in remotes:
		if not Net.peers.has(peer):
			continue
		found.append({"peer": peer, "name": _title_of(peer)})
	return found


func create(raw_tag: String, raw_name: String) -> void:
	why = ""
	_ask({"do": "create", "tag": ClanTag.clean_tag(raw_tag), "name": Rules.clean_name(raw_name)})


func invite(peer: int) -> void:
	why = ""
	_ask({"do": "invite", "to": peer, "k_them": ""})


func accept(id: String) -> void:
	why = ""
	_ask({"do": "accept", "id": id})


func decline(id: String) -> void:
	why = ""
	_ask({"do": "decline", "id": id})


func leave() -> void:
	why = ""
	_ask({"do": "leave"})


func kick(who: String) -> void:
	why = ""
	_ask({"do": "kick", "uid": who})


func set_rank(who: String, rank: String) -> void:
	why = ""
	_ask({"do": "rank", "uid": who, "rank": rank})


func say(text: String) -> void:
	why = ""
	_ask({"do": "chat", "text": Rules.clean_chat(text)})


func put_stash(hardware: int, scrap: int) -> void:
	_move_stash(hardware, scrap, true)


func take_stash(hardware: int, scrap: int) -> void:
	_move_stash(hardware, scrap, false)


func open_stall(goods: Dictionary) -> void:
	_ask({"do": "stall", "goods": goods})


func close_stall() -> void:
	_ask({"do": "unstall"})


func buy_stall(seller: String, id: String) -> void:
	_ask({"do": "buy", "uid": seller, "id": id})


func take_over() -> void:
	_hello()


func accept_net(from: int, data: Dictionary) -> void:
	if data.get("do") in Rules.ASKS:
		if _runs():
			_hear_ask(from, data)
		return
	if Net.using_dedicated or _runs() or from == int(world.get("_keeper")) or from == 0:
		_hear_state(data)


func tick(free: bool, key: String, pressed: bool) -> void:
	if ui.is_open():
		prompt.offer("", "")
		return
	_tick_crate(free, key, pressed)


func _process(delta: float) -> void:
	_hello_wait -= delta
	if _clan_miss > 0.0:
		_clan_miss += delta
	if _hello_wait <= 0.0:
		_hello_wait = 8.0
		_hello()
	_place_crate()
	if ui.is_open() and (player.dying or Boot.map_open):
		ui.close()
	if ui.is_open():
		ui.refresh()
	if _owed != Vector2i.ZERO and why != "":
		_refund()


func _runs() -> bool:
	return not Net.is_online() or not Net.using_dedicated and world != null and world.get("is_keeper") == true


func _ask(words: Dictionary) -> void:
	words["k"] = ClanPass.secret()
	if _runs():
		_hear_ask(Net.local_id if Net.is_online() else 1, words)
	elif Net.using_dedicated:
		Net.send({"t": OP, "op": OP}.merged(words))
	elif world:
		Net.send_to(int(world.get("_keeper")), {"t": OP, "op": OP}.merged(words))


func _hello() -> void:
	var words := {"do": "hello", "k": ClanPass.secret()}
	if not clan.is_empty() and clan.get("id") == uid():
		words["clan"] = clan
	elif not clan.is_empty():
		words["clan"] = clan
	_ask(words)


func _hear_ask(from: int, data: Dictionary) -> void:
	var who := uid() if from == Net.local_id or not Net.is_online() else _uid_of(from)
	if who == "" and data.has("k") and not Net.using_dedicated:
		who = ClanPass.uid_of(data.get("k"))
	if who == "":
		return
	_uids[from] = who
	desk.hear(from, who, _title_of(from), data)


func _desk_tell(peer: int, words: Dictionary) -> void:
	if peer == Net.local_id or not Net.is_online() or peer == 1 and not Net.is_online():
		_hear_state(words)
	elif Net.is_online():
		Net.send_to(peer, {"t": OP, "op": OP}.merged(words))


func _hear_state(data: Dictionary) -> void:
	match data.get("do"):
		"state":
			why = String(data.get("why", ""))
			var incoming := Rules.clean(data.get("clan"))
			# A member may arrive before the leader after a restart. Keep the saved clan until the desk can restore it.
			if incoming.is_empty() and not clan.is_empty() and why == "" and data.get("waiting") == true and _clan_miss < 24.0:
				if _clan_miss <= 0.0:
					_clan_miss = 0.01
				_hello_wait = 1.0
				return
			_clan_miss = 0.0
			clan = incoming
			invites = data["invites"] if data.get("invites") is Array else []
			chat = data["chat"] if data.get("chat") is Array else []
			if data.get("stalls") is Array:
				stalls = data["stalls"]
			_save()
			_sync_base()
			if ui.is_open():
				ui.refresh()
			if why != "" and prompt:
				prompt.toast(why, UiKit.BAD)
		"tags":
			_take_tags(data.get("rows"))
		"stalls":
			if data.get("rows") is Array:
				stalls = data["rows"]
		"moved":
			_apply_move(data)
		"bought":
			_got_buy(data)
		"sold":
			_got_sale(data)


func _take_tags(rows: Variant) -> void:
	if rows is not Array:
		return
	tags.clear()
	for row: Variant in rows:
		if row is Array and (row as Array).size() >= 2:
			tags[int(row[0])] = ClanTag.clean_tag(str(row[1]))


func _move_stash(hardware: int, scrap: int, putting: bool) -> void:
	why = ""
	var purse: Node = world.trading if world else null
	if purse == null:
		return
	if putting:
		if int(purse.hardware) < hardware or int(purse.scrap) < scrap:
			why = "You do not carry that"
			return
		if not purse.pay(hardware, scrap):
			why = "You do not carry that"
			return
		_owed = Vector2i(hardware, scrap)
	_ask({"do": "put" if putting else "take", "hardware": hardware, "scrap": scrap})


func _apply_move(data: Dictionary) -> void:
	var purse: Node = world.trading if world else null
	if purse == null:
		return
	var hardware := int(data.get("hardware", 0))
	var scrap := int(data.get("scrap", 0))
	if data.get("put") == true:
		_owed = Vector2i.ZERO
		prompt.toast("Put into the clan stash", UiKit.GOOD)
	else:
		purse.add_hardware(hardware, "clan stash", true)
		purse.add_scrap(scrap, "clan stash", true)
		prompt.toast("Took from the clan stash", UiKit.GOOD)


func _refund() -> void:
	var purse: Node = world.trading if world else null
	if purse:
		purse.add_hardware(_owed.x, "clan stash", true)
		purse.add_scrap(_owed.y, "clan stash", true)
	_owed = Vector2i.ZERO


func _got_buy(_data: Dictionary) -> void:
	pass


func _got_sale(_data: Dictionary) -> void:
	pass


func _sync_base() -> void:
	var bases: Node = world.get("player_bases") if world else null
	if bases == null or clan.is_empty():
		return
	if bases.get("clan_tag") != null and bases.has_method("set_clan") and bases.clan_tag != clan["tag"]:
		bases.set_clan(clan["tag"])
	if bases.get("shared") == false and bases.has_method("toggle_share") and clan.get("id") == uid():
		bases.toggle_share()
	if bases.get("crew") is Dictionary and clan.get("id") == uid():
		var changed := false
		for mate: String in clan["members"]:
			if mate != uid() and not bases.crew.has(mate) and bases.crew.size() < 11:
				bases.crew[mate] = Rules.member_name(clan, mate)
				changed = true
		if changed and bases.has_method("save_state"):
			bases.save_state()


func _place_crate() -> void:
	var bases: Node = world.get("player_bases") if world else null
	var want: bool = bases != null and bases.get("_planted") == true and not clan.is_empty()
	if not want:
		if _crate:
			_crate.queue_free()
			_crate = null
		return
	if _crate == null:
		_crate = _make_crate()
		zone.add_child(_crate)
	var at: Vector3 = bases._at + STASH_AT.rotated(Vector3.UP, bases._yaw) if bases.get("_at") is Vector3 else STASH_AT
	_crate.position = at


func _tick_crate(free: bool, key: String, pressed: bool) -> void:
	if _crate == null or not free:
		prompt.offer("", "")
		return
	var gap := Vector2(_crate.global_position.x - player.global_position.x, _crate.global_position.z - player.global_position.z).length()
	if gap > REACH + 1.2:
		prompt.offer("", "")
		return
	prompt.offer(key, "Open Clan Stash", UiKit.AMBER, "%d hardware  ·  %d scrap" % [int(clan.get("stash_hardware", 0)), int(clan.get("stash_scrap", 0))])
	if pressed:
		prompt.offer("", "")
		open_roster()


func _make_crate() -> Node3D:
	var crate := Node3D.new()
	crate.name = "ClanStash"
	var kit := Kit.new()
	kit.ground_shade = false
	kit.box(Vector3(0, 0.38, 0), Vector3(0.9, 0.76, 0.62), Color("6B4A32"), Basis.IDENTITY, 0.02)
	kit.box(Vector3(0, 0.78, 0), Vector3(0.94, 0.08, 0.66), Color("8A623C"))
	var root := Node3D.new()
	kit.commit(root, null)
	for child in root.get_children():
		root.remove_child(child)
		crate.add_child(child)
	root.free()
	var body := StaticBody3D.new()
	crate.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.94, 0.82, 0.66)
	shape.shape = box
	shape.position = Vector3(0, 0.4, 0)
	body.add_child(shape)
	var tag_label := Label3D.new()
	tag_label.text = "CLAN STASH"
	tag_label.font_size = 42
	tag_label.pixel_size = 0.004
	tag_label.position = Vector3(0, 1.05, 0)
	tag_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	crate.add_child(tag_label)
	return crate


func _load() -> void:
	var kept := Save.read()
	clan = kept.get("clan", {})
	invites = kept.get("invites", [])
	chat = kept.get("chat", [])


func _save() -> void:
	Save.write(clan, invites, chat)


func _title_of(peer: int) -> String:
	if world and world.has_method("_survivor_name") and peer != Net.local_id:
		return world._survivor_name(peer)
	if world and world.has_method("_local_title"):
		return ClanPass.clean_name(world._local_title())
	return ClanPass.clean_name(Account.player_name)


func _uid_of(peer: int) -> String:
	if _uids.has(peer):
		return _uids[peer]
	if world and world.get("player_bases") and world.player_bases.guests.has(peer):
		var row: Dictionary = world.player_bases.guests[peer].row
		if ClanPass.is_uid(row.get("uid")):
			return row["uid"]
	if world and world.get("matches"):
		var found: Variant = world.matches.uid_of(peer) if world.matches.has_method("uid_of") else ""
		if ClanPass.is_uid(found):
			return found
	return ""


func _on_peer() -> void:
	_hello_wait = 0.2
	if _runs():
		for peer: int in desk.peers.values():
			if peer != Net.local_id and not Net.peers.has(peer) and Net.is_online():
				desk.left(peer)
