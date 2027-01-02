extends RefCounted
## What a player keeps about where they wake up: their camp. One entry
## for each name that has signed in on this computer, as in poi_stash_locker.gd.

const QuietSave := preload("res://scripts/quiet_save.gd")
const SAVE := "user://tunnel_vaults.json"

## A check points this somewhere else before the world is made.
static var path := SAVE
## True while the file on disk could not be read and could not be moved aside.
static var unread := false


static func _who() -> String:
	var who := Account.player_name.strip_edges() if Account.signed_in else ""
	return who if who != "" else "local"


static func _all() -> Dictionary:
	if not FileAccess.file_exists(path):
		unread = false
		return {}
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if kept is Dictionary:
		unread = false
		return kept
	# Never write over something that could not be read.
	push_error("The camp save could not be read. It is kept as it was.")
	var kept_as := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept_as)) != OK
	return {}


## {camp: [x, y, z] in world metres or nothing}.
static func read() -> Dictionary:
	var mine: Variant = _all().get(_who())
	return mine if mine is Dictionary else {}


static func write(camp: Vector3) -> void:
	var all := _all()
	if unread:
		push_error("The camp save could not be read. It is kept as it was.")
		return
	var mine := {}
	if camp.is_finite():
		mine["camp"] = WorldNet.pack_vec3(camp)
	all[_who()] = mine
	if not QuietSave.put(path, JSON.stringify(all, "\t")):
		push_warning("Could not save the camp")
