extends RefCounted
## Which storm-drain entrances this player has found, kept on this computer.

const PATH := "user://xenia_storm_drains.json"

static var path := PATH


static func write(found: Array, shown: bool) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"found": found, "pins": shown}))
	return true


static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
