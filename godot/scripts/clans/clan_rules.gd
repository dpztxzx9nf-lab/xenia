extends RefCounted
## What a clan is, and what may be said about one. The game, the dedicated server and the
## keeper of a relay world all check packets here, so a bad row never becomes a clan.

const ClanPass := preload("res://scripts/coop/clan_pass.gd")
const ClanTag := preload("res://scripts/player_bases/clan_tag.gd")

const MOST := 12
const NAME_SHORT := 3
const NAME_LONG := 16
const CHAT_LONG := 80
const CHAT_KEEP := 40
const STASH_MOST := 100000
const RANKS: Array[String] = ["leader", "officer", "member"]
const RANK_WORDS := {"leader": "Leader", "officer": "Officer", "member": "Member"}
const ASKS: Array[String] = ["hello", "create", "invite", "accept", "decline", "leave", "kick", "rank", "chat", "put", "take", "stall", "unstall", "buy"]


static func clean_name(told: Variant) -> String:
	var kept := ""
	if told is String:
		for letter: String in (told as String).left(NAME_LONG + 4):
			if letter in " _-" or letter.to_lower() != letter.to_upper() or letter.is_valid_int():
				kept += letter
	kept = kept.strip_edges().left(NAME_LONG)
	return kept if kept.length() >= NAME_SHORT else ""


static func clean_rank(told: Variant) -> String:
	return told if told is String and told in RANKS else "member"


static func clean_chat(told: Variant) -> String:
	if told is not String:
		return ""
	var kept := ""
	for letter: String in (told as String).strip_edges().left(CHAT_LONG):
		if letter >= " " and letter != "\u007f":
			kept += letter
	return kept.strip_edges()


static func rank_words(rank: String) -> String:
	return RANK_WORDS.get(clean_rank(rank), "Member")


static func may_invite(rank: String) -> bool:
	return clean_rank(rank) in ["leader", "officer"]


static func may_kick(mine: String, theirs: String) -> bool:
	mine = clean_rank(mine)
	theirs = clean_rank(theirs)
	if theirs == "leader":
		return false
	return mine == "leader" or mine == "officer" and theirs == "member"


static func may_rank(mine: String) -> bool:
	return clean_rank(mine) == "leader"


static func tagged(tag: String, title: String) -> String:
	tag = ClanTag.clean_tag(tag)
	title = ClanPass.clean_name(title)
	return "[%s] %s" % [tag, title] if tag != "" else title


## A clan as it is kept and sent. Empty if it cannot be one.
static func clean(raw: Variant) -> Dictionary:
	if raw is not Dictionary or not ClanPass.is_uid(raw.get("id")):
		return {}
	var tag := ClanTag.clean_tag(raw["tag"]) if raw.get("tag") is String else ""
	var title := clean_name(raw.get("name"))
	if tag == "" or title == "":
		return {}
	var members := {}
	if raw.get("members") is Dictionary:
		for uid: Variant in raw["members"]:
			if not ClanPass.is_uid(uid) or members.size() >= MOST:
				continue
			var row: Variant = raw["members"][uid]
			if row is Dictionary:
				members[uid] = {"name": ClanPass.clean_name(row.get("name")), "rank": clean_rank(row.get("rank"))}
			elif row is String:
				members[uid] = {"name": ClanPass.clean_name(row), "rank": "member"}
	if not members.has(raw["id"]):
		members[raw["id"]] = {"name": ClanPass.clean_name(raw.get("leader", title)), "rank": "leader"}
	else:
		members[raw["id"]]["rank"] = "leader"
	return {
		"id": raw["id"], "tag": tag, "name": title, "members": members,
		"stash_hardware": _whole(raw.get("stash_hardware"), STASH_MOST),
		"stash_scrap": _whole(raw.get("stash_scrap"), STASH_MOST),
	}


static func member_rank(clan: Dictionary, uid: String) -> String:
	var row: Variant = (clan.get("members", {}) as Dictionary).get(uid)
	return clean_rank(row.get("rank") if row is Dictionary else "") if row != null else ""


static func member_name(clan: Dictionary, uid: String) -> String:
	var row: Variant = (clan.get("members", {}) as Dictionary).get(uid)
	return ClanPass.clean_name(row.get("name") if row is Dictionary else row)


static func _whole(told: Variant, most: int) -> int:
	return clampi(int(told), 0, most) if ClanPass.number(told) else 0
