extends RefCounted
## Player compound layout on disk. Checks point `path` at their own file.

const QuietSave := preload("res://scripts/quiet_save.gd")
const DEFAULT := "user://xenia_player_bases.json"

static var path := DEFAULT
## True while the file on disk could not be read and could not be moved aside.
static var unread := false


static func wipe() -> void:
	unread = false
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func read() -> Dictionary:
	unread = false
	if not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) == OK and parser.data is Dictionary:
		return parser.data
	# Never write over something that could not be read.
	push_error("The base save could not be read. It is kept as it was.")
	var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) != OK:
		unread = true
	return {}


static func write(data: Dictionary) -> bool:
	if unread:
		push_error("The base save could not be read. It is kept as it was.")
		return false
	return QuietSave.put(path, JSON.stringify(data))


static func pack_vec(at: Vector3) -> Array:
	return [snappedf(at.x, 0.01), snappedf(at.y, 0.01), snappedf(at.z, 0.01)]


static func unpack_vec(raw: Variant) -> Vector3:
	if raw is Array and (raw as Array).size() >= 3:
		return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
	return Vector3.ZERO


static func pack_color(c: Color) -> Array:
	return [snappedf(c.r, 0.001), snappedf(c.g, 0.001), snappedf(c.b, 0.001)]


static func unpack_color(raw: Variant, fallback: Color) -> Color:
	if raw is Array and (raw as Array).size() >= 3:
		return Color(float(raw[0]), float(raw[1]), float(raw[2]))
	return fallback
