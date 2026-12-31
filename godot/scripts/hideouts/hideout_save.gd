extends RefCounted
## Which hideouts are a player's, and how far they got with the others. One entry for each name that
## has signed in on this computer, as in poi_stash_locker.gd: {who: {site id: {"mine": bool, ...}}}.

const QuietSave := preload("res://scripts/quiet_save.gd")

## A check points this somewhere else before the world is made.
static var path := "user://xenia_hideouts.json"


static func _all() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return kept if kept is Dictionary else {}


static func read(who: String) -> Dictionary:
	var mine: Variant = _all().get(who)
	var clean := {}
	if mine is Dictionary:
		for id: Variant in mine:
			if mine[id] is Dictionary:
				clean[String(id)] = mine[id]
	return clean


static func write(who: String, rows: Dictionary) -> void:
	var all := _all()
	all[who] = rows
	if not QuietSave.put(path, JSON.stringify(all, "\t")):
		push_warning("Could not save the hideouts")
