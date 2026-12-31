extends RefCounted
## Where the skiffs of a shared world are and who sits in them, for a world server. Each is steered in
## the game of whoever has its helm. This passes that on to the others, keeps it for whoever comes
## later, and sends a boat that was left at sea back to its mooring. See coastal_waters.gd.
## Places are in world metres.

const Waters := preload("res://scripts/water/coastal_waters.gd")
const Skiff := preload("res://scripts/water/skiff.gd")

const OP := "ow_boat"
const EVERY := 0.05  # Seconds. More often than that nobody needs to hear from one player.
const NEAR := 14.0  # Metres that somebody can be from the boat they say they are in.
const PACE := 20.0  # Metres a second that somebody aboard may move at most.
const LEFT := -2
const AT_REST := -1
const HOME := -3

var zone: Node3D
var rows: Dictionary[String, Dictionary] = {}  # Boat -> {seats, heard, at, alone}. Only what has moved.

var _last: Dictionary[int, float] = {}
var _wait := 0.0


func _init(ground: Node3D) -> void:
	zone = ground


## Where it is moored.
func home_of(id: String) -> Vector2:
	var pad: Dictionary = zone.field.poi(&"kelp_bay_port") as Dictionary
	for row in Waters.BERTHS:
		if row[0] == id:
			return Vector2(pad["x"] + row[1], pad["z"] + row[2])
	for row in Waters.COVES:
		if row[0] == id:
			return Vector2(row[1], row[2])
	return Vector2.INF


static func known(id: Variant) -> bool:
	return id is String and (Waters.BERTHS + Waters.COVES).any(func(row: Array) -> bool: return row[0] == id)


## What `who`, who stands at `here`, says about a boat: what to tell the others, or nothing.
func hear(who: int, here: Vector3, data: Dictionary, now: float) -> Dictionary:
	if not known(data.get("b")) or not Skiff._is_number(data.get("s")):
		return {}
	var id: String = data["b"]
	var seat := int(data["s"])
	var state: Variant = data.get("at")
	if seat != LEFT and (seat < Skiff.HELM or seat > Skiff.BENCH or now - float(_last.get(who, -INF)) < EVERY):
		return {}
	if state != null and not _is_state(state, here):
		return {}
	if not rows.has(id) or not rows[id]["seats"].has(who):
		var lies: Vector2 = Vector2(rows[id]["at"]["p"][0], rows[id]["at"]["p"][1]) if rows.has(id) and not rows[id]["at"].is_empty() else home_of(id)
		if seat == LEFT or lies.distance_to(Vector2(here.x, here.z)) > NEAR:
			return {}  # Nobody gets into a boat that is somewhere else.
	var row: Dictionary = rows.get_or_add(id, {"seats": [0, 0], "heard": [0.0, 0.0], "at": {}, "alone": 0.0})
	if seat == LEFT:
		var had: int = row["seats"].find(who)
		row["seats"][had] = 0
		if had == Skiff.HELM and state is Dictionary:
			row["at"] = _still(state)
		return {"op": OP, "id": who, "b": id, "s": LEFT, "at": row["at"]}
	# Two got in at the same moment. The one who joined first keeps the seat, as in every game.
	var holder: int = row["seats"][seat]
	if holder != 0 and holder < who:
		return {}
	_last[who] = now
	leave(who, id)
	row["seats"][seat] = who
	row["heard"][seat] = now
	row["alone"] = 0.0
	var packet := {"op": OP, "id": who, "b": id, "s": seat}
	if seat == Skiff.HELM and state is Dictionary:
		row["at"] = _kept(state)
		packet["at"] = row["at"]
	return packet


func carries(who: int) -> bool:
	return rows.values().any(func(row: Dictionary) -> bool: return row["seats"].has(who))


## How far somebody aboard can have come in `elapsed` seconds.
static func pose_limit(elapsed: float) -> float:
	return maxf(WorldNet.MAX_POSE_STEP, PACE * clampf(elapsed, 0.0, 0.45) + 1.4)


## Somebody is not in any boat any more, but perhaps in `but`.
func leave(who: int, but := "") -> void:
	for id: String in rows:
		var seats: Array = rows[id]["seats"]
		for seat in seats.size():
			if seats[seat] == who:
				seats[seat] = 0
				if seat == Skiff.HELM and id != but:
					rows[id]["at"] = _still(rows[id]["at"])


## `people` are where everybody is. What there is to tell all of them.
func tick(delta: float, people: Array) -> Array[Dictionary]:
	var news: Array[Dictionary] = []
	_wait -= delta
	if _wait > 0.0:
		return news
	_wait = 1.0
	var now := Time.get_ticks_msec() * 0.001
	for id: String in rows.keys():
		var row := rows[id]
		for seat in 2:
			if row["seats"][seat] != 0 and now - float(row["heard"][seat]) > Waters.SEAT_LASTS:
				leave(row["seats"][seat])
		if row["seats"] != [0, 0] or row["at"].is_empty():
			continue
		var at := Vector3(row["at"]["p"][0], 0.0, row["at"]["p"][1])
		if people.any(func(spot: Vector3) -> bool: return Vector2(spot.x - at.x, spot.z - at.z).length() < Waters.ALONE_RANGE):
			row["alone"] = 0.0
			continue
		row["alone"] += 1.0
		if row["alone"] > Waters.LEFT_ALONE:
			rows.erase(id)
			news.append({"op": OP, "id": 0, "b": id, "s": HOME})
	return news


func rows_for_newcomer() -> Array[Dictionary]:
	var told: Array[Dictionary] = []
	for id: String in rows:
		if not rows[id]["at"].is_empty():
			told.append({"op": OP, "id": 0, "b": id, "s": AT_REST, "at": rows[id]["at"]})
	return told


static func _is_state(state: Variant, here: Vector3) -> bool:
	if state is not Dictionary or not ["y", "r", "th", "st", "e", "f", "lit"].all(func(key: String) -> bool: return Skiff._is_number(state.get(key))):
		return false
	for key: String in ["p", "l"]:
		var row: Variant = state.get(key)
		if row is not Array or row.size() != 2 or not Skiff._is_number(row[0]) or not Skiff._is_number(row[1]):
			return false
	return Vector2(state["p"][0] - here.x, state["p"][1] - here.z).length() < NEAR


static func _kept(state: Dictionary) -> Dictionary:
	var kept := {}
	for key: String in ["p", "y", "l", "r", "th", "st", "e", "f", "lit"]:
		kept[key] = state[key]
	return kept


static func _still(state: Dictionary) -> Dictionary:
	if state.is_empty():
		return {}
	return _kept(state).merged({"l": [0.0, 0.0], "r": 0.0, "th": 0.0, "e": 0}, true)
