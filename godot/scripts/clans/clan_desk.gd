extends RefCounted
## Who is in which clan, while a world is up. The dedicated server keeps one, and so does
## the keeper of a relay world. Each player's own game keeps the same clan on disk and says
## so again when it joins, so a reconnect finds the roster still there.

const Rules := preload("res://scripts/clans/clan_rules.gd")
const ClanPass := preload("res://scripts/coop/clan_pass.gd")
const ClanTag := preload("res://scripts/player_bases/clan_tag.gd")

var tell: Callable  # (peer, words)
var name_of: Callable  # (peer) -> String
var uid_of: Callable  # (peer) -> String

var clans: Dictionary = {}  # id -> clan
var of_uid: Dictionary = {}  # uid -> clan id
var invites: Dictionary = {}  # uid -> [{id, tag, name, from}]
var chat: Dictionary = {}  # clan id -> [{name, text, tag}]
var stalls: Dictionary = {}  # uid -> {name, tag, goods}
var peers: Dictionary = {}  # uid -> peer
var titles: Dictionary = {}  # uid -> name


func hear(peer: int, uid: String, title: String, data: Dictionary) -> void:
	if not ClanPass.is_uid(uid) or data.get("do") not in Rules.ASKS:
		return
	peers[uid] = peer
	titles[uid] = ClanPass.clean_name(title)
	match String(data["do"]):
		"hello":
			_hello(peer, uid, data)
		"create":
			_create(peer, uid, data)
		"invite":
			_invite(peer, uid, data)
		"accept":
			_accept(peer, uid, data)
		"decline":
			_decline(peer, uid, data)
		"leave":
			_leave(peer, uid)
		"kick":
			_kick(peer, uid, data)
		"rank":
			_rank(peer, uid, data)
		"chat":
			_chat(peer, uid, data)
		"put":
			_stash(peer, uid, data, true)
		"take":
			_stash(peer, uid, data, false)
		"stall":
			_stall(peer, uid, data)
		"unstall":
			stalls.erase(uid)
			_tell_stalls()
			_mine(peer, uid)
		"buy":
			_buy(peer, uid, data)


func left(peer: int) -> void:
	for uid: String in peers.keys():
		if int(peers[uid]) == peer:
			peers.erase(uid)


func tag_of_uid(uid: String) -> String:
	var id := String(of_uid.get(uid, ""))
	return String(clans[id]["tag"]) if clans.has(id) else ""


func pack_tags() -> Array:
	var rows: Array = []
	for uid: String in of_uid:
		if peers.has(uid):
			rows.append([int(peers[uid]), tag_of_uid(uid), titles.get(uid, "Survivor")])
	return rows


func _hello(peer: int, uid: String, data: Dictionary) -> void:
	var kept := Rules.clean(data.get("clan"))
	if kept.is_empty() and clans.has(uid):
		_disband(uid)
	elif not kept.is_empty() and kept["id"] == uid and not clans.has(uid):
		_take(kept)
	elif not kept.is_empty() and of_uid.get(uid, "") == "" and clans.has(kept["id"]) and (clans[kept["id"]]["members"] as Dictionary).has(uid):
		of_uid[uid] = kept["id"]
	elif not kept.is_empty() and kept["id"] != uid and not clans.has(kept["id"]) and (kept["members"] as Dictionary).has(uid):
		# The leader is not back yet. Hold the roster the member still carries until they are.
		_take(kept)
	_mine(peer, uid, "", not kept.is_empty() and _clan_of(uid).is_empty() and not clans.has(kept["id"]))
	_tell_tags()
	_tell_stalls_to(peer)


func _create(peer: int, uid: String, data: Dictionary) -> void:
	if of_uid.has(uid):
		_mine(peer, uid, "You are already in a clan")
		return
	var tag := ClanTag.clean_tag(str(data.get("tag", "")))
	var title := Rules.clean_name(data.get("name"))
	if tag == "" or title == "":
		_mine(peer, uid, "Pick a tag of 2 to 5 letters and a name")
		return
	if _tag_taken(tag):
		_mine(peer, uid, "That tag is already used")
		return
	var clan := {"id": uid, "tag": tag, "name": title, "members": {uid: {"name": titles[uid], "rank": "leader"}}, "stash_hardware": 0, "stash_scrap": 0}
	_take(clan)
	invites.erase(uid)
	_spread(uid)
	_mine(peer, uid)


func _invite(peer: int, uid: String, data: Dictionary) -> void:
	var clan := _clan_of(uid)
	if clan.is_empty() or not Rules.may_invite(Rules.member_rank(clan, uid)):
		_mine(peer, uid, "Only a leader or officer can invite")
		return
	if (clan["members"] as Dictionary).size() >= Rules.MOST:
		_mine(peer, uid, "The clan is full")
		return
	var other := _uid_from(data)
	if other == "" or other == uid:
		_mine(peer, uid, "Nobody to invite")
		return
	if of_uid.has(other):
		_mine(peer, uid, "They are already in a clan")
		return
	var row := {"id": clan["id"], "tag": clan["tag"], "name": clan["name"], "from": titles[uid], "clan": clan}
	var had: Array = invites.get(other, [])
	if not had.any(func(one: Dictionary) -> bool: return one["id"] == clan["id"]):
		had.append(row)
	invites[other] = had
	if peers.has(other):
		_mine(int(peers[other]), other)
	_mine(peer, uid)


func _accept(peer: int, uid: String, data: Dictionary) -> void:
	if of_uid.has(uid):
		_mine(peer, uid, "You are already in a clan")
		return
	var id := str(data.get("id", ""))
	var had: Array = invites.get(uid, [])
	if not clans.has(id) or not had.any(func(one: Dictionary) -> bool: return one["id"] == id):
		_mine(peer, uid, "That invite is gone")
		return
	var clan: Dictionary = clans[id]
	if (clan["members"] as Dictionary).size() >= Rules.MOST:
		_mine(peer, uid, "The clan is full")
		return
	clan["members"][uid] = {"name": titles[uid], "rank": "member"}
	of_uid[uid] = id
	invites.erase(uid)
	_spread(id)
	_mine(peer, uid)


func _decline(peer: int, uid: String, data: Dictionary) -> void:
	var id := str(data.get("id", ""))
	var kept: Array = []
	for one: Dictionary in invites.get(uid, []):
		if one["id"] != id:
			kept.append(one)
	invites[uid] = kept
	_mine(peer, uid)


func _leave(peer: int, uid: String) -> void:
	var clan := _clan_of(uid)
	if clan.is_empty():
		_mine(peer, uid)
		return
	if uid == clan["id"]:
		_disband(clan["id"])
	else:
		(clan["members"] as Dictionary).erase(uid)
		of_uid.erase(uid)
		stalls.erase(uid)
		_spread(clan["id"])
	_mine(peer, uid)
	_tell_tags()
	_tell_stalls()


func _kick(peer: int, uid: String, data: Dictionary) -> void:
	var clan := _clan_of(uid)
	var other := str(data.get("uid", ""))
	if clan.is_empty() or not ClanPass.is_uid(other) or not (clan["members"] as Dictionary).has(other):
		_mine(peer, uid, "Nobody to remove")
		return
	if not Rules.may_kick(Rules.member_rank(clan, uid), Rules.member_rank(clan, other)):
		_mine(peer, uid, "You cannot remove them")
		return
	(clan["members"] as Dictionary).erase(other)
	of_uid.erase(other)
	stalls.erase(other)
	_spread(clan["id"])
	if peers.has(other):
		_mine(int(peers[other]), other)
	_mine(peer, uid)
	_tell_tags()


func _rank(peer: int, uid: String, data: Dictionary) -> void:
	var clan := _clan_of(uid)
	var other := str(data.get("uid", ""))
	var rank := Rules.clean_rank(data.get("rank"))
	if clan.is_empty() or not Rules.may_rank(Rules.member_rank(clan, uid)):
		_mine(peer, uid, "Only the leader can set ranks")
		return
	if other == uid or not (clan["members"] as Dictionary).has(other) or rank == "leader":
		_mine(peer, uid, "That rank cannot be given")
		return
	clan["members"][other]["rank"] = rank
	_spread(clan["id"])
	_mine(peer, uid)


func _chat(peer: int, uid: String, data: Dictionary) -> void:
	var clan := _clan_of(uid)
	var text := Rules.clean_chat(data.get("text"))
	if clan.is_empty() or text == "":
		return
	var lines: Array = chat.get(clan["id"], [])
	lines.append({"name": titles[uid], "text": text, "tag": clan["tag"]})
	if lines.size() > Rules.CHAT_KEEP:
		lines = lines.slice(lines.size() - Rules.CHAT_KEEP)
	chat[clan["id"]] = lines
	_spread(clan["id"])


func _stash(peer: int, uid: String, data: Dictionary, putting: bool) -> void:
	var clan := _clan_of(uid)
	if clan.is_empty():
		_mine(peer, uid, "You are not in a clan")
		return
	var hardware := clampi(int(data["hardware"]) if ClanPass.number(data.get("hardware")) else 0, 0, 200)
	var scrap := clampi(int(data["scrap"]) if ClanPass.number(data.get("scrap")) else 0, 0, 400)
	if hardware + scrap <= 0:
		_mine(peer, uid, "Nothing to move")
		return
	if putting:
		if int(clan["stash_hardware"]) + hardware > Rules.STASH_MOST or int(clan["stash_scrap"]) + scrap > Rules.STASH_MOST:
			_mine(peer, uid, "The stash is full")
			return
		clan["stash_hardware"] = int(clan["stash_hardware"]) + hardware
		clan["stash_scrap"] = int(clan["stash_scrap"]) + scrap
	else:
		if int(clan["stash_hardware"]) < hardware or int(clan["stash_scrap"]) < scrap:
			_mine(peer, uid, "The stash does not have that")
			return
		clan["stash_hardware"] = int(clan["stash_hardware"]) - hardware
		clan["stash_scrap"] = int(clan["stash_scrap"]) - scrap
	_spread(clan["id"])
	_reply(peer, {"do": "moved", "put": putting, "hardware": hardware, "scrap": scrap})


func _stall(peer: int, uid: String, data: Dictionary) -> void:
	var goods := {}
	if data.get("goods") is Dictionary:
		for id: Variant in data["goods"]:
			if id is String and ClanPass.number(data["goods"][id]) and goods.size() < 8:
				var n := clampi(int(data["goods"][id]), 0, 40)
				if n > 0:
					goods[id] = n
	if goods.is_empty():
		_mine(peer, uid, "Put something on the stall")
		return
	stalls[uid] = {"name": titles[uid], "tag": tag_of_uid(uid), "goods": goods, "peer": peer}
	_tell_stalls()
	_mine(peer, uid)


func _buy(peer: int, uid: String, data: Dictionary) -> void:
	var seller := str(data.get("uid", ""))
	var id := str(data.get("id", ""))
	if not stalls.has(seller) or seller == uid:
		_mine(peer, uid, "That stall is gone")
		return
	var goods: Dictionary = stalls[seller]["goods"]
	if int(goods.get(id, 0)) <= 0:
		_mine(peer, uid, "They no longer have that")
		return
	goods[id] = int(goods[id]) - 1
	if int(goods[id]) <= 0:
		goods.erase(id)
	if goods.is_empty():
		stalls.erase(seller)
	_tell_stalls()
	_reply(peer, {"do": "bought", "id": id, "from": seller})
	if peers.has(seller):
		_reply(int(peers[seller]), {"do": "sold", "id": id, "to": uid})


func _hello_row(uid: String) -> Dictionary:
	var clan := _clan_of(uid)
	return {
		"do": "state", "clan": clan, "invites": invites.get(uid, []),
		"chat": chat.get(clan.get("id", ""), []) if not clan.is_empty() else [],
		"rank": Rules.member_rank(clan, uid) if not clan.is_empty() else "",
		"stalls": _stall_rows(),
	}


func _mine(peer: int, uid: String, why := "", waiting := false) -> void:
	var words := _hello_row(uid)
	if why != "":
		words["why"] = why
	if waiting:
		words["waiting"] = true
	_reply(peer, words)


func _spread(id: String) -> void:
	if not clans.has(id):
		return
	for uid: String in clans[id]["members"]:
		if peers.has(uid):
			_mine(int(peers[uid]), uid)
	_tell_tags()


func _disband(id: String) -> void:
	if not clans.has(id):
		return
	var members: Array = (clans[id]["members"] as Dictionary).keys()
	for uid: String in members:
		of_uid.erase(uid)
		stalls.erase(uid)
		if peers.has(uid):
			_mine(int(peers[uid]), uid)
	clans.erase(id)
	chat.erase(id)


func _take(clan: Dictionary) -> void:
	clans[clan["id"]] = clan
	for uid: String in clan["members"]:
		of_uid[uid] = clan["id"]


func _clan_of(uid: String) -> Dictionary:
	var id := String(of_uid.get(uid, ""))
	return clans[id] if clans.has(id) else {}


func _tag_taken(tag: String) -> bool:
	return clans.values().any(func(clan: Dictionary) -> bool: return clan["tag"] == tag)


func _uid_from(data: Dictionary) -> String:
	if ClanPass.is_uid(data.get("uid")):
		return data["uid"]
	var peer := int(data["to"]) if ClanPass.number(data.get("to")) else 0
	if uid_of.is_valid():
		var found: Variant = uid_of.call(peer)
		if ClanPass.is_uid(found):
			return found
	for uid: String in peers:
		if int(peers[uid]) == peer:
			return uid
	return ClanPass.uid_of(data.get("k_them"))


func _stall_rows() -> Array:
	var rows: Array = []
	for uid: String in stalls:
		var row: Dictionary = stalls[uid]
		rows.append({"uid": uid, "name": row["name"], "tag": row["tag"], "goods": row["goods"], "peer": row.get("peer", 0)})
	return rows


func _tell_tags() -> void:
	if not tell.is_valid():
		return
	var words := {"do": "tags", "rows": pack_tags()}
	for uid: String in peers:
		tell.call(int(peers[uid]), words)


func _tell_stalls() -> void:
	for uid: String in peers:
		_tell_stalls_to(int(peers[uid]))


func _tell_stalls_to(peer: int) -> void:
	_reply(peer, {"do": "stalls", "rows": _stall_rows()})


func _reply(peer: int, words: Dictionary) -> void:
	if tell.is_valid():
		tell.call(peer, words)
