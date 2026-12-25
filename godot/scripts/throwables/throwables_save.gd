extends RefCounted
## The gadgets a player carries, kept per signed-in name, as the Scrap that bought them is.
##
## A run without a screen is a test or a server, never a player, so it neither reads nor writes
## the real file. A test that wants to see something saved names a file of its own.

const Gadgets := preload("res://scripts/throwables/gadgets.gd")
const Owners := preload("res://scripts/world_gen/trading_save.gd")
const PATH := "user://xenia_throwables.json"
const VERSION := 1

static var path := PATH


static func allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


static func owner_key() -> String:
	return Owners.owner_key()


## {"counts": {id: how many}, "selected": id}. Whatever does not make sense is left out.
static func read(owner: String) -> Dictionary:
	var row: Variant = _owners().get(owner)
	var counts := {}
	var selected: String = Gadgets.ORDER[0]
	if row is Dictionary:
		var kept: Variant = row.get("counts")
		for id in Gadgets.ORDER:
			var had: Variant = kept.get(id) if kept is Dictionary else 0
			if (had is float or had is int) and is_finite(had):
				counts[id] = clampi(int(had), 0, Gadgets.most_of(id))
		if row.get("selected") is String and Gadgets.is_one(row["selected"]):
			selected = row["selected"]
	return {"counts": counts, "selected": selected}


static func write(owner: String, counts: Dictionary, selected: String) -> bool:
	if not allowed():
		return false
	var owners := _owners()
	owners[owner] = {"counts": counts, "selected": selected}
	# Written beside the old one first, so a crash half way cannot lose both.
	var draft := path + ".tmp"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"version": VERSION, "owners": owners}, "\t"))
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(draft), ProjectSettings.globalize_path(path)) == OK


static func _owners() -> Dictionary:
	if not allowed() or not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or parser.data is not Dictionary:
		return {}
	var owners: Variant = parser.data.get("owners")
	return owners if owners is Dictionary else {}
