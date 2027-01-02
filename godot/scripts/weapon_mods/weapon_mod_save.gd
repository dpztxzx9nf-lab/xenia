extends RefCounted
## The blueprints a player knows, and what they have built and fitted, kept per signed-in name,
## as the Hardware and Scrap that paid for them are.
##
## A run without a screen is a test or a server, never a player, so it neither reads nor writes
## the real file. A test that wants to see something saved names a file of its own.

const QuietSave := preload("res://scripts/quiet_save.gd")
const Registry := preload("res://scripts/weapon_mods/blueprint_registry.gd")
const Owners := preload("res://scripts/world_gen/wallet_save.gd")
const PATH := "user://xenia_weapon_mods.json"
const VERSION := 1

static var path := PATH
## True while the file on disk could not be read and could not be moved aside.
static var unread := false


static func allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


static func owner_key() -> String:
	return Owners.owner_key()


## {"unlocked": [id], "crafted": {weapon: [id]}, "equipped": {weapon: [id]}}. Whatever does not
## make sense is left out: only what is built can be fitted, and never two in one place.
static func read(owner: String) -> Dictionary:
	var row: Variant = _owners().get(owner)
	var data: Dictionary = row if row is Dictionary else {}
	var unlocked: Array[String] = []
	for id in Registry.ALL:
		if id in _list(data.get("unlocked")):
			unlocked.append(id)
	var crafted := {}
	var equipped := {}
	for kind in Weapons.ORDER:
		var built: Array[String] = []
		var worn: Array[String] = []
		for id in Registry.ALL:
			if not Registry.fits(kind, id) or id not in _of(data.get("crafted"), kind):
				continue
			built.append(id)
			if id in _of(data.get("equipped"), kind) and not worn.any(Registry.clash.bind(id)):
				worn.append(id)
		if not built.is_empty():
			crafted[kind] = built
		if not worn.is_empty():
			equipped[kind] = worn
	return {"unlocked": unlocked, "crafted": crafted, "equipped": equipped}


static func write(owner: String, unlocked: Array, crafted: Dictionary, equipped: Dictionary) -> bool:
	if not allowed():
		return false
	var owners := _owners()
	if unread:
		push_error("The weapon-mod save could not be read. It is kept as it was.")
		return false
	owners[owner] = {"unlocked": unlocked, "crafted": crafted, "equipped": equipped}
	return QuietSave.put(path, JSON.stringify({"version": VERSION, "owners": owners}, "\t"))


static func _list(raw: Variant) -> Array:
	return raw if raw is Array else []


static func _of(raw: Variant, kind: String) -> Array:
	return _list((raw as Dictionary).get(kind)) if raw is Dictionary else []


static func _owners() -> Dictionary:
	if not allowed() or not FileAccess.file_exists(path):
		unread = false
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		unread = true
		push_error("The weapon-mod save could not be read. It is kept as it was.")
		return {}
	var words := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(words) == OK and parser.data is Dictionary:
		unread = false
		var owners: Variant = parser.data.get("owners")
		return owners if owners is Dictionary else {}
	# Never write over something that could not be read. The file is closed first, or Windows will not rename it.
	push_error("The weapon-mod save could not be read. It is kept as it was.")
	var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) != OK
	return {}
