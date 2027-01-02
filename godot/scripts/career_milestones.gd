extends Node

## Account career: zombie kills, weapon mastery, travel, loot, night time and public events.
## Saved per signed-in username, or as a local profile when nobody is signed in.

signal changed
signal unlocked(kind: String, id: String, label: String)

const Overlay := preload("res://scripts/career_overlay.gd")
const LOCAL_ACCOUNT := "local"
const SAVE_WAIT := 1.2
const TRAVEL_CAP := 28.0

const TIERS: Array[Dictionary] = [
	{"kills": 15, "id": "bronze", "label": "Bronze"},
	{"kills": 25, "id": "ember_pulse", "label": "Ember Pulse"},
	{"kills": 40, "id": "tactical_black", "label": "Matte Tactical Black"},
	{"kills": 60, "id": "cobalt_arc", "label": "Cobalt Arc"},
	{"kills": 80, "id": "titanium", "label": "Brushed Titanium"},
	{"kills": 100, "id": "verdant_volt", "label": "Verdant Volt"},
	{"kills": 150, "id": "desert_gold", "label": "Desert Gold"},
]
const MASTERY_FINISHES: Array[String] = ["bronze", "ember_pulse", "tactical_black", "cobalt_arc", "titanium", "verdant_volt", "desert_gold"]
const TITLES: Array[Dictionary] = [
	{"id": "scavenger", "label": "Scavenger", "need": "loot", "count": 12},
	{"id": "sharpshooter", "label": "Sharpshooter", "need": "headshots", "count": 25},
	{"id": "night_stalker", "label": "Night Stalker", "need": "night", "count": 600},
	{"id": "outpost_engineer", "label": "Outpost Engineer", "need": "events", "count": 5},
	{"id": "dawn_warden", "label": "Dawn Warden", "need": "dawns", "count": 3},
	{"id": "road_warrior", "label": "Road Warrior", "need": "driven", "count": 4000},
	{"id": "legend", "label": "Legend", "need": "legend", "count": 1},
]

## In the motion gym: what is done there counts for nothing.
var practice := false
var account := LOCAL_ACCOUNT
var zombie_kills := 0
var headshot_kills := 0
var loot_crates := 0
var wrecks_looted := 0
var night_seconds := 0.0
var events_completed := 0
var extract_xp := 0
var dawns_held := 0
var locks_picked := 0  # A harder one counts as its grade.
var dawn_xp := 0
var bounty_xp := 0  # From the old bounty board. Kept in the save, though nothing adds to it now.
var foot_m := 0.0
var driven_m := 0.0
var flown_m := 0.0
var equipped_title := ""
var weapons: Dictionary = {}  # id -> {kills, headshots, finish}
var titles: Array[String] = []

var travel_mode := ""  # "", "drive"
var _overlay: CanvasLayer
var _save_left := -1.0
var _travel_at := Vector3.INF
var _qa_account := ""
var _loading := false
## True while the file on disk could not be read and could not be moved aside.
var _unread := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Account:
		Account.changed.connect(_on_account_changed)
	reload()
	ensure_overlay()


func _process(delta: float) -> void:
	if _save_left < 0.0:
		return
	_save_left -= delta
	if _save_left <= 0.0:
		_save_left = -1.0
		save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		save()


func _on_account_changed() -> void:
	save()
	reload()


func account_key() -> String:
	if _qa_account != "":
		return _qa_account
	if Account and Account.signed_in:
		var named := _clean_account(Account.player_name)
		if named != "":
			return named
	return LOCAL_ACCOUNT


func save_path(who := "") -> String:
	return "user://xenia_career_%s.json" % (who if who != "" else account_key())


func use_qa_account(who: String) -> void:
	_qa_account = _clean_account(who)
	reload()


func reload() -> void:
	_loading = true
	account = account_key()
	_blank()
	_unread = false
	var path := save_path()
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) == TYPE_DICTIONARY:
			_read(parsed)
		else:
			# Never write over something that could not be read.
			push_error("The career save could not be read. It is kept as it was.")
			var kept := "%s.bad-%d" % [path, int(Time.get_unix_time_from_system())]
			_unread = DirAccess.rename_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(kept)) != OK
	_loading = false
	_check_unlocks(false)
	changed.emit()


func save() -> bool:
	if _unread:
		push_error("The career save could not be read. It is kept as it was.")
		return false
	# Write the profile that is loaded, even if Account has already switched keys.
	var path := save_path(account if account != "" else account_key())
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(_pack(), "\t"))
	return true


func overlay_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay) and bool(_overlay.open)


func close_overlay() -> void:
	if overlay_open():
		_overlay.close()


func ensure_overlay() -> CanvasLayer:
	if _overlay != null and is_instance_valid(_overlay):
		return _overlay
	_overlay = Overlay.new()
	_overlay.name = "CareerOverlay"
	var tree := get_tree()
	if tree and tree.root:
		if tree.root.is_node_ready():
			tree.root.add_child(_overlay)
		else:
			tree.root.add_child.call_deferred(_overlay)
	return _overlay


func note_kill(weapon: String, headshot: bool) -> void:
	if practice:
		return
	zombie_kills += 1
	if headshot:
		headshot_kills += 1
	var kind := weapon if weapon != "" else "unarmed"
	var row: Dictionary = weapons.get(kind, {"kills": 0, "headshots": 0, "finish": ""})
	row["kills"] = int(row.get("kills", 0)) + 1
	if headshot:
		row["headshots"] = int(row.get("headshots", 0)) + 1
	weapons[kind] = row
	_touch()


func note_loot(kind: String) -> void:
	if kind == "wreck":
		wrecks_looted += 1
	else:
		loot_crates += 1
	_touch()


## Opened with a pick. A lock that was forced teaches nobody anything.
func note_lock(grade: int) -> void:
	if practice:
		return
	locks_picked += maxi(1, grade)
	_touch()


func note_event() -> void:
	events_completed += 1
	_touch()


func note_extract(xp: int) -> void:
	if xp <= 0:
		return
	extract_xp += xp
	events_completed += 1
	_touch()


## A night that the player's own base came through.
func note_dawn(xp: int) -> void:
	if xp <= 0:
		return
	dawns_held += 1
	dawn_xp += xp
	events_completed += 1
	_touch()


func note_night(delta: float) -> void:
	if delta <= 0.0:
		return
	night_seconds += delta
	_touch()


func note_distance(kind: String, meters: float) -> void:
	if meters <= 0.0 or practice:
		return
	match kind:
		"drive":
			driven_m += meters
		"fly":
			flown_m += meters
		_:
			foot_m += meters
	_touch()


func note_travel(body: Node3D) -> void:
	if body == null:
		return
	# The rider is glued to the vehicle; driven or flown metres come from the vehicle itself.
	if (travel_mode == "drive" or travel_mode == "fly") and body.get("look_yaw") != null:
		_travel_at = Vector3.INF
		return
	var here := body.global_position
	if _travel_at != Vector3.INF:
		var gap := here.distance_to(_travel_at)
		if gap > 0.02 and gap <= TRAVEL_CAP:
			var kind := "foot"
			if travel_mode == "drive":
				kind = "drive"
			elif travel_mode == "fly" or (body is CharacterBody3D and not (body as CharacterBody3D).is_on_floor()):
				kind = "fly"
			note_distance(kind, gap)
	_travel_at = here


func reset_travel() -> void:
	_travel_at = Vector3.INF


func loot_total() -> int:
	return loot_crates + wrecks_looted


func distance_total() -> float:
	return foot_m + driven_m + flown_m


func weapon_kills(kind: String) -> int:
	return int((weapons.get(kind, {}) as Dictionary).get("kills", 0))


func weapon_headshots(kind: String) -> int:
	return int((weapons.get(kind, {}) as Dictionary).get("headshots", 0))


func mastery_tier(kind: String) -> Dictionary:
	var kills := weapon_kills(kind)
	var earned := {}
	for tier in TIERS:
		if kills >= int(tier["kills"]):
			earned = tier
	return earned


func next_tier(kind: String) -> Dictionary:
	var kills := weapon_kills(kind)
	for tier in TIERS:
		if kills < int(tier["kills"]):
			return tier
	return {}


func is_mastery_finish(finish: String) -> bool:
	return finish in MASTERY_FINISHES


func finish_unlocked(kind: String, finish: String) -> bool:
	if not is_mastery_finish(finish):
		return true
	if finish in granted_finishes(kind):
		return true
	for tier in TIERS:
		if String(tier["id"]) == finish:
			return weapon_kills(kind) >= int(tier["kills"])
	return false


func granted_finishes(kind: String) -> Array[String]:
	var made: Array[String] = []
	var listed: Variant = (weapons.get(kind, {}) as Dictionary).get("granted", [])
	if typeof(listed) == TYPE_ARRAY:
		for id: Variant in listed:
			var finish := String(id)
			if finish != "" and finish not in made:
				made.append(finish)
	return made


## A supply crate or other field find can hand over a mastery skin before the kill count.
func grant_finish(kind: String, finish: String) -> bool:
	if kind == "" or not is_mastery_finish(finish) or finish_unlocked(kind, finish):
		return false
	if not WeaponBuild.can_finish(kind):
		return false
	var row: Dictionary = weapons.get(kind, {"kills": 0, "headshots": 0, "finish": ""})
	var granted := granted_finishes(kind)
	granted.append(finish)
	row["granted"] = granted
	weapons[kind] = row
	_grant("finish", "%s:%s" % [kind, finish], "%s  %s" % [_weapon_name(kind), _finish_label(finish)], true)
	_touch()
	save()
	return true


func _finish_label(finish: String) -> String:
	for tier in TIERS:
		if String(tier["id"]) == finish:
			return String(tier["label"])
	return finish.replace("_", " ").capitalize()


func title_unlocked(id: String) -> bool:
	return id in titles


func title_label(id: String) -> String:
	for title in TITLES:
		if String(title["id"]) == id:
			return String(title["label"])
	return ""


func equipped_title_label() -> String:
	return title_label(equipped_title)


func equip_title(id: String) -> bool:
	if id != "" and id not in titles:
		return false
	equipped_title = id
	_touch()
	save()
	return true


func equip_finish(kind: String, finish: String) -> bool:
	if kind == "" or not finish_unlocked(kind, finish):
		return false
	if not WeaponBuild.can_finish(kind):
		return false
	if WeaponBuild.supports(kind):
		WeaponBuild.set_draft(kind, "finish", finish)
		if not WeaponBuild.save_drafts():
			return false
	elif not WeaponBuild.apply_finish(kind, finish):
		return false
	var row: Dictionary = weapons.get(kind, {"kills": 0, "headshots": 0, "finish": ""})
	row["finish"] = finish
	weapons[kind] = row
	_touch()
	save()
	return true


func progress_of(title: Dictionary) -> Vector2:
	var need := String(title.get("need", ""))
	var count := float(title.get("count", 1))
	match need:
		"loot":
			return Vector2(float(loot_total()), count)
		"headshots":
			return Vector2(float(headshot_kills), count)
		"night":
			return Vector2(night_seconds, count)
		"events":
			return Vector2(float(events_completed), count)
		"dawns":
			return Vector2(float(dawns_held), count)
		"driven":
			return Vector2(driven_m, count)
		"legend":
			var have := 0
			if zombie_kills >= 200:
				have += 1
			if titles.size() >= 3:
				have += 1
			return Vector2(float(have), 2.0)
	return Vector2.ZERO


func _touch() -> void:
	_check_unlocks(true)
	changed.emit()
	if not _loading:
		_save_left = SAVE_WAIT


func _check_unlocks(announce: bool) -> void:
	for kind: String in weapons:
		var kills := weapon_kills(kind)
		for tier in TIERS:
			if kills >= int(tier["kills"]):
				_grant("finish", "%s:%s" % [kind, tier["id"]], "%s  %s" % [_weapon_name(kind), tier["label"]], announce)
	for title in TITLES:
		var id := String(title["id"])
		if id in titles:
			continue
		if _title_ready(title):
			titles.append(id)
			if announce:
				unlocked.emit("title", id, String(title["label"]))


func _title_ready(title: Dictionary) -> bool:
	var need := String(title.get("need", ""))
	if need == "legend":
		return zombie_kills >= 200 and titles.size() >= 3
	var bar := progress_of(title)
	return bar.x + 0.0001 >= bar.y


func _grant(kind: String, id: String, label: String, announce: bool) -> void:
	var key := "seen_" + kind
	var seen: Array = get_meta(key, [])
	if id in seen:
		return
	seen.append(id)
	set_meta(key, seen)
	if announce:
		unlocked.emit(kind, id, label)


func _weapon_name(kind: String) -> String:
	if kind == "" or kind == "unarmed":
		return "UNARMED"
	var spec: Dictionary = Weapons.spec(kind)
	return String(spec.get("label", kind)).to_upper()


func _blank() -> void:
	zombie_kills = 0
	headshot_kills = 0
	loot_crates = 0
	wrecks_looted = 0
	night_seconds = 0.0
	events_completed = 0
	extract_xp = 0
	dawns_held = 0
	locks_picked = 0
	dawn_xp = 0
	bounty_xp = 0
	foot_m = 0.0
	driven_m = 0.0
	flown_m = 0.0
	equipped_title = ""
	weapons = {}
	titles = []
	_travel_at = Vector3.INF
	if has_meta("seen_finish"):
		remove_meta("seen_finish")
	if has_meta("seen_title"):
		remove_meta("seen_title")


func _pack() -> Dictionary:
	var seen: Array = get_meta("seen_finish", [])
	return {
		"account": account,
		"zombie_kills": zombie_kills,
		"headshot_kills": headshot_kills,
		"loot_crates": loot_crates,
		"wrecks_looted": wrecks_looted,
		"night_seconds": night_seconds,
		"events_completed": events_completed,
		"extract_xp": extract_xp,
		"dawns_held": dawns_held,
		"locks_picked": locks_picked,
		"dawn_xp": dawn_xp,
		"bounty_xp": bounty_xp,
		"foot_m": foot_m,
		"driven_m": driven_m,
		"flown_m": flown_m,
		"equipped_title": equipped_title,
		"weapons": weapons,
		"titles": titles,
		"seen_finish": seen,
	}


func _read(data: Dictionary) -> void:
	zombie_kills = maxi(0, int(data.get("zombie_kills", 0)))
	headshot_kills = maxi(0, int(data.get("headshot_kills", 0)))
	loot_crates = maxi(0, int(data.get("loot_crates", 0)))
	wrecks_looted = maxi(0, int(data.get("wrecks_looted", 0)))
	night_seconds = maxf(0.0, float(data.get("night_seconds", 0.0)))
	events_completed = maxi(0, int(data.get("events_completed", 0)))
	extract_xp = maxi(0, int(data.get("extract_xp", 0)))
	dawns_held = maxi(0, int(data.get("dawns_held", 0)))
	locks_picked = maxi(0, int(data.get("locks_picked", 0)))
	dawn_xp = maxi(0, int(data.get("dawn_xp", 0)))
	bounty_xp = maxi(0, int(data.get("bounty_xp", 0)))
	foot_m = maxf(0.0, float(data.get("foot_m", 0.0)))
	driven_m = maxf(0.0, float(data.get("driven_m", 0.0)))
	flown_m = maxf(0.0, float(data.get("flown_m", 0.0)))
	equipped_title = String(data.get("equipped_title", ""))
	weapons = {}
	var raw: Variant = data.get("weapons", {})
	if typeof(raw) == TYPE_DICTIONARY:
		for kind: Variant in raw:
			var row: Variant = raw[kind]
			if typeof(row) != TYPE_DICTIONARY:
				continue
			var granted: Array[String] = []
			var stored_granted: Variant = row.get("granted", [])
			if typeof(stored_granted) == TYPE_ARRAY:
				for id: Variant in stored_granted:
					var finish := String(id)
					if finish != "" and finish not in granted:
						granted.append(finish)
			weapons[String(kind)] = {
				"kills": maxi(0, int(row.get("kills", 0))),
				"headshots": maxi(0, int(row.get("headshots", 0))),
				"finish": String(row.get("finish", "")),
				"granted": granted,
			}
	titles = []
	var listed: Variant = data.get("titles", [])
	if typeof(listed) == TYPE_ARRAY:
		for id: Variant in listed:
			var title := String(id)
			if title != "" and title not in titles:
				titles.append(title)
	if equipped_title != "" and equipped_title not in titles:
		equipped_title = ""
	var seen: Array = []
	var stored: Variant = data.get("seen_finish", [])
	if typeof(stored) == TYPE_ARRAY:
		for id: Variant in stored:
			seen.append(String(id))
	set_meta("seen_finish", seen)


static func _clean_account(text: String) -> String:
	var allowed := RegEx.create_from_string("[^A-Za-z0-9_-]")
	return allowed.sub(text.strip_edges(), "", true).left(24)
