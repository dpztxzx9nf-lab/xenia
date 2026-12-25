extends Node
## Player-posted Cash ($) contracts and seeded outpost jobs.
##
## Posting escrows the poster's Cash. Cancelling an unclaimed contract refunds it.
## Completing a claimed contract pays Cash and Scrap. Boards persist per signed-in name.

const Places := preload("res://scripts/world_gen/live_places.gd")
const Sounds := preload("res://scripts/social_hub/social_hub_audio.gd")

const PATH := "user://xenia_job_boards.json"
const VERSION := 1
const CATEGORIES: Array[String] = [
	"FREIGHT_ESCORT", "SUBSTATION_REPAIR", "SUPPLY_DELIVERY", "RAIDER_BOUNTY", "RESCUE_ASSIST",
]
const TITLES := {
	"FREIGHT_ESCORT": "Escort the freight haul",
	"SUBSTATION_REPAIR": "Repair the dark substation",
	"SUPPLY_DELIVERY": "Deliver outpost supplies",
	"RAIDER_BOUNTY": "Collect the raider bounty",
	"RESCUE_ASSIST": "Assist the stranded crew",
}
const MIN_CASH := 20
const MAX_CASH := 400
const COMPLETE_REACH := 3.4
const SEED_CASH := [70, 85, 95, 110, 120]
const SEED_SCRAP := [8, 10, 12, 14, 16]

enum State { OPEN, CLAIMED, DONE, CANCELLED }

static var path := PATH

var till: Object
var owner_name := ""
var boards: Array[Dictionary] = []
var contracts: Array[Dictionary] = []
var active_id := -1
var last_payout: Dictionary = {}
var last_post_id := -1
var next_id := 1

var _save_wait := 8.0


func setup(cash_till: Object, who := "") -> void:
	name = "JobBoardSystem"
	till = cash_till
	owner_name = who


func boot_rules() -> void:
	name = "JobBoardSystem"
	boards.clear()
	contracts.clear()
	active_id = -1
	next_id = 1


func add_board(id: String, title: String, at: Vector3, dest: Vector3) -> void:
	boards.append({"id": id, "title": title, "at": at, "dest": dest})


func board_count() -> int:
	return boards.size()


func board_at(i: int) -> Vector3:
	return boards[i]["at"] if i >= 0 and i < boards.size() else Vector3.ZERO


func contracts_on(board_id: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row in contracts:
		if String(row["board"]) == board_id and int(row["state"]) != State.CANCELLED and int(row["state"]) != State.DONE:
			rows.append(row)
	return rows


func open_contracts() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for row in contracts:
		if int(row["state"]) == State.OPEN:
			rows.append(row)
	return rows


func contract(id: int) -> Dictionary:
	for row in contracts:
		if int(row["id"]) == id:
			return row
	return {}


func contract_key(key: String) -> Dictionary:
	if key == "":
		return {}
	for row in contracts:
		if String(row.get("key", "")) == key:
			return row
	return {}


func active() -> Dictionary:
	return contract(active_id)


func cash_now() -> int:
	return int(till.cash) if till != null and till.get("cash") != null else 0


func scrap_now() -> int:
	return int(till.scrap) if till != null and till.get("scrap") != null else 0


func post_contract(board_id: String, category: String, cash_reward: int, origin := Vector3.ZERO, dest := Vector3.ZERO) -> int:
	if category not in CATEGORIES:
		return -1
	cash_reward = clampi(cash_reward, MIN_CASH, MAX_CASH)
	if not _spend_cash(cash_reward):
		return -1
	var board := _board(board_id)
	if board.is_empty():
		_refund_cash(cash_reward)
		return -1
	if origin == Vector3.ZERO:
		origin = board["at"]
	if dest == Vector3.ZERO:
		dest = board["dest"]
	var scrap := maxi(4, int(round(float(cash_reward) / 8.0)))
	var row := _make(board_id, category, cash_reward, scrap, origin, dest, _owner(), false)
	contracts.append(row)
	last_post_id = int(row["id"])
	save()
	_broadcast()
	return last_post_id


func cancel_contract(id: int) -> bool:
	var row := contract(id)
	if row.is_empty() or int(row["state"]) != State.OPEN:
		return false
	if String(row["poster"]) != _owner() or bool(row["system"]):
		return false
	row["state"] = State.CANCELLED
	_refund_cash(int(row["cash"]))
	if active_id == id:
		active_id = -1
	save()
	_broadcast()
	return true


func accept_contract(id: int) -> bool:
	var row := contract(id)
	if row.is_empty() or int(row["state"]) != State.OPEN:
		return false
	if active_id >= 0 and int(active().get("state", State.DONE)) == State.CLAIMED:
		return false
	row["state"] = State.CLAIMED
	row["claimed_by"] = _owner()
	active_id = id
	save()
	_broadcast()
	return true


func complete_contract(id: int, spot := Vector3.INF) -> bool:
	var row := contract(id)
	if row.is_empty() or int(row["state"]) != State.CLAIMED:
		return false
	if String(row["claimed_by"]) != _owner():
		return false
	if spot.is_finite() and spot.distance_to(row["dest"]) > COMPLETE_REACH:
		return false
	row["state"] = State.DONE
	var cash := int(row["cash"])
	var scrap := int(row["scrap"])
	_pay_cash(cash)
	_pay_scrap(scrap)
	last_payout = {"id": id, "cash": cash, "scrap": scrap, "category": row["category"]}
	if active_id == id:
		active_id = -1
	if not bool(row["player"]):
		_seed_board(String(row["board"]), row["origin"], row["dest"])
	save()
	_broadcast()
	return true


func try_complete_near(spot: Vector3) -> bool:
	if active_id < 0:
		return false
	return complete_contract(active_id, spot)


## Reclamation Grid: Freight Train hauls and Substation blackouts post work onto the boards.
func post_system_escort_contract(origin: Vector3, dest: Vector3, cash_reward: int) -> int:
	cash_reward = clampi(cash_reward, MIN_CASH, MAX_CASH)
	var board_id := _nearest_board(origin)
	if board_id == "":
		if boards.is_empty():
			add_board("grid", "Reclamation Grid", origin, dest)
			board_id = "grid"
		else:
			board_id = String(boards[0]["id"])
	var scrap := maxi(6, int(round(float(cash_reward) / 7.0)))
	var row := _make(board_id, "FREIGHT_ESCORT", cash_reward, scrap, origin, dest, "grid", true)
	row["title"] = "Escort the freight haul"
	contracts.append(row)
	last_post_id = int(row["id"])
	save()
	_broadcast()
	return last_post_id


func pack(keep_closed := false) -> Array:
	var rows: Array = []
	for row in contracts:
		var state := int(row["state"])
		if not keep_closed and (state == State.CANCELLED or state == State.DONE):
			continue
		rows.append({
			"id": int(row["id"]), "key": String(row.get("key", "")),
			"board": row["board"], "category": row["category"], "title": row["title"],
			"cash": int(row["cash"]), "scrap": int(row["scrap"]), "poster": row["poster"],
			"claimed_by": row["claimed_by"], "state": state, "system": bool(row["system"]),
			"player": bool(row["player"]),
			"ox": float(row["origin"].x), "oy": float(row["origin"].y), "oz": float(row["origin"].z),
			"dx": float(row["dest"].x), "dy": float(row["dest"].y), "dz": float(row["dest"].z),
		})
	return rows


func accept_pack(told: Variant) -> void:
	if told is not Array:
		return
	for item: Variant in told:
		if item is not Dictionary:
			continue
		var id := int(item.get("id", 0))
		if id <= 0:
			continue
		var poster := String(item.get("poster", "remote"))
		var board_id := String(item.get("board", ""))
		var key := String(item.get("key", ""))
		if key == "":
			key = _fallback_key(poster, board_id, id, bool(item.get("player", false)), bool(item.get("system", false)))
		var row := contract_key(key)
		if row.is_empty():
			row = _same_local(id, poster, board_id)
		if row.is_empty():
			var made := _make(
				board_id, String(item.get("category", "SUPPLY_DELIVERY")),
				int(item.get("cash", MIN_CASH)), int(item.get("scrap", 4)),
				Vector3(float(item.get("ox", 0.0)), float(item.get("oy", 0.0)), float(item.get("oz", 0.0))),
				Vector3(float(item.get("dx", 0.0)), float(item.get("dy", 0.0)), float(item.get("dz", 0.0))),
				poster, bool(item.get("system", false)))
			if contract(id).is_empty():
				made["id"] = id
				next_id = maxi(next_id, id + 1)
			made["key"] = key
			made["state"] = int(item.get("state", State.OPEN))
			made["claimed_by"] = String(item.get("claimed_by", ""))
			made["player"] = bool(item.get("player", false))
			made["title"] = String(item.get("title", TITLES.get(made["category"], "Contract")))
			contracts.append(made)
			next_id = maxi(next_id, id + 1)
		else:
			_merge_row(row, item)


func seed_missing() -> void:
	for row in boards:
		_seed_board(String(row["id"]), row["at"], row["dest"])


func restore() -> void:
	if not _allowed() or not FileAccess.file_exists(path):
		if contracts.is_empty():
			seed_missing()
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or parser.data is not Dictionary:
		return
	var owners: Variant = parser.data.get("owners", {})
	if owners is not Dictionary:
		return
	var mine: Variant = owners.get(_owner(), {})
	if mine is not Dictionary:
		seed_missing()
		return
	next_id = maxi(1, int(mine.get("next_id", 1)))
	active_id = int(mine.get("active_id", -1))
	contracts.clear()
	accept_pack(mine.get("contracts", []))
	seed_missing()


func save() -> bool:
	if not _allowed():
		return false
	var all := {}
	if FileAccess.file_exists(path):
		var read := FileAccess.open(path, FileAccess.READ)
		if read:
			var parser := JSON.new()
			if parser.parse(read.get_as_text()) == OK and parser.data is Dictionary:
				all = parser.data
	all["version"] = VERSION
	var owners: Dictionary = all.get("owners", {}) if all.get("owners") is Dictionary else {}
	owners[_owner()] = {"next_id": next_id, "active_id": active_id, "contracts": pack(true)}
	all["owners"] = owners
	var draft := path + ".tmp"
	var file := FileAccess.open(draft, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(all, "\t"))
	file.close()
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(draft), ProjectSettings.globalize_path(path)) == OK


func tick_save(delta: float) -> void:
	_save_wait -= delta
	if _save_wait <= 0.0:
		_save_wait = 8.0
		save()


func hud_line() -> String:
	var row := active()
	if row.is_empty() or int(row["state"]) != State.CLAIMED:
		return ""
	return "JOB  %s    +$%d  +%d Scrap" % [String(row["title"]).to_upper(), int(row["cash"]), int(row["scrap"])]


func _seed_board(board_id: String, origin: Vector3, dest: Vector3) -> void:
	for row in contracts:
		if String(row["board"]) == board_id and not bool(row["player"]) and not bool(row["system"]) and int(row["state"]) != State.DONE and int(row["state"]) != State.CANCELLED:
			return
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(board_id)
	for n in 2:
		var category: String = CATEGORIES[dice.randi() % CATEGORIES.size()]
		var cash: int = SEED_CASH[dice.randi() % SEED_CASH.size()]
		var scrap: int = SEED_SCRAP[n % SEED_SCRAP.size()]
		var hop := dest if n == 0 else origin + Vector3(18.0, 0.0, -12.0)
		var seeded := _make(board_id, category, cash, scrap, origin, hop, "outpost", false)
		seeded["key"] = "seed:%s:%d" % [board_id, n]
		contracts.append(seeded)


func _make(board_id: String, category: String, cash: int, scrap: int, origin: Vector3, dest: Vector3, poster: String, system: bool) -> Dictionary:
	var row := {
		"id": next_id, "board": board_id, "category": category,
		"title": String(TITLES.get(category, "Contract")),
		"cash": cash, "scrap": scrap, "origin": origin, "dest": dest,
		"poster": poster, "claimed_by": "", "state": State.OPEN,
		"system": system, "player": poster != "outpost" and poster != "grid",
		"key": "",
	}
	row["key"] = _fresh_key(row)
	next_id += 1
	return row


func _fresh_key(row: Dictionary) -> String:
	if bool(row["system"]):
		return "grid:%s:%d:%d" % [String(row["board"]), int(row["id"]), Time.get_ticks_usec()]
	if bool(row["player"]):
		return "player:%s:%s:%d" % [String(row["poster"]), String(row["board"]), int(row["id"])]
	return "seed:%s:%d" % [String(row["board"]), int(row["id"])]


func _fallback_key(poster: String, board_id: String, id: int, player: bool, system: bool) -> String:
	if system:
		return "grid:%s:%d" % [board_id, id]
	if player:
		return "player:%s:%s:%d" % [poster, board_id, id]
	return "seed:%s:%d" % [board_id, id]


func _same_local(id: int, poster: String, board_id: String) -> Dictionary:
	var row := contract(id)
	if row.is_empty():
		return {}
	if String(row["poster"]) == poster and String(row["board"]) == board_id:
		return row
	return {}


func _rank(state: int) -> int:
	match state:
		State.OPEN:
			return 0
		State.CLAIMED:
			return 1
		State.DONE:
			return 2
		State.CANCELLED:
			return 3
		_:
			return 0


func _merge_row(row: Dictionary, item: Dictionary) -> void:
	var incoming := int(item.get("state", row["state"]))
	var here := int(row["state"])
	if incoming == State.CANCELLED and here == State.OPEN:
		row["state"] = State.CANCELLED
		row["claimed_by"] = ""
		if active_id == int(row["id"]):
			active_id = -1
		return
	if _rank(incoming) < _rank(here):
		return
	if here == State.CLAIMED and incoming == State.CLAIMED:
		return
	row["state"] = incoming
	row["claimed_by"] = String(item.get("claimed_by", row["claimed_by"]))
	if incoming != State.CLAIMED and active_id == int(row["id"]):
		active_id = -1


func _board(board_id: String) -> Dictionary:
	for row in boards:
		if String(row["id"]) == board_id:
			return row
	return {}


func _nearest_board(spot: Vector3) -> String:
	var best := ""
	var gap := INF
	for row in boards:
		var here: float = spot.distance_to(row["at"])
		if here < gap:
			gap = here
			best = String(row["id"])
	return best


func _owner() -> String:
	if owner_name.strip_edges() != "":
		return owner_name.strip_edges()
	if Account.signed_in and String(Account.player_name).strip_edges() != "":
		return String(Account.player_name).strip_edges()
	return "local"


func _allowed() -> bool:
	return path != PATH or DisplayServer.get_name() != "headless"


func _spend_cash(amount: int) -> bool:
	if till == null or not till.has_method("spend_cash"):
		return false
	return bool(till.spend_cash(amount))


func _refund_cash(amount: int) -> void:
	_pay_cash(amount)


func _pay_cash(amount: int) -> void:
	if till != null and till.has_method("add_cash"):
		till.add_cash(amount, "Job Board")


func _pay_scrap(amount: int) -> void:
	if till != null and till.has_method("add_scrap"):
		till.add_scrap(amount, "Job Board")


func _broadcast() -> void:
	if Net.is_online():
		Net.send({"t": "ow_jobs", "j": pack(true)})
