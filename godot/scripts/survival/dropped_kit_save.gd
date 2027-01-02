extends RefCounted
## Dropped-kit records kept on this computer. Unix times keep running while the game is closed.

const QuietSave := preload("res://scripts/quiet_save.gd")
const PATH := "user://xenia_dropped_kits.json"

static var path := PATH
## True while the file on disk could not be read and could not be moved aside.
static var unread := false


static func write(data: Dictionary) -> bool:
	if unread:
		push_error("The dropped-kit save could not be read. It is kept as it was.")
		return false
	return QuietSave.put(path, JSON.stringify(data), false)


static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		unread = false
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		unread = true
		push_error("The dropped-kit save could not be read. It is kept as it was.")
		return {}
	var words := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(words)
	if parsed is Dictionary:
		unread = false
		return parsed
	# Never write over something that could not be read. The file is closed first, or Windows will not rename it.
	push_error("The dropped-kit save could not be read. It is kept as it was.")
	var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) != OK
	return {}
