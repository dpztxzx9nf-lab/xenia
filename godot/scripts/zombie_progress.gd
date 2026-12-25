extends RefCounted

## Best round, total kills, unlocked people and the chosen skin, kept on this PC.

const PATH := "user://zombie_progress.cfg"
const SKINS := [
	{"id": "", "name": "DRIFT", "note": "Navy bomber", "round": 0, "kills": 0},
	{"id": "field", "name": "FIELD", "note": "Reach round 5", "round": 5, "kills": 0},
	{"id": "ember", "name": "EMBER", "note": "250 zombie kills", "round": 0, "kills": 250},
	{"id": "bone", "name": "BONE", "note": "Reach round 10", "round": 10, "kills": 0},
	{"id": "blackout", "name": "BLACKOUT", "note": "1,000 zombie kills", "round": 0, "kills": 1000},
	{"id": "pace", "name": "PACE", "note": "Athlete", "round": 0, "kills": 0},
	{"id": "niko", "name": "NIKO", "note": "Half-zip and shorts", "round": 0, "kills": 0},
	{"id": "june", "name": "JUNE", "note": "Teal sweatshirt", "round": 0, "kills": 0},
	{"id": "imani", "name": "IMANI", "note": "Marigold knit", "round": 0, "kills": 0},
	{"id": "rhea", "name": "RHEA", "note": "Red track jacket", "round": 0, "kills": 0},
	{"id": "mina", "name": "MINA", "note": "Sage windbreaker", "round": 0, "kills": 0},
	{"id": "tomas", "name": "TOMAS", "note": "Trail shell", "round": 0, "kills": 0},
	{"id": "rowan", "name": "ROWAN", "note": "Quilted vest", "round": 0, "kills": 0},
	{"id": "suna", "name": "SUNA", "note": "Charcoal vest", "round": 0, "kills": 0},
	{"id": "felix", "name": "FELIX", "note": "Burgundy overshirt", "round": 0, "kills": 0},
]

static var best_round := 0
static var kills := 0
static var headshots := 0
static var _loaded := false


static func load_saved() -> void:
	if _loaded:
		return
	_loaded = true
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	best_round = maxi(0, int(file.get_value("zombies", "best_round", 0)))
	kills = maxi(0, int(file.get_value("zombies", "kills", 0)))
	headshots = maxi(0, int(file.get_value("zombies", "headshots", 0)))
	# The saved base character is authoritative; only Drift uses the crew tint.
	if Boot.player_skin == "drift":
		equip(String(file.get_value("zombies", "tint", "")))
	else:
		equip("pace")


static func save() -> void:
	var file := ConfigFile.new()
	file.set_value("zombies", "best_round", best_round)
	file.set_value("zombies", "kills", kills)
	file.set_value("zombies", "headshots", headshots)
	file.set_value("zombies", "tint", equipped())
	if file.save(PATH) != OK:
		push_warning("Could not save zombie progress")


## The gallery id being worn. Every id except "pace" is one of the crew in crew_skin.gd.
static func equipped() -> String:
	return "pace" if Boot.player_skin == "pace" else Boot.player_tint


static func equip(id: String) -> void:
	if not unlocked(id):
		return
	Boot.player_skin = "pace" if id == "pace" else "drift"
	Boot.player_tint = "" if id == "pace" else id


static func unlocked(id: String) -> bool:
	var known := false
	for skin in SKINS:
		if skin["id"] == id:
			known = true
			if load("res://scripts/dev_mode.gd").enabled():
				return true
			return best_round >= skin["round"] and kills >= skin["kills"]
	return known


## Returns the names of anything newly unlocked.
static func record(round_number: int, new_kills: int, new_headshots: int) -> PackedStringArray:
	load_saved()
	var before: Array = SKINS.filter(func(skin: Dictionary) -> bool: return unlocked(skin["id"]))
	best_round = maxi(best_round, round_number)
	kills += maxi(0, new_kills)
	headshots += maxi(0, new_headshots)
	save()
	var gained := PackedStringArray()
	for skin in SKINS:
		if skin not in before and unlocked(skin["id"]):
			gained.append(skin["name"])
	return gained
