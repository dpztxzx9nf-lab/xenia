extends RefCounted
## Dropped-kit records kept on this computer. Unix times keep running while the game is closed.

const QuietSave := preload("res://scripts/quiet_save.gd")
const PATH := "user://xenia_dropped_kits.json"

static var path := PATH


static func write(data: Dictionary) -> bool:
	return QuietSave.put(path, JSON.stringify(data), false)


static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}
