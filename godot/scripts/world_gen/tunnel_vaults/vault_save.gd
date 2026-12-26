extends RefCounted
## What a player keeps about where they wake up: their camp and their main clan home. One
## entry for each name that has signed in on this computer, as in poi_stash_locker.gd.

const QuietSave := preload("res://scripts/quiet_save.gd")
const SAVE := "user://tunnel_vaults.json"

## A check points this somewhere else before the world is made.
static var path := SAVE


static func _who() -> String:
	var who := Account.player_name.strip_edges() if Account.signed_in else ""
	return who if who != "" else "local"


static func _all() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return kept if kept is Dictionary else {}


## {camp: [x, y, z] in world metres or nothing, home: the id of a clan base or ""}.
static func read() -> Dictionary:
	var mine: Variant = _all().get(_who())
	return mine if mine is Dictionary else {}


static func write(camp: Vector3, home: String) -> void:
	var all := _all()
	var mine := {"home": home}
	if camp.is_finite():
		mine["camp"] = WorldNet.pack_vec3(camp)
	all[_who()] = mine
	if not QuietSave.put(path, JSON.stringify(all, "\t")):
		push_warning("Could not save the camp")
