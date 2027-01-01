extends RefCounted
## Every base in the world, also those whose owners are away. The dedicated server keeps it, on its
## own disk, so a base stands where it was built whoever is playing and through a restart.
##
## While its owner is in the world, their game has the say and this only listens. While they are
## away the server has it: what is broken and what is taken is written down here, and told to the
## owner's game when they come back, once. That game has the base on its own disk as well, so
## nothing is lost if this book ever is.
##
## A base goes by the ClanPass uid of its owner. In the world it goes by a number, like its owner
## while they are here: theirs, and one below zero while they are away.

const QuietSave := preload("res://scripts/quiet_save.gd")
const Rules := preload("res://scripts/player_bases/shared_base_rules.gd")
const NewGround := preload("res://scripts/player_bases/new_ground.gd")
const Catalog := preload("res://scripts/player_bases/player_base_catalog.gd")

const DEFAULT := "user://xenia_world_bases.json"
const MOST := 400
const KEPT_FOR := 45 * 86400  # Seconds that nobody came back to it.
const SAVE_EVERY := 5.0
const MOST_NEWS := 12

var path := DEFAULT  # "" keeps nothing on disk.
## uid -> {row, seen, id, away: {}}. `away` is what happened since the owner's game was last told:
## {n, rev, hardware, scrap, news: [[what, who, when, how often]]}, or empty. `rev` goes up with every
## change, so that an owner's game can only have heard of what it was really sent.
var rows: Dictionary[String, Dictionary] = {}

## Called with the number of a base that had to make way for another.
var on_evicted := Callable()

var _next := -1
var _ids: Dictionary[int, String] = {}  # Of those whose owners are away.
var _changed := false
var _wait := SAVE_EVERY


func load_all(now: int) -> void:
	rows.clear()
	_ids.clear()
	if path == "" or not FileAccess.file_exists(path):
		return
	var kept: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if kept is not Dictionary or kept.get("bases") is not Array:
		# Never write over something that could not be read.
		push_error("The book of bases could not be read. It is kept as it was.")
		DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path("%s.bad-%d" % [path, now]))
		return
	var ground := int(kept["ground"]) if ClanPass.number(kept.get("ground")) else 0
	for each: Variant in kept["bases"]:
		if each is not Dictionary:
			continue
		var row := Rules.clean(each.get("row"))
		var seen := int(each["seen"]) if ClanPass.number(each.get("seen")) else now
		if row.is_empty() or now - seen > KEPT_FOR or rows.size() >= MOST:
			continue
		if ground < NewGround.NOW:
			# The same answer that the owner's own game comes to.
			row["at"] = WorldNet.pack_vec3(NewGround.fit(WorldNet.vec3(row["at"]), row["yaw"], ground)["at"])
			_changed = true
		var entry := {"row": row, "seen": seen, "id": 0, "away": _clean_away(each.get("away"))}
		rows[row["uid"]] = entry
		_leave(entry)


func tick(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = SAVE_EVERY
		save()


func save() -> void:
	if not _changed or path == "":
		return
	var told: Array = []
	for entry: Dictionary in rows.values():
		told.append({"row": entry["row"], "seen": entry["seen"], "away": entry["away"]})
	_changed = not QuietSave.put(path, JSON.stringify({"v": 1, "ground": NewGround.NOW, "bases": told}))


## Its owner is here, and this is what their game says of it. False if there is no room for it.
func hear(row: Dictionary, id: int, now: int) -> bool:
	var uid: String = row["uid"]
	if not rows.has(uid):
		if rows.size() >= MOST and not _make_room(now):
			return false
		rows[uid] = {"row": row, "seen": now, "id": id, "away": {}}
	var entry := rows[uid]
	entry.erase("held")
	_ids.erase(entry["id"])
	entry["id"] = id
	entry["seen"] = now
	entry["row"] = row
	_changed = true
	return true


## Its owner has taken it down.
func drop(uid: String) -> void:
	if rows.has(uid):
		_ids.erase(rows[uid]["id"])
		rows.erase(uid)
		_changed = true


## Its owner has left the world. Returns the number it goes by from now on, or 0 if they have none.
func leave(uid: String, now: int) -> int:
	if not rows.has(uid):
		return 0
	rows[uid]["seen"] = now
	rows[uid].erase("held")
	_changed = true
	return _leave(rows[uid])


func _leave(entry: Dictionary) -> int:
	entry["id"] = _next
	_ids[_next] = entry["row"]["uid"]
	_next -= 1
	return entry["id"]


## Those whose owners are away: number -> row.
func absent() -> Dictionary[int, Dictionary]:
	var found: Dictionary[int, Dictionary] = {}
	for id: int in _ids:
		found[id] = rows[_ids[id]]["row"]
	return found


func row_of(id: int) -> Dictionary:
	return rows[_ids[id]]["row"] if _ids.has(id) else {}


func number_of(uid: String) -> int:
	return rows[uid]["id"] if rows.has(uid) else 0


## Its owner is taking over. Until their game has, or the time is up, nothing here changes, or what
## changed in between would be lost to both.
func hold(uid: String, seconds: float) -> void:
	if rows.has(uid):
		rows[uid]["held"] = Time.get_ticks_msec() + int(seconds * 1000.0)


# What happens while nobody of its own is there

## Something was hit. `worn` is in percent. True if it broke just now.
func wear(id: int, part: String, worn: float, by: String, now: int) -> bool:
	var entry := _entry(id)
	if entry.is_empty() or worn <= 0.0:
		return false
	var row: Dictionary = entry["row"].duplicate(true)
	var had := float(entry.get("fine", {}).get(part, row["wear"].get(part, 0)))
	if had >= 100.0:
		return false
	var sum := minf(had + worn, 100.0)
	entry.get_or_add("fine", {})[part] = sum
	row["wear"][part] = clampi(roundi(sum), 1, 99) if sum < 100.0 else 100
	entry["row"] = row
	var broke := sum >= 100.0
	var away := _away(entry)
	if broke:
		_note(away, "broke", by, now)
		if part.begins_with("b") and row["bays"].get(part.substr(1), {}).get("kind") == "vault":
			row["loose"] = [floori(row["stash_hardware"] * Rules.SPILLS), floori(row["stash_scrap"] * Rules.SPILLS)]
	_changed = true
	return broke


## What lies in front of the broken vault for whoever takes it: hardware and scrap.
func loose(id: int) -> Vector2i:
	var lies: Array = row_of(id).get("loose", [0, 0])
	return Vector2i(lies[0], lies[1])


func take(id: int, by: String, now: int) -> Vector2i:
	var got := loose(id)
	if got == Vector2i.ZERO:
		return got
	var entry := _entry(id)
	if entry.is_empty():
		return Vector2i.ZERO
	var away := _away(entry)
	var row: Dictionary = entry["row"].duplicate(true)
	row["stash_hardware"] -= got.x
	row["stash_scrap"] -= got.y
	row["loose"] = [0, 0]
	entry["row"] = row
	away["hardware"] += got.x
	away["scrap"] += got.y
	_note(away, "took", by, now)
	_changed = true
	return got


## Somebody of the clan repaired it: one part, or all of it. False if there was nothing to do.
func mend(id: int, part: String, by: String, now: int) -> bool:
	var entry := _entry(id)
	if entry.is_empty() or entry["row"]["wear"].is_empty() or part != "" and not entry["row"]["wear"].has(part):
		return false
	var row: Dictionary = entry["row"].duplicate(true)
	if part == "":
		row["wear"] = {}
		entry.erase("fine")
	else:
		row["wear"].erase(part)
		entry.get("fine", {}).erase(part)
	if not row["wear"].keys().any(func(each: String) -> bool: return each.begins_with("b") and row["wear"][each] >= 100 and row["bays"].get(each.substr(1), {}).get("kind") == "vault"):
		row["loose"] = [0, 0]
	entry["row"] = row
	_note(_away(entry), "mended", by, now)
	_changed = true
	return true


## Somebody of the clan shored up a section that still stands.
func brace(id: int, part: String) -> bool:
	var entry := _entry(id)
	if entry.is_empty() or not part.begins_with("w"):
		return false
	var row: Dictionary = entry["row"].duplicate(true)
	var had := float(entry.get("fine", {}).get(part, row["wear"].get(part, 0)))
	if had <= 0.0 or had >= 100.0:
		return false
	var left := had - Catalog.BRACES
	if left > 0.0:
		entry.get_or_add("fine", {})[part] = left
		row["wear"][part] = clampi(roundi(left), 1, 99)
	else:
		entry.get("fine", {}).erase(part)
		row["wear"].erase(part)
	entry["row"] = row
	_away(entry)
	_changed = true
	return true


func lock_gate(id: int, locked: bool) -> void:
	var entry := _entry(id)
	if not entry.is_empty():
		entry["row"] = (entry["row"] as Dictionary).merged({"gate_locked": locked}, true)
		_away(entry)
		_changed = true


## What its owner's game has to hear, or {}.
func news_for(uid: String) -> Dictionary:
	if not rows.has(uid) or rows[uid]["away"].is_empty():
		return {}
	var away: Dictionary = rows[uid]["away"]
	return {"n": away["n"], "rev": away["rev"], "hardware": away["hardware"], "scrap": away["scrap"], "news": away["news"], "wear": rows[uid]["row"]["wear"], "loose": rows[uid]["row"]["loose"], "gate": rows[uid]["row"]["gate_locked"]}


## Their game has written it down, as it was at that point.
func told(uid: String, n: int, rev: int) -> void:
	if rows.has(uid) and rows[uid]["away"].get("n") == n and rows[uid]["away"]["rev"] == rev:
		rows[uid]["away"] = {}
		rows[uid].erase("fine")
		_changed = true


## The base to change something of, or {} if that cannot be now.
func _entry(id: int) -> Dictionary:
	var entry: Dictionary = rows.get(_ids.get(id, ""), {})
	return {} if Time.get_ticks_msec() < int(entry.get("held", 0)) else entry


## A number of its own for every absence, so that a loss is never counted twice. Asked for once by
## every change.
func _away(entry: Dictionary) -> Dictionary:
	if entry["away"].is_empty():
		entry["away"] = {"n": randi_range(1, 0x7FFFFFFF), "rev": 0, "hardware": 0, "scrap": 0, "news": []}
	entry["away"]["rev"] += 1
	return entry["away"]


func _note(away: Dictionary, what: String, by: String, now: int) -> void:
	var news: Array = away["news"]
	# One line for each who did it, however much they broke.
	for line: Array in news:
		if line[0] == what and line[1] == by:
			line[2] = now
			line[3] += 1
			return
	if news.size() < MOST_NEWS:
		news.append([what, by, now, 1])


## The one that was left alone the longest makes way, if its owner has been gone for a week.
func _make_room(now: int) -> bool:
	var oldest := ""
	for uid: String in _ids.values():
		if oldest == "" or rows[uid]["seen"] < rows[oldest]["seen"]:
			oldest = uid
	if oldest == "" or now - int(rows[oldest]["seen"]) < 7 * 86400:
		return false
	var number: int = rows[oldest]["id"]
	drop(oldest)
	if on_evicted.is_valid():
		on_evicted.call(number)
	return true


static func _clean_away(told: Variant) -> Dictionary:
	if told is not Dictionary or not ClanPass.number(told.get("n")):
		return {}
	var news: Array = []
	if told.get("news") is Array:
		for line: Variant in (told["news"] as Array).slice(0, MOST_NEWS):
			if line is Array and (line as Array).size() == 4 and line[0] is String and line[1] is String and ClanPass.number(line[2]) and ClanPass.number(line[3]):
				news.append([line[0], line[1], int(line[2]), int(line[3])])
	return {
		"n": int(told["n"]), "news": news, "rev": maxi(1, int(told["rev"])) if ClanPass.number(told.get("rev")) else 1,
		# Written down while there was cash, and not heard by the owner yet.
		"hardware": maxi(0, int(told["hardware"])) if ClanPass.number(told.get("hardware")) else Rules.cash_lost(told.get("cash")),
		"scrap": maxi(0, int(told["scrap"])) if ClanPass.number(told.get("scrap")) else 0,
	}
