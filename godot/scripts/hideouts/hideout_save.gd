extends RefCounted
## Which hideouts are a player's, and how far they got with the others. One entry for each name that
## has signed in on this computer, as in poi_stash_locker.gd: {who: {site id: {"mine": bool, ...}}}.

const QuietSave := preload("res://scripts/quiet_save.gd")

## A check points this somewhere else before the world is made.
static var path := "user://xenia_hideouts.json"
## True while the file on disk could not be read and could not be moved aside.
static var unread := false


static func _all() -> Dictionary:
	if not FileAccess.file_exists(path):
		unread = false
		return {}
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if kept is Dictionary:
		unread = false
		return kept
	# Never write over something that could not be read.
	push_error("The hideout save could not be read. It is kept as it was.")
	var kept_as := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept_as)) != OK
	return {}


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
	if unread:
		push_error("The hideout save could not be read. It is kept as it was.")
		return
	all[who] = rows
	if not QuietSave.put(path, JSON.stringify(all, "\t")):
		push_warning("Could not save the hideouts")
