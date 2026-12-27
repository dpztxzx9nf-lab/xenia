extends RefCounted
## Rob Run-style skill tree save. Checks point `path` at their own file.

const QuietSave := preload("res://scripts/quiet_save.gd")
const DEFAULT := "user://xenia_run_skills.json"

static var path := DEFAULT


static func wipe() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func read() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func write(data: Dictionary) -> bool:
	return QuietSave.put(path, JSON.stringify(data))
