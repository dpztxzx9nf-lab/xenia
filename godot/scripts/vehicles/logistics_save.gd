extends RefCounted
## What the open world remembers of the vehicles between sessions: the fuel, the engine and the
## trunk of each, and the player's own field pack. Like the stash lockers, it is kept on this
## computer and by the signed-in name.
##
## A run without a screen is a test or a server, never a player, so it neither reads nor writes
## the real file. A test that wants to see something saved names a file of its own.

const QuietSave := preload("res://scripts/quiet_save.gd")
const PATH := "user://xenia_vehicle_logistics.json"
const VERSION := 1

static var path := PATH
## True while the file on disk could not be read and could not be moved aside.
static var unread := false


static func allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


static func owner_key(name := "") -> String:
	if name == "" and Account.signed_in:
		name = Account.player_name
	name = name.strip_edges()
	return name if name != "" else "local"


## {"vehicles": {id: {"fuel", "health", "trunk"}}, "pack": rows}, or {} when there is nothing good.
static func read(owner: String) -> Dictionary:
	var mine: Variant = _owners(_all()).get(owner)
	return mine if mine is Dictionary else {}


static func write(owner: String, data: Dictionary) -> bool:
	if not allowed():
		return false
	var all := _all()
	if unread:
		push_error("The vehicle save could not be read. It is kept as it was.")
		return false
	all["version"] = VERSION
	var owners := _owners(all)
	owners[owner] = data
	all["owners"] = owners
	return QuietSave.put(path, JSON.stringify(all, "\t"))


static func _owners(all: Dictionary) -> Dictionary:
	var owners: Variant = all.get("owners")
	return owners if owners is Dictionary else {}


static func _all() -> Dictionary:
	if not allowed() or not FileAccess.file_exists(path):
		unread = false
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		unread = true
		push_error("The vehicle save could not be read. It is kept as it was.")
		return {}
	var words := file.get_as_text()
	file.close()
	var parser := JSON.new()
	if parser.parse(words) == OK and parser.data is Dictionary:
		unread = false
		return parser.data
	# Never write over something that could not be read. The file is closed first, or Windows will not rename it.
	push_error("The vehicle save could not be read. It is kept as it was.")
	var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) != OK
	return {}


## A percentage out of a save, or what it is now.
static func percent(value: Variant, now: float, least := 0.0) -> float:
	return clampf(float(value), least, 140.0) if (value is float or value is int) and is_finite(value) else now
