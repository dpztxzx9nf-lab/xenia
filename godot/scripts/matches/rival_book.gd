extends RefCounted
## How this player stands against everybody they have ever been in a match with. It is kept by who
## somebody is and not by their name, so it carries on from one evening to the next.

const QuietSave := preload("res://scripts/quiet_save.gd")
const DEFAULT := "user://xenia_rivals.json"
const MOST := 200

static var path := DEFAULT
## True while the file on disk could not be read and could not be moved aside.
var unread := false

var rows: Dictionary[String, Dictionary] = {}  # By uid: {name, won, lost, at}.


func _init() -> void:
	if not FileAccess.file_exists(path):
		return
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if kept is not Dictionary:
		# Never write over something that could not be read.
		push_error("The rival book could not be read. It is kept as it was.")
		var kept_as := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
		unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept_as)) != OK
		return
	for uid: Variant in kept:
		var row: Variant = kept[uid]
		if ClanPass.is_uid(uid) and row is Dictionary and ClanPass.number(row.get("won")) and ClanPass.number(row.get("lost")):
			rows[uid] = {"name": ClanPass.clean_name(row.get("name")), "won": maxi(0, int(row["won"])), "lost": maxi(0, int(row["lost"])), "at": int(row.get("at", 0)) if ClanPass.number(row.get("at")) else 0}


func note(uid: String, title: String, won: bool) -> void:
	if not ClanPass.is_uid(uid):
		return
	var row: Dictionary = rows.get(uid, {"name": "", "won": 0, "lost": 0, "at": 0})
	row["name"] = ClanPass.clean_name(title)
	row["won" if won else "lost"] += 1
	row["at"] = int(Time.get_unix_time_from_system())
	rows[uid] = row
	while rows.size() > MOST:
		var oldest := ""
		for each in rows:
			if oldest == "" or rows[each]["at"] < rows[oldest]["at"]:
				oldest = each
		rows.erase(oldest)
	if unread:
		push_error("The rival book could not be read. It is kept as it was.")
		return
	if not QuietSave.put(path, JSON.stringify(rows)):
		push_warning("Could not save the scores against other players")


func of(uid: String) -> Vector2i:
	var row: Dictionary = rows.get(uid, {})
	return Vector2i(row["won"], row["lost"]) if not row.is_empty() else Vector2i.ZERO


## The same as a sentence: "You lead 4 to 1".
func line(uid: String) -> String:
	var said := words(uid).to_lower()
	return said.left(1).to_upper() + said.substr(1)


## "YOU LEAD 4 TO 1", or "" for somebody new.
func words(uid: String) -> String:
	var score := of(uid)
	if score == Vector2i.ZERO:
		return ""
	if score.x == score.y:
		return "EVEN AT %d EACH" % score.x
	return "%s %d TO %d" % ["YOU LEAD" if score.x > score.y else "THEY LEAD", maxi(score.x, score.y), mini(score.x, score.y)]
