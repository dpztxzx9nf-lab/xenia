extends RefCounted
## Where the helicopters of a shared world are and who sits in them, for a world server. The game of
## whoever has the stick flies one. With nobody there it is flown by the first passenger, and after the
## last one has left by whoever that was, until it stands. This passes that on, keeps it for whoever
## comes later and brings one home that was left somewhere. See heli_sync.gd. Places are world metres.

const Aircraft := preload("res://scripts/aircraft/world_aircraft.gd")
const Sync := preload("res://scripts/aircraft/heli_sync.gd")
const Loot := preload("res://scripts/world_gen/supply_drops/drop_loot.gd")
const Condition := preload("res://scripts/vehicles/vehicle_condition.gd")
const Vehicles := preload("res://scripts/vehicles/vehicle_sync.gd")

const SIT_REACH := 9.0
const CARE_REACH := 14.0  # A petrol pump stands a little way off.
const SHOT_REACH := 900.0
const BESIDE := 70.0  # Metres that somebody aboard may be from where it was last.
const SHOWN := 1700.0  # Whoever is further off hears only of seats and of where it was put down.
const FASTEST := 75.0  # m/s.
const SILENT := 8.0  # Seconds after which one with nobody at the stick is put down.
const ALONE_RANGE := 160.0
const LEFT_ALONE := 420.0  # Seconds.
const MOST_ROWS := 100  # Finds in one crate: ten slots of ten armor plates.
const DROP_EVERY := 1.0
const DRIFT := 6.0  # Metres, flat, that a crate may come down beside where it was let go.
const CRATE_WAIT := 45.0  # Seconds. Then it lies there, even if nobody said so.
const A_SECOND := 40.0  # Messages from one player.

var zone: Node3D
var rows: Dictionary[String, Dictionary] = {}

var crates: Dictionary[int, Dictionary] = {}  # Those still in the air: {who, rows, p, at}.

var _next := 1
var _wait := 0.0
var _said: Dictionary[int, Array] = {}


func _init(ground: Node3D) -> void:
	zone = ground
	for id: String in Aircraft.SPOTS:
		rows[id] = _home(id)


func _home(id: String) -> Dictionary:
	var turn := Basis(Vector3.UP, Aircraft.SPOTS[id]["yaw"])
	return {"o": [0, 0, 0, 0], "by": 0, "n": 0, "p": Vehicles.pack(zone.to_global(Aircraft.home(id)), 0.001), "q": Vehicles.pack_turn(turn), "l": [0.0, 0.0, 0.0],
		"r": 0.0, "c": 0.0, "f": 100.0, "h": 100.0, "e": Sync.DOWN | Sync.REST, "home": true, "heard": 0.0, "alone": 0.0}


func packet(id: String) -> Dictionary:
	var word := {"op": Sync.OP, "id": id, "at": Time.get_ticks_msec()}
	for key: String in ["o", "by", "n", "p", "q", "l", "r", "c", "f", "h", "e"]:
		word[key] = rows[id][key]
	return word


## For somebody who has just come.
func packets() -> Array[Dictionary]:
	var told: Array[Dictionary] = []
	for id in rows:
		told.append(packet(id).merged({"new": true}))
	return told


## The one that this player is in, or "".
func ridden(who: int) -> String:
	for id in rows:
		if rows[id]["o"].has(who):
			return id
	return ""


## Whether somebody aboard can be at this place.
func carries(who: int, at: Vector3) -> bool:
	var id := ridden(who)
	return id != "" and Vehicles._vector(rows[id]["p"]).distance_to(at) < BESIDE


## What `who`, who is at `here`, says. What there is to tell: [["all", "near" or "one", message, for
## whom or about where]], or ["spill", finds, where].
func hear(who: int, here: Vector3, fit: bool, data: Dictionary, now: float) -> Array:
	if data.get("id") is not String or not rows.has(data["id"]) or data.get("do") is not String or not _may(who, now):
		return []
	var id: String = data["id"]
	var row := rows[id]
	match data["do"]:
		"sit":
			return _sit(who, here, fit, data, now)
		"leave":
			if not row["o"].has(who):
				return []
			row["o"][row["o"].find(who)] = 0
			_hand_on(row, now)
			return [_news(id)]
		"fly":
			return _fly(who, data, now)
		"care":
			if not fit or not _number(data.get("f"), 200.0) or not _number(data.get("h"), 200.0) or data["f"] < 0.0 or data["h"] < 0.0 or Vehicles._vector(row["p"]).distance_to(here) > CARE_REACH:
				return []
			if row["by"] != 0:
				return [["one", {"op": Sync.OP, "id": id, "ask": "care", "f": data["f"], "h": data["h"]}, row["by"]]] if row["by"] != who else []
			row["f"] = minf(100.0, row["f"] + data["f"])
			row["h"] = minf(100.0, row["h"] + data["h"])
			return [_news(id)]
		"hit":
			if not _number(data.get("h"), 200.0) or data["h"] <= 0.0 or Vehicles._vector(row["p"]).distance_to(here) > SHOT_REACH:
				return []
			if row["by"] != 0:
				return [["one", {"op": Sync.OP, "id": id, "ask": "hit", "h": data["h"]}, row["by"]]] if row["by"] != who else []
			row["h"] = maxf(Condition.HEALTH_LEAST, row["h"] - data["h"])
			return [_news(id)]
		"drop":
			return _drop_crate(who, data, now)
		"landed":
			return _land_crate(who, data)
		"rope", "stow":
			if row["o"].has(who) and row["by"] != 0 and row["by"] != who:
				return [["one", {"op": Sync.OP, "id": id, "ask": data["do"]}, row["by"]]]
	return []


func _sit(who: int, here: Vector3, fit: bool, data: Dictionary, now: float) -> Array:
	var id: String = data["id"]
	var row := rows[id]
	if not _number(data.get("s"), 3.0) or data["s"] < 0:
		return []
	var seat := int(data["s"])
	var inside: bool = row["o"].has(who)
	# Somebody whose connection broke in the air is still in theirs, wherever that is by now.
	var back: bool = data.get("again") == true and row["by"] == 0 and row["o"] == [0, 0, 0, 0]
	if not fit or row["o"][seat] != 0 or not inside and not back and Vehicles._vector(row["p"]).distance_to(here) > SIT_REACH:
		return [["one", packet(id).merged({"no": true}), who]]
	var news := gone_from_others(who, id, now)
	if inside:
		row["o"][row["o"].find(who)] = 0
	row["o"][seat] = who
	if back:
		row["p"] = Vehicles.pack(here, 0.001)
	if seat == 0 or row["by"] == 0:
		_give(row, who, now)
	else:
		_hand_on(row, now)
	row["home"] = false
	news.append(_news(id))
	return news


## Whoever is aboard lets a crate fall. What is in it lies on the ground for everybody afterwards.
func _drop_crate(who: int, data: Dictionary, now: float) -> Array:
	var row := rows[data["id"]]
	if not row["o"].has(who) or row["e"] & Sync.DOWN != 0 or data.get("rows") is not Array or data["rows"].size() > MOST_ROWS or not _is_list(data.get("p"), 3, 1e6) \
			or now - float(row.get("dropped", -INF)) < DROP_EVERY or Vehicles._vector(data["p"]).distance_to(Vehicles._vector(row["p"])) > BESIDE:
		return []
	var finds: Array = data["rows"].map(func(find: Variant) -> Array: return Loot.clean(find)).filter(func(find: Array) -> bool: return not find.is_empty())
	if finds.is_empty():
		return []
	row["dropped"] = now
	crates[_next] = {"who": who, "rows": finds, "p": Vehicles._vector(data["p"]), "at": now}
	var word := {"op": Sync.OP, "id": data["id"], "crate": _next}
	_next += 1
	return [["one", word.merged({"own": true}), who], ["near", word.merged({"p": data["p"]}), Vehicles._vector(data["p"]), true]]


func _land_crate(who: int, data: Dictionary) -> Array:
	if not _number(data.get("crate"), 1e9) or not crates.has(int(data["crate"])) or crates[int(data["crate"])]["who"] != who or not _is_list(data.get("p"), 3, 1e6):
		return []
	var crate := crates[int(data["crate"])]
	var at := Vehicles._vector(data["p"])
	var off: Vector3 = at - crate["p"]
	crates.erase(int(data["crate"]))
	return [["spill", crate["rows"], at if Vector2(off.x, off.z).length() < DRIFT and off.y < 1.0 else _under(crate["p"])]]


func _under(at: Vector3) -> Vector3:
	var spot: Vector3 = zone.to_local(at)
	spot.y = maxf(zone.height_at(spot.x, spot.z), WorldField.SEA)
	return zone.to_global(spot)


func _fly(who: int, data: Dictionary, now: float) -> Array:
	var id: String = data["id"]
	var row := rows[id]
	if row["by"] != who or not _is_flight(data):
		return []
	var at := Vehicles._vector(data["p"])
	if Vehicles._vector(row["p"]).distance_to(at) > 4.0 + FASTEST * clampf(now - row["heard"], 0.0, 4.0):
		return [["one", packet(id).merged({"back": true}), who]]
	for key: String in ["p", "q", "l", "r", "c", "f", "h"]:
		row[key] = data[key]
	row["e"] = int(data["e"])
	row["heard"] = now
	row["alone"] = 0.0
	var rests: bool = row["e"] & Sync.REST != 0
	if rests:
		_give(row, _first(row), now)
	if rests or data.get("sure") == true:
		return [_news(id)]
	row["n"] += 1
	return [["near", packet(id), at]]


## It is flown by somebody who is still aboard, if there is anybody.
func _hand_on(row: Dictionary, now: float) -> void:
	var next := _first(row)
	if next != 0 and not row["o"].has(row["by"]) or row["o"][0] != 0:
		_give(row, next, now)


func _give(row: Dictionary, who: int, now: float) -> void:
	if row["by"] != who:
		row["by"] = who
		row["heard"] = now


static func _first(row: Dictionary) -> int:
	for who: int in row["o"]:
		if who != 0:
			return who
	return 0


## Somebody is nowhere near any of them any more, though their game still flies one that fell from them.
func leave(who: int, now: float) -> Array:
	return gone_from_others(who, "", now)


func gone_from_others(who: int, but: String, now: float) -> Array:
	var news: Array = []
	for id in rows:
		if id != but and rows[id]["o"].has(who):
			rows[id]["o"][rows[id]["o"].find(who)] = 0
			_hand_on(rows[id], now)
			news.append(_news(id))
	return news


## Their game is gone, and with it whatever it flew.
func gone(who: int, now: float) -> Array:
	var news := leave(who, now)
	_said.erase(who)
	for id in rows:
		if rows[id]["by"] == who:
			_give(rows[id], _first(rows[id]), now)
			if rows[id]["by"] == 0:
				_put_down(id)
			news.append(_news(id))
	return news


## `people` are where everybody is, as places of the zone.
func tick(delta: float, people: Array, now: float) -> Array:
	_wait -= delta
	if _wait > 0.0:
		return []
	_wait = 1.0
	var news: Array = []
	for number: int in crates.keys():
		if now - crates[number]["at"] > CRATE_WAIT:
			news.append(["spill", crates[number]["rows"], _under(crates[number]["p"])])
			crates.erase(number)
	for id in rows:
		var row := rows[id]
		if row["by"] != 0 and not row["o"].has(row["by"]) and now - row["heard"] > SILENT:
			row["by"] = 0
			_put_down(id)
			news.append(_news(id))
		if row["home"] or row["by"] != 0:
			continue
		var at: Vector3 = zone.to_local(Vehicles._vector(row["p"]))
		if people.any(func(spot: Vector3) -> bool: return spot.distance_to(at) < ALONE_RANGE):
			row["alone"] = 0.0
			continue
		row["alone"] += 1.0
		if row["alone"] > LEFT_ALONE:
			_bring_home(id)
			news.append(_news(id))
	return news


func _bring_home(id: String) -> void:
	var count: int = rows[id]["n"]
	rows[id] = _home(id)
	rows[id]["n"] = count


## Nobody flies it any more, and its last pilot cannot say where it came down.
func _put_down(id: String) -> void:
	var row := rows[id]
	var at: Vector3 = zone.to_local(Vehicles._vector(row["p"]))
	var ground: float = zone.height_at(at.x, at.z)
	if ground < WorldField.SEA + 0.2:
		_bring_home(id)
		return
	if row["e"] & Sync.DOWN == 0:
		at.y = ground
	row["p"] = Vehicles.pack(zone.to_global(at), 0.001)
	row["q"] = Vehicles.pack_turn(Basis(Vector3.UP, Basis(Quaternion(row["q"][0], row["q"][1], row["q"][2], row["q"][3]).normalized()).get_euler().y))
	row["l"] = [0.0, 0.0, 0.0]
	row["r"] = 0.0
	row["c"] = 0.0
	row["e"] = Sync.DOWN | Sync.REST


func _news(id: String) -> Array:
	rows[id]["n"] += 1
	return ["all", packet(id), 0]


func _may(who: int, now: float) -> bool:
	var left: Array = _said.get(who, [A_SECOND, now])
	var spare := minf(A_SECOND, left[0] + (now - left[1]) * A_SECOND)
	_said[who] = [maxf(spare - 1.0, 0.0), now]
	return spare >= 1.0


static func _is_flight(data: Dictionary) -> bool:
	for part: Array in [["p", 3, 1e6], ["q", 4, 1.01], ["l", 3, FASTEST]]:
		if not _is_list(data.get(part[0]), part[1], part[2]):
			return false
	for part: Array in [["r", 1.0], ["c", 1.0], ["f", 200.0], ["h", 200.0], ["e", 255.0]]:
		if not _number(data.get(part[0]), part[1]) or data[part[0]] < 0:
			return false
	return absf(Quaternion(data["q"][0], data["q"][1], data["q"][2], data["q"][3]).length() - 1.0) < 0.02


static func _is_list(list: Variant, many: int, most: float) -> bool:
	return list is Array and list.size() == many and list.all(func(value: Variant) -> bool: return _number(value, most))


static func _number(value: Variant, most: float) -> bool:
	return (value is int or value is float) and is_finite(value) and absf(value) <= most
