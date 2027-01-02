extends RefCounted
## Gameplay milestones, the trophy plaques they unlock, and the cosmetic badges and trims
## that sit beside the existing skin gallery.

const PATH := "user://xenia_milestone_cosmetics.json"

const MILESTONES: Array[Dictionary] = [
	{"id": "bunker_breach", "label": "First Bunker Breached", "trim": "breach_badge", "tint": Color("FF6A3D")},
	{"id": "night_siege", "label": "Night Siege Survived", "trim": "siege_trim", "tint": Color("2C84C9")},
	{"id": "zombies_50", "label": "50 Zombies Cleared", "trim": "zombie_badge", "tint": Color("2F9F5B")},
	{"id": "supply_drop", "label": "First Supply Drop Claimed", "trim": "drop_trim", "tint": Color("F2B632")},
	{"id": "coop_raid", "label": "First Co-op Raid Cleared", "trim": "raid_badge", "tint": Color("8A5CC7")},
]

static var path := PATH
static var unlocked: Dictionary = {}  # milestone id -> true
static var worn := ""
static var _loaded := false
## True while the file on disk could not be read and could not be moved aside.
static var unread := false


static func load_saved() -> void:
	if _loaded:
		return
	_loaded = true
	unlocked = {}
	worn = ""
	unread = false
	if not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is not Dictionary:
		# Never write over something that could not be read.
		push_error("The milestone save could not be read. It is kept as it was.")
		var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
		unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) != OK
		return
	var rows: Variant = parsed.get("unlocked", {})
	if rows is Dictionary:
		for id: Variant in rows:
			if rows[id] == true and known(String(id)):
				unlocked[String(id)] = true
	var wear := String(parsed.get("worn", ""))
	if trim_unlocked(wear):
		worn = wear


static func save() -> void:
	if unread:
		push_error("The milestone save could not be read. It is kept as it was.")
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"unlocked": unlocked, "worn": worn}, "\t"))


static func reset_for_qa() -> void:
	_loaded = true
	unlocked = {}
	worn = ""
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func known(id: String) -> bool:
	for row in MILESTONES:
		if row["id"] == id:
			return true
	return false


static func row_of(id: String) -> Dictionary:
	for row in MILESTONES:
		if row["id"] == id:
			return row
	return {}


static func trim_row(trim: String) -> Dictionary:
	for row in MILESTONES:
		if row["trim"] == trim:
			return row
	return {}


static func is_unlocked(id: String) -> bool:
	load_saved()
	return unlocked.get(id) == true


static func trim_unlocked(trim: String) -> bool:
	if trim == "":
		return true
	var row := trim_row(trim)
	return not row.is_empty() and is_unlocked(String(row["id"]))


static func unlock(id: String) -> bool:
	load_saved()
	if not known(id) or is_unlocked(id):
		return false
	unlocked[id] = true
	save()
	return true


static func wear(trim: String) -> bool:
	load_saved()
	if trim != "" and not trim_unlocked(trim):
		return false
	worn = trim
	save()
	return true


static func equipped() -> String:
	load_saved()
	return worn if trim_unlocked(worn) else ""


static func unlocked_count() -> int:
	load_saved()
	var n := 0
	for row in MILESTONES:
		if is_unlocked(String(row["id"])):
			n += 1
	return n


static func tint_of(trim: String) -> Color:
	var row := trim_row(trim)
	return row["tint"] if not row.is_empty() else Color("F2B632")
