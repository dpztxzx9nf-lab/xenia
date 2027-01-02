extends RefCounted
## Which storm-drain entrances this player has found, kept on this computer.

const PATH := "user://xenia_storm_drains.json"

static var path := PATH
## True while the file on disk could not be read and could not be moved aside.
static var unread := false


static func write(found: Array, shown: bool) -> bool:
	if unread:
		push_error("The storm-drain save could not be read. It is kept as it was.")
		return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"found": found, "pins": shown}))
	return true


static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		unread = false
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		unread = false
		return parsed
	# Never write over something that could not be read.
	push_error("The storm-drain save could not be read. It is kept as it was.")
	var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) != OK
	return {}
