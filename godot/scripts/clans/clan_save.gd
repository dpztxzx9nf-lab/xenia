extends RefCounted
## What this copy of the game keeps of its clan, so a reconnect finds the same tag, roster
## and stash. Checks point `path` at their own file.

const QuietSave := preload("res://scripts/quiet_save.gd")
const Rules := preload("res://scripts/clans/clan_rules.gd")
const ClanPass := preload("res://scripts/coop/clan_pass.gd")
const ClanTag := preload("res://scripts/player_bases/clan_tag.gd")
const DEFAULT := "user://xenia_clan.json"

static var path := DEFAULT


static func wipe() -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func read() -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is not Dictionary:
		return {}
	var invites: Array = []
	if parsed.get("invites") is Array:
		for row: Variant in parsed["invites"]:
			var one := _invite(row)
			if not one.is_empty() and invites.size() < 8:
				invites.append(one)
	return {"clan": Rules.clean(parsed.get("clan")), "invites": invites, "chat": _chat(parsed.get("chat"))}


static func write(clan: Dictionary, invites: Array, chat: Array) -> bool:
	if path == "":
		return true
	return QuietSave.put(path, JSON.stringify({"clan": clan, "invites": invites, "chat": chat}))


static func _invite(raw: Variant) -> Dictionary:
	if raw is not Dictionary:
		return {}
	var clan := Rules.clean(raw.get("clan"))
	if clan.is_empty():
		return {}
	return {"id": clan["id"], "tag": clan["tag"], "name": clan["name"], "from": ClanPass.clean_name(raw.get("from")), "clan": clan}


static func _chat(raw: Variant) -> Array:
	var lines: Array = []
	if raw is Array:
		for row: Variant in raw:
			if row is Dictionary:
				var text := Rules.clean_chat(row.get("text"))
				if text != "":
					lines.append({"name": ClanPass.clean_name(row.get("name")), "text": text, "tag": ClanTag.clean_tag(str(row.get("tag", "")))})
			if lines.size() >= Rules.CHAT_KEEP:
				break
	return lines
