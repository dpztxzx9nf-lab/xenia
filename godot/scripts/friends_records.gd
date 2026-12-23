extends Node
## Account-scoped personal records, opt-in friends sharing, retry on next session.
## Never copy legacy device-wide scores to an account or claim server verification.
signal changed

const PATH := "user://local_game_friends_records.cfg"
const ROTATION := preload("res://scripts/map_rotation.gd")
const MODE_TITLES := [
	["zombies","Zombie Rounds"], ["last_stand","Last Stand"], ["solo_arena","Solo Arena"],
	["gun_game","Gun Game"], ["extraction","Extraction"], ["parkour_rush","Parkour Rush"],
	["pillars","Pillars"], ["flick","Flick Switch"], ["track","Moving Targets"],
	["steel","Steel Clear"], ["crown_chase","Crown Chase"], ["runshot","Shoot & Sprint"],
	["team_deathmatch","Team Deathmatch"], ["domination","Domination"], ["hardpoint","Hardpoint"],
	["kill_confirmed","Kill Confirmed"], ["search_destroy","Search & Destroy"], ["capture_flag","Capture the Flag"]
]
const TEAM_TARGETS := {"team_deathmatch":50,"domination":100,"hardpoint":100,"kill_confirmed":50,"search_destroy":5,"capture_flag":3}
const LOWER := ["steel","runshot","parkour_rush","crown_chase"]
var _file := ConfigFile.new()
var _syncing := false
var _unavailable := false

func _ready() -> void:
	_file.load(PATH)
	Account.changed.connect(_account_changed)

func _account_changed() -> void:
	_unavailable = false
	_sync.call_deferred()
	changed.emit()

func account() -> String:
	return Account.account_id if Account.signed_in and not Account.account_id.is_empty() else ""

func _section() -> String:
	return account() if not account().is_empty() else "device-only"

func board(mode: String, map: String = "fixed") -> String:
	return "v1/%s/%s" % [mode,map]

func mode_of(id: String) -> String:
	return id.get_slice("/",1)

func map_of(id: String) -> String:
	return id.get_slice("/",2)

func lower(id: String) -> bool:
	return mode_of(id) in LOWER

func valid(id: String, value: int) -> bool:
	if id.get_slice("/",0) != "v1" or id.split("/").size() != 3:
		return false
	var mode := mode_of(id)
	var map := map_of(id)
	var family := ROTATION.family_for(mode)
	var known := false
	for entry in MODE_TITLES:
		if entry[0] == mode:
			known = true
	if not known:
		return false
	if family.is_empty():
		if map != "fixed":
			return false
	else:
		var recognized := false
		for entry in ROTATION.maps_for(family):
			if entry.id == map:
				recognized = true
		if not recognized:
			return false
	match mode:
		"zombies": return value >= 1 and value <= 10000
		"last_stand","extraction": return value >= 1 and value <= 1000000
		"steel","runshot","parkour_rush": return value >= 1 and value <= 3600000
		"crown_chase": return value >= 1 and value <= 180000
		"solo_arena": return value >= 1 and value <= 5
		"gun_game": return value >= 0 and value <= 4
		"pillars": return value >= 0 and value <= 100
		_: return value >= 0 and value <= 10000

func best(id: String) -> int:
	return int((_file.get_value(_section(),"bests",{}) as Dictionary).get(id,-1))

func sharing() -> bool:
	return not account().is_empty() and bool(_file.get_value(account(),"share",false))

func clear_pending() -> bool:
	return not account().is_empty() and bool(_file.get_value(account(),"clear",false))

func _save() -> void:
	if _file.save(PATH) != OK:
		push_warning("Could not save local game records")
	changed.emit()

func record(id: String, value: int) -> void:
	if not valid(id,value):
		return
	var section := _section()
	var bests: Dictionary = _file.get_value(section,"bests",{})
	var previous := int(bests.get(id,-1))
	if previous >= 0 and (value >= previous if lower(id) else value <= previous):
		return
	bests[id] = value
	_file.set_value(section,"bests",bests)
	if sharing():
		var pending: Dictionary = _file.get_value(section,"pending",{})
		pending[id] = value
		_file.set_value(section,"pending",pending)
		_sync.call_deferred()
	_save()

func standard_team(mode: String, rules: Dictionary) -> bool:
	return TEAM_TARGETS.has(mode) and int(rules.get("target",0)) == int(TEAM_TARGETS[mode]) and float(rules.get("seconds",0)) == (90.0 if mode == "search_destroy" else 300.0) and int(rules.get("difficulty",-1)) == 1 and rules.get("loadout","") == "m4"

func standard_duel(rules: Dictionary) -> bool:
	return rules.get("style","") == "rounds" and int(rules.get("target",0)) == 5 and float(rules.get("seconds",0)) == 45.0 and int(rules.get("difficulty",-1)) == 1 and rules.get("loadout","") == "m4"

func set_sharing(value: bool) -> void:
	var id := account()
	if id.is_empty():
		return
	_file.set_value(id,"share",value)
	_file.set_value(id,"enable",value)
	if value:
		_file.set_value(id,"pending",(_file.get_value(id,"bests",{}) as Dictionary).duplicate())
	else:
		_file.set_value(id,"pending",{})
		_file.set_value(id,"clear",true)
	_save()
	_unavailable = false
	await sync_now()

func sync_now() -> void:
	_unavailable = false
	while _syncing:
		await get_tree().process_frame
	await _sync()

func _sync() -> void:
	var owner := account()
	if _syncing or _unavailable or owner.is_empty():
		return
	_syncing = true
	if bool(_file.get_value(owner,"clear",false)):
		var response := await Account.social_request("local-games/bests",{"op":"clear"})
		if response.get("ok",false):
			_file.set_value(owner,"clear",false)
			_save()
		else:
			_unavailable = true
	if account() == owner and not _unavailable and sharing() and bool(_file.get_value(owner,"enable",false)):
		var response := await Account.social_request("local-games/bests",{"op":"enable"})
		if response.get("ok",false):
			_file.set_value(owner,"enable",false)
			_save()
		else:
			_unavailable = true
	while account() == owner and not _unavailable and sharing():
		var pending: Dictionary = _file.get_value(owner,"pending",{})
		if pending.is_empty():
			break
		var records: Array = []
		for id in pending:
			if records.size() >= 12:
				break
			records.append({"board":id,"value":pending[id]})
		var response := await Account.social_request("local-games/bests",{"op":"publish","records":records})
		if not response.get("ok",false):
			if int(response.get("status",0)) == 403 and response.get("body",{}).get("error","") == "sharing_disabled":
				_file.set_value(owner,"share",false)
				_file.set_value(owner,"pending",{})
				_save()
			_unavailable = true
			break
		# A faster/better result may have arrived while the request was in flight.
		var latest: Dictionary = _file.get_value(owner,"pending",{})
		for entry in records:
			if latest.get(entry.board,-1) == entry.value:
				latest.erase(entry.board)
		_file.set_value(owner,"pending",latest)
		_save()
	_syncing = false
	changed.emit()

func fetch_board(id: String) -> Dictionary:
	if account().is_empty():
		return {"ok":false,"status":401}
	await sync_now()
	var owner := account()
	if owner.is_empty():
		return {"ok":false,"status":401}
	var result := await Account.social_request("local-games/bests",{"op":"list","board":id})
	return result if account() == owner else {"ok":false,"status":401}

func metric(id: String) -> String:
	match mode_of(id):
		"zombies": return "Highest round • solo only"
		"last_stand": return "Best score • successful defense"
		"extraction": return "Best score • successful extraction"
		"flick","track": return "Most hits • 30 seconds"
		"steel","runshot","parkour_rush": return "Fastest completed time • penalties included"
		"solo_arena": return "Win margin • 5 rounds / 45s / Normal / M4"
		"gun_game": return "Win margin • standard ladder"
		"crown_chase": return "Fastest 45-second crown win • Normal"
		"pillars": return "Health remaining on victory • Normal"
		_: 
			var mode := mode_of(id)
			return "Most personal eliminations in a win • %d target / %s / Normal / M4" % [TEAM_TARGETS.get(mode,0),"90s rounds" if mode == "search_destroy" else "5 min"]

func format_record(id: String, value: int) -> String:
	if value < 0:
		return "—"
	if lower(id):
		return "%.2f s" % (value / 1000.0)
	if mode_of(id) == "zombies":
		return "Round %d" % value
	if mode_of(id) == "pillars":
		return "%d%% HP" % value
	return str(value)
